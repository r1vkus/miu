extends SceneTree
func _init():
	for c in ["SpringBoneCollisionSphere3D", "SpringBoneCollisionCapsule3D", "SpringBoneCollision3D"]:
		if not ClassDB.class_exists(c): print(c, " MISSING"); continue
		var ms := []
		for m in ClassDB.class_get_method_list(c, true): ms.append(m.name)
		print(c, " <", ClassDB.get_parent_class(c), ">: ", ", ".join(ms))
	quit()
