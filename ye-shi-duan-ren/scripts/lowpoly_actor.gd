extends Node3D
## v0.5 去立方化人物视觉层: 锥形圆润分段肢体 (CylinderMesh 上下半径差)
## + Sphere/Capsule 关节球 + 头型发型 + 收腰躯干 + 外套下摆 + 靴子 +
## 手掌指节包握。平滑着色, 保留 v0.4 环境光染色/rim/金属反射。
## 关节节点仍由 main.gd 姿态字典驱动 (hips/torso/head/arm/fore/hand/
## leg/shin/foot), 不改招式逻辑/时钟/伤害。七头身: 总高约1.78/头0.25。
## cfg: armor/edge/cloth/dark/accent/skin/hair: Color; bulk; style:
## hero/claw/security/vendor/woman/oldman; crest 兼容旧值; pauldron;
## apron/pack/skirt/pouch; cyber: 义体臂分节; muscle: 肌肉系数。

var cfg := {}
var bulk := 1.0
var torso_m: MeshInstance3D
var chest_m: MeshInstance3D
var pelvis_m: MeshInstance3D
var head_m: MeshInstance3D
var visor_m: MeshInstance3D
var belt_m: MeshInstance3D
var abdomen_m: MeshInstance3D
var neck_m: MeshInstance3D
var neck_yoke_m: MeshInstance3D # 斜方肌/肩颈承托: 颈基斜坡入肩, 无整根颈柱悬空
var nose_m: MeshInstance3D
var crest_m: MeshInstance3D
var crest2_m: MeshInstance3D
var apron_m: MeshInstance3D
var pack_m: MeshInstance3D
var skirt_m: MeshInstance3D
var pouch_m: MeshInstance3D
var pauldrons: Array[MeshInstance3D] = []
var shoulder_caps: Array[MeshInstance3D] = [] # 全员袖筒肩盖: 盖住上臂关节球防穿模
var segments: Array[MeshInstance3D] = [] # 0-3 腿(大/小 x2) 4-7 臂(上/前 x2)
var hands: Array[MeshInstance3D] = []
var boots: Array[MeshInstance3D] = []
var joints: Array[MeshInstance3D] = [] # 每侧6: 肩肘腕/髋膝踝
var toes: Array[MeshInstance3D] = []
var fingers: Array[MeshInstance3D] = [] # 兼容旧引用: 每手掌指组首件
var finger_sets: Array = [] # [[4指+拇指] x2]
var bulges: Array[MeshInstance3D] = [] # 肱二头/前臂/大腿/小腿肌腹球 x8
var hair_parts: Array[MeshInstance3D] = []
var plate_parts: Array[MeshInstance3D] = [] # 安保甲片分层
var cyber_rings: Array[MeshInstance3D] = []
var coat_flaps: Array[MeshInstance3D] = []
var hip_cover_m: MeshInstance3D # 裤装髋盖: 腹部前移时盖住双腿上端关节
var waist_bridge_m: MeshInstance3D # 腰腹桥: 连接骨盆与腹部, 前倾不露缝
var jacket_parts: Array[MeshInstance3D] = [] # 主角夹克: 领/拉链/口袋/肩盖/袖口/靴筒
var is_hero := false
var detailed := false
var lowpoly_sample := false # 无剧情路人低边 (Hao 过目合格已推广): 同比例同部件, 只降分段数 # 主角样板级比例/哑光材质 (主角+路人/NPC)
var civ_parts: Array[MeshInstance3D] = [] # 路人夹克件: 立领/胸袋/袖口
static var _mat_cache := {} # 材质共享缓存: 同色同参共用
var parts: Array = []

func _mat(c: Color, metallic := 0.0, emis := 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%s" % [c.to_html(), metallic, emis, detailed]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metallic
	if detailed and metallic < 0.5: # 样板级: 布料哑光, 去塑料反光
		m.roughness = 0.90
		m.metallic_specular = 0.22
	else:
		m.roughness = 0.30 if metallic > 0.0 else 0.56
		m.metallic_specular = 0.90
	m.rim_enabled = true
	m.rim = 0.40 if detailed else 0.62 # rim 克制, 保留环境光染色
	m.rim_tint = 0.75
	if emis > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emis
	_mat_cache[key] = m
	return m

func _add(n: MeshInstance3D) -> MeshInstance3D:
	add_child(n)
	return n

## 椭球: size 为三轴直径
func _sph(size: Vector3, m: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 10 if lowpoly_sample else 18
	sm.rings = 6 if lowpoly_sample else 12
	sm.material = m
	n.mesh = sm
	n.scale = size
	return _add(n)

## 锥形圆柱: 单位高1, 半径以直径分数给 (top=+Y端, bottom=-Y端), limb 缩放
func _cone(top_d: float, bot_d: float, m: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_d * 0.5
	cm.bottom_radius = bot_d * 0.5
	cm.height = 1.0
	cm.radial_segments = 8 if lowpoly_sample else 14
	cm.rings = 1 if lowpoly_sample else 2
	cm.material = m
	n.mesh = cm
	return _add(n)

func _cap(r: float, h: float, m: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = h
	cm.radial_segments = 8 if lowpoly_sample else 12
	cm.rings = 3 if lowpoly_sample else 6
	cm.material = m
	n.mesh = cm
	return _add(n)

func _disc(r: float, h: float, m: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 10 if lowpoly_sample else 20
	cm.material = m
	n.mesh = cm
	return _add(n)

## 人类头型连续网格 (Hao: 下巴凸起圆球是什么, 要真实下巴):
## 旧版椭球头+下颌椭球, 下颌球前凸超过面部成圆球下巴。现单网格
## 环形截面: 颅顶->额->眉->颊->下颌线收分->颏部->颏下, 轮廓连续
## 无球体拼接; 颏前点内收于唇鼻之后, 下颌角在耳下收窄。
## Hao 头部透明/颈部暴露根修: 旧下段环收得太窄太高 (颏下半宽
## 0.022<颈半径0.05), 侧后看下半头缺失、颈柱比下颌还宽成矩形
## 柱。现下颌角/颏下保持头颅量感并向后包住颈顶 (中心z后移),
## 颏前点仍内收 (z=0.058), 底环收到颈径内与颈柱重叠衔接。
func _head_mesh(m: Material) -> MeshInstance3D:
	# [y, 半宽, 半深, 中心z] 相对 head_pos, 单位米 (主角尺寸)
	var rings := [
		[0.130, 0.010, 0.012, -0.004], # 颅顶
		[0.118, 0.052, 0.060, -0.005],
		[0.092, 0.080, 0.088, -0.003],
		[0.058, 0.092, 0.099, 0.000], # 额
		[0.022, 0.095, 0.102, 0.002], # 眉/颞最宽
		[-0.014, 0.090, 0.098, 0.004], # 眼颊
		[-0.046, 0.082, 0.091, 0.005], # 颧下收分
		[-0.074, 0.074, 0.086, 0.004], # 下颌上段 (后缘包住颈顶)
		[-0.100, 0.068, 0.080, 0.002], # 下颌线/下颌角
		[-0.122, 0.061, 0.073, -0.002], # 下颌角收分, 宽于颈柱
		[-0.140, 0.052, 0.064, -0.006], # 颏部 (前点 z=0.058, 内收于鼻唇)
		[-0.154, 0.042, 0.055, -0.008], # 颏下/下颌底
		[-0.166, 0.030, 0.042, -0.008], # 下颌底包颈
		[-0.174, 0.012, 0.020, -0.006], # 底收口藏入颈柱内
	]
	var seg := 12 if lowpoly_sample else 24
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(rings.size() - 1):
		for j in range(seg):
			var quad: Array[Vector3] = []
			for rj in [[i, j], [i, j + 1], [i + 1, j], [i + 1, j + 1]]:
				var r: Array = rings[rj[0]]
				var t := TAU * float(rj[1]) / float(seg)
				quad.append(Vector3(cos(t) * float(r[1]), float(r[0]),
					float(r[3]) + sin(t) * float(r[2])))
			for v in [quad[0], quad[1], quad[2], quad[1], quad[3], quad[2]]:
				st.add_vertex(v)
	st.index() # 焊接重复顶点后法线平滑, 旧版逐面法线成矩形刻面
	st.generate_normals()
	var n := MeshInstance3D.new()
	n.mesh = st.commit()
	# 头材质独立副本: 强制不透明+双面, 任何角度无缺面/透明感
	var hm := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
	hm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	hm.cull_mode = BaseMaterial3D.CULL_DISABLED
	n.material_override = hm
	return _add(n)

func make_actor(c: Dictionary) -> void:
	cfg = c
	lowpoly_sample = bool(c.get("lowpoly_sample", false))
	bulk = float(c.get("bulk", 1.0))
	var style := str(c.get("style", ""))
	is_hero = style == "hero"
	detailed = is_hero or style in ["vendor", "woman", "oldman",
		"civilian_m", "civilian_m2", "civilian_f"]
	var armor := _mat(c.get("armor", Color("#5d7a71")))
	var edge := _mat(c.get("edge", Color("#afb4a9")), 0.55)
	var dark := _mat(c.get("dark", Color("#303b3c")))
	var cloth := _mat(c.get("cloth", Color("#39423f")))
	var accent := _mat(c.get("accent", Color("#84c4bd")), 0.3, 0.55)
	var skin := _mat(c.get("skin", Color("#c89878")))
	var hair := _mat(c.get("hair", Color("#1c1a20")))
	var b := 0.78 + 0.22 * bulk
	var muscle := float(c.get("muscle", 1.0))
	# 躯干: 胸椭球(宽) -> 腹收腰(窄) -> 骨盆, 不再方块
	torso_m = _sph(Vector3(.37 * b, .44, .25), armor)
	chest_m = _sph(Vector3(.33 * b, .30, .10), edge)
	abdomen_m = _sph(Vector3(.27 * b, .30, .20), cloth)
	pelvis_m = _sph(Vector3(.31 * b, .24, .23), cloth)
	hip_cover_m = _cone(0.70, 1.0, cloth) # 短裤/裤腰筒盖髋关节
	if detailed and not is_hero:
		torso_m.mesh.material = cloth # 内搭, 夹克色在袖/领/口袋, 不像制服甲
		pelvis_m.mesh.material = _mat(c.get("pants", (c.get("cloth", Color("#39423f")) as Color).darkened(0.35)))
		hip_cover_m.mesh.material = pelvis_m.mesh.material
	waist_bridge_m = _sph(Vector3(.30 * b, .30, .22), cloth)
	belt_m = _cone(1.0, 1.04, dark)
	belt_m.scale = Vector3(.32 * b, .075, .24)
	neck_m = _cone(0.88, 1.06, skin) # 上细下粗入肩, 非等径矩形柱
	neck_m.scale = Vector3(.11, .13, .105)
	# 肩颈承托 (斜方肌/衣领下斜坡): 爪刃/安保用甲色, 其余衣色
	neck_yoke_m = _sph(Vector3.ONE, armor if style in ["claw", "security"] else cloth)
	# 头: 连续环形网格 (颅/颊/下颌线/颏一体, 无下颌圆球) + 鼻 + 耳
	head_m = _head_mesh(skin)
	nose_m = _sph(Vector3(.035, .055, .045), skin)
	# 主角眼罩绿色霓虹强发光(Hao), 安保眼罩保持其 accent 色
	visor_m = _sph(Vector3(.16, .045, .05),
		_mat(Color("#00e63c"), 0.2, 1.8) if is_hero else accent)
	# 头部两侧耳朵部件全部删除(Hao: 若两边是耳朵的话, 删除), 全员
	# 肢体锥形段: 大腿粗->膝细, 小腿肌腹->踝细; 上臂粗->肘细, 前臂->腕细
	var sleeve: Material = skin if style == "claw" else (armor if style in ["security", "vendor", "woman", "oldman", "civilian_m", "civilian_m2", "civilian_f"] else cloth)
	var pants := _mat(c.get("pants", (c.get("cloth", Color("#39423f")) as Color).darkened(0.35)))
	var shoes := _mat(c.get("shoes", c.get("dark", Color("#303b3c"))))
	var leg_mat: Material = pants if detailed and not is_hero else cloth
	var seg_mats := [leg_mat, leg_mat, leg_mat, leg_mat, sleeve, sleeve, sleeve, sleeve]
	# [top_d, bot_d] top=+Y端=远端关节方向 (limb a->b, +Y 朝 b)
	var tapers := [[0.62, 1.0], [0.52, 0.86], [0.62, 1.0], [0.52, 0.86],
		[0.66, 1.0], [0.55, 0.88], [0.66, 1.0], [0.55, 0.88]]
	for i in range(8):
		segments.append(_cone(tapers[i][0], tapers[i][1], seg_mats[i]))
	# 袖筒肩盖(全员): 沿上臂轴的椭球袖口, 直径大于关节球与袖筒
	for i in range(2):
		shoulder_caps.append(_sph(Vector3.ONE, sleeve))
	# 肌腹球: 大腿/小腿/上臂/前臂中段隆起, 轮廓有粗细变化
	for i in range(8):
		bulges.append(_sph(Vector3.ONE, seg_mats[i]))
	# 关节球: 肩肘腕/髋膝踝 (每侧6, 同旧序)
	var jr := [.078, .056, .042, .082, .066, .046]
	for side_i in range(2):
		for j in range(6):
			var r: float = jr[j] * (0.9 + 0.1 * bulk)
			joints.append(_sph(Vector3(r * 2, r * 2, r * 2), sleeve if j < 3 else leg_mat))
	# 手掌 + 指节: 掌椭球, 4指小胶囊+拇指, 握柄时包握
	for i in range(2):
		hands.append(_sph(Vector3(.088, .115, .05), skin))
		var fset: Array[MeshInstance3D] = []
		for fi in range(4):
			fset.append(_cap(0.0135, 0.062, skin))
		fset.append(_cap(0.015, 0.055, skin)) # 拇指
		finger_sets.append(fset)
		fingers.append(fset[0])
	# 靴子: 脚椭球+鞋头+鞋底
	for i in range(2):
		boots.append(_sph(Vector3(.115, .095, .26), shoes))
		toes.append(_sph(Vector3(.105, .07, .12), shoes))
	# 发型/头型按 style 区分
	match style:
		"hero": # 乱发: 多束锥发斜插 + 后发片
			for k in range(7):
				var spike := _cone(0.08, 1.0, hair)
				spike.scale = Vector3(.055, .16, .055)
				spike.set_meta("hair_i", k)
				hair_parts.append(spike)
			crest_m = _sph(Vector3(.20, .16, .10), hair) # 后脑发
			crest2_m = _sph(Vector3(.19, .07, .19), hair) # 头顶发盖
		"claw": # 红莫西干: 薄高发脊 + 尖刺
			var mohawk := _mat(Color("#d92b38"))
			crest_m = _sph(Vector3(.045, .20, .30), mohawk)
			for k in range(5):
				var spike2 := _cone(0.05, 1.0, mohawk)
				spike2.scale = Vector3(.04, .15, .04)
				spike2.set_meta("hair_i", 10 + k)
				hair_parts.append(spike2)
			crest2_m = _sph(Vector3(.19, .06, .20), hair) # 两侧短发
		"security": # 头盔+面罩: 盔壳椭球+盔檐+面甲
			crest_m = _sph(Vector3(.225, .24, .24), edge)
			crest2_m = _disc(0.135, 0.022, dark)
			var mask := _sph(Vector3(.17, .15, .07), dark)
			mask.set_meta("mask", true)
			plate_parts.append(mask)
		"vendor": # 软帽+围裙
			crest_m = _sph(Vector3(.215, .11, .215), cloth)
			crest2_m = _sph(Vector3(.17, .025, .13), cloth)
		"woman": # 长发+发髻
			crest_m = _sph(Vector3(.11, .11, .11), hair)
			crest2_m = _cap(0.085, 0.42, hair)
			var cap_top := _sph(Vector3(.20, .13, .21), hair)
			cap_top.set_meta("hair_i", 20)
			hair_parts.append(cap_top)
		"civilian_m": # 短发: 发盖+后发垂颈
			crest_m = _sph(Vector3(.20, .16, .10), hair)
			crest2_m = _sph(Vector3(.205, .09, .215), hair)
		"civilian_m2": # 板寸+短须
			crest_m = _sph(Vector3(.20, .07, .21), hair)
			crest2_m = _sph(Vector3(.15, .09, .06), hair)
		"civilian_f": # 长发垂背
			crest_m = _cap(0.095, 0.52, hair)
			crest2_m = _sph(Vector3(.205, .12, .215), hair)
		"oldman": # 宽檐帽+白发
			var grey := _mat(Color("#b8b4ac"))
			crest_m = _disc(0.185, 0.02, cloth)
			crest2_m = _cone(0.78, 1.0, cloth)
			crest2_m.scale = Vector3(.21, .12, .21)
			var beard := _cone(0.25, 1.0, grey)
			beard.scale = Vector3(.11, .17, .07)
			beard.set_meta("hair_i", 21)
			hair_parts.append(beard)
		_:
			match str(c.get("crest", "none")):
				"ridge":
					crest_m = _sph(Vector3(.045, .09, .27), edge)
				"hat":
					crest_m = _disc(0.18, 0.02, cloth)
					crest2_m = _cone(0.8, 1.0, cloth)
					crest2_m.scale = Vector3(.20, .11, .20)
				"hood":
					crest_m = _sph(Vector3(.24, .28, .12), cloth)
				"bun":
					crest_m = _sph(Vector3(.11, .11, .11), hair)
					crest2_m = _cap(0.08, 0.36, hair)
				"cap":
					crest_m = _sph(Vector3(.215, .10, .215), cloth)
					crest2_m = _sph(Vector3(.17, .025, .12), cloth)
	var pd := float(c.get("pauldron", 0.0))
	if pd > 0.0:
		for i in range(2):
			pauldrons.append(_sph(Vector3(pd * 1.05, pd * 0.72, pd * 1.05), edge))
	if style == "security": # 甲片分层: 胸三层+腹两层+大腿甲
		for k in range(5):
			plate_parts.append(_sph(Vector3(.34 * b, .085, .09), edge if k == 0 else armor))
		for k in range(2):
			var tp := _sph(Vector3(.15, .24, .07), edge)
			tp.set_meta("thigh", k)
			plate_parts.append(tp)
	if bool(c.get("apron", false)):
		apron_m = _sph(Vector3(.28 * b, .46, .055), cloth)
	if bool(c.get("pack", false)):
		pack_m = _sph(Vector3(.28 * b, .40, .16), cloth)
	if bool(c.get("skirt", false)): # 外套下摆: 锥筒+两片前襟
		skirt_m = _cone(0.62, 1.0, cloth)
		for k in range(2):
			coat_flaps.append(_sph(Vector3(.15, .44, .04), cloth))
	if bool(c.get("pouch", false)):
		pouch_m = _sph(Vector3(.13, .15, .09), dark)
	if bool(c.get("cyber", false)): # 义体臂分节环 (左臂)
		var chrome := _mat(Color("#d7e4ea"), 0.88)
		var glow := _mat(Color("#59e6dc"), 0.3, 1.6)
		for k in range(5):
			cyber_rings.append(_disc(0.062, 0.028, glow if k == 2 else chrome))
	if detailed and not is_hero: # 路人夹克连续剪影: 立领+双胸袋+双袖口
		civ_parts.append(_cone(0.82, 1.05, armor))
		civ_parts.append(_sph(Vector3(.11, .09, .035), armor))
		civ_parts.append(_sph(Vector3(.11, .09, .035), armor))
		civ_parts.append(_disc(0.062, 0.07, armor))
		civ_parts.append(_disc(0.062, 0.07, armor))
	if is_hero: # 夹克连续轮廓件: 立领/拉链/胸袋/肩盖/袖口/靴筒/腰带扣
		var collar := _cone(0.82, 1.05, cloth); jacket_parts.append(collar) # 0 立领
		var zipper := _sph(Vector3(.045, .46, .03), dark)
		zipper.visible = false # Hao: 去掉所谓拉链门襟, 全员无竖线
		jacket_parts.append(zipper) # 1 拉链门襟(已删, 保留索引)
		jacket_parts.append(_sph(Vector3(.11, .09, .035), cloth)) # 2 左胸袋
		jacket_parts.append(_sph(Vector3(.11, .09, .035), cloth)) # 3 右胸袋
		jacket_parts.append(_sph(Vector3(.20, .10, .20), cloth)) # 4 右肩盖(扁, 非球)
		jacket_parts.append(_sph(Vector3(.20, .10, .20), cloth)) # 5 左肩盖
		jacket_parts.append(_disc(0.062, 0.07, cloth)) # 6 右袖口
		jacket_parts.append(_disc(0.062, 0.07, cloth)) # 7 左袖口
		jacket_parts.append(_disc(0.088, 0.20, dark)) # 8 右靴筒
		jacket_parts.append(_disc(0.088, 0.20, dark)) # 9 左靴筒
		jacket_parts.append(_sph(Vector3(.07, .05, .03), edge)) # 10 腰带扣(少量义体装甲)
		jacket_parts.append(_sph(Vector3(.30, .16, .06), edge)) # 11 胸前小装甲片
	# 肌肉系数存 meta 供 apply 时缩放肌腹
	set_meta("muscle", muscle)

## 锥形段拉伸对齐两关节: a=近端(粗) b=远端(细), w=近端直径
func limb(n: MeshInstance3D, a: Vector3, b: Vector3, w: float, d: float, ext_override := -1.0) -> void:
	var dir := (b - a).normalized() if a.distance_to(b) > .001 else Vector3.DOWN
	var ext := ext_override if ext_override >= 0.0 else (.085 if detailed else .055) # 袖管/裤管盖过关节, 进攻前倾不露关节球
	var a2 := a - dir * ext
	var b2 := b + dir * ext
	n.position = (a2 + b2) * .5
	n.scale = Vector3(w, a2.distance_to(b2), d)
	n.quaternion = Quaternion(Vector3.UP, dir)

func _bulge(i: int, a: Vector3, b: Vector3, w: float, at: float, hfrac := 0.55) -> void:
	var muscle := float(get_meta("muscle", 1.0))
	var dir := (b - a).normalized() if a.distance_to(b) > .001 else Vector3.DOWN
	var n := bulges[i]
	n.position = a.lerp(b, at)
	var ww := w * (0.80 if detailed else 0.90) * muscle
	n.scale = Vector3(ww, a.distance_to(b) * hfrac, ww)
	n.quaternion = Quaternion(Vector3.UP, dir)

func ik_two(start: Vector3, target: Vector3, l1: float, l2: float, pole: Vector3) -> Array[Vector3]:
	var ray := target - start
	var d := clampf(ray.length(), absf(l1 - l2) + .002, l1 + l2 - .003)
	var axis := ray.normalized() if ray.length() > .001 else Vector3.FORWARD
	var x: float = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
	var height := sqrt(maxf(0, l1 * l1 - x * x))
	var bend := pole - axis * pole.dot(axis)
	if bend.length() < .001:
		bend = Vector3.RIGHT - axis * axis.x
	bend = bend.normalized()
	return [start + axis * x + bend * height, start + axis * d]

func apply_arm(i: int, shoulder: Vector3, elbow: Vector3, wrist: Vector3, direction: Vector3, holding: bool) -> void:
	var muscle := float(get_meta("muscle", 1.0))
	var uw := (.158 if detailed else .125) * (0.78 + 0.22 * bulk) * muscle # 主角上臂加粗(夹克袖)
	var fw := (.126 if detailed else .098) * muscle
	# 上臂近端只外延0.04藏入肩盖 (旧0.085平顶穿出肩盖椭球尖端)
	limb(segments[4 + i * 2], shoulder, elbow, uw, uw, 0.04)
	limb(segments[5 + i * 2], elbow, wrist, fw, fw, 0.06)
	_bulge(4 + i * 2, shoulder, elbow, uw, 0.38)
	_bulge(5 + i * 2, elbow, wrist, fw, 0.30)
	joints[i * 6].position = shoulder
	joints[i * 6 + 1].position = elbow
	joints[i * 6 + 2].position = wrist
	# 关节球全员缩小藏进袖筒(旧: 肩球直径>袖筒且不随朝向, 肩头露圆盘穿模)
	var arm_dir := (elbow - shoulder).normalized() if elbow.distance_to(shoulder) > .001 else Vector3.DOWN
	var fore_dir := (wrist - elbow).normalized() if wrist.distance_to(elbow) > .001 else arm_dir
	joints[i * 6].quaternion = Quaternion(Vector3.UP, arm_dir)
	joints[i * 6].scale = Vector3(uw * .90, uw * .80, uw * .90)
	joints[i * 6 + 1].quaternion = Quaternion(Vector3.UP, fore_dir)
	joints[i * 6 + 1].scale = Vector3(fw * .95, fw * .85, fw * .95)
	joints[i * 6 + 2].scale = Vector3(.075, .07, .075)
	# 袖筒肩盖随上臂轴联动: 中心略向肩根内收, 长椭球全覆盖上臂顶端
	# 与关节球 (背手时上臂顶不再穿出肩部)
	if i < shoulder_caps.size():
		var cap := shoulder_caps[i]
		cap.position = shoulder - arm_dir * .020
		cap.quaternion = Quaternion(Vector3.UP, arm_dir)
		var cap_d := uw * (1.24 if detailed and not is_hero else 1.34)
		cap.scale = Vector3(cap_d, .27 if detailed and not is_hero else (.26 if detailed else .23), cap_d)
	var hb := Basis.looking_at(direction.normalized(), Vector3.UP, true) \
		if direction.length() > .001 and absf(direction.normalized().dot(Vector3.UP)) < 0.95 else Basis.IDENTITY
	hands[i].position = wrist
	hands[i].basis = hb
	hands[i].scale = Vector3(.10, .13, .062) if detailed else Vector3(.088, .115, .05)
	# 指节: 持械时四指绕握柄轴(-Z=刃向)包握, 空手自然微蜷
	var fset: Array = finger_sets[i]
	for fi in range(4):
		var f: MeshInstance3D = fset[fi]
		var off_x := (fi - 1.5) * 0.021
		if holding:
			# 指根在掌前, 指尖绕柄回扣: 胶囊横置于柄侧
			f.position = wrist + hb * Vector3(off_x, -0.045, -0.028)
			f.basis = hb * Basis.from_euler(Vector3(1.85, 0, 0.25))
		else:
			f.position = wrist + hb * Vector3(off_x, -0.075, -0.012)
			f.basis = hb * Basis.from_euler(Vector3(0.55, 0, 0))
	var thumb: MeshInstance3D = fset[4]
	var side := 1.0 if i == 0 else -1.0
	thumb.position = wrist + hb * Vector3(side * 0.048, -0.02, -0.03 if holding else -0.01)
	thumb.basis = hb * Basis.from_euler(Vector3(1.2 if holding else 0.4, 0, side * 0.7))
	if i < pauldrons.size(): # 肩甲沿上臂轴罩在肩盖外, 不再朝肘成圆盘
		var pd2 := float(cfg.get("pauldron", 0.16))
		pauldrons[i].position = shoulder - arm_dir * .01 + Vector3(0, .035, 0)
		pauldrons[i].quaternion = Quaternion(Vector3.UP, arm_dir)
		pauldrons[i].scale = Vector3(pd2 * 1.18, pd2 * 0.95, pd2 * 1.18)
	if i == 1 and not cyber_rings.is_empty():
		# 义体分节环沿左上臂/前臂分布, 环面垂直臂轴
		var pts := [shoulder.lerp(elbow, 0.25), shoulder.lerp(elbow, 0.62),
			elbow, elbow.lerp(wrist, 0.35), elbow.lerp(wrist, 0.72)]
		var axes := [elbow - shoulder, elbow - shoulder, elbow - shoulder,
			wrist - elbow, wrist - elbow]
		for k in range(cyber_rings.size()):
			cyber_rings[k].position = pts[k]
			var ax := (axes[k] as Vector3).normalized()
			cyber_rings[k].quaternion = Quaternion(Vector3.UP, ax) \
				if ax.length() > .001 else Quaternion.IDENTITY

func _lp(root_inv: Transform3D, n: Node3D) -> Vector3:
	return root_inv * n.global_position

func _lb(root_inv: Transform3D, n: Node3D) -> Basis:
	return (root_inv.basis * n.global_transform.basis).orthonormalized()

func pose_actor(f: Node3D) -> void:
	if segments.is_empty():
		return
	var inv: Transform3D = f.visual_root.global_transform.affine_inverse()
	var hip := _lp(inv, f.hips)
	var torso_basis := _lb(inv, f.torso)
	var chest_pos := _lp(inv, f.torso) + torso_basis * Vector3(0, .25, 0) # 胸位下移, 肩线不再顶到下颌
	var head_basis := _lb(inv, f.head)
	var head_pos := _lp(inv, f.head) + head_basis * Vector3(0, .135, .01) # 露下巴但不过抬 (旧.14+颈拉长致颈柱整根暴露)
	var style := str(cfg.get("style", ""))
	pelvis_m.position = hip + Vector3(0, -.03, 0)
	# v0.8 骨盆随躯干俯仰/侧倾(45%), 旧版只跟 yaw: 前倾出招/蹲包扎时
	# 骨盆+裙片+腰带竖直不动, 与躯干脱节呈后仰
	var te := torso_basis.get_euler()
	pelvis_m.basis = Basis.from_euler(Vector3(te.x * .45, te.y * .45, te.z * .45))
	pelvis_m.scale = Vector3((.38 if detailed else .33) * (0.78 + 0.22 * bulk), .30 if detailed else .27, .27 if detailed else .24)
	belt_m.position = hip + pelvis_m.basis * Vector3(0, .085, 0)
	belt_m.basis = pelvis_m.basis
	belt_m.scale = Vector3((.375 if detailed else .32) * (0.78 + 0.22 * bulk), .085 if detailed else .075, .27 if detailed else .24)
	abdomen_m.position = hip.lerp(chest_pos, .46)
	abdomen_m.basis = torso_basis
	abdomen_m.scale = Vector3((.35 if detailed else .29) * (0.78 + 0.22 * bulk), .40 if detailed else .35, .25 if detailed else .21)
	# 腰腹桥+髋盖: 腹部前移时骨盆到大腿上端全程有裤装覆盖, 无关节露出
	waist_bridge_m.position = hip.lerp(chest_pos, .20) + Vector3(0, -.02, 0)
	waist_bridge_m.basis = Basis(Quaternion(pelvis_m.basis.orthonormalized()).slerp(Quaternion(torso_basis.orthonormalized()), .5))
	waist_bridge_m.scale = Vector3((.36 if detailed else .31) * (0.78 + 0.22 * bulk), .32, .26 if detailed else .23)
	hip_cover_m.position = hip + pelvis_m.basis * Vector3(0, -.15, 0)
	hip_cover_m.basis = pelvis_m.basis
	hip_cover_m.scale = Vector3((.44 if detailed else .39) * (0.78 + 0.22 * bulk), .30, .35 if detailed else .31)
	torso_m.position = chest_pos
	torso_m.basis = torso_basis
	torso_m.scale = Vector3((.465 if detailed else .37) * (0.78 + 0.22 * bulk), .39 if detailed else .37, .285 if detailed else .25) # 主角肩加宽, 胸椭球压扁顶不埋头
	chest_m.position = chest_pos + torso_basis * Vector3(0, .05, .105)
	chest_m.basis = torso_basis
	chest_m.scale = Vector3((.36 if detailed else .29) * (0.78 + 0.22 * bulk), .30 if detailed else .21, .07 if detailed else .065)
	chest_m.visible = not detailed # 主角胸椭球+胸甲片叠成胸前圆饼(Hao问), 删之留夹克门襟/胸袋
	# 脖子按真实端点连接胸顶与下颌底 (Hao: 头部透明颈部暴露):
	# 旧版固定长0.27等径柱+无斜方肌, 侧后看整根颈柱悬在头与衣领间。
	# 现轴线对齐两端点、长度=端距+两端重叠藏入头/肩颈承托, 只露
	# 正常一截; 肩颈承托椭球把颈基斜坡并入双肩, 无缝隙看穿。
	var chest_top := chest_pos + torso_basis * Vector3(0, .14, -.01)
	var jaw_under := head_pos + head_basis * Vector3(0, -.15, -.01)
	var neck_dir := jaw_under - chest_top
	neck_m.position = chest_top.lerp(jaw_under, .5)
	neck_m.quaternion = Quaternion(Vector3.UP, neck_dir.normalized()) \
		if neck_dir.length() > .001 else Quaternion.IDENTITY
	var neck_d := .122 if detailed else .112
	neck_m.scale = Vector3(neck_d, neck_dir.length() + .12, neck_d * .94)
	neck_yoke_m.position = chest_pos + torso_basis * Vector3(0, .108, -.02) # 顶在颏下留前颈, 不埋下巴
	neck_yoke_m.basis = torso_basis
	neck_yoke_m.scale = Vector3((.40 if detailed else .36) * (0.78 + 0.22 * bulk), .17, .27)
	head_m.position = head_pos
	head_m.basis = head_basis
	head_m.scale = Vector3.ONE if detailed else Vector3(1.06, 1.09, 1.07) # 网格为米制主角尺寸, 非主角略放大
	nose_m.position = head_pos + head_basis * Vector3(0, -.015, .105)
	nose_m.basis = head_basis
	nose_m.scale = Vector3(.035, .055, .045)
	visor_m.position = head_pos + head_basis * Vector3(0, .025, .095)
	visor_m.basis = head_basis
	visor_m.scale = Vector3(.16, .045, .05)
	visor_m.visible = style in ["hero", "security"]
	# 甲片分层 (安保): 胸腹横层 + 面甲 + 大腿甲后补
	var plate_i := 0
	for p in plate_parts:
		if p.has_meta("mask"):
			p.position = head_pos + head_basis * Vector3(0, -.045, .085)
			p.basis = head_basis
			p.scale = Vector3(.17, .15, .07)
		elif p.has_meta("thigh"):
			pass # 腿段后定位
		else:
			var yy := .15 - plate_i * .10
			p.position = chest_pos + torso_basis * Vector3(0, yy, .115)
			p.basis = torso_basis
			p.scale = Vector3(.33 * (0.78 + 0.22 * bulk), .11, .075)
			plate_i += 1
	# 发型件定位
	for hp in hair_parts:
		if hp.has_meta("hair_i"):
			var hi := int(hp.get_meta("hair_i"))
			if hi < 7: # 主角乱发束
				var ang := -0.9 + hi * 0.3
				hp.position = head_pos + head_basis * Vector3(sin(ang) * .075, .135, -cos(ang) * .045 + .02)
				hp.basis = head_basis * Basis.from_euler(Vector3(-0.35 + (hi % 3) * 0.22, 0, ang * 0.55))
				hp.scale = Vector3(.065, .19, .065)
			elif hi < 20: # 莫西干尖刺
				var k2 := hi - 10
				hp.position = head_pos + head_basis * Vector3(0, .20, .11 - k2 * .055)
				hp.basis = head_basis * Basis.from_euler(Vector3(0.25 - k2 * 0.12, 0, 0))
				hp.scale = Vector3(.05, .21, .05)
			elif hi == 20: # 女性头顶发
				hp.position = head_pos + head_basis * Vector3(0, .06, -.015)
				hp.basis = head_basis
				hp.scale = Vector3(.20, .15, .21)
			elif hi == 21: # 老人胡须
				hp.position = head_pos + head_basis * Vector3(0, -.16, .07)
				hp.basis = head_basis * Basis.from_euler(Vector3(PI, 0, 0))
				hp.scale = Vector3(.11, .17, .07)
	if crest_m:
		match style:
			"hero":
				# 后发垂到颈背盖住头颈后衔接 (旧发底在耳位, 下方颈柱全露)
				crest_m.position = head_pos + head_basis * Vector3(0, .005, -.070)
				crest_m.scale = Vector3(.215, .26, .115)
				if crest2_m:
					crest2_m.position = head_pos + head_basis * Vector3(0, .10, -.01)
					crest2_m.basis = head_basis
					crest2_m.scale = Vector3(.215, .10, .215)
			"claw":
				crest_m.position = head_pos + head_basis * Vector3(0, .16, -.01)
				crest_m.scale = Vector3(.05, .27, .32)
				if crest2_m:
					crest2_m.position = head_pos + head_basis * Vector3(0, .04, -.01) # 两侧短发垂到下颌, 不露颈柱
					crest2_m.basis = head_basis
					crest2_m.scale = Vector3(.20, .11, .21)
			"security":
				crest_m.position = head_pos + head_basis * Vector3(0, .02, -.015) # 盔裙垂到下颌下盖颈顶
				crest_m.scale = Vector3(.23, .30, .245)
				if crest2_m:
					crest2_m.position = head_pos + head_basis * Vector3(0, .045, .02)
					crest2_m.basis = head_basis
			"vendor":
				crest_m.position = head_pos + head_basis * Vector3(0, .075, -.01)
				crest_m.scale = Vector3(.215, .13, .215)
				if crest2_m:
					crest2_m.position = head_pos + head_basis * Vector3(0, .065, .13)
					crest2_m.basis = head_basis
					crest2_m.scale = Vector3(.17, .025, .13)
			"woman":
				crest_m.position = head_pos + head_basis * Vector3(0, .14, -.085)
				crest_m.scale = Vector3(.11, .11, .11)
				if crest2_m:
					crest2_m.position = head_pos + head_basis * Vector3(0, -.14, -.115)
					crest2_m.basis = head_basis * Basis.from_euler(Vector3(0.12, 0, 0))
			"civilian_m":
				crest_m.position = head_pos + head_basis * Vector3(0, .005, -.070)
				crest_m.scale = Vector3(.215, .26, .115)
				if crest2_m:
					crest2_m.position = head_pos + head_basis * Vector3(0, .10, -.01)
					crest2_m.basis = head_basis
					crest2_m.scale = Vector3(.215, .10, .215)
			"civilian_m2":
				crest_m.position = head_pos + head_basis * Vector3(0, .085, -.01)
				crest_m.scale = Vector3(.21, .09, .22)
				if crest2_m:
					crest2_m.position = head_pos + head_basis * Vector3(0, -.115, .075)
					crest2_m.basis = head_basis
					crest2_m.scale = Vector3(.15, .10, .06)
			"civilian_f":
				crest_m.position = head_pos + head_basis * Vector3(0, -.16, -.115)
				crest_m.basis = head_basis * Basis.from_euler(Vector3(0.10, 0, 0))
				if crest2_m:
					crest2_m.position = head_pos + head_basis * Vector3(0, .09, -.01)
					crest2_m.basis = head_basis
					crest2_m.scale = Vector3(.215, .12, .215)
			"oldman":
				crest_m.position = head_pos + head_basis * Vector3(0, .095, 0)
				crest_m.basis = head_basis
				if crest2_m:
					crest2_m.position = head_pos + head_basis * Vector3(0, .155, 0)
					crest2_m.basis = head_basis
					crest2_m.scale = Vector3(.21, .12, .21)
			_:
				match str(cfg.get("crest", "none")):
					"ridge":
						crest_m.position = head_pos + head_basis * Vector3(0, .145, -.01)
						crest_m.scale = Vector3(.045, .09, .27)
					"hat":
						crest_m.position = head_pos + head_basis * Vector3(0, .105, 0)
						crest_m.basis = head_basis
						if crest2_m:
							crest2_m.position = head_pos + head_basis * Vector3(0, .16, 0)
							crest2_m.basis = head_basis
							crest2_m.scale = Vector3(.20, .11, .20)
					"hood":
						crest_m.position = head_pos + head_basis * Vector3(0, -.01, -.09)
						crest_m.scale = Vector3(.24, .28, .12)
					"bun":
						crest_m.position = head_pos + head_basis * Vector3(0, .13, -.09)
						crest_m.scale = Vector3(.11, .11, .11)
						if crest2_m:
							crest2_m.position = head_pos + head_basis * Vector3(0, -.12, -.115)
							crest2_m.basis = head_basis
					"cap":
						crest_m.position = head_pos + head_basis * Vector3(0, .10, -.01)
						crest_m.scale = Vector3(.215, .10, .215)
						if crest2_m:
							crest2_m.position = head_pos + head_basis * Vector3(0, .065, .13)
							crest2_m.basis = head_basis
							crest2_m.scale = Vector3(.17, .025, .12)
		if style not in ["oldman"] and str(cfg.get("crest", "")) != "hat":
			var cs := crest_m.scale
			crest_m.basis = head_basis
			crest_m.scale = cs
	if apron_m:
		apron_m.position = chest_pos + torso_basis * Vector3(0, -.30, .115)
		apron_m.basis = torso_basis
		apron_m.scale = Vector3(.28 * (0.78 + 0.22 * bulk), .46, .055)
	if pack_m:
		pack_m.position = chest_pos + torso_basis * Vector3(0, -.02, -.17)
		pack_m.basis = torso_basis
		pack_m.scale = Vector3(.28 * (0.78 + 0.22 * bulk), .40, .16)
	if skirt_m: # 外套下摆锥筒 + 前襟片, 随髋
		skirt_m.position = hip + pelvis_m.basis * Vector3(0, -.27, -.02)
		skirt_m.basis = pelvis_m.basis * Basis.from_euler(Vector3(.06, 0, 0))
		skirt_m.scale = Vector3((.475 if is_hero else .40) * (0.78 + 0.22 * bulk), .40 if is_hero else .52, .36 if is_hero else .32)
		for k in range(coat_flaps.size()):
			var sx := 1.0 if k == 0 else -1.0
			coat_flaps[k].position = hip + pelvis_m.basis * Vector3(sx * .10, -.28, .13)
			coat_flaps[k].basis = pelvis_m.basis * Basis.from_euler(Vector3(.10, sx * -.18, sx * .06))
			coat_flaps[k].scale = Vector3(.17, .34, .045) if is_hero else Vector3(.15, .44, .04)
	if pouch_m:
		pouch_m.position = hip + pelvis_m.basis * Vector3(.185 * bulk, .02, .07)
		pouch_m.basis = pelvis_m.basis
		pouch_m.scale = Vector3(.13, .15, .09)
	var drawn: bool = f.draw_k > 0.5
	var left_hold: bool = drawn and int(f.weapon) in [1, 3, 4, 5]
	var arms := [[f.arm_r, f.fore_r, f.hand_r, drawn], [f.arm_l, f.fore_l, f.hand_l, left_hold]]
	for i in range(2):
		var sh := _lp(inv, arms[i][0])
		var el := _lp(inv, arms[i][1])
		var wr := _lp(inv, arms[i][2])
		var dir: Vector3
		if i == 0 and drawn and f.sword:
			dir = (inv.basis * f.sword.global_transform.basis.y).normalized()
		elif i == 1 and left_hold and int(f.weapon) == 4 and f.dagger2:
			dir = (inv.basis * f.dagger2.global_transform.basis.y).normalized()
		elif i == 1 and left_hold and int(f.weapon) in [1, 5] and f.sword:
			dir = (inv.basis * f.sword.global_transform.basis.y).normalized()
		else:
			dir = (wr - el).normalized() if wr.distance_to(el) > .001 else Vector3.FORWARD
		apply_arm(i, sh, el, wr, dir, arms[i][3])
	var legs := [[f.leg_r, f.shin_r, f.foot_r], [f.leg_l, f.shin_l, f.foot_l]]
	var muscle := float(get_meta("muscle", 1.0))
	for i in range(2):
		var h := _lp(inv, legs[i][0])
		var knee := _lp(inv, legs[i][1])
		var ankle := _lp(inv, legs[i][2])
		var tw := (.218 if detailed else .185) * (0.78 + 0.22 * bulk) * muscle # 主角大腿加粗(长裤)
		var sw := (.168 if detailed else .14) * muscle
		# 腿段过膝延伸缩短(Hao: 站立小腿上端穿模): 旧延伸0.085使小腿
		# 筒上口穿出大腿前侧/大腿筒下口穿出小腿, 膝部横带穿模
		limb(segments[i * 2], h, knee, tw, tw, .045)
		limb(segments[i * 2 + 1], knee, ankle, sw, sw, .035)
		_bulge(i * 2, h, knee, tw, 0.36)
		_bulge(i * 2 + 1, knee, ankle, sw, 0.36, 0.42) # 小腿肌腹下移缩短, 顶不穿膝
		joints[i * 6 + 3].position = h
		joints[i * 6 + 4].position = knee
		joints[i * 6 + 5].position = ankle
		# 髋膝踝压扁藏进裤管/靴筒 (全员, 髋球加大填满裤筒上口;
		# 膝球直径小于大腿筒膝端/小腿筒上口, 不再横带凸出穿模)
		joints[i * 6 + 3].scale = Vector3(.23, .19, .22) if detailed else Vector3(.20, .17, .19)
		joints[i * 6 + 4].scale = Vector3(.13, .115, .13) if detailed else Vector3(.12, .105, .12)
		joints[i * 6 + 5].scale = Vector3(.11, .10, .11)
		var foot_basis := _lb(inv, legs[i][2])
		var boot := ankle + foot_basis * Vector3(0, -.035, .045)
		boots[i].position = boot
		boots[i].basis = foot_basis
		boots[i].scale = Vector3(.145, .125, .33) if detailed else Vector3(.13, .11, .30)
		toes[i].position = boot + foot_basis * Vector3(0, -.015, .13)
		toes[i].basis = foot_basis
		toes[i].scale = Vector3(.135, .09, .15) if detailed else Vector3(.12, .08, .14)
		for p in plate_parts:
			if p.has_meta("thigh") and int(p.get_meta("thigh")) == i:
				var mid := h.lerp(knee, 0.42)
				var fwd := (pelvis_m.basis * Vector3(0, 0, 1))
				p.position = mid + fwd * .085
				p.basis = pelvis_m.basis
				p.scale = Vector3(.15, .24, .07)

	# 主角夹克件定位 (领/拉链/口袋/肩盖/袖口/靴筒/带扣/胸甲) basis 后必须重设 scale
	if is_hero and jacket_parts.size() >= 12:
		var jp := jacket_parts
		jp[0].position = chest_pos + torso_basis * Vector3(0, .15, -.01) # 立领顶在颏下, 加宽承托颈基不吞下巴
		jp[0].basis = torso_basis
		jp[0].scale = Vector3(.24, .09, .22)
		jp[1].position = chest_pos + torso_basis * Vector3(0, -.06, .138)
		jp[1].basis = torso_basis
		jp[1].scale = Vector3(.026, .38, .018) # 拉链门襟细线(Hao问竖黑线), 不粗黑
		jp[2].position = chest_pos + torso_basis * Vector3(-.115, .02, .135)
		jp[2].basis = torso_basis
		jp[2].scale = Vector3(.11, .09, .035)
		jp[3].position = chest_pos + torso_basis * Vector3(.115, .02, .135)
		jp[3].basis = torso_basis
		jp[3].scale = Vector3(.11, .09, .035)
		jp[10].position = hip + pelvis_m.basis * Vector3(0, .085, .145)
		jp[10].basis = pelvis_m.basis
		jp[10].scale = Vector3(.07, .05, .03)
		jp[11].position = chest_pos + torso_basis * Vector3(0, .13, .13)
		jp[11].basis = torso_basis
		jp[11].scale = Vector3(.24, .115, .05)
		jp[11].visible = false # 胸前小装甲片=圆饼来源, 删除
		for i2 in range(2):
			var sh2 := _lp(inv, arms[i2][0])
			var el2 := _lp(inv, arms[i2][1])
			var wr2 := _lp(inv, arms[i2][2])
			jp[4 + i2].position = sh2 + torso_basis * Vector3(0, .035, 0) # 肩盖随躯干上轴, 不用世界up
			jp[4 + i2].basis = torso_basis
			jp[4 + i2].scale = Vector3(.235, .125, .235)
			var cuff := jp[6 + i2]
			cuff.position = el2.lerp(wr2, 0.88)
			var ax2 := (wr2 - el2).normalized() if wr2.distance_to(el2) > .001 else Vector3.DOWN
			cuff.quaternion = Quaternion(Vector3.UP, ax2)
			var knee2 := _lp(inv, legs[i2][1])
			var ank2 := _lp(inv, legs[i2][2])
			var shaft := jp[8 + i2]
			shaft.position = knee2.lerp(ank2, 0.82)
			var ax3 := (ank2 - knee2).normalized() if ank2.distance_to(knee2) > .001 else Vector3.DOWN
			shaft.quaternion = Quaternion(Vector3.UP, ax3)
	if civ_parts.size() >= 5: # 路人夹克件定位
		civ_parts[0].position = chest_pos + torso_basis * Vector3(0, .15, -.01)
		civ_parts[0].basis = torso_basis
		civ_parts[0].scale = Vector3(.24, .09, .22)
		civ_parts[1].position = chest_pos + torso_basis * Vector3(-.115, .02, .135)
		civ_parts[1].basis = torso_basis
		civ_parts[1].scale = Vector3(.11, .09, .035)
		civ_parts[2].position = chest_pos + torso_basis * Vector3(.115, .02, .135)
		civ_parts[2].basis = torso_basis
		civ_parts[2].scale = Vector3(.11, .09, .035)
		for i3 in range(2):
			var el3 := _lp(inv, arms[i3][1])
			var wr3 := _lp(inv, arms[i3][2])
			var cuff3 := civ_parts[3 + i3]
			cuff3.position = el3.lerp(wr3, 0.88)
			var ax4 := (wr3 - el3).normalized() if wr3.distance_to(el3) > .001 else Vector3.DOWN
			cuff3.quaternion = Quaternion(Vector3.UP, ax4)

## 网格三角面总数 (样件对比/内存估算)
func tri_count() -> int:
	var total := 0
	for ch in get_children():
		var mi := ch as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for si in range(mi.mesh.get_surface_count()):
			var arr := mi.mesh.surface_get_arrays(si)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			if idx.size() > 0:
				total += idx.size() / 3
			else:
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				total += verts.size() / 3
	return total

func part_count() -> int:
	var n := 0
	for ch in get_children():
		if ch is MeshInstance3D:
			n += 1
	return n
