// Ink style, inner lines: wherever one part lies in front of another (sleeve over shirt, strand over strand, shirt over
// skirt, fingers) the same thin black line is drawn along the nearer part, read from the depth buffer. Full-screen quad
// attached to the head bone (its matrix tells where the face is: no lines inside the face).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
global uniform float ink_on;
global uniform float ink_px;
uniform float step_min = 0.0022;      // metres
uniform float step_max = 0.0045;
uniform vec3 face_c = vec3(0.0, 0.06, 0.03);
uniform vec3 face_r = vec3(0.088, 0.12, 0.088);
varying flat mat4 to_head;
void vertex() {
	POSITION = ink_on > 0.5 ? vec4(VERTEX.xy, 1.0, 1.0) : vec4(2.0, 2.0, 2.0, 1.0);
	to_head = inverse(MODEL_MATRIX);
}
float dist(vec2 uv, mat4 ip) {
	vec4 v = ip * vec4(vec3(uv, texture(depth_tex, uv).r) * 2.0 - 1.0, 1.0);
	return -v.z / v.w;
}
void fragment() {
	float raw = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, raw) * 2.0 - 1.0, 1.0);
	float z = -v.z / v.w;
	float a = 0.0;
	if (z < 50.0) {
		vec2 px = max(1.0, ink_px * 0.55) / VIEWPORT_SIZE;
		vec4 w = INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0);
		vec3 h = (to_head * w).xyz;
		// small steps count as edges only on the top and the arms: dense hair and skirt pleats need a real gap
		float k = max(smoothstep(1.26, 1.33, w.y) * 5.0, smoothstep(0.81, 0.77, w.y) * 7.0) + 1.0;
		float lo = step_min * k; float hi = step_max * k;
		for (int i = 0; i < 8; i++) {
			float an = float(i) * 0.3926991;
			vec2 d = vec2(cos(an), sin(an)) * px * (i % 2 == 0 ? 1.0 : 0.7);
			float z1 = dist(SCREEN_UV + d, INV_PROJECTION_MATRIX);
			float z2 = dist(SCREEN_UV - d, INV_PROJECTION_MATRIX);
			// deeper than the average of both sides = just behind an edge; a slope cancels out, background counts as level
			a = max(a, smoothstep(lo, hi, z - min(z1, z) + min(z - z2, 0.0)));
			a = max(a, smoothstep(lo, hi, z - min(z2, z) + min(z - z1, 0.0)));
		}
		if (length((h - face_c) / face_r) < 1.0) a = 0.0;
	}
	ALBEDO = vec3(0.002, 0.0015, 0.0017);
	ALPHA = a;
}
