shader_type canvas_item;

uniform sampler2D emission_mask : filter_linear_mipmap;
uniform sampler2D normal_map_tex : filter_linear_mipmap;
uniform vec4 emission_color : source_color = vec4(1.0, 0.62, 0.15, 1.0);
uniform vec4 rage_color : source_color = vec4(1.0, 0.18, 0.12, 1.0);
uniform float emission_pulse : hint_range(0.0, 4.0) = 1.2;
uniform float rage_amount : hint_range(0.0, 1.0) = 0.0;
uniform float hit_shield : hint_range(0.0, 1.0) = 0.0;
uniform vec4 shield_color : source_color = vec4(0.35, 0.92, 1.0, 1.0);
uniform bool flip_normal_y = true;
uniform float normal_depth : hint_range(0.0, 3.0) = 1.2;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a < 0.01) {
		discard;
	}

	vec3 nm = texture(normal_map_tex, UV).rgb;
	if (flip_normal_y) {
		nm.g = 1.0 - nm.g;
	}
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = normal_depth;

	float em = texture(emission_mask, UV).r;
	vec3 em_col = mix(emission_color.rgb, rage_color.rgb, rage_amount);
	vec3 rgb = tex.rgb + em_col * em * emission_pulse * tex.a;

	if (hit_shield > 0.001) {
		vec3 raw_n = nm * 2.0 - 1.0;
		vec3 n = raw_n / max(length(raw_n), 0.0001);
		float rim = pow(clamp(1.0 - max(n.z, 0.0), 0.0, 1.0), 1.6);
		float band = 0.6 + 0.4 * sin(UV.y * 50.0 + TIME * 22.0);
		rgb += shield_color.rgb * (0.35 + 1.45 * rim) * band * hit_shield * tex.a;
	}

	COLOR = vec4(rgb * v_modulate.rgb, tex.a * v_modulate.a);
}
