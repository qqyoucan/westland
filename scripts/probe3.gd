extends SceneTree
func _init() -> void:
	var inst: Node = load("res://assets/models/Soldier.glb").instantiate()
	root.add_child(inst)
	var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
	var sk: Skeleton3D = inst.find_child("Skeleton3D", true, false)
	for a in ["TPose", "Idle"]:
		var anim := ap.get_animation(a)
		print(a)
		for tr in anim.get_track_count():
			var p := str(anim.track_get_path(tr))
			if p.ends_with("mixamorig_Hips") or p.ends_with("mixamorig_RightArm"):
				print(" ", p, " type ", anim.track_get_type(tr), " keys ", anim.track_get_key_count(tr), " k0 ", anim.track_get_key_value(tr, 0))
	print("hips rest basis ", sk.get_bone_rest(0).basis)
	print("hips pose ", sk.get_bone_pose(0))
	quit()
