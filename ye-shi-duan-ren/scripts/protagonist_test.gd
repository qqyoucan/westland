extends "res://scripts/main.gd"
## 临时场景: 兜帽主角样件 NEON_Hooded_01 动作测试 (2026-12-21)
## 只换主角外观, 敌人/路人 LowPoly 原样; 同一夜市机位/人物大小。
## 样件无自带动画: 纯显示适配层把同一套关节姿态 (Node3D) 换算到
## Skeleton3D 骨骼全局姿态 (父->子, 保留中立朝向校正), 程序姿态测试。
## 不接 48 招判定/时钟/碰撞 (样板尚无战斗系统), 刀挂点沿用原 grip/blade_dir。

var hero: Rig
var hero_pos := Vector3(0.6, 0, 2.05)
var hero_forward := Vector3.ZERO
var ring_node: Node3D
var yh_label: Node3D
var hooded: Node3D
var skel: Skeleton3D
var rest_global := {} # bone name -> Transform3D
var bone_idx := {}
var phase_label: Label
var action_label: Label
var t := 0.0
var stills_dir := ""
var finished := false
const SEG := 8.0

func guard_pose() -> Dictionary:
	return {
		"hips": Vector3(0, 0.88, 0), "torso": Vector3(0, 1.05, 0.03), "head": Vector3(0, 1.52, 0.07),
		"torso_rot": Vector3(0.14, -0.38, 0.05), "head_rot": Vector3(0.04, 0.32, 0),
		"sh_r": Vector3(0.24, 1.42, 0.0), "el_r": Vector3(0.44, 1.22, 0.18),
		"sh_l": Vector3(-0.24, 1.42, 0.03), "el_l": Vector3(-0.38, 1.18, 0.16),
		"hip_r": Vector3(0.11, 0.86, -0.02), "knee_r": Vector3(0.23, 0.47, -0.17), "ank_r": Vector3(0.31, 0.09, -0.44),
		"hip_l": Vector3(-0.11, 0.86, 0.03), "knee_l": Vector3(-0.17, 0.50, 0.27), "ank_l": Vector3(-0.16, 0.09, 0.40),
		"foot_rot_r": Vector3(0, 0.55, 0), "foot_rot_l": Vector3(0, -0.12, 0),
		"grip": Vector3(0.22, 1.24, 0.44), "blade_dir": Vector3(-0.52, 0.58, 0.60),
		"dist": 0.0, "bob": 0.0,
	}

func lerp_pose(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var out := {}
	for key in a.keys():
		var va = a[key]
		var vb = b.get(key, va)
		if va is Vector3:
			out[key] = (va as Vector3).lerp(vb, k)
		elif va is float:
			out[key] = lerpf(va, vb, k)
		else:
			out[key] = va
	return out

func smooth(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)

## 一段 8 秒: 待机1.8 -> 走跑1.8 -> 戒备0.4 -> 横斩1.4 -> 戒备0.4 -> 格挡1.6 -> 戒备0.6
func pose_at(st: float) -> Dictionary:
	var g := guard_pose()
	if st < 1.8: # 待机: 呼吸微动
		var br := sin(st * 2.4) * 0.012
		g["torso"] += Vector3(0, br, 0)
		g["head"] += Vector3(0, br * 1.4, 0.004 * sin(st * 1.2))
		g["grip"] += Vector3(0, br * 1.6, 0)
		return g
	if st < 3.6: # 走跑: 前1.1s走(1.1m/s) 后0.7s跑(1.75m/s), 步幅与速度匹配防脚滑
		var wt := st - 1.8
		var run := wt > 1.1
		var dist := wt * 1.1 if not run else 1.21 + (wt - 1.1) * 1.75
		var amp := 0.40 if not run else 0.56
		var cyc := 0.92 if not run else 0.64
		var p := TAU * wt / cyc
		var pose := g.duplicate()
		pose["hips"] = Vector3(0, 0.94, 0)
		pose["torso"] = Vector3(0, 1.12, 0.06)
		pose["head"] = Vector3(0, 1.58, 0.09)
		pose["torso_rot"] = Vector3(0.20 if run else 0.12, sin(p) * 0.10, 0.03)
		pose["head_rot"] = Vector3(0.05, -sin(p) * 0.06, 0)
		pose["grip"] = Vector3(0.16, 1.06 + absf(sin(p)) * 0.03, 0.40)
		pose["blade_dir"] = Vector3(-0.30, 0.85, 0.42)
		pose["sh_r"] = Vector3(0.24, 1.46, sin(p) * 0.05)
		pose["sh_l"] = Vector3(-0.24, 1.46, -sin(p) * 0.05)
		pose["el_r"] = Vector3(0.42, 1.20, 0.14)
		pose["el_l"] = Vector3(-0.34, 1.18, 0.18)
		for side in ["r", "l"]:
			var ph := p if side == "r" else p + PI
			pose["hip_" + side] = Vector3(0.11 if side == "r" else -0.11, 0.92, 0)
			pose["ank_" + side] = Vector3(0.15 if side == "r" else -0.15,
				0.09 + maxf(0.0, -cos(ph)) * (0.20 if run else 0.12), sin(ph) * amp)
			pose["knee_" + side] = Vector3(0.15 if side == "r" else -0.15, 0.52,
				sin(ph - 0.7) * amp * 0.72 + 0.06)
			pose["foot_rot_" + side] = Vector3(maxf(0.0, -cos(ph)) * -0.5, 0.08 if side == "r" else -0.08, 0)
		pose["dist"] = dist
		pose["bob"] = absf(sin(p)) * (0.045 if run else 0.025)
		# 起步/停步与戒备姿态平滑衔接
		var kin := smooth(wt / 0.35)
		var kout := smooth((3.6 - st) / 0.35)
		var gg := guard_pose()
		gg["dist"] = dist
		return lerp_pose(lerp_pose(gg, pose, kin), gg, 1.0 - kout) if kout < 1.0 else lerp_pose(gg, pose, kin)
	if st < 4.0:
		g["dist"] = 2.435
		return g
	if st < 5.4: # 横斩: 蓄势0.55 -> 挥砍0.22 -> 收势0.63
		var ct := st - 4.0
		var wind := g.duplicate()
		wind.merge({
			"hips": Vector3(0, 0.86, 0), "torso_rot": Vector3(0.10, -0.72, 0.10),
			"head_rot": Vector3(0.02, 0.55, 0),
			"sh_r": Vector3(0.26, 1.44, -0.06), "sh_l": Vector3(-0.22, 1.44, 0.10),
			"el_r": Vector3(0.52, 1.38, 0.02), "el_l": Vector3(-0.30, 1.24, 0.34),
			"grip": Vector3(0.50, 1.54, 0.16), "blade_dir": Vector3(0.72, 0.52, 0.38),
			"dist": 2.435,
		}, true)
		var strike := g.duplicate()
		strike.merge({
			"hips": Vector3(0, 0.84, 0.04), "torso": Vector3(0, 1.03, 0.08),
			"torso_rot": Vector3(0.22, 0.58, -0.08), "head_rot": Vector3(0.06, -0.40, 0),
			"sh_r": Vector3(0.20, 1.42, 0.12), "sh_l": Vector3(-0.26, 1.42, -0.04),
			"el_r": Vector3(0.30, 1.16, 0.42), "el_l": Vector3(-0.48, 1.22, 0.10),
			"grip": Vector3(-0.44, 1.26, 0.54), "blade_dir": Vector3(-0.96, 0.02, 0.42),
			"dist": 2.55, "bob": -0.02,
		}, true)
		var gg := guard_pose()
		gg["dist"] = 2.435
		if ct < 0.55:
			return lerp_pose(gg, wind, smooth(ct / 0.55))
		if ct < 0.77:
			return lerp_pose(wind, strike, smooth((ct - 0.55) / 0.22))
		var rec := guard_pose()
		rec["dist"] = 2.55
		return lerp_pose(strike, rec, smooth((ct - 0.77) / 0.63))
	if st < 5.8:
		g["dist"] = 2.55
		return g
	if st < 7.4: # 格挡: 刀竖于身前, 0.55s 处受击后震
		var bt := st - 5.8
		var block := g.duplicate()
		var recoil := exp(-pow((bt - 0.62) * 6.0, 2.0)) * 0.09 if bt > 0.4 else 0.0
		block.merge({
			"hips": Vector3(0, 0.85, -0.03 - recoil * 0.5), "torso": Vector3(0, 1.04, 0.0),
			"torso_rot": Vector3(0.16 + recoil, -0.18, 0.04), "head_rot": Vector3(0.08, 0.14, 0),
			"sh_r": Vector3(0.24, 1.42, 0.02), "sh_l": Vector3(-0.24, 1.42, 0.04),
			"el_r": Vector3(0.40, 1.10, 0.20), "el_l": Vector3(-0.36, 1.12, 0.24),
			"grip": Vector3(0.02, 1.16, 0.50 - recoil), "blade_dir": Vector3(-0.22, 0.92, 0.30),
			"dist": 2.55 - recoil * 0.6, "bob": -recoil * 0.35,
		}, true)
		var gg := guard_pose()
		gg["dist"] = 2.55
		if bt < 0.4:
			return lerp_pose(gg, block, smooth(bt / 0.4))
		if bt > 1.25:
			return lerp_pose(block, gg, smooth((bt - 1.25) / 0.35))
		return block
	g["dist"] = 2.55
	return g

func action_name(st: float) -> String:
	if st < 1.8: return "待机"
	if st < 2.9: return "走"
	if st < 3.6: return "跑"
	if st < 5.4: return "横斩"
	if st < 7.4: return "格挡"
	return "戒备"

func apply_pose(pose: Dictionary) -> void:
	hero.hips.position = pose["hips"]
	hero.torso.position = pose["torso"]
	hero.torso.rotation = pose["torso_rot"]
	hero.head.position = pose["head"]
	hero.head.rotation = pose["head_rot"]
	hero.arm_r.position = pose["sh_r"]
	hero.fore_r.position = pose["el_r"]
	hero.arm_l.position = pose["sh_l"]
	hero.fore_l.position = pose["el_l"]
	var grip: Vector3 = pose["grip"]
	var dir: Vector3 = (pose["blade_dir"] as Vector3).normalized()
	hero.hand_r.position = grip
	hero.hand_l.position = grip - dir * 0.15 + Vector3(0, -0.015, 0)
	hero.leg_r.position = pose["hip_r"]
	hero.shin_r.position = pose["knee_r"]
	hero.foot_r.position = pose["ank_r"]
	hero.foot_r.rotation = pose["foot_rot_r"]
	hero.leg_l.position = pose["hip_l"]
	hero.shin_l.position = pose["knee_l"]
	hero.foot_l.position = pose["ank_l"]
	hero.foot_l.rotation = pose["foot_rot_l"]
	# 刀挂点: 沿用原 grip/blade_dir 构造, 不改
	var sw := hero.sword
	sw.position = grip
	var y := dir
	var x := Vector3.UP.cross(y)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	sw.basis = Basis(x, y, x.cross(y).normalized())
	var dist: float = pose["dist"]
	hero.position = hero_pos + hero_forward * dist + Vector3(0, pose["bob"], 0)
	if ring_node:
		ring_node.position = hero.position + Vector3(0, 0.035, 0)
	if yh_label:
		yh_label.position = hero.position + Vector3(-0.28, 2.14, 0)
	pose_all()
	if hooded and hooded.visible:
		drive_skeleton(pose)

## 显示适配层: 关节目标位 (rig 局部, 面朝 +Z) -> 骨骼全局姿态覆盖
func drive_skeleton(pose: Dictionary) -> void:
	var grip: Vector3 = pose["grip"]
	var dir: Vector3 = (pose["blade_dir"] as Vector3).normalized()
	var hips: Vector3 = pose["hips"]
	var torso: Vector3 = pose["torso"]
	var head: Vector3 = pose["head"]
	var chest := torso.lerp(head, 0.42)
	var targets := {
		"Hips": hips,
		"Spine": hips.lerp(torso, 0.55),
		"Chest": chest,
		"Neck": torso.lerp(head, 0.80),
		"Head": head,
		"Clavicle.R": chest.lerp(pose["sh_r"], 0.30),
		"UpperArm.R": pose["sh_r"], "Forearm.R": pose["el_r"], "Hand.R": grip,
		"Clavicle.L": chest.lerp(pose["sh_l"], 0.30),
		"UpperArm.L": pose["sh_l"], "Forearm.L": pose["el_l"],
		"Hand.L": grip - dir * 0.15 + Vector3(0, -0.015, 0),
		"Thigh.R": pose["hip_r"], "Shin.R": pose["knee_r"], "Foot.R": pose["ank_r"],
		"Thigh.L": pose["hip_l"], "Shin.L": pose["knee_l"], "Foot.L": pose["ank_l"],
	}
	var child := {
		"Hips": "Spine", "Spine": "Chest", "Chest": "Neck", "Neck": "Head",
		"Clavicle.R": "UpperArm.R", "UpperArm.R": "Forearm.R", "Forearm.R": "Hand.R",
		"Clavicle.L": "UpperArm.L", "UpperArm.L": "Forearm.L", "Forearm.L": "Hand.L",
		"Thigh.R": "Shin.R", "Shin.R": "Foot.R",
		"Thigh.L": "Shin.L", "Shin.L": "Foot.L",
	}
	var order := ["Hips", "Spine", "Chest", "Neck", "Head",
		"Clavicle.R", "UpperArm.R", "Forearm.R", "Hand.R",
		"Clavicle.L", "UpperArm.L", "Forearm.L", "Hand.L",
		"Thigh.R", "Shin.R", "Foot.R", "Thigh.L", "Shin.L", "Foot.L"]
	for bname in order:
		var idx: int = bone_idx[bname]
		var rest: Transform3D = rest_global[bname]
		var basis: Basis
		if child.has(bname):
			var cname: String = child[bname]
			var rest_dir: Vector3 = ((rest_global[cname] as Transform3D).origin - rest.origin).normalized()
			var want_dir: Vector3 = ((targets[cname] as Vector3) - (targets[bname] as Vector3)).normalized()
			basis = Basis(Quaternion(rest_dir, want_dir)) * rest.basis
		elif bname == "Head":
			basis = Basis.from_euler(pose["head_rot"]) * rest.basis
		elif bname.begins_with("Hand"):
			# 手腕朝向按旧握柄: 骨 +Y 对齐刃向, 保留中立扭转校正
			var rest_dir2: Vector3 = (rest.basis * Vector3.UP).normalized()
			basis = Basis(Quaternion(rest_dir2, dir)) * rest.basis
		elif bname == "Foot.R":
			basis = Basis.from_euler(pose["foot_rot_r"]) * rest.basis
		else:
			basis = Basis.from_euler(pose["foot_rot_l"]) * rest.basis
		skel.set_bone_global_pose_override(idx, Transform3D(basis.orthonormalized(), targets[bname]), 1.0, false)
	skel.force_update_all_bone_transforms()

func _ready() -> void:
	rng.seed = 20261221
	font = load("res://assets/font_sc.otf") as FontFile
	build_environment()
	build_ground()
	build_buildings()
	build_stalls_and_signs()
	build_wires()
	build_props()
	omni(self, Vector3(0.4, 3.4, 0.6), Color(1.0, 0.72, 0.46), 0.75, 10.0)
	build_actors()
	build_hud()
	hero = rigs[0]["rig"]
	hero_forward = Vector3(sin(-2.28), 0, cos(-2.28))
	for c in get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh is TorusMesh:
			ring_node = c
		if c is Label3D and (c as Label3D).text == "YH":
			yh_label = c
	# 兜帽样件: 挂在 hero rig 下 (同局部坐标/同大小 1.78m), 先隐藏
	var packed := load("res://assets/models/NEON_Hooded_01.glb") as PackedScene
	hooded = packed.instantiate()
	hero.add_child(hooded)
	var rigs_found := hooded.find_children("*", "Skeleton3D", true, false)
	skel = rigs_found[0] as Skeleton3D
	for i in range(skel.get_bone_count()):
		var bname := skel.get_bone_name(i)
		bone_idx[bname] = i
		rest_global[bname] = skel.get_bone_global_rest(i)
	print("HOODED_BONES ", skel.get_bone_count(), " ", bone_idx.keys())
	hooded.visible = false
	# 阶段/动作字幕
	var layer := CanvasLayer.new()
	add_child(layer)
	phase_label = Label.new()
	phase_label.add_theme_font_override("font", font)
	phase_label.add_theme_font_size_override("font_size", 40)
	phase_label.add_theme_color_override("font_color", Color(0.94, 0.97, 0.98))
	phase_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	phase_label.add_theme_constant_override("shadow_offset_x", 2)
	phase_label.add_theme_constant_override("shadow_offset_y", 2)
	phase_label.position = Vector2(760, 30)
	layer.add_child(phase_label)
	action_label = Label.new()
	action_label.add_theme_font_override("font", font)
	action_label.add_theme_font_size_override("font_size", 34)
	action_label.add_theme_color_override("font_color", Color(0.98, 0.82, 0.55))
	action_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	action_label.add_theme_constant_override("shadow_offset_x", 2)
	action_label.add_theme_constant_override("shadow_offset_y", 2)
	action_label.position = Vector2(880, 1000)
	layer.add_child(action_label)
	set_camera(Vector3(0.1, 0.6, -1.15), 11.9)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stills="):
			stills_dir = a.trim_prefix("--stills=")
	if stills_dir != "":
		await capture_stills()
		get_tree().quit()

func set_phase(hooded_on: bool) -> void:
	hooded.visible = hooded_on
	hero.visual_root.visible = not hooded_on
	phase_label.text = "改后 · 兜帽样件" if hooded_on else "改前 · LowPoly"

func _process(delta: float) -> void:
	if stills_dir != "" or finished:
		return
	t += delta
	if t >= SEG * 2.0:
		finished = true
		print("TEST_DONE")
		get_tree().quit()
		return
	var after := t >= SEG
	set_phase(after)
	var st := t - SEG if after else t
	action_label.text = action_name(st)
	apply_pose(pose_at(st))

func snap(path: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	pose_all()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("STILL ", path)

func capture_stills() -> void:
	# 改前待机 (同机位)
	set_phase(false)
	action_label.text = "待机"
	apply_pose(pose_at(0.9))
	await snap(stills_dir + "/before-idle.png")
	# 改后待机 (同机位)
	set_phase(true)
	apply_pose(pose_at(0.9))
	await snap(stills_dir + "/after-idle.png")
	# 改后横斩命中帧 (同机位)
	action_label.text = "横斩"
	apply_pose(pose_at(4.72))
	drive_skeleton(pose_at(4.72))
	await snap(stills_dir + "/after-slash.png")
	# 改后格挡近景 (握柄)
	action_label.text = "格挡"
	apply_pose(pose_at(6.5))
	drive_skeleton(pose_at(6.5))
	set_camera(hero.position + Vector3(0, 1.0, 0), 5.2)
	await snap(stills_dir + "/after-block-closeup.png")
	# 改后待机近景 (兜帽/握柄)
	action_label.text = "待机"
	apply_pose(pose_at(0.9))
	drive_skeleton(pose_at(0.9))
	set_camera(hero.position + Vector3(0, 1.0, 0), 5.2)
	await snap(stills_dir + "/after-idle-closeup.png")
