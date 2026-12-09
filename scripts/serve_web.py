import http.server
import socketserver
import ssl
import os
import sys

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8080
CERT_PATH = sys.argv[2] if len(sys.argv) > 2 else ""
KEY_PATH = sys.argv[3] if len(sys.argv) > 3 else ""
WEB_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "build", "web")


class GodotWebHandler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=WEB_DIR, **kwargs)

    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".js": "application/javascript",
        ".pck": "application/octet-stream",
        ".ogv": "video/ogg",
    }

    def end_headers(self):
        self.send_header("Cache-Control", "no-cache")
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        super().end_headers()


class ReusableTCPServer(socketserver.ThreadingTCPServer):
    allow_reuse_address = True


if __name__ == "__main__":
    httpd = ReusableTCPServer(("0.0.0.0", PORT), GodotWebHandler)
    proto = "http"
    if CERT_PATH and KEY_PATH:
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        ctx.load_cert_chain(certfile=CERT_PATH, keyfile=KEY_PATH)
        httpd.socket = ctx.wrap_socket(httpd.socket, server_side=True)
        proto = "https"
    print(f"Serving Godot Web build from {WEB_DIR} on {proto}://0.0.0.0:{PORT}", flush=True)
    with httpd:
        httpd.serve_forever()
