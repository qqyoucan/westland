extends Node3D
# 视觉适配层 (Issues #1/#2, 2026-12-20)
# 人物模型 (2026-12-20 body1): 三套独立 GLB (Body_male/female/strong,
# tools/make_bodies.py 生成, 各自关节 rest/截面/脸部拓扑/发型/肤色,
# 非同一模型 morph 变形); 仅骨名层级与骨段长 (.30/.27/.42/.42) 共享
# 以保 48 招权威姿态链。IK 坐标空间: 目标先变换到骨骼空间再解算
# (旧版 fighter 空间目标直喂骨骼空间 + 非均匀 inst.scale => 不同体型
# 腕/脚贴合与接地系统性偏移); inst 不再缩放, 体型差异全在模型本身。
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
# Rocketbox 现成模型 (Microsoft Rocketbox MIT, Hao 附件 9 模型):
# Bip01 骨名映射。注意空间侧别: 游戏左臂在 -X, Rocketbox 解剖学
# R 臂在 -X / L 臂在 +X, 故游戏左->Bip01 R, 游戏右->Bip01 L,
# 与旧模型 hand-1(-X)/hand1(+X) 空间一致, 武器挂点不变。
const ROCKET_BONE := {
	"hips": "Bip01 Pelvis", "spine": "Bip01 Spine", "chest": "Bip01 Spine2",
	"head": "Bip01 Head",
	"larm": "Bip01 R UpperArm", "lfore": "Bip01 R Forearm", "lhand": "Bip01 R Hand",
	"rarm": "Bip01 L UpperArm", "rfore": "Bip01 L Forearm", "rhand": "Bip01 L Hand",
	"lup": "Bip01 R Thigh", "lleg": "Bip01 R Calf", "lfoot": "Bip01 R Foot",
	"rup": "Bip01 L Thigh", "rleg": "Bip01 L Calf", "rfoot": "Bip01 L Foot",
}
# Rocketbox 手终端校准: 手骨局部 +X=手指方向, -Y=掌心法线,
# 拇指侧 game右(解剖L)=-Z / game左(解剖R)=+Z。映射到权威 pron 帧:
# 手指->-Y(武器轴向), 拇指侧->旧手拇指侧, 得 C 两手相同 (见推导)。
const ROCKET_HAND_CALIB := Basis(Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0))
# 固定外观 (#8/#10 最新): 主角兜帽男18 / 队友夹克长靴女 /
# 匪徒深色夹克男04 / 商贩平民女 / 守卫军人女 / 工人 / 医生 / 平民男04。
# 军警仅罕见旧文明遗迹精锐储备, 非默认近战人物。
# Grab3D CC0 (AI-assisted 见 license): Hao 定版主角棕色兜帽
# hooded-rogue-grip (mx.zip, Grip_L/R morph), 义体佣兵留 NPC 备选。
# grab2 (Hao 附件 Westland-548c17a1.zip): 主角换手部开合版
# cyberpunk-character-grip (同 24 骨/mesh/UV/权重, 仅追加两组
# POSITION morph Grip_L/Grip_R, 解剖左右: L=左义体手=游戏右手
# 持械手, R=右裸手=游戏左手; 0=展开 0.5=半握 1=闭合候选),
# 按持握状态驱动, 不重制人体/手指骨骼; 队友 hooded-rogue 不动。
const GRAB_BONE := {
	"hips": "Hips", "spine": "Spine", "chest": "Spine02", "head": "Head",
	"larm": "RightArm", "lfore": "RightForeArm", "lhand": "RightHand",
	"rarm": "LeftArm", "rfore": "LeftForeArm", "rhand": "LeftHand",
	"lup": "RightUpLeg", "lleg": "RightLeg", "lfoot": "RightFoot",
	"rup": "LeftUpLeg", "rleg": "LeftLeg", "rfoot": "LeftFoot",
}
const GRAB_HAND_CALIB := Basis(Vector3(1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, -1))
const GRAB_MODELS := {
	"grab_cyber": "cyberpunk-character-grip",
	"grab_rogue": "hooded-rogue-grip",
}
const ROCKET_MODELS := {
	"rocket_police": "Police_Male_02",
	"rocket_police_f": "Police_Female_01",
	"rocket_military": "Military_Male_01",
	"rocket_military_f": "Military_Female_01",
	"rocket_civilian": "Male_Adult_04",
	"rocket_civilian18": "Male_Adult_18",
	"rocket_civilian_f": "Female_Adult_04",
	"rocket_medical": "Medical_Male_01",
	"rocket_construction": "Construction_Male_01",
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
var bone_map: Dictionary = BONE
var is_rocket := false
var is_grab := false
var equip_set := 0
var part_nodes := {} # 部位名 -> MeshInstance3D (装备更换显隐/材质)
var hair_nodes: Array = []
var role_head_nodes: Array = []
var finger_idx := {} # Issue #10: "index1-1" 等 -> bone idx
var finger_axis := {} # Issue #10: bone idx -> rest 局部 flex_axis (逐关节缓存)
var faction := "town" # legion/barbarian/town, 由 team 派发不按 body_type
var grip_cur := Vector2(0.25, 0.25) # 左右手当前握紧度 (平滑) # 兜帽/宽檐等势力头饰, 轻装露发型时隐藏
var blend_mesh: MeshInstance3D # grab2 手部开合 morph 所在网格 (无则 null)
var grip_blend_idx := {} # "Grip_L"/"Grip_R" -> blend shape 索引 (遍历名字找, 不写死)
var hand_snap := [Vector3.ZERO, Vector3.ZERO] # grab2 左右手柄校准偏移 (世界, 上帧已施加量)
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
	m.albedo_color = {"player": Color(0.54, 0.50, 0.42), "npc": Color(0.57, 0.50, 0.40), "enemy": Color(0.52, 0.42, 0.36)}[role_name] # Polish: 旧布暖灰褐, 非绿甲
	m.normal_enabled = true
	m.normal_texture = _tex(PBR_DIR + "fabric_normal.jpg")
	m.normal_scale = 0.42 # Polish: 降法线切面碎光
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

static func pbr_mat(role_name: String, cat: String, tint: Color,
		metallic: float) -> StandardMaterial3D:
	var key := "pbr|" + role_name + "|" + cat
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(PBR_DIR + cat + "_diffuse.jpg")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = _tex(PBR_DIR + cat + "_normal.jpg")
	m.normal_scale = 0.58 # Polish: 磨损金属/皮革法线收敛
	m.roughness = 1.0
	m.metallic = metallic
	_apply_orm(m, PBR_DIR + cat + "_orm.png")
	m.set("texture_repeat", 1)
	m.uv1_scale = Vector3(2.0, 2.0, 1)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[key] = m
	return m

static func skin_mat(body: String) -> StandardMaterial3D:
	var key := "skin|" + body
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	# diffuse 为近白肤质变化图, 肤色/唇色走顶点色 (不双重压暗)
	if body == "v3male":
		# Clothing Rebuild: MakeHuman CC0 young_asian_male 真皮肤贴图
		# (原 UV), 不再叠顶点色双重压暗
		m.albedo_texture = _tex(PBR_DIR + "charv3/skin_diffuse.jpg")
		m.albedo_color = Color(0.66, 0.60, 0.55) # 暖肤压过曝, 防夜光下惨白
	else:
		m.albedo_texture = _tex("res://assets/pbr/skin/skin_" + body + "_diffuse.png")
		m.albedo_color = Color(0.80, 0.78, 0.76) # 压过曝, 肤色顶点色承担色相
		m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED # 袖口/领口/裤脚开口内侧不镂空
	m.normal_enabled = true
	m.normal_texture = _tex("res://assets/pbr/skin/skin_" + body + "_normal.png")
	m.normal_scale = 0.55
	m.roughness = 1.0
	m.metallic = 0.0
	_apply_orm(m, "res://assets/pbr/skin/skin_" + body + "_orm.png")
	m.set("texture_repeat", 1)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[key] = m
	return m

static func vc_mat(kind: String) -> StandardMaterial3D:
	var key := "vc|" + kind
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.22 if kind == "eyes" else 0.88
	m.metallic = 0.0
	_mat_cache[key] = m
	return m

## Polish 细节件材质: 缝线皮带/绑带布 (CC0 皮革/布料派生, 见
## tools/polish_character_v3.py), 扣件裸钢, 护膝磨损涂装金属。
static func detail_mat(kind: String) -> StandardMaterial3D:
	var key := "detail|" + kind
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	if kind == "steel":
		m.albedo_texture = _tex(PBR_DIR + "bare_steel_diffuse.jpg")
		m.albedo_color = Color(0.62, 0.64, 0.66)
		m.normal_enabled = true
		m.normal_texture = _tex(PBR_DIR + "bare_steel_normal.jpg")
		m.normal_scale = 0.5
		m.roughness = 1.0
		m.metallic = 0.9
		_apply_orm(m, PBR_DIR + "bare_steel_orm.png")
	else:
		m.albedo_texture = _tex(PBR_DIR + "charv3/" + kind + "_diffuse.jpg")
		m.albedo_color = Color(0.92, 0.90, 0.88)
		m.normal_enabled = true
		m.normal_texture = _tex(PBR_DIR + "charv3/" + kind + "_normal.jpg")
		m.normal_scale = 0.6
		m.roughness = 1.0
		m.metallic = 0.0
		_apply_orm(m, PBR_DIR + "charv3/" + kind + "_orm.png")
		m.cull_mode = BaseMaterial3D.CULL_DISABLED # 开口绑带双面
	m.set("texture_repeat", 1)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[key] = m
	return m

## Clothing Rebuild (MakeHuman CC0 独立网格): 服装/靴/发用资产自带
## diffuse/normal/AO 派生 1024 贴图 (tools/rebuild_clothing_v3.py),
## 低饱和灰褐, 不走 atlas/挤出壳材质。
static func cloth_rebuild_mat(kind: String, tint := Color(0.92, 0.90, 0.88)) -> StandardMaterial3D:
	var key := "clothrebuild|" + kind + "|" + str(tint)
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(PBR_DIR + "charv3/" + kind + "_diffuse." +
		("png" if kind == "hair" else "jpg"))
	m.albedo_color = tint
	m.cull_mode = BaseMaterial3D.CULL_DISABLED # 开口服装壳双面, 防袖口裤脚靴口镂空
	m.roughness = 0.88
	m.metallic = 0.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if kind == "suit":
		m.normal_enabled = true
		m.normal_texture = _tex(PBR_DIR + "charv3/suit_normal.jpg")
		m.normal_scale = 0.45
		_apply_orm(m, PBR_DIR + "charv3/suit_orm.png")
		m.roughness = 1.0
	elif kind == "boots":
		m.normal_enabled = true
		m.normal_texture = _tex(PBR_DIR + "leather_normal.jpg")
		m.normal_scale = 0.45
		_apply_orm(m, PBR_DIR + "leather_orm.png")
		m.roughness = 1.0
		# clothingfix1: boots diffuse is the asset's own 0..1 UV;
		# uv1_scale 2x tiled it and put a texture seam mid-boot.
	elif kind == "hair":
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.26
		m.albedo_color = Color(0.78, 0.76, 0.74)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.72
	_mat_cache[key] = m
	return m

func _equip_material(mesh_name: String) -> Material:
	if mesh_name.begins_with("V4 "):
		return vc_mat("hair") # v4 现成人物: 顶点色即材质 (rig.mjs)
	if mesh_name == "Garment suit":
		var suit_tint := Color(0.80, 0.82, 0.84) if faction == "legion" else (Color(0.86, 0.78, 0.72) if faction == "barbarian" else Color(0.84, 0.81, 0.74)) # lowfix1 低饱和废土
		return cloth_rebuild_mat("suit", suit_tint)
	if mesh_name == "Boots":
		return cloth_rebuild_mat("boots")
	if mesh_name == "Hair" and body_type == "v3male":
		return cloth_rebuild_mat("hair")
	if mesh_name == "Skin masked":
		return skin_mat(body_type)
	if mesh_name.begins_with("Strap") or mesh_name.begins_with("Pouch"):
		return detail_mat("strap")
	if mesh_name.begins_with("Wrap") or mesh_name.begins_with("Scarf") \
			or mesh_name.begins_with("Bedroll") or mesh_name.begins_with("Patch"):
		return detail_mat("wrap")
	if mesh_name.begins_with("Buckle"):
		return detail_mat("steel")
	if mesh_name.begins_with("Pad knee"):
		return pbr_mat(role, "painted_metal", ROLE_TINT[role].paint, 0.9)
	if mesh_name == "Face" or mesh_name == "Skin body" or mesh_name.begins_with("Hand "):
		return skin_mat(body_type)
	if mesh_name == "Eyes":
		return vc_mat("eyes")
	if mesh_name == "Hair":
		return vc_mat("hair")
	if mesh_name.begins_with("Continuous"):
		return garment_mat(role)
	if mesh_name.begins_with("Boot") or mesh_name.begins_with("Utility"):
		return pbr_mat(role, "leather", ROLE_TINT[role].leather, 0.0)
	if AtlasLayout.PART_UV.has(mesh_name):
		return pbr_mat(role, "painted_metal", ROLE_TINT[role].paint, 0.9)
	return null # Thin visor light 等走源材质 (保留自发光)

## f: main.gd Fighter (旧关节代理); role_name: player/npc/enemy
## body: male 标准男 / female 标准女 / strong 强壮男 (空=按 role 默认)
func setup(f: Node3D, role_name: String, body := "", faction_name := "") -> void:
	role = role_name
	faction = faction_name if faction_name != "" else ("legion" if role == "player" else ("barbarian" if role == "enemy" else "town"))
	body_type = body if body != "" else "v3male"
	# Hao 选历届排列#4: 全员 V3 人体 Body_v3male.glb 真实加载,
	# 不再把 v3male 映射成 male/female 几何体。旧 grab/v4 键仍映射回退。
	if body_type in ["grab_rogue", "grab_cyber", "v4male"]:
		body_type = "female" if role == "npc" else "male"
	elif ROCKET_MODELS.has(body_type) or body_type in ["male", "female", "strong"]:
		body_type = "v3male" # 全员统一 V3, 不再分几何体型
	is_grab = GRAB_MODELS.has(body_type)
	is_rocket = ROCKET_MODELS.has(body_type) or is_grab
	bone_map = GRAB_BONE if is_grab else (ROCKET_BONE if is_rocket else BONE)
	var model_path: String = "res://assets/models/grab3d/" + str(GRAB_MODELS[body_type]) + ".glb" if is_grab \
		else ("res://assets/models/rocketbox/" + str(ROCKET_MODELS[body_type]) + ".glb" \
		if is_rocket else "res://assets/models/Body_" + body_type + ".glb")
	print("[visual] role=", role, " body=", body_type, " model=", model_path)
	var inst: Node3D = load(model_path).instantiate()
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
		# grab2: 发现 Grip_L/Grip_R 形态键 (实际 get_blend_shape_count=2)
		if m2.get_blend_shape_count() > 0 and m2.mesh:
			for bi in m2.mesh.get_blend_shape_count():
				var bname: String = str(m2.mesh.get_blend_shape_name(bi))
				if bname in ["Grip_L", "Grip_R"]:
					blend_mesh = m2
					grip_blend_idx[bname] = bi
		if (m2.name.begins_with("Abdominal") or m2.name.begins_with("Belt")
				or m2.name.begins_with("Hip pouch") or m2.name.begins_with("Utility")):
			m2.visible = false # 小件减 draw call (游戏距离不可见), 剪影件保留
			continue
		var em := null if is_rocket else _equip_material(m2.name)
		if is_rocket:
			pass # 现成模型保留源材质/贴图, 不套旧 atlas/PBR 覆盖
		elif em:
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
	if not grip_blend_idx.is_empty():
		print("[visual] grip blend shapes=", grip_blend_idx,
			" count=", blend_mesh.get_blend_shape_count())
	# 骨骼映射与 rest 姿态
	for k in bone_map:
		idx[k] = sk.find_bone(bone_map[k])
	if is_rocket and not is_grab:
		# 游戏左(-X)=解剖 R, 游戏右(+X)=解剖 L; Finger0=拇指
		# 1=食指 2=中指 3=无名指 4=小指, 后缀 1/2=中/末节
		var rmap := {"index": "1", "middle": "2", "ring": "3", "pinky": "4"}
		for gside in ["-1", "1"]:
			var aside := "R" if gside == "-1" else "L"
			for fname in rmap:
				finger_idx[fname + "1" + gside] = sk.find_bone("Bip01 " + aside + " Finger" + rmap[fname])
				finger_idx[fname + "2" + gside] = sk.find_bone("Bip01 " + aside + " Finger" + rmap[fname] + "1")
				finger_idx[fname + "3" + gside] = sk.find_bone("Bip01 " + aside + " Finger" + rmap[fname] + "2")
			finger_idx["thumb1" + gside] = sk.find_bone("Bip01 " + aside + " Finger0")
			finger_idx["thumb2" + gside] = sk.find_bone("Bip01 " + aside + " Finger01")
	else:
		for side in ["-1", "1"]:
			for fname in ["index", "middle", "ring", "pinky"]:
				for i in [1, 2, 3]:
					finger_idx[fname + str(i) + side] = sk.find_bone(fname + str(i) + side)
			for i in [1, 2]:
				finger_idx["thumb" + str(i) + side] = sk.find_bone("thumb" + str(i) + side)
	for i in sk.get_bone_count():
		rest_local[i] = sk.get_bone_rest(i).basis
	for i in sk.get_bone_count():
		_rest_global(i)
	if is_rocket and not is_grab:
		_cache_finger_axes()
	for k in bone_map:
		var child: String = CHILD[k]
		if child != "" and idx[child] >= 0:
			seg_local[k] = sk.get_bone_rest(idx[child]).origin.normalized()
		else:
			seg_local[k] = Vector3(0, 1, 0)
	order = bone_map.keys()
	order.sort_custom(func(a: String, b: String) -> bool:
		return _depth(idx[a]) < _depth(idx[b]))
	hips_rest_pos = sk.get_bone_rest(idx["hips"]).origin
	inst.scale = Vector3.ONE # 体型差异在独立模型内, 不缩放 (IK 坐标空间根修)
	_add_role_accessories()
	if body_type == "v3male":
		_add_lowfix_covers()
	# 默认套装突出体型辨识: 女轻装露脸发 / 强壮重甲 / 标准男标准甲
	set_equipment(1 if body_type in ["female", "v3male", "v4male"] or is_rocket else (2 if body_type == "strong" else 0))
	_hide_legacy_body(f)


## Issue #10 手指明确轴向: 逐关节缓存 rest 局部 flex_axis。
## 掌心法线=手骨局部 -Y (ROCKET_HAND_CALIB 实测); 四指轴=
## cross(指段方向, 掌心方向) 正角卷向掌心; 拇指单独对掌:
## cross(拇指段方向, 指向食指根方向)。末节无子骨用前一段方向。
## 全局轴经逆 rest 基转局部, pose=rest_local_q * Quaternion(axis,curl),
## 不再统一 UP 轴盲乘左右符号。
func _cache_finger_axes() -> void:
	var origins := {}
	for i in sk.get_bone_count():
		var par := sk.get_bone_parent(i)
		origins[i] = (origins[par] + _rest_global(par) * sk.get_bone_rest(i).origin) if par >= 0 else sk.get_bone_rest(i).origin
	for gside in ["-1", "1"]:
		var hand: int = idx["lhand" if gside == "-1" else "rhand"]
		var palm: Vector3 = (_rest_global(hand) * Vector3(0, -1, 0)).normalized()
		for fname in ["index", "middle", "ring", "pinky"]:
			var prev_dir := Vector3.ZERO
			for i in [1, 2, 3]:
				var bi: int = finger_idx.get(fname + str(i) + gside, -1)
				if bi < 0: continue
				var child := -1
				for c in sk.get_bone_children(bi): child = c
				var dir: Vector3 = ((origins[child] - origins[bi]) as Vector3).normalized() if child >= 0 else prev_dir
				if dir.length() < 0.5: dir = (_rest_global(bi) * Vector3.RIGHT).normalized()
				prev_dir = dir
				var ax_g: Vector3 = dir.cross(palm)
				if ax_g.length() < 0.05: ax_g = _rest_global(bi) * Vector3.BACK
				finger_axis[bi] = (_rest_global(bi).inverse() * ax_g.normalized()).normalized()
		var index_root: int = finger_idx.get("index1" + gside, -1)
		for i in [1, 2]:
			var bi2: int = finger_idx.get("thumb" + str(i) + gside, -1)
			if bi2 < 0 or index_root < 0: continue
			var child2 := -1
			for c in sk.get_bone_children(bi2): child2 = c
			var dir2: Vector3 = ((origins[child2] - origins[bi2]) as Vector3).normalized() if child2 >= 0 else (_rest_global(bi2) * Vector3.RIGHT).normalized()
			var to_index: Vector3 = ((origins[index_root] - origins[bi2]) as Vector3).normalized()
			var ax2: Vector3 = dir2.cross(to_index)
			if ax2.length() < 0.05: ax2 = dir2.cross(palm)
			finger_axis[bi2] = (_rest_global(bi2).inverse() * ax2.normalized()).normalized()
	print("[finger-axis] cached=", finger_axis.size(), " sample=", finger_axis.get(finger_idx.get("index11", -1), Vector3.ZERO))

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
	head_att.bone_name = bone_map["head"]
	sk.add_child(head_att)
	var chest_att := BoneAttachment3D.new()
	chest_att.bone_name = bone_map["chest"]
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
	if body_type == "v3male":
		# V3 全员同体: 势力靠脚环(主) + 胸前旗贴 + 服装染色区分,
		# 不加兜帽/宽檐/背包/天线等旧配件遮挡人体完整性核对
		var fac2 := Color(0.15, 0.45, 1.0) if faction == "legion" else (Color(0.9, 0.16, 0.10) if faction == "barbarian" else Color(0.95, 0.65, 0.15))
		var fm2 := StandardMaterial3D.new()
		fm2.albedo_color = fac2
		fm2.emission_enabled = true
		fm2.emission = fac2
		fm2.emission_energy_multiplier = 0.35
		mk.call(chest_att, box, fm2, Vector3(0.12, 0.18, 0.15), Vector3.ZERO, Vector3(0.07, 0.045, 0.014))
	elif is_grab:
		pass # cm 骨架缩放下旗贴不可见, 势力靠脚环; 不加盒子配件
	elif is_rocket:
		# 势力小旗贴按 team/faction (不按 body_type, 换模型不变色):
		# 蓝=军团 红=蛮族 城镇中立无贴
		var fac := Color(0.15, 0.45, 1.0) if faction == "legion" \
			else (Color(0.9, 0.16, 0.10) if faction == "barbarian" else Color.TRANSPARENT)
		if fac.a > 0.0:
			var fm := StandardMaterial3D.new()
			fm.albedo_color = fac
			fm.emission_enabled = true
			fm.emission = fac
			fm.emission_energy_multiplier = 0.7
			mk.call(chest_att, box, fm, Vector3(0.17, 0.16, 0.145), Vector3.ZERO, Vector3(0.10, 0.07, 0.016))
	elif role == "player" and body_type in ["v3male", "v4male"]:
		pass # 样板露脸发, 不加天线/额条/不对称肩盒
	elif role == "player":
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
		mk.call(chest_att, cyl, dark, Vector3(0, 0.16, -0.24), Vector3(0, 0, PI / 2.0), Vector3(0.10, 0.32, 0.10))

	# 发型在独立 GLB 内 (Hair 部件), 不再程序化盒子拼发


## lowfix1 基础外观修正 (Hao 保留 V3 低模, 仅覆盖件+姿态微调):
## 衣领/围巾遮颈缝, 斜面护肩压肩尖耸, 袖口遮腕缝, 腰封+垂片遮胯缝,
## 靴口遮靴筒缝, 眉骨补五官层次。全部 BoneAttachment 低面数共享材质,
## 不改骨骼枢轴/蒙皮/动画/48 招判定。
func _add_lowfix_covers() -> void:
	var leather := pbr_mat(role, "leather", Color(0.42, 0.36, 0.30), 0.0)
	var cloth_dark := detail_mat("wrap")
	var strap := detail_mat("strap")
	var steel := detail_mat("steel")
	var hair_dark := StandardMaterial3D.new()
	hair_dark.albedo_color = Color(0.10, 0.085, 0.07)
	hair_dark.roughness = 0.9
	var sph := SphereMesh.new(); sph.radius = 0.5; sph.height = 1.0
	sph.radial_segments = 14; sph.rings = 8
	var cyl := CylinderMesh.new(); cyl.top_radius = 0.5; cyl.bottom_radius = 0.5
	cyl.height = 1.0; cyl.radial_segments = 16
	var collar_cyl := CylinderMesh.new()
	collar_cyl.top_radius = 0.42; collar_cyl.bottom_radius = 0.5
	collar_cyl.height = 1.0; collar_cyl.radial_segments = 16
	var torus := TorusMesh.new(); torus.inner_radius = 0.058; torus.outer_radius = 0.088
	torus.rings = 18; torus.ring_segments = 8
	var box := BoxMesh.new(); box.size = Vector3.ONE
	var att := func(key: String) -> BoneAttachment3D:
		var a := BoneAttachment3D.new()
		a.bone_name = bone_map[key]
		sk.add_child(a)
		return a
	var mk := func(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3,
			rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh; mi.material_override = mat
		mi.position = pos; mi.rotation = rot; mi.scale = scl
		parent.add_child(mi)
		return mi
	# 颈: 立领 + 围巾圈遮头/胸接缝
	var chest_a: BoneAttachment3D = att.call("chest")
	mk.call(chest_a, collar_cyl, cloth_dark, Vector3(0, 0.20, 0.004),
		Vector3(0.05, 0, 0), Vector3(0.185, 0.072, 0.165))
	mk.call(chest_a, torus, strap, Vector3(0, 0.175, 0.004),
		Vector3(0.05, 0, 0), Vector3(1.0, 0.55, 0.92))
	# 霓虹机械横条眼罩: 深色罩体+势力色发光横条+侧绑带
	var head_a: BoneAttachment3D = att.call("head")
	var visor_mat := StandardMaterial3D.new()
	visor_mat.albedo_color = Color(0.08, 0.09, 0.10)
	visor_mat.roughness = 0.45; visor_mat.metallic = 0.55
	var neon := StandardMaterial3D.new()
	var neon_col := Color(0.15, 0.85, 0.95) if faction == "legion" else (Color(0.95, 0.22, 0.14) if faction == "barbarian" else Color(0.98, 0.66, 0.16))
	neon.albedo_color = neon_col
	neon.emission_enabled = true; neon.emission = neon_col
	neon.emission_energy_multiplier = 2.2
	mk.call(head_a, box, visor_mat, Vector3(0, 0.090, 0.118),
		Vector3(-0.06, 0, 0), Vector3(0.132, 0.032, 0.026))
	mk.call(head_a, box, neon, Vector3(0, 0.090, 0.133),
		Vector3(-0.06, 0, 0), Vector3(0.116, 0.009, 0.006))
	for vside in [-1.0, 1.0]:
		mk.call(head_a, box, visor_mat, Vector3(vside * 0.072, 0.092, 0.055),
			Vector3(0, vside * 0.5, 0), Vector3(0.02, 0.02, 0.11))
	for side in [-1.0, 1.0]:
		var sfx := "l" if side < 0.0 else "r"
		# 护肩: 斜面圆顶压住肩尖, 外缘下垂随上臂走
		var arm_a: BoneAttachment3D = att.call(sfx + "arm")
		mk.call(arm_a, sph, cloth_dark, Vector3(side * 0.038, 0.012, 0),
			Vector3(0, 0, -side * 0.38), Vector3(0.23, 0.12, 0.20))
		mk.call(arm_a, cyl, cloth_dark, Vector3(side * 0.018, -0.075, 0),
			Vector3(0, 0, side * 0.13), Vector3(0.165, 0.17, 0.165))
		# 肘垫遮肘关节黑缝 + 袖口遮腕缝
		var fore_a: BoneAttachment3D = att.call(sfx + "fore")
		mk.call(fore_a, sph, leather, Vector3(0, 0.005, -0.038),
			Vector3(0.2, 0, 0), Vector3(0.095, 0.11, 0.06))
		mk.call(fore_a, cyl, strap, Vector3(side * 0.024, -0.222, 0),
			Vector3(0, 0, side * 0.11), Vector3(0.112, 0.10, 0.112))
		# 膝垫 + 靴口遮靴筒缝
		var shin_a: BoneAttachment3D = att.call(sfx + "leg")
		mk.call(shin_a, sph, leather, Vector3(0, -0.055, 0.052),
			Vector3(0.15, 0, 0), Vector3(0.115, 0.14, 0.065))
		mk.call(shin_a, cyl, strap, Vector3(0, -0.335, 0.002),
			Vector3.ZERO, Vector3(0.135, 0.095, 0.135))
	# 胯: 腰封 + 前后侧垂片遮髋缝
	var hips_a: BoneAttachment3D = att.call("hips")
	mk.call(hips_a, cyl, cloth_dark, Vector3(0, 0.085, 0.008),
		Vector3.ZERO, Vector3(0.355, 0.19, 0.255))
	mk.call(hips_a, cyl, strap, Vector3(0, 0.112, 0.008),
		Vector3.ZERO, Vector3(0.335, 0.072, 0.235))
	mk.call(hips_a, box, steel, Vector3(0, 0.112, 0.126),
		Vector3.ZERO, Vector3(0.072, 0.050, 0.018))
	mk.call(hips_a, box, cloth_dark, Vector3(0, 0.005, 0.108),
		Vector3(0.13, 0, 0), Vector3(0.22, 0.20, 0.016))
	mk.call(hips_a, box, cloth_dark, Vector3(0, 0.005, -0.108),
		Vector3(-0.13, 0, 0), Vector3(0.22, 0.20, 0.016))
	for side in [-1.0, 1.0]:
		mk.call(hips_a, box, cloth_dark, Vector3(side * 0.156, 0.0, 0),
			Vector3(0, 0, -side * 0.07), Vector3(0.016, 0.19, 0.18))

## P2 模块化装备套装更换 (非换色: 部件显隐+材质类别+肩甲体积):
## 0 标准甲 (盔+胸甲+肩甲+臂甲+胫甲+靴) / 1 轻装 (去盔露发型、
## 去肩甲胸甲、布衣+皮靴) / 2 重甲 (全甲+钢材质+肩甲放大)。
## 部件为各体型独立建模贴合 (非 morph), UV/atlas PBR 不变。
func set_equipment(set_id: int) -> void:
	equip_set = clampi(set_id, 0, 2)
	if is_rocket:
		return # 现成模型整套装备, 不做旧部件显隐/材质覆盖
	if body_type == "v3male":
		# V3 六部件: 穿衣状态 Skin masked 隐藏(防气球/穿模), 其余常显
		for pn in ["Skin body", "Garment suit", "Boots", "Hair", "Eyes"]:
			if part_nodes.has(pn):
				(part_nodes[pn] as MeshInstance3D).visible = true
		garment_equipped = true
		_update_body_mask()
		return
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
	if part_nodes.has("Hair"):
		# 女长发标准甲盔外可见 (辨识度), 轻装全露, 重甲藏盔内;
		# v3male 本轮无盔, 短发常显防露头皮
		(part_nodes["Hair"] as MeshInstance3D).visible = \
			body_type == "v3male" or equip_set == 1 \
			or (equip_set == 0 and body_type == "female")
	_update_body_mask()
	match equip_set:
		0:
			show.call(helm + chest + shoulder + limbs, true)
		1:
			show.call(helm + chest + shoulder, false)
			show.call(limbs, true)
		2:
			show.call(helm + chest + shoulder + limbs, true)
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

## clothingfix1 装备驱动 body masking: 遮罩面组只在对应衣物实际
## 装备(可见)时隐藏; 脱下衣物立即恢复完整人体, 不误删露肤/袖口。
## --show-masked-body 仅作分层诊断强制显示, 不是装备状态本身。
var garment_equipped := true
func set_garment_equipped(on: bool) -> void:
	garment_equipped = on
	for part_name in ["Garment suit", "Boots"]:
		if part_nodes.has(part_name):
			(part_nodes[part_name] as MeshInstance3D).visible = on
	_update_body_mask()
func _update_body_mask() -> void:
	if not part_nodes.has("Skin masked"):
		return
	var suit_on: bool = garment_equipped and part_nodes.has("Garment suit") \
		and (part_nodes["Garment suit"] as MeshInstance3D).visible
	(part_nodes["Skin masked"] as MeshInstance3D).visible = \
		not suit_on or "--show-masked-body" in OS.get_cmdline_user_args()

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

## 三层分离 (P0): L1 骨骼基础姿态 = 本层 dirs 段方向 + 头/手/脚终端基;
## L2 握持 = 武器挂 pron 节点 (main.gd) + 本层手指 _apply_fingers,
## 只读 draw_k/weapon/flourish, 不写骨骼基础姿态; L3 战斗动画 =
## main.gd _pose 权威关节链 (idle<move<combat<攻防/受击/格挡, 出招
## 覆盖 idle), 本层只重定向不反写。合成顺序固定: _pose(L3/L2 挂点)
## -> update_from_fighter(L1 IK+终端基) -> _apply_fingers(L2)
## -> _update_weapon_carry(拔收插值)。死亡倒地只转 visual_root,
## 本层以 visual_root 为角色空间基准, 倒地不二次折叠骨骼。
func _basis_root(f: Node3D) -> Basis:
	var vr: Node3D = f.get("visual_root")
	return (vr if vr else f).global_transform.basis

func _dir(f: Node3D, a: Node3D, b: Node3D) -> Vector3:
	# 世界方向 -> visual_root 局部 (角色空间 x右 y上 z前), 与骨骼空间一致
	var d: Vector3 = b.global_position - a.global_position
	if d.length() < 0.001:
		return Vector3.UP
	return (_basis_root(f).inverse() * d).normalized()

func _fwd(f: Node3D, n: Node3D) -> Vector3:
	return (_basis_root(f).inverse() * n.global_transform.basis.z).normalized()


## 父骨全局基: 父骨未被直接驱动时 (Rocketbox 的 Clavicle/Neck/Spine1
## 等中间骨), 沿 rest 相对变换从最近已驱动祖先推导, 而非误用 rest 全局。
func _parent_global(i: int, desired: Dictionary) -> Basis:
	var p := sk.get_bone_parent(i)
	if p < 0:
		return Basis.IDENTITY
	if desired.has(p):
		return desired[p]
	var a := p
	while a >= 0 and not desired.has(a):
		a = sk.get_bone_parent(a)
	if a < 0:
		return _rest_global(p)
	return desired[a] * (_rest_global(a).inverse() * _rest_global(p))

func _set_dir(key: String, dir_skel: Vector3, desired: Dictionary) -> void:
	var i: int = idx[key]
	var parent_global: Basis = _parent_global(i, desired)
	var rest_dir: Vector3 = (rest_global[i] * seg_local[key]).normalized()
	var dg: Basis = Basis(Quaternion(rest_dir, dir_skel.normalized())) * rest_global[i]
	desired[i] = dg
	sk.set_bone_pose_rotation(i, (parent_global.inverse() * dg).get_rotation_quaternion())

## 终端骨骼完整基变换: desired_global 直接给定 (角色/骨骼空间)
func _set_basis(key: String, dg: Basis, desired: Dictionary) -> void:
	var i: int = idx[key]
	var parent_global: Basis = _parent_global(i, desired)
	desired[i] = dg
	sk.set_bone_pose_rotation(i, (parent_global.inverse() * dg).get_rotation_quaternion())

func _auth_basis(f: Node3D, n: Node3D) -> Basis:
	# 权威节点基 -> Fighter 角色空间 (x右 y上 z前), 与骨骼空间一致
	return (_basis_root(f).inverse() * n.global_transform.basis).orthonormalized()

## 坐标空间 (body1 根修): 骨骼姿态/骨全局原点都在骨骼空间, 权威目标
## 在世界/fighter 空间。旧版 f.to_local() 目标直喂 _ik, 再叠非均匀
## inst.scale (女 0.97/0.965 强壮 1.03/1.015), 腕脚贴合随体型系统性
## 偏移、脚底接地漂移。现统一: 世界点 -> 骨骼空间再解 IK; 方向同理
## 经相对基变换; inst 不缩放, 体型差异全在独立模型内。
func _to_skel_pos(world: Vector3) -> Vector3:
	return sk.global_transform.affine_inverse() * world

func _rel_basis(f: Node3D) -> Basis:
	# fighter 空间 -> 骨骼空间的相对旋转 (无缩放时为单位阵附近)
	return (_basis_root(f).inverse() * sk.global_transform.basis).orthonormalized()

## 双骨 IK: 根骨/中骨方向解到目标点 (手掌/脚踝), 极向量取当前中关节位置保弯曲面
## target 必须已是骨骼空间坐标
func _ik(root_key: String, mid_key: String, target: Vector3, desired: Dictionary) -> void:
	var root_pos: Vector3 = sk.get_bone_global_pose(idx[root_key]).origin
	var mid_pos: Vector3 = sk.get_bone_global_pose(idx[mid_key]).origin
	var l1: float = sk.get_bone_rest(idx[mid_key]).origin.length()
	var end_key: String = CHILD[mid_key]
	var l2: float = sk.get_bone_rest(idx[end_key]).origin.length()
	if body_type == "v3male":
		# lowfix1 骨姿态缩放后段长以实际全局骨距为准 (rest 长会系统性
		# 贴合偏差); 段长刚体恒定, 当前姿态量测即真值。
		l1 = root_pos.distance_to(mid_pos)
		l2 = mid_pos.distance_to(sk.get_bone_global_pose(idx[end_key]).origin)
	if is_grab and root_key in ["larm", "rarm"]:
		var arm_scale := 1.22 if body_type == "grab_rogue" else 1.16
		l1 *= arm_scale
		l2 *= arm_scale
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
		"lhand": -(_basis_root(f).inverse() * f.hand_l.global_transform.basis.y).normalized(),
		"rarm": _dir(f, f.arm_r, f.fore_r),
		"rfore": _dir(f, f.fore_r, f.hand_r),
		"rhand": -(_basis_root(f).inverse() * f.hand_r.global_transform.basis.y).normalized(),
		"lup": _dir(f, f.leg_l, f.shin_l),
		"lleg": _dir(f, f.shin_l, f.foot_l),
		"lfoot": _fwd(f, f.foot_l),
		"rup": _dir(f, f.leg_r, f.shin_r),
		"rleg": _dir(f, f.shin_r, f.foot_r),
		"rfoot": _fwd(f, f.foot_r),
	}
	# lowfix1 自然站姿微调 (仅视觉): 脱战时躯干少前探, 双臂外展
	# 离开大腿并略前移, 肩线微降带不对称; 拔刀后衰减为零不碰握持。
	var idle_k := 0.0
	if body_type == "v3male":
		idle_k = (1.0 - clampf(float(f.get("draw_k")), 0.0, 1.0)) \
			* (1.0 if str(f.get("state")) in ["idle", "move"] else 0.25)
		if idle_k > 0.01:
			var lean := Basis(Vector3.RIGHT, -0.045 * idle_k)
			dirs["spine"] = (lean * (dirs["spine"] as Vector3)).normalized()
			dirs["chest"] = (lean * (dirs["chest"] as Vector3)).normalized()
	var desired := {} # bone idx -> 期望全局 Basis (骨骼空间)
	for k in order:
		var i: int = idx[k]
		if i < 0:
			continue
		var parent_global: Basis = _parent_global(i, desired)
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
	if body_type == "v3male":
		# lowfix1 比例: 收肩宽/袖筒/髋宽 (骨姿态缩放, IK 贴合补偿,
		# 不改 rest 枢轴); 呼吸叠加其上。头略放大补五官可读性。
		sk.set_bone_pose_scale(idx["chest"], Vector3(0.94 + 0.016 * br, 0.985, 0.97 + 0.024 * br))
		sk.set_bone_pose_scale(idx["spine"], Vector3(0.96 + 0.008 * br, 1.0, 0.98 + 0.012 * br))
		sk.set_bone_pose_scale(idx["hips"], Vector3(0.96, 1.0, 0.97))
		sk.set_bone_pose_scale(idx["head"], Vector3(1.03, 1.01, 1.03))
		for ak2 in ["larm", "rarm"]:
			sk.set_bone_pose_scale(idx[ak2], Vector3(0.90, 1.05, 0.90)) # Y 补偿胸缩放缩短的水平臂展, 保腕贴合
		for fk2 in ["lfore", "rfore"]:
			sk.set_bone_pose_scale(idx[fk2], Vector3(0.93, 1.05, 0.93))
		for lk2 in ["lup", "rup"]:
			sk.set_bone_pose_scale(idx[lk2], Vector3(0.95, 1.02, 0.95))
		for sk2 in ["lleg", "rleg"]:
			sk.set_bone_pose_scale(idx[sk2], Vector3(0.96, 1.02, 0.96))
		for hk2 in ["lhand", "rhand"]:
			sk.set_bone_pose_scale(idx[hk2], Vector3(0.95, 0.97, 0.95))
	else:
		sk.set_bone_pose_scale(idx["chest"], Vector3(1.0 + 0.018 * br, 1.0, 1.0 + 0.026 * br))
		sk.set_bone_pose_scale(idx["spine"], Vector3(1.0 + 0.008 * br, 1.0, 1.0 + 0.012 * br))
	# 髋高/重心偏移跟随权威 hy/hipsz/hipfz
	var off: Vector3 = f.hips.position - Vector3(0, 0.96, 0)
	# 独立模型肩高 1.46 vs 权威臂原点 1.52: 髋抬 2cm 对齐肩线, 腿 IK 贴脚补偿
	# 不再髋抬: 抬升使髋-踝距超腿长和 (.84) 致脚 IK 钳制差 3cm
	# Rocketbox 腿长 .794 < 权威 .84: 髋降 2cm 使鞋底接地/踝 IK 贴合
	var hips_drop := Vector3(0, -0.02, 0) if (is_rocket and not is_grab) else Vector3.ZERO
	var unit: float = maxf(sk.global_transform.basis.get_scale().y, 0.0001) # grab cm 骨架 0.01
	sk.set_bone_pose_position(idx["hips"], hips_rest_pos + (hips_drop + _rel_basis(f).inverse() * off) / unit)
	# 终端骨骼完整基 (Issue #3): 头/手/脚不再用单方向最短弧对齐。
	# 头: 权威 head 基 (含躯干前倾+头回正/搏斗低头) * rest_global(head)
	_set_basis("head", Basis(Vector3.RIGHT, -0.055 * idle_k) * _auth_basis(f, f.head) * rest_global[idx["head"]], desired) # lowfix1 脱战抬头平视
	head_fwd_local = (desired[idx["head"]] as Basis).z.normalized()
	head_up_local = (desired[idx["head"]] as Basis).y.normalized()
	# 双骨 IK 贴合: 手骨原点=腕, 目标=权威 pron 原点 (腕), 掌心再由
	# 完整手基落到握把; 旧版拿腕骨原点去贴掌心目标, 天然差一掌长
	# (Issue #5 极端偏差 0.396m 的一部分)。两轮迭代: 第二轮以更新后
	# 肘/膝为极向量, 收紧极端招式 (双匕交叉等) 贴合。
	if is_grab:
		# Grab3D 臂长 ~49cm < 权威链; 臂段沿骨 Y 拉长补偿
		# (兜帽 22% / 义体 16%), 必须在 IK 前施加且 _ik 长度
		# 同步缩放, 否则腕落点被拉长二次偏移够不到握把。
		var arm_scale2 := 1.22 if body_type == "grab_rogue" else 1.16
		for ak in ["larm", "lfore", "rarm", "rfore"]:
			sk.set_bone_pose_scale(idx[ak], Vector3(1.0, arm_scale2, 1.0))
	for _pass in 2:
		var arm_off := Vector3.ZERO
		if idle_k > 0.01:
			var rb := _basis_root(f)
			arm_off = (rb.x.normalized() * 0.042 + rb.z.normalized() * 0.028) * idle_k
		_ik("rarm", "rfore", _to_skel_pos(_grip_ik_target(f, false) + arm_off + Vector3(0, -0.014, 0) * idle_k), desired)
		_ik("larm", "lfore", _to_skel_pos(_grip_ik_target(f, true) - arm_off + Vector3(0, -0.005, 0) * idle_k), desired)
		_ik("rup", "rleg", _to_skel_pos(f.foot_r.global_position), desired)
		_ik("lup", "lleg", _to_skel_pos(f.foot_l.global_position), desired)
	var hand_calib_r: Basis = GRAB_HAND_CALIB if is_grab else (ROCKET_HAND_CALIB if is_rocket else rest_global[idx["rhand"]])
	var hand_calib_l: Basis = GRAB_HAND_CALIB if is_grab else (ROCKET_HAND_CALIB if is_rocket else rest_global[idx["lhand"]])
	_set_basis("rhand", _auth_basis(f, f.pron_r) * hand_calib_r, desired)
	_set_basis("lhand", _auth_basis(f, f.pron_l) * hand_calib_l, desired)
	if body_type == "v3male":
		# lowfix1 武器手柄与手粘连: IK 臂长极限够不到 pron 时, 手骨
		# 沿误差向量微移贴柄 (钳 5cm, 袖口遮腕缝); 脱战回 rest 不漂移。
		var drawn_k := clampf(float(f.get("draw_k")), 0.0, 1.0)
		for hk3 in ["rhand", "lhand"]:
			var hi: int = idx[hk3]
			var pron3: Node3D = f.pron_r if hk3 == "rhand" else f.pron_l
			var wrist3: Vector3 = sk.global_transform * sk.get_bone_global_pose(hi).origin
			var err3: Vector3 = (pron3.global_position - wrist3) * drawn_k
			if err3.length() > 0.07:
				err3 = err3.normalized() * 0.07
			var parent_b: Basis = desired[idx["rfore" if hk3 == "rhand" else "lfore"]]
			var err_skel: Vector3 = sk.global_transform.basis.inverse() * err3
			sk.set_bone_pose_position(hi, sk.get_bone_rest(hi).origin + parent_b.inverse() * err_skel)
	_set_basis("rfoot", _auth_basis(f, f.foot_r) * rest_global[idx["rfoot"]], desired)
	_set_basis("lfoot", _auth_basis(f, f.foot_l) * rest_global[idx["lfoot"]], desired)
	_apply_fingers(f)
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

## grab 握点校准 (视觉层): 兜帽/义体手骨局部 +Y=指尖方向,
## 掌根-指根握柄中心约腕下 0.105m (GLB 手部顶点 centroid
## 腕下约 0.13m 含指尖, 握柄不应落在指尖), 权威掌心仅
## 腕下 0.075m。持械时整臂 IK 目标沿 pron +Y 后移 0.030m
## (+Z 0.018m 对齐掌面), 使柄轴落在掌根/指根且腕骨不脱离
## 前臂; 不平移手骨、不改武器挂点/判定/48 招。非持械手
## 与收刀状态不偏移, draw_k 平滑过渡防跳变。
func _grip_ik_target(f: Node3D, left: bool) -> Vector3:
	var pron: Node3D = f.pron_l if left else f.pron_r
	if not blend_mesh:
		return pron.global_position
	var w: int = int(f.get("weapon"))
	var holding: bool = not left or w in [0, 1, 3, 4, 5]
	if not holding:
		return pron.global_position
	var drawn: float = clampf(float(f.get("draw_k")), 0.0, 1.0)
	var k := clampf((drawn - 0.15) / 0.70, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	return pron.global_position + pron.global_transform.basis * Vector3(0, 0.030, 0.018) * k

## Issue #10 手指握姿: 放松半屈 / 单手握剑 / 双手握柄 / 盾握持。
## 握紧度由 draw_k 与武器类型决定并平滑 (拔刀收刀过渡), 指节骨
## 局部旋转卷向掌心; 柄穿握拳内部, 指尖扣回不露掌皮外。
func _apply_fingers(f: Node3D) -> void:
	var drawn: float = clampf(float(f.get("draw_k")), 0.0, 1.0)
	var w: int = int(f.get("weapon"))
	var target_r := lerpf(0.30, 1.0, drawn) # lowfix1 放松半屈自然张合 # 右手持械握紧, 脱战放松
	var target_l := 0.30
	if drawn > 0.03:
		if w == 4 or w == 3:
			target_l = lerpf(0.30, 1.0, drawn) # 左匕 / 持盾
		elif w == 0 or w == 1 or w == 5:
			target_l = lerpf(0.30, 0.96, drawn) # 双手握柄/杆
		else:
			target_l = lerpf(0.30, 0.28, drawn) # 单手剑护胸手手指放松微屈不握拳
	# 匕首转刀: 转刀手手指松开拨动 (fu 0.10-0.55 松到 0.32) 再重握,
	# 与 main.gd 腕部带动同一曲线; 另一手保持握紧
	if w == 4 and float(f.get("flourish_t")) >= 0.0 and drawn > 0.9:
		var fu := clampf(1.0 - float(f.get("flourish_t")) / 0.68, 0.0, 1.0)
		var release := sin(clampf((fu - 0.08) / 0.72, 0.0, 1.0) * PI)
		if int(f.get("kamae")) == 3:
			target_l = lerpf(target_l, 0.30, release)
		else:
			target_r = lerpf(target_r, 0.30, release)
	grip_cur = grip_cur.lerp(Vector2(target_l, target_r), 0.45)
	# grab2 形态键驱动 (仅主角义体佣兵有): grip_cur.x=游戏左手
	# =解剖右裸手->Grip_R, grip_cur.y=游戏右手持械=解剖左义体
	# ->Grip_L。映射按说明: 收刀放松 0.18, 单手剑护胸手 ~0.17,
	# 双手握柄 ~0.96, 持械手 1.0 (0.7~1 区间, 不全局永久握拳);
	# 拔/收刀由 draw_k 目标 + grip_cur 平滑过渡, 转刀松指同步。
	if blend_mesh and grip_blend_idx.size() == 2:
		var bl := func(g: float) -> float:
			# #10: 形态键只用 0..1, 禁外推变形; 放松 0.12,
			# 持械 1.0 (单手剑护胸手约 0.17), 柄靠 IK 握点对齐
			return clampf(0.12 + 0.88 * pow(clampf((g - 0.22) / 0.78, 0.0, 1.0), 1.15), 0.0, 1.0)
		blend_mesh.set_blend_shape_value(grip_blend_idx["Grip_L"], bl.call(grip_cur.y))
		blend_mesh.set_blend_shape_value(grip_blend_idx["Grip_R"], bl.call(grip_cur.x))
	# 逐武器指节弯曲: 匕首细柄卷紧, 长矛粗杆略松, 单手剑食指伸直贴护手
	# (击剑捏握), 剑盾左手握盾把横杆卷紧, 双手剑/太刀中卷
	var curl_scale: float = {0: 1.0, 1: 0.97, 2: 0.94, 3: 0.94, 4: 1.10,
		5: 0.86}[w]
	for si in 2:
		var side := "-1" if si == 0 else "1"
		var sgn := -1.0 if si == 0 else 1.0
		var g: float = grip_cur[si]
		var cs := curl_scale
		if w == 3 and si == 0:
			cs = 1.04 # 持盾手
		var curls := [lerpf(0.20, 1.02 * cs, g), lerpf(0.26, 1.18 * cs, g),
			lerpf(0.16, 0.72 * cs, g)]
		for fname in ["index", "middle", "ring", "pinky"]:
			var stagger := 0.06 if fname == "pinky" else (0.03 if fname == "ring" else 0.0)
			var fscale := 1.0
			if w == 2 and si == 1 and fname == "index":
				fscale = 0.52 # 食指沿护手伸直 (捏握导向)
			elif w == 2 and si == 1 and fname == "middle":
				fscale = 0.82
			for i in [1, 2, 3]:
				var bi: int = finger_idx.get(fname + str(i) + side, -1)
				if bi >= 0:
					if is_rocket:
						# 逐关节 rest flex_axis 正角卷向掌心 (Issue #10)
						sk.set_bone_pose_rotation(bi,
							rest_local[bi].get_rotation_quaternion() *
							Quaternion(finger_axis.get(bi, Vector3.BACK),
								curls[i - 1] * fscale + stagger))
					else:
						sk.set_bone_pose_rotation(bi,
							rest_local[bi].get_rotation_quaternion() *
							Quaternion(Vector3.BACK,
								-sgn * (curls[i - 1] * fscale + stagger)))
		# 拇指对掌收合: 握紧时压向食指/中指背, 放松时自然垂
		var t1: int = finger_idx.get("thumb1" + side, -1)
		var t2: int = finger_idx.get("thumb2" + side, -1)
		if t1 >= 0:
			if is_rocket:
				sk.set_bone_pose_rotation(t1,
					rest_local[t1].get_rotation_quaternion() *
					Quaternion(finger_axis.get(t1, Vector3.BACK), lerpf(0.10, 0.50, g)))
			else:
				sk.set_bone_pose_rotation(t1, Quaternion(Vector3.BACK, sgn * lerpf(0.20, 0.52, g))
					* Quaternion(Vector3.RIGHT, lerpf(-0.12, -0.46, g)))
		if t2 >= 0:
			if is_rocket:
				sk.set_bone_pose_rotation(t2,
					rest_local[t2].get_rotation_quaternion() *
					Quaternion(finger_axis.get(t2, Vector3.BACK), lerpf(0.08, 0.42, g)))
			else:
				sk.set_bone_pose_rotation(t2, Quaternion(Vector3.BACK, sgn * lerpf(0.14, 0.44, g)))

## 逐体型 IK 贴合审计: [腕误差, 脚踝误差, 鞋底世界y] (米)
func ik_errors(f: Node3D) -> Vector3:
	var wr: Vector3 = sk.global_transform * sk.get_bone_global_pose(idx["rhand"]).origin
	var wl: Vector3 = sk.global_transform * sk.get_bone_global_pose(idx["lhand"]).origin
	var fr: Vector3 = sk.global_transform * sk.get_bone_global_pose(idx["rfoot"]).origin
	var fl: Vector3 = sk.global_transform * sk.get_bone_global_pose(idx["lfoot"]).origin
	return Vector3(
		maxf(wr.distance_to(f.pron_r.global_position), wl.distance_to(f.pron_l.global_position)),
		maxf(fr.distance_to(f.foot_r.global_position), fl.distance_to(f.foot_l.global_position)),
		minf(fr.y, fl.y) - 0.075)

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
