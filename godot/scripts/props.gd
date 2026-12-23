# Props built from primitives in Iskra's toon style: glasses, holo code screen + keyboard, magnifier, cocoa mug.
# Each prop pops in/out (spring scale) and is placed every frame from the rig's hand/head bones.
class_name Props
extends Node3D

const TOON := preload("res://shaders/toon_opaque.gdshader")
const TRANS := preload("res://shaders/toon_trans.gdshader")
const OUTLINE := preload("res://shaders/toon_outline.gdshader")
const HOLO := preload("res://shaders/holo.gdshader")

const TERRA := Color("d97757")
const TERRA_D := Color("a8553a")
const CREAM := Color("f6efe4")
const INK := Color("3b2b2f")

var rig: Rig
var items := {}        # name -> {node, want, s, v}
var glasses_att: BoneAttachment3D
var holo_screen_mat: ShaderMaterial
var holo_keys_mat: ShaderMaterial

func toon(c: Color, outline := true, line := Color(0.22, 0.14, 0.16)) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = TOON
	m.set_shader_parameter("base_color", c)
	m.set_shader_parameter("shade_color", Color(0.78, 0.68, 0.78))
	if outline:
		var o := ShaderMaterial.new(); o.shader = OUTLINE
		o.set_shader_parameter("base_color", c)
		o.set_shader_parameter("line_color", line)
		o.set_shader_parameter("width_px", 1.3)
		m.next_pass = o
	rig.materials.all_materials.append(m)
	return m

# parts that are plain in the soft style but still get the black line in the ink style (sleeves, frills, headband)
func toon_ink(c: Color) -> ShaderMaterial:
	var m := toon(c, true)
	(m.next_pass as ShaderMaterial).set_shader_parameter("width_px", 0.0)
	return m

func mesh(m: Mesh, mat: Material, parent: Node3D, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = m; mi.material_override = mat
	mi.position = pos; mi.rotation_degrees = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi); return mi

func setup(r: Rig) -> void:
	rig = r
	_glasses(); _holo(); _magnifier(); _mug(); _popcorn()
	for k in items: items[k].node.visible = false
	_hairclip()
	_skirt()
	_ears()
	_choker()
	_headphones()
	_hairbow()

func _add(name: String, n: Node3D) -> void:
	items[name] = {"node": n, "want": false, "s": 0.0, "v": 0.0}

func _glasses() -> void:
	var sk := rig.skel
	glasses_att = BoneAttachment3D.new()
	glasses_att.bone_name = Rig.B.head
	sk.add_child(glasses_att)
	var root := Node3D.new(); glasses_att.add_child(root)
	var head_g: Transform3D = rig.rest_g[rig.idx.head]
	var le: Vector3 = rig.rest_g[rig.idx.l_eye].origin if rig.idx.has("l_eye") else head_g.origin + Vector3(0.03, 0.06, 0.05)
	var re: Vector3 = rig.rest_g[rig.idx.r_eye].origin if rig.idx.has("r_eye") else head_g.origin + Vector3(-0.03, 0.06, 0.05)
	# Eye joints sit well behind the corneas and nearer the centre than the pupils.
	var gap := le.distance_to(re) * 1.87
	var r := gap * 0.425
	var center := (le + re) * 0.5 + Vector3(0, 0.0, 0.095)
	# glasses live in head-bone space
	root.transform = head_g.affine_inverse() * Transform3D(Basis.IDENTITY, center)
	var frame := toon(Color("26304e"), false)
	for s in [-1.0, 1.0]:
		var t := TorusMesh.new(); t.inner_radius = r * 0.89; t.outer_radius = r; t.rings = 24; t.ring_segments = 6
		mesh(t, frame, root, Vector3(s * gap * 0.5, 0, 0), Vector3(90, 0, 0))
		var lens := SphereMesh.new(); lens.radius = r * 0.92; lens.height = r * 1.84
		var lm := ShaderMaterial.new(); lm.shader = TRANS
		lm.set_shader_parameter("base_color", Color(1.0, 0.95, 0.9, 0.08))
		lm.set_shader_parameter("rim_strength", 0.0)
		mesh(lens, lm, root, Vector3(s * gap * 0.5, 0, -0.001)).scale.z = 0.04
		var arm := BoxMesh.new(); arm.size = Vector3(0.004, 0.004, 0.085)
		mesh(arm, frame, root, Vector3(s * (gap * 0.5 + r * 0.95), 0.002, -0.045))
	var bridge := BoxMesh.new(); bridge.size = Vector3(gap - r * 1.8, 0.004, 0.004)
	mesh(bridge, frame, root, Vector3(0, r * 0.25, 0))
	_add("glasses", root)

func _holo() -> void:
	var root := Node3D.new(); rig.skel.add_child(root)
	holo_screen_mat = ShaderMaterial.new(); holo_screen_mat.shader = HOLO
	holo_screen_mat.set_shader_parameter("mode", 0.0)
	var scr := QuadMesh.new(); scr.size = Vector2(0.34, 0.22)
	var s := mesh(scr, holo_screen_mat, root, Vector3(0, 0.0, 0), Vector3(0, 0, 0))
	s.name = "screen"
	holo_keys_mat = ShaderMaterial.new(); holo_keys_mat.shader = HOLO
	holo_keys_mat.set_shader_parameter("mode", 1.0)
	var kb := QuadMesh.new(); kb.size = Vector2(0.38, 0.14)
	var k := mesh(kb, holo_keys_mat, root, Vector3.ZERO, Vector3(-63, 0, 0))
	k.name = "keys"
	_add("laptop", root)

func _magnifier() -> void:
	var root := Node3D.new(); rig.skel.add_child(root)
	var ring := TorusMesh.new(); ring.inner_radius = 0.043; ring.outer_radius = 0.05; ring.rings = 32; ring.ring_segments = 8
	mesh(ring, toon(Color("c9a15b"), true, Color(0.3, 0.2, 0.1)), root, Vector3(0, 0.11, 0), Vector3(90, 0, 0))
	var lens := QuadMesh.new(); lens.size = Vector2(0.088, 0.088)
	var lm := ShaderMaterial.new(); lm.shader = TRANS
	lm.set_shader_parameter("base_color", Color(0.75, 0.9, 1.0, 0.28))
	lm.set_shader_parameter("rim_strength", 0.0)
	mesh(lens, lm, root, Vector3(0, 0.11, 0))
	var handle := CylinderMesh.new(); handle.top_radius = 0.009; handle.bottom_radius = 0.011; handle.height = 0.075
	mesh(handle, toon(TERRA_D), root, Vector3(0, 0.025, 0))
	_add("magnifier", root)

func _mug() -> void:
	var root := Node3D.new(); rig.skel.add_child(root)
	var body := CylinderMesh.new(); body.top_radius = 0.034; body.bottom_radius = 0.03; body.height = 0.075
	mesh(body, toon(CREAM), root)
	var band := CylinderMesh.new(); band.top_radius = 0.0345; band.bottom_radius = 0.033; band.height = 0.018
	mesh(band, toon(TERRA, false), root, Vector3(0, 0.008, 0))
	var cocoa := CylinderMesh.new(); cocoa.top_radius = 0.03; cocoa.bottom_radius = 0.03; cocoa.height = 0.002
	mesh(cocoa, toon(Color("7a4a35"), false), root, Vector3(0, 0.03, 0))
	var h := TorusMesh.new(); h.inner_radius = 0.012; h.outer_radius = 0.019
	mesh(h, toon(CREAM), root, Vector3(0.037, 0, 0), Vector3(90, 0, 0))
	_add("mug", root)

# 23.12 YouTube: striped popcorn bucket (red / cream panels, a heap of puffs on top)
func _popcorn() -> void:
	var root := Node3D.new(); rig.skel.add_child(root)
	var h := 0.088; var r0 := 0.038; var r1 := 0.052
	var body := CylinderMesh.new(); body.bottom_radius = r0; body.top_radius = r1; body.height = h; body.radial_segments = 24
	mesh(body, toon(CREAM), root)
	var red := toon(Color("d9453b"), false)
	var tilt := rad_to_deg(atan((r1 - r0) / h))
	for i in 6:
		var a := TAU * (float(i) + 0.25) / 6.0
		var strip := BoxMesh.new(); strip.size = Vector3(0.023, h * 1.01, 0.003)
		var rm := (r0 + r1) * 0.5 + 0.0012
		var mi := mesh(strip, red, root, Vector3(sin(a) * rm, 0, cos(a) * rm))
		mi.rotation = Vector3(0, a, 0); mi.rotate_object_local(Vector3.RIGHT, deg_to_rad(-tilt))
	var rim := TorusMesh.new(); rim.inner_radius = r1 - 0.003; rim.outer_radius = r1 + 0.002; rim.rings = 24; rim.ring_segments = 6
	mesh(rim, red, root, Vector3(0, h * 0.5, 0))
	var puff := toon(Color("f8e6a8"))
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	for i in 16:
		var a := rng.randf() * TAU; var rr := sqrt(rng.randf()) * (r1 - 0.008)
		var sp := SphereMesh.new(); var pr := rng.randf_range(0.009, 0.013); sp.radius = pr; sp.height = pr * 2.0
		sp.radial_segments = 10; sp.rings = 6
		mesh(sp, puff, root, Vector3(cos(a) * rr, h * 0.5 + 0.004 + (1.0 - rr / r1) * 0.016 + rng.randf() * 0.006, sin(a) * rr))
	_add("popcorn", root)

func want(list: Array) -> void:
	for k in items: items[k].want = list.has(k) or (k == "glasses" and always_glasses)

# pleated skirt over the shorts (outfit option): graphite with a terracotta hem, sways a little, hidden when sitting
var skirt_root: Node3D
var skirt_hem: ShaderMaterial
var skirt_on := true
var skirt_sway := Vector2.ZERO
var skirt_sway_v := Vector2.ZERO
var sway_bone := -1
var skin_bones: Array = []
var leg_x: Array = [0.08, -0.08]
var skirt_skin: Skin

var skirt_mis: Array = []

func _skinned(m: ArrayMesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = m; mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skirt_root.add_child(mi)
	mi.skeleton = mi.get_path_to(rig.skel); mi.skin = skirt_skin
	# skinned bounds come from the rest mesh; grow them so a raised thigh never gets culled
	mi.extra_cull_margin = 0.4
	skirt_mis.append(mi)
	return mi

# skin weights of a skirt vertex (rest, skeleton space): top = sway bone, lower = mostly the thigh on its side
func _skirt_w(v: Vector3, y_top: float, y_hem: float, rx: float) -> PackedFloat32Array:
	var t := clampf((y_top - v.y) / (y_top - y_hem), 0.0, 1.0)
	# front (+z, towards the camera) rides on the thighs, the back mostly hangs from the hips
	var fz := clampf(v.z / 0.17, -1.0, 1.0)
	# ...but the middle strip between the thighs sags down instead (covers the gap when she sits)
	var mid := lerpf(0.15, 1.0, smoothstep(0.015, 0.07, absf(v.x)))
	var legs := 0.92 * pow(t, 1.15) * lerpf(0.06, 1.0, smoothstep(0.15, 0.9, fz)) * mid
	var sx := v.x / maxf(rx, 0.01)
	var sl := clampf(0.5 + 0.9 * sx * signf(float(leg_x[0])), 0.04, 1.0)
	var sr := clampf(0.5 + 0.9 * sx * signf(float(leg_x[1])), 0.04, 1.0)
	return PackedFloat32Array([1.0 - legs, legs * sl / (sl + sr), legs * sr / (sl + sr), 0.0])

# knee-length A-line dress skirt (whale maid look): every ring height is stretched down from the waist, and flares a bit
const SKIRT_K := 1.55
static func lr(rings: Array) -> Array:
	var out := []
	for r in rings:
		var t := clampf((0.87 - float(r[0])) / 0.2, 0.0, 1.0)
		var q: Array = r.duplicate(); q[0] = 0.87 - (0.87 - float(r[0])) * SKIRT_K
		q[1] = float(r[1]) * (1.0 + 0.16 * t); q[2] = float(r[2]) * (1.0 + 0.1 * t)
		out.append(q)
	return out
static func ly(y: float) -> float: return 0.87 - (0.87 - y) * SKIRT_K

func _skirt() -> void:
	# skinned to the skeleton: the top follows the hips (through a small "sway" bone for drag wobble), the lower part
	# follows the thighs, so a leg swinging forward or sitting down takes the cloth with it instead of poking through
	var sk := rig.skel
	skirt_root = Node3D.new(); sk.add_child(skirt_root)
	var hips_i: int = rig.idx.hips
	sway_bone = sk.find_bone("Iskra_SkirtSway")
	if sway_bone < 0:
		sway_bone = sk.add_bone("Iskra_SkirtSway")
		sk.set_bone_parent(sway_bone, hips_i)
		var piv := Vector3(0, 0.87, 0.0)
		sk.set_bone_rest(sway_bone, Transform3D(Basis.IDENTITY, rig.rest_g[hips_i].affine_inverse() * piv))
		sk.reset_bone_pose(sway_bone)
	skin_bones = [sway_bone, rig.idx.l_ul, rig.idx.r_ul]
	leg_x = [float(rig.rest_g[rig.idx.l_ul].origin.x), float(rig.rest_g[rig.idx.r_ul].origin.x)]
	skirt_skin = Skin.new()
	for b in skin_bones: skirt_skin.add_bind(b, sk.get_bone_global_rest(b).affine_inverse())
	# rings: y, rx, rz, cz, pleat depth
	# starts hidden under the long T-shirt (hem at y~0.83, rx 0.174, rz 0.129) and flares out below it
	var rings := [[0.87, 0.15, 0.112, 0.0, 0.0], [0.83, 0.189, 0.149, 0.0, 0.006], [0.78, 0.201, 0.159, 0.0, 0.015],
		[0.735, 0.212, 0.165, 0.0, 0.024], [0.705, 0.22, 0.172, 0.0, 0.028], [0.688, 0.224, 0.176, 0.0, 0.029]]
	rings = lr(rings)
	var hem_from := 4
	var body := _ring_mesh(rings, 0, hem_from, 0.03, 56, true)
	var hem := _ring_mesh(rings, hem_from, rings.size() - 1, 0.03, 56, true)
	var cloth := toon(Color("4b4456"), true, Color(0.14, 0.11, 0.15))
	cloth.set_shader_parameter("shade_color", Color(0.7, 0.64, 0.78))
	skirt_cloth = cloth
	cloth.set_shader_parameter("ink_lines", Vector4(2, hem_from, 0, 0))
	(cloth.next_pass as ShaderMaterial).set_shader_parameter("width_px", 0.7)
	(cloth.next_pass as ShaderMaterial).set_shader_parameter("ink_scale", 0.0)
	skirt_hem = _acc(toon(TERRA, true, Color(0.3, 0.1, 0.06)))
	(skirt_hem.next_pass as ShaderMaterial).set_shader_parameter("ink_scale", 0.0)
	skirt_hem.set_shader_parameter("ink_lines", Vector4(0, 1, 0, 0))
	_skinned(body, cloth); _skinned(hem, skirt_hem)
	# white petticoat frill peeking out under the hem (fine zigzag = ruffles)
	var frill_rings := lr([[0.7, 0.198, 0.15, 0.0, 0.004], [0.684, 0.205, 0.157, 0.0, 0.008], [0.662, 0.222, 0.174, 0.0, 0.012]])     # stays inside the hem pleats, else it pokes through
	var frill := toon(Color("eef3ff"), true, Color(0.45, 0.32, 0.3))
	(frill.next_pass as ShaderMaterial).set_shader_parameter("width_px", 0.6)
	(frill.next_pass as ShaderMaterial).set_shader_parameter("ink_scale", 0.0)
	frill.set_shader_parameter("ink_lines", Vector4(0, 2, 0, 0))
	_skinned(_ring_mesh(frill_rings, 0, 2, 0.0, 96, true), frill)
	_bow()

# terracotta ribbon bow at the collar
func _bow() -> void:
	var att := BoneAttachment3D.new(); att.bone_name = Rig.B.uchest if Rig.B.has("uchest") and rig.idx.has("uchest") else Rig.B.chest
	rig.skel.add_child(att)
	var bone := "uchest" if rig.idx.has("uchest") else "chest"
	var neck: Vector3 = rig.rest_g[rig.idx.neck].origin
	var root := Node3D.new(); att.add_child(root)
	root.transform = rig.rest_g[rig.idx[bone]].affine_inverse() * Transform3D(Basis.IDENTITY, neck + BOW_OFF)
	var mat := _acc(toon(TERRA, true, Color(0.3, 0.1, 0.06)))
	var loop := SphereMesh.new(); loop.radius = 0.028; loop.height = 0.036; loop.radial_segments = 16; loop.rings = 8
	for sd in [-1.0, 1.0]:
		var l := mesh(loop, mat, root, Vector3(sd * 0.026, 0.0, 0.0), Vector3(0, 0, sd * -18.0))
		l.scale = Vector3(1.0, 0.72, 0.6)
		var tail := BoxMesh.new(); tail.size = Vector3(0.014, 0.05, 0.005)
		mesh(tail, mat, root, Vector3(sd * 0.012, -0.03, 0.004), Vector3(0, 0, sd * 14.0))
	var knot := SphereMesh.new(); knot.radius = 0.01; knot.height = 0.016
	mesh(knot, _acc(toon(TERRA_D, true, Color(0.3, 0.1, 0.06)), 0.78), root, Vector3(0, 0, 0.01))
	bow_root = root

var bow_root: Node3D
# cat ears (option): outer in hair colour, pink inside, flick now and then
var ears: Array = []
var ear_outer: ShaderMaterial
var ear_flick := 0.0
var ear_next := 4.0
var ear_side := 0

func _ears() -> void:
	var att := BoneAttachment3D.new(); att.bone_name = Rig.B.head
	rig.skel.add_child(att)
	var head_g: Transform3D = rig.rest_g[rig.idx.head]
	ear_outer = toon(Color("8d604b"), true, Color(0.25, 0.15, 0.13))
	var inner := toon(Color("f4b9b4"), false)
	for sd in [-1.0, 1.0]:
		var pivot := Node3D.new(); att.add_child(pivot)
		var pos: Vector3 = head_g.origin + EAR_OFF * Vector3(sd, 1, 1)
		pivot.transform = head_g.affine_inverse() * Transform3D(Basis.from_euler(Vector3(deg_to_rad(-8), 0, deg_to_rad(-sd * 26.0))), pos)
		mesh(_ear_mesh(0.078, 0.092, 0.03), ear_outer, pivot)
		mesh(_ear_mesh(0.05, 0.064, 0.008), inner, pivot, Vector3(0.002, 0.01, 0.026))
		ears.append(pivot)
	set_ears(false)

# black choker with a small terracotta sparkle tag (like the reference girl's choker + tag, in Claude colours)
var choker_root: Node3D
func _choker() -> void:
	var att := BoneAttachment3D.new(); att.bone_name = Rig.B.neck
	rig.skel.add_child(att)
	var neck_g: Transform3D = rig.rest_g[rig.idx.neck]
	var root := Node3D.new(); att.add_child(root)
	root.transform = neck_g.affine_inverse() * Transform3D(Basis.IDENTITY, neck_g.origin + CHOKER_OFF)
	var band := TorusMesh.new(); band.inner_radius = CHOKER_R; band.outer_radius = CHOKER_R + 0.009; band.rings = 24; band.ring_segments = 6
	var bm := mesh(band, toon(Color("231c22"), true, Color(0.08, 0.05, 0.07)), root)
	bm.scale = Vector3(1.0, 1.6, 0.92)
	var ring := TorusMesh.new(); ring.inner_radius = 0.005; ring.outer_radius = 0.008; ring.rings = 12; ring.ring_segments = 6
	mesh(ring, toon(Color("c9c2b8"), false), root, Vector3(0, -0.009, CHOKER_R * 0.92 + 0.006), Vector3(90, 0, 0))
	var tag := _star_mesh(0.016, 0.006, 0.005)
	mesh(tag, _acc(toon(TERRA, true, Color(0.3, 0.1, 0.06))), root, Vector3(0, -0.026, CHOKER_R * 0.92 + 0.01))
	choker_root = root

func set_choker(on: bool) -> void:
	if choker_root: choker_root.visible = on

const CHOKER_OFF := Vector3(0.0, 0.052, 0.004)
const CHOKER_R := 0.04

const EAR_OFF := Vector3(0.068, 0.172, -0.01)

func _ear_mesh(w: float, h: float, d: float) -> ArrayMesh:
	# soft triangular cat ear: front face, back face, sides
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := Vector3(-w * 0.5, 0, 0); var b := Vector3(w * 0.5, 0, 0); var c := Vector3(0.006, h, -d * 0.3)
	var f := Vector3(0, h * 0.28, d)     # bulge forward
	var k := Vector3(0, h * 0.28, -d * 0.6)
	for tri in [[a, f, c], [f, b, c], [a, b, f], [a, c, k], [k, c, b], [a, k, b]]:
		var n: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
		if n.dot((tri[0] + tri[1] + tri[2]) / 3.0 - Vector3(0, h * 0.3, 0)) < 0.0: n = -n     # always point outwards
		for v in tri: st.set_normal(n); st.add_vertex(v)
	return st.commit()

func set_ears(on: bool) -> void:
	for e in ears: (e as Node3D).visible = on

func set_ear_color(c: Color) -> void:
	if ear_outer:
		ear_outer.set_shader_parameter("base_color", c)
		(ear_outer.next_pass as ShaderMaterial).set_shader_parameter("base_color", c)
const BOW_OFF := Vector3(0.0, -0.086, 0.142)

# Deform the skirt and its trims together when seated.
func _ring_mesh(rings: Array, a: int, b: int, pleat_shift: float, N := 56, skinned := false) -> ArrayMesh:
	if not skinned: return _ring_mesh1(rings, a, b, pleat_shift, N, false, 1.0)
	var base := _ring_mesh1(rings, a, b, pleat_shift, N, true, 1.0).surface_get_arrays(0)
	return draped_mesh(base)

# Sew one continuous seated surface across both knees. Pre-compensate for the
# thigh rotation already applied by skinning, so transitions still use the rig.
func draped_mesh(base: Array, apron_layer := false) -> ArrayMesh:
	var verts: PackedVector3Array = base[Mesh.ARRAY_VERTEX].duplicate()
	var normals: PackedVector3Array = base[Mesh.ARRAY_NORMAL].duplicate()
	var weights: PackedFloat32Array = base[Mesh.ARRAY_WEIGHTS]
	var thigh := Basis(Vector3.RIGHT, deg_to_rad(-84.0))
	var hip: Vector3 = rig.rest_g[rig.idx.l_ul].origin
	for i in verts.size():
		var v := verts[i]
		var front := smoothstep(-0.15, 0.1, v.z)
		var t := clampf((0.87 - v.y) / (0.87 - ly(0.668)), 0.0, 1.0)
		var w := weights[4 * i + 1] + weights[4 * i + 2]
		var skin := Basis(Vector3.RIGHT, Vector3.UP.lerp(thigh.y, w), Vector3.BACK.lerp(thigh.z, w))
		var fold := smoothstep(0.45, 1.0, t) * (0.004 * cos(v.x * 69.0) + 0.028 * absf(v.x) / 0.23)
		var arc := 0.87 + 0.098 * sin(PI * t) - 0.075 * smoothstep(0.57, 0.90, t) + fold
		var z := v.z * (1.0 - t * 0.64) + t * 0.41 - 0.075 * t * smoothstep(0.11, 0.25, absf(v.x))
		var goal := Vector3(v.x * (1.0 - t * 0.12), arc, z)
		if apron_layer: goal += Vector3(0, 0.018, 0.022)
		verts[i] = hip + skin.inverse() * (v.lerp(goal, front) - hip)
		var normal := Vector3(v.x * 2.0, 1.0 - t, smoothstep(0.55, 1.0, t)).normalized()
		normals[i] = (skin.inverse() * normals[i].lerp(normal, front)).normalized()
	var bs := []; bs.resize(Mesh.ARRAY_MAX)
	bs[Mesh.ARRAY_VERTEX] = verts; bs[Mesh.ARRAY_NORMAL] = normals
	var am := ArrayMesh.new(); am.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	am.add_blend_shape("seated")
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, base, [bs])
	return am

func _ring_mesh1(rings: Array, a: int, b: int, pleat_shift: float, N: int, skinned: bool, pleat_mul: float) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bones := PackedInt32Array([0, 1, 2, 0])
	var y_top := 0.87; var y_hem := ly(0.668)
	# N/2 pleats, 2 verts each
	var grid := []
	for ri in range(a, b + 1):
		var r: Array = rings[ri]
		var row := []
		for k in N + 1:
			var ang := TAU * float(k) / N
			var pl: float = r[4] * 0.48 * pleat_mul * (1.0 if k % 2 == 0 else -1.0)
			row.append(Vector3(sin(ang) * (r[1] + pl), r[0], r[3] + cos(ang) * (r[2] + pl)))
		grid.append(row)
	for i in grid.size() - 1:
		for k in N:
			var p00: Vector3 = grid[i][k]; var p01: Vector3 = grid[i][k + 1]
			var p10: Vector3 = grid[i + 1][k]; var p11: Vector3 = grid[i + 1][k + 1]
			for tri in [[p00, p10, p11], [p00, p11, p01]]:
				var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
				var uv := [Vector2(k, i), Vector2(k, i + 1), Vector2(k + 1, i + 1)] if tri[1] == p10 else [Vector2(k, i), Vector2(k + 1, i + 1), Vector2(k + 1, i)]
				for j in [0, 2, 1]: st.set_uv(uv[j]); _rv(st, tri[j], n, skinned, bones, y_top, y_hem)     # one side, clockwise = Godot front face (shaders draw both sides)
	return st.commit()

func _rv(st: SurfaceTool, v: Vector3, n: Vector3, skinned: bool, bones: PackedInt32Array, y_top: float, y_hem: float) -> void:
	st.set_normal(n)
	if skinned: st.set_bones(bones); st.set_weights(_skirt_w(v, y_top, y_hem, 0.22))
	st.add_vertex(v)

func set_skirt(on: bool) -> void:
	skirt_on = on
	if skirt_root: skirt_root.visible = on

func tick(dt: float, typing: float) -> void:
	dt = minf(dt, 0.05)
	if ears.size() == 2 and (ears[0] as Node3D).visible:
		ear_next -= dt
		if ear_next <= 0.0: ear_next = randf_range(3.0, 9.0); ear_flick = 1.0; ear_side = randi() % 3
		ear_flick = maxf(0.0, ear_flick - dt * 4.0)
		for i in 2:
			var amt := sin(ear_flick * PI) * 14.0 if (ear_side == 2 or ear_side == i) else 0.0
			for ch in (ears[i] as Node3D).get_children(): (ch as Node3D).rotation_degrees.x = -amt
	if skirt_root and skirt_on:
		var target := Vector2(clampf(rig.drag_vel.y * 0.0006, -0.3, 0.3), clampf(-rig.drag_vel.x * 0.0006, -0.3, 0.3))
		skirt_sway_v += ((target - skirt_sway) * 60.0 - skirt_sway_v * 7.0) * dt
		skirt_sway += skirt_sway_v * dt
		var sit := smoothstep(0.0, 1.0, maxf(rig.seated_cur, rig.cur.sit))
		for mi in skirt_mis: (mi as MeshInstance3D).set_blend_shape_value(0, sit)
		if sway_bone >= 0: rig.skel.set_bone_pose_rotation(sway_bone, Quaternion.from_euler(Vector3(skirt_sway.x, 0, skirt_sway.y)))
	for k in items:
		var it: Dictionary = items[k]
		var g := 1.0 if it.want else 0.0
		var w := 16.0
		it.v += ((g - it.s) * w * w - it.v * 2.0 * w * 0.55) * dt     # slightly bouncy pop
		it.s += it.v * dt
		if not it.want and it.s < 0.02: it.s = 0.0; it.v = 0.0
		var n: Node3D = it.node
		n.visible = it.s > 0.01
		if not n.visible: continue
		var sc := maxf(it.s, 0.001)
		match k:
			"laptop": _place_laptop(n, sc, typing)
			"magnifier": _place_magnifier(n, sc)
			"mug": _place_mug(n, sc)
			"popcorn": _place_popcorn(n, sc)
			"glasses": n.scale = Vector3.ONE * sc
	holo_screen_mat.set_shader_parameter("alpha", clampf(items.laptop.s, 0.0, 1.0))
	holo_keys_mat.set_shader_parameter("alpha", clampf(items.laptop.s, 0.0, 1.0))
	holo_keys_mat.set_shader_parameter("typing", typing)

func _skel_pos(key: String) -> Vector3:
	return rig.skel.get_bone_global_pose(rig.idx[key]).origin

var compact := false
func _place_laptop(n: Node3D, sc: float, _typing: float) -> void:
	var lh := _skel_pos("l_hand"); var rh := _skel_pos("r_hand")
	var mid := (lh + rh) * 0.5
	mid += Vector3(0, 0.015, 0.16) * rig.seated_cur
	var chest := _skel_pos("uchest") if rig.idx.has("uchest") else _skel_pos("chest")
	var keys: Node3D = n.get_node("keys"); var scr: Node3D = n.get_node("screen")
	n.position = Vector3.ZERO; n.rotation = Vector3.ZERO
	keys.position = mid + Vector3(0, -0.055, 0.1)
	keys.scale = Vector3.ONE * sc
	# code screen floats beside her, angled to the viewer
	scr.position = Vector3(chest.x - 0.38, chest.y + 0.02 + sin(rig.t * 1.3) * 0.008, chest.z + 0.12)
	scr.rotation_degrees = Vector3(0, 28, 0)
	scr.scale = Vector3.ONE * sc
	if compact:
		scr.position = _skel_pos("head") + Vector3(-0.15, 0.404, 0.012)
		scr.scale *= 0.71
		scr.rotation_degrees = Vector3(0, 9, 4)

func _place_magnifier(n: Node3D, sc: float) -> void:
	var h := _skel_pos("r_hand"); var e := _skel_pos("r_la")
	var axis := (h - e).normalized()
	var fwd := Vector3(0, 0, 1)
	var x := axis.cross(fwd).normalized(); var z := x.cross(axis).normalized()
	n.transform = Transform3D(Basis(x, axis, z), h + axis * 0.02)
	n.scale = Vector3.ONE * sc

func _place_mug(n: Node3D, sc: float) -> void:
	var lh := _skel_pos("l_hand"); var rh := _skel_pos("r_hand")
	n.transform = Transform3D(Basis.IDENTITY, (lh + rh) * 0.5 + Vector3(0, 0.0, 0.03))
	n.scale = Vector3.ONE * sc

func _place_popcorn(n: Node3D, sc: float) -> void:
	var lh := _skel_pos("l_hand"); var rh := _skel_pos("r_hand")
	var p := lh.lerp(rh, 0.2) + Vector3(0, -0.005, 0.035)
	n.transform = Transform3D(Basis.IDENTITY.rotated(Vector3.UP, 0.3), p)
	n.scale = Vector3.ONE * sc

# signature accessory: terracotta sparkle hair clip on her left bangs (always on)
func _hairclip() -> void:
	var att := BoneAttachment3D.new(); att.bone_name = Rig.B.head
	rig.skel.add_child(att)
	var head_g: Transform3D = rig.rest_g[rig.idx.head]
	var le: Vector3 = rig.rest_g[rig.idx.l_eye].origin
	var root := Node3D.new(); att.add_child(root)
	var pos := le + Vector3(0.053, 0.078, 0.102)
	root.transform = head_g.affine_inverse() * Transform3D(Basis.from_euler(Vector3(deg_to_rad(-12), deg_to_rad(28), deg_to_rad(-18))), pos)
	var star := _star_mesh(0.03, 0.009, 0.008)
	clip_mat = toon(Color("9fc0ff"), true, Color(0.12, 0.18, 0.42))      # pale-blue star clip (whale-chan palette)
	clip_mat.set_shader_parameter("unlit", 1.0)
	mesh(star, clip_mat, root)
	# flat star: a hull has nothing to push out, so the ink line is a slightly bigger black star right behind it
	var black := StandardMaterial3D.new(); black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; black.albedo_color = Color(0.026, 0.02, 0.022)
	var back := mesh(_star_mesh(0.0335, 0.0112, 0.003), black, root, Vector3(0, 0, 0.0015)); back.add_to_group("ink_only")
	var small := _star_mesh(0.010, 0.003, 0.004)
	var small_mat := toon(Color("f2c25c"), true, Color(0.35, 0.2, 0.05))
	(small_mat.next_pass as ShaderMaterial).set_shader_parameter("ink_scale", 0.0)
	mesh(small, small_mat, root, Vector3(-0.02, 0.019, 0.002))
	clip_root = root
	# Mint enamel rosette on the opposite temple, with two hanging ribbons.
	mint_clip = Node3D.new(); att.add_child(mint_clip)
	mint_clip.transform = head_g.affine_inverse() * Transform3D(Basis(Vector3.UP, -0.5), Vector3(-0.09, 1.518, 0.091))
	var jade := toon(Color("43d6b1"), false)
	var pearl := toon(Color("edfff7"), false)
	var petal := SphereMesh.new(); petal.radius = 0.008; petal.height = 0.032
	petal.radial_segments = 12; petal.rings = 6
	for i in 6:
		var a := i * TAU / 6.0
		mesh(petal, pearl if i % 2 else jade, mint_clip, Vector3(-sin(a), cos(a), 0) * 0.014, Vector3(0, 0, rad_to_deg(a) - 25.0))
	var pin := SphereMesh.new(); pin.radius = 0.009; pin.height = 0.018
	mesh(pin, toon(Color("fac56a"), false), mint_clip, Vector3(0, 0, 0.006))
	for i in [-1, 1]:
		var lace := BoxMesh.new(); lace.size = Vector3(0.008, 0.048, 0.003)
		mesh(lace, jade if i == 1 else pearl, mint_clip, Vector3(i * 0.009, -0.032, -0.003), Vector3(0, 0, i * 14))
	mint_clip.visible = false

var mint_clip: Node3D
func set_palette(th: Dictionary) -> void:
	mint_clip.visible = th.mint
	clip_root.visible = not th.mint
	holo_screen_mat.set_shader_parameter("tint", th.tint)
	holo_keys_mat.set_shader_parameter("tint", th.tint)
	clip_mat.set_shader_parameter("base_color", th.clip)
	clip_mat.next_pass.set_shader_parameter("base_color", th.clip)
	clip_mat.next_pass.set_shader_parameter("line_color", th.clip_line)

var clip_root: Node3D
var clip_mat: ShaderMaterial

# accent-coloured parts (hair clip, collar bow, skirt hem, choker tag) follow the AI provider theme
var accent_mats: Array = []     # [material, brightness]
func _acc(m: ShaderMaterial, k := 1.0) -> ShaderMaterial:
	accent_mats.append([m, k]); return m

func set_accent(c: Color) -> void:
	for e in accent_mats:
		var m: ShaderMaterial = e[0]; var col: Color = c * float(e[1]); col.a = 1.0
		m.set_shader_parameter("base_color", col)
		if m.next_pass: (m.next_pass as ShaderMaterial).set_shader_parameter("base_color", col)

func _star_mesh(r: float, inner: float, depth: float) -> ArrayMesh:
	# 4-point sparkle, slightly puffy (front & back faces + sides)
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = []
	for k in 8:
		var a := k * PI / 4.0 + PI / 2.0
		var rr := r if k % 2 == 0 else inner
		pts.append(Vector3(cos(a) * rr, sin(a) * rr, 0))
	var f := Vector3(0, 0, depth); var b := Vector3(0, 0, -depth * 0.4)
	for k in 8:
		var p0 := pts[k]; var p1 := pts[(k + 1) % 8]
		for tri in [[f, p0, p1], [b, p1, p0]]:
			var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
			for v in tri:
				st.set_normal(n); st.add_vertex(v)
	return st.commit()


# ---------------------------------------------------------------- wardrobe (panel "Strój")
var always_glasses := false
var skirt_cloth: ShaderMaterial
var phones_root: Node3D
var phone_ears: Array = []
var hairbow_root: Node3D

func set_skirt_color(c: Color) -> void:
	if not skirt_cloth: return
	skirt_cloth.set_shader_parameter("base_color", c)
	# light skirts need a lighter, cooler shadow, dark ones the purple-ish one
	var light := c.get_luminance() > 0.5
	skirt_cloth.set_shader_parameter("shade_color", Color(0.8, 0.78, 0.9) if light else Color(0.7, 0.64, 0.78))
	if skirt_cloth.next_pass:
		(skirt_cloth.next_pass as ShaderMaterial).set_shader_parameter("base_color", c)
		(skirt_cloth.next_pass as ShaderMaterial).set_shader_parameter("line_color", c.darkened(0.55) if light else Color(0.14, 0.11, 0.15))

func set_glasses_always(on: bool) -> void:
	always_glasses = on
	if items.has("glasses"): items.glasses.want = on

# tube along a polyline (headphone band)
func _tube(pts: Array, r: float, seg := 10) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := []
	for i in pts.size():
		var p: Vector3 = pts[i]
		var t: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var side := t.cross(Vector3(0, 0, 1)).normalized()
		var up := side.cross(t).normalized()
		var ring := []
		for k in seg + 1:
			var a := TAU * float(k) / seg
			ring.append([p + (side * cos(a) + up * sin(a)) * r, (side * cos(a) + up * sin(a))])
		rings.append(ring)
	for i in rings.size() - 1:
		for k in seg:
			var q := [rings[i][k], rings[i + 1][k], rings[i + 1][k + 1], rings[i][k + 1]]
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_normal(q[idx][1]); st.add_vertex(q[idx][0])
	return st.commit()

# cat-ear headphones: cream band with two little ear bumps, cushioned cups with an accent ring that glows softly
func _headphones() -> void:
	var att := BoneAttachment3D.new(); att.bone_name = Rig.B.head
	rig.skel.add_child(att)
	var head_g: Transform3D = rig.rest_g[rig.idx.head]
	phones_root = Node3D.new(); att.add_child(phones_root)
	phones_root.transform = head_g.affine_inverse() * Transform3D(Basis.IDENTITY, head_g.origin)
	var shell := toon(Color("f6eee4"), true, Color(0.32, 0.24, 0.24))
	var pad := toon(Color("3a3440"), true, Color(0.12, 0.1, 0.13))
	var ring := _acc(toon(TERRA, true, Color(0.3, 0.1, 0.06)))
	ring.set_shader_parameter("emission_color", Color(0.25, 0.12, 0.08))
	var cy := 0.072; var cz := 0.016; var cx := 0.127
	# band: half ellipse over the hair, slightly behind the cat ears
	var pts := []
	for i in 25:
		var a := PI * float(i) / 24.0
		pts.append(Vector3(cos(a) * (cx + 0.004), cy + sin(a) * 0.166, cz - 0.012))
	mesh(_tube(pts, 0.0085), shell, phones_root)
	for sd in [-1.0, 1.0]:
		var cup := CylinderMesh.new(); cup.top_radius = 0.034; cup.bottom_radius = 0.037; cup.height = 0.03; cup.radial_segments = 28
		mesh(cup, shell, phones_root, Vector3(sd * cx, cy, cz), Vector3(0, 0, sd * 90.0))
		var cush := TorusMesh.new(); cush.inner_radius = 0.016; cush.outer_radius = 0.036; cush.rings = 24; cush.ring_segments = 10
		mesh(cush, pad, phones_root, Vector3(sd * (cx - 0.016), cy, cz), Vector3(0, 0, 90))
		var rr := TorusMesh.new(); rr.inner_radius = 0.022; rr.outer_radius = 0.029; rr.rings = 28; rr.ring_segments = 8
		mesh(rr, ring, phones_root, Vector3(sd * (cx + 0.016), cy, cz), Vector3(0, 0, 90))
		var cap := CylinderMesh.new(); cap.top_radius = 0.019; cap.bottom_radius = 0.019; cap.height = 0.004; cap.radial_segments = 24
		mesh(cap, ring, phones_root, Vector3(sd * (cx + 0.016), cy, cz), Vector3(0, 0, sd * 90.0))
		# little cat ear on the band (hidden when the real cat ears are on)
		var ear := Node3D.new(); phones_root.add_child(ear)
		var a: float = PI * (0.5 - sd * 0.2)
		ear.position = Vector3(cos(a) * (cx + 0.004), cy + sin(a) * 0.166, cz - 0.012)
		ear.rotation_degrees = Vector3(0, 0, -sd * 22.0)
		mesh(_ear_mesh(0.042, 0.05, 0.016), shell, ear, Vector3(0, -0.006, 0))
		mesh(_ear_mesh(0.026, 0.032, 0.005), ring, ear, Vector3(0, -0.002, 0.009))
		phone_ears.append(ear)
	phones_root.visible = false

func set_headphones(on: bool) -> void:
	if phones_root: phones_root.visible = on
	for e in phone_ears: (e as Node3D).visible = not (ears.size() > 0 and (ears[0] as Node3D).visible)

# big ribbon bow on the side of the head (opposite the star clip)
func _hairbow() -> void:
	var att := BoneAttachment3D.new(); att.bone_name = Rig.B.head
	rig.skel.add_child(att)
	var head_g: Transform3D = rig.rest_g[rig.idx.head]
	var re: Vector3 = rig.rest_g[rig.idx.r_eye].origin if rig.idx.has("r_eye") else head_g.origin + Vector3(-0.03, 0.06, 0.05)
	hairbow_root = Node3D.new(); att.add_child(hairbow_root)
	var pos := re + Vector3(-0.058, 0.085, 0.035)
	hairbow_root.transform = head_g.affine_inverse() * Transform3D(Basis.from_euler(Vector3(deg_to_rad(-10), deg_to_rad(-30), deg_to_rad(16))), pos)
	var mat := _acc(toon(TERRA, true, Color(0.3, 0.1, 0.06)))
	var loop := SphereMesh.new(); loop.radius = 0.034; loop.height = 0.044; loop.radial_segments = 20; loop.rings = 10
	for sd in [-1.0, 1.0]:
		var l := mesh(loop, mat, hairbow_root, Vector3(sd * 0.033, 0.004, 0.0), Vector3(0, 0, sd * -16.0))
		l.scale = Vector3(1.0, 0.7, 0.5)
		var tail := BoxMesh.new(); tail.size = Vector3(0.016, 0.06, 0.005)
		mesh(tail, mat, hairbow_root, Vector3(sd * 0.016, -0.04, -0.004), Vector3(0, 0, sd * 16.0))
	var knot := SphereMesh.new(); knot.radius = 0.013; knot.height = 0.02
	mesh(knot, _acc(toon(TERRA_D, true, Color(0.3, 0.1, 0.06)), 0.78), hairbow_root, Vector3(0, 0.002, 0.008))
	hairbow_root.visible = false

func set_hairbow(on: bool) -> void:
	if hairbow_root: hairbow_root.visible = on
