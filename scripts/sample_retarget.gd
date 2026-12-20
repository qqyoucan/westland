extends "res://scripts/techart_test.gd"
# 高质量样板 + 新旧对照 (2026-12-20 Hao 规格)
# 原则: 不推翻 main.gd 战斗系统/数值; 本场景是独立视觉适配层样板。
# 旧动作时间轴: scripts/legacy_act_data.json (从 main.gd _start_act 提取, 48 招)
# 旧代理: 方块分段按旧姿态方向数据驱动 (隐藏驱动代理的可视化版, 可回退对照)
# 新模型: WastelandWarrior_uv.glb 骨骼蒙皮, 方向驱动重定向烘焙 (bake_pose),
#         不复制旧几何位置/旋转; 武器绑 hand-1 骨; AnimationTree 0.18s 过渡。
# 氛围: 55度斜俯视弱透视(FOV32), 灰绿/暗灰/褐/水泥低饱和, 轻雾空气透视,
#       霓虹=独立自发光+局部动态光(青蓝轮廓/橙红店铺/暖黄生活), 无Bloom堆叠。

var old_root: Node3D
var old_parts := {}
var old_cur := {}
var old_from := {}
var old_to := {}
var old_t := 1.0
var old_dur := 0.3
var act_label: Label
var life := {}
var frame_acc2 := 0.0
var frame_i2 := 0
var capturing := false
var cam_dist := 27.0
var cam_target := Vector3(0, 1.4, -1.8)
var pinch_d := 0.0

func _ready() -> void:
	demo = "--sample-demo" in OS.get_cmdline_user_args()
	capturing = demo
	# ---- 环境: 写实低饱和电影感 ----
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.10, 0.13, 0.11)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.52, 0.58, 0.52)
	env.ambient_light_energy = 0.42
	env.fog_enabled = true
	env.fog_light_color = Color(0.22, 0.27, 0.24)
	env.fog_density = 0.0075
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.70
	env.adjustment_contrast = 0.92
	env.adjustment_brightness = 0.95
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_color = Color(0.92, 0.85, 0.74)
	sun.light_energy = 0.85
	sun.shadow_enabled = true
	add_child(sun)
	_build_sample_street()
	# ---- 新旧对照台 (前景中央开放区, 群战走位空间保留) ----
	make_char("新模型", "player", V(1.7, 0, 2.3), 18, Color(0.2, 0.9, 0.95), true)
	_build_old_proxy(V(-1.7, 0, 2.3), 18)
	# ---- NPC 生活行为 ----
	life["chat_a"] = make_char("NPC", "npc", V(-8.15, 0, -2.0), 80, Color(0.9, 0.8, 0.5), false)
	life["chat_b"] = make_char("NPC", "npc", V(-7.35, 0, -2.35), -100, Color(0.9, 0.8, 0.5), false)
	life["roof"] = make_char("NPC", "npc", V(-5.0, 5.42, -6.5), 150, Color(0.7, 0.9, 0.6), false)
	life["shop"] = make_char("NPC", "npc", V(4.6, 0.12, -3.3), -60, Color(0.9, 0.8, 0.5), false)
	life["patrol"] = make_char("NPC", "enemy", V(-6.5, 0, 0.6), 90, Color(1, 0.45, 0.35), true)
	life["rest"] = make_char("NPC", "npc", V(6.9, 0.18, 3.5), -140, Color(0.9, 0.8, 0.5), false)
	travel(life.chat_a, "probe")
	travel(life.chat_b, "idle")
	travel(life.roof, "idle")
	travel(life.shop, "walk")
	travel(life.patrol, "walk")
	travel(life.rest, "idle")
	# ---- 55度弱透视相机 ----
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 32.0
	add_child(cam)
	set_cam55(V(0, 1.4, -1.8), 27.0, -16)
	_build_sample_hud()
	if demo:
		run_sample()
	else:
		act_label.text = "样板街道 · 点地面移动 / 挥砍格挡闪避"
		travel(chars[0], "stance")

func set_cam55(target: Vector3, dist: float, yaw_deg: float) -> void:
	var pitch := deg_to_rad(55.0)
	var yaw := deg_to_rad(yaw_deg)
	var off := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.position = target + off
	cam.look_at(target, Vector3.UP)

func _exit_tree() -> void:
	if _kit_inst:
		_kit_inst.free()

func _build_sample_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var font: Font = load("res://assets/font_subset.ttf")
	act_label = Label.new()
	act_label.text = "样板街道 · 新旧对照"
	act_label.position = Vector2(12, 10)
	act_label.add_theme_font_size_override("font_size", 20)
	act_label.add_theme_color_override("font_color", Color(0.92, 0.88, 0.76))
	act_label.add_theme_font_override("font", font)
	layer.add_child(act_label)
	var sub := Label.new()
	sub.text = "左旧代理 / 右新骨骼 · 同一旧招式时间轴 · 数值不变"
	sub.position = Vector2(12, 38)
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", Color(0.75, 0.8, 0.78))
	sub.add_theme_font_override("font", font)
	layer.add_child(sub)
	if demo:
		return
	fps_label = Label.new()
	fps_label.text = "FPS --"
	fps_label.position = Vector2(12, 62)
	fps_label.add_theme_font_size_override("font_size", 18)
	fps_label.add_theme_color_override("font_color", Color(0.65, 1.0, 0.65))
	fps_label.add_theme_font_override("font", font)
	layer.add_child(fps_label)
	var specs := [["挥砍", "slash", 0.95], ["格挡", "block", 0.8], ["闪避", "dodge", 0.5]]
	for i in specs.size():
		var b := Button.new()
		b.text = specs[i][0]
		b.custom_minimum_size = Vector2(76, 40)
		b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		b.position = Vector2(-250 + i * 84, -52)
		b.add_theme_font_size_override("font_size", 15)
		b.add_theme_font_override("font", font)
		var st: String = specs[i][1]
		var dur: float = specs[i][2]
		b.pressed.connect(func() -> void:
			if t >= chars[0].busy_until:
				travel(chars[0], st)
				chars[0].busy_until = t + dur
				has_target = false
				var P := poses()
				_old_goto(P.slash if st == "slash" else P.block if st == "block" else P.dodge, 0.22))
		layer.add_child(b)
	var go := Button.new()
	go.text = "进入战斗小样"
	go.custom_minimum_size = Vector2(128, 36)
	go.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	go.position = Vector2(-140, 8)
	go.add_theme_font_size_override("font_size", 15)
	go.add_theme_font_override("font", font)
	go.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://main.tscn"))
	layer.add_child(go)
	var go2 := Button.new()
	go2.text = "测试街道"
	go2.custom_minimum_size = Vector2(100, 36)
	go2.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	go2.position = Vector2(-140, 50)
	go2.add_theme_font_size_override("font_size", 15)
	go2.add_theme_font_override("font", font)
	go2.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://techart_test.tscn"))
	layer.add_child(go2)

# ---------- 样板街道 ----------
func _omni(pos: Vector3, color: Color, energy: float, range_m: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy * 3.0
	l.omni_attenuation = 1.6
	l.omni_range = range_m
	add_child(l)

func _neon_bar(pos: Vector3, size: Vector3, color: Color, energy := 1.6) -> void:
	box(self, pos, size, mat("", 0.4, 0.0, "", Vector3.ONE, Color(0.04, 0.04, 0.05), color, energy))

func _build_sample_street() -> void:
	var street := Node3D.new()
	add_child(street)
	# 地面: 沥青街道 + 石板人行道高差 + 金属平台
	var gm := tex_mat("embers_asphalt.jpg", 0.72, 0.05)
	gm.albedo_color = Color(0.42, 0.44, 0.41)
	quad(street, V(-12, 0, 6.5), V(12, 0, 6.5), V(12, 0, -1.6), V(-12, 0, -1.6), gm, Vector2(4.6, 1.9))
	var swm := tex_mat("embers_concrete.jpg", 0.88, 0.03, Vector3(7, 1, 1))
	swm.albedo_color = Color(0.50, 0.52, 0.48)
	box(street, V(0, 0.06, -2.6), Vector3(24, 0.12, 2.0), swm)
	box(street, V(6.8, 0.09, 3.4), Vector3(4.4, 0.18, 2.6), tex_mat("ground_metal.jpg", 0.55, 0.65, Vector3(2, 1.2, 1)))
	box(street, V(4.4, 0.045, 3.4), Vector3(0.5, 0.09, 2.6), tex_mat("ground_metal.jpg", 0.55, 0.65))
	# 地面不规则细节: 积水/裂缝/落叶/杂草/污渍 (避开中央对照台)
	var puddle_m := mat("", 0.12, 0.6, "", Vector3.ONE, Color(0.16, 0.22, 0.23, 0.82))
	puddle_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for p in [[-4.6, 1.2, 1.5], [4.9, 0.4, 1.1], [-7.8, 3.8, 1.9], [8.2, 5.2, 1.4]]:
		var d := cyl(street, V(p[0], 0.012, p[1]), p[2] * 0.5, 0.02, puddle_m)
		d.scale.z = 0.62
	var crack_m := mat("", 0.95, 0.0, "", Vector3.ONE, Color(0.08, 0.08, 0.075))
	for i in 9:
		var cx := -9.0 + i * 2.15 + sin(i * 7.3) * 0.7
		var cz := 0.2 + fmod(i * 1.37, 5.2)
		if absf(cx) < 3.2 and cz > 1.2:
			continue
		var cr := box(street, V(cx, 0.008, cz), Vector3(0.9 + fmod(i * 0.41, 0.8), 0.012, 0.035), crack_m)
		cr.rotation_degrees.y = i * 37.0
	var leaf_cols := [Color(0.42, 0.30, 0.16), Color(0.35, 0.34, 0.18), Color(0.30, 0.26, 0.14)]
	for i in 24:
		var lx := -10.5 + fmod(i * 1.618, 21.0)
		var lz := -1.2 + fmod(i * 2.399, 7.4)
		if absf(lx) < 3.0 and lz > 1.0:
			continue
		var lf := box(street, V(lx, 0.01, lz), Vector3(0.13, 0.012, 0.09),
			mat("", 0.95, 0.0, "", Vector3.ONE, leaf_cols[i % 3]))
		lf.rotation_degrees.y = i * 53.0
	var weed_m := mat("", 0.95, 0.0, "", Vector3.ONE, Color(0.24, 0.32, 0.18))
	for i in 16:
		var wx := -10.0 + i * 1.33
		var wz := -1.45 if i % 2 == 0 else 6.1
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.01; cm.bottom_radius = 0.055; cm.height = 0.16; cm.radial_segments = 7
		cone.mesh = cm
		cone.position = V(wx, 0.08, wz + sin(i * 3.7) * 0.16)
		cone.material_override = weed_m
		street.add_child(cone)
	var stain_m := mat("", 0.9, 0.0, "", Vector3.ONE, Color(0.13, 0.12, 0.10, 0.55))
	stain_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for p in [[-6.2, 4.6, 1.7], [3.1, 5.6, 1.3], [7.6, -0.6, 1.5]]:
		cyl(street, V(p[0], 0.006, p[1]), p[2] * 0.5, 0.01, stain_m)
	_glb_buildings(street)  # GLB 真实3D建筑: 城镇样板 + 模块套件拼第二栋
	# 霓虹独立自发光 + 局部动态光: 青蓝轮廓 / 橙红店铺 / 暖黄生活
	_neon_bar(V(-5.0, 5.55, -4.35), Vector3(3.4, 0.06, 0.05), Color(0.15, 0.85, 0.95))
	_neon_bar(V(5.5, 3.25, -4.02), Vector3(3.2, 0.06, 0.05), Color(1.0, 0.32, 0.20))
	_neon_bar(V(-5.0, 2.62, -4.35), Vector3(4.4, 0.05, 0.05), Color(1.0, 0.68, 0.30), 1.3)
	_omni(V(-5.0, 3.6, -3.4), Color(0.2, 0.75, 0.9), 0.10, 6.0)
	_omni(V(5.5, 3.2, -3.2), Color(1.0, 0.38, 0.22), 0.10, 6.0)
	_omni(V(-7.8, 2.2, -2.2), Color(1.0, 0.72, 0.42), 0.10, 7.0)
	_omni(V(-1.8, 3.3, -1.0), Color(1, 0.78, 0.5), 0.10, 6.0)
	# 跨街电线 + 灯串 (克制)
	var wire_m := mat("", 0.8, 0.2, "", Vector3.ONE, Color(0.07, 0.07, 0.07))
	for wi in 2:
		var wz := -0.9 + wi * 1.7
		var wy := 4.7 - wi * 0.35
		var wire := cyl(street, V(0, wy, wz), 0.014, 17.0, wire_m, Vector3(0, 0, 90))
		wire.rotation_degrees.x = 2.0
		for i in 11:
			var bx := -7.5 + i * 1.5
			var sag := -0.32 * (1.0 - pow(absf(bx) / 8.5, 2.0))
			var bulb := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.045; sm.height = 0.09; sm.radial_segments = 8; sm.rings = 6
			bulb.mesh = sm
			bulb.position = V(bx, wy + sag - 0.09, wz)
			bulb.material_override = mat("", 0.4, 0.0, "", Vector3.ONE, Color(0.1, 0.08, 0.05),
				Color(1.0, 0.72, 0.42) if i % 3 != 0 else Color(0.2, 0.8, 0.9), 1.5)
			street.add_child(bulb)
	# 街道道具: 货箱/油桶/路灯 (功能区旁)
	var crate_m := tex_mat("crates.webp", 0.85, 0.2)
	box(street, V(4.1, 0.44, -2.45), Vector3(0.85, 0.64, 0.85), crate_m)
	box(street, V(5.15, 0.38, -2.5), Vector3(0.65, 0.52, 0.65), crate_m).rotation_degrees.y = 16
	cyl(street, V(-3.7, 0.57, -2.45), 0.3, 0.9, tex_mat("barrels.webp", 0.6, 0.55))
	cyl(street, V(-1.8, 1.7, -1.7), 0.045, 3.4, mat("", 0.5, 0.8, "", Vector3.ONE, Color(0.2, 0.2, 0.2)))
	_neon_bar(V(-1.8, 3.45, -1.42), Vector3(0.16, 0.09, 0.5), Color(1, 0.76, 0.46), 1.8)


# ---------- GLB 建筑整合 (Hao 资源包: Modular Kit + Town Sample) ----------
var _kit_inst: Node3D = null
func _kit_module(name: String, pos: Vector3, yaw_deg := 0.0) -> Node3D:
	if _kit_inst == null:
		_kit_inst = load("res://assets/models/Wasteland_Modular_Kit.glb").instantiate()
	var src: Node = _kit_inst.find_child(name, false, false)
	if src == null:
		push_warning("kit module missing: " + name)
		return null
	var dup: Node3D = src.duplicate()
	for mi in dup.find_children("*", "MeshInstance3D", true, false):
		var m2 := mi as MeshInstance3D
		if m2.mesh:
			for si in m2.mesh.get_surface_count():
				var sm: Material = m2.mesh.surface_get_material(si)
				if sm is StandardMaterial3D:
					var dm: StandardMaterial3D = sm.duplicate()
					dm.albedo_color = dm.albedo_color * Color(0.52, 0.58, 0.54)
					m2.set_surface_override_material(si, dm)
	dup.position = pos
	dup.rotation_degrees.y = yaw_deg
	add_child(dup)
	return dup

func _register_occluder(root: Node3D, aabb: AABB) -> void:
	# 遮挡渐隐: 复制材质后收集, _process 按角色位置调 alpha; AABB 同时作碰撞/不可行走区
	var mats: Array = []
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m2 := mi as MeshInstance3D
		if m2.mesh:
			for si in m2.mesh.get_surface_count():
				var src: Material = m2.get_surface_override_material(si)
				if src == null:
					src = m2.mesh.surface_get_material(si)
				if src is StandardMaterial3D:
					var dup: StandardMaterial3D = src.duplicate()
					dup.albedo_color = dup.albedo_color * Color(0.52, 0.58, 0.54)
					m2.set_surface_override_material(si, dup)
					mats.append(dup)
	buildings.append({"root": root, "mats": mats, "aabb": aabb})
	print("[sample] occluder mats=", mats.size(), " first_albedo=", mats[0].albedo_color if mats.size() else null)

func _glb_buildings(street: Node3D) -> void:
	# 左: 城镇样板整栋 (窗框/门洞/外部楼梯/露台/屋顶种植/霓虹真实几何)
	var town: Node3D = load("res://assets/models/Wasteland_Town_Sample.glb").instantiate()
	town.position = V(-5.0, 0, -7.2)
	town.scale = Vector3.ONE * 0.9
	add_child(town)
	for n in town.find_children("*", "MeshInstance3D", true, false):
		if "courtyard" in n.name.to_lower():
			(n as Node3D).visible = false  # 用项目街道地面, 避免样板院地面盖街
			print("[sample] hide courtyard node=", n.name)
	for l in town.find_children("*", "OmniLight3D", true, false):
		var ol := l as OmniLight3D
		ol.light_energy = 0.35  # GLB 内嵌强度 4891/5435 物理单位, 直接用会爆光
		ol.omni_range = 6.0
		ol.omni_attenuation = 1.6
	_register_occluder(town, AABB(V(-9.05, 0, -9.9), Vector3(8.1, 5.4, 5.4)))
	# 右: 模块套件拼第二栋 (卷帘门店+门墙+窗墙两层+楼板屋顶+走廊+楼梯+种植/桌凳/空调/灯管)
	var bx := 5.5
	var bz := -4.2
	_kit_module("Wall_Shutter_3x3", V(bx - 3.0, 0.12, bz))
	_kit_module("Wall_Door_3x3", V(bx, 0.12, bz))
	_kit_module("Wall_Window_3x3", V(bx + 3.0, 0.12, bz))
	_kit_module("Wall_Window_3x3", V(bx - 3.0, 3.12, bz))
	_kit_module("Wall_Plain_3x3", V(bx, 3.12, bz))
	_kit_module("Wall_Window_3x3", V(bx + 3.0, 3.12, bz))
	_kit_module("Wall_Plain_3x3", V(bx - 4.5, 0.12, bz - 1.5), 90)
	_kit_module("Wall_Plain_3x3", V(bx + 4.5, 0.12, bz - 1.5), -90)
	_kit_module("Wall_Plain_3x3", V(bx - 4.5, 3.12, bz - 1.5), 90)
	_kit_module("Wall_Plain_3x3", V(bx + 4.5, 3.12, bz - 1.5), -90)
	for dx in [-3.0, 0.0, 3.0]:
		_kit_module("Roof_Floor_Slab_3x3", V(bx + dx, 6.12, bz - 1.5))
		_kit_module("Catwalk_3m", V(bx + dx, 3.02, bz + 0.85))
	_kit_module("Stair_3m_Rise", V(bx + 4.6, 0.1, bz + 2.6), 180)
	_kit_module("Neon_Warm_2p5m", V(bx, 2.85, bz + 0.25))
	_kit_module("Neon_Cyan_2p5m", V(bx - 3.0, 5.85, bz + 0.25))
	_kit_module("Roof_Planter", V(bx - 2.6, 6.2, bz - 1.8))
	_kit_module("Roof_Planter", V(bx + 1.8, 6.2, bz - 2.2))
	_kit_module("Outdoor_Table_Benches", V(bx + 0.4, 6.2, bz - 0.9))
	_kit_module("Wall_Condenser", V(bx + 3.6, 4.6, bz + 0.3))
	_kit_module("Outdoor_Table_Benches", V(bx - 3.4, 0.12, bz + 1.9))
	buildings.append({"root": street, "mats": [], "aabb": AABB(V(bx - 4.5, 0, bz - 3.0), Vector3(9.0, 6.1, 3.2))})

func _life_modules(street: Node3D) -> void:
	var metal := mat("", 0.5, 0.75, "", Vector3.ONE, Color(0.34, 0.33, 0.31))
	var wood := mat("", 0.9, 0.0, "", Vector3.ONE, Color(0.36, 0.28, 0.20))
	# 屋顶平台+栏杆+种植区 (诊所楼顶, NPC 种植)
	box(street, V(-5.6, 4.66, -5.6), Vector3(4.6, 0.1, 3.6), tex_mat("roof_concrete.jpg", 0.85, 0.1, Vector3(2, 1.6, 1)))
	for i in 9:
		cyl(street, V(-7.8 + i * 0.55, 5.15, -3.95), 0.022, 0.9, metal)
	cyl(street, V(-5.6, 5.58, -3.95), 0.025, 4.6, metal, Vector3(0, 0, 90))
	cyl(street, V(-5.6, 5.22, -3.95), 0.018, 4.6, metal, Vector3(0, 0, 90))
	var soil := mat("", 0.98, 0.0, "", Vector3.ONE, Color(0.22, 0.17, 0.12))
	var crop := mat("", 0.95, 0.0, "", Vector3.ONE, Color(0.26, 0.42, 0.22))
	for i in 3:
		box(street, V(-6.9 + i * 1.15, 4.86, -6.6), Vector3(0.95, 0.32, 0.6), wood)
		box(street, V(-6.9 + i * 1.15, 5.06, -6.6), Vector3(0.88, 0.1, 0.52), soil)
		for j in 4:
			var c := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.02; cm.bottom_radius = 0.13; cm.height = 0.4; cm.radial_segments = 7
			c.mesh = cm
			c.position = V(-7.22 + i * 1.15 + j * 0.22, 5.3, -6.6)
			c.material_override = crop
			street.add_child(c)
	# 外置楼梯 (酒馆侧面通屋顶)
	for i in 10:
		box(street, V(3.35, 0.28 + i * 0.5, -3.1 - i * 0.34), Vector3(0.9, 0.09, 0.36), metal)
	cyl(street, V(3.82, 2.9, -4.6), 0.025, 5.6, metal, Vector3(56, 0, 0))
	# 雨棚 (酒馆+武器店门前) + 酒馆外桌椅
	for spec in [[0.2, -3.35, Color(0.40, 0.30, 0.24)], [6.0, -3.35, Color(0.30, 0.34, 0.32)]]:
		var aw := box(street, V(spec[0], 2.72, spec[1]), Vector3(4.2, 0.06, 1.15),
			mat("", 0.92, 0.0, "", Vector3.ONE, spec[2]))
		aw.rotation_degrees.x = 14
		cyl(street, V(spec[0] - 1.95, 1.3, spec[1] + 0.5), 0.03, 2.6, metal)
		cyl(street, V(spec[0] + 1.95, 1.3, spec[1] + 0.5), 0.03, 2.6, metal)
	box(street, V(-0.75, 0.52, -2.55), Vector3(0.95, 0.07, 0.7), wood)
	for dx in [-0.4, 0.4]:
		for dz in [-0.26, 0.26]:
			cyl(street, V(-0.75 + dx, 0.3, -2.55 + dz), 0.028, 0.5, metal)
	box(street, V(-1.45, 0.34, -2.55), Vector3(0.42, 0.06, 0.42), wood)
	box(street, V(-0.05, 0.34, -2.55), Vector3(0.42, 0.06, 0.42), wood)
	# 管道竖管组 (建筑正面外置)
	for px in [-3.15, 2.85, 8.35]:
		cyl(street, V(px, 2.2, -3.42), 0.06, 4.4, mat("", 0.45, 0.8, "", Vector3.ONE, Color(0.36, 0.29, 0.24)))
		cyl(street, V(px, 4.35, -3.62), 0.06, 0.55, mat("", 0.45, 0.8, "", Vector3.ONE, Color(0.36, 0.29, 0.24)), Vector3(90, 0, 0))

# ---------- 旧立方体代理 (旧动作驱动可视化, 与新模型同时间轴) ----------
func _seg(name: String, thick: float, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	mi.mesh = bm
	mi.material_override = mat("", 0.85, 0.05, "", Vector3.ONE, color)
	mi.set_meta("thick", thick)
	old_root.add_child(mi)
	old_parts[name] = mi

func _place_seg(name: String, a: Vector3, b: Vector3) -> void:
	var mi: MeshInstance3D = old_parts[name]
	var d := b - a
	var len := maxf(d.length(), 0.001)
	mi.position = (a + b) * 0.5
	mi.basis = Basis(Quaternion(Vector3.UP, d / len)).scaled(
		Vector3(mi.get_meta("thick"), len, mi.get_meta("thick")))

func _build_old_proxy(pos: Vector3, yaw_deg: float) -> void:
	old_root = Node3D.new()
	old_root.position = pos
	old_root.rotation_degrees.y = yaw_deg
	add_child(old_root)
	var coat := Color(0.30, 0.34, 0.40)
	var dark := Color(0.16, 0.17, 0.19)
	_seg("torso", 0.38, coat); _seg("head", 0.20, Color(0.55, 0.48, 0.42))
	_seg("rarm", 0.13, coat); _seg("rfore", 0.11, dark)
	_seg("larm", 0.13, coat); _seg("lfore", 0.11, dark)
	_seg("rup", 0.16, dark); _seg("rleg", 0.13, dark)
	_seg("lup", 0.16, dark); _seg("lleg", 0.13, dark)
	_seg("sword", 0.035, Color(0.75, 0.78, 0.82))
	var label := Label3D.new()
	label.font = load("res://assets/font_subset.ttf")
	label.text = "旧代理"
	label.font_size = 64
	label.pixel_size = 0.004
	label.position = Vector3(0, 2.05, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(0.85, 0.82, 0.72)
	old_root.add_child(label)
	var P := poses()
	old_cur = P.stance.duplicate()
	old_from = P.stance.duplicate()
	old_to = P.stance.duplicate()
	_apply_old_pose(old_cur)

func _apply_old_pose(p: Dictionary) -> void:
	var hp: Vector3 = p.get("hips_pos", Vector3.ZERO)
	var hips := V(hp.x, 0.94 + hp.y, hp.z)
	var chest := hips + (p.spine as Vector3).normalized() * 0.46
	var head_top := chest + (p.head as Vector3).normalized() * 0.34
	_place_seg("torso", hips, chest)
	_place_seg("head", chest + V(0, 0.08, 0.02), chest + V(0, 0.42, 0.06))
	var rsh := chest + V(0.19, 0.03, 0)
	var lsh := chest + V(-0.19, 0.03, 0)
	var relb := rsh + (p.rarm as Vector3).normalized() * 0.30
	var rhand := relb + (p.rfore as Vector3).normalized() * 0.28
	var lelb := lsh + (p.larm as Vector3).normalized() * 0.30
	var lhand := lelb + (p.lfore as Vector3).normalized() * 0.28
	_place_seg("rarm", rsh, relb); _place_seg("rfore", relb, rhand)
	_place_seg("larm", lsh, lelb); _place_seg("lfore", lelb, lhand)
	_place_seg("sword", rhand, rhand + (p.rhand as Vector3).normalized() * 0.85)
	var rhip := hips + V(0.12, -0.03, 0)
	var lhip := hips + V(-0.12, -0.03, 0)
	var rknee := rhip + (p.rup as Vector3).normalized() * 0.44
	var rfoot := rknee + (p.rleg as Vector3).normalized() * 0.42
	var lknee := lhip + (p.lup as Vector3).normalized() * 0.44
	var lfoot := lknee + (p.lleg as Vector3).normalized() * 0.42
	_place_seg("rup", rhip, rknee); _place_seg("rleg", rknee, rfoot)
	_place_seg("lup", lhip, lknee); _place_seg("lleg", lknee, lfoot)

func _old_goto(pose: Dictionary, dur: float) -> void:
	old_from = old_cur.duplicate()
	old_to = pose.duplicate()
	old_t = 0.0
	old_dur = maxf(dur, 0.01)

func _step_old(delta: float) -> void:
	if old_t >= 1.0:
		return
	old_t = minf(old_t + delta / old_dur, 1.0)
	var k := old_t * old_t * (3.0 - 2.0 * old_t)
	for key in old_to:
		var a = old_from.get(key, old_to[key])
		var b = old_to[key]
		if a is Vector3 and b is Vector3:
			old_cur[key] = (a as Vector3).lerp(b, k) if key == "hips_pos" else (a as Vector3).slerp(b, k)
	_apply_old_pose(old_cur)

# ---------- 主循环: NPC 生活 + 分离/遮挡 + 帧捕获 ----------
func _unhandled_input(event: InputEvent) -> void:
	if not demo:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				cam_dist = clampf(cam_dist * 0.9, 9.0, 32.0)
				return
			if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				cam_dist = clampf(cam_dist * 1.1, 9.0, 32.0)
				return
		if event is InputEventMagnifyGesture:
			cam_dist = clampf(cam_dist / (event as InputEventMagnifyGesture).factor, 9.0, 32.0)
			return
	super(event)

func _process(delta: float) -> void:
	t += delta
	_step_old(delta)
	if not demo:
		player_input(delta)
		if fps_label:
			fps_acc += delta
			fps_frames += 1
			if fps_acc >= 0.5:
				fps_label.text = "FPS %d" % int(round(fps_frames / fps_acc))
				fps_acc = 0.0
				fps_frames = 0
		var pp: Vector3 = chars[0].root.position
		var want := Vector3(clampf(pp.x * 0.55, -4.5, 4.5), 1.2, clampf(pp.z * 0.5 - 1.6, -3.2, 1.6))
		cam_target = cam_target.lerp(want, minf(delta * 3.0, 1.0))
		set_cam55(cam_target, cam_dist, -16)
	# NPC 生活行为
	var shop: Dictionary = life.shop
	shop.root.position.x = 4.9 + sin(t * 0.45) * 0.85
	shop.target_yaw = 90 if cos(t * 0.45) > 0 else -90
	var patrol: Dictionary = life.patrol
	patrol.root.position.x = -4.6 + sin(t * 0.22) * 2.6
	patrol.root.position.z = -0.9
	patrol.target_yaw = 90 if cos(t * 0.22) > 0 else -90
	if int(t * 2.0) % 9 == 0:
		travel(life.chat_a, "probe")
		travel(life.roof, "probe")
	for c in chars:
		var cur: float = c.root.rotation_degrees.y
		var diff := wrapf(c.target_yaw - cur, -180, 180)
		c.root.rotation_degrees.y = cur + clampf(diff, -220 * delta, 220 * delta)
	# 群战间距硬约束 (同高层才推, 屋顶 NPC 不参与)
	for _iter in 3:
		for i in chars.size():
			for j in range(i + 1, chars.size()):
				var a: Node3D = chars[i].root
				var b: Node3D = chars[j].root
				if absf(a.position.y - b.position.y) > 1.0:
					continue
				var d := b.position - a.position
				d.y = 0
				var dist := d.length()
				if dist < 0.85 and dist > 0.001:
					var push := d.normalized() * (0.85 - dist) * 0.5
					a.position -= push
					b.position += push
	# 建筑遮挡半透明
	for bd in buildings:
		var ab: AABB = bd.aabb
		var occluded := false
		for c in chars:
			var p: Vector3 = c.root.position
			if p.y < 1.0 and p.z < ab.position.z and p.x > ab.position.x - 1.0 and p.x < ab.position.x + ab.size.x + 1.0:
				occluded = true
		for m in bd.mats:
			var mm: StandardMaterial3D = m
			mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if occluded else BaseMaterial3D.TRANSPARENCY_DISABLED
			mm.albedo_color.a = 0.32 if occluded else 1.0
	if capturing:
		frame_acc2 += delta
		if frame_acc2 > 0.13:
			frame_acc2 = 0.0
			var img := get_viewport().get_texture().get_image()
			img.save_png("res://screenshots/sample_frames/f%03d.png" % frame_i2)
			frame_i2 += 1

func shot2(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://screenshots/sample_" + name + ".png")
	print("[sample] shot ", name)

# ---------- 对照时间线: 旧招式时长/命中点原样 (legacy_act_data.json) ----------
func run_sample() -> void:
	var P := poses()
	var cmp: Dictionary = chars[0]
	await wait(0.8)
	await shot2("01_wide")
	# 近景对照台
	set_cam55(V(0, 0.85, 2.3), 8.6, -10)
	travel(cmp, "stance")
	_old_goto(P.stance, 0.3)
	act_label.text = "对峙架势 · 试探"
	await wait(0.9)
	travel(cmp, "probe")
	_old_goto(P.stance2, 0.4)
	await wait(0.55)
	await shot2("02_compare_stance")
	# 面 men: dur0.62 hit_at0.322 (旧值不变) 前摇->命中同步截图->收招
	act_label.text = "面 · 命中同步"
	travel(cmp, "slash")
	_old_goto(P.windup, 0.20)
	await wait(0.20)
	_old_goto(P.slash, 0.122)
	await wait(0.122)
	await shot2("03_men_hit_sync")
	_old_goto(P.stance, 0.298)
	await wait(0.65)
	# 格挡 -> 反击 -> 闪避
	act_label.text = "格挡 · 反击 · 闪避"
	travel(cmp, "block")
	_old_goto(P.block, 0.16)
	await wait(0.55)
	await shot2("04_block")
	travel(cmp, "counter")
	_old_goto(P.windup, 0.22)
	await wait(0.22)
	_old_goto(P.slash, 0.14)
	await wait(0.45)
	travel(cmp, "dodge")
	_old_goto(P.dodge, 0.22)
	await wait(0.5)
	await shot2("05_dodge")
	_old_goto(P.stance, 0.3)
	travel(cmp, "stance")
	await wait(0.6)
	# 受击 -> 倒地 -> 起身
	act_label.text = "受击 · 倒地 · 起身"
	travel(cmp, "hit")
	_old_goto(P.hit, 0.14)
	await wait(0.5)
	travel(cmp, "fall")
	_old_goto(P.fall, 0.55)
	await wait(1.05)
	await shot2("06_fall")
	travel(cmp, "getup")
	_old_goto(P.kneel, 0.6)
	await wait(0.6)
	_old_goto(P.stance, 0.55)
	await wait(0.75)
	travel(cmp, "stance")
	# NPC 生活近景 + 全景收尾
	act_label.text = "NPC 生活 · 酒馆对谈 / 屋顶种植 / 商店整理 / 军人走动"
	set_cam55(V(-3.6, 1.6, -3.8), 16.5, -14)
	await wait(1.1)
	await shot2("07_npc_life")
	set_cam55(V(0, 1.4, -1.8), 27.0, -16)
	act_label.text = "样板街道 · 新旧对照"
	await wait(0.9)
	await shot2("08_final")
	capturing = false
	print("[sample] DONE frames=", frame_i2)
	get_tree().quit()
