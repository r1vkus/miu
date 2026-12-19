# Offscreen look test: loads a VRM, renders it in a SubViewport and saves PNGs. Window stays 1x1, never focused.
extends Node

var out_dir := "res://../preview/3d/"

func _ready() -> void:
	get_window().size = Vector2i(1, 1)
	var args := OS.get_cmdline_user_args()
	var path: String = args[0] if args.size() > 0 else "res://model/dev/AliciaSolid.vrm"
	var vp := SubViewport.new()
	vp.size = Vector2i(600, 900)
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var root := Node3D.new(); vp.add_child(root)
	var model := load_vrm(path)
	if model == null:
		printerr("LOAD FAIL"); get_tree().quit(1); return
	root.add_child(model)
	if OS.get_environment("MTOON") != "1": Toon.new().convert(model)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, -30, 0)
	root.add_child(light)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.85); env.environment.ambient_light_energy = 0.6
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	root.add_child(env)
	var cam := Camera3D.new(); cam.fov = 22; root.add_child(cam)
	var aabb := calc_aabb(model)
	print("AABB ", aabb)
	var c := aabb.get_center(); var h := aabb.size.y
	var dist := (h * 0.62) / tan(deg_to_rad(cam.fov * 0.5))
	for i in 3:
		var ang: float = [0.0, 25.0, -40.0][i]
		var dir := Vector3(sin(deg_to_rad(ang)), 0.05, cos(deg_to_rad(ang))).normalized()
		cam.position = c + dir * dist
		cam.look_at(c, Vector3.UP)
		for f in 4: await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
		img.save_png(ProjectSettings.globalize_path(out_dir + "look_%d.png" % i))
	print("SAVED"); get_tree().quit(0)

func load_vrm(path: String) -> Node3D:
	var gltf := GLTFDocument.new()
	var ext: GLTFDocumentExtension = preload("res://addons/vrm/vrm_extension.gd").new()
	gltf.register_gltf_document_extension(ext, true)
	var state := GLTFState.new()
	var err := gltf.append_from_file(path, state, 8)
	var scene: Node3D = null
	if err == OK: scene = gltf.generate_scene(state)
	gltf.unregister_gltf_document_extension(ext)
	return scene

func calc_aabb(n: Node) -> AABB:
	var box := AABB(); var first := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var b := mi.global_transform * mi.get_aabb()
		if first: box = b; first = false
		else: box = box.merge(b)
	return box

func dump(n: Node) -> void:
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			var sh := ""
			if mat is ShaderMaterial and mat.shader: sh = mat.shader.resource_path
			print(mi.name, " s", s, " ", mat.resource_name if mat else "null", " ", mat.get_class() if mat else "", " ", sh, " next=", mat.next_pass.resource_name if mat and mat.next_pass else "")

func strip_outline(n: Node) -> void:
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if mat: mat.next_pass = null
