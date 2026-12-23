extends RefCounted
## P3-1/P3-2 非线性对话系统: 独立 DialogueManager。
## 加载 chapter_01 原始 JSON (manifest + dialogue/*.json, 269 节点全量加载),
## P3-2 接入诊所/集市/商铺/旅館/酒吧不依赖战斗招募护送的节点;
## 跨地点选项不传送: 结束会话生成日志目标, 玩家走过去在目标 NPC 处续接。
## 文本不重写: lines/choices 原样呈现。条件/效果/检定按剧本 README 运行规则。
## 与 main.gd 接口: host 提供 dlg_money()/dlg_add_money()/dlg_can()/dlg_action()/
## dlg_bag_has()/dlg_log(); 本类只管节点/分支/状态机/事务幂等。

const BASE := "res://narrative/chapter_01/"
const FILES := ["01_clinic", "02_market", "03_shops", "04_hotel", "05_bar",
	"06_factions", "07_exploration", "08_street_events", "09_resolution"]
# P3-2 已接子集: 诊所/集市摊位/商铺/旅館/酒吧非战斗非招募节点。
# P3-3 追加: alley_ 武器店前广场争端战斗任务 + defeat_ 战败诊所续接。
# P3-4A 追加跨地点链: cart_/qin_ (西支路) + gang_ (西街) +
# ruin_/wansheng_ (西南废楼探索), 共47新节点 (125->172)。
# P3-4B 追加仓库/守卫链: warehouse_ (21) + guard_ (11) = 32新节点
# (172->204)。
# P3-4C 第一章结算: gang/guard 结算前置 (4) + assembly_ (18) +
# end_ (6) + after_ (6) = 34新节点 (204->238), 原文结局不改写。
# P5-1 首位队友: bar_recruit + sang_ (4) 接入 (试用/正式€45/拒绝),
# 共 +5 节点 (238->243)。未接: 护送 escort_ (10)/第二位招募
# zhong_/musician_recruit/salvage/start_gate/street_/night_ 等
# 依赖未实现系统节点 (选项禁用不泄露不模拟)。
const CONNECTED_PREFIXES := ["clinic_", "market_", "stall_", "pawn_", "repair_",
	"weapon_", "hotel_", "bar_", "ling_", "musician_", "alley_", "defeat_",
	"cart_", "qin_", "gang_", "ruin_", "wansheng_",
	"warehouse_", "guard_", "assembly_", "end_", "after_", "sang_"]
# 已接入的战斗模板 (其余 encounter 选项仍禁用未开放, 不伪造结果)
const CONNECTED_ENCOUNTERS := ["alley_brawl", "cart_thugs",
	"ruin_scavengers", "ruin_cleanup", "warehouse_guards",
	"assembly_intruders"]
# P3-4C 结算动作 (一次性, host 记录结算状态/事件/目标清理)
const CONNECTED_ACTIONS := ["resolve_joint", "resolve_gang",
	"resolve_guard", "resolve_sale", "resolve_burn", "resolve_delay",
	"recruit_sang_trial", "recruit_sang"]
const CONNECTED_EXCLUDE := ["musician_recruit", "musician_join",
	"escort_brief", "salvage_brief"]
# 节点归属 NPC trigger (跨地点判定: 目标归属 != 当前会话 NPC 即跨地点)
const OWNER_RULES := [
	["clinic_", "npc:doctor"], ["market_", "npc:hong"],
	["stall_bbq", "npc:bbq"], ["stall_drinks", "npc:drinks"],
	["stall_grocery", "npc:grocery"], ["stall_trade", "npc:grocery"],
	["stall_liquor", "npc:liquor"], ["stall_supply", "npc:supply"],
	["pawn_", "npc:pawn"], ["repair_", "npc:repair"],
	["weapon_", "npc:weapon"], ["hotel_", "npc:hotel"],
	["ling_", "npc:ling"], ["musician_", "npc:musician"],
	["alley_", "region:alley_brawl"], ["defeat_", "npc:doctor"],
	["cart_", "region:cart"], ["qin_", "npc:qin"], ["gang_", "npc:gang"],
	["ruin_scavs", "npc:liao"], ["ruin_liao", "npc:liao"],
	["ruin_missing", "npc:liao"], ["ruin_deal", "npc:liao"],
	["wansheng_", "npc:wansheng"], ["ruin_", "region:ruin"],
	["warehouse_", "npc:warehouse_guard"],
	["gang_ledger", "npc:gang"], ["gang_witness", "npc:gang"],
	["guard_ledger", "npc:guard"], ["guard_witness", "npc:guard"],
	["guard_", "npc:guard"],
	["after_joint", "npc:doctor"], ["after_gang", "npc:hong"],
	["after_guard", "npc:hotel"], ["after_sale", "npc:pawn"],
	["after_burn", "npc:bar"], ["after_delay", "region:assembly"],
	["assembly_", "region:assembly"], # end_ 无归属: 在触发结算的会话内收束
	["sang_", "npc:sang"], ["bar_recruit", "npc:bar"],
	["bar_", "npc:bar"]]
# 可重复执行的白名单动作 (交易/治疗/饮食类, README: 显式可重做)
const REPEATABLE_ACTIONS := ["clinic_heal", "clinic_credit", "pay_clinic_debt",
	"show_debt", "meal", "drink", "drink_alcohol", "bandage",
	"trade_grocery", "trade_pawn", "trade_repair", "trade_weapon",
	"hotel_sleep"]

var host: Node = null # main.gd
var nodes := {} # id -> node Dictionary (269)
var entry_rules: Array = []
var rng := RandomNumberGenerator.new()

# ---- 对话持久状态 (进存档) ----
var flags := {} # id -> true
var quest_items := {} # id -> count (唯一任务物品 <=1)
var relationships := {} # npc -> int [-10,10]
var skill_ranks := {"observe": 1, "street": 1, "tech": 1, "empathy": 1}
var applied_choices := {} # choice.id -> true (一次性事务幂等)
var checked_choices := {} # choice.id -> {"rank":int,"result":bool} 检定记录防刷
var read_nodes := {} # node.id -> true
var history: Array = [] # [{speaker,text}] 已读历史可回滚 (上限200)

# ---- 会话状态 ----
var current_id := ""
var current_trigger := "" # 当前会话 NPC trigger
var pending_node := "" # 未结束/跨地点待续接节点 (进存档)
var pending_trigger := "" # 待续接 NPC trigger (进存档)
var last_check := {} # 最近一次检定 {skill,roll,rank,dc,success}

func _init(p_host: Node) -> void:
	host = p_host
	rng.seed = 20261222
	load_all()

func load_all() -> void:
	nodes.clear()
	for f in FILES:
		var path: String = BASE + "dialogue/" + f + ".json"
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			push_warning("DialogueManager: missing " + path)
			continue
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		file.close()
		if parsed is Dictionary:
			for n in parsed.get("nodes", []):
				nodes[str(n.get("id", ""))] = n
	var mf := FileAccess.open(BASE + "manifest.json", FileAccess.READ)
	if mf:
		var man: Variant = JSON.parse_string(mf.get_as_text())
		mf.close()
		if man is Dictionary:
			entry_rules = man.get("entry_rules", [])
			var init: Dictionary = man.get("initial_state", {})
			for fl in init.get("flags", []):
				flags[str(fl)] = true
			var sr: Dictionary = init.get("skill_ranks", {})
			for k in sr.keys():
				skill_ranks[str(k)] = int(sr[k])

func node_count() -> int:
	return nodes.size()

func connected_count() -> int:
	var n := 0
	for id in nodes.keys():
		if node_connected(str(id)):
			n += 1
	return n

func node_connected(id: String) -> bool:
	if id == "END":
		return true
	if id in CONNECTED_EXCLUDE:
		return false
	for pre in CONNECTED_PREFIXES:
		if id.begins_with(pre):
			return true
	return false

func node_owner(id: String) -> String:
	for rule in OWNER_RULES:
		if id.begins_with(str(rule[0])):
			return str(rule[1])
	return ""

# ---- 条件 ----
func has_id(id: String) -> bool:
	if flags.has(id):
		return true
	if int(quest_items.get(id, 0)) > 0:
		return true
	return host != null and host.dlg_bag_has(id)

func eval_condition(cond: String) -> bool:
	if cond.begins_with("has:"):
		return has_id(cond.trim_prefix("has:"))
	if cond.begins_with("lacks:"):
		return not has_id(cond.trim_prefix("lacks:"))
	if cond.begins_with("any:"):
		for part in cond.trim_prefix("any:").split(","):
			if has_id(part.strip_edges()):
				return true
		return false
	if cond.begins_with("money:"):
		return host != null and host.dlg_money() >= int(cond.trim_prefix("money:"))
	if cond.begins_with("can:"):
		return host != null and host.dlg_can(cond.trim_prefix("can:"))
	if cond.begins_with("result:"):
		# P3-3: result:<encounter>:<win|retreat|loss> 只认 host 记录的
		# 实际战斗结果, 玩家不能点选结果 (不匹配的分支直接隐藏)
		var parts := cond.split(":")
		if parts.size() == 3 and host != null and host.has_method("dlg_result"):
			return host.dlg_result(parts[1], parts[2])
		return false
	return false

func conditions_met(choice: Dictionary) -> bool:
	for c in choice.get("conditions", []):
		if not eval_condition(str(c)):
			return false
	return true

# 选项可见性: 条件不满足隐藏 (不泄露未解锁文本);
# 已接子集外目标/未实现动作/检定已失败(同档) 显示禁用+原因 (文本已在已读节点内)
func choice_state(choice: Dictionary) -> Dictionary:
	if not conditions_met(choice):
		return {"visible": false, "enabled": false, "reason": ""}
	var to := str(choice.get("to", "END"))
	if not node_connected(to):
		return {"visible": true, "enabled": false, "reason": "（后续区域，未开放）"}
	for e in choice.get("effects", []):
		var es := str(e)
		if es.begins_with("action:"):
			var act := es.trim_prefix("action:")
			if not (act in REPEATABLE_ACTIONS or act in CONNECTED_ACTIONS):
				return {"visible": true, "enabled": false, "reason": "（未开放）"}
		if es.begins_with("encounter:"):
			if not (es.trim_prefix("encounter:") in CONNECTED_ENCOUNTERS):
				return {"visible": true, "enabled": false, "reason": "（未开放）"}
	if choice.has("check"):
		var cid := str(choice.get("id", ""))
		var rec: Dictionary = checked_choices.get(cid, {})
		var skill := str(choice["check"].get("skill", ""))
		if not rec.is_empty() and not bool(rec.get("result", false)) \
				and int(rec.get("rank", 0)) >= int(skill_ranks.get(skill, 1)):
			return {"visible": true, "enabled": false,
				"reason": "（检定已失败，提升能力后可重试）"}
	return {"visible": true, "enabled": true, "reason": ""}

func visible_choices(node: Dictionary) -> Array:
	var out: Array = []
	for c in node.get("choices", []):
		var st := choice_state(c)
		if st["visible"]:
			var to := str(c.get("to", "END"))
			out.append({"choice": c, "enabled": st["enabled"],
				"reason": st["reason"],
				"cross": to if node_connected(to) and to != "END" \
					and node_owner(to) != "" \
					and node_owner(to) != current_trigger else ""})
	return out

# ---- 入口: 同 trigger 优先更具体(有条件)/一次性, 再通用 ----
func entry_node(trigger: String) -> String:
	# 续接未结束/跨地点节点: 在对应 NPC 处优先恢复原节点, 不重置
	if pending_node != "" and pending_trigger == trigger \
			and node_connected(pending_node) and nodes.has(pending_node):
		return pending_node
	var best := ""
	var best_score := -1
	for r in entry_rules:
		if str(r.get("trigger", "")) != trigger:
			continue
		var node_id := str(r.get("node", ""))
		if not node_connected(node_id):
			continue
		var ok := true
		for c in r.get("conditions", []):
			if not eval_condition(str(c)):
				ok = false
				break
		if not ok:
			continue
		if bool(r.get("once", false)) and flags.has(str(r.get("once_flag", ""))):
			continue
		var score := (r.get("conditions", []) as Array).size() * 2 \
			+ (1 if bool(r.get("once", false)) else 0)
		if score > best_score:
			best_score = score
			best = node_id
	return best

func mark_entry_shown(trigger: String, node_id: String) -> void:
	for r in entry_rules:
		if str(r.get("trigger", "")) == trigger \
				and str(r.get("node", "")) == node_id \
				and bool(r.get("once", false)):
			flags[str(r.get("once_flag", ""))] = true

# ---- 会话 ----
func start(node_id: String, trigger := "") -> Dictionary:
	current_id = node_id
	current_trigger = trigger if trigger != "" else node_owner(node_id)
	if pending_node == node_id:
		pending_node = ""
		pending_trigger = ""
	return show_node(node_id)

# 中途离开: 保存未结束节点, 回对应 NPC 续接
func suspend() -> void:
	if current_id != "" and node_connected(current_id):
		pending_node = current_id
		pending_trigger = current_trigger
	current_id = ""
	current_trigger = ""

func show_node(node_id: String) -> Dictionary:
	current_id = node_id
	var node: Dictionary = nodes.get(node_id, {})
	read_nodes[node_id] = true
	for l in node.get("lines", []):
		history.append({"speaker": str(l.get("speaker", "")),
			"text": str(l.get("text", ""))})
	while history.size() > 200:
		history.pop_front()
	return node

func current_node() -> Dictionary:
	return nodes.get(current_id, {})

# 选择事务: 重新检查条件/费用/目标; 失败不扣费不写状态。
# 返回 {ok, to, check:{...}|{}, error}
func choose(choice: Dictionary) -> Dictionary:
	if not conditions_met(choice):
		return {"ok": false, "error": "条件已变化"}
	var st := choice_state(choice)
	if not st["enabled"]:
		return {"ok": false, "error": str(st["reason"])}
	var cid := str(choice.get("id", ""))
	var to := str(choice.get("to", "END"))
	# 检定: d12+rank vs dc; 失败仅进 fail, 无成功效果; 记录防刷
	if choice.has("check"):
		var chk: Dictionary = choice["check"]
		var skill := str(chk.get("skill", ""))
		var rank := int(skill_ranks.get(skill, 1))
		var roll := rng.randi_range(1, 12)
		var success := roll + rank >= int(chk.get("dc", 99))
		last_check = {"skill": skill, "roll": roll, "rank": rank,
			"dc": int(chk.get("dc", 99)), "success": success}
		checked_choices[cid] = {"rank": rank, "result": success}
		if not success:
			var fail_to := str(chk.get("fail", "END"))
			if fail_to != "END" and nodes.has(fail_to):
				show_node(fail_to)
			else:
				current_id = ""
			return {"ok": true, "to": fail_to, "check": last_check}
	# 效果预检 (事务): consume 足量 / 负金每次重新查余额
	# (购买/餐饮/服务可重复, 绝不因已选过而免费; 幂等只限
	# 一次性任务奖励/正金/flag/关系变化)
	var already := applied_choices.has(cid)
	var repeatable := false
	var total_cost := 0
	for e in choice.get("effects", []):
		var es := str(e)
		if es.begins_with("action:") \
				and es.trim_prefix("action:") in REPEATABLE_ACTIONS:
			repeatable = true
		if es.begins_with("money:"):
			var amt := int(es.trim_prefix("money:"))
			if amt < 0:
				total_cost += -amt
	if total_cost > 0 and host != null and host.dlg_money() < total_cost:
		return {"ok": false, "error": "欧元不足"}
	for e in choice.get("effects", []):
		var es := str(e)
		if es.begins_with("consume:") and (repeatable or not already):
			var item := es.trim_prefix("consume:")
			if int(quest_items.get(item, 0)) <= 0 \
					and not (host != null and host.dlg_bag_has(item)):
				return {"ok": false, "error": "物品不足"}
	# 提交效果: 先执行可重复动作(失败不扣费), 再结算其余效果。
	# 负金(购买/服务费)每次扣; 一次性(flag/reward/正金/关系)幂等。
	for e in choice.get("effects", []):
		var es := str(e)
		if es.begins_with("action:"):
			var act := es.trim_prefix("action:")
			if host == null or not host.dlg_action(act):
				return {"ok": false, "error": "动作未能执行"}
	for e in choice.get("effects", []):
		var es := str(e)
		if es.begins_with("action:"):
			continue
		if already and not (es.begins_with("money:")
				and int(es.trim_prefix("money:")) < 0) \
				and not (repeatable and es.begins_with("consume:")):
			continue # 一次性效果不重复; 负金/可重复消耗每次结算
		if es.begins_with("flag:"):
			flags[es.trim_prefix("flag:")] = true
		elif es.begins_with("clear:"):
			flags.erase(es.trim_prefix("clear:"))
		elif es.begins_with("reward:"):
			var item := es.trim_prefix("reward:")
			quest_items[item] = 1 # 唯一任务物品最多1
			flags[item] = true
		elif es.begins_with("consume:"):
			var item := es.trim_prefix("consume:")
			if int(quest_items.get(item, 0)) > 0:
				quest_items.erase(item)
			elif host != null:
				host.dlg_bag_consume(item)
			flags.erase(item)
		elif es.begins_with("money:"):
			var amt := int(es.trim_prefix("money:"))
			if host != null:
				host.dlg_add_money(amt)
		elif es.begins_with("rel:"):
			var parts := es.split(":")
			if parts.size() == 3:
				var npc := parts[1]
				relationships[npc] = clampi(
					int(relationships.get(npc, 0)) + int(parts[2]), -10, 10)
	applied_choices[cid] = true
	# P3-3 开战: encounter 效果不进结果节点, 交 host 关对话生成任务敌人;
	# 结果节点 (to) 由实际战斗胜/撤/败自动触发时再打开
	for e2 in choice.get("effects", []):
		var es2 := str(e2)
		if es2.begins_with("encounter:"):
			current_id = ""
			current_trigger = ""
			pending_node = ""
			pending_trigger = ""
			return {"ok": true, "to": to, "check": {},
				"encounter": es2.trim_prefix("encounter:")}
	if to == "END":
		current_id = ""
		current_trigger = ""
		pending_node = ""
		pending_trigger = ""
		return {"ok": true, "to": to, "check": {}}
	var owner := node_owner(to)
	if owner != "" and current_trigger != "" and owner != current_trigger:
		# 跨地点: 不传送不远程对话。结束会话, 待续接节点存档,
		# host 生成日志目标, 玩家自己走过去在目标 NPC 处续接。
		pending_node = to
		pending_trigger = owner
		current_id = ""
		current_trigger = ""
		return {"ok": true, "to": to, "check": {}, "cross": owner}
	show_node(to)
	return {"ok": true, "to": to, "check": {}}

func end_session() -> void:
	suspend()

# ---- 存档 ----
func save_state() -> Dictionary:
	return {"flags": flags.keys(), "quest_items": quest_items,
		"relationships": relationships, "skill_ranks": skill_ranks,
		"applied": applied_choices.keys(), "checked": checked_choices,
		"read": read_nodes.keys(), "history": history,
		"pending_node": current_id if current_id != "" else pending_node,
		"pending_trigger": current_trigger if current_id != "" \
			else pending_trigger}

func load_state(d: Dictionary) -> void:
	if d.is_empty():
		return
	flags.clear()
	for f in d.get("flags", []):
		flags[str(f)] = true
	quest_items = (d.get("quest_items", {}) as Dictionary).duplicate()
	relationships = (d.get("relationships", {}) as Dictionary).duplicate()
	var sr: Dictionary = d.get("skill_ranks", {})
	for k in sr.keys():
		skill_ranks[str(k)] = int(sr[k])
	applied_choices.clear()
	for c in d.get("applied", []):
		applied_choices[str(c)] = true
	checked_choices = (d.get("checked", {}) as Dictionary).duplicate(true)
	read_nodes.clear()
	for n in d.get("read", []):
		read_nodes[str(n)] = true
	history = (d.get("history", []) as Array).duplicate(true)
	pending_node = str(d.get("pending_node", ""))
	pending_trigger = str(d.get("pending_trigger", ""))
	if not node_connected(pending_node):
		pending_node = ""
		pending_trigger = ""
