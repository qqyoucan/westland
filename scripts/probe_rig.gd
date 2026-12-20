extends SceneTree
func _init() -> void:
	var ps: PackedScene = load("res://assets/models/CesiumMan.glb")
	var inst: Node = ps.instantiate()
	root.add_child(inst)
	_dump(inst, "")
	quit()
func _dump(n: Node, ind: String) -> void:
	var extra := ""
	if n is Node3D:
		var t: Transform3D = (n as Node3D).transform
		extra = " pos=%s basis_y=%s" % [str(t.origin), str(t.basis.y)]
	if n is Skeleton3D:
		var sk := n as Skeleton3D
		extra += " bones=%d" % sk.get_bone_count()
		print(ind, n.name, " [", n.get_class(), "]", extra)
		for i in sk.get_bone_count():
			var rest := sk.get_bone_rest(i)
			print(ind, "  bone ", i, " ", sk.get_bone_name(i), " parent=", sk.get_bone_parent(i), " rest_pos=", rest.origin, " rest_basis_x=", rest.basis.x, " y=", rest.basis.y, " z=", rest.basis.z)
	else:
		print(ind, n.name, " [", n.get_class(), "]", extra)
	for c in n.get_children():
		_dump(c, ind + "  ")
