extends Node3D
# 临时探针: 两新模型 rest 正/侧/背 + 手部近景, 验手不反
var cam: Camera3D
var models := {}
func _ready() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.18, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.9
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.4
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(12, 12)
	ground.mesh = pm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.25, 0.26, 0.28)
	ground.material_override = gm
	add_child(ground)
	cam = Camera3D.new(); cam.fov = 40; add_child(cam)
	var specs := [["rogue", "res://assets/models/grab3d/hooded-rogue-optimized.glb", -0.9],
		["cyber", "res://assets/models/grab3d/cyberpunk-character-optimized.glb", 0.9]]
	for sp in specs:
		var inst: Node3D = load(sp[1]).instantiate()
		inst.position.x = sp[2]
		add_child(inst)
		var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
		if ap: ap.active = false
		models[sp[0]] = inst
		var sk: Skeleton3D = inst.find_child("Skeleton3D", true, false)
		print("[probe] ", sp[0], " bones=", sk.get_bone_count() if sk else -1)
		for bn in ["Hips", "Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot"]:
			var bi := sk.find_bone(bn)
			if bi >= 0:
				print("[probe] ", sp[0], " ", bn, " rest_global_origin=",
					sk.get_bone_global_rest(bi).origin, " basis_y=", sk.get_bone_global_rest(bi).basis.y.normalized(),
					" basis_z=", sk.get_bone_global_rest(bi).basis.z.normalized())
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			print("[probe] ", sp[0], " aabb=", (mi as MeshInstance3D).get_aabb())
	await _shots()
	get_tree().quit()

func _shot(name: String, pos: Vector3, target: Vector3) -> void:
	cam.global_position = pos
	cam.look_at(target, Vector3.UP)
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://screenshots/" + name)
	print("[probe] shot ", name)

func _shots() -> void:
	await _shot("newmodels_front.png", Vector3(0, 1.1, 4.2), Vector3(0, 0.95, 0))
	await _shot("newmodels_side.png", Vector3(4.2, 1.1, 0), Vector3(0, 0.95, 0))
	await _shot("newmodels_back.png", Vector3(0, 1.1, -4.2), Vector3(0, 0.95, 0))
	# 手部近景: rogue 右手/左手 (rest 位置由骨骼全局取)
	var sk: Skeleton3D = models["rogue"].find_child("Skeleton3D", true, false)
	for bn in ["RightHand", "LeftHand"]:
		var bi := sk.find_bone(bn)
		var hp: Vector3 = sk.global_transform * sk.get_bone_global_rest(bi).origin
		print("[probe] rogue ", bn, " world=", hp)
		await _shot("newmodels_hand_" + bn + "_front.png", hp + Vector3(0, 0.05, 0.55), hp)
		await _shot("newmodels_hand_" + bn + "_side.png", hp + Vector3(0.55, 0.05, 0), hp)
		await _shot("newmodels_hand_" + bn + "_back.png", hp + Vector3(0, 0.05, -0.55), hp)
