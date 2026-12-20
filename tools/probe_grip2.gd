extends Node3D
# grab2 手部近景探针: 游戏内真实姿态 (main.tscn) 放松/握单手剑/
# 双手大剑 x 正/侧/背, 验 Grip_L/R 开合与柄-掌心接触/手不反。
var main: Node3D
var cam: Camera3D
var hold := false
var cur_draw := 0.0
var cur_combat := false

func _ready() -> void:
	process_priority = 100
	get_window().size = Vector2i(1280, 960)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	cam = Camera3D.new()
	cam.fov = 35.0
	cam.near = 0.02
	add_child(cam)
	await get_tree().create_timer(0.6).timeout
	cam.current = true
	if main.hud_layer:
		main.hud_layer.visible = false
	for f in main.fighters:
		if is_instance_valid(f):
			f.bar_bg.visible = false
			f.bar_fg.visible = false
			f.name_label.visible = false
	await _state("relax", 2, 0.0, false)
	await _state("sword", 2, 1.0, true)
	await _state("great", 1, 1.0, true)
	await _state("dagger", 4, 1.0, true)
	print("[probe-grip2] done")
	get_tree().quit()

func _process(_delta: float) -> void:
	if hold and main and main.player:
		_pin()

func _pin() -> void:
	var p = main.player
	p.global_position = Vector3(0, 0, 1.5)
	p.rotation.y = 0.55
	p.attack_cd = 99.0
	p.state = "combat" if cur_combat else "idle"
	p.opponent = main.enemy if cur_combat else null
	p.draw_k = cur_draw
	p.draw_target = cur_draw
	p.recover_t = 0.0
	p.attack_t = -1.0
	p.react_t = -1.0
	p.flourish_t = -1.0
	p.flourish_cd = 99.0
	p.kamae = 0
	p.stance_from = 0
	p.stance_blend = 1.0
	p.kamae_t = 99.0
	p.ai_t = 99.0
	if main.enemy:
		main.enemy.global_position = Vector3(0, 0, 4.6)
		main.enemy.state = "idle"
		main.enemy.opponent = null
		main.enemy.attack_t = -1.0

func _state(tag: String, weapon: int, drawn: float, combat: bool) -> void:
	var p = main.player
	hold = true
	cur_draw = drawn
	cur_combat = combat
	main._set_weapon(p, weapon, false)
	p.state = "combat" if combat else "idle"
	p.opponent = main.enemy if combat else null
	p.draw_k = drawn
	p.draw_target = drawn
	main._apply_weapon_carry(p, true)
	_pin()
	await get_tree().create_timer(2.6 if tag == "relax" else 1.4).timeout
	var va = main.visual_adapters.get(p)
	var palm_r: Vector3 = p.pron_r.global_transform * Vector3(0, -0.075, 0.012)
	var palm_l: Vector3 = p.pron_l.global_transform * Vector3(0, -0.075, 0.012)
	var blend := "none"
	if va and va.blend_mesh:
		blend = "Grip_L=%.2f Grip_R=%.2f grip_cur=%s" % [
			va.blend_mesh.get_blend_shape_value(va.grip_blend_idx["Grip_L"]),
			va.blend_mesh.get_blend_shape_value(va.grip_blend_idx["Grip_R"]),
			str(va.grip_cur)]
	print("[probe-grip2] ", tag, " weapon=", weapon, " draw=", p.draw_k,
		" ", blend,
		" palm_axis_r=%.3f palm_axis_l=%.3f ik=%s snap=%s" % [
			main._ga_palm_axis_dist(p, false), main._ga_palm_axis_dist(p, true),
			str(va.ik_errors(p)) if va else "-", str(va.hand_snap) if va else "-"])
	var target: Vector3 = (palm_r + palm_l) * 0.5 if tag in ["great", "dagger"] else palm_r + Vector3(0, -0.04, 0)
	var dist := 0.80 if tag in ["great", "dagger"] else 0.65
	var fwd: Vector3 = p.global_transform.basis.z.normalized()
	var side: Vector3 = p.global_transform.basis.x.normalized()
	var views := {"front": fwd, "side": side, "back": (-fwd + side * 0.85 + Vector3(0, 0.35, 0)).normalized()}
	for vname in views:
		cam.global_position = target + views[vname] * dist + Vector3(0, 0.14, 0)
		cam.look_at(target, Vector3.UP)
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("res://screenshots/grip2_" + tag + "_" + vname + ".png")
		print("[probe-grip2] shot grip2_", tag, "_", vname, ".png")
	hold = false
