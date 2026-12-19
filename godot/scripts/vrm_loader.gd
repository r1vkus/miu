# Loads a .vrm (VRM 0.x / 1.0) at runtime with godot-vrm, then reads spring-bone data straight from the glTF JSON
# (chains + colliders by bone name) so Rig can drive Godot's native SpringBoneSimulator3D.
class_name VrmLoader
extends RefCounted

static func load_vrm(path: String) -> Node3D:
	var gltf := GLTFDocument.new()
	var ext: GLTFDocumentExtension = preload("res://addons/vrm/vrm_extension.gd").new()
	gltf.register_gltf_document_extension(ext, true)
	var state := GLTFState.new()
	var err := gltf.append_from_file(path, state, 8)
	var scene: Node3D = null
	if err == OK:
		scene = gltf.generate_scene(state)
		var springs = _springs(state.json, state)
		if springs: scene.set_meta("vrm_springs", springs)
		var cons := _constraints(state.json, state)
		if not cons.is_empty(): scene.set_meta("vrm_constraints", cons)
	gltf.unregister_gltf_document_extension(ext)
	# godot-vrm's own (script) spring node is not needed: native simulator is used instead
	if scene:
		for n in scene.find_children("secondary", "", true, false): n.queue_free()
	return scene

static func _node_name(state: GLTFState, i: int) -> String:
	var nodes := state.get_nodes()
	if i < 0 or i >= nodes.size(): return ""
	var gn: GLTFNode = nodes[i]
	var skel_bone_name := gn.resource_name
	if skel_bone_name == "": skel_bone_name = gn.original_name
	return skel_bone_name

static func _springs(json: Dictionary, state: GLTFState):
	var ext: Dictionary = json.get("extensions", {})
	var out := {"springs": [], "colliders": []}
	if ext.has("VRMC_springBone"):
		var sb: Dictionary = ext.VRMC_springBone
		for c in sb.get("colliders", []):
			out.colliders.append({"name": _node_name(state, int(c.node)), "shape": c.shape})
		for s in sb.get("springs", []):
			var joints := []
			for j in s.joints:
				var d: Dictionary = j.duplicate()
				d["name"] = _node_name(state, int(j.node))
				joints.append(d)
			if joints.size() >= 2: out.springs.append({"joints": joints})
		return out
	if ext.has("VRM"):   # VRM 0.x secondaryAnimation: boneGroups with root bones, chains go down the hierarchy
		var sa: Dictionary = ext.VRM.get("secondaryAnimation", {})
		var nodes: Array = json.get("nodes", [])
		for cg in sa.get("colliderGroups", []):
			for c in cg.colliders:
				var o: Dictionary = c.offset
				out.colliders.append({"name": _node_name(state, int(cg.node)), "shape": {"sphere": {"offset": [-o.x, o.y, -o.z], "radius": c.radius}}})
		for g in sa.get("boneGroups", []):
			for root in g.get("bones", []):
				var chain := []
				var n := int(root)
				while true:
					chain.append({"name": _node_name(state, n), "stiffness": g.stiffiness, "dragForce": g.dragForce,
						"gravityPower": g.gravityPower, "gravityDir": [g.gravityDir.x, g.gravityDir.y, g.gravityDir.z], "hitRadius": g.hitRadius})
					var kids: Array = nodes[n].get("children", [])
					if kids.is_empty(): break
					n = int(kids[0])
				if chain.size() >= 2: out.springs.append({"joints": chain})
		return out
	return null

static func _constraints(json: Dictionary, state: GLTFState) -> Array:
	var out := []
	var nodes: Array = json.get("nodes", [])
	for i in nodes.size():
		var c = nodes[i].get("extensions", {}).get("VRMC_node_constraint", null)
		if c == null: continue
		var con: Dictionary = c.get("constraint", {})
		for typ in con:
			var d: Dictionary = con[typ]
			out.append({"type": typ, "name": _node_name(state, i), "source": _node_name(state, int(d.source)),
				"axis": String(d.get("aimAxis", d.get("rollAxis", d.get("axis", "X")))), "weight": float(d.get("weight", 1.0))})
	return out
