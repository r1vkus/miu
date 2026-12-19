shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
#include "res://shaders/toon_common.gdshaderinc"
void vertex() { VERTEX = hair_wave_v(VERTEX); v_h = VERTEX.y; v_rest = UV2.x; v_restx = UV2.y; }
void fragment() {
	vec4 c = toon(UV, NORMAL, VIEW);
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
