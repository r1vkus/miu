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
	ALBEDO = mix(c.rgb, c.rgb * vec3(0.27, 0.32, 0.49), ink * 0.89 * (1.0 - ink_on));
	// ink style: a crisp black line of even width along both edges of every strand
	float fw = max(fwidth(UV2.y), 1e-5);
	float el = 1.0 - smoothstep(ink_px * 0.45 - 0.5, ink_px * 0.45 + 0.5, (1.0 - abs(UV2.y)) / fw);
	el *= smoothstep(2.5, 7.0, 1.0 / fw);                                // thin tips keep their colour
	ALBEDO = mix(ALBEDO, vec3(0.002, 0.0015, 0.0017), el * ink_on);
}
