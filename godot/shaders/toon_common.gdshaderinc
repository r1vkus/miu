// Iskra anime toon shading (own, MIT). Unshaded: light is fixed in VIEW space, so she always looks well lit
// like an anime cel: base / shade / deep-shade bands, soft terminator, warm rim light, face-friendly mode.
uniform sampler2D main_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D shade_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform vec4 base_color : source_color = vec4(1.0);
uniform vec4 shade_color : source_color = vec4(0.82, 0.72, 0.80, 1.0);
uniform bool has_shade_tex = false;
uniform float alpha_cut = 0.5;
uniform float shade_shift = 0.0;      // move terminator (-1..1)
uniform float shade_soft = 0.05;      // terminator softness
uniform float face_mode = 0.0;        // 1 = flatter shading for face / eyes
uniform float unlit = 0.0;            // 1 = pure texture (eye highlights etc.)
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform sampler2D emission_tex : source_color, hint_default_white;
// global look (set from script for every material)
uniform vec3 light_dir_view = vec3(-0.46, 0.69, 0.59);   // from upper side: clear cel shadow shapes like the reference
uniform vec4 shade_warm : source_color = vec4(0.94, 0.87, 0.94, 1.0);
uniform float shade_bias = 0.03;     // more of the body in shadow = bolder cel shapes  // saturated warm shadows (anime skin/cloth)
uniform float sat_boost = 1.02;                                     // punchier, less pastel colours
uniform vec4 rim_color : source_color = vec4(1.0, 0.86, 0.74, 1.0);
uniform float rim_strength = 0.09;
uniform vec4 deep_tint : source_color = vec4(0.55, 0.42, 0.62, 1.0);
uniform float brightness = 1.0;
uniform float glow = 0.0;              // pulse highlight when she needs you
uniform vec4 glow_color : source_color = vec4(1.0, 0.62, 0.42, 1.0);

uniform vec3 tint_hsv = vec3(0.0, 1.0, 1.0); // hair colour option: hue shift, saturation mul, value mul
uniform float tint_on = 0.0;
varying float v_rest; varying float v_restx; // + rest |x| (UV2.y) for sleeves
                // rest-pose height of the vertex (UV2.x, only on the Body mesh): socks follow the leg, not the pose
varying float v_h;                    // model-space height (set in vertex()) for the two-tone hair gradient
uniform float hair_grad = 0.0;
uniform vec4 grad_color : source_color = vec4(0.79, 0.54, 0.35, 1.0);
uniform float grad_from = 1.22;
uniform float grad_to = 0.78;
uniform float hair_ring = 0.0;        // anime "angel ring" gloss band on hair
uniform vec4 ring_color : source_color = vec4(1.0, 0.94, 0.86, 1.0);

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);
}
vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}
// stock hair recoloured as a two-colour gradient from the painted strand luminance (same colours as the curls)
uniform float hair_colorize = 0.0;
uniform vec4 hair_a : source_color = vec4(0.5, 0.2, 0.1, 1.0);
uniform vec4 hair_b : source_color = vec4(1.0, 0.7, 0.3, 1.0);
// gentle waves towards the hair ends (model-space height), only on HAIR materials
uniform float hair_wave = 0.0;
vec3 hair_wave_v(vec3 v) {
	if (hair_wave <= 0.0) return v;
	// longer: stretch everything below the shoulders downwards, then wave the ends
	if (v.y < 1.24) v.y = 1.24 - (1.24 - v.y) * (1.0 + 0.45 * hair_wave);
	float k = hair_wave * smoothstep(1.32, 0.95, v.y);
	// volume: the hair mass flares out below the ears (A-shaped silhouette like hand-made anime hair)
	vec2 r = v.xz - vec2(0.0, -0.03);
	float puff = hair_wave * smoothstep(1.4, 1.05, v.y);
	r *= 1.0 + 0.3 * puff - 0.08 * hair_wave * smoothstep(1.02, 0.8, v.y);
	v.xz = r + vec2(0.0, -0.03);
	float ph = v.x * 18.0 + v.z * 11.0;
	float amp = 0.02 + 0.022 * smoothstep(1.1, 0.8, v.y);           // waves get bigger towards the tips
	return v + vec3(sin(v.y * 19.0 + ph) * amp, 0.0, cos(v.y * 15.0 + ph) * amp * 0.55) * k;
}
vec3 tint(vec3 c) {
	if (hair_colorize > 0.5) {
		float l = dot(c, vec3(0.3, 0.55, 0.15));
		vec3 g = mix(hair_a.rgb * 0.62, hair_a.rgb, smoothstep(0.04, 0.2, l));
		g = mix(g, hair_b.rgb, smoothstep(0.22, 0.6, l));
		return mix(g, mix(g, hair_b.rgb, 0.85), smoothstep(1.12, 0.72, v_h));          // lighter ombre ends
	}
	if (tint_on < 0.5) return c;
	vec3 h = rgb2hsv(c);
	h.x = fract(h.x + tint_hsv.x); h.y = clamp(h.y * tint_hsv.y, 0.0, 1.0);
	h.z = h.z * tint_hsv.z; h.z = h.z / (1.0 + max(h.z - 1.0, 0.0));     // soft clip
	return hsv2rgb(h);
}

// outfit accent follows the AI model: terracotta details (hue ~0.04, saturated) -> accent_to
uniform vec4 accent_to : source_color = vec4(0.85, 0.47, 0.34, 1.0);
uniform float accent_on = 0.0;
vec3 accent_swap(vec3 c) {
	if (accent_on < 0.5) return c;
	vec3 h = rgb2hsv(c);
	float dh = abs(h.x - 0.041); dh = min(dh, 1.0 - dh);
	float w = smoothstep(0.30, 0.42, h.y) * (1.0 - smoothstep(0.04, 0.075, dh)) * smoothstep(0.12, 0.25, h.z);
	vec3 t = rgb2hsv(accent_to.rgb);
	vec3 nc = hsv2rgb(vec3(t.x, mix(h.y, t.y, 0.75), clamp(h.z * (0.35 + 0.65 * t.z / 0.85), 0.0, 1.0)));
	return mix(c, nc, w);
}

// wardrobe: the cream shirt (Tops) and the charcoal stockings (Body) recoloured, keeping the painted shading
global uniform float ink_on;
global uniform float ink_px;
// ink style: a drawn line where the painted value d crosses zero (d in metres on the body)
float paint_line(float d, float w) {
	float fw = clamp(fwidth(d), 1e-5, 0.006);
	return ink_on * (1.0 - smoothstep(w - 0.5, w + 0.5, abs(d) / fw));
}
const vec3 INK_C = vec3(0.002, 0.0015, 0.0017);
uniform vec4 cloth_to : source_color = vec4(1.0);
uniform float cloth_on = 0.0;
uniform vec4 legs_to : source_color = vec4(0.03, 0.02, 0.03, 1.0);
uniform float legs_on = 0.0;
uniform float socks_on = 0.0;          // 1 = bare legs + ankle socks (legs_to) instead of thigh-highs
uniform float sock_h = 0.12;
uniform vec2 band_y = vec2(0.55, 0.6); // the painted stocking top band -> skin
uniform vec2 skin_uv = vec2(0.5);
uniform float sleeves_on = 0.0;
uniform vec2 sleeve_x = vec2(0.25, 0.5);
uniform vec4 sleeve_col : source_color = vec4(0.15, 0.2, 0.48, 1.0);
vec3 outfit_swap2(vec3 c, bool shade) {
	if (cloth_on > 0.5) {
		vec3 h = rgb2hsv(c);
		float w = (1.0 - smoothstep(0.24, 0.34, h.y)) * smoothstep(0.38, 0.55, h.z);
		c = mix(c, cloth_to.rgb * clamp(h.z / 0.93, 0.0, 1.15), w);
	}
	if (legs_on > 0.5) {
		vec3 h = rgb2hsv(c);
		float w = (1.0 - smoothstep(0.25, 0.33, h.z)) * (1.0 - smoothstep(0.45, 0.6, h.y));     // charcoal stockings, v ~0.18 (sRGB)
		if (socks_on > 0.5) {
			vec3 skin = shade && has_shade_tex ? texture(shade_tex, skin_uv).rgb : texture(main_tex, skin_uv).rgb;
			vec3 sock = min(legs_to.rgb * clamp(h.z / 0.18, 0.82, 1.12), vec3(1.0));
			c = mix(c, v_rest < sock_h ? sock : skin, w);
			if (v_rest > band_y.x && v_rest < band_y.y) c = skin;
		} else {
			c = mix(c, legs_to.rgb * clamp(h.z / 0.18, 0.6, 1.3), w);
		}
	}
	if (sleeves_on > 0.5 && v_restx > sleeve_x.x && v_restx < sleeve_x.y + 0.03) {
		float l = dot(c, vec3(0.3, 0.55, 0.15));
		if (v_restx < sleeve_x.y) {
			float stripe = step(sleeve_x.y - 0.03, v_restx) * step(v_restx, sleeve_x.y - 0.022);   // thin gold trim above the cuff
			c = mix(sleeve_col.rgb * clamp(l / 0.85, 0.85, 1.1), vec3(0.86, 0.68, 0.36), stripe);
		} else {
			c = vec3(0.97, 0.97, 1.0) * clamp(l / 0.85, 0.9, 1.05);                                 // white cuff
		}
		c = mix(c, INK_C, paint_line(v_restx - sleeve_x.y, ink_px * 0.35));
	}
	return c;
}
uniform float top_on = 0.0;
uniform vec4 trim_col : source_color = vec4(0.88, 0.7, 0.32, 1.0);
uniform vec4 collar_col : source_color = vec4(0.97, 0.97, 1.0, 1.0);
uniform vec4 stripe_col : source_color = vec4(0.16, 0.22, 0.5, 1.0);
uniform vec4 hem_col : source_color = vec4(0.55, 0.72, 0.98, 1.0);
vec3 top_details(vec3 c) {
	if (top_on < 0.5) return c;
	bool front = v_rest > 5.0;
	float y = front ? v_rest - 10.0 : v_rest;
	float x = v_restx;
	float l = clamp(dot(c, vec3(0.3, 0.55, 0.15)) / 0.3, 0.85, 1.1);
	// sailor/maid collar: wide white cape over the shoulders, V in front, square at the back
	float edge = front ? 1.205 + x * 0.55 : 1.215;
	if (x < 0.2 && y > edge) {
		c = collar_col.rgb * l;
		if (y < edge + 0.012) c = trim_col.rgb * l;                        // gold trim along the collar edge
		else if (y < edge + 0.02) c = stripe_col.rgb * l;
	}
	// gold buttons down the front
	if (front && y < 1.17 && y > 0.9) {
		float by = mod(y - 0.905, 0.065) - 0.0325;
		if (length(vec2(x, by)) < 0.009) c = trim_col.rgb * (length(vec2(x, by)) < 0.005 ? 1.08 : 0.85) * l;
		c = mix(c, INK_C, paint_line(length(vec2(x, by)) - 0.0095, ink_px * 0.25));
	}
	// light blue hem band + gold line at the waist end of the top
	if (y < 0.905 && x < 0.2) {
		float seam = abs(y - 0.883);
		c = mix(hem_col.rgb * 0.84, hem_col.rgb, smoothstep(0.012, 0.018, seam)) * l;
		if (seam > 0.017) c = trim_col.rgb * l;
	}
	if (front && x < 0.17 && y > 0.905 && y < edge) {
		float dart = x - (0.092 + 0.018 * sin((y - 0.91) * 11.0));
		c *= 1.0 - 0.16 * (1.0 - smoothstep(0.001, 0.006, abs(dart)));
		if (x < 0.019 && y < 1.18) c *= 0.88;
	}
	if (x > 0.25) c = mix(c, INK_C, paint_line(x - 0.275, ink_px * 0.35));      // ribbed edge of the puff sleeve
	if (x < 0.2) c = mix(c, INK_C, max(paint_line(y - edge, ink_px * 0.35), paint_line(y - 0.905, ink_px * 0.35)));
	return c;
}
vec3 outfit_swap(vec3 c) { return outfit_swap2(c, false); }

vec4 toon_c(vec2 uv, vec3 n, vec3 view, vec4 vcol) {
	vec4 tex = texture(main_tex, uv) * base_color * vcol;
	tex.rgb = tint(tex.rgb);
	tex.rgb = accent_swap(tex.rgb);
	tex.rgb = top_details(outfit_swap(tex.rgb));
	float g = hair_grad * smoothstep(grad_from, grad_to, v_h);
	float lum = dot(tex.rgb, vec3(0.3, 0.55, 0.15));
	tex.rgb = mix(tex.rgb, grad_color.rgb * (0.7 + 0.55 * lum), g);
	if (unlit > 0.5) return vec4(tex.rgb * brightness, tex.a);
	vec3 shade = has_shade_tex ? top_details(outfit_swap2(accent_swap(tint(texture(shade_tex, uv).rgb)), true)) * shade_color.rgb : tex.rgb * shade_color.rgb;
	shade = mix(shade, tex.rgb * shade_color.rgb, g);
	shade *= shade_warm.rgb;
	vec3 L = normalize(light_dir_view);
	float ndl = dot(normalize(n), L) * 0.5 + 0.5;          // half lambert 0..1
	float t1 = 0.5 - shade_shift * 0.5 + shade_bias * (1.0 - face_mode);
	float lit = smoothstep(t1 - shade_soft, t1 + shade_soft, ndl);
	lit = mix(lit, 0.35 + 0.65 * lit, face_mode * 0.85);    // faces: very soft shade only
	if (face_mode > 0.5) lit = max(lit, 0.82);
	vec3 col = mix(shade, tex.rgb, lit);
	col *= mix(0.86, 1.0, smoothstep(0.45, 0.95, ndl)) * (1.0 - face_mode) + face_mode;
	float deep = 1.0 - smoothstep(0.12, 0.22, ndl);         // third tone in the darkest areas
	col = mix(col, col * deep_tint.rgb, deep * 0.25 * (1.0 - face_mode));
	float fres = pow(1.0 - clamp(dot(normalize(n), view), 0.0, 1.0), 3.5);
	float rimMask = smoothstep(0.25, 0.65, fres) * (0.35 + 0.65 * lit);
	col += rim_color.rgb * rimMask * rim_strength * (1.0 - face_mode * 0.7);
	if (hair_ring > 0.0) {
		vec3 nn = normalize(n);
		float band = smoothstep(0.22, 0.38, nn.y) * (1.0 - smoothstep(0.48, 0.64, nn.y));
		float facing = smoothstep(0.25, 0.65, dot(nn, view));
		float strands = 0.45 + 0.55 * smoothstep(-0.2, 0.6, sin(uv.x * 160.0 + sin(uv.y * 23.0) * 2.5));
		col = mix(col, col + ring_color.rgb * 0.55, band * facing * strands * hair_ring * (0.35 + 0.65 * lit));
	}
	float lm = dot(col, vec3(0.3, 0.59, 0.11));
	col = max(mix(vec3(lm), col, sat_boost), vec3(0.0));
	col += texture(emission_tex, uv).rgb * emission_color.rgb;
	col += glow_color.rgb * glow * (0.25 + fres * 0.9);
	return vec4(col * brightness, tex.a);
}
vec4 toon(vec2 uv, vec3 n, vec3 view) { return toon_c(uv, n, view, vec4(1.0)); }
