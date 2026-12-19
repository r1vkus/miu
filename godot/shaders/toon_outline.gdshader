// Inverted-hull outline with constant on-screen width (px), tinted by the texture (anime style colored lines).
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;
uniform sampler2D main_tex : source_color, hint_default_white;
uniform sampler2D width_tex : hint_default_white;
uniform vec4 base_color : source_color = vec4(1.0);
uniform vec4 line_color : source_color = vec4(0.26, 0.17, 0.2, 1.0);   // dark warm-brown lineart
uniform float line_tint = 0.35;       // how much of the texture color shows in the line
uniform float width_px = 1.4;
uniform float width_scale = 1.0;      // per material (from VRM outline width)
uniform float alpha_cut = 0.5;
uniform float use_cut = 0.0;
uniform float brightness = 1.0;
uniform float hair_wave = 0.0;
uniform float ink_scale = 1.0;       // thinner ink on dense pleats and tiny parts
// "ink" style (settings "kontur"): one crisp near-black line of equal width on every part, like the reference video
global uniform float ink_on;
global uniform float ink_px;
const vec3 INK = vec3(0.002, 0.0015, 0.0017);
vec3 hair_wave_v(vec3 v) {
	if (hair_wave <= 0.0) return v;
	// longer: stretch everything below the shoulders downwards, then wave the ends
	if (v.y < 1.24) v.y = 1.24 - (1.24 - v.y) * (1.0 + 0.45 * hair_wave);
	float k = hair_wave * smoothstep(1.32, 0.95, v.y);
	float ph = v.x * 18.0 + v.z * 11.0;
	return v + vec3(sin(v.y * 21.0 + ph) * 0.026, 0.0, cos(v.y * 17.0 + ph) * 0.014) * k;
}
void vertex() {
	VERTEX = hair_wave_v(VERTEX);
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 vn = mat3(MODELVIEW_MATRIX) * NORMAL;
	vec2 cn = (PROJECTION_MATRIX * vec4(vn, 0.0)).xy;
	float wt = texture(width_tex, UV).r;
	float w = mix(width_px * width_scale * wt, ink_px * ink_scale * smoothstep(0.02, 0.2, wt), ink_on);
	if (length(cn) > 1e-5) clip.xy += normalize(cn) * w * 2.0 / VIEWPORT_SIZE * clip.w;
	clip.z -= 0.00004 * clip.w;
	if (mix(width_px, ink_scale, ink_on) <= 0.0) clip = vec4(2.0, 2.0, 2.0, 1.0);      // no line in this style: drop the hull
	POSITION = clip;
}
void fragment() {
	vec4 t = texture(main_tex, UV) * base_color;
	if (use_cut > 0.5 && t.a < alpha_cut) discard;
	vec3 dark = t.rgb * t.rgb * vec3(0.42, 0.30, 0.34);
	ALBEDO = mix(mix(line_color.rgb, dark, line_tint) * brightness, INK, ink_on);
}
