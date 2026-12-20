extends Node3D
func _ready() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.12, 0.13, 0.16)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.75, 0.85)
	env.ambient_light_energy = 0.9
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.6
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(6, 6)
	ground.mesh = pm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.25, 0.24, 0.23)
	ground.material_override = gm
	add_child(ground)
	# axis markers: red +X, blue +Z
	for spec in [[Vector3(1,0,0), Color.RED], [Vector3(0,0,1), Color(0.3,0.5,1)], [Vector3(0,1,0), Color.GREEN]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var dir: Vector3 = spec[0]
		bm.size = Vector3(0.03,0.03,0.03) + dir.abs() * 0.97
		mi.mesh = bm
		mi.position = dir * 0.5 + Vector3(0, 0.02, 0)
		var m := StandardMaterial3D.new(); m.albedo_color = spec[1]; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = m
		add_child(mi)
	var ps: PackedScene = load("res://assets/models/WastelandWarrior.glb")
	var inst: Node3D = ps.instantiate()
	add_child(inst)
	var ap: AnimationPlayer = inst.get_node_or_null("AnimationPlayer")
	if ap: ap.stop()
	# material override recolor
	var mesh_inst: MeshInstance3D = inst.find_child("Continuous skinned garment mesh", true, false)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/models/cesium_recolor.png")
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/models/cesium_normal.png")
	mat.roughness = 0.85
	pass # keep authored materials
	var sk: Skeleton3D = inst.find_child("Skeleton3D", true, false)
	await get_tree().process_frame
	await get_tree().process_frame
	print("skeleton global basis ", sk.global_transform.basis)
	for i in sk.get_bone_count():
		var gp := sk.get_bone_global_pose(i)
		print(i, " ", sk.get_bone_name(i), " skel_pos=", gp.origin, " world_pos=", sk.global_transform * gp.origin)
	print("mesh aabb ", mesh_inst.get_aabb())
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.4
	add_child(cam)
	var views := {
		"front": [Vector3(0, 1.0, 4), Vector3(0, 0.9, 0)],
		"side": [Vector3(4, 1.0, 0), Vector3(0, 0.9, 0)],
		"back": [Vector3(0, 1.0, -4), Vector3(0, 0.9, 0)],
		"iso": [Vector3(2.8, 2.8, 2.8), Vector3(0, 0.8, 0)],
	}
	for name in views:
		cam.position = views[name][0]
		cam.look_at(views[name][1], Vector3.UP)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("res://screenshots/probe_" + name + ".png")
		print("saved ", name, img.get_size())
	get_tree().quit()
