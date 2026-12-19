// Outline for the curly hair (same sway as toon_hair, line tinted by the strand colour).
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;
#include "res://shaders/hair_sway.gdshaderinc"
uniform vec4 line_color : source_color = vec4(0.22, 0.1, 0.06, 1.0);
uniform float line_tint = 0.3;
uniform float width_px = 1.7;
uniform float brightness = 1.0;
// "ink" style (settings "kontur"): one crisp near-black line of equal width on every part, like the reference video
global uniform float ink_on;
global uniform float ink_px;
const vec3 INK = vec3(0.002, 0.0015, 0.0017);
varying vec3 v_col;
void vertex() {
	vec3 vv = hair_sway(VERTEX, UV, UV2, TIME);
	v_col = hair_col(COLOR, UV, UV2);
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(vv, 1.0);
	vec3 vn = mat3(MODELVIEW_MATRIX) * NORMAL;
	vec2 cn = (PROJECTION_MATRIX * vec4(vn, 0.0)).xy;
	float w = width_px * smoothstep(0.0, 0.25, 1.0 - UV.y) * 0.6 + width_px * 0.4;   // thinner at the tips
	w = mix(w, ink_px * mix(0.55, 1.0, smoothstep(0.0, 0.2, 1.0 - UV.y)), ink_on);
	if (length(cn) > 1e-5) clip.xy += normalize(cn) * w * 2.0 / VIEWPORT_SIZE * clip.w;
	clip.z -= mix(0.0003, 0.00012, ink_on) * clip.w;      // reversed-Z: push the hull AWAY so thin ribbons keep their fill
	POSITION = clip;
}
void fragment() {
	vec3 dark = v_col * v_col * vec3(0.42, 0.30, 0.34);
	ALBEDO = mix(mix(line_color.rgb, dark, line_tint) * brightness, INK, ink_on);
}
