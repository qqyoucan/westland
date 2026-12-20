extends SceneTree
func _init() -> void:
	var inst: Node = load("res://assets/models/WastelandWarrior.glb").instantiate()
	root.add_child(inst)
	_dump(inst, "")
	quit()
func _dump(n: Node, ind: String) -> void:
	var extra := ""
	if n is Skeleton3D:
		var sk := n as Skeleton3D
		extra = " bones=%d" % sk.get_bone_count()
		print(ind, n.name, " [", n.get_class(), "]", extra)
		for i in sk.get_bone_count():
			print(ind, "  bone ", i, " ", sk.get_bone_name(i), " parent=", sk.get_bone_parent(i), " rest=", sk.get_bone_rest(i).origin)
		return
	if n is AnimationPlayer:
		var ap := n as AnimationPlayer
		for a in ap.get_animation_list():
			var anim := ap.get_animation(a)
			print(ind, "anim ", a, " len=", anim.length, " tracks=", anim.get_track_count(), " t0=", anim.track_get_path(0))
	print(ind, n.name, " [", n.get_class(), "]", extra)
	for c in n.get_children():
		_dump(c, ind + "  ")
