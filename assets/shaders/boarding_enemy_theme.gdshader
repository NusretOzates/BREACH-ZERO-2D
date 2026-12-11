shader_type canvas_item;
// Boarding Trooper & Elite zırh + plazma bıçak/vizör tema shader'ı.
// Orijinal kırmızı zırh ve parlak kırmızı-turuncu plazma/vizör piksellerini
// her boss gemisinin renk paletine çevirir; koyu çizgiler ve metal eklemler korunur.

uniform float theme_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec3 armor_tint : source_color = vec3(0.22, 0.50, 0.92);
uniform float armor_desaturate : hint_range(0.0, 1.0) = 0.0;
uniform float armor_brightness : hint_range(0.4, 2.0) = 1.0;
uniform vec3 blade_color : source_color = vec3(1.0, 0.78, 0.22);
uniform float blade_boost : hint_range(0.8, 2.0) = 1.25;
uniform vec3 metal_tint : source_color = vec3(0.88, 0.94, 1.0);
uniform float metal_tint_strength : hint_range(0.0, 1.0) = 0.25;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

void fragment() {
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

		// Kırmızı / kızıl-turuncu tonları (zırh plakaları + plazma bıçak + vizör)
		float dist_red = min(h, 1.0 - h);
		float hue_mask = 1.0 - smoothstep(0.065, 0.135, dist_red);
		float sat_mask = smoothstep(0.20, 0.42, s);
		float red_mask = hue_mask * sat_mask;

		// Parlak plazma bıçağı & göz vizörü vs boyalı zırh plakası ayrımı
		float glow_mask = red_mask * smoothstep(0.70, 0.90, v);
		float armor_mask = red_mask * (1.0 - glow_mask);

		// Zırh rengini orijinal parlaklık (v) ve gölgeleme ile yeniden boya
		float luma = dot(base_rgb, vec3(0.299, 0.587, 0.114));
		vec3 tinted_armor = mix(armor_tint * (v * 1.08), vec3(v) * armor_tint, armor_desaturate) * armor_brightness;
		// Beyaz/parlak çekirdeği koruyarak plazma bıçağını ve vizörü yeniden renklendir
		float core_white = smoothstep(0.90, 1.0, v) * (1.0 - smoothstep(0.25, 0.65, s));
		vec3 tinted_blade = mix(blade_color * (v * blade_boost), vec3(1.25), core_white * 0.65);

		// Nötr koyu metal / eklem tonu (çok hafif atmosfer uyumu)
		vec3 tinted_metal = mix(base_rgb, base_rgb * metal_tint, metal_tint_strength * smoothstep(0.08, 0.28, luma));

		vec3 themed = tinted_metal;
		themed = mix(themed, tinted_armor, armor_mask);
		themed = mix(themed, tinted_blade, glow_mask);
		base_rgb = mix(base_rgb, themed, theme_strength);
	}

	// Hit-flash (modulate) desteğini koru!
	COLOR = vec4(base_rgb * COLOR.rgb, tex.a * COLOR.a);
}
