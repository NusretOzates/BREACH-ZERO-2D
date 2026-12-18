"""Local HTTP/HTTPS development server for Godot 4 Web exports.

Serves `build/web` with Cross-Origin Isolation headers (`COOP`, `COEP`, `CORP`) and
explicit MIME types required by Godot WebGL/WASM exports. Defaults to binding
`127.0.0.1` for safe local testing; pass `--host 0.0.0.0` with TLS certificates for
mobile LAN testing in a browser Secure Context.

Usage examples:
    python scripts/serve_web.py
    python scripts/serve_web.py 8080
    python scripts/serve_web.py --host 0.0.0.0 --port 8443 --cert cert.pem --key key.pem
    python scripts/serve_web.py 8443 cert.pem key.pem --host 0.0.0.0
"""

from __future__ import annotations

import argparse
import functools
import http.server
from pathlib import Path
import socketserver
import ssl
import sys
from typing import Sequence

DEFAULT_HOST = "127.0.0.1"
DEFAULT_PORT = 8080
DEFAULT_WEB_DIR = Path(__file__).resolve().parent.parent / "build" / "web"


class GodotWebHandler(http.server.SimpleHTTPRequestHandler):
    """Static file handler configured with Godot Web MIME types and isolation headers."""

    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".js": "application/javascript",
        ".mjs": "application/javascript",
        ".pck": "application/octet-stream",
        ".ogv": "video/ogg",
        ".webp": "image/webp",
        ".svg": "image/svg+xml",
        ".json": "application/json",
    }

    def end_headers(self) -> None:
        """Append cache-control, security, and Cross-Origin Isolation headers."""
        self.send_header("Cache-Control", "no-cache")
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        self.send_header("Cross-Origin-Resource-Policy", "same-origin")
        self.send_header("X-Content-Type-Options", "nosniff")
        super().end_headers()


class ReusableTCPServer(socketserver.ThreadingTCPServer):
    """Threaded TCP server with address reuse and daemon worker threads for clean shutdown."""

    allow_reuse_address = True
    daemon_threads = True


def _validate_port(raw_value: str) -> int:
    """Parse and validate a TCP port in the range 1..65535."""
    try:
        port = int(raw_value)
    except ValueError as exc:
        raise argparse.ArgumentTypeError(f"invalid port: {raw_value!r}") from exc
    if not 1 <= port <= 65535:
        raise argparse.ArgumentTypeError(f"port must be between 1 and 65535, got {port}")
    return port


def parse_args(argv: Sequence[str] | None = None) -> argparse.Namespace:
    """Parse CLI arguments while keeping backward compatibility with `[port] [cert] [key]`."""
    parser = argparse.ArgumentParser(
        description="Serve a Godot Web export with COOP/COEP/CORP headers and optional TLS."
    )
    parser.add_argument(
        "positional_port",
        nargs="?",
        type=_validate_port,
        help="Optional positional TCP port (backward-compatible with `serve_web.py [port] [cert] [key]`).",
    )
    parser.add_argument(
        "positional_cert",
        nargs="?",
        help="Optional positional TLS certificate path (PEM).",
    )
    parser.add_argument(
        "positional_key",
        nargs="?",
        help="Optional positional TLS private key path (PEM).",
    )
    parser.add_argument(
        "--host",
        default=DEFAULT_HOST,
        help=f"Bind address (default: {DEFAULT_HOST}; use 0.0.0.0 for LAN mobile testing).",
    )
    parser.add_argument(
        "--port",
        type=_validate_port,
        default=None,
        help=f"TCP port to listen on (default: {DEFAULT_PORT}).",
    )
    parser.add_argument(
        "--dir",
        type=Path,
        default=DEFAULT_WEB_DIR,
        help=f"Directory containing exported Web files (default: {DEFAULT_WEB_DIR}).",
    )
    parser.add_argument(
        "--cert",
        type=Path,
        default=None,
        help="Path to TLS certificate file (PEM). Must be paired with --key.",
    )
    parser.add_argument(
        "--key",
        type=Path,
        default=None,
        help="Path to TLS private key file (PEM). Must be paired with --cert.",
    )

    args = parser.parse_args(argv)
    args.port = args.port if args.port is not None else (args.positional_port or DEFAULT_PORT)
    args.cert = args.cert or (Path(args.positional_cert) if args.positional_cert else None)
    args.key = args.key or (Path(args.positional_key) if args.positional_key else None)

    if bool(args.cert) != bool(args.key):
        parser.error("both --cert and --key must be provided together to enable HTTPS.")
    if not args.dir.is_dir():
        parser.error(
            f"web build directory does not exist: {args.dir} "
            "(export the Web preset first with `--export-release \"Web\" \"build/web/index.html\"`)."
        )
    if args.cert and not args.cert.is_file():
        parser.error(f"TLS certificate file not found: {args.cert}")
    if args.key and not args.key.is_file():
        parser.error(f"TLS private key file not found: {args.key}")
    return args


def serve(host: str, port: int, web_dir: Path, cert_path: Path | None = None, key_path: Path | None = None) -> None:
    """Start the HTTP/HTTPS server and block until interrupted with Ctrl+C."""
    handler_cls = functools.partial(GodotWebHandler, directory=str(web_dir))
    proto = "http"
    with ReusableTCPServer((host, port), handler_cls) as httpd:
        if cert_path and key_path:
            ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            ctx.minimum_version = ssl.TLSVersion.TLSv1_2
            ctx.load_cert_chain(certfile=str(cert_path), keyfile=str(key_path))
            httpd.socket = ctx.wrap_socket(httpd.socket, server_side=True)
            proto = "https"
        print(f"Serving Godot Web build from {web_dir} on {proto}://{host}:{port}", flush=True)
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            print("\nShutting down web server.", flush=True)


def main(argv: Sequence[str] | None = None) -> int:
    """CLI entry point for launching the local Godot Web server."""
    args = parse_args(argv)
    serve(args.host, args.port, args.dir, args.cert, args.key)
    return 0


if __name__ == "__main__":
    sys.exit(main())
