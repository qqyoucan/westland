extends SceneTree
func _init() -> void:
	var inst: Node = load("res://assets/models/Soldier.glb").instantiate()
	root.add_child(inst)
	var sk: Skeleton3D = inst.find_child("Skeleton3D", true, false)
	print("skel path ", inst.get_path_to(sk), " bones ", sk.get_bone_count())
	for i in mini(20, sk.get_bone_count()):
		print(i, " ", sk.get_bone_name(i), " parent ", sk.get_bone_parent(i), " rest ", sk.get_bone_rest(i).origin)
	var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
	print("ap path ", inst.get_path_to(ap), " root ", ap.root_node)
	for a in ap.get_animation_list():
		var anim := ap.get_animation(a)
		print("anim ", a, " len ", anim.length, " tracks ", anim.get_track_count(), " track0 ", anim.track_get_path(0), " type ", anim.track_get_type(0))
	quit()
