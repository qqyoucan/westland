extends Node3D
## 《霓虹余烬》第一版夜市样板 (2026-12-21 Hao 批准立案, 先截图确认画风)
## 2.5D 等距: 正交相机 45° 方位 / ~36° 俯角, LowPoly 人物复用主线
## lowpoly_actor.gd (七头身弱关节), 建筑分层立面 + 假辉光, 克制霓虹, 无雨。
## 本轮只做画风样板: 不接 48 招判定/成长/惩罚系统, 不托管。

const LowPoly := preload("res://scripts/lowpoly_actor.gd")

var font: FontFile
var rng := RandomNumberGenerator.new()
var cam: Camera3D
var clinic_close := false
var rigs: Array = [] # {rig, actor}

# ---------- 材质 / 几何小工具 ----------

func M(c: Color, rough := 0.85, metal := 0.0, emis := Color(0, 0, 0), e := 0.0,
		tex := "", uv := Vector2.ONE, alpha := 1.0, unshaded := false, add := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	m.roughness = rough
	m.metallic = metal
	if tex != "":
		m.albedo_texture = load("res://assets/tex/" + tex) as Texture2D
		m.uv1_scale = Vector3(uv.x, uv.y, 1.0)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if e > 0.0:
		m.emission_enabled = true
		m.emission = emis
		m.emission_energy_multiplier = e
	if alpha < 1.0 or add:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func box(parent: Node, pos: Vector3, size: Vector3, mat: Material, rot := Vector3.ZERO, shadow := true) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	n.mesh = bm
	n.position = pos
	n.rotation = rot
	if not shadow:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n

func cyl(parent: Node, pos: Vector3, r: float, h: float, mat: Material, rot := Vector3.ZERO, r_top := -1.0) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r if r_top < 0.0 else r_top
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 14
	cm.material = mat
	n.mesh = cm
	n.position = pos
	n.rotation = rot
	parent.add_child(n)
	return n

func sph(parent: Node, pos: Vector3, r: float, mat: Material, scl := Vector3.ONE) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 14
	sm.rings = 8
	sm.material = mat
	n.mesh = sm
	n.position = pos
	n.scale = scl
	parent.add_child(n)
	return n

func tube(parent: Node, a: Vector3, b: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var dir := b - a
	var n := cyl(parent, (a + b) * 0.5, r, dir.length(), mat)
	n.quaternion = Quaternion(Vector3.UP, dir.normalized())
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

func quad(parent: Node, pos: Vector3, size: Vector2, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	q.material = mat
	n.mesh = q
	n.position = pos
	n.rotation = rot
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n

## 地面光池 / 湿反光: 径向渐变贴图平铺, 加色混合
func glow_flat(parent: Node, pos: Vector3, size: Vector2, c: Color, alpha: float, rot_y := 0.0) -> void:
	var m := M(c, 1.0, 0.0, Color(0, 0, 0), 0.0, "glow.png", Vector2.ONE, alpha, true, true)
	quad(parent, pos, size, m, Vector3(-PI / 2.0, 0.0, rot_y))

## 朝向镜头的光晕片 (霓虹/灯笼假辉光)
func glow_bill(parent: Node, pos: Vector3, size: float, c: Color, alpha: float) -> void:
	var m := M(c, 1.0, 0.0, Color(0, 0, 0), 0.0, "glow.png", Vector2.ONE, alpha, true, true)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad(parent, pos, Vector2(size, size), m)

func label3d(parent: Node, text: String, pos: Vector3, h: float, c: Color,
		rot_y := 0.0, billboard := false, outline := 10) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font
	l.font_size = 128
	l.pixel_size = h / 128.0
	l.modulate = c
	l.outline_size = outline
	l.outline_modulate = Color(0.02, 0.02, 0.03, 0.9)
	l.position = pos
	l.rotation.y = rot_y
	l.shaded = false
	l.double_sided = true
	if billboard:
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	parent.add_child(l)
	return l

func omni(parent: Node, pos: Vector3, c: Color, energy: float, range_m: float) -> void:
	var o := OmniLight3D.new()
	o.position = pos
	o.light_color = c
	o.light_energy = energy
	o.omni_range = range_m
	o.omni_attenuation = 1.35
	o.shadow_enabled = false
	parent.add_child(o)

# ---------- 人物 (复用主线 LowPoly + 关节姿态) ----------

class Rig:
	extends Node3D
	var visual_root: Node3D
	var hips: Node3D
	var torso: Node3D
	var head: Node3D
	var arm_r: Node3D
	var fore_r: Node3D
	var hand_r: Node3D
	var arm_l: Node3D
	var fore_l: Node3D
	var hand_l: Node3D
	var leg_r: Node3D
	var shin_r: Node3D
	var foot_r: Node3D
	var leg_l: Node3D
	var shin_l: Node3D
	var foot_l: Node3D
	var draw_k := 1.0
	var weapon := 0
	var sword: Node3D
	var dagger2: Node3D

func _joint(rig: Rig, p: Vector3, rot := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = p
	n.rotation = rot
	rig.add_child(n)
	return n

## pose: 关节局部坐标 (人物面朝 +Z), grip/blade_dir 决定武器朝向
func make_actor(pos: Vector3, rot_y: float, cfg: Dictionary, pose: Dictionary, weapon_kind: String) -> Rig:
	var rig := Rig.new()
	rig.position = pos
	rig.rotation.y = rot_y
	add_child(rig)
	var actor: Node3D = LowPoly.new()
	rig.add_child(actor)
	rig.visual_root = actor
	rig.hips = _joint(rig, pose["hips"])
	rig.torso = _joint(rig, pose["torso"], pose.get("torso_rot", Vector3.ZERO))
	rig.head = _joint(rig, pose["head"], pose.get("head_rot", Vector3.ZERO))
	rig.arm_r = _joint(rig, pose["sh_r"])
	rig.fore_r = _joint(rig, pose["el_r"])
	rig.hand_r = _joint(rig, pose["wr_r"])
	rig.arm_l = _joint(rig, pose["sh_l"])
	rig.fore_l = _joint(rig, pose["el_l"])
	rig.hand_l = _joint(rig, pose["wr_l"])
	rig.leg_r = _joint(rig, pose["hip_r"])
	rig.shin_r = _joint(rig, pose["knee_r"])
	rig.foot_r = _joint(rig, pose["ank_r"], pose.get("foot_rot_r", Vector3.ZERO))
	rig.leg_l = _joint(rig, pose["hip_l"])
	rig.shin_l = _joint(rig, pose["knee_l"])
	rig.foot_l = _joint(rig, pose["ank_l"], pose.get("foot_rot_l", Vector3.ZERO))
	rig.weapon = 1 if weapon_kind == "katana" else 0 # 双手握柄走主线 weapon=1 左手持械分支
	if weapon_kind != "none":
		var grip: Vector3 = pose["grip"]
		var dir: Vector3 = (pose["blade_dir"] as Vector3).normalized()
		var sw := Node3D.new()
		sw.position = grip
		var y := dir
		var x := Vector3.UP.cross(y)
		if x.length() < 0.01:
			x = Vector3.RIGHT
		x = x.normalized()
		var z := x.cross(y).normalized()
		sw.basis = Basis(x, y, z)
		rig.add_child(sw)
		rig.sword = sw
		_build_weapon(sw, weapon_kind)
	actor.make_actor(cfg)
	rigs.append({"rig": rig, "actor": actor})
	return rig

func _build_weapon(sw: Node3D, kind: String) -> void:
	var steel := M(Color("#c8ccd2"), 0.28, 0.9)
	var dark := M(Color("#23211f"), 0.8)
	match kind:
		"katana":
			# 刃: 微弧用两段, 刃口亮线
			box(sw, Vector3(0, 0.34, 0), Vector3(0.052, 0.62, 0.011), steel, Vector3(0, 0, 0.03))
			box(sw, Vector3(0.018, 0.78, 0), Vector3(0.042, 0.30, 0.010), steel, Vector3(0, 0, 0.10))
			box(sw, Vector3(0.028, 0.45, 0), Vector3(0.008, 0.80, 0.013), M(Color("#eef2f6"), 0.18, 0.95), Vector3(0, 0, 0.05))
			cyl(sw, Vector3(0, 0.015, 0), 0.058, 0.016, M(Color("#4a3b28"), 0.5, 0.6))
			cyl(sw, Vector3(0, -0.145, 0), 0.021, 0.27, dark)
			cyl(sw, Vector3(0, -0.29, 0), 0.024, 0.03, M(Color("#6a5636"), 0.5, 0.6))
			# 刀鞘挂腰 (由 rig 侧另加不便, 此处略)
		"pipe":
			cyl(sw, Vector3(0, 0.30, 0), 0.026, 0.78, M(Color("#7a6a58"), 0.45, 0.8))
			cyl(sw, Vector3(0, -0.05, 0), 0.029, 0.20, dark)
			cyl(sw, Vector3(0, 0.68, 0), 0.032, 0.06, M(Color("#5c4c3c"), 0.5, 0.7))
		"knife":
			box(sw, Vector3(0, 0.19, 0), Vector3(0.038, 0.30, 0.009), steel, Vector3(0, 0, 0.04))
			cyl(sw, Vector3(0, -0.05, 0), 0.019, 0.13, dark)
		"baton":
			cyl(sw, Vector3(0, 0.24, 0), 0.022, 0.55, M(Color("#2c2e33"), 0.4, 0.7))
			sph(sw, Vector3(0, 0.53, 0), 0.03, M(Color("#3d4046"), 0.4, 0.7))

func pose_all() -> void:
	for r in rigs:
		(r["actor"] as Node3D).pose_actor(r["rig"])

# ---------- 环境 / 地面 ----------

func build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.025, 0.035, 0.065)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.22, 0.28, 0.42)
	env.ambient_light_energy = 0.40
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.02
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.07, 0.11)
	env.fog_density = 0.006
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 0.9
	env.glow_bloom = 0.08
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.92
	env.adjustment_contrast = 1.04
	we.environment = env
	add_child(we)
	# 冷月光: 弱方向光定形 + 阴影
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.light_color = Color(0.62, 0.72, 0.92)
	sun.light_energy = 0.38
	sun.shadow_opacity = 0.5
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	add_child(cam)

func set_camera(target: Vector3, ortho: float) -> void:
	var dir := Vector3(0.565, 0.588, 0.565) # 45° 方位, ~36° 俯角
	cam.position = target + dir * 34.0
	cam.look_at(target, Vector3.UP)
	cam.size = ortho
	cam.far = 90.0

func build_ground() -> void:
	# 外圈沥青
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(56, 56)
	pm.material = M(Color(0.20, 0.20, 0.23), 0.95, 0.0, Color(0, 0, 0), 0.0, "embers_asphalt.jpg", Vector2(10, 10))
	g.mesh = pm
	g.position.y = -0.02
	add_child(g)
	# 中央石板广场 (参考图大块铺地)
	var plaza := MeshInstance3D.new()
	var pp := PlaneMesh.new()
	pp.size = Vector2(23, 17)
	pp.material = M(Color(0.66, 0.60, 0.52), 0.82, 0.0, Color(0, 0, 0), 0.0, "slabs.png", Vector2(6, 4.5))
	plaza.mesh = pp
	plaza.position = Vector3(0, 0.0, -0.5)
	add_child(plaza)
	# 排水沟 + 井盖
	var dark := M(Color("#26262a"), 0.6, 0.4)
	box(self, Vector3(-1.5, 0.012, 3.4), Vector3(9.0, 0.025, 0.42), dark, Vector3(0, 0.0, 0), false)
	for i in range(12):
		box(self, Vector3(-5.6 + i * 0.75, 0.028, 3.4), Vector3(0.09, 0.012, 0.36), M(Color("#3c3e44"), 0.5, 0.6), Vector3.ZERO, false)
	cyl(self, Vector3(3.8, 0.015, 2.6), 0.42, 0.03, dark)
	cyl(self, Vector3(3.8, 0.033, 2.6), 0.34, 0.012, M(Color("#33353b"), 0.5, 0.6))
	# 路沿: 北侧摊前与西侧两条, 打断广场边缘
	var curb := M(Color("#55504a"), 0.95, 0.0, Color(0, 0, 0), 0.0, "embers_concrete.jpg", Vector2(8, 0.4))
	box(self, Vector3(-2.45, 0.055, -3.82), Vector3(13.0, 0.11, 0.34), curb, Vector3.ZERO, false)
	box(self, Vector3(-7.55, 0.055, 0.4), Vector3(0.34, 0.11, 9.5), curb, Vector3.ZERO, false)
	for i in range(13):
		box(self, Vector3(-8.6 + i * 0.98, 0.115, -3.82), Vector3(0.05, 0.012, 0.30), M(Color("#38342f"), 0.95), Vector3.ZERO, false)
	# 北侧排水沟 (摊前) + 格栅
	box(self, Vector3(-2.33, 0.014, -3.38), Vector3(12.75, 0.028, 0.34), dark, Vector3.ZERO, false)
	for i in range(17):
		box(self, Vector3(-8.4 + i * 0.76, 0.032, -3.38), Vector3(0.08, 0.012, 0.28), M(Color("#3c3e44"), 0.5, 0.6), Vector3.ZERO, false)
	# 破损地面: 翘起/缺角石板 + 裂缝线 + 污渍, 打散方砖网格 (全平贴, 中央空地不堆道具)
	for i in range(13):
		var bp := Vector3(rng.randf_range(-9.0, 9.0), 0.016, rng.randf_range(-3.1, 5.2))
		var bc: Color = [Color(0.82, 0.76, 0.66), Color(0.72, 0.67, 0.58), Color(0.88, 0.82, 0.72)][rng.randi_range(0, 2)]
		box(self, bp, Vector3(rng.randf_range(0.55, 1.05), 0.03, rng.randf_range(0.45, 0.85)),
			M(bc, 0.94, 0.0, Color(0, 0, 0), 0.0, "slabs.png", Vector2(0.7, 0.7)),
			Vector3(rng.randf_range(-0.02, 0.02), rng.randf_range(0, PI), rng.randf_range(-0.02, 0.02)), false)
	for i in range(18):
		var cp := Vector3(rng.randf_range(-9.2, 9.2), 0.022, rng.randf_range(-3.2, 5.4))
		box(self, cp, Vector3(rng.randf_range(0.3, 0.9), 0.012, 0.022),
			M(Color("#37312a"), 1.0), Vector3(0, rng.randf_range(0, PI), 0), false)
	for i in range(4):
		var dp := Vector3(rng.randf_range(-8.5, 8.5), 0.014, rng.randf_range(-3.0, 5.0))
		box(self, dp, Vector3(rng.randf_range(0.35, 0.7), 0.026, rng.randf_range(0.35, 0.7)),
			M(Color("#453e34"), 1.0), Vector3(0, rng.randf_range(0, PI), 0), false)
	# 地面散落: 纸屑/碎砖小块
	for i in range(46):
		var p := Vector3(rng.randf_range(-9.5, 9.5), 0.02, rng.randf_range(-6.5, 5.5))
		var c: Color = [Color("#8a7c66"), Color("#6e6252"), Color("#9a8c74"), Color("#5c564c")][rng.randi_range(0, 3)]
		box(self, p, Vector3(rng.randf_range(0.08, 0.3), 0.025, rng.randf_range(0.08, 0.24)),
			M(c, 0.95), Vector3(0, rng.randf_range(0, PI), 0), false)

# ---------- 建筑立面 ----------

func building(pos: Vector3, size: Vector3, rot_y: float, tint: Color, floors: int) -> Node3D:
	var b := Node3D.new()
	b.position = pos
	b.rotation.y = rot_y
	add_child(b)
	var wall := M(tint, 0.92, 0.0, Color(0, 0, 0), 0.0, "embers_concrete.jpg",
		Vector2(size.x / 3.2, size.y / 3.2))
	box(b, Vector3(0, size.y * 0.5, 0), size, wall)
	# 屋顶女儿墙 + 水箱/天线剪影
	box(b, Vector3(0, size.y + 0.14, size.z * 0.5 - 0.09), Vector3(size.x, 0.3, 0.18), M(tint.darkened(0.25), 0.95))
	cyl(b, Vector3(-size.x * 0.3, size.y + 0.55, -0.4), 0.55, 1.1, M(Color("#4c4a46"), 0.8, 0.3))
	tube(b, Vector3(size.x * 0.34, size.y, -0.3), Vector3(size.x * 0.34, size.y + 1.7, -0.3), 0.022, M(Color("#1c1e22"), 0.6, 0.5))
	tube(b, Vector3(size.x * 0.34 - 0.4, size.y + 1.45, -0.3), Vector3(size.x * 0.34 + 0.4, size.y + 1.45, -0.3), 0.014, M(Color("#1c1e22"), 0.6, 0.5))
	# 窗格: 暖光/冷光/暗窗混排, 带窗框与空调外机
	var frame := M(Color("#2e2c2a"), 0.8)
	for f in range(floors):
		var wy := 2.1 + f * 1.85
		if wy > size.y - 0.7:
			break
		var cols := int(size.x / 1.35)
		for ci in range(cols):
			var wx := -size.x * 0.5 + 0.85 + ci * 1.35
			var roll := rng.randf()
			var wm: Material
			if roll < 0.12:
				wm = M(Color("#2e2418"), 0.4, 0.0, Color(1.0, 0.62, 0.30), rng.randf_range(0.16, 0.40))
			elif roll < 0.17:
				wm = M(Color("#162026"), 0.4, 0.0, Color(0.45, 0.75, 0.85), 0.28)
			else:
				wm = M(Color("#14181e"), 0.35, 0.3)
			box(b, Vector3(wx, wy, size.z * 0.5 + 0.03), Vector3(0.78, 1.05, 0.06), frame, Vector3.ZERO, false)
			box(b, Vector3(wx, wy, size.z * 0.5 + 0.065), Vector3(0.66, 0.93, 0.03), wm, Vector3.ZERO, false)
			box(b, Vector3(wx, wy, size.z * 0.5 + 0.085), Vector3(0.045, 0.93, 0.02), frame, Vector3.ZERO, false)
			if rng.randf() < 0.4:
				box(b, Vector3(wx + 0.55, wy - 0.72, size.z * 0.5 + 0.22), Vector3(0.62, 0.46, 0.34),
					M(Color("#7c7a72"), 0.7, 0.35))
				box(b, Vector3(wx + 0.55, wy - 0.72, size.z * 0.5 + 0.40), Vector3(0.5, 0.34, 0.02),
					M(Color("#3a3a38"), 0.8), Vector3.ZERO, false)
	# 立面竖管 + 楼层腰线
	tube(b, Vector3(size.x * 0.5 - 0.35, 0, size.z * 0.5 + 0.14),
		Vector3(size.x * 0.5 - 0.35, size.y, size.z * 0.5 + 0.14), 0.055, M(Color("#4e4a44"), 0.6, 0.5))
	for f in range(1, floors + 1):
		box(b, Vector3(0, 1.15 + f * 1.85, size.z * 0.5 + 0.04), Vector3(size.x, 0.09, 0.08),
			M(tint.darkened(0.3), 0.95), Vector3.ZERO, false)
	return b

func build_buildings() -> void:
	# 北侧一排 (画面左上→右上), 立面朝南 (+Z)
	building(Vector3(-7.6, 0, -8.6), Vector3(6.4, 7.6, 3.4), 0.0, Color(0.52, 0.47, 0.42), 3)
	building(Vector3(-1.4, 0, -9.0), Vector3(5.8, 9.2, 3.6), 0.0, Color(0.46, 0.46, 0.50), 4)
	building(Vector3(4.6, 0, -8.8), Vector3(6.0, 8.2, 3.5), 0.0, Color(0.55, 0.48, 0.40), 3)
	building(Vector3(10.2, 0, -8.4), Vector3(5.2, 10.4, 3.4), 0.0, Color(0.42, 0.44, 0.50), 5)
	# 西侧一排, 立面朝东 (+X)
	building(Vector3(-11.2, 0, -2.2), Vector3(6.8, 8.6, 3.4), PI / 2.0, Color(0.50, 0.44, 0.40), 4)
	building(Vector3(-11.4, 0, 3.6), Vector3(5.4, 6.8, 3.4), PI / 2.0, Color(0.45, 0.47, 0.46), 3)
	# 东侧远景高楼剪影 (雾中)
	building(Vector3(15.2, 0, -8.8), Vector3(5.6, 12.0, 3.6), 0.0, Color(0.30, 0.34, 0.42), 5)
	# 涂鸦墙 + 海报 (北侧墙面)
	quad(self, Vector3(-4.6, 1.35, -6.86), Vector2(3.4, 1.7),
		M(Color(0.9, 0.88, 0.84), 0.95, 0.0, Color(0, 0, 0), 0.0, "graffiti.png"))
	for i in range(3):
		quad(self, Vector3(1.8 + i * 0.72, 1.5, -7.16), Vector2(0.62, 0.92),
			M(Color(0.92, 0.9, 0.86), 0.95, 0.0, Color(0, 0, 0), 0.0,
				["poster_a.png", "poster_b.png", "poster_c.png"][i]),
			Vector3(0, 0, rng.randf_range(-0.04, 0.04)))

# ---------- 摊位 / 店面 / 招牌 ----------

## 夜市摊: 柜台+四柱+斜雨棚+灯笼+摆货, 朝向 rot_y (柜台前沿 +Z)
func stall(pos: Vector3, rot_y: float, awn_tex: String, sign_text: String, sign_c: Color, goods_c: Array) -> Node3D:
	var s := Node3D.new()
	s.position = pos
	s.rotation.y = rot_y
	add_child(s)
	var wood := M(Color("#5c4632"), 0.9)
	var wood_d := M(Color("#42301f"), 0.92)
	# 柜台 + 前挡板贴图
	box(s, Vector3(0, 0.52, 0.35), Vector3(2.7, 1.04, 0.95), wood)
	box(s, Vector3(0, 0.55, 0.84), Vector3(2.7, 0.9, 0.04),
		M(Color(0.85, 0.8, 0.74), 0.9, 0.0, Color(0, 0, 0), 0.0, "stall_food.jpg", Vector2(1.6, 1)), Vector3.ZERO, false)
	box(s, Vector3(0, 1.07, 0.35), Vector3(2.85, 0.07, 1.1), wood_d)
	# 后架
	box(s, Vector3(0, 0.75, -0.75), Vector3(2.7, 1.5, 0.4), wood_d)
	box(s, Vector3(0, 1.28, -0.52), Vector3(2.7, 0.05, 0.08), wood, Vector3.ZERO, false)
	# 四柱 + 斜雨棚 (条纹帆布)
	for px in [-1.32, 1.32]:
		for pz in [0.78, -0.85]:
			cyl(s, Vector3(px, 1.35, pz), 0.035, 2.7, M(Color("#3c3a36"), 0.55, 0.6))
	var awn := box(s, Vector3(0, 2.72, 0.02), Vector3(3.15, 0.06, 2.15),
		M(Color(0.95, 0.92, 0.88), 0.92, 0.0, Color(0, 0, 0), 0.0, awn_tex, Vector2(2.2, 1)),
		Vector3(0.30, 0, 0))
	awn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# 雨棚前沿垂边
	box(s, Vector3(0, 2.38, 1.02), Vector3(3.15, 0.34, 0.04),
		M(Color(0.9, 0.87, 0.82), 0.92, 0.0, Color(0, 0, 0), 0.0, awn_tex, Vector2(2.2, 0.35)),
		Vector3(0.10, 0, 0), false)
	# 招牌横幅 + 霓虹字
	box(s, Vector3(0, 2.14, 0.92), Vector3(1.9, 0.42, 0.07), M(Color("#1d1a18"), 0.7), Vector3.ZERO, false)
	label3d(s, sign_text, Vector3(0, 2.14, 0.98), 0.34, sign_c)
	glow_bill(s, Vector3(0, 2.14, 1.05), 1.7, sign_c, 0.16)
	# 灯笼串 (棚前三盏)
	for i in range(3):
		var lx := -1.05 + i * 1.05
		tube(s, Vector3(lx, 2.42, 0.95), Vector3(lx, 2.06, 0.95), 0.008, M(Color("#141210"), 0.9))
		var lc: Color = [Color(1.0, 0.45, 0.22), Color(1.0, 0.62, 0.28), Color(0.95, 0.36, 0.30)][i]
		sph(s, Vector3(lx, 1.90, 0.95), 0.145, M(Color("#33190c"), 0.6, 0.0, lc, 2.6), Vector3(1, 0.82, 1))
		glow_bill(s, Vector3(lx, 1.90, 0.98), 0.85, lc, 0.30)
	# 摆货: 小箱/罐/串签
	for i in range(9):
		var gx := -1.15 + (i % 5) * 0.55 + rng.randf_range(-0.06, 0.06)
		var gz := 0.18 + (i / 5) * 0.42
		var gc: Color = goods_c[i % goods_c.size()]
		if i % 3 == 2:
			cyl(s, Vector3(gx, 1.24, gz), 0.11, 0.26, M(gc, 0.55, 0.35))
		else:
			box(s, Vector3(gx, 1.20, gz), Vector3(0.34, 0.18, 0.3), M(gc, 0.85), Vector3(0, rng.randf_range(-0.2, 0.2), 0), false)
	# 蒸汽 (食物摊氛围, 半透明软球)
	for i in range(3):
		sph(s, Vector3(-0.5 + i * 0.5, 1.62 + i * 0.14, 0.3), 0.30,
			M(Color(0.92, 0.94, 0.96), 1.0, 0.0, Color(0, 0, 0), 0.0, "", Vector2.ONE, 0.10, true),
			Vector3(1.25, 0.75, 1.0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 暖光池 + 点光
	glow_flat(s, Vector3(0, 0.035, 1.15), Vector2(3.6, 2.6), Color(1.0, 0.62, 0.30), 0.30)
	omni(s, Vector3(0, 2.0, 0.75), Color(1.0, 0.66, 0.36), 1.45, 5.6)
	return s

## 竖式霓虹招牌 (参考图左侧竖牌)
func neon_vertical(pos: Vector3, rot_y: float, text: String, c: Color) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = rot_y
	add_child(n)
	var h := 0.62 * text.length() + 0.35
	box(n, Vector3(0, 0, 0), Vector3(0.72, h, 0.12), M(Color("#191512"), 0.7))
	var fm := M(Color("#0c0c0e"), 0.5, 0.0, c, 1.6)
	box(n, Vector3(-0.38, 0, 0.07), Vector3(0.045, h + 0.04, 0.03), fm, Vector3.ZERO, false)
	box(n, Vector3(0.38, 0, 0.07), Vector3(0.045, h + 0.04, 0.03), fm, Vector3.ZERO, false)
	box(n, Vector3(0, h * 0.5 + 0.02, 0.07), Vector3(0.80, 0.045, 0.03), fm, Vector3.ZERO, false)
	box(n, Vector3(0, -h * 0.5 - 0.02, 0.07), Vector3(0.80, 0.045, 0.03), fm, Vector3.ZERO, false)
	var vt := ""
	for i in range(text.length()):
		vt += text[i] + ("\n" if i < text.length() - 1 else "")
	label3d(n, vt, Vector3(0, 0, 0.12), 0.5, c)
	glow_bill(n, Vector3(0, 0, 0.22), h * 0.95, c, 0.15)
	omni(n, Vector3(0, 0, 0.55), c, 0.55, 3.6)

## 夜诊所门面 + 门前路面 (art3: 只做这一角)
## 门面做店面凸窗进深: 半透脏橱窗后隐约货架/诊疗椅/半拉帘/时钟,
## 门凹进门框带半开卷帘; 门前大砖整片换破沥青 (不规则破损边缘) + 窄路沿。
func build_clinic() -> void:
	var c := Node3D.new()
	c.position = Vector3(6.4, 0, -6.9)
	add_child(c)
	# ---- 门前路面: 破沥青整片替换大砖 (底层网格消失, 边缘破损过渡) ----
	var asph := M(Color(1.14, 1.03, 0.86), 0.97, 0.0, Color(0, 0, 0), 0.0,
		"clinic_asphalt.png", Vector2.ONE, 0.99)
	asph.render_priority = -2
	quad(c, Vector3(0.3, 0.02, 1.85), Vector2(5.9, 3.35), asph, Vector3(-PI / 2.0, 0, 0.028))
	# 交界破损: 半埋的碎石板边 + 漫过界的沥青碎块 (平贴, 不撒碎片)
	var slab_m := M(Color(0.80, 0.74, 0.64), 0.95, 0.0, Color(0, 0, 0), 0.0, "slabs.png", Vector2(0.6, 0.6))
	for spec in [[-2.45, 3.38, 0.5], [0.62, 3.44, 0.9], [2.85, 2.35, 1.2]]:
		box(c, Vector3(spec[0], 0.014, spec[1]), Vector3(0.58, 0.024, 0.40), slab_m,
			Vector3(0.01, spec[2], -0.008), false)
	# 窄路沿 (0.16 宽, 分段带缝/破损高低, 门口留坡道口) + 东侧回边
	var curb_m := M(Color("#5a554d"), 0.95, 0.0, Color(0, 0, 0), 0.0, "embers_concrete.jpg", Vector2(1.2, 0.3))
	for spec in [[-2.05, 0.82, 0.09, 0.0], [-1.18, 0.86, 0.085, 0.01], [-0.30, 0.84, 0.09, -0.008],
			[0.42, 0.55, 0.07, 0.03], [2.02, 0.62, 0.085, -0.01], [2.68, 0.66, 0.09, 0.0]]:
		box(c, Vector3(spec[0], spec[2] * 0.5, 3.18), Vector3(spec[1], spec[2], 0.16), curb_m,
			Vector3(0, spec[3], 0), false)
	box(c, Vector3(1.25, 0.035, 3.22), Vector3(0.95, 0.05, 0.36), curb_m, Vector3(0.16, 0, 0), false) # 门口坡道
	for spec in [[2.55, 0.09], [1.85, 0.08]]:
		box(c, Vector3(2.98, spec[1] * 0.5, spec[0]), Vector3(0.16, spec[1], 0.68), curb_m, Vector3.ZERO, false)
	# ---- 门面主体: 墙体压暗, 店面凸窗框出进深 ----
	box(c, Vector3(0, 1.55, 0), Vector3(4.4, 3.1, 0.5), M(Color(0.36, 0.40, 0.42), 0.92, 0.0,
		Color(0, 0, 0), 0.0, "embers_concrete.jpg", Vector2(1.6, 1.1)))
	var frame_m := M(Color("#2b2f31"), 0.62, 0.45)
	var pil_m := M(Color(0.30, 0.34, 0.35), 0.9, 0.0, Color(0, 0, 0), 0.0, "embers_concrete.jpg", Vector2(0.4, 1.2))
	for px in [-2.04, 2.04]:
		box(c, Vector3(px, 1.55, 0.42), Vector3(0.34, 3.1, 0.66), pil_m)
		box(c, Vector3(px, 2.92, 0.46), Vector3(0.44, 0.16, 0.74), frame_m, Vector3.ZERO, false)
	box(c, Vector3(0, 2.80, 0.42), Vector3(4.4, 0.30, 0.66), pil_m) # 横梁
	box(c, Vector3(0, 0.15, 0.42), Vector3(4.4, 0.30, 0.66), M(Color("#33302c"), 0.95)) # 勒脚
	box(c, Vector3(0.30, 1.55, 0.42), Vector3(0.30, 3.1, 0.66), pil_m) # 窗门之间中柱
	# ---- 橱窗室内 (弱暖光, 剪影可辨不抢眼) ----
	var back_m := M(Color("#57493a"), 0.95, 0.0, Color(1.0, 0.76, 0.50), 0.26,
		"embers_concrete.jpg", Vector2(1.0, 1.0))
	box(c, Vector3(-0.95, 1.48, 0.30), Vector3(1.98, 2.30, 0.06), back_m, Vector3.ZERO, false)
	box(c, Vector3(-0.95, 0.345, 0.50), Vector3(1.98, 0.05, 0.46), M(Color("#3c3833"), 0.9), Vector3.ZERO, false) # 室内地台
	box(c, Vector3(-0.95, 0.68, 0.335), Vector3(1.98, 0.62, 0.02), M(Color("#3e5a56"), 0.45), Vector3.ZERO, false) # 墙裙瓷砖
	box(c, Vector3(-0.95, 1.005, 0.34), Vector3(1.98, 0.035, 0.025), M(Color("#2c423e"), 0.6), Vector3.ZERO, false)
	# 货架: 三层 + 瓶罐 (有空缺, 一瓶倒放 = 有人用过)
	var shelf_m := M(Color("#4c4238"), 0.85)
	for sx in [-1.78, -0.62]:
		box(c, Vector3(sx, 1.42, 0.42), Vector3(0.05, 1.85, 0.20), shelf_m, Vector3.ZERO, false)
	var bottle_c := [Color("#5f7268"), Color("#8a6f4a"), Color("#a89f8c"), Color("#4a6264"), Color("#7c4f3e")]
	for lvl in range(3):
		var sy := 0.82 + lvl * 0.52
		box(c, Vector3(-1.20, sy, 0.42), Vector3(1.22, 0.045, 0.22), shelf_m, Vector3.ZERO, false)
		for i in range(7):
			if (lvl * 7 + i) % 5 == 3:
				continue # 空缺
			var bx := -1.72 + i * 0.175
			var bh := 0.20 + ((lvl + i) % 3) * 0.055
			if lvl == 1 and i == 5:
				cyl(c, Vector3(bx, sy + 0.07, 0.44), 0.045, 0.24, M(bottle_c[i % 5], 0.4),
					Vector3(0, 0, PI / 2.0)) # 倒放的瓶
			else:
				cyl(c, Vector3(bx, sy + 0.025 + bh * 0.5, 0.42), 0.042, bh, M(bottle_c[(lvl + i) % 5], 0.4))
				box(c, Vector3(bx, sy + 0.09, 0.462), Vector3(0.045, 0.07, 0.012),
					M(Color("#8f8878"), 0.9), Vector3.ZERO, false) # 瓶贴
	# 诊疗椅: 侧面轮廓 (靠背/座面/腿托/头枕/底座), 座面铺一次性纸
	var chair_m := M(Color("#4d7a70"), 0.55)
	var chair_d := M(Color("#2e4a46"), 0.6)
	box(c, Vector3(-0.34, 0.86, 0.50), Vector3(0.60, 0.13, 0.36), chair_m, Vector3(0, 0, -0.06), false)
	box(c, Vector3(-0.08, 1.26, 0.50), Vector3(0.17, 0.84, 0.36), chair_m, Vector3(0, 0, -0.42), false) # 靠背
	box(c, Vector3(0.09, 1.66, 0.50), Vector3(0.20, 0.16, 0.24), chair_d, Vector3(0, 0, -0.42), false) # 头枕
	box(c, Vector3(-0.70, 0.68, 0.50), Vector3(0.34, 0.10, 0.32), chair_m, Vector3(0, 0, 0.38), false) # 腿托
	box(c, Vector3(-0.34, 0.945, 0.50), Vector3(0.52, 0.018, 0.30), M(Color("#8f8a76"), 0.95),
		Vector3(0, 0.06, -0.06), false) # 一次性垫纸
	box(c, Vector3(-0.23, 1.02, 0.70), Vector3(0.44, 0.06, 0.08), chair_d, Vector3.ZERO, false) # 扶手
	cyl(c, Vector3(-0.32, 0.55, 0.50), 0.07, 0.55, M(Color("#3a3e42"), 0.45, 0.7))
	cyl(c, Vector3(-0.32, 0.39, 0.50), 0.24, 0.06, M(Color("#2c2f33"), 0.5, 0.6))
	# 输液架 + 半拉帘 + 时钟 + 小海报 + 吊灯
	tube(c, Vector3(-0.52, 0.37, 0.58), Vector3(-0.52, 1.98, 0.58), 0.016, M(Color("#565c60"), 0.4, 0.8))
	tube(c, Vector3(-0.66, 1.98, 0.58), Vector3(-0.38, 1.98, 0.58), 0.012, M(Color("#565c60"), 0.4, 0.8))
	box(c, Vector3(-0.42, 1.78, 0.58), Vector3(0.11, 0.26, 0.045),
		M(Color(0.82, 0.88, 0.84), 0.35, 0.0, Color(0, 0, 0), 0.0, "", Vector2.ONE, 0.55), Vector3.ZERO, false)
	var curtain_m := M(Color(0.40, 0.47, 0.43), 0.95, 0.0, Color(0, 0, 0), 0.0, "", Vector2.ONE, 0.92)
	for i in range(5):
		box(c, Vector3(-1.88 + i * 0.085, 1.52, 0.60 + (i % 2) * 0.045),
			Vector3(0.075, 2.02 - (i % 3) * 0.07, 0.03), curtain_m, Vector3(0, 0, 0.015 * i), false)
	cyl(c, Vector3(-0.58, 2.18, 0.35), 0.155, 0.035, M(Color("#c9c2ae"), 0.7, 0.0, Color(0.9, 0.85, 0.7), 0.18), Vector3(PI / 2.0, 0, 0))
	cyl(c, Vector3(-0.58, 2.18, 0.345), 0.17, 0.025, M(Color("#2c2c2e"), 0.6), Vector3(PI / 2.0, 0, 0))
	box(c, Vector3(-0.58, 2.23, 0.375), Vector3(0.018, 0.10, 0.012), M(Color("#222222"), 0.8), Vector3(0, 0, -0.7), false)
	box(c, Vector3(-0.545, 2.195, 0.375), Vector3(0.085, 0.016, 0.012), M(Color("#222222"), 0.8), Vector3(0, 0, 0.25), false)
	quad(c, Vector3(-1.02, 2.24, 0.345), Vector2(0.32, 0.44),
		M(Color(0.72, 0.70, 0.66), 0.95, 0.0, Color(0, 0, 0), 0.0, "poster_b.png"), Vector3(0, 0, 0.03))
	tube(c, Vector3(-1.05, 2.62, 0.52), Vector3(-1.05, 2.34, 0.52), 0.01, M(Color("#1c1c1e"), 0.8))
	cyl(c, Vector3(-1.05, 2.28, 0.52), 0.16, 0.13, M(Color("#3f4a48"), 0.5, 0.5), Vector3.ZERO, 0.055)
	sph(c, Vector3(-1.05, 2.20, 0.52), 0.045, M(Color("#3a2a14"), 0.4, 0.0, Color(1.0, 0.78, 0.48), 2.2))
	omni(c, Vector3(-0.95, 1.85, 0.85), Color(1.0, 0.76, 0.50), 0.45, 2.6) # 室内弱暖光
	# 橱窗框 + 半透脏玻璃 + 贴在玻璃内侧的告示
	for fx in [-1.93, -0.95, 0.03]:
		box(c, Vector3(fx, 1.48, 0.70), Vector3(0.07, 2.32, 0.07), frame_m, Vector3.ZERO, false)
	box(c, Vector3(-0.95, 2.62, 0.70), Vector3(2.03, 0.07, 0.07), frame_m, Vector3.ZERO, false)
	box(c, Vector3(-0.95, 1.72, 0.70), Vector3(2.03, 0.055, 0.06), frame_m, Vector3.ZERO, false)
	box(c, Vector3(-0.95, 0.34, 0.72), Vector3(2.10, 0.09, 0.16), frame_m, Vector3.ZERO, false) # 窗台
	var glass_m := M(Color(0.78, 0.90, 0.88), 0.22, 0.1, Color(0.35, 0.75, 0.72), 0.10,
		"clinic_glass_dirt.png", Vector2.ONE, 0.95)
	glass_m.render_priority = 3
	quad(c, Vector3(-0.95, 1.48, 0.695), Vector2(1.96, 2.28), glass_m)
	var refl := M(Color(0.65, 0.90, 0.88), 1.0, 0.0, Color(0, 0, 0), 0.0, "glow.png", Vector2.ONE, 0.10, true, true)
	refl.render_priority = 4
	quad(c, Vector3(-1.25, 1.85, 0.705), Vector2(0.55, 1.9), refl, Vector3(0, 0, 0.5))
	quad(c, Vector3(-1.62, 0.78, 0.685), Vector2(0.36, 0.48),
		M(Color(0.80, 0.78, 0.72), 0.95, 0.0, Color(0, 0, 0), 0.0, "menu.png"), Vector3(0, 0, -0.05))
	# 窗台下水渍
	quad(c, Vector3(-0.95, 0.16, 0.76), Vector2(1.9, 0.26),
		M(Color(0.10, 0.11, 0.10), 1.0, 0.0, Color(0, 0, 0), 0.0, "graffiti.png", Vector2(1, 0.4), 0.35))
	# ---- 门: 凹进门框, 门扇带磨砂小窗/推杆/踢脚板, 上方半开卷帘 ----
	box(c, Vector3(0.52, 1.48, 0.50), Vector3(0.14, 2.32, 0.52), pil_m, Vector3.ZERO, false) # 门洞侧壁
	box(c, Vector3(1.98, 1.48, 0.50), Vector3(0.14, 2.32, 0.52), pil_m, Vector3.ZERO, false)
	box(c, Vector3(1.25, 1.32, 0.30), Vector3(1.32, 2.36, 0.06), M(Color("#1a2226"), 0.7), Vector3.ZERO, false) # 门洞背
	var door_m := M(Color("#27444a"), 0.55, 0.35)
	box(c, Vector3(1.25, 1.30, 0.36), Vector3(1.08, 2.28, 0.07), door_m, Vector3.ZERO, false)
	box(c, Vector3(1.25, 1.86, 0.405), Vector3(0.64, 0.82, 0.03),
		M(Color("#4c4a3e"), 0.35, 0.0, Color(0.85, 0.82, 0.62), 0.42), Vector3.ZERO, false) # 磨砂门窗透光
	var dglass := M(Color(0.80, 0.90, 0.88), 0.25, 0.1, Color(0, 0, 0), 0.0,
		"clinic_glass_dirt.png", Vector2.ONE, 0.5)
	dglass.render_priority = 3
	quad(c, Vector3(1.25, 1.86, 0.425), Vector2(0.64, 0.82), dglass)
	label3d(c, "24H", Vector3(1.25, 1.86, 0.46), 0.26, Color(0.50, 0.95, 0.90))
	tube(c, Vector3(0.82, 1.08, 0.46), Vector3(1.68, 1.08, 0.46), 0.026, M(Color("#8a8f92"), 0.35, 0.85)) # 推杆
	box(c, Vector3(1.25, 0.34, 0.405), Vector3(1.02, 0.34, 0.025), M(Color("#5c6063"), 0.45, 0.7), Vector3.ZERO, false) # 踢脚板
	for hy in [0.62, 1.30, 1.98]:
		box(c, Vector3(0.735, hy, 0.40), Vector3(0.06, 0.16, 0.05), frame_m, Vector3.ZERO, false) # 合页
	box(c, Vector3(1.25, 2.50, 0.60), Vector3(1.34, 0.42, 0.06),
		M(Color(0.72, 0.72, 0.70), 0.6, 0.5, Color(0, 0, 0), 0.0, "shutter.png", Vector2(1, 0.5)), Vector3.ZERO, false)
	box(c, Vector3(1.25, 2.27, 0.62), Vector3(1.38, 0.07, 0.08), frame_m, Vector3.ZERO, false) # 卷帘底杆
	# 门口两级台阶 (磨损混凝土) + 门侧对讲/线管
	box(c, Vector3(1.25, 0.11, 0.86), Vector3(1.55, 0.22, 0.62), curb_m)
	box(c, Vector3(1.25, 0.045, 1.28), Vector3(1.70, 0.09, 0.42), curb_m)
	box(c, Vector3(2.04, 1.42, 0.78), Vector3(0.16, 0.30, 0.06), frame_m, Vector3.ZERO, false)
	sph(c, Vector3(2.04, 1.50, 0.82), 0.022, M(Color("#330d0a"), 0.4, 0.0, Color(1.0, 0.25, 0.18), 1.8))
	tube(c, Vector3(2.18, 0.3, 0.62), Vector3(2.18, 2.9, 0.62), 0.035, M(Color("#43484a"), 0.6, 0.5))
	box(c, Vector3(2.35, 0.3, 0.55), Vector3(0.55, 0.6, 0.45),
		M(Color(0.9, 0.86, 0.8), 0.85, 0.0, Color(0, 0, 0), 0.0, "crate_wood.png"))
	# ---- 招牌 (保留青十字+字, 光收一点, 不再整面发光) ----
	box(c, Vector3(0, 3.42, 0.18), Vector3(3.5, 0.62, 0.14), M(Color("#12181c"), 0.65))
	var cyan := Color(0.35, 0.95, 0.90)
	box(c, Vector3(-1.35, 3.42, 0.28), Vector3(0.13, 0.42, 0.04),
		M(Color("#062a28"), 0.4, 0.0, cyan, 2.4), Vector3.ZERO, false)
	box(c, Vector3(-1.35, 3.42, 0.28), Vector3(0.42, 0.13, 0.04),
		M(Color("#062a28"), 0.4, 0.0, cyan, 2.4), Vector3.ZERO, false)
	label3d(c, "夜诊所", Vector3(0.35, 3.42, 0.30), 0.46, Color(0.75, 1.0, 0.97))
	glow_bill(c, Vector3(-0.4, 3.42, 0.45), 2.6, cyan, 0.15)
	omni(c, Vector3(0, 2.4, 1.5), Color(0.45, 0.95, 0.88), 0.88, 5.6)
	box(c, Vector3(0, 3.02, 0.62), Vector3(3.5, 0.055, 0.04), M(Color("#062a28"), 0.4, 0.0, cyan, 2.0), Vector3.ZERO, false)
	glow_flat(c, Vector3(0.4, 0.045, 1.55), Vector2(4.4, 2.9), Color(0.35, 0.92, 0.86), 0.13)

func build_stalls_and_signs() -> void:
	# 北侧三家摊 (左侧): 高低/进深/前后错位 + 不同高台座, 不一字同高
	var plinth := M(Color("#4c463f"), 0.95, 0.0, Color(0, 0, 0), 0.0, "embers_concrete.jpg", Vector2(2, 0.5))
	box(self, Vector3(-6.3, 0.09, -5.0), Vector3(3.7, 0.18, 2.9), plinth, Vector3(0, 0.10, 0), false)
	box(self, Vector3(-2.3, 0.035, -5.95), Vector3(3.2, 0.07, 2.3), plinth, Vector3(0, -0.07, 0), false)
	box(self, Vector3(1.45, 0.06, -5.45), Vector3(3.5, 0.12, 3.3), plinth, Vector3(0, 0.04, 0), false)
	var st1 := stall(Vector3(-6.3, 0.18, -5.0), 0.14, "awn_red.png", "串 烧", Color(1.0, 0.55, 0.35),
		[Color("#a85a3c"), Color("#c8a24a"), Color("#7a8a4e"), Color("#b8b0a0")])
	st1.scale = Vector3(1.10, 1.20, 1.18) # 最高最靠前
	var st2 := stall(Vector3(-2.3, 0.07, -5.95), -0.10, "awn_teal.png", "修 理", Color(0.45, 0.95, 0.88),
		[Color("#5c6a72"), Color("#8a7a52"), Color("#4e5e66"), Color("#9aa0a4")])
	st2.scale = Vector3(0.90, 0.86, 0.88) # 最矮最靠后
	var st3 := stall(Vector3(1.45, 0.12, -5.45), 0.05, "awn_mustard.png", "面 馆", Color(1.0, 0.78, 0.42),
		[Color("#d8cbb2"), Color("#a84e38"), Color("#7a8a4e"), Color("#c8a24a")])
	st3.scale = Vector3(1.02, 1.04, 1.30) # 进深最大
	# 三摊侧挂小灯/招牌高度错开, 强化层次
	for spec in [[Vector3(-4.55, 2.95, -4.35), Color(1.0, 0.5, 0.3)], [Vector3(-0.75, 2.15, -5.15), Color(0.5, 0.9, 0.85)], [Vector3(3.15, 2.6, -4.55), Color(1.0, 0.75, 0.4)]]:
		tube(self, spec[0] + Vector3(0, 0.55, 0), spec[0], 0.01, M(Color("#141210"), 0.9))
		sph(self, spec[0] + Vector3(0, -0.12, 0), 0.16, M(Color("#33190c"), 0.6, 0.0, spec[1], 2.6), Vector3(1, 0.85, 1))
		glow_bill(self, spec[0] + Vector3(0, -0.12, 0.05), 0.95, spec[1], 0.28)
	# 西侧摊列 (面朝东)
	stall(Vector3(-8.9, 0, -0.6), PI / 2.0 + 0.05, "awn_blue.png", "当 铺", Color(0.95, 0.45, 0.55),
		[Color("#8a6a4a"), Color("#5e6a72"), Color("#a88a52"), Color("#6e5648")])
	stall(Vector3(-8.7, 0, 3.4), PI / 2.0 - 0.06, "awn_red.png", "酒 水", Color(1.0, 0.62, 0.35),
		[Color("#4e6a52"), Color("#8a4a3a"), Color("#c8b490"), Color("#5c6a7a")])
	build_clinic()
	# 竖霓虹牌: 左侧粉红 / 右侧青 (克制, 各一处)
	neon_vertical(Vector3(-9.6, 3.1, 1.2), PI / 2.0, "夜市", Color(1.0, 0.38, 0.52))
	neon_vertical(Vector3(9.9, 3.4, -5.6), -0.5, "义体", Color(0.35, 0.9, 0.95))
	neon_vertical(Vector3(-4.4, 3.0, -6.7), 0.0, "旅馆", Color(1.0, 0.55, 0.30))
	# 巷口: 北侧两楼之间暗巷 + 巷内一点冷光
	box(self, Vector3(-4.55, 1.6, -7.4), Vector3(1.5, 3.2, 2.6), M(Color("#0d0f13"), 1.0), Vector3.ZERO, false)
	glow_bill(self, Vector3(-4.55, 2.3, -6.3), 1.1, Color(0.4, 0.7, 0.95), 0.20)
	omni(self, Vector3(-4.55, 2.2, -6.2), Color(0.45, 0.7, 0.95), 0.5, 3.2)
	label3d(self, "后巷 →", Vector3(-4.55, 2.95, -6.05), 0.26, Color(0.75, 0.82, 0.9))

## 电线: 楼间垂线 + 串灯
func wire(a: Vector3, b: Vector3, sag: float, bulbs: bool) -> void:
	var prev := a
	var steps := 14
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var p := a.lerp(b, t)
		p.y -= sin(t * PI) * sag
		tube(self, prev, p, 0.014, M(Color("#101114"), 0.9))
		if bulbs and i % 2 == 0 and i < steps:
			var lc: Color = [Color(1.0, 0.6, 0.3), Color(1.0, 0.45, 0.35), Color(0.5, 0.9, 0.85)][i % 3]
			sph(self, p + Vector3(0, -0.09, 0), 0.05, M(Color("#2a1a0e"), 0.6, 0.0, lc, 2.2))
			glow_bill(self, p + Vector3(0, -0.09, 0), 0.42, lc, 0.26)
		prev = p

func build_wires() -> void:
	wire(Vector3(-8.5, 5.6, -6.8), Vector3(-1.0, 6.2, -7.2), 0.7, true)
	wire(Vector3(-1.0, 6.2, -7.2), Vector3(6.2, 5.4, -6.9), 0.8, true)
	wire(Vector3(-9.4, 5.2, -3.0), Vector3(-6.5, 5.8, -6.6), 0.6, true)
	wire(Vector3(6.2, 5.4, -6.9), Vector3(11.5, 6.4, -4.5), 0.7, false)
	wire(Vector3(-9.6, 6.0, 2.5), Vector3(-9.4, 5.2, -3.0), 0.5, true)
	wire(Vector3(-3.0, 7.4, -7.4), Vector3(3.5, 8.0, -7.6), 0.9, false)
	wire(Vector3(-8.8, 4.4, 4.6), Vector3(-5.5, 4.9, -5.2), 1.1, false)

# ---------- 道具 / 前景框景 ----------

func crate_stack(pos: Vector3, rot_y: float, n: int) -> void:
	var s := Node3D.new()
	s.position = pos
	s.rotation.y = rot_y
	add_child(s)
	var cm := M(Color(0.88, 0.84, 0.78), 0.9, 0.0, Color(0, 0, 0), 0.0, "crate_wood.png")
	for i in range(n):
		var lvl := i / 2
		box(s, Vector3((i % 2) * 0.72 - 0.36 + rng.randf_range(-0.04, 0.04), 0.31 + lvl * 0.62,
			rng.randf_range(-0.05, 0.05)), Vector3(0.68, 0.6, 0.68), cm,
			Vector3(0, rng.randf_range(-0.14, 0.14), 0))

func barrel(pos: Vector3, c: Color) -> void:
	cyl(self, pos + Vector3(0, 0.45, 0), 0.31, 0.9,
		M(c, 0.55, 0.55, Color(0, 0, 0), 0.0, "barrels.webp", Vector2(1.4, 1)))
	cyl(self, pos + Vector3(0, 0.92, 0), 0.30, 0.045, M(Color("#3a3a3c"), 0.5, 0.6))

func build_props() -> void:
	crate_stack(Vector3(-4.9, 0, -3.6), 0.3, 5)
	crate_stack(Vector3(4.3, 0, -4.2), -0.2, 4)
	crate_stack(Vector3(-7.6, 0, 1.9), 0.9, 3)
	crate_stack(Vector3(8.6, 0, -3.4), 0.15, 5)
	barrel(Vector3(-3.7, 0, -4.3), Color(0.55, 0.62, 0.66))
	barrel(Vector3(-3.05, 0, -4.55), Color(0.66, 0.5, 0.42))
	barrel(Vector3(8.0, 0, -2.2), Color(0.5, 0.58, 0.52))
	barrel(Vector3(-8.1, 0, -2.9), Color(0.6, 0.55, 0.48))
	# 中央偏左条纹伞 + 小桌凳 (参考图中心伞)
	var um := Node3D.new()
	um.position = Vector3(-3.9, 0, 1.15)
	add_child(um)
	tube(um, Vector3(0, 0, 0), Vector3(0.06, 2.25, 0), 0.028, M(Color("#3c3833"), 0.6, 0.5))
	var cone := cyl(um, Vector3(0.07, 2.32, 0), 1.28, 0.42,
		M(Color(0.92, 0.88, 0.82), 0.9, 0.0, Color(0, 0, 0), 0.0, "awn_red.png", Vector2(6, 1)),
		Vector3(0.05, 0, 0.03), 0.06)
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	cyl(um, Vector3(0, 0.72, 0), 0.52, 0.06, M(Color("#6a5138"), 0.85))
	cyl(um, Vector3(0, 0.36, 0), 0.05, 0.72, M(Color("#3c3833"), 0.6, 0.5))
	for a in [0.4, 2.4, 4.4]:
		cyl(um, Vector3(sin(a) * 0.85, 0.24, cos(a) * 0.85), 0.19, 0.48, M(Color("#7a5c3e"), 0.9))
	sph(um, Vector3(0.15, 0.86, 0.1), 0.09, M(Color("#c8b490"), 0.7))
	glow_flat(um, Vector3(0, 0.03, 0), Vector2(2.6, 2.6), Color(1.0, 0.66, 0.36), 0.16)
	# 倒地木箱/碎摊 (战斗痕迹, 参考图左下)
	box(self, Vector3(-5.4, 0.24, 3.1), Vector3(0.9, 0.48, 0.7),
		M(Color(0.85, 0.8, 0.72), 0.9, 0.0, Color(0, 0, 0), 0.0, "crate_wood.png"), Vector3(0.2, 0.7, 0.12))
	box(self, Vector3(-4.5, 0.1, 3.7), Vector3(1.3, 0.08, 0.5), M(Color("#5c4632"), 0.92), Vector3(0.06, -0.4, 0.1))
	# 垃圾袋 + 废轮胎
	for p in [Vector3(7.4, 0, -4.6), Vector3(-8.3, 0, 5.2), Vector3(2.9, 0, -4.5)]:
		sph(self, p + Vector3(0, 0.3, 0), 0.42, M(Color("#1e2126"), 0.55), Vector3(1, 0.78, 1))
		sph(self, p + Vector3(0.45, 0.24, 0.25), 0.33, M(Color("#262a30"), 0.55), Vector3(1, 0.8, 1))
	var tire := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.22
	tm.outer_radius = 0.38
	tm.material = M(Color("#17181a"), 0.9)
	tire.mesh = tm
	tire.position = Vector3(5.9, 0.4, -4.7)
	tire.rotation = Vector3(0.2, 0.5, 0)
	add_child(tire)
	# 电动车剪影 (右中)
	var sc := Node3D.new()
	sc.position = Vector3(7.9, 0, 0.6)
	sc.rotation.y = -0.85
	add_child(sc)
	box(sc, Vector3(0, 0.55, 0), Vector3(0.34, 0.5, 1.25), M(Color("#7a5250"), 0.45, 0.4), Vector3(0.08, 0, 0))
	box(sc, Vector3(0, 0.92, -0.28), Vector3(0.4, 0.14, 0.72), M(Color("#22201e"), 0.8))
	tube(sc, Vector3(0, 0.75, 0.55), Vector3(0, 1.12, 0.42), 0.03, M(Color("#33363c"), 0.5, 0.6))
	tube(sc, Vector3(-0.3, 1.14, 0.42), Vector3(0.3, 1.14, 0.42), 0.022, M(Color("#33363c"), 0.5, 0.6))
	for wz in [0.62, -0.62]:
		var w := cyl(sc, Vector3(0, 0.3, wz), 0.3, 0.11, M(Color("#141518"), 0.9), Vector3(0, 0, PI / 2.0))
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	sph(sc, Vector3(0, 0.98, 0.58), 0.075, M(Color("#33270f"), 0.4, 0.0, Color(1.0, 0.8, 0.45), 1.6))
	# 菜单牌 / 路牌
	var mb := Node3D.new()
	mb.position = Vector3(3.1, 0, -3.5)
	mb.rotation.y = 0.5
	add_child(mb)
	box(mb, Vector3(0, 0.55, 0), Vector3(0.72, 1.1, 0.05),
		M(Color(0.52, 0.5, 0.48), 0.9, 0.0, Color(0, 0, 0), 0.0, "menu.png"), Vector3(-0.12, 0, 0))
	# 前景框景: 右下摊棚顶剪影 (参考图右下) + 左下货堆暗部
	var fg := Node3D.new()
	fg.position = Vector3(11.9, 0, 2.7)
	fg.rotation.y = 0.5
	add_child(fg)
	box(fg, Vector3(0, 2.15, 0), Vector3(4.6, 0.14, 3.4),
		M(Color(0.42, 0.34, 0.30), 0.95, 0.0, Color(0, 0, 0), 0.0, "awn_mustard.png", Vector2(3, 2)),
		Vector3(0.24, 0, 0.05))
	for px in [-2.0, 2.0]:
		cyl(fg, Vector3(px, 1.0, 1.2), 0.05, 2.1, M(Color("#2c2622"), 0.9))
	box(fg, Vector3(-0.8, 0.65, 0.4), Vector3(2.6, 1.3, 1.1), M(Color("#33291f"), 0.95))
	for i in range(3):
		sph(fg, Vector3(-1.5 + i * 1.1, 1.72, 1.45), 0.16,
			M(Color("#33190c"), 0.6, 0.0, Color(1.0, 0.55, 0.26), 2.4), Vector3(1, 0.82, 1))
		glow_bill(fg, Vector3(-1.5 + i * 1.1, 1.72, 1.5), 0.95, Color(1.0, 0.58, 0.28), 0.30)
	omni(fg, Vector3(0, 1.6, 1.2), Color(1.0, 0.62, 0.34), 0.9, 4.5)
	crate_stack(Vector3(-5.6, 0, 7.6), 0.7, 6)
	barrel(Vector3(-4.2, 0, 6.9), Color(0.45, 0.5, 0.55))
	# 左前景小霓虹牌杆
	tube(self, Vector3(-8.1, 0, 4.3), Vector3(-8.1, 3.4, 4.3), 0.045, M(Color("#26282c"), 0.6, 0.5))
	neon_vertical(Vector3(-8.1, 2.55, 4.3), 0.78, "面", Color(0.45, 0.95, 0.8))

# ---------- 人物站位与姿态 ----------

func stand_pose() -> Dictionary:
	return {
		"hips": Vector3(0, 0.96, 0), "torso": Vector3(0, 1.14, 0.01), "head": Vector3(0, 1.62, 0.02),
		"sh_r": Vector3(0.235, 1.48, 0), "el_r": Vector3(0.30, 1.16, 0.03), "wr_r": Vector3(0.28, 0.88, 0.08),
		"sh_l": Vector3(-0.235, 1.48, 0), "el_l": Vector3(-0.30, 1.16, 0.03), "wr_l": Vector3(-0.28, 0.88, 0.08),
		"hip_r": Vector3(0.11, 0.94, 0), "knee_r": Vector3(0.13, 0.50, 0.02), "ank_r": Vector3(0.15, 0.09, 0.02),
		"hip_l": Vector3(-0.11, 0.94, 0), "knee_l": Vector3(-0.13, 0.50, 0.02), "ank_l": Vector3(-0.15, 0.09, -0.02),
	}

func build_actors() -> void:
	# 主角 YH: 单人居中偏下, 太刀双手戒备 (身体记得招式, 架势先到位)
	var hero_pose := {
		"hips": Vector3(0, 0.88, 0), "torso": Vector3(0, 1.05, 0.03), "head": Vector3(0, 1.52, 0.07),
		"torso_rot": Vector3(0.14, -0.38, 0.05), "head_rot": Vector3(0.04, 0.32, 0),
		"sh_r": Vector3(0.24, 1.42, 0.0), "el_r": Vector3(0.44, 1.22, 0.18), "wr_r": Vector3(0.22, 1.24, 0.44),
		"sh_l": Vector3(-0.24, 1.42, 0.03), "el_l": Vector3(-0.38, 1.18, 0.16), "wr_l": Vector3(0.30, 1.13, 0.34),
		"hip_r": Vector3(0.11, 0.86, -0.02), "knee_r": Vector3(0.23, 0.47, -0.17), "ank_r": Vector3(0.31, 0.09, -0.44),
		"hip_l": Vector3(-0.11, 0.86, 0.03), "knee_l": Vector3(-0.17, 0.50, 0.27), "ank_l": Vector3(-0.16, 0.09, 0.40),
		"foot_rot_r": Vector3(0, 0.55, 0), "foot_rot_l": Vector3(0, -0.12, 0),
		"grip": Vector3(0.22, 1.24, 0.44), "blade_dir": Vector3(-0.52, 0.58, 0.60),
	}
	var hero_pos := Vector3(0.6, 0, 2.05)
	var hero := make_actor(hero_pos, -2.28, {
		"armor": Color("#4e6872"), "edge": Color("#93a5a6"), "cloth": Color("#31383e"),
		"dark": Color("#191b1e"), "accent": Color("#59e6dc"), "bulk": 1.02,
		"crest": "hood", "pauldron": 0.13, "pouch": true,
	}, hero_pose, "katana")
	# 腰间刀鞘
	tube(hero, Vector3(-0.16, 0.97, 0.10), Vector3(-0.52, 0.80, -0.34), 0.034, M(Color("#1f1c1a"), 0.7))
	tube(hero, Vector3(-0.52, 0.80, -0.34), Vector3(-0.58, 0.77, -0.41), 0.037, M(Color("#6a5636"), 0.5, 0.6))
	# 青色选中光圈 + 地面光晕
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.52
	tm.outer_radius = 0.60
	tm.rings = 40
	tm.material = M(Color("#0b2e2c"), 0.4, 0.0, Color(0.30, 0.95, 0.90), 2.6)
	ring.mesh = tm
	ring.position = hero_pos + Vector3(0, 0.035, 0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	glow_flat(self, hero_pos + Vector3(0, 0.03, 0), Vector2(1.9, 1.9), Color(0.3, 0.9, 0.88), 0.30)
	label3d(self, "YH", hero_pos + Vector3(-0.28, 2.14, 0), 0.26, Color(0.72, 0.98, 0.95), 0, true, 8)
	omni(self, hero_pos + Vector3(0.6, 1.7, 0.9), Color(0.75, 0.85, 0.9), 0.45, 3.4)

	# 混混 A: 钢管高举, 体型壮
	var pa := stand_pose()
	pa.merge({
		"hips": Vector3(0, 0.92, 0), "torso": Vector3(0, 1.10, 0.04), "head": Vector3(0, 1.58, 0.08),
		"torso_rot": Vector3(0.16, 0.30, -0.06), "head_rot": Vector3(0.05, -0.25, 0),
		"sh_r": Vector3(0.27, 1.46, 0), "el_r": Vector3(0.48, 1.72, -0.10), "wr_r": Vector3(0.34, 2.02, -0.22),
		"sh_l": Vector3(-0.27, 1.46, 0.02), "el_l": Vector3(-0.44, 1.18, 0.16), "wr_l": Vector3(-0.30, 0.98, 0.34),
		"hip_r": Vector3(0.13, 0.90, -0.02), "knee_r": Vector3(0.26, 0.48, -0.20), "ank_r": Vector3(0.34, 0.09, -0.46),
		"hip_l": Vector3(-0.13, 0.90, 0.02), "knee_l": Vector3(-0.20, 0.50, 0.24), "ank_l": Vector3(-0.22, 0.09, 0.38),
		"grip": Vector3(0.34, 2.02, -0.22), "blade_dir": Vector3(0.22, 0.82, -0.45),
	}, true)
	make_actor(Vector3(-1.95, 0, -0.55), 0.86, {
		"armor": Color("#7d4a38"), "edge": Color("#8a6a52"), "cloth": Color("#33291f"),
		"dark": Color("#201a16"), "accent": Color("#c8543c"), "bulk": 1.28,
		"crest": "cap", "pauldron": 0.17, "pouch": true,
	}, pa, "pipe")
	# 混混 B: 匕首低位绕侧, 精瘦
	var pb := stand_pose()
	pb.merge({
		"hips": Vector3(0, 0.86, 0), "torso": Vector3(0, 1.03, 0.06), "head": Vector3(0, 1.50, 0.10),
		"torso_rot": Vector3(0.22, -0.28, 0.08), "head_rot": Vector3(0.02, 0.22, 0),
		"sh_r": Vector3(0.22, 1.40, 0.02), "el_r": Vector3(0.38, 1.08, -0.06), "wr_r": Vector3(0.30, 0.90, 0.22),
		"sh_l": Vector3(-0.22, 1.40, 0.04), "el_l": Vector3(-0.36, 1.16, 0.22), "wr_l": Vector3(-0.18, 1.04, 0.42),
		"hip_r": Vector3(0.10, 0.84, -0.02), "knee_r": Vector3(0.24, 0.44, -0.24), "ank_r": Vector3(0.36, 0.09, -0.40),
		"hip_l": Vector3(-0.10, 0.84, 0.03), "knee_l": Vector3(-0.16, 0.48, 0.30), "ank_l": Vector3(-0.14, 0.09, 0.46),
		"grip": Vector3(0.30, 0.90, 0.22), "blade_dir": Vector3(0.12, -0.25, 0.95),
	}, true)
	make_actor(Vector3(3.45, 0, -1.25), -0.72, {
		"armor": Color("#565e6a"), "edge": Color("#6e7680"), "cloth": Color("#26262c"),
		"dark": Color("#18181c"), "accent": Color("#c8543c"), "bulk": 0.82,
		"crest": "hood", "pouch": true,
	}, pb, "knife")
	for ep in [Vector3(-1.95, 0, -0.55), Vector3(3.45, 0, -1.25)]:
		label3d(self, "混混", ep + Vector3(0, 2.18, 0), 0.30, Color(1.0, 0.36, 0.32), 0, true, 8)
		label3d(self, "━━━━━", ep + Vector3(0, 1.98, 0), 0.16, Color(0.92, 0.28, 0.24), 0, true, 4)

	# 面馆摊主 (柜台后, 围裙软帽, 双手撑台)
	var pv := stand_pose()
	pv.merge({
		"el_r": Vector3(0.36, 1.18, 0.22), "wr_r": Vector3(0.30, 1.02, 0.52),
		"el_l": Vector3(-0.36, 1.18, 0.22), "wr_l": Vector3(-0.30, 1.02, 0.52),
		"head_rot": Vector3(0.10, 0.15, 0),
	}, true)
	make_actor(Vector3(3.05, 0, -5.75), -0.35, {
		"armor": Color("#6a5a44"), "edge": Color("#9a8a6e"), "cloth": Color("#4c4234"),
		"dark": Color("#2a241e"), "accent": Color("#c8a24a"), "bulk": 1.05,
		"crest": "cap", "apron": true,
	}, pv, "none")
	# 路人女: 行走中 (发髻长衣)
	var pw := stand_pose()
	pw.merge({
		"hips": Vector3(0, 0.94, 0), "torso_rot": Vector3(0.05, 0.12, 0),
		"el_r": Vector3(0.30, 1.14, -0.14), "wr_r": Vector3(0.27, 0.90, -0.30),
		"el_l": Vector3(-0.30, 1.14, 0.20), "wr_l": Vector3(-0.26, 0.92, 0.36),
		"knee_r": Vector3(0.14, 0.52, -0.26), "ank_r": Vector3(0.16, 0.16, -0.52),
		"knee_l": Vector3(-0.14, 0.50, 0.30), "ank_l": Vector3(-0.15, 0.09, 0.50),
	}, true)
	make_actor(Vector3(-4.35, 0, 2.45), 1.30, {
		"armor": Color("#7d5f6c"), "edge": Color("#8a707c"), "cloth": Color("#3c3038"),
		"dark": Color("#241c20"), "accent": Color("#d88a9a"), "bulk": 0.84,
		"crest": "bun", "skirt": true, "pouch": true,
	}, pw, "none")
	# 老人: 诊所门口等候 (宽檐帽, 背手)
	var po := stand_pose()
	po.merge({
		"hips": Vector3(0, 0.93, 0), "torso": Vector3(0, 1.10, 0.03), "head": Vector3(0, 1.58, 0.05),
		"torso_rot": Vector3(0.13, 0, 0), "head_rot": Vector3(0.16, -0.2, 0),
		"el_r": Vector3(0.32, 1.12, -0.10), "wr_r": Vector3(0.10, 0.94, -0.26),
		"el_l": Vector3(-0.32, 1.12, -0.10), "wr_l": Vector3(-0.10, 0.94, -0.26),
	}, true)
	make_actor(Vector3(5.15, 0, -4.55), 2.55, {
		"armor": Color("#6a6458"), "edge": Color("#7c766a"), "cloth": Color("#38342e"),
		"dark": Color("#22201c"), "accent": Color("#9ab0a8"), "bulk": 0.9,
		"crest": "hat",
	}, po, "none")
	# 快递小鬼: 背包赶路 (右侧)
	var pk := stand_pose()
	pk.merge({
		"hips": Vector3(0, 0.92, 0), "torso_rot": Vector3(0.14, -0.1, 0),
		"el_r": Vector3(0.30, 1.16, 0.24), "wr_r": Vector3(0.24, 1.02, 0.44),
		"el_l": Vector3(-0.30, 1.14, -0.16), "wr_l": Vector3(-0.27, 0.92, -0.34),
		"knee_r": Vector3(0.14, 0.50, 0.34), "ank_r": Vector3(0.15, 0.09, 0.54),
		"knee_l": Vector3(-0.14, 0.54, -0.24), "ank_l": Vector3(-0.16, 0.20, -0.50),
	}, true)
	make_actor(Vector3(6.45, 0, 1.55), 3.05, {
		"armor": Color("#7a5c2e"), "edge": Color("#a8843e"), "cloth": Color("#3a3428"),
		"dark": Color("#201c16"), "accent": Color("#59e6dc"), "bulk": 0.78,
		"crest": "cap", "pack": true,
	}, pk, "none")

# ---------- HUD (扁平科技, 不遮挡) ----------

func _panel(parent: Control, rect: Rect2, anchor := Vector2.ZERO) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.09, 0.72)
	sb.border_color = Color(0.35, 0.85, 0.85, 0.35)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	p.add_theme_stylebox_override("panel", sb)
	p.anchor_left = anchor.x
	p.anchor_right = anchor.x
	p.anchor_top = anchor.y
	p.anchor_bottom = anchor.y
	p.position = rect.position
	p.size = rect.size
	parent.add_child(p)
	return p

func _hud_label(parent: Control, text: String, pos: Vector2, size_px: int, c: Color,
		anchor := Vector2.ZERO, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.anchor_left = anchor.x
	l.anchor_right = anchor.x
	l.anchor_top = anchor.y
	l.anchor_bottom = anchor.y
	l.position = pos
	l.horizontal_alignment = align
	parent.add_child(l)
	return l

func _bar(parent: Control, pos: Vector2, w: float, h: float, frac: float, c: Color, anchor := Vector2.ZERO) -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.05, 0.06, 0.8)
	bg.anchor_left = anchor.x
	bg.anchor_right = anchor.x
	bg.anchor_top = anchor.y
	bg.anchor_bottom = anchor.y
	bg.position = pos
	bg.size = Vector2(w, h)
	parent.add_child(bg)
	var fg := ColorRect.new()
	fg.color = c
	fg.anchor_left = anchor.x
	fg.anchor_right = anchor.x
	fg.anchor_top = anchor.y
	fg.anchor_bottom = anchor.y
	fg.position = pos
	fg.size = Vector2(w * frac, h)
	parent.add_child(fg)

func build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	var cyan := Color(0.45, 0.95, 0.90)
	var warm := Color(0.98, 0.82, 0.55)
	var muted := Color(0.72, 0.78, 0.84)
	# 左上: 地区/时间
	_panel(root, Rect2(28, 26, 318, 82))
	var acc := ColorRect.new()
	acc.color = cyan
	acc.position = Vector2(28, 26)
	acc.size = Vector2(4, 82)
	root.add_child(acc)
	_hud_label(root, "下城区 · 夜市街", Vector2(50, 36), 31, Color(0.94, 0.97, 0.98))
	_hud_label(root, "21:47  夜市开张", Vector2(50, 74), 20, muted)
	# 右上: 现金/欠租
	_panel(root, Rect2(-268, 26, 240, 82), Vector2(1, 0))
	_hud_label(root, "¥ 340", Vector2(-246, 34), 30, warm, Vector2(1, 0))
	_hud_label(root, "欠租 ¥1,200 · 3天", Vector2(-246, 74), 19, Color(0.98, 0.55, 0.48), Vector2(1, 0))
	# 左下: 主角卡
	_panel(root, Rect2(28, -148, 372, 120), Vector2(0, 1))
	_hud_label(root, "YH", Vector2(50, -136), 30, Color(0.94, 0.97, 0.98), Vector2(0, 1))
	_hud_label(root, "太刀熟练度 Lv.2", Vector2(118, -130), 20, cyan, Vector2(0, 1))
	_bar(root, Vector2(50, -92), 328, 15, 0.76, Color(0.35, 0.92, 0.72), Vector2(0, 1))
	_bar(root, Vector2(50, -68), 328, 8, 0.62, Color(0.98, 0.72, 0.35), Vector2(0, 1))
	_hud_label(root, "进攻", Vector2(50, -54), 19, warm, Vector2(0, 1))
	_hud_label(root, "防反", Vector2(118, -54), 19, muted, Vector2(0, 1))
	_hud_label(root, "死守", Vector2(186, -54), 19, muted, Vector2(0, 1))
	_hud_label(root, "撤退", Vector2(254, -54), 19, muted, Vector2(0, 1))
	# 右下: 小图标导航
	var icons := [["刀", "战斗"], ["包", "背包"], ["图", "地图"]]
	for i in range(3):
		var x := -268 + i * 84
		_panel(root, Rect2(x, -112, 72, 84), Vector2(1, 1))
		_hud_label(root, icons[i][0], Vector2(x, -108), 34, cyan, Vector2(1, 1), HORIZONTAL_ALIGNMENT_CENTER).size = Vector2(72, 44)
		_hud_label(root, icons[i][1], Vector2(x, -60), 17, muted, Vector2(1, 1), HORIZONTAL_ALIGNMENT_CENTER).size = Vector2(72, 24)

# ---------- 入口 / 截图 ----------

func _ready() -> void:
	rng.seed = 20261221
	clinic_close = "--clinic" in OS.get_cmdline_user_args()
	font = load("res://assets/font_sc.otf") as FontFile
	build_environment()
	build_ground()
	build_buildings()
	build_stalls_and_signs()
	build_wires()
	build_props()
	omni(self, Vector3(0.4, 3.4, 0.6), Color(1.0, 0.72, 0.46), 0.75, 10.0)
	build_actors()
	if not clinic_close:
		build_hud()
	var args := OS.get_cmdline_user_args()
	var shot := ""
	var closeup := false
	for a in args:
		if a.begins_with("--shot="):
			shot = a.trim_prefix("--shot=")
		elif a == "--closeup":
			closeup = true
	if clinic_close:
		set_camera(Vector3(6.15, 1.05, -5.55), 5.4)
	elif closeup:
		set_camera(Vector3(0.2, 0.9, 0.6), 6.4)
	else:
		set_camera(Vector3(0.1, 0.6, -1.15), 11.9)
	await get_tree().process_frame
	await get_tree().process_frame
	pose_all()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if shot != "":
		var img := get_viewport().get_texture().get_image()
		img.save_png(shot)
		print("SHOT_SAVED ", shot, " ", img.get_size())
		get_tree().quit()
