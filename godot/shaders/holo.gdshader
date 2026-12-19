// Floating "holo" panel (code screen / keyboard): soft glowing glass, scanlines, scrolling procedural code lines.
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.44, 0.81, 1.0, 1.0);
uniform vec4 tint2 : source_color = vec4(1.0, 0.93, 0.84, 1.0);
uniform float mode = 0.0;      // 0 = code screen, 1 = keyboard
uniform float alpha = 1.0;
uniform float scroll_speed = 0.6;
uniform float typing = 0.0;    // flashes keys
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec2 uv = UV;
	float edge = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
	float frame = smoothstep(0.0, 0.025, edge);
	float border = 1.0 - smoothstep(0.012, 0.03, edge);
	vec3 col = tint.rgb * 0.18;
	float a = 0.65;
	if (mode < 0.5) {
		float rows = 10.0;
		float y = uv.y * rows - TIME * scroll_speed;
		float row = floor(y);
		float fy = fract(y);
		float indent = floor(h(vec2(row, 1.0)) * 4.0) * 0.05;
		float len = 0.2 + h(vec2(row, 7.0)) * 0.6;
		float x = (uv.x - 0.07 - indent) / max(len, 0.01);
		float on = step(0.0, x) * step(x, 1.0) * step(0.3, fy) * step(fy, 0.72);
		float gaps = step(0.18, fract(x * (3.0 + floor(h(vec2(row, 3.0)) * 4.0))));
		on *= gaps * step(0.12, h(vec2(row, 9.0)));
		vec3 lc = mix(tint.rgb, tint2.rgb, step(0.55, h(vec2(row, 5.0))));
		col += lc * on * 0.95;
		a += on * 0.55;
		float scan = 0.5 + 0.5 * sin(uv.y * 240.0 + TIME * 3.0);
		col += tint.rgb * scan * 0.05;
	} else {
		vec2 g = vec2(uv.x * 10.0, uv.y * 4.0);
		vec2 c = fract(g); vec2 id = floor(g);
		float key = step(0.12, c.x) * step(c.x, 0.88) * step(0.15, c.y) * step(c.y, 0.85);
		float flash = step(0.86, h(id + floor(TIME * 9.0))) * typing;
		col += mix(tint.rgb * 0.55, tint2.rgb, flash) * key;
		a += key * (0.35 + flash * 0.5);
	}
	col += tint.rgb * border * 1.2;
	a = max(a, border * 0.9);
	ALBEDO = col;
	ALPHA = a * alpha * frame + border * alpha * 0.0;
}
