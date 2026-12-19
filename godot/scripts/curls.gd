# Iskra's own hair, built in code (replaces the stock VRoid hair): big wavy two-tone locks with ringlet ends,
# chunky flat anime bangs, alternating strand colours (like the reference style), in her palette.
# One mesh + one outline pass, so it costs about as much as the old hair. Toggle: settings "loki".
class_name Curls
extends Node3D

const SH := preload("res://shaders/toon_hair.gdshader")
const SH_OUT := preload("res://shaders/toon_hair_outline.gdshader")
const C := Vector3(0.0, 1.47, -0.025)       # head ellipsoid (model space, metres)
const R := Vector3(0.112, 0.135, 0.118)
const SIDES := 8

var rig: Rig
var mat: ShaderMaterial
var out_mat: ShaderMaterial
var root: Node3D
var stock: Array = []                        # original VRoid hair meshes (hidden while curls are on)
var rng := RandomNumberGenerator.new()
var st: SurfaceTool
var vbase := 0
var sway := Vector3.ZERO
var sway_v := Vector3.ZERO
var on := true

func setup(r: Rig, model: Node) -> void:
	rig = r
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			var n := m.resource_name if m else ""
			if n.contains("Hair_00_HAIR"): stock.append(mi)
	mat = ShaderMaterial.new(); mat.shader = SH; mat.resource_name = "Curls"
	mat.set_shader_parameter("shade_color", Color(1.0, 0.9, 0.88))
	mat.set_shader_parameter("deep_tint", Color(0.82, 0.72, 0.8))
	mat.set_shader_parameter("shade_soft", 0.02)
	mat.set_shader_parameter("shade_shift", -0.18)
	mat.set_shader_parameter("rim_strength", 0.045)
	out_mat = ShaderMaterial.new(); out_mat.shader = SH_OUT
	out_mat.set_shader_parameter("width_px", 0.96); out_mat.set_shader_parameter("line_tint", 0.42)
	if OS.get_environment("NOOUT") != "1": mat.next_pass = out_mat
	rig.materials.all_materials.append(mat); rig.materials.all_materials.append(out_mat)
	var att := BoneAttachment3D.new(); att.bone_name = Rig.B.head
	rig.skel.add_child(att)
	root = Node3D.new(); att.add_child(root)
	root.transform = (rig.rest_g[rig.idx.head] as Transform3D).affine_inverse()
	var mi := MeshInstance3D.new(); mi.mesh = _build(); mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	_ahoge(att)
	set_on(true)

# ahoge: the springy antenna strand on top of the head (shown with any hairstyle), wobbles when she moves
var ahoge: Node3D
var aho_ang := Vector2.ZERO
var aho_v := Vector2.ZERO
var aho_t := 0.0
func _ahoge(att: Node3D) -> void:
	var base := Vector3(0.006, 1.598, 0.012)
	ahoge = Node3D.new(); att.add_child(ahoge)
	ahoge.transform = (rig.rest_g[rig.idx.head] as Transform3D).affine_inverse() * Transform3D(Basis.IDENTITY, base)
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); vbase = 0
	var pts := [Vector3(0, -0.012, -0.004), Vector3(0.002, 0.03, 0.006), Vector3(0.012, 0.066, 0.022), Vector3(0.032, 0.082, 0.042),
		Vector3(0.052, 0.074, 0.05), Vector3(0.062, 0.058, 0.046)]
	var c: Array = []
	for q in pts: c.append([q * 1.25 + base, 0.0])
	_strand(c, 0.017, 0.0, 0)
	var m := st.commit()
	# mesh was built in model space: shift it back so the node origin is the root of the strand
	var mi := MeshInstance3D.new(); mi.mesh = m; mi.material_override = mat
	mi.position = -base; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ahoge.add_child(mi)

func set_ahoge(v: bool) -> void:
	if ahoge: ahoge.visible = v

func set_on(v: bool) -> void:
	on = v
	root.visible = v
	for s in stock: (s as MeshInstance3D).visible = not v

func set_colors(a: Color, b: Color, line: Color) -> void:
	for m in [mat, out_mat]:
		m.set_shader_parameter("col_a", a); m.set_shader_parameter("col_b", b)
	out_mat.set_shader_parameter("line_color", line)

func tick(dt: float) -> void:
	dt = minf(dt, 0.05)
	if ahoge and ahoge.visible:
		aho_t += dt
		var tgt := Vector2(clampf(rig.drag_vel.y * 0.0008, -0.5, 0.5), clampf(-rig.drag_vel.x * 0.0009, -0.6, 0.6)) + Vector2(sin(aho_t * 1.7) * 0.05, sin(aho_t * 1.1) * 0.04)
		aho_v += ((tgt - aho_ang) * 90.0 - aho_v * 5.0) * dt
		aho_ang += aho_v * dt
		ahoge.rotation = Vector3(aho_ang.x, 0.0, aho_ang.y)
	if not on: return
	# hanging locks lag behind when she's dragged / flying (spring), like the skirt
	# Gravity in head space. A low-pass spring lets the tips trail a nod
	# while keeping the roots and bangs fixed to the scalp.
	var down := root.global_basis.orthonormalized().transposed() * Vector3.DOWN
	var target := Vector3(clampf(-rig.drag_vel.x * 0.00004, -0.05, 0.05), clampf(rig.drag_vel.y * 0.00002, -0.02, 0.03), 0.0)
	target += (down - Vector3.DOWN).limit_length(0.52) * 0.41
	sway_v += ((target - sway) * 70.0 - sway_v * 6.0) * dt
	sway += sway_v * dt
	mat.set_shader_parameter("sway_vec", sway); out_mat.set_shader_parameter("sway_vec", sway)

# A smooth underlayer connects the roots. Leave a high arch above the brows.
func _cap() -> void:
	const COLS := 48
	const ROWS := 14
	for j in ROWS + 1:
		for i in COLS + 1:
			var a := TAU * i / COLS
			var low := lerpf(-0.94, 0.54, smoothstep(0.24, 0.98, cos(a)))
			var el := lerpf(PI * 0.5, low, float(j) / ROWS)
			var dir := Vector3(sin(a) * cos(el), sin(el), cos(a) * cos(el))
			st.set_color(Color(0, 0.36, 0)); st.set_uv(Vector2.ZERO); st.set_uv2(Vector2.ZERO)
			st.set_normal((dir / R).normalized()); st.add_vertex(C + dir * R * 1.045)
			if i and j:
				var k := vbase - COLS - 2
				for ix in [k, k + 1, vbase, k, vbase, vbase - 1]: st.add_index(ix)
			vbase += 1

# Hand-laid curves in mm in the rest pose. A flat section keeps the curl facing
# the camera as it doubles back. Colour is painted across each lock in the shader.
func _lock(side: float, width: float, streak: float, points: Array, front := 1) -> void:
	var ctrl := []
	for q in points:
		ctrl.append([Vector3(side * q[0], q[1], q[2]) * 0.001, 1.0])
	_strand(ctrl, width * 0.001, streak, front)

func _build() -> ArrayMesh:
	rng.seed = 7
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); vbase = 0
	_cap()
	for side: float in [-1.0, 1.0]:
		var d := 25.0 * side
		# Overlapping sheets behind the shoulders, with a pale lining.
		for j in 5:
			var x := 17 + j * 25
			var z := -164 + 4 * j * j
			_lock(side, 106 - j * 6, 0.42 if j == 3 else 0.0, [
				[x * 0.52,1560,z * 0.65],[x * 0.92,1460,z],[x,1340,z - 16],
				[x * 1.38,1180 + d,z - 38],[x * 1.8,1000,z - 55],
				[x * 1.76 + 28,845 + j * 12 + d,z - 36],[x * 1.57 - 20,730 + j * 24 + d,z - 27]], -1)
		_lock(side, 38, 0.85, [[97,1470,-68],[132,1310,-101],[199,1170,-155],
			[233,1000 + d,-167],[195,913 + d,-187],[153,922 + d,-182]], -1)
		_lock(side, 8, 0.6, [[106,1460,-56],[145,1310,-92],[228,1180,-120],
			[248,1100,-130],[220,1050,-141],[191,1060,-152]], -1)
		# Short, curled sidelocks float above the collar.
		_lock(side, 57, 0.12, [[27,1600,12],[82,1562,56],[106,1488,59],[111,1406,58],
			[128,1330 + d,103],[144,1272 + d,148],[125,1243 + d,160],[92,1247 + d,163],[98,1269 + d,161],[106,1263 + d,162]])
		_lock(side, 28, 0.87, [[102,1490,52],[121,1390,65],[145,1338 + d,109],
			[167,1277 + d,136],[157,1246 + d,149],[132,1241 + d,153]])
		_lock(side, 9, 0.3, [[110,1500,47],[135,1430,46],[162,1380,56],
			[173,1347,78],[160,1336,90],[148,1347,91]])
		_lock(side, 31, 0.22, [[56,1576,53],[88,1520,77],[93,1465,76],
			[80,1404,84],[88,1390,91],[96,1401,91],[90,1407,93]])
	# Off-centre part, a long hooked forelock and a few fine flyaways.
	_lock(-1, 53, 0.0, [[4,1609,1],[57,1586,46],[91,1534,67],[99,1476,71],[81,1415,74]])
	_lock(-1, 51, 0.08, [[2,1609,4],[33,1583,63],[58,1530,94],[66,1482,99],[63,1457,96],[50,1464,99]])
	_lock(1, 61, 0.02, [[-7,1610,0],[36,1590,58],[71,1542,86],[83,1483,91],[72,1437,90],[78,1424,94]])
	_lock(1, 33, 0.0, [[-10,1604,13],[25,1571,86],[41,1524,104],[60,1487,104],[77,1459,101]])
	_lock(-1, 18, 0.04, [[12,1590,70],[45,1536,104],[50,1487,109],[39,1473,111],[29,1480,114]])
	_lock(1, 13, 0.7, [[30,1590,63],[67,1548,91],[83,1493,98],[77,1454,95],[71,1445,94]])
	_lock(-1, 50, 0.1, [[-3,1611,5],[19,1581,76],[29,1528,108],[26,1476,111],[13,1447,111],[2,1443,109]])
	_lock(1, 35, 0.0, [[-4,1611,10],[4,1572,87],[14,1525,111],[12,1492,116],[-2,1468,119],[-17,1473,119]])
	_lock(1, 14, 0.85, [[-24,1568,94],[-26,1511,117],[-18,1464,121],[-3,1438,119],
		[7,1439,117],[7,1448,118],[1,1449,118]])
	_lock(1, 8, 0.34, [[5,1573,93],[7,1536,117],[-1,1502,124],[-23,1494,125],[-32,1508,121]])
	_lock(-1, 12, 0.18, [[71,1566,53],[101,1533,57],[129,1525,48],[140,1539,43]])
	return st.commit()

# ---------------------------------------------------------------- mesh of one strand
func _strand(ctrl: Array, w0: float, streak: float, front: int) -> void:
	# Catmull-Rom through the control points
	var pts: Array[Vector3] = []; var curl: Array[float] = []
	var n := ctrl.size()
	for i in n - 1:
		var p0: Vector3 = ctrl[maxi(i - 1, 0)][0]; var p1: Vector3 = ctrl[i][0]
		var p2: Vector3 = ctrl[i + 1][0]; var p3: Vector3 = ctrl[mini(i + 2, n - 1)][0]
		var steps := maxi(2, ceili(p1.distance_to(p2) / 0.007))
		for j in steps:
			var t := j / float(steps)
			var t2 := t * t; var t3 := t2 * t
			pts.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
			curl.append(lerpf(float(ctrl[i][1]), float(ctrl[i + 1][1]), t))
	pts.append(ctrl[n - 1][0]); curl.append(float(ctrl[n - 1][1]))
	# arc length
	var L := [0.0]
	for i in range(1, pts.size()): L.append(L[i - 1] + pts[i].distance_to(pts[i - 1]))
	var total: float = L[L.size() - 1]
	var phase := rng.randf()
	var colr := Color(streak, rng.randf(), 0.0, 1.0)
	var prevB := Vector3.ZERO
	var m := pts.size()
	for i in m:
		var p := pts[i]
		var T := (pts[mini(i + 1, m - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var hang := clampf((1.44 - p.y) / 0.61, 0.0, 1.0)
		var nh := ((p - C) / (R * R)).normalized()
		var rad := Vector3(p.x, 0.0, p.z - C.z).normalized()
		var O := nh.lerp(rad, hang).lerp(Vector3(0, 0, 1.0 if front >= 0 else -1.0), curl[i]).normalized()
		var B := T.cross(O)
		if B.length() < 0.15: B = prevB
		B = B.normalized()
		if prevB != Vector3.ZERO and B.dot(prevB) < 0.0: B = -B
		prevB = B
		var N2 := B.cross(T).normalized()
		var t: float = L[i] / total
		var w := w0 * (0.35 + 0.65 * smoothstep(0.0, 0.24, t)) * (1.0 - pow(t, 2.4))
		var th := maxf(w * 0.22, 0.00055)
		for s in SIDES:
			var a := TAU * s / SIDES
			var off := B * cos(a) * w * 0.5 + N2 * sin(a) * th * 0.5
			var nrm := (B * cos(a) / maxf(w, 0.0005) + N2 * sin(a) / th).normalized()
			st.set_color(colr); st.set_uv(Vector2(phase, t)); st.set_uv2(Vector2(hang * (0.4 + 0.6 * t), cos(a)))
			st.set_normal(nrm); st.add_vertex(p + off)
	for i in m - 1:
		for s in SIDES:
			var a := vbase + i * SIDES + s; var b := vbase + i * SIDES + (s + 1) % SIDES
			var c := a + SIDES; var d := b + SIDES
			st.add_index(a); st.add_index(b); st.add_index(c)     # outward-facing winding (outline pass culls front)
			st.add_index(b); st.add_index(d); st.add_index(c)
	vbase += m * SIDES
