extends Node3D
## 《夜市断刃》v0.11-3d 美术恢复(19张夜市素材接入v0.10灰盒) / v0.10-3d 灰盒: 70x45m宽街重布(主街7m/支路4.5-5m/三处10m+空地/全前景淡化/3对3) / v0.9寻路环路双出口 / v0.8包扎骨骼格挡仇恨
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
var neon_signs: Array = [] # P4-A 全部霓虹招牌 {text,labels,mats,flicker,seed} 关门/白天调暗
var sky_mat_ref: ProceduralSkyMaterial # P4-A 日夜天空渐变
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
const DialogueManager := preload("res://scripts/dialogue_manager.gd")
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
var spot_lights: Array = [] # 路灯锥光, 独立剔除池
var lamp_cones: Array = [] # 路灯可见体积光锥 {mesh,mat} 随spot剔除池开关
var light_cull_t := 0.0
var batch_stats := {}
var nm_mat_cache := {} # v0.11 夜市素材共享材质 (同材质合批)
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
var democourt := false
var democourt_step := 0
var democourt_t := 0.0
var gap_test := false
var pose_test := false
var demofix5 := false
var gap_step := 0
var gap_t := 0.0
var gap_entered := false
var gap_min_z := 99.0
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
var demoguard := false
var demowalk := false
var demodeath := false
var demodeath_step := 0
var demodeath_t := 0.0
var death_test := false
var retarget_test := false
var exit_test := false
var exit_step := 0
var exit_t := 0.0
var exit_i := 0
var exit_log: Array = []
var exit_mark := {}
var switch_test := false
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
		m.albedo_texture = load(("res://assets/" + tex) if "/" in tex else ("res://assets/tex/" + tex)) as Texture2D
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

## v0.11 夜市素材材质: sRGB贴图+mipmap(导入设置), 适度自发光保夜景可读,
## 共享缓存供静态合批; 贴花用Alpha Scissor, 微偏移防闪烁, 无碰撞不阻寻路。
func nm_mat(path: String, tint := Color(0.84, 0.84, 0.84), emis_e := 0.0,
		emis_tint := Color.WHITE, alpha := 1.0, decal := false, uv := Vector2.ONE) -> StandardMaterial3D:
	var key := "%s|%.2f,%.2f,%.2f,%.2f|%.2f|%.2f,%.2f,%.2f|%s|%.2f,%.2f" % [
		path, tint.r, tint.g, tint.b, alpha, emis_e, emis_tint.r, emis_tint.g, emis_tint.b,
		str(decal), uv.x, uv.y]
	if nm_mat_cache.has(key):
		return nm_mat_cache[key]
	var tex := load("res://assets/nightmarket/" + path) as Texture2D
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = Color(tint.r, tint.g, tint.b, alpha)
	m.roughness = 0.88
	m.metallic = 0.0
	m.uv1_scale = Vector3(uv.x, uv.y, 1.0)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emis_e > 0.0:
		m.emission_enabled = true
		m.emission = emis_tint
		m.emission_texture = tex
		m.emission_energy_multiplier = emis_e
	if decal:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.08
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
		# 井盖/黄线闪烁根修(Hao): 贴花按类型分渲染层, 与 nm_ground
		# 高度分层一致(裂缝<黄线<井盖), 重叠处排序恒定不翻转
		m.render_priority = 3 if "manhole" in path else (2 if "yellow" in path else 1)
	elif alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.render_priority = 2 if "asphalt_manhole" in path else 1
	nm_mat_cache[key] = m
	return m

func nm_panel(parent: Node, pos: Vector3, size: Vector2, path: String,
		tint := Color(0.84, 0.84, 0.84), emis_e := 0.0, rot := Vector3.ZERO,
		emis_tint := Color.WHITE, alpha := 1.0) -> MeshInstance3D:
	# Hao: 贴图融入建筑, 不做整张发光贴纸。统一夜色: 压暗+去饱和+暖灰,
	# 自发光降到四成不高于周边墙面; 橱窗类加凹进暗框+窗框竖杆+半透明玻璃,
	# 海报/破墙类加边缘压暗底衬过渡。招牌底板(signs/)只轻压暗不加框。
	var is_sign := path.begins_with("signs/") or "sign_sheet" in path
	var is_window := not is_sign and not ("poster" in path or "ruin" in path or "plaster" in path)
	var lum := tint.r * 0.35 + tint.g * 0.45 + tint.b * 0.20
	var desat := Color(lerpf(tint.r, lum, 0.38), lerpf(tint.g, lum, 0.38), lerpf(tint.b, lum, 0.38))
	var k := 0.82 if is_sign else (0.62 if is_window else 0.55)
	var night := Color(desat.r * k * 1.04, desat.g * k * 0.97, desat.b * k * 0.90)
	var emis2 := emis_e * (0.75 if is_sign else 0.40)
	if is_sign:
		return quad(parent, pos, size, nm_mat(path, night, emis2, emis_tint, alpha), rot)
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation = rot
	parent.add_child(holder)
	var frame_m := M(Color("#23201c"), 0.82, 0.15)
	var dark_m := M(Color("#14120f"), 0.95)
	# 凹进底衬: 比贴图大一圈的暗面, 边缘压暗过渡不露生硬切边
	box(holder, Vector3(0, 0, -0.035), Vector3(size.x + 0.22, size.y + 0.22, 0.05), dark_m, Vector3.ZERO, false)
	var panel := quad(holder, Vector3(0, 0, 0), size, nm_mat(path, night, emis2, emis_tint, alpha))
	if is_window:
		var fw := 0.09
		box(holder, Vector3(0, size.y * 0.5 + fw * 0.5, 0.025), Vector3(size.x + fw * 2.0, fw, 0.07), frame_m, Vector3.ZERO, false)
		box(holder, Vector3(0, -size.y * 0.5 - fw * 0.5, 0.025), Vector3(size.x + fw * 2.0, fw, 0.07), frame_m, Vector3.ZERO, false)
		box(holder, Vector3(-size.x * 0.5 - fw * 0.5, 0, 0.025), Vector3(fw, size.y, 0.07), frame_m, Vector3.ZERO, false)
		box(holder, Vector3(size.x * 0.5 + fw * 0.5, 0, 0.025), Vector3(fw, size.y, 0.07), frame_m, Vector3.ZERO, false)
		for mx in [-size.x * 0.18, size.x * 0.18]:
			box(holder, Vector3(mx, 0, 0.03), Vector3(0.055, size.y, 0.05), frame_m, Vector3.ZERO, false)
		box(holder, Vector3(0, size.y * 0.22, 0.03), Vector3(size.x, 0.05, 0.05), frame_m, Vector3.ZERO, false)
		# 半透明脏玻璃反光层
		var glass_m := M(Color(0.62, 0.74, 0.78), 0.16, 0.35, Color(0, 0, 0), 0.0, "", Vector2.ONE, 0.13)
		glass_m.render_priority = 3
		quad(holder, Vector3(0, 0, 0.055), size, glass_m)
	return panel

func nm_decal(parent: Node, pos: Vector3, size: Vector2, name: String,
		rot := Vector3.ZERO, tint := Color(0.86, 0.86, 0.86), alpha := 1.0) -> MeshInstance3D:
	return quad(parent, pos, size, nm_mat("decals/" + name, tint, 0.0, Color.WHITE, alpha, true), rot)

## 地面贴图/贴花: rot_z控制贴图竖轴在地面的朝向 (0=南北, -PI/2=东西)
func nm_ground(parent: Node, pos: Vector3, size: Vector2, path: String, rot_z := 0.0,
		tint := Color(0.82, 0.82, 0.82), alpha := 1.0, decal := false, emis_e := 0.0) -> MeshInstance3D:
	# 地面层级分层(井盖/黄线闪烁根修 Hao): 旧版全部贴花压到同一
	# y=0.09平面, 井盖/黄线/裂缝重叠处z-fighting闪烁。现按类型分层
	# 间隔1cm: 湿沥青顶0.02 < 破沥青补丁0.06 < 井盖沥青0.07 <
	# 裂缝0.085 < 黄标线0.095 < 井盖贴花0.105 < 光池0.13
	# (屋顶贴图y>0.3不受影响)
	var p := pos
	if p.y < 0.3:
		var layer := 0.09
		if "decals/manhole" in path: layer = 0.105
		elif "yellow_lane" in path: layer = 0.095
		elif "road_cracks" in path: layer = 0.085
		elif "asphalt_manhole" in path: layer = 0.07
		elif not decal: layer = 0.06
		p.y = layer
	return quad(parent, p, size, nm_mat(path, tint, emis_e, Color.WHITE, alpha, decal),
		Vector3(-PI / 2.0, 0.0, rot_z))

## 地面光池 / 湿反光: 径向渐变贴图平铺, 加色混合
func glow_flat(parent: Node, pos: Vector3, size: Vector2, c: Color, alpha: float, rot_y := 0.0) -> void:
	var m := M(c, 1.0, 0.0, Color(0, 0, 0), 0.0, "glow.png", Vector2.ONE, alpha, true, true)
	m.render_priority = 5 # 光池恒在全部贴花之后加色, 排序不随镜头翻转
	halo_mats.append({"mat": m, "base_alpha": alpha})
	var p := pos
	if p.y < 0.3:
		p.y = maxf(p.y, 0.13)
	quad(parent, p, size, m, Vector3(-PI / 2.0, 0.0, rot_y))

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

## 霓虹灯管字: 两层叠 (彩色灯管 + 同色亮芯), 加粗字体。
## v0.12fix4 Hao: 取消文字后白色投影/描边晕染 -> 删外光晕描边层,
## 亮芯不再向白插值, 字形清晰只剩彩色灯管本身。
func neon_label(parent: Node, text: String, pos: Vector3, h: float, c: Color,
		rot_y := 0.0) -> Array:
	var layers := []
	var specs := [
		# [z偏移, modulate, outline_size, outline_modulate] 描边同色不泛白
		[-0.008, Color(c.r * 1.20, c.g * 1.20, c.b * 1.20, 1.0), 10, Color(c.r, c.g, c.b, 0.95)],
		[0.0, Color(c.r * 1.45, c.g * 1.45, c.b * 1.45, 1.0), 0, Color(c.r, c.g, c.b, 1.0)],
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
		flicker := false, yaw := 0.0, tex_path := "") -> Node3D:
	h *= 1.45 # v0.12fix4 Hao: 全店霓虹招牌放大, 正常镜头方便阅读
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
	# v0.12fix4: 招牌底图自带发光字叠在灯管字后=白色投影, 不再贴底图,
	# 只留暗底板+灯管字 (tex_path 参数保留兼容调用方)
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
	# 灯管字 (字高不被底板比例压缩; 背后光晕贴片已取消, 无白色晕染)
	var labels := neon_label(g, text, Vector3(0, 0, 0.055), h, c)
	neon_signs.append({"text": text, "labels": labels, "mats": [fm],
		"flicker": flicker, "seed": float(absi(text.hash()) % 1000) / 100.0})
	if flicker:
		neon_flickers.append({"labels": labels, "mats": [fm], "seed": rng.randf() * 10.0})
	return g

## 偶发闪烁: 大部分时间稳定, 短暂掉压抖动 (老霓虹灯管)
func update_neon_flicker() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	# P4-A: 全部招牌统一调光 = 闪烁 x 白天压暗 x 关门熄灯(0.16)
	var day_dim := 1.0 - 0.52 * daylight_k
	for f in neon_signs:
		var k := day_dim
		var shop_id := str(SIGN_SHOP.get(str(f["text"]).replace("\n", ""), ""))
		if shop_id != "" and not shop_is_open(shop_id):
			k *= 0.16 # 关门招牌熄灭(留微光可辨认)
		if bool(f.get("flicker", false)):
			var cyc := fmod(t * 0.31 + float(f["seed"]), 1.0)
			if cyc > 0.945:
				k *= 0.30 + 0.70 * absf(sin(t * 67.0 + float(f["seed"])))
			elif cyc > 0.925:
				k *= 0.55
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

# 阔剑剑身放样: 沿+Y截面渐收至中央剑尖, 扁平菱形截面
# (左刃口/平整刃面/低中脊/右刃面/右刃口), 薄而锋利, 平面法线分面
func _great_blade_mesh() -> ArrayMesh:
	# [y, 半宽, 半厚] 厚度明显减薄(全厚约1.6cm vs 宽21cm), 扁平锋利
	var secs := [
		[0.04, 0.105, 0.0080], [0.20, 0.101, 0.0075], [0.55, 0.093, 0.0070],
		[0.90, 0.083, 0.0060], [1.08, 0.071, 0.0050], [1.22, 0.046, 0.0040],
		[1.36, 0.001, 0.0015],
	]
	var rings: Array = []
	for sec in secs:
		var y: float = sec[0]
		var hw: float = sec[1]
		var ht: float = sec[2]
		# 扁平菱形截面: 平整刃面(±0.58hw处) + 低中脊, 不是椭圆/圆柱截面
		rings.append([
			Vector3(-hw, y, 0), Vector3(-hw * 0.58, y, ht),
			Vector3(0, y, ht * 1.25), Vector3(hw * 0.58, y, ht),
			Vector3(hw, y, 0), Vector3(hw * 0.58, y, -ht),
			Vector3(0, y, -ht * 1.25), Vector3(-hw * 0.58, y, -ht),
		])
	# 手工平面法线(每三角独立法线): 分面硬朗, 平滑法线会把薄刃渲成圆柱
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var tris: Array = []
	for i in range(rings.size() - 1):
		for j in range(8):
			var j2 := (j + 1) % 8
			tris.append([rings[i][j], rings[i][j2], rings[i + 1][j2]])
			tris.append([rings[i][j], rings[i + 1][j2], rings[i + 1][j]])
	for j in range(1, 7):
		tris.append([rings[0][0], rings[0][j + 1], rings[0][j]])
	for tri in tris:
		var a: Vector3 = tri[0]
		var b: Vector3 = tri[1]
		var c: Vector3 = tri[2]
		var n := (b - a).cross(c - a)
		n = n.normalized() if n.length() > 0.000001 else Vector3(0, 0, 1)
		for v in [a, b, c]:
			verts.append(v)
			norms.append(n)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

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
				var tilt: float = -atan(2.0 * 0.055 * yy / (0.92 * 0.92))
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
			# 电弧长矛折叠两段 (Hao规格): 铰链在y=0.55, 日常上段折回与下段
			# 平行斜背, 临战展开合并完整长矛; fold_upper由apply_pose按draw_k驱动
			var shaft_m := M(Color("#2c2f34"), 0.45, 0.75)
			cyl(sw, Vector3(0, -0.01, 0), 0.029, 1.13, shaft_m) # 下段杆 y[-0.58,0.55]
			cyl(sw, Vector3(0, -0.30, 0), 0.028, 0.55, dark)
			cyl(sw, Vector3(0, 0.55, 0), 0.040, 0.09, M(Color("#8a6a3c"), 0.4, 0.75)) # 折叠铰链环
			var upper := Node3D.new()
			upper.position = Vector3(0, 0.55, 0)
			sw.add_child(upper)
			cyl(upper, Vector3(0, 0.46, 0), 0.029, 0.92, shaft_m) # 上段杆
			box(upper, Vector3(0, 1.07, 0), Vector3(0.055, 0.34, 0.014), steel, Vector3(0, 0, 0.05))
			box(upper, Vector3(0, 1.07, 0), Vector3(0.012, 0.40, 0.017), M(Color("#c8f4fa"), 0.2, 0.6, Color(0.35, 0.85, 1.0), 2.2))
			cyl(upper, Vector3(0, 0.87, 0), 0.045, 0.07, M(Color("#17323a"), 0.4, 0.6, Color(0.3, 0.8, 0.95), 1.4))
			sw.set_meta("fold_upper", upper)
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
			# 双手重刃阔剑 (怪猎大剑比例, 但必须是剑): 放样成型剑身——
			# 宽阔根部渐收到中央剑尖, 六边形截面(双刃口+双面剑脊隆起),
			# 不用平板盒子拼; 大十字护手+长柄双手握+圆盘配重, 判定不变
			var great_steel := M(Color("#c3ccd6"), 0.30, 0.88)
			var blade := MeshInstance3D.new()
			blade.mesh = _great_blade_mesh()
			blade.material_override = great_steel
			sw.add_child(blade)
			# 双刃口亮线: 沿两刃渐收走向, 一眼读出双刃
			var edge_m := M(Color("#ffe2b0"), 0.18, 0.85, Color(1.0, 0.62, 0.25), 0.55)
			box(sw, Vector3(-0.091, 0.60, 0), Vector3(0.007, 1.06, 0.006), edge_m, Vector3(0, 0, -0.038), false)
			box(sw, Vector3(0.091, 0.60, 0), Vector3(0.007, 1.06, 0.006), edge_m, Vector3(0, 0, 0.038), false)
			# 剑根强化段(ricasso)+剑身与护手衔接
			box(sw, Vector3(0, 0.075, 0), Vector3(0.17, 0.09, 0.020), M(Color("#7d8794"), 0.38, 0.85))
			# 大十字护手: 中块+两臂微下弯+端头
			var guard_m := M(Color("#5c4a30"), 0.45, 0.7)
			box(sw, Vector3(0, 0.015, 0), Vector3(0.13, 0.055, 0.040), guard_m)
			box(sw, Vector3(-0.145, 0.0, 0), Vector3(0.17, 0.038, 0.032), guard_m, Vector3(0, 0, 0.13))
			box(sw, Vector3(0.145, 0.0, 0), Vector3(0.17, 0.038, 0.032), guard_m, Vector3(0, 0, -0.13))
			sph(sw, Vector3(-0.225, -0.022, 0), 0.030, M(Color("#8a6a3c"), 0.45, 0.7))
			sph(sw, Vector3(0.225, -0.022, 0), 0.030, M(Color("#8a6a3c"), 0.45, 0.7))
			cyl(sw, Vector3(0, -0.20, 0), 0.027, 0.40, dark) # 长柄双手握
			for wy in [-0.09, -0.17, -0.25, -0.33]:
				cyl(sw, Vector3(0, wy, 0), 0.031, 0.018, M(Color("#7a5c34"), 0.7))
			cyl(sw, Vector3(0, -0.43, 0), 0.055, 0.05, M(Color("#8a6a3c"), 0.45, 0.7)) # 圆盘配重
			sph(sw, Vector3(0, -0.47, 0), 0.032, M(Color("#6a5636"), 0.45, 0.7))
		"single":
			# 单手直刃: 直刃细长+直护手+圆盘配重, 青色刃线 (旷野单手剑式)
			box(sw, Vector3(0, 0.42, 0), Vector3(0.045, 0.78, 0.011), steel)
			box(sw, Vector3(0, 0.88, 0), Vector3(0.030, 0.18, 0.009), steel, Vector3(0, 0, 0.06))
			box(sw, Vector3(0.020, 0.48, 0), Vector3(0.007, 0.85, 0.013), M(Color("#bfeef2"), 0.16, 0.9, Color(0.35, 0.9, 0.95), 0.9))
			box(sw, Vector3(0, 0.02, 0), Vector3(0.20, 0.028, 0.038), M(Color("#6a5636"), 0.45, 0.65))
			cyl(sw, Vector3(0, -0.09, 0), 0.020, 0.19, dark)
			cyl(sw, Vector3(0, -0.21, 0), 0.038, 0.03, M(Color("#8a6a3c"), 0.45, 0.7))
		"shield":
			# 长方形防爆盾 (Hao规格): +Y=盾面法线, X宽0.54/Z高0.80, 边框+
			# 观察窗+发光条+背面握柄; 战斗/背负同盾形, 格挡判定不变
			var shield_m := M(Color("#3d4a55"), 0.42, 0.75)
			var shield_edge := M(Color("#232d35"), 0.5, 0.7)
			box(sw, Vector3(0, 0, 0), Vector3(0.54, 0.045, 0.80), shield_m)
			box(sw, Vector3(0, 0.030, 0), Vector3(0.46, 0.018, 0.72), M(Color("#2c3842"), 0.5, 0.7), Vector3.ZERO, false)
			for ex in [-0.255, 0.255]:
				box(sw, Vector3(ex, 0.012, 0), Vector3(0.035, 0.060, 0.80), shield_edge, Vector3.ZERO, false)
			for ez in [-0.385, 0.385]:
				box(sw, Vector3(0, 0.012, ez), Vector3(0.54, 0.060, 0.035), shield_edge, Vector3.ZERO, false)
			box(sw, Vector3(0, 0.042, 0.24), Vector3(0.30, 0.014, 0.09),
				M(Color("#9fd8e2"), 0.15, 0.4, Color(0.35, 0.85, 0.95), 0.7), Vector3.ZERO, false) # 观察窗
			box(sw, Vector3(0, 0.042, -0.05), Vector3(0.40, 0.014, 0.045),
				M(Color("#59e6dc"), 0.4, 0.3, Color(0.35, 0.92, 0.90), 1.4), Vector3.ZERO, false) # 发光条
			box(sw, Vector3(0, -0.07, 0), Vector3(0.05, 0.06, 0.24), dark, Vector3.ZERO, false) # 背面握柄
			box(sw, Vector3(0, -0.055, 0.22), Vector3(0.34, 0.03, 0.05), dark, Vector3.ZERO, false) # 臂带
		"baton":
			cyl(sw, Vector3(0, 0.24, 0), 0.022, 0.55, M(Color("#2c2e33"), 0.4, 0.7))
			sph(sw, Vector3(0, 0.53, 0), 0.03, M(Color("#3d4046"), 0.4, 0.7))

# ---------- v0.12fix5 姿态审计: 逐武器逐招逐帧采样联动/穿模指标 ----------
func _seg_seg_dist(a1: Vector3, a2: Vector3, b1: Vector3, b2: Vector3) -> float:
	var best := 1e9
	for i in range(21):
		var pa := a1.lerp(a2, i / 20.0)
		for j in range(21):
			best = minf(best, pa.distance_to(b1.lerp(b2, j / 20.0)))
	return best

func pose_audit() -> void:
	var base := pose_base()
	var bb := Basis.from_euler(base["torso_rot"])
	var base_local := {}
	for kk in ["head", "sh_r", "sh_l"]:
		base_local[kk] = bb.inverse() * ((base[kk] as Vector3) - (base["torso"] as Vector3))
	var worst := {"head_dev": 0.0, "sh_dev": 0.0, "hip_dev": 0.0, "arm_seg": 0.0,
		"leg_seg": 0.0, "grip_hand": 0.0, "shaft_hand": 0.0, "weapon_torso": 9.9}
	var worst_at := {}
	var samples: Array = [] # [label, pose, weapon]
	var weapons := {"katana": katana_moves(), "spear": spear_moves(), "daggers": dagger_moves(),
		"great": great_moves(), "single": single_moves(), "shield": shield_moves(),
		"claw": enemy_moves("claw"), "spear_e": enemy_moves("spear")}
	hero_prof = 2; enemy_prof = 2
	weapons = {"katana": katana_moves(), "spear": spear_moves(), "daggers": dagger_moves(),
		"great": great_moves(), "single": single_moves(), "shield": shield_moves(),
		"claw": enemy_moves("claw"), "spear_e": enemy_moves("spear")}
	for wk in weapons.keys():
		for mv in weapons[wk]:
			for ph in ["wind", "strike"]:
				samples.append([wk + "/" + mv["name"] + "/" + ph, mv[ph], wk])
			for ks in [0.25, 0.5, 0.75]: # 打击段插值+运行时扭腰叠加
				var pp := blend_pose(mv["wind"], mv["strike"], ks)
				pp = _follow_upper(pp, Vector3(0, -0.03 * sin(ks * PI), 0.07 * ks),
					Vector3(0, lerpf(-0.28, 0.22, ks), 0))
				samples.append([wk + "/" + mv["name"] + "/mid" + str(ks), pp, wk])
	for kind in ["hero", "claw", "spear"]:
		samples.append(["guard/" + kind, pose_guard(kind), kind])
		samples.append(["parry/" + kind, pose_parry(kind), kind])
		samples.append(["hit/" + kind, pose_hit(kind), kind])
		samples.append(["brake/" + kind, pose_brake(kind, 1.0), kind])
		samples.append(["daily/" + kind, pose_daily(kind), kind])
	samples.append(["bandage", pose_bandage_at(1.4), "hero"])
	for smp in samples:
		var label: String = smp[0]
		var wk2: String = smp[2]
		var pp: Dictionary = _solve_limbs((smp[1] as Dictionary).duplicate(),
			"spear" if wk2 == "spear_e" else wk2,
			not label.begins_with("daily") and label != "bandage")
		var tb := Basis.from_euler(pp.get("torso_rot", Vector3.ZERO))
		var head_dev: float = (tb.inverse() * ((pp["head"] as Vector3) - (pp["torso"] as Vector3))
			- (base_local["head"] as Vector3)).length()
		var sh_dev := 0.0
		for kk in ["sh_r", "sh_l"]:
			sh_dev = maxf(sh_dev, (tb.inverse() * ((pp[kk] as Vector3) - (pp["torso"] as Vector3))
				- (base_local[kk] as Vector3)).length())
		var hip_dev := 0.0
		for kk in ["hip_r", "hip_l"]:
			hip_dev = maxf(hip_dev, ((pp[kk] as Vector3) - (pp["hips"] as Vector3)
				- ((base[kk] as Vector3) - (base["hips"] as Vector3))).length())
		var arm_seg := 0.0
		for pr in [["sh_r", "el_r"], ["el_r", "wr_r"], ["sh_l", "el_l"], ["el_l", "wr_l"]]:
			arm_seg = maxf(arm_seg, (pp[pr[0]] as Vector3).distance_to(pp[pr[1]]))
		var leg_seg := 0.0
		for pr in [["hip_r", "knee_r"], ["knee_r", "ank_r"], ["hip_l", "knee_l"], ["knee_l", "ank_l"]]:
			leg_seg = maxf(leg_seg, (pp[pr[0]] as Vector3).distance_to(pp[pr[1]]))
		var grip_hand := 0.0
		var shaft_hand := 0.0
		var weapon_torso := 9.9
		if pp.has("grip") and pp.has("blade_dir") and not label.begins_with("daily") and label != "bandage":
			var gr: Vector3 = pp["grip"]
			var dir_n: Vector3 = (pp["blade_dir"] as Vector3).normalized()
			grip_hand = (pp["wr_r"] as Vector3).distance_to(gr)
			if wk2 in ["spear", "spear_e", "great", "katana"]:
				var rel: Vector3 = (pp["wr_l"] as Vector3) - gr
				var t_along := clampf(rel.dot(dir_n), -0.40, 1.30)
				shaft_hand = rel.distance_to(dir_n * t_along)
			weapon_torso = _seg_seg_dist(gr - dir_n * 0.30, gr + dir_n * 1.10,
				pp["hips"], pp["head"])
		var vals := {"head_dev": head_dev, "sh_dev": sh_dev, "hip_dev": hip_dev,
			"arm_seg": arm_seg, "leg_seg": leg_seg, "grip_hand": grip_hand,
			"shaft_hand": shaft_hand}
		for kk in vals.keys():
			if vals[kk] > worst[kk]:
				worst[kk] = vals[kk]; worst_at[kk] = label
		if weapon_torso < worst["weapon_torso"]:
			worst["weapon_torso"] = weapon_torso; worst_at["weapon_torso"] = label
		if head_dev > 0.10 or sh_dev > 0.10 or arm_seg > 0.46 or shaft_hand > 0.09:
			print("POSE_FLAG ", label, " head_dev=%.3f sh_dev=%.3f hip_dev=%.3f arm_seg=%.3f leg_seg=%.3f grip_hand=%.3f shaft_hand=%.3f weapon_torso=%.3f"
				% [head_dev, sh_dev, hip_dev, arm_seg, leg_seg, grip_hand, shaft_hand, weapon_torso])
	print("POSE_AUDIT samples=", samples.size(), " worst=", worst, " at=", worst_at)

func pose_all() -> void:
	for r in rigs:
		(r["actor"] as Node3D).pose_actor(r["rig"])
	if hero_scabbard != null and not hero_e.is_empty():
		var hips_p: Vector3 = hero_e["pose"].get("hips", Vector3(0, 0.88, 0))
		var tp: float = (hero_e["pose"].get("torso_rot", Vector3.ZERO) as Vector3).x
		_hero_scabbard_pose(hips_p - Vector3(0, 0.88, 0), tp)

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
	sky_mat_ref = sky_mat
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
	var dir := Vector3(0.565, 0.588, 0.565) # v0.12 相机东南45°/俯36°(初版方位): 南/东/西朝东门面全可读, 北排在上诊所右废墟左下
	cam.position = target + dir * 34.0
	cam.look_at(target, Vector3.UP)
	cam.size = ortho
	# v0.12fix2 深度范围收紧: 相机距目标34m, 前景屋顶最近约9m/远角约74m
	cam.near = 4.0
	cam.far = 82.0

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


## 马路沥青 (Hao: 马路材质很假/波浪纹): 真CC0沥青颗粒按米制平铺(每2.8m一贴,
## 各路段UV按实际尺寸算不拉伸) + 由同图派生法线/粗糙度(湿润反光克制),
## 冷灰蓝夜色调压掉原图棕色。旧nm2湿沥青水洼图拉伸成波浪纹, 不再用作路面。
func road_mat(size_m: Vector2, tint := Color(0.70, 0.76, 0.88)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/tex/cc0_asphalt.jpg") as Texture2D
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load("res://assets/tex/cc0_asphalt_normal.png") as Texture2D
	m.normal_scale = 0.55
	m.roughness_texture = load("res://assets/tex/cc0_asphalt_rough.png") as Texture2D
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness = 1.0 # 实际粗糙度0.58-0.92由贴图决定
	m.metallic = 0.0
	m.metallic_specular = 0.32 # 湿反光克制, 不塑料不镜面
	m.uv1_scale = Vector3(size_m.x / 2.8, size_m.y / 2.8, 1.0)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func build_ground() -> void:
	# 外圈沥青 (v0.12fix6: 在地铁楼梯井 x[11.3,15.1] z[-6.7,0] 切洞,
	# 否则沥青面盖住下行台阶, 入口看起来是柏油马路而不是漆黑楼梯)
	for r in [Rect2(-28.0, -28.0, 39.3, 56.0), Rect2(15.1, -28.0, 12.9, 56.0),
			Rect2(11.3, -28.0, 3.8, 21.3), Rect2(11.3, 0.0, 3.8, 28.0)]:
		var g := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = r.size
		pm.material = M(Color(0.13, 0.13, 0.15), 0.95, 0.0, Color(0, 0, 0), 0.0,
			"embers_asphalt.jpg", r.size / 5.6)
		g.mesh = pm
		g.position = Vector3(r.get_center().x, -0.04, r.get_center().y)
		add_child(g)
	# 中央石板广场 (参考图大块铺地)
	var plaza := MeshInstance3D.new()
	var pp := PlaneMesh.new()
	pp.size = Vector2(23, 17)
	pp.material = road_mat(Vector2(23, 17), Color(0.60, 0.64, 0.72)) # 破沥青整片, 不做大方砖广场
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
	nm_ground(b, Vector3(0, size.y + 0.035, 0), Vector2(size.x - 0.25, size.z - 0.25),
		"tex/roof_detail.png", 0.0, Color(0.92, 0.94, 0.98), 1.0, false, 0.07)
	if int(absf(pos.x * 3.0 + pos.z)) % 2 == 0:
		nm_ground(b, Vector3(size.x * 0.22, size.y + 0.065, 0.35), Vector2(0.95, 1.45),
			"decals/roof_vent.png", 0.0, Color(0.80, 0.80, 0.80), 1.0, true)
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
	# v0.11 一层立面纹理 + 透明贴花 (海报墙/破损墙/暖橱窗轮换, 不改体块)
	var bvar := int(absf(pos.x * 7.0 + pos.z * 3.0)) % 3
	var btex: String = ["tex/nm2_wall_posters_a.png", "tex/ruined_plaster.png", "tex/nm2_wall_posters_b.png"][bvar]
	nm_panel(b, Vector3(-size.x * 0.08, 1.28, size.z * 0.5 + 0.095),
		Vector2(minf(size.x - 1.4, 4.6), 2.35), btex,
		Color(0.46, 0.46, 0.46), 0.10 if bvar == 2 else 0.02)
	nm_decal(b, Vector3(size.x * 0.34, 1.45, size.z * 0.5 + 0.125), Vector2(0.95, 1.38),
		"torn_posters.png" if bvar != 1 else "plaster_damage.png")
	if sin(rot_y) + cos(rot_y) < 0.0:
		# 相机侧背面: 补窗光带+立面纹理, 不留黑体块
		nm_panel(b, Vector3(0, 1.28, -size.z * 0.5 - 0.095),
			Vector2(minf(size.x - 1.4, 4.6), 2.35), btex,
			Color(0.46, 0.46, 0.46), 0.10 if bvar == 2 else 0.02, Vector3(0, PI, 0))
		var by := 3.4
		while by < size.y - 0.7:
			for ci in range(int(size.x / 1.35)):
				if (ci + int(by)) % 3 == 2:
					continue
				box(b, Vector3(-size.x * 0.5 + 0.85 + ci * 1.35, by, -size.z * 0.5 - 0.05),
					Vector3(0.66, 0.88, 0.06),
					M(Color("#3a2812"), 0.4, 0.0, Color(1.0, 0.60, 0.28), 0.55), Vector3.ZERO, false)
			by += 1.85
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
	# (v0.12 东侧远景楼移除: 在初版不动区外且与东北酒吧北街冲突, 背景楼群外围另建)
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
	# v0.12 逐摊专属篷布+货物陈列 (nm2素材包, 按招牌区分, 不一篷多用)
	var stall_key: String = {"串燒": "bbq", "麵館": "noodle", "修理": "repair",
		"飲料": "drinks", "雜貨": "grocery", "酒水": "liquor",
		"補給": "supply"}.get(sign_text.replace(" ", ""), "")
	var awn_path := awn_tex
	var goods_path := "stall_food.jpg"
	if stall_key != "":
		awn_path = "nightmarket/tex/nm2_awn_" + stall_key + ".png"
		goods_path = "nightmarket/tex/nm2_goods_" + stall_key + ".png"
	# 柜台 + 前挡板货物陈列图 (正面陈列, 非俯视)
	box(s, Vector3(0, 0.52, 0.35), Vector3(2.7, 1.04, 0.95), wood)
	box(s, Vector3(0, 0.58, 0.84), Vector3(2.7, 0.98, 0.04),
		M(Color(0.62, 0.59, 0.55), 0.9, 0.0, Color(1.0, 0.80, 0.55), 0.07, goods_path, Vector2(1, 1)), Vector3.ZERO, false)
	box(s, Vector3(0, 1.07, 0.35), Vector3(2.85, 0.07, 1.1), wood_d)
	# 后架
	box(s, Vector3(0, 0.75, -0.75), Vector3(2.7, 1.5, 0.4), wood_d)
	box(s, Vector3(0, 1.28, -0.52), Vector3(2.7, 0.05, 0.08), wood, Vector3.ZERO, false)
	# 四柱 + 斜雨棚 (条纹帆布)
	for px in [-1.32, 1.32]:
		for pz in [0.78, -0.85]:
			cyl(s, Vector3(px, 1.65, pz), 0.035, 3.3, M(Color("#3c3a36"), 0.55, 0.6))
	var awn := box(s, Vector3(0, 3.18, 0.02), Vector3(3.15, 0.06, 2.15),
		M(Color(0.68, 0.65, 0.61), 0.92, 0.0, Color(0, 0, 0), 0.0, awn_path, Vector2(1, 1)),
		Vector3(0.14, 0, 0))
	awn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# 雨棚前沿垂边
	box(s, Vector3(0, 2.92, 1.02), Vector3(3.15, 0.26, 0.04),
		M(Color(0.66, 0.63, 0.59), 0.92, 0.0, Color(0, 0, 0), 0.0, awn_path, Vector2(1, 0.35)),
		Vector3(0.10, 0, 0), false)
	# v0.6 霓虹招牌: 立在棚顶前沿上方 (牌底~2.94, 支架插进棚顶), 不再贴棚面横幅
	neon_sign(s, sign_text.replace(" ", ""), Vector3(0, 3.58, 0.86), 0.46, sign_c,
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
	nm_decal(s, Vector3(1.365, 1.32, -0.25), Vector2(0.78, 1.12),
		"torn_posters.png" if sign_text.length() % 2 == 0 else "plaster_damage.png",
		Vector3(0, PI / 2.0, 0))
	# 暖光池 + 点光
	glow_flat(s, Vector3(0, 0.035, 1.15), Vector2(3.6, 2.6), Color(1.0, 0.62, 0.30), 0.30)
	omni(s, Vector3(0, 2.0, 0.75), Color(1.0, 0.66, 0.36), 1.85, 6.2)
	return s

## 竖式霓虹招牌 (参考图左侧竖牌): v0.6 加粗灯管字+半透底板+悬臂支架
func neon_vertical(pos: Vector3, rot_y: float, text: String, c: Color,
		flicker := false, first_c := Color(0, 0, 0, 0)) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = rot_y
	add_child(n)
	var h := 0.92 * text.length() + 0.50 # v0.12fix4 竖牌同步放大
	box(n, Vector3(0, 0, -0.04), Vector3(1.08, h, 0.05),
		M(Color(0.05, 0.05, 0.07), 0.65, 0.2),
		Vector3.ZERO, false)
	var fm := M(Color(c.r * 0.12, c.g * 0.12, c.b * 0.12), 0.4, 0.0, c, 1.5)
	box(n, Vector3(-0.56, 0, 0.0), Vector3(0.04, h + 0.04, 0.04), fm, Vector3.ZERO, false)
	box(n, Vector3(0.56, 0, 0.0), Vector3(0.04, h + 0.04, 0.04), fm, Vector3.ZERO, false)
	box(n, Vector3(0, h * 0.5 + 0.02, 0.0), Vector3(1.16, 0.04, 0.04), fm, Vector3.ZERO, false)
	box(n, Vector3(0, -h * 0.5 - 0.02, 0.0), Vector3(1.16, 0.04, 0.04), fm, Vector3.ZERO, false)
	# 悬臂支架: 牌顶向后伸杆+斜撑, 像挑出屋檐外悬挂
	var post_m := M(Color("#2c2c30"), 0.5, 0.7)
	tube(n, Vector3(0, h * 0.5 + 0.10, 0.0), Vector3(0, h * 0.5 + 0.10, -0.95), 0.028, post_m)
	tube(n, Vector3(0, h * 0.5 - 0.45, -0.03), Vector3(0, h * 0.5 + 0.10, -0.90), 0.018, post_m)
	tube(n, Vector3(0, h * 0.5 + 0.02, 0.0), Vector3(0, h * 0.5 + 0.10, 0.0), 0.022, post_m)
	var labels: Array
	if first_c.a > 0.0 and text.length() >= 2:
		# 首字单独颜色(Hao: 旅变绿色幹, 館保留原色), 逐字上下排
		labels = neon_label(n, text[0], Vector3(0, 0.46, 0.06), 0.76, first_c)
		labels += neon_label(n, text.substr(1), Vector3(0, -0.46, 0.06), 0.76, c)
	else:
		var vt := ""
		for i in range(text.length()):
			vt += text[i] + ("\n" if i < text.length() - 1 else "")
		labels = neon_label(n, vt, Vector3(0, 0, 0.06), 0.76, c)
	neon_signs.append({"text": text, "labels": labels, "mats": [fm],
		"flicker": flicker, "seed": float(absi(text.hash()) % 1000) / 100.0})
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
		"clinic_asphalt.png", Vector2.ONE, 1.0) # v0.12fix2 不透明写深度, 不再与广场透明排序闪烁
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
	neon_label(c, "24H", Vector3(1.25, 1.86, 0.46), 0.36, Color(0.35, 0.95, 0.90))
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
	neon_sign(c, "夜診所", Vector3(0.55, 3.98, -0.42), 0.56, cyan, false, PI)
	box(c, Vector3(-1.45, 3.98, 0.48), Vector3(0.16, 0.58, 0.05),
		M(Color("#062a28"), 0.4, 0.0, cyan, 2.6), Vector3.ZERO, false)
	box(c, Vector3(-1.45, 3.98, 0.48), Vector3(0.58, 0.16, 0.05),
		M(Color("#062a28"), 0.4, 0.0, cyan, 2.6), Vector3.ZERO, false)
	tube(c, Vector3(-1.45, 3.68, 0.42), Vector3(-1.45, 3.02, 0.42), 0.028, M(Color("#2c2c30"), 0.5, 0.7))
	glow_bill(c, Vector3(-1.45, 3.98, 0.55), 1.5, cyan, 0.20)
	omni(c, Vector3(0, 2.4, 1.5), Color(0.45, 0.95, 0.88), 1.35, 6.2)
	box(c, Vector3(0, 3.02, 0.62), Vector3(3.5, 0.055, 0.04), M(Color("#062a28"), 0.4, 0.0, cyan, 2.0), Vector3.ZERO, false)
	glow_flat(c, Vector3(0.4, 0.045, 1.55), Vector2(4.4, 2.9), Color(0.35, 0.92, 0.86), 0.13)
	nm_decal(c, Vector3(2.225, 1.55, 0.42), Vector2(0.58, 0.84), "torn_posters.png",
		Vector3(0, PI / 2.0, 0))
	nm_decal(c, Vector3(-2.225, 1.35, 0.42), Vector2(0.58, 0.84), "plaster_damage.png",
		Vector3(0, -PI / 2.0, 0))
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
	neon_vertical(Vector3(-4.4, 3.0, -6.7), 0.0, "幹館", Color(1.0, 0.55, 0.30),
		false, Color(0.15, 0.95, 0.30)) # Hao: 旅变绿色幹
	# 巷口: 北侧两楼之间暗巷 + 巷内一点冷光
	box(self, Vector3(-4.55, 1.6, -7.4), Vector3(1.5, 3.2, 2.6), M(Color("#0d0f13"), 1.0), Vector3.ZERO, false)
	glow_bill(self, Vector3(-4.55, 2.3, -6.3), 1.1, Color(0.4, 0.7, 0.95), 0.20)
	omni(self, Vector3(-4.55, 2.2, -6.2), Color(0.45, 0.7, 0.95), 0.5, 3.2)
	neon_label(self, "約炮 →", Vector3(-4.55, 3.15, -6.05), 0.44, Color(0.45, 0.85, 0.95)) # Hao: 後巷变繁体約炮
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
	# 蛋烘糕移动推车 (Hao: 删除地铁旁大摊棚, 换1.2x0.5x1m推车靠一边不挡地铁入口)
	# 靠西侧广场边 x=10.55 z=3.6, 长轴南北, 正面朝东; 地铁口(13.2,0.3)通道/视线全让开
	var cart := Node3D.new()
	cart.position = Vector3(10.55, 0, 3.6)
	cart.rotation.y = PI / 2.0 # 本地+x(长1.2)转南北, 本地+z正面朝东
	add_child(cart)
	var cart_steel := M(Color("#8a8f96"), 0.35, 0.85)
	var cart_body := M(Color("#7a4a30"), 0.7, 0.25)
	# 车身 1.2长 x 0.5宽 x 高至1.0 (台面0.92, 铜锅顶约1.0)
	box(cart, Vector3(0, 0.58, 0), Vector3(1.2, 0.62, 0.5), cart_body)
	box(cart, Vector3(0, 0.905, 0), Vector3(1.26, 0.05, 0.56), cart_steel, Vector3.ZERO, false)
	box(cart, Vector3(0, 0.30, 0.26), Vector3(1.1, 0.34, 0.02), M(Color("#5e3822"), 0.8), Vector3.ZERO, false)
	# 蛋烘糕铜锅: 圆铜盘+小圆模格+糕体, 居台面左半
	cyl(cart, Vector3(-0.30, 0.955, 0), 0.21, 0.05, M(Color("#b87333"), 0.32, 0.9))
	for gx in [-0.09, 0.0, 0.09]:
		for gz in [-0.09, 0.0, 0.09]:
			cyl(cart, Vector3(-0.30 + gx, 0.985, gz), 0.036, 0.018,
				M(Color("#e8c88a"), 0.75), Vector3.ZERO, 0.030)
	# 面糊桶/配料小碗/夹子 台面右半
	cyl(cart, Vector3(0.28, 0.99, -0.10), 0.11, 0.13, cart_steel, Vector3.ZERO, 0.13)
	cyl(cart, Vector3(0.28, 1.055, -0.10), 0.115, 0.012, M(Color("#f0e2c4"), 0.6), Vector3.ZERO, false)
	for bx in [0.08, 0.48]:
		cyl(cart, Vector3(bx, 0.965, 0.14), 0.055, 0.05, M(Color("#d8d4cc"), 0.5), Vector3.ZERO, 0.065)
	tube(cart, Vector3(-0.05, 0.95, 0.18), Vector3(0.14, 0.97, 0.20), 0.008, cart_steel)
	# 两大轮+两支脚+推把 (移动推车)
	for wz in [-0.30, 0.30]:
		var whl := cyl(cart, Vector3(-0.18, 0.26, wz), 0.26, 0.045,
			M(Color("#1c1c1e"), 0.85), Vector3(PI / 2.0, 0, 0))
		whl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		cyl(cart, Vector3(-0.18, 0.26, wz), 0.07, 0.055, cart_steel, Vector3(PI / 2.0, 0, 0))
	for lx in [0.48]:
		for lz in [-0.18, 0.18]:
			tube(cart, Vector3(lx, 0.34, lz), Vector3(lx + 0.06, 0.02, lz), 0.018, cart_steel)
	tube(cart, Vector3(0.60, 0.72, -0.20), Vector3(0.86, 0.82, -0.20), 0.016, cart_steel)
	tube(cart, Vector3(0.60, 0.72, 0.20), Vector3(0.86, 0.82, 0.20), 0.016, cart_steel)
	tube(cart, Vector3(0.86, 0.82, -0.20), Vector3(0.86, 0.82, 0.20), 0.016, cart_steel)
	# 招牌 蛋烘糕 正面小牌+暖灯 (灯杆短, 不遮地铁)
	box(cart, Vector3(0, 0.62, 0.285), Vector3(0.86, 0.30, 0.03),
		M(Color("#2a1a10"), 0.7, 0.0, Color(0.55, 0.30, 0.10), 0.5), Vector3.ZERO, false)
	neon_label(cart, "蛋烘糕", Vector3(0, 0.62, 0.31), 0.21, Color(1.0, 0.78, 0.42))
	tube(cart, Vector3(-0.55, 0.93, -0.20), Vector3(-0.55, 1.42, -0.20), 0.014, cart_steel)
	sph(cart, Vector3(-0.55, 1.46, -0.20), 0.075, M(Color("#33190c"), 0.6, 0.0, Color(1.0, 0.62, 0.30), 2.6), Vector3(1, 0.85, 1))
	glow_bill(cart, Vector3(-0.55, 1.46, -0.14), 0.8, Color(1.0, 0.64, 0.32), 0.30)
	omni(cart, Vector3(0, 1.25, 0.25), Color(1.0, 0.66, 0.36), 0.85, 3.6)
	glow_flat(cart, Vector3(0, 0.04, 0.35), Vector2(2.0, 1.6), Color(1.0, 0.64, 0.34), 0.13)
	crate_stack(Vector3(-5.6, 0, 7.6), 0.7, 6)
	barrel(Vector3(-4.2, 0, 6.9), Color(0.45, 0.5, 0.55))
	# 酒水摊旁青色「面」竖牌已删除(Hao: 去掉面这个招牌), 麵館本体招牌保留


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
	sph(g, Vector3(0, 3.80, 0.95), 0.11, M(Color("#3a2a14"), 0.4, 0.0, Color(1.0, 0.66, 0.32), 4.5), Vector3(1, 0.8, 1))
	glow_bill(g, Vector3(0, 3.80, 0.95), 1.5, Color(1.0, 0.62, 0.30), 0.42)
	# Hao: 路灯锥形投射光, 亮核直径约2m; v0.12fix4 边界再柔和+
	# 漫反射外扩约1米: 锥角27°外沿直径约3.9m, 角度衰减2.6强羽化
	# 无硬圆边, 外圈柔光渐隐; 无阴影保极速档。
	var spot := SpotLight3D.new()
	spot.position = Vector3(0, 3.78, 0.95)
	spot.rotation_degrees = Vector3(-90, 0, 0)
	spot.light_color = Color(1.0, 0.62, 0.30)
	spot.light_energy = 4.6
	spot.spot_range = 8.0
	spot.spot_attenuation = 1.1
	spot.spot_angle = 30.0
	spot.spot_angle_attenuation = 4.0
	spot.shadow_enabled = false
	g.add_child(spot)
	glow_flat(g, Vector3(0, 0.04, 0.95), Vector2(4.2, 4.2), Color(1.0, 0.60, 0.30), 0.10) # 渐变光池直径4m: 亮核2m+外圈1m柔光渐隐
	# Hao: 可见光路——灯头到地面光池的体积光锥, 边缘羽化无硬边界
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.13
	cone_mesh.bottom_radius = 1.55 # 地面直径3.1m, 与外扩柔光池衔接
	cone_mesh.height = 3.72
	cone_mesh.cap_top = false
	cone_mesh.cap_bottom = false # 无盖, 地面不留硬边圆盘
	cone_mesh.radial_segments = 24
	cone_mesh.rings = 4
	var cone_mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;\nuniform vec4 tint : source_color = vec4(1.0, 0.60, 0.30, 1.0);\nuniform float intensity = 1.0;\nvoid fragment() {\n float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));\n float edge = pow(ndv, 1.9);\n float vert = mix(0.05, 1.0, pow(UV.y, 1.4));\n float a = edge * vert * 0.18 * intensity;\n ALBEDO = tint.rgb;\n ALPHA = a;\n}\n"
	cone_mat.shader = sh
	cone_mesh.material = cone_mat
	var cone := MeshInstance3D.new()
	cone.mesh = cone_mesh
	cone.position = Vector3(0, 1.92, 0.95) # 顶贴灯头3.78, 底落地面0.06
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(cone)
	lamp_cones.append({"mesh": cone, "mat": cone_mat})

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
	var roof_m := M(Color(0.62, 0.64, 0.68), 0.92, 0.05, Color(0, 0, 0), 0.0, "nightmarket/tex/roof_detail.png", Vector2(w / 4.4, 0.8))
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
	# 一层店面: v0.11 纹理内景贴玻璃后 (武器墙/义体橱窗/暖店面), 前景低柜台留纵深
	var shop_w := w - 1.5
	var interior_tex := "tex/shop_window.png"
	var interior_emis := 0.34
	if kind == "weapon":
		interior_tex = "tex/weapon_wall.png"
		interior_emis = 0.30
	elif kind == "cyber":
		interior_tex = "tex/cyber_showroom.png" # 橱窗展示贴图, 非3D角色
		interior_emis = 0.36
	elif kind == "pawn":
		interior_tex = "tex/nm2_pawn_interior.png" # 當舖旧货电子设备内景
		interior_emis = 0.34
	elif kind == "hotel":
		interior_tex = "tex/nm2_hotel_lobby.png" # 旅館大堂前台钥匙架
		interior_emis = 0.32
	elif kind == "bar":
		interior_tex = "tex/nm2_bar_shelf.png" # 酒吧酒瓶架
		interior_emis = 0.36
	nm_panel(g, Vector3(-0.45, 1.35, depth * 0.5 + 0.035), Vector2(shop_w, 2.3),
		interior_tex, Color(0.92, 0.92, 0.92), interior_emis + 0.12)
	box(g, Vector3(-0.45, 0.38, depth * 0.5 + 0.34), Vector3(shop_w - 0.35, 0.76, 0.42),
		M(Color("#3c2d20"), 0.88), Vector3.ZERO, false)
	box(g, Vector3(-0.45, 0.79, depth * 0.5 + 0.34), Vector3(shop_w - 0.2, 0.06, 0.5),
		M(Color("#5c4632"), 0.85), Vector3.ZERO, false)
	for i in range(4):
		var gc2: Color = [Color("#8a6a42"), Color("#5e6a5a"), Color("#a84e38"), Color("#c8b490")][i % 4]
		box(g, Vector3(-0.45 - shop_w * 0.36 + i * shop_w * 0.24, 0.94, depth * 0.5 + 0.34),
			Vector3(0.34, 0.24, 0.30), M(gc2, 0.82), Vector3(0, (i % 2) * 0.16 - 0.08, 0), false)
	if kind == "weapon":
		# 柜台前武器箱 (展示墙贴图在玻璃后, 前景只留箱体纵深)
		for i in range(3):
			box(g, Vector3(-1.65 + i * 1.05, 0.30, depth * 0.5 + 0.78),
				Vector3(0.82, 0.60, 0.52),
				M(Color(0.82, 0.78, 0.72), 0.9, 0.0, Color(0, 0, 0), 0.0, "crate_wood.png"),
				Vector3(0, (i - 1) * 0.10, 0), false)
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
	# v0.12 逐店专属装饰/灯光 (篷布色调逐店区分, 不一篷走天下)
	var awn_tint: Color = {"weapon": Color(1.05, 0.82, 0.80), "pawn": Color(1.05, 0.95, 0.72),
		"hotel": Color(0.78, 0.98, 0.98), "bar": Color(1.08, 0.78, 0.78),
		"cyber": Color(0.72, 1.02, 1.02)}.get(kind, Color(0.92, 0.88, 0.84))
	var awn_m := (awn.mesh.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
	awn_m.albedo_color = awn_tint
	awn.set_surface_override_material(0, awn_m)
	if kind == "pawn":
		# 當舖: 暖黄橱窗金饰陈列 + 门口暖灯
		for i in range(3):
			box(g, Vector3(-1.5 + i * 0.85, 1.02, depth * 0.5 + 0.36), Vector3(0.55, 0.34, 0.34),
				M(Color("#8a6a2e"), 0.35, 0.8, Color(1.0, 0.78, 0.34), 0.35), Vector3.ZERO, false)
		sph(g, Vector3(w * 0.5 - 0.62, 2.62, depth * 0.5 + 0.24), 0.09,
			M(Color("#3a2a14"), 0.4, 0.0, Color(1.0, 0.80, 0.42), 3.0))
	elif kind == "hotel":
		# 旅館: 门前双红灯笼 + 青光门灯 + 盆栽
		for lx in [w * 0.5 - 1.25, w * 0.5 - 0.05]:
			sph(g, Vector3(lx, 2.58, depth * 0.5 + 0.42), 0.16,
				M(Color(0.98, 0.92, 0.90), 0.5, 0.0, Color(1.0, 0.34, 0.22), 1.9,
					"nightmarket/tex/nm2_hotel_lantern.png"), Vector3(1, 1.18, 1))
			tube(g, Vector3(lx, 2.78, depth * 0.5 + 0.42), Vector3(lx, 3.05, depth * 0.5 + 0.30), 0.012, M(Color("#1c1c1e"), 0.8))
		for px2 in [-w * 0.5 + 0.45, w * 0.5 - 0.35]:
			cyl(g, Vector3(px2, 0.26, depth * 0.5 + 0.55), 0.26, 0.52, M(Color("#5c4632"), 0.9))
			sph(g, Vector3(px2, 0.78, depth * 0.5 + 0.55), 0.34, M(Color("#2e4a34"), 0.95), Vector3(1, 0.8, 1))
	elif kind == "bar":
		# 酒吧: 门前串灯 + 酒瓶架暖光
		for i in range(7):
			var bx2 := -w * 0.5 + 0.6 + i * (w - 1.2) / 6.0
			sph(g, Vector3(bx2, 2.42 - sin(float(i) / 6.0 * PI) * 0.16, depth * 0.5 + 1.30), 0.055,
				M(Color("#3a2a14"), 0.4, 0.0, Color(1.0, 0.70, 0.36), 3.0))
		for i in range(5):
			cyl(g, Vector3(-1.7 + i * 0.42, 1.30, depth * 0.5 + 0.30), 0.07, 0.42,
				M([Color("#4e6a52"), Color("#8a4a3a"), Color("#c8a24a"), Color("#5c6a7a"), Color("#7a3a4a")][i], 0.35, 0.2,
				Color(1.0, 0.72, 0.40), 0.25))
	elif kind == "weapon":
		# 武器店: 红光门灯 (武器墙贴图在橱窗内)
		sph(g, Vector3(w * 0.5 - 0.62, 2.62, depth * 0.5 + 0.24), 0.09,
			M(Color("#330d0a"), 0.4, 0.0, Color(1.0, 0.28, 0.22), 3.0))
	# 繁体霓虹招牌: 立篷布上方/屋檐, 平行立面 (yaw=0 本地)
	var sign_tex := ""
	if kind in ["weapon", "pawn", "hotel", "cyber"]:
		sign_tex = "signs/" + kind + ".png"
	elif kind == "bar":
		sign_tex = "tex/nm2_bar_sign.png" # 暗色金属酒吧招牌底板, 繁体字仍Label3D
	neon_sign(g, sign_text, Vector3(-0.3, 3.68, depth * 0.5 + 0.55), 0.72, sign_c, kind == "bar", 0.0, sign_tex)
	glow_flat(g, Vector3(0, 0.04, depth * 0.5 + 1.1), Vector2(w + 0.6, 2.8), sign_c, 0.13)
	omni(g, Vector3(0, 2.1, depth * 0.5 + 1.1), Color(1.0, 0.68, 0.38), 1.95, 7.5)
	if sin(rot_y) + cos(rot_y) < 0.0:
		# 相机侧背面补窗光带+海报, 门面朝北的店不留黑背
		var sy2 := 3.55
		while sy2 < h - 0.75:
			for ci in range(int(w / 1.3)):
				if (ci + int(sy2)) % 3 == 1:
					continue
				box(g, Vector3(-w * 0.5 + 0.8 + ci * 1.3, sy2, -depth * 0.5 - 0.04),
					Vector3(0.64, 0.88, 0.06),
					M(Color("#3a2812"), 0.4, 0.0, Color(1.0, 0.60, 0.28), 0.58), Vector3.ZERO, false)
			sy2 += 1.85
		nm_decal(g, Vector3(-w * 0.28, 1.45, -depth * 0.5 - 0.06), Vector2(1.0, 1.45),
			"torn_posters.png", Vector3(0, PI, 0))
	nm_decal(g, Vector3(-w * 0.5 + 0.34, 1.28, depth * 0.5 + 0.16), Vector2(0.62, 0.90),
		"plaster_damage.png" if kind in ["weapon", "cyber"] else "torn_posters.png")
	nm_ground(g, Vector3(w * 0.18, h + 0.095, 0.45), Vector2(0.95, 1.48),
		"decals/roof_vent.png", 0.0, Color(0.80, 0.80, 0.80), 1.0, true)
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
	var roof_m := M(Color(0.58, 0.60, 0.64), 0.95, 0.0, Color(0, 0, 0), 0.0, "nightmarket/tex/roof_detail.png", Vector2(w / 4.2, 1.0))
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
	nm_ground(g, Vector3(0, h + 0.095, 0), Vector2(w - 0.3, 3.9),
		"tex/roof_detail.png", 0.0, Color(0.90, 0.92, 0.96), 1.0, false, 0.06)
	nm_ground(g, Vector3(w * 0.24, h + 0.135, 0.55), Vector2(1.0, 1.55),
		"decals/roof_vent.png", 0.0, Color(0.78, 0.78, 0.78), 1.0, true)
	var fvar := int(absf(pos.x * 5.0)) % 3
	nm_panel(g, Vector3(-w * 0.10, 1.30, -2.16), Vector2(minf(w - 1.6, 4.8), 2.4),
		["tex/poster_wall.png", "tex/shop_window.png", "tex/ruined_plaster.png"][fvar],
		Color(0.72, 0.72, 0.72), 0.26 if fvar == 1 else 0.0, Vector3(0, PI, 0))
	nm_decal(g, Vector3(w * 0.34, 1.45, -2.19), Vector2(0.95, 1.38),
		"torn_posters.png" if fvar != 2 else "plaster_damage.png", Vector3(0, PI, 0))
	register_occluder(g, Rect2(pos.x - w * 0.5, pos.z - 2.1, w, 4.2), "south")
	add_obstacle(Rect2(pos.x - w * 0.5, pos.z - 2.1, w, 4.2))

## v0.11 遮挡组内同材质合批: 整栋淡化保留, 绘制数下降 (跳过billboard/闪烁/特殊优先级)
func _merge_occluder_meshes(g: Node3D) -> void:
	var flicker_ids := {}
	for f in neon_flickers:
		for m in f["mats"]:
			flicker_ids[(m as Material).get_instance_id()] = true
	var meshes: Array = []
	var stack: Array = [g]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			meshes.append(n)
	var groups := {}
	for mi_v in meshes:
		var mi := mi_v as MeshInstance3D
		if mi.mesh == null:
			continue
		var mat := mi.get_surface_override_material(0)
		if mat == null and mi.mesh.get_surface_count() > 0:
			mat = mi.mesh.surface_get_material(0)
		if not (mat is StandardMaterial3D):
			continue
		var sm := mat as StandardMaterial3D
		if sm.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED or sm.render_priority != 0 \
				or flicker_ids.has(sm.get_instance_id()):
			continue
		var key := _mat_signature(sm) + "|" + str(mi.cast_shadow)
		if not groups.has(key):
			groups[key] = {"mat": sm, "shadow": mi.cast_shadow, "items": []}
		groups[key]["items"].append(mi)
	var inv := g.global_transform.affine_inverse()
	for key in groups.keys():
		var grp: Dictionary = groups[key]
		var items: Array = grp["items"]
		if items.size() < 2:
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for mi_v in items:
			var mi := mi_v as MeshInstance3D
			st.append_from(mi.mesh, 0, inv * mi.global_transform)
		var mesh := st.commit()
		if mesh == null:
			continue
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.set_surface_override_material(0, grp["mat"])
		node.cast_shadow = grp["shadow"]
		node.extra_cull_margin = 3.0
		g.add_child(node)
		for mi_v in items:
			var mi := mi_v as MeshInstance3D
			mi.get_parent().remove_child(mi)
			mi.free()

func register_occluder(g: Node3D, rect: Rect2, mode: String) -> void:
	_merge_occluder_meshes(g)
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
				mi.set_surface_override_material(0, dm)
				mats.append({"mat": dm, "alpha": dm.albedo_color.a,
				"emis": dm.emission_energy_multiplier if dm.emission_enabled else 0.0,
					"trans": dm.transparency, "depth": dm.depth_draw_mode,
					"prio": dm.render_priority})
	occluders.append({"node": g, "mats": mats, "rect": rect, "mode": mode, "fade": 1.0})

func update_occluders(delta: float) -> void:
	if hero_e.is_empty():
		return
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	# v0.12 相机在东南45°: 深度轴 d=x+z (越大越靠相机), 横向带 b=x-z。
	# 任一建筑只要位于主角东南侧(d更大)且横向带与主角重叠, 就会挡住主角
	# (正交投影与距离无关), 故全部前景楼体统一判定, 不只南排/东侧。
	var hero_d := hp.x + hp.z
	var hero_b := hp.x - hp.z
	# v0.12fix: 镜头中心(平移看酒吧/義體时)同样触发淡化, 前景楼不挡招牌
	var tgt_d := cam_target.x + cam_target.z
	var tgt_b := cam_target.x - cam_target.z
	for o in occluders:
		var rect: Rect2 = o["rect"]
		var d_lo := rect.position.x + rect.position.y
		var d_hi := rect.end.x + rect.end.y
		var b_lo := rect.position.x - rect.end.y
		var b_hi := rect.end.x - rect.position.y
		var hide_hero: bool = d_hi > hero_d + 0.4 and d_lo < hero_d + 26.0 \
			and hero_b > b_lo - 1.1 and hero_b < b_hi + 1.1 \
			and not rect.grow(0.2).has_point(Vector2(hp.x, hp.z))
		var hide_tgt: bool = d_lo > tgt_d + 1.0 and d_lo < tgt_d + 18.0 \
			and tgt_b > b_lo - 0.6 and tgt_b < b_hi + 0.6 \
			and not rect.grow(0.2).has_point(Vector2(cam_target.x, cam_target.z))
		if str(o.get("mode", "")) == "shop" and rect.grow(3.2).has_point(Vector2(hp.x, hp.z)):
			hide_hero = false # 主角站在店门前时不淡店铺本身, 招牌橱窗可读
		var hide: bool = hide_hero or hide_tgt
		var target := 0.08 if hide else 1.0
		o["fade"] = target if shot_mode != "" else lerpf(float(o["fade"]), target, clampf(delta * 7.0, 0, 1))
		var fade_v := float(o["fade"])
		for e in o["mats"]:
			var m: StandardMaterial3D = e["mat"]
			if fade_v >= 0.999:
				m.transparency = e["trans"]
				m.depth_draw_mode = e["depth"]
				m.render_priority = e["prio"]
				m.albedo_color.a = float(e["alpha"])
				if m.emission_enabled:
					m.emission_energy_multiplier = float(e.get("emis", 0.0))
			else:
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
				m.render_priority = 2
				m.albedo_color.a = float(e["alpha"]) * fade_v
				if m.emission_enabled:
					m.emission_energy_multiplier = float(e.get("emis", 0.0)) * fade_v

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
		box(self, Vector3(px, 7.35, -9.58), Vector3(4.6, 1.40, 0.10), M(Color(0.10, 0.11, 0.13), 0.85), Vector3.ZERO, false)
		neon_label(self, str(spec[1]), Vector3(px, 7.35, -9.50), 1.02, spec[2])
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
	box(self, Vector3(18.2, 7.35, -1.58), Vector3(5.6, 1.40, 0.10), M(Color(0.10, 0.11, 0.13), 0.85), Vector3.ZERO, false)
	neon_label(self, "義體維修", Vector3(18.2, 7.35, -1.50), 1.02, Color(0.35, 0.95, 0.92))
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
		ring.position = pp + Vector3(0, 0.10, 0)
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
	h = minf(h, 6.0) # v0.12 基准图比例: 内排建筑2-3层, 不做窄高塔楼
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = rot_y
	add_child(g)
	var wall := M(Color(tint.r * 0.90, tint.g * 0.90, tint.b * 0.94), 0.94, 0.0,
		Color(0, 0, 0), 0.0, "cc0_wall.jpg", Vector2(w / 3.4, h / 3.4))
	box(g, Vector3(0, h * 0.5, 0), Vector3(w, h, d), wall)
	box(g, Vector3(0, h + 0.05, 0), Vector3(w - 0.2, 0.1, d - 0.2),
		M(Color(0.60, 0.62, 0.66), 0.95, 0.0, Color(0, 0, 0), 0.0, "nightmarket/tex/roof_detail.png", Vector2(maxf(w, d) / 4.4, 0.8)), Vector3.ZERO, false)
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
		for ci in range(int(w / 1.3)):
			if (ci + int(fy * 2.0)) % 4 == 3:
				continue
			var warm2 := (ci * 7 + int(fy * 3.0)) % 5 != 4
			var wm2 := M(Color("#3a2812"), 0.4, 0.0, Color(1.0, 0.60, 0.28),
				0.42 + float((ci + int(fy)) % 3) * 0.16) if warm2 else M(Color("#131a22"), 0.4, 0.25)
			box(g, Vector3(-w * 0.5 + 0.8 + ci * 1.3, fy, d * 0.5 + 0.04),
				Vector3(0.64, 0.88, 0.06), wm2, Vector3.ZERO, false)
		fy += 1.85
	# 一层门面暗带+门洞 (入口面通路)
	box(g, Vector3(0, 1.05, d * 0.5 + 0.03), Vector3(w - 0.8, 2.1, 0.06),
		M(Color("#2c2620"), 0.7, 0.0, Color(1.0, 0.66, 0.34), 0.35), Vector3.ZERO, false)
	box(g, Vector3(w * 0.30, 1.05, d * 0.5 + 0.07), Vector3(0.95, 2.1, 0.05),
		M(Color("#17130f"), 0.85), Vector3.ZERO, false)
	# v0.11 立面恢复: 一层纹理面材 + 海报/破损贴花 + 屋顶通风贴花 (随楼体淡化)
	var gvar := int(absf(pos.x * 11.0 + pos.z * 7.0)) % 4
	var gtex: String = ["tex/shop_window.png", "tex/nm2_wall_posters_c.png",
		"tex/ruined_plaster.png", "tex/nm2_wall_posters_a.png"][gvar]
	nm_panel(g, Vector3(-w * 0.10, 1.24, d * 0.5 + 0.095),
		Vector2(maxf(w - 1.55, 1.6), 2.28), gtex,
		Color(0.50, 0.50, 0.50), 0.12 if gvar in [0, 3] else 0.02)
	nm_decal(g, Vector3(w * 0.36, 1.42, d * 0.5 + 0.125), Vector2(0.82, 1.20),
		"torn_posters.png" if gvar != 2 else "plaster_damage.png")
	nm_ground(g, Vector3(0, h + 0.115, 0), Vector2(w - 0.25, d - 0.25),
		"tex/roof_detail.png", 0.0, Color(0.92, 0.94, 0.98), 1.0, false, 0.07)
	if gvar % 2 == 0:
		nm_ground(g, Vector3(w * 0.20, h + 0.155, -d * 0.12), Vector2(0.92, 1.42),
			"decals/roof_vent.png", 0.0, Color(0.84, 0.84, 0.84), 1.0, true)
	if sin(rot_y) + cos(rot_y) < 0.0:
		nm_panel(g, Vector3(-w * 0.10, 1.24, -d * 0.5 - 0.095),
			Vector2(maxf(w - 1.55, 1.6), 2.28), gtex,
			Color(0.50, 0.50, 0.50), 0.12 if gvar in [0, 3] else 0.02, Vector3(0, PI, 0))
		var gy := 3.4
		while gy < h - 0.7:
			for ci in range(int(w / 1.3)):
				if (ci + int(gy * 2.0)) % 3 == 2:
					continue
				box(g, Vector3(-w * 0.5 + 0.8 + ci * 1.3, gy, -d * 0.5 - 0.05),
					Vector3(0.64, 0.88, 0.06),
					M(Color("#3a2812"), 0.4, 0.0, Color(1.0, 0.60, 0.28), 0.58), Vector3.ZERO, false)
			gy += 1.85
	var rect := _foot_rect(pos, w, d, rot_y)
	add_obstacle(rect)
	if occluder:
		_mark_occluder(g, rect)
	return g

func shop_at(pos: Vector3, rot_y: float, w: float, h: float, sign_text: String,
		sign_c: Color, awn_tex: String, kind: String, tint: Color) -> Node3D:
	var g := shop_front(pos, rot_y, w, h, sign_text, sign_c, awn_tex, kind, tint)
	g.set_meta("no_batch", true)
	register_occluder(g, _foot_rect(pos, w, 3.4, rot_y), "shop")
	return g

func stall_at(pos: Vector3, rot_y: float, awn_tex: String, sign_text: String,
		sign_c: Color, goods_c: Array) -> Node3D:
	var g := stall(pos, rot_y, awn_tex, sign_text, sign_c, goods_c)
	var rect := _foot_rect(pos, 3.3, 2.3, rot_y)
	add_obstacle(rect)
	if pos.z > 0.5 or pos.x < -20.0: # v0.12 前景=南/西街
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
	# v0.11 残楼破损墙面/海报贴花 (随残楼淡化)
	nm_panel(rb, Vector3(0, 1.48, -1.43), Vector2(3.15, 2.65), "tex/ruined_plaster.png",
		Color(0.82, 0.82, 0.82), 0.0)
	nm_panel(rb, Vector3(-1.43, 1.32, 0), Vector2(3.0, 2.35), "tex/poster_wall.png",
		Color(0.78, 0.78, 0.78), 0.0, Vector3(0, PI / 2.0, 0))
	nm_decal(rb, Vector3(1.05, 1.25, -1.40), Vector2(1.05, 1.52), "plaster_damage.png")
	nm_decal(rb, Vector3(-1.40, 1.55, 0.85), Vector2(0.92, 1.34), "torn_posters.png",
		Vector3(0, PI / 2.0, 0))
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
	nm_ground(self, Vector3(-22.5, 0.045, 8.5), Vector2(6.4, 6.4), "tex/asphalt_patch.png",
		0.35, Color(0.92, 0.92, 0.92), 0.58)
	nm_ground(self, Vector3(-20.2, 0.055, 11.2), Vector2(1.7, 2.45), "decals/road_cracks.png",
		0.7, Color(0.84, 0.84, 0.84), 1.0, true)
	omni(self, Vector3(-22.5, 2.6, 8.5), Color(1.0, 0.66, 0.36), 1.5, 8.0)
	glow_flat(self, Vector3(-22.5, 0.05, 8.5), Vector2(6.0, 6.0), Color(1.0, 0.62, 0.32), 0.14)
	label3d(self, "废墟院落", Vector3(-22.5, 2.7, 8.5), 0.38, Color(0.92, 0.82, 0.66), 0.0, true, 8)

func build_district_v10() -> void:
	# ---- 地面: 外圈暗地 + 道路/广场面 (与 WALK_RECTS 同源) ----
	var base := MeshInstance3D.new()
	var bpm := PlaneMesh.new()
	bpm.size = Vector2(96, 68)
	bpm.material = road_mat(Vector2(116, 96), Color(0.42, 0.47, 0.57))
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
	# ---- v0.11 地面素材: 局部破沥青/井盖地面/磨损标线/裂缝/井盖贴花 (无碰撞) ----
	for spec in [[Vector3(-22.5, 0, -8.5), 6.2, 0.2], [Vector3(22.5, 0, 8.5), 6.2, -0.3],
			[Vector3(0.0, 0, 0.0), 7.0, 0.45], [Vector3(-15.0, 0, -19.0), 5.4, 0.0],
			[Vector3(15.0, 0, 19.0), 5.4, 0.1], [Vector3(31.5, 0, 0.0), 5.2, 0.8]]:
		nm_ground(self, spec[0] + Vector3(0, 0.038, 0), Vector2(spec[1] * 0.68, spec[1] * 0.68),
			"tex/asphalt_patch.png", spec[2], Color(0.92, 0.92, 0.92), 0.34)
	for spec in [[Vector3(-31.5, 0, -19.0), -PI / 2.0], [Vector3(31.5, 0, 19.0), -PI / 2.0],
			[Vector3(0.0, 0, -8.0), 0.0], [Vector3(-15.0, 0, 8.0), 0.0]]:
		nm_ground(self, spec[0] + Vector3(0, 0.042, 0), Vector2(4.6, 4.6),
			"tex/asphalt_manhole.png", spec[1], Color(0.90, 0.90, 0.90), 0.72)
	# 磨损黄标线贴花沿主街 (替代部分生硬线感, 与原虚线错位)
	for i in range(7):
		var lx := -27.6 + i * 9.2
		nm_ground(self, Vector3(lx, 0.048, -19.0), Vector2(0.62, 3.4),
			"decals/yellow_lane_dashes.png", -PI / 2.0, Color(0.88, 0.88, 0.88), 1.0, true)
		nm_ground(self, Vector3(lx + 4.6, 0.048, 19.0), Vector2(0.62, 3.4),
			"decals/yellow_lane_dashes.png", -PI / 2.0, Color(0.88, 0.88, 0.88), 1.0, true)
	for i in range(4):
		var lz := -13.8 + i * 9.2
		nm_ground(self, Vector3(-31.5, 0.048, lz), Vector2(0.62, 3.4),
			"decals/yellow_lane_dashes.png", 0.0, Color(0.88, 0.88, 0.88), 1.0, true)
		nm_ground(self, Vector3(31.5, 0.048, lz + 4.6), Vector2(0.62, 3.4),
			"decals/yellow_lane_dashes.png", 0.0, Color(0.88, 0.88, 0.88), 1.0, true)
	for mp2 in [Vector3(-31.5, 0, -8.0), Vector3(31.5, 0, 6.0), Vector3(-14.0, 0, 19.0),
			Vector3(16.0, 0, -19.0), Vector3(3.6, 0, 3.4), Vector3(-22.5, 0, -8.5),
			Vector3(22.5, 0, -8.5), Vector3(-8.0, 0, 15.9)]:
		nm_ground(self, mp2 + Vector3(0, 0.052, 0), Vector2(0.84, 1.26),
			"decals/manhole.png", 0.0, Color(0.86, 0.86, 0.86), 1.0, true)
	for spec in [[Vector3(-4.5, 0, -3.5), 0.4], [Vector3(5.0, 0, 4.0), -0.7],
			[Vector3(-22.5, 0, -11.5), 0.9], [Vector3(22.5, 0, 11.5), 0.2],
			[Vector3(-15.0, 0, -13.0), 1.2], [Vector3(15.0, 0, 13.0), -0.4],
			[Vector3(0.0, 0, 16.5), 0.6], [Vector3(0.0, 0, -16.5), -1.0]]:
		nm_ground(self, spec[0] + Vector3(0, 0.050, 0), Vector2(1.75, 2.5),
			"decals/road_cracks.png", spec[1], Color(0.84, 0.84, 0.84), 1.0, true)
	# ---- 命名店铺 (入口面通路/广场) ----
	# 范例布局: 北排同一立面线自西向东 武器店->當舖->旅館->酒吧, 全部门面朝南面街/广场
	shop_at(Vector3(-22.5, 0, -16.2), 0.0, 5.6, 6.4, "武器店", Color(1.0, 0.30, 0.26), "awn_red.png", "weapon", Color(0.50, 0.44, 0.42))
	shop_at(Vector3(-16.8, 0, -16.2), 0.0, 5.4, 7.4, "當舖", Color(1.0, 0.78, 0.30), "awn_mustard.png", "pawn", Color(0.48, 0.46, 0.40)) # v0.12 基准图: 西北街武器店东侧连续
	shop_at(Vector3(-11.1, 0, -16.2), 0.0, 5.4, 8.2, "旅館", Color(0.40, 0.92, 0.90), "awn_teal.png", "hotel", Color(0.44, 0.46, 0.52)) # v0.12 基准图: 當舖东侧连续, 青招牌
	shop_at(Vector3(15.0, 0, -16.2), 0.0, 5.6, 6.8, "酒吧", Color(1.0, 0.36, 0.30), "awn_red.png", "bar", Color(0.52, 0.42, 0.38))
	shop_at(Vector3(22.5, 0, 16.2), 0.0, 5.8, 5.8, "義體維修", Color(0.35, 0.95, 0.92), "awn_teal.png", "cyber", Color(0.40, 0.46, 0.50))
	# 酒吧露天圆桌区 (范例: 酒吧门前南侧面街/广场, 3 圆桌+凳, 贴边不堵东支路净宽)
	for tp in [Vector3(12.7, 0, -12.4), Vector3(15.0, 0, -11.9), Vector3(17.3, 0, -12.4)]:
		cyl(self, tp + Vector3(0, 0.74, 0), 0.55, 0.06, M(Color("#6a5138"), 0.8))
		cyl(self, tp + Vector3(0, 0.37, 0), 0.06, 0.74, M(Color("#33302c"), 0.6, 0.5))
		sph(self, tp + Vector3(0.1, 0.86, 0.05), 0.07, M(Color("#3a2a14"), 0.4, 0.0, Color(1.0, 0.66, 0.32), 2.2))
		for sa in [0.6, 2.7, 4.8]:
			cyl(self, tp + Vector3(cos(sa) * 0.85, 0.24, sin(sa) * 0.85), 0.19, 0.48,
				M(Color("#4c4034"), 0.85))
		add_obstacle(Rect2(tp.x - 0.6, tp.z - 0.6, 1.2, 1.2))
	# ---- 夜診所 (v0.12 中央广场东缘北侧, 门面朝南正对广场/相机, 招牌十字可读) ----
	var clinic := build_clinic(Vector3(11.5, 0, -0.5), 0.0)
	add_obstacle(Rect2(9.3, -1.1, 4.4, 1.3))
	_mark_occluder(clinic, Rect2(9.3, -1.1, 4.4, 1.3))
	neon_vertical(Vector3(14.05, 3.4, -0.05), 0.0, "義體", Color(0.35, 0.9, 0.95))
	# ---- 中央夜市摊群 (范例: 西侧飲料/補給面东, 北侧串燒/雜貨/麵館面南围小广场) ----
	stall_at(Vector3(-13.8, 0, -7.6), 0.03, "awn_blue.png", "飲 料", Color(1.0, 0.42, 0.72),
		[Color("#7ab8c8"), Color("#c86a8a"), Color("#8ac87a"), Color("#d8cbb2")])
	var supply_stall := stall_at(Vector3(-9.2, 0, -7.6), -0.02, "awn_blue.png", "補 給", Color(1.0, 0.72, 0.30),
		[Color("#8a6a4a"), Color("#5e6a72"), Color("#a88a52"), Color("#6e5648")])
	# 招牌图集贴補給摊南侧 (相机侧, 随摊位淡化)
	nm_panel(supply_stall, Vector3(-1.55, 1.58, 0.55), Vector2(1.35, 1.35), "tex/sign_sheet.png",
		Color(0.92, 0.92, 0.92), 0.36, Vector3(0, -PI / 2.0, 0))
	stall_at(Vector3(-4.2, 0, -7.6), 0.04, "awn_red.png", "串 燒", Color(1.0, 0.55, 0.35),
		[Color("#a85a3c"), Color("#c8a24a"), Color("#7a8a4e"), Color("#b8b0a0")])
	stall_at(Vector3(0.6, 0, -7.7), -0.03, "awn_mustard.png", "雜 貨", Color(0.55, 0.95, 0.80),
		[Color("#8a7a52"), Color("#5e6a72"), Color("#a88a52"), Color("#6e8a6a")])
	stall_at(Vector3(5.4, 0, -7.6), 0.05, "awn_teal.png", "麵 館", Color(1.0, 0.78, 0.42),
		[Color("#d8cbb2"), Color("#a84e38"), Color("#7a8a4e"), Color("#c8a24a")])
	# 南侧前景摊 (范例右下大棚摊, 面北入广场南缘)
	stall_at(Vector3(5.2, 0, 7.6), 0.05, "awn_red.png", "酒 水", Color(1.0, 0.32, 0.72),
		[Color("#4e6a52"), Color("#8a4a3a"), Color("#c8b490"), Color("#5c6a7a")])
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
	# 北排填充楼 (旅館与酒吧之间同一立面线, 面南; 中央南北支路口留开)
	greybox_block(Vector3(5.6, 0, -16.2), 0.0, 5.0, 3.4, 8.6, Color(0.44, 0.46, 0.52), true)
	greybox_block(Vector3(10.2, 0, -16.2), 0.0, 3.6, 3.4, 7.2, Color(0.50, 0.46, 0.42), true)
	# 中央支路北侧排 (面南入中央东西支路/广场北)
	# v0.12 基准图: 摊群/诊所背后不立填充塔楼遮挡门面 (原两栋删除)
	# 中央支路南侧排 (面北)
	# v0.12 广场南缘不立塔楼遮挡诊所/广场 (基准图广场南侧通主街)
	# 南内排 (面南主街)
	greybox_block(Vector3(-12.0, 0, 13.8), 0.0, 3.4, 3.4, 6.6, Color(0.48, 0.45, 0.43), true)
	greybox_block(Vector3(-7.6, 0, 13.8), 0.0, 5.0, 3.4, 7.8, Color(0.45, 0.47, 0.50), true)
	greybox_block(Vector3(-3.4, 0, 13.8), 0.0, 3.2, 3.4, 6.0, Color(0.51, 0.47, 0.43), true)
	greybox_block(Vector3(3.4, 0, 13.8), 0.0, 3.2, 3.4, 8.4, Color(0.44, 0.46, 0.51), true)
	greybox_block(Vector3(7.6, 0, 13.8), 0.0, 5.0, 3.4, 6.9, Color(0.49, 0.45, 0.42), true)
	greybox_block(Vector3(11.9, 0, 13.8), 0.0, 3.0, 3.4, 9.0, Color(0.43, 0.45, 0.49), true)
	# 西/东内侧楼 (面西/东主街, 广场与院落之间地块)
	greybox_block(Vector3(-26.3, 0, 0.0), -PI / 2.0, 5.2, 3.4, 6.6, Color(0.48, 0.44, 0.42), true)
	greybox_block(Vector3(26.3, 0, 0.0), PI / 2.0, 5.2, 3.4, 7.4, Color(0.45, 0.47, 0.50), true)
	# 东北/西北广场侧楼 (面广场)
	greybox_block(Vector3(21.8, 0, -8.5), PI / 2.0, 8.0, 3.4, 7.8, Color(0.47, 0.45, 0.44), true)
	greybox_block(Vector3(-18.7, 0, -8.5), -PI / 2.0, 8.0, 3.4, 7.0, Color(0.49, 0.46, 0.43), true)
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
		var wb := building(Vector3(-38.6, 0, bz), Vector3(10.0, 8.6 + (i % 2) * 2.0, 3.8), PI / 2.0,
			Color(0.44, 0.43, 0.46), 5)
		var wr := _foot_rect(Vector3(-38.6, 0, bz), 10.0, 3.8, PI / 2.0)
		add_obstacle(wr)
		_mark_occluder(wb, wr) # v0.12 西侧为前景
		building(Vector3(38.6, 0, bz), Vector3(10.0, 9.4 + (i % 2) * 1.6, 3.8), -PI / 2.0,
			Color(0.43, 0.44, 0.48), 5)
		add_obstacle(_foot_rect(Vector3(38.6, 0, bz), 10.0, 3.8, -PI / 2.0))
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
	neon_vertical(Vector3(-27.8, 3.4, -3.2), -PI / 2.0, "夜市", Color(1.0, 0.38, 0.52), true)
	neon_vertical(Vector3(27.8, 3.4, 3.2), -PI / 2.0, "義體", Color(0.35, 0.92, 0.95))
	neon_vertical(Vector3(-8.2, 3.2, -14.7), 0.0, "旅館", Color(1.0, 0.55, 0.30))
	wire(Vector3(-22.5, 5.4, -14.6), Vector3(-11.8, 5.8, -14.6), 0.7, true)
	wire(Vector3(-5.9, 5.8, -14.6), Vector3(15.0, 5.4, -14.6), 0.7, true)
	wire(Vector3(-8.6, 4.2, -1.6), Vector3(0.0, 4.4, -6.2), 0.6, true)
	wire(Vector3(0.0, 4.4, 6.2), Vector3(8.8, 4.2, 1.8), 0.6, true)
	# v0.11 串灯加密 (中央广场/支路口, 不提全局亮度)
	wire(Vector3(-8.6, 4.3, 1.8), Vector3(0.0, 4.5, 6.2), 0.65, true)
	wire(Vector3(-5.2, 4.4, -6.2), Vector3(5.2, 4.4, -6.2), 0.7, true)
	wire(Vector3(-5.2, 4.4, 6.2), Vector3(5.2, 4.4, 6.2), 0.7, true)
	wire(Vector3(-22.5, 5.2, -13.2), Vector3(-15.0, 4.6, -8.0), 0.7, true)
	wire(Vector3(15.0, 4.6, 8.0), Vector3(22.5, 5.2, 13.2), 0.7, true)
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
		{"id": "pawn", "name": "当铺", "pos": Vector3(-16.8, 0, -13.0)},
		{"id": "hotel", "name": "旅馆", "pos": Vector3(-11.1, 0, -13.0)},
		{"id": "bar", "name": "酒吧", "pos": Vector3(15.0, 0, -13.0)},
		{"id": "cyber", "name": "义体维修", "pos": Vector3(22.5, 0, 19.2)},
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


## v0.12 按平面图v2重建: 初版不动区 x[-13.1,13] z[-10.7,8] 原坐标原角度,
## 只在外围扩建 (西街三店/东北酒吧/东南義體/西南废墟/南大篷摊/前景屋顶/口字环路)
func build_ruins_v12() -> void:
	# 西南废墟院落 x[-26,-15] z[10,19], 入口朝东 (东墙门洞 z13..16)
	var conc := M(Color(0.72, 0.69, 0.64), 0.97, 0.0, Color(0, 0, 0), 0.0, "cc0_concrete.jpg", Vector2(2.2, 1))
	var conc_d := M(Color(0.56, 0.54, 0.50), 0.97, 0.0, Color(0, 0, 0), 0.0, "cc0_concrete.jpg", Vector2(1.6, 1))
	box(self, Vector3(-34.50, 0.02, 21.50), Vector3(-3.00, 0.04, 16.00),
		M(Color(0.60, 0.57, 0.52), 0.98, 0.0, Color(0, 0, 0), 0.0, "cc0_concrete.jpg", Vector2(4, 3)), Vector3.ZERO, false)
	var walls := [
		[Vector3(-37.50, 0.55, 17.15), Vector3(5.0, 1.1, 0.3)],
		[Vector3(-31.00, 0.5, 17.15), Vector3(4.0, 1.0, 0.3)],
		[Vector3(-36.00, 0.5, 25.85), Vector3(8.0, 1.0, 0.3)],
		[Vector3(-30.50, 0.55, 25.85), Vector3(3.0, 1.1, 0.3)],
		[Vector3(-39.85, 0.6, 19.50), Vector3(0.3, 1.2, 5.0)],
		[Vector3(-39.85, 0.55, 24.00), Vector3(0.3, 1.1, 4.0)],
		[Vector3(-29.15, 0.55, 18.50), Vector3(0.3, 1.1, 3.0)],
		[Vector3(-29.15, 0.5, 24.50), Vector3(0.3, 1.0, 3.0)],
	]
	for wspec in walls:
		box(self, wspec[0], wspec[1], conc)
		add_obstacle(Rect2(wspec[0].x - wspec[1].x * 0.5, wspec[0].z - wspec[1].z * 0.5, wspec[1].x, wspec[1].z))
	for gp in [Vector3(-29.15, 0.85, 20.00), Vector3(-29.15, 0.85, 23.00)]:
		box(self, gp, Vector3(0.36, 1.7, 0.36), conc_d)
	# 院内残楼 (西北角) + 断梁贴图/斜梁几何 + 海报墙
	var rb := Node3D.new()
	rb.position = Vector3(-37.20, 0, 19.60)
	add_child(rb)
	box(rb, Vector3(0, 1.55, -1.6), Vector3(3.6, 3.1, 0.3), conc)
	box(rb, Vector3(-1.65, 1.35, 0), Vector3(0.3, 2.7, 3.4), conc)
	box(rb, Vector3(1.65, 0.95, -0.8), Vector3(0.3, 1.9, 1.8), conc_d)
	box(rb, Vector3(-0.9, 1.15, 1.6), Vector3(1.7, 2.3, 0.3), conc)
	box(rb, Vector3(0.65, 1.85, -1.43), Vector3(0.72, 0.95, 0.06),
		M(Color("#3a2812"), 0.5, 0.0, Color(1.0, 0.62, 0.30), 0.9), Vector3.ZERO, false)
	for i in range(4):
		tube(rb, Vector3(-1.5 + i * 0.95, 3.15, -1.6), Vector3(-1.35 + i * 0.95, 2.45, 1.5), 0.055,
			M(Color(0.9, 0.88, 0.85), 0.92, 0.0, Color(0, 0, 0), 0.0, "nightmarket/tex/nm2_ruin_beam.png", Vector2(2, 1)))
	nm_panel(rb, Vector3(0, 1.48, -1.43), Vector2(3.3, 2.65), "tex/nm2_ruin_beam.png", Color(0.88, 0.88, 0.88), 0.0)
	nm_panel(rb, Vector3(-1.48, 1.32, 0), Vector2(3.0, 2.35), "tex/nm2_wall_posters_b.png",
		Color(0.82, 0.82, 0.82), 0.0, Vector3(0, PI / 2.0, 0))
	nm_decal(rb, Vector3(1.05, 1.25, -1.40), Vector2(1.05, 1.52), "plaster_damage.png")
	omni(rb, Vector3(0.2, 1.5, 0.3), Color(1.0, 0.64, 0.34), 0.85, 4.5)
	add_obstacle(Rect2(-39.10, 17.85, 3.8, 0.35))
	add_obstacle(Rect2(-39.10, 18.00, 0.35, 3.4))
	add_obstacle(Rect2(-35.75, 18.70, 0.35, 1.9))
	add_obstacle(Rect2(-38.90, 21.05, 1.9, 0.35))
	_mark_occluder(rb, Rect2(-39.10, 17.85, 3.8, 3.55))
	for i in range(18):
		var rp := Vector3(rng.randf_range(-39.4, -29.8), 0.07, rng.randf_range(17.6, 25.4))
		if rp.x > -35.5 and rp.x < -31.5 and rp.z > 20.0 and rp.z < 24.0:
			continue
		box(self, rp, Vector3(rng.randf_range(0.2, 0.55), rng.randf_range(0.08, 0.24), rng.randf_range(0.2, 0.5)),
			conc_d, Vector3(0, rng.randf_range(0, PI), 0), false)
	crate_stack(Vector3(-30.20, 0, 24.90), 0.4, 3)
	add_obstacle(Rect2(-30.90, 24.20, 1.4, 1.4))
	barrel(Vector3(-38.90, 0, 24.80), Color(0.5, 0.45, 0.4))
	add_obstacle(Rect2(-39.30, 24.40, 0.8, 0.8))
	nm_ground(self, Vector3(-34.50, 0.045, 21.50), Vector2(6.4, 5.4), "tex/asphalt_patch.png",
		0.35, Color(0.92, 0.92, 0.92), 0.58)
	nm_ground(self, Vector3(-32.20, 0.055, 23.20), Vector2(1.7, 2.45), "decals/road_cracks.png",
		0.7, Color(0.84, 0.84, 0.84), 1.0, true)
	omni(self, Vector3(-34.50, 2.6, 21.50), Color(1.0, 0.66, 0.36), 2.1, 9.5)
	glow_flat(self, Vector3(-34.50, 0.05, 21.50), Vector2(6.0, 5.0), Color(1.0, 0.62, 0.32), 0.20)
	# v0.12fix 废墟补光: 入口路灯+残楼暖光门洞, 全景可读
	street_lamp(Vector3(-28.60, 0, 21.50), -PI / 2.0)
	omni(self, Vector3(-37.00, 1.6, 20.40), Color(1.0, 0.64, 0.34), 1.35, 6.5)
	box(self, Vector3(-35.55, 1.05, 21.05), Vector3(0.95, 2.1, 0.06),
		M(Color("#3a2812"), 0.5, 0.0, Color(1.0, 0.62, 0.30), 1.15), Vector3.ZERO, false)
	label3d(self, "废墟院落", Vector3(-34.50, 2.7, 21.50), 0.38, Color(0.92, 0.82, 0.66), 0.0, true, 8)

func build_district_v12() -> void:
	# ---- 初版不动区: 原函数原参数 (地面广场/北排西楼/五摊夜診所竖牌/电线/道具) ----
	build_ground()
	build_buildings()
	build_stalls_and_signs()
	build_wires()
	build_props()
	# 初版碰撞矩形 (只登记碰撞, 不移动任何初版物件)
	for r in [Rect2(-10.8, -10.3, 6.4, 3.4), Rect2(-4.3, -10.8, 5.8, 3.6),
			Rect2(1.6, -10.55, 6.0, 3.5), Rect2(7.6, -10.1, 5.2, 3.4),
			Rect2(-12.9, -5.6, 3.4, 6.8), Rect2(-13.1, 0.9, 3.4, 5.4),
			Rect2(-8.0, -6.3, 3.4, 2.6), Rect2(-3.7, -7.1, 2.8, 2.3),
			Rect2(-0.2, -6.9, 3.3, 2.9), Rect2(-10.1, -2.0, 2.4, 2.8),
			Rect2(-9.9, 2.0, 2.4, 2.8), Rect2(4.2, -7.15, 4.4, 1.3),
			Rect2(-5.6, -4.3, 1.4, 1.4), Rect2(3.6, -4.9, 1.4, 1.4),
			Rect2(-8.3, 1.2, 1.4, 1.4), Rect2(7.9, -4.1, 1.4, 1.4),
			Rect2(-4.6, -2.2, 1.4, 1.4), Rect2(7.4, -0.1, 1.2, 1.6),
			Rect2(10.25, 2.95, 0.6, 1.3), Rect2(-6.3, 6.9, 1.4, 1.4)]:
		add_obstacle(r)
	# Hao: 北排两楼间缝隙不可通过 (截图后巷 x~-4.55, 串燒/修理摊后)
	# 封死巷体全深+楼间0.1m缝, 只加碰撞不移动初版物件; 同排另一楼缝一并封
	add_obstacle(Rect2(-5.3, -10.8, 1.5, 5.9)) # 後巷: x[-5.3,-3.8] z[-10.8,-4.9] 封到巷口
	add_obstacle(Rect2(1.15, -10.8, 0.85, 4.2)) # 修理/麵館后楼缝 x[1.15,2.0]
	# ---- 外围地面: 暗基底 + 口字环路湿沥青 (nm2湿沥青+粗糙度, 局部不镜面) ----
	# 暗基底同样在地铁楼梯井切洞 (v0.12fix6), 不切则基底面横切楼梯井
	for r in [Rect2(-58.0, -46.0, 69.3, 96.0), Rect2(15.1, -46.0, 42.9, 96.0),
			Rect2(11.3, -46.0, 3.8, 39.3), Rect2(11.3, 0.0, 3.8, 50.0)]:
		var base := MeshInstance3D.new()
		var bpm := PlaneMesh.new()
		bpm.size = r.size
		bpm.material = M(Color(0.30, 0.30, 0.33), 0.97, 0.0, Color(0, 0, 0), 0.0,
			"cc0_asphalt.jpg", Vector2(r.size.x / 6.44, r.size.y / 8.0))
		base.mesh = bpm
		base.position = Vector3(r.get_center().x, -0.08, r.get_center().y)
		add_child(base)
	# 路面材质逐段按尺寸生成 (road_mat), 见下
	# v0.12fix2 湿沥青单层无重叠分区: 原7块同高互相重叠(四角/铁拉门空地/
	# 连接段)顶面共面z-fighting大面积闪烁。以下分区并集与原一致但互不重叠,
	# 顶面统一0.02。主干道净宽12.8-13m + 铁拉门前20x18空地不变。
	for r in [Rect2(-26.0, -29.0, 12.9, 58.0), # 西街
			Rect2(-13.1, -23.5, 28.1, 12.8), # 北街西段
			Rect2(15.0, -23.8, 20.0, 18.0), # 铁拉门前20x18空地
			Rect2(35.0, -23.5, 1.0, 12.8), # 北街东端条
			Rect2(-13.1, -10.7, 24.6, 2.7), # 北连接段
			Rect2(11.5, -10.7, 3.5, 4.0), # 东连接段西条北段 (地铁井切洞 v0.12fix6)
			Rect2(11.5, 0.0, 3.5, 8.0), # 东连接段西条南段
			Rect2(15.0, -5.8, 11.0, 13.8), # 东街中段
			Rect2(-13.1, 8.0, 49.1, 13.0), # 南街
			Rect2(13.0, 21.0, 13.0, 8.0)]: # 东街南段
		box(self, Vector3(r.get_center().x, 0.005, r.get_center().y),
			Vector3(r.size.x, 0.03, r.size.y), road_mat(r.size), Vector3.ZERO, false)
	# 环路地面贴花: 井盖/裂缝/磨损标线/破沥青 (无碰撞)
	for mp in [Vector3(-19.5, 0, -17.0), Vector3(19.5, 0, -17.0), Vector3(-19.5, 0, 14.5),
			Vector3(19.5, 0, 14.5), Vector3(0.0, 0, -17.0), Vector3(0.0, 0, 14.5)]:
		nm_ground(self, mp + Vector3(0, 0.04, 0), Vector2(0.84, 1.26), "decals/manhole.png",
			0.0, Color(0.86, 0.86, 0.86), 1.0, true)
	for spec in [[Vector3(-19.5, 0, -4.0), 0.4], [Vector3(19.5, 0, 4.0), -0.7],
			[Vector3(-8.0, 0, -17.0), 0.9], [Vector3(8.0, 0, 14.5), 0.2]]:
		nm_ground(self, spec[0] + Vector3(0, 0.038, 0), Vector2(1.75, 2.5), "decals/road_cracks.png",
			spec[1], Color(0.84, 0.84, 0.84), 1.0, true)
	for i in range(5):
		nm_ground(self, Vector3(-14.0 + i * 7.0, 0.036, -17.0), Vector2(0.62, 3.4),
			"decals/yellow_lane_dashes.png", -PI / 2.0, Color(0.85, 0.85, 0.85), 1.0, true)
		nm_ground(self, Vector3(-14.0 + i * 7.0, 0.036, 14.5), Vector2(0.62, 3.4),
			"decals/yellow_lane_dashes.png", -PI / 2.0, Color(0.85, 0.85, 0.85), 1.0, true)
	# 马路裂缝/补丁贴花加密 (打散平铺重复, 贴花层0.09不闪烁)
	for spec in [[Vector3(-21.0, 0, -12.0), 0.7], [Vector3(-18.0, 0, 2.0), -0.4],
			[Vector3(-22.0, 0, 16.0), 1.2], [Vector3(-6.0, 0, -19.0), 0.2],
			[Vector3(8.0, 0, -15.0), -0.9], [Vector3(22.0, 0, -18.0), 0.5],
			[Vector3(19.0, 0, 6.0), 1.0], [Vector3(24.0, 0, 16.0), -0.3],
			[Vector3(-12.0, 0, 15.0), 0.8], [Vector3(2.0, 0, 12.0), -1.1],
			[Vector3(14.0, 0, 18.0), 0.4], [Vector3(-24.0, 0, -22.0), -0.6]]:
		nm_ground(self, spec[0] + Vector3(0, 0.038, 0), Vector2(2.2, 3.1),
			"decals/road_cracks.png", spec[1], Color(0.70, 0.72, 0.76), 0.85, true)
	# ---- 西街连续店铺 (平面图: x[-26,-19] 门面朝东, 武器店/當舖/旅館一家挨一家) ----
	greybox_block(Vector3(-32.4, 0, -4.0), PI / 2.0, 21.0, 2.6, 8.6, Color(0.45, 0.44, 0.47), true)
	shop_at(Vector3(-29.6, 0, -10.5), PI / 2.0, 7.0, 6.6, "武器店", Color(1.0, 0.30, 0.26), "awn_red.png", "weapon", Color(0.50, 0.44, 0.42))
	shop_at(Vector3(-29.6, 0, -4.0), PI / 2.0, 6.0, 7.4, "當舖", Color(1.0, 0.78, 0.30), "awn_mustard.png", "pawn", Color(0.48, 0.46, 0.40))
	shop_at(Vector3(-29.6, 0, 2.5), PI / 2.0, 7.0, 8.4, "旅館", Color(0.40, 0.92, 0.90), "awn_teal.png", "hotel", Color(0.44, 0.46, 0.52))
	greybox_block(Vector3(-29.5, 0, -20.5), PI / 2.0, 7.0, 6.6, 9.0, Color(0.46, 0.45, 0.48), true) # 西北民居
	# ---- 东北酒吧 + 仓库 (平面图: x[13,22] 朝南圆桌, 东侧仓库红卷帘) ----
	shop_at(Vector3(17.5, 0, -26.4), 0.0, 9.0, 6.8, "酒吧", Color(1.0, 0.36, 0.30), "awn_red.png", "bar", Color(0.52, 0.42, 0.38))
	for tp in [Vector3(15.2, 0, -22.6), Vector3(17.5, 0, -22.2), Vector3(19.8, 0, -22.6)]:
		cyl(self, tp + Vector3(0, 0.74, 0), 0.55, 0.06, M(Color("#6a5138"), 0.8))
		cyl(self, tp + Vector3(0, 0.37, 0), 0.06, 0.74, M(Color("#33302c"), 0.6, 0.5))
		sph(self, tp + Vector3(0.1, 0.86, 0.05), 0.07, M(Color("#3a2a14"), 0.4, 0.0, Color(1.0, 0.66, 0.32), 2.2))
		for sa in [0.6, 2.7, 4.8]:
			cyl(self, tp + Vector3(cos(sa) * 0.85, 0.24, sin(sa) * 0.85), 0.19, 0.48, M(Color("#4c4034"), 0.85))
		add_obstacle(Rect2(tp.x - 0.6, tp.z - 0.6, 1.2, 1.2))
	var wh := greybox_block(Vector3(27.5, 0, -26.4), 0.0, 6.0, 5.2, 5.8, Color(0.42, 0.42, 0.46), false)
	nm_panel(wh, Vector3(0, 1.55, 2.66), Vector2(3.4, 3.1), "tex/nm2_warehouse_shutter.png",
		Color(0.96, 0.92, 0.92), 0.22, Vector3.ZERO, Color(1.0, 0.42, 0.36))
	sph(wh, Vector3(0, 3.4, 2.8), 0.09, M(Color("#330d0a"), 0.4, 0.0, Color(1.0, 0.22, 0.16), 2.8))
	omni(wh, Vector3(0, 2.2, 3.4), Color(1.0, 0.30, 0.24), 1.15, 6.0)
	glow_flat(wh, Vector3(0, 0.04, 3.6), Vector2(4.2, 2.6), Color(1.0, 0.30, 0.24), 0.16)
	crate_stack(Vector3(34.2, 0, -22.9), 0.3, 3)
	add_obstacle(Rect2(33.5, -23.6, 1.4, 1.4))
	# 北街中段背景楼 (初版北排之后, 不遮初版门面)
	greybox_block(Vector3(-6.0, 0, -26.6), 0.0, 11.0, 4.6, 9.4, Color(0.44, 0.45, 0.49), false)
	greybox_block(Vector3(6.0, 0, -26.6), 0.0, 11.0, 4.6, 8.6, Color(0.47, 0.45, 0.46), false)
	# ---- 东南義體維修 (平面图: x[19,28] z[9,17] 门面朝西对东街) ----
	greybox_block(Vector3(34.2, 0, 13.0), -PI / 2.0, 9.0, 2.6, 7.6, Color(0.43, 0.46, 0.50), false)
	shop_at(Vector3(30.6, 0, 13.0), -PI / 2.0, 8.0, 6.0, "義體維修", Color(0.35, 0.95, 0.92), "awn_teal.png", "cyber", Color(0.40, 0.46, 0.50))
	# v0.12fix 義體維修南侧转角门面 (相机东南侧): 青招牌+橱窗展示图, 西门面位置不变
	neon_sign(self, "義體維修", Vector3(30.6, 3.68, 17.28), 0.62, Color(0.35, 0.95, 0.92), false, 0.0, "signs/cyber.png")
	nm_panel(self, Vector3(30.6, 1.35, 17.06), Vector2(2.9, 2.3), "tex/cyber_showroom.png", Color(0.92, 0.92, 0.92), 0.48)
	box(self, Vector3(30.6, 2.78, 17.55), Vector3(3.3, 0.06, 1.1), M(Color(0.72, 1.02, 1.02), 0.92, 0.0, Color(0, 0, 0), 0.0, "awn_teal.png", Vector2(1.6, 1)), Vector3(0.34, 0, 0))
	omni(self, Vector3(30.6, 2.1, 18.4), Color(0.40, 0.92, 0.88), 1.5, 7.0)
	glow_flat(self, Vector3(30.6, 0.04, 18.2), Vector2(4.0, 2.6), Color(0.35, 0.95, 0.92), 0.15)
	for i in range(7):
		box(self, Vector3(27.6, 0.045, 10.2 + i * 0.95), Vector3(0.30, 0.02, 0.62),
			M(Color("#c8a028") if i % 2 == 0 else Color("#1c1c1e"), 0.85), Vector3(0, 0.6, 0), false)
	# v0.12fix4纠正: 东侧篮球场撤除, 恢复东侧填充楼+铁拉门20x18空地原状
	greybox_block(Vector3(36.8, 0, -14.0), -PI / 2.0, 9.0, 2.6, 7.4, Color(0.44, 0.45, 0.48), false)
	greybox_block(Vector3(36.8, 0, 2.0), -PI / 2.0, 9.0, 2.6, 6.8, Color(0.46, 0.44, 0.47), false)
	# ---- 西南废墟 + 南大篷摊 + 前景屋顶 ----
	build_ruins_v12()
	var big_stall := stall_at(Vector3(0.0, 0, 23.4), 0.0, "awn_mustard.png", "雜 貨",
		Color(0.55, 0.95, 0.80), [Color("#8a7a52"), Color("#5e6a72"), Color("#a88a52"), Color("#6e8a6a")])
	big_stall.scale = Vector3(1.7, 1.3, 1.45)
	add_obstacle(Rect2(-2.8, 21.9, 5.6, 3.0))
	nm_panel(big_stall, Vector3(-1.62, 1.58, 0.55), Vector2(1.35, 1.35), "tex/sign_sheet.png",
		Color(0.92, 0.92, 0.92), 0.36, Vector3(0, -PI / 2.0, 0))
	for i in range(4):
		foreground_roof(Vector3(-13.5 + i * 9.0, 0, 29.0), 8.6, 3.9 + (i % 3) * 0.5, Color(0.47, 0.45, 0.49))
	# 南街两侧填充 (前景屋顶与环路之间不留空)
	greybox_block(Vector3(-9.5, 0, 23.6), 0.0, 6.0, 4.4, 4.6, Color(0.48, 0.45, 0.43), true)
	greybox_block(Vector3(9.5, 0, 23.6), 0.0, 6.0, 4.4, 5.0, Color(0.45, 0.47, 0.50), true)
	# ---- 外围背景楼群 (环外剪影, 不占可行走) ----
	for i in range(5):
		var bx := -24.0 + i * 12.0
		var nb := building(Vector3(bx, 0, -34.4), Vector3(10.4, 7.0 + (i % 3) * 0.8, 3.8), 0.0,
			Color(0.42, 0.43, 0.48), 5)
		add_obstacle(_foot_rect(Vector3(bx, 0, -34.4), 10.4, 3.8, 0.0))
	for i in range(3):
		var bz := -20.0 + i * 16.0
		var wb := building(Vector3(-40.4, 0, bz), Vector3(10.6, 6.4 + (i % 2) * 1.0, 3.8), PI / 2.0,
			Color(0.44, 0.43, 0.46), 5)
		var wr := _foot_rect(Vector3(-40.4, 0, bz), 10.6, 3.8, PI / 2.0)
		add_obstacle(wr)
		_mark_occluder(wb, wr)
		var eb := building(Vector3(40.4, 0, bz), Vector3(10.6, 5.8 + (i % 2) * 0.9, 3.8), -PI / 2.0,
			Color(0.43, 0.44, 0.48), 4) # v0.12fix 东侧前景背景楼压低+淡化, 不挡酒吧/義體
		var er := _foot_rect(Vector3(40.4, 0, bz), 10.6, 3.8, -PI / 2.0)
		add_obstacle(er)
		_mark_occluder(eb, er)
	# ---- 路灯 / 竖牌 / 串灯 (环路沿途) ----
	for lp in [[Vector3(-25.6, 0, -14.0), PI / 2.0], [Vector3(-25.6, 0, -4.0), PI / 2.0],
			[Vector3(-25.6, 0, 6.0), PI / 2.0], [Vector3(-25.6, 0, 16.0), PI / 2.0],
			[Vector3(-12.0, 0, -23.1), 0.0], [Vector3(0.0, 0, -23.1), 0.0], [Vector3(12.0, 0, -23.1), 0.0],
			[Vector3(25.6, 0, -2.0), -PI / 2.0], [Vector3(25.6, 0, 8.0), -PI / 2.0],
			[Vector3(-12.0, 0, 20.6), PI], [Vector3(12.0, 0, 20.6), PI]]:
		street_lamp(lp[0], lp[1])
	neon_vertical(Vector3(-26.4, 3.4, -13.6), PI / 2.0, "夜市", Color(1.0, 0.38, 0.52), true)
	neon_vertical(Vector3(26.4, 3.4, 8.4), -PI / 2.0, "義體", Color(0.35, 0.92, 0.95))
	wire(Vector3(-26.6, 5.2, -10.5), Vector3(-13.4, 5.6, -8.0), 0.7, true)
	wire(Vector3(-26.6, 5.2, 2.5), Vector3(-13.4, 5.4, 4.0), 0.7, true)
	wire(Vector3(13.4, 5.4, -20.0), Vector3(21.6, 5.2, -23.8), 0.65, true)
	wire(Vector3(-6.0, 4.6, 20.8), Vector3(6.0, 4.6, 20.8), 0.7, true)
	# 杂物贴边
	for cp in [Vector3(-25.4, 0, -22.2), Vector3(-25.4, 0, 20.2), Vector3(25.4, 0, 20.2)]:
		crate_stack(cp, rng.randf_range(0, 0.6), 3)
		add_obstacle(Rect2(cp.x - 0.7, cp.z - 0.7, 1.4, 1.4))
	for bp in [Vector3(-25.5, 0, -7.4), Vector3(25.5, 0, 6.0), Vector3(-7.0, 0, 20.4), Vector3(7.0, 0, -22.4)]:
		barrel(bp, Color(0.52, 0.55, 0.58))
		add_obstacle(Rect2(bp.x - 0.4, bp.z - 0.4, 0.8, 0.8))
	# v0.12fix 广场南半填充层次: 箱桶/伞桌/串灯贴边, 中央留空可战 (不动初版建筑摊位)
	crate_stack(Vector3(-6.2, 0, 6.4), 0.3, 4)
	add_obstacle(Rect2(-6.9, 5.7, 1.4, 1.4))
	crate_stack(Vector3(6.4, 0, 5.6), -0.4, 3)
	add_obstacle(Rect2(5.7, 4.9, 1.4, 1.4))
	for bp2 in [Vector3(-7.4, 0, 5.2), Vector3(7.6, 0, 6.6), Vector3(5.2, 0, 7.2)]:
		barrel(bp2, Color(0.54, 0.50, 0.44))
		add_obstacle(Rect2(bp2.x - 0.4, bp2.z - 0.4, 0.8, 0.8))
	for tp2 in [Vector3(-3.4, 0, 5.4), Vector3(2.8, 0, 6.2)]:
		cyl(self, tp2 + Vector3(0, 0.74, 0), 0.55, 0.06, M(Color("#6a5138"), 0.8))
		cyl(self, tp2 + Vector3(0, 0.37, 0), 0.06, 0.74, M(Color("#33302c"), 0.6, 0.5))
		sph(self, tp2 + Vector3(0.1, 0.86, 0.05), 0.07, M(Color("#3a2a14"), 0.4, 0.0, Color(1.0, 0.66, 0.32), 2.2))
		for sa2 in [0.6, 2.7, 4.8]:
			cyl(self, tp2 + Vector3(cos(sa2) * 0.85, 0.24, sin(sa2) * 0.85), 0.19, 0.48, M(Color("#4c4034"), 0.85))
		add_obstacle(Rect2(tp2.x - 0.6, tp2.z - 0.6, 1.2, 1.2))
	wire(Vector3(-8.6, 4.2, 3.6), Vector3(0.0, 4.5, 7.4), 0.65, true)
	wire(Vector3(0.0, 4.5, 7.4), Vector3(8.8, 4.2, 3.8), 0.65, true)
	omni(self, Vector3(0.0, 2.6, 5.8), Color(1.0, 0.70, 0.42), 0.85, 8.0)
	# ---- 外围氛围分区光 (Hao: 赛博朋克分区色调, 酒吧区粉红桃红) ----
	# 大面积极淡加色地面溢光 + 分区点光 (人物进区自动染色), 不改初版广场光色。
	# 酒吧/铁拉门空地: 粉红+桃红霓虹溢满街道
	# v0.12fix4 粉光落地: 光源=电箱上粉红招财猫霓虹 (酒吧门前),
	# 删除无源大面积粉色溢光; 酒吧门前保留桃红小溢光对齐酒吧招牌/圆桌灯
	omni(self, Vector3(16.5, 2.6, -22.5), Color(1.0, 0.45, 0.34), 0.9, 10.0)
	glow_flat(self, Vector3(17.5, 0.04, -21.5), Vector2(11.0, 6.5), Color(1.0, 0.48, 0.36), 0.07)
	# 西街: 暖黄市井
	omni(self, Vector3(-22.0, 3.0, -4.0), Color(1.0, 0.62, 0.28), 1.3, 16.0)
	glow_flat(self, Vector3(-21.0, 0.04, -4.0), Vector2(13.0, 36.0), Color(1.0, 0.60, 0.28), 0.07)
	# 东街/義體: 青色冷光
	omni(self, Vector3(23.0, 3.0, 9.0), Color(0.20, 0.90, 0.90), 1.4, 16.0)
	glow_flat(self, Vector3(21.0, 0.04, 9.0), Vector2(15.0, 26.0), Color(0.22, 0.88, 0.88), 0.08)
	# 西南废墟: 冷蓝月色 (残楼暖门洞保留对比)
	omni(self, Vector3(-32.0, 3.2, 20.0), Color(0.35, 0.50, 1.0), 1.1, 15.0)
	glow_flat(self, Vector3(-30.0, 0.04, 18.0), Vector2(18.0, 13.0), Color(0.34, 0.50, 1.0), 0.07)
	# 南街: 紫罗兰
	omni(self, Vector3(0.0, 3.0, 15.0), Color(0.62, 0.35, 1.0), 1.05, 17.0)
	glow_flat(self, Vector3(0.0, 0.04, 15.0), Vector2(36.0, 12.0), Color(0.60, 0.34, 1.0), 0.06)
	# 北街西段: 青蓝过渡到酒吧粉红
	omni(self, Vector3(-4.0, 3.0, -18.0), Color(0.30, 0.55, 0.95), 0.95, 16.0)
	glow_flat(self, Vector3(-6.0, 0.04, -17.0), Vector2(28.0, 12.0), Color(0.30, 0.54, 0.95), 0.06)
	build_basketball_court()
	build_maneki_electric_box(Vector3(13.9, 0, -21.3)) # 酒吧粉光源, 与球场无关保留原位
	build_metro_entrance()
	# ---- 交互点 (店门前环路上) ----
	interact_points = [
		{"id": "weapon", "name": "武器店", "pos": Vector3(-25.4, 0, -10.5)},
		{"id": "pawn", "name": "当铺", "pos": Vector3(-25.4, 0, -4.0)},
		{"id": "hotel", "name": "旅馆", "pos": Vector3(-25.4, 0, 2.5)},
		{"id": "bar", "name": "酒吧", "pos": Vector3(17.5, 0, -21.6)},
		{"id": "cyber", "name": "义体维修", "pos": Vector3(26.6, 0, 13.0)},
		{"id": "metro", "name": "地铁入口", "pos": Vector3(15.9, 0, 0.2)},
		{"id": "clinic", "name": "夜诊所", "pos": Vector3(6.4, 0, -3.4)},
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
		# Hao: 小字与大招牌重复, 删除小字标签只留光圈+大招牌

# ---------- v0.12fix4 篮球场 20x40 + 电箱招财猫 ----------
# Hao纠正: 篮球场在最西北黑暗区域向西北扩展 (原东侧落位错误已撤, 东侧恢复原状)
# 深蓝破旧塑胶/篮筐/破败观众座椅/白色管状灯; 与已有建筑零重叠零遮挡。
# 贴图缺口(已列Hao): 深蓝塑胶地面/球场线/篮板/座椅/围网 均为程序替代。
func _court_line(a: Vector3, b: Vector3, mat: Material, w := 0.09) -> void:
	var d := b - a
	var len := Vector2(d.x, d.z).length()
	if len < 0.01:
		return
	box(self, (a + b) * 0.5 + Vector3(0, 0.045, 0), Vector3(len, 0.012, w), mat,
		Vector3(0, -atan2(d.z, d.x), 0), false)

func build_basketball_court() -> void:
	# Hao纠正: 篮球场在最西北黑暗区域, 向西北扩展可走到地区, 与已有建筑零重叠零遮挡
	# 落位 x[-70,-30] z[-50,-30] (40x20东西长轴), 西北民居/北背景楼/西街店铺均在其东南外
	# 连接巷 x[-32,-26] z[-30,-24] 接西街北端; 南围网东端留门洞
	var cx := -50.0
	var cz := -40.0
	# 扩建区暗基底 (只向西/北外扩, 不压任何已有建筑)
	box(self, Vector3(-51.0, -0.04, -41.0), Vector3(42.0, 0.08, 22.0),
		M(Color(0.30, 0.30, 0.33), 0.97, 0.0, Color(0, 0, 0), 0.0, "cc0_asphalt.jpg", Vector2(12, 7)),
		Vector3.ZERO, false)
	# 连接巷地面 (湿沥青同环路, 顶面0.02单层)
	box(self, Vector3(-29.0, 0.005, -27.0), Vector3(6.0, 0.03, 6.0), road_mat(Vector2(6, 6)), Vector3.ZERO, false)
	street_lamp(Vector3(-26.6, 0, -27.5), PI / 2.0) # 巷口路灯指引入口
	# 深蓝破旧塑胶地面 40x20 (替代贴图: cc0沥青染色+补丁/裂缝/磨损)
	var court_mat := M(Color(0.36, 0.55, 1.02), 0.82, 0.0, Color(0.05, 0.10, 0.30), 0.35,
		"cc0_asphalt.jpg", Vector2(18, 9))
	box(self, Vector3(cx, 0.018, cz), Vector3(40.0, 0.036, 20.0), court_mat,
		Vector3.ZERO, false)
	var patch_cols := [Color(0.30, 0.46, 0.88), Color(0.42, 0.60, 1.02),
		Color(0.38, 0.42, 0.52), Color(0.33, 0.50, 0.94)]
	for i in range(46):
		var px := rng.randf_range(-69.0, -31.0)
		var pz := rng.randf_range(-49.0, -31.0)
		if pz < -47.2 and px > -62.5 and px < -37.5:
			continue # 北看台占地
		box(self, Vector3(px, 0.040, pz),
			Vector3(rng.randf_range(0.7, 2.6), 0.008, rng.randf_range(0.6, 2.2)),
			M(patch_cols[i % 4], 0.9, 0.0, Color(0.04, 0.08, 0.24), 0.3,
				"cc0_asphalt.jpg", Vector2(1.2, 1.2)),
			Vector3(0, rng.randf_range(0, PI), 0), false)
	for spec in [[Vector3(-58.0, 0, -36.0), 0.5], [Vector3(-42.0, 0, -44.0), -0.8],
			[Vector3(-52.0, 0, -34.0), 1.1], [Vector3(-36.0, 0, -38.0), 0.2]]:
		nm_ground(self, spec[0] + Vector3(0, 0.046, 0), Vector2(1.6, 2.3),
			"decals/road_cracks.png", spec[1], Color(0.55, 0.60, 0.75), 1.0, true)
	# 球场线 (磨损白: 半透明+断续缺段) 比赛面31x14
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.88, 0.90, 0.94, 0.62)
	line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line_mat.roughness = 0.85
	var line_dim := StandardMaterial3D.new()
	line_dim.albedo_color = Color(0.80, 0.84, 0.90, 0.34)
	line_dim.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line_dim.roughness = 0.9
	var x0 := -65.5
	var x1 := -34.5
	var z0 := -47.0
	var z1 := -33.0
	for seg in range(14): # 边线(南北)分段缺段
		var xa := x0 + (x1 - x0) * seg / 14.0
		var xb := x0 + (x1 - x0) * (seg + 1) / 14.0
		if seg % 5 != 3:
			_court_line(Vector3(xa, 0, z0), Vector3(xb, 0, z0), line_mat)
		if seg % 4 != 2:
			_court_line(Vector3(xa, 0, z1), Vector3(xb, 0, z1), line_mat)
	for seg in range(8): # 底线(东西)
		var za := z0 + (z1 - z0) * seg / 8.0
		var zb := z0 + (z1 - z0) * (seg + 1) / 8.0
		if seg % 4 != 1:
			_court_line(Vector3(x0, 0, za), Vector3(x0, 0, zb), line_mat)
		if seg % 5 != 4:
			_court_line(Vector3(x1, 0, za), Vector3(x1, 0, zb), line_mat)
	_court_line(Vector3(cx, 0, z0), Vector3(cx, 0, z1), line_mat) # 中线
	for i in range(28): # 中圈
		if i % 7 == 5:
			continue
		var a0 := TAU * i / 28.0
		var a1 := TAU * (i + 1) / 28.0
		_court_line(Vector3(cx + cos(a0) * 1.8, 0, cz + sin(a0) * 1.8),
			Vector3(cx + cos(a1) * 1.8, 0, cz + sin(a1) * 1.8), line_dim, 0.08)
	for end in [0, 1]: # 两端(西/东): 三分区+罚球区, dir=向场内
		var xe := x0 if end == 0 else x1
		var dir: float = 1.0 if end == 0 else -1.0
		var hx := xe + dir * 1.6 # 篮圈投影
		for i in range(20): # 三分弧 r6.25
			if i % 6 == 4:
				continue
			var t0 := -PI / 2.0 + PI * i / 20.0
			var t1 := -PI / 2.0 + PI * (i + 1) / 20.0
			_court_line(Vector3(hx + dir * cos(t0) * 6.25, 0, cz + sin(t0) * 6.25),
				Vector3(hx + dir * cos(t1) * 6.25, 0, cz + sin(t1) * 6.25), line_dim, 0.08)
		_court_line(Vector3(xe, 0, cz - 6.25), Vector3(hx, 0, cz - 6.25), line_dim, 0.08)
		_court_line(Vector3(xe, 0, cz + 6.25), Vector3(hx, 0, cz + 6.25), line_dim, 0.08)
		_court_line(Vector3(xe, 0, cz - 2.45), Vector3(xe + dir * 5.8, 0, cz - 2.45), line_mat, 0.08)
		_court_line(Vector3(xe, 0, cz + 2.45), Vector3(xe + dir * 5.8, 0, cz + 2.45), line_mat, 0.08)
		_court_line(Vector3(xe + dir * 5.8, 0, cz - 2.45), Vector3(xe + dir * 5.8, 0, cz + 2.45), line_mat, 0.08)
		box(self, Vector3(xe + dir * 2.9, 0.040, cz), Vector3(5.7, 0.008, 4.8),
			M(Color(0.52, 0.36, 0.48), 0.88, 0.0, Color(0.10, 0.05, 0.10), 0.3, "cc0_asphalt.jpg", Vector2(2.8, 2.4)), Vector3.ZERO, false)
		for i in range(16): # 罚球圈半圆
			var t0 := -PI / 2.0 + PI * i / 16.0
			var t1 := -PI / 2.0 + PI * (i + 1) / 16.0
			_court_line(Vector3(xe + dir * 5.8 + dir * cos(t0) * 1.8, 0, cz + sin(t0) * 1.8),
				Vector3(xe + dir * 5.8 + dir * cos(t1) * 1.8, 0, cz + sin(t1) * 1.8), line_dim, 0.08)
	# 篮架 x2 (西/东端): 斜撑柱+篮板+篮圈+破网
	var steel := M(Color("#3c4046"), 0.55, 0.7)
	var rust := M(Color("#6a4a34"), 0.85, 0.2)
	for end in [0, 1]:
		var xe := x0 if end == 0 else x1
		var dir: float = 1.0 if end == 0 else -1.0
		var pole := Vector3(xe - dir * 1.15, 0, cz)
		cyl(self, pole + Vector3(0, 1.95, 0), 0.11, 3.9, steel)
		tube(self, pole + Vector3(0, 0.25, 0), pole + Vector3(dir * 0.95, 3.1, 0), 0.055, rust)
		tube(self, pole + Vector3(0, 3.82, 0), Vector3(xe + dir * 1.05, 3.62, cz), 0.06, steel)
		box(self, pole + Vector3(-dir * 0.25, 0.30, 0), Vector3(0.7, 0.6, 0.85),
			M(Color("#4a4d52"), 0.9, 0.0, Color(0, 0, 0), 0.0, "cc0_concrete.jpg", Vector2(1, 1)))
		add_obstacle(Rect2(pole.x - 0.55, pole.z - 0.5, 1.1, 1.0))
		var board := Vector3(xe + dir * 1.05, 3.45, cz)
		box(self, board, Vector3(0.06, 1.05, 1.8),
			M(Color(0.78, 0.82, 0.86, 0.55), 0.35, 0.1), Vector3.ZERO, false)
		var frame_c := M(Color("#c8ccd2"), 0.6, 0.4)
		box(self, board + Vector3(0, 0.55, 0), Vector3(0.08, 0.07, 1.86), frame_c, Vector3.ZERO, false)
		box(self, board + Vector3(0, -0.55, 0), Vector3(0.08, 0.07, 1.86), frame_c, Vector3.ZERO, false)
		box(self, board + Vector3(0, 0, -0.92), Vector3(0.08, 1.12, 0.07), frame_c, Vector3.ZERO, false)
		box(self, board + Vector3(0, 0, 0.92), Vector3(0.08, 1.12, 0.07), frame_c, Vector3.ZERO, false)
		var org := M(Color("#c85a20"), 0.7)
		box(self, board + Vector3(dir * 0.045, -0.05, 0), Vector3(0.02, 0.05, 0.59), org, Vector3.ZERO, false)
		box(self, board + Vector3(dir * 0.045, -0.42, 0), Vector3(0.02, 0.05, 0.59), org, Vector3.ZERO, false)
		box(self, board + Vector3(dir * 0.045, -0.23, -0.29), Vector3(0.02, 0.42, 0.05), org, Vector3.ZERO, false)
		box(self, board + Vector3(dir * 0.045, -0.23, 0.29), Vector3(0.02, 0.42, 0.05), org, Vector3.ZERO, false)
		var rim := Vector3(xe + dir * 1.42, 3.05, cz)
		var tor := MeshInstance3D.new()
		var tm2 := TorusMesh.new()
		tm2.inner_radius = 0.20
		tm2.outer_radius = 0.235
		tm2.rings = 24
		tm2.material = M(Color("#b84a18"), 0.5, 0.6)
		tor.mesh = tm2
		tor.position = rim
		tor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tor)
		for i in range(8):
			if i == 3 or i == 6:
				continue
			var aa := TAU * i / 8.0
			var top := rim + Vector3(cos(aa) * 0.21, 0, sin(aa) * 0.21)
			var bot := rim + Vector3(cos(aa + 0.5) * 0.13, -0.34 - 0.05 * (i % 3), sin(aa + 0.5) * 0.13)
			tube(self, top, bot, 0.008, M(Color("#9aa0a4"), 0.9))
	# 北侧破败观众座椅三排 (阶梯+塑料座朝南, 缺座/歪斜/褪色; 背对街区不遮挡)
	var seat_cols := [Color("#9a4a42"), Color("#46688c"), Color("#a8924c"), Color("#7a6282")]
	for row in range(3):
		var sz := -47.9 - row * 0.85
		var sy := 0.42 + row * 0.46
		box(self, Vector3(cx, sy - 0.21, sz), Vector3(24.0, sy, 0.85),
			M(Color(0.42, 0.43, 0.46), 0.95, 0.0, Color(0, 0, 0), 0.0, "cc0_concrete.jpg", Vector2(6, 1)))
		for i in range(34):
			if (i * 7 + row * 3) % 9 == 4:
				continue
			var sx := -61.5 + i * 0.7
			var tilt: float = 0.16 if (i * 5 + row) % 11 == 3 else 0.0
			var sc: Color = seat_cols[(i + row) % 4]
			box(self, Vector3(sx, sy + 0.06, sz + 0.08), Vector3(0.46, 0.07, 0.42),
				M(sc, 0.8), Vector3(tilt, 0, tilt * 0.6), false)
			box(self, Vector3(sx, sy + 0.28, sz - 0.16), Vector3(0.46, 0.42, 0.07),
				M(sc.darkened(0.18), 0.8), Vector3(0.14 + tilt, 0, 0), false)
	add_obstacle(Rect2(-62.0, -50.0, 24.0, 2.7))
	# 围网四边, 南网东端留门洞接连接巷 (菱形网替代=半透明灰面+立柱横杆)
	var fence_mat := StandardMaterial3D.new()
	fence_mat.albedo_color = Color(0.62, 0.66, 0.70, 0.20)
	fence_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fence_mat.roughness = 0.6
	fence_mat.metallic = 0.5
	fence_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var fence_segs := [
		[Vector3(-69.9, 0, -49.9), Vector3(-30.1, 0, -49.9)], # 北
		[Vector3(-69.9, 0, -49.9), Vector3(-69.9, 0, -30.1)], # 西
		[Vector3(-30.1, 0, -49.9), Vector3(-30.1, 0, -30.1)], # 东
		[Vector3(-69.9, 0, -30.1), Vector3(-32.4, 0, -30.1)], # 南(东端门洞)
	]
	for fs in fence_segs:
		var fa: Vector3 = fs[0]
		var fb: Vector3 = fs[1]
		var fl := Vector2(fb.x - fa.x, fb.z - fa.z).length()
		var mid := (fa + fb) * 0.5
		var ang := -atan2(fb.z - fa.z, fb.x - fa.x)
		box(self, mid + Vector3(0, 1.55, 0), Vector3(fl, 3.1, 0.03), fence_mat,
			Vector3(0, ang, 0), false)
		tube(self, fa + Vector3(0, 3.12, 0), fb + Vector3(0, 3.12, 0), 0.03, steel)
		var np := int(fl / 3.2) + 1
		for i in range(np + 1):
			var pp := fa.lerp(fb, float(i) / float(np))
			cyl(self, pp + Vector3(0, 1.6, 0), 0.045, 3.2, steel)
		if absf(fb.x - fa.x) > absf(fb.z - fa.z):
			add_obstacle(Rect2(minf(fa.x, fb.x), fa.z - 0.09, fl, 0.18))
		else:
			add_obstacle(Rect2(fa.x - 0.09, minf(fa.z, fb.z), 0.18, fl))
	# 门洞双柱 (南网东端)
	for gp in [Vector3(-32.4, 0, -30.1), Vector3(-30.1, 0, -30.1)]:
		cyl(self, gp + Vector3(0, 1.6, 0), 0.06, 3.2, rust)
	# 白色管状灯 x8 (Hao: 再多一些明亮少许): 四角+四边中点, 每杆四灯管冷白照明
	# 北侧中杆立在看台后排之后, 横臂越过座椅向南照场内, 不占座椅不遮挡
	var court_lamps := [
		[Vector3(-68.0, 0, -48.0), Vector3(1, 0, 0)],
		[Vector3(-68.0, 0, -32.0), Vector3(1, 0, 0)],
		[Vector3(-32.0, 0, -48.0), Vector3(-1, 0, 0)],
		[Vector3(-32.0, 0, -32.0), Vector3(-1, 0, 0)],
		[Vector3(-68.0, 0, -40.0), Vector3(1, 0, 0)], # 西边中点
		[Vector3(-32.0, 0, -40.0), Vector3(-1, 0, 0)], # 东边中点
		[Vector3(-50.0, 0, -49.55), Vector3(0, 0, 1)], # 北边中点(看台后)
		[Vector3(-50.0, 0, -32.0), Vector3(0, 0, -1)], # 南边中点
	]
	for lamp in court_lamps:
		var lp: Vector3 = lamp[0]
		var inw: Vector3 = lamp[1]
		var perp := Vector3(inw.z, 0, inw.x) # 灯管排列方向(垂直于横臂)
		cyl(self, lp + Vector3(0, 3.4, 0), 0.07, 6.8, steel)
		tube(self, lp + Vector3(0, 6.75, 0), lp + inw * 1.5 + Vector3(0, 6.95, 0), 0.045, steel)
		var head_c: Vector3 = lp + inw * 1.55 + Vector3(0, 6.88, 0)
		var housing := Vector3(0.34, 0.06, 2.15) if absf(perp.z) > 0.5 else Vector3(2.15, 0.06, 0.34)
		box(self, head_c + Vector3(0, 0.07, 0), housing,
			M(Color("#2c2e32"), 0.6, 0.5), Vector3.ZERO, false)
		for off in [-0.12, -0.04, 0.04, 0.12]: # 四根平行灯管沿横臂方向排开
			var tube_c: Vector3 = head_c + inw * off
			cyl(self, tube_c, 0.035, 1.95,
				M(Color("#eef4ff"), 0.3, 0.0, Color(0.92, 0.97, 1.0), 3.7),
				Vector3(PI / 2.0, 0, 0) if absf(perp.z) > 0.5 else Vector3(0, 0, PI / 2.0))
		# 8 盏叠光: 单盏略降防刺眼洗夜, 全场更亮更均匀
		omni(self, lp + inw * 2.2 + Vector3(0, 6.4, 0), Color(0.90, 0.95, 1.0), 1.45, 19.0)
		glow_flat(self, lp + inw * 3.2 + Vector3(0, 0.05, 0), Vector2(10.5, 10.5),
			Color(0.88, 0.93, 1.0), 0.08)
		add_obstacle(Rect2(lp.x - 0.16, lp.z - 0.16, 0.32, 0.32))
	# 散落篮球+箱桶贴边
	var ball := sph(self, Vector3(-55.0, 0.24, -36.0), 0.24, M(Color("#a85a28"), 0.85))
	ball.scale = Vector3(1, 0.96, 1)
	sph(self, Vector3(-38.0, 0.24, -44.0), 0.24, M(Color("#8a4c24"), 0.9))
	crate_stack(Vector3(-68.4, 0, -35.0), 0.4, 2)
	add_obstacle(Rect2(-69.1, -35.7, 1.4, 1.4))
	barrel(Vector3(-31.6, 0, -45.0), Color(0.36, 0.44, 0.58))
	add_obstacle(Rect2(-32.0, -45.4, 0.8, 0.8))

# 电箱+粉红招财猫霓虹: 酒吧区粉光光源落地 (Hao: 粉光不莫名出现)
func build_maneki_electric_box(pos: Vector3) -> void:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = 0.5 # 朝向球场/东南相机
	add_child(g)
	var cab := M(Color("#4c5258"), 0.55, 0.65, Color(0, 0, 0), 0.0, "cc0_rust.jpg", Vector2(1, 1))
	box(g, Vector3(0, 0.68, 0), Vector3(0.95, 1.36, 0.46), cab)
	box(g, Vector3(0, 1.40, 0), Vector3(1.05, 0.08, 0.56), M(Color("#3a3f45"), 0.6, 0.6))
	box(g, Vector3(0, 0.72, 0.245), Vector3(0.80, 1.18, 0.03), M(Color("#565e66"), 0.5, 0.65))
	for i in range(4): # 散热格栅
		box(g, Vector3(-0.24, 0.34 + i * 0.11, 0.265), Vector3(0.34, 0.045, 0.02),
			M(Color("#22262a"), 0.8), Vector3.ZERO, false)
	box(g, Vector3(0.30, 0.78, 0.27), Vector3(0.07, 0.20, 0.04), M(Color("#2c3034"), 0.5, 0.7), Vector3.ZERO, false) # 门把
	sph(g, Vector3(0.24, 1.16, 0.27), 0.035, M(Color("#1a0505"), 0.4, 0.0, Color(1.0, 0.2, 0.14), 2.6)) # 指示灯
	sph(g, Vector3(0.36, 1.16, 0.27), 0.035, M(Color("#0a1a0a"), 0.4, 0.0, Color(0.3, 1.0, 0.4), 1.8))
	# 黄色高压警示牌
	box(g, Vector3(0.22, 0.98, 0.265), Vector3(0.26, 0.20, 0.015),
		M(Color("#d8b028"), 0.7, 0.0, Color(0.9, 0.72, 0.1), 0.35), Vector3.ZERO, false)
	var warn := label3d(g, "!", Vector3(0.22, 0.98, 0.29), 0.16, Color("#1c1c1c"))
	warn.modulate = Color("#1c1c1c")
	# 电缆: 箱底入地 + 粗缆沿地爬向酒吧墙
	tube(g, Vector3(-0.30, 0.55, -0.1), Vector3(-0.55, 0.06, -0.5), 0.045, M(Color("#17181a"), 0.85))
	tube(g, Vector3(-0.55, 0.06, -0.5), Vector3(-1.5, 0.05, -1.6), 0.045, M(Color("#17181a"), 0.85))
	tube(g, Vector3(0.32, 0.45, -0.12), Vector3(0.62, 0.05, -0.7), 0.035, M(Color("#23211e"), 0.85))
	tube(g, Vector3(-0.42, 1.30, -0.15), Vector3(-0.85, 2.3, -0.9), 0.03, M(Color("#17181a"), 0.85))
	add_obstacle(Rect2(pos.x - 0.62, pos.z - 0.45, 1.24, 0.9))
	# ---- 粉红招财猫霓虹 (猫形轮廓管: 身/头/耳/招手/金币/脸) ----
	var pink := M(Color("#ff5fa8"), 0.35, 0.0, Color(1.0, 0.30, 0.62), 3.6)
	var pink_soft := M(Color("#ff9ec6"), 0.35, 0.0, Color(1.0, 0.48, 0.74), 2.6)
	var gold := M(Color("#ffd76a"), 0.35, 0.2, Color(1.0, 0.78, 0.28), 2.2)
	var cat := Node3D.new()
	cat.position = Vector3(0, 1.44, 0.02)
	g.add_child(cat)
	# 底座
	box(cat, Vector3(0, 0.03, 0), Vector3(0.62, 0.06, 0.30), M(Color("#241820"), 0.7), Vector3.ZERO, false)
	var zf := 0.10 # 霓虹面 z
	# 身体椭圆轮廓
	for i in range(20):
		var a0 := TAU * i / 20.0
		var a1 := TAU * (i + 1) / 20.0
		tube(cat, Vector3(cos(a0) * 0.21, 0.30 + sin(a0) * 0.24, zf),
			Vector3(cos(a1) * 0.21, 0.30 + sin(a1) * 0.24, zf), 0.016, pink)
	# 头圆
	for i in range(20):
		var a0 := TAU * i / 20.0
		var a1 := TAU * (i + 1) / 20.0
		tube(cat, Vector3(cos(a0) * 0.185, 0.66 + sin(a0) * 0.165, zf),
			Vector3(cos(a1) * 0.185, 0.66 + sin(a1) * 0.165, zf), 0.016, pink)
	# 双耳三角
	tube(cat, Vector3(-0.16, 0.78, zf), Vector3(-0.20, 0.97, zf), 0.015, pink)
	tube(cat, Vector3(-0.20, 0.97, zf), Vector3(-0.05, 0.83, zf), 0.015, pink)
	tube(cat, Vector3(0.16, 0.78, zf), Vector3(0.20, 0.97, zf), 0.015, pink)
	tube(cat, Vector3(0.20, 0.97, zf), Vector3(0.05, 0.83, zf), 0.015, pink)
	# 右爪高举招手 (观众左侧) + 爪垫
	tube(cat, Vector3(-0.17, 0.48, zf), Vector3(-0.30, 0.78, zf), 0.020, pink)
	for i in range(14):
		var a0 := TAU * i / 14.0
		var a1 := TAU * (i + 1) / 14.0
		tube(cat, Vector3(-0.32 + cos(a0) * 0.075, 0.88 + sin(a0) * 0.095, zf),
			Vector3(-0.32 + cos(a1) * 0.075, 0.88 + sin(a1) * 0.095, zf), 0.015, pink_soft)
	# 左爪抱金币
	tube(cat, Vector3(0.17, 0.44, zf), Vector3(0.26, 0.30, zf), 0.020, pink)
	for i in range(16):
		var a0 := TAU * i / 16.0
		var a1 := TAU * (i + 1) / 16.0
		tube(cat, Vector3(0.27 + cos(a0) * 0.085, 0.24 + sin(a0) * 0.115, zf),
			Vector3(0.27 + cos(a1) * 0.085, 0.24 + sin(a1) * 0.115, zf), 0.015, gold)
	# 脸: 眯眼/鼻嘴/胡须
	tube(cat, Vector3(-0.11, 0.70, zf), Vector3(-0.045, 0.665, zf), 0.011, pink_soft)
	tube(cat, Vector3(0.11, 0.70, zf), Vector3(0.045, 0.665, zf), 0.011, pink_soft)
	tube(cat, Vector3(-0.035, 0.60, zf), Vector3(0.0, 0.575, zf), 0.011, pink_soft)
	tube(cat, Vector3(0.035, 0.60, zf), Vector3(0.0, 0.575, zf), 0.011, pink_soft)
	for wy in [0.64, 0.60]:
		tube(cat, Vector3(-0.13, wy, zf), Vector3(-0.24, wy + 0.015, zf), 0.008, pink_soft)
		tube(cat, Vector3(0.13, wy, zf), Vector3(0.24, wy + 0.015, zf), 0.008, pink_soft)
	# 项圈铃铛
	tube(cat, Vector3(-0.13, 0.505, zf), Vector3(0.13, 0.505, zf), 0.013, gold)
	sph(cat, Vector3(0, 0.465, zf), 0.032, gold)
	# 粉光从招财猫发出: 点光+地面光池对齐猫位, 照地面/人物
	omni(g, Vector3(0, 2.05, 0.85), Color(1.0, 0.32, 0.62), 2.1, 13.0)
	glow_flat(g, Vector3(0, 0.06, 1.7), Vector2(9.5, 8.0), Color(1.0, 0.30, 0.62), 0.17)
	glow_flat(g, Vector3(0, 0.055, 0.5), Vector2(4.2, 3.6), Color(1.0, 0.36, 0.66), 0.20)

# 地铁入口 (Hao纠正: 夜诊所东边, 向下楼梯+少许白色管灯, 后续剧情互动入口)
# 落位诊所东 (12.6,-2.0) 入口朝南楼梯向北下行, 底部封暗不做地下场景。原东南位置已撤。
func build_metro_entrance() -> void:
	var g := Node3D.new()
	g.position = Vector3(13.2, 0, -2.6)
	g.rotation.y = PI # Hao纠正: 夜诊所东边, 入口朝南(相机侧可读), 楼梯向北下行
	# 占地 x[11.05,15.35] z[-6.5,0.3]: 诊所(东缘8.6)/義體豎牌(9.9,-5.6)/北排楼(z<=-6.7)/诊所东箱体均不重叠
	add_child(g)
	var conc := M(Color(0.52, 0.53, 0.56), 0.95, 0.0, Color(0, 0, 0), 0.0, "cc0_concrete.jpg", Vector2(2, 1))
	var conc_d := M(Color(0.36, 0.37, 0.40), 0.97, 0.0, Color(0, 0, 0), 0.0, "cc0_concrete.jpg", Vector2(2, 1))
	var steel := M(Color("#3c4046"), 0.5, 0.7)
	# 楼梯井: 口宽3.0, 向+z下行9级至-2.5m, 两侧挡墙
	# v0.12fix6 Hao: 漆黑向下的楼梯而不是柏油马路。地面三层已在井口切洞;
	# 台阶逐级没入黑暗 (无贴图纯色渐黑, 末级近纯黑), 黄边只留前3级渐弱,
	# 井底/封口纯黑, 管灯只补入口边缘 (见下方灯光)。
	for i in range(9):
		var sy: float = -0.14 - i * 0.28
		var fade: float = pow(1.0 - float(i) / 8.0, 1.6) # 1 -> 0 没入黑暗
		var sc := Color(0.015, 0.016, 0.020).lerp(Color(0.34, 0.35, 0.38), fade)
		box(g, Vector3(0, sy, -1.9 + i * 0.52), Vector3(3.0, 0.16, 0.56),
			M(sc, 0.98), Vector3.ZERO, false)
		if i < 3:
			box(g, Vector3(0, sy + 0.085, -2.14 + i * 0.52), Vector3(3.0, 0.02, 0.09),
				M(Color("#c8a028").darkened(0.35 * i), 0.8), Vector3.ZERO, false) # 踏步黄边渐弱
	# 井底纯黑地面 + 封口纯黑 (后续剧情再开), 无任何沥青/混凝土贴图进井
	box(g, Vector3(0, -2.62, 3.1), Vector3(3.0, 0.16, 1.6),
		M(Color(0.004, 0.004, 0.006), 1.0, 0.0, Color(0, 0, 0), 0.0, "", Vector2.ONE, 1.0, true), Vector3.ZERO, false)
	for sx in [-1.62, 1.62]:
		# 侧墙三段渐黑: 入口段微亮 -> 深处纯黑, 纵深感
		for seg in [[-1.42, 1.86, 0.20], [0.45, 1.9, 0.075], [2.32, 1.86, 0.018]]:
			box(g, Vector3(sx, -0.55, seg[0]), Vector3(0.24, 2.3, seg[1]),
				M(Color(seg[2], seg[2] * 1.02, seg[2] * 1.12), 0.98))
		box(g, Vector3(sx, 0.66, 0.45), Vector3(0.34, 0.12, 5.7), conc_d, Vector3.ZERO, false)
	box(g, Vector3(0, -1.35, 3.85), Vector3(3.0, 2.7, 0.18),
		M(Color(0.003, 0.003, 0.005), 1.0, 0.0, Color(0, 0, 0), 0.0, "", Vector2.ONE, 1.0, true), Vector3.ZERO, false)
	# 入口门槛+井口混凝土边框: 封住地面切洞接缝, 边缘有少许管灯光可读
	box(g, Vector3(0, 0.012, -2.42), Vector3(3.5, 0.05, 0.55), conc_d, Vector3.ZERO, false)
	for sx2 in [-1.78, 1.78]:
		box(g, Vector3(sx2, 0.012, 0.45), Vector3(0.30, 0.05, 6.3), conc_d, Vector3.ZERO, false)
	box(g, Vector3(0, 0.012, 3.62), Vector3(3.86, 0.05, 0.30), conc_d, Vector3.ZERO, false)
	# 栏杆: 两侧双横杆+立柱, 入口端收口
	for sx in [-1.62, 1.62]:
		tube(g, Vector3(sx, 1.62, -2.35), Vector3(sx, 0.95, 1.4), 0.035, steel)
		tube(g, Vector3(sx, 1.62, 1.4), Vector3(sx, 1.62, 3.2), 0.035, steel)
		tube(g, Vector3(sx, 1.12, -2.35), Vector3(sx, 0.55, 1.4), 0.026, steel)
		for pz in [-2.35, -0.9, 0.5, 1.9, 3.2]:
			var py: float = 1.62 if pz > 1.4 else 1.62 - (pz + 2.35) * 0.18
			cyl(g, Vector3(sx, py * 0.5 + 0.3, pz), 0.032, py - 0.55, steel)
	# 雨棚: 4柱+斜顶+檐口灯带
	for px in [-1.85, 1.85]:
		for pz in [-2.5, 1.2]:
			cyl(g, Vector3(px, 1.55, pz), 0.055, 3.1, steel)
	var canopy_mat := StandardMaterial3D.new()
	canopy_mat.albedo_color = Color(0.16, 0.22, 0.28, 0.26)
	canopy_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	canopy_mat.roughness = 0.35
	canopy_mat.metallic = 0.4
	box(g, Vector3(0, 3.22, -2.4), Vector3(4.3, 0.08, 1.0), canopy_mat,
		Vector3(0.07, 0, 0), false) # 雨棚只罩入口边缘且更透, 不黑压漆黑楼梯井
	box(g, Vector3(0, 3.06, -2.92), Vector3(4.3, 0.20, 0.08),
		M(Color("#1e2226"), 0.6, 0.5), Vector3.ZERO, false)
	# 指示牌: 地鐵入口 白字青边 + M标
	box(g, Vector3(0, 3.62, -2.86), Vector3(2.9, 0.62, 0.08),
		M(Color("#10161c"), 0.5, 0.3, Color(0.10, 0.35, 0.42), 0.55), Vector3.ZERO, false)
	neon_label(g, "地鐵入口", Vector3(-0.18, 3.62, -3.04), 0.42, Color(0.92, 0.97, 1.0), PI)
	neon_label(g, "M", Vector3(1.18, 3.62, -3.04), 0.44, Color(0.35, 0.92, 0.95), PI)
	for px2 in [-1.3, 1.3]:
		cyl(g, Vector3(px2, 3.35, -2.86), 0.035, 0.55, steel)
	# 白色管灯只补入口边缘少许光 (v0.12fix6): 棚下2支在口部上方,
	# 墙面2支对称贴入口两侧前段; 深处无灯, 台阶没入漆黑
	for tz in [-2.65, -2.15]:
		cyl(g, Vector3(0, 3.02, tz), 0.032, 2.6,
			M(Color("#eef4ff"), 0.3, 0.0, Color(0.92, 0.97, 1.0), 3.2), Vector3(0, 0, PI / 2.0))
	for spec in [[-1.46, 0.55, -1.5], [1.46, 0.55, -1.5]]:
		cyl(g, Vector3(spec[0], spec[1], spec[2]), 0.028, 1.3,
			M(Color("#eef4ff"), 0.3, 0.0, Color(0.92, 0.97, 1.0), 2.4), Vector3(PI / 2.0, 0, 0))
	omni(g, Vector3(0, 2.5, -2.2), Color(0.90, 0.95, 1.0), 0.95, 5.5) # 只照入口边缘/前两级
	glow_flat(g, Vector3(0, 0.05, -3.6), Vector2(5.5, 3.6), Color(0.88, 0.93, 1.0), 0.09)
	# 入口杂物: 倒地路锥/纸箱贴边
	cyl(g, Vector3(-2.3, 0.16, -2.9), 0.17, 0.52, M(Color("#b85a20"), 0.8),
		Vector3(0, 0, 1.35), 0.05)
	add_obstacle(Rect2(11.45, -6.55, 3.5, 6.15)) # 楼梯井占地 (互动光圈在南口外)

## v0.12 基准图逐项补件: 酒吧东红光卷帘仓库 / 旅館门前红灯笼 / 義體維修黄黑警戒线
func build_reference_v12() -> void:
	# 酒吧东侧巷口再东: 红光卷帘门仓库 (基准图右上)
	var wh := greybox_block(Vector3(21.6, 0, -16.2), 0.0, 6.4, 3.4, 5.6, Color(0.42, 0.42, 0.46), false)
	box(wh, Vector3(0.4, 1.55, 1.78), Vector3(3.1, 3.1, 0.10),
		M(Color(0.55, 0.50, 0.48), 0.6, 0.5, Color(0.85, 0.16, 0.12), 0.55, "shutter.png", Vector2(1.6, 1.6)), Vector3.ZERO, false)
	sph(wh, Vector3(0.4, 3.45, 1.95), 0.09, M(Color("#330d0a"), 0.4, 0.0, Color(1.0, 0.22, 0.16), 2.8))
	omni(wh, Vector3(0.4, 2.2, 2.6), Color(1.0, 0.30, 0.24), 1.15, 6.0)
	glow_flat(wh, Vector3(0.4, 0.04, 2.7), Vector2(4.2, 2.6), Color(1.0, 0.30, 0.24), 0.16)
	crate_stack(Vector3(25.6, 0, -13.6), 0.3, 3)
	add_obstacle(Rect2(24.9, -14.3, 1.4, 1.4))
	# 旅館门前红灯笼 (基准图旅館青招牌下红灯)
	sph(self, Vector3(-8.55, 2.75, -14.15), 0.17, M(Color("#3a0f0a"), 0.5, 0.0, Color(1.0, 0.30, 0.20), 2.6), Vector3(1, 1.18, 1))
	omni(self, Vector3(-8.55, 2.7, -13.8), Color(1.0, 0.42, 0.30), 0.8, 4.5)
	# 義體維修门前黄黑警戒线 (基准图右下)
	for i in range(7):
		box(self, Vector3(20.1 + i * 0.82, 0.045, 19.05), Vector3(0.62, 0.02, 0.30),
			M(Color("#c8a028") if i % 2 == 0 else Color("#1c1c1e"), 0.85), Vector3(0, 0.6, 0), false)
	# 中央广场串灯横跨 (基准图摊群上方)
	wire(Vector3(-13.8, 4.3, -6.2), Vector3(5.4, 4.4, -6.2), 0.7, true)
	wire(Vector3(-9.2, 4.3, -6.2), Vector3(8.8, 4.2, -1.0), 0.65, true)

func build_exits_v10() -> void:
	for spec in [[EXIT_POINTS[0], "西街口"], [EXIT_POINTS[1], "东街口"]]:
		var ep: Vector3 = spec[0]
		glow_flat(self, ep + Vector3(0, 0.04, 0), Vector2(5.0, 3.6), Color(0.45, 0.75, 0.85), 0.14)
		label3d(self, spec[1], ep + Vector3(0, 2.6, 0), 0.38, Color(0.72, 0.92, 0.96), 0.0, true, 8)
		omni(self, ep + Vector3(0, 2.4, 0), Color(0.55, 0.78, 0.92), 0.8, 7.0)
	# 支路口/暗处微光看清通路 (不提亮全局)
	for ap in [Vector3(-19.5, 0, -17.0), Vector3(19.5, 0, -17.0), Vector3(-19.5, 0, 14.5),
			Vector3(19.5, 0, 14.5), Vector3(0.0, 0, -17.0), Vector3(0.0, 0, 14.5)]:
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
	var etex := ""
	if m.emission_enabled and m.emission_texture != null:
		etex = m.emission_texture.resource_path
	return "%.2f,%.2f,%.2f,%.2f|%s|%.1f|%.1f|%.2f,%.2f,%.2f|%.1f|%d|%d|%s|%.2f,%.2f|%d|%d|%s|%.2f|%d" % [
		ac.r, ac.g, ac.b, ac.a, tex, m.roughness, m.metallic,
		ec.r if m.emission_enabled else 0.0, ec.g if m.emission_enabled else 0.0,
		ec.b if m.emission_enabled else 0.0,
		m.emission_energy_multiplier if m.emission_enabled else 0.0,
		m.shading_mode, m.blend_mode, str(m.uv1_scale), m.rim, m.metallic_specular,
		m.transparency, m.depth_draw_mode, etex, m.alpha_scissor_threshold, m.cull_mode]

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
			if n is SpotLight3D:
				spot_lights.append(n)
		print("[lights] omni_total=", omni_lights.size(), " spot_total=", spot_lights.size())
	if hero_e.is_empty():
		return
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	var sorted := omni_lights.duplicate()
	sorted.sort_custom(func(a: OmniLight3D, b: OmniLight3D) -> bool:
		return a.global_position.distance_squared_to(hp) < b.global_position.distance_squared_to(hp))
	var limit := 12 if quality == 0 else 22
	for i in range(sorted.size()):
		(sorted[i] as OmniLight3D).visible = i < limit
	# 路灯锥光: 极速档只亮最近6盏, 高档10盏 (共12盏, 无阴影)
	var spots := spot_lights.duplicate()
	spots.sort_custom(func(a: SpotLight3D, b: SpotLight3D) -> bool:
		return a.global_position.distance_squared_to(hp) < b.global_position.distance_squared_to(hp))
	var spot_limit := 6 if quality == 0 else 10
	for i in range(spots.size()):
		(spots[i] as SpotLight3D).visible = i < spot_limit
	# 体积光锥随同一剔除池: 极速最近6盏/高10盏, 距离越远越淡
	var cones := lamp_cones.duplicate()
	cones.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a["mesh"] as Node3D).global_position.distance_squared_to(hp) < (b["mesh"] as Node3D).global_position.distance_squared_to(hp))
	for i in range(cones.size()):
		var cm := cones[i]["mesh"] as MeshInstance3D
		cm.visible = i < spot_limit
		if cm.visible:
			var d := cm.global_position.distance_to(hp)
			(cones[i]["mat"] as ShaderMaterial).set_shader_parameter("intensity",
				clampf(1.15 - d / 26.0, 0.35, 1.0) * lerpf(1.0, 0.12, daylight_k))

# ---------- v0.7 店铺交互菜单 ----------
var pending_interact := ""

var shop_rows: Array = [] # P2-4 交易行 {kind:buy/sell/service, item, cost, label}
var shop_list_box: VBoxContainer
# B轮 倒地/搜刮/街头补充
var entity_seq := 0
var street_next_t := 90.0 # 世界时间补充检查点(秒)
var street_heat := 0.0 # 街区治安热度: 倒地事件累积, 随时间衰减
var street_last_down_t := -9999.0
var story_states := {} # story_id -> unconscious/critical/dead/fled/cleaned, 剧情敌人不复活
# P3-3 剧情战斗: encounter_results 实际战斗结果(win/retreat/loss)持久化,
# result: 条件只认它; quest_battle 进行中任务战斗 {encounter,result_node,arena}
var encounter_results := {}
var quest_battle := {}
var alley_hint_cd := 0.0
const ALLEY_ARENA := Vector3(-21.0, 0, -10.5) # 武器店前广场(模板11x11)
const ALLEY_RETREAT_R := 18.0 # 脱离广场此距离=撤退
var loot_panel: PanelContainer
var loot_title: Label
var loot_body: Label
var loot_list_box: VBoxContainer
var loot_open_target: Dictionary = {}

func build_shop_menu(root: Control) -> void:
	shop_menu = PanelContainer.new()
	shop_menu.anchor_left = 0.5
	shop_menu.anchor_right = 0.5
	shop_menu.anchor_top = 0.5
	shop_menu.anchor_bottom = 0.5
	shop_menu.position = Vector2(-310, -300)
	shop_menu.size = Vector2(620, 600)
	shop_menu.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.06, 0.08, 0.95)
	sb.border_color = Color(0.35, 0.90, 0.86, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(20)
	shop_menu.add_theme_stylebox_override("panel", sb)
	root.add_child(shop_menu)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	shop_menu.add_child(vb)
	shop_title = Label.new()
	shop_title.add_theme_font_override("font", font)
	shop_title.add_theme_font_size_override("font_size", 30)
	shop_title.add_theme_color_override("font_color", Color(0.55, 0.98, 0.94))
	vb.add_child(shop_title)
	shop_body = Label.new()
	shop_body.add_theme_font_override("font", font)
	shop_body.add_theme_font_size_override("font_size", 17)
	shop_body.add_theme_color_override("font_color", Color(0.90, 0.92, 0.94))
	shop_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(shop_body)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(576, 392)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)
	shop_list_box = VBoxContainer.new()
	shop_list_box.add_theme_constant_override("separation", 7)
	shop_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(shop_list_box)
	_register_touch_scroll(scroll)
	var close_b := Button.new()
	close_b.text = "离开"
	close_b.custom_minimum_size = Vector2(576, 48)
	close_b.add_theme_font_override("font", font)
	close_b.add_theme_font_size_override("font_size", 20)
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.pressed.connect(func() -> void: close_shop())
	vb.add_child(close_b)


# ---------- B轮 搜刮栏: 实际随身财物逐件取走 ----------
func build_loot_panel(root: Control) -> void:
	loot_panel = PanelContainer.new()
	loot_panel.anchor_left = 0.5; loot_panel.anchor_right = 0.5
	loot_panel.anchor_top = 0.5; loot_panel.anchor_bottom = 0.5
	loot_panel.position = Vector2(-310, -300)
	loot_panel.size = Vector2(620, 600)
	loot_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.06, 0.08, 0.96)
	sb.border_color = Color(0.98, 0.72, 0.40, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(20)
	loot_panel.add_theme_stylebox_override("panel", sb)
	root.add_child(loot_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	loot_panel.add_child(vb)
	loot_title = Label.new()
	loot_title.add_theme_font_override("font", font)
	loot_title.add_theme_font_size_override("font_size", 30)
	loot_title.add_theme_color_override("font_color", Color(0.98, 0.82, 0.55))
	vb.add_child(loot_title)
	loot_body = Label.new()
	loot_body.add_theme_font_override("font", font)
	loot_body.add_theme_font_size_override("font_size", 17)
	loot_body.add_theme_color_override("font_color", Color(0.90, 0.92, 0.94))
	loot_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(loot_body)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(576, 356)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)
	loot_list_box = VBoxContainer.new()
	loot_list_box.add_theme_constant_override("separation", 7)
	loot_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(loot_list_box)
	_register_touch_scroll(scroll)
	var all_b := Button.new()
	all_b.text = "全部取走（已拥有唯一装备除外）"
	all_b.custom_minimum_size = Vector2(576, 48)
	all_b.add_theme_font_override("font", font)
	all_b.add_theme_font_size_override("font_size", 20)
	all_b.focus_mode = Control.FOCUS_NONE
	all_b.pressed.connect(func() -> void: loot_take_all())
	vb.add_child(all_b)
	var close_b := Button.new()
	close_b.text = "离开"
	close_b.custom_minimum_size = Vector2(576, 48)
	close_b.add_theme_font_override("font", font)
	close_b.add_theme_font_size_override("font_size", 20)
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.pressed.connect(func() -> void: close_loot_panel())
	vb.add_child(close_b)

func open_loot_panel(e: Dictionary) -> void:
	if not is_downed(e):
		return
	loot_open_target = e
	hero_e["state"] = "idle"
	hero_e["loot_target"] = null
	rebuild_loot_panel()
	loot_panel.visible = true
	unlock_audio()
	play_sfx("gear_leather", -11.0, 1.0, (e["rig"] as Rig).position + Vector3(0, 0.6, 0))
	refresh_hud()

func close_loot_panel() -> void:
	loot_open_target = {}
	if loot_panel:
		loot_panel.visible = false

func rebuild_loot_panel() -> void:
	if loot_panel == null or loot_open_target.is_empty():
		return
	var e := loot_open_target
	var c: Dictionary = e.get("carry", {"money": 0, "items": {}})
	loot_title.text = "搜刮 · %s（%s）" % [e["name"], down_label(e)]
	var hint := "昏迷中搜刮每次取物有30%惊醒，醒后带伤撤退。" if str(e["down_state"]) == "unconscious" \
		else ("重伤出血中，不久会死。" if str(e["down_state"]) == "critical" else "尸体保留数分钟，离开区域后清理。")
	loot_body.text = "%s\n欧元 €%d · 负重 %.1f/%.0fkg%s" % [hint, money, bag_weight(), carry_cap(),
		" · 超重减速" if bag_weight() > carry_cap() else ""]
	for ch in loot_list_box.get_children():
		ch.queue_free()
	var rows: Array = []
	if int(c.get("money", 0)) > 0:
		rows.append(["money", "", "欧元 €%d" % int(c["money"]), false])
	var ids: Array = (c.get("items", {}) as Dictionary).keys()
	ids.sort()
	for id in ids:
		var n := int(c["items"][id])
		if n <= 0 or not ITEM_DEFS.has(str(id)):
			continue
		var def := item_def(str(id))
		var owned_unique: bool = is_unique_item(str(id)) and owns_item(str(id))
		rows.append(["item", str(id), "%s ×%d [%s] 价值€%d · %.1fkg%s" % [
			def["name"], n, ITEM_QUALITY_NAMES[int(def["quality"])],
			int(def["value"]), float(def["weight"]) * n,
			"（已拥有·不可重复获得）" if owned_unique else ""], owned_unique])
	if rows.is_empty():
		var lab := Label.new()
		lab.text = "（身上已无财物）"
		lab.add_theme_font_override("font", font)
		lab.add_theme_font_size_override("font_size", 18)
		lab.add_theme_color_override("font_color", Color(0.62, 0.70, 0.76))
		loot_list_box.add_child(lab)
	for row in rows:
		var b := Button.new()
		b.text = "取走 " + str(row[2])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(556, 46)
		b.add_theme_font_override("font", font)
		b.add_theme_font_size_override("font_size", 18)
		b.focus_mode = Control.FOCUS_NONE
		b.disabled = bool(row[3])
		var bs := StyleBoxFlat.new()
		bs.bg_color = Color(0.08, 0.13, 0.15, 0.95)
		bs.border_color = Color(0.98, 0.72, 0.40, 0.35)
		bs.set_border_width_all(1)
		bs.set_corner_radius_all(8)
		b.add_theme_stylebox_override("normal", bs)
		b.add_theme_stylebox_override("hover", bs)
		b.add_theme_stylebox_override("pressed", bs)
		b.add_theme_stylebox_override("disabled", bs)
		if str(row[0]) == "item":
			b.add_theme_color_override("font_color",
				ITEM_QUALITY_COLORS[int(item_def(str(row[1]))["quality"])])
		else:
			b.add_theme_color_override("font_color", Color(0.98, 0.85, 0.50))
		b.add_theme_color_override("font_disabled_color", Color(0.45, 0.50, 0.54))
		var kind := str(row[0])
		var item_id := str(row[1])
		b.pressed.connect(func() -> void: loot_take(kind, item_id))
		loot_list_box.add_child(b)

func _loot_after_take(e: Dictionary) -> bool:
	# 返回 true=惊醒撤退(面板已关)
	sync_looted(e)
	save_dirty = true
	refresh_hud()
	if str(e.get("down_state", "")) == "unconscious" \
			and rng.randf() < float(e.get("loot_wake_chance", 0.30)):
		wake_enemy(e, "搜刮惊醒")
		return true
	if loot_open_target == e:
		rebuild_loot_panel()
	return false

func loot_take(kind: String, item_id: String) -> void:
	var e := loot_open_target
	if e.is_empty() or not is_downed(e):
		close_loot_panel()
		return
	var c: Dictionary = e.get("carry", {})
	if kind == "money":
		var gain := int(c.get("money", 0))
		if gain <= 0:
			return
		c["money"] = 0
		add_money(gain) # 收入一半抵医疗债务
		spawn_float(hero_e, "+€%d" % gain, Color(0.98, 0.85, 0.5))
		log_msg("搜刮取走欧元 €%d（来自「%s」）" % [gain, e["name"]])
	else:
		var items: Dictionary = c.get("items", {})
		var n := int(items.get(item_id, 0))
		if n <= 0 or not ITEM_DEFS.has(item_id):
			return
		if is_unique_item(item_id) and owns_item(item_id):
			log_msg("%s已拥有，不能重复获得" % item_def(item_id)["name"])
			return
		items.erase(item_id)
		c["items"] = items
		add_item(item_id, n)
		spawn_float(hero_e, str(item_def(item_id)["name"]),
			ITEM_QUALITY_COLORS[int(item_def(item_id)["quality"])])
		log_msg("搜刮取走%s ×%d（来自「%s」，负重 %.1fkg）" % [
			item_def(item_id)["name"], n, e["name"], bag_weight()])
	e["carry"] = c
	play_sfx("gear_leather", -11.0, 1.0)
	_loot_after_take(e)
	check_quests()

func loot_take_all() -> void:
	var e := loot_open_target
	if e.is_empty() or not is_downed(e):
		close_loot_panel()
		return
	var c: Dictionary = e.get("carry", {})
	var gain := int(c.get("money", 0))
	if gain > 0:
		c["money"] = 0
		add_money(gain)
	var items: Dictionary = (c.get("items", {}) as Dictionary).duplicate()
	var taken: Array = []
	for id in items.keys():
		var n := int(items[id])
		if n <= 0 or not ITEM_DEFS.has(str(id)):
			continue
		if is_unique_item(str(id)) and owns_item(str(id)):
			continue # 唯一武器装备不重复获得, 留在身上
		add_item(str(id), n)
		taken.append("%s×%d" % [item_def(str(id))["name"], n])
		items.erase(id)
	c["items"] = items
	e["carry"] = c
	if gain > 0 or not taken.is_empty():
		log_msg("搜刮取走欧元 €%d%s（来自「%s」，负重 %.1fkg）" % [
			gain, ("、" + "、".join(taken)) if not taken.is_empty() else "", e["name"], bag_weight()])
		spawn_float(hero_e, "+€%d" % gain if gain > 0 else "搜刮", Color(0.98, 0.85, 0.5))
	play_sfx("gear_leather", -11.0, 1.0)
	_loot_after_take(e)
	check_quests()


# ---------- P4-B 犯罪/目击/治安 (第一阶段小闭环) ----------
# 现有货箱少量带归属容器: 废墟无主=「搜刮」, 商户财产=「偷窃」,
# 物体上低亮白点慢闪提示 (无大字标签), 点击面板标题/按钮明确区分;
# 物品进背包负重, 容器剩余持久化, 空箱白点消失。
# 犯罪只有被场内 NPC 实际目击(距离<=12m + 朝向 + 建筑遮挡视线)
# 才引发治安: 目击者叫喊并沿路向现有守卫报告, 守卫沿路接近警告,
# 归还/罚金配合结案, 拒绝/离开才追捕(现有战斗/寻路), 不全城攻击。
# 自卫与搜刮敌对者不走犯罪路径, 不误触。治安/罚金/声望持久化,
# 进出店铺/睡觉/读档不消除未解决事件, 不锁剧情与医疗。
const CRIME_WITNESS_R := 12.0 # 目击距离上限(m)
const CRIME_GUARD_HEAR_R := 14.0 # 目击者距守卫此内叫喊即接报, 否则跑去报告
const CRIME_ESCAPE_R := 26.0 # 追捕脱离距离(m), 持续6秒脱离
var crime_test := false
var containers: Array = [] # {id,name,owner,owned,pos,money,items,marker,marker_core}
var container_open_id := ""
var pending_container := ""
var crime_panel: PanelContainer
var crime_title: Label
var crime_body: Label
var crime_list_box: VBoxContainer
var crime_close_btn: Button
var crime_btns: Array = []
var crime_panel_mode := "" # container / warn / fine
var crime_rep := 0 # 街区声望 -10..10, 影响罚金倍率与商铺买价
var crime_fine_due := 0 # 未缴罚金(配合但钱不足时记账, 找守卫缴清)
var crime_offenses := 0
var crime_resolved := 0
var crime_incident := {} # {state,witness,guard_trigger,owner,container_id,stolen_money,stolen_items,value,fine}
var crime_escape_t := 0.0
var crime_approach_t := 0.0
var crime_wanted_cd := 0.0

func init_containers() -> void:
	for old_c in containers: # 重置时清旧提示点, 不叠加
		for mk in ["marker", "marker_core"]:
			var old_dot: Variant = old_c.get(mk, null)
			if old_dot != null and is_instance_valid(old_dot):
				(old_dot as Node3D).queue_free()
	containers = [
		{"id": "ruin_west", "name": "废墟货箱", "owner": "", "owned": false,
			"pos": Vector3(-30.2, 0, 24.9), "money": 26,
			"items": {"part": 2, "food_cake": 1}},
		{"id": "ruin_south", "name": "废墟货箱", "owner": "", "owned": false,
			"pos": Vector3(-18.2, 0, 12.9), "money": 0,
			"items": {"bandage": 1, "part": 1}},
		{"id": "clinic_crate", "name": "夜诊所货箱", "owner": "夜诊所", "owned": true,
			"pos": Vector3(4.3, 0, -4.2), "money": 0,
			"items": {"bandage": 2}},
		{"id": "noodle_crate", "name": "面馆货箱", "owner": "面馆", "owned": true,
			"pos": Vector3(-4.9, 0, -3.6), "money": 18,
			"items": {"food_noodle": 2}},
		{"id": "supply_crate", "name": "补给摊货箱", "owner": "补给摊", "owned": true,
			"pos": Vector3(-7.6, 0, 1.9), "money": 0,
			"items": {"part": 3, "food_cake": 1}},
		{"id": "warehouse_crate", "name": "仓库货箱", "owner": "仓库", "owned": true,
			"pos": Vector3(25.6, 0, -13.6), "money": 42,
			"items": {"part": 2, "bandage": 1}},
	]
	for c in containers:
		# 低亮白色圆形点贴在货箱上慢速呼吸闪烁, 不再头顶大字
		var dot := Sprite3D.new()
		dot.texture = load("res://assets/tex/glow.png") as Texture2D
		dot.pixel_size = 0.0018 # 约0.46m柔和光晕
		dot.position = (c["pos"] as Vector3) + Vector3(0.58, 1.12, 0.58) # 箱堆东南前表面, 不埋进箱体
		dot.modulate = Color(1, 1, 1, 0.28)
		dot.shaded = false
		dot.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		dot.no_depth_test = false
		dot.render_priority = 6
		add_child(dot)
		var core := Sprite3D.new()
		core.texture = dot.texture
		core.pixel_size = 0.00062 # 约0.16m白芯
		core.position = dot.position
		core.modulate = Color(1, 1, 1, 0.55)
		core.shaded = false
		core.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		core.no_depth_test = false
		core.render_priority = 7
		add_child(core)
		c["marker"] = dot
		c["marker_core"] = core
		refresh_container_label(c)

func container_by_id(id: String) -> Dictionary:
	for c in containers:
		if str(c["id"]) == id:
			return c
	return {}

func container_empty(c: Dictionary) -> bool:
	if int(c.get("money", 0)) > 0:
		return false
	for id in (c.get("items", {}) as Dictionary).keys():
		if int(c["items"][id]) > 0:
			return false
	return true

func refresh_container_label(c: Dictionary) -> void:
	# 空箱提示点消失; 有货时白点慢闪 (update_container_markers)
	var show := not container_empty(c)
	for mk in ["marker", "marker_core"]:
		var dot: Sprite3D = c.get(mk, null)
		if dot != null:
			dot.visible = show

func update_container_markers() -> void:
	# 慢速呼吸闪烁: 约3.1秒一周期, 低亮不抢画面
	var pulse := 0.5 + 0.5 * sin(game_t * 2.0)
	for c in containers:
		if container_empty(c):
			continue
		var dot: Sprite3D = c.get("marker", null)
		var core: Sprite3D = c.get("marker_core", null)
		if dot != null:
			dot.modulate = Color(1, 1, 1, lerpf(0.18, 0.42, pulse))
		if core != null:
			core.modulate = Color(1, 1, 1, lerpf(0.38, 0.70, pulse))

func build_crime_panel(root: Control) -> void:
	crime_panel = PanelContainer.new()
	crime_panel.anchor_left = 0.5; crime_panel.anchor_right = 0.5
	crime_panel.anchor_top = 0.5; crime_panel.anchor_bottom = 0.5
	crime_panel.position = Vector2(-310, -300)
	crime_panel.size = Vector2(620, 600)
	crime_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.08, 0.96)
	sb.border_color = Color(1.0, 0.45, 0.38, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(20)
	crime_panel.add_theme_stylebox_override("panel", sb)
	root.add_child(crime_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	crime_panel.add_child(vb)
	crime_title = Label.new()
	crime_title.add_theme_font_override("font", font)
	crime_title.add_theme_font_size_override("font_size", 30)
	crime_title.add_theme_color_override("font_color", Color(1.0, 0.62, 0.50))
	vb.add_child(crime_title)
	crime_body = Label.new()
	crime_body.add_theme_font_override("font", font)
	crime_body.add_theme_font_size_override("font_size", 17)
	crime_body.add_theme_color_override("font_color", Color(0.90, 0.92, 0.94))
	crime_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(crime_body)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(576, 392)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)
	crime_list_box = VBoxContainer.new()
	crime_list_box.add_theme_constant_override("separation", 7)
	crime_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(crime_list_box)
	_register_touch_scroll(scroll)
	crime_close_btn = Button.new()
	crime_close_btn.text = "离开"
	crime_close_btn.custom_minimum_size = Vector2(576, 48)
	crime_close_btn.add_theme_font_override("font", font)
	crime_close_btn.add_theme_font_size_override("font_size", 20)
	crime_close_btn.focus_mode = Control.FOCUS_NONE
	crime_close_btn.pressed.connect(func() -> void: crime_panel_close_pressed())
	vb.add_child(crime_close_btn)

func _crime_btn(text: String, cb: Callable, disabled := false) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(556, 46)
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 18)
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = disabled
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color(0.10, 0.10, 0.13, 0.95)
	bs.border_color = Color(1.0, 0.50, 0.42, 0.40)
	bs.set_border_width_all(1)
	bs.set_corner_radius_all(8)
	b.add_theme_stylebox_override("normal", bs)
	b.add_theme_stylebox_override("hover", bs)
	b.add_theme_stylebox_override("pressed", bs)
	b.add_theme_stylebox_override("disabled", bs)
	b.add_theme_color_override("font_color", Color(0.97, 0.94, 0.88))
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.50, 0.54))
	b.pressed.connect(cb)
	crime_list_box.add_child(b)
	crime_btns.append(b)
	return b

func open_container(c: Dictionary) -> void:
	if c.is_empty():
		return
	container_open_id = str(c["id"])
	pending_container = ""
	crime_panel_mode = "container"
	hero_e["state"] = "idle"
	rebuild_container_panel()
	crime_panel.visible = true
	unlock_audio()
	play_sfx("gear_leather", -11.0, 1.0, (c["pos"] as Vector3) + Vector3(0, 0.6, 0))
	refresh_hud()

func rebuild_container_panel() -> void:
	var c := container_by_id(container_open_id)
	if c.is_empty() or crime_panel == null:
		return
	var owned: bool = bool(c["owned"])
	crime_title.text = "%s · %s" % ["偷窃" if owned else "搜刮", c["name"]]
	crime_body.text = "%s\n欧元 €%d · 负重 %.1f/%.0fkg%s" % [
		"这是%s的财产。拿走是偷窃，被人看见会引来守卫。" % c["owner"] if owned
		else "无主物品，拿走不犯法。",
		money, bag_weight(), carry_cap(),
		" · 超重减速" if bag_weight() > carry_cap() else ""]
	for ch in crime_list_box.get_children():
		ch.queue_free()
	crime_btns = []
	var verb := "偷走" if owned else "取走"
	var any_row := false
	if int(c.get("money", 0)) > 0:
		any_row = true
		_crime_btn("%s 欧元 €%d" % [verb, int(c["money"])],
			func() -> void: container_take("money", ""))
	var ids: Array = (c.get("items", {}) as Dictionary).keys()
	ids.sort()
	for id in ids:
		var n := int(c["items"][id])
		if n <= 0 or not ITEM_DEFS.has(str(id)):
			continue
		any_row = true
		var def := item_def(str(id))
		var item_id := str(id)
		_crime_btn("%s %s ×%d [%s] 价值€%d · %.1fkg" % [verb, def["name"], n,
			ITEM_QUALITY_NAMES[int(def["quality"])], int(def["value"]) * n,
			float(def["weight"]) * n],
			func() -> void: container_take("item", item_id))
	if not any_row:
		var lab := Label.new()
		lab.text = "（货箱已空）"
		lab.add_theme_font_override("font", font)
		lab.add_theme_font_size_override("font_size", 18)
		lab.add_theme_color_override("font_color", Color(0.62, 0.70, 0.76))
		crime_list_box.add_child(lab)
	else:
		_crime_btn("全部%s" % verb, func() -> void: container_take_all())
	crime_close_btn.text = "离开"

func container_take(kind: String, item_id: String) -> void:
	var c := container_by_id(container_open_id)
	if c.is_empty():
		close_crime_panel()
		return
	var gain_money := 0
	var taken := {}
	if kind == "money":
		gain_money = int(c.get("money", 0))
		if gain_money <= 0:
			return
		c["money"] = 0
		add_money(gain_money)
	else:
		var items: Dictionary = c.get("items", {})
		var n := int(items.get(item_id, 0))
		if n <= 0 or not ITEM_DEFS.has(item_id):
			return
		items.erase(item_id)
		c["items"] = items
		add_item(item_id, n)
		taken[item_id] = n
	_after_container_take(c, gain_money, taken)

func container_take_all() -> void:
	var c := container_by_id(container_open_id)
	if c.is_empty():
		close_crime_panel()
		return
	var gain_money := int(c.get("money", 0))
	c["money"] = 0
	if gain_money > 0:
		add_money(gain_money)
	var taken := {}
	var items: Dictionary = (c.get("items", {}) as Dictionary).duplicate()
	for id in items.keys():
		var n := int(items[id])
		if n <= 0 or not ITEM_DEFS.has(str(id)):
			continue
		add_item(str(id), n)
		taken[str(id)] = n
		items.erase(id)
	c["items"] = items
	if gain_money <= 0 and taken.is_empty():
		return
	_after_container_take(c, gain_money, taken)

func _after_container_take(c: Dictionary, gain_money: int, taken: Dictionary) -> void:
	refresh_container_label(c)
	save_dirty = true
	var names: Array = []
	if gain_money > 0:
		names.append("欧元€%d" % gain_money)
	for id in taken.keys():
		names.append("%s×%d" % [item_def(str(id))["name"], int(taken[id])])
	var owned: bool = bool(c["owned"])
	log_msg("%s%s：%s（负重 %.1fkg）" % ["偷窃" if owned else "搜刮",
		c["name"], "、".join(names), bag_weight()])
	spawn_float(hero_e, "偷窃" if owned else "搜刮",
		Color(1.0, 0.50, 0.42) if owned else Color(0.98, 0.85, 0.50))
	play_sfx("gear_leather", -11.0, 1.0)
	if owned:
		var value := gain_money
		for id in taken.keys():
			value += int(item_def(str(id))["value"]) * int(taken[id])
		register_theft(c, gain_money, taken, value)
	rebuild_container_panel()
	refresh_hud()

func close_crime_panel() -> void:
	container_open_id = ""
	crime_panel_mode = ""
	if crime_panel:
		crime_panel.visible = false

func crime_panel_close_pressed() -> void:
	if crime_panel_mode == "warn":
		crime_refuse() # 警告面板离开=拒绝配合, 守卫追捕
	else:
		close_crime_panel()

# ---- NPC 名字/标识 (目击事件栏写明谁发现) ----
func npc_display_name(n: Dictionary) -> String:
	var trig := str(n.get("dlg_trigger", ""))
	var by_trig := {"npc:doctor": "诊所医生", "npc:guard": "守卫队长",
		"npc:warehouse_guard": "仓库值守人", "npc:drinks": "饮料摊主",
		"npc:grocery": "杂货摊主", "npc:ling": "酒吧歌手",
		"npc:musician": "电子琴手", "npc:bbq": "串烧摊主",
		"npc:repair": "修理摊主", "npc:hong": "面馆老板",
		"npc:supply": "补给摊主", "npc:liquor": "酒水摊主",
		"npc:qin": "老秦", "npc:liao": "拾荒者", "npc:wansheng": "失踪者",
		"npc:gang": "西街口地头蛇", "npc:weapon": "武器店老板",
		"npc:pawn": "当铺老板", "npc:hotel": "旅馆老板",
		"npc:bar": "酒吧老板", "region:alley_brawl": "争端者",
		"region:cart": "打手", "region:ruin": "废楼来客",
		"region:assembly": "结算人"}
	if by_trig.has(trig):
		return str(by_trig[trig])
	if n.has("keeper_id"):
		return {"bbq": "串烧摊主", "repair": "修理摊主", "noodle": "面馆老板",
			"supply": "补给摊主", "liquor": "酒水摊主",
			"egg": "蛋烘糕摊主"}.get(str(n["keeper_id"]), "摊主")
	if str(n.get("sched_id", "")).begins_with("wander"):
		var idx := int(str(n["sched_id"]).trim_prefix("wander"))
		return ["路人阿青", "路人小梅", "路人老周", "路人阿珍",
			"路人阿强", "路人老吴"][idx % 6]
	return {"woman": "路人女子", "oldman": "路人老人",
		"vendor": "街边商贩"}.get(str(n.get("kind", "")), "路人")

func npc_key(n: Dictionary) -> String:
	if str(n.get("dlg_trigger", "")) != "":
		return str(n["dlg_trigger"])
	if n.has("keeper_id"):
		return "keeper:" + str(n["keeper_id"])
	if n.has("sched_id"):
		return "sched:" + str(n["sched_id"])
	var h: Vector3 = n.get("home", Vector3.ZERO)
	return "home:%.1f,%.1f" % [h.x, h.z]

func npc_by_key(key: String) -> Dictionary:
	for n in npcs:
		if npc_key(n) == key:
			return n
	return {}

## 故事/剧情NPC头顶小字名字 (普通路人不加, 克制不遮挡)
func refresh_npc_name_labels() -> void:
	for n in npcs:
		var trig := str(n.get("dlg_trigger", ""))
		var is_story: bool = trig.begins_with("npc:") or trig.begins_with("region:") \
			or n.has("keeper_id")
		if not is_story:
			continue
		var lab: Label3D = n.get("name_label", null)
		if lab == null:
			lab = Label3D.new()
			lab.font = font
			lab.font_size = 64
			lab.pixel_size = 0.0016 # 约0.10m小字
			lab.modulate = Color(0.94, 0.90, 0.80, 0.92)
			lab.outline_size = 6
			lab.outline_modulate = Color(0, 0, 0, 0.75)
			lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lab.no_depth_test = false
			add_child(lab)
			n["name_label"] = lab
		lab.text = npc_display_name(n)
	update_npc_name_labels()

func update_npc_name_labels() -> void:
	for n in npcs:
		var lab: Label3D = n.get("name_label", null)
		if lab == null:
			continue
		var rig: Rig = n["rig"]
		lab.visible = rig.visible
		lab.position = rig.position + Vector3(0, 2.04, 0)

func guard_npcs() -> Array:
	var out: Array = []
	for n in npcs:
		if str(n.get("dlg_trigger", "")) in ["npc:guard", "npc:warehouse_guard"]:
			out.append(n)
	return out

func nearest_guard_npc(from_pos: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 1e9
	for g in guard_npcs():
		if not (g["rig"] as Rig).visible:
			continue
		var d := from_pos.distance_to((g["rig"] as Rig).position)
		if d < best_d:
			best_d = d
			best = g
	return best

# ---- 目击判定: 距离 + 朝向 + 建筑遮挡视线 ----
func crime_los_clear(a: Vector3, b: Vector3) -> bool:
	var d := a.distance_to(b)
	var steps := maxi(1, int(ceil(d / 0.25)))
	for i in range(1, steps):
		var p := a.lerp(b, float(i) / float(steps))
		for r in OBSTACLES + obstacles:
			var rect: Rect2 = r
			# 只算建筑/摊位级遮挡 (货箱等小件不挡视线)
			if rect.size.x * rect.size.y < 2.0 or minf(rect.size.x, rect.size.y) < 0.8:
				continue
			if rect.has_point(Vector2(p.x, p.z)):
				return false
	return true

func crime_witness(c: Dictionary) -> Dictionary:
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	var best: Dictionary = {}
	var best_d := 1e9
	for n in npcs:
		var rig: Rig = n["rig"]
		if not rig.visible:
			continue
		var d := rig.position.distance_to(hp)
		if d > CRIME_WITNESS_R or d >= best_d:
			continue
		if d > 3.0: # 近身必察觉; 远处须在视野内(朝向夹角<100度)
			var fwd := Vector3(sin(rig.rotation.y), 0, cos(rig.rotation.y))
			var to_hero := (hp - rig.position)
			to_hero.y = 0
			if to_hero.length() > 0.01 and fwd.angle_to(to_hero.normalized()) > deg_to_rad(100.0):
				continue
		if not crime_los_clear(rig.position + Vector3(0, 1.4, 0), hp + Vector3(0, 1.2, 0)):
			continue # 建筑遮挡, 没看见
		best = n
		best_d = d
	return best

func crime_fine_calc(value: int) -> int:
	var mult := 1.5
	if crime_rep >= 2:
		mult = 1.2 # 声望好: 守卫从轻
	elif crime_rep <= -3:
		mult = 1.95 # 声望差: 加重
	return maxi(30, int(ceil(float(value) * mult)))

func crime_guard_informed() -> bool:
	# reported=目击者正在举报、守卫尚未接报: 守卫/商铺不得凭空知情
	return str(crime_incident.get("state", "")) in ["approach", "warn", "pursuit", "wanted"]

func crime_shop_surcharge() -> bool:
	return crime_rep <= -3 or crime_guard_informed()

func crime_guard_knows(trig: String) -> bool:
	if crime_fine_due > 0:
		return true # 已记账罚金, 找任一守卫缴清
	if not crime_guard_informed():
		return false
	return str(crime_incident.get("state", "")) == "wanted" \
		or str(crime_incident.get("guard_trigger", "")) == trig

func register_theft(c: Dictionary, gain_money: int, taken: Dictionary, value: int) -> void:
	# P4-B修复: 即使已有未结事件, 本次也必须先目击判定;
	# 无人目击不追加赃物/罪行/罚金, 不得凭空知情
	var witness := crime_witness(c)
	if witness.is_empty():
		add_event("loot", "无人目击，你偷走了%s的财物" % c["owner"])
		save_dirty = true
		return
	var wname := npc_display_name(witness)
	crime_offenses += 1
	var rumor_eid := rumor_on_theft(c, witness, value) # P4-C2 目击者记忆
	spawn_float(witness, "抓小偷！", Color(1.0, 0.45, 0.38))
	play_sfx("ui", -6.0, 0.75, (witness["rig"] as Rig).position + Vector3(0, 1.4, 0))
	if not crime_incident.is_empty():
		# 新目击事件合并入未结事件, 罚金重算
		crime_incident["stolen_money"] = int(crime_incident.get("stolen_money", 0)) + gain_money
		var si: Dictionary = crime_incident.get("stolen_items", {})
		for id in taken.keys():
			si[str(id)] = int(si.get(str(id), 0)) + int(taken[id])
		crime_incident["stolen_items"] = si
		crime_incident["value"] = int(crime_incident.get("value", 0)) + value
		crime_incident["fine"] = crime_fine_calc(int(crime_incident["value"]))
		crime_incident["rumor_eid"] = rumor_eid
		add_event("npc", "目击者%s又发现你偷窃%s的财物，罚金增至 €%d" % [wname,
			c["owner"], int(crime_incident["fine"])])
		if str(crime_incident.get("state", "")) != "reported":
			# 守卫已接报/追捕/通缉中: 只合并, 不重复派守卫
			save_dirty = true
			refresh_hud()
			return
		# 仍在举报未接报: 本次目击按实际距离决定叫喊接报或跑去报告,
		# 不直接让所有守卫和商铺知道
	else:
		crime_incident = {"state": "reported", "witness": wname,
			"witness_key": npc_key(witness), "guard_trigger": "",
			"owner": str(c["owner"]), "container_id": str(c["id"]),
			"stolen_money": gain_money, "stolen_items": taken.duplicate(),
			"value": value, "fine": crime_fine_calc(value),
			"rumor_eid": rumor_eid}
	var guard := nearest_guard_npc((witness["rig"] as Rig).position)
	if guard.is_empty():
		add_event("npc", "目击者%s发现你偷窃，但附近没有守卫" % wname)
		crime_incident["state"] = "wanted"
		save_dirty = true
		return
	crime_incident["guard_trigger"] = str(guard["dlg_trigger"])
	if str(witness.get("dlg_trigger", "")) == str(guard["dlg_trigger"]):
		add_event("npc", "目击者%s当场发现你偷窃" % wname)
		dispatch_guard(guard, wname)
	elif (witness["rig"] as Rig).position.distance_to((guard["rig"] as Rig).position) <= CRIME_GUARD_HEAR_R:
		add_event("npc", "目击者%s发现你偷窃，叫喊引来了%s" % [wname, npc_display_name(guard)])
		dispatch_guard(guard, wname)
	else:
		add_event("npc", "目击者%s发现你偷窃，正跑去向守卫报告" % wname)
		witness["crime_role"] = "report"
		witness["path"] = []
	save_dirty = true
	refresh_hud()

func dispatch_guard(guard: Dictionary, witness_name: String) -> void:
	if crime_incident.is_empty() or guard.is_empty():
		return
	crime_incident["state"] = "approach"
	crime_incident["guard_trigger"] = str(guard["dlg_trigger"])
	rumor_on_guard_report(guard) # P4-C2 接报才知情
	crime_approach_t = 0.0
	guard["crime_role"] = "approach"
	guard["path"] = []
	spawn_float(guard, "站住！", Color(1.0, 0.62, 0.45))
	add_event("npc", "%s接报（目击者%s），正赶来盘问" % [npc_display_name(guard), witness_name])
	save_dirty = true

# ---- 守卫警告/结案/追捕 ----
func open_crime_warn() -> void:
	if crime_incident.is_empty() and crime_fine_due <= 0:
		return
	crime_panel_mode = "warn" if not crime_incident.is_empty() else "fine"
	container_open_id = ""
	hero_e["state"] = "idle"
	hero_e["has_dest"] = false
	for ch in crime_list_box.get_children():
		ch.queue_free()
	crime_btns = []
	var guard := npc_by_key(str(crime_incident.get("guard_trigger", "npc:guard")))
	var gname := npc_display_name(guard) if not guard.is_empty() else "守卫"
	if crime_panel_mode == "fine":
		crime_title.text = "治安罚金"
		crime_body.text = "%s：你还有未缴罚金 €%d。缴清后街区声望慢慢恢复。\n欧元 €%d · 声望 %d" % [
			gname, crime_fine_due, money, crime_rep]
		_crime_btn("缴纳罚金 €%d" % crime_fine_due, func() -> void: crime_pay_fine_due(),
			money < crime_fine_due)
		crime_close_btn.text = "离开"
	else:
		var fine := int(crime_incident.get("fine", 0))
		var si: Dictionary = crime_incident.get("stolen_items", {})
		var goods: Array = []
		if int(crime_incident.get("stolen_money", 0)) > 0:
			goods.append("欧元€%d" % int(crime_incident["stolen_money"]))
		for id in si.keys():
			goods.append("%s×%d" % [item_def(str(id))["name"], int(si[id])])
		crime_title.text = "守卫盘问"
		crime_body.text = "%s：有人看见你偷了%s的财物（%s，价值€%d）。\n归还赃物，或缴纳罚金 €%d 结案。拒绝将被追捕。\n欧元 €%d · 声望 %d%s" % [
			gname, crime_incident.get("owner", "商户"), "、".join(goods),
			int(crime_incident.get("value", 0)), fine, money, crime_rep,
			"（声望差，罚金加重）" if crime_rep <= -3 else ("（声望好，罚金从轻）" if crime_rep >= 2 else "")]
		_crime_btn("归还赃物结案", func() -> void: crime_resolve_return())
		_crime_btn("缴纳罚金 €%d 结案%s" % [fine,
			"（钱不足，差额记账）" if money < fine else ""],
			func() -> void: crime_resolve_pay())
		crime_close_btn.text = "拒绝配合，离开"
	crime_panel.visible = true
	unlock_audio()
	play_sfx("ui", -8.0, 0.85)
	refresh_hud()

func _crime_finish_incident(how: String) -> void:
	var guard_trig := str(crime_incident.get("guard_trigger", "npc:guard"))
	crime_incident = {}
	crime_resolved += 1
	crime_escape_t = 0.0
	for g in guard_npcs():
		if str(g.get("crime_role", "")) == "approach":
			g["crime_role"] = "return"
			g["path"] = []
	var ge := crime_guard_entity()
	if not ge.is_empty() and not bool(ge.get("dead", false)):
		ge["aggro"] = false
		ge["target"] = null
		ge["state"] = "idle"
		ge["parked"] = true
		(ge["rig"] as Rig).visible = false
		(ge["label"] as Label3D).visible = false
		(ge["bar"] as Label3D).visible = false
		var guard := npc_by_key(guard_trig)
		if not guard.is_empty():
			# 同一守卫: 战斗实体退场, 本人从实体位置现身沿路回岗
			(guard["rig"] as Rig).position = (ge["rig"] as Rig).position
			(guard["rig"] as Rig).visible = true
			guard["crime_role"] = "return"
			guard["path"] = []
	else:
		var guard2 := npc_by_key(guard_trig)
		if not guard2.is_empty() and not (guard2["rig"] as Rig).visible:
			(guard2["rig"] as Rig).visible = true
			guard2["crime_role"] = "return"
			guard2["path"] = []
	add_event("npc", "治安事件结案：%s（声望 %d%s）" % [how, crime_rep,
		"，未缴罚金 €%d" % crime_fine_due if crime_fine_due > 0 else ""])
	close_crime_panel()
	save_dirty = true
	refresh_hud()

func crime_resolve_return() -> void:
	if crime_incident.is_empty():
		return
	var missing_value := 0
	var sm := int(crime_incident.get("stolen_money", 0))
	var paid_back := mini(money, sm)
	money -= paid_back
	missing_value += sm - paid_back
	var si: Dictionary = crime_incident.get("stolen_items", {})
	for id in si.keys():
		var need := int(si[id])
		var have := mini(item_count(str(id)), need)
		if have > 0:
			consume_item(str(id), have)
		missing_value += (need - have) * int(item_def(str(id))["value"])
	crime_rep = clampi(crime_rep - 1, -10, 10)
	if missing_value > 0:
		var extra := crime_fine_calc(missing_value)
		var paid := mini(money, extra)
		money -= paid
		crime_fine_due += extra - paid
		_crime_finish_incident("归还赃物，缺失部分折罚金 €%d" % extra)
	else:
		_crime_finish_incident("归还赃物")

func crime_resolve_pay() -> void:
	if crime_incident.is_empty():
		return
	var fine := int(crime_incident.get("fine", 0))
	var paid := mini(money, fine)
	money -= paid
	crime_fine_due += fine - paid
	crime_rep = clampi(crime_rep - 1, -10, 10)
	_crime_finish_incident("缴纳罚金 €%d" % paid)

func crime_pay_fine_due() -> void:
	if crime_fine_due <= 0 or money < crime_fine_due:
		return
	money -= crime_fine_due
	add_event("npc", "缴清治安罚金 €%d" % crime_fine_due)
	crime_fine_due = 0
	crime_rep = clampi(crime_rep + 1, -10, 10)
	close_crime_panel()
	save_dirty = true
	refresh_hud()

func crime_guard_entity() -> Dictionary:
	for e in entities:
		if str(e.get("story_id", "")) == "crime_guard":
			return e
	return {}

func crime_refuse() -> void:
	if crime_incident.is_empty():
		close_crime_panel()
		return
	close_crime_panel()
	crime_rep = clampi(crime_rep - 2, -10, 10)
	crime_incident["state"] = "pursuit"
	crime_escape_t = 0.0
	var guard := npc_by_key(str(crime_incident.get("guard_trigger", "npc:guard")))
	var gpos: Vector3 = (guard["rig"] as Rig).position if not guard.is_empty() \
		else (hero_e["rig"] as Rig).position + Vector3(3, 0, 0)
	var ge := crime_guard_entity()
	if ge.is_empty() or bool(ge.get("dead", false)) or bool(ge.get("freed", false)):
		if not ge.is_empty():
			ge["story_id"] = "crime_guard_old" # 旧守卫已倒地/清理, 新班次接替
		ge = spawn_entity("spear", npc_display_name(guard) if not guard.is_empty() else "街区守卫",
			gpos, 0.0, enemy_cfg("spear"), "spear", 230.0)
		ge["story_id"] = "crime_guard"
	if not guard.is_empty(): # 复用实体时身份与本人统一
		ge["name"] = npc_display_name(guard)
		(ge["label"] as Label3D).text = ge["name"]
	ge["parked"] = false
	ge["dead"] = false
	ge["down_state"] = ""
	ge["hp"] = maxf(float(ge["hp"]), float(ge["maxhp"]) * 0.8)
	ge["carry"] = {"money": 0, "items": {}}
	ge["home"] = (guard["home"] if not guard.is_empty() else gpos)
	ge["spawn_home"] = ge["home"]
	(ge["rig"] as Rig).position = gpos
	(ge["rig"] as Rig).visible = true
	(ge["label"] as Label3D).visible = true
	ge["aggro"] = true
	ge["target"] = hero_e
	ge["state"] = "combat"
	if not guard.is_empty():
		guard.erase("crime_role")
		(guard["rig"] as Rig).visible = false # 守卫本人转入战斗实体, 不双人
	spawn_float(ge, "拒捕！", Color(1.0, 0.45, 0.38))
	add_event("combat", "你拒绝配合，街区守卫开始追捕（声望 %d）" % crime_rep)
	save_dirty = true
	refresh_hud()

func _crime_end_pursuit(reason: String) -> void:
	if crime_incident.is_empty():
		return
	crime_incident["state"] = "wanted"
	crime_escape_t = 0.0
	crime_wanted_cd = 20.0
	var ge := crime_guard_entity()
	if not ge.is_empty() and not bool(ge.get("dead", false)):
		ge["aggro"] = false
		ge["target"] = null
		ge["state"] = "idle"
		ge["parked"] = true
		(ge["rig"] as Rig).visible = false
		(ge["label"] as Label3D).visible = false
		(ge["bar"] as Label3D).visible = false
	var guard := npc_by_key(str(crime_incident.get("guard_trigger", "npc:guard")))
	if not guard.is_empty():
		# 同一守卫: 本人从战斗实体位置现身, 沿路回岗 (不瞬移/不双人)
		if not ge.is_empty() and not bool(ge.get("dead", false)):
			(guard["rig"] as Rig).position = (ge["rig"] as Rig).position
		(guard["rig"] as Rig).visible = true
		guard["crime_role"] = "return"
		guard["path"] = []
	add_event("npc", "%s；通缉未解除，罚金 €%d 仍待处理" % [reason,
		int(crime_incident.get("fine", 0))])
	save_dirty = true
	refresh_hud()

# NPC 犯罪角色移动 (报告/接近/回岗), 独立于作息冻结, 沿道路寻路
func crime_npc_move(n: Dictionary, delta: float) -> bool:
	var role := str(n.get("crime_role", ""))
	if role == "":
		return false
	var rig: Rig = n["rig"]
	var dest := Vector3.ZERO
	var speed := 2.2
	match role:
		"report":
			var guard := nearest_guard_npc(rig.position)
			if guard.is_empty():
				n.erase("crime_role")
				return true
			dest = (guard["rig"] as Rig).position
			if rig.position.distance_to(dest) < 2.2:
				n.erase("crime_role")
				if not crime_incident.is_empty() \
						and str(crime_incident.get("state", "")) == "reported":
					dispatch_guard(guard, str(crime_incident.get("witness", npc_display_name(n))))
				if not schedule_frozen():
					n["sched_state"] = ""
					evaluate_schedules() # 报告完回作息岗位
				return true
		"approach":
			dest = (hero_e["rig"] as Rig).position
			speed = 2.7
			if rig.position.distance_to(dest) < 3.0:
				n["vel"] = Vector3.ZERO
				rig.rotation.y = lerp_angle(rig.rotation.y,
					atan2(dest.x - rig.position.x, dest.z - rig.position.z),
					clampf(delta * 6.0, 0, 1))
				if crime_panel_mode != "warn" and shop_open_id == "" \
						and not dlg_open and menu_open_id == "":
					open_crime_warn()
				return true
		"return":
			dest = n["home"]
			if rig.position.distance_to(dest) < 0.5:
				n.erase("crime_role")
				rig.position = dest
				return true
		_:
			n.erase("crime_role")
			return false
	var r := _npc_path_move(n, delta, dest, speed, true)
	if r == 0:
		n["phase"] = float(n["phase"]) + delta * 7.5
		if not npc_sim_fast:
			var wp := pose_walk("npc", float(n["phase"]), true)
			var sw := sin(float(n["phase"])) * 0.22
			wp["wr_r"] = Vector3(0.28, 0.92, sw)
			wp["wr_l"] = Vector3(-0.28, 0.92, -sw)
			wp.erase("grip")
			wp.erase("blade_dir")
			apply_npc_pose(n, wp)
	elif r == 2:
		n["path"] = [] # 不可达下帧重寻, 不僵死
	return true

func update_crime(delta: float) -> void:
	crime_wanted_cd = maxf(0.0, crime_wanted_cd - delta)
	if crime_incident.is_empty() or hero_e.is_empty():
		return
	var state := str(crime_incident.get("state", ""))
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	if state == "approach":
		crime_approach_t += delta
		var guard := npc_by_key(str(crime_incident.get("guard_trigger", "")))
		if guard.is_empty() or crime_approach_t > 90.0:
			_crime_end_pursuit("守卫一时追不上你")
		elif hp.distance_to((guard["rig"] as Rig).position) > 34.0:
			_crime_end_pursuit("你甩开了赶来的守卫")
	elif state == "pursuit":
		var ge := crime_guard_entity()
		if bool(hero_e.get("dead", false)):
			_crime_end_pursuit("你被送医，追捕暂停")
		elif ge.is_empty() or bool(ge.get("dead", false)):
			_crime_end_pursuit("追捕守卫倒地")
		elif hp.distance_to((ge["rig"] as Rig).position) > CRIME_ESCAPE_R:
			crime_escape_t += delta
			if crime_escape_t >= 6.0:
				_crime_end_pursuit("你脱离了追捕范围")
		else:
			crime_escape_t = 0.0
	elif state == "wanted" and crime_wanted_cd <= 0.0 \
			and shop_open_id == "" and not dlg_open and menu_open_id == "":
		# 通缉中再被守卫看见: 重新接近盘问 (进出店/睡觉/读档不消除)
		for g in guard_npcs():
			var gp: Vector3 = (g["rig"] as Rig).position
			if (g["rig"] as Rig).visible and gp.distance_to(hp) <= 10.0 \
					and crime_los_clear(gp + Vector3(0, 1.4, 0), hp + Vector3(0, 1.2, 0)):
				dispatch_guard(g, str(crime_incident.get("witness", "守卫")))
				break

# ---- 存档/重置 ----
func containers_save() -> Dictionary:
	var out := {}
	for c in containers:
		out[str(c["id"])] = {"money": int(c.get("money", 0)),
			"items": (c.get("items", {}) as Dictionary).duplicate(true)}
	return out

func containers_load(data: Variant) -> void:
	if not (data is Dictionary):
		return
	for c in containers:
		var v: Variant = (data as Dictionary).get(str(c["id"]), null)
		if v is Dictionary:
			c["money"] = maxi(0, int(v.get("money", 0)))
			var items := {}
			for id in (v.get("items", {}) as Dictionary).keys():
				if ITEM_DEFS.has(str(id)) and int(v["items"][id]) > 0:
					items[str(id)] = int(v["items"][id])
			c["items"] = items
			refresh_container_label(c)

func crime_save() -> Dictionary:
	return {"rep": crime_rep, "fine_due": crime_fine_due,
		"offenses": crime_offenses, "resolved": crime_resolved,
		"incident": crime_incident.duplicate(true)}

func crime_load(data: Variant) -> void:
	if not (data is Dictionary):
		return
	crime_rep = clampi(int(data.get("rep", 0)), -10, 10)
	crime_fine_due = maxi(0, int(data.get("fine_due", 0)))
	crime_offenses = maxi(0, int(data.get("offenses", 0)))
	crime_resolved = maxi(0, int(data.get("resolved", 0)))
	crime_incident = (data.get("incident", {}) as Dictionary).duplicate(true)
	# 恢复未解决事件的执行者: 报告中目击者继续跑, 接近中守卫继续赶,
	# 追捕实体由 enemies 存档恢复, 通缉等再被守卫看见
	var state := str(crime_incident.get("state", ""))
	if state == "reported":
		var w := npc_by_key(str(crime_incident.get("witness_key", "")))
		if not w.is_empty():
			w["crime_role"] = "report"
			w["path"] = []
	elif state in ["approach", "warn"]:
		crime_incident["state"] = "approach"
		var g := npc_by_key(str(crime_incident.get("guard_trigger", "npc:guard")))
		if not g.is_empty():
			(g["rig"] as Rig).visible = true
			g["crime_role"] = "approach"
			g["path"] = []
	elif state == "pursuit":
		var g2 := npc_by_key(str(crime_incident.get("guard_trigger", "npc:guard")))
		if not g2.is_empty():
			# 追捕中守卫本人已转入战斗实体: 普通NPC保持隐藏, 只一个可见实体
			(g2["rig"] as Rig).visible = false
			g2.erase("crime_role")
	refresh_hud()

func reset_crime() -> void:
	crime_rep = 0
	crime_fine_due = 0
	crime_offenses = 0
	crime_resolved = 0
	crime_incident = {}
	crime_escape_t = 0.0
	pending_container = ""
	close_crime_panel()
	for n in npcs:
		n.erase("crime_role")
		(n["rig"] as Rig).visible = true
	var ge := crime_guard_entity()
	if not ge.is_empty():
		ge["aggro"] = false
		ge["target"] = null
		ge["parked"] = true
		(ge["rig"] as Rig).visible = false
		(ge["label"] as Label3D).visible = false
		(ge["bar"] as Label3D).visible = false
	init_containers() # 货箱内容复原 (提示点重建)

# ---- P4-B 验收: 六种情况真实操作 ----
func _crime_sim(seconds: float) -> void:
	var steps := int(seconds / 0.1)
	for i in range(steps):
		game_t += 0.1
		for n in npcs:
			if (n["rig"] as Rig).visible:
				update_npc(n, 0.1)
		update_crime(0.1)
		if not hero_e.is_empty() and hero_e["state"] == "move":
			update_entity(hero_e, 0.1)

func _crime_reset_scene() -> void:
	reset_crime()
	money = 200
	medical_debt = 0
	init_new_game()
	money = 200
	for e in entities:
		if int(e.get("team", 1)) == 1 and str(e.get("story_id", "")) == "":
			e["parked"] = true
			e["aggro"] = false
			(e["rig"] as Rig).visible = false
			(e["label"] as Label3D).visible = false
			(e["bar"] as Label3D).visible = false
	for n in npcs:
		n.erase("crime_role")
		(n["rig"] as Rig).position = n["home"]
		(n["rig"] as Rig).visible = true
		n["path"] = []
	hero_e["hp"] = hero_e["maxhp"]
	hero_e["dead"] = false
	hero_e["bleed"] = false
	hero_e["state"] = "idle"
	hero_e["target"] = null
	events = []

func _crime_click_container(c: Dictionary) -> bool:
	# 真实点击路径: 屏幕坐标 -> handle_click -> 走近 -> 面板打开
	var sp := cam.unproject_position((c["pos"] as Vector3) + Vector3(0, 1.0, 0))
	handle_click(sp)
	var steps := 0
	while crime_panel_mode != "container" and steps < 300:
		update_entity(hero_e, 0.1)
		if pending_container != "":
			# 与 _process 相同的到点开面板判定
			if (hero_e["rig"] as Rig).position.distance_to(c["pos"]) < 2.3:
				open_container(c)
		steps += 1
	return crime_panel_mode == "container" and crime_panel.visible

func crime_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	var log: Array = []
	# 第二阶段: 仓库值守人追捕中保存 -> 销毁场景重载 -> 仍追捕/只一个守卫
	if FileAccess.file_exists(CRIME_RELOAD_MARKER):
		var mf := FileAccess.open(CRIME_RELOAD_MARKER, FileAccess.READ)
		var exp: Dictionary = JSON.parse_string(mf.get_as_text())
		mf.close()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CRIME_RELOAD_MARKER))
		fails = exp.get("fails", [])
		log = exp.get("log", [])
		sync_chain_npcs() # 同步不得恢复普通NPC显示造成双人
		var wh := npc_by_key("npc:warehouse_guard")
		var ge := crime_guard_entity()
		var visible_guards := (1 if not wh.is_empty() and (wh["rig"] as Rig).visible else 0) \
			+ (1 if not ge.is_empty() and (ge["rig"] as Rig).visible \
				and not bool(ge.get("parked", false)) else 0)
		if str(crime_incident.get("state", "")) != "pursuit" \
				or str(crime_incident.get("guard_trigger", "")) != "npc:warehouse_guard":
			fails.append("reload_pursuit_state=%s" % str(crime_incident))
		if visible_guards != 1:
			fails.append("reload_visible_guards=%d npc_vis=%s ge_vis=%s" % [visible_guards,
				str(not wh.is_empty() and (wh["rig"] as Rig).visible),
				str(not ge.is_empty() and (ge["rig"] as Rig).visible)])
		if ge.is_empty() or not bool(ge.get("aggro", false)):
			fails.append("reload_guard_not_aggro")
		# 仍能追捕: 主角拉开距离后实体继续接近
		(hero_e["rig"] as Rig).position += Vector3(0, 0, 7.0)
		hero_e["state"] = "idle"
		hero_e["target"] = null
		var d0 := (ge["rig"] as Rig).position.distance_to((hero_e["rig"] as Rig).position) \
			if not ge.is_empty() else 0.0
		for i in range(40):
			if not ge.is_empty():
				update_entity(ge, 0.1)
			update_crime(0.1)
		var d1 := (ge["rig"] as Rig).position.distance_to((hero_e["rig"] as Rig).position) \
			if not ge.is_empty() else 0.0
		if d1 >= d0 - 0.3 and d0 > 4.0:
			fails.append("reload_not_pursuing %.2f->%.2f" % [d0, d1])
		log.append("reload_pursuit visible_guards=%d dist %.2f->%.2f" % [visible_guards, d0, d1])
		# 结案: 战斗实体退场, 本人现身沿路回岗, 恢复对话
		money = maxi(money, 500)
		crime_resolve_pay()
		if not crime_incident.is_empty() or (wh["rig"] as Rig).visible == false \
				or (not ge.is_empty() and (ge["rig"] as Rig).visible):
			fails.append("resolve_guard_restore npc_vis=%s ge_vis=%s" % [
				str((wh["rig"] as Rig).visible),
				str(not ge.is_empty() and (ge["rig"] as Rig).visible)])
		var home_d0 := (wh["rig"] as Rig).position.distance_to(wh["home"])
		for i in range(600):
			update_npc(wh, 0.1)
			if str(wh.get("crime_role", "")) == "":
				break
		var home_d1 := (wh["rig"] as Rig).position.distance_to(wh["home"])
		if home_d1 > 0.6:
			fails.append("guard_not_returned_home d=%.2f role=%s" % [home_d1,
				str(wh.get("crime_role", ""))])
		log.append("resolve_return_home %.2f->%.2f" % [home_d0, home_d1])
		(hero_e["rig"] as Rig).position = (wh["rig"] as Rig).position + Vector3(0, 0, 2.0)
		open_dialogue("npc:warehouse_guard")
		if not dlg_open:
			fails.append("resolve_dialogue_not_restored")
		else:
			close_dialogue()
		log.append("resolve_dialogue_ok")
		print("CRIME_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
			" | ", " | ".join(log))
		get_tree().quit()
		return
	# 1) 无主拾取: 废墟货箱搜刮, 不犯法
	_crime_reset_scene()
	var ruin := container_by_id("ruin_south")
	(hero_e["rig"] as Rig).position = Vector3(-16.5, 0, 11.0)
	cam_target = Vector3(-17.0, 0.6, 12.0)
	set_camera(cam_target, cam_ortho)
	if not _crime_click_container(ruin):
		fails.append("ruin_panel_not_open")
	if not crime_title.text.contains("搜刮"):
		fails.append("ruin_title=" + crime_title.text)
	var band0 := item_count("bandage")
	container_take_all()
	if item_count("bandage") != band0 + 1 or item_count("part") < 1:
		fails.append("ruin_take bag=%s" % str(bag))
	if not crime_incident.is_empty() or crime_offenses != 0:
		fails.append("ruin_crime_triggered")
	if not container_empty(ruin):
		fails.append("ruin_not_empty")
	if (ruin.get("marker", null) as Sprite3D).visible:
		fails.append("empty_marker_still_visible")
	var clinic_m := container_by_id("clinic_crate")
	if not (clinic_m.get("marker", null) as Sprite3D).visible \
			or clinic_m.has("label"):
		fails.append("crate_marker_missing_or_label_left")
	game_t = 0.0
	update_container_markers()
	var alpha_lo := (clinic_m["marker"] as Sprite3D).modulate.a
	game_t = PI / 4.0
	update_container_markers()
	var alpha_hi := (clinic_m["marker"] as Sprite3D).modulate.a
	if alpha_hi <= alpha_lo + 0.05 or alpha_hi > 0.45:
		fails.append("marker_pulse lo=%.2f hi=%.2f" % [alpha_lo, alpha_hi])
	log.append("marker_dot empty_hidden pulse=%.2f->%.2f" % [alpha_lo, alpha_hi])
	close_crime_panel()
	log.append("unowned_ok bag_bandage=%d" % item_count("bandage"))
	# 2) 无人目击偷窃: 商户货箱, 周围 NPC 全移远/背对, 无治安反应
	_crime_reset_scene()
	var clinic_c := container_by_id("clinic_crate")
	(hero_e["rig"] as Rig).position = Vector3(4.3, 0, -2.8)
	cam_target = Vector3(4.3, 0.6, -3.4)
	set_camera(cam_target, cam_ortho)
	for n in npcs:
		(n["rig"] as Rig).position = Vector3(-30.0, 0, -20.0)
	if not _crime_click_container(clinic_c):
		fails.append("clinic_panel_not_open")
	if not crime_title.text.contains("偷窃"):
		fails.append("clinic_title=" + crime_title.text)
	band0 = item_count("bandage")
	container_take_all()
	if item_count("bandage") != band0 + 2:
		fails.append("unwitnessed_take")
	if not crime_incident.is_empty():
		fails.append("unwitnessed_incident=%s" % str(crime_incident))
	var saw_unwitnessed := false
	for e in events:
		if str(e.get("text", "")).contains("无人目击"):
			saw_unwitnessed = true
	if not saw_unwitnessed:
		fails.append("unwitnessed_event_missing")
	close_crime_panel()
	log.append("unwitnessed_ok")
	# 2b) 建筑遮挡: NPC 在墙后 8m 内也看不见
	_crime_reset_scene()
	var doctor := npc_by_key("npc:doctor")
	(hero_e["rig"] as Rig).position = Vector3(4.3, 0, -2.8)
	(doctor["rig"] as Rig).position = Vector3(4.3, 0, -9.5) # 诊所建筑北侧墙后
	(doctor["rig"] as Rig).rotation.y = 0.0
	for n in npcs:
		if n != doctor:
			(n["rig"] as Rig).position = Vector3(-30.0, 0, -20.0)
	if not crime_witness(clinic_c).is_empty():
		fails.append("occlusion_witness_seen")
	log.append("occlusion_ok")
	# 3) 目击举报 + 4) 配合结案: 医生目击 -> 跑去报告/叫喊接报 ->
	# 守卫沿路接近 -> 警告面板 -> 缴纳罚金结案
	_crime_reset_scene()
	(hero_e["rig"] as Rig).position = Vector3(4.3, 0, -2.8)
	cam_target = Vector3(4.3, 0.6, -3.4)
	set_camera(cam_target, cam_ortho)
	(doctor["rig"] as Rig).position = Vector3(4.4, 0, -3.1)
	(doctor["rig"] as Rig).rotation.y = atan2(4.3 - 4.4, -2.8 + 3.1)
	for n in npcs:
		if n != doctor and str(n.get("dlg_trigger", "")) not in ["npc:guard", "npc:warehouse_guard"]:
			(n["rig"] as Rig).position = Vector3(-30.0, 0, -20.0)
	if not _crime_click_container(clinic_c):
		fails.append("witness_panel_not_open")
	container_take_all()
	close_crime_panel()
	if crime_incident.is_empty():
		fails.append("witness_no_incident")
	var saw_witness_event := false
	for e in events:
		if str(e.get("text", "")).contains("目击者诊所医生"):
			saw_witness_event = true
	if not saw_witness_event:
		fails.append("witness_event_name_missing events=%s" % str(events))
	_crime_sim(60.0) # 目击者报告 + 守卫沿路接近到警告
	if crime_panel_mode != "warn" or not crime_panel.visible:
		fails.append("guard_warn_not_open state=%s mode=%s" % [
			str(crime_incident.get("state", "")), crime_panel_mode])
	var fine := int(crime_incident.get("fine", 0))
	var money0 := money
	if fine <= 0:
		fails.append("fine_zero")
	# 进出店铺/睡觉不消除未解决事件
	close_crime_panel()
	open_shop("clinic")
	close_shop()
	advance_world_minutes(120.0)
	if crime_incident.is_empty():
		fails.append("incident_cleared_by_shop_sleep")
	_crime_sim(30.0)
	if crime_panel_mode != "warn":
		# 守卫已在近旁: 直接再盘问
		open_crime_warn()
	crime_resolve_pay()
	if not crime_incident.is_empty() or money != money0 - fine:
		fails.append("pay_resolve money=%d expect=%d incident=%s" % [
			money, money0 - fine, str(crime_incident)])
	if crime_rep != -1 or crime_resolved != 1:
		fails.append("pay_rep=%d resolved=%d" % [crime_rep, crime_resolved])
	log.append("witness_report_pay_ok fine=%d" % fine)
	# 3b) P4-B修复独立复现: 先产生€60罚金(举报未接报), 再无人目击拾取,
	# 罚金仍€60; 举报中守卫/商铺不凭空知情(不涨价/不拦截对话)
	_crime_reset_scene()
	(hero_e["rig"] as Rig).position = Vector3(4.3, 0, -2.8)
	cam_target = Vector3(4.3, 0.6, -3.4)
	set_camera(cam_target, cam_ortho)
	(doctor["rig"] as Rig).position = Vector3(4.4, 0, -3.1)
	(doctor["rig"] as Rig).rotation.y = atan2(4.3 - 4.4, -2.8 + 3.1)
	for n in npcs:
		if n != doctor and str(n.get("dlg_trigger", "")) not in ["npc:guard", "npc:warehouse_guard"]:
			(n["rig"] as Rig).position = Vector3(-30.0, 0, -20.0)
	if not _crime_click_container(clinic_c):
		fails.append("fix_panel_not_open")
	container_take_all()
	close_crime_panel()
	if int(crime_incident.get("fine", 0)) != 60:
		fails.append("fix_fine60=%d incident=%s" % [int(crime_incident.get("fine", 0)),
			str(crime_incident)])
	if str(crime_incident.get("state", "")) != "reported":
		fails.append("fix_state_not_reported=%s" % str(crime_incident.get("state", "")))
	if crime_guard_knows("npc:guard") or crime_guard_knows("npc:warehouse_guard") \
			or crime_shop_surcharge():
		fails.append("fix_reported_leaked_to_guards_shops")
	var rows0 := build_shop_rows("weapon")
	if int(rows0[0]["cost"]) != int(item_def(str(rows0[0]["item"]))["value"]):
		fails.append("fix_shop_surcharge_while_reported cost=%d" % int(rows0[0]["cost"]))
	var fix_value := int(crime_incident.get("value", 0))
	var fix_offenses := crime_offenses
	# 第二笔无人目击: 所有NPC移远, 偷面馆货箱
	for n in npcs:
		(n["rig"] as Rig).position = Vector3(-30.0, 0, -20.0)
		n.erase("crime_role")
	(hero_e["rig"] as Rig).position = Vector3(-4.9, 0, -2.4)
	cam_target = Vector3(-4.9, 0.6, -3.0)
	set_camera(cam_target, cam_ortho)
	if not _crime_click_container(container_by_id("noodle_crate")):
		fails.append("fix_second_panel_not_open")
	container_take_all()
	close_crime_panel()
	if int(crime_incident.get("fine", 0)) != 60 \
			or int(crime_incident.get("value", 0)) != fix_value \
			or crime_offenses != fix_offenses:
		fails.append("fix_unwitnessed_merged fine=%d value=%d offenses=%d" % [
			int(crime_incident.get("fine", 0)), int(crime_incident.get("value", 0)),
			crime_offenses])
	log.append("fix_unwitnessed_fine_still60 state=%s" % str(crime_incident.get("state", "")))
	# 5) 拒绝追捕: 再次偷窃被目击 -> 拒绝 -> 守卫战斗追捕 -> 脱离通缉保留
	_crime_reset_scene()
	var noodle_c := container_by_id("noodle_crate")
	(hero_e["rig"] as Rig).position = Vector3(-4.9, 0, -2.4)
	cam_target = Vector3(-4.9, 0.6, -3.0)
	set_camera(cam_target, cam_ortho)
	var hong := _keeper("noodle")
	(hong["rig"] as Rig).position = Vector3(-4.2, 0, -3.4)
	(hong["rig"] as Rig).rotation.y = atan2(-4.9 + 4.2, -2.4 + 3.4)
	for n in npcs:
		if n != hong and str(n.get("dlg_trigger", "")) not in ["npc:guard", "npc:warehouse_guard"]:
			(n["rig"] as Rig).position = Vector3(30.0, 0, 20.0)
	if not _crime_click_container(noodle_c):
		fails.append("refuse_panel_not_open")
	container_take_all()
	close_crime_panel()
	if crime_incident.is_empty():
		fails.append("refuse_no_incident")
	_crime_sim(90.0)
	if crime_panel_mode != "warn":
		fails.append("refuse_warn_not_open state=%s" % str(crime_incident.get("state", "")))
	crime_refuse()
	var ge := crime_guard_entity()
	if ge.is_empty() or not bool(ge.get("aggro", false)) \
			or str(crime_incident.get("state", "")) != "pursuit":
		fails.append("pursuit_not_started")
	# 真实战斗数秒: 守卫接近并交战(或主角反击), 非全城攻击
	var guard_pos0: Vector3 = (ge["rig"] as Rig).position
	for i in range(80):
		update_entity(ge, 0.1)
		update_entity(hero_e, 0.1)
		update_crime(0.1)
	if (ge["rig"] as Rig).position.distance_to(guard_pos0) < 1.0 \
			and (ge["rig"] as Rig).position.distance_to((hero_e["rig"] as Rig).position) > 4.0:
		fails.append("guard_not_pursuing")
	var other_aggro := 0
	for e in entities:
		if int(e.get("team", 1)) == 1 and e != ge and bool(e.get("aggro", false)) \
				and not bool(e.get("parked", false)):
			other_aggro += 1
	if other_aggro > 0:
		fails.append("whole_city_attack n=%d" % other_aggro)
	# 脱离追捕范围持续6秒 -> 通缉保留不消除
	(hero_e["rig"] as Rig).position = Vector3(-34.0, 0, 24.0)
	hero_e["state"] = "idle"
	_crime_sim(8.0)
	if str(crime_incident.get("state", "")) != "wanted":
		fails.append("escape_not_wanted state=%s" % str(crime_incident.get("state", "")))
	log.append("refuse_pursuit_escape_ok rep=%d" % crime_rep)
	# 6) 存档往返: 通缉/罚金/声望/容器状态不消除不重复
	save_game()
	var saved_fine := int(crime_incident.get("fine", 0))
	var saved_rep := crime_rep
	crime_incident = {}
	crime_rep = 0
	containers_load({}) # 不动容器, 下面 load_save 应恢复空箱
	load_save()
	if str(crime_incident.get("state", "")) != "wanted" \
			or int(crime_incident.get("fine", 0)) != saved_fine \
			or crime_rep != saved_rep:
		fails.append("save_crime incident=%s rep=%d" % [str(crime_incident), crime_rep])
	if not container_empty(container_by_id("noodle_crate")):
		fails.append("save_container_not_empty")
	# 自卫/搜刮敌对者不误触犯罪
	var before_offenses := crime_offenses
	var foe: Dictionary = entities[1]
	foe["parked"] = false
	foe["dead"] = true
	foe["down_state"] = "dead"
	foe["carry"] = {"money": 20, "items": {"part": 1}}
	(foe["rig"] as Rig).visible = true
	(foe["rig"] as Rig).position = (hero_e["rig"] as Rig).position + Vector3(1, 0, 0)
	open_loot_panel(foe)
	loot_take_all()
	close_loot_panel()
	if crime_offenses != before_offenses:
		fails.append("loot_hostile_crime")
	log.append("save_roundtrip_ok fine=%d rep=%d" % [saved_fine, saved_rep])
	# 7) P4-B修复: 仓库值守人追捕中保存 -> 销毁场景重载 (第二阶段验收)
	_crime_reset_scene()
	var wh_c := container_by_id("warehouse_crate")
	var wh := npc_by_key("npc:warehouse_guard")
	(hero_e["rig"] as Rig).position = Vector3(25.6, 0, -12.4)
	cam_target = Vector3(25.6, 0.6, -13.6)
	set_camera(cam_target, cam_ortho)
	(wh["rig"] as Rig).position = Vector3(26.4, 0, -14.6)
	(wh["rig"] as Rig).rotation.y = atan2(25.6 - 26.4, -12.4 + 14.6)
	for n in npcs:
		if n != wh and str(n.get("dlg_trigger", "")) != "npc:guard":
			(n["rig"] as Rig).position = Vector3(-30.0, 0, -20.0)
	if not _crime_click_container(wh_c):
		fails.append("wh_panel_not_open")
	container_take_all()
	close_crime_panel()
	if str(crime_incident.get("guard_trigger", "")) != "npc:warehouse_guard":
		fails.append("wh_guard_trigger=%s" % str(crime_incident.get("guard_trigger", "")))
	_crime_sim(60.0)
	if crime_panel_mode != "warn":
		fails.append("wh_warn_not_open state=%s" % str(crime_incident.get("state", "")))
	crime_refuse()
	var wh_ge := crime_guard_entity()
	if str(crime_incident.get("state", "")) != "pursuit" or wh_ge.is_empty() \
			or (wh["rig"] as Rig).visible or not (wh_ge["rig"] as Rig).visible:
		fails.append("wh_pursuit_setup state=%s npc_vis=%s" % [
			str(crime_incident.get("state", "")), str((wh["rig"] as Rig).visible)])
	sync_chain_npcs()
	if (wh["rig"] as Rig).visible:
		fails.append("wh_sync_restored_npc_during_pursuit")
	for i in range(20): # 实际追捕中移动一段再保存
		update_entity(wh_ge, 0.1)
		update_crime(0.1)
	log.append("wh_pursuit_setup fine=%d ge_pos=%s" % [int(crime_incident.get("fine", 0)),
		str((wh_ge["rig"] as Rig).position)])
	save_game()
	var mf3 := FileAccess.open(CRIME_RELOAD_MARKER, FileAccess.WRITE)
	mf3.store_string(JSON.stringify({"fails": fails, "log": log}))
	mf3.close()
	get_tree().reload_current_scene()



## ================= P4-C1 独立街区冲突 =================
## 2 名巡查守卫 (team2/阵营 patrol, 沿环路巡查) + 2 名帮派成员
## (team3/阵营 gang, 南街西段活动), 独立身份不占用主线 NPC
## (守卫队长/仓库值守人仍是对话 NPC, 不复制)。活动单位上限 4。
## 特定地点南街西段 (CONFLICT_ARENA) + 特定时段 22:00-01:00,
## 巡查进入该片且帮派在场时自行对峙->交战, 玩家不在场也真实
## 推进 (实体照常更新, 决策 2Hz 低频)。玩家可围观/离开/介入:
## 打帮派则守卫关系+, 打守卫则帮派关系+, 被打阵营转而敌视玩家。
## 平民 (无剧情路人) 看见冲突停作息远离, 结束后恢复。倒地/昏迷
## 苏醒撤退/重伤/死亡/尸体/搜刮全部走现有 B 轮规则。事件冷却
## 6 游戏小时; 伤亡替补 12 游戏小时后从街口走入 (尸体未清理/
## 人未离场前不进场, 不凭空消失不立刻补员)。胜负影响南街暂时
## 安全程度 -3..3: 守卫胜巡查停留更短更勤+帮派活动点西移避开,
## 帮派胜帮派活动点东移逼近中央+冲突窗口提前。状态跨存档保留。
const CONFLICT_ARENA := Vector3(-10.0, 0, 11.0) # 南街西段/中央广场南缘冲突点
const CONFLICT_MAX_ACTIVE := 4 # 活动单位上限 (2守卫+2帮派)
const CONFLICT_COOLDOWN_MIN := 360.0 # 事件冷却 6 游戏小时
const CONFLICT_REPLACE_MIN := 720.0 # 替补 12 游戏小时后从街口进入
const CONFLICT_PATROL_ROUTE := [Vector3(-19.5, 0, 14.5), Vector3(0.0, 0, 14.5),
	Vector3(19.5, 0, 14.5), Vector3(19.5, 0, -2.0), Vector3(19.5, 0, -16.0),
	Vector3(0.0, 0, -16.5), Vector3(-19.5, 0, -16.0), Vector3(-19.5, 0, -2.0)]
var conflict_test := false
var conflict_phase := "idle" # idle / standoff / fight
var conflict_t := 0.0 # 当前阶段计时 (秒)
var conflict_cooldown_until := -1.0 # 绝对游戏分钟
var conflict_safety := 0 # 南街暂时安全程度 -3..3
var conflict_safety_decay_at := -1.0
var conflict_guard_rel := 0 # 与巡查守卫关系 -5..5
var conflict_gang_rel := 0 # 与帮派关系 -5..5
var conflict_hero_side := "" # 玩家介入所助阵营 guard/gang/both(两边都打)
var conflict_events := 0
var conflict_last_outcome := ""
var conflict_tick := 0.0
var conflict_civ_resume_t := 0.0
var conflict_replace_at := {} # slot -> 绝对游戏分钟
var conflict_generation := {} # slot -> 代次
var conflict_units: Array = [] # 4 个槽位实体 patrol0/patrol1/gang0/gang1
var conflict_witness_keys := {} # 本场冲突交战期间实际目击者 npc_key 集合
const CONFLICT_RELOAD_MARKER := "user://ye_shi_conflict_reload.json"

func conflict_abs_min() -> float:
	return float(world_day_offset * 1440) + world_minutes

func conflict_slot_spec(slot: String) -> Dictionary:
	match slot:
		"patrol0":
			return {"kind": "spear", "faction": "guard", "team": 2,
				"names": ["巡查守卫阿衡", "巡查守卫阿衡的替补", "巡查守卫新班阿衡"],
				"pos": Vector3(-19.5, 0, 8.0), "rot": 0.0, "hp": 230.0,
				"cfg": {"armor": Color("#44526a"), "edge": Color("#a8c8e8"),
					"cloth": Color("#2e3848"), "dark": Color("#1e242e"),
					"accent": Color("#59c8e6"), "bulk": 1.10, "skin": Color("#c89878"),
					"hair": Color("#181a1e"), "style": "security",
					"pauldron": 0.15, "pouch": true}}
		"patrol1":
			return {"kind": "spear", "faction": "guard", "team": 2,
				"names": ["巡查守卫小兰", "巡查守卫小兰的替补", "巡查守卫新班小兰"],
				"pos": Vector3(19.5, 0, -8.0), "rot": PI, "hp": 215.0,
				"cfg": {"armor": Color("#3e5a5e"), "edge": Color("#8ad8d0"),
					"cloth": Color("#2c3e42"), "dark": Color("#1e2a2e"),
					"accent": Color("#59e6dc"), "bulk": 0.96, "skin": Color("#e0b090"),
					"hair": Color("#241418"), "style": "security",
					"pauldron": 0.13, "pouch": true}}
		"gang0":
			return {"kind": "claw", "faction": "gang", "team": 3,
				"names": ["帮派成员阿彪", "帮派成员阿彪的替补", "帮派新面孔阿彪"],
				"pos": Vector3(-15.0, 0, 16.5), "rot": -0.6, "hp": 185.0,
				"cfg": {"armor": Color("#5e3a34"), "edge": Color("#e03a44"),
					"cloth": Color("#3a2a28"), "dark": Color("#281c1a"),
					"accent": Color("#ff7a4a"), "bulk": 1.08, "skin": Color("#b57e56"),
					"hair": Color("#14100e"), "style": "claw",
					"muscle": 1.20, "pouch": true}}
		_:
			return {"kind": "claw", "faction": "gang", "team": 3,
				"names": ["帮派成员老蛇", "帮派成员老蛇的替补", "帮派新面孔老蛇"],
				"pos": Vector3(-20.5, 0, 12.0), "rot": 0.8, "hp": 175.0,
				"cfg": {"armor": Color("#4a3a4e"), "edge": Color("#c85a7a"),
					"cloth": Color("#332838"), "dark": Color("#201a24"),
					"accent": Color("#e05a8a"), "bulk": 0.98, "skin": Color("#a8744e"),
					"hair": Color("#0e0c0a"), "style": "claw",
					"muscle": 1.10, "pouch": true}}

func conflict_label_color(e: Dictionary) -> Color:
	return Color(0.45, 0.85, 1.0) if str(e.get("faction", "")) == "guard" \
		else Color(1.0, 0.55, 0.30)

func is_conflict_unit(e: Dictionary) -> bool:
	return not e.is_empty() and str(e.get("conflict_id", "")) != ""

func spawn_conflict_unit(slot: String, at_pos := Vector3.INF,
		generation := 1) -> Dictionary:
	var spec := conflict_slot_spec(slot)
	var names: Array = spec["names"]
	var ename := str(names[mini(generation - 1, names.size() - 1)])
	var pos: Vector3 = spec["pos"] if at_pos == Vector3.INF else at_pos
	var e := spawn_entity(str(spec["kind"]), ename, pos, float(spec["rot"]),
		spec["cfg"], str(spec["kind"]), float(spec["hp"]))
	e["team"] = int(spec["team"])
	e["conflict_id"] = slot
	e["faction"] = str(spec["faction"])
	e["street"] = false
	e["story_id"] = ""
	e["home"] = spec["pos"]
	e["spawn_home"] = spec["pos"]
	e["hero_hostile"] = false
	e["hero_hit_marked"] = false
	e["lose_hero_t"] = 0.0
	e["routine_wait"] = 0.0
	e["bleed_t"] = 0.0
	e["route_i"] = 0 if slot == "patrol0" else (4 if slot == "patrol1" \
		else (0 if slot == "gang0" else 2))
	if str(spec["faction"]) == "guard":
		e["carry"] = {"money": 24 if slot == "patrol0" else 18,
			"items": {"bandage": 1, "part": 1}}
	else:
		e["carry"] = {"money": 30 if slot == "gang0" else 22,
			"items": {"part": 2, "bandage": 1} if slot == "gang0" \
				else {"part": 1, "food_cake": 1}}
	sync_looted(e)
	(e["label"] as Label3D).modulate = conflict_label_color(e)
	(e["bar"] as Label3D).modulate = conflict_label_color(e)
	apply_pose(e, pose_daily(str(spec["kind"])))
	return e

func spawn_conflict_units() -> void:
	conflict_units = []
	for slot in ["patrol0", "patrol1", "gang0", "gang1"]:
		conflict_generation[slot] = 1
		conflict_units.append(spawn_conflict_unit(slot))
	# 回归测试 (非 conflicttest) 停放隐藏, 不干扰既有验收点击/计数;
	# 正式游戏与 conflicttest/冲突截图全程活跃
	if is_test_run() and not conflict_test \
			and hud_shot not in ["conflict_fight", "conflict_patrol"]:
		for e in conflict_units:
			e["parked"] = true
			(e["rig"] as Rig).visible = false
			(e["label"] as Label3D).visible = false
			(e["bar"] as Label3D).visible = false

func conflict_unit_by_slot(slot: String) -> Dictionary:
	for e in conflict_units:
		if str(e.get("conflict_id", "")) == slot:
			return e
	return {}

func conflict_unit_active(e: Dictionary) -> bool:
	return is_conflict_unit(e) and not bool(e.get("dead", false)) \
		and not bool(e.get("parked", false)) and not bool(e.get("freed", false)) \
		and str(e.get("state", "")) not in ["flee", "gone", "cleaned"]

func conflict_active_units(faction := "") -> Array:
	var out: Array = []
	for e in conflict_units:
		if conflict_unit_active(e) \
				and (faction == "" or str(e.get("faction", "")) == faction):
			out.append(e)
	return out

# 阵营敌对判定: 巡查与帮派只在冲突交战阶段互为敌对 (平时相遇
# 不打); 与街头敌人/剧情敌人/队友互不敌对 (不误伤中立); 对玩家
# 只在被玩家攻击后敌视 (不默认攻击玩家); 队友只助玩家所助阵营。
func is_hostile_pair(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty() or a == b:
		return false
	var a_conf := is_conflict_unit(a)
	var b_conf := is_conflict_unit(b)
	if a_conf and b_conf:
		return str(a.get("faction", "")) != str(b.get("faction", "")) \
			and conflict_phase == "fight"
	if a_conf and str(b.get("kind", "")) == "hero":
		return bool(a.get("hero_hostile", false))
	if b_conf and str(a.get("kind", "")) == "hero":
		if bool(b.get("hero_hostile", false)):
			return true
		var other := "gang" if str(b.get("faction", "")) == "guard" else "guard"
		return conflict_hero_side == other or conflict_hero_side == "both"
	if a_conf or b_conf:
		var conf_e: Dictionary = a if a_conf else b
		var other_e: Dictionary = b if a_conf else a
		if int(other_e.get("team", 1)) == 0: # 玩家队友助所助阵营
			var opp := "gang" if str(conf_e.get("faction", "")) == "guard" else "guard"
			return conflict_hero_side == opp or conflict_hero_side == "both"
		return false
	return int(a.get("team", 1)) != int(b.get("team", 1))

func conflict_routine_point(e: Dictionary) -> Vector3:
	var i := int(e.get("route_i", 0))
	if str(e.get("faction", "")) == "guard":
		return CONFLICT_PATROL_ROUTE[i % CONFLICT_PATROL_ROUTE.size()]
	# 帮派活动点随安全程度移动: 安全高西移避开, 安全低东移逼近中央
	var spots := [Vector3(-22.0, 0, 12.0), Vector3(-15.0, 0, 16.5),
		Vector3(-8.0, 0, 12.5), Vector3(-15.0, 0, 10.5)]
	var p: Vector3 = spots[i % spots.size()]
	if conflict_safety >= 2:
		p.x -= 3.5
	elif conflict_safety <= -2:
		p.x += 3.0
	return p

func conflict_nearest_opponent(e: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 1e9
	for o in conflict_units:
		if o == e or not conflict_unit_active(o):
			continue
		if str(o.get("faction", "")) == str(e.get("faction", "")):
			continue
		var d := (e["rig"] as Rig).position.distance_to((o["rig"] as Rig).position)
		if d < best_d:
			best_d = d
			best = o
	return best

# 冲突单位单步移动 (由 update_entity 调用, 返回是否移动中);
# 交战走现有 combat_step (索敌/对峙/出招/格挡全复用), 巡查/活动
# 走现有 walk_toward 寻路。撤退 (state=flee) 由通用分支处理。
func conflict_unit_step(e: Dictionary, delta: float) -> bool:
	var rig: Rig = e["rig"]
	e["conflict_run"] = false
	# 日常恢复: 脱战后自包扎止血 + 缓慢回血 (伤势不凭空消失,
	# 约 0.8 生命/秒, 重伤需数分钟; 交战中不恢复)
	if conflict_phase == "idle" and not bool(e.get("hero_hostile", false)):
		if bool(e.get("bleed", false)):
			e["bleed_t"] = float(e.get("bleed_t", 0.0)) + delta
			if float(e["bleed_t"]) >= 4.0:
				e["bleed"] = false
				e["bleed_t"] = 0.0
				spawn_float(e, "包扎止血", Color(0.75, 1.0, 0.88))
		elif float(e["hp"]) < float(e["maxhp"]):
			e["hp"] = minf(float(e["maxhp"]), float(e["hp"]) + delta * 0.8)
	# 被玩家攻击后敌视: 追打玩家 (脱离 26m 持续 6 秒后停手)
	if bool(e.get("hero_hostile", false)) and not hero_e.is_empty() \
			and not bool(hero_e.get("dead", false)):
		var hd := rig.position.distance_to((hero_e["rig"] as Rig).position)
		if hd < 26.0:
			e["lose_hero_t"] = 0.0
			e["aggro"] = true
			e["target"] = hero_e
			e["state"] = "combat"
			e["conflict_run"] = hd > float(e["maai"]) + 1.1
			return combat_step(e, hero_e, delta)
		e["lose_hero_t"] = float(e.get("lose_hero_t", 0.0)) + delta
		if float(e["lose_hero_t"]) >= 6.0:
			e["hero_hostile"] = false
			# P4-C1-FIX 介入记号保留到本场冲突结束 (conflict_end/
			# conflict_start 清除), 脱战再打同一人不重复结算关系
			e["aggro"] = false
			e["target"] = null
			e["state"] = "idle"
			# 两边都打时各自独立脱战: 还有任一单位敌视就不清立场
			if conflict_phase == "idle" and not conflict_units.any(
					func(u): return bool(u.get("hero_hostile", false))):
				conflict_hero_side = ""
	if conflict_phase == "fight":
		var foe := conflict_nearest_opponent(e)
		if not foe.is_empty():
			e["aggro"] = true
			e["target"] = foe
			e["state"] = "combat"
			var fd := rig.position.distance_to((foe["rig"] as Rig).position)
			e["conflict_run"] = fd > float(e["maai"]) + 1.1
			return combat_step(e, foe, delta)
		e["aggro"] = false
		e["target"] = null
	elif conflict_phase == "standoff":
		# 对峙: 走到冲突点两侧站位, 持械戒备面向对方
		var slot_i := 0 if str(e["conflict_id"]).ends_with("0") else 1
		var side := -2.6 if str(e.get("faction", "")) == "guard" else 2.6
		var spot := CONFLICT_ARENA + Vector3(side, 0, -1.6 if slot_i == 0 else 1.6)
		e["guard_t"] = 2.0
		e["state"] = "combat"
		if rig.position.distance_to(spot) > 0.8:
			e["conflict_run"] = rig.position.distance_to(spot) > 6.0
			return walk_toward(e, spot, delta, 2.6)
		var opp := conflict_nearest_opponent(e)
		if not opp.is_empty():
			face_toward(e, (opp["rig"] as Rig).position, delta, float(e["turn"]))
		return false
	# 日常: 守卫沿环路巡查 / 帮派在南街西段活动, 到点停留
	e["aggro"] = false
	e["target"] = null
	if float(e.get("routine_wait", 0.0)) > 0.0:
		e["routine_wait"] = float(e["routine_wait"]) - delta
		e["state"] = "idle"
		return false
	var dest := conflict_routine_point(e)
	if rig.position.distance_to(dest) < 0.7:
		e["route_i"] = int(e.get("route_i", 0)) + 1
		# 安全程度高: 巡查停留更短 (更勤); 帮派停留更久 (避风头)
		var base_wait := 5.0 if str(e.get("faction", "")) == "guard" else 9.0
		if str(e.get("faction", "")) == "guard" and conflict_safety >= 1:
			base_wait = 2.0
		if str(e.get("faction", "")) == "gang" and conflict_safety >= 2:
			base_wait = 14.0
		e["routine_wait"] = base_wait * rng.randf_range(0.7, 1.3)
		e["state"] = "idle"
		return false
	e["state"] = "move"
	return walk_toward(e, dest, delta,
		1.55 if str(e.get("faction", "")) == "guard" else 1.25)

func conflict_hero_near(r := 30.0) -> bool:
	return not hero_e.is_empty() and (hero_e["rig"] as Rig).position \
		.distance_to(CONFLICT_ARENA) <= r

func conflict_start() -> void:
	conflict_phase = "standoff"
	conflict_t = 3.0
	conflict_events += 1
	conflict_witness_keys = {} # 新一场冲突重新记录实际目击者
	if not conflict_units.any(
			func(u): return bool(u.get("hero_hostile", false))):
		conflict_hero_side = ""
	for e in conflict_units:
		e["hero_hit_marked"] = false # 新一场冲突重新结算介入关系
		if conflict_unit_active(e):
			e["aggro"] = false
			e["target"] = null
			e["routine_wait"] = 0.0
			maybe_battle_shout(e)
	conflict_record_witnesses()
	conflict_assign_civilians()
	if conflict_hero_near():
		add_event("npc", "南街西段巡查守卫与帮派成员对峙（可围观、介入或离开）")
	save_dirty = true

func conflict_begin_fight() -> void:
	conflict_phase = "fight"
	conflict_t = 0.0
	conflict_record_witnesses()
	for e in conflict_units:
		if conflict_unit_active(e):
			var foe := conflict_nearest_opponent(e)
			if not foe.is_empty():
				e["aggro"] = true
				e["target"] = foe
				e["state"] = "combat"
	if conflict_hero_near():
		add_event("combat", "南街西段街区冲突打起来了，平民正在躲避")
	save_dirty = true

func conflict_end(outcome: String) -> void:
	conflict_phase = "idle"
	conflict_t = 0.0
	conflict_last_outcome = outcome
	conflict_cooldown_until = conflict_abs_min() + CONFLICT_COOLDOWN_MIN
	conflict_civ_resume_t = 3.0
	for e in conflict_units:
		if conflict_unit_active(e):
			e["aggro"] = false
			e["target"] = null
			e["state"] = "idle"
			e["bleed"] = false # 幸存者自行包扎, 不战后出血倒地
			e["hero_hit_marked"] = false
	var msg := ""
	match outcome:
		"guard_win":
			conflict_safety = mini(3, conflict_safety + 1)
			conflict_safety_decay_at = conflict_abs_min() + 720.0
			msg = "街区冲突结束：巡查守卫占上风，南街暂时更安全（巡查更勤，帮派避开）"
		"gang_win":
			conflict_safety = maxi(-3, conflict_safety - 1)
			conflict_safety_decay_at = conflict_abs_min() + 720.0
			msg = "街区冲突结束：帮派占上风，南街暂时更危险（帮派活动逼近中央）"
		_:
			msg = "街区冲突结束：双方停手散开，南街暂时平静"
	# P4-C2-FIX 只记交战期间实际目击者, 事后路过者不凭空成为目击者
	rumor_on_conflict_end(outcome, conflict_witness_keys.keys())
	conflict_witness_keys = {}
	if conflict_hero_near(36.0):
		add_event("npc", msg + "（安全程度 %d）" % conflict_safety)
	save_dirty = true
	refresh_hud()

# 交战期间实际目击记录: 以各活动冲突单位的真实位置扫描 (18m+视线),
# 在对峙/开打/交战决策 tick 调用; 冲突结束后才到场的人不在集合内。
func conflict_record_witnesses() -> void:
	if conflict_phase == "idle":
		return
	for e in conflict_units:
		if not conflict_unit_active(e):
			continue
		for n in rumor_witness_scan((e["rig"] as Rig).position, 18.0):
			conflict_witness_keys[npc_key(n)] = true

# 平民避让: 无剧情路人看见冲突 (距离+视线) 停作息远离, 结束后恢复;
# 剧情 NPC/店员豁免 (防任务卡死/店铺无人), 不会被误伤 (无血量系统)
func conflict_assign_civilians() -> void:
	if conflict_phase == "idle":
		return
	var safe_spots := [Vector2(4.0, 18.0), Vector2(8.0, 11.0),
		Vector2(-24.0, 20.0), Vector2(2.0, 20.0), Vector2(-24.0, 6.0)]
	for n in npcs:
		if bool(n.get("conflict_flee", false)) or n.has("keeper_id") \
				or str(n.get("dlg_trigger", "")) != "" \
				or str(n.get("crime_role", "")) != "":
			continue
		var rig: Rig = n["rig"]
		if not rig.visible:
			continue
		if rig.position.distance_to(CONFLICT_ARENA) > 12.0:
			continue
		if not crime_los_clear(rig.position + Vector3(0, 1.4, 0),
				CONFLICT_ARENA + Vector3(0, 1.2, 0)):
			continue
		var best := Vector3.ZERO
		var best_score := 1e9
		for sp in safe_spots:
			var cand := Vector3(sp.x, 0, sp.y)
			if cand.distance_to(CONFLICT_ARENA) < 13.0:
				continue
			var score := rig.position.distance_to(cand)
			if score < best_score:
				best_score = score
				best = cand
		if best == Vector3.ZERO:
			continue
		n["conflict_flee"] = true
		n["conflict_flee_dest"] = best
		n["path"] = []
		spawn_float(n, "快躲开！", Color(0.98, 0.85, 0.55))

func conflict_civilian_step(n: Dictionary, delta: float) -> bool:
	# 返回 true=已接管本帧 (避让中), false=恢复正常作息
	if not bool(n.get("conflict_flee", false)):
		return false
	if conflict_phase == "idle" and conflict_civ_resume_t <= 0.0:
		n.erase("conflict_flee")
		n.erase("conflict_flee_dest")
		n["path"] = []
		if not schedule_frozen():
			n["sched_state"] = ""
			evaluate_schedules() # 恢复原作息派单
		return false
	var rig: Rig = n["rig"]
	var dest: Vector3 = n.get("conflict_flee_dest", rig.position)
	var r := _npc_path_move(n, delta, dest, 2.6, true)
	if r == 0:
		n["phase"] = float(n["phase"]) + delta * 8.5
		if not npc_sim_fast:
			var wp := pose_walk("npc", float(n["phase"]), true)
			var sw := sin(float(n["phase"])) * 0.24
			wp["wr_r"] = Vector3(0.28, 0.95, sw)
			wp["wr_l"] = Vector3(-0.28, 0.95, -sw)
			wp.erase("grip")
			wp.erase("blade_dir")
			apply_npc_pose(n, wp)
	elif r == 2:
		n["path"] = []
	else:
		_apply_npc_idle(n)
		face_toward({"rig": rig, "turn": 5.0}, CONFLICT_ARENA, delta, 5.0)
	return true

# 玩家介入: 命中某阵营成员 -> 该阵营敌视玩家, 另一阵营关系+
func conflict_on_hero_hit(victim: Dictionary) -> void:
	var faction := str(victim.get("faction", ""))
	var assisted := "gang" if faction == "guard" else "guard"
	victim["hero_hostile"] = true
	victim["target"] = hero_e
	victim["aggro"] = true
	if str(victim.get("state", "")) == "flee":
		victim["state"] = "combat"
	# P4-C1-FIX 先攻帮派再攻守卫 (side=both) 时, 不得清除先被打
	# 阵营的敌视: 两边独立保持敌意, 直到各自正常脱战 (26m/6秒)。
	# 只有从未被玩家攻击过的受助阵营才解除对玩家的敌视。
	var prev_side := conflict_hero_side
	var assisted_attacked_before: bool = prev_side == "both" \
			or prev_side == faction
	for e in conflict_units:
		if not conflict_unit_active(e):
			continue
		if str(e.get("faction", "")) == faction:
			e["hero_hostile"] = true # 同阵营共同敌视 (目标保留原对手)
		elif e.get("target", null) == hero_e \
				and not assisted_attacked_before:
			e["target"] = null
			e["hero_hostile"] = false
	if bool(victim.get("hero_hit_marked", false)):
		return
	victim["hero_hit_marked"] = true
	# P4-C2-FIX 目击扫描用被击中实体的真实位置, 不是固定冲突点
	rumor_on_hero_hit(faction, (victim["rig"] as Rig).position)
	if conflict_hero_side == faction or conflict_hero_side == "both":
		conflict_hero_side = "both" # 两边都打, 两边都敌视
	else:
		conflict_hero_side = assisted
	if faction == "guard":
		conflict_guard_rel = clampi(conflict_guard_rel - 2, -5, 5)
		conflict_gang_rel = clampi(conflict_gang_rel + 1, -5, 5)
		add_event("npc", "被巡查守卫盯上")
	else:
		conflict_gang_rel = clampi(conflict_gang_rel - 2, -5, 5)
		conflict_guard_rel = clampi(conflict_guard_rel + 1, -5, 5)
		add_event("npc", "被帮派成员盯上")
	save_dirty = true

func update_conflict(delta: float) -> void:
	if conflict_units.is_empty():
		return
	# 阶段计时 (真实推进, 玩家不在场同样进行)
	if conflict_phase == "standoff":
		conflict_t -= delta
		if conflict_t <= 0.0:
			conflict_begin_fight()
	elif conflict_phase == "fight":
		conflict_t += delta
	conflict_civ_resume_t = maxf(0.0, conflict_civ_resume_t - delta)
	conflict_tick -= delta
	if conflict_tick > 0.0:
		return
	conflict_tick = 0.5 # 决策 2Hz 低频, 战斗本身逐帧真实推进
	if conflict_phase != "idle":
		conflict_record_witnesses() # 交战期间实际目击者持续记录
	var abs_min := conflict_abs_min()
	# 安全程度 12 游戏小时后向 0 回归
	if conflict_safety != 0 and conflict_safety_decay_at > 0.0 \
			and abs_min >= conflict_safety_decay_at:
		conflict_safety += (-1 if conflict_safety > 0 else 1)
		conflict_safety_decay_at = abs_min + 720.0 if conflict_safety != 0 else -1.0
	# 伤亡替补计时: 倒地/离场/清理后 12 游戏小时, 且人已离场或
	# 尸体已清理才从街口走入 (不立刻补员, 不与尸体同场复制)
	for idx in range(conflict_units.size()):
		var e: Dictionary = conflict_units[idx]
		var slot := str(e.get("conflict_id", ""))
		var gone: bool = bool(e.get("freed", false)) \
			or str(e.get("state", "")) in ["gone", "cleaned"] \
			or (bool(e.get("parked", false)) and not bool(e.get("dead", false)))
		if bool(e.get("dead", false)) or gone:
			if not conflict_replace_at.has(slot):
				conflict_replace_at[slot] = abs_min + CONFLICT_REPLACE_MIN
		if gone and conflict_phase == "idle" \
				and conflict_replace_at.has(slot) \
				and abs_min >= float(conflict_replace_at[slot]):
			conflict_replace_at.erase(slot)
			var gen := int(conflict_generation.get(slot, 1)) + 1
			conflict_generation[slot] = gen
			# 旧实体节点释放并移出实体表, 活动单位恒 <=4
			if is_instance_valid(e.get("rig")):
				for j in range(rigs.size() - 1, -1, -1):
					if rigs[j]["rig"] == e["rig"]:
						rigs.remove_at(j)
				(e["rig"] as Rig).queue_free()
			if is_instance_valid(e.get("label")):
				(e["label"] as Label3D).queue_free()
			if is_instance_valid(e.get("bar")):
				(e["bar"] as Label3D).queue_free()
			entities.erase(e)
			var entry := EXIT_POINTS[1] if str(e.get("faction", "")) == "guard" \
				else EXIT_POINTS[0]
			var ne := spawn_conflict_unit(slot, entry, gen)
			ne["state"] = "move"
			conflict_units[idx] = ne
			if conflict_hero_near(36.0):
				add_event("npc", "「%s」从街口走进街区接替" % ne["name"])
			save_dirty = true
	# 关系极差: 该阵营在近处看见玩家即敌视 (介入后果, 非默认攻击)
	if not hero_e.is_empty() and not bool(hero_e.get("dead", false)):
		for e2 in conflict_units:
			if not conflict_unit_active(e2) or bool(e2.get("hero_hostile", false)):
				continue
			var rel := conflict_guard_rel if str(e2.get("faction", "")) == "guard" \
				else conflict_gang_rel
			if rel <= -3 and (e2["rig"] as Rig).position.distance_to(
					(hero_e["rig"] as Rig).position) <= 9.0:
				e2["hero_hostile"] = true
				spawn_float(e2, "盯上你了", Color(1.0, 0.55, 0.40))
				add_event("npc", "被「%s」盯上" % e2["name"])
	if conflict_phase == "fight":
		conflict_assign_civilians()
		# 撤退判定: 重伤或同伴倒下且自身伤重 -> 逃向街口 (现有 flee)
		for e3 in conflict_units:
			if not conflict_unit_active(e3):
				continue
			var frac := float(e3["hp"]) / maxf(1.0, float(e3["maxhp"]))
			var ally_down := false
			for o in conflict_units:
				if o != e3 and str(o.get("faction", "")) == str(e3.get("faction", "")) \
						and not conflict_unit_active(o):
					ally_down = true
			if frac < 0.22 or (ally_down and frac < 0.38):
				e3["state"] = "flee"
				e3["aggro"] = false
				e3["target"] = null
				e3["act"] = {}
				e3["flee_dest"] = EXIT_POINTS[1] \
					if str(e3.get("faction", "")) == "guard" else EXIT_POINTS[0]
				spawn_float(e3, "撤退！", Color(0.98, 0.82, 0.45))
				if conflict_hero_near():
					add_event("combat", "「%s」带伤撤退" % e3["name"])
		var guards := conflict_active_units("guard").size()
		var gangs := conflict_active_units("gang").size()
		if guards == 0 and gangs == 0:
			conflict_end("draw")
		elif gangs == 0:
			conflict_end("guard_win")
		elif guards == 0:
			conflict_end("gang_win")
		elif conflict_t > 120.0:
			conflict_end("draw") # 久战不下: 双方停手 (防无限战斗)
		return
	if conflict_phase != "idle":
		return
	# 触发: 特定时段 + 冷却结束 + 巡查进入南街西段 + 帮派在场
	var h := world_hour()
	var win_start := 21.0 if conflict_safety <= -2 else 22.0
	var win_end := 0.0 if conflict_safety >= 2 else 1.0
	var in_window: bool = h >= win_start or h < win_end
	if not in_window or abs_min < conflict_cooldown_until:
		return
	if not quest_battle.is_empty():
		return # 主线战斗进行中不叠加街区冲突
	if conflict_active_units("guard").is_empty() \
			or conflict_active_units("gang").is_empty():
		return
	var patrol_near := false
	for e4 in conflict_active_units("guard"):
		if (e4["rig"] as Rig).position.distance_to(CONFLICT_ARENA) <= 17.0:
			patrol_near = true
	var gang_near := false
	for e5 in conflict_active_units("gang"):
		if (e5["rig"] as Rig).position.distance_to(CONFLICT_ARENA) <= 14.0:
			gang_near = true
	if patrol_near and gang_near:
		conflict_start()

func conflict_save() -> Dictionary:
	var units: Array = []
	for e in conflict_units:
		var pos: Vector3 = e.get("clean_pos", Vector3.ZERO) \
			if bool(e.get("freed", false)) else (e["rig"] as Rig).position
		var fd: Vector3 = e.get("flee_dest", Vector3.ZERO)
		units.append({"slot": str(e.get("conflict_id", "")),
			"name": str(e.get("name", "")), "x": pos.x, "z": pos.z,
			"rot": 0.0 if bool(e.get("freed", false)) else (e["rig"] as Rig).rotation.y,
			"hp": float(e.get("hp", 0.0)), "maxhp": float(e.get("maxhp", 1.0)),
			"dead": bool(e.get("dead", false)),
			"down_state": str(e.get("down_state", "")),
			"down_t": float(e.get("down_t", 0.0)),
			"wake_t": float(e.get("wake_t", DOWN_WAKE_MIN)),
			"critical_t": float(e.get("critical_t", 30.0)),
			"corpse_t": float(e.get("corpse_t", 0.0)),
			"bleed": bool(e.get("bleed", false)),
			"bleed_down_t": float(e.get("bleed_down_t", 0.0)),
			"parked": bool(e.get("parked", false)),
			"state": str(e.get("state", "idle")),
			"aggro": bool(e.get("aggro", false)),
			"hero_hostile": bool(e.get("hero_hostile", false)),
			"hero_hit_marked": bool(e.get("hero_hit_marked", false)),
			"lose_hero_t": float(e.get("lose_hero_t", 0.0)),
			"route_i": int(e.get("route_i", 0)),
			"carry": (e.get("carry", {"money": 0, "items": {}}) as Dictionary).duplicate(true),
			"counted_down": bool(e.get("counted_down", false)),
			"flee_x": fd.x, "flee_z": fd.z})
	return {"phase": conflict_phase, "t": conflict_t,
		"cooldown_until": conflict_cooldown_until,
		"safety": conflict_safety, "safety_decay_at": conflict_safety_decay_at,
		"guard_rel": conflict_guard_rel, "gang_rel": conflict_gang_rel,
		"hero_side": conflict_hero_side, "events": conflict_events,
		"last_outcome": conflict_last_outcome,
		"witness_keys": conflict_witness_keys.keys(),
		"replace_at": conflict_replace_at.duplicate(true),
		"generation": conflict_generation.duplicate(true), "units": units}

func conflict_load(data: Variant) -> void:
	if not (data is Dictionary) or (data as Dictionary).is_empty():
		return
	conflict_phase = str(data.get("phase", "idle"))
	if conflict_phase not in ["idle", "standoff", "fight"]:
		conflict_phase = "idle"
	conflict_t = float(data.get("t", 0.0))
	conflict_cooldown_until = float(data.get("cooldown_until", -1.0))
	conflict_safety = clampi(int(data.get("safety", 0)), -3, 3)
	conflict_safety_decay_at = float(data.get("safety_decay_at", -1.0))
	conflict_guard_rel = clampi(int(data.get("guard_rel", 0)), -5, 5)
	conflict_gang_rel = clampi(int(data.get("gang_rel", 0)), -5, 5)
	conflict_hero_side = str(data.get("hero_side", ""))
	conflict_events = maxi(0, int(data.get("events", 0)))
	conflict_last_outcome = str(data.get("last_outcome", ""))
	conflict_witness_keys = {}
	for wk in data.get("witness_keys", []):
		conflict_witness_keys[str(wk)] = true
	conflict_replace_at = (data.get("replace_at", {}) as Dictionary).duplicate(true)
	conflict_generation = (data.get("generation", {}) as Dictionary).duplicate(true)
	for ud_v in data.get("units", []):
		var ud: Dictionary = ud_v
		var e := conflict_unit_by_slot(str(ud.get("slot", "")))
		if e.is_empty() or bool(e.get("freed", false)):
			continue
		var rig: Rig = e["rig"]
		rig.position = Vector3(float(ud.get("x", rig.position.x)), 0,
			float(ud.get("z", rig.position.z)))
		rig.rotation.y = float(ud.get("rot", rig.rotation.y))
		e["name"] = str(ud.get("name", e["name"]))
		(e["label"] as Label3D).text = str(e["name"])
		e["maxhp"] = float(ud.get("maxhp", e["maxhp"]))
		e["hp"] = clampf(float(ud.get("hp", e["maxhp"])), 0.0, float(e["maxhp"]))
		e["dead"] = bool(ud.get("dead", false))
		e["down_state"] = str(ud.get("down_state", ""))
		e["down_t"] = float(ud.get("down_t", 0.0))
		e["wake_t"] = float(ud.get("wake_t", DOWN_WAKE_MIN))
		e["critical_t"] = float(ud.get("critical_t", 30.0))
		e["corpse_t"] = float(ud.get("corpse_t", 0.0))
		e["bleed"] = bool(ud.get("bleed", false))
		e["bleed_down_t"] = float(ud.get("bleed_down_t", 0.0))
		e["parked"] = bool(ud.get("parked", false))
		e["state"] = str(ud.get("state", "idle"))
		e["aggro"] = bool(ud.get("aggro", false))
		e["hero_hostile"] = bool(ud.get("hero_hostile", false))
		# P4-C1-FIX 介入记号跨存档: 读档再打同一人不重复结算关系
		e["hero_hit_marked"] = bool(ud.get("hero_hit_marked", false))
		e["lose_hero_t"] = float(ud.get("lose_hero_t", 0.0))
		e["route_i"] = int(ud.get("route_i", 0))
		e["counted_down"] = bool(ud.get("counted_down", false))
		e["flee_dest"] = Vector3(float(ud.get("flee_x", 0.0)), 0,
			float(ud.get("flee_z", 0.0)))
		if ud.has("carry"):
			var carry: Dictionary = {"money": maxi(0,
				int((ud["carry"] as Dictionary).get("money", 0))), "items": {}}
			for id in ((ud["carry"] as Dictionary).get("items", {}) as Dictionary).keys():
				if ITEM_DEFS.has(str(id)) and int(ud["carry"]["items"][id]) > 0:
					carry["items"][str(id)] = int(ud["carry"]["items"][id])
			e["carry"] = carry
		sync_looted(e)
		e["act"] = {}
		e["target"] = null
		if str(e["state"]) == "cleaned":
			e["parked"] = true
			rig.visible = false
			(e["label"] as Label3D).visible = false
			(e["bar"] as Label3D).visible = false
		elif bool(e["parked"]) or str(e["state"]) == "gone":
			e["parked"] = true
			rig.visible = false
			(e["label"] as Label3D).visible = false
			(e["bar"] as Label3D).visible = false
		elif bool(e["dead"]):
			if str(e["down_state"]) == "":
				e["down_state"] = "dead"
			e["state"] = "dead"
			e["aggro"] = false
			var saved_pos := rig.position
			start_death(e, saved_pos + Vector3(0.5, 0, 0.5), {"move": "存档"})
			update_death(e, 10.0)
			rig.position.x = saved_pos.x
			rig.position.z = saved_pos.z
			rig.visible = true
		else:
			rig.visible = true
			(e["label"] as Label3D).visible = true
			if str(e["state"]) not in ["flee", "move", "combat", "idle"]:
				e["state"] = "idle"
			apply_pose(e, pose_guard(str(e["kind"])) \
				if conflict_phase != "idle" else pose_daily(str(e["kind"])))
	refresh_hud()

func reset_conflict() -> void:
	conflict_phase = "idle"
	conflict_t = 0.0
	conflict_cooldown_until = -1.0
	conflict_safety = 0
	conflict_safety_decay_at = -1.0
	conflict_guard_rel = 0
	conflict_gang_rel = 0
	conflict_hero_side = ""
	conflict_events = 0
	conflict_last_outcome = ""
	conflict_witness_keys = {}
	conflict_civ_resume_t = 0.0
	conflict_replace_at = {}
	for n in npcs:
		n.erase("conflict_flee")
		n.erase("conflict_flee_dest")
	for idx in range(conflict_units.size()):
		var e: Dictionary = conflict_units[idx]
		var slot := str(e.get("conflict_id", ""))
		conflict_generation[slot] = 1
		if bool(e.get("freed", false)):
			entities.erase(e)
			conflict_units[idx] = spawn_conflict_unit(slot)
			continue
		var spec := conflict_slot_spec(slot)
		e["name"] = str((spec["names"] as Array)[0])
		(e["label"] as Label3D).text = str(e["name"])
		(e["label"] as Label3D).modulate = conflict_label_color(e)
		(e["rig"] as Rig).position = spec["pos"]
		(e["rig"] as Rig).rotation = Vector3(0, float(spec["rot"]), 0)
		(e["rig"] as Rig).visible = true
		(e["label"] as Label3D).visible = true
		e["hp"] = float(spec["hp"])
		e["maxhp"] = float(spec["hp"])
		e["dead"] = false
		e["down_state"] = ""
		e["death"] = {}
		e["bleed"] = false
		e["aggro"] = false
		e["target"] = null
		e["act"] = {}
		e["state"] = "idle"
		e["parked"] = false
		e["hero_hostile"] = false
		e["hero_hit_marked"] = false
		e["counted_down"] = false
		e["route_i"] = 0 if slot == "patrol0" else (4 if slot == "patrol1" \
			else (0 if slot == "gang0" else 2))
		e["routine_wait"] = 0.0
		if str(e.get("faction", "")) == "guard":
			e["carry"] = {"money": 24 if slot == "patrol0" else 18,
				"items": {"bandage": 1, "part": 1}}
		else:
			e["carry"] = {"money": 30 if slot == "gang0" else 22,
				"items": {"part": 2, "bandage": 1} if slot == "gang0" \
					else {"part": 1, "food_cake": 1}}
		sync_looted(e)
		apply_pose(e, pose_daily(str(e["kind"])))

# ---- P4-C1 验收: 五种情况真实操作 ----
func _conflict_sim(seconds: float, update_hero := false,
		step := 0.1) -> void:
	var steps := int(seconds / step)
	for i in range(steps):
		game_t += step
		for e in conflict_units:
			update_entity(e, step)
		if update_hero and not hero_e.is_empty():
			update_entity(hero_e, step)
		for n in npcs:
			if (n["rig"] as Rig).visible and (bool(n.get("conflict_flee", false)) \
					or bool(n.get("wander", false))):
				update_npc(n, step)
		update_conflict(step)
		separate_bodies()

func _conflict_reset_scene() -> void:
	reset_conflict()
	reset_crime()
	money = 200
	medical_debt = 0
	init_new_game()
	money = 200
	for e in entities:
		if int(e.get("team", 1)) == 1 and str(e.get("story_id", "")) == "":
			e["parked"] = true
			e["aggro"] = false
			(e["rig"] as Rig).visible = false
			(e["label"] as Label3D).visible = false
			(e["bar"] as Label3D).visible = false
	for n in npcs:
		n.erase("crime_role")
		n.erase("conflict_flee")
		(n["rig"] as Rig).position = n["home"]
		(n["rig"] as Rig).visible = true
		n["path"] = []
	hero_e["hp"] = hero_e["maxhp"]
	hero_e["dead"] = false
	hero_e["bleed"] = false
	hero_e["state"] = "idle"
	hero_e["target"] = null
	hero_e["manual_target"] = null
	events = []
	world_day_offset = 0
	world_minutes = 20.5 * 60.0

func _conflict_hp_sum() -> float:
	var s := 0.0
	for e in conflict_units:
		s += float(e.get("hp", 0.0))
	return s

func conflict_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	var log: Array = []
	# 第二阶段 (P4-C1-FIX): 介入记号存档重载 + 昏迷/死亡两条替补路径
	if FileAccess.file_exists(CONFLICT_RELOAD_MARKER):
		var mf := FileAccess.open(CONFLICT_RELOAD_MARKER, FileAccess.READ)
		var exp: Dictionary = JSON.parse_string(mf.get_as_text())
		mf.close()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CONFLICT_RELOAD_MARKER))
		fails = exp.get("fails", [])
		log = exp.get("log", [])
		if conflict_units.size() != CONFLICT_MAX_ACTIVE:
			fails.append("reload_units=%d" % conflict_units.size())
		var slots := {}
		for e in conflict_units:
			slots[str(e.get("conflict_id", ""))] = true
		if slots.size() != 4:
			fails.append("reload_slots=%s" % str(slots.keys()))
		var g0 := conflict_unit_by_slot("gang0")
		# 修复2: 命中帮派 +1/-2 后存档重载, 记号恢复, 再打同一人不刷
		if g0.is_empty() or not bool(g0.get("hero_hit_marked", false)):
			fails.append("reload_marker_lost")
		if conflict_guard_rel != 1 or conflict_gang_rel != -2:
			fails.append("reload_rel guard=%d gang=%d" % [conflict_guard_rel,
				conflict_gang_rel])
		if conflict_hero_side != "guard":
			fails.append("reload_side=%s" % conflict_hero_side)
		if not bool(g0.get("hero_hostile", false)):
			fails.append("reload_gang_not_hostile")
		if guard_npcs().size() != 2:
			fails.append("reload_guard_npcs=%d" % guard_npcs().size())
		for e2 in conflict_units:
			if str(e2.get("name", "")) in ["守卫队长", "仓库值守人"]:
				fails.append("reload_duplicate_story_guard=" + str(e2["name"]))
		hurt(g0, 5.0, (hero_e["rig"] as Rig).position, 0.48, hero_e, {})
		if conflict_guard_rel != 1 or conflict_gang_rel != -2:
			fails.append("reload_rehit_rel guard=%d gang=%d" % [
				conflict_guard_rel, conflict_gang_rel])
		log.append("reload_marker rel=%d/%d side=%s rehit_no_farm" % [
			conflict_guard_rel, conflict_gang_rel, conflict_hero_side])
		# 替补路径A 昏迷苏醒撤退: 无过量击倒=昏迷, 苏醒逃向街口离场,
		# 12 游戏小时前不补员, 到时替补从西街口走入
		g0["bleed"] = false
		kill_entity(g0, (hero_e["rig"] as Rig).position, hero_e,
			{"overkill": 0.0})
		if str(g0.get("down_state", "")) != "unconscious":
			fails.append("coma_path_down=%s" % str(g0.get("down_state", "?")))
		(hero_e["rig"] as Rig).position = Vector3(25.0, 0, -16.0)
		var saw_wake_flee := false
		for i in range(440):
			_conflict_sim(0.5, false, 0.5)
			if str(g0.get("state", "")) in ["flee", "gone"]:
				saw_wake_flee = true
			if conflict_phase == "idle" \
					and str(g0.get("state", "")) == "gone":
				break
		if not saw_wake_flee or str(g0.get("state", "")) != "gone":
			fails.append("coma_not_woke_fled state=%s down=%s" % [
				str(g0.get("state", "?")), str(g0.get("down_state", ""))])
		if conflict_phase != "idle":
			fails.append("coma_conflict_not_ended phase=%s" % conflict_phase)
		if int(conflict_generation.get("gang0", 1)) != 1:
			fails.append("coma_replacement_too_early gen=%d" % int(
				conflict_generation.get("gang0", 1)))
		var coma_replace_at := float(conflict_replace_at.get("gang0", -1.0))
		if coma_replace_at < 0.0:
			fails.append("coma_no_replace_timer")
		else:
			advance_world_minutes(maxf(0.0,
				coma_replace_at - 1.0 - conflict_abs_min()))
			_conflict_sim(2.0)
			if int(conflict_generation.get("gang0", 1)) != 1:
				fails.append("coma_replacement_before_12h gen=%d" % int(
					conflict_generation.get("gang0", 1)))
			advance_world_minutes(2.0)
			for i in range(20):
				_conflict_sim(0.5, false, 0.5)
				if int(conflict_generation.get("gang0", 1)) >= 2:
					break
		var ng0 := conflict_unit_by_slot("gang0")
		if int(conflict_generation.get("gang0", 1)) != 2 \
				or ng0.is_empty() or bool(ng0.get("dead", false)) \
				or bool(ng0.get("parked", false)):
			fails.append("coma_replacement_not_arrived gen=%d state=%s" % [
				int(conflict_generation.get("gang0", 1)),
				str(ng0.get("state", "?")) if not ng0.is_empty() else "none"])
		else:
			var entry_d := (ng0["rig"] as Rig).position.distance_to(EXIT_POINTS[0])
			if entry_d > 3.0:
				fails.append("coma_replacement_not_from_exit d=%.1f" % entry_d)
			log.append("coma_replace name=%s entry_d=%.1f active=%d" % [
				ng0["name"], entry_d, conflict_active_units().size()])
		# 替补路径B 死亡清尸: 过量击倒=死亡, 玩家实际远离 >30m,
		# 尸体保留满 300 秒才清理 (不提前), 清理后仍等满 12 游戏小时
		_conflict_reset_scene()
		(hero_e["rig"] as Rig).position = Vector3(25.0, 0, -16.0)
		var dg0 := conflict_unit_by_slot("gang0")
		var hero_corpse_d := (hero_e["rig"] as Rig).position.distance_to(
			(dg0["rig"] as Rig).position)
		if hero_corpse_d <= 30.0:
			fails.append("death_path_hero_too_near d=%.1f" % hero_corpse_d)
		dg0["bleed"] = false
		kill_entity(dg0, (dg0["rig"] as Rig).position + Vector3(0.5, 0, 0.5),
			hero_e, {"overkill": 999.0})
		if str(dg0.get("down_state", "")) != "dead":
			fails.append("death_path_down=%s" % str(dg0.get("down_state", "?")))
		_conflict_sim(1.0, false, 0.5) # 决策 tick 登记替补计时
		var death_replace_at := float(conflict_replace_at.get("gang0", -1.0))
		if death_replace_at < 0.0 or absf(death_replace_at \
				- conflict_abs_min() - CONFLICT_REPLACE_MIN) > 1.0:
			fails.append("death_replace_timer=%.0f abs=%.0f" % [
				death_replace_at, conflict_abs_min()])
		_conflict_sim(288.0, false, 0.5)
		if bool(dg0.get("freed", false)) \
				or str(dg0.get("state", "")) == "cleaned":
			fails.append("corpse_cleaned_early t=%.0f" % float(
				dg0.get("corpse_t", 0.0)))
		var corpse_t_before := float(dg0.get("corpse_t", 0.0))
		for i in range(60):
			_conflict_sim(0.5, false, 0.5)
			if bool(dg0.get("freed", false)):
				break
		if not bool(dg0.get("freed", false)) \
				or str(dg0.get("state", "")) != "cleaned":
			fails.append("corpse_not_cleaned t=%.0f state=%s" % [
				float(dg0.get("corpse_t", 0.0)), str(dg0.get("state", "?"))])
		if float(dg0.get("corpse_t", 0.0)) < CORPSE_KEEP_T:
			fails.append("corpse_cleaned_before_300 t=%.0f" % float(
				dg0.get("corpse_t", 0.0)))
		if int(conflict_generation.get("gang0", 1)) != 1:
			fails.append("death_replacement_before_12h gen=%d" % int(
				conflict_generation.get("gang0", 1)))
		advance_world_minutes(maxf(0.0,
			death_replace_at - 1.0 - conflict_abs_min()))
		_conflict_sim(2.0)
		if int(conflict_generation.get("gang0", 1)) != 1:
			fails.append("death_replacement_at_11h59 gen=%d" % int(
				conflict_generation.get("gang0", 1)))
		advance_world_minutes(2.0)
		for i in range(20):
			_conflict_sim(0.5, false, 0.5)
			if int(conflict_generation.get("gang0", 1)) >= 2:
				break
		var dng0 := conflict_unit_by_slot("gang0")
		if int(conflict_generation.get("gang0", 1)) != 2 \
				or dng0.is_empty() or bool(dng0.get("dead", false)) \
				or bool(dng0.get("parked", false)):
			fails.append("death_replacement_not_arrived gen=%d state=%s" % [
				int(conflict_generation.get("gang0", 1)),
				str(dng0.get("state", "?")) if not dng0.is_empty() else "none"])
		else:
			var d_entry_d := (dng0["rig"] as Rig).position.distance_to(
				EXIT_POINTS[0])
			if d_entry_d > 3.0:
				fails.append("death_replacement_not_from_exit d=%.1f" % d_entry_d)
			log.append("death_replace hero_d=%.1f corpse_t=%.0f->%.0f entry_d=%.1f active=%d" % [
				hero_corpse_d, corpse_t_before,
				float(dg0.get("corpse_t", 0.0)), d_entry_d,
				conflict_active_units().size()])
		if conflict_active_units().size() > CONFLICT_MAX_ACTIVE:
			fails.append("active_over_cap_after_replace")
		print("CONFLICT_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
			" | ", " | ".join(log))
		get_tree().quit()
		return
	# 1) 玩家全程不参与: 时段外不触发, 22:00 后自行对峙交战打完,
	# 平民避让后恢复, 玩家/中立 NPC/街头敌人不受影响
	_conflict_reset_scene()
	(hero_e["rig"] as Rig).position = Vector3(25.0, 0, -16.0) # 远在东街
	var civ: Dictionary = {}
	for n in npcs:
		if bool(n.get("wander", false)):
			civ = n
			break
	(civ["rig"] as Rig).position = Vector3(-8.0, 0, 9.5)
	(civ["rig"] as Rig).visible = true
	_conflict_sim(15.0) # 20:30 时段外
	if conflict_phase != "idle" or conflict_events != 0:
		fails.append("triggered_outside_window phase=%s" % conflict_phase)
	advance_world_minutes(95.0) # -> 22:05 冲突时段
	_conflict_sim(5.0)
	if conflict_phase not in ["standoff", "fight"]:
		fails.append("not_triggered_in_window phase=%s" % conflict_phase)
	_conflict_sim(12.0)
	if not bool(civ.get("conflict_flee", false)) \
			and (civ["rig"] as Rig).position.distance_to(CONFLICT_ARENA) < 12.0:
		fails.append("civilian_not_fleeing d=%.1f" % (civ["rig"] as Rig).position.distance_to(CONFLICT_ARENA))
	var civ_d := (civ["rig"] as Rig).position.distance_to(CONFLICT_ARENA)
	var hp_sum0 := _conflict_hp_sum()
	_conflict_sim(170.0) # NPC 自行打完 (含撤退/倒地/苏醒)
	if conflict_phase != "idle":
		fails.append("npc_fight_not_finished phase=%s t=%.0f" % [conflict_phase, conflict_t])
	if _conflict_hp_sum() >= hp_sum0:
		fails.append("npc_fight_no_damage hp=%.0f->%.0f" % [hp_sum0, _conflict_hp_sum()])
	if float(hero_e["hp"]) < float(hero_e["maxhp"]):
		fails.append("hero_hurt_without_participation hp=%.0f" % float(hero_e["hp"]))
	var street_aggro := 0
	for e in entities:
		if int(e.get("team", 1)) == 1 and bool(e.get("aggro", false)) \
				and not bool(e.get("parked", false)):
			street_aggro += 1
	if street_aggro > 0:
		fails.append("street_enemies_joined n=%d" % street_aggro)
	if guard_npcs().size() != 2:
		fails.append("story_guards_duplicated n=%d" % guard_npcs().size())
	_conflict_sim(6.0) # 平民恢复作息
	if bool(civ.get("conflict_flee", false)):
		fails.append("civilian_not_resumed")
	if conflict_cooldown_until - conflict_abs_min() < 300.0:
		fails.append("cooldown_too_short %.0f" % (conflict_cooldown_until - conflict_abs_min()))
	log.append("npc_only outcome=%s safety=%d civ_d=%.1f hp=%.0f->%.0f" % [
		conflict_last_outcome, conflict_safety, civ_d, hp_sum0, _conflict_hp_sum()])
	# 2) 玩家介入: 点击帮派成员攻击, 守卫关系+ 帮派敌视, 守卫不打玩家
	_conflict_reset_scene()
	(hero_e["rig"] as Rig).position = Vector3(-5.5, 0, 11.0)
	cam_target = Vector3(-10.0, 0.6, 11.0)
	set_camera(cam_target, cam_ortho)
	advance_world_minutes(95.0)
	_conflict_sim(10.0) # 对峙->交战
	if conflict_phase != "fight":
		fails.append("intervene_no_fight phase=%s" % conflict_phase)
	var gang0 := conflict_unit_by_slot("gang0")
	var sp := cam.unproject_position((gang0["rig"] as Rig).position + Vector3(0, 1.0, 0))
	handle_click(sp)
	if hero_e.get("target", null) != gang0:
		fails.append("intervene_click_not_target target=%s" % str(hero_e.get("target", {}).get("name", "none")) if hero_e.get("target", null) != null else "intervene_click_not_target none")
	var gang_hp0 := float(gang0["hp"])
	_conflict_sim(40.0, true)
	if conflict_hero_side != "guard":
		fails.append("intervene_side=%s" % conflict_hero_side)
	if conflict_guard_rel < 1 or conflict_gang_rel > -1:
		fails.append("intervene_rel guard=%d gang=%d" % [conflict_guard_rel, conflict_gang_rel])
	if not bool(gang0.get("hero_hostile", false)):
		fails.append("gang_not_hostile_after_hit")
	for e2 in conflict_active_units("guard"):
		if bool(e2.get("hero_hostile", false)):
			fails.append("guard_hostile_to_helper")
	log.append("intervene side=%s rel=%d/%d gang_hp=%.0f->%.0f hero_hp=%.0f" % [
		conflict_hero_side, conflict_guard_rel, conflict_gang_rel, gang_hp0,
		float(gang0["hp"]), float(hero_e["hp"])])
	# 2b) P4-C1-FIX 先打帮派再打守卫: side=both, 两边独立敌视不清除
	_conflict_reset_scene()
	(hero_e["rig"] as Rig).position = Vector3(-5.5, 0, 11.0)
	advance_world_minutes(95.0)
	_conflict_sim(10.0)
	if conflict_phase != "fight":
		fails.append("both_no_fight phase=%s" % conflict_phase)
	var bgang := conflict_unit_by_slot("gang0")
	var bguard := conflict_unit_by_slot("patrol0")
	bgang["hp"] = bgang["maxhp"]
	bguard["hp"] = bguard["maxhp"]
	hurt(bgang, 5.0, (hero_e["rig"] as Rig).position, 0.48, hero_e, {})
	if conflict_hero_side != "guard" or conflict_guard_rel != 1 \
			or conflict_gang_rel != -2:
		fails.append("both_first side=%s rel=%d/%d" % [conflict_hero_side,
			conflict_guard_rel, conflict_gang_rel])
	hurt(bguard, 5.0, (hero_e["rig"] as Rig).position, 0.48, hero_e, {})
	if conflict_hero_side != "both":
		fails.append("both_side=%s" % conflict_hero_side)
	for e2 in conflict_active_units():
		if not bool(e2.get("hero_hostile", false)):
			fails.append("both_hostile_cleared %s %s" % [
				str(e2.get("faction", "")), str(e2.get("name", ""))])
	if conflict_guard_rel != -1 or conflict_gang_rel != -1:
		fails.append("both_rel guard=%d gang=%d" % [conflict_guard_rel,
			conflict_gang_rel])
	_conflict_sim(3.0, true)
	for e3 in conflict_active_units():
		if not bool(e3.get("hero_hostile", false)):
			fails.append("both_hostile_lost_in_fight %s" % str(
				e3.get("faction", "")))
	log.append("both_sides side=%s rel=%d/%d all_hostile" % [
		conflict_hero_side, conflict_guard_rel, conflict_gang_rel])
	# 3) 中途离开回来: 点击地面走远, 冲突继续推进不重置, 走回可见结果
	_conflict_reset_scene()
	(hero_e["rig"] as Rig).position = Vector3(-5.5, 0, 11.0)
	advance_world_minutes(95.0)
	_conflict_sim(10.0)
	if conflict_phase != "fight":
		fails.append("leave_no_fight phase=%s" % conflict_phase)
	var hp_before_leave := _conflict_hp_sum()
	cmd_move(Vector3(19.5, 0, 24.8)) # 真实点击地面指令走去东街口
	_conflict_sim(45.0, true)
	var hero_far_d := (hero_e["rig"] as Rig).position.distance_to(CONFLICT_ARENA)
	if hero_far_d < 25.0:
		fails.append("hero_not_left d=%.1f" % hero_far_d)
	if conflict_events != 1:
		fails.append("leave_event_reset events=%d" % conflict_events)
	if conflict_phase == "fight" and _conflict_hp_sum() >= hp_before_leave:
		fails.append("fight_paused_while_away hp=%.0f->%.0f" % [hp_before_leave, _conflict_hp_sum()])
	cmd_move(Vector3(-5.5, 0, 11.0)) # 走回冲突点
	_conflict_sim(60.0, true)
	if conflict_events != 1:
		fails.append("return_event_reset events=%d" % conflict_events)
	log.append("leave_return far_d=%.1f phase=%s outcome=%s hp=%.0f->%.0f" % [
		hero_far_d, conflict_phase, conflict_last_outcome, hp_before_leave,
		_conflict_hp_sum()])
	# 4) NPC 伤亡 + 搜刮 + 存档销毁重载 (第二阶段继续验收替补)
	_conflict_reset_scene()
	(hero_e["rig"] as Rig).position = Vector3(-5.5, 0, 11.0)
	cam_target = Vector3(-10.0, 0.6, 11.0)
	set_camera(cam_target, cam_ortho)
	advance_world_minutes(95.0)
	_conflict_sim(10.0)
	var g0 := conflict_unit_by_slot("gang0")
	g0["hp"] = 18.0 # 已带伤 (此前交战损耗的等价状态), 玩家补刀击倒
	for e3 in conflict_units:
		if e3 != g0:
			e3["hp"] = e3["maxhp"] # 其余人仍能战, 保存时冲突进行中
	var sp2 := cam.unproject_position((g0["rig"] as Rig).position + Vector3(0, 1.0, 0))
	handle_click(sp2)
	for i in range(80):
		_conflict_sim(0.5, true)
		if bool(g0.get("dead", false)):
			break
	if not bool(g0.get("dead", false)) or str(g0.get("down_state", "")) == "":
		_conflict_sim(30.0, true)
	if not bool(g0.get("dead", false)) or str(g0.get("down_state", "")) == "":
		fails.append("casualty_not_downed state=%s hp=%.0f" % [str(g0.get("state", "")), float(g0["hp"])])
	else:
		(hero_e["rig"] as Rig).position = (g0["rig"] as Rig).position + Vector3(1.0, 0, 0)
		var money_before := money
		open_loot_panel(g0)
		loot_take_all()
		close_loot_panel()
		if money <= money_before and item_count("part") < 1:
			fails.append("casualty_loot_empty money=%d->%d" % [money_before, money])
		log.append("casualty down=%s loot_money=%d->%d" % [str(g0["down_state"]),
			money_before, money])
	if conflict_active_units().size() > CONFLICT_MAX_ACTIVE:
		fails.append("active_over_cap_casualty")
	# 5) P4-C1-FIX 介入记号: 命中帮派 +1/-2 后保存, 销毁场景重载
	# 再打同一人关系不得变成 +2/-4 (第二阶段验收)
	_conflict_reset_scene()
	(hero_e["rig"] as Rig).position = Vector3(-5.5, 0, 11.0)
	advance_world_minutes(95.0)
	_conflict_sim(10.0)
	if conflict_phase != "fight":
		fails.append("marker_no_fight phase=%s" % conflict_phase)
	var mgang := conflict_unit_by_slot("gang0")
	mgang["hp"] = mgang["maxhp"]
	hurt(mgang, 5.0, (hero_e["rig"] as Rig).position, 0.48, hero_e, {})
	if conflict_guard_rel != 1 or conflict_gang_rel != -2 \
			or conflict_hero_side != "guard" \
			or not bool(mgang.get("hero_hit_marked", false)):
		fails.append("marker_first rel=%d/%d side=%s marked=%s" % [
			conflict_guard_rel, conflict_gang_rel, conflict_hero_side,
			str(bool(mgang.get("hero_hit_marked", false)))])
	log.append("marker_saved rel=%d/%d side=%s" % [conflict_guard_rel,
		conflict_gang_rel, conflict_hero_side])
	save_game()
	var mf2 := FileAccess.open(CONFLICT_RELOAD_MARKER, FileAccess.WRITE)
	mf2.store_string(JSON.stringify({"fails": fails, "log": log}))
	mf2.close()
	get_tree().reload_current_scene()



## ================= P4-C2 街区传闻与阵营声望 =================
## 真实事件 (偷窃被目击/街区冲突胜负伤亡/玩家介入) 变成 NPC 记忆:
## 只有实际目击者 (距离+遮挡视线) 或接报者当场知情, 没目击没听说
## 的 NPC 不凭空知情; 无人目击的偷窃不产生传闻事件、不结算惩罚。
## 传播者为少量现有路人/店员/守卫/酒吧人物, 碰面 (<=3.5m) 低频
## 交换: 事件满 30 游戏分钟才可传播 (延迟), 同一对 60 游戏分钟只
## 交换一次, 最多传 4 跳; 听闻版本比目击版本模糊 (来源差异)。
## 淡忘: 听闻记忆 2 游戏日过期, 目击/回报记忆 5 游戏日过期。
## 每条消息带事件 ID 去重: 同一 NPC 不重复记、商户听闻偷窃的
## 买价 +5% 只结算一次不叠加、玩家打听只记一次事件栏, 读档不刷。
## 声望复用现有数值 (巡查守卫/帮派关系 -5..5, 街区声望 -10..10):
## 影响对话称呼态度、守卫/帮派近处警告、商铺买价 (声望>=3 熟客
## -5%, 声望差/通缉 +10% 沿用 P4-B, 商户听闻偷窃 +5% 上限 +10%)。
## 玩家在现有对话界面点「打听消息」获知, 不改主线剧本。
const RUMOR_SPREAD_DELAY_MIN := 30.0 # 事件发生后至少30游戏分钟才传播
const RUMOR_PAIR_CD_MIN := 60.0 # 同一对传播者60游戏分钟交换一次
const RUMOR_MEET_R := 3.5 # 碰面距离(m)
const RUMOR_HEARD_EXPIRE_MIN := 2880.0 # 听闻记忆2游戏日淡忘
const RUMOR_SEEN_EXPIRE_MIN := 7200.0 # 目击/回报记忆5游戏日淡忘
const RUMOR_MAX_HOPS := 4 # 最多传4跳, 再远没人当真
const RUMOR_SPREADERS := ["npc:doctor", "npc:bbq", "npc:hong",
	"npc:supply", "npc:liquor", "npc:drinks", "npc:grocery", "npc:ling",
	"npc:guard", "npc:warehouse_guard", "npc:gang",
	"sched:wander0", "sched:wander2", "sched:wander4"]
# P4-C2-FIX 店铺 -> 店主 npc_key: 传闻额外涨价只按该店主本人记忆结算
const RUMOR_SHOP_OWNERS := {"weapon": "npc:weapon", "pawn": "npc:pawn",
	"hotel": "npc:hotel", "bar": "npc:bar", "cyber": "npc:repair",
	"clinic": "npc:doctor", "grocery": "npc:grocery",
	"drinks": "npc:drinks", "bbq": "npc:bbq", "repair": "npc:repair",
	"noodle": "npc:hong", "supply": "npc:supply",
	"liquor": "npc:liquor", "egg": "keeper:egg"}
const RUMOR_MERCHANTS := ["npc:bbq", "npc:hong", "npc:supply",
	"npc:liquor", "npc:drinks", "npc:grocery", "npc:doctor",
	"npc:repair", "npc:weapon", "npc:pawn", "npc:hotel", "npc:bar",
	"keeper:egg"]
var rumor_test := false
var rumor_events := {} # eid -> {kind,at_min,witness_text,heard_text,...}
var rumor_mem := {} # npc_key -> {eid -> {source,from,learn_min,hops}}
var rumor_settled := {} # "eid|店主key" -> true 该店主传闻涨价已结算(只一次)
var rumor_player_known := {} # eid -> true 玩家已打听获知(事件栏只记一次)
var rumor_pending := [] # {eid,to,at} 阵营回报延迟送达 (守卫/帮派手下回报)
var rumor_pair_cd := {} # "keyA|keyB" -> 下次可交换的绝对游戏分钟
var rumor_seq := 0
var rumor_tick := 0.0
var rumor_warn_cd := 0.0
const RUMOR_RELOAD_MARKER := "user://ye_shi_rumor_reload.json"

func rumor_abs_min() -> float:
	return conflict_abs_min()

func rumor_is_spreader(key: String) -> bool:
	return key in RUMOR_SPREADERS

func rumor_new_event(kind: String, witness_text: String,
		heard_text: String, extra := {}) -> String:
	rumor_seq += 1
	var eid := "%s:%d" % [kind, rumor_seq]
	var ev := {"kind": kind, "at_min": rumor_abs_min(),
		"witness_text": witness_text, "heard_text": heard_text}
	for k in extra.keys():
		ev[k] = extra[k]
	rumor_events[eid] = ev
	save_dirty = true
	return eid

func rumor_knows(key: String, eid: String) -> bool:
	return (rumor_mem.get(key, {}) as Dictionary).has(eid)

func rumor_mem_of(key: String) -> Dictionary:
	return rumor_mem.get(key, {})

# 学到一条传闻: 事件ID去重, 已知不重复记不重复结算
func rumor_learn(key: String, eid: String, source: String,
		from_name := "", hops := 0) -> bool:
	if key == "" or not rumor_events.has(eid) or rumor_knows(key, eid):
		return false
	if not rumor_mem.has(key):
		rumor_mem[key] = {}
	rumor_mem[key][eid] = {"source": source, "from": from_name,
		"learn_min": rumor_abs_min(), "hops": hops}
	# P4-C2-FIX 店主首次听闻/目击偷窃: 只该店涨价+5%, 按店主独立
	# 结算一次 (事件ID+店主账本防刷; 旧档 eid 账本保留兼容)
	var ev: Dictionary = rumor_events[eid]
	var settle_key := eid + "|" + key
	if str(ev.get("kind", "")) == "theft" and key in RUMOR_MERCHANTS \
			and not rumor_settled.has(settle_key):
		rumor_settled[settle_key] = true
		rumor_settled[eid] = true
		var owner_n := npc_by_key(key)
		var owner_name := npc_display_name(owner_n) \
			if not owner_n.is_empty() else key
		add_event("npc", "%s听闻偷窃传闻，对你防备起来（本店买价+5%%）"
			% owner_name, "rumor_settle:" + settle_key)
	save_dirty = true
	return true

# 实际目击扫描: 距离 + 建筑遮挡视线 (冲突动静大, 不要求朝向)
func rumor_witness_scan(pos: Vector3, radius: float) -> Array:
	var out: Array = []
	for n in npcs:
		var rig: Rig = n["rig"]
		if not rig.visible:
			continue
		if rig.position.distance_to(pos) > radius:
			continue
		if not crime_los_clear(rig.position + Vector3(0, 1.4, 0),
				pos + Vector3(0, 1.2, 0)):
			continue
		out.append(n)
	return out

# 偷窃被目击才产生传闻; 无人目击 register_theft 根本不调用这里
func rumor_on_theft(c: Dictionary, witness: Dictionary, value: int) -> String:
	var owner := str(c.get("owner", "商户"))
	var eid := rumor_new_event("theft",
		"有人在%s货箱前偷走了财物（价值约€%d），目击者当场喊了出来" % [owner, value],
		"听说%s那边丢了东西，好像是被人顺走的，丢多少说法不一" % owner,
		{"owner": owner})
	rumor_learn(npc_key(witness), eid, "witnessed")
	return eid

# 守卫接报: 实际报告送达才知情 (举报途中不凭空知情)
func rumor_on_guard_report(guard: Dictionary) -> void:
	var eid := str(crime_incident.get("rumor_eid", ""))
	if eid != "":
		rumor_learn(npc_key(guard), eid, "report",
			str(crime_incident.get("witness", "")))

# 玩家介入冲突: 被击实体真实位置近处目击者记住, 受助方头目延迟回报
func rumor_on_hero_hit(faction: String, victim_pos: Vector3) -> void:
	var victim_name := "巡查守卫" if faction == "guard" else "帮派成员"
	var eid := rumor_new_event("hero_hit",
		"南街冲突里，那个带刀的外来者出手打了%s" % victim_name,
		"听说南街打架时有人插手，帮的哪边说法不一",
		{"faction": faction})
	for n in rumor_witness_scan(victim_pos, 18.0):
		rumor_learn(npc_key(n), eid, "witnessed")
	var leader := "npc:gang" if faction == "guard" else "npc:guard"
	rumor_pending.append({"eid": eid, "to": leader,
		"at": rumor_abs_min() + 90.0})

# 冲突结束: 胜负+伤亡成传闻, 只记交战期间实际目击者, 头目延迟回报
func rumor_on_conflict_end(outcome: String, witness_keys: Array = []) -> void:
	var down_n := 0
	var dead_n := 0
	for e in conflict_units:
		if bool(e.get("dead", false)):
			if str(e.get("down_state", "")) == "dead":
				dead_n += 1
			else:
				down_n += 1
	var outcome_text := "巡查守卫占了上风" if outcome == "guard_win" \
		else ("帮派占了上风" if outcome == "gang_win" else "双方停手散开")
	var casualty := ""
	if dead_n > 0 or down_n > 0:
		casualty = "，有人倒地不起（倒地%d，死亡%d）" % [down_n, dead_n]
	var side_text := ""
	if conflict_hero_side == "guard":
		side_text = "，带刀的外来者帮了守卫"
	elif conflict_hero_side == "gang":
		side_text = "，带刀的外来者帮了帮派"
	elif conflict_hero_side == "both":
		side_text = "，带刀的外来者两边都打了"
	var eid := rumor_new_event("conflict",
		"南街西段巡查守卫和帮派打了一场，%s%s%s" % [outcome_text, casualty, side_text],
		"听说南街又打起来了，谁赢谁输、伤了几个说法不一",
		{"outcome": outcome, "hero_side": conflict_hero_side})
	for wk in witness_keys:
		if npc_by_key(str(wk)).is_empty():
			continue
		rumor_learn(str(wk), eid, "witnessed")
	rumor_pending.append({"eid": eid, "to": "npc:guard",
		"at": rumor_abs_min() + 120.0})
	rumor_pending.append({"eid": eid, "to": "npc:gang",
		"at": rumor_abs_min() + 180.0})

func rumor_owner_knows_theft(owner_key: String) -> bool:
	if owner_key == "":
		return false
	for eid in rumor_mem_of(owner_key).keys():
		if str((rumor_events.get(eid, {}) as Dictionary)
				.get("kind", "")) == "theft":
			return true
	return false

func rumor_shop_owner_key(shop_id: String) -> String:
	return str(RUMOR_SHOP_OWNERS.get(shop_id, ""))

# 商铺买价倍率: 公开声望/通缉照旧全街区; 传闻额外+5%只按本店
# 店主本人记忆 (不知情店铺原价, 店主淡忘后自动取消, 上限+10%)
func rumor_price_mult(shop_id := "") -> float:
	var mult := 1.0
	if crime_shop_surcharge():
		mult = 1.10
	elif crime_rep >= 3:
		mult = 0.95
	if shop_id != "" and rumor_owner_knows_theft(
			rumor_shop_owner_key(shop_id)):
		mult = minf(1.10, mult * 1.05)
	return mult

func rumor_price_note(shop_id := "") -> String:
	var notes: Array = []
	if crime_shop_surcharge():
		notes.append("声望差/通缉，买价+10%")
	elif crime_rep >= 3:
		notes.append("声望好，熟客买价-5%")
	if shop_id != "" and rumor_owner_knows_theft(
			rumor_shop_owner_key(shop_id)):
		notes.append("店主听闻偷窃传闻，本店买价+5%")
	return " · " + " · ".join(notes) if not notes.is_empty() else ""

# 对话称呼态度: 复用阵营关系/声望 + 本人是否听闻偷窃
func rumor_attitude_tag(trigger: String) -> String:
	if trigger in ["npc:guard", "npc:warehouse_guard"]:
		if crime_guard_informed() and rumor_knows(trigger,
				str(crime_incident.get("rumor_eid", ""))):
			return "（盯着你）"
		if conflict_guard_rel >= 2:
			return "（认可你）"
		if conflict_guard_rel <= -3:
			return "（对你戒备）"
	elif trigger == "npc:gang":
		if conflict_gang_rel >= 2:
			return "（把你当自己人）"
		if conflict_gang_rel <= -3:
			return "（对你敌视）"
	elif trigger in RUMOR_MERCHANTS:
		for eid in rumor_mem_of(trigger).keys():
			if str((rumor_events.get(eid, {}) as Dictionary)
					.get("kind", "")) == "theft":
				return "（防着你）"
		if crime_rep >= 3:
			return "（熟客）"
		if crime_rep <= -3:
			return "（不欢迎你）"
	return ""

func rumor_flavor_prefix(trigger: String) -> String:
	match trigger:
		"npc:doctor": return "诊所里人来人往，听到的版本是这样——"
		"npc:bbq", "npc:hong", "npc:supply", "npc:liquor", \
				"npc:drinks", "npc:grocery":
			return "摊子前消息最灵通，我跟你说——"
		"npc:guard", "npc:warehouse_guard":
			return "巡查记录和街面消息对得上——"
		"npc:gang": return "西街口的事瞒不过我——"
		"npc:ling": return "酒吧里这几天都在传——"
	return "最近街上都在说——"

# 玩家打听: 现有对话界面追加职业短对白, 来源差异明说, 事件栏只记一次
func rumor_talk_lines(trigger: String) -> Array:
	var lines: Array = []
	var mem := rumor_mem_of(trigger)
	if mem.is_empty():
		lines.append("最近没什么新鲜事，街上还算太平。")
		return lines
	lines.append(rumor_flavor_prefix(trigger))
	var eids := mem.keys()
	eids.sort_custom(func(a: String, b: String) -> bool:
		return float((rumor_events.get(a, {}) as Dictionary)
			.get("at_min", 0.0)) > float((rumor_events.get(b, {})
			as Dictionary).get("at_min", 0.0)))
	for eid in eids.slice(0, 3):
		var ev: Dictionary = rumor_events.get(eid, {})
		var m: Dictionary = mem[eid]
		var src := str(m.get("source", "heard"))
		var body := str(ev.get("heard_text", "")) if src == "heard" \
			else str(ev.get("witness_text", ""))
		var lead := "我亲眼看见：" if src == "witnessed" \
			else ("回报里写着：" if src == "report" \
			else "听%s说的：" % str(m.get("from", "街上的人")))
		lines.append(lead + body)
		if not rumor_player_known.has(eid):
			rumor_player_known[eid] = true
			add_event("npc", "听闻街区传闻：" + body, "rumor_known:" + eid)
			save_dirty = true
	return lines

func update_rumor(delta: float) -> void:
	rumor_warn_cd = maxf(0.0, rumor_warn_cd - delta)
	rumor_tick -= delta
	if rumor_tick > 0.0:
		return
	rumor_tick = 2.0 # 低频: 传播/淡忘/回报2秒评估一次
	var now := rumor_abs_min()
	# 阵营回报延迟送达
	var kept_pending: Array = []
	for p in rumor_pending:
		if now >= float(p.get("at", 0.0)):
			rumor_learn(str(p.get("to", "")), str(p.get("eid", "")),
				"report", "手下")
		else:
			kept_pending.append(p)
	rumor_pending = kept_pending
	# 淡忘过期: 听闻2游戏日, 目击/回报5游戏日
	for key in rumor_mem.keys():
		var mem: Dictionary = rumor_mem[key]
		for eid in mem.keys():
			var m: Dictionary = mem[eid]
			var limit := RUMOR_HEARD_EXPIRE_MIN \
				if str(m.get("source", "")) == "heard" \
				else RUMOR_SEEN_EXPIRE_MIN
			if now - float(m.get("learn_min", now)) > limit:
				mem.erase(eid)
		if mem.is_empty():
			rumor_mem.erase(key)
	for eid in rumor_events.keys():
		var ev: Dictionary = rumor_events[eid]
		if now - float(ev.get("at_min", now)) > RUMOR_SEEN_EXPIRE_MIN:
			var known := false
			for key in rumor_mem.keys():
				if rumor_knows(key, eid):
					known = true
					break
			if not known:
				rumor_events.erase(eid)
				rumor_settled.erase(eid)
				rumor_player_known.erase(eid)
	# 碰面传播: 传播者相遇<=3.5m, 事件满30分钟, 同对60分钟一次,
	# 每方向最多传1条最新未知, 最多4跳
	var spreaders: Array = []
	for key in RUMOR_SPREADERS:
		var n := npc_by_key(key)
		if not n.is_empty() and (n["rig"] as Rig).visible:
			spreaders.append([key, n])
	for i in range(spreaders.size()):
		for j in range(i + 1, spreaders.size()):
			var ka := str(spreaders[i][0])
			var kb := str(spreaders[j][0])
			var na: Dictionary = spreaders[i][1]
			var nb: Dictionary = spreaders[j][1]
			if (na["rig"] as Rig).position.distance_to(
					(nb["rig"] as Rig).position) > RUMOR_MEET_R:
				continue
			var pair_key := ka + "|" + kb
			if now < float(rumor_pair_cd.get(pair_key, -1.0)):
				continue
			var exchanged := false
			for dir_pair in [[ka, na, kb], [kb, nb, ka]]:
				var from_key := str(dir_pair[0])
				var to_key := str(dir_pair[2])
				var best_eid := ""
				var best_at := -1.0
				for eid in rumor_mem_of(from_key).keys():
					if rumor_knows(to_key, eid):
						continue
					var ev2: Dictionary = rumor_events.get(eid, {})
					var ev_age := now - float(ev2.get("at_min", now))
					if ev_age < RUMOR_SPREAD_DELAY_MIN:
						continue # 延迟: 刚发生的事还没传开
					if ev_age > RUMOR_HEARD_EXPIRE_MIN:
						continue # 过期旧闻不再传播, 淡忘后不会被重新传回
					var hops := int((rumor_mem_of(from_key)[eid]
						as Dictionary).get("hops", 0))
					if hops >= RUMOR_MAX_HOPS:
						continue
					if float(ev2.get("at_min", 0.0)) > best_at:
						best_at = float(ev2.get("at_min", 0.0))
						best_eid = eid
				if best_eid != "":
					var hops2 := int((rumor_mem_of(from_key)[best_eid]
						as Dictionary).get("hops", 0))
					if rumor_learn(to_key, best_eid, "heard",
							npc_display_name(dir_pair[1]), hops2 + 1):
						exchanged = true
			if exchanged:
				rumor_pair_cd[pair_key] = now + RUMOR_PAIR_CD_MIN
	rumor_warning_check()

# 关系极差/通缉知情时守卫与帮派近处警告 (不直接攻击, 沿用现有敌视规则)
func rumor_warning_check() -> String:
	if rumor_warn_cd > 0.0 or hero_e.is_empty() or dlg_open:
		return ""
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	for key in ["npc:guard", "npc:warehouse_guard"]:
		var g := npc_by_key(key)
		if g.is_empty() or not (g["rig"] as Rig).visible:
			continue
		if hp.distance_to((g["rig"] as Rig).position) > 6.0:
			continue
		if conflict_guard_rel <= -3 or (crime_guard_informed()
				and rumor_knows(key,
				str(crime_incident.get("rumor_eid", "")))):
			spawn_float(g, "盯上你了", Color(1.0, 0.62, 0.45))
			rumor_warn_cd = 30.0
			return "guard_warn"
	var gang_n := npc_by_key("npc:gang")
	if not gang_n.is_empty() and (gang_n["rig"] as Rig).visible \
			and conflict_gang_rel <= -3 \
			and hp.distance_to((gang_n["rig"] as Rig).position) <= 6.0:
		spawn_float(gang_n, "滚远点，别惹事", Color(1.0, 0.55, 0.40))
		rumor_warn_cd = 30.0
		return "gang_warn"
	return ""

func rumor_save() -> Dictionary:
	return {"seq": rumor_seq, "events": rumor_events.duplicate(true),
		"mem": rumor_mem.duplicate(true),
		"settled": rumor_settled.duplicate(true),
		"player_known": rumor_player_known.duplicate(true),
		"pending": rumor_pending.duplicate(true),
		"pair_cd": rumor_pair_cd.duplicate(true)}

func rumor_load(data: Variant) -> void:
	if not (data is Dictionary) or (data as Dictionary).is_empty():
		return
	rumor_seq = maxi(0, int(data.get("seq", 0)))
	rumor_events = (data.get("events", {}) as Dictionary).duplicate(true)
	rumor_mem = (data.get("mem", {}) as Dictionary).duplicate(true)
	rumor_settled = (data.get("settled", {}) as Dictionary).duplicate(true)
	rumor_player_known = (data.get("player_known", {})
		as Dictionary).duplicate(true)
	rumor_pending = (data.get("pending", []) as Array).duplicate(true)
	rumor_pair_cd = (data.get("pair_cd", {}) as Dictionary).duplicate(true)

func reset_rumor() -> void:
	rumor_events = {}
	rumor_mem = {}
	rumor_settled = {}
	rumor_player_known = {}
	rumor_pending = []
	rumor_pair_cd = {}
	rumor_seq = 0
	rumor_tick = 0.0
	rumor_warn_cd = 0.0

# ---- P4-C2 验收: 目击/听闻/无人目击/阵营态度/读档不刷/过期 ----
func _rumor_tick() -> void:
	rumor_tick = 0.0
	update_rumor(2.1)

func rumor_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	var log: Array = []
	# 第二阶段: 存档销毁重载后记忆/结算保留, 不重复结算, 传闻过期
	if FileAccess.file_exists(RUMOR_RELOAD_MARKER):
		var mf := FileAccess.open(RUMOR_RELOAD_MARKER, FileAccess.READ)
		var exp: Dictionary = JSON.parse_string(mf.get_as_text())
		mf.close()
		DirAccess.remove_absolute(
			ProjectSettings.globalize_path(RUMOR_RELOAD_MARKER))
		fails = exp.get("fails", [])
		log = exp.get("log", [])
		var eid := str(exp.get("eid_theft", ""))
		if not rumor_knows("npc:doctor", eid):
			fails.append("reload_doctor_forgot")
		if not rumor_knows("npc:hong", eid):
			fails.append("reload_hong_forgot")
		if str((rumor_mem_of("npc:hong").get(eid, {}) as Dictionary)
				.get("source", "")) != "heard":
			fails.append("reload_hong_source")
		if not rumor_settled.has(eid + "|npc:hong") \
				or not rumor_settled.has(eid + "|npc:doctor") \
				or not rumor_player_known.has(eid):
			fails.append("reload_ledger_lost settled=%s known=%s" % [
				str(rumor_settled.has(eid + "|npc:hong")),
				str(rumor_player_known.has(eid))])
		# P4-C2-FIX 存档后独立商户价保留: 面馆/诊所+5%, 武器店原价
		if absf(rumor_price_mult("noodle") - 1.05) > 0.001 \
				or absf(rumor_price_mult("clinic") - 1.05) > 0.001 \
				or rumor_price_mult("weapon") != 1.0 \
				or rumor_price_mult("grocery") != 1.0:
			fails.append("reload_shop_price noodle=%.3f clinic=%.3f weapon=%.3f grocery=%.3f" % [
				rumor_price_mult("noodle"), rumor_price_mult("clinic"),
				rumor_price_mult("weapon"), rumor_price_mult("grocery")])
		# 读档后重复学习/重复打听不重复结算不重复记事件栏
		var mult0 := rumor_price_mult("noodle")
		if rumor_learn("npc:hong", eid, "heard", "诊所医生", 1):
			fails.append("reload_relearn_not_deduped")
		var known_events := 0
		for e in events:
			if str(e.get("key", "")) == "rumor_known:" + eid:
				known_events += 1
		(hero_e["rig"] as Rig).position = Vector3(4.4, 0, -1.6)
		open_dialogue("npc:doctor")
		if dlg_open:
			rumor_talk_pressed()
			close_dialogue()
		var known_events2 := 0
		for e in events:
			if str(e.get("key", "")) == "rumor_known:" + eid:
				known_events2 += 1
		if known_events2 != known_events \
				or rumor_price_mult("noodle") != mult0 \
				or rumor_price_mult("weapon") != 1.0:
			fails.append("reload_retalk_farmed events %d->%d mult %.3f->%.3f weapon=%.3f"
				% [known_events, known_events2, mult0,
				rumor_price_mult("noodle"), rumor_price_mult("weapon")])
		log.append("reload_ok noodle_mult=%.2f weapon_mult=1.00 known_events=%d" % [mult0,
			known_events])
		# 过期: 听闻2游戏日先淡忘, 目击5游戏日后淡忘
		var at_min := float((rumor_events.get(eid, {}) as Dictionary)
			.get("at_min", rumor_abs_min()))
		var hong_learn := float((rumor_mem_of("npc:hong").get(eid, {})
			as Dictionary).get("learn_min", at_min))
		advance_world_minutes(maxf(0.0,
			hong_learn + RUMOR_HEARD_EXPIRE_MIN + 1.0 - rumor_abs_min()))
		_rumor_tick()
		if rumor_knows("npc:hong", eid):
			fails.append("heard_not_expired")
		# 淡忘后该店传闻加价取消; 医生目击未过期诊所仍+5%
		if rumor_price_mult("noodle") != 1.0 \
				or absf(rumor_price_mult("clinic") - 1.05) > 0.001:
			fails.append("expire_price_not_cancelled noodle=%.3f clinic=%.3f" % [
				rumor_price_mult("noodle"), rumor_price_mult("clinic")])
		if not rumor_knows("npc:doctor", eid):
			fails.append("witnessed_expired_too_early")
		advance_world_minutes(maxf(0.0,
			at_min + RUMOR_SEEN_EXPIRE_MIN + 1.0 - rumor_abs_min()))
		_rumor_tick()
		if rumor_knows("npc:doctor", eid):
			fails.append("witnessed_not_expired")
		if rumor_price_mult("clinic") != 1.0:
			fails.append("witnessed_expire_price clinic=%.3f"
				% rumor_price_mult("clinic"))
		log.append("expire_ok heard2d_noodle_price_cancelled witnessed5d_clinic_cancelled")
		print("RUMOR_TEST ", "PASS" if fails.is_empty() \
			else "FAIL " + ",".join(fails), " | ", " | ".join(log))
		get_tree().quit()
		return
	# 1) 无人目击: 不产生传闻, 没人知情, 不结算涨价
	_crime_reset_scene()
	reset_conflict()
	reset_rumor()
	var clinic_c := container_by_id("clinic_crate")
	(hero_e["rig"] as Rig).position = Vector3(4.3, 0, -2.8)
	cam_target = Vector3(4.3, 0.6, -3.4)
	set_camera(cam_target, cam_ortho)
	for n in npcs:
		(n["rig"] as Rig).position = Vector3(-30.0, 0, -20.0)
	if not _crime_click_container(clinic_c):
		fails.append("unwitnessed_panel_not_open")
	container_take_all()
	close_crime_panel()
	if not rumor_events.is_empty() or not rumor_mem.is_empty():
		fails.append("unwitnessed_rumor_created events=%s" % str(rumor_events))
	if crime_rep != 0 or rumor_price_mult("noodle") != 1.0 \
			or rumor_price_mult("weapon") != 1.0:
		fails.append("unwitnessed_settled rep=%d noodle=%.2f weapon=%.2f" % [
			crime_rep, rumor_price_mult("noodle"),
			rumor_price_mult("weapon")])
	log.append("unwitnessed_no_rumor_ok")
	# 2) 亲眼目击: 医生目击记传闻, 远处商户/守卫尚不知情
	_crime_reset_scene()
	reset_conflict()
	reset_rumor()
	var doctor := npc_by_key("npc:doctor")
	(hero_e["rig"] as Rig).position = Vector3(4.3, 0, -2.8)
	cam_target = Vector3(4.3, 0.6, -3.4)
	set_camera(cam_target, cam_ortho)
	(doctor["rig"] as Rig).position = Vector3(4.4, 0, -3.1)
	(doctor["rig"] as Rig).rotation.y = atan2(4.3 - 4.4, -2.8 + 3.1)
	for n in npcs:
		if n != doctor:
			(n["rig"] as Rig).position = Vector3(-30.0, 0, -20.0)
	if not _crime_click_container(clinic_c):
		fails.append("witness_panel_not_open")
	container_take_all()
	close_crime_panel()
	var eid_theft := str(crime_incident.get("rumor_eid", ""))
	if eid_theft == "" or not rumor_knows("npc:doctor", eid_theft):
		fails.append("witness_no_memory eid=%s" % eid_theft)
	if str((rumor_mem_of("npc:doctor").get(eid_theft, {}) as Dictionary)
			.get("source", "")) != "witnessed":
		fails.append("witness_source_wrong")
	if rumor_knows("npc:hong", eid_theft) \
			or rumor_knows("npc:guard", eid_theft):
		fails.append("witness_leaked_to_far_npc")
	# P4-C2-FIX 医生目击只涨诊所本店; 面馆/武器店不知情保持原价
	if absf(rumor_price_mult("clinic") - 1.05) > 0.001 \
			or rumor_price_mult("noodle") != 1.0 \
			or rumor_price_mult("weapon") != 1.0:
		fails.append("witness_shop_price clinic=%.3f noodle=%.3f weapon=%.3f" % [
			rumor_price_mult("clinic"), rumor_price_mult("noodle"),
			rumor_price_mult("weapon")])
	# 界面报价与实际扣款一致: 诊所绷带€20->€21, 武器店直刃仍€120
	money = 100
	var bandage_n0 := item_count("bandage")
	open_shop("clinic")
	var clinic_quote := int(shop_rows[0]["cost"]) if not shop_rows.is_empty() else -1
	if clinic_quote != 21 or not shop_body.text.contains("本店买价+5%"):
		fails.append("clinic_quote=%d body=%s" % [clinic_quote, shop_body.text])
	shop_action(0)
	if money != 100 - clinic_quote or item_count("bandage") != bandage_n0 + 1:
		fails.append("clinic_deduction money=%d quote=%d bandage %d->%d" % [
			money, clinic_quote, bandage_n0, item_count("bandage")])
	close_shop()
	var weapon_rows := build_shop_rows("weapon")
	if weapon_rows.is_empty() or int(weapon_rows[0]["cost"]) != 120:
		fails.append("weapon_quote_not_original=%s" % str(weapon_rows))
	# 玩家交谈获知: 现有对话界面打听消息, 目击版本带确切归属
	(hero_e["rig"] as Rig).position = Vector3(4.4, 0, -1.6)
	open_dialogue("npc:doctor")
	if not dlg_open or dlg_rumor_btn == null or not dlg_rumor_btn.visible:
		fails.append("rumor_btn_not_visible open=%s" % str(dlg_open))
	var talk_lines := rumor_talk_lines("npc:doctor")
	var talk_text := "\n".join(talk_lines)
	if not talk_text.contains("亲眼看见") or not talk_text.contains("夜诊所"):
		fails.append("talk_witness_text=" + talk_text)
	if not rumor_player_known.has(eid_theft):
		fails.append("talk_player_not_known")
	close_dialogue()
	log.append("witnessed_talk_ok eid=%s" % eid_theft)
	# 3) 间接听闻: 延迟30分钟后商户与医生碰面才传开, 来源差异+结算一次
	var hong := npc_by_key("npc:hong")
	(hong["rig"] as Rig).position = (doctor["rig"] as Rig).position \
		+ Vector3(1.5, 0, 0.5)
	_rumor_tick() # 事件未满30游戏分钟: 碰面也不传 (延迟)
	if rumor_knows("npc:hong", eid_theft):
		fails.append("spread_without_delay")
	advance_world_minutes(RUMOR_SPREAD_DELAY_MIN + 1.0)
	(hong["rig"] as Rig).position = (doctor["rig"] as Rig).position \
		+ Vector3(1.5, 0, 0.5)
	_rumor_tick()
	if not rumor_knows("npc:hong", eid_theft):
		fails.append("heard_not_spread")
	var hong_mem: Dictionary = rumor_mem_of("npc:hong").get(eid_theft, {})
	if str(hong_mem.get("source", "")) != "heard" \
			or str(hong_mem.get("from", "")) != "诊所医生" \
			or int(hong_mem.get("hops", 0)) != 1:
		fails.append("heard_source_wrong mem=%s" % str(hong_mem))
	var heard_lines := "\n".join(rumor_talk_lines("npc:hong"))
	if not heard_lines.contains("听诊所医生说的") \
			or not heard_lines.contains("说法不一"):
		fails.append("heard_text_not_vague=" + heard_lines)
	# 面馆老板听闻只涨面馆; 不知情武器店/杂货摊保持原价
	if not rumor_settled.has(eid_theft + "|npc:hong") \
			or absf(rumor_price_mult("noodle") - 1.05) > 0.001 \
			or rumor_price_mult("weapon") != 1.0 \
			or rumor_price_mult("grocery") != 1.0:
		fails.append("merchant_settle noodle=%.3f weapon=%.3f grocery=%.3f settled=%s" % [
			rumor_price_mult("noodle"), rumor_price_mult("weapon"),
			rumor_price_mult("grocery"),
			str(rumor_settled.has(eid_theft + "|npc:hong"))])
	if rumor_knows("npc:guard", eid_theft):
		fails.append("guard_knew_without_report")
	# 同对冷却内再碰面不重复传不重复结算
	advance_world_minutes(RUMOR_PAIR_CD_MIN + 1.0)
	(hong["rig"] as Rig).position = (doctor["rig"] as Rig).position \
		+ Vector3(1.5, 0, 0.5)
	_rumor_tick()
	if absf(rumor_price_mult("noodle") - 1.05) > 0.001 \
			or rumor_price_mult("weapon") != 1.0:
		fails.append("spread_farmed noodle=%.3f weapon=%.3f" % [
			rumor_price_mult("noodle"), rumor_price_mult("weapon")])
	log.append("heard_spread_ok noodle_mult=1.05 weapon_mult=1.00 hops=1")
	# 4) 冲突+介入传闻: 目击者记, 头目延迟回报才知情
	# 守卫/地头蛇回各自岗位, 避免与远处NPC堆叠碰面提前传开
	(npc_by_key("npc:guard")["rig"] as Rig).position = Vector3(15.5, 0, 19.5)
	(npc_by_key("npc:gang")["rig"] as Rig).position = Vector3(-34.0, 0, 24.0)
	var wander0 := npc_by_key("sched:wander0")
	(wander0["rig"] as Rig).position = CONFLICT_ARENA + Vector3(6.0, 0, 4.0)
	(wander0["rig"] as Rig).visible = true
	var wander2 := npc_by_key("sched:wander2")
	(wander2["rig"] as Rig).position = Vector3(-30.0, 0, -20.0)
	(wander2["rig"] as Rig).visible = true
	conflict_phase = "fight"
	conflict_events = 1
	conflict_witness_keys = {}
	var gang1 := conflict_unit_by_slot("gang1")
	(gang1["rig"] as Rig).position = CONFLICT_ARENA + Vector3(2.0, 0, 0.0)
	conflict_on_hero_hit(gang1) # 真实介入结算: 帮派-2 守卫+1
	var eid_hit := ""
	for eid2 in rumor_events.keys():
		if str((rumor_events[eid2] as Dictionary).get("kind", "")) \
				== "hero_hit":
			eid_hit = eid2
	if eid_hit == "" or not rumor_knows("sched:wander0", eid_hit):
		fails.append("hero_hit_no_witness_memory eid=%s" % eid_hit)
	if rumor_knows("npc:guard", eid_hit):
		fails.append("hero_hit_guard_knew_instantly")
	# 交战期间决策 tick 记录实际目击者; 结束后才路过的 wander2 不记
	conflict_tick = 0.0
	update_conflict(0.1)
	if not conflict_witness_keys.has("sched:wander0"):
		fails.append("conflict_witness_not_recorded_during_fight keys=%s"
			% str(conflict_witness_keys.keys()))
	var gang0 := conflict_unit_by_slot("gang0")
	gang0["bleed"] = false
	kill_entity(gang0, (gang0["rig"] as Rig).position
		+ Vector3(0.5, 0, 0.5), hero_e, {"overkill": 999.0})
	(wander2["rig"] as Rig).position = CONFLICT_ARENA + Vector3(3.0, 0, 3.0)
	conflict_end("guard_win")
	var eid_conflict := ""
	for eid3 in rumor_events.keys():
		if str((rumor_events[eid3] as Dictionary).get("kind", "")) \
				== "conflict":
			eid_conflict = eid3
	if eid_conflict == "" \
			or not rumor_knows("sched:wander0", eid_conflict):
		fails.append("conflict_no_witness_memory eid=%s" % eid_conflict)
	if rumor_knows("sched:wander2", eid_conflict):
		fails.append("conflict_late_passerby_became_witness")
	var conflict_text := str((rumor_events.get(eid_conflict, {})
		as Dictionary).get("witness_text", ""))
	if not conflict_text.contains("死亡1") \
			or not conflict_text.contains("帮了守卫"):
		fails.append("conflict_text=" + conflict_text)
	if rumor_knows("npc:guard", eid_conflict) \
			or rumor_knows("npc:gang", eid_conflict):
		fails.append("conflict_leaders_knew_instantly")
	advance_world_minutes(121.0)
	_rumor_tick()
	if not rumor_knows("npc:guard", eid_conflict) \
			or str((rumor_mem_of("npc:guard").get(eid_conflict, {})
			as Dictionary).get("source", "")) != "report":
		fails.append("guard_report_not_delivered")
	if rumor_knows("npc:gang", eid_conflict):
		fails.append("gang_report_too_early")
	advance_world_minutes(61.0)
	_rumor_tick()
	if not rumor_knows("npc:gang", eid_conflict):
		fails.append("gang_report_not_delivered")
	log.append("conflict_rumor_ok near_witness_recorded late_passerby_not_witness guard_report120 gang_report180")
	# 5) 不同阵营态度: 称呼/警告/交易优惠加价复用现有关系声望
	conflict_guard_rel = 3
	conflict_gang_rel = -3
	crime_rep = 3
	if rumor_attitude_tag("npc:guard") != "（认可你）" \
			or rumor_attitude_tag("npc:gang") != "（对你敌视）" \
			or rumor_attitude_tag("npc:hong") != "（防着你）":
		fails.append("attitude_tags guard=%s gang=%s hong=%s" % [
			rumor_attitude_tag("npc:guard"),
			rumor_attitude_tag("npc:gang"),
			rumor_attitude_tag("npc:hong")])
	# 公开熟客-5% 全店; 传闻+5%只叠加面馆本店, 武器店只享熟客价
	if absf(rumor_price_mult("noodle") - 0.95 * 1.05) > 0.001 \
			or absf(rumor_price_mult("weapon") - 0.95) > 0.001:
		fails.append("discount noodle=%.3f weapon=%.3f" % [
			rumor_price_mult("noodle"), rumor_price_mult("weapon")])
	crime_rep = -3
	if absf(rumor_price_mult("noodle") - 1.10) > 0.001 \
			or absf(rumor_price_mult("weapon") - 1.10) > 0.001:
		fails.append("surcharge_cap noodle=%.3f weapon=%.3f" % [
			rumor_price_mult("noodle"), rumor_price_mult("weapon")])
	var guard_n := npc_by_key("npc:guard")
	(guard_n["rig"] as Rig).position = Vector3(15.5, 0, 19.5)
	(guard_n["rig"] as Rig).visible = true
	(hero_e["rig"] as Rig).position = Vector3(15.5, 0, 16.5)
	rumor_warn_cd = 0.0
	if rumor_warning_check() != "":
		fails.append("guard_warned_despite_good_rel")
	conflict_guard_rel = -3
	rumor_warn_cd = 0.0
	if rumor_warning_check() != "guard_warn":
		fails.append("guard_no_warning_bad_rel")
	var gang_n := npc_by_key("npc:gang")
	(gang_n["rig"] as Rig).position = Vector3(-17.0, 0, 22.0)
	(gang_n["rig"] as Rig).visible = true
	(hero_e["rig"] as Rig).position = Vector3(-17.0, 0, 19.5)
	rumor_warn_cd = 0.0
	if rumor_warning_check() != "gang_warn":
		fails.append("gang_no_warning_bad_rel")
	log.append("attitude_ok discount_surcharge_warn")
	# P4-C2-FIX 42米外攻击: 固定冲突点旁的人不误记, 被击实体近处才目击
	reset_conflict()
	var far_gang := conflict_unit_by_slot("gang1")
	(far_gang["rig"] as Rig).position = CONFLICT_ARENA + Vector3(-42.0, 0, 0.0)
	var arena_npc := npc_by_key("sched:wander2")
	(arena_npc["rig"] as Rig).position = CONFLICT_ARENA + Vector3(3.0, 0, 3.0)
	(arena_npc["rig"] as Rig).visible = true
	var near_npc := npc_by_key("sched:wander4")
	(near_npc["rig"] as Rig).position = (far_gang["rig"] as Rig).position \
		+ Vector3(4.0, 0, 0.0)
	(near_npc["rig"] as Rig).visible = true
	var far_dist := (far_gang["rig"] as Rig).position.distance_to(CONFLICT_ARENA)
	conflict_on_hero_hit(far_gang)
	var eid_far_hit := ""
	for eid4 in rumor_events.keys():
		if str((rumor_events[eid4] as Dictionary).get("kind", "")) \
				== "hero_hit":
			eid_far_hit = eid4 # 最新一条 (seq 递增, 字典序后者覆盖)
	if absf(far_dist - 42.0) > 0.01 or eid_far_hit == "" \
			or rumor_knows("sched:wander2", eid_far_hit) \
			or not rumor_knows("sched:wander4", eid_far_hit):
		fails.append("far_hit_witness dist=%.1f eid=%s arena_knows=%s near_knows=%s" % [
			far_dist, eid_far_hit,
			str(rumor_knows("sched:wander2", eid_far_hit)),
			str(rumor_knows("sched:wander4", eid_far_hit))])
	log.append("far_hit_42m_ok arena_npc_not_witness near_npc_witness")
	reset_conflict()
	# 6) 存档往返: 销毁场景重载后记忆/传播进度/结算保留 (第二阶段验)
	conflict_guard_rel = 1
	conflict_gang_rel = -2
	crime_rep = -1
	save_game()
	var mf2 := FileAccess.open(RUMOR_RELOAD_MARKER, FileAccess.WRITE)
	mf2.store_string(JSON.stringify({"fails": fails, "log": log,
		"eid_theft": eid_theft}))
	mf2.close()
	get_tree().reload_current_scene()


# P4-C2 截图: 医生目击偷窃 -> 面馆老板碰面听闻 -> 玩家打听消息
func rumor_shot_setup(path: String) -> void:
	_crime_reset_scene()
	reset_conflict()
	reset_rumor()
	var doctor := npc_by_key("npc:doctor")
	var hong := npc_by_key("npc:hong")
	(hero_e["rig"] as Rig).position = Vector3(4.3, 0, -2.8)
	(doctor["rig"] as Rig).position = Vector3(4.4, 0, -3.1)
	(doctor["rig"] as Rig).rotation.y = atan2(4.3 - 4.4, -2.8 + 3.1)
	for n in npcs:
		if n != doctor and n != hong:
			(n["rig"] as Rig).position = Vector3(-30.0, 0, -20.0)
	register_theft(container_by_id("clinic_crate"), 0, {"bandage": 2}, 40)
	advance_world_minutes(RUMOR_SPREAD_DELAY_MIN + 1.0)
	(hong["rig"] as Rig).position = (doctor["rig"] as Rig).position \
		+ Vector3(1.5, 0, 0.5)
	(hong["rig"] as Rig).visible = true
	_rumor_tick()
	(hero_e["rig"] as Rig).position = Vector3(5.2, 0, -1.2)
	cam_target = Vector3(4.8, 0.6, -2.6)
	cam_ortho = 8.0
	set_camera(cam_target, cam_ortho)
	dlg_mask_text = true # 主线对话打码, 只展示传闻行
	open_dialogue("npc:hong")
	dlg_mask_text = false
	dlg_name.text = "面馆老板" + rumor_attitude_tag("npc:hong")
	await rumor_talk_pressed()
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("RUMOR_SHOT_SAVED ", path, " ", img.get_size(),
		" hong_knows=", rumor_mem_of("npc:hong").size())

## P2-4 商铺货架: 武器/防具/义体/消耗品标价上架, 与背包同一数据
func shop_stock(id: String) -> Array:
	match id:
		"weapon":
			return ["w_single", "w_katana", "w_daggers", "w_great", "w_shield",
				"off_buckler", "head_mask", "body_vest"]
		"cyber":
			return ["w_spear", "cyber_arm_hf", "legs_cyber", "bandage"]
		"pawn":
			return ["bandage", "food_cake"]
		"hotel":
			return ["food_noodle", "bandage"]
		"bar":
			return ["food_noodle", "food_cake"]
		"clinic":
			return ["bandage"]
		"grocery":
			return ["bandage", "food_cake", "food_noodle"]
	return []

func shop_buys(id: String, item_id: String) -> bool:
	# 店铺收购范围: 当铺全收, 武器店收武器防具, 义体店收义体/零件
	var slot := str(item_def(item_id).get("slot", ""))
	match id:
		"pawn":
			return true
		"weapon":
			return slot in ["main", "off", "head", "body", "legs"]
		"cyber":
			return slot in ["cyber", "legs"] or item_id == "part"
	return false

func shop_services(id: String) -> Array:
	match id:
		"weapon":
			return [["赤霓武器外观 €40", 40, "skin1"], ["青霓武器外观 €40", 40, "skin2"],
				["恢复原色 免费", 0, "skin0"]]
		"pawn":
			return [["打听心脏租金情报 免费", 0, "intel"]]
		"hotel": # 旅馆=休息恢复疲劳/少量生命, 不止血不治伤(与诊所区别)
			return [["休息一晚 €30（疲劳全恢复·回50%生命·伤势-20）", 30, "rest"],
				["小睡 €12（疲劳+35·回40血）", 12, "nap"],
				["打听消息 免费", 0, "intel"]]
		"clinic": # 夜诊所付费治疗: 费用/效果预览, 钱不足赊账进医疗债务
			var miss := int(maxf(0.0, float(hero_e["maxhp"]) - float(hero_e["hp"])))
			var wsum := 0.0
			for k in wounds.keys(): wsum += float(wounds[k])
			var full_cost := clinic_full_cost()
			return [["止血处理 €18（立即止血）%s" % ("·当前出血" if hero_e["bleed"] else "·未出血"), 18, "clinic_stop"],
				["恢复生命 €30（回100血·现%d/%d）" % [int(hero_e["hp"]), int(hero_e["maxhp"])], 30, "clinic_heal"],
				["部位修复 €40（各部位伤势-60·现总伤势%d）" % int(wsum), 40, "clinic_wounds"],
				["全面治疗 €%d（止血·回满%d血·伤势清零）" % [full_cost, miss], full_cost, "clinic_full"],
				["偿还医疗债务 €%d（现欠 €%d·无息）" % [mini(money, medical_debt), medical_debt], mini(money, medical_debt), "clinic_repay"]]
		"bar":
			return [["喝一杯 €15（回60血）", 15, "drink"],
				["请全场 €45（回满血）", 45, "feast"],
				["听酒保闲聊 免费", 0, "intel"]]
		"cyber":
			return [["修义体 €35（回满+止血+义体完好）", 35, "cyberfix"],
				["校准义体 €15（回70血·过热清零）", 15, "cybercal"]]
	return []

func build_shop_rows(id: String) -> Array:
	var rows: Array = []
	for item_id in shop_stock(id):
		var def := item_def(item_id)
		var owned: bool = is_unique_item(item_id) and owns_item(item_id)
		var buy_cost := int(def["value"])
		# P4-B 公开声望/通缉照旧; P4-C2-FIX 传闻+5%只按本店店主记忆
		buy_cost = int(ceil(float(buy_cost) * rumor_price_mult(id)))
		rows.append({"kind": "buy", "item": item_id,
			"cost": buy_cost, "disabled": owned,
			"label": "买 %s%s [%s] €%d · %.1fkg%s" % [def["name"],
				" ×%d" % item_count(item_id) if item_count(item_id) > 0 else "",
				ITEM_QUALITY_NAMES[int(def["quality"])], buy_cost,
				float(def["weight"]), "（已拥有）" if owned else ""]})
	for svc in shop_services(id):
		var dis := false
		if svc[2] == "clinic_stop" and not hero_e["bleed"]: dis = true
		if svc[2] == "clinic_heal" and float(hero_e["hp"]) >= float(hero_e["maxhp"]): dis = true
		if svc[2] == "clinic_repay" and (medical_debt <= 0 or money <= 0): dis = true
		rows.append({"kind": "service", "item": svc[2], "cost": int(svc[1]),
			"disabled": dis, "label": svc[0]})
	# 出售: 背包内可卖件 (已装备的不卖, 先卸下; 唯一主手不卖防无武器)
	var ids := bag.keys()
	ids.sort()
	for item_id in ids:
		if not shop_buys(id, item_id):
			continue
		var equipped: bool = item_id in equip.values()
		var only_main: bool = item_id == str(equip.get("main", ""))
		rows.append({"kind": "sell", "item": item_id,
			"cost": -sell_price(item_id), "disabled": equipped,
			"label": "卖 %s ×%d → €%d/件%s" % [item_def(item_id)["name"],
				item_count(item_id), sell_price(item_id),
				"（已装备，先卸下）" if equipped else ""]})
	return rows

func open_shop(id: String) -> void:
	shop_open_id = id
	pending_interact = ""
	if id != "metro" and not shop_is_open(id):
		# P4-A 关门不能交易: 显示营业时间与下次营业, 无交易行
		shop_title.text = SHOP_NAMES.get(id, id)
		shop_body.text = "%s\n%s · %s\n欧元 €%d" % [shop_closed_msg(id),
			shop_hours_text(id), world_clock_text(), money]
		shop_rows = []
		for ch in shop_list_box.get_children():
			ch.queue_free()
		shop_btns = []
		shop_menu.visible = true
		mark_shop_discovered(id, false)
		log_msg(shop_closed_msg(id))
		return
	var names := {"weapon": "武器店", "pawn": "当铺", "hotel": "旅馆", "bar": "酒吧", "cyber": "义体维修", "metro": "地铁入口", "clinic": "夜诊所", "grocery": "杂货摊"}
	var descs := {
		"weapon": "墙上挂满改装冷兵器。买武器进背包，装备菜单换装。",
		"pawn": "柜台后堆着零件和旧义体。什么都收，只认钱不问来路。",
		"hotel": "前台打着哈欠。热水、干净床单，还有不问问题的规矩。",
		"bar": "霓虹映着酒杯，露天圆桌坐满夜归人。",
		"cyber": "维修台青光刺眼。电弧长矛与高频义体臂有售。",
		"clinic": "青光下消毒水味刺鼻。止血、输血、缝合明码标价；钱不够先欠着，无息，收入自动抵扣一半。治疗不恢复疲劳。",
		"grocery": "日用品和干粮堆满货架，绷带与吃食明码标价。",
		"metro": "楼梯向下没入黑暗，管灯在潮气里滋滋作响。闸门后有列车经过的震动——现在还不是下去的时候。（后续剧情入口，未开放）",
	}
	shop_title.text = names.get(id, id)
	shop_body.text = "%s\n欧元 €%d%s · 负重 %.1f/%.0fkg · 生命 %d/%d%s%s" % [
		descs.get(id, ""), money,
		" · 医疗债务 €%d" % medical_debt if medical_debt > 0 else "",
		bag_weight(), carry_cap(),
		int(hero_e["hp"]), int(hero_e["maxhp"]),
		" · 出血中" if hero_e["bleed"] else "",
		rumor_price_note(id)]
	shop_rows = build_shop_rows(id) if id != "metro" else []
	for ch in shop_list_box.get_children():
		ch.queue_free()
	shop_btns = []
	for i in range(shop_rows.size()):
		var row: Dictionary = shop_rows[i]
		var b := Button.new()
		b.text = row["label"]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(556, 46)
		b.add_theme_font_override("font", font)
		b.add_theme_font_size_override("font_size", 18)
		b.focus_mode = Control.FOCUS_NONE
		b.disabled = bool(row["disabled"]) or (int(row["cost"]) > 0 and money < int(row["cost"]) and id != "clinic") # 诊所可赊账
		var bs := StyleBoxFlat.new()
		bs.bg_color = Color(0.08, 0.13, 0.15, 0.95)
		bs.border_color = Color(0.35, 0.85, 0.85, 0.35)
		bs.set_border_width_all(1)
		bs.set_corner_radius_all(8)
		b.add_theme_stylebox_override("normal", bs)
		b.add_theme_stylebox_override("hover", bs)
		b.add_theme_stylebox_override("pressed", bs)
		b.add_theme_stylebox_override("disabled", bs)
		var item_id := str(row["item"])
		if ITEM_DEFS.has(item_id):
			b.add_theme_color_override("font_color",
				ITEM_QUALITY_COLORS[int(item_def(item_id)["quality"])])
		else:
			b.add_theme_color_override("font_color", Color(0.97, 0.94, 0.88))
		b.add_theme_color_override("font_disabled_color", Color(0.45, 0.50, 0.54))
		var idx := i
		b.pressed.connect(func() -> void: shop_action(idx))
		shop_list_box.add_child(b)
		shop_btns.append(b)
	shop_menu.visible = true
	mark_shop_discovered(id, false)
	unlock_audio()
	play_sfx("ui", -9.0, 1.0)
	log_msg("走进「%s」" % names.get(id, id))

func close_shop() -> void:
	shop_menu.visible = false
	shop_open_id = ""
	play_sfx("ui", -12.0, 0.9)

func shop_action(idx: int) -> void:
	if shop_open_id == "" or idx >= shop_rows.size():
		return
	if shop_open_id != "metro" and not shop_is_open(shop_open_id):
		log_msg(shop_closed_msg(shop_open_id)) # 营业中跨关门时刻: 拒绝交易
		open_shop(shop_open_id)
		return
	var row: Dictionary = shop_rows[idx]
	var cost := int(row["cost"])
	if bool(row["disabled"]):
		return
	if cost > 0 and money < cost and not (shop_open_id == "clinic" and str(row["kind"]) == "service" and str(row["item"]) != "clinic_repay"):
		log_msg("欧元不足，还差 €%d" % (cost - money))
		spawn_float(hero_e, "欧元不足", Color(1.0, 0.6, 0.45))
		play_sfx("ui", -10.0, 0.7)
		return
	var id := shop_open_id
	match str(row["kind"]):
		"buy":
			money -= cost
			add_item(str(row["item"]), 1)
			log_msg("买了%s €%d" % [item_def(str(row["item"]))["name"], cost])
			spawn_float(hero_e, item_def(str(row["item"]))["name"],
				ITEM_QUALITY_COLORS[int(item_def(str(row["item"]))["quality"])])
		"sell":
			var item_id := str(row["item"])
			if not consume_item(item_id):
				return
			add_money(sell_price(item_id)) # 收入一半自动抵医疗债务
			log_msg("卖出%s +%d 欧元" % [item_def(item_id)["name"],
				sell_price(item_id)])
			spawn_float(hero_e, "+€%d" % sell_price(item_id),
				Color(0.98, 0.85, 0.5))
		"service":
			if id == "clinic" and str(row["item"]) != "clinic_repay":
				pay_medical(cost) # 钱不足部分进医疗债务, 不阻止治疗
			else:
				money -= cost
			match str(row["item"]):
				"clinic_stop":
					hero_e["bleed"] = false
					log_msg("诊所止血完成（€18）")
					spawn_float(hero_e, "止血", Color(0.65, 1.0, 0.9))
				"clinic_heal":
					hero_e["hp"] = minf(float(hero_e["maxhp"]), float(hero_e["hp"]) + 100.0)
					log_msg("诊所输血恢复，生命 %d/%d（€30）" % [int(hero_e["hp"]), int(hero_e["maxhp"])])
					spawn_float(hero_e, "+100", Color(0.65, 1.0, 0.9))
				"clinic_wounds":
					heal_wounds(60.0)
					log_msg("诊所部位修复，各部位伤势-60（€40）")
					spawn_float(hero_e, "伤势修复", Color(0.65, 1.0, 0.9))
				"clinic_full":
					hero_e["bleed"] = false
					hero_e["hp"] = hero_e["maxhp"]
					heal_wounds(100.0)
					log_msg("诊所全面治疗完成：止血·生命回满·伤势清零（€%d）" % cost)
					spawn_float(hero_e, "全面治疗", Color(0.65, 1.0, 0.9))
				"clinic_repay":
					medical_debt = maxi(0, medical_debt - cost)
					log_msg("偿还医疗债务 €%d，剩余欠 €%d" % [cost, medical_debt])
				"skin1", "skin2", "skin0":
					weapon_skin = {"skin1": 1, "skin2": 2, "skin0": 0}[str(row["item"])]
					apply_weapon_skin()
					log_msg("武器外观恢复原色" if weapon_skin == 0 else
						"换上" + ["", "赤霓", "青霓"][weapon_skin] + "外观")
				"rest": # 旅馆休息: 疲劳全恢复+回50%生命, 不止血(诊所才止血治伤)
					hero_e["hp"] = minf(float(hero_e["maxhp"]), float(hero_e["hp"]) + float(hero_e["maxhp"]) * 0.5)
					fatigue = 100.0
					heal_wounds(20.0)
					if not schedule_frozen():
						var slept_h := advance_to_next_morning() # P4-A 睡到次日07:00
						snap_schedules()
						log_msg("睡了一晚（约%.0f小时），%s，疲劳恢复（出血/重伤需去夜诊所）" % [slept_h, world_clock_text()])
					else:
						log_msg("睡了一晚，疲劳恢复（出血/重伤需去夜诊所）")
					spawn_float(hero_e, "休息回满", Color(0.65, 1.0, 0.9))
				"nap":
					hero_e["hp"] = minf(float(hero_e["maxhp"]), float(hero_e["hp"]) + 40.0)
					fatigue = clampf(fatigue + 35.0, 0.0, 100.0)
					heal_wounds(10.0)
					if not schedule_frozen():
						advance_world_minutes(120.0) # P4-A 小睡推进2小时
					log_msg("小睡片刻（%s）" % world_clock_text())
				"drink":
					hero_e["hp"] = minf(float(hero_e["maxhp"]), float(hero_e["hp"]) + 60.0)
					log_msg("一杯下肚，伤口都不疼了")
					spawn_float(hero_e, "+60", Color(0.65, 1.0, 0.9))
				"feast":
					hero_e["hp"] = hero_e["maxhp"]
					hero_e["bleed"] = false
					log_msg("请全场！今晚你是夜市的王")
				"cyberfix":
					hero_e["hp"] = hero_e["maxhp"]
					hero_e["bleed"] = false
					cyber_integrity = 100.0
					cyber_heat = 0.0
					log_msg("义体修复完成，状态回满")
					spawn_float(hero_e, "义体修复", Color(0.55, 0.98, 0.95))
				"cybercal":
					hero_e["hp"] = minf(float(hero_e["maxhp"]), float(hero_e["hp"]) + 70.0)
					cyber_heat = 0.0
					cyber_integrity = clampf(cyber_integrity + 25.0, 0.0, 100.0)
					log_msg("义体校准完成")
				_:
					add_clue("心脏租金 €300，凑够前别死在街上。")
					log_msg("「心脏是租来的，今晚先活下去。」")
	play_sfx("gear_leather", -11.0, 1.0)
	save_dirty = true
	check_quests()
	refresh_hud()
	open_shop(id) # 刷新交易列表数值


# ---- P2收尾 医疗债务/诊所计价 ----
func clinic_full_cost() -> int:
	var miss := maxf(0.0, float(hero_e["maxhp"]) - float(hero_e["hp"]))
	var wsum := 0.0
	for k in wounds.keys(): wsum += float(wounds[k])
	return int(ceil(20.0 + miss * 0.30 + wsum * 0.25 + (18.0 if hero_e["bleed"] else 0.0)))

func rescue_fee() -> int:
	# 战败抢救费: 基础45 + 部位伤势总和x0.3(上限60) + 出血10
	var wsum := 0.0
	for k in wounds.keys(): wsum += float(wounds[k])
	return 45 + int(minf(60.0, wsum * 0.3)) + (10 if hero_e["bleed"] else 0)

func pay_medical(cost: int) -> int:
	# 先付现金, 不足进医疗债务(无息, 上限600, 超出部分诊所减免防死循环)
	var paid := mini(money, cost)
	money -= paid
	var short := cost - paid
	var added := mini(short, maxi(0, 600 - medical_debt))
	medical_debt += added
	if added > 0:
		log_msg("医疗欠费 €%d 记入债务（现欠 €%d，无息）" % [added, medical_debt])
	if short > added:
		log_msg("债务已达上限 €600，超出 €%d 诊所减免" % (short - added))
	save_dirty = true
	return added

func add_money(amount: int) -> int:
	# 收入入账: 有医疗债务时一半自动抵扣, 另一半留作行动资金防死循环
	if amount <= 0:
		return 0
	var repay := 0
	if medical_debt > 0:
		repay = mini(medical_debt, int(ceil(amount * 0.5)))
		medical_debt -= repay
		log_msg("收入抵扣医疗债务 €%d（剩余欠 €%d）" % [repay, medical_debt])
	money += amount - repay
	save_dirty = true
	return repay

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

const SHOP_DIALOGUE := {"clinic": "npc:doctor", "pawn": "npc:pawn",
	"weapon": "npc:weapon", "hotel": "npc:hotel", "bar": "npc:bar",
	"cyber": "npc:repair"}
var pending_npc_trigger := ""
var pending_npc_pos := Vector3.ZERO

func try_interact_at(at: Vector2) -> bool:
	# P4-B 货箱容器优先: 白点提示, 点击走近开面板标明搜刮/偷窃
	var best_c: Dictionary = {}
	var best_cd := 36.0 # 精确点箱才拦截, 不误触附近地面移动点击
	for c in containers:
		var csp := cam.unproject_position((c["pos"] as Vector3) + Vector3(0, 1.0, 0))
		var cd := csp.distance_to(at)
		if cd < best_cd:
			best_cd = cd
			best_c = c
	if not best_c.is_empty():
		if (hero_e["rig"] as Rig).position.distance_to(best_c["pos"]) < 2.3:
			open_container(best_c)
		else:
			cmd_move(best_c["pos"])
			pending_container = str(best_c["id"]) # cmd_move 会清, 恢复
			log_msg("前往货箱…")
		return true
	# P4-C1 精确点冲突单位 (介入攻击/搜刮) 不被对话 NPC/店铺截胡
	for ce in conflict_units:
		if bool(ce.get("parked", false)) or bool(ce.get("freed", false)):
			continue
		var csp2 := cam.unproject_position((ce["rig"] as Rig).position + Vector3(0, 1.0, 0))
		if csp2.distance_to(at) < 48.0:
			return false
	# P3-2 对话 NPC 实体: 点人物走近交谈, 禁远程对话
	for n in npcs:
		var trig := str(n.get("dlg_trigger", ""))
		if trig == "" or not (n["rig"] as Rig).visible:
			continue
		var np: Vector3 = (n["rig"] as Rig).position
		var nsp := cam.unproject_position(np + Vector3(0, 1.2, 0))
		if nsp.distance_to(at) < float(n.get("click_r", 95.0)):
			var hp0: Vector3 = (hero_e["rig"] as Rig).position
			if trig in ["npc:guard", "npc:warehouse_guard"] and crime_guard_knows(trig):
				if hp0.distance_to(np) < 3.6:
					open_crime_warn()
				else:
					pending_npc_trigger = trig
					pending_npc_pos = np
					cmd_move(np)
				return true
			if hp0.distance_to(np) < 3.6:
				open_dialogue(trig)
			else:
				pending_npc_trigger = trig
				pending_npc_pos = np
				cmd_move(np)
				log_msg("前往交谈地点…")
			return true
	for ip in interact_points:
		var pp: Vector3 = ip["pos"]
		var sp := cam.unproject_position(pp + Vector3(0, 1.2, 0))
		if sp.distance_to(at) < 95.0:
			var hp: Vector3 = (hero_e["rig"] as Rig).position
			if hp.distance_to(pp) < 3.4:
				if SHOP_DIALOGUE.has(ip["id"]):
					open_dialogue(SHOP_DIALOGUE[ip["id"]])
				else:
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
	var hero := spawn_entity("hero", "YH", Vector3(6.8, 0, -2.6), 0.0, {
		"armor": Color("#5f7280"), "edge": Color("#aebfc8"), "cloth": Color("#4c5b64"),
		"dark": Color("#262b32"), "accent": Color("#00e63c"), "bulk": 0.98, # 主角眼罩绿色霓虹(Hao)
		"skin": Color("#d8a888"), "hair": Color("#17141c"), "style": "hero",
		"skirt": true, "pouch": true, "cyber": true,
	}, "single", 240.0)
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
	# 背后斜背刀鞘 (武侠负剑式: 柄越右肩刃至左腰, 拔剑后空鞘留背上)
	hero_scabbard = tube(hero["rig"], Vector3(0.17, 1.42, -0.27), Vector3(-0.27, 0.44, -0.37), 0.047, M(Color("#2a2422"), 0.7))
	# 斜挎绑带已取消 (Hao: 取消绑带), 重刃/直刃/长矛均不显示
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
	spawn_entity("spear", "长矛安保", Vector3(4.8, 0, 2.8), -0.7, {
		"armor": Color("#55636f"), "edge": Color("#8494a2"), "cloth": Color("#333a42"),
		"dark": Color("#23282e"), "accent": Color("#59c8e6"), "bulk": 1.18,
		"skin": Color("#c89878"), "hair": Color("#1c1a20"), "style": "security",
		"muscle": 1.12, "pauldron": 0.17, "pouch": true,
	}, "spear", 230.0)
	# NPC: 路人女 / 诊所门口老人 (麵館摊主由spawn_stall_keepers柜台后店员担任, 不重复)
	spawn_npc(Vector3(-3.4, 0, 3.6), 1.30, {
		"armor": Color("#7d5f6c"), "edge": Color("#8a707c"), "cloth": Color("#3c3038"),
		"dark": Color("#241c20"), "accent": Color("#d88a9a"), "bulk": 0.84,
		"skin": Color("#e0b090"), "hair": Color("#241418"), "style": "woman", "skirt": true, "pouch": true,
		"lowpoly_sample": true}, "woman") # 无剧情路人低边 (Hao 过目合格推广)
	# v0.7 新增闲逛 NPC x6 (共9名分散街头)
	spawn_wander_npc(Vector3(-16.0, 0, -8.5), "vendor", Color("#5a4a6e"), Color("#c8a24a"))
	spawn_wander_npc(Vector3(16.0, 0, -8.5), "woman", Color("#4e5e6e"), Color("#8ad8e0"))
	spawn_wander_npc(Vector3(-8.0, 0, 11.0), "oldman", Color("#5e5244"), Color("#c8b490"))
	spawn_wander_npc(Vector3(8.0, 0, 11.0), "woman", Color("#6e4a52"), Color("#e0a0b0"))
	spawn_wander_npc(Vector3(-16.0, 0, 0.0), "vendor", Color("#44584e"), Color("#9ad8b0"))
	spawn_wander_npc(Vector3(16.0, 0, 0.0), "oldman", Color("#54465e"), Color("#b0a0d8"))
	spawn_npc(Vector3(7.6, 0, 2.2), 2.55, {
		"armor": Color("#6a6458"), "edge": Color("#7c766a"), "cloth": Color("#38342e"),
		"dark": Color("#22201c"), "accent": Color("#9ab0a8"), "bulk": 0.9,
		"skin": Color("#c09070"), "hair": Color("#b8b4ac"), "style": "oldman",
		"lowpoly_sample": true}, "oldman") # 无剧情路人低边
	# P3-1 夜诊所 NPC (对话入口人物, 站诊所门前光圈旁, 不改地图)
	spawn_npc(Vector3(4.4, 0, -3.1), 2.85, {
		"armor": Color("#8fa8a0"), "edge": Color("#b8d8cc"), "cloth": Color("#3a4a44"),
		"dark": Color("#22282a"), "accent": Color("#59e6dc"), "bulk": 0.88,
		"skin": Color("#e8c8a8"), "hair": Color("#1a161e"), "style": "woman", "skirt": true}, "woman")
	npcs[-1]["dlg_trigger"] = "npc:doctor"
	spawn_stall_keepers() # v0.12fix4 全摊店员营业+烟汽
	# P3-2 集市/酒吧对话 NPC 实体站位 (实际地点, 不改地图美术):
	# 飲料/雜貨摊主站中央广场南侧摊位区, 酒吧侧桌/电子琴人物站酒吧门前露天区
	spawn_npc(Vector3(-2.5, 0, 5.8), 3.0, {
		"armor": Color("#5e7a8a"), "edge": Color("#9ad8e8"), "cloth": Color("#36444c"),
		"dark": Color("#22282c"), "accent": Color("#59c8e6"), "bulk": 0.86,
		"skin": Color("#e8c0a0"), "hair": Color("#2a1c22"), "style": "woman",
		"skirt": true}, "woman")
	npcs[-1]["dlg_trigger"] = "npc:drinks"
	spawn_npc(Vector3(3.0, 0, 5.8), 3.2, {
		"armor": Color("#7a6a4a"), "edge": Color("#c8b490"), "cloth": Color("#4a4030"),
		"dark": Color("#2a2620"), "accent": Color("#e8c88a"), "bulk": 1.0,
		"skin": Color("#c89878"), "hair": Color("#1c1612"), "style": "vendor",
		"apron": true}, "vendor")
	npcs[-1]["dlg_trigger"] = "npc:grocery"
	spawn_npc(Vector3(15.6, 0, -19.9), 2.6, {
		"armor": Color("#8a5a6e"), "edge": Color("#e0a0b8"), "cloth": Color("#46303c"),
		"dark": Color("#281e24"), "accent": Color("#ff7ab0"), "bulk": 0.86,
		"skin": Color("#e8c0a8"), "hair": Color("#241418"), "style": "woman",
		"skirt": true}, "woman")
	npcs[-1]["dlg_trigger"] = "npc:ling"
	spawn_npc(Vector3(19.6, 0, -20.1), -2.7, {
		"armor": Color("#5a6e8a"), "edge": Color("#a8c8e8"), "cloth": Color("#343e4c"),
		"dark": Color("#22262c"), "accent": Color("#8ad8ff"), "bulk": 0.9,
		"skin": Color("#d8b090"), "hair": Color("#16141c"), "style": "vendor"}, "vendor")
	npcs[-1]["dlg_trigger"] = "npc:musician"
	# P3-3 武器店前广场争端两人 (真实地点引出冲突, 点人物走近交谈;
	# 开战后隐藏由唯一任务敌人接替, 解决/绕行后离场不再出现)
	spawn_npc(Vector3(-22.1, 0, -9.4), 2.36, {
		"armor": Color("#6e4a3a"), "edge": Color("#c88a5a"), "cloth": Color("#46322a"),
		"dark": Color("#2a201c"), "accent": Color("#e0a060"), "bulk": 1.04,
		"skin": Color("#c89878"), "hair": Color("#1c1410"), "style": "civilian_m",
		"pouch": true}, "vendor")
	npcs[-1]["dlg_trigger"] = "region:alley_brawl"
	npcs[-1]["alley"] = true
	npcs[-1]["click_r"] = 52.0 # 广场点地面移动不被争端NPC截胡, 点本人交谈
	spawn_npc(Vector3(-19.9, 0, -11.6), -0.79, {
		"armor": Color("#3e5a66"), "edge": Color("#7ab8c8"), "cloth": Color("#2c3e46"),
		"dark": Color("#1e282e"), "accent": Color("#59c8e6"), "bulk": 0.94,
		"skin": Color("#a8744e"), "hair": Color("#14100e"), "style": "civilian_m2",
		"pouch": true}, "vendor")
	npcs[-1]["dlg_trigger"] = "region:alley_brawl"
	npcs[-1]["alley"] = true
	npcs[-1]["click_r"] = 52.0 # 广场点地面移动不被争端NPC截胡, 点本人交谈
	# P3-4A 跨地点链 NPC 实体 (真实地点, 不改地图美术):
	# 西街口 gang / 西支路 cart 两打手+老秦 / 废楼入口+拾荒者+失踪者
	spawn_npc(Vector3(-17.0, 0, 22.0), 2.8, {
		"armor": Color("#4a3a4e"), "edge": Color("#9a7ab8"), "cloth": Color("#332838"),
		"dark": Color("#201a24"), "accent": Color("#c8a24a"), "bulk": 1.06,
		"skin": Color("#c89878"), "hair": Color("#14100e"), "style": "civilian_m2",
		"pouch": true}, "vendor")
	npcs[-1]["dlg_trigger"] = "npc:gang"
	for cspec in [[Vector3(-21.2, 0, 0.8), 2.2], [Vector3(-18.8, 0, 3.2), -0.9]]:
		spawn_npc(cspec[0], cspec[1], {
			"armor": Color("#5e4438"), "edge": Color("#e03a44"), "cloth": Color("#3a2e28"),
			"dark": Color("#281e1a"), "accent": Color("#c8543c"), "bulk": 1.02,
			"skin": Color("#b57e56"), "hair": Color("#20140e"), "style": "claw",
			"pouch": true}, "vendor")
		npcs[-1]["dlg_trigger"] = "region:cart"
		npcs[-1]["cart"] = true
		npcs[-1]["click_r"] = 52.0
	spawn_npc(Vector3(-20.0, 0, 4.6), 3.0, {
		"armor": Color("#5e5648"), "edge": Color("#a89a7a"), "cloth": Color("#3c382e"),
		"dark": Color("#26241e"), "accent": Color("#c8b490"), "bulk": 0.88,
		"skin": Color("#d0a07c"), "hair": Color("#8a8478"), "style": "oldman"}, "oldman")
	npcs[-1]["dlg_trigger"] = "npc:qin"
	spawn_npc(Vector3(-30.2, 0, 21.5), -1.57, {
		"armor": Color("#44584e"), "edge": Color("#9ad8b0"), "cloth": Color("#2e3c34"),
		"dark": Color("#1e2822"), "accent": Color("#8ad8a8"), "bulk": 0.94,
		"skin": Color("#a8744e"), "hair": Color("#14100e"), "style": "civilian_m",
		"pouch": true}, "vendor")
	npcs[-1]["dlg_trigger"] = "region:ruin"
	npcs[-1]["click_r"] = 52.0
	spawn_npc(Vector3(-34.0, 0, 19.5), 1.2, {
		"armor": Color("#6a5a44"), "edge": Color("#e8c88a"), "cloth": Color("#463c2e"),
		"dark": Color("#2a241c"), "accent": Color("#e0a060"), "bulk": 0.92,
		"skin": Color("#c89878"), "hair": Color("#221a14"), "style": "civilian_m2",
		"pouch": true}, "vendor")
	npcs[-1]["dlg_trigger"] = "npc:liao"
	spawn_npc(Vector3(-35.0, 0, 24.0), 0.6, {
		"armor": Color("#4e5e6e"), "edge": Color("#8ad8e0"), "cloth": Color("#343e4c"),
		"dark": Color("#22262c"), "accent": Color("#8ad8ff"), "bulk": 0.86,
		"skin": Color("#e0b090"), "hair": Color("#1a161e"), "style": "woman",
		"skirt": true}, "woman")
	npcs[-1]["dlg_trigger"] = "npc:wansheng"
	# P3-4B 仓库/守卫链 NPC 实体 (真实场所, 不改地图美术):
	# 仓库红卷帘门前值守人 (交谈入口) + 东街口守卫队长
	spawn_npc(Vector3(27.5, 0, -21.6), 3.14, {
		"armor": Color("#4c5866"), "edge": Color("#9ab4c4"), "cloth": Color("#333e48"),
		"dark": Color("#20262c"), "accent": Color("#e05a4a"), "bulk": 1.08,
		"skin": Color("#c89878"), "hair": Color("#181a1e"), "style": "security",
		"pauldron": 0.15, "pouch": true}, "vendor")
	npcs[-1]["dlg_trigger"] = "npc:warehouse_guard"
	npcs[-1]["warehouse_guard"] = true
	npcs[-1]["click_r"] = 70.0
	spawn_npc(Vector3(15.5, 0, 19.5), -2.2, {
		"armor": Color("#44526a"), "edge": Color("#a8bcd4"), "cloth": Color("#2e3848"),
		"dark": Color("#1e242e"), "accent": Color("#59c8e6"), "bulk": 1.02,
		"skin": Color("#d8b090"), "hair": Color("#241c16"), "style": "civilian_m2",
		"pouch": true}, "vendor")
	npcs[-1]["dlg_trigger"] = "npc:guard"
	# P3-4C 结算场所 NPC 实体 (中央广场, 不改地图美术): 持有关键物品
	# 且未结算时在场主持结算, 结算后离场 (delay 路线留待收束交谈)
	spawn_npc(Vector3(0.0, 0, 1.6), 3.14, {
		"armor": Color("#5a5e52"), "edge": Color("#c8cbb8"), "cloth": Color("#3a3e36"),
		"dark": Color("#24261f"), "accent": Color("#e8d88a"), "bulk": 0.94,
		"skin": Color("#d8b090"), "hair": Color("#3a342c"), "style": "civilian_m2",
		"pouch": true}, "vendor")
	npcs[-1]["dlg_trigger"] = "region:assembly"
	npcs[-1]["assembly"] = true
	npcs[-1]["click_r"] = 52.0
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
	var foe3 := spawn_entity("claw", "爪刃打手", Vector3(-16.0, 0, -6.0), 0.9, {
		"armor": Color("#5e4438"), "edge": Color("#e03a44"), "cloth": Color("#3a2e28"),
		"dark": Color("#281e1a"), "accent": Color("#c8543c"), "bulk": 1.08,
		"skin": Color("#a8744e"), "hair": Color("#20140e"), "style": "claw", "muscle": 1.18, "pouch": true,
	}, "claw", 190.0)
	for ae in [ally1, ally2]:
		ae["team"] = 0
		(ae["label"] as Label3D).modulate = Color(0.45, 0.98, 0.92)
		(ae["bar"] as Label3D).modulate = Color(0.35, 0.92, 0.72)
	entities[1]["street"] = true # B轮 普通街头敌人(可按世界时间补充新人)
	entities[2]["street"] = true
	foe3["story_id"] = "test_foe3" # 剧情/编成敌人标记: 不参与街头补充, 状态持久
	for ae2 in [ally1, ally2]:
		ae2["carry"] = {"money": 0, "items": {}}
	for pe in [ally1, ally2, foe3]:
		pe["parked"] = true
		(pe["rig"] as Rig).visible = false
		(pe["label"] as Label3D).visible = false
		(pe["bar"] as Label3D).visible = false
	spawn_conflict_units() # P4-C1 2巡查守卫+2帮派成员 (独立身份, 上限4)

# ---------- v0.12fix4 摊位营业: 店员 + 串燒青烟/麵館白汽 ----------
var smoke_bbq: CPUParticles3D
var demostalls := false

func _smoke(pos: Vector3, col: Color, amount: int, alpha: float, quad_size := 0.85) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = amount
	p.lifetime = 2.8
	p.preprocess = 2.8
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.16
	p.direction = Vector3(0.12, 1.0, 0.05)
	p.spread = 14.0
	p.initial_velocity_min = 0.32
	p.initial_velocity_max = 0.52
	p.gravity = Vector3(0.05, 0.16, 0.0) # 热气上飘+微侧风
	p.damping_min = 0.1
	p.damping_max = 0.25
	p.scale_amount_min = 0.55
	p.scale_amount_max = 1.0
	p.color = Color(col.r, col.g, col.b, alpha)
	var quad := QuadMesh.new()
	quad.size = Vector2(quad_size, quad_size)
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/tex/glow.png") as Texture2D
	m.albedo_color = Color(1, 1, 1, 1)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = m
	p.mesh = quad
	add_child(p)
	return p

func spawn_stall_keepers() -> void:
	# Hao: 五摊(串燒/修理/麵館/補給/酒水)各有业主店员营业
	# 初版五摊原坐标 (build_stalls_and_signs): 串燒/修理/麵館北排, 補給/酒水西侧
	# Hao纠正: 店员站摊位里面柜台后营业位。旧位摊本地x=-0.85在柜台
	# 侧端, 看起来站摊位前/外(Hao酒水摊截图2个NPC)。现全摊按摊本地
	# 柜台后靠镜头一端(北摊local(0.55,-0.30)/西摊local(-0.55,-0.30),
	# 柜台z[-0.125,0.825]之后/后架之前, 摊内可见营业不被篷布遮没)
	# 换算世界坐标(含各摊缩放), 上半身露柜台后营业
	var keepers := [
		[Vector3(-5.75, 0.18, -5.44), 0.14, "grill", Color("#7a4632"), Color("#e08a4a")], # 串燒柜台后
		[Vector3(-1.78, 0.07, -6.16), -0.10, "wipe", Color("#3e5e5a"), Color("#8ad8d0")], # 修理柜台后
		[Vector3(1.99, 0.12, -5.87), 0.05, "stir", Color("#6a5a44"), Color("#e8c88a")], # 麵館柜台后
		[Vector3(-9.17, 0, -0.04), PI / 2.0 + 0.05, "count", Color("#6a5a3c"), Color("#c8a24a")], # 補給柜台后
		[Vector3(-9.03, 0, 3.93), PI / 2.0 - 0.06, "pour", Color("#5e3c4e"), Color("#e88ab0")], # 酒水柜台后
		[Vector3(10.02, 0, 3.6), PI / 2.0, "grill", Color("#6a4a34"), Color("#f0b060")], # 蛋烘糕推车后(西侧)营业, 不挡地铁口
	]
	var keeper_triggers := ["npc:bbq", "npc:repair", "npc:hong",
		"npc:supply", "npc:liquor", ""]
	var keeper_ids := ["bbq", "repair", "noodle", "supply", "liquor", "egg"]
	for ki in range(keepers.size()):
		var k: Array = keepers[ki]
		spawn_npc(k[0], k[1], {
			"armor": (k[3] as Color).lightened(0.14), "edge": k[4], "cloth": k[3],
			"dark": Color("#2a2622"), "accent": k[4], "bulk": rng.randf_range(0.92, 1.08),
			"skin": Color("#d0a07c"), "hair": Color("#221a14"),
			"style": "vendor", "apron": true}, "vendor")
		npcs[-1]["keeper"] = k[2]
		npcs[-1]["keeper_id"] = keeper_ids[ki] # P4-A 作息岗位
		if keeper_triggers[ki] != "":
			npcs[-1]["dlg_trigger"] = keeper_triggers[ki]
	# 串燒微量青烟(不定时: _process里周期开关) + 麵館白蒸汽(持续)
	smoke_bbq = _smoke(Vector3(-6.45, 1.18, -4.42), Color(0.52, 0.78, 0.75), 16, 0.24)
	smoke_nodes["bbq"] = [smoke_bbq]
	smoke_nodes["noodle"] = [_smoke(Vector3(1.30, 1.16, -4.88), Color(0.92, 0.95, 0.98), 24, 0.30),
		_smoke(Vector3(1.66, 1.12, -4.95), Color(0.90, 0.93, 0.96), 14, 0.22)]
	smoke_nodes["egg"] = [_smoke(Vector3(10.55, 1.08, 3.9), Color(0.94, 0.92, 0.88), 6, 0.10, 0.42)] # 蛋烘糕铜锅热汽

func spawn_npc(pos: Vector3, rot_y: float, cfg: Dictionary, kind: String) -> void:
	var p := stand_pose()
	if kind == "vendor":
		p.merge({"el_r": Vector3(0.36, 1.18, 0.22), "wr_r": Vector3(0.30, 1.02, 0.52),
			"el_l": Vector3(-0.36, 1.18, 0.22), "wr_l": Vector3(-0.30, 1.02, 0.52),
			"head_rot": Vector3(0.10, 0.15, 0)}, true)
	elif kind == "woman" or str(cfg.get("style", "")) in ["woman", "civilian_f"]:
		# 女性待机自然叉腰站立 (Hao: 不要手臂僵直下垂外撇):
		# 双手叉腰侧微前, 双肘向外打开, 重心偏一侧
		# (模型前臂长0.31, 抱臂交叉会把肘拉进胸前, 叉腰更自然可读)
		p.merge({"hips": Vector3(0.02, 0.95, 0),
			"torso_rot": Vector3(0.04, 0.10, 0.035),
			"head_rot": Vector3(0.02, -0.06, -0.02),
			"el_r": Vector3(0.41, 1.17, -0.03), "wr_r": Vector3(0.205, 1.00, 0.09),
			"el_l": Vector3(-0.41, 1.17, -0.03), "wr_l": Vector3(-0.205, 1.00, 0.09),
			# 自然站立双脚微错, 禁迈步冻结姿 (Hao截图: 青袖NPC箱旁迈步静止)
			"knee_r": Vector3(0.14, 0.51, -0.03), "ank_r": Vector3(0.16, 0.09, -0.07),
			"knee_l": Vector3(-0.14, 0.50, 0.05), "ank_l": Vector3(-0.15, 0.09, 0.10)}, true)
	else:
		# 老人背手: 肘收近身体微后, 双手在腰后相扣; 肩点内收下沉
		# 使上臂根部藏入肩盖/袖口不穿模
		p.merge({"torso_rot": Vector3(0.13, 0, 0), "head_rot": Vector3(0.16, -0.2, 0),
			"sh_r": Vector3(0.225, 1.47, -0.01), "sh_l": Vector3(-0.225, 1.47, -0.01),
			"el_r": Vector3(0.30, 1.10, -0.13), "wr_r": Vector3(0.08, 0.96, -0.27),
			"el_l": Vector3(-0.30, 1.10, -0.13), "wr_l": Vector3(-0.08, 0.96, -0.27)}, true)
	var rig := make_actor(pos, rot_y, cfg, p, "none")
	npcs.append({"rig": rig, "pose": p, "seed": rng.randf() * 10.0, "radius": 0.34,
		"lowpoly": bool(cfg.get("lowpoly_sample", false)),
		"kind": kind, "style": str(cfg.get("style", "")),
		"home": pos, "wander": false, "target": pos, "wait_t": rng.randf_range(0.5, 2.5),
		"phase": rng.randf() * 6.0, "vel": Vector3.ZERO})

# 路人皮肤升级: 10套配色/发型/肤色组合 (夹克/内搭/长裤/鞋分色),
# 按位置确定性分配不随机漂移; 数量不变, 材质共享缓存不爆 draw call
const CIVILIAN_LOOKS := [
	["civilian_m", "#4a4258", "#7a7288", "#2e2c38", "#201e26", "#e8c0a0", "#1c1410"],
	["civilian_f", "#42525e", "#72828c", "#28323c", "#1c2228", "#d8a888", "#241418"],
	["oldman", "#5a5042", "#867a66", "#38322a", "#28241e", "#c09070", "#b8b4ac"],
	["woman", "#5e4048", "#8a6872", "#3a2a30", "#281e22", "#e0b090", "#2a1c22"],
	["civilian_m2", "#3c4e44", "#64786c", "#26322c", "#1c2420", "#a8744e", "#14100e"],
	["civilian_f", "#4a3e52", "#6e6078", "#302838", "#221c28", "#e8c8a8", "#3a2418"],
	["vendor", "#5e4e34", "#887452", "#3c3224", "#2a241a", "#c89878", "#221a14"],
	["civilian_m", "#364c54", "#5c747c", "#24343a", "#1a2428", "#b57e56", "#101418"],
	["woman", "#664c3a", "#94745c", "#403026", "#2c2018", "#d8b090", "#4a2c1c"],
	["civilian_m2", "#503c32", "#786052", "#342822", "#241a16", "#8a5c3c", "#0e0c0a"],
]

func spawn_wander_npc(pos: Vector3, kind: String, cloth: Color, accent: Color) -> void:
	var li := int(absf(pos.x * 3.0 + pos.z * 7.0)) % CIVILIAN_LOOKS.size()
	var look: Array = CIVILIAN_LOOKS[li]
	var style := str(look[0])
	spawn_npc(pos, rng.randf_range(0, TAU), {
		"armor": Color(str(look[1])), "edge": accent, "cloth": Color(str(look[2])),
		"pants": Color(str(look[3])), "shoes": Color(str(look[4])),
		"dark": Color(str(look[4])), "accent": accent,
		"bulk": rng.randf_range(0.86, 1.05),
		"skin": Color(str(look[5])), "hair": Color(str(look[6])),
		"style": style, "skirt": style in ["woman", "civilian_f"],
		"pouch": true, "lowpoly_sample": true}, kind) # 无剧情路人低边推广
	npcs[-1]["wander"] = true

func spawn_entity(kind: String, ename: String, pos: Vector3, rot_y: float,
		cfg: Dictionary, weapon_kind: String, hp: float) -> Dictionary:
	entity_seq += 1
	var p := pose_guard(kind)
	var rig := make_actor(pos, rot_y, cfg, p, weapon_kind)
	var e := {
		"kind": kind, "name": ename, "rig": rig, "actor": rigs[-1]["actor"],
		"hp": hp, "maxhp": hp, "state": "idle", "dest": pos, "has_dest": false,
		"phase": 0.0, "speed": 0.0, "act": {}, "cool": rng.randf_range(0.4, 1.0),
		"bleed": false, "dead": false, "looted": false, "aggro": false,
		"uid": entity_seq, "down_state": "", "down_t": 0.0, "wake_t": 0.0,
		"critical_t": 0.0, "corpse_t": 0.0, "bleed_down_t": 0.0,
		"street": false, "story_id": "", "carry": {"money": 0, "items": {}},
		"counted_down": false, "flee_dest": Vector3.ZERO, "loot_wake_chance": 0.30,
		"team": 0 if kind == "hero" else 1, "parked": false, "target": null,
		"pose": p, "home": pos, "spawn_home": pos, "spawn_rot": rot_y, "flash": 0.0,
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
		"inertia_vel": Vector3.ZERO, "recover_t": 0.0, "ang_vel": 0.0, "prev_rot": rot_y, "draw_k": 1.0,
		"feint_t": rng.randf_range(0.8, 1.8), "feint_dir": 1.0, "guard_t": 0.0,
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
	if int(e.get("team", 1)) == 1:
		e["carry"] = make_carry(kind, int(e["uid"]))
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

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if not hero_e.is_empty() and not is_test_run() and shot_mode == "":
			save_game() # 退出/切后台存档, 重进不脱战不回状态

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
	democourt = "--democourt" in args
	gap_test = "--gaptest" in args
	pose_test = "--posetest" in args
	demofix5 = "--demofix5" in args
	demo3v3 = "--demo3v3" in args
	demo07 = "--demo07" in args
	demo08 = "--demo08" in args
	demoguard = "--demoguard" in args
	demowalk = "--demowalk" in args
	demodeath = "--demodeath" in args
	death_test = "--deathtest" in args
	retarget_test = "--retargettest" in args
	exit_test = "--exittest" in args
	switch_test = "--switchtest" in args
	hud_test = "--hudtest" in args
	map_test = "--maptest" in args
	event_test = "--eventtest" in args
	bag_test = "--bagtest" in args
	menu_test = "--menutest" in args
	font_test = "--fonttest" in args
	survival_test = "--survivaltest" in args
	dialogue_test = "--dialoguetest" in args
	quest_test = "--questtest" in args
	growth_test = "--growthtest" in args
	trade_test = "--tradetest" in args
	loot_test = "--loottest" in args
	battle_test = "--battletest" in args
	amb_test = "--ambtest" in args
	amb_demo = "--ambdemo" in args
	p34_test = "--p34atest" in args
	p34b_test = "--p34btest" in args
	p34c_test = "--p34ctest" in args
	retry_test = "--retrytest" in args
	npc_test = "--npctest" in args
	mus_test = "--mustest" in args
	mus_demo = "--musdemo" in args
	clock_test = "--clocktest" in args
	crime_test = "--crimetest" in args
	conflict_test = "--conflicttest" in args
	rumor_test = "--rumortest" in args
	# 各回归测试独立干净存档: 每测试专属文件且启动先删, 互不污染/不碰正式档
	if amb_demo or mus_demo: # 录像用独立干净存档, 不读正式档
		save_path = "user://ye_shi_save_test_ambdemo.json"
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	for a4 in args:
		if a4.begins_with("--") and a4.ends_with("test"):
			save_path = "user://ye_shi_save_test_" + a4.trim_prefix("--") + ".json"
			# clocktest/crimetest 第二阶段(销毁重载场景后)保留保存的存档
			if not (clock_test and FileAccess.file_exists(CLOCK_RELOAD_MARKER)) \
					and not (crime_test and FileAccess.file_exists(CRIME_RELOAD_MARKER)) \
					and not (conflict_test and FileAccess.file_exists(CONFLICT_RELOAD_MARKER)) \
				and not (rumor_test and FileAccess.file_exists(RUMOR_RELOAD_MARKER)):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	for a3 in args:
		if a3.begins_with("--hudshot="): hud_shot = a3.trim_prefix("--hudshot=")
		if a3.begins_with("--rpgshot="): hud_shot = "rpg_" + a3.trim_prefix("--rpgshot=")
	if hud_shot != "":
		save_path = "user://ye_shi_save_test.json"
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	demostalls = "--demostalls" in args
	if demostalls:
		shot_kind = "v12stalls"
	if demo07 or demo08 or demoguard or demofix5:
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
		if a2.begins_with("--v12shot="): shot_kind = "v12" + a2.trim_prefix("--v12shot=")
		if a2.begins_with("--v11shot="): shot_kind = "v11" + a2.trim_prefix("--v11shot=")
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
		elif a.begins_with("--bandaget="):
			shot_bandage_t = float(a.trim_prefix("--bandaget="))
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
		" 當=", font.has_char(0x7576), " 義=", font.has_char(0x7FA9), " €=", font.has_char(0x20AC))
	neon_font = FontVariation.new()
	neon_font.base_font = font
	neon_font.variation_embolden = 0.45 # 招牌字加粗, 笔画圆润像霓虹灯管
	build_audio()
	build_environment()
	build_district_v12() # v0.12 平面图v2: 初版不动区原样 + 外围扩建口字环路
	build_nav() # 碰撞网格寻路图 (障碍表齐全后生成)
	build_exits_v10() # 双出口街口标记+暗巷微光
	batch_static() # v0.7 静态合批 (演员构建前, 只合场景)
	omni(self, Vector3(0.0, 3.4, 0.0), Color(1.0, 0.72, 0.46), 0.50, 14.0) # 全局暖洗压低, 摊位/霓虹点光保留
	# v0.5 光区染色: 西侧品红霓虹区 + 东侧诊所青光延伸, 人物走入即被染色
	omni(self, Vector3(-9.0, 2.3, 2.0), Color(1.0, 0.36, 0.55), 1.05, 7.0)
	omni(self, Vector3(8.4, 2.2, 0.0), Color(0.40, 0.92, 0.86), 0.85, 6.5)
	build_actors()
	refresh_npc_name_labels() # 故事NPC头顶小字名字
	init_schedules() # P4-A 作息表 (时钟冻结时不派单, 行为同旧版)
	init_new_game() # P2-4 开局: 廉价直刀+基础装备+绷带x2, 欧元60
	dlg = DialogueManager.new(self) # P3-2 加载269节点, 接诊所/集市/商铺/旅館/酒吧
	init_containers() # P4-B 货箱容器 (读档恢复剩余)
	load_save() # 存档v2: 事件/店铺 + 背包/装备/货币/成长 (测试运行不读RPG进度)
	if discovered_shops.is_empty():
		discovered_shops["clinic"] = true # 出生点夜诊所默认已知, 不刷发现事件
	build_hud()
	apply_quality(quality_arg if quality_arg >= 0 else detect_quality(),
		quality_arg >= 0)
	if pose_test:
		pose_audit()
		get_tree().quit()
		return
	if death_test:
		death_audit()
		get_tree().quit()
		return
	if demodeath:
		demodeath_setup()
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
	elif demostalls:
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
		cam_target = Vector3(clampf((hero_e["rig"] as Rig).position.x, -24.0, 24.0), 0.6, clampf((hero_e["rig"] as Rig).position.z, -18.0, 19.0))
		cam_ortho = 9.2 # v0.12fix 默认镜头略拉近, 招牌可读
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
	if shot_mode != "" and shot_kind in ["v12strapdaily", "v12chinfront", "v12chinside",
			"v12nostrapgreat", "v12nostrapsingle", "v12nostrapspear",
			"v12idlefull", "v12idlelegs", "v12idleside", "v12idleall",
			"v12headback", "v12headall"]:
		hero_e["draw_k"] = 0.0
		apply_pose(hero_e, pose_daily("hero"))
		if shot_kind in ["v12idleall", "v12headall"]:
			entities[1]["draw_k"] = 0.0
			entities[2]["draw_k"] = 0.0
			apply_pose(entities[1], pose_daily("claw"))
			apply_pose(entities[2], pose_daily("spear"))
	if shot_mode != "" and shot_kind == "v12headguard":
		hero_e["draw_k"] = 1.0
		apply_pose(hero_e, pose_guard("hero"))
	if shot_mode != "" and shot_kind == "v12headwalk":
		hero_e["draw_k"] = 0.0
		apply_pose(hero_e, pose_walk("hero", 1.1, false))
	if shot_mode != "" and shot_kind == "v12drawn":
		hero_e["draw_k"] = 1.0
		apply_pose(hero_e, pose_guard("hero"))
	if shot_mode != "" and shot_kind in ["v12stow", "v12stowkatana", "v12stowkatanaside"]:
		hero_e["draw_k"] = 0.0
		apply_pose(hero_e, pose_daily("hero"))
	if shot_mode != "" and shot_kind == "v12drawmid":
		hero_e["draw_k"] = 0.5
		apply_pose(hero_e, pose_daily("hero"))
	if shot_mode != "" and shot_kind == "v12spearfold":
		hero_e["draw_k"] = 0.5
		apply_pose(hero_e, pose_guard("hero"))
	if shot_mode != "" and shot_kind == "shield":
		apply_pose(hero_e, shield_moves()[0]["strike"])
		apply_pose(entities[1], pose_hit("claw"))
		spawn_float(hero_e, "盾击", Color(1, 1, 1))
		spawn_float(entities[1], "-16", Color(1.0, 0.55, 0.48))
	if shot_mode != "" and shot_kind == "dagger":
		apply_pose(hero_e, pose_guard("hero"))
	if shot_mode != "" and shot_kind in ["bandage", "v12bandageside", "v12bandagefront"]:
		hero_e["state"] = "bandage"
		hero_e["act"] = {"type": "bandage", "t": 1.4, "dur": 3.2}
		hero_e["draw_k"] = 0.0
		apply_pose(hero_e, pose_bandage_at(shot_bandage_t))
		update_bandage_ring(hero_e, 0.44)
		set_hero_weapon_visible(true)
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
				hero_e["draw_k"] = 0.0
				apply_pose(hero_e, pose_bandage_at(shot_bandage_t))
				update_bandage_ring(hero_e, 0.44)
				set_hero_weapon_visible(true)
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
	if hud_shot != "":
		match hud_shot:
			"dlg", "dlg_history", "dlg_clinic":
				dlg_mask_text = true # 截图打码不泄露剧情
				(hero_e["rig"] as Rig).position = Vector3(6.4, 0, -3.4)
				cam_target = Vector3(6.4, 0.6, -3.4)
				open_clinic_dialogue()
				if hud_shot == "dlg_history":
					_dlg_pick("clinic_hub.01")
					_dlg_pick("clinic_notice.04")
					_dlg_pick("clinic_hub.02")
				if hud_shot == "dlg_clinic":
					close_dialogue()
			"chain_gang", "chain_cart", "chain_ruin", "chain_warehouse", "chain_guard", "chain_assembly":
				dlg_mask_text = true # 截图打码不泄露剧情
				var cspec: Array = {"chain_gang": [Vector3(-15.5, 0, 20.5), "npc:gang"],
					"chain_cart": [Vector3(-18.0, 0, 0.5), "region:cart"],
					"chain_ruin": [Vector3(-28.5, 0, 20.0), "region:ruin"],
					"chain_warehouse": [Vector3(27.5, 0, -19.2), "npc:warehouse_guard"],
					"chain_guard": [Vector3(17.0, 0, 18.0), "npc:guard"],
					"chain_assembly": [Vector3(0.0, 0, -1.6), "region:assembly"]}[hud_shot]
				(hero_e["rig"] as Rig).position = cspec[0]
				cam_target = Vector3(cspec[0].x, 0.6, cspec[0].z)
				if hud_shot == "chain_cart":
					dlg.flags["cart_job"] = true
				if hud_shot == "chain_assembly":
					dlg.flags["ledger_copy"] = true
					dlg.quest_items["ledger_copy"] = 1
					sync_chain_npcs()
				open_dialogue(cspec[1])
			"npc_crate": # 截图NPC复查: 诊所门口青袖NPC+箱堆近景
				cam_target = Vector3(4.6, 0.6, -3.6)
				cam_ortho = 6.5
			"clock_day": # P4-A 白天对比 (12:00, 部分摊位未开)
				world_minutes = 12.0 * 60.0
				apply_daylight()
				snap_schedules()
				cam_target = Vector3(-2, 0.6, -2)
				cam_ortho = 13.0
			"clock_night": # P4-A 夜晚对比 (23:00 夜市营业)
				world_minutes = 23.0 * 60.0
				apply_daylight()
				snap_schedules()
				cam_target = Vector3(-2, 0.6, -2)
				cam_ortho = 13.0
			"clock_closed": # P4-A 关门面板 (04:30 武器店关门)
				world_minutes = 4.5 * 60.0
				apply_daylight()
				snap_schedules()
				open_shop("weapon")
			"settings": open_menu("settings")
			"bag": open_menu("bag")
			"log": open_menu("log")
			"dev": set_dev_mode(true)
			"bleed":
				hero_e["bleed"] = true
				hero_e["hp"] = 168.0
			"stance_atk": stance = "进攻"
			"stance_parry": stance = "防反"
			"stance_guard": stance = "死守"
			"mapfull":
				seed_hud_demo_events()
				open_menu("map")
			"eventhist":
				seed_hud_demo_events()
				open_menu("log")
			"mapdemo":
				seed_hud_demo_events()
			"rpg_bag", "rpg_equip", "rpg_char", "rpg_skills", "rpg_quest", "rpg_team":
				seed_rpg_demo()
				open_menu({"rpg_bag": "bag", "rpg_equip": "bag", "rpg_char": "char",
					"rpg_skills": "skills", "rpg_quest": "quest",
					"rpg_team": "team"}[hud_shot])
			"rpg_shop":
				seed_rpg_demo()
				money = 420
				open_shop("weapon")
			"survival_clinic":
				seed_rpg_demo()
				money = 35
				medical_debt = 72
				hero_e["hp"] = 86.0
				hero_e["bleed"] = true
				wounds = {"head": 20.0, "torso": 55.0, "arm": 40.0, "leg": 30.0}
				(hero_e["rig"] as Rig).position = Vector3(6.4, 0, -3.4)
				cam_target = Vector3(6.4, 0.6, -3.4)
				open_shop("clinic")
			"survival_rescue":
				seed_rpg_demo()
				money = 20
				medical_debt = 0
				wounds = {"head": 30.0, "torso": 60.0, "arm": 45.0, "leg": 35.0}
				hero_e["bleed"] = true
				seed_hud_demo_events()
				respawn_hero()
			"quest_market", "quest_repair", "quest_bar":
				dlg_mask_text = true # 截图打码不泄露剧情
				var qspec: Array = {"quest_market": [Vector3(1.45, 0, -3.6), "npc:hong"],
					"quest_repair": [Vector3(-2.3, 0, -4.2), "npc:repair"],
					"quest_bar": [Vector3(16.8, 0, -19.2), "npc:ling"]}[hud_shot]
				(hero_e["rig"] as Rig).position = qspec[0]
				cam_target = Vector3(qspec[0].x, 0.6, qspec[0].z)
				open_dialogue(qspec[1])
			"quest_objective":
				dlg.flags["medicine_job"] = true
				dlg.quest_items["medicine_parcel"] = 1
				sync_story_objectives()
				seed_hud_demo_events()
				open_menu("quest")
			"battle_spawn", "battle_combat", "battle_branch":
				dlg_mask_text = true # 截图打码不泄露剧情
				(hero_e["rig"] as Rig).position = Vector3(-21.0, 0, -6.8)
				cam_target = Vector3(-21.3, 0.6, -10.6)
				cam_ortho = 7.2
				start_quest_battle("alley_brawl", "alley_fight")
				if hud_shot == "battle_combat":
					var qf := quest_enemies()
					apply_pose(hero_e, hero_moves()[0]["strike"])
					if qf.size() > 1:
						apply_pose(qf[0], pose_parry("claw"))
						apply_pose(qf[1], enemy_moves("claw")[0]["strike"])
					spawn_float(hero_e, "面", Color(1, 1, 1))
				elif hud_shot == "battle_branch":
					for qe in quest_enemies():
						qe["hp"] = 0.0
						qe["dead"] = true
						qe["state"] = "dead"
						qe["down_state"] = "unconscious"
						qe["wake_t"] = 9999.0
						qe["aggro"] = false
						start_death(qe, (hero_e["rig"] as Rig).position, {"move": "面"})
						update_death(qe, 10.0)
					finish_quest_battle("win")
					update_quest_battle() # 自动打开结果分支(打码)
			"civ_close", "civ_pano":
				# 路人群像: 闲逛路人排广场近景 / 全景自然站位
				var row_i := 0
				for n in npcs:
					if bool(n.get("wander", false)):
						if hud_shot == "civ_close":
							n["wander"] = false
							(n["rig"] as Rig).position = Vector3(-4.5 + row_i * 1.8, 0, 1.5 - (row_i % 2) * 1.6)
							(n["rig"] as Rig).rotation.y = 0.75
						row_i += 1
				if hud_shot == "civ_close":
					for ei in range(1, entities.size()):
						entities[ei]["parked"] = true
						(entities[ei]["rig"] as Rig).visible = false
						(entities[ei]["label"] as Label3D).visible = false
						(entities[ei]["bar"] as Label3D).visible = false
				(hero_e["rig"] as Rig).position = Vector3(3.2, 0, 2.6)
				cam_target = Vector3(0, 0.6, 0.6) if hud_shot == "civ_close" else Vector3(-2, 0.6, -2)
				cam_ortho = 7.5 if hud_shot == "civ_close" else 17.0
			"loot_panel", "loot_states", "loot_wake":
				seed_rpg_demo()
				medical_debt = 0
				var claw_s: Dictionary = entities[1]
				var spear_s: Dictionary = entities[2]
				(hero_e["rig"] as Rig).position = Vector3(0.2, 0, 1.6)
				cam_target = Vector3(0.4, 0.6, 0.4)
				(claw_s["rig"] as Rig).position = Vector3(-1.1, 0, 0.2)
				claw_s["hp"] = 0.0
				claw_s["dead"] = true
				claw_s["state"] = "dead"
				claw_s["down_state"] = "unconscious"
				claw_s["wake_t"] = 9999.0 # 截图摆位不立刻苏醒
				claw_s["bleed"] = false
				claw_s["carry"] = {"money": 34, "items": {"part": 3, "w_daggers": 1, "bandage": 1, "food_cake": 1}}
				sync_looted(claw_s)
				start_death(claw_s, (hero_e["rig"] as Rig).position, {"move": "面"})
				update_death(claw_s, 10.0)
				(spear_s["rig"] as Rig).position = Vector3(1.9, 0, -0.4)
				spear_s["hp"] = 0.0
				spear_s["dead"] = true
				spear_s["state"] = "dead"
				spear_s["down_state"] = "dead"
				spear_s["bleed"] = false
				start_death(spear_s, (hero_e["rig"] as Rig).position, {"move": "突刺", "heavy": true})
				update_death(spear_s, 10.0)
				update_down(claw_s, 0.01)
				update_down(spear_s, 0.01)
				if hud_shot == "loot_panel":
					open_loot_panel(claw_s)
				elif hud_shot == "loot_wake":
					claw_s["loot_wake_chance"] = 0.0
					wake_enemy(claw_s, "自然苏醒")
					(claw_s["rig"] as Rig).position = Vector3(-3.4, 0, 2.6)
					claw_s["flee_dest"] = EXIT_POINTS[0]
					claw_s["home"] = EXIT_POINTS[0]
					for i in 14:
						update_entity(claw_s, 0.05)
					spawn_float(claw_s, "苏醒撤退", Color(0.98, 0.82, 0.45))
					cam_target = Vector3(-1.4, 0.6, 1.2)
			"clinic_woman_crate":
				seed_rpg_demo()
				medical_debt = 0
				var doc_s := npc_by_key("npc:doctor")
				(doc_s["rig"] as Rig).position = Vector3(4.4, 0, -3.1)
				(doc_s["rig"] as Rig).rotation.y = 0.85 # 截图正面核对叉腰
				(hero_e["rig"] as Rig).position = Vector3(10.5, 0, 1.5)
				for ei2 in range(1, entities.size()):
					entities[ei2]["parked"] = true
					(entities[ei2]["rig"] as Rig).visible = false
					(entities[ei2]["label"] as Label3D).visible = false
					(entities[ei2]["bar"] as Label3D).visible = false
				game_t = PI / 4.0 # 白点脉冲高点便于截图核对
				update_container_markers()
				_apply_npc_idle(doc_s)
				cam_target = Vector3(4.6, 0.75, -3.7)
				cam_ortho = 4.3
			"oldman_back":
				seed_rpg_demo()
				medical_debt = 0
				var olds: Array = []
				for n4 in npcs:
					if str(n4.get("style", "")) == "oldman" \
							or str(n4.get("kind", "")) == "oldman":
						olds.append(n4)
				var rots := [0.85, 2.35, -2.30] # 正/侧后/背三角度
				for oi in range(mini(3, olds.size())):
					var on: Dictionary = olds[oi]
					(on["rig"] as Rig).position = Vector3(2.6 + oi * 1.7, 0, -2.6)
					(on["rig"] as Rig).rotation.y = rots[oi]
					(on["rig"] as Rig).visible = true
					_apply_npc_idle(on)
				(hero_e["rig"] as Rig).position = Vector3(10.5, 0, 1.5)
				for ei3 in range(1, entities.size()):
					entities[ei3]["parked"] = true
					(entities[ei3]["rig"] as Rig).visible = false
					(entities[ei3]["label"] as Label3D).visible = false
					(entities[ei3]["bar"] as Label3D).visible = false
				cam_target = Vector3(4.3, 0.8, -2.6)
				cam_ortho = 4.8
			"lowpoly_sample":
				seed_rpg_demo()
				medical_debt = 0
				var look_cfg := {"armor": Color("#4a4258"), "edge": Color("#7a7288"),
					"cloth": Color("#7a7288"), "pants": Color("#2e2c38"),
					"shoes": Color("#201e26"), "dark": Color("#201e26"),
					"accent": Color("#84c4bd"), "bulk": 0.95,
					"skin": Color("#e8c0a0"), "hair": Color("#1c1410"),
					"style": "civilian_m", "pouch": true}
				spawn_npc(Vector3(3.4, 0, -0.8), 0.8, look_cfg, "vendor")
				var cur_n: Dictionary = npcs[-1]
				var low_cfg := look_cfg.duplicate()
				low_cfg["lowpoly_sample"] = true
				spawn_npc(Vector3(5.2, 0, -0.8), 0.8, low_cfg, "vendor")
				var low_n: Dictionary = npcs[-1]
				_apply_npc_idle(cur_n)
				_apply_npc_idle(low_n)
				for pair in [[cur_n, "现行路人"], [low_n, "低边样件"]]:
					var tl := Label3D.new()
					tl.text = str(pair[1])
					tl.font = font
					tl.font_size = 64
					tl.pixel_size = 0.0020
					tl.modulate = Color(0.95, 0.92, 0.82)
					tl.outline_size = 8
					tl.outline_modulate = Color(0, 0, 0, 0.85)
					tl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
					tl.position = (pair[0]["rig"] as Rig).position + Vector3(0, 2.15, 0)
					add_child(tl)
				var cur_actor: Node3D = (cur_n["rig"] as Rig).visual_root
				var low_actor: Node3D = (low_n["rig"] as Rig).visual_root
				print("[lowpoly] current tris=", cur_actor.tri_count(),
					" parts=", cur_actor.part_count(),
					" low tris=", low_actor.tri_count(),
					" parts=", low_actor.part_count())
				(hero_e["rig"] as Rig).position = Vector3(10.5, 0, 1.5)
				for ei5 in range(1, entities.size()):
					entities[ei5]["parked"] = true
					(entities[ei5]["rig"] as Rig).visible = false
					(entities[ei5]["label"] as Label3D).visible = false
					(entities[ei5]["bar"] as Label3D).visible = false
				cam_target = Vector3(4.3, 0.9, -0.8)
				cam_ortho = 4.8
			"battle_shout":
				seed_rpg_demo()
				medical_debt = 0
				var g1: Dictionary = entities[1]
				var g2: Dictionary = entities[2]
				g1["faction"] = "gang"
				g2["faction"] = "guard"
				(g1["rig"] as Rig).position = Vector3(3.2, 0, -0.8)
				(g2["rig"] as Rig).position = Vector3(5.6, 0, -0.8)
				(g1["rig"] as Rig).rotation.y = 0.8
				(g2["rig"] as Rig).rotation.y = 0.8
				for ge2 in [g1, g2]:
					ge2["parked"] = false
					(ge2["rig"] as Rig).visible = true
					(ge2["label"] as Label3D).visible = true
				maybe_battle_shout(g1, true)
				maybe_battle_shout(g2, true)
				(hero_e["rig"] as Rig).position = Vector3(10.5, 0, 1.5)
				cam_target = Vector3(4.4, 0.9, -0.8)
				cam_ortho = 5.2
			"npc_separate":
				seed_rpg_demo()
				medical_debt = 0
				var trio: Array = []
				for n5 in npcs:
					if bool(n5.get("wander", false)):
						trio.append(n5)
				for ti in range(mini(3, trio.size())):
					var tn: Dictionary = trio[ti]
					(tn["rig"] as Rig).position = Vector3(4.4, 0, -1.6) # 先贴同一点
					(tn["rig"] as Rig).rotation.y = 0.85 + ti * 0.5
					(tn["rig"] as Rig).visible = true
				separate_npcs()
				for ti2 in range(mini(3, trio.size())):
					_apply_npc_idle(trio[ti2])
				(hero_e["rig"] as Rig).position = Vector3(10.5, 0, 1.5)
				for ei4 in range(1, entities.size()):
					entities[ei4]["parked"] = true
					(entities[ei4]["rig"] as Rig).visible = false
					(entities[ei4]["label"] as Label3D).visible = false
					(entities[ei4]["bar"] as Label3D).visible = false
				cam_target = Vector3(4.4, 0.8, -1.6)
				cam_ortho = 4.6
			"crime_container", "crime_warn", "crime_wanted":
				seed_rpg_demo()
				medical_debt = 0
				money = 200
				(hero_e["rig"] as Rig).position = Vector3(4.3, 0, -2.7)
				cam_target = Vector3(4.6, 0.6, -3.4)
				cam_ortho = 8.5
				if hud_shot == "crime_container":
					open_container(container_by_id("clinic_crate"))
				else:
					crime_incident = {"state": "approach", "witness": "诊所医生",
						"witness_key": "npc:doctor", "guard_trigger": "npc:guard",
						"owner": "夜诊所", "container_id": "clinic_crate",
						"stolen_money": 0, "stolen_items": {"bandage": 2},
						"value": 40, "fine": 60}
					crime_offenses = 1
					var doc := npc_by_key("npc:doctor")
					(doc["rig"] as Rig).position = Vector3(5.3, 0, -3.2)
					spawn_float(doc, "抓小偷！", Color(1.0, 0.45, 0.38))
					add_event("npc", "目击者诊所医生发现你偷窃，叫喊引来了守卫队长")
					if hud_shot == "crime_warn":
						var gd := npc_by_key("npc:guard")
						(gd["rig"] as Rig).position = Vector3(6.6, 0, -1.6)
						(gd["rig"] as Rig).rotation.y = atan2(4.3 - 6.6, -2.7 + 1.6)
						open_crime_warn()
					else:
						crime_refuse()
						var ge2 := crime_guard_entity()
						(ge2["rig"] as Rig).position = Vector3(7.4, 0, -0.8)
						spawn_float(ge2, "拒捕！", Color(1.0, 0.45, 0.38))
			"conflict_fight", "conflict_patrol":
				seed_rpg_demo()
				medical_debt = 0
				reset_conflict()
				(hero_e["rig"] as Rig).position = Vector3(-4.5, 0, 14.0)
				cam_target = Vector3(-10.0, 0.6, 11.0)
				cam_ortho = 9.0
				if hud_shot == "conflict_fight":
					conflict_phase = "fight"
					conflict_t = 5.0
					var spots := {"patrol0": Vector3(-12.6, 0, 9.8),
						"patrol1": Vector3(-12.4, 0, 12.6),
						"gang0": Vector3(-7.6, 0, 12.4),
						"gang1": Vector3(-7.8, 0, 9.6)}
					for ce in conflict_units:
						(ce["rig"] as Rig).position = spots[str(ce["conflict_id"])]
						ce["aggro"] = true
						ce["state"] = "combat"
						ce["target"] = conflict_nearest_opponent(ce)
						apply_pose(ce, pose_guard(str(ce["kind"])))
					conflict_assign_civilians()
					add_event("combat", "南街西段街区冲突打起来了，平民正在躲避")
				else:
					conflict_phase = "idle"
					var pspots := {"patrol0": Vector3(-13.0, 0, 11.0),
						"patrol1": Vector3(-16.0, 0, 14.5),
						"gang0": Vector3(-8.0, 0, 12.5),
						"gang1": Vector3(-15.0, 0, 16.5)}
					for ce2 in conflict_units:
						(ce2["rig"] as Rig).position = pspots[str(ce2["conflict_id"])]
						apply_pose(ce2, pose_daily(str(ce2["kind"])))
					add_event("npc", "南街西段巡查守卫与帮派成员对峙（可围观、介入或离开）")
			"growth_skills", "growth_char", "growth_event":
				seed_rpg_demo()
				weapon_skill = {"single": 18.4, "katana": 7.2, "daggers": 3.0}
				defense_skill = 12.6
				toughness_skill = 9.8
				hero_e["armor"] = equip_def_total()
				update_hero_prof()
				if hud_shot == "growth_event":
					add_event("quest", "熟练度提升：单手直刃 熟练（20.0）")
					add_event("npc", "被「爪刃混混」盯上")
					refresh_event_bar()
				else:
					open_menu("skills" if hud_shot == "growth_skills" else "char")
			"survival_debt":
				seed_rpg_demo()
				money = 42
				medical_debt = 128
				hero_e["hp"] = 120.0
				open_menu("char")
		refresh_hud()
	if hud_test:
		hud_audit()
	if event_test:
		event_audit()
	if bag_test:
		bag_audit()
	if menu_test:
		menu_audit()
	if font_test:
		font_audit()
	if survival_test:
		survival_audit()
	if dialogue_test:
		await dialogue_audit()
	if quest_test:
		await quest_audit()
	if growth_test:
		growth_audit()
	if trade_test:
		trade_audit()
	if loot_test:
		loot_audit()
	if battle_test:
		await battle_audit()
	if p34_test:
		await p34_audit()
	if p34b_test:
		await p34b_audit()
	if p34c_test:
		await p34c_audit()
	if retry_test:
		await retry_audit()
	if npc_test:
		await npc_audit()
	if mus_test:
		await mus_audit()
	if crime_test:
		await crime_audit()
	if conflict_test:
		await conflict_audit()
	if rumor_test:
		await rumor_audit()
	var rumor_shot := ""
	for a5 in OS.get_cmdline_user_args():
		if a5.begins_with("--rumorshot="):
			rumor_shot = a5.trim_prefix("--rumorshot=")
	if rumor_shot != "":
		await rumor_shot_setup(rumor_shot)
		get_tree().quit()
		return
	if clock_test:
		await clock_audit()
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
var hero_weapon := "single" # P2-4 开局廉价直刀 (单手直刃招式)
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
var medical_debt := 0 # P2收尾 医疗债务(无息,上限600,收入抵扣一半)
var last_rescue := {} # 最近战败结算 {fee,paid,debt_added}
var autosave_tick := 10.0
var parts := 0
var bandages := 2
var auto_suppress_t := 0.0 # v0.8 玩家点击地面/搜刮后的自动对峙抑制窗(撤退覆盖)
var auto_engage_count := 0
var gait_audit := {"sum": 0.0, "n": 0, "max": 0.0} # 支撑脚世界漂移速度采样(m/s)
var cam_target := Vector3(2.0, 0.6, -2.0)
var cam_ortho := 9.2
var game_t := 0.0
# P4-A 世界时钟: 独立于战斗/音效/尸体计时(game_t); 现实24分钟=游戏1天
# (1游戏小时=60现实秒, 1游戏分钟=1现实秒)。开局 2026-12-23 20:30 夜晚,
# 与夜市氛围一致且各店营业中。阅读对话暂停, 旅馆休息推进。
const CLOCK_START_MIN := 20.5 * 60.0
var world_day_offset := 0 # 相对开局日期的天数
var world_minutes := CLOCK_START_MIN # 当日分钟 0..1440
var clock_test := false
var schedule_tick := 1.0 # 作息低频评估计时(1秒); init_schedules已评估, 首帧不重复
var hud_clock_minute := -1 # HUD时钟上次显示的分钟键(按需刷新)
const CLOCK_RELOAD_MARKER := "user://ye_shi_clock_reload.json" # clocktest销毁重载场景验收标记
const CRIME_RELOAD_MARKER := "user://ye_shi_crime_reload.json" # crimetest追捕中销毁重载验收标记
var daylight_k := 0.0 # 0=深夜原美术 1=白天
var daylight_applied := -1.0
var light_base_energy := {} # Omni/Spot 原始能量, 白天调暗后恢复
var smoke_nodes := {} # 摊位烟汽 {bbq/noodle/egg: [particles]} 关门停
const SHOP_HOURS := { # [开, 关] 小时; 关<=开=跨午夜; [0,24]=24小时
	"clinic": [0.0, 24.0], "hotel": [0.0, 24.0],
	"weapon": [10.0, 24.0], "pawn": [12.0, 4.0], "cyber": [8.0, 2.0],
	"bar": [17.0, 3.0], "grocery": [7.0, 1.0], "drinks": [10.0, 2.0],
	"bbq": [17.0, 3.0], "repair": [9.0, 1.0], "noodle": [11.0, 3.0],
	"supply": [8.0, 24.0], "liquor": [16.0, 4.0], "egg": [15.0, 1.0]}
const SHOP_NAMES := {"weapon": "武器店", "pawn": "当铺", "hotel": "旅馆",
	"bar": "酒吧", "cyber": "义体维修", "metro": "地铁入口",
	"clinic": "夜诊所", "grocery": "杂货摊", "drinks": "饮料摊",
	"bbq": "串烧摊", "repair": "修理摊", "noodle": "面馆",
	"supply": "补给摊", "liquor": "酒水摊", "egg": "蛋烘糕推车"}
const SIGN_SHOP := {"串燒": "bbq", "修理": "repair", "麵館": "noodle",
	"補給": "supply", "酒水": "liquor", "飲料": "drinks", "雜貨": "grocery",
	"武器店": "weapon", "當舖": "pawn", "酒吧": "bar", "義體維修": "cyber",
	"夜診所": "clinic", "旅館": "hotel", "幹館": "hotel"}
var demo := false
var demo_step := 0
var demo_t := 0.0
var capture_dir := ""
var capture_acc := 0.0
var capture_idx := 0
var shot_mode := ""
var shot_weapon := ""
var shot_bandage_t := 1.4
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
# S1 环境音: 独立 Ambience 总线, 手动距离增益(听音原点=玩家), 区域3秒交叉淡化
var amb_volume := 0.70 # 设置滑杆 0..1, 默认70%, 存档保存
var amb_duck_db := 0.0 # 对话 ducking 当前值 (目标 -6dB / 恢复0, 1秒渐变)
var amb_sources: Array = [] # {id,player,gain_db,radius,pos,zone,cur(线性),local}
var amb_weld_t := 14.0 # 义体维修焊接随机 20-45s (首次14s内)
var amb_creak_t := 18.0 # 废楼金属吱响随机 25-70s (首次18s内)
var amb_active_local := 0 # 当前有声局部声源数 (上限6)
var amb_slider: HSlider
var amb_vol_label: Label
var amb_test := false
# S2 动态音乐: 独立 Music 总线默认45%, 两播放器交叉淡化只播一首
var music_volume := 0.45
var music_slider: HSlider
var music_vol_label: Label
var music_players: Array = []
var music_streams := {}
var music_state := "quiet" # quiet/explore/tension/combat
var music_track := ""
var music_cur_idx := 0
var music_levels := [0.0, 0.0] # 两播放器线性电平
var music_pos := {"explore": 0.0, "tension": 0.0, "combat": 0.0}
var music_explore_wait := 4.5 # 新进游戏等3-6秒渐入
var music_explore_t := 0.0
var music_explore_finished := false # 完整播完标记: 下次从0秒, 不被_switch保存位置覆盖
var music_combat_hold := 0.0
var music_switch_cd := 0.0
var music_duck_db := 0.0
var music_dlg_t := 0.0
var mus_test := false
var mus_demo := false
var mus_demo_step := 0
var mus_demo_t := 0.0
var p34_test := false
var p34b_test := false
var p34c_test := false
var retry_test := false
var npc_test := false
var npc_sim_fast := false # npctest加速模拟跳过姿势求解(只验移动/卡位)
var touch_scrolls: Array = [] # 已注册触屏拖动滚动区
var scroll_drag_ref: ScrollContainer = null
var scroll_drag_start := Vector2.ZERO
var scroll_dragging := false
var scroll_disabled_btns: Array = []
var amb_demo := false
var amb_demo_step := 0
var amb_demo_t := 0.0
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
var cam_zoom := 1.0 # 0.7-1.8x, ortho=9.2/zoom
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
var hud_test := false
var hud_shot := ""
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
	var base := pose_base()
	var p := pose_base()
	p.merge(over, true)
	# v0.12fix5 根修战斗穿模/头留原地: 招式只写 hips 位移+torso_rot 扭转,
	# 未写的 torso/head/双肩曾停在 pose_base 原地, 躯干模型转走而头/肩
	# 关节不跟 -> 头身分离、肩臂穿胸、髋关节与骨盆脱节。现未显式写的
	# 依赖关节一律由 hips 位移 + torso 旋转派生联动 (显式写的姿态如
	# 戒备/格挡/包扎不受影响):
	var hips_d: Vector3 = (p["hips"] as Vector3) - (base["hips"] as Vector3)
	if not over.has("torso"):
		p["torso"] = (base["torso"] as Vector3) + hips_d
	var rot_d := Basis.from_euler(p.get("torso_rot", Vector3.ZERO)) \
		* Basis.from_euler(base["torso_rot"]).inverse()
	var pivot: Vector3 = p["torso"]
	for kk in ["head", "sh_r", "sh_l"]:
		if not over.has(kk):
			p[kk] = pivot + rot_d * ((base[kk] as Vector3) - (base["torso"] as Vector3))
	if not over.has("head_rot"):
		# 头随躯干转一部分, 其余靠颈部代偿保持视线朝敌 (不全跟不僵)
		p["head_rot"] = (base["head_rot"] as Vector3) \
			+ ((p.get("torso_rot", Vector3.ZERO) as Vector3) - (base["torso_rot"] as Vector3)) * 0.35
	for kk in ["hip_r", "hip_l"]:
		if not over.has(kk):
			p[kk] = (base[kk] as Vector3) + hips_d
	return p

## v0.12fix5 上身联动叠加: 运行时给姿态加 hips 位移/torso 扭转时
## (攻击蓄势扭腰/收招过冲/闪避/呼吸/刹步/受击), 头/双肩/双臂/双手/
## 武器握点必须同变换跟随, 只改 hips+torso_rot 就是头留原地穿模根源。
## 膝/踝留原地钉住 (脚不滑), 髋关节只跟 hips 平移。
func _follow_upper(p: Dictionary, hips_d: Vector3, rot_d_euler: Vector3) -> Dictionary:
	var pivot: Vector3 = p.get("torso", Vector3(0, 1.05, 0.03))
	var rot_d := Basis.from_euler(rot_d_euler)
	for kk in ["torso", "head", "sh_r", "sh_l", "el_r", "el_l", "wr_r", "wr_l", "grip", "grip2"]:
		if p.has(kk):
			p[kk] = pivot + hips_d + rot_d * ((p[kk] as Vector3) - pivot)
	for kk in ["hip_r", "hip_l"]:
		if p.has(kk):
			p[kk] = (p[kk] as Vector3) + hips_d
	if p.has("hips"):
		p["hips"] = (p["hips"] as Vector3) + hips_d
	if p.has("torso_rot"):
		p["torso_rot"] = (p["torso_rot"] as Vector3) + rot_d_euler
	if p.has("head_rot"):
		p["head_rot"] = (p["head_rot"] as Vector3) + rot_d_euler * 0.35
	for kk in ["blade_dir", "blade_dir2"]:
		if p.has(kk):
			p[kk] = rot_d * (p[kk] as Vector3)
	return p

func switch_weapon(kind: String, silent := false) -> void:
	if not WEAPON_STATS.has(kind) or hero_e.is_empty():
		return
	hero_weapon = kind
	var rig: Rig = hero_e["rig"]
	for k in hero_weapon_nodes.keys():
		for n in hero_weapon_nodes[k]:
			if n != null:
				(n as Node3D).visible = k == kind # 日常/包扎背负可见, 不消失
	if hero_scabbard != null: hero_scabbard.visible = kind in ["katana", "single"] # 阔剑巨刃斜背裸刃无窄鞘
	rig.sword = hero_weapon_nodes[kind][0]
	rig.dagger2 = hero_weapon_nodes[kind][1]
	rig.weapon = {"katana": 1, "spear": 5, "daggers": 4, "great": 1, "single": 2, "shield": 3}[kind]
	hero_e["maai"] = float(WEAPON_STATS[kind]["maai"])
	hero_e["atk_range"] = float(WEAPON_STATS[kind]["atk_range"])
	hero_e["reach"] = float(WEAPON_STATS[kind]["reach"])
	hero_e["turn"] = float(WEAPON_STATS[kind]["turn"])
	hero_e["range"] = float(WEAPON_STATS[kind]["maai"])
	if hero_e["act"].is_empty() and hero_e["state"] != "bandage":
		apply_pose(hero_e, pose_guard("hero") if guard_hold(hero_e) else pose_daily("hero"))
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

## 日常放松站姿: 双脚错开膝微弯, 双臂自然垂放微弯, 武器背负 (非战斗)
## Hao: 待机站立膝盖不需要如此弯曲。旧髋高0.87是下蹲高度, 髋踝距
## 0.77远小于腿骨长0.88, IK强制膝盖深弯40度。站立髋高对齐
## stand_pose 0.96-0.97, 髋踝距约0.86, 膝只微弯约15度; 进架势
## 时自然沉髋下蹲。双脚错开幅度同步收小, 脚在髋下。
func pose_daily(kind: String) -> Dictionary:
	return P({"hips": Vector3(0, 0.97, 0), "torso": Vector3(0, 1.14, 0.01), "head": Vector3(0, 1.61, 0.03),
		"torso_rot": Vector3(0.03, 0.06, 0.01), "head_rot": Vector3(0.02, -0.04, 0),
		"sh_r": Vector3(0.24, 1.50, 0), "el_r": Vector3(0.31, 1.18, 0.04), "wr_r": Vector3(0.27, 0.90, 0.10),
		"sh_l": Vector3(-0.24, 1.50, 0), "el_l": Vector3(-0.31, 1.18, 0.04), "wr_l": Vector3(-0.27, 0.90, 0.10),
		"hip_r": Vector3(0.11, 0.95, 0.01), "knee_r": Vector3(0.14, 0.55, 0.07), "ank_r": Vector3(0.15, 0.09, 0.09),
		"hip_l": Vector3(-0.11, 0.95, -0.01), "knee_l": Vector3(-0.15, 0.54, -0.01), "ank_l": Vector3(-0.16, 0.09, -0.07),
		"grip": Vector3(0.27, 0.90, 0.10), "blade_dir": Vector3(0, -1, 0.2),
		"grip2": Vector3(-0.27, 0.90, 0.10), "blade_dir2": Vector3(0, -1, 0.2)})

## 武器收纳位 (grip, dir) 武侠背法 (Hao: 参考武侠, 覆盖上一轮规格):
## 太刀武士别刀左腰 (柄倾斜朝前/鞘朝后贴髋/刃口朝上); 直刃斜背柄越右肩
## 刃斜向下至对侧腰); 长矛折叠两段斜背枪尖朝上越肩; 双匕腰后交叉柄
## 朝上外露反手可拔; 大刀斜背柄越肩 (大刀队背刀式); 剑盾盾背背上+
## 剑佩左腰剑柄朝前鞘朝后 (古佩剑式). 折叠长矛/防爆盾款式保留.
func stow_mount(e: Dictionary, second: bool, p: Dictionary) -> Array:
	var raw := _stow_mount_raw(e, second, p)
	var wk0 := hero_weapon if e["kind"] == "hero" else str(e["kind"])
	if wk0 == "claw":
		return raw # 爪刃挂前臂, 已随关节走
	# 背负位随髋部升降/前后移: 蹲下包扎时武器贴身下沉, 不悬在头顶
	var hips_p: Vector3 = p.get("hips", Vector3(0, 0.88, 0))
	return [(raw[0] as Vector3) + Vector3(0, hips_p.y - 0.88, hips_p.z), raw[1]]

func _stow_mount_raw(e: Dictionary, second: bool, p: Dictionary) -> Array:
	var wk := hero_weapon if e["kind"] == "hero" else str(e["kind"])
	if second:
		match wk:
			"daggers": # 左匕腰背交叉: 上移贴腰背, 柄在左腰背上露, 刃浅斜交叉至右腰
				return [Vector3(-0.15, 1.20, -0.23), Vector3(0.74, -0.62, -0.10)]
			"shield": # 长方形防爆盾背在背上, 盾面朝后
				return [Vector3(0, 1.18, -0.27), Vector3(0, 0.10, -0.99)]
			"claw":
				var el: Vector3 = p.get("el_l", Vector3(-0.31, 1.08, 0))
				var wr: Vector3 = p.get("wr_l", Vector3(-0.27, 0.80, 0.10))
				return [el.lerp(wr, 0.45) + Vector3(0, 0, -0.07), (el - wr).normalized()]
			_: return [Vector3(0, 1.20, -0.24), Vector3(0, 1, -0.2)]
	match wk:
		"katana": # 武士别刀: 左腰侧, 柄倾斜朝前, 鞘/刃朝后贴髋, 刃口朝上
			return [Vector3(-0.26, 0.99, 0.05), Vector3(-0.30, -0.15, -0.94)]
		"single": # 单手直刃同负剑式斜背, 柄越右肩
			return [Vector3(0.16, 1.40, -0.26), Vector3(-0.38, -0.91, -0.10)]
		"daggers": # 右匕腰背交叉: 上移贴腰背, 柄在右腰背上露, 刃浅斜交叉至左腰
			return [Vector3(0.15, 1.20, -0.23), Vector3(-0.74, -0.62, -0.10)]
		"spear": # 折叠两段斜背, 枪尖朝上越右肩 (上段折回平行)
			return [Vector3(0.02, 1.18, -0.28), Vector3(-0.30, -0.94, -0.10)] # 铰链在下, 折回上段枪尖朝上越肩
		"great": # 大刀斜背: 柄越右肩更高, 宽刃斜向下至左腰
			return [Vector3(0.19, 1.46, -0.27), Vector3(-0.42, -0.89, -0.10)]
		"shield": # 剑佩左腰: 剑柄朝前, 鞘/刃朝后贴髋 (古佩剑)
			return [Vector3(-0.27, 0.99, 0.10), Vector3(-0.12, -0.22, -0.97)]
		"claw":
			var el2: Vector3 = p.get("el_r", Vector3(0.31, 1.08, 0))
			var wr2: Vector3 = p.get("wr_r", Vector3(0.27, 0.80, 0.10))
			return [el2.lerp(wr2, 0.45) + Vector3(0, 0, -0.07), (el2 - wr2).normalized()]
		_:
			return [Vector3(0.17, 1.42, -0.26), Vector3(-0.40, -0.90, -0.10)]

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

## 脚掌滚动俯仰 (Hao走路录像根修): 支撑期脚跟落地(趾上翘-0.30)
## -> 全掌 -> 脚尖蹬离(趾下压+0.42); 摆动期勾脚尖防拖地渐回落地角。
## 旧版按cos(phase)摆与落脚时刻不对齐, 脚掌僵硬拍地。
func _foot_pitch(phase: float, offset: float, stance_frac: float) -> float:
	var u := fposmod(phase / TAU + offset, 1.0)
	if u < stance_frac:
		var k := u / stance_frac
		return lerpf(-0.30, 0.42, smoother(k))
	var k2 := (u - stance_frac) / (1.0 - stance_frac)
	return lerpf(0.42, -0.30, smoother(k2)) - sin(k2 * PI) * 0.18

func pose_walk(kind: String, phase: float, run: bool, amp := -1.0, step_dir := Vector2(0, 1), stance_frac := -1.0, guard := false) -> Dictionary:
	var s := sin(phase)
	var c := cos(phase)
	if amp < 0.0:
		amp = 0.44 if run else 0.35
	if stance_frac < 0.0:
		stance_frac = 0.34 if run else 0.44
	var lift := 0.20 if run else 0.13
	# 重心起伏: 每步一次, 支撑中期最高/双支撑最低 (旧abs(cos)尖点僵硬)
	var bob := -cos(phase * 2.0) * (0.032 if run else 0.018)
	var p := pose_guard(kind)
	if guard:
		# 架势步法: 上身/双臂/握持/刃向全部保持 pose_guard 原样不放下,
		# 髋沉在架势高度只随步微起伏 (不站直成日常行走), 双脚以架势
		# 站位为基点低抬滑步; 步向由 step_dir 给 (进退/侧移/后撤步)
		lift = 0.055
		bob = -cos(phase * 2.0) * 0.010
		var g_hips: Vector3 = p["hips"]
		var g_torso: Vector3 = p["torso"]
		var g_head: Vector3 = p["head"]
		p["hips"] = g_hips + Vector3(0, bob, 0)
		p["torso"] = g_torso + Vector3(0, bob, 0)
		p["head"] = g_head + Vector3(0, bob, 0)
		p["hip_r"] = (p["hip_r"] as Vector3) + Vector3(0, bob, 0)
		p["hip_l"] = (p["hip_l"] as Vector3) + Vector3(0, bob, 0)
		for kk in ["sh_r", "sh_l", "wr_r", "wr_l", "grip", "grip2"]:
			if p.has(kk):
				p[kk] = (p[kk] as Vector3) + Vector3(0, bob, 0)
		# 双臂随步微沉微晃但不离架势位 (握持点 grip 不动, 刃向不变)
		var gsway := s * 0.012
		p["el_r"] = (p["el_r"] as Vector3) + Vector3(0, bob * 0.6, gsway)
		p["el_l"] = (p["el_l"] as Vector3) + Vector3(0, bob * 0.6, -gsway)
		var base_r: Vector3 = p["ank_r"]
		var base_l: Vector3 = p["ank_l"]
		var gfr := _foot_cycle(phase, 0.0, amp, stance_frac, lift)
		var gfl := _foot_cycle(phase, 0.5, amp, stance_frac, lift)
		var gsd := step_dir.normalized() if step_dir.length() > 0.01 else Vector2(0, 1)
		p["ank_r"] = Vector3(base_r.x + gsd.x * gfr.x, gfr.y, base_r.z + gsd.y * gfr.x)
		p["ank_l"] = Vector3(base_l.x + gsd.x * gfl.x, gfl.y, base_l.z + gsd.y * gfl.x)
		p["knee_r"] = Vector3((p["knee_r"] as Vector3).x + gsd.x * gfr.x * 0.55, (p["knee_r"] as Vector3).y + gfr.z * 0.05, (p["knee_r"] as Vector3).z + gsd.y * gfr.x * 0.55)
		p["knee_l"] = Vector3((p["knee_l"] as Vector3).x + gsd.x * gfl.x * 0.55, (p["knee_l"] as Vector3).y + gfl.z * 0.05, (p["knee_l"] as Vector3).z + gsd.y * gfl.x * 0.55)
		p["foot_rot_r"] = Vector3(_foot_pitch(phase, 0.0, stance_frac) * 0.55, 0, 0)
		p["foot_rot_l"] = Vector3(_foot_pitch(phase, 0.5, stance_frac) * 0.55, 0, 0)
		return p
	# 骨盆重心转移: 支撑期重心移向支撑脚(sway), 骨盆侧倾+转腰,
	# 躯干/双肩反向微转与摆臂同相, 头部代偿保持视线稳 (旧版全无=僵硬平移)
	var sway_x := s * (0.045 if run else 0.038)
	var hips_y := (0.87 if run else 0.90) + bob # 髋降至腿长内, 膝能自然弯曲(旧0.93腿近直)
	var walk_torso_d: Vector3 = Vector3(sway_x * 0.55, 1.06 + bob, 0.06 if run else 0.03) - (p["torso"] as Vector3)
	p["hips"] = Vector3(sway_x, hips_y, 0)
	p["torso"] = Vector3(sway_x * 0.55, 1.06 + bob, 0.06 if run else 0.03)
	p["head"] = Vector3(sway_x * 0.35, 1.53 + bob * 0.8, 0.07)
	p["torso_rot"] = Vector3(0.14 if run else 0.07, c * 0.10, -s * 0.045)
	p["head_rot"] = Vector3(0.02, -c * 0.05, s * 0.02)
	p["sh_r"] = (p["sh_r"] as Vector3) + walk_torso_d + Vector3(0, 0, -c * 0.055)
	p["sh_l"] = (p["sh_l"] as Vector3) + walk_torso_d + Vector3(0, 0, c * 0.055)
	p["hip_r"] = Vector3(0.11 + sway_x, hips_y - 0.02, c * 0.035)
	p["hip_l"] = Vector3(-0.11 + sway_x, hips_y - 0.02, -c * 0.035)
	var fr := _foot_cycle(phase, 0.0, amp, stance_frac, lift)
	var fl := _foot_cycle(phase, 0.5, amp, stance_frac, lift)
	var sd := step_dir.normalized() if step_dir.length() > 0.01 else Vector2(0, 1)
	p["ank_r"] = Vector3(0.14 + sd.x * fr.x, fr.y, sd.y * fr.x)
	p["ank_l"] = Vector3(-0.14 + sd.x * fl.x, fl.y, sd.y * fl.x)
	# 膝极点: 摆动期屈膝前顶(fr.z), 支撑期微屈缓冲; IK按髋踝距定弯幅
	p["knee_r"] = (p["hip_r"] as Vector3).lerp(p["ank_r"], 0.48) + Vector3(0.015, 0.01, 0.05 + fr.z * 0.20)
	p["knee_l"] = (p["hip_l"] as Vector3).lerp(p["ank_l"], 0.48) + Vector3(-0.015, 0.01, 0.05 + fl.z * 0.20)
	p["foot_rot_r"] = Vector3(_foot_pitch(phase, 0.0, stance_frac), 0, 0)
	p["foot_rot_l"] = Vector3(_foot_pitch(phase, 0.5, stance_frac), 0, 0)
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
# A轮 Kenshi式: 招式按武器熟练度(0-100连续)逐步开放, 动作池26招不变
const MOVE_UNLOCK := {"面": 0.0, "小手": 0.0, "突刺": 8.0, "胴": 20.0,
	"摺上打手": 35.0, "切落": 55.0,
	"电弧突刺": 0.0, "长矛横扫": 8.0, "挑击": 25.0, "砸地": 50.0,
	"连刺": 0.0, "交叉割": 8.0, "旋身双刃": 25.0, "割喉": 50.0,
	"重刃横扫": 0.0, "屋顶劈": 8.0, "裂地横扫": 25.0, "剑柄锤击": 50.0,
	"直刺": 0.0, "绕腕刺": 8.0, "连续刺": 25.0, "飞身刺": 50.0,
	"盾击": 0.0, "盾缘斩": 8.0, "回旋砍": 25.0, "盾墙反推": 50.0,
	"爪击": 0.0, "双爪撕裂": 20.0, "横扫": 8.0}
const TIER_SKILL := [5.0, 25.0, 60.0] # 档位->代表熟练度(敌人/开发覆盖)
func _filter_moves(moves: Array, skill: float) -> Array:
	var out: Array = []
	for mv in moves:
		if float(MOVE_UNLOCK.get(mv["name"], 0.0)) <= skill:
			out.append(mv)
	return out if not out.is_empty() else moves.slice(0, 1)
func hero_moves() -> Array:
	match hero_weapon:
		"spear":
			return _filter_moves(spear_moves(), hero_skill_value())
		"daggers":
			return _filter_moves(dagger_moves(), hero_skill_value())
		"great":
			return _filter_moves(great_moves(), hero_skill_value())
		"single":
			return _filter_moves(single_moves(), hero_skill_value())
		"shield":
			return _filter_moves(shield_moves(), hero_skill_value())
	return _filter_moves(katana_moves(), hero_skill_value())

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
		], TIER_SKILL[enemy_prof])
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
	], TIER_SKILL[enemy_prof])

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
	# 后仰全上身联动: 头/肩/臂/武器随躯干一起后移, 不脱节
	p = _follow_upper(p, Vector3(0, 0.84, -0.08) - (p["hips"] as Vector3),
		Vector3(-0.22, 0.35, 0.18) - (p["torso_rot"] as Vector3))
	p["head_rot"] = Vector3(-0.28, -0.3, 0.1)
	return p

func pose_bandage() -> Dictionary:
	return pose_bandage_at(0.0)
## 蹲下包扎: 正常双脚蹲姿, 双手探到右小腿伤处缠绕, 武器收纳贴身
func pose_bandage_at(t: float) -> Dictionary:
	var a := t * 5.2
	# 伤处: 右小腿上段 (knee_r/ank_r 之间), 双手绕其小幅圆周交替缠绕
	var wound := Vector3(0.28, 0.32, 0.26)
	var wr_r := wound + Vector3(cos(a) * 0.075, sin(a) * 0.040, sin(a) * 0.065)
	var wr_l := wound + Vector3(cos(a + PI) * 0.075, sin(a + PI) * 0.040, sin(a + PI) * 0.065)
	# 正常双脚蹲姿: 双脚平踩地面、双膝外开前顶、髋沉到脚跟上方,
	# 躯干前倾约22度看向伤腿, 头抬起露脖子, 肘自然下垂双手到小腿。
	# (旧版左腿后伸跪地+躯干折叠52度+头埋肩里, 身体全错)
	return P({"hips": Vector3(0.04, 0.50, -0.10), "torso": Vector3(0.04, 0.70, 0.02),
		"head": Vector3(0.05, 1.14, 0.16),
		"torso_rot": Vector3(0.32, -0.12, 0.02), "head_rot": Vector3(0.38, 0.10, 0),
		"sh_r": Vector3(0.27, 0.94, 0.08), "el_r": Vector3(0.44, 0.66, 0.16), "wr_r": wr_r,
		"sh_l": Vector3(-0.19, 0.94, 0.08), "el_l": Vector3(-0.02, 0.64, 0.30), "wr_l": wr_l,
		"hip_r": Vector3(0.16, 0.48, -0.08), "knee_r": Vector3(0.34, 0.42, 0.28), "ank_r": Vector3(0.26, 0.09, 0.16),
		"hip_l": Vector3(-0.08, 0.48, -0.08), "knee_l": Vector3(-0.32, 0.42, 0.26), "ank_l": Vector3(-0.26, 0.09, 0.12),
		"foot_rot_r": Vector3.ZERO, "foot_rot_l": Vector3.ZERO,
		"grip": Vector3(0.40, 0.34, -0.10), "blade_dir": Vector3(0.30, -0.80, 0.50),
		"grip2": Vector3(-0.36, 0.32, -0.08), "blade_dir2": Vector3(-0.30, -0.80, 0.50)})

## v0.7 动作惯性: smootherstep 两端导数0 (起收不突然), 中段最快
func smoother(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return k * k * k * (k * (k * 6.0 - 15.0) + 10.0)

## 收招刹步姿态: 前脚踏出刹住/重心后沉/上身反拧卸力
func pose_brake(kind: String, dir_sign: float) -> Dictionary:
	var p := pose_guard(kind)
	p = _follow_upper(p, Vector3(0, -0.07, -0.05 * dir_sign), Vector3(0.10, -0.30 * dir_sign, 0.05))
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
	# v0.12fix5 头/双肩在躯干局部系插值再重构: 直线 lerp 在大扭腰招
	# (横扫/旋身 yaw 差1.8rad) 走弦线, 头肩陷进躯干/脱离肩线穿模
	if out.has("torso") and a.has("torso") and b.has("torso"):
		var ba := Basis.from_euler(a.get("torso_rot", Vector3.ZERO))
		var bb2 := Basis.from_euler(b.get("torso_rot", Vector3.ZERO))
		var bo := Basis.from_euler(out.get("torso_rot", Vector3.ZERO))
		for kk in ["head", "sh_r", "sh_l"]:
			if a.has(kk) and b.has(kk):
				var la: Vector3 = ba.inverse() * ((a[kk] as Vector3) - (a["torso"] as Vector3))
				var lb: Vector3 = bb2.inverse() * ((b[kk] as Vector3) - (b["torso"] as Vector3))
				out[kk] = (out["torso"] as Vector3) + bo * la.lerp(lb, k)
	if out.has("hips") and a.has("hips") and b.has("hips"):
		for kk in ["hip_r", "hip_l"]:
			if a.has(kk) and b.has(kk):
				var la2: Vector3 = (a[kk] as Vector3) - (a["hips"] as Vector3)
				var lb2: Vector3 = (b[kk] as Vector3) - (b["hips"] as Vector3)
				out[kk] = (out["hips"] as Vector3) + la2.lerp(lb2, k)
	return out

## v0.12fix5 双骨 IK: 肩/髋与腕/踝为真值, 肘/膝按固定骨长重算。
## 旧版肘/膝坐标手写绝对值, 躯干一扭肩点移位, 臂段被拉到0.5-0.76m
## 成面条穿模。骨长: 上臂0.33/前臂0.31, 大腿0.45/小腿0.43; 目标超出
## 臂展时两段等比拉长并保留弯曲, 不直成一根棍。极向取手写肘/膝方向。
func _ik_mid(a: Vector3, b: Vector3, authored: Vector3, l1: float, l2: float,
		fallback: Vector3, bend := 1.07) -> Vector3:
	var ray := b - a
	var d := ray.length()
	if d < 0.001:
		return authored
	var axis := ray / d
	var scale := maxf(1.0, d / (l1 + l2) * bend) # 超展等比拉长+留弯
	var ll1 := l1 * scale
	var ll2 := l2 * scale
	var x := (ll1 * ll1 - ll2 * ll2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(0.0, ll1 * ll1 - x * x))
	var pole := authored - (a + axis * x)
	pole = pole - axis * pole.dot(axis)
	if pole.length() < 0.02:
		pole = fallback - axis * fallback.dot(axis)
	if pole.length() < 0.001:
		pole = Vector3.DOWN - axis * axis.y
	return a + axis * x + pole.normalized() * h

func _solve_limbs(p: Dictionary, wk: String, drawn: bool) -> Dictionary:
	# 腕/踝超臂展封顶: 手写目标离肩最远1.05m, IK等比拉长成面条臂;
	# 封顶0.74m(判定reach数值不变, 只收视觉手位), 握点随腕同移不脱手
	for side in [["sh_r", "wr_r", "grip"], ["sh_l", "wr_l", "grip2"]]:
		if p.has(side[0]) and p.has(side[1]):
			var sh_p: Vector3 = p[side[0]]
			var wr_p: Vector3 = p[side[1]]
			var dd := sh_p.distance_to(wr_p)
			if dd > 0.74:
				var capped: Vector3 = sh_p + (wr_p - sh_p) * (0.74 / dd)
				if p.has(side[2]):
					p[side[2]] = (p[side[2]] as Vector3) + (capped - wr_p)
				p[side[1]] = capped
	for side2 in [["hip_r", "ank_r"], ["hip_l", "ank_l"]]:
		if p.has(side2[0]) and p.has(side2[1]):
			var hip_p: Vector3 = p[side2[0]]
			var ank_p: Vector3 = p[side2[1]]
			var dd2 := hip_p.distance_to(ank_p)
			if dd2 > 0.92:
				p[side2[1]] = hip_p + (ank_p - hip_p) * (0.92 / dd2)
	# 双手武器左手吸附杆/柄线: 旧手写 wr_l 离矛杆最远0.40m, 手悬空穿杆
	if drawn and p.has("grip") and p.has("blade_dir") and p.has("wr_l"):
		var gr: Vector3 = p["grip"]
		var dir_n: Vector3 = (p["blade_dir"] as Vector3).normalized()
		if wk == "spear":
			var t_along := clampf(((p["wr_l"] as Vector3) - gr).dot(dir_n), 0.28, 0.62)
			if p.has("sh_l"):
				while t_along > 0.10 and (p["sh_l"] as Vector3).distance_to(gr + dir_n * t_along) > 0.78:
					t_along -= 0.04 # 左手沿杆回收到臂展内, 不拉长成面条
			p["wr_l"] = gr + dir_n * t_along # 左手握杆前段
		elif wk in ["great", "katana"]:
			p["wr_l"] = gr - dir_n * 0.24 # 左手柄尾
			if wk == "katana" and p.has("wr_r"):
				p["wr_r"] = gr - dir_n * 0.07 # 右手近护手
	# 吸附后二次封顶 (柄尾手可能仍超展)
	for side3 in [["sh_r", "wr_r"], ["sh_l", "wr_l"]]:
		if p.has(side3[0]) and p.has(side3[1]):
			var sh3: Vector3 = p[side3[0]]
			var wr3: Vector3 = p[side3[1]]
			var dd3 := sh3.distance_to(wr3)
			if dd3 > 0.78:
				p[side3[1]] = sh3 + (wr3 - sh3) * (0.78 / dd3)
	if p.has("sh_r") and p.has("wr_r") and p.has("el_r"):
		p["el_r"] = _ik_mid(p["sh_r"], p["wr_r"], p["el_r"], 0.33, 0.31, Vector3(0.4, -0.6, -0.3))
	if p.has("sh_l") and p.has("wr_l") and p.has("el_l"):
		p["el_l"] = _ik_mid(p["sh_l"], p["wr_l"], p["el_l"], 0.33, 0.31, Vector3(-0.4, -0.6, -0.3))
	# 腿部留弯系数1.02(手臂1.07): 1.07使站立/架势膝盖强制深弯约40度
	# (Hao: 待机膝盖不需要如此弯曲), 1.02站立微弯约20度/架势屈膝约24度
	if p.has("hip_r") and p.has("ank_r") and p.has("knee_r"):
		p["knee_r"] = _ik_mid(p["hip_r"], p["ank_r"], p["knee_r"], 0.45, 0.43, Vector3(0.1, 0, 1), 1.02)
	if p.has("hip_l") and p.has("ank_l") and p.has("knee_l"):
		p["knee_l"] = _ik_mid(p["hip_l"], p["ank_l"], p["knee_l"], 0.45, 0.43, Vector3(-0.1, 0, 1), 1.02)
	return p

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
		# 躯干滞后扭转带头/肩/臂/握点同转, 不再只转躯干模型
		p = _follow_upper(p, Vector3(clampf(av * 0.008, -0.05, 0.05), 0, 0),
			Vector3(0, lag * 0.7, clampf(av * 0.012, -0.10, 0.10)))
	if str(e.get("kind", "")) == "hero": # 主角样板: 站位收窄, 膝自然微弯不劈腿
		for kk in ["ank_r", "ank_l", "knee_r", "knee_l"]:
			if p.has(kk):
				var vv: Vector3 = p[kk]
				p[kk] = Vector3(vv.x * 0.82, vv.y, vv.z) # 只收站宽, 纵深不缩(步幅匹配)
	e["pose"] = p_in # 存未收窄/未滞后的源姿态, blend 反馈不累积漂移
	var wk_solve: String = hero_weapon if str(e.get("kind", "")) == "hero" else str(e.get("kind", ""))
	p = _solve_limbs(p, wk_solve, float(e.get("draw_k", 1.0)) > 0.5 and not bool(e.get("dead", false))) # 倒地左手松开摊开, 不再吸附柄/杆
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
	# 收/拔过渡: draw_k 0=背负 1=持握, 位置/方向平滑插值不瞬移
	var dk := clampf(float(e.get("draw_k", 1.0)), 0.0, 1.0)
	rig.draw_k = dk
	if rig.sword and p.has("grip"):
		if dk >= 0.999:
			set_weapon(rig.sword, p["grip"], p["blade_dir"])
		else:
			var sm := stow_mount(e, false, p)
			set_weapon(rig.sword, (sm[0] as Vector3).lerp(p["grip"], dk),
				(sm[1] as Vector3).lerp(p["blade_dir"], dk).normalized())
			if e["kind"] == "hero" and hero_weapon == "great":
				rig.sword.rotate_object_local(Vector3.UP, (1.0 - dk) * 1.35) # 阔剑斜背刃面朝后可读宽
	if rig.sword and rig.sword.has_meta("fold_upper"):
		# 长矛折叠: draw_k 0=上段折回与下段平行斜背, 1=展开合并完整长矛
		var upper := rig.sword.get_meta("fold_upper") as Node3D
		upper.rotation.x = (1.0 - dk) * PI * 0.94
		upper.position = Vector3(0, 0.55, (1.0 - dk) * 0.075)
	if rig.dagger2 and p.has("grip2"):
		if dk >= 0.999:
			set_weapon(rig.dagger2, p["grip2"], p["blade_dir2"])
		else:
			var sm2 := stow_mount(e, true, p)
			set_weapon(rig.dagger2, (sm2[0] as Vector3).lerp(p["grip2"], dk),
				(sm2[1] as Vector3).lerp(p["blade_dir2"], dk).normalized())
	(e["actor"] as Node3D).pose_actor(rig)
	if e["kind"] == "hero" and hero_scabbard != null:
		# 刀鞘随髋三轴+躯干俯仰, 不只跟高度 (蹲/前倾不脱节)
		var tpitch := (p.get("torso_rot", Vector3.ZERO) as Vector3).x
		_hero_scabbard_pose((p.get("hips", Vector3(0, 0.88, 0)) as Vector3) - Vector3(0, 0.88, 0), tpitch)

## 刀鞘位: 太刀武士别刀鞘在左腰朝后贴髋 (与 stow_mount 太刀同线,
## 拔刀后空鞘留腰侧); 重刃/直刃斜背鞘用建模基准位.
func _hero_scabbard_pose(hips_off: Vector3, tpitch: float) -> void:
	if hero_weapon == "katana":
		var dir := Vector3(-0.30, -0.15, -0.94).normalized()
		hero_scabbard.position = Vector3(-0.26, 0.99, 0.05) + dir * 0.52 + hips_off
		hero_scabbard.quaternion = Quaternion(Vector3.RIGHT, tpitch * 0.35) * Quaternion(Vector3.UP, dir)
	else:
		hero_scabbard.position = hero_scabbard_base + hips_off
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
	# P2-3: 全部消息先分类过滤, 无意义消息(换武器/打法/倍速等)不入事件栏
	var c := classify_log(s)
	if c.is_empty():
		return
	add_event(str(c[0]), s, str(c[1]), float(c[2]), float(c[3]))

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
	# S1 独立总线 Master/Ambience/SFX/Music(预留), 只建一套不堆叠
	for bus_name in ["Ambience", "SFX", "Music"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var bi := AudioServer.bus_count - 1
			AudioServer.set_bus_name(bi, bus_name)
			AudioServer.set_bus_send(bi, "Master")
	apply_amb_bus()
	for i in range(20):
		var pl := AudioStreamPlayer.new()
		pl.bus = "SFX"
		add_child(pl)
		sfx_players.append(pl)
	sfx_ui_players = sfx_players
	print("[audio] variants=", total, " cats=", sfx_variants.size(), " bus_db=", AudioServer.get_bus_volume_db(0))
	build_ambience()
	build_music()

# ---------- S1 环境音 (Hao ZIP 9 OGG: 7循环+2随机, CC0, 见 assets/audio/ambience/LICENSE_SOURCES.md) ----------
# 声场: 夜市 market+wok / 暗巷 alley+city低 / 酒吧 bar / 诊所 clinic / 废楼 ventilation+creak随机
# 增益/半径以 ambience_manifest.json 为起点; 听音原点=玩家位置, 手动距离增益
func _amb_stream(file: String, loop_it: bool) -> AudioStream:
	var path := "res://assets/audio/ambience/" + file
	if not ResourceLoader.exists(path):
		return null
	var st: AudioStream = load(path)
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = loop_it
	return st

func build_ambience() -> void:
	if not amb_sources.is_empty():
		return # 只允许一套播放器, 重复进出不堆叠
	# id, file, gain_db(manifest), radius_m(0=2D分区/全局), pos, zone
	var defs := [
		["city", "city_bed_loop.ogg", -6.0, 0.0, Vector3.ZERO, "global"],
		["market", "market_murmur_loop.ogg", -3.0, 0.0, Vector3(-2, 0, -1), "market"],
		["alley", "alley_distant_loop.ogg", -10.0, 0.0, Vector3.ZERO, "alley"],
		["wok_bbq", "wok_sizzle_loop.ogg", -7.0, 9.0, Vector3(-6.3, 0, -5.0), "local"],
		["wok_noodle", "wok_sizzle_loop.ogg", -7.0, 9.0, Vector3(1.45, 0, -5.45), "local"],
		["bar", "bar_murmur_loop.ogg", -9.0, 11.0, Vector3(17.5, 0, -23.5), "local"],
		["clinic", "clinic_machine_loop.ogg", -9.0, 8.0, Vector3(6.4, 0, -5.5), "local"],
		["vent_north", "ventilation_loop.ogg", -7.0, 10.0, Vector3(-11, 0, -9), "local"],
		["vent_bar", "ventilation_loop.ogg", -7.0, 10.0, Vector3(12, 0, -24), "local"],
		["vent_ruin", "ventilation_loop.ogg", -7.0, 10.0, Vector3(-36, 0, 20), "local"],
		["weld", "repair_weld_oneshot.ogg", -9.0, 9.0, Vector3(27.5, 0, 13), "oneshot"],
		["creak", "ruin_metal_creak.ogg", -8.0, 16.0, Vector3(-36, 0, 20.5), "oneshot"],
	]
	for d in defs:
		var pl := AudioStreamPlayer.new()
		pl.bus = "Ambience"
		pl.stream = _amb_stream(str(d[1]), str(d[5]) != "oneshot")
		pl.volume_db = -60.0
		add_child(pl)
		amb_sources.append({"id": str(d[0]), "player": pl, "gain_db": float(d[2]),
			"radius": float(d[3]), "pos": d[4], "zone": str(d[5]), "cur": 0.0,
			"target": 0.0, "offset": 7.3 if str(d[0]) == "wok_noodle" else 0.0})
	print("[amb] sources=", amb_sources.size(), " bus=", AudioServer.get_bus_index("Ambience"))

func apply_amb_bus() -> void:
	var bi := AudioServer.get_bus_index("Ambience")
	if bi < 0:
		return
	if amb_volume <= 0.001:
		AudioServer.set_bus_mute(bi, true)
	else:
		AudioServer.set_bus_mute(bi, false)
		AudioServer.set_bus_volume_db(bi, linear_to_db(amb_volume) + amb_duck_db)

func amb_zone_weights(hp: Vector3) -> Dictionary:
	# 夜市中心 (-2,-1): 10m内全量, 22m外归零; 暗巷反向 (远离夜市越明显)
	var d_market := Vector2(hp.x + 2.0, hp.z + 1.0).length()
	var market_w := 1.0 - smoothstep(10.0, 22.0, d_market)
	var alley_w := smoothstep(13.0, 25.0, d_market)
	return {"market": market_w, "alley": alley_w, "d_market": d_market}

func amb_target_linear(src: Dictionary, hp: Vector3, zw: Dictionary) -> float:
	var base := db_to_linear(float(src["gain_db"]))
	match str(src["zone"]):
		"global":
			return base * (0.55 + 0.45 * float(zw["alley"])) # 暗巷 city 更明显, 夜市压低
		"market":
			return base * float(zw["market"])
		"alley":
			return base * float(zw["alley"])
		"local":
			var d: float = hp.distance_to(src["pos"])
			var r := float(src["radius"])
			if d >= r:
				return 0.0
			return base * pow(1.0 - d / r, 1.4) # 靠近明显, 边缘自然归零
	return 0.0

func update_ambience(delta: float) -> void:
	if amb_sources.is_empty() or hero_e.is_empty():
		return
	# 对话 ducking: 阅读对话 -6dB, 关闭1秒恢复 (打开约0.6秒降下)
	var duck_target := -6.0 if dlg_open else 0.0
	var rate := 10.0 if dlg_open else 6.0 # dB/秒, 恢复约1秒
	amb_duck_db = move_toward(amb_duck_db, duck_target, rate * delta)
	apply_amb_bus()
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	var zw := amb_zone_weights(hp)
	# 先算目标, 局部同时有声上限6 (取目标最大的6个, 其余停播)
	var locals: Array = []
	for src in amb_sources:
		if str(src["zone"]) == "oneshot":
			continue
		src["target"] = amb_target_linear(src, hp, zw)
		if str(src["zone"]) == "local" and float(src["target"]) > 0.004:
			locals.append(src)
	locals.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["target"]) > float(b["target"]))
	var allowed := {}
	for i in range(mini(6, locals.size())):
		allowed[str(locals[i]["id"])] = true
	amb_active_local = 0
	var k := 1.0 - exp(-delta / 1.0) # 约3秒交叉淡化 (tau=1s, 3tau≈95%)
	for src in amb_sources:
		if str(src["zone"]) == "oneshot":
			continue
		var tgt := float(src["target"])
		if str(src["zone"]) == "local" and not allowed.has(str(src["id"])):
			tgt = 0.0
		src["cur"] = lerpf(float(src["cur"]), tgt, k)
		var pl: AudioStreamPlayer = src["player"]
		var cur := float(src["cur"])
		if audio_unlocked and cur > 0.004:
			if not pl.playing:
				pl.play(float(src["offset"]))
			pl.volume_db = linear_to_db(maxf(cur, 0.0001))
			if str(src["zone"]) == "local":
				amb_active_local += 1
		elif pl.playing and cur <= 0.004:
			pl.stop() # 远距停播, 不空转
	# 随机偶发: 焊接 20-45s (义体维修12m内), 金属吱响 25-70s (废楼18m内), 离开不触发
	amb_weld_t -= delta
	if amb_weld_t <= 0.0:
		amb_weld_t = rng.randf_range(20.0, 45.0)
		if audio_unlocked and hp.distance_to(Vector3(26.6, 0, 13)) < 12.0:
			_play_amb_oneshot("weld", hp)
	amb_creak_t -= delta
	if amb_creak_t <= 0.0:
		amb_creak_t = rng.randf_range(25.0, 70.0)
		if audio_unlocked and hp.distance_to(Vector3(-34.5, 0, 21.5)) < 18.0:
			_play_amb_oneshot("creak", hp)

func _play_amb_oneshot(id: String, hp: Vector3) -> void:
	for src in amb_sources:
		if str(src["id"]) == id:
			var d: float = hp.distance_to(src["pos"])
			var r := float(src["radius"])
			var lin := db_to_linear(float(src["gain_db"])) * pow(clampf(1.0 - d / (r * 1.6), 0.0, 1.0), 1.2)
			if lin <= 0.004:
				return
			var pl: AudioStreamPlayer = src["player"]
			pl.volume_db = linear_to_db(lin)
			pl.play()
			return

# ---------- S2 动态音乐 (3 OGG CC0, 见 assets/audio/music/LICENSE_SOURCES.md) ----------
# 探索不常驻: 完整播放后安静30-75s; 废楼/高危区 tension 低音量;
# 真实交战才 combat; 对话 -10dB; 结束等5s确认再淡回环境音
const MUSIC_DEFS := {
	"explore": ["explore_electric_city.ogg", -8.0, 76.8],
	"tension": ["tension_shadows.ogg", -12.0, 153.6],
	"combat": ["combat_electric_city.ogg", -5.0, 115.2],
}

func build_music() -> void:
	if not music_players.is_empty():
		return
	for track in MUSIC_DEFS.keys():
		var path := "res://assets/audio/music/" + str(MUSIC_DEFS[track][0])
		if ResourceLoader.exists(path):
			var st: AudioStream = load(path)
			if st is AudioStreamOggVorbis:
				(st as AudioStreamOggVorbis).loop = true
			music_streams[track] = st
	for i in range(2):
		var pl := AudioStreamPlayer.new()
		pl.bus = "Music"
		pl.volume_db = -60.0
		add_child(pl)
		music_players.append(pl)
	apply_music_bus()
	print("[music] tracks=", music_streams.size(), " players=", music_players.size())

func apply_music_bus() -> void:
	var bi := AudioServer.get_bus_index("Music")
	if bi < 0:
		return
	if music_volume <= 0.001:
		AudioServer.set_bus_mute(bi, true)
	else:
		AudioServer.set_bus_mute(bi, false)
		AudioServer.set_bus_volume_db(bi, linear_to_db(music_volume) + music_duck_db)

func _music_in_combat() -> bool:
	if hero_e.is_empty() or hero_e["dead"]:
		return false
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	for e in entities:
		if int(e.get("team", 1)) == 0 or e["dead"] or e.get("parked", false) \
				or bool(e.get("freed", false)):
			continue
		# 真实交战: 已仇恨锁定主角且近距, 或主角正在攻击该目标
		# 远处红名/看见敌人不触发
		var d: float = hp.distance_to((e["rig"] as Rig).position)
		if bool(e.get("aggro", false)) and e.get("target", null) == hero_e and d < 12.0:
			return true
		if hero_e.get("target", null) == e and str(hero_e.get("state", "")) == "combat" and d < 6.0:
			return true
	return false

func _music_in_danger(hp: Vector3) -> bool:
	# 废楼院落 + 西南废墟高危区; 正常夜市不播 tension
	if hp.distance_to(Vector3(-34.5, 0, 21.5)) < 15.0:
		return true
	if hp.x < -26.0 and hp.z > 10.0:
		return true
	return false

func _music_switch(track: String) -> void:
	if track == music_track:
		return
	# 保存当前曲位置 (tension/explore 跨边界/被战斗打断续播不从头);
	# 但探索曲完整播完时位置必须归零, 不能被此处覆盖回曲末
	if music_track != "" and (music_players[music_cur_idx] as AudioStreamPlayer).playing:
		if music_track == "explore" and music_explore_finished:
			music_pos["explore"] = 0.0
		else:
			music_pos[music_track] = (music_players[music_cur_idx] as AudioStreamPlayer).get_playback_position()
	music_track = track
	music_switch_cd = 2.0
	if track == "":
		return
	var other := 1 - music_cur_idx
	var pl: AudioStreamPlayer = music_players[other]
	pl.stream = music_streams.get(track)
	pl.volume_db = -60.0
	music_levels[other] = 0.0
	if audio_unlocked and pl.stream != null:
		pl.play(float(music_pos.get(track, 0.0)))
	music_cur_idx = other
	if track == "explore":
		music_explore_t = float(music_pos.get("explore", 0.0))
		if music_explore_finished:
			music_explore_t = 0.0
			music_pos["explore"] = 0.0
			music_explore_finished = false

func update_music(delta: float) -> void:
	if music_players.is_empty() or hero_e.is_empty():
		return
	music_switch_cd = maxf(0.0, music_switch_cd - delta)
	# 对话 ducking -10dB (2秒内降下, 关后慢慢恢复)
	var duck_target := -10.0 if dlg_open else 0.0
	music_duck_db = move_toward(music_duck_db, duck_target,
		(5.0 if dlg_open else 3.5) * delta)
	apply_music_bus()
	if dlg_open:
		music_dlg_t += delta
	else:
		music_dlg_t = 0.0
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	var fighting := _music_in_combat()
	if fighting:
		music_combat_hold = 5.0 # 结束等5s确认无持续战斗
		music_explore_wait = maxf(music_explore_wait, 10.0) # 战后先安静回环境音
	else:
		music_combat_hold = maxf(0.0, music_combat_hold - delta)
	var want := "quiet"
	if hero_e["dead"]:
		want = "quiet" # 失败音乐快速渐出交诊所环境音
		music_explore_wait = maxf(music_explore_wait, 12.0)
	elif fighting or music_combat_hold > 0.0:
		want = "combat"
	elif _music_in_danger(hp):
		want = "tension"
	elif music_state == "explore":
		music_explore_t += delta
		if music_explore_t >= float(MUSIC_DEFS["explore"][2]):
			want = "quiet"
			music_explore_wait = rng.randf_range(30.0, 75.0)
			music_pos["explore"] = 0.0
			music_explore_finished = true # 完整播完: 静默后从0秒重播
		else:
			want = "explore"
	else:
		if not dlg_open:
			music_explore_wait -= delta
		want = "explore" if music_explore_wait <= 0.0 else "quiet"
	# 长篇阅读: 对话超45s自动结束音乐留环境声
	if dlg_open and music_dlg_t > 45.0 and want == "explore":
		want = "quiet"
		music_explore_wait = maxf(music_explore_wait, 20.0)
	if want != music_state and (music_switch_cd <= 0.0 or want == "combat"):
		music_state = want
		_music_switch("" if want == "quiet" else want)
	# 交叉淡化: 当前曲目标电平, 另一播放器淡出停播
	for i in range(2):
		var pl: AudioStreamPlayer = music_players[i]
		var tgt := 0.0
		if i == music_cur_idx and music_track != "":
			tgt = db_to_linear(float(MUSIC_DEFS[music_track][1]))
			if music_state == "explore" and music_explore_t > float(MUSIC_DEFS["explore"][2]) - 3.0:
				tgt *= clampf((float(MUSIC_DEFS["explore"][2]) - music_explore_t) / 3.0, 0.0, 1.0)
		var tau := 0.45 if (music_state == "combat" and tgt > float(music_levels[i])) else 1.0
		if hero_e["dead"]:
			tau = 0.3
		music_levels[i] = lerpf(float(music_levels[i]), tgt, 1.0 - exp(-delta / tau))
		var lv := float(music_levels[i])
		if audio_unlocked and lv > 0.004:
			if not pl.playing and pl.stream != null:
				pl.play(float(music_pos.get(music_track, 0.0)) if i == music_cur_idx else 0.0)
			pl.volume_db = linear_to_db(maxf(lv, 0.0001))
		elif pl.playing and lv <= 0.004:
			pl.stop()

func music_snapshot() -> Dictionary:
	var playing := 0
	for pl in music_players:
		if (pl as AudioStreamPlayer).playing:
			playing += 1
	return {"state": music_state, "track": music_track, "playing": playing,
		"level": float(music_levels[music_cur_idx]), "duck": music_duck_db,
		"wait": music_explore_wait}

func amb_snapshot() -> Dictionary:
	var out := {}
	for src in amb_sources:
		out[str(src["id"])] = float(src["cur"])
	return out


# S1 验收: 五声场参数不同/渐变连续/对话ducking/音量保存往返/63拟音仍在
var amb_test_step := 0
var amb_test_t := 0.0
var amb_test_fails: Array = []
var amb_test_snaps := {}
var amb_test_prev_cur := -1.0
var amb_test_max_jump := 0.0

func _amb_check(name: String, ok: bool, detail: String) -> void:
	print("[ambtest] ", name, " ", "PASS" if ok else "FAIL", " ", detail)
	if not ok:
		amb_test_fails.append(name)

func amb_test_update(delta: float) -> void:
	amb_test_t += delta
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	# 渐变连续性采样: market 线性增益单帧变化不应跳变
	var snap0 := amb_snapshot()
	if amb_test_prev_cur >= 0.0:
		amb_test_max_jump = maxf(amb_test_max_jump, absf(float(snap0.get("market", 0.0)) - amb_test_prev_cur) / maxf(delta, 0.001)) # 每秒变化率
	amb_test_prev_cur = float(snap0.get("market", 0.0))
	match amb_test_step:
		0:
			if amb_test_t > 0.3:
				unlock_audio()
				_park_all_foes()
				var total := 0
				for cat in sfx_variants.keys():
					total += (sfx_variants[cat] as Array).size()
				_amb_check("foley63", total == 63 and sfx_variants.size() == 16, "total=%d cats=%d" % [total, sfx_variants.size()])
				_amb_check("buses", AudioServer.get_bus_index("Ambience") >= 0 and AudioServer.get_bus_index("SFX") >= 0 and AudioServer.get_bus_index("Music") >= 0, "amb=%d sfx=%d music=%d" % [AudioServer.get_bus_index("Ambience"), AudioServer.get_bus_index("SFX"), AudioServer.get_bus_index("Music")])
				_amb_check("sources12", amb_sources.size() == 12, "n=%d" % amb_sources.size())
				var loops_ok := true
				for src in amb_sources:
					var st: AudioStream = (src["player"] as AudioStreamPlayer).stream
					if st == null:
						loops_ok = false
					elif str(src["zone"]) != "oneshot" and st is AudioStreamOggVorbis and not (st as AudioStreamOggVorbis).loop:
						loops_ok = false
				_amb_check("loops_loaded", loops_ok, "")
				(hero_e["rig"] as Rig).position = Vector3(6.4, 0, -3.4) # 诊所
				amb_test_step = 1; amb_test_t = 0.0
		1:
			if amb_test_t > 3.5:
				amb_test_snaps["clinic"] = amb_snapshot()
				(hero_e["rig"] as Rig).position = Vector3(-4.0, 0, -2.0) # 夜市摊群
				amb_test_step = 2; amb_test_t = 0.0
		2:
			if amb_test_t > 3.5:
				amb_test_snaps["market"] = amb_snapshot()
				(hero_e["rig"] as Rig).position = Vector3(17.5, 0, -21.6) # 酒吧门前
				amb_test_step = 3; amb_test_t = 0.0
		3:
			if amb_test_t > 3.5:
				amb_test_snaps["bar"] = amb_snapshot()
				(hero_e["rig"] as Rig).position = Vector3(-19.5, 0, 20.0) # 西南暗巷
				amb_test_step = 4; amb_test_t = 0.0
		4:
			if amb_test_t > 3.5:
				amb_test_snaps["alley"] = amb_snapshot()
				(hero_e["rig"] as Rig).position = Vector3(-33.0, 0, 21.5) # 废墟院落
				amb_test_step = 5; amb_test_t = 0.0
		5:
			if amb_test_t > 3.5:
				amb_test_snaps["ruin"] = amb_snapshot()
				var c: Dictionary = amb_test_snaps["clinic"]
				var m: Dictionary = amb_test_snaps["market"]
				var b: Dictionary = amb_test_snaps["bar"]
				var a: Dictionary = amb_test_snaps["alley"]
				var r: Dictionary = amb_test_snaps["ruin"]
				_amb_check("clinic_field", float(c["clinic"]) > 0.10 and float(c["bar"]) < 0.01, "clinic=%.3f bar=%.3f" % [c["clinic"], c["bar"]])
				_amb_check("market_field", float(m["market"]) > 0.45 and float(m["wok_bbq"]) > 0.03 and float(m["alley"]) < 0.05, "market=%.3f wok=%.3f alley=%.3f" % [m["market"], m["wok_bbq"], m["alley"]])
				_amb_check("bar_field", float(b["bar"]) > 0.08 and float(b["market"]) < 0.20, "bar=%.3f market=%.3f" % [b["bar"], b["market"]])
				_amb_check("alley_field", float(a["alley"]) > 0.12 and float(a["market"]) < 0.05 and float(a["city"]) > 0.20, "alley=%.3f market=%.3f city=%.3f" % [a["alley"], a["market"], a["city"]])
				_amb_check("ruin_field", float(r["vent_ruin"]) > 0.05 and float(r["market"]) < 0.02, "vent=%.3f market=%.3f" % [r["vent_ruin"], r["market"]])
				_amb_check("fade_continuous", amb_test_max_jump < 0.85, "max_rate=%.3f/s (tau=1s指数渐变, 无阶跃)" % amb_test_max_jump)
				_amb_check("local_cap6", amb_active_local <= 6, "active_local=%d" % amb_active_local)
				# 对话 ducking
				(hero_e["rig"] as Rig).position = Vector3(-4.0, 0, -2.0)
				open_dialogue("npc:doctor")
				amb_test_step = 6; amb_test_t = 0.0
		6:
			if amb_test_t > 1.2:
				_amb_check("ducking_on", dlg_open and amb_duck_db < -5.5, "duck=%.2fdB" % amb_duck_db)
				close_dialogue()
				amb_test_step = 7; amb_test_t = 0.0
		7:
			if amb_test_t > 1.3:
				_amb_check("ducking_recover", amb_duck_db > -0.5, "duck=%.2fdB" % amb_duck_db)
				# 音量设置保存往返: 设35%存档, 改回70后读档应恢复35
				amb_volume = 0.35
				apply_amb_bus()
				save_game()
				amb_volume = 0.70
				apply_amb_bus()
				load_save()
				_amb_check("volume_save_roundtrip", absf(amb_volume - 0.35) < 0.001, "vol=%.2f" % amb_volume)
				var bi := AudioServer.get_bus_index("Ambience")
				_amb_check("volume_bus_db", absf(AudioServer.get_bus_volume_db(bi) - linear_to_db(0.35)) < 0.6, "bus_db=%.2f" % AudioServer.get_bus_volume_db(bi))
				amb_volume = 0.0
				apply_amb_bus()
				_amb_check("volume_zero_mute", AudioServer.is_bus_mute(bi), "")
				amb_volume = 0.70
				apply_amb_bus()
				_amb_check("sfx_bus_untouched", absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX"))) < 0.01, "")
				print("AMB_TEST ", "PASS" if amb_test_fails.is_empty() else "FAIL " + ",".join(amb_test_fails))
				get_tree().quit()

# S1 录像演示: 真实点击移动 诊所(对话ducking)->夜市->酒吧->暗巷->废楼, 不剧透(对话打码)
func amb_demo_update(delta: float) -> void:
	amb_demo_t += delta
	if amb_demo_step >= 3 and dlg_open:
		close_dialogue() # 路上误触 NPC 对话立即关闭, 不全程 ducking
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	match amb_demo_step:
		0:
			if amb_demo_t > 0.5:
				dlg_mask_text = true # 录像不剧透
				unlock_audio()
				_park_all_foes()
				(hero_e["rig"] as Rig).position = Vector3(6.6, 0, -3.2)
				hero_e["state"] = "idle"
				hero_e["hp"] = hero_e["maxhp"]
				hero_e["bleed"] = false
				amb_demo_step = 1; amb_demo_t = 0.0
		1: # 诊所声场停留后开对话 (ducking)
			if amb_demo_t > 3.0:
				open_dialogue("npc:doctor")
				amb_demo_step = 2; amb_demo_t = 0.0
		2:
			if amb_demo_t > 4.0:
				close_dialogue()
				amb_demo_step = 3; amb_demo_t = 0.0
		3: # 恢复后走向夜市摊群
			if amb_demo_t > 1.5:
				_v09_click_world(Vector3(-4.0, 0, -1.0))
				amb_demo_step = 4; amb_demo_t = 0.0
		4:
			if (hp.distance_to(Vector3(-4.0, 0, -1.0)) < 1.6 and hero_e["state"] == "idle") or amb_demo_t > 14.0:
				amb_demo_step = 5; amb_demo_t = 0.0
		5: # 夜市停留后去酒吧
			if amb_demo_t > 3.0:
				_v09_click_world(Vector3(15.0, 0, -18.5))
				amb_demo_step = 6; amb_demo_t = 0.0
		6:
			if (hp.distance_to(Vector3(15.0, 0, -18.5)) < 1.8 and hero_e["state"] == "idle") or amb_demo_t > 20.0:
				amb_demo_step = 7; amb_demo_t = 0.0
		7: # 酒吧停留后经暗巷去废楼
			if amb_demo_t > 3.5:
				_v09_click_world(Vector3(-32.0, 0, 21.5))
				amb_demo_step = 8; amb_demo_t = 0.0
		8:
			if (hp.distance_to(Vector3(-32.0, 0, 21.5)) < 2.2 and hero_e["state"] == "idle") or amb_demo_t > 34.0:
				amb_demo_step = 9; amb_demo_t = 0.0
		9: # 废楼停留 (ventilation+creak随机) 后结束
			if amb_demo_t > 6.0:
				print("AMB_DEMO_DONE active_local=", amb_active_local, " snap=", amb_snapshot())
				get_tree().quit()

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
func spawn_float(e: Dictionary, text: String, c: Color, life := 0.85) -> void:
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
	floaters.append({"node": l, "t": 0.0, "life": life, "owner": e})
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
	# 开发模式覆盖真实熟练度档 (正式档由武器命中次数成长)
	unlock_audio()
	play_sfx("ui", -12.0, 1.0)
	if is_hero:
		dev_prof_override = prof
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
	cam_ortho = 9.2 / cam_zoom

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
	# 限幅修正同步到 cam_target, 否则拖过界后跟随lerp把视角弹回(跳变)
	var before := cam_pan
	cam_pan.x = clampf(cam_pan.x, -44.0, 32.0)
	cam_pan.z = clampf(cam_pan.z, -36.0, 26.0)
	cam_pan.y = 0.0
	cam_target += cam_pan - before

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
	# 根修: 旧硬编码屏幕右/上是西南相机方位, v0.12 相机翻到东南后
	# 未同步, 拖动方向整体转90°(右拖场景往右下斜移)=视角bug。
	# 改为地面锚点法: 手指下地面点拖动前后保持不动, 与当前相机
	# 角度/缩放严格一致, 只平移不旋转不倾斜。
	set_camera(cam_target, cam_ortho)
	var center := get_viewport().get_visible_rect().size * 0.5
	var before := ground_at_screen(center)
	var after := ground_at_screen(center + dxy)
	var delta := before - after
	delta.y = 0.0
	cam_pan += delta
	cam_target += delta # 立即跟手, 不等跟随lerp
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
		cam_ortho = 4.3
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
	elif shot_kind in ["v12bandageside", "v12bandagefront"]:
		# 包扎多角度: 侧面看蹲姿脊柱/膝踝, 正面看双膝外开双手到小腿
		for pe in entities: pe["parked"] = true
		(hero_e["rig"] as Rig).position = Vector3(2.0, 0, 1.0)
		(hero_e["rig"] as Rig).rotation.y = 1.35 if shot_kind == "v12bandageside" else 0.55
		cam_target = Vector3(2.0, 0.55, 1.0)
		cam_ortho = 3.2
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
	elif shot_kind == "v11panorama":
		(hero_e["rig"] as Rig).position = Vector3(0.0, 0, 0.0)
		(hero_e["rig"] as Rig).rotation.y = -2.2
		cam_target = Vector3(0.0, 0.6, 0.0)
		cam_ortho = 58.0
		if hud_layer:
			hud_layer.visible = false
	elif shot_kind == "v11weapon":
		(hero_e["rig"] as Rig).position = Vector3(-23.5, 0, -10.5)
		(hero_e["rig"] as Rig).rotation.y = -2.7
		cam_target = Vector3(-23.2, 1.7, -14.8)
		cam_ortho = 11.5
	elif shot_kind == "v11cyber":
		(hero_e["rig"] as Rig).position = Vector3(25.5, 0, 12.5)
		(hero_e["rig"] as Rig).rotation.y = 2.6
		cam_target = Vector3(24.8, 1.7, 15.8)
		cam_ortho = 11.5
	elif shot_kind == "v11plaza":
		(hero_e["rig"] as Rig).position = Vector3(2.0, 0, 1.0)
		(hero_e["rig"] as Rig).rotation.y = -2.2
		cam_target = Vector3(0.0, 0.7, 0.0)
		cam_ortho = 16.0
	elif shot_kind == "v11occlude":
		(hero_e["rig"] as Rig).position = Vector3(0.0, 0, 20.5)
		(hero_e["rig"] as Rig).rotation.y = -2.4
		cam_target = Vector3(0.0, 0.8, 19.0)
		cam_ortho = 12.0
	elif shot_kind == "v11north":
		(hero_e["rig"] as Rig).position = Vector3(-8.0, 0, -8.5)
		(hero_e["rig"] as Rig).rotation.y = -2.7
		cam_target = Vector3(-4.0, 1.6, -14.8)
		cam_ortho = 24.0
	elif shot_kind == "v11bar":
		(hero_e["rig"] as Rig).position = Vector3(15.0, 0, -8.5)
		(hero_e["rig"] as Rig).rotation.y = -2.7
		cam_target = Vector3(15.0, 1.5, -13.8)
		cam_ortho = 12.5
	elif shot_kind == "v11signs":
		(hero_e["rig"] as Rig).position = Vector3(0.0, 0, -8.5)
		cam_target = Vector3(0.0, 1.8, -13.8)
		cam_ortho = 15.0
	elif shot_kind == "v12panorama":
		# 平面图v2同机位全景: 初版中央/西街三店左/酒吧右上/废墟左下/前景屋顶下沿
		(hero_e["rig"] as Rig).position = Vector3(2.0, 0, 1.0)
		(hero_e["rig"] as Rig).rotation.y = -2.2
		cam_target = Vector3(2.0, 0.6, 0.0)
		cam_ortho = 45.0 # v0.12fix 全景拉近对标基准图: 街区占满画面, 前景屋顶下沿
		if hud_layer:
			hud_layer.visible = false
	elif shot_kind == "v12west":
		# 西街连续门面近景: 武器店/當舖/旅館朝东
		(hero_e["rig"] as Rig).position = Vector3(-19.5, 0, -1.0)
		(hero_e["rig"] as Rig).rotation.y = -1.57
		cam_target = Vector3(-22.0, 1.5, -4.0)
		cam_ortho = 20.0
	elif shot_kind == "v12clinic":
		# 正常游戏镜头: 广场看夜診所 (初版位置朝南)
		(hero_e["rig"] as Rig).position = Vector3(2.0, 0, 1.0)
		(hero_e["rig"] as Rig).rotation.y = -2.2
		cam_target = Vector3(3.5, 0.8, -3.0)
		cam_ortho = 15.0
	elif shot_kind == "v12plaza":
		# 中央摊群近景: 初版五摊原坐标角度
		(hero_e["rig"] as Rig).position = Vector3(-1.0, 0, 1.5)
		(hero_e["rig"] as Rig).rotation.y = -2.6
		cam_target = Vector3(-2.5, 0.9, -3.2)
		cam_ortho = 14.0
	elif shot_kind == "v12bar":
		# 正常镜头酒吧可见: 主角在北街酒吧门前, 招牌圆桌可读
		(hero_e["rig"] as Rig).position = Vector3(20.0, 0, -16.0)
		(hero_e["rig"] as Rig).rotation.y = -2.7
		cam_target = Vector3(22.0, 1.2, -20.0)
		cam_ortho = 17.0
	elif shot_kind == "v12cyber":
		# 正常镜头義體維修可见: 主角在东街门前, 青招牌橱窗可读
		(hero_e["rig"] as Rig).position = Vector3(25.0, 0, 15.2)
		(hero_e["rig"] as Rig).rotation.y = 1.57
		cam_target = Vector3(28.2, 1.2, 14.6)
		cam_ortho = 12.5
	elif shot_kind == "v12road":
		(hero_e["rig"] as Rig).position = Vector3(-19.5, 0, 6.0)
		(hero_e["rig"] as Rig).rotation.y = -1.57
		cam_target = Vector3(-21.0, 1.0, -2.0)
		cam_ortho = 18.0
	elif shot_kind == "v12ground":
		# Hao闪烁截图同角度: 铁拉门空地主角+井盖+红卷帘, 默认镜头
		(hero_e["rig"] as Rig).position = Vector3(20.5, 0, -13.5)
		(hero_e["rig"] as Rig).rotation.y = -2.4
		cam_target = Vector3(21.5, 0.6, -15.5)
		cam_ortho = 9.2
	elif shot_kind == "v12court":
		# 西北篮球场全景: 主角中圈, 深蓝场/双篮筐/北看台/管灯
		(hero_e["rig"] as Rig).position = Vector3(-50.0, 0, -40.0)
		(hero_e["rig"] as Rig).rotation.y = -2.4
		cam_target = Vector3(-50.0, 0.8, -41.0)
		cam_ortho = 36.0
		if hud_layer:
			hud_layer.visible = false
	elif shot_kind == "v12courtclose":
		# 篮球场近景: 西篮筐+罚球区+北看台座椅
		(hero_e["rig"] as Rig).position = Vector3(-58.0, 0, -36.0)
		(hero_e["rig"] as Rig).rotation.y = -2.7
		cam_target = Vector3(-61.0, 1.2, -39.0)
		cam_ortho = 15.0
	elif shot_kind == "v12nwpanorama":
		# 全区全景含西北篮球场: 验证西北位置+与西街店铺零遮挡
		(hero_e["rig"] as Rig).position = Vector3(-19.5, 0, -17.0)
		(hero_e["rig"] as Rig).rotation.y = -2.2
		cam_target = Vector3(-21.0, 0.6, -15.0)
		cam_ortho = 72.0
		if hud_layer:
			hud_layer.visible = false
	elif shot_kind == "v12maneki":
		# 电箱招财猫近景: 粉光源落地
		(hero_e["rig"] as Rig).position = Vector3(16.2, 0, -19.2)
		(hero_e["rig"] as Rig).rotation.y = 2.2
		cam_target = Vector3(14.6, 1.1, -20.6)
		cam_ortho = 7.5
	elif shot_kind == "v12metro":
		# 地铁入口近景: 漆黑楼梯井纵深 (诊所东边)
		(hero_e["rig"] as Rig).position = Vector3(15.9, 0, 1.4)
		(hero_e["rig"] as Rig).rotation.y = -2.2
		cam_target = Vector3(13.0, 0.3, -3.1)
		cam_ortho = 9.0
	elif shot_kind == "v12signs":
		for pe in entities: pe["parked"] = true
		(hero_e["rig"] as Rig).position = Vector3(-1.0, 0, -1.5)
		cam_target = Vector3(-4.4, 2.0, -5.2)
		cam_ortho = 8.5
	elif shot_kind in ["v12liquor", "v12manhole", "v12manhole2"]:
		# 酒水/補給店员柜台后+面牌已删近景; 井盖/黄线重叠贴花分层近景
		for pe in entities: pe["parked"] = true
		if shot_kind == "v12liquor":
			(hero_e["rig"] as Rig).position = Vector3(-4.5, 0, 5.5)
			cam_target = Vector3(-8.2, 0.9, 1.6)
			cam_ortho = 9.0
		else:
			(hero_e["rig"] as Rig).position = Vector3(3.5, 0, 11.0)
			cam_target = Vector3(0.35 if shot_kind == "v12manhole2" else 0.0, 0.0, 14.5)
			cam_ortho = 6.0
	elif shot_kind == "v12stalls":
		# 摊位营业近景: 北排五摊店员+串燒青烟/麵館白汽
		(hero_e["rig"] as Rig).position = Vector3(0.5, 0, -2.6)
		(hero_e["rig"] as Rig).rotation.y = -2.9
		cam_target = Vector3(-2.6, 1.0, -4.2)
		cam_ortho = 15.0
	elif shot_kind == "v12chest":
		# 胸前近景: 直刃斜背(绑带已取消)+拉链细线, 正面
		switch_weapon("single", true)
		hero_e["draw_k"] = 0.0
		for pe in entities: pe["parked"] = true
		(hero_e["rig"] as Rig).position = Vector3(2.0, 0, 1.0)
		(hero_e["rig"] as Rig).rotation.y = 0.785
		apply_pose(hero_e, pose_daily("hero"))
		cam_target = Vector3(2.0, 1.05, 1.0)
		cam_ortho = 3.4
	elif shot_kind == "v12cart":
		# 蛋烘糕推车+地铁入口同框: 推车靠西边不挡入口通道视线
		(hero_e["rig"] as Rig).position = Vector3(14.6, 0, 2.6)
		(hero_e["rig"] as Rig).rotation.y = -2.2
		cam_target = Vector3(11.9, 0.4, 0.6)
		cam_ortho = 11.0
	elif shot_kind == "v12chesttwist":
		# 扭腰验证: 重刃架势躯干扭转, 无绑带
		switch_weapon("great", true)
		hero_e["draw_k"] = 1.0
		for pe in entities: pe["parked"] = true
		(hero_e["rig"] as Rig).position = Vector3(2.0, 0, 1.0)
		(hero_e["rig"] as Rig).rotation.y = 0.785
		var tp := pose_guard("hero")
		tp["torso_rot"] = Vector3(0.18, -0.55, 0.08)
		apply_pose(hero_e, tp)
		cam_target = Vector3(2.0, 1.05, 1.0)
		cam_ortho = 3.4
	elif shot_kind == "v12lamp":
		# 路灯近景: 西街當舖前路灯锥光池直径/柔边
		(hero_e["rig"] as Rig).position = Vector3(-22.2, 0, -2.2)
		(hero_e["rig"] as Rig).rotation.y = -1.57
		cam_target = Vector3(-24.2, 1.0, -4.0)
		cam_ortho = 8.0
	elif shot_kind in ["v12stow", "v12drawmid", "v12drawn", "v12stowkatana", "v12stowkatanaside"]:
		for pe in entities: pe["parked"] = true
		(hero_e["rig"] as Rig).position = Vector3(2.0, 0, 1.0)
		# 太刀别刀侧面近景: 转体露左腰柄前鞘后; 其余背面
		(hero_e["rig"] as Rig).rotation.y = -0.65 if shot_kind == "v12stowkatanaside" else -2.2
		cam_target = Vector3(2.0, 0.95, 1.0)
		cam_ortho = 3.6
	elif shot_kind in ["v12chinfront", "v12chinside", "v12nostrapgreat",
			"v12nostrapsingle", "v12nostrapspear"]:
		# 真实下巴正/侧近景 + 取消绑带三武器正面 (Hao)
		for pe in entities: pe["parked"] = true
		if shot_kind == "v12nostrapgreat": switch_weapon("great", true)
		elif shot_kind == "v12nostrapsingle": switch_weapon("single", true)
		elif shot_kind == "v12nostrapspear": switch_weapon("spear", true)
		(hero_e["rig"] as Rig).position = Vector3(2.0, 0, 1.0)
		(hero_e["rig"] as Rig).rotation.y = 2.356 if shot_kind == "v12chinside" else 0.785
		cam_target = Vector3(2.0, 1.52 if shot_kind.begins_with("v12chin") else 1.0, 1.0)
		cam_ortho = 1.7 if shot_kind.begins_with("v12chin") else 3.2
	elif shot_kind in ["v12headback", "v12headguard", "v12headwalk"]:
		# 头颈衔接多角度近景 (Hao: 头部透明颈部暴露)
		for pe in entities: pe["parked"] = true
		(hero_e["rig"] as Rig).position = Vector3(2.0, 0, 1.0)
		(hero_e["rig"] as Rig).rotation.y = -2.356 if shot_kind == "v12headback" else 2.356
		cam_target = Vector3(2.0, 1.50 if shot_kind == "v12headback" else 1.42, 1.0)
		cam_ortho = 1.7
	elif shot_kind in ["v12idlefull", "v12idlelegs", "v12idleside", "v12idleall", "v12headall"]:
		# 待机膝盖微弯/小腿不穿模/无耳/绿眼罩验证 (Hao)
		for pe in entities: pe["parked"] = true
		(hero_e["rig"] as Rig).position = Vector3(2.0, 0, 1.0)
		(hero_e["rig"] as Rig).rotation.y = 2.356 if shot_kind in ["v12idleside", "v12headall"] else 0.785
		if shot_kind in ["v12idleall", "v12headall"]:
			(entities[1]["rig"] as Rig).position = Vector3(3.1, 0, 0.2)
			(entities[1]["rig"] as Rig).rotation.y = 2.356 if shot_kind == "v12headall" else 0.785
			(entities[2]["rig"] as Rig).position = Vector3(0.9, 0, 1.8)
			(entities[2]["rig"] as Rig).rotation.y = 2.356 if shot_kind == "v12headall" else 0.785
			cam_target = Vector3(2.0, 1.30 if shot_kind == "v12headall" else 0.95, 1.0)
			cam_ortho = 3.4 if shot_kind == "v12headall" else 4.6
		elif shot_kind == "v12idlelegs":
			cam_target = Vector3(2.0, 0.48, 1.0)
			cam_ortho = 1.9
		else:
			cam_target = Vector3(2.0, 0.95, 1.0)
			cam_ortho = 3.4
	elif shot_kind == "v12strapdaily":
		for pe in entities: pe["parked"] = true
		(hero_e["rig"] as Rig).position = Vector3(2.0, 0, 1.0)
		(hero_e["rig"] as Rig).rotation.y = 0.85
		cam_target = Vector3(2.0, 0.95, 1.0)
		cam_ortho = 3.6
	elif shot_kind == "v12daily":
		# 日常背武器放松站立 (主角+爪刃敌人背负对照)
		hero_e["draw_k"] = 0.0
		entities[1]["draw_k"] = 0.0
		(hero_e["rig"] as Rig).position = Vector3(2.0, 0, 1.0)
		(hero_e["rig"] as Rig).rotation.y = -2.2
		(entities[1]["rig"] as Rig).position = Vector3(4.8, 0, -0.8)
		entities[1]["aggro"] = false
		entities[1]["state"] = "idle"
		(entities[2]["rig"] as Rig).position = Vector3(9.0, 0, 6.0)
		(entities[1]["rig"] as Rig).rotation.y = -2.6
		apply_pose(hero_e, pose_daily("hero"))
		apply_pose(entities[1], pose_daily("claw"))
		cam_target = Vector3(2.8, 0.9, 0.6)
		cam_ortho = 6.5
	elif shot_kind == "v12spearfold":
		# 长矛合并过渡帧: draw_k=0.5 上段半展开
		switch_weapon("spear", true)
		hero_e["draw_k"] = 0.5
		for pe in entities: pe["parked"] = true
		(hero_e["rig"] as Rig).position = Vector3(2.0, 0, 1.0)
		(hero_e["rig"] as Rig).rotation.y = -2.2
		apply_pose(hero_e, pose_daily("hero"))
		cam_target = Vector3(2.0, 0.95, 1.0)
		cam_ortho = 4.2
	elif shot_kind == "v12drawn":
		# 临战持握近景 (武器由--weapon指定, draw_k=1)
		hero_e["draw_k"] = 1.0
		for pe in entities: pe["parked"] = true
		(hero_e["rig"] as Rig).position = Vector3(2.0, 0, 1.0)
		(hero_e["rig"] as Rig).rotation.y = -2.2
		apply_pose(hero_e, pose_guard("hero"))
		cam_target = Vector3(2.0, 0.95, 1.0)
		cam_ortho = 4.2
	elif shot_kind == "v12hip":
		# 进攻姿态髋部近景: 太刀突刺腹部前移, 查双腿上端关节露出
		hero_e["draw_k"] = 1.0
		for pe in entities: pe["parked"] = true # 冻结打击姿态供近景查髋
		(hero_e["rig"] as Rig).position = Vector3(2.0, 0, 1.0)
		(hero_e["rig"] as Rig).rotation.y = -2.2
		apply_pose(hero_e, hero_moves()[3]["strike"])
		cam_target = Vector3(2.0, 0.85, 1.0)
		cam_ortho = 3.2
	elif shot_kind == "v12npc":
		# 路人站立近景 (诊所门口老人+路人女)
		(hero_e["rig"] as Rig).position = Vector3(5.4, 0, 3.4)
		(hero_e["rig"] as Rig).rotation.y = -2.2
		hero_e["draw_k"] = 0.0
		apply_pose(hero_e, pose_daily("hero"))
		cam_target = Vector3(6.2, 0.9, 2.4)
		cam_ortho = 6.0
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
const NAV_RADIUS := 0.34 # 角色半径膨胀
# 世界边界单一数据源 (Hao验收 ddd1324: collide Z上限22.7与出口24.8
# 不一致, 角色到不了出口): = 下方 WALK_RECTS 并集外包矩形
# x[-70,36] z[-50,29]。寻路网格范围与 collide 移动钳制都由它派生,
# 不再各写一份; build_nav 启动时校验并集==本矩形且双出口在界内可走。
# 不扩大地图: 矩形即现有可走区外包, 只是把旧钳制对齐到它。
const WORLD_BOUNDS := Rect2(-70.0, -50.0, 106.0, 79.0)
var nav_origin := Vector2.ZERO # build_nav 由 WORLD_BOUNDS 派生 (外扩2m)
var nav_size := Vector2i.ZERO
# 道路可走区: 中央夜市广场 + 南北主街(西/东) + 东西支路(北/南) + 窄巷 + 废墟院落
# + 店前空地 + 双出口街口 (西出口南街西端/东出口南街东端, 通向下一街区)
const WALK_RECTS := [
	# v0.12 平面图v2: 初版广场 + 口字环路 (西5.9/北5.3/东6/南6) + 废墟院落
	Rect2(-11.5, -9.0, 23.0, 17.0), # 初版中央广场 23x17 (原样)
	Rect2(-26.0, -29.0, 12.9, 58.0), # 西主干道 净宽12.9
	Rect2(-26.0, -23.5, 62.0, 12.8), # 北主干道 净宽12.8
	Rect2(13.0, -23.5, 13.0, 52.5), # 东主干道 净宽13
	Rect2(-26.0, 8.0, 62.0, 13.0), # 南主干道 净宽13
	Rect2(15.0, -23.8, 20.0, 18.0), # 铁拉门建筑前20x18战斗空地
	Rect2(-70.0, -50.0, 40.0, 20.0), # v0.12fix4纠正 西北篮球场40x20 (北看台/围网碰撞截断)
	Rect2(-32.0, -30.0, 6.0, 6.0), # 篮球场连接巷 接西街北端
	Rect2(-40.0, 17.0, 11.0, 9.0), # 西南废墟院落 (墙体碰撞截门洞)
	Rect2(-29.5, 19.5, 4.0, 4.0), # 废墟东门连接西/南主干道
	Rect2(-13.1, -10.7, 26.1, 2.7), # 初版北排门前带
	Rect2(11.5, -10.7, 7.5, 18.7), # 初版东侧带 (诊所东/广场东缘)
]
const EXIT_POINTS := [Vector3(-19.5, 0, 24.8), Vector3(19.5, 0, 24.8)] # 西/东街南端双出口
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
	# 网格范围由 WORLD_BOUNDS 派生 (外扩2m留边), 与 collide 同源
	nav_origin = WORLD_BOUNDS.position - Vector2(2.0, 2.0)
	nav_size = Vector2i(
		int(ceil((WORLD_BOUNDS.size.x + 4.0) / NAV_CELL)),
		int(ceil((WORLD_BOUNDS.size.y + 4.0) / NAV_CELL)))
	# 校验: WALK_RECTS 并集外包 == WORLD_BOUNDS (改可走区必须同步改边界)
	var union_r: Rect2 = WALK_RECTS[0]
	for r in WALK_RECTS:
		union_r = union_r.merge(r)
	print("[bounds] world=", WORLD_BOUNDS, " walk_union=", union_r,
		" match=", union_r == WORLD_BOUNDS, " nav_origin=", nav_origin,
		" nav_size=", nav_size)
	nav_grid = AStarGrid2D.new()
	nav_grid.region = Rect2i(0, 0, nav_size.x, nav_size.y)
	nav_grid.cell_size = Vector2(NAV_CELL, NAV_CELL)
	nav_grid.offset = nav_origin + Vector2(NAV_CELL, NAV_CELL) * 0.5 # 路径点=格心世界坐标
	nav_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	nav_grid.update()
	var solid := 0
	for gy in range(nav_size.y):
		for gx in range(nav_size.x):
			var c := nav_origin + Vector2((gx + 0.5) * NAV_CELL, (gy + 0.5) * NAV_CELL)
			if _point_blocked(c, NAV_RADIUS):
				nav_grid.set_point_solid(Vector2i(gx, gy), true)
				solid += 1
	nav_stats = {"cells": nav_size.x * nav_size.y, "solid": solid,
		"walkable": nav_size.x * nav_size.y - solid,
		"last_ms": 0.0, "max_ms": 0.0, "queries": 0}
	print("[nav] grid=", nav_size, " cell=", NAV_CELL, " walkable=",
		nav_stats["walkable"], "/", nav_stats["cells"], " obstacles=",
		OBSTACLES.size() + obstacles.size())
	for ex in EXIT_POINTS: # 双出口必须在界内且格可走 (验收项)
		print("[bounds] exit=", ex, " in_bounds=", WORLD_BOUNDS.has_point(Vector2(ex.x, ex.z)),
			" walkable=", not _point_blocked(Vector2(ex.x, ex.z), NAV_RADIUS),
			" collide_z_max=", WORLD_BOUNDS.end.y - NAV_RADIUS)

func _nav_cell(p: Vector3) -> Vector2i:
	return Vector2i(clampi(int(floor((p.x - nav_origin.x) / NAV_CELL)), 0, nav_size.x - 1),
		clampi(int(floor((p.z - nav_origin.y) / NAV_CELL)), 0, nav_size.y - 1))

func _cell_world(c: Vector2i) -> Vector3:
	return Vector3(nav_origin.x + (c.x + 0.5) * NAV_CELL, 0,
		nav_origin.y + (c.y + 0.5) * NAV_CELL)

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
				if c.x < 0 or c.y < 0 or c.x >= nav_size.x or c.y >= nav_size.y:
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


## 目标在障碍内时按"从出发点的实际路径长"选吸附点: 点进封死楼缝应停在
## 巷口同侧, 而不是吸附到楼后另一侧再绕一大圈 (Hao楼缝封死后行为)
func nearest_walkable_for(from_p: Vector3, to_p: Vector3) -> Vector3:
	if nav_grid == null:
		return to_p
	var c0 := _nav_cell(to_p)
	if not nav_grid.is_point_solid(c0) and not _point_blocked(Vector2(to_p.x, to_p.z), NAV_RADIUS):
		return Vector3(to_p.x, 0, to_p.z)
	var cands: Array = []
	var found_rad := -1
	for rad in range(0, 40):
		for dy in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				if maxi(absi(dx), absi(dy)) != rad:
					continue
				var c := c0 + Vector2i(dx, dy)
				if c.x < 0 or c.y < 0 or c.x >= nav_size.x or c.y >= nav_size.y:
					continue
				if not nav_grid.is_point_solid(c):
					cands.append(c)
		if not cands.is_empty() and found_rad < 0:
			found_rad = rad
		if found_rad >= 0 and rad >= found_rad + 8:
			break
	if cands.is_empty():
		return to_p
	# 每方向扇区只留离目标最近的一个候选, 保证障碍两侧都有代表参与路径评分
	var by_sector := {}
	for c in cands:
		var w := _cell_world(c)
		var sec := int(floor((atan2(w.z - to_p.z, w.x - to_p.x) + PI) / (PI / 4.0))) % 8
		if not by_sector.has(sec) or w.distance_squared_to(to_p) < _cell_world(by_sector[sec]).distance_squared_to(to_p):
			by_sector[sec] = c
	cands = by_sector.values()
	var start_c := _nav_cell(nearest_walkable(from_p))
	var best: Vector2i = cands[0]
	var best_score := 1e18
	for i in range(cands.size()):
		var c: Vector2i = cands[i]
		var raw := nav_grid.get_point_path(start_c, c)
		if raw.is_empty():
			continue
		var plen := 0.0
		for k in range(1, raw.size()):
			plen += raw[k].distance_to(raw[k - 1])
		var score := plen + _cell_world(c).distance_to(to_p) * 1.5
		if score < best_score:
			best_score = score
			best = c
	return _cell_world(best)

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
	var goal := nearest_walkable_for(from_p, to_p)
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
	# 移动边界与寻路同源: WORLD_BOUNDS 内缩角色半径 (旧硬编码
	# z<=22.7 把 z=24.8 双出口钳在界外, Hao验收指出; 现 z<=28.66)
	var b := WORLD_BOUNDS.grow(-NAV_RADIUS)
	pos.x = clampf(pos.x, b.position.x, b.end.x)
	pos.z = clampf(pos.z, b.position.y, b.end.y)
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
	close_loot_panel()
	pending_container = ""
	if crime_panel_mode == "container":
		close_crime_panel()
	if shop_open_id != "":
		close_shop()
	interrupt_bandage("移动")
	auto_suppress_t = 2.5 # 玩家点击地面=手动覆盖自动对峙(撤退优先)
	hero_e["dest"] = nearest_walkable_for((hero_e["rig"] as Rig).position, dest)
	ensure_path(hero_e, hero_e["dest"], true)
	hero_e["has_dest"] = true
	hero_e["target"] = null
	hero_e["manual_target"] = null
	hero_e["loot_target"] = null
	hero_e["state"] = "move"
	hero_e["act"] = {}


func cmd_attack(e: Dictionary) -> void:
	if hero_e["dead"] or e["dead"]:
		return
	interrupt_bandage("交战")
	auto_suppress_t = 0.0 # 点新目标切换对手
	# Hao: 战斗中点击另一敌人立即切换并尝试攻击, 不被自动对峙覆盖
	hero_e["target"] = e
	hero_e["manual_target"] = e
	hero_e["loot_target"] = null
	hero_e["has_dest"] = false
	hero_e["state"] = "combat"
	if str(e.get("state", "")) == "flee":
		e["state"] = "combat" # 追打撤退者: 重新交战
	hero_e["act"] = {} # 中断当前招式前摇, 立即转向新目标接近出招
	hero_e["cool"] = minf(float(hero_e["cool"]), 0.30)
	e["aggro"] = true
	if e.get("target", null) == null:
		e["target"] = hero_e
	spawn_float(hero_e, "锁定%s" % e["name"], Color(0.55, 0.95, 0.90))
	log_msg("锁定「%s」" % e["name"])


func cmd_loot(e: Dictionary) -> void:
	if e.is_empty() or not bool(e.get("dead", false)) or str(e.get("down_state", "")) == "":
		return
	interrupt_bandage("搜刮")
	auto_suppress_t = 2.5
	hero_e["loot_target"] = e
	hero_e["target"] = null
	hero_e["manual_target"] = null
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
	hero_e["manual_target"] = null
	hero_e["loot_target"] = null
	hero_e["has_dest"] = false
	hero_e["vel"] = Vector3.ZERO
	set_hero_weapon_visible(true) # 包扎武器收背负, 不消失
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


## 开战头顶喊话: 按身份分池, 脏话尺度按 Hao 例句, 概率触发不刷屏
const BATTLE_SHOUTS := {
	"guard": ["站住！他妈的别跑！", "操！再动一下试试！", "放下刀！你完了！",
		"妈的，敢在老子地盘闹事？", "跪下！不然打断你的腿！",
		"他妈的，敬酒不吃吃罚酒！", "都给我上！弄死他！", "跑？跑得了吗你！"],
	"gang": ["操！你他妈完了今天！", "杀了你这个鸡巴人！", "妈的，砍死他！",
		"你他妈找死是吧？", "操你妈的，敢动我们的人？", "今天不卸你一条腿我不姓这个姓！",
		"鸡巴玩意儿，过来受死！", "他妈的，往死里打！"],
	"street": ["操！你他妈完了今天！", "杀了你这个鸡巴人！", "妈的，老子跟你拼了！",
		"你他妈别欺人太甚！", "操！有种别跑！", "今天不是你死就是我亡！",
		"鸡巴人，纳命来！", "他妈的，砍的就是你！"],
	"story": ["操！你他妈完了今天！", "杀了你这个鸡巴人！", "妈的，这事没完！",
		"你他妈逼我的！", "今天谁也别想走！", "操！老子等这一天很久了！",
		"他妈的，动手！", "你完了，听见没有？你完了！"]}
var battle_shout_window_t := -99.0
var battle_shout_window_n := 0

func battle_shout_identity(e: Dictionary) -> String:
	var faction := str(e.get("faction", ""))
	if faction in ["guard", "gang"]:
		return faction
	if str(e.get("story_id", "")) != "" or str(e.get("quest_encounter", "")) != "":
		return "story"
	var nm := str(e.get("name", ""))
	if "守卫" in nm or "值守" in nm or "队长" in nm:
		return "guard"
	if "帮派" in nm or "地头蛇" in nm or "打手" in nm:
		return "gang"
	return "street"

func maybe_battle_shout(e: Dictionary, force := false) -> String:
	if e.is_empty() or bool(e.get("dead", false)) or str(e.get("kind", "")) == "hero":
		return ""
	if not force:
		if rng.randf() > 0.45: # 不是每个必喊
			return ""
		if game_t - float(e.get("shout_t", -99.0)) < 25.0:
			return ""
		if game_t - battle_shout_window_t > 4.0:
			battle_shout_window_t = game_t
			battle_shout_window_n = 0
		if battle_shout_window_n >= 2: # 同场最多两人喊, 不刷屏
			return ""
		battle_shout_window_n += 1
	e["shout_t"] = game_t
	var pool: Array = BATTLE_SHOUTS[battle_shout_identity(e)]
	var last := str(e.get("shout_last", ""))
	var line := str(pool[rng.randi_range(0, pool.size() - 1)])
	if line == last and pool.size() > 1: # 轮换不连喊同一句
		line = str(pool[(pool.find(line) + 1) % pool.size()])
	e["shout_last"] = line
	spawn_float(e, line, Color(1.0, 0.72, 0.45), 2.2)
	return line

## v0.8 仇恨自动对峙反击: 被攻击/被锁定/格挡招架后自行转入对峙立回
## 并反击该对手, 不等玩家点击。玩家点击地面移动/搜刮设抑制窗可覆盖
## (撤退优先), 点新目标切换对手; 包扎中/菜单中不触发(被打先按打断
## 规则, 打断后由受击触发)。敌人同理(aggro+combat)。
func auto_engage(victim: Dictionary, attacker: Dictionary, reason: String) -> void:
	if victim.is_empty() or attacker.is_empty() or victim["dead"] or attacker["dead"]:
		return
	if victim["kind"] != "hero":
		var was_aggro: bool = bool(victim.get("aggro", false))
		victim["aggro"] = true
		victim["target"] = attacker
		victim["state"] = "combat"
		if not was_aggro:
			maybe_battle_shout(victim)
		victim["cool"] = minf(float(victim["cool"]), 0.40)
		print("[auto-engage] ", victim["name"], " -> ", attacker["name"], " reason=", reason)
		return
	if shop_open_id != "" or victim["state"] == "bandage":
		return
	# 玩家手动点击锁定的目标优先: 另一敌人出手不覆盖点击命令(Hao)
	var manual: Dictionary = victim.get("manual_target", {}) \
		if victim.get("manual_target", null) != null else {}
	if not manual.is_empty() and not manual["dead"] and attacker != manual:
		attacker["aggro"] = true
		print("[auto-engage] manual target kept: ", manual["name"],
			" attacker=", attacker["name"])
		return
	if victim["state"] in ["move", "loot"] \
			and (auto_suppress_t > 0.0 or bool(victim.get("has_dest", false))):
		# P3-3 撤退真实: 玩家移动指令未到达前自动对峙不抢回(点地面撤退优先);
		# 已到达站定被打立刻对峙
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
		maybe_battle_shout(attacker)
		log_msg("被「%s」盯上" % attacker["name"])
		print("[auto-engage] hero -> ", attacker["name"], " reason=", reason, " count=", auto_engage_count)

## ---------- 倒地动画 (Hao: 不要瞬发平躺, 按最后一击方向倒;
## 追加: 侧卧太生硬, 倒地人物应瘫软而不是维持姿势) ----------
## 正面受击向后仰倒(背落地)/背后受击向前扑倒(脸胸朝下)/侧面受击
## 向侧倒; 重击/巨剑/盾击击飞滑行翻滚; 突刺捂伤倒下。
## 瘫软过程(非刚体翻倒): 失衡踉跄 -> 膝盖先软塌/髋部下沉跪坐 ->
## 躯干逐节弯折(腰->胸->头依次塌, 各关节相位错开) -> 手臂垂落拖地
## 无支撑 -> 肩/背/胸着地 -> 头最后垂落贴地 -> 四肢自然摊放
## (一腿伸一腿弯/一臂举过头一臂摊身侧) -> 落地软弹二次晃动衰减
## -> 完全静止(死人不动, 无呼吸)。终态姿势本身是蜷瘫的(髋低/
## 躯干扭折/头侧垂), 不是站姿整块旋转90度。dead 立即置位:
## 动画期间不可再被打(hurt早退)、不挡路(分离跳过尸体), 搜刮/清理不变。
func _death_pose_stagger(d: Dictionary) -> Dictionary:
	# 失衡瞬间: 还想撑住但已经软了, 膝微沉/臂挥一半就垂
	var mode := str(d["dir_mode"])
	var ss := float(d["side_sign"])
	var r: Array = d["r"]
	var torso_rot := Vector3(-0.30, 0.10, 0.08) # 后仰失衡
	var wr_r := Vector3(0.50, 1.30, -0.20) # 双臂向后挥找平衡(挥一半)
	var wr_l := Vector3(-0.48, 1.20, -0.14)
	var ank_r := Vector3(0.22, 0.09, -0.44) # 踉跄后撤步
	var ank_l := Vector3(-0.18, 0.09, 0.10)
	if mode == "front":
		torso_rot = Vector3(0.44, -0.08, -0.06)
		wr_r = Vector3(0.44, 0.82, 0.50) # 双手前探想撑
		wr_l = Vector3(-0.42, 0.90, 0.44)
		ank_r = Vector3(0.20, 0.09, 0.48)
		ank_l = Vector3(-0.18, 0.09, -0.04)
	elif mode == "side":
		torso_rot = Vector3(0.10, 0.08, ss * 0.38)
		wr_r = Vector3(0.56, 1.10, 0.12)
		wr_l = Vector3(-0.56, 1.26, 0.08)
		ank_r = Vector3(0.32, 0.09, -0.08)
		ank_l = Vector3(-0.32, 0.09, 0.16)
	if str(d["style"]) == "stab": # 突刺捂伤: 双手按腹, 身体蜷起
		torso_rot = Vector3(0.34, 0.12, 0.12)
		wr_r = Vector3(0.10, 0.94, 0.26)
		wr_l = Vector3(-0.06, 1.02, 0.28)
	if str(d["style"]) == "launch": # 击飞: 四肢被甩开拖在身后, 无控制
		torso_rot = Vector3(-0.42, 0.35, 0.30)
		wr_r = Vector3(0.62, 1.52, -0.34)
		wr_l = Vector3(-0.58, 1.34, -0.40)
		ank_r = Vector3(0.30, 0.42, -0.30)
		ank_l = Vector3(-0.26, 0.30, -0.44)
	return P({"hips": Vector3(0, 0.74, 0), "torso": Vector3(0, 0.92, 0.02),
		"head": Vector3(0, 1.34, 0.06), "torso_rot": torso_rot,
		"head_rot": Vector3(-0.16 if mode == "back" else 0.30, 0.3 * (float(r[0]) - 0.5), ss * 0.30),
		"sh_r": Vector3(0.24, 1.26, 0.02), "el_r": Vector3(0.46, 1.04, 0.0), "wr_r": wr_r,
		"sh_l": Vector3(-0.24, 1.26, 0.02), "el_l": Vector3(-0.46, 1.06, 0.0), "wr_l": wr_l,
		"hip_r": Vector3(0.11, 0.72, -0.02), "knee_r": Vector3(0.28, 0.38, 0.26), "ank_r": ank_r,
		"hip_l": Vector3(-0.11, 0.72, 0.02), "knee_l": Vector3(-0.26, 0.40, 0.30), "ank_l": ank_l,
		"grip": wr_r, "blade_dir": Vector3(0.5, -0.55, 0.6).normalized(),
		"grip2": wr_l, "blade_dir2": Vector3(-0.5, -0.55, 0.6).normalized()})

## 瘫塌中间态: 膝软跪塌/髋沉到近地面, 躯干弯折, 头垂, 臂拖地。
## 这是瘫软感的关键帧: 先塌成一团, 再被倾倒带躺, 不是整块翻。
func _death_pose_collapse(d: Dictionary) -> Dictionary:
	var mode := str(d["dir_mode"])
	var ss := float(d["side_sign"])
	var r: Array = d["r"]
	var r0 := float(r[0])
	if mode == "side":
		# 膝软跪塌 -> 髋向倒侧坐沉 -> 上身侧塌 -> 头垂向地面侧
		# ss=攻方在右/向左倒, 倒侧为局部 -ss 方向; 上侧肢体为 ss 侧
		var hips := Vector3(-ss * 0.17, 0.40, 0.0)
		var torso := Vector3(-ss * 0.25, 0.60, 0.05)
		var head := Vector3(-ss * 0.36, 0.80, 0.12)
		var sh_up := Vector3(-ss * 0.10, 0.78, 0.06)
		var sh_low := Vector3(-ss * 0.44, 0.60, 0.04)
		var wr_up := Vector3(-ss * 0.02, 0.34, 0.36) # 上侧臂垂搭身前拖地
		var wr_low := Vector3(-ss * 0.56, 0.10, 0.20) # 下侧臂先触地摊开
		var knee_up := Vector3(ss * 0.04, 0.30, 0.32) # 上侧腿弯着拖
		var ank_up := Vector3(ss * 0.30, 0.08, -0.06)
		var knee_low := Vector3(-ss * 0.32, 0.12, 0.24) # 下侧膝跪塌
		var ank_low := Vector3(-ss * 0.40, 0.08, -0.30)
		var sh_r := sh_up if ss > 0.0 else sh_low
		var sh_l := sh_low if ss > 0.0 else sh_up
		var wr_r := wr_up if ss > 0.0 else wr_low
		var wr_l := wr_low if ss > 0.0 else wr_up
		var knee_r := knee_up if ss > 0.0 else knee_low
		var knee_l := knee_low if ss > 0.0 else knee_up
		var ank_r := ank_up if ss > 0.0 else ank_low
		var ank_l := ank_low if ss > 0.0 else ank_up
		return P({"hips": hips, "torso": torso, "head": head,
			"torso_rot": Vector3(0.22, 0.12, ss * 0.64),
			"head_rot": Vector3(0.38, 0.25 * (r0 - 0.5), ss * 0.85),
			"sh_r": sh_r, "el_r": sh_r.lerp(wr_r, 0.5) + Vector3(0, -0.10, 0.10), "wr_r": wr_r,
			"sh_l": sh_l, "el_l": sh_l.lerp(wr_l, 0.5) + Vector3(0, -0.08, 0.08), "wr_l": wr_l,
			"hip_r": hips + Vector3(0.11, -0.02, -0.02), "knee_r": knee_r, "ank_r": ank_r,
			"hip_l": hips + Vector3(-0.11, -0.02, 0.02), "knee_l": knee_l, "ank_l": ank_l,
			"grip": wr_r, "blade_dir": Vector3(0.3, -0.85, 0.4).normalized(),
			"grip2": wr_l, "blade_dir2": Vector3(-0.3, -0.85, 0.4).normalized()})
	if mode == "front":
		# 双膝跪塌 -> 手撑地撑不住 -> 胸腹塌向地面, 头垂
		return P({"hips": Vector3(0.02, 0.42, -0.10), "torso": Vector3(0.02, 0.64, 0.08),
			"head": Vector3(0.08, 0.84, 0.28), "torso_rot": Vector3(0.74, -0.06, -0.08),
			"head_rot": Vector3(0.72, -0.35, 0.18),
			"sh_r": Vector3(0.24, 0.80, 0.16), "el_r": Vector3(0.44, 0.44, 0.38), "wr_r": Vector3(0.42, 0.10, 0.60),
			"sh_l": Vector3(-0.22, 0.82, 0.14), "el_l": Vector3(-0.42, 0.48, 0.34), "wr_l": Vector3(-0.38, 0.12, 0.52),
			"hip_r": Vector3(0.13, 0.40, -0.12), "knee_r": Vector3(0.26, 0.12, 0.32), "ank_r": Vector3(0.28, 0.08, -0.32),
			"hip_l": Vector3(-0.09, 0.40, -0.08), "knee_l": Vector3(-0.24, 0.12, 0.28), "ank_l": Vector3(-0.26, 0.08, -0.36),
			"grip": Vector3(0.42, 0.10, 0.60), "blade_dir": Vector3(0.4, -0.3, 0.85).normalized(),
			"grip2": Vector3(-0.38, 0.12, 0.52), "blade_dir2": Vector3(-0.4, -0.3, 0.85).normalized()})
	# back / stab: 膝软 -> 髋向后坐沉 -> 躯干先前折再被后仰带倒, 臂垂身后拖地
	var wr_r2 := Vector3(0.44, 0.14, -0.40)
	var wr_l2 := Vector3(-0.46, 0.18, -0.34)
	if str(d["style"]) == "stab": # 捂伤: 一手还按着腹, 另一手垂地
		wr_r2 = Vector3(0.12, 0.52, 0.24)
	return P({"hips": Vector3(0, 0.40, -0.16), "torso": Vector3(0, 0.62, -0.04),
		"head": Vector3(0.04, 0.88, 0.10), "torso_rot": Vector3(0.46, 0.08, 0.10),
		"head_rot": Vector3(0.58, 0.35 * (r0 - 0.5), 0.24),
		"sh_r": Vector3(0.24, 0.78, 0.0), "el_r": Vector3(0.42, 0.46, -0.20), "wr_r": wr_r2,
		"sh_l": Vector3(-0.24, 0.80, 0.02), "el_l": Vector3(-0.44, 0.50, -0.16), "wr_l": wr_l2,
		"hip_r": Vector3(0.11, 0.38, -0.18), "knee_r": Vector3(0.32, 0.50, 0.26), "ank_r": Vector3(0.36, 0.08, 0.02),
		"hip_l": Vector3(-0.11, 0.38, -0.14), "knee_l": Vector3(-0.30, 0.46, 0.22), "ank_l": Vector3(-0.32, 0.08, -0.02),
		"grip": wr_r2, "blade_dir": Vector3(0.5, -0.7, -0.4).normalized(),
		"grip2": wr_l2, "blade_dir2": Vector3(-0.5, -0.7, -0.4).normalized()})

## 终态瘫姿: 本身蜷瘫扭折(髋低/躯干折/头侧垂/四肢摊放不对称),
## rig 倾角只负责躺平方向。局部系: y=身长轴, 背躺时+z朝上,
## 扑倒时+z入地, 侧躺时 ss*x 朝上。
func _death_pose_final(d: Dictionary) -> Dictionary:
	var mode := str(d["dir_mode"])
	var ss := float(d["side_sign"])
	var r: Array = d["r"]
	var r0 := float(r[0]); var r1 := float(r[1]); var r2 := float(r[2]); var r3 := float(r[3])
	if mode == "side":
		# 侧瘫: 头垂贴地侧偏, 上侧臂搭身前地面, 下侧臂伸过头顶摊开,
		# 上侧腿弯膝向前搭, 下侧腿伸直拖后; 躯干微蜷扭转
		var hips := Vector3(0, 0.72, 0)
		var torso := Vector3(ss * 0.02, 0.94, 0.04)
		var head := Vector3(-ss * 0.15, 1.24 + r0 * 0.06, 0.12)
		var sh_up := Vector3(ss * 0.20, 1.08, 0.05)
		var sh_low := Vector3(-ss * 0.20, 1.06, 0.03)
		var wr_up := Vector3(ss * 0.04, 0.86 + r1 * 0.18, 0.42) # 搭身前地面
		var wr_low := Vector3(-ss * 0.30, 1.44 + r2 * 0.14, 0.02) # 伸过头摊开
		var knee_up := Vector3(ss * 0.16, 0.46, 0.36) # 弯膝向前
		var ank_up := Vector3(ss * 0.02, 0.16 + r3 * 0.10, 0.34)
		var knee_low := Vector3(-ss * 0.16, 0.38, -0.04) # 伸直拖后
		var ank_low := Vector3(-ss * 0.24, -0.14 - r0 * 0.08, -0.20)
		var sh_r := sh_up if ss > 0.0 else sh_low
		var sh_l := sh_low if ss > 0.0 else sh_up
		var wr_r := wr_up if ss > 0.0 else wr_low
		var wr_l := wr_low if ss > 0.0 else wr_up
		var knee_r := knee_up if ss > 0.0 else knee_low
		var knee_l := knee_low if ss > 0.0 else knee_up
		var ank_r := ank_up if ss > 0.0 else ank_low
		var ank_l := ank_low if ss > 0.0 else ank_up
		return P({"hips": hips, "torso": torso, "head": head,
			"torso_rot": Vector3(0.28, 0.30 + (r1 - 0.5) * 0.4, ss * 0.20),
			"head_rot": Vector3(0.34, 0.45 + (r0 - 0.5) * 0.5, ss * 0.80),
			"sh_r": sh_r, "el_r": sh_r.lerp(wr_r, 0.5) + Vector3(ss * 0.06, 0, 0.12), "wr_r": wr_r,
			"sh_l": sh_l, "el_l": sh_l.lerp(wr_l, 0.5) + Vector3(-ss * 0.04, 0, -0.06), "wr_l": wr_l,
			"hip_r": hips + Vector3(0.11, -0.02, -0.02), "knee_r": knee_r, "ank_r": ank_r,
			"hip_l": hips + Vector3(-0.11, -0.02, 0.02), "knee_l": knee_l, "ank_l": ank_l,
			"grip": wr_r, "blade_dir": Vector3(0.7, 0.3, -0.3).normalized(),
			"grip2": wr_l, "blade_dir2": Vector3(-0.7, 0.3, -0.3).normalized()})
	if mode == "front":
		# 扑瘫: 脸侧偏, 一臂前伸过头, 一臂压在胸下, 一腿弯一腿伸
		return P({"hips": Vector3(0.02, 0.70, 0.02), "torso": Vector3(0.05, 0.92, -0.02),
			"head": Vector3(0.19, 1.18 + r0 * 0.06, -0.05),
			"torso_rot": Vector3(-0.14, -0.32 + (r1 - 0.5) * 0.4, 0.20),
			"head_rot": Vector3(0.36, -0.70 - r0 * 0.3, -0.42),
			"sh_r": Vector3(0.26, 1.00, -0.02), "el_r": Vector3(0.48, 1.16, -0.06),
			"wr_r": Vector3(0.52, 1.44 + r1 * 0.12, -0.04),
			"sh_l": Vector3(-0.20, 0.98, 0.0), "el_l": Vector3(-0.40, 0.84, 0.16),
			"wr_l": Vector3(-0.28, 0.74, 0.30), # 压胸下
			"hip_r": Vector3(0.13, 0.64, 0.0), "knee_r": Vector3(0.46, 0.42, -0.10),
			"ank_r": Vector3(0.40, 0.14 + r2 * 0.12, -0.16),
			"hip_l": Vector3(-0.09, 0.64, 0.04), "knee_l": Vector3(-0.24, 0.34, -0.04),
			"ank_l": Vector3(-0.20, -0.04 - r3 * 0.08, -0.06),
			"grip": Vector3(0.52, 1.44 + r1 * 0.12, -0.04), "blade_dir": Vector3(0.6, 0.7, -0.2).normalized(),
			"grip2": Vector3(-0.28, 0.74, 0.30), "blade_dir2": Vector3(-0.6, 0.4, 0.5).normalized()})
	# back / stab / launch: 背瘫, 头扭向一侧, 一臂举过头摊开一臂身侧,
	# 一膝弯起外翻一腿伸直; 躯干扭折不平直
	var wr_r := Vector3(0.58, 1.38 + r0 * 0.18, 0.02)
	var wr_l := Vector3(-0.56, 0.60 + r1 * 0.22, -0.02)
	if str(d["style"]) == "stab": # 一手仍捂腹, 另一手摊开
		wr_r = Vector3(0.14, 0.82, 0.26)
	var twist := 0.38 + (r1 - 0.5) * 0.5
	if str(d["style"]) == "launch": # 击飞翻滚后扭曲更甚
		twist = 0.65 + r1 * 0.4
	return P({"hips": Vector3(0.03, 0.70, -0.02), "torso": Vector3(-0.04, 0.94, 0.02),
		"head": Vector3(-0.17, 1.22 + r0 * 0.06, 0.05),
		"torso_rot": Vector3(0.20, twist, 0.24),
		"head_rot": Vector3(-0.28, 0.72 + (r0 - 0.5) * 0.5, 0.58),
		"sh_r": Vector3(0.22, 1.02, 0.02), "el_r": Vector3(0.48, 1.16, 0.06), "wr_r": wr_r,
		"sh_l": Vector3(-0.26, 1.00, 0.0), "el_l": Vector3(-0.50, 0.82, 0.04), "wr_l": wr_l,
		"hip_r": Vector3(0.14, 0.64, -0.04), "knee_r": Vector3(0.44, 0.40, 0.18),
		"ank_r": Vector3(0.36, 0.10 + r2 * 0.14, 0.02),
		"hip_l": Vector3(-0.08, 0.64, 0.0), "knee_l": Vector3(-0.26, 0.32, 0.06),
		"ank_l": Vector3(-0.22, -0.06 - r3 * 0.08, -0.02),
		"grip": wr_r, "blade_dir": Vector3(0.75, 0.45 + r0 * 0.3, -0.3).normalized(),
		"grip2": wr_l, "blade_dir2": Vector3(-0.75, 0.3 + r1 * 0.3, -0.3).normalized()})

## 分关节相位混合: 每组关节有自己的起止窗, 塌落顺序
## 腿/髋先 -> 躯干 -> 手臂 -> 头最后 (失力传导, 非整块同步)
func _death_blend(a: Dictionary, b: Dictionary, k: float, wins: Dictionary) -> Dictionary:
	var out := a.duplicate()
	for key in b.keys():
		if not (a.has(key) and a[key] is Vector3 and b[key] is Vector3):
			out[key] = b[key]
			continue
		var w: Vector2 = wins.get(key, Vector2(0.0, 1.0))
		var kk := smoother(clampf((k - w.x) / maxf(w.y, 0.001), 0.0, 1.0))
		out[key] = (a[key] as Vector3).lerp(b[key], kk)
	return out

func _death_wins(leg: Vector2, hips: Vector2, torso: Vector2, arm: Vector2, head: Vector2) -> Dictionary:
	var w := {}
	for kk in ["hip_r", "hip_l", "knee_r", "knee_l", "ank_r", "ank_l", "foot_rot_r", "foot_rot_l"]:
		w[kk] = leg
	w["hips"] = hips
	for kk in ["torso", "torso_rot", "sh_r", "sh_l"]:
		w[kk] = torso
	for kk in ["el_r", "el_l", "wr_r", "wr_l", "grip", "grip2", "blade_dir", "blade_dir2"]:
		w[kk] = arm
	for kk in ["head", "head_rot"]:
		w[kk] = head
	return w

## 瘫软全程姿势: 受击 -> 踉跄 -> 瘫塌(跪坐成团) -> 摊放终态,
## 落地后软弹二次晃动衰减至静止
func _death_pose_at(d: Dictionary, k: float) -> Dictionary:
	var pose: Dictionary = d["start_pose"]
	pose = _death_blend(pose, _death_pose_stagger(d), k,
		_death_wins(Vector2(0.0, 0.16), Vector2(0.0, 0.16), Vector2(0.02, 0.16),
			Vector2(0.04, 0.16), Vector2(0.06, 0.16)))
	if str(d["style"]) == "launch":
		# 击飞腾空四肢拖甩, 落地直接瘫成终态
		pose = _death_blend(pose, _death_pose_final(d), k,
			_death_wins(Vector2(0.38, 0.42), Vector2(0.40, 0.40), Vector2(0.44, 0.38),
				Vector2(0.50, 0.36), Vector2(0.54, 0.34)))
	else:
		pose = _death_blend(pose, _death_pose_collapse(d), k,
			_death_wins(Vector2(0.10, 0.30), Vector2(0.12, 0.32), Vector2(0.20, 0.28),
				Vector2(0.26, 0.26), Vector2(0.30, 0.26)))
		pose = _death_blend(pose, _death_pose_final(d), k,
			_death_wins(Vector2(0.50, 0.36), Vector2(0.54, 0.34), Vector2(0.58, 0.32),
				Vector2(0.66, 0.30), Vector2(0.70, 0.28)))
	# 落地软弹: 躯干/头/四肢二次晃动衰减, k=1 归零完全静止
	if k > 0.84 and k < 1.0:
		var u := (k - 0.84) / 0.16
		var amp := sin(u * PI * 2.0) * (1.0 - u) * 0.055
		pose["torso_rot"] = (pose["torso_rot"] as Vector3) + Vector3(amp, 0, amp * 0.7)
		pose["head_rot"] = (pose["head_rot"] as Vector3) + Vector3(amp * 1.4, amp * 0.6, amp)
		pose["wr_r"] = (pose["wr_r"] as Vector3) + Vector3(0, amp * 0.5, 0)
		pose["wr_l"] = (pose["wr_l"] as Vector3) + Vector3(0, -amp * 0.4, 0)
		pose["ank_r"] = (pose["ank_r"] as Vector3) + Vector3(0, amp * 0.35, 0)
		pose["grip"] = pose["wr_r"]
		pose["grip2"] = pose["wr_l"]
	return pose

func start_death(e: Dictionary, from_pos: Vector3, hit_info: Dictionary) -> void:
	var rig: Rig = e["rig"]
	var to_att := from_pos - rig.position
	to_att.y = 0.0
	if to_att.length() < 0.01:
		to_att = Vector3(sin(rig.rotation.y), 0, cos(rig.rotation.y))
	to_att = to_att.normalized()
	var local := Basis(Vector3.UP, rig.rotation.y).inverse() * to_att
	var dir_mode := "back"
	var side_sign := 0.0
	if absf(local.z) >= absf(local.x):
		dir_mode = "back" if local.z > 0.0 else "front" # 正面受击后仰 / 背后受击前扑
	else:
		dir_mode = "side"
		side_sign = 1.0 if local.x > 0.0 else -1.0 # 攻方在右->向左倒(rot_z+)
	var style := "normal"
	if str(hit_info.get("weapon", "")) == "great" or bool(hit_info.get("bash", false)) \
			or (bool(hit_info.get("heavy", false)) and float(hit_info.get("dmg", 0.0)) >= 24.0):
		style = "launch"
	elif bool(hit_info.get("stab", false)):
		style = "stab"
	var dur := 0.95
	if style == "stab": dur = 1.15
	elif style == "launch": dur = 1.08
	if e["kind"] == "hero": dur = minf(dur, 0.78) # 主角倒地+重生总约1秒
	e["death"] = {"t": 0.0, "dur": dur, "dir_mode": dir_mode, "style": style,
		"side_sign": side_sign, "fall_dir": -to_att, "start_pos": rig.position,
		"yaw": rig.rotation.y, "start_pose": (e.get("pose", pose_guard(e["kind"])) as Dictionary).duplicate(),
		"r": [rng.randf(), rng.randf(), rng.randf(), rng.randf()],
		"final_y": 0.21 if dir_mode == "side" else (0.15 if dir_mode == "front" else 0.17),
		"slide": 2.1 if style == "launch" else (0.28 if style == "stab" else 0.52),
		"landed": false, "done": false}
	apply_pose(e, e["death"]["start_pose"]) # 起手保持受击瞬间姿势, 随后踉跄倾倒

func update_death(e: Dictionary, delta: float) -> bool:
	var d: Dictionary = e.get("death", {})
	if d.is_empty() or bool(d.get("done", false)):
		return true
	var rig: Rig = e["rig"]
	d["t"] = float(d["t"]) + delta
	var k := clampf(float(d["t"]) / float(d["dur"]), 0.0, 1.0)
	var mode := str(d["dir_mode"])
	var ss := float(d["side_sign"])
	var r: Array = d["r"]
	var tilt := Vector3.ZERO
	if mode == "back": tilt = Vector3(-1.45, 0, (float(r[2]) - 0.5) * 0.22)
	elif mode == "front": tilt = Vector3(1.45, 0, (float(r[2]) - 0.5) * 0.22)
	else: tilt = Vector3((float(r[1]) - 0.5) * 0.30, 0, ss * 1.42)
	# 倾倒因子: 先瘫塌(k<0.32 rig 只微倾, 身体靠关节塌落),
	# 再被重力带躺加速 -> 落地过冲软弹回稳 (非刚体整块翻倒)
	var f := 0.0
	if str(d["style"]) == "launch":
		if k < 0.16: f = 0.10 * smoother(k / 0.16)
		elif k < 0.70: f = 0.10 + 1.18 * pow((k - 0.16) / 0.54, 1.35) # 击飞翻滚过冲
		else: f = 1.28 - 0.28 * smoother((k - 0.70) / 0.30) + sin((k - 0.70) / 0.30 * PI) * 0.05
	else:
		if k < 0.38: f = 0.10 * smoother(k / 0.38)
		elif k < 0.82: f = 0.10 + 0.90 * pow((k - 0.38) / 0.44, 1.65)
		else: f = 1.0 + sin((k - 0.82) / 0.18 * PI * 2.0) * (1.0 - (k - 0.82) / 0.18) * 0.030
	# 滑行: 瘫塌时原地沉, 躺倒阶段才滑一小段减速; 击飞远滑+腾空弧线
	var s := smoother(clampf((k - 0.36) / 0.54, 0.0, 1.0))
	if str(d["style"]) == "launch":
		s = 1.0 - pow(1.0 - k, 2.4)
	var start_pos: Vector3 = d["start_pos"]
	var pos := start_pos + (d["fall_dir"] as Vector3) * float(d["slide"]) * s
	pos = collide(pos)
	pos.y = float(d["final_y"]) * smoother(clampf((k - 0.44) / 0.40, 0.0, 1.0))
	if str(d["style"]) == "launch":
		pos.y += sin(clampf((k - 0.10) / 0.62, 0.0, 1.0) * PI) * 0.38
	if k > 0.82:
		pos.y += sin((k - 0.82) / 0.18 * PI) * 0.018 # 落地软弹一下
	rig.position = pos
	var twist := (0.55 if str(d["style"]) == "launch" else 0.14) * (float(r[0]) - 0.5) * 2.0 * s
	rig.rotation = Vector3(tilt.x * f, float(d["yaw"]) + twist, tilt.z * f)
	# 姿势: 受击 -> 踉跄 -> 瘫塌跪坐 -> 摊放终态 (分关节相位, 头最后垂)
	apply_pose(e, _death_pose_at(d, k))
	if k >= 0.82 and not bool(d["landed"]):
		d["landed"] = true
		play_sfx("gear_leather", -11.0, 0.72, rig.position + Vector3(0, 0.3, 0)) # 落地闷响近似
	if k >= 1.0:
		d["done"] = true
		rig.rotation = Vector3(tilt.x, float(d["yaw"]) + twist, tilt.z)
		rig.position.y = float(d["final_y"])
		apply_pose(e, _death_pose_final(d))
		return true
	return false

## 倒地演示 (GIF验证): 后仰/前扑/侧倒/击飞 四段依次击倒同一敌人
func demodeath_setup() -> void:
	for e in entities:
		e["parked"] = e != entities[1]
		if e != entities[1] and e["kind"] != "hero":
			(e["rig"] as Rig).position = Vector3(22.0, 0, -8.0) # 演示场清场
			(e["label"] as Label3D).visible = false
			(e["bar"] as Label3D).visible = false
	(hero_e["rig"] as Rig).position = Vector3(0.4, 0, 2.6)
	apply_pose(hero_e, pose_daily("hero"))
	cam_target = Vector3(2.0, 0.7, 1.0)
	cam_ortho = 4.3
	demodeath_step = 0
	demodeath_t = 0.0

func demodeath_update(delta: float) -> void:
	cam_ortho = 3.6 # 演示近景特写看瘫软 (ready默认镜头会覆盖setup值)
	cam_pan = Vector3(2.0, 0, 1.0) - (hero_e["rig"] as Rig).position # 镜头锁定受害者不跟攻方跳
	cam_target = Vector3(2.0, 0.5, 1.0) # 直接钉住受害者居中, 不等lerp收敛
	if hud_layer:
		hud_layer.visible = false
	demodeath_t += delta
	var victim: Dictionary = entities[1]
	if demodeath_t < (0.35 if demodeath_step == 0 else 1.7): # 每段看完完整倒地再下一段
		return
	if demodeath_step >= 4:
		if demodeath_t > 2.2:
			get_tree().quit()
		return
	# 每段: 复活摆位 -> 按方向最后一击致死 -> 看完整倒地
	var cfgs := [
		[Vector3(0.7, 0, -0.7), {}], # 侧面受击侧倒瘫软特写 (Hao重点)
		[Vector3(-0.7, 0, -0.7), {}], # 正面受击后仰瘫
		[Vector3(0.7, 0, 0.7), {}], # 背后受击前扑瘫
		[Vector3(-0.7, 0, -0.7), {"weapon": "great", "heavy": true, "dmg": 34.0}], # 巨剑击飞瘫
	]
	respawn_enemy(victim, Vector3(2.0, 0, 1.0))
	victim["parked"] = false
	(victim["rig"] as Rig).rotation.y = -2.356 # 面朝西南(镜头侧面)
	apply_pose(victim, pose_guard("claw"))
	var att_dir: Vector3 = cfgs[demodeath_step][0]
	(hero_e["rig"] as Rig).position = Vector3(2.0, 0, 1.0) + att_dir * 1.7
	(hero_e["rig"] as Rig).rotation.y = atan2(-att_dir.x, -att_dir.z)
	apply_pose(hero_e, pose_daily("hero"))
	victim["hp"] = 1.0
	hurt(victim, 10.0, (hero_e["rig"] as Rig).position, 0.48, hero_e, cfgs[demodeath_step][1])
	print("[demodeath] step=", demodeath_step, " mode=", victim["death"]["dir_mode"],
		" style=", victim["death"]["style"])
	demodeath_step += 1
	demodeath_t = 0.0

## 倒地自检: 四方向模式/中间帧不瞬发/终态倾角/主角重生门控
func death_audit() -> void:
	var log: Array = []
	var victim: Dictionary = entities[1]
	var cases := [
		["back", Vector3(-0.7, 0, -0.7), {}],
		["front", Vector3(0.7, 0, 0.7), {}],
		["side", Vector3(0.7, 0, -0.7), {}],
		["launch", Vector3(-0.7, 0, -0.7), {"weapon": "great", "heavy": true, "dmg": 34.0}],
		["stab", Vector3(-0.7, 0, -0.7), {"stab": true, "dmg": 18.0}],
	]
	for c in cases:
		respawn_enemy(victim, Vector3(2.0, 0, 1.0))
		(victim["rig"] as Rig).rotation.y = -2.356
		apply_pose(victim, pose_guard("claw"))
		victim["hp"] = 1.0
		hurt(victim, 10.0, Vector3(2.0, 0, 1.0) + (c[1] as Vector3) * 1.7, 0.48, hero_e, c[2])
		var d: Dictionary = victim["death"]
		var mode_ok: bool = str(d["dir_mode"]) == str(c[0]) or str(d["style"]) == str(c[0])
		update_death(victim, 0.10)
		var rig: Rig = victim["rig"]
		var mid_tilt := maxf(absf(rig.rotation.x), absf(rig.rotation.z))
		var start_xz := Vector3(2.0, 0, 1.0)
		# 瘫软检查: k约0.45 时髋已塌沉(跪坐成团)而 rig 倾角还小
		# (先塌后躺, 非刚体翻); 终态髋低/头侧垂(蜷瘫非站姿旋转)
		var collapse_hips_y := 9.0
		var collapse_tilt := 0.0
		for i in range(40):
			update_death(victim, 0.05)
			if absf(float(d["t"]) / float(d["dur"]) - 0.45) < 0.03:
				collapse_hips_y = ((victim["pose"] as Dictionary)["hips"] as Vector3).y
				collapse_tilt = maxf(absf(rig.rotation.x), absf(rig.rotation.z))
		var end_tilt := maxf(absf(rig.rotation.x), absf(rig.rotation.z))
		var slide := Vector2(rig.position.x - start_xz.x, rig.position.z - start_xz.z).length()
		var fin: Dictionary = _death_pose_final(d)
		var limp_ok: bool = (fin["hips"] as Vector3).y < 0.75 \
			and absf((fin["head"] as Vector3).x) > 0.10
		if str(d["style"]) != "launch":
			limp_ok = limp_ok and collapse_hips_y < 0.58 and collapse_tilt < 0.55
		log.append("%s mode=%s/%s mid_tilt=%.2f collapse_hips=%.2f collapse_tilt=%.2f end_tilt=%.2f slide=%.2f y=%.2f limp=%s %s" % [
			c[0], d["dir_mode"], d["style"], mid_tilt, collapse_hips_y, collapse_tilt,
			end_tilt, slide, rig.position.y, str(limp_ok),
			"PASS" if mode_ok and mid_tilt < 0.45 and end_tilt > 1.30 and limp_ok else "FAIL"])
	# 主角: 倒地动画后才重生, 总时长约1秒
	hero_e["hp"] = 1.0
	hurt(hero_e, 10.0, (hero_e["rig"] as Rig).position + Vector3(1, 0, 1))
	var gate_ok := hero_respawn_t > 0.0
	for i in range(10): # 0.5s: 仍在倒地, 重生计时未走
		update_entity(hero_e, 0.05)
	gate_ok = gate_ok and hero_e["dead"] and hero_respawn_t > 0.29
	var total := 0.5
	while hero_e["dead"] and total < 2.0:
		update_entity(hero_e, 0.05)
		total += 0.05
	log.append("hero_respawn gate=%s total=%.2f dead=%s %s" % [
		str(gate_ok), total, str(hero_e["dead"]),
		"PASS" if gate_ok and not hero_e["dead"] and total < 1.35 else "FAIL"])
	print("DEATH_TEST_DONE ", " | ".join(log))


# ---------- B轮 倒地/搜刮/尸体持久化/街头补充 ----------
# 规则: 普通倒地多为昏迷(35-55s苏醒撤退, 生命18%); 过量伤害>=25%上限
# (重击>=15%)直接死亡; 中等过量>=12%或出血倒地=重伤(不自醒, 出血30s
# 恶化死亡/无出血75s恶化); 昏迷中出血12s转重伤。尸体至少保留300s,
# 之后玩家离开30m外才清理(900s硬上限)。街头补充: 每90s检查, 活跃上限2,
# 倒地后至少45s, 治安热度高时150s且上限1; 从离玩家>=25m街口走入。
const DOWN_WAKE_MIN := 35.0
const DOWN_WAKE_MAX := 55.0
const CORPSE_KEEP_T := 300.0
const CORPSE_HARD_T := 900.0
const STREET_CAP := 2
const STREET_CHECK_T := 90.0
const STREET_MIN_GAP := 45.0

func make_carry(kind: String, uid: int) -> Dictionary:
	# 实际随身财物: 生成一次后随实体/存档走, 不在搜刮时随机重掷
	var r := RandomNumberGenerator.new()
	r.seed = 20261222 + uid * 7919 + (17 if kind == "spear" else 3)
	var items := {}
	if kind == "spear":
		items["part"] = r.randi_range(2, 4)
		items["w_spear"] = 1
		items["head_mask"] = 1
		if r.randf() < 0.35: items["bandage"] = 1
		if r.randf() < 0.20: items["legs_cyber"] = 1
		return {"money": r.randi_range(28, 64), "items": items}
	items["part"] = r.randi_range(1, 3)
	items["w_daggers"] = 1
	if r.randf() < 0.40: items["bandage"] = 1
	if r.randf() < 0.25: items["food_cake"] = 1
	var roll := r.randf()
	if roll < 0.22: items["body_vest"] = 1
	elif roll < 0.40: items["off_buckler"] = 1
	return {"money": r.randi_range(16, 42), "items": items}

func down_label(e: Dictionary) -> String:
	match str(e.get("down_state", "")):
		"unconscious": return "昏迷"
		"critical": return "重伤"
		"dead": return "死亡"
	return ""

func is_downed(e: Dictionary) -> bool:
	return not e.is_empty() and e["kind"] != "hero" and bool(e.get("dead", false)) \
		and str(e.get("down_state", "")) != ""

func carry_empty(e: Dictionary) -> bool:
	var c: Dictionary = e.get("carry", {})
	if int(c.get("money", 0)) > 0:
		return false
	for id in (c.get("items", {}) as Dictionary).keys():
		if int(c["items"][id]) > 0:
			return false
	return true

func sync_looted(e: Dictionary) -> void:
	e["looted"] = carry_empty(e)

func record_story_state(e: Dictionary) -> void:
	var sid := str(e.get("story_id", ""))
	if sid != "":
		story_states[sid] = str(e.get("down_state", "")) if is_downed(e) else str(e.get("state", ""))
		save_dirty = true

func classify_down(e: Dictionary, overkill: float, hit_info: Dictionary) -> String:
	if str(hit_info.get("move", "")) == "出血":
		return "critical"
	var maxhp := float(e["maxhp"])
	var heavy: bool = bool(hit_info.get("heavy", false)) or str(hit_info.get("weapon", "")) == "great"
	if overkill >= maxhp * 0.25 or (heavy and overkill >= maxhp * 0.15):
		return "dead"
	if overkill >= maxhp * 0.12 or (bool(e.get("bleed", false)) and rng.randf() < 0.35):
		return "critical"
	return "unconscious"

func transition_to_dead(e: Dictionary, reason: String) -> void:
	if str(e.get("down_state", "")) == "dead":
		return
	e["down_state"] = "dead"
	e["corpse_t"] = 0.0
	e["bleed"] = false
	e["aggro"] = false
	e["target"] = null
	record_story_state(e)
	log_msg("「%s」确认死亡（%s），尸体将保留数分钟" % [e["name"], reason])
	spawn_float(e, "死亡", Color(0.95, 0.45, 0.40))
	if loot_open_target == e:
		rebuild_loot_panel()
	save_dirty = true

func wake_enemy(e: Dictionary, reason: String) -> void:
	if not is_downed(e) or str(e.get("down_state", "")) != "unconscious":
		return
	var rig: Rig = e["rig"]
	if loot_open_target == e:
		close_loot_panel()
	e["dead"] = false
	e["down_state"] = ""
	e["death"] = {}
	e["hp"] = maxf(12.0, float(e["maxhp"]) * 0.18) # 苏醒保留伤势, 不满血
	e["bleed"] = false
	e["aggro"] = false
	e["target"] = null
	e["act"] = {}
	e["vel"] = Vector3.ZERO
	e["knock_vel"] = Vector3.ZERO
	e["state"] = "flee"
	var best: Vector3 = EXIT_POINTS[0]
	var best_d := 1e9
	for ex in EXIT_POINTS:
		var d := rig.position.distance_to(ex)
		if d < best_d:
			best_d = d
			best = ex
	e["flee_dest"] = best
	# 原始出生点 spawn_home 永不被撤退目的地覆盖 (重试恢复原位)
	rig.position.y = 0.0
	rig.rotation = Vector3(0, rig.rotation.y, 0)
	(e["label"] as Label3D).text = str(e["name"])
	(e["label"] as Label3D).modulate = conflict_label_color(e) \
		if is_conflict_unit(e) else Color(1.0, 0.42, 0.38)
	apply_pose(e, pose_guard(e["kind"]))
	record_story_state(e)
	log_msg("「%s」苏醒撤退（%s），带伤逃向街口" % [e["name"], reason])
	spawn_float(e, "苏醒撤退", Color(0.98, 0.82, 0.45))
	save_dirty = true

func count_scene_nodes(n: Node) -> int:
	var c := 1
	for ch in n.get_children():
		c += count_scene_nodes(ch)
	return c

func cleanup_body(e: Dictionary) -> void:
	# P3-3: 清理后真正释放模型节点(rig/名牌/血条), 只留轻量状态字典;
	# 普通街头尸体不再进存档, 剧情尸体靠 story_states/结果记录不复活,
	# 长期游戏节点数不只增不减
	if loot_open_target == e:
		close_loot_panel()
	e["parked"] = true
	e["state"] = "cleaned"
	e["aggro"] = false
	e["target"] = null
	if is_instance_valid(e.get("rig")):
		e["clean_pos"] = (e["rig"] as Rig).position
		for i in range(rigs.size() - 1, -1, -1):
			if rigs[i]["rig"] == e["rig"]:
				rigs.remove_at(i)
		(e["rig"] as Rig).queue_free()
	if is_instance_valid(e.get("label")):
		(e["label"] as Label3D).queue_free()
	if is_instance_valid(e.get("bar")):
		(e["bar"] as Label3D).queue_free()
	e["rig"] = null
	e["label"] = null
	e["bar"] = null
	e["actor"] = null
	e["freed"] = true
	if str(e.get("story_id", "")) != "":
		story_states[str(e["story_id"])] = "cleaned"
	if is_conflict_unit(e) and not conflict_replace_at.has(str(e["conflict_id"])):
		conflict_replace_at[str(e["conflict_id"])] = conflict_abs_min() + CONFLICT_REPLACE_MIN
	log_msg("街区清理了「%s」的尸体" % e["name"])
	save_dirty = true

func update_down(e: Dictionary, delta: float) -> void:
	var rig: Rig = e["rig"]
	var lab: Label3D = e["label"]
	lab.visible = true
	lab.text = "%s · %s" % [e["name"], down_label(e)]
	lab.modulate = Color(0.98, 0.82, 0.45) if str(e["down_state"]) == "unconscious" \
		else (Color(0.98, 0.55, 0.35) if str(e["down_state"]) == "critical" else Color(0.62, 0.66, 0.70))
	(e["bar"] as Label3D).visible = false
	var done := update_death(e, delta)
	if not done:
		return
	e["down_t"] = float(e.get("down_t", 0.0)) + delta
	# 呼吸微动区分: 昏迷可见/重伤微弱/死亡静止 (姿势仍瘫软终态)
	var final_y := float((e.get("death", {}) as Dictionary).get("final_y", 0.17))
	match str(e["down_state"]):
		"unconscious":
			rig.position.y = final_y + sin(game_t * 2.2 + float(e["phase"])) * 0.008
			if bool(e.get("bleed", false)):
				e["bleed_down_t"] = float(e.get("bleed_down_t", 0.0)) + delta
				if float(e["bleed_down_t"]) >= 12.0:
					e["down_state"] = "critical"
					e["critical_t"] = 30.0
					record_story_state(e)
					log_msg("「%s」昏迷中出血恶化，转为重伤" % e["name"])
					if loot_open_target == e: rebuild_loot_panel()
					return
			e["wake_t"] = float(e.get("wake_t", DOWN_WAKE_MIN)) - delta
			if float(e["wake_t"]) <= 0.0:
				wake_enemy(e, "自然苏醒")
		"critical":
			rig.position.y = final_y + sin(game_t * 1.1 + float(e["phase"])) * 0.003
			e["critical_t"] = float(e.get("critical_t", 30.0)) - delta * (1.0 if bool(e.get("bleed", false)) else 0.4)
			if float(e["critical_t"]) <= 0.0:
				transition_to_dead(e, "重伤出血恶化" if bool(e.get("bleed", false)) else "重伤恶化")
		"dead":
			rig.position.y = final_y
			e["corpse_t"] = float(e.get("corpse_t", 0.0)) + delta
			var hero_d := rig.position.distance_to((hero_e["rig"] as Rig).position) if not hero_e.is_empty() else 999.0
			if float(e["corpse_t"]) >= CORPSE_HARD_T \
					or (float(e["corpse_t"]) >= CORPSE_KEEP_T and hero_d > 30.0):
				cleanup_body(e)

func active_street_enemies() -> int:
	var n := 0
	for e in entities:
		if bool(e.get("street", false)) and not e.get("parked", false) \
				and not bool(e.get("dead", false)) and str(e.get("state", "")) != "flee":
			n += 1
	return n

func enemy_cfg(kind: String) -> Dictionary:
	if kind == "spear":
		return {"armor": Color("#55636f"), "edge": Color("#8494a2"), "cloth": Color("#333a42"),
			"dark": Color("#23282e"), "accent": Color("#59c8e6"), "bulk": 1.15,
			"skin": Color("#c89878"), "hair": Color("#1c1a20"), "style": "security",
			"muscle": 1.12, "pauldron": 0.17, "pouch": true}
	return {"armor": Color("#6e5244"), "edge": Color("#e03a44"), "cloth": Color("#453a32"),
		"dark": Color("#2e2620"), "accent": Color("#c8543c"), "bulk": 1.09,
		"skin": Color("#b57e56"), "hair": Color("#241a14"), "style": "claw",
		"muscle": 1.22, "pouch": true}

func spawn_street_enemy() -> Dictionary:
	# 普通街头补充: 新人从远街口走入, 不复活尸体/剧情敌人, 不刷在玩家眼前
	var hero_pos: Vector3 = (hero_e["rig"] as Rig).position
	var exit_pos := Vector3.ZERO
	var best_d := -1.0
	for ex in EXIT_POINTS:
		var d := hero_pos.distance_to(ex)
		if d > best_d:
			best_d = d
			exit_pos = ex
	if best_d < 25.0:
		return {}
	var kind := "spear" if street_heat >= 2.0 and rng.randf() < 0.65 else ("claw" if rng.randf() < 0.62 else "spear")
	var cfg := enemy_cfg(kind)
	var ename := "长矛安保" if kind == "spear" else "爪刃混混"
	var hp := 230.0 if kind == "spear" else 180.0
	var home := Vector3(-4.2, 0, 3.2) if kind == "claw" else Vector3(4.8, 0, 2.8)
	var e := spawn_entity(kind, ename, exit_pos, PI / 2.0, cfg, kind, hp)
	e["street"] = true
	e["home"] = home
	e["state"] = "enter"
	apply_pose(e, pose_guard(kind))
	log_msg("街口又有动静：「%s」走进街区" % ename)
	save_dirty = true
	return e

func update_street_replenish(delta: float) -> void:
	street_heat = maxf(0.0, street_heat - delta / 180.0) # 热度约3分钟衰减1点
	if is_test_run():
		return
	if game_t < street_next_t:
		return
	var cap := 1 if street_heat >= 2.0 else STREET_CAP
	var interval := 150.0 if street_heat >= 2.0 else STREET_CHECK_T
	street_next_t = game_t + interval
	if active_street_enemies() >= cap:
		return
	if game_t - street_last_down_t < STREET_MIN_GAP:
		street_next_t = street_last_down_t + STREET_MIN_GAP
		return
	spawn_street_enemy()

func kill_entity(e: Dictionary, from_pos: Vector3, attacker: Dictionary = {}, hit_info: Dictionary = {}) -> void:
	if e["dead"]:
		return
	e["hp"] = 0.0
	e["dead"] = true
	e["state"] = "dead"
	e["act"] = {}
	e["vel"] = Vector3.ZERO
	e["knock_vel"] = Vector3.ZERO
	if e["kind"] == "hero":
		e["down_state"] = "dead"
		hero_respawn_t = 0.30 # 倒地动画(.78s)后才开始重生计时+黑闪, 总约1.1s
		if bandage_ring:
			bandage_ring.visible = false
			bandage_lab.visible = false
	else:
		# B轮: 取消5秒消失刷新; 按过量伤害/出血区分昏迷/重伤/死亡
		var ds := classify_down(e, float(hit_info.get("overkill", 0.0)), hit_info)
		e["down_state"] = ds
		e["down_t"] = 0.0
		e["corpse_t"] = 0.0
		e["bleed_down_t"] = 0.0
		e["wake_t"] = rng.randf_range(DOWN_WAKE_MIN, DOWN_WAKE_MAX)
		e["critical_t"] = 30.0 if bool(e.get("bleed", false)) or str(hit_info.get("move", "")) == "出血" else 75.0
		if ds == "critical":
			e["bleed"] = true
		if ds == "dead":
			e["bleed"] = false
		e["aggro"] = false
		e["target"] = null
		sync_looted(e)
		record_story_state(e)
		street_heat = minf(4.0, street_heat + 1.0)
		street_last_down_t = game_t
		if bool(e.get("street", false)):
			street_next_t = maxf(street_next_t, game_t + STREET_MIN_GAP)
	if e["kind"] != "hero" and int(e.get("team", 1)) != 0 \
			and not attacker.is_empty() and int(attacker.get("team", 0)) == 0 \
			and not bool(e.get("counted_down", false)):
		e["counted_down"] = true # 同一敌人苏醒再倒不重复刷击倒经验/任务
		kills_total += 1
		gain_exp(4) # A轮: 击倒只给等级经验, 不给武器熟练度
		check_quests()
	start_death(e, from_pos, hit_info) # 按最后一击方向瘫软倒地, 不瞬发平躺(Hao)
	if e["kind"] == "hero":
		log_msg("你倒在了夜市街上…")
	elif str(e["down_state"]) == "unconscious":
		log_msg("「%s」昏迷倒地，点他搜刮（可能苏醒撤退）" % e["name"])
	elif str(e["down_state"]) == "critical":
		log_msg("「%s」重伤倒地，出血不止会死，点他搜刮" % e["name"])
	else:
		log_msg("「%s」确认死亡，点尸体搜刮（尸体保留数分钟）" % e["name"])
	if not attacker.is_empty() and e["kind"] == "hero":
		auto_engage(e, attacker, "受击")
	save_dirty = true

func hurt(e: Dictionary, dmg: float, from_pos: Vector3, react_dur := 0.48, attacker: Dictionary = {}, hit_info: Dictionary = {}) -> void:
	if e["dead"]:
		return
	if is_conflict_unit(e) and not attacker.is_empty() \
			and str(attacker.get("kind", "")) == "hero":
		conflict_on_hero_hit(e) # P4-C1 玩家介入: 被打阵营敌视, 另一阵营关系+
	var raw_hp := float(e["hp"]) - dmg
	e["hp"] = maxf(0.0, raw_hp)
	e["flash"] = 0.18
	e["aggro"] = true
	spawn_float(e, "-%d" % int(round(dmg)), Color(1.0, 0.55, 0.48))
	if e["kind"] == "hero":
		stats["enemy_dmg"] = float(stats["enemy_dmg"]) + dmg
		add_event("combat", "受伤", "hurt", dmg) # P2-3 连续受伤合并累计
		apply_hero_wound(dmg) # P2-5 部位伤势真实累积
		if not attacker.is_empty() and int(attacker.get("team", 0)) == 1:
			gain_toughness(attacker, dmg) # A轮 受击涨韧性(封顶防刷)
		if rng.randf() < 0.55 * (1.0 - equip_bleed_resist()) and not e["bleed"]:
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
		var hi := hit_info.duplicate()
		hi["overkill"] = maxf(0.0, -raw_hp)
		if not hi.has("dmg"): hi["dmg"] = dmg
		kill_entity(e, from_pos, attacker, hi)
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
	if foe.is_empty() or foe["dead"] or e["dead"]:
		return # 绝不对已倒下目标出招 (自动锁敌验收)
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
	if att["kind"] == "hero":
		dmg *= equip_atk_mult() # P2-4 装备/饥饿/臂伤/过热独立修正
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
		parry_p += float(mastery_bonus()["parry"]) # 50-100招架微增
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
		if foe["kind"] == "hero":
			gain_weapon_skill(hero_weapon, GROWTH_PARRY, att, "招架")
			gain_defense(att, "招架")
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
		if foe["kind"] == "hero":
			gain_weapon_skill(hero_weapon, GROWTH_BLOCK, att, "格挡")
			gain_defense(att, "格挡")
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
	if att["kind"] == "hero":
		# A轮 命中/反击分别结算 (反击命中不叠加普通命中)
		var is_ctr: bool = bool(att.get("act", {}).get("counter", false))
		gain_weapon_skill(hero_weapon,
			GROWTH_COUNTER if is_ctr else GROWTH_HIT, foe,
			"反击" if is_ctr else "命中")
		cyber_heat = clampf(cyber_heat + 4.0, 0.0, 100.0)
	hurt(foe, dmg, arig.position, 0.44 if att_dagger else 0.48, att,
		{"name": str(mv.get("name", "")), "stab": bool(mv.get("stab", false)),
		"heavy": bool(mv.get("heavy", false)), "bash": bool(mv.get("bash", false)),
		"dmg": dmg, "weapon": hero_weapon if att["kind"] == "hero" else str(att["kind"])})


## v0.12fix4 战斗架势持续: 战斗未脱离=全程架势 (走位/绕圈/进退/点击
## 移动/撤退都不放下架势不收武器), 脱离战斗/仇恨解除才收回日常。
## 判定只看仇恨关系不看 state: 点击地面撤退时 state=move、target 清空,
## 但敌人仍 aggro 锁定主角追击 -> 仍在战斗, 必须保持架势面向对手撤退。
## 脱离条件与现行仇恨系统一致: 对手死亡/诊所安全区清仇恨/重生清仇恨;
## 仇恨解除后再留 2.0 秒戒备余势才收武器 (不瞬间放下)。
## 多人PK自动换目标 (Hao): 当前目标倒下后锁定身边最近的其他敌对
## 继续对峙战斗, 无目标才待机收武器。主角/队友/敌人共用。
func nearest_hostile(e: Dictionary, max_dist := 14.0) -> Dictionary:
	var rig: Rig = e["rig"]
	var best: Dictionary = {}
	var best_d := max_dist
	for o in entities:
		if o == e or o["dead"] or o.get("parked", false) or bool(o.get("freed", false)):
			continue
		if not is_hostile_pair(e, o): # P4-C1 阵营敌对判定 (中立不误伤)
			continue
		var d := rig.position.distance_to((o["rig"] as Rig).position)
		if d < best_d:
			best_d = d
			best = o
	return best

func retarget_after_kill(e: Dictionary) -> bool:
	var foe := nearest_hostile(e)
	if foe.is_empty():
		e["target"] = null
		if e["kind"] == "hero":
			e["state"] = "idle"
		return false
	e["target"] = foe
	e["state"] = "combat"
	e["aggro"] = true
	e["cool"] = minf(float(e["cool"]), 0.35)
	foe["aggro"] = true
	var ft: Dictionary = foe.get("target", {}) if foe.get("target", null) != null else {}
	if ft.is_empty() or ft["dead"]:
		foe["target"] = e
	if e["kind"] == "hero":
		log_msg("目标倒下，自动锁定「%s」" % foe["name"])
		spawn_float(e, "锁定%s" % foe["name"], Color(0.55, 0.95, 0.90))
	print("[retarget] ", e["name"], " -> ", foe["name"])
	return true

func combat_foe(e: Dictionary) -> Dictionary:
	if e.is_empty() or e["dead"] or e.get("parked", false):
		return {}
	var rig: Rig = e["rig"]
	var best: Dictionary = {}
	var best_d := 1e9
	for o in entities:
		if o == e or o["dead"] or o.get("parked", false) or bool(o.get("freed", false)):
			continue
		var engaged := false
		if bool(e["aggro"]) and e.get("target", null) == o:
			engaged = true # 我锁定他 (敌人追击/队友交战)
		if e["state"] == "combat" and e.get("target", null) == o:
			engaged = true # 我在对峙他 (主角点敌人)
		if bool(o["aggro"]) and o.get("target", null) == e:
			engaged = true # 他锁定我 (主角点击撤退时靠这条保持架势)
		if int(e.get("team", 0)) == 0 and bool(o["aggro"]) and o.get("target", null) != null \
				and int((o["target"] as Dictionary).get("team", 1)) == 0:
			# 队友: 敌人锁定我方任一成员且在近距 -> 全队戒备 (撤退跟随不放架势)
			if rig.position.distance_to((o["rig"] as Rig).position) < 11.0:
				engaged = true
		if engaged and (is_hostile_pair(e, o) or e.get("target", null) == o \
				or o.get("target", null) == e):
			var d := rig.position.distance_to((o["rig"] as Rig).position)
			if d < best_d:
				best_d = d
				best = o
	return best

func guard_hold(e: Dictionary) -> bool:
	return not combat_foe(e).is_empty() or float(e.get("guard_t", 0.0)) > 0.0


func update_entity(e: Dictionary, delta: float) -> void:
	if e.get("parked", false) or bool(e.get("freed", false)):
		return
	var rig: Rig = e["rig"]
	var lab: Label3D = e["label"]
	var bar: Label3D = e["bar"]
	lab.position = rig.position + Vector3(0, 2.30, 0)
	bar.position = rig.position + Vector3(0, 2.08, 0)
	var frac := clampf(float(e["hp"]) / float(e["maxhp"]), 0, 1)
	bar.text = "█".repeat(int(round(frac * 8.0))) + "░".repeat(8 - int(round(frac * 8.0)))
	lab.visible = e["kind"] != "hero" and (not e["dead"] or is_downed(e))
	bar.visible = not e["dead"] and (e["kind"] == "hero" or e["aggro"] \
		or (is_conflict_unit(e) and conflict_phase != "idle"))
	if e["dead"]:
		var death_done := update_death(e, delta) # 倒地动画期间不可再被打/不挡路(dead已置位)
		if e["kind"] == "hero":
			if death_done and hero_respawn_t > 0.0: # 动画播完才开始重生计时
				hero_respawn_t -= delta
				if respawn_flash:
					respawn_flash.color.a = clampf(0.85 * (1.0 - hero_respawn_t / 0.30), 0.0, 0.85)
				if hero_respawn_t <= 0.0:
					respawn_hero()
			return
		if e["kind"] != "hero":
			update_down(e, delta) # B轮 昏迷苏醒/重伤恶化/尸体保留清理, 不再5秒刷新
		return
	if e["bleed"]:
		# P2收尾 出血可致命: 主角1.6/秒, 敌人1.4/秒, 降到0即倒地(包扎/诊所止血可救)
		e["hp"] = maxf(0.0, float(e["hp"]) - delta * (1.6 if e["kind"] == "hero" else 1.4))
		if e["kind"] == "hero" and float(e["hp"]) <= 60.0 and int(e.get("bleed_warn", 0)) < 1:
			e["bleed_warn"] = 1
			spawn_float(e, "出血危险！", Color(1.0, 0.35, 0.30))
			log_msg("出血危险：生命低于60，不止血会死")
		if float(e["hp"]) <= 0.0:
			kill_entity(e, (e["rig"] as Rig).position + Vector3(0.5, 0, 0.5), {}, {"move": "出血"})
			return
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
	# 日常收武器背负 / 开战拔出: 战斗未脱离全程持械架势, 点击移动/撤退/
	# 跟随/绕圈都不收武器 (v0.12fix4); 只有包扎与脱战才收回背负
	var act_type := str(e["act"].get("type", ""))
	var foe_now := combat_foe(e)
	if not foe_now.is_empty() or act_type in ["attack", "parry", "hit", "dodge"]:
		e["guard_t"] = 2.0 # 交战中刷新戒备余势, 脱战后2秒才放下架势
	else:
		e["guard_t"] = maxf(0.0, float(e.get("guard_t", 0.0)) - delta)
	var want_draw: bool = guard_hold(e)
	if e["state"] == "bandage":
		want_draw = false
	var dk_now := float(e.get("draw_k", 1.0))
	e["draw_k"] = move_toward(dk_now, 1.0 if want_draw else 0.0, delta * 3.5)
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
				if is_instance_valid(foe.get("rig")) and not is_spin and not foe["dead"]:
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
					pose = _follow_upper(pose, Vector3(0, -0.055 * sin(kw * PI * 0.5), -0.05 * kw), Vector3(0, -0.28 * kw, 0))
				elif k < strike_end:
					var ks := smoother((k - wind_end) / maxf(strike_end - wind_end, 0.05))
					pose = blend_pose(mv["wind"], mv["strike"], ks)
					pose = _follow_upper(pose, Vector3(0, -0.03 * sin(ks * PI), 0.07 * ks), Vector3(0, lerpf(-0.28, 0.22, ks), 0))
				else:
					var kr := clampf((k - strike_end) / maxf(1.0 - strike_end, 0.05), 0.0, 1.0)
					# 收招带余势过冲: 先越过戒备位再回正, 不是线性停死
					var kb := smoother(kr) + 0.16 * sin(kr * PI) * (1.0 - kr)
					pose = blend_pose(mv["strike"], pose_guard(e["kind"]), kb)
					pose = _follow_upper(pose, Vector3.ZERO, Vector3(0, 0.22 * (1.0 - smoother(kr)), 0))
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
					pose = _follow_upper(pose, Vector3(0, -0.06 * sin(clampf(k, 0.0, 1.0) * PI), 0), Vector3.ZERO)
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
				dp = _follow_upper(dp, Vector3(0, 0.72, 0) - (dp["hips"] as Vector3),
					Vector3(0.30, 0.4, 0.25) - (dp["torso_rot"] as Vector3))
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
					consume_item("bandage") # P2-4 完成才扣背包绷带1
					heal_wounds(18.0)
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
				# 自动锁敌收招结束即刻生效 (Hao验收): 目标已倒下就在
				# 收招结束这一帧换锁身边最近敌对, 不等下一拍 update,
				# 也不再对尸体出招; 无目标才待机
				var cur_t: Dictionary = e.get("target", {}) if e.get("target", null) != null else {}
				if (cur_t.is_empty() or cur_t["dead"]) and e["state"] == "combat" and not e["dead"]:
					retarget_after_kill(e)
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
				moving = walk_toward(e, e["dest"], delta, 2.85 * (0.5 + 0.5 * float(WEAPON_STATS[hero_weapon]["speed"])) * move_speed_mult())
				run = false
				if not moving:
					e["state"] = "idle"
			"combat":
				var foe2: Dictionary = e.get("target", {}) if e.get("target", null) != null else {}
				if foe2.is_empty() or foe2["dead"]:
					# 目标倒下: 自动锁定身边最近敌对继续打, 无目标才待机
					if retarget_after_kill(e):
						moving = combat_step(e, e["target"], delta)
				else:
					moving = combat_step(e, foe2, delta)
			"loot":
				var corpse: Dictionary = e.get("loot_target", {})
				if corpse.is_empty() or not is_downed(corpse) or corpse.get("parked", false):
					e["state"] = "idle"
				else:
					var cp: Vector3 = (corpse["rig"] as Rig).position
					if rig.position.distance_to(cp) > 1.05:
						moving = walk_toward(e, cp, delta, 2.85 * (0.5 + 0.5 * float(WEAPON_STATS[hero_weapon]["speed"])) * move_speed_mult())
						run = false
					else:
						e["state"] = "idle"
						open_loot_panel(corpse) # B轮 点击倒地者走近打开搜刮栏逐件取
	else:
		# B轮 苏醒撤退: 带伤逃向最近街口, 到达后离开街区(不消失在原地)
		if str(e.get("state", "")) == "flee" and not bool(e.get("aggro", false)):
			var fd: Vector3 = e.get("flee_dest", EXIT_POINTS[0])
			if rig.position.distance_to(fd) <= 1.2:
				e["parked"] = true
				e["state"] = "gone"
				rig.visible = false
				(e["label"] as Label3D).visible = false
				(e["bar"] as Label3D).visible = false
				if str(e.get("story_id", "")) != "":
					story_states[str(e["story_id"])] = "fled"
				log_msg("「%s」撤出街区" % e["name"])
				save_dirty = true
				return
			moving = walk_toward(e, fd, delta, 3.6)
			run = true
		if is_conflict_unit(e) and str(e.get("state", "")) != "flee":
			# P4-C1 巡查/帮派独立行为 (巡查/活动/对峙/交战/敌视玩家)
			moving = conflict_unit_step(e, delta)
			run = bool(e.get("conflict_run", false))
		else:
			# v0.10 队伍AI: 选最近敌对目标; 队友跟随主角/集火主角目标, 敌人仇恨追击
			var hero_pos: Vector3 = (hero_e["rig"] as Rig).position
			var my_team := int(e.get("team", 1))
			if my_team == 1 and hero_pos.x > 6.5 and hero_pos.x < 10.5 and hero_pos.z > -3.0 and hero_pos.z < 3.0:
				e["aggro"] = false # 诊所门口安全区
			var foe: Dictionary = e.get("target", {}) if e.get("target", null) != null else {}
			if str(e.get("state", "")) == "flee" and not bool(e.get("aggro", false)):
				foe = {} # 撤退中不选目标(被玩家点攻设aggro后才重新交战)
			elif foe.is_empty() or foe["dead"] or foe.get("parked", false) or int(foe.get("team", 1)) == my_team:
				# 目标倒下/失效: 锁定身边最近敌对(14m内)继续战斗, 无则清仇恨待机
				var had_target := not foe.is_empty()
				foe = nearest_hostile(e)
				if not foe.is_empty():
					e["target"] = foe
					if had_target and e["aggro"]:
						print("[retarget] ", e["name"], " -> ", foe["name"])
				else:
					e["target"] = null
					if had_target:
						e["aggro"] = false
						if e["state"] == "combat":
							e["state"] = "idle"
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
					if guard_hold(e):
						var gf := combat_foe(e)
						if not gf.is_empty():
							face_toward(e, (gf["rig"] as Rig).position, delta, float(e["turn"]))
						apply_pose(e, blend_pose(e["pose"], pose_guard(e["kind"]), clampf(delta * 6.0, 0, 1)))
					else:
						face_toward(e, hero_pos + Vector3(-4, 0, 0), delta, 5.0)
						apply_pose(e, blend_pose(e["pose"], pose_daily(e["kind"]), clampf(delta * 4.0, 0, 1)))
			elif str(e.get("state", "")) != "flee" and rig.position.distance_to(e["home"]) > 0.8:
				moving = walk_toward(e, e["home"], delta, 2.6)
			else:
				apply_pose(e, blend_pose(e["pose"], pose_guard(e["kind"]) if guard_hold(e) else pose_daily(e["kind"]), clampf(delta * 4.0, 0, 1)))
	if moving:
		var guard_now := guard_hold(e) # 战斗未脱离: 走位全程架势步法
		var vel_now: Vector3 = e.get("vel", Vector3.ZERO)
		var spd_now := vel_now.length()
		# 步频x步幅=移速: 走2.85->步频3.0/步幅0.95; 战斗碎步短步幅高步频;
		# 跑步长步幅。转身角速度也计入步频(小步调整, 不原地旋转滑脚)。
		var turn_spd := absf(float(e.get("ang_vel", 0.0))) * 0.30
		var gait_spd := maxf(spd_now, turn_spd if guard_now else 0.0)
		var step_freq: float
		var stance_frac: float
		if guard_now:
			# 架势滑步: 短步幅高步频, 步频x步幅=移速 (落脚锁定防滑)
			step_freq = clampf(gait_spd / 0.62, 1.9, 3.6)
			stance_frac = 0.60
		elif run:
			step_freq = clampf(gait_spd / 1.15, 2.4, 3.8)
			stance_frac = 0.34
		elif e["state"] == "combat":
			step_freq = clampf(gait_spd / 0.62, 1.9, 3.3)
			stance_frac = 0.60
		else:
			# 步幅须在腿长内: 旧0.95步幅amp0.49超髋踝距被IK封顶=脚悬空僵直
			step_freq = clampf(gait_spd / 0.80, 1.6, 3.6)
			stance_frac = 0.44
		var gait_amp := stance_frac * gait_spd / step_freq if step_freq > 0.01 else 0.3
		e["phase"] = float(e["phase"]) + delta * PI * step_freq
		var fwd_v := Vector3(sin(rig.rotation.y), 0, cos(rig.rotation.y))
		var right_v := Vector3(cos(rig.rotation.y), 0, -sin(rig.rotation.y))
		var step_dir := Vector2(vel_now.dot(right_v), vel_now.dot(fwd_v))
		if step_dir.length() < 0.05:
			step_dir = Vector2(signf(float(e.get("ang_vel", 1.0))), 0.25)
		var wp := pose_walk(e["kind"], float(e["phase"]), run and not guard_now, gait_amp, step_dir, stance_frac, guard_now)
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
				if not e.has(pk) or (e[pk] as Vector3).distance_to(rig.position) > 1.08:
					e[pk] = rig.position + rot_basis * Vector3(cur.x * narrow, cur.y, cur.z)
				var local: Vector3 = rot_basis.inverse() * ((e[pk] as Vector3) - rig.position)
				var hl := Vector2(local.x, local.z)
				if hl.length() > 0.95:
					hl = hl.normalized() * 0.95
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
				if mid_stance and e.has(prev_key) and world_p.distance_to(e[prev_key]) < 0.5:
					# 距离>0.5m=传送/重生帧, 非滑步, 不采样
					var drift: float = world_p.distance_to(e[prev_key]) / delta
					gait_audit["sum"] = float(gait_audit["sum"]) + drift
					gait_audit["n"] = int(gait_audit["n"]) + 1
					gait_audit["max"] = maxf(float(gait_audit["max"]), drift)
				if mid_stance:
					e[prev_key] = world_p
				else:
					e.erase(prev_key)
		if not guard_now and float(e.get("draw_k", 1.0)) < 0.5:
			# 日常行走: 双臂自然摆动, 武器在背上 (战斗中绝不切日常臂)
			# 摆臂与对侧腿同相(右臂随左腿), 幅度足/肘弯随摆动变, 非同手同脚
			var ph2 := float(e["phase"])
			var sw2 := -cos(ph2) * 0.24 # 右腕前后摆
			wp["wr_r"] = Vector3(0.29, 0.83 + maxf(sw2, 0.0) * 0.18, 0.02 + sw2)
			wp["wr_l"] = Vector3(-0.29, 0.83 + maxf(-sw2, 0.0) * 0.18, 0.02 - sw2)
			wp["el_r"] = Vector3(0.34, 1.07, sw2 * 0.45)
			wp["el_l"] = Vector3(-0.34, 1.07, -sw2 * 0.45)
		# 对峙戒备呼吸+重心左右换 (战斗中持械不僵, 走位中同样)
		if guard_now:
			var br := sin(game_t * 1.9 + float(e["phase"]) * 2.0)
			wp = _follow_upper(wp, Vector3(br * 0.035, br * 0.012, 0), Vector3(0, br * 0.07, br * 0.03))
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
			var step_cat := "step_combat" if guard_now else ("step_run" if run else "step_walk")
			var step_vol := -22.0 if guard_now else (-16.0 if run else -19.0)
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
		var daily: bool = not guard_hold(e)
		var idle := pose_daily(e["kind"]) if daily else pose_guard(e["kind"])
		# 自然站立: 呼吸起伏+重心微摆+头肩微动 (幅度克制)
		var br2 := sin(game_t * 1.55 + float(e["phase"]) * 3.0)
		var sway := sin(game_t * 0.62 + float(e["phase"]) * 5.0)
		idle = _follow_upper(idle, Vector3(sway * 0.018, br2 * 0.011, 0),
			Vector3(br2 * 0.012, sway * 0.035, sway * 0.018))
		idle["head_rot"] = (idle["head_rot"] as Vector3 if idle.has("head_rot") else Vector3.ZERO) + Vector3(0, sin(game_t * 0.45 + float(e["phase"]) * 7.0) * 0.09, sway * 0.012)
		idle["sh_r"] = (idle["sh_r"] as Vector3) + Vector3(0, br2 * 0.007, 0)
		idle["sh_l"] = (idle["sh_l"] as Vector3) + Vector3(0, br2 * 0.007, 0)
		apply_pose(e, blend_pose(e["pose"], idle, clampf(delta * 6.0, 0, 1)))

## P2收尾 战败送夜诊所: 承担医疗费用(基础45+伤势+出血), 钱不足进债务;
## 恢复50%生命/止血/伤势减半/疲劳-10, 不再免费满血
func respawn_hero() -> void:
	gain_defeat_growth() # A轮 战败涨防御/韧性(冷却防刷, 见函数)
	var e := hero_e
	var rig: Rig = e["rig"]
	var fee := rescue_fee()
	var money_before := money
	var debt_added := pay_medical(fee)
	last_rescue = {"fee": fee, "paid": money_before - money, "debt_added": debt_added}
	rig.position = Vector3(6.8, 0, -2.6)
	rig.rotation = Vector3(0, 0.0, 0)
	e["death"] = {}
	e["hp"] = float(e["maxhp"]) * 0.5
	e["dead"] = false
	e["bleed"] = false
	e["bleed_warn"] = 0
	for k in wounds.keys():
		wounds[k] = float(wounds[k]) * 0.5
	fatigue = clampf(fatigue - 10.0, 0.0, 100.0)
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
	spawn_float(e, "医疗费 €%d" % fee, Color(1.0, 0.75, 0.45))
	play_sfx("draw", -8.0, 0.9, rig.position + Vector3(0, 1.2, 0))
	log_msg("战败送回夜诊所：医疗费 €%d（实付 €%d%s），生命恢复50%%" % [
		fee, int(last_rescue["paid"]),
		"，欠费 €%d" % debt_added if debt_added > 0 else ""])
	save_dirty = true
	refresh_hud()
	# P3-3: 任务战斗中战败 -> 诊所结算(债务/伤势已保留)后自动触发败北分支
	if not quest_battle.is_empty():
		finish_quest_battle("loss")

# ---------- P3-3 剧情驱动实际战斗 (alley_brawl 武器店前广场) ----------
# 模板: 两名争端成年人弱护甲非致命分隔; 唯一ID alley_brawl:a/b 剧情持久,
# 与普通街头敌人分开管理 (street=false 不参与补充, 清理不影响补充池)。
func alley_cfg(which: String) -> Dictionary:
	if which == "a":
		return {"armor": Color("#6e4a3a"), "edge": Color("#c88a5a"),
			"cloth": Color("#46322a"), "dark": Color("#2a201c"),
			"accent": Color("#e0a060"), "bulk": 1.04, "skin": Color("#c89878"),
			"hair": Color("#1c1410"), "style": "civilian_m", "pouch": true}
	return {"armor": Color("#3e5a66"), "edge": Color("#7ab8c8"),
		"cloth": Color("#2c3e46"), "dark": Color("#1e282e"),
		"accent": Color("#59c8e6"), "bulk": 0.94, "skin": Color("#a8744e"),
		"hair": Color("#14100e"), "style": "civilian_m2", "pouch": true}

func quest_enemies(encounter := "alley_brawl") -> Array:
	var out: Array = []
	for e in entities:
		if str(e.get("quest_encounter", "")) == encounter:
			out.append(e)
	return out

# P3-4A 任务战斗规格 (manifest encounters: 人数/武器/区域/撤退可回来)
const QUEST_BATTLES := {
	"alley_brawl": {"arena": Vector3(-21.0, 0, -10.5), "retreat_r": 18.0,
		"label": "武器店前广场冲突", "foes": [
			["a", "claw", "争端者甲", Vector3(-22.1, 0, -9.4), 2.36, 115.0, 0.02],
			["b", "claw", "争端者乙", Vector3(-19.9, 0, -11.6), -0.79, 115.0, 0.02]]},
	"cart_thugs": {"arena": Vector3(-20.0, 0, 2.0), "retreat_r": 16.0,
		"label": "西支路冲突", "foes": [
			["a", "claw", "短刀打手", Vector3(-21.2, 0, 0.8), 2.2, 115.0, 0.0],
			["b", "claw", "铁管打手", Vector3(-18.8, 0, 3.2), -0.9, 115.0, 0.0]]},
	"ruin_scavengers": {"arena": Vector3(-34.5, 0, 21.5), "retreat_r": 18.0,
		"label": "废楼冲突", "foes": [
			["a", "spear", "长矛拾荒者", Vector3(-36.0, 0, 19.8), 1.2, 150.0, 0.03],
			["b", "claw", "双匕拾荒者", Vector3(-33.0, 0, 20.0), -1.0, 130.0, 0.03],
			["c", "claw", "直刀拾荒者", Vector3(-35.5, 0, 23.0), 0.4, 130.0, 0.03]]},
	"warehouse_guards": {"arena": Vector3(27.5, 0, -19.0), "retreat_r": 18.0,
		"label": "仓库冲突", "foes": [
			["a", "spear", "仓库守卫甲", Vector3(24.5, 0, -19.5), 2.6, 170.0, 0.10],
			["b", "claw", "仓库守卫乙", Vector3(30.5, 0, -19.5), -2.6, 150.0, 0.06]]},
	"assembly_intruders": {"arena": Vector3(0.0, 0, 0.0), "retreat_r": 18.0,
		"label": "中央广场冲突", "foes": [
			["a", "spear", "闯入者领队", Vector3(-3.2, 0, -2.2), 2.2, 210.0, 0.12],
			["b", "claw", "闯入者", Vector3(3.2, 0, -2.2), -2.2, 180.0, 0.10],
			["c", "spear", "闯入者", Vector3(0.0, 0, 4.2), 3.14, 190.0, 0.10]]},
	"ruin_cleanup": {"arena": Vector3(-31.0, 0, 21.5), "retreat_r": 18.0,
		"label": "废楼清障冲突", "foes": [
			["a", "spear", "清障队安保", Vector3(-32.5, 0, 19.5), 1.4, 190.0, 0.08],
			["b", "claw", "清障队打手", Vector3(-32.5, 0, 23.5), -0.6, 160.0, 0.08],
			["c", "claw", "清障队打手", Vector3(-30.5, 0, 21.5), -1.57, 160.0, 0.08]]},
}

## 任务敌人原始出生点: 独立字段 spawn_home, 撤退/离场永不覆盖;
## 旧档 home 已被街口污染时按规格表修复
func quest_spawn_spec(e: Dictionary) -> Array:
	var enc := str(e.get("quest_encounter", ""))
	var sid := str(e.get("story_id", ""))
	if enc == "" or not QUEST_BATTLES.has(enc):
		return []
	var suffix := sid.trim_prefix(enc + ":")
	for fs in QUEST_BATTLES[enc]["foes"]:
		if str(fs[0]) == suffix:
			return fs
	return []

func quest_spawn_home(e: Dictionary) -> Vector3:
	var fs := quest_spawn_spec(e)
	if not fs.is_empty():
		return fs[3]
	return e.get("spawn_home", e.get("home", Vector3.ZERO))

func sync_chain_npcs() -> void:
	# cart 打手 NPC: 未取回且未开战时在场, 取回/开战后离场
	var show_cart := true
	if dlg != null and dlg.flags.has("cart_recovered"):
		show_cart = false
	if not quest_battle.is_empty() and str(quest_battle.get("encounter", "")) == "cart_thugs" \
			and str(quest_battle.get("pending_result", "")) == "":
		show_cart = false
	for n in npcs:
		if bool(n.get("cart", false)):
			(n["rig"] as Rig).visible = show_cart
	# P3-4B 仓库值守人: 仓库战斗进行中退到一旁(隐藏), 战后回岗可再谈
	var show_wh := true
	if not quest_battle.is_empty() \
			and str(quest_battle.get("encounter", "")) == "warehouse_guards" \
			and str(quest_battle.get("pending_result", "")) == "":
		show_wh = false
	# P4-B修复: 值守人追捕中已转入战斗实体, 同步不得恢复普通NPC显示(双人)
	if str(crime_incident.get("state", "")) == "pursuit" \
			and str(crime_incident.get("guard_trigger", "")) == "npc:warehouse_guard":
		show_wh = false
	for n in npcs:
		if bool(n.get("warehouse_guard", false)):
			(n["rig"] as Rig).visible = show_wh
	# P3-4C 结算 NPC: 持关键物品未结算时在场; 战斗中疏散隐藏;
	# delay 结算后留待收束交谈, 其余结算后离场
	var show_asm := false
	if dlg != null:
		if dlg.flags.has("ledger_copy") and not dlg.flags.has("resolution"):
			show_asm = true
		if dlg.flags.has("ending_delay") \
				and not dlg.flags.has("seen_after_delay_street"):
			show_asm = true
	if not quest_battle.is_empty() \
			and str(quest_battle.get("encounter", "")) == "assembly_intruders" \
			and str(quest_battle.get("pending_result", "")) == "":
		show_asm = false
	for n in npcs:
		if bool(n.get("assembly", false)):
			(n["rig"] as Rig).visible = show_asm

func sync_alley_npcs() -> void:
	# 争端 NPC 显隐: 未解决且未开战时在场; 解决/绕行/开战后离场;
	# 结果分支未选完(pending alley_fight)时回来续接, 防卡死
	var show := true
	if dlg != null and (dlg.flags.has("alley_resolved") \
			or dlg.flags.has("alley_skipped")):
		show = false
	if not quest_battle.is_empty() and str(quest_battle.get("pending_result", "")) == "":
		show = false
	if encounter_results.has("alley_brawl") and dlg != null \
			and dlg.pending_node != "alley_fight":
		show = false
	for n in npcs:
		if bool(n.get("alley", false)):
			(n["rig"] as Rig).visible = show
	sync_chain_npcs()

func start_quest_battle(encounter: String, result_node: String) -> bool:
	if not QUEST_BATTLES.has(encounter):
		return false
	var prev := str(encounter_results.get(encounter, ""))
	if prev == "win":
		log_msg("这场冲突已经结束")
		return false
	if prev != "":
		encounter_results.erase(encounter) # 撤退/战败后可回来重试 (剧本允许)
	var spec: Dictionary = QUEST_BATTLES[encounter]
	var arena: Vector3 = spec["arena"]
	quest_battle = {"encounter": encounter, "result_node": result_node,
		"arena": [arena.x, arena.z], "retreat_r": float(spec["retreat_r"]),
		"pending_result": ""}
	var existing := quest_enemies(encounter)
	if existing.is_empty():
		for fs in spec["foes"]:
			# 已死亡/清理/倒地的剧情敌人读档后实体可能不存在, 不得重建复活
			if str(story_states.get(encounter + ":" + str(fs[0]), "")) \
					in ["dead", "cleaned", "critical", "unconscious"]:
				continue
			var cfg: Dictionary = alley_cfg(str(fs[0])) if encounter == "alley_brawl" \
				else enemy_cfg(str(fs[1]))
			var e := spawn_entity(str(fs[1]), str(fs[2]), fs[3], float(fs[4]),
				cfg, str(fs[1]), float(fs[5]))
			e["story_id"] = encounter + ":" + str(fs[0])
			e["quest_encounter"] = encounter
			e["street"] = false
			e["armor"] = float(fs[6])
			e["home"] = fs[3]
			e["spawn_home"] = fs[3] # 原始出生点独立保存, 撤退不覆盖
			e["spawn_rot"] = float(fs[4])
			e["carry"] = {"money": 12, "items": {"bandage": 1} if str(fs[0]) == "b" else {}}
			sync_looted(e)
			existing.append(e)
	else:
		# 重试: 存活者各自回原始出生点再战, 不聚集街口
		# (已死亡/清理者不复活, 人数随存活状态)
		for e in existing:
			if e["dead"] or bool(e.get("freed", false)):
				continue
			if str(e.get("down_state", "")) != "":
				continue # 昏迷/重伤者不强行拉起
			var origin := quest_spawn_home(e)
			e["spawn_home"] = origin
			e["home"] = origin
			e["flee_dest"] = Vector3.ZERO
			(e["rig"] as Rig).position = origin
			var fs2 := quest_spawn_spec(e)
			(e["rig"] as Rig).rotation.y = float(fs2[4]) if not fs2.is_empty() \
				else float(e.get("spawn_rot", 0.0))
			(e["rig"] as Rig).visible = true
			(e["label"] as Label3D).visible = true
			e["parked"] = false
			e["state"] = "idle"
			e["act"] = {}
			e["aggro"] = false
			e["target"] = null
			e["bleed"] = false
			e["hp"] = maxf(float(e["hp"]), float(e["maxhp"]) * 0.7)
	for e in existing:
		if not e["dead"] and not e.get("parked", false) \
				and str(e.get("down_state", "")) == "":
			e["aggro"] = true
			e["target"] = hero_e
			e["state"] = "combat"
			maybe_battle_shout(e)
	sync_alley_npcs()
	sync_chain_npcs()
	add_event("quest", str(spec["label"]) + "开始", encounter + "_start", 1.0)
	log_msg("冲突开始（离开区域即撤退，撤退后可回来）")
	for e in existing:
		if not e["dead"] and str(e.get("down_state", "")) == "":
			cmd_attack(e)
			break
	save_dirty = true
	return true

func finish_quest_battle(outcome: String) -> void:
	if quest_battle.is_empty():
		return
	var encounter := str(quest_battle.get("encounter", "alley_brawl"))
	encounter_results[encounter] = outcome # 实际结果持久化, 分支只认它
	quest_battle["pending_result"] = outcome
	if outcome == "retreat":
		for e in quest_enemies(encounter):
			if not e["dead"] and not e.get("parked", false):
				e["aggro"] = false
				e["target"] = null
				e["act"] = {}
				e["state"] = "flee"
				var best: Vector3 = EXIT_POINTS[0]
				var bd := 1e9
				for ex in EXIT_POINTS:
					var d := (e["rig"] as Rig).position.distance_to(ex)
					if d < bd:
						bd = d
						best = ex
				e["flee_dest"] = best
				# 只记撤退目的地, 不覆盖 home/spawn_home 原始出生点
				record_story_state(e)
	if outcome == "win":
		for e in quest_enemies(encounter):
			e["aggro"] = false
			e["target"] = null
	add_event("quest", "冲突结果：" + {"win": "制止", "retreat": "撤退",
		"loss": "战败"}[outcome], encounter + "_result", 1.0)
	save_dirty = true
	sync_alley_npcs()
	sync_chain_npcs()

func update_quest_battle() -> void:
	if quest_battle.is_empty():
		return
	var pending := str(quest_battle.get("pending_result", ""))
	if pending != "":
		# 结果分支自动打开 (只显示实际结果对应原文选项, 不能点选结果)
		if dlg_panel != null and not dlg_open and shop_open_id == "":
			var node_id := str(quest_battle.get("result_node", "alley_fight"))
			quest_battle = {}
			dlg.start(node_id, dlg.node_owner(node_id))
			dlg_open = true
			dlg_panel.visible = true
			if dlg_shop_btn:
				dlg_shop_btn.visible = false
			refresh_dialogue()
			sync_alley_npcs()
		return
	if hero_e.is_empty() or hero_e["dead"]:
		return # 战败由 respawn_hero 结算后触发 loss
	var foes := quest_enemies(str(quest_battle.get("encounter", "alley_brawl")))
	if foes.is_empty():
		return
	var all_down := true
	for e in foes:
		if not e["dead"] and str(e.get("state", "")) not in ["flee", "gone", "cleaned"] \
				and not e.get("parked", false):
			all_down = false
	if all_down:
		finish_quest_battle("win") # 两人均昏迷/重伤/死亡/逃离=制止成功
		return
	var arena_arr: Array = quest_battle.get("arena", [ALLEY_ARENA.x, ALLEY_ARENA.z])
	var arena := Vector3(float(arena_arr[0]), 0, float(arena_arr[1]))
	if (hero_e["rig"] as Rig).position.distance_to(arena) > float(quest_battle.get("retreat_r", ALLEY_RETREAT_R)):
		finish_quest_battle("retreat") # 脱离广场区域=撤退, 对方停手离场

func respawn_enemy(e: Dictionary, force_pos := Vector3.INF) -> void:
	var rig: Rig = e["rig"]
	var hero_pos: Vector3 = (hero_e["rig"] as Rig).position
	# v0.7 刷新点分布新区: 西街/废墟院落/北街西/北街东/东街/南街, 取离主角最远
	var points := [Vector3(-16.0, 0, -13.4), Vector3(16.0, 0, -13.4), Vector3(-16.0, 0, 11.0),
		Vector3(16.0, 0, 11.0), Vector3(-16.0, 0, 2.5), Vector3(16.0, 0, 13.0), Vector3(0.0, 0, -13.4)]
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
	e["death"] = {}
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
	e["growth_def_gain"] = 0.0 # A轮 新一轮交战重置防御/韧性封顶计数
	e["growth_tough_gain"] = 0.0
	e["growth_hits_taken"] = 0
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
			if a.get("parked", false) or b.get("parked", false) \
					or bool(a.get("freed", false)) or bool(b.get("freed", false)):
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
	var gfoe := combat_foe(e)
	if not gfoe.is_empty():
		# 战斗未脱离的点击移动/撤退/跟随: 全程面向对手架势走位,
		# 移动方向与朝向的夹角决定进退/侧移/后撤步法 (step_dir)
		face_toward(e, (gfoe["rig"] as Rig).position, delta, float(e["turn"]))
	else:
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
		want_vel = approach_dir * float(e["run_speed"]) * (float(WEAPON_STATS[hero_weapon]["speed"]) * move_speed_mult() if e["kind"] == "hero" else 1.0)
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
	_handle_scroll_input(event)

func _unhandled_input(event: InputEvent) -> void:
	if demo:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F9:
			set_dev_mode(not dev_mode)
			return
		if event.keycode == KEY_ESCAPE and menu_open_id != "":
			close_menu()
			return
	if menu_open_id != "":
		return # 菜单打开时地图不接收点击/拖动/缩放, 防误触
	# 捏合 (Mac 触控板/iPad 双指) 与触控板滚动缩放
	if event is InputEventMagnifyGesture:
		zoom_at(event.position, cam_zoom * event.factor)
		return
	if event is InputEventPanGesture:
		zoom_at(event.position, cam_zoom * exp(-event.delta.y * 0.012))
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: if dev_mode: switch_weapon("katana")
			KEY_2: if dev_mode: switch_weapon("spear")
			KEY_3: if dev_mode: switch_weapon("daggers")
			KEY_4: if dev_mode: switch_weapon("great")
			KEY_5: if dev_mode: switch_weapon("single")
			KEY_6: if dev_mode: switch_weapon("shield")
			KEY_EQUAL, KEY_KP_ADD: set_zoom(cam_zoom * 1.15)
			KEY_MINUS, KEY_KP_SUBTRACT: set_zoom(cam_zoom / 1.15)
			KEY_0: if dev_mode: reset_camera()
			KEY_SPACE: if dev_mode: set_game_speed(1.0 if game_speed == 0.0 else 0.0)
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
	if shop_open_id != "" or menu_open_id != "" or dlg_open or not loot_open_target.is_empty() \
			or crime_panel_mode != "":
		return
	if try_interact_at(at):
		return
	# 先点敌人/尸体: 取屏幕距离最近者(战斗中点另一敌人不被先列者截胡)
	var best_e: Dictionary = {}
	var best_d := 85.0
	for e in entities:
		if e["kind"] == "hero" or int(e.get("team", 1)) == 0 or e.get("parked", false):
			continue
		var sp := cam.unproject_position((e["rig"] as Rig).position + Vector3(0, 1.0, 0))
		var d := sp.distance_to(at)
		if d < best_d:
			best_d = d
			best_e = e
	if not best_e.is_empty():
		if best_e["dead"]:
			cmd_loot(best_e)
		else:
			cmd_attack(best_e)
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
		if e["kind"] == "hero" or bool(e.get("freed", false)):
			continue # 已清理释放模型的实体不参与编成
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

## P2-1 HUD 审计: 真实注入点击/触摸, 验按钮消费不穿透地图/菜单防误触/开发模式默认隐藏
func hud_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	if dev_panel.visible: fails.append("dev_visible_by_default")
	# 右列五入口+地图: 平面图标代替文字 (有 HudIcon, 无常驻文字标签, 提示名齐)
	for eid in ["bag", "char", "quest", "team", "settings"]:
		var eb2: Button = entry_btns.get(eid)
		if eb2 == null or not eb2.has_meta("hud_icon"):
			fails.append("entry_no_icon:" + eid)
			continue
		if eb2.tooltip_text == "": fails.append("entry_no_tooltip:" + eid)
		for ch in eb2.get_children():
			if ch is Label:
				fails.append("entry_has_text_label:" + eid)
	# 底部攻/防/守/包扎: 平面图标代替文字 (刀/刀+盾/盾/绷带), 包扎仅数量角标
	for snm in ["进攻", "防反", "死守", "包扎"]:
		var sb2: Button = stance_btns.get(snm)
		if sb2 == null or not sb2.has_meta("hud_icon"):
			fails.append("stance_no_icon:" + snm)
			continue
		if sb2.tooltip_text == "": fails.append("stance_no_tooltip:" + snm)
		for ch2 in sb2.get_children():
			if ch2 is Label and not (snm == "包扎" and (ch2 as Label).text.begins_with("×")):
				fails.append("stance_has_text_label:" + snm)
	var dest0: Vector3 = hero_e["dest"]
	# 鼠标点「进攻」图标: 应切打法, 不应给主角下移动指令
	var atk: Button = stance_btns["进攻"]
	var c := atk.get_global_rect().get_center()
	var mot := InputEventMouseMotion.new()
	mot.position = c
	get_viewport().push_input(mot, true) # local coords
	await get_tree().process_frame
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = c
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		get_viewport().push_input(ev, true) # local coords
		await get_tree().process_frame
		await get_tree().process_frame
	if stance != "进攻": fails.append("stance_click_no_effect")
	if hero_e["has_dest"] or hero_e["dest"] != dest0: fails.append("stance_click_penetrated_map")
	# 触摸点「设置」入口: 应开菜单
	var setb: Button = entry_btns["settings"]
	var c2 := setb.get_global_rect().get_center()
	for pressed in [true, false]:
		var tev := InputEventScreenTouch.new()
		tev.index = 0
		tev.pressed = pressed
		tev.position = c2
		get_viewport().push_input(tev, true) # local coords
		await get_tree().process_frame
	if menu_open_id != "settings": fails.append("settings_touch_no_open:" + menu_open_id)
	# 菜单打开时点地图中央: 不移动
	var vp := get_viewport().get_visible_rect().size
	for pressed in [true, false]:
		var ev2 := InputEventMouseButton.new()
		ev2.button_index = MOUSE_BUTTON_LEFT
		ev2.pressed = pressed
		ev2.position = Vector2(vp.x * 0.5, vp.y * 0.45)
		get_viewport().push_input(ev2, true) # local coords
		await get_tree().process_frame
	if hero_e["has_dest"]: fails.append("menu_open_map_click_moved")
	close_menu()
	# F9 开关开发模式
	for i in range(2):
		var kev := InputEventKey.new()
		kev.keycode = KEY_F9
		kev.pressed = true
		get_viewport().push_input(kev, true) # local coords
		await get_tree().process_frame
		if i == 0 and not dev_panel.visible: fails.append("f9_dev_not_shown")
		if i == 1 and dev_panel.visible: fails.append("f9_dev_not_hidden")
	# P2-2: 点小地图展开全图(不瞬移/不下移动指令), 再点关闭
	if minimap_view == null or minimap_btn == null:
		fails.append("minimap_missing")
	else:
		var hp_before: Vector3 = (hero_e["rig"] as Rig).position
		var mc := minimap_btn.get_global_rect().get_center()
		for pressed in [true, false]:
			var mev := InputEventMouseButton.new()
			mev.button_index = MOUSE_BUTTON_LEFT
			mev.pressed = pressed
			mev.position = mc
			get_viewport().push_input(mev, true)
			await get_tree().process_frame
		if menu_open_id != "map" or not fullmap_panel.visible:
			fails.append("minimap_click_no_fullmap:" + menu_open_id)
		if hero_e["has_dest"] or (hero_e["rig"] as Rig).position.distance_to(hp_before) > 0.01:
			fails.append("minimap_click_teleport_or_move")
		var fc := fullmap_panel.get_global_rect().get_center()
		for pressed in [true, false]:
			var fev := InputEventMouseButton.new()
			fev.button_index = MOUSE_BUTTON_LEFT
			fev.pressed = pressed
			fev.position = fc
			get_viewport().push_input(fev, true)
			await get_tree().process_frame
		if menu_open_id != "" or fullmap_panel.visible:
			fails.append("fullmap_click_no_close:" + menu_open_id)
	# P2-3: 事件栏默认3条, 点栏头展开历史, 关闭恢复
	if event_labels.size() != 3:
		fails.append("event_bar_not_3")
	if event_head_btn == null:
		fails.append("event_head_missing")
	else:
		var ec := event_head_btn.get_global_rect().get_center()
		for pressed in [true, false]:
			var eev := InputEventMouseButton.new()
			eev.button_index = MOUSE_BUTTON_LEFT
			eev.pressed = pressed
			eev.position = ec
			get_viewport().push_input(eev, true)
			await get_tree().process_frame
		if menu_open_id != "log" or not event_panel.visible:
			fails.append("event_head_no_history:" + menu_open_id)
		close_menu()
		if event_panel.visible:
			fails.append("event_history_no_close")
	print("HUD_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
		" stance=", stance, " menu=", menu_open_id, " dev=", dev_mode)
	get_tree().quit()

# ---------- P2-2 小地图 + P2-3 事件栏 (只加 UI/记录层) ----------
# 小地图数据与世界同源: 道路=WALK_RECTS, 建筑=obstacles 碰撞矩形,
# 店铺=interact_points+初版五摊/夜诊所/蛋烘糕坐标, 街口=EXIT_POINTS。
# 不手绘假图, 建筑绝不画成道路。敌人仅 <=14m 或已仇恨(已发现)显示。
# 事件栏: 分类颜色/合并/筛选/时间戳, 与右列日志入口同一数据;
# 最小存档 user://ye_shi_save.json 只存事件记录+已发现店铺, 非完整存档系统。

const MAP_ENEMY_RADIUS := 14.0 # 与自动锁敌范围一致
const MAP_DISCOVER_RADIUS := 8.0
var map_test := false
var event_test := false
var minimap_btn: Button
var minimap_view: MinimapView
var fullmap_panel: Panel
var fullmap_view: MinimapView
var map_tick := 0.0
var discover_tick := 0.0
var discovered_shops := {}
var _map_shops_cache: Array = []
var events: Array = [] # {t,cat,text,base,key,count,amount,amount2}
var event_labels: Array = []
var event_head_btn: Button
var event_panel: Panel
var event_list_box: VBoxContainer
var event_filter := "all"
var event_filter_btns := {}
var save_path := "user://ye_shi_save.json"
var save_dirty := false
var save_tick := 0.0
const EVENT_COLORS := {
	"combat": Color(0.98, 0.58, 0.50), "loot": Color(0.98, 0.85, 0.50),
	"trade": Color(0.55, 0.95, 0.80), "npc": Color(0.68, 0.82, 0.98),
	"quest": Color(0.88, 0.72, 0.98)}
const EVENT_CAT_NAMES := {"combat": "战斗", "loot": "拾取", "trade": "交易",
	"npc": "NPC", "quest": "任务"}

class MinimapView:
	extends Control
	var roads: Array = [] # [Rect2, Color]
	var buildings: Array = [] # Rect2
	var shops: Array = [] # {name, pos:Vector2, disc:bool}
	var exits: Array = [] # Vector2
	var enemies: Array = [] # Vector2
	var target := Vector2.ZERO # P3-2 日志目标标记
	var has_target := false
	var player := Vector2.ZERO
	var player_dir := Vector2(0, 1)
	var bounds := Rect2(-70.0, -50.0, 106.0, 79.0) # = WORLD_BOUNDS
	var full_mode := false
	var font_ref: Font
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true # 裁切范围外道路/建筑, 不溢出盖货币
	func map_rect() -> Rect2:
		var pad := 14.0 if full_mode else 6.0
		var avail := size - Vector2(pad * 2.0, pad * 2.0)
		var sc := minf(avail.x / bounds.size.x, avail.y / bounds.size.y)
		var w := bounds.size.x * sc
		var h := bounds.size.y * sc
		return Rect2((size.x - w) * 0.5, (size.y - h) * 0.5, w, h)
	func world_to_map(p: Vector2) -> Vector2:
		var r := map_rect()
		return r.position + Vector2(
			(p.x - bounds.position.x) / bounds.size.x * r.size.x,
			(p.y - bounds.position.y) / bounds.size.y * r.size.y)
	func map_to_world(p: Vector2) -> Vector2:
		var r := map_rect()
		return bounds.position + Vector2(
			(p.x - r.position.x) / r.size.x * bounds.size.x,
			(p.y - r.position.y) / r.size.y * bounds.size.y)
	func rect_to_map(r: Rect2) -> Rect2:
		var a := world_to_map(r.position)
		var b := world_to_map(r.end)
		return Rect2(a, b - a)
	func is_road_at(p: Vector2) -> bool:
		var on_road := false
		for rd in roads:
			if (rd[0] as Rect2).has_point(p):
				on_road = true
				break
		if not on_road:
			return false
		for b in buildings:
			if (b as Rect2).has_point(p):
				return false # 建筑覆盖道路, 绝不显示为道路
		return true
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.08, 0.10, 0.90))
		for rd in roads:
			draw_rect(rect_to_map(rd[0]), rd[1])
		for b in buildings:
			var br := rect_to_map(b)
			if br.size.x < 1.0 or br.size.y < 1.0:
				continue
			draw_rect(br, Color(0.12, 0.14, 0.18, 0.98))
			if full_mode or br.size.x > 7.0:
				draw_rect(br, Color(0.30, 0.34, 0.40, 0.85), false, 1.0)
		# 双街口: 琥珀菱形
		for ex in exits:
			var c := world_to_map(ex)
			var r := 6.0 if full_mode else 4.0
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r),
				c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]),
				Color(0.98, 0.78, 0.35))
			if full_mode and font_ref:
				draw_string(font_ref, c + Vector2(-24, r + 15),
					"西街口" if ex.x < 0.0 else "东街口",
					HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.98, 0.85, 0.55))
		# 已发现店铺: 暖黄点+圈, 全图标名; 未发现不显示
		for sh in shops:
			if not sh["disc"]:
				continue
			var c2 := world_to_map(sh["pos"])
			draw_circle(c2, 4.6 if full_mode else 3.2, Color(0.98, 0.80, 0.42))
			draw_arc(c2, 7.0 if full_mode else 5.0, 0, TAU, 24,
				Color(0.98, 0.80, 0.42, 0.65), 1.4)
			if full_mode and font_ref:
				draw_string(font_ref, c2 + Vector2(9, 5), str(sh["name"]),
					HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.94, 0.90, 0.80))
		# 敌对: 暗红点 (仅近距/已发现, 由外层过滤)
		for en in enemies:
			var c3 := world_to_map(en)
			draw_circle(c3, 4.4 if full_mode else 3.4, Color(0.62, 0.16, 0.14))
			draw_arc(c3, 4.4 if full_mode else 3.4, 0, TAU, 20,
				Color(0.92, 0.42, 0.36, 0.9), 1.2)
		# P3-2 日志目标: 紫菱形 (全图带「目标」字)
		if has_target:
			var tc := world_to_map(target)
			var tr := 8.0 if full_mode else 6.0
			draw_colored_polygon(PackedVector2Array([tc + Vector2(0, -tr),
				tc + Vector2(tr, 0), tc + Vector2(0, tr), tc + Vector2(-tr, 0)]),
				Color(0.85, 0.55, 1.0))
			draw_arc(tc, tr + 3.0, 0, TAU, 24, Color(0.85, 0.55, 1.0, 0.7), 1.4)
			if full_mode and font_ref:
				draw_string(font_ref, tc + Vector2(12, 5), "目标",
					HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.90, 0.72, 1.0))
		# 玩家: 青色方向三角+白心
		var pc := world_to_map(player)
		var d := player_dir.normalized()
		if d.length() < 0.1:
			d = Vector2(0, 1)
		var nor := Vector2(-d.y, d.x)
		var pr := 8.0 if full_mode else 6.0
		draw_colored_polygon(PackedVector2Array([pc + d * pr,
			pc - d * pr * 0.72 + nor * pr * 0.58,
			pc - d * pr * 0.72 - nor * pr * 0.58]), Color(0.30, 0.95, 0.90))
		draw_circle(pc, 2.0, Color(0.96, 1.0, 1.0))
		if font_ref:
			draw_string(font_ref, Vector2(8, 18), "北",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 13 if full_mode else 11,
				Color(0.62, 0.78, 0.84))

func map_shops() -> Array:
	if not _map_shops_cache.is_empty():
		return _map_shops_cache
	var out: Array = []
	for ip in interact_points:
		out.append({"id": ip["id"], "name": ip["name"],
			"pos": Vector2((ip["pos"] as Vector3).x, (ip["pos"] as Vector3).z)})
	# 初版五摊+夜诊所+蛋烘糕 (原坐标, 与 build_stalls_and_signs 同源)
	for spec in [["clinic", "夜诊所", Vector2(6.4, -6.9)],
			["bbq", "串烧摊", Vector2(-6.3, -5.0)],
			["repair", "修理摊", Vector2(-2.3, -5.95)],
			["noodle", "面馆", Vector2(1.45, -5.45)],
			["supply", "补给摊", Vector2(-8.9, -0.6)],
			["liquor", "酒水摊", Vector2(-8.7, 3.4)],
			["egg", "蛋烘糕", Vector2(10.55, 3.6)]]:
		out.append({"id": spec[0], "name": spec[1], "pos": spec[2]})
	_map_shops_cache = out
	return out

func visible_enemies() -> Array:
	var out: Array = []
	if hero_e.is_empty():
		return out
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	for e in entities:
		if e["kind"] == "hero" or int(e.get("team", 1)) == 0:
			continue
		if e["dead"] or e.get("parked", false) or str(e.get("state", "")) == "flee":
			continue
		if is_conflict_unit(e) and not bool(e.get("hero_hostile", false)) \
				and hero_e.get("target", null) != e:
			continue # P4-C1 中立巡查/帮派不标红点, 敌视玩家才显示
		var ep: Vector3 = (e["rig"] as Rig).position
		# 仅近距离(<=14m)或已发现(仇恨中)才显示, 脱离即消失
		if hp.distance_to(ep) <= MAP_ENEMY_RADIUS or bool(e.get("aggro", false)):
			out.append(e)
	return out

func refresh_map_data(view: MinimapView) -> void:
	if view == null or hero_e.is_empty():
		return
	var roads: Array = []
	for i in range(WALK_RECTS.size()):
		var c := Color(0.46, 0.48, 0.52, 0.96) # 灰色道路
		if i == 0:
			c = Color(0.52, 0.53, 0.56, 0.96) # 中央广场稍亮
		elif i == 6:
			c = Color(0.20, 0.28, 0.42, 0.96) # 篮球场深蓝
		roads.append([WALK_RECTS[i], c])
	view.roads = roads
	var blds: Array = []
	for r in obstacles:
		var rr: Rect2 = r
		if rr.get_area() >= 1.2 and rr.size.x >= 0.7 and rr.size.y >= 0.7:
			blds.append(rr)
	view.buildings = blds
	var shs: Array = []
	for sh in map_shops():
		shs.append({"name": sh["name"], "pos": sh["pos"],
			"disc": bool(discovered_shops.get(sh["id"], false))})
	view.shops = shs
	var exs: Array = []
	for ex in EXIT_POINTS:
		exs.append(Vector2(ex.x, ex.z))
	view.exits = exs
	var ens: Array = []
	for e in visible_enemies():
		var ep: Vector3 = (e["rig"] as Rig).position
		ens.append(Vector2(ep.x, ep.z))
	view.enemies = ens
	view.has_target = not objectives.is_empty()
	if view.has_target:
		var tp: Array = objectives[0].get("pos", [0.0, 0.0])
		view.target = Vector2(float(tp[0]), float(tp[1]))
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	view.player = Vector2(hp.x, hp.z)
	if view.full_mode:
		view.bounds = WORLD_BOUNDS
	else:
		var district := Rect2(-42.0, -32.0, 78.0, 61.0) # 街区裁切放大, 清晰优先
		view.bounds = district if district.grow(-2.0).has_point(view.player) else WORLD_BOUNDS
	var ry: float = (hero_e["rig"] as Rig).rotation.y
	view.player_dir = Vector2(-sin(ry), -cos(ry)) # 与 atan2(-dx,-dz) 朝向约定一致
	view.queue_redraw()

func mark_shop_discovered(id: String, announce := true) -> void:
	if discovered_shops.get(id, false):
		return
	discovered_shops[id] = true
	save_dirty = true
	if announce:
		for sh in map_shops():
			if sh["id"] == id:
				add_event("npc", "发现店铺：「%s」" % sh["name"], "disc:" + id)
				break

func check_shop_discovery() -> void:
	if hero_e.is_empty():
		return
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	for sh in map_shops():
		if discovered_shops.get(sh["id"], false):
			continue
		var sp: Vector2 = sh["pos"]
		if Vector2(hp.x, hp.z).distance_to(sp) <= MAP_DISCOVER_RADIUS:
			mark_shop_discovered(sh["id"], hud_shot == "")

# ---- 事件栏 ----
func classify_log(s: String) -> Array:
	# 返回 [cat, merge_key, amount, amount2]; [] = 无意义消息不入栏
	for pre in ["换武器", "打法：", "倍速：", "视角回正", "声音已开启",
			"画质：", "点地面移动", "锁定「", "目标倒下，自动锁定",
			"前往「", "蹲下包扎中", "3对3开始", "格挡反击"]:
		if s.begins_with(pre):
			return []
	if "熟练度：" in s:
		return []
	# 事件栏降噪: 逐次成长获得不显示, 仅升级/档位提升提示
	if s.begins_with("成长："):
		return []
	if s.begins_with("搜刮取走") or s.begins_with("搜刮：") and "零件" not in s:
		return ["loot", "", 0.0, 0.0]
	if s.begins_with("搜刮："):
		var nums := []
		var cur := ""
		for ch in s:
			if ch.is_valid_int():
				cur += ch
			elif cur != "":
				nums.append(int(cur)); cur = ""
		if cur != "":
			nums.append(int(cur))
		return ["loot", "loot", float(nums[1]) if nums.size() > 1 else 0.0,
			float(nums[0]) if nums.size() > 0 else 0.0]
	if ("倒下了" in s or "昏迷" in s or "重伤倒地" in s or "确认死亡" in s or "苏醒撤退" in s) and not s.begins_with("你"):
		return ["combat", "kill", 0.0, 0.0]
	if s.begins_with("你倒在了") or s.begins_with("出血了") \
			or "包扎被" in s or "出招被打断" in s:
		return ["combat", "", 0.0, 0.0]
	if "招架" in s or "格挡" in s or "闪身" in s:
		return [] # 连续攻防微事件不刷栏
	if s.begins_with("战败") or s.begins_with("医疗") or s.begins_with("诊所") \
			or s.begins_with("偿还医疗") or s.begins_with("收入抵扣") or s.begins_with("债务"):
		return ["trade", "", 0.0, 0.0]
	for pre2 in ["买了", "卖零件", "卖出", "欧元不足", "睡了一晚", "小睡",
			"一杯下肚", "请全场", "义体修复", "义体校准", "武器外观", "换上",
			"装备：", "卸下：", "吃了"]:
		if s.begins_with(pre2):
			return ["trade", "", 0.0, 0.0]
	if s.begins_with("拾取："):
		return ["loot", "", 0.0, 0.0]
	for w in ["目击", "偷窃", "通缉", "罚金", "守卫", "结案", "追捕", "搜刮货箱", "前往货箱",
			"街区冲突", "巡查", "帮派", "南街"]:
		if w in s:
			return ["npc", "", 0.0, 0.0]
	if s.begins_with("任务完成") or s.begins_with("任务奖励") \
			or "熟练度提升" in s or "防御提升" in s \
			or "韧性提升" in s or s.begins_with("等级提升"):
		return ["quest", "", 0.0, 0.0]
	if "心脏是租来的" in s:
		return ["quest", "heart", 0.0, 0.0]
	if s.begins_with("走进「") or "盯上" in s or s.begins_with("街口") \
			or s.begins_with("包扎完成") or s.begins_with("在诊所门口重生") \
			or s.begins_with("没有绷带"):
		return ["npc", "", 0.0, 0.0]
	# 招式名等其余短消息不入栏 (只收六类有意义事件)
	return []

func event_text(e: Dictionary) -> String:
	var n := int(e["count"])
	match str(e["key"]):
		"hurt":
			return "受伤 -%d%s" % [int(round(float(e["amount"]))),
				"（×%d）" % n if n > 1 else ""]
		"kill":
			if n > 1:
				return "击倒 ×%d（最近%s）" % [n, str(e["base"]).get_slice("」", 0) + "」"]
			return str(e["base"])
		"loot":
			return "搜刮：零件+%d，欧元+%d%s" % [int(e["amount2"]),
				int(e["amount"]), "（×%d）" % n if n > 1 else ""]
	return str(e["base"]) + (" ×%d" % n if n > 1 else "")

func add_event(cat: String, base: String, key := "", amount := 0.0,
		amount2 := 0.0, window := 6.0) -> void:
	if base.begins_with("成长："):
		return # 逐次成长获得不进事件栏, 仅升级时提示
	if key != "" and not events.is_empty():
		var last: Dictionary = events[events.size() - 1]
		if str(last["key"]) == key and game_t - float(last["t"]) <= window:
			last["count"] = int(last["count"]) + 1
			last["amount"] = float(last["amount"]) + amount
			last["amount2"] = float(last["amount2"]) + amount2
			last["base"] = base
			last["t"] = game_t
			last["text"] = event_text(last)
			_after_event_change()
			return
	var e := {"t": game_t, "cat": cat, "base": base, "key": key,
		"count": 1, "amount": amount, "amount2": amount2, "text": ""}
	e["text"] = event_text(e)
	events.append(e)
	if events.size() > 200:
		events.pop_front()
	_after_event_change()

func _after_event_change() -> void:
	log_history = []
	for e in events:
		log_history.append(e["text"])
	refresh_event_bar()
	if event_panel and event_panel.visible:
		rebuild_event_list()
	save_dirty = true

func refresh_event_bar() -> void:
	if event_labels.is_empty():
		return
	var recent: Array = events.slice(maxi(0, events.size() - 3))
	for i in range(3):
		var lab: Label = event_labels[i]
		if i < recent.size():
			var e: Dictionary = recent[i]
			lab.text = "● " + str(e["text"])
			lab.add_theme_color_override("font_color",
				EVENT_COLORS.get(e["cat"], Color(0.88, 0.92, 0.94)))
		else:
			lab.text = ""

func event_filter_match(cat: String) -> bool:
	match event_filter:
		"all": return true
		"combat": return cat == "combat"
		"loottrade": return cat in ["loot", "trade"]
		"npcquest": return cat in ["npc", "quest"]
	return true

func rebuild_event_list() -> void:
	if event_list_box == null:
		return
	for ch in event_list_box.get_children():
		ch.queue_free()
	var shown := 0
	for i in range(events.size() - 1, -1, -1): # 最新在上, 可滚动回看
		var e: Dictionary = events[i]
		if not event_filter_match(str(e["cat"])):
			continue
		shown += 1
		var mm := int(float(e["t"])) / 60
		var ss := int(float(e["t"])) % 60
		var lab := Label.new()
		lab.text = "[%02d:%02d] %s · %s" % [mm, ss,
			EVENT_CAT_NAMES.get(e["cat"], e["cat"]), e["text"]]
		lab.add_theme_font_override("font", font)
		lab.add_theme_font_size_override("font_size", 16)
		lab.add_theme_color_override("font_color",
			EVENT_COLORS.get(e["cat"], Color(0.9, 0.92, 0.94)))
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lab.custom_minimum_size = Vector2(500, 0)
		event_list_box.add_child(lab)
	if shown == 0:
		var lab2 := Label.new()
		lab2.text = "（此分类暂无记录）"
		lab2.add_theme_font_override("font", font)
		lab2.add_theme_font_size_override("font_size", 16)
		lab2.add_theme_color_override("font_color", Color(0.62, 0.70, 0.76))
		event_list_box.add_child(lab2)
	for fid in event_filter_btns.keys():
		(event_filter_btns[fid] as Button).modulate = \
			Color(1.45, 1.45, 1.45) if fid == event_filter else Color(0.75, 0.75, 0.75)

func build_map_event_panels(root: Control) -> void:
	# 全图面板: 点击任意处关闭, 不瞬移/不下指令
	fullmap_panel = Panel.new()
	fullmap_panel.anchor_left = 0.5; fullmap_panel.anchor_right = 0.5
	fullmap_panel.anchor_top = 0.5; fullmap_panel.anchor_bottom = 0.5
	fullmap_panel.position = Vector2(-470, -330)
	fullmap_panel.size = Vector2(940, 660)
	fullmap_panel.add_theme_stylebox_override("panel",
		_hud_style(Color(0.04, 0.05, 0.07, 0.95), Color(0.35, 0.85, 0.85, 0.45), 8))
	fullmap_panel.visible = false
	root.add_child(fullmap_panel)
	_hud_label(fullmap_panel, "下城区 · 夜市街（点击关闭）", Vector2(24, 14),
		24, Color(0.45, 0.95, 0.90))
	_hud_label(fullmap_panel,
		"青=你 · 暗红=近距/已发现敌对 · 暖黄=已发现店铺 · 琥珀=街口",
		Vector2(24, 48), 15, Color(0.72, 0.78, 0.84))
	fullmap_view = MinimapView.new()
	fullmap_view.full_mode = true
	fullmap_view.font_ref = font
	fullmap_view.position = Vector2(16, 80)
	fullmap_view.size = Vector2(908, 564)
	fullmap_panel.add_child(fullmap_view)
	var fbtn := Button.new()
	fbtn.set_anchors_preset(Control.PRESET_FULL_RECT)
	fbtn.focus_mode = Control.FOCUS_NONE
	fbtn.modulate = Color(1, 1, 1, 0)
	fullmap_panel.add_child(fbtn)
	fbtn.pressed.connect(func() -> void:
		unlock_audio(); play_sfx("ui", -12.0, 1.0); close_menu())
	# 事件历史面板: 筛选+滚动回看+时间戳, 查看不暂停战斗
	event_panel = Panel.new()
	event_panel.anchor_left = 0.5; event_panel.anchor_right = 0.5
	event_panel.anchor_top = 0.5; event_panel.anchor_bottom = 0.5
	event_panel.position = Vector2(-300, -280)
	event_panel.size = Vector2(600, 560)
	event_panel.add_theme_stylebox_override("panel",
		_hud_style(Color(0.04, 0.05, 0.07, 0.95), Color(0.35, 0.85, 0.85, 0.45), 8))
	event_panel.visible = false
	root.add_child(event_panel)
	_hud_label(event_panel, "事件记录", Vector2(24, 16), 26, Color(0.45, 0.95, 0.90))
	var filters := [["all", "全部"], ["combat", "战斗"],
		["loottrade", "拾取/交易"], ["npcquest", "NPC/任务"]]
	for i in range(filters.size()):
		var fid: String = filters[i][0]
		var fb := _row_btn(event_panel, filters[i][1],
			Rect2(24 + i * 138, 58, 128, 40))
		event_filter_btns[fid] = fb
		fb.pressed.connect(func() -> void:
			event_filter = fid
			rebuild_event_list())
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(24, 110)
	scroll.size = Vector2(552, 368)
	event_panel.add_child(scroll)
	_register_touch_scroll(scroll)
	event_list_box = VBoxContainer.new()
	event_list_box.add_theme_constant_override("separation", 7)
	scroll.add_child(event_list_box)
	var eclose := _row_btn(event_panel, "关闭", Rect2(24, 492, 552, 48))
	eclose.pressed.connect(func() -> void:
		unlock_audio(); play_sfx("ui", -12.0, 1.0); close_menu())

func seed_hud_demo_events() -> void:
	# 截图演示: 经真实 log_msg/add_event 路径注入, 非伪造界面
	add_event("combat", "受伤", "hurt", 18.0)
	add_event("combat", "受伤", "hurt", 24.0)
	log_msg("「爪刃混混」倒下了，点倒地者搜刮")
	log_msg("搜刮：零件+2，欧元+41")
	log_msg("买了绷带")
	refresh_event_bar()

# ---- 存档 v2: 事件/店铺 + 背包/装备/货币/成长/生存 (自动读档) ----
# P4-A修复: 作息存档保存完整出行状态(目标/位置/路线索引/停留重试计时/阶段),
# 出行中读档继续原路线不瞬移不丢目的地; 旧档只有状态字符串时安全重派。
func _sched_states_save() -> Dictionary:
	var out := {}
	for n in npcs:
		if n.has("sched_id"):
			var rig: Rig = n["rig"]
			var dest: Variant = n.get("sched_dest", null)
			out[str(n["sched_id"])] = {
				"state": str(n.get("sched_state", "")),
				"phase": str(n.get("sched_phase", "travel")),
				"dest": [dest.x, dest.z] if dest is Vector3 else null,
				"pos": [rig.position.x, rig.position.z],
				"rot": rig.rotation.y, "visible": rig.visible,
				"route_i": int(n.get("sched_route_i", 0)),
				"wait_t": float(n.get("wait_t", 0.0)),
				"retry_t": float(n.get("sched_retry_t", 0.0))}
	return out

# 返回 true=新档含完整出行状态(读档保留原路线, 不 snap 瞬移)
func _sched_states_load(data: Variant) -> bool:
	if not (data is Dictionary):
		return false
	var detailed := false
	for n in npcs:
		if not n.has("sched_id") or not (data as Dictionary).has(str(n["sched_id"])):
			continue
		var v: Variant = data[str(n["sched_id"])]
		if v is Dictionary:
			detailed = true
			var rig: Rig = n["rig"]
			n["sched_state"] = str(v.get("state", ""))
			n["sched_phase"] = str(v.get("phase", "travel"))
			var dest: Variant = v.get("dest", null)
			if dest is Array and (dest as Array).size() >= 2:
				n["sched_dest"] = Vector3(float(dest[0]), 0, float(dest[1]))
			else:
				n.erase("sched_dest")
			var pos: Variant = v.get("pos", null)
			if pos is Array and (pos as Array).size() >= 2:
				rig.position = Vector3(float(pos[0]), rig.position.y, float(pos[1]))
			rig.rotation.y = float(v.get("rot", rig.rotation.y))
			rig.visible = bool(v.get("visible", true))
			n["sched_route_i"] = int(v.get("route_i", n.get("sched_route_i", 0)))
			n["wait_t"] = float(v.get("wait_t", 0.0))
			n["sched_retry_t"] = float(v.get("retry_t", 0.0))
			n["vel"] = Vector3.ZERO
			n["path"] = []
		else: # 旧档: 只有状态字符串, 无目标/位置 -> 清空目标待安全重派
			n["sched_state"] = str(v)
			n.erase("sched_dest")
			n["path"] = []
	return detailed

func save_game() -> void:
	var hp3: Vector3 = (hero_e["rig"] as Rig).position if not hero_e.is_empty() else Vector3(6.8, 0, -2.6)
	var foes: Array = []
	for e in entities:
		if int(e.get("team", 1)) == 1:
			if bool(e.get("freed", false)) and str(e.get("story_id", "")) == "":
				continue # P3-3 普通尸体清理释放后不入档, 读档不复活
			var ep: Vector3 = e.get("clean_pos", Vector3.ZERO) \
				if bool(e.get("freed", false)) else (e["rig"] as Rig).position
			var home: Vector3 = e.get("home", ep)
			var spawn_home: Vector3 = quest_spawn_home(e) \
				if str(e.get("quest_encounter", "")) != "" \
				else e.get("spawn_home", home)
			var fd: Vector3 = e.get("flee_dest", Vector3.ZERO)
			foes.append({"uid": int(e.get("uid", 0)), "kind": e["kind"],
				"name": str(e["name"]), "x": ep.x, "z": ep.z,
				"home_x": home.x, "home_z": home.z,
				"spawn_home_x": spawn_home.x, "spawn_home_z": spawn_home.z,
				"spawn_rot": float(e.get("spawn_rot", 0.0)),
				"rot_y": 0.0 if bool(e.get("freed", false)) else (e["rig"] as Rig).rotation.y,
				"quest_encounter": str(e.get("quest_encounter", "")),
				"hp": float(e["hp"]), "maxhp": float(e["maxhp"]),
				"aggro": bool(e["aggro"]), "dead": bool(e["dead"]),
				"bleed": bool(e["bleed"]), "looted": bool(e.get("looted", false)),
				"parked": bool(e.get("parked", false)), "state": str(e.get("state", "idle")),
				"down_state": str(e.get("down_state", "")),
				"down_t": float(e.get("down_t", 0.0)), "wake_t": float(e.get("wake_t", 0.0)),
				"critical_t": float(e.get("critical_t", 0.0)),
				"corpse_t": float(e.get("corpse_t", 0.0)),
				"bleed_down_t": float(e.get("bleed_down_t", 0.0)),
				"street": bool(e.get("street", false)),
				"story_id": str(e.get("story_id", "")),
				"carry": (e.get("carry", {"money": 0, "items": {}}) as Dictionary).duplicate(true),
				"counted_down": bool(e.get("counted_down", false)),
				"growth_def_gain": float(e.get("growth_def_gain", 0.0)),
				"growth_def_n": int(e.get("growth_def_n", 0)),
				"growth_tough_gain": float(e.get("growth_tough_gain", 0.0)),
				"growth_hits_taken": int(e.get("growth_hits_taken", 0)),
				"growth_weapon_gain": (e.get("growth_weapon_gain", {}) as Dictionary).duplicate(true),
				"flee_x": fd.x, "flee_z": fd.z})
	var data := {"version": 4, "events": events,
		"entity_seq": entity_seq, "street_next_t": street_next_t,
		"street_heat": street_heat, "street_last_down_t": street_last_down_t,
		"story_states": story_states.duplicate(true),
		"encounter_results": encounter_results.duplicate(true),
		"quest_battle": quest_battle.duplicate(true),
		"pos": [hp3.x, hp3.z], "game_t": game_t, "cyber_heat": cyber_heat,
		"medical_debt": medical_debt, "stance": stance,
		"hero_dead": bool(hero_e.get("dead", false)), "enemies": foes,
		"discovered": discovered_shops.keys(),
		"money": money, "bag": bag, "equip": equip,
		"weapon_xp": weapon_xp, "weapon_skill": weapon_skill,
		"defense_skill": defense_skill, "toughness_skill": toughness_skill,
		"last_defeat_growth_t": last_defeat_growth_t,
		"level": hero_level, "exp": hero_exp,
		"hunger": hunger, "fatigue": fatigue, "wounds": wounds,
		"cyber_integrity": cyber_integrity, "kills": kills_total,
		"quests": quests, "clues": clues, "weapon_skin": weapon_skin,
		"objectives": objectives,
		"hp": float(hero_e.get("hp", 240.0)),
		"maxhp": float(hero_e.get("maxhp", 240.0)),
		"bleed": bool(hero_e.get("bleed", false)),
		"amb_volume": amb_volume, "music_volume": music_volume,
		"world_day_offset": world_day_offset, "world_minutes": world_minutes,
		"sched_states": _sched_states_save(),
		"containers": containers_save(), "crime": crime_save(),
		"conflict": conflict_save(), "rumor": rumor_save(),
		"dialogue": dlg.save_state() if dlg != null else {}}
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
		f.close()
	save_dirty = false

func load_save() -> void:
	if not FileAccess.file_exists(save_path):
		return
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return
	# 旧档事件栏里的逐次成长刷屏读档时过滤, 只留升级提示
	events = (parsed.get("events", []) as Array).filter(
		func(e): return not str((e as Dictionary).get("base", "")) \
			.begins_with("成长：")).slice(-200)
	amb_volume = clampf(float(parsed.get("amb_volume", 0.70)), 0.0, 1.0) # S1 环境音音量设置保存
	apply_amb_bus()
	if amb_slider:
		amb_slider.set_value_no_signal(amb_volume * 100.0)
	if amb_vol_label:
		amb_vol_label.text = "%d%%" % int(round(amb_volume * 100.0))
	music_volume = clampf(float(parsed.get("music_volume", 0.45)), 0.0, 1.0)
	apply_music_bus()
	if music_slider:
		music_slider.set_value_no_signal(music_volume * 100.0)
	if music_vol_label:
		music_vol_label.text = "%d%%" % int(round(music_volume * 100.0))
	for id in parsed.get("discovered", []):
		discovered_shops[str(id)] = true
	log_history = []
	for e in events:
		log_history.append(e.get("text", ""))
	if dlg != null:
		dlg.load_state(parsed.get("dialogue", {}))
	containers_load(parsed.get("containers", {})) # P4-B 容器剩余持久化
	crime_load(parsed.get("crime", {})) # P4-B 未解决事件读档不消除
	conflict_load(parsed.get("conflict", {})) # P4-C1 冲突/伤亡/安全/关系读档恢复
	rumor_load(parsed.get("rumor", {})) # P4-C2 传闻记忆/传播/结算读档恢复
	# P4-A 世界时钟/作息恢复 (测试档同样往返, clocktest 验证)
	world_day_offset = int(parsed.get("world_day_offset", 0))
	world_minutes = clampf(float(parsed.get("world_minutes", CLOCK_START_MIN)), 0.0, 1439.99)
	var sched_detailed := _sched_states_load(parsed.get("sched_states", {}))
	apply_daylight()
	if not schedule_frozen():
		if sched_detailed:
			_sched_align_loaded() # 完整出行状态: 保留位置/目标继续原路线, 不瞬移
		else:
			snap_schedules() # 旧档/无作息档: 与读档时刻一致
			evaluate_schedules() # 旧档 go_* 缺目标在此安全重派, 禁空目标寻路
	# 测试/截图运行不读 RPG 进度, 保证回归确定性 (bagtest 内手动往返验证)
	if (is_test_run() and not (crime_test and FileAccess.file_exists(CRIME_RELOAD_MARKER))) \
			or int(parsed.get("version", 1)) < 2:
		return
	money = int(parsed.get("money", 60))
	bag = {}
	for id in (parsed.get("bag", {}) as Dictionary).keys():
		if ITEM_DEFS.has(str(id)):
			bag[str(id)] = int(parsed["bag"][id])
	if bag.is_empty():
		init_new_game()
		return
	equip = {"main": "w_single_cheap", "off": "", "head": "", "body": "",
		"legs": "", "cyber": ""}
	for slot in SLOT_ORDER:
		var id := str((parsed.get("equip", {}) as Dictionary).get(slot, ""))
		if id != "" and owns_item(id) and str(item_def(id).get("slot", "")) == slot:
			equip[slot] = id
	if str(equip["main"]) == "" or not owns_item(str(equip["main"])):
		equip["main"] = "w_single_cheap"
		if not owns_item("w_single_cheap"):
			bag["w_single_cheap"] = 1
	weapon_xp = {}
	for k in (parsed.get("weapon_xp", {}) as Dictionary).keys():
		weapon_xp[str(k)] = int(parsed["weapon_xp"][k])
	# A轮 熟练度0-100; 旧档无 weapon_skill 时按旧命中次数迁移:
	# 命中<8 -> hits/8*15 (新手区), 8-24 -> 15+(hits-8)/17*20 (熟练区),
	# >=25 -> 35+min(20,(hits-25)*0.2) (高手入门, 不直接满级)
	weapon_skill = {}
	if parsed.has("weapon_skill"):
		for k in (parsed.get("weapon_skill", {}) as Dictionary).keys():
			weapon_skill[str(k)] = clampf(float(parsed["weapon_skill"][k]), 0.0, 100.0)
	else:
		for k in weapon_xp.keys():
			weapon_skill[str(k)] = migrate_skill_from_hits(int(weapon_xp[k]))
	defense_skill = clampf(float(parsed.get("defense_skill", 0.0)), 0.0, 100.0)
	last_defeat_growth_t = float(parsed.get("last_defeat_growth_t", -9999.0)) # 战败冷却重进不重置
	toughness_skill = clampf(float(parsed.get("toughness_skill", 0.0)), 0.0, 100.0)
	hero_level = maxi(1, int(parsed.get("level", 1)))
	hero_exp = int(parsed.get("exp", 0))
	hunger = clampf(float(parsed.get("hunger", 82.0)), 0.0, 100.0)
	fatigue = clampf(float(parsed.get("fatigue", 88.0)), 0.0, 100.0)
	for k in wounds.keys():
		wounds[k] = clampf(float((parsed.get("wounds", {}) as Dictionary).get(k, 0.0)), 0.0, 100.0)
	cyber_integrity = clampf(float(parsed.get("cyber_integrity", 100.0)), 0.0, 100.0)
	kills_total = int(parsed.get("kills", 0))
	quests = parsed.get("quests", {"rent": {"state": "active"},
		"cleaner": {"state": "active"}})
	objectives = (parsed.get("objectives", []) as Array).duplicate(true)
	game_t = float(parsed.get("game_t", 0.0))

	cyber_heat = clampf(float(parsed.get("cyber_heat", 0.0)), 0.0, 100.0)
	medical_debt = clampi(int(parsed.get("medical_debt", 0)), 0, 600)
	stance = str(parsed.get("stance", stance))
	clues = parsed.get("clues", clues)
	weapon_skin = int(parsed.get("weapon_skin", 0))
	sync_bag_mirrors()
	if not hero_e.is_empty():
		hero_e["maxhp"] = float(parsed.get("maxhp", 240.0))
		hero_e["hp"] = clampf(float(parsed.get("hp", hero_e["maxhp"])), 1.0,
			float(hero_e["maxhp"]))
		hero_e["bleed"] = bool(parsed.get("bleed", false))
		# P2收尾 恢复实际坐标/敌人仇恨: 重进不免费脱战/不回满
		var pos_arr: Array = parsed.get("pos", [])
		if pos_arr.size() == 2:
			(hero_e["rig"] as Rig).position = Vector3(float(pos_arr[0]), 0, float(pos_arr[1]))
			cam_target = Vector3(float(pos_arr[0]), 0.6, float(pos_arr[1]))
		# B轮 v4: 按uid恢复全部敌对实体(动态街头/尸体/剧情), 旧档按顺序迁移
		entity_seq = maxi(entity_seq, int(parsed.get("entity_seq", entity_seq)))
		street_next_t = float(parsed.get("street_next_t", game_t + STREET_CHECK_T))
		street_heat = clampf(float(parsed.get("street_heat", 0.0)), 0.0, 4.0)
		street_last_down_t = float(parsed.get("street_last_down_t", -9999.0))
		story_states = (parsed.get("story_states", {}) as Dictionary).duplicate(true)
		encounter_results = (parsed.get("encounter_results", {}) as Dictionary).duplicate(true)
		quest_battle = (parsed.get("quest_battle", {}) as Dictionary).duplicate(true)
		close_loot_panel()
		var foe_data: Array = parsed.get("enemies", [])
		var by_uid := {}
		for e0 in entities:
			by_uid[int(e0.get("uid", 0))] = e0
		var legacy_i := 0
		for fd_v in foe_data:
			var fd: Dictionary = fd_v
			var e: Dictionary = by_uid.get(int(fd.get("uid", -1)), {})
			if not e.is_empty() and bool(e.get("freed", false)):
				continue # 已清理释放模型: 状态在 story_states, 不重建不复活
			if e.is_empty() and not fd.has("uid"):
				# 旧档: 顺序对应初始非parked敌对
				while legacy_i < entities.size() and (int(entities[legacy_i].get("team", 1)) != 1 \
						or entities[legacy_i].get("parked", false)):
					legacy_i += 1
				if legacy_i < entities.size():
					e = entities[legacy_i]
					legacy_i += 1
			if e.is_empty():
				var kind := str(fd.get("kind", "claw"))
				if kind not in ["claw", "spear"]:
					continue
				if str(fd.get("state", "")) == "cleaned":
					continue # P3-3 已清理剧情尸体不重建模型, 状态在 story_states
				var pos := Vector3(float(fd.get("x", 0.0)), 0, float(fd.get("z", 0.0)))
				var sid0 := str(fd.get("story_id", ""))
				var cfg0: Dictionary = alley_cfg(sid0.trim_prefix("alley_brawl:")) \
					if sid0.begins_with("alley_brawl:") else enemy_cfg(kind)
				e = spawn_entity(kind, str(fd.get("name", "长矛安保" if kind == "spear" else "爪刃混混")),
					pos, float(fd.get("rot_y", 0.0)), cfg0, kind,
					float(fd.get("maxhp", 230.0 if kind == "spear" else 180.0)))
				if fd.has("uid"):
					e["uid"] = int(fd["uid"])
					entity_seq = maxi(entity_seq, int(fd["uid"]))
			var rig: Rig = e["rig"]
			rig.position = Vector3(float(fd.get("x", rig.position.x)), 0,
				float(fd.get("z", rig.position.z)))
			rig.rotation.y = float(fd.get("rot_y", rig.rotation.y))
			e["home"] = Vector3(float(fd.get("home_x", rig.position.x)), 0,
				float(fd.get("home_z", rig.position.z)))
			e["spawn_home"] = Vector3(float(fd.get("spawn_home_x", e["home"].x)), 0,
				float(fd.get("spawn_home_z", e["home"].z)))
			e["spawn_rot"] = float(fd.get("spawn_rot", rig.rotation.y))
			e["story_id"] = str(fd.get("story_id", e.get("story_id", "")))
			e["quest_encounter"] = str(fd.get("quest_encounter", e.get("quest_encounter", "")))
			if str(e["quest_encounter"]) != "":
				# 旧档 home/spawn_home 可能已被撤退街口污染, 按规格表修复原位
				e["spawn_home"] = quest_spawn_home(e)
				e["home"] = e["spawn_home"]
			e["maxhp"] = float(fd.get("maxhp", e["maxhp"]))
			e["hp"] = clampf(float(fd.get("hp", e["maxhp"])), 0.0, float(e["maxhp"]))
			e["aggro"] = bool(fd.get("aggro", false))
			e["bleed"] = bool(fd.get("bleed", false))
			e["dead"] = bool(fd.get("dead", false))
			e["looted"] = bool(fd.get("looted", false))
			e["parked"] = bool(fd.get("parked", false))
			e["state"] = str(fd.get("state", "idle"))
			e["down_state"] = str(fd.get("down_state", ""))
			e["down_t"] = float(fd.get("down_t", 0.0))
			e["wake_t"] = float(fd.get("wake_t", DOWN_WAKE_MIN))
			e["critical_t"] = float(fd.get("critical_t", 30.0))
			e["corpse_t"] = float(fd.get("corpse_t", 0.0))
			e["bleed_down_t"] = float(fd.get("bleed_down_t", 0.0))
			e["street"] = bool(fd.get("street", false))
			e["story_id"] = str(fd.get("story_id", e.get("story_id", "")))
			e["quest_encounter"] = str(fd.get("quest_encounter", e.get("quest_encounter", "")))
			e["counted_down"] = bool(fd.get("counted_down", bool(e["dead"])))
			e["growth_def_gain"] = float(fd.get("growth_def_gain", 0.0))
			e["growth_def_n"] = int(fd.get("growth_def_n", 0))
			e["growth_tough_gain"] = float(fd.get("growth_tough_gain", 0.0))
			e["growth_hits_taken"] = int(fd.get("growth_hits_taken", 0))
			e["growth_weapon_gain"] = (fd.get("growth_weapon_gain", {}) as Dictionary).duplicate(true)
			if not bool(e["dead"]):
				e["down_state"] = ""
			e["flee_dest"] = Vector3(float(fd.get("flee_x", 0.0)), 0, float(fd.get("flee_z", 0.0)))
			if fd.has("carry"):
				var carry: Dictionary = {"money": maxi(0, int((fd["carry"] as Dictionary).get("money", 0))),
					"items": {}}
				for id in ((fd["carry"] as Dictionary).get("items", {}) as Dictionary).keys():
					if ITEM_DEFS.has(str(id)) and int(fd["carry"]["items"][id]) > 0:
						carry["items"][str(id)] = int(fd["carry"]["items"][id])
				e["carry"] = carry
			elif bool(e["dead"]) and bool(e["looted"]):
				e["carry"] = {"money": 0, "items": {}} # 旧档已搜刮不重复
			sync_looted(e)
			e["act"] = {}
			e["target"] = null
			if bool(e["parked"]) or str(e["state"]) in ["cleaned", "gone"]:
				e["parked"] = true
				rig.visible = false
				(e["label"] as Label3D).visible = false
				(e["bar"] as Label3D).visible = false
			elif bool(e["dead"]):
				if str(e["down_state"]) == "":
					e["down_state"] = "dead" # 旧档倒地按死亡迁移
				e["state"] = "dead"
				e["aggro"] = false
				var saved_pos := rig.position
				start_death(e, (hero_e["rig"] as Rig).position, {"move": "存档"})
				update_death(e, 10.0) # 直接瘫软终态
				rig.position.x = saved_pos.x # 终态姿势不漂移存档坐标
				rig.position.z = saved_pos.z
			elif str(e["state"]) == "flee":
				rig.visible = true
				apply_pose(e, pose_guard(e["kind"]))
			elif bool(e["aggro"]):
				e["target"] = hero_e
				e["state"] = "combat"
				rig.visible = true
			else:
				if str(e["state"]) not in ["enter", "idle"]:
					e["state"] = "idle"
				rig.visible = true
				apply_pose(e, pose_daily(e["kind"]))
		hero_e["armor"] = equip_def_total()
		switch_weapon(equipped_weapon_kind(), true)
		apply_weapon_skin()
		if bool(parsed.get("hero_dead", false)):
			hero_e["dead"] = true # 存档时已战败: 读档直接诊所结算, 不免费逃费
			respawn_hero()
	sync_alley_npcs()
	update_hero_prof()

func reset_save() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	dlg = DialogueManager.new(self)
	objectives = []
	events = []
	discovered_shops = {"clinic": true}
	init_new_game()
	medical_debt = 0
	reset_crime() # P4-B 新开局治安/货箱复原
	reset_conflict() # P4-C1 新开局巡查/帮派/安全/关系复原
	reset_rumor() # P4-C2 新开局传闻记忆复原
	game_t = 0.0
	world_day_offset = 0 # P4-A 新开局回到开局日期时间
	world_minutes = CLOCK_START_MIN
	apply_daylight()
	if not schedule_frozen():
		snap_schedules()
	cyber_heat = 0.0
	street_next_t = STREET_CHECK_T
	street_heat = 0.0
	street_last_down_t = -9999.0
	story_states = {}
	encounter_results = {}
	quest_battle = {}
	for i in range(entities.size() - 1, -1, -1):
		if str(entities[i].get("quest_encounter", "")) != "":
			var qe: Dictionary = entities[i]
			if is_instance_valid(qe.get("rig")):
				for j in range(rigs.size() - 1, -1, -1):
					if rigs[j]["rig"] == qe["rig"]:
						rigs.remove_at(j)
				(qe["rig"] as Rig).queue_free()
			if is_instance_valid(qe.get("label")):
				(qe["label"] as Label3D).queue_free()
			if is_instance_valid(qe.get("bar")):
				(qe["bar"] as Label3D).queue_free()
			entities.remove_at(i)
	sync_alley_npcs()
	close_loot_panel()
	if not hero_e.is_empty():
		hero_e["maxhp"] = 240.0
		hero_e["hp"] = 240.0
		hero_e["bleed"] = false
		(hero_e["rig"] as Rig).position = Vector3(6.8, 0, -2.6)
	weapon_skin = 0
	apply_weapon_skin()
	refresh_event_bar()
	refresh_hud()
	log_msg("存档已重置，新开局：廉价直刀，欧元 €60")


## P4-A 验收: 24h时钟/开关店/跨午夜/旅馆推进/对话暂停/作息沿路/存档往返
func _clock_sim_until(cond: Callable, max_steps := 1200) -> int:
	var steps := 0
	while steps < max_steps and not cond.call():
		game_t += 0.1
		if steps % 10 == 0:
			evaluate_schedules() # 模拟1Hz低频评估
		for n in npcs:
			if n.has("sched_id") and (n["rig"] as Rig).visible:
				update_npc(n, 0.1)
		steps += 1
	return steps

func _keeper(id: String) -> Dictionary:
	for n in npcs:
		if str(n.get("keeper_id", "")) == id:
			return n
	return {}

func clock_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	var log: Array = []
	# 第二阶段: 场景已销毁重载, _ready 已 load_save 恢复移动中作息
	if FileAccess.file_exists(CLOCK_RELOAD_MARKER):
		var mf := FileAccess.open(CLOCK_RELOAD_MARKER, FileAccess.READ)
		var exp: Dictionary = JSON.parse_string(mf.get_as_text())
		mf.close()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CLOCK_RELOAD_MARKER))
		fails = exp.get("fails", [])
		log = exp.get("log", [])
		for sid in exp["npcs"].keys():
			var e: Dictionary = exp["npcs"][sid]
			var n: Dictionary = {}
			for cand in npcs:
				if str(cand.get("sched_id", "")) == str(sid):
					n = cand
			if n.is_empty():
				fails.append("reload_missing_" + str(sid))
				continue
			var rig: Rig = n["rig"]
			var saved_pos := Vector3(float(e["pos"][0]), 0, float(e["pos"][1]))
			var saved_dest := Vector3(float(e["dest"][0]), 0, float(e["dest"][1]))
			var pos_d := Vector2(rig.position.x, rig.position.z).distance_to(
				Vector2(saved_pos.x, saved_pos.z))
			if pos_d > 0.20:
				fails.append("reload_teleport_%s d=%.2f" % [sid, pos_d])
			if not (n.get("sched_dest", null) is Vector3) \
					or (n["sched_dest"] as Vector3).distance_to(saved_dest) > 0.01:
				fails.append("reload_dest_%s %s" % [sid, str(n.get("sched_dest", null))])
			if str(n.get("sched_state", "")) != str(e["state"]):
				fails.append("reload_state_%s %s" % [sid, str(n.get("sched_state", ""))])
			if str(n.get("sched_phase", "")) != str(e["phase"]):
				fails.append("reload_phase_" + str(sid))
			if int(n.get("sched_route_i", -1)) != int(e["route_i"]):
				fails.append("reload_route_i_%s %d!=%d" % [sid,
					int(n.get("sched_route_i", -1)), int(e["route_i"])])
			# 继续原路线: 模拟移动距离应缩短(未瞬移/未丢目的地)
			var d0 := rig.position.distance_to(saved_dest)
			for i in range(20):
				update_npc(n, 0.1)
			var d1 := (n["rig"] as Rig).position.distance_to(saved_dest)
			if d1 >= d0 - 0.3:
				fails.append("reload_not_continue_%s %.2f->%.2f" % [sid, d0, d1])
			log.append("reload_%s pos_d=%.3f dest_ok route_i=%d dist %.2f->%.2f" % [
				sid, pos_d, int(n.get("sched_route_i", -1)), d0, d1])
		# 旧档兼容: sched_states 只有状态字符串(go_*缺目标) -> 安全重派
		var sf := FileAccess.open(save_path, FileAccess.READ)
		var sdata: Dictionary = JSON.parse_string(sf.get_as_text())
		sf.close()
		var old_states := {}
		for k in (sdata["sched_states"] as Dictionary).keys():
			old_states[k] = str(sdata["sched_states"][k]["state"])
		old_states["wander0"] = "go_out"
		old_states["repair"] = "go_post"
		sdata["sched_states"] = old_states
		var wf := FileAccess.open(save_path, FileAccess.WRITE)
		wf.store_string(JSON.stringify(sdata))
		wf.close()
		load_save()
		for sid2 in ["wander0", "repair"]:
			var n2: Dictionary = {}
			for cand in npcs:
				if str(cand.get("sched_id", "")) == sid2:
					n2 = cand
			if not (n2.get("sched_dest", null) is Vector3):
				fails.append("old_save_no_dest_" + sid2)
			else:
				for i in range(5):
					update_npc(n2, 0.1) # 空目标寻路会在此报错/僵住
		log.append("old_save_reassign_ok")
		print("CLOCK_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
			" | ", " | ".join(log))
		get_tree().quit()
		return
	# 开局 2026-12-23 20:30 夜晚, 各店营业, HUD 真实日期时间
	refresh_hud()
	if world_day_offset != 0 or absf(world_minutes - CLOCK_START_MIN) > 1.0:
		fails.append("start_time %s" % world_clock_text())
	if not hud_time.text.contains("12月23日") or not hud_time.text.contains("20:30"):
		fails.append("hud_time=" + hud_time.text)
	for id in ["weapon", "pawn", "cyber", "bar", "bbq", "noodle", "clinic", "hotel"]:
		if not shop_is_open(id):
			fails.append("start_closed_" + id)
	log.append("start=" + world_clock_text())
	# P4-A修复验收1: 正常走时作息严格1Hz, 60次1/60秒后12秒停留剩约11秒
	var w0: Dictionary = {}
	for cand in npcs:
		if str(cand.get("sched_id", "")) == "wander0":
			w0 = cand
	w0["sched_state"] = "out"
	w0["wait_t"] = 12.0
	schedule_tick = 1.0
	save_dirty = false
	for i in range(60):
		update_clock(1.0 / 60.0)
	if absf(float(w0["wait_t"]) - 11.0) > 0.05:
		fails.append("sched_1hz wait_t=%.3f" % float(w0["wait_t"]))
	if save_dirty:
		fails.append("clock_marks_save_dirty")
	if not hud_time.text.contains("20:31"):
		fails.append("hud_minute_refresh=" + hud_time.text)
	log.append("1hz wait_t=%.2f hud=%s" % [float(w0["wait_t"]), hud_time.text])
	world_minutes -= 1.0 # 还原开局时刻(不触发跳转评估)
	apply_daylight()
	refresh_hud()
	# 阅读对话暂停世界时钟
	open_dialogue("npc:doctor")
	var t0 := world_minutes
	update_clock(5.0)
	if not dlg_open or absf(world_minutes - t0) > 0.001:
		fails.append("dialogue_not_pause open=%s dt=%.2f" % [str(dlg_open), world_minutes - t0])
	close_dialogue()
	update_clock(2.0)
	if absf(world_minutes - t0 - 2.0) > 0.01:
		fails.append("clock_not_advance dt=%.2f" % (world_minutes - t0))
	advance_world_minutes(-2.0)
	# 跨午夜到 00:30: 日期+1, 武器店/补给关门, 串烧/诊所/旅馆营业
	advance_world_minutes(240.0)
	if world_day_offset != 1 or not world_clock_text().contains("12月24日"):
		fails.append("midnight_date " + world_clock_text())
	if shop_is_open("weapon") or shop_is_open("supply"):
		fails.append("midnight_should_close")
	if not shop_is_open("bbq") or not shop_is_open("clinic") or not shop_is_open("hotel"):
		fails.append("midnight_should_open")
	open_shop("weapon")
	if not shop_rows.is_empty() or not shop_body.text.contains("下次营业"):
		fails.append("closed_panel rows=%d body=%s" % [shop_rows.size(), shop_body.text])
	var money0 := money
	shop_action(0)
	if money != money0:
		fails.append("closed_trade_money")
	close_shop()
	dlg.pending_node = "" # 诊所对话已结束, 无未完成续接豁免
	open_dialogue("npc:weapon")
	if dlg_open:
		fails.append("closed_dialogue_opened")
		close_dialogue()
	# 剧情目标豁免: 未完成目标指向人物时关门也可交谈, 不卡任务
	add_objective("clock_exempt", "测试目标", "npc:weapon")
	open_dialogue("npc:weapon")
	if not dlg_open:
		fails.append("objective_exempt_failed")
	else:
		close_dialogue()
	objectives = objectives.filter(func(ob: Dictionary) -> bool:
		return str(ob.get("id", "")) != "clock_exempt")
	log.append("midnight=" + world_clock_text() + " weapon_next=" + shop_next_open_text("weapon"))
	# 04:30 全摊关门: 店员沿道路去休息点, 路人回家隐藏, 烟汽停
	advance_world_minutes(240.0)
	var bbq := _keeper("bbq")
	var bbq_pos0: Vector3 = (bbq["rig"] as Rig).position
	var steps := _clock_sim_until(func() -> bool:
		for id in ["bbq", "repair", "noodle", "supply", "liquor", "egg"]:
			if str(_keeper(id).get("sched_state", "")) != "rest":
				return false
		for n in npcs:
			if str(n.get("sched_id", "")).begins_with("wander") \
					and str(n.get("sched_state", "")) != "rest":
				return false
		return true)
	for id in ["bbq", "repair", "noodle", "supply", "liquor", "egg"]:
		var k := _keeper(id)
		var kp: Vector3 = (k["rig"] as Rig).position
		if str(k.get("sched_state", "")) != "rest" or kp.distance_to(k["sched_rest"]) > 0.7:
			fails.append("keeper_rest_%s state=%s dist=%.2f" % [id,
				str(k.get("sched_state", "")), kp.distance_to(k["sched_rest"])])
		if collide(kp).distance_to(kp) > 0.05:
			fails.append("keeper_in_obstacle_" + id)
	if (bbq["rig"] as Rig).position.distance_to(bbq_pos0) < 5.0:
		fails.append("keeper_not_travelled")
	var wander_hidden := 0
	var wander_total := 0
	for n in npcs:
		if str(n.get("sched_id", "")).begins_with("wander"):
			wander_total += 1
			if not (n["rig"] as Rig).visible:
				wander_hidden += 1
	if wander_hidden < wander_total:
		fails.append("wander_home hidden=%d/%d" % [wander_hidden, wander_total])
	for p in smoke_nodes.get("bbq", []):
		if (p as CPUParticles3D).emitting:
			fails.append("smoke_on_closed")
	log.append("0430 keepers_rest steps=%d wander_hidden=%d/%d" % [steps, wander_hidden, wander_total])
	# 12:00 白天: daylight=1, 面馆/修理回岗, 串烧未开仍休息, 路人出行
	advance_world_minutes(450.0)
	if daylight_k < 0.99:
		fails.append("daylight_noon=%.2f" % daylight_k)
	steps = _clock_sim_until(func() -> bool:
		return str(_keeper("noodle").get("sched_state", "")) == "post" \
			and str(_keeper("repair").get("sched_state", "")) == "post")
	var noodle := _keeper("noodle")
	if (noodle["rig"] as Rig).position.distance_to(noodle["sched_post"]) > 0.7:
		fails.append("noodle_not_post dist=%.2f" % (noodle["rig"] as Rig).position.distance_to(noodle["sched_post"]))
	if str(bbq.get("sched_state", "")) != "rest":
		fails.append("bbq_should_rest_noon state=" + str(bbq.get("sched_state", "")))
	var wander_out_n := 0
	for n in npcs:
		if str(n.get("sched_id", "")).begins_with("wander") and (n["rig"] as Rig).visible:
			wander_out_n += 1
	if wander_out_n < 4:
		fails.append("wander_out_noon=%d" % wander_out_n)
	log.append("1200 daylight=%.2f noodle_post steps=%d wander_out=%d" % [daylight_k, steps, wander_out_n])
	# 17:30 串烧开摊回岗
	advance_world_minutes(330.0)
	steps = _clock_sim_until(func() -> bool:
		return str(_keeper("bbq").get("sched_state", "")) == "post")
	if (bbq["rig"] as Rig).position.distance_to(bbq["sched_post"]) > 0.7:
		fails.append("bbq_not_post dist=%.2f" % (bbq["rig"] as Rig).position.distance_to(bbq["sched_post"]))
	log.append("1730 bbq_post steps=%d" % steps)
	# 旅馆休息推进到次日07:00
	advance_world_minutes(270.0) # 22:00
	money = maxi(money, 100)
	fatigue = 30.0
	var day_before := world_day_offset
	open_shop("hotel")
	var rest_idx := -1
	for i in range(shop_rows.size()):
		if str(shop_rows[i].get("item", "")) == "rest":
			rest_idx = i
	if rest_idx < 0:
		fails.append("hotel_rest_row_missing")
	else:
		shop_action(rest_idx)
	close_shop()
	if absf(world_minutes - 420.0) > 1.0 or world_day_offset != day_before + 1:
		fails.append("hotel_advance " + world_clock_text())
	if fatigue < 99.0:
		fails.append("hotel_fatigue=%.0f" % fatigue)
	log.append("hotel->" + world_clock_text())
	# 完整24小时: 每小时采样开关店, 日期+1, 昼夜系数往返
	var open_hours := {}
	for id in SHOP_HOURS.keys():
		open_hours[id] = 0
	var day0 := world_day_offset
	for h in range(24):
		for id in SHOP_HOURS.keys():
			if shop_is_open(str(id)):
				open_hours[id] = int(open_hours[id]) + 1
		advance_world_minutes(60.0)
	if world_day_offset != day0 + 1:
		fails.append("full24_date offset=%d" % world_day_offset)
	for id in SHOP_HOURS.keys():
		var oh := int(open_hours[id])
		if id in ["clinic", "hotel"]:
			if oh != 24:
				fails.append("24h_shop_%s=%d" % [id, oh])
		elif oh <= 0 or oh >= 24:
			fails.append("shop_hours_%s=%d" % [id, oh])
	if absf(daylight_k - 0.25) > 0.02: # 07:00 清晨渐亮中
		fails.append("daylight_morning=%.2f" % daylight_k)
	log.append("full24 open_hours=" + str(open_hours))
	# 存档往返: 日期/时间/作息状态
	world_day_offset = 5
	world_minutes = 13.75 * 60.0
	apply_daylight()
	snap_schedules()
	save_game()
	var saved_state := str(_keeper("noodle").get("sched_state", ""))
	world_day_offset = 0
	world_minutes = CLOCK_START_MIN
	load_save()
	if world_day_offset != 5 or absf(world_minutes - 13.75 * 60.0) > 0.01:
		fails.append("save_clock " + world_clock_text())
	if str(_keeper("noodle").get("sched_state", "")) != saved_state:
		fails.append("save_sched_state %s!=%s" % [str(_keeper("noodle").get("sched_state", "")), saved_state])
	log.append("save_roundtrip=" + world_clock_text() + " noodle=" + saved_state)
	# P4-A修复验收2: 实际移动中保存 -> 销毁整个场景重载 -> 继续原路线
	# 当前 13:45 白天: wander0 出行去目的地点, repair 回岗途中
	var mv: Dictionary = {}
	for cand in npcs:
		if str(cand.get("sched_id", "")) == "wander0":
			mv = cand
	(mv["rig"] as Rig).position = mv["sched_rest"]
	(mv["rig"] as Rig).visible = true
	mv["sched_route_i"] = 0
	_next_purpose(mv) # dest=route[0], route_i=1, state=go_out
	var mv_start: Vector3 = (mv["rig"] as Rig).position
	for i in range(30):
		update_npc(mv, 0.1)
	var rk := _keeper("repair")
	(rk["rig"] as Rig).position = rk["sched_rest"]
	(rk["rig"] as Rig).visible = true
	rk["sched_state"] = "go_post"
	rk["sched_phase"] = "travel"
	rk["sched_dest"] = rk["sched_exit"]
	rk["path"] = []
	for i in range(20):
		update_npc(rk, 0.1)
	if (mv["rig"] as Rig).position.distance_to(mv_start) < 0.5:
		fails.append("reload_setup_not_moving")
	if str(mv.get("sched_state", "")) != "go_out" or str(rk.get("sched_state", "")) != "go_post":
		fails.append("reload_setup_state %s/%s" % [mv.get("sched_state", ""), rk.get("sched_state", "")])
	save_game()
	var exp_npcs := {}
	for n in [mv, rk]:
		var rig2: Rig = n["rig"]
		var dest2: Vector3 = n["sched_dest"]
		exp_npcs[str(n["sched_id"])] = {"state": str(n["sched_state"]),
			"phase": str(n["sched_phase"]), "dest": [dest2.x, dest2.z],
			"pos": [rig2.position.x, rig2.position.z],
			"route_i": int(n.get("sched_route_i", 0))}
	log.append("reload_setup wander0_pos=%s dest=%s repair_pos=%s" % [
		str(exp_npcs["wander0"]["pos"]), str(exp_npcs["wander0"]["dest"]),
		str(exp_npcs["repair"]["pos"])])
	var mf2 := FileAccess.open(CLOCK_RELOAD_MARKER, FileAccess.WRITE)
	mf2.store_string(JSON.stringify({"fails": fails, "log": log, "npcs": exp_npcs}))
	mf2.close()
	get_tree().reload_current_scene() # 销毁整个场景并重新加载, 第二阶段验收

## P2-3 验收: 合并/过滤/筛选/存档读写 (同步审计)
func event_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	events = []
	discovered_shops = {}
	game_t = 125.0
	add_event("combat", "受伤", "hurt", 10.0)
	add_event("combat", "受伤", "hurt", 15.0)
	add_event("combat", "受伤", "hurt", 5.0)
	if events.size() != 1 or int(events[0]["count"]) != 3 \
			or float(events[0]["amount"]) != 30.0:
		fails.append("hurt_merge")
	log_msg("「爪刃混混」倒下了，点倒地者搜刮")
	log_msg("「长矛安保」倒下了，点倒地者搜刮")
	if events.size() != 2 or int(events[1]["count"]) != 2:
		fails.append("kill_merge")
	log_msg("搜刮：零件+2，欧元+40")
	log_msg("搜刮：零件+1，欧元+25")
	if events.size() != 3 or int(events[2]["amount"]) != 65 \
			or int(events[2]["amount2"]) != 3:
		fails.append("loot_merge")
	var before := events.size()
	log_msg("换武器：太刀（均衡六招）")
	log_msg("打法：进攻")
	log_msg("面")
	if events.size() != before:
		fails.append("noise_not_filtered")
	log_msg("买了绷带")
	log_msg("走进「面馆」")
	# 筛选计数
	var counts := {}
	for fid in ["all", "combat", "loottrade", "npcquest"]:
		event_filter = fid
		var n := 0
		for e in events:
			if event_filter_match(str(e["cat"])):
				n += 1
		counts[fid] = n
	if counts != {"all": 5, "combat": 2, "loottrade": 2, "npcquest": 1}:
		fails.append("filter_counts:" + str(counts))
	# 事件栏降噪: 逐次成长不进栏, 仅档位/等级提升提示; 盯上简化
	var foe_e: Dictionary = entities[1]
	foe_e.erase("growth_weapon_gain"); foe_e.erase("growth_def_gain")
	foe_e.erase("growth_def_n"); foe_e.erase("growth_tough_gain")
	foe_e.erase("growth_hits_taken")
	var ev_before := events.size()
	log_msg("成长：单手直刃 +0.14（招架）")
	add_event("combat", "成长：防御 +0.18（招架）", "growth_def", 0.18)
	weapon_skill["single"] = 10.0
	gain_weapon_skill("single", GROWTH_HIT, foe_e, "命中")
	defense_skill = 10.0
	gain_defense(foe_e, "招架")
	toughness_skill = 10.0
	gain_toughness(foe_e, 25.0)
	if events.size() != ev_before:
		fails.append("growth_spam_in_events +%d" % (events.size() - ev_before))
	if skill_of("single") <= 10.0 or defense_skill <= 10.0 \
			or toughness_skill <= 10.0:
		fails.append("growth_not_settled skill=%.2f def=%.2f tough=%.2f" % [
			skill_of("single"), defense_skill, toughness_skill])
	foe_e.erase("growth_weapon_gain"); foe_e.erase("growth_def_gain")
	foe_e.erase("growth_def_n"); foe_e.erase("growth_tough_gain")
	foe_e.erase("growth_hits_taken")
	weapon_skill["single"] = 19.99
	gain_weapon_skill("single", GROWTH_HIT, foe_e, "命中")
	defense_skill = 19.99
	gain_defense(foe_e, "招架")
	toughness_skill = 49.995
	gain_toughness(foe_e, 25.0)
	hero_level = 1
	hero_exp = 19
	gain_exp(1)
	var upgrade_texts: Array = []
	for e2 in events.slice(ev_before):
		upgrade_texts.append(str(e2["text"]))
	if upgrade_texts.size() != 4 \
			or not str(upgrade_texts[0]).begins_with("熟练度提升：") \
			or not str(upgrade_texts[1]).begins_with("防御提升：") \
			or not str(upgrade_texts[2]).begins_with("韧性提升：") \
			or not str(upgrade_texts[3]).begins_with("等级提升"):
		fails.append("upgrade_events=" + str(upgrade_texts))
	foe_e["name"] = "爪刃混混"
	foe_e["dead"] = false
	hero_e["state"] = "idle"
	hero_e["target"] = null
	hero_e["manual_target"] = null
	auto_suppress_t = 0.0
	auto_engage(hero_e, foe_e, "test")
	if str(events[events.size() - 1]["text"]) != "被「爪刃混混」盯上":
		fails.append("aggro_text=" + str(events[events.size() - 1]["text"]))
	hero_e["state"] = "idle"
	hero_e["target"] = null
	foe_e["aggro"] = false
	# 默认栏只显示最近3条且非空
	refresh_event_bar()
	var bar_shown := 0
	for lab in event_labels:
		if (lab as Label).text != "":
			bar_shown += 1
	if bar_shown != 3:
		fails.append("bar_not_3_shown:%d" % bar_shown)
	# 存档读写往返
	mark_shop_discovered("noodle", false)
	save_game()
	var saved_events := events.size()
	events = []
	discovered_shops = {}
	load_save()
	if events.size() != saved_events or not discovered_shops.get("noodle", false):
		fails.append("save_roundtrip")
	# 开战喊话: 身份分池/概率不全喊/轮换
	var foe_s: Dictionary = entities[1]
	foe_s["faction"] = "gang"
	var line1 := maybe_battle_shout(foe_s, true)
	if line1 not in BATTLE_SHOUTS["gang"]:
		fails.append("shout_pool_gang")
	foe_s["faction"] = "guard"
	if maybe_battle_shout(foe_s, true) not in BATTLE_SHOUTS["guard"]:
		fails.append("shout_pool_guard")
	foe_s.erase("faction")
	var shout_n := 0
	for _si in range(40):
		foe_s["shout_t"] = -99.0
		battle_shout_window_t = -99.0
		battle_shout_window_n = 0
		if maybe_battle_shout(foe_s) != "":
			shout_n += 1
	if shout_n == 0 or shout_n >= 40:
		fails.append("shout_probability n=%d/40" % shout_n)
	print("EVENT_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
		" events=", events.size(), " counts=", counts,
		" texts=", events.map(func(e: Dictionary) -> String: return str(e["text"])))
	get_tree().quit()

## P2-2 验收: 真实点击跑完整环路, 采样小地图映射/建筑道路/敌人显隐
var map_step := 0
var map_t := 0.0
var map_leg := 1
var map_log: Array = []
var map_max_err := 0.0
func map_test_update(delta: float) -> void:
	if shop_menu and shop_menu.visible:
		close_shop()
	map_t += delta
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	match map_step:
		0:
			if map_t > 0.4:
				unlock_audio()
				# 敌人显隐单元检查 (同步, 不等帧)
				var foe: Dictionary = entities[1]
				foe["parked"] = false
				foe["dead"] = false
				(foe["rig"] as Rig).visible = true
				(foe["rig"] as Rig).position = hp + Vector3(30, 0, 0)
				foe["aggro"] = false
				var far_hidden: bool = not visible_enemies().has(foe)
				(foe["rig"] as Rig).position = hp + Vector3(6, 0, 0)
				var near_shown: bool = visible_enemies().has(foe)
				(foe["rig"] as Rig).position = hp + Vector3(30, 0, 0)
				foe["aggro"] = true
				var aggro_shown: bool = visible_enemies().has(foe)
				foe["aggro"] = false
				map_log.append("enemy_visibility far_hidden=%s near=%s aggro_far=%s %s" % [
					str(far_hidden), str(near_shown), str(aggro_shown),
					"PASS" if far_hidden and near_shown and aggro_shown else "FAIL"])
				_park_all_foes()
				hero_e["hp"] = 999.0
				# 建筑不显示为道路: 武器店建筑矩形中心 vs 西主干道点
				refresh_map_data(minimap_view)
				var bld_ok := false
				for b in minimap_view.buildings:
					var br: Rect2 = b
					if br.get_area() > 20.0:
						bld_ok = not minimap_view.is_road_at(br.get_center())
						break
				var road_ok: bool = minimap_view.is_road_at(Vector2(-19.5, 0.0))
				map_log.append("building_not_road=%s road_is_road=%s %s" % [
					str(bld_ok), str(road_ok),
					"PASS" if bld_ok and road_ok else "FAIL"])
				base_time_scale = 4.0
				Engine.time_scale = 4.0
				map_leg = 1
				map_step = 1
				map_t = 0.0
		1:
			var dest: Vector3 = V10_RING[map_leg][1]
			_v09_click_world(dest)
			cam_pan = Vector3.ZERO
			map_step = 2
			map_t = 0.0
		2:
			var dest2: Vector3 = V10_RING[map_leg][1]
			var arrived: bool = hp.distance_to(dest2) < 1.4 \
				and hero_e["state"] == "idle"
			if not arrived and hero_e["state"] == "idle" and map_t > 1.0:
				_v09_click_world(dest2)
				cam_pan = Vector3.ZERO
			if arrived or map_t > 45.0:
				# 映射采样: 世界->小地图->世界 往返误差 + 标记在图内
				refresh_map_data(minimap_view)
				var mp := minimap_view.world_to_map(Vector2(hp.x, hp.z))
				var back := minimap_view.map_to_world(mp)
				var err := back.distance_to(Vector2(hp.x, hp.z))
				map_max_err = maxf(map_max_err, err)
				var in_map: bool = minimap_view.map_rect().grow(2.0).has_point(mp)
				map_log.append("leg %s %s pos=(%.1f,%.1f) map_err=%.4fm in_map=%s disc=%d" % [
					V10_RING[map_leg][0], "PASS" if arrived and in_map else "FAIL",
					hp.x, hp.z, err, str(in_map), discovered_shops.size()])
				if DisplayServer.get_name() != "headless":
					await RenderingServer.frame_post_draw
					var img := get_viewport().get_texture().get_image()
					img.save_png("res://screenshots/map-ring-%s.png" % V10_RING[map_leg][0])
				map_leg += 1
				map_step = 3 if map_leg >= V10_RING.size() else 1
				map_t = 0.0
		3:
			var all_pass := true
			for line in map_log:
				if "FAIL" in line:
					all_pass = false
			print("MAP_TEST ", "PASS" if all_pass else "FAIL",
				" max_map_err=%.4fm discovered=%d/%d" % [
					map_max_err, discovered_shops.size(), map_shops().size()],
				" | ", " | ".join(map_log))
			get_tree().quit()



# ---------- P2-4 背包/装备/交易 + P2-5 RPG 角色菜单 (真实数据层) ----------
# 背包为唯一数据源: 商铺交易/搜刮拾取/装备菜单共用 bag+equip;
# money 为欧元, parts/bandages 为 bag 内零件/绷带数量镜像 (sync_bag_mirrors)。
# 开局只有廉价直刀, 其余五武器购买/搜刮/任务获得; 正式界面无免费切换,
# 六武器切换仅开发模式 (F9)。装备属性走独立修正 (攻击倍率/减伤/出血抗性/
# 移速), 不改招式判定数值与 26 招池。负重上限 25kg(+1kg/级), 超重减速。
const ITEM_QUALITY_NAMES := ["劣质", "普通", "精良", "稀有"]
const ITEM_QUALITY_COLORS := [Color(0.62, 0.64, 0.66), Color(0.92, 0.94, 0.96),
	Color(0.45, 0.95, 0.90), Color(0.98, 0.72, 0.40)]
const SLOT_NAMES := {"main": "主手", "off": "副手", "head": "头部",
	"body": "身体", "legs": "腿部", "cyber": "义体"}
const SLOT_ORDER := ["main", "off", "head", "body", "legs", "cyber"]
const BASE_DEF := 0.04 # 主角基础减伤; 开局装备合计 0.04, 总计 0.08 与旧 armor 一致
const CARRY_BASE := 25.0
const PROF_XP_TIERS := [0, 8, 25] # 旧档命中次数档位(仅迁移用)
# A轮成长: 基础经验(同级1倍/衰减前) 命中/招架/格挡/反击分别结算
const GROWTH_HIT := 0.10
const GROWTH_PARRY := 0.14
const GROWTH_BLOCK := 0.09
const GROWTH_COUNTER := 0.18
const GROWTH_DEF_CAP := 1.2 # 单场交战防御成长上限(防无限招架刷)
const GROWTH_TOUGH_CAP := 1.0 # 单场交战韧性成长上限(防无限受击刷)
const ITEM_DEFS := {
	"w_single_cheap": {"name": "廉价直刀", "slot": "main", "weapon": "single",
		"quality": 0, "value": 35, "weight": 1.1, "atk": 0.92,
		"desc": "开局的廉价直刀，刃口有缺。单手直刃招式，攻击×0.92。"},
	"w_single": {"name": "单手直刃", "slot": "main", "weapon": "single",
		"quality": 1, "value": 120, "weight": 1.2, "atk": 1.00,
		"desc": "均衡精准的制式直刃。单手直刃招式，攻击×1.00，可配副手小盾。"},
	"w_katana": {"name": "太刀", "slot": "main", "weapon": "katana",
		"quality": 2, "value": 260, "weight": 1.3, "atk": 1.05,
		"desc": "剑道六招：面/小手/胴/突刺/摺上打手/切落。双手握持，攻击×1.05。"},
	"w_spear": {"name": "电弧长矛", "slot": "main", "weapon": "spear",
		"quality": 2, "value": 320, "weight": 2.4, "atk": 1.04,
		"desc": "安保制式电弧长矛，长距慢攻。双手握持，攻击×1.04。"},
	"w_daggers": {"name": "双匕", "slot": "main", "weapon": "daggers",
		"quality": 1, "value": 220, "weight": 0.9, "atk": 0.98,
		"desc": "贴身快攻双匕，副手同套。攻击×0.98，闪身见长。"},
	"w_great": {"name": "双手重刃", "slot": "main", "weapon": "great",
		"quality": 2, "value": 380, "weight": 3.6, "atk": 1.10,
		"desc": "怪猎式阔刃巨剑，慢重破防。双手握持，攻击×1.10。"},
	"w_shield": {"name": "剑盾", "slot": "main", "weapon": "shield",
		"quality": 1, "value": 300, "weight": 3.0, "atk": 0.96, "def": 0.04,
		"desc": "直刃+长方形防爆盾，格挡最强。攻击×0.96，减伤+4%。"},
	"off_buckler": {"name": "旧防暴小盾", "slot": "off",
		"quality": 1, "value": 90, "weight": 1.6, "def": 0.05,
		"desc": "副手小盾，仅单手武器时可装备。减伤+5%。"},
	"head_visor": {"name": "绿色霓虹眼罩", "slot": "head",
		"quality": 1, "value": 60, "weight": 0.2, "bleed_res": 0.10,
		"desc": "主角的绿色霓虹眼罩。出血概率-10%。"},
	"head_mask": {"name": "防暴面甲", "slot": "head",
		"quality": 2, "value": 150, "weight": 0.8, "def": 0.03, "bleed_res": 0.15,
		"desc": "安保防暴面甲。减伤+3%，出血概率-15%。"},
	"body_jacket": {"name": "旧夹克", "slot": "body",
		"quality": 0, "value": 45, "weight": 1.4, "def": 0.03,
		"desc": "穿了多年的旧夹克。减伤+3%。"},
	"body_vest": {"name": "夜市防刺服", "slot": "body",
		"quality": 2, "value": 240, "weight": 2.6, "def": 0.09,
		"desc": "夜市黑市防刺服，衬陶瓷片。减伤+9%。"},
	"legs_worn": {"name": "破护腿", "slot": "legs",
		"quality": 0, "value": 30, "weight": 0.8, "def": 0.01,
		"desc": "磨破的护腿。减伤+1%。"},
	"legs_cyber": {"name": "义体护腿", "slot": "legs",
		"quality": 2, "value": 200, "weight": 1.8, "def": 0.04, "speed": 0.04,
		"desc": "带助力关节的义体护腿。减伤+4%，移速+4%。"},
	"cyber_arm": {"name": "铬合金义体臂", "slot": "cyber",
		"quality": 1, "value": 180, "weight": 2.2, "atk": 1.03,
		"desc": "主角的铬合金左臂。攻击×1.03。"},
	"cyber_arm_hf": {"name": "高频义体臂", "slot": "cyber",
		"quality": 3, "value": 520, "weight": 2.4, "atk": 1.08, "speed": 0.02,
		"desc": "高频震荡义体臂。攻击×1.08，移速+2%。"},
	"bandage": {"name": "绷带", "slot": "use",
		"quality": 1, "value": 20, "weight": 0.1,
		"desc": "包扎止血并回55血（底部包扎按钮/背包使用）。"},
	"food_cake": {"name": "蛋烘糕", "slot": "use",
		"quality": 1, "value": 12, "weight": 0.2, "heal": 10, "hunger": 35,
		"desc": "地铁口推车的蛋烘糕。饥饿+35，生命+10。"},
	"food_noodle": {"name": "牛肉面", "slot": "use",
		"quality": 1, "value": 25, "weight": 0.4, "heal": 25, "hunger": 60,
		"desc": "夜市牛肉面。饥饿+60，生命+25。"},
	"part": {"name": "零件", "slot": "mat",
		"quality": 1, "value": 18, "weight": 0.3,
		"desc": "搜刮来的义体/武器零件，当铺 €18/个收购。"},
}
var bag := {} # item_id -> count (含已装备件; 装备状态在 equip)
var equip := {} # slot -> item_id (""=空)
var weapon_xp := {} # weapon kind -> 命中次数(旧档兼容/统计)
var weapon_skill := {} # A轮 weapon kind -> 熟练度0-100连续数值
var defense_skill := 0.0 # A轮 防御0-100: 减伤+0.08%/点(上限8%)
var toughness_skill := 0.0 # A轮 韧性0-100: 出血抗性+0.15%/点, 伤势累积-0.2%/点
var last_defeat_growth_t := -9999.0
var dev_prof_override := -1 # 开发模式熟练度覆盖 (-1=按武器熟练度真实档)
var hero_level := 1
var hero_exp := 0
var hunger := 82.0 # 0-100, 约25分钟耗尽; <25 攻击x0.92
var fatigue := 88.0 # 0-100, 活动消耗休息恢复; <25 移速x0.92
var wounds := {"head": 0.0, "torso": 0.0, "arm": 0.0, "leg": 0.0} # 部位伤势0-100
var cyber_integrity := 100.0
var cyber_heat := 0.0 # 出招积热, >=80 攻击x0.90, 自然冷却
var kills_total := 0
var quests := {} # id -> {state, progress}
var objectives: Array = [] # P3-2 日志目标 {id,text,trigger,pos:[x,z]}
var clues: Array = []
var bag_test := false
var menu_test := false
var font_test := false
var survival_test := false
var dialogue_test := false
var quest_test := false
var growth_test := false
var trade_test := false
var loot_test := false
var battle_test := false # P3-3 剧情战斗验收

func item_def(id: String) -> Dictionary:
	return ITEM_DEFS.get(id, {})

func item_count(id: String) -> int:
	return int(bag.get(id, 0))

func owns_item(id: String) -> bool:
	return item_count(id) > 0

func is_unique_item(id: String) -> bool:
	return str(item_def(id).get("slot", "")) in SLOT_ORDER

func sync_bag_mirrors() -> void:
	parts = item_count("part")
	bandages = item_count("bandage")

func add_item(id: String, n := 1, announce := false) -> void:
	if id == "" or n == 0:
		return
	bag[id] = maxi(0, item_count(id) + n)
	if int(bag[id]) <= 0:
		bag.erase(id)
	sync_bag_mirrors()
	save_dirty = true
	if announce:
		log_msg("拾取：%s%s" % [item_def(id).get("name", id),
			" ×%d" % n if n > 1 else ""])

func consume_item(id: String, n := 1) -> bool:
	if item_count(id) < n:
		return false
	add_item(id, -n)
	return true

func bag_weight() -> float:
	var w := 0.0
	for id in bag.keys():
		w += float(item_def(id).get("weight", 0.0)) * int(bag[id])
	return w

func carry_cap() -> float:
	return CARRY_BASE + float(hero_level - 1) * 1.0

func overweight_factor() -> float:
	var over := bag_weight() - carry_cap()
	if over <= 0.0:
		return 1.0
	return maxf(0.55, 1.0 - over / carry_cap() * 0.8)

func equip_stat(key: String, base := 0.0) -> float:
	var v := base
	for slot in SLOT_ORDER:
		var id := str(equip.get(slot, ""))
		if id != "":
			v += float(item_def(id).get(key, 0.0))
	return v

## 50-100大师连续收益(无新招式): 超过50每点 攻击+0.15% / 招架+0.06
## 个百分点 / 减伤+0.04%; 75级=+3.75%/+1.5/+1.0, 100级=+7.5%/+3.0/+2.0
func mastery_bonus(kind := "") -> Dictionary:
	var v := skill_of(kind if kind != "" else hero_weapon)
	var ex := clampf(v - 50.0, 0.0, 50.0)
	return {"atk": ex * 0.0015, "parry": ex * 0.0006, "def": ex * 0.0004}

func equip_atk_mult() -> float:
	var m := 1.0 + float(mastery_bonus()["atk"])
	for slot in ["main", "cyber"]:
		var id := str(equip.get(slot, ""))
		if id != "":
			m *= float(item_def(id).get("atk", 1.0))
	if hunger < 25.0:
		m *= 0.92
	if float(wounds.get("arm", 0.0)) >= 50.0:
		m *= 0.94
	if cyber_heat >= 80.0:
		m *= 0.90
	return m

func equip_def_total() -> float:
	# A轮 防御成长真实生效: +0.08%/点, 100点=+8%减伤
	return BASE_DEF + equip_stat("def") + defense_skill * 0.0008 \
		+ float(mastery_bonus()["def"])

func equip_bleed_resist() -> float:
	# A轮 韧性真实生效: 出血抗性+0.15%/点
	return clampf(equip_stat("bleed_res") + toughness_skill * 0.0015, 0.0, 0.85)

func move_speed_mult() -> float:
	var m := (1.0 + equip_stat("speed")) * overweight_factor()
	if fatigue < 25.0:
		m *= 0.92
	if float(wounds.get("leg", 0.0)) >= 50.0:
		m *= 0.90
	return m

func equipped_weapon_kind() -> String:
	return str(item_def(str(equip.get("main", ""))).get("weapon", "single"))

func skill_of(kind: String) -> float:
	return clampf(float(weapon_skill.get(kind, 0.0)), 0.0, 100.0)

func hero_skill_value() -> float:
	# 开发模式覆盖档位时按代表熟练度开放招式(测试用, 不改真实数值)
	return TIER_SKILL[dev_prof_override] if dev_prof_override >= 0 \
		else skill_of(hero_weapon)

func skill_tier(v: float) -> int:
	return 2 if v >= 50.0 else (1 if v >= 20.0 else 0)

func weapon_prof_tier(kind: String) -> int:
	return skill_tier(skill_of(kind))

func update_hero_prof() -> void:
	hero_prof = dev_prof_override if dev_prof_override >= 0 \
		else weapon_prof_tier(hero_weapon)

func migrate_skill_from_hits(hits: int) -> float:
	if hits <= 0:
		return 0.0
	if hits < 8:
		return float(hits) / 8.0 * 15.0
	if hits < 25:
		return 15.0 + float(hits - 8) / 17.0 * 20.0
	return 35.0 + minf(20.0, float(hits - 25) * 0.2)

## 敌我能力差: 敌人战力 = 种类基础(claw10/spear18) + 档位修正
## (新手-5/熟练0/高手+16) + 护甲x40; 差 = 战力 - 玩家当前武器熟练度
func enemy_power(e: Dictionary) -> float:
	var base: float = {"claw": 10.0, "spear": 18.0}.get(str(e.get("kind", "")), 14.0)
	return base + [-5.0, 0.0, 16.0][enemy_prof] + float(e.get("armor", 0.0)) * 40.0

## 能力差倍率(分段线性): 差-30->0.15, -20->0.3, -10->0.6, 0->1,
## +10->1.5, +20->2.2, +35->3.0; 钳制0.1-3.0
func growth_mult(diff: float) -> float:
	var pts := [[-40.0, 0.10], [-30.0, 0.15], [-20.0, 0.30], [-10.0, 0.60],
		[0.0, 1.0], [10.0, 1.5], [20.0, 2.2], [35.0, 3.0], [60.0, 3.0]]
	for i in range(pts.size() - 1):
		if diff <= float(pts[i + 1][0]):
			var t := (diff - float(pts[i][0])) / (float(pts[i + 1][0]) - float(pts[i][0]))
			return clampf(lerpf(float(pts[i][1]), float(pts[i + 1][1]), t), 0.1, 3.0)
	return 3.0

## 低快高慢衰减: (1 - 熟练度/115), 0级1.0/25级0.78/50级0.57/85级0.26
func growth_decay(v: float) -> float:
	return clampf(1.0 - v / 115.0, 0.12, 1.0)

func gain_weapon_skill(kind: String, base: float, foe: Dictionary,
		label: String) -> float:
	var cur := skill_of(kind)
	if cur >= 100.0:
		return 0.0
	var mult := 1.0
	if not foe.is_empty():
		mult = growth_mult(enemy_power(foe) - cur)
	var gain := base * mult * growth_decay(cur)
	if not foe.is_empty():
		# 单场武器经验封顶3.0(正常一场约0.9不影响速度, 防同敌无限刷)
		var rec: Dictionary = foe.get("growth_weapon_gain", {})
		var already := float(rec.get(kind, 0.0))
		if already >= 3.0:
			return 0.0
		gain = minf(gain, 3.0 - already)
		rec[kind] = already + gain
		foe["growth_weapon_gain"] = rec
	weapon_skill[kind] = clampf(cur + gain, 0.0, 100.0)
	weapon_xp[kind] = int(weapon_xp.get(kind, 0)) + 1 # 命中统计兼容
	# 逐次获得不显示; 仅熟练度档位提升 (新手->熟练->高手) 时提示
	if skill_tier(weapon_skill[kind]) > skill_tier(cur):
		add_event("quest", "熟练度提升：%s %s（%.1f）" % [
			WEAPON_STATS[kind]["name"],
			PROF_NAMES[weapon_prof_tier(kind)], weapon_skill[kind]])
		spawn_float(hero_e, "%s %s" % [WEAPON_STATS[kind]["name"],
			PROF_NAMES[weapon_prof_tier(kind)]], Color(0.55, 0.98, 0.92))
	update_hero_prof()
	if not hero_e.is_empty():
		hero_e["armor"] = equip_def_total() # 大师减伤随熟练度更新
	save_dirty = true
	return gain

## 防御成长: 招架/格挡结算, 单场封顶1.2, 同场递减x0.88^次数
func gain_defense(foe: Dictionary, label: String) -> float:
	if defense_skill >= 100.0 or foe.is_empty():
		return 0.0
	var gained := float(foe.get("growth_def_gain", 0.0))
	if gained >= GROWTH_DEF_CAP:
		return 0.0
	var n := int(foe.get("growth_def_n", 0))
	var gain := 0.18 * growth_mult(enemy_power(foe) - defense_skill) \
		* growth_decay(defense_skill) * pow(0.88, float(n))
	gain = minf(gain, GROWTH_DEF_CAP - gained)
	foe["growth_def_gain"] = gained + gain
	foe["growth_def_n"] = n + 1
	var def_before := defense_skill
	defense_skill = clampf(defense_skill + gain, 0.0, 100.0)
	if not hero_e.is_empty():
		hero_e["armor"] = equip_def_total()
	if skill_tier(defense_skill) > skill_tier(def_before):
		add_event("quest", "防御提升：%s（%.1f）" % [
			PROF_NAMES[skill_tier(defense_skill)], defense_skill])
	save_dirty = true
	return gain

## 韧性成长: 受击结算(按伤害缩放封顶), 单场封顶1.0, 同场递减x0.85^次数
func gain_toughness(foe: Dictionary, dmg: float) -> float:
	if toughness_skill >= 100.0 or foe.is_empty():
		return 0.0
	var gained := float(foe.get("growth_tough_gain", 0.0))
	if gained >= GROWTH_TOUGH_CAP:
		return 0.0
	var n := int(foe.get("growth_hits_taken", 0))
	var gain := 0.10 * clampf(dmg / 20.0, 0.5, 1.5) \
		* growth_mult(enemy_power(foe) - toughness_skill) \
		* growth_decay(toughness_skill) * pow(0.85, float(n))
	gain = minf(gain, GROWTH_TOUGH_CAP - gained)
	foe["growth_tough_gain"] = gained + gain
	foe["growth_hits_taken"] = n + 1
	var tough_before := toughness_skill
	toughness_skill = clampf(toughness_skill + gain, 0.0, 100.0)
	if skill_tier(toughness_skill) > skill_tier(tough_before):
		add_event("quest", "韧性提升：%s（%.1f）" % [
			PROF_NAMES[skill_tier(toughness_skill)], toughness_skill])
	save_dirty = true
	return gain

## 战败成长: 防御+0.8/韧性+1.2(衰减后), 180秒冷却防自杀刷取
func gain_defeat_growth() -> void:
	if game_t - last_defeat_growth_t < 180.0:
		return
	last_defeat_growth_t = game_t
	var def_before2 := defense_skill
	var tough_before2 := toughness_skill
	defense_skill = clampf(defense_skill + 0.8 * growth_decay(defense_skill),
		0.0, 100.0)
	toughness_skill = clampf(toughness_skill
		+ 1.2 * growth_decay(toughness_skill), 0.0, 100.0)
	if skill_tier(defense_skill) > skill_tier(def_before2):
		add_event("quest", "防御提升：%s（%.1f）" % [
			PROF_NAMES[skill_tier(defense_skill)], defense_skill])
	if skill_tier(toughness_skill) > skill_tier(tough_before2):
		add_event("quest", "韧性提升：%s（%.1f）" % [
			PROF_NAMES[skill_tier(toughness_skill)], toughness_skill])
	save_dirty = true

func gain_weapon_xp(kind: String, n := 1) -> void:
	# 旧接口兼容(测试/演示): 直接加熟练度数值, 正式战斗走 gain_weapon_skill
	weapon_skill[kind] = clampf(skill_of(kind) + float(n), 0.0, 100.0)
	update_hero_prof()
	save_dirty = true

func gain_exp(n: int) -> void:
	hero_exp += n
	while hero_exp >= hero_level * 20:
		hero_exp -= hero_level * 20
		hero_level += 1
		hero_e["maxhp"] = float(hero_e["maxhp"]) + 6.0
		hero_e["hp"] = minf(float(hero_e["maxhp"]), float(hero_e["hp"]) + 6.0)
		log_msg("等级提升：Lv%d（生命上限+6，负重上限+1kg）" % hero_level)
		spawn_float(hero_e, "Lv%d" % hero_level, Color(0.98, 0.85, 0.5))
	save_dirty = true

func init_new_game() -> void:
	bag = {"w_single_cheap": 1, "head_visor": 1, "body_jacket": 1,
		"legs_worn": 1, "cyber_arm": 1, "bandage": 2}
	equip = {"main": "w_single_cheap", "off": "", "head": "head_visor",
		"body": "body_jacket", "legs": "legs_worn", "cyber": "cyber_arm"}
	weapon_xp = {}
	weapon_skill = {}
	defense_skill = 0.0
	toughness_skill = 0.0
	last_defeat_growth_t = -9999.0
	dev_prof_override = -1
	hero_level = 1
	hero_exp = 0
	hunger = 82.0
	fatigue = 88.0
	wounds = {"head": 0.0, "torso": 0.0, "arm": 0.0, "leg": 0.0}
	cyber_integrity = 100.0
	cyber_heat = 0.0
	kills_total = 0
	quests = {"rent": {"state": "active"}, "cleaner": {"state": "active"}}
	clues = ["心脏是租来的，今晚先活下去。"]
	money = 60
	medical_debt = 0
	sync_bag_mirrors()
	if not hero_e.is_empty():
		hero_e["armor"] = equip_def_total()
		switch_weapon("single", true) # 开局只有廉价直刀
	update_hero_prof()

## 装备/卸下 (正式换装入口; 战斗中不可换装, 脱战后换)
func equip_item(id: String) -> bool:
	var def := item_def(id)
	var slot := str(def.get("slot", ""))
	if slot not in SLOT_ORDER or not owns_item(id):
		return false
	if hero_e["state"] == "combat" or not hero_e["act"].is_empty():
		log_msg("战斗中不能换装，脱战后再换")
		return false
	if slot == "off" and equipped_weapon_kind() != "single":
		log_msg("副手装备仅单手武器时可用")
		return false
	equip[slot] = id
	if slot == "main":
		var kind := str(def.get("weapon", "single"))
		if kind != "single" and str(equip.get("off", "")) != "":
			equip["off"] = "" # 双手/双持武器卸下副手小盾回背包
			log_msg("副手小盾已收回背包")
		switch_weapon(kind)
		update_hero_prof()
	hero_e["armor"] = equip_def_total()
	log_msg("装备：%s（%s）" % [def["name"], SLOT_NAMES[slot]])
	save_dirty = true
	refresh_hud()
	return true

func unequip_slot(slot: String) -> bool:
	if slot == "main":
		log_msg("主手不能空手，换另一把武器即可")
		return false
	if str(equip.get(slot, "")) == "":
		return false
	if hero_e["state"] == "combat" or not hero_e["act"].is_empty():
		log_msg("战斗中不能换装，脱战后再换")
		return false
	log_msg("卸下：%s" % item_def(str(equip[slot]))["name"])
	equip[slot] = ""
	hero_e["armor"] = equip_def_total()
	save_dirty = true
	refresh_hud()
	return true

func use_item(id: String) -> bool:
	var def := item_def(id)
	if str(def.get("slot", "")) != "use" or not owns_item(id):
		return false
	if id == "bandage":
		cmd_bandage() # 走真实包扎流程, 完成才扣1
		return hero_e["state"] == "bandage"
	consume_item(id)
	hunger = clampf(hunger + float(def.get("hunger", 0.0)), 0.0, 100.0)
	hero_e["hp"] = minf(float(hero_e["maxhp"]),
		float(hero_e["hp"]) + float(def.get("heal", 0.0)))
	fatigue = clampf(fatigue + 4.0, 0.0, 100.0)
	log_msg("吃了%s（饥饿%d）" % [def["name"], int(hunger)])
	spawn_float(hero_e, "+%d" % int(def.get("heal", 0.0)), Color(0.65, 1.0, 0.9))
	save_dirty = true
	refresh_hud()
	return true

func sell_price(id: String) -> int:
	return int(round(float(item_def(id).get("value", 0)) * 0.55)) \
		if id != "part" else 18

## 任务奖励接口 (最小任务系统): 发放物品/欧元并记事件, 供任务完成调用
func grant_quest_reward(item_id: String, cash := 0) -> void:
	if item_id != "":
		if is_unique_item(item_id) and owns_item(item_id):
			cash += sell_price(item_id)
			log_msg("任务奖励%s已拥有，折现 €%d" % [item_def(item_id)["name"],
				sell_price(item_id)])
		else:
			add_item(item_id, 1, true)
	if cash > 0:
		add_money(cash)
		log_msg("任务奖励欧元 +%d" % cash)
	save_dirty = true
	refresh_hud()

func check_quests() -> void:
	if str(quests.get("rent", {}).get("state", "")) == "active" and money >= 300:
		quests["rent"]["state"] = "done"
		clues.append("凑够 €300：心脏租金有着落了（缴纳入口待剧情开放）。")
		log_msg("任务完成：凑够心脏租金 €300")
		gain_exp(10)
	if str(quests.get("cleaner", {}).get("state", "")) == "active" \
			and kills_total >= 5:
		quests["cleaner"]["state"] = "done"
		log_msg("任务完成：街区清道夫（击倒5名敌对）")
		grant_quest_reward("w_daggers", 0)
		gain_exp(15)

func add_clue(s: String) -> void:
	if s not in clues:
		clues.append(s)
		save_dirty = true


func apply_hero_wound(dmg: float) -> void:
	var r := rng.randf()
	var part := "torso" if r < 0.45 else ("arm" if r < 0.65 \
		else ("leg" if r < 0.88 else "head"))
	wounds[part] = clampf(float(wounds[part]) + dmg * 0.55 * (1.0 - toughness_skill * 0.002), 0.0, 100.0) # A轮 韧性-0.2%/点伤势累积
	cyber_integrity = clampf(cyber_integrity - dmg * 0.06, 0.0, 100.0)

func heal_wounds(amount: float) -> void:
	for k in wounds.keys():
		wounds[k] = clampf(float(wounds[k]) - amount, 0.0, 100.0)

func wound_label(v: float) -> String:
	if v < 8.0: return "完好"
	if v < 30.0: return "轻伤"
	if v < 55.0: return "中伤"
	if v < 80.0: return "重伤"
	return "危重"

func is_test_run() -> bool:
	return bag_test or menu_test or hud_test or map_test or event_test or survival_test or dialogue_test or quest_test or growth_test or trade_test or battle_test or amb_test or p34_test or p34b_test or p34c_test or retry_test or npc_test or mus_test or mus_demo or clock_test or crime_test or conflict_test \
		or v08_test or exit_test or retarget_test or switch_test \
		or shot_mode != "" or hud_shot != "" or demo or demo3v3 or amb_demo



# ---------- P2-4/P2-5 RPG 面板 (背包/装备/角色/技能/日志/队伍, 真实数据) ----------
var rpg_panel: Panel
var rpg_title: Label
var rpg_content: VBoxContainer
var rpg_page := "bag"
var rpg_sel_item := ""
var reset_btn: Button
var rpg_close_btn: Button
var reset_armed := false

func _rpg_btn(parent: Control, text: String, h := 42, px := 16) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, h)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", px)
	b.add_theme_color_override("font_color", Color(0.92, 0.97, 0.97))
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.50, 0.54))
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _hud_style(Color(0.05, 0.07, 0.09, 0.85), Color(0.35, 0.85, 0.85, 0.30)))
	b.add_theme_stylebox_override("hover", _hud_style(Color(0.08, 0.13, 0.15, 0.90), Color(0.45, 0.95, 0.90, 0.55)))
	b.add_theme_stylebox_override("pressed", _hud_style(Color(0.10, 0.26, 0.26, 0.90), Color(0.45, 0.95, 0.90, 0.80)))
	b.add_theme_stylebox_override("disabled", _hud_style(Color(0.04, 0.05, 0.07, 0.55), Color(0.35, 0.85, 0.85, 0.15)))
	parent.add_child(b)
	return b

func _rpg_label(parent: Control, text: String, px := 16,
		c := Color(0.90, 0.92, 0.94)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

## 触屏拖动滚动: 子按钮 mouse_filter=STOP 会吞拖动, ScrollContainer
## 原生拖滚在 iPad 上不生效。注册后 _input 全局接管: 按下在滚动区内,
## 移动>10px 开始滚动并禁用子按钮防误触选中/装备, 松手恢复; 点选照常。
func _register_touch_scroll(scroll: ScrollContainer) -> void:
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	scroll.scroll_deadzone = 8
	if not touch_scrolls.has(scroll):
		touch_scrolls.append(scroll)

func _scroll_at(pos: Vector2) -> ScrollContainer:
	for i in range(touch_scrolls.size() - 1, -1, -1):
		var sc: ScrollContainer = touch_scrolls[i]
		if not is_instance_valid(sc):
			touch_scrolls.remove_at(i)
			continue
		if sc.is_visible_in_tree() and sc.get_global_rect().has_point(pos):
			return sc
	return null

func _scroll_set_btns_enabled(enabled: bool) -> void:
	if enabled:
		for b in scroll_disabled_btns:
			if is_instance_valid(b):
				(b as Button).disabled = false
		scroll_disabled_btns.clear()
	elif scroll_drag_ref != null:
		for node in scroll_drag_ref.find_children("*", "Button", true, false):
			var btn := node as Button
			if not btn.disabled:
				btn.disabled = true
				scroll_disabled_btns.append(btn)

func _handle_scroll_input(event: InputEvent) -> bool:
	# 返回 true=已接管滚动手势
	if event is InputEventMouseButton and event.pressed \
			and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var sc := _scroll_at(event.position)
		if sc != null:
			sc.scroll_vertical += -70 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 70
			get_viewport().set_input_as_handled()
			return true
		return false
	var press_pos := Vector2.ZERO
	var is_press := false
	var is_release := false
	var drag_rel := Vector2.ZERO
	var drag_pos := Vector2.ZERO
	var is_drag := false
	if event is InputEventScreenTouch:
		press_pos = event.position
		is_press = event.pressed
		is_release = not event.pressed
	elif event is InputEventScreenDrag:
		is_drag = true
		drag_pos = event.position
		drag_rel = event.relative
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		press_pos = event.position
		is_press = event.pressed
		is_release = not event.pressed
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		is_drag = true
		drag_pos = event.position
		drag_rel = event.relative
	if is_press:
		scroll_drag_ref = _scroll_at(press_pos)
		scroll_drag_start = press_pos
		scroll_dragging = false
		return false
	if is_drag and scroll_drag_ref != null:
		if not scroll_dragging and drag_pos.distance_to(scroll_drag_start) > 10.0:
			scroll_dragging = true
			_scroll_set_btns_enabled(false)
		if scroll_dragging:
			scroll_drag_ref.scroll_vertical -= int(round(drag_rel.y))
			get_viewport().set_input_as_handled()
			return true
		return false
	if is_release:
		var was := scroll_dragging
		scroll_dragging = false
		scroll_drag_ref = null
		if was:
			# 松手帧后恢复按钮, 防本次松手误触选中/装备
			get_tree().create_timer(0.05).timeout.connect(
				func() -> void: _scroll_set_btns_enabled(true))
			get_viewport().set_input_as_handled()
			return true
	return false

func build_rpg_panel(root: Control) -> void:
	rpg_panel = Panel.new()
	rpg_panel.anchor_left = 0.5; rpg_panel.anchor_right = 0.5
	rpg_panel.anchor_top = 0.5; rpg_panel.anchor_bottom = 0.5
	rpg_panel.position = Vector2(-460, -310)
	rpg_panel.size = Vector2(920, 620)
	rpg_panel.add_theme_stylebox_override("panel",
		_hud_style(Color(0.04, 0.05, 0.07, 0.95), Color(0.35, 0.85, 0.85, 0.45), 8))
	rpg_panel.visible = false
	root.add_child(rpg_panel)
	rpg_title = _hud_label(rpg_panel, "", Vector2(24, 14), 26, Color(0.45, 0.95, 0.90))
	var tabs := [["bag", "背包·装备"], ["char", "角色"], ["skills", "技能"],
		["quest", "日志"], ["team", "队伍"]]
	for i in range(tabs.size()):
		var tb := _row_btn(rpg_panel, tabs[i][1], Rect2(24 + i * 132, 52, 124, 40))
		var pid: String = tabs[i][0]
		tb.pressed.connect(func() -> void:
			unlock_audio(); play_sfx("ui", -12.0, 1.0); open_menu(pid))
	rpg_content = VBoxContainer.new()
	rpg_content.position = Vector2(24, 104)
	rpg_content.size = Vector2(872, 440)
	rpg_content.add_theme_constant_override("separation", 8)
	rpg_panel.add_child(rpg_content)
	rpg_close_btn = _row_btn(rpg_panel, "关闭", Rect2(24, 556, 872, 48))
	rpg_close_btn.pressed.connect(func() -> void:
		unlock_audio(); play_sfx("ui", -12.0, 1.0); close_menu())

func open_rpg_page(page: String) -> void:
	rpg_page = page
	menu_open_id = page
	if menu_panel: menu_panel.visible = false
	if fullmap_panel: fullmap_panel.visible = false
	if event_panel: event_panel.visible = false
	# 适配小屏: 面板不超视口 (iPad横屏920x620, 手机横屏等比收)
	var vp := get_viewport().get_visible_rect().size
	var pw := minf(920.0, vp.x - 16.0)
	var ph := minf(620.0, vp.y - 16.0)
	rpg_panel.offset_left = -pw * 0.5
	rpg_panel.offset_top = -ph * 0.5
	rpg_panel.offset_right = pw * 0.5
	rpg_panel.offset_bottom = ph * 0.5
	rpg_content.size = Vector2(pw - 48.0, ph - 180.0)
	if rpg_close_btn:
		rpg_close_btn.position = Vector2(24, ph - 64.0)
		rpg_close_btn.size = Vector2(pw - 48.0, 48)
	rpg_panel.visible = true
	rebuild_rpg_page()
	refresh_hud()

func rebuild_rpg_page() -> void:
	if rpg_content == null:
		return
	for ch in rpg_content.get_children():
		ch.queue_free()
	match rpg_page:
		"bag":
			rpg_title.text = "背包 · 装备栏"
			_build_bag_page()
		"char":
			rpg_title.text = "角色"
			_build_text_page(char_text())
		"skills":
			rpg_title.text = "技能 · 武器熟练度"
			_build_text_page(skills_text())
		"quest":
			rpg_title.text = "日志 · 任务与线索"
			_build_text_page(quest_text())
			var eb := _rpg_btn(rpg_content, "查看事件记录（历史/筛选）", 44, 17)
			eb.pressed.connect(func() -> void: open_menu("log"))
		"team":
			rpg_title.text = "队伍"
			_build_text_page(team_text())

func _build_text_page(text: String) -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rpg_content.add_child(scroll)
	_register_touch_scroll(scroll)
	var l := _rpg_label(scroll, text, 17)
	l.custom_minimum_size = Vector2(rpg_content.size.x - 24.0, 0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _build_bag_page() -> void:
	_rpg_label(rpg_content, "欧元 €%d · 负重 %.1f / %.0f kg%s · 战斗中不能换装" % [
		money, bag_weight(), carry_cap(),
		"（超重！移速×%.2f）" % overweight_factor() if bag_weight() > carry_cap() else ""],
		16, Color(0.98, 0.82, 0.55))
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rpg_content.add_child(hbox)
	# 左: 装备栏六部位 (点选查看, 详情区卸下)
	var equip_box := VBoxContainer.new()
	equip_box.custom_minimum_size = Vector2(212, 0)
	equip_box.add_theme_constant_override("separation", 7)
	hbox.add_child(equip_box)
	_rpg_label(equip_box, "装备栏", 17, Color(0.45, 0.95, 0.90))
	for slot in SLOT_ORDER:
		var id := str(equip.get(slot, ""))
		var label := "%s：%s" % [SLOT_NAMES[slot],
			item_def(id)["name"] if id != "" else "（空）"]
		if slot == "off" and id == "" and equipped_weapon_kind() in ["daggers", "shield"]:
			label = "副手：%s（同套）" % ("左手匕" if hero_weapon == "daggers" else "防爆盾")
		elif slot == "off" and id == "" and equipped_weapon_kind() in ["katana", "spear", "great"]:
			label = "副手：（双手武器）"
		var b := _rpg_btn(equip_box, label, 44, 15)
		if id != "":
			b.add_theme_color_override("font_color",
				ITEM_QUALITY_COLORS[int(item_def(id)["quality"])])
			var sel_id := id
			b.pressed.connect(func() -> void:
				rpg_sel_item = sel_id
				rebuild_rpg_page())
		else:
			b.disabled = true
	# 中: 背包物品列表 (数量/品质/价值/负重)
	var list_box := VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(list_box)
	_rpg_label(list_box, "背包物品（点选看详情）", 17, Color(0.45, 0.95, 0.90))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_child(scroll)
	_register_touch_scroll(scroll)
	var items_box := VBoxContainer.new()
	items_box.add_theme_constant_override("separation", 6)
	items_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(items_box)
	var ids := bag.keys()
	ids.sort_custom(func(a: String, b2: String) -> bool:
		var sa := SLOT_ORDER.find(str(item_def(a).get("slot", "")))
		var sb2 := SLOT_ORDER.find(str(item_def(b2).get("slot", "")))
		return sa < sb2 if sa != sb2 else a < b2)
	if rpg_sel_item == "" or not owns_item(rpg_sel_item):
		rpg_sel_item = str(equip.get("main", ""))
	for item_id in ids:
		var def := item_def(item_id)
		var equipped: bool = item_id in equip.values()
		var b := _rpg_btn(items_box, "%s%s ×%d [%s] €%d · %.1fkg" % [
			"● " if equipped else "", def["name"], item_count(item_id),
			ITEM_QUALITY_NAMES[int(def["quality"])], int(def["value"]),
			float(def["weight"]) * item_count(item_id)], 42, 15)
		b.add_theme_color_override("font_color",
			ITEM_QUALITY_COLORS[int(def["quality"])])
		if item_id == rpg_sel_item:
			b.modulate = Color(1.35, 1.35, 1.35)
		var sel2: String = item_id
		b.pressed.connect(func() -> void:
			rpg_sel_item = sel2
			rebuild_rpg_page())
	# 右: 详情 + 装备/卸下/使用
	var detail_box := VBoxContainer.new()
	detail_box.custom_minimum_size = Vector2(300, 0)
	detail_box.add_theme_constant_override("separation", 8)
	hbox.add_child(detail_box)
	_rpg_label(detail_box, "详情", 17, Color(0.45, 0.95, 0.90))
	var sel := rpg_sel_item
	if sel != "" and owns_item(sel):
		var def2 := item_def(sel)
		var slot2 := str(def2.get("slot", ""))
		var stat_lines: Array = []
		if def2.has("atk"): stat_lines.append("攻击×%.2f" % float(def2["atk"]))
		if def2.has("def"): stat_lines.append("减伤+%d%%" % int(float(def2["def"]) * 100.0))
		if def2.has("bleed_res"): stat_lines.append("出血概率-%d%%" % int(float(def2["bleed_res"]) * 100.0))
		if def2.has("speed"): stat_lines.append("移速+%d%%" % int(float(def2["speed"]) * 100.0))
		if def2.has("heal"): stat_lines.append("生命+%d" % int(def2["heal"]))
		if def2.has("hunger"): stat_lines.append("饥饿+%d" % int(def2["hunger"]))
		_rpg_label(detail_box, "%s [%s]\n部位：%s · 数量 ×%d\n价值 €%d（出售 €%d）· 单重 %.1fkg\n%s\n\n%s" % [
			def2["name"], ITEM_QUALITY_NAMES[int(def2["quality"])],
			SLOT_NAMES.get(slot2, "消耗品" if slot2 == "use" else "材料"),
			item_count(sel), int(def2["value"]), sell_price(sel),
			float(def2["weight"]),
			" · ".join(stat_lines) if not stat_lines.is_empty() else "无属性修正",
			def2["desc"]], 16)
		var is_equipped: bool = sel in equip.values()
		if slot2 in SLOT_ORDER and not is_equipped:
			var eb := _rpg_btn(detail_box, "装备到%s" % SLOT_NAMES[slot2], 46, 17)
			eb.pressed.connect(func() -> void:
				unlock_audio(); play_sfx("gear_leather", -11.0, 1.0)
				equip_item(sel)
				rebuild_rpg_page())
		if is_equipped and slot2 != "main":
			var ub := _rpg_btn(detail_box, "卸下", 46, 17)
			ub.pressed.connect(func() -> void:
				unlock_audio(); play_sfx("gear_leather", -11.0, 0.9)
				unequip_slot(slot2)
				rebuild_rpg_page())
		if slot2 == "use":
			var use_b := _rpg_btn(detail_box,
				"包扎（止血）" if sel == "bandage" else "使用", 46, 17)
			use_b.pressed.connect(func() -> void:
				unlock_audio(); play_sfx("ui", -12.0, 1.0)
				if use_item(sel) and sel == "bandage":
					close_menu()
				else:
					rebuild_rpg_page())
	else:
		_rpg_label(detail_box, "（背包是空的）", 16)

## ---- P2-5 真实数据文本 (UI 与验收共用同一构建) ----
func char_text() -> String:
	var main_id := str(equip.get("main", ""))
	return """YH · Lv%d（经验 %d/%d）
生命 %d/%d%s · 打法 %s
主手 %s · 攻击倍率 ×%.2f · 减伤 %d%% · 出血抗性 %d%%
移速倍率 ×%.2f · 负重 %.1f/%.0fkg%s

身体部位伤势
头部 %s（%d）· 躯干 %s（%d）
手臂 %s（%d）· 腿部 %s（%d）
（臂伤≥50攻击×0.94，腿伤≥50移速×0.90；包扎/休息恢复）

基础属性（真实生效值）
战斗熟练度 %s（当前武器 %.1f/100）
防御 %.1f/100（减伤+%d%%）· 韧性 %.1f/100（出血抗性+%d%%，伤势累积-%d%%）
击倒敌对 %d · 欧元 €%d · 零件 %d · 医疗债务 €%d（无息）

义体状态
%s · 完好度 %d%% · 过热 %d%%（≥80攻击×0.90）
饥饿 %d/100%s · 疲劳 %d/100%s""" % [
		hero_level, hero_exp, hero_level * 20,
		int(hero_e["hp"]), int(hero_e["maxhp"]),
		" · 出血" if hero_e["bleed"] else "", stance,
		item_def(main_id).get("name", "无"), equip_atk_mult(),
		int(round(equip_def_total() * 100.0)), int(round(equip_bleed_resist() * 100.0)),
		move_speed_mult(), bag_weight(), carry_cap(),
		" 超重" if bag_weight() > carry_cap() else "",
		wound_label(float(wounds["head"])), int(wounds["head"]),
		wound_label(float(wounds["torso"])), int(wounds["torso"]),
		wound_label(float(wounds["arm"])), int(wounds["arm"]),
		wound_label(float(wounds["leg"])), int(wounds["leg"]),
		PROF_NAMES[hero_prof], skill_of(hero_weapon),
		defense_skill, int(round(defense_skill * 0.08)),
		toughness_skill, int(round(toughness_skill * 0.15)),
		int(round(toughness_skill * 0.2)),
		kills_total, money, parts, medical_debt,
		item_def(str(equip.get("cyber", ""))).get("name", "无义体"),
		int(cyber_integrity), int(cyber_heat),
		int(hunger), "（<25攻击×0.92）" if hunger < 25.0 else "",
		int(fatigue), "（<25移速×0.92）" if fatigue < 25.0 else ""]

func skills_text() -> String:
	var lines: Array = []
	for kind in ["single", "katana", "spear", "daggers", "great", "shield"]:
		var owned := false
		for id in bag.keys():
			if str(item_def(id).get("weapon", "")) == kind:
				owned = true
		var v := skill_of(kind)
		var tier := skill_tier(v)
		var moves: Array = {"single": single_moves(), "katana": katana_moves(),
			"spear": spear_moves(), "daggers": dagger_moves(),
			"great": great_moves(), "shield": shield_moves()}[kind]
		var mastered: Array = []
		var locked: Array = []
		var next_at := -1.0
		var next_name := ""
		for mv in moves:
			var th := float(MOVE_UNLOCK.get(mv["name"], 0.0))
			if th <= v:
				mastered.append(mv["name"])
			else:
				locked.append("%s(%.0f)" % [mv["name"], th])
				if next_at < 0.0 or th < next_at:
					next_at = th
					next_name = mv["name"]
		var bar_n := int(round(v / 5.0))
		var bar := "#".repeat(bar_n) + "-".repeat(20 - bar_n)
		var next_txt := "招式已全开放" if next_at < 0.0 else \
			"下一招「%s」需熟练度 %.0f（还差 %.1f）" % [next_name, next_at, next_at - v]
		var mb := mastery_bonus(kind)
		lines.append("%s%s · 熟练度 %.1f/100（%s）\n  [%s] %s\n  大师收益（50后每点攻击+0.15%%/招架+0.06/减伤+0.04%%）：攻击+%.2f%% 招架+%.2f 减伤+%.2f%%\n  已掌握：%s%s" % [
			WEAPON_STATS[kind]["name"], "" if owned else "（未获得）",
			v, PROF_NAMES[tier], bar, next_txt,
			float(mb["atk"]) * 100.0, float(mb["parry"]) * 100.0,
			float(mb["def"]) * 100.0, "、".join(mastered),
			"\n  未解锁：" + "、".join(locked) if not locked.is_empty() else ""])
	lines.append("\n防御 %.1f/100（减伤+%.1f%%）· 韧性 %.1f/100（出血抗性+%.1f%%）" % [
		defense_skill, defense_skill * 0.08,
		toughness_skill, toughness_skill * 0.15])
	lines.append("成长：命中/招架/格挡/反击分别结算，强敌经验高、弱敌经验低，高熟练度增长递减；击倒不给武器经验。开发模式可临时覆盖档位测试。")
	return "\n\n".join(lines)

func quest_text() -> String:
	var rent_done: bool = str(quests.get("rent", {}).get("state", "")) == "done"
	var cleaner_done: bool = str(quests.get("cleaner", {}).get("state", "")) == "done"
	var lines: Array = ["当前任务"]
	for ob in objectives:
		lines.append("· 目标：" + str(ob.get("text", "")))
	if dlg != null and dlg.flags.has("medicine_job"):
		if dlg.flags.has("medicine_delivered") and dlg.flags.has("filter_paid"):
			pass # 已完成, 见下方
		else:
			lines.append("· 街区差事：进行中（按日志目标前往对应地点）")
	if not rent_done:
		lines.append("· 凑够心脏租金：欧元 €%d / €300" % money)
	if not cleaner_done:
		lines.append("· 街区清道夫：击倒敌对 %d / 5（奖励：双匕）" % kills_total)
	if rent_done and cleaner_done:
		lines.append("· （暂无，活下去）")
	lines.append("\n已完成任务")
	if rent_done:
		lines.append("· 凑够心脏租金 €300")
	if cleaner_done:
		lines.append("· 街区清道夫（击倒5名敌对）")
	if dlg != null and dlg.flags.has("medicine_delivered") \
			and dlg.flags.has("filter_paid"):
		lines.append("· 街区差事（跨三处人物，已完成）")
	if not rent_done and not cleaner_done and not (dlg != null \
			and dlg.flags.has("medicine_delivered") and dlg.flags.has("filter_paid")):
		lines.append("· （无）")
	lines.append("\n已获得线索")
	for c in clues:
		lines.append("· " + str(c))
	var disc: Array = []
	for s2 in map_shops():
		if discovered_shops.get(s2["id"], false):
			disc.append(s2["name"])
	lines.append("· 已发现店铺：%s" % ("、".join(disc) if not disc.is_empty() else "无"))
	lines.append("\n街区状态")
	lines.append("· 南街暂时安全程度 %d（-3 危险 .. 3 安全；守卫胜巡查更勤帮派避开，帮派胜活动逼近中央）" % conflict_safety)
	lines.append("· 巡查守卫关系 %d · 帮派关系 %d（介入冲突会改变；关系极差会在近处敌视你）" % [conflict_guard_rel, conflict_gang_rel])
	lines.append("· 街区冲突：南街西段 22:00-01:00 巡查与帮派可能自行冲突，可围观/介入/离开")
	lines.append("· 街区声望 %d（-10..10；>=3 商铺熟客买价-5%%，<=-3 买价+10%%）· 已听闻传闻 %d 条（找店员/守卫/酒吧人物打听消息）" % [crime_rep, rumor_player_known.size()])
	lines.append("\n（任务/线索/日志目标均为真实状态；势力与结算链待后续开放）")
	return "\n".join(lines)

func team_text() -> String:
	return """队伍（未招募队友，只显示主角）

YH · Lv%d
状态 生命 %d/%d%s · 打法 %s
伤势 头%s/躯干%s/臂%s/腿%s
装备 主手%s · 副手%s · 头部%s
     身体%s · 腿部%s · 义体%s
战术 %s（底部图标切换：进攻/防反/死守）

招募系统待开发（3对3 仅为开发模式测试编成）。""" % [
		hero_level, int(hero_e["hp"]), int(hero_e["maxhp"]),
		" · 出血" if hero_e["bleed"] else "", stance,
		wound_label(float(wounds["head"])), wound_label(float(wounds["torso"])),
		wound_label(float(wounds["arm"])), wound_label(float(wounds["leg"])),
		item_def(str(equip.get("main", ""))).get("name", "无"),
		item_def(str(equip.get("off", ""))).get("name", "无"),
		item_def(str(equip.get("head", ""))).get("name", "无"),
		item_def(str(equip.get("body", ""))).get("name", "无"),
		item_def(str(equip.get("legs", ""))).get("name", "无"),
		item_def(str(equip.get("cyber", ""))).get("name", "无"), stance]

## 截图演示数据: 经真实 add_item/equip_item 路径注入, 非伪造界面
func seed_rpg_demo() -> void:
	money = 180
	add_item("w_katana")
	add_item("body_vest")
	add_item("off_buckler")
	add_item("food_cake", 2)
	add_item("food_noodle")
	add_item("part", 7)
	equip_item("w_katana")
	equip_item("body_vest")
	weapon_xp["katana"] = 11
	weapon_xp["single"] = 5
	weapon_skill["katana"] = 12.5
	weapon_skill["single"] = 6.0
	defense_skill = 4.0
	toughness_skill = 3.0
	update_hero_prof()
	wounds = {"head": 6.0, "torso": 34.0, "arm": 18.0, "leg": 12.0}
	hero_e["hp"] = 186.0
	kills_total = 3
	hunger = 64.0
	fatigue = 71.0
	cyber_heat = 22.0
	discovered_shops["weapon"] = true
	discovered_shops["pawn"] = true
	add_clue("武器店老板说：太刀要配剑道步法。")
	seed_hud_demo_events()
	refresh_hud()




## B轮验收: 昏迷苏醒撤退/重伤恶化/尸体保留清理/搜刮逐件负重/唯一不重复/
## 存档重进一致/街头补充/剧情不复活 (独立测试存档)
func loot_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	init_new_game()
	money = 100
	medical_debt = 0
	(hero_e["rig"] as Rig).position = Vector3(0, 0, 0)
	hero_e["hp"] = 240.0
	hero_e["state"] = "idle"
	var claw: Dictionary = entities[1]
	var spear: Dictionary = entities[2]
	var story: Dictionary = {}
	for e in entities:
		if str(e.get("story_id", "")) == "test_foe3":
			story = e
	# 判定规则: 未过量=昏迷 / 中等过量=重伤 / 大过量或重击过量=死亡 / 出血=重伤
	claw["bleed"] = false
	if classify_down(claw, 0.0, {}) != "unconscious": fails.append("class_unconscious")
	if classify_down(claw, 30.0, {}) != "critical": fails.append("class_critical")
	if classify_down(claw, 50.0, {}) != "dead": fails.append("class_dead")
	if classify_down(claw, 30.0, {"heavy": true}) != "dead": fails.append("class_heavy_dead")
	if classify_down(claw, 0.0, {"move": "出血"}) != "critical": fails.append("class_bleed_critical")
	# 昏迷 + 搜刮栏逐件取走 (惊醒概率置0确定性; 默认30%)
	claw["hp"] = 10.0
	kill_entity(claw, (hero_e["rig"] as Rig).position, hero_e, {"overkill": 0.0})
	if str(claw["down_state"]) != "unconscious": fails.append("claw_not_unconscious:" + str(claw["down_state"]))
	claw["death"] = {}
	claw["loot_wake_chance"] = 0.0
	claw["carry"] = {"money": 37, "items": {"part": 2, "w_daggers": 1, "bandage": 1}}
	sync_looted(claw)
	var part0 := int(bag.get("part", 0))
	var w0 := bag_weight()
	open_loot_panel(claw)
	if not loot_panel.visible: fails.append("loot_panel_not_open")
	loot_take("money", "")
	if money != 137 or int(claw["carry"]["money"]) != 0: fails.append("loot_money money=%d" % money)
	loot_take("item", "part")
	if int(bag.get("part", 0)) != part0 + 2 or bag_weight() <= w0:
		fails.append("loot_part_weight")
	loot_take("item", "w_daggers")
	if not owns_item("w_daggers"): fails.append("loot_daggers_not_owned")
	loot_take_all() # 取走剩余绷带
	if not carry_empty(claw) or not bool(claw["looted"]): fails.append("loot_not_emptied")
	close_loot_panel()
	# 死亡 + 唯一武器不可重复获得 (已拥有双匕留在身上, 欧元可取)
	spear["hp"] = 10.0
	hurt(spear, 100.0, (hero_e["rig"] as Rig).position, 0.48, hero_e, {"move": "突刺"})
	if str(spear["down_state"]) != "dead": fails.append("spear_not_dead:" + str(spear["down_state"]))
	spear["death"] = {}
	spear["carry"] = {"money": 10, "items": {"w_daggers": 1}}
	sync_looted(spear)
	open_loot_panel(spear)
	var disabled_seen := false
	for ch in loot_list_box.get_children():
		if ch is Button and (ch as Button).disabled \
				and (ch as Button).text.contains("不可重复获得"):
			disabled_seen = true
	if not disabled_seen: fails.append("unique_row_not_disabled")
	loot_take_all()
	if money != 147 or int(spear["carry"]["items"].get("w_daggers", 0)) != 1:
		fails.append("unique_repeat money=%d carry=%s" % [money, str(spear["carry"])])
	close_loot_panel()
	# 昏迷苏醒撤退: 18%生命带伤逃向街口并离开, 不原地消失/不再战
	claw["wake_t"] = 0.01
	update_down(claw, 0.02)
	if str(claw["state"]) != "flee" or bool(claw["dead"]):
		fails.append("wake_not_flee state=" + str(claw["state"]))
	if absf(float(claw["hp"]) - float(claw["maxhp"]) * 0.18) > 0.6:
		fails.append("wake_hp=%.1f" % float(claw["hp"]))
	for i in 400:
		if bool(claw.get("parked", false)):
			break
		update_entity(claw, 0.1)
	if not bool(claw.get("parked", false)) or str(claw["state"]) != "gone":
		fails.append("flee_not_gone state=" + str(claw["state"]))
	# 重伤不自醒 + 出血恶化死亡 (剧情敌人)
	story["parked"] = false
	(story["rig"] as Rig).visible = true
	(story["rig"] as Rig).position = Vector3(2.0, 0, 1.0)
	story["hp"] = 5.0
	story["bleed"] = true
	kill_entity(story, (hero_e["rig"] as Rig).position, hero_e, {"move": "出血"})
	if str(story["down_state"]) != "critical": fails.append("story_not_critical")
	story["death"] = {}
	story["wake_t"] = 0.01
	story["critical_t"] = 30.0
	update_down(story, 1.0)
	if str(story["state"]) == "flee" or str(story["down_state"]) != "critical":
		fails.append("critical_self_woke")
	story["critical_t"] = 0.5
	update_down(story, 0.6)
	if str(story["down_state"]) != "dead": fails.append("critical_not_deteriorated")
	if str(story_states.get("test_foe3", "")) != "dead": fails.append("story_state_not_dead")
	# 尸体保留: 300s内不清理; 300s后玩家在旁仍保留; 离开30m外才清理
	story["corpse_t"] = 299.0
	(hero_e["rig"] as Rig).position = Vector3(2.5, 0, 1.0)
	update_down(story, 0.5)
	if bool(story.get("parked", false)): fails.append("corpse_cleaned_early")
	story["corpse_t"] = 301.0
	update_down(story, 0.5)
	if bool(story.get("parked", false)): fails.append("corpse_cleaned_while_near")
	(hero_e["rig"] as Rig).position = Vector3(-30.0, 0, 20.0)
	update_down(story, 0.5)
	if not bool(story.get("parked", false)) or str(story["state"]) != "cleaned":
		fails.append("corpse_not_cleaned_after_leave")
	if str(story_states.get("test_foe3", "")) != "cleaned": fails.append("story_cleaned_not_recorded")
	# 存档重进: 尸体位置/状态/剩余财物一致, 已撤退/已清理不复活, 钱不重复
	(spear["rig"] as Rig).position = Vector3(3.0, 0, 1.0)
	spear["carry"] = {"money": 23, "items": {"part": 1, "w_daggers": 1}}
	sync_looted(spear)
	(hero_e["rig"] as Rig).position = Vector3(0, 0, 0)
	save_game()
	var money_snap := money
	spear["dead"] = false
	spear["down_state"] = ""
	spear["carry"] = {"money": 0, "items": {}}
	(spear["rig"] as Rig).position = Vector3.ZERO
	claw["parked"] = false
	claw["state"] = "idle"
	# P3-3: story 尸体清理已释放模型(freed), 同会话读档不重建不复活
	money = 1
	var keep_loot_test := loot_test
	loot_test = false
	load_save()
	loot_test = keep_loot_test
	if not bool(spear["dead"]) or str(spear["down_state"]) != "dead" \
			or int(spear["carry"]["money"]) != 23 \
			or int(spear["carry"]["items"].get("part", 0)) != 1 \
			or Vector2((spear["rig"] as Rig).position.x - 3.0, (spear["rig"] as Rig).position.z - 1.0).length() > 0.01:
		fails.append("save_corpse_mismatch carry=%s pos=%s" % [str(spear["carry"]), str((spear["rig"] as Rig).position)])
	if money != money_snap: fails.append("save_money_dup %d/%d" % [money, money_snap])
	if not bool(claw.get("parked", false)) or str(claw["state"]) != "gone":
		fails.append("fled_revived_on_load")
	if not bool(story.get("parked", false)) or not bool(story.get("freed", false)) \
			or str(story_states.get("test_foe3", "")) != "cleaned":
		fails.append("story_revived_on_load")
	# 街头补充: 世界时间到点从远街口走入新人(非尸体复活), 上限2, 热度拉长间隔
	var n0 := entities.size()
	game_t = 1000.0
	street_heat = 0.0
	street_last_down_t = 0.0
	street_next_t = 999.0
	loot_test = false
	update_street_replenish(0.1)
	loot_test = keep_loot_test
	if entities.size() != n0 + 1:
		fails.append("street_no_spawn")
	else:
		var ne: Dictionary = entities[entities.size() - 1]
		var nd := (ne["rig"] as Rig).position.distance_to((hero_e["rig"] as Rig).position)
		if not bool(ne.get("street", false)) or str(ne["state"]) != "enter" or nd < 25.0:
			fails.append("street_spawn_bad state=%s dist=%.1f" % [str(ne["state"]), nd])
		if str(ne.get("story_id", "")) != "": fails.append("street_spawn_is_story")
	street_next_t = game_t - 1.0
	loot_test = false
	update_street_replenish(0.1) # 第二人补满上限
	var n2 := entities.size()
	street_next_t = game_t - 1.0
	update_street_replenish(0.1) # 上限2已满, 不再补
	loot_test = keep_loot_test
	if entities.size() != n2 or active_street_enemies() != 2:
		fails.append("street_cap active=%d" % active_street_enemies())
	street_heat = 2.5
	street_next_t = game_t - 1.0
	loot_test = false
	update_street_replenish(0.1)
	loot_test = keep_loot_test
	if absf((street_next_t - game_t) - 150.0) > 1.0:
		fails.append("street_heat_interval=%.0f" % (street_next_t - game_t))
	print("LOOT_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
		" money=", money, " active_street=", active_street_enemies(),
		" story=", str(story_states.get("test_foe3", "")))
	get_tree().quit()

## P2-4 验收: 开局/买入/出售/换装属性/负重/搜刮/存档往返 (同步审计)
func bag_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	init_new_game()
	hero_e["hp"] = 240.0
	hero_e["maxhp"] = 240.0
	hero_e["state"] = "idle"
	hero_e["act"] = {}
	# 开局只有廉价直刀, 其余五武器未拥有, 正式界面无免费切换
	if equipped_weapon_kind() != "single" or hero_weapon != "single":
		fails.append("start_weapon_not_single")
	for wid in ["w_katana", "w_spear", "w_daggers", "w_great", "w_shield"]:
		if owns_item(wid):
			fails.append("start_owns:" + wid)
	if dev_panel.visible:
		fails.append("dev_visible_formal_switch")
	for wk in weapon_btns.keys():
		if not dev_panel.is_ancestor_of(weapon_btns[wk]):
			fails.append("weapon_btn_outside_dev:" + wk)
	if bandages != 2 or money != 60:
		fails.append("start_currency")
	# 买入: 武器店买太刀扣钱入包
	money = 500
	open_shop("weapon")
	var buy_idx := -1
	for i in range(shop_rows.size()):
		if shop_rows[i]["kind"] == "buy" and shop_rows[i]["item"] == "w_katana":
			buy_idx = i
	if buy_idx < 0:
		fails.append("katana_not_stocked")
	else:
		shop_action(buy_idx)
		if money != 240 or not owns_item("w_katana"):
			fails.append("buy_katana money=%d owns=%s" % [money, owns_item("w_katana")])
	close_shop()
	# 换装属性生效: 太刀攻击倍率 > 廉价直刀; 防刺服减伤实测
	var atk_cheap := equip_atk_mult()
	if not equip_item("w_katana") or hero_weapon != "katana":
		fails.append("equip_katana")
	if equip_atk_mult() <= atk_cheap:
		fails.append("atk_mult_not_up %.3f->%.3f" % [atk_cheap, equip_atk_mult()])
	var foe: Dictionary = entities[1]
	var mv: Dictionary = katana_moves()[0]
	var dmg_katana := calc_damage(hero_e, foe, mv)
	equip_item("w_single_cheap")
	var dmg_cheap := calc_damage(hero_e, foe, mv)
	if dmg_katana <= dmg_cheap:
		fails.append("dmg_not_up %.1f->%.1f" % [dmg_cheap, dmg_katana])
	add_item("body_vest")
	var def_before := equip_def_total()
	equip_item("body_vest")
	if equip_def_total() <= def_before or absf(float(hero_e["armor"]) - equip_def_total()) > 0.001:
		fails.append("def_not_applied")
	# 出售: 当铺卖零件与食物, 已装备不卖
	add_item("part", 3)
	add_item("food_cake")
	open_shop("pawn")
	var money0 := money
	for i in range(shop_rows.size()):
		if shop_rows[i]["kind"] == "sell" and shop_rows[i]["item"] == "part":
			shop_action(i)
			break
	if money != money0 + 18 or parts != 2:
		fails.append("sell_part money=%d parts=%d" % [money, parts])
	var vest_row_disabled := false
	for row in shop_rows:
		if row["kind"] == "sell" and row["item"] == "body_vest":
			vest_row_disabled = bool(row["disabled"])
	if not vest_row_disabled:
		fails.append("equipped_sellable")
	close_shop()
	# 负重超重减速
	var spd0 := move_speed_mult()
	add_item("part", 80)
	if bag_weight() <= carry_cap() or move_speed_mult() >= spd0:
		fails.append("overweight_no_slow w=%.1f cap=%.0f spd=%.2f" % [
			bag_weight(), carry_cap(), move_speed_mult()])
	consume_item("part", 80)
	# B轮搜刮入包: 实际随身财物经搜刮栏逐件取走 (loottest 全覆盖)
	var loot_e: Dictionary = entities[1]
	loot_e["dead"] = true
	loot_e["down_state"] = "dead"
	loot_e["carry"] = {"money": 0, "items": {"part": 2}}
	sync_looted(loot_e)
	var part_before := int(bag.get("part", 0))
	open_loot_panel(loot_e)
	loot_take("item", "part")
	close_loot_panel()
	if int(bag.get("part", 0)) != part_before + 2:
		fails.append("loot_not_in_bag")
	loot_e["dead"] = false
	loot_e["down_state"] = ""
	# 存档退出读档往返: 背包/装备/货币/负重一致
	equip_item("w_katana")
	save_game()
	var snap := {"money": money, "bag": bag.duplicate(), "equip": equip.duplicate(),
		"weight": bag_weight(), "xp": weapon_xp.duplicate()}
	init_new_game()
	money = 1
	# 手动读档 (测试运行 load_save 跳过 RPG, 此处临时关标志验证往返)
	var keep_bag_test := bag_test
	bag_test = false
	load_save()
	bag_test = keep_bag_test
	if money != int(snap["money"]) or bag != snap["bag"] \
			or equip != snap["equip"] or absf(bag_weight() - float(snap["weight"])) > 0.001:
		fails.append("save_roundtrip money=%d/%d bag=%s equip=%s" % [
			money, int(snap["money"]), str(bag), str(equip)])
	if hero_weapon != "katana":
		fails.append("load_weapon_not_katana:" + hero_weapon)
	# 背包触屏滚动: 内容超出可拖到底, 拖动不误触选中, 滚轮可滚, 点选正常
	for id in ITEM_DEFS.keys():
		bag[id] = maxi(int(bag.get(id, 0)), 1)
	open_menu("bag")
	await get_tree().process_frame
	await get_tree().process_frame
	var bag_scroll: ScrollContainer = null
	for sc in touch_scrolls:
		if is_instance_valid(sc) and (sc as ScrollContainer).is_visible_in_tree() \
				and rpg_panel.is_ancestor_of(sc):
			bag_scroll = sc
	if bag_scroll == null:
		fails.append("bag_scroll_missing")
	else:
		var vmax := bag_scroll.get_v_scroll_bar().max_value \
			- bag_scroll.get_v_scroll_bar().page
		if vmax <= 10.0:
			fails.append("bag_scroll_no_overflow vmax=%.0f" % vmax)
		var sel_before := rpg_sel_item
		var center := bag_scroll.get_global_rect().get_center()
		_touch_event(0, center, true)
		for i in range(1, 11):
			_drag_event(0, center + Vector2(0, -i * 40), Vector2(0, -40))
		_touch_event(0, center + Vector2(0, -400), false)
		await get_tree().process_frame
		if bag_scroll.scroll_vertical < 200:
			fails.append("bag_drag_no_scroll v=%d" % bag_scroll.scroll_vertical)
		if rpg_sel_item != sel_before:
			fails.append("bag_drag_misselect")
		# 拖到底
		_touch_event(0, center, true)
		for i in range(1, 21):
			_drag_event(0, center + Vector2(0, -i * 60), Vector2(0, -60))
		_touch_event(0, center + Vector2(0, -1200), false)
		await get_tree().create_timer(0.1).timeout
		if bag_scroll.scroll_vertical < int(vmax) - 2:
			fails.append("bag_drag_not_bottom v=%d vmax=%.0f" % [
				bag_scroll.scroll_vertical, vmax])
		# 滚轮向上
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel.pressed = true
		wheel.position = center
		get_viewport().push_input(wheel, true)
		await get_tree().process_frame
		if bag_scroll.scroll_vertical >= int(vmax) - 2:
			fails.append("bag_wheel_no_scroll")
		# 点选仍正常: 点第一个可见物品按钮
		bag_scroll.scroll_vertical = 0
		await get_tree().process_frame
		var tapped := false
		for node in bag_scroll.find_children("*", "Button", true, false):
			var btn := node as Button
			if btn.is_visible_in_tree() and not btn.disabled:
				var bc := btn.get_global_rect().get_center()
				_touch_event(0, bc, true)
				_touch_event(0, bc, false)
				tapped = true
				break
		await get_tree().process_frame
		if not tapped:
			fails.append("bag_tap_no_button")
	close_menu()
	print("BAG_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
		" money=", money, " weight=%.1f/%.0f" % [bag_weight(), carry_cap()],
		" atk_mult=%.2f def=%.2f" % [equip_atk_mult(), equip_def_total()])
	get_tree().quit()

## P2-5 验收: 角色/技能/日志/队伍页数据与游戏状态一致
func menu_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	init_new_game()
	hero_e["hp"] = 240.0
	hero_e["maxhp"] = 240.0
	hero_e["state"] = "idle"
	hero_e["act"] = {}
	# 受伤后伤势页变化
	var char0 := char_text()
	hurt(hero_e, 30.0, (hero_e["rig"] as Rig).position + Vector3(1, 0, 0))
	var char1 := char_text()
	if char0 == char1 or "210/240" not in char1:
		fails.append("char_not_reflect_hurt")
	var wound_sum := 0.0
	for k in wounds.keys():
		wound_sum += float(wounds[k])
	if wound_sum <= 0.0:
		fails.append("wound_not_recorded")
	# 武器使用后熟练度增长 + 技能页一致 (A轮 0-100连续)
	var foe_m: Dictionary = entities[1]
	var sk0 := skill_of("single")
	for i in range(8):
		gain_weapon_skill("single", GROWTH_HIT, foe_m, "命中")
	if skill_of("single") <= sk0:
		fails.append("prof_not_grown skill=%.2f" % skill_of("single"))
	var sk := skills_text()
	if "单手直刃" not in sk or "熟练" not in sk or "太刀（未获得）" not in sk:
		fails.append("skills_text_mismatch")
	# 日志页任务进度真实 (欧元/击倒)
	money = 150
	kills_total = 2
	var q := quest_text()
	if "€150 / €300" not in q or "2 / 5" not in q:
		fails.append("quest_progress_mismatch")
	# 队伍页只主角 + 真实装备/战术
	var tm := team_text()
	if "YH" not in tm or "廉价直刀" not in tm or stance not in tm:
		fails.append("team_text_mismatch")
	# 面板可开: 背包/角色/技能/日志/队伍
	for page in ["bag", "char", "skills", "quest", "team"]:
		open_menu(page)
		if menu_open_id != page or not rpg_panel.visible:
			fails.append("panel_no_open:" + page)
	close_menu()
	if rpg_panel.visible:
		fails.append("panel_no_close")
	print("MENU_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
		" hp=", int(hero_e["hp"]), " skill_single=%.2f" % skill_of("single"),
		" prof=", PROF_NAMES[hero_prof])
	get_tree().quit()


# 字体缺字自动化检查: 脚本全部字符 ⊆ font_sc.otf cmap, 新增文案缺字自动报


## 重复交易验收: 可重复购买每次查余额扣费, 幂等只限一次性奖励/关系
func trade_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	init_new_game()
	hero_e["state"] = "idle"
	hero_e["act"] = {}
	# €100 连买两卷 €15 绷带 (对话 stall_supply.02) 应剩 €70, 绷带+2
	money = 100
	var band0 := item_count("bandage")
	for i in range(2):
		dlg.start("stall_supply", "npc:supply")
		var ch: Dictionary = {}
		for c in dlg.current_node().get("choices", []):
			if str(c.get("id", "")) == "stall_supply.02":
				ch = c
		var res: Dictionary = dlg.choose(ch)
		if not bool(res.get("ok", false)):
			fails.append("buy_fail_%d %s" % [i, str(res.get("error", ""))])
	if money != 70 or item_count("bandage") != band0 + 2:
		fails.append("buy_twice money=%d band=%d" % [money, item_count("bandage")])
	# 余额不足拒绝: €10 买 €15 不扣费不给货
	money = 10
	var band1 := item_count("bandage")
	dlg.start("stall_supply", "npc:supply")
	var ch2: Dictionary = {}
	for c in dlg.current_node().get("choices", []):
		if str(c.get("id", "")) == "stall_supply.02":
			ch2 = c
	var res2: Dictionary = dlg.choose(ch2)
	if bool(res2.get("ok", false)) or money != 10 or item_count("bandage") != band1:
		fails.append("insufficient_not_rejected money=%d band=%d" % [
			money, item_count("bandage")])
	# 餐饮可重复: meal 每次扣费 (market 饮食选项 money:-12 action:meal)
	money = 100
	var meal_choice: Dictionary = {}
	var meal_node := ""
	for nid in dlg.nodes.keys():
		for c in dlg.nodes[nid].get("choices", []):
			var effs: Array = c.get("effects", [])
			if "action:meal" in effs and "money:-12" in effs:
				meal_choice = c
				meal_node = str(nid)
				break
		if meal_node != "":
			break
	if meal_node == "":
		fails.append("meal_choice_not_found")
	else:
		for i in range(2):
			dlg.start(meal_node, dlg.node_owner(meal_node))
			var r3: Dictionary = dlg.choose(meal_choice)
			if not bool(r3.get("ok", false)):
				fails.append("meal_fail_%d" % i)
		if money != 76:
			fails.append("meal_twice money=%d" % money)
	# 存档重进不能免费买: 存档(已买过/applied已记录)读档后再买仍扣费
	money = 100
	save_game()
	init_new_game()
	money = 1
	var keep := trade_test
	trade_test = false
	load_save()
	trade_test = keep
	if money != 100:
		fails.append("load_money=%d" % money)
	var band2 := item_count("bandage")
	dlg.start("stall_supply", "npc:supply")
	var ch3: Dictionary = {}
	for c in dlg.current_node().get("choices", []):
		if str(c.get("id", "")) == "stall_supply.02":
			ch3 = c
	var res3: Dictionary = dlg.choose(ch3)
	if not bool(res3.get("ok", false)) or money != 85 \
			or item_count("bandage") != band2 + 1:
		fails.append("buy_after_load money=%d band=%d" % [money, item_count("bandage")])
	# 一次性正金奖励仍幂等: 同一 money:+ 选项重复选不重复发
	var bonus_choice: Dictionary = {}
	var bonus_node := ""
	for nid in dlg.nodes.keys():
		for c in dlg.nodes[nid].get("choices", []):
			for e in c.get("effects", []):
				if str(e).begins_with("money:+"):
					bonus_choice = c
					bonus_node = str(nid)
					break
			if bonus_node != "":
				break
		if bonus_node != "":
			break
	if bonus_node != "":
		# 清除该选项已应用/条件干扰: 直接验证 applied 幂等语义
		dlg.applied_choices.erase(str(bonus_choice.get("id", "")))
		bonus_choice = bonus_choice.duplicate(true)
		bonus_choice["conditions"] = []
		bonus_choice["effects"] = ["money:+30", "rel:testnpc:1"]
		money = 0
		medical_debt = 0
		dlg.start(bonus_node, dlg.node_owner(bonus_node))
		dlg.choose(bonus_choice)
		dlg.start(bonus_node, dlg.node_owner(bonus_node))
		dlg.choose(bonus_choice)
		if money != 30 or int(dlg.relationships.get("testnpc", 0)) != 1:
			fails.append("bonus_not_idempotent money=%d rel=%d" % [
				money, int(dlg.relationships.get("testnpc", 0))])
	print("TRADE_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
		" money=", money, " bandage=", item_count("bandage"))
	get_tree().quit()

## A轮 Kenshi式成长验收: 倍率/分别结算/击倒无武器经验/防御韧性封顶/
## 解锁阈值/存档迁移往返/模拟3-5击倒不高手/正常游玩15-25估算
func growth_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	init_new_game()
	hero_e["hp"] = 240.0
	hero_e["maxhp"] = 240.0
	hero_e["state"] = "idle"
	hero_e["act"] = {}
	var claw: Dictionary = entities[1]
	var spear: Dictionary = entities[2]
	# 倍率: 同级1 / 弱敌0.1-0.3 / 强敌1.5-3
	if absf(growth_mult(0.0) - 1.0) > 0.001:
		fails.append("mult_same")
	if growth_mult(-25.0) < 0.1 or growth_mult(-25.0) > 0.3:
		fails.append("mult_weak=%.2f" % growth_mult(-25.0))
	if growth_mult(20.0) < 1.5 or growth_mult(20.0) > 3.0:
		fails.append("mult_strong=%.2f" % growth_mult(20.0))
	if growth_mult(60.0) > 3.0 or growth_mult(-60.0) < 0.1:
		fails.append("mult_clamp")
	# 分别结算: 同一敌人命中<招架<反击 (基础值不同)
	weapon_skill["single"] = 10.0
	var g_hit := gain_weapon_skill("single", GROWTH_HIT, claw, "命中")
	weapon_skill["single"] = 10.0
	var g_parry := gain_weapon_skill("single", GROWTH_PARRY, claw, "招架")
	weapon_skill["single"] = 10.0
	var g_ctr := gain_weapon_skill("single", GROWTH_COUNTER, claw, "反击")
	if not (g_hit < g_parry and g_parry < g_ctr):
		fails.append("settle_order %.3f/%.3f/%.3f" % [g_hit, g_parry, g_ctr])
	for e3 in events:
		if str(e3.get("base", "")).begins_with("成长："):
			fails.append("growth_spam_event=" + str(e3["base"]))
			break
	# 强敌收益 > 弱敌 (同熟练度)
	enemy_prof = 0
	weapon_skill["single"] = 10.0
	var g_weak := gain_weapon_skill("single", GROWTH_HIT, claw, "命中")
	enemy_prof = 2
	weapon_skill["single"] = 10.0
	var g_strong := gain_weapon_skill("single", GROWTH_HIT, spear, "命中")
	enemy_prof = 1
	if g_strong <= g_weak * 2.0:
		fails.append("strong_not_better %.3f vs %.3f" % [g_strong, g_weak])
	# 高等级递减
	weapon_skill["single"] = 80.0
	var g_high := gain_weapon_skill("single", GROWTH_HIT, spear, "命中")
	weapon_skill["single"] = 5.0
	var g_low := gain_weapon_skill("single", GROWTH_HIT, spear, "命中")
	if g_high >= g_low:
		fails.append("no_decay %.3f vs %.3f" % [g_high, g_low])
	# 击倒无额外武器经验 (只等级经验)
	init_new_game()
	weapon_skill["single"] = 10.0
	var sk_before := skill_of("single")
	var lv_exp_before := hero_exp
	claw["hp"] = 1.0
	claw["dead"] = false
	kill_entity(claw, (hero_e["rig"] as Rig).position, hero_e, {"name": "直刺"})
	if absf(skill_of("single") - sk_before) > 0.0001:
		fails.append("kill_gave_weapon_skill")
	if hero_exp == lv_exp_before and hero_level == 1:
		fails.append("kill_no_level_exp")
	claw["dead"] = false
	claw["hp"] = claw["maxhp"]
	claw["state"] = "idle"
	# 防御/韧性封顶防刷: 同场反复招架/受击总增益<=上限
	init_new_game()
	claw.erase("growth_def_gain"); claw.erase("growth_def_n")
	claw.erase("growth_tough_gain"); claw.erase("growth_hits_taken")
	for i in range(60):
		gain_defense(claw, "招架")
		gain_toughness(claw, 25.0)
	if defense_skill > GROWTH_DEF_CAP + 0.001:
		fails.append("def_cap=%.2f" % defense_skill)
	if toughness_skill > GROWTH_TOUGH_CAP + 0.001:
		fails.append("tough_cap=%.2f" % toughness_skill)
	if defense_skill <= 0.0 or toughness_skill <= 0.0:
		fails.append("def_tough_no_growth")
	# 防御/韧性真实生效
	var def0 := equip_def_total()
	defense_skill = 50.0
	if equip_def_total() <= def0 + 0.03:
		fails.append("defense_not_effective")
	var bleed0 := equip_bleed_resist()
	toughness_skill = 50.0
	if equip_bleed_resist() <= bleed0 + 0.05:
		fails.append("toughness_not_effective")
	# 战败成长+冷却
	init_new_game()
	game_t = 1000.0
	gain_defeat_growth()
	var d1 := defense_skill
	var t1 := toughness_skill
	gain_defeat_growth() # 冷却内不重复
	if d1 <= 0.0 or t1 <= 0.0 or defense_skill != d1:
		fails.append("defeat_growth d=%.2f t=%.2f" % [d1, t1])
	# 解锁阈值: 0级只有基础招, 25级开放中段, 55级全开(太刀)
	weapon_skill["katana"] = 0.0
	hero_weapon = "katana"
	var names0: Array = []
	for mv in hero_moves(): names0.append(mv["name"])
	weapon_skill["katana"] = 25.0
	var names25: Array = []
	for mv in hero_moves(): names25.append(mv["name"])
	weapon_skill["katana"] = 55.0
	var names55: Array = []
	for mv in hero_moves(): names55.append(mv["name"])
	if "切落" in names0 or "胴" in names0 or "面" not in names0:
		fails.append("unlock_low %s" % str(names0))
	if "胴" not in names25 or "切落" in names25:
		fails.append("unlock_mid %s" % str(names25))
	if names55.size() != 6:
		fails.append("unlock_full %s" % str(names55))
	hero_weapon = "single"
	# 模拟: 每场9命中+2招架+1反击, claw/spear交替, 同级档敌人
	var sim := 0.0
	var sim_log: Array = []
	var kills_to := {}
	for fight in range(1, 61):
		var foe: Dictionary = claw if fight % 2 == 1 else spear
		for i in range(9):
			sim += GROWTH_HIT * growth_mult(enemy_power(foe) - sim) * growth_decay(sim)
		for i in range(2):
			sim += GROWTH_PARRY * growth_mult(enemy_power(foe) - sim) * growth_decay(sim)
		sim += GROWTH_COUNTER * growth_mult(enemy_power(foe) - sim) * growth_decay(sim)
		sim = minf(sim, 100.0)
		if fight in [3, 5, 10, 15, 20, 30, 40]:
			sim_log.append("%d场=%.1f" % [fight, sim])
		for target in [15.0, 20.0, 25.0]:
			if sim >= target and not kills_to.has(target):
				kills_to[target] = fight
	var sim5 := 0.0
	for fight in range(1, 6):
		var foe2: Dictionary = claw if fight % 2 == 1 else spear
		for i in range(9):
			sim5 += GROWTH_HIT * growth_mult(enemy_power(foe2) - sim5) * growth_decay(sim5)
		for i in range(2):
			sim5 += GROWTH_PARRY * growth_mult(enemy_power(foe2) - sim5) * growth_decay(sim5)
		sim5 += GROWTH_COUNTER * growth_mult(enemy_power(foe2) - sim5) * growth_decay(sim5)
	if sim5 >= 15.0:
		fails.append("sim5_too_fast=%.1f" % sim5)
	# 存档迁移: 旧命中25 -> 35; 往返一致
	if absf(migrate_skill_from_hits(25) - 35.0) > 0.001 \
			or absf(migrate_skill_from_hits(8) - 15.0) > 0.001 \
			or migrate_skill_from_hits(3) >= 15.0:
		fails.append("migrate_wrong")
	init_new_game()
	weapon_skill = {"single": 18.4, "katana": 7.2}
	defense_skill = 12.6
	toughness_skill = 9.8
	save_game()
	init_new_game()
	var keep := growth_test
	growth_test = false
	load_save()
	growth_test = keep
	if absf(skill_of("single") - 18.4) > 0.01 or absf(defense_skill - 12.6) > 0.01 \
			or absf(toughness_skill - 9.8) > 0.01:
		fails.append("save_roundtrip skill=%.1f def=%.1f tough=%.1f" % [
			skill_of("single"), defense_skill, toughness_skill])
	# 50-100大师收益实测: 50=0 / 75=+3.75%攻+1.5招架+1.0减伤 / 100=+7.5/+3.0/+2.0
	init_new_game()
	hero_weapon = "single"
	weapon_skill["single"] = 50.0
	var mb50 := mastery_bonus("single")
	var atk50 := equip_atk_mult()
	var def50 := equip_def_total()
	weapon_skill["single"] = 75.0
	var mb75 := mastery_bonus("single")
	weapon_skill["single"] = 100.0
	var mb100 := mastery_bonus("single")
	if float(mb50["atk"]) != 0.0 or absf(float(mb75["atk"]) - 0.0375) > 0.0001 \
			or absf(float(mb75["parry"]) - 0.015) > 0.0001 \
			or absf(float(mb100["atk"]) - 0.075) > 0.0001 \
			or absf(float(mb100["parry"]) - 0.03) > 0.0001 \
			or absf(float(mb100["def"]) - 0.02) > 0.0001:
		fails.append("mastery_values %s %s" % [str(mb75), str(mb100)])
	if absf(equip_atk_mult() / atk50 - 1.075) > 0.001 \
			or absf(equip_def_total() - def50 - 0.02) > 0.001:
		fails.append("mastery_not_applied atk=%.3f def=%.3f" % [equip_atk_mult(), equip_def_total()])
	if not skills_text().contains("攻击+7.50%"):
		fails.append("mastery_not_in_skills_text")
	# 战败冷却 + 单场成长记录存档往返: 重进不重置封顶/冷却
	init_new_game()
	game_t = 2000.0
	gain_defeat_growth()
	claw.erase("growth_def_gain"); claw.erase("growth_def_n")
	claw.erase("growth_tough_gain"); claw.erase("growth_hits_taken")
	claw.erase("growth_weapon_gain")
	weapon_skill["single"] = 10.0
	gain_defense(claw, "招架")
	gain_toughness(claw, 25.0)
	gain_weapon_skill("single", GROWTH_HIT, claw, "命中")
	var rec_def := float(claw["growth_def_gain"])
	var rec_tough := float(claw["growth_tough_gain"])
	var rec_weapon := float(claw["growth_weapon_gain"]["single"])
	save_game()
	var def_snap := defense_skill
	last_defeat_growth_t = -9999.0
	claw["growth_def_gain"] = 0.0
	claw["growth_tough_gain"] = 0.0
	claw["growth_weapon_gain"] = {}
	growth_test = false
	load_save()
	growth_test = keep
	if absf(last_defeat_growth_t - 2000.0) > 0.01:
		fails.append("defeat_cooldown_not_saved t=%.0f" % last_defeat_growth_t)
	gain_defeat_growth() # game_t=2000 冷却内, 不应再涨
	if absf(defense_skill - def_snap) > 0.001:
		fails.append("defeat_cooldown_reset_on_load")
	if absf(float(claw.get("growth_def_gain", 0.0)) - rec_def) > 0.0001 \
			or absf(float(claw.get("growth_tough_gain", 0.0)) - rec_tough) > 0.0001 \
			or absf(float((claw.get("growth_weapon_gain", {}) as Dictionary).get("single", 0.0)) - rec_weapon) > 0.0001:
		fails.append("engagement_records_not_saved")
	print("GROWTH_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
		" mult weak=%.2f same=%.2f strong=%.2f" % [
			growth_mult(-25.0), growth_mult(0.0), growth_mult(20.0)],
		" settle hit=%.3f parry=%.3f counter=%.3f" % [g_hit, g_parry, g_ctr],
		" sim ", " ".join(sim_log),
		" fights_to_15/20/25=", kills_to.get(15.0, -1), "/",
		kills_to.get(20.0, -1), "/", kills_to.get(25.0, -1),
		" sim5=%.1f" % sim5)
	get_tree().quit()

## P2收尾验收: 战败/治疗/存档重进三完整流程
func survival_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	init_new_game()
	hero_e["maxhp"] = 240.0
	hero_e["state"] = "idle"
	hero_e["act"] = {}
	# A1 出血致命: 3血出血约2秒内倒地
	hero_e["hp"] = 3.0
	hero_e["bleed"] = true
	hero_e["dead"] = false
	for i in range(80):
		update_entity(hero_e, 0.05)
		if hero_e["dead"]:
			break
	if not hero_e["dead"]:
		fails.append("bleed_not_lethal hp=%.1f" % float(hero_e["hp"]))
	# A2 战败结算(钱够): 费用=45+伤势x0.3+出血10, 恢复50%生命/伤势减半
	init_new_game()
	hero_e["maxhp"] = 240.0
	wounds = {"head": 0.0, "torso": 100.0, "arm": 0.0, "leg": 0.0}
	hero_e["bleed"] = true
	money = 500
	medical_debt = 0
	var fee_expect := rescue_fee() # 45+30+10=85
	hero_e["dead"] = true
	respawn_hero()
	if fee_expect != 85 or money != 500 - 85 or medical_debt != 0:
		fails.append("rescue_pay fee=%d money=%d debt=%d" % [fee_expect, money, medical_debt])
	if absf(float(hero_e["hp"]) - 120.0) > 0.1 or hero_e["bleed"] or absf(float(wounds["torso"]) - 50.0) > 0.1:
		fails.append("rescue_state hp=%.0f bleed=%s torso=%.0f" % [hero_e["hp"], str(hero_e["bleed"]), wounds["torso"]])
	if (hero_e["rig"] as Rig).position.distance_to(Vector3(6.8, 0, -2.6)) > 0.1:
		fails.append("rescue_not_clinic")
	# A3 战败结算(钱不够): 欠费成债务, 治疗不阻止; 收入一半抵扣
	money = 10
	medical_debt = 0
	wounds = {"head": 0.0, "torso": 0.0, "arm": 0.0, "leg": 0.0}
	hero_e["bleed"] = false
	hero_e["dead"] = true
	respawn_hero() # fee=45, 实付10, 欠35
	if money != 0 or medical_debt != 35 or float(hero_e["hp"]) != 120.0:
		fails.append("rescue_debt money=%d debt=%d hp=%.0f" % [money, medical_debt, hero_e["hp"]])
	add_money(40) # 一半20抵债, 入账20
	if medical_debt != 15 or money != 20:
		fails.append("debt_garnish money=%d debt=%d" % [money, medical_debt])
	# B 诊所治疗: 出血+伤势, 菜单预览费用, 付费止血/回血/修复, 赊账
	hero_e["hp"] = 86.0
	hero_e["bleed"] = true
	wounds = {"head": 20.0, "torso": 55.0, "arm": 40.0, "leg": 30.0}
	money = 200
	medical_debt = 0
	open_shop("clinic")
	var labels_ok := false
	for row in shop_rows:
		if row["item"] == "clinic_full" and "全面治疗 €" in str(row["label"]) and "止血" in str(row["label"]):
			labels_ok = true
	if not labels_ok:
		fails.append("clinic_preview_missing")
	for i in range(shop_rows.size()):
		if shop_rows[i]["item"] == "clinic_stop":
			shop_action(i)
			break
	if hero_e["bleed"] or money != 182:
		fails.append("clinic_stop bleed=%s money=%d" % [str(hero_e["bleed"]), money])
	for i in range(shop_rows.size()):
		if shop_rows[i]["item"] == "clinic_heal":
			shop_action(i)
			break
	if absf(float(hero_e["hp"]) - 186.0) > 0.1 or money != 152:
		fails.append("clinic_heal hp=%.0f money=%d" % [hero_e["hp"], money])
	for i in range(shop_rows.size()):
		if shop_rows[i]["item"] == "clinic_wounds":
			shop_action(i)
			break
	var wsum := 0.0
	for k in wounds.keys(): wsum += float(wounds[k])
	if absf(wsum - 0.0) > 0.1 or money != 112: # 各部位-60: 20/55/40/30 全清
		fails.append("clinic_wounds wsum=%.0f money=%d" % [wsum, money])
	# 赊账全面治疗: 钱不足仍治, 差额进债务
	hero_e["hp"] = 50.0
	hero_e["bleed"] = true
	money = 5
	medical_debt = 0
	open_shop("clinic")
	var full_cost := clinic_full_cost()
	for i in range(shop_rows.size()):
		if shop_rows[i]["item"] == "clinic_full":
			shop_action(i)
			break
	if float(hero_e["hp"]) != 240.0 or hero_e["bleed"] or money != 0 or medical_debt != full_cost - 5:
		fails.append("clinic_credit hp=%.0f money=%d debt=%d cost=%d" % [hero_e["hp"], money, medical_debt, full_cost])
	close_shop()
	# 旅馆区别: 休息不止血
	hero_e["hp"] = 100.0
	hero_e["bleed"] = true
	fatigue = 20.0
	money = 100
	open_shop("hotel")
	for i in range(shop_rows.size()):
		if shop_rows[i]["item"] == "rest":
			shop_action(i)
			break
	if not hero_e["bleed"] or fatigue != 100.0:
		fails.append("hotel_not_distinct bleed=%s fatigue=%.0f" % [str(hero_e["bleed"]), fatigue])
	close_shop()
	# C 存档重进: 战斗中坐标/时间/过热/出血/仇恨恢复, 不回满不脱战
	init_new_game()
	hero_e["maxhp"] = 240.0
	hero_e["hp"] = 97.0
	hero_e["bleed"] = true
	hero_e["dead"] = false
	(hero_e["rig"] as Rig).position = Vector3(-12.0, 0, 8.0)
	game_t = 754.0
	cyber_heat = 66.0
	medical_debt = 44
	money = 123
	wounds = {"head": 10.0, "torso": 30.0, "arm": 20.0, "leg": 15.0}
	var foe: Dictionary = entities[1]
	foe["dead"] = false
	foe["parked"] = false
	foe["hp"] = 111.0
	foe["aggro"] = true
	(foe["rig"] as Rig).position = Vector3(-10.5, 0, 8.5)
	save_game()
	# 模拟重进: 状态全重置后读档
	init_new_game()
	hero_e["hp"] = 240.0
	hero_e["bleed"] = false
	(hero_e["rig"] as Rig).position = Vector3(6.8, 0, -2.6)
	game_t = 0.0
	cyber_heat = 0.0
	medical_debt = 0
	foe["aggro"] = false
	foe["hp"] = foe["maxhp"]
	(foe["rig"] as Rig).position = Vector3(16.0, 0, 13.0)
	var keep := survival_test
	survival_test = false
	load_save()
	survival_test = keep
	var rp: Vector3 = (hero_e["rig"] as Rig).position
	if rp.distance_to(Vector3(-12.0, 0, 8.0)) > 0.1 or absf(game_t - 754.0) > 0.1 \
			or absf(cyber_heat - 66.0) > 0.1 or absf(float(hero_e["hp"]) - 97.0) > 0.1 \
			or not hero_e["bleed"] or medical_debt != 44 or money != 123:
		fails.append("load_state pos=%s t=%.0f heat=%.0f hp=%.0f bleed=%s debt=%d money=%d" % [
			str(rp), game_t, cyber_heat, hero_e["hp"], str(hero_e["bleed"]), medical_debt, money])
	if not foe["aggro"] or absf(float(foe["hp"]) - 111.0) > 0.1 \
			or (foe["rig"] as Rig).position.distance_to(Vector3(-10.5, 0, 8.5)) > 0.1:
		fails.append("load_aggro_lost aggro=%s foe_hp=%.0f foe_pos=%s" % [
			str(foe["aggro"]), foe["hp"], str((foe["rig"] as Rig).position)])
	print("SURVIVAL_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
		" fee=", fee_expect, " debt=", medical_debt, " hp=", int(hero_e["hp"]))
	get_tree().quit()

func font_audit() -> void:
	var missing: Array = []
	var checked := {}
	var font_paths := ["res://scripts/main.gd", "res://scripts/lowpoly_actor.gd",
			"res://scripts/protagonist_test.gd", "res://scripts/dialogue_manager.gd",
			"res://main.tscn", "res://project.godot",
			"res://narrative/chapter_01/manifest.json"]
	for fn in ["01_clinic", "02_market", "03_shops", "04_hotel", "05_bar",
			"06_factions", "07_exploration", "08_street_events", "09_resolution"]:
		font_paths.append("res://narrative/chapter_01/dialogue/" + fn + ".json")
	for path in font_paths:
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			missing.append("unreadable:" + path)
			continue
		var text := f.get_as_text()
		for i in text.length():
			var code := text.unicode_at(i)
			if code < 32 or checked.has(code):
				continue
			checked[code] = true
			if not font.has_char(code):
				missing.append(String.chr(code) + "(U+%04X)" % code)
	print("FONT_TEST ", "PASS" if missing.is_empty() else "FAIL missing=" + ",".join(missing),
		" checked=", checked.size(), " euro=", font.has_char(0x20AC))
	get_tree().quit()

# ---------- P2-1 正式 HUD (只动 UI: 战斗/数值/地图不动) ----------
# 左上 地区/时间/血量/体力(待开发)/异常; 右上 货币+地图预留;
# 右列 背包/角色/日志/队伍/设置入口; 底部 当前装备+进攻/防反/死守/包扎小图标。
# 调试(熟练度/3对3/倍速/六武器/回正)全进开发模式(F9 或设置开关), 默认不显示。

var dev_mode := false
var dev_panel: Panel
var menu_panel: Panel
var menu_title: Label
var menu_body: Label
var menu_settings_box: VBoxContainer
var menu_open_id := ""
var hud_time: Label
var hud_hp_num: Label
var hud_stamina: ColorRect
var hud_stamina_num: Label
var hud_abnormal: Label
var hud_equip: Label
var hud_bandage_lab: Label
var pause_btn: Button
var dev_btn: Button
var entry_btns := {}
var log_history: Array = []

func _hud_style(bg: Color, border: Color, radius := 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	return sb

## 小型图标按钮: 大字形 + 小字标签, 黑灰半透明底+低调青边。点击由 GUI 消费, 不穿透地图。
func _icon_btn(parent: Control, glyph: String, label: String, rect: Rect2,
		anchor := Vector2.ZERO, glyph_px := 22) -> Button:
	var b := Button.new()
	b.anchor_left = anchor.x; b.anchor_right = anchor.x
	b.anchor_top = anchor.y; b.anchor_bottom = anchor.y
	b.position = rect.position
	b.size = rect.size
	b.focus_mode = Control.FOCUS_NONE
	var normal := _hud_style(Color(0.04, 0.05, 0.07, 0.66), Color(0.35, 0.85, 0.85, 0.30))
	var hover := _hud_style(Color(0.08, 0.13, 0.15, 0.82), Color(0.45, 0.95, 0.90, 0.55))
	var pressed := _hud_style(Color(0.10, 0.26, 0.26, 0.90), Color(0.45, 0.95, 0.90, 0.80))
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", _hud_style(Color(0.04, 0.05, 0.07, 0.45), Color(0.35, 0.85, 0.85, 0.15)))
	parent.add_child(b)
	var g := Label.new()
	g.text = glyph
	g.add_theme_font_override("font", font)
	g.add_theme_font_size_override("font_size", glyph_px)
	g.add_theme_color_override("font_color", Color(0.92, 0.97, 0.97))
	g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.set_anchors_preset(Control.PRESET_TOP_WIDE)
	g.offset_top = 3
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(g)
	var l := Label.new()
	l.text = label
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color(0.72, 0.80, 0.84))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_top = -19
	l.offset_bottom = -2
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	b.set_meta("glyph_lab", g)
	b.set_meta("name_lab", l)
	return b

## 平面图标 (Hao: 右侧菜单用平面图标代替文字): 单色+青色点缀自绘,
## 背包/立方体头角色/书/双立方体头队伍/齿轮/折叠地图。32x32 设计坐标缩放。
class HudIcon:
	extends Control
	var kind := "bag"
	const INK := Color(0.93, 0.97, 0.97) # 主形: 近白
	const DIM := Color(0.62, 0.72, 0.76) # 后景/次形: 灰青
	const CY := Color(0.37, 0.91, 0.86) # 点缀: 低调青
	const DARK := Color(0.10, 0.16, 0.19) # 切线/镂空: 深灰青
	func _init(k: String) -> void:
		kind = k
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _rr(r: Rect2, c: Color, rad: float) -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = c
		sb.set_corner_radius_all(int(rad))
		draw_style_box(sb, r)
	func _cube_head(cx: float, top: float, w: float, face: Color) -> void:
		# 立方体头: 正面 + 顶面 + 右侧面 (三档明暗)
		var h := w * 0.92
		var dx := w * 0.30
		var dy := w * 0.24
		var x0 := cx - w * 0.5
		draw_colored_polygon(PackedVector2Array([Vector2(x0, top), Vector2(x0 + dx, top - dy),
			Vector2(x0 + w + dx, top - dy), Vector2(x0 + w, top)]), face.lightened(0.35))
		draw_colored_polygon(PackedVector2Array([Vector2(x0 + w, top), Vector2(x0 + w + dx, top - dy),
			Vector2(x0 + w + dx, top - dy + h), Vector2(x0 + w, top + h)]), face.darkened(0.38))
		draw_rect(Rect2(x0, top, w, h), face)
	func _figure(cx: float, top: float, w: float, face: Color, body: Color) -> void:
		_cube_head(cx, top, w, face)
		var by := top + w * 0.92 + w * 0.20 # 脖子留缝
		var bw := w * 1.95
		# 宽肩躯干: 肩线平直微斜, 两侧近垂直收至腰, 圆角肩
		var sb := StyleBoxFlat.new()
		sb.bg_color = body
		sb.corner_radius_top_left = int(w * 0.42)
		sb.corner_radius_top_right = int(w * 0.42)
		sb.corner_radius_bottom_left = int(w * 0.16)
		sb.corner_radius_bottom_right = int(w * 0.16)
		draw_style_box(sb, Rect2(cx - bw * 0.5, by, bw, w * 1.02))
	func _katana(tip: Vector2, guard: Vector2, handle_end: Vector2) -> void:
		# 太刀: 斜刀身(微弯上翘刀尖)+青色刃口+圆形护手+柄缠线
		var dir := (tip - guard).normalized()
		var nor := Vector2(-dir.y, dir.x)
		var mid := guard.lerp(tip, 0.55) + nor * 1.1 # 刀身微弯
		draw_colored_polygon(PackedVector2Array([
			guard + nor * 2.5, mid + nor * 2.1, tip, mid - nor * 1.7, guard - nor * 2.5]), INK)
		draw_polyline(PackedVector2Array([guard - nor * 2.3, mid - nor * 1.5, tip]), CY, 1.3)
		draw_line(guard, handle_end, DIM.darkened(0.28), 4.4) # 柄
		for i in range(3):
			var hp := guard.lerp(handle_end, 0.30 + i * 0.24)
			draw_line(hp - nor * 2.2, hp + nor * 2.2, INK, 1.1) # 柄缠线
		draw_circle(guard, 3.1, CY.darkened(0.30)) # 护手
		draw_circle(guard, 1.35, DARK)
	func _shield(cx: float, top: float, w: float, h: float) -> void:
		# 盾牌: 平顶弧边收至底尖 + 内盾 + 中央凸饰
		var pts := PackedVector2Array()
		pts.append(Vector2(cx - w * 0.5, top))
		pts.append(Vector2(cx + w * 0.5, top))
		for i in range(1, 7):
			var k := float(i) / 6.0
			pts.append(Vector2(cx + w * 0.5 * cos(k * PI * 0.52), top + h * (0.18 + 0.82 * k)))
		for i in range(5, -1, -1):
			var k2 := float(i) / 6.0
			pts.append(Vector2(cx - w * 0.5 * cos(k2 * PI * 0.52), top + h * (0.18 + 0.82 * k2)))
		draw_colored_polygon(pts, INK)
		var inner := PackedVector2Array()
		for pt in pts:
			inner.append(Vector2(cx, top + h * 0.46).lerp(pt, 0.74))
		draw_colored_polygon(inner, CY.darkened(0.28))
		draw_line(Vector2(cx, top + 2.2), Vector2(cx, top + h - 4.2), INK, 1.6) # 中脊
		draw_circle(Vector2(cx, top + h * 0.40), w * 0.13, INK) # 凸饰
		draw_circle(Vector2(cx, top + h * 0.40), w * 0.06, DARK)
	func _draw() -> void:
		var s := size.x / 32.0
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))
		match kind:
			"bag": # 背包: 顶环+双肩带+包身+翻盖+搭扣+前袋
				draw_arc(Vector2(16, 7.6), 3.4, PI, TAU, 20, DIM, 2.4)
				_rr(Rect2(6.8, 8.2, 18.4, 19.6), INK, 5.0)
				draw_line(Vector2(10.2, 9.6), Vector2(10.2, 26.4), DIM, 2.2) # 肩带竖线
				draw_line(Vector2(21.8, 9.6), Vector2(21.8, 26.4), DIM, 2.2)
				draw_colored_polygon(PackedVector2Array([Vector2(6.8, 11), Vector2(25.2, 11),
					Vector2(25.2, 15.8), Vector2(16, 19.2), Vector2(6.8, 15.8)]), CY.darkened(0.18))
				_rr(Rect2(13.7, 16.6, 4.6, 4.4), DARK, 1.2)
				draw_circle(Vector2(16, 18.8), 1.1, CY)
				_rr(Rect2(10.6, 22.2, 10.8, 4.2), DIM.lightened(0.10), 1.8) # 前袋
				draw_line(Vector2(10.6, 23.6), Vector2(21.4, 23.6), DARK, 1.2)
			"char": # 角色: 立方体头 + 身体
				_figure(15.2, 5.2, 10.5, INK, CY.darkened(0.22))
			"team": # 队伍: 两个立方体头和身体, 前后错开
				_figure(10.6, 7.6, 8.2, DIM, DIM.darkened(0.25))
				_figure(20.6, 5.4, 9.6, INK, CY.darkened(0.22))
			"log": # 日志: 一本书 (封面+书页+页线+书签)
				_rr(Rect2(6.0, 4.5, 18.5, 23), CY.darkened(0.30), 2.0)
				_rr(Rect2(10.0, 6.5, 14.5, 19), INK, 1.2)
				for i in range(4):
					var y := 10.5 + i * 3.6
					draw_line(Vector2(12.2, y), Vector2(21.8 - (2.6 if i == 3 else 0.0), y), DIM, 1.7)
				draw_colored_polygon(PackedVector2Array([Vector2(19.6, 4.5), Vector2(22.6, 4.5),
					Vector2(22.6, 11.5), Vector2(21.1, 9.8), Vector2(19.6, 11.5)]), Color(0.95, 0.55, 0.45))
				draw_line(Vector2(8.6, 6), Vector2(8.6, 26), DARK, 1.6)
			"settings": # 设置: 齿轮 (8齿+轮圈+轴孔)
				var c := Vector2(16, 16)
				for i in range(8):
					var a := TAU * float(i) / 8.0 + PI / 8.0
					var dir := Vector2(cos(a), sin(a))
					var nor := Vector2(-dir.y, dir.x)
					var p0 := c + dir * 8.6
					var p1 := c + dir * 13.4
					draw_colored_polygon(PackedVector2Array([
						p0 - nor * 2.5, p0 + nor * 2.5, p1 + nor * 1.9, p1 - nor * 1.9]), INK)
				draw_circle(c, 10.2, INK)
				draw_circle(c, 6.4, CY.darkened(0.25))
				draw_circle(c, 3.4, DARK)
			"map": # 地图预留: 折叠地图+路线+定位点
				draw_colored_polygon(PackedVector2Array([Vector2(4, 8), Vector2(12, 5.5),
					Vector2(12, 24), Vector2(4, 26.5)]), DIM)
				draw_colored_polygon(PackedVector2Array([Vector2(12, 5.5), Vector2(20, 8),
					Vector2(20, 26.5), Vector2(12, 24)]), INK)
				draw_colored_polygon(PackedVector2Array([Vector2(20, 8), Vector2(28, 5.5),
					Vector2(28, 24), Vector2(20, 26.5)]), DIM.lightened(0.12))
				draw_polyline(PackedVector2Array([Vector2(6.5, 21), Vector2(11, 15.5),
					Vector2(16, 18), Vector2(21.5, 11.5)]), CY.darkened(0.15), 2.0)
				draw_circle(Vector2(23.2, 10.2), 2.7, Color(0.95, 0.55, 0.45))
				draw_circle(Vector2(23.2, 10.2), 1.15, INK)
			"atk": # 进攻: 一把太刀斜劈 + 青色刀光弧
				draw_arc(Vector2(15, 17), 13.6, -1.15, 0.35, 24, Color(0.37, 0.91, 0.86, 0.32), 1.8)
				_katana(Vector2(27.5, 3.8), Vector2(11.5, 19.5), Vector2(4.8, 26.2))
			"parry": # 防反: 盾与刀左右分开并排 (左盾右刀, 中间留隙不重叠)
				_shield(8.8, 6.0, 13.0, 20.0)
				_katana(Vector2(27.2, 2.6), Vector2(23.2, 18.0), Vector2(21.2, 27.2))
			"guard": # 死守: 一面盾牌
				_shield(16.0, 3.8, 21.0, 25.0)
			"bandage": # 包扎: 交叉绷带贴 (双条+中央敷垫+透气孔)
				for ang in [-0.62, 0.62]:
					draw_set_transform(Vector2(16, 16) * s, ang, Vector2(s, s))
					_rr(Rect2(-13.5, -4.6, 27, 9.2), INK if ang < 0.0 else DIM.lightened(0.16), 4.4)
					for dx in [-10.5, -7.0, 7.0, 10.5]:
						draw_circle(Vector2(dx, 0), 1.05, DARK)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))
				_rr(Rect2(11.2, 11.2, 9.6, 9.6), CY.darkened(0.16), 2.2) # 中央敷垫
				_rr(Rect2(13.4, 13.4, 5.2, 5.2), INK, 1.4)

## 平面图标按钮: 纯图标无常驻文字, 名称放悬停提示; 底/边与 _icon_btn 一致。
## sub_label 非空时在图标下方留极小字 (仅地图预留的「待开发」标识)。
func _flat_icon_btn(parent: Control, kind: String, tip: String, rect: Rect2,
		anchor := Vector2.ZERO, sub_label := "") -> Button:
	var b := Button.new()
	b.anchor_left = anchor.x; b.anchor_right = anchor.x
	b.anchor_top = anchor.y; b.anchor_bottom = anchor.y
	b.position = rect.position
	b.size = rect.size
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.add_theme_stylebox_override("normal", _hud_style(Color(0.04, 0.05, 0.07, 0.66), Color(0.35, 0.85, 0.85, 0.30)))
	b.add_theme_stylebox_override("hover", _hud_style(Color(0.08, 0.13, 0.15, 0.82), Color(0.45, 0.95, 0.90, 0.55)))
	b.add_theme_stylebox_override("pressed", _hud_style(Color(0.10, 0.26, 0.26, 0.90), Color(0.45, 0.95, 0.90, 0.80)))
	b.add_theme_stylebox_override("disabled", _hud_style(Color(0.04, 0.05, 0.07, 0.45), Color(0.35, 0.85, 0.85, 0.15)))
	parent.add_child(b)
	var icon := HudIcon.new(kind)
	var isz := minf(rect.size.x, rect.size.y) - (26.0 if sub_label != "" else 10.0)
	icon.position = Vector2((rect.size.x - isz) * 0.5,
		(rect.size.y - isz - (16.0 if sub_label != "" else 0.0)) * 0.5)
	icon.size = Vector2(isz, isz)
	b.add_child(icon)
	b.set_meta("hud_icon", icon)
	if sub_label != "":
		var l := Label.new()
		l.text = sub_label
		l.add_theme_font_override("font", font)
		l.add_theme_font_size_override("font_size", 12)
		l.add_theme_color_override("font_color", Color(0.72, 0.80, 0.84))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		l.offset_top = -19
		l.offset_bottom = -2
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(l)
	return b

## 设置/开发面板内的整行文字按钮
func _row_btn(parent: Control, text: String, rect: Rect2, anchor := Vector2.ZERO) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_color_override("font_color", Color(0.92, 0.97, 0.97))
	b.anchor_left = anchor.x; b.anchor_right = anchor.x
	b.anchor_top = anchor.y; b.anchor_bottom = anchor.y
	b.position = rect.position
	b.size = rect.size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _hud_style(Color(0.05, 0.07, 0.09, 0.80), Color(0.35, 0.85, 0.85, 0.32)))
	b.add_theme_stylebox_override("hover", _hud_style(Color(0.08, 0.13, 0.15, 0.88), Color(0.45, 0.95, 0.90, 0.55)))
	b.add_theme_stylebox_override("pressed", _hud_style(Color(0.10, 0.26, 0.26, 0.90), Color(0.45, 0.95, 0.90, 0.80)))
	parent.add_child(b)
	return b

func set_dev_mode(on: bool) -> void:
	dev_mode = on
	if dev_panel:
		dev_panel.visible = on
	if dev_btn:
		dev_btn.text = "开发模式：" + ("开（F9 关闭）" if on else "关（F9 开启）")
	refresh_hud()

func open_menu(id: String) -> void:
	if id in ["bag", "char", "skills", "quest", "team"]:
		open_rpg_page(id) # P2-4/P2-5 真实面板
		return
	menu_open_id = id
	if rpg_panel: rpg_panel.visible = false
	if id == "map": # P2-2 全图面板 (再点击关闭, 不瞬移)
		menu_panel.visible = false
		if event_panel: event_panel.visible = false
		fullmap_panel.visible = true
		refresh_map_data(fullmap_view)
		refresh_hud()
		return
	if id == "log": # P2-3 事件历史与左下事件栏同一数据
		menu_panel.visible = false
		if fullmap_panel: fullmap_panel.visible = false
		event_panel.visible = true
		rebuild_event_list()
		refresh_hud()
		return
	if fullmap_panel: fullmap_panel.visible = false
	if event_panel: event_panel.visible = false
	menu_panel.visible = true
	menu_settings_box.visible = id == "settings"
	match id:
		"bag":
			menu_title.text = "背包"
			menu_body.text = "绷带 ×%d\n零件 ×%d\n欧元 €%d\n\n完整背包（装备穿戴/物品使用）待开发。\n当前武器切换在开发模式（F9）中。" % [bandages, parts, money]
		"char":
			menu_title.text = "角色"
			menu_body.text = "当前装备：%s\n打法：%s\n血量：%d / %d%s\n\n属性/成长/义体面板待开发。" % [
				WEAPON_STATS[hero_weapon]["name"], stance,
				int(hero_e["hp"]), int(hero_e["maxhp"]),
				"\n异常：出血" if hero_e["bleed"] else ""]
		"log":
			menu_title.text = "日志" # 已改走事件历史面板, 此分支不达
		"team":
			menu_title.text = "队伍"
			menu_body.text = "暂无队友。\n队伍系统待开发。\n（3对3 仅为开发模式测试编成）"
		"map":
			menu_title.text = "地图" # 已改走全图面板, 此分支不达
		"settings":
			menu_title.text = "设置"
			menu_body.text = ""
	refresh_hud()

func close_menu() -> void:
	menu_open_id = ""
	if rpg_panel:
		rpg_panel.visible = false
	if menu_panel:
		menu_panel.visible = false
	if fullmap_panel:
		fullmap_panel.visible = false
	if event_panel:
		event_panel.visible = false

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
	var panel_bg := Color(0.04, 0.05, 0.07, 0.62)
	var panel_edge := Color(0.35, 0.85, 0.85, 0.28)
	# ---- 左上: 地区 / 时间 / 血量 / 体力 / 异常 ----
	var lp := _panel(root, Rect2(18, 16, 348, 126))
	lp.add_theme_stylebox_override("panel", _hud_style(panel_bg, panel_edge))
	_hud_label(root, "下城区 · 夜市街", Vector2(34, 24), 23, Color(0.94, 0.97, 0.98))
	hud_time = _hud_label(root, "12月23日 20:30 夜晚", Vector2(226, 32), 13, muted)
	_hud_label(root, "血量", Vector2(34, 60), 15, muted)
	var hp_bg := ColorRect.new()
	hp_bg.color = Color(0.10, 0.12, 0.14, 0.85)
	hp_bg.position = Vector2(82, 63)
	hp_bg.size = Vector2(148, 10)
	hp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hp_bg)
	hud_hp = ColorRect.new()
	hud_hp.color = Color(0.35, 0.92, 0.72)
	hud_hp.position = Vector2(82, 63)
	hud_hp.size = Vector2(148, 10)
	hud_hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud_hp)
	hud_hp_num = _hud_label(root, "", Vector2(238, 58), 15, Color(0.92, 0.97, 0.97))
	_hud_label(root, "体力", Vector2(34, 84), 15, muted)
	var st_bg := ColorRect.new() # P2-5 体力=疲劳真实值
	st_bg.color = Color(0.10, 0.12, 0.14, 0.85)
	st_bg.position = Vector2(82, 87)
	st_bg.size = Vector2(148, 10)
	st_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(st_bg)
	hud_stamina = ColorRect.new()
	hud_stamina.color = Color(0.45, 0.80, 0.95)
	hud_stamina.position = Vector2(82, 87)
	hud_stamina.size = Vector2(148, 10)
	hud_stamina.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud_stamina)
	hud_stamina_num = _hud_label(root, "", Vector2(238, 82), 13, muted)
	hud_abnormal = _hud_label(root, "● 状态正常", Vector2(34, 108), 15, muted)
	hud_status = hud_abnormal # 兼容旧引用
	# ---- 右上: 货币 + 地图预留区 ----
	var mp := _panel(root, Rect2(-238, 16, 220, 44), Vector2(1, 0))
	mp.add_theme_stylebox_override("panel", _hud_style(panel_bg, panel_edge))
	hud_money = _hud_label(root, "", Vector2(-222, 26), 20, warm, Vector2(1, 0))
	# P2-2 小地图: 真实道路/建筑轮廓, 点击展开全图再点关闭, 不瞬移
	minimap_btn = Button.new()
	minimap_btn.anchor_left = 1.0; minimap_btn.anchor_right = 1.0
	minimap_btn.position = Vector2(-214, 68)
	minimap_btn.size = Vector2(196, 150)
	minimap_btn.focus_mode = Control.FOCUS_NONE
	minimap_btn.tooltip_text = "小地图（点击展开街区全图）"
	minimap_btn.add_theme_stylebox_override("normal", _hud_style(Color(0.04, 0.05, 0.07, 0.55), Color(0.35, 0.85, 0.85, 0.35)))
	minimap_btn.add_theme_stylebox_override("hover", _hud_style(Color(0.06, 0.09, 0.11, 0.65), Color(0.45, 0.95, 0.90, 0.55)))
	minimap_btn.add_theme_stylebox_override("pressed", _hud_style(Color(0.08, 0.14, 0.15, 0.75), Color(0.45, 0.95, 0.90, 0.80)))
	root.add_child(minimap_btn)
	minimap_view = MinimapView.new()
	minimap_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	minimap_view.font_ref = font
	minimap_btn.add_child(minimap_view)
	minimap_btn.pressed.connect(func() -> void: unlock_audio(); play_sfx("ui", -12.0, 1.0); open_menu("map"))
	entry_btns["map"] = minimap_btn
	# ---- 右列入口: 背包 / 角色 / 日志 / 队伍 / 设置 (平面图标, 无常驻文字) ----
	var entries := [["bag", "背包"], ["char", "角色"], ["quest", "日志"],
		["team", "队伍"], ["settings", "设置"]]
	for i in range(entries.size()):
		var eb := _flat_icon_btn(root, "log" if entries[i][0] == "quest" else entries[i][0], entries[i][1],
			Rect2(-66, 226 + i * 56, 48, 48), Vector2(1, 0))
		var eid: String = entries[i][0]
		eb.pressed.connect(func() -> void: unlock_audio(); play_sfx("ui", -12.0, 1.0); open_menu(eid))
		entry_btns[eid] = eb
	# ---- P2-3 左下事件栏: 窄条半透明, 栏头+最近3条, 点栏头展开历史 ----
	var logp := _panel(root, Rect2(14, -118, 404, 104), Vector2(0, 1))
	logp.add_theme_stylebox_override("panel", _hud_style(Color(0.04, 0.05, 0.07, 0.52), Color(0.35, 0.85, 0.85, 0.20)))
	event_head_btn = Button.new()
	event_head_btn.anchor_top = 1.0; event_head_btn.anchor_bottom = 1.0
	event_head_btn.position = Vector2(14, -118)
	event_head_btn.size = Vector2(404, 26)
	event_head_btn.focus_mode = Control.FOCUS_NONE
	event_head_btn.tooltip_text = "事件记录（点击展开历史）"
	event_head_btn.add_theme_stylebox_override("normal", _hud_style(Color(0.05, 0.08, 0.10, 0.55), Color(0.35, 0.85, 0.85, 0.22)))
	event_head_btn.add_theme_stylebox_override("hover", _hud_style(Color(0.08, 0.13, 0.15, 0.70), Color(0.45, 0.95, 0.90, 0.45)))
	event_head_btn.add_theme_stylebox_override("pressed", _hud_style(Color(0.10, 0.26, 0.26, 0.85), Color(0.45, 0.95, 0.90, 0.70)))
	root.add_child(event_head_btn)
	var ehl := _hud_label(event_head_btn, "事件记录 · 点击展开历史", Vector2(12, 3), 14, Color(0.62, 0.82, 0.86))
	ehl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	event_head_btn.pressed.connect(func() -> void: unlock_audio(); play_sfx("ui", -12.0, 1.0); open_menu("log"))
	event_labels = []
	for i in range(3):
		var el := _hud_label(root, "", Vector2(26, -88 + i * 24), 15, Color(0.88, 0.92, 0.94), Vector2(0, 1))
		el.size = Vector2(384, 22)
		el.clip_text = true
		el.mouse_filter = Control.MOUSE_FILTER_IGNORE
		event_labels.append(el)
	hud_log = event_labels[0]
	respawn_flash = ColorRect.new()
	respawn_flash.color = Color(0, 0, 0, 0)
	respawn_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	respawn_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(respawn_flash)
	# ---- 底部: 当前装备 + 进攻/防反/死守/包扎 小图标 (紧凑一簇, 不占整排) ----
	var eq := _panel(root, Rect2(-252, -80, 148, 56), Vector2(0.5, 1))
	eq.add_theme_stylebox_override("panel", _hud_style(panel_bg, panel_edge))
	hud_equip = _hud_label(root, "太刀", Vector2(-240, -76), 21, Color(0.98, 0.94, 0.88), Vector2(0.5, 1))
	_hud_label(root, "当前装备", Vector2(-240, -48), 12, muted, Vector2(0.5, 1))
	# 攻=太刀 / 防=刀+盾 / 守=盾牌 / 包扎=交叉绷带贴+数量角标 (纯图标, 名称悬停提示)
	var stance_defs := [["进攻", "atk"], ["防反", "parry"], ["死守", "guard"], ["包扎", "bandage"]]
	for i in range(stance_defs.size()):
		var nm: String = stance_defs[i][0]
		var b := _flat_icon_btn(root, stance_defs[i][1], nm,
			Rect2(-96 + i * 72, -80, 64, 56), Vector2(0.5, 1))
		stance_btns[nm] = b
		if nm == "包扎":
			var badge := Label.new()
			badge.text = "×2"
			badge.add_theme_font_override("font", font)
			badge.add_theme_font_size_override("font_size", 14)
			badge.add_theme_color_override("font_color", Color(0.55, 0.98, 0.92))
			badge.add_theme_stylebox_override("normal",
				_hud_style(Color(0.04, 0.10, 0.11, 0.92), Color(0.35, 0.85, 0.85, 0.55), 7))
			badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			badge.anchor_left = 1.0; badge.anchor_right = 1.0
			badge.anchor_top = 1.0; badge.anchor_bottom = 1.0
			badge.position = Vector2(-30, -22)
			badge.size = Vector2(28, 20)
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(badge)
			hud_bandage_lab = badge
			b.set_meta("name_lab", badge)
		b.pressed.connect(func() -> void:
			unlock_audio()
			play_sfx("ui", -12.0, 1.0)
			if nm == "包扎":
				cmd_bandage()
			else:
				stance = nm
				log_msg("打法：" + nm)
				refresh_hud())
	# ---- 菜单面板 (背包/角色/日志/队伍/地图/设置共用; 未实现标待开发) ----
	menu_panel = Panel.new()
	menu_panel.anchor_left = 0.5; menu_panel.anchor_right = 0.5
	menu_panel.anchor_top = 0.5; menu_panel.anchor_bottom = 0.5
	menu_panel.position = Vector2(-230, -254)
	menu_panel.size = Vector2(460, 508)
	menu_panel.add_theme_stylebox_override("panel",
		_hud_style(Color(0.04, 0.05, 0.07, 0.92), Color(0.35, 0.85, 0.85, 0.45), 8))
	menu_panel.visible = false
	root.add_child(menu_panel)
	menu_title = _hud_label(menu_panel, "", Vector2(28, 20), 27, cyan)
	menu_body = _hud_label(menu_panel, "", Vector2(28, 66), 18, Color(0.90, 0.92, 0.94))
	menu_body.size = Vector2(404, 240)
	menu_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	menu_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_settings_box = VBoxContainer.new()
	menu_settings_box.position = Vector2(28, 66)
	menu_settings_box.size = Vector2(404, 356)
	menu_settings_box.add_theme_constant_override("separation", 12)
	menu_panel.add_child(menu_settings_box)
	pause_btn = Button.new()
	pause_btn.custom_minimum_size = Vector2(404, 52)
	menu_settings_box.add_child(pause_btn)
	quality_btn = Button.new()
	quality_btn.custom_minimum_size = Vector2(404, 52)
	menu_settings_box.add_child(quality_btn)
	dev_btn = Button.new()
	dev_btn.custom_minimum_size = Vector2(404, 52)
	menu_settings_box.add_child(dev_btn)
	for sb4 in [pause_btn, quality_btn, dev_btn]:
		sb4.add_theme_font_override("font", font)
		sb4.add_theme_font_size_override("font_size", 19)
		sb4.add_theme_color_override("font_color", Color(0.92, 0.97, 0.97))
		sb4.focus_mode = Control.FOCUS_NONE
		sb4.add_theme_stylebox_override("normal", _hud_style(Color(0.05, 0.07, 0.09, 0.85), Color(0.35, 0.85, 0.85, 0.35)))
		sb4.add_theme_stylebox_override("hover", _hud_style(Color(0.08, 0.13, 0.15, 0.90), Color(0.45, 0.95, 0.90, 0.55)))
		sb4.add_theme_stylebox_override("pressed", _hud_style(Color(0.10, 0.26, 0.26, 0.90), Color(0.45, 0.95, 0.90, 0.80)))
	pause_btn.pressed.connect(func() -> void:
		set_game_speed(1.0 if game_speed == 0.0 else 0.0)
		refresh_hud())
	quality_btn.pressed.connect(func() -> void:
		unlock_audio(); play_sfx("ui", -12.0, 1.0)
		apply_quality(1 - quality, true)
		log_msg("画质：" + QUALITY_NAMES[quality] +
			("（关辉光·缩放0.70·手机推荐）" if quality == 0 else "（辉光·缩放0.85）")))
	dev_btn.pressed.connect(func() -> void:
		unlock_audio(); play_sfx("ui", -12.0, 1.0)
		set_dev_mode(not dev_mode))
	reset_btn = Button.new()
	reset_btn.text = "重置存档（新开局）"
	reset_btn.custom_minimum_size = Vector2(404, 52)
	# S1 环境音独立音量滑杆 (默认70%, 保存; 不影响战斗拟音 SFX 总线)
	var amb_row := HBoxContainer.new()
	amb_row.custom_minimum_size = Vector2(404, 44)
	amb_row.add_theme_constant_override("separation", 10)
	var amb_lab := Label.new()
	amb_lab.text = "环境音"
	amb_lab.add_theme_font_override("font", font)
	amb_lab.add_theme_font_size_override("font_size", 19)
	amb_lab.add_theme_color_override("font_color", Color(0.92, 0.97, 0.97))
	amb_row.add_child(amb_lab)
	amb_slider = HSlider.new()
	amb_slider.min_value = 0.0
	amb_slider.max_value = 100.0
	amb_slider.step = 1.0
	amb_slider.value = amb_volume * 100.0
	amb_slider.custom_minimum_size = Vector2(240, 44)
	amb_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	amb_slider.focus_mode = Control.FOCUS_NONE
	amb_row.add_child(amb_slider)
	amb_vol_label = Label.new()
	amb_vol_label.text = "%d%%" % int(round(amb_volume * 100.0))
	amb_vol_label.add_theme_font_override("font", font)
	amb_vol_label.add_theme_font_size_override("font_size", 19)
	amb_vol_label.add_theme_color_override("font_color", Color(0.45, 0.95, 0.90))
	amb_row.add_child(amb_vol_label)
	amb_slider.value_changed.connect(func(v: float) -> void:
		amb_volume = clampf(v / 100.0, 0.0, 1.0)
		amb_vol_label.text = "%d%%" % int(round(v))
		apply_amb_bus()
		save_dirty = true)
	menu_settings_box.add_child(amb_row)
	# S2 音乐独立音量滑杆 (默认45%, 保存; 不影响环境音/拟音)
	var mus_row := HBoxContainer.new()
	mus_row.custom_minimum_size = Vector2(404, 44)
	mus_row.add_theme_constant_override("separation", 10)
	var mus_lab := Label.new()
	mus_lab.text = "音乐"
	mus_lab.add_theme_font_override("font", font)
	mus_lab.add_theme_font_size_override("font_size", 19)
	mus_lab.add_theme_color_override("font_color", Color(0.92, 0.97, 0.97))
	mus_row.add_child(mus_lab)
	music_slider = HSlider.new()
	music_slider.min_value = 0.0
	music_slider.max_value = 100.0
	music_slider.step = 1.0
	music_slider.value = music_volume * 100.0
	music_slider.custom_minimum_size = Vector2(240, 44)
	music_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	music_slider.focus_mode = Control.FOCUS_NONE
	mus_row.add_child(music_slider)
	music_vol_label = Label.new()
	music_vol_label.text = "%d%%" % int(round(music_volume * 100.0))
	music_vol_label.add_theme_font_override("font", font)
	music_vol_label.add_theme_font_size_override("font_size", 19)
	music_vol_label.add_theme_color_override("font_color", Color(0.45, 0.95, 0.90))
	mus_row.add_child(music_vol_label)
	music_slider.value_changed.connect(func(v: float) -> void:
		music_volume = clampf(v / 100.0, 0.0, 1.0)
		music_vol_label.text = "%d%%" % int(round(v))
		apply_music_bus()
		save_dirty = true)
	menu_settings_box.add_child(mus_row)
	menu_settings_box.add_child(reset_btn)
	reset_btn.add_theme_font_override("font", font)
	reset_btn.add_theme_font_size_override("font_size", 19)
	reset_btn.add_theme_color_override("font_color", Color(0.98, 0.72, 0.55))
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.add_theme_stylebox_override("normal", _hud_style(Color(0.05, 0.07, 0.09, 0.85), Color(0.98, 0.55, 0.40, 0.40)))
	reset_btn.add_theme_stylebox_override("hover", _hud_style(Color(0.13, 0.08, 0.08, 0.90), Color(0.98, 0.55, 0.40, 0.65)))
	reset_btn.add_theme_stylebox_override("pressed", _hud_style(Color(0.26, 0.10, 0.10, 0.90), Color(0.98, 0.55, 0.40, 0.85)))
	reset_btn.pressed.connect(func() -> void:
		unlock_audio(); play_sfx("ui", -12.0, 1.0)
		if not reset_armed:
			reset_armed = true
			reset_btn.text = "确认重置？背包/装备/进度全清"
		else:
			reset_armed = false
			reset_btn.text = "重置存档（新开局）"
			reset_save()
			close_menu())
	build_map_event_panels(root)
	build_rpg_panel(root) # P2-4/P2-5 背包/角色/技能/日志/队伍
	var close_b := _row_btn(menu_panel, "关闭", Rect2(28, 438, 404, 50))
	close_b.pressed.connect(func() -> void: unlock_audio(); play_sfx("ui", -12.0, 1.0); close_menu())
	# ---- 开发模式面板 (默认隐藏; 熟练度/3对3/倍速/六武器/回正) ----
	dev_panel = Panel.new()
	dev_panel.position = Vector2(18, 152)
	dev_panel.size = Vector2(348, 356)
	dev_panel.add_theme_stylebox_override("panel",
		_hud_style(Color(0.05, 0.04, 0.03, 0.88), Color(0.98, 0.72, 0.40, 0.45), 8))
	dev_panel.visible = false
	root.add_child(dev_panel)
	_hud_label(dev_panel, "开发模式 · F9 关闭", Vector2(16, 10), 18, warm)
	for row in range(2):
		var is_hero_row := row == 0
		_hud_label(dev_panel, "我方" if is_hero_row else "敌方",
			Vector2(16, 46 + row * 40), 16, cyan)
		for pi in range(3):
			var pb := _row_btn(dev_panel, PROF_NAMES[pi],
				Rect2(64 + pi * 68, 42 + row * 40, 62, 34))
			prof_btns[("hero" if is_hero_row else "enemy") + str(pi)] = pb
			var ih := is_hero_row
			var pp := pi
			pb.pressed.connect(func() -> void: set_prof(ih, pp))
	_hud_label(dev_panel, "武器", Vector2(16, 130), 16, cyan)
	var wnames := [["katana", "太刀"], ["spear", "长矛"], ["daggers", "双匕"],
		["great", "重刃"], ["single", "直刃"], ["shield", "剑盾"]]
	for i in range(wnames.size()):
		var wb := _row_btn(dev_panel, wnames[i][1],
			Rect2(64 + (i % 3) * 68, 126 + (i / 3) * 40, 62, 34))
		weapon_btns[wnames[i][0]] = wb
		var wk: String = wnames[i][0]
		wb.pressed.connect(func() -> void: switch_weapon(wk))
	_hud_label(dev_panel, "倍速", Vector2(16, 218), 16, cyan)
	var speeds := [[0.0, "暂停"], [0.5, "0.5x"], [1.0, "1x"], [2.0, "2x"]]
	for i in range(speeds.size()):
		var spb := _row_btn(dev_panel, speeds[i][1],
			Rect2(64 + i * 68, 214, 62, 34))
		speed_btns[speeds[i][0]] = spb
		var spv: float = speeds[i][0]
		spb.pressed.connect(func() -> void: set_game_speed(spv))
	var tb := _row_btn(dev_panel, "3对3测试", Rect2(16, 262, 130, 40))
	tb.pressed.connect(func() -> void: unlock_audio(); play_sfx("ui", -12.0, 1.0); start_3v3())
	var rb := _row_btn(dev_panel, "视角回正", Rect2(158, 262, 130, 40))
	rb.pressed.connect(func() -> void: unlock_audio(); play_sfx("ui", -12.0, 1.0); reset_camera())
	_hud_label(dev_panel, "键盘 1-6 换武器 · 空格暂停（仅开发模式）",
		Vector2(16, 316), 13, muted)
	build_shop_menu(root)
	build_loot_panel(root)
	build_crime_panel(root)
	build_dialogue_ui(root)
	refresh_map_data(minimap_view) # 首帧即有轮廓, 不等10Hz节流
	refresh_event_bar()
	log_msg("点地面移动 · 点敌人自动交战 · 点店铺光圈进店")
	log_msg("心脏是租来的，今晚先活下去")

func refresh_hud() -> void:
	if hud_hp == null:
		return
	var frac := clampf(float(hero_e["hp"]) / float(hero_e["maxhp"]), 0, 1)
	hud_hp.size.x = 148.0 * frac
	hud_hp.color = Color(0.92, 0.32, 0.26) if hero_e["bleed"] else Color(0.35, 0.92, 0.72)
	hud_hp_num.text = "%d/%d" % [int(hero_e["hp"]), int(hero_e["maxhp"])]
	if hud_stamina:
		hud_stamina.size.x = 148.0 * clampf(fatigue / 100.0, 0.0, 1.0)
		hud_stamina.color = Color(0.95, 0.55, 0.40) if fatigue < 25.0 else Color(0.45, 0.80, 0.95)
		hud_stamina_num.text = "%d" % int(fatigue)
	hud_time.text = world_clock_text() # P4-A 真实日期时间
	hud_clock_minute = world_day_offset * 1440 + int(world_minutes)
	var abn: Array = []
	if hero_e["bleed"]: abn.append("出血致命")
	if hunger < 25.0: abn.append("饥饿")
	if fatigue < 25.0: abn.append("疲劳")
	if bag_weight() > carry_cap(): abn.append("超重")
	if conflict_phase != "idle" and conflict_hero_near(30.0):
		abn.append("街区冲突")
	if crime_guard_informed():
		abn.append("通缉中·罚金€%d" % int(crime_incident.get("fine", 0)))
	elif not crime_incident.is_empty():
		abn.append("目击举报中")
	elif crime_fine_due > 0:
		abn.append("未缴罚金€%d" % crime_fine_due)
	if abn.is_empty():
		hud_abnormal.text = "● 状态正常"
		hud_abnormal.add_theme_color_override("font_color", Color(0.72, 0.78, 0.84))
	else:
		hud_abnormal.text = "● " + " · ".join(abn)
		hud_abnormal.add_theme_color_override("font_color", Color(0.95, 0.42, 0.36))
	hud_money.text = "€%d · 零件 %d%s" % [money, parts, " · 欠€%d" % medical_debt if medical_debt > 0 else ""]
	hud_equip.text = str(item_def(str(equip.get("main", ""))).get("name", WEAPON_STATS[hero_weapon]["name"]))
	for nm in stance_btns.keys():
		var b: Button = stance_btns[nm]
		var sel: bool = nm == stance
		if b.has_meta("hud_icon"):
			# 当前架势高亮: 青底+亮青边(2px)+图标全亮; 非当前暗底+图标压暗
			var nst := _hud_style(Color(0.07, 0.30, 0.30, 0.92), Color(0.45, 0.98, 0.92, 0.95)) if sel \
				else _hud_style(Color(0.04, 0.05, 0.07, 0.66), Color(0.35, 0.85, 0.85, 0.30))
			if sel: nst.set_border_width_all(2)
			b.add_theme_stylebox_override("normal", nst)
			(b.get_meta("hud_icon") as Control).modulate = Color(1.12, 1.12, 1.12) if sel else Color(0.78, 0.82, 0.84)
			b.modulate = Color(1, 1, 1)
		else:
			b.modulate = Color(1.5, 1.5, 1.5) if sel else Color(0.82, 0.82, 0.82)
			(b.get_meta("glyph_lab") as Label).add_theme_color_override("font_color",
				Color(0.45, 0.98, 0.92) if sel else Color(0.92, 0.97, 0.97))
			(b.get_meta("name_lab") as Label).add_theme_color_override("font_color",
				Color(0.45, 0.98, 0.92) if sel else Color(0.72, 0.80, 0.84))
	if stance_btns.has("包扎"):
		var bb: Button = stance_btns["包扎"]
		var bandaging: bool = hero_e["state"] == "bandage" and str(hero_e["act"].get("type", "")) == "bandage"
		hud_bandage_lab.text = "×%d" % bandages # 数量角标 (包扎中靠按钮禁用态+进度环)
		bb.disabled = bandaging or bandages <= 0
		bb.modulate = Color(0.50, 0.50, 0.50) if bb.disabled else Color(1, 1, 1)
	if pause_btn:
		pause_btn.text = "继续游戏" if game_speed == 0.0 else "暂停游戏"
	if quality_btn:
		quality_btn.text = "画质：" + QUALITY_NAMES[quality] + "（点按切换）"
	if dev_btn:
		dev_btn.text = "开发模式：" + ("开（F9 关闭）" if dev_mode else "关（F9 开启）")
	for wk in weapon_btns.keys():
		var wb2: Button = weapon_btns[wk]
		wb2.modulate = Color(1.35, 1.35, 1.35) if wk == hero_weapon else Color(0.78, 0.78, 0.78)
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
			if (hero_e["state"] == "idle" and loot_panel.visible) or test_t > 5.0:
				loot_take_all()
				test_log.append("loot_panel money=%d parts=%d" % [money, parts])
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
				hero_e["dead"] = false
				hero_e["hp"] = 999.0 # 测试摆位防碰撞阶段被打死干扰包扎断言
				cmd_bandage()
				v05_mark = {"bandage_started": hero_e["state"] == "bandage"}
				v05_step = 4; v05_t = 0.0
		4:
			if v05_t > 1.0:
				var was: bool = bool(v05_mark.get("bandage_started", false))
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
		7: # B轮: 击倒两人后不再5秒消失刷新, 倒地状态保留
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
			if entities[1]["dead"] and entities[2]["dead"] and v05_t > 7.0:
				var no_respawn: bool = int(stats["respawns"]) == int(v05_mark["respawns"]) \
					and str(entities[1].get("down_state", "")) != "" \
					and str(entities[2].get("down_state", "")) != ""
				v05_log.append("down_no_respawn claw=%s spear=%s %s" % [str(entities[1].get("down_state", "")), str(entities[2].get("down_state", "")), "PASS" if no_respawn else "FAIL"])
				v05_step = 9; v05_t = 0.0
			elif v05_t > 30.0:
				v05_log.append("down_no_respawn FAIL timeout claw_dead=%s spear_dead=%s" % [str(entities[1]["dead"]), str(entities[2]["dead"])])
				v05_step = 9; v05_t = 0.0
		9: # 熟练度对比 A: 我新手 vs 敌高手 (双方血量拉高只测速率/伤害差异)
			hero_e["dead"] = false
			hero_e["hp"] = 999.0
			respawn_enemy(entities[1]) # 测试摆位复位(非玩法刷新)
			respawn_enemy(entities[2])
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
	var head_d: float = actor.head_m.position.distance_to(rig.head.position + Vector3(0, 0.14, 0.01)) # 头上移露下巴基准偏移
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


# ---------- P4-A 世界时钟 / 作息 / 日夜 ----------
# 时钟独立: 只推进日期时间/作息/日夜, 不改战斗/音效/尸体计时(game_t)。
# 回归测试(除 clocktest)冻结时钟与作息, 保证既有剧情回归确定性;
# 正式游玩与 clocktest 正常走时。阅读对话暂停走时。
func schedule_frozen() -> bool:
	return is_test_run() and not clock_test

func world_hour() -> float:
	return world_minutes / 60.0

func world_date() -> Array: # [年,月,日] 开局 2026-12-23 + offset
	var y := 2026
	var m := 12
	var d := 23 + world_day_offset
	var mdays := [31, 29 if (y % 4 == 0 and y % 100 != 0) or y % 400 == 0 else 28,
		31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	while d > mdays[m - 1]:
		d -= mdays[m - 1]
		m += 1
		if m > 12:
			m = 1
			y += 1
			mdays[1] = 29 if (y % 4 == 0 and y % 100 != 0) or y % 400 == 0 else 28
	return [y, m, d]

func world_clock_text() -> String:
	var dt := world_date()
	var hh := int(world_minutes) / 60
	var mm := int(world_minutes) % 60
	var phase := "深夜" if hh < 5 else ("清晨" if hh < 8 else ("白天" if hh < 17 \
		else ("傍晚" if hh < 20 else "夜晚")))
	return "%d月%d日 %02d:%02d %s" % [dt[1], dt[2], hh, mm, phase]

func shop_is_open(id: String) -> bool:
	if not SHOP_HOURS.has(id):
		return true
	var h: Array = SHOP_HOURS[id]
	var open_h := float(h[0])
	var close_h := float(h[1])
	if open_h <= 0.0 and close_h >= 24.0:
		return true
	var now := world_hour()
	if close_h > open_h:
		return now >= open_h and now < close_h
	return now >= open_h or now < close_h # 跨午夜营业

func shop_hours_text(id: String) -> String:
	if not SHOP_HOURS.has(id):
		return "24小时营业"
	var h: Array = SHOP_HOURS[id]
	if float(h[0]) <= 0.0 and float(h[1]) >= 24.0:
		return "24小时营业"
	return "营业 %02d:%02d–%02d:%02d" % [int(h[0]), int(fmod(float(h[0]), 1.0) * 60.0),
		int(h[1]) % 24, int(fmod(float(h[1]), 1.0) * 60.0)]

func shop_next_open_text(id: String) -> String:
	if shop_is_open(id):
		return "营业中"
	var open_h := float(SHOP_HOURS[id][0])
	var when := "今日" if world_hour() < open_h else "明日"
	return "下次营业 %s %02d:%02d" % [when, int(open_h),
		int(fmod(open_h, 1.0) * 60.0)]

func shop_closed_msg(id: String) -> String:
	return "「%s」已关门（%s），%s" % [SHOP_NAMES.get(id, id),
		shop_hours_text(id), shop_next_open_text(id)]

func _advance_world_raw(minutes: float) -> void:
	world_minutes += minutes
	while world_minutes >= 1440.0:
		world_minutes -= 1440.0
		world_day_offset += 1
	while world_minutes < 0.0:
		world_minutes += 1440.0
		world_day_offset -= 1
	apply_daylight()

# 整段休息/跨时跳转 (旅馆休息/小睡/测试加速): 作息立即重评估
func advance_world_minutes(minutes: float) -> void:
	_advance_world_raw(minutes)
	schedule_tick = 1.0 # 跳转已评估, 正常走时下一次评估在1秒后
	evaluate_schedules()
	refresh_hud()
	save_dirty = true

func advance_to_next_morning() -> float: # 旅馆睡一晚 -> 次日07:00
	var target := 7.0 * 60.0
	var delta_min := target - world_minutes
	if delta_min <= 0.0:
		delta_min += 1440.0
	advance_world_minutes(delta_min)
	return delta_min / 60.0

# 正常走时: 只推进时钟数值; 作息严格1Hz评估(停留/重试计时按秒扣),
# HUD时间仅分钟变化时刷新, 不每帧标记存档(定时自动存档负责落盘)。
func update_clock(delta: float) -> void:
	if schedule_frozen() or dlg_open:
		return # 阅读对话暂停世界时钟 (战斗/音效/尸体计时不受影响)
	_advance_world_raw(delta) # 1现实秒=1游戏分钟
	var minute_key := world_day_offset * 1440 + int(world_minutes)
	if minute_key != hud_clock_minute:
		hud_clock_minute = minute_key
		if hud_time:
			hud_time.text = world_clock_text()
	schedule_tick -= delta
	while schedule_tick <= 0.000001:
		schedule_tick += 1.0
		evaluate_schedules()

# 日夜系数: 06:30-08:30 渐亮, 17:30-19:30 渐暗, 白天克制不洗白
func daylight_target() -> float:
	var h := world_hour()
	if h < 6.5 or h >= 19.5:
		return 0.0
	if h < 8.5:
		return (h - 6.5) / 2.0
	if h < 17.5:
		return 1.0
	return 1.0 - (h - 17.5) / 2.0

func apply_daylight() -> void:
	daylight_k = daylight_target()
	if absf(daylight_k - daylight_applied) < 0.004:
		return
	daylight_applied = daylight_k
	var k := daylight_k
	if render_env:
		render_env.ambient_light_energy = lerpf(0.36, 0.70, k)
		render_env.tonemap_exposure = lerpf(0.97, 1.01, k)
		render_env.adjustment_brightness = lerpf(0.95, 1.00, k)
		render_env.fog_light_color = Color(0.03, 0.045, 0.07).lerp(
			Color(0.42, 0.50, 0.60), k)
	if sky_mat_ref:
		sky_mat_ref.sky_top_color = Color(0.02, 0.04, 0.09).lerp(
			Color(0.30, 0.46, 0.66), k)
		sky_mat_ref.sky_horizon_color = Color(0.05, 0.08, 0.13).lerp(
			Color(0.62, 0.68, 0.72), k)
		sky_mat_ref.ground_horizon_color = Color(0.09, 0.07, 0.05).lerp(
			Color(0.42, 0.40, 0.36), k)
	if moon_light:
		moon_light.light_energy = lerpf(0.26, 0.92, k) # 夜月光->日光
		moon_light.light_color = Color(0.70, 0.80, 0.98).lerp(
			Color(1.0, 0.94, 0.84), k)
	# 现有点光/路灯白天调暗 (原始能量首次记录, 夜晚完整恢复原美术)
	_collect_lights()
	var lamp_k := lerpf(1.0, 0.22, k)
	for l in omni_lights + spot_lights:
		var key := (l as Node).get_instance_id()
		if light_base_energy.has(key):
			(l as Light3D).light_energy = float(light_base_energy[key]) * lamp_k
	for h in halo_mats:
		var m: StandardMaterial3D = h["mat"]
		var c := m.albedo_color
		var qmult := 1.4 if quality == 0 else 1.0
		c.a = minf(float(h["base_alpha"]) * qmult, 0.55) * lerpf(1.0, 0.35, k)
		m.albedo_color = c

func _collect_lights() -> void:
	if omni_lights.is_empty():
		var stack: Array = [self]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			for c in n.get_children():
				stack.append(c)
			if n is OmniLight3D and not (n.get_parent() is Rig):
				omni_lights.append(n)
			if n is SpotLight3D:
				spot_lights.append(n)
	for l in omni_lights + spot_lights:
		var key := (l as Node).get_instance_id()
		if not light_base_energy.has(key):
			light_base_energy[key] = (l as Light3D).light_energy

# 作息表初始化: 店员/摊主按营业时间在岗, 路人按出行时段目的性活动,
# 剧情必要NPC豁免(原地待命, 防任务卡死), 诊所/旅馆24小时。
func init_schedules() -> void:
	var keeper_rest := {"bbq": Vector3(-15.0, 0, 11.0),
		"repair": Vector3(15.0, 0, 11.0), "noodle": Vector3(-15.0, 0, 0.0),
		"supply": Vector3(15.0, 0, 0.0), "liquor": Vector3(-22.5, 0, 8.5),
		"egg": Vector3(22.5, 0, 8.5)}
	var keeper_exit := {"bbq": Vector3(-6.3, 0, -2.6),
		"repair": Vector3(-1.78, 0, -3.8), "noodle": Vector3(1.99, 0, -3.3),
		"supply": Vector3(-7.0, 0, -0.04), "liquor": Vector3(-6.9, 0, 3.93),
		"egg": Vector3(9.3, 0, 3.6)}
	var wander_out := [[6.0, 22.0], [8.0, 23.0], [5.0, 20.0],
		[9.0, 24.0], [7.0, 21.0], [10.0, 2.0]] # 路人出行时段(末位跨午夜)
	var wander_home := [Vector3(-25.4, 0, -14.0), Vector3(25.4, 0, 16.0),
		Vector3(-12.0, 0, 20.4), Vector3(12.0, 0, -22.6),
		Vector3(-25.4, 0, 16.0), Vector3(25.4, 0, -14.0)]
	var purpose_spots := [Vector3(0.0, 0, -4.0), Vector3(-22.5, 0, -8.5),
		Vector3(15.0, 0, 0.0), Vector3(0.0, 0, 4.0), Vector3(22.5, 0, 8.5),
		Vector3(-15.0, 0, 19.0), Vector3(15.0, 0, 19.0), Vector3(-15.0, 0, 0.0)]
	var wi := 0
	for n in npcs:
		var rig: Rig = n["rig"]
		if n.has("keeper_id"):
			var kid := str(n["keeper_id"])
			n["sched_id"] = kid
			n["sched_shop"] = kid
			n["sched_post"] = rig.position
			n["sched_post_rot"] = rig.rotation.y
			n["sched_exit"] = keeper_exit[kid]
			n["sched_rest"] = keeper_rest[kid]
			n["sched_state"] = "post"
			n["sched_phase"] = "travel"
		elif bool(n.get("wander", false)):
			n["sched_id"] = "wander%d" % wi
			n["sched_out"] = wander_out[wi % wander_out.size()]
			n["sched_rest"] = wander_home[wi % wander_home.size()]
			n["sched_hide_rest"] = true
			n["sched_route"] = purpose_spots
			n["sched_route_i"] = wi % purpose_spots.size()
			n["sched_state"] = "out"
			n["sched_phase"] = "travel"
			wi += 1
		elif str(n.get("dlg_trigger", "")) in ["npc:drinks", "npc:grocery",
				"npc:ling", "npc:musician"]:
			# 飲料/雜貨摊主按摊位营业, 酒吧人物按酒吧营业; 休息点可见可达,
			# 未完成目标交谈豁免关门门控, 不卡任务
			var trig := str(n["dlg_trigger"])
			var shop_id: String = {"npc:drinks": "drinks",
				"npc:grocery": "grocery", "npc:ling": "bar",
				"npc:musician": "bar"}[trig]
			n["sched_id"] = trig
			n["sched_shop"] = shop_id
			n["sched_post"] = rig.position
			n["sched_post_rot"] = rig.rotation.y
			n["sched_rest"] = Vector3(-24.0, 0, 2.5) if shop_id == "bar" \
				else Vector3(8.0, 0, 11.0)
			n["sched_state"] = "post"
			n["sched_phase"] = "travel"
		# 其余剧情NPC/店员外人物: 作息豁免原地待命 (防任务卡死)
	apply_daylight()
	evaluate_schedules()

func _sched_desired(n: Dictionary) -> String:
	if n.has("sched_shop"):
		return "post" if shop_is_open(str(n["sched_shop"])) else "rest"
	if n.has("sched_out"):
		var w: Array = n["sched_out"]
		var now := world_hour()
		var out_now: bool = now >= float(w[0]) and now < float(w[1]) \
			if float(w[1]) > float(w[0]) else now >= float(w[0]) or now < float(w[1])
		return "out" if out_now else "rest"
	return ""

func evaluate_schedules() -> void:
	if schedule_frozen():
		return
	for n in npcs:
		if not n.has("sched_id"):
			continue
		var want := _sched_desired(n)
		var state := str(n.get("sched_state", ""))
		if state == "wait_retry":
			n["sched_retry_t"] = float(n.get("sched_retry_t", 0.0)) - 1.0
			if float(n["sched_retry_t"]) > 0.0:
				continue
			state = "" # 重新派单
		var rig: Rig = n["rig"]
		if state in ["go_post", "go_rest", "go_out"] \
				and not (n.get("sched_dest", null) is Vector3):
			state = "" # 缺目标(旧档): 安全重派, 禁空目标寻路
			n["sched_state"] = ""
		if want == "post" and state not in ["post", "go_post"]:
			rig.visible = true
			n["sched_dest"] = n["sched_exit"] if n.has("sched_exit") \
				else n["sched_post"]
			n["sched_phase"] = "travel"
			n["sched_state"] = "go_post"
			n["path"] = []
		elif want == "rest" and state not in ["rest", "go_rest"]:
			rig.visible = true
			n["sched_dest"] = n["sched_rest"]
			n["sched_phase"] = "exit" if state == "post" and n.has("sched_exit") \
				else "travel"
			n["sched_state"] = "go_rest"
			n["path"] = []
		elif want == "out":
			if state in ["rest", "go_rest", ""]:
				rig.visible = true # 从家出来
				_next_purpose(n)
			elif state == "out":
				n["wait_t"] = float(n.get("wait_t", 0.0)) - 1.0
				if float(n["wait_t"]) <= 0.0:
					_next_purpose(n)
	# 烟汽随营业: 关门停火
	for kid in smoke_nodes.keys():
		var on: bool = shop_is_open(str(kid))
		for p in smoke_nodes[kid]:
			(p as CPUParticles3D).emitting = on and \
				(str(kid) != "bbq" or fmod(game_t, 7.0) < 3.6)
	# 日志目标位置跟随NPC作息移动, 不指向空岗位
	for ob in objectives:
		var tp := trigger_pos(str(ob.get("trigger", "")))
		if tp != Vector3.ZERO:
			ob["pos"] = [tp.x, tp.z]

func _next_purpose(n: Dictionary) -> void:
	var route: Array = n["sched_route"]
	var i := int(n.get("sched_route_i", 0)) % route.size()
	n["sched_route_i"] = i + 1
	n["sched_dest"] = route[i]
	n["sched_phase"] = "travel"
	n["sched_state"] = "go_out"
	n["path"] = []

# 读档/时间跳变后把作息NPC放到与当前时段一致的位置 (不瞬移玩家眼前:
# 只在读档与旅馆休息时调用, 正常走时一律沿道路走过去)
func snap_schedules() -> void:
	for n in npcs:
		if not n.has("sched_id"):
			continue
		var want := _sched_desired(n)
		var rig: Rig = n["rig"]
		if want == "post":
			rig.position = n["sched_post"]
			rig.rotation.y = float(n.get("sched_post_rot", rig.rotation.y))
			rig.visible = true
			n["sched_state"] = "post"
			n["sched_dest"] = n["sched_post"]
		elif want == "rest":
			rig.position = n["sched_rest"]
			rig.visible = not bool(n.get("sched_hide_rest", false))
			n["sched_state"] = "rest"
			n["sched_dest"] = n["sched_rest"]
		elif want == "out":
			rig.visible = true
			if str(n.get("sched_state", "")) in ["rest", "go_rest", ""]:
				rig.position = n["sched_rest"]
				_next_purpose(n)
		n["sched_phase"] = "travel"
		n["vel"] = Vector3.ZERO
		n["path"] = []

# 读档(完整出行状态)对齐: 保留保存的位置/目标/阶段继续原路线;
# 仅当状态与当前时段矛盾或目标缺失时才重派, 绝不 snap 瞬移。
func _sched_align_loaded() -> void:
	for n in npcs:
		if not n.has("sched_id"):
			continue
		var want := _sched_desired(n)
		var state := str(n.get("sched_state", ""))
		var has_dest: bool = n.get("sched_dest", null) is Vector3
		var consistent := false
		match want:
			"post": consistent = state in ["post", "go_post", "wait_retry"]
			"rest": consistent = state in ["rest", "go_rest", "wait_retry"]
			"out": consistent = state in ["out", "go_out", "wait_retry"]
		if consistent and (state not in ["go_post", "go_rest", "go_out"] or has_dest):
			continue # 继续原路线/原状态
		# 矛盾或缺目标: 清状态交 evaluate 按当前时段重派(位置保留, 沿路走)
		n["sched_state"] = ""
		n.erase("sched_dest")
		n["path"] = []
	evaluate_schedules()

# P4-A NPC 沿道路移动核心 (闲逛/作息共用同一寻路+看门狗+分离):
# 返回 0=移动中 1=到达 2=目标不可达已放弃(调用方决定换目标/重试)
func _npc_path_move(n: Dictionary, delta: float, target: Vector3,
		speed := 1.15, use_collide := true) -> int:
	var rig: Rig = n["rig"]
	var d := target - rig.position
	d.y = 0
	if d.length() < 0.35:
		n["vel"] = Vector3.ZERO
		return 1
	ensure_path(n, target)
	var npath: Array = n.get("path", [])
	var ni: int = int(n.get("path_i", 0))
	while ni < npath.size() and rig.position.distance_to(npath[ni]) < 0.42:
		ni += 1
	n["path_i"] = ni
	if ni >= npath.size() and d.length() > 0.5:
		# 路径已到最近可达点但目标在障碍内/不可达: 放弃, 不原地走僵住
		n["vel"] = Vector3.ZERO
		n["unstuck_n"] = int(n.get("unstuck_n", 0)) + 1
		return 2
	# 看门狗: 有移动意图但1.6秒位移<0.12 = 卡位, 重寻+侧步让行
	n["stuck_t"] = float(n.get("stuck_t", 0.0)) + delta
	if float(n["stuck_t"]) > 1.6:
		var last_np: Vector3 = n.get("stuck_pos", rig.position)
		if rig.position.distance_to(last_np) < 0.12:
			n["unstuck_n"] = int(n.get("unstuck_n", 0)) + 1
			if int(n.get("stuck_retry", 0)) >= 1:
				n["stuck_retry"] = 0
				n["vel"] = Vector3.ZERO
				return 2 # 第二次仍卡: 交调用方换目标/回活动区
			n["stuck_retry"] = 1
			ensure_path(n, target, true) # 超时重寻绕行
			npath = n.get("path", [])
			ni = 0
			n["path_i"] = 0
			n["vel"] = Vector3.ZERO
		else:
			n["stuck_retry"] = 0
		n["stuck_t"] = 0.0
		n["stuck_pos"] = rig.position
	var steer: Vector3 = npath[ni] if ni < npath.size() else target
	var sd := steer - rig.position
	sd.y = 0
	var want := sd.normalized() * speed if sd.length() > 0.05 else Vector3.ZERO
	# 分离/让行转向: 1.15m内被推开, 相向时按种子侧向错身不顶牛
	if want.length() > 0.01:
		var wdir := want.normalized()
		for other2 in npcs:
			if other2 == n or not (other2["rig"] as Rig).visible:
				continue
			var od2: Vector3 = rig.position - (other2["rig"] as Rig).position
			od2.y = 0
			var dist2 := od2.length()
			if dist2 < 1.15 and dist2 > 0.001:
				want += od2.normalized() * (1.15 - dist2) * 1.7
				var ovel: Vector3 = other2.get("vel", Vector3.ZERO)
				if ovel.length() > 0.15 and wdir.dot(ovel.normalized()) < -0.45:
					var side := 1.0 if fmod(float(n["seed"]), 2.0) < 1.0 else -1.0
					want += Vector3(-wdir.z, 0, wdir.x) * side * 0.55
		if want.length() > speed * 1.35:
			want = want.normalized() * speed * 1.35
	var vel: Vector3 = n.get("vel", Vector3.ZERO)
	vel = vel.lerp(want, 1.0 - exp(-6.0 * delta))
	n["vel"] = vel
	var np := rig.position + vel * delta
	rig.position = collide(np) if use_collide else np
	# 分离: 不与路人/店员/剧情NPC/实体重叠穿身抖动
	for other in npcs:
		if other == n or not (other["rig"] as Rig).visible:
			continue
		var od: Vector3 = rig.position - (other["rig"] as Rig).position
		od.y = 0
		var omin := 0.68
		if od.length() < omin:
			if od.length() < 0.001:
				od = Vector3(sin(float(n["seed"]) * 7.0), 0,
					cos(float(n["seed"]) * 7.0))
			var pushed: Vector3 = (other["rig"] as Rig).position \
				+ od.normalized() * omin
			rig.position = collide(pushed) if use_collide else pushed
	for e2 in entities:
		if e2.get("parked", false) or bool(e2.get("freed", false)):
			continue
		var ed: Vector3 = rig.position - (e2["rig"] as Rig).position
		ed.y = 0
		var emin := 0.34 + float(e2.get("radius", 0.34))
		if ed.length() < emin and ed.length() > 0.001:
			var pushed2: Vector3 = (e2["rig"] as Rig).position \
				+ ed.normalized() * emin
			rig.position = collide(pushed2) if use_collide else pushed2
	if sd.length() > 0.05:
		rig.rotation.y = lerp_angle(rig.rotation.y, atan2(sd.x, sd.z), clampf(delta * 5.0, 0, 1))
	return 0

func update_npc(n: Dictionary, delta: float) -> void:
	if crime_npc_move(n, delta):
		return
	if conflict_civilian_step(n, delta): # P4-C1 平民避让冲突, 结束后恢复作息
		return
	var rig: Rig = n["rig"]
	var moving := false
	# P4-A 作息移动: 去岗位/休息点/目的地点, 沿实际道路寻路
	if not schedule_frozen() and str(n.get("sched_state", "")) in ["go_post", "go_rest", "go_out"] \
			and n.get("sched_dest", null) is Vector3:
		var dest: Vector3 = n["sched_dest"]
		# 店员进出柜台: 先直行到摊前出口点(不走碰撞), 再上路; 回岗反之
		var phase := str(n.get("sched_phase", "travel"))
		var leg_dest := dest
		var leg_collide := true
		if phase == "exit":
			leg_dest = n["sched_exit"]
			leg_collide = false
		elif phase == "enter":
			leg_dest = n["sched_post"]
			leg_collide = false
		var r := _npc_path_move(n, delta, leg_dest, 1.35, leg_collide) \
			if phase == "travel" else _npc_direct_move(n, delta, leg_dest)
		moving = r == 0
		if r == 1:
			if phase == "exit":
				n["sched_phase"] = "travel"
				n["path"] = []
			elif phase == "enter":
				rig.position = n["sched_post"]
				rig.rotation.y = float(n.get("sched_post_rot", rig.rotation.y))
				n["sched_state"] = "post"
				n["sched_phase"] = "travel"
			elif str(n["sched_state"]) == "go_post":
				if n.has("sched_exit"):
					n["sched_phase"] = "enter"
				else:
					rig.rotation.y = float(n.get("sched_post_rot", rig.rotation.y))
					n["sched_state"] = "post"
			elif str(n["sched_state"]) == "go_rest":
				n["sched_state"] = "rest"
				if bool(n.get("sched_hide_rest", false)):
					rig.visible = false # 路人回家休息(进门), 到出行时段再出来
			else: # go_out 到达目的地点, 停留后去下一个
				n["sched_state"] = "out"
				n["wait_t"] = rng.randf_range(8.0, 16.0)
		elif r == 2:
			# 作息目标一时不可达: 原地等下一次低频评估重派, 不僵住不放弃岗位
			n["sched_retry_t"] = 3.0
			n["sched_state"] = "wait_retry"
	elif bool(n.get("wander", false)) and (not n.has("sched_id") or schedule_frozen()):
		# 无作息的闲逛者(测试/旧行为): 家附近环路点
		n["wait_t"] = float(n["wait_t"]) - delta
		var target: Vector3 = n["target"]
		if rig.position.distance_to(target) < 0.35:
			if float(n["wait_t"]) <= 0.0:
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
			var r2 := _npc_path_move(n, delta, target)
			moving = r2 == 0
			if r2 == 2:
				n["target"] = rig.position
				n["wait_t"] = rng.randf_range(1.0, 2.5)
	if moving:
		n["phase"] = float(n["phase"]) + delta * 6.2
		if npc_sim_fast:
			return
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
		_apply_npc_idle(n)

## NPC 全局分离: 待机贴身也推开 (三人贴一起根修), 岗位店员少动
func separate_npcs() -> void:
	for _pass in range(3):
		for i in range(npcs.size()):
			var a: Dictionary = npcs[i]
			var ar: Rig = a["rig"]
			if not ar.visible:
				continue
			for j in range(i + 1, npcs.size()):
				var b: Dictionary = npcs[j]
				var br: Rig = b["rig"]
				if not br.visible:
					continue
				var d := br.position - ar.position
				d.y = 0
				var dist := d.length()
				var min_d := 0.66
				if dist >= min_d:
					continue
				var dir := d.normalized() if dist > 0.001 else Vector3(
					sin(float(a["seed"]) * 7.0 + float(b["seed"])), 0,
					cos(float(a["seed"]) * 7.0 + float(b["seed"]))).normalized()
				var overlap := min_d - dist
				var a_fixed := a.has("keeper") and str(a.get("sched_state", "post")) == "post"
				var b_fixed := b.has("keeper") and str(b.get("sched_state", "post")) == "post"
				var a_push := overlap * (0.0 if a_fixed and not b_fixed else (1.0 if b_fixed and not a_fixed else 0.5))
				var b_push := overlap - a_push if not (a_fixed and b_fixed) else overlap * 0.5
				if a_fixed and b_fixed:
					a_push = overlap * 0.5
				ar.position = collide(ar.position - dir * a_push)
				br.position = collide(br.position + dir * b_push)

# 店员进出柜台的短直行段 (摊内无碰撞, 出口点在摊前道路上)
func _npc_direct_move(n: Dictionary, delta: float, dest: Vector3) -> int:
	var rig: Rig = n["rig"]
	var d := dest - rig.position
	d.y = 0
	if d.length() < 0.22:
		n["vel"] = Vector3.ZERO
		return 1
	var want := d.normalized() * 1.1
	var vel: Vector3 = (n.get("vel", Vector3.ZERO) as Vector3).lerp(want,
		1.0 - exp(-6.0 * delta))
	n["vel"] = vel
	rig.position += vel * delta
	separate_npcs() # 进出柜台也不与人贴身卡住
	rig.rotation.y = lerp_angle(rig.rotation.y, atan2(d.x, d.z),
		clampf(delta * 5.0, 0, 1))
	return 0

func _apply_npc_idle(n: Dictionary) -> void:
	if npc_sim_fast and not n.has("keeper"):
		return
	var p: Dictionary = (n["pose"] as Dictionary).duplicate()
	# 路人自然站立: 呼吸+重心微摆+头微转, 不呆站
	var brn := sin(game_t * 1.5 + float(n["seed"]) * 3.0)
	var swn := sin(game_t * 0.58 + float(n["seed"]) * 5.0)
	p = _follow_upper(p, Vector3(swn * 0.016, brn * 0.011, 0),
		Vector3(brn * 0.012, swn * 0.03, swn * 0.016))
	p["head_rot"] = (p.get("head_rot", Vector3.ZERO) as Vector3) + Vector3(0, sin(game_t * 0.42 + float(n["seed"]) * 7.0) * 0.10, swn * 0.01)
	p["sh_r"] = (p["sh_r"] as Vector3) + Vector3(0, brn * 0.007, 0)
	p["sh_l"] = (p["sh_l"] as Vector3) + Vector3(0, brn * 0.007, 0)
	# 待机下肢活气: 重心左右换+一脚轻点地, 杜绝迈步冻结观感
	var shift := sin(game_t * 0.45 + float(n["seed"]) * 4.0)
	p["hips"] = (p["hips"] as Vector3) + Vector3(shift * 0.022, -absf(shift) * 0.008, 0)
	var tap := maxf(sin(game_t * 1.9 + float(n["seed"]) * 6.0), 0.0)
	p["ank_r"] = (p["ank_r"] as Vector3) + Vector3(0, tap * 0.028, tap * 0.035)
	p["knee_r"] = (p["knee_r"] as Vector3) + Vector3(0, tap * 0.012, tap * 0.02)
	if (str(n.get("kind", "")) == "woman" \
			or str(n.get("style", "")) in ["woman", "civilian_f"]) \
			and not n.has("keeper"):
		# 叉腰随呼吸/重心轻微摇摆: 肘腕小幅浮动, 髋侧移略增, 不僵直
		p["hips"] = (p["hips"] as Vector3) + Vector3(swn * 0.012, 0, 0)
		p["torso_rot"] = (p.get("torso_rot", Vector3.ZERO) as Vector3) \
			+ Vector3(brn * 0.008, 0, swn * 0.020)
		p["el_r"] = (p["el_r"] as Vector3) + Vector3(swn * 0.010, brn * 0.008, 0)
		p["el_l"] = (p["el_l"] as Vector3) + Vector3(swn * 0.010, brn * 0.008, 0)
		p["wr_r"] = (p["wr_r"] as Vector3) + Vector3(0, brn * 0.010, swn * 0.008)
		p["wr_l"] = (p["wr_l"] as Vector3) + Vector3(0, brn * 0.010, swn * 0.008)
	else:
		p["wr_r"] = (p["wr_r"] as Vector3) + Vector3(0, brn * 0.012, swn * 0.02)
		p["wr_l"] = (p["wr_l"] as Vector3) + Vector3(0, -brn * 0.012, -swn * 0.02)
	if n.has("keeper") and str(n.get("sched_state", "post")) == "post":
		# 店员营业动作循环: 干活~4.5s -> 招呼/张望~1.6s -> 干活, 不傻站无标签
		var cyc := fmod(game_t + float(n["seed"]) * 2.7, 6.4)
		var act: String = n["keeper"]
		if cyc > 4.7:
			# 招呼客人: 右手抬起轻挥, 头朝广场
			var wv := sin(game_t * 5.2 + float(n["seed"])) * 0.07
			p["wr_r"] = Vector3(0.34 + wv, 1.62, 0.30)
			p["el_r"] = Vector3(0.40, 1.30, 0.18)
			p["head_rot"] = Vector3(0.02, sin(game_t * 0.8 + float(n["seed"])) * 0.22, 0)
		elif act == "grill":
			# 翻烤: 双手在烤架上方交替小幅翻动, 身体微前倾
			var f1 := sin(game_t * 2.6 + float(n["seed"]))
			var f2 := sin(game_t * 2.6 + float(n["seed"]) + PI)
			p["wr_r"] = Vector3(0.24 + f1 * 0.10, 1.06 + absf(f1) * 0.05, 0.55)
			p["wr_l"] = Vector3(-0.24 + f2 * 0.10, 1.06 + absf(f2) * 0.05, 0.55)
			p["el_r"] = Vector3(0.38, 1.16, 0.26)
			p["el_l"] = Vector3(-0.38, 1.16, 0.26)
			p["torso_rot"] = Vector3(0.14, f1 * 0.04, 0)
			p["head_rot"] = Vector3(0.22, f1 * 0.08, 0)
		elif act == "stir":
			# 搅锅/捞面: 右手画圈, 左手扶锅沿
			var sa := game_t * 2.2 + float(n["seed"])
			p["wr_r"] = Vector3(0.16 + cos(sa) * 0.13, 1.10 + sin(sa * 2.0) * 0.03, 0.50 + sin(sa) * 0.10)
			p["el_r"] = Vector3(0.36, 1.20, 0.24)
			p["wr_l"] = Vector3(-0.30, 1.04, 0.52)
			p["torso_rot"] = Vector3(0.12, cos(sa) * 0.05, 0)
			p["head_rot"] = Vector3(0.20, 0, 0)
		elif act == "pour":
			# 倒酒/擦杯: 右手倾斜小晃, 左手托杯
			var pf := sin(game_t * 1.8 + float(n["seed"]))
			p["wr_r"] = Vector3(0.26, 1.22 + pf * 0.04, 0.48)
			p["el_r"] = Vector3(0.40, 1.24, 0.20)
			p["wr_l"] = Vector3(-0.18, 1.08, 0.50)
			p["head_rot"] = Vector3(0.16, pf * 0.06, 0)
		elif act == "count":
			# 点货/算账: 双手台面交替点动, 偶尔抬头
			var cf := sin(game_t * 3.4 + float(n["seed"]))
			p["wr_r"] = Vector3(0.20 + cf * 0.12, 1.03, 0.52)
			p["wr_l"] = Vector3(-0.22, 1.03 + maxf(0.0, cf) * 0.04, 0.52)
			p["head_rot"] = Vector3(0.18 - maxf(0.0, sin(game_t * 0.7 + float(n["seed"]))) * 0.14, cf * 0.05, 0)
		else: # wipe 擦拭台面: 右手左右扫
			var wf := sin(game_t * 2.4 + float(n["seed"]))
			p["wr_r"] = Vector3(wf * 0.30, 1.02, 0.54)
			p["el_r"] = Vector3(0.36 + wf * 0.10, 1.14, 0.26)
			p["wr_l"] = Vector3(-0.32, 1.00, 0.46)
			p["torso_rot"] = Vector3(0.13, wf * 0.07, wf * 0.03)
			p["head_rot"] = Vector3(0.20, wf * 0.10, 0)
	apply_npc_pose(n, p)

func apply_npc_pose(n: Dictionary, p_in: Dictionary) -> void:
	var p := _solve_limbs(p_in.duplicate(), "", false)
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
		moves = _filter_moves(enemy_moves("claw"), TIER_SKILL[att_prof])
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


# ---------- v0.12fix4 演示/验收: 对峙 -> 点击走位 -> 绕圈 -> 撤退 -> 脱战收武器 ----------
# 全程采样 draw_k 与朝向: 战斗未脱离 draw_k 必须保持1 (不收武器不回日常臂),
# 点击移动中朝向对手 (后撤/侧移步法); 仇恨解除+2秒戒备余势后才收武器。
var demoguard_step := 0
var demoguard_t := 0.0
var demoguard_min_draw := 1.0
var demoguard_min_draw_foe := 1.0
var demoguard_face_sum := 0.0
var demoguard_face_n := 0
var demoguard_log: Array = []
func demoguard_update(delta: float) -> void:
	demoguard_t += delta
	var claw: Dictionary = entities[1]
	if (demoguard_step == 1 and demoguard_t > 0.6) or (demoguard_step >= 2 and demoguard_step <= 4): # 拔刀过渡0.3s不计
		demoguard_min_draw = minf(demoguard_min_draw, float(hero_e.get("draw_k", 1.0)))
		demoguard_min_draw_foe = minf(demoguard_min_draw_foe, float(claw.get("draw_k", 1.0)))
	if demoguard_step in [2, 4] and hero_e["state"] == "move":
		var hp: Vector3 = (hero_e["rig"] as Rig).position
		var fp: Vector3 = (claw["rig"] as Rig).position
		var to_foe := fp - hp
		to_foe.y = 0
		var facing := Vector3(sin((hero_e["rig"] as Rig).rotation.y), 0, cos((hero_e["rig"] as Rig).rotation.y))
		if to_foe.length() > 0.1:
			demoguard_face_sum += facing.dot(to_foe.normalized())
			demoguard_face_n += 1
	match demoguard_step:
		0:
			if demoguard_t > 0.4:
				unlock_audio()
				hero_prof = 1
				enemy_prof = 1
				stance = "防反"
				switch_weapon("katana")
				(hero_e["rig"] as Rig).position = Vector3(-2.6, 0, 1.6)
				(claw["rig"] as Rig).position = Vector3(1.6, 0, -0.6)
				(entities[2]["rig"] as Rig).position = Vector3(-20.0, 0, 6.0)
				entities[2]["aggro"] = false
				entities[2]["parked"] = true # 演示只留一对一, 安保停放不回原位乱入
				(entities[2]["rig"] as Rig).visible = false
				claw["hp"] = 600.0
				hero_e["hp"] = 600.0
				hero_e["maxhp"] = 600.0
				cam_ortho = 8.6
				cmd_attack(claw) # 进入对峙架势
				demoguard_step = 1
				demoguard_t = 0.0
		1: # 对峙绕圈走位
			if demoguard_t > 3.2:
				demoguard_log.append("standoff draw=%.2f guard=%s" % [hero_e["draw_k"], str(guard_hold(hero_e))])
				cmd_move(Vector3(-4.8, 0, 4.8)) # 点击地面侧后走位 (敌人追击中)
				demoguard_step = 2
				demoguard_t = 0.0
		2: # 点击走位中保持架势面向对手; 停下延续架势
			if (hero_e["state"] == "idle" and demoguard_t > 0.8) or demoguard_t > 5.0:
				demoguard_log.append("clickmove_stop state=%s draw=%.2f guard=%s foe_aggro=%s" % [hero_e["state"], hero_e["draw_k"], str(guard_hold(hero_e)), str(claw["aggro"])])
				cmd_attack(claw) # 重新对峙绕圈
				demoguard_step = 3
				demoguard_t = 0.0
		3:
			if demoguard_t > 3.2:
				cmd_move(Vector3(-8.5, 0, 6.8)) # 点击撤退
				demoguard_step = 4
				demoguard_t = 0.0
		4:
			if (hero_e["state"] == "idle" and demoguard_t > 0.8) or demoguard_t > 6.0:
				demoguard_log.append("retreat_stop draw=%.2f guard=%s" % [hero_e["draw_k"], str(guard_hold(hero_e))])
				# 脱战: 对手倒下仇恨解除, 2秒戒备余势后收武器回日常
				hurt(claw, 9999.0, (hero_e["rig"] as Rig).position)
				hero_e["target"] = null
				hero_e["state"] = "idle"
				demoguard_step = 5
				demoguard_t = 0.0
		5:
			if demoguard_t > 3.4:
				var face_avg := demoguard_face_sum / maxf(float(demoguard_face_n), 1.0)
				var ok: bool = demoguard_min_draw > 0.95 and demoguard_min_draw_foe > 0.95 \
					and face_avg > 0.65 and float(hero_e["draw_k"]) < 0.05 and not guard_hold(hero_e)
				print("GUARD_TEST ", "PASS" if ok else "FAIL",
					" min_draw=%.2f min_draw_foe=%.2f face_avg=%.2f face_n=%d final_draw=%.2f final_guard=%s | " % [
					demoguard_min_draw, demoguard_min_draw_foe, face_avg, demoguard_face_n,
					hero_e["draw_k"], str(guard_hold(hero_e))], " | ".join(demoguard_log), " foe=", combat_foe(hero_e).get("name", "none"), " guard_t=", snappedf(float(hero_e.get("guard_t",0.0)),0.01), " act=", str(hero_e["act"].get("type","")), " claw_dead=", claw["dead"], " spear_aggro=", entities[2]["aggro"])
				get_tree().quit()

# ---------- 走路姿态演示: 日常背重刃多方向行走一圈 (Hao录像根修验证) ----------
var demowalk_step := 0
var demowalk_t := 0.0
const DEMOWALK_PTS := [Vector3(6.0, 0, 2.0), Vector3(6.0, 0, -3.5), Vector3(-1.0, 0, -3.5), Vector3(-1.0, 0, 2.0)]
func demowalk_update(delta: float) -> void:
	demowalk_t += delta
	match demowalk_step:
		0:
			if demowalk_t > 0.4:
				switch_weapon("great")
				(hero_e["rig"] as Rig).position = Vector3(-1.0, 0, 2.0)
				for i in range(1, entities.size()):
					entities[i]["parked"] = true
					entities[i]["aggro"] = false
					(entities[i]["rig"] as Rig).visible = false
				hero_e["draw_k"] = 0.0
				cam_ortho = 6.2
				cmd_move(DEMOWALK_PTS[0])
				demowalk_step = 1
				demowalk_t = 0.0
		1, 2, 3, 4:
			if (hero_e["state"] == "idle" and demowalk_t > 1.0) or demowalk_t > 6.0:
				if demowalk_step >= 4:
					print("DEMOWALK DONE")
					get_tree().quit()
				else:
					cmd_move(DEMOWALK_PTS[demowalk_step])
					demowalk_step += 1
					demowalk_t = 0.0

# ---------- 自动换目标测试: 3对3逐个击倒主角目标, 应自动锁定下一个 ----------
var retarget_step := 0
var retarget_t := 0.0
var retarget_log: Array = []
## Hao: 战斗中点击另一敌人立即切换攻击, 旧目标出手不覆盖点击命令
var switch_step := 0
var switch_t := 0.0
var switch_a: Dictionary = {}
var switch_b: Dictionary = {}
var switch_attacks0 := 0
var switch_dist0 := 0.0
func switch_test_update(delta: float) -> void:
	switch_t += delta
	match switch_step:
		0:
			if switch_t > 0.5:
				start_3v3()
				switch_a = hero_e["target"]
				for e in entities:
					if int(e.get("team", 1)) != 0 and e != switch_a and not e.get("parked", false):
						switch_b = e
						break
				print("[switch] fighting A=", switch_a["name"], " will click B=", switch_b["name"])
				switch_step = 1
				switch_t = 0.0
		1:
			if switch_t > 1.5:
				# 真实点击路径: 屏幕坐标点 B 身上
				var sp := cam.unproject_position(
					(switch_b["rig"] as Rig).position + Vector3(0, 1.0, 0))
				handle_click(sp)
				switch_attacks0 = int(stats["hero_attacks"])
				switch_dist0 = (hero_e["rig"] as Rig).position.distance_to(
					(switch_b["rig"] as Rig).position)
				print("[switch] clicked B, hero target=",
					hero_e["target"]["name"] if hero_e.get("target", null) != null else "null",
					" dist=", snappedf(switch_dist0, 0.1))
				# 旧目标 A 立即出手锁定主角, 不应把目标抢回去
				auto_engage(hero_e, switch_a, "被锁定")
				switch_step = 2
				switch_t = 0.0
		2:
			if switch_t > 6.0:
				var cur: Dictionary = hero_e.get("target", {}) \
					if hero_e.get("target", null) != null else {}
				var dist := (hero_e["rig"] as Rig).position.distance_to(
					(switch_b["rig"] as Rig).position)
				var ok: bool = cur == switch_b and \
					(int(stats["hero_attacks"]) > switch_attacks0 or dist < switch_dist0 - 1.0)
				print("SWITCH_TEST ", "PASS" if ok else "FAIL",
					" target=", cur["name"] if not cur.is_empty() else "null",
					" want=", switch_b["name"],
					" attacks=", int(stats["hero_attacks"]) - switch_attacks0,
					" dist=", snappedf(switch_dist0, 0.1), "->", snappedf(dist, 0.1))
				get_tree().quit()

var retarget_dead: Dictionary = {}
var retarget_saw_recovery := false # 击倒后是否已等到收招结束(act清空)
var retarget_corpse_attacks := 0 # 收招结束后仍对尸体出招次数(应为0)
var retarget_wait_t := 0.0
func retarget_test_update(delta: float) -> void:
	# 时序对齐真实战斗 (Hao验收): 自动锁敌等当前收招结束才生效,
	# 测试先等 act 清空(收招结束)再断言换锁, 不抢跑假等;
	# 同时全程监控收招结束后是否还对已倒下目标出招。
	retarget_t += delta
	# 尸体出招监控: 收招结束(act曾清空)后再出现 foe=已倒下者的攻击=违规
	if not retarget_dead.is_empty():
		var act_now: Dictionary = hero_e["act"]
		if act_now.is_empty():
			retarget_saw_recovery = true
		elif retarget_saw_recovery and str(act_now.get("type", "")) == "attack" \
				and act_now.get("foe", null) == retarget_dead:
			retarget_corpse_attacks += 1
			retarget_saw_recovery = false # 同一招只计一次
	match retarget_step:
		0:
			if retarget_t > 0.5:
				base_time_scale = 2.5
				Engine.time_scale = 2.5
				start_3v3()
				retarget_step = 1
				retarget_t = 0.0
		1, 2, 3:
			# 在主角收招中途(act attack已过命中点)击倒目标, 验证
			# 换锁等收招结束即刻生效; 2.5s等不到收招则act空时击倒
			var act_k := 0.0
			if str(hero_e["act"].get("type", "")) == "attack":
				act_k = float(hero_e["act"].get("t", 0.0)) / maxf(float(hero_e["act"].get("dur", 1.0)), 0.01)
			if retarget_t > 0.6 and (act_k > 0.55 or (retarget_t > 2.5 and hero_e["act"].is_empty())):
				var cur: Dictionary = hero_e.get("target", {}) if hero_e.get("target", null) != null else {}
				if cur.is_empty() or cur["dead"]:
					retarget_log.append("step%d_no_live_target" % retarget_step)
					retarget_step = 9
					retarget_t = 0.0
				else:
					var dead_name: String = cur["name"]
					hurt(cur, 9999.0, (hero_e["rig"] as Rig).position, 0.48, hero_e)
					cur["respawn_t"] = 999.0
					retarget_dead = cur
					retarget_saw_recovery = hero_e["act"].is_empty()
					retarget_log.append("killed_" + dead_name + "_actk=%.2f" % act_k)
					retarget_step += 10 # 进入等待换锁步 (11/12/13)
					retarget_t = 0.0
			elif retarget_t > 6.0:
				retarget_log.append("step%d_recovery_timeout" % retarget_step)
				retarget_step = 9
				retarget_t = 0.0
		11, 12, 13:
			# 等收招结束(act清空)后断言: 已换锁活目标或(无目标)待机,
			# 且目标不是刚倒下的尸体; 超时3s未换锁=FAIL
			var cur2: Dictionary = hero_e.get("target", {}) if hero_e.get("target", null) != null else {}
			var retargeted: bool = (not cur2.is_empty() and not cur2["dead"]) \
				or (cur2.is_empty() and hero_e["state"] == "idle")
			if retarget_saw_recovery and retargeted and cur2 != retarget_dead:
				retarget_log.append("retargeted_to_" + ("idle" if cur2.is_empty() else cur2["name"])
					+ "_wait=%.2fs" % retarget_t)
				retarget_step = retarget_step - 9 # 11->2, 12->3, 13->4
				retarget_t = 0.0
			elif retarget_t > 3.0:
				retarget_log.append("step%d_retarget_timeout target=%s state=%s" % [
					retarget_step, "null" if cur2.is_empty() else cur2["name"], hero_e["state"]])
				retarget_step = 9
				retarget_t = 0.0
		4:
			if retarget_t > 1.2: # 全清后多观察1.2s, 确认不对尸体补刀
				var cur3: Dictionary = hero_e.get("target", {}) if hero_e.get("target", null) != null else {}
				var ok: bool = retarget_log.size() == 6 and cur3.is_empty() \
					and hero_e["state"] == "idle" and retarget_corpse_attacks == 0
				print("RETARGET_TEST ", "PASS" if ok else "FAIL", " log=", retarget_log,
					" hero_state=", hero_e["state"],
					" target=", "null" if cur3.is_empty() else cur3["name"],
					" corpse_attacks=", retarget_corpse_attacks)
				get_tree().quit()
		9:
			print("RETARGET_TEST FAIL log=", retarget_log, " hero_state=", hero_e["state"],
				" corpse_attacks=", retarget_corpse_attacks)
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


# ---------- v0.12fix5 演示: 六武器逐把出招近景 (穿模/头随身验证) ----------
var demofix5_step := -1
var demofix5_t := 0.0
const DEMOFIX5_SEQ := [["spear", "电弧突刺"], ["katana", "切落"], ["daggers", "旋身双刃"],
	["great", "裂地横扫"], ["single", "飞身刺"], ["shield", "回旋砍"]]
func demofix5_update(delta: float) -> void:
	demofix5_t += delta
	if demofix5_step < 0:
		if demofix5_t < 0.5:
			return
		hero_prof = 2
		enemy_prof = 2
		stance = "进攻"
		set_zoom(1.75)
		demofix5_step = 0
		demofix5_t = 99.0
	if demofix5_t > 3.4:
		if demofix5_step >= DEMOFIX5_SEQ.size():
			print("DEMOFIX5_DONE attacks=", stats["hero_attacks"])
			get_tree().quit()
			return
		var seq: Array = DEMOFIX5_SEQ[demofix5_step]
		switch_weapon(seq[0], true)
		(hero_e["rig"] as Rig).position = Vector3(-0.6, 0, 0.6)
		(hero_e["rig"] as Rig).rotation.y = 1.25
		(entities[1]["rig"] as Rig).position = Vector3(1.5, 0, -0.2)
		(entities[2]["rig"] as Rig).position = Vector3(-16.0, 0, 6.0)
		hero_e["hp"] = 9999.0; hero_e["maxhp"] = 9999.0
		entities[1]["hp"] = 9999.0; entities[1]["maxhp"] = 9999.0
		entities[1]["aggro"] = true
		entities[1]["cool"] = 1.4
		hero_e["cool"] = 0.0
		hero_e["act"] = {}
		hero_e["draw_k"] = 1.0
		cmd_attack(entities[1])
		demofix5_step += 1
		demofix5_t = 0.0
	elif demofix5_step >= 1 and demofix5_step <= DEMOFIX5_SEQ.size():
		if hero_e["act"].is_empty():
			force_move_name = DEMOFIX5_SEQ[demofix5_step - 1][1]
			hero_e["cool"] = minf(float(hero_e["cool"]), 0.25)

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
	update_clock(delta) # P4-A 世界时钟(对话暂停/测试冻结)
	update_ambience(delta) # S1 环境音声场/渐变/ducking
	update_music(delta) # S2 动态音乐状态机
	if mus_demo:
		mus_demo_update(delta)
	if amb_demo:
		amb_demo_update(delta)
	if amb_test:
		amb_test_update(delta)
	# P2-5 生存真实衰减: 饥饿约25分钟耗尽, 疲劳活动消耗, 义体自然冷却
	if not hero_e.is_empty() and not hero_e["dead"]:
		hunger = clampf(hunger - delta * 0.067, 0.0, 100.0)
		var act_now: bool = hero_e["state"] in ["move", "combat", "loot"]
		fatigue = clampf(fatigue - delta * (0.055 if act_now else 0.018), 0.0, 100.0)
		cyber_heat = clampf(cyber_heat - delta * 6.0, 0.0, 100.0)
	if demo07:
		demo07_update(delta)
	if demo08:
		demo08_update(delta)
	if demoguard:
		demoguard_update(delta)
	if demowalk:
		demowalk_update(delta)
	if demodeath:
		demodeath_update(delta)
	if retarget_test:
		retarget_test_update(delta)
	if exit_test:
		exit_test_update(delta)
	if map_test:
		map_test_update(delta)
	if switch_test:
		switch_test_update(delta)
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
	if democourt:
		democourt_update(delta)
	if gap_test:
		gap_test_update(delta)
	if demo3v3:
		demo3v3_update(delta)
	if demofix5:
		demofix5_update(delta)
	var sub_n := clampi(int(ceil(delta / 0.05)), 1, 6)
	var sub_d := delta / float(sub_n)
	for _sub in range(sub_n):
		for e in entities:
			update_entity(e, sub_d)
		separate_bodies()
		for n in npcs:
			update_npc(n, sub_d)
		separate_npcs()
	update_npc_name_labels()
	if smoke_bbq:
		# 串燒青烟不定时: 约7s周期飘3.5s停3.5s, 微量克制
		smoke_bbq.emitting = shop_is_open("bbq") and fmod(game_t, 7.0) < 3.6
	if demostalls and game_t > 9.0:
		print("STALLS_DEMO_DONE keepers=5")
		get_tree().quit()
	update_floaters(delta)
	# v0.7 遮挡淡化 + 灯光剔除 + 到店自动开菜单
	update_occluders(delta)
	light_cull_t -= delta
	if light_cull_t <= 0.0:
		light_cull_t = 0.4
		update_light_culling()
	if pending_container != "" and crime_panel_mode == "":
		var pc := container_by_id(pending_container)
		if not pc.is_empty() and (hero_e["rig"] as Rig).position.distance_to(pc["pos"]) < 2.3:
			open_container(pc)
		elif hero_e["state"] == "idle":
			pending_container = ""
	if pending_interact != "" and shop_open_id == "" and not dlg_open:
		for ip in interact_points:
			if ip["id"] == pending_interact:
				var hp2: Vector3 = (hero_e["rig"] as Rig).position
				if hp2.distance_to(ip["pos"]) < 1.8: # v0.9 真走到店前才开菜单
					pending_interact = ""
					if SHOP_DIALOGUE.has(ip["id"]):
						open_dialogue(SHOP_DIALOGUE[ip["id"]])
					else:
						open_shop(ip["id"])
				elif hero_e["state"] == "idle":
					pending_interact = ""
	if pending_npc_trigger != "" and not dlg_open and shop_open_id == "":
		var hp2b: Vector3 = (hero_e["rig"] as Rig).position
		if hp2b.distance_to(pending_npc_pos) < 3.6:
			var trig2 := pending_npc_trigger
			pending_npc_trigger = ""
			if trig2 in ["npc:guard", "npc:warehouse_guard"] and crime_guard_knows(trig2):
				open_crime_warn()
			else:
				open_dialogue(trig2)
		elif hero_e["state"] == "idle":
			pending_npc_trigger = ""
	update_container_markers() # 货箱白点慢闪
	update_crime(delta) # P4-B 治安状态机
	update_conflict(delta) # P4-C1 独立街区冲突 (不在场也真实推进)
	update_rumor(delta) # P4-C2 传闻传播/淡忘/回报 (低频)
	update_quest_battle() # P3-3 胜/撤自动判定 + 结果分支自动打开
	# P3-3 武器店前广场争端提示: 靠近未解决时提醒点人物交谈(不自动打断)
	alley_hint_cd = maxf(0.0, alley_hint_cd - delta)
	if alley_hint_cd <= 0.0 and dlg != null and not dlg_open \
			and quest_battle.is_empty() and not encounter_results.has("alley_brawl") \
			and not dlg.flags.has("alley_resolved") \
			and not dlg.flags.has("alley_skipped") \
			and (hero_e["rig"] as Rig).position.distance_to(ALLEY_ARENA) < 7.0:
		log_msg("武器店前有人争执，点他们可以介入，也可以绕开")
		alley_hint_cd = 25.0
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
	hero_ring.position = hp3 + Vector3(0, 0.10, 0)
	var want := Vector3(clampf(hp3.x, -64.0, 36.0), 0.6, clampf(hp3.z, -46.0, 28.0)) + cam_pan
	if shot_mode == "":
		cam_target = cam_target.lerp(want, clampf(delta * 3.2, 0, 1))
	set_camera(cam_target, cam_ortho)
	refresh_hud()
	# P2-2/P2-3 节流更新: 小地图10Hz重绘, 店铺发现2Hz, 存档脏写2s合并
	map_tick -= delta
	if map_tick <= 0.0:
		map_tick = 0.1
		if minimap_view:
			refresh_map_data(minimap_view)
		if fullmap_panel and fullmap_panel.visible and fullmap_view:
			refresh_map_data(fullmap_view)
	discover_tick -= delta
	if discover_tick <= 0.0:
		discover_tick = 0.5
		check_shop_discovery()
	if not is_test_run() and shot_mode == "":
		update_street_replenish(delta)
		autosave_tick -= delta
		if autosave_tick <= 0.0:
			autosave_tick = 10.0
			save_dirty = true # 定时自动存档(坐标/时间/仇恨)
	if save_dirty:
		save_tick -= delta
		if save_tick <= 0.0:
			save_tick = 2.0
			save_game()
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


# ---------- 双出口验收 (Hao ddd1324): 单次真实点击到达出口并返回 ----------
# 出口 = EXIT_POINTS (±19.5, 24.8); 旧 collide z<=22.7 时到不了。
# 每出口: 诊所门口单次点击出口 -> 等自动到达(dist<1.1且idle)
# -> 单次点击返回诊所 -> 等到达。记录 dist/耗时, 超时40s(游戏时)FAIL。
func exit_test_update(delta: float) -> void:
	exit_t += delta
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	match exit_step:
		0:
			if exit_t > 0.4:
				base_time_scale = 5.0
				Engine.time_scale = 5.0
				unlock_audio()
				_v09_park_enemies()
				for i in range(1, entities.size()):
					entities[i]["parked"] = true # 出口路线不被敌人打断
				hero_e["hp"] = 999.0
				(hero_e["rig"] as Rig).position = V09_CLINIC
				hero_e["state"] = "idle"
				hero_e["act"] = {}
				exit_log.append("bounds=%s collide_z_max=%.2f exits=%s" % [
					str(WORLD_BOUNDS), WORLD_BOUNDS.end.y - NAV_RADIUS, str(EXIT_POINTS)])
				exit_i = 0
				exit_step = 1
				exit_t = 0.0
		1: # 单次点击出口
			var dest: Vector3 = EXIT_POINTS[exit_i]
			var sp := _v09_click_world(dest)
			exit_mark = {"t0": game_t, "dest": dest}
			exit_log.append("exit%d click=(%.0f,%.0f) from=(%.1f,%.1f) dest=(%.1f,%.1f) path_pts=%d state=%s" % [
				exit_i, sp.x, sp.y, hp.x, hp.z, dest.x, dest.z,
				(hero_e.get("path", []) as Array).size(), hero_e["state"]])
			exit_step = 2
			exit_t = 0.0
		2:
			var dest2: Vector3 = EXIT_POINTS[exit_i]
			var arrived: bool = hp.distance_to(dest2) < 1.1 and hero_e["state"] == "idle"
			if arrived or exit_t > 40.0:
				exit_log.append("exit%d %s end=(%.1f,%.1f) dist=%.2f time=%.1fs" % [
					exit_i, "PASS" if arrived else "FAIL", hp.x, hp.z,
					hp.distance_to(dest2), game_t - float(exit_mark["t0"])])
				exit_step = 3
				exit_t = 0.0
		3: # 单次点击返回诊所
			var sp2 := _v09_click_world(V09_CLINIC)
			exit_mark = {"t0": game_t}
			exit_log.append("return%d click=(%.0f,%.0f) from=(%.1f,%.1f) path_pts=%d" % [
				exit_i, sp2.x, sp2.y, hp.x, hp.z,
				(hero_e.get("path", []) as Array).size()])
			exit_step = 4
			exit_t = 0.0
		4:
			var arrived2: bool = hp.distance_to(V09_CLINIC) < 1.1 and hero_e["state"] == "idle"
			if arrived2 or exit_t > 40.0:
				exit_log.append("return%d %s end=(%.1f,%.1f) dist=%.2f time=%.1fs" % [
					exit_i, "PASS" if arrived2 else "FAIL", hp.x, hp.z,
					hp.distance_to(V09_CLINIC), game_t - float(exit_mark["t0"])])
				exit_i += 1
				exit_step = 1 if exit_i < EXIT_POINTS.size() else 5
				exit_t = 0.0
		5:
			var all_pass := true
			for line in exit_log:
				if "FAIL" in str(line):
					all_pass = false
			print("EXIT_TEST ", "PASS" if all_pass else "FAIL", " ", " | ".join(exit_log))
			get_tree().quit()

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
	["exit_w", "西街口出口", Vector3(-19.5, 0, 24.8)],
	["exit_e", "东街口出口", Vector3(19.5, 0, 24.8)],
]

func _v09_click_world(world: Vector3, click_h := 0.0) -> Vector2:
	# 玩家视角: 先把镜头平移到目标附近 (等同拖动平移), 再点屏幕坐标
	cam_pan = Vector3(world.x, 0, world.z) - Vector3(
		clampf((hero_e["rig"] as Rig).position.x, -64.0, 31.0), 0,
		clampf((hero_e["rig"] as Rig).position.z, -46.0, 19.0))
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
				arrived = shop_open_id == route2[0] or dlg_open # P3-2 到店先开对话
			else:
				arrived = hp.distance_to(dest2) < 1.1 and hero_e["state"] == "idle"
			if arrived or v09_t > 40.0:
				var ok: bool = arrived and hp.distance_to(dest2) < 3.0
				v09_log.append("route %s %s end=(%.1f,%.1f) dist=%.2f time=%.1fs shop_open=%s" % [
					route2[0], "PASS" if ok else "FAIL", hp.x, hp.z,
					hp.distance_to(dest2), game_t - float(v09_mark["t0"]), shop_open_id])
				if shop_open_id != "":
					close_shop() # 到达后关菜单 (等同玩家点关闭), 不参与到达
				if dlg_open:
					close_dialogue()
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
	["clinic", Vector3(6.8, 0, -2.6)],
	["plaza-w", Vector3(-8.0, 0, 4.5)],
	["w-hotel", Vector3(-24.0, 0, 2.5)],
	["w-pawn", Vector3(-24.0, 0, -4.0)],
	["w-weapon", Vector3(-24.0, 0, -10.5)],
	["nw", Vector3(-19.5, 0, -17.0)],
	["court", Vector3(-50.0, 0, -40.0)],
	["nw2", Vector3(-19.5, 0, -17.0)],
	["n-mid", Vector3(0.0, 0, -17.0)],
	["bar", Vector3(17.5, 0, -21.6)],
	["arena", Vector3(25.0, 0, -14.0)],
	["e-mid", Vector3(19.5, 0, -4.0)],
	["cyber", Vector3(25.0, 0, 13.0)],
	["s-mid", Vector3(0.0, 0, 14.5)],
	["ruins-in", Vector3(-34.0, 0, 21.5)],
	["sw", Vector3(-19.5, 0, 14.5)],
	["clinic2", Vector3(6.8, 0, -2.6)],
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
	# 东南相机: 屏幕右地面方向=东北(0.707,0,-0.707), 屏幕上=西北
	# (-0.707,0,-0.707)。右下拖: cam_pan 沿 -右 +上(场景跟手右下)。
	# 旧测试用西南相机向量, 与旧bug同错故未发现方向转90°。
	var right := Vector3(0.707, 0, -0.707)
	var up_g := Vector3(-0.707, 0, -0.707)
	var pan_ok: bool = pan_delta.dot(-right) > 0.3 and pan_delta.dot(up_g) > 0.15 \
		and absf(pan_delta.dot(right)) < absf(pan_delta.dot(up_g)) + 1.2
	out.append("touch_pan delta=(%.2f,%.2f) follow=%s" % [pan_delta.x, pan_delta.z, "PASS" if pan_ok else "FAIL"])
	# 拖动后相机角度不变: basis 与固定45°等距一致, 只平移
	set_camera(cam_target, cam_ortho)
	var basis_z := cam.global_transform.basis.z
	var angle_ok: bool = absf(basis_z.x - 0.569) < 0.02 \
		and absf(basis_z.y - 0.593) < 0.02 and absf(basis_z.z - 0.569) < 0.02
	out.append("touch_pan_angle z=(%.3f,%.3f,%.3f) %s" % [basis_z.x, basis_z.y,
		basis_z.z, "PASS" if angle_ok else "FAIL"])
	# 拖过限幅不跳变: cam_target 与 cam_pan 同步限幅
	cam_pan = Vector3(31.9, 0, 0)
	cam_target = Vector3(31.9, 0.6, 0)
	pan_by_screen(Vector2(-4000, 0))
	var clamp_ok: bool = cam_pan.x <= 32.01 and absf(cam_target.x - cam_pan.x) < 0.01
	out.append("touch_pan_clamp pan_x=%.2f target_x=%.2f %s" % [cam_pan.x,
		cam_target.x, "PASS" if clamp_ok else "FAIL"])
	# 松手不回弹 (pan1 为松手前量, 上面限幅检查已重置故只查状态机复位)
	out.append("touch_release mode=%s pan_kept=%s" % [touch_mode, "PASS" if touch_mode == "none" else "FAIL"])
	reset_camera()
	cam_target = Vector3(0, 0.6, 0)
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
			var arena_spots := [Vector3(20.0, 0, -14.0), Vector3(18.8, 0, -17.0), Vector3(18.8, 0, -11.0),
				Vector3(30.0, 0, -14.0), Vector3(31.2, 0, -17.0), Vector3(31.2, 0, -11.0)]
			for ai in range(mini(entities.size(), arena_spots.size())):
				(entities[ai]["rig"] as Rig).position = arena_spots[ai]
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
				_v09_click_world(Vector3(-34.0, 0, 21.5)) # 点废墟院落撤退
				cam_pan = Vector3.ZERO
				v10_step = 5
				v10_t = 0.0
		5:
			if hero_e["state"] in ["idle", "combat"] and hp.distance_to(Vector3(-34.0, 0, 21.5)) > 3.0:
				_v09_click_world(Vector3(-34.0, 0, 21.5))
				cam_pan = Vector3.ZERO
			if v10_t > 60.0:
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
	if shop_menu and shop_menu.visible:
		close_shop() # 演示路线经店门口开菜单时自动关, 不卡录像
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

## Hao楼缝封死验收: 真实点击巷内点(应停巷口外)+点击楼后北街(应绕行到达)
## 全程采样: 主角中心不得进入封死矩形 x[-5.3,-3.8] z[-10.8,-4.9]
func gap_test_update(delta: float) -> void:
	if shop_menu and shop_menu.visible:
		close_shop()
	gap_t += delta
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	if hp.x > -5.3 and hp.x < -3.8 and hp.z > -10.8 and hp.z < -4.9:
		gap_entered = true
	if hp.x > -5.6 and hp.x < -3.5:
		gap_min_z = minf(gap_min_z, hp.z)
	match gap_step:
		0:
			if gap_t > 0.5:
				unlock_audio()
				_park_all_foes()
				hero_e["hp"] = 999.0
				(hero_e["rig"] as Rig).position = Vector3(-4.15, 0, -1.0)
				base_time_scale = 5.0
				Engine.time_scale = 5.0
				gap_step = 1
				gap_t = 0.0
		1:
			_v09_click_world(Vector3(-4.55, 0, -8.0)) # 直接点进巷内
			cam_pan = Vector3.ZERO
			print("GAP_CLICK_INTO_GAP from=", hp)
			gap_step = 2
			gap_t = 0.0
		2:
			if (hero_e["state"] == "idle" and gap_t > 2.0) or gap_t > 30.0:
				print("GAP_STOPPED pos=", hp, " entered=", gap_entered, " corridor_min_z=", gap_min_z)
				gap_step = 3
				gap_t = 0.0
		3:
			_v09_click_world(Vector3(-4.55, 0, -14.0)) # 点楼后北街, 必须绕行
			cam_pan = Vector3.ZERO
			print("GAP_CLICK_BEHIND from=", hp, " path_pts=", (hero_e.get("path", []) as Array).size())
			gap_step = 4
			gap_t = 0.0
		4:
			var arrived: bool = hp.distance_to(Vector3(-4.55, 0, -14.0)) < 1.6 and hero_e["state"] == "idle"
			if arrived or gap_t > 90.0:
				var ok: bool = arrived and not gap_entered
				print("GAP_TEST ", "PASS" if ok else "FAIL", " arrived=", arrived,
					" end=", hp, " entered_gap=", gap_entered, " corridor_min_z=", gap_min_z, " t=", gap_t)
				get_tree().quit()

## 篮球场步行可达录像: 小广场真实点击 -> 西北篮球场中心 -> 点击走回小广场
func democourt_update(delta: float) -> void:
	if shop_menu and shop_menu.visible:
		close_shop()
	democourt_t += delta
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	match democourt_step:
		0:
			if democourt_t > 0.5:
				unlock_audio()
				_park_all_foes()
				hero_e["hp"] = 999.0
				(hero_e["rig"] as Rig).position = Vector3(2.0, 0, 1.0) # 小广场起点
				base_time_scale = 3.0
				Engine.time_scale = 3.0
				democourt_step = 1
				democourt_t = 0.0
		1:
			_v09_click_world(Vector3(-50.0, 0, -40.0))
			cam_pan = Vector3.ZERO
			print("DEMOCOURT_CLICK_COURT from=", hp)
			democourt_step = 2
			democourt_t = 0.0
		2:
			if (hp.distance_to(Vector3(-50.0, 0, -40.0)) < 1.4 and hero_e["state"] == "idle") or democourt_t > 60.0:
				print("DEMOCOURT_ARRIVED_COURT pos=", hp, " t=", democourt_t)
				democourt_step = 3
				democourt_t = 0.0
		3:
			if democourt_t > 1.0:
				_v09_click_world(Vector3(2.0, 0, 1.0))
				cam_pan = Vector3.ZERO
				print("DEMOCOURT_CLICK_PLAZA from=", hp)
				democourt_step = 4
				democourt_t = 0.0
		4:
			if (hp.distance_to(Vector3(2.0, 0, 1.0)) < 1.4 and hero_e["state"] == "idle") or democourt_t > 60.0:
				print("DEMOCOURT_DONE pos=", hp, " t=", democourt_t)
				get_tree().quit()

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
				_v09_click_world(Vector3(-34.0, 0, 21.5))
				cam_pan = Vector3.ZERO
				print("DEMO3V3_RETREAT hero=", hp)
				demo3v3_step = 2
				demo3v3_t = 0.0
		2:
			if hero_e["state"] in ["idle", "combat"] and hp.distance_to(Vector3(-34.0, 0, 21.5)) > 3.0:
				_v09_click_world(Vector3(-34.0, 0, 21.5))
				cam_pan = Vector3.ZERO
			if demo3v3_t > 18.0 or (hp.distance_to(Vector3(-34.0, 0, 21.5)) < 2.0 and hero_e["state"] == "idle"):
				print("DEMO3V3_DONE hero=", hp, " t=", demo3v3_t)
				get_tree().quit()

# ---------- P3-1/P3-2 非线性对话 (DialogueManager + 阅读界面, 多地点 NPC) ----------
var dlg: RefCounted = null
var dlg_open := false
var dlg_panel: PanelContainer
var dlg_name: Label
var dlg_scroll: ScrollContainer
var dlg_lines_box: VBoxContainer
var dlg_choices_box: VBoxContainer
var dlg_mask_text := false # 截图打码: 文本以节点ID/占位显示, 不泄露剧情
var dlg_shop_btn: Button
var dlg_rumor_btn: Button # P4-C2 打听街区传闻 (现有对话界面内)
var dlg_open_shop_after := "" # 对话交易动作后打开的店铺菜单
const TRIGGER_PLACE := {"npc:doctor": "夜诊所", "npc:hong": "麵館",
	"npc:bbq": "串燒摊", "npc:drinks": "飲料摊", "npc:grocery": "雜貨摊",
	"npc:liquor": "酒水摊", "npc:supply": "補給摊", "npc:pawn": "當舖",
	"npc:repair": "修理摊／義體維修", "npc:weapon": "武器店",
	"npc:hotel": "旅館", "npc:bar": "酒吧", "npc:ling": "酒吧侧桌",
	"npc:musician": "酒吧电子琴", "region:alley_brawl": "武器店前广场",
	"npc:gang": "西街口", "region:cart": "西支路", "npc:qin": "西支路",
	"region:ruin": "西南废楼", "npc:liao": "西南废楼",
	"npc:wansheng": "西南废楼", "npc:warehouse_guard": "东北仓库",
	"npc:guard": "东街口", "region:assembly": "中央广场"}
const TRIGGER_SHOP := {"npc:doctor": "clinic", "npc:pawn": "pawn",
	"npc:weapon": "weapon", "npc:hotel": "hotel", "npc:bar": "bar",
	"npc:repair": "cyber", "npc:grocery": "grocery"}

func trigger_pos(trigger: String) -> Vector3:
	for n in npcs:
		if str(n.get("dlg_trigger", "")) == trigger:
			return (n["rig"] as Rig).position
	for ip in interact_points:
		if SHOP_DIALOGUE.get(ip["id"], "") == trigger:
			return ip["pos"]
	return Vector3.ZERO

# P3-2 日志目标: 跨地点/差事阶段生成, 小地图紫菱形标记, 到达交谈自动完成
func add_objective(id: String, text: String, trigger: String) -> void:
	for ob in objectives:
		if str(ob.get("id", "")) == id:
			return
	var tp := trigger_pos(trigger)
	objectives.append({"id": id, "text": text, "trigger": trigger,
		"pos": [tp.x, tp.z]})
	add_event("quest", "新目标：" + text, "obj:" + id)
	log_msg("日志目标：" + text)
	save_dirty = true

func complete_objectives(trigger: String) -> void:
	var kept: Array = []
	for ob in objectives:
		if str(ob.get("trigger", "")) != trigger:
			kept.append(ob)
	if kept.size() != objectives.size():
		objectives = kept
		save_dirty = true

# 跨三 NPC 差事阶段同步 (剧本 flag 驱动, 不写剧情文本):
# 诊所接差事 -> 修理取件/酒吧交付 (顺序自由) -> 回诊所结算
func sync_story_objectives() -> void:
	if dlg == null:
		return
	sync_chain_objectives()
	if not dlg.flags.has("medicine_job"):
		return
	var delivered: bool = dlg.flags.has("medicine_delivered")
	var paid: bool = dlg.flags.has("filter_paid")
	if delivered and paid:
		objectives = objectives.filter(func(ob: Dictionary) -> bool:
			return not str(ob.get("id", "")).begins_with("errand_"))
		if not dlg.flags.has("errand_done_logged"):
			dlg.flags["errand_done_logged"] = true
			add_event("quest", "任务完成：街区差事（跨三处人物）", "errand_done")
			add_clue("街区差事已完成，相关人物的关系与线索已记录。")
			gain_exp(12)
		save_dirty = true
		return
	if not delivered and int(dlg.quest_items.get("medicine_parcel", 0)) > 0:
		add_objective("errand_deliver", "前往酒吧侧桌交付物品", "npc:ling")
	if not paid and not dlg.flags.has("filter"):
		add_objective("errand_filter", "前往修理摊／義體維修取件", "npc:repair")
	if not paid and dlg.flags.has("filter"):
		add_objective("errand_return", "返回夜诊所结算差事", "npc:doctor")

# P3-4A 日志目标: 只显示玩家已知信息 (接了才出现, 不暴露隐藏路线)
func sync_chain_objectives() -> void:
	var f: Dictionary = dlg.flags
	if f.has("cart_job") and not f.has("cart_recovered"):
		add_objective("chain_cart", "前往西支路处理手推车的事", "region:cart")
	if f.has("cart_return_ready") and not f.has("cart_paid"):
		add_objective("chain_cart_return", "返回夜市回报手推车的事", "npc:hong")
	if f.has("gang_job") and not f.has("gang_paid") and not f.has("wansheng_evidence"):
		add_objective("chain_ruin", "前往西南废楼调查", "region:ruin")
	if f.has("gang_job") and f.has("wansheng_evidence") and not f.has("gang_paid"):
		add_objective("chain_gang_report", "回西街口回报调查结果", "npc:gang")
	if f.has("ruin_hint") and not f.has("gang_job") and not f.has("ledger_copy"):
		add_objective("chain_ruin_hint", "西南废楼也许值得一探", "region:ruin")
	# P3-4B 仓库/守卫: 只显示已知信息 (接了差事/拿到物品才出现)
	if f.has("guard_job") and not f.has("guard_paid") \
			and not f.has("warehouse_list"):
		add_objective("chain_warehouse", "前往东北仓库核查", "npc:warehouse_guard")
	if f.has("guard_job") and f.has("warehouse_list") and not f.has("guard_paid"):
		add_objective("chain_guard_report", "回东街口回报核查结果", "npc:guard")
	if f.has("lihui_badge") and not f.has("badge_returned"):
		add_objective("chain_badge", "把找到的证件交回仓库值守人", "npc:warehouse_guard")
	if f.has("warehouse_hint") and not f.has("guard_job") \
			and not f.has("warehouse_list"):
		add_objective("chain_warehouse_hint", "东北仓库也许值得一探", "npc:warehouse_guard")
	# P3-4C 结算: 拿到关键物品后才出现目标 (不提前暴露路线);
	# 结算后目标清理, 只留已知地点的收束走访
	if f.has("ledger_copy") and not f.has("resolution"):
		add_objective("chain_assembly", "带着关键物品前往中央广场处理结算", "region:assembly")
	if f.has("resolution"):
		objectives = objectives.filter(func(ob: Dictionary) -> bool:
			return str(ob.get("id", "")) != "chain_assembly")
		var after_map := {"ending_joint": ["npc:doctor", "seen_after_joint_clinic"],
			"ending_gang": ["npc:hong", "seen_after_gang_market"],
			"ending_guard": ["npc:hotel", "seen_after_guard_hotel"],
			"ending_sale": ["npc:pawn", "seen_after_sale_pawn"],
			"ending_burn": ["npc:bar", "seen_after_burn_bar"],
			"ending_delay": ["region:assembly", "seen_after_delay_street"]}
		for ek in after_map.keys():
			if f.has(ek) and not f.has(str(after_map[ek][1])):
				add_objective("chain_after", "结算之后去街区看看", str(after_map[ek][0]))

func dlg_result(encounter: String, outcome: String) -> bool:
	# P3-3: 只认实际战斗记录的结果, 无记录/不匹配一律 false
	return str(encounter_results.get(encounter, "")) == outcome

func dlg_money() -> int:
	return money

func dlg_add_money(amount: int) -> void:
	if amount > 0:
		add_money(amount) # 收入一半抵医疗债务 (P2 规则)
	else:
		money = maxi(0, money + amount)
	save_dirty = true

func dlg_bag_has(id: String) -> bool:
	return owns_item(id)

func dlg_bag_consume(id: String) -> void:
	consume_item(id, 1)

func dlg_can(kind: String) -> bool:
	match kind:
		"heal", "injured":
			if hero_e["bleed"] or float(hero_e["hp"]) < float(hero_e["maxhp"]):
				return true
			for k in wounds.keys():
				if float(wounds[k]) > 0.0:
					return true
			return false
		"debt_pay":
			return medical_debt > 0 and money > 0
	return false

func dlg_action(act: String) -> bool:
	# 白名单动作接 P2 真实系统 (欧元数值冻结): 诊所治疗/赊账/还债/账单
	match act:
		"clinic_heal", "clinic_credit":
			# P2 恢复生命档: €30 回100血并止血; heal 先付现金不足进债务,
			# credit 明确赊账 (同一 pay_medical 债务系统)
			pay_medical(30)
			hero_e["bleed"] = false
			hero_e["hp"] = minf(float(hero_e["maxhp"]), float(hero_e["hp"]) + 100.0)
			log_msg("诊所治疗完成：止血·生命 %d/%d（€30）" % [int(hero_e["hp"]), int(hero_e["maxhp"])])
			add_event("trade", "诊所治疗", "clinic_heal", 30.0)
			save_dirty = true
			refresh_hud()
			return true
		"pay_clinic_debt":
			var pay := mini(money, medical_debt)
			if pay <= 0:
				return false
			money -= pay
			medical_debt -= pay
			log_msg("偿还医疗债务 €%d，剩余欠 €%d" % [pay, medical_debt])
			save_dirty = true
			refresh_hud()
			return true
		"show_debt":
			log_msg("医疗账单：现欠 €%d（无息，收入自动抵扣一半）" % medical_debt)
			return true
		"meal": # 费用已由选项 money 效果扣除 (剧本价)
			hunger = clampf(hunger + 45.0, 0.0, 100.0)
			hero_e["hp"] = minf(float(hero_e["maxhp"]), float(hero_e["hp"]) + 15.0)
			log_msg("吃了一餐（饥饿 %d）" % int(hunger))
			save_dirty = true
			refresh_hud()
			return true
		"drink":
			hunger = clampf(hunger + 10.0, 0.0, 100.0)
			fatigue = clampf(fatigue + 6.0, 0.0, 100.0)
			log_msg("喝了饮料（饥饿 %d · 疲劳 %d）" % [int(hunger), int(fatigue)])
			save_dirty = true
			refresh_hud()
			return true
		"drink_alcohol":
			hero_e["hp"] = minf(float(hero_e["maxhp"]), float(hero_e["hp"]) + 20.0)
			fatigue = clampf(fatigue - 4.0, 0.0, 100.0)
			hunger = clampf(hunger + 5.0, 0.0, 100.0)
			log_msg("喝了一杯（生命 %d/%d）" % [int(hero_e["hp"]), int(hero_e["maxhp"])])
			save_dirty = true
			refresh_hud()
			return true
		"bandage": # 费用已由选项扣除, 绷带真实入包
			add_item("bandage", 1)
			log_msg("买了绷带 ×1（背包共 %d）" % item_count("bandage"))
			save_dirty = true
			refresh_hud()
			return true
		"trade_grocery":
			dlg_open_shop_after = "grocery"
			return true
		"trade_pawn":
			dlg_open_shop_after = "pawn"
			return true
		"trade_repair":
			dlg_open_shop_after = "cyber"
			return true
		"trade_weapon":
			dlg_open_shop_after = "weapon"
			return true
		"hotel_sleep": # 剧本价 €18: 疲劳全恢复+回50%生命+伤势-20, 不止血
			if money < 18:
				log_msg("欧元不足，住宿需 €18")
				return false
			money -= 18
			fatigue = 100.0
			hero_e["hp"] = minf(float(hero_e["maxhp"]),
				float(hero_e["hp"]) + float(hero_e["maxhp"]) * 0.5)
			heal_wounds(20.0)
			if not schedule_frozen():
				advance_to_next_morning() # P4-A 睡到次日07:00
				snap_schedules()
			log_msg("在旅館睡了一晚（€18，%s，疲劳恢复；出血需去夜诊所）" % world_clock_text())
			add_event("trade", "旅館住宿 €18", "hotel_sleep", 18.0)
			save_dirty = true
			refresh_hud()
			return true
		"resolve_joint", "resolve_gang", "resolve_guard", \
				"resolve_sale", "resolve_burn", "resolve_delay":
			# P3-4C 结算一次性动作: 关系/金钱/flag 由剧本效果结算
			# (收入抵医疗债务照旧), 这里记录事件/线索并同步世界状态;
			# 结算后街区自由探索交易休息, 不强制结束
			add_event("quest", "第一章主线已结算", act, 1.0)
			add_clue("第一章主线已结算，街区仍可自由探索、交易与休息。")
			log_msg("第一章主线已结算（街区仍可自由探索）")
			save_dirty = true
			refresh_hud()
			return true
	return false

func build_dialogue_ui(root: Control) -> void:
	dlg_panel = PanelContainer.new()
	dlg_panel.anchor_left = 0.5; dlg_panel.anchor_right = 0.5
	dlg_panel.anchor_top = 1.0; dlg_panel.anchor_bottom = 1.0
	dlg_panel.position = Vector2(-340, -480)
	dlg_panel.size = Vector2(680, 460)
	dlg_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.06, 0.08, 0.94)
	sb.border_color = Color(0.35, 0.90, 0.86, 0.45)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(18)
	dlg_panel.add_theme_stylebox_override("panel", sb)
	root.add_child(dlg_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	dlg_panel.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	dlg_name = Label.new()
	dlg_name.add_theme_font_override("font", font)
	dlg_name.add_theme_font_size_override("font_size", 24)
	dlg_name.add_theme_color_override("font_color", Color(0.55, 0.98, 0.94))
	dlg_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(dlg_name)
	dlg_shop_btn = Button.new()
	dlg_shop_btn.text = "治疗菜单"
	dlg_shop_btn.custom_minimum_size = Vector2(110, 40)
	dlg_shop_btn.add_theme_font_override("font", font)
	dlg_shop_btn.add_theme_font_size_override("font_size", 17)
	dlg_shop_btn.focus_mode = Control.FOCUS_NONE
	dlg_shop_btn.pressed.connect(func() -> void:
		var shop_id := str(TRIGGER_SHOP.get(dlg.current_trigger, ""))
		close_dialogue()
		if shop_id != "":
			open_shop(shop_id))
	head.add_child(dlg_shop_btn)
	dlg_rumor_btn = Button.new()
	dlg_rumor_btn.text = "打听消息"
	dlg_rumor_btn.custom_minimum_size = Vector2(110, 40)
	dlg_rumor_btn.add_theme_font_override("font", font)
	dlg_rumor_btn.add_theme_font_size_override("font_size", 17)
	dlg_rumor_btn.focus_mode = Control.FOCUS_NONE
	dlg_rumor_btn.pressed.connect(func() -> void: rumor_talk_pressed())
	head.add_child(dlg_rumor_btn)
	var leave_b := Button.new()
	leave_b.text = "离开"
	leave_b.custom_minimum_size = Vector2(84, 40)
	leave_b.add_theme_font_override("font", font)
	leave_b.add_theme_font_size_override("font_size", 17)
	leave_b.focus_mode = Control.FOCUS_NONE
	leave_b.pressed.connect(func() -> void: close_dialogue())
	head.add_child(leave_b)
	dlg_scroll = ScrollContainer.new()
	dlg_scroll.custom_minimum_size = Vector2(644, 150)
	dlg_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dlg_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(dlg_scroll)
	dlg_lines_box = VBoxContainer.new()
	dlg_lines_box.add_theme_constant_override("separation", 6)
	dlg_lines_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dlg_scroll.add_child(dlg_lines_box)
	_register_touch_scroll(dlg_scroll)
	var choice_scroll := ScrollContainer.new()
	choice_scroll.custom_minimum_size = Vector2(644, 196)
	choice_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(choice_scroll)
	dlg_choices_box = VBoxContainer.new()
	dlg_choices_box.add_theme_constant_override("separation", 6)
	dlg_choices_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choice_scroll.add_child(dlg_choices_box)

const TRIGGER_STALL := {"npc:bbq": "bbq", "npc:hong": "noodle",
	"npc:supply": "supply", "npc:liquor": "liquor", "npc:drinks": "drinks"}
func open_dialogue(trigger: String) -> void:
	if dlg == null:
		return
	# P4-A 关门门控: 商铺/摊位关门不能交易对话; 豁免=未完成对话续接
	# 或日志目标指向该人物(剧情必要, 防作息卡死任务)
	var gate_shop := str(TRIGGER_SHOP.get(trigger, TRIGGER_STALL.get(trigger, "")))
	if gate_shop != "" and not shop_is_open(gate_shop) \
			and dlg.pending_node == "" \
			and not objectives.any(func(ob: Dictionary) -> bool:
				return str(ob.get("trigger", "")) == trigger):
		log_msg(shop_closed_msg(gate_shop))
		spawn_float(hero_e, "已关门", Color(0.95, 0.75, 0.45))
		return
	var node_id: String = dlg.entry_node(trigger)
	if node_id == "" and trigger == "npc:warehouse_guard":
		node_id = "warehouse_entry" # manifest region:warehouse 入口, 值守人实体触发
	if node_id == "" and trigger == "region:assembly" and dlg != null \
			and dlg.flags.has("ending_delay") \
			and not dlg.flags.has("seen_after_delay_street"):
		node_id = "after_delay_street" # manifest event:delay_after 收束
		dlg.flags["seen_after_delay_street"] = true
	if node_id == "":
		var fallback := str(TRIGGER_SHOP.get(trigger, ""))
		if fallback != "":
			open_shop(fallback)
		return
	pending_interact = ""
	pending_npc_trigger = ""
	var shop_id := str(TRIGGER_SHOP.get(trigger, ""))
	if shop_id != "":
		mark_shop_discovered(shop_id, false)
	complete_objectives(trigger) # 到达交谈地点, 日志目标完成
	dlg.mark_entry_shown(trigger, node_id)
	dlg.start(node_id, trigger)
	dlg_open = true
	dlg_panel.visible = true
	if dlg_shop_btn:
		dlg_shop_btn.visible = shop_id != ""
		dlg_shop_btn.text = "治疗菜单" if trigger == "npc:doctor" else "交易/服务"
	unlock_audio()
	play_sfx("ui", -9.0, 1.0)
	refresh_dialogue()

func open_clinic_dialogue() -> void:
	open_dialogue("npc:doctor")

func close_dialogue() -> void:
	dlg_open = false
	if dlg_panel:
		dlg_panel.visible = false
	if dlg != null:
		dlg.end_session()
	save_dirty = true
	play_sfx("ui", -12.0, 0.9)

# P4-C2 打听消息: 在现有对话滚动区追加职业短对白, 不推进主线节点
func rumor_talk_pressed() -> void:
	if dlg == null or not dlg_open:
		return
	var trigger := str(dlg.current_trigger)
	var who := npc_by_key(trigger)
	var speaker := npc_display_name(who) if not who.is_empty() else "对方"
	for line in rumor_talk_lines(trigger):
		var lab := Label.new()
		lab.text = "［传闻］" if dlg_mask_text else "%s：%s" % [speaker, line]
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lab.custom_minimum_size = Vector2(620, 0)
		lab.add_theme_font_override("font", font)
		lab.add_theme_font_size_override("font_size", 18)
		lab.add_theme_color_override("font_color", Color(0.98, 0.90, 0.70))
		dlg_lines_box.add_child(lab)
	play_sfx("ui", -9.0, 1.05)
	await get_tree().process_frame
	if dlg_scroll:
		dlg_scroll.scroll_vertical = int(dlg_scroll.get_v_scroll_bar().max_value)

func refresh_dialogue() -> void:
	if dlg == null:
		return
	var node: Dictionary = dlg.current_node()
	dlg_name.text = "对话人物" if dlg_mask_text else str(node.get("character", "")) \
		+ rumor_attitude_tag(str(dlg.current_trigger)) # P4-C2 称呼态度
	if dlg_rumor_btn:
		dlg_rumor_btn.visible = rumor_is_spreader(str(dlg.current_trigger)) \
			or not rumor_mem_of(str(dlg.current_trigger)).is_empty()
	for ch in dlg_lines_box.get_children():
		ch.queue_free()
	# 历史可回滚: 已读段落全部在滚动区 (触屏拖动滚动), 当前节点段落高亮
	var hist: Array = dlg.history
	var cur_lines: int = (node.get("lines", []) as Array).size()
	for i in range(hist.size()):
		var h: Dictionary = hist[i]
		var lab := Label.new()
		var is_cur := i >= hist.size() - cur_lines
		if dlg_mask_text:
			lab.text = "［人物］：%s" % ("［对话文本］" if is_cur else "［已读］")
		else:
			lab.text = "%s：%s" % [h["speaker"], h["text"]]
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lab.custom_minimum_size = Vector2(620, 0)
		lab.add_theme_font_override("font", font)
		lab.add_theme_font_size_override("font_size", 19 if is_cur else 16)
		lab.add_theme_color_override("font_color",
			Color(0.95, 0.96, 0.97) if is_cur else Color(0.55, 0.60, 0.64))
		dlg_lines_box.add_child(lab)
	for ch in dlg_choices_box.get_children():
		ch.queue_free()
	var vis: Array = dlg.visible_choices(node)
	if vis.is_empty():
		vis = [{"choice": {"id": "_leave", "text": "离开", "to": "END"},
			"enabled": true, "reason": ""}]
	for row in vis:
		var c: Dictionary = row["choice"]
		var b := Button.new()
		b.text = ("［选项］" if dlg_mask_text else str(c.get("text", ""))) \
			+ str(row["reason"]) \
			+ ("（前往%s）" % TRIGGER_PLACE.get(dlg.node_owner(str(row.get("cross", ""))), "") \
				if str(row.get("cross", "")) != "" else "")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(644, 44)
		b.add_theme_font_override("font", font)
		b.add_theme_font_size_override("font_size", 18)
		b.focus_mode = Control.FOCUS_NONE
		b.disabled = not bool(row["enabled"])
		var bs := StyleBoxFlat.new()
		bs.bg_color = Color(0.08, 0.13, 0.15, 0.95)
		bs.border_color = Color(0.35, 0.85, 0.85, 0.35)
		bs.set_border_width_all(1)
		bs.set_corner_radius_all(8)
		b.add_theme_stylebox_override("normal", bs)
		b.add_theme_stylebox_override("hover", bs)
		b.add_theme_stylebox_override("pressed", bs)
		b.add_theme_stylebox_override("disabled", bs)
		b.add_theme_color_override("font_color", Color(0.97, 0.94, 0.88))
		b.add_theme_color_override("font_disabled_color", Color(0.45, 0.50, 0.54))
		var choice := c
		b.pressed.connect(func() -> void: dialogue_choose(choice))
		dlg_choices_box.add_child(b)
	# 滚动到底部看最新段落, 上拖回滚历史
	await get_tree().process_frame
	if dlg_scroll:
		dlg_scroll.scroll_vertical = int(dlg_scroll.get_v_scroll_bar().max_value)

func dialogue_choose(choice: Dictionary) -> void:
	if str(choice.get("id", "")) == "_leave":
		close_dialogue()
		return
	var res: Dictionary = dlg.choose(choice)
	if not bool(res.get("ok", false)):
		log_msg("对话：%s" % str(res.get("error", "无法选择")))
		return
	var chk: Dictionary = res.get("check", {})
	if not chk.is_empty():
		log_msg("检定 %s：d12=%d+%d vs %d，%s" % [chk["skill"], chk["roll"],
			chk["rank"], chk["dc"], "成功" if chk["success"] else "失败"])
		add_event("npc", "检定%s" % ("成功" if chk["success"] else "失败"),
			"check", 1.0)
	save_dirty = true
	sync_story_objectives()
	if str(res.get("encounter", "")) != "":
		# P3-3 选择开战: 关闭对话界面, 生成唯一任务敌人进入实际战斗
		dlg_open = false
		if dlg_panel:
			dlg_panel.visible = false
		start_quest_battle(str(res["encounter"]), str(res.get("to", "alley_fight")))
	elif str(res.get("cross", "")) != "":
		# 跨地点: 生成日志目标, 玩家自己走过去续接 (禁传送/远程对话)
		var trig := str(res["cross"])
		add_objective("go:" + trig + ":" + str(res.get("to", "")),
			"前往%s继续交谈" % TRIGGER_PLACE.get(trig, "目标地点"), trig)
		dlg_open = false
		if dlg_panel:
			dlg_panel.visible = false
		log_msg("已记录日志目标：前往%s" % TRIGGER_PLACE.get(trig, "目标地点"))
	elif str(res.get("to", "")) == "END" or dlg.current_id == "":
		dlg_open = false
		if dlg_panel:
			dlg_panel.visible = false
	else:
		refresh_dialogue()
	if dlg_open_shop_after != "":
		var sid := dlg_open_shop_after
		dlg_open_shop_after = ""
		open_shop(sid)
	sync_alley_npcs() # 绕行/调解/结果选完后争端 NPC 离场
	refresh_hud()

## P3-1 验收: 两种走向/条件失败/检定失败/拒绝重谈/付费治疗/读档连续/尸体looted
func dialogue_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	if dlg.node_count() != 269: fails.append("nodes=%d" % dlg.node_count())
	if dlg.connected_count() < 18: fails.append("connected=%d" % dlg.connected_count())
	# 真实路径: 走到诊所光圈附近触发 (与玩家点击同一入口函数)
	(hero_e["rig"] as Rig).position = Vector3(6.4, 0, -3.4)
	open_clinic_dialogue()
	if not dlg_open or dlg.current_id != "clinic_hub":
		fails.append("entry=" + dlg.current_id)
	# 条件失败: 未解锁选项隐藏不泄露 (clinic_hub.06 需 aliases)
	var ids: Array = []
	for row in dlg.visible_choices(dlg.current_node()):
		ids.append(str(row["choice"]["id"]))
	if "clinic_hub.06" in ids: fails.append("locked_choice_leaked")
	if "clinic_hub.09" in ids: fails.append("debt_choice_leaked")
	# 走向一: hub->notice->refuse->hub (拒绝后回 hub, 不锁死)
	_dlg_pick("clinic_hub.01")
	if dlg.current_id != "clinic_notice": fails.append("path1a=" + dlg.current_id)
	_dlg_pick("clinic_notice.03")
	if dlg.current_id != "clinic_refuse": fails.append("path1b=" + dlg.current_id)
	_dlg_pick("clinic_refuse.02")
	if dlg.current_id != "clinic_hub": fails.append("path1c=" + dlg.current_id)
	# 拒绝离开后重谈: 关对话再走近触发, 仍进 hub
	close_dialogue()
	open_clinic_dialogue()
	if dlg.current_id != "clinic_hub": fails.append("retalk=" + dlg.current_id)
	# 走向二 + 检定失败: notice->signature, observe dc11 rank1 强制低骰失败进 fail 节点
	_dlg_pick("clinic_hub.01")
	_dlg_pick("clinic_notice.01")
	if dlg.current_id != "clinic_signature": fails.append("path2=" + dlg.current_id)
	dlg.rng.seed = 7 # 固定骰序, 下一骰必失败 (d12+1<11)
	var guard := 0
	while dlg.rng.randi_range(1, 12) + 1 >= 11 and guard < 50:
		guard += 1
	dlg.rng.seed = 7
	guard = 0
	var probe := RandomNumberGenerator.new()
	probe.seed = 7
	while probe.randi_range(1, 12) + 1 >= 11 and guard < 50:
		guard += 1
	# 用同一探针序列对齐: 重置后跳过 guard 骰
	dlg.rng.seed = 7
	for i in range(guard):
		dlg.rng.randi_range(1, 12)
	_dlg_pick("clinic_signature.01")
	if dlg.current_id != "clinic_d37_fail":
		fails.append("check_fail=" + dlg.current_id)
	if dlg.flags.has("d37_hint"): fails.append("fail_granted_flag")
	# 检定已失败同档不可刷: 回 signature 后该选项禁用
	_dlg_pick("clinic_d37_fail.02")
	_dlg_pick("clinic_hub.01")
	_dlg_pick("clinic_notice.01")
	for row in dlg.visible_choices(dlg.current_node()):
		if str(row["choice"]["id"]) == "clinic_signature.01" and row["enabled"]:
			fails.append("check_refarmable")
	_dlg_pick("clinic_signature.04")
	# 一次性奖励: errand 领 medicine_parcel, 重复选择不重复 (唯一物品)
	_dlg_pick("clinic_hub.02")
	_dlg_pick("clinic_price.03")
	_dlg_pick("clinic_errand.01")
	if int(dlg.quest_items.get("medicine_parcel", 0)) != 1:
		fails.append("reward_missing")
	if dlg_open: fails.append("errand_not_end")
	open_clinic_dialogue()
	_dlg_pick("clinic_hub.02")
	_dlg_pick("clinic_price.03")
	# lacks:medicine_job 条件不满足, 领取选项隐藏
	ids.clear()
	for row in dlg.visible_choices(dlg.current_node()):
		ids.append(str(row["choice"]["id"]))
	if "clinic_errand.01" in ids: fails.append("reward_repeatable")
	_dlg_pick("clinic_errand.02")
	# 关系一次性: past 选项 rel+1 只生效一次
	_dlg_pick("clinic_hub.03")
	_dlg_pick("clinic_past.03")
	var rel1 := int(dlg.relationships.get("doctor", 0))
	_dlg_pick("clinic_hub.03")
	_dlg_pick("clinic_past.03")
	if int(dlg.relationships.get("doctor", 0)) != rel1:
		fails.append("rel_not_idempotent")
	# 付费治疗: 受伤出血 -> treatment 选项 action clinic_heal 扣€30回100止血
	hero_e["hp"] = 80.0
	hero_e["bleed"] = true
	money = 100
	medical_debt = 0
	_dlg_pick("clinic_hub.05")
	if dlg.current_id != "clinic_treatment": fails.append("treat_node=" + dlg.current_id)
	_dlg_pick("clinic_treatment.01")
	if money != 70 or hero_e["bleed"] or float(hero_e["hp"]) != 180.0:
		fails.append("treat money=%d hp=%s bleed=%s" % [money, hero_e["hp"], hero_e["bleed"]])
	# 尸体 looted + 对话进度存档往返
	var corpse: Dictionary = {}
	for e in entities:
		if int(e.get("team", 1)) == 1 and not e.get("parked", false):
			corpse = e
			break
	corpse["dead"] = true
	corpse["down_state"] = "dead"
	corpse["carry"] = {"money": 0, "items": {}}
	corpse["looted"] = true
	save_game()
	var keep_rel := int(dlg.relationships.get("doctor", 0))
	# 模拟重进: 清状态后读档 (测试运行 load_save 不读RPG, 手动走同一解析路径)
	corpse["looted"] = false
	corpse["dead"] = false
	corpse["down_state"] = ""
	corpse["carry"] = {"money": 99, "items": {"part": 9}}
	dlg = DialogueManager.new(self)
	var keep: bool = dialogue_test
	dialogue_test = false
	load_save()
	dialogue_test = keep
	if not corpse["looted"]: fails.append("looted_not_saved")
	if int(dlg.quest_items.get("medicine_parcel", 0)) != 1:
		fails.append("quest_item_not_saved")
	if int(dlg.relationships.get("doctor", 0)) != keep_rel:
		fails.append("rel_not_saved")
	if not dlg.applied_choices.has("clinic_errand.01"):
		fails.append("applied_not_saved")
	if dlg.history.is_empty(): fails.append("history_not_saved")
	print("DIALOGUE_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
		" nodes=", dlg.node_count(), " connected=", dlg.connected_count(),
		" read=", dlg.read_nodes.size(), " rel=", keep_rel)
	get_tree().quit()


## P3-2 验收: 跨三 NPC 差事三路线 (真实点击走位触发/交易/物品/关系/日志/读档)
func _quest_reset() -> void:
	reset_save()
	dlg_open = false
	if dlg_panel:
		dlg_panel.visible = false
	pending_interact = ""
	pending_npc_trigger = ""
	close_shop()
	base_time_scale = 5.0
	Engine.time_scale = 5.0
	unlock_audio()
	for i in range(1, entities.size()):
		var e: Dictionary = entities[i]
		e["parked"] = true
		e["aggro"] = false
		e["state"] = "idle"
		(e["rig"] as Rig).visible = false
	hero_e["hp"] = 999.0
	hero_e["maxhp"] = 999.0
	(hero_e["rig"] as Rig).position = Vector3(6.8, 0, -2.6)
	cam_pan = Vector3.ZERO

func _quest_walk_talk(world: Vector3) -> bool:
	for attempt in range(3):
		_v09_click_world(world, 1.2)
		cam_pan = Vector3.ZERO
		for _i in range(4000):
			await get_tree().process_frame
			if dlg_open:
				return true
			if not hero_e["has_dest"] and pending_interact == "" \
					and pending_npc_trigger == "" and _i > 30:
				break # 到达/停稳未开对话: 重点一次 (等同玩家再点)
	print("QUEST_WALK_TIMEOUT dest=", world, " hero=",
		(hero_e["rig"] as Rig).position, " state=", hero_e["state"],
		" pending=", pending_interact, "/", pending_npc_trigger)
	return false

func _quest_ids() -> Array:
	var ids: Array = []
	for row in dlg.visible_choices(dlg.current_node()):
		ids.append(str(row["choice"]["id"]))
	return ids

func quest_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	if dlg.connected_count() < 110:
		fails.append("connected=%d" % dlg.connected_count())
	# 未开放依赖禁用: 招募/护送选项不可选不模拟
	dlg.start("bar_hub", "npc:bar")
	for row in dlg.visible_choices(dlg.current_node()):
		if str(row["choice"]["id"]) == "bar_hub.02" and row["enabled"]:
			fails.append("recruit_enabled")
	dlg.start("bar_board", "npc:bar")
	for row in dlg.visible_choices(dlg.current_node()):
		if str(row["choice"]["id"]) in ["bar_board.01", "bar_board.02"] \
				and row["enabled"]:
			fails.append("escort_salvage_enabled")
	dlg.end_session()
	dlg.pending_node = ""
	dlg.pending_trigger = ""
	# ---- 路线A: 诊所接差事 -> 修理取件 -> 诊所结算 -> 酒吧交付 ----
	_quest_reset()
	if not await _quest_walk_talk(Vector3(4.4, 0, -3.1)):
		fails.append("A_clinic_no_open")
	if dlg.current_id != "clinic_hub":
		fails.append("A_entry=" + dlg.current_id)
	_dlg_pick("clinic_hub.02")
	_dlg_pick("clinic_price.03")
	_dlg_pick("clinic_errand.01")
	if int(dlg.quest_items.get("medicine_parcel", 0)) != 1:
		fails.append("A_parcel_missing")
	if objectives.size() < 2:
		fails.append("A_objectives=%d" % objectives.size())
	if not await _quest_walk_talk(Vector3(4.4, 0, -3.1)):
		fails.append("A_clinic2_no_open")
	_dlg_pick("clinic_hub.04")
	var pos_before: Vector3 = (hero_e["rig"] as Rig).position
	_dlg_pick("clinic_device.01") # 跨地点 -> 日志目标, 不传送
	if dlg_open:
		fails.append("A_cross_remote_dialogue")
	if (hero_e["rig"] as Rig).position.distance_to(pos_before) > 0.01:
		fails.append("A_cross_teleported")
	var has_go := false
	for ob in objectives:
		if str(ob.get("trigger", "")) == "npc:repair":
			has_go = true
	if not has_go:
		fails.append("A_cross_no_objective")
	if not await _quest_walk_talk(Vector3(-1.78, 0, -6.16)):
		fails.append("A_repair_no_open")
	if dlg.current_id != "repair_hub":
		fails.append("A_repair_node=" + dlg.current_id)
	_dlg_pick("repair_hub.01")
	_dlg_pick("repair_filter.01")
	if int(dlg.quest_items.get("filter", 0)) != 1:
		fails.append("A_filter_missing")
	if not await _quest_walk_talk(Vector3(4.4, 0, -3.1)):
		fails.append("A_return_no_open")
	if dlg.current_id != "clinic_return":
		fails.append("A_return_node=" + dlg.current_id)
	var money_a := money
	_dlg_pick("clinic_return.01")
	if money != money_a + 35 or int(dlg.quest_items.get("filter", 0)) != 0:
		fails.append("A_settle money=%d" % money)
	close_dialogue() # 结算后回 hub, 离开再前往酒吧
	if not await _quest_walk_talk(Vector3(15.6, 0, -19.9)):
		fails.append("A_bar_no_open")
	if dlg.current_id != "ling_hub":
		fails.append("A_ling_node=" + dlg.current_id)
	_dlg_pick("ling_hub.01")
	_dlg_pick("ling_medicine.01")
	if int(dlg.quest_items.get("medicine_parcel", 0)) != 0:
		fails.append("A_parcel_not_consumed")
	if int(dlg.relationships.get("ling", 0)) != 2:
		fails.append("A_rel_ling=%d" % int(dlg.relationships.get("ling", 0)))
	if not dlg.flags.has("errand_done_logged"):
		fails.append("A_errand_not_done")
	for ob in objectives:
		if str(ob.get("id", "")).begins_with("errand_"):
			fails.append("A_objective_left")
	if not ("街区差事" in quest_text()):
		fails.append("A_quest_text")
	# 不可重复刷: 再谈交付/结算选项消失, 钱不变
	var money_a2 := money
	if await _quest_walk_talk(Vector3(15.6, 0, -19.9)):
		if "ling_hub.01" in _quest_ids():
			fails.append("A_deliver_repeatable")
		close_dialogue()
	if await _quest_walk_talk(Vector3(4.4, 0, -3.1)):
		if dlg.current_id == "clinic_return":
			fails.append("A_settle_repeatable")
		close_dialogue()
	if money != money_a2:
		fails.append("A_money_refarmed")
	# ---- 路线B: 拒绝后重谈 + 交付失败 + 先交付后取件 (顺序自由) ----
	_quest_reset()
	if not await _quest_walk_talk(Vector3(4.4, 0, -3.1)):
		fails.append("B_clinic_no_open")
	_dlg_pick("clinic_hub.01")
	_dlg_pick("clinic_notice.03")
	_dlg_pick("clinic_refuse.01")
	_dlg_pick("clinic_errand.02") # 拒绝差事
	if dlg.flags.has("medicine_job"):
		fails.append("B_refuse_granted")
	_dlg_pick("clinic_hub.02")
	_dlg_pick("clinic_price.03")
	_dlg_pick("clinic_errand.01") # 重谈接下
	if int(dlg.quest_items.get("medicine_parcel", 0)) != 1:
		fails.append("B_parcel_missing")
	if not await _quest_walk_talk(Vector3(15.6, 0, -19.9)):
		fails.append("B_bar_no_open")
	_dlg_pick("ling_hub.01")
	_dlg_pick("ling_medicine.02")
	_dlg_pick("ling_med_private.02") # 失败路径: 拒绝交付, 关系-2, 物品保留
	if int(dlg.quest_items.get("medicine_parcel", 0)) != 1:
		fails.append("B_fail_consumed_parcel")
	if int(dlg.relationships.get("ling", 0)) != -2:
		fails.append("B_fail_rel=%d" % int(dlg.relationships.get("ling", 0)))
	if not await _quest_walk_talk(Vector3(15.6, 0, -19.9)):
		fails.append("B_bar2_no_open")
	_dlg_pick("ling_hub.01")
	_dlg_pick("ling_medicine.01") # 改走正路交付
	if not dlg.flags.has("medicine_delivered"):
		fails.append("B_not_delivered")
	if not await _quest_walk_talk(Vector3(-1.78, 0, -6.16)):
		fails.append("B_repair_no_open")
	_dlg_pick("repair_hub.01")
	_dlg_pick("repair_filter.01")
	if not await _quest_walk_talk(Vector3(4.4, 0, -3.1)):
		fails.append("B_return_no_open")
	_dlg_pick("clinic_return.01")
	close_dialogue()
	if not dlg.flags.has("errand_done_logged") or money != 95:
		fails.append("B_done money=%d" % money)
	# ---- 路线C: 检定失败接差事 + 集市饮食交易 + 当铺交易 + 旅館住宿 + 读档续接 ----
	_quest_reset()
	if not await _quest_walk_talk(Vector3(4.4, 0, -3.1)):
		fails.append("C_clinic_no_open")
	_dlg_pick("clinic_hub.01")
	_dlg_pick("clinic_notice.01")
	dlg.rng.seed = 7
	var probe := RandomNumberGenerator.new()
	probe.seed = 7
	var guard := 0
	while probe.randi_range(1, 12) + 1 >= 11 and guard < 50:
		guard += 1
	dlg.rng.seed = 7
	for i in range(guard):
		dlg.rng.randi_range(1, 12)
	_dlg_pick("clinic_signature.01") # 检定失败进失败节点
	if dlg.current_id != "clinic_d37_fail":
		fails.append("C_check_fail=" + dlg.current_id)
	_dlg_pick("clinic_d37_fail.01")
	_dlg_pick("clinic_errand.01")
	if int(dlg.quest_items.get("medicine_parcel", 0)) != 1:
		fails.append("C_parcel_missing")
	hunger = 40.0
	if not await _quest_walk_talk(Vector3(1.99, 0, -5.87)):
		fails.append("C_market_no_open")
	if dlg.current_id != "market_hub":
		fails.append("C_market_node=" + dlg.current_id)
	_dlg_pick("market_hub.01")
	_dlg_pick("market_meal.01") # 真实交易: -€12 饥饿恢复
	if money != 48 or hunger <= 40.0:
		fails.append("C_meal money=%d hunger=%d" % [money, int(hunger)])
	if not await _quest_walk_talk(Vector3(-25.4, 0, -4.0)):
		fails.append("C_pawn_no_open")
	if dlg.current_id != "pawn_hub":
		fails.append("C_pawn_node=" + dlg.current_id)
	_dlg_pick("pawn_hub.01")
	_dlg_pick("pawn_trade.01") # 对话交易动作打开当铺菜单
	if shop_open_id != "pawn":
		fails.append("C_trade_shop=" + shop_open_id)
	var band_before := item_count("bandage")
	for i in range(shop_rows.size()):
		if str(shop_rows[i].get("kind", "")) == "buy" \
				and str(shop_rows[i].get("item", "")) == "bandage":
			shop_action(i)
			break
	if item_count("bandage") != band_before + 1:
		fails.append("C_buy_bandage")
	close_shop()
	fatigue = 30.0
	if not await _quest_walk_talk(Vector3(-25.4, 0, 2.5)):
		fails.append("C_hotel_no_open")
	if dlg.current_id != "hotel_hub":
		fails.append("C_hotel_node=" + dlg.current_id)
	_dlg_pick("hotel_hub.01")
	var money_c := money
	_dlg_pick("hotel_bed.01") # 住宿 €18 疲劳全恢复
	if money != money_c - 18 or fatigue != 100.0:
		fails.append("C_hotel money=%d fatigue=%d" % [money, int(fatigue)])
	# 未结束节点读档续接: 进 policy 节点中途离开存档, 重进回旅館续原节点
	if not await _quest_walk_talk(Vector3(-25.4, 0, 2.5)):
		fails.append("C_hotel2_no_open")
	_dlg_pick("hotel_hub.05")
	if dlg.current_id != "hotel_policy":
		fails.append("C_policy_node=" + dlg.current_id)
	close_dialogue()
	save_game()
	var obj_n := objectives.size()
	dlg = DialogueManager.new(self)
	objectives = []
	var keep: bool = quest_test
	quest_test = false
	load_save()
	quest_test = keep
	if dlg.pending_node != "hotel_policy":
		fails.append("C_pending=" + dlg.pending_node)
	if objectives.size() != obj_n:
		fails.append("C_objectives_not_saved")
	if int(dlg.quest_items.get("medicine_parcel", 0)) != 1:
		fails.append("C_parcel_not_saved")
	if not await _quest_walk_talk(Vector3(-25.4, 0, 2.5)):
		fails.append("C_resume_no_open")
	if dlg.current_id != "hotel_policy":
		fails.append("C_resume_node=" + dlg.current_id)
	close_dialogue()
	print("QUEST_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
		" connected=", dlg.connected_count(), " money=", money,
		" objectives=", objectives.size())
	get_tree().quit()

## P3-3 验收: 同一任务绕行/调解/胜/撤/败三实战路线, 分支自动触发,
## 读档不复活不重复奖励, 普通尸体清理释放节点计数下降
func _battle_reset() -> void:
	reset_save()
	dlg_open = false
	if dlg_panel:
		dlg_panel.visible = false
	pending_interact = ""
	pending_npc_trigger = ""
	close_shop()
	close_loot_panel()
	base_time_scale = 5.0
	Engine.time_scale = 5.0
	unlock_audio()
	for i in range(1, entities.size()):
		var e: Dictionary = entities[i]
		if bool(e.get("freed", false)):
			continue
		e["parked"] = true
		e["aggro"] = false
		e["target"] = null
		e["state"] = "idle"
		(e["rig"] as Rig).visible = false
		(e["label"] as Label3D).visible = false
		(e["bar"] as Label3D).visible = false
	hero_e["maxhp"] = 240.0
	hero_e["hp"] = 240.0
	hero_e["dead"] = false
	hero_e["bleed"] = false
	hero_e["state"] = "idle"
	hero_e["act"] = {}
	hero_e["target"] = null
	(hero_e["rig"] as Rig).position = Vector3(-21.0, 0, -6.2)
	cam_pan = Vector3.ZERO
	sync_alley_npcs()

func _battle_wait(cond: Callable, max_frames: int) -> bool:
	for _i in range(max_frames):
		if cond.call():
			return true
		await get_tree().process_frame
	return cond.call()

func battle_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	# ---- 绕行: 真实点击走近交谈 -> 绕开, 无战斗无奖励 NPC离场 ----
	_battle_reset()
	if not await _quest_walk_talk(Vector3(-22.1, 0, -9.4)):
		fails.append("bypass_no_open")
	if dlg.current_id != "alley_incident":
		fails.append("bypass_entry=" + dlg.current_id)
	_dlg_pick("alley_incident.03")
	if not dlg.flags.has("alley_skipped") or not quest_enemies().is_empty() \
			or encounter_results.has("alley_brawl"):
		fails.append("bypass_state")
	for n in npcs:
		if bool(n.get("alley", false)) and (n["rig"] as Rig).visible:
			fails.append("bypass_npc_still_there")
	# ---- 调解: 交谈检定成功 -> 和解, 关系一次性 ----
	_battle_reset()
	if not await _quest_walk_talk(Vector3(-22.1, 0, -9.4)):
		fails.append("truce_no_open")
	_dlg_pick("alley_incident.01")
	dlg.rng.seed = 3
	var probe := RandomNumberGenerator.new()
	probe.seed = 3
	var guard := 0
	while probe.randi_range(1, 12) + 1 < 11 and guard < 50:
		guard += 1
	dlg.rng.seed = 3
	for i in range(guard):
		dlg.rng.randi_range(1, 12)
	_dlg_pick("alley_talk.01")
	if dlg.current_id != "alley_truce":
		fails.append("truce_node=" + dlg.current_id)
	_dlg_pick("alley_truce.01")
	if not dlg.flags.has("alley_resolved") \
			or int(dlg.relationships.get("market", 0)) != 1 \
			or not quest_enemies().is_empty():
		fails.append("truce_state")
	# ---- 胜利: 真实战斗打倒两人 -> 自动胜分支(仅胜选项可见) ----
	_battle_reset()
	bag["w_katana"] = 1
	equip["main"] = "w_katana"
	switch_weapon("katana", true)
	hero_e["maxhp"] = 400.0
	hero_e["hp"] = 400.0
	if not await _quest_walk_talk(Vector3(-22.1, 0, -9.4)):
		fails.append("win_no_open")
	_dlg_pick("alley_incident.02")
	if dlg_open:
		fails.append("win_dialogue_not_closed")
	var foes := quest_enemies()
	if foes.size() != 2:
		fails.append("win_foes=%d" % foes.size())
	else:
		var sids := [str(foes[0]["story_id"]), str(foes[1]["story_id"])]
		if sids[0] == sids[1] or bool(foes[0]["street"]) or bool(foes[1]["street"]):
			fails.append("win_ids_street")
	var won: bool = await _battle_wait(func() -> bool:
		return str(encounter_results.get("alley_brawl", "")) == "win", 9000)
	if not won:
		fails.append("win_not_triggered hp=%s/%s" % [
			str(foes[0]["hp"]) if foes.size() > 0 else "?",
			str(foes[1]["hp"]) if foes.size() > 1 else "?"])
	var branch: bool = await _battle_wait(func() -> bool:
		return dlg_open and dlg.current_id == "alley_fight", 600)
	if not branch:
		fails.append("win_branch_not_open")
	var wids := _quest_ids()
	if wids != ["alley_fight.01"]:
		fails.append("win_choices=" + ",".join(wids))
	_dlg_pick("alley_fight.01")
	if not dlg.flags.has("alley_resolved"):
		fails.append("win_flag")
	# 搜刮任务敌人随身财物 (真实搜刮栏)
	var money_w := money
	if foes.size() > 0 and is_downed(foes[0]):
		open_loot_panel(foes[0])
		loot_take_all()
		close_loot_panel()
	if money <= money_w:
		fails.append("win_loot money=%d" % money)
	# 读档: 不复活剧情敌人/不重复奖励/结果保留
	save_game()
	var money_saved := money
	dlg = DialogueManager.new(self)
	encounter_results = {}
	var keep_b: bool = battle_test
	battle_test = false
	load_save()
	battle_test = keep_b
	if str(encounter_results.get("alley_brawl", "")) != "win":
		fails.append("reload_result_lost")
	if money != money_saved or not dlg.flags.has("alley_resolved"):
		fails.append("reload_reward money=%d" % money)
	for e in quest_enemies():
		if not e["dead"] and not e.get("parked", false):
			fails.append("reload_revived")
	# ---- 撤退: 开战后真实走离广场 -> 自动撤分支 ----
	_battle_reset()
	if not await _quest_walk_talk(Vector3(-22.1, 0, -9.4)):
		fails.append("retreat_no_open")
	_dlg_pick("alley_incident.02")
	await _battle_wait(func() -> bool: return quest_enemies().size() == 2, 300)
	cmd_move(Vector3(2.0, 0, 4.0)) # 玩家点击撤离广场
	var retreated: bool = await _battle_wait(func() -> bool:
		return str(encounter_results.get("alley_brawl", "")) == "retreat", 9000)
	if not retreated:
		fails.append("retreat_not_triggered pos=%s" % str((hero_e["rig"] as Rig).position))
	var rbranch: bool = await _battle_wait(func() -> bool:
		return dlg_open and dlg.current_id == "alley_fight", 600)
	if not rbranch:
		fails.append("retreat_branch_not_open")
	if _quest_ids() != ["alley_fight.02"]:
		fails.append("retreat_choices=" + ",".join(_quest_ids()))
	_dlg_pick("alley_fight.02")
	if not dlg.flags.has("alley_skipped"):
		fails.append("retreat_flag")
	for e in quest_enemies():
		if bool(e["aggro"]):
			fails.append("retreat_still_aggro")
	# ---- 战败: 真实被打倒 -> 诊所结算债务伤势保留 -> 自动败分支不卡死 ----
	_battle_reset()
	money = 10
	wounds["torso"] = 40.0
	if not await _quest_walk_talk(Vector3(-22.1, 0, -9.4)):
		fails.append("loss_no_open")
	_dlg_pick("alley_incident.02")
	hero_e["hp"] = 26.0
	hero_e["target"] = null
	hero_e["manual_target"] = null
	hero_e["state"] = "idle"
	auto_suppress_t = 999.0 # 玩家不还手, 真实挨打倒地
	var lost: bool = await _battle_wait(func() -> bool:
		return str(encounter_results.get("alley_brawl", "")) == "loss", 9000)
	if not lost:
		fails.append("loss_not_triggered hp=%s" % str(hero_e["hp"]))
	if medical_debt <= 0:
		fails.append("loss_no_debt")
	if float(wounds["torso"]) <= 0.0:
		fails.append("loss_wounds_cleared")
	if (hero_e["rig"] as Rig).position.distance_to(Vector3(6.8, 0, -2.6)) > 1.5:
		fails.append("loss_not_clinic")
	var lbranch: bool = await _battle_wait(func() -> bool:
		return dlg_open and dlg.current_id == "alley_fight", 600)
	if not lbranch:
		fails.append("loss_branch_not_open")
	if _quest_ids() != ["alley_fight.03"]:
		fails.append("loss_choices=" + ",".join(_quest_ids()))
	_dlg_pick("alley_fight.03") # 跨地点续接诊所, 生成目标不传送
	if dlg.pending_node != "defeat_clinic":
		fails.append("loss_pending=" + dlg.pending_node)
	if not await _quest_walk_talk(Vector3(4.4, 0, -3.1)):
		fails.append("loss_clinic_no_open")
	if dlg.current_id != "defeat_clinic":
		fails.append("loss_clinic_node=" + dlg.current_id)
	_dlg_pick("defeat_clinic.01")
	_dlg_pick("defeat_cost.01")
	if dlg_open:
		fails.append("loss_not_end")
	# 不卡死: 之后仍可正常与诊所交谈
	if not await _quest_walk_talk(Vector3(4.4, 0, -3.1)):
		fails.append("loss_softlock")
	else:
		close_dialogue()
	# ---- 普通尸体清理释放节点: 计数下降 + 存档不复活 ----
	_battle_reset()
	var street_corpse: Dictionary = entities[1]
	street_corpse["parked"] = false
	street_corpse["dead"] = true
	street_corpse["down_state"] = "dead"
	street_corpse["state"] = "dead"
	street_corpse["corpse_t"] = 901.0
	(street_corpse["rig"] as Rig).visible = true
	var nodes_before := count_scene_nodes(self)
	update_down(street_corpse, 0.1) # 硬上限到时清理
	await get_tree().process_frame
	await get_tree().process_frame
	var nodes_after := count_scene_nodes(self)
	if not bool(street_corpse.get("freed", false)) or nodes_after >= nodes_before - 20:
		fails.append("cleanup_nodes %d->%d" % [nodes_before, nodes_after])
	save_game()
	var sf := FileAccess.open(save_path, FileAccess.READ)
	var saved: Variant = JSON.parse_string(sf.get_as_text()) if sf else {}
	if sf:
		sf.close()
	for fd in (saved.get("enemies", []) if saved is Dictionary else []):
		if int(fd.get("uid", -1)) == int(street_corpse["uid"]):
			fails.append("cleanup_in_save")
	print("BATTLE_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
		" connected=", dlg.connected_count(), " nodes=", nodes_before, "->", nodes_after,
		" debt=", medical_debt)
	get_tree().quit()

## P3-4A 验收: 新存档同一链多路线 (拒绝/检定失败后继续/非战斗/撤退重试/
## 战败继续/清理战), 选择真实影响金钱关系物品, 存档幂等不重复刷
func _p34_force_check(success: bool, dc: int) -> void:
	dlg.rng.seed = 11
	var probe := RandomNumberGenerator.new()
	probe.seed = 11
	var guard := 0
	while guard < 200:
		var roll := probe.randi_range(1, 12)
		if (roll + 1 >= dc) == success:
			break
		guard += 1
	dlg.rng.seed = 11
	for i in range(guard):
		dlg.rng.randi_range(1, 12)

func p34_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	if dlg.connected_count() != 238:
		fails.append("connected=%d" % dlg.connected_count())
	# ---- 路线1: 拒绝/检定失败后继续 + 非战斗全链 ----
	_quest_reset()
	hero_e["hp"] = 240.0
	hero_e["maxhp"] = 240.0
	if objectives.any(func(ob: Dictionary) -> bool:
			return str(ob.get("id", "")).begins_with("chain_")):
		fails.append("objective_before_known")
	if not await _quest_walk_talk(Vector3(1.99, 0, -5.87)):
		fails.append("r1_market_no_open")
	_dlg_pick("market_hub.02")
	_dlg_pick("market_work.01") # 接手推车差事 +30
	if not dlg.flags.has("cart_job") or money != 90:
		fails.append("r1_cart_job money=%d" % money)
	if not objectives.any(func(ob: Dictionary) -> bool:
			return str(ob.get("id", "")) == "chain_cart"):
		fails.append("r1_objective_missing")
	if not await _quest_walk_talk(Vector3(-21.2, 0, 0.8)):
		fails.append("r1_cart_no_open")
	if dlg.current_id != "cart_alley":
		fails.append("r1_cart_entry=" + dlg.current_id)
	_dlg_pick("cart_alley.04") # 拒绝离开
	if dlg_open or dlg.flags.has("cart_recovered"):
		fails.append("r1_refuse_state")
	if not await _quest_walk_talk(Vector3(-21.2, 0, 0.8)):
		fails.append("r1_cart_retalk")
	_dlg_pick("cart_alley.01")
	_p34_force_check(false, 11)
	_dlg_pick("cart_talk.02") # 说理检定失败
	if dlg.current_id != "cart_spotted":
		fails.append("r1_check_fail=" + dlg.current_id)
	_dlg_pick("cart_spotted.03") # 失败后离开, 不卡死
	if not await _quest_walk_talk(Vector3(-21.2, 0, 0.8)):
		fails.append("r1_cart_retalk2")
	_dlg_pick("cart_alley.03") # 改走搜查非战斗路线
	_dlg_pick("cart_search.01")
	if not dlg.flags.has("qin_saved") or not dlg.flags.has("cart_recovered"):
		fails.append("r1_cart_recovered")
	_dlg_pick("cart_take.01")
	if not await _quest_walk_talk(Vector3(1.99, 0, -5.87)):
		fails.append("r1_return_no_open")
	if dlg.current_id != "market_cart_done":
		fails.append("r1_return_entry=" + dlg.current_id)
	_dlg_pick("market_cart_done.01") # 回报 +30 关系+2
	if money != 120 or int(dlg.relationships.get("market", 0)) != 2:
		fails.append("r1_paid money=%d rel=%d" % [money, int(dlg.relationships.get("market", 0))])
	if not await _quest_walk_talk(Vector3(-20.0, 0, 4.6)):
		fails.append("r1_qin_no_open")
	_dlg_pick("qin_hub.01") # 任务物品一次
	if int(dlg.quest_items.get("bracelet", 0)) != 1:
		fails.append("r1_bracelet")
	if not await _quest_walk_talk(Vector3(-17.0, 0, 22.0)):
		fails.append("r1_gang_no_open")
	_dlg_pick("gang_hub.07") # 先拒绝
	if not await _quest_walk_talk(Vector3(-17.0, 0, 22.0)):
		fails.append("r1_gang_retalk")
	_dlg_pick("gang_hub.04")
	_dlg_pick("gang_missing.01") # 已知线索
	if not await _quest_walk_talk(Vector3(-17.0, 0, 22.0)):
		fails.append("r1_gang_retalk2")
	_dlg_pick("gang_hub.03")
	_dlg_pick("gang_contract.01") # 接调查
	if not dlg.flags.has("gang_job"):
		fails.append("r1_gang_job")
	if not await _quest_walk_talk(Vector3(-30.2, 0, 21.5)):
		fails.append("r1_ruin_no_open")
	if dlg.current_id != "ruin_entry":
		fails.append("r1_ruin_entry=" + dlg.current_id)
	_dlg_pick("ruin_entry.03") # 探索楼梯
	_dlg_pick("ruin_stairs.02")
	var band_before := item_count("bandage")
	_dlg_pick("ruin_loot.01") # 探索拾取真实入包
	if item_count("bandage") != band_before + 1 \
			or int(dlg.quest_items.get("scrap_bag", 0)) != 1:
		fails.append("r1_loot")
	_dlg_pick("ruin_stairs.01")
	_dlg_pick("ruin_note.01")
	_dlg_pick("ruin_stairs.03") # 终端
	_dlg_pick("ruin_terminal.03") # 清障交涉 (回避战斗)
	_p34_force_check(true, 12)
	_dlg_pick("ruin_cleanup.02")
	if dlg.current_id != "ruin_negotiate":
		fails.append("r1_negotiate=" + dlg.current_id)
	_dlg_pick("ruin_negotiate.01")
	if not dlg.flags.has("cleanup_truce"):
		fails.append("r1_truce")
	_p34_force_check(true, 12)
	_dlg_pick("ruin_terminal.01") # 检定读终端
	if dlg.current_id != "ruin_read":
		fails.append("r1_read=" + dlg.current_id)
	_dlg_pick("ruin_read.01")
	if not dlg.flags.has("ledger_copy"):
		fails.append("r1_ledger")
	_dlg_pick("ruin_terminal.05")
	if not await _quest_walk_talk(Vector3(-34.0, 0, 19.5)):
		fails.append("r1_liao_no_open")
	_dlg_pick("ruin_scavs.02")
	_dlg_pick("ruin_missing.01") # 跨地点目标, 自己走过去
	if dlg_open or dlg.pending_node != "wansheng_hub":
		fails.append("r1_cross pending=" + dlg.pending_node)
	if not await _quest_walk_talk(Vector3(-35.0, 0, 24.0)):
		fails.append("r1_wansheng_no_open")
	if dlg.current_id != "wansheng_hub":
		fails.append("r1_wansheng_node=" + dlg.current_id)
	_dlg_pick("wansheng_hub.02")
	_dlg_pick("wansheng_leave.01")
	if not dlg.flags.has("wansheng_evidence"):
		fails.append("r1_evidence")
	if not await _quest_walk_talk(Vector3(-17.0, 0, 22.0)):
		fails.append("r1_report_no_open")
	_dlg_pick("gang_hub.08")
	_dlg_pick("gang_report.01") # 回报 +80
	if money != 200 or not dlg.flags.has("gang_paid"):
		fails.append("r1_report money=%d" % money)
	_dlg_pick("gang_report_leave.01")
	# 不重复刷: 再谈回报选项隐藏, 金钱不变; 存档往返状态一致
	if not await _quest_walk_talk(Vector3(-17.0, 0, 22.0)):
		fails.append("r1_gang_again")
	if "gang_hub.08" in _quest_ids():
		fails.append("r1_report_repeatable")
	close_dialogue()
	save_game()
	dlg = DialogueManager.new(self)
	objectives = []
	var keep34: bool = p34_test
	p34_test = false
	load_save()
	p34_test = keep34
	if money != 200 or not dlg.flags.has("gang_paid") \
			or int(dlg.quest_items.get("bracelet", 0)) != 1 \
			or not dlg.flags.has("ledger_copy"):
		fails.append("r1_save_roundtrip money=%d" % money)
	# ---- 路线2: 撤退重试胜利 + 战败继续 + 清障战 ----
	_battle_reset()
	bag["w_katana"] = 1
	equip["main"] = "w_katana"
	switch_weapon("katana", true)
	hero_e["maxhp"] = 400.0
	hero_e["hp"] = 400.0
	if not await _quest_walk_talk(Vector3(1.99, 0, -5.87)):
		fails.append("r2_market_no_open")
	_dlg_pick("market_hub.02")
	_dlg_pick("market_work.01")
	if not await _quest_walk_talk(Vector3(-21.2, 0, 0.8)):
		fails.append("r2_cart_no_open")
	_dlg_pick("cart_alley.02") # 开战
	if dlg_open or quest_enemies("cart_thugs").size() != 2:
		fails.append("r2_cart_foes=%d" % quest_enemies("cart_thugs").size())
	_v09_click_world(Vector3(2.0, 0, -2.0)) # 真实撤退回夜市
	var retreated: bool = await _battle_wait(func() -> bool:
		return str(encounter_results.get("cart_thugs", "")) == "retreat", 9000)
	if not retreated:
		fails.append("r2_retreat_not_triggered")
	var rbranch: bool = await _battle_wait(func() -> bool:
		return dlg_open and dlg.current_id == "cart_combat", 900)
	if not rbranch or _quest_ids() != ["cart_combat.02"]:
		fails.append("r2_retreat_branch " + ",".join(_quest_ids()))
	_dlg_pick("cart_combat.02")
	_dlg_pick("cart_retreat.01")
	if not dlg.flags.has("cart_attempt"):
		fails.append("r2_attempt_flag")
	# 撤退后回来重试并真实打赢
	if not await _quest_walk_talk(Vector3(-21.2, 0, 0.8)):
		fails.append("r2_cart_retry_no_open")
	_dlg_pick("cart_alley.02")
	if quest_enemies("cart_thugs").size() != 2:
		fails.append("r2_foes_duplicated=%d" % quest_enemies("cart_thugs").size())
	var won: bool = await _battle_wait(func() -> bool:
		return str(encounter_results.get("cart_thugs", "")) == "win", 12000)
	if not won:
		fails.append("r2_win_not_triggered")
	var wbranch: bool = await _battle_wait(func() -> bool:
		return dlg_open and dlg.current_id == "cart_combat", 900)
	if not wbranch or _quest_ids() != ["cart_combat.01"]:
		fails.append("r2_win_branch " + ",".join(_quest_ids()))
	_dlg_pick("cart_combat.01")
	_dlg_pick("cart_take.01")
	if not dlg.flags.has("cart_recovered"):
		fails.append("r2_recovered")
	# 废楼拾荒者战败 -> 诊所结算 -> 继续剧情不卡死
	if not await _quest_walk_talk(Vector3(-17.0, 0, 22.0)):
		fails.append("r2_gang_no_open")
	_dlg_pick("gang_hub.03")
	_dlg_pick("gang_contract.01")
	if not await _quest_walk_talk(Vector3(-34.0, 0, 19.5)):
		fails.append("r2_liao_no_open")
	_dlg_pick("ruin_scavs.04") # 主动开战
	if quest_enemies("ruin_scavengers").size() != 3:
		fails.append("r2_scav_foes=%d" % quest_enemies("ruin_scavengers").size())
	money = 10
	hero_e["hp"] = 26.0
	hero_e["target"] = null
	hero_e["manual_target"] = null
	hero_e["state"] = "idle"
	auto_suppress_t = 999.0
	var lost: bool = await _battle_wait(func() -> bool:
		return str(encounter_results.get("ruin_scavengers", "")) == "loss", 12000)
	if not lost:
		fails.append("r2_loss_not_triggered hp=%s" % str(hero_e["hp"]))
	if medical_debt <= 0:
		fails.append("r2_loss_no_debt")
	auto_suppress_t = 0.0
	var lbranch: bool = await _battle_wait(func() -> bool:
		return dlg_open and dlg.current_id == "ruin_scav_fight", 900)
	if not lbranch or _quest_ids() != ["ruin_scav_fight.03"]:
		fails.append("r2_loss_branch " + ",".join(_quest_ids()))
	_dlg_pick("ruin_scav_fight.03")
	if dlg.pending_node != "defeat_clinic":
		fails.append("r2_loss_pending=" + dlg.pending_node)
	if not await _quest_walk_talk(Vector3(4.4, 0, -3.1)):
		fails.append("r2_clinic_no_open")
	_dlg_pick("defeat_clinic.01")
	_dlg_pick("defeat_cost.01")
	# 战败后继续: 回废楼终端交涉清障并读终端
	hero_e["hp"] = 400.0
	if not await _quest_walk_talk(Vector3(-30.2, 0, 21.5)):
		fails.append("r2_ruin_return")
	_dlg_pick("ruin_entry.02")
	_dlg_pick("ruin_terminal.03")
	_p34_force_check(true, 12)
	_dlg_pick("ruin_cleanup.02")
	_dlg_pick("ruin_negotiate.01")
	if not dlg.flags.has("cleanup_truce"):
		fails.append("r2_continue_truce")
	close_dialogue()
	# 读档不复活剧情敌人/不重复奖励
	save_game()
	var foe_n := quest_enemies("cart_thugs").size() + quest_enemies("ruin_scavengers").size()
	dlg = DialogueManager.new(self)
	var keep34b: bool = p34_test
	p34_test = false
	load_save()
	p34_test = keep34b
	if quest_enemies("cart_thugs").size() + quest_enemies("ruin_scavengers").size() != foe_n:
		fails.append("r2_load_foes_changed")
	if str(encounter_results.get("cart_thugs", "")) != "win":
		fails.append("r2_load_result")
	print("P34A_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
		" connected=", dlg.connected_count(), " money=", money,
		" debt=", medical_debt)
	get_tree().quit()

## P3-4B 验收: 仓库/守卫链交涉/绕路失败/拒绝/贿赂/撤退重试胜/战败继续,
## 选择影响金钱关系物品, 日志不提前暴露, 存档不重复不复活
func p34b_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	if dlg.connected_count() != 238:
		fails.append("connected=%d" % dlg.connected_count())
	# ---- 路线1: 守卫接差事 -> 仓库交涉核查 -> 证件交回 -> 回报 ----
	_quest_reset()
	hero_e["hp"] = 240.0
	hero_e["maxhp"] = 240.0
	if objectives.any(func(ob: Dictionary) -> bool:
			return str(ob.get("id", "")).begins_with("chain_warehouse")):
		fails.append("objective_before_known")
	if not await _quest_walk_talk(Vector3(15.5, 0, 19.5)):
		fails.append("r1_guard_no_open")
	if dlg.current_id != "guard_hub":
		fails.append("r1_guard_entry=" + dlg.current_id)
	_dlg_pick("guard_hub.01")
	_dlg_pick("guard_job.01") # 接差事
	if not dlg.flags.has("guard_job"):
		fails.append("r1_guard_job")
	if not objectives.any(func(ob: Dictionary) -> bool:
			return str(ob.get("id", "")) == "chain_warehouse"):
		fails.append("r1_objective_missing")
	if not await _quest_walk_talk(Vector3(27.5, 0, -21.6)):
		fails.append("r1_warehouse_no_open")
	if dlg.current_id != "warehouse_entry":
		fails.append("r1_warehouse_entry=" + dlg.current_id)
	_dlg_pick("warehouse_entry.01") # 出示差事交涉进入
	_dlg_pick("warehouse_check.01")
	if dlg.current_id != "warehouse_records":
		fails.append("r1_records=" + dlg.current_id)
	_dlg_pick("warehouse_records.01")
	_dlg_pick("warehouse_list_copy.01") # 取得核查物品
	if int(dlg.quest_items.get("warehouse_list", 0)) != 1:
		fails.append("r1_list_item")
	_dlg_pick("warehouse_records.04")
	_dlg_pick("warehouse_badge.01") # 取得证件
	if int(dlg.quest_items.get("lihui_badge", 0)) != 1:
		fails.append("r1_badge_item")
	_dlg_pick("warehouse_records.05")
	if not await _quest_walk_talk(Vector3(27.5, 0, -21.6)):
		fails.append("r1_warehouse_retalk")
	_dlg_pick("warehouse_entry.04")
	_dlg_pick("warehouse_talk.05") # 交回证件 关系+1
	_dlg_pick("warehouse_report.01")
	if dlg.quest_items.has("lihui_badge") or not dlg.flags.has("badge_returned"):
		fails.append("r1_badge_return")
	if not await _quest_walk_talk(Vector3(15.5, 0, 19.5)):
		fails.append("r1_guard_report_no_open")
	if dlg.current_id != "guard_report":
		fails.append("r1_report_entry=" + dlg.current_id)
	_dlg_pick("guard_report.01") # 回报 +45 关系再+1
	if money != 105 or int(dlg.relationships.get("guard", 0)) != 2:
		fails.append("r1_paid money=%d rel=%d" % [money,
			int(dlg.relationships.get("guard", 0))])
	if not await _quest_walk_talk(Vector3(15.5, 0, 19.5)):
		fails.append("r1_guard_again")
	if "guard_hub.07" in _quest_ids():
		fails.append("r1_report_repeatable")
	close_dialogue()
	save_game()
	dlg = DialogueManager.new(self)
	objectives = []
	var keepb: bool = p34b_test
	p34b_test = false
	load_save()
	p34b_test = keepb
	if money != 105 or not dlg.flags.has("guard_paid") \
			or int(dlg.quest_items.get("warehouse_list", 0)) != 1:
		fails.append("r1_save_roundtrip money=%d" % money)
	# ---- 路线2: 绕路检定失败 -> 拒绝 -> 贿赂 -> 冲突撤退 -> 原位重试胜 ----
	_battle_reset()
	bag["w_katana"] = 1
	equip["main"] = "w_katana"
	switch_weapon("katana", true)
	weapon_skill["katana"] = 60.0
	update_hero_prof()
	hero_e["maxhp"] = 400.0
	hero_e["hp"] = 400.0
	if not await _quest_walk_talk(Vector3(27.5, 0, -21.6)):
		fails.append("r2_warehouse_no_open")
	_dlg_pick("warehouse_entry.03") # 绕路
	_p34_force_check(false, 11)
	_dlg_pick("warehouse_side.01") # 绕路检定失败被发现
	if dlg.current_id != "warehouse_caught":
		fails.append("r2_caught=" + dlg.current_id)
	_dlg_pick("warehouse_caught.02") # 离开, 不卡死
	if not await _quest_walk_talk(Vector3(27.5, 0, -21.6)):
		fails.append("r2_retalk")
	_dlg_pick("warehouse_entry.04")
	_dlg_pick("warehouse_talk.04") # 拒绝离开
	if not await _quest_walk_talk(Vector3(27.5, 0, -21.6)):
		fails.append("r2_retalk2")
	_dlg_pick("warehouse_entry.04")
	_dlg_pick("warehouse_talk.02")
	_dlg_pick("warehouse_bribe.01") # 贿赂 -20 进入
	if money != 40 or not dlg.flags.has("warehouse_bribed"):
		fails.append("r2_bribe money=%d" % money)
	_dlg_pick("warehouse_records.03")
	_p34_force_check(false, 12)
	_dlg_pick("warehouse_deep.02") # 交涉检定失败
	if dlg.current_id != "warehouse_argument_fail":
		fails.append("r2_argument_fail=" + dlg.current_id)
	_dlg_pick("warehouse_argument_fail.02") # 开战
	if dlg_open or quest_enemies("warehouse_guards").size() != 2:
		fails.append("r2_foes=%d" % quest_enemies("warehouse_guards").size())
	_v09_click_world(Vector3(0.0, 0, 0.0)) # 真实撤退回夜市
	var retreated: bool = await _battle_wait(func() -> bool:
		return str(encounter_results.get("warehouse_guards", "")) == "retreat", 12000)
	if not retreated:
		fails.append("r2_retreat_not_triggered")
	var rbranch: bool = await _battle_wait(func() -> bool:
		return dlg_open and dlg.current_id == "warehouse_fight", 900)
	if not rbranch or _quest_ids() != ["warehouse_fight.02"]:
		fails.append("r2_retreat_branch " + ",".join(_quest_ids()))
	_dlg_pick("warehouse_fight.02")
	# 撤退后回来重试: 存活者各自原位不聚集, 真实打赢
	if not await _quest_walk_talk(Vector3(27.5, 0, -21.6)):
		fails.append("r2_retry_no_open")
	_dlg_pick("warehouse_entry.03")
	_dlg_pick("warehouse_side.02")
	var foes2 := quest_enemies("warehouse_guards")
	if foes2.size() != 2:
		fails.append("r2_foes_duplicated=%d" % foes2.size())
	elif (foes2[0]["rig"] as Rig).position.distance_to(
			(foes2[1]["rig"] as Rig).position) < 3.0:
		fails.append("r2_retry_clustered")
	var won: bool = await _battle_wait(func() -> bool:
		return str(encounter_results.get("warehouse_guards", "")) == "win", 16000)
	if not won:
		fails.append("r2_win_not_triggered")
	var wbranch: bool = await _battle_wait(func() -> bool:
		return dlg_open and dlg.current_id == "warehouse_fight", 900)
	if not wbranch or _quest_ids() != ["warehouse_fight.01"]:
		fails.append("r2_win_branch " + ",".join(_quest_ids()))
	_dlg_pick("warehouse_fight.01")
	if dlg.current_id != "warehouse_records" \
			or int(dlg.relationships.get("guard", 0)) != -2:
		fails.append("r2_win_state rel=%d" % int(dlg.relationships.get("guard", 0)))
	_dlg_pick("warehouse_records.05")
	save_game()
	var foe_n := quest_enemies("warehouse_guards").size()
	var down_n := quest_enemies("warehouse_guards").filter(
		func(e: Dictionary) -> bool:
			return e["dead"] or str(e.get("down_state", "")) != "").size()
	dlg = DialogueManager.new(self)
	var keepb2: bool = p34b_test
	p34b_test = false
	load_save()
	p34b_test = keepb2
	if quest_enemies("warehouse_guards").size() != foe_n \
			or str(encounter_results.get("warehouse_guards", "")) != "win" \
			or money != 40:
		fails.append("r2_load_changed foes=%d money=%d" % [
			quest_enemies("warehouse_guards").size(), money])
	if quest_enemies("warehouse_guards").filter(
			func(e: Dictionary) -> bool:
				return e["dead"] or str(e.get("down_state", "")) != "").size() < down_n:
		fails.append("r2_load_revived")
	# ---- 路线3: 战败 -> 诊所债务 -> 回仓库继续不卡死 ----
	_battle_reset()
	hero_e["maxhp"] = 240.0
	hero_e["hp"] = 240.0
	if not await _quest_walk_talk(Vector3(27.5, 0, -21.6)):
		fails.append("r3_warehouse_no_open")
	_dlg_pick("warehouse_entry.04")
	_dlg_pick("warehouse_talk.03")
	_dlg_pick("warehouse_threat.01") # 开战
	if quest_enemies("warehouse_guards").size() != 2:
		fails.append("r3_foes=%d" % quest_enemies("warehouse_guards").size())
	money = 10
	hero_e["hp"] = 26.0
	hero_e["target"] = null
	hero_e["manual_target"] = null
	hero_e["state"] = "idle"
	auto_suppress_t = 999.0
	var lost: bool = await _battle_wait(func() -> bool:
		return str(encounter_results.get("warehouse_guards", "")) == "loss", 16000)
	if not lost:
		fails.append("r3_loss_not_triggered hp=%s" % str(hero_e["hp"]))
	if medical_debt <= 0:
		fails.append("r3_loss_no_debt")
	auto_suppress_t = 0.0
	var lbranch: bool = await _battle_wait(func() -> bool:
		return dlg_open and dlg.current_id == "warehouse_fight", 900)
	if not lbranch or _quest_ids() != ["warehouse_fight.03"]:
		fails.append("r3_loss_branch " + ",".join(_quest_ids()))
	_dlg_pick("warehouse_fight.03")
	if dlg.pending_node != "defeat_clinic":
		fails.append("r3_loss_pending=" + dlg.pending_node)
	if not await _quest_walk_talk(Vector3(4.4, 0, -3.1)):
		fails.append("r3_clinic_no_open")
	_dlg_pick("defeat_clinic.01")
	_dlg_pick("defeat_cost.01")
	hero_e["hp"] = 240.0
	if not await _quest_walk_talk(Vector3(27.5, 0, -21.6)):
		fails.append("r3_continue_no_open")
	if dlg.current_id != "warehouse_entry":
		fails.append("r3_continue_node=" + dlg.current_id)
	_dlg_pick("warehouse_entry.05") # 战败后仍可交涉/离开, 不卡死
	print("P34B_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
		" connected=", dlg.connected_count(), " money=", money,
		" debt=", medical_debt)
	get_tree().quit()

## P3-4C 验收: 三条实质不同结算路线 (全证据+战斗胜/部分证据/
## 证据不足+拒绝+债务), 真实走路交谈跨地点, 存档往返不重复不复活
func _p34c_seed(items: Array) -> void:
	_quest_reset()
	hero_e["hp"] = 240.0
	hero_e["maxhp"] = 240.0
	for it in items:
		dlg.flags[it] = true
		dlg.quest_items[it] = 1
	sync_chain_npcs()
	sync_story_objectives()

func _p34c_reload() -> void:
	save_game()
	dlg = DialogueManager.new(self)
	objectives = []
	var keep: bool = p34c_test
	p34c_test = false
	load_save()
	p34c_test = keep
	sync_chain_npcs()
	sync_story_objectives()

func p34c_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	if dlg.connected_count() != 238:
		fails.append("connected=%d" % dlg.connected_count())
	# 未接依赖仍禁用不模拟: 招募/护送
	dlg.start("bar_hub", "npc:bar")
	for row in dlg.visible_choices(dlg.current_node()):
		if str(row["choice"]["id"]) == "bar_hub.02" and row["enabled"]:
			fails.append("recruit_enabled")
	dlg.end_session()
	# ---- 路线1: 全证据+证人跨地点+听证战斗真实打赢 -> 结算 ----
	_battle_reset()
	bag["w_katana"] = 1
	equip["main"] = "w_katana"
	switch_weapon("katana", true)
	weapon_skill["katana"] = 60.0
	update_hero_prof()
	hero_e["maxhp"] = 400.0
	hero_e["hp"] = 400.0
	for it in ["ledger_copy", "heart_serial", "original_form", "warehouse_list"]:
		dlg.flags[it] = true
		dlg.quest_items[it] = 1
	money = 60
	sync_chain_npcs()
	sync_story_objectives()
	if not objectives.any(func(ob: Dictionary) -> bool:
			return str(ob.get("id", "")) == "chain_assembly"):
		fails.append("r1_objective_missing")
	if not await _quest_walk_talk(Vector3(0.0, 0, 1.6)):
		fails.append("r1_assembly_no_open")
	if dlg.current_id != "assembly_hub":
		fails.append("r1_entry=" + dlg.current_id)
	_dlg_pick("assembly_hub.01")
	_dlg_pick("assembly_evidence.01")
	_dlg_pick("assembly_readings.01") # 技术证据 flag
	_dlg_pick("assembly_evidence.02")
	_dlg_pick("assembly_forms.01") # 文书证据 flag
	_dlg_pick("assembly_evidence.04")
	_dlg_pick("assembly_hub.02")
	_dlg_pick("assembly_people.01") # 跨地点找证人, 自己走过去
	if dlg_open or dlg.pending_node != "clinic_witness":
		fails.append("r1_cross pending=" + dlg.pending_node)
	if not await _quest_walk_talk(Vector3(4.4, 0, -3.1)):
		fails.append("r1_witness_no_open")
	_dlg_pick("clinic_witness.01")
	if not dlg.flags.has("doctor_witness"):
		fails.append("r1_witness_flag")
	if not await _quest_walk_talk(Vector3(0.0, 0, 1.6)):
		fails.append("r1_return_no_open")
	_dlg_pick("assembly_hub.03")
	if "assembly_moratorium.01" not in _quest_ids():
		fails.append("r1_hearing_locked " + ",".join(_quest_ids()))
	_dlg_pick("assembly_moratorium.01")
	_dlg_pick("assembly_hearing.03") # 开战: 关对话生成唯一任务敌人
	if dlg_open or quest_enemies("assembly_intruders").size() != 3:
		fails.append("r1_foes=%d" % quest_enemies("assembly_intruders").size())
	var won: bool = await _battle_wait(func() -> bool:
		return str(encounter_results.get("assembly_intruders", "")) == "win", 24000)
	if not won:
		fails.append("r1_win_not_triggered hp=%s" % str(hero_e["hp"]))
	var wbranch: bool = await _battle_wait(func() -> bool:
		return dlg_open and dlg.current_id == "assembly_fight", 900)
	if not wbranch or _quest_ids() != ["assembly_fight.01"]:
		fails.append("r1_win_branch " + ",".join(_quest_ids()))
	_dlg_pick("assembly_fight.01")
	_dlg_pick("assembly_standdown.01") # 结算 (一次性)
	if not dlg.flags.has("resolution") or not dlg.flags.has("ending_joint"):
		fails.append("r1_resolution")
	_dlg_pick("end_joint.01")
	if dlg_open:
		fails.append("r1_end_not_closed")
	for n in npcs:
		if bool(n.get("assembly", false)) and (n["rig"] as Rig).visible:
			fails.append("r1_assembly_npc_still_there")
	# 结算后收束走访 + 自由休息 (旅馆真实扣费)
	if not await _quest_walk_talk(Vector3(4.4, 0, -3.1)):
		fails.append("r1_after_no_open")
	if dlg.current_id != "after_joint_clinic":
		fails.append("r1_after_entry=" + dlg.current_id)
	_dlg_pick("after_joint_clinic.03")
	var money_before := money
	if not await _quest_walk_talk(Vector3(-25.4, 0, 2.5)):
		fails.append("r1_hotel_no_open")
	_dlg_pick("hotel_hub.01")
	_dlg_pick("hotel_bed.01") # 结算后仍可休息 €18
	if money != money_before - 18:
		fails.append("r1_rest money=%d" % money)
	var foe_n := quest_enemies("assembly_intruders").size()
	var down_n := quest_enemies("assembly_intruders").filter(
		func(e: Dictionary) -> bool:
			return e["dead"] or str(e.get("down_state", "")) != "").size()
	_p34c_reload()
	if not dlg.flags.has("resolution") or money != money_before - 18:
		fails.append("r1_save_roundtrip money=%d" % money)
	if quest_enemies("assembly_intruders").size() != foe_n \
			or quest_enemies("assembly_intruders").filter(
				func(e: Dictionary) -> bool:
					return e["dead"] or str(e.get("down_state", "")) != "").size() < down_n:
		fails.append("r1_load_revived")
	# ---- 路线2: 部分证据 -> 有效收束路线 (不强迫补齐支线) ----
	_p34c_seed(["ledger_copy", "heart_serial"])
	money = 60
	if not await _quest_walk_talk(Vector3(0.0, 0, 1.6)):
		fails.append("r2_assembly_no_open")
	_dlg_pick("assembly_hub.01")
	_dlg_pick("assembly_evidence.01")
	_dlg_pick("assembly_readings.01")
	_dlg_pick("assembly_evidence.04")
	_dlg_pick("assembly_hub.03")
	if "assembly_moratorium.01" in _quest_ids():
		fails.append("r2_hearing_should_lock")
	if "assembly_moratorium.02" not in _quest_ids():
		fails.append("r2_partial_missing " + ",".join(_quest_ids()))
	_dlg_pick("assembly_moratorium.02")
	_dlg_pick("assembly_partial.01") # 部分证据结算
	if not dlg.flags.has("resolution") or not dlg.flags.has("ending_delay"):
		fails.append("r2_resolution")
	_dlg_pick("end_delay.01")
	# delay 收束: 中央广场 NPC 留待交谈, 一次性
	if not await _quest_walk_talk(Vector3(0.0, 0, 1.6)):
		fails.append("r2_after_no_open")
	if dlg.current_id != "after_delay_street":
		fails.append("r2_after_entry=" + dlg.current_id)
	_dlg_pick("after_delay_street.01")
	_p34c_reload()
	if not dlg.flags.has("ending_delay") or money != 60:
		fails.append("r2_save_roundtrip money=%d" % money)
	for n in npcs:
		if bool(n.get("assembly", false)) and (n["rig"] as Rig).visible:
			fails.append("r2_assembly_npc_still_there")
	# ---- 路线3: 证据不足+拒绝合作+债务 -> 另一结算分支 ----
	_p34c_seed(["ledger_copy"])
	money = 60
	medical_debt = 80
	if not await _quest_walk_talk(Vector3(0.0, 0, 1.6)):
		fails.append("r3_assembly_no_open")
	_dlg_pick("assembly_hub.03")
	if "assembly_moratorium.01" in _quest_ids() \
			or "assembly_moratorium.02" in _quest_ids():
		fails.append("r3_insufficient_should_lock")
	_dlg_pick("assembly_moratorium.03") # 回证据页看缺什么
	_dlg_pick("assembly_evidence.03")
	_dlg_pick("assembly_missing.04")
	_dlg_pick("assembly_hub.04") # 交换页: 出售/销毁选项真实可选后返回
	_dlg_pick("assembly_exchange.03")
	if "assembly_sell.01" not in _quest_ids():
		fails.append("r3_sell_missing")
	_dlg_pick("assembly_sell.02")
	_dlg_pick("assembly_hub.05")
	if "assembly_burn.01" not in _quest_ids():
		fails.append("r3_burn_missing")
	_dlg_pick("assembly_burn.03")
	_dlg_pick("assembly_hub.04")
	_dlg_pick("assembly_exchange.01") # 跨地点去西街口
	if dlg_open or dlg.pending_node != "gang_ledger":
		fails.append("r3_cross pending=" + dlg.pending_node)
	if not await _quest_walk_talk(Vector3(-17.0, 0, 22.0)):
		fails.append("r3_gang_no_open")
	if dlg.current_id != "gang_ledger":
		fails.append("r3_gang_entry=" + dlg.current_id)
	_dlg_pick("gang_ledger.03") # 先拒绝, 回 hub 不卡死
	_dlg_pick("gang_hub.05") # 再谈
	_dlg_pick("gang_ledger.02") # 结算 +100, 一半抵医疗债务
	if not dlg.flags.has("ending_gang") or money != 110 or medical_debt != 30:
		fails.append("r3_resolution money=%d debt=%d" % [money, medical_debt])
	if int(dlg.relationships.get("gang", 0)) != 3 \
			or int(dlg.relationships.get("guard", 0)) != -2:
		fails.append("r3_relations")
	_dlg_pick("end_gang.01")
	# 结算后收束走访 (集市) + 不重复奖励
	if not await _quest_walk_talk(Vector3(1.99, 0, -5.87)):
		fails.append("r3_after_no_open")
	if dlg.current_id != "after_gang_market":
		fails.append("r3_after_entry=" + dlg.current_id)
	_dlg_pick("after_gang_market.02")
	if not await _quest_walk_talk(Vector3(-17.0, 0, 22.0)):
		fails.append("r3_gang_again")
	if "gang_hub.05" in _quest_ids():
		fails.append("r3_resolution_repeatable")
	close_dialogue()
	_p34c_reload()
	if not dlg.flags.has("ending_gang") or money != 110 or medical_debt != 30:
		fails.append("r3_save_roundtrip money=%d debt=%d" % [money, medical_debt])
	print("P34C_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
		" connected=", dlg.connected_count(), " money=", money,
		" debt=", medical_debt)
	get_tree().quit()

## S2验收: 探索间歇/危险/真实交战/对话duck/结束回环境/音量保存
func mus_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	unlock_audio()
	_park_all_foes()
	hero_e["dead"] = false
	hero_e["hp"] = hero_e["maxhp"]
	(hero_e["rig"] as Rig).position = Vector3(0, 0, 0)
	dlg_open = false
	if music_streams.size() != 3 or music_players.size() != 2:
		fails.append("tracks=%d players=%d" % [music_streams.size(), music_players.size()])
	# 探索: 等待期安静, 之后渐入
	music_state = "quiet"
	music_track = ""
	music_explore_wait = 4.5
	for i in range(30):
		update_music(0.1)
	if music_state != "quiet":
		fails.append("explore_too_early")
	for i in range(40):
		update_music(0.1)
	if music_state != "explore" or float(music_levels[music_cur_idx]) < 0.05:
		fails.append("explore_no_start state=" + music_state)
	# 远处红名不触发战斗曲
	var foe: Dictionary = entities[1]
	foe["parked"] = false
	(foe["rig"] as Rig).visible = true
	(foe["rig"] as Rig).position = Vector3(30, 0, 0)
	foe["aggro"] = true
	foe["target"] = hero_e
	foe["dead"] = false
	for i in range(20):
		update_music(0.1)
	if music_state == "combat":
		fails.append("far_enemy_triggered_combat")
	# 废楼危险区 tension (先脱战)
	foe["aggro"] = false
	foe["target"] = null
	music_combat_hold = 0.0
	music_switch_cd = 0.0
	(hero_e["rig"] as Rig).position = Vector3(-34.5, 0, 21.5)
	for i in range(40):
		update_music(0.1)
	if music_state != "tension":
		fails.append("tension_no_start state=" + music_state)
	# 真实交战 combat
	(foe["rig"] as Rig).position = Vector3(-32.5, 0, 21.5)
	foe["aggro"] = true
	foe["target"] = hero_e
	for i in range(30):
		update_music(0.1)
	if music_state != "combat" or float(music_levels[music_cur_idx]) < 0.15:
		fails.append("combat_no_start state=" + music_state)
	if int(music_snapshot()["playing"]) > 2:
		fails.append("players_overlap")
	# 对话 duck -10dB
	dlg_open = true
	for i in range(30):
		update_music(0.1)
	if music_duck_db > -8.0:
		fails.append("dlg_duck=%.1f" % music_duck_db)
	dlg_open = false
	for i in range(40):
		update_music(0.1)
	if music_duck_db < -1.0:
		fails.append("dlg_duck_not_recovered=%.1f" % music_duck_db)
	# 战斗结束: hold 5s 后淡出回 quiet/tension (仍在废楼=tension)
	foe["aggro"] = false
	foe["target"] = null
	hero_e["target"] = null
	hero_e["state"] = "idle"
	for i in range(30):
		update_music(0.1)
	if music_state != "combat":
		fails.append("combat_ended_too_fast")
	for i in range(60):
		update_music(0.1)
	if music_state != "tension":
		fails.append("after_combat_state=" + music_state)
	# 探索完整播完 -> 静默30-75s -> 重新播放必须从0秒
	# (回归: _music_switch 保存位置曾覆盖归零, 下次从曲末续播)
	(hero_e["rig"] as Rig).position = Vector3(0, 0, 0)
	music_switch_cd = 0.0
	music_state = "explore"
	music_track = ""
	music_pos["explore"] = 70.0 # 模拟已播到曲末附近
	music_explore_finished = false
	_music_switch("explore")
	music_switch_cd = 0.0
	music_explore_t = 76.7
	for i in range(10):
		update_music(0.1)
	if music_state != "quiet" or music_explore_wait < 25.0:
		fails.append("explore_not_intermittent wait=%.0f" % music_explore_wait)
	if float(music_pos.get("explore", -1.0)) != 0.0:
		fails.append("explore_pos_not_reset=%.1f" % float(music_pos.get("explore", -1.0)))
	music_explore_wait = 0.0
	music_switch_cd = 0.0
	for i in range(10):
		update_music(0.1)
	if music_state != "explore" or music_explore_t > 2.0:
		fails.append("explore_restart_not_zero state=%s t=%.1f" % [music_state, music_explore_t])
	var restart_pos := (music_players[music_cur_idx] as AudioStreamPlayer).get_playback_position()
	if restart_pos > 3.0:
		fails.append("explore_restart_pos=%.1f" % restart_pos)
	# 被战斗打断则续播: 播到中段切 combat, 回 explore 位置保留
	music_pos["explore"] = 40.0
	music_explore_t = 40.0
	(music_players[music_cur_idx] as AudioStreamPlayer).seek(40.0)
	music_explore_finished = false
	music_switch_cd = 0.0
	_music_switch("combat")
	if float(music_pos.get("explore", 0.0)) < 35.0:
		fails.append("combat_interrupt_pos_lost=%.1f" % float(music_pos.get("explore", 0.0)))
	music_switch_cd = 0.0
	_music_switch("explore")
	if music_explore_t < 35.0:
		fails.append("combat_interrupt_not_resumed t=%.1f" % music_explore_t)
	# 音量保存往返 + 设0静音不影响 amb/sfx
	music_volume = 0.30
	apply_music_bus()
	save_game()
	music_volume = 0.45
	var keep_mus: bool = mus_test
	mus_test = false
	load_save()
	mus_test = keep_mus
	if absf(music_volume - 0.30) > 0.001:
		fails.append("volume_roundtrip=%.2f" % music_volume)
	music_volume = 0.0
	apply_music_bus()
	if not AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")):
		fails.append("music_not_muted")
	if AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")):
		fails.append("sfx_muted_by_music")
	music_volume = 0.45
	apply_music_bus()
	print("MUS_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
		" snap=", music_snapshot())
	get_tree().quit()

## S2录像: 探索安静->渐入->开战切换->对话降->结束回环境 (打码)
func mus_demo_update(delta: float) -> void:
	mus_demo_t += delta
	var hp: Vector3 = (hero_e["rig"] as Rig).position
	match mus_demo_step:
		0:
			if mus_demo_t > 0.5:
				dlg_mask_text = true
				unlock_audio()
				_park_all_foes()
				(hero_e["rig"] as Rig).position = Vector3(0, 0, 0)
				hero_e["state"] = "idle"
				hero_e["hp"] = hero_e["maxhp"]
				music_explore_wait = 3.0
				mus_demo_step = 1; mus_demo_t = 0.0
		1: # 安静探索 -> 音乐渐入后走向敌人开战
			if mus_demo_t > 9.0:
				var foe: Dictionary = entities[1]
				foe["parked"] = false
				(foe["rig"] as Rig).visible = true
				(foe["label"] as Label3D).visible = true
				(foe["bar"] as Label3D).visible = true
				(foe["rig"] as Rig).position = Vector3(3.5, 0, 0.5)
				foe["hp"] = foe["maxhp"]
				foe["dead"] = false
				cmd_attack(foe)
				mus_demo_step = 2; mus_demo_t = 0.0
		2: # 交战中开对话降音乐
			if mus_demo_t > 10.0:
				open_dialogue("npc:doctor")
				mus_demo_step = 3; mus_demo_t = 0.0
		3:
			if mus_demo_t > 5.0:
				close_dialogue()
				# 结束战斗: 敌人撤退离场
				var foe2: Dictionary = entities[1]
				foe2["aggro"] = false
				foe2["target"] = null
				foe2["state"] = "flee"
				foe2["flee_dest"] = EXIT_POINTS[1]
				hero_e["target"] = null
				hero_e["state"] = "idle"
				mus_demo_step = 4; mus_demo_t = 0.0
		4: # hold+淡出回环境音
			if mus_demo_t > 12.0:
				print("MUS_DEMO_DONE snap=", music_snapshot())
				get_tree().quit()

## NPC巡查: 长时间模拟闲逛/店员/剧情NPC, 卡死/重叠/穿障碍统计
func npc_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	var wander: Array = []
	var keepers := 0
	for n in npcs:
		if bool(n.get("wander", false)):
			wander.append(n)
		if n.has("keeper"):
			keepers += 1
	if wander.is_empty() or keepers < 5:
		fails.append("counts wander=%d keepers=%d" % [wander.size(), keepers])
	# 人为卡位: 一名闲逛者目标设到摊位障碍内, 看门狗应放弃不僵住
	var victim: Dictionary = wander[0]
	(victim["rig"] as Rig).position = Vector3(-6.3, 0, -2.2)
	victim["target"] = Vector3(-6.3, 0, -5.0) # 串燒摊内不可达
	victim["path"] = []
	victim["wait_t"] = 0.0
	var travel: Array = []
	var still_max: Array = []
	var still_cur: Array = []
	for n in wander:
		travel.append(0.0)
		still_max.append(0.0)
		still_cur.append(0.0)
	var keeper_pose0: Vector3 = Vector3.ZERO
	for n in npcs:
		if n.has("keeper"):
			keeper_pose0 = (n["rig"] as Rig).hand_r.position
			break
	# 加速模拟 240 游戏秒 (0.05步长), 只推进NPC作息
	var sim_t := 0.0
	var prev_pos: Array = []
	for n in wander:
		prev_pos.append((n["rig"] as Rig).position)
	var sim_step := 0
	npc_sim_fast = true
	while sim_t < 240.0:
		game_t += 0.1
		sim_t += 0.1
		sim_step += 1
		for n in npcs:
			if not (n["rig"] as Rig).visible:
				continue
			if bool(n.get("wander", false)):
				update_npc(n, 0.1)
		for wi in range(wander.size()):
			var n: Dictionary = wander[wi]
			var pos: Vector3 = (n["rig"] as Rig).position
			var moved: float = pos.distance_to(prev_pos[wi])
			travel[wi] = float(travel[wi]) + moved
			var tgt: Vector3 = n["target"]
			if tgt.distance_to(pos) > 0.5 and moved < 0.002:
				still_cur[wi] = float(still_cur[wi]) + 0.1
				still_max[wi] = maxf(float(still_max[wi]), float(still_cur[wi]))
			else:
				still_cur[wi] = 0.0
			prev_pos[wi] = pos
	npc_sim_fast = false
	var stuck := 0
	var min_travel := 1e9
	var max_still := 0.0
	var unstuck_total := 0
	for wi in range(wander.size()):
		min_travel = minf(min_travel, float(travel[wi]))
		max_still = maxf(max_still, float(still_max[wi]))
		unstuck_total += int(wander[wi].get("unstuck_n", 0))
		if float(still_max[wi]) > 8.0:
			stuck += 1
	if stuck > 0:
		fails.append("stuck=%d max_still=%.1f" % [stuck, max_still])
	if min_travel < 20.0:
		fails.append("wander_min_travel=%.1f" % min_travel)
	# 终态巡查: 不在障碍内 (collide推离量小), 彼此不重叠
	var in_obstacle := 0
	for n in wander:
		var pos2: Vector3 = (n["rig"] as Rig).position
		if collide(pos2).distance_to(pos2) > 0.05:
			in_obstacle += 1
	if in_obstacle > 0:
		fails.append("in_obstacle=%d" % in_obstacle)
	var overlap := 0
	for i in range(npcs.size()):
		if not (npcs[i]["rig"] as Rig).visible:
			continue
		for j in range(i + 1, npcs.size()):
			if not (npcs[j]["rig"] as Rig).visible:
				continue
			if (npcs[i]["rig"] as Rig).position.distance_to(
					(npcs[j]["rig"] as Rig).position) < 0.45:
				overlap += 1
	if overlap > 0:
		fails.append("overlap_pairs=%d" % overlap)
	# 截图复现: 闲逛者贴诊所旁箱堆(4.3,-4.2)目标在箱后, 应绕行/放弃不冻结
	var crate_v: Dictionary = wander[1]
	(crate_v["rig"] as Rig).position = Vector3(4.4, 0, -3.1)
	crate_v["target"] = Vector3(4.3, 0, -5.6)
	crate_v["path"] = []
	crate_v["wait_t"] = 0.0
	var crate_pos0: Vector3 = (crate_v["rig"] as Rig).position
	for _ci in range(120):
		game_t += 0.1
		update_npc(crate_v, 0.1)
	var crate_moved: float = (crate_v["rig"] as Rig).position.distance_to(crate_pos0)
	if crate_moved < 0.3 and int(crate_v.get("unstuck_n", 0)) == 0:
		fails.append("crate_frozen moved=%.2f" % crate_moved)
	# 全类型动画冻结审计: 可见NPC采样手/头/脚关节, 3秒内须有可见微动;
	# 待机双脚前后差>0.35=迈步冻结姿 (截图根因) 直接判失败
	var frozen := 0
	var stride_pose := 0
	var joint0: Array = []
	for n in npcs:
		var r0: Rig = n["rig"]
		joint0.append([r0.hand_r.position, r0.head.position, r0.foot_r.position])
	for _fi in range(30):
		game_t += 0.1
		for n in npcs:
			if (n["rig"] as Rig).visible:
				update_npc(n, 0.1)
	for idx in range(npcs.size()):
		var n2: Dictionary = npcs[idx]
		var r2: Rig = n2["rig"]
		if not r2.visible:
			continue
		var jm: float = r2.hand_r.position.distance_to(joint0[idx][0]) \
			+ r2.head.position.distance_to(joint0[idx][1]) \
			+ r2.foot_r.position.distance_to(joint0[idx][2])
		if jm < 0.01:
			frozen += 1
		if not bool(n2.get("wander", false)) \
				and absf(r2.foot_r.position.z - r2.foot_l.position.z) > 0.35:
			stride_pose += 1
	if frozen > 0:
		fails.append("anim_frozen=%d" % frozen)
	if stride_pose > 0:
		fails.append("stride_pose=%d" % stride_pose)
	# 女性叉腰待机: 诊所医生双手叉腰/肘外张, 采样摇摆位移
	var doctor := npc_by_key("npc:doctor")
	if doctor.is_empty():
		fails.append("doctor_missing")
	else:
		(doctor["rig"] as Rig).visible = true
		game_t = 10.0
		_apply_npc_idle(doctor)
		var dr: Rig = doctor["rig"]
		var wr0 := dr.hand_r.position
		var hips0 := dr.hips.position
		if not (dr.hand_r.position.x > 0.12 and dr.hand_l.position.x < -0.12 \
				and dr.hand_r.position.y > 0.92 and dr.hand_r.position.y < 1.10 \
				and dr.hand_l.position.y > 0.92 and dr.hand_l.position.y < 1.10 \
				and absf(dr.fore_r.position.x) > 0.32 \
				and absf(dr.fore_l.position.x) > 0.32):
			fails.append("woman_not_hands_on_hips wr=%s wl=%s elr=%s ell=%s" % [
				str(dr.hand_r.position), str(dr.hand_l.position),
				str(dr.fore_r.position), str(dr.fore_l.position)])
		var sway_max := 0.0
		for _si in range(40):
			game_t += 0.1
			_apply_npc_idle(doctor)
			sway_max = maxf(sway_max, dr.hand_r.position.distance_to(wr0) \
				+ dr.hips.position.distance_to(hips0))
		if sway_max < 0.015:
			fails.append("woman_idle_no_sway=%.3f" % sway_max)
	# 戴帽老人背手: 双手腰后/肘贴身, 肩盖长椭球覆盖上臂顶端
	var old_n := {}
	for n3 in npcs:
		if str(n3.get("style", "")) == "oldman":
			old_n = n3
			break
	if old_n.is_empty():
		fails.append("oldman_missing")
	else:
		(old_n["rig"] as Rig).visible = true
		game_t = 12.0
		_apply_npc_idle(old_n)
		var orr: Rig = old_n["rig"]
		if not (orr.hand_r.position.z < -0.18 and orr.hand_l.position.z < -0.18 \
				and absf(orr.fore_r.position.x) < 0.36 \
				and absf(orr.fore_l.position.x) < 0.36):
			fails.append("oldman_not_hands_behind wr=%s wl=%s elr=%s" % [
				str(orr.hand_r.position), str(orr.hand_l.position),
				str(orr.fore_r.position)])
		for r3 in rigs:
			if r3["rig"] == orr:
				var caps: Array = (r3["actor"] as Node3D).shoulder_caps
				if caps.is_empty() or (caps[0] as MeshInstance3D).scale.y < 0.25:
					fails.append("shoulder_cap_too_short")
				break
	# 三名NPC贴同一点: 全局分离推开不贴身; 相向行走让行不卡死
	if wander.size() >= 3:
		for ti3 in range(3):
			(wander[ti3]["rig"] as Rig).position = Vector3(0, 0, 0)
			(wander[ti3]["rig"] as Rig).visible = true
		separate_npcs()
		var min_pair := 9.9
		for ai in range(3):
			for bi in range(ai + 1, 3):
				min_pair = minf(min_pair, (wander[ai]["rig"] as Rig).position \
					.distance_to((wander[bi]["rig"] as Rig).position))
		if min_pair < 0.58:
			fails.append("npc_trio_still_stuck min_pair=%.2f" % min_pair)
		var ha: Dictionary = wander[0]
		var hb: Dictionary = wander[1]
		(ha["rig"] as Rig).position = Vector3(-3.0, 0, 0)
		(hb["rig"] as Rig).position = Vector3(3.0, 0, 0)
		ha["path"] = []; hb["path"] = []
		ha["vel"] = Vector3.ZERO; hb["vel"] = Vector3.ZERO
		var head_min := 9.9
		for _hi in range(160):
			game_t += 0.05
			_npc_path_move(ha, 0.05, Vector3(3.0, 0, 0), 1.15)
			_npc_path_move(hb, 0.05, Vector3(-3.0, 0, 0), 1.15)
			separate_npcs()
			head_min = minf(head_min, (ha["rig"] as Rig).position \
				.distance_to((hb["rig"] as Rig).position))
		if (ha["rig"] as Rig).position.x < 1.8 or (hb["rig"] as Rig).position.x > -1.8:
			fails.append("npc_headon_stuck ax=%.2f bx=%.2f" % [
				(ha["rig"] as Rig).position.x, (hb["rig"] as Rig).position.x])
		if head_min < 0.40:
			fails.append("npc_headon_overlap min=%.2f" % head_min)
	# 全NPC肩盖覆盖上臂顶 (待机/行走同口径)
	var cap_short := 0
	for r4 in rigs:
		var caps2: Array = (r4["actor"] as Node3D).shoulder_caps
		for cap2 in caps2:
			if (cap2 as MeshInstance3D).scale.y < 0.22:
				cap_short += 1
	if cap_short > 0:
		fails.append("shoulder_caps_short=%d" % cap_short)
	# 故事NPC小字名字: 医生有/路人无/字号克制
	refresh_npc_name_labels()
	var doc_lab: Label3D = doctor.get("name_label", null) \
		if not doctor.is_empty() else null
	if doc_lab == null or doc_lab.text != "诊所医生" \
			or doc_lab.pixel_size > 0.0018:
		fails.append("story_name_label_missing")
	var story_labels := 0
	for n6 in npcs:
		if n6.has("name_label"):
			story_labels += 1
		if bool(n6.get("wander", false)) and n6.has("name_label"):
			fails.append("wander_has_name_label")
			break
	if story_labels < 12:
		fails.append("story_labels=%d" % story_labels)
	# 低边推广: 无剧情路人(闲逛+静态)全低边, 剧情/店员不低边
	var low_n := 0
	var low_tris := 0
	for n7 in npcs:
		var is_low := bool(n7.get("lowpoly", false))
		if is_low:
			low_n += 1
			for r5 in rigs:
				if r5["rig"] == n7["rig"]:
					low_tris += int((r5["actor"] as Node3D).tri_count())
					break
		if bool(n7.get("wander", false)) and not is_low:
			fails.append("wander_not_lowpoly")
		if (n7.has("dlg_trigger") or n7.has("keeper")) and is_low:
			fails.append("story_or_keeper_lowpoly")
	if low_n != 8:
		fails.append("lowpoly_n=%d" % low_n)
	print("[lowpoly] promoted n=", low_n, " tris_total=", low_tris)
	# 店员营业动作在动 (手腕位移), 非僵住
	var keeper_moved := 0.0
	for n in npcs:
		if n.has("keeper"):
			game_t += 1.7
			update_npc(n, 0.1)
			keeper_moved = (n["rig"] as Rig).hand_r.position.distance_to(keeper_pose0)
			break
	if keeper_moved < 0.01:
		fails.append("keeper_frozen")
	if DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(
			ProjectSettings.globalize_path("res://export/shots-p3-4a-fix"))
		for shot in [["npc_market", Vector3(-2, 0.6, -2)],
				["npc_west", Vector3(-21, 0.6, 0)],
				["npc_ruin", Vector3(-33, 0.6, 21)]]:
			cam_target = shot[1]
			cam_ortho = 13.0
			set_camera(cam_target, cam_ortho)
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(
				"res://export/shots-p3-4a-fix/" + str(shot[0]) + ".png")
		print("NPC_SHOTS_SAVED")
	print("NPC_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
		" npcs=", npcs.size(), " wander=", wander.size(), " keepers=", keepers,
		" sim=240s min_travel=%.1f max_still=%.1fs unstuck=%d overlap=%d" % [
			min_travel, max_still, unstuck_total, overlap])
	get_tree().quit()

## P3-4A修复验收四步: 1原位置 2撤退不覆盖出生点 3重试各自原位
## 4保存读档后重试原位; 已死亡清理的剧情敌人不复活
func retry_audit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fails: Array = []
	_battle_reset()
	hero_e["maxhp"] = 400.0
	hero_e["hp"] = 400.0
	if not await _quest_walk_talk(Vector3(1.99, 0, -5.87)):
		fails.append("market_no_open")
	_dlg_pick("market_hub.02")
	_dlg_pick("market_work.01")
	if not await _quest_walk_talk(Vector3(-21.2, 0, 0.8)):
		fails.append("cart_no_open")
	_dlg_pick("cart_alley.02") # 开战
	var foes := quest_enemies("cart_thugs")
	if foes.size() != 2:
		fails.append("foes=%d" % foes.size())
	# 1 原位置: spawn_home 与规格表一致且两人分散
	var origins := {}
	for e in foes:
		origins[str(e["story_id"])] = quest_spawn_home(e)
		if (e.get("spawn_home", Vector3.ZERO) as Vector3).distance_to(
				quest_spawn_home(e)) > 0.01:
			fails.append("spawn_home_mismatch_" + str(e["story_id"]))
	if foes.size() == 2 and (origins["cart_thugs:a"] as Vector3).distance_to(
			origins["cart_thugs:b"]) < 2.5:
		fails.append("origins_clustered")
	# 一名已死亡并清理, 后续重试/读档不得复活
	var foe_b: Dictionary = foes[1] if foes.size() > 1 else {}
	if not foe_b.is_empty():
		kill_entity(foe_b, (hero_e["rig"] as Rig).position, hero_e,
			{"move": "面", "overkill": 999.0})
		if str(foe_b.get("down_state", "")) != "dead":
			fails.append("foe_b_not_dead")
		cleanup_body(foe_b)
	# 2 撤退: 真实走离区域, 出生点不被街口覆盖
	_v09_click_world(Vector3(2.0, 0, -2.0))
	var retreated: bool = await _battle_wait(func() -> bool:
		return str(encounter_results.get("cart_thugs", "")) == "retreat", 9000)
	if not retreated:
		fails.append("retreat_not_triggered")
	var foe_a: Dictionary = foes[0] if not foes.is_empty() else {}
	if not foe_a.is_empty():
		if (foe_a.get("spawn_home", Vector3.ZERO) as Vector3).distance_to(
				origins["cart_thugs:a"]) > 0.01:
			fails.append("retreat_overwrote_spawn_home")
		if (foe_a.get("home", Vector3.ZERO) as Vector3).distance_to(
				origins["cart_thugs:a"]) > 0.01:
			fails.append("retreat_overwrote_home")
	var rbranch: bool = await _battle_wait(func() -> bool:
		return dlg_open and dlg.current_id == "cart_combat", 900)
	if not rbranch:
		fails.append("retreat_branch")
	_dlg_pick("cart_combat.02")
	_dlg_pick("cart_retreat.01")
	# 3 重试: 存活者回各自原位, 已清理者不复活
	if not await _quest_walk_talk(Vector3(-21.2, 0, 0.8)):
		fails.append("retry_no_open")
	_dlg_pick("cart_alley.02")
	if (foe_a["rig"] as Rig).position.distance_to(origins["cart_thugs:a"]) > 0.6:
		fails.append("retry_not_origin pos=" + str((foe_a["rig"] as Rig).position))
	if not bool(foe_b.get("freed", false)) or str(foe_b.get("state", "")) != "cleaned":
		fails.append("cleaned_revived_on_retry")
	# 再次撤退后保存退出读档
	_v09_click_world(Vector3(2.0, 0, -2.0))
	var retreated2: bool = await _battle_wait(func() -> bool:
		return str(encounter_results.get("cart_thugs", "")) == "retreat", 9000)
	if not retreated2:
		fails.append("retreat2_not_triggered")
	var rbranch2: bool = await _battle_wait(func() -> bool:
		return dlg_open and dlg.current_id == "cart_combat", 900)
	if not rbranch2:
		fails.append("retreat2_branch")
	_dlg_pick("cart_combat.02")
	_dlg_pick("cart_retreat.01")
	close_dialogue()
	save_game()
	dlg = DialogueManager.new(self)
	var keep_r: bool = retry_test
	retry_test = false
	load_save()
	retry_test = keep_r
	# 4 读档: 出生点仍为原位, 已清理者不重建
	var loaded := quest_enemies("cart_thugs").filter(func(e: Dictionary) -> bool:
		return not bool(e.get("freed", false)))
	if loaded.size() != 1:
		fails.append("load_foes=%d" % loaded.size())
	if str(story_states.get("cart_thugs:b", "")) != "cleaned":
		fails.append("load_cleaned_state")
	var loaded_a: Dictionary = loaded[0] if not loaded.is_empty() else {}
	if not loaded_a.is_empty() and (loaded_a.get("spawn_home", Vector3.ZERO) as Vector3) \
			.distance_to(origins["cart_thugs:a"]) > 0.01:
		fails.append("load_spawn_home_changed")
	if not await _quest_walk_talk(Vector3(-21.2, 0, 0.8)):
		fails.append("load_retry_no_open")
	_dlg_pick("cart_alley.02")
	if not loaded_a.is_empty() and (loaded_a["rig"] as Rig).position.distance_to(
			origins["cart_thugs:a"]) > 0.6:
		fails.append("load_retry_not_origin pos="
			+ str((loaded_a["rig"] as Rig).position))
	if quest_enemies("cart_thugs").filter(func(e: Dictionary) -> bool:
			return not bool(e.get("freed", false))).size() != 1:
		fails.append("load_retry_revived_cleaned")
	# 截图: 重试原位分散 (非headless时)
	if DisplayServer.get_name() != "headless" and not loaded_a.is_empty():
		loaded_a["aggro"] = false
		loaded_a["state"] = "idle"
		loaded_a["act"] = {}
		hero_e["aggro"] = false
		hero_e["state"] = "idle"
		hero_e["act"] = {}
		hero_e["target"] = null
		(hero_e["rig"] as Rig).position = Vector3(-20.0, 0, 5.2)
		cam_target = Vector3(-20.0, 0.6, 2.0)
		cam_ortho = 11.0
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(
			ProjectSettings.globalize_path("res://export/shots-p3-4a-fix"))
		var img := get_viewport().get_texture().get_image()
		img.save_png("res://export/shots-p3-4a-fix/retry_origin.png")
		print("RETRY_SHOT_SAVED ", img.get_size())
		# 相机拖动对比: 拖前/右下拖后/回正, 角度不变只平移
		cam_pan = Vector3.ZERO
		cam_target = Vector3(-20.0, 0.6, 2.0)
		set_camera(cam_target, cam_ortho)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(
			"res://export/shots-p3-4a-fix/cam_drag_before.png")
		pan_by_screen(Vector2(320, 160))
		set_camera(cam_target, cam_ortho)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(
			"res://export/shots-p3-4a-fix/cam_drag_after.png")
		reset_camera()
		cam_target = Vector3(-20.0, 0.6, 2.0)
		set_camera(cam_target, cam_ortho)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(
			"res://export/shots-p3-4a-fix/cam_drag_reset.png")
		print("CAM_DRAG_SHOTS_SAVED")
	print("RETRY_TEST ", "PASS" if fails.is_empty() else "FAIL " + ",".join(fails),
		" origin_a=", origins.get("cart_thugs:a"), " origin_b=",
		origins.get("cart_thugs:b"))
	get_tree().quit()

func _dlg_pick(choice_id: String) -> void:
	for row in dlg.visible_choices(dlg.current_node()):
		if str(row["choice"]["id"]) == choice_id:
			dialogue_choose(row["choice"])
			return
	push_warning("dialogue_audit: choice not visible " + choice_id
		+ " at " + dlg.current_id)
