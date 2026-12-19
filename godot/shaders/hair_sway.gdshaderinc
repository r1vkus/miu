// Shared by the curly hair + its outline: two-tone strand colour and soft sway of the hanging parts.
// UV.x = strand phase, UV.y = 0..1 along the strand, UV2.x = how free the point hangs (0 at the scalp).
// COLOR.r = which of the two hair colours, COLOR.g = small per-strand lightness jitter.
uniform vec4 col_a : source_color = vec4(0.77, 0.39, 0.25, 1.0);
uniform vec4 col_b : source_color = vec4(0.95, 0.69, 0.31, 1.0);
uniform vec3 sway_vec = vec3(0.0);     // from dragging/flying (script spring)
uniform float breeze = 1.0;
vec3 hair_sway(vec3 v, vec2 uv, vec2 uv2, float time) {
	float w = uv2.x * uv2.x;
	vec3 o = sway_vec * w;
	o += vec3(sin(time * 1.3 + uv.x * 6.28), 0.0, cos(time * 1.05 + uv.x * 5.0)) * 0.009 * w * breeze;
	return v + o;
}
vec3 hair_col(vec4 c, vec2 uv, vec2 uv2) {
	// A tapered, off-centre streak, not a row of identical specular bands.
	float edge = smoothstep(0.32, 0.9, uv2.y + 0.12 * sin(uv.y * 5.0 + uv.x * 6.28));
	float paint = smoothstep(0.12, 0.65, uv.y) * edge;
	float tone = mix(c.r, 1.0, paint * 0.22 + uv2.x * 0.41);
	return mix(col_a.rgb, col_b.rgb, tone) * (0.91 + c.g * 0.14);
}
