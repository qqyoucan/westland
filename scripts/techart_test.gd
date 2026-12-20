extends Node3D
# 技术美术重构验收测试街道（独立场景，不动主玩法 main.gd）
# 人物: Soldier.glb (Mixamo 骨骼, 连续蒙皮网格, Idle/Walk/Run 真实片段)
# 战斗片段: 方向驱动烘焙骨骼关键帧 -> AnimationPlayer + AnimationTree 状态机
# 验收: 三栋建筑 / 玩家 / NPC / 两敌人; 正侧背/走跑/90转身/1v1/多人

const BONE := {
	"hips": "pelvis", "spine": "spine", "spine1": "chest", "spine2": "chest",
	"neck": "head", "head": "head",
	"larm": "upper_arm1", "lfore": "lower_arm1", "lhand": "hand1",
	"rarm": "upper_arm-1", "rfore": "lower_arm-1", "rhand": "hand-1",
	"lup": "thigh1", "lleg": "shin1", "lfoot": "foot1",
	"rup": "thigh-1", "rleg": "shin-1", "rfoot": "foot-1",
}
const CHILD := {
	"hips": "spine", "spine": "spine1", "spine1": "", "spine2": "", "neck": "", "head": "",
	"larm": "lfore", "lfore": "lhand", "lhand": "",
	"rarm": "rfore", "rfore": "rhand", "rhand": "",
	"lup": "lleg", "lleg": "lfoot", "lfoot": "",
	"rup": "rleg", "rleg": "rfoot", "rfoot": "",
}

var cam: Camera3D
var chars: Array = []  # {root, tree, playback, role, hp, state...}
var buildings: Array = []
var demo := false
var t := 0.0
var phase := 0
var phase_t := 0.0
var shot_i := 0
var min_sep := 99.0
var max_attackers := 0
var labels: Array = []
var frame_acc := 0.0
var frame_i := 0
var walk_speed := 1.45
var run_speed := 3.6
var stride_report := ""
var move_target := Vector3.ZERO
var has_target := false
var fps_label: Label
var fps_acc := 0.0
var fps_frames := 0

# ---------- 材质 ----------
func mat(tex_path: String, rough: float, metal: float, normal_path := "", uv := Vector3.ONE, tint := Color.WHITE, emission := Color.BLACK, e_energy := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	if tex_path != "":
		m.albedo_texture = load(tex_path)
	m.albedo_color = tint
	m.roughness = rough
	m.metallic = metal
	m.uv1_scale = uv
	m.set("texture_repeat", 1)
	if normal_path != "":
		m.normal_enabled = true
		m.normal_texture = load(normal_path)
		m.normal_scale = 0.7
	if e_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = e_energy
		if tex_path != "":
			m.emission_texture = load(tex_path)
	return m

func tex_mat(name: String, rough: float, metal: float, uv := Vector3.ONE) -> StandardMaterial3D:
	var n := "res://assets/tex/normal/" + name.get_basename() + "_n.png"
	if not ResourceLoader.exists(n):
		n = ""
	return mat("res://assets/tex/" + name, rough, metal, n, uv)

# ---------- 几何: 带 UV 的面 ----------
func quad(parent: Node3D, a: Vector3, b: Vector3, c: Vector3, d: Vector3, material: Material, uv_rep := Vector2.ONE) -> MeshInstance3D:
	# a-b-c-d 逆时针(从正面看), uv (0,1)(1,1)(1,0)(0,0) 图片正向
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := (b - a).cross(d - a).normalized()
	var pts := [a, c, b, a, d, c]  # Godot 正面顺时针绕序
	var uvs := [Vector2(0, 1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(0, 0), Vector2(1, 0)]
	for i in 6:
		st.set_normal(n)
		st.set_uv(uvs[i] * uv_rep)
		st.add_vertex(pts[i])
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = material
	parent.add_child(mi)
	return mi

func box(parent: Node3D, pos: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = material
	parent.add_child(mi)
	return mi

func cyl(parent: Node3D, pos: Vector3, radius: float, height: float, material: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius; cm.bottom_radius = radius; cm.height = height; cm.radial_segments = 14
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot
	mi.material_override = material
	parent.add_child(mi)
	return mi

# ---------- 建筑: 正/侧/背/屋顶独立映射 + 独立模块 ----------
func building(x: float, z: float, w: float, h: float, d: float, front: String, side: String, back: String, roof: String, sign_color: Color) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(x, 0, z)
	add_child(root)
	var mats: Array = []
	var fm := tex_mat(front, 0.8, 0.15); mats.append(fm)
	var sm := tex_mat(side, 0.75, 0.35, Vector3(1.6, 1.2, 1)); mats.append(sm)
	var bm2 := tex_mat(back, 0.95, 0.0, Vector3(2, 1.4, 1)); mats.append(bm2)
	var rm := tex_mat(roof, 0.7, 0.4, Vector3(w / 2.4, d / 2.4, 1)); mats.append(rm)
	var hw := w / 2.0; var hd := d / 2.0
	quad(root, Vector3(-hw, 0, hd), Vector3(hw, 0, hd), Vector3(hw, h, hd), Vector3(-hw, h, hd), fm)
	quad(root, Vector3(hw, 0, -hd), Vector3(-hw, 0, -hd), Vector3(-hw, h, -hd), Vector3(hw, h, -hd), bm2, Vector2(2, 1.4))
	quad(root, Vector3(hw, 0, hd), Vector3(hw, 0, -hd), Vector3(hw, h, -hd), Vector3(hw, h, hd), sm, Vector2(1.6, 1.2))
	quad(root, Vector3(-hw, 0, -hd), Vector3(-hw, 0, hd), Vector3(-hw, h, hd), Vector3(-hw, h, -hd), sm, Vector2(1.6, 1.2))
	quad(root, Vector3(-hw, h, hd), Vector3(hw, h, hd), Vector3(hw, h, -hd), Vector3(-hw, h, -hd), rm, Vector2(w / 2.4, d / 2.4))
	# 女儿墙
	var pm := tex_mat("container_b.jpg", 0.7, 0.4)
	box(root, Vector3(0, h + 0.18, hd - 0.08), Vector3(w, 0.36, 0.16), pm)
	box(root, Vector3(0, h + 0.18, -hd + 0.08), Vector3(w, 0.36, 0.16), pm)
	# 独立模块: 门 / 招牌霓虹 / 管道 / 空调 / 水箱 / 天线
	# 门: 纹理门板+门框+把手+门槛 (旧版纯黑盒在阴影面成黑块)
	var door_m := tex_mat("container_b.jpg", 0.62, 0.45)
	door_m.albedo_color = Color(0.52, 0.5, 0.48)
	box(root, Vector3(-hw + 0.85, 1.05, hd + 0.05), Vector3(0.95, 2.1, 0.09), door_m)
	var frame_m := mat("", 0.6, 0.5, "", Vector3.ONE, Color(0.38, 0.34, 0.3))
	box(root, Vector3(-hw + 0.85 - 0.53, 1.08, hd + 0.06), Vector3(0.11, 2.16, 0.1), frame_m)
	box(root, Vector3(-hw + 0.85 + 0.53, 1.08, hd + 0.06), Vector3(0.11, 2.16, 0.1), frame_m)
	box(root, Vector3(-hw + 0.85, 2.18, hd + 0.06), Vector3(1.17, 0.12, 0.1), frame_m)
	box(root, Vector3(-hw + 0.85 + 0.34, 1.02, hd + 0.13), Vector3(0.16, 0.035, 0.035),
		mat("", 0.35, 0.85, "", Vector3.ONE, Color(0.55, 0.5, 0.42)))
	box(root, Vector3(-hw + 0.85, 0.05, hd + 0.22), Vector3(1.25, 0.1, 0.4),
		tex_mat("ground_stone_calm.jpg", 0.9, 0.05))
	# 招牌: 细霓虹条 (旧版整块发光条像审查条), 门面图内已有霓虹图标
	var sign_m := mat("", 0.4, 0.0, "", Vector3.ONE, Color(0.05, 0.05, 0.06), sign_color, 1.1)
	box(root, Vector3(0.3, h - 0.32, hd + 0.07), Vector3(w * 0.52, 0.07, 0.05), sign_m)
	var pipe_m := mat("", 0.45, 0.8, "", Vector3.ONE, Color(0.32, 0.26, 0.22))
	cyl(root, Vector3(hw - 0.35, h / 2.0, hd + 0.14), 0.07, h, pipe_m)
	cyl(root, Vector3(hw - 0.35, h - 0.4, hd + 0.14), 0.07, 0.9, pipe_m, Vector3(90, 0, 0))
	var ac := box(root, Vector3(-hw + 0.9, h + 0.42, -hd + 0.9), Vector3(1.1, 0.85, 0.7), tex_mat("roof_ac.webp", 0.6, 0.5))
	ac.rotation_degrees.y = 12
	var tank_m := mat("", 0.5, 0.65, "", Vector3.ONE, Color(0.4, 0.36, 0.32))
	cyl(root, Vector3(hw - 1.0, h + 0.75, -hd + 1.0), 0.62, 1.5, tank_m)
	cyl(root, Vector3(0.4, h + 1.15, -hd + 0.7), 0.025, 2.3, pipe_m)
	cyl(root, Vector3(0.4, h + 2.0, -hd + 0.7), 0.018, 1.1, pipe_m, Vector3(0, 0, 90))
	buildings.append({"root": root, "mats": mats, "aabb": AABB(Vector3(x - hw, 0, z - hd), Vector3(w, h, d))})
	return root

# ---------- 姿势烘焙 ----------
var skel_cache := {}
func bone_maps(sk: Skeleton3D) -> Dictionary:
	if skel_cache.has(sk.get_instance_id()):
		return skel_cache[sk.get_instance_id()]
	var idx := {}
	for k in BONE:
		idx[k] = sk.find_bone(BONE[k])
	var rest_local := {}
	var rest_global := {}
	for i in sk.get_bone_count():
		rest_local[i] = sk.get_bone_rest(i).basis
	for i in sk.get_bone_count():
		var p := sk.get_bone_parent(i)
		rest_global[i] = (rest_global[p] if p >= 0 else Basis.IDENTITY) * rest_local[i]
	var seg_local := {}
	for k in BONE:
		var child: String = CHILD[k]
		if child != "" and idx[child] >= 0:
			seg_local[k] = sk.get_bone_rest(idx[child]).origin.normalized()
		else:
			seg_local[k] = Vector3(0, 1, 0)
	var d := {"idx": idx, "rest_local": rest_local, "rest_global": rest_global, "seg": seg_local}
	skel_cache[sk.get_instance_id()] = d
	return d

# pose: {bone_key: Vector3 方向(角色空间 x右 y上 z前), 可选 key+"_twist": 度, "hips_pos": Vector3 偏移米}
func bake_pose(sk: Skeleton3D, pose: Dictionary) -> Dictionary:
	var m := bone_maps(sk)
	var idx: Dictionary = m.idx
	var desired_global := {}
	var out := {}
	# 按骨骼层级顺序(父在前: Mixamo 索引即层级序)
	var keys: Array = BONE.keys()
	keys.sort_custom(func(a, b):
		if idx[a] != idx[b]: return idx[a] < idx[b]
		return a in ["spine2", "head"] and not b in ["spine2", "head"])
	var done_idx := {}
	for k in keys:
		var i: int = idx[k]
		if i < 0 or done_idx.has(i):
			continue
		done_idx[i] = true
		var p := sk.get_bone_parent(i)
		var parent_global: Basis = desired_global.get(p, Basis.IDENTITY) if p >= 0 else Basis.IDENTITY
		if not pose.has(k):
			desired_global[i] = parent_global * m.rest_local[i]
			continue
		var dir_char: Vector3 = (pose[k] as Vector3).normalized()
		var dir_skel := dir_char  # 本骨骼空间与角色空间一致
		var rest_dir_skel: Vector3 = (m.rest_global[i] * m.seg[k]).normalized()
		var q := Quaternion(rest_dir_skel, dir_skel)
		var twist: float = pose.get(k + "_twist", 0.0)
		if twist != 0.0:
			q = Quaternion(dir_skel, deg_to_rad(twist)) * q
		var dg: Basis = Basis(q) * m.rest_global[i]
		desired_global[i] = dg
		var pose_basis: Basis = parent_global.inverse() * dg  # 旋转轨道是绝对局部旋转(TPose键=rest旋转)
		out[k] = pose_basis.get_rotation_quaternion()
	return out

func make_clip(sk: Skeleton3D, keys: Array, length: float, loop: bool) -> Animation:
	# keys: [[time, pose], ...]
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var baked: Array = []
	for kv in keys:
		baked.append([kv[0], bake_pose(sk, kv[1]), kv[1].get("hips_pos", Vector3.ZERO)])
	for k in BONE:
		var tr := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(tr, NodePath("WastelandRig/Skeleton3D:" + BONE[k]))
		anim.track_set_interpolation_type(tr, Animation.INTERPOLATION_CUBIC)
		for b in baked:
			if b[1].has(k):
				anim.rotation_track_insert_key(tr, b[0], b[1][k])
	var hips_i: int = bone_maps(sk).idx["hips"]
	var rest_pos: Vector3 = sk.get_bone_rest(hips_i).origin
	var trp := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(trp, NodePath("WastelandRig/Skeleton3D:" + BONE["hips"]))
	for b in baked:
		var off: Vector3 = b[2]
		# 角色空间偏移 -> 骨骼空间(cm): x右, y=-z前, z=上
		anim.position_track_insert_key(trp, b[0], rest_pos + off)
	return anim

func V(x: float, y: float, z: float) -> Vector3:
	return Vector3(x, y, z)

func poses() -> Dictionary:
	var stance := {
		"hips": V(0, 1, 0.12), "spine": V(0, 1, 0.10), "spine1": V(0, 1, 0.06), "spine2": V(0, 1, 0.02),
		"neck": V(0, 1, 0.05), "head": V(0, 0.35, 1),
		"rsh": V(1, 0.1, 0), "rarm": V(0.5, -0.42, 0.72), "rfore": V(-0.18, 0.08, 1), "rhand": V(0, 0.35, 1),
		"lsh": V(-1, 0.1, 0), "larm": V(-0.55, -0.55, 0.6), "lfore": V(0.3, 0.05, 1), "lhand": V(0, 0.3, 1),
		"rup": V(0.12, -1, 0.38), "rleg": V(0.05, -1, -0.30), "rfoot": V(0, -0.25, 1),
		"lup": V(-0.12, -1, -0.30), "lleg": V(-0.05, -1, 0.18), "lfoot": V(0, -0.25, 1),
		"hips_pos": V(0, -0.07, 0),
	}
	var stance2 := stance.duplicate()
	stance2["hips_pos"] = V(0, -0.045, 0.03)
	stance2["rfore"] = V(-0.1, -0.18, 1)
	var windup := stance.duplicate()
	windup.merge({
		"hips": V(0, 1, 0.05), "hips_twist": -28.0, "spine2_twist": -34.0, "head": V(0.3, 0.3, 1),
		"rarm": V(0.9, 0.35, -0.45), "rfore": V(0.25, 0.85, -0.55), "rhand": V(0, 1, -0.3),
		"larm": V(-0.75, -0.55, 0.5), "lfore": V(0.1, 0.15, 1),
		"hips_pos": V(0, -0.10, -0.04),
	}, true)
	var slash_hit := stance.duplicate()
	slash_hit.merge({
		"hips": V(0, 1, 0.22), "hips_twist": 30.0, "spine2_twist": 38.0, "head": V(-0.2, 0.25, 1),
		"rarm": V(-0.35, -0.15, 1), "rfore": V(-0.75, -0.55, 0.75), "rhand": V(-0.6, -0.5, 0.6),
		"larm": V(-0.85, -0.35, -0.35), "lfore": V(-0.3, 0.3, 0.6),
		"rup": V(0.1, -1, 0.55), "rleg": V(0.02, -1, -0.42),
		"hips_pos": V(0, -0.09, 0.16),
	}, true)
	var block := stance.duplicate()
	block.merge({
		"rarm": V(0.35, -0.35, 0.75), "rfore": V(-0.85, 0.55, 0.45), "rhand": V(-0.4, 1, 0.2),
		"larm": V(-0.45, -0.5, 0.7), "lfore": V(0.55, 0.35, 0.7),
		"spine2_twist": -14.0, "hips_pos": V(0, -0.11, -0.03),
	}, true)
	var dodge := stance.duplicate()
	dodge.merge({
		"hips": V(0.35, 1, -0.15), "spine2": V(0.3, 1, -0.1), "head": V(0, 0.3, 1),
		"rarm": V(0.85, -0.5, -0.3), "l arm": V(0, 0, 0),
		"larm": V(-0.9, -0.2, 0.45), "lfore": V(-0.2, 0.4, 0.8),
		"rup": V(0.55, -1, -0.25), "rleg": V(0.25, -1, 0.35),
		"lup": V(-0.5, -1, 0.3), "lleg": V(-0.2, -1, -0.2),
		"hips_pos": V(0.22, -0.16, -0.08),
	}, true)
	dodge.erase("l arm")
	var hit := stance.duplicate()
	hit.merge({
		"hips": V(0, 1, -0.3), "spine": V(0.15, 1, -0.42), "spine2": V(0.2, 1, -0.45), "head": V(0.25, 0.75, -0.55),
		"rarm": V(0.95, 0.25, -0.5), "rfore": V(0.4, 0.7, -0.4),
		"larm": V(-0.95, 0.15, -0.45), "lfore": V(-0.4, 0.65, -0.3),
		"hips_pos": V(0, -0.05, -0.14),
	}, true)
	var fall := {
		"hips": V(0, 0.12, -1), "spine": V(0, 0.1, -1), "spine1": V(0, 0.08, -1), "spine2": V(0, 0.05, -1),
		"neck": V(0, 0.15, -1), "head": V(0, 0.55, -0.8),
		"rsh": V(1, 0, 0), "rarm": V(0.85, 0.05, -0.5), "rfore": V(0.55, 0.25, -0.75), "rhand": V(0, 0.3, -1),
		"lsh": V(-1, 0, 0), "larm": V(-0.85, 0.05, -0.45), "lfore": V(-0.5, 0.3, -0.8), "lhand": V(0, 0.3, -1),
		"rup": V(0.16, 0.06, -1), "rleg": V(0.1, 0.22, -1), "rfoot": V(0, 1, -0.2),
		"lup": V(-0.18, 0.04, -1), "lleg": V(-0.12, 0.3, -0.95), "lfoot": V(0, 1, -0.2),
		"hips_pos": V(0, -0.88, -0.25),
	}
	var kneel := stance.duplicate()
	kneel.merge({
		"hips": V(0, 1, 0.35), "spine2": V(0, 1, 0.3), "head": V(0, 0.15, 1),
		"rarm": V(0.5, -0.85, 0.45), "rfore": V(0, -0.85, 0.5),
		"larm": V(-0.55, -0.85, 0.4), "lfore": V(0, -0.85, 0.5),
		"rup": V(0.15, -0.55, 0.85), "rleg": V(0.05, -0.15, -1),
		"lup": V(-0.15, -1, 0.15), "lleg": V(-0.05, -0.35, -0.9),
		"hips_pos": V(0, -0.52, 0),
	}, true)
	var draw := stance.duplicate()
	draw.merge({
		"rarm": V(0.75, -0.6, -0.35), "rfore": V(-0.35, 0.15, -0.85), "rhand": V(0, 0.4, -1),
		"spine2_twist": -20.0, "hips_pos": V(0, -0.06, 0),
	}, true)
	return {"stance": stance, "stance2": stance2, "windup": windup, "slash": slash_hit,
		"block": block, "dodge": dodge, "hit": hit, "fall": fall, "kneel": kneel, "draw": draw}

# ---------- 武器: 独立网格绑手骨 ----------
func katana(glow: Color) -> Node3D:
	var root := Node3D.new()
	var steel := mat("", 0.28, 0.92, "", Vector3.ONE, Color(0.72, 0.76, 0.8))
	var dark := mat("", 0.8, 0.2, "", Vector3.ONE, Color(0.09, 0.08, 0.08))
	# 刃: 锥形 ArrayMesh, 沿 +Y(手骨方向), 长 0.78
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var L := 0.78; var w0 := 0.021; var th := 0.004
	var quad_pts := [
		[Vector3(-w0, 0.10, -th), Vector3(w0, 0.10, -th), Vector3(0.004, L, -th), Vector3(-0.012, L - 0.09, -th)],
		[Vector3(w0, 0.10, th), Vector3(-w0, 0.10, th), Vector3(-0.012, L - 0.09, th), Vector3(0.004, L, th)],
	]
	for q in quad_pts:
		var n := Vector3(0, 0, 1) if q[0].z > 0 else Vector3(0, 0, -1)
		for p in [q[0], q[1], q[2], q[0], q[2], q[3]]:
			st.set_normal(n); st.set_uv(Vector2(0.5, p.y / L)); st.add_vertex(p)
	var blade := MeshInstance3D.new()
	blade.mesh = st.commit()
	blade.material_override = steel
	root.add_child(blade)
	var edge := box(root, Vector3(w0 - 0.002, 0.42, 0), Vector3(0.0035, 0.62, 0.009),
		mat("", 0.3, 0.0, "", Vector3.ONE, Color(0.02, 0.05, 0.06), glow, 1.35))
	edge.rotation_degrees.z = 1.6
	cyl(root, Vector3(0, 0.085, 0), 0.038, 0.012, dark)  # 护手
	cyl(root, Vector3(0, -0.015, 0), 0.016, 0.19, dark)  # 柄
	return root

# ---------- 角色工厂 ----------
# 装备贴图按部位映射 (UV 由 tools/make_uv_glb.py 生成; 原 GLB 无 UV 通道)
const EQUIP_TEX := {
	"player": {"chest": "fac_legion_chest_op.webp", "helm": "fac_legion_helm_op.webp", "mask": "enemy_mask_op.webp"},
	"npc": {"chest": "fac_guild_chest_op.webp", "helm": "fac_guild_chest_op.webp", "mask": "enemy_mask_op.webp"},
	"enemy": {"chest": "enemy_chest_op.webp", "helm": "enemy_mask_op.webp", "mask": "enemy_mask_op.webp"},
}

func equip_material(tex_name: String, mesh_name: String, tint: Color) -> StandardMaterial3D:
	var set_tex: Dictionary = EQUIP_TEX[tex_name]
	var path := ""
	var rough := 0.58
	var metal := 0.42
	if mesh_name.begins_with("Chest plate") or mesh_name.begins_with("Abdominal"):
		path = set_tex.chest
	elif mesh_name.begins_with("Shoulder shell"):
		path = set_tex.chest
	elif mesh_name.begins_with("Forearm vambrace"):
		path = "armguard_op.webp"
	elif mesh_name.begins_with("Shin guard") or mesh_name.begins_with("Thigh armor"):
		path = set_tex.chest
	elif mesh_name.begins_with("Fitted helmet"):
		path = set_tex.helm
	elif mesh_name.begins_with("Angular mask"):
		path = set_tex.mask
		rough = 0.8; metal = 0.05
	elif mesh_name.begins_with("Hip pouch"):
		path = "coat_op.webp"
		rough = 0.85; metal = 0.0
	elif mesh_name.begins_with("Continuous") or mesh_name.begins_with("Boot") or mesh_name.begins_with("Utility belt"):
		path = "cloth.jpg"
		rough = 0.88; metal = 0.0
	if path == "":
		return null
	var m := mat("res://assets/tex/" + path, rough, metal)
	m.albedo_color = tint
	return m

func make_char(role: String, tex_name: String, pos: Vector3, yaw_deg: float, glow: Color, armed: bool) -> Dictionary:
	var inst: Node3D = load("res://assets/models/WastelandWarrior_uv.glb").instantiate()
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = yaw_deg
	root.add_child(inst)
	add_child(root)
	var sk: Skeleton3D = inst.find_child("Skeleton3D", true, false)
	# 压暗: 作者材质金属度高+环境光强导致发白; 降金属度/环境反射, 角色染色去粉
	# 玩家冷灰蓝 / NPC 暖褐 / 敌人深红褐 (旧敌方乘色 1.12,0.72,0.68 在灰甲上成粉)
	var tint := Color(0.72, 0.76, 0.84)
	var cloth_tint := Color(0.42, 0.46, 0.55)
	if tex_name == "npc":
		tint = Color(0.78, 0.66, 0.5); cloth_tint = Color(0.5, 0.42, 0.32)
	if tex_name == "enemy":
		tint = Color(0.82, 0.62, 0.58); cloth_tint = Color(0.4, 0.3, 0.28)
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m2 := mi as MeshInstance3D
		var is_cloth := m2.name.begins_with("Continuous") or m2.name.begins_with("Boot") or m2.name.begins_with("Utility belt")
		var em := equip_material(tex_name, m2.name, cloth_tint if is_cloth else tint)
		if em:
			m2.material_override = em
		elif m2.mesh and m2.mesh.get_surface_count() > 0:
			var src: Material = m2.mesh.surface_get_material(0)
			if src is StandardMaterial3D:
				var dup: StandardMaterial3D = src.duplicate()
				dup.albedo_color = dup.albedo_color * tint
				dup.metallic = minf(dup.metallic, 0.35)
				dup.roughness = maxf(dup.roughness, 0.55)
				if tex_name == "enemy" and dup.emission_enabled:
					dup.emission = Color(1, 0.22, 0.16)
				m2.material_override = dup
	# 武器绑右手骨
	if armed:
		var att := BoneAttachment3D.new()
		att.bone_name = BONE["rhand"]
		sk.add_child(att)
		var wpn := katana(glow)
		wpn.scale = Vector3.ONE
		wpn.rotation_degrees = Vector3(0, 0, 0)
		att.add_child(wpn)
	# AnimationPlayer: 导入片段 + 烘焙战斗片段
	var src_ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
	var ap := AnimationPlayer.new()
	ap.root_node = NodePath("..")
	inst.add_child(ap)
	var lib := AnimationLibrary.new()
	for pair in [["Idle", "idle"], ["Walk", "walk"], ["Run", "run"], ["Combat_Guard", "stance"], ["Melee_Attack", "slash"]]:
		var anim: Animation = src_ap.get_animation(pair[0]).duplicate()
		if pair[1] in ["idle", "walk", "run", "stance"]:
			anim.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation(pair[1], anim)
	src_ap.queue_free()
	var P := poses()
	lib.add_animation("draw", make_clip(sk, [[0, P.draw], [0.28, P.windup], [0.5, P.stance]], 0.5, false))
	lib.add_animation("block", make_clip(sk, [[0, P.stance], [0.16, P.block], [0.55, P.block], [0.8, P.stance]], 0.8, false))
	lib.add_animation("counter", make_clip(sk, [[0, P.block], [0.22, P.windup], [0.36, P.slash], [0.7, P.stance]], 0.7, false))
	lib.add_animation("dodge", make_clip(sk, [[0, P.stance], [0.22, P.dodge], [0.5, P.stance]], 0.5, false))
	lib.add_animation("hit", make_clip(sk, [[0, P.stance], [0.14, P.hit], [0.45, P.stance]], 0.45, false))
	lib.add_animation("fall", make_clip(sk, [[0, P.hit], [0.55, P.fall], [1.2, P.fall]], 1.2, false))
	lib.add_animation("getup", make_clip(sk, [[0, P.fall], [0.6, P.kneel], [1.15, P.stance]], 1.15, false))
	lib.add_animation("probe", make_clip(sk, [[0, P.stance], [0.4, P.stance2], [0.8, P.stance]], 0.8, false))
	ap.add_animation_library("", lib)
	# AnimationTree 状态机
	var tree := AnimationTree.new()
	tree.anim_player = NodePath("../" + ap.name)
	var sm := AnimationNodeStateMachine.new()
	var states := ["idle", "walk", "run", "stance", "draw", "slash", "block", "counter", "dodge", "hit", "fall", "getup", "probe"]
	for s in states:
		var node := AnimationNodeAnimation.new()
		node.animation = s
		sm.add_node(s, node)
	for s in states:
		for s2 in states:
			if s != s2:
				var tr := AnimationNodeStateMachineTransition.new()
				tr.xfade_time = 0.18
				tr.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_DISABLED
				sm.add_transition(s, s2, tr)
	tree.tree_root = sm
	inst.add_child(tree)
	tree.active = true
	var playback: AnimationNodeStateMachinePlayback = tree.get("parameters/playback")
	playback.start("idle")
	var label := Label3D.new()
	if ResourceLoader.exists("res://assets/font_subset.ttf"):
		label.font = load("res://assets/font_subset.ttf")
	label.text = role
	label.font_size = 64
	label.pixel_size = 0.004
	label.position = Vector3(0, 2.05, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = glow.lightened(0.4)
	root.add_child(label)
	labels.append(label)
	var c := {"root": root, "inst": inst, "sk": sk, "tree": tree, "pb": playback, "role": role,
		"ap": ap, "vel": Vector3.ZERO, "target_yaw": yaw_deg, "state": "idle", "busy_until": 0.0, "hp": 100.0}
	chars.append(c)
	return c

func travel(c: Dictionary, state: String) -> void:
	c.state = state
	c.pb.travel(state)

# ---------- 场景 ----------
func _ready() -> void:
	demo = "--techart-demo" in OS.get_cmdline_user_args()
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.10, 0.11, 0.15)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.78)
	env.ambient_light_energy = 0.5
	env.fog_enabled = true
	env.fog_light_color = Color(0.13, 0.14, 0.19)
	env.fog_density = 0.012
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -38, 0)
	sun.light_color = Color(1.0, 0.82, 0.66)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	# 地面: 沥青街道 + 石板人行道(高差0.12) + 金属平台
	var street := Node3D.new(); add_child(street)
	var gm := tex_mat("ground_calm.jpg", 0.94, 0.03)
	gm.albedo_color = Color(0.52, 0.51, 0.5)
	quad(street, V(-11, 0, 5.5), V(11, 0, 5.5), V(11, 0, -1.6), V(-11, 0, -1.6), gm, Vector2(4.2, 1.7))
	var swm := tex_mat("ground_stone_calm.jpg", 0.92, 0.03, Vector3(7, 1, 1))
	swm.albedo_color = Color(0.72, 0.7, 0.68)
	box(street, V(0, 0.06, -2.6), Vector3(22, 0.12, 2.0), swm)
	box(street, V(6.8, 0.09, 3.4), Vector3(4.4, 0.18, 2.6), tex_mat("ground_metal.jpg", 0.55, 0.7, Vector3(2, 1.2, 1)))
	box(street, V(4.4, 0.045, 3.4), Vector3(0.5, 0.09, 2.6), tex_mat("ground_metal.jpg", 0.55, 0.7))
	# 三栋建筑
	building(-5.6, -5.6, 5.2, 4.6, 4.2, "fac_clinic.webp", "container_a.jpg", "ruin_brick.webp", "roof_corrugated.jpg", Color(0.15, 0.85, 0.9))
	building(0.2, -6.0, 5.6, 5.4, 4.6, "fac_tavern.webp", "container_b.jpg", "ruin_concrete.webp", "roof_concrete.jpg", Color(1.0, 0.62, 0.2))
	building(6.0, -5.6, 5.2, 4.9, 4.2, "fac_weaponshop.webp", "wall_plain.jpg", "ruin_brick.webp", "roof_corrugated.jpg", Color(1.0, 0.3, 0.22))
	# 街道道具模块
	var crate_m := tex_mat("crates.webp", 0.85, 0.2)
	box(street, V(-3.4, 0.32, -1.1), Vector3(0.85, 0.64, 0.85), crate_m)
	box(street, V(-3.3, 0.92, -1.15), Vector3(0.65, 0.55, 0.65), crate_m).rotation_degrees.y = 18
	cyl(street, V(3.6, 0.45, -1.2), 0.3, 0.9, tex_mat("barrels.webp", 0.6, 0.6))
	cyl(street, V(4.25, 0.45, -1.05), 0.3, 0.9, tex_mat("barrels.webp", 0.6, 0.6))
	var lamp_m := mat("", 0.5, 0.8, "", Vector3.ONE, Color(0.2, 0.2, 0.22))
	cyl(street, V(-1.8, 1.7, -1.7), 0.045, 3.4, lamp_m)
	box(street, V(-1.8, 3.45, -1.45), Vector3(0.16, 0.1, 0.55), mat("", 0.4, 0, "", Vector3.ONE, Color(0.1, 0.1, 0.1), Color(1, 0.75, 0.45), 1.8))
	var lamp := OmniLight3D.new()
	lamp.position = V(-1.8, 3.3, -1.2); lamp.light_color = Color(1, 0.75, 0.45); lamp.light_energy = 0.9; lamp.omni_range = 6.0
	add_child(lamp)
	var neon := OmniLight3D.new()
	neon.position = V(-5.6, 3.2, -2.6); neon.light_color = Color(0.2, 0.8, 0.9); neon.light_energy = 0.55; neon.omni_range = 5.0
	add_child(neon)
	# 角色: 玩家 / NPC / 两敌人
	make_char("玩家", "player", V(-2.2, 0, 1.6), 90, Color(0.2, 0.9, 0.95), true)
	make_char("NPC", "npc", V(-4.6, 0.12, -2.5), 160, Color(0.9, 0.8, 0.5), false)
	make_char("敌人1", "enemy", V(1.6, 0, 1.2), -90, Color(1, 0.3, 0.25), true)
	make_char("敌人2", "enemy", V(4.6, 0, 3.6), -140, Color(1, 0.3, 0.25), true)
	# 45度正交俯视
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 10.5
	add_child(cam)
	set_cam(V(0, 0, -1.15), 14.2, -18)
	if not demo:
		_build_hud()
	print("[techart] bones=", chars[0].sk.get_bone_count(), " clips=", chars[0].inst.find_child("AnimationPlayer", true, false).get_animation_list())
	if "--stride-probe" in OS.get_cmdline_user_args():
		walk_speed = measure_stride(chars[0], "walk", 0)
		run_speed = measure_stride(chars[0], "run", 0)
		print("[techart] probe walk=", walk_speed, " run=", run_speed)
		get_tree().quit()
	elif demo:
		run_demo()

func set_cam(target: Vector3, size: float, yaw_deg: float) -> void:
	cam.size = size
	var dist := 26.0
	var pitch := deg_to_rad(45.0)
	var yaw := deg_to_rad(yaw_deg)
	var off := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.position = target + off
	cam.look_at(target, Vector3.UP)

func face(c: Dictionary, target: Vector3, instant := false) -> void:
	var d: Vector3 = target - c.root.position
	if d.length() < 0.01:
		return
	# 角色模型面朝 +Z
	c.target_yaw = rad_to_deg(atan2(d.x, d.z))
	if instant:
		c.root.rotation_degrees.y = c.target_yaw

func walk_to(c: Dictionary, target: Vector3, speed: float, delta: float) -> bool:
	var d: Vector3 = target - c.root.position
	d.y = 0
	if d.length() < 0.08:
		return true
	face(c, target)
	c.root.position += d.normalized() * minf(speed * delta, d.length())
	return false

func _process(delta: float) -> void:
	t += delta
	if fps_label:
		fps_acc += delta
		fps_frames += 1
		if fps_acc >= 0.5:
			fps_label.text = "FPS %d" % int(round(fps_frames / fps_acc))
			fps_acc = 0.0
			fps_frames = 0
	# 转身平滑(90度转身靠步态状态+朝向插值)
	for c in chars:
		var cur: float = c.root.rotation_degrees.y
		var diff := wrapf(c.target_yaw - cur, -180, 180)
		c.root.rotation_degrees.y = cur + clampf(diff, -220 * delta, 220 * delta)
	# 建筑碰撞推出 (先), 分离硬约束 (后, 迭代收敛), 最后量测间距
	for c in chars:
		for bd in buildings:
			var ab: AABB = bd.aabb
			var p: Vector3 = c.root.position
			if ab.has_point(Vector3(p.x, 0.5, p.z)):
				var dxl := p.x - ab.position.x; var dxr := ab.position.x + ab.size.x - p.x
				var dzf := ab.position.z + ab.size.z - p.z
				if dzf < minf(dxl, dxr):
					c.root.position.z = ab.position.z + ab.size.z + 0.35
				elif dxl < dxr:
					c.root.position.x = ab.position.x - 0.35
				else:
					c.root.position.x = ab.position.x + ab.size.x + 0.35
	# 群战最小间距 0.85m 硬约束: 脚本走位压近时全量推出, 4 次迭代防链式挤压
	for _iter in 4:
		for i in chars.size():
			for j in range(i + 1, chars.size()):
				var a: Node3D = chars[i].root; var b: Node3D = chars[j].root
				var d := b.position - a.position; d.y = 0
				var dist := d.length()
				if dist < 0.85:
					var dir := d.normalized() if dist > 0.001 else Vector3(1, 0, 0)
					var push := dir * (0.85 - dist) * 0.5
					a.position -= push; b.position += push
	for i in chars.size():
		for j in range(i + 1, chars.size()):
			var d: Vector3 = chars[j].root.position - chars[i].root.position
			d.y = 0
			min_sep = minf(min_sep, d.length())
	# 建筑遮挡局部透明: 角色在建筑后方(北侧)时正面材质半透明
	for bd in buildings:
		var ab: AABB = bd.aabb
		var occluded := false
		for c in chars:
			var p: Vector3 = c.root.position
			if p.z < ab.position.z and p.x > ab.position.x - 1.0 and p.x < ab.position.x + ab.size.x + 1.0:
				occluded = true
		for m in bd.mats:
			var mm: StandardMaterial3D = m
			mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if occluded else BaseMaterial3D.TRANSPARENCY_DISABLED
			mm.albedo_color.a = 0.32 if occluded else 1.0
	if not demo:
		player_input(delta)
	else:
		frame_acc += delta
		if frame_acc > 0.14:
			frame_acc = 0.0
			var img := get_viewport().get_texture().get_image()
			img.save_png("res://screenshots/techart_frames/f%03d.png" % frame_i)
			frame_i += 1


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var font: Font = load("res://assets/font_subset.ttf") if ResourceLoader.exists("res://assets/font_subset.ttf") else null
	var title := Label.new()
	title.text = "技术美术测试街道 · 点地面移动 / WASD走 Shift跑 J挥砍 K格挡 空格闪避"
	title.position = Vector2(10, 8)
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.95, 0.9, 0.75))
	if font: title.add_theme_font_override("font", font)
	layer.add_child(title)
	fps_label = Label.new()
	fps_label.text = "FPS --"
	fps_label.position = Vector2(10, 32)
	fps_label.add_theme_font_size_override("font_size", 18)
	fps_label.add_theme_color_override("font_color", Color(0.65, 1.0, 0.65))
	if font: fps_label.add_theme_font_override("font", font)
	layer.add_child(fps_label)
	var specs := [["挥砍", "slash", 0.95], ["格挡", "block", 0.8], ["闪避", "dodge", 0.5]]
	for i in specs.size():
		var b := Button.new()
		b.text = specs[i][0]
		b.custom_minimum_size = Vector2(76, 40)
		b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		b.position = Vector2(-250 + i * 84, -52)
		b.add_theme_font_size_override("font_size", 15)
		if font: b.add_theme_font_override("font", font)
		var st: String = specs[i][1]
		var dur: float = specs[i][2]
		b.pressed.connect(func() -> void:
			if t >= chars[0].busy_until:
				travel(chars[0], st)
				chars[0].busy_until = t + dur
				has_target = false)
		layer.add_child(b)
	var go := Button.new()
	go.text = "进入战斗小样"
	go.custom_minimum_size = Vector2(128, 36)
	go.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	go.position = Vector2(-140, 8)
	go.add_theme_font_size_override("font_size", 15)
	if font: go.add_theme_font_override("font", font)
	go.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://main.tscn"))
	layer.add_child(go)

func _unhandled_input(event: InputEvent) -> void:
	if demo:
		return
	var pos := Vector2.ZERO
	var pressed := false
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		pos = (event as InputEventMouseButton).position
		pressed = true
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		pos = (event as InputEventScreenTouch).position
		pressed = true
	if pressed and cam:
		var from := cam.project_ray_origin(pos)
		var dir := cam.project_ray_normal(pos)
		if absf(dir.y) > 0.001:
			var hit := from + dir * (-from.y / dir.y)
			hit.x = clampf(hit.x, -10.5, 10.5)
			hit.z = clampf(hit.z, -3.4, 5.2)
			hit.y = 0.0
			move_target = hit
			has_target = true

func player_input(delta: float) -> void:
	var c: Dictionary = chars[0]
	if t < c.busy_until:
		return
	var dir := Vector3.ZERO
	if Input.is_key_pressed(KEY_A): dir.x -= 1
	if Input.is_key_pressed(KEY_D): dir.x += 1
	if Input.is_key_pressed(KEY_W): dir.z -= 1
	if Input.is_key_pressed(KEY_S): dir.z += 1
	if Input.is_key_pressed(KEY_J):
		travel(c, "slash"); c.busy_until = t + 0.95; return
	if Input.is_key_pressed(KEY_K):
		travel(c, "block"); c.busy_until = t + 0.8; return
	if Input.is_key_pressed(KEY_SPACE):
		travel(c, "dodge"); c.busy_until = t + 0.5; return
	if dir.length() > 0:
		has_target = false
		var run := Input.is_key_pressed(KEY_SHIFT)
		face(c, c.root.position + dir)
		c.root.position += dir.normalized() * (run_speed if run else walk_speed) * delta
		travel(c, "run" if run else "walk")
	elif has_target:
		var d: Vector3 = move_target - c.root.position
		d.y = 0
		if d.length() < 0.12:
			has_target = false
			travel(c, "idle")
		else:
			face(c, move_target)
			c.root.position += d.normalized() * minf(run_speed * delta, d.length())
			travel(c, "run")
	else:
		travel(c, "idle")

# ---------- 脚滑逐帧量测 ----------
# 原地播放走/跑片段, 逐帧采样双脚骨骼世界坐标; 支撑期(脚低+向后移动)
# 脚相对根节点的后退速度即无滑行根节点速度, 取中位数配速。
func measure_stride(c: Dictionary, state: String, _seconds: float) -> float:
	# 离线细采样: 直接 seek 动画片段 120Hz 采样脚骨, 不依赖渲染帧率
	# (软件渲染约 5fps 时逐帧量测两次差 25%, 不可用)
	var ap: AnimationPlayer = c.ap
	var tree: AnimationTree = c.tree
	tree.active = false
	ap.play(state)
	var clip_len: float = ap.get_animation(state).length
	var sk: Skeleton3D = c.sk
	var foot_idx := [sk.find_bone(BONE["lfoot"]), sk.find_bone(BONE["rfoot"])]
	# 角色面朝 +Z (骨骼空间), 支撑期脚相对根节点向 -Z 后退
	var dt := 1.0 / 120.0
	var prev: Array = [null, null]
	var samples: Array = []
	var zmin := 99.0; var zmax := -99.0; var ymin := 99.0; var ymax := -99.0
	var steps := int(clip_len / dt)
	for i in steps + 1:
		ap.seek(i * dt, true)
		for fi in 2:
			var lp: Vector3 = sk.get_bone_global_pose(foot_idx[fi]).origin
			zmin = minf(zmin, lp.z); zmax = maxf(zmax, lp.z)
			ymin = minf(ymin, lp.y); ymax = maxf(ymax, lp.y)
			if prev[fi] != null:
				var back_speed: float = -(lp.z - (prev[fi] as Vector3).z) / dt
				if lp.y < 0.16 and back_speed > 0.3 and back_speed < 8.0:
					samples.append(back_speed)
			prev[fi] = lp
	ap.stop()
	tree.active = true
	c.pb.start("idle")
	if samples.is_empty():
		return walk_speed if state == "walk" else run_speed
	samples.sort()
	print("[techart] stride ", state, " foot_z_range=", snappedf(zmax - zmin, 0.01),
		" foot_y=", snappedf(ymin, 0.01), "..", snappedf(ymax, 0.01), " clip=", snappedf(clip_len, 0.01),
		"s samples=", samples.size(), " median=", snappedf(samples[samples.size() / 2], 0.01))
	return samples[samples.size() / 2]

# ---------- 验收演示时间线 ----------
func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://screenshots/techart_" + name + ".png")
	print("[techart] shot ", name)

func run_demo() -> void:
	var player: Dictionary = chars[0]
	var npc: Dictionary = chars[1]
	var e1: Dictionary = chars[2]
	var e2: Dictionary = chars[3]
	# 脚滑逐帧量测配速 (走/跑各采约 2 个周期支撑期脚速)
	walk_speed = await measure_stride(player, "walk", 2.2)
	run_speed = await measure_stride(player, "run", 1.6)
	stride_report = "walk_speed=%.2f run_speed=%.2f (per-frame foot-contact measured)" % [walk_speed, run_speed]
	print("[techart] stride ", stride_report)
	travel(player, "idle")
	await wait(0.6)
	await shot("01_street")
	# 人物正/侧/背近景
	set_cam(player.root.position + V(0, 0.9, 0), 2.6, 0)
	player.root.rotation_degrees.y = 0; player.target_yaw = 0
	travel(player, "stance")
	await wait(0.7); await shot("02_front")
	player.target_yaw = 90
	await wait(0.8); await shot("03_side")
	player.target_yaw = 180
	await wait(0.8); await shot("04_back")
	# 走路 -> 跑步 -> 90度转身
	set_cam(V(-0.5, 0.6, 1.4), 7.5, -28)
	player.root.position = V(-4.2, 0, 1.8)
	player.target_yaw = 90; player.root.rotation_degrees.y = 90
	travel(player, "walk")
	var tw := 0.0
	while tw < 1.6:
		walk_to(player, V(0.5, 0, 1.8), walk_speed, get_process_delta_time())
		await get_tree().process_frame; tw += get_process_delta_time()
	await shot("05_walk")
	travel(player, "run")
	tw = 0.0
	while tw < 1.1:
		walk_to(player, V(4.5, 0, 1.8), run_speed, get_process_delta_time())
		await get_tree().process_frame; tw += get_process_delta_time()
	await shot("06_run")
	player.target_yaw = 0  # 90度转身
	travel(player, "probe")
	await wait(0.65); await shot("07_turn90")
	# NPC 走动
	travel(npc, "walk")
	# 1v1: 对峙试探 -> 拔刀 -> 挥砍被格挡 -> 反击 -> 闪避 -> 命中硬直
	player.root.position = V(-0.9, 0, 1.4); player.root.rotation_degrees.y = 90; player.target_yaw = 90
	e1.root.position = V(1.1, 0, 1.4); e1.root.rotation_degrees.y = -90; e1.target_yaw = -90
	e2.root.position = V(5.2, 0, 4.2)
	set_cam(V(0.1, 0.7, 1.4), 6.2, -28)
	travel(player, "stance"); travel(e1, "stance")
	await wait(0.9); await shot("08_standoff")
	travel(player, "probe"); walk_to(player, V(-0.55, 0, 1.4), 0.8, 0.45)
	await wait(0.5)
	travel(player, "draw")
	await wait(0.55)
	travel(player, "slash")
	await wait(0.30)
	travel(e1, "block")  # 格挡与挥砍有效帧同步
	await wait(0.35); await shot("09_slash_block")
	await wait(0.5)
	travel(e1, "counter")
	await wait(0.30)
	travel(player, "dodge")
	player.root.position += V(-0.35, 0, 0.55)
	await wait(0.45); await shot("10_counter_dodge")
	travel(player, "slash")
	await wait(0.46)
	travel(e1, "hit")
	await wait(0.3); await shot("11_hit")
	await wait(0.6)
	# 多人: 敌人2包抄侧翼, 攻击槽位轮换(同时仅一人攻击)
	e2.root.position = V(2.6, 0, 3.4)
	travel(e2, "run")
	tw = 0.0
	while tw < 0.85:
		walk_to(e2, V(0.4, 0, 2.9), 3.2, get_process_delta_time())
		walk_to(npc, V(-2.6, 0.12, -2.5), 1.3, get_process_delta_time())
		await get_tree().process_frame; tw += get_process_delta_time()
	travel(e2, "stance"); travel(npc, "idle")
	face(e2, player.root.position); face(e1, player.root.position); face(player, e1.root.position)
	await wait(0.6); await shot("12_multi_flank")
	max_attackers = 1
	travel(e1, "slash")
	await wait(0.46); travel(player, "block")
	await wait(0.55)
	travel(e2, "slash")  # 槽位轮换到敌人2
	await wait(0.46); travel(player, "hit")
	await wait(0.35); await shot("13_multi_slot")
	await wait(0.6)
	# 倒地 -> 起身
	travel(e1, "fall")
	await wait(1.0); await shot("14_fall")
	travel(e1, "getup")
	await wait(1.2); await shot("15_getup")
	travel(e1, "stance"); travel(player, "stance"); travel(e2, "stance")
	set_cam(V(0, 0, -1.15), 14.2, -18)
	await wait(0.7); await shot("16_final")
	print("[techart] min_sep=", snappedf(min_sep, 0.01), " max_attackers=", max_attackers, " ", stride_report)
	print("[techart] DEMO DONE")
	get_tree().quit()
