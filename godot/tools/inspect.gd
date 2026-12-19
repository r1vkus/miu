extends Node
func _ready() -> void:
	get_window().size = Vector2i(1, 1)
	var args := OS.get_cmdline_user_args()
	var look = load("res://tools/look.gd").new()
	var model: Node3D = look.load_vrm(args[0])
	add_child(model)
	_tree(model, 0)
	for sk in model.find_children("*", "Skeleton3D", true, false):
		var names := []
		for i in sk.get_bone_count(): names.append(sk.get_bone_name(i))
		print("BONES ", sk.name, " ", names.size(), ": ", ", ".join(names.slice(0, 80)))
	for ap in model.find_children("*", "AnimationPlayer", true, false):
		print("ANIMS ", ap.get_animation_list())
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh.get_blend_shape_count() > 0:
			var bs := []
			for i in mi.mesh.get_blend_shape_count(): bs.append(mi.mesh.get_blend_shape_name(i))
			print("BLEND ", mi.name, " ", bs.size(), ": ", ", ".join(bs.slice(0, 60)))
	print("META ", model.get("vrm_meta"))
	get_tree().quit()
func _tree(n: Node, d: int) -> void:
	if d > 4: return
	print("  ".repeat(d), n.name, " <", n.get_class(), "> ", n.get_script().resource_path.get_file() if n.get_script() else "")
	for c in n.get_children():
		if not (c is BoneAttachment3D): _tree(c, d + 1)
