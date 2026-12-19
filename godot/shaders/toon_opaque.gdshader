shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
#include "res://shaders/toon_common.gdshaderinc"
// ink style: drawn-on lines for pleated cloth, where a hull outline is useless. Mesh UV = (pleat number, row).
// x = a line every x pleats, y = last row (hem line), z = last pleat (side edges), w = 1: line along the top edge too
uniform vec4 ink_lines = vec4(0.0);
global uniform float ink_on;
global uniform float ink_px;
float ink_line(float d, float w, float px) { return 1.0 - smoothstep(px - 0.6, px + 0.6, d / max(w, 1e-5)); }
void vertex() { VERTEX = hair_wave_v(VERTEX); v_h = VERTEX.y; v_rest = UV2.x; v_restx = UV2.y; }
void fragment() {
	vec4 c = toon(UV, NORMAL, VIEW);
	vec2 fw = fwidth(UV);
	float l = 0.0;
	if (ink_lines.x > 0.0) l = 0.75 * ink_line(abs(fract(UV.x / ink_lines.x + 0.5) - 0.5) * ink_lines.x, fw.x, ink_px * 0.35) * smoothstep(0.1, 1.2, UV.y);
	if (ink_lines.y > 0.0) l = max(l, ink_line(ink_lines.y - UV.y, fw.y, ink_px * 0.8));
	if (ink_lines.z > 0.0) l = max(l, ink_line(min(UV.x, ink_lines.z - UV.x), fw.x, ink_px * 0.8));
	if (ink_lines.w > 0.0) l = max(l, ink_line(UV.y, fw.y, ink_px * 0.5));
	ALBEDO = mix(c.rgb, vec3(0.002, 0.0015, 0.0017), l * ink_on);

}
