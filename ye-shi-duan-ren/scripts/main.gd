extends Node3D
## 《夜市断刃》v0.10-3d 灰盒: 70x45m宽街重布(主街7m/支路4.5-5m/三处10m+空地/全前景淡化/3对3) / v0.9寻路环路双出口 / v0.8包扎骨骼格挡仇恨
## v0.7-3d: 扩图(环形街区/武器店當舖旅館酒吧義體維修/废墟院落/前景屋顶)
## + 乱码根修(字体子集补全) + 动作惯性立回 + 音效根修(2D池) + 血量重做 + 静态合批。
## 招牌繁体霓虹字, HUD/菜单/漂浮字简体。
## 2.5D 等距: 正交相机 45° 方位 / ~36° 俯角, LowPoly 人物复用主线
## lowpoly_actor.gd (七头身弱关节), 建筑分层立面 + 假辉光, 克制霓虹, 无雨。
## 本轮只做画风样板: 不接 48 招判定/成长/惩罚系统, 不托管。

const LowPoly := preload("res://scripts/lowpoly_actor.gd")

var font: FontFile
var neon_font: FontVariation # v0.6 招牌专用加粗字 (embolden, 笔画圆润像灯管)
var neon_flickers: Array = [] # [{labels:[{l,base}], mats:[mat], seed}] 偶发闪烁招牌
var rng := RandomNumberGenerator.new()
var cam: Camera3D
# 渲染档 (对齐《旷野余烬》手机口径): 0=极速(关辉光/缩放0.70/光晕贴片加强)
# 1=高(开辉光0.82/缩放0.85); 两档方向阴影1024常开, 点光全无阴影。
# project.godot: gl_compatibility/阴影1024/scaling_3d 0.85/glow默认关(档位控制)
var render_env: Environment
var moon_light: DirectionalLight3D
var quality := 1
var quality_manual := false
var quality_btn: Button
var halo_mats: Array = [] # [{mat, base_alpha}] 霓虹/灯笼光晕贴片, 极速档加强保氛围
var adapt_accum := 0.0
var adapt_frames := 0
var adapt_warmup := 0.0
var adapt_last_msec := 0
const QUALITY_NAMES := ["极速", "高"]
var clinic_close := false
var obstacles: Array = [] # v0.7 动态碰撞矩形 (扩图建筑/墙体追加, OBSTACLES 为基础)
var interact_points: Array = [] # {id,name,pos:Vector3,title,desc}
var shop_menu: PanelContainer
var shop_title: Label
var shop_body: Label
var shop_btns: Array = []
var shop_open_id := ""
var weapon_skin := 0 # 武器店外观: 0原色 1赤霓 2青霓
var occluders: Array = [] # {node,mats:[{mat,alpha}],rect:Rect2,mode}
var omni_lights: Array = []
var light_cull_t := 0.0
var batch_stats := {}
var v07_test := false
var v08_test := false
var v09_test := false
var v09_step := 0
var v09_t := 0.0
var v09_log: Array = []
var v09_route_i := 0
var v09_mark := {}
var demo09 := false
var v10_test := false
var v10_step := 0
var v10_t := 0.0
var v10_log: Array = []
var v10_leg := 0
var v10_mark := {}
var demo10 := false
var demo10_step := 0
var demo10_t := 0.0
var demo3v3 := false
var demo3v3_t := 0.0
var demo3v3_step := 0
var team3_active := false
var demo09_step := 0
var demo09_t := 0.0
var v08_step := 0
var v08_t := 0.0
var v08_log: Array = []
var v08_mark := {}
var v07_step := 0
var v07_t := 0.0
var v07_log: Array = []
var v07_waypoints: Array = []
var v07_wp_i := 0
var demo07 := false
var demo08 := false
var rigs: Array = [] # {rig, actor}

# ---------- 材质 / 几何小工具 ----------

func M(c: Color, rough := 0.85, metal := 0.0, emis := Color(0, 0, 0), e := 0.0,
		tex := "", uv := Vector2.ONE, alpha := 1.0, unshaded := false, add := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	m.roughness = rough
	m.metallic = metal
	if metal > 0.0:
		m.metallic_specular = 0.85
		m.rim_enabled = true
		m.rim = 0.55
		m.rim_tint = 0.75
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
	halo_mats.append({"mat": m, "base_alpha": alpha})
	quad(parent, pos, size, m, Vector3(-PI / 2.0, 0.0, rot_y))

## 朝向镜头的光晕片 (霓虹/灯笼假辉光)
func glow_bill(parent: Node, pos: Vector3, size: float, c: Color, alpha: float) -> void:
	var m := M(c, 1.0, 0.0, Color(0, 0, 0), 0.0, "glow.png", Vector2.ONE, alpha, true, true)
	halo_mats.append({"mat": m, "base_alpha": alpha})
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

## v0.6 霓虹灯管字: 三层叠 (外光晕描边 + 彩色灯管 + 亮芯), 加粗字体,
## HDR 亮度吃辉光; 极速关辉光时靠描边光晕层+光晕贴片仍可读。返回三层 Label。
func neon_label(parent: Node, text: String, pos: Vector3, h: float, c: Color,
		rot_y := 0.0) -> Array:
	var layers := []
	var specs := [
		# [z偏移, modulate, outline_size, outline_modulate]
		[-0.016, Color(c.r, c.g, c.b, 0.22), 34, Color(c.r, c.g, c.b, 0.22)],
		[-0.008, Color(c.r * 1.25, c.g * 1.25, c.b * 1.25, 1.0), 15, Color(c.r, c.g, c.b, 0.95)],
		[0.0, Color(lerpf(c.r, 1.0, 0.22) * 1.15, lerpf(c.g, 1.0, 0.22) * 1.15,
			lerpf(c.b, 1.0, 0.22) * 1.15, 1.0), 6, Color(c.r, c.g, c.b, 1.0)],
	]
	for sp in specs:
		var l := Label3D.new()
		l.text = text
		l.font = neon_font if neon_font else font
		l.font_size = 160
		l.pixel_size = h / 160.0
		l.modulate = sp[1]
		l.outline_size = sp[2]
		l.outline_modulate = sp[3]
		l.position = pos + Vector3(0, 0, sp[0]).rotated(Vector3.UP, rot_y)
		l.rotation.y = rot_y
		l.shaded = false
		l.double_sided = false # 背面不显示镜像字 (南摊招牌朝北时)
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(l)
		layers.append({"l": l, "base": sp[1], "base_outline": sp[3]})
	return layers

## 长条光晕贴片 (招牌背后, 朝向镜头; 极速关辉光时 alpha 自动加强)
func glow_bill_size(parent: Node, pos: Vector3, size: Vector2, c: Color, alpha: float) -> void:
	var m := M(c, 1.0, 0.0, Color(0, 0, 0), 0.0, "glow.png", Vector2.ONE, alpha, true, true)
	halo_mats.append({"mat": m, "base_alpha": alpha})
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad(parent, pos, size, m)

## v0.6 霓虹招牌牌: 立在棚顶/屋檐边缘上方, 半透暗底板+发光边框管+双支架,
## 字悬浮在牌面之前, 不贴棚面/墙面。pos=牌中心, h=字高。
func neon_sign(parent: Node, text: String, pos: Vector3, h: float, c: Color,
		flicker := false, yaw := 0.0) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = yaw # 牌面与棚顶前沿/建筑立面平行固定, 不转朝镜头 (Hao纠正)
	parent.add_child(g)
	var w := h * 1.02 * float(text.length()) + 0.34
	var bh := h * 1.52
	# 半透暗底板 (衬字, 不整面发光)
	box(g, Vector3(0, 0, -0.045), Vector3(w, bh, 0.045),
		M(Color(0.05, 0.05, 0.07), 0.65, 0.2),
		Vector3.ZERO, false)
	# 发光边框管
	var fm := M(Color(c.r * 0.12, c.g * 0.12, c.b * 0.12), 0.4, 0.0, c, 1.5)
	var ft := 0.028
	box(g, Vector3(0, bh * 0.5, 0.0), Vector3(w + ft, ft, ft), fm, Vector3.ZERO, false)
	box(g, Vector3(0, -bh * 0.5, 0.0), Vector3(w + ft, ft, ft), fm, Vector3.ZERO, false)
	box(g, Vector3(-w * 0.5, 0, 0.0), Vector3(ft, bh, ft), fm, Vector3.ZERO, false)
	box(g, Vector3(w * 0.5, 0, 0.0), Vector3(ft, bh, ft), fm, Vector3.ZERO, false)
	# 双支架: 牌底向下插进棚顶, 带斜撑 (悬浮感但有支撑)
	var post_m := M(Color("#2c2c30"), 0.5, 0.7)
	for px in [-w * 0.36, w * 0.36]:
		tube(g, Vector3(px, -bh * 0.5, -0.03), Vector3(px, -bh * 0.5 - 0.58, -0.03), 0.028, post_m)
		tube(g, Vector3(px, -bh * 0.5 - 0.02, -0.03), Vector3(px, -bh * 0.5 - 0.52, -0.34), 0.018, post_m)
	# 灯管字 + 背后光晕
	var labels := neon_label(g, text, Vector3(0, 0, 0.055), h, c)
	glow_bill_size(g, Vector3(0, 0, -0.10), Vector2(w * 1.45, bh * 2.3), c, 0.12)
	if flicker:
		neon_flickers.append({"labels": labels, "mats": [fm], "seed": rng.randf() * 10.0})
	return g

## 偶发闪烁: 大部分时间稳定, 短暂掉压抖动 (老霓虹灯管)
func update_neon_flicker() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for f in neon_flickers:
		var cyc := fmod(t * 0.31 + float(f["seed"]), 1.0)
		var k := 1.0
		if cyc > 0.945:
			k = 0.30 + 0.70 * absf(sin(t * 67.0 + float(f["seed"])))
		elif cyc > 0.925:
			k = 0.55
		for e in f["labels"]:
			var l: Label3D = e["l"]
			var b: Color = e["base"]
			l.modulate = Color(b.r * k, b.g * k, b.b * k, b.a)
			var bo: Color = e["base_outline"]
			l.outline_modulate = Color(bo.r * k, bo.g * k, bo.b * k, bo.a)
		for m in f["mats"]:
			(m as StandardMaterial3D).emission_energy_multiplier = 1.5 * k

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
	rig.weapon = {"katana": 1, "claw": 4, "spear": 5}.get(weapon_kind, 0)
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
		if weapon_kind == "claw" and pose.has("grip2"):
			var sw2 := Node3D.new()
			sw2.position = pose["grip2"]
			rig.add_child(sw2)
			rig.dagger2 = sw2
			_build_weapon(sw2, "claw")
	actor.make_actor(cfg)
	rigs.append({"rig": rig, "actor": actor})
	return rig

func _build_weapon(sw: Node3D, kind: String) -> void:
	var steel := M(Color("#c8ccd2"), 0.28, 0.9)
	var dark := M(Color("#23211f"), 0.8)
	match kind:
		"katana":
			var kat_steel := M(Color("#d9e1ea"), 0.34, 0.55, Color(0.45, 0.55, 0.65), 0.35)
			# v0.8 弧形刀身(反刃 sori): 刃宽沿本地Z, 刃口在-Z侧(中段时朝上),
			# 五段沿弧弯曲刀尖上挑约5.5cm, 不是直刀/下弯。长柄供双手握持:
			# 柄长32cm, 右手近护手/左手柄尾/两拳间距一拳。
			for i in range(5):
				var yy := 0.10 + i * 0.17
				var zz := -0.055 * pow(yy / 0.92, 2.0)
				var tilt := -atan(2.0 * 0.055 * yy / (0.92 * 0.92))
				var wdt := 0.052 - i * 0.004
				box(sw, Vector3(0, yy, zz), Vector3(0.011, 0.19, wdt), kat_steel, Vector3(tilt, 0, 0))
				# 刃口亮线在弧外侧(-Z)
				box(sw, Vector3(0, yy, zz - wdt * 0.5), Vector3(0.013, 0.19, 0.008),
					M(Color("#bfeef2"), 0.18, 0.9, Color(0.35, 0.9, 0.95), 0.9), Vector3(tilt, 0, 0), false)
			box(sw, Vector3(0, 0.95, -0.058), Vector3(0.009, 0.10, 0.028), kat_steel, Vector3(-0.16, 0, 0)) # 刀尖
			cyl(sw, Vector3(0, 0.015, 0), 0.058, 0.016, M(Color("#4a3b28"), 0.5, 0.6))
			cyl(sw, Vector3(0, -0.16, 0), 0.021, 0.32, dark)
			for wy in [-0.06, -0.13, -0.20, -0.27]: # 柄缠绳环, 双手握位可读
				cyl(sw, Vector3(0, wy, 0), 0.024, 0.016, M(Color("#7a5c34"), 0.7))
			cyl(sw, Vector3(0, -0.33, 0), 0.024, 0.03, M(Color("#6a5636"), 0.5, 0.6))
		"pipe":
			cyl(sw, Vector3(0, 0.30, 0), 0.026, 0.78, M(Color("#7a6a58"), 0.45, 0.8))
			cyl(sw, Vector3(0, -0.05, 0), 0.029, 0.20, dark)
			cyl(sw, Vector3(0, 0.68, 0), 0.032, 0.06, M(Color("#5c4c3c"), 0.5, 0.7))
		"knife":
			box(sw, Vector3(0, 0.19, 0), Vector3(0.038, 0.30, 0.009), steel, Vector3(0, 0, 0.04))
			cyl(sw, Vector3(0, -0.05, 0), 0.019, 0.13, dark)
		"claw":
			# 前臂折叠爪刃: 护臂盒 + 三刃
			cyl(sw, Vector3(0, -0.16, 0), 0.068, 0.34, M(Color("#33302c"), 0.5, 0.7))
			for i in range(3):
				var off := (i - 1) * 0.045
				box(sw, Vector3(off, 0.20, 0), Vector3(0.016, 0.42, 0.008), steel, Vector3(0, 0, (i - 1) * 0.10))
				box(sw, Vector3(off + (i - 1) * 0.02, 0.44, 0), Vector3(0.012, 0.10, 0.007), steel, Vector3(0, 0, (i - 1) * 0.22))
		"spear":
			# 电弧长矛: 长杆 + 青色电弧矛头
			cyl(sw, Vector3(0, 0.45, 0), 0.024, 2.05, M(Color("#2c2f34"), 0.45, 0.75))
			cyl(sw, Vector3(0, -0.30, 0), 0.028, 0.55, dark)
			box(sw, Vector3(0, 1.62, 0), Vector3(0.055, 0.34, 0.014), steel, Vector3(0, 0, 0.05))
			box(sw, Vector3(0, 1.62, 0), Vector3(0.012, 0.40, 0.017), M(Color("#c8f4fa"), 0.2, 0.6, Color(0.35, 0.85, 1.0), 2.2))
			cyl(sw, Vector3(0, 1.42, 0), 0.045, 0.07, M(Color("#17323a"), 0.4, 0.6, Color(0.3, 0.8, 0.95), 1.4))
		"dagger":
			# 双匕 v0.6: 整体沿握持方向前移0.14, 刀柄完整露在拳外
			# 握点=拳心; 手柄段 y[-0.02,0.15] 前半露拳外, 护手0.165, 刃自0.18起
			box(sw, Vector3(0, 0.38, 0), Vector3(0.044, 0.42, 0.010), steel, Vector3(0, 0, 0.05))
			box(sw, Vector3(0.014, 0.64, 0), Vector3(0.034, 0.16, 0.009), steel, Vector3(0, 0, 0.16))
			box(sw, Vector3(0.024, 0.44, 0), Vector3(0.007, 0.52, 0.012), M(Color("#bfeef2"), 0.16, 0.9, Color(0.35, 0.9, 0.95), 0.8), Vector3(0, 0, 0.07))
			box(sw, Vector3(0, 0.165, 0), Vector3(0.13, 0.026, 0.034), M(Color("#8a6a3c"), 0.4, 0.7))
			cyl(sw, Vector3(0, 0.065, 0), 0.021, 0.17, M(Color("#3a2c1e"), 0.75))
			for wy in [0.005, 0.05, 0.095, 0.135]: # 柄缠绳环, 露拳外可读
				cyl(sw, Vector3(0, wy, 0), 0.024, 0.016, M(Color("#7a5c34"), 0.7))
			cyl(sw, Vector3(0, -0.035, 0), 0.026, 0.03, M(Color("#a8843e"), 0.4, 0.75))
		"great":
			# 双手重刃: 宽刃收尖+血槽+大十字护手+长柄圆盘配重 (旷野双手剑式)
			box(sw, Vector3(0, 0.52, 0), Vector3(0.085, 0.95, 0.016), steel, Vector3(0, 0, 0.02))
			box(sw, Vector3(0.012, 1.08, 0), Vector3(0.060, 0.24, 0.014), steel, Vector3(0, 0, 0.10))
			box(sw, Vector3(0, 0.55, 0.010), Vector3(0.018, 0.85, 0.004), M(Color("#6a7078"), 0.4, 0.85), Vector3(0, 0, 0.02), false)
			box(sw, Vector3(0.040, 0.58, 0), Vector3(0.008, 1.0, 0.018), M(Color("#ffd9a0"), 0.2, 0.8, Color(1.0, 0.62, 0.25), 0.7), Vector3(0, 0, 0.04))
			box(sw, Vector3(0, 0.03, 0), Vector3(0.30, 0.035, 0.045), M(Color("#5c4a30"), 0.45, 0.7))
			cyl(sw, Vector3(0, -0.16, 0), 0.024, 0.34, dark)
			cyl(sw, Vector3(0, -0.36, 0), 0.045, 0.035, M(Color("#8a6a3c"), 0.45, 0.7))
		"single":
			# 单手直刃: 直刃细长+直护手+圆盘配重, 青色刃线 (旷野单手剑式)
			box(sw, Vector3(0, 0.42, 0), Vector3(0.045, 0.78, 0.011), steel)
			box(sw, Vector3(0, 0.88, 0), Vector3(0.030, 0.18, 0.009), steel, Vector3(0, 0, 0.06))
			box(sw, Vector3(0.020, 0.48, 0), Vector3(0.007, 0.85, 0.013), M(Color("#bfeef2"), 0.16, 0.9, Color(0.35, 0.9, 0.95), 0.9))
			box(sw, Vector3(0, 0.02, 0), Vector3(0.20, 0.028, 0.038), M(Color("#6a5636"), 0.45, 0.65))
			cyl(sw, Vector3(0, -0.09, 0), 0.020, 0.19, dark)
			cyl(sw, Vector3(0, -0.21, 0), 0.038, 0.03, M(Color("#8a6a3c"), 0.45, 0.7))
		"shield":
			# 防暴盾: +Y=盾面法线; 圆盾面+发光环边+凸起盾心+背面握柄
			cyl(sw, Vector3(0, 0, 0), 0.34, 0.045, M(Color("#3d4a55"), 0.42, 0.75))
			cyl(sw, Vector3(0, 0.028, 0), 0.29, 0.02, M(Color("#2c3842"), 0.5, 0.7))
			var rim := MeshInstance3D.new()
			var tor := TorusMesh.new()
			tor.inner_radius = 0.315
			tor.outer_radius = 0.355
			tor.rings = 36
			tor.material = M(Color("#0d2e30"), 0.35, 0.6, Color(0.35, 0.92, 0.90), 1.6)
			rim.mesh = tor
			rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sw.add_child(rim)
			sph(sw, Vector3(0, 0.045, 0), 0.11, M(Color("#7d8b96"), 0.3, 0.9), Vector3(1, 0.55, 1))
			box(sw, Vector3(0, -0.07, 0), Vector3(0.05, 0.06, 0.20), dark, Vector3.ZERO, false)
			box(sw, Vector3(0, 0.04, 0.20), Vector3(0.10, 0.02, 0.16), M(Color("#59e6dc"), 0.4, 0.3, Color(0.35, 0.92, 0.90), 0.8), Vector3.ZERO, false)
		"baton":
			cyl(sw, Vector3(0, 0.24, 0), 0.022, 0.55, M(Color("#2c2e33"), 0.4, 0.7))
			sph(sw, Vector3(0, 0.53, 0), 0.03, M(Color("#3d4046"), 0.4, 0.7))

func pose_all() -> void:
	for r in rigs:
		(r["actor"] as Node3D).pose_actor(r["rig"])
	if hero_scabbard != null and not hero_e.is_empty():
		var hips_p: Vector3 = hero_e["pose"].get("hips", Vector3(0, 0.88, 0))
		hero_scabbard.position = hero_scabbard_base + (hips_p - Vector3(0, 0.88, 0))

# ---------- 环境 / 地面 ----------

func build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	# v0.5 亮度改定 (Hao: 再暗, 只比最早版本亮一丝丝): 压回近 v0.3
	# (v0.3 曝光约1.02/环境光更低, 具体值无备份核实; v0.4 1.16/0.80,
	# v0.5 中间值 1.04/0.66 仍太亮)。最终曝光0.97/环境光0.36/亮度0.95/
	# 对比1.09/饱和1.07/辉光0.82/月光0.26, 天空雾色同步压暗, 地面建筑
	# 材质沉下去; 摊位暖光/霓虹/诊所青光点光保留为主要光源, 人物靠
	# rim 加强 + 主角跟随弱光 + 义体/刀刃高光保持可读, 不靠全局提亮。
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.02, 0.04, 0.09)
	sky_mat.sky_horizon_color = Color(0.05, 0.08, 0.13)
	sky_mat.ground_bottom_color = Color(0.02, 0.02, 0.02)
	sky_mat.ground_horizon_color = Color(0.09, 0.07, 0.05)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.36
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.97
	env.fog_enabled = true
	env.fog_light_color = Color(0.03, 0.045, 0.07)
	env.fog_density = 0.004
	env.glow_enabled = false # 由画质档控制(手机极速档关, 高档开0.82)
	env.glow_intensity = 0.82
	env.glow_strength = 0.9
	env.glow_bloom = 0.10
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.07
	env.adjustment_contrast = 1.09
	env.adjustment_brightness = 0.95
	we.environment = env
	add_child(we)
	render_env = env
	# 冷月光: 弱方向光定形 + 阴影
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.light_color = Color(0.70, 0.80, 0.98)
	sun.light_energy = 0.26
	sun.shadow_opacity = 0.5
	sun.shadow_enabled = true # 两档常开, 图1024(project.godot, 与旷野一致)
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	moon_light = sun
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	add_child(cam)

func set_camera(target: Vector3, ortho: float) -> void:
	var dir := Vector3(0.565, 0.588, 0.565) # 45° 方位, ~36° 俯角
	cam.position = target + dir * 34.0
	cam.look_at(target, Vector3.UP)
	cam.size = ortho
	cam.far = 90.0

## 画质判定: 手机浏览器(iPhone/Android Mobile, 不含iPad, 同旷野M2X口径)
## 或小屏(可见宽<900或高<500)或原生移动端 -> 极速; 桌面/iPad大屏 -> 高。
## 运行中帧率自适应只自动降档(见 _adaptive_quality), 手动切换后锁定。
func detect_quality() -> int:
	if OS.has_feature("web"):
		var nav = JavaScriptBridge.get_interface("navigator")
		if nav:
			var ua := str(nav.userAgent)
			if "iPhone" in ua or ("Android" in ua and "Mobile" in ua):
				return 0
	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.x < 900.0 or vp_size.y < 500.0:
		return 0
	if OS.has_feature("mobile") and DisplayServer.is_touchscreen_available():
		return 0
	return 1

func apply_quality(q: int, manual := false) -> void:
	quality = clampi(q, 0, 1)
	if manual:
		quality_manual = true
	var vp := get_viewport()
	# scaling_3d 只缩放3D渲染, CanvasLayer HUD/UI 不缩放保持清晰
	vp.scaling_3d_scale = 0.70 if quality == 0 else 0.85
	vp.msaa_3d = Viewport.MSAA_DISABLED
	if render_env:
		render_env.glow_enabled = quality >= 1 # 极速关辉光, 霓虹靠自发光+光晕贴片
	if moon_light:
		moon_light.shadow_enabled = true
	# 关辉光补偿: 光晕贴片 alpha x1.4(封顶0.55), 保霓虹跳/压暗氛围不垮
	var halo_mult := 1.4 if quality == 0 else 1.0
	for h in halo_mats:
		var m: StandardMaterial3D = h["mat"]
		var c := m.albedo_color
		c.a = minf(float(h["base_alpha"]) * halo_mult, 0.55)
		m.albedo_color = c
	if quality_btn:
		quality_btn.text = "画质·" + QUALITY_NAMES[quality]
	print("[quality] ", QUALITY_NAMES[quality], " scale=", vp.scaling_3d_scale,
		" glow=", render_env.glow_enabled if render_env else false,
		" shadow=", moon_light.shadow_enabled if moon_light else false,
		" manual=", quality_manual)

## 帧率自适应(自动档才生效): 预热3秒后以1.5秒窗口量测,
## 持续<26fps 自动降极速(关辉光+缩放0.70); 不自动升档防抖动, 手动锁定后不干预。
func _adaptive_quality(_delta: float) -> void:
	# 真实墙钟量测, 不受倍速/顿帧 time_scale 影响
	var now := Time.get_ticks_msec()
	var delta := 0.0 if adapt_last_msec == 0 else (now - adapt_last_msec) / 1000.0
	adapt_last_msec = now
	if quality_manual or quality == 0 or shot_mode != "" or capture_dir != "":
		return
	if weapon_test or v05_test or demo or game_speed != 1.0:
		adapt_accum = 0.0
		adapt_frames = 0
		return
	adapt_warmup += delta
	if adapt_warmup < 3.0:
		return
	adapt_accum += delta
	adapt_frames += 1
	if adapt_accum < 1.5:
		return
	var fps := adapt_frames / adapt_accum
	adapt_accum = 0.0
	adapt_frames = 0
	if fps < 26.0:
		print("[adapt] fps=", snappedf(fps, 0.1), " -> 极速(关辉光)")
		apply_quality(0)

func build_ground() -> void:
	# 外圈沥青
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(56, 56)
	pm.material = M(Color(0.13, 0.13, 0.15), 0.95, 0.0, Color(0, 0, 0), 0.0, "embers_asphalt.jpg", Vector2(10, 10))
	g.mesh = pm
	g.position.y = -0.02
	add_child(g)
	# 中央石板广场 (参考图大块铺地)
	var plaza := MeshInstance3D.new()
	var pp := PlaneMesh.new()
	pp.size = Vector2(23, 17)
	pp.material = M(Color(0.27, 0.26, 0.27), 0.62, 0.08, Color(0, 0, 0), 0.0, "embers_asphalt.jpg", Vector2(7, 5)) # 破沥青整片, 不做大方砖广场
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
	var curb := M(Color("#3a3631"), 0.95, 0.0, Color(0, 0, 0), 0.0, "embers_concrete.jpg", Vector2(8, 0.4))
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
		var bc: Color = [Color(0.50, 0.46, 0.40), Color(0.44, 0.41, 0.35), Color(0.54, 0.50, 0.44)][rng.randi_range(0, 2)]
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
	var wall := M(Color(tint.r * 0.88, tint.g * 0.88, tint.b * 0.88), 0.92, 0.0, Color(0, 0, 0), 0.0, "embers_concrete.jpg",
		Vector2(size.x / 3.2, size.y / 3.2))
	box(b, Vector3(0, size.y * 0.5, 0), size, wall)
	# 屋顶女儿墙 + 水箱/天线剪影
	box(b, Vector3(0, size.y + 0.14, size.z * 0.5 - 0.09), Vector3(size.x, 0.3, 0.18), M(tint.darkened(0.45), 0.95))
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
			if roll < 0.40:
				wm = M(Color("#3a2812"), 0.4, 0.0, Color(1.0, 0.62, 0.30), rng.randf_range(0.50, 1.0))
			elif roll < 0.48:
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
	building(Vector3(15.2, 0, -14.6), Vector3(5.6, 9.0, 3.6), 0.0, Color(0.30, 0.34, 0.42), 4)
	# 涂鸦墙 + 海报 (北侧墙面)
	quad(self, Vector3(-4.6, 1.35, -6.86), Vector2(3.4, 1.7),
		M(Color(0.58, 0.57, 0.54), 0.95, 0.0, Color(0, 0, 0), 0.0, "graffiti.png"))
	for i in range(3):
		quad(self, Vector3(1.8 + i * 0.72, 1.5, -7.16), Vector2(0.62, 0.92),
			M(Color(0.60, 0.59, 0.56), 0.95, 0.0, Color(0, 0, 0), 0.0,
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
	# v0.6 霓虹招牌: 立在棚顶前沿上方 (牌底~2.94, 支架插进棚顶), 不再贴棚面横幅
	neon_sign(s, sign_text.replace(" ", ""), Vector3(0, 3.30, 0.86), 0.46, sign_c,
		sign_text.contains("酒")) # yaw=0: 与篷布前沿平行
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
	omni(s, Vector3(0, 2.0, 0.75), Color(1.0, 0.66, 0.36), 1.85, 6.2)
	return s

## 竖式霓虹招牌 (参考图左侧竖牌): v0.6 加粗灯管字+半透底板+悬臂支架
func neon_vertical(pos: Vector3, rot_y: float, text: String, c: Color,
		flicker := false) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = rot_y
	add_child(n)
	var h := 0.68 * text.length() + 0.38
	box(n, Vector3(0, 0, -0.04), Vector3(0.80, h, 0.05),
		M(Color(0.05, 0.05, 0.07), 0.65, 0.2),
		Vector3.ZERO, false)
	var fm := M(Color(c.r * 0.12, c.g * 0.12, c.b * 0.12), 0.4, 0.0, c, 1.5)
	box(n, Vector3(-0.42, 0, 0.0), Vector3(0.04, h + 0.04, 0.04), fm, Vector3.ZERO, false)
	box(n, Vector3(0.42, 0, 0.0), Vector3(0.04, h + 0.04, 0.04), fm, Vector3.ZERO, false)
	box(n, Vector3(0, h * 0.5 + 0.02, 0.0), Vector3(0.88, 0.04, 0.04), fm, Vector3.ZERO, false)
	box(n, Vector3(0, -h * 0.5 - 0.02, 0.0), Vector3(0.88, 0.04, 0.04), fm, Vector3.ZERO, false)
	# 悬臂支架: 牌顶向后伸杆+斜撑, 像挑出屋檐外悬挂
	var post_m := M(Color("#2c2c30"), 0.5, 0.7)
	tube(n, Vector3(0, h * 0.5 + 0.10, 0.0), Vector3(0, h * 0.5 + 0.10, -0.95), 0.028, post_m)
	tube(n, Vector3(0, h * 0.5 - 0.45, -0.03), Vector3(0, h * 0.5 + 0.10, -0.90), 0.018, post_m)
	tube(n, Vector3(0, h * 0.5 + 0.02, 0.0), Vector3(0, h * 0.5 + 0.10, 0.0), 0.022, post_m)
	var vt := ""
	for i in range(text.length()):
		vt += text[i] + ("\n" if i < text.length() - 1 else "")
	var labels := neon_label(n, vt, Vector3(0, 0, 0.06), 0.56, c)
	glow_bill_size(n, Vector3(0, 0, -0.10), Vector2(1.7, h * 1.35), c, 0.12)
	if flicker:
		neon_flickers.append({"labels": labels, "mats": [fm], "seed": rng.randf() * 10.0})
	omni(n, Vector3(0, 0, 0.55), c, 0.95, 4.8)

## 夜诊所门面 + 门前路面 (art3: 只做这一角)
## 门面做店面凸窗进深: 半透脏橱窗后隐约货架/诊疗椅/半拉帘/时钟,
## 门凹进门框带半开卷帘; 门前大砖整片换破沥青 (不规则破损边缘) + 窄路沿。
func build_clinic(pos := Vector3(6.4, 0, -6.9), rot_y := 0.0) -> Node3D:
	var c := Node3D.new()
	c.position = pos
	c.rotation.y = rot_y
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
	neon_label(c, "24H", Vector3(1.25, 1.86, 0.46), 0.26, Color(0.35, 0.95, 0.90))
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
	# ---- v0.6 霓虹招牌: 升到屋檐上方悬浮 (牌底~3.55, 支架落横梁), 青十字同高 ----
	var cyan := Color(0.35, 0.95, 0.90)
	neon_sign(c, "夜診所", Vector3(0.55, 3.98, 0.42), 0.56, cyan)
	box(c, Vector3(-1.45, 3.98, 0.48), Vector3(0.16, 0.58, 0.05),
		M(Color("#062a28"), 0.4, 0.0, cyan, 2.6), Vector3.ZERO, false)
	box(c, Vector3(-1.45, 3.98, 0.48), Vector3(0.58, 0.16, 0.05),
		M(Color("#062a28"), 0.4, 0.0, cyan, 2.6), Vector3.ZERO, false)
	tube(c, Vector3(-1.45, 3.68, 0.42), Vector3(-1.45, 3.02, 0.42), 0.028, M(Color("#2c2c30"), 0.5, 0.7))
	glow_bill(c, Vector3(-1.45, 3.98, 0.55), 1.5, cyan, 0.20)
	omni(c, Vector3(0, 2.4, 1.5), Color(0.45, 0.95, 0.88), 1.35, 6.2)
	box(c, Vector3(0, 3.02, 0.62), Vector3(3.5, 0.055, 0.04), M(Color("#062a28"), 0.4, 0.0, cyan, 2.0), Vector3.ZERO, false)
	glow_flat(c, Vector3(0.4, 0.045, 1.55), Vector2(4.4, 2.9), Color(0.35, 0.92, 0.86), 0.13)
	return c

func build_stalls_and_signs() -> void:
	# 北侧三家摊 (左侧): 高低/进深/前后错位 + 不同高台座, 不一字同高
	var plinth := M(Color("#4c463f"), 0.95, 0.0, Color(0, 0, 0), 0.0, "embers_concrete.jpg", Vector2(2, 0.5))
	box(self, Vector3(-6.3, 0.09, -5.0), Vector3(3.7, 0.18, 2.9), plinth, Vector3(0, 0.10, 0), false)
	box(self, Vector3(-2.3, 0.035, -5.95), Vector3(3.2, 0.07, 2.3), plinth, Vector3(0, -0.07, 0), false)
	box(self, Vector3(1.45, 0.06, -5.45), Vector3(3.5, 0.12, 3.3), plinth, Vector3(0, 0.04, 0), false)
	var st1 := stall(Vector3(-6.3, 0.18, -5.0), 0.14, "awn_red.png", "串 燒", Color(1.0, 0.55, 0.35),
		[Color("#a85a3c"), Color("#c8a24a"), Color("#7a8a4e"), Color("#b8b0a0")])
	st1.scale = Vector3(1.10, 1.20, 1.18) # 最高最靠前
	var st2 := stall(Vector3(-2.3, 0.07, -5.95), -0.10, "awn_teal.png", "修 理", Color(0.45, 0.95, 0.88),
		[Color("#5c6a72"), Color("#8a7a52"), Color("#4e5e66"), Color("#9aa0a4")])
	st2.scale = Vector3(0.90, 0.86, 0.88) # 最矮最靠后
	var st3 := stall(Vector3(1.45, 0.12, -5.45), 0.05, "awn_mustard.png", "麵 館", Color(1.0, 0.78, 0.42),
		[Color("#d8cbb2"), Color("#a84e38"), Color("#7a8a4e"), Color("#c8a24a")])
	st3.scale = Vector3(1.02, 1.04, 1.30) # 进深最大
	# 三摊侧挂小灯/招牌高度错开, 强化层次
	for spec in [[Vector3(-4.55, 2.95, -4.35), Color(1.0, 0.5, 0.3)], [Vector3(-0.75, 2.15, -5.15), Color(0.5, 0.9, 0.85)], [Vector3(3.15, 2.6, -4.55), Color(1.0, 0.75, 0.4)]]:
		tube(self, spec[0] + Vector3(0, 0.55, 0), spec[0], 0.01, M(Color("#141210"), 0.9))
		sph(self, spec[0] + Vector3(0, -0.12, 0), 0.16, M(Color("#33190c"), 0.6, 0.0, spec[1], 2.6), Vector3(1, 0.85, 1))
		glow_bill(self, spec[0] + Vector3(0, -0.12, 0.05), 0.95, spec[1], 0.28)
	# 西侧摊列 (面朝东)
	stall(Vector3(-8.9, 0, -0.6), PI / 2.0 + 0.05, "awn_blue.png", "補 給", Color(1.0, 0.72, 0.30),
		[Color("#8a6a4a"), Color("#5e6a72"), Color("#a88a52"), Color("#6e5648")])
	stall(Vector3(-8.7, 0, 3.4), PI / 2.0 - 0.06, "awn_red.png", "酒 水", Color(1.0, 0.32, 0.72),
		[Color("#4e6a52"), Color("#8a4a3a"), Color("#c8b490"), Color("#5c6a7a")])
	build_clinic()
	# 竖霓虹牌: 左侧粉红 / 右侧青 (克制, 各一处)
	neon_vertical(Vector3(-9.6, 3.3, 1.2), PI / 2.0, "夜市", Color(1.0, 0.38, 0.52), true)
	neon_vertical(Vector3(9.9, 3.4, -5.6), 0.0, "義體", Color(0.35, 0.9, 0.95)) # 与诊所立面平行
	neon_vertical(Vector3(-4.4, 3.0, -6.7), 0.0, "旅館", Color(1.0, 0.55, 0.30))
	# 巷口: 北侧两楼之间暗巷 + 巷内一点冷光
	box(self, Vector3(-4.55, 1.6, -7.4), Vector3(1.5, 3.2, 2.6), M(Color("#0d0f13"), 1.0), Vector3.ZERO, false)
	glow_bill(self, Vector3(-4.55, 2.3, -6.3), 1.1, Color(0.4, 0.7, 0.95), 0.20)
	omni(self, Vector3(-4.55, 2.2, -6.2), Color(0.45, 0.7, 0.95), 0.5, 3.2)
	neon_label(self, "後巷 →", Vector3(-4.55, 3.15, -6.05), 0.30, Color(0.45, 0.85, 0.95))
	glow_bill_size(self, Vector3(-4.55, 3.15, -6.0), Vector2(1.6, 0.8), Color(0.45, 0.85, 0.95), 0.16)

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


# ---------- v0.7 扩图: 环形街区 (对标范例图) ----------
# 布局: 北排 武器店/當舖 (西北) + 旅館/酒吧 (东北), 中央夜市摊群围广场,
# 东侧 夜診所(现有)+義體維修, 西南废墟院落, 南前景屋顶群, 环路:
# 西街x-14.3 / 南街z8.8 / 东街x15 / 北街z-8.9 两端 + 中央广场连通成环。
# 招牌全繁体加粗霓虹, 平行篷布/立面; 压暗基调不变。

func _aabb_obstacle(center: Vector3, size: Vector3, rot_y: float) -> void:
	var sx := size.x
	var sz := size.z
	if absf(sin(rot_y)) > 0.7:
		sx = size.z
		sz = size.x
	add_obstacle(Rect2(center.x - sx * 0.5, center.z - sz * 0.5, sx, sz))

func street_lamp(pos: Vector3, rot_y: float) -> void:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = rot_y
	add_child(g)
	var pole := M(Color("#24262a"), 0.55, 0.6)
	cyl(g, Vector3(0, 1.9, 0), 0.045, 3.8, pole)
	cyl(g, Vector3(0, 0.18, 0), 0.14, 0.36, pole)
	tube(g, Vector3(0, 3.78, 0), Vector3(0, 3.95, 0.85), 0.03, pole)
	box(g, Vector3(0, 3.88, 0.95), Vector3(0.30, 0.10, 0.42), pole, Vector3.ZERO, false)
	sph(g, Vector3(0, 3.80, 0.95), 0.11, M(Color("#3a2a14"), 0.4, 0.0, Color(1.0, 0.66, 0.32), 3.0), Vector3(1, 0.8, 1))
	glow_bill(g, Vector3(0, 3.80, 0.95), 1.5, Color(1.0, 0.62, 0.30), 0.34)
	glow_flat(g, Vector3(0, 0.04, 0.95), Vector2(3.4, 3.4), Color(1.0, 0.60, 0.30), 0.20)

## 店面: 建筑体+橱窗暖光+条纹篷布+繁体霓虹牌(平行立面)+门+屋顶女儿墙/空调
func shop_front(pos: Vector3, rot_y: float, w: float, h: float, sign_text: String,
		sign_c: Color, awn_tex: String, kind: String, tint: Color) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = rot_y
	add_child(g)
	var depth := 3.4
	var wall := M(Color(tint.r * 0.92, tint.g * 0.92, tint.b * 0.92), 0.94, 0.0,
		Color(0, 0, 0), 0.0, "cc0_wall.jpg", Vector2(w / 3.4, h / 3.4))
	box(g, Vector3(0, h * 0.5, 0), Vector3(w, h, depth), wall)
	# 屋顶: 女儿墙四边 + 瓦楞屋面 + 空调箱/水箱/天线 (范例屋顶密度)
	var roof_m := M(Color(0.30, 0.30, 0.34), 0.92, 0.05, Color(0, 0, 0), 0.0, "cc0_roof.jpg", Vector2(w / 2.2, depth / 2.2))
	box(g, Vector3(0, h + 0.03, 0), Vector3(w - 0.2, 0.08, depth - 0.2), roof_m, Vector3.ZERO, false)
	var par := M(tint.darkened(0.5), 0.95)
	box(g, Vector3(0, h + 0.22, depth * 0.5 - 0.09), Vector3(w, 0.44, 0.18), par)
	box(g, Vector3(0, h + 0.22, -depth * 0.5 + 0.09), Vector3(w, 0.44, 0.18), par)
	box(g, Vector3(-w * 0.5 + 0.09, h + 0.22, 0), Vector3(0.18, 0.44, depth), par)
	box(g, Vector3(w * 0.5 - 0.09, h + 0.22, 0), Vector3(0.18, 0.44, depth), par)
	for i in range(3):
		var ax := -w * 0.32 + i * w * 0.30 + rng.randf_range(-0.2, 0.2)
		box(g, Vector3(ax, h + 0.32, rng.randf_range(-0.9, 0.6)), Vector3(0.72, 0.55, 0.72),
			M(Color("#5c5e5a"), 0.75, 0.35))
		box(g, Vector3(ax, h + 0.62, rng.randf_range(-0.9, 0.6)), Vector3(0.5, 0.06, 0.5),
			M(Color("#33352f"), 0.85), Vector3.ZERO, false)
	cyl(g, Vector3(w * 0.34, h + 0.55, -0.9), 0.5, 1.05, M(Color("#45423e"), 0.85, 0.3, Color(0, 0, 0), 0.0, "cc0_rust.jpg", Vector2(2, 1)))
	tube(g, Vector3(-w * 0.38, h, -1.1), Vector3(-w * 0.38, h + 1.6, -1.1), 0.02, M(Color("#1a1c20"), 0.6, 0.5))
	# 上层窗: 暖光为主 (范例窗光密度), 带框+空调外机
	var frame := M(Color("#26241f"), 0.8)
	var fy := 3.55
	while fy < h - 0.75:
		var cols := int(w / 1.3)
		for ci in range(cols):
			var wx := -w * 0.5 + 0.8 + ci * 1.3
			var roll := rng.randf()
			var wm: Material
			if roll < 0.42:
				wm = M(Color("#3a2812"), 0.4, 0.0, Color(1.0, 0.60, 0.28), rng.randf_range(0.55, 1.05))
			elif roll < 0.52:
				wm = M(Color("#14202a"), 0.4, 0.0, Color(0.45, 0.75, 0.85), 0.4)
			else:
				wm = M(Color("#11151c"), 0.35, 0.3)
			box(g, Vector3(wx, fy, depth * 0.5 + 0.03), Vector3(0.76, 1.02, 0.06), frame, Vector3.ZERO, false)
			box(g, Vector3(wx, fy, depth * 0.5 + 0.065), Vector3(0.64, 0.90, 0.03), wm, Vector3.ZERO, false)
			box(g, Vector3(wx, fy, depth * 0.5 + 0.085), Vector3(0.04, 0.90, 0.02), frame, Vector3.ZERO, false)
			if rng.randf() < 0.45:
				box(g, Vector3(wx + 0.52, fy - 0.70, depth * 0.5 + 0.20), Vector3(0.58, 0.44, 0.32),
					M(Color("#6e6c64"), 0.75, 0.3))
		fy += 1.85
	# 一层店面: 橱窗 (暖光内景+货架剪影) + 门 + 条纹篷布
	var shop_w := w - 1.5
	box(g, Vector3(-0.45, 1.35, depth * 0.5 + 0.02), Vector3(shop_w, 2.3, 0.08),
		M(Color("#3a2a18"), 0.6, 0.0, Color(1.0, 0.66, 0.34), 0.95), Vector3.ZERO, false)
	# 货架横杆 + 商品小盒剪影
	for lvl in range(3):
		var sy := 0.75 + lvl * 0.62
		box(g, Vector3(-0.45, sy, depth * 0.5 + 0.10), Vector3(shop_w - 0.3, 0.05, 0.16),
			M(Color("#241a12"), 0.85), Vector3.ZERO, false)
		for i in range(int(shop_w / 0.42)):
			if (i + lvl) % 4 == 3:
				continue
			var gc: Color = [Color("#8a6a42"), Color("#5e6a5a"), Color("#a84e38"), Color("#c8b490"), Color("#4e5e6e")][(i + lvl) % 5]
			box(g, Vector3(-0.45 - shop_w * 0.5 + 0.35 + i * 0.42, sy + 0.17, depth * 0.5 + 0.10),
				Vector3(0.26, 0.30, 0.14), M(gc, 0.8), Vector3.ZERO, false)
	if kind == "weapon":
		# 武器展示: 橱窗内长枪/刀剪影排
		for i in range(4):
			var wx2 := -1.55 + i * 0.72
			tube(g, Vector3(wx2, 0.75, depth * 0.5 + 0.16), Vector3(wx2 + 0.28, 2.05, depth * 0.5 + 0.16),
				0.028, M(Color("#14161a"), 0.45, 0.7))
			box(g, Vector3(wx2 + 0.30, 2.12, depth * 0.5 + 0.16), Vector3(0.05, 0.30, 0.03),
				M(Color("#9aa4ae"), 0.3, 0.85), Vector3(0, 0, -0.2), false)
	if kind == "cyber":
		# 维修台 + 机械臂 + 红工具柜 (范例義體維修)
		box(g, Vector3(-0.7, 0.55, depth * 0.5 + 0.85), Vector3(1.9, 0.12, 0.85),
			M(Color("#3c464e"), 0.45, 0.7))
		for lx in [-1.5, 0.1]:
			box(g, Vector3(lx, 0.27, depth * 0.5 + 0.85), Vector3(0.09, 0.55, 0.7), M(Color("#2a3036"), 0.6, 0.5))
		tube(g, Vector3(-1.25, 0.62, depth * 0.5 + 0.80), Vector3(-0.95, 1.35, depth * 0.5 + 0.80), 0.055,
			M(Color("#8a949e"), 0.3, 0.85))
		tube(g, Vector3(-0.95, 1.35, depth * 0.5 + 0.80), Vector3(-0.35, 1.05, depth * 0.5 + 0.80), 0.045,
			M(Color("#aab4be"), 0.3, 0.85))
		sph(g, Vector3(-0.95, 1.35, depth * 0.5 + 0.80), 0.10, M(Color("#39424c"), 0.4, 0.7))
		box(g, Vector3(1.35, 0.65, depth * 0.5 + 0.55), Vector3(0.62, 1.3, 0.5),
			M(Color("#7e2e28"), 0.55, 0.4, Color(0, 0, 0), 0.0, "cc0_rust.jpg", Vector2(1, 1)))
		for i in range(4):
			box(g, Vector3(1.35, 0.32 + i * 0.30, depth * 0.5 + 0.81), Vector3(0.5, 0.035, 0.02),
				M(Color("#c8ccd0"), 0.4, 0.7), Vector3.ZERO, false)
	# 橱窗框竖杆 + 脏玻璃
	for fx in [-0.45 - shop_w * 0.5, -0.45, -0.45 + shop_w * 0.5]:
		box(g, Vector3(fx, 1.35, depth * 0.5 + 0.14), Vector3(0.07, 2.34, 0.07), frame, Vector3.ZERO, false)
	var glass := M(Color(0.75, 0.88, 0.86), 0.22, 0.1, Color(0, 0, 0), 0.0, "cc0_frosted.jpg", Vector2(2, 1), 0.32)
	glass.render_priority = 3
	quad(g, Vector3(-0.45, 1.35, depth * 0.5 + 0.13), Vector2(shop_w, 2.3), glass)
	# 门 (右侧) + 门灯
	box(g, Vector3(w * 0.5 - 0.62, 1.18, depth * 0.5 + 0.05), Vector3(0.95, 2.36, 0.09),
		M(Color("#2e2620"), 0.65, 0.3), Vector3.ZERO, false)
	box(g, Vector3(w * 0.5 - 0.62, 1.72, depth * 0.5 + 0.11), Vector3(0.6, 0.85, 0.03),
		M(Color("#3a2c16"), 0.4, 0.0, Color(1.0, 0.72, 0.40), 0.8), Vector3.ZERO, false)
	sph(g, Vector3(w * 0.5 - 0.62, 2.62, depth * 0.5 + 0.22), 0.07,
		M(Color("#3a2a14"), 0.4, 0.0, Color(1.0, 0.68, 0.34), 2.6))
	# 条纹篷布 (斜, 与立面平行) + 垂边
	var awn := box(g, Vector3(-0.3, 2.78, depth * 0.5 + 0.62), Vector3(w - 0.7, 0.06, 1.45),
		M(Color(0.92, 0.88, 0.84), 0.92, 0.0, Color(0, 0, 0), 0.0, awn_tex, Vector2(3.2, 1)), Vector3(0.34, 0, 0))
	awn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	box(g, Vector3(-0.3, 2.50, depth * 0.5 + 1.28), Vector3(w - 0.7, 0.30, 0.04),
		M(Color(0.88, 0.84, 0.80), 0.92, 0.0, Color(0, 0, 0), 0.0, awn_tex, Vector2(3.2, 0.4)), Vector3(0.08, 0, 0), false)
	# 繁体霓虹招牌: 立篷布上方/屋檐, 平行立面 (yaw=0 本地)
	neon_sign(g, sign_text, Vector3(-0.3, 3.68, depth * 0.5 + 0.55), 0.72, sign_c, kind == "bar")
	glow_flat(g, Vector3(0, 0.04, depth * 0.5 + 1.1), Vector2(w + 0.6, 2.8), sign_c, 0.13)
	omni(g, Vector3(0, 2.1, depth * 0.5 + 1.1), Color(1.0, 0.68, 0.38), 1.95, 7.5)
	_aabb_obstacle(pos, Vector3(w, h, depth), rot_y)
	return g

## 前景屋顶群 (南, 压暗层次; 可淡化遮挡)
func foreground_roof(pos: Vector3, w: float, h: float, tint: Color) -> void:
	var g := Node3D.new()
	g.position = pos
	g.set_meta("no_batch", true)
	add_child(g)
	var body_m := M(Color(tint.r * 0.80, tint.g * 0.80, tint.b * 0.86), 0.96, 0.0,
		Color(0, 0, 0), 0.0, "cc0_wall.jpg", Vector2(w / 3.4, h / 3.4))
	var roof_m := M(Color(0.36, 0.37, 0.42), 0.95, 0.0, Color(0, 0, 0), 0.0, "cc0_roof.jpg", Vector2(w / 2.4, 1.8))
	var win_m := M(Color("#3a2812"), 0.4, 0.0, Color(1.0, 0.60, 0.28), 0.85)
	var dark_m := M(Color("#10141c"), 0.5, 0.2)
	box(g, Vector3(0, h * 0.5, 0), Vector3(w, h, 4.2), body_m)
	box(g, Vector3(0, h + 0.04, 0), Vector3(w - 0.25, 0.09, 3.95), roof_m, Vector3.ZERO, false)
	var par := M(tint.darkened(0.62), 0.96)
	box(g, Vector3(0, h + 0.24, -2.01), Vector3(w, 0.48, 0.18), par)
	box(g, Vector3(-w * 0.5 + 0.09, h + 0.24, 0), Vector3(0.18, 0.48, 4.2), par)
	box(g, Vector3(w * 0.5 - 0.09, h + 0.24, 0), Vector3(0.18, 0.48, 4.2), par)
	for i in range(3):
		box(g, Vector3(-w * 0.3 + i * w * 0.28, h + 0.34, rng.randf_range(-1.1, 0.9)),
			Vector3(0.8, 0.6, 0.8), dark_m)
	# 北立面暖窗 (朝街)
	for fy in [1.9, 3.7]:
		if fy > h - 0.6:
			continue
		for ci in range(int(w / 1.45)):
			var wx := -w * 0.5 + 0.9 + ci * 1.45
			box(g, Vector3(wx, fy, -2.13), Vector3(0.68, 0.95, 0.05),
				win_m if rng.randf() < 0.5 else dark_m, Vector3.ZERO, false)
	register_occluder(g, Rect2(pos.x - w * 0.5, pos.z - 2.1, w, 4.2), "south")
	add_obstacle(Rect2(pos.x - w * 0.5, pos.z - 2.1, w, 4.2))

func register_occluder(g: Node3D, rect: Rect2, mode: String) -> void:
	var mats: Array = []
	var stack: Array = [g]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var mat := mi.get_surface_override_material(0)
			if mat == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
				mat = mi.mesh.surface_get_material(0)
			if mat is StandardMaterial3D:
				var dm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				dm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED # 淡化时不挡身后角色
				dm.render_priority = 2
				mi.set_surface_override_material(0, dm)
				mats.append({"mat": dm, "alpha": dm.albedo_color.a})
	occluders.append({"node": g, "mats": mats, "rect": rect, "mode": mode, "fade": 1.0})

func update_occluders(delta: float) -> void:
	if hero_e.is_empty():
		return
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	# 相机在东南45°: 深度轴 d=x+z (越大越靠相机), 横向带 b=x-z。
	# 任一建筑只要位于主角东南侧(d更大)且横向带与主角重叠, 就会挡住主角
	# (正交投影与距离无关), 故全部前景楼体统一判定, 不只南排/东侧。
	var hero_d := hp.x + hp.z
	var hero_b := hp.x - hp.z
	for o in occluders:
		var rect: Rect2 = o["rect"]
		var d_lo := rect.position.x + rect.position.y
		var d_hi := rect.end.x + rect.end.y
		var b_lo := rect.position.x - rect.end.y
		var b_hi := rect.end.x - rect.position.y
		var hide: bool = d_hi > hero_d + 0.4 and d_lo < hero_d + 26.0 \
			and hero_b > b_lo - 1.1 and hero_b < b_hi + 1.1 \
			and not rect.grow(0.2).has_point(Vector2(hp.x, hp.z))
		var target := 0.13 if hide else 1.0
		o["fade"] = target if shot_mode != "" else lerpf(float(o["fade"]), target, clampf(delta * 7.0, 0, 1))
		for e in o["mats"]:
			var m: StandardMaterial3D = e["mat"]
			m.albedo_color.a = float(e["alpha"]) * float(o["fade"])

func build_district_v07() -> void:
	# ---- 地面扩展 + 环路 ----
	var gnd := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(56, 40)
	pm.material = M(Color(0.58, 0.55, 0.52), 0.95, 0.0, Color(0, 0, 0), 0.0, "cc0_asphalt.jpg", Vector2(14, 10))
	gnd.mesh = pm
	gnd.position = Vector3(0.3, -0.03, 0.5)
	add_child(gnd)
	var road_m := M(Color(0.62, 0.60, 0.58), 0.9, 0.02, Color(0, 0, 0), 0.0, "cc0_asphalt.jpg", Vector2(10, 2))
	var walk_m := M(Color(0.68, 0.65, 0.60), 0.95, 0.0, Color(0, 0, 0), 0.0, "slabs.png", Vector2(8, 1.2))
	# 北街/南街/西街/东街路面 + 人行道
	box(self, Vector3(-14.8, 0.012, -8.85), Vector3(13.5, 0.025, 2.6), road_m, Vector3.ZERO, false)
	box(self, Vector3(15.6, 0.012, -8.85), Vector3(11.5, 0.025, 2.6), road_m, Vector3.ZERO, false)
	box(self, Vector3(0.3, 0.012, 8.85), Vector3(37.0, 0.025, 2.7), road_m, Vector3.ZERO, false)
	box(self, Vector3(-14.35, 0.012, 0.2), Vector3(2.7, 0.025, 19.5), road_m, Vector3.ZERO, false)
	box(self, Vector3(15.0, 0.012, 0.2), Vector3(2.7, 0.025, 19.5), road_m, Vector3.ZERO, false)
	box(self, Vector3(-14.8, 0.05, -7.35), Vector3(13.5, 0.10, 0.5), walk_m, Vector3.ZERO, false)
	box(self, Vector3(15.6, 0.05, -7.35), Vector3(11.5, 0.10, 0.5), walk_m, Vector3.ZERO, false)
	box(self, Vector3(0.3, 0.05, 7.35), Vector3(37.0, 0.10, 0.5), walk_m, Vector3.ZERO, false)
	# 路面标线: 中央虚线 + 斑马线 + 井盖
	var line_m := M(Color(0.72, 0.68, 0.52), 0.9)
	for i in range(16):
		box(self, Vector3(-17.5 + i * 2.3, 0.03, 8.85), Vector3(1.1, 0.012, 0.14), line_m, Vector3.ZERO, false)
	for i in range(8):
		box(self, Vector3(-14.35, 0.03, -7.5 + i * 2.3), Vector3(0.14, 0.012, 1.1), line_m, Vector3.ZERO, false)
		box(self, Vector3(15.0, 0.03, -7.5 + i * 2.3), Vector3(0.14, 0.012, 1.1), line_m, Vector3.ZERO, false)
	for i in range(5):
		box(self, Vector3(13.9 + i * 0.55, 0.03, 6.6), Vector3(0.34, 0.012, 1.6), line_m, Vector3.ZERO, false)
		box(self, Vector3(-15.5 + i * 0.55, 0.03, -6.4), Vector3(0.34, 0.012, 1.6), line_m, Vector3.ZERO, false)
	var iron := M(Color("#26282c"), 0.6, 0.5)
	for mp in [Vector3(-14.3, 0, -4.5), Vector3(15.0, 0, 3.5), Vector3(-6.0, 0, 8.8), Vector3(8.0, 0, 8.8), Vector3(17.5, 0, -8.8)]:
		cyl(self, mp + Vector3(0, 0.028, 0), 0.42, 0.03, iron)
		cyl(self, mp + Vector3(0, 0.045, 0), 0.33, 0.012, M(Color("#33363c"), 0.55, 0.55))
	# ---- 北排店铺 ----
	shop_front(Vector3(-17.6, 0, -11.7), 0.0, 5.0, 6.4, "武器店", Color(1.0, 0.30, 0.26), "awn_red.png", "weapon", Color(0.50, 0.44, 0.42))
	shop_front(Vector3(-12.6, 0, -11.7), 0.0, 4.4, 7.4, "當舖", Color(1.0, 0.78, 0.30), "awn_mustard.png", "pawn", Color(0.48, 0.46, 0.40))
	shop_front(Vector3(12.9, 0, -11.9), 0.0, 5.0, 8.2, "旅館", Color(0.40, 0.92, 0.90), "awn_teal.png", "hotel", Color(0.44, 0.46, 0.52))
	var bar := shop_front(Vector3(18.3, 0, -11.9), 0.0, 5.4, 6.8, "酒吧", Color(1.0, 0.36, 0.30), "awn_red.png", "bar", Color(0.52, 0.42, 0.38))
	# 北排高杆繁体招牌 (全景/远处可读, 平行立面朝南)
	for spec in [[-17.6, "武器店", Color(1.0, 0.30, 0.26)], [-12.6, "當舖", Color(1.0, 0.78, 0.30)],
			[12.9, "旅館", Color(0.40, 0.92, 0.90)], [18.3, "酒吧", Color(1.0, 0.36, 0.30)]]:
		var px: float = spec[0]
		cyl(self, Vector3(px - 1.9, 3.6, -9.55), 0.045, 7.2, M(Color(0.16, 0.17, 0.19), 0.6, 0.5))
		box(self, Vector3(px, 7.35, -9.58), Vector3(3.6, 1.05, 0.10), M(Color(0.10, 0.11, 0.13), 0.85), Vector3.ZERO, false)
		neon_label(self, str(spec[1]), Vector3(px, 7.35, -9.50), 0.78, spec[2])
	# 酒吧露天圆桌椅 + 串灯
	for tp in [Vector3(16.9, 0, -8.55), Vector3(18.5, 0, -8.35), Vector3(19.9, 0, -8.6)]:
		cyl(self, tp + Vector3(0, 0.74, 0), 0.55, 0.06, M(Color("#6a5138"), 0.8))
		cyl(self, tp + Vector3(0, 0.37, 0), 0.06, 0.74, M(Color("#33302c"), 0.6, 0.5))
		sph(self, tp + Vector3(0.1, 0.86, 0.05), 0.07, M(Color("#3a2a14"), 0.4, 0.0, Color(1.0, 0.66, 0.32), 2.2))
		for a in [0.5, 2.6, 4.7]:
			cyl(self, tp + Vector3(sin(a) * 0.85, 0.24, cos(a) * 0.85), 0.19, 0.48, M(Color("#5c4632"), 0.9))
		add_obstacle(Rect2(tp.x - 0.6, tp.z - 0.6, 1.2, 1.2))
		glow_flat(self, tp + Vector3(0, 0.04, 0), Vector2(2.2, 2.2), Color(1.0, 0.62, 0.32), 0.16)
	# ---- 东侧義體維修 (朝西) ----
	# 朝南立面 (相机东南向, 朝西立面会被建筑自身遮挡成镜像)
	var cyber_g := shop_front(Vector3(18.2, 0, -3.6), 0.0, 5.6, 5.6, "義體維修", Color(0.35, 0.95, 0.92), "awn_teal.png", "cyber", Color(0.40, 0.46, 0.50))
	cyber_g.set_meta("no_batch", true) # v0.9 前景遮挡淡化 (东侧建筑挡主角时)
	register_occluder(cyber_g, Rect2(15.4, -5.3, 5.6, 3.4), "east")
	neon_vertical(Vector3(15.55, 3.6, -1.55), 0.0, "義體", Color(0.35, 0.92, 0.95), true)
	# 義體維修高杆招牌 (东街远处可读)
	cyl(self, Vector3(15.9, 3.6, -1.55), 0.045, 7.2, M(Color(0.16, 0.17, 0.19), 0.6, 0.5))
	box(self, Vector3(18.2, 7.35, -1.58), Vector3(4.4, 1.05, 0.10), M(Color(0.10, 0.11, 0.13), 0.85), Vector3.ZERO, false)
	neon_label(self, "義體維修", Vector3(18.2, 7.35, -1.50), 0.78, Color(0.35, 0.95, 0.92))
	# 东侧卷帘门仓库 (范例右中红光卷帘)
	var wh := Node3D.new()
	wh.set_meta("no_batch", true)
	wh.position = Vector3(19.4, 0, 5.2)
	wh.rotation.y = 0.0
	add_child(wh)
	box(wh, Vector3(0, 2.2, 0), Vector3(5.6, 4.4, 3.2), M(Color(0.34, 0.36, 0.40), 0.94, 0.0, Color(0, 0, 0), 0.0, "cc0_concrete.jpg", Vector2(1.8, 1.4)))
	box(wh, Vector3(0, 1.55, 1.63), Vector3(3.4, 3.1, 0.07), M(Color(0.62, 0.58, 0.56), 0.6, 0.45, Color(0.55, 0.10, 0.08), 0.35, "shutter.png", Vector2(1.6, 1.4)), Vector3.ZERO, false)
	box(wh, Vector3(0, 4.55, 0), Vector3(5.6, 0.3, 3.2), M(Color("#22242a"), 0.95))
	glow_flat(wh, Vector3(0, 0.04, 2.4), Vector2(4.2, 2.6), Color(0.95, 0.28, 0.22), 0.15)
	omni(wh, Vector3(0, 2.6, 2.2), Color(0.95, 0.32, 0.26), 0.8, 5.0)
	_aabb_obstacle(Vector3(19.4, 0, 5.2), Vector3(5.6, 4.4, 3.2), 0.0)
	register_occluder(wh, Rect2(16.6, 3.6, 5.6, 3.2), "east")
	# ---- 中央摊群补齐: 飲料/雜貨 (圍小廣場) ----
	stall(Vector3(-6.9, 0, 4.9), PI + 0.06, "awn_blue.png", "飲 料", Color(0.95, 0.42, 0.72),
		[Color("#7ab8c8"), Color("#c86a8a"), Color("#8ac87a"), Color("#d8cbb2")])
	add_obstacle(Rect2(-8.5, 3.8, 3.2, 2.2))
	stall(Vector3(8.8, 0, 3.1), -PI / 2.0 - 0.05, "awn_mustard.png", "雜 貨", Color(0.55, 0.95, 0.80),
		[Color("#8a7a52"), Color("#5e6a72"), Color("#a88a52"), Color("#6e8a6a")])
	add_obstacle(Rect2(7.7, 1.5, 2.2, 3.2))
	stall(Vector3(3.9, 0, 5.4), PI - 0.04, "awn_red.png", "串 燒", Color(1.0, 0.55, 0.35),
		[Color("#a85a3c"), Color("#c8a24a"), Color("#7a8a4e"), Color("#b8b0a0")])
	add_obstacle(Rect2(2.3, 4.3, 3.2, 2.2))
	# 广场中央伞桌已有; 加长椅/花箱
	for bp in [Vector3(-1.8, 0, 2.6), Vector3(2.2, 0, 2.9)]:
		box(self, bp + Vector3(0, 0.45, 0), Vector3(1.9, 0.09, 0.5), M(Color("#5c4632"), 0.9))
		box(self, bp + Vector3(-0.8, 0.22, 0), Vector3(0.09, 0.45, 0.45), M(Color("#33302c"), 0.7, 0.4))
		box(self, bp + Vector3(0.8, 0.22, 0), Vector3(0.09, 0.45, 0.45), M(Color("#33302c"), 0.7, 0.4))
		add_obstacle(Rect2(bp.x - 1.0, bp.z - 0.3, 2.0, 0.6))
	# ---- 西南废墟院落 ----
	build_ruins()
	# ---- 南前景屋顶群 + 北/西背景楼群 (密度) ----
	foreground_roof(Vector3(-16.5, 0, 14.6), 7.5, 4.2, Color(0.46, 0.44, 0.50))
	foreground_roof(Vector3(-8.2, 0, 15.0), 8.0, 5.0, Color(0.50, 0.46, 0.44))
	foreground_roof(Vector3(0.2, 0, 14.7), 7.6, 3.9, Color(0.44, 0.46, 0.52))
	foreground_roof(Vector3(8.4, 0, 15.1), 8.2, 5.3, Color(0.52, 0.47, 0.42))
	foreground_roof(Vector3(16.8, 0, 14.6), 7.8, 4.5, Color(0.45, 0.45, 0.50))
	building(Vector3(-17.5, 0, -16.2), Vector3(7.0, 10.5, 3.6), 0.0, Color(0.40, 0.42, 0.48), 5)
	building(Vector3(-9.5, 0, -16.6), Vector3(7.6, 12.0, 3.6), 0.0, Color(0.38, 0.40, 0.46), 5)
	building(Vector3(0.5, 0, -16.4), Vector3(8.4, 11.0, 3.6), 0.0, Color(0.42, 0.42, 0.46), 5)
	building(Vector3(10.5, 0, -16.8), Vector3(7.4, 13.0, 3.6), 0.0, Color(0.39, 0.41, 0.47), 6)
	building(Vector3(19.0, 0, -16.2), Vector3(7.0, 10.0, 3.6), 0.0, Color(0.41, 0.43, 0.48), 5)
	building(Vector3(-22.6, 0, -6.0), Vector3(7.2, 9.5, 3.6), PI / 2.0, Color(0.43, 0.42, 0.46), 4)
	building(Vector3(-22.8, 0, 2.5), Vector3(7.6, 8.0, 3.6), PI / 2.0, Color(0.45, 0.43, 0.44), 4)
	building(Vector3(23.2, 0, -7.5), Vector3(7.0, 11.5, 3.6), -PI / 2.0, Color(0.40, 0.42, 0.48), 5)
	building(Vector3(23.4, 0, 5.5), Vector3(7.4, 9.0, 3.6), -PI / 2.0, Color(0.43, 0.43, 0.46), 4)
	# v0.9 背景楼群碰撞足迹 (边界打开后不可穿楼; 出口走廊在其外侧)
	for bg in [[-17.5, -16.2, 7.0, 3.6], [-9.5, -16.6, 7.6, 3.6], [0.5, -16.4, 8.4, 3.6],
			[10.5, -16.8, 7.4, 3.6], [19.0, -16.2, 7.0, 3.6],
			[-22.6, -6.0, 3.6, 7.2], [-22.8, 2.5, 3.6, 7.6],
			[23.2, -7.5, 3.6, 7.0], [23.4, 5.5, 3.6, 7.4]]:
		add_obstacle(Rect2(bg[0] - bg[2] * 0.5, bg[1] - bg[3] * 0.5, bg[2], bg[3]))
	# 墙面海报/涂鸦补密度 (新街墙面)
	for spec in [[Vector3(-15.2, 1.5, -9.94), 0.0], [Vector3(11.2, 1.5, -10.14), 0.0],
			[Vector3(-13.05, 1.5, -1.0), PI / 2.0], [Vector3(17.05, 1.5, -5.6), -PI / 2.0]]:
		quad(self, spec[0], Vector2(1.15, 1.65),
			M(Color(0.58, 0.57, 0.54), 0.95, 0.0, Color(0, 0, 0), 0.0,
				["poster_a.png", "poster_b.png", "poster_c.png", "graffiti.png"][rng.randi_range(0, 3)]),
			Vector3(0, spec[1], rng.randf_range(-0.03, 0.03)))
	# ---- 路灯沿环路 + 串灯 ----
	for lp in [[Vector3(-19.2, 0, -7.6), 0.0], [Vector3(-10.6, 0, -7.6), 0.0],
			[Vector3(10.8, 0, -7.6), 0.0], [Vector3(20.6, 0, -7.6), 0.0],
			[Vector3(-13.1, 0, -5.2), PI / 2.0], [Vector3(-13.1, 0, 1.8), PI / 2.0],
			[Vector3(16.2, 0, -6.2), -PI / 2.0], [Vector3(16.2, 0, 5.8), -PI / 2.0],
			[Vector3(-11.0, 0, 7.6), PI], [Vector3(-3.0, 0, 7.6), PI],
			[Vector3(5.0, 0, 7.6), PI], [Vector3(12.6, 0, 7.6), PI]]:
		street_lamp(lp[0], lp[1])
	wire(Vector3(-17.6, 5.2, -9.6), Vector3(-12.6, 5.6, -9.6), 0.55, true)
	wire(Vector3(12.9, 5.4, -9.8), Vector3(18.3, 5.2, -9.8), 0.55, true)
	wire(Vector3(-14.3, 4.6, -6.5), Vector3(-8.9, 4.2, -3.0), 0.7, true)
	wire(Vector3(15.0, 4.6, 6.5), Vector3(9.5, 4.2, 4.2), 0.7, true)
	wire(Vector3(-6.9, 4.0, 4.2), Vector3(3.9, 4.0, 4.7), 0.8, true)
	# 道具密度: 箱堆/桶沿新街
	crate_stack(Vector3(-19.6, 0, -8.2), 0.2, 4)
	crate_stack(Vector3(20.7, 0, -9.0), -0.3, 5)
	crate_stack(Vector3(16.6, 0, 6.9), 0.5, 3)
	crate_stack(Vector3(-12.2, 0, 7.0), 0.1, 4)
	barrel(Vector3(-10.2, 0, -8.3), Color(0.55, 0.5, 0.45))
	barrel(Vector3(14.0, 0, -8.2), Color(0.5, 0.58, 0.52))
	barrel(Vector3(-13.0, 0, 6.2), Color(0.6, 0.52, 0.44))
	barrel(Vector3(6.8, 0, 7.1), Color(0.52, 0.56, 0.6))
	# ---- 交互点 ----
	interact_points = [
		{"id": "weapon", "name": "武器店", "pos": Vector3(-17.6, 0, -8.9)},
		{"id": "pawn", "name": "当铺", "pos": Vector3(-12.6, 0, -8.9)},
		{"id": "hotel", "name": "旅馆", "pos": Vector3(12.9, 0, -9.1)},
		{"id": "bar", "name": "酒吧", "pos": Vector3(18.3, 0, -7.55)},
		{"id": "cyber", "name": "义体维修", "pos": Vector3(18.2, 0, -0.75)},
	]
	for ip in interact_points:
		var pp: Vector3 = ip["pos"]
		# 地面光圈标记可交互
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.55
		tm.outer_radius = 0.63
		tm.rings = 36
		tm.material = M(Color("#0b2a28"), 0.4, 0.0, Color(0.35, 0.92, 0.86), 1.8)
		ring.mesh = tm
		ring.position = pp + Vector3(0, 0.05, 0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		label3d(self, ip["name"], pp + Vector3(0, 2.55, 0), 0.34, Color(0.75, 0.98, 0.95), 0.0, true, 8)


## v0.9 双出口街口 + 暗巷微光: 只用现有光晕/标签标通路, 不做新美术
func build_exits() -> void:
	for spec in [[EXIT_POINTS[0], "西街口"], [EXIT_POINTS[1], "东街口"]]:
		var ep: Vector3 = spec[0]
		glow_flat(self, ep + Vector3(0, 0.04, 0), Vector2(4.6, 3.4), Color(0.45, 0.75, 0.85), 0.14)
		label3d(self, spec[1], ep + Vector3(0, 2.6, 0), 0.36, Color(0.72, 0.92, 0.96), 0.0, true, 8)
		omni(self, ep + Vector3(0, 2.4, 0), Color(0.55, 0.78, 0.92), 0.75, 6.0)
	# 暗巷地面微弱照明: 废墟南巷/西北窄巷/东北窄巷/西街南段, 看清通路不提亮全局
	for ap in [Vector3(-18.0, 0, 11.1), Vector3(-15.6, 0, 10.9), Vector3(-11.6, 0, -6.25),
			Vector3(13.6, 0, -6.3), Vector3(-14.3, 0, 10.2), Vector3(15.0, 0, 10.2),
			Vector3(-21.8, 0, 9.6), Vector3(22.6, 0, 8.85)]:
		glow_flat(self, ap + Vector3(0, 0.035, 0), Vector2(3.2, 2.6), Color(1.0, 0.70, 0.42), 0.13)
		omni(self, ap + Vector3(0, 2.0, 0), Color(1.0, 0.70, 0.42), 0.55, 4.5)

func build_ruins() -> void:
	# 西南废墟院落 x[-20.2,-15.4] z[2.6,9.9], 东墙开门 z[5.7,7.1]
	var conc := M(Color(0.78, 0.75, 0.70), 0.97, 0.0, Color(0, 0, 0), 0.0, "cc0_concrete.jpg", Vector2(2.2, 1))
	var conc_d := M(Color(0.60, 0.58, 0.54), 0.97, 0.0, Color(0, 0, 0), 0.0, "cc0_concrete.jpg", Vector2(1.6, 1))
	# 院内地面: 碎混凝土+土
	box(self, Vector3(-17.8, 0.015, 6.25), Vector3(4.9, 0.03, 7.4),
		M(Color(0.66, 0.63, 0.58), 0.98, 0.0, Color(0, 0, 0), 0.0, "cc0_concrete.jpg", Vector2(3, 4)), Vector3.ZERO, false)
	# 围墙 (分段高低+破口) 四边
	var walls := [
		[Vector3(-17.8, 0.55, 2.7), Vector3(4.9, 1.1, 0.28)],
		[Vector3(-17.8, 0.48, 9.85), Vector3(4.9, 0.96, 0.28)],
		[Vector3(-20.15, 0.6, 6.25), Vector3(0.28, 1.2, 7.4)],
		[Vector3(-15.45, 0.55, 4.15), Vector3(0.28, 1.1, 3.1)],
		[Vector3(-15.45, 0.5, 8.5), Vector3(0.28, 1.0, 2.8)],
	]
	for wspec in walls:
		box(self, wspec[0], wspec[1], conc)
		# 墙头碎砖
		var top_y: float = wspec[0].y + wspec[1].y * 0.5
		for i in range(int(maxf(wspec[1].x, wspec[1].z) / 0.55)):
			if rng.randf() < 0.35:
				continue
			var t := -0.45 + 0.9 * float(i) / maxf(maxf(wspec[1].x, wspec[1].z) / 0.55, 1.0)
			var bp: Vector3 = wspec[0] + Vector3(t * wspec[1].x, 0, t * wspec[1].z)
			box(self, Vector3(bp.x, top_y + 0.07, bp.z), Vector3(0.34, 0.15, 0.30), conc_d,
				Vector3(0, rng.randf_range(-0.2, 0.2), 0), false)
		add_obstacle(Rect2(wspec[0].x - wspec[1].x * 0.5, wspec[0].z - wspec[1].z * 0.5, wspec[1].x, wspec[1].z))
	# 门柱+歪铁门
	box(self, Vector3(-15.45, 0.85, 5.62), Vector3(0.36, 1.7, 0.36), conc_d)
	box(self, Vector3(-15.45, 0.85, 7.18), Vector3(0.36, 1.7, 0.36), conc_d)
	box(self, Vector3(-15.85, 0.62, 7.55), Vector3(0.05, 1.24, 1.15),
		M(Color(0.45, 0.42, 0.40), 0.6, 0.5, Color(0, 0, 0), 0.0, "cc0_rust.jpg", Vector2(1, 1)), Vector3(0, 0.55, 0.06))
	# 废墟建筑 (西北角): 残墙/窗洞/塌顶梁/内暖光
	var rb := Node3D.new()
	rb.position = Vector3(-18.7, 0, 4.35)
	add_child(rb)
	box(rb, Vector3(0, 1.55, -1.45), Vector3(2.9, 3.1, 0.3), conc) # 北墙
	box(rb, Vector3(-1.35, 1.35, 0), Vector3(0.3, 2.7, 3.1), conc) # 西墙
	box(rb, Vector3(1.35, 0.95, -0.7), Vector3(0.3, 1.9, 1.7), conc_d) # 东残墙
	box(rb, Vector3(-0.85, 1.15, 1.45), Vector3(1.3, 2.3, 0.3), conc) # 南墙左
	box(rb, Vector3(1.05, 0.55, 1.45), Vector3(0.9, 1.1, 0.3), conc_d) # 南墙右残
	# 窗洞 (暗框+一扇透暖光)
	box(rb, Vector3(-0.6, 1.85, -1.28), Vector3(0.72, 0.95, 0.06), M(Color("#14100c"), 0.9), Vector3.ZERO, false)
	box(rb, Vector3(0.65, 1.85, -1.28), Vector3(0.72, 0.95, 0.06),
		M(Color("#3a2812"), 0.5, 0.0, Color(1.0, 0.62, 0.30), 0.9), Vector3.ZERO, false)
	# 塌顶: 斜梁+残板
	for i in range(4):
		tube(rb, Vector3(-1.3 + i * 0.85, 3.15, -1.45), Vector3(-1.15 + i * 0.85, 2.45, 1.35),
			0.055, M(Color("#3a332c"), 0.9))
	box(rb, Vector3(-0.5, 3.02, -0.55), Vector3(1.7, 0.07, 1.5),
		M(Color(0.36, 0.35, 0.36), 0.9, 0.1, Color(0, 0, 0), 0.0, "cc0_roof.jpg", Vector2(1.4, 1.2)), Vector3(0.22, 0, 0.05))
	omni(rb, Vector3(0.2, 1.5, 0.3), Color(1.0, 0.64, 0.34), 0.85, 4.2)
	sph(rb, Vector3(0.2, 1.25, 0.3), 0.09, M(Color("#3a2a14"), 0.4, 0.0, Color(1.0, 0.66, 0.32), 2.6))
	add_obstacle(Rect2(-20.2, 2.75, 3.0, 0.35))
	add_obstacle(Rect2(-20.2, 2.9, 0.35, 3.1))
	add_obstacle(Rect2(-17.55, 3.5, 0.35, 1.8))
	add_obstacle(Rect2(-19.65, 5.65, 1.35, 0.35))
	add_obstacle(Rect2(-17.75, 5.65, 0.95, 0.35))
	# 瓦砾堆/碎砖/野草/木箱
	for i in range(26):
		var rp := Vector3(rng.randf_range(-19.9, -15.9), 0.07, rng.randf_range(3.1, 9.5))
		box(self, rp, Vector3(rng.randf_range(0.18, 0.5), rng.randf_range(0.08, 0.22), rng.randf_range(0.18, 0.45)),
			conc_d if i % 2 == 0 else M(Color("#6a6055"), 0.97),
			Vector3(rng.randf_range(-0.15, 0.15), rng.randf_range(0, PI), rng.randf_range(-0.15, 0.15)), false)
	for i in range(14):
		var gp := Vector3(rng.randf_range(-19.8, -15.8), 0.16, rng.randf_range(3.0, 9.6))
		cyl(self, gp, 0.10, 0.34, M(Color("#3d4a34"), 0.95), Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2)), 0.015)
	crate_stack(Vector3(-16.3, 0, 9.1), 0.4, 3)
	barrel(Vector3(-19.5, 0, 8.6), Color(0.5, 0.45, 0.4))
	street_lamp(Vector3(-14.7, 0, 5.2), PI / 2.0)
	omni(self, Vector3(-17.8, 2.6, 7.2), Color(1.0, 0.66, 0.36), 1.5, 7.0)
	glow_flat(self, Vector3(-17.8, 0.05, 7.2), Vector2(5.0, 5.0), Color(1.0, 0.62, 0.32), 0.16)
	label3d(self, "废墟院落", Vector3(-17.8, 2.7, 6.4), 0.36, Color(0.92, 0.82, 0.66), 0.0, true, 8)

# ---------- v0.10 灰盒重布: 70x45m 宽街街区 ----------
# 平面: 外环主街净宽7 (北/南/西/东), 内支路净宽4.5-5 (中央十字+东西南北内环),
# 中央广场14x12 + 西北/东南/东北广场11x11 + 西南废墟院落11x11。
# 建筑/摊位复用现有美术件重新布置, 杂物贴边不占通路净宽, 店铺入口面通路。
func _foot_rect(pos: Vector3, w: float, d: float, rot_y: float) -> Rect2:
	var sx := w
	var sz := d
	if absf(sin(rot_y)) > 0.7:
		sx = d
		sz = w
	return Rect2(pos.x - sx * 0.5, pos.z - sz * 0.5, sx, sz)

func _mark_occluder(g: Node3D, rect: Rect2) -> void:
	g.set_meta("no_batch", true)
	register_occluder(g, rect, "any")

## 灰盒楼体: 体块+屋顶+女儿墙+窗光带 (少网格, 前景可整栋淡化)
func greybox_block(pos: Vector3, rot_y: float, w: float, d: float, h: float,
		tint: Color, occluder := true) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = rot_y
	add_child(g)
	var wall := M(Color(tint.r * 0.90, tint.g * 0.90, tint.b * 0.94), 0.94, 0.0,
		Color(0, 0, 0), 0.0, "cc0_wall.jpg", Vector2(w / 3.4, h / 3.4))
	box(g, Vector3(0, h * 0.5, 0), Vector3(w, h, d), wall)
	box(g, Vector3(0, h + 0.05, 0), Vector3(w - 0.2, 0.1, d - 0.2),
		M(Color(0.32, 0.33, 0.38), 0.95, 0.0, Color(0, 0, 0), 0.0, "cc0_roof.jpg", Vector2(w / 2.4, d / 2.4)), Vector3.ZERO, false)
	var par := M(tint.darkened(0.55), 0.96)
	box(g, Vector3(0, h + 0.24, d * 0.5 - 0.09), Vector3(w, 0.48, 0.18), par)
	box(g, Vector3(0, h + 0.24, -d * 0.5 + 0.09), Vector3(w, 0.48, 0.18), par)
	box(g, Vector3(-w * 0.5 + 0.09, h + 0.24, 0), Vector3(0.18, 0.48, d), par)
	box(g, Vector3(w * 0.5 - 0.09, h + 0.24, 0), Vector3(0.18, 0.48, d), par)
	box(g, Vector3(-w * 0.28, h + 0.38, -d * 0.2), Vector3(0.85, 0.65, 0.85), M(Color("#4c4e4a"), 0.8, 0.3))
	cyl(g, Vector3(w * 0.30, h + 0.55, d * 0.15), 0.5, 1.1, M(Color("#45423e"), 0.85, 0.3))
	# 窗光带: 每层一条暖光带+竖框分隔 (灰盒密度, 不逐窗建模)
	var fy := 2.0
	while fy < h - 0.6:
		var warm := rng.randf() < 0.72
		var wm := M(Color("#3a2812"), 0.4, 0.0, Color(1.0, 0.60, 0.28), rng.randf_range(0.45, 0.9)) if warm \
			else M(Color("#131a22"), 0.4, 0.25)
		box(g, Vector3(0, fy, d * 0.5 + 0.04), Vector3(w - 1.1, 0.92, 0.06), wm, Vector3.ZERO, false)
		box(g, Vector3(0, fy, d * 0.5 + 0.075), Vector3(w - 1.1, 0.07, 0.03),
			M(Color("#24221f"), 0.85), Vector3.ZERO, false)
		fy += 1.85
	# 一层门面暗带+门洞 (入口面通路)
	box(g, Vector3(0, 1.05, d * 0.5 + 0.03), Vector3(w - 0.8, 2.1, 0.06),
		M(Color("#2c2620"), 0.7, 0.0, Color(1.0, 0.66, 0.34), 0.35), Vector3.ZERO, false)
	box(g, Vector3(w * 0.30, 1.05, d * 0.5 + 0.07), Vector3(0.95, 2.1, 0.05),
		M(Color("#17130f"), 0.85), Vector3.ZERO, false)
	var rect := _foot_rect(pos, w, d, rot_y)
	add_obstacle(rect)
	if occluder:
		_mark_occluder(g, rect)
	return g

func shop_at(pos: Vector3, rot_y: float, w: float, h: float, sign_text: String,
		sign_c: Color, awn_tex: String, kind: String, tint: Color) -> Node3D:
	var g := shop_front(pos, rot_y, w, h, sign_text, sign_c, awn_tex, kind, tint)
	_mark_occluder(g, _foot_rect(pos, w, 3.4, rot_y))
	return g

func stall_at(pos: Vector3, rot_y: float, awn_tex: String, sign_text: String,
		sign_c: Color, goods_c: Array) -> Node3D:
	var g := stall(pos, rot_y, awn_tex, sign_text, sign_c, goods_c)
	var rect := _foot_rect(pos, 3.3, 2.3, rot_y)
	add_obstacle(rect)
	if pos.z > 0.5 or pos.x > 0.5:
		_mark_occluder(g, rect)
	return g

func build_ruins_v10() -> void:
	# 西南废墟院落 x[-28,-17] z[3,14], 四面宽门洞3-4m (巷战可进可退)
	var conc := M(Color(0.72, 0.69, 0.64), 0.97, 0.0, Color(0, 0, 0), 0.0, "cc0_concrete.jpg", Vector2(2.2, 1))
	var conc_d := M(Color(0.56, 0.54, 0.50), 0.97, 0.0, Color(0, 0, 0), 0.0, "cc0_concrete.jpg", Vector2(1.6, 1))
	box(self, Vector3(-22.5, 0.02, 8.5), Vector3(11.0, 0.04, 11.0),
		M(Color(0.60, 0.57, 0.52), 0.98, 0.0, Color(0, 0, 0), 0.0, "cc0_concrete.jpg", Vector2(4, 4)), Vector3.ZERO, false)
	var walls := [
		[Vector3(-26.0, 0.55, 3.15), Vector3(4.0, 1.1, 0.3)], # 北墙西段 (门洞-24..-20)
		[Vector3(-18.5, 0.5, 3.15), Vector3(3.0, 1.0, 0.3)],
		[Vector3(-26.0, 0.5, 13.85), Vector3(4.0, 1.0, 0.3)], # 南墙 (门洞-24..-20)
		[Vector3(-18.5, 0.55, 13.85), Vector3(3.0, 1.1, 0.3)],
		[Vector3(-27.85, 0.6, 5.0), Vector3(0.3, 1.2, 4.0)], # 西墙 (门洞7..10)
		[Vector3(-27.85, 0.55, 12.0), Vector3(0.3, 1.1, 4.0)],
		[Vector3(-17.15, 0.55, 5.0), Vector3(0.3, 1.1, 4.0)], # 东墙 (门洞7..10)
		[Vector3(-17.15, 0.5, 12.0), Vector3(0.3, 1.0, 4.0)],
	]
	for wspec in walls:
		box(self, wspec[0], wspec[1], conc)
		add_obstacle(Rect2(wspec[0].x - wspec[1].x * 0.5, wspec[0].z - wspec[1].z * 0.5, wspec[1].x, wspec[1].z))
	for gp in [Vector3(-24.0, 0.85, 3.15), Vector3(-20.0, 0.85, 3.15), Vector3(-17.15, 0.85, 7.0), Vector3(-17.15, 0.85, 10.0)]:
		box(self, gp, Vector3(0.36, 1.7, 0.36), conc_d)
	# 院内残楼 (西北角, 残墙围合留双口) + 瓦砾贴边
	var rb := Node3D.new()
	rb.position = Vector3(-25.2, 0, 5.6)
	add_child(rb)
	box(rb, Vector3(0, 1.55, -1.6), Vector3(3.4, 3.1, 0.3), conc)
	box(rb, Vector3(-1.6, 1.35, 0), Vector3(0.3, 2.7, 3.4), conc)
	box(rb, Vector3(1.6, 0.95, -0.8), Vector3(0.3, 1.9, 1.8), conc_d)
	box(rb, Vector3(-0.9, 1.15, 1.6), Vector3(1.6, 2.3, 0.3), conc)
	box(rb, Vector3(0.65, 1.85, -1.43), Vector3(0.72, 0.95, 0.06),
		M(Color("#3a2812"), 0.5, 0.0, Color(1.0, 0.62, 0.30), 0.9), Vector3.ZERO, false)
	for i in range(4):
		tube(rb, Vector3(-1.5 + i * 0.95, 3.15, -1.6), Vector3(-1.35 + i * 0.95, 2.45, 1.5), 0.055, M(Color("#3a332c"), 0.9))
	omni(rb, Vector3(0.2, 1.5, 0.3), Color(1.0, 0.64, 0.34), 0.85, 4.5)
	add_obstacle(Rect2(-27.0, 3.85, 3.6, 0.35))
	add_obstacle(Rect2(-27.0, 4.0, 0.35, 3.4))
	add_obstacle(Rect2(-23.75, 4.7, 0.35, 1.9))
	add_obstacle(Rect2(-26.9, 7.05, 1.7, 0.35))
	_mark_occluder(rb, Rect2(-27.0, 3.85, 3.6, 3.55))
	for i in range(18):
		var rp := Vector3(rng.randf_range(-27.4, -17.6), 0.07, rng.randf_range(3.6, 13.4))
		if rp.x > -24.5 and rp.x < -20.5 and rp.z > 6.0 and rp.z < 11.0:
			continue # 中央空地不堆瓦砾
		box(self, rp, Vector3(rng.randf_range(0.2, 0.55), rng.randf_range(0.08, 0.24), rng.randf_range(0.2, 0.5)),
			conc_d, Vector3(0, rng.randf_range(0, PI), 0), false)
	crate_stack(Vector3(-18.2, 0, 12.9), 0.4, 3)
	add_obstacle(Rect2(-18.9, 12.2, 1.4, 1.4))
	barrel(Vector3(-26.9, 0, 12.8), Color(0.5, 0.45, 0.4))
	add_obstacle(Rect2(-27.3, 12.4, 0.8, 0.8))
	omni(self, Vector3(-22.5, 2.6, 8.5), Color(1.0, 0.66, 0.36), 1.5, 8.0)
	glow_flat(self, Vector3(-22.5, 0.05, 8.5), Vector2(6.0, 6.0), Color(1.0, 0.62, 0.32), 0.14)
	label3d(self, "废墟院落", Vector3(-22.5, 2.7, 8.5), 0.38, Color(0.92, 0.82, 0.66), 0.0, true, 8)

func build_district_v10() -> void:
	# ---- 地面: 外圈暗地 + 道路/广场面 (与 WALK_RECTS 同源) ----
	var base := MeshInstance3D.new()
	var bpm := PlaneMesh.new()
	bpm.size = Vector2(96, 68)
	bpm.material = M(Color(0.30, 0.30, 0.33), 0.97, 0.0, Color(0, 0, 0), 0.0, "cc0_asphalt.jpg", Vector2(18, 12))
	base.mesh = bpm
	base.position = Vector3(0, -0.04, 0)
	add_child(base)
	var road_m := M(Color(0.66, 0.63, 0.60), 0.92, 0.02, Color(0.42, 0.38, 0.32), 0.16, "cc0_asphalt.jpg", Vector2(12, 3))
	var plaza_m := M(Color(0.70, 0.66, 0.60), 0.94, 0.0, Color(0.44, 0.38, 0.30), 0.15, "slabs.png", Vector2(7, 6))
	var branch_m := M(Color(0.62, 0.59, 0.56), 0.94, 0.0, Color(0.40, 0.36, 0.30), 0.16, "embers_asphalt.jpg", Vector2(9, 2))
	for i in range(WALK_RECTS.size()):
		var r: Rect2 = WALK_RECTS[i]
		var mat: Material = plaza_m if i >= 10 else (road_m if i < 4 else branch_m)
		box(self, Vector3(r.get_center().x, 0.008 + i * 0.0012, r.get_center().y),
			Vector3(r.size.x, 0.018, r.size.y), mat, Vector3.ZERO, false)
	# 主街中央虚线 + 支路边线 (灰盒读路)
	var line_m := M(Color(0.74, 0.69, 0.52), 0.9)
	for i in range(15):
		box(self, Vector3(-32.2 + i * 4.6, 0.035, -19.0), Vector3(1.6, 0.012, 0.16), line_m, Vector3.ZERO, false)
		box(self, Vector3(-32.2 + i * 4.6, 0.035, 19.0), Vector3(1.6, 0.012, 0.16), line_m, Vector3.ZERO, false)
	for i in range(9):
		box(self, Vector3(-31.5, 0.035, -18.4 + i * 4.6), Vector3(0.16, 0.012, 1.6), line_m, Vector3.ZERO, false)
		box(self, Vector3(31.5, 0.035, -18.4 + i * 4.6), Vector3(0.16, 0.012, 1.6), line_m, Vector3.ZERO, false)
	var iron := M(Color("#26282c"), 0.6, 0.5)
	for mp in [Vector3(-31.5, 0, -8.0), Vector3(31.5, 0, 6.0), Vector3(-14.0, 0, 19.0),
			Vector3(16.0, 0, -19.0), Vector3(0.0, 0, 0.0), Vector3(-22.5, 0, -8.5)]:
		cyl(self, mp + Vector3(0, 0.03, 0), 0.42, 0.03, iron)
	# ---- 命名店铺 (入口面通路/广场) ----
	shop_at(Vector3(-22.5, 0, -16.2), 0.0, 5.6, 6.4, "武器店", Color(1.0, 0.30, 0.26), "awn_red.png", "weapon", Color(0.50, 0.44, 0.42))
	shop_at(Vector3(-7.6, 0, -13.8), PI, 5.0, 7.4, "當舖", Color(1.0, 0.78, 0.30), "awn_mustard.png", "pawn", Color(0.48, 0.46, 0.40))
	shop_at(Vector3(7.6, 0, -13.8), PI, 5.4, 8.2, "旅館", Color(0.40, 0.92, 0.90), "awn_teal.png", "hotel", Color(0.44, 0.46, 0.52))
	shop_at(Vector3(22.5, 0, -16.2), 0.0, 5.6, 6.8, "酒吧", Color(1.0, 0.36, 0.30), "awn_red.png", "bar", Color(0.52, 0.42, 0.38))
	shop_at(Vector3(22.5, 0, 16.2), PI, 5.8, 5.8, "義體維修", Color(0.35, 0.95, 0.92), "awn_teal.png", "cyber", Color(0.40, 0.46, 0.50))
	# 酒吧露天桌 (广场北缘贴边, 不占空地中心)
	for tp in [Vector3(19.6, 0, -12.6), Vector3(25.4, 0, -12.6)]:
		cyl(self, tp + Vector3(0, 0.74, 0), 0.55, 0.06, M(Color("#6a5138"), 0.8))
		cyl(self, tp + Vector3(0, 0.37, 0), 0.06, 0.74, M(Color("#33302c"), 0.6, 0.5))
		sph(self, tp + Vector3(0.1, 0.86, 0.05), 0.07, M(Color("#3a2a14"), 0.4, 0.0, Color(1.0, 0.66, 0.32), 2.2))
		add_obstacle(Rect2(tp.x - 0.6, tp.z - 0.6, 1.2, 1.2))
	# ---- 夜診所 (中央广场东缘, 门面朝西入广场) ----
	var clinic := build_clinic(Vector3(10.6, 0, 0.0), -PI / 2.0)
	add_obstacle(Rect2(9.7, -2.3, 1.9, 4.6))
	_mark_occluder(clinic, Rect2(9.7, -2.3, 1.9, 4.6))
	neon_vertical(Vector3(9.3, 3.4, 3.1), -PI / 2.0, "義體", Color(0.35, 0.9, 0.95))
	# ---- 中央夜市摊群 (广场四缘, 中心留空交战) ----
	stall_at(Vector3(-5.2, 0, -7.6), 0.04, "awn_red.png", "串 燒", Color(1.0, 0.55, 0.35),
		[Color("#a85a3c"), Color("#c8a24a"), Color("#7a8a4e"), Color("#b8b0a0")])
	stall_at(Vector3(0.0, 0, -7.7), -0.03, "awn_mustard.png", "麵 館", Color(1.0, 0.78, 0.42),
		[Color("#d8cbb2"), Color("#a84e38"), Color("#7a8a4e"), Color("#c8a24a")])
	stall_at(Vector3(5.2, 0, -7.6), 0.05, "awn_teal.png", "修 理", Color(0.45, 0.95, 0.88),
		[Color("#5c6a72"), Color("#8a7a52"), Color("#4e5e66"), Color("#9aa0a4")])
	stall_at(Vector3(-5.2, 0, 7.6), PI - 0.04, "awn_blue.png", "飲 料", Color(0.95, 0.42, 0.72),
		[Color("#7ab8c8"), Color("#c86a8a"), Color("#8ac87a"), Color("#d8cbb2")])
	stall_at(Vector3(0.0, 0, 7.7), PI + 0.03, "awn_mustard.png", "雜 貨", Color(0.55, 0.95, 0.80),
		[Color("#8a7a52"), Color("#5e6a72"), Color("#a88a52"), Color("#6e8a6a")])
	stall_at(Vector3(5.2, 0, 7.6), PI + 0.05, "awn_red.png", "酒 水", Color(1.0, 0.32, 0.72),
		[Color("#4e6a52"), Color("#8a4a3a"), Color("#c8b490"), Color("#5c6a7a")])
	stall_at(Vector3(-8.6, 0, 0.0), PI / 2.0, "awn_blue.png", "補 給", Color(1.0, 0.72, 0.30),
		[Color("#8a6a4a"), Color("#5e6a72"), Color("#a88a52"), Color("#6e5648")])
	# 广场中央伞桌 (单点掩体, 四周净空)
	var um := Node3D.new()
	um.position = Vector3(-2.6, 0, -2.4)
	add_child(um)
	tube(um, Vector3(0, 0, 0), Vector3(0.06, 2.25, 0), 0.028, M(Color("#3c3833"), 0.6, 0.5))
	cyl(um, Vector3(0.07, 2.32, 0), 1.28, 0.42,
		M(Color(0.92, 0.88, 0.82), 0.9, 0.0, Color(0, 0, 0), 0.0, "awn_red.png", Vector2(6, 1)), Vector3(0.05, 0, 0.03), 0.06)
	cyl(um, Vector3(0, 0.72, 0), 0.52, 0.06, M(Color("#6a5138"), 0.85))
	cyl(um, Vector3(0, 0.36, 0), 0.05, 0.72, M(Color("#3c3833"), 0.6, 0.5))
	glow_flat(um, Vector3(0, 0.03, 0), Vector2(2.8, 2.8), Color(1.0, 0.66, 0.36), 0.15)
	add_obstacle(Rect2(-3.2, -3.0, 1.2, 1.2))
	# ---- 内街区楼体 (面支路/广场, 填块不堵路) ----
	# 北内排 (面北主街, 當舖/旅館两侧)
	greybox_block(Vector3(-12.0, 0, -13.8), PI, 3.4, 3.4, 6.2, Color(0.48, 0.44, 0.42), false)
	greybox_block(Vector3(-3.4, 0, -13.8), PI, 3.2, 3.4, 8.6, Color(0.44, 0.46, 0.52), false)
	greybox_block(Vector3(3.4, 0, -13.8), PI, 3.2, 3.4, 7.2, Color(0.50, 0.46, 0.42), false)
	greybox_block(Vector3(11.9, 0, -13.8), PI, 3.0, 3.4, 9.4, Color(0.43, 0.45, 0.50), false)
	# 中央支路北侧排 (面南入中央东西支路/广场北)
	greybox_block(Vector3(-10.6, 0, -4.2), 0.0, 4.2, 3.4, 6.8, Color(0.49, 0.45, 0.43), false)
	greybox_block(Vector3(10.6, 0, -4.2), 0.0, 4.2, 3.4, 7.6, Color(0.45, 0.47, 0.50), true)
	# 中央支路南侧排 (面北)
	greybox_block(Vector3(-10.6, 0, 4.2), PI, 4.2, 3.4, 6.4, Color(0.50, 0.46, 0.42), true)
	greybox_block(Vector3(5.4, 0, 4.2), PI, 3.6, 3.4, 7.0, Color(0.46, 0.46, 0.50), true)
	# 南内排 (面南主街)
	greybox_block(Vector3(-12.0, 0, 13.8), 0.0, 3.4, 3.4, 6.6, Color(0.48, 0.45, 0.43), true)
	greybox_block(Vector3(-7.6, 0, 13.8), 0.0, 5.0, 3.4, 7.8, Color(0.45, 0.47, 0.50), true)
	greybox_block(Vector3(-3.4, 0, 13.8), 0.0, 3.2, 3.4, 6.0, Color(0.51, 0.47, 0.43), true)
	greybox_block(Vector3(3.4, 0, 13.8), 0.0, 3.2, 3.4, 8.4, Color(0.44, 0.46, 0.51), true)
	greybox_block(Vector3(7.6, 0, 13.8), 0.0, 5.0, 3.4, 6.9, Color(0.49, 0.45, 0.42), true)
	greybox_block(Vector3(11.9, 0, 13.8), 0.0, 3.0, 3.4, 9.0, Color(0.43, 0.45, 0.49), true)
	# 西/东内侧楼 (面西/东主街, 广场与院落之间地块)
	greybox_block(Vector3(-26.3, 0, 0.0), -PI / 2.0, 5.2, 3.4, 6.6, Color(0.48, 0.44, 0.42), false)
	greybox_block(Vector3(26.3, 0, 0.0), PI / 2.0, 5.2, 3.4, 7.4, Color(0.45, 0.47, 0.50), true)
	# 东北/西北广场侧楼 (面广场)
	greybox_block(Vector3(18.7, 0, -8.5), PI / 2.0, 8.0, 3.4, 7.8, Color(0.47, 0.45, 0.44), true)
	greybox_block(Vector3(-18.7, 0, -8.5), -PI / 2.0, 8.0, 3.4, 7.0, Color(0.49, 0.46, 0.43), false)
	greybox_block(Vector3(18.7, 0, 8.5), PI / 2.0, 8.0, 3.4, 6.8, Color(0.46, 0.46, 0.50), true)
	# ---- 外围背景楼群 (环外, 不占可行走) ----
	for i in range(7):
		var bx := -30.0 + i * 10.0
		var nb := building(Vector3(bx, 0, -26.2), Vector3(9.2, 9.0 + (i % 3) * 1.8, 3.8), 0.0,
			Color(0.42, 0.43, 0.48), 5)
		add_obstacle(_foot_rect(Vector3(bx, 0, -26.2), 9.2, 3.8, 0.0))
		foreground_roof(Vector3(bx, 0, 26.4), 9.4, 4.4 + (i % 3) * 0.7, Color(0.47, 0.45, 0.49))
	for i in range(4):
		var bz := -16.5 + i * 11.0
		building(Vector3(-38.6, 0, bz), Vector3(10.0, 8.6 + (i % 2) * 2.0, 3.8), PI / 2.0,
			Color(0.44, 0.43, 0.46), 5)
		add_obstacle(_foot_rect(Vector3(-38.6, 0, bz), 10.0, 3.8, PI / 2.0))
		var eb := building(Vector3(38.6, 0, bz), Vector3(10.0, 9.4 + (i % 2) * 1.6, 3.8), -PI / 2.0,
			Color(0.43, 0.44, 0.48), 5)
		var er := _foot_rect(Vector3(38.6, 0, bz), 10.0, 3.8, -PI / 2.0)
		add_obstacle(er)
		_mark_occluder(eb, er)
	# ---- 废墟院落 ----
	build_ruins_v10()
	# ---- 路灯 (环路+支路口) / 竖牌 / 电线 ----
	for lp in [[Vector3(-27.6, 0, -15.9), 0.0], [Vector3(-14.0, 0, -15.9), 0.0],
			[Vector3(0.0, 0, -15.9), 0.0], [Vector3(14.0, 0, -15.9), 0.0], [Vector3(27.6, 0, -15.9), 0.0],
			[Vector3(-27.6, 0, 15.9), PI], [Vector3(-14.0, 0, 15.9), PI], [Vector3(0.0, 0, 15.9), PI],
			[Vector3(14.0, 0, 15.9), PI], [Vector3(27.6, 0, 15.9), PI],
			[Vector3(-28.4, 0, -8.0), PI / 2.0], [Vector3(-28.4, 0, 8.0), PI / 2.0],
			[Vector3(28.4, 0, -8.0), -PI / 2.0], [Vector3(28.4, 0, 8.0), -PI / 2.0],
			[Vector3(-15.0, 0, -2.9), 0.0], [Vector3(15.0, 0, 2.9), PI]]:
		street_lamp(lp[0], lp[1])
	neon_vertical(Vector3(-27.8, 3.4, -3.2), PI / 2.0, "夜市", Color(1.0, 0.38, 0.52), true)
	neon_vertical(Vector3(27.8, 3.4, 3.2), -PI / 2.0, "義體", Color(0.35, 0.92, 0.95))
	neon_vertical(Vector3(-3.2, 3.2, -15.7), 0.0, "旅館", Color(1.0, 0.55, 0.30))
	wire(Vector3(-22.5, 5.4, -14.6), Vector3(-7.6, 5.8, -15.6), 0.7, true)
	wire(Vector3(7.6, 5.8, -15.6), Vector3(22.5, 5.4, -14.6), 0.7, true)
	wire(Vector3(-8.6, 4.2, -1.6), Vector3(0.0, 4.4, -6.2), 0.6, true)
	wire(Vector3(0.0, 4.4, 6.2), Vector3(8.8, 4.2, 1.8), 0.6, true)
	# ---- 杂物贴边 (街角/墙根, 不占净宽) ----
	for cp in [Vector3(-27.3, 0, -14.8), Vector3(27.3, 0, -14.8), Vector3(-27.3, 0, 14.8),
			Vector3(27.3, 0, 14.8), Vector3(-12.1, 0, -10.9), Vector3(12.1, 0, 10.9)]:
		crate_stack(cp, rng.randf_range(0, 0.6), 3)
		add_obstacle(Rect2(cp.x - 0.7, cp.z - 0.7, 1.4, 1.4))
	for bp in [Vector3(-16.6, 0, -14.9), Vector3(16.6, 0, -14.9), Vector3(-16.6, 0, 14.9),
			Vector3(16.6, 0, 14.9), Vector3(-27.4, 0, 0.0), Vector3(27.4, 0, -6.0)]:
		barrel(bp, Color(0.52, 0.55, 0.58))
		add_obstacle(Rect2(bp.x - 0.4, bp.z - 0.4, 0.8, 0.8))
	# ---- 交互点 ----
	interact_points = [
		{"id": "weapon", "name": "武器店", "pos": Vector3(-22.5, 0, -13.0)},
		{"id": "pawn", "name": "当铺", "pos": Vector3(-7.6, 0, -17.0)},
		{"id": "hotel", "name": "旅馆", "pos": Vector3(7.6, 0, -17.0)},
		{"id": "bar", "name": "酒吧", "pos": Vector3(22.5, 0, -13.0)},
		{"id": "cyber", "name": "义体维修", "pos": Vector3(22.5, 0, 13.0)},
	]
	for ip in interact_points:
		var pp: Vector3 = ip["pos"]
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.55
		tm.outer_radius = 0.63
		tm.rings = 36
		tm.material = M(Color("#0b2a28"), 0.4, 0.0, Color(0.35, 0.92, 0.86), 1.8)
		ring.mesh = tm
		ring.position = pp + Vector3(0, 0.05, 0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		label3d(self, ip["name"], pp + Vector3(0, 2.55, 0), 0.34, Color(0.75, 0.98, 0.95), 0.0, true, 8)

func build_exits_v10() -> void:
	for spec in [[EXIT_POINTS[0], "西街口"], [EXIT_POINTS[1], "东街口"]]:
		var ep: Vector3 = spec[0]
		glow_flat(self, ep + Vector3(0, 0.04, 0), Vector2(5.0, 3.6), Color(0.45, 0.75, 0.85), 0.14)
		label3d(self, spec[1], ep + Vector3(0, 2.6, 0), 0.38, Color(0.72, 0.92, 0.96), 0.0, true, 8)
		omni(self, ep + Vector3(0, 2.4, 0), Color(0.55, 0.78, 0.92), 0.8, 7.0)
	# 支路口/暗处微光看清通路 (不提亮全局)
	for ap in [Vector3(-15.0, 0, -8.0), Vector3(15.0, 0, -8.0), Vector3(-15.0, 0, 8.0),
			Vector3(15.0, 0, 8.0), Vector3(0.0, 0, -19.0), Vector3(0.0, 0, 19.0)]:
		glow_flat(self, ap + Vector3(0, 0.035, 0), Vector2(3.6, 3.0), Color(1.0, 0.70, 0.42), 0.12)
		omni(self, ap + Vector3(0, 2.0, 0), Color(1.0, 0.70, 0.42), 0.55, 5.0)


# ---------- v0.7 静态合批 + 灯光剔除 ----------
func _mat_signature(m: StandardMaterial3D) -> String:
	var tex := ""
	if m.albedo_texture != null:
		tex = m.albedo_texture.resource_path
		if tex == "":
			tex = str(m.albedo_texture.get_instance_id())
	var ac := m.albedo_color
	var ec := m.emission
	return "%.2f,%.2f,%.2f,%.2f|%s|%.1f|%.1f|%.2f,%.2f,%.2f|%.1f|%d|%d|%s|%.2f,%.2f|%d|%d" % [
		ac.r, ac.g, ac.b, ac.a, tex, m.roughness, m.metallic,
		ec.r if m.emission_enabled else 0.0, ec.g if m.emission_enabled else 0.0,
		ec.b if m.emission_enabled else 0.0,
		m.emission_energy_multiplier if m.emission_enabled else 0.0,
		m.shading_mode, m.blend_mode, str(m.uv1_scale), m.rim, m.metallic_specular,
		m.transparency, m.depth_draw_mode]

func batch_static() -> void:
	var flicker_ids := {}
	for f in neon_flickers:
		for m in f["mats"]:
			flicker_ids[(m as Material).get_instance_id()] = true
	var all_meshes: Array = []
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D and n != self:
			all_meshes.append(n)
	var before := all_meshes.size()
	var groups := {}
	var kept := 0
	for mi_v in all_meshes:
		var mi := mi_v as MeshInstance3D
		# 跳过遮挡淡化组
		var skip := false
		var anc: Node = mi
		while anc != null and anc != self:
			if anc.has_meta("no_batch"):
				skip = true
				break
			anc = anc.get_parent()
		if skip or mi.mesh == null:
			kept += 1
			continue
		var mat := mi.get_surface_override_material(0)
		if mat == null and mi.mesh.get_surface_count() > 0:
			mat = mi.mesh.surface_get_material(0)
		if not (mat is StandardMaterial3D):
			kept += 1
			continue
		var sm := mat as StandardMaterial3D
		if sm.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED or sm.render_priority != 0 \
				or flicker_ids.has(sm.get_instance_id()):
			kept += 1
			continue
		var gp := mi.global_position
		var cell := "%d,%d" % [int(floor(gp.x / 14.0)), int(floor(gp.z / 14.0))]
		var key := _mat_signature(sm) + "|" + str(mi.cast_shadow) + "|" + cell
		if not groups.has(key):
			groups[key] = {"mat": sm, "shadow": mi.cast_shadow, "items": []}
		groups[key]["items"].append(mi)
	var merged_nodes := 0
	var merged_items := 0
	for key in groups.keys():
		var g: Dictionary = groups[key]
		var items: Array = g["items"]
		if items.size() < 2:
			kept += items.size()
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for mi_v in items:
			var mi := mi_v as MeshInstance3D
			st.append_from(mi.mesh, 0, mi.global_transform)
		var mesh := st.commit()
		if mesh == null:
			kept += items.size()
			continue
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.set_surface_override_material(0, g["mat"])
		node.cast_shadow = g["shadow"]
		node.extra_cull_margin = 2.0
		add_child(node)
		merged_nodes += 1
		merged_items += items.size()
		for mi_v in items:
			var mi := mi_v as MeshInstance3D
			mi.get_parent().remove_child(mi)
			mi.free()
	batch_stats = {"before": before, "after": kept + merged_nodes, "kept": kept,
		"merged_groups": merged_nodes, "merged_items": merged_items}
	print("[batch] mesh_before=", before, " mesh_after=", kept + merged_nodes,
		" merged_items=", merged_items, " groups=", merged_nodes, " kept=", kept)

func update_light_culling() -> void:
	if omni_lights.is_empty():
		var stack: Array = [self]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			for c in n.get_children():
				stack.append(c)
			if n is OmniLight3D and not (n.get_parent() is Rig):
				omni_lights.append(n)
		print("[lights] omni_total=", omni_lights.size())
	if hero_e.is_empty():
		return
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	var sorted := omni_lights.duplicate()
	sorted.sort_custom(func(a: OmniLight3D, b: OmniLight3D) -> bool:
		return a.global_position.distance_squared_to(hp) < b.global_position.distance_squared_to(hp))
	var limit := 12 if quality == 0 else 22
	for i in range(sorted.size()):
		(sorted[i] as OmniLight3D).visible = i < limit

# ---------- v0.7 店铺交互菜单 ----------
var pending_interact := ""

func build_shop_menu(root: Control) -> void:
	shop_menu = PanelContainer.new()
	shop_menu.anchor_left = 0.5
	shop_menu.anchor_right = 0.5
	shop_menu.anchor_top = 0.5
	shop_menu.anchor_bottom = 0.5
	shop_menu.position = Vector2(-230, -190)
	shop_menu.size = Vector2(460, 380)
	shop_menu.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.06, 0.08, 0.94)
	sb.border_color = Color(0.35, 0.90, 0.86, 0.7)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(22)
	shop_menu.add_theme_stylebox_override("panel", sb)
	root.add_child(shop_menu)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	shop_menu.add_child(vb)
	shop_title = Label.new()
	shop_title.add_theme_font_override("font", font)
	shop_title.add_theme_font_size_override("font_size", 32)
	shop_title.add_theme_color_override("font_color", Color(0.55, 0.98, 0.94))
	vb.add_child(shop_title)
	shop_body = Label.new()
	shop_body.add_theme_font_override("font", font)
	shop_body.add_theme_font_size_override("font_size", 20)
	shop_body.add_theme_color_override("font_color", Color(0.90, 0.92, 0.94))
	shop_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(shop_body)
	for i in range(3):
		var b := Button.new()
		b.custom_minimum_size = Vector2(400, 56)
		b.add_theme_font_override("font", font)
		b.add_theme_font_size_override("font_size", 23)
		var bs := StyleBoxFlat.new()
		bs.bg_color = Color(0.08, 0.13, 0.15, 0.95)
		bs.border_color = Color(0.98, 0.72, 0.40, 0.55)
		bs.set_border_width_all(1)
		bs.set_corner_radius_all(8)
		b.add_theme_stylebox_override("normal", bs)
		b.add_theme_stylebox_override("hover", bs)
		b.add_theme_stylebox_override("pressed", bs)
		b.add_theme_color_override("font_color", Color(0.97, 0.94, 0.88))
		var idx := i
		b.pressed.connect(func() -> void: shop_action(idx))
		vb.add_child(b)
		shop_btns.append(b)
	var close_b := Button.new()
	close_b.text = "离开"
	close_b.custom_minimum_size = Vector2(400, 48)
	close_b.add_theme_font_override("font", font)
	close_b.add_theme_font_size_override("font_size", 21)
	close_b.pressed.connect(func() -> void: close_shop())
	vb.add_child(close_b)

func shop_options(id: String) -> Array:
	match id:
		"weapon":
			return [["赤霓武器外观 ¥40", 40], ["青霓武器外观 ¥40", 40], ["恢复原色 免费", 0]]
		"pawn":
			return [["卖掉全部零件 ¥18/个", 0], ["买绷带 ¥20", 20], ["卖心脏租金情报 ¥0", 0]]
		"hotel":
			return [["休息一晚 ¥30（回满血）", 30], ["小睡 ¥12（回80血）", 12], ["打听消息 免费", 0]]
		"bar":
			return [["喝一杯 ¥15（回60血）", 15], ["请全场 ¥45（回满血）", 45], ["听酒保闲聊 免费", 0]]
		"cyber":
			return [["修义体 ¥35（回满+止血）", 35], ["校准义体 ¥15（回70血）", 15], ["买绷带 ¥20", 20]]
	return []

func open_shop(id: String) -> void:
	shop_open_id = id
	pending_interact = ""
	var names := {"weapon": "武器店", "pawn": "当铺", "hotel": "旅馆", "bar": "酒吧", "cyber": "义体维修"}
	var descs := {
		"weapon": "墙上挂满改装冷兵器。老板擦着刀说：外观也是战斗力。",
		"pawn": "柜台后堆着零件和旧义体。老板只认钱，不问来路。",
		"hotel": "前台打着哈欠。热水、干净床单，还有不问问题的规矩。",
		"bar": "霓虹映着酒杯，露天圆桌坐满夜归人。",
		"cyber": "维修台青光刺眼，机械臂悬在半空等下一位客人。",
	}
	shop_title.text = names.get(id, id)
	shop_body.text = "%s\n金钱 ¥%d · 零件 %d · 绷带 %d · 生命 %d/%d" % [
		descs.get(id, ""), money, parts, bandages, int(hero_e["hp"]), int(hero_e["maxhp"])]
	var opts := shop_options(id)
	for i in range(shop_btns.size()):
		var b: Button = shop_btns[i]
		if i < opts.size():
			b.visible = true
			b.text = opts[i][0]
		else:
			b.visible = false
	shop_menu.visible = true
	unlock_audio()
	play_sfx("ui", -9.0, 1.0)
	log_msg("走进「%s」" % names.get(id, id))

func close_shop() -> void:
	shop_menu.visible = false
	shop_open_id = ""
	play_sfx("ui", -12.0, 0.9)

func shop_action(idx: int) -> void:
	if shop_open_id == "":
		return
	var opts := shop_options(shop_open_id)
	if idx >= opts.size():
		return
	var cost := int(opts[idx][1])
	if money < cost:
		log_msg("金钱不足，还差 ¥%d" % (cost - money))
		spawn_float(hero_e, "金钱不足", Color(1.0, 0.6, 0.45))
		play_sfx("ui", -10.0, 0.7)
		return
	money -= cost
	var id := shop_open_id
	if id == "weapon":
		weapon_skin = idx + 1 if idx < 2 else 0
		apply_weapon_skin()
		log_msg("武器外观恢复原色" if idx == 2 else "换上" + ["赤霓", "青霓"][idx] + "外观")
	elif id == "pawn" and idx == 0:
		var gain := parts * 18
		money += gain
		log_msg("卖零件 +%d 金钱" % gain)
		spawn_float(hero_e, "+¥%d" % gain, Color(0.98, 0.85, 0.5))
		parts = 0
	elif id == "pawn" and idx == 1:
		bandages += 1
		log_msg("买了绷带")
	elif id == "cyber" and idx == 2:
		bandages += 1
		log_msg("买了绷带")
	elif id == "hotel" and idx == 0:
		hero_e["hp"] = hero_e["maxhp"]
		hero_e["bleed"] = false
		log_msg("睡了一晚，状态回满")
		spawn_float(hero_e, "休息回满", Color(0.65, 1.0, 0.9))
	elif id == "hotel" and idx == 1:
		hero_e["hp"] = minf(float(hero_e["maxhp"]), float(hero_e["hp"]) + 80.0)
		log_msg("小睡片刻")
	elif id == "bar" and idx == 0:
		hero_e["hp"] = minf(float(hero_e["maxhp"]), float(hero_e["hp"]) + 60.0)
		log_msg("一杯下肚，伤口都不疼了")
		spawn_float(hero_e, "+60", Color(0.65, 1.0, 0.9))
	elif id == "bar" and idx == 1:
		hero_e["hp"] = hero_e["maxhp"]
		hero_e["bleed"] = false
		log_msg("请全场！今晚你是夜市的王")
	elif id == "cyber" and idx == 0:
		hero_e["hp"] = hero_e["maxhp"]
		hero_e["bleed"] = false
		log_msg("义体修复完成，状态回满")
		spawn_float(hero_e, "义体修复", Color(0.55, 0.98, 0.95))
	elif id == "cyber" and idx == 1:
		hero_e["hp"] = minf(float(hero_e["maxhp"]), float(hero_e["hp"]) + 70.0)
		log_msg("义体校准完成")
	else:
		log_msg("「心脏是租来的，今晚先活下去。」")
	play_sfx("gear_leather", -11.0, 1.0)
	refresh_hud()
	open_shop(id) # 刷新菜单数值

func apply_weapon_skin() -> void:
	var overlay: StandardMaterial3D = null
	if weapon_skin > 0:
		overlay = StandardMaterial3D.new()
		var c := Color(1.0, 0.30, 0.32) if weapon_skin == 1 else Color(0.30, 0.92, 0.95)
		overlay.albedo_color = Color(c.r, c.g, c.b, 0.38)
		overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		overlay.emission_enabled = true
		overlay.emission = c
		overlay.emission_energy_multiplier = 1.1
		overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for k in hero_weapon_nodes.keys():
		for n in hero_weapon_nodes[k]:
			if n == null:
				continue
			var stack: Array = [n]
			while not stack.is_empty():
				var node: Node = stack.pop_back()
				for c2 in node.get_children():
					stack.append(c2)
				if node is MeshInstance3D:
					(node as MeshInstance3D).material_overlay = overlay

func try_interact_at(at: Vector2) -> bool:
	for ip in interact_points:
		var pp: Vector3 = ip["pos"]
		var sp := cam.unproject_position(pp + Vector3(0, 1.2, 0))
		if sp.distance_to(at) < 95.0:
			var hp: Vector3 = (hero_e["rig"] as Rig).position
			if hp.distance_to(pp) < 3.4:
				open_shop(ip["id"])
			else:
				pending_interact = ip["id"]
				cmd_move(pp)
				log_msg("前往「%s」…" % ip["name"])
			return true
	return false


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
	# 主角: 诊所门口出发 (透明雨衣以深色长外套+裙片下摆近似, 左臂铬合金义体)
	var hero := spawn_entity("hero", "YH", Vector3(8.4, 0, 0.0), -1.57, {
		"armor": Color("#5f7280"), "edge": Color("#aebfc8"), "cloth": Color("#4c5b64"),
		"dark": Color("#262b32"), "accent": Color("#59e6dc"), "bulk": 0.98,
		"skin": Color("#d8a888"), "hair": Color("#17141c"), "style": "hero",
		"skirt": true, "pouch": true, "cyber": true,
	}, "katana", 240.0)
	# 铬合金义体左臂: 上臂/前臂段换金属银
	var chrome := M(Color("#d7e4ea"), 0.16, 0.88) # 铬合金义体臂: 吃天空/霓虹反射
	var hactor: Node3D = hero["actor"]
	hactor.segments[6].mesh.material = chrome
	hactor.segments[7].mesh.material = chrome
	hactor.bulges[6].mesh.material = chrome
	hactor.bulges[7].mesh.material = chrome
	hactor.hands[1].mesh.material = chrome
	for fi in range(5):
		hactor.finger_sets[1][fi].mesh.material = chrome
	for ji in [6, 7, 8]:
		hactor.joints[ji].mesh.material = chrome
	omni(hero["rig"], Vector3(0.8, 2.0, 0.8), Color(0.72, 0.86, 0.92), 0.42, 3.2) # 主角跟随弱光保可读
	# v0.5 预建三套武器模型, 切换时换显隐+握持指针 (模型真换)
	var hrig: Rig = hero["rig"]
	hero_weapon_nodes["katana"] = [hrig.sword, null]
	var spear_node := Node3D.new()
	hrig.add_child(spear_node)
	_build_weapon(spear_node, "spear")
	spear_node.visible = false
	hero_weapon_nodes["spear"] = [spear_node, null]
	var dag_r := Node3D.new()
	hrig.add_child(dag_r)
	_build_weapon(dag_r, "dagger")
	dag_r.visible = false
	var dag_l := Node3D.new()
	hrig.add_child(dag_l)
	_build_weapon(dag_l, "dagger")
	dag_l.visible = false
	hero_weapon_nodes["daggers"] = [dag_r, dag_l]
	for wk in ["great", "single"]:
		var wn := Node3D.new()
		hrig.add_child(wn)
		_build_weapon(wn, wk)
		wn.visible = false
		hero_weapon_nodes[wk] = [wn, null]
	var ss_r := Node3D.new()
	hrig.add_child(ss_r)
	_build_weapon(ss_r, "single")
	ss_r.visible = false
	var ss_shield := Node3D.new()
	hrig.add_child(ss_shield)
	_build_weapon(ss_shield, "shield")
	ss_shield.visible = false
	hero_weapon_nodes["shield"] = [ss_r, ss_shield]
	# 腰间刀鞘 (跟随髋部高度, 蹲下包扎不悬空穿身)
	hero_scabbard = tube(hero["rig"], Vector3(-0.16, 0.97, 0.10), Vector3(-0.52, 0.80, -0.34), 0.034, M(Color("#1f1c1a"), 0.7))
	hero_scabbard_base = hero_scabbard.position
	hero_scabbard_base_q = hero_scabbard.quaternion
	# 选中光圈跟随主角
	hero_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.50
	tm.outer_radius = 0.57
	tm.rings = 40
	tm.material = M(Color("#0b2e2c"), 0.4, 0.0, Color(0.30, 0.95, 0.90), 2.2)
	hero_ring.mesh = tm
	hero_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hero_ring)
	# 爪刃混混: 红莫西干 (ridge 头型件染红), 双前臂折叠爪刃
	spawn_entity("claw", "爪刃混混", Vector3(-4.2, 0, 3.2), 0.9, {
		"armor": Color("#6e5244"), "edge": Color("#e03a44"), "cloth": Color("#453a32"),
		"dark": Color("#2e2620"), "accent": Color("#c8543c"), "bulk": 1.12,
		"skin": Color("#b57e56"), "hair": Color("#241a14"), "style": "claw",
		"muscle": 1.28, "pouch": true,
	}, "claw", 180.0)
	# 电弧长矛安保: 防暴甲+面甲, 双手持矛
	spawn_entity("spear", "长矛安保", Vector3(0.0, 0, -9.0), -0.7, {
		"armor": Color("#55636f"), "edge": Color("#8494a2"), "cloth": Color("#333a42"),
		"dark": Color("#23282e"), "accent": Color("#59c8e6"), "bulk": 1.18,
		"skin": Color("#c89878"), "hair": Color("#1c1a20"), "style": "security",
		"muscle": 1.12, "pauldron": 0.17, "pouch": true,
	}, "spear", 230.0)
	# NPC: 面馆摊主 / 路人女 / 诊所门口老人 (静态姿态+呼吸微动)
	spawn_npc(Vector3(0.0, 0, -6.1), 0.15, {
		"armor": Color("#6a5a44"), "edge": Color("#9a8a6e"), "cloth": Color("#4c4234"),
		"dark": Color("#2a241e"), "accent": Color("#c8a24a"), "bulk": 1.05,
		"skin": Color("#c89878"), "hair": Color("#2a2018"), "style": "vendor", "apron": true}, "vendor")
	spawn_npc(Vector3(-3.4, 0, 3.6), 1.30, {
		"armor": Color("#7d5f6c"), "edge": Color("#8a707c"), "cloth": Color("#3c3038"),
		"dark": Color("#241c20"), "accent": Color("#d88a9a"), "bulk": 0.84,
		"skin": Color("#e0b090"), "hair": Color("#241418"), "style": "woman", "skirt": true, "pouch": true}, "woman")
	# v0.7 新增闲逛 NPC x6 (共9名分散街头)
	spawn_wander_npc(Vector3(-22.5, 0, -8.5), "vendor", Color("#5a4a6e"), Color("#c8a24a"))
	spawn_wander_npc(Vector3(22.5, 0, -8.5), "woman", Color("#4e5e6e"), Color("#8ad8e0"))
	spawn_wander_npc(Vector3(-15.0, 0, 19.0), "oldman", Color("#5e5244"), Color("#c8b490"))
	spawn_wander_npc(Vector3(15.0, 0, 19.0), "woman", Color("#6e4a52"), Color("#e0a0b0"))
	spawn_wander_npc(Vector3(-15.0, 0, 0.0), "vendor", Color("#44584e"), Color("#9ad8b0"))
	spawn_wander_npc(Vector3(15.0, 0, 0.0), "oldman", Color("#54465e"), Color("#b0a0d8"))
	spawn_npc(Vector3(7.6, 0, 2.2), 2.55, {
		"armor": Color("#6a6458"), "edge": Color("#7c766a"), "cloth": Color("#38342e"),
		"dark": Color("#22201c"), "accent": Color("#9ab0a8"), "bulk": 0.9,
		"skin": Color("#c09070"), "hair": Color("#b8b4ac"), "style": "oldman"}, "oldman")
	# v0.10 3对3测试编成: 队友x2 + 第三敌人, 默认停放隐藏, HUD按钮/录像启用
	var ally1 := spawn_entity("claw", "队友·阿爪", Vector3(6.8, 0, -1.6), -1.57, {
		"armor": Color("#3e5a52"), "edge": Color("#59e6dc"), "cloth": Color("#2c3a36"),
		"dark": Color("#1e2622"), "accent": Color("#59e6dc"), "bulk": 1.02,
		"skin": Color("#c89878"), "hair": Color("#1c1612"), "style": "claw", "pouch": true,
	}, "claw", 200.0)
	var ally2 := spawn_entity("spear", "队友·老矛", Vector3(6.8, 0, 1.6), -1.57, {
		"armor": Color("#44586a"), "edge": Color("#8ad8e0"), "cloth": Color("#2e3a44"),
		"dark": Color("#20262c"), "accent": Color("#8ad8e0"), "bulk": 1.10,
		"skin": Color("#b57e56"), "hair": Color("#141216"), "style": "security", "pauldron": 0.15, "pouch": true,
	}, "spear", 230.0)
	var foe3 := spawn_entity("claw", "爪刃打手", Vector3(-22.5, 0, -6.0), 0.9, {
		"armor": Color("#5e4438"), "edge": Color("#e03a44"), "cloth": Color("#3a2e28"),
		"dark": Color("#281e1a"), "accent": Color("#c8543c"), "bulk": 1.08,
		"skin": Color("#a8744e"), "hair": Color("#20140e"), "style": "claw", "muscle": 1.18, "pouch": true,
	}, "claw", 190.0)
	for ae in [ally1, ally2]:
		ae["team"] = 0
		(ae["label"] as Label3D).modulate = Color(0.45, 0.98, 0.92)
		(ae["bar"] as Label3D).modulate = Color(0.35, 0.92, 0.72)
	for pe in [ally1, ally2, foe3]:
		pe["parked"] = true
		(pe["rig"] as Rig).visible = false
		(pe["label"] as Label3D).visible = false
		(pe["bar"] as Label3D).visible = false

func spawn_npc(pos: Vector3, rot_y: float, cfg: Dictionary, kind: String) -> void:
	var p := stand_pose()
	if kind == "vendor":
		p.merge({"el_r": Vector3(0.36, 1.18, 0.22), "wr_r": Vector3(0.30, 1.02, 0.52),
			"el_l": Vector3(-0.36, 1.18, 0.22), "wr_l": Vector3(-0.30, 1.02, 0.52),
			"head_rot": Vector3(0.10, 0.15, 0)}, true)
	elif kind == "woman":
		p.merge({"hips": Vector3(0, 0.94, 0), "torso_rot": Vector3(0.05, 0.12, 0),
			"el_r": Vector3(0.30, 1.14, -0.14), "wr_r": Vector3(0.27, 0.90, -0.30),
			"el_l": Vector3(-0.30, 1.14, 0.20), "wr_l": Vector3(-0.26, 0.92, 0.36),
			"knee_r": Vector3(0.14, 0.52, -0.26), "ank_r": Vector3(0.16, 0.16, -0.52),
			"knee_l": Vector3(-0.14, 0.50, 0.30), "ank_l": Vector3(-0.15, 0.09, 0.50)}, true)
	else:
		p.merge({"torso_rot": Vector3(0.13, 0, 0), "head_rot": Vector3(0.16, -0.2, 0),
			"el_r": Vector3(0.32, 1.12, -0.10), "wr_r": Vector3(0.10, 0.94, -0.26),
			"el_l": Vector3(-0.32, 1.12, -0.10), "wr_l": Vector3(-0.10, 0.94, -0.26)}, true)
	var rig := make_actor(pos, rot_y, cfg, p, "none")
	npcs.append({"rig": rig, "pose": p, "seed": rng.randf() * 10.0, "radius": 0.34,
		"kind": kind, "home": pos, "wander": false, "target": pos, "wait_t": rng.randf_range(0.5, 2.5),
		"phase": rng.randf() * 6.0, "vel": Vector3.ZERO})

func spawn_wander_npc(pos: Vector3, kind: String, cloth: Color, accent: Color) -> void:
	spawn_npc(pos, rng.randf_range(0, TAU), {
		"armor": cloth.lightened(0.15), "edge": accent, "cloth": cloth,
		"dark": Color("#26222a"), "accent": accent, "bulk": rng.randf_range(0.86, 1.05),
		"skin": Color("#d0a07c"), "hair": Color("#201a16"),
		"style": kind, "skirt": kind == "woman", "pouch": true}, kind)
	npcs[-1]["wander"] = true

func spawn_entity(kind: String, ename: String, pos: Vector3, rot_y: float,
		cfg: Dictionary, weapon_kind: String, hp: float) -> Dictionary:
	var p := pose_guard(kind)
	var rig := make_actor(pos, rot_y, cfg, p, weapon_kind)
	var e := {
		"kind": kind, "name": ename, "rig": rig, "actor": rigs[-1]["actor"],
		"hp": hp, "maxhp": hp, "state": "idle", "dest": pos, "has_dest": false,
		"phase": 0.0, "speed": 0.0, "act": {}, "cool": rng.randf_range(0.4, 1.0),
		"bleed": false, "dead": false, "looted": false, "aggro": false,
		"team": 0 if kind == "hero" else 1, "parked": false, "target": null,
		"pose": p, "home": pos, "flash": 0.0,
		"strafe": -1.0 if kind == "spear" else 1.0, "strafe_t": rng.randf_range(0.4, 1.2),
		"counter": false, "counter_t": 0.0, "retreat_t": 0.0,
		"vel": Vector3.ZERO, "knock_vel": Vector3.ZERO, "step_acc": 0.0,
		"radius": {"hero": 0.34, "claw": 0.36, "spear": 0.38}.get(kind, 0.34),
		"slot": -0.70 if kind == "claw" else (0.70 if kind == "spear" else 0.0),
		"maai": 2.72 if kind == "spear" else (1.28 if kind == "claw" else 1.95),
		"atk_range": 3.30 if kind == "spear" else (1.95 if kind == "claw" else 2.75),
		"reach": 3.05 if kind == "spear" else (1.70 if kind == "claw" else 2.35),
		"turn": 6.5 if kind == "spear" else (11.0 if kind == "claw" else 8.0),
		"run_speed": 4.3 if kind == "hero" else 3.9,
				"range": 2.72 if kind == "spear" else (1.28 if kind == "claw" else 1.95),
		"armor": 0.12 if kind == "spear" else (0.08 if kind == "hero" else 0.0),
		"inertia_vel": Vector3.ZERO, "recover_t": 0.0, "ang_vel": 0.0, "prev_rot": rot_y,
		"feint_t": rng.randf_range(0.8, 1.8), "feint_dir": 1.0,
	}
	# 头顶名牌+血条 (Label3D 广告牌, 只敌人红名)
	var lab := Label3D.new()
	lab.text = ename
	lab.font = font
	lab.font_size = 64
	lab.pixel_size = 0.0028
	lab.modulate = Color(0.72, 0.98, 0.95) if kind == "hero" else Color(1.0, 0.42, 0.38)
	lab.outline_size = 10
	lab.outline_modulate = Color(0, 0, 0, 0.85)
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.no_depth_test = true
	add_child(lab)
	e["label"] = lab
	var bar := Label3D.new()
	bar.font = font
	bar.font_size = 48
	bar.pixel_size = 0.0024
	bar.modulate = Color(0.35, 0.92, 0.72) if kind == "hero" else Color(0.92, 0.30, 0.26)
	bar.outline_size = 8
	bar.outline_modulate = Color(0, 0, 0, 0.85)
	bar.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bar.no_depth_test = true
	add_child(bar)
	e["bar"] = bar
	entities.append(e)
	if kind == "hero":
		hero_e = e
	apply_pose(e, p)
	return e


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
	build_game_hud()

# ---------- 入口 / 截图 ----------

func _ready() -> void:
	rng.seed = 20261222
	var args := OS.get_cmdline_user_args()
	clinic_close = "--clinic" in args
	demo = "--demo" in args
	weapon_test = "--weapontest" in args
	v05_test = "--v05test" in args or "--speedtest" in args
	v06_test = "--v06test" in args
	v07_test = "--v07test" in args
	v08_test = "--v08test" in args
	v09_test = "--v09test" in args
	v10_test = "--v10test" in args
	demo09 = "--demo09" in args
	demo10 = "--demo10" in args
	demo3v3 = "--demo3v3" in args
	demo07 = "--demo07" in args
	demo08 = "--demo08" in args
	if demo07 or demo08:
		demo = true
	if "--speedtest" in args:
		v05_step = 14
	if "--closeup" in args: shot_kind = "closeup"
	elif "--floattext" in args: shot_kind = "floattext"
	elif "--bandageshot" in args: shot_kind = "bandage"
	elif "--signshot" in args: shot_kind = "sign"
	elif "--daggershot" in args: shot_kind = "dagger"
	elif "--shieldshot" in args: shot_kind = "shield"
	elif "--panorama" in args: shot_kind = "panorama"
	elif "--weaponshop" in args: shot_kind = "weaponshop"
	elif "--cyber" in args: shot_kind = "cyber"
	elif "--ruins" in args: shot_kind = "ruins"
	elif "--spinshot" in args: shot_kind = "spin"
	elif "--stance" in args: shot_kind = "stance"
	elif "--menushot" in args: shot_kind = "menu"
	elif "--herofull" in args: shot_kind = "herofull"
	elif "--heroclose" in args: shot_kind = "heroclose"
	elif "--herokatana" in args: shot_kind = "herokatana"
	elif "--herodagger" in args: shot_kind = "herodagger"
	for a2 in args:
		if a2.begins_with("--v08shot="): shot_kind = "v08" + a2.trim_prefix("--v08shot=")
		if a2.begins_with("--v09shot="): shot_kind = "v09" + a2.trim_prefix("--v09shot=")
		if a2.begins_with("--v10shot="): shot_kind = "v10" + a2.trim_prefix("--v10shot=")
	if weapon_test or v05_test or v06_test or v07_test or v08_test or v09_test or v10_test:
		base_time_scale = 2.5
		Engine.time_scale = 2.5
	shot_combat = "--combat" in args
	var quality_arg := -1
	for a in args:
		if a.begins_with("--weapon="):
			shot_weapon = a.trim_prefix("--weapon=")
		elif a.begins_with("--quality="):
			var qv := a.trim_prefix("--quality=")
			quality_arg = 0 if qv in ["0", "fast", "极速"] else 1
	for a in args:
		if a.begins_with("--capture="):
			capture_dir = a.trim_prefix("--capture=")
		elif a.begins_with("--shot="):
			shot_mode = a.trim_prefix("--shot=")
	font = load("res://assets/font_sc.otf") as FontFile
	# v0.7 乱码根修: 子集补全全部用字(简+繁招牌), 默认字体也指向它, 不靠系统回退
	ThemeDB.fallback_font = font
	ThemeDB.fallback_font_size = 18
	print("[font] glyphs_check 爪=", font.has_char(0x722A), " 燒=", font.has_char(0x71D2),
		" 當=", font.has_char(0x7576), " 義=", font.has_char(0x7FA9), " ¥=", font.has_char(0xA5))
	neon_font = FontVariation.new()
	neon_font.base_font = font
	neon_font.variation_embolden = 0.45 # 招牌字加粗, 笔画圆润像霓虹灯管
	build_audio()
	build_environment()
	build_district_v10() # v0.10 灰盒重布: 70x45宽街环路+支路+三空地 (复用现有美术件)
	build_nav() # 碰撞网格寻路图 (障碍表齐全后生成)
	build_exits_v10() # 双出口街口标记+暗巷微光
	batch_static() # v0.7 静态合批 (演员构建前, 只合场景)
	omni(self, Vector3(0.0, 3.4, 0.0), Color(1.0, 0.72, 0.46), 0.50, 14.0) # 全局暖洗压低, 摊位/霓虹点光保留
	# v0.5 光区染色: 西侧品红霓虹区 + 东侧诊所青光延伸, 人物走入即被染色
	omni(self, Vector3(-9.0, 2.3, 2.0), Color(1.0, 0.36, 0.55), 1.05, 7.0)
	omni(self, Vector3(8.4, 2.2, 0.0), Color(0.40, 0.92, 0.86), 0.85, 6.5)
	build_actors()
	build_hud()
	apply_quality(quality_arg if quality_arg >= 0 else detect_quality(),
		quality_arg >= 0)
	if capture_dir != "":
		for n in get_children():
			if n is DirectionalLight3D:
				(n as DirectionalLight3D).shadow_enabled = false
			if n is WorldEnvironment:
				(n as WorldEnvironment).environment.glow_enabled = false
	if shot_mode != "" and shot_kind != "":
		if shot_weapon != "":
			switch_weapon(shot_weapon, true)
		setup_shot_kind()
	elif shot_mode != "":
		if shot_weapon != "":
			switch_weapon(shot_weapon, true)
		if shot_combat:
			# 战斗近景: 主角在西侧品红霓虹光区出招瞬间, 看环境光染色
			(hero_e["rig"] as Rig).position = Vector3(-6.6, 0, 3.5)
			(hero_e["rig"] as Rig).rotation.y = -1.15
			(entities[1]["rig"] as Rig).position = Vector3(-8.0, 0, 2.3)
			(entities[1]["rig"] as Rig).rotation.y = 1.85
			entities[1]["aggro"] = true
			(entities[2]["rig"] as Rig).position = Vector3(-4.8, 0, 1.1)
			(entities[2]["rig"] as Rig).rotation.y = -0.7
			entities[2]["aggro"] = true
			cam_target = Vector3(-6.3, 0.7, 2.5)
			cam_ortho = 7.2
		else:
			# 全景: 主角站在面馆暖光与诊所青光之间, 两敌人对峙
			(hero_e["rig"] as Rig).position = Vector3(2.7, 0, -2.1)
			(hero_e["rig"] as Rig).rotation.y = -2.35
			(entities[1]["rig"] as Rig).position = Vector3(-0.6, 0, -0.7)
			(entities[1]["rig"] as Rig).rotation.y = 1.05
			entities[1]["aggro"] = true
			(entities[2]["rig"] as Rig).position = Vector3(6.1, 0, 0.9)
			(entities[2]["rig"] as Rig).rotation.y = -2.2
			entities[2]["aggro"] = true
			cam_target = Vector3(1.6, 0.6, -1.6)
			cam_ortho = 10.9
	elif clinic_close:
		cam_target = Vector3(6.15, 1.05, -5.55)
		cam_ortho = 5.4
	else:
		cam_target = Vector3(clampf((hero_e["rig"] as Rig).position.x, -31.0, 31.0), 0.6, clampf((hero_e["rig"] as Rig).position.z, -19.0, 19.0))
		cam_ortho = 9.9
	set_camera(cam_target, cam_ortho)
	for e in entities:
		apply_pose(e, pose_guard(e["kind"]))
	if shot_mode != "" and shot_combat:
		apply_pose(hero_e, hero_moves()[0]["strike"])
		apply_pose(entities[1], pose_parry(entities[1]["kind"]))
		spawn_float(hero_e, "面", Color(1, 1, 1))
		spawn_float(entities[1], "格挡", Color(0.45, 0.95, 0.95))
	if shot_mode != "" and shot_kind == "floattext":
		apply_pose(hero_e, hero_moves()[0]["strike"])
		apply_pose(entities[1], pose_parry(entities[1]["kind"]))
		spawn_float(hero_e, "面", Color(1, 1, 1))
		spawn_float(entities[1], "格挡", Color(0.45, 0.95, 0.95))
		spawn_float(entities[2], "电弧突刺", Color(1, 1, 1))
	if shot_mode != "" and shot_kind == "shield":
		apply_pose(hero_e, shield_moves()[0]["strike"])
		apply_pose(entities[1], pose_hit("claw"))
		spawn_float(hero_e, "盾击", Color(1, 1, 1))
		spawn_float(entities[1], "-16", Color(1.0, 0.55, 0.48))
	if shot_mode != "" and shot_kind == "dagger":
		apply_pose(hero_e, pose_guard("hero"))
	if shot_mode != "" and shot_kind == "bandage":
		hero_e["state"] = "bandage"
		hero_e["act"] = {"type": "bandage", "t": 1.4, "dur": 3.2}
		apply_pose(hero_e, pose_bandage_at(1.4))
		update_bandage_ring(hero_e, 0.44)
		set_hero_weapon_visible(false)
	if shot_mode != "" and shot_kind == "spin":
		# 切落余势帧: 转体过半+刹步卸力姿态
		(hero_e["rig"] as Rig).rotation.y = 0.9 + PI * 1.25
		apply_pose(hero_e, blend_pose(hero_moves()[4]["strike"], pose_brake("hero", 1.0), 0.55))
		spawn_float(hero_e, "切落", Color(1, 1, 1))
	if shot_mode != "" and shot_kind == "stance":
		apply_pose(hero_e, pose_walk("hero", 1.1, false))
		apply_pose(entities[1], pose_walk("claw", 3.4, false))
	if shot_mode != "" and shot_kind == "menu":
		money = 180
		open_shop("weapon")
	if shot_mode != "" and shot_kind == "closeup":
		apply_pose(hero_e, pose_guard("hero"))
		apply_pose(entities[1], pose_guard("claw"))
		apply_pose(entities[2], pose_guard("spear"))
	if shot_mode != "" and shot_kind.begins_with("v08"):
		match shot_kind:
			"v08idle":
				apply_pose(hero_e, pose_guard("hero"))
			"v08walk":
				apply_pose(hero_e, pose_walk("hero", 1.1, false))
			"v08strike":
				apply_pose(hero_e, hero_moves()[0]["strike"])
				apply_pose(entities[1], pose_parry(entities[1]["kind"]))
				spawn_float(hero_e, "面", Color(1, 1, 1))
			"v08bandage":
				hero_e["state"] = "bandage"
				hero_e["act"] = {"type": "bandage", "t": 1.4, "dur": 3.2}
				apply_pose(hero_e, pose_bandage_at(1.4))
				update_bandage_ring(hero_e, 0.44)
				set_hero_weapon_visible(false)
				spawn_float(hero_e, "包扎", Color(0.75, 1.0, 0.88))
			"v08block":
				apply_pose(hero_e, pose_parry("hero"))
				apply_pose(entities[1], enemy_moves("claw")[0]["strike"])
				spawn_float(hero_e, "格挡", Color(0.45, 0.95, 0.95))
			"v08katana", "v08katanaclose":
				switch_weapon("katana", true)
				apply_pose(hero_e, pose_guard("hero"))
				spawn_float(hero_e, "中段构", Color(0.75, 0.95, 0.90))
			"v08katanamen":
				switch_weapon("katana", true)
				apply_pose(hero_e, katana_moves()[0]["strike"])
				apply_pose(entities[1], pose_parry(entities[1]["kind"]))
				spawn_float(hero_e, "面", Color(1, 1, 1))
			"v08blockshield":
				switch_weapon("shield", true)
				apply_pose(hero_e, pose_parry("hero"))
				apply_pose(entities[1], enemy_moves("claw")[0]["strike"])
				spawn_float(hero_e, "格挡", Color(0.45, 0.95, 0.95))
	if shot_mode != "":
		await get_tree().process_frame
		await get_tree().process_frame
		pose_all()
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(shot_mode)
		print("SHOT_SAVED ", shot_mode, " ", img.get_size())
		get_tree().quit()

# ---------- 玩法层 v0.3-3d: 点击移动 / 自动交战 / 包扎 / 搜刮 ----------
var entities: Array = []
var npcs: Array = []
var hero_e: Dictionary = {}
var hero_ring: MeshInstance3D
var stance := "防反"
# 六武器: 太刀/电弧长矛/双匕/双手重刃(慢重破防)/单手直刃(均衡精准)/剑盾(格挡最强)
var hero_weapon := "katana"
var hero_weapon_nodes := {}
var hero_scabbard: MeshInstance3D
var hero_scabbard_base := Vector3.ZERO
var hero_scabbard_base_q := Quaternion.IDENTITY
var weapon_btns := {}
# v0.5 手感参数移植《旷野余烬》godot-sample/scripts/main.gd:
# maai 间合 L14636-14653 / atk_range L14808 / reach L14229-14247 /
# turn L14593 / slide+circle L14662-14680 / cd _choose_act L12475-12487
const WEAPON_STATS := {
	"katana": {"name": "太刀", "maai": 1.95, "atk_range": 2.75, "reach": 2.35, "turn": 8.0,
		"cool_mult": 1.0, "parry": 0.05, "dodge": 0.16, "speed": 1.0, "desc": "均衡六招"},
	"spear": {"name": "电弧长矛", "maai": 2.72, "atk_range": 3.30, "reach": 3.05, "turn": 6.5,
		"cool_mult": 0.82, "parry": 0.12, "dodge": 0.10, "speed": 0.95, "desc": "长距慢攻"},
	"daggers": {"name": "双匕", "maai": 1.28, "atk_range": 1.95, "reach": 1.70, "turn": 11.0,
		"cool_mult": 0.58, "parry": -0.14, "dodge": 0.30, "speed": 1.08, "desc": "贴身快攻"},
	"great": {"name": "双手重刃", "maai": 2.20, "atk_range": 2.75, "reach": 2.60, "turn": 6.8,
		"cool_mult": 1.28, "parry": 0.02, "dodge": 0.08, "speed": 0.92, "desc": "慢重破防"},
	"single": {"name": "单手直刃", "maai": 1.95, "atk_range": 2.75, "reach": 2.35, "turn": 9.5,
		"cool_mult": 0.85, "parry": 0.10, "dodge": 0.20, "speed": 1.04, "desc": "均衡精准"},
	"shield": {"name": "剑盾", "maai": 1.80, "atk_range": 2.60, "reach": 2.35, "turn": 7.2,
		"cool_mult": 1.05, "parry": 0.28, "dodge": 0.06, "speed": 0.94, "desc": "格挡最强"},
}
var money := 60
var parts := 0
var bandages := 2
var auto_suppress_t := 0.0 # v0.8 玩家点击地面/搜刮后的自动对峙抑制窗(撤退覆盖)
var auto_engage_count := 0
var gait_audit := {"sum": 0.0, "n": 0, "max": 0.0} # 支撑脚世界漂移速度采样(m/s)
var cam_target := Vector3(2.0, 0.6, -2.0)
var cam_ortho := 9.9
var game_t := 0.0
var demo := false
var demo_step := 0
var demo_t := 0.0
var capture_dir := ""
var capture_acc := 0.0
var capture_idx := 0
var shot_mode := ""
var shot_weapon := ""
var shot_combat := false
var weapon_test := false
var test_step := 0
var test_t := 0.0
var test_log: Array = []
var log_lines: Array = []
var hud_hp: ColorRect
var hud_status: Label
var hud_log: Label
var hud_money: Label
var stance_btns := {}
var sparks: Array = []
var floaters: Array = []
var float_count := 0
var hitstop_until_msec := 0
var base_time_scale := 1.0
var audio_unlocked := false
var sfx_variants := {}
var sfx_players: Array = []
var sfx_ui_players: Array = []
var sfx_next := 0
var sfx_last_variant := {}
var sfx_cat_cooldown := {}
var sfx_played := {}
var sfx_event_log: Array = [] # [game_t, cat, variant_idx, vol_db, pitch] 录像混音用
var hero_prof := 1 # 0新手 1熟练 2高手 (默认中间档)
var enemy_prof := 1
const PROF_NAMES := ["新手", "熟练", "高手"]
var prof_btns := {}
var stats := {"hero_attacks": 0, "enemy_attacks": 0, "hero_parry": 0, "hero_block": 0,
	"hero_dodge": 0, "enemy_parry": 0, "enemy_block": 0, "enemy_dodge": 0,
	"hero_dmg": 0.0, "enemy_dmg": 0.0, "interrupts": 0, "respawns": 0, "counters": 0}
var min_pair_dist := 99.0
var min_pair_sum := 0.0
var pair_samples := 0
var v05_test := false
var v06_test := false
var v06_step := 0
var v06_t := 0.0
var v06_log: Array = []
var v06_weapons := ["katana", "spear", "daggers", "great", "single", "shield"]
var v06_wi := 0
var cam_zoom := 1.0 # 0.7-1.8x, ortho=9.9/zoom
var cam_pan := Vector3.ZERO
var game_speed := 1.0 # 0暂停/0.5/1/2
var speed_btns := {}
var touch_points := {}
var press_pos := Vector2.ZERO
var press_time := 0.0
var dragging := false
var pinch_dist := 0.0
var touch_mode := "none" # none/maybe_tap/pan/pinch/wait_release
var pinch_center := Vector2.ZERO
var pinch_start_dist := 0.0
var pinch_start_zoom := 1.0
var last_drag_pos := Vector2.ZERO
var touch_misinput := 0 # 验收: 平移/捏合误触指令计数
var shot_kind := ""
var hero_respawn_t := -1.0 # v0.6 死亡立刻重生倒计时 (0.9s 倒地+黑闪)
var respawn_flash: ColorRect
var hud_layer: CanvasLayer
var stats_hero_respawns := 0
var bandage_ring: MeshInstance3D
var bandage_lab: Label3D
const OBSTACLES := [] # v0.10 旧布局碰撞表清空, 全部由新布局 add_obstacle 生成
func add_obstacle(r: Rect2) -> void:
	obstacles.append(r)

## v0.8 根修后仰/格挡脱节: 招式/格挡姿态的默认骨架必须是戒备蹲姿高度,
## 旧版 P() 以 stand_pose(躯干1.14/头1.62/肩1.48) 为底, 而戒备是
## (1.05/1.52/1.42)+髋0.88; 只改 torso_rot/手臂的姿态会让躯干/头/肩
## 模型整体上浮后仰、与低髋脱节。NPC 站姿仍用 stand_pose 不受影响。
func pose_base() -> Dictionary:
	return {
		"hips": Vector3(0, 0.88, 0), "torso": Vector3(0, 1.05, 0.03), "head": Vector3(0, 1.52, 0.07),
		"torso_rot": Vector3(0.14, -0.38, 0.05), "head_rot": Vector3(0.04, 0.32, 0),
		"sh_r": Vector3(0.24, 1.40, 0.04), "el_r": Vector3(0.34, 0.98, 0.16), "wr_r": Vector3(0.043, 1.035, 0.335),
		"sh_l": Vector3(-0.24, 1.40, 0.05), "el_l": Vector3(-0.30, 0.94, 0.10), "wr_l": Vector3(0.050, 0.974, 0.177),
		"hip_r": Vector3(0.11, 0.86, -0.02), "knee_r": Vector3(0.23, 0.47, -0.17), "ank_r": Vector3(0.31, 0.09, -0.44),
		"hip_l": Vector3(-0.11, 0.86, 0.03), "knee_l": Vector3(-0.17, 0.50, 0.27), "ank_l": Vector3(-0.16, 0.09, 0.40),
		"foot_rot_r": Vector3.ZERO, "foot_rot_l": Vector3.ZERO,
	}
func P(over: Dictionary) -> Dictionary:
	var p := pose_base()
	p.merge(over, true)
	return p

func switch_weapon(kind: String, silent := false) -> void:
	if not WEAPON_STATS.has(kind) or hero_e.is_empty():
		return
	hero_weapon = kind
	var rig: Rig = hero_e["rig"]
	for k in hero_weapon_nodes.keys():
		for n in hero_weapon_nodes[k]:
			if n != null:
				(n as Node3D).visible = k == kind and hero_e["state"] != "bandage"
	rig.sword = hero_weapon_nodes[kind][0]
	rig.dagger2 = hero_weapon_nodes[kind][1]
	rig.weapon = {"katana": 1, "spear": 5, "daggers": 4, "great": 1, "single": 2, "shield": 3}[kind]
	hero_e["maai"] = float(WEAPON_STATS[kind]["maai"])
	hero_e["atk_range"] = float(WEAPON_STATS[kind]["atk_range"])
	hero_e["reach"] = float(WEAPON_STATS[kind]["reach"])
	hero_e["turn"] = float(WEAPON_STATS[kind]["turn"])
	hero_e["range"] = float(WEAPON_STATS[kind]["maai"])
	if hero_e["act"].is_empty() and hero_e["state"] != "bandage":
		apply_pose(hero_e, pose_guard("hero"))
	if not silent:
		unlock_audio()
		play_sfx("draw", -9.0, 1.0, (hero_e["rig"] as Rig).position + Vector3(0, 1.1, 0))
		log_msg("换武器：%s（%s）" % [WEAPON_STATS[kind]["name"], WEAPON_STATS[kind]["desc"]])
	refresh_hud()

func pose_guard(kind: String) -> Dictionary:
	if kind == "hero" and hero_weapon != "katana":
		kind = "hero_" + hero_weapon
	match kind:
		"claw":
			return P({"hips": Vector3(0, 0.86, 0), "torso": Vector3(0, 1.03, 0.06), "head": Vector3(0, 1.50, 0.10),
				"torso_rot": Vector3(0.22, -0.30, 0.06), "head_rot": Vector3(0.02, 0.24, 0),
				"sh_r": Vector3(0.24, 1.40, 0.02), "el_r": Vector3(0.42, 1.10, -0.08), "wr_r": Vector3(0.34, 0.94, 0.24),
				"sh_l": Vector3(-0.24, 1.40, 0.04), "el_l": Vector3(-0.40, 1.14, 0.24), "wr_l": Vector3(-0.20, 1.06, 0.46),
				"hip_r": Vector3(0.11, 0.84, -0.02), "knee_r": Vector3(0.25, 0.44, -0.24), "ank_r": Vector3(0.37, 0.09, -0.42),
				"hip_l": Vector3(-0.11, 0.84, 0.03), "knee_l": Vector3(-0.17, 0.48, 0.30), "ank_l": Vector3(-0.15, 0.09, 0.48),
				"grip": Vector3(0.34, 0.94, 0.24), "blade_dir": Vector3(0.15, -0.30, 0.94),
				"grip2": Vector3(-0.20, 1.06, 0.46), "blade_dir2": Vector3(-0.10, -0.20, 0.97)})
		"spear":
			return P({"hips": Vector3(0, 0.90, 0), "torso": Vector3(0, 1.07, 0.03), "head": Vector3(0, 1.54, 0.06),
				"torso_rot": Vector3(0.12, -0.42, 0.02), "head_rot": Vector3(0.03, 0.34, 0),
				"sh_r": Vector3(0.25, 1.44, 0), "el_r": Vector3(0.40, 1.16, -0.14), "wr_r": Vector3(0.26, 1.02, 0.10),
				"sh_l": Vector3(-0.25, 1.44, 0.03), "el_l": Vector3(-0.34, 1.20, 0.30), "wr_l": Vector3(-0.02, 1.16, 0.58),
				"hip_r": Vector3(0.12, 0.88, -0.02), "knee_r": Vector3(0.24, 0.46, -0.20), "ank_r": Vector3(0.33, 0.09, -0.46),
				"hip_l": Vector3(-0.12, 0.88, 0.03), "knee_l": Vector3(-0.18, 0.50, 0.28), "ank_l": Vector3(-0.17, 0.09, 0.44),
				"grip": Vector3(0.26, 1.02, 0.10), "blade_dir": Vector3(-0.10, 0.16, 0.98)})
		"hero_spear":
			return P({"hips": Vector3(0, 0.90, 0), "torso": Vector3(0, 1.07, 0.03), "head": Vector3(0, 1.54, 0.06),
				"torso_rot": Vector3(0.12, -0.42, 0.02), "head_rot": Vector3(0.03, 0.34, 0),
				"sh_r": Vector3(0.25, 1.44, 0), "el_r": Vector3(0.40, 1.16, -0.14), "wr_r": Vector3(0.26, 1.02, 0.10),
				"sh_l": Vector3(-0.25, 1.44, 0.03), "el_l": Vector3(-0.34, 1.20, 0.30), "wr_l": Vector3(-0.02, 1.16, 0.58),
				"hip_r": Vector3(0.12, 0.88, -0.02), "knee_r": Vector3(0.24, 0.46, -0.20), "ank_r": Vector3(0.33, 0.09, -0.46),
				"hip_l": Vector3(-0.12, 0.88, 0.03), "knee_l": Vector3(-0.18, 0.50, 0.28), "ank_l": Vector3(-0.17, 0.09, 0.44),
				"grip": Vector3(0.26, 1.02, 0.10), "blade_dir": Vector3(-0.10, 0.16, 0.98)})
		"hero_daggers":
			# 双匕低位反握戒备: 双手一前一后贴身, 刃尖朝前下
			return P({"hips": Vector3(0, 0.84, 0), "torso": Vector3(0, 1.01, 0.06), "head": Vector3(0, 1.48, 0.10),
				"torso_rot": Vector3(0.24, -0.30, 0.06), "head_rot": Vector3(0.02, 0.22, 0),
				"sh_r": Vector3(0.24, 1.40, 0.02), "el_r": Vector3(0.40, 1.12, 0.16), "wr_r": Vector3(0.26, 1.08, 0.46),
				"sh_l": Vector3(-0.24, 1.40, 0.04), "el_l": Vector3(-0.38, 1.14, 0.02), "wr_l": Vector3(-0.24, 1.16, 0.30),
				"hip_r": Vector3(0.11, 0.82, -0.02), "knee_r": Vector3(0.24, 0.44, -0.22), "ank_r": Vector3(0.35, 0.09, -0.44),
				"hip_l": Vector3(-0.11, 0.82, 0.03), "knee_l": Vector3(-0.18, 0.46, 0.30), "ank_l": Vector3(-0.16, 0.09, 0.48),
				"grip": Vector3(0.26, 1.08, 0.46), "blade_dir": Vector3(0.12, -0.28, 0.95),
				"grip2": Vector3(-0.24, 1.16, 0.30), "blade_dir2": Vector3(-0.14, -0.18, 0.97)})
		"hero_great":
			# 双手重刃: 双手握长柄斜举过肩, 沉肩蓄势
			return P({"hips": Vector3(0, 0.86, 0), "torso": Vector3(0, 1.04, 0.02), "head": Vector3(0, 1.52, 0.06),
				"torso_rot": Vector3(0.10, -0.48, 0.08), "head_rot": Vector3(0.02, 0.40, 0),
				"sh_r": Vector3(0.24, 1.42, 0.0), "el_r": Vector3(0.48, 1.30, 0.10), "wr_r": Vector3(0.36, 1.48, 0.30),
				"sh_l": Vector3(-0.24, 1.42, 0.03), "el_l": Vector3(-0.30, 1.24, 0.28), "wr_l": Vector3(0.30, 1.36, 0.20),
				"hip_r": Vector3(0.12, 0.84, -0.02), "knee_r": Vector3(0.26, 0.46, -0.20), "ank_r": Vector3(0.34, 0.09, -0.46),
				"hip_l": Vector3(-0.12, 0.84, 0.03), "knee_l": Vector3(-0.18, 0.48, 0.28), "ank_l": Vector3(-0.17, 0.09, 0.44),
				"grip": Vector3(0.36, 1.48, 0.30), "blade_dir": Vector3(-0.35, 0.82, 0.45)})
		"hero_single":
			# 单手直刃击剑架势: 持剑手前探指敌, 非持剑手护右胸掌心朝己
			return P({"hips": Vector3(0, 0.88, 0), "torso": Vector3(0, 1.05, 0.03), "head": Vector3(0, 1.53, 0.07),
				"torso_rot": Vector3(0.10, -0.62, 0.04), "head_rot": Vector3(0.02, 0.52, 0),
				"sh_r": Vector3(0.24, 1.43, 0.02), "el_r": Vector3(0.38, 1.30, 0.30), "wr_r": Vector3(0.26, 1.34, 0.62),
				"sh_l": Vector3(-0.24, 1.43, 0.03), "el_l": Vector3(-0.40, 1.18, 0.10), "wr_l": Vector3(0.02, 1.36, 0.24),
				"hip_r": Vector3(0.11, 0.86, -0.02), "knee_r": Vector3(0.22, 0.47, -0.18), "ank_r": Vector3(0.30, 0.09, -0.46),
				"hip_l": Vector3(-0.11, 0.86, 0.03), "knee_l": Vector3(-0.17, 0.50, 0.30), "ank_l": Vector3(-0.16, 0.09, 0.46),
				"grip": Vector3(0.26, 1.34, 0.62), "blade_dir": Vector3(-0.06, 0.14, 0.99)})
		"hero_shield":
			# 剑盾: 左手盾封中线护身, 右手短刃盾缘后就位
			return P({"hips": Vector3(0, 0.86, 0), "torso": Vector3(0, 1.04, 0.04), "head": Vector3(0, 1.52, 0.08),
				"torso_rot": Vector3(0.16, -0.42, 0.04), "head_rot": Vector3(0.03, 0.36, 0),
				"sh_r": Vector3(0.24, 1.42, 0.0), "el_r": Vector3(0.44, 1.20, 0.14), "wr_r": Vector3(0.34, 1.30, 0.42),
				"sh_l": Vector3(-0.24, 1.42, 0.04), "el_l": Vector3(-0.36, 1.16, 0.26), "wr_l": Vector3(-0.10, 1.24, 0.52),
				"hip_r": Vector3(0.12, 0.84, -0.02), "knee_r": Vector3(0.25, 0.46, -0.20), "ank_r": Vector3(0.33, 0.09, -0.46),
				"hip_l": Vector3(-0.12, 0.84, 0.03), "knee_l": Vector3(-0.18, 0.48, 0.28), "ank_l": Vector3(-0.17, 0.09, 0.44),
				"grip": Vector3(0.34, 1.30, 0.42), "blade_dir": Vector3(-0.25, 0.55, 0.80),
				"grip2": Vector3(-0.10, 1.24, 0.60), "blade_dir2": Vector3(0.05, 0.18, 0.98)})
		_:
			# 太刀中段构(剑道基本架势): 双手握柄右手近护手左手柄尾间距一拳,
			# 刀尖指对手咽喉高度(尖y约1.40), 右足前左足后摺足, 沉肩屈膝
			return P({"hips": Vector3(0, 0.88, 0), "torso": Vector3(0, 1.04, 0.04), "head": Vector3(0, 1.51, 0.08),
				"torso_rot": Vector3(0.10, -0.18, 0.02), "head_rot": Vector3(0.02, 0.10, 0),
				"sh_r": Vector3(0.24, 1.40, 0.04), "el_r": Vector3(0.34, 0.98, 0.16), "wr_r": Vector3(0.043, 1.035, 0.335),
				"sh_l": Vector3(-0.24, 1.40, 0.05), "el_l": Vector3(-0.30, 0.94, 0.10), "wr_l": Vector3(0.050, 0.974, 0.177),
				"hip_r": Vector3(0.11, 0.86, 0.02), "knee_r": Vector3(0.16, 0.50, 0.22), "ank_r": Vector3(0.17, 0.09, 0.36),
				"hip_l": Vector3(-0.11, 0.86, -0.02), "knee_l": Vector3(-0.15, 0.48, -0.18), "ank_l": Vector3(-0.16, 0.10, -0.38),
				"grip": Vector3(0.04, 1.06, 0.40), "blade_dir": Vector3(-0.04, 0.36, 0.93)})

## v0.8 步态防滑: 支撑脚在 stance 期沿步向线性后移, 相对速度严格等于
## 移速(2*amp = 移速*stance时长); 步频x步幅=移速, 速度变步频步幅同步。
## step_dir 为速度在人物局部的方向(侧移/后退碎步脚也朝步向落)。
func _foot_cycle(phase: float, offset: float, amp: float, stance_frac: float, lift: float) -> Vector3:
	# 返回 (沿步向位移, 脚高, 摆动系数0..1)
	var u := fposmod(phase / TAU + offset, 1.0)
	if u < stance_frac:
		return Vector3(amp * (1.0 - 2.0 * u / stance_frac), 0.09, 0.0)
	var k := (u - stance_frac) / (1.0 - stance_frac)
	return Vector3(amp * (-1.0 + 2.0 * smoother(k)), 0.09 + lift * sin(k * PI), sin(k * PI))

func pose_walk(kind: String, phase: float, run: bool, amp := -1.0, step_dir := Vector2(0, 1), stance_frac := -1.0) -> Dictionary:
	var s := sin(phase)
	var c := cos(phase)
	if amp < 0.0:
		amp = 0.52 if run else 0.40
	if stance_frac < 0.0:
		stance_frac = 0.38 if run else 0.52
	var lift := 0.20 if run else 0.11
	var bob := absf(c) * (0.055 if run else 0.03)
	var p := pose_guard(kind)
	p["hips"] = Vector3(0, (0.90 if run else 0.93) + bob, 0)
	p["torso"] = Vector3(0, 1.08 + bob, 0.05 if run else 0.02)
	p["head"] = Vector3(0, 1.55 + bob, 0.07)
	p["hip_r"] = Vector3(0.11, 0.90 + bob, 0)
	p["hip_l"] = Vector3(-0.11, 0.90 + bob, 0)
	var fr := _foot_cycle(phase, 0.0, amp, stance_frac, lift)
	var fl := _foot_cycle(phase, 0.5, amp, stance_frac, lift)
	var sd := step_dir.normalized() if step_dir.length() > 0.01 else Vector2(0, 1)
	p["ank_r"] = Vector3(0.15 + sd.x * fr.x, fr.y, sd.y * fr.x)
	p["ank_l"] = Vector3(-0.15 + sd.x * fl.x, fl.y, sd.y * fl.x)
	p["knee_r"] = Vector3(0.13 + sd.x * (fr.x * 0.62 + fr.z * 0.10), 0.50 + fr.z * 0.12, sd.y * (fr.x * 0.62 + fr.z * 0.10))
	p["knee_l"] = Vector3(-0.13 + sd.x * (fl.x * 0.62 + fl.z * 0.10), 0.50 + fl.z * 0.12, sd.y * (fl.x * 0.62 + fl.z * 0.10))
	p["foot_rot_r"] = Vector3(clampf(-c, -1, 1) * 0.35, 0, 0)
	p["foot_rot_l"] = Vector3(clampf(c, -1, 1) * 0.35, 0, 0)
	if kind == "hero":
		var sway := s * 0.03
		if hero_weapon == "spear":
			# 长矛斜扛前指随步伐微晃, 双手握杆
			p["wr_r"] = Vector3(0.27, 1.04 + bob, 0.12)
			p["wr_l"] = Vector3(-0.02, 1.17 + bob, 0.56)
			p["el_r"] = Vector3(0.41, 1.14, -0.10 + sway)
			p["el_l"] = Vector3(-0.34, 1.20, 0.28 - sway)
			p["grip"] = p["wr_r"]
			p["blade_dir"] = Vector3(-0.10, 0.22, 0.97)
		elif hero_weapon == "daggers":
			# 双匕低位随跑摆动
			p["wr_r"] = Vector3(0.28, 1.02 + bob, 0.42 + sway)
			p["wr_l"] = Vector3(-0.26, 1.10 + bob, 0.28 - sway)
			p["el_r"] = Vector3(0.41, 1.10, 0.14 + sway)
			p["el_l"] = Vector3(-0.38, 1.12, 0.02 - sway)
			p["grip"] = p["wr_r"]
			p["blade_dir"] = Vector3(0.12, -0.24, 0.96)
			p["grip2"] = p["wr_l"]
			p["blade_dir2"] = Vector3(-0.14, -0.14, 0.98)
		elif hero_weapon == "great":
			p["wr_r"] = Vector3(0.34, 1.34 + bob, 0.30)
			p["wr_l"] = Vector3(0.28, 1.24 + bob, 0.20)
			p["el_r"] = Vector3(0.47, 1.20, 0.10 + sway)
			p["el_l"] = Vector3(-0.30, 1.14, 0.26 - sway)
			p["grip"] = p["wr_r"]
			p["blade_dir"] = Vector3(-0.30, 0.72, 0.55)
		elif hero_weapon == "single":
			p["wr_r"] = Vector3(0.26, 1.26 + bob, 0.56)
			p["wr_l"] = Vector3(0.02, 1.30 + bob, 0.24)
			p["el_r"] = Vector3(0.38, 1.22, 0.26 + sway)
			p["el_l"] = Vector3(-0.39, 1.12, 0.10 - sway)
			p["grip"] = p["wr_r"]
			p["blade_dir"] = Vector3(-0.06, 0.20, 0.98)
		elif hero_weapon == "shield":
			p["wr_r"] = Vector3(0.33, 1.22 + bob, 0.40)
			p["wr_l"] = Vector3(-0.10, 1.18 + bob, 0.50)
			p["el_r"] = Vector3(0.43, 1.14, 0.12 + sway)
			p["el_l"] = Vector3(-0.35, 1.10, 0.24 - sway)
			p["grip"] = p["wr_r"]
			p["blade_dir"] = Vector3(-0.22, 0.48, 0.82)
			p["grip2"] = Vector3(-0.10, 1.18 + bob, 0.58)
			p["blade_dir2"] = Vector3(0.05, 0.18, 0.98)
		else:
			# 太刀步行保持中段构: 双手握柄不离, 刀尖前指随步伐微晃
			p["grip"] = Vector3(0.04, 1.04 + bob, 0.38)
			p["blade_dir"] = Vector3(-0.04, 0.34, 0.94)
			p["wr_r"] = Vector3(0.043, 1.016 + bob, 0.314)
			p["wr_l"] = Vector3(0.050, 0.958 + bob, 0.154)
			p["el_r"] = Vector3(0.34, 0.97, 0.15 + sway)
			p["el_l"] = Vector3(-0.30, 0.93, 0.09 - sway)
	return p

const MOVE_TIER := {"面": 0, "小手": 0, "突刺": 0, "胴": 1, "摺上打手": 1, "切落": 2,
	"电弧突刺": 0, "长矛横扫": 0, "挑击": 1, "砸地": 2,
	"连刺": 0, "交叉割": 0, "旋身双刃": 1, "割喉": 2,
	"重刃横扫": 0, "屋顶劈": 0, "裂地横扫": 1, "剑柄锤击": 2,
	"直刺": 0, "绕腕刺": 0, "连续刺": 1, "飞身刺": 2,
	"盾击": 0, "盾缘斩": 0, "回旋砍": 1, "盾墙反推": 2,
	"爪击": 0, "双爪撕裂": 1, "横扫": 1}
func _filter_moves(moves: Array, prof: int) -> Array:
	var out: Array = []
	for mv in moves:
		if int(MOVE_TIER.get(mv["name"], 0)) <= prof:
			out.append(mv)
	return out if not out.is_empty() else moves
func hero_moves() -> Array:
	match hero_weapon:
		"spear":
			return _filter_moves(spear_moves(), hero_prof)
		"daggers":
			return _filter_moves(dagger_moves(), hero_prof)
		"great":
			return _filter_moves(great_moves(), hero_prof)
		"single":
			return _filter_moves(single_moves(), hero_prof)
		"shield":
			return _filter_moves(shield_moves(), hero_prof)
	return _filter_moves(katana_moves(), hero_prof)

func katana_moves() -> Array:
	# v0.8 剑道六招(移植《旷野余烬》太刀流派命名/姿态, 判定数值沿用现行):
	# 面/小手/胴/突刺(tsuki)/摺上打手/切落。全招双手握柄: 右手近护手
	# (grip-dir*0.07) 左手柄尾(grip-dir*0.24), 两拳间距一拳。
	return [
		{"name": "面", "dmg": 19.0, "dur": 0.58, "hit_k": 0.52, "lunge": 2.6, "reach": 2.35, "heavy": false, "stab": false,
			"wind": P({"hips": Vector3(0, 0.92, -0.02), "torso_rot": Vector3(-0.06, -0.12, 0), "head_rot": Vector3(-0.04, 0.08, 0),
				"el_r": Vector3(0.42, 1.48, 0.02), "wr_r": Vector3(0.079, 1.665, 0.063), "wr_l": Vector3(0.075, 1.533, 0.169),
				"el_l": Vector3(-0.28, 1.36, 0.16), "grip": Vector3(0.08, 1.72, 0.02), "blade_dir": Vector3(0.02, 0.78, -0.62)}),
			"strike": P({"hips": Vector3(0, 0.84, 0.10), "torso_rot": Vector3(0.28, -0.10, 0), "head_rot": Vector3(0.06, 0.06, 0),
				"knee_r": Vector3(0.18, 0.48, 0.44), "ank_r": Vector3(0.18, 0.09, 0.64),
				"el_r": Vector3(0.36, 1.12, 0.34), "wr_r": Vector3(0.051, 1.273, 0.531), "wr_l": Vector3(0.055, 1.256, 0.362),
				"el_l": Vector3(-0.26, 1.04, 0.24), "grip": Vector3(0.05, 1.28, 0.60), "blade_dir": Vector3(-0.02, 0.10, 0.99)})},
		{"name": "小手", "dmg": 17.0, "dur": 0.50, "hit_k": 0.50, "lunge": 3.0, "reach": 2.15, "heavy": false, "stab": false,
			"wind": P({"torso_rot": Vector3(0.08, -0.16, 0.02),
				"el_r": Vector3(0.36, 1.04, 0.16), "wr_r": Vector3(0.043, 1.111, 0.316), "wr_l": Vector3(0.050, 1.039, 0.162),
				"el_l": Vector3(-0.30, 0.98, 0.10), "grip": Vector3(0.04, 1.14, 0.38), "blade_dir": Vector3(-0.04, 0.42, 0.91)}),
			"strike": P({"hips": Vector3(0, 0.85, 0.08), "torso_rot": Vector3(0.24, -0.08, 0),
				"knee_r": Vector3(0.18, 0.48, 0.40), "ank_r": Vector3(0.18, 0.09, 0.58),
				"el_r": Vector3(0.38, 1.06, 0.36), "wr_r": Vector3(0.097, 1.040, 0.593), "wr_l": Vector3(0.088, 1.087, 0.430),
				"el_l": Vector3(-0.24, 1.02, 0.26), "grip": Vector3(0.10, 1.02, 0.66), "blade_dir": Vector3(0.05, -0.28, 0.96)})},
		{"name": "胴", "dmg": 24.0, "dur": 0.74, "hit_k": 0.56, "lunge": 2.6, "reach": 2.65, "heavy": true, "stab": false,
			"wind": P({"hips": Vector3(0, 0.90, 0), "torso_rot": Vector3(0.02, -0.55, 0.08), "head_rot": Vector3(0.02, 0.42, 0),
				"el_r": Vector3(0.50, 1.34, 0.02), "wr_r": Vector3(0.299, 1.474, 0.067), "wr_l": Vector3(0.201, 1.364, -0.013),
				"el_l": Vector3(-0.16, 1.22, 0.18), "grip": Vector3(0.34, 1.52, 0.10), "blade_dir": Vector3(0.55, 0.62, 0.45)}),
			"strike": P({"hips": Vector3(0, 0.83, 0.08), "torso_rot": Vector3(0.24, 0.42, -0.08), "head_rot": Vector3(0.04, -0.30, 0),
				"knee_r": Vector3(0.18, 0.48, 0.42), "ank_r": Vector3(0.18, 0.09, 0.60),
				"el_r": Vector3(0.24, 1.02, 0.40), "wr_r": Vector3(0.012, 1.079, 0.547), "wr_l": Vector3(0.161, 1.075, 0.467),
				"el_l": Vector3(-0.34, 1.00, 0.22), "grip": Vector3(-0.05, 1.08, 0.58), "blade_dir": Vector3(-0.88, 0.02, 0.47)})},
		{"name": "突刺", "dmg": 18.0, "dur": 0.52, "hit_k": 0.50, "lunge": 3.4, "reach": 2.15, "heavy": false, "stab": true,
			"wind": P({"torso_rot": Vector3(0.10, -0.20, 0.02),
				"el_r": Vector3(0.36, 0.98, 0.12), "wr_r": Vector3(0.041, 0.999, 0.234), "wr_l": Vector3(0.045, 0.948, 0.072),
				"el_l": Vector3(-0.30, 0.92, 0.06), "grip": Vector3(0.04, 1.02, 0.30), "blade_dir": Vector3(-0.02, 0.30, 0.95)}),
			"strike": P({"hips": Vector3(0, 0.84, 0.14), "torso_rot": Vector3(0.26, -0.12, 0),
				"knee_r": Vector3(0.18, 0.46, 0.50), "ank_r": Vector3(0.18, 0.09, 0.70),
				"el_r": Vector3(0.34, 1.10, 0.42), "wr_r": Vector3(0.030, 1.209, 0.651), "wr_l": Vector3(0.030, 1.182, 0.482),
				"el_l": Vector3(-0.26, 1.02, 0.30), "grip": Vector3(0.03, 1.22, 0.72), "blade_dir": Vector3(0.0, 0.16, 0.99)})},
		{"name": "摺上打手", "dmg": 20.0, "dur": 0.64, "hit_k": 0.54, "lunge": 2.6, "reach": 2.35, "heavy": true, "stab": false,
			"wind": P({"hips": Vector3(0, 0.82, 0), "torso_rot": Vector3(0.22, -0.22, 0.04),
				"el_r": Vector3(0.38, 0.92, 0.22), "wr_r": Vector3(0.067, 0.881, 0.374), "wr_l": Vector3(0.084, 0.932, 0.212),
				"el_l": Vector3(-0.28, 0.90, 0.14), "grip": Vector3(0.06, 0.86, 0.44), "blade_dir": Vector3(-0.10, -0.30, 0.95)}),
			"strike": P({"hips": Vector3(0, 0.86, 0.08), "torso_rot": Vector3(0.16, -0.30, -0.06),
				"knee_r": Vector3(0.18, 0.48, 0.42), "ank_r": Vector3(0.18, 0.09, 0.60),
				"el_r": Vector3(0.44, 1.16, 0.36), "wr_r": Vector3(0.192, 1.322, 0.531), "wr_l": Vector3(0.268, 1.228, 0.412),
				"el_l": Vector3(-0.12, 1.08, 0.28), "grip": Vector3(0.16, 1.36, 0.58), "blade_dir": Vector3(-0.45, 0.55, 0.70)})},
		{"name": "切落", "dmg": 28.0, "dur": 0.72, "hit_k": 0.52, "lunge": 3.0, "reach": 2.35, "heavy": true, "stab": false,
			"wind": P({"hips": Vector3(0, 0.93, -0.03), "torso_rot": Vector3(-0.08, -0.14, 0), "head_rot": Vector3(-0.05, 0.08, 0),
				"el_r": Vector3(0.44, 1.54, -0.02), "wr_r": Vector3(0.060, 1.743, -0.020), "wr_l": Vector3(0.060, 1.603, 0.077),
				"el_l": Vector3(-0.26, 1.42, 0.14), "grip": Vector3(0.06, 1.80, -0.06), "blade_dir": Vector3(0.0, 0.82, -0.57)}),
			"strike": P({"hips": Vector3(0, 0.80, 0.12), "torso_rot": Vector3(0.34, -0.08, 0), "head_rot": Vector3(0.08, 0.05, 0),
				"knee_r": Vector3(0.19, 0.44, 0.48), "ank_r": Vector3(0.19, 0.09, 0.68),
				"el_r": Vector3(0.36, 1.06, 0.40), "wr_r": Vector3(0.042, 1.168, 0.591), "wr_l": Vector3(0.047, 1.189, 0.422),
				"el_l": Vector3(-0.26, 1.00, 0.28), "grip": Vector3(0.04, 1.16, 0.66), "blade_dir": Vector3(-0.03, -0.12, 0.99)})},
	]

func spear_moves() -> Array:
	# 电弧长矛 4 招: 长距突刺/横扫/挑击/砸地, 慢而重, 双手握杆不离手
	return [
		{"name": "电弧突刺", "dmg": 21.0, "dur": 0.56, "hit_k": 0.52, "lunge": 1.7, "reach": 3.35, "heavy": false, "stab": true,
			"wind": P({"torso_rot": Vector3(0.10, -0.62, 0.04), "el_r": Vector3(0.46, 1.18, -0.30),
				"wr_r": Vector3(0.34, 1.08, -0.12), "wr_l": Vector3(0.10, 1.20, 0.34), "el_l": Vector3(-0.20, 1.18, 0.18),
				"grip": Vector3(0.34, 1.08, -0.12), "blade_dir": Vector3(-0.08, 0.12, 0.99)}),
			"strike": P({"hips": Vector3(0, 0.84, 0.16), "torso_rot": Vector3(0.32, -0.18, 0.02),
				"knee_l": Vector3(-0.18, 0.46, 0.52), "ank_l": Vector3(-0.17, 0.09, 0.72),
				"el_r": Vector3(0.32, 1.20, 0.30), "wr_r": Vector3(0.20, 1.14, 0.72), "wr_l": Vector3(0.02, 1.22, 1.05),
				"el_l": Vector3(-0.26, 1.18, 0.62), "grip": Vector3(0.20, 1.14, 0.72), "blade_dir": Vector3(-0.04, 0.02, 1.0)})},
		{"name": "长矛横扫", "dmg": 18.0, "dur": 0.66, "hit_k": 0.54, "lunge": 1.2, "reach": 3.05, "heavy": true, "stab": false,
			"wind": P({"torso_rot": Vector3(0.12, -0.85, 0.08), "el_r": Vector3(0.50, 1.22, -0.18),
				"wr_r": Vector3(0.48, 1.10, -0.05), "wr_l": Vector3(0.30, 1.24, 0.30), "el_l": Vector3(-0.05, 1.20, 0.28),
				"grip": Vector3(0.48, 1.10, -0.05), "blade_dir": Vector3(0.75, 0.10, 0.65)}),
			"strike": P({"torso_rot": Vector3(0.18, 0.65, -0.10), "el_r": Vector3(0.05, 1.18, 0.42),
				"wr_r": Vector3(-0.30, 1.12, 0.55), "wr_l": Vector3(-0.48, 1.26, 0.30), "el_l": Vector3(-0.50, 1.20, 0.05),
				"grip": Vector3(-0.30, 1.12, 0.55), "blade_dir": Vector3(-0.85, 0.05, 0.52)})},
		{"name": "挑击", "dmg": 20.0, "dur": 0.62, "hit_k": 0.58, "lunge": 1.2, "reach": 3.05, "heavy": false, "stab": false,
			"wind": P({"hips": Vector3(0, 0.80, 0), "torso_rot": Vector3(0.36, -0.40, 0.06),
				"el_r": Vector3(0.44, 0.98, 0.02), "wr_r": Vector3(0.38, 0.80, 0.28), "wr_l": Vector3(0.08, 0.98, 0.62),
				"el_l": Vector3(-0.28, 1.02, 0.36), "grip": Vector3(0.38, 0.80, 0.28), "blade_dir": Vector3(-0.15, -0.42, 0.89)}),
			"strike": P({"hips": Vector3(0, 0.95, 0.04), "torso_rot": Vector3(-0.12, 0.25, -0.06),
				"el_r": Vector3(0.34, 1.34, 0.26), "wr_r": Vector3(0.22, 1.52, 0.42), "wr_l": Vector3(-0.02, 1.66, 0.72),
				"el_l": Vector3(-0.34, 1.40, 0.36), "grip": Vector3(0.22, 1.52, 0.42), "blade_dir": Vector3(-0.10, 0.62, 0.78)})},
		{"name": "砸地", "dmg": 26.0, "dur": 0.95, "hit_k": 0.58, "lunge": 1.2, "reach": 3.05, "heavy": true, "stab": false,
			"wind": P({"hips": Vector3(0, 0.94, -0.02), "torso_rot": Vector3(-0.14, -0.35, 0.08),
				"el_r": Vector3(0.48, 1.66, -0.20), "wr_r": Vector3(0.34, 1.92, -0.10), "wr_l": Vector3(0.10, 1.78, 0.22),
				"el_l": Vector3(-0.22, 1.52, 0.12), "grip": Vector3(0.34, 1.92, -0.10), "blade_dir": Vector3(-0.20, 0.78, 0.55)}),
			"strike": P({"hips": Vector3(0, 0.80, 0.12), "torso_rot": Vector3(0.44, 0.10, -0.05),
				"knee_l": Vector3(-0.18, 0.46, 0.50), "ank_l": Vector3(-0.17, 0.09, 0.68),
				"el_r": Vector3(0.36, 1.08, 0.36), "wr_r": Vector3(0.24, 0.94, 0.66), "wr_l": Vector3(0.02, 1.02, 0.98),
				"el_l": Vector3(-0.28, 1.08, 0.58), "grip": Vector3(0.24, 0.94, 0.66), "blade_dir": Vector3(-0.06, -0.48, 0.88)})},
	]

func dagger_moves() -> Array:
	# 双匕 4 招: 贴身连刺/交叉割/旋身双刃/割喉终结, 快而险
	return [
		{"name": "连刺", "dmg": 11.0, "dur": 0.36, "hit_k": 0.52, "lunge": 4.6, "reach": 1.85, "heavy": false, "stab": true,
			"wind": P({"torso_rot": Vector3(0.22, -0.55, 0.06), "el_r": Vector3(0.46, 1.18, -0.10),
				"wr_r": Vector3(0.42, 1.22, 0.02), "wr_l": Vector3(-0.24, 1.16, 0.34), "el_l": Vector3(-0.38, 1.14, 0.06),
				"grip": Vector3(0.42, 1.22, 0.02), "blade_dir": Vector3(0.10, -0.10, 0.99),
				"grip2": Vector3(-0.24, 1.16, 0.34), "blade_dir2": Vector3(-0.12, -0.16, 0.98)}),
			"strike": P({"hips": Vector3(0, 0.82, 0.12), "torso_rot": Vector3(0.34, -0.10, 0.02),
				"knee_l": Vector3(-0.18, 0.46, 0.50), "ank_l": Vector3(-0.16, 0.09, 0.68),
				"el_r": Vector3(0.34, 1.20, 0.36), "wr_r": Vector3(0.18, 1.24, 0.80), "wr_l": Vector3(-0.20, 1.10, 0.20),
				"el_l": Vector3(-0.40, 1.12, -0.06), "grip": Vector3(0.18, 1.24, 0.80), "blade_dir": Vector3(0.02, -0.04, 1.0),
				"grip2": Vector3(-0.20, 1.10, 0.20), "blade_dir2": Vector3(-0.16, -0.22, 0.96)})},
		{"name": "交叉割", "dmg": 15.0, "dur": 0.62, "hit_k": 0.56, "lunge": 2.7, "reach": 1.70, "heavy": true, "stab": true,
			"wind": P({"hips": Vector3(0, 0.80, 0), "torso_rot": Vector3(0.28, 0, 0),
				"el_r": Vector3(0.52, 1.16, -0.16), "wr_r": Vector3(0.50, 1.34, -0.22),
				"el_l": Vector3(-0.52, 1.16, -0.16), "wr_l": Vector3(-0.50, 1.34, -0.22),
				"grip": Vector3(0.50, 1.34, -0.22), "blade_dir": Vector3(0.45, 0.25, 0.86),
				"grip2": Vector3(-0.50, 1.34, -0.22), "blade_dir2": Vector3(-0.45, 0.25, 0.86)}),
			"strike": P({"hips": Vector3(0, 0.84, 0.10), "torso_rot": Vector3(0.38, 0, 0),
				"el_r": Vector3(0.30, 1.14, 0.34), "wr_r": Vector3(-0.22, 1.20, 0.72),
				"el_l": Vector3(-0.30, 1.14, 0.34), "wr_l": Vector3(0.22, 1.08, 0.72),
				"grip": Vector3(-0.22, 1.20, 0.72), "blade_dir": Vector3(-0.55, -0.20, 0.81),
				"grip2": Vector3(0.22, 1.08, 0.72), "blade_dir2": Vector3(0.55, -0.28, 0.79)})},
		{"name": "旋身双刃", "dmg": 17.0, "dur": 0.60, "hit_k": 0.55, "lunge": 2.7, "reach": 1.70, "heavy": true, "stab": false, "spin": true,
			"wind": P({"torso_rot": Vector3(0.20, -0.85, 0.08), "el_r": Vector3(0.54, 1.24, -0.14),
				"wr_r": Vector3(0.52, 1.30, 0.02), "wr_l": Vector3(-0.30, 1.18, 0.30), "el_l": Vector3(-0.44, 1.14, 0.10),
				"grip": Vector3(0.52, 1.30, 0.02), "blade_dir": Vector3(0.92, -0.05, 0.38),
				"grip2": Vector3(-0.30, 1.18, 0.30), "blade_dir2": Vector3(-0.30, -0.20, 0.93)}),
			"strike": P({"torso_rot": Vector3(0.24, 0.70, -0.08), "el_r": Vector3(0.10, 1.20, 0.42),
				"wr_r": Vector3(-0.42, 1.26, 0.52), "wr_l": Vector3(0.30, 1.12, 0.20), "el_l": Vector3(0.02, 1.14, 0.34),
				"grip": Vector3(-0.42, 1.26, 0.52), "blade_dir": Vector3(-0.92, -0.08, 0.38),
				"grip2": Vector3(0.30, 1.12, 0.20), "blade_dir2": Vector3(0.55, -0.25, 0.80)})},
		{"name": "割喉", "dmg": 30.0, "dur": 0.68, "hit_k": 0.58, "lunge": 4.6, "reach": 1.85, "heavy": true, "stab": true,
			"wind": P({"hips": Vector3(0, 0.78, -0.04), "torso_rot": Vector3(0.30, 0.60, -0.06),
				"el_r": Vector3(-0.02, 1.06, 0.06), "wr_r": Vector3(-0.34, 1.00, 0.14),
				"el_l": Vector3(-0.44, 1.12, -0.02), "wr_l": Vector3(-0.30, 1.22, 0.34),
				"grip": Vector3(-0.34, 1.00, 0.14), "blade_dir": Vector3(-0.80, 0.10, -0.55),
				"grip2": Vector3(-0.30, 1.22, 0.34), "blade_dir2": Vector3(-0.20, -0.10, 0.97)}),
			"strike": P({"hips": Vector3(0, 0.84, 0.12), "torso_rot": Vector3(0.26, -0.70, 0.10),
				"knee_l": Vector3(-0.18, 0.48, 0.54), "ank_l": Vector3(-0.16, 0.09, 0.74),
				"el_r": Vector3(0.48, 1.36, 0.34), "wr_r": Vector3(0.52, 1.52, 0.62),
				"el_l": Vector3(-0.36, 1.16, 0.18), "wr_l": Vector3(-0.22, 1.20, 0.52),
				"grip": Vector3(0.52, 1.52, 0.62), "blade_dir": Vector3(0.85, 0.22, 0.48),
				"grip2": Vector3(-0.22, 1.20, 0.52), "blade_dir2": Vector3(-0.15, -0.12, 0.98)})},
	]

func great_moves() -> Array:
	# 双手重刃 4 招: 慢/重/破防高伤, 双手不离长柄 (旷野双手剑: reach2.60/裂地2.65/柄击1.95)
	return [
		{"name": "重刃横扫", "dmg": 30.0, "dur": 0.88, "hit_k": 0.56, "lunge": 2.2, "reach": 2.60, "heavy": true, "stab": false, "break_guard": true,
			"wind": P({"torso_rot": Vector3(0.10, -0.95, 0.10), "el_r": Vector3(0.58, 1.36, -0.16),
				"wr_r": Vector3(0.56, 1.44, 0.02), "wr_l": Vector3(0.62, 1.32, -0.08), "el_l": Vector3(0.08, 1.22, 0.26),
				"grip": Vector3(0.56, 1.44, 0.02), "blade_dir": Vector3(0.92, 0.22, 0.30)}),
			"strike": P({"hips": Vector3(0, 0.82, 0.08), "torso_rot": Vector3(0.22, 0.72, -0.14),
				"el_r": Vector3(0.08, 1.22, 0.44), "wr_r": Vector3(-0.42, 1.30, 0.56), "wr_l": Vector3(-0.34, 1.18, 0.44),
				"el_l": Vector3(-0.46, 1.16, 0.14), "grip": Vector3(-0.42, 1.30, 0.56), "blade_dir": Vector3(-0.94, 0.02, 0.34)})},
		{"name": "屋顶劈", "dmg": 34.0, "dur": 0.98, "hit_k": 0.58, "lunge": 2.2, "reach": 2.60, "heavy": true, "stab": false, "break_guard": true,
			"wind": P({"hips": Vector3(0, 0.95, -0.02), "torso_rot": Vector3(-0.16, -0.40, 0.10),
				"el_r": Vector3(0.50, 1.70, -0.20), "wr_r": Vector3(0.34, 2.02, -0.12), "wr_l": Vector3(0.42, 1.88, -0.20),
				"el_l": Vector3(-0.12, 1.56, 0.08), "grip": Vector3(0.34, 2.02, -0.12), "blade_dir": Vector3(0.20, 0.88, -0.42)}),
			"strike": P({"hips": Vector3(0, 0.78, 0.14), "torso_rot": Vector3(0.48, 0.28, -0.16),
				"knee_l": Vector3(-0.18, 0.46, 0.50), "ank_l": Vector3(-0.17, 0.09, 0.70),
				"el_r": Vector3(0.30, 1.04, 0.42), "wr_r": Vector3(-0.02, 0.78, 0.68), "wr_l": Vector3(0.06, 0.70, 0.56),
				"el_l": Vector3(-0.36, 1.00, 0.28), "grip": Vector3(-0.02, 0.78, 0.68), "blade_dir": Vector3(-0.28, -0.62, 0.73)})},
		{"name": "裂地横扫", "dmg": 32.0, "dur": 1.05, "hit_k": 0.58, "lunge": 1.6, "reach": 2.65, "heavy": true, "stab": false, "spin": true, "break_guard": true,
			"wind": P({"hips": Vector3(0, 0.82, 0), "torso_rot": Vector3(0.30, -1.0, 0.12),
				"el_r": Vector3(0.56, 1.12, -0.20), "wr_r": Vector3(0.54, 1.02, -0.02), "wr_l": Vector3(0.60, 0.92, -0.12),
				"el_l": Vector3(0.04, 1.02, 0.22), "grip": Vector3(0.54, 1.02, -0.02), "blade_dir": Vector3(0.90, -0.25, 0.35)}),
			"strike": P({"hips": Vector3(0, 0.80, 0.10), "torso_rot": Vector3(0.36, 0.80, -0.16),
				"el_r": Vector3(0.06, 1.08, 0.46), "wr_r": Vector3(-0.46, 1.00, 0.58), "wr_l": Vector3(-0.38, 0.90, 0.46),
				"el_l": Vector3(-0.48, 1.04, 0.14), "grip": Vector3(-0.46, 1.00, 0.58), "blade_dir": Vector3(-0.92, -0.28, 0.28)})},
		{"name": "剑柄锤击", "dmg": 24.0, "dur": 0.72, "hit_k": 0.54, "lunge": 3.0, "reach": 1.95, "heavy": true, "stab": false, "bash": true,
			"wind": P({"torso_rot": Vector3(0.14, -0.70, 0.08), "el_r": Vector3(0.52, 1.34, -0.14),
				"wr_r": Vector3(0.48, 1.46, 0.04), "wr_l": Vector3(0.54, 1.34, -0.06), "el_l": Vector3(0.02, 1.22, 0.26),
				"grip": Vector3(0.48, 1.46, 0.04), "blade_dir": Vector3(-0.55, 0.55, -0.62)}),
			"strike": P({"hips": Vector3(0, 0.84, 0.12), "torso_rot": Vector3(0.30, 0.30, -0.10),
				"knee_l": Vector3(-0.18, 0.48, 0.52), "ank_l": Vector3(-0.17, 0.09, 0.72),
				"el_r": Vector3(0.34, 1.30, 0.40), "wr_r": Vector3(0.16, 1.42, 0.72), "wr_l": Vector3(0.24, 1.32, 0.60),
				"el_l": Vector3(-0.28, 1.16, 0.32), "grip": Vector3(0.16, 1.42, 0.72), "blade_dir": Vector3(-0.30, 0.42, -0.85)})},
	]

func single_moves() -> Array:
	# 单手直刃 4 招: 击剑式直刺/绕腕/连续刺/飞身刺, 护胸手不离 (旷野: thrust2.15/flunge2.85)
	return [
		{"name": "直刺", "dmg": 17.0, "dur": 0.48, "hit_k": 0.50, "lunge": 3.4, "reach": 2.15, "heavy": false, "stab": true,
			"wind": P({"torso_rot": Vector3(0.10, -0.72, 0.04), "el_r": Vector3(0.46, 1.28, 0.06),
				"wr_r": Vector3(0.38, 1.32, 0.30), "wr_l": Vector3(0.02, 1.36, 0.24), "el_l": Vector3(-0.40, 1.16, 0.10),
				"grip": Vector3(0.38, 1.32, 0.30), "blade_dir": Vector3(-0.04, 0.10, 0.99)}),
			"strike": P({"hips": Vector3(0, 0.82, 0.16), "torso_rot": Vector3(0.26, -0.30, 0.02),
				"knee_l": Vector3(-0.17, 0.44, 0.56), "ank_l": Vector3(-0.16, 0.09, 0.80),
				"el_r": Vector3(0.32, 1.32, 0.48), "wr_r": Vector3(0.20, 1.38, 0.92), "wr_l": Vector3(-0.06, 1.30, 0.10),
				"el_l": Vector3(-0.44, 1.12, -0.04), "grip": Vector3(0.20, 1.38, 0.92), "blade_dir": Vector3(0.0, 0.03, 1.0)})},
		{"name": "绕腕刺", "dmg": 19.0, "dur": 0.58, "hit_k": 0.55, "lunge": 2.7, "reach": 2.35, "heavy": false, "stab": true,
			"wind": P({"torso_rot": Vector3(0.12, -0.55, 0.14), "el_r": Vector3(0.50, 1.20, 0.16),
				"wr_r": Vector3(0.46, 1.48, 0.34), "wr_l": Vector3(0.02, 1.36, 0.24), "el_l": Vector3(-0.40, 1.16, 0.10),
				"grip": Vector3(0.46, 1.48, 0.34), "blade_dir": Vector3(0.55, 0.55, 0.62)}),
			"strike": P({"hips": Vector3(0, 0.84, 0.12), "torso_rot": Vector3(0.28, -0.05, -0.10),
				"knee_l": Vector3(-0.17, 0.47, 0.50), "ank_l": Vector3(-0.16, 0.09, 0.70),
				"el_r": Vector3(0.30, 1.26, 0.44), "wr_r": Vector3(-0.10, 1.34, 0.84), "wr_l": Vector3(-0.04, 1.32, 0.14),
				"el_l": Vector3(-0.42, 1.14, 0.02), "grip": Vector3(-0.10, 1.34, 0.84), "blade_dir": Vector3(-0.28, 0.02, 0.96)})},
		{"name": "连续刺", "dmg": 15.0, "dur": 0.42, "hit_k": 0.52, "lunge": 3.8, "reach": 2.35, "heavy": false, "stab": true,
			"wind": P({"torso_rot": Vector3(0.14, -0.60, 0.04), "el_r": Vector3(0.48, 1.22, -0.02),
				"wr_r": Vector3(0.42, 1.28, 0.18), "wr_l": Vector3(0.02, 1.36, 0.24), "el_l": Vector3(-0.40, 1.16, 0.10),
				"grip": Vector3(0.42, 1.28, 0.18), "blade_dir": Vector3(-0.02, 0.06, 1.0)}),
			"strike": P({"hips": Vector3(0, 0.84, 0.14), "torso_rot": Vector3(0.30, -0.18, 0.02),
				"knee_l": Vector3(-0.17, 0.46, 0.54), "ank_l": Vector3(-0.16, 0.09, 0.76),
				"el_r": Vector3(0.34, 1.28, 0.44), "wr_r": Vector3(0.24, 1.30, 0.88), "wr_l": Vector3(-0.05, 1.31, 0.12),
				"el_l": Vector3(-0.43, 1.13, 0.0), "grip": Vector3(0.24, 1.30, 0.88), "blade_dir": Vector3(0.04, -0.02, 1.0)})},
		{"name": "飞身刺", "dmg": 26.0, "dur": 0.66, "hit_k": 0.56, "lunge": 4.6, "reach": 2.85, "heavy": true, "stab": true,
			"wind": P({"hips": Vector3(0, 0.80, -0.06), "torso_rot": Vector3(0.30, -0.75, 0.06),
				"el_r": Vector3(0.50, 1.20, -0.18), "wr_r": Vector3(0.44, 1.26, 0.02),
				"wr_l": Vector3(0.02, 1.34, 0.22), "el_l": Vector3(-0.40, 1.14, 0.08),
				"grip": Vector3(0.44, 1.26, 0.02), "blade_dir": Vector3(-0.02, 0.08, 1.0)}),
			"strike": P({"hips": Vector3(0, 0.90, 0.20), "torso_rot": Vector3(0.38, -0.22, 0.02),
				"knee_l": Vector3(-0.17, 0.42, 0.62), "ank_l": Vector3(-0.16, 0.14, 0.92),
				"knee_r": Vector3(0.24, 0.52, -0.34), "ank_r": Vector3(0.32, 0.20, -0.62),
				"el_r": Vector3(0.30, 1.34, 0.52), "wr_r": Vector3(0.18, 1.42, 1.02), "wr_l": Vector3(-0.14, 1.24, -0.08),
				"el_l": Vector3(-0.46, 1.08, -0.16), "grip": Vector3(0.18, 1.42, 1.02), "blade_dir": Vector3(0.0, 0.0, 1.0)})},
	]

func shield_moves() -> Array:
	# 剑盾 4 招: 盾击推开/盾缘斩/回旋砍/盾墙反推, 盾始终护中线 (旷野: bash1.95/whirl2.65)
	return [
		{"name": "盾击", "dmg": 16.0, "dur": 0.60, "hit_k": 0.54, "lunge": 3.2, "reach": 1.95, "heavy": true, "stab": false, "bash": true,
			"wind": P({"hips": Vector3(0, 0.82, -0.04), "torso_rot": Vector3(0.24, 0.35, -0.06),
				"el_r": Vector3(0.46, 1.18, 0.06), "wr_r": Vector3(0.40, 1.30, 0.30),
				"el_l": Vector3(-0.42, 1.12, 0.10), "wr_l": Vector3(-0.22, 1.20, 0.34),
				"grip": Vector3(0.40, 1.30, 0.30), "blade_dir": Vector3(-0.15, 0.65, 0.74),
				"grip2": Vector3(-0.22, 1.20, 0.42), "blade_dir2": Vector3(-0.20, 0.15, 0.97)}),
			"strike": P({"hips": Vector3(0, 0.84, 0.16), "torso_rot": Vector3(0.34, -0.30, 0.04),
				"knee_l": Vector3(-0.18, 0.46, 0.54), "ank_l": Vector3(-0.17, 0.09, 0.74),
				"el_r": Vector3(0.44, 1.22, 0.24), "wr_r": Vector3(0.38, 1.34, 0.44),
				"el_l": Vector3(-0.30, 1.22, 0.48), "wr_l": Vector3(-0.02, 1.32, 0.82),
				"grip": Vector3(0.38, 1.34, 0.44), "blade_dir": Vector3(-0.18, 0.60, 0.78),
				"grip2": Vector3(-0.02, 1.32, 0.92), "blade_dir2": Vector3(0.0, 0.10, 0.99)})},
		{"name": "盾缘斩", "dmg": 20.0, "dur": 0.62, "hit_k": 0.55, "lunge": 2.6, "reach": 2.35, "heavy": false, "stab": false,
			"wind": P({"torso_rot": Vector3(0.14, -0.80, 0.08), "el_r": Vector3(0.54, 1.34, -0.12),
				"wr_r": Vector3(0.52, 1.44, 0.10), "el_l": Vector3(-0.36, 1.16, 0.26), "wr_l": Vector3(-0.10, 1.24, 0.52),
				"grip": Vector3(0.52, 1.44, 0.10), "blade_dir": Vector3(0.80, 0.35, 0.48),
				"grip2": Vector3(-0.10, 1.24, 0.60), "blade_dir2": Vector3(0.05, 0.18, 0.98)}),
			"strike": P({"hips": Vector3(0, 0.84, 0.08), "torso_rot": Vector3(0.24, 0.55, -0.10),
				"el_r": Vector3(0.12, 1.24, 0.44), "wr_r": Vector3(-0.30, 1.30, 0.62),
				"el_l": Vector3(-0.34, 1.18, 0.30), "wr_l": Vector3(-0.08, 1.26, 0.56),
				"grip": Vector3(-0.30, 1.30, 0.62), "blade_dir": Vector3(-0.88, 0.08, 0.46),
				"grip2": Vector3(-0.08, 1.26, 0.64), "blade_dir2": Vector3(0.02, 0.18, 0.98)})},
		{"name": "回旋砍", "dmg": 23.0, "dur": 0.85, "hit_k": 0.56, "lunge": 2.2, "reach": 2.65, "heavy": true, "stab": false, "spin": true,
			"wind": P({"torso_rot": Vector3(0.16, -0.95, 0.08), "el_r": Vector3(0.56, 1.30, -0.16),
				"wr_r": Vector3(0.54, 1.38, 0.02), "el_l": Vector3(-0.38, 1.16, 0.22), "wr_l": Vector3(-0.14, 1.24, 0.48),
				"grip": Vector3(0.54, 1.38, 0.02), "blade_dir": Vector3(0.92, 0.12, 0.36),
				"grip2": Vector3(-0.14, 1.24, 0.56), "blade_dir2": Vector3(-0.10, 0.18, 0.98)}),
			"strike": P({"hips": Vector3(0, 0.84, 0.08), "torso_rot": Vector3(0.22, 0.75, -0.10),
				"el_r": Vector3(0.08, 1.26, 0.46), "wr_r": Vector3(-0.42, 1.34, 0.56),
				"el_l": Vector3(-0.32, 1.20, 0.34), "wr_l": Vector3(-0.04, 1.28, 0.60),
				"grip": Vector3(-0.42, 1.34, 0.56), "blade_dir": Vector3(-0.94, 0.02, 0.34),
				"grip2": Vector3(-0.04, 1.28, 0.68), "blade_dir2": Vector3(0.08, 0.18, 0.98)})},
		{"name": "盾墙反推", "dmg": 22.0, "dur": 0.78, "hit_k": 0.56, "lunge": 2.8, "reach": 2.65, "heavy": true, "stab": false, "bash": true,
			"wind": P({"hips": Vector3(0, 0.80, -0.06), "torso_rot": Vector3(0.30, 0.30, -0.06),
				"el_r": Vector3(0.48, 1.16, 0.02), "wr_r": Vector3(0.44, 1.28, 0.24),
				"el_l": Vector3(-0.44, 1.08, 0.06), "wr_l": Vector3(-0.26, 1.16, 0.30),
				"grip": Vector3(0.44, 1.28, 0.24), "blade_dir": Vector3(-0.12, 0.68, 0.72),
				"grip2": Vector3(-0.26, 1.16, 0.38), "blade_dir2": Vector3(-0.18, 0.12, 0.98)}),
			"strike": P({"hips": Vector3(0, 0.86, 0.18), "torso_rot": Vector3(0.36, -0.35, 0.04),
				"knee_l": Vector3(-0.18, 0.44, 0.58), "ank_l": Vector3(-0.17, 0.09, 0.80),
				"el_r": Vector3(0.40, 1.26, 0.36), "wr_r": Vector3(0.22, 1.36, 0.78),
				"el_l": Vector3(-0.26, 1.24, 0.54), "wr_l": Vector3(0.02, 1.34, 0.92),
				"grip": Vector3(0.22, 1.36, 0.78), "blade_dir": Vector3(-0.10, 0.08, 0.99),
				"grip2": Vector3(0.02, 1.34, 1.02), "blade_dir2": Vector3(0.0, 0.08, 1.0)})},
	]

func enemy_moves(kind: String) -> Array:
	if kind == "claw":
		return _filter_moves([
			{"name": "爪击", "dmg": 17.0, "dur": 0.40, "hit_k": 0.54, "lunge": 2.7, "reach": 1.70, "heavy": false, "stab": false,
				"wind": P({"torso_rot": Vector3(0.18, -0.75, 0.10), "el_r": Vector3(0.52, 1.42, -0.24),
					"wr_r": Vector3(0.48, 1.72, -0.30), "grip": Vector3(0.48, 1.72, -0.30), "blade_dir": Vector3(0.3, 0.5, 0.8),
					"grip2": Vector3(-0.20, 1.06, 0.46), "blade_dir2": Vector3(-0.10, -0.20, 0.97)}),
				"strike": P({"torso_rot": Vector3(0.30, 0.45, -0.12), "el_r": Vector3(0.20, 1.18, 0.44),
					"wr_r": Vector3(-0.28, 1.02, 0.72), "grip": Vector3(-0.28, 1.02, 0.72), "blade_dir": Vector3(-0.4, -0.45, 0.8),
					"grip2": Vector3(-0.20, 1.06, 0.46), "blade_dir2": Vector3(-0.10, -0.20, 0.97)})},
			{"name": "双爪撕裂", "dmg": 23.0, "dur": 0.68, "hit_k": 0.55, "lunge": 2.7, "reach": 1.70, "heavy": false, "stab": false,
				"wind": P({"hips": Vector3(0, 0.80, 0), "torso_rot": Vector3(0.36, 0, 0),
					"el_r": Vector3(0.55, 1.10, -0.20), "wr_r": Vector3(0.52, 1.30, -0.34),
					"el_l": Vector3(-0.55, 1.10, -0.20), "wr_l": Vector3(-0.52, 1.30, -0.34),
					"grip": Vector3(0.52, 1.30, -0.34), "blade_dir": Vector3(0.5, 0.3, 0.8),
					"grip2": Vector3(-0.52, 1.30, -0.34), "blade_dir2": Vector3(-0.5, 0.3, 0.8)}),
				"strike": P({"hips": Vector3(0, 0.86, 0.12), "torso_rot": Vector3(0.42, 0, 0),
					"el_r": Vector3(0.34, 1.06, 0.36), "wr_r": Vector3(0.10, 0.96, 0.78),
					"el_l": Vector3(-0.34, 1.06, 0.36), "wr_l": Vector3(-0.10, 0.96, 0.78),
					"grip": Vector3(0.10, 0.96, 0.78), "blade_dir": Vector3(0.1, -0.4, 0.9),
					"grip2": Vector3(-0.10, 0.96, 0.78), "blade_dir2": Vector3(-0.1, -0.4, 0.9)})},
		], enemy_prof)
	return _filter_moves([
		{"name": "电弧突刺", "dmg": 22.0, "dur": 0.56, "hit_k": 0.52, "lunge": 1.7, "reach": 3.35, "heavy": false, "stab": true,
			"wind": P({"torso_rot": Vector3(0.10, -0.62, 0.04), "el_r": Vector3(0.46, 1.18, -0.30),
				"wr_r": Vector3(0.34, 1.08, -0.12), "wr_l": Vector3(0.10, 1.20, 0.34),
				"grip": Vector3(0.34, 1.08, -0.12), "blade_dir": Vector3(-0.08, 0.12, 0.99)}),
			"strike": P({"hips": Vector3(0, 0.84, 0.16), "torso_rot": Vector3(0.32, -0.18, 0.02),
				"knee_l": Vector3(-0.18, 0.46, 0.52), "ank_l": Vector3(-0.17, 0.09, 0.72),
				"el_r": Vector3(0.32, 1.20, 0.30), "wr_r": Vector3(0.20, 1.14, 0.72), "wr_l": Vector3(0.02, 1.22, 1.05),
				"el_l": Vector3(-0.26, 1.18, 0.62), "grip": Vector3(0.20, 1.14, 0.72), "blade_dir": Vector3(-0.04, 0.02, 1.0)})},
		{"name": "横扫", "dmg": 20.0, "dur": 0.66, "hit_k": 0.54, "lunge": 1.2, "reach": 3.05, "heavy": true, "stab": false,
			"wind": P({"torso_rot": Vector3(0.12, -0.85, 0.08), "wr_r": Vector3(0.48, 1.10, -0.05),
				"wr_l": Vector3(0.30, 1.24, 0.30), "grip": Vector3(0.48, 1.10, -0.05), "blade_dir": Vector3(0.75, 0.10, 0.65)}),
			"strike": P({"torso_rot": Vector3(0.18, 0.65, -0.10), "wr_r": Vector3(-0.30, 1.12, 0.55),
				"wr_l": Vector3(-0.48, 1.26, 0.30), "el_l": Vector3(-0.50, 1.20, 0.05),
				"grip": Vector3(-0.30, 1.12, 0.55), "blade_dir": Vector3(-0.85, 0.05, 0.52)})},
	], enemy_prof)

## v0.8 格挡姿态(按实体/武器分流, 旧版不分实体一律按主角武器):
## 沉髋前倾、双腕收身前中线、武器横在身前挡线, 躯干/头/肩关节
## 与手臂同动, 模型真到位而不是只有手臂骨骼在动。
func pose_parry(kind := "hero") -> Dictionary:
	var wk: String = hero_weapon if kind == "hero" else kind
	match wk:
		"shield":
			# 盾面顶前封中线(盾心身前0.68/法线朝前), 短刃收盾缘后, 沉肩顶盾
			return P({"hips": Vector3(0, 0.82, -0.02), "torso": Vector3(0, 1.00, 0.08), "head": Vector3(0, 1.46, 0.13),
				"torso_rot": Vector3(0.28, -0.34, 0.04), "head_rot": Vector3(0.10, 0.30, 0),
				"sh_r": Vector3(0.24, 1.36, 0.08), "el_r": Vector3(0.44, 1.14, 0.24), "wr_r": Vector3(0.34, 1.26, 0.44),
				"sh_l": Vector3(-0.24, 1.36, 0.09), "el_l": Vector3(-0.36, 1.12, 0.34), "wr_l": Vector3(-0.04, 1.28, 0.58),
				"grip": Vector3(0.34, 1.26, 0.44), "blade_dir": Vector3(-0.20, 0.62, 0.72),
				"grip2": Vector3(-0.02, 1.30, 0.68), "blade_dir2": Vector3(0.0, 0.10, 0.99)})
		"great":
			# 重刃双手横架身前: 刃身横置挡线, 双腕同柄
			return P({"hips": Vector3(0, 0.83, -0.02), "torso": Vector3(0, 1.01, 0.07), "head": Vector3(0, 1.47, 0.12),
				"torso_rot": Vector3(0.24, -0.30, 0.06), "head_rot": Vector3(0.08, 0.28, 0),
				"sh_r": Vector3(0.24, 1.37, 0.07), "el_r": Vector3(0.46, 1.22, 0.30), "wr_r": Vector3(0.30, 1.34, 0.52),
				"sh_l": Vector3(-0.24, 1.37, 0.08), "el_l": Vector3(-0.28, 1.18, 0.36), "wr_l": Vector3(0.16, 1.28, 0.50),
				"grip": Vector3(0.30, 1.34, 0.52), "blade_dir": Vector3(-0.88, 0.30, 0.36)})
		"single":
			# 拨挡: 剑身斜横身前拨开来刃, 非持剑手护胸
			return P({"hips": Vector3(0, 0.84, -0.02), "torso": Vector3(0, 1.02, 0.07), "head": Vector3(0, 1.48, 0.12),
				"torso_rot": Vector3(0.22, -0.44, 0.05), "head_rot": Vector3(0.08, 0.40, 0),
				"sh_r": Vector3(0.24, 1.38, 0.07), "el_r": Vector3(0.42, 1.24, 0.36), "wr_r": Vector3(0.22, 1.36, 0.58),
				"sh_l": Vector3(-0.24, 1.38, 0.08), "el_l": Vector3(-0.40, 1.14, 0.16), "wr_l": Vector3(0.02, 1.32, 0.28),
				"grip": Vector3(0.22, 1.36, 0.58), "blade_dir": Vector3(-0.82, 0.34, 0.42)})
		"spear", "hero_spear":
			# 长矛斜横身前: 双手分握杆身, 杆身横挡
			return P({"hips": Vector3(0, 0.84, -0.02), "torso": Vector3(0, 1.02, 0.07), "head": Vector3(0, 1.48, 0.12),
				"torso_rot": Vector3(0.24, -0.32, 0.04), "head_rot": Vector3(0.08, 0.30, 0),
				"sh_r": Vector3(0.24, 1.38, 0.07), "el_r": Vector3(0.44, 1.20, 0.28), "wr_r": Vector3(0.30, 1.16, 0.48),
				"sh_l": Vector3(-0.24, 1.38, 0.08), "el_l": Vector3(-0.38, 1.20, 0.36), "wr_l": Vector3(-0.14, 1.34, 0.60),
				"grip": Vector3(0.30, 1.16, 0.48), "blade_dir": Vector3(-0.78, 0.42, 0.40)})
		"daggers":
			# 双匕交叉身前: 双刃成交叉挡线
			return P({"hips": Vector3(0, 0.81, -0.02), "torso": Vector3(0, 0.99, 0.08), "head": Vector3(0, 1.45, 0.13),
				"torso_rot": Vector3(0.30, -0.18, 0.04), "head_rot": Vector3(0.10, 0.20, 0),
				"sh_r": Vector3(0.24, 1.35, 0.08), "el_r": Vector3(0.40, 1.18, 0.34), "wr_r": Vector3(0.08, 1.34, 0.56),
				"sh_l": Vector3(-0.24, 1.35, 0.09), "el_l": Vector3(-0.38, 1.16, 0.32), "wr_l": Vector3(-0.12, 1.26, 0.54),
				"grip": Vector3(0.08, 1.34, 0.56), "blade_dir": Vector3(-0.72, 0.52, 0.40),
				"grip2": Vector3(-0.12, 1.26, 0.54), "blade_dir2": Vector3(0.72, 0.52, 0.40)})
		"claw":
			# 爪刃混混: 双爪交叉护身前
			return P({"hips": Vector3(0, 0.82, -0.02), "torso": Vector3(0, 1.00, 0.08), "head": Vector3(0, 1.46, 0.13),
				"torso_rot": Vector3(0.30, -0.24, 0.06), "head_rot": Vector3(0.10, 0.24, 0),
				"sh_r": Vector3(0.24, 1.36, 0.08), "el_r": Vector3(0.42, 1.16, 0.32), "wr_r": Vector3(0.10, 1.32, 0.54),
				"sh_l": Vector3(-0.24, 1.36, 0.09), "el_l": Vector3(-0.40, 1.14, 0.30), "wr_l": Vector3(-0.14, 1.24, 0.52),
				"grip": Vector3(0.10, 1.32, 0.54), "blade_dir": Vector3(-0.66, 0.46, 0.52),
				"grip2": Vector3(-0.14, 1.24, 0.52), "blade_dir2": Vector3(0.66, 0.46, 0.52)})
	# 太刀(默认): 双手同柄, 刃身横在身前挡线(刃向以横向为主)
	return P({"hips": Vector3(0, 0.83, -0.02), "torso": Vector3(0, 1.01, 0.08), "head": Vector3(0, 1.47, 0.13),
		"torso_rot": Vector3(0.26, -0.24, 0.04), "head_rot": Vector3(0.09, 0.26, 0),
		"sh_r": Vector3(0.24, 1.37, 0.08), "el_r": Vector3(0.46, 1.18, 0.34), "wr_r": Vector3(0.344, 1.313, 0.515),
		"sh_l": Vector3(-0.24, 1.37, 0.09), "el_l": Vector3(0.02, 1.12, 0.30), "wr_l": Vector3(0.498, 1.272, 0.456),
		"grip": Vector3(0.28, 1.33, 0.54), "blade_dir": Vector3(-0.90, 0.24, 0.34)})

func pose_hit(kind: String) -> Dictionary:
	var p := pose_guard(kind)
	p["torso_rot"] = Vector3(-0.22, 0.35, 0.18)
	p["head_rot"] = Vector3(-0.28, -0.3, 0.1)
	p["hips"] = Vector3(0, 0.84, -0.08)
	# 头/肩关节随躯干后仰一起后移, 模型不与骨骼脱节
	p["head"] = (p["head"] as Vector3) + Vector3(0, -0.02, -0.08)
	p["torso"] = (p["torso"] as Vector3) + Vector3(0, -0.01, -0.04)
	p["sh_r"] = (p["sh_r"] as Vector3) + Vector3(0, -0.01, -0.06)
	p["sh_l"] = (p["sh_l"] as Vector3) + Vector3(0, -0.01, -0.06)
	return p

func pose_bandage() -> Dictionary:
	return pose_bandage_at(0.0)
## v0.5 蹲下包扎: 全关节下移 (旧版肩/髋没降是手不跟的根因), 双手探到右小腿伤处缠绕
func pose_bandage_at(t: float) -> Dictionary:
	var a := t * 5.2
	# 伤处: 右小腿中段 (knee_r/ank_r 之间), 双手绕其小幅圆周交替
	var wound := Vector3(0.285, 0.21, 0.24)
	var wr_r := wound + Vector3(cos(a) * 0.085, sin(a) * 0.045, sin(a) * 0.075)
	var wr_l := wound + Vector3(cos(a + PI) * 0.085, sin(a + PI) * 0.045, sin(a + PI) * 0.075)
	return P({"hips": Vector3(0, 0.52, -0.06), "torso": Vector3(0, 0.72, 0.06),
		"head": Vector3(0, 1.04, 0.16),
		"torso_rot": Vector3(0.52, -0.18, 0.05), "head_rot": Vector3(0.42, 0.12, 0),
		"sh_r": Vector3(0.23, 0.98, 0.10), "el_r": Vector3(0.44, 0.58, 0.22), "wr_r": wr_r,
		"sh_l": Vector3(-0.23, 0.98, 0.10), "el_l": Vector3(-0.34, 0.56, 0.30), "wr_l": wr_l,
		"hip_r": Vector3(0.12, 0.50, -0.04), "knee_r": Vector3(0.27, 0.31, 0.34), "ank_r": Vector3(0.30, 0.09, 0.08),
		"hip_l": Vector3(-0.12, 0.50, -0.04), "knee_l": Vector3(-0.26, 0.26, -0.20), "ank_l": Vector3(-0.28, 0.09, -0.48),
		"foot_rot_r": Vector3(0.15, 0, 0), "foot_rot_l": Vector3(0.5, 0, 0),
		"grip": Vector3(0.40, 0.34, -0.10), "blade_dir": Vector3(0.30, -0.80, 0.50),
		"grip2": Vector3(-0.36, 0.32, -0.08), "blade_dir2": Vector3(-0.30, -0.80, 0.50)})

## v0.7 动作惯性: smootherstep 两端导数0 (起收不突然), 中段最快
func smoother(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return k * k * k * (k * (k * 6.0 - 15.0) + 10.0)

## 收招刹步姿态: 前脚踏出刹住/重心后沉/上身反拧卸力
func pose_brake(kind: String, dir_sign: float) -> Dictionary:
	var p := pose_guard(kind)
	p["hips"] = (p["hips"] as Vector3) + Vector3(0, -0.07, -0.05 * dir_sign)
	p["torso_rot"] = (p["torso_rot"] as Vector3) + Vector3(0.10, -0.30 * dir_sign, 0.05)
	p["ank_r"] = Vector3(0.20, 0.09, 0.62 * dir_sign)
	p["knee_r"] = Vector3(0.24, 0.42, 0.34 * dir_sign)
	p["ank_l"] = Vector3(-0.18, 0.12, -0.55 * dir_sign)
	p["knee_l"] = Vector3(-0.20, 0.46, -0.30 * dir_sign)
	return p

func blend_pose(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var out := {}
	for key in b.keys():
		if a.has(key) and a[key] is Vector3 and b[key] is Vector3:
			out[key] = (a[key] as Vector3).lerp(b[key], k)
		else:
			out[key] = b[key]
	for key in a.keys():
		if not out.has(key):
			out[key] = a[key]
	return out

func apply_pose(e: Dictionary, p_in: Dictionary) -> void:
	# v0.8: 姿态字典只读入参。旧版直接改 p(主角腿收窄 x*0.8/z*0.92)
	# 并存回 e["pose"], idle/包扎的 blend 反馈每帧再乘一次, 脚步站位
	# 逐帧向髋下收缩(平衡点约原站距一半), 躯干不变=后仰站不稳。
	var p := p_in.duplicate()
	# v0.7 滞后摆动: 转身角速度让武器/躯干/衣摆慢半拍 (ang_vel 在 update_entity 更新)
	var av := clampf(float(e.get("ang_vel", 0.0)), -9.0, 9.0)
	if absf(av) > 0.4:
		var lag := -av * 0.045
		if p.has("blade_dir"):
			p["blade_dir"] = (p["blade_dir"] as Vector3).rotated(Vector3.UP, lag)
		if p.has("blade_dir2"):
			p["blade_dir2"] = (p["blade_dir2"] as Vector3).rotated(Vector3.UP, lag * 1.2)
		if p.has("torso_rot"):
			p["torso_rot"] = (p["torso_rot"] as Vector3) + Vector3(0, lag * 0.7, clampf(av * 0.012, -0.10, 0.10))
		if p.has("hips"):
			p["hips"] = (p["hips"] as Vector3) + Vector3(clampf(av * 0.008, -0.05, 0.05), 0, 0)
	if str(e.get("kind", "")) == "hero": # 主角样板: 站位收窄, 膝自然微弯不劈腿
		for kk in ["ank_r", "ank_l", "knee_r", "knee_l"]:
			if p.has(kk):
				var vv: Vector3 = p[kk]
				p[kk] = Vector3(vv.x * 0.82, vv.y, vv.z) # 只收站宽, 纵深不缩(步幅匹配)
	e["pose"] = p_in # 存未收窄/未滞后的源姿态, blend 反馈不累积漂移
	var rig: Rig = e["rig"]
	rig.hips.position = p["hips"]
	rig.torso.position = p["torso"]
	rig.torso.rotation = p.get("torso_rot", Vector3.ZERO)
	rig.head.position = p["head"]
	rig.head.rotation = p.get("head_rot", Vector3.ZERO)
	rig.arm_r.position = p["sh_r"]; rig.fore_r.position = p["el_r"]; rig.hand_r.position = p["wr_r"]
	rig.arm_l.position = p["sh_l"]; rig.fore_l.position = p["el_l"]; rig.hand_l.position = p["wr_l"]
	rig.leg_r.position = p["hip_r"]; rig.shin_r.position = p["knee_r"]; rig.foot_r.position = p["ank_r"]
	rig.foot_r.rotation = p.get("foot_rot_r", Vector3.ZERO)
	rig.leg_l.position = p["hip_l"]; rig.shin_l.position = p["knee_l"]; rig.foot_l.position = p["ank_l"]
	rig.foot_l.rotation = p.get("foot_rot_l", Vector3.ZERO)
	if rig.sword and p.has("grip"):
		set_weapon(rig.sword, p["grip"], p["blade_dir"])
	if rig.dagger2 and p.has("grip2"):
		set_weapon(rig.dagger2, p["grip2"], p["blade_dir2"])
	(e["actor"] as Node3D).pose_actor(rig)
	if e["kind"] == "hero" and hero_scabbard != null:
		# 刀鞘随髋三轴+躯干俯仰, 不只跟高度 (蹲/前倾不脱节)
		hero_scabbard.position = hero_scabbard_base + ((p.get("hips", Vector3(0, 0.88, 0)) as Vector3) - Vector3(0, 0.88, 0))
		var tpitch := (p.get("torso_rot", Vector3.ZERO) as Vector3).x
		hero_scabbard.quaternion = Quaternion(Vector3.RIGHT, tpitch * 0.35) * hero_scabbard_base_q

func set_weapon(sw: Node3D, grip: Vector3, dir: Vector3) -> void:
	sw.position = grip
	var y := dir.normalized()
	var x := Vector3.UP.cross(y)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y).normalized()
	sw.basis = Basis(x, y, z)

func log_msg(s: String) -> void:
	log_lines.append(s)
	if log_lines.size() > 3:
		log_lines.pop_front()
	if hud_log:
		hud_log.text = "\n".join(log_lines)

# ---------- v0.8 真实拟音 (Hao 上传 CC0 weapons-apparel 包选材剪辑) ----------
# 素材: assets/audio/foley/<cat>_<i>.ogg, tools/make_foley.py 生成。
# 挥空=短促破风(派生) / 命中肉体=低沉撞击叠轻刀刃(派生) / 格挡=清脆
# 金属碰撞 / 拼刀(招架)才叠摩擦 scrape / 脚步走跑碎步分档随落地相位。
# 长矛电弧无真实素材: 不用合成 zap 冒充, 以重破风+金属声区分(缺口)。
func build_audio() -> void:
	var cats := ["whoosh_light", "whoosh_heavy", "hit_flesh", "stab_flesh",
		"clash", "clash_heavy", "scrape", "block_shield", "step_walk",
		"step_run", "step_combat", "gear_leather", "draw", "sheathe",
		"dodge", "ui"]
	var total := 0
	for cat in cats:
		var arr: Array = []
		for i in range(8):
			var path := "res://assets/audio/foley/%s_%d.ogg" % [cat, i]
			if ResourceLoader.exists(path):
				arr.append(load(path))
		if not arr.is_empty():
			sfx_variants[cat] = arr
			total += arr.size()
		print("[audio] cat=", cat, " variants=", arr.size())
	# v0.7 根修: 原 AudioStreamPlayer3D unit_size=2.2/max_distance=34, 而正交相机
	# 距人物恒 34m -> 衰减约 -24dB 且常超 max_distance 直接静音 (真机无声根因)。
	# 改全 2D 池, 音量/声像按声源距主角手动混音, 与相机距离无关。
	AudioServer.set_bus_mute(0, false)
	AudioServer.set_bus_volume_db(0, 0.0)
	for i in range(20):
		var pl := AudioStreamPlayer.new()
		pl.bus = "Master"
		add_child(pl)
		sfx_players.append(pl)
	sfx_ui_players = sfx_players
	print("[audio] variants=", total, " cats=", sfx_variants.size(), " bus_db=", AudioServer.get_bus_volume_db(0))

func unlock_audio() -> void:
	if audio_unlocked:
		return
	audio_unlocked = true
	# 首次点按确认音: 轻 UI + 拔刀, 让玩家明确知道声音已开 (iOS 手势内播放)
	play_sfx("ui", -7.0, 1.05)
	play_sfx("draw", -13.0, 1.0)
	log_msg("声音已开启")

func play_sfx(cat: String, vol_db: float, pitch: float, pos := Vector3.INF) -> void:
	if not audio_unlocked and not (demo or weapon_test or v05_test or v06_test or v07_test or v08_test or capture_dir != ""):
		return
	if not sfx_variants.has(cat):
		return
	if cat in ["clash", "clash_heavy", "scrape", "block_shield", "hit_flesh", "stab_flesh", "gear_leather"]:
		if game_t - float(sfx_cat_cooldown.get(cat, -9.0)) < 0.045:
			return
		sfx_cat_cooldown[cat] = game_t
	var variants: Array = sfx_variants[cat]
	var vi := rng.randi_range(0, variants.size() - 1)
	if variants.size() > 1 and vi == int(sfx_last_variant.get(cat, -1)):
		vi = (vi + 1) % variants.size()
	sfx_last_variant[cat] = vi
	var vol := vol_db + rng.randf_range(-1.2, 1.2)
	var pit := pitch * rng.randf_range(0.95, 1.05) # 每发微音高 ±5% * (pow(game_speed, 0.25) if game_speed > 0.0 else 1.0)
	# 距主角混音: 3m 内全音量, 14m 处约 -12dB; 声像按屏幕左右 (相机45°方位投影)
	var pan := 0.0
	if pos != Vector3.INF and not hero_e.is_empty():
		var hp: Vector3 = (hero_e["rig"] as Rig).position
		var d := pos.distance_to(hp)
		vol -= clampf((d - 3.0) * 1.1, 0.0, 14.0)
		var rel := pos - hp
		pan = clampf((rel.x - rel.z) * 0.10, -0.65, 0.65)
	var pl2: AudioStreamPlayer = null
	for cand in sfx_players:
		if not cand.playing:
			pl2 = cand
			break
	if pl2 == null:
		pl2 = sfx_players[sfx_next % sfx_players.size()]
		sfx_next += 1
	pl2.stream = variants[vi]
	pl2.volume_db = vol
	pl2.pitch_scale = pit
	# AudioStreamPlayer 无 pan 属性: 用 AudioEffectPanner 总线太重, 改左右音量近似不用;
	# 保留 pan 记录供录像混音, 实际播放全声道 (手机外放更清楚)
	pl2.play()
	sfx_played[cat] = int(sfx_played.get(cat, 0)) + 1
	sfx_event_log.append([game_t, cat, vi, vol, pit, pan])

# ---------- v0.5 头顶漂浮小字 ----------
func spawn_float(e: Dictionary, text: String, c: Color) -> void:
	if e.is_empty() or font == null:
		return
	var mine: Array = []
	for fl in floaters:
		if fl["owner"] == e:
			mine.append(fl)
	while mine.size() >= 2: # 同人限流: 新字顶旧字
		var old: Dictionary = mine.pop_front()
		(old["node"] as Label3D).queue_free()
		floaters.erase(old)
	var l := Label3D.new()
	l.text = text
	l.font = font
	l.font_size = 46
	l.pixel_size = 0.0022
	l.modulate = c
	l.outline_size = 9
	l.outline_modulate = Color(0.03, 0.02, 0.02, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	var rig: Rig = e["rig"]
	l.position = rig.position + Vector3(0, 2.52, 0)
	add_child(l)
	floaters.append({"node": l, "t": 0.0, "life": 0.85, "owner": e})
	float_count += 1

func update_floaters(delta: float) -> void:
	for i in range(floaters.size() - 1, -1, -1):
		var fl: Dictionary = floaters[i]
		fl["t"] = float(fl["t"]) + delta
		var n := fl["node"] as Label3D
		var owner: Dictionary = fl["owner"]
		if is_instance_valid(owner.get("rig")):
			var rp: Vector3 = (owner["rig"] as Rig).position
			n.position = Vector3(rp.x, rp.y + 2.52 + float(fl["t"]) * 0.5, rp.z)
		n.modulate.a = clampf((float(fl["life"]) - float(fl["t"])) / 0.35, 0.0, 1.0)
		if float(fl["t"]) > float(fl["life"]):
			n.queue_free()
			floaters.remove_at(i)

func hitstop(sec: float) -> void:
	hitstop_until_msec = Time.get_ticks_msec() + int(sec * 1000.0)

# ---------- 熟练度 ----------
func prof_of(e: Dictionary) -> int:
	return hero_prof if int(e.get("team", 1)) == 0 else enemy_prof
func prof_dur_mult(prof: int) -> float:
	return [1.28, 1.0, 0.88][prof]
func prof_dmg_mult(prof: int) -> float:
	return [0.85, 1.0, 1.10][prof]
func set_prof(is_hero: bool, prof: int) -> void:
	unlock_audio()
	play_sfx("ui", -12.0, 1.0)
	if is_hero:
		hero_prof = prof
	else:
		enemy_prof = prof
	log_msg("%s熟练度：%s（即时生效）" % ["我方" if is_hero else "敌方", PROF_NAMES[prof]])
	refresh_hud()

func set_hero_weapon_visible(v: bool) -> void:
	for k in hero_weapon_nodes.keys():
		for n in hero_weapon_nodes[k]:
			if n != null:
				(n as Node3D).visible = v and k == hero_weapon

## v0.8 包扎打断完整复位: 状态/动作/目标/进度环/武器/按钮全复位,
## 绷带只在包扎完成时扣(打断不扣), 打断后可立刻重新包扎。
func interrupt_bandage(reason: String) -> void:
	if hero_e["state"] == "bandage":
		hero_e["state"] = "idle"
		hero_e["act"] = {}
		hero_e["target"] = null
		hero_e["has_dest"] = false
		set_hero_weapon_visible(true)
		if bandage_ring:
			bandage_ring.visible = false
			bandage_lab.visible = false
		log_msg("包扎被%s打断（绷带未消耗，可重新包扎）" % reason)
		spawn_float(hero_e, "包扎打断", Color(1.0, 0.75, 0.4))
		refresh_hud()

func set_zoom(z: float) -> void:
	cam_zoom = clampf(z, 0.7, 1.8)
	cam_ortho = 9.9 / cam_zoom

## 屏幕点对应的地面世界坐标 (y=0)
func ground_at_screen(at: Vector2) -> Vector3:
	var from := cam.project_ray_origin(at)
	var dir := cam.project_ray_normal(at)
	if absf(dir.y) < 0.001:
		return cam_target
	var t := -from.y / dir.y
	return from + dir * t if t > 0.0 else cam_target

## 以屏幕锚点缩放: 锚点下地面点缩放前后保持不动 (双指中心/滚轮位置)
func zoom_at(at: Vector2, new_zoom: float) -> void:
	set_camera(cam_target, cam_ortho)
	var before := ground_at_screen(at)
	set_zoom(new_zoom)
	set_camera(cam_target, cam_ortho)
	var after := ground_at_screen(at)
	var delta := before - after
	delta.y = 0.0
	cam_pan += delta
	cam_target += delta
	_clamp_pan()

func _clamp_pan() -> void:
	cam_pan.x = clampf(cam_pan.x, -24.0, 24.0)
	cam_pan.z = clampf(cam_pan.z, -18.0, 18.0)
	cam_pan.y = 0.0

func reset_camera() -> void:
	set_zoom(1.0)
	cam_pan = Vector3.ZERO
	log_msg("视角回正 · 跟随主角")
func set_game_speed(sp: float) -> void:
	game_speed = sp
	if not (weapon_test or v05_test):
		base_time_scale = sp
	unlock_audio()
	play_sfx("ui", -12.0, 1.0)
	log_msg("倍速：%s" % ("暂停" if sp == 0.0 else str(sp) + "x"))
	refresh_hud()
func pan_by_screen(dxy: Vector2) -> void:
	var vp := get_viewport().get_visible_rect().size
	var wpp := cam_ortho / maxf(vp.y, 1.0)
	var right := Vector3(0.707, 0, -0.707)
	var up_ground := Vector3(-0.707, 0, -0.707)
	# 拖动方向跟手: 手指右移->场景右移(镜头左移), 下移->场景下移
	var move := right * dxy.x * wpp - up_ground * dxy.y * wpp * 1.25
	cam_pan -= move
	cam_target -= move # 立即跟手, 不等跟随lerp
	_clamp_pan()

func setup_shot_kind() -> void:
	if shot_kind == "closeup":
		(hero_e["rig"] as Rig).position = Vector3(0.0, 0, 0.4)
		(hero_e["rig"] as Rig).rotation.y = 0.72
		(entities[1]["rig"] as Rig).position = Vector3(1.25, 0, -0.85)
		(entities[1]["rig"] as Rig).rotation.y = 0.95
		(entities[2]["rig"] as Rig).position = Vector3(-1.25, 0, 1.65)
		(entities[2]["rig"] as Rig).rotation.y = 0.55
		cam_target = Vector3(0.0, 0.85, 0.4)
		cam_ortho = 4.6
	elif shot_kind == "floattext":
		(hero_e["rig"] as Rig).position = Vector3(-0.9, 0, 0.7)
		(hero_e["rig"] as Rig).rotation.y = 2.25
		(entities[1]["rig"] as Rig).position = Vector3(0.75, 0, -0.35)
		(entities[1]["rig"] as Rig).rotation.y = -0.9
		(entities[2]["rig"] as Rig).position = Vector3(2.6, 0, -1.7)
		(entities[2]["rig"] as Rig).rotation.y = -2.2
		entities[1]["aggro"] = true
		entities[2]["aggro"] = true
		cam_target = Vector3(0.5, 0.9, -0.3)
		cam_ortho = 5.4
	elif shot_kind == "bandage":
		(hero_e["rig"] as Rig).position = Vector3(0.2, 0, 0.4)
		(hero_e["rig"] as Rig).rotation.y = 0.30
		(entities[1]["rig"] as Rig).position = Vector3(-3.4, 0, -1.6)
		(entities[2]["rig"] as Rig).position = Vector3(3.6, 0, -2.0)
		cam_target = Vector3(0.2, 0.65, 0.3)
		cam_ortho = 3.6
	elif shot_kind == "panorama":
		# v0.7 全景对标范例机位: 整区入画 北排店/中央摊群/義體維修/废墟/前景屋顶
		(hero_e["rig"] as Rig).position = Vector3(1.2, 0, -0.8)
		(hero_e["rig"] as Rig).rotation.y = -2.35
		(entities[1]["rig"] as Rig).position = Vector3(-0.6, 0, -1.7)
		(entities[1]["rig"] as Rig).rotation.y = 1.05
		entities[1]["aggro"] = true
		(entities[2]["rig"] as Rig).position = Vector3(3.4, 0, 0.4)
		(entities[2]["rig"] as Rig).rotation.y = -2.2
		entities[2]["aggro"] = true
		cam_target = Vector3(-0.5, 0.6, -2.6)
		cam_ortho = 34.5
		if hud_layer:
			hud_layer.visible = false
	elif shot_kind == "weaponshop":
		(hero_e["rig"] as Rig).position = Vector3(-16.9, 0, -8.3)
		(hero_e["rig"] as Rig).rotation.y = -2.6
		(entities[1]["rig"] as Rig).position = Vector3(-11.0, 0, -7.8)
		cam_target = Vector3(-17.2, 1.9, -10.6)
		cam_ortho = 9.0
	elif shot_kind == "cyber":
		(hero_e["rig"] as Rig).position = Vector3(18.2, 0, -0.75)
		(hero_e["rig"] as Rig).rotation.y = 2.9
		(entities[2]["rig"] as Rig).position = Vector3(19.6, 0, 0.6)
		cam_target = Vector3(18.2, 1.7, -3.0)
		cam_ortho = 9.0
	elif shot_kind == "ruins":
		(hero_e["rig"] as Rig).position = Vector3(-16.6, 0, 6.4)
		(hero_e["rig"] as Rig).rotation.y = -1.8
		(entities[1]["rig"] as Rig).position = Vector3(-18.2, 0, 7.6)
		entities[1]["aggro"] = true
		cam_target = Vector3(-17.6, 0.8, 6.2)
		cam_ortho = 10.5
	elif shot_kind == "spin":
		(hero_e["rig"] as Rig).position = Vector3(0.2, 0, 0.2)
		(hero_e["rig"] as Rig).rotation.y = 0.9
		(entities[1]["rig"] as Rig).position = Vector3(1.9, 0, -0.9)
		entities[1]["aggro"] = true
		cam_target = Vector3(0.8, 0.9, -0.2)
		cam_ortho = 6.2
	elif shot_kind == "stance":
		(hero_e["rig"] as Rig).position = Vector3(-0.8, 0, 0.6)
		(hero_e["rig"] as Rig).rotation.y = 2.2
		(entities[1]["rig"] as Rig).position = Vector3(0.9, 0, -0.7)
		entities[1]["aggro"] = true
		cam_target = Vector3(0.1, 0.9, 0.0)
		cam_ortho = 6.8
	elif shot_kind in ["herofull", "heroclose", "herokatana", "herodagger"]:
		(hero_e["rig"] as Rig).position = Vector3(1.2, 0, -0.8)
		(hero_e["rig"] as Rig).rotation.y = 0.85
		(entities[1]["rig"] as Rig).position = Vector3(-0.7, 0, 0.9)
		(entities[1]["rig"] as Rig).rotation.y = 1.05
		entities[1]["aggro"] = true
		if shot_kind == "herodagger":
			switch_weapon("daggers")
		cam_target = Vector3(1.2, 0.95, -0.8)
		cam_ortho = 5.6 if shot_kind == "herofull" else 2.6
	elif shot_kind == "menu":
		(hero_e["rig"] as Rig).position = Vector3(-16.4, 0, -8.2)
		(hero_e["rig"] as Rig).rotation.y = -2.8
		cam_target = Vector3(-16.8, 1.0, -9.4)
		cam_ortho = 8.5
	elif shot_kind == "dagger":
		# v0.6 双匕手柄近景: 主角双匕戒备, 镜头贴近看柄露拳外+手指包握
		switch_weapon("daggers", true)
		(hero_e["rig"] as Rig).position = Vector3(0.2, 0, -1.2)
		(hero_e["rig"] as Rig).rotation.y = 2.55
		(entities[1]["rig"] as Rig).position = Vector3(-2.6, 0, -2.4)
		(entities[2]["rig"] as Rig).position = Vector3(3.2, 0, -2.8)
		cam_target = Vector3(0.2, 1.05, -1.2)
		cam_ortho = 3.1
	elif shot_kind == "shield":
		# v0.6 新武器战斗: 剑盾盾击瞬间
		switch_weapon("shield", true)
		(hero_e["rig"] as Rig).position = Vector3(0.2, 0, -1.4)
		(hero_e["rig"] as Rig).rotation.y = -2.35
		(entities[1]["rig"] as Rig).position = Vector3(-1.1, 0, -2.3)
		(entities[1]["rig"] as Rig).rotation.y = 1.0
		entities[1]["aggro"] = true
		(entities[2]["rig"] as Rig).position = Vector3(2.8, 0, -2.6)
		cam_target = Vector3(-0.2, 0.9, -1.8)
		cam_ortho = 5.6
	elif shot_kind.begins_with("v08"):
		# v0.8 姿态验图: 主角近景(侧前), 敌人站面朝方向供出招/格挡参照
		var hr: Rig = hero_e["rig"]
		hr.position = Vector3(0.2, 0, -0.8)
		hr.rotation.y = 2.15
		var fwd := Vector3(sin(hr.rotation.y), 0, cos(hr.rotation.y))
		var er: Rig = entities[1]["rig"]
		er.position = hr.position + fwd * 2.05
		er.rotation.y = hr.rotation.y + PI
		entities[1]["aggro"] = true
		(entities[2]["rig"] as Rig).position = Vector3(-14.0, 0, 6.0)
		cam_target = hr.position + Vector3(0, 0.92, 0) + fwd * 0.35
		cam_ortho = 3.4
		if shot_kind == "v08katanaclose":
			cam_target = hr.position + Vector3(0, 1.12, 0) + fwd * 0.45
			cam_ortho = 1.9
	elif shot_kind == "v09panorama":
		# 环路全景标出口: 整区入画, 西/东街口标签在两端
		(hero_e["rig"] as Rig).position = Vector3(1.2, 0, -0.8)
		cam_target = Vector3(0.2, 0.6, -1.2)
		cam_ortho = 43.0
		if hud_layer:
			hud_layer.visible = false
	elif shot_kind == "v09occlude":
		# 前景淡化: 主角在南街贴前景屋顶北侧, 该栋应半透明露出主角
		(hero_e["rig"] as Rig).position = Vector3(0.2, 0, 10.9)
		(hero_e["rig"] as Rig).rotation.y = -2.4
		cam_target = Vector3(0.2, 0.8, 9.6)
		cam_ortho = 11.0
	elif shot_kind == "v09alley":
		# 暗巷: 废墟南侧窄巷微光通路
		(hero_e["rig"] as Rig).position = Vector3(-17.8, 0, 11.1)
		(hero_e["rig"] as Rig).rotation.y = -1.57
		cam_target = Vector3(-17.8, 0.8, 10.2)
		cam_ortho = 11.0
	elif shot_kind == "v10panorama":
		(hero_e["rig"] as Rig).position = Vector3(0.0, 0, 0.0)
		cam_target = Vector3(0.0, 0.6, 0.0)
		cam_ortho = 58.0
		if hud_layer:
			hud_layer.visible = false
	elif shot_kind == "v10occlude":
		# 主角在南主街贴前景楼北侧, 前景楼整栋淡化露出全身
		(hero_e["rig"] as Rig).position = Vector3(0.0, 0, 20.5)
		(hero_e["rig"] as Rig).rotation.y = -2.4
		cam_target = Vector3(0.0, 0.8, 19.0)
		cam_ortho = 12.0
	elif shot_kind == "v10plaza":
		(hero_e["rig"] as Rig).position = Vector3(2.0, 0, 1.0)
		(hero_e["rig"] as Rig).rotation.y = -2.2
		cam_target = Vector3(0.0, 0.7, 0.0)
		cam_ortho = 16.0
	elif shot_kind == "sign":
		# v0.6 招牌近景: 修理(青)+面馆(暖黄)棚顶霓虹牌同框, 人物街面参照
		(hero_e["rig"] as Rig).position = Vector3(0.4, 0, -2.6)
		(hero_e["rig"] as Rig).rotation.y = -2.6
		(entities[1]["rig"] as Rig).position = Vector3(-3.4, 0, -2.2)
		(entities[2]["rig"] as Rig).position = Vector3(4.2, 0, -2.4)
		cam_target = Vector3(-1.1, 1.65, -4.7)
		cam_ortho = 7.8

func face_toward(e: Dictionary, target: Vector3, delta: float, rate := 10.0) -> void:
	var rig: Rig = e["rig"]
	var d := target - rig.position
	d.y = 0
	if d.length() < 0.05:
		return
	var want := atan2(d.x, d.z)
	rig.rotation.y = lerp_angle(rig.rotation.y, want, clampf(delta * rate, 0, 1))

# ---------- v0.9 开放式街区寻路 ----------
# 选型: AStarGrid2D 网格 A* (0.25m 格), 由实际碰撞矩形 (OBSTACLES+obstacles,
# 按角色半径 0.34 膨胀) 与道路可走区并集 (街道/广场/窄巷/院落) 生成。
# 不用 NavigationRegion 烘焙: 本工程碰撞本就是 2D 矩形表, 网格与碰撞同源,
# 不会出现导航面与碰撞不一致; 静态地图一次生成, 单次寻路实测见 nav_stats。
const NAV_CELL := 0.25
const NAV_ORIGIN := Vector2(-36.0, -23.5) # 网格原点 (世界 x,z)
const NAV_SIZE := Vector2i(288, 188) # 覆盖 x[-36,36] z[-23.5,23.5]
const NAV_RADIUS := 0.34 # 角色半径膨胀
# 道路可走区: 中央夜市广场 + 南北主街(西/东) + 东西支路(北/南) + 窄巷 + 废墟院落
# + 店前空地 + 双出口街口 (西出口南街西端/东出口南街东端, 通向下一街区)
const WALK_RECTS := [
	# v0.10 灰盒平面: 可行走 x[-35,35] z[-22.5,22.5] = 70x45m
	Rect2(-35.0, -22.5, 70.0, 7.0), # 北主街 净宽7
	Rect2(-35.0, 15.5, 70.0, 7.0), # 南主街 净宽7
	Rect2(-35.0, -22.5, 7.0, 45.0), # 西主街 净宽7
	Rect2(28.0, -22.5, 7.0, 45.0), # 东主街 净宽7
	Rect2(-28.0, -2.5, 56.0, 5.0), # 中央东西支路 净宽5
	Rect2(-2.5, -15.5, 5.0, 31.0), # 中央南北支路 净宽5
	Rect2(-17.25, -15.5, 4.5, 31.0), # 西南北支路 净宽4.5
	Rect2(12.75, -15.5, 4.5, 31.0), # 东南北支路 净宽4.5
	Rect2(-28.0, -10.25, 56.0, 4.5), # 北内东西支路 净宽4.5
	Rect2(-28.0, 5.75, 56.0, 4.5), # 南内东西支路 净宽4.5
	Rect2(-7.0, -6.0, 14.0, 12.0), # 中央夜市广场 14x12 交战空地
	Rect2(-28.0, -14.0, 11.0, 11.0), # 西北武器店前广场 11x11
	Rect2(17.0, 3.0, 11.0, 11.0), # 东南義體維修前广场 11x11
	Rect2(-28.0, 3.0, 11.0, 11.0), # 西南废墟院落 11x11 (墙体碰撞截出门洞)
	Rect2(17.0, -14.0, 11.0, 11.0), # 东北酒吧前空地 11x11
	Rect2(6.5, -3.0, 4.0, 6.0), # 诊所门前
]
const EXIT_POINTS := [Vector3(-31.5, 0, 21.6), Vector3(31.5, 0, 21.6)] # 西南/东南双出口
var nav_grid: AStarGrid2D
var nav_stats := {"cells": 0, "solid": 0, "walkable": 0, "last_ms": 0.0, "max_ms": 0.0, "queries": 0}
var exit_hint_cd := 0.0

func _in_walk_rects(p2: Vector2) -> bool:
	for r in WALK_RECTS:
		if (r as Rect2).has_point(p2):
			return true
	return false

func _point_blocked(p2: Vector2, grow: float) -> bool:
	if not _in_walk_rects(p2):
		return true
	for r in OBSTACLES + obstacles:
		if (r as Rect2).grow(grow).has_point(p2):
			return true
	return false

func build_nav() -> void:
	nav_grid = AStarGrid2D.new()
	nav_grid.region = Rect2i(0, 0, NAV_SIZE.x, NAV_SIZE.y)
	nav_grid.cell_size = Vector2(NAV_CELL, NAV_CELL)
	nav_grid.offset = NAV_ORIGIN + Vector2(NAV_CELL, NAV_CELL) * 0.5 # 路径点=格心世界坐标
	nav_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	nav_grid.update()
	var solid := 0
	for gy in range(NAV_SIZE.y):
		for gx in range(NAV_SIZE.x):
			var c := NAV_ORIGIN + Vector2((gx + 0.5) * NAV_CELL, (gy + 0.5) * NAV_CELL)
			if _point_blocked(c, NAV_RADIUS):
				nav_grid.set_point_solid(Vector2i(gx, gy), true)
				solid += 1
	nav_stats = {"cells": NAV_SIZE.x * NAV_SIZE.y, "solid": solid,
		"walkable": NAV_SIZE.x * NAV_SIZE.y - solid,
		"last_ms": 0.0, "max_ms": 0.0, "queries": 0}
	print("[nav] grid=", NAV_SIZE, " cell=", NAV_CELL, " walkable=",
		nav_stats["walkable"], "/", nav_stats["cells"], " obstacles=",
		OBSTACLES.size() + obstacles.size())

func _nav_cell(p: Vector3) -> Vector2i:
	return Vector2i(clampi(int(floor((p.x - NAV_ORIGIN.x) / NAV_CELL)), 0, NAV_SIZE.x - 1),
		clampi(int(floor((p.z - NAV_ORIGIN.y) / NAV_CELL)), 0, NAV_SIZE.y - 1))

func _cell_world(c: Vector2i) -> Vector3:
	return Vector3(NAV_ORIGIN.x + (c.x + 0.5) * NAV_CELL, 0,
		NAV_ORIGIN.y + (c.y + 0.5) * NAV_CELL)

## 目标落在建筑/摊位/界外时, 螺旋找最近可走点 (点击建筑=走到其边缘)
func nearest_walkable(p: Vector3) -> Vector3:
	if nav_grid == null:
		return p
	var c0 := _nav_cell(p)
	if not nav_grid.is_point_solid(c0):
		# 格内可走但点本身贴墙时仍吸附到格心附近的安全点
		if not _point_blocked(Vector2(p.x, p.z), NAV_RADIUS):
			return Vector3(p.x, 0, p.z)
		return _cell_world(c0)
	for rad in range(1, 40):
		var best := Vector2i(-1, -1)
		var best_d := 1e9
		for dy in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				if maxi(absi(dx), absi(dy)) != rad:
					continue
				var c := c0 + Vector2i(dx, dy)
				if c.x < 0 or c.y < 0 or c.x >= NAV_SIZE.x or c.y >= NAV_SIZE.y:
					continue
				if nav_grid.is_point_solid(c):
					continue
				var d := _cell_world(c).distance_squared_to(p)
				if d < best_d:
					best_d = d
					best = c
		if best.x >= 0:
			return _cell_world(best)
	return p

func _segment_clear(a: Vector3, b: Vector3) -> bool:
	# 格查询版 (网格已按半径膨胀): 沿线采样格心, 相邻格也查保净空
	if nav_grid == null:
		return true
	var d := a.distance_to(b)
	var steps := maxi(1, int(ceil(d / 0.12)))
	for i in range(1, steps):
		var p := a.lerp(b, float(i) / float(steps))
		var c := _nav_cell(p)
		if nav_grid.is_point_solid(c):
			return false
	return true

## A* 寻路 + 视线拉直平滑 (不贴墙刮擦: 平滑段按半径+0.03 净空校验)
func find_path(from_p: Vector3, to_p: Vector3) -> Array:
	if nav_grid == null:
		return [to_p]
	var t0 := Time.get_ticks_usec()
	var start := nearest_walkable(from_p)
	var goal := nearest_walkable(to_p)
	var raw := nav_grid.get_point_path(_nav_cell(start), _nav_cell(goal))
	var pts: Array = []
	if raw.is_empty():
		pts = [goal]
	else:
		for rp in raw:
			pts.append(Vector3(rp.x, 0, rp.y))
		if pts[0].distance_to(start) > 0.05:
			pts.push_front(start)
		if pts[-1].distance_to(goal) > 0.05:
			pts.append(goal)
		# 拉直: 从当前点尽量跳到最远可见点
		var smooth: Array = [pts[0]]
		var i := 0
		while i < pts.size() - 1:
			var j := pts.size() - 1
			while j > i + 1 and not _segment_clear(pts[i], pts[j]):
				j -= 1
			smooth.append(pts[j])
			i = j
		pts = smooth
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	nav_stats["last_ms"] = ms
	nav_stats["max_ms"] = maxf(float(nav_stats["max_ms"]), ms)
	nav_stats["queries"] = int(nav_stats["queries"]) + 1
	return pts

## 给实体算/刷新路径 (dest 变化或无路径时); 返回路径点数
func ensure_path(e: Dictionary, dest: Vector3, force := false) -> int:
	var cur_dest: Vector3 = e.get("path_dest", Vector3.INF)
	if force or not e.has("path") or (e["path"] as Array).is_empty() \
			or cur_dest.distance_to(dest) > 0.55:
		var rig: Rig = e["rig"]
		e["path"] = find_path(rig.position, dest)
		e["path_i"] = 0
		e["path_dest"] = dest
		e["path_stuck_t"] = 0.0
		e["path_last_pos"] = rig.position
	return (e["path"] as Array).size()


func collide(pos: Vector3) -> Vector3:
	# v0.9 拆除硬编码街区边界: 只留世界软边界(出口街口之外), 可达性由寻路图决定
	pos.x = clampf(pos.x, -35.2, 35.2)
	pos.z = clampf(pos.z, -22.7, 22.7)
	for r in OBSTACLES + obstacles:
		var rect: Rect2 = r
		var p2 := Vector2(pos.x, pos.z)
		if rect.grow(0.32).has_point(p2):
			var left := absf(p2.x - (rect.position.x - 0.32))
			var right := absf(p2.x - (rect.end.x + 0.32))
			var top := absf(p2.y - (rect.position.y - 0.32))
			var bot := absf(p2.y - (rect.end.y + 0.32))
			var m := minf(minf(left, right), minf(top, bot))
			if m == left: pos.x = rect.position.x - 0.32
			elif m == right: pos.x = rect.end.x + 0.32
			elif m == top: pos.z = rect.position.y - 0.32
			else: pos.z = rect.end.y + 0.32
	return pos


func cmd_move(dest: Vector3) -> void:
	if hero_e["dead"]:
		return
	if shop_open_id != "":
		close_shop()
	interrupt_bandage("移动")
	auto_suppress_t = 2.5 # 玩家点击地面=手动覆盖自动对峙(撤退优先)
	hero_e["dest"] = nearest_walkable(dest)
	ensure_path(hero_e, hero_e["dest"], true)
	hero_e["has_dest"] = true
	hero_e["target"] = null
	hero_e["loot_target"] = null
	hero_e["state"] = "move"
	hero_e["act"] = {}


func cmd_attack(e: Dictionary) -> void:
	if hero_e["dead"] or e["dead"]:
		return
	interrupt_bandage("交战")
	auto_suppress_t = 0.0 # 点新目标切换对手
	hero_e["target"] = e
	hero_e["loot_target"] = null
	hero_e["has_dest"] = false
	hero_e["state"] = "combat"
	e["aggro"] = true
	log_msg("锁定「%s」" % e["name"])


func cmd_loot(e: Dictionary) -> void:
	interrupt_bandage("搜刮")
	auto_suppress_t = 2.5
	hero_e["loot_target"] = e
	hero_e["target"] = null
	hero_e["state"] = "loot"


func cmd_bandage() -> void:
	unlock_audio()
	if hero_e["dead"] or bandages <= 0:
		log_msg("没有绷带了")
		return
	# 真在包扎才忽略; 状态残留(act已被覆盖)时自愈允许重开
	if hero_e["state"] == "bandage" and str(hero_e["act"].get("type", "")) == "bandage":
		return
	hero_e["state"] = "bandage"
	hero_e["act"] = {"type": "bandage", "t": 0.0, "dur": 3.2, "sfx_t": 0.0}
	hero_e["target"] = null
	hero_e["loot_target"] = null
	hero_e["has_dest"] = false
	hero_e["vel"] = Vector3.ZERO
	set_hero_weapon_visible(false) # 包扎收起武器, 不穿身
	play_sfx("gear_leather", -13.0, 0.95, (hero_e["rig"] as Rig).position + Vector3(0, 0.7, 0))
	spawn_float(hero_e, "包扎", Color(0.75, 1.0, 0.88))
	log_msg("蹲下包扎中…移动/受击会打断（打断不扣绷带）")
	refresh_hud()

func spawn_sparks(pos: Vector3, c: Color) -> void:
	for i in range(10):
		var s := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.03, 0.03, 0.14)
		bm.material = M(Color(0.2, 0.15, 0.05), 0.4, 0.0, c, 3.2)
		s.mesh = bm
		s.position = pos
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(s)
		sparks.append({"node": s, "vel": Vector3(rng.randf_range(-1.6, 1.6), rng.randf_range(0.6, 2.4), rng.randf_range(-1.6, 1.6)), "t": 0.0})


## v0.8 仇恨自动对峙反击: 被攻击/被锁定/格挡招架后自行转入对峙立回
## 并反击该对手, 不等玩家点击。玩家点击地面移动/搜刮设抑制窗可覆盖
## (撤退优先), 点新目标切换对手; 包扎中/菜单中不触发(被打先按打断
## 规则, 打断后由受击触发)。敌人同理(aggro+combat)。
func auto_engage(victim: Dictionary, attacker: Dictionary, reason: String) -> void:
	if victim.is_empty() or attacker.is_empty() or victim["dead"] or attacker["dead"]:
		return
	if victim["kind"] != "hero":
		victim["aggro"] = true
		victim["target"] = attacker
		victim["state"] = "combat"
		victim["cool"] = minf(float(victim["cool"]), 0.40)
		print("[auto-engage] ", victim["name"], " -> ", attacker["name"], " reason=", reason)
		return
	if shop_open_id != "" or victim["state"] == "bandage":
		return
	if auto_suppress_t > 0.0 and victim["state"] in ["move", "loot"]:
		# 抑制只覆盖玩家正在执行的移动/搜刮指令; 已到达站定被打立刻对峙
		print("[auto-engage] suppressed t=", snappedf(auto_suppress_t, 0.01), " reason=", reason)
		return
	var already: bool = victim["state"] == "combat" and victim.get("target", {}) == attacker
	victim["target"] = attacker
	victim["loot_target"] = null
	victim["has_dest"] = false
	victim["state"] = "combat"
	attacker["aggro"] = true
	attacker["target"] = victim
	# 及时反击: 冷却压到0.35内(格挡/招架已有反击窗时更短)
	victim["cool"] = minf(float(victim["cool"]), 0.35)
	if not already:
		auto_engage_count += 1
		spawn_float(victim, "自动对峙", Color(0.55, 0.95, 0.90))
		log_msg("被「%s」盯上，自动对峙反击（点地面可撤退）" % attacker["name"])
		print("[auto-engage] hero -> ", attacker["name"], " reason=", reason, " count=", auto_engage_count)

func hurt(e: Dictionary, dmg: float, from_pos: Vector3, react_dur := 0.48, attacker: Dictionary = {}) -> void:
	if e["dead"]:
		return
	e["hp"] = maxf(0.0, float(e["hp"]) - dmg)
	e["flash"] = 0.18
	e["aggro"] = true
	spawn_float(e, "-%d" % int(round(dmg)), Color(1.0, 0.55, 0.48))
	if e["kind"] == "hero":
		stats["enemy_dmg"] = float(stats["enemy_dmg"]) + dmg
		if rng.randf() < 0.55 and not e["bleed"]:
			e["bleed"] = true
			log_msg("出血了！撤回诊所包扎")
		if e["state"] == "bandage":
			interrupt_bandage("受击")
	else:
		if int(e.get("team", 1)) == 1:
			stats["hero_dmg"] = float(stats["hero_dmg"]) + dmg
		if rng.randf() < 0.4:
			e["bleed"] = true
	if float(e["hp"]) <= 0.0:
		e["dead"] = true
		e["state"] = "dead"
		e["act"] = {}
		e["vel"] = Vector3.ZERO
		e["knock_vel"] = Vector3.ZERO
		e["respawn_t"] = 5.0 # 测试阶段: 5秒后街口刷新 (尸体上限=敌人数, 复用清理)
		if e["kind"] == "hero":
			hero_respawn_t = 0.9 # 立刻重生: 倒地0.9s+黑闪, 不等结算
			if bandage_ring:
				bandage_ring.visible = false
				bandage_lab.visible = false
		var rig: Rig = e["rig"]
		rig.rotation.x = -PI / 2.0 + 0.12
		rig.position.y = 0.16
		apply_pose(e, pose_guard(e["kind"]))
		log_msg("「%s」倒下了，点尸体搜刮（稍后街口刷新）" % e["name"] if e["kind"] != "hero" else "你倒在了夜市街上…")
		if not attacker.is_empty():
			auto_engage(e, attacker, "受击")
	else:
		var cur: Dictionary = e["act"]
		if cur.get("type", "") == "attack":
			var k := float(cur.get("t", 0.0)) / maxf(float(cur.get("dur", 1.0)), 0.01)
			var hit_k := float(cur.get("hit_k_eff", (cur["move"] as Dictionary).get("hit_k", 0.52)))
			# 低熟练易被打断: 前摇期受击按熟练度概率打断 (旷野打断思路)
			var interrupt_p: float = [0.65, 0.30, 0.10][prof_of(e)]
			if k < hit_k and rng.randf() < interrupt_p:
				e["act"] = {"type": "hit", "t": 0.0, "dur": react_dur}
				stats["interrupts"] = int(stats["interrupts"]) + 1
				spawn_float(e, "打断！", Color(1.0, 0.80, 0.35))
				log_msg("「%s」出招被打断" % e["name"])
			# 已过命中点: 收招霸体, 只掉血不打断
		elif cur.get("type", "") != "bandage":
			e["act"] = {"type": "hit", "t": 0.0, "dur": react_dur}


func start_attack(e: Dictionary, foe: Dictionary) -> void:
	var moves: Array = hero_moves() if e["kind"] == "hero" else enemy_moves(e["kind"])
	var mv: Dictionary = moves[rng.randi() % moves.size()]
	if e["kind"] == "hero" and force_move_name != "":
		for m3 in moves:
			if m3["name"] == force_move_name:
				mv = m3
		force_move_name = ""
	var prof := prof_of(e)
	var is_counter: bool = float(e.get("counter_t", 0.0)) > 0.0
	if is_counter:
		# 反击招: 太刀突刺/长矛挑击/双匕旋身 (池内存在才用, 新手未解锁则普通招)
		var want: String = {"katana": "突刺", "spear": "挑击", "daggers": "旋身双刃",
			"great": "重刃横扫", "single": "绕腕刺", "shield": "盾击"}.get(hero_weapon, "突刺")
		if e["kind"] != "hero":
			want = "爪击" if e["kind"] == "claw" else "电弧突刺"
		for m2 in moves:
			if m2["name"] == want:
				mv = m2
		e["counter_t"] = 0.0
		e["counter"] = false
		stats["counters"] = int(stats["counters"]) + 1
		spawn_float(e, "反击！", Color(1.0, 0.85, 0.40))
		log_msg("格挡反击！")
	var dur := float(mv["dur"]) * prof_dur_mult(prof)
	if is_counter:
		dur *= 0.68 if (e["kind"] == "hero" and stance == "防反") else 0.82 # 旷野反击加速
	# v0.7 回旋类: 总时长x1.4, 蓄势反扭->转体加速->余势再转半圈减速收招
	var hit_k_eff := float(mv.get("hit_k", 0.52))
	if bool(mv.get("spin", false)):
		dur *= 1.40
		hit_k_eff = hit_k_eff / 1.40
	e["act"] = {"type": "attack", "t": 0.0, "dur": dur, "move": mv,
		"foe": foe, "hit_done": false, "counter": is_counter, "hit_k_eff": hit_k_eff,
		"base_rot": (e["rig"] as Rig).rotation.y}
	# 踏入打击落脚锁定: 前脚落点世界坐标固定(踏步落点在身前), 身体
	# 前冲时脚不随身体滑; 太刀右足前(剑道踏込), 其余左脚前。
	var plant_foot := "ank_r" if (e["kind"] == "hero" and hero_weapon == "katana") else "ank_l"
	var rig0: Rig = e["rig"]
	var to_foe0 := (foe["rig"] as Rig).position - rig0.position
	to_foe0.y = 0
	var plant_dist := clampf(to_foe0.length() * 0.42, 0.45, 0.95)
	var plant_world := rig0.position + (to_foe0.normalized() if to_foe0.length() > 0.01 else Vector3.FORWARD) * plant_dist
	plant_world.y = 0.09
	e["plant"] = {"foot": plant_foot, "world": plant_world}
	# 冷却在出招时设定 (旷野 _choose_act): 玩家1.4-2.1/敌人1.7-2.6, 武器与打法倍率
	if is_counter:
		e["cool"] = 0.45 if (e["kind"] == "claw" or (e["kind"] == "hero" and hero_weapon == "daggers")) else 0.9
	else:
		var cd := rng.randf_range(1.4, 2.1) if e["kind"] == "hero" else rng.randf_range(1.7, 2.6)
		if e["kind"] == "hero":
			cd *= float(WEAPON_STATS[hero_weapon]["cool_mult"])
			cd *= 0.58 if stance == "进攻" else (1.65 if stance == "防反" else 1.0)
		else:
			cd *= 0.58 if e["kind"] == "claw" else 0.82 * 1.35 # 安保偏守势出手慢
			cd *= [1.35, 1.0, 0.72][prof] # 高手压迫感: 出手更频
			# 围攻节流: 已有同队在打同一目标时出手间隔拉长, 不集火秒人
			var gang := 0
			for e2 in entities:
				if e2 != e and not e2["dead"] and not e2.get("parked", false) \
						and int(e2.get("team", 1)) == int(e.get("team", 1)) and e2.get("target", null) == foe:
					gang += 1
			if gang >= 1:
				cd *= 1.45
			if gang >= 2:
				cd *= 1.35
		e["cool"] = cd
	if e["kind"] == "hero":
		stats["hero_attacks"] = int(stats["hero_attacks"]) + 1
	else:
		stats["enemy_attacks"] = int(stats["enemy_attacks"]) + 1
	# 被锁定即对峙: 敌人出手锁定主角->主角自动对峙; 主角出手->敌人仇恨
	if foe["kind"] == "hero":
		auto_engage(foe, e, "被锁定")
	else:
		foe["aggro"] = true
		if foe.get("target", null) == null:
			foe["target"] = e
	spawn_float(e, str(mv["name"]), Color(1, 1, 1))
	# 挥空破风(短促, 低于命中声): 六武器在真实拟音内区分音高/轻重
	# 双匕轻快高 / 直刃脆 / 太刀中 / 剑盾略闷 / 长矛低沉长 / 重刃最沉
	var wk: String = hero_weapon if e["kind"] == "hero" else e["kind"]
	var pitch: float = {"daggers": 1.18, "claw": 1.15, "single": 1.08, "katana": 0.98,
		"shield": 0.94, "spear": 0.88, "great": 0.80}.get(wk, 1.0)
	var heavy_whoosh: bool = wk in ["great", "spear"] or bool(mv.get("heavy", false))
	var pos: Vector3 = (e["rig"] as Rig).position + Vector3(0, 1.3, 0)
	play_sfx("whoosh_heavy" if heavy_whoosh else "whoosh_light",
		-11.0 if heavy_whoosh else -14.0, pitch, pos)
	# 长矛电弧: 包内无真实电弧素材, 不合成冒充(缺口); 盾击闷响在命中时叠
	if e["kind"] == "hero":
		log_msg(str(mv["name"]))


## v0.7 血量重做: 单刀占血池 8-15%, 重刃高手上限 20% 硬顶, 护甲参与, 绝不一刀秒
func calc_damage(att: Dictionary, foe: Dictionary, mv: Dictionary) -> float:
	var dmg := float(mv["dmg"]) * prof_dmg_mult(prof_of(att))
	if bool(att.get("act", {}).get("counter", false)) and att["kind"] == "hero" and stance == "防反":
		dmg *= 1.25 # 防反反击加成 (原1.35下调)
	if att["kind"] == "hero" and stance == "进攻":
		dmg *= 1.10 # 原1.18下调
	if foe["kind"] == "hero" and stance == "死守":
		dmg *= 0.45
	dmg *= 1.0 - float(foe.get("armor", 0.0)) # 护甲: 安保12%/主角8%/混混0
	dmg = minf(dmg, float(foe["maxhp"]) * 0.20) # 硬顶: 任何一刀不超血池20%
	return dmg

func resolve_hit(att: Dictionary, foe: Dictionary, mv: Dictionary) -> void:
	var arig: Rig = att["rig"]
	var frig: Rig = foe["rig"]
	var dist := arig.position.distance_to(frig.position)
	# 射程按身体表面: 中心距判定 = 招式 reach (旷野中心距), 且不小于半径和
	var reach := float(mv.get("reach", att["reach"]))
	if foe["dead"]:
		return
	if dist > reach:
		spawn_float(att, "挥空", Color(0.78, 0.78, 0.75))
		return
	var mid := (arig.position + frig.position) * 0.5 + Vector3(0, 1.25, 0)
	var back := frig.position - arig.position
	back.y = 0
	back = back.normalized() if back.length() > 0.01 else Vector3.FORWARD
	var att_prof := prof_of(att)
	var foe_prof := prof_of(foe)
	var dmg := calc_damage(att, foe, mv)
	# 防御概率: 打法基础 + 武器修正 + 熟练度修正
	var parry_p := 0.0
	var block_p := 0.0
	var dodge_p := 0.0
	if foe["kind"] == "hero":
		if stance == "防反": parry_p = 0.38; block_p = 0.25
		elif stance == "死守": parry_p = 0.12; block_p = 0.42
		else: parry_p = 0.05; block_p = 0.08
		parry_p += float(WEAPON_STATS[hero_weapon]["parry"])
		dodge_p = float(WEAPON_STATS[hero_weapon]["dodge"])
		parry_p += [-0.12, 0.0, 0.12][hero_prof]
		block_p += [-0.10, 0.0, 0.10][hero_prof]
		dodge_p += [-0.06, 0.0, 0.06][hero_prof]
	else:
		parry_p = [0.02, 0.06, 0.16][foe_prof]
		block_p = [0.04, 0.10, 0.22][foe_prof]
		dodge_p = [0.02, 0.05, 0.12][foe_prof]
	if att["kind"] == "hero" and hero_weapon == "great" and bool(mv.get("break_guard", false)):
		parry_p *= 0.55 # 重刃破防: 招架/格挡概率大降
		block_p *= 0.60
	parry_p = clampf(parry_p, 0.0, 0.72)
	block_p = clampf(block_p, 0.0, 0.78)
	dodge_p = clampf(dodge_p, 0.0, 0.45)
	var roll := rng.randf()
	# v0.8 包扎中无防御判定: 旧版招架/格挡/闪身分支把 act 覆盖成
	# parry/dodge 却不改 state="bandage", 动作结束后状态残留,
	# cmd_bandage 永远 early-return = 打断后无法重新包扎(真根因)。
	# 包扎被打一律走命中->hurt->interrupt_bandage 完整复位。
	if foe["kind"] == "hero" and foe["state"] == "bandage":
		parry_p = 0.0
		block_p = 0.0
		dodge_p = 0.0
	if roll < parry_p:
		# 招架: react0.40 顿帧0.045 反击窗防反0.75/进攻0.60/死守0 (旷野)
		foe["act"] = {"type": "parry", "t": 0.0, "dur": 0.40} # 格挡模型真到位, 出招中也收招格挡
		foe["counter_t"] = 0.0 if (foe["kind"] == "hero" and stance == "死守") else (0.75 if (foe["kind"] == "hero" and stance == "防反") else 0.60)
		foe["counter"] = float(foe["counter_t"]) > 0.0
		foe["cool"] = minf(float(foe["cool"]), 0.25 if foe_prof == 2 else 0.45)
		spawn_sparks(mid, Color(0.55, 0.95, 1.0))
		spawn_float(foe, "招架", Color(0.45, 0.95, 0.95))
		# 拼刀: 清脆碰撞 + 摩擦声(摩擦只在拼刀/招架出现)
		play_sfx("clash_heavy" if (att["kind"] == "hero" and hero_weapon == "great") else "clash", -5.0, 1.0, mid)
		play_sfx("scrape", -13.0, 1.0, mid)
		hitstop(0.045)
		if foe["kind"] == "hero": stats["hero_parry"] = int(stats["hero_parry"]) + 1
		else: stats["enemy_parry"] = int(stats["enemy_parry"]) + 1
		log_msg("「%s」招架！" % foe["name"])
		auto_engage(foe, att, "招架")
		att["inertia_vel"] = -back * 3.0 # 招架弹开更远
		att["recover_t"] = 0.45
		return
	if roll < parry_p + block_p:
		# 格挡: react0.44 顿帧0.06 击退0.28 (对长矛压进-0.55) 反击窗0.70/0.45/0
		foe["act"] = {"type": "parry", "t": 0.0, "dur": 0.44} # 同上
		foe["counter_t"] = 0.0 if (foe["kind"] == "hero" and stance == "死守") else (0.70 if (foe["kind"] == "hero" and stance == "防反") else 0.45)
		foe["counter"] = float(foe["counter_t"]) > 0.0
		foe["cool"] = minf(float(foe["cool"]), 0.30 if foe_prof == 2 else 0.50)
		var att_spear: bool = att["kind"] == "spear" or (att["kind"] == "hero" and hero_weapon == "spear")
		var foe_spear: bool = foe["kind"] == "spear" or (foe["kind"] == "hero" and hero_weapon == "spear")
		var kb := -0.55 if (att_spear and not foe_spear) else 0.28
		foe["knock_vel"] = back * kb * 7.0
		spawn_sparks(mid, Color(1.0, 0.78, 0.35))
		spawn_float(foe, "格挡", Color(0.45, 0.95, 0.95))
		# 格挡: 清脆金属碰撞(无摩擦); 盾挡闷击; 重刃攻方格挡更沉
		if foe["kind"] == "hero" and hero_weapon == "shield":
			play_sfx("block_shield", -5.0, 1.0, mid)
		elif att["kind"] == "hero" and hero_weapon == "great":
			play_sfx("clash_heavy", -5.0, 0.95, mid)
		else:
			play_sfx("clash", -5.5, 1.02, mid)
		hitstop(0.06)
		if foe["kind"] == "hero": stats["hero_block"] = int(stats["hero_block"]) + 1
		else: stats["enemy_block"] = int(stats["enemy_block"]) + 1
		log_msg("「%s」格挡！" % foe["name"])
		auto_engage(foe, att, "格挡")
		# v0.7 格挡碎伤 15% (剑盾5%) + 攻方被弹开半步卸力
		var chip := dmg * (0.05 if (foe["kind"] == "hero" and hero_weapon == "shield") else 0.15)
		if chip >= 1.0:
			foe["hp"] = maxf(1.0, float(foe["hp"]) - chip)
			spawn_float(foe, "-%d" % int(round(chip)), Color(0.85, 0.75, 0.55))
		att["inertia_vel"] = -back * 2.6
		att["recover_t"] = 0.42
		return
	if roll < parry_p + block_p + dodge_p and foe["act"].is_empty():
		# 闪身: 双匕0.34s/1.18m 长矛0.42s/0.62m 其余0.42s/1.05m (旷野)
		var foe_dagger: bool = foe["kind"] == "claw" or (foe["kind"] == "hero" and hero_weapon == "daggers")
		var foe_spear2: bool = foe["kind"] == "spear" or (foe["kind"] == "hero" and hero_weapon == "spear")
		var ddur := 0.34 if foe_dagger else 0.42
		var ddist := 1.18 if foe_dagger else (0.62 if foe_spear2 else 1.05)
		var side := back.cross(Vector3.UP) * (1.0 if rng.randf() < 0.5 else -1.0)
		foe["act"] = {"type": "dodge", "t": 0.0, "dur": ddur, "dir": side, "dist": ddist}
		foe["counter_t"] = 0.95 if foe_dagger else 0.60
		foe["counter"] = true
		spawn_float(foe, "闪身", Color(0.80, 0.95, 0.80))
		play_sfx("dodge", -13.0, 1.10 if foe_dagger else 1.0, frig.position + Vector3(0, 1.1, 0))
		if foe["kind"] == "hero": stats["hero_dodge"] = int(stats["hero_dodge"]) + 1
		else: stats["enemy_dodge"] = int(stats["enemy_dodge"]) + 1
		log_msg("「%s」闪身避开" % foe["name"])
		auto_engage(foe, att, "闪身")
		return
	# 命中: 顿帧重0.10/轻0.065, 硬直0.48(双匕攻方0.44), 击退按伤害 (旷野)
	var att_dagger: bool = att["kind"] == "claw" or (att["kind"] == "hero" and hero_weapon == "daggers")
	var kb2 := clampf(dmg * 0.016, 0.10, 0.30) if att_dagger else clampf(dmg * 0.028, 0.22, 0.55)
	if bool(mv.get("bash", false)):
		kb2 = 0.85 # 盾击/柄击推开
	foe["knock_vel"] = back * kb2 * 7.0
	spawn_sparks(mid, Color(0.95, 0.30, 0.25))
	# 命中肉体: 低沉撞击叠轻刀刃(文件内已混层); 盾击/柄击再叠闷击
	play_sfx("stab_flesh" if bool(mv.get("stab", false)) else "hit_flesh",
		-5.0, 0.90 if bool(mv.get("heavy", false)) else 1.0, mid)
	if bool(mv.get("bash", false)):
		play_sfx("block_shield", -7.0, 0.92, mid)
	hitstop(0.10 if bool(mv.get("heavy", false)) else 0.065)
	hurt(foe, dmg, arig.position, 0.44 if att_dagger else 0.48, att)


func update_entity(e: Dictionary, delta: float) -> void:
	if e.get("parked", false):
		return
	var rig: Rig = e["rig"]
	var lab: Label3D = e["label"]
	var bar: Label3D = e["bar"]
	lab.position = rig.position + Vector3(0, 2.30, 0)
	bar.position = rig.position + Vector3(0, 2.08, 0)
	var frac := clampf(float(e["hp"]) / float(e["maxhp"]), 0, 1)
	bar.text = "█".repeat(int(round(frac * 8.0))) + "░".repeat(8 - int(round(frac * 8.0)))
	lab.visible = not e["dead"] and e["kind"] != "hero"
	bar.visible = not e["dead"] and (e["kind"] == "hero" or e["aggro"])
	if e["dead"]:
		if e["kind"] == "hero":
			if hero_respawn_t > 0.0:
				hero_respawn_t -= delta
				if respawn_flash:
					respawn_flash.color.a = clampf(0.85 * (1.0 - hero_respawn_t / 0.9), 0.0, 0.85)
				if hero_respawn_t <= 0.0:
					respawn_hero()
			return
		# 测试阶段刷新: 倒下5秒后街口走入复活 (尸体复用清理, 上限=敌人数)
		if e["kind"] != "hero":
			e["respawn_t"] = float(e.get("respawn_t", 5.0)) - delta
			if float(e["respawn_t"]) <= 0.0:
				respawn_enemy(e)
		return
	if e["bleed"]:
		e["hp"] = maxf(1.0, float(e["hp"]) - delta * (1.2 if e["kind"] == "hero" else 1.4))
	e["cool"] = maxf(0.0, float(e["cool"]) - delta)
	if e["kind"] == "hero":
		auto_suppress_t = maxf(0.0, auto_suppress_t - delta)
		# 包扎状态看门狗: state=bandage 但 act 不是包扎=残留, 立刻复位
		if e["state"] == "bandage" and str(e["act"].get("type", "")) != "bandage":
			interrupt_bandage("状态复位")
	e["counter_t"] = maxf(0.0, float(e.get("counter_t", 0.0)) - delta)
	e["retreat_t"] = maxf(0.0, float(e.get("retreat_t", 0.0)) - delta)
	# 击退滑行 (指数衰减, 总位移=设定击退距)
	var kv: Vector3 = e.get("knock_vel", Vector3.ZERO)
	if kv.length() > 0.02:
		rig.position = collide(rig.position + kv * delta)
		e["knock_vel"] = kv * exp(-7.0 * delta)
	# v0.7 惯性步: 收招/被弹开的余势滑行, 指数衰减自然刹住
	var iv: Vector3 = e.get("inertia_vel", Vector3.ZERO)
	if iv.length() > 0.03:
		rig.position = collide(rig.position + iv * delta)
		e["inertia_vel"] = iv * exp(-3.4 * delta)
	e["recover_t"] = maxf(0.0, float(e.get("recover_t", 0.0)) - delta)
	# 角速度 (供武器/衣摆滞后)
	var drot := wrapf(rig.rotation.y - float(e.get("prev_rot", rig.rotation.y)), -PI, PI)
	e["prev_rot"] = rig.rotation.y
	e["ang_vel"] = lerpf(float(e.get("ang_vel", 0.0)), drot / maxf(delta, 0.001), clampf(delta * 10.0, 0, 1))
	var act: Dictionary = e["act"]
	if not act.is_empty():
		act["t"] = float(act["t"]) + delta
		var t := float(act["t"])
		var dur := float(act["dur"])
		match str(act["type"]):
			"attack":
				var mv: Dictionary = act["move"]
				var foe: Dictionary = act["foe"]
				var k := t / dur
				var hit_k := float(act.get("hit_k_eff", mv.get("hit_k", 0.52)))
				var is_spin: bool = bool(mv.get("spin", false))
				if is_instance_valid(foe.get("rig")) and not is_spin:
					# 出手后转向惯性: 命中后转速降至35%, 不瞬间黏住目标
					var tr := float(e["turn"]) * (1.0 if k < hit_k else 0.35)
					face_toward(e, (foe["rig"] as Rig).position, delta, tr)
					# 踏入打击: 速度按 smoother 曲线 (起步缓/中段快/落点缓)
					var d0 := rig.position.distance_to((foe["rig"] as Rig).position)
					var min_d := float(mv.get("reach", 2.0)) * 0.42
					if k > 0.20 and k < hit_k + 0.14 and d0 > min_d:
						var dir2 := ((foe["rig"] as Rig).position - rig.position)
						dir2.y = 0
						var lk := clampf((k - 0.20) / maxf(hit_k - 0.06, 0.1), 0.0, 1.0)
						var lspd := float(mv.get("lunge", 2.0)) * (0.35 + 1.15 * sin(lk * PI))
						rig.position = collide(rig.position + dir2.normalized() * lspd * delta)
				# 三段姿态: 蓄势扭腰沉髋 -> 打击 smoother -> 收招过冲回正
				var wind_end := maxf(hit_k - 0.20, 0.08)
				var strike_end := hit_k + 0.12
				var pose: Dictionary
				if k < wind_end:
					var kw := smoother(k / wind_end)
					pose = blend_pose(pose_guard(e["kind"]), mv["wind"], kw)
					pose["hips"] = (pose["hips"] as Vector3) + Vector3(0, -0.055 * sin(kw * PI * 0.5), -0.05 * kw)
					pose["torso_rot"] = (pose["torso_rot"] as Vector3) + Vector3(0, -0.28 * kw, 0)
				elif k < strike_end:
					var ks := smoother((k - wind_end) / maxf(strike_end - wind_end, 0.05))
					pose = blend_pose(mv["wind"], mv["strike"], ks)
					pose["hips"] = (pose["hips"] as Vector3) + Vector3(0, -0.03 * sin(ks * PI), 0.07 * ks)
					pose["torso_rot"] = (pose["torso_rot"] as Vector3) + Vector3(0, lerpf(-0.28, 0.22, ks), 0)
				else:
					var kr := clampf((k - strike_end) / maxf(1.0 - strike_end, 0.05), 0.0, 1.0)
					# 收招带余势过冲: 先越过戒备位再回正, 不是线性停死
					var kb := smoother(kr) + 0.16 * sin(kr * PI) * (1.0 - kr)
					pose = blend_pose(mv["strike"], pose_guard(e["kind"]), kb)
					pose["torso_rot"] = (pose["torso_rot"] as Vector3) + Vector3(0, 0.22 * (1.0 - smoother(kr)), 0)
					# 收招踏步卸力: 后段一脚前踏刹住
					if kr > 0.35:
						var stepk := sin(clampf((kr - 0.35) / 0.65, 0.0, 1.0) * PI)
						pose = blend_pose(pose, pose_brake(e["kind"], 1.0), stepk * 0.55)
				if not act["hit_done"] and k >= hit_k:
					act["hit_done"] = true
					resolve_hit(e, foe, mv)
				if is_spin:
					# 全身角动量: 先反扭蓄势-0.38rad, 再 smoother 转满一圈+余势半圈,
					# 角速度两端为0中段峰值, 转完自然减速停在背身位再靠立回转回
					var theta := 0.0
					if k < 0.20:
						theta = -0.38 * smoother(k / 0.20)
					else:
						theta = -0.38 + (TAU + PI + 0.38) * smoother((k - 0.20) / 0.80)
					rig.rotation.y = float(act["base_rot"]) + theta
					# 转体中重心沉降+衣摆滞后由 ang_vel 驱动
					pose["hips"] = (pose["hips"] as Vector3) + Vector3(0, -0.06 * sin(clampf(k, 0.0, 1.0) * PI), 0)
				# 落脚锁定: k>0.2 踏步落下后前脚世界坐标钉住, 收招段释放跟随刹步
				if e.has("plant") and not is_spin:
					var pl: Dictionary = e["plant"]
					var fk: String = pl["foot"]
					var kk2 := "knee_r" if fk == "ank_r" else "knee_l"
					var local_plant: Vector3 = Basis(Vector3.UP, -rig.rotation.y) * ((pl["world"] as Vector3) - rig.position)
					local_plant.y = 0.09
					local_plant.x = clampf(local_plant.x, -0.48, 0.48)
					local_plant.z = clampf(local_plant.z, -0.80, 0.95)
					var plant_w := smoother(clampf((k - 0.18) / 0.22, 0.0, 1.0))
					if k > hit_k + 0.18:
						plant_w *= 1.0 - smoother(clampf((k - hit_k - 0.18) / 0.25, 0.0, 1.0))
					pose[fk] = (pose[fk] as Vector3).lerp(local_plant, plant_w)
					pose[kk2] = (pose[kk2] as Vector3).lerp(
						Vector3(local_plant.x * 0.8, 0.46, local_plant.z * 0.62 + 0.06), plant_w * 0.8)
				apply_pose(e, pose)
			"parry":
				# 格挡姿态快速到位+保持+收回(旧 sin 峰值一瞬, 模型像没动)
				var pk := clampf(t / dur, 0.0, 1.0)
				var pw := smoother(pk / 0.28) if pk < 0.28 else (1.0 if pk < 0.72 else 1.0 - smoother((pk - 0.72) / 0.28))
				apply_pose(e, blend_pose(pose_guard(e["kind"]), pose_parry(e["kind"]), pw))
			"dodge":
				var spd := float(act.get("dist", 1.05)) / dur * (1.45 - 0.9 * clampf(t / dur, 0, 1))
				rig.position = collide(rig.position + (act["dir"] as Vector3) * delta * spd)
				var dp := pose_guard(e["kind"])
				dp["hips"] = Vector3(0, 0.72, 0)
				dp["torso_rot"] = Vector3(0.30, 0.4, 0.25)
				apply_pose(e, dp)
			"hit":
				apply_pose(e, blend_pose(pose_guard(e["kind"]), pose_hit(e["kind"]), sin(clampf(t / dur, 0, 1) * PI)))
			"bandage":
				var bp := pose_bandage_at(t)
				apply_pose(e, blend_pose(e["pose"], bp, clampf(delta * 7.0, 0, 1)))
				update_bandage_ring(e, t / dur)
				act["sfx_t"] = float(act.get("sfx_t", 0.0)) - delta
				if float(act["sfx_t"]) <= 0.0:
					act["sfx_t"] = 0.85
					play_sfx("gear_leather", -17.0, 0.92, rig.position + Vector3(0, 0.5, 0)) # 布料缠绕近似
				if t >= dur:
					bandages -= 1
					e["bleed"] = false
					e["hp"] = minf(float(e["maxhp"]), float(e["hp"]) + 55.0)
					e["state"] = "idle"
					set_hero_weapon_visible(true)
					spawn_float(e, "止血", Color(0.75, 1.0, 0.88))
					play_sfx("sheathe", -12.0, 0.95, rig.position + Vector3(0, 0.8, 0))
					log_msg("包扎完成，止血了（消耗绷带1）")
					refresh_hud()
		if t >= dur and not e["act"].is_empty():
			var was_attack: bool = str(act.get("type", "")) == "attack"
			if was_attack:
				# v0.7 前冲后多走一步刹住: 沿面朝方向余势滑行+刹步姿态
				var mv2: Dictionary = act.get("move", {})
				var fwd := Vector3(sin(rig.rotation.y), 0, cos(rig.rotation.y))
				var push := 1.5 if bool(mv2.get("heavy", false)) else 1.05
				if bool(mv2.get("spin", false)):
					push = 0.8 # 回旋余势主要在转体, 前冲小
				e["inertia_vel"] = fwd * push
				e["recover_t"] = 0.45
			e["act"] = {}
			if was_attack:
				# 收招后撤拉距 (旷野): 长矛0.72/双匕0.22/其余0.45, 太刀不退
				var is_spear: bool = e["kind"] == "spear" or (e["kind"] == "hero" and hero_weapon == "spear")
				var is_dagger: bool = e["kind"] == "claw" or (e["kind"] == "hero" and hero_weapon == "daggers")
				var retreat_p := 0.72 if is_spear else (0.22 if is_dagger else (0.55 if (e["kind"] == "hero" and hero_weapon == "single") else (0.15 if (e["kind"] == "hero" and hero_weapon == "great") else 0.0)))
				if rng.randf() < retreat_p:
					e["retreat_t"] = rng.randf_range(0.45, 0.85) if is_spear else rng.randf_range(0.35, 0.65)
					e["strafe"] = -float(e["strafe"])
		return
	var moving := false
	var run := false
	if e["kind"] == "hero":
		match str(e["state"]):
			"move":
				# 默认步行 2.85 (原4.3跑速口径; 武器轻重微调±4%), 为后续奔跑留差; 步态走姿
				moving = walk_toward(e, e["dest"], delta, 2.85 * (0.5 + 0.5 * float(WEAPON_STATS[hero_weapon]["speed"])))
				run = false
				if not moving:
					e["state"] = "idle"
			"combat":
				var foe2: Dictionary = e.get("target", {})
				if foe2.is_empty() or foe2["dead"]:
					e["state"] = "idle"
				else:
					moving = combat_step(e, foe2, delta)
			"loot":
				var corpse: Dictionary = e.get("loot_target", {})
				if corpse.is_empty() or corpse["looted"] or not corpse["dead"]:
					e["state"] = "idle"
				else:
					var cp: Vector3 = (corpse["rig"] as Rig).position
					if rig.position.distance_to(cp) > 1.05:
						moving = walk_toward(e, cp, delta, 2.85 * (0.5 + 0.5 * float(WEAPON_STATS[hero_weapon]["speed"])))
						run = false
					else:
						corpse["looted"] = true
						var gain_parts := rng.randi_range(1, 3)
						parts += gain_parts
						var gain := rng.randi_range(25, 60)
						money += gain
						play_sfx("gear_leather", -11.0, 1.0, cp + Vector3(0, 0.6, 0))
						spawn_float(e, "+¥%d" % gain, Color(0.98, 0.85, 0.5))
						log_msg("搜刮：零件+%d，金钱+%d" % [gain_parts, gain])
						e["state"] = "idle"
	else:
		# v0.10 队伍AI: 选最近敌对目标; 队友跟随主角/集火主角目标, 敌人仇恨追击
		var hero_pos: Vector3 = (hero_e["rig"] as Rig).position
		var my_team := int(e.get("team", 1))
		if my_team == 1 and hero_pos.x > 6.5 and hero_pos.x < 10.5 and hero_pos.z > -3.0 and hero_pos.z < 3.0:
			e["aggro"] = false # 诊所门口安全区
		var foe: Dictionary = e.get("target", {}) if e.get("target", null) != null else {}
		if foe.is_empty() or foe["dead"] or foe.get("parked", false) or int(foe.get("team", 1)) == my_team:
			foe = {}
			var best_d := 1e9
			for e2 in entities:
				if e2 == e or e2["dead"] or e2.get("parked", false) or int(e2.get("team", 1)) == my_team:
					continue
				var dd := rig.position.distance_to((e2["rig"] as Rig).position)
				if dd < best_d:
					best_d = dd
					foe = e2
			if not foe.is_empty():
				e["target"] = foe
		var foe_dist := rig.position.distance_to((foe["rig"] as Rig).position) if not foe.is_empty() else 999.0
		var hero_retreating: bool = my_team == 0 and hero_e["state"] in ["move", "loot"]
		if str(e["state"]) == "enter" and not e["aggro"]:
			moving = walk_toward(e, e["home"], delta, 3.1)
			run = true
			if not moving:
				e["state"] = "idle"
			if foe_dist < 3.2 and not foe.is_empty():
				e["aggro"] = true
				e["state"] = "combat"
		elif not foe.is_empty() and not foe["dead"] and (e["aggro"] or foe_dist < 4.4) and not hero_retreating:
			e["aggro"] = true
			e["state"] = "combat"
			moving = combat_step(e, foe, delta)
		elif my_team == 0:
			# 队友跟随: 主角侧后方站位, 撤退点击时全队跟随脱战
			e["aggro"] = false
			var slot_off := Vector3(-1.6, 0, -1.8) if e["kind"] == "claw" else Vector3(-1.6, 0, 1.8)
			var follow_pos: Vector3 = hero_pos + slot_off
			if rig.position.distance_to(follow_pos) > 1.1:
				moving = walk_toward(e, follow_pos, delta, 3.6 if hero_retreating else 3.0)
				run = hero_retreating
				e["state"] = "follow"
			else:
				e["state"] = "idle"
				face_toward(e, hero_pos + Vector3(-4, 0, 0), delta, 5.0)
				apply_pose(e, blend_pose(e["pose"], pose_guard(e["kind"]), clampf(delta * 4.0, 0, 1)))
		elif rig.position.distance_to(e["home"]) > 0.8:
			moving = walk_toward(e, e["home"], delta, 2.6)
		else:
			apply_pose(e, blend_pose(e["pose"], pose_guard(e["kind"]), clampf(delta * 4.0, 0, 1)))
	if moving:
		var vel_now: Vector3 = e.get("vel", Vector3.ZERO)
		var spd_now := vel_now.length()
		# 步频x步幅=移速: 走2.85->步频3.0/步幅0.95; 战斗碎步短步幅高步频;
		# 跑步长步幅。转身角速度也计入步频(小步调整, 不原地旋转滑脚)。
		var turn_spd := absf(float(e.get("ang_vel", 0.0))) * 0.30
		var gait_spd := maxf(spd_now, turn_spd if e["state"] == "combat" else 0.0)
		var step_freq: float
		var stance_frac: float
		if run:
			step_freq = clampf(gait_spd / 1.35, 2.4, 3.6)
			stance_frac = 0.38
		elif e["state"] == "combat":
			step_freq = clampf(gait_spd / 0.62, 1.9, 3.3)
			stance_frac = 0.60
		else:
			step_freq = clampf(gait_spd / 0.95, 1.6, 3.2)
			stance_frac = 0.52
		var gait_amp := stance_frac * gait_spd / step_freq if step_freq > 0.01 else 0.3
		e["phase"] = float(e["phase"]) + delta * PI * step_freq
		var fwd_v := Vector3(sin(rig.rotation.y), 0, cos(rig.rotation.y))
		var right_v := Vector3(cos(rig.rotation.y), 0, -sin(rig.rotation.y))
		var step_dir := Vector2(vel_now.dot(right_v), vel_now.dot(fwd_v))
		if step_dir.length() < 0.05:
			step_dir = Vector2(signf(float(e.get("ang_vel", 1.0))), 0.25)
		var wp := pose_walk(e["kind"], float(e["phase"]), run, gait_amp, step_dir, stance_frac)
		# 落脚点锁定(v0.8 禁滑步): 支撑脚世界坐标钉死, 身体在其上移动/转身
		# (转身=绕支撑脚小步调整, 不原地旋转滑脚); 摆动脚才离地前移落新点。
		# 步频x步幅=移速决定落点间距, 锁定保证支撑期漂移为零。
		var rot_basis := Basis(Vector3.UP, rig.rotation.y)
		var narrow := 0.82 if e["kind"] == "hero" else 1.0
		for fi in 2:
			var fk2: String = "ank_r" if fi == 0 else "ank_l"
			var kk2: String = "knee_r" if fi == 0 else "knee_l"
			var pk: String = "foot_plant_r" if fi == 0 else "foot_plant_l"
			var uu := fposmod(float(e["phase"]) / TAU + (0.0 if fi == 0 else 0.5), 1.0)
			if uu < stance_frac:
				var cur: Vector3 = wp[fk2]
				if not e.has(pk) or (e[pk] as Vector3).distance_to(rig.position) > 0.95:
					e[pk] = rig.position + rot_basis * Vector3(cur.x * narrow, cur.y, cur.z)
				var local: Vector3 = rot_basis.inverse() * ((e[pk] as Vector3) - rig.position)
				var hl := Vector2(local.x, local.z)
				if hl.length() > 0.80:
					hl = hl.normalized() * 0.80
					local.x = hl.x
					local.z = hl.y
				var new_ank := Vector3(local.x / narrow, 0.09, local.z)
				wp[fk2] = new_ank
				var knee: Vector3 = wp[kk2]
				wp[kk2] = Vector3(lerpf(knee.x, new_ank.x, 0.45), knee.y, lerpf(knee.z, new_ank.z, 0.45))
			else:
				e.erase(pk)
		# 支撑脚漂移审计(测试采样): 落地脚世界坐标帧间位移/时间
		if v08_test and e["kind"] == "hero" and delta > 0.0:
			for fi2 in 2:
				var fk: String = "ank_r" if fi2 == 0 else "ank_l"
				var uu2 := fposmod(float(e["phase"]) / TAU + (0.0 if fi2 == 0 else 0.5), 1.0)
				var mid_stance: bool = uu2 > 0.04 and uu2 < stance_frac - 0.04 # 只采支撑中期(避落脚/离地过渡帧)
				var ank_raw: Vector3 = wp[fk]
				var ank_p := Vector3(ank_raw.x * 0.82, ank_raw.y, ank_raw.z) # 渲染值(主角收窄后)
				var world_p: Vector3 = rig.position + Basis(Vector3.UP, rig.rotation.y) * ank_p
				var prev_key: String = "audit_" + fk
				if mid_stance and e.has(prev_key):
					var drift: float = world_p.distance_to(e[prev_key]) / delta
					gait_audit["sum"] = float(gait_audit["sum"]) + drift
					gait_audit["n"] = int(gait_audit["n"]) + 1
					gait_audit["max"] = maxf(float(gait_audit["max"]), drift)
				if mid_stance:
					e[prev_key] = world_p
				else:
					e.erase(prev_key)
		# 对峙戒备呼吸+重心左右换 (战斗中持械不僵)
		if e["state"] == "combat":
			var br := sin(game_t * 1.9 + float(e["phase"]) * 2.0)
			wp["hips"] = (wp["hips"] as Vector3) + Vector3(br * 0.035, br * 0.012, 0)
			wp["torso_rot"] = (wp["torso_rot"] as Vector3 if wp.has("torso_rot") else Vector3.ZERO) + Vector3(0, br * 0.07, br * 0.03)
		# 收招刹步姿态叠加
		if float(e.get("recover_t", 0.0)) > 0.0:
			var rk := sin(clampf(1.0 - float(e["recover_t"]) / 0.45, 0.0, 1.0) * PI)
			wp = blend_pose(wp, pose_brake(e["kind"], 1.0), rk * 0.5)
		apply_pose(e, wp)
		# 脚步随落地相位触发: pose_walk 前脚落地约 phase=PI/2 + k*PI,
		# 相位跨过该点才响(与脚落地动作同步, 非位移计时)。
		# 分档: 跑步 step_run / 战斗碎步 step_combat(更轻) / 步行 step_walk,
		# 音量均低于战斗声(命中/格挡 -5dB 档)。
		var step_idx := int(floor((float(e["phase"]) - PI / 2.0) / PI))
		if not e.has("step_idx"):
			e["step_idx"] = step_idx
		elif step_idx != int(e["step_idx"]):
			e["step_idx"] = step_idx
			var step_cat := "step_run" if run else ("step_combat" if e["state"] == "combat" else "step_walk")
			var step_vol := -16.0 if run else (-22.0 if e["state"] == "combat" else -19.0)
			if e["kind"] != "hero":
				step_vol -= 3.0
			play_sfx(step_cat, step_vol, 1.0, rig.position + Vector3(0, 0.1, 0))
	elif e["act"].is_empty() and e["state"] != "bandage":
		e.erase("foot_plant_r")
		e.erase("foot_plant_l")
		# 刹步滑行: 速度指数衰减 (旷野 gait_vel exp(-14dt) 停)
		var vel: Vector3 = e.get("vel", Vector3.ZERO)
		if vel.length() > 0.05:
			rig.position = collide(rig.position + vel * delta)
			e["vel"] = vel * exp(-14.0 * delta)
		var idle := pose_guard(e["kind"])
		var br2 := sin(game_t * 1.8 + float(e["phase"]))
		idle["hips"] = (idle["hips"] as Vector3) + Vector3(br2 * 0.02, br2 * 0.014, 0)
		idle["torso_rot"] = (idle["torso_rot"] as Vector3 if idle.has("torso_rot") else Vector3.ZERO) + Vector3(0, br2 * 0.05, 0)
		apply_pose(e, blend_pose(e["pose"], idle, clampf(delta * 6.0, 0, 1)))

## v0.6 玩家死亡立刻重生: 诊所门口安全区, 满血清出血, 保留武器/熟练度/金钱零件
func respawn_hero() -> void:
	var e := hero_e
	var rig: Rig = e["rig"]
	rig.position = Vector3(8.4, 0, 0.0)
	rig.rotation = Vector3(0, -1.57, 0)
	e["hp"] = e["maxhp"]
	e["dead"] = false
	e["bleed"] = false
	e["state"] = "idle"
	e["act"] = {}
	e["target"] = null
	e["loot_target"] = null
	e["has_dest"] = false
	e["vel"] = Vector3.ZERO
	e["knock_vel"] = Vector3.ZERO
	e["cool"] = 0.0
	e["counter_t"] = 0.0
	hero_respawn_t = -1.0
	auto_suppress_t = 0.0
	stats_hero_respawns += 1
	set_hero_weapon_visible(true)
	apply_pose(e, pose_guard("hero"))
	for foe in entities:
		if int(foe.get("team", 1)) == 1:
			foe["aggro"] = false
			foe["counter_t"] = 0.0
			foe["target"] = null
			if not foe["dead"] and not foe.get("parked", false):
				foe["act"] = {}
				foe["state"] = "idle"
	if respawn_flash:
		respawn_flash.color.a = 0.0
	spawn_float(e, "重生", Color(0.65, 1.0, 0.90))
	play_sfx("draw", -8.0, 0.9, rig.position + Vector3(0, 1.2, 0))
	log_msg("在诊所门口重生（测试阶段不惩罚）")
	refresh_hud()

func respawn_enemy(e: Dictionary, force_pos := Vector3.INF) -> void:
	var rig: Rig = e["rig"]
	var hero_pos: Vector3 = (hero_e["rig"] as Rig).position
	# v0.7 刷新点分布新区: 西街/废墟院落/北街西/北街东/东街/南街, 取离主角最远
	var points := [Vector3(-31.5, 0, -19.0), Vector3(31.5, 0, -19.0), Vector3(-31.5, 0, 19.0),
		Vector3(31.5, 0, 19.0), Vector3(-22.5, 0, -19.0), Vector3(22.5, 0, 19.0), Vector3(0.0, 0, -19.0)]
	var spawn: Vector3 = points[0]
	var best := -1.0
	for pt in points:
		var d := hero_pos.distance_to(pt)
		if d > best:
			best = d
			spawn = pt
	if force_pos != Vector3.INF:
		spawn = force_pos
	if int(e.get("team", 1)) == 0:
		spawn = Vector3(7.2, 0, -1.8 if e["kind"] == "claw" else 1.8) # 队友诊所门口重生
	rig.position = spawn
	e["home"] = spawn
	rig.rotation = Vector3(0, PI / 2.0, 0)
	e["hp"] = e["maxhp"]
	e["dead"] = false
	e["bleed"] = false
	e["looted"] = false
	e["aggro"] = false
	e["state"] = "idle" if int(e.get("team", 1)) == 0 else "enter"
	e["target"] = null
	e["act"] = {}
	e["vel"] = Vector3.ZERO
	e["knock_vel"] = Vector3.ZERO
	e["cool"] = rng.randf_range(0.4, 1.0)
	e["counter_t"] = 0.0
	if hero_e.get("loot_target", {}) == e:
		hero_e["loot_target"] = null
		if hero_e["state"] == "loot":
			hero_e["state"] = "idle"
	stats["respawns"] = int(stats["respawns"]) + 1
	apply_pose(e, pose_guard(e["kind"]))
	log_msg("街口又有动静：「%s」回来了" % e["name"])

## 人物间碰撞分离: 身体半径推挤 + 速度分量消除, 尸体小半径不挡路
func separate_bodies() -> void:
	for _pass in range(3):
		_separate_pass()
	# 分离后采样最小中心距 (断言口径)
	for i in range(entities.size()):
		for j in range(i + 1, entities.size()):
			var a2: Dictionary = entities[i]
			var b2: Dictionary = entities[j]
			if a2["dead"] or b2["dead"] or a2.get("parked", false) or b2.get("parked", false):
				continue
			var dd := (a2["rig"] as Rig).position.distance_to((b2["rig"] as Rig).position)
			pair_samples += 1
			if dd < min_pair_dist:
				min_pair_dist = dd
				min_pair_sum = float(a2["radius"]) + float(b2["radius"])
func _separate_pass() -> void:
	for i in range(entities.size()):
		for j in range(i + 1, entities.size()):
			var a: Dictionary = entities[i]
			var b: Dictionary = entities[j]
			if a.get("parked", false) or b.get("parked", false):
				continue
			var arig: Rig = a["rig"]
			var brig: Rig = b["rig"]
			var ra := 0.16 if a["dead"] else float(a["radius"])
			var rb := 0.16 if b["dead"] else float(b["radius"])
			var d := brig.position - arig.position
			d.y = 0
			var dist := d.length()
			var min_d := ra + rb
			if dist >= min_d:
				continue
			var n := d.normalized() if dist > 0.001 else Vector3(1, 0, 0)
			var push := (min_d - dist) * 0.5
			if not a["dead"]:
				arig.position = collide(arig.position - n * (push if not b["dead"] else min_d - dist))
			if not b["dead"]:
				brig.position = collide(brig.position + n * (push if not a["dead"] else min_d - dist))
			# 消除相向速度分量, 防持续挤压穿身
			for e2 in [a, b]:
				if e2["dead"]:
					continue
				var vel: Vector3 = e2.get("vel", Vector3.ZERO)
				var dir_sign := 1.0 if e2 == a else -1.0
				var comp := vel.dot(n * dir_sign)
				if comp > 0.0:
					e2["vel"] = vel - n * dir_sign * comp
	# NPC 静态身体: 只推实体
	for e in entities:
		if e["dead"]:
			continue
		var rig: Rig = e["rig"]
		for n2 in npcs:
			var nr: Rig = n2["rig"]
			var d2 := rig.position - nr.position
			d2.y = 0
			var min_d2 := float(e["radius"]) + float(n2.get("radius", 0.34))
			if d2.length() < min_d2 and d2.length() > 0.001:
				rig.position = collide(nr.position + d2.normalized() * min_d2 + Vector3(0, rig.position.y, 0))


func walk_toward(e: Dictionary, dest: Vector3, delta: float, speed: float) -> bool:
	# v0.9 路径跟随: 沿 A* 平滑路径走, 自动绕楼/绕摊/过窄巷/进废楼门洞
	var rig: Rig = e["rig"]
	var final_d := dest - rig.position
	final_d.y = 0
	if final_d.length() < 0.18:
		e["path"] = []
		return false
	ensure_path(e, dest)
	var path: Array = e["path"]
	var i: int = int(e.get("path_i", 0))
	# 跳过已到达的中间点 (末点收紧)
	while i < path.size():
		var wp: Vector3 = path[i]
		var wd := wp - rig.position
		wd.y = 0
		var reach := 0.20 if i == path.size() - 1 else 0.42
		if wd.length() < reach:
			i += 1
		else:
			break
	e["path_i"] = i
	if i >= path.size():
		return false # 路径走完即到达(终点在障碍内时停在最近可达点, 不原地卡状态)
	var target: Vector3 = path[i]
	# 卡住检测: 1.2 秒位移<0.12 则重算路径 (被推挤/分离顶住时自愈)
	e["path_stuck_t"] = float(e.get("path_stuck_t", 0.0)) + delta
	if float(e["path_stuck_t"]) > 1.2:
		var last_pos: Vector3 = e.get("path_last_pos", rig.position)
		if rig.position.distance_to(last_pos) < 0.12:
			ensure_path(e, dest, true)
			path = e["path"]
			i = 0
			e["path_i"] = 0
			if not path.is_empty():
				target = path[0]
		e["path_stuck_t"] = 0.0
		e["path_last_pos"] = rig.position
	var d := target - rig.position
	d.y = 0
	if d.length() < 0.05:
		return true
	face_toward(e, target, delta, 9.0) # 旷野移动转向 rate 9
	var slow := clampf(final_d.length() / 0.6, 0.35, 1.0) if i == path.size() - 1 else 1.0
	var want_vel := d.normalized() * speed * slow
	var vel: Vector3 = e.get("vel", Vector3.ZERO)
	vel = vel.lerp(want_vel, 1.0 - exp(-11.0 * delta)) # 旷野 gait 加速平滑
	e["vel"] = vel
	var step := vel * delta
	if step.length() > d.length() and i == path.size() - 1:
		step = step.normalized() * d.length()
	rig.position = collide(rig.position + step)
	return true


func combat_step(e: Dictionary, foe: Dictionary, delta: float) -> bool:
	var rig: Rig = e["rig"]
	var frig: Rig = foe["rig"]
	face_toward(e, frig.position, delta, float(e["turn"]))
	var to_foe := frig.position - rig.position
	to_foe.y = 0
	var dist := to_foe.length()
	var prof := prof_of(e)
	# 间合 maai + 打法/熟练度修正 (旷野 L14636-14661)
	var maai := float(e["maai"])
	var is_spear: bool = e["kind"] == "spear" or (e["kind"] == "hero" and hero_weapon == "spear")
	var is_dagger: bool = e["kind"] == "claw" or (e["kind"] == "hero" and hero_weapon == "daggers")
	if e["kind"] == "hero":
		if is_dagger:
			maai += -0.12 if stance == "进攻" else (0.22 if stance == "防反" else 0.38)
		elif is_spear:
			maai += -0.18 if stance == "进攻" else (0.22 if stance == "防反" else 0.34)
		else:
			maai += -0.30 if stance == "进攻" else (0.34 if stance == "防反" else 0.48)
		var foe_spear: bool = foe["kind"] == "spear"
		if foe_spear and not is_spear:
			maai = minf(maai, 1.48) # 对长矛压内圈 (旷野 vs_spear)
			if stance == "死守":
				maai += 0.22
	maai += ([-0.22, 0.0, 0.08] if is_spear else ([0.10, 0.0, -0.05] if is_dagger else [-0.40, 0.0, 0.10]))[prof]
	# 绕圈计时: 高手/熟练 1.8-3.4s 35%换向, 新手 0.45-1.0s 乱换 (旷野)
	e["strafe_t"] = float(e["strafe_t"]) - delta
	if float(e["strafe_t"]) <= 0.0:
		if prof == 0:
			e["strafe_t"] = rng.randf_range(0.45, 1.0)
			e["strafe"] = 1.0 if rng.randf() < 0.5 else -1.0
		else:
			e["strafe_t"] = rng.randf_range(1.8, 3.4) if prof == 1 else rng.randf_range(1.4, 2.6)
			if rng.randf() < 0.35:
				e["strafe"] = -float(e["strafe"])
	var want_vel := Vector3.ZERO
	if dist > maai + 1.1 and float(e["retreat_t"]) <= 0.0:
		# 间合外逼近用跑速 (旷野 move speed 4.3/敌人3.9); 隔墙/隔摊时走寻路绕行
		var approach_dir := to_foe.normalized()
		if not _segment_clear(rig.position, frig.position):
			e["path_repath_t"] = float(e.get("path_repath_t", 0.0)) - delta
			ensure_path(e, frig.position, float(e["path_repath_t"]) <= 0.0)
			if float(e["path_repath_t"]) <= 0.0:
				e["path_repath_t"] = 0.7
			var cpath: Array = e.get("path", [])
			var ci: int = int(e.get("path_i", 0))
			while ci < cpath.size() and rig.position.distance_to(cpath[ci]) < 0.42:
				ci += 1
			e["path_i"] = ci
			if ci < cpath.size():
				var cd: Vector3 = cpath[ci] - rig.position
				cd.y = 0
				if cd.length() > 0.05:
					approach_dir = cd.normalized()
		want_vel = approach_dir * float(e["run_speed"]) * (float(WEAPON_STATS[hero_weapon]["speed"]) if e["kind"] == "hero" else 1.0)
	else:
		# 间合管理: radial slide + 环绕 circle (旷野 L14662-14680)
		var slide := 1.55
		var circle := 0.52
		if prof == 0:
			slide = 2.15
			circle = 1.05
		if is_dagger:
			slide *= 1.48
			circle *= 1.45
		elif is_spear:
			slide *= 1.05
			circle *= 0.42
		if e["kind"] == "hero":
			if stance == "进攻":
				slide *= 1.45; circle *= 0.75
			elif stance == "防反":
				slide *= 0.85; circle *= 1.25
			else:
				slide *= 0.70; circle *= 0.85
		elif prof == 2:
			slide *= 1.15; circle *= 1.25 # 高手敌人压迫绕圈
		var side := to_foe.normalized().cross(Vector3.UP) * float(e["strafe"])
		var radial := clampf(dist - maai, -1.0, 1.0)
		# v0.7 立回试探 (旷野对峙步伐): 周期性进退虚晃+左右换重心, 永不站桩等冷却
		e["feint_t"] = float(e.get("feint_t", 1.0)) - delta
		if float(e["feint_t"]) <= 0.0:
			e["feint_t"] = rng.randf_range(0.9, 1.9) / (1.25 if prof == 2 else 1.0)
			e["feint_dir"] = -float(e.get("feint_dir", 1.0)) if rng.randf() < 0.72 else float(e.get("feint_dir", 1.0))
		var feint := sin(game_t * 2.1 + float(e["phase"]) * 3.0) * 0.38 * float(e.get("feint_dir", 1.0))
		var sway := sin(game_t * 3.4 + float(e["phase"]) * 5.0) * 0.30
		want_vel = to_foe.normalized() * (radial * slide + feint) + side * (circle + sway * 0.35)
		if want_vel.length() < 0.42:
			want_vel += side * 0.42 # 保底小步绕圈, 对峙不断走位
		if float(e["retreat_t"]) > 0.0:
			var back_spd := 2.45 if is_spear else (2.20 if is_dagger else 2.1)
			want_vel = -to_foe.normalized() * back_spd + side * circle * 1.4
		# 围攻角度槽位: 同队多人打同一目标时各占两侧方位角绕侧
		if e["kind"] != "hero":
			var alive_enemies := 0
			var centroid := Vector3.ZERO
			for e2 in entities:
				if int(e2.get("team", 1)) == int(e.get("team", 1)) and not e2["dead"] and not e2.get("parked", false):
					alive_enemies += 1
					centroid += (e2["rig"] as Rig).position
			if alive_enemies >= 2:
				centroid /= alive_enemies
				var base_dir := centroid - frig.position
				base_dir.y = 0
				if base_dir.length() > 0.1:
					var slot_dir := base_dir.normalized().rotated(Vector3.UP, float(e["slot"]))
					var slot_pos := frig.position + slot_dir * maai
					var to_slot := slot_pos - rig.position
					to_slot.y = 0
					want_vel += to_slot * 0.9
		var vel_cap := 2.50 if is_dagger else (1.95 if is_spear else 3.2)
		if want_vel.length() > vel_cap:
			want_vel = want_vel.normalized() * vel_cap
	# 卡死解卡: 战斗中2秒位移<0.15且未进间合 -> 侧步绕开+换绕圈向
	e["stuck_t"] = float(e.get("stuck_t", 0.0)) + delta
	if float(e["stuck_t"]) > 2.0:
		var last_p: Vector3 = e.get("stuck_pos", rig.position)
		if rig.position.distance_to(last_p) < 0.15 and dist > maai + 0.3:
			var side2 := to_foe.normalized().cross(Vector3.UP) * float(e["strafe"])
			e["inertia_vel"] = side2 * 2.6
			e["strafe"] = -float(e["strafe"])
			e["path"] = []
			print("[unstuck] ", e["name"], " side-step")
		e["stuck_t"] = 0.0
		e["stuck_pos"] = rig.position
	var vel: Vector3 = e.get("vel", Vector3.ZERO)
	vel = vel.lerp(want_vel, 1.0 - exp(-11.0 * delta))
	e["vel"] = vel
	rig.position = collide(rig.position + vel * delta)
	# 出招: 反击窗内立刻还手; 否则冷却好且在出手距离内
	var atk_range := float(e["atk_range"])
	if e["act"].is_empty() and float(e["retreat_t"]) <= 0.0 and dist < atk_range:
		if float(e.get("counter_t", 0.0)) > 0.0:
			start_attack(e, foe)
		elif float(e["cool"]) <= 0.0:
			if e["kind"] == "hero" and stance == "死守" and rng.randf() < 0.55:
				e["cool"] = 0.5 # 死守多半抱架等反击, 偶尔出招防卡死
			else:
				start_attack(e, foe)
	return vel.length() > 0.14

func update_bandage_ring(e: Dictionary, frac: float) -> void:
	if bandage_ring == null:
		bandage_ring = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.20
		tm.outer_radius = 0.26
		tm.rings = 32
		tm.material = M(Color("#0d2a24"), 0.4, 0.0, Color(0.35, 0.95, 0.72), 2.4)
		bandage_ring.mesh = tm
		bandage_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bandage_ring)
		bandage_lab = Label3D.new()
		bandage_lab.font = font
		bandage_lab.font_size = 56
		bandage_lab.pixel_size = 0.0036
		bandage_lab.modulate = Color(0.75, 1.0, 0.88)
		bandage_lab.outline_size = 10
		bandage_lab.outline_modulate = Color(0, 0, 0, 0.85)
		bandage_lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		bandage_lab.no_depth_test = true
		add_child(bandage_lab)
	var rig: Rig = e["rig"]
	bandage_ring.visible = true
	bandage_lab.visible = true
	bandage_ring.position = rig.position + Vector3(0, 1.72, 0)
	bandage_ring.rotation.x = PI / 2.0
	var s := 0.4 + frac * 0.9
	bandage_ring.scale = Vector3(s, s, s)
	bandage_lab.position = rig.position + Vector3(0, 1.72, 0)
	bandage_lab.text = "%d%%" % int(frac * 100.0)

func _input(event: InputEvent) -> void:
	# v0.7: _input 先于 GUI, 点按钮/地面/任意处都算手势解锁 (iOS Safari)
	if (event is InputEventKey and event.pressed) or (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		unlock_audio()

func _unhandled_input(event: InputEvent) -> void:
	if demo:
		return
	# 捏合 (Mac 触控板/iPad 双指) 与触控板滚动缩放
	if event is InputEventMagnifyGesture:
		zoom_at(event.position, cam_zoom * event.factor)
		return
	if event is InputEventPanGesture:
		zoom_at(event.position, cam_zoom * exp(-event.delta.y * 0.012))
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: switch_weapon("katana")
			KEY_2: switch_weapon("spear")
			KEY_3: switch_weapon("daggers")
			KEY_4: switch_weapon("great")
			KEY_5: switch_weapon("single")
			KEY_6: switch_weapon("shield")
			KEY_EQUAL, KEY_KP_ADD: set_zoom(cam_zoom * 1.15)
			KEY_MINUS, KEY_KP_SUBTRACT: set_zoom(cam_zoom / 1.15)
			KEY_0: reset_camera()
			KEY_SPACE: set_game_speed(1.0 if game_speed == 0.0 else 0.0)
		return
	# 滚轮缩放
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var f := 1.1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.1
		zoom_at(event.position, cam_zoom * pow(f, maxf(event.factor, 1.0)))
		return
	# 触摸状态机 v0.10: 短点=指令 / 单指拖动=平移跟手 / 双指捏合=中心锚缩放
	# 捏合松开一指进入 wait_release, 剩余手指拖动/抬起一律忽略防跳变误触。
	if event is InputEventScreenTouch:
		if event.pressed:
			touch_points[event.index] = event.position
			if touch_points.size() == 1 and touch_mode == "none":
				touch_mode = "maybe_tap"
				press_pos = event.position
				last_drag_pos = event.position
				press_time = Time.get_ticks_msec() / 1000.0
				dragging = false
			elif touch_points.size() == 2:
				touch_mode = "pinch"
				dragging = true
				var pts: Array = touch_points.values()
				pinch_start_dist = maxf(pts[0].distance_to(pts[1]), 1.0)
				pinch_dist = pinch_start_dist
				pinch_center = (pts[0] + pts[1]) * 0.5
				pinch_start_zoom = cam_zoom
		else:
			var was_mode := touch_mode
			touch_points.erase(event.index)
			if was_mode == "maybe_tap" and touch_points.is_empty() \
					and Time.get_ticks_msec() / 1000.0 - press_time < 0.45:
				handle_click(event.position)
			elif was_mode == "pinch":
				touch_mode = "wait_release" if not touch_points.is_empty() else "none"
			if touch_points.is_empty():
				touch_mode = "none"
				dragging = false
		return
	if event is InputEventScreenDrag:
		if touch_points.has(event.index):
			touch_points[event.index] = event.position
		if touch_mode == "pinch" and touch_points.size() == 2:
			var pts2: Array = touch_points.values()
			var d: float = maxf(pts2[0].distance_to(pts2[1]), 1.0)
			var center: Vector2 = (pts2[0] + pts2[1]) * 0.5
			# 以双指中心为锚: 中心移动=平移, 间距变化=缩放, 一次zoom_at同时完成
			set_camera(cam_target, cam_ortho)
			var anchor_world := ground_at_screen(pinch_center)
			set_zoom(pinch_start_zoom * d / pinch_start_dist)
			set_camera(cam_target, cam_ortho)
			var now_world := ground_at_screen(center)
			var delta := anchor_world - now_world
			delta.y = 0.0
			cam_pan += delta
			cam_target += delta
			_clamp_pan()
			pinch_center = center
			pinch_dist = d
		elif touch_mode == "maybe_tap" or touch_mode == "pan":
			if touch_mode == "maybe_tap" and event.position.distance_to(press_pos) > 10.0:
				touch_mode = "pan"
				dragging = true
				last_drag_pos = press_pos # 阈值段一并补上, 不丢跟手量
			if touch_mode == "pan":
				pan_by_screen(event.position - last_drag_pos)
				last_drag_pos = event.position
		return
	# 鼠标: 短点=点击, 按住拖动=平移
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			press_pos = event.position
			press_time = Time.get_ticks_msec() / 1000.0
			dragging = false
		else:
			if not dragging and Time.get_ticks_msec() / 1000.0 - press_time < 0.45:
				handle_click(event.position)
			dragging = false
		return
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		if not dragging and event.position.distance_to(press_pos) > 10.0:
			dragging = true
			last_drag_pos = press_pos
		if dragging:
			pan_by_screen(event.position - last_drag_pos)
			last_drag_pos = event.position

func handle_click(at: Vector2) -> void:
	if shop_open_id != "":
		return
	if try_interact_at(at):
		return
	# 先点敌人/尸体 (屏幕距离)
	for e in entities:
		if e["kind"] == "hero" or int(e.get("team", 1)) == 0 or e.get("parked", false):
			continue
		var sp := cam.unproject_position((e["rig"] as Rig).position + Vector3(0, 1.0, 0))
		if sp.distance_to(at) < 85.0:
			if e["dead"] and not e["looted"]:
				cmd_loot(e)
			elif not e["dead"]:
				cmd_attack(e)
			return
	# 点地面
	var from := cam.project_ray_origin(at)
	var dir := cam.project_ray_normal(at)
	if absf(dir.y) > 0.001:
		var t := -from.y / dir.y
		if t > 0.0:
			cmd_move(from + dir * t)

## v0.10 3对3测试: 主角+2队友 vs 3敌人, 中央广场列阵开打; 点地面全队撤退
func start_3v3() -> void:
	team3_active = true
	var allies: Array = []
	var foes: Array = []
	for e in entities:
		if e["kind"] == "hero":
			continue
		if int(e.get("team", 1)) == 0:
			allies.append(e)
		else:
			foes.append(e)
	var hero_spots := [Vector3(-5.0, 0, 0.0), Vector3(-6.2, 0, -3.0), Vector3(-6.2, 0, 3.0)]
	var foe_spots := [Vector3(5.0, 0, 0.0), Vector3(6.2, 0, -3.0), Vector3(6.2, 0, 3.0)]
	var mine: Array = [hero_e] + allies
	for i in range(mini(mine.size(), 3)):
		var e: Dictionary = mine[i]
		e["parked"] = false
		(e["rig"] as Rig).visible = true
		(e["rig"] as Rig).position = hero_spots[i]
		(e["rig"] as Rig).rotation = Vector3(0, PI / 2.0, 0)
		e["hp"] = e["maxhp"]; e["dead"] = false; e["bleed"] = false
		e["act"] = {}; e["aggro"] = true; e["state"] = "combat"
		e["target"] = foes[i % foes.size()]
	for i in range(mini(foes.size(), 3)):
		var e2: Dictionary = foes[i]
		e2["parked"] = false
		(e2["rig"] as Rig).visible = true
		(e2["rig"] as Rig).position = foe_spots[i]
		(e2["rig"] as Rig).rotation = Vector3(0, -PI / 2.0, 0)
		e2["hp"] = e2["maxhp"]; e2["dead"] = false; e2["bleed"] = false
		e2["act"] = {}; e2["aggro"] = true; e2["state"] = "combat"
		e2["target"] = mine[i % mine.size()]
		(e2["label"] as Label3D).visible = true
	for e3 in allies:
		(e3["label"] as Label3D).visible = true
	cam_pan = Vector3.ZERO
	log_msg("3对3开始：点地面全队撤退，点敌人集火")
	print("[3v3] started mine=", mine.size(), " foes=", foes.size())

func build_game_hud() -> void:
	var layer := CanvasLayer.new()
	hud_layer = layer
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	var cyan := Color(0.45, 0.95, 0.90)
	var warm := Color(0.98, 0.82, 0.55)
	var muted := Color(0.72, 0.78, 0.84)
	_panel(root, Rect2(24, 22, 330, 96))
	_hud_label(root, "下城区 · 夜市街", Vector2(44, 30), 29, Color(0.94, 0.97, 0.98))
	hud_status = _hud_label(root, "太刀 · 防反", Vector2(44, 66), 20, cyan)
	# 生命条
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.05, 0.06, 0.85)
	bg.position = Vector2(44, 94)
	bg.size = Vector2(286, 12)
	root.add_child(bg)
	hud_hp = ColorRect.new()
	hud_hp.color = Color(0.35, 0.92, 0.72)
	hud_hp.position = Vector2(44, 94)
	hud_hp.size = Vector2(286, 12)
	root.add_child(hud_hp)
	_panel(root, Rect2(-300, 22, 276, 70), Vector2(1, 0))
	hud_money = _hud_label(root, "", Vector2(-280, 32), 24, warm, Vector2(1, 0))
	_hud_label(root, "夜市断刃 v0.10-3d 灰盒 · 六武器", Vector2(-280, 62), 17, muted, Vector2(1, 0))
	hud_log = _hud_label(root, "", Vector2(28, -216), 20, Color(0.88, 0.92, 0.94), Vector2(0, 1))
	hud_log.size = Vector2(440, 90)
	respawn_flash = ColorRect.new()
	respawn_flash.color = Color(0, 0, 0, 0)
	respawn_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	respawn_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(respawn_flash)
	# 倍速/暂停 + 视角回正 (右上扁平小按钮)
	var speeds := [[0.0, "暂停"], [0.5, "0.5x"], [1.0, "1x"], [2.0, "2x"]]
	for i in range(speeds.size()):
		var sb3 := Button.new()
		sb3.text = speeds[i][1]
		sb3.add_theme_font_override("font", font)
		sb3.add_theme_font_size_override("font_size", 17)
		sb3.anchor_left = 1.0; sb3.anchor_right = 1.0
		sb3.position = Vector2(-300 + i * 70, 100)
		sb3.size = Vector2(64, 40)
		var st3 := StyleBoxFlat.new()
		st3.bg_color = Color(0.06, 0.09, 0.12, 0.82)
		st3.border_color = Color(0.45, 0.85, 0.90, 0.45)
		st3.set_border_width_all(1)
		st3.set_corner_radius_all(6)
		sb3.add_theme_stylebox_override("normal", st3)
		sb3.add_theme_stylebox_override("hover", st3)
		sb3.add_theme_stylebox_override("pressed", st3)
		sb3.add_theme_color_override("font_color", Color(0.92, 0.97, 0.97))
		root.add_child(sb3)
		speed_btns[speeds[i][0]] = sb3
		var spv: float = speeds[i][0]
		sb3.pressed.connect(func() -> void: set_game_speed(spv))
	var rb := Button.new()
	rb.text = "回正"
	rb.add_theme_font_override("font", font)
	rb.add_theme_font_size_override("font_size", 17)
	rb.anchor_left = 1.0; rb.anchor_right = 1.0
	rb.position = Vector2(-92, 148)
	rb.size = Vector2(68, 40)
	var rst := StyleBoxFlat.new()
	rst.bg_color = Color(0.06, 0.09, 0.12, 0.82)
	rst.border_color = Color(0.98, 0.72, 0.40, 0.50)
	rst.set_border_width_all(1)
	rst.set_corner_radius_all(6)
	rb.add_theme_stylebox_override("normal", rst)
	rb.add_theme_stylebox_override("hover", rst)
	rb.add_theme_stylebox_override("pressed", rst)
	rb.add_theme_color_override("font_color", Color(0.98, 0.94, 0.88))
	root.add_child(rb)
	rb.pressed.connect(func() -> void: unlock_audio(); play_sfx("ui", -12.0, 1.0); reset_camera())
	# 画质档手动切换 (右上扁平小按钮, 回正左侧, 不遮画面)
	quality_btn = Button.new()
	quality_btn.text = "画质·" + QUALITY_NAMES[quality]
	quality_btn.add_theme_font_override("font", font)
	quality_btn.add_theme_font_size_override("font_size", 17)
	quality_btn.anchor_left = 1.0; quality_btn.anchor_right = 1.0
	quality_btn.position = Vector2(-196, 148)
	quality_btn.size = Vector2(92, 40)
	var qst := StyleBoxFlat.new()
	qst.bg_color = Color(0.06, 0.09, 0.12, 0.82)
	qst.border_color = Color(0.45, 0.85, 0.90, 0.45)
	qst.set_border_width_all(1)
	qst.set_corner_radius_all(6)
	quality_btn.add_theme_stylebox_override("normal", qst)
	quality_btn.add_theme_stylebox_override("hover", qst)
	quality_btn.add_theme_stylebox_override("pressed", qst)
	quality_btn.add_theme_color_override("font_color", Color(0.92, 0.97, 0.97))
	root.add_child(quality_btn)
	quality_btn.pressed.connect(func() -> void:
		unlock_audio(); play_sfx("ui", -12.0, 1.0)
		apply_quality(1 - quality, true)
		log_msg("画质：" + QUALITY_NAMES[quality] +
			("（关辉光·缩放0.70·手机推荐）" if quality == 0 else "（辉光·缩放0.85）")))
	# 武器切换按钮 (打法行上方, 扁平科技小按钮)
	var wnames := [["katana", "太刀"], ["spear", "长矛"], ["daggers", "双匕"],
		["great", "重刃"], ["single", "直刃"], ["shield", "剑盾"]]
	for i in range(wnames.size()):
		var wb := Button.new()
		wb.text = wnames[i][1]
		wb.add_theme_font_override("font", font)
		wb.add_theme_font_size_override("font_size", 19)
		wb.anchor_left = 0.5; wb.anchor_right = 0.5; wb.anchor_top = 1.0; wb.anchor_bottom = 1.0
		wb.position = Vector2(-267 + i * 90, -138)
		wb.size = Vector2(84, 48)
		var wsb := StyleBoxFlat.new()
		wsb.bg_color = Color(0.06, 0.09, 0.12, 0.82)
		wsb.border_color = Color(0.98, 0.72, 0.40, 0.50)
		wsb.set_border_width_all(1)
		wsb.set_corner_radius_all(6)
		wb.add_theme_stylebox_override("normal", wsb)
		var wsb2 := wsb.duplicate() as StyleBoxFlat
		wsb2.bg_color = Color(0.32, 0.20, 0.08, 0.92)
		wb.add_theme_stylebox_override("hover", wsb2)
		wb.add_theme_stylebox_override("pressed", wsb2)
		wb.add_theme_color_override("font_color", Color(0.98, 0.94, 0.88))
		root.add_child(wb)
		weapon_btns[wnames[i][0]] = wb
		var wk: String = wnames[i][0]
		wb.pressed.connect(func() -> void: switch_weapon(wk))
	# 底部打法按钮
	var names := ["进攻", "防反", "死守", "包扎"]
	for i in range(names.size()):
		var b := Button.new()
		b.text = names[i]
		b.add_theme_font_override("font", font)
		b.add_theme_font_size_override("font_size", 24)
		b.anchor_left = 0.5; b.anchor_right = 0.5; b.anchor_top = 1.0; b.anchor_bottom = 1.0
		b.position = Vector2(-216 + i * 112, -76)
		b.size = Vector2(100, 54)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.08, 0.10, 0.82)
		sb.border_color = Color(0.35, 0.85, 0.85, 0.45)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		b.add_theme_stylebox_override("normal", sb)
		var sb2 := sb.duplicate() as StyleBoxFlat
		sb2.bg_color = Color(0.10, 0.28, 0.28, 0.92)
		b.add_theme_stylebox_override("hover", sb2)
		b.add_theme_stylebox_override("pressed", sb2)
		b.add_theme_color_override("font_color", Color(0.92, 0.97, 0.97))
		root.add_child(b)
		stance_btns[names[i]] = b
		var nm: String = names[i]
		b.pressed.connect(func() -> void:
			unlock_audio()
			play_sfx("ui", -12.0, 1.0)
			if nm == "包扎":
				cmd_bandage()
			else:
				stance = nm
				log_msg("打法：" + nm)
				refresh_hud())
	# 熟练度选择: 我方/敌方各三档 (左上状态栏下, 扁平小按钮不遮画面)
	for row in range(2):
		var is_hero_row := row == 0
		_hud_label(root, "我方" if is_hero_row else "敌方", Vector2(28, 132 + row * 42), 18, cyan)
		for pi in range(3):
			var pb := Button.new()
			pb.text = PROF_NAMES[pi]
			pb.add_theme_font_override("font", font)
			pb.add_theme_font_size_override("font_size", 17)
			pb.position = Vector2(76 + pi * 66, 128 + row * 42)
			pb.size = Vector2(60, 34)
			var psb := StyleBoxFlat.new()
			psb.bg_color = Color(0.05, 0.08, 0.10, 0.78)
			psb.border_color = Color(0.98, 0.72, 0.40, 0.45) if is_hero_row else Color(0.95, 0.45, 0.40, 0.45)
			psb.set_border_width_all(1)
			psb.set_corner_radius_all(5)
			pb.add_theme_stylebox_override("normal", psb)
			var psb2 := psb.duplicate() as StyleBoxFlat
			psb2.bg_color = Color(0.30, 0.20, 0.08, 0.92) if is_hero_row else Color(0.32, 0.10, 0.10, 0.92)
			pb.add_theme_stylebox_override("hover", psb2)
			pb.add_theme_stylebox_override("pressed", psb2)
			pb.add_theme_color_override("font_color", Color(0.94, 0.96, 0.96))
			root.add_child(pb)
			prof_btns[("hero" if is_hero_row else "enemy") + str(pi)] = pb
			var ih := is_hero_row
			var pp := pi
			pb.pressed.connect(func() -> void: set_prof(ih, pp))
	_hud_label(root, "熟练度切换即时生效", Vector2(28, 216), 14, muted)
	var tb := Button.new()
	tb.text = "3对3测试"
	tb.add_theme_font_override("font", font)
	tb.add_theme_font_size_override("font_size", 18)
	tb.position = Vector2(28, 240)
	tb.size = Vector2(112, 42)
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.10, 0.16, 0.14, 0.85)
	tsb.border_color = Color(0.45, 0.95, 0.85, 0.55)
	tsb.set_border_width_all(1)
	tsb.set_corner_radius_all(6)
	tb.add_theme_stylebox_override("normal", tsb)
	tb.add_theme_stylebox_override("hover", tsb)
	tb.add_theme_stylebox_override("pressed", tsb)
	tb.add_theme_color_override("font_color", Color(0.85, 1.0, 0.95))
	root.add_child(tb)
	tb.pressed.connect(func() -> void: unlock_audio(); play_sfx("ui", -12.0, 1.0); start_3v3())
	build_shop_menu(root)
	log_msg("点地面移动 · 点敌人自动交战 · 点店铺光圈进店")
	log_msg("心脏是租来的，今晚先活下去")

func refresh_hud() -> void:
	if hud_hp == null:
		return
	var frac := clampf(float(hero_e["hp"]) / float(hero_e["maxhp"]), 0, 1)
	hud_hp.size.x = 286.0 * frac
	hud_hp.color = Color(0.92, 0.32, 0.26) if hero_e["bleed"] else Color(0.35, 0.92, 0.72)
	hud_status.text = "%s·%s·我%s/敌%s%s" % [WEAPON_STATS[hero_weapon]["name"], stance,
		PROF_NAMES[hero_prof], PROF_NAMES[enemy_prof], " · 出血！" if hero_e["bleed"] else ""]
	hud_money.text = "¥%d · 零件%d · 绷带%d" % [money, parts, bandages]
	for nm in stance_btns.keys():
		var b: Button = stance_btns[nm]
		b.modulate = Color(1.25, 1.25, 1.25) if nm == stance else Color(0.82, 0.82, 0.82)
	# 包扎按钮状态随状态机复位: 包扎中禁用显"包扎中", 打断/完成立刻可再点
	if stance_btns.has("包扎"):
		var bb: Button = stance_btns["包扎"]
		var bandaging: bool = hero_e["state"] == "bandage" and str(hero_e["act"].get("type", "")) == "bandage"
		bb.text = "包扎中" if bandaging else "包扎"
		bb.disabled = bandaging or bandages <= 0
		bb.modulate = Color(0.55, 0.55, 0.55) if bb.disabled else Color(1.15, 1.15, 1.15)
	for wk in weapon_btns.keys():
		var wb2: Button = weapon_btns[wk]
		wb2.modulate = Color(1.3, 1.3, 1.3) if wk == hero_weapon else Color(0.78, 0.78, 0.78)
	for pk in prof_btns.keys():
		var pb2: Button = prof_btns[pk]
		var sel: bool = (pk == "hero" + str(hero_prof)) or (pk == "enemy" + str(enemy_prof))
		pb2.modulate = Color(1.35, 1.35, 1.35) if sel else Color(0.72, 0.72, 0.72)
	for sk in speed_btns.keys():
		var sb4: Button = speed_btns[sk]
		sb4.modulate = Color(1.4, 1.4, 1.4) if float(sk) == game_speed else Color(0.72, 0.72, 0.72)


var demo_attack_mark := 0
func demo_update(delta: float) -> void:
	# 正常玩家指令序列: 移动→太刀→长矛→双匕→搜刮/撤回→包扎 (无传送跳剪)
	demo_t += delta
	if float(hero_e["hp"]) < 80.0 and demo_step < 7:
		demo_step = 7
		demo_t = 0.0
		cmd_move(Vector3(6.4, 0, -3.0))
	match demo_step:
		0:
			if demo_t > 0.6:
				unlock_audio()
				cmd_move(Vector3(0.6, 0, 1.4))
				demo_step = 1
		1:
			if hero_e["state"] == "idle" or demo_t > 5.5:
				stance = "防反"
				demo_attack_mark = int(stats["hero_attacks"])
				cmd_attack(entities[1])
				demo_step = 2
				demo_t = 0.0
		2: # 太刀数招 (含格挡漂浮字)
			if int(stats["hero_attacks"]) - demo_attack_mark >= 1 and stance != "进攻":
				stance = "进攻"
			if (int(stats["hero_attacks"]) - demo_attack_mark >= 3 and demo_t > 3.5) or demo_t > 9.0 or entities[1]["dead"]:
				switch_weapon("spear")
				stance = "死守"
				demo_attack_mark = int(stats["hero_attacks"])
				cmd_attack(entities[2])
				demo_step = 3
				demo_t = 0.0
		3: # 长矛数招
			if int(stats["hero_attacks"]) - demo_attack_mark >= 1 and stance != "进攻":
				stance = "进攻"
			if (int(stats["hero_attacks"]) - demo_attack_mark >= 3 and demo_t > 3.5) or demo_t > 9.0 or entities[2]["dead"]:
				switch_weapon("daggers")
				stance = "进攻"
				demo_attack_mark = int(stats["hero_attacks"])
				cmd_attack(entities[1] if not entities[1]["dead"] else entities[2])
				demo_step = 4
				demo_t = 0.0
		4: # 双匕数招
			if (int(stats["hero_attacks"]) - demo_attack_mark >= 4 and demo_t > 3.0) or demo_t > 8.0:
				demo_step = 5
				demo_t = 0.0
				var corpse: Dictionary = entities[1] if entities[1]["dead"] else entities[2]
				if corpse["dead"] and not corpse["looted"]:
					cmd_loot(corpse)
				else:
					cmd_move(Vector3(6.4, 0, -3.0))
					demo_step = 6
		5:
			if hero_e["state"] == "idle" or demo_t > 4.5:
				cmd_move(Vector3(6.4, 0, -3.0))
				demo_step = 6
				demo_t = 0.0
		6:
			if hero_e["state"] == "idle" or demo_t > 6.0:
				cmd_bandage()
				demo_step = 8
				demo_t = 0.0
		7:
			if hero_e["state"] == "idle" or demo_t > 6.0:
				cmd_bandage()
				demo_step = 8
				demo_t = 0.0
		8:
			if demo_t > 4.2:
				print("DEMO_DONE hp=", hero_e["hp"], " money=", money, " parts=", parts,
					" attacks=", stats["hero_attacks"], " parry=", stats["hero_parry"],
					" block=", stats["hero_block"], " floats=", float_count,
					" sfx=", sfx_played, " respawns=", stats["respawns"],
					" min_pair=", snappedf(min_pair_dist, 0.001), " bleed=", hero_e["bleed"])
				print("SFX_EVENTS ", JSON.stringify(sfx_event_log))
				get_tree().quit()


## v0.6 验证: 六武器逐一切换各打一场(敌血拉高) + 故意战死立刻重生+重生后移动战斗
func v06_test_update(delta: float) -> void:
	v06_t += delta
	match v06_step:
		0:
			if v06_t > 0.5:
				entities[1]["hp"] = 999.0
				entities[2]["hp"] = 999.0
				hero_e["hp"] = 999.0
				stance = "进攻"
				v06_wi = 0
				switch_weapon(v06_weapons[0])
				demo_attack_mark = int(stats["hero_attacks"])
				cmd_attack(entities[1])
				v06_step = 1; v06_t = 0.0
		1:
			var atk := int(stats["hero_attacks"]) - demo_attack_mark
			if (atk >= 3 and v06_t > 3.0) or v06_t > 14.0:
				v06_log.append("%s atk=%d foe_hp=%.0f vis=%s" % [v06_weapons[v06_wi], atk,
					entities[1]["hp"], str((hero_weapon_nodes[v06_weapons[v06_wi]][0] as Node3D).visible)])
				v06_wi += 1
				if v06_wi >= v06_weapons.size():
					# 故意战死: 血量压低后正常受击致死 (hurt 入口)
					hero_e["hp"] = 5.0
					hero_e["bleed"] = true
					v06_log.append("pre_death money=%d parts=%d weapon=%s" % [money, parts, hero_weapon])
					hurt(hero_e, 50.0, (entities[1]["rig"] as Rig).position)
					v06_log.append("died dead=%s respawn_t=%.2f" % [str(hero_e["dead"]), hero_respawn_t])
					v06_step = 2; v06_t = 0.0
				else:
					entities[1]["hp"] = 999.0
					hero_e["hp"] = 999.0
					switch_weapon(v06_weapons[v06_wi])
					demo_attack_mark = int(stats["hero_attacks"])
					cmd_attack(entities[1])
					v06_t = 0.0
		2:
			if not hero_e["dead"]:
				var rp: Vector3 = (hero_e["rig"] as Rig).position
				v06_log.append("respawned t=%.2f hp=%.0f bleed=%s pos=(%.1f,%.1f) money=%d weapon=%s aggro=%s/%s" % [
					v06_t, hero_e["hp"], str(hero_e["bleed"]), rp.x, rp.z, money, hero_weapon,
					str(entities[1]["aggro"]), str(entities[2]["aggro"])])
				cmd_move(Vector3(2.0, 0, -1.0))
				v06_step = 3; v06_t = 0.0
			elif v06_t > 6.0:
				v06_log.append("respawn FAIL still dead")
				v06_step = 4; v06_t = 0.0
		3:
			if hero_e["state"] == "idle" or v06_t > 8.0:
				v06_log.append("post_respawn_move state=%s pos=(%.1f,%.1f)" % [hero_e["state"],
					(hero_e["rig"] as Rig).position.x, (hero_e["rig"] as Rig).position.z])
				demo_attack_mark = int(stats["hero_attacks"])
				cmd_attack(entities[1])
				v06_step = 4; v06_t = 0.0
		4:
			if int(stats["hero_attacks"]) - demo_attack_mark >= 1 or v06_t > 10.0:
				v06_log.append("post_respawn_combat atk=%d" % (int(stats["hero_attacks"]) - demo_attack_mark))
				print("V06_TEST_DONE ", " | ".join(v06_log))
				print("STATS ", stats, " hero_respawns=", stats_hero_respawns, " sfx=", sfx_played)
				get_tree().quit()

func weapon_test_update(delta: float) -> void:
	test_t += delta
	match test_step:
		0:
			if test_t > 0.5:
				stance = "防反"
				demo_attack_mark = int(stats["hero_attacks"])
				cmd_attack(entities[1])
				test_log.append("katana_start claw_hp=%.0f" % entities[1]["hp"])
				test_step = 1; test_t = 0.0
		1:
			if (int(stats["hero_attacks"]) - demo_attack_mark >= 3 and test_t > 4.0) or test_t > 12.0 or entities[1]["dead"]:
				test_log.append("katana_end claw_hp=%.0f hero_hp=%.0f atk=%d" % [entities[1]["hp"], hero_e["hp"], stats["hero_attacks"]])
				switch_weapon("spear")
				stance = "死守"
				demo_attack_mark = int(stats["hero_attacks"])
				cmd_attack(entities[2])
				test_log.append("spear_start guard_hp=%.0f vis=%s" % [entities[2]["hp"], str((hero_weapon_nodes["spear"][0] as Node3D).visible)])
				test_step = 2; test_t = 0.0
		2:
			if (int(stats["hero_attacks"]) - demo_attack_mark >= 3 and test_t > 4.0) or test_t > 14.0 or entities[2]["dead"]:
				test_log.append("spear_end guard_hp=%.0f hero_hp=%.0f atk=%d" % [entities[2]["hp"], hero_e["hp"], stats["hero_attacks"]])
				switch_weapon("daggers")
				stance = "进攻"
				demo_attack_mark = int(stats["hero_attacks"])
				cmd_attack(entities[1] if not entities[1]["dead"] else entities[2])
				test_log.append("daggers_start vis=%s/%s" % [str((hero_weapon_nodes["daggers"][0] as Node3D).visible), str((hero_weapon_nodes["daggers"][1] as Node3D).visible)])
				test_step = 3; test_t = 0.0
		3:
			if (int(stats["hero_attacks"]) - demo_attack_mark >= 4 and test_t > 3.5) or test_t > 12.0:
				test_log.append("daggers_end claw_hp=%.0f guard_hp=%.0f hero_hp=%.0f atk=%d" % [entities[1]["hp"], entities[2]["hp"], hero_e["hp"], stats["hero_attacks"]])
				var corpse: Dictionary = entities[1] if entities[1]["dead"] else entities[2]
				if corpse["dead"] and not corpse["looted"] and float(hero_e["hp"]) > 45.0:
					cmd_loot(corpse)
				else:
					cmd_move(Vector3(6.4, 0, -3.0))
					test_step = 5; test_t = 0.0
					return
				test_step = 4; test_t = 0.0
		4:
			if hero_e["state"] == "idle" or test_t > 5.0:
				test_log.append("loot money=%d parts=%d" % [money, parts])
				cmd_move(Vector3(6.4, 0, -3.0))
				test_step = 5; test_t = 0.0
		5:
			if hero_e["state"] == "idle" or test_t > 7.0:
				cmd_bandage()
				test_step = 6; test_t = 0.0
		6:
			if test_t > 4.5:
				var coll_ok: bool = min_pair_dist >= min_pair_sum - 0.03
				print("WEAPON_TEST_DONE ", " | ".join(test_log),
					" hero_hp=%.0f bleed=%s bandages=%d weapon=%s" % [hero_e["hp"], str(hero_e["bleed"]), bandages, hero_weapon])
				print("COLLISION min_pair=%.3f radius_sum=%.3f samples=%d %s" % [min_pair_dist, min_pair_sum, pair_samples, "PASS" if coll_ok else "FAIL"])
				print("STATS ", stats, " floats=", float_count, " sfx=", sfx_played)
				get_tree().quit()

# v0.5 专项验证: 碰撞贴身混战 / 包扎打断 / 敌人连刷两波 / 熟练度对比
var v05_step := 0
var v05_t := 0.0
var v05_log: Array = []
var v05_mark := {}
func _snap_stats() -> Dictionary:
	return stats.duplicate()
func v05_test_update(delta: float) -> void:
	v05_t += delta
	match v05_step:
		14: # --speedtest 直达倍速计时 (配合 --fixed-fps 60 测真实耗时比)
			if v05_t > 0.4:
				hero_e["hp"] = 999.0
				entities[1]["hp"] = 999.0
				game_speed = 0.5
				base_time_scale = 0.5
				v05_mark = _snap_stats()
				v05_mark["real_ms"] = Time.get_ticks_msec()
				cmd_attack(entities[1])
				v05_step = 12; v05_t = 0.0
		0: # 三人贴身: 测试摆位后正常交战指令, 采样最小中心距
			if v05_t > 0.4:
				(hero_e["rig"] as Rig).position = Vector3(0, 0, 0.5)
				(entities[1]["rig"] as Rig).position = Vector3(0.30, 0, 0.5)
				(entities[2]["rig"] as Rig).position = Vector3(-0.28, 0, 0.72)
				entities[1]["aggro"] = true
				entities[2]["aggro"] = true
				stance = "进攻"
				cmd_attack(entities[1])
				v05_step = 1; v05_t = 0.0
		1:
			if v05_t > 0.8:
				min_pair_dist = 99.0 # 摆位重叠不计, 分离后开始采样
				pair_samples = 0
				v05_step = 2; v05_t = 0.0
		2:
			if v05_t > 6.0:
				var ok: bool = min_pair_dist >= min_pair_sum - 0.03
				v05_log.append("collision min=%.3f sum=%.3f samples=%d %s" % [min_pair_dist, min_pair_sum, pair_samples, "PASS" if ok else "FAIL"])
				cmd_move(Vector3(6.4, 0, -3.0))
				v05_step = 3; v05_t = 0.0
		3: # 包扎被移动打断
			if hero_e["state"] == "idle" or v05_t > 7.0:
				if bandages < 2:
					bandages = 2
				cmd_bandage()
				v05_step = 4; v05_t = 0.0
		4:
			if v05_t > 1.0:
				var was: bool = hero_e["state"] == "bandage"
				cmd_move(Vector3(5.6, 0, -2.6))
				v05_log.append("bandage_move_interrupt was=%s now=%s %s" % [str(was), hero_e["state"], "PASS" if was and hero_e["state"] != "bandage" else "FAIL"])
				v05_step = 5; v05_t = 0.0
		5: # 包扎被受击打断 (直接 hurt 为单元验证, 自然受击见 weapontest 日志)
			if hero_e["state"] == "idle" or v05_t > 4.0:
				if bandages < 1:
					bandages = 2
				cmd_bandage()
				v05_mark = {"bandage_started": hero_e["state"] == "bandage"}
				v05_step = 6; v05_t = 0.0
		6:
			if v05_t > 1.0:
				var started: bool = bool(v05_mark.get("bandage_started", false))
				var natural: bool = started and hero_e["state"] != "bandage"
				if started and not natural:
					hurt(hero_e, 3.0, (entities[1]["rig"] as Rig).position)
				v05_log.append("bandage_hit_interrupt started=%s natural=%s now=%s %s" % [str(started), str(natural), hero_e["state"], "PASS" if started and hero_e["state"] != "bandage" else "FAIL"])
				hero_e["hp"] = hero_e["maxhp"]
				hero_e["bleed"] = false
				v05_step = 7; v05_t = 0.0
		7: # 连刷两波: 压低敌人血量(测试摆位)后正常交战击倒, 等街口刷新 x2
			entities[1]["hp"] = 6.0
			entities[2]["hp"] = 6.0
			stance = "进攻"
			switch_weapon("katana")
			cmd_attack(entities[1])
			v05_mark = _snap_stats()
			v05_step = 8; v05_t = 0.0
		8:
			if entities[1]["dead"] and not entities[2]["dead"] and hero_e.get("target", {}) == entities[1]:
				cmd_attack(entities[2])
			if int(stats["respawns"]) - int(v05_mark["respawns"]) >= 2:
				v05_log.append("respawn_two_waves respawns=%d claw_state=%s spear_state=%s PASS" % [stats["respawns"], entities[1]["state"], entities[2]["state"]])
				v05_step = 9; v05_t = 0.0
			elif v05_t > 30.0:
				v05_log.append("respawn_two_waves respawns=%d FAIL timeout claw_dead=%s spear_dead=%s" % [stats["respawns"], str(entities[1]["dead"]), str(entities[2]["dead"])])
				v05_step = 9; v05_t = 0.0
		9: # 熟练度对比 A: 我新手 vs 敌高手 (双方血量拉高只测速率/伤害差异)
			hero_e["dead"] = false
			hero_e["hp"] = 999.0
			entities[1]["hp"] = 999.0
			set_prof(true, 0)
			set_prof(false, 2)
			stance = "进攻"
			v05_mark = _snap_stats()
			cmd_attack(entities[1])
			v05_step = 10; v05_t = 0.0
		10:
			if v05_t > 10.0:
				v05_log.append("profA hero0_vs_enemy2 hero_atk=%d enemy_atk=%d hero_dmg=%.0f enemy_dmg=%.0f enemy_parryblock=%d interrupts=%d" % [
					int(stats["hero_attacks"]) - int(v05_mark["hero_attacks"]),
					int(stats["enemy_attacks"]) - int(v05_mark["enemy_attacks"]),
					float(stats["hero_dmg"]) - float(v05_mark["hero_dmg"]),
					float(stats["enemy_dmg"]) - float(v05_mark["enemy_dmg"]),
					int(stats["enemy_parry"]) + int(stats["enemy_block"]) - int(v05_mark["enemy_parry"]) - int(v05_mark["enemy_block"]),
					int(stats["interrupts"]) - int(v05_mark["interrupts"])])
				hero_e["dead"] = false
				hero_e["hp"] = 999.0
				hero_e["bleed"] = false
				entities[1]["hp"] = 999.0
				set_prof(true, 2)
				set_prof(false, 0)
				v05_mark = _snap_stats()
				cmd_attack(entities[1])
				v05_step = 11; v05_t = 0.0
		11:
			if v05_t > 10.0:
				v05_log.append("profB hero2_vs_enemy0 hero_atk=%d enemy_atk=%d hero_dmg=%.0f enemy_dmg=%.0f enemy_parryblock=%d interrupts=%d" % [
					int(stats["hero_attacks"]) - int(v05_mark["hero_attacks"]),
					int(stats["enemy_attacks"]) - int(v05_mark["enemy_attacks"]),
					float(stats["hero_dmg"]) - float(v05_mark["hero_dmg"]),
					float(stats["enemy_dmg"]) - float(v05_mark["enemy_dmg"]),
					int(stats["enemy_parry"]) + int(stats["enemy_block"]) - int(v05_mark["enemy_parry"]) - int(v05_mark["enemy_block"]),
					int(stats["interrupts"]) - int(v05_mark["interrupts"])])
				entities[1]["hp"] = entities[1]["maxhp"]
				hero_e["hp"] = hero_e["maxhp"]
				set_prof(true, 1)
				set_prof(false, 1)
				# 缩放采样: 滚轮/键盘/捏合共用 set_zoom, 验范围钳制与 ortho
				var zooms := []
				for z in [0.5, 0.7, 1.0, 1.8, 2.5]:
					set_zoom(z)
					zooms.append("%.2fx->ortho%.2f" % [cam_zoom, cam_ortho])
				reset_camera()
				v05_log.append("zoom " + " ".join(zooms) + " reset=%.2fx/ortho%.2f" % [cam_zoom, cam_ortho])
				# 倍速计时 A: 0.5x 打一段, 计 2 游戏秒真实耗时 + 命中不丢
				hero_e["hp"] = 999.0
				entities[1]["hp"] = 999.0
				game_speed = 0.5
				base_time_scale = 0.5
				v05_mark = _snap_stats()
				v05_mark["real_ms"] = Time.get_ticks_msec()
				cmd_attack(entities[1])
				v05_step = 12; v05_t = 0.0
		12:
			if v05_t > 2.0:
				var real_a := (Time.get_ticks_msec() - int(v05_mark["real_ms"])) / 1000.0
				v05_log.append("speed0.5 game2.0s real=%.2fs hero_atk=%d hero_dmg=%.0f" % [real_a,
					int(stats["hero_attacks"]) - int(v05_mark["hero_attacks"]),
					float(stats["hero_dmg"]) - float(v05_mark["hero_dmg"])])
				game_speed = 2.0
				base_time_scale = 2.0
				v05_mark = _snap_stats()
				v05_mark["real_ms"] = Time.get_ticks_msec()
				v05_mark["real_a"] = real_a
				cmd_attack(entities[1])
				v05_step = 13; v05_t = 0.0
		13:
			if v05_t > 2.0:
				var real_b := (Time.get_ticks_msec() - int(v05_mark["real_ms"])) / 1000.0
				v05_log.append("speed2.0 game2.0s real=%.2fs ratio=%.2f hero_atk=%d hero_dmg=%.0f" % [real_b,
					float(v05_mark["real_a"]) / maxf(real_b, 0.01),
					int(stats["hero_attacks"]) - int(v05_mark["hero_attacks"]),
					float(stats["hero_dmg"]) - float(v05_mark["hero_dmg"])])
				game_speed = 1.0
				base_time_scale = 2.5
				entities[1]["hp"] = entities[1]["maxhp"]
				hero_e["hp"] = hero_e["maxhp"]
				print("V05_TEST_DONE ", " | ".join(v05_log))
				print("STATS ", stats, " floats=", float_count, " sfx=", sfx_played)
				get_tree().quit()

# ---------- v0.8 验证: 包扎打断重开/模型随骨骼/格挡到位/自动对峙 ----------
func _v08_check(name: String, ok: bool, detail: String) -> void:
	v08_log.append("%s %s %s" % [name, "PASS" if ok else "FAIL", detail])

func _v08_pose_sample(label: String, pose: Dictionary) -> void:
	apply_pose(hero_e, pose)
	var rig: Rig = hero_e["rig"]
	var actor: Node3D = hero_e["actor"]
	# 视觉件(演员局部=rig局部) vs 骨骼关节: 头/手/武器握点距离
	var head_d: float = actor.head_m.position.distance_to(rig.head.position + Vector3(0, 0.02, 0.01))
	var hand_d: float = actor.hands[0].position.distance_to(rig.hand_r.position)
	var grip_d := 0.0
	if rig.sword and pose.has("grip"):
		grip_d = rig.sword.position.distance_to(pose["grip"])
	var torso_top: Vector3 = actor.torso_m.position + actor.torso_m.basis.y.normalized() * 0.23
	var lean := torso_top.z - (pose["hips"] as Vector3).z # 躯干顶相对髋的前后(负=后仰)
	_v08_check("pose_" + label, head_d < 0.06 and hand_d < 0.03 and grip_d < 0.03,
		"head_d=%.3f hand_d=%.3f grip_d=%.3f torso_top_z-hips_z=%.3f head_y=%.2f torso_y=%.2f" % [
			head_d, hand_d, grip_d, lean, rig.head.position.y, rig.torso.position.y])

func v08_test_update(delta: float) -> void:
	v08_t += delta
	var enemy: Dictionary = entities[1]
	match v08_step:
		0: # 姿态采样: 待机/出招/格挡(太刀+剑盾)/包扎, 模型贴骨骼
			switch_weapon("katana", true)
			_v08_pose_sample("idle", pose_guard("hero"))
			_v08_pose_sample("strike", hero_moves()[0]["strike"])
			var par := pose_parry("hero")
			_v08_pose_sample("block_katana", par)
			var bd: Vector3 = (par["blade_dir"] as Vector3).normalized()
			_v08_check("block_katana_horizontal", absf(bd.x) > 0.7 and (par["grip"] as Vector3).z > 0.45,
				"blade_dir=%s grip=%s" % [str(bd), str(par["grip"])])
			switch_weapon("shield", true)
			var par2 := pose_parry("hero")
			_v08_pose_sample("block_shield", par2)
			_v08_check("block_shield_front", (par2["grip2"] as Vector3).z > 0.6 and (par2["blade_dir2"] as Vector3).normalized().z > 0.9,
				"shield_grip=%s dir=%s" % [str(par2["grip2"]), str(par2["blade_dir2"])])
			switch_weapon("katana", true)
			_v08_pose_sample("bandage", pose_bandage_at(1.4))
			# 腿站位不累积收缩: idle blend 反馈 120 帧后脚距仍接近戒备
			var p0 := pose_guard("hero")
			apply_pose(hero_e, p0)
			for i in range(120):
				apply_pose(hero_e, blend_pose(hero_e["pose"], pose_guard("hero"), 0.1))
			var ank: Vector3 = hero_e["pose"]["ank_r"]
			_v08_check("stance_no_collapse", ank.z > 0.28 and ank.x > 0.12,
				"ank_r=%s (中段右足前 z=0.36)" % str(ank))
			# 剑道握持: 中段+六招 wind/strike 双手沿柄(右近护手/左柄尾/间距一拳)
			switch_weapon("katana", true)
			var grip_max := 0.0
			var poses_to_check: Array = [pose_guard("hero")]
			for mv in katana_moves():
				poses_to_check.append(mv["wind"])
				poses_to_check.append(mv["strike"])
			for pp in poses_to_check:
				var dir_n: Vector3 = (pp["blade_dir"] as Vector3).normalized()
				var gr: Vector3 = pp["grip"]
				grip_max = maxf(grip_max, (pp["wr_r"] as Vector3).distance_to(gr - dir_n * 0.07))
				grip_max = maxf(grip_max, (pp["wr_l"] as Vector3).distance_to(gr - dir_n * 0.24))
			var guard_p := pose_guard("hero")
			var tip: Vector3 = (guard_p["grip"] as Vector3) + (guard_p["blade_dir"] as Vector3).normalized() * 0.95
			var fist_gap: float = (guard_p["wr_r"] as Vector3).distance_to(guard_p["wr_l"])
			_v08_check("katana_kendo_grip", grip_max < 0.03 and tip.y > 1.34 and tip.y < 1.50 and fist_gap > 0.13 and fist_gap < 0.21,
				"grip_err_max=%.3f tip=%s fist_gap=%.3f moves=%s" % [grip_max, str(tip), fist_gap,
					",".join(katana_moves().map(func(m): return m["name"]))])
			v08_step = 1; v08_t = 0.0
		1: # 包扎被受击打断 -> 不扣绷带 -> 立刻重新包扎 -> 完成扣1
			(hero_e["rig"] as Rig).position = Vector3(0.2, 0, -0.8)
			(enemy["rig"] as Rig).position = Vector3(1.6, 0, -0.8)
			enemy["aggro"] = false
			enemy["act"] = {}
			hero_e["hp"] = 150.0
			hero_e["bleed"] = true
			bandages = 2
			auto_suppress_t = 0.0
			cmd_bandage()
			v08_mark = {"started": hero_e["state"] == "bandage", "bandages": bandages}
			v08_step = 2; v08_t = 0.0
		2:
			if v08_t > 0.6:
				# 敌人真实 resolve_hit 打包扎中的主角(旧版格挡分支会卡死状态)
				stance = "死守"
				resolve_hit(enemy, hero_e, enemy_moves("claw")[0])
				var interrupted: bool = hero_e["state"] != "bandage"
				var no_cost: bool = bandages == int(v08_mark["bandages"])
				_v08_check("bandage_hit_interrupt", bool(v08_mark["started"]) and interrupted and no_cost,
					"state=%s act=%s bandages=%d" % [hero_e["state"], str(hero_e["act"].get("type", "")), bandages])
				stance = "防反"
				enemy["aggro"] = false
				enemy["act"] = {}
				(enemy["rig"] as Rig).position = Vector3(-12.0, 0, 6.0) # 挪远, 验包扎能走完
				hero_e["act"] = {}
				cmd_bandage() # 立刻重新包扎
				_v08_check("bandage_restart", hero_e["state"] == "bandage" and str(hero_e["act"].get("type", "")) == "bandage",
					"state=%s bandages=%d btn=%s" % [hero_e["state"], bandages,
						str(stance_btns["包扎"].text) if stance_btns.has("包扎") else "?"])
				v08_step = 3; v08_t = 0.0
		3:
			if hero_e["state"] != "bandage" and v08_t > 0.5:
				_v08_check("bandage_complete_cost1", bandages == 1 and not hero_e["bleed"],
					"bandages=%d bleed=%s hp=%.0f" % [bandages, str(hero_e["bleed"]), hero_e["hp"]])
				# 移动打断后也可立刻重开
				cmd_bandage()
				cmd_move(Vector3(2.2, 0, 0.6))
				var mv_interrupt: bool = hero_e["state"] == "move"
				cmd_bandage()
				_v08_check("bandage_move_interrupt_restart", mv_interrupt and hero_e["state"] == "bandage" and bandages == 1,
					"state=%s bandages=%d" % [hero_e["state"], bandages])
				interrupt_bandage("测试收尾")
				v08_step = 4; v08_t = 0.0
			elif v08_t > 8.0:
				_v08_check("bandage_complete_cost1", false, "timeout state=%s" % hero_e["state"])
				v08_step = 4; v08_t = 0.0
		4: # 自动对峙: 不点击, 敌人先打, 主角自动对峙反击打完一场
			gait_audit = {"sum": 0.0, "n": 0, "max": 0.0}
			hero_e["hp"] = hero_e["maxhp"]
			hero_e["bleed"] = false
			hero_e["state"] = "idle"
			hero_e["target"] = null
			hero_e["act"] = {}
			hero_e["cool"] = 0.6
			auto_suppress_t = 0.0
			(hero_e["rig"] as Rig).position = Vector3(0.2, 0, -0.8)
			(hero_e["rig"] as Rig).rotation.y = 1.57
			enemy["hp"] = 90.0
			enemy["dead"] = false
			enemy["bleed"] = false
			enemy["act"] = {}
			enemy["cool"] = 0.1
			(enemy["rig"] as Rig).position = Vector3(1.75, 0, -0.8)
			(enemy["rig"] as Rig).rotation = Vector3(0, -1.57, 0)
			enemy["aggro"] = true
			enemy["state"] = "combat"
			entities[2]["aggro"] = false
			(entities[2]["rig"] as Rig).position = Vector3(-14.0, 0, 6.0)
			v08_mark = {"auto0": auto_engage_count, "hero_atk0": int(stats["hero_attacks"]),
				"enemy_hp0": float(enemy["hp"]), "engaged": false}
			v08_step = 5; v08_t = 0.0
		5:
			if hero_e["state"] == "combat" and hero_e.get("target", {}) == enemy:
				v08_mark["engaged"] = true
			if enemy["dead"] or v08_t > 30.0:
				_v08_check("auto_engage_counter_fight",
					bool(v08_mark["engaged"]) and auto_engage_count > int(v08_mark["auto0"])
						and int(stats["hero_attacks"]) > int(v08_mark["hero_atk0"])
						and float(enemy["hp"]) < float(v08_mark["enemy_hp0"]),
					"engaged=%s auto_count=%d hero_atk=%d enemy_hp=%.0f->%.0f dead=%s t=%.1f" % [
						str(v08_mark["engaged"]), auto_engage_count,
						int(stats["hero_attacks"]) - int(v08_mark["hero_atk0"]),
						float(v08_mark["enemy_hp0"]), float(enemy["hp"]), str(enemy["dead"]), v08_t])
				v08_step = 6; v08_t = 0.0
		6: # 点击地面脱离自动对峙: 抑制窗内再受击不回头对峙
			enemy["hp"] = enemy["maxhp"]
			enemy["dead"] = false
			enemy["act"] = {}
			(enemy["rig"] as Rig).rotation = Vector3(0, -1.57, 0)
			(enemy["rig"] as Rig).position = (hero_e["rig"] as Rig).position + Vector3(1.4, 0, 0)
			hero_e["hp"] = hero_e["maxhp"]
			hero_e["act"] = {}
			cmd_move((hero_e["rig"] as Rig).position + Vector3(-6.0, 0, 2.0))
			var moved: bool = hero_e["state"] == "move" and hero_e.get("target", {}) == null
			resolve_hit(enemy, hero_e, enemy_moves("claw")[0])
			_v08_check("click_ground_disengage", moved and hero_e["state"] == "move",
				"state=%s suppress=%.2f target=%s" % [hero_e["state"], auto_suppress_t,
					"null" if hero_e.get("target", {}) == null else str(hero_e["target"].get("name", "?"))])
			v08_step = 7; v08_t = 0.0
		7: # 专项步态采样: 敌人移走, 主角步行2.85走长路(含转身), 支撑脚漂移
			if not bool(v08_mark.get("gait_setup", false)):
				v08_mark["gait_setup"] = true
				gait_audit = {"sum": 0.0, "n": 0, "max": 0.0}
				enemy["aggro"] = false
				enemy["state"] = "idle"
				(enemy["rig"] as Rig).position = Vector3(-16.0, 0, 8.0)
				hero_e["hp"] = hero_e["maxhp"]
				cmd_move(Vector3(8.0, 0, 4.0))
			if (hero_e["state"] != "move" and v08_t > 1.0) or v08_t > 10.0:
				var gait_avg: float = float(gait_audit["sum"]) / maxf(float(gait_audit["n"]), 1.0)
				_v08_check("gait_stance_drift", int(gait_audit["n"]) > 40 and gait_avg < 0.15,
					"stance_samples=%d drift_avg=%.3f m/s drift_max=%.3f m/s (步行2.85专项支撑中期)" % [
						int(gait_audit["n"]), gait_avg, float(gait_audit["max"])])
				var min_var := 99
				for cat in sfx_variants.keys():
					min_var = mini(min_var, (sfx_variants[cat] as Array).size())
				_v08_check("foley_variants_ge3", sfx_variants.size() == 16 and min_var >= 3,
					"cats=%d min_variants=%d sfx_played=%s" % [sfx_variants.size(), min_var, str(sfx_played)])
				print("V08_TEST_DONE ", " | ".join(v08_log))
				print("SFX_EVENTS ", JSON.stringify(sfx_event_log))
				print("STATS ", stats, " auto_engage=", auto_engage_count)
				get_tree().quit()

func update_npc(n: Dictionary, delta: float) -> void:
	var rig: Rig = n["rig"]
	var moving := false
	if bool(n.get("wander", false)):
		n["wait_t"] = float(n["wait_t"]) - delta
		var target: Vector3 = n["target"]
		var d := target - rig.position
		d.y = 0
		if d.length() < 0.35:
			if float(n["wait_t"]) <= 0.0:
				# 新闲逛目标: 家附近环路点
				var spots := [Vector3(-22.5, 0, -8.5), Vector3(-15.0, 0, 0.0), Vector3(0.0, 0, -4.0),
					Vector3(0.0, 0, 4.0), Vector3(15.0, 0, 0.0), Vector3(22.5, 0, -8.5),
					Vector3(-31.5, 0, -8.0), Vector3(31.5, 0, 8.0), Vector3(-15.0, 0, 19.0),
					Vector3(15.0, 0, 19.0), Vector3(22.5, 0, 8.5), Vector3(-22.5, 0, 8.5)]
				var home: Vector3 = n["home"]
				var cand: Array = []
				for sp in spots:
					if home.distance_to(sp) < 13.0 and sp.distance_to(rig.position) > 2.5:
						cand.append(sp)
				if not cand.is_empty():
					n["target"] = cand[rng.randi() % cand.size()]
				n["wait_t"] = rng.randf_range(2.0, 5.0)
		else:
			# v0.9 NPC 闲逛走同一寻路图, 不穿楼穿摊
			ensure_path(n, target)
			var npath: Array = n.get("path", [])
			var ni: int = int(n.get("path_i", 0))
			while ni < npath.size() and rig.position.distance_to(npath[ni]) < 0.42:
				ni += 1
			n["path_i"] = ni
			var steer: Vector3 = npath[ni] if ni < npath.size() else target
			var sd := steer - rig.position
			sd.y = 0
			var want := sd.normalized() * 1.15 if sd.length() > 0.05 else Vector3.ZERO
			var vel: Vector3 = n.get("vel", Vector3.ZERO)
			vel = vel.lerp(want, 1.0 - exp(-6.0 * delta))
			n["vel"] = vel
			rig.position = collide(rig.position + vel * delta)
			if sd.length() > 0.05:
				rig.rotation.y = lerp_angle(rig.rotation.y, atan2(sd.x, sd.z), clampf(delta * 5.0, 0, 1))
			moving = vel.length() > 0.2
	if moving:
		n["phase"] = float(n["phase"]) + delta * 6.2
		var wp := pose_walk("npc", float(n["phase"]), false)
		# NPC 无武器: 手臂自然摆动
		var sw := sin(float(n["phase"])) * 0.16
		wp["wr_r"] = Vector3(0.28, 0.92, sw)
		wp["wr_l"] = Vector3(-0.28, 0.92, -sw)
		wp["el_r"] = Vector3(0.32, 1.18, sw * 0.5)
		wp["el_l"] = Vector3(-0.32, 1.18, -sw * 0.5)
		wp.erase("grip")
		wp.erase("blade_dir")
		apply_npc_pose(n, wp)
	else:
		var p: Dictionary = (n["pose"] as Dictionary).duplicate()
		p["hips"] = (p["hips"] as Vector3) + Vector3(0, sin(game_t * 1.6 + float(n["seed"])) * 0.012, 0)
		apply_npc_pose(n, p)

func apply_npc_pose(n: Dictionary, p: Dictionary) -> void:
	var rig: Rig = n["rig"]
	rig.hips.position = p["hips"]
	rig.torso.position = p["torso"]
	rig.torso.rotation = p.get("torso_rot", Vector3.ZERO)
	rig.head.position = p["head"]
	rig.head.rotation = p.get("head_rot", Vector3.ZERO)
	rig.arm_r.position = p["sh_r"]; rig.fore_r.position = p["el_r"]; rig.hand_r.position = p["wr_r"]
	rig.arm_l.position = p["sh_l"]; rig.fore_l.position = p["el_l"]; rig.hand_l.position = p["wr_l"]
	rig.leg_r.position = p["hip_r"]; rig.shin_r.position = p["knee_r"]; rig.foot_r.position = p["ank_r"]
	rig.leg_l.position = p["hip_l"]; rig.shin_l.position = p["knee_l"]; rig.foot_l.position = p["ank_l"]
	for r in rigs:
		if r["rig"] == rig:
			(r["actor"] as Node3D).pose_actor(rig)


# ---------- v0.7 验证: 环路/交互/废墟战/击杀刀数 ----------
var force_move_name := ""

func simulate_kills(att_prof: int, foe_prof: int, weapon: String, foe_kind: String) -> Dictionary:
	# 用真实 calc_damage + 防御概率蒙特卡洛 300 场
	var save_hp := hero_prof
	var save_ep := enemy_prof
	var save_w := hero_weapon
	var save_stance := stance
	if foe_kind == "hero":
		enemy_prof = att_prof
		hero_prof = foe_prof
	else:
		hero_prof = att_prof
		enemy_prof = foe_prof
	hero_weapon = weapon
	stance = "防反"
	var att := {"kind": "hero", "armor": 0.08, "maxhp": 240.0, "act": {}}
	var foe := {"kind": foe_kind, "armor": 0.12 if foe_kind == "spear" else 0.0,
		"maxhp": 230.0 if foe_kind == "spear" else 180.0, "act": {}}
	if foe_kind == "hero":
		att = {"kind": "claw", "armor": 0.0, "maxhp": 180.0, "act": {}}
		foe = {"kind": "hero", "armor": 0.08, "maxhp": 240.0, "act": {}}
	var moves: Array
	if foe_kind == "hero":
		moves = _filter_moves(enemy_moves("claw"), att_prof)
	else:
		moves = hero_moves()
	var parry_p: float = [0.02, 0.06, 0.16][foe_prof]
	var block_p: float = [0.04, 0.10, 0.22][foe_prof]
	var dodge_p: float = [0.02, 0.05, 0.12][foe_prof]
	if foe_kind == "hero":
		parry_p = 0.10; block_p = 0.08; dodge_p = 0.16 # 主角进攻打法防御
	var sim_rng := RandomNumberGenerator.new()
	sim_rng.seed = 20261222 + att_prof * 100 + foe_prof * 10
	var tot_att := 0.0
	var tot_land := 0.0
	var max_single_pct := 0.0
	for trial in range(300):
		var hp := float(foe["maxhp"])
		var attempts := 0
		var landed := 0
		while hp > 0.0 and attempts < 80:
			attempts += 1
			var mv: Dictionary = moves[sim_rng.randi() % moves.size()]
			var dmg := calc_damage(att, foe, mv)
			max_single_pct = maxf(max_single_pct, dmg / float(foe["maxhp"]) * 100.0)
			var roll := sim_rng.randf()
			if roll < parry_p + dodge_p:
				continue
			elif roll < parry_p + dodge_p + block_p:
				hp -= dmg * 0.15
			else:
				landed += 1
				hp -= dmg
		tot_att += attempts
		tot_land += landed
	hero_prof = save_hp
	enemy_prof = save_ep
	hero_weapon = save_w
	stance = save_stance
	return {"attempts": tot_att / 300.0, "landed": tot_land / 300.0, "max_pct": max_single_pct}

func v07_test_update(delta: float) -> void:
	v07_t += delta
	match v07_step:
		0:
			if v07_t > 0.4:
				base_time_scale = 4.0
				Engine.time_scale = 4.0
				unlock_audio()
				v07_log.append("batch %s" % str(batch_stats))
				v07_log.append("npcs=%d interact=%d obstacles=%d" % [npcs.size(), interact_points.size(), OBSTACLES.size() + obstacles.size()])
				for pair in [[0, 0], [1, 1], [2, 2], [2, 0], [0, 2]]:
					var r := simulate_kills(pair[0], pair[1], "katana", "claw")
					v07_log.append("dmg katana hero%d_vs_claw%d attempts=%.1f landed=%.1f max_single=%.1f%%" % [pair[0], pair[1], r["attempts"], r["landed"], r["max_pct"]])
				var rg := simulate_kills(2, 0, "great", "claw")
				v07_log.append("dmg great hero2_vs_claw0 attempts=%.1f landed=%.1f max_single=%.1f%%" % [rg["attempts"], rg["landed"], rg["max_pct"]])
				var rs := simulate_kills(1, 1, "katana", "spear")
				v07_log.append("dmg katana hero1_vs_spear1 attempts=%.1f landed=%.1f max_single=%.1f%%" % [rs["attempts"], rs["landed"], rs["max_pct"]])
				var rc := simulate_kills(1, 1, "katana", "hero")
				v07_log.append("dmg claw1_vs_hero1 attempts=%.1f landed=%.1f max_single=%.1f%%" % [rc["attempts"], rc["landed"], rc["max_pct"]])
				var rc2 := simulate_kills(2, 0, "katana", "hero")
				v07_log.append("dmg claw2_vs_hero0 attempts=%.1f landed=%.1f max_single=%.1f%%" % [rc2["attempts"], rc2["landed"], rc2["max_pct"]])
				# 环路+店铺路线 (正常 cmd_move 指令逐点走)
				money = 500
				parts = 5
				hero_e["hp"] = 999.0
				v07_waypoints = [
					[Vector3(11.0, 0, -4.5), ""], [Vector3(15.0, 0, -7.0), ""],
					[Vector3(12.9, 0, -9.1), "hotel"], [Vector3(18.3, 0, -7.55), "bar"],
					[Vector3(15.0, 0, -6.2), ""], [Vector3(15.0, 0, -0.75), ""], [Vector3(18.2, 0, -0.75), "cyber"], [Vector3(15.0, 0, 0.6), ""], [Vector3(15.0, 0, 4.5), ""],
					[Vector3(15.0, 0, 8.8), ""], [Vector3(4.0, 0, 8.8), ""],
					[Vector3(-6.0, 0, 8.8), ""], [Vector3(-14.3, 0, 8.8), ""],
					[Vector3(-14.3, 0, 0.5), ""], [Vector3(-14.3, 0, -8.8), ""],
					[Vector3(-17.6, 0, -8.9), "weapon"], [Vector3(-12.6, 0, -8.9), "pawn"],
					[Vector3(-14.3, 0, -2.0), ""], [Vector3(-14.5, 0, 6.4), ""],
					[Vector3(-17.8, 0, 6.4), "ruins"],
				]
				v07_wp_i = 0
				cmd_move(v07_waypoints[0][0])
				v07_step = 1
				v07_t = 0.0
		1:
			var wp: Array = v07_waypoints[v07_wp_i]
			var dest: Vector3 = wp[0]
			var hp3: Vector3 = (hero_e["rig"] as Rig).position
			var arrived: bool = hp3.distance_to(dest) < 0.85 or hero_e["state"] == "idle"
			if arrived or v07_t > 26.0:
				v07_log.append("wp%d %s pos=(%.1f,%.1f) dest=(%.1f,%.1f) %s" % [
					v07_wp_i, wp[1], hp3.x, hp3.z, dest.x, dest.z,
					"OK" if hp3.distance_to(dest) < 1.6 else "FAR"])
				var tag: String = wp[1]
				if tag in ["hotel", "bar", "cyber", "weapon", "pawn"]:
					hero_e["hp"] = 100.0
					hero_e["maxhp"] = 240.0
					var before := "money=%d hp=%.0f parts=%d skin=%d" % [money, hero_e["hp"], parts, weapon_skin]
					open_shop(tag)
					shop_action(0)
					close_shop()
					v07_log.append("shop %s before[%s] after[money=%d hp=%.0f parts=%d skin=%d]" % [
						tag, before, money, hero_e["hp"], parts, weapon_skin])
					hero_e["hp"] = 999.0
				if tag == "ruins":
					hero_e["hp"] = 240.0
					respawn_enemy(entities[1], Vector3(-18.4, 0, 8.4))
					entities[1]["aggro"] = true
					stance = "进攻"
					demo_attack_mark = int(stats["hero_attacks"])
					cmd_attack(entities[1])
					v07_step = 2
					v07_t = 0.0
					return
				v07_wp_i += 1
				if v07_wp_i >= v07_waypoints.size():
					v07_step = 3
				else:
					cmd_move(v07_waypoints[v07_wp_i][0])
					v07_t = 0.0
		2:
			if int(stats["hero_attacks"]) - demo_attack_mark >= 3 or entities[1]["dead"] or v07_t > 24.0:
				v07_log.append("ruins_fight hero_atk=%d claw_hp=%.0f hero_hp=%.0f claw_pos=(%.1f,%.1f)" % [
					int(stats["hero_attacks"]) - demo_attack_mark, entities[1]["hp"], hero_e["hp"],
					(entities[1]["rig"] as Rig).position.x, (entities[1]["rig"] as Rig).position.z])
				v07_step = 3
				v07_t = 0.0
		3:
			print("V07_TEST_DONE ", " | ".join(v07_log))
			print("STATS ", stats, " sfx=", sfx_played, " batch=", batch_stats)
			get_tree().quit()

# ---------- v0.8 演示录像: 步行脚步 -> 敌人先手自动对峙反击 -> 包扎打断重开 -> 点击撤退 ----------
var demo08_step := 0
var demo08_t := 0.0
func demo08_update(delta: float) -> void:
	demo08_t += delta
	match demo08_step:
		0:
			if demo08_t > 0.5:
				unlock_audio()
				hero_prof = 2
				enemy_prof = 2
				stance = "防反"
				switch_weapon("katana")
				(hero_e["rig"] as Rig).position = Vector3(-2.6, 0, 1.4)
				(entities[1]["rig"] as Rig).position = Vector3(2.4, 0, -0.8)
				(entities[2]["rig"] as Rig).position = Vector3(-14.0, 0, 6.0)
				entities[1]["aggro"] = false
				entities[1]["hp"] = 420.0
				hero_e["hp"] = hero_e["maxhp"]
				cmd_move(Vector3(0.2, 0, 0.4)) # 步行脚步声
				demo08_step = 1
				demo08_t = 0.0
		1:
			if hero_e["state"] == "idle" or demo08_t > 5.0:
				# 敌人先手: 玩家不点击, 靠仇恨自动对峙反击
				entities[1]["aggro"] = true
				entities[1]["state"] = "combat"
				entities[1]["cool"] = 0.15
				demo_attack_mark = int(stats["hero_attacks"])
				demo08_step = 2
				demo08_t = 0.0
		2:
			if (int(stats["hero_attacks"]) - demo_attack_mark >= 5 and hero_e["act"].is_empty()) or demo08_t > 13.0:
				hero_e["bleed"] = true
				bandages = 2
				cmd_bandage() # 战斗中包扎, 等被打断
				demo08_step = 3
				demo08_t = 0.0
		3:
			if hero_e["state"] != "bandage" and demo08_t > 0.8:
				cmd_bandage() # 打断后立刻重新包扎(绷带未消耗)
				demo08_step = 4
				demo08_t = 0.0
			elif demo08_t > 4.5:
				demo08_step = 4
				demo08_t = 0.0
		4:
			if demo08_t > 1.6:
				cmd_move(Vector3(-4.6, 0, 2.6)) # 点击地面撤退, 脱离自动对峙
				demo08_step = 5
				demo08_t = 0.0
		5:
			if demo08_t > 3.2:
				print("DEMO08_DONE hp=", hero_e["hp"], " claw_hp=", entities[1]["hp"],
					" attacks=", stats["hero_attacks"], " parry=", stats["hero_parry"],
					" block=", stats["hero_block"], " auto_engage=", auto_engage_count,
					" bandages=", bandages, " sfx=", sfx_played)
				print("SFX_EVENTS ", JSON.stringify(sfx_event_log))
				get_tree().quit()

# ---------- v0.7 演示录像序列: 对峙走位5s -> 切落惯性收招 -> 格挡反击 ----------
var demo07_step := 0
var demo07_t := 0.0
func demo07_update(delta: float) -> void:
	demo07_t += delta
	match demo07_step:
		0:
			if demo07_t > 0.5:
				unlock_audio()
				hero_prof = 1
				enemy_prof = 1
				stance = "防反"
				switch_weapon("katana")
				hero_e["hp"] = hero_e["maxhp"]
				entities[1]["hp"] = entities[1]["maxhp"]
				cmd_move(Vector3(0.4, 0, 1.0))
				demo07_step = 1
				demo07_t = 0.0
		1:
			if hero_e["state"] == "idle" or demo07_t > 6.0:
				cmd_attack(entities[1])
				demo07_step = 2
				demo07_t = 0.0
		2: # 对峙立回 5 秒: 压住出手, 只走位试探绕圈
			hero_e["cool"] = maxf(float(hero_e["cool"]), 0.6)
			entities[1]["cool"] = maxf(float(entities[1]["cool"]), 0.6)
			if demo07_t > 5.0:
				stance = "进攻"
				force_move_name = "切落"
				hero_e["cool"] = 0.0
				entities[1]["cool"] = 2.2
				demo_attack_mark = int(stats["hero_attacks"])
				demo07_step = 3
				demo07_t = 0.0
		3: # 切落全程 + 余势收招
			if int(stats["hero_attacks"]) > demo_attack_mark and hero_e["act"].is_empty() and demo07_t > 2.6:
				stance = "防反"
				hero_e["cool"] = 3.0
				entities[1]["cool"] = 0.0
				demo07_step = 4
				demo07_t = 0.0
			elif demo07_t > 7.0:
				demo07_step = 4
				demo07_t = 0.0
		4: # 等格挡/招架后反击
			if float(hero_e.get("counter_t", 0.0)) > 0.0:
				hero_e["cool"] = 0.0
			if int(stats["counters"]) > 0 and hero_e["act"].is_empty() and demo07_t > 2.0:
				demo07_step = 5
				demo07_t = 0.0
			elif demo07_t > 5.0:
				demo07_step = 5
				demo07_t = 0.0
		5:
			if demo07_t > 1.2:
				print("DEMO07_DONE hp=", hero_e["hp"], " claw_hp=", entities[1]["hp"],
					" attacks=", stats["hero_attacks"], " parry=", stats["hero_parry"],
					" block=", stats["hero_block"], " counters=", stats["counters"],
					" sfx=", sfx_played)
				print("SFX_EVENTS ", JSON.stringify(sfx_event_log))
				get_tree().quit()


func _process(delta: float) -> void:
	# v0.10 低帧子步进: 单步<=0.05防穿墙/越路径点振荡, 游戏速度不随帧率变慢
	delta = minf(delta, 0.30)
	_adaptive_quality(get_process_delta_time())
	update_neon_flicker()
	# 顿帧: 真实毫秒计时, 期间 time_scale 压到基准 0.08 (旷野)
	if hitstop_until_msec > 0 and Time.get_ticks_msec() < hitstop_until_msec:
		Engine.time_scale = base_time_scale * 0.08
	else:
		hitstop_until_msec = 0
		Engine.time_scale = base_time_scale
	game_t += delta
	if demo07:
		demo07_update(delta)
	if demo08:
		demo08_update(delta)
	elif demo:
		demo_update(delta)
	if weapon_test:
		weapon_test_update(delta)
	if v05_test:
		v05_test_update(delta)
	if v06_test:
		v06_test_update(delta)
	if v07_test:
		v07_test_update(delta)
	if v08_test:
		v08_test_update(delta)
	if v09_test:
		v09_test_update(delta)
	if v10_test:
		v10_test_update(delta)
	if demo09:
		demo09_update(delta)
	if demo10:
		demo10_update(delta)
	if demo3v3:
		demo3v3_update(delta)
	var sub_n := clampi(int(ceil(delta / 0.05)), 1, 6)
	var sub_d := delta / float(sub_n)
	for _sub in range(sub_n):
		for e in entities:
			update_entity(e, sub_d)
		separate_bodies()
		for n in npcs:
			update_npc(n, sub_d)
	update_floaters(delta)
	# v0.7 遮挡淡化 + 灯光剔除 + 到店自动开菜单
	update_occluders(delta)
	light_cull_t -= delta
	if light_cull_t <= 0.0:
		light_cull_t = 0.4
		update_light_culling()
	if pending_interact != "" and shop_open_id == "":
		for ip in interact_points:
			if ip["id"] == pending_interact:
				var hp2: Vector3 = (hero_e["rig"] as Rig).position
				if hp2.distance_to(ip["pos"]) < 1.8: # v0.9 真走到店前才开菜单
					open_shop(ip["id"])
				elif hero_e["state"] == "idle":
					pending_interact = ""
	# v0.9 出口提示: 走到街口边缘小字提示, 不空气墙封死, 可原路返回
	exit_hint_cd = maxf(0.0, exit_hint_cd - delta)
	if exit_hint_cd <= 0.0:
		for ex in EXIT_POINTS:
			if (hero_e["rig"] as Rig).position.distance_to(ex) < 1.6:
				log_msg("街口外是下一街区（未开放），可以原路返回")
				exit_hint_cd = 6.0
	# 火花
	for i in range(sparks.size() - 1, -1, -1):
		var s: Dictionary = sparks[i]
		s["t"] = float(s["t"]) + delta
		var node: MeshInstance3D = s["node"]
		s["vel"] = (s["vel"] as Vector3) + Vector3(0, -6.5, 0) * delta
		node.position += (s["vel"] as Vector3) * delta
		node.look_at(node.position + (s["vel"] as Vector3), Vector3.UP)
		if float(s["t"]) > 0.45:
			node.queue_free()
			sparks.remove_at(i)
	# 包扎环显隐
	if bandage_ring and hero_e["state"] != "bandage":
		bandage_ring.visible = false
		bandage_lab.visible = false
	# 光圈+镜头跟随
	var hp3: Vector3 = (hero_e["rig"] as Rig).position
	hero_ring.position = hp3 + Vector3(0, 0.04, 0)
	var want := Vector3(clampf(hp3.x, -31.0, 31.0), 0.6, clampf(hp3.z, -19.0, 19.0)) + cam_pan
	if shot_mode == "":
		cam_target = cam_target.lerp(want, clampf(delta * 3.2, 0, 1))
	set_camera(cam_target, cam_ortho)
	refresh_hud()
	# 录像帧捕获
	if capture_dir != "":
		capture_acc += delta
		var cap_step := 0.033 if (demo09 or demo10 or demo3v3) else 0.05
		if capture_acc >= cap_step:
			var img := get_viewport().get_texture().get_image()
			# 低帧时补重复帧保持录像时序=游戏时序 (不加速播放); JPG+文件复制省IO
			var dup := mini(int(capture_acc / cap_step), 12)
			capture_acc -= cap_step * dup
			var first_path := "%s/frame_%04d.jpg" % [capture_dir, capture_idx]
			img.save_jpg(first_path, 0.82)
			capture_idx += 1
			for _d in range(dup - 1):
				DirAccess.copy_absolute(first_path, "%s/frame_%04d.jpg" % [capture_dir, capture_idx])
				capture_idx += 1


# ---------- v0.9 验收: 真实点击输入六处往返 + 双出口 ----------
# 点击经 Input.parse_input_event 注入鼠标按下/抬起, 走 _unhandled_input ->
# handle_click -> try_interact_at/cmd_move 与玩家点按同一路径。
# 禁预设途经点/传送到达/直接开菜单: 到达只靠寻路行走; 店铺菜单由
# pending_interact 到店自动打开 (玩家同款), 测试仅在到达后关菜单继续下一条。
const V09_CLINIC := Vector3(6.6, 0, -3.2)
const V09_ROUTES := [
	["weapon", "武器店", Vector3(-17.6, 0, -8.9)],
	["pawn", "當舖", Vector3(-12.6, 0, -8.9)],
	["hotel", "旅館", Vector3(12.9, 0, -9.1)],
	["bar", "酒吧", Vector3(18.3, 0, -7.55)],
	["cyber", "義體維修", Vector3(18.2, 0, -0.75)],
	["ruins", "废墟院落", Vector3(-17.8, 0, 6.4)],
	["exit_w", "西街口出口", Vector3(-23.6, 0, 8.85)],
	["exit_e", "东街口出口", Vector3(24.6, 0, 8.85)],
]

func _v09_click_world(world: Vector3, click_h := 0.0) -> Vector2:
	# 玩家视角: 先把镜头平移到目标附近 (等同拖动平移), 再点屏幕坐标
	cam_pan = Vector3(world.x, 0, world.z) - Vector3(
		clampf((hero_e["rig"] as Rig).position.x, -31.0, 31.0), 0,
		clampf((hero_e["rig"] as Rig).position.z, -19.0, 19.0))
	cam_target = Vector3(world.x, 0.6, world.z)
	# 把目标投影到屏幕中上部 (640,300), 避开底部按钮区, 等同玩家平移镜头后点按
	for _it in range(3):
		set_camera(cam_target, cam_ortho)
		var cur := cam.unproject_position(world + Vector3(0, click_h, 0))
		var err := cur - Vector2(640, 300)
		if err.length() < 2.0:
			break
		var mpp := cam_ortho / 720.0 # 米/像素 (正交竖直范围=ortho)
		cam_target += cam.global_transform.basis.x * err.x * mpp \
			- cam.global_transform.basis.y * err.y * mpp
		cam_target.y = 0.6
	set_camera(cam_target, cam_ortho)
	var sp := cam.unproject_position(world + Vector3(0, click_h, 0))
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = sp
	get_viewport().push_input(press, true) # local coords: 与 unproject 同坐标系
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = sp
	get_viewport().push_input(release, true)
	return sp

func _v09_park_enemies() -> void:
	for i in range(1, entities.size()):
		var e: Dictionary = entities[i]
		(e["rig"] as Rig).position = Vector3(22.5, 0, -8.8 + i * 1.5)
		e["home"] = (e["rig"] as Rig).position
		e["aggro"] = false
		e["state"] = "idle"
		e["act"] = {}
		e["hp"] = e["maxhp"]
		e["dead"] = false

func v09_test_update(delta: float) -> void:
	v09_t += delta
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	match v09_step:
		0:
			if v09_t > 0.4:
				base_time_scale = 5.0
				Engine.time_scale = 5.0
				unlock_audio()
				_v09_park_enemies()
				hero_e["hp"] = 999.0
				v09_log.append("nav cells=%d walkable=%d obstacles=%d" % [
					nav_stats["cells"], nav_stats["walkable"],
					OBSTACLES.size() + obstacles.size()])
				v09_route_i = 0
				v09_step = 1
				v09_t = 0.0
		1: # 从诊所门口单次点击目的地
			var route: Array = V09_ROUTES[v09_route_i]
			var dest: Vector3 = route[2]
			var sp := _v09_click_world(dest, 1.2 if route[0] in ["weapon", "pawn", "hotel", "bar", "cyber"] else 0.0)
			v09_mark = {"t0": game_t, "from": hp, "dest": dest,
				"path_pts": (hero_e.get("path", []) as Array).size(),
				"state": hero_e["state"], "pending": pending_interact}
			v09_log.append("route %s click_screen=(%.0f,%.0f) from=(%.1f,%.1f) dest=(%.1f,%.1f) path_pts=%d state=%s pending=%s" % [
				route[0], sp.x, sp.y, hp.x, hp.z, dest.x, dest.z,
				v09_mark["path_pts"], v09_mark["state"], v09_mark["pending"]])
			v09_step = 2
			v09_t = 0.0
		2: # 等待自动到达 (店铺: 到店自动开菜单; 地面点: 进入半径停稳)
			var route2: Array = V09_ROUTES[v09_route_i]
			var dest2: Vector3 = route2[2]
			var is_shop: bool = route2[0] in ["weapon", "pawn", "hotel", "bar", "cyber"]
			var arrived := false
			if is_shop:
				arrived = shop_open_id == route2[0]
			else:
				arrived = hp.distance_to(dest2) < 1.1 and hero_e["state"] == "idle"
			if arrived or v09_t > 40.0:
				var ok: bool = arrived and hp.distance_to(dest2) < 3.0
				v09_log.append("route %s %s end=(%.1f,%.1f) dist=%.2f time=%.1fs shop_open=%s" % [
					route2[0], "PASS" if ok else "FAIL", hp.x, hp.z,
					hp.distance_to(dest2), game_t - float(v09_mark["t0"]), shop_open_id])
				if shop_open_id != "":
					close_shop() # 到达后关菜单 (等同玩家点关闭), 不参与到达
				pending_interact = ""
				v09_step = 3
				v09_t = 0.0
		3: # 单次点击返回诊所门口
			var sp2 := _v09_click_world(V09_CLINIC)
			v09_mark = {"t0": game_t,
				"path_pts": (hero_e.get("path", []) as Array).size()}
			v09_log.append("return %s click_screen=(%.0f,%.0f) from=(%.1f,%.1f) path_pts=%d" % [
				V09_ROUTES[v09_route_i][0], sp2.x, sp2.y, hp.x, hp.z, v09_mark["path_pts"]])
			v09_step = 4
			v09_t = 0.0
		4:
			var arrived2: bool = hp.distance_to(V09_CLINIC) < 1.1 and hero_e["state"] == "idle"
			if arrived2 or v09_t > 40.0:
				v09_log.append("return %s %s end=(%.1f,%.1f) dist=%.2f time=%.1fs" % [
					V09_ROUTES[v09_route_i][0], "PASS" if arrived2 else "FAIL",
					hp.x, hp.z, hp.distance_to(V09_CLINIC),
					game_t - float(v09_mark["t0"])])
				v09_route_i += 1
				if v09_route_i >= V09_ROUTES.size():
					v09_step = 5
				else:
					v09_step = 1
				v09_t = 0.0
		5:
			v09_log.append("nav queries=%d max_ms=%.2f last_ms=%.2f" % [
				nav_stats["queries"], nav_stats["max_ms"], nav_stats["last_ms"]])
			print("V09_TEST_DONE ", " | ".join(v09_log))
			get_tree().quit()

# ---------- v0.9 长路线录像: 诊所 -> 废墟院落 -> 返回 (真实点击) ----------
func demo09_update(delta: float) -> void:
	demo09_t += delta
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	match demo09_step:
		0:
			if demo09_t > 0.5:
				unlock_audio()
				_v09_park_enemies()
				hero_e["hp"] = 999.0
				cam_pan = Vector3.ZERO
				_v09_click_world(Vector3(-17.8, 0, 6.4))
				cam_pan = Vector3.ZERO # 录像镜头跟随主角
				demo09_step = 1
				demo09_t = 0.0
		1:
			if (hp.distance_to(Vector3(-17.8, 0, 6.4)) < 1.1 and hero_e["state"] == "idle") or demo09_t > 45.0:
				print("DEMO09_ARRIVED_RUINS pos=", hp, " t=", demo09_t)
				_v09_click_world(V09_CLINIC)
				cam_pan = Vector3.ZERO
				demo09_step = 2
				demo09_t = 0.0
		2:
			if (hp.distance_to(V09_CLINIC) < 1.1 and hero_e["state"] == "idle") or demo09_t > 45.0:
				print("DEMO09_DONE pos=", hp, " t=", demo09_t,
					" nav_queries=", nav_stats["queries"], " max_ms=", nav_stats["max_ms"])
				get_tree().quit()

# ---------- v0.10 验收: 环路真实点击 + 触摸注入 + 3对3 ----------
const V10_RING := [
	["clinic", Vector3(8.4, 0, 0.0)],
	["w-branch", Vector3(-15.0, 0, 0.0)],
	["w-main", Vector3(-31.5, 0, -8.0)],
	["nw", Vector3(-31.5, 0, -19.0)],
	["n-main1", Vector3(-15.0, 0, -19.0)],
	["n-main2", Vector3(0.0, 0, -19.0)],
	["n-main3", Vector3(15.0, 0, -19.0)],
	["ne", Vector3(31.5, 0, -19.0)],
	["e-main1", Vector3(31.5, 0, -8.0)],
	["e-main2", Vector3(31.5, 0, 8.0)],
	["se", Vector3(31.5, 0, 19.0)],
	["s-main1", Vector3(15.0, 0, 19.0)],
	["s-main2", Vector3(0.0, 0, 19.0)],
	["s-main3", Vector3(-15.0, 0, 19.0)],
	["sw", Vector3(-31.5, 0, 19.0)],
	["w-main2", Vector3(-31.5, 0, 8.0)],
	["ruins", Vector3(-22.5, 0, 8.5)],
	["w-branch2", Vector3(-15.0, 0, 0.0)],
	["clinic2", Vector3(8.4, 0, 0.0)],
]

func _park_all_foes() -> void:
	for e in entities:
		if e["kind"] == "hero":
			continue
		e["parked"] = true
		(e["rig"] as Rig).visible = false
		(e["label"] as Label3D).visible = false
		(e["bar"] as Label3D).visible = false
		e["aggro"] = false
		e["state"] = "idle"
		e["act"] = {}

func _touch_event(idx: int, pos: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = idx
	ev.position = pos
	ev.pressed = pressed
	get_viewport().push_input(ev, true)

func _drag_event(idx: int, pos: Vector2, rel: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = idx
	ev.position = pos
	ev.relative = rel
	get_viewport().push_input(ev, true)

## 触摸验收: 单指拖动平移量/方向、双指捏合缩放比+锚点、松一指不跳、误触0
func _v10_touch_test() -> Array:
	var out: Array = []
	reset_camera()
	cam_target = Vector3(0, 0.6, 0)
	set_camera(cam_target, cam_ortho)
	var hero_dest_before: Vector3 = hero_e.get("dest", Vector3.ZERO)
	var hero_state_before: String = hero_e["state"]
	# 单指拖动: (640,360)->(760,430) 右下拖, 场景应跟手右下 = 镜头向左上
	var pan0 := cam_pan
	_touch_event(0, Vector2(640, 360), true)
	for i in range(1, 7):
		_drag_event(0, Vector2(640 + i * 20, 360 + i * 12), Vector2(20, 12))
	var pan1 := cam_pan
	_touch_event(0, Vector2(760, 432), false)
	var pan_delta := pan1 - pan0
	# 右移分量: cam_pan 沿 -right; 下移: 沿 +up_ground. 投影校验符号
	var right := Vector3(0.707, 0, -0.707)
	var up_g := Vector3(-0.707, 0, -0.707)
	var pan_ok: bool = pan_delta.dot(-right) > 0.3 and pan_delta.dot(up_g) > 0.15
	out.append("touch_pan delta=(%.2f,%.2f) follow=%s" % [pan_delta.x, pan_delta.z, "PASS" if pan_ok else "FAIL"])
	# 松手不回弹: 等一帧后 pan 不变 (此处同步检查状态机已复位)
	out.append("touch_release mode=%s pan_kept=%s" % [touch_mode, "PASS" if cam_pan.distance_to(pan1) < 0.01 else "FAIL"])
	# 双指捏合放大: 两指 (560,360)(720,360) -> (480,360)(800,360), 间距160->320 期望zoom x2(封顶1.8)
	reset_camera()
	cam_target = Vector3(0, 0.6, 0)
	set_camera(cam_target, cam_ortho)
	var anchor_before := ground_at_screen(Vector2(640, 360))
	_touch_event(0, Vector2(560, 360), true)
	_touch_event(1, Vector2(720, 360), true)
	for i in range(1, 6):
		var spread := i * 16.0
		_drag_event(0, Vector2(560 - spread, 360), Vector2(-16, 0))
		_drag_event(1, Vector2(720 + spread, 360), Vector2(16, 0))
	var zoom_after := cam_zoom
	set_camera(cam_target, cam_ortho)
	var anchor_after := ground_at_screen(Vector2(640, 360))
	var anchor_err := anchor_before.distance_to(anchor_after)
	out.append("touch_pinch zoom=%.2f anchor_err=%.2fm %s" % [zoom_after, anchor_err,
		"PASS" if zoom_after > 1.65 and anchor_err < 0.6 else "FAIL"])
	# 松开一指后剩余手指拖动不跳变
	var pan_before_release := cam_pan
	var zoom_before_release := cam_zoom
	_touch_event(1, Vector2(800, 360), false)
	_drag_event(0, Vector2(420, 420), Vector2(-60, 60))
	_touch_event(0, Vector2(420, 420), false)
	var jump := cam_pan.distance_to(pan_before_release) + absf(cam_zoom - zoom_before_release)
	out.append("touch_pinch_release jump=%.3f %s" % [jump, "PASS" if jump < 0.05 else "FAIL"])
	# 误触: 平移/捏合全程主角指令不变
	var mis: bool = hero_e["state"] == hero_state_before and (hero_e.get("dest", Vector3.ZERO) as Vector3).distance_to(hero_dest_before) < 0.01
	out.append("touch_misinput=%s" % ("0 PASS" if mis else "FAIL"))
	reset_camera()
	return out

func v10_test_update(delta: float) -> void:
	v10_t += delta
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	match v10_step:
		0:
			if v10_t > 0.4:
				unlock_audio()
				_park_all_foes()
				hero_e["hp"] = 999.0
				v10_log.append("nav cells=%d walkable=%d obstacles=%d occluders=%d" % [
					nav_stats["cells"], nav_stats["walkable"],
					OBSTACLES.size() + obstacles.size(), occluders.size()])
				for line in _v10_touch_test():
					v10_log.append(line)
				base_time_scale = 3.0
				Engine.time_scale = 3.0
				v10_leg = 1
				v10_step = 1
				v10_t = 0.0
		1:
			var dest: Vector3 = V10_RING[v10_leg][1]
			_v09_click_world(dest)
			cam_pan = Vector3.ZERO
			v10_mark = {"t0": game_t, "path_pts": (hero_e.get("path", []) as Array).size()}
			v10_log.append("leg %s click dest=(%.1f,%.1f) path_pts=%d" % [
				V10_RING[v10_leg][0], dest.x, dest.z, v10_mark["path_pts"]])
			v10_step = 2
			v10_t = 0.0
		2:
			var dest2: Vector3 = V10_RING[v10_leg][1]
			var arrived: bool = hp.distance_to(dest2) < 1.4 and hero_e["state"] == "idle"
			if not arrived and hero_e["state"] == "idle" and v10_t > 1.0:
				_v09_click_world(dest2)
				cam_pan = Vector3.ZERO
			if arrived or v10_t > 45.0:
				v10_log.append("leg %s %s end=(%.1f,%.1f) dist=%.2f time=%.1fs" % [
					V10_RING[v10_leg][0], "PASS" if arrived else "FAIL", hp.x, hp.z,
					hp.distance_to(dest2), game_t - float(v10_mark["t0"])])
				v10_leg += 1
				v10_step = 3 if v10_leg >= V10_RING.size() else 1
				v10_t = 0.0
		3:
			# 3对3: 开打25秒(游戏时)统计攻击/位移/卡死, 再点地面撤退
			base_time_scale = 2.5
			Engine.time_scale = 2.5
			start_3v3()
			for e in entities:
				e["hp"] = 999.0
				e["maxhp"] = 999.0
				v10_mark[e["name"]] = (e["rig"] as Rig).position
			v10_mark["attacks0"] = int(stats["hero_attacks"]) + int(stats["enemy_attacks"])
			v10_step = 4
			v10_t = 0.0
		4:
			if v10_t > 25.0:
				var moved_min := 999.0
				for e in entities:
					var d0: Vector3 = v10_mark.get(e["name"], Vector3.ZERO)
					moved_min = minf(moved_min, (e["rig"] as Rig).position.distance_to(d0))
				var attacks := int(stats["hero_attacks"]) + int(stats["enemy_attacks"]) - int(v10_mark["attacks0"])
				v10_log.append("3v3 fight attacks=%d min_moved=%.1fm min_pair=%.2f %s" % [
					attacks, moved_min, min_pair_dist,
					"PASS" if attacks >= 6 and moved_min > 1.0 else "FAIL"])
				_v09_click_world(Vector3(-22.5, 0, 8.5)) # 点废墟院落撤退
				cam_pan = Vector3.ZERO
				v10_step = 5
				v10_t = 0.0
		5:
			if hero_e["state"] in ["idle", "combat"] and hp.distance_to(Vector3(-22.5, 0, 8.5)) > 3.0:
				_v09_click_world(Vector3(-22.5, 0, 8.5))
				cam_pan = Vector3.ZERO
			if v10_t > 20.0:
				var allies_near := 0
				for e in entities:
					if int(e.get("team", 1)) == 0 and e["kind"] != "hero" and not e["dead"]:
						if (e["rig"] as Rig).position.distance_to(hp) < 9.0:
							allies_near += 1
				v10_log.append("3v3 retreat hero=(%.1f,%.1f) allies_near=%d %s" % [
					hp.x, hp.z, allies_near,
					"PASS" if hp.x < -14.0 and allies_near >= 1 else "FAIL"])
				v10_log.append("nav queries=%d max_ms=%.2f batch=%s" % [
					nav_stats["queries"], nav_stats["max_ms"], str(batch_stats)])
				print("V10_TEST_DONE ", " | ".join(v10_log))
				get_tree().quit()

## v0.10 环路录像: 触摸平移/捏合演示 -> 回正 -> 真实点击绕环一圈 (正常镜头跟随)
func demo10_update(delta: float) -> void:
	demo10_t += delta
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	match demo10_step:
		0:
			if demo10_t > 0.5:
				unlock_audio()
				_park_all_foes()
				hero_e["hp"] = 999.0
				base_time_scale = 2.0
				Engine.time_scale = 2.0
				demo10_step = 1
				demo10_t = 0.0
		1: # 单指拖动平移演示 (注入触摸事件, 与真机同一路径)
			var k := clampf(demo10_t / 1.6, 0.0, 1.0)
			if demo10_t <= delta * 1.5:
				_touch_event(0, Vector2(640, 360), true)
			_drag_event(0, Vector2(640 + 220.0 * k, 360 + 90.0 * k), Vector2(220.0 * delta / 1.6, 90.0 * delta / 1.6))
			if k >= 1.0:
				_touch_event(0, Vector2(860, 450), false)
				demo10_step = 2
				demo10_t = 0.0
		2: # 双指捏合放大演示
			var k2 := clampf(demo10_t / 1.6, 0.0, 1.0)
			if demo10_t <= delta * 1.5:
				_touch_event(0, Vector2(560, 360), true)
				_touch_event(1, Vector2(720, 360), true)
			var spread := 85.0 * k2
			_drag_event(0, Vector2(560 - spread, 360), Vector2(-85.0 * delta / 1.6, 0))
			_drag_event(1, Vector2(720 + spread, 360), Vector2(85.0 * delta / 1.6, 0))
			if k2 >= 1.0:
				_touch_event(1, Vector2(805, 360), false)
				_touch_event(0, Vector2(475, 360), false)
				demo10_step = 3
				demo10_t = 0.0
		3:
			if demo10_t > 0.8:
				reset_camera()
				v10_leg = 1
				demo10_step = 4
				demo10_t = 0.0
		4:
			var dest: Vector3 = V10_RING[v10_leg][1]
			_v09_click_world(dest)
			cam_pan = Vector3.ZERO
			print("DEMO10_LEG ", V10_RING[v10_leg][0], " dest=", dest)
			demo10_step = 5
			demo10_t = 0.0
		5:
			var dest2: Vector3 = V10_RING[v10_leg][1]
			if hero_e["state"] == "idle" and hp.distance_to(dest2) >= 1.4 and demo10_t > 1.0:
				_v09_click_world(dest2)
				cam_pan = Vector3.ZERO
			if (hp.distance_to(dest2) < 1.4 and hero_e["state"] == "idle") or demo10_t > 40.0:
				print("DEMO10_ARRIVED ", V10_RING[v10_leg][0], " pos=", hp, " t=", demo10_t)
				v10_leg += 1
				if v10_leg >= V10_RING.size():
					print("DEMO10_DONE nav_queries=", nav_stats["queries"], " max_ms=", nav_stats["max_ms"])
					get_tree().quit()
				else:
					demo10_step = 4
					demo10_t = 0.0

## v0.10 3对3录像: 列阵开打 -> 绕侧追击 -> 点地面撤退废墟
func demo3v3_update(delta: float) -> void:
	demo3v3_t += delta
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	match demo3v3_step:
		0:
			if demo3v3_t > 0.5:
				unlock_audio()
				base_time_scale = 1.0
				Engine.time_scale = 1.0
				start_3v3()
				demo3v3_step = 1
				demo3v3_t = 0.0
		1:
			if demo3v3_t > 22.0:
				_v09_click_world(Vector3(-22.5, 0, 8.5))
				cam_pan = Vector3.ZERO
				print("DEMO3V3_RETREAT hero=", hp)
				demo3v3_step = 2
				demo3v3_t = 0.0
		2:
			if hero_e["state"] in ["idle", "combat"] and hp.distance_to(Vector3(-22.5, 0, 8.5)) > 3.0:
				_v09_click_world(Vector3(-22.5, 0, 8.5))
				cam_pan = Vector3.ZERO
			if demo3v3_t > 18.0 or (hp.distance_to(Vector3(-22.5, 0, 8.5)) < 2.0 and hero_e["state"] == "idle"):
				print("DEMO3V3_DONE hero=", hp, " t=", demo3v3_t)
				get_tree().quit()
