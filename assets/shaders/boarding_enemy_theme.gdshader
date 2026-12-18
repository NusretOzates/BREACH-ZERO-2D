shader_type canvas_item;
// Boarding Trooper & Elite zırh + plazma bıçak/vizör tema shader'ı.
// Hem Trooper'ın kırmızı zırh/bıçağını hem Elite'in turuncu-altın balta/şeritlerini
// ve koyu metal gövde tonunu her boss gemisine göre belirgin şekilde ayrıştırır.

uniform float theme_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec3 armor_tint : source_color = vec3(0.12, 0.72, 1.0);
uniform float armor_desaturate : hint_range(0.0, 1.0) = 0.0;
uniform float armor_brightness : hint_range(0.4, 2.2) = 1.1;
uniform vec3 blade_color : source_color = vec3(0.36, 1.0, 1.0);
uniform float blade_boost : hint_range(0.8, 2.2) = 1.3;
uniform vec3 metal_tint : source_color = vec3(0.75, 0.92, 1.2);
uniform float metal_tint_strength : hint_range(0.0, 1.0) = 0.5;
uniform float metal_brightness : hint_range(0.5, 2.0) = 1.0;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.0;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

void fragment() {
	vec2 uv_fw = fwidth(UV);
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a < 0.01) {
		discard;
	}

	vec3 base_rgb = tex.rgb;
	if (theme_strength > 0.001) {
		vec3 hsv = rgb2hsv(base_rgb);
		float h = hsv.x;
		float s = hsv.y;
		float v = hsv.z;

		// Genişletilmiş sıcak ton maskesi: kırmızı, kızıl, turuncu ve altın şerit/balta tonları
		float dist_warm = min(h, 1.0 - h);
		float hue_mask = 1.0 - smoothstep(0.10, 0.18, dist_warm);
		float sat_mask = smoothstep(0.18, 0.38, s);
		float warm_mask = hue_mask * sat_mask;

		// Parlak plazma bıçak/balta & vizör (yüksek v) vs boyalı zırh/pelerin (orta v)
		float glow_mask = warm_mask * smoothstep(0.72, 0.92, v);
		float armor_mask = warm_mask * (1.0 - glow_mask);

		float luma = dot(base_rgb, vec3(0.299, 0.587, 0.114));

		// Zırh plakaları & pelerin (preserve calibrated armor_desaturate gain curve)
		vec3 tinted_armor = armor_tint * (v * mix(1.15, 1.0, armor_desaturate) * armor_brightness);

		// Parlak enerji bıçağı / balta / göz vizörü (beyaz çekirdeği koruyarak)
		float core_white = smoothstep(0.92, 1.0, v) * (1.0 - smoothstep(0.22, 0.60, s));
		vec3 tinted_blade = mix(blade_color * (v * blade_boost), vec3(1.3), core_white * 0.65);

		// Koyu çizgileri (luma < 0.08) koruyarak metalik gövdeyi temaya boya
		float metal_mask = smoothstep(0.08, 0.24, luma);
		vec3 tinted_metal = mix(base_rgb, base_rgb * metal_tint * metal_brightness, metal_tint_strength * metal_mask);

		vec3 themed = tinted_metal;
		themed = mix(themed, tinted_armor, armor_mask);
		themed = mix(themed, tinted_blade, glow_mask);
		base_rgb = mix(base_rgb, themed, theme_strength);
	}

	if (rim_strength > 0.0) {
		vec2 rim_offset = max(TEXTURE_PIXEL_SIZE, uv_fw) * 1.6;
		float inner_alpha = min(
			min(texture(TEXTURE, UV + vec2(rim_offset.x, 0.0)).a, texture(TEXTURE, UV - vec2(rim_offset.x, 0.0)).a),
			min(texture(TEXTURE, UV + vec2(0.0, rim_offset.y)).a, texture(TEXTURE, UV - vec2(0.0, rim_offset.y)).a)
		);
		float rim = smoothstep(0.25, 0.85, tex.a - inner_alpha);
		base_rgb = mix(base_rgb, vec3(1.0, 0.88, 0.62), rim * rim_strength);
	}

	// Hit-flash (modulate) desteğini koru (vertex COLOR = modulate * self_modulate)
	COLOR = vec4(base_rgb * v_modulate.rgb, tex.a * v_modulate.a);
}
