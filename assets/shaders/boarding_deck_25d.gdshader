shader_type canvas_item;

uniform sampler2D depth_map : filter_linear_mipmap;
uniform vec2 parallax_offset = vec2(0.0);
uniform float parallax_strength : hint_range(0.0, 0.04) = 0.015;
uniform vec4 depth_fog_color : source_color = vec4(0.03, 0.07, 0.14, 1.0);
uniform float depth_fog_strength : hint_range(0.0, 0.6) = 0.24;
uniform float normal_depth : hint_range(0.0, 3.0) = 1.4;
uniform bool flip_normal_y = true;
uniform bool foreground_only = false;
uniform float fg_depth_min : hint_range(0.0, 1.0) = 0.70;
uniform float fg_side_margin : hint_range(0.0, 0.25) = 0.050;
uniform float fg_floor_y_min : hint_range(0.0, 1.0) = 0.922;
uniform float fg_ceiling_y_max : hint_range(0.0, 0.25) = 0.10;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	float depth = texture(depth_map, UV).r;
	vec2 uv = clamp(UV - parallax_offset * (depth - 0.5) * parallax_strength, vec2(0.002), vec2(0.998));

	float fg_alpha = 1.0;
	if (foreground_only) {
		// Reject playable corridor pixels using pure ALU before touching 4K diffuse / 1080p normal maps.
		float side_mask = max(
			1.0 - smoothstep(fg_side_margin - 0.008, fg_side_margin, uv.x),
			smoothstep(1.0 - fg_side_margin, 1.0 - fg_side_margin + 0.008, uv.x)
		);
		float bottom_mask = smoothstep(fg_floor_y_min - 0.006, fg_floor_y_min + 0.006, uv.y);
		float top_mask = 1.0 - smoothstep(fg_ceiling_y_max - 0.01, fg_ceiling_y_max, uv.y);
		float frame_mask = clamp(max(side_mask, max(bottom_mask, top_mask)), 0.0, 1.0);
		if (frame_mask < 0.01) {
			discard;
		}
		float fg_depth = texture(depth_map, uv).r;
		float depth_mask = smoothstep(fg_depth_min, fg_depth_min + 0.04, fg_depth);
		fg_alpha = depth_mask * frame_mask;
		if (fg_alpha < 0.01) {
			discard;
		}
	}

	vec4 base_col = texture(TEXTURE, uv);
	if (depth_fog_strength > 0.001) {
		// Apply atmospheric haze only to interior deck geometry (keep deep-space window depth ~= 0 crisp black)
		float interior_mask = smoothstep(0.05, 0.22, depth);
		float fog = clamp(interior_mask * (1.0 - depth) * depth_fog_strength, 0.0, 0.65);
		base_col.rgb = mix(base_col.rgb, depth_fog_color.rgb, fog);
	}
	COLOR = vec4(base_col.rgb * v_modulate.rgb, base_col.a * v_modulate.a * fg_alpha);

	vec3 nm = texture(NORMAL_TEXTURE, uv).rgb;
	if (flip_normal_y) {
		nm.g = 1.0 - nm.g;
	}
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = normal_depth;
}
