// Ink style, outer edge: flat pieces (frills, headband, apron) have no hull line, so the same black line is added around
// the 3D render wherever its edge isn't inked already. Canvas layer below the bubble/badge, so it never outlines those.
shader_type canvas_item;
uniform sampler2D scr : hint_screen_texture, filter_linear;
global uniform float ink_px;

void fragment() {
	float a0 = texture(scr, SCREEN_UV).a;
	float m = 0.0;
	if (a0 < 0.99) {
		for (int i = 0; i < 32; i++) {
			float r = i < 16 ? 0.95 : 0.5;
			float a = float(i) * 0.392699 + (i < 16 ? 0.0 : 0.196);
			vec4 s = texture(scr, SCREEN_UV + vec2(cos(a), sin(a)) * SCREEN_PIXEL_SIZE * ink_px * r);
			vec3 c = s.rgb / max(s.a, 0.01);                              // premultiplied
			m = max(m, s.a * smoothstep(0.06, 0.12, max(c.r, max(c.g, c.b))));
		}
	}
	COLOR = vec4(0.026, 0.02, 0.022, m * (1.0 - a0));
}
