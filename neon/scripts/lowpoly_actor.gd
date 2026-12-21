extends Node3D
## Low Poly 关节式人物视觉层 (P0 全员推广): 几何/关节/IK 直接移植自
## 灰烬镇 Godot V2 参考工程 duel.gd 的 make_actor()/limb()/ik_two()/
## apply_arm()。只替换视觉表现: 姿态由现有 Westland 48 招 _pose()
## 驱动的关节节点 (hips/torso/head/arm/fore/hand/leg/shin/foot) 读出,
## 本层把盒体段摆到关节之间, 不改招式逻辑/时钟/伤害/战斗 AI。
## 全员同一体系, 靠 cfg 区分: 甲色/布色/体宽/头型/肩甲/围裙/背包/裙片。
## 比例 (Hao 2026-12-21): 真人七头身——总高约1.78m/头高0.25m, 躯干收窄、
## 关节块弱化 (藏进肢段), 上臂/前臂与大腿/小腿粗细匀称渐收, 不再粗短方块人。
## 只改盒体尺寸与段宽, 关节节点/握柄/48招判定全不动。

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
var crest_m: MeshInstance3D # 头型件: 盔脊/帽檐/兜帽/发髻/角盔横梁
var crest2_m: MeshInstance3D
var apron_m: MeshInstance3D # 围裙/前襟 (商人/厨师/医生/织工)
var pack_m: MeshInstance3D # 背包/货箱 (拾荒/商人/队友)
var skirt_m: MeshInstance3D # 后裙片/长衣下摆
var pouch_m: MeshInstance3D # 腰包
var pauldrons: Array[MeshInstance3D] = []
var segments: Array[MeshInstance3D] = [] # 0-3 腿(大/小 x2) 4-7 臂(上/前 x2), 同 duel 序
var hands: Array[MeshInstance3D] = []
var boots: Array[MeshInstance3D] = []
var joints: Array[MeshInstance3D] = [] # 每侧6: 肩肘腕/髋膝踝, 同 duel 序
var toes: Array[MeshInstance3D] = []
var fingers: Array[MeshInstance3D] = []
var parts: Array = [] # M2Z: 全部盒体件 {node,size,color,metal} 供 main MultiMesh 合批

func _mat(c: Color, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metallic
	m.roughness = 0.45 if metallic > 0.0 else 0.85
	return m

func _box(size: Vector3, m: Material) -> MeshInstance3D:
	# 《霓虹余烬》样板: 人物少, 直接逐件绘制 (主线 M2Z 的 MultiMesh 合批
	# 在正式版人物增多后再搬)。姿态/关节逻辑与主线一致。
	var n := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = m
	n.mesh = bm
	add_child(n)
	var sm := m as StandardMaterial3D
	parts.append({"node": n, "size": size,
		"color": sm.albedo_color if sm else Color.WHITE,
		"metal": sm != null and sm.metallic > 0.05})
	return n

## duel.gd make_actor() 几何原样 (棱角头/胸甲/骨盆/四肢/装备盒体, 无贴图),
## cfg 只换颜色与体宽/头型/装备件, 不换体系:
## armor/edge/cloth/dark/accent: Color; bulk: 体宽系数;
## crest: none/ridge/hat/hood/bun/horns/cap; pauldron: 肩甲边长(0=无);
## apron/pack/skirt/pouch: bool 装备件。
func make_actor(c: Dictionary) -> void:
	cfg = c
	bulk = float(c.get("bulk", 1.0))
	var armor := _mat(c.get("armor", Color("#5d7a71")))
	var edge := _mat(c.get("edge", Color("#afb4a9")), 0.55)
	var dark := _mat(c.get("dark", Color("#303b3c")))
	var cloth := _mat(c.get("cloth", Color("#39423f")))
	var accent := _mat(c.get("accent", Color("#84c4bd")), 0.3)
	var b := 0.75 + 0.25 * bulk # 体宽差异收敛, 强壮者不横向膨胀成方块
	torso_m = _box(Vector3(.34 * b, .40, .22), armor)
	chest_m = _box(Vector3(.31 * b, .26, .045), edge)
	pelvis_m = _box(Vector3(.29 * b, .18, .21), cloth)
	head_m = _box(Vector3(.19, .25, .20), dark) # 头高0.25 = 总高1.78/7.1
	visor_m = _box(Vector3(.165, .045, .028), accent)
	belt_m = _box(Vector3(.31 * b, .08, .23), dark)
	for i in range(8):
		segments.append(_box(Vector3.ONE, cloth if i % 2 == 0 else armor))
	for i in range(2):
		hands.append(_box(Vector3(.085, .11, .09), dark))
		boots.append(_box(Vector3(.125, .10, .25), dark))
	abdomen_m = _box(Vector3(.26 * b, .22, .19), cloth)
	neck_m = _box(Vector3(.08, .12, .08), dark)
	for j in range(12):
		var dim := Vector3(.085, .085, .085) if j % 6 in [0, 1, 3, 4] else Vector3(.068, .068, .068) # 关节弱化: 小于肢段宽, 藏进段内
		joints.append(_box(dim, dark))
	for j in range(2):
		toes.append(_box(Vector3(.115, .07, .11), dark))
		fingers.append(_box(Vector3(.075, .06, .075), cloth))
	# 头型件 (头部轮廓区分角色, 同盒体体系)
	match str(c.get("crest", "none")):
		"ridge": # 盔脊: 主角/守卫
			crest_m = _box(Vector3(.04, .07, .26), edge)
		"hat": # 宽檐帽: 农夫/新手匪徒
			crest_m = _box(Vector3(.34, .03, .34), cloth)
			crest2_m = _box(Vector3(.20, .10, .20), cloth)
		"hood": # 兜帽后片: 拾荒/流浪
			crest_m = _box(Vector3(.23, .27, .06), cloth)
		"bun": # 发髻+后发片: 女性 NPC/队友
			crest_m = _box(Vector3(.11, .11, .11), dark)
			crest2_m = _box(Vector3(.17, .30, .05), dark)
		"horns": # 角盔横梁: 匪徒头目
			crest_m = _box(Vector3(.38, .05, .07), edge)
		"cap": # 软帽: 工人/厨师/商人
			crest_m = _box(Vector3(.22, .07, .22), cloth)
			crest2_m = _box(Vector3(.17, .025, .12), cloth)
	var pd := float(c.get("pauldron", 0.0))
	if pd > 0.0:
		for i in range(2):
			pauldrons.append(_box(Vector3(pd * 0.78, pd * 0.48, pd * 0.82), edge)) # 肩甲弱化, 不再双肩大方块
	if bool(c.get("apron", false)):
		apron_m = _box(Vector3(.27 * b, .44, .035), cloth)
	if bool(c.get("pack", false)):
		pack_m = _box(Vector3(.27 * b, .38, .14), cloth)
	if bool(c.get("skirt", false)):
		skirt_m = _box(Vector3(.32 * b, .50, .045), cloth)
	if bool(c.get("pouch", false)):
		pouch_m = _box(Vector3(.12, .14, .08), dark)

## duel.gd limb() 原样: 盒体段拉伸对齐两关节 (段长随关节距, 不拉骨骼)
func limb(n: MeshInstance3D, a: Vector3, b: Vector3, w: float, d: float) -> void:
	# 段两端各延 0.028 包住弱化后的关节块, 肢体连续不断节 (弯折处不外刺)
	var dir := (b - a).normalized() if a.distance_to(b) > .001 else Vector3.DOWN
	var a2 := a - dir * .028
	var b2 := b + dir * .028
	n.position = (a2 + b2) * .5
	n.scale = Vector3(w, a2.distance_to(b2), d)
	n.quaternion = Quaternion(Vector3.UP, dir)

## duel.gd ik_two() 原样: 双骨解析 IK, 肘/膝按 pole 弯, 骨长固定不拉伸。
## 关节位已由 48 招姿态给出, IK 用于手掌贴握柄的腕部修正校验。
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

## duel.gd apply_arm() 原样 (i=0 右臂 i=1 左臂)
func apply_arm(i: int, shoulder: Vector3, elbow: Vector3, wrist: Vector3, direction: Vector3, holding: bool) -> void:
	limb(segments[4 + i * 2], shoulder, elbow, .105 * (0.75 + 0.25 * bulk), .105)
	limb(segments[5 + i * 2], elbow, wrist, .088, .09) # 前臂略细于上臂, 匀称渐收
	joints[i * 6].position = shoulder
	joints[i * 6 + 1].position = elbow
	joints[i * 6 + 2].position = wrist
	hands[i].position = wrist
	hands[i].basis = Basis.looking_at(direction.normalized(), Vector3.UP, true)
	fingers[i].position = wrist + hands[i].basis * Vector3(0, -.04, .032)
	fingers[i].basis = hands[i].basis * Basis.from_euler(Vector3(-.90 if holding else -.20, 0, 0))
	if i < pauldrons.size():
		pauldrons[i].position = shoulder + Vector3(0, .035, 0)
		pauldrons[i].basis = Basis.looking_at((elbow - shoulder).normalized(), Vector3.UP, true) \
			if shoulder.distance_to(elbow) > .001 else Basis.IDENTITY

func _lp(root_inv: Transform3D, n: Node3D) -> Vector3:
	return root_inv * n.global_position

func _lb(root_inv: Transform3D, n: Node3D) -> Basis:
	return (root_inv.basis * n.global_transform.basis).orthonormalized()

## pose_actor(): 读现有战斗系统关节节点, 摆 Low Poly 盒体。
## f 为 Fighter (duck-typed, 避免与 main.gd 循环引用)。
## 左手持械按武器: 双手剑(1)/长矛(5) 双手握柄, 双匕(4) 左匕,
## 剑盾(3) 左手盾; 太刀(0)/单手剑(2) 左手空。收纳时双手空。
func pose_actor(f: Node3D) -> void:
	if segments.is_empty():
		return
	var inv: Transform3D = f.visual_root.global_transform.affine_inverse()
	var hip := _lp(inv, f.hips)
	var torso_basis := _lb(inv, f.torso)
	var chest_pos := _lp(inv, f.torso) + torso_basis * Vector3(0, .30, 0)
	var head_basis := _lb(inv, f.head)
	var head_pos := _lp(inv, f.head) + head_basis * Vector3(0, .02, .01) # 头心≈1.66, 顶≈1.78 七头身
	pelvis_m.position = hip
	pelvis_m.basis = Basis.from_euler(Vector3(0, torso_basis.get_euler().y * .45, 0))
	belt_m.position = hip + Vector3(0, .085, 0)
	belt_m.basis = pelvis_m.basis
	abdomen_m.position = hip.lerp(chest_pos, .49)
	abdomen_m.basis = torso_basis
	torso_m.position = chest_pos
	torso_m.basis = torso_basis
	chest_m.position = chest_pos + torso_basis * Vector3(0, .025, .125)
	chest_m.basis = torso_basis
	neck_m.position = _lp(inv, f.head) + head_basis * Vector3(0, .01, 0)
	neck_m.basis = head_basis
	head_m.position = head_pos
	head_m.basis = head_basis
	visor_m.position = head_pos + head_basis * Vector3(0, .02, .105)
	visor_m.basis = head_basis
	if crest_m:
		match str(cfg.get("crest", "none")):
			"ridge":
				crest_m.position = head_pos + head_basis * Vector3(0, .145, -.01)
			"hat":
				crest_m.position = head_pos + head_basis * Vector3(0, .105, 0)
				if crest2_m:
					crest2_m.position = head_pos + head_basis * Vector3(0, .165, 0)
					crest2_m.basis = head_basis
			"hood":
				crest_m.position = head_pos + head_basis * Vector3(0, -.01, -.12)
			"bun":
				crest_m.position = head_pos + head_basis * Vector3(0, .13, -.09)
				if crest2_m:
					crest2_m.position = head_pos + head_basis * Vector3(0, -.08, -.12)
					crest2_m.basis = head_basis
			"horns":
				crest_m.position = head_pos + head_basis * Vector3(0, .10, 0)
			"cap":
				crest_m.position = head_pos + head_basis * Vector3(0, .125, 0)
				if crest2_m:
					crest2_m.position = head_pos + head_basis * Vector3(0, .09, .145)
					crest2_m.basis = head_basis
		crest_m.basis = head_basis
	if apron_m:
		apron_m.position = chest_pos + torso_basis * Vector3(0, -.28, .13)
		apron_m.basis = torso_basis
	if pack_m:
		pack_m.position = chest_pos + torso_basis * Vector3(0, -.02, -.185)
		pack_m.basis = torso_basis
	if skirt_m:
		skirt_m.position = hip + pelvis_m.basis * Vector3(0, -.26, -.13)
		skirt_m.basis = pelvis_m.basis * Basis.from_euler(Vector3(.10, 0, 0))
	if pouch_m:
		pouch_m.position = hip + pelvis_m.basis * Vector3(.185 * bulk, .02, .07)
		pouch_m.basis = pelvis_m.basis
	# 双臂: 肩=arm 节点 肘=fore 节点 腕=hand 节点; 持械手方向沿武器刃向(+Y)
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
	# 双腿: 髋=leg 节点 膝=shin 节点 踝=foot 节点 (duel 序 i=0 右 i=1 左)
	var legs := [[f.leg_r, f.shin_r, f.foot_r], [f.leg_l, f.shin_l, f.foot_l]]
	for i in range(2):
		var h := _lp(inv, legs[i][0])
		var knee := _lp(inv, legs[i][1])
		var ankle := _lp(inv, legs[i][2])
		limb(segments[i * 2], h, knee, .135 * (0.75 + 0.25 * bulk), .135)
		limb(segments[i * 2 + 1], knee, ankle, .105, .11) # 小腿略细于大腿
		joints[i * 6 + 3].position = h
		joints[i * 6 + 4].position = knee
		joints[i * 6 + 5].position = ankle
		var foot_basis := _lb(inv, legs[i][2])
		var boot := ankle + foot_basis * Vector3(0, -.04, .05)
		boots[i].position = boot
		boots[i].basis = foot_basis
		toes[i].position = boot + foot_basis * Vector3(0, -.012, .14)
		toes[i].basis = foot_basis
