# Converts imported VRM/MToon materials into Iskra's own anime toon shaders (+ outline pass).
class_name Toon
extends RefCounted

const SH := {
	"opaque": preload("res://shaders/toon_opaque.gdshader"),
	"cutout": preload("res://shaders/toon_cutout.gdshader"),
	"trans": preload("res://shaders/toon_trans.gdshader"),
	"trans_zwrite": preload("res://shaders/toon_trans_zwrite.gdshader"),
}
const OUTLINE := preload("res://shaders/toon_outline.gdshader")

var all_materials: Array[ShaderMaterial] = []

static func _p(m: Material, name: String, def = null):
	if m is ShaderMaterial:
		var v = m.get_shader_parameter(name)
		if v != null: return v
	return def

func convert(model: Node) -> void:
	var cache := {}
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s)
			if src == null: continue
			if not cache.has(src): cache[src] = make(src)
			mi.set_surface_override_material(s, cache[src])
		if OS.get_environment("NOOUT") == "1": for s2 in mi.mesh.get_surface_count(): (mi.get_surface_override_material(s2) as ShaderMaterial).next_pass = null
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func make(src: Material) -> ShaderMaterial:
	var name := src.resource_name
	var lname := name.to_lower()
	var variant := "opaque"
	var path := ""
	if src is ShaderMaterial and src.shader: path = src.shader.resource_path
	if "trans_zwrite" in path: variant = "trans_zwrite"
	elif "trans" in path: variant = "trans"
	elif "cutout" in path or float(_p(src, "_AlphaCutoutEnable", 0.0)) > 0.5: variant = "cutout"
	if src is StandardMaterial3D:
		var sm := src as StandardMaterial3D
		if sm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA: variant = "trans"
		elif sm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR: variant = "cutout"
	var m := ShaderMaterial.new()
	m.resource_name = name
	m.shader = SH[variant]
	m.render_priority = src.render_priority
	var tex = _p(src, "_MainTex")
	var col = _p(src, "_Color", Color.WHITE)
	if src is StandardMaterial3D:
		tex = src.albedo_texture; col = src.albedo_color
	if tex: m.set_shader_parameter("main_tex", tex)
	m.set_shader_parameter("base_color", col)
	var stex = _p(src, "_ShadeTexture")
	if stex: m.set_shader_parameter("shade_tex", stex); m.set_shader_parameter("has_shade_tex", true)
	var sc = _p(src, "_ShadeColor")
	if sc != null: m.set_shader_parameter("shade_color", sc)
	m.set_shader_parameter("alpha_cut", float(_p(src, "_Cutoff", 0.5)))
	m.set_shader_parameter("shade_shift", clampf(float(_p(src, "_ShadeShift", 0.0)), -0.6, 0.6))
	var toony := float(_p(src, "_ShadeToony", 0.9))
	m.set_shader_parameter("shade_soft", lerpf(0.1, 0.045, clampf(toony, 0.0, 1.0)))     # soft anime terminator (like the Blender reference video)
	var em = _p(src, "_EmissionColor")
	if em != null: m.set_shader_parameter("emission_color", em)
	var emt = _p(src, "_EmissionMap")
	if emt: m.set_shader_parameter("emission_tex", emt)
	var is_face := lname.contains("face") or lname.contains("eye") or lname.contains("mouth") or lname.contains("brow") or lname.contains("lash") or lname.contains("mastuge")
	if is_face: m.set_shader_parameter("face_mode", 1.0)

	if lname.contains("highlight") or lname.contains("eye_hi") or lname.contains("eyehi"): m.set_shader_parameter("unlit", 1.0)
	# outline (only where the source had one, never on transparent eye/face parts)
	var had_outline: bool = src.next_pass != null
	if (had_outline or lname.contains("skin") or lname.contains("cloth")) and variant != "trans":
		var o := ShaderMaterial.new()
		o.shader = OUTLINE
		if tex: o.set_shader_parameter("main_tex", tex)
		o.set_shader_parameter("base_color", col)
		var wt = _p(src.next_pass, "_OutlineWidthTexture") if had_outline else null
		if wt: o.set_shader_parameter("width_tex", wt)
		o.set_shader_parameter("use_cut", 1.0 if variant == "cutout" else 0.0)
		o.set_shader_parameter("width_scale", 0.60 if is_face else 0.78)
		if lname.contains("skin"):
			o.set_shader_parameter("width_scale", 0.55)
			o.set_shader_parameter("line_color", Color("865455"))
		o.render_priority = m.render_priority
		m.next_pass = o
		all_materials.append(o)
	all_materials.append(m)
	return m

# hair colour option (also brows): HSV shift in the shader + matching outline colour
func set_hair_colors(a: Color, b: Color, on: bool) -> void:
	for m in all_materials:
		if not String(m.resource_name).contains("HAIR"): continue
		m.set_shader_parameter("hair_colorize", 1.0 if on else 0.0)
		m.set_shader_parameter("hair_a", a); m.set_shader_parameter("hair_b", b)
		m.set_shader_parameter("hair_ring", 0.75 if on else 0.0); m.set_shader_parameter("ring_color", b.lightened(0.55))
		m.set_shader_parameter("hair_wave", 1.0 if on else 0.0)
		if on: m.set_shader_parameter("hair_grad", 0.0)
		if m.next_pass is ShaderMaterial:
			(m.next_pass as ShaderMaterial).set_shader_parameter("hair_wave", 1.0 if on else 0.0)

func set_hair(hsv: Vector3, line: Color, tip := Color(0, 0, 0, 0)) -> void:
	var on := hsv != Vector3(0, 1, 1)
	for m in all_materials:
		var n: String = m.resource_name
		if not (n.contains("HAIR") or n.contains("Brow")): continue
		m.set_shader_parameter("tint_on", 1.0 if on else 0.0)
		if n.contains("HAIR"):
			m.set_shader_parameter("hair_grad", tip.a)
			m.set_shader_parameter("grad_color", Color(tip, 1.0))
		m.set_shader_parameter("tint_hsv", hsv)
		if m.next_pass is ShaderMaterial:
			(m.next_pass as ShaderMaterial).set_shader_parameter("line_tint", 0.0 if on else 0.5)
			if on: (m.next_pass as ShaderMaterial).set_shader_parameter("line_color", line)

# Reflect once per shader, never once per material per animation frame.
static var uniforms := {}
func set_all(param: String, value) -> void:
	for m in all_materials:
		if not m.shader: continue
		if not uniforms.has(m.shader):
			var names := {}
			for u in m.shader.get_shader_uniform_list(): names[String(u.name)] = true
			uniforms[m.shader] = names
		if uniforms[m.shader].has(param): m.set_shader_parameter(param, value)

# eye colour option: hue shift of the (amber) iris texture
func set_iris(hue: float) -> void:
	for m in all_materials:
		if not String(m.resource_name).contains("EyeIris"): continue
		m.set_shader_parameter("tint_on", 1.0 if hue != 0.0 else 0.0)
		m.set_shader_parameter("tint_hsv", Vector3(hue, 1.0, 1.0))

# outfit details (collar, cuffs, skirt stripe, shoes, stocking band) take the AI model's accent colour
func set_accent(c: Color, on: bool) -> void:
	for m in all_materials:
		var n := m.resource_name
		if n.contains("CLOTH") or n.begins_with("Body"):
			m.set_shader_parameter("accent_to", c)
			m.set_shader_parameter("accent_on", 1.0 if on else 0.0)


# wardrobe colours (panel "Strój"): shirt on the Tops material, stockings on the Body skin
func set_outfit(shirt: Color, shirt_on: bool, legs: Color, legs_on: bool) -> void:
	for m in all_materials:
		var n := String(m.resource_name)
		if n.contains("Tops"):
			m.set_shader_parameter("cloth_to", shirt); m.set_shader_parameter("cloth_on", 1.0 if shirt_on else 0.0)
		elif n.begins_with("Body"):
			m.set_shader_parameter("legs_to", legs); m.set_shader_parameter("legs_on", 1.0 if legs_on else 0.0)

# put each Body vertex's rest-pose height into UV2.x so the shader can draw ankle socks that stay on the ankle in any
# pose; also returns a UV on the thigh skin (for the bare-leg colour). Rebuilds the mesh with the same surfaces.
# The stock T-shirt has wide open sleeves; with the arms down they stuck out like wings. Pull them in around the arm
# (T-pose, arms along x) into soft puff sleeves that close above the elbow.
static func _fit_sleeves(v: PackedVector3Array) -> PackedVector3Array:
	var tip := 0.0
	for p in v: tip = maxf(tip, absf(p.x))
	var axis := Vector2.ZERO; var n := 0; var rad := 0.0
	for p in v: if absf(p.x) > tip - 0.02: axis += Vector2(p.y, p.z); n += 1
	axis /= maxf(1.0, n)
	for p in v: if absf(p.x) > tip - 0.02: rad = maxf(rad, (Vector2(p.y, p.z) - axis).length())
	var from := 0.135
	print_verbose("sleeve tip %f radius %f axis %s" % [tip, rad, axis])
	var k_end := clampf(0.045 / maxf(rad, 0.001), 0.3, 1.0)
	for i in v.size():
		var p := v[i]; var x := absf(p.x)
		if x < from: continue
		var d := Vector2(p.y, p.z) - axis
		var u := clampf((x - from) / maxf(tip - from, 0.001), 0.0, 1.0)
		var k := lerpf(1.0, k_end, u * u * (3.0 - 2.0 * u)) + 0.16 * sin(PI * pow(u, 0.8)) * k_end
		d *= minf(k, 1.0)
		v[i] = Vector3(p.x, axis.x + d.x, axis.y + d.y)
	return v

# The loose T-shirt sleeves hang on helper bones that only follow half of the arm's way down. Bind them to the upper arm itself.
static func _sleeves_to_arm(mi: MeshInstance3D, bones: PackedInt32Array) -> PackedInt32Array:
	var skel := mi.get_node_or_null(mi.skeleton) as Skeleton3D
	if skel == null or mi.skin == null: return bones
	var arm := {}; var move := {}
	for b in mi.skin.get_bind_count():
		var nm := String(mi.skin.get_bind_name(b))
		if nm == "": nm = skel.get_bone_name(mi.skin.get_bind_bone(b))
		if nm.ends_with("_UpperArm") and nm.begins_with("J_Bip"): arm[nm.substr(6, 1)] = b
		elif nm.contains("TopsUpperArm"): move[b] = nm.substr(6, 1)
	for i in bones.size():
		if move.has(bones[i]) and arm.has(move[bones[i]]): bones[i] = arm[move[bones[i]]]
	return bones

static func add_rest_height(model: Node, thigh_y: float) -> Vector2:
	var skin_uv := Vector2(-1, -1)
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var src := mi.mesh as ArrayMesh
		if src == null: continue
		var has_body := false
		for s in src.get_surface_count():
			var mat := mi.get_active_material(s)
			if mat and String(mat.resource_name).begins_with("Body"): has_body = true
		if not has_body: continue
		var dst := ArrayMesh.new()
		dst.blend_shape_mode = src.blend_shape_mode
		for b in src.get_blend_shape_count(): dst.add_blend_shape(src.get_blend_shape_name(b))
		var best := 1e9
		for s in src.get_surface_count():
			var arr := src.surface_get_arrays(s)
			var mat := mi.get_active_material(s)
			var flags := src.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
			if mat and String(mat.resource_name).contains("Tops"):
				# shirt: rest height (+10 on the front side, z > 0) and |x| -> painted collar, buttons, trims
				var tv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var tuv2 := PackedVector2Array(); tuv2.resize(tv.size())
				for i in tv.size(): tuv2[i] = Vector2(tv[i].y + (10.0 if tv[i].z > -0.01 else 0.0), absf(tv[i].x))
				arr[Mesh.ARRAY_VERTEX] = _fit_sleeves(tv)
				arr[Mesh.ARRAY_BONES] = _sleeves_to_arm(mi, arr[Mesh.ARRAY_BONES])
				arr[Mesh.ARRAY_TEX_UV2] = tuv2
			if mat and String(mat.resource_name).begins_with("Body"):
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var uv2 := PackedVector2Array(); uv2.resize(verts.size())
				var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
				for i in verts.size():
					uv2[i] = Vector2(verts[i].y, absf(verts[i].x))
					var v := verts[i]
					if absf(v.x) > 0.045 and absf(v.x) < 0.11:
						var d := absf(v.y - thigh_y)
						if d < best: best = d; skin_uv = uvs[i]
				arr[Mesh.ARRAY_TEX_UV2] = uv2
			dst.add_surface_from_arrays(src.surface_get_primitive_type(s), arr, src.surface_get_blend_shape_arrays(s), {}, flags)
			dst.surface_set_name(s, src.surface_get_name(s))
			dst.surface_set_material(s, src.surface_get_material(s))
		var overrides := []
		for s in src.get_surface_count(): overrides.append(mi.get_surface_override_material(s))
		mi.mesh = dst
		for s in overrides.size(): mi.set_surface_override_material(s, overrides[s])
	return skin_uv

func set_socks(on: bool, sock_h: float, band: Vector2, skin_uv: Vector2) -> void:
	for m in all_materials:
		if String(m.resource_name).begins_with("Body"):
			m.set_shader_parameter("socks_on", 1.0 if on else 0.0)
			m.set_shader_parameter("sock_h", sock_h); m.set_shader_parameter("band_y", band)
			m.set_shader_parameter("skin_uv", skin_uv)

# long dress sleeves painted on the arm skin (rest |x| in UV2.y): navy from the shirt sleeve to the wrist, white frill cuff
func set_sleeves(on: bool, xr: Vector2, col: Color) -> void:
	for m in all_materials:
		if String(m.resource_name).begins_with("Body"):
			m.set_shader_parameter("sleeves_on", 1.0 if on else 0.0)
			m.set_shader_parameter("sleeve_x", xr); m.set_shader_parameter("sleeve_col", col)

# maid-dress details painted on the shirt (collar, buttons, hem and puff-sleeve trims)
func set_top_details(on: bool) -> void:
	for m in all_materials:
		if String(m.resource_name).contains("Tops"): m.set_shader_parameter("top_on", 1.0 if on else 0.0)
