extends Node3D
# grab2 形态键独立验证: rest 姿态 Grip 0 vs 1 + 手部顶点统计
var cam: Camera3D
var mi: MeshInstance3D
var sk: Skeleton3D

func _ready() -> void:
	get_window().size = Vector2i(1100, 900)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.18, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.83, 0.9)
	env.ambient_light_energy = 1.0
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -25, 0)
	sun.light_energy = 1.5
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = 38
	add_child(cam)
	var inst: Node3D = load("res://assets/models/grab3d/cyberpunk-character-grip.glb").instantiate()
	add_child(inst)
	var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
	if ap:
		ap.active = false
	sk = inst.find_child("Skeleton3D", true, false)
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).get_blend_shape_count() > 0:
			mi = m
	print("[blend] mesh=", mi.name, " count=", mi.get_blend_shape_count(),
		" names=", mi.mesh.get_blend_shape_name(0), ",", mi.mesh.get_blend_shape_name(1),
		" aabb=", mi.get_aabb(), " mi_global=", mi.global_transform)
	for bn in ["LeftHand", "RightHand", "LeftForeArm", "RightForeArm"]:
		var bi := sk.find_bone(bn)
		print("[blend] ", bn, " idx=", bi, " rest_global=", sk.get_bone_global_rest(bi),
			" world=", sk.global_transform * sk.get_bone_global_rest(bi).origin)
	_stats()
	await _shots()
	get_tree().quit()

func _stats() -> void:
	var arrays := mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	print("[blend] verts=", verts.size(), " bones_arr=", bones.size(),
		" format_bones_per_vert=", bones.size() / maxi(verts.size(), 1))
	var lh := sk.find_bone("LeftHand")
	var rh := sk.find_bone("RightHand")
	for hand in [lh, rh]:
		var c := Vector3.ZERO
		var n := 0
		var mn := Vector3(1e9, 1e9, 1e9)
		var mx := -mn
		for i in verts.size():
			var w := 0.0
			for k in 4:
				if bones[i * 4 + k] == hand:
					w += weights[i * 4 + k]
			if w > 0.5:
				c += verts[i]
				n += 1
				mn = mn.min(verts[i])
				mx = mx.max(verts[i])
		print("[blend] hand_bone=", hand, " weighted_verts=", n,
			" centroid_meshlocal=", c / maxi(n, 1), " min=", mn, " max=", mx)

func _shot(name: String, pos: Vector3, target: Vector3) -> void:
	cam.global_position = pos
	cam.look_at(target, Vector3.UP)
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://screenshots/" + name)
	print("[blend] shot ", name)

func _shots() -> void:
	var lh: Vector3 = sk.global_transform * sk.get_bone_global_rest(sk.find_bone("LeftHand")).origin
	var rh: Vector3 = sk.global_transform * sk.get_bone_global_rest(sk.find_bone("RightHand")).origin
	print("[blend] hand world L=", lh, " R=", rh)
	for v in [0.0, 1.0]:
		mi.set_blend_shape_value(0, v)
		mi.set_blend_shape_value(1, v)
		var tag := "grip2_blend%d" % int(v)
		await _shot(tag + "_full.png", Vector3(0, 1.0, 3.4), Vector3(0, 0.9, 0))
		await _shot(tag + "_lefthand.png", lh + Vector3(0, 0.06, 0.62), lh + Vector3(0, -0.06, 0))
		await _shot(tag + "_righthand.png", rh + Vector3(0, 0.06, 0.62), rh + Vector3(0, -0.06, 0))
