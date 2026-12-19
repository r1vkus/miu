# Extra outfit pieces built in code (no outside assets): whale fin ears, maid headdress, half apron with a big back
# bow, whale tail, frilly ankle socks. Each is a toggle in the panel ("Strój") and part of some AI model styles
# (DeepSeek = the ocean maid: fins, headdress, apron, tail, white socks).
class_name Wardrobe
extends Node3D

var p: Props
var rig: Rig
var fins: Node3D
var headdress: Node3D
var apron: Node3D
var tail_pivot: Node3D
var tail: Node3D
var sock_frills: Array = []
var t := 0.0

const NAVY := Color("26337a")
const NAVY_D := Color("0f1636")
const WHITE := Color("f7f8fd")
const WHITE_L := Color(0.5, 0.54, 0.72)

func setup(props: Props) -> void:
	p = props; rig = props.rig
	_fins(); _headdress(); _apron(); _tail(); _sock_frills(); _sleeves()
	for n in [fins, headdress, apron, tail_pivot]: (n as Node3D).visible = false
	for f in sock_frills: (f as Node3D).visible = false

func _head_att() -> BoneAttachment3D:
	var att := BoneAttachment3D.new(); att.bone_name = Rig.B.head
	rig.skel.add_child(att); return att

func _local_root(att: Node3D, bone: String, at: Vector3, basis := Basis.IDENTITY) -> Node3D:
	var root := Node3D.new(); att.add_child(root)
	root.transform = rig.rest_g[rig.idx[bone]].affine_inverse() * Transform3D(basis, at)
	return root

# flat leaf/fin shape in the XY plane (root at origin, tip along +X), extruded to thickness d, with rounded sides
func _leaf(length: float, width: float, d: float, curve := 0.25, seg := 16) -> ArrayMesh:
	var top := []; var bot := []
	for i in seg + 1:
		var u := float(i) / seg
		var bend := curve * length * u * u                          # tip curls down a little
		var w := width * pow(sin(PI * minf(u * 1.05, 1.0)), 0.8) * (1.0 - 0.35 * u)
		top.append(Vector3(u * length, w * 0.62 - bend, 0)); bot.append(Vector3(u * length, -w * 0.38 - bend, 0))
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [1.0, -1.0]:
		var n := Vector3(0, 0, side)
		for i in seg:
			var q := [top[i], bot[i], bot[i + 1], top[i + 1]]
			var z := Vector3(0, 0, side * d * 0.5)
			var tris := [[0, 1, 2], [0, 2, 3]] if side < 0 else [[0, 2, 1], [0, 3, 2]]
			for tr in tris:
				for k in tr: st.set_normal(n); st.add_vertex((q[k] as Vector3) + z * (1.0 - 0.6 * float(i) / seg))
	# rim
	var rim: Array = top.duplicate(); var rb: Array = bot.duplicate(); rb.reverse(); rim.append_array(rb)
	for i in rim.size():
		var a: Vector3 = rim[i]; var b: Vector3 = rim[(i + 1) % rim.size()]
		var n := (b - a).cross(Vector3(0, 0, 1)).normalized()
		var za := Vector3(0, 0, d * 0.5); var zb := za
		for v in [a + za, a - za, b - zb, a + za, b - zb, b + zb]: st.set_normal(n); st.add_vertex(v)
	return st.commit()

# whale fin ears: navy outside, white fluffy lining, sticking out sideways like the reference
func _fins() -> void:
	var att := _head_att()
	var h: Vector3 = rig.rest_g[rig.idx.head].origin
	fins = _local_root(att, "head", h)
	var outer := p.toon(Color("537abe"), true, NAVY_D)
	var inner := p.toon(Color("d9efff"), false)
	inner.set_shader_parameter("unlit", 1.0)
	outer.set_shader_parameter("face_mode", 1.0)
	inner.set_shader_parameter("shade_color", Color(0.9, 0.91, 1.0)); inner.set_shader_parameter("shade_warm", Color(0.92, 0.94, 1.0))
	for sd in [-1.0, 1.0]:
		var root := Node3D.new(); fins.add_child(root)
		root.position = Vector3(sd * 0.103, 0.128, -0.022)
		# tip along +X; Euler YXZ: first droop (Z), then turn outwards and a bit back (Y)
		root.rotation_degrees = Vector3(0, 22.0 if sd > 0 else 158.0, 16.0)
		p.mesh(_leaf(0.105, 0.062, 0.016, 0.12), outer, root)
		p.mesh(_leaf(0.076, 0.036, 0.006, 0.12), inner, root, Vector3(0.016, -0.004, 0.01 if sd > 0 else -0.01))

# maid headdress: scalloped white frill on a navy band across the top of the head
var band: ShaderMaterial
func set_headband_color(color: Color) -> void:
	band.set_shader_parameter("base_color", color)
	band.next_pass.set_shader_parameter("base_color", color)
	band.next_pass.set_shader_parameter("line_color", color.darkened(0.55))

func _headdress() -> void:
	var att := _head_att()
	var h: Vector3 = rig.rest_g[rig.idx.head].origin
	headdress = _local_root(att, "head", h)
	var frill := p.toon_ink(WHITE)
	frill.set_shader_parameter("shade_color", Color(0.9, 0.91, 1.0)); frill.set_shader_parameter("shade_warm", Color(0.92, 0.94, 1.0))
	band = p.toon(NAVY, true, NAVY_D)
	var rx := 0.118; var ry := 0.168; var cy := 0.05; var cz := 0.05
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 48
	var inner := []; var outer := []
	for i in n + 1:
		var a := lerpf(PI * 0.14, PI * 0.86, float(i) / n)
		var c := Vector3(cos(a) * rx, cy + sin(a) * ry, cz)
		var out := Vector3(cos(a) / rx, sin(a) / ry, 0.0).normalized()
		var sc := 0.03 + 0.01 * absf(sin(float(i) * PI / 3.0))       # scallops
		inner.append(c); outer.append(c + out * sc + Vector3(0, 0, 0.012 + 0.004 * absf(sin(float(i) * PI / 3.0))))
	for i in n:
		var q := [inner[i], outer[i], outer[i + 1], inner[i + 1]]
		var nn: Vector3 = ((q[1] as Vector3) - (q[0] as Vector3)).cross((q[3] as Vector3) - (q[0] as Vector3)).normalized()
		for k in [0, 2, 1, 0, 3, 2]: st.set_normal(nn); st.add_vertex(q[k])     # clockwise = front
	p.mesh(st.commit(), frill, headdress)
	var pts := []
	for i in 25:
		var a := lerpf(PI * 0.12, PI * 0.88, float(i) / 24.0)
		pts.append(Vector3(cos(a) * rx, cy + sin(a) * ry, cz - 0.002))
	p.mesh(p._tube(pts, 0.0075), band, headdress)

# half apron over the skirt front, skinned exactly like the skirt so it follows the thighs, with a frilled hem
func _apron() -> void:
	apron = Node3D.new(); p.skirt_root.add_child(apron)
	var cloth := p.toon(WHITE, true, WHITE_L)
	cloth.set_shader_parameter("shade_color", Color(0.93, 0.94, 1.0))
	var panel := p.toon_ink(WHITE)
	panel.set_shader_parameter("shade_color", Color(0.93, 0.94, 1.0)); panel.set_shader_parameter("shade_warm", Color(0.92, 0.94, 1.0))
	# rings: y, rx, rz, z offset, pleat
	var rings := Props.lr([[0.86, 0.168, 0.128], [0.8, 0.196, 0.154], [0.75, 0.21, 0.167], [0.712, 0.22, 0.176]])
	var frill := Props.lr([[0.716, 0.222, 0.178], [0.697, 0.236, 0.19]])
	var edge := p.toon_ink(WHITE)                                    # own material: the ink lines need its pleat count
	edge.set_shader_parameter("shade_color", Color(0.93, 0.94, 1.0)); edge.set_shader_parameter("shade_warm", Color(0.92, 0.94, 1.0))
	panel.set_shader_parameter("ink_lines", Vector4(0, rings.size() - 1, 40, 0))
	edge.set_shader_parameter("ink_lines", Vector4(0, 1, 64, 1))
	for m in [panel, edge]: (m.next_pass as ShaderMaterial).set_shader_parameter("ink_scale", 0.0)
	_skinned_arc(rings, panel, 0.023, 40, 0.75, 0.0)
	_skinned_arc(frill, edge, 0.025, 64, 0.81, 0.004)
	# big bow at the back of the waist
	var att := BoneAttachment3D.new(); att.bone_name = Rig.B.hips; rig.skel.add_child(att)
	var bow := _local_root(att, "hips", Vector3(0, 0.86, -0.135), Basis(Vector3.UP, PI))
	apron.set_meta("bow", bow)
	var loop := SphereMesh.new(); loop.radius = 0.05; loop.height = 0.065; loop.radial_segments = 20; loop.rings = 10
	for sd in [-1.0, 1.0]:
		var l := p.mesh(loop, cloth, bow, Vector3(sd * 0.05, 0.006, 0.0), Vector3(0, 0, sd * -14.0))
		l.scale = Vector3(1.0, 0.7, 0.45)
		var tl := BoxMesh.new(); tl.size = Vector3(0.03, 0.15, 0.006)
		p.mesh(tl, cloth, bow, Vector3(sd * 0.03, -0.08, -0.004), Vector3(0, 0, sd * 10.0))
	var knot := SphereMesh.new(); knot.radius = 0.018; knot.height = 0.026
	p.mesh(knot, cloth, bow, Vector3(0, 0.004, 0.01))

# front arc of a ring set (angle 0 = front, +-half), skinned with the skirt's bones/weights
func _skinned_arc(rings: Array, mat: Material, grow: float, N: int, half: float, pleat: float) -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bones := PackedInt32Array([0, 1, 2, 0])
	var grid := []
	for r in rings:
		var row := []
		for k in N + 1:
			var ang := lerpf(-half, half, float(k) / N)
			var pl := pleat * (1.0 if k % 2 == 0 else -1.0)
			pl += (0.003 + 0.006 * smoothstep(0.0, 0.25, 0.86 - r[0])) * cos(ang * 23.0)
			row.append(Vector3(sin(ang) * (float(r[1]) + grow + pl), float(r[0]), cos(ang) * (float(r[2]) + grow + pl)))
		grid.append(row)
	for i in grid.size() - 1:
		for k in N:
			var q := [grid[i][k], grid[i + 1][k], grid[i + 1][k + 1], grid[i][k + 1]]
			var n: Vector3 = ((q[1] as Vector3) - (q[0] as Vector3)).cross((q[2] as Vector3) - (q[0] as Vector3)).normalized()
			for tr in [[0, 1, 2], [0, 2, 3]]:
				for j in [tr[0], tr[2], tr[1]]: st.set_uv([Vector2(k, i), Vector2(k, i + 1), Vector2(k + 1, i + 1), Vector2(k + 1, i)][j]); p._rv(st, q[j], n, true, bones, 0.87, Props.ly(0.668))     # clockwise = front
	var mi := MeshInstance3D.new(); mi.mesh = p.draped_mesh(st.commit().surface_get_arrays(0), true); mi.material_override = mat
	p.skirt_mis.append(mi)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	apron.add_child(mi)
	mi.skeleton = mi.get_path_to(rig.skel); mi.skin = p.skirt_skin; mi.extra_cull_margin = 0.4

# tapered tube (radius per point)
func _taper(pts: Array, radii: Array, seg := 12) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := []
	for i in pts.size():
		var c: Vector3 = pts[i]
		var tg: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var side := tg.cross(Vector3.UP if absf(tg.y) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(tg).normalized()
		var ring := []
		for k in seg + 1:
			var a := TAU * float(k) / seg
			var d := side * cos(a) + up * sin(a)
			ring.append([c + d * float(radii[i]), d])
		rings.append(ring)
	for i in rings.size() - 1:
		for k in seg:
			var q := [rings[i][k], rings[i + 1][k], rings[i + 1][k + 1], rings[i][k + 1]]
			for idx in [0, 1, 2, 0, 2, 3]: st.set_normal(q[idx][1]); st.add_vertex(q[idx][0])
	return st.commit()

# whale tail from the small of the back, sweeping down and out to her left so the fluke shows beside the legs
func _tail() -> void:
	var att := BoneAttachment3D.new(); att.bone_name = Rig.B.hips; rig.skel.add_child(att)
	var base := Vector3(0.0, 0.8, -0.1)
	tail_pivot = _local_root(att, "hips", base)
	tail = Node3D.new(); tail_pivot.add_child(tail)
	var mat := p.toon(Color("4267ae"), true, NAVY_D)
	mat.set_shader_parameter("face_mode", 1.0)
	var belly := p.toon(Color("8ea6e8"), true, NAVY_D)
	var c0 := Vector3.ZERO; var c1 := Vector3(0.06, -0.08, -0.13); var c2 := Vector3(0.25, -0.2, -0.13); var c3 := Vector3(0.33, -0.36, 0.0)
	var pts := []; var radii := []
	for i in 21:
		var u := float(i) / 20.0
		var a := c0.lerp(c1, u); var b := c1.lerp(c2, u); var c := c2.lerp(c3, u)
		pts.append(a.lerp(b, u).lerp(b.lerp(c, u), u))
		radii.append(lerpf(0.05, 0.017, pow(u, 0.8)))
	p.mesh(_taper(pts, radii), mat, tail)
	# lighter belly stripe slightly under the tail
	var bp := []; var br := []
	for i in range(2, 19):
		bp.append((pts[i] as Vector3) + Vector3(0, -0.012, 0.012)); br.append(float(radii[i]) * 0.72)
	p.mesh(_taper(bp, br, 10), belly, tail)
	# fluke: two lobes spread across the tail direction
	var end: Vector3 = pts[-1]; var tg: Vector3 = ((pts[-1] as Vector3) - (pts[-3] as Vector3)).normalized()
	var fl := Node3D.new(); tail.add_child(fl)
	fl.position = end
	fl.basis = Basis.looking_at(tg, Vector3.UP)
	for sd in [-1.0, 1.0]:
		# leaf lies flat (X 90), spreads sideways and sweeps back towards the body (Y)
		var lobe := Node3D.new(); fl.add_child(lobe)
		lobe.rotation_degrees = Vector3(90.0, -32.0 if sd > 0 else 212.0, 0)
		p.mesh(_leaf(0.102, 0.078, 0.014, -0.3), mat, lobe)

# frilled cuffs of the white ankle socks, on the lower legs
func _sock_frills() -> void:
	var foot_y: float = rig.rest_g[rig.idx.l_foot].origin.y
	var h := foot_y + 0.075
	var frill := p.toon_ink(WHITE)
	frill.set_shader_parameter("shade_color", Color(0.9, 0.91, 1.0)); frill.set_shader_parameter("shade_warm", Color(0.92, 0.94, 1.0))
	for s in ["l", "r"]:
		var att := BoneAttachment3D.new(); att.bone_name = Rig.B[s + "_ll"]; rig.skel.add_child(att)
		var knee: Vector3 = rig.rest_g[rig.idx[s + "_ll"]].origin; var ankle: Vector3 = rig.rest_g[rig.idx[s + "_foot"]].origin
		var c := knee.lerp(ankle, clampf((knee.y - h) / maxf(knee.y - ankle.y, 0.01), 0.0, 1.0))
		var root := _local_root(att, s + "_ll", c)
		var rings := [[0.012, 0.037, 0.037, 0.0, 0.0], [-0.004, 0.047, 0.047, 0.0, 0.004], [-0.012, 0.052, 0.052, 0.0, 0.006]]
		p.mesh(p._ring_mesh(rings, 0, 2, 0.0, 40), frill, root)
		sock_frills.append(root)

# Bell sleeves. Each cuff and the folded fabric share a forearm attachment.
var sleeves: Array[Node3D] = []
var sleeve_mat: ShaderMaterial
var braid: ShaderMaterial
func _sleeves() -> void:
	sleeve_mat = p.toon_ink(NAVY)
	sleeve_mat.set_shader_parameter("shade_color", Color("c5c6e1"))
	var cuff := p.toon_ink(WHITE)
	cuff.set_shader_parameter("shade_color", Color("d9dced"))
	braid = p.toon_ink(Color("edc471"))
	for side in ["l", "r"]:
		var key: String = side + "_la"
		var att := BoneAttachment3D.new(); att.bone_name = Rig.B[key]
		rig.skel.add_child(att)
		var elbow: Vector3 = rig.rest_g[rig.idx[key]].origin
		var wrist: Vector3 = rig.rest_g[rig.idx[side + "_hand"]].origin
		var basis := Basis(Quaternion(Vector3.DOWN, (wrist - elbow).normalized()))
		var root := _local_root(att, key, elbow, basis)
		sleeves.append(root)
		var rings := [[0.033,0.015,0.015,0,0], [0.012,0.036,0.036,0,0],
			[-0.06,0.044,0.044,0,0], [-0.143,0.053,0.053,0,0.002],
			[-0.166,0.049,0.049,0,0.002], [-0.174,0.045,0.045,0,0.002],
			[-0.185,0.037,0.037,0,0], [-0.204,0.034,0.034,0,0], [-0.213,0.04,0.04,0,0.003]]
		for section in [[0,4,sleeve_mat],[4,5,braid],[5,6,sleeve_mat],[6,8,cuff]]:
			p.mesh(p._ring_mesh(rings, section[0], section[1], 0, 24), section[2], root)

func set_sleeves(on: bool, color: Color) -> void:
	for node in sleeves: node.visible = on
	sleeve_mat.set_shader_parameter("base_color", color)
	braid.set_shader_parameter("base_color", Color("45bea6") if color.r > 0.9 else Color("edc471"))

func set_parts(fin: bool, head: bool, apr: bool, tl: bool, socks: bool) -> void:
	fins.visible = fin; headdress.visible = head; tail_pivot.visible = tl
	apron.visible = apr
	if apron.has_meta("bow"): (apron.get_meta("bow") as Node3D).visible = apr
	for f in sock_frills: (f as Node3D).visible = socks

func tick(dt: float) -> void:
	if not tail_pivot.visible: return
	t += dt
	# lazy swish, a bit more while she's dragged
	var drag: float = clampf(rig.drag_vel.length() * 0.0004, 0.0, 0.6)
	tail.rotation = Vector3(sin(t * 1.1) * 0.05, sin(t * 1.6) * (0.12 + drag), sin(t * 0.9 + 1.0) * 0.04)
