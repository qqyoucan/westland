extends Node3D
# 视觉适配层 (Issues #1/#2, 2026-12-20)
# 唯一权威时钟 = main.gd 战斗状态: 本层逐帧读取旧 Fighter 关节世界位置
# (hips/torso/head/臂/腿节点, 由 _pose 按 attack_t/act_dur、react、guard、
# kamae、步伐 IK 驱动), 把每段骨骼方向重定向到 WastelandWarrior_uv.glb
# 的 Skeleton3D。动画不反向决定伤害/位移/命中/AI; 48 招全部走同一条
# 权威姿态链, 不逐招硬编码时长, 不把未迁移招式偷偷映射成同一砍击。
# 旧程序化身体网格隐藏 (关节节点保留作隐藏驱动代理, 可 --legacy-visual
# 回退); 六武器/盾/收纳挂载仍用旧网格与旧轨迹, 判定与拖尾不变。
#
# Issue #3 终端骨骼轴向 (2026-12-20 实测 GLB): head rest 全局基=单位矩阵,
# 面罩 AABB z +0.049..+0.104 => 真实朝前=+Z, 上=+Y, 与旧代理 head 节点
# (+Z 前/眼条 z+0.145) 一致。旧版 seg_local=head 默认 UP 再对齐旧 _fwd
# (basis.z 前向) => 最短弧把头顶转向前方, 面罩朝下约 90° (长期低头根因)。
# 修复: 头/手/脚终端骨骼用完整基变换 desired = 权威节点基(角色空间) *
# rest_global: 权威中立姿态时 desired=rest (蒙皮不变), 跑步前倾/搏斗
# 动态低头/腕旋前/踝屈伸全部由权威基带入, 不锁头、不硬编码反向角。
# 手: 权威 pron 基 (手指 -Y/握柄轴 Y) * rest_global, 掌心贴握把朝向;
# 脚: 权威 foot 基 * rest_global (rest gy=(0,-0.493,0.87) 为踝->趾方向,
# 旧版把该轴对齐水平前向会把靴尖抬起约 30°)。

const BONE := {
	"hips": "pelvis", "spine": "spine", "chest": "chest", "head": "head",
	"larm": "upper_arm-1", "lfore": "lower_arm-1", "lhand": "hand-1",
	"rarm": "upper_arm1", "rfore": "lower_arm1", "rhand": "hand1",
	"lup": "thigh-1", "lleg": "shin-1", "lfoot": "foot-1",
	"rup": "thigh1", "rleg": "shin1", "rfoot": "foot1",
}
const CHILD := {
	"hips": "spine", "spine": "chest", "chest": "head", "head": "",
	"larm": "lfore", "lfore": "lhand", "lhand": "",
	"rarm": "rfore", "rfore": "rhand", "rhand": "",
	"lup": "lleg", "lleg": "lfoot", "lfoot": "",
	"rup": "rleg", "rleg": "rfoot", "rfoot": "",
}
# Issue #8 PBR: 真实 CC0 素材 (ambientCG/Poly Haven 1K, 见 assets/pbr/SOURCES.md)。
# 按部位分材质, 不再共用 chest AI 图整贴; 势力色仅 tint 涂漆甲/布料。
const PBR_DIR := "res://assets/pbr/"
# CC0 PBR: tint 只做势力色偏, 压暗去粉彩; 真实 diffuse 承担质感
const ROLE_TINT := {
	"player": {"paint": Color(0.55, 0.66, 0.84), "cloth": Color(0.52, 0.58, 0.66),
		"leather": Color(0.52, 0.45, 0.40)},
	"npc": {"paint": Color(0.78, 0.56, 0.38), "cloth": Color(0.66, 0.62, 0.48),
		"leather": Color(0.66, 0.54, 0.42)},
	"enemy": {"paint": Color(0.72, 0.40, 0.32), "cloth": Color(0.64, 0.48, 0.40),
		"leather": Color(0.56, 0.40, 0.34)},
}

static var _mat_cache := {} # role|category -> Material (全角色共享, 不逐人复制)
static var _tex_cache := {}

var sk: Skeleton3D
var idx := {}
var rest_local := {}
var rest_global := {}
var seg_local := {}
var order: Array = [] # 按骨骼层级深度排序的 key
var hips_rest_pos := Vector3.ZERO
var role := "player"
# P1/P2 人物系统: 三体型 (male/female/strong) 同一骨骼连续蒙皮,
# 顶点 morph 按 rest 位置塑形 (装备件同 morph 防穿模), 模块化装备套装
var body_type := "male"
var equip_set := 0
var part_nodes := {} # 部位名 -> MeshInstance3D (装备更换显隐/材质)
var hair_nodes: Array = []
var role_head_nodes: Array = [] # 兜帽/宽檐等势力头饰, 轻装露发型时隐藏
static var _morph_cache := {} # body|mesh_name -> ArrayMesh
# 审计: 实际被权威时钟驱动过的招式 / 手脚贴合误差
var acts_seen := {}
var last_act := ""
var last_progress := -1.0
var hand_err_max := 0.0
var hand_err_sum := 0.0
var hand_err_n := 0
var foot_err_max := 0.0
var wrist_err_max := 0.0
var head_fwd_local := Vector3(0, 0, 1) # 最近一帧头骨朝前 (角色空间)
var head_up_local := Vector3(0, 1, 0)

static func _tex(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		_tex_cache[path] = load(path)
	return _tex_cache[path]

## ORM 通道接入: R=AO G=rough B=metal (无损 PNG, tools/make_atlas_orm.py)。
## 金属掩膜不再走 JPG。ao/rough/metal 共用同一张 ORM 纹理, 靠
## *_texture_channel 选通道 (RED=0 GREEN=1 BLUE=2)。
static func _apply_orm(m: StandardMaterial3D, orm_path: String) -> void:
	var orm := _tex(orm_path)
	m.ao_enabled = true
	m.ao_texture = orm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness_texture = orm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic_texture = orm
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE

const AtlasLayout := preload("res://scripts/atlas_layout.gd")
const ATLAS_DIR := "res://assets/pbr/atlas/"

## 角色 atlas 材质 (任务B): player/enemy/npc 各一张 1024 diffuse
## (CC0 素材按部位区域拼 + 势力 tint 烘入), normal/ORM 三角色共用
## 同一布局。部位原始 UV 有界, uv1_scale/offset 把它映射进 atlas
## 子区域; 子区域像素 = 世界尺寸 * 1500 tex/m, 各部位密度统一且
## 原始 UV 各向异性 (如胫甲 uv/m x6.85/y2.69) 被子区域宽高比纠正。
## texture_repeat 关闭防跨区域环绕渗色, 子区域内缩 gutter 防 mip 渗色。
static func atlas_mat(role_name: String, part: String) -> StandardMaterial3D:
	var key := "atlas|" + role_name + "|" + part
	if _mat_cache.has(key):
		return _mat_cache[key]
	var t: Array = AtlasLayout.PART_UV[part]
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(ATLAS_DIR + "atlas_" + role_name + "_diffuse.png")
	m.normal_enabled = true
	m.normal_texture = _tex(ATLAS_DIR + "atlas_normal.png")
	m.normal_scale = 0.85
	m.roughness = 1.0
	m.metallic = t[4] # 与 ORM B 通道相乘: 涂漆区掩膜 0 非金属, 露钢区金属
	_apply_orm(m, ATLAS_DIR + "atlas_orm.png")
	m.set("texture_repeat", 0) # DISABLED: atlas 区域采样不环绕
	m.uv1_scale = Vector3(t[0], t[1], 1)
	m.uv1_offset = Vector3(t[2], t[3], 0)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[key] = m
	return m

## 连续服装是世界尺度平铺 UV (u -1.38..3.72 / v 0.29..3.72, 2.4/m),
## 进 atlas 区域会毁掉 repeat 且密度崩塌, 故保留 fabric 平铺材质;
## uv1_scale 按同一 1500 tex/m 目标换算 (0.6104), 与 atlas 部位统一。
static func garment_mat(role_name: String) -> StandardMaterial3D:
	var key := "garment|" + role_name
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(PBR_DIR + "fabric_diffuse.jpg")
	m.albedo_color = ROLE_TINT[role_name].cloth
	m.normal_enabled = true
	m.normal_texture = _tex(PBR_DIR + "fabric_normal.jpg")
	m.normal_scale = 0.85
	m.roughness = 1.0
	m.metallic = 0.0
	_apply_orm(m, PBR_DIR + "fabric_orm.png")
	m.set("texture_repeat", 1) # ENABLED 平铺
	var gs: float = AtlasLayout.GARMENT_UV1_SCALE
	m.uv1_scale = Vector3(gs, gs, 1)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[key] = m
	return m

## 配件 (Box/Cylinder 原始 UV 0..1) 采样 atlas 布/钢区域中央子块
static func acc_mat(role_name: String, kind: String, tint: Color,
		metallic: float) -> StandardMaterial3D:
	var key := "acc|" + role_name + "|" + kind + "|" + tint.to_html()
	if _mat_cache.has(key):
		return _mat_cache[key]
	var t: Array = AtlasLayout.ACC_CLOTH if kind == "cloth" else AtlasLayout.ACC_STEEL
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(ATLAS_DIR + "atlas_" + role_name + "_diffuse.png")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = _tex(ATLAS_DIR + "atlas_normal.png")
	m.normal_scale = 0.85
	m.roughness = 1.0
	m.metallic = metallic
	_apply_orm(m, ATLAS_DIR + "atlas_orm.png")
	m.set("texture_repeat", 0)
	m.uv1_scale = Vector3(t[0], t[1], 1)
	m.uv1_offset = Vector3(t[2], t[3], 0)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[key] = m
	return m

func _equip_material(mesh_name: String) -> Material:
	if mesh_name.begins_with("Continuous"):
		return garment_mat(role)
	if AtlasLayout.PART_UV.has(mesh_name):
		return atlas_mat(role, mesh_name)
	return null # Thin visor light 等走源材质 (保留自发光)

static func _band(y: float, y0: float, y1: float) -> float:
	return smoothstep(y0 - 0.06, y0 + 0.06, y) * (1.0 - smoothstep(y1 - 0.06, y1 + 0.06, y))

## 体型 morph: rest 姿态 (y 上, 双臂斜垂) 按高度带缩放横截面。
## 连续蒙皮权重/UV 不动, 只移顶点 => 肩肘膝变形连续无球关节木偶感;
## 装备件走同一函数, 甲片随体型贴合不穿模不拉伸 (UV 不变)。
static func _morph_point(p: Vector3, body: String) -> Vector3:
	if body == "male":
		return p
	var xf := 1.0
	var zf := 1.0
	if body == "female": # 标准女: 窄肩细腰宽髋, 胸廓收, 四肢纤细
		xf = 1.0 - 0.07 * _band(p.y, 1.14, 1.50) - 0.15 * _band(p.y, 0.98, 1.14) \
			+ 0.07 * _band(p.y, 0.78, 1.00) - 0.05 * _band(p.y, 0.0, 0.78)
		if absf(p.x) > 0.16 and p.y > 1.30:
			xf *= 0.90 # 肩宽收窄
		if absf(p.x) > 0.24:
			xf *= 0.95 # 手臂纤细
		zf = 1.0 - 0.06 * _band(p.y, 1.14, 1.50) - 0.12 * _band(p.y, 0.98, 1.14) \
			+ 0.05 * _band(p.y, 0.78, 1.00)
		p.x *= xf
		p.z *= zf
		if p.z > 0.02: # 胸部隆起 (前胸局部)
			p.z += 0.020 * exp(-pow((p.y - 1.31) / 0.075, 2.0)) \
				* exp(-pow(p.x / 0.085, 2.0))
	else: # strong 强壮男: 宽肩厚胸粗臂, 腰髋腿同步加粗
		xf = 1.0 + 0.13 * _band(p.y, 1.14, 1.52) + 0.04 * _band(p.y, 0.98, 1.14) \
			+ 0.09 * _band(p.y, 0.0, 1.00)
		if absf(p.x) > 0.16 and p.y > 1.30:
			xf *= 1.05
		if absf(p.x) > 0.24:
			xf *= 1.07 # 上臂/前臂围度
		zf = 1.0 + 0.11 * _band(p.y, 1.14, 1.52) + 0.06 * _band(p.y, 0.0, 1.14)
		p.x *= xf
		p.z *= zf
	return p

static func _morph_mesh(src: Mesh, mesh_name: String, body: String) -> Mesh:
	if body == "male" or src == null:
		return src
	var key := body + "|" + mesh_name
	if _morph_cache.has(key):
		return _morph_cache[key]
	var arrays := src.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in verts.size():
		var before := verts[i]
		var after := _morph_point(before, body)
		verts[i] = after
		if normals.size() == verts.size():
			var n := normals[i]
			# 法线按局部缩放比修正 (近似, 保光影连续)
			var sx := after.x / before.x if absf(before.x) > 0.01 else 1.0
			var sz := after.z / before.z if absf(before.z) > 0.01 else 1.0
			normals[i] = Vector3(n.x / maxf(sx, 0.5), n.y, n.z / maxf(sz, 0.5)).normalized()
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_morph_cache[key] = mesh
	return mesh

## f: main.gd Fighter (旧关节代理); role_name: player/npc/enemy
## body: male 标准男 / female 标准女 / strong 强壮男 (空=按 role 默认)
func setup(f: Node3D, role_name: String, body := "") -> void:
	role = role_name
	body_type = body if body != "" else \
		("male" if role == "player" else ("strong" if role == "enemy" else "female"))
	var inst: Node3D = load("res://assets/models/WastelandWarrior_uv.glb").instantiate()
	add_child(inst)
	sk = inst.find_child("Skeleton3D", true, false)
	var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
	if ap:
		ap.active = false # 姿态全由权威时钟驱动, 导入片段不参与正式玩法
		ap.queue_free()
	var tint: Color = ROLE_TINT[role].paint
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m2 := mi as MeshInstance3D
		part_nodes[m2.name] = m2
		if m2.mesh:
			m2.mesh = _morph_mesh(m2.mesh, m2.name, body_type)
		if (m2.name.begins_with("Abdominal") or m2.name.begins_with("Belt")
				or m2.name.begins_with("Hip pouch") or m2.name.begins_with("Utility")):
			m2.visible = false # 小件减 draw call (游戏距离不可见), 剪影件保留
			continue
		var em := _equip_material(m2.name)
		if em:
			m2.material_override = em
		elif m2.mesh and m2.mesh.get_surface_count() > 0:
			var cache_key := role + "|src|" + m2.name
			if not _mat_cache.has(cache_key):
				var src: Material = m2.mesh.surface_get_material(0)
				if src is StandardMaterial3D:
					var dup: StandardMaterial3D = src.duplicate()
					dup.albedo_color = dup.albedo_color * tint
					dup.metallic = minf(dup.metallic, 0.35)
					dup.roughness = maxf(dup.roughness, 0.55)
					if role == "enemy" and dup.emission_enabled:
						dup.emission = Color(1, 0.22, 0.16)
					_mat_cache[cache_key] = dup
				else:
					_mat_cache[cache_key] = null
			if _mat_cache[cache_key]:
				m2.material_override = _mat_cache[cache_key]
	# 骨骼映射与 rest 姿态
	for k in BONE:
		idx[k] = sk.find_bone(BONE[k])
	for i in sk.get_bone_count():
		rest_local[i] = sk.get_bone_rest(i).basis
	for i in sk.get_bone_count():
		_rest_global(i)
	for k in BONE:
		var child: String = CHILD[k]
		if child != "" and idx[child] >= 0:
			seg_local[k] = sk.get_bone_rest(idx[child]).origin.normalized()
		else:
			seg_local[k] = Vector3(0, 1, 0)
	order = BONE.keys()
	order.sort_custom(func(a: String, b: String) -> bool:
		return _depth(idx[a]) < _depth(idx[b]))
	hips_rest_pos = sk.get_bone_rest(idx["hips"]).origin
	# P1 三体型身高比例 (morph 管围度, scale 管身高; 同骨骼动作兼容)
	match body_type:
		"female":
			inst.scale = Vector3(0.97, 0.965, 0.97)
		"strong":
			inst.scale = Vector3(1.03, 1.015, 1.03)
		_:
			inst.scale = Vector3.ONE
	_add_role_accessories()
	_hide_legacy_body(f)

## 骨骼挂点配件: 玩家天线+不对称肩甲+青光条 / 敌人宽檐+背旗杆 /
## NPC 兜帽+背包卷。低面数共享材质, 远距离靠剪影辨认势力。
func _add_role_accessories() -> void:
	var dark := acc_mat(role, "steel", Color(0.30, 0.31, 0.33), 0.7)
	var accent := StandardMaterial3D.new()
	accent.albedo_color = Color(0.1, 0.8, 0.9) if role == "player" else Color(0.85, 0.2, 0.14)
	accent.emission_enabled = true
	accent.emission = accent.albedo_color
	accent.emission_energy_multiplier = 1.6
	var cloth := acc_mat(role, "cloth", Color(0.58, 0.53, 0.45), 0.0) # tint 已烘进 atlas 布区, 再压暗去噪
	var head_att := BoneAttachment3D.new()
	head_att.bone_name = BONE["head"]
	sk.add_child(head_att)
	var chest_att := BoneAttachment3D.new()
	chest_att.bone_name = BONE["chest"]
	sk.add_child(chest_att)
	var mk := func(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3,
			rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = pos
		mi.rotation = rot
		mi.scale = scl
		parent.add_child(mi)
		return mi
	var box := BoxMesh.new(); box.size = Vector3.ONE
	var cyl := CylinderMesh.new(); cyl.top_radius = 0.5; cyl.bottom_radius = 0.5; cyl.height = 1.0
	var cone := CylinderMesh.new(); cone.top_radius = 0.02; cone.bottom_radius = 0.5; cone.height = 1.0
	if role == "player":
		mk.call(head_att, cyl, dark, Vector3(-0.11, 0.30, -0.03), Vector3(0, 0, 0.16), Vector3(0.016, 0.30, 0.016))
		mk.call(head_att, box, accent, Vector3(0, 0.17, 0.115), Vector3.ZERO, Vector3(0.15, 0.022, 0.02))
		mk.call(chest_att, box, dark, Vector3(-0.24, 0.17, 0), Vector3(0, 0, 0.18), Vector3(0.15, 0.045, 0.20))
		mk.call(chest_att, box, accent, Vector3(-0.24, 0.20, 0.08), Vector3.ZERO, Vector3(0.12, 0.015, 0.025))
	elif role == "enemy":
		role_head_nodes.append(mk.call(head_att, cyl, cloth, Vector3(0, 0.24, 0), Vector3(0.05, 0, -0.04), Vector3(0.44, 0.02, 0.44)))
		role_head_nodes.append(mk.call(head_att, cone, cloth, Vector3(0, 0.32, 0), Vector3.ZERO, Vector3(0.28, 0.15, 0.28)))
		mk.call(chest_att, cyl, dark, Vector3(0.15, 0.34, -0.19), Vector3(0.10, 0, -0.08), Vector3(0.02, 0.72, 0.02))
		mk.call(chest_att, box, cloth, Vector3(0.19, 0.55, -0.23), Vector3(0.10, 0, -0.08), Vector3(0.20, 0.30, 0.015))
		mk.call(head_att, box, accent, Vector3(0, 0.16, 0.12), Vector3.ZERO, Vector3(0.13, 0.02, 0.02))
	else: # npc
		role_head_nodes.append(mk.call(head_att, cone, cloth, Vector3(0, 0.22, -0.03), Vector3(0.12, 0, 0), Vector3(0.34, 0.34, 0.34)))
		mk.call(chest_att, box, cloth, Vector3(0, 0.02, -0.24), Vector3.ZERO, Vector3(0.34, 0.44, 0.18))
		mk.call(chest_att, cyl, dark, Vector3(0, 0.30, -0.25), Vector3(0, 0, PI / 2.0), Vector3(0.13, 0.40, 0.13))

	# P2 模块化发型 (按体型, 头骨挂点): 女长发+马尾 / 男短发 / 强壮莫西干+须
	var hair_c: Color = {"female": Color(0.16, 0.10, 0.08),
		"male": Color(0.10, 0.09, 0.08), "strong": Color(0.22, 0.14, 0.08)}[body_type]
	var hair_mat := acc_mat(role, "cloth", hair_c, 0.0)
	var sph := SphereMesh.new()
	sph.radius = 0.5; sph.height = 1.0; sph.radial_segments = 14; sph.rings = 8
	if body_type == "female":
		hair_nodes.append(mk.call(head_att, sph, hair_mat, Vector3(0, 0.20, -0.035),
			Vector3(0.25, 0, 0), Vector3(0.20, 0.24, 0.21))) # 发盖
		hair_nodes.append(mk.call(head_att, box, hair_mat, Vector3(0, -0.02, -0.115),
			Vector3(0.10, 0, 0), Vector3(0.17, 0.52, 0.055))) # 背后长发
		hair_nodes.append(mk.call(head_att, cyl, hair_mat, Vector3(0.085, 0.02, -0.10),
			Vector3(0.18, 0, -0.10), Vector3(0.055, 0.42, 0.055))) # 侧马尾
	elif body_type == "strong":
		hair_nodes.append(mk.call(head_att, box, hair_mat, Vector3(0, 0.30, -0.01),
			Vector3(-0.08, 0, 0), Vector3(0.045, 0.16, 0.24))) # 莫西干
		hair_nodes.append(mk.call(head_att, box, hair_mat, Vector3(0, 0.015, 0.085),
			Vector3(0.15, 0, 0), Vector3(0.13, 0.14, 0.05))) # 胡须
	else:
		hair_nodes.append(mk.call(head_att, sph, hair_mat, Vector3(0, 0.215, -0.02),
			Vector3(0.18, 0, 0), Vector3(0.195, 0.20, 0.205))) # 短发盖
	for hn in hair_nodes:
		(hn as MeshInstance3D).visible = false # 默认戴盔隐藏, 轻装套装显示

## P2 模块化装备套装更换 (非换色: 部件显隐+材质类别+肩甲体积):
## 0 标准甲 (盔+胸甲+肩甲+臂甲+胫甲+靴) / 1 轻装 (去盔露发型、
## 去肩甲胸甲、布衣+皮靴) / 2 重甲 (全甲+钢材质+肩甲放大)。
## 部件 UV/atlas PBR 不变, morph 已随体型贴合防穿模拉伸。
func set_equipment(set_id: int) -> void:
	equip_set = clampi(set_id, 0, 2)
	var show := func(prefixes: Array, vis: bool) -> void:
		for part_name in part_nodes:
			for pre in prefixes:
				if part_name.begins_with(pre):
					(part_nodes[part_name] as MeshInstance3D).visible = vis
	var helm := ["Fitted helmet", "Angular mask", "Recessed visor", "Thin visor"]
	var chest := ["Chest plate", "Chest trim"]
	var shoulder := ["Shoulder shell"]
	var limbs := ["Forearm vambrace", "Shin guard", "Shin marking", "Thigh armor"]
	for hn in role_head_nodes:
		(hn as MeshInstance3D).visible = equip_set != 1
	match equip_set:
		0:
			show.call(helm + chest + shoulder + limbs, true)
			for hn in hair_nodes:
				(hn as MeshInstance3D).visible = body_type == "female" # 马尾盔外可见
		1:
			show.call(helm + chest + shoulder, false)
			show.call(limbs, true)
			for hn in hair_nodes:
				(hn as MeshInstance3D).visible = true
		2:
			show.call(helm + chest + shoulder + limbs, true)
			for hn in hair_nodes:
				(hn as MeshInstance3D).visible = false
	# 材质类别: 重甲钢 / 轻装皮布 / 标准 atlas 势力甲
	for part_name in part_nodes:
		var node := part_nodes[part_name] as MeshInstance3D
		if not node.visible:
			continue
		if equip_set == 2 and (part_name.begins_with("Chest plate")
				or part_name.begins_with("Shoulder shell")
				or part_name.begins_with("Boot ankle")
				or part_name.begins_with("Shin guard")):
			node.material_override = acc_mat(role, "steel", Color(0.62, 0.65, 0.70), 0.85)
			node.scale = Vector3.ONE # 重甲靠钢材质+全甲, 不放大肩球
		elif equip_set == 1 and (part_name.begins_with("Boot ankle")
				or part_name.begins_with("Forearm vambrace")):
			node.material_override = acc_mat(role, "cloth", Color(0.45, 0.34, 0.24), 0.0)
			node.scale = Vector3.ONE
		else:
			var em := _equip_material(part_name)
			if em:
				node.material_override = em
			node.scale = Vector3.ONE

func _depth(i: int) -> int:
	var d := 0
	var p := sk.get_bone_parent(i)
	while p >= 0:
		d += 1
		p = sk.get_bone_parent(p)
	return d

func _rest_global(i: int) -> Basis:
	if rest_global.has(i):
		return rest_global[i]
	var p := sk.get_bone_parent(i)
	var b: Basis = (_rest_global(p) if p >= 0 else Basis.IDENTITY) * rest_local[i]
	rest_global[i] = b
	return b

func _hide_legacy_body(f: Node3D) -> void:
	# 隐藏旧身体网格; 武器/盾/左匕/收纳挂载子树保留 (旧轨迹与判定不变)
	var keep: Array = []
	for n in [f.get("sword"), f.get("shield"), f.get("dagger2"),
			f.get("carry_back"), f.get("carry_shield"),
			f.get("carry_waist_l"), f.get("carry_waist_r")]:
		if n:
			keep.append(n)
	var hips: Node3D = f.get("hips")
	if hips == null:
		return
	for mi in hips.find_children("*", "MeshInstance3D", true, false):
		var node: Node = mi
		var kept := false
		while node != null and node != hips:
			if node in keep:
				kept = true
				break
			node = node.get_parent()
		if not kept:
			(mi as MeshInstance3D).visible = false

func _dir(f: Node3D, a: Node3D, b: Node3D) -> Vector3:
	# 世界方向 -> Fighter 局部 (角色空间 x右 y上 z前), 与骨骼空间一致
	var d: Vector3 = b.global_position - a.global_position
	if d.length() < 0.001:
		return Vector3.UP
	return (f.global_transform.basis.inverse() * d).normalized()

func _fwd(f: Node3D, n: Node3D) -> Vector3:
	return (f.global_transform.basis.inverse() * n.global_transform.basis.z).normalized()


func _set_dir(key: String, dir_skel: Vector3, desired: Dictionary) -> void:
	var i: int = idx[key]
	var p := sk.get_bone_parent(i)
	var parent_global: Basis = desired.get(p, _rest_global(p) if p >= 0 else Basis.IDENTITY)
	var rest_dir: Vector3 = (rest_global[i] * seg_local[key]).normalized()
	var dg: Basis = Basis(Quaternion(rest_dir, dir_skel.normalized())) * rest_global[i]
	desired[i] = dg
	sk.set_bone_pose_rotation(i, (parent_global.inverse() * dg).get_rotation_quaternion())

## 终端骨骼完整基变换: desired_global 直接给定 (角色/骨骼空间)
func _set_basis(key: String, dg: Basis, desired: Dictionary) -> void:
	var i: int = idx[key]
	var p := sk.get_bone_parent(i)
	var parent_global: Basis = desired.get(p, _rest_global(p) if p >= 0 else Basis.IDENTITY)
	desired[i] = dg
	sk.set_bone_pose_rotation(i, (parent_global.inverse() * dg).get_rotation_quaternion())

func _auth_basis(f: Node3D, n: Node3D) -> Basis:
	# 权威节点基 -> Fighter 角色空间 (x右 y上 z前), 与骨骼空间一致
	return (f.global_transform.basis.inverse() * n.global_transform.basis).orthonormalized()

## 双骨 IK: 根骨/中骨方向解到目标点 (手掌/脚踝), 极向量取当前中关节位置保弯曲面
func _ik(root_key: String, mid_key: String, target: Vector3, desired: Dictionary) -> void:
	var root_pos: Vector3 = sk.get_bone_global_pose(idx[root_key]).origin
	var mid_pos: Vector3 = sk.get_bone_global_pose(idx[mid_key]).origin
	var l1: float = sk.get_bone_rest(idx[mid_key]).origin.length()
	var end_key: String = CHILD[mid_key]
	var l2: float = sk.get_bone_rest(idx[end_key]).origin.length()
	var to_t := target - root_pos
	var d := clampf(to_t.length(), 0.12, l1 + l2 - 0.004)
	if to_t.length() < 0.001:
		return
	var dir_t := to_t.normalized()
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var pole := mid_pos - root_pos
	pole = pole - dir_t * pole.dot(dir_t)
	if pole.length() < 0.01:
		pole = Vector3(0, -1, -0.4)
	pole = pole.normalized()
	var elbow := root_pos + dir_t * a + pole * h
	var end_pos := root_pos + dir_t * d
	_set_dir(root_key, elbow - root_pos, desired)
	_set_dir(mid_key, end_pos - elbow, desired)

## 每子步在 main._pose 之后调用: 读权威关节方向, 写骨骼姿态
func update_from_fighter(f: Node3D) -> void:
	if sk == null:
		return
	var dirs := {
		"hips": _dir(f, f.hips, f.torso),
		"spine": _dir(f, f.torso, f.head),
		"chest": _dir(f, f.torso, f.head),
		"head": _fwd(f, f.head),
		"larm": _dir(f, f.arm_l, f.fore_l),
		"lfore": _dir(f, f.fore_l, f.hand_l),
		"lhand": -(f.global_transform.basis.inverse() * f.hand_l.global_transform.basis.y).normalized(),
		"rarm": _dir(f, f.arm_r, f.fore_r),
		"rfore": _dir(f, f.fore_r, f.hand_r),
		"rhand": -(f.global_transform.basis.inverse() * f.hand_r.global_transform.basis.y).normalized(),
		"lup": _dir(f, f.leg_l, f.shin_l),
		"lleg": _dir(f, f.shin_l, f.foot_l),
		"lfoot": _fwd(f, f.foot_l),
		"rup": _dir(f, f.leg_r, f.shin_r),
		"rleg": _dir(f, f.shin_r, f.foot_r),
		"rfoot": _fwd(f, f.foot_r),
	}
	var desired := {} # bone idx -> 期望全局 Basis (骨骼空间)
	for k in order:
		var i: int = idx[k]
		if i < 0:
			continue
		var p := sk.get_bone_parent(i)
		var parent_global: Basis = desired.get(p, _rest_global(p) if p >= 0 else Basis.IDENTITY)
		var dir_skel: Vector3 = dirs[k]
		var rest_dir: Vector3 = (rest_global[i] * seg_local[k]).normalized()
		var q := Quaternion(rest_dir, dir_skel)
		var dg: Basis = Basis(q) * rest_global[i]
		desired[i] = dg
		sk.set_bone_pose_rotation(i, (parent_global.inverse() * dg).get_rotation_quaternion())
	# Issue #9 胸廓呼吸: 胸骨横向/前后微扩张 (idle_breath -1..1,
	# 非 idle 时 main.gd 衰减回 0), 肩随动由权威 alz/arz 呼吸项带入。
	# 只缩放胸骨不缩放整人, 髋高不动 => 不是上下弹跳。
	var br: float = clampf(float(f.get("idle_breath")), -1.0, 1.0)
	sk.set_bone_pose_scale(idx["chest"], Vector3(1.0 + 0.018 * br, 1.0, 1.0 + 0.026 * br))
	sk.set_bone_pose_scale(idx["spine"], Vector3(1.0 + 0.008 * br, 1.0, 1.0 + 0.012 * br))
	# 髋高/重心偏移跟随权威 hy/hipsz/hipfz
	var off: Vector3 = f.hips.position - Vector3(0, 0.96, 0)
	off.y += 0.030 # GLB 肩高 1.43 vs 权威臂原点 1.52: 髋抬 3cm 对齐肩线, 腿 IK 贴脚补偿
	sk.set_bone_pose_position(idx["hips"], hips_rest_pos + off)
	# 终端骨骼完整基 (Issue #3): 头/手/脚不再用单方向最短弧对齐。
	# 头: 权威 head 基 (含躯干前倾+头回正/搏斗低头) * rest_global(head)
	_set_basis("head", _auth_basis(f, f.head) * rest_global[idx["head"]], desired)
	head_fwd_local = (desired[idx["head"]] as Basis).z.normalized()
	head_up_local = (desired[idx["head"]] as Basis).y.normalized()
	# 双骨 IK 贴合: 手骨原点=腕, 目标=权威 pron 原点 (腕), 掌心再由
	# 完整手基落到握把; 旧版拿腕骨原点去贴掌心目标, 天然差一掌长
	# (Issue #5 极端偏差 0.396m 的一部分)。两轮迭代: 第二轮以更新后
	# 肘/膝为极向量, 收紧极端招式 (双匕交叉等) 贴合。
	for _pass in 2:
		_ik("rarm", "rfore", f.to_local(f.pron_r.global_position), desired)
		_ik("larm", "lfore", f.to_local(f.pron_l.global_position), desired)
		_ik("rup", "rleg", f.to_local(f.foot_r.global_position), desired)
		_ik("lup", "lleg", f.to_local(f.foot_l.global_position), desired)
	_set_basis("rhand", _auth_basis(f, f.pron_r) * rest_global[idx["rhand"]], desired)
	_set_basis("lhand", _auth_basis(f, f.pron_l) * rest_global[idx["lhand"]], desired)
	_set_basis("rfoot", _auth_basis(f, f.foot_r) * rest_global[idx["rfoot"]], desired)
	_set_basis("lfoot", _auth_basis(f, f.foot_l) * rest_global[idx["lfoot"]], desired)
	# 审计记录 (不影响玩法)
	if f.attack_t >= 0.0 and f.act_kind != "":
		acts_seen[f.act_kind] = int(acts_seen.get(f.act_kind, 0)) + 1
		last_act = f.act_kind
		last_progress = clampf(f.attack_t / maxf(f.act_dur, 0.01), 0.0, 1.0)
		var palm: Vector3 = f.pron_r.global_transform * Vector3(0, -0.075, 0.012)
		var wrist_world: Vector3 = sk.global_transform * sk.get_bone_global_pose(idx["rhand"]).origin
		wrist_err_max = maxf(wrist_err_max, wrist_world.distance_to(f.pron_r.global_position))
		# 掌心估计: 腕骨原点 + 权威掌心偏移 (手基已完整对齐权威 pron 基)
		var hand_world: Vector3 = wrist_world + (palm - f.pron_r.global_position)
		var err := palm.distance_to(hand_world)
		hand_err_max = maxf(hand_err_max, err)
		hand_err_sum += err
		hand_err_n += 1
	var foot_world: Vector3 = sk.global_transform * sk.get_bone_global_pose(idx["lfoot"]).origin
	foot_err_max = maxf(foot_err_max, foot_world.distance_to(f.foot_l.global_position))

func reset_audit() -> void:
	acts_seen.clear()
	hand_err_max = 0.0; hand_err_sum = 0.0; hand_err_n = 0
	wrist_err_max = 0.0; foot_err_max = 0.0

func audit_line() -> String:
	return "acts_driven=%d %s hand_err_avg=%.3f hand_err_max=%.3f wrist_err_max=%.3f foot_err_max=%.3f head_fwd=%s head_up=%s" % [
		acts_seen.size(), str(acts_seen.keys()),
		hand_err_sum / maxf(hand_err_n, 1), hand_err_max, wrist_err_max, foot_err_max,
		str(head_fwd_local.snapped(Vector3.ONE * 0.01)),
		str(head_up_local.snapped(Vector3.ONE * 0.01))]
