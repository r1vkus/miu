shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
#include "res://shaders/toon_common.gdshaderinc"
#include "res://shaders/hair_sway.gdshaderinc"
varying vec3 v_col;
void vertex() { VERTEX = hair_sway(VERTEX, UV, UV2, TIME); v_col = hair_col(COLOR, UV, UV2); v_h = VERTEX.y; }
void fragment() {
	vec4 c = toon_c(UV, FRONT_FACING ? NORMAL : -NORMAL, VIEW, vec4(v_col, 1.0));   // two-sided ribbons
	// Fine, tapered ink on the rolled edges, plus a broad satin reflection.
	float ink = smoothstep(0.88, 0.996, abs(UV2.y));
	float sheen = 1.0 - smoothstep(0.006, 0.030, abs(v_h - 1.535 + 0.012 * UV2.y));
	c.rgb += vec3(0.050, 0.073, 0.086) * sheen * (1.0 - ink) * brightness;
	ALBEDO = mix(c.rgb, c.rgb * vec3(0.27, 0.32, 0.49), ink * 0.89);
}
