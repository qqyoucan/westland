extends Node3D
# 视觉适配层 (Issues #1/#2, 2026-12-20)
# 唯一权威时钟 = main.gd 战斗状态: 本层逐帧读取旧 Fighter 关节世界位置
# (hips/torso/head/臂/腿节点, 由 _pose 按 attack_t/act_dur、react、guard、
# kamae、步伐 IK 驱动), 把每段骨骼方向重定向到 WastelandWarrior_uv.glb
# 的 Skeleton3D。动画不反向决定伤害/位移/命中/AI; 48 招全部走同一条
# 权威姿态链, 不逐招硬编码时长, 不把未迁移招式偷偷映射成同一砍击。
# 旧程序化身体网格隐藏 (关节节点保留作隐藏驱动代理, 可 --legacy-visual
# 回退); 六武器/盾/收纳挂载仍用旧网格与旧轨迹, 判定与拖尾不变。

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
const EQUIP_TEX := {
	"player": {"chest": "fac_legion_chest_op.webp", "helm": "fac_legion_helm_op.webp", "mask": "enemy_mask_op.webp"},
	"npc": {"chest": "fac_guild_chest_op.webp", "helm": "fac_guild_chest_op.webp", "mask": "enemy_mask_op.webp"},
	"enemy": {"chest": "enemy_chest_op.webp", "helm": "enemy_mask_op.webp", "mask": "enemy_mask_op.webp"},
}

static var _mat_cache := {} # role|mesh_name -> Material (全角色共享, 不逐人复制)
static var _tex_cache := {}

var sk: Skeleton3D
var idx := {}
var rest_local := {}
var rest_global := {}
var seg_local := {}
var order: Array = [] # 按骨骼层级深度排序的 key
var hips_rest_pos := Vector3.ZERO
var role := "player"
# 审计: 实际被权威时钟驱动过的招式 / 手脚贴合误差
var acts_seen := {}
var last_act := ""
var last_progress := -1.0
var hand_err_max := 0.0
var hand_err_sum := 0.0
var hand_err_n := 0
var foot_err_max := 0.0

static func _tex(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		_tex_cache[path] = load(path)
	return _tex_cache[path]

func _equip_material(mesh_name: String, tint: Color, cloth_tint: Color) -> Material:
	var key := role + "|" + mesh_name
	if _mat_cache.has(key):
		return _mat_cache[key]
	var set_tex: Dictionary = EQUIP_TEX[role]
	var path := ""
	var rough := 0.58
	var metal := 0.42
	var is_cloth := mesh_name.begins_with("Continuous") or mesh_name.begins_with("Boot") \
		or mesh_name.begins_with("Utility belt")
	if mesh_name.begins_with("Chest plate") or mesh_name.begins_with("Abdominal") \
			or mesh_name.begins_with("Shoulder shell") \
			or mesh_name.begins_with("Shin guard") or mesh_name.begins_with("Thigh armor"):
		path = set_tex.chest
	elif mesh_name.begins_with("Forearm vambrace"):
		path = "armguard_op.webp"
	elif mesh_name.begins_with("Fitted helmet"):
		path = set_tex.helm
	elif mesh_name.begins_with("Angular mask"):
		path = set_tex.mask
		rough = 0.8
		metal = 0.05
	elif mesh_name.begins_with("Hip pouch"):
		path = "coat_op.webp"
		rough = 0.85
		metal = 0.0
	elif is_cloth:
		path = "cloth.jpg"
		rough = 0.88
		metal = 0.0
	var m: Material = null
	if path != "":
		var sm := StandardMaterial3D.new()
		sm.albedo_texture = _tex("res://assets/tex/" + path)
		sm.albedo_color = cloth_tint if is_cloth else tint
		sm.roughness = rough
		sm.metallic = metal
		m = sm
	_mat_cache[key] = m
	return m

## f: main.gd Fighter (旧关节代理); role_name: player/npc/enemy
func setup(f: Node3D, role_name: String) -> void:
	role = role_name
	var inst: Node3D = load("res://assets/models/WastelandWarrior_uv.glb").instantiate()
	add_child(inst)
	sk = inst.find_child("Skeleton3D", true, false)
	var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
	if ap:
		ap.active = false # 姿态全由权威时钟驱动, 导入片段不参与正式玩法
		ap.queue_free()
	var tint := Color(0.72, 0.76, 0.84)
	var cloth_tint := Color(0.42, 0.46, 0.55)
	if role == "npc":
		tint = Color(0.78, 0.66, 0.5)
		cloth_tint = Color(0.5, 0.42, 0.32)
	elif role == "enemy":
		tint = Color(0.82, 0.62, 0.58)
		cloth_tint = Color(0.4, 0.3, 0.28)
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m2 := mi as MeshInstance3D
		var em := _equip_material(m2.name, tint, cloth_tint)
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
	_hide_legacy_body(f)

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
	# 髋高/重心偏移跟随权威 hy/hipsz/hipfz
	var off: Vector3 = f.hips.position - Vector3(0, 0.96, 0)
	sk.set_bone_pose_position(idx["hips"], hips_rest_pos + off)
	# 双骨 IK 贴合: 手到旧掌心 (武器握把), 脚到旧脚踝 (落脚点钉地)
	_ik("rarm", "rfore", f.to_local(f.pron_r.global_transform * Vector3(0, -0.075, 0.012)), desired)
	_ik("larm", "lfore", f.to_local(f.pron_l.global_transform * Vector3(0, -0.075, 0.012)), desired)
	_ik("rup", "rleg", f.to_local(f.foot_r.global_position), desired)
	_ik("lup", "lleg", f.to_local(f.foot_l.global_position), desired)
	_set_dir("rhand", dirs["rhand"], desired)
	_set_dir("lhand", dirs["lhand"], desired)
	_set_dir("rfoot", dirs["rfoot"], desired)
	_set_dir("lfoot", dirs["lfoot"], desired)
	# 审计记录 (不影响玩法)
	if f.attack_t >= 0.0 and f.act_kind != "":
		acts_seen[f.act_kind] = int(acts_seen.get(f.act_kind, 0)) + 1
		last_act = f.act_kind
		last_progress = clampf(f.attack_t / maxf(f.act_dur, 0.01), 0.0, 1.0)
		var palm: Vector3 = f.pron_r.global_transform * Vector3(0, -0.075, 0.012)
		var hand_world: Vector3 = sk.global_transform * sk.get_bone_global_pose(idx["rhand"]).origin
		var err := palm.distance_to(hand_world)
		hand_err_max = maxf(hand_err_max, err)
		hand_err_sum += err
		hand_err_n += 1
	var foot_world: Vector3 = sk.global_transform * sk.get_bone_global_pose(idx["lfoot"]).origin
	foot_err_max = maxf(foot_err_max, foot_world.distance_to(f.foot_l.global_position))

func audit_line() -> String:
	return "acts_driven=%d %s hand_err_avg=%.3f hand_err_max=%.3f foot_err_max=%.3f" % [
		acts_seen.size(), str(acts_seen.keys()),
		hand_err_sum / maxf(hand_err_n, 1), hand_err_max, foot_err_max]
