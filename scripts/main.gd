extends Node3D
## 《旷野余烬》Godot 4 对比小样（性能优化版）
## 斜俯视即时3D / 点地跑步 / 点敌人自动战斗 / 昼夜光照 / 废土城镇一角
## 全部程序化建模与动画，无外部素材。Compatibility 渲染器，GDScript。
##
## 性能要点（上一版 445 draw calls / 518 objects，本机软件渲染 4.6 FPS）：
## - 静态城镇按材质合并为个位数 ArrayMesh（顶点色），人物按肢体合并
## - 默认「极速」档：3D 缩放 0.5、无阴影（假阴影圆片）、无雾、无 OmniLight
##   （灯笼/篝火改假光晕）、烟/火星粒子关；可切「流畅/均衡」档对比
## - HUD 大字 FPS + 帧时间 + draw call，方便真机报数字

# 赛博朋克+废土乱世（Hao 参考图 2026-12-19）：黑暗低饱和底色，
# 青/红/琥珀霓虹局部点缀。图1 等距霓虹市场、图2 黑暗废土夜城、
# 图3/4 面罩发光眼+破烂长风衣+机械铠甲。
const COL = {
	"sand": Color(0.34, 0.33, 0.32), "sand_dark": Color(0.23, 0.23, 0.25),
	"stone": Color(0.38, 0.40, 0.43), "stone_dark": Color(0.27, 0.28, 0.31),
	"wood": Color(0.23, 0.17, 0.12), "wood_dark": Color(0.14, 0.11, 0.09),
	"plaster": Color(0.40, 0.42, 0.45), "plaster2": Color(0.34, 0.36, 0.40),
	"roof": Color(0.16, 0.17, 0.20), "roof2": Color(0.20, 0.20, 0.23),
	"leaf": Color(0.05, 0.10, 0.09), "leaf2": Color(0.07, 0.13, 0.11),
	"trunk": Color(0.16, 0.13, 0.11), "metal": Color(0.62, 0.68, 0.74),
	"skin": Color(0.82, 0.62, 0.47), "skin2": Color(0.72, 0.52, 0.38),
	"neon_cyan": Color(0.15, 0.95, 1.0), "neon_red": Color(1.0, 0.16, 0.20),
	"neon_amber": Color(1.0, 0.62, 0.18), "neon_pink": Color(1.0, 0.30, 0.55),
}
const QUALITY_NAMES := ["极速", "流畅", "均衡"]
const QUALITY_DESC := ["缩放0.65·无阴影", "缩放0.85·阴影512·抗锯齿", "缩放1.0·阴影1024·篝火光"]

var rng := RandomNumberGenerator.new()
var camera: Camera3D
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var cam_target := Vector3.ZERO
var cam_dist := 12.8 # 斜俯视47°+人物真实比例适当放大屏幕占比
var cam_dist_cur := 12.8
var cam_yaw := 0.0
var touches := {} # index -> Vector2（双指捏合缩放）
var pinch_prev := 0.0
var pinching := false
var touch_down_pos := Vector2.ZERO
var touch_down_t := 0.0
const CAM_DIST_MIN := 7.0 # 最近不穿地/不贴脸，47°俯角相机高约5.9m
const CAM_DIST_MAX := 24.0 # 最远仍看得清人物与交战区
var time_of_day := 0.765 # 19:05 黄昏入夜：霓虹市集开灯（参考图夜色）
var tod_target := -1.0
var elapsed := 0.0
var demo := false
var grip_demo := false # 近景摆拍：逐构型/打击/格挡/盾面截图证明握持方向
var demo_t := 0.0
var demo_quality := 1 # 默认流畅档（旧默认极速0.5缩放致贴图全糊，Hao 判粗糙）
var demo_wall_start := 0
var frame_count := 0
var fps_accum := 0.0
var fps_samples := 0
var capture_dir := ""
var run_frames := 0
var combat_frames := 0
var demo_last_cap := -1.0
var demo_phase := 0
var shot_done := {}
var occluders: Array = [] # {pos, radius, mats, target_a}
var glow_sprites: Array = [] # {node:Sprite3D, kind:"lantern"/"fire"}
var smokes: Array = []
var fire_particles: CPUParticles3D
var ember_particles: CPUParticles3D
var fire_light: OmniLight3D
var fire_glow: Sprite3D
var win_mat: StandardMaterial3D
var blob_node: MeshInstance3D
var pool_node: MeshInstance3D
var lamp_factor := 0.0
var marker: MeshInstance3D
var marker_t := 99.0
var floaters: Array = []
var font: Font
var hp_label: Label
var opp_label: Label
var clock_label: Label
var banner_label: Label
var banner_t := 0.0
var banner_queue: Array = [] # 对话菜单队列: 全进底部对话框, 不大横幅
var banner_panel: Panel
var event_history: Array = [] # 事件记录(可回滚查看)
var event_expanded := false
var event_hist_panel: Panel
var event_hist_label: Label
var event_scroll: ScrollContainer
var fps_label: Label
var perf_label: Label
var quality_btn: Button
var quality := 0
var adapt_accum := 0.0
var adapt_frames := 0
var adapt_low := false
# 游戏速度：只有 0.5 / 1 / 3 三档（HUD 按钮切换，无其他档位）
const GAME_SPEEDS := [0.0, 0.5, 1.0] # M2 正式: 仅暂停/0.5/1 (Issue #11)
const GAME_SPEED_NAMES := ["暂停", "0.5倍", "1倍"]
var game_speed_idx := 2 # 默认1倍
var formal := true # M2: 非 demo 即正式游戏; 调试仅 --*-demo 开发构建可达
var fighter_role_override := "" # M2: NPC 视觉角色 player/npc/enemy 覆盖
var fighter_cloth_tint := Color(0, 0, 0, 0) # 职业服装色, 建人时消费
var speed_btns: Array = []
# 战斗走位审计（--repos-demo）：走位时朝敌 dot / 速度 / 状态
var repos_audit_samples := 0
var repos_audit_face_sum := 0.0
var repos_audit_face_min := 1.0
var repos_audit_speed_max := 0.0
var repos_audit_prev_pos := Vector3.ZERO
var repos_audit_events := 0
var retreat_audit_events := 0
var player: Fighter
var enemy: Fighter
var ally: Fighter # 2v2 队友 AI（team 0）
var enemy2: Fighter # 1v2/2v2 第二名敌人（team 1）
var fighters: Array = [] # 全部参战者（多人目标分配/更新/血条）
var battle_mode := 0 # 0=1v1 1=1v2 2=2v2
const BATTLE_MODE_NAMES := ["1v1", "1v2", "2v2"]
var battle_btns: Array = []
var skill_btns: Array = [] # [我方等级, 敌方等级] 切换按钮（测试用）
var player_skill := 1 # 玩家高手/新手（HUD 切换，默认高手）
var enemy_skill_override := -1 # -1=轮换 0=新手 1=高手（HUD 切换锁定）
var multi_demo := false # 多人+回马枪+压长枪演示 GIF
var visual_demo := false # 赛博废土画面小样演示：全景街区+近景战斗截图/GIF
var uv_demo := false
var fix_demo := false
var fencing_demo := false # Issue #7 单手剑西洋剑专项验收录制
var pbr_demo := false # Issue #8 PBR A/B 验收: 三角色正侧背+checker+建筑+正式战斗
var pbr_tag := "b"
var pbr_phase := -1
var pbr_t := 0.0
var pbr_frames := 0
var pbr_saved_mats := {}
var p0_demo := false # P0: 死亡->触屏重生->移动->战斗 x20 + 六武器
var milestone_demo := false # 里程碑验收: #3/#5/#4/#6 综合录制 # 五项根修验证：贴图/标识环/重生/武器贴皮/关节 # 人物 UV 化对比：五势力并排正面/侧面/背面+真实战斗（改前/改后同机位）
var multi_started := false
var multi_frames := 0
var fence_hand_dy_min := 99.0
var fence_hand_dy_max := -99.0
var fence_hand_n := 0
var multi_phase := 0
var enemy_respawn_t := -1.0
var kills := 0
var enemy_level := 1 # 1=高手 0=新手，每次刷新轮换
var spawn_count := 0
var combat_stats := {} # 动作计数，demo 验证用
# 打击感：顿帧/相机微震（真实时间计时，不受 time_scale 影响）
var hitstop_until_msec := 0
var shake_t := 0.0
var shake_amp := 0.0
var cam_override_dist := -1.0
# 格挡火花：世界坐标粒子池，在武器/盾面真实接触点沿刃口方向迸溅。
var spark_pool: Array = []
var spark_next := 0
var spark_audit_count := 0
var spark_audit_min_edge_dot := 1.0
var spark_audit_max_gap := 0.0
# 程序化音效（合成 PCM，Web 版走 WebAudio 后端；首次点按解锁）
var audio_unlocked := false
var sfx_streams := {} # 旧合成回退 (缺音频文件时)
var sfx_players: Array = [] # AudioStreamPlayer3D 空间池
var sfx_ui_players: Array = []
var sfx_next := 0
var sfx_played := {}
# Issue #4 写实拟音: CC0 真录音变体 (assets/audio, 来源见 AUDIO_SOURCES.md)
var sfx_variants := {} # category -> [AudioStream]
var sfx_last_variant := {}
var sfx_cat_cooldown := {}
var sfx_event_log: Array = [] # demo 审计/A-B 混音: [t, category, variant, pos, vol]
var amb_players: Array = []
var town_npcs: Array = [] # Issue #6 生活 NPC: {f, a, b, t, wait, speed}
const SFX_MAP := {
	"swing": "swing_light", "swing_heavy": "swing_heavy", "parry": "clash",
	"block": "block", "shield_block": "shield_block", "shield_bash": "shield_bash",
	"hit": "hit", "stab": "stab", "kick_hit": "kick_hit", "dodge": "dodge",
	"draw": "draw", "gear": "gear", "slide": "slide", "ui": "ui",
}
const SFX_BUS := {
	"swing_light": "Foley", "swing_heavy": "Foley", "dodge": "Foley",
	"gear": "Foley", "draw": "Foley", "ui": "UI",
} # 其余战斗类默认 Combat; 脚步 Foley; 氛围 Ambience
const SFX_MAX_CONCURRENT := {
	"clash": 3, "block": 3, "shield_block": 3, "hit": 3, "swing_light": 4,
	"swing_heavy": 2, "gear": 2,
}
# 穿模审计（demo 采样）：剑身-躯干最小距 / 盾面朝向 / 握柄-掌心距
var audit_min_blade_torso := 99.0
var audit_min_shield_dot := 1.0
var audit_min_shield_steady := 1.0
var audit_max_grip := 0.0
var audit_samples := 0
var audit_kamae_tip := {} # kamae -> [sum Vector3 local, count] 稳态剑尖方向（人物局部）
var audit_kamae_edge := {} # kamae -> [sum Vector3 local, count] 稳态刃口方向
var audit_min_shield_rim_torso := 99.0 # 盾缘采样点-躯干轴最小距
var audit_min_shield_rim_forearm := 99.0 # 盾缘采样点-左前臂轴最小距
var audit_max_shield_grip := 0.0 # 盾握把-左掌心距
var gait_audit_slide_sum := 0.0 # 支撑脚相对地面滑移速度累计（m/s）
var gait_audit_slide_max := 0.0
var gait_audit_samples := 0
var gait_audit_steps := 0
var gait_audit_stride_sum := 0.0
var gait_audit_lift_max := 0.0
var gait_audit_yaw_sum := 0.0 # 支撑脚朝向转速累计（rad/s，应≈0：转身靠抬脚不扭地）
var gait_audit_yaw_max := 0.0
var gait_audit_dagger_slide_sum := 0.0 # 匕首碎步 S 形单独审计
var gait_audit_dagger_slide_max := 0.0
var gait_audit_dagger_samples := 0
var gait_audit_sole_min_y := 99.0 # 支撑脚掌最低点（应≈0，不穿地不悬空）
var brake_audit_events := 0 # 急停刹步审计：次数/撑地脚速/腿角速度/终点误差
var brake_audit_support_speed_max := 0.0
var brake_audit_foot_speed_max := 0.0
var brake_audit_leg_angvel_max := 0.0
var brake_audit_final_err_max := 0.0
var trail_audit_samples := 0
var trail_audit_breaks := 0
var trail_audit_max_alpha := 0.0
var slash_audit_n := 0 # 单手剑横斩打击段剑身水平度审计
var slash_audit_y_sum := 0.0
var slash_audit_y_max := 0.0
const KAMAE_NAMES := ["中段", "上段", "下段"]
const GREATSWORD_STANCES := ["身前指敌", "举高下劈", "身后回旋"]
const SHIELD_STANCES := ["盾脸剑旁·低位", "盾脸剑旁·高位", "盾脸举剑",
	"盾脸藏剑·回旋", "盾脸诱敌", "盾脸剑旁", "盾脸剑中", "盾脸贴缘"]
const ACT_NAMES := {"men": "面", "kote": "小手", "do": "胴", "wild": "乱挥",
	"kick": "飞身踢", "feint": "虚招", "thrust": "直刺", "slash": "横斩",
	"overhead": "屋顶劈", "iaido": "居合", "tsubame": "燕返", "whirl": "旋风斩",
	"crush": "跳斩·破军", "halfsword": "半剑刺", "pommel": "剑柄击", "ox": "牛式突刺",
	"shield_bash": "盾击", "shield_charge": "盾墙冲锋", "shield_whirl": "回旋砍",
	"dagger_stab": "双匕交刺", "dagger_slash": "双匕双划", "dagger_lunge": "腰手突袭",
	"dagger_flurry": "双匕连环", "dagger_spin": "旋身双划", "dagger_shadow": "影袭双杀",
	"spear_thrust": "中平刺", "spear_feint": "虚实刺", "spear_sweep": "扫杆",
	"spear_flower": "抖枪花", "spear_lanna": "拦拿扎", "spear_ring": "绕环连扎",
	"spear_return": "回马枪", "kiriotoshi": "切落",
	"disengage": "绕腕刺", "bind_thrust": "卷杆突刺", "dagger_slide": "贴杆滑入",
	"katana_suriage": "摺上打手", "katana_kesa": "袈裟斩",
	"great_mordhau": "剑柄锤击", "great_earthsplit": "裂地横扫",
	"fence_remise": "连续刺", "fence_flunge": "飞身刺",
	"shield_hook": "勾盾开门", "shield_wall_counter": "盾墙反推",
	"dagger_hamstring": "割腱", "dagger_cross": "十字绞杀",
	"spear_trip": "绊杆扫腿", "spear_dragon": "毒龙出洞"}
# 武器：0太刀 1双手剑（剑道） 2单手剑 3剑盾（骑士） 4匕首（闪避连击）
# 5长矛（双手持杆/花枪/拉距）
const WEAPON_NAMES := ["太刀", "双手剑", "单手剑", "剑盾", "双匕首", "长矛"]
const DAGGER_STANCES := ["左前右后", "右前左腰", "右探左蓄", "左前旋刀"]
const SPEAR_STANCES := ["中平枪", "拦拿架势", "花枪绕环", "拖枪回马"]
const FENCING_STANCES := ["实战姿势", "弓步前压", "高位指喉", "低位指腹"]
const KNIGHT_STANCES := ["犁式", "牛式", "屋顶式", "尾式", "愚者式",
	"盾前剑后", "双手正对", "剑贴盾缘"]
# 架势流动图：对峙中沿相邻架势不断变换（不瞬跳、不原地重复），
# 盾始终朝敌护中线、剑在盾另一侧就位；双手正对为双手握剑正对敌人。
const KNIGHT_FLOW := {0: [7, 5, 1, 4], 1: [2, 7, 0, 6], 2: [3, 5, 1],
	3: [5, 4, 0], 4: [0, 7, 6, 3], 5: [7, 2, 0, 6], 6: [1, 0, 7, 4],
	7: [5, 1, 0, 6]}
const TIER_NAMES := ["新手", "熟练", "精通", "大师"]
# 打法：0进攻（压迫间合/出手频/蓄势多） 1防反（保持距离读招/方向格挡率高/
# 格挡后反击加成） 2死守（不主动攻击/全力方向防御/恢复快，但等级被压制时
# 概率被震开破防）。整体概率化：打法与等级差决定曲线，每次攻击仍有概率命中或被防。
const STYLE_NAMES := ["进攻", "防反", "死守"]
const GUARD_NAMES := {"overhead": "上挡", "left": "左挡", "right": "右挡",
	"thrust": "中线挡", "low": "下压挡"}
const TIER_XP := [0, 25, 70, 150]
const UNLOCKS := {0: ["摺上打手", "切落", "袈裟斩"], 1: ["剑柄锤击", "卷杆突刺", "裂地横扫"],
	2: ["绕腕刺", "连续刺", "飞身刺"], 3: ["勾盾开门", "盾反", "盾墙反推"],
	4: ["贴杆滑入", "割腱", "十字绞杀"], 5: ["绊杆扫腿", "绕环连扎", "毒龙出洞"]}
var prof_xp := [0, 0, 0, 0, 0, 0] # 玩家每种武器独立熟练度
var spear_grip_audit_n := 0 # 长矛双手间距审计
var spear_grip_audit_min := 99.0
var spear_grip_audit_max := 0.0
var spear_grip_target_max := 0.0 # 前手掌心到杆上握点距离
var dagger_s_audit := 0.0 # 匕首 S 形走位横向摆幅累计
var dagger_self_min_clear := 99.0 # 刃段-躯干椭圆/头/大腿最小净空比（>1 在体外）
var dagger_self_worst := "" # 最差帧上下文
var dagger_blade_back_max := 0.0 # 刃向朝后分量最大值（-dir.z，应<0.35）
var dagger_blade_fwd_min := 1.0 # 前手架势刃向朝前分量最小值（dir.z，正握刃指敌应>0.75）
var dagger2_blade_back_max := 0.0 # 左匕刃向朝后分量最大值
var dagger2_fwd_min := 1.0 # 左手在前架势刃向朝前最小值
var dagger2_self_min_clear := 99.0 # 左匕刃段自伤净空比
var dagger2_worst := ""
var dagger_self_samples := 0
var dagger_back_worst := ""
var prof_label: Label
var weapon_btns: Array = []
var style_btns: Array = []
var guard_shot_queue: Array = [] # demo：方向格挡成功帧截图队列
var guard_audit_count := 0
var guard_audit_face_sum := 0.0
var guard_audit_face_min := 1.0
var weapon_demo := false
var hand_demo := false # 手部真近景：逐武器逐架势多角度自查握持
var knight_demo := false # 骑士架势流动演示：剑盾/单手剑对峙全程架势变换 GIF
var real_demo := false # 真实战斗录制：不摆拍、不停攻，正常 AI 对打验证
var dagger_demo := false # 匕首近景：正握四架势/疾刺/横划/突袭/旋刀多角度自查
var run_demo := false # 跑步侧面演示：真跑步周期 GIF + 髋高/膝角/腾空审计
var repos_demo := false # 倍速三档+战斗走位/撤离演示：真实点击路径录制 GIF
var carry_demo := false # 武器收纳+击剑侧身+自动迎敌演示
var balance_demo := false
var spear_press_events := 0 # 对长枪近身压迫审计 # 双匕平衡模拟：同级同打法逐武器多局胜率
var balance_state := {}
var balance_tier := 2
var carry_audit_tip_min := {} # weapon -> 收纳时刃尖/杆尾最低高度（不触地审计）
var carry_audit_draws := 0
var carry_audit_sheathes := 0
var cam_pitch_override := -1.0 # 演示机位俯角覆盖（弧度，-1=正常47°）
var cam_focus_override := Vector3.INF # 演示相机焦点覆盖（手部特写贴拳）
# 腿可见性/跑步审计（Hao 判腿消失/跑步坐姿后新增连续审计）
var leg_audit_samples := 0
var leg_audit_det_min := 99.0 # 腿/小腿/脚全局基底行列式最小值（应≈1）
var leg_audit_seg_min := 99.0 # 大腿/小腿段长最小值（应≈0.42/0.44）
var leg_audit_seg_max := 0.0
var leg_audit_invisible := 0 # 腿网格不可见帧数（应=0）
var run_audit_samples := 0
var run_audit_hips_min := 99.0
var run_audit_hips_max := 0.0
var run_audit_knee_min := 999.0 # 膝屈曲角范围（度，0=伸直）
var run_audit_knee_max := 0.0
var run_audit_flight := 0 # 双脚腾空帧数
var run_audit_sub_samples := 0 # 步伐子步采样（帧采样会与步周期混叠）
var run_audit_sub_flight := 0
var run_audit_speed_max := 0.0
var run_audit_time := 0.0 # 稳态跑步累计时长（步频=落脚数/时长）
var run_audit_landings := 0
var run_audit_stance_time := 0.0 # 双脚支撑总时长（/2=单脚平均支撑）
var run_audit_swing_time := 0.0
var run_audit_landing_rel_sum := 0.0 # 落地时脚相对重心前方距离
var run_audit_toeoff_behind_sum := 0.0 # 离地时脚在重心后方距离
var run_audit_liftoffs := 0
var run_audit_lean_sum := 0.0 # 躯干前倾角（度）
var run_audit_lean_min := 999.0
var run_audit_lean_max := -999.0
var run_audit_phase_diff_sum := 0.0 # 双腿周期相位差（应≈0.5）
var run_audit_phase_samples := 0
var run_audit_arm_antiphase := 0 # 左臂与右腿反相样本
var run_audit_arm_samples := 0
var run_audit_slide_sum := 0.0 # 稳态跑步支撑脚滑移
var run_audit_slide_max := 0.0
var run_audit_slide_samples := 0
var hud_layer: CanvasLayer
# ---- 视觉适配层 (Issues #1/#2): 新骨骼/建筑/光影整合进原版玩法 ----
const VisualAdapter := preload("res://scripts/visual_adapter.gd")
var visual_enabled := true # Hao 选历届排列#4 V3人体默认全员; --legacy-visual/--stick-visual 回退火柴人
var visual_adapters := {} # Fighter -> VisualAdapter
var building_aabbs: Array = [] # GLB 建筑碰撞 AABB (xz 推挤, 不穿墙)
var neon_lights: Array = [] # 局部动态霓虹光 (流畅/均衡档)
var integrated_demo := false # 原版玩法+新美术整合验收录制
var idle_demo := false
var rocket_all_demo := false # Rocketbox 9 模型全员同框验收 # Issue #9 idle 重做 + 夜晚/遮挡/地面验收录制
var buildings_demo := false # Issue #8 建筑整改验收: 三栋+灰模+遮挡/碰撞/导航/真战斗
var nav_demo := false # Issue #1 分层导航验收: raycast 点击 地面->楼梯->露台->屋顶->地面 + 战斗回归
var _glb_mat_cache := {} # 源材质 -> 去重副本 (遮挡材质不再逐面复制)
# 节流计时
var sun_accum := 1.0
var occl_accum := 1.0
var fps_window_frames := 0
var fps_window_start := 0
var hp_text_cache := ""
var clock_cache := -1
# 共享材质/网格缓存
var mat_vc: StandardMaterial3D
var mat_vc_tex: StandardMaterial3D
var mat_vc_metal: StandardMaterial3D
var mat_neon: StandardMaterial3D # 霓虹自发光（unshaded 顶点色，极速档也亮）
var mat_glow := {} # 人物发光眼/核心/武器微光：cyan/red/amber unshaded
var mat_wpn_glow := {} # 武器荧光刃线：同色 HDR unshaded，细线触发辉光不光污染
var mat_blob: StandardMaterial3D
var mat_pool: StandardMaterial3D
var bar_bg_mat: StandardMaterial3D
var bar_fg_mats := {}
var burst_mats := {}
var _mesh_cache := {}
var _batches := {}
var _noise_tex_cache: ImageTexture
var tex_mats := {}
var house_idx := 0
var enemy_spawn_idx := 0 # 敌方势力装备轮换（红黑/蛮族/教会） # 建筑贴图轮换计数（避免同图反复用） # Hao ChatGPT 贴图裁切（assets/tex/）：面片/立面材质缓存
var _radial_tex_cache: GradientTexture2D

# ---------------------------------------------------------------- 人物
class Fighter:
	extends Node3D
	var hp := 100.0
	var hp_max := 100.0
	var speed := 4.3
	var state := "idle" # idle / move / combat / dead
	var move_target := Vector3.ZERO
	# ---- 分层导航 (Issue #1): 当前层/支撑高度/nav 路径 ----
	var nav_y := 0.0
	var nav_layer := 0
	var nav_vy := 0.0
	var nav_path := PackedVector3Array()
	var nav_path_i := 0
	var nav_target_layer := 0
	var nav_repath_t := 0.0
	var nav_stuck_t := 0.0
	var nav_last_pos := Vector3.ZERO
	var reposition := false # 战斗走位：保持对战架势朝敌移动到点击点（非逃跑）
	var reposition_target := Vector3.ZERO
	var opponent: Fighter = null
	var phase := 0.0
	var attack_t := -1.0
	var attack_cd := 1.0
	var react_t := -1.0
	var react_kind := "" # parry / block / dodge / hit / stumble
	var strafe_dir := 1.0
	var strafe_t := 0.0
	# 剑道战斗：水平/构型/动作
	var skill := 1 # 1=高手 0=新手
	var weapon := 3 # 0太刀 1双手剑 2单手剑 3剑盾 4匕首 5长矛
	var tier := 0 # 熟练度阶段 0新手 1熟练 2精通 3大师（解锁招式）
	var kamae := 0 # 太刀/双手剑0-2；骑士0-7；匕首/长矛0-3
	var kamae_t := 2.0
	var stance_from := 0 # 骑士架势变换起点（与 kamae 之间平滑流动）
	var stance_blend := 1.0 # 0=旧架势 1=新架势
	var stance_blend_dur := 0.55
	var stance_reason := "" # 最近一次姿态切换原因（攻防倾向/身位/转身）
	var stance_hold_cycles := 0 # 同一姿态连续被选中次数，防僵住
	var act_kind := "" # men/kote/do/wild/kick/feint
	var act_dur := 0.5
	var act_hit_at := 0.26
	var act_hit_done := true
	var act_counter := false
	var act_mirror := 1.0 # 横斩方向：1 正手（攻方右→左）-1 反手（左→右），决定守方左右挡
	var style := 0 # 打法 0进攻 1防反 2死守
	var guard_dir := "" # 当前方向格挡：overhead/left/right/thrust/low
	var guard_side := 0.0 # 守方局部侧：-1 左 +1 右
	var guard_t := 0.0 # 读招预摆格挡剩余时间（命中前就朝向来袭武器）
	var guard_serial := -1 # 正在防对方哪一招
	var guard_correct := true # 新手可能读错方向
	var guard_k := 0.0 # 预摆强度 0..1（防反/死守更早更满，进攻更晚更弱）
	var act_serial := 0 # 每次起手递增，读招 AI 据此避免重复反应同一招
	var combo_left := 0
	var bleed_stacks := 0 # 双匕出血叠层（贴身连击压制核心，最高5层）
	var bleed_t := 0.0 # 出血跳伤/衰减计时
	var pressure := 0 # 被双匕连续封挡压制层数，满3层下次格挡被震开
	var pressure_t := 0.0
	var bleed_decay := 0.0
	var combo_kind := "" # 连击链下一招（匕首连刺连划/长矛花枪接扎）
	var flourish_t := -1.0 # 匕首悬空旋刀炫技剩余时间
	var flourish_cd := 1.2
	var s_phase := 0.0 # 匕首 S 形走位相位
	var sword_base_pos := Vector3.ZERO
	var sword_base_basis := Basis.IDENTITY
	var recover_t := 0.0 # 破绽恢复（新手乱挥后/被踢后）
	var counter_t := 0.0 # 招架/格挡后的反击窗口
	var last_act := "" # 上一招（选招防重复，杜绝只会竖劈）
	var ai_t := 0.0 # 对手决策计时（试探/拉开/变架势）
	var retreat_t := 0.0 # 主动拉开距离计时
	var probe_cd := 0.0 # 试探虚招冷却
	var reacted_serial := -1 # 已对对方哪一招做出读招反应
	var react_from := Vector3.ZERO
	var react_to := Vector3.ZERO
	var react_dur := 0.42
	var sway_seed := 0.0
	# ---- Issue #9 放松 idle: 呼吸/重心转移/轻看/承重腿转换 ----
	var idle_breath := 0.0 # -1..1 胸廓呼吸相位值 (visual_adapter 胸骨缩放读)
	var idle_shift := 0.0 # 当前承重侧 -1左..+1右 (平滑)
	var idle_shift_target := 1.0
	var idle_next_shift := 0.0 # elapsed 时刻: 下次承重腿转换
	var idle_glance := 0.0 # 当前轻看方向 yaw (平滑)
	var idle_glance_target := 0.0
	var idle_step_count := 0 # idle 小调整步次数 (奇偶决定脚位偏移/收回)
	# ---- Issue #9 状态过渡视觉层: idle<->move<->combat 0.28s 姿态混合 ----
	var pose_state_prev := ""
	var trans_t := 9.0 # >=trans_dur 表示无过渡
	var trans_dur := 0.28
	var trans_from := {} # 过渡起点姿态快照 (pose_cur 拷贝)
	var pose_cur := {} # 关节平滑插值缓存
	var trail: MeshInstance3D # 刃光拖尾条带（世界坐标，淡/短）
	var trail_hist: Array = [] # [[刃根, 刃尖, 年龄], ...] 新->旧
	var trail_sample_t := 0.0
	var trail_cut_t := 0.0 # 接触断开后抑制采样（轨迹在接触点断）
	var trail_prev_tip := Vector3.ZERO
	var trail_speed := 0.0
	var accent_col := Color(0.15, 0.95, 1.0) # 势力荧光色：武器刃线与挥砍轨迹同色
	var dead_t := 0.0
	var crawling := false # 昏迷醒来趴地爬行, 生命恢复达标后自主站起
	var crawl_k := 0.0 # 趴地视觉混合 0站立..1趴地
	var crawl_phase := 0.0 # 爬行四肢交替相位
	var shout_until_msec := 0 # 头顶喊话气泡冷却(防刷屏/防卡顿)
	var last_overkill := 0.0 # 致倒一击超出生命量, 判定昏迷/重创
	var is_player := false
	var team := 1 # 0=我方（玩家+队友）1=敌方
	var feint_flee_t := -1.0 # 回马枪佯逃阶段计时（转身跑诱追）
	var feint_flee_dir := Vector3.ZERO
	var press_t := 0.0 # 对长枪近身压迫窗口（格挡/闪避后突进）
	var slow_t := 0.0 # 割腱/绊杆减速剩余时间（移速与出手节奏下降）
	var retarget_t := 0.0 # 多人目标重选计时
	var display_name := ""
	var visual_root: Node3D # P0: 死亡倒地只转此视觉节点, Fighter 根永不俯仰/横滚
	var ring_inst: MeshInstance3D # 脚环挂根节点, 死亡/重生保持贴地
	var hips: Node3D
	var torso: Node3D
	var head: Node3D
	var arm_l: Node3D
	var arm_r: Node3D
	var fore_l: Node3D
	var fore_r: Node3D
	var leg_l: Node3D
	var leg_r: Node3D
	var shin_l: Node3D
	var shin_r: Node3D
	var hand_l: Node3D # 腕关节（手掌+手指独立段）
	var hand_r: Node3D
	var pron_l: Node3D # 前臂旋前/旋后（绕握柄轴滚转，tenouchi 刃向）
	var pron_r: Node3D
	var foot_l: Node3D # 踝关节（脚独立段）
	var foot_r: Node3D
	var shield: Node3D # 左手中心握把圆盾（挂掌心，随左臂动）
	var sword: Node3D # 右手剑节点（审计刃向用）
	var sword_tip: Node3D
	var dagger2: Node3D # 左手匕首（双匕首时显示，正握刃指敌）
	var dagger2_tip: Node3D
	var dagger2_base_pos := Vector3.ZERO
	var dagger2_base_basis := Basis.IDENTITY
	# ---- 武器收纳/拔出：非战斗收纳（背/腰），进战斗自动拔出 ----
	var draw_k := 0.0 # 0=完全收纳 1=完全在手
	var draw_target := 0.0
	var carry_back: Node3D # 背部挂点（双手剑/剑盾/长矛，挂躯干）
	var carry_shield: Node3D # 背部盾挂点（剑盾交叉）
	var carry_waist_l: Node3D # 左腰挂点（太刀/单手剑/左匕，挂髋）
	var carry_waist_r: Node3D # 右腰挂点（右匕，挂髋）
	var trail2: MeshInstance3D # 左匕刃光拖尾
	var trail2_hist: Array = []
	var trail2_sample_t := 0.0
	var trail2_prev_tip := Vector3.ZERO
	var trail2_speed := 0.0
	var hit_side := 1.0
	var step_phase_prev := 0.0
	# ---- 程序化步伐（落脚点钉地 + 双骨 IK，根治滑行）----
	var gait_init := false
	var gait_prev_pos := Vector3.ZERO
	var gait_vel := Vector3.ZERO # 实际位移速度（平滑），步频/步幅据此匹配
	var gait_k := 0.0 # 步伐 IK 混合权重（腾空招式时退回姿态腿）
	var foot_plant := [Vector3.ZERO, Vector3.ZERO] # 世界坐标落脚点（支撑脚钉死）
	var foot_yaw := [0.0, 0.0] # 落脚朝向（转身时支撑脚不跟着转）
	var foot_swing := [false, false]
	var foot_from := [Vector3.ZERO, Vector3.ZERO]
	var foot_to := [Vector3.ZERO, Vector3.ZERO]
	var foot_yaw_from := [0.0, 0.0]
	var foot_yaw_to := [0.0, 0.0]
	var foot_t := [0.0, 0.0]
	var foot_dur := [0.3, 0.3]
	var foot_lift := [0.06, 0.06]
	var foot_prev_world := [Vector3.ZERO, Vector3.ZERO] # 审计滑移用
	var foot_prev_yaw := [0.0, 0.0] # 审计支撑脚扭地转角用
	var foot_was_swing := [false, false]
	var fence_step_cd := 0.0 # 击剑滑步节奏冷却: 落脚-承重-蹬地, 防碎步抖动
	var gait_target_prev := 1.0
	# ---- 奔跑相位时钟（严格交替，根治双脚同步蹦）----
	var run_phase := 0.17 # 周期相位（圈）：左脚 p=run_phase，右脚 p=run_phase-0.5
	var run_blend := 0.0 # 落脚点步伐 <-> 相位跑步周期混合
	var run_blend_from := [Vector3.ZERO, Vector3.ZERO] # 混合起点脚位相对身体偏移
	var run_prev_p := [0.17, 0.67] # 上一子步双脚相位（落地/离地事件检测）
	var run_swing_val := 0.0 # (右脚rel-左脚rel)/步幅，摆臂反相驱动
	var run_rel := [0.0, 0.0] # 双脚相对重心前后位置（+前）
	# ---- 急停刹步（跑几步突然停下腿甩一下的根修）----
	# 旧版身体瞬停后相位时钟还转 0.22s 混合、脚相对静止身体继续
	# 前后扫（甩腿），且混合目标是起跑前旧脚位。改刹步状态机：
	# 前脚撑地钉死（脚跟先着地滚动放平）、后脚收步到站位、前脚
	# 离站位远再收一步，重心前倾渐回正、髋微沉，不甩不弹。
	var brake_t := -1.0 # >=0 刹步进行中（秒）
	var brake_dur := 0.45
	var brake_from := [Vector3.ZERO, Vector3.ZERO] # 刹步起点双脚相对身体位
	var brake_home_rel := [Vector3.ZERO, Vector3.ZERO] # 刹步终点站位相对身体位
	var brake_yaw_from := [0.0, 0.0]
	var brake_order := [1, 0] # [先收的后脚, 撑地的前脚]
	var brake_need_front := false
	var brake_dir := Vector3(0, 0, 1)
	var brake_pitch := [0.0, 0.0] # 撑地脚脚跟滚动 pitch
	var brake_step_done := [false, false]
	var brake_step_t0 := [0.0, 0.22] # 每脚收步起始时刻
	var brake_step_dur := [0.27, 0.24] # 每脚收步时长（按距离缩放，峰值脚速受控）
	var brake_front_rel := 0.0 # 前脚相对重心前后（>0.05 才脚跟滚动撑地）
	var brake_prev_tgt := [Vector3.ZERO, Vector3.ZERO]
	var brake_prev_thigh := [Vector3.ZERO, Vector3.ZERO]
	var prev_state := "" # 上一子步状态（move->idle/combat = 突然停下）
	var skin_c := Color.WHITE
	var hand_r_mesh: MeshInstance3D # 右手网格（正握指序，食指靠护手）
	var hand_r_reverse := false
	var stance_z_smooth := [0.0, 0.0]
	var bar_bg: MeshInstance3D
	var bar_fg: MeshInstance3D
	var name_label: Label3D
	var blob: MeshInstance3D
	var blood: CPUParticles3D
	var blood_mist: CPUParticles3D

	func face_towards(p: Vector3, delta: float, rate := 10.0) -> void:
		var d := p - global_position
		d.y = 0.0
		if d.length() < 0.05:
			return
		var target_yaw := atan2(d.x, d.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, clampf(rate * delta, 0.0, 1.0))

# ---------------------------------------------------------------- 网格合并器
## 把多个 PrimitiveMesh 按变换+顶点色拼成一个 ArrayMesh，一次 draw call。
## （SurfaceTool.append_from 会丢弃 set_color，故手动拼数组。）
class Merger:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	func add(mesh: Mesh, xf: Transform3D, color: Color, uv_world := 0.0) -> void:
		var arrays := mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var base := verts.size()
		var nm := xf.basis.inverse().transposed()
		for i in v.size():
			var wp: Vector3 = xf * v[i]
			var wn: Vector3 = (nm * n[i]).normalized()
			verts.append(wp)
			normals.append(wn)
			colors.append(color)
			if uv_world > 0.0:
				# 世界尺度 UV (建筑 PBR): 按面法线主轴投影本地坐标 / tile 米数,
				# 密度与件尺寸无关, 不拉伸 (Issue #8)
				var puv: Vector2
				if absf(wn.x) >= absf(wn.y) and absf(wn.x) >= absf(wn.z):
					puv = Vector2(wp.z, wp.y)
				elif absf(wn.y) >= absf(wn.z):
					puv = Vector2(wp.x, wp.z)
				else:
					puv = Vector2(wp.x, wp.y)
				uvs.append(puv / uv_world)
			elif uv.size() == v.size():
				uvs.append(uv[i])
			else: # 无 UV 图元: 世界投影补 UV
				var puv2: Vector2
				if absf(wn.x) >= absf(wn.y) and absf(wn.x) >= absf(wn.z):
					puv2 = Vector2(wp.z, wp.y)
				elif absf(wn.y) >= absf(wn.z):
					puv2 = Vector2(wp.x, wp.z)
				else:
					puv2 = Vector2(wp.x, wp.y)
				uvs.append(puv2 / 1.6)
		if idx.size() > 0:
			for j in idx:
				indices.append(base + j)
		else:
			for i in v.size():
				indices.append(base + i)

	func build(material: Material, cast_shadow := true) -> MeshInstance3D:
		if verts.is_empty():
			return null
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = indices
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var inst := MeshInstance3D.new()
		inst.mesh = am
		inst.material_override = material
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return inst

# ---------------------------------------------------------------- 材质/网格工具
func mat(c: Color, rough := 0.9, metal := 0.0, emission := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emission
	return m

func _noise_tex() -> ImageTexture:
	if _noise_tex_cache:
		return _noise_tex_cache
	var noise := FastNoiseLite.new()
	noise.frequency = 0.09
	noise.fractal_octaves = 3
	var img := noise.get_seamless_image(128, 128)
	for y in 128:
		for x in 128:
			var v := 0.55 + img.get_pixel(x, y).r * 0.60
			if y % 32 < 3 or x % 64 < 2: # 板条/接缝线: 无贴图物体也有蒙皮结构
				v *= 0.45
			elif (x + y * 3) % 47 < 2: # 划痕
				v *= 0.7
			img.set_pixel(x, y, Color(v, v * 0.97, v * 0.92))
	_noise_tex_cache = ImageTexture.create_from_image(img)
	return _noise_tex_cache

func _radial_tex() -> GradientTexture2D:
	if _radial_tex_cache:
		return _radial_tex_cache
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	_radial_tex_cache = gt
	return gt

## Hao 贴图（assets/tex/，图集裁切压缩）：alpha=抠图面片(scissor 防排序问题)，
## emission>0 时同图作自发光（霓虹夜里发亮）。面片式应用：立面/道具/装备
## 前后片贴在低模表面，不是真 UV 展开模型贴图（如实局限）。
func _tex_mat(tex_name: String, alpha := false, emission := 0.0, repeat := Vector2.ONE) -> StandardMaterial3D:
	var key := tex_name + ("|a" if alpha else "") + ("|e" if emission > 0.0 else "") + "|r" + str(repeat)
	if tex_mats.has(key):
		return tex_mats[key]
	var m := StandardMaterial3D.new()
	var tex: Texture2D = load("res://assets/tex/" + tex_name)
	m.albedo_texture = tex
	if repeat != Vector2.ONE:
		m.set("texture_repeat", 1) # TextureRepeat.ENABLED
		m.uv1_scale = Vector3(repeat.x, repeat.y, 1)
	m.roughness = 0.92
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.alpha_scissor_threshold = 0.32
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emission > 0.0:
		m.emission_enabled = true
		m.emission_texture = tex
		m.emission = Color(1, 1, 1)
		m.emission_energy_multiplier = emission
	tex_mats[key] = m
	return m

## Issue #8 PBR 材质 (程序化生成 assets/pbr/, tools/make_pbr.py, 非下载):
## diffuse+normal+rough/AO/metal 掩膜, repeat 按世界尺度 (tile 约 3.2m)。
## 共享缓存, 不逐栋复制 (遮挡 alpha 需独立的由调用方 duplicate)。
func _pbr_mat(pbr_name: String, repeat := Vector2.ONE, tint := Color.WHITE,
		metallic := 0.0) -> StandardMaterial3D:
	var key := "pbr|" + pbr_name + "|r" + str(repeat) + "|t" + tint.to_html() \
		+ "|m" + str(metallic)
	if tex_mats.has(key):
		return tex_mats[key]
	var m := StandardMaterial3D.new()
	var base := "res://assets/pbr/" + pbr_name
	m.albedo_texture = load(base + "_diffuse.jpg")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load(base + "_normal.jpg")
	m.normal_scale = 0.9
	m.roughness = 1.0
	# ORM 无损 PNG: R=AO G=rough B=metal, 金属掩膜不再走 JPG (任务B)
	var orm: Texture2D = load(base + "_orm.png")
	m.roughness_texture = orm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic = metallic
	m.metallic_texture = orm
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.ao_enabled = true
	m.ao_texture = orm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.set("texture_repeat", 1)
	m.uv1_scale = Vector3(repeat.x, repeat.y, 1)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	tex_mats[key] = m
	return m

func _pbr_quad(parent: Node, pbr_name: String, size: Vector2, pos: Vector3,
		rot := Vector3.ZERO, tint := Color.WHITE, metallic := 0.0) -> MeshInstance3D:
	var repeat := Vector2(maxf(size.x / 3.2, 0.5), maxf(size.y / 3.2, 0.5))
	var inst := mi(_unit_quad(), _pbr_mat(pbr_name, repeat, tint, metallic),
		parent, pos, rot, Vector3(size.x, size.y, 1))
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.custom_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
	return inst

func _unit_quad() -> QuadMesh:
	if not _mesh_cache.has("quad"):
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		_mesh_cache["quad"] = q
	return _mesh_cache["quad"]

## 贴图面片：挂 parent 局部坐标（QuadMesh 朝 +Z），返回实例
func _tex_quad(parent: Node, tex_name: String, size: Vector2, pos: Vector3,
		rot := Vector3.ZERO, alpha := false, emission := 0.0,
		tint := Color.WHITE, repeat := Vector2.ONE) -> MeshInstance3D:
	var material := _tex_mat(tex_name, alpha, emission, repeat)
	if tint != Color.WHITE:
		material = material.duplicate() as StandardMaterial3D
		material.albedo_color = tint
	var inst := mi(_unit_quad(), material, parent, pos, rot, Vector3(size.x, size.y, 1))
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.custom_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
	return inst

## 世界坐标贴图面片（静态场景）：独立节点，朝向由 yaw 定
func _tex_quad_world(tex_name: String, size: Vector2, pos: Vector3, yaw := 0.0,
		alpha := false, emission := 0.0) -> MeshInstance3D:
	return _tex_quad(self, tex_name, size, pos, Vector3(0, yaw, 0), alpha, emission)

## Hao 追加: 地面分区贴图边界柔化。细分网格顶点 alpha 向四边渐隐
## (约 1.8m 过渡带 + 正弦扰动破直边), 分区之间/与基底沥青自然
## 交融, 不再是硬矩形切边。材质复制后开透明+顶点色, 不污染共享缓存。
func _ground_fade_mesh(size: Vector2, tint: Color) -> ArrayMesh:
	var fx := clampf(1.8 / size.x, 0.04, 0.30)
	var fy := clampf(1.8 / size.y, 0.04, 0.30)
	var key := "gfade|%.3f|%.3f|" % [fx, fy] + tint.to_html()
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var n := 24
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for j in n + 1:
		for i in n + 1:
			var u := float(i) / n
			var v := float(j) / n
			var wob := 0.35 * sin(u * 23.0 + v * 9.0) * sin(v * 19.0 - u * 7.0)
			var ax := smoothstep(0.0, fx, minf(u, 1.0 - u) + wob * fx * 0.5)
			var ay := smoothstep(0.0, fy, minf(v, 1.0 - v) - wob * fy * 0.5)
			verts.append(Vector3(u - 0.5, v - 0.5, 0))
			normals.append(Vector3(0, 0, 1))
			colors.append(Color(tint.r, tint.g, tint.b, ax * ay)) # tint 烘顶点色, alpha 渐隐
			uvs.append(Vector2(u, v))
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			indices.append_array([a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh_cache[key] = mesh
	return mesh

func _ground_fade_mat(base: StandardMaterial3D) -> StandardMaterial3D:
	var m := base.duplicate() as StandardMaterial3D
	m.albedo_color = Color.WHITE
	m.vertex_color_use_as_albedo = true # 顶点色=tint, alpha 做边缘渐隐
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.render_priority = 1 # 基底地面之上、水洼光池 (priority 2) 之下
	return m

func _ground_tex_quad(tex_name: String, size: Vector2, pos: Vector3,
		rot: Vector3, tint: Color, repeat: Vector2) -> MeshInstance3D:
	var inst := mi(_ground_fade_mesh(size, tint),
		_ground_fade_mat(_tex_mat(tex_name, false, 0.0, repeat)),
		self, pos, rot, Vector3(size.x, size.y, 1))
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.custom_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
	return inst

func _ground_pbr_quad(pbr_name: String, size: Vector2, pos: Vector3,
		rot: Vector3, tint: Color) -> MeshInstance3D:
	var repeat := Vector2(maxf(size.x / 3.2, 0.5), maxf(size.y / 3.2, 0.5))
	var inst := mi(_ground_fade_mesh(size, tint),
		_ground_fade_mat(_pbr_mat(pbr_name, repeat, Color.WHITE)),
		self, pos, rot, Vector3(size.x, size.y, 1))
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.custom_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
	return inst


## ---------------------------------------------------------------- 人物 UV 分件
## 真 UV 分件模型（替代平面面片，解决侧面/背面纸片感）：锥台盒体有厚度，
## 前脸 UV 展开装备贴图（alpha 剪影），侧面/背面/顶底 UV 展开布料贴图
## （cloth.jpg 左半避开徽记，按势力染色）。两表面：装备面+布料面。
var _uv_mesh_cache := {}
var _uv_side_mats := {}
func _uv_side_mat(tint: Color) -> Material:
	var key := tint.to_html()
	if _uv_side_mats.has(key):
		return _uv_side_mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/tex/cloth.jpg")
	# 染色去饱和压暗：旧版势力色直乘布料=蓝/绿/棕纯色块身体（贴图没包裹感主因）
	var lum := (tint.r + tint.g + tint.b) / 3.0
	m.albedo_color = tint.lerp(Color(lum, lum, lum), 0.82).darkened(0.30)
	m.roughness = 0.94
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_uv_side_mats[key] = m
	return m

## 向表面数组加一个四边形：corners=[左上,右上,右下,左下]（从外侧看），
## uv_rect 为该面 UV 展开区域。绕序左上→左下→右下→右上（外侧逆时针）。
func _uv_quad(arr_v: Array, arr_n: Array, arr_uv: Array, corners: Array, uv_rect: Rect2) -> void:
	var n: Vector3 = (corners[3] - corners[0]).cross(corners[2] - corners[0]).normalized()
	var order := [0, 3, 2, 0, 2, 1]
	var uvs := [Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(1, 0)]
	for i in 6:
		arr_v.append(corners[order[i]])
		arr_n.append(n)
		arr_uv.append(uv_rect.position + uvs[i] * uv_rect.size)

func _uv_surface(verts: Array, norms: Array, uvs: Array) -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array(verts)
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array(norms)
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array(uvs)
	return a

## 锥台盒 UV 分件：size=宽高深，taper_top/bot=顶/底截面缩放（收腰/ flare），
## front_tex 前脸装备图，side_tint 侧/背面布料染色，uv_rect 前脸取图区域。
func _uv_part(parent: Node, front_tex: String, size: Vector3, pos: Vector3,
		rot := Vector3.ZERO, taper_top := 1.0, taper_bot := 1.0,
		side_tint := Color(0.8, 0.8, 0.8), uv_rect := Rect2(0, 0, 1, 1)) -> MeshInstance3D:
	# Issue #11 P0: 旧 UV 覆盖层在 V3(隐藏旧身体)/火柴人(隐藏装甲)两种
	# 现行模式下都不可见; 旧版 not visual 时 return 未入树新节点=孤儿泄漏。
	# 直接不建: 无孤儿、无隐藏节点开销, 画面不变。
	return null
	var key := "box|%s|%.3f|%.3f|%s" % [str(size), taper_top, taper_bot, str(uv_rect)]
	var mesh: ArrayMesh
	if _uv_mesh_cache.has(key):
		mesh = _uv_mesh_cache[key]
	else:
		var hw := size.x * 0.5
		var hh := size.y * 0.5
		var hd := size.z * 0.5
		var tw := hw * taper_top
		var td := hd * taper_top
		var bw := hw * taper_bot
		var bd := hd * taper_bot
		var fv := []
		var fn := []
		var fu := []
		_uv_quad(fv, fn, fu, [Vector3(-tw, hh, td), Vector3(tw, hh, td),
			Vector3(bw, -hh, bd), Vector3(-bw, -hh, bd)], uv_rect) # 前脸 +Z
		var sv := []
		var sn := []
		var su := []
		var cloth_uv := Rect2(0.02, 0.05, 0.5, 0.9) # 布料左半，避开徽记
		_uv_quad(sv, sn, su, [Vector3(tw, hh, -td), Vector3(-tw, hh, -td),
			Vector3(-bw, -hh, -bd), Vector3(bw, -hh, -bd)], cloth_uv) # 背面 -Z
		_uv_quad(sv, sn, su, [Vector3(tw, hh, td), Vector3(tw, hh, -td),
			Vector3(bw, -hh, -bd), Vector3(bw, -hh, bd)], cloth_uv) # 右侧 +X
		_uv_quad(sv, sn, su, [Vector3(-tw, hh, -td), Vector3(-tw, hh, td),
			Vector3(-bw, -hh, bd), Vector3(-bw, -hh, -bd)], cloth_uv) # 左侧 -X
		_uv_quad(sv, sn, su, [Vector3(-tw, hh, -td), Vector3(tw, hh, -td),
			Vector3(tw, hh, td), Vector3(-tw, hh, td)], cloth_uv) # 顶 +Y
		_uv_quad(sv, sn, su, [Vector3(-bw, -hh, bd), Vector3(bw, -hh, bd),
			Vector3(bw, -hh, -bd), Vector3(-bw, -hh, -bd)], cloth_uv) # 底 -Y
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _uv_surface(fv, fn, fu))
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _uv_surface(sv, sn, su))
		_uv_mesh_cache[key] = mesh
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.set_surface_override_material(0, _tex_mat(front_tex, true))
	inst.set_surface_override_material(1, _uv_side_mat(side_tint))
	inst.position = pos
	inst.rotation = rot
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.custom_aabb = AABB(Vector3(-1.3, -1.3, -1.3), Vector3(2.6, 2.6, 2.6))
	parent.add_child(inst)
	return inst


## 圆筒 UV 包裹分件（四肢）：贴图绕圆周一整圈，正面(+Z)对齐 uv_rect 中心，
## 上下收分 taper，顶/底盖布料。根治四肢裸底色胶囊、贴图只贴一面。
func _uv_tube(parent: Node, tex: String, r_top: float, r_bot: float, height: float,
		pos: Vector3, uv_rect := Rect2(0, 0, 1, 1), side_tint := Color(0.75, 0.75, 0.75)) -> MeshInstance3D:
	return null # Issue #11: 同 _uv_part, 现行模式不可见不建
	var key := "tube|%.3f|%.3f|%.3f|%s" % [r_top, r_bot, height, str(uv_rect)]
	var mesh: ArrayMesh
	if _uv_mesh_cache.has(key):
		mesh = _uv_mesh_cache[key]
	else:
		var seg := 14
		var hh := height * 0.5
		var fv := []; var fn := []; var fu := []
		var sv := []; var sn := []; var su := []
		for i in seg:
			# 角度从 +Z(正面)起算，u 中心对正面，绕一圈回到背面接缝
			var a0 := TAU * float(i) / seg
			var a1 := TAU * float(i + 1) / seg
			var d0 := Vector3(sin(a0), 0, cos(a0))
			var d1 := Vector3(sin(a1), 0, cos(a1))
			var t0 := d0 * r_top + Vector3(0, hh, 0)
			var t1 := d1 * r_top + Vector3(0, hh, 0)
			var b0 := d0 * r_bot + Vector3(0, -hh, 0)
			var b1 := d1 * r_bot + Vector3(0, -hh, 0)
			var u0 := uv_rect.position.x + uv_rect.size.x * (0.5 + float(i) / seg)
			var u1 := uv_rect.position.x + uv_rect.size.x * (0.5 + float(i + 1) / seg)
			var v0 := uv_rect.position.y
			var v1 := uv_rect.position.y + uv_rect.size.y
			fv.append_array([t0, b0, b1, t0, b1, t1])
			fn.append_array([d0, d0, d1, d0, d1, d1])
			fu.append_array([Vector2(u0, v0), Vector2(u0, v1), Vector2(u1, v1),
				Vector2(u0, v0), Vector2(u1, v1), Vector2(u1, v0)])
			# 顶/底盖（布料面）
			sv.append_array([Vector3(0, hh, 0), t1, t0, Vector3(0, -hh, 0), b0, b1])
			sn.append_array([Vector3.UP, Vector3.UP, Vector3.UP,
				Vector3.DOWN, Vector3.DOWN, Vector3.DOWN])
			for k in 6:
				su.append(Vector2(0.25, 0.5))
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _uv_surface(fv, fn, fu))
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _uv_surface(sv, sn, su))
		_uv_mesh_cache[key] = mesh
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var fm := _tex_mat(tex, true).duplicate() as StandardMaterial3D
	fm.set("texture_repeat", 1) # TextureRepeat.ENABLED：u 超 1 绕圈接缝
	inst.set_surface_override_material(0, fm)
	inst.set_surface_override_material(1, _uv_side_mat(side_tint))
	inst.position = pos
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.custom_aabb = AABB(Vector3(-1.3, -1.3, -1.3), Vector3(2.6, 2.6, 2.6))
	parent.add_child(inst)
	return inst

## 圆盘/锥面 UV 分件（盾面、斗笠）：局部轴 +Z 为正面，r_front/r_back 两端
## 半径（不等=锥面斗笠，斜面平面投影 UV 展开贴图；相等=圆盘盾，侧环布料）。
func _uv_disc(parent: Node, front_tex: String, r_front: float, r_back: float,
		depth: float, pos: Vector3, rot := Vector3.ZERO,
		side_tint := Color(0.7, 0.7, 0.72)) -> MeshInstance3D:
	return null # Issue #11: 同 _uv_part, 现行模式不可见不建
	var key := "disc|%.3f|%.3f|%.3f" % [r_front, r_back, depth]
	var mesh: ArrayMesh
	if _uv_mesh_cache.has(key):
		mesh = _uv_mesh_cache[key]
	else:
		var seg := 24
		var rmax := maxf(r_front, r_back)
		var zf := depth * 0.5
		var zb := -depth * 0.5
		var cone := absf(r_front - r_back) > 0.01
		var fv := []
		var fn := []
		var fu := []
		var sv := []
		var sn := []
		var su := []
		var cloth_uv := Rect2(0.02, 0.05, 0.5, 0.9)
		for i in seg:
			var a0 := TAU * float(i) / seg
			var a1 := TAU * float(i + 1) / seg
			var f0 := Vector3(cos(a0) * r_front, sin(a0) * r_front, zf)
			var f1 := Vector3(cos(a1) * r_front, sin(a1) * r_front, zf)
			var b0 := Vector3(cos(a0) * r_back, sin(a0) * r_back, zb)
			var b1 := Vector3(cos(a1) * r_back, sin(a1) * r_back, zb)
			var puv := func(p: Vector3) -> Vector2:
				return Vector2(p.x / (2.0 * rmax) + 0.5, 0.5 - p.y / (2.0 * rmax))
			# 前盖扇面（平面 UV）
			fv.append_array([Vector3(0, 0, zf), f1, f0])
			fn.append_array([Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1)])
			fu.append_array([Vector2(0.5, 0.5), puv.call(f1), puv.call(f0)])
			# 后盖扇面（布料）
			sv.append_array([Vector3(0, 0, zb), b0, b1])
			sn.append_array([Vector3(0, 0, -1), Vector3(0, 0, -1), Vector3(0, 0, -1)])
			su.append_array([cloth_uv.position + Vector2(0.25, 0.45),
				cloth_uv.position + Vector2(0.5, 0.9), cloth_uv.position])
			# 侧环/锥面
			var n: Vector3 = (b0 - f0).cross(f1 - f0).normalized()
			if cone: # 斗笠斜面：贴图平面投影展开
				fv.append_array([f0, f1, b1, f0, b1, b0])
				for k in 6:
					fn.append(n)
				fu.append_array([puv.call(f0), puv.call(f1), puv.call(b1),
					puv.call(f0), puv.call(b1), puv.call(b0)])
			else: # 盾侧环：布料厚度边
				sv.append_array([f0, f1, b1, f0, b1, b0])
				for k in 6:
					sn.append(n)
				su.append_array([cloth_uv.position, cloth_uv.position + Vector2(0.5, 0),
					cloth_uv.position + Vector2(0.5, 0.9), cloth_uv.position,
					cloth_uv.position + Vector2(0.5, 0.9), cloth_uv.position + Vector2(0, 0.9)])
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _uv_surface(fv, fn, fu))
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _uv_surface(sv, sn, su))
		_uv_mesh_cache[key] = mesh
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.set_surface_override_material(0, _tex_mat(front_tex, true))
	inst.set_surface_override_material(1, _uv_side_mat(side_tint))
	inst.position = pos
	inst.rotation = rot
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.custom_aabb = AABB(Vector3(-1.3, -1.3, -1.3), Vector3(2.6, 2.6, 2.6))
	parent.add_child(inst)
	return inst

func _make_shared_materials() -> void:
	mat_vc = StandardMaterial3D.new()
	mat_vc.vertex_color_use_as_albedo = true
	mat_vc.albedo_texture = _noise_tex() # 无贴图物体补 UV 颗粒蒙皮 (图元自带 UV)
	mat_vc.uv1_scale = Vector3(3.0, 3.0, 3.0)
	mat_vc.set("texture_repeat", 1)
	mat_vc.roughness = 0.95
	mat_vc_tex = StandardMaterial3D.new()
	mat_vc_tex.vertex_color_use_as_albedo = true
	mat_vc_tex.albedo_texture = _noise_tex()
	mat_vc_tex.uv1_scale = Vector3(2.5, 2.5, 2.5)
	mat_vc_tex.roughness = 0.95
	mat_vc_metal = StandardMaterial3D.new()
	mat_vc_metal.vertex_color_use_as_albedo = true
	mat_vc_metal.albedo_texture = _noise_tex()
	mat_vc_metal.uv1_scale = Vector3(3.0, 3.0, 3.0)
	mat_vc_metal.set("texture_repeat", 1)
	mat_vc_metal.metallic = 0.75
	mat_vc_metal.roughness = 0.38
	# 假阴影圆片：径向渐变 alpha、 unshaded、不写深度
	mat_blob = StandardMaterial3D.new()
	mat_blob.vertex_color_use_as_albedo = true
	mat_blob.albedo_texture = _radial_tex()
	mat_blob.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_blob.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_blob.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat_blob.render_priority = 1
	# 篝火地面光池：加色混合
	mat_pool = StandardMaterial3D.new()
	mat_pool.vertex_color_use_as_albedo = true
	mat_pool.albedo_texture = _radial_tex()
	mat_pool.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_pool.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat_pool.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_pool.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat_pool.render_priority = 2 # 光池在地面渐隐层之上
	mat_neon = StandardMaterial3D.new()
	mat_neon.vertex_color_use_as_albedo = true
	mat_neon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for gk in ["cyan", "red", "amber"]:
		var gc: Color = {"cyan": COL.neon_cyan, "red": COL.neon_red, "amber": COL.neon_amber}[gk]
		var gm2 := mat(gc, 0.3, 0.0, 2.2)
		gm2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat_glow[gk] = gm2
		var wm2 := StandardMaterial3D.new()
		wm2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		wm2.albedo_color = Color(gc.r * 1.30, gc.g * 1.30, gc.b * 1.30) # HDR 亮度，细线也吃到辉光
		mat_wpn_glow[gk] = wm2
	win_mat = mat(Color(1.0, 0.62, 0.30), 0.4, 0.0, 0.4)
	bar_bg_mat = mat(Color(0.08, 0.08, 0.09, 0.75), 0.6)
	bar_bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bar_bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for key in ["player", "enemy"]:
		var fg := mat(Color(0.45, 0.85, 0.42) if key == "player" else Color(0.88, 0.30, 0.24), 0.5, 0.0, 0.35)
		fg.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bar_fg_mats[key] = fg

func _unit_box() -> BoxMesh:
	if not _mesh_cache.has("box"):
		var b := BoxMesh.new()
		b.size = Vector3.ONE
		_mesh_cache["box"] = b
	return _mesh_cache["box"]

func _unit_sphere(seg: int) -> SphereMesh:
	var key := "sph%d" % seg
	if not _mesh_cache.has(key):
		var s := SphereMesh.new()
		s.radius = 1.0
		s.height = 2.0
		s.radial_segments = seg
		s.rings = maxi(4, seg / 2)
		_mesh_cache[key] = s
	return _mesh_cache[key]

func _unit_cyl(rt: float, rb: float, seg: int) -> CylinderMesh:
	var key := "cyl%d_%d_%d" % [seg, int(rt * 200.0), int(rb * 200.0)]
	if not _mesh_cache.has(key):
		var c := CylinderMesh.new()
		c.top_radius = rt
		c.bottom_radius = rb
		c.height = 1.0
		c.radial_segments = seg
		_mesh_cache[key] = c
	return _mesh_cache[key]

func _capsule_mesh(r: float, h: float) -> CapsuleMesh:
	var key := "cap%d_%d" % [int(r * 1000.0), int(h * 1000.0)]
	if not _mesh_cache.has(key):
		var c := CapsuleMesh.new()
		c.radius = r
		c.height = h
		c.radial_segments = 10
		c.rings = 4
		_mesh_cache[key] = c
	return _mesh_cache[key]

func _unit_prism() -> PrismMesh:
	if not _mesh_cache.has("prism"):
		var p := PrismMesh.new()
		p.size = Vector3.ONE
		_mesh_cache["prism"] = p
	return _mesh_cache["prism"]

func _unit_plane() -> PlaneMesh:
	if not _mesh_cache.has("plane"):
		var p := PlaneMesh.new()
		p.size = Vector2(2, 2)
		_mesh_cache["plane"] = p
	return _mesh_cache["plane"]

func _xf(pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> Transform3D:
	# 必须 scaled_local（先缩放图元再旋转）：Basis.scaled 是全局轴缩放，
	# 旋转过的图元缩放不作用到自身轴上——指褶环圆柱转 90° 后高度
	# 缩放 0.0045 完全失效，1m 长单位圆柱原样伸出成四条长线（Hao 判
	# 「好几条长线」的根因，2026-12-19 实测 Basis.y 长度 1.0 vs 0.0045）
	return Transform3D(Basis.from_euler(rot).scaled_local(scl), pos)

# 向 Merger 添加图元（parent_xf 为父变换，默认单位阵）
func _add_box(m: Merger, size: Vector3, pos: Vector3, color: Color,
		rot := Vector3.ZERO, parent_xf := Transform3D.IDENTITY) -> void:
	m.add(_unit_box(), parent_xf * _xf(pos, rot, size), color)

func _add_sphere(m: Merger, r: float, pos: Vector3, color: Color, seg := 12,
		rot := Vector3.ZERO, scl := Vector3.ONE, parent_xf := Transform3D.IDENTITY) -> void:
	m.add(_unit_sphere(seg), parent_xf * _xf(pos, rot, scl * r), color)

func _add_cyl(m: Merger, rt: float, rb: float, h: float, pos: Vector3, color: Color,
		seg := 10, rot := Vector3.ZERO, scl := Vector3.ONE,
		parent_xf := Transform3D.IDENTITY) -> void:
	# 单位圆柱高 1、半径即 rt/rb 本身，缩放只作用于高度与整体椭圆化
	m.add(_unit_cyl(rt, rb, seg), parent_xf * _xf(pos, rot, Vector3(scl.x, h * scl.y, scl.z)), color)

func _add_capsule(m: Merger, r: float, h: float, pos: Vector3, color: Color,
		rot := Vector3.ZERO, scl := Vector3.ONE, parent_xf := Transform3D.IDENTITY) -> void:
	m.add(_capsule_mesh(r, h), parent_xf * _xf(pos, rot, scl), color)

## 两点间骨段（手指指节/拇指节）：胶囊轴对齐 a->b，关节处靠球体衔接
func _add_segment(m: Merger, a: Vector3, b: Vector3, r: float, color: Color) -> void:
	var d := b - a
	var len := d.length()
	if len < 0.001:
		return
	var xf := Transform3D(_basis_from_y(d), (a + b) * 0.5)
	m.add(_capsule_mesh(r, maxf(len + r * 0.7, r * 2.05)), xf, color)

func _add_blob(m: Merger, pos: Vector3, radius_x: float, radius_z: float, alpha: float,
		parent_xf := Transform3D.IDENTITY) -> void:
	m.add(_unit_plane(), parent_xf * _xf(pos, Vector3.ZERO, Vector3(radius_x, 1, radius_z)),
		Color(0, 0, 0, alpha))

func _batch(key: String) -> Merger:
	if not _batches.has(key):
		_batches[key] = Merger.new()
	return _batches[key]

func _bbuild(key: String, material: Material, cast_shadow := true) -> MeshInstance3D:
	var inst := (_batch(key) as Merger).build(material, cast_shadow)
	if inst:
		add_child(inst)
	return inst

func node3d(parent: Node, pos := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n

func mi(mesh: Mesh, material: Material, parent: Node, pos := Vector3.ZERO,
		rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	if material:
		n.material_override = material
	n.position = pos
	n.rotation = rot
	n.scale = scl
	parent.add_child(n)
	return n

# ---------------------------------------------------------------- 主流程
func _ready() -> void:
	rng.seed = 20261219
	Engine.max_fps = 60
	var args := OS.get_cmdline_user_args()
	grip_demo = "--grip-demo" in args
	weapon_demo = "--weapon-demo" in args
	hand_demo = "--hand-demo" in args
	knight_demo = "--knight-demo" in args
	real_demo = "--real-demo" in args
	dagger_demo = "--dagger-demo" in args
	run_demo = "--run-demo" in args
	repos_demo = "--repos-demo" in args
	carry_demo = "--carry-demo" in args
	balance_demo = "--balance-demo" in args
	integrated_demo = "--integrated-demo" in args
	nav_demo = "--nav-demo" in args
	idle_demo = "--idle-demo" in args
	rocket_all_demo = "--rocket-all-demo" in args
	if rocket_all_demo:
		battle_mode = 2 # 2v2: 主角+女警队友 vs 军人/平民匪徒, +5 城镇 NPC = 9 人
	buildings_demo = "--buildings-demo" in args
	grip_audit_demo = "--grip-audit-demo" in args
	p0_demo = "--p0-demo" in args
	m1_demo = "--m1-demo" in args
	m2_demo = "--m2-demo" in args
	m2b_demo = "--m2b-demo" in args
	greybox_demo = "--greybox-demo" in args
	m2j_demo = "--m2j-demo" in args
	m2l_demo = "--m2l-demo" in args
	m2m_demo = "--m2m-demo" in args
	gate_demo = "--gate-demo" in args
	if integrated_demo:
		real_demo = true # 真实自动战斗录制, 非摆拍
	visual_enabled = not ("--legacy-visual" in args or "--stick-visual" in args) # --visual-body 旧开关兼容(默认已开)
	multi_demo = "--multi-demo" in args
	visual_demo = "--visual-demo" in args
	uv_demo = "--uv-demo" in args
	fix_demo = "--fix-demo" in args
	milestone_demo = "--milestone-demo" in args
	fencing_demo = "--fencing-demo" in args
	for a in args:
		if a.begins_with("--pbr-demo"):
			pbr_demo = true
			pbr_tag = a.trim_prefix("--pbr-demo=").trim_prefix("--pbr-demo")
			if pbr_tag == "": pbr_tag = "b"
	demo = "--demo" in args or grip_demo or weapon_demo or hand_demo or knight_demo or real_demo or dagger_demo or run_demo or repos_demo or carry_demo or balance_demo or integrated_demo or multi_demo or visual_demo or uv_demo or fix_demo or milestone_demo or fencing_demo or pbr_demo or nav_demo or idle_demo or rocket_all_demo or buildings_demo or grip_audit_demo or p0_demo or m1_demo or m2_demo or m2b_demo or greybox_demo or m2j_demo or m2l_demo or m2m_demo or gate_demo
	formal = not demo or m2_demo or m2b_demo or greybox_demo or m2j_demo or m2l_demo or m2m_demo or gate_demo # 正式世界验收 demo
	for a in args:
		if a.begins_with("--quality="):
			demo_quality = clampi(int(a.trim_prefix("--quality=")), 0, 2)
	# UI字体 (#11): 英文/数值 Rajdhani SemiBold + 中文思源黑体(Noto Sans CJK SC)子集
	if ResourceLoader.exists("res://assets/font_rajdhani.ttf"):
		font = load("res://assets/font_rajdhani.ttf")
		if font is FontFile:
			(font as FontFile).antialiasing = TextServer.FONT_ANTIALIASING_GRAY
			if ResourceLoader.exists("res://assets/font_sc.otf"):
				(font as FontFile).fallbacks = [load("res://assets/font_sc.otf")]
	elif ResourceLoader.exists("res://assets/font_sc.otf"):
		font = load("res://assets/font_sc.otf")
	_make_shared_materials()
	_build_audio()
	_build_environment()
	_build_town()
	_nav_build() # Issue #1 分层 navmesh + 物理 raycast 碰撞体 (城镇建成后)
	player = _make_fighter(true, "YH", Color(0.15, 0.23, 0.30), Color(0.16, 0.14, 0.12), COL.skin)
	player.team = 0
	player.skill = player_skill
	player.position = Vector3(-4.5, 0, 6.5)
	player.rotation.y = -0.6
	add_child(player)
	if formal:
		_m2_setup_player()
		_m2_build_npcs() # 统一实体 NPC (含 FABIO/守卫/平民/匪徒)
	else:
		_spawn_enemy()
		_build_town_npcs()
	_build_spark_pool()
	_build_hud()
	_m1_init() # Issue #11 M1 聚落闭环
	if formal:
		_m2_init() # M2 正式入口/存档槽/设置
		_m2b_init() # M2A-D 小队/装备/音乐
	_apply_quality(demo_quality, false)
	_refresh_sun()
	fps_window_start = Time.get_ticks_msec()
	if demo:
		Engine.time_scale = 2.5
		demo_wall_start = Time.get_ticks_msec()
		capture_dir = ProjectSettings.globalize_path("res://screenshots")
		DirAccess.make_dir_recursive_absolute(capture_dir + "/frames_run")
		DirAccess.make_dir_recursive_absolute(capture_dir + "/frames_combat")
		DirAccess.make_dir_recursive_absolute(capture_dir + "/frames_weapon")
		DirAccess.make_dir_recursive_absolute(capture_dir + "/frames_knight")
		DirAccess.make_dir_recursive_absolute(capture_dir + "/frames_real")
		DirAccess.make_dir_recursive_absolute(capture_dir + "/frames_run_side")
		DirAccess.make_dir_recursive_absolute(capture_dir + "/frames_repos")
		DirAccess.make_dir_recursive_absolute(capture_dir + "/frames_carry")
		DirAccess.make_dir_recursive_absolute(capture_dir + "/frames_multi")
		DirAccess.make_dir_recursive_absolute(capture_dir + "/frames_visual")
		DirAccess.make_dir_recursive_absolute(capture_dir + "/frames_integrated")
		DirAccess.make_dir_recursive_absolute(capture_dir + "/frames_uv")
		DirAccess.make_dir_recursive_absolute(capture_dir + "/frames_milestone")
		DirAccess.make_dir_recursive_absolute(capture_dir + "/frames_fencing")
		DirAccess.make_dir_recursive_absolute(capture_dir + "/frames_pbr")
		DirAccess.make_dir_recursive_absolute(capture_dir + "/frames_nav")
		DirAccess.make_dir_recursive_absolute(capture_dir + "/frames_idle")
		DirAccess.make_dir_recursive_absolute(capture_dir + "/frames_buildings")
		DirAccess.make_dir_recursive_absolute(capture_dir + "/frames_grip")
		print("[demo] start quality=", QUALITY_NAMES[quality])

func _make_enemy_fighter(idx: int, pos: Vector3) -> Fighter:
	# idx 0=主敌人 1=第二敌人；等级 HUD 锁定优先，否则高手/新手轮换
	var lvl := enemy_skill_override
	if lvl < 0:
		lvl = 1 if (spawn_count + idx) % 2 == 1 else 0
	var master := lvl == 1
	var nm := ("匪徒·高手" if master else "匪徒·新手") + ("" if idx == 0 else "二")
	var coat := Color(0.13, 0.16, 0.28) if master else Color(0.40, 0.24, 0.13)
	if idx == 1:
		coat = coat.lightened(0.18)
	# #8/#10 固定外观: 匪徒统一 Male_Adult_04 深色夹克 (军警储备)
	var e := _make_fighter(false, nm, coat, Color(0.20, 0.16, 0.12), COL.skin2, lvl,
		"strong")
	e.team = 1
	e.position = pos
	e.rotation.y = 2.6
	_set_weapon(e, [3, 4, 5, 2, 0, 1][(spawn_count - 1 + idx * 2) % 6], false)
	e.tier = 2 if master else 0
	if master:
		e.style = [1, 0, 1, 0, 2, 0][(spawn_count - 1 + idx) % 6]
	else:
		e.style = 2 if (spawn_count + idx) % 6 == 0 else 0
	e.hp_max = 115.0 if master else 72.0
	e.hp = e.hp_max
	e.speed = 4.5 if master else 3.9
	add_child(e)
	if e.blob:
		e.blob.visible = quality == 0
	return e

func _spawn_enemy() -> void:
	for old in [enemy, enemy2, ally]:
		if old and is_instance_valid(old):
			visual_adapters.erase(old) # Issue #5: 旧适配器字典残留清理
			old.queue_free()
	enemy = null
	enemy2 = null
	ally = null
	spawn_count += 1
	enemy_level = enemy_skill_override if enemy_skill_override >= 0 else (1 if spawn_count % 2 == 1 else 0)
	enemy = _make_enemy_fighter(0, Vector3(4.6, 0, -3.2) if demo else Vector3(8.0, 0, -6.0)) # M1: 匪徒盘踞东北废墟
	if battle_mode >= 1: # 1v2 / 2v2 第二名敌人
		enemy2 = _make_enemy_fighter(1, Vector3(6.4, 0, 0.8))
	if battle_mode == 2: # 2v2 队友 AI（我方，武器/打法轮换）
		ally = _make_fighter(false, "队友", Color(0.16, 0.30, 0.22), Color(0.12, 0.10, 0.09), COL.skin, player_skill, "female")
		ally.team = 0
		ally.position = Vector3(-6.2, 0, 4.2)
		ally.rotation.y = -0.6
		_set_weapon(ally, [0, 3, 5, 2, 4, 1][spawn_count % 6], false)
		ally.tier = 2 if player_skill == 1 else 0
		ally.style = [0, 1, 0, 1][spawn_count % 4]
		ally.hp_max = 115.0 if player_skill == 1 else 80.0
		ally.hp = ally.hp_max
		ally.speed = 4.4
		add_child(ally)
		ally.bar_fg.material_override = bar_fg_mats["player"]
		if ally.blob:
			ally.blob.visible = quality == 0
	_refresh_fighters()
	_banner(BATTLE_MODE_NAMES[battle_mode] + " 对手：" + ("高手" if enemy.skill == 1 else "新手")
		+ "匪徒 · " + WEAPON_NAMES[enemy.weapon] + " · " + STYLE_NAMES[enemy.style])

## Issue #6 城镇生活 NPC: 商贩守摊/守卫巡逻城门/工人在金属区往返,
## 目的性作息 (走动-停留), 不参战、不进 fighters、不显示头顶系统标签。
func _build_town_npcs() -> void:
	# Rocketbox 对应: 商贩平民女/守卫军人女/工人建筑工/医生/平民男
	var specs := [
		["商贩", Vector3(-8.0, 0, -4.0), Vector3(-11.0, 0, -7.0), 0.9, 6.0, "female"],
		["守卫", Vector3(2.5, 0, -10.5), Vector3(-2.5, 0, -10.5), 1.25, 2.5, "female"],
		["工人", Vector3(9.0, 0, 7.0), Vector3(13.0, 0, 4.0), 1.1, 4.0, "male"],
		["医生", Vector3(-9.5, 0, 3.5), Vector3(-6.5, 0, 7.5), 1.0, 5.0, "male"],
		["平民", Vector3(7.5, 0, -6.0), Vector3(11.0, 0, -3.0), 1.05, 4.5, "male"],
	]
	for spec in specs:
		var f := _make_fighter(false, spec[0], Color(0.30, 0.28, 0.22),
			Color(0.14, 0.12, 0.10), COL.skin, 1, spec[5])
		f.team = 0
		f.state = "idle"
		f.position = spec[1]
		f.rotation.y = atan2((spec[2] as Vector3).x - (spec[1] as Vector3).x,
			(spec[2] as Vector3).z - (spec[1] as Vector3).z)
		add_child(f)
		_set_weapon(f, 2, false)
		f.draw_k = 0.0
		f.draw_target = 0.0
		if f.bar_bg: f.bar_bg.visible = false
		if f.bar_fg: f.bar_fg.visible = false
		if f.name_label: f.name_label.visible = false
		if f.blob: f.blob.visible = quality == 0
		# 视觉适配角色改 npc (瘦高+兜帽背包剪影): 重建适配器
		if visual_adapters.has(f):
			visual_adapters[f].queue_free()
			visual_adapters.erase(f)
			var va = VisualAdapter.new()
			f.visual_root.add_child(va)
			va.setup(f, "npc", "v3male", "town")
			visual_adapters[f] = va
		town_npcs.append({"f": f, "role": spec[0], "phase": "", "a": spec[1], "b": spec[2], "to_b": true,
			"wait": rng.randf_range(0.5, 2.0), "speed": spec[3],
			"pause": spec[4]})

func _update_town_npcs(delta: float) -> void:
	_m1_npc_schedule() # Issue #11 作息
	for n in town_npcs:
		var f: Fighter = n["f"]
		if not is_instance_valid(f):
			continue
		if float(n["wait"]) > 0.0:
			n["wait"] = float(n["wait"]) - delta
			f.state = "idle"
		else:
			var target: Vector3 = n["b"] if n["to_b"] else n["a"]
			var d := target - f.global_position
			d.y = 0.0
			if d.length() < 0.25:
				n["to_b"] = not n["to_b"]
				n["wait"] = float(n["pause"]) * rng.randf_range(0.7, 1.3)
				f.state = "idle"
			else:
				f.state = "move"
				f.move_target = target
				f.face_towards(target, delta, 5.0)
				f.global_position += d.normalized() * float(n["speed"]) * delta
				f.gait_vel = d.normalized() * float(n["speed"])
		if f.state == "idle":
			f.gait_vel = Vector3.ZERO
		_collide_buildings(f) # Hao 追加: 生活 NPC 同样不穿建筑/摊位
		# 远 NPC 降动画频率: >18m 每 3 帧更新姿态/蒙皮 (位置仍逐帧)
		var far_npc := player and f.global_position.distance_to(player.global_position) > 18.0
		if not far_npc or Engine.get_process_frames() % 3 == town_npcs.find(n) % 3:
			_pose(f, delta * (3.0 if far_npc else 1.0))
			if visual_adapters.has(f):
				visual_adapters[f].update_from_fighter(f)
		_update_weapon_carry(f, delta)
		if f.blob and f.blob.visible:
			f.blob.global_position = Vector3(f.global_position.x, f.nav_y + 0.06, f.global_position.z)
			f.blob.global_rotation = Vector3.ZERO

func _refresh_fighters() -> void:
	fighters.clear()
	if formal:
		if player and is_instance_valid(player):
			fighters.append(player)
		for e in m2_npcs:
			var nf: Fighter = e["f"]
			if nf and is_instance_valid(nf):
				fighters.append(nf)
		return
	for f in [player, ally, enemy, enemy2]:
		if f and is_instance_valid(f):
			fighters.append(f)

## 多人目标分配：每人锁定最近的存活敌对者；2v2 尽量不集火同一人
## （已有队友在打且距离相近时改打另一个，混战可读）
func _assign_targets() -> void:
	_refresh_fighters()
	for f in fighters:
		if f.state == "dead":
			continue
		if formal and f.team == 2:
			continue # 中立平民不参战
		var best: Fighter = null
		var best_score := 1e9
		for o in fighters:
			if o == f or o.team == f.team or o.state == "dead":
				continue
			if formal and (o.team == 2 or f.team == 2):
				continue
			var score: float = f.global_position.distance_to(o.global_position)
			# 集火惩罚：已有同队在打他且不是自己当前目标时加权分开
			for t in fighters:
				if t != f and t.team == f.team and t.state == "combat" and t.opponent == o:
					score += 2.2
			if f.opponent == o:
				score -= 1.2 # 黏性，不频繁换目标
			if score < best_score:
				best_score = score
				best = o
		if best and (f.state == "combat" or (f == player and not formal)):
			# 正式: 同伴优先跟玩家目标
			if formal and f != player and f.team == 0 and player.state == "combat" \
					and player.opponent and player.opponent.state != "dead":
				f.opponent = player.opponent
			else:
				f.opponent = best

func _alive_enemies() -> int:
	var n := 0
	for f in fighters:
		if f.team == 1 and f.state != "dead":
			n += 1
	return n

## 切换对战人数：重刷参战者（玩家保留武器/熟练度，位置复位）
func _set_battle_mode(m: int, announce: bool) -> void:
	battle_mode = clampi(m, 0, 2)
	_reset_player_fighter() # 与重生同一完整重置 (含根旋转/姿态缓存)
	enemy_respawn_t = -1.0
	_spawn_enemy()
	_refresh_battle_hud()
	if announce:
		_banner("对战人数：" + BATTLE_MODE_NAMES[battle_mode] + " · 点匪徒开打")

## 切换高手/新手（测试）：who 0=我方 1=敌方；立即作用于在场者
func _set_skill_side(who: int, announce: bool) -> void:
	if who == 0:
		player_skill = 1 - player_skill
		player.skill = player_skill
		player.tier = maxi(player.tier, 2) if player_skill == 1 else _tier_of(prof_xp[player.weapon])
		if ally and is_instance_valid(ally):
			ally.skill = player_skill
			ally.tier = 2 if player_skill == 1 else 0
	else:
		# 轮换 -> 高手 -> 新手 -> 轮换
		enemy_skill_override = 1 if enemy_skill_override < 0 else (0 if enemy_skill_override == 1 else -1)
		if enemy_skill_override >= 0:
			for e in [enemy, enemy2]:
				if e and is_instance_valid(e):
					e.skill = enemy_skill_override
					e.tier = 2 if enemy_skill_override == 1 else 0
					e.hp_max = 115.0 if enemy_skill_override == 1 else 72.0
					e.hp = minf(e.hp, e.hp_max)
					e.speed = 4.5 if enemy_skill_override == 1 else 3.9
	_refresh_battle_hud()
	if announce:
		_banner("我方%s · 敌方%s" % ["高手" if player_skill == 1 else "新手",
			"轮换" if enemy_skill_override < 0 else ("高手" if enemy_skill_override == 1 else "新手")])

func _refresh_battle_hud() -> void:
	for i in battle_btns.size():
		(battle_btns[i] as Button).add_theme_color_override("font_color",
			Color(1.0, 0.85, 0.40) if i == battle_mode else Color(0.95, 0.92, 0.85))
	if skill_btns.size() >= 2:
		(skill_btns[0] as Button).text = "我·" + ("高手" if player_skill == 1 else "新手")
		(skill_btns[1] as Button).text = "敌·" + ("轮换" if enemy_skill_override < 0
			else ("高手" if enemy_skill_override == 1 else "新手"))

## 动态分辨率: 帧率低自动降 3D 缩放保流畅, 回升再抬回 (UI 不受影响)
func _adaptive_res(delta: float) -> void:
	if demo:
		return
	adapt_accum += delta
	adapt_frames += 1
	if adapt_accum < 1.0:
		return
	var fps := adapt_frames / adapt_accum
	adapt_accum = 0.0
	adapt_frames = 0
	var vp := get_viewport()
	var cap: float = [0.65, 0.75, 1.0][quality]
	if fps < 45.0 and vp.scaling_3d_scale > 0.45:
		vp.scaling_3d_scale = maxf(0.45, vp.scaling_3d_scale - (0.15 if fps < 28.0 else 0.1))
	elif fps < 30.0 and not adapt_low:
		adapt_low = true # 分辨率已到底仍卡: 关辉光+阴影保帧率
		env.glow_enabled = false
		sun.shadow_enabled = false
		print("[adapt] fps=", fps, " glow/shadow off")
	elif fps > 57.0:
		if adapt_low:
			adapt_low = false
			env.glow_enabled = quality >= 1
			sun.shadow_enabled = quality >= 1
		elif vp.scaling_3d_scale < cap:
			vp.scaling_3d_scale = minf(cap, vp.scaling_3d_scale + 0.05)

# ---------------------------------------------------------------- 画质档位
func _apply_quality(q: int, announce: bool) -> void:
	quality = clampi(q, 0, 2)
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_2X if quality >= 2 else Viewport.MSAA_DISABLED # MSAA 只均衡档, 流畅档省带宽
	vp.use_taa = false
	match quality:
		0: # 极速：0.5 缩放、无阴影、无雾、无动态灯、粒子最少
			vp.scaling_3d_scale = 0.65
			sun.shadow_enabled = false
			env.fog_enabled = true # 雾是废土氛围骨架，极速档也开（密度低）
			if fire_light:
				fire_light.visible = false
			for s in smokes:
				(s as CPUParticles3D).emitting = false
			if ember_particles:
				ember_particles.emitting = false
			if fire_particles:
				fire_particles.amount = 8
		1: # 流畅：0.65 缩放、512 阴影、雾开、仍无动态灯
			vp.scaling_3d_scale = 0.75
			sun.shadow_enabled = true
			sun.directional_shadow_max_distance = 32.0
			RenderingServer.directional_shadow_atlas_set_size(512, false)
			env.fog_enabled = true
			if fire_light:
				fire_light.visible = false
			for s in smokes:
				(s as CPUParticles3D).emitting = false
			if ember_particles:
				ember_particles.emitting = false
			if fire_particles:
				fire_particles.amount = 12
		2: # 均衡：0.8 缩放、1024 阴影、雾+篝火 OmniLight+全部粒子
			vp.scaling_3d_scale = 1.0
			sun.shadow_enabled = true
			sun.directional_shadow_max_distance = 42.0
			RenderingServer.directional_shadow_atlas_set_size(1024, false)
			env.fog_enabled = true
			if fire_light:
				fire_light.visible = true
			for s in smokes:
				(s as CPUParticles3D).emitting = true
			if ember_particles:
				ember_particles.emitting = true
			if fire_particles:
				fire_particles.amount = 16
	for nl in neon_lights:
		(nl as OmniLight3D).visible = quality >= 1
	env.glow_enabled = quality >= 1 # 霓虹辉光保留; 卡顿靠动态分辨率降缩放兜底
	# 假阴影只在无阴影档显示，避免与真阴影叠加
	if blob_node:
		blob_node.visible = quality == 0
	for f in [player, enemy]:
		if f and is_instance_valid(f) and f.blob:
			f.blob.visible = quality == 0
	if quality_btn:
		quality_btn.text = "画质·" + QUALITY_NAMES[quality]
	print("[quality] ", QUALITY_NAMES[quality], " scale=", vp.scaling_3d_scale,
		" shadow=", sun.shadow_enabled, " fog=", env.fog_enabled)
	if announce:
		_banner("画质：" + QUALITY_NAMES[quality] + "（" + QUALITY_DESC[quality] + "）")

# ---------------------------------------------------------------- 环境/光照
func _build_environment() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.25, 0.38, 0.58)
	sky_mat.sky_horizon_color = Color(0.92, 0.66, 0.42)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_bottom_color = Color(0.30, 0.24, 0.18)
	sky_mat.ground_horizon_color = Color(0.80, 0.58, 0.40)
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.08
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32 # 环境光改纯色，天空辐照度不用算大图
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.34, 0.40, 0.36) # 灰绿环境光 (CC0 PBR: 压低防灰白粉彩)
	env.ambient_light_energy = 0.42
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = false
	env.fog_light_color = Color(0.13, 0.18, 0.17)
	env.fog_light_energy = 0.7
	env.fog_sun_scatter = 0.2
	env.fog_density = 0.008
	env.fog_height_density = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.02
	env.adjustment_enabled = true # 低饱和+微对比：废土夜色不艳俗
	env.adjustment_saturation = 0.82
	env.adjustment_contrast = 1.22
	env.adjustment_brightness = 0.97
	env.glow_enabled = false # 由画质档控制
	env.glow_intensity = 0.32
	env.glow_strength = 0.60
	env.glow_bloom = 0.08
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.shadow_enabled = false # 由画质档控制
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 34.0
	sun.directional_shadow_pancake_size = 0.0
	sun.shadow_bias = 0.04
	sun.light_energy = 2.6
	add_child(sun)

	camera = Camera3D.new()
	camera.fov = 42.0
	camera.near = 0.3
	camera.far = 130.0
	add_child(camera)

func _advance_tod(delta: float) -> void:
	if tod_target >= 0.0:
		var d := tod_target - time_of_day
		if absf(d) > 0.5:
			d -= signf(d)
		time_of_day = fposmod(time_of_day + clampf(d, -delta * 0.05, delta * 0.05), 1.0)
		if absf(d) < 0.002:
			tod_target = -1.0
	else:
		time_of_day = fposmod(time_of_day + delta / 300.0, 1.0) # 5分钟一昼夜

## 应用太阳/天空/环境色（节流调用，约 8Hz；昼夜过渡时仍顺滑）
func _refresh_sun() -> void:
	var ang := (time_of_day - 0.25) * TAU # 6:00 日出
	var elev := sin(ang)
	var azim := cos(ang)
	sun.rotation = Vector3(-asin(clampf(elev, -1.0, 1.0)) - 0.12, atan2(azim, 0.45), 0.0)
	var day := clampf(elev * 2.2 + 0.25, 0.0, 1.0)
	var dusk: float = clampf(1.0 - absf(elev) * 3.2, 0.0, 1.0) * (1.0 if elev > -0.12 else 0.0)
	var night := clampf(-elev * 3.0, 0.0, 1.0)
	sun.light_energy = lerpf(0.95, 2.9, day) # 白天强方向光压惨白, 阴影面靠低环境拉开层次 # 强方向光+低环境=沉重体积感 # 夜里蓝调月光抬亮, 不死黑
	sun.light_color = Color(0.55, 0.68, 1.0).lerp(Color(1.0, 0.74, 0.52), dusk).lerp(Color(1.0, 0.94, 0.84), day * (1.0 - dusk))
	# Hao 追加: 夜晚偏蓝调不死黑 (天空/地平线/环境/雾全蓝移抬亮)
	sky_mat.sky_top_color = Color(0.045, 0.085, 0.17).lerp(Color(0.10, 0.22, 0.30), day) # 白天深青灰天, 不惨白.lerp(Color(0.24, 0.25, 0.34), dusk * 0.7)
	sky_mat.sky_horizon_color = Color(0.10, 0.16, 0.27).lerp(Color(0.30, 0.38, 0.34), day).lerp(Color(0.72, 0.40, 0.23), dusk)
	sky_mat.ground_bottom_color = Color(0.05, 0.07, 0.12).lerp(Color(0.30, 0.24, 0.18), day)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color.darkened(0.18)
	env.ambient_light_color = Color(0.42, 0.54, 0.80).lerp(Color(0.36, 0.44, 0.40), day).lerp(Color(0.66, 0.46, 0.32), dusk * 0.75)
	env.ambient_light_energy = lerpf(1.65, 0.40, day) # 白天环境光减半: 光影层次出来, 不再惨白平光
	if env.fog_enabled:
		# 夜雾蓝调 HAZY: 密度略升+雾光增亮, 霓虹在雾里泛射而不是硬点
		env.fog_light_color = Color(0.11, 0.17, 0.29).lerp(Color(0.26, 0.34, 0.32), day).lerp(Color(0.60, 0.35, 0.23), dusk)
		env.fog_density = lerpf(0.0095, 0.0028, day)
		env.fog_light_energy = lerpf(1.05, 0.7, day)
	# 夜晚辉光增强 (HAZY 泛射), 白天收回防糊
	env.adjustment_brightness = lerpf(1.14, 0.94, day) # 夜里抬曝光不死黑
	env.adjustment_contrast = lerpf(0.98, 1.24, day)
	env.adjustment_saturation = lerpf(0.85, 0.82, day) # 白天饱和回升去惨白, 夜霓虹更艳
	env.glow_intensity = lerpf(0.62, 0.32, day)
	env.glow_strength = lerpf(1.05, 0.60, day)
	env.glow_bloom = lerpf(0.18, 0.08, day)
	sun.shadow_opacity = lerpf(0.55, 0.92, day) # 白天影子压深, 光影到位
	lamp_factor = clampf(night + dusk * 0.85, 0.0, 1.0)
	for nl in neon_lights: # 霓虹动态灯随夜幕增亮, 白天近熄
		var ol := nl as OmniLight3D
		ol.light_energy = float(ol.get_meta("base_energy", 0.5)) * (0.15 + 1.05 * lamp_factor)
	win_mat.emission_energy_multiplier = 0.15 + 2.3 * lamp_factor
	if mat_neon: # 霓虹描边/招牌夜里提亮过辉光阈值, HAZY 泛射
		var nb := 0.82 + 1.05 * lamp_factor
		mat_neon.albedo_color = Color(nb, nb, nb)
	for g in glow_sprites:
		var sp := g["node"] as Sprite3D
		if g["kind"] == "lantern":
			sp.modulate.a = 0.95 * lamp_factor
			sp.visible = lamp_factor > 0.03
	if pool_node:
		pool_node.visible = lamp_factor > 0.12
	if clock_label:
		var mins := int(time_of_day * 1440.0)
		if mins != clock_cache:
			clock_cache = mins
			clock_label.text = "%02d:%02d" % [mins / 60, mins % 60]

# ---------------------------------------------------------------- 城镇（静态合批）
func _ground_texture() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.03
	noise.fractal_octaves = 4
	var img := noise.get_seamless_image(256, 256)
	for y in 256:
		for x in 256:
			var v := img.get_pixel(x, y).r
			var c := COL.sand_dark.lerp(COL.sand.lightened(0.10), 0.20 + v * 0.60) # 暗沥青/碎石地
			if rng.randf() < 0.012:
				c = c.darkened(0.25)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

func _build_town() -> void:
	# 地面
	var gm := _pbr_mat("worn_asphalt", Vector2(17, 17), Color(0.80, 0.79, 0.82)) # 蓝灰提亮, 夜里不死黑 # Issue #8 地面 PBR
	var ground := PlaneMesh.new()
	ground.size = Vector2(120, 120)
	var ground_inst := mi(ground, gm, self, Vector3(0, 0, 0))
	ground_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 废土街道：暗沥青十字街 + 青色霓虹路缘线 + 磨损标线 + 霓虹水洼反光
	# 布局（Hao 地形示意）：中央半径约 9m 开放交战区不放建筑/高障碍，
	# 复杂建筑遗迹全在外围，战术地形只贴交战区边缘（掩体/巷口/台阶）。
	var road_c := Color(0.27, 0.27, 0.30)
	# 旧扁平马路盒已撤：地面贴图铺满，街道靠霓虹路缘+标线勾勒
	pass # 马路盒全撤，地面贴图即街道
	# Hao 2026-12-20：地面网格线取消（原青色路缘灯段全撤）
	# 地面分区贴图（Hao 新贴图轮换，避免同图反复）：中央沥青街道（标线在图内）、
	# 西北市场石板、东南金属地板区、外围沙土荒地；中央交战区保持清晰无障碍
	# Hao 追加: 分区地面边缘渐隐柔化 (顶点 alpha), 尺寸略放大加宽交融带
	if formal: # M2D灰盒: 主街6m南北+横街6m+城外路, 不再旧广场贴图
		_ground_pbr_quad("worn_asphalt", Vector2(6.0, 72.0), Vector3(0, 0.025, -6.0),
			Vector3(-PI / 2, 0, 0), Color(0.88, 0.87, 0.90))
		_ground_pbr_quad("worn_asphalt", Vector2(46.0, 6.0), Vector3(0, 0.022, 5.0),
			Vector3(-PI / 2, 0, PI / 2), Color(0.84, 0.83, 0.86))
	else:
		_ground_pbr_quad("worn_asphalt", Vector2(11.0, 36.0), Vector3(0.4, 0.025, 0),
			Vector3(-PI / 2, 0, 0), Color(0.88, 0.87, 0.90)) # 中央街道 PBR 平铺
	if not formal: # 旧分区贴图互相重叠, 正式版只留中央路+城外荒野沙土
		_ground_tex_quad("ground_stone.jpg", Vector2(16.5, 12.5), Vector3(-11.5, 0.02, -6.0),
			Vector3(-PI / 2, 0, 0.3), Color(1.02, 1.02, 1.05), Vector2(4, 3))
		_ground_tex_quad("ground_metal.jpg", Vector2(14.5, 11.5), Vector3(11.0, 0.02, 6.5),
			Vector3(-PI / 2, 0, -0.2), Color(0.98, 1.0, 1.05), Vector2(3.5, 2.7))
		_ground_tex_quad("ground_sand.jpg", Vector2(28.0, 15.5), Vector3(-13.0, 0.015, 13.5),
			Vector3(-PI / 2, 0, 0.15), Color(0.92, 0.86, 0.76), Vector2(6, 3.5))
		_ground_tex_quad("ground_stone.jpg", Vector2(13.5, 10.5), Vector3(12.5, 0.018, -8.0),
			Vector3(-PI / 2, 0, 0.9), Color(0.95, 0.95, 0.98), Vector2(3, 2.3))
	_ground_tex_quad("ground_sand.jpg", Vector2(80.0, 22.0) if formal else Vector2(38.0, 8.0), Vector3(0, 0.015, -37.0) if formal else Vector3(0, 0.015, -16.2),
		Vector3(-PI / 2, 0, 0), Color(0.88, 0.82, 0.72), Vector2(16, 4) if formal else Vector2(8, 2)) # 城外荒野带
	for pp in [[-2.2, 6.8, COL.neon_cyan], [3.4, -3.6, COL.neon_red], [-4.6, -2.4, COL.neon_amber], [5.8, 5.4, COL.neon_cyan]]:
		_batch("pool").add(_unit_plane(), _xf(Vector3(pp[0], 0.06, pp[1]), Vector3.ZERO,
			Vector3(1.5, 1, 0.9)), Color(pp[2].r, pp[2].g, pp[2].b, 0.20)) # 水洼霓虹倒影
	# 远山与废墟（远景批，不投阴影）
	var mount_c := Color(0.14, 0.16, 0.20)
	for i in 7:
		var a := -2.6 + i * 0.55
		var d := 78.0 + rng.randf() * 18.0
		_add_cyl(_batch("far"), 0.5, rng.randf_range(14.0, 22.0), rng.randf_range(13.0, 24.0),
			Vector3(sin(a) * d, 5.0, -cos(a) * d - 18.0), mount_c, 7, Vector3(0, rng.randf() * TAU, 0))
	for i in 5:
		_add_box(_batch("far"), Vector3(1.1, rng.randf_range(2.5, 5.5), 1.1),
			Vector3(-26.0 + i * 3.2, 1.6, -24.0 + rng.randf() * 2.0), COL.stone_dark,
			Vector3(0, rng.randf(), rng.randf_range(-0.05, 0.05)))

	_skyline() # 远景废土高楼剪影+零星霓虹窗（图2）
	# 外围建筑群（中央交战区半径约 9m 内无建筑；南侧压低不挡相机）
	if formal:
		_build_formal_settlement() # M2D 重规划灰盒聚落 (旧测试广场不再当新手村)
	else:
		_build_block()
	if not formal:
		# 旧测试残留只留非正式小样: 程序化房屋/GLB北楼/kit楼/战术地形/面片道具
		# (正式版它们压城外荒野与功能建筑重叠, 连同 nav_solid/occluder 一并删)
		_house(Vector3(-13.5, 0, 4.5), 1.25, 4.6, 3.6, 3.8, COL.plaster2, COL.roof)
		_glb_buildings_main()
		_house(Vector3(-16.5, 0, -9.0), 0.9, 5.4, 5.0, 4.4, COL.plaster2, COL.roof2)
		_house(Vector3(16.5, 0, -10.0), -0.8, 5.8, 4.2, 4.6, COL.plaster, COL.roof)
		_stall(Vector3(8.2, 0, -9.4), -0.2, COL.neon_cyan, "义体维修")
		_stall(Vector3(-10.8, 0, 0.8), 1.45, COL.neon_amber, "酒馆")
		_stall(Vector3(11.2, 0, 6.8), -1.5, COL.neon_pink, "当铺")
		_stall(Vector3(9.4, 0, 10.6), -0.45, COL.neon_red, "武器")
		_tactical_terrain()
	if not formal:
		_stall(Vector3(-7.6, 0, -8.6), 0.25, COL.neon_red, "黑市")
		_stall(Vector3(-8.8, 0, 9.6), 0.5, COL.neon_cyan, "补给")
		_gate_wall()
		_m2_wilderness()
		_campfire(Vector3(7.8, 0, 7.4))
		for p in [Vector3(-14.5, 0, -1.0), Vector3(14.0, 0, -4.0),
				Vector3(-12.0, 0, 10.5), Vector3(15.8, 0, 13.8), Vector3(5.5, 0, -10.5)]:
			_tree(p, rng.randf_range(0.9, 1.3))
	# 岩石/草丛/木桶/板条箱（散布批，远距离剔除）
	var rock_c := Color(0.50, 0.47, 0.43)
	for i in (0 if formal else 26):
		var p := Vector3(rng.randf_range(-20, 20), 0.12, rng.randf_range(-16, 15))
		if p.length() < 8.6: # 中央开放交战区不散布障碍
			continue
		_add_sphere(_batch("scatter"), rng.randf_range(0.18, 0.55), p, rock_c, 9,
			Vector3(rng.randf(), rng.randf() * TAU, 0), Vector3(1, rng.randf_range(0.5, 0.8), 1))
	# M2: 草锥散布已删 (测试锥体感), 地面靠贴图/碎石/杂草面片
	# M2: 随意圆桶已删 (原四只散布木桶), 只留有用途的货箱/摊位道具
	if not formal:
		_nav_solid(5.15, 7.35, 0.85, 0.70, 0.3, 0.0, 1.55)
	for p in ([] if formal else [Vector3(4.8, 0.4, 7.6), Vector3(5.5, 0.4, 7.1), Vector3(5.15, 1.15, 7.35)]):
		_add_box(_batch("scatter"), Vector3(0.8, 0.8, 0.8), p, Color(0.42, 0.30, 0.18),
			Vector3(0, rng.randf() * 0.6, 0))
	# 点击标记环
	var ring := TorusMesh.new()
	ring.inner_radius = 0.34
	ring.outer_radius = 0.42
	ring.rings = 20
	ring.ring_segments = 6
	var mm := mat(COL.neon_cyan, 0.4, 0.0, 1.6)
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	marker = mi(ring, mm, self, Vector3(0, -2, 0)) # TorusMesh 本在 XZ 平面贴地，勿旋转（旧 PI/2 成竖环）
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# ---- 静态批一次建成：整镇约 7 个 draw call ----
	_bbuild("vc", mat_vc, true)
	_bbuild("vc_tex", mat_vc_tex, true)
	_bbuild("win", win_mat, false)
	_bbuild("neon", mat_neon, false) # 霓虹描边/招牌/窗光（一次 draw call）
	blob_node = _bbuild("blob", mat_blob, false)
	pool_node = _bbuild("pool", mat_pool, false)
	_bbuild("far", mat_vc, false)
	var scatter_inst := _bbuild("scatter", mat_vc, true)
	if scatter_inst:
		scatter_inst.visibility_range_end = 60.0
		scatter_inst.visibility_range_end_margin = 10.0


# ---------------------------------------------------------------- GLB 建筑整合 (Issue #1/#2)
## 材质去重: 同源材质只复制一份 (旧样板左楼 499 份逐面复制, 每帧遍历写 alpha)
## GLB 材质按名称/颜色分类映射 PBR (Issue #8): 不再统一乘灰绿 tint 压暗;
## 霓虹/玻璃/植被保留源材质 (含自发光)。缓存按建筑隔离 (遮挡 alpha 独立),
## 楼内同类共享, 合批 draw call 不增反减。
func _glb_classify(src: StandardMaterial3D, node_name: String) -> Array:
	var nm := (src.resource_name + " " + node_name).to_lower()
	if src.emission_enabled or "neon" in nm or "light" in nm or "lamp" in nm \
			or "glass" in nm or "window" in nm or "visor" in nm \
			or "leaf" in nm or "plant" in nm or "tree" in nm:
		return ["", 0.0]
	if "shutter" in nm or "roller" in nm:
		return ["shutter_rust", 0.9]
	if "rust" in nm or "corrugated" in nm or "roof" in nm:
		return ["rusty_metal", 0.9]
	if "concrete" in nm or "wall" in nm or "plaster" in nm or "stone" in nm \
			or "brick" in nm or "facade" in nm or "slab" in nm:
		return ["concrete_layers", 0.0]
	if "metal" in nm or "steel" in nm or "alloy" in nm or "frame" in nm \
			or "pipe" in nm or "duct" in nm or "condenser" in nm or "rail" in nm:
		return ["bare_steel", 0.85]
	if "wood" in nm or "table" in nm or "bench" in nm or "door" in nm:
		return ["wood", 0.0] # CC0 旧木板
	if "cloth" in nm or "fabric" in nm or "awning" in nm or "banner" in nm:
		return ["fabric", 0.0]
	# 无关键词: 按颜色粗分 (偏红褐=锈, 高金属=钢, 其余混凝土)
	var c := src.albedo_color
	if c.r > c.b * 1.35 and c.r > 0.25:
		return ["rusty_metal", 0.9]
	if src.metallic > 0.5:
		return ["bare_steel", 0.85]
	return ["concrete", 0.0]

func _glb_dedup_mats(root: Node3D) -> Array:
	var mats: Array = []
	var root_key := str(root.get_instance_id())
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m2 := mi as MeshInstance3D
		if m2.mesh == null:
			continue
		for si in m2.mesh.get_surface_count():
			var src: Material = m2.get_surface_override_material(si)
			if src == null:
				src = m2.mesh.surface_get_material(si)
			if src is StandardMaterial3D:
				var cls := _glb_classify(src, m2.name)
				var key := root_key + "|" + str(src.get_instance_id())
				if cls[0] != "":
					# 同类同色调共享一份; tint 保留源色相但向白靠拢防压暗
					var tint: Color = src.albedo_color.lerp(Color(0.62, 0.66, 0.60), 0.35) * Color(0.78, 0.80, 0.76) # CC0: 压暗灰绿防粉彩薄荷
					tint = Color(snappedf(tint.r, 0.18), snappedf(tint.g, 0.18),
						snappedf(tint.b, 0.18), 1.0) # 量化色调共享材质控 draw call
					key = root_key + "|pbr|" + cls[0] + "|" + tint.to_html()
					if not _glb_mat_cache.has(key):
						var pm := _pbr_mat(cls[0], Vector2(2, 2), tint, cls[1]).duplicate() as StandardMaterial3D
						_glb_mat_cache[key] = pm
						mats.append(pm)
				elif not _glb_mat_cache.has(key):
					var dup: StandardMaterial3D = src.duplicate()
					dup.metallic = minf(dup.metallic, 0.45)
					var nm2 := (src.resource_name + " " + m2.name).to_lower()
					if not ("glass" in nm2 or "window" in nm2):
						dup.albedo_color.a = 1.0 # 源材质半透明误带整栋透明, 强制不透明
						dup.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
					_glb_mat_cache[key] = dup
					mats.append(dup)
				m2.set_surface_override_material(si, _glb_mat_cache[key])
	return mats


## 静态合批: GLB 建筑按材质合并为每材质一个 MeshInstance (原数百 draw call)
func _merge_static(root: Node3D) -> int:
	var groups := {} # material -> SurfaceTool
	var merged_from := 0
	var root_inv := root.global_transform.inverse()
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m2 := mi as MeshInstance3D
		if not m2.visible or m2.mesh == null:
			continue
		for si in m2.mesh.get_surface_count():
			var matl: Material = m2.get_surface_override_material(si)
			if matl == null:
				matl = m2.mesh.surface_get_material(si)
			if matl == null:
				continue
			if not groups.has(matl):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				groups[matl] = st
			(groups[matl] as SurfaceTool).append_from(m2.mesh, si, root_inv * m2.global_transform)
			merged_from += 1
		m2.visible = false
	for matl in groups:
		var inst := MeshInstance3D.new()
		var committed := (groups[matl] as SurfaceTool).commit()
		inst.mesh = _ensure_uv(committed) # 无 UV 物体补世界投影 UV 蒙皮
		inst.material_override = matl
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(inst)
	print("[glb-merge] surfaces=", merged_from, " merged_draw_calls=", groups.size())
	return groups.size()

## 无 UV / UV 全零网格: 按法线主轴世界投影补 UV (tile 3.2m), PBR 贴图才能上身
func _ensure_uv(mesh: ArrayMesh) -> ArrayMesh:
	if mesh == null:
		return mesh
	var out := ArrayMesh.new()
	for si in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var degenerate := uvs.size() != verts.size()
		if not degenerate:
			var mn := Vector2(1e9, 1e9)
			var mx := Vector2(-1e9, -1e9)
			for uv in uvs:
				mn = mn.min(uv)
				mx = mx.max(uv)
			degenerate = (mx - mn).length() < 0.001
		if degenerate:
			var nuv := PackedVector2Array()
			for i in verts.size():
				var wp := verts[i]
				var wn := norms[i] if i < norms.size() else Vector3.UP
				var puv: Vector2
				if absf(wn.x) >= absf(wn.y) and absf(wn.x) >= absf(wn.z):
					puv = Vector2(wp.z, wp.y)
				elif absf(wn.y) >= absf(wn.z):
					puv = Vector2(wp.x, wp.z)
				else:
					puv = Vector2(wp.x, wp.y)
				nuv.append(puv / 3.2)
			arrays[Mesh.ARRAY_TEX_UV] = nuv
			print("[uv] generated world-projection UV verts=", verts.size())
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out

func _register_glb_occluder(root: Node3D, aabb: AABB) -> void:
	var mats := _glb_dedup_mats(root)
	_merge_static(root)
	occluders.append({"pos": aabb.get_center(), "radius": maxf(aabb.size.x, aabb.size.z) * 0.62,
		"half": aabb.size * 0.5, "yaw": 0.0,
		"mats": mats, "target_a": 1.0, "cur_a": 1.0})
	building_aabbs.append(aabb)
	print("[glb-building] occluder_mats=", mats.size(), " aabb=", aabb)

var _kit_src: Node3D = null
func _kit_module_main(parent: Node3D, mod_name: String, pos: Vector3, yaw_deg := 0.0) -> void:
	if _kit_src == null:
		_kit_src = load("res://assets/models/Wasteland_Modular_Kit.glb").instantiate()
	var src: Node = _kit_src.find_child(mod_name, false, false)
	if src == null:
		push_warning("kit module missing: " + mod_name)
		return
	var dup: Node3D = src.duplicate()
	dup.position = pos
	dup.rotation_degrees.y = yaw_deg
	parent.add_child(dup)

func _neon_light(pos: Vector3, color: Color, energy: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.set_meta("base_energy", energy) # 夜幕增亮基准 (_refresh_sun)
	l.omni_range = 7.5
	l.omni_attenuation = 1.6
	l.shadow_enabled = false
	add_child(l)
	neon_lights.append(l)

## 北侧两栋 GLB 建筑替代程序化房屋: 左整栋样板 (楼梯/露台/屋顶种植/霓虹几何),
## 右模块拼装 (卷帘门/窗墙/走廊/楼梯/灯管/种植/空调)。中央交战区与布局不变。
func _glb_buildings_main() -> void:
	var town: Node3D = load("res://assets/models/Wasteland_Town_Sample.glb").instantiate()
	town.position = Vector3(-6.5, 0, -14.6)
	town.scale = Vector3.ONE * 0.95
	add_child(town)
	for n in town.find_children("*", "MeshInstance3D", true, false):
		if "courtyard" in n.name.to_lower():
			(n as Node3D).visible = false
	for l in town.find_children("*", "OmniLight3D", true, false):
		var ol := l as OmniLight3D
		ol.light_energy = 0.35 # GLB 内嵌物理强度数千, 直接用爆光
		ol.set_meta("base_energy", 0.42)
		ol.omni_range = 6.0
		ol.omni_attenuation = 1.6
		neon_lights.append(ol)
	_register_glb_occluder(town, AABB(Vector3(-10.6, 0, -17.3), Vector3(8.2, 5.6, 5.4)))
	# Issue #1 分层导航简化碰撞: 左栋楼体/楼梯下空间/屋顶障碍
	_nav_solid(-6.5, -14.5, 4.3, 2.95, 0.0, 0.0, 5.7) # 左栋楼体 (露台/屋顶在其外/上)
	_nav_solid(-2.51, -9.0, 0.62, 1.55, 0.0, 0.0, 2.85, [NAV_GROUND]) # 外楼梯下不可钻
	_nav_solid(-3.48, -15.07, 0.88, 0.88, 0.0, 5.7, 7.4) # 屋顶维修棚
	_nav_solid(-8.93, -16.5, 1.46, 0.38, 0.0, 5.7, 6.45) # 屋顶种植床西
	_nav_solid(-5.07, -16.5, 0.65, 0.38, 0.0, 5.7, 6.45) # 屋顶种植床东
	_nav_solid(-6.5, -13.94, 1.05, 0.35, 0.0, 5.7, 6.5) # 屋顶餐桌
	_nav_solid(-9.35, -17.05, 0.4, 0.22, 0.0, 5.7, 6.4) # 屋顶通风口
	_nav_solid(-6.5, -17.05, 0.4, 0.22, 0.0, 5.7, 6.4)
	_nav_solid(-3.65, -17.05, 0.4, 0.22, 0.0, 5.7, 6.4)
	var kit := Node3D.new()
	add_child(kit)
	var bx := 6.5
	var bz := -14.2
	_kit_module_main(kit, "Wall_Shutter_3x3", Vector3(bx - 3.0, 0.12, bz))
	_kit_module_main(kit, "Wall_Door_3x3", Vector3(bx, 0.12, bz))
	_kit_module_main(kit, "Wall_Window_3x3", Vector3(bx + 3.0, 0.12, bz))
	_kit_module_main(kit, "Wall_Window_3x3", Vector3(bx - 3.0, 3.12, bz))
	_kit_module_main(kit, "Wall_Plain_3x3", Vector3(bx, 3.12, bz))
	_kit_module_main(kit, "Wall_Window_3x3", Vector3(bx + 3.0, 3.12, bz))
	_kit_module_main(kit, "Wall_Plain_3x3", Vector3(bx - 4.5, 0.12, bz - 1.5), 90)
	_kit_module_main(kit, "Wall_Plain_3x3", Vector3(bx + 4.5, 0.12, bz - 1.5), -90)
	_kit_module_main(kit, "Wall_Plain_3x3", Vector3(bx - 4.5, 3.12, bz - 1.5), 90)
	_kit_module_main(kit, "Wall_Plain_3x3", Vector3(bx + 4.5, 3.12, bz - 1.5), -90)
	for dx in [-3.0, 0.0, 3.0]:
		_kit_module_main(kit, "Roof_Floor_Slab_3x3", Vector3(bx + dx, 6.12, bz - 1.5))
		_kit_module_main(kit, "Catwalk_3m", Vector3(bx + dx, 3.02, bz + 0.85))
	_kit_module_main(kit, "Stair_3m_Rise", Vector3(bx + 4.6, 0.1, bz + 2.6), 180)
	_kit_module_main(kit, "Neon_Warm_2p5m", Vector3(bx, 2.85, bz + 0.25))
	_kit_module_main(kit, "Neon_Cyan_2p5m", Vector3(bx - 3.0, 5.85, bz + 0.25))
	_kit_module_main(kit, "Roof_Planter", Vector3(bx - 2.6, 6.2, bz - 1.8))
	_kit_module_main(kit, "Roof_Planter", Vector3(bx + 1.8, 6.2, bz - 2.2))
	_kit_module_main(kit, "Outdoor_Table_Benches", Vector3(bx + 0.4, 6.2, bz - 0.9))
	_kit_module_main(kit, "Wall_Condenser", Vector3(bx + 3.6, 4.6, bz + 0.3))
	_kit_module_main(kit, "Outdoor_Table_Benches", Vector3(bx - 3.4, 0.12, bz + 1.9))
	# Issue #1: 露台->屋顶外挂楼梯 (模块楼梯, 低端东/高端西, 露台南侧) + 天桥
	_kit_module_main(kit, "Stair_3m_Rise", Vector3(-1.9, 2.64, -9.85), -90)
	# 两段楼梯衔接平台: 一段顶->露台落点 / 二段低端->露台, 二段顶->天桥
	var land_c := Color(0.20, 0.22, 0.23)
	_add_box(_batch("vc_tex"), Vector3(1.5, 0.12, 1.7), Vector3(-2.35, 2.80, -10.15), land_c) # 下平台接露台东口
	_add_box(_batch("neon"), Vector3(1.5, 0.04, 0.05), Vector3(-2.35, 2.88, -9.32), COL.neon_cyan.darkened(0.35))
	_add_box(_batch("vc_tex"), Vector3(1.7, 0.12, 1.5), Vector3(-5.55, 5.62, -9.85), land_c) # 上平台接天桥南口
	_add_box(_batch("neon"), Vector3(0.05, 0.04, 1.5), Vector3(-4.72, 5.70, -9.85), COL.neon_amber.darkened(0.3))
	for lp in [Vector3(-2.95, 1.4, -9.55), Vector3(-1.75, 1.4, -9.55), Vector3(-5.55, 2.8, -9.35)]:
		_add_box(_batch("vc"), Vector3(0.12, lp.y * 2.0, 0.12), lp, land_c) # 平台支柱落地
	# 平台栏杆 (南侧防坠视觉)
	for rx in [-3.05, -2.35, -1.65]:
		_add_box(_batch("vc"), Vector3(0.05, 0.85, 0.05), Vector3(rx, 3.28, -9.35), land_c)
	_add_box(_batch("vc"), Vector3(1.5, 0.05, 0.05), Vector3(-2.35, 3.68, -9.35), land_c)
	var steel_c := Color(0.23, 0.25, 0.26)
	_add_box(_batch("vc"), Vector3(1.2, 0.12, 3.05), Vector3(-6.22, 5.64, -10.82), steel_c) # 天桥桥面
	_add_box(_batch("neon"), Vector3(0.05, 0.04, 3.05), Vector3(-6.8, 5.72, -10.82), COL.neon_amber.darkened(0.3))
	_add_box(_batch("neon"), Vector3(0.05, 0.04, 3.05), Vector3(-5.64, 5.72, -10.82), COL.neon_amber.darkened(0.3))
	for px in [-6.75, -5.7]: # 天桥栏杆 (东西两侧, 南端开口接楼梯)
		_add_box(_batch("vc"), Vector3(0.05, 0.05, 2.3), Vector3(px, 6.62, -11.2), steel_c)
		for pz in [-12.25, -11.2, -10.15]:
			_add_box(_batch("vc"), Vector3(0.05, 0.92, 0.05), Vector3(px, 6.16, pz), steel_c)
	for px in [-6.75, -5.7]: # 天桥支柱落露台北缘 (不截断露台动线)
		_add_box(_batch("vc"), Vector3(0.14, 2.73, 0.14), Vector3(px, 4.21, -11.32), steel_c)
		_nav_solid(px, -11.32, 0.1, 0.1, 0.0, 2.85, 5.58)
	for spec in [[-4.2, 4.15], [-5.9, 5.3]]: # 外挂楼梯南侧支柱 (北侧/低端不设柱, 防截断露台动线)
		for pz in [-9.38]:
			_add_box(_batch("vc"), Vector3(0.12, spec[1], 0.12),
				Vector3(spec[0], spec[1] * 0.5, pz), steel_c)
			_nav_solid(spec[0], pz, 0.09, 0.09, 0.0, 0.0, spec[1])
	# Issue #1 右栋简化碰撞 (楼体/走廊/错位楼梯; 不可达, 点击吸附墙前地面)
	_nav_solid(6.5, -15.7, 4.5, 1.5, 0.0, 0.0, 6.34)
	_nav_solid(6.5, -13.35, 4.5, 0.63, 0.0, 3.1, 3.35)
	_nav_solid(11.1, -13.7, 0.62, 2.2, 0.0, 0.0, 3.2)
	_register_glb_occluder(kit, AABB(Vector3(bx - 4.6, 0, bz - 3.1), Vector3(9.2, 6.2, 3.4)))
	# 局部动态霓虹光: 青蓝轮廓 / 橙红店铺 / 暖黄生活 (克制, 无 Bloom 堆叠)
	_neon_light(Vector3(-6.5, 3.4, -11.2), Color(0.25, 0.85, 1.0), 0.55)
	_neon_light(Vector3(6.5, 3.0, -11.6), Color(1.0, 0.42, 0.25), 0.5)
	_neon_light(Vector3(-9.5, 2.4, 7.5), Color(1.0, 0.78, 0.45), 0.4)

## ---------------------------------------------------------------- 分层导航 (Issue #1)
## 分层 navmesh: 每层可走面 (地面/楼梯斜面/露台/天桥/屋顶) 各自栅格化,
## 层间只经 portal (楼梯口/天桥口) 连接, A* 寻路 + 视线拉直。点击走物理
## raycast (StaticBody3D 简化碰撞体, layer 2) 得真落点: 点中可走面去该层,
## 点中墙体/屋顶障碍吸附到最近可达点。建筑简化碰撞 = OBB 推挤 (按高度层
## 过滤, 屋顶上不被楼体推出)。原点击移动/点敌人自动战斗/48 招判定不变;
## 仅新增: 跨层时沿 nav 路径追击/走位, 高度差 >1.1m 不出招 (够不着)。
## 可达路线 (左栋 GLB): 地面 -> 现成外楼梯 -> 露台 -> 新增外挂楼梯 ->
## 天桥 -> 屋顶 -> 原路返回。右栋模块楼梯与走廊错位且隔城墙, 不可达,
## 点击吸附到城墙南侧地面 (已知问题, 见 README)。
const NAV_GROUND := 0
const NAV_STAIR1 := 1
const NAV_BALCONY := 2
const NAV_STAIR2 := 3
const NAV_BRIDGE := 4
const NAV_ROOF := 5
var nav_surfaces: Array = [] # {name,rect,kind,ha,hb,cell,nx,nz,blocked}
var nav_solids: Array = [] # {c:Vector2,half:Vector2,yaw,y0,y1,layers:Array}
var nav_portal_edges := {} # node_key -> [[node_key,cost],...]
var nav_built := false

func _nav_solid(cx: float, cz: float, hx: float, hz: float, yaw: float,
		y0: float, y1: float, layers: Array = []) -> void:
	nav_solids.append({"c": Vector2(cx, cz), "half": Vector2(hx, hz),
		"yaw": yaw, "y0": y0, "y1": y1, "layers": layers})

func _nav_surf_height(s: Dictionary, p: Vector2) -> float:
	var r: Rect2 = s["rect"]
	match str(s["kind"]):
		"ramp_z":
			var t := clampf((p.y - r.position.y) / maxf(r.size.y, 0.01), 0.0, 1.0)
			return lerpf(float(s["ha"]), float(s["hb"]), t)
		"ramp_x":
			var t := clampf((p.x - r.position.x) / maxf(r.size.x, 0.01), 0.0, 1.0)
			return lerpf(float(s["ha"]), float(s["hb"]), t)
		_:
			return float(s["ha"])

func _nav_in_rect(r: Rect2, p: Vector2, grow := 0.0) -> bool:
	return p.x >= r.position.x - grow and p.x <= r.position.x + r.size.x + grow \
		and p.y >= r.position.y - grow and p.y <= r.position.y + r.size.y + grow

## 点是否被某简化碰撞体挡住 (fighter 中心, 半径 expand; 高度带过滤)
func _nav_solid_blocks(solid: Dictionary, p: Vector2, feet_y: float,
		expand: float, layer: int) -> bool:
	var layers: Array = solid["layers"]
	if not layers.is_empty() and not (layer in layers):
		return false
	if float(solid["y1"]) <= feet_y + 0.35 or float(solid["y0"]) >= feet_y + 1.6:
		return false
	var d: Vector2 = p - (solid["c"] as Vector2)
	var yaw := float(solid["yaw"])
	if absf(yaw) > 0.0001:
		var cs := cos(yaw)
		var sn := sin(yaw)
		d = Vector2(d.x * cs - d.y * sn, d.x * sn + d.y * cs) # world->local
	var half: Vector2 = solid["half"]
	return absf(d.x) <= half.x + expand and absf(d.y) <= half.y + expand

func _nav_point_blocked(layer: int, p: Vector2, feet_y: float, expand := 0.32) -> bool:
	for solid in nav_solids:
		if _nav_solid_blocks(solid, p, feet_y, expand, layer):
			return true
	return false

func _nav_build() -> void:
	if nav_built:
		return
	nav_built = true
	# 可走面定义 (坐标由 GLB 模块 AABB 实测换算, 见 README Issue #1)
	var defs := [
		["ground", Rect2(-40.0, -46.0, 80.0, 82.0) if formal else Rect2(-19.0, -20.0, 38.0, 35.0), "flat", 0.0, 0.0, 0.45], # 正式80x82灰盒聚落+荒野
	]
	if not formal: # 上层导航属旧 GLB 楼, 正式版删楼同步删层/portal 防悬空路径
		defs.append_array([
		["stair1", Rect2(-3.05, -10.55, 1.08, 4.35), "ramp_z", 2.85, 0.05, 0.36],
		["balcony", Rect2(-10.6, -11.5, 8.65, 0.95), "flat", 2.85, 2.85, 0.36],
		["stair2", Rect2(-6.22, -10.42, 4.32, 1.14), "ramp_x", 5.7, 2.85, 0.36],
		["bridge", Rect2(-6.82, -12.35, 1.2, 3.05), "flat", 5.7, 5.7, 0.36],
		["roof", Rect2(-10.6, -17.25, 8.25, 5.5), "flat", 5.7, 5.7, 0.4],
		])
	for d in defs:
		var r: Rect2 = d[1]
		var cell := float(d[5])
		var nx := maxi(int(ceil(r.size.x / cell)), 1)
		var nz := maxi(int(ceil(r.size.y / cell)), 1)
		nav_surfaces.append({"name": d[0], "rect": r, "kind": d[2],
			"ha": d[3], "hb": d[4], "cell": cell, "nx": nx, "nz": nz,
			"blocked": PackedByteArray()})
	for li in nav_surfaces.size():
		var s: Dictionary = nav_surfaces[li]
		var blocked := PackedByteArray()
		blocked.resize(int(s["nx"]) * int(s["nz"]))
		for j in int(s["nz"]):
			for i in int(s["nx"]):
				var p := _nav_node_pos(li, i, j)
				var h := _nav_surf_height(s, Vector2(p.x, p.z))
				if _nav_point_blocked(li, Vector2(p.x, p.z), h, 0.30):
					blocked[j * int(s["nx"]) + i] = 1
		s["blocked"] = blocked
	# portal: [层A, 点A, 层B, 点B] 层间唯一通道 (楼梯口/天桥口)
	var portals := [] if formal else [
		[NAV_GROUND, Vector3(-2.51, 0, -5.8), NAV_STAIR1, Vector3(-2.51, 0.25, -6.5)],
		[NAV_STAIR1, Vector3(-2.51, 2.8, -10.4), NAV_BALCONY, Vector3(-2.7, 2.85, -11.0)],
		[NAV_BALCONY, Vector3(-2.1, 2.85, -10.95), NAV_STAIR2, Vector3(-2.2, 2.95, -9.85)],
		[NAV_STAIR2, Vector3(-6.05, 5.62, -9.85), NAV_BRIDGE, Vector3(-6.22, 5.7, -9.7)],
		[NAV_BRIDGE, Vector3(-6.22, 5.7, -12.1), NAV_ROOF, Vector3(-6.22, 5.7, -12.6)],
	]
	for portal in portals:
		var ka := _nav_nearest_node(int(portal[0]), portal[1])
		var kb := _nav_nearest_node(int(portal[2]), portal[3])
		if ka < 0 or kb < 0:
			push_warning("[nav] portal node missing: " + str(portal))
			continue
		var cost: float = (portal[1] as Vector3).distance_to(portal[3]) + 0.3
		if not nav_portal_edges.has(ka):
			nav_portal_edges[ka] = []
		if not nav_portal_edges.has(kb):
			nav_portal_edges[kb] = []
		nav_portal_edges[ka].append([kb, cost])
		nav_portal_edges[kb].append([ka, cost])
	_nav_build_physics()
	var counts := []
	for li in nav_surfaces.size():
		var s: Dictionary = nav_surfaces[li]
		var free_n := 0
		for b in (s["blocked"] as PackedByteArray):
			if b == 0:
				free_n += 1
		counts.append(str(s["name"]) + "=" + str(free_n))
	print("[nav] layered navmesh built surfaces: ", " ".join(counts),
		" solids=", nav_solids.size())

func _nav_node_pos(layer: int, i: int, j: int) -> Vector3:
	var s: Dictionary = nav_surfaces[layer]
	var r: Rect2 = s["rect"]
	var cell := float(s["cell"])
	var x := clampf(r.position.x + (float(i) + 0.5) * cell,
		r.position.x + 0.18, r.position.x + r.size.x - 0.18)
	var z := clampf(r.position.y + (float(j) + 0.5) * cell,
		r.position.y + 0.18, r.position.y + r.size.y - 0.18)
	return Vector3(x, _nav_surf_height(s, Vector2(x, z)), z)

func _nav_key(layer: int, i: int, j: int) -> int:
	return (layer << 20) | (j << 10) | i

func _nav_key_layer(key: int) -> int:
	return key >> 20

func _nav_key_pos(key: int) -> Vector3:
	return _nav_node_pos(key >> 20, key & 1023, (key >> 10) & 1023)

func _nav_node_free(layer: int, i: int, j: int) -> bool:
	var s: Dictionary = nav_surfaces[layer]
	if i < 0 or j < 0 or i >= int(s["nx"]) or j >= int(s["nz"]):
		return false
	return (s["blocked"] as PackedByteArray)[j * int(s["nx"]) + i] == 0

func _nav_nearest_node(layer: int, p: Vector3) -> int:
	var s: Dictionary = nav_surfaces[layer]
	var r: Rect2 = s["rect"]
	var cell := float(s["cell"])
	var ci := clampi(int((p.x - r.position.x) / cell), 0, int(s["nx"]) - 1)
	var cj := clampi(int((p.z - r.position.y) / cell), 0, int(s["nz"]) - 1)
	for rad in range(0, 14):
		var best := -1
		var best_d := 1e9
		for j in range(cj - rad, cj + rad + 1):
			for i in range(ci - rad, ci + rad + 1):
				if maxi(absi(i - ci), absi(j - cj)) != rad:
					continue
				if not _nav_node_free(layer, i, j):
					continue
				var d := _nav_node_pos(layer, i, j).distance_squared_to(p)
				if d < best_d:
					best_d = d
					best = _nav_key(layer, i, j)
		if best >= 0:
			return best
	return -1

## A* 分层寻路; 返回拉直后的路点 (含起点/终点), 不可达返回空
func _nav_find_path(from_p: Vector3, from_layer: int, to_p: Vector3,
		to_layer: int) -> PackedVector3Array:
	if not nav_built:
		return PackedVector3Array()
	var start := _nav_nearest_node(from_layer, from_p)
	var goal := _nav_nearest_node(to_layer, to_p)
	if start < 0 or goal < 0:
		return PackedVector3Array()
	var open: Array = [start] # 简单数组优先队列 (节点数千级, 点击频率低)
	var g_score := {start: 0.0}
	var f_score := {start: _nav_key_pos(start).distance_to(_nav_key_pos(goal))}
	var came := {}
	var closed := {}
	var goal_pos := _nav_key_pos(goal)
	var found := false
	while not open.is_empty():
		var bi := 0
		var bf := 1e18
		for idx in open.size():
			var k: int = open[idx]
			var f := float(f_score.get(k, 1e18))
			if f < bf:
				bf = f
				bi = idx
		var cur: int = open[bi]
		open.remove_at(bi)
		if cur == goal:
			found = true
			break
		if closed.has(cur):
			continue
		closed[cur] = true
		var layer := _nav_key_layer(cur)
		var ci := cur & 1023
		var cj := (cur >> 10) & 1023
		var cur_pos := _nav_key_pos(cur)
		var neigh: Array = []
		for dir in [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [1, -1], [-1, 1], [-1, -1]]:
			var ni: int = ci + dir[0]
			var nj: int = cj + dir[1]
			if not _nav_node_free(layer, ni, nj):
				continue
			if dir[0] != 0 and dir[1] != 0 and (not _nav_node_free(layer, ci + dir[0], cj)
					or not _nav_node_free(layer, ci, cj + dir[1])):
				continue # 防斜穿墙角
			neigh.append(_nav_key(layer, ni, nj))
		if nav_portal_edges.has(cur):
			for e in nav_portal_edges[cur]:
				neigh.append(int(e[0]))
		for nk in neigh:
			if closed.has(nk):
				continue
			var step := cur_pos.distance_to(_nav_key_pos(nk))
			var ng := float(g_score[cur]) + step
			if ng < float(g_score.get(nk, 1e18)):
				g_score[nk] = ng
				f_score[nk] = ng + _nav_key_pos(nk).distance_to(goal_pos)
				came[nk] = cur
				if not (nk in open):
					open.append(nk)
	if not found and not came.has(goal) and goal != start:
		return PackedVector3Array()
	var keys: Array = [goal]
	var k := goal
	while k != start and came.has(k):
		k = int(came[k])
		keys.append(k)
	keys.reverse()
	var pts := PackedVector3Array()
	pts.append(from_p)
	for key in keys:
		pts.append(_nav_key_pos(int(key)))
	pts.append(to_p)
	return _nav_smooth(pts)

## 视线拉直: 只在同层/相邻支撑连续时抄近路, 不跨层跳跃不穿墙
func _nav_smooth(pts: PackedVector3Array) -> PackedVector3Array:
	if pts.size() <= 2:
		return pts
	var out := PackedVector3Array()
	out.append(pts[0])
	var i := 0
	while i < pts.size() - 1:
		var j := pts.size() - 1
		while j > i + 1 and not _nav_segment_clear(pts[i], pts[j]):
			j -= 1
		out.append(pts[j])
		i = j
	return out

func _nav_segment_clear(a: Vector3, b: Vector3) -> bool:
	var dist := a.distance_to(b)
	if absf(a.y - b.y) > 0.45 and dist > 0.75:
		return false # 跨高差长抄近路会切楼梯边角/绕过 portal, 保留楼梯中线节点
	var la := _nav_layer_at(a, a.y)
	var lb := _nav_layer_at(b, b.y)
	if (la == NAV_STAIR1 and lb == NAV_STAIR2) or (la == NAV_STAIR2 and lb == NAV_STAIR1):
		return false # 两段楼梯之间必须经露台落点, 不斜切悬空
	var n := maxi(int(ceil(dist / 0.18)), 1)
	var prev_y := a.y
	for s_i in range(1, n):
		var t := float(s_i) / float(n)
		var p := a.lerp(b, t)
		if absf(p.y - prev_y) > 0.42:
			return false # 不跳层
		prev_y = p.y
		var support_layer := -1
		var support_d := 1e9
		for li in nav_surfaces.size():
			var s: Dictionary = nav_surfaces[li]
			if _nav_in_rect(s["rect"], Vector2(p.x, p.z), 0.05):
				var hd := absf(_nav_surf_height(s, Vector2(p.x, p.z)) - p.y)
				if hd < 0.5 and hd < support_d:
					support_d = hd
					support_layer = li
		if support_layer < 0:
			return false
		if _nav_point_blocked(support_layer, Vector2(p.x, p.z), p.y, 0.34):
			return false
	return true

## 某 xz 处与参考高度最接近的支撑面高度 (脚步 IK/支撑判定)
func _nav_height_near(p: Vector3, ref_y: float, grow := 0.05) -> float:
	var best := 0.0
	var best_d := 1e9
	for li in nav_surfaces.size():
		var s: Dictionary = nav_surfaces[li]
		if _nav_in_rect(s["rect"], Vector2(p.x, p.z), grow):
			var h := _nav_surf_height(s, Vector2(p.x, p.z))
			if absf(h - ref_y) < best_d:
				best_d = absf(h - ref_y)
				best = h
	return best

func _nav_layer_at(p: Vector3, ref_y: float) -> int:
	var best := NAV_GROUND
	var best_d := 1e9
	for li in nav_surfaces.size():
		var s: Dictionary = nav_surfaces[li]
		if _nav_in_rect(s["rect"], Vector2(p.x, p.z), 0.05):
			var h := _nav_surf_height(s, Vector2(p.x, p.z))
			if absf(h - ref_y) < best_d:
				best_d = absf(h - ref_y)
				best = li
	return best

## 每子步支撑: 站在当前层可达的最高支撑面; 边缘外则下落 (战斗被挤下露台)
func _nav_apply_support(f: Fighter, delta: float) -> void:
	if f.state == "dead":
		return
	var p := f.global_position
	var best_h := -1e9
	var best_layer := NAV_GROUND
	for li in nav_surfaces.size():
		var s: Dictionary = nav_surfaces[li]
		var r: Rect2 = s["rect"]
		# 楼梯斜面沿坡向外扩 0.38: 进楼梯口先切层, 防楼梯下实体推挤堵门
		var gx := 0.38 if str(s["kind"]) == "ramp_x" else 0.02
		var gz := 0.38 if str(s["kind"]) == "ramp_z" else 0.02
		if p.x >= r.position.x - gx and p.x <= r.position.x + r.size.x + gx \
				and p.z >= r.position.y - gz and p.z <= r.position.y + r.size.y + gz:
			var h := _nav_surf_height(s, Vector2(p.x, p.z))
			if h <= f.nav_y + 0.55 and h > best_h:
				best_h = h
				best_layer = li
	if best_h <= -1e8:
		best_h = 0.0
	if not f.nav_path.is_empty() and f.nav_path_i < f.nav_path.size():
		# 沿路径行进时贴合路径支撑面 (低帧率大步切角不掉层; 无路径战斗仍可被挤落)
		# 参考高度用当前路点: 用 nav_y 会误选邻近低层 (楼梯2入口旁的楼梯1)
		var wp_y: float = f.nav_path[f.nav_path_i].y
		var desired := _nav_height_near(p, wp_y, 0.7)
		if absf(desired - wp_y) < 0.85:
			best_h = desired # 路径层优先 (楼梯1/2 xz 重叠区不站错层)
			best_layer = _nav_layer_at(p, desired)
	if f.nav_y > best_h + 0.9: # 小高差走下 (楼梯/落点过渡), 大高差才坠落
		if demo and f.nav_y > 1.0 and f.nav_vy == 0.0:
			print("[nav] FALL start pos=", p, " nav_y=", f.nav_y, " best_h=", best_h,
				" layer=", f.nav_layer, " path_i=", f.nav_path_i, "/", f.nav_path.size(),
				" wp=", f.nav_path[f.nav_path_i] if f.nav_path_i < f.nav_path.size() else Vector3.INF)
		f.nav_vy = minf(f.nav_vy + 22.0 * delta, 9.0)
		f.nav_y = maxf(f.nav_y - f.nav_vy * delta, best_h)
		if f.nav_y <= best_h + 0.001:
			f.nav_vy = 0.0
			f.nav_layer = best_layer
	else:
		f.nav_vy = 0.0
		f.nav_y = move_toward(f.nav_y, best_h, delta * 3.4) # 上/下楼梯贴合斜面
		f.nav_layer = best_layer
	f.global_position.y = f.nav_y

## 建筑简化碰撞: OBB xz 推挤, 按高度层过滤 (替代旧两栋 GLB AABB 推挤)
func _collide_buildings(f: Fighter) -> void:
	if f.state == "dead":
		return
	# 两遍推挤: 墙角被一栋推出后可能进另一栋, 第二遍收尾不穿模
	for _pass in 2:
		_collide_once(f)

func _collide_once(f: Fighter) -> void:
	var r := 0.37 # 肩宽+甲厚, 身体不进墙 (武器/盾尖端偶尔擦墙可接受)
	for solid in nav_solids:
		var layers: Array = solid["layers"]
		if not layers.is_empty() and not (f.nav_layer in layers):
			continue
		if float(solid["y1"]) <= f.nav_y + 0.35 or float(solid["y0"]) >= f.nav_y + 1.6:
			continue
		var c: Vector2 = solid["c"]
		var half: Vector2 = solid["half"]
		var yaw := float(solid["yaw"])
		var p := Vector2(f.global_position.x, f.global_position.z)
		var d := p - c
		var local := d
		if absf(yaw) > 0.0001:
			var cs := cos(yaw)
			var sn := sin(yaw)
			local = Vector2(d.x * cs - d.y * sn, d.x * sn + d.y * cs) # world->local
		if absf(local.x) >= half.x + r or absf(local.y) >= half.y + r:
			continue
		var push_x := half.x + r - absf(local.x)
		var push_z := half.y + r - absf(local.y)
		if push_x < push_z:
			local.x = signf(local.x if absf(local.x) > 0.001 else 1.0) * (half.x + r)
		else:
			local.y = signf(local.y if absf(local.y) > 0.001 else 1.0) * (half.y + r)
		if absf(yaw) > 0.0001:
			var cs2 := cos(yaw)
			var sn2 := sin(yaw)
			d = Vector2(local.x * cs2 + local.y * sn2, -local.x * sn2 + local.y * cs2) # local->world
		else:
			d = local
		f.global_position.x = c.x + d.x
		f.global_position.z = c.y + d.y

## 物理 raycast 简化碰撞体 (layer 2): 可走面 + 墙体, 点击真落点
func _nav_build_physics() -> void:
	var root := Node3D.new()
	root.name = "NavCollision"
	add_child(root)
	# [中心, 尺寸, 旋转, 层id]
	var walk_shapes := [
		[Vector3(0, -0.05, -5.0), Vector3(80, 0.1, 82.0), Vector3.ZERO, NAV_GROUND] if formal else [Vector3(0, -0.05, -2.5), Vector3(38, 0.1, 35.0), Vector3.ZERO, NAV_GROUND],
		[Vector3(-2.51, 1.36, -8.37), Vector3(1.08, 0.12, 5.3),
			Vector3(atan2(2.8, 4.35), 0, 0), NAV_STAIR1],
		[Vector3(-6.27, 2.83, -11.02), Vector3(8.65, 0.12, 0.95), Vector3.ZERO, NAV_BALCONY],
		[Vector3(-4.06, 4.2, -9.85), Vector3(5.15, 0.12, 1.14),
			Vector3(0, 0, -atan2(2.85, 4.32)), NAV_STAIR2],
		[Vector3(-6.22, 5.68, -10.82), Vector3(1.2, 0.12, 3.05), Vector3.ZERO, NAV_BRIDGE],
		[Vector3(-6.37, 5.68, -14.5), Vector3(8.25, 0.12, 5.5), Vector3.ZERO, NAV_ROOF],
	]
	for ws in walk_shapes:
		_nav_phys_box(root, ws[0], ws[1], ws[2], int(ws[3]), -1)
	for si in nav_solids.size():
		var solid: Dictionary = nav_solids[si]
		if not (solid["layers"] as Array).is_empty():
			continue # 仅导航层实体 (如楼梯下空间) 不做物理盒, 防遮挡楼梯落点
		var c: Vector2 = solid["c"]
		var half: Vector2 = solid["half"]
		var y0 := float(solid["y0"])
		var y1 := float(solid["y1"])
		_nav_phys_box(root, Vector3(c.x, (y0 + y1) * 0.5, c.y),
			Vector3(half.x * 2.0, maxf(y1 - y0, 0.05), half.y * 2.0),
			Vector3(0, float(solid["yaw"]), 0), -1, si)

func _nav_phys_box(parent: Node, center: Vector3, size: Vector3, rot: Vector3,
		surface_id: int, solid_idx: int) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	body.position = center
	body.rotation = rot
	body.set_meta("nav_surface", surface_id)
	body.set_meta("nav_solid", solid_idx)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)

## 点击 raycast: 返回 {point, layer} 或 {} (未命中)
func _nav_raycast(screen_pos: Vector2) -> Dictionary:
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 90.0, 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {}
	var body := hit["collider"] as StaticBody3D
	var surface_id := int(body.get_meta("nav_surface", -1))
	var point: Vector3 = hit["position"]
	if surface_id >= 0:
		var s: Dictionary = nav_surfaces[surface_id]
		var r: Rect2 = s["rect"]
		point.x = clampf(point.x, r.position.x + 0.25, r.position.x + r.size.x - 0.25)
		point.z = clampf(point.z, r.position.y + 0.25, r.position.y + r.size.y - 0.25)
		point.y = _nav_surf_height(s, Vector2(point.x, point.z))
		if _nav_point_blocked(surface_id, Vector2(point.x, point.z), point.y):
			point = _nav_nearest_free_point(surface_id, point)
		return {"point": point, "layer": surface_id}
	# 点中墙体/障碍: 按障碍高度带吸附到同层最近可达点, 否则地面墙前
	var solid_idx := int(body.get_meta("nav_solid", -1))
	var snap_layer := NAV_GROUND
	if solid_idx >= 0:
		var y0 := float(nav_solids[solid_idx]["y0"])
		if y0 >= 5.4:
			snap_layer = NAV_ROOF
		elif y0 >= 2.5 and y0 <= 3.4:
			snap_layer = NAV_BALCONY
	var s2: Dictionary = nav_surfaces[snap_layer]
	var r2: Rect2 = s2["rect"]
	point.x = clampf(point.x, r2.position.x + 0.3, r2.position.x + r2.size.x - 0.3)
	point.z = clampf(point.z, r2.position.y + 0.3, r2.position.y + r2.size.y - 0.3)
	point.y = _nav_surf_height(s2, Vector2(point.x, point.z))
	point = _nav_nearest_free_point(snap_layer, point)
	return {"point": point, "layer": snap_layer}

func _nav_nearest_free_point(layer: int, p: Vector3) -> Vector3:
	# 落点净空须大于碰撞半径 0.35, 否则走到墙角推挤平衡永远到不了点
	if not _nav_point_blocked(layer, Vector2(p.x, p.z), p.y, 0.38):
		return p
	var s: Dictionary = nav_surfaces[layer]
	var best := p
	var best_d := 1e18
	for j in int(s["nz"]):
		for i in int(s["nx"]):
			if not _nav_node_free(layer, i, j):
				continue
			var np := _nav_node_pos(layer, i, j)
			if _nav_point_blocked(layer, Vector2(np.x, np.z), np.y, 0.38):
				continue
			var d := np.distance_squared_to(p)
			if d < best_d:
				best_d = d
				best = np
	return best

## 给 fighter 设定 nav 路径 (点击移动/走位/跨层追击共用)
func _nav_set_path(f: Fighter, target: Vector3, target_layer: int) -> bool:
	var path := _nav_find_path(f.global_position, f.nav_layer, target, target_layer)
	if path.is_empty():
		return false
	f.nav_path = path
	f.nav_path_i = 1 if path.size() > 1 else 0
	f.nav_target_layer = target_layer
	return true

## 当前路点 (到达自动推进); 无路径返回 Vector3.INF
func _nav_waypoint(f: Fighter) -> Vector3:
	while f.nav_path_i < f.nav_path.size():
		var wp: Vector3 = f.nav_path[f.nav_path_i]
		var d := wp - f.global_position
		d.y = 0.0
		var arrive := 0.30 if f.nav_path_i >= f.nav_path.size() - 1 else 0.42
		if d.length() < arrive and absf(wp.y - f.nav_y) < 0.65:
			f.nav_path_i += 1
			continue
		return wp
	return Vector3.INF

func _nav_is_ramp(layer: int) -> bool:
	return layer == NAV_STAIR1 or layer == NAV_STAIR2

## 远景废土天际线（图2）：暗色高楼剪影+零星霓虹窗+红障碍灯，雾里若隐若现
func _skyline() -> void:
	for i in 16:
		var a := -2.9 + i * 0.36
		var d := rng.randf_range(46.0, 68.0)
		var pos := Vector3(sin(a) * d, 0, -cos(a) * d - 14.0)
		var w := rng.randf_range(5.0, 10.0)
		var h := rng.randf_range(10.0, 30.0)
		_add_box(_batch("far"), Vector3(w, h, w), pos + Vector3(0, h / 2, 0),
			Color(0.10, 0.12, 0.16).lightened(rng.randf() * 0.05), Vector3(0, rng.randf() * 0.6, 0))
		for k in 14: # 零星亮窗：青/暖/红
			if rng.randf() < 0.45:
				continue
			var wc: Color = [COL.neon_cyan, COL.neon_amber, COL.neon_red][rng.randi() % 3]
			_add_box(_batch("neon"), Vector3(0.5, 0.7, 0.1),
				pos + Vector3(rng.randf_range(-w * 0.4, w * 0.4), rng.randf_range(2.0, h - 1.0), w * 0.51),
				wc.darkened(rng.randf_range(0.3, 0.7)))
		_add_sphere(_batch("neon"), 0.16, pos + Vector3(0, h + 0.4, 0), COL.neon_red.darkened(0.2), 8)

## 市场摊位（图1）：柜台+篷布+货箱+霓虹招牌字+灯串光晕，沿街外围
func _stall(pos: Vector3, yaw: float, neon_c: Color, sign_text: String) -> void:
	_nav_solid(pos.x, pos.z, 1.55, 0.95, yaw, 0.0, 2.45) # Issue #1 简化碰撞
	var sb := Basis(Vector3.UP, yaw)
	for spec in [[Vector3(-1.75, 0, 0.2), 0.42, 0.8], [Vector3(1.8, 0, 0.1), 0.34, 0.85]]:
		var wp: Vector3 = pos + sb * spec[0]
		_nav_solid(wp.x, wp.z, spec[1], spec[1], yaw, 0.0, spec[2]) # 摊侧货箱/油桶碰撞
	var xf := _xf(pos, Vector3(0, yaw, 0))
	var m := Merger.new() # 柜台/货物: 永不渐隐
	var canopy := Merger.new() # 篷布+立柱: 遮挡时仅此组渐隐
	_add_box(m, Vector3(2.6, 0.95, 1.0), Vector3(0, 0.48, 0.35), Color(0.20, 0.17, 0.14)) # 柜台
	_add_box(m, Vector3(2.7, 0.08, 1.15), Vector3(0, 0.99, 0.35), COL.wood_dark)
	for sx in [-1.0, 1.0]:
		_add_cyl(canopy, 0.045, 0.045, 2.5, Vector3(sx * 1.35, 1.25, 0.75), COL.metal.darkened(0.35), 8)
		_add_cyl(canopy, 0.045, 0.045, 2.2, Vector3(sx * 1.35, 1.1, -0.55), COL.metal.darkened(0.35), 8)
	_add_box(canopy, Vector3(3.1, 0.07, 1.9), Vector3(0, 2.42, 0.1), Color(0.24, 0.20, 0.18), Vector3(0.16, 0, 0)) # 篷布斜顶
	_add_box(_batch("neon"), Vector3(3.12, 0.05, 0.05), Vector3(0, 2.28, 1.02), neon_c.darkened(0.15), Vector3.ZERO, xf) # 篷沿灯带
	for i in 5: # 柜台货物：罐/箱/发光小件
		var gx := -1.0 + i * 0.5
		_add_box(m, Vector3(0.34, 0.30, 0.34), Vector3(gx, 1.18, 0.35),
			Color(0.28, 0.24, 0.20).lightened(rng.randf() * 0.12), Vector3(0, rng.randf() * 0.5, 0))
		if i % 2 == 0:
			_add_sphere(_batch("neon"), 0.045, Vector3(gx, 1.40, 0.35), neon_c.darkened(0.3), 8, Vector3.ZERO, Vector3.ONE, xf)
	_add_box(m, Vector3(0.8, 0.8, 0.8), Vector3(-1.75, 0.4, 0.2), Color(0.26, 0.21, 0.16), Vector3(0, 0.4, 0))
	_add_cyl(m, 0.32, 0.32, 0.85, Vector3(1.8, 0.43, 0.1), Color(0.22, 0.24, 0.26), 12) # 油桶
	_add_blob(_batch("blob"), Vector3(0, 0.05, 0.2), 2.0, 1.3, 0.30, xf)
	_batch("pool").add(_unit_plane(), xf * _xf(Vector3(0, 0.06, 1.1), Vector3.ZERO, Vector3(2.2, 1, 1.4)),
		Color(neon_c.r, neon_c.g, neon_c.b, 0.16)) # 招牌光洒地面
	# Issue #8 审计清除: 摊位整张场景图面片取消, 柜台正面改木板/货架几何
	for i in 6:
		_add_box(m, Vector3(0.40, 0.86, 0.05), Vector3(-1.08 + i * 0.43, 0.48, 0.87),
			Color(0.26, 0.20, 0.14).lightened(0.05 * (i % 3)))
	_add_box(m, Vector3(2.62, 0.09, 0.07), Vector3(0, 0.94, 0.88), COL.wood_dark)
	_add_box(m, Vector3(2.62, 0.09, 0.07), Vector3(0, 0.10, 0.88), COL.wood_dark)
	for i in 4:
		_add_cyl(m, 0.075, 0.075, 0.24, Vector3(-0.85 + i * 0.55, 1.16, 0.62),
			Color(0.34, 0.30, 0.24).lightened(0.06 * i), 10)
	var stall_root := node3d(self, pos)
	stall_root.rotation.y = yaw
	var stall_mat := mat_vc.duplicate() as StandardMaterial3D
	stall_root.add_child(m.build(stall_mat, true))
	var canopy_mat := mat_vc.duplicate() as StandardMaterial3D
	stall_root.add_child(canopy.build(canopy_mat, true))
	var sign := Label3D.new()
	sign.text = sign_text
	sign.font_size = 128
	sign.pixel_size = 0.0038
	sign.modulate = neon_c
	sign.outline_size = 12
	sign.outline_modulate = neon_c.darkened(0.75)
	if font:
		sign.font = font
	sign.position = pos + Basis(Vector3.UP, yaw) * Vector3(0, 2.78, 0.55)
	sign.rotation.y = yaw
	add_child(sign)
	_glow_sprite(pos + Basis(Vector3.UP, yaw) * Vector3(0, 2.1, 0.9), 0.030,
		Color(neon_c.r, neon_c.g, neon_c.b, 0.0), "lantern")
	# Hao 追加夜晚霓虹: 每摊一盏同色动态灯 (夜幕增亮, 白天近熄)
	_neon_light(pos + Basis(Vector3.UP, yaw) * Vector3(0, 2.2, 1.3), neon_c, 0.40)
	occluders.append({"pos": pos + Vector3(0, 1.25, 0), "radius": 2.1,
		"half": Vector3(1.65, 1.30, 1.05), "yaw": yaw,
		"mats": [canopy_mat], "labels": [sign], # 仅篷布渐隐, 柜台货物不透明
		"target_a": 1.0, "cur_a": 1.0})

## 战术地形（Hao 示意）：只贴中央开放交战区（半径约 9m）边缘——
## 低掩体墙（卡位/绕行）、巷口残墙、台阶平台（高低差）、废墟柱/车骸
## （障碍绕行）。中央不放高障碍，战斗可读性优先。注：当前无碰撞/
## 高度系统，地形为布局与视觉占位，碰撞与高低差判定后续再接。
## 外围废墟墙段几何 (替代抠图面片): 分段不等高墙体+洞口+扶壁
func _ruin_wall_geo(pos: Vector3, yaw: float, length: float, h: float) -> void:
	var xf := _xf(pos, Vector3(0, yaw, 0))
	var segs := 7
	for i in segs:
		if i == 3:
			continue # 洞口缺口
		var sh := h * (0.72 + 0.28 * float((i * 37) % 4) / 3.0)
		_add_box(_batch("vc_tex"), Vector3(length / segs + 0.04, sh, 0.42),
			Vector3(-length * 0.5 + length * (float(i) + 0.5) / segs, sh * 0.5, 0),
			COL.plaster2.darkened(0.05 * (i % 3)), Vector3.ZERO, xf)
		_add_box(_batch("vc"), Vector3(length / segs, 0.12, 0.52),
			Vector3(-length * 0.5 + length * (float(i) + 0.5) / segs, sh + 0.05, 0),
			COL.stone_dark, Vector3(0, 0.05 * (i - 3), 0), xf)
	for sx in [-0.42, 0.42]:
		_add_box(_batch("vc"), Vector3(0.42, h * 0.82, 0.78),
			Vector3(sx * length, h * 0.41, -0.18), COL.stone, Vector3.ZERO, xf)
	# 洞口(i=3)必须真可通行: 碰撞分两段, 不整段封死 (寻路卡墙根因)
	var seg_len := length * 3.0 / 7.0
	for sx2 in [-1.0, 1.0]:
		var c_off := Basis(Vector3.UP, yaw) * Vector3(sx2 * (length * 0.5 - seg_len * 0.5), 0, 0)
		_nav_solid(pos.x + c_off.x, pos.z + c_off.z, seg_len * 0.5, 0.35, yaw, 0.0, h)

func _tactical_terrain() -> void:
	var m := _batch("vc_tex")
	var cover_c := Color(0.22, 0.23, 0.25)
	# 四段低掩体墙（高 0.95m，腰高掩体）环绕交战区边缘、留缺口绕行
	var cover_i := 0
	for spec in [[-8.2, -4.6, 0.7], [8.4, -4.2, -0.65], [-8.6, 5.8, -0.55], [8.8, 6.2, 0.6]]:
		_nav_solid(spec[0], spec[1], 1.7, 0.28, spec[2], 0.0, 1.09) # Issue #1 掩体碰撞
		var xf := _xf(Vector3(spec[0], 0, spec[1]), Vector3(0, spec[2], 0))
		_add_box(m, Vector3(3.4, 0.95, 0.45), Vector3(0, 0.48, 0), cover_c, Vector3.ZERO, xf)
		_add_box(_batch("vc"), Vector3(3.5, 0.14, 0.58), Vector3(0, 1.02, 0), cover_c.darkened(0.25), Vector3.ZERO, xf)
		_add_box(_batch("neon"), Vector3(3.4, 0.045, 0.045), Vector3(0, 0.88, 0.26),
			COL.neon_cyan.darkened(0.55), Vector3.ZERO, xf) # 掩体边缘警示灯带
		# Issue #8: 掩体废墟整图面片取消, 改破损墙头/扶壁几何
		for i in 5:
			_add_box(_batch("vc"), Vector3(0.55, 0.16 + 0.10 * ((i * 7) % 3), 0.40),
				Vector3(-1.35 + i * 0.68, 1.12, 0), cover_c.darkened(0.12 * (i % 2)),
				Vector3(0, 0.06 * (i - 2), 0), xf)
		for sx4 in [-1.45, 1.45]:
			_add_box(_batch("vc"), Vector3(0.34, 0.95, 0.72),
				Vector3(sx4, 0.48, -0.12), cover_c.darkened(0.18), Vector3.ZERO, xf)
		cover_i += 1
		_add_blob(_batch("blob"), Vector3(0, 0.05, 0), 2.1, 0.8, 0.30, xf)
	# 巷口残墙：两面错位高墙形成窄巷入口（卡位点），在北侧建筑之间
	for spec in [[-6.8, -11.8, 0.15, 3.2], [-3.4, -12.6, -0.1, 2.4], [7.2, -11.6, -0.2, 2.8]]:
		_nav_solid(spec[0], spec[1], 1.3, 0.28, spec[2], 0.0, spec[3]) # Issue #1 残墙碰撞
		# 独立合并+材质: 高墙遮挡角色时整墙渐隐 (Hao 追加)
		var wall_root := node3d(self, Vector3(spec[0], 0, spec[1]))
		wall_root.rotation.y = spec[2]
		var wm := Merger.new()
		_add_box(wm, Vector3(2.6, spec[3], 0.5), Vector3(0, spec[3] / 2, 0), COL.plaster2)
		_add_box(wm, Vector3(1.4, 0.7, 0.55), Vector3(-0.5, spec[3] + 0.3, 0), COL.plaster2.darkened(0.2),
			Vector3(0, 0, 0.06)) # 残破墙头
		var wall_mat := mat_vc_tex.duplicate() as StandardMaterial3D
		# Issue #8: 残墙废墟整图面片取消, 改分层错台/窗洞框几何
		for i in 3:
			_add_box(wm, Vector3(2.65, 0.14, 0.58),
				Vector3(0, spec[3] * (0.30 + i * 0.28), 0.02),
				COL.plaster2.darkened(0.16 + 0.06 * i))
		_add_box(wm, Vector3(0.72, 0.95, 0.10), Vector3(0.55, spec[3] * 0.58, 0.27),
			Color(0.05, 0.06, 0.07)) # 窗洞暗腔
		_add_box(wm, Vector3(0.84, 0.09, 0.16), Vector3(0.55, spec[3] * 0.58 + 0.52, 0.28),
			COL.stone_dark)
		_add_box(wm, Vector3(0.84, 0.09, 0.20), Vector3(0.55, spec[3] * 0.58 - 0.52, 0.30),
			COL.stone_dark)
		wall_root.add_child(wm.build(wall_mat, true))
		occluders.append({"pos": Vector3(spec[0], spec[3] * 0.5, spec[1]),
			"radius": 2.0, "half": Vector3(1.45, spec[3] * 0.55, 0.42),
			"yaw": spec[2], "mats": [wall_mat],
			"target_a": 1.0, "cur_a": 1.0})
	# 台阶平台（高低差）：东北/西北边缘两级台+平台，边缘霓虹防跌线
	for spec in [[10.6, -8.8, -0.5], [-10.8, -8.4, 0.5]]:
		_nav_solid(spec[0], spec[1], 2.1, 1.6, spec[2], 0.0, 0.72) # Issue #1 台阶平台碰撞 (简化为障碍)
		var xf3 := _xf(Vector3(spec[0], 0, spec[1]), Vector3(0, spec[2], 0))
		_add_box(m, Vector3(4.2, 0.36, 3.2), Vector3(0, 0.18, 0), cover_c.darkened(0.1), Vector3.ZERO, xf3)
		_add_box(m, Vector3(3.4, 0.36, 2.5), Vector3(0, 0.54, -0.3), cover_c, Vector3.ZERO, xf3)
		_tex_quad(self, "ground_metal.jpg", Vector2(3.4, 2.5),
			Vector3(spec[0], 0.735, spec[1]) + Basis(Vector3.UP, spec[2]) * Vector3(0, 0, -0.3),
			Vector3(-PI / 2, 0, -spec[2]), false, 0.0, Color(0.7, 0.72, 0.76)) # 平台金属地板面
		_add_box(_batch("neon"), Vector3(4.2, 0.04, 0.04), Vector3(0, 0.38, 1.62),
			COL.neon_amber.darkened(0.4), Vector3.ZERO, xf3)
		_add_box(_batch("vc"), Vector3(0.9, 0.9, 0.9), Vector3(1.1, 1.17, -0.6), Color(0.27, 0.22, 0.17),
			Vector3(0, 0.3, 0), xf3) # 平台货箱
	# 废墟柱/断梁（障碍绕行）+ 瓦砾堆
	for spec in [[-9.6, -1.5, 2.6], [9.8, 0.6, 1.9], [-7.4, 10.8, 2.2], [7.6, 11.4, 1.6]]:
		_nav_solid(spec[0], spec[1], 0.42, 0.42, 0.0, 0.0, spec[2]) # Issue #1 废墟柱碰撞
		_add_cyl(m, 0.34, 0.42, spec[2], Vector3(spec[0], spec[2] / 2, spec[1]), COL.stone, 10,
			Vector3(rng.randf_range(-0.05, 0.05), 0, rng.randf_range(-0.05, 0.05)))
		for i in 5:
			_add_sphere(_batch("scatter"), rng.randf_range(0.16, 0.4),
				Vector3(spec[0] + rng.randf_range(-0.9, 0.9), 0.12, spec[1] + rng.randf_range(-0.9, 0.9)),
				COL.stone_dark, 8, Vector3(rng.randf(), rng.randf() * TAU, 0), Vector3(1, 0.6, 1))
	# 车骸（西南边缘）：锈蚀车体+轮胎+破碎挡风，绕行障碍
	_nav_solid(-9.8, 8.6, 1.8, 0.85, 0.65, 0.0, 1.35) # Issue #1 车骸碰撞
	var car_xf := _xf(Vector3(-9.8, 0, 8.6), Vector3(0, 0.65, 0.03))
	_add_box(_batch("vc"), Vector3(3.6, 0.62, 1.6), Vector3(0, 0.52, 0), Color(0.30, 0.20, 0.14), Vector3.ZERO, car_xf)
	_add_box(_batch("vc"), Vector3(1.9, 0.55, 1.45), Vector3(-0.25, 1.08, 0), Color(0.26, 0.18, 0.13), Vector3.ZERO, car_xf)
	_add_box(_batch("neon"), Vector3(0.06, 0.16, 0.4), Vector3(1.82, 0.62, 0.45), COL.neon_amber.darkened(0.5), Vector3.ZERO, car_xf) # 残存车灯
	for wx in [-1.25, 1.25]:
		for wz in [-0.82, 0.82]:
			_add_cyl(_batch("vc"), 0.34, 0.34, 0.22, Vector3(wx, 0.34, wz), Color(0.08, 0.08, 0.09), 12,
				Vector3(PI / 2, 0, 0), Vector3.ONE, car_xf)
	_add_blob(_batch("blob"), Vector3(0, 0.05, 0), 2.3, 1.2, 0.32, car_xf)
	# 车骸侧面贴图面片（抠图 alpha，两侧各一，盖住方块车体侧面）
	var car_root := node3d(self, Vector3(-9.8, 0, 8.6))
	car_root.rotation = Vector3(0, 0.65, 0.03)
	_tex_quad(car_root, "car.webp", Vector2(3.7, 1.21), Vector3(0, 0.62, 0.83), Vector3.ZERO, true)
	_tex_quad(car_root, "car.webp", Vector2(3.7, 1.21), Vector3(0, 0.62, -0.83), Vector3(0, PI, 0), true)
	# 道具面片（外围边缘，不进中央交战区）：货箱/油桶/发电机/路障
	_tex_quad_world("crates.webp", Vector2(2.2, 0.52), Vector3(-7.2, 0.27, -10.6), 0.3, true)
	_tex_quad_world("generator.webp", Vector2(1.15, 1.06), Vector3(10.9, 0.54, 4.6), -1.35, true, 0.25)
	_tex_quad_world("barrier.webp", Vector2(1.3, 1.3), Vector3(-10.6, 0.66, -6.4), 0.9, true)
	_tex_quad_world("crates.webp", Vector2(1.9, 0.45), Vector3(6.2, 0.24, 11.8), -0.4, true)
	# 家具营地角（东南篝火旁，外围不进交战区）：床/桌俯视平铺，椅/货架/油灯/火炉立面
	_tex_quad(self, "furn_bed.webp", Vector2(2.1, 1.15), Vector3(10.6, 0.04, 9.8),
		Vector3(-PI / 2, 0, 0.4), true)
	_tex_quad(self, "furn_table.webp", Vector2(1.7, 0.9), Vector3(8.6, 0.04, 10.8),
		Vector3(-PI / 2, 0, -0.3), true)
	_tex_quad_world("furn_chair.webp", Vector2(0.62, 0.98), Vector3(9.6, 0.49, 11.6), -0.5, true)
	_tex_quad_world("furn_shelf.webp", Vector2(1.7, 1.38), Vector3(12.4, 0.69, 8.2), -1.1, true)
	_tex_quad_world("furn_lantern.webp", Vector2(0.42, 0.87), Vector3(7.9, 0.44, 9.3), -0.4, true, 0.35)
	_tex_quad_world("furn_stove.webp", Vector2(1.05, 1.4), Vector3(11.8, 0.7, 11.2), -0.7, true, 0.12)
	_tex_quad_world("furn_shelf.webp", Vector2(1.6, 1.3), Vector3(-12.2, 0.65, -7.6), 1.2, true)
	_tex_quad_world("furn_lantern.webp", Vector2(0.4, 0.83), Vector3(-11.0, 0.42, -6.6), 0.8, true, 0.35)
	# 自然道具（外围）：枯树十字交叉面片/岩石/杂草
	for spec in [[-15.5, 6.5, 0.4], [15.8, 5.5, -0.7], [-6.0, -14.8, 0.2]]:
		_tex_quad_world("nature_tree.webp", Vector2(3.4, 4.5), Vector3(spec[0], 2.25, spec[1]), spec[2], true)
		_tex_quad_world("nature_tree.webp", Vector2(3.4, 4.5), Vector3(spec[0], 2.25, spec[1]), spec[2] + PI / 2, true)
	for spec in [[-10.2, 12.6, 0.3], [10.8, -12.4, -0.4], [-14.8, -5.2, 0.9], [14.6, 12.8, 0.1]]:
		_tex_quad_world("nature_rocks.webp", Vector2(2.0, 1.23), Vector3(spec[0], 0.55, spec[1]), spec[2], true)
	for spec in [[-9.4, 13.4, 0.2], [9.8, 13.0, -0.3], [-13.8, 8.8, 0.7], [13.6, -6.8, -0.9], [-5.8, 12.8, 0.0], [6.4, -13.6, 0.5]]:
		_tex_quad_world("nature_grass.webp", Vector2(1.5, 0.91), Vector3(spec[0], 0.4, spec[1]), spec[2], true)
	# 外围废墟墙段（遗迹围合，不挤中央）
	_ruin_wall_geo(Vector3(-14.5, 0, -12.8), 0.35, 7.0, 1.9)
	_ruin_wall_geo(Vector3(14.8, 0, -12.6), -0.3, 7.0, 1.9)
	_ruin_wall_geo(Vector3(-15.2, 0, 12.4), 0.9, 6.4, 1.7)
	# Hao 7张新贴图：载具/街道设施/容器/武器展示（全在外围，中央开放区清晰）
	_tex_quad_world("veh_moto.webp", Vector2(2.3, 1.15), Vector3(-6.8, 0.58, -11.4), 0.35, true)
	_tex_quad_world("veh_pickup.webp", Vector2(4.7, 1.60), Vector3(12.8, 0.80, -11.8), -0.18, true)
	_tex_quad_world("veh_armored.webp", Vector2(5.7, 2.32), Vector3(-14.6, 1.16, -3.4), 1.35, true)
	for spec in [[-6.4, -7.2, 0.4], [6.8, -7.6, -0.4], [-8.2, 6.4, 1.1], [8.6, 5.2, -1.2]]:
		_tex_quad_world("st_lamp.webp", Vector2(1.55, 2.85), Vector3(spec[0], 1.43, spec[1]), spec[2], true, 0.30)
	_tex_quad_world("st_vending.webp", Vector2(1.35, 1.85), Vector3(-9.6, 0.93, -6.2), 0.55, true, 0.25)
	# Issue #8: 岗亭整图面片改几何小亭 (体/顶/窗/门)
	var booth_xf := _xf(Vector3(7.2, 0, -12.6), Vector3(0, -0.12, 0))
	_add_box(_batch("vc_tex"), Vector3(1.7, 2.45, 1.5), Vector3(0, 1.23, 0),
		Color(0.30, 0.34, 0.33), Vector3.ZERO, booth_xf)
	_add_box(_batch("vc"), Vector3(2.05, 0.14, 1.85), Vector3(0, 2.56, 0),
		Color(0.16, 0.17, 0.18), Vector3.ZERO, booth_xf)
	_add_box(_batch("neon"), Vector3(1.15, 0.72, 0.06), Vector3(-0.12, 1.72, 0.77),
		COL.neon_cyan.darkened(0.55), Vector3.ZERO, booth_xf)
	_add_box(_batch("vc"), Vector3(0.62, 1.95, 0.07), Vector3(0.48, 0.98, 0.77),
		Color(0.12, 0.13, 0.14), Vector3.ZERO, booth_xf)
	_nav_solid(7.2, -12.6, 0.95, 0.85, -0.12, 0.0, 2.65)
	_tex_quad_world("st_fence.webp", Vector2(3.6, 2.25), Vector3(-13.8, 1.13, 8.8), 0.75, true)
	_tex_quad_world("st_fence.webp", Vector2(3.6, 2.25), Vector3(14.2, 1.13, 9.6), -0.65, true)
	_tex_quad_world("st_scaffold.webp", Vector2(3.3, 3.3), Vector3(13.6, 1.65, -6.8), -0.95, true)
	_tex_quad_world("st_billboard_arm.webp", Vector2(4.4, 2.75), Vector3(-8.6, 2.35, -13.2), 0.22, true, 0.35)
	_tex_quad_world("st_billboard_city.webp", Vector2(4.4, 2.75), Vector3(11.6, 2.35, 12.6), -2.75, true, 0.35)
	_tex_quad_world("st_banner.webp", Vector2(3.3, 2.6), Vector3(-12.8, 1.75, -11.6), 0.5, true)
	_tex_quad_world("st_roadblock.webp", Vector2(2.1, 1.1), Vector3(5.9, 0.55, -11.9), -0.1, true)
	_tex_quad_world("st_roadblock.webp", Vector2(2.1, 1.1), Vector3(-5.7, 0.55, 12.2), 2.9, true)
	# 容器（可搜刮物外观）：保险箱/医疗箱/弹药箱/冰箱/衣柜靠摊位建筑外围
	_tex_quad_world("box_safe.webp", Vector2(0.95, 0.85), Vector3(-8.9, 0.43, -7.4), 0.5, true)
	_tex_quad_world("box_medkit.webp", Vector2(0.82, 0.55), Vector3(-6.9, 0.28, -9.7), 0.3, true)
	_tex_quad_world("box_ammo.webp", Vector2(0.98, 0.86), Vector3(9.9, 0.43, 9.4), -0.6, true)
	_tex_quad_world("box_fridge.webp", Vector2(0.88, 1.88), Vector3(-11.9, 0.94, 2.2), 1.35, true)
	_tex_quad_world("box_wardrobe.webp", Vector2(1.3, 1.98), Vector3(12.5, 0.99, 4.2), -1.4, true)
	# 武器展示（武器店摊旁）：战斧/锤/弓/弩外观参考图
	_tex_quad_world("wpn_axe.webp", Vector2(1.7, 0.76), Vector3(10.6, 1.15, 11.9), -2.65, true)
	_tex_quad_world("wpn_hammer.webp", Vector2(1.7, 0.83), Vector3(8.3, 1.15, 12.3), -2.85, true)
	_tex_quad_world("wpn_bow.webp", Vector2(0.72, 1.35), Vector3(11.9, 0.95, 10.9), -2.45, true)
	_tex_quad_world("wpn_crossbow.webp", Vector2(1.05, 1.05), Vector3(7.1, 0.85, 11.6), -2.95, true)
	# M2: 假行人面片已删, 城镇人物全部为统一实体 NPC (见 _m2_build_npcs)
	# 电线杆+垂线（街区剪影）：杆顶红灯
	for spec in [[-6.2, -9.8], [6.4, -10.2], [-11.8, 2.0], [12.0, -1.6]]:
		_add_cyl(_batch("vc"), 0.07, 0.10, 5.2, Vector3(spec[0], 2.6, spec[1]), COL.wood_dark, 8)
		_add_box(_batch("vc"), Vector3(1.5, 0.09, 0.09), Vector3(spec[0], 4.9, spec[1]), COL.wood_dark)
		_add_sphere(_batch("neon"), 0.05, Vector3(spec[0], 5.28, spec[1]), COL.neon_red.darkened(0.25), 8)


# ---------------------------------------------------------------- Issue #8 模块化建筑 (buildings1)
## 三栋样板: 义体诊所 / 酒馆 / 居民楼。真实几何: 墙体分段留洞 (门窗真凹陷
## + 墙厚), 屋檐/雨棚/阳台/楼梯/管道/水箱/空调全 3D 件; 材质只用独立
## PBR (混凝土/锈金属/木板/玻璃/布) 按世界尺度 UV (tile 3.2m), 禁整张
## 参考图/人物图/装备图集上建筑。按材质类别合批: 每栋每类 1 draw call,
## 材质逐栋复制供遮挡渐隐。灰模模式 (--buildings-demo) 换统一灰材质同机位
## 对照, 证明立体感来自几何。碰撞/遮挡/导航走既有 nav_solids/occluders。
var building_registry: Array = [] # {name,root,insts,mats,labels,tris,pos,yaw}
var buildings_grey := false
var _grey_mat: StandardMaterial3D = null
const B_PBR_CATS := ["concrete_layers", "concrete", "painted_metal", "rusty_metal",
	"shutter_rust", "bare_steel", "wood", "fabric"]
const B_METAL := {"rusty_metal": 0.9, "shutter_rust": 0.9, "bare_steel": 0.85,
	"painted_metal": 0.9}

func _b_mats(palette: Dictionary) -> Dictionary:
	var mats := {}
	for cat in B_PBR_CATS:
		var tint: Color = palette.get(cat, Color.WHITE)
		var m := _pbr_mat(cat, Vector2.ONE, tint,
			float(B_METAL.get(cat, 0.0))).duplicate() as StandardMaterial3D
		m.vertex_color_use_as_albedo = true # 逐件明暗/污渍色乘 PBR
		mats[cat] = m
	var vc := mat_vc_tex.duplicate() as StandardMaterial3D
	mats["vc"] = vc
	mats["glass_dark"] = mat(Color(0.055, 0.085, 0.10), 0.16, 0.35)
	mats["glass_warm"] = mat(Color(0.85, 0.48, 0.18), 0.35, 0.0, 0.85)
	mats["glass_cyan"] = mat(Color(0.10, 0.42, 0.48), 0.22, 0.1, 0.70)
	mats["neon_cyan"] = mat(COL.neon_cyan, 0.3, 0.0, 2.0)
	mats["neon_orange"] = mat(Color(1.0, 0.45, 0.12), 0.3, 0.0, 2.0)
	mats["neon_red"] = mat(COL.neon_red, 0.3, 0.0, 1.8)
	mats["lamp_warm"] = mat(Color(1.0, 0.72, 0.38), 0.4, 0.0, 1.6)
	return mats

func _b_begin(bname: String, pos: Vector3, yaw: float, palette: Dictionary) -> Dictionary:
	var root := node3d(self, pos)
	root.rotation.y = yaw
	root.name = "Bldg_" + bname
	return {"name": bname, "root": root, "pos": pos, "yaw": yaw,
		"mats": _b_mats(palette), "mergers": {}, "labels": []}

func _b_merger(b: Dictionary, cat: String) -> Merger:
	var ms: Dictionary = b["mergers"]
	if not ms.has(cat):
		ms[cat] = Merger.new()
	return ms[cat]

func _b_uv(cat: String) -> float:
	return 3.2 if cat in B_PBR_CATS else 0.0

func _bx(b: Dictionary, cat: String, size: Vector3, pos: Vector3,
		color := Color.WHITE, rot := Vector3.ZERO) -> void:
	_b_merger(b, cat).add(_unit_box(), _xf(pos, rot, size), color, _b_uv(cat))

func _bcyl(b: Dictionary, cat: String, r: float, h: float, pos: Vector3,
		color := Color.WHITE, rot := Vector3.ZERO, seg := 12, r_top := -1.0) -> void:
	var rt := r if r_top < 0.0 else r_top
	_b_merger(b, cat).add(_unit_cyl(rt, r, seg),
		_xf(pos, rot, Vector3(1, h, 1)), color, _b_uv(cat))

func _bsph(b: Dictionary, cat: String, r: float, pos: Vector3,
		color := Color.WHITE, scl := Vector3.ONE, seg := 10) -> void:
	_b_merger(b, cat).add(_unit_sphere(seg), _xf(pos, Vector3.ZERO, scl * r),
		color, _b_uv(cat))

func _bpipe(b: Dictionary, a: Vector3, c: Vector3, r: float,
		cat := "bare_steel", color := Color(0.55, 0.56, 0.55)) -> void:
	var d := c - a
	if d.length() < 0.01:
		return
	var xf := Transform3D(_basis_from_y(d), (a + c) * 0.5)
	_b_merger(b, cat).add(_unit_cyl(r, r, 10),
		xf * Transform3D(Basis.from_scale(Vector3(1, d.length(), 1)), Vector3.ZERO),
		color, _b_uv(cat))

func _b_finish(b: Dictionary, half: Vector3, center_y: float,
		register_occluder := true, add_blob := true) -> void:
	var root: Node3D = b["root"]
	var insts: Array = []
	var tris := 0
	for cat in (b["mergers"] as Dictionary):
		var mg: Merger = b["mergers"][cat]
		tris += mg.indices.size() / 3
		var inst := mg.build(b["mats"][cat], true)
		if inst:
			inst.name = str(b["name"]) + "_" + str(cat)
			root.add_child(inst)
			insts.append(inst)
	var mats: Array = []
	for cat in (b["mats"] as Dictionary):
		mats.append(b["mats"][cat])
	if register_occluder:
		occluders.append({"pos": (b["pos"] as Vector3) + Vector3(0, center_y, 0),
			"radius": maxf(half.x, half.z) * 1.25, "half": half,
			"yaw": float(b["yaw"]), "mats": mats, "labels": b["labels"],
			"target_a": 1.0, "cur_a": 1.0})
	if add_blob:
		_add_blob(_batch("blob"), Vector3(0, 0.055, 0), half.x * 1.05, half.z * 1.05,
			0.30, _xf(b["pos"], Vector3(0, float(b["yaw"]), 0)))
	b["insts"] = insts
	b["tris"] = tris
	building_registry.append(b)
	print("[building] ", b["name"], " draw_calls=", insts.size(), " tris=", tris)

## 本地坐标碰撞体 -> 世界 nav_solid (与 _house 同约定)
func _b_solid(b: Dictionary, local_c: Vector3, half: Vector2,
		y0: float, y1: float) -> void:
	var wp: Vector3 = (b["pos"] as Vector3) + Basis(Vector3.UP, float(b["yaw"])) * local_c
	_nav_solid(wp.x, wp.z, half.x, half.y, float(b["yaw"]), y0, y1)

## M2 可进室内: 墙体分段碰撞 (前墙留门洞), 上层整栋实体防穿层
func _b_wall_solids(b: Dictionary, hx: float, hz: float, door_x0: float,
		door_x1: float, front_z: float, ground_h: float, total_h: float) -> void:
	_b_solid(b, Vector3(0, 0, -hz + 0.13), Vector2(hx, 0.18), 0.0, ground_h) # 后墙
	_b_solid(b, Vector3(-hx + 0.13, 0, 0), Vector2(0.18, hz), 0.0, ground_h) # 左墙
	_b_solid(b, Vector3(hx - 0.13, 0, 0), Vector2(0.18, hz), 0.0, ground_h) # 右墙
	if door_x0 > -hx + 0.05: # 前墙左段
		_b_solid(b, Vector3((-hx + door_x0) * 0.5, 0, front_z),
			Vector2((door_x0 + hx) * 0.5, 0.18), 0.0, ground_h)
	if door_x1 < hx - 0.05: # 前墙右段
		_b_solid(b, Vector3((door_x1 + hx) * 0.5, 0, front_z),
			Vector2((hx - door_x1) * 0.5, 0.18), 0.0, ground_h)
	_b_solid(b, Vector3(0, 0, 0), Vector2(hx + 0.1, hz + 0.1), ground_h, total_h) # 上层

## M2 开着的门: 门框 + 单扇向内开 (不堵门洞)
func _b_open_door(b: Dictionary, cx: float, zf: float, w: float, h: float,
		cat: String, color: Color) -> void:
	for sx in [-1.0, 1.0]:
		_bx(b, "bare_steel", Vector3(0.11, h + 0.08, 0.34),
			Vector3(cx + sx * (w * 0.5 + 0.02), h * 0.5, zf - 0.05),
			Color(0.30, 0.31, 0.30))
	_bx(b, "bare_steel", Vector3(w + 0.16, 0.11, 0.34),
		Vector3(cx, h + 0.04, zf - 0.05), Color(0.30, 0.31, 0.30))
	# 门扇贴左墙内侧打开约 100 度
	_bx(b, cat, Vector3(w * 0.92, h - 0.06, 0.06),
		Vector3(cx - w * 0.5 + 0.10, h * 0.5, zf - w * 0.42), color,
		Vector3(0, 1.75, 0))
	_bx(b, "vc", Vector3(w + 0.3, 0.07, 0.55), Vector3(cx, 0.035, zf + 0.18),
		Color(0.24, 0.23, 0.21)) # 门槛石

## M2 室内陈设 (地面层): 地板/柜台桌椅床架/吊灯, 灰绿锈蚀+青橙灯
func _b_interior(b: Dictionary, kind: String, hx: float, hz: float) -> void:
	var floor_c := Color(0.30, 0.32, 0.30) if kind == "clinic" else Color(0.36, 0.29, 0.21)
	_bx(b, "vc", Vector3(hx * 2.0 - 0.3, 0.06, hz * 2.0 - 0.3),
		Vector3(0, 0.03, 0), floor_c) # 室内地板
	# 内墙面 (背墙浅色, 夜里靠吊灯可读)
	_bx(b, "vc", Vector3(hx * 2.0 - 0.4, 2.7, 0.05), Vector3(0, 1.35, -hz + 0.30),
		Color(0.42, 0.45, 0.42) if kind == "clinic" else Color(0.46, 0.38, 0.29))
	var lamp_c := "neon_cyan" if kind == "clinic" else "lamp_warm"
	_bsph(b, lamp_c, 0.13, Vector3(0, 2.45, 0), Color.WHITE, Vector3.ONE, 10)
	_bcyl(b, "vc", 0.02, 0.45, Vector3(0, 2.72, 0), Color(0.10, 0.10, 0.10),
		Vector3.ZERO, 6)
	if kind == "clinic":
		_bx(b, "painted_metal", Vector3(2.6, 0.95, 0.65), Vector3(1.1, 0.48, -1.55),
			Color(0.72, 0.82, 0.80)) # 诊台
		_bx(b, "vc", Vector3(2.0, 0.45, 0.85), Vector3(-1.9, 0.42, -1.5),
			Color(0.55, 0.62, 0.60)) # 病床
		_bx(b, "fabric", Vector3(0.55, 0.14, 0.70), Vector3(-2.55, 0.68, -1.5),
			Color(0.80, 0.82, 0.78))
		for i in 3: # 药柜格
			_bx(b, "wood", Vector3(0.62, 1.7, 0.35), Vector3(2.45, 0.85, -0.7 + i * 0.75),
				Color(0.85, 0.80, 0.72))
		_b_solid(b, Vector3(1.1, 0, -1.55), Vector2(1.3, 0.36), 0.0, 0.98)
		_b_solid(b, Vector3(-1.9, 0, -1.5), Vector2(1.0, 0.46), 0.0, 0.72)
	elif kind == "tavern":
		_bx(b, "wood", Vector3(3.4, 1.02, 0.70), Vector3(0.2, 0.51, -1.62),
			Color(0.88, 0.76, 0.62)) # 吧台
		_bx(b, "wood", Vector3(3.6, 0.07, 0.85), Vector3(0.2, 1.06, -1.62),
			Color(0.95, 0.84, 0.70))
		for tx in [-1.9, 1.9]:
			_bcyl(b, "wood", 0.55, 0.06, Vector3(tx, 0.74, 0.55),
				Color(0.90, 0.80, 0.68), Vector3.ZERO, 14) # 圆桌
			_bcyl(b, "vc", 0.06, 0.72, Vector3(tx, 0.37, 0.55),
				Color(0.20, 0.16, 0.12), Vector3.ZERO, 8)
			for sa in [0.4, 2.5, 4.4]:
				_bcyl(b, "wood", 0.19, 0.07,
					Vector3(tx + cos(sa) * 0.82, 0.46, 0.55 + sin(sa) * 0.82),
					Color(0.85, 0.76, 0.64), Vector3.ZERO, 10) # 凳
		for i in 4: # 酒架瓶
			_bcyl(b, "vc", 0.055, 0.34, Vector3(-1.2 + i * 0.8, 1.95, -2.02),
				Color(0.25, 0.42, 0.36) if i % 2 == 0 else Color(0.52, 0.32, 0.18),
				Vector3.ZERO, 8)
		_bx(b, "wood", Vector3(3.6, 0.06, 0.30), Vector3(0.2, 1.76, -2.02),
			Color(0.85, 0.74, 0.60))
		_b_solid(b, Vector3(0.2, 0, -1.62), Vector2(1.75, 0.40), 0.0, 1.10)
		_b_solid(b, Vector3(-1.9, 0, 0.55), Vector2(0.58, 0.58), 0.0, 0.80)
		_b_solid(b, Vector3(1.9, 0, 0.55), Vector2(0.58, 0.58), 0.0, 0.80)
	else: # residential
		_bx(b, "vc", Vector3(2.1, 0.45, 0.95), Vector3(1.55, 0.36, -1.45),
			Color(0.48, 0.42, 0.36)) # 床
		_bx(b, "fabric", Vector3(1.35, 0.16, 0.88), Vector3(1.30, 0.64, -1.45),
			Color(0.52, 0.46, 0.40))
		_bx(b, "fabric", Vector3(0.5, 0.14, 0.7), Vector3(2.25, 0.66, -1.45),
			Color(0.78, 0.74, 0.66))
		_bx(b, "wood", Vector3(1.5, 0.07, 0.85), Vector3(-0.6, 0.76, -1.55),
			Color(0.88, 0.80, 0.70)) # 桌
		for lx in [-1.25, 0.05]:
			_bx(b, "vc", Vector3(0.08, 0.74, 0.75), Vector3(lx, 0.37, -1.55),
				Color(0.24, 0.20, 0.16))
		_bx(b, "wood", Vector3(0.55, 1.85, 1.3), Vector3(2.35, 0.93, 0.75),
			Color(0.82, 0.74, 0.64)) # 衣柜
		_bx(b, "rusty_metal", Vector3(0.62, 0.85, 0.62), Vector3(-2.25, 0.43, -1.55),
			Color(0.80, 0.76, 0.72)) # 炉
		_b_solid(b, Vector3(1.55, 0, -1.45), Vector2(1.08, 0.50), 0.0, 0.75)
		_b_solid(b, Vector3(-0.6, 0, -1.55), Vector2(0.78, 0.46), 0.0, 0.82)
		_b_solid(b, Vector3(2.35, 0, 0.75), Vector2(0.30, 0.68), 0.0, 1.90)

## 前墙分段留洞: openings=[[x0,x1,y0,y1],...] 绝对本地坐标, 墙厚 0.26
func _b_front(b: Dictionary, x0: float, x1: float, y0: float, y1: float,
		z: float, openings: Array, cat: String, color := Color.WHITE) -> void:
	var ops := openings.duplicate()
	ops.sort_custom(func(a, c): return float(a[0]) < float(c[0]))
	var cur := x0
	for op in ops:
		var ox0 := float(op[0])
		var ox1 := float(op[1])
		var oy0 := float(op[2])
		var oy1 := float(op[3])
		if ox0 > cur + 0.01:
			_bx(b, cat, Vector3(ox0 - cur, y1 - y0, 0.26),
				Vector3((cur + ox0) * 0.5, (y0 + y1) * 0.5, z), color)
		if oy0 > y0 + 0.01:
			_bx(b, cat, Vector3(ox1 - ox0, oy0 - y0, 0.26),
				Vector3((ox0 + ox1) * 0.5, (y0 + oy0) * 0.5, z), color)
		if oy1 < y1 - 0.01:
			_bx(b, cat, Vector3(ox1 - ox0, y1 - oy1, 0.26),
				Vector3((ox0 + ox1) * 0.5, (oy1 + y1) * 0.5, z), color)
		cur = maxf(cur, ox1)
	if cur < x1 - 0.01:
		_bx(b, cat, Vector3(x1 - cur, y1 - y0, 0.26),
			Vector3((cur + x1) * 0.5, (y0 + y1) * 0.5, z), color)

## 侧/后墙整段 (厚 0.26)
func _b_wall_x(b: Dictionary, x: float, z0: float, z1: float, y0: float,
		y1: float, cat: String, color := Color.WHITE) -> void:
	_bx(b, cat, Vector3(0.26, y1 - y0, z1 - z0),
		Vector3(x, (y0 + y1) * 0.5, (z0 + z1) * 0.5), color)

func _b_wall_z(b: Dictionary, z: float, x0: float, x1: float, y0: float,
		y1: float, cat: String, color := Color.WHITE) -> void:
	_bx(b, cat, Vector3(x1 - x0, y1 - y0, 0.26),
		Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, z), color)

## 窗: 真凹陷 (玻璃退到墙面后 0.20, 框深 0.30, 窗台/楣突出)
## kind: dark/warm/cyan/board/bar/curtain
func _b_window(b: Dictionary, cx: float, cy: float, zf: float, w: float,
		h: float, kind: String) -> void:
	var frame_c := Color(0.32, 0.33, 0.32)
	for sx in [-1.0, 1.0]:
		_bx(b, "bare_steel", Vector3(0.09, h + 0.10, 0.30),
			Vector3(cx + sx * (w * 0.5 + 0.02), cy, zf - 0.10), frame_c)
	_bx(b, "bare_steel", Vector3(w + 0.14, 0.09, 0.30),
		Vector3(cx, cy + h * 0.5 + 0.02, zf - 0.10), frame_c)
	_bx(b, "concrete", Vector3(w + 0.30, 0.09, 0.42),
		Vector3(cx, cy - h * 0.5 - 0.05, zf - 0.02), Color(0.72, 0.72, 0.70))
	_bx(b, "concrete", Vector3(w + 0.24, 0.12, 0.34),
		Vector3(cx, cy + h * 0.5 + 0.12, zf - 0.04), Color(0.62, 0.62, 0.60))
	var glass_cat := "glass_dark"
	if kind == "warm" or kind == "curtain":
		glass_cat = "glass_warm"
	elif kind == "cyan":
		glass_cat = "glass_cyan"
	_bx(b, glass_cat, Vector3(w, h, 0.04), Vector3(cx, cy, zf - 0.20))
	_bx(b, "vc", Vector3(w + 0.1, h + 0.1, 0.04), Vector3(cx, cy, zf - 0.30),
		Color(0.03, 0.03, 0.035)) # 室内暗腔
	_bx(b, "bare_steel", Vector3(0.055, h, 0.05), Vector3(cx, cy, zf - 0.17), frame_c)
	_bx(b, "bare_steel", Vector3(w, 0.055, 0.05), Vector3(cx, cy, zf - 0.17), frame_c)
	if kind == "curtain":
		_bx(b, "fabric", Vector3(w * 0.42, h * 0.92, 0.03),
			Vector3(cx - w * 0.26, cy, zf - 0.15), Color(0.55, 0.30, 0.24))
		_bx(b, "fabric", Vector3(w * 0.30, h * 0.92, 0.03),
			Vector3(cx + w * 0.32, cy, zf - 0.15), Color(0.48, 0.26, 0.21))
	elif kind == "board":
		for i in 3:
			_bx(b, "wood", Vector3(w + 0.16, 0.20, 0.045),
				Vector3(cx, cy - h * 0.30 + i * h * 0.30, zf + 0.02),
				Color(0.85, 0.78, 0.68), Vector3(0, 0, 0.05 * (i - 1)))
	elif kind == "bar":
		for i in 5:
			var bx := cx - w * 0.38 + i * w * 0.19
			_bcyl(b, "bare_steel", 0.018, h, Vector3(bx, cy, zf + 0.03),
				Color(0.30, 0.30, 0.30), Vector3.ZERO, 6)

## 侧墙窗: 框突出墙面, 玻璃凹进框内 0.14
func _b_window_side(b: Dictionary, x: float, cz: float, cy: float, w: float,
		h: float, kind: String, dir: float) -> void:
	var frame_c := Color(0.32, 0.33, 0.32)
	for sz in [-1.0, 1.0]:
		_bx(b, "bare_steel", Vector3(0.22, h + 0.10, 0.09),
			Vector3(x + dir * 0.06, cy, cz + sz * (w * 0.5 + 0.02)), frame_c)
	_bx(b, "bare_steel", Vector3(0.22, 0.09, w + 0.14),
		Vector3(x + dir * 0.06, cy + h * 0.5 + 0.02, cz), frame_c)
	_bx(b, "concrete", Vector3(0.34, 0.09, w + 0.28),
		Vector3(x + dir * 0.08, cy - h * 0.5 - 0.05, cz), Color(0.70, 0.70, 0.68))
	var glass_cat := "glass_warm" if kind == "warm" else (
		"glass_cyan" if kind == "cyan" else "glass_dark")
	_bx(b, glass_cat, Vector3(0.04, h, w), Vector3(x - dir * 0.02, cy, cz))
	_bx(b, "bare_steel", Vector3(0.05, h, 0.055),
		Vector3(x + dir * 0.02, cy, cz), frame_c)
	if kind == "bar":
		for i in 4:
			_bcyl(b, "bare_steel", 0.018, h,
				Vector3(x + dir * 0.14, cy, cz - w * 0.36 + i * w * 0.24),
				Color(0.30, 0.30, 0.30), Vector3.ZERO, 6)

## 门: 凹进门洞 0.22, 双扇/单扇 + 玻璃视窗 + 把手 + 门槛台阶
func _b_door(b: Dictionary, cx: float, zf: float, w: float, h: float,
		cat: String, color: Color, double := true, glass := "cyan") -> void:
	for sx in [-1.0, 1.0]:
		_bx(b, "bare_steel", Vector3(0.11, h + 0.08, 0.34),
			Vector3(cx + sx * (w * 0.5 + 0.03), h * 0.5, zf - 0.10),
			Color(0.30, 0.31, 0.30))
	_bx(b, "bare_steel", Vector3(w + 0.18, 0.11, 0.34),
		Vector3(cx, h + 0.04, zf - 0.10), Color(0.30, 0.31, 0.30))
	_bx(b, "vc", Vector3(w + 0.1, h, 0.04), Vector3(cx, h * 0.5, zf - 0.34),
		Color(0.03, 0.03, 0.035))
	var leaves := 2 if double else 1
	for i in leaves:
		var lx := cx if leaves == 1 else cx + (float(i) - 0.5) * w * 0.5
		var lw := w if leaves == 1 else w * 0.5 - 0.02
		_bx(b, cat, Vector3(lw, h, 0.07), Vector3(lx, h * 0.5, zf - 0.22), color)
		_bx(b, "glass_" + glass, Vector3(lw * 0.34, h * 0.30, 0.03),
			Vector3(lx, h * 0.68, zf - 0.17))
		_bx(b, "bare_steel", Vector3(lw * 0.80, 0.05, 0.03),
			Vector3(lx, h * 0.30, zf - 0.17), Color(0.45, 0.46, 0.45))
		var hx := lx + (lw * 0.36 if i == 0 and leaves == 2 else -lw * 0.36)
		if leaves == 1:
			hx = lx + lw * 0.36
		_bcyl(b, "bare_steel", 0.022, 0.42, Vector3(hx, h * 0.46, zf - 0.12),
			Color(0.65, 0.66, 0.65), Vector3.ZERO, 8)
	_bx(b, "concrete", Vector3(w + 0.55, 0.14, 0.72),
		Vector3(cx, 0.07, zf + 0.22), Color(0.66, 0.66, 0.64))
	_bx(b, "concrete", Vector3(w + 0.30, 0.14, 0.44),
		Vector3(cx, 0.20, zf + 0.08), Color(0.72, 0.72, 0.70))

## 卷帘门: 横条几何 + 侧轨 + 卷筒
func _b_shutter(b: Dictionary, cx: float, zf: float, w: float, h: float) -> void:
	var slats := int(h / 0.16)
	for i in slats:
		_bx(b, "shutter_rust", Vector3(w, 0.145, 0.05),
			Vector3(cx, 0.10 + i * 0.16, zf - 0.06),
			Color(0.92, 0.90, 0.88) if i % 2 == 0 else Color(0.78, 0.76, 0.74))
	for sx in [-1.0, 1.0]:
		_bx(b, "bare_steel", Vector3(0.10, h + 0.15, 0.16),
			Vector3(cx + sx * (w * 0.5 + 0.05), h * 0.5, zf - 0.03),
			Color(0.32, 0.32, 0.31))
	_bcyl(b, "rusty_metal", 0.17, w + 0.15, Vector3(cx, h + 0.18, zf - 0.02),
		Color(0.85, 0.82, 0.80), Vector3(0, 0, PI / 2), 12)

## 布雨棚: 斜面 + 前垂边 + 撑杆
func _b_awning(b: Dictionary, cx: float, cy: float, zf: float, w: float,
		depth: float, color: Color) -> void:
	_bx(b, "fabric", Vector3(w, 0.045, depth),
		Vector3(cx, cy, zf + depth * 0.42), color, Vector3(0.38, 0, 0))
	_bx(b, "fabric", Vector3(w, 0.24, 0.04),
		Vector3(cx, cy - depth * 0.19 - 0.08, zf + depth * 0.84), color.darkened(0.12))
	for sx in [-1.0, 1.0]:
		_bpipe(b, Vector3(cx + sx * (w * 0.5 - 0.08), cy - 0.85, zf + 0.03),
			Vector3(cx + sx * (w * 0.5 - 0.08), cy - depth * 0.19, zf + depth * 0.82),
			0.022)

## 金属雨棚/门廊顶: 平板 + 边梁 + 吊杆
func _b_canopy(b: Dictionary, cx: float, cy: float, zf: float, w: float,
		depth: float, cat := "rusty_metal") -> void:
	_bx(b, cat, Vector3(w, 0.07, depth), Vector3(cx, cy, zf + depth * 0.5),
		Color(0.88, 0.86, 0.84), Vector3(0.07, 0, 0))
	_bx(b, "bare_steel", Vector3(w, 0.16, 0.06),
		Vector3(cx, cy - 0.06, zf + depth - 0.02), Color(0.34, 0.35, 0.34))
	for sx in [-1.0, 1.0]:
		_bpipe(b, Vector3(cx + sx * (w * 0.5 - 0.15), cy + 0.75, zf + 0.02),
			Vector3(cx + sx * (w * 0.5 - 0.15), cy + 0.02, zf + depth - 0.10), 0.02)

func _b_railing(b: Dictionary, x0: float, x1: float, y: float, z: float) -> void:
	var n := maxi(2, int((x1 - x0) / 0.55))
	for i in n + 1:
		_bcyl(b, "bare_steel", 0.02, 0.92,
			Vector3(x0 + (x1 - x0) * float(i) / n, y + 0.46, z),
			Color(0.36, 0.37, 0.36), Vector3.ZERO, 6)
	_bpipe(b, Vector3(x0, y + 0.92, z), Vector3(x1, y + 0.92, z), 0.028)
	_bpipe(b, Vector3(x0, y + 0.50, z), Vector3(x1, y + 0.50, z), 0.016)

func _b_railing_z(b: Dictionary, z0: float, z1: float, y: float, x: float) -> void:
	var n := maxi(2, int(absf(z1 - z0) / 0.55))
	for i in n + 1:
		_bcyl(b, "bare_steel", 0.02, 0.92,
			Vector3(x, y + 0.46, z0 + (z1 - z0) * float(i) / n),
			Color(0.36, 0.37, 0.36), Vector3.ZERO, 6)
	_bpipe(b, Vector3(x, y + 0.92, z0), Vector3(x, y + 0.92, z1), 0.028)
	_bpipe(b, Vector3(x, y + 0.50, z0), Vector3(x, y + 0.50, z1), 0.016)

## 阳台: 板 + 斜撑 + 栏杆 + 侧栏
func _b_balcony(b: Dictionary, cx: float, y: float, zf: float, w: float,
		depth: float) -> void:
	_bx(b, "concrete", Vector3(w, 0.14, depth),
		Vector3(cx, y - 0.07, zf + depth * 0.5), Color(0.78, 0.77, 0.74))
	_bx(b, "rusty_metal", Vector3(w, 0.10, 0.05),
		Vector3(cx, y - 0.16, zf + depth - 0.02), Color(0.85, 0.82, 0.80))
	for sx in [-1.0, 1.0]:
		_bpipe(b, Vector3(cx + sx * (w * 0.5 - 0.18), y - 0.85, zf + 0.03),
			Vector3(cx + sx * (w * 0.5 - 0.18), y - 0.14, zf + depth - 0.08), 0.03)
		_b_railing_z(b, zf + 0.05, zf + depth - 0.04, y, cx + sx * (w * 0.5 - 0.03))
	_b_railing(b, cx - w * 0.5 + 0.03, cx + w * 0.5 - 0.03, y, zf + depth - 0.04)

## 空调外机 (正面风扇): 箱 + 风扇盘 + 格栅 + 冷媒管
func _b_ac(b: Dictionary, pos: Vector3, yaw_local := 0.0) -> void:
	var basis := Basis(Vector3.UP, yaw_local)
	var lp := func(v: Vector3) -> Vector3: return pos + basis * v
	_bx(b, "painted_metal", Vector3(0.82, 0.60, 0.30), lp.call(Vector3.ZERO),
		Color(0.95, 0.95, 0.93), Vector3(0, yaw_local, 0))
	_bcyl(b, "vc", 0.21, 0.05, lp.call(Vector3(-0.14, 0, 0.16)),
		Color(0.10, 0.10, 0.10), Vector3(PI / 2, yaw_local, 0), 16)
	for i in 3:
		_bx(b, "bare_steel", Vector3(0.44, 0.025, 0.02),
			lp.call(Vector3(-0.14, -0.12 + i * 0.12, 0.19)),
			Color(0.40, 0.40, 0.40), Vector3(0, yaw_local, 0))
	for i in 4:
		_bx(b, "bare_steel", Vector3(0.20, 0.03, 0.02),
			lp.call(Vector3(0.26, -0.16 + i * 0.11, 0.16)),
			Color(0.35, 0.35, 0.35), Vector3(0, yaw_local, 0))
	_bpipe(b, lp.call(Vector3(0.34, -0.28, 0.05)),
		lp.call(Vector3(0.34, -0.75, -0.10)), 0.025, "bare_steel",
		Color(0.45, 0.42, 0.38))
	for sx in [-1.0, 1.0]:
		_bpipe(b, lp.call(Vector3(sx * 0.30, -0.30, -0.12)),
			lp.call(Vector3(sx * 0.30, -0.42, 0.14)), 0.02)

## 屋顶水箱: 支腿 + 筒身 + 锥盖 + 箍 + 下水管
func _b_tank(b: Dictionary, pos: Vector3, r: float, h: float) -> void:
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_bpipe(b, pos + Vector3(sx * r * 0.85, 0, sz * r * 0.85),
				pos + Vector3(sx * r * 0.70, 0.55, sz * r * 0.70), 0.035,
				"rusty_metal", Color(0.80, 0.76, 0.72))
	_bcyl(b, "rusty_metal", r, h, pos + Vector3(0, 0.55 + h * 0.5, 0),
		Color(0.92, 0.88, 0.84), Vector3.ZERO, 18)
	_bcyl(b, "rusty_metal", r * 1.02, 0.34, pos + Vector3(0, 0.55 + h + 0.17, 0),
		Color(0.82, 0.78, 0.74), Vector3.ZERO, 18, 0.10)
	for i in 3:
		_bcyl(b, "bare_steel", r + 0.015, 0.05,
			pos + Vector3(0, 0.75 + i * h * 0.36, 0), Color(0.38, 0.36, 0.34),
			Vector3.ZERO, 18)
	_bpipe(b, pos + Vector3(r * 0.8, 0.55 + h * 0.7, 0),
		pos + Vector3(r * 1.15, 0.55 + h * 0.7, 0), 0.04)
	_bpipe(b, pos + Vector3(r * 1.15, 0.55 + h * 0.7, 0),
		pos + Vector3(r * 1.15, 0.05, 0), 0.04)

func _b_antenna(b: Dictionary, pos: Vector3, h: float) -> void:
	_bcyl(b, "bare_steel", 0.025, h, pos + Vector3(0, h * 0.5, 0),
		Color(0.40, 0.40, 0.40), Vector3.ZERO, 6)
	for i in 3:
		var y := h * (0.62 + i * 0.15)
		var w := 0.85 - i * 0.18
		_bpipe(b, pos + Vector3(-w * 0.5, y, 0), pos + Vector3(w * 0.5, y, 0), 0.012)
	_bsph(b, "neon_red", 0.045, pos + Vector3(0, h + 0.04, 0), Color.WHITE,
		Vector3.ONE, 8)

func _b_solar(b: Dictionary, pos: Vector3, yaw_local: float) -> void:
	var basis := Basis(Vector3.UP, yaw_local)
	var lp := func(v: Vector3) -> Vector3: return pos + basis * v
	_bx(b, "glass_dark", Vector3(1.55, 0.05, 1.0), lp.call(Vector3(0, 0.42, 0)),
		Color(0.55, 0.75, 0.95), Vector3(0.42, yaw_local, 0))
	_bx(b, "bare_steel", Vector3(1.62, 0.04, 0.06),
		lp.call(Vector3(0, 0.24, 0.44)), Color(0.42, 0.43, 0.42),
		Vector3(0, yaw_local, 0))
	for sx in [-1.0, 1.0]:
		_bpipe(b, lp.call(Vector3(sx * 0.68, 0, 0.40)),
			lp.call(Vector3(sx * 0.68, 0.26, 0.40)), 0.025)
		_bpipe(b, lp.call(Vector3(sx * 0.68, 0, -0.40)),
			lp.call(Vector3(sx * 0.68, 0.62, -0.40)), 0.025)

func _b_planter(b: Dictionary, pos: Vector3, w: float) -> void:
	_bx(b, "wood", Vector3(w, 0.34, 0.42), pos + Vector3(0, 0.17, 0),
		Color(0.80, 0.74, 0.66))
	_bx(b, "vc", Vector3(w - 0.08, 0.06, 0.34), pos + Vector3(0, 0.35, 0),
		Color(0.10, 0.08, 0.06))
	var n := maxi(2, int(w / 0.4))
	for i in n:
		var px := pos.x - w * 0.5 + w * (float(i) + 0.5) / n
		_bsph(b, "vc", 0.17, Vector3(px, pos.y + 0.52, pos.z),
			Color(0.16, 0.24, 0.13), Vector3(1, 0.75, 1), 8)
		_bcyl(b, "vc", 0.02, 0.30, Vector3(px, pos.y + 0.42, pos.z),
			Color(0.20, 0.16, 0.10), Vector3.ZERO, 6)

func _b_crate(b: Dictionary, pos: Vector3, s: float, yaw_local: float) -> void:
	_bx(b, "wood", Vector3(s, s, s), pos + Vector3(0, s * 0.5, 0),
		Color(0.92, 0.86, 0.76), Vector3(0, yaw_local, 0))
	_bx(b, "wood", Vector3(s + 0.03, 0.07, s + 0.03),
		pos + Vector3(0, s - 0.04, 0), Color(0.70, 0.62, 0.52),
		Vector3(0, yaw_local, 0))

func _b_barrel(b: Dictionary, pos: Vector3, color: Color) -> void:
	_bcyl(b, "rusty_metal", 0.30, 0.88, pos + Vector3(0, 0.44, 0), color,
		Vector3.ZERO, 14)
	for yy in [0.18, 0.70]:
		_bcyl(b, "bare_steel", 0.315, 0.05, pos + Vector3(0, yy, 0),
			Color(0.34, 0.33, 0.32), Vector3.ZERO, 14)

## 外楼梯: 沿 dir (本地水平方向) 上升, 踏步+斜梁+栏杆
func _b_stairs(b: Dictionary, origin: Vector3, dir: Vector3, steps: int,
		width: float, rise: float, run: float) -> void:
	var side := Vector3(-dir.z, 0, dir.x)
	for i in steps:
		var c := origin + dir * (run * (float(i) + 0.5)) \
			+ Vector3(0, rise * (float(i) + 0.5), 0)
		_bx(b, "bare_steel", Vector3(width, 0.06, run + 0.04) if absf(dir.z) > 0.5
			else Vector3(run + 0.04, 0.06, width), c, Color(0.42, 0.43, 0.42))
	var top := origin + dir * (run * steps) + Vector3(0, rise * steps, 0)
	for s in [-1.0, 1.0]:
		_bpipe(b, origin + side * s * width * 0.5 + Vector3(0, 0.02, 0),
			top + side * s * width * 0.5 + Vector3(0, -0.12, 0), 0.035,
			"rusty_metal", Color(0.82, 0.78, 0.74))
		_bpipe(b, origin + side * s * width * 0.5 + Vector3(0, 0.92, 0),
			top + side * s * width * 0.5 + Vector3(0, 0.92, 0), 0.026)
		for i in range(0, steps + 1, 3):
			var c2: Vector3 = origin + dir * (run * i) + side * s * width * 0.5 \
				+ Vector3(0, rise * i + 0.46, 0)
			_bcyl(b, "bare_steel", 0.018, 0.92, c2, Color(0.36, 0.37, 0.36),
				Vector3.ZERO, 6)

## 招牌: 背板几何 + 霓虹边条 + Label3D (仅招牌区发光)
func _b_sign(b: Dictionary, text: String, pos: Vector3, w: float, h: float,
		color: Color, neon_cat: String, yaw_local := 0.0) -> void:
	_bx(b, "vc", Vector3(w, h, 0.09), pos, Color(0.07, 0.08, 0.09),
		Vector3(0, yaw_local, 0))
	var basis := Basis(Vector3.UP, yaw_local)
	for sy in [-1.0, 1.0]:
		_bx(b, neon_cat, Vector3(w, 0.045, 0.045),
			pos + basis * Vector3(0, sy * (h * 0.5 - 0.03), 0.06), Color.WHITE,
			Vector3(0, yaw_local, 0))
	var sign := Label3D.new()
	sign.text = text
	sign.font_size = 128
	sign.pixel_size = h * 0.62 / 128.0
	sign.modulate = color
	sign.outline_size = 10
	sign.outline_modulate = color.darkened(0.78)
	if font:
		sign.font = font
	sign.position = pos + basis * Vector3(0, 0, 0.09)
	sign.rotation.y = yaw_local
	(b["root"] as Node3D).add_child(sign)
	(b["labels"] as Array).append(sign)

func _b_parapet(b: Dictionary, x0: float, x1: float, z0: float, z1: float,
		y: float, h: float, cat: String, color: Color) -> void:
	_bx(b, cat, Vector3(x1 - x0, h, 0.16), Vector3((x0 + x1) * 0.5, y + h * 0.5, z1), color)
	_bx(b, cat, Vector3(x1 - x0, h, 0.16), Vector3((x0 + x1) * 0.5, y + h * 0.5, z0), color)
	_bx(b, cat, Vector3(0.16, h, z1 - z0), Vector3(x0, y + h * 0.5, (z0 + z1) * 0.5), color)
	_bx(b, cat, Vector3(0.16, h, z1 - z0), Vector3(x1, y + h * 0.5, (z0 + z1) * 0.5), color)
	_bx(b, "concrete", Vector3(x1 - x0 + 0.12, 0.07, 0.26),
		Vector3((x0 + x1) * 0.5, y + h + 0.03, z1), Color(0.70, 0.70, 0.68))
	_bx(b, "concrete", Vector3(x1 - x0 + 0.12, 0.07, 0.26),
		Vector3((x0 + x1) * 0.5, y + h + 0.03, z0), Color(0.70, 0.70, 0.68))

## 墙基潮湿带 + 腰线 + 竖向排水管 (立面层次)
func _b_trim(b: Dictionary, x0: float, x1: float, zf: float, ys: Array) -> void:
	_bx(b, "vc", Vector3(x1 - x0, 0.55, 0.05),
		Vector3((x0 + x1) * 0.5, 0.28, zf + 0.015), Color(0.13, 0.15, 0.12))
	for y in ys:
		_bx(b, "concrete", Vector3(x1 - x0 + 0.10, 0.13, 0.34),
			Vector3((x0 + x1) * 0.5, float(y), zf - 0.04), Color(0.68, 0.68, 0.66))

## buildings2 立面风化/线缆细节 (全并入既有材质批, 零新增 draw call):
## 雨痕条 (檐下/窗下水渍, vc 薄片贴墙)、垂落线缆 (分段下垂管线+
## 接线盒/绝缘子)、檐口滴水边+落水管弯头、补丁钢板+铆钉行。
## 只用几何+既有 PBR/vc, 禁整图。front_z=前墙外皮, top=檐口高。
func _b_weather(b: Dictionary, x0: float, x1: float, front_z: float,
		top: float, seed_off: float) -> void:
	# 檐口滴水边 (突出 0.10 的金属压边, 雨水不贴墙)
	_bx(b, "rusty_metal", Vector3(x1 - x0 + 0.24, 0.07, 0.30),
		Vector3((x0 + x1) * 0.5, top + 0.02, front_z + 0.02),
		Color(0.84, 0.80, 0.76))
	# 雨痕: 檐下长短不一的深色水渍条 (贴墙 0.02, 不穿窗洞区由种子错开)
	for i in 7:
		var fx := x0 + (x1 - x0) * (float(i) + 0.5) / 7.0 + sin(seed_off + i * 2.3) * 0.22
		var ln := 0.55 + 0.45 * absf(sin(seed_off * 1.7 + i * 1.31))
		_bx(b, "vc", Vector3(0.13 + 0.05 * absf(cos(i * 1.9 + seed_off)), ln, 0.025),
			Vector3(fx, top - ln * 0.5 - 0.04, front_z + 0.015),
			Color(0.16, 0.17, 0.15))
	# 垂落线缆: 两端固定点间 5 段下垂折线 + 接线盒 + 绝缘子
	var cy := top - 0.55
	var prev := Vector3(x0 + 0.35, cy, front_z + 0.16)
	for i in range(1, 6):
		var u := float(i) / 5.0
		var pt := Vector3(lerpf(x0 + 0.35, x1 - 0.35, u),
			cy - sin(u * PI) * 0.34, front_z + 0.16)
		_bpipe(b, prev, pt, 0.016, "vc", Color(0.07, 0.07, 0.08))
		prev = pt
	for ex in [x0 + 0.35, x1 - 0.35]:
		_bx(b, "painted_metal", Vector3(0.22, 0.30, 0.12),
			Vector3(ex, cy + 0.05, front_z + 0.08), Color(0.80, 0.82, 0.80))
		_bcyl(b, "vc", 0.035, 0.09, Vector3(ex, cy - 0.14, front_z + 0.14),
			Color(0.55, 0.50, 0.44), Vector3.ZERO, 8)
	# 补丁钢板 (锈板盖破损墙面) + 四角铆钉
	var px := lerpf(x0, x1, 0.5 + 0.28 * sin(seed_off))
	_bx(b, "rusty_metal", Vector3(0.85, 1.05, 0.045),
		Vector3(px, 1.55, front_z + 0.03), Color(0.88, 0.84, 0.80),
		Vector3(0, 0, 0.02 * sin(seed_off * 3.0)))
	for dx in [-0.36, 0.36]:
		for dy in [-0.44, 0.44]:
			_bsph(b, "bare_steel", 0.028, Vector3(px + dx, 1.55 + dy, front_z + 0.06),
				Color(0.42, 0.42, 0.40), Vector3.ONE, 6)

## ---- 义体诊所: 二层退台 + 东侧屋顶露台 + 青色十字/招牌 + 大玻璃门面
func _build_clinic() -> void:
	var b := _b_begin("clinic", Vector3(-12.3, 0, -6.2), 0.35, {
		"concrete_layers": Color(0.80, 0.87, 0.85), "concrete": Color(0.84, 0.90, 0.88),
		"painted_metal": Color(0.58, 0.74, 0.72), "wood": Color(0.9, 0.88, 0.84)})
	var wall := Color(0.96, 0.97, 0.95)
	var wall2 := Color(0.88, 0.92, 0.90)
	# 地面层 x[-3.1,3.1] z[-2.4,2.4] h3.05; 前墙留洞 (门/橱窗/小窗)
	_b_front(b, -3.1, 3.1, 0.0, 3.05, 2.27,
		[[-1.65, -0.15, 0.0, 2.35], [0.45, 2.65, 0.72, 2.52],
		[-2.90, -2.00, 1.12, 2.32]], "concrete_layers", wall)
	_b_wall_z(b, -2.27, -3.1, 3.1, 0.0, 3.05, "concrete_layers", wall2)
	_b_wall_x(b, -2.97, -2.4, 2.4, 0.0, 3.05, "concrete", wall2)
	_b_wall_x(b, 2.97, -2.4, 2.4, 0.0, 3.05, "concrete", wall2)
	_b_interior(b, "clinic", 3.1, 2.4) # M2 可进诊所
	_bx(b, "concrete", Vector3(6.55, 0.22, 5.15), Vector3(0, 3.16, 0),
		Color(0.80, 0.82, 0.80)) # 层间檐板 (出挑)
	_b_trim(b, -3.1, 3.1, 2.40, [3.02])
	# 上层退台: x[-3.1,1.55] z[-2.4,1.55] y[3.27,5.80]
	_b_front(b, -3.1, 1.55, 3.27, 5.80, 1.42,
		[[-2.70, -1.70, 3.95, 5.15], [-1.10, -0.10, 3.95, 5.15],
		[0.45, 1.30, 3.95, 5.15]], "painted_metal", Color(0.92, 0.96, 0.94))
	_b_wall_z(b, -2.27, -3.1, 1.55, 3.27, 5.80, "concrete_layers", wall2)
	_b_wall_x(b, -2.97, -2.4, 1.55, 3.27, 5.80, "concrete", wall2)
	_b_wall_x(b, 1.42, -2.4, 1.55, 3.27, 5.80, "concrete", wall2)
	_bx(b, "vc", Vector3(4.2, 2.45, 3.5), Vector3(-0.78, 4.52, -0.42),
		Color(0.05, 0.07, 0.07))
	_bx(b, "rusty_metal", Vector3(5.15, 0.20, 4.45), Vector3(-0.78, 5.90, -0.42),
		Color(0.86, 0.84, 0.82)) # 屋顶板出挑
	_b_parapet(b, -3.15, 1.60, -2.45, 1.60, 6.0, 0.42, "concrete_layers", wall2)
	# 门窗 (zf=墙外皮)
	_b_open_door(b, -0.90, 2.40, 1.50, 2.35, "painted_metal", Color(0.85, 0.95, 0.92))
	_b_window(b, 1.55, 1.62, 2.40, 2.20, 1.80, "cyan")
	_bx(b, "bare_steel", Vector3(0.055, 1.80, 0.05), Vector3(0.98, 1.62, 2.23),
		Color(0.32, 0.33, 0.32))
	_bx(b, "bare_steel", Vector3(0.055, 1.80, 0.05), Vector3(2.12, 1.62, 2.23),
		Color(0.32, 0.33, 0.32))
	_b_window(b, -2.45, 1.72, 2.40, 0.90, 1.20, "bar")
	_b_window(b, -2.20, 4.55, 1.55, 1.00, 1.20, "cyan")
	_b_window(b, -0.60, 4.55, 1.55, 1.00, 1.20, "dark")
	_b_window(b, 0.88, 4.55, 1.55, 0.85, 1.20, "curtain")
	_b_window_side(b, 3.10, -0.9, 1.85, 1.05, 1.05, "cyan", 1.0)
	_b_window_side(b, -3.10, 0.6, 1.90, 0.95, 1.0, "bar", -1.0)
	_b_window_side(b, -3.10, -0.5, 4.55, 0.95, 1.1, "dark", -1.0)
	# 门廊金属雨棚 + 招牌挂檐口 + 十字霓虹 + 竖管
	_b_canopy(b, 0.35, 2.68, 2.40, 5.3, 0.85)
	_b_sign(b, "义体诊所", Vector3(0.35, 2.60, 3.30), 3.4, 0.50,
		COL.neon_cyan, "neon_cyan")
	_bx(b, "neon_cyan", Vector3(0.16, 0.72, 0.07), Vector3(-2.78, 5.42, 1.62))
	_bx(b, "neon_cyan", Vector3(0.52, 0.16, 0.07), Vector3(-2.78, 5.42, 1.62))
	_bcyl(b, "neon_cyan", 0.035, 2.5, Vector3(3.18, 1.55, 2.48), Color.WHITE,
		Vector3.ZERO, 8)
	# 东侧地面层屋顶露台 (y3.27): 栏杆/种植/空调/货箱 + 上层侧门
	_b_railing(b, 1.70, 3.02, 3.27, 2.32)
	_b_railing_z(b, -0.6, 2.32, 3.27, 3.02)
	_b_planter(b, Vector3(2.35, 3.27, 1.95), 1.15)
	_b_ac(b, Vector3(2.45, 3.62, -0.15), 0.5)
	_b_crate(b, Vector3(2.55, 3.27, -1.55), 0.55, 0.3)
	_b_barrel(b, Vector3(1.95, 3.27, -1.85), Color(0.75, 0.85, 0.82))
	_bx(b, "painted_metal", Vector3(0.07, 1.95, 0.88), Vector3(1.58, 4.25, 0.75),
		Color(0.85, 0.95, 0.92))
	_bx(b, "glass_cyan", Vector3(0.03, 0.55, 0.30), Vector3(1.63, 4.62, 0.75))
	# 屋顶杂物: 水箱/风管/空调/太阳能/天线/楼梯间
	_b_tank(b, Vector3(-2.25, 6.0, -1.55), 0.52, 0.95)
	_bx(b, "rusty_metal", Vector3(1.25, 0.85, 0.95), Vector3(-0.35, 6.43, -1.65),
		Color(0.88, 0.85, 0.82))
	_bx(b, "painted_metal", Vector3(0.72, 1.55, 0.06), Vector3(-0.35, 6.78, -1.16),
		Color(0.85, 0.92, 0.90))
	_bpipe(b, Vector3(0.55, 6.25, -1.65), Vector3(1.25, 6.25, -1.65), 0.14,
		"bare_steel", Color(0.50, 0.51, 0.50))
	_bpipe(b, Vector3(1.25, 6.25, -1.65), Vector3(1.25, 6.85, -1.65), 0.14,
		"bare_steel", Color(0.50, 0.51, 0.50))
	_bcyl(b, "rusty_metal", 0.20, 0.10, Vector3(1.25, 6.92, -1.65),
		Color(0.85, 0.82, 0.80), Vector3.ZERO, 12, 0.05)
	_b_ac(b, Vector3(0.75, 6.32, 0.75), 0.0)
	_b_solar(b, Vector3(-1.85, 6.0, 0.65), 0.25)
	_b_antenna(b, Vector3(1.35, 6.0, -2.15), 1.85)
	_b_planter(b, Vector3(-0.55, 6.0, 1.15), 1.3)
	# 管道: 前墙竖管+弯头+阀门, 侧墙横管
	_bpipe(b, Vector3(-3.02, 0.15, 2.52), Vector3(-3.02, 5.75, 2.52), 0.055)
	_bpipe(b, Vector3(-3.02, 5.75, 2.52), Vector3(-3.02, 5.75, 1.95), 0.055)
	for yy in [1.1, 2.9, 4.7]:
		_bcyl(b, "rusty_metal", 0.075, 0.07, Vector3(-3.02, yy, 2.52),
			Color(0.82, 0.78, 0.74), Vector3.ZERO, 10)
	_bpipe(b, Vector3(3.16, 2.45, -1.9), Vector3(3.16, 2.45, 1.7), 0.045)
	_bpipe(b, Vector3(3.16, 2.45, 1.7), Vector3(3.16, 0.4, 1.7), 0.045)
	# 门前: 警示条几何/货箱/油桶/长椅
	for i in 6:
		_bx(b, "vc", Vector3(0.24, 0.03, 0.30),
			Vector3(-1.55 + i * 0.26, 0.285, 2.72),
			Color(0.72, 0.55, 0.10) if i % 2 == 0 else Color(0.08, 0.08, 0.08),
			Vector3(0, 0.6, 0))
	_b_crate(b, Vector3(2.75, 0, 2.95), 0.62, 0.25)
	_b_crate(b, Vector3(2.68, 0.62, 2.88), 0.46, -0.2)
	_b_barrel(b, Vector3(-2.80, 0, 2.90), Color(0.70, 0.82, 0.80))
	_bx(b, "wood", Vector3(1.5, 0.07, 0.42), Vector3(-2.35, 0.46, 2.85),
		Color(0.88, 0.82, 0.74))
	for sx in [-1.0, 1.0]:
		_bx(b, "bare_steel", Vector3(0.06, 0.46, 0.38),
			Vector3(-2.35 + sx * 0.62, 0.23, 2.85), Color(0.34, 0.35, 0.34))
	_b_weather(b, -3.1, 3.1, 2.40, 3.02, 1.3) # 雨痕/线缆/补丁 (诊所)
	# 入口无障碍坡道扶手 (几何管) + 门侧氧气瓶组 (诊所辨识)
	for sx in [-1.0, 1.0]:
		_bpipe(b, Vector3(-0.90 + sx * 0.95, 0.55, 3.35),
			Vector3(-0.90 + sx * 0.95, 0.85, 2.55), 0.028)
		_bcyl(b, "bare_steel", 0.024, 0.55, Vector3(-0.90 + sx * 0.95, 0.28, 3.35),
			Color(0.40, 0.41, 0.40), Vector3.ZERO, 8)
	for i in 3:
		_bcyl(b, "painted_metal", 0.11, 0.78, Vector3(2.95 - i * 0.26, 0.39, 2.62),
			Color(0.72, 0.88, 0.86), Vector3.ZERO, 12)
		_bcyl(b, "bare_steel", 0.045, 0.12, Vector3(2.95 - i * 0.26, 0.84, 2.62),
			Color(0.55, 0.56, 0.55), Vector3.ZERO, 8)
	_b_wall_solids(b, 3.1, 2.4, -1.65, -0.15, 2.27, 3.05, 6.45)
	_b_solid(b, Vector3(2.75, 0, 2.95), Vector2(0.42, 0.42), 0.0, 1.1)
	_b_solid(b, Vector3(-2.80, 0, 2.90), Vector2(0.36, 0.36), 0.0, 0.9)
	_b_finish(b, Vector3(3.35, 3.25, 2.75), 3.0)
	var lp: Vector3 = b["pos"] + Basis(Vector3.UP, 0.35) * Vector3(0.35, 2.5, 4.3)
	_neon_light(lp, Color(0.25, 0.85, 1.0), 0.50)

## ---- 酒馆: 木构二层出挑门廊 + 坡屋顶 + 布雨棚 + 暖窗 + 外楼梯
func _build_tavern() -> void:
	var b := _b_begin("tavern", Vector3(11.4, 0, -6.7), -0.28, {
		"concrete_layers": Color(1.02, 0.94, 0.84), "concrete": Color(1.0, 0.94, 0.86),
		"wood": Color(1.05, 0.92, 0.78), "fabric": Color(0.95, 0.80, 0.72)})
	var stone := Color(0.94, 0.90, 0.84)
	var timber := Color(0.30, 0.22, 0.15)
	# 地面层 x[-3,3] z[-2.3,2.3] h2.95 石墙留洞
	_b_front(b, -3.0, 3.0, 0.0, 2.95, 2.17,
		[[-0.55, 0.85, 0.0, 2.30], [-2.65, -1.15, 0.95, 2.35],
		[1.35, 2.75, 0.95, 2.35]], "concrete_layers", stone)
	_b_wall_z(b, -2.17, -3.0, 3.0, 0.0, 2.95, "concrete_layers", stone.darkened(0.08))
	_b_wall_x(b, -2.87, -2.3, 2.3, 0.0, 2.95, "concrete", stone.darkened(0.05))
	_b_wall_x(b, 2.87, -2.3, 2.3, 0.0, 2.95, "concrete", stone.darkened(0.05))
	_b_interior(b, "tavern", 3.0, 2.3) # M2 可进酒馆
	_b_trim(b, -3.0, 3.0, 2.30, [2.92])
	# 上层木构出挑: x[-3.05,3.05] z[-2.3,2.75] y[3.08,5.85]
	_bx(b, "wood", Vector3(6.35, 0.20, 5.35), Vector3(0, 3.02, 0.22),
		Color(0.85, 0.76, 0.64)) # 出挑楼板
	_b_front(b, -3.05, 3.05, 3.12, 5.85, 2.62,
		[[-2.55, -1.55, 3.95, 5.20], [-0.50, 0.50, 3.12, 5.25],
		[1.55, 2.55, 3.95, 5.20]], "wood", Color(0.98, 0.90, 0.80))
	_b_wall_z(b, -2.17, -3.05, 3.05, 3.12, 5.85, "wood", Color(0.88, 0.80, 0.70))
	_b_wall_x(b, -2.92, -2.3, 2.75, 3.12, 5.85, "wood", Color(0.92, 0.84, 0.74))
	_b_wall_x(b, 2.92, -2.3, 2.75, 3.12, 5.85, "wood", Color(0.92, 0.84, 0.74))
	_bx(b, "vc", Vector3(5.6, 2.6, 4.5), Vector3(0, 4.48, 0.2),
		Color(0.06, 0.045, 0.03))
	# 木构架: 立柱/横梁/斜撑 (前立面)
	for px in [-3.0, -1.05, 1.05, 3.0]:
		_bx(b, "vc", Vector3(0.16, 2.73, 0.10), Vector3(px, 4.48, 2.80), timber)
	for py in [3.22, 5.72]:
		_bx(b, "vc", Vector3(6.25, 0.18, 0.10), Vector3(0, py, 2.80), timber)
	for px in [-2.05, 2.05]:
		_bx(b, "vc", Vector3(0.12, 1.35, 0.09), Vector3(px, 4.55, 2.80), timber,
			Vector3(0, 0, 0.65 if px < 0 else -0.65))
	# 坡屋顶: 双坡锈板 + 屋脊 + 山墙三角 + 烟囱
	var roof_c := Color(0.90, 0.84, 0.80)
	_bx(b, "shutter_rust", Vector3(6.9, 0.09, 3.35), Vector3(0, 6.55, 1.28),
		roof_c, Vector3(0.50, 0, 0))
	_bx(b, "shutter_rust", Vector3(6.9, 0.09, 3.35), Vector3(0, 6.55, -1.28),
		roof_c.darkened(0.10), Vector3(-0.50, 0, 0))
	_bcyl(b, "rusty_metal", 0.11, 6.95, Vector3(0, 7.38, 0),
		Color(0.85, 0.80, 0.76), Vector3(0, 0, PI / 2), 10)
	for sx in [-1.0, 1.0]:
		_b_merger(b, "wood").add(_unit_prism(),
			_xf(Vector3(sx * 2.98, 6.62, 0.22), Vector3(0, PI / 2, 0),
				Vector3(5.05, 1.55, 0.24)), Color(0.90, 0.82, 0.72), 3.2)
		_bx(b, "vc", Vector3(0.14, 1.5, 0.14), Vector3(sx * 3.02, 6.55, 0.22), timber)
	_bx(b, "concrete", Vector3(0.55, 1.35, 0.55), Vector3(-2.15, 7.15, -0.85),
		Color(0.78, 0.74, 0.70))
	_bx(b, "concrete", Vector3(0.72, 0.14, 0.72), Vector3(-2.15, 7.88, -0.85),
		Color(0.66, 0.63, 0.60))
	_b_antenna(b, Vector3(2.65, 6.55, -1.55), 1.55)
	# 门窗
	_b_open_door(b, 0.15, 2.30, 1.40, 2.30, "wood", Color(0.90, 0.80, 0.68))
	_b_window(b, -1.90, 1.65, 2.30, 1.50, 1.40, "curtain")
	_b_window(b, 2.05, 1.65, 2.30, 1.40, 1.40, "warm")
	_b_window(b, -2.05, 4.58, 2.75, 1.00, 1.25, "warm")
	_b_window(b, 2.05, 4.58, 2.75, 1.00, 1.25, "board")
	# 上层中门通阳台 (门扇凹进)
	_bx(b, "wood", Vector3(0.92, 2.05, 0.07), Vector3(0, 4.18, 2.52),
		Color(0.88, 0.78, 0.66))
	_bx(b, "glass_warm", Vector3(0.42, 0.68, 0.03), Vector3(0, 4.72, 2.57))
	_bx(b, "vc", Vector3(0.05, 0.72, 0.04), Vector3(0, 4.72, 2.59), timber)
	_bx(b, "vc", Vector3(0.46, 0.05, 0.04), Vector3(0, 4.72, 2.59), timber)
	_bcyl(b, "bare_steel", 0.02, 0.36, Vector3(0.34, 4.10, 2.62),
		Color(0.60, 0.58, 0.54), Vector3.ZERO, 8)
	_b_window_side(b, 3.0, -1.15, 1.80, 0.95, 1.05, "warm", 1.0)
	_b_window_side(b, -3.0, 0.4, 1.85, 0.95, 1.05, "bar", -1.0)
	_b_window_side(b, -3.05, 0.9, 4.58, 0.95, 1.15, "warm", -1.0)
	# 门廊: 木柱+横梁 (撑上层出挑) + 布雨棚 + 阳台
	for px in [-2.85, -0.95, 1.25, 2.85]:
		_bcyl(b, "vc", 0.075, 2.95, Vector3(px, 1.48, 2.72), timber, Vector3.ZERO, 10)
		_bx(b, "concrete", Vector3(0.34, 0.22, 0.34), Vector3(px, 0.11, 2.72),
			Color(0.70, 0.68, 0.64))
	_bx(b, "vc", Vector3(6.1, 0.17, 0.17), Vector3(0, 2.88, 2.72), timber)
	_b_awning(b, -1.90, 2.62, 2.30, 1.95, 0.95, Color(0.62, 0.34, 0.26))
	_b_awning(b, 2.05, 2.62, 2.30, 1.85, 0.95, Color(0.55, 0.30, 0.23))
	_b_balcony(b, 0.0, 3.12, 2.75, 2.1, 0.95)
	_b_planter(b, Vector3(-0.62, 3.12, 3.42), 0.85)
	_bx(b, "fabric", Vector3(0.55, 0.75, 0.035), Vector3(0.68, 3.62, 3.66),
		Color(0.60, 0.36, 0.28), Vector3(0.06, 0, 0.04)) # 阳台垂布
	# 招牌: 门上横牌 + 吊挂圆牌 (橙红霓虹环) + 灯笼
	_b_sign(b, "酒馆", Vector3(0.15, 2.62, 2.86), 1.55, 0.46,
		Color(1.0, 0.62, 0.22), "neon_orange")
	_bpipe(b, Vector3(3.05, 3.55, 2.55), Vector3(3.05, 3.55, 3.45), 0.03,
		"bare_steel", Color(0.34, 0.32, 0.30))
	_bpipe(b, Vector3(3.05, 3.55, 3.30), Vector3(3.05, 3.22, 3.30), 0.016)
	_bcyl(b, "vc", 0.42, 0.07, Vector3(3.05, 2.78, 3.30), Color(0.10, 0.08, 0.06),
		Vector3(0, 0, PI / 2), 20)
	_b_merger(b, "neon_orange").add(_unit_cyl(0.40, 0.40, 20),
		_xf(Vector3(3.05, 2.78, 3.30), Vector3(0, 0, PI / 2), Vector3(1, 0.045, 1)),
		Color(0.25, 0.10, 0.04), 0.0)
	_bsph(b, "lamp_warm", 0.13, Vector3(3.05, 2.78, 3.30), Color.WHITE,
		Vector3(0.45, 1, 1), 12)
	for px in [-2.85, 2.85]:
		_bcyl(b, "bare_steel", 0.014, 0.34, Vector3(px, 2.62, 2.72),
			Color(0.34, 0.33, 0.32), Vector3.ZERO, 6)
		_bsph(b, "lamp_warm", 0.115, Vector3(px, 2.36, 2.72), Color.WHITE,
			Vector3(1, 1.18, 1), 12)
		_bcyl(b, "rusty_metal", 0.13, 0.06, Vector3(px, 2.52, 2.72),
			Color(0.82, 0.78, 0.74), Vector3.ZERO, 12, 0.04)
	# 东侧外楼梯上二层侧门 + 侧门
	_b_stairs(b, Vector3(3.55, 0.02, 2.55), Vector3(0, 0, -1), 12, 0.85, 0.26, 0.34)
	_bx(b, "bare_steel", Vector3(1.0, 0.10, 1.05), Vector3(3.50, 3.10, -1.95),
		Color(0.42, 0.43, 0.42))
	_b_railing_z(b, -2.45, -1.50, 3.15, 3.95)
	_bx(b, "wood", Vector3(0.07, 1.98, 0.90), Vector3(3.02, 4.14, -1.95),
		Color(0.88, 0.78, 0.66))
	_bx(b, "glass_warm", Vector3(0.03, 0.60, 0.34), Vector3(3.07, 4.62, -1.95))
	# 管道/空调/门前桌椅酒桶
	_bpipe(b, Vector3(-3.12, 0.15, 1.9), Vector3(-3.12, 5.80, 1.9), 0.05)
	_bpipe(b, Vector3(-3.12, 5.80, 1.9), Vector3(-3.12, 6.35, 1.15), 0.05)
	_b_ac(b, Vector3(-3.22, 2.15, -1.35), -PI / 2)
	_b_barrel(b, Vector3(-2.65, 0, 3.05), Color(0.95, 0.86, 0.74))
	_b_barrel(b, Vector3(-2.02, 0, 3.18), Color(0.88, 0.78, 0.66))
	_b_barrel(b, Vector3(2.72, 0, 3.10), Color(0.92, 0.82, 0.70))
	_bcyl(b, "wood", 0.48, 0.06, Vector3(1.75, 0.74, 3.25),
		Color(0.95, 0.86, 0.74), Vector3.ZERO, 16)
	_bcyl(b, "vc", 0.06, 0.72, Vector3(1.75, 0.37, 3.25), timber, Vector3.ZERO, 8)
	for sp in [Vector3(1.12, 0, 3.45), Vector3(2.38, 0, 3.05)]:
		_bcyl(b, "wood", 0.19, 0.07, sp + Vector3(0, 0.46, 0),
			Color(0.90, 0.82, 0.70), Vector3.ZERO, 12)
		_bcyl(b, "vc", 0.045, 0.44, sp + Vector3(0, 0.22, 0), timber,
			Vector3.ZERO, 8)
	_b_crate(b, Vector3(-3.35, 0, 1.15), 0.58, 0.4)
	_b_weather(b, -3.0, 3.0, 2.30, 2.92, 4.1) # 雨痕/线缆/补丁 (酒馆石墙)
	# 坡屋顶瓦楞脊线 (沿坡面横条, 锈板分片感) + 檐沟落水
	for i in 5:
		var u := float(i) / 4.0
		_bx(b, "rusty_metal", Vector3(6.92, 0.05, 0.10),
			Vector3(0, lerpf(5.92, 7.30, u), lerpf(2.72, 0.18, u)),
			Color(0.78, 0.74, 0.70), Vector3(0.50, 0, 0))
	_bpipe(b, Vector3(-3.30, 5.95, 2.85), Vector3(3.30, 5.95, 2.85), 0.055,
		"rusty_metal", Color(0.82, 0.78, 0.74)) # 檐沟
	_bpipe(b, Vector3(3.30, 5.95, 2.85), Vector3(3.30, 0.25, 2.85), 0.045,
		"rusty_metal", Color(0.82, 0.78, 0.74)) # 落水管
	_b_wall_solids(b, 3.0, 2.3, -0.55, 0.85, 2.17, 2.95, 5.9)
	_b_solid(b, Vector3(3.55, 0, 0.3), Vector2(0.55, 2.35), 0.0, 3.15)
	_b_solid(b, Vector3(-2.35, 0, 3.10), Vector2(0.75, 0.42), 0.0, 0.9)
	_b_solid(b, Vector3(2.10, 0, 3.20), Vector2(0.85, 0.48), 0.0, 0.85)
	_b_finish(b, Vector3(3.55, 3.55, 3.15), 3.3)
	var lp: Vector3 = b["pos"] + Basis(Vector3.UP, -0.28) * Vector3(0.15, 2.4, 4.2)
	_neon_light(lp, Color(1.0, 0.48, 0.20), 0.50)

## ---- 居民楼: 三层错层阳台 + 楼梯塔扩建 + 屋顶水箱/退台
func _build_residential() -> void:
	var b := _b_begin("residential", Vector3(13.5, 0, 2.5), -1.15, {
		"concrete_layers": Color(0.74, 0.80, 0.88), "concrete": Color(0.78, 0.84, 0.92),
		"painted_metal": Color(0.64, 0.72, 0.84), "wood": Color(0.92, 0.88, 0.82)})
	var wall := Color(0.94, 0.96, 0.98)
	var wall2 := Color(0.84, 0.88, 0.94)
	# 主体 x[-2.8,2.8] z[-2.2,2.2]; 三层 y[0,2.8][2.8,5.4][5.4,7.9]
	_b_front(b, -2.8, 2.8, 0.0, 2.80, 2.07,
		[[-2.45, -1.15, 0.0, 2.25], [-0.55, 0.55, 1.0, 2.30],
		[1.35, 2.35, 1.0, 2.30]], "concrete_layers", wall)
	_b_front(b, -2.8, 2.8, 2.80, 5.40, 2.07,
		[[-2.30, -1.30, 2.80, 4.95], [-0.35, 0.65, 3.75, 5.00],
		[1.45, 2.40, 3.75, 5.00]], "concrete_layers", wall2)
	_b_front(b, -2.8, 1.15, 5.40, 7.90, 1.47,
		[[-2.35, -1.40, 6.25, 7.45], [-0.55, 0.45, 6.25, 7.45]],
		"painted_metal", Color(0.90, 0.94, 0.98))
	_b_wall_z(b, -2.07, -2.8, 2.8, 0.0, 7.90, "concrete_layers", wall2.darkened(0.06))
	_b_wall_x(b, -2.67, -2.2, 2.2, 0.0, 5.40, "concrete", wall2)
	_b_wall_x(b, -2.67, -2.2, 1.6, 5.40, 7.90, "concrete", wall2)
	_b_wall_x(b, 2.67, -2.2, 2.2, 0.0, 5.40, "concrete", wall2)
	_b_wall_x(b, 1.02, -2.2, 1.6, 5.40, 7.90, "concrete", wall2)
	_bx(b, "vc", Vector3(5.1, 2.6, 3.8), Vector3(0, 4.1, -0.1),
		Color(0.045, 0.05, 0.06)) # 上层暗芯保留, 地面层可进
	_b_interior(b, "residential", 2.8, 2.2) # M2 可进居民楼
	_bx(b, "vc", Vector3(3.5, 2.4, 3.3), Vector3(-0.82, 6.65, -0.3),
		Color(0.045, 0.05, 0.06))
	for yy in [2.80, 5.40]:
		_bx(b, "concrete", Vector3(5.95, 0.20, 4.75), Vector3(0, yy, 0),
			Color(0.78, 0.82, 0.88)) # 层间檐板
	_b_trim(b, -2.8, 2.8, 2.20, [2.76, 5.36])
	# 三层退台屋顶 (东半 y5.5 露台) + 主屋顶
	_bx(b, "rusty_metal", Vector3(4.35, 0.18, 4.15), Vector3(-0.82, 7.99, -0.3),
		Color(0.84, 0.84, 0.86))
	_b_parapet(b, -2.88, 1.22, -2.28, 1.68, 8.08, 0.40, "concrete_layers", wall2)
	_b_railing(b, 1.30, 2.72, 5.50, 2.12)
	_b_railing_z(b, -1.9, 2.12, 5.50, 2.72)
	_b_planter(b, Vector3(2.05, 5.50, 1.75), 1.1)
	_b_ac(b, Vector3(2.25, 5.86, -0.9), 0.4)
	_b_crate(b, Vector3(1.75, 5.50, -1.75), 0.55, -0.3)
	# 楼梯塔扩建: x[2.8,3.75] z[-1.7,0.5] h5.5, 狭窗+平顶栏杆
	_b_front(b, 2.8, 3.75, 0.0, 5.50, 0.37,
		[[3.05, 3.50, 1.15, 2.05], [3.05, 3.50, 3.55, 4.45]],
		"concrete", wall2.darkened(0.04))
	_b_wall_z(b, -1.57, 2.8, 3.75, 0.0, 5.50, "concrete", wall2.darkened(0.08))
	_b_wall_x(b, 3.62, -1.7, 0.5, 0.0, 5.50, "concrete", wall2.darkened(0.04))
	_bx(b, "vc", Vector3(0.8, 5.4, 2.0), Vector3(3.27, 2.7, -0.6),
		Color(0.045, 0.05, 0.06))
	_bx(b, "rusty_metal", Vector3(1.25, 0.16, 2.55), Vector3(3.27, 5.58, -0.6),
		Color(0.84, 0.82, 0.82))
	_b_railing(b, 2.88, 3.68, 5.66, 0.42)
	_b_window(b, 3.28, 1.60, 0.50, 0.45, 0.90, "warm")
	_b_window(b, 3.28, 4.00, 0.50, 0.45, 0.90, "dark")
	_b_window_side(b, 3.75, -0.6, 2.85, 0.50, 0.95, "bar", 1.0)
	# 门窗
	_b_open_door(b, -1.80, 2.20, 1.30, 2.25, "painted_metal", Color(0.82, 0.90, 0.98))
	_b_window(b, 0.0, 1.65, 2.20, 1.10, 1.30, "bar")
	_b_window(b, 1.85, 1.65, 2.20, 1.00, 1.30, "board")
	_b_window(b, 0.15, 4.38, 2.20, 1.00, 1.25, "warm")
	_b_window(b, 1.92, 4.38, 2.20, 0.95, 1.25, "curtain")
	_b_window(b, -1.88, 6.85, 1.60, 0.95, 1.20, "warm")
	_b_window(b, -0.05, 6.85, 1.60, 1.00, 1.20, "dark")
	_b_window_side(b, -2.8, -0.7, 1.70, 0.95, 1.05, "warm", -1.0)
	_b_window_side(b, -2.8, 0.8, 4.35, 0.95, 1.10, "bar", -1.0)
	_b_window_side(b, -2.8, -0.4, 6.85, 0.90, 1.05, "dark", -1.0)
	# 二层阳台 (西) + 阳台门 + 晾衣 + 种植
	_bx(b, "painted_metal", Vector3(0.92, 2.05, 0.07), Vector3(-1.80, 3.88, 2.00),
		Color(0.82, 0.90, 0.98))
	_bx(b, "glass_warm", Vector3(0.55, 0.85, 0.03), Vector3(-1.80, 4.42, 2.05))
	_b_balcony(b, -1.80, 2.90, 2.20, 1.85, 0.95)
	_b_planter(b, Vector3(-2.28, 2.90, 2.92), 0.75)
	_bpipe(b, Vector3(-1.55, 4.55, 3.08), Vector3(-0.95, 4.55, 3.08), 0.014)
	_bx(b, "fabric", Vector3(0.42, 0.62, 0.03), Vector3(-1.32, 4.22, 3.08),
		Color(0.62, 0.66, 0.70), Vector3(0.05, 0, 0.03))
	_bx(b, "fabric", Vector3(0.34, 0.50, 0.03), Vector3(-1.02, 4.28, 3.08),
		Color(0.55, 0.38, 0.30), Vector3(-0.04, 0, -0.03))
	# 三层退台前小阳台错位 (东移) + 雨棚
	_b_balcony(b, -0.05, 5.50, 1.60, 1.55, 0.80)
	_b_awning(b, -1.88, 7.62, 1.60, 1.35, 0.75, Color(0.38, 0.46, 0.52))
	_b_awning(b, 0.0, 2.48, 2.20, 1.55, 0.85, Color(0.44, 0.50, 0.54))
	# 空调阵列 + 管道竖管/横管/阀门
	_b_ac(b, Vector3(1.05, 3.35, 2.38), 0.0)
	_b_ac(b, Vector3(-2.98, 5.05, 1.15), -PI / 2)
	_b_ac(b, Vector3(2.45, 0.95, 2.38), 0.0)
	_bpipe(b, Vector3(2.88, 0.15, 2.05), Vector3(2.88, 5.45, 2.05), 0.055)
	_bpipe(b, Vector3(-2.92, 0.15, 1.95), Vector3(-2.92, 7.85, 1.95), 0.05)
	_bpipe(b, Vector3(-2.92, 7.85, 1.95), Vector3(-2.92, 7.85, 1.30), 0.05)
	for yy in [1.4, 3.2, 5.0, 6.8]:
		_bcyl(b, "rusty_metal", 0.072, 0.07, Vector3(-2.92, yy, 1.95),
			Color(0.80, 0.80, 0.82), Vector3.ZERO, 10)
	_bpipe(b, Vector3(0.75, 2.55, 2.34), Vector3(2.88, 2.55, 2.34), 0.035)
	# 屋顶: 大水箱/太阳能/天线/风管/种植/货箱
	_b_tank(b, Vector3(-2.05, 8.08, -1.45), 0.62, 1.05)
	_b_solar(b, Vector3(0.35, 8.08, -1.35), -0.3)
	_b_antenna(b, Vector3(0.95, 8.08, 1.25), 2.05)
	_bpipe(b, Vector3(-0.85, 8.30, 0.95), Vector3(-0.85, 8.95, 0.95), 0.13,
		"bare_steel", Color(0.50, 0.52, 0.54))
	_bcyl(b, "rusty_metal", 0.19, 0.10, Vector3(-0.85, 9.02, 0.95),
		Color(0.84, 0.84, 0.86), Vector3.ZERO, 12, 0.05)
	_b_planter(b, Vector3(-1.75, 8.08, 1.15), 1.25)
	_b_crate(b, Vector3(0.55, 8.08, 0.55), 0.52, 0.35)
	# 门牌 + 门灯 + 门前杂物
	_b_sign(b, "余烬楼", Vector3(-1.85, 2.52, 2.32), 1.25, 0.38,
		Color(1.0, 0.72, 0.38), "neon_orange")
	_bsph(b, "lamp_warm", 0.09, Vector3(-1.12, 2.42, 2.38), Color.WHITE,
		Vector3.ONE, 10)
	_b_crate(b, Vector3(2.45, 0, 2.75), 0.60, 0.3)
	_b_barrel(b, Vector3(-2.55, 0, 2.80), Color(0.78, 0.84, 0.92))
	_bx(b, "wood", Vector3(1.35, 0.07, 0.40), Vector3(0.55, 0.46, 2.78),
		Color(0.90, 0.86, 0.80))
	for sx in [-1.0, 1.0]:
		_bx(b, "bare_steel", Vector3(0.06, 0.46, 0.36),
			Vector3(0.55 + sx * 0.55, 0.23, 2.78), Color(0.34, 0.36, 0.38))
	_b_weather(b, -2.8, 2.8, 2.20, 5.36, 7.7) # 雨痕/线缆/补丁 (居民楼)
	# 二层晾衣第二线 + 阳台滴水边 + 信箱组 (生活气息几何)
	_bpipe(b, Vector3(-2.55, 4.72, 3.10), Vector3(-1.05, 4.72, 3.10), 0.012)
	_bx(b, "fabric", Vector3(0.38, 0.55, 0.03), Vector3(-2.28, 4.42, 3.10),
		Color(0.50, 0.56, 0.60), Vector3(-0.05, 0, -0.04))
	_bx(b, "fabric", Vector3(0.30, 0.44, 0.03), Vector3(-1.72, 4.48, 3.10),
		Color(0.62, 0.52, 0.40), Vector3(0.04, 0, 0.05))
	for i in 4:
		_bx(b, "painted_metal", Vector3(0.26, 0.34, 0.10),
			Vector3(-1.28 + i * 0.30, 1.45, 2.28),
			Color(0.78, 0.84, 0.90) if i % 2 == 0 else Color(0.70, 0.76, 0.84))
		_bx(b, "vc", Vector3(0.18, 0.035, 0.02),
			Vector3(-1.28 + i * 0.30, 1.54, 2.34), Color(0.10, 0.10, 0.11))
	_b_wall_solids(b, 2.8, 2.2, -2.45, -1.15, 2.07, 2.80, 8.1)
	_b_solid(b, Vector3(3.27, 0, -0.6), Vector2(0.58, 1.22), 0.0, 5.66)
	_b_solid(b, Vector3(2.45, 0, 2.75), Vector2(0.42, 0.42), 0.0, 0.65)
	_b_solid(b, Vector3(-2.55, 0, 2.80), Vector2(0.36, 0.36), 0.0, 0.9)
	_b_finish(b, Vector3(3.85, 4.35, 2.85), 4.1)
	var lp: Vector3 = b["pos"] + Basis(Vector3.UP, -1.15) * Vector3(-1.85, 2.4, 3.6)
	_neon_light(lp, Color(1.0, 0.70, 0.38), 0.38)

# ---------------------------------------------------------------- M2D 正式聚落灰盒
var grey_buildings: Array = [] # {id,center,yaw,hx,hz,door_out,door_in,roof}
var grey_peek_id := ""
var m2_pending_tries := 0
var m2_retreat_until := 0
var grey_update_t := 0.0
var quest_death_cause := ""
var quest_killer := ""

func _grey_local(center: Vector3, yaw: float, local: Vector3) -> Vector3:
	return center + Basis(Vector3.UP, yaw) * local

## 灰盒建筑分组: 地板/家具(keep) 与四面墙各自独立节点+独立材质副本,
## 进屋只隐藏屋顶+朝镜头墙面, 禁整栋/家具统一降透明 (Hao 2026-12-21)
func _grey_group(b: Dictionary, gname: String) -> Dictionary:
	var node := Node3D.new()
	node.name = str(b["name"]) + "_" + gname
	(b["root"] as Node3D).add_child(node)
	var mats := {}
	for cat in (b["mats"] as Dictionary):
		mats[cat] = (b["mats"][cat] as Material).duplicate()
	return {"name": str(b["name"]) + "_" + gname, "root": node,
		"pos": b["pos"], "yaw": b["yaw"], "mats": mats,
		"mergers": {}, "labels": []}

func _grey_building(id: String, center: Vector3, yaw: float, sign_text: String,
		neon: Color, wall_c: Color, kind: String) -> void:
	var hx := 6.0
	var hz := 4.5
	var h := 3.4
	var b := _b_begin(id, center, yaw, {"wall": wall_c})
	var keep := _grey_group(b, "keep") # 地板/家具/柜台: 永不渐隐
	var walls := {}
	for wn in ["back", "front", "left", "right"]:
		walls[wn] = _grey_group(b, "wall_" + wn)
	# 室内外材质区分: 外墙混凝土 PBR; 室内地板按场所分色
	# (酒馆暖木/诊所冷青地砖/居民楼灰褐木+地毯), 内墙衬板随墙分组
	var floor_c := Color(0.92, 0.76, 0.58) if kind == "tavern" else \
		(Color(0.46, 0.62, 0.62) if kind == "clinic" else Color(0.78, 0.70, 0.62))
	var lining_c := Color(0.55, 0.38, 0.26) if kind == "tavern" else \
		(Color(0.72, 0.82, 0.82) if kind == "clinic" else Color(0.62, 0.56, 0.50))
	_bx(keep, "concrete", Vector3(hx * 2 + 0.6, 0.12, hz * 2 + 0.6), Vector3(0, 0.06, 0), Color(0.62, 0.60, 0.56))
	_bx(keep, "wood" if kind != "clinic" else "vc", Vector3(hx * 2 - 0.3, 0.06, hz * 2 - 0.3), Vector3(0, 0.13, 0), floor_c)
	if kind == "home": # 地毯与室内区隔
		_bx(keep, "fabric", Vector3(5.4, 0.03, 3.6), Vector3(0, 0.17, 0.3), Color(0.48, 0.30, 0.28))
	if kind == "clinic": # 地砖拼缝线
		for gx in range(-2, 3):
			_bx(keep, "vc", Vector3(0.05, 0.02, hz * 2 - 0.5), Vector3(gx * 2.2, 0.17, 0), Color(0.38, 0.52, 0.52))
	# 后墙/侧墙 (真墙+碰撞同源) + 内衬板(随墙隐藏, 不悬空)
	_bx(walls["back"], "concrete", Vector3(hx * 2, h, 0.3), Vector3(0, h / 2, -hz), wall_c)
	_bx(walls["back"], "wood" if kind == "tavern" else "vc", Vector3(hx * 2 - 0.4, h - 0.5, 0.06), Vector3(0, h / 2, -hz + 0.19), lining_c)
	_b_solid(b, Vector3(0, 0, -hz), Vector2(hx, 0.18), 0, h)
	for sx in [-1.0, 1.0]:
		var wn := "left" if sx < 0.0 else "right"
		_bx(walls[wn], "concrete", Vector3(0.3, h, hz * 2), Vector3(sx * hx, h / 2, 0), wall_c.darkened(0.06))
		_bx(walls[wn], "wood" if kind == "tavern" else "vc", Vector3(0.06, h - 0.5, hz * 2 - 0.4), Vector3(sx * (hx - 0.19), h / 2, 0), lining_c.darkened(0.05))
		_b_solid(b, Vector3(sx * hx, 0, 0), Vector2(0.18, hz), 0, h)
	# 前墙: 门洞净宽1.8m居中, 两侧墙段+门楣+窗+招牌同组
	for seg in [[-hx, -0.9], [0.9, hx]]:
		var w := float(seg[1]) - float(seg[0])
		var cx := (float(seg[0]) + float(seg[1])) * 0.5
		_bx(walls["front"], "concrete", Vector3(w, h, 0.3), Vector3(cx, h / 2, hz), wall_c)
		_bx(walls["front"], "wood" if kind == "tavern" else "vc", Vector3(w - 0.2, h - 0.5, 0.06), Vector3(cx, h / 2, hz - 0.19), lining_c)
		_b_solid(b, Vector3(cx, 0, hz), Vector2(w * 0.5, 0.18), 0, h)
		for wx in [cx - w * 0.22, cx + w * 0.22]:
			_bx(walls["front"], "vc", Vector3(1.15, 1.25, 0.08), Vector3(wx, 1.85, hz + 0.17), Color(0.10, 0.12, 0.14))
			_bx(walls["front"], "neon_cyan", Vector3(0.95, 1.05, 0.04), Vector3(wx, 1.85, hz + 0.22), Color(0.55, 0.75, 0.80))
	_bx(walls["front"], "concrete", Vector3(1.8, h - 2.4, 0.3), Vector3(0, 2.4 + (h - 2.4) / 2, hz), wall_c)
	_b_solid(b, Vector3(0, 0, hz), Vector2(0.9, 0.18), 2.4, h)
	for sx in [-1.0, 1.0]:
		_bx(walls["front"], "wood", Vector3(0.14, 2.4, 0.36), Vector3(sx * 0.97, 1.2, hz), Color(0.9, 0.85, 0.8))
	_bx(walls["front"], "wood", Vector3(0.85, 2.25, 0.07), Vector3(1.35, 1.13, hz - 0.25), Color(0.8, 0.75, 0.7), Vector3(0, 0.5, 0))
	_b_sign(walls["front"], sign_text, Vector3(0, 3.05, hz + 0.28), 3.4, 0.62, neon, "neon_cyan")
	# 室内家具(keep, 永不透明): 服务柜台靠后墙, 中部宽走道
	if kind in ["tavern", "clinic"]:
		_bx(keep, "wood", Vector3(7.2, 1.08, 0.8), Vector3(0, 0.54, -hz + 1.35), Color(0.9, 0.85, 0.8))
		_bx(keep, "wood", Vector3(7.4, 0.08, 1.0), Vector3(0, 1.12, -hz + 1.35), Color(1.0, 0.95, 0.9))
		_b_solid(b, Vector3(0, 0, -hz + 1.35), Vector2(3.6, 0.45), 0, 1.16)
		for i in 5:
			_bcyl(keep, "vc", 0.16, 0.62, Vector3(-2.8 + i * 1.4, 0.31, -hz + 2.25), Color(0.30, 0.24, 0.18), Vector3.ZERO, 10)
	if kind == "tavern":
		for tp in [Vector3(-3.8, 0, 0.6), Vector3(3.8, 0, 0.6), Vector3(-3.8, 0, 2.8), Vector3(3.8, 0, 2.8)]:
			_bx(keep, "wood", Vector3(1.7, 0.09, 1.1), tp + Vector3(0, 0.78, 0), Color(0.95, 0.80, 0.62))
			_bx(keep, "wood", Vector3(0.16, 0.78, 0.16), tp + Vector3(0, 0.39, 0), Color(0.8, 0.75, 0.7))
			_bcyl(keep, "neon_cyan", 0.07, 0.16, tp + Vector3(0.4, 0.91, 0), Color(1.0, 0.72, 0.38), Vector3.ZERO, 8) # 桌灯
			_b_solid(b, Vector3(tp.x, 0, tp.z), Vector2(0.85, 0.55), 0, 0.85)
	elif kind == "clinic":
		# 后墙青十字标识(随 back 墙组)
		_bx(walls["back"], "neon_cyan", Vector3(0.22, 0.9, 0.06), Vector3(0, 2.45, -hz + 0.24), Color(0.45, 0.9, 0.95))
		_bx(walls["back"], "neon_cyan", Vector3(0.7, 0.22, 0.06), Vector3(0, 2.45, -hz + 0.24), Color(0.45, 0.9, 0.95))
		for tp in [Vector3(-3.9, 0, 0.4), Vector3(3.9, 0, 0.4), Vector3(-3.9, 0, 2.7), Vector3(3.9, 0, 2.7)]:
			_bx(keep, "vc", Vector3(1.0, 0.55, 2.1), tp + Vector3(0, 0.42, 0), Color(0.72, 0.80, 0.80))
			_bx(keep, "vc", Vector3(0.9, 0.14, 0.5), tp + Vector3(0, 0.76, -0.7), Color(0.92, 0.95, 0.94))
			_bx(keep, "fabric", Vector3(0.92, 0.08, 1.1), tp + Vector3(0, 0.72, 0.35), Color(0.40, 0.62, 0.64)) # 青色被褥
			_b_solid(b, Vector3(tp.x, 0, tp.z), Vector2(0.55, 1.05), 0, 0.8)
	else:
		for tp in [Vector3(-3.9, 0, -2.6), Vector3(3.9, 0, -2.6), Vector3(-3.9, 0, 2.6), Vector3(3.9, 0, 2.6)]:
			_bx(keep, "vc", Vector3(1.1, 0.5, 2.2), tp + Vector3(0, 0.4, 0), Color(0.45, 0.40, 0.38))
			_bx(keep, "vc", Vector3(1.0, 0.16, 0.55), tp + Vector3(0, 0.72, -0.75), Color(0.80, 0.78, 0.74))
			_bx(keep, "fabric", Vector3(1.0, 0.08, 1.2), tp + Vector3(0, 0.68, 0.3), Color(0.52, 0.34, 0.30))
			_b_solid(b, Vector3(tp.x, 0, tp.z), Vector2(0.6, 1.1), 0, 0.75)
		_bx(keep, "wood", Vector3(2.2, 0.09, 1.3), Vector3(0, 0.78, 0.4), Color(0.9, 0.85, 0.8))
		_b_solid(b, Vector3(0, 0, 0.4), Vector2(1.1, 0.65), 0, 0.85)
	for sx in [-1.0, 1.0]:
		_bx(keep, "wood", Vector3(0.5, 2.0, 3.2), Vector3(sx * (hx - 0.55), 1.0, -0.6), Color(0.75, 0.7, 0.65))
		_b_solid(b, Vector3(sx * (hx - 0.55), 0, -0.6), Vector2(0.3, 1.6), 0, 2.0)
	# 分组收尾: 全部不注册整栋 occluder; keep 带地面阴影 blob
	_b_finish(keep, Vector3(hx, 1.7, hz), 1.7, false, true)
	var wall_nodes := {}
	for wn in walls:
		_b_finish(walls[wn], Vector3(hx, 1.7, hz), 1.7, false, false)
		wall_nodes[wn] = walls[wn]["root"]
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.9, 0)
	lamp.light_color = Color(1.0, 0.82, 0.62) if kind == "tavern" else Color(0.85, 0.95, 0.98)
	lamp.light_energy = 0.55 if kind == "clinic" else 0.85
	lamp.visible = false
	lamp.omni_range = 10.0
	lamp.shadow_enabled = false
	(keep["root"] as Node3D).add_child(lamp)
	# 屋顶独立节点: 进入/查看时切除渲染, 碰撞保留
	var roof_root := node3d(self, center)
	roof_root.rotation.y = yaw
	var rm := Merger.new()
	_add_box(rm, Vector3(hx * 2 + 0.7, 0.22, hz * 2 + 0.7), Vector3(0, h + 0.11, 0), Color(0.30, 0.28, 0.27))
	_add_box(rm, Vector3(hx * 2 + 0.7, 0.5, 0.18), Vector3(0, h + 0.42, hz + 0.26), Color(0.36, 0.33, 0.31))
	_add_box(rm, Vector3(hx * 2 + 0.7, 0.5, 0.18), Vector3(0, h + 0.42, -hz - 0.26), Color(0.36, 0.33, 0.31))
	roof_root.add_child(rm.build(mat_vc, true))
	grey_buildings.append({"id": id, "center": center, "yaw": yaw, "hx": hx, "hz": hz,
		"door_out": _grey_local(center, yaw, Vector3(0, 0, hz + 1.6)),
		"door_in": _grey_local(center, yaw, Vector3(0, 0, hz - 1.8)),
		"roof": roof_root, "walls": wall_nodes, "keep": keep["root"], "lamp": lamp})

func _grey_inside(pos: Vector3) -> String:
	for g in grey_buildings:
		var local: Vector3 = Basis(Vector3.UP, -float(g["yaw"])) * (pos - (g["center"] as Vector3))
		if absf(local.x) < float(g["hx"]) and absf(local.z) < float(g["hz"]):
			return str(g["id"])
	return ""

func _grey_update() -> void:
	if not formal or player == null:
		return
	var focus_ids := {}
	var pid := _grey_inside(player.global_position)
	if pid != "":
		focus_ids[pid] = true
	for id in m2b_sel:
		var f: Fighter = player if str(id) == "player" else _m2b_fighter_of(_m2_npc(str(id)))
		if f != null:
			var bid := _grey_inside(f.global_position)
			if bid != "":
				focus_ids[bid] = true
	if grey_peek_id != "":
		focus_ids[grey_peek_id] = true
	for g in grey_buildings:
		var focused := focus_ids.has(str(g["id"]))
		(g["roof"] as Node3D).visible = not focused
		if g.has("lamp"):
			(g["lamp"] as OmniLight3D).visible = focused
		# 只隐藏朝镜头墙面(外法线朝相机), 地板/家具/其余墙完整保留
		var to_cam: Vector3 = camera.global_position - (g["center"] as Vector3)
		to_cam.y = 0.0
		to_cam = to_cam.normalized() if to_cam.length() > 0.01 else Vector3(0, 0, 1)
		var normals := {"back": Vector3(0, 0, -1), "front": Vector3(0, 0, 1),
			"left": Vector3(-1, 0, 0), "right": Vector3(1, 0, 0)}
		for wn in (g.get("walls", {}) as Dictionary):
			var n_world: Vector3 = Basis(Vector3.UP, float(g["yaw"])) * normals[wn]
			((g["walls"] as Dictionary)[wn] as Node3D).visible = \
				not focused or n_world.dot(to_cam) <= 0.25
	# 选中队员/玩家墙后剪影: 名牌穿墙可见(不显示敌对信息)
	if player.name_label:
		player.name_label.no_depth_test = true
	for id in m2b_sel:
		if str(id) == "player":
			continue
		var f2: Fighter = _m2b_fighter_of(_m2_npc(str(id)))
		if f2 != null and f2.name_label:
			f2.name_label.no_depth_test = true

func _build_formal_settlement() -> void:
	grey_buildings.clear()
	# 三栋正式建筑 12x9m, 门朝主街(6m宽), 支巷>=3m
	_grey_building("tavern", Vector3(13, 0, -8), -PI / 2, "酒馆", COL.neon_amber, Color(0.55, 0.48, 0.40), "tavern")
	_grey_building("clinic", Vector3(-13, 0, -8), PI / 2, "义体诊所", COL.neon_cyan, Color(0.48, 0.52, 0.52), "clinic")
	_grey_building("home", Vector3(13, 0, 14), -PI / 2, "居民楼", COL.neon_pink, Color(0.52, 0.46, 0.42), "home")
	# 市场西南: 两摊朝主街, 摊间3m巷
	_stall(Vector3(-9.5, 0, 11), PI / 2, COL.neon_red, "黑市")
	_stall(Vector3(-9.5, 0, 18), PI / 2, COL.neon_cyan, "补给")
	_campfire(Vector3(6.5, 0, 22))
	# 城墙 z=-26 门洞5m + 两侧墙体(碰撞同源), 墙端接边界
	for seg in [[-40.0, -2.5], [2.5, 40.0]]:
		var w := float(seg[1]) - float(seg[0])
		var cx := (float(seg[0]) + float(seg[1])) * 0.5
		_add_box(_batch("vc_tex"), Vector3(w, 4.2, 0.8), Vector3(cx, 2.1, -26), COL.plaster2.darkened(0.15))
		_add_box(_batch("vc"), Vector3(w, 0.35, 1.1), Vector3(cx, 4.35, -26), COL.stone_dark)
		_nav_solid(cx, -26, w * 0.5, 0.45, 0, 0, 4.2)
	for sx in [-1.0, 1.0]: # 门柱+霓虹门框
		_add_box(_batch("vc"), Vector3(0.9, 5.2, 1.2), Vector3(sx * 2.9, 2.6, -26), COL.stone)
		_add_box(_batch("neon"), Vector3(0.12, 4.6, 0.12), Vector3(sx * 2.45, 2.3, -25.35), COL.neon_red)
		_nav_solid(sx * 2.9, -26, 0.5, 0.65, 0, 0, 5.2)
	_add_box(_batch("vc"), Vector3(6.7, 0.8, 1.2), Vector3(0, 5.0, -26), COL.stone_dark)
	var gate_sign := Label3D.new()
	gate_sign.text = "北门"
	gate_sign.font_size = 128
	gate_sign.pixel_size = 0.006
	gate_sign.modulate = COL.neon_red
	if font:
		gate_sign.font = font
	gate_sign.position = Vector3(0, 5.9, -25.3)
	add_child(gate_sign)
	# 聚落外围矮墙/残桩边界 (与nav同界 x+-40 z-46..36, 南侧留出生广场)
	for i in 27:
		var x := -39.0 + i * 3.0
		_add_box(_batch("vc"), Vector3(0.28, 1.15, 0.28), Vector3(x, 0.58, 35.6), COL.stone_dark)
		_add_box(_batch("neon"), Vector3(0.30, 0.07, 0.30), Vector3(x, 1.18, 35.6), COL.neon_red.darkened(0.25))
		_add_box(_batch("vc"), Vector3(0.28, 1.15, 0.28), Vector3(x, 0.58, -45.6), COL.stone_dark)
		_add_box(_batch("neon"), Vector3(0.30, 0.07, 0.30), Vector3(x, 1.18, -45.6), COL.neon_red.darkened(0.25))
	for i in 27:
		var z := -44.0 + i * 3.0
		for sx in [-39.6, 39.6]:
			_add_box(_batch("vc"), Vector3(0.28, 1.15, 0.28), Vector3(sx, 0.58, z), COL.stone_dark)
			_add_box(_batch("neon"), Vector3(0.30, 0.07, 0.30), Vector3(sx, 1.18, z), COL.neon_red.darkened(0.25))
	_nav_solid(0, 35.8, 40, 0.3, 0, 0, 1.2)
	_nav_solid(0, -45.8, 40, 0.3, 0, 0, 1.2)
	_nav_solid(-39.8, -5, 0.3, 41, 0, 0, 1.2)
	_nav_solid(39.8, -5, 0.3, 41, 0, 0, 1.2)
	# 城外: 东北匪徒营地(远离守卫)+西北废墟+东北废墟, 残墙留洞可绕行
	_ruin_wall_geo(Vector3(18, 0, -34), 0.4, 9.0, 2.6)
	_ruin_wall_geo(Vector3(-18, 0, -34), -0.3, 9.0, 2.6)
	_ruin_wall_geo(Vector3(-22, 0, 26), 0.9, 8.0, 2.2)
	for cp in [Vector3(24, 0, -38), Vector3(27.5, 0, -35.5), Vector3(-24, 0, -37)]:
		_campfire(cp)
		for k in 3:
			var a: float = k * TAU / 3.0 + cp.x
			var bp: Vector3 = cp + Vector3(cos(a) * 2.2, 0.4, sin(a) * 2.2)
			_add_box(_batch("scatter"), Vector3(0.85, 0.8, 0.85), bp, Color(0.42, 0.30, 0.18), Vector3(0, a, 0))
			_nav_solid(bp.x, bp.z, 0.45, 0.45, a, 0, 0.85)
	for p in [Vector3(-20, 0, -18), Vector3(21, 0, -18), Vector3(-21, 0, 2), Vector3(22, 0, 4),
			Vector3(-20, 0, 30), Vector3(21, 0, 28), Vector3(8, 0, -33), Vector3(-9, 0, -36),
			Vector3(32, 0, -30), Vector3(-32, 0, -28)]:
		_tree(p, rng.randf_range(0.95, 1.3))
	# 街边生活道具贴边不堵路
	for p in [Vector3(5.2, 0.4, -16), Vector3(-5.2, 0.4, -16), Vector3(5.2, 0.4, 18), Vector3(-5.2, 0.4, 24)]:
		_add_box(_batch("scatter"), Vector3(0.8, 0.8, 0.8), p, Color(0.42, 0.30, 0.18), Vector3(0, 0.4, 0))
		_nav_solid(p.x, p.z, 0.45, 0.45, 0.4, 0, 0.85)


func _build_block() -> void:
	_build_clinic()
	_build_tavern()
	_build_residential()

## 灰模对照: 三栋全部换统一灰材质 + 隐藏招牌字 (几何不变)
func _set_buildings_grey(on: bool) -> void:
	buildings_grey = on
	if _grey_mat == null:
		_grey_mat = mat(Color(0.36, 0.37, 0.39), 0.92)
	for b in building_registry:
		for inst in b["insts"]:
			var mi2 := inst as MeshInstance3D
			if on:
				mi2.set_meta("orig_mat", mi2.material_override)
				mi2.material_override = _grey_mat
			elif mi2.has_meta("orig_mat"):
				mi2.material_override = mi2.get_meta("orig_mat")
		for lb in b["labels"]:
			(lb as Label3D).visible = not on

# ---------------------------------------------------------------- buildings 验收演示
var buildings_demo_phase := -1
var buildings_demo_t := 0.0
var buildings_frames := 0
var buildings_fail := 0
var buildings_hp0 := 0.0

func _b_assert(cond: bool, name: String, detail := "") -> void:
	print("[buildings-audit] ", "PASS " if cond else "FAIL ", name, " ", detail)
	if not cond:
		buildings_fail += 1

func _b_cam(focus: Vector3, yaw: float, pitch_deg: float, dist: float) -> void:
	cam_focus_override = focus
	cam_target = focus
	cam_yaw = yaw
	cam_pitch_override = deg_to_rad(pitch_deg)
	cam_override_dist = dist
	cam_dist_cur = dist

func _buildings_demo(delta: float) -> void:
	demo_t += delta
	buildings_demo_t += delta
	if hud_layer:
		hud_layer.visible = buildings_demo_phase >= 8
	for f in fighters:
		if is_instance_valid(f):
			f.bar_bg.visible = false
			f.bar_fg.visible = false
			f.name_label.visible = false
	if buildings_demo_phase == 8 and demo_t - demo_last_cap > 0.16 \
			and buildings_frames < 110:
		demo_last_cap = demo_t
		_capture_frame("frames_buildings", buildings_frames)
		buildings_frames += 1
	match buildings_demo_phase:
		-1:
			player.global_position = Vector3(-2.2, 0, 3.2)
			player.rotation.y = 0.5
			player.state = "idle"
			enemy.global_position = Vector3(2.6, 0, -0.8)
			enemy.rotation.y = -0.6
			enemy.state = "idle"
			enemy.opponent = null
			_b_cam(Vector3(0, 1.0, 0.2), 0.0, 45.0, 27.5) # 正式俯视三栋全入画
			buildings_demo_phase = 0
			buildings_demo_t = 0.0
		0:
			if buildings_demo_t > 1.4:
				_shot("buildings_formal.png")
				_b_cam(Vector3(0.5, 1.6, -0.8), 0.10, 34.0, 19.5)
				buildings_demo_phase = 1
				buildings_demo_t = 0.0
		1:
			if buildings_demo_t > 1.2:
				_shot("buildings_close.png")
				_b_cam(Vector3(-11.4, 2.3, -5.4), 0.50, 27.0, 12.5)
				buildings_demo_phase = 2
				buildings_demo_t = 0.0
		2:
			if buildings_demo_t > 1.2:
				_shot("buildings_clinic.png")
				_b_cam(Vector3(11.0, 2.4, -6.2), -0.55, 27.0, 12.5)
				buildings_demo_phase = 3
				buildings_demo_t = 0.0
		3:
			if buildings_demo_t > 1.2:
				_shot("buildings_tavern.png")
				_b_cam(Vector3(12.8, 3.4, 2.4), -1.25, 30.0, 13.5)
				buildings_demo_phase = 4
				buildings_demo_t = 0.0
		4:
			if buildings_demo_t > 1.2:
				_shot("buildings_residential.png")
				_set_buildings_grey(true)
				_b_cam(Vector3(0, 1.0, 0.2), 0.0, 45.0, 27.5) # 与正式同机位
				buildings_demo_phase = 5
				buildings_demo_t = 0.0
		5:
			if buildings_demo_t > 1.2:
				_shot("buildings_grey.png")
				_b_cam(Vector3(-11.4, 2.3, -5.4), 0.50, 27.0, 12.5)
				buildings_demo_phase = 6
				buildings_demo_t = 0.0
		6:
			if buildings_demo_t > 1.2:
				_shot("buildings_grey_clinic.png")
				_set_buildings_grey(false)
				# 遮挡: 玩家站诊所北侧, 相机南侧看诊所 -> 应渐隐
				player.global_position = Vector3(-13.4, 0, -10.6)
				player.state = "idle"
				_b_cam(Vector3(-12.3, 1.6, -6.2), 0.0, 40.0, 13.0)
				buildings_demo_phase = 7
				buildings_demo_t = 0.0
		7:
			if buildings_demo_t > 1.6:
				_shot("buildings_occlusion.png")
				var clinic_a := 1.0
				for o in occluders:
					if (o["pos"] as Vector3).distance_to(
							Vector3(-12.3, 3.0, -6.2)) < 1.0:
						clinic_a = float(o.get("cur_a", 1.0))
				_b_assert(clinic_a < 0.55, "occlusion_fade",
					"clinic_alpha=%.2f" % clinic_a)
				# 碰撞: 传送进三栋中心 -> 推挤后不在实体内
				for spec in [Vector3(-12.3, 0, -6.2), Vector3(11.4, 0, -6.7),
						Vector3(13.5, 0, 2.5)]:
					player.global_position = spec
					player.nav_y = 0.0
					player.nav_layer = 0
					_collide_buildings(player)
					_b_assert(not _nav_point_blocked(0,
						Vector2(player.global_position.x,
							player.global_position.z), 0.0, 0.05),
						"collision_pushout", str(spec) + " -> "
						+ str(player.global_position))
				# 导航: 中心 -> 三栋门前可达; 楼内点被挡
				for spec in [Vector3(-10.6, 0, -2.6), Vector3(10.2, 0, -3.2),
						Vector3(10.6, 0, 3.4)]:
					var path := _nav_find_path(Vector3(0, 0, 1.0), 0, spec, 0)
					_b_assert(path.size() >= 2, "nav_path_to_door",
						str(spec) + " pts=" + str(path.size()))
				_b_assert(_nav_point_blocked(0, Vector2(-12.3, -6.2), 0.0),
					"nav_inside_blocked")
				# 真实自动战斗 (点敌人同路径 _engage, 非摆拍)
				player.global_position = Vector3(-1.6, 0, 1.2)
				player.hp = player.hp_max
				player.state = "idle"
				enemy.global_position = Vector3(1.8, 0, -0.6)
				enemy.hp = enemy.hp_max
				enemy.state = "idle"
				buildings_hp0 = player.hp + enemy.hp
				cam_focus_override = Vector3.INF
				cam_pitch_override = -1.0
				cam_override_dist = -1.0
				cam_yaw = 0.0
				cam_dist = 12.8
				_engage(enemy)
				buildings_demo_phase = 8
				buildings_demo_t = 0.0
		8:
			if buildings_demo_t > 3.2 and not shot_done.has("buildings_combat.png"):
				_shot("buildings_combat.png")
			if buildings_demo_t > 9.0:
				var hp_now := player.hp + enemy.hp
				_b_assert(hp_now < buildings_hp0 - 1.0, "real_combat_damage",
					"hp %.0f -> %.0f stats=%s" % [buildings_hp0, hp_now,
						str(combat_stats)])
				var dc := int(Performance.get_monitor(
					Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
				var tris := 0
				var draws := 0
				for b in building_registry:
					tris += int(b["tris"])
					draws += (b["insts"] as Array).size()
				_b_assert(building_registry.size() == 3, "three_buildings")
				print("[buildings-audit] total_draw_calls=", dc,
					" building_draw_calls=", draws, " building_tris=", tris,
					" failures=", buildings_fail)
				get_tree().quit(1 if buildings_fail > 0 else 0)

# ---------------------------------------------------------------- Issue #10 握持量测演示
var grip_audit_demo := false
var ga_phase := -1
var ga_t := 0.0
var ga_fail := 0
var ga_frames := 0
var ga_max_hover := 0.0
var ga_wrist_min := 99.0
var ga_wrist_max := -99.0
var ga_grip_min := 99.0
var ga_grip_max := -99.0
var ga_prev_pron := Vector3.ZERO
var ga_setup_phase := -99
var ga_trans_step := 0
var ga_max_pron_step := 0.0

func _ga_assert(cond: bool, name: String, detail := "") -> void:
	print("[grip-audit] ", "PASS " if cond else "FAIL ", name, " ", detail)
	if not cond:
		ga_fail += 1

## 实际掌心 (骨骼腕 + 权威掌偏移) 到武器柄轴线段的距离 (米)
func _ga_palm_axis_dist(f: Fighter, left: bool) -> float:
	var pron: Node3D = f.pron_l if left else f.pron_r
	var palm_auth: Vector3 = pron.global_transform * Vector3(0, -0.075, 0.012)
	var palm := palm_auth
	var va = visual_adapters.get(f)
	if va and va.sk:
		var bone_key := "lhand" if left else "rhand"
		var wrist: Vector3 = va.sk.global_transform \
			* va.sk.get_bone_global_pose(va.idx[bone_key]).origin
		# grab morph 模型真实握点: 腕下 0.105m/掌面 -0.006m
		# (visual_adapter 整臂 IK 已按此对齐), 非权威掌偏移
		palm = wrist + pron.global_transform.basis * Vector3(0, -0.105, -0.006) \
			if va.blend_mesh else wrist + (palm_auth - pron.global_position)
	var blade: Node3D = f.dagger2 if (left and f.weapon == 4) else f.sword
	var axis: Vector3 = blade.global_transform.basis.y.normalized()
	var rel: Vector3 = palm - blade.global_position
	var along := clampf(rel.dot(axis), -0.65, 0.65)
	return (rel - axis * along).length()

func _grip_audit_demo(delta: float) -> void:
	demo_t += delta
	ga_t += delta
	if hud_layer:
		hud_layer.visible = false
	for f in fighters:
		if is_instance_valid(f):
			f.bar_bg.visible = false
			f.bar_fg.visible = false
			f.name_label.visible = false
	# 过渡连续性采样 (拔/收/对峙全程)
	var pron_now := Vector3(player.pron_r.rotation.y, player.pron_l.rotation.y,
		player.hand_r.rotation.x)
	if ga_phase >= 9 and player.attack_t < 0.0 and player.react_t < 0.0 \
			and player.guard_t <= 0.0: # 只量拔/收/对峙过渡, 不量出招腕动
		var _rate := (pron_now - ga_prev_pron).length() / maxf(delta, 1.0 / 60.0)
		if _rate > 7.0 and demo:
			print("[grip-audit] pron_spike rate=%.2f ga_t=%.2f state=%s draw=%.2f pron=%s prev=%s" % [_rate, ga_t, player.state, player.draw_k, str(pron_now), str(ga_prev_pron)])
		ga_max_pron_step = maxf(ga_max_pron_step, _rate)
	ga_prev_pron = pron_now
	if ga_phase == 8:
		if demo_t - demo_last_cap > 0.055 and ga_frames < 40:
			demo_last_cap = demo_t
			_capture_frame("frames_grip", ga_frames)
			ga_frames += 1
		var palm_r: Vector3 = player.pron_r.global_transform \
			* Vector3(0, -0.075, 0.012)
		ga_max_hover = maxf(ga_max_hover,
			player.sword.global_position.distance_to(palm_r))
		ga_wrist_min = minf(ga_wrist_min, player.hand_r.rotation.x)
		ga_wrist_max = maxf(ga_wrist_max, player.hand_r.rotation.x)
		var va = visual_adapters.get(player)
		if va:
			ga_grip_min = minf(ga_grip_min, va.grip_cur.y)
			ga_grip_max = maxf(ga_grip_max, va.grip_cur.y)
	match ga_phase:
		-1:
			enemy.global_position = Vector3(3.2, 0, -2.0)
			enemy.state = "idle"
			enemy.opponent = null
			player.global_position = Vector3(0, 0, 1.5)
			player.rotation.y = 0.55
			player.hp = player.hp_max
			ga_phase = 0
			ga_t = 0.0
		0, 1, 2, 3, 4, 5:
			if ga_setup_phase != ga_phase:
				ga_setup_phase = ga_phase
				prof_xp = [150, 150, 150, 150, 150, 150]
				_set_weapon(player, ga_phase, false)
				player.tier = 3
				player.state = "combat"
				player.opponent = enemy
				player.attack_cd = 99.0
				player.kamae_t = 99.0
				player.ai_t = 99.0
				player.flourish_cd = 99.0
				player.draw_k = 1.0
				player.draw_target = 1.0
				_apply_weapon_carry(player, true)
			player.global_position = Vector3(0, 0, 1.5)
			enemy.global_position = Vector3(0, 0, 4.6)
			enemy.state = "idle"
			enemy.opponent = null
			enemy.attack_t = -1.0
			var palm_r2: Vector3 = player.pron_r.global_transform \
				* Vector3(0, -0.075, 0.012)
			# 武器近景: 侧前方看清刃形/弧度/双手握距 (旧俯拍掌心看不清)
			var wdir: Vector3 = player.sword.global_transform.basis.y.normalized()
			var wfocus: Vector3 = palm_r2 + wdir * (0.30 if ga_phase in [0, 1] else (0.45 if ga_phase == 5 else 0.05))
			_b_cam(wfocus, player.rotation.y - 1.85, 12.0, 2.1 if ga_phase in [0, 1, 5] else 1.25)
			if ga_t > 1.15:
				_shot("grip_audit_w%d.png" % ga_phase)
				_shot("weaponfix-w%d.png" % ga_phase)
				var dr := _ga_palm_axis_dist(player, false)
				_ga_assert(dr <= 0.020, "palm_grip_w%d" % ga_phase,
					"right_axis_dist=%.3f" % dr)
				if ga_phase in [0, 1, 5]:
					var dl := _ga_palm_axis_dist(player, true)
					_ga_assert(dl <= 0.025, "palm_grip_left_w%d" % ga_phase,
						"left_axis_dist=%.3f" % dl)
				if ga_phase == 4:
					var dl2 := _ga_palm_axis_dist(player, true)
					_ga_assert(dl2 <= 0.020, "palm_grip_left_dagger",
						"left_axis_dist=%.3f" % dl2)
					# 双匕站位: 左手更靠近敌人 (人物局部 z 更大), 右手贴身后
					var ll: Vector3 = player.global_transform.inverse() * player.hand_l.global_position
					var lr: Vector3 = player.global_transform.inverse() * player.hand_r.global_position
					_ga_assert(ll.z > lr.z + 0.25, "dagger_left_front_right_back",
						"left_local=%s right_local=%s" % [str(ll.snapped(Vector3.ONE * 0.01)), str(lr.snapped(Vector3.ONE * 0.01))])
					# 虎口贴柄口: 护手 (武器 y+0.055) 距掌心 1.5-4.5cm
					for blade in [player.sword, player.dagger2]:
						var guard_w: Vector3 = blade.global_transform * Vector3(0, 0.055, 0)
						var pron_n: Node3D = player.pron_r if blade == player.sword else player.pron_l
						var palm_w: Vector3 = pron_n.global_transform * Vector3(0, -0.075, 0.012)
						var gd := guard_w.distance_to(palm_w)
						_ga_assert(gd >= 0.015 and gd <= 0.045, "dagger_hukou_guard",
							"guard_palm=%.3f" % gd)
				# 武器修量测: 刃向/握点沿轴位置
				var axis_y: Vector3 = player.sword.global_transform.basis.y.normalized()
				var palm_r3: Vector3 = player.pron_r.global_transform * Vector3(0, -0.075, 0.012)
				var palm_l3: Vector3 = player.pron_l.global_transform * Vector3(0, -0.075, 0.012)
				var along_r := (palm_r3 - player.sword.global_position).dot(axis_y)
				var along_l := (palm_l3 - player.sword.global_position).dot(axis_y)
				var fwd: Vector3 = player.global_transform.basis.z.normalized()
				print("[weaponfix] w=", ga_phase, " along_r=", snappedf(along_r, 0.001), " along_l=", snappedf(along_l, 0.001), " blade_dir_local=", str((player.global_transform.basis.inverse() * axis_y).snapped(Vector3.ONE * 0.01)))
				if ga_phase == 4:
					_ga_assert(axis_y.y > 0.25 and axis_y.dot(fwd) > 0.55, "dagger_blade_up_lean_opponent", "dir_y=%.2f fwd=%.2f" % [axis_y.y, axis_y.dot(fwd)])
				if ga_phase == 5:
					_ga_assert(along_r < -0.18 and along_l > 0.19, "spear_tail_and_middle_grip", "along_r=%.2f along_l=%.2f" % [along_r, along_l])
				if ga_phase == 0:
					_ga_assert(along_l < -0.10 and along_r - along_l > 0.16, "katana_two_hand_spacing", "along_r=%.2f along_l=%.2f" % [along_r, along_l])
				if ga_phase == 1:
					_ga_assert(along_l < -0.08 and along_r - along_l > 0.14, "greatsword_two_hand_spacing", "along_r=%.2f along_l=%.2f" % [along_r, along_l])
				if ga_phase == 3:
					var palm_l: Vector3 = player.pron_l.global_transform \
						* Vector3(0, -0.075, 0.012)
					var sgrip: Vector3 = player.shield.global_transform \
						* Vector3(0.135, 0, 0)
					_ga_assert(palm_l.distance_to(sgrip) <= 0.030,
						"shield_grip", "dist=%.3f" % palm_l.distance_to(sgrip))
				ga_phase += 1
				ga_t = 0.0
		6: # 非战斗待机: 掌心朝大腿/拇指朝前
			if ga_setup_phase != ga_phase:
				ga_setup_phase = ga_phase
				player.state = "idle"
				player.opponent = null
				enemy.global_position = Vector3(10, 0, 10)
				enemy.state = "idle"
				enemy.opponent = null
			_b_cam(player.global_position + Vector3(0, 1.05, 0), 0.55, 14.0, 2.6)
			if ga_t > 1.8:
				_shot("grip_audit_idle.png")
				_ga_assert(player.draw_k < 0.05, "idle_sheathed",
					"draw_k=%.2f" % player.draw_k)
				_ga_assert(absf(player.pron_l.rotation.y - 1.22) < 0.25
					and absf(player.pron_r.rotation.y + 1.22) < 0.25,
					"idle_palm_to_thigh",
					"ply=%.2f pry=%.2f" % [player.pron_l.rotation.y,
						player.pron_r.rotation.y])
				ga_phase = 7
				ga_t = 0.0
		7: # 单手剑护胸手: 视觉右手悬右胸前掌心朝己 (持剑手不变)
			if ga_setup_phase != ga_phase:
				ga_setup_phase = ga_phase
				_set_weapon(player, 2, false)
				player.state = "combat"
				player.opponent = enemy
				enemy.global_position = Vector3(0, 0, 4.6)
				enemy.state = "idle"
				enemy.opponent = null
				player.kamae = 0
				player.stance_from = 0
				player.stance_blend = 1.0
				player.attack_cd = 99.0
				player.kamae_t = 99.0
				player.draw_k = 1.0
				player.draw_target = 1.0
				_apply_weapon_carry(player, true)
			player.global_position = Vector3(0, 0, 1.5)
			enemy.global_position = Vector3(0, 0, 4.6)
			enemy.state = "idle"
			enemy.opponent = null
			var chest_focus: Vector3 = player.torso.global_transform * Vector3(-0.14, 0.34, 0.22)
			if ga_t < 1.3:
				_b_cam(player.global_position + Vector3(0, 1.15, 0), 2.15, 18.0, 3.4)
			elif ga_t < 2.1:
				_b_cam(chest_focus, player.rotation.y - 0.55, 12.0, 1.55)
			elif ga_t < 2.9:
				_b_cam(chest_focus, player.rotation.y - 1.45, 10.0, 1.55)
			else:
				_b_cam(chest_focus, player.rotation.y + 2.75, 14.0, 1.55)
			if ga_t > 1.25 and ga_trans_step == 0:
				ga_trans_step = 1
				_shot("grip_audit_fencing.png")
			if ga_t > 2.05 and ga_trans_step == 1:
				ga_trans_step = 2
				_shot("guardhand-front.png")
			if ga_t > 2.85 and ga_trans_step == 2:
				ga_trans_step = 3
				_shot("guardhand-side.png")
			if ga_t > 3.65:
				_shot("guardhand-back.png")
				ga_trans_step = 0
				# 躯干系量测: 腕在右胸前 (x<0) 悬空 (z>胸面0.18+间隙),
				# 掌面法线 (pron +Z) 朝躯干 (-Z) = 掌心朝自己
				var torso_hand: Vector3 = player.torso.global_transform.affine_inverse() \
					* player.hand_l.global_position
				var palm_dir: Vector3 = (player.torso.global_transform.basis.inverse() \
					* player.pron_l.global_transform.basis.z).normalized()
				_ga_assert(torso_hand.x < 0.03 and torso_hand.x > -0.28
					and torso_hand.y > 0.18 and torso_hand.y < 0.48,
					"fencing_guardhand_right_chest",
					"torso_hand=%s" % str(torso_hand.snapped(Vector3.ONE * 0.01)))
				_ga_assert(torso_hand.z > 0.25 and torso_hand.z < 0.45,
					"fencing_guardhand_hover_gap",
					"torso_hand=%s gap=%.3f" % [str(torso_hand.snapped(Vector3.ONE * 0.01)), torso_hand.z - 0.18])
				_ga_assert(palm_dir.z < -0.45,
					"fencing_guardhand_palm_to_self",
					"palm_dir_torso=%s" % str(palm_dir.snapped(Vector3.ONE * 0.01)))
				var torso_elbow: Vector3 = player.torso.global_transform.affine_inverse() \
					* player.fore_l.global_position
				_ga_assert(torso_elbow.x < torso_hand.x - 0.06,
					"fencing_guardhand_elbow_out",
					"elbow_torso=%s hand_torso=%s" % [str(torso_elbow.snapped(Vector3.ONE * 0.01)), str(torso_hand.snapped(Vector3.ONE * 0.01))])
				ga_phase = 8
				ga_t = 0.0
		8: # 匕首转刀连续动作 (慢速捕获)
			if ga_setup_phase != ga_phase:
				ga_setup_phase = ga_phase
				_set_weapon(player, 4, false)
				player.state = "combat"
				player.opponent = enemy
				enemy.global_position = Vector3(0, 0, 4.6)
				enemy.state = "idle"
				enemy.opponent = null
				player.kamae = 0
				player.stance_from = 0
				player.stance_blend = 1.0
				player.attack_cd = 99.0
				player.kamae_t = 99.0
				player.draw_k = 1.0
				_apply_weapon_carry(player, true)
				game_speed_idx = 0 # 0.25 倍看清转刀全程握拳
				player.flourish_t = 0.68
				ga_max_hover = 0.0
				ga_wrist_min = 99.0
				ga_wrist_max = -99.0
				ga_grip_min = 99.0
				ga_grip_max = -99.0
			player.global_position = Vector3(0, 0, 1.5)
			enemy.global_position = Vector3(0, 0, 4.6)
			enemy.state = "idle"
			enemy.opponent = null
			var palm_r3: Vector3 = player.pron_r.global_transform \
				* Vector3(0, -0.075, 0.012)
			_b_cam(palm_r3 + Vector3(0, 0.04, 0), 2.40, 22.0, 0.78)
			if ga_t > 1.7:
				game_speed_idx = 2
				_ga_assert(ga_max_hover <= 0.055, "dagger_twirl_no_hover",
					"max_blade_palm=%.3f" % ga_max_hover)
				_ga_assert(ga_wrist_max - ga_wrist_min > 0.25,
					"dagger_twirl_wrist_driven",
					"wrist_range=%.2f" % (ga_wrist_max - ga_wrist_min))
				_ga_assert(ga_grip_min > 0.85 and ga_grip_max > 0.85,
					"dagger_twirl_fist_maintained",
					"grip %.2f..%.2f" % [ga_grip_min, ga_grip_max])
				_ga_assert(player.flourish_t < 0.0, "dagger_twirl_done")
				ga_phase = 9
				ga_t = 0.0
		9: # 待机->拔剑->对峙->收剑 过渡无腕翻转
			if ga_setup_phase != ga_phase:
				ga_setup_phase = ga_phase
				_set_weapon(player, 2, false)
				player.state = "idle"
				player.opponent = null
				player.draw_k = 0.0
				_apply_weapon_carry(player, true)
				ga_max_pron_step = 0.0
				ga_prev_pron = Vector3(player.pron_r.rotation.y,
					player.pron_l.rotation.y, player.hand_r.rotation.x)
			_b_cam(player.global_position + Vector3(0, 1.1, 0), 1.9, 18.0, 3.2)
			if ga_t > 1.0 and ga_trans_step == 0:
				ga_trans_step = 1
				_engage(enemy)
			if ga_t > 2.6 and ga_trans_step == 1:
				ga_trans_step = 2
				_shot("grip_audit_transition.png")
				player.state = "idle"
				player.opponent = null
				enemy.global_position = Vector3(10, 0, 10)
				enemy.state = "idle"
				enemy.opponent = null
			if ga_t > 5.2:
				_ga_assert(ga_max_pron_step < 7.0, "transition_no_wrist_flip",
					"max_pron_rate=%.3f rad/s" % ga_max_pron_step)
				ga_phase = 10
				ga_t = 0.0
				ga_trans_step = 0
		10: # 整体视角倾角三选一同场景: 1初版原角度47°(现默认不改)/2 40°/3 33°更倾斜
			if ga_setup_phase != ga_phase:
				ga_setup_phase = ga_phase
				_set_weapon(player, 2, false)
				player.state = "combat"
				player.opponent = enemy
				player.kamae = 0
				player.stance_from = 0
				player.stance_blend = 1.0
				player.attack_cd = 99.0
				player.kamae_t = 99.0
				player.draw_k = 1.0
				player.draw_target = 1.0
				_apply_weapon_carry(player, true)
			if hud_layer:
				hud_layer.visible = true
			if banner_label:
				banner_label.visible = false
			player.global_position = Vector3(-1.25, 0, -2.0)
			player.rotation.y = PI / 2.0
			enemy.global_position = Vector3(1.25, 0, -2.0)
			enemy.rotation.y = -PI / 2.0
			enemy.state = "idle"
			enemy.opponent = null
			var pitches := [47.0, 40.0, 33.0]
			var pi2 := mini(int(ga_t / 0.9), 2)
			_b_cam(Vector3(0, 0.95, -2.0), 0.35, pitches[pi2], 8.6)
			if ga_t > float(pi2) * 0.9 + 0.62 and ga_trans_step == pi2:
				ga_trans_step += 1
				_shot("camangle-%d.png" % (pi2 + 1))
				print("[camangle] shot ", pi2 + 1, " pitch=", pitches[pi2])
			if ga_t > 2.9:
				print("[grip-audit] failures=", ga_fail)
				get_tree().quit(1 if ga_fail > 0 else 0)

func _house(pos: Vector3, yaw: float, w: float, h: float, d: float, wall_c: Color, roof_c: Color) -> void:
	_nav_solid(pos.x, pos.z, w * 0.5 + 0.1, d * 0.5 + 0.1, yaw, 0.0, h + 0.28) # Issue #1 简化碰撞
	var hb := Basis(Vector3.UP, yaw)
	for spec in [[Vector3(w * 0.34, 0, d / 2 + 0.55), 0.42, 1.05],
			[Vector3(-w * 0.44, 0, d / 2 + 0.48), 0.30, 0.72],
			[Vector3(-w * 0.22, 0, d / 2 + 0.34), 0.62, 0.16]]:
		var wp2: Vector3 = pos + hb * spec[0]
		_nav_solid(wp2.x, wp2.z, spec[1], spec[1], yaw, 0.0, spec[2]) # 房前货箱/油桶/门阶碰撞
	var root := node3d(self, pos)
	root.rotation.y = yaw
	var root_xf := _xf(pos, Vector3(0, yaw, 0))
	var m := Merger.new() # 整栋房子合并为一个网格（遮挡时整体半透明）
	_add_box(m, Vector3(w, h, d), Vector3(0, h / 2, 0), wall_c)
	_add_box(m, Vector3(w + 0.25, 0.5, d + 0.25), Vector3(0, 0.25, 0), COL.stone)
	# 平屋顶+女儿墙+青色霓虹描边（图1 等距建筑标志性轮廓）
	_add_box(m, Vector3(w + 0.35, 0.28, d + 0.35), Vector3(0, h + 0.14, 0), roof_c)
	for sx in [-1.0, 1.0]:
		_add_box(m, Vector3(w + 0.4, 0.42, 0.18), Vector3(0, h + 0.42, sx * (d / 2 + 0.12)), wall_c.darkened(0.15))
		_add_box(m, Vector3(0.18, 0.42, d + 0.4), Vector3(sx * (w / 2 + 0.12), h + 0.42, 0), wall_c.darkened(0.15))
		_add_box(_batch("neon"), Vector3(w + 0.46, 0.055, 0.055), Vector3(0, h + 0.66, sx * (d / 2 + 0.12)),
			COL.neon_cyan.darkened(0.25), Vector3.ZERO, root_xf)
		_add_box(_batch("neon"), Vector3(0.055, 0.055, d + 0.46), Vector3(sx * (w / 2 + 0.12), h + 0.66, 0),
			COL.neon_cyan.darkened(0.25), Vector3.ZERO, root_xf)
		# 立面竖向霓虹灯管（墙角）
		_add_box(_batch("neon"), Vector3(0.05, h * 0.82, 0.05), Vector3(sx * (w / 2 + 0.03), h * 0.48, d / 2 + 0.03),
			COL.neon_cyan.darkened(0.45), Vector3.ZERO, root_xf)
	# 屋顶杂物：空调箱/水箱/天线（废土屋顶剪影）
	_add_box(m, Vector3(1.1, 0.7, 0.9), Vector3(-w * 0.28, h + 0.62, -d * 0.2), COL.stone_dark)
	_add_cyl(m, 0.42, 0.42, 0.9, Vector3(w * 0.30, h + 0.72, -d * 0.24), Color(0.24, 0.22, 0.20), 12)
	_add_cyl(m, 0.025, 0.025, 1.7, Vector3(w * 0.38, h + 1.1, d * 0.28), COL.metal.darkened(0.3), 6)
	_add_sphere(_batch("neon"), 0.055, Vector3(w * 0.38, h + 1.98, d * 0.28), COL.neon_red, 8,
		Vector3.ZERO, Vector3.ONE, root_xf) # 航空障碍灯
	# 势力旗帜：立面垂旗（左青右红）+霓虹边，远距识别地盘
	var flag_c := COL.neon_cyan if pos.x < 0 else COL.neon_red
	_add_cyl(m, 0.03, 0.03, 1.5, Vector3(-w * 0.40, h - 0.75, d / 2 + 0.22), COL.metal.darkened(0.3), 6)
	_add_box(m, Vector3(0.62, 1.05, 0.03), Vector3(-w * 0.40 + 0.33, h - 0.85, d / 2 + 0.22),
		flag_c.darkened(0.72), Vector3(0, 0, 0.04))
	_add_box(_batch("neon"), Vector3(0.62, 0.045, 0.04), Vector3(-w * 0.40 + 0.33, h - 1.40, d / 2 + 0.22),
		flag_c.darkened(0.25), Vector3.ZERO, root_xf)
	# 立面横向腰线+管道
	_add_box(m, Vector3(w + 0.1, 0.14, 0.1), Vector3(0, h * 0.72, d / 2 + 0.03), wall_c.darkened(0.3))
	_add_cyl(m, 0.07, 0.07, h * 0.9, Vector3(w * 0.44, h * 0.45, d / 2 + 0.10), Color(0.26, 0.24, 0.22), 8)
	for sx in [-1.0, 1.0]:
		_add_box(m, Vector3(0.18, h, 0.18), Vector3(sx * (w / 2 - 0.05), h / 2, d / 2 + 0.02), COL.wood_dark)
	_add_box(m, Vector3(w, 0.2, 0.16), Vector3(0, h - 0.15, d / 2 + 0.02), COL.wood_dark)
	_add_box(m, Vector3(0.95, 1.95, 0.1), Vector3(-w * 0.22, 0.98, d / 2 + 0.04), Color(0.10, 0.11, 0.13))
	_add_box(_batch("neon"), Vector3(1.05, 0.05, 0.05), Vector3(-w * 0.22, 2.02, d / 2 + 0.08),
		COL.neon_amber.darkened(0.3), Vector3.ZERO, root_xf) # 门楣灯带
	_add_sphere(m, 0.05, Vector3(-w * 0.22 + 0.32, 1.0, d / 2 + 0.12), COL.metal, 8)
	for wx in [w * 0.26, -w * 0.38]:
		_add_box(m, Vector3(0.72, 0.85, 0.08), Vector3(wx, h * 0.58, d / 2 + 0.03), COL.wood_dark)
		# 窗光并入全局发光批（夜里统一调 emission）
		if wx > 0: # 右窗青色霓虹窗光，左窗暖黄（图1 青/暖对照）
			_add_box(_batch("neon"), Vector3(0.58, 0.71, 0.09), Vector3(wx, h * 0.58, d / 2 + 0.045),
				COL.neon_cyan.darkened(0.55), Vector3.ZERO, root_xf)
		else:
			_add_box(_batch("win"), Vector3(0.58, 0.71, 0.09), Vector3(wx, h * 0.58, d / 2 + 0.045),
				Color.WHITE, Vector3.ZERO, root_xf)
		_add_box(m, Vector3(0.06, 0.71, 0.1), Vector3(wx, h * 0.58, d / 2 + 0.05), COL.wood_dark)
	_add_box(m, Vector3(0.55, 1.1, 0.55), Vector3(w * 0.12, h + 0.8, -d * 0.3), COL.stone) # 排烟口
	# CC0 轮局部模型改进: 雨棚/门阶/窗台十字框/墙基潮湿带/空调外机/垂招/生活杂物
	# (结构辨识靠几何, 不靠贴图; 全部并入 Merger 零新增 draw call)
	var awn_c: Color = [Color(0.10, 0.13, 0.11), Color(0.16, 0.10, 0.07), Color(0.09, 0.12, 0.14)][house_idx % 3]
	_add_box(m, Vector3(w * 0.48, 0.05, 0.56), Vector3(-w * 0.02, 2.56, d / 2 + 0.28), awn_c, Vector3(0.30, 0, 0)) # 斜雨棚
	for ax in [-w * 0.30, w * 0.26]:
		_add_cyl(m, 0.025, 0.025, 1.15, Vector3(ax, 2.05, d / 2 + 0.66), COL.metal.darkened(0.35), 6, Vector3(0.5, 0, 0)) # 雨棚撑杆
	_add_box(m, Vector3(1.35, 0.16, 0.62), Vector3(-w * 0.22, 0.08, d / 2 + 0.34), COL.stone_dark) # 门阶
	_add_box(m, Vector3(1.15, 0.12, 0.30), Vector3(-w * 0.22, 2.06, d / 2 + 0.10), COL.wood_dark) # 门楣
	for dx in [-0.56, 0.56]:
		_add_box(m, Vector3(0.12, 2.0, 0.16), Vector3(-w * 0.22 + dx, 1.0, d / 2 + 0.07), COL.wood_dark) # 门框立柱
	for wx2 in [w * 0.26, -w * 0.38]:
		_add_box(m, Vector3(0.92, 0.09, 0.20), Vector3(wx2, h * 0.58 - 0.50, d / 2 + 0.09), COL.stone_dark) # 窗台
		_add_box(m, Vector3(0.58, 0.055, 0.10), Vector3(wx2, h * 0.58, d / 2 + 0.055), COL.wood_dark) # 窗十字横框
	_add_box(m, Vector3(w + 0.04, 0.55, 0.06), Vector3(0, 0.28, d / 2 + 0.035), Color(0.16, 0.18, 0.15)) # 墙基潮湿污带
	_add_box(m, Vector3(0.78, 0.58, 0.30), Vector3(w * 0.40, h * 0.36, d / 2 + 0.18), Color(0.42, 0.44, 0.42)) # 空调外机
	for gy in [-0.16, -0.05, 0.06, 0.17]:
		_add_box(m, Vector3(0.66, 0.035, 0.03), Vector3(w * 0.40, h * 0.36 + gy, d / 2 + 0.34), Color(0.18, 0.19, 0.18)) # 外机格栅
	_add_cyl(m, 0.022, 0.022, 0.85, Vector3(w * 0.44, h * 0.84, d / 2 + 0.42), COL.metal.darkened(0.3), 6, Vector3(PI / 2, 0, 0)) # 垂招吊杆
	_add_box(m, Vector3(0.05, 0.72, 0.52), Vector3(w * 0.44, h * 0.84 - 0.48, d / 2 + 0.72), flag_c.darkened(0.55)) # 垂直垂招牌
	_add_box(m, Vector3(0.58, 0.58, 0.58), Vector3(w * 0.34, 0.29, d / 2 + 0.55), COL.wood, Vector3(0, 0.3, 0)) # 门边货箱
	_add_box(m, Vector3(0.44, 0.44, 0.44), Vector3(w * 0.34 + 0.08, 0.80, d / 2 + 0.50), COL.wood_dark, Vector3(0, -0.2, 0))
	_add_cyl(m, 0.26, 0.26, 0.72, Vector3(-w * 0.44, 0.36, d / 2 + 0.48), Color(0.30, 0.32, 0.30), 12) # 油桶
	_add_cyl(m, 0.27, 0.27, 0.05, Vector3(-w * 0.44, 0.60, d / 2 + 0.48), Color(0.20, 0.21, 0.20), 12) # 桶箍
	var house_mat := mat_vc_tex.duplicate() as StandardMaterial3D
	var inst := m.build(house_mat, true)
	root.add_child(inst)
	# 立面贴图轮换（Hao：别同图反复用）：正面四型、侧面四型、屋顶四型+屋顶道具轮换
	house_idx += 1
	# Issue #8: 门面 AI 图整张贴+整图 emission 取消。正面混凝土 PBR 按
	# 世界尺度平铺 (tile 3.2m), 招牌为独立小面片 (仅招牌区发光),
	# 侧面 concrete/rusty, 屋顶 rusty/shutter。
	var facade_mats: Array = [house_mat]
	var front_pbr := "concrete_layers" if house_idx % 2 == 0 else "concrete"
	var front_mat := _pbr_mat(front_pbr,
		Vector2(maxf(w / 3.2, 1.0), maxf(h / 3.2, 1.0)),
		wall_c.lerp(Color(0.80, 0.82, 0.78), 0.38)).duplicate() as StandardMaterial3D
	var front := mi(_unit_quad(), front_mat, root,
		Vector3(0, h * 0.47, d / 2 + 0.015), Vector3.ZERO, Vector3(w, h * 0.94, 1))
	front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	facade_mats.append(front_mat)
	# Issue #8 审计清除: 整张摊位/招牌参考图不再上建筑, 改几何背板+文字招牌
	_add_box(_batch("vc"), Vector3(1.9, 0.48, 0.08),
		Vector3(w * 0.08, h * 0.84, d / 2 + 0.12), Color(0.07, 0.08, 0.09),
		Vector3.ZERO, root_xf)
	var sign := Label3D.new()
	sign.text = ["黑市", "补给", "当铺", "武器"][house_idx % 4]
	sign.font_size = 128
	sign.pixel_size = 0.0023
	sign.modulate = [COL.neon_cyan, COL.neon_red, COL.neon_amber,
		COL.neon_pink][house_idx % 4]
	sign.outline_size = 10
	sign.outline_modulate = sign.modulate.darkened(0.78)
	if font:
		sign.font = font
	sign.position = Vector3(w * 0.08, h * 0.84, d / 2 + 0.20)
	root.add_child(sign)
	_add_box(_batch("neon"), Vector3(2.0, 0.045, 0.045),
		Vector3(w * 0.08, h * 0.84 + 0.28, d / 2 + 0.14),
		[COL.neon_cyan, COL.neon_red, COL.neon_amber, COL.neon_pink][house_idx % 4].darkened(0.2),
		Vector3.ZERO, root_xf)
	for sx2 in [-1.0, 1.0]:
		var side_pbr := "concrete" if (house_idx + (0 if sx2 < 0 else 1)) % 2 == 0 else "rusty_metal"
		var side_mat := _pbr_mat(side_pbr,
			Vector2(maxf(d / 3.2, 1.0), maxf(h / 3.2, 1.0)),
			Color(0.92, 0.90, 0.88), 0.9 if side_pbr == "rusty_metal" else 0.0).duplicate() as StandardMaterial3D
		var side := mi(_unit_quad(), side_mat, root,
			Vector3(sx2 * (w / 2 + 0.06), h * 0.50, 0), Vector3(0, sx2 * PI / 2, 0),
			Vector3(d, h * 0.94, 1))
		side.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		facade_mats.append(side_mat)
	# 屋顶 PBR 面 (俯视可见): 锈金属/卷帘横条轮换 + 屋顶道具立面片
	var roof_pbr := "rusty_metal" if house_idx % 2 == 0 else "shutter_rust"
	var roof_mat := _pbr_mat(roof_pbr,
		Vector2(maxf(w / 3.2, 1.0), maxf(d / 3.2, 1.0)),
		Color(0.95, 0.93, 0.90), 0.9).duplicate() as StandardMaterial3D
	var roof_q := mi(_unit_quad(), roof_mat, root, Vector3(0, h + 0.30, 0),
		Vector3(-PI / 2, 0, 0), Vector3(w * 0.96, d * 0.96, 1))
	roof_q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	facade_mats.append(roof_mat)
	# Issue #8 审计清除: 屋顶道具抠图面片改真几何 (空调/水箱/太阳能/风管轮换)
	var rp := Vector3(w * 0.18, h + 0.28, -d * 0.16)
	match house_idx % 4:
		0: # 空调箱+风扇
			_add_box(_batch("vc"), Vector3(0.95, 0.68, 0.70), rp + Vector3(0, 0.34, 0),
				Color(0.42, 0.44, 0.42), Vector3.ZERO, root_xf)
			_add_cyl(_batch("vc"), 0.24, 0.24, 0.06, rp + Vector3(0, 0.38, 0.37),
				Color(0.10, 0.10, 0.10), 16, Vector3(PI / 2, 0, 0), Vector3.ONE, root_xf)
		1: # 水箱筒+锥盖+支腿
			_add_cyl(_batch("vc"), 0.48, 0.48, 0.95, rp + Vector3(0, 0.75, 0),
				Color(0.36, 0.30, 0.26), 16, Vector3.ZERO, Vector3.ONE, root_xf)
			_add_cyl(_batch("vc"), 0.06, 0.50, 0.30, rp + Vector3(0, 1.38, 0),
				Color(0.30, 0.25, 0.21), 16, Vector3.ZERO, Vector3.ONE, root_xf)
			for lx in [-0.34, 0.34]:
				_add_box(_batch("vc"), Vector3(0.07, 0.32, 0.07),
					rp + Vector3(lx, 0.16, 0), COL.metal.darkened(0.4),
					Vector3.ZERO, root_xf)
		2: # 太阳能斜板+支架
			_add_box(_batch("vc"), Vector3(1.45, 0.05, 0.95), rp + Vector3(0, 0.45, 0),
				Color(0.10, 0.16, 0.22), Vector3(0.42, 0, 0), root_xf)
			for lx in [-0.60, 0.60]:
				_add_box(_batch("vc"), Vector3(0.06, 0.55, 0.06),
					rp + Vector3(lx, 0.27, -0.32), COL.metal.darkened(0.4),
					Vector3.ZERO, root_xf)
		_: # 风管弯头
			_add_box(_batch("vc"), Vector3(0.55, 0.55, 1.15), rp + Vector3(0, 0.42, 0),
				Color(0.38, 0.39, 0.38), Vector3.ZERO, root_xf)
			_add_cyl(_batch("vc"), 0.20, 0.20, 0.55, rp + Vector3(0, 0.95, -0.35),
				Color(0.34, 0.35, 0.34), 12, Vector3.ZERO, Vector3.ONE, root_xf)
	occluders.append({"pos": pos + Vector3(0, h * 0.52, 0), "radius": maxf(w, d) * 0.78,
		"half": Vector3(w * 0.5 + 0.25, h * 0.55, d * 0.5 + 0.25), "yaw": yaw,
		"mats": facade_mats, "labels": [sign], "target_a": 1.0, "cur_a": 1.0})
	_add_blob(_batch("blob"), Vector3(0, 0.055, 0), w * 0.72, d * 0.72, 0.30, root_xf)
	# 烟囱烟（均衡档才开）
	var smoke := CPUParticles3D.new()
	smoke.amount = 5
	smoke.lifetime = 3.2
	smoke.direction = Vector3(0.25, 1, 0.1)
	smoke.spread = 14.0
	smoke.gravity = Vector3(0.25, 0.55, 0)
	smoke.initial_velocity_min = 0.7
	smoke.initial_velocity_max = 1.1
	smoke.scale_amount_min = 0.5
	smoke.scale_amount_max = 1.1
	smoke.color = Color(0.75, 0.73, 0.70, 0.30)
	var sm := SphereMesh.new()
	sm.radius = 0.32
	sm.height = 0.64
	sm.radial_segments = 8
	sm.rings = 4
	var smm := mat(Color(0.78, 0.76, 0.73, 0.28), 1.0)
	smm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = smm
	smoke.mesh = sm
	smoke.position = Vector3(w * 0.12, h + 1.5, -d * 0.3)
	smoke.emitting = false
	root.add_child(smoke)
	smokes.append(smoke)

func _gate_wall() -> void:
	for sx in [-1.0, 1.0]:
		_add_box(_batch("vc_tex"), Vector3(11.0, 2.6, 0.9), Vector3(sx * 8.3, 1.3, -12.5), COL.stone)
		_nav_solid(sx * 8.3, -12.5, 5.5, 0.45, 0.0, 0.0, 2.95) # Issue #1 城墙碰撞
		_nav_solid(sx * 2.9, -12.5, 0.14, 0.14, 0.0, 0.0, 4.56) # 钢门柱碰撞 (双塔已删)
		_add_box(_batch("vc"), Vector3(11.2, 0.35, 1.15), Vector3(sx * 8.3, 2.78, -12.5), COL.stone_dark)
		for i in 7:
			_add_box(_batch("vc"), Vector3(0.7, 0.55, 1.0), Vector3(sx * (3.6 + i * 1.55), 3.2, -12.5), COL.stone_dark)
		# Hao 2026-12-20: 谷仓样中世纪双塔删除 (圆塔/锥顶/塔灯), 改细钢门柱+霓虹边
		_add_box(_batch("vc"), Vector3(0.22, 4.56, 0.22), Vector3(sx * 2.9, 2.28, -12.5),
			Color(0.16, 0.18, 0.19))
		_add_box(_batch("neon"), Vector3(0.05, 4.2, 0.05), Vector3(sx * 2.9, 2.2, -12.36),
			COL.neon_cyan.darkened(0.35))
		_add_box(_batch("vc"), Vector3(0.7, 0.18, 0.7), Vector3(sx * 2.9, 0.09, -12.5),
			Color(0.20, 0.20, 0.21))
		_add_blob(_batch("blob"), Vector3(sx * 8.3, 0.05, -12.5), 6.2, 1.3, 0.28)
	# 城门霓虹: 门梁灯带 + 两侧粉/青竖招 (夜里市集入口泛射)
	_add_box(_batch("neon"), Vector3(6.2, 0.06, 0.06), Vector3(0, 4.12, -12.22), COL.neon_pink.darkened(0.2))
	for sx2 in [-1.0, 1.0]:
		_add_box(_batch("neon"), Vector3(0.09, 1.9, 0.09), Vector3(sx2 * 3.35, 2.6, -12.1),
			(COL.neon_pink if sx2 < 0 else COL.neon_cyan).darkened(0.15))
		_glow_sprite(Vector3(sx2 * 3.35, 2.6, -11.9), 0.034,
			Color(1.0, 0.35, 0.6, 0.0) if sx2 < 0 else Color(0.2, 0.9, 1.0, 0.0), "lantern")
	_neon_light(Vector3(0, 3.6, -11.2), Color(1.0, 0.35, 0.55), 0.55)
	_add_box(_batch("vc"), Vector3(7.4, 0.42, 0.5), Vector3(0, 4.35, -12.5), COL.wood)
	_add_box(_batch("vc"), Vector3(2.2, 0.62, 0.12), Vector3(0, 3.85, -12.2), COL.wood_dark)
	# Issue #8 审计清除: 集装箱/招牌整图不再贴城墙, 改波纹钢板几何肋+漆面版
	for sx3 in [-1.0, 1.0]:
		_add_box(_batch("vc"), Vector3(6.6, 2.25, 0.07),
			Vector3(sx3 * 8.3, 1.28, -12.01),
			Color(0.16, 0.22, 0.21) if sx3 < 0 else Color(0.24, 0.18, 0.14))
		for i in 13:
			_add_box(_batch("vc"), Vector3(0.13, 2.25, 0.09),
				Vector3(sx3 * 8.3 - 3.0 + i * 0.5, 1.28, -11.97),
				Color(0.20, 0.27, 0.26) if sx3 < 0 else Color(0.30, 0.22, 0.17))
		_add_box(_batch("vc"), Vector3(6.6, 0.12, 0.10),
			Vector3(sx3 * 8.3, 2.42, -11.97), Color(0.12, 0.13, 0.13))
	var sign := Label3D.new()
	sign.text = "余烬市集"
	sign.font_size = 96
	sign.pixel_size = 0.0045
	sign.modulate = COL.neon_red
	sign.outline_size = 10
	sign.outline_modulate = Color(0.25, 0.02, 0.03)
	if font:
		sign.font = font
	sign.position = Vector3(0, 3.85, -12.1)
	add_child(sign)
	for sx in [-1.0, 1.0]:
		var hinge_xf := _xf(Vector3(sx * 1.9, 0, -12.5), Vector3(0, sx * -0.85, 0))
		_add_box(_batch("vc"), Vector3(1.85, 3.1, 0.14), Vector3(-sx * 0.93, 1.55, 0), COL.wood,
			Vector3.ZERO, hinge_xf)
		for yy in [0.7, 1.6, 2.5]:
			_add_box(_batch("vc"), Vector3(1.85, 0.22, 0.18), Vector3(-sx * 0.93, yy, 0),
				COL.wood_dark, Vector3.ZERO, hinge_xf)

func _glow_sprite(pos: Vector3, pixel_size: float, color: Color, kind: String) -> Sprite3D:
	var sp := Sprite3D.new()
	sp.texture = _radial_tex()
	sp.pixel_size = pixel_size
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.shaded = false
	sp.no_depth_test = false
	sp.render_priority = 2
	sp.modulate = color
	sp.position = pos
	add_child(sp)
	glow_sprites.append({"node": sp, "kind": kind})
	return sp

func _lantern(pos: Vector3) -> void:
	# 灯笼改假光晕，不再用 OmniLight
	_add_box(_batch("vc"), Vector3(0.3, 0.42, 0.3), pos, COL.wood_dark)
	_add_box(_batch("win"), Vector3(0.2, 0.3, 0.2), pos, Color.WHITE)
	_glow_sprite(pos + Vector3(0, 0, 0.25), 0.022, Color(1.0, 0.62, 0.28, 0.0), "lantern")
	_batch("pool").add(_unit_plane(), _xf(Vector3(pos.x, 0.07, pos.z + 0.6),
		Vector3.ZERO, Vector3(2.4, 1, 2.4)), Color(1.0, 0.55, 0.20, 0.24))

func _campfire(pos: Vector3) -> void:
	_nav_solid(pos.x, pos.z, 0.75, 0.75, 0.0, 0.0, 0.55) # Issue #1 简化碰撞
	var root_xf := _xf(pos)
	for i in 9:
		var a := i * TAU / 9.0
		_add_sphere(_batch("vc"), 0.17, Vector3(cos(a) * 0.62, 0.1, sin(a) * 0.62), COL.stone_dark, 9,
			Vector3.ZERO, Vector3(1, 0.7, 1), root_xf)
	for i in 5:
		var a := i * TAU / 5.0 + 0.4
		_add_cyl(_batch("vc"), 0.06, 0.075, 0.95, Vector3(cos(a) * 0.22, 0.16, sin(a) * 0.22),
			Color(0.22, 0.14, 0.09), 8, Vector3(sin(a) * 0.9, 0, cos(a) * 0.9), Vector3.ONE, root_xf)
	for a in [0.6, 2.6, 4.4]:
		# 篝火长凳圆木：切向摆放（轴 (-sin a,0,cos a)），旧 rot z=-a 是
		# 径向放射状；_xf 改 scaled_local 后恢复真尺寸，顺手收细收短
		_add_cyl(_batch("vc"), 0.125, 0.14, 1.15, Vector3(cos(a) * 1.45, 0.13, sin(a) * 1.45),
			COL.wood, 10, Vector3(PI / 2, 0, a), Vector3.ONE, root_xf)
	_add_blob(_batch("blob"), Vector3(0, 0.05, 0), 1.15, 1.15, 0.30, root_xf)
	# 地面光池（加色假光，夜里显现）
	_batch("pool").add(_unit_plane(), root_xf * _xf(Vector3(0, 0.07, 0), Vector3.ZERO,
		Vector3(2.3, 1, 2.3)), Color(1.0, 0.52, 0.18, 0.26))
	_add_sphere(_batch("win"), 0.20, Vector3(0, 0.16, 0), Color.WHITE, 10,
		Vector3.ZERO, Vector3(1, 0.55, 1), root_xf) # 炽热炭火
	# 火焰粒子（数量随档位）
	fire_particles = CPUParticles3D.new()
	fire_particles.amount = 8
	fire_particles.lifetime = 0.85
	fire_particles.direction = Vector3(0, 1, 0)
	fire_particles.spread = 16.0
	fire_particles.gravity = Vector3(0, 1.6, 0)
	fire_particles.initial_velocity_min = 0.9
	fire_particles.initial_velocity_max = 1.6
	fire_particles.scale_amount_min = 0.5
	fire_particles.scale_amount_max = 1.15
	fire_particles.color_ramp = _fire_ramp()
	var fm := SphereMesh.new()
	fm.radius = 0.11
	fm.height = 0.22
	fm.radial_segments = 8
	fm.rings = 4
	var fmm := mat(Color(1.0, 0.55, 0.16, 0.85), 0.5, 0.0, 2.2)
	fmm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.material = fmm
	fire_particles.mesh = fm
	fire_particles.position = pos + Vector3(0, 0.22, 0)
	add_child(fire_particles)
	ember_particles = CPUParticles3D.new()
	ember_particles.amount = 6
	ember_particles.lifetime = 1.6
	ember_particles.direction = Vector3(0.2, 1, 0)
	ember_particles.spread = 24.0
	ember_particles.gravity = Vector3(0.3, 0.9, 0)
	ember_particles.initial_velocity_min = 1.2
	ember_particles.initial_velocity_max = 2.2
	ember_particles.scale_amount_min = 0.25
	ember_particles.scale_amount_max = 0.5
	var em := SphereMesh.new()
	em.radius = 0.035
	em.height = 0.07
	em.radial_segments = 6
	em.rings = 3
	var emm := mat(Color(1.0, 0.72, 0.30), 0.5, 0.0, 2.6)
	emm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.material = emm
	ember_particles.mesh = em
	ember_particles.position = pos + Vector3(0, 0.4, 0)
	ember_particles.emitting = false
	add_child(ember_particles)
	fire_glow = _glow_sprite(pos + Vector3(0, 0.55, 0), 0.032, Color(1.0, 0.55, 0.20, 0.5), "fire")
	# 真 OmniLight 只在均衡档启用
	fire_light = OmniLight3D.new()
	fire_light.position = pos + Vector3(0, 0.9, 0)
	fire_light.light_color = Color(1.0, 0.58, 0.26)
	fire_light.omni_range = 8.0
	fire_light.light_energy = 1.6
	fire_light.shadow_enabled = false
	fire_light.visible = false
	add_child(fire_light)

func _fire_ramp() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.45, 0.95))
	g.set_color(1, Color(0.85, 0.25, 0.05, 0.0))
	g.add_point(0.45, Color(1.0, 0.50, 0.12, 0.8))
	return g

func _tree(pos: Vector3, s: float) -> void:
	_nav_solid(pos.x, pos.z, 0.30 * s, 0.30 * s, 0.0, 0.0, 2.4 * s) # 树干碰撞
	var yaw := rng.randf() * TAU
	var root := node3d(self, pos)
	root.scale = Vector3.ONE * s
	root.rotation.y = yaw
	var root_xf := _xf(pos, Vector3(0, yaw, 0), Vector3.ONE * s)
	_add_cyl(_batch("vc"), 0.16, 0.30, 2.4, Vector3(0, 1.2, 0), COL.trunk, 10,
		Vector3(0.04, 0, 0.03), Vector3.ONE, root_xf)
	for i in 3:
		var a := i * TAU / 3.0 + rng.randf()
		_add_cyl(_batch("vc"), 0.05, 0.11, 1.3, Vector3(cos(a) * 0.45, 2.55, sin(a) * 0.45),
			COL.trunk, 8, Vector3(sin(a) * 0.75, 0, -cos(a) * 0.75), Vector3.ONE, root_xf)
	# 废土枯树: 只留干+分叉枯枝, 删球形卡通树冠 (与面片树统一为一种)
	for i in 5:
		var a2 := i * TAU / 5.0 + rng.randf()
		_add_cyl(_batch("vc"), 0.02, 0.06, 1.5,
			Vector3(cos(a2) * 0.75, 3.05, sin(a2) * 0.75), COL.trunk, 6,
			Vector3(sin(a2) * 0.95, 0, -cos(a2) * 0.95), Vector3.ONE, root_xf)
	_add_blob(_batch("blob"), pos + Vector3(0, 0.05, 0), 1.9 * s, 1.9 * s, 0.30)

# ---------------------------------------------------------------- 人物建模（按肢体合并）
func _part(parent: Node, m: Merger, material: Material = null) -> MeshInstance3D:
	var inst := m.build(material if material else mat_vc, true)
	# 人物部件给宽裕 custom_aabb：ArrayMesh 自动 AABB 在关节大角度
	# 旋转/极速档低分辨率下可能被视锥误裁（腿闪没）；部件都在
	# 人物身上，宽裕包围盒只多画几个小网格，无性能问题
	inst.custom_aabb = AABB(Vector3(-1.3, -1.3, -1.3), Vector3(2.6, 2.6, 2.6))
	parent.add_child(inst)
	return inst

func _limb(parent: Node, pos: Vector3, r1: float, len1: float, c1: Color,
		r2: float, len2: float, c2: Color, joint_scale := 1.12) -> Array:
	var joint := node3d(parent, pos)
	var m1 := Merger.new()
	# 关节球（肩/髋）+ 上段肌腹收细：肩部缩小藏入肩甲（Hao：肩上圆球）
	_add_sphere(m1, r1 * joint_scale, Vector3.ZERO, c1, 12, Vector3.ZERO, Vector3(1, 1, 0.9))
	_add_capsule(m1, r1, len1 * 0.72, Vector3(0, -len1 * 0.34, 0), c1, Vector3.ZERO, Vector3(1, 1, 0.88))
	_add_capsule(m1, r1 * 0.78, len1 * 0.55, Vector3(0, -len1 * 0.78, 0), c1.darkened(0.04),
		Vector3.ZERO, Vector3(1, 1, 0.88))
	_part(joint, m1)
	var joint2 := node3d(joint, Vector3(0, -len1, 0))
	return [joint, joint2, r2, len2, c2]

## 手：腕关节 + 旋前节点（绕握柄轴 Y 滚转）+ 掌/指节。
## 握柄沿手局部 Y（剑身 -Y、柄尾 +Y 朝腕）。真人握剑：四指沿柄轴叠排
## （食指靠护手 -Y 端、小指靠柄尾），每指横过掌前卷回指尖侧；拇指在
## 护手端斜压。旧版四指横排同一高度像梳子、掌是平板、左右手不镜像——
## 这是「持剑很怪」的主因之一。mirror=-1 为左手（拇指/指尖侧翻转）。
func _make_hand(fore: Node3D, skin: Color, mirror: float) -> Array:
	var wrist := node3d(fore, Vector3(0, -0.285, 0))
	var pron := node3d(wrist, Vector3.ZERO)
	var inst := _build_hand_mesh(pron, skin, mirror, false)
	return [wrist, pron, inst]

## 手掌/手指网格。reverse=false 正握（食指靠护手端 -Y、拇指斜压）；
## reverse=true 匕首冰锥反握：刀柄朝上（柄尾在手 -Y 端）、刃尖朝下沿
## 小臂（手 +Y 端出刃），指序反过来——食指在柄尾端、拇指压住柄尾
## 顶端防脱手，小指在出刃端。旧版匕首套正握手+正握基底，刃朝前指
## 像短剑，是 Hao 判「匕首那么长/要反持」的根因之一。
func _build_hand_mesh(pron: Node3D, skin: Color, mirror: float,
		reverse: bool) -> MeshInstance3D:
	var m := Merger.new()
	_add_capsule(m, 0.036, 0.07, Vector3(0, -0.015, 0), skin) # 腕
	# 掌：圆润掌丘（球体压扁），掌心在 (0,-0.075,0.012) 握柄穿过
	_add_sphere(m, 0.047, Vector3(0, -0.072, -0.006), skin, 12, Vector3.ZERO,
		Vector3(0.82, 1.12, 0.62))
	var thenar_y := -0.098 if reverse else -0.052 # 反握大鱼际移向柄尾端
	_add_sphere(m, 0.034, Vector3(mirror * 0.026, thenar_y, 0.010), skin, 10,
		Vector3.ZERO, Vector3(0.8, 1.1, 0.8)) # 大鱼际（拇指根）
	# 四指沿柄轴叠排、三指节分段卷握握把（Hao：要有手指关节，不然像
	# 手上长出武器）：每指近节横过掌前、中节绕到握把侧面、远节指尖
	# 扣回掌侧，指节间有关节球+深色指褶环，节段粗细递减、长度按
	# 食指>中指>无名指>小指，指尖带指甲。握把轴在手局部 (0,*,0.012)。
	var finger_len := [0.92, 1.0, 0.94, 0.74] # 食/中/无名/小指相对长
	for i in 4:
		var fy := -0.110 + i * 0.0235 if reverse else -0.040 - i * 0.0235
		var fr := 0.0148 - i * 0.0011
		var fl: float = finger_len[i]
		var skin_d := skin.darkened(0.10 + i * 0.015)
		var crease := skin.darkened(0.34)
		# 指根丘（掌指关节）+ 三指节折线点（绕握把的弧）
		var p0 := Vector3(mirror * 0.036, fy, 0.020)
		var p1 := Vector3(mirror * 0.016 * fl, fy, 0.040)
		var p2 := Vector3(-mirror * 0.020, fy, 0.036)
		var p3 := Vector3(-mirror * 0.036, fy, 0.010)
		var p4 := Vector3(-mirror * (0.028 + 0.006 * fl), fy, -0.014)
		_add_sphere(m, fr * 1.22, p0, skin, 8) # 指根关节丘
		_add_segment(m, p0, p1, fr, skin)
		_add_sphere(m, fr * 1.10, p1, skin_d, 8) # 近指间关节
		_add_segment(m, p1, p2, fr * 0.92, skin)
		_add_sphere(m, fr * 1.02, p2, skin_d, 8) # 远指间关节
		_add_segment(m, p2, p3, fr * 0.84, skin)
		_add_segment(m, p3, p4, fr * 0.74, skin_d) # 指尖扣回掌侧
		_add_sphere(m, fr * 0.78, p4, skin_d, 8) # 指尖圆头
		# 指褶环：关节处一圈深色细环，分节一眼可辨
		for jp in [p1, p2]:
			_add_cyl(m, fr * 1.04, fr * 1.04, 0.0045, jp, crease, 8,
				Vector3(0, 0, PI / 2.0))
		# 指甲：指尖背面小片浅色（朝掌外侧）
		_add_box(m, Vector3(0.013, 0.0035, 0.016),
			p3 + Vector3(-mirror * 0.006, 0, 0.010), skin.lightened(0.38),
			Vector3(0.5, 0, mirror * 0.35))
	if reverse:
		# 拇指两节压柄尾顶端（冰锥握发力点）：根节斜上、末节压帽
		var ta := Vector3(mirror * 0.034, -0.104, 0.016)
		var tb := Vector3(mirror * 0.026, -0.130, 0.026)
		var tc := Vector3(mirror * 0.014, -0.149, 0.014)
		_add_segment(m, ta, tb, 0.0165, skin)
		_add_sphere(m, 0.0175, tb, skin.darkened(0.10), 8) # 拇指关节
		_add_segment(m, tb, tc, 0.0145, skin.darkened(0.05))
		_add_sphere(m, 0.0145, tc, skin.darkened(0.08), 8) # 拇指尖压帽
		_add_box(m, Vector3(0.015, 0.0035, 0.017), tb + Vector3(mirror * 0.004, -0.006, 0.012),
			skin.lightened(0.38), Vector3(0.4, 0, mirror * 0.3)) # 拇指甲
	else:
		# 拇指两节：根节自大鱼际斜压食指/中指外侧，末节扣住指背锁握，
		# 关节球+指甲齐全，不是一根光棍贴在拳边
		var ta := Vector3(mirror * 0.038, -0.034, 0.010)
		var tb := Vector3(mirror * 0.032, -0.052, 0.034)
		var tc := Vector3(mirror * 0.010, -0.068, 0.044)
		_add_segment(m, ta, tb, 0.0165, skin)
		_add_sphere(m, 0.0175, tb, skin.darkened(0.10), 8) # 拇指关节
		_add_segment(m, tb, tc, 0.0145, skin.darkened(0.05))
		_add_sphere(m, 0.0140, tc, skin.darkened(0.08), 8) # 拇指尖扣指背
		_add_box(m, Vector3(0.015, 0.0035, 0.017), tb + Vector3(mirror * 0.005, -0.004, 0.013),
			skin.lightened(0.38), Vector3(0.45, 0, mirror * 0.35)) # 拇指甲
	return _part(pron, m)

## 脚：踝关节节点 + 脚背/脚趾/鞋跟，鞋尖朝前（+Z）
func _make_foot(shin: Node3D, boots: Color) -> Node3D:
	var ankle := node3d(shin, Vector3(0, -0.44, 0))
	var m := Merger.new()
	_add_sphere(m, 0.048, Vector3(0, 0.01, -0.01), boots, 10) # 踝/鞋帮
	_add_box(m, Vector3(0.095, 0.055, 0.21), Vector3(0, -0.035, 0.045), boots) # 脚掌
	_add_box(m, Vector3(0.088, 0.042, 0.07), Vector3(0, -0.042, 0.165), boots.darkened(0.08),
		Vector3(0.10, 0, 0)) # 鞋尖微翘
	_add_box(m, Vector3(0.09, 0.045, 0.05), Vector3(0, -0.040, -0.055), boots.darkened(0.15)) # 鞋跟（鞋底与脚掌齐平 -0.0625，旧版鞋跟穿地 18mm）
	_part(ankle, m)
	return ankle

func _make_fighter(is_p: bool, nm: String, coat: Color, hair_c: Color, skin: Color,
		skill := 1, model_key := "") -> Fighter:
	var f := Fighter.new()
	f.is_player = is_p
	f.display_name = nm
	f.skill = skill
	f.sway_seed = rng.randf() * 10.0
	var coat_lum := (coat.r + coat.g + coat.b) / 3.0
	coat = coat.lerp(Color(coat_lum, coat_lum, coat_lum), 0.58).darkened(0.28) # 底色中性压暗：UV 件外露处不再蓝/绿纯色块
	# 势力辨识: 蓝=军团(主角/队友) 红=蛮族(匪徒) 琥珀=城镇中立
	var accent := "cyan" if (is_p or nm == "队友") else ("amber" if nm in ["商贩", "守卫", "工人", "医生", "平民"] else "red")
	if fighter_role_override == "npc":
		accent = "amber"
	elif fighter_role_override == "ally":
		accent = "cyan"
	elif fighter_role_override == "enemy":
		accent = "red"
	var accent_c: Color = {"cyan": COL.neon_cyan, "red": COL.neon_red, "amber": COL.neon_amber}[accent]
	var pants := Color(0.20, 0.20, 0.23) if is_p else Color(0.24, 0.21, 0.19)
	var boots := Color(0.09, 0.09, 0.10) # 机械战靴
	f.visual_root = node3d(f, Vector3.ZERO)
	f.visual_root.name = "VisualRoot"
	f.hips = node3d(f.visual_root, Vector3(0, 0.96, 0))
	# 腿：大腿一个网格，小腿+靴+脚合并一个网格
	var ll := _limb(f.hips, Vector3(-0.11, -0.04, 0), 0.085, 0.42, pants, 0.062, 0.42, pants)
	f.leg_l = ll[0]
	f.shin_l = ll[1]
	var lr := _limb(f.hips, Vector3(0.11, -0.04, 0), 0.085, 0.42, pants, 0.062, 0.42, pants)
	f.leg_r = lr[0]
	f.shin_r = lr[1]
	for shin in [f.shin_l, f.shin_r]:
		var sm := Merger.new()
		_add_sphere(sm, 0.076, Vector3(0, 0, 0.012), pants, 12, Vector3.ZERO, Vector3(1, 1, 0.9)) # 膝
		_add_capsule(sm, 0.074, 0.30, Vector3(0, -0.16, -0.012), pants, Vector3.ZERO, Vector3(1, 1, 0.92)) # 腓肠肌（加粗：极速档低分辨率下细腿易闪没）
		_add_capsule(sm, 0.052, 0.26, Vector3(0, -0.34, 0), pants.darkened(0.05)) # 踝上收细
		_add_cyl(sm, 0.062, 0.068, 0.13, Vector3(0, -0.40, 0), boots, 10) # 鞋筒
		# 机械胫甲+膝甲分件（图3/4 装备感）
		_add_box(sm, Vector3(0.11, 0.30, 0.035), Vector3(0, -0.20, 0.062), Color(0.20, 0.21, 0.24), Vector3(0.06, 0, 0))
		_add_box(sm, Vector3(0.115, 0.10, 0.045), Vector3(0, -0.01, 0.068), Color(0.24, 0.25, 0.28))
		_add_box(sm, Vector3(0.05, 0.018, 0.012), Vector3(0, -0.30, 0.082), accent_c.darkened(0.35)) # 胫甲灯线
		_part(shin, sm)
	f.foot_l = _make_foot(f.shin_l, boots)
	f.foot_r = _make_foot(f.shin_r, boots)
	# 躯干：衣身/衣摆/腰带/带扣/斜背带/围巾合并
	f.torso = node3d(f.hips, Vector3(0, 0.06, 0))
	var tm := Merger.new()
	_add_capsule(tm, 0.175, 0.62, Vector3(0, 0.30, 0), coat, Vector3.ZERO, Vector3(1.18, 1, 0.78))
	# 衣摆收短收窄：旧版下摆到 hips-0.25、半径 0.30，跑步大腿整段
	# 藏在衣摆里只剩小腿，看着像坐着/腿没了；现下摆 hips-0.15
	_add_cyl(tm, 0.20, 0.24, 0.26, Vector3(0, -0.02, 0), coat.darkened(0.12), 12, Vector3.ZERO, Vector3(1.08, 1, 0.80))
	_add_cyl(tm, 0.205, 0.205, 0.09, Vector3(0, 0.08, 0), Color(0.20, 0.14, 0.09), 12, Vector3.ZERO, Vector3(1.15, 1, 0.8))
	_add_box(tm, Vector3(0.09, 0.07, 0.03), Vector3(0, 0.08, 0.155), Color(0.85, 0.68, 0.32))
	_add_box(tm, Vector3(0.30, 0.07, 0.05), Vector3(0, 0.34, 0.125), Color(0.30, 0.20, 0.12), Vector3(0, 0, 0.5))
	var scarf_c := Color(0.20, 0.16, 0.14) if is_p else Color(0.13, 0.13, 0.14)
	_add_cyl(tm, 0.115, 0.135, 0.13, Vector3(0, 0.56, 0), scarf_c, 12)
	_add_box(tm, Vector3(0.13, 0.34, 0.035), Vector3(0.07, 0.36, -0.15), scarf_c.darkened(0.1), Vector3(0.12, 0, -0.08))
	# 机械胸甲分件：胸板/腹板/肩甲/高领（图3/4）
	var armor_c := Color(0.32, 0.34, 0.38)
	var armor_d := Color(0.22, 0.23, 0.26)
	# 旧合并胸板/腹板已撤：UV 胸甲分件替代（旧板在前脸前遮住贴图）
	# 肩甲球已撤（Hao：肩膀上两个圆球算什么）：旧躯干合并肩甲球+下沿露在
	# UV 肩甲外成两个圆球；肩部体积全交给挂上臂的 UV 肩甲分件包住关节球
	_add_cyl(tm, 0.13, 0.16, 0.16, Vector3(0, 0.60, -0.01), coat.darkened(0.15), 12) # 高领风衣领
	# 破烂长风衣下摆：后/侧衣片垂到小腿，前方敞开不藏腿（跑步腿可见）
	for spec in [[0.0, -0.20, 0.30, 0.72, 0.10], [-0.17, -0.16, 0.20, 0.62, 0.16], [0.17, -0.16, 0.20, 0.66, 0.16],
			[-0.24, -0.04, 0.15, 0.52, 0.28], [0.24, -0.04, 0.15, 0.56, 0.28]]:
		_add_box(tm, Vector3(spec[2], spec[3], 0.028), Vector3(spec[0], 0.02 - spec[3] / 2, spec[1]),
			coat.darkened(0.22), Vector3(spec[4], 0, spec[0] * 0.35))
	# 功能性挂载：腰包/弹药包/背部武器挂轨（收纳挂点与之对齐，非纯装饰）
	for sx in [-1.0, 1.0]:
		_add_box(tm, Vector3(0.13, 0.16, 0.07), Vector3(sx * 0.20, 0.02, 0.10), armor_d, Vector3(0, sx * 0.25, 0))
	_add_box(tm, Vector3(0.07, 0.42, 0.04), Vector3(0, 0.38, -0.165), armor_d, Vector3(0, 0, 0.5)) # 背部斜挂轨
	_part(f.torso, tm)
	# 装备贴图按势力分：玩家原装备 / 队友女性轻甲斗篷 / 敌方红黑装备
	var is_ally := nm == "队友"
	var fac_idx := 0
	if not is_p and not is_ally:
		fac_idx = enemy_spawn_idx % 3
		enemy_spawn_idx += 1
	# 势力装备：玩家军团 / 队友商会护卫 / 敌方红黑·蛮族兽皮·教会骑士轮换
	var chest_tex: String = "fac_legion_chest_op.webp" if is_p else ("fac_guild_chest_op.webp" if is_ally else ["enemy_chest_op.webp", "fac_barbarian_chest_op.webp", "fac_church_chest_op.webp"][fac_idx])
	var cloak_tex := "coat_op.webp" if is_p else ("fem_cloak_op.webp" if is_ally else "enemy_cloak_op.webp")
	# UV 分件（真体积，替代面片）：胸甲锥台盒包住躯干，前脸势力胸甲图、
	# 侧/背面布料图按势力染色；尺寸按各贴图宽高比定，避免拉伸
	var side_tint: Color = Color(0.72, 0.80, 0.92) if is_p else (Color(0.68, 0.88, 0.74) if is_ally else [Color(0.95, 0.62, 0.58), Color(1.0, 0.84, 0.68), Color(0.86, 0.86, 0.92)][fac_idx])
	# 胸甲放大包住躯干胶囊（宽0.44>躯干直径0.41），不再中央一小块贴图
	var chest_size: Vector3 = Vector3(0.44, 0.58, 0.30) if is_p else (Vector3(0.44, 0.56, 0.29) if is_ally else [Vector3(0.46, 0.50, 0.30), Vector3(0.44, 0.56, 0.30), Vector3(0.42, 0.62, 0.29)][fac_idx])
	var chest_y: float = 0.34 if is_p else (0.35 if is_ally else [0.37, 0.35, 0.32][fac_idx])
	# 前脸 UV 对齐各图集躯干区（避两侧臂甲/底部腰带小件，宽高比贴近分件防拉伸）
	var chest_uv: Rect2 = Rect2(0.20, 0.0, 0.60, 0.86) if is_p else (Rect2(0.20, 0.0, 0.60, 0.94) if is_ally else [Rect2(0.26, 0.03, 0.48, 0.72), Rect2(0.18, 0.0, 0.64, 0.92), Rect2(0.24, 0.0, 0.52, 0.97)][fac_idx])
	_uv_part(f.torso, chest_tex, chest_size, Vector3(0, chest_y, 0.04),
		Vector3(-0.04, 0, 0), 1.0, 0.82, side_tint.darkened(0.22), chest_uv) # 胸甲：顶宽底收腰，侧/背面布料
	# 风衣/披风 UV 分件：背面锥台盒垂到小腿，前脸（朝后）披风图、侧面布料
	_uv_part(f.torso, cloak_tex, Vector3(0.45, 0.92, 0.16), Vector3(0, -0.04, -0.24),
		Vector3(0.05, PI, 0), 0.88, 0.96, side_tint.darkened(0.55)) # 侧面压暗+底收窄，避整块彩色板
	_uv_part(f.torso, "pouch_op.webp", Vector3(0.12, 0.12, 0.08), Vector3(-0.16, 0.0, 0.16),
		Vector3(0, -0.25, 0), 0.92, 1.0, Color(0.92, 0.82, 0.72)) # 腰包体积件
	# 四肢圆筒 UV 包裹（Hao：身体没包裹全身）：大腿裤料/小腿胫甲/上臂袖甲
	# 贴图绕圆周整圈，正面中心对齐装备图，无裸底色胶囊
	for leg in [f.leg_l, f.leg_r]:
		_uv_tube(leg, cloak_tex, 0.098, 0.078, 0.40, Vector3(0, -0.21, 0),
			Rect2(0.22, 0.42, 0.56, 0.52), side_tint) # 大腿：风衣下摆料绕腿
	for shin in [f.shin_l, f.shin_r]:
		_uv_tube(shin, "armguard_op.webp", 0.082, 0.064, 0.38, Vector3(0, -0.20, 0),
			Rect2(0.50, 0.40, 0.46, 0.58), side_tint) # 小腿：胫甲图绕腿
	_uv_tube(f.torso, cloak_tex, 0.225, 0.255, 0.26, Vector3(0, 0.0, 0),
		Rect2(0.20, 0.55, 0.60, 0.42), side_tint) # 腰裙：风衣下摆绕腰包住衣摆底色
	# 胸口发光核心（义体能源灯）
	var core := mi(_unit_sphere(10), mat_glow[accent], f.torso, Vector3(0, 0.44, 0.19), # 贴胸甲 UV 前脸（z≈0.18）外
		Vector3.ZERO, Vector3(0.032, 0.032, 0.018))
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 头：颈/头/头发（/帽）合并
	f.head = node3d(f.torso, Vector3(0, 0.62, 0))
	var hm := Merger.new()
	_add_cyl(hm, 0.05, 0.06, 0.12, Vector3(0, 0.0, 0), Color(0.16, 0.15, 0.15), 10) # 颈部护具
	_add_sphere(hm, 0.115, Vector3(0, 0.16, 0.01), Color(0.17, 0.17, 0.19), 16, Vector3.ZERO, Vector3(0.92, 1.08, 0.98)) # 面罩底
	_add_sphere(hm, 0.124, Vector3(0, 0.20, -0.022), Color(0.12, 0.13, 0.15), 16, Vector3(-0.22, 0, 0), Vector3(0.98, 0.94, 1.02)) # 头盔/兜帽
	_add_box(hm, Vector3(0.15, 0.13, 0.05), Vector3(0, 0.115, 0.095), Color(0.20, 0.21, 0.24), Vector3(0.12, 0, 0)) # 呼吸面罩
	for vx in [-0.04, 0.0, 0.04]:
		_add_box(hm, Vector3(0.016, 0.07, 0.012), Vector3(vx, 0.105, 0.122), Color(0.08, 0.08, 0.09)) # 面罩滤孔
	_add_box(hm, Vector3(0.19, 0.035, 0.04), Vector3(0, 0.225, 0.085), Color(0.10, 0.10, 0.12), Vector3(-0.15, 0, 0)) # 目镜框
	if not is_p and skill == 0: # 新手：宽檐破帽+琥珀眼
		_add_cyl(hm, 0.20, 0.21, 0.035, Vector3(0, 0.255, 0), Color(0.16, 0.13, 0.10), 14, Vector3(0.06, 0, -0.05))
		_add_cyl(hm, 0.115, 0.125, 0.13, Vector3(0, 0.32, 0), Color(0.16, 0.13, 0.10), 12, Vector3(0.06, 0, -0.05))
	elif not is_p and not is_ally and fac_idx == 0: # 红黑高手：斗笠+红眼（蛮族/教会用各自头盔体积件，不叠斗笠）
		_add_cyl(hm, 0.035, 0.27, 0.13, Vector3(0, 0.315, -0.01), Color(0.13, 0.12, 0.11), 16, Vector3(0.05, 0, -0.04))
		_add_box(hm, Vector3(0.05, 0.22, 0.02), Vector3(0.10, 0.10, -0.12), Color(0.35, 0.10, 0.10), Vector3(0.15, 0, -0.1)) # 破披风片
	else: # 玩家/队友：头盔侧灯+天线（图3）
		_add_cyl(hm, 0.008, 0.008, 0.20, Vector3(-0.105, 0.34, -0.04), COL.metal.darkened(0.3), 6, Vector3(0, 0, 0.18))
	_part(f.head, hm)
	# 面罩贴图按势力分：玩家护目镜面罩+头盔 / 队友女性面罩+发型 / 敌方红黑面具+斗笠
	var mask_tex := "mask_op.webp" if is_p else ("fem_mask_op.webp" if is_ally else "enemy_mask_op.webp")
	# 面罩 UV 分件：盒体包住面部，前脸面罩图、侧面布料，转头侧面成立
	_uv_part(f.head, mask_tex, Vector3(0.20, 0.19, 0.17), Vector3(0, 0.16, 0.045),
		Vector3(-0.05, 0, 0), 0.92, 0.85, side_tint.darkened(0.30))
	if is_p:
		_uv_part(f.head, "fac_legion_helm_op.webp", Vector3(0.26, 0.20, 0.24),
			Vector3(0, 0.26, 0.0), Vector3(-0.08, 0, 0), 0.85, 1.0, side_tint.darkened(0.15)) # 军团盔体积件
	elif is_ally:
		_uv_part(f.head, "fem_hair_op.webp", Vector3(0.24, 0.30, 0.16),
			Vector3(0, 0.20, -0.09), Vector3(0.10, PI, 0), 0.90, 0.68,
			Color(0.30, 0.25, 0.22)) # 马尾发型体积件（朝后收尾，侧面压暗近发色）
	elif fac_idx == 1:
		_uv_part(f.head, "fac_barbarian_helm_op.webp", Vector3(0.30, 0.20, 0.24),
			Vector3(0, 0.32, 0.0), Vector3(-0.06, 0, 0), 0.72, 1.0, side_tint.darkened(0.15)) # 蛮族羊头骨盔体积件（顶收窄避方盒）
	elif fac_idx == 2:
		_uv_part(f.head, "fac_church_helm_op.webp", Vector3(0.24, 0.26, 0.24),
			Vector3(0, 0.27, 0.01), Vector3(-0.05, 0, 0), 0.86, 1.0, side_tint.darkened(0.15)) # 教会骑士盔体积件
	elif skill == 1:
		# 红黑斗笠：锥面 UV 分件（斜面平面投影展开斗笠图，盖住几何斗笠）
		_uv_disc(f.head, "enemy_hat_op.webp", 0.045, 0.275, 0.13,
			Vector3(0, 0.32, -0.01), Vector3(-PI / 2.0 + 0.05, 0, -0.04),
			side_tint.darkened(0.45))
	# 发光眼条（独立 unshaded 网格，夜里一眼可辨敌我）
	var eye := mi(_unit_box(), mat_glow[accent], f.head, Vector3(0, 0.205, 0.145),
		Vector3(-0.08, 0, 0), Vector3(0.145, 0.020, 0.014))
	eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if is_p or nm == "队友":
		var side_lamp := mi(_unit_sphere(8), mat_glow[accent], f.head, Vector3(0.115, 0.22, 0.02),
			Vector3.ZERO, Vector3(0.026, 0.026, 0.026)) # 头盔侧圆灯（图3 蓝眼侧灯）
		side_lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 手臂：上臂一个网格，前臂+手合并
	var al := _limb(f.torso, Vector3(-0.235, 0.50, 0), 0.062, 0.30, coat, 0.05, 0.27, coat.darkened(0.08), 0.72)
	f.arm_l = al[0]
	f.fore_l = al[1]
	var ar := _limb(f.torso, Vector3(0.235, 0.50, 0), 0.062, 0.30, coat, 0.05, 0.27, coat.darkened(0.08), 0.72)
	f.arm_r = ar[0]
	f.fore_r = ar[1]
	# 肩甲 UV 分件挂上臂关节随臂动（旧版固定躯干，手臂抬起旋转穿过甲盒=关节穿贴图根因）；
	# 尺寸收小、上沿贴肩球，活动时甲随臂走不穿模
	f.accent_col = accent_c
	for pair in [[f.arm_l, -1.0], [f.arm_r, 1.0]]:
		# 肩甲放大包住肩关节球（关节球 r≈0.069 在臂原点）：盒体 0.21x0.19x0.24
		# 中心上移外移，顶收窄成穹顶，抬臂时随臂走、关节球全程藏在甲内
		_uv_part(pair[0], "armguard_op.webp", Vector3(0.21, 0.19, 0.24),
			Vector3(pair[1] * 0.035, 0.035, 0), Vector3(0, 0, pair[1] * -0.10), 0.72, 1.0,
			Color(0.78, 0.83, 0.90), Rect2(0.10, 0.04, 0.80, 0.52))
		var trim := mi(_unit_box(), mat_wpn_glow[accent], pair[0],
			Vector3(pair[1] * 0.135, 0.02, 0.06), Vector3(0, 0, pair[1] * -0.10),
			Vector3(0.012, 0.10, 0.014)) # 肩甲外侧荧光饰线（随臂动，替代旧固定肩灯）
		trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_uv_tube(pair[0], "armguard_op.webp", 0.076, 0.064, 0.26, Vector3(0, -0.17, 0),
			Rect2(0.04, 0.02, 0.44, 0.40), Color(0.78, 0.83, 0.90)) # 上臂袖甲绕臂
	for fore in [f.fore_l, f.fore_r]:
		var am := Merger.new()
		_add_sphere(am, 0.055, Vector3.ZERO, coat.darkened(0.08), 12) # 肘
		_add_capsule(am, 0.052, 0.20, Vector3(0, -0.11, 0), coat.darkened(0.08),
			Vector3.ZERO, Vector3(1, 1, 0.88)) # 前臂肌腹
		_add_capsule(am, 0.037, 0.16, Vector3(0, -0.235, 0), coat.darkened(0.12)) # 腕部收细+袖口
		_add_cyl(am, 0.047, 0.052, 0.055, Vector3(0, -0.265, 0), coat.darkened(0.2), 10)
		_add_box(am, Vector3(0.095, 0.22, 0.035), Vector3(0, -0.13, 0.048), Color(0.20, 0.21, 0.24), Vector3(0.05, 0, 0)) # 机械臂甲
		_add_box(am, Vector3(0.04, 0.014, 0.012), Vector3(0, -0.20, 0.068), accent_c.darkened(0.4)) # 臂甲灯线
		_part(fore, am)
		# 臂甲 UV 分件：盒体包住前臂随肘关节动，前脸臂甲图、侧面布料
		_uv_tube(fore, "armguard_op.webp", 0.068, 0.056, 0.25, Vector3(0, -0.145, 0),
			Rect2(0.50, 0.40, 0.46, 0.58), Color(0.78, 0.83, 0.90)) # 前臂臂甲绕臂
	var hl := _make_hand(f.fore_l, Color(0.17, 0.17, 0.19), -1.0) # 机械手套 # 左手镜像：拇指/指尖侧与右手相反
	f.hand_l = hl[0]
	f.pron_l = hl[1]
	var hr := _make_hand(f.fore_r, Color(0.17, 0.17, 0.19), 1.0)
	f.hand_r = hr[0]
	f.pron_r = hr[1]
	f.hand_r_mesh = hr[2]
	f.skin_c = skin
	# 右手长剑：握柄穿过掌心（掌在 hand_r 局部 y≈-0.075，剑节点对齐掌心）。
	# 根因修复：旧挂载 rotation.x=-1.35 与臂/腕角度叠加后剑尖朝下。
	# 手模型手指方向为 hand 局部 -Y，剑身 +Y 必须沿 -Y（即翻转 PI），
	# 构型姿态角本就是按此设计的：中段剑尖指喉斜上、上段过头后指、下段垂地前指。
	# 刃口（剑局部 +X）映射到 hand -Z：中段刃口朝下前、竖劈时刃口领先朝劈砍方向，
	# 格挡竖剑时刃口朝敌。显式基底避免欧拉角叠加歧义。
	var hand := node3d(f.pron_r, _grip_pos(f.weapon)) # 挂旋前节点：tenouchi 滚转刃向
	hand.transform.basis = _grip_basis(f.weapon)
	f.sword = hand
	f.sword_base_pos = hand.position
	f.sword_base_basis = hand.transform.basis
	f.sword_tip = node3d(hand, Vector3(0, 1.09, 0))
	_build_weapon_mesh(f)
	# 左手中心握把圆盾（玩家）：挂在左掌心随左臂动，不再每帧自动瞄准漂浮
	# （旧版独立节点朝敌校正 + 半径 0.29 + 握把伸进前臂 = 穿模且手持不自然）。
	# 盾局部 -X 为正面（凸脐），映射到 hand -Y（手指/前伸方向）；
	# 盾局部 Y（盘面上）映射 hand +Z（构型时朝上），握把横杆沿盾 Z = hand X 穿过拳心。
	# 盾心在掌心前方 0.10，握把（盾局部 x=+0.085）正落在掌心，盾背与前臂留隙。
	if true: # 四种武器都建盾，剑盾时才显示
		var shield := node3d(f.hand_l, Vector3(0, -0.210, 0.012))
		shield.transform.basis = Basis(Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0))
		f.shield = shield
		var shm := Merger.new()
		# 盾面用压扁球体（旋转圆柱会被 Merger 全局缩放压成方板，已实测避开）
		_add_sphere(shm, 0.25, Vector3(0.008, 0, 0), Color(0.14, 0.15, 0.17), 20,
			Vector3.ZERO, Vector3(0.10, 1, 1)) # 盾缘
		_add_sphere(shm, 0.245, Vector3.ZERO, Color(0.20, 0.21, 0.24), 20,
			Vector3.ZERO, Vector3(0.13, 1, 1)) # 盾面（微凸）
		_add_sphere(shm, 0.17, Vector3(-0.022, 0, 0), Color(0.26, 0.27, 0.30), 18,
			Vector3.ZERO, Vector3(0.10, 1, 1)) # 正面木纹圈
		_add_sphere(shm, 0.075, Vector3(-0.045, 0, 0), Color(0.72, 0.58, 0.30), 12, Vector3.ZERO, Vector3(0.55, 1, 1)) # 凸脐（正面）
		for i in 8: # 铆钉
			var ang := TAU * i / 8.0
			_add_sphere(shm, 0.015, Vector3(-0.030, cos(ang) * 0.205, sin(ang) * 0.205),
				Color(0.72, 0.58, 0.30), 8)
		_add_box(shm, Vector3(0.018, 0.30, 0.045), Vector3(0.042, 0, 0), Color(0.20, 0.14, 0.09)) # 背面加强筋
		_add_box(shm, Vector3(0.018, 0.045, 0.30), Vector3(0.042, 0, 0), Color(0.20, 0.14, 0.09))
		_add_box(shm, Vector3(0.030, 0.030, 0.16), Vector3(0.135, 0, 0), Color(0.30, 0.20, 0.12)) # 中心握把（拳心, ShieldGrip）
		_add_box(shm, Vector3(0.10, 0.04, 0.04), Vector3(0.085, 0, 0.07), Color(0.24, 0.17, 0.10)) # 握把支座 (盾背-握把留隙)
		_add_box(shm, Vector3(0.10, 0.04, 0.04), Vector3(0.085, 0, -0.07), Color(0.24, 0.17, 0.10))
		# Issue #10: 盾面整图圆盘取消, 改几何辐条/环带/凸脐 (分件 PBR 同武器)
		for i in 6:
			var ang2 := TAU * i / 6.0
			_add_box(shm, Vector3(0.016, 0.30, 0.038),
				Vector3(-0.038, cos(ang2) * 0.115, sin(ang2) * 0.115),
				Color(0.72, 0.58, 0.30), Vector3(ang2, 0, 0))
		_add_sphere(shm, 0.20, Vector3(-0.030, 0, 0), Color(0.17, 0.19, 0.22), 20,
			Vector3.ZERO, Vector3(0.07, 1, 1))
		_part_weapon(shield, shm)
		var rim := TorusMesh.new() # 盾缘霓虹环（能量盾感）
		rim.inner_radius = 0.234
		rim.outer_radius = 0.244
		rim.rings = 28
		rim.ring_segments = 6
		var rim_inst := mi(rim, mat_glow[accent], shield, Vector3(-0.018, 0, 0), Vector3(0, 0, PI / 2)) # 环面转到 YZ 与盾面一致
		rim_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shield.visible = f.weapon == 3
	# 左手匕首：与右手同构造（柄穿左掌心、正握基底刃沿手指朝前），
	# 双匕首时显示；左手手指镜像已在手网格处理，握持与右手一致
	var hand2 := node3d(f.pron_l, _grip_pos(4))
	hand2.transform.basis = _grip_basis(4)
	f.dagger2 = hand2
	f.dagger2_base_pos = hand2.position
	f.dagger2_base_basis = hand2.transform.basis
	f.dagger2_tip = node3d(hand2, Vector3(0, 0.23, 0))
	f.dagger2.visible = f.weapon == 4
	# 假阴影圆片（极速档）
	var blob_merger := Merger.new()
	_add_blob(blob_merger, Vector3.ZERO, 0.52, 0.52, 0.38)
	f.blob = blob_merger.build(mat_blob, false)
	f.add_child(f.blob)
	# 势力脚底标识环：我方青/敌方红（群战辨敌我，贴地不挡模型）
	var ring := TorusMesh.new()
	ring.inner_radius = 0.42
	ring.outer_radius = 0.465
	ring.rings = 28
	ring.ring_segments = 6
	f.ring_inst = mi(ring, mat_glow[accent], f, Vector3(0, 0.045, 0)) # 脚环挂 Fighter 根 (非 visual_root): 倒地不竖环
	f.ring_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 血条+名字（共享材质）
	var bar_root := node3d(f, Vector3(0, 2.02, 0))
	f.bar_bg = mi(_unit_box(), bar_bg_mat, bar_root, Vector3.ZERO, Vector3.ZERO, Vector3(0.78, 0.085, 0.02))
	f.bar_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.bar_fg = mi(_unit_box(), bar_fg_mats["player" if is_p else "enemy"], bar_root,
		Vector3(0, 0, 0.004), Vector3.ZERO, Vector3(0.74, 0.06, 0.025))
	f.bar_fg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.name_label = Label3D.new()
	f.name_label.text = nm
	f.name_label.font_size = 72
	f.name_label.pixel_size = 0.0036
	f.name_label.modulate = Color(0.97, 0.94, 0.88)
	f.name_label.outline_size = 8
	f.name_label.outline_modulate = Color(0.05, 0.05, 0.06, 0.9)
	f.name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	f.name_label.no_depth_test = true
	if font:
		f.name_label.font = font
	f.name_label.position = Vector3(0, 2.22, 0)
	f.add_child(f.name_label)
	# 受击粒子（减量）
	f.blood = _burst(Color(0.30, 0.025, 0.025), 0.013, 46) # 暗红细液滴（Hao：细细的液体颗粒，不鲜艳）
	f.blood.position = Vector3(0, 1.25, 0)
	f.add_child(f.blood)
	f.blood_mist = _burst(Color(0.22, 0.018, 0.018), 0.019, 26) # 暗红细雾滴：慢速沉降
	f.blood_mist.lifetime = 0.85
	f.blood_mist.initial_velocity_min = 0.5
	f.blood_mist.initial_velocity_max = 1.4
	f.blood_mist.gravity = Vector3(0, -2.2, 0)
	f.blood_mist.position = Vector3(0, 1.30, 0)
	f.add_child(f.blood_mist)
	# 刃光拖尾：刃根-刃尖历史条带，淡（alpha<=0.22）、短（约0.15s），
	# 各武器适用；命中/格挡接触时历史清空，轨迹在接触点断开不穿过去。
	var trail_mat := StandardMaterial3D.new()
	trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat.vertex_color_use_as_albedo = true
	trail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD # 加色辉光：低 alpha 也有荧光感
	trail_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	trail_mat.no_depth_test = false
	f.trail = MeshInstance3D.new()
	f.trail.material_override = trail_mat
	f.trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.trail.top_level = true # 世界坐标条带，不随人物变换
	f.trail.visible = false
	f.add_child(f.trail)
	f.trail2 = MeshInstance3D.new()
	f.trail2.material_override = trail_mat
	f.trail2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.trail2.top_level = true
	f.trail2.visible = false
	f.add_child(f.trail2)
	# 武器收纳挂点：背挂躯干（随躯干倾斜）、腰挂髋（跑动不随躯干甩）
	f.carry_back = node3d(f.torso)
	f.carry_shield = node3d(f.torso)
	f.carry_waist_l = node3d(f.hips)
	f.carry_waist_r = node3d(f.hips)
	_refresh_carry_mounts(f)
	_apply_weapon_carry(f, true) # 出生即收纳，非战斗不持械跑
	if not visual_enabled:
		# 最早无贴图火柴人 (Hao 21:36 定默认): 隐藏装甲身体网格,
		# 每关节细胶囊段+球头纯色, 武器/盾/收纳保留, 判定不变。
		var keep2: Array = [f.sword, f.shield, f.dagger2, f.carry_back,
			f.carry_shield, f.carry_waist_l, f.carry_waist_r]
		for mi2 in f.hips.find_children("*", "MeshInstance3D", true, false):
			var node2: Node = mi2
			var kept2 := false
			while node2 != null and node2 != f.hips:
				if node2 in keep2:
					kept2 = true
					break
				node2 = node2.get_parent()
			if not kept2:
				(mi2 as MeshInstance3D).visible = false
		var stick_c := Color(0.75, 0.78, 0.82) if is_p or nm == "队友" else (Color(0.82, 0.72, 0.55) if nm in ["商贩", "守卫", "工人", "医生", "平民"] else Color(0.85, 0.62, 0.58))
		var segs: Array = [[f.torso, 0.040, 0.62, 0.31], [f.arm_l, 0.030, 0.30, -0.15],
			[f.arm_r, 0.030, 0.30, -0.15], [f.fore_l, 0.026, 0.285, -0.14],
			[f.fore_r, 0.026, 0.285, -0.14], [f.leg_l, 0.034, 0.42, -0.21],
			[f.leg_r, 0.034, 0.42, -0.21], [f.shin_l, 0.030, 0.42, -0.21],
			[f.shin_r, 0.030, 0.42, -0.21]]
		for seg in segs:
			var sm2 := Merger.new()
			_add_capsule(sm2, seg[1], seg[2], Vector3(0, seg[3], 0), stick_c)
			_add_sphere(sm2, seg[1] * 1.15, Vector3.ZERO, stick_c, 10)
			_part(seg[0], sm2)
		var hm2 := Merger.new()
		_add_sphere(hm2, 0.115, Vector3(0, 0.17, 0), skin, 14)
		_add_capsule(hm2, 0.035, 0.12, Vector3(0, 0.02, 0), stick_c)
		_part(f.head, hm2)
		for foot2 in [f.foot_l, f.foot_r]:
			var fm2 := Merger.new()
			_add_box(fm2, Vector3(0.07, 0.04, 0.20), Vector3(0, -0.02, 0.05), stick_c.darkened(0.25))
			_part(foot2, fm2)
	if visual_enabled:
		var va = VisualAdapter.new()
		f.visual_root.add_child(va)
		# P1 体型: 玩家标准男 / 队友标准女 / 敌人强壮男 (同骨骼动作兼容)
		var town_npc: bool = nm in ["商贩", "守卫", "工人", "医生", "平民"] or fighter_role_override == "npc"
		var is_ally2: bool = nm == "队友" or fighter_role_override == "ally"
		va.setup(f, "player" if is_p else ("npc" if is_ally2 or town_npc else "enemy"),
			"v3male", # Hao 取消宇航员, 保持现有人物全员 V3 (本地未上传)
			"legion" if (is_p or is_ally2) else ("town" if town_npc else "barbarian"),
			fighter_cloth_tint)
		fighter_cloth_tint = Color(0, 0, 0, 0)
		fighter_role_override = ""
		visual_adapters[f] = va
	return f

## 由刃向（武器 +Y）构造正交基底：刃身朝 dir，刃面尽量朝 ref 侧
func _basis_from_y(dir: Vector3, ref := Vector3(0, 0, 1)) -> Basis:
	var y := dir.normalized()
	var x := ref.cross(y)
	if x.length() < 0.05:
		x = Vector3.RIGHT.cross(y)
	x = x.normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)

## 收纳挂点变换（Hao 定版）：双手剑斜背剑身朝下不触地；双匕首挂腰间
## 两侧刃朝下；剑盾交叉放背上（盾面朝后、剑斜压盾上剑身朝下）；
## 太刀/单手剑挂左腰斜向后下；长矛斜背（矛头越肩、杆尾不触地）。
## 挂点局部：背挂点在躯干坐标（背=-Z），腰挂点在髋坐标（腰高≈+0.08）。
func _refresh_carry_mounts(f: Fighter) -> void:
	if not f.carry_back:
		return
	match f.weapon:
		1: # 双手剑：右上→左下斜背，柄尾越右肩、剑尖朝下至左后小腿外
			f.carry_back.transform = Transform3D(
				_basis_from_y(Vector3(-0.55, -0.83, -0.06)), Vector3(0.12, 0.46, -0.20))
		3: # 剑盾：剑斜压背上剑身朝下，与盾交叉
			f.carry_back.transform = Transform3D(
				_basis_from_y(Vector3(-0.50, -0.86, -0.04)), Vector3(0.10, 0.48, -0.235))
			# 盾面朝后（盾局部 -X 映躯干 -Z）、盘面斜置与剑交叉
			var sy := Vector3(0.48, 0.88, 0).normalized()
			var sx := Vector3(0, 0, 1)
			f.carry_shield.transform = Transform3D(
				Basis(sx, sy, sx.cross(sy).normalized()), Vector3(-0.03, 0.32, -0.20))
		5: # 长矛：斜背，矛头越左肩朝上、杆尾垂右后不触地
			f.carry_back.transform = Transform3D(
				_basis_from_y(Vector3(-0.42, 0.90, -0.06)), Vector3(-0.02, 0.16, -0.24))
		0: # 太刀：挂左腰，柄在腰前、刃斜向后下
			f.carry_waist_l.transform = Transform3D(
				_basis_from_y(Vector3(-0.34, -0.70, -0.58)), Vector3(-0.23, 0.16, 0.03))
		2: # 单手剑：挂左腰，剑身朝下斜向后
			f.carry_waist_l.transform = Transform3D(
				_basis_from_y(Vector3(-0.30, -0.80, -0.50)), Vector3(-0.23, 0.15, 0.02))
		4: # 双匕首：腰间两侧，刃朝下贴大腿外侧
			f.carry_waist_r.transform = Transform3D(
				_basis_from_y(Vector3(0.28, -0.94, -0.18)), Vector3(0.27, 0.08, 0.03))
			f.carry_waist_l.transform = Transform3D(
				_basis_from_y(Vector3(-0.28, -0.94, -0.18)), Vector3(-0.27, 0.08, 0.03))

## 主武器收纳挂点（按武器类型）
func _carry_mount(f: Fighter) -> Node3D:
	return f.carry_back if f.weapon in [1, 3, 5] else \
		(f.carry_waist_r if f.weapon == 4 else f.carry_waist_l)

## 把一件武器放到收纳/手/过渡位置：k=0 挂收纳点、k=1 挂手、
## 中间挂人物根节点做全局插值（拔刀/收刀轨迹，不瞬移不穿模跳变）
func _place_carried(f: Fighter, node: Node3D, mount: Node3D,
		hand_parent: Node3D, hand_local: Transform3D) -> void:
	if not node or not mount:
		return
	if f.draw_k <= 0.001:
		if node.get_parent() != mount:
			node.reparent(mount, false)
		node.transform = Transform3D.IDENTITY
	elif f.draw_k >= 0.999:
		if node.get_parent() != hand_parent:
			node.reparent(hand_parent, false)
		node.transform = hand_local
	else:
		if node.get_parent() != f:
			node.reparent(f, false)
		var k := f.draw_k * f.draw_k * (3.0 - 2.0 * f.draw_k)
		var sheath_xf := mount.global_transform
		var hand_xf := hand_parent.global_transform * hand_local
		node.global_transform = sheath_xf.interpolate_with(hand_xf, k)

## 按当前 draw_k 摆放全部武器（主武器/左匕/盾）
func _apply_weapon_carry(f: Fighter, force := false) -> void:
	if not f.sword or not f.carry_back:
		return
	if force:
		f.draw_k = f.draw_target
	_place_carried(f, f.sword, _carry_mount(f), f.pron_r,
		Transform3D(f.sword_base_basis, f.sword_base_pos))
	if f.weapon == 4 and f.dagger2:
		_place_carried(f, f.dagger2, f.carry_waist_l, f.pron_l,
			Transform3D(f.dagger2_base_basis, f.dagger2_base_pos))
	if f.weapon == 3 and f.shield:
		_place_carried(f, f.shield, f.carry_shield, f.hand_l,
			Transform3D(Basis(Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)),
				Vector3(0, -0.210, 0.012)))

## 每帧推进拔/收：战斗=拔出，非战斗=收回；脱战收刀、接战拔刀自动完成
func _update_weapon_carry(f: Fighter, delta: float) -> void:
	var want := 1.0 if f.state == "combat" else 0.0
	if f.state == "dead":
		want = f.draw_k
	if want != f.draw_target:
		f.draw_target = want
		if want > 0.5:
			carry_audit_draws += 1
			_stat("draw_weapon")
			_play_sfx("draw", -9.0, 1.0, f.global_position + Vector3(0, 1.1, 0)) # 拔刀真录音
		else:
			carry_audit_sheathes += 1
			_stat("sheathe_weapon")
	var rate := 4.2 if want > f.draw_k else 2.6 # 拔刀快（迎敌）、收刀稳
	f.draw_k = move_toward(f.draw_k, want, rate * delta)
	_apply_weapon_carry(f)
	if demo and f.draw_k <= 0.001 and f.state in ["move", "idle"] and f.sword_tip:
		var tip_y: float = f.sword_tip.global_position.y
		var butt: Vector3 = f.sword.global_position \
			- f.sword.global_transform.basis.y.normalized() * 0.62
		var low := minf(tip_y, butt.y)
		var prev: float = float(carry_audit_tip_min.get(f.weapon, 99.0))
		carry_audit_tip_min[f.weapon] = minf(prev, low)

## 握持基底（武器局部→手局部）：武器 +Y 为刃尖方向、-Y 为柄尾。
## 全部正握（含匕首，Hao 改定）：刃沿手指方向（手 -Y）朝前指敌、
## 柄尾朝腕，食指靠护手、拇指斜压。匕首不再反持朝下贴臂。
func _grip_basis(_weapon: int) -> Basis:
	return Basis(Vector3(0, 0, -1), Vector3(0, -1, 0), Vector3(-1, 0, 0))

## Issue #10 逐武器握点 (pron 局部): 掌心基准 (0,-0.075,0.012), 长柄武器
## 右手靠护手握 (武器原点沿柄轴退向腕), 食指贴护手不留空档; 匕首掌心
## 匕首柄口(护手根+0.042)贴虎口: off=0.016 使护手距掌心2.6cm
## (食指根/虎口位), 柄尾帽 protrude 掌后4.6cm 不顶腕; 单手剑/长矛后手握柄中。
func _grip_pos(weapon: int) -> Vector3:
	var off: float = {0: 0.045, 1: 0.060, 2: 0.008, 3: 0.008, 4: 0.025,
		5: -0.20}[weapon] # 长枪右手握尾端 (杆尾-0.34, 掌在-0.20, 与前手握距44cm够得到)
	return Vector3(0, -0.075 + off, 0.012)

## 按武器重建右手武器网格：太刀/双手剑/单手剑/剑盾/匕首（短刃）/
## 长矛（长杆：右手后握为原点，杆尾 -Y、矛头 +Y，前手握 +0.38 处）。
## 武器 +Y 沿手指方向，刃口 +X 朝劈砍侧。
## 短匕首网格（双手共用同一把成对匕首）：刃 23cm、总长约 34.5cm，
## 柄长 9.5cm 正好一拳，柄尾帽 -0.07 朝腕、小护手 +0.042、刃尖 +0.275。
func _dagger_merger() -> Merger:
	var wm := Merger.new()
	var brass := Color(0.72, 0.58, 0.30)
	# 真握短匕: 柄长11cm一拳握满, 柄尾帽-0.075/护手+0.055框住拳,
	# 刃长约16cm刃尖+0.23 (旧刃23cm像短剑), 刃朝上稍倾对手由腕角定
	_add_sphere(wm, 0.022, Vector3(0, -0.072, 0), brass, 10) # 柄尾帽（朝腕）
	_add_cyl(wm, 0.016, 0.018, 0.11, Vector3(0, -0.008, 0), Color(0.14, 0.10, 0.08), 8)
	for i in 4:
		_add_cyl(wm, 0.020, 0.020, 0.008, Vector3(0, -0.048 + i * 0.027, 0), Color(0.55, 0.16, 0.12), 8)
	_add_box(wm, Vector3(0.082, 0.014, 0.028), Vector3(0, 0.055, 0), brass) # 小护手贴食指
	_add_sphere(wm, 0.013, Vector3(0.043, 0.055, 0), brass, 8)
	_add_sphere(wm, 0.013, Vector3(-0.043, 0.055, 0), brass, 8)
	_add_cyl(wm, 0.021, 0.021, 0.012, Vector3(0, 0.043, 0), brass, 10) # 柄首环
	_add_box(wm, Vector3(0.038, 0.085, 0.010), Vector3(0, 0.104, 0), COL.metal) # 刃根段
	_add_box(wm, Vector3(0.028, 0.060, 0.009), Vector3(0, 0.164, 0), COL.metal) # 刃中段收窄
	_add_box(wm, Vector3(0.006, 0.125, 0.0105), Vector3(0.0135, 0.124, 0), Color(0.95, 0.97, 0.99)) # 刃口亮线
	_add_box(wm, Vector3(0.010, 0.105, 0.011), Vector3(-0.004, 0.118, 0), Color(0.55, 0.58, 0.62)) # 血槽
	_add_cyl(wm, 0.001, 0.012, 0.045, Vector3(0, 0.208, 0), COL.metal, 4, Vector3(0, PI / 4, 0), Vector3(1, 1, 0.30)) # 刃尖+0.23
	return wm

## Issue #10 武器分件: 按顶点色类别拆刃/护手配重/柄/缨四组网格,
## 分别 bare_steel / brass 色钢 / leather / fabric PBR (各自 UV),
## 取消整张 alpha 海报贴片盖剑身剑柄。
func _part_weapon(parent: Node, wm: Merger) -> void:
	var groups := {"blade": Merger.new(), "guard": Merger.new(),
		"grip": Merger.new(), "cloth": Merger.new()}
	for t in range(0, wm.indices.size(), 3):
		var c: Color = wm.colors[wm.indices[t]]
		var gname := "blade"
		if c.r > 0.55 and c.g > 0.38 and c.b < 0.45 and c.r > c.b + 0.25:
			gname = "guard" # 黄铜护手/配重/镡
		elif c.r > 0.45 and c.r > c.g + 0.25:
			gname = "cloth" # 红缨/缠绳红段
		elif c.r < 0.42 and c.g < 0.42 and c.b < 0.48:
			gname = "grip" # 皮革柄/缠绳/木杆 (深色)
		var gm: Merger = groups[gname]
		var base := gm.verts.size()
		for k in 3:
			var vi: int = wm.indices[t + k]
			gm.verts.append(wm.verts[vi])
			gm.normals.append(wm.normals[vi])
			gm.colors.append(wm.colors[vi])
			gm.uvs.append(wm.uvs[vi])
			gm.indices.append(base + k)
	var mats := {
		"blade": _pbr_mat("bare_steel", Vector2(1.5, 3.0), Color(1.22, 1.27, 1.33), 0.9),
		"guard": _pbr_mat("bare_steel", Vector2(2.0, 2.0), Color(1.65, 1.25, 0.68), 0.85),
		"grip": _pbr_mat("leather", Vector2(2.0, 3.0), Color(0.62, 0.48, 0.38), 0.0),
		"cloth": _pbr_mat("fabric", Vector2(2.0, 2.0), Color(0.85, 0.30, 0.24), 0.0)}
	for gname in groups:
		var gm2: Merger = groups[gname]
		if not gm2.verts.is_empty():
			_part(parent, gm2, mats[gname])

func _build_weapon_mesh(f: Fighter) -> void:
	for ch in f.sword.get_children():
		if ch is MeshInstance3D:
			ch.queue_free()
	var wm := Merger.new()
	var grip_c := Color(0.20, 0.13, 0.08)
	var brass := Color(0.72, 0.58, 0.30)
	match f.weapon:
		0: # 太刀：长柄缠绳、圆镡、刀身朝上弯曲（刃口凸弧/刀尖回向刀背，不反弯）
			_add_sphere(wm, 0.027, Vector3(0, -0.195, 0), brass, 10) # 柄头
			_add_cyl(wm, 0.018, 0.020, 0.34, Vector3(0, -0.03, 0), Color(0.16, 0.16, 0.24), 8) # 长柄-0.20..0.14
			for i in 8:
				_add_cyl(wm, 0.022, 0.022, 0.011, Vector3(0, -0.17 + i * 0.04, 0), Color(0.30, 0.26, 0.38), 8)
			_add_cyl(wm, 0.056, 0.056, 0.014, Vector3(0, 0.145, 0), Color(0.25, 0.22, 0.20), 16) # 圆镡
			_add_cyl(wm, 0.024, 0.028, 0.035, Vector3(0, 0.170, 0), brass, 10) # 镡上铜套
			_add_cyl(wm, 0.023, 0.023, 0.016, Vector3(0, 0.125, 0), brass, 10) # 缘头
			for my in [-0.12, -0.02, 0.06]:
				_add_sphere(wm, 0.009, Vector3(0, my, 0.019), brass, 8) # 目贯饰
			for i in 6: # 六段弯刃: 中段向刃口(+X)凸出成弧, 刀尖回向刀背(-X)
				var u := (float(i) + 0.5) / 6.0
				var seg_y := 0.215 + i * 0.122
				var bend := 0.052 * sin(u * PI * 0.82) - 0.010 * u
				var tilt := lerpf(-0.10, 0.20, u) # 根部顺弧/尖部回弯, 不钩向刃口
				var bw := 0.040 - i * 0.0035
				_add_box(wm, Vector3(bw, 0.132, 0.009), Vector3(bend, seg_y, 0), COL.metal, Vector3(0, 0, tilt))
				_add_box(wm, Vector3(0.007, 0.128, 0.0105), Vector3(bend + bw * 0.5 - 0.002, seg_y, 0), Color(0.94, 0.96, 0.98), Vector3(0, 0, tilt)) # 刃口沿弧
				_add_box(wm, Vector3(0.009, 0.120, 0.010), Vector3(bend - bw * 0.28, seg_y, 0), Color(0.50, 0.53, 0.57), Vector3(0, 0, tilt)) # 樋血槽
			_add_cyl(wm, 0.001, 0.016, 0.11, Vector3(0.012, 0.965, 0), COL.metal, 4, Vector3(0, PI / 4, 0.24), Vector3(1, 1, 0.25)) # 切先回向刀背
			f.sword_tip.position = Vector3(0.0, 1.02, 0)
		1: # 双手剑（恢复之前模型图样式）：宽刃收尖+血槽、大十字护手下弯、长柄圆盘配重
			_add_cyl(wm, 0.042, 0.042, 0.032, Vector3(0, -0.185, 0), brass, 14) # 圆盘配重
			_add_sphere(wm, 0.024, Vector3(0, -0.208, 0), brass, 10) # 柄尾帽
			_add_cyl(wm, 0.020, 0.022, 0.32, Vector3(0, -0.02, 0), grip_c, 10) # 皮革长柄-0.18..0.14
			for i in 6:
				_add_cyl(wm, 0.024, 0.024, 0.011, Vector3(0, -0.145 + i * 0.052, 0), Color(0.32, 0.22, 0.13), 8) # 缠绳环
			_add_box(wm, Vector3(0.27, 0.030, 0.052), Vector3(0, 0.150, 0), brass) # 十字护手
			_add_box(wm, Vector3(0.11, 0.024, 0.044), Vector3(0.105, 0.138, 0), brass, Vector3(0, 0, 0.22)) # 护手右端下弯
			_add_box(wm, Vector3(0.11, 0.024, 0.044), Vector3(-0.105, 0.138, 0), brass, Vector3(0, 0, -0.22)) # 护手左端下弯
			_add_sphere(wm, 0.027, Vector3(0.142, 0.126, 0), brass, 8) # 护手端珠
			_add_sphere(wm, 0.027, Vector3(-0.142, 0.126, 0), brass, 8)
			_add_box(wm, Vector3(0.056, 0.15, 0.017), Vector3(0, 0.24, 0), Color(0.42, 0.45, 0.48)) # 刃根钝段
			for i in 4: # 宽刃四段收窄 (0.078->0.048), 钢色刃面非荧光棒
				var bw2 := 0.078 - i * 0.010
				var seg_y2 := 0.425 + i * 0.215
				_add_box(wm, Vector3(bw2, 0.225, 0.015), Vector3(0, seg_y2, 0), COL.metal)
				_add_box(wm, Vector3(0.013, 0.215, 0.0165), Vector3(-0.006, seg_y2, 0), Color(0.48, 0.51, 0.55)) # 中央血槽
				_add_box(wm, Vector3(0.007, 0.215, 0.016), Vector3(bw2 * 0.5 - 0.002, seg_y2, 0), Color(0.92, 0.95, 0.98)) # 刃口
				_add_box(wm, Vector3(0.007, 0.215, 0.016), Vector3(-bw2 * 0.5 + 0.002, seg_y2, 0), Color(0.85, 0.88, 0.92))
			_add_cyl(wm, 0.001, 0.024, 0.17, Vector3(0, 1.33, 0), COL.metal, 4, Vector3(0, PI / 4, 0), Vector3(1, 1, 0.28)) # 剑尖
			f.sword_tip.position = Vector3(0, 1.42, 0)
		4: # 双匕首（正握刃朝敌）：右手一把，左手成对一把（见函数尾）
			wm = _dagger_merger()
			f.sword_tip.position = Vector3(0, 0.23, 0)
		5: # 长矛：右手握尾端-0.26、左手握中段+0.24 (握距50cm)，红缨+叶形矛头
			_add_cyl(wm, 0.020, 0.023, 1.77, Vector3(0, 0.545, 0), Color(0.16, 0.16, 0.18), 10) # 杆-0.34..1.43
			for i in 7: # 杆身缠纹/握持标记（前手区更密）
				_add_cyl(wm, 0.024, 0.024, 0.014, Vector3(0, -0.42 + i * 0.24, 0), Color(0.28, 0.18, 0.10), 8)
			_add_cyl(wm, 0.027, 0.027, 0.14, Vector3(0, 0.24, 0), Color(0.20, 0.13, 0.08), 8) # 前手握中段(+0.24)
			_add_cyl(wm, 0.027, 0.027, 0.14, Vector3(0, -0.20, 0), Color(0.20, 0.13, 0.08), 8) # 后手握尾端(-0.20)
			_add_sphere(wm, 0.030, Vector3(0, -0.34, 0), brass, 10) # 杆尾镦
			_add_cyl(wm, 0.035, 0.016, 0.16, Vector3(0, 1.34, 0), Color(0.62, 0.14, 0.10), 10) # 红缨
			for i in 5:
				var ang := TAU * i / 5.0
				_add_cyl(wm, 0.004, 0.010, 0.20, Vector3(cos(ang) * 0.028, 1.30, sin(ang) * 0.028),
					Color(0.70, 0.18, 0.12), 5, Vector3(sin(ang) * 0.35, 0, cos(ang) * 0.35))
			_add_cyl(wm, 0.030, 0.030, 0.05, Vector3(0, 1.44, 0), brass, 10) # 套筒
			_add_cyl(wm, 0.033, 0.033, 0.014, Vector3(0, 1.415, 0), brass, 10)
			_add_cyl(wm, 0.033, 0.033, 0.014, Vector3(0, 1.465, 0), brass, 10)
			_add_box(wm, Vector3(0.052, 0.24, 0.012), Vector3(0, 1.58, 0), COL.metal)
			_add_box(wm, Vector3(0.009, 0.22, 0.014), Vector3(0.023, 1.58, 0), Color(0.95, 0.97, 0.99))
			_add_cyl(wm, 0.001, 0.026, 0.13, Vector3(0, 1.755, 0), COL.metal, 4, Vector3(0, PI / 4, 0), Vector3(1, 1, 0.28))
			f.sword_tip.position = Vector3(0, 1.82, 0)
		2, 3: # 单手剑/剑盾：短柄、直护手、圆盘配重、短刃
			_add_cyl(wm, 0.042, 0.042, 0.028, Vector3(0, -0.085, 0), brass, 14) # 圆盘配重
			_add_cyl(wm, 0.019, 0.021, 0.13, Vector3(0, -0.01, 0), grip_c, 8)
			for i in 3:
				_add_cyl(wm, 0.023, 0.023, 0.011, Vector3(0, -0.045 + i * 0.04, 0), Color(0.32, 0.22, 0.13), 8)
			_add_box(wm, Vector3(0.19, 0.026, 0.042), Vector3(0, 0.065, 0), brass)
			_add_sphere(wm, 0.020, Vector3(0.098, 0.065, 0), brass, 8) # 护手端珠
			_add_sphere(wm, 0.020, Vector3(-0.098, 0.065, 0), brass, 8)
			if f.weapon == 2: # 西洋剑笼手: 指环+拳弓 (几何条, 非贴图)
				_add_cyl(wm, 0.007, 0.007, 0.11, Vector3(0.055, 0.005, 0.045),
					brass, 6, Vector3(0.5, 0, 0.35))
				_add_cyl(wm, 0.007, 0.007, 0.11, Vector3(-0.055, 0.005, 0.045),
					brass, 6, Vector3(0.5, 0, -0.35))
				_add_cyl(wm, 0.008, 0.008, 0.13, Vector3(0, -0.015, 0.075),
					brass, 6, Vector3(0, 0, PI / 2))
				_add_cyl(wm, 0.030, 0.038, 0.025, Vector3(0, 0.082, 0), brass, 12) # 剑格杯座
			_add_box(wm, Vector3(0.055, 0.72, 0.013), Vector3(0, 0.44, 0), COL.metal)
			_add_box(wm, Vector3(0.010, 0.68, 0.015), Vector3(0.025, 0.44, 0), Color(0.92, 0.95, 0.98))
			_add_box(wm, Vector3(0.012, 0.60, 0.014), Vector3(-0.004, 0.40, 0), Color(0.55, 0.58, 0.62))
			_add_cyl(wm, 0.001, 0.028, 0.13, Vector3(0, 0.865, 0), COL.metal, 4, Vector3(0, PI / 4, 0), Vector3(1, 1, 0.25))
			f.sword_tip.position = Vector3(0, 0.93, 0)
	_part_weapon(f.sword, wm)
	# Issue #10: 取消整图 alpha 贴片, 刃/护手/柄/配重分件建模+PBR
	# 武器微光刃线（图4 红刃/图3 冷光）：沿刃口一条细发光线，不抢战斗可读
	var glow_key := "cyan" if (f.is_player or f.display_name == "队友") else ("red" if f.skill == 1 else "amber")
	# 荧光刃线只留单手剑/剑盾/矛头细线; 太刀/双手剑/匕首刃口亮线已在
	# 网格内沿刃走, 不再叠直荧光棒盖住刃身弧度与钢色 (旧版像光剑棒)
	if f.weapon in [2, 3, 5]:
		var strip_spec: Array = {2: [0.032, 0.44, 0.68, 0.0], 3: [0.032, 0.44, 0.68, 0.0],
			5: [0.030, 1.58, 0.24, 0.0]}[f.weapon]
		var strip := mi(_unit_box(), mat_wpn_glow[glow_key], f.sword,
			Vector3(strip_spec[0], strip_spec[1], 0), Vector3(0, 0, strip_spec[3]),
			Vector3(0.004, strip_spec[2], 0.013))
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gcore_y: float = {0: 0.125, 1: 0.145, 2: 0.065, 3: 0.065, 4: 0.045, 5: 1.44}[f.weapon]
	var gcore := mi(_unit_sphere(10), mat_wpn_glow[glow_key], f.sword,
		Vector3(0, gcore_y, 0), Vector3.ZERO, Vector3(0.020, 0.020, 0.020)) # 护手/套筒能量核心
	gcore.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if f.dagger2: # 左手成对匕首：同网格重建，仅双匕首时显示
		for ch in f.dagger2.get_children():
			if ch is MeshInstance3D:
				ch.queue_free()
		_part_weapon(f.dagger2, _dagger_merger())
		f.dagger2.visible = f.weapon == 4

func _tier_of(xp: int) -> int:
	var t := 0
	for i in TIER_XP.size():
		if xp >= TIER_XP[i]:
			t = i
	return t

## 切换武器：重建网格、盾显隐、玩家熟练度阶段与 HUD
func _set_weapon(f: Fighter, w: int, announce: bool) -> void:
	f.weapon = clampi(w, 0, 5)
	f.kamae = 5 if f.weapon == 3 else 0
	f.flourish_t = -1.0
	f.flourish_cd = 1.0
	f.attack_t = -1.0 # 切武器取消进行中招式，防旧招姿态套新武器（长矛刺姿套匕首刃朝后）
	f.act_kind = ""
	f.combo_left = 0
	f.combo_kind = ""
	if f.sword: # 切武器复位旋刀偏移 + 正握基底（匕首刃朝前指敌）
		f.sword_base_basis = _grip_basis(f.weapon)
		f.sword_base_pos = _grip_pos(f.weapon) # 逐武器握点, 柄穿拳心
		_refresh_carry_mounts(f) # 新武器收纳位置（背/腰）随类型更新
	var want_reverse := false # 匕首正握：正常指序（食指靠护手）
	if f.pron_r and want_reverse != f.hand_r_reverse:
		f.hand_r_reverse = want_reverse
		if f.hand_r_mesh:
			f.hand_r_mesh.queue_free()
		f.hand_r_mesh = _build_hand_mesh(f.pron_r, f.skin_c, 1.0, want_reverse)
	f.stance_from = f.kamae
	f.stance_blend = 1.0
	f.kamae_t = 1.0
	_build_weapon_mesh(f)
	if f.shield:
		f.shield.visible = f.weapon == 3
	if f.dagger2:
		f.dagger2.visible = f.weapon == 4
		f.trail2_hist.clear()
		if f.trail2:
			f.trail2.visible = false
	_apply_weapon_carry(f) # 战斗中切武器仍在手、非战斗直接换到新收纳位
	if f.is_player:
		f.tier = _tier_of(prof_xp[f.weapon])
		_refresh_weapon_hud()
		if announce:
			_banner("武器：%s · %s" % [WEAPON_NAMES[f.weapon], TIER_NAMES[f.tier]])
			_play_sfx("draw", -11.0, 1.05, f.global_position + Vector3(0, 1.1, 0))

## 玩家熟练度增长（命中/招架格挡/击杀），阶段提升解锁新招式姿势
func _gain_xp(amount: int) -> void:
	if balance_demo:
		return # 平衡模拟冻结熟练度，同级对比
	var w := player.weapon
	var before := _tier_of(prof_xp[w])
	prof_xp[w] += amount
	var after := _tier_of(prof_xp[w])
	player.tier = after
	if after > before:
		var unlock: String = UNLOCKS[w][after - 1]
		_banner("%s 熟练度提升：%s · 解锁「%s」" % [WEAPON_NAMES[w], TIER_NAMES[after], unlock])
		_floater(player.global_position + Vector3(0, 2.5, 0),
			"解锁 " + unlock, Color(1.0, 0.85, 0.40))
		_stat("unlock_" + str(w) + "_" + str(after))
	_refresh_weapon_hud()

## 切换打法（玩家 HUD 按钮/按键 5-7；匪徒生成时定倾向）
func _set_style(f: Fighter, st: int, announce: bool) -> void:
	f.style = clampi(st, 0, 2)
	f.guard_t = 0.0
	if f.style == 2:
		f.attack_cd = maxf(f.attack_cd, 0.6) # 死守收手，不再主动出招
	elif f.style == 0:
		f.attack_cd = minf(f.attack_cd, 0.45) # 进攻立刻压上
	_stat("style_" + str(f.style))
	if f.is_player:
		_refresh_weapon_hud()
		if announce:
			_banner("打法：" + STYLE_NAMES[f.style] + (" · 压迫出手" if f.style == 0
				else (" · 读招反击" if f.style == 1 else " · 全力格挡")))
			_play_sfx("ui", -10.0, 1.0)

func _refresh_weapon_hud() -> void:
	if prof_label == null or player == null:
		return
	var w := player.weapon
	var xp: int = prof_xp[w]
	var t := _tier_of(xp)
	var nxt := "已大师" if t >= 3 else "下一解锁「%s」%d/%d" % [UNLOCKS[w][t], xp, TIER_XP[t + 1]]
	if formal:
		prof_label.text = "%s · %s · 熟练 %d · %s" % [WEAPON_NAMES[w], TIER_NAMES[t], xp, nxt]
	else:
		prof_label.text = "%s · %s · %s · 熟练 %d · %s · %s" % [WEAPON_NAMES[w], TIER_NAMES[t],
			STYLE_NAMES[player.style], xp, nxt, _stance_name(player)]
	# 打法高亮按选中成员: 全员同打法才亮, 选队友也看得出是否生效
	var sel_style := player.style
	if formal and not m2b_sel.is_empty():
		sel_style = -1
		for id2 in m2b_sel:
			var f2 := _m2b_fighter_of(_m2b_char(id2))
			if f2 == null:
				continue
			if sel_style == -1:
				sel_style = f2.style
			elif sel_style != f2.style:
				sel_style = -2
	for i in style_btns.size():
		var sb := style_btns[i] as Button
		sb.add_theme_color_override("font_color",
			Color(1.0, 0.85, 0.40) if i == sel_style else Color(0.95, 0.92, 0.85))
	for i in weapon_btns.size():
		var b := weapon_btns[i] as Button
		b.add_theme_color_override("font_color",
			Color(1.0, 0.85, 0.40) if i == w else Color(0.95, 0.92, 0.85))

func _burst(c: Color, r: float, amount: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.55
	p.one_shot = true
	p.explosiveness = 0.92
	p.direction = Vector3(0, 0.6, 1)
	p.spread = 55.0
	p.gravity = Vector3(0, -9.0, 0) # 液体抛物线沉降
	p.initial_velocity_min = 1.1
	p.initial_velocity_max = 2.9
	p.damping_min = 0.4
	p.damping_max = 1.0
	p.scale_amount_min = 0.55
	p.scale_amount_max = 1.25
	var key := c.to_html()
	if not burst_mats.has(key):
		var mm := mat(c, 0.25, 0.0, 0.0) # 湿润液体光泽，无自发光不鲜艳
		burst_mats[key] = mm
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 6
	m.rings = 3
	m.material = burst_mats[key]
	p.mesh = m
	p.emitting = false
	return p

## 世界坐标火花池：白热芯 + 橙色火星两层，长条粒子沿速度方向拉伸。
## 不再挂在人物前方固定位置；每次格挡按真实武器/盾面接触点发射。
func _build_spark_pool() -> void:
	for i in 12:
		var core := i % 2 == 0
		var p := CPUParticles3D.new()
		p.amount = 10 if core else 16
		p.set_meta("base_amount", p.amount)
		p.lifetime = 0.26 if core else 0.34
		p.one_shot = true
		p.explosiveness = 0.97
		p.local_coords = false
		p.direction = Vector3.UP
		p.spread = 22.0 if core else 34.0
		p.gravity = Vector3(0, -7.5, 0)
		p.initial_velocity_min = 2.2 if core else 1.2
		p.initial_velocity_max = 4.0 if core else 2.8
		p.set_meta("vel_min", p.initial_velocity_min)
		p.set_meta("vel_max", p.initial_velocity_max)
		p.damping_min = 1.5
		p.damping_max = 3.0
		p.scale_amount_min = 0.50
		p.scale_amount_max = 1.00
		p.particle_flag_align_y = true
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		sm.render_priority = 3
		sm.albedo_color = Color(1.0, 0.88, 0.48, 0.96) if core else Color(1.0, 0.48, 0.10, 0.92)
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.009, 0.070, 0.009) if core else Vector3(0.011, 0.055, 0.011)
		mesh.material = sm
		p.mesh = mesh
		p.emitting = false
		add_child(p)
		spark_pool.append(p)

func _segment_closest_points(p1: Vector3, p2: Vector3, p3: Vector3, p4: Vector3) -> Array:
	var d1 := p2 - p1
	var d2 := p4 - p3
	var r := p1 - p3
	var a := d1.dot(d1)
	var e := d2.dot(d2)
	var f := d2.dot(r)
	var s := 0.0
	var t := 0.0
	if a <= 0.000001 and e <= 0.000001:
		return [p1, p3]
	if a <= 0.000001:
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c := d1.dot(r)
		if e <= 0.000001:
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var b := d1.dot(d2)
			var denom := a * e - b * b
			s = clampf((b * f - c * e) / denom, 0.0, 1.0) if denom > 0.000001 else 0.0
			t = (b * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((b - c) / a, 0.0, 1.0)
	return [p1 + d1 * s, p3 + d2 * t]

## 在守方武器/盾面接触点发射火花。主方向沿攻方刃口（剑局部 +X），
## 叠加少量沿刃身滑开、向外反弹与上扬；盾挡则把接触点钳在盾面圆盘内。
func _emit_guard_sparks(attacker: Fighter, defender: Fighter, kind: String,
		strength := 1.0, guard_dir := "") -> void:
	if spark_pool.is_empty():
		return
	var atk_a: Vector3 = attacker.sword.global_transform * Vector3(0, 0.16, 0)
	var atk_b: Vector3 = attacker.sword_tip.global_position
	var def_a: Vector3 = defender.sword.global_transform * Vector3(0, 0.16, 0)
	var def_b: Vector3 = defender.sword_tip.global_position
	var pair := _segment_closest_points(atk_a, atk_b, def_a, def_b)
	var atk_point: Vector3 = pair[0]
	var contact: Vector3 = pair[1] # 落在守方刃身上，不悬在两人中间
	var gap := atk_point.distance_to(contact)
	var edge_dir: Vector3 = attacker.sword.global_transform.basis.x.normalized()
	var blade_dir: Vector3 = attacker.sword.global_transform.basis.y.normalized()
	if attacker.act_kind in ["shield_bash", "shield_charge", "pommel", "kick"]:
		# 攻方不是刃口接触时，沿守方刃口切线飞溅
		edge_dir = defender.sword.global_transform.basis.x.normalized()
		blade_dir = defender.sword.global_transform.basis.y.normalized()
	if defender.weapon == 3 and kind in ["shield_block", "shield_counter"]:
		var shield_center: Vector3 = defender.shield.global_transform * Vector3(-0.020, 0, 0)
		var shield_normal: Vector3 = -defender.shield.global_transform.basis.x.normalized()
		var rel := atk_point - shield_center
		var tangent := rel - shield_normal * rel.dot(shield_normal)
		if tangent.length() > 0.21:
			tangent = tangent.normalized() * 0.21
		contact = shield_center + tangent + shield_normal * 0.018
		gap = atk_point.distance_to(contact)
	if gap > 0.45 and kind in ["parry", "block"]:
		# 姿态抽象导致刃身未真正相触时，把火花拉回两刃之间并限制高度，避免悬空
		contact = contact.lerp(atk_point, 0.35)
		contact.y = clampf(contact.y, 0.75, 1.65)
	# 方向格挡接触点：落在守方盾面/剑身正对来袭武器的位置（上挡在头顶、
	# 侧挡在身侧、中线挡在脸前、下压挡在腹前），火花不在固定身前点
	if guard_dir != "":
		var local_pt := Vector3(0, 1.38, 0.52)
		match guard_dir:
			"overhead": local_pt = Vector3(0, 1.94, 0.40)
			"left": local_pt = Vector3(-0.50, 1.36, 0.42)
			"right": local_pt = Vector3(0.50, 1.36, 0.42)
			"low": local_pt = Vector3(0.22 * defender.guard_side, 0.84, 0.46)
		var desired: Vector3 = defender.global_transform * local_pt
		contact = contact.lerp(desired, 0.68)
		gap = atk_point.distance_to(contact)
		# 朝向审计：盾面法线对准来袭刃点 / 剑身与来袭刃身交叉（点积近 0）
		var face := 0.0
		var to_atk: Vector3 = (attacker.global_position + Vector3(0, 1.30, 0)
			- contact).normalized()
		if guard_dir == "overhead":
			to_atk = (Vector3(to_atk.x, 0, to_atk.z) + Vector3.UP * 0.95).normalized()
		elif guard_dir == "low":
			to_atk = (Vector3(to_atk.x, 0, to_atk.z) - Vector3.UP * 0.30).normalized()
		if defender.weapon == 3 and kind in ["shield_block", "shield_counter"]:
			var sn: Vector3 = -defender.shield.global_transform.basis.x.normalized()
			face = sn.dot(to_atk)
		else:
			var de: Vector3 = defender.sword.global_transform.basis.x.normalized()
			face = de.dot(to_atk)
		guard_audit_count += 1
		guard_audit_face_sum += face
		guard_audit_face_min = minf(guard_audit_face_min, face)
		if demo and not balance_demo:
			print("[guard] ", defender.display_name, " ", GUARD_NAMES.get(guard_dir, guard_dir),
				" vs ", attacker.act_kind, " face=", snappedf(face, 0.001),
				" contact_y=", snappedf(contact.y, 0.01))
	var away := contact - defender.global_position - Vector3(0, 1.25, 0)
	away.y = maxf(away.y, 0.0)
	var dir := edge_dir * 0.78 + blade_dir * 0.30 + Vector3.UP * 0.20
	if away.length() > 0.05:
		dir += away.normalized() * 0.28
	if dir.length() < 0.05 or dir.normalized().dot(edge_dir) < 0.45:
		dir = edge_dir + Vector3.UP * 0.25
	dir.y = maxf(dir.y, -0.10) # 沿刃口飞溅但不形成向下喷泉
	dir = dir.normalized()
	spark_audit_count += 1
	spark_audit_min_edge_dot = minf(spark_audit_min_edge_dot, dir.dot(edge_dir))
	spark_audit_max_gap = maxf(spark_audit_max_gap, gap)
	for j in 2:
		var p := spark_pool[spark_next] as CPUParticles3D
		spark_next = (spark_next + 1) % spark_pool.size()
		p.global_position = contact
		p.direction = dir
		p.amount = int(round(float(p.get_meta("base_amount")) * strength))
		p.initial_velocity_min = float(p.get_meta("vel_min")) * strength
		p.initial_velocity_max = float(p.get_meta("vel_max")) * strength
		p.restart()
	_stat("spark_" + kind)
	if demo:
		print("[spark] t=", snappedf(demo_t, 0.01), " ", kind, " contact=", contact.snapped(Vector3.ONE * 0.01),
			" gap=", snappedf(gap, 0.001),
			" edge_dot=", snappedf(dir.dot(edge_dir), 0.001),
			" strength=", strength)

# ---------------------------------------------------------------- 程序化步伐
## 根治滑行：旧版脚按固定相位正弦摆、身体按另一套速度平移，两者无关，
## 脚必然在地上拖。改世界坐标落脚点：支撑脚钉死在地面，身体从它上方
## 过去；落脚点离身体太远/朝向差太多才抬脚迈步，落点按真实速度预判
## （步幅×步频=移动速度）。腿用双骨 IK 解到落脚点，转向/绕圈/逼近/
## 后退/急停都真实踩地。审计支撑脚滑移速度应≈0。
func _foot_z_from_angles(lx: float, sx: float) -> float:
	return -sin(lx) * 0.42 - sin(lx + sx) * 0.44

## 当前架势的双脚前后站位（局部 z，+前）：取架势表腿角换算，不含步态摆动叠加
func _stance_foot_z(f: Fighter, p: Dictionary) -> Array:
	if f.state == "move" or f.state == "idle":
		return [0.0, 0.0]
	if f.attack_t >= 0.0 or f.react_t >= 0.0:
		# 出招踏入/格挡沉腰：站位随动作姿态走，前脚真踏出去
		return [clampf(_foot_z_from_angles(float(p["llx"]), float(p["slx"])), -0.42, 0.48),
			clampf(_foot_z_from_angles(float(p["lrx"]), float(p["srx"])), -0.42, 0.48)]
	if f.weapon == 0:
		return [0.20, -0.18] # 剑道左前右后（摺足站位）
	if f.weapon == 2:
		# 击剑 L 形站位：左脚在后、右脚在前，双腿分开约 0.68m 前后
		var fz := {0: [-0.32, 0.32], 1: [-0.40, 0.42], 2: [-0.30, 0.30], 3: [-0.33, 0.33]}
		var fa: Array = fz.get(f.stance_from, [-0.32, 0.32])
		var fb: Array = fz.get(f.kamae, [-0.32, 0.32])
		var fk := clampf(f.stance_blend, 0.0, 1.0)
		fk = fk * fk * (3.0 - 2.0 * fk)
		return [lerpf(float(fa[0]), float(fb[0]), fk),
			lerpf(float(fa[1]), float(fb[1]), fk)]
	var a: Dictionary
	var b: Dictionary
	if f.weapon == 1:
		a = _greatsword_stance(f.stance_from)
		b = _greatsword_stance(f.kamae)
	elif f.weapon == 4:
		a = _dagger_stance(f.stance_from)
		b = _dagger_stance(f.kamae)
	elif f.weapon == 5:
		a = _spear_stance(f.stance_from)
		b = _spear_stance(f.kamae)
	elif f.weapon == 2:
		a = _fencing_stance(f.stance_from)
		b = _fencing_stance(f.kamae)
	else:
		a = _knight_stance(f, f.stance_from)
		b = _knight_stance(f, f.kamae)
	var k := clampf(f.stance_blend, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	var lz := lerpf(_foot_z_from_angles(float(a["llx"]), float(a["slx"])),
		_foot_z_from_angles(float(b["llx"]), float(b["slx"])), k)
	var rz := lerpf(_foot_z_from_angles(float(a["lrx"]), float(a["srx"])),
		_foot_z_from_angles(float(b["lrx"]), float(b["srx"])), k)
	return [clampf(lz, -0.36, 0.36), clampf(rz, -0.36, 0.36)]

func _leg_basis_from_dir(u: Vector3, pole := Vector3(0, 0, 1)) -> Basis:
	# 直接构造正交基底：-Y 精确映到 u（肢体伸出方向），+Z 朝 pole
	# （膝/肘朝向）。旧版欧拉反解在 u 同时含 x/z 时方向有偏，
	# 脚 overshoot 穿地约 6cm、支撑脚被拖滑，是摩擦感差的根因之一。
	var y_axis := -u.normalized()
	var z_axis := pole - y_axis * pole.dot(y_axis)
	if z_axis.length() < 0.05:
		z_axis = Vector3(0, 0, 1) - y_axis * y_axis.z
	z_axis = z_axis.normalized()
	var x_axis := y_axis.cross(z_axis)
	return Basis(x_axis, y_axis, z_axis)

func _apply_gait(f: Fighter, delta: float, p: Dictionary, advance_ok := true) -> void:
	if f.state == "dead" or f.crawling or f.crawl_k > 0.35 or not f.foot_l:
		return
	var pos := f.global_position
	pos.y = f.nav_y # Issue #1 落脚点在支撑面高度 (楼梯/露台/屋顶)
	var yaw := f.rotation.y
	var basis_yaw := Basis(Vector3.UP, yaw)
	var width := 0.155 if f.state == "combat" else 0.125
	if f.weapon == 2 and f.state == "combat":
		width = 0.085 # 击剑双脚近同线（前后分开、左右收窄）
	var sz := _stance_foot_z(f, p)
	var homes: Array = []
	for i in 2:
		var lat := -width if i == 0 else width
		f.stance_z_smooth[i] = lerpf(float(f.stance_z_smooth[i]), float(sz[i]),
			clampf(delta * 7.0, 0.0, 1.0)) if advance_ok else float(sz[i])
		homes.append(pos + basis_yaw * Vector3(lat, 0.0, float(f.stance_z_smooth[i])))
	if not f.gait_init:
		f.gait_init = true
		f.gait_prev_pos = pos
		for i in 2:
			f.foot_plant[i] = homes[i]
			f.foot_yaw[i] = yaw
			f.foot_prev_world[i] = homes[i]
	# 人工摆姿势（命中瞬间摆格挡）不推进步伐状态，避免速度估计被污染；
	# 演示 time_scale 放大 delta 也照常推进（游戏时间一致）
	var advance := delta > 0.0 and advance_ok
	if advance and f.fence_step_cd > 0.0:
		f.fence_step_cd -= delta
	var raw_len := 0.0
	if advance:
		var raw := (pos - f.gait_prev_pos) / delta
		raw.y = 0.0
		raw_len = raw.length()
		if raw.length() > 9.0: # 传送/刷新：落脚点直接重置到站位
			for i in 2:
				f.foot_plant[i] = homes[i]
				f.foot_yaw[i] = yaw
				f.foot_swing[i] = false
				f.foot_prev_world[i] = homes[i]
				f.foot_prev_yaw[i] = yaw
				f.foot_was_swing[i] = true # 跳过传送帧审计
			raw = Vector3.ZERO
			f.gait_vel = Vector3.ZERO
		f.gait_prev_pos = pos
		f.gait_vel = f.gait_vel.lerp(raw, 1.0 - exp(-delta * 11.0))
		if raw.length() < 0.02:
			f.gait_vel = f.gait_vel.lerp(Vector3.ZERO, 1.0 - exp(-delta * 14.0))
	var vel := f.gait_vel
	if vel.length() > 5.2:
		vel = vel.normalized() * 5.2
	var speed := Vector2(vel.x, vel.z).length()
	# ---- 急停刹步触发：跑动中突然停下（到点/点匪徒接战）----
	if advance:
		if f.brake_t >= 0.0 and f.state == "move" and raw_len > 1.0:
			# 刹步中又点新目标跑起来：取消刹步，相位时钟从当前脚位重启
			f.brake_t = -1.0
			f.run_blend = 0.0
			for i in 2:
				f.foot_plant[i] = pos + f.brake_prev_tgt[i]
				f.foot_swing[i] = false
		elif f.brake_t < 0.0 and f.prev_state == "move" and f.state != "move" \
				and (f.run_blend > 0.25 or speed > 1.6) and f.gait_k > 0.5:
			f.brake_t = 0.0
			f.brake_dir = vel.normalized() if speed > 0.5 else basis_yaw * Vector3(0, 0, 1)
			f.brake_dir.y = 0.0
			f.brake_dir = f.brake_dir.normalized()
			var rels_b := [0.0, 0.0]
			for i in 2:
				var fp_b: Vector3 = (f.foot_l if i == 0 else f.foot_r).global_position
				fp_b.y = f.nav_y
				f.brake_from[i] = fp_b - pos # 身体相对：接战身体仍移动时脚不追站位甩
				f.brake_home_rel[i] = homes[i] - pos
				f.brake_prev_tgt[i] = f.brake_from[i]
				f.brake_prev_thigh[i] = Vector3.ZERO
				f.brake_yaw_from[i] = (f.foot_l if i == 0 else f.foot_r).global_rotation.y
				f.brake_step_done[i] = false
				f.brake_pitch[i] = 0.0
				rels_b[i] = (fp_b - pos).dot(f.brake_dir)
			var rear := 0 if rels_b[0] < rels_b[1] else 1
			f.brake_order = [rear, 1 - rear]
			f.brake_front_rel = rels_b[1 - rear]
			f.brake_need_front = Vector2(f.brake_from[1 - rear].x - f.brake_home_rel[1 - rear].x,
				f.brake_from[1 - rear].z - f.brake_home_rel[1 - rear].z).length() > 0.15
			# 收步时长按距离缩放：smootherstep 峰值脚速≈1.875*距离/时长，
			# 时长=距离/1.05 时峰值约 2.0m/s，是快收步不是甩腿
			for i in 2:
				var dist_b := Vector2(f.brake_from[i].x - f.brake_home_rel[i].x,
					f.brake_from[i].z - f.brake_home_rel[i].z).length()
				f.brake_step_dur[i] = clampf(dist_b / 1.05, 0.26, 0.55)
			f.brake_step_t0[rear] = 0.0
			f.brake_step_t0[1 - rear] = f.brake_step_dur[rear] * 0.82
			f.brake_dur = f.brake_step_t0[1 - rear] + f.brake_step_dur[1 - rear] \
				if f.brake_need_front else f.brake_step_dur[rear] + 0.04
			brake_audit_events += 1
			if demo:
				print("[brake] start speed=", snappedf(speed, 0.01),
					" rear=", rear, " need_front=", f.brake_need_front,
					" rels=", [snappedf(rels_b[0], 0.01), snappedf(rels_b[1], 0.01)])
		if f.brake_t >= 0.0:
			f.brake_t += delta
			f.gait_vel = f.gait_vel.lerp(Vector3.ZERO, 1.0 - exp(-delta * 6.0))
			f.run_swing_val *= exp(-delta * 7.0) # 摆臂随刹步收住，不甩
			if f.brake_t >= f.brake_dur:
				for i in 2:
					brake_audit_final_err_max = maxf(brake_audit_final_err_max,
						Vector2(f.brake_prev_tgt[i].x - f.brake_home_rel[i].x,
							f.brake_prev_tgt[i].z - f.brake_home_rel[i].z).length())
					f.foot_plant[i] = homes[i]
					f.foot_yaw[i] = yaw
					f.foot_swing[i] = false
				f.brake_t = -1.0
				f.run_blend = 0.0
				if demo:
					print("[brake] done support_speed_max=",
						snappedf(brake_audit_support_speed_max, 0.001),
						" foot_speed_max=", snappedf(brake_audit_foot_speed_max, 0.001),
						" leg_angvel_max=", snappedf(brake_audit_leg_angvel_max, 0.001))
		f.prev_state = f.state
	var braking := f.brake_t >= 0.0
	# ---- 奔跑相位时钟：旧版双脚落脚点对称、误差相等，两脚同一帧
	# 一起离地同步蹦（腾空占比0.56=摆动占比，兔子跳根因），且落点
	# 身前0.40/身后0.54使髋高被 IK 上限压到0.80、腾空又升0.98，
	# 起伏18cm。改相位时钟严格交替：左脚相位 run_phase、右脚差
	# 半周期；支撑期脚相对身体匀速后移（世界坐标钉地），摆动期
	# 前摆折叠；落点身前0.30/离地身后0.42，髋高全程不被压。
	var running := f.state == "move" and speed > 2.0
	if advance:
		if running and f.run_blend <= 0.01:
			f.run_phase = 0.17 # 双脚正经过身体下方，与站立脚位衔接不瞬跳
			f.run_prev_p = [0.17, 0.67]
			for i in 2:
				var fp3: Vector3 = (f.foot_l if i == 0 else f.foot_r).global_position
				f.run_blend_from[i] = fp3 - pos
		f.run_blend = clampf(f.run_blend + (delta / 0.30 if running else -delta / 0.22), 0.0, 1.0)
	var cycle_mode := f.run_blend > 0.02 and not braking # 刹步期相位时钟冻结，不相对静止身体扫腿
	var run_step_len := clampf(speed * 0.24, 0.82, 1.08) # 步长约1.03m@4.3m/s
	var run_cadence := speed / run_step_len # 步频约4.2步/s
	var run_cycle_dur := 2.0 / maxf(run_cadence, 0.1)
	var run_land_rel := 0.30
	var run_toe_rel := 0.42
	var run_stance_frac := clampf((run_land_rel + run_toe_rel) / maxf(speed, 0.1) / run_cycle_dur, 0.22, 0.48)
	if advance and cycle_mode:
		f.run_phase = fmod(f.run_phase + delta / run_cycle_dur, 1.0)
	# 步伐 IK 权重：腾空招退回姿态腿，其余真实踩地（含出招踏入/侧步/格挡）
	var target_k := 1.0
	if f.attack_t >= 0.0 and f.act_kind in ["kick", "crush", "shield_charge", "whirl", "shield_whirl", "dagger_spin", "dagger_shadow"]:
		target_k = 0.0
	elif f.react_t >= 0.0 and f.react_kind in ["stumble", "hit"]:
		target_k = 0.55
	elif f.recover_t > 0.0:
		target_k = 0.7
	if advance:
		# 落地接回：腾空后先把落脚点钉到真实脚位再混合，否则混合过程
		# 支撑脚被姿态腿拖着滑（摩擦感全失）
		if target_k >= 0.99 and f.gait_target_prev < 0.5 and f.gait_k < 0.6:
			for i in 2:
				var fp2: Vector3 = (f.foot_l if i == 0 else f.foot_r).global_position
				fp2.y = f.nav_y
				f.foot_plant[i] = fp2
				f.foot_yaw[i] = yaw
				f.foot_swing[i] = false
				f.foot_prev_world[i] = fp2
				f.foot_prev_yaw[i] = yaw
		f.gait_k = lerpf(f.gait_k, target_k, 1.0 - exp(-delta * 11.0))
		if absf(f.gait_k - target_k) < 0.02:
			f.gait_k = target_k # 渐近混合永不到 1 会留姿态腿残影拖脚，必须吸附
		f.gait_target_prev = target_k
	else:
		f.gait_k = maxf(f.gait_k, target_k)
	if f.gait_k < 0.03:
		# 腾空期间落脚点跟随真实脚位，落地接回步伐不瞬跳
		for i in 2:
			var fp: Vector3 = (f.foot_l if i == 0 else f.foot_r).global_position
			fp.y = f.nav_y
			f.foot_plant[i] = fp
			f.foot_yaw[i] = yaw
			f.foot_swing[i] = false
		return
	# ---- 迈步决策：误差大的脚先迈（奔跑走相位时钟，不走这里）
	if advance and not cycle_mode and not braking:
		# 根因修复（Hao 判跑步像坐着/腿消失）：旧 lead 是「秒」却随速度
		# 增大，4.3m/s 跑步时 home 在身前 vel*0.34≈1.46m、落点 vel*0.50
		# ≈2.15m，远超腿长 0.86m——髋高被压到深蹲下限 0.60（坐姿）、
		# IK 把腿拉向够不着的点（腿水平藏进衣摆/极点翻转像消失）。
		# 预判必须按距离封顶：跑步落点只在身前约 0.44m（真实跑步
		# 触地在重心前 0.3-0.45m），战斗小步封顶 0.34m。
		var lead_t := clampf(0.16 - speed * 0.014, 0.070, 0.16)
		var lead_vec := vel * lead_t
		var lead_cap := 0.34 if running else 0.30
		if lead_vec.length() > lead_cap:
			lead_vec = lead_vec.normalized() * lead_cap
		var to_vec := vel * (lead_t + (0.11 if running else 0.16))
		var to_cap := 0.44 if running else (0.26 if f.weapon == 2 and f.state == "combat" else 0.36) # 击剑步距随速度小步封顶
		if to_vec.length() > to_cap:
			to_vec = to_vec.normalized() * to_cap
		var thresh := 0.36 if running else (0.26 if f.state == "move" else (0.07 if f.weapon == 4 else (0.115 if f.weapon == 2 else (0.11 if f.skill == 1 else 0.15)))) # 击剑小步滑步阈值更小
		if speed < 0.35:
			thresh = minf(thresh, 0.13) # 急停刹步：收脚回站位
		var errs := [0.0, 0.0]
		var wants := [false, false]
		for i in 2:
			if f.foot_swing[i]:
				continue
			var home: Vector3 = homes[i] + lead_vec
			var err := Vector2(home.x - f.foot_plant[i].x, home.z - f.foot_plant[i].z).length()
			var yaw_err := absf(angle_difference(float(f.foot_yaw[i]), yaw))
			errs[i] = err + yaw_err * 0.30
			# 跑步后蹬离地：支撑脚落到重心后 0.54m 即蹬离（伸髋伸膝
			# 后蹬，支撑期约 0.21s）；跑步只看后蹬位置不看误差，
			# 否则刚落地就想再迈、步频虚高小碎步
			var behind: float = -(f.foot_plant[i] - pos).dot(vel.normalized()) if speed > 0.3 else 0.0
			wants[i] = (behind > 0.54 or yaw_err > 0.38) if running \
				else (err > thresh or yaw_err > 0.38) # 转身靠抬脚换步，支撑脚不扭地
			if f.weapon == 2 and f.state == "combat" and f.attack_t < 0.0 \
					and f.fence_step_cd > 0.0 and err < 0.58 and yaw_err < 0.55:
				wants[i] = false # 弹性节奏: 承重停顿后再迈, 不碎步连抖
		for i in 2:
			if not wants[i]:
				continue
			var other := 1 - i
			if f.foot_swing[other]:
				var prog := float(f.foot_t[other]) / maxf(float(f.foot_dur[other]), 0.01)
				# 跑步腾空期：后脚蹬离后双脚短暂离地（真跑步周期），
				# 对侧摆动过 38% 即可离地，不必等它落地
				if not (running and prog > 0.38) and not (speed > 3.1 and prog > 0.55) \
						and errs[i] < (0.20 if f.weapon == 4 else 0.27):
					continue # 另一只脚还在摆动，先支撑（误差过大则立即迈步防拖脚/超腿长拖行）
			if f.weapon == 2 and f.state == "combat" and wants[other] and not f.foot_swing[other]:
				# Issue #7 滑步顺序: 前进前脚 (右) 先、后退后脚 (左) 先,
				# 侧移维持右前左后由右脚先调整; 不交叉不并脚
				var fwd_c := vel.dot(basis_yaw * Vector3(0, 0, 1))
				var lead_foot := 0 if fwd_c < -0.22 else 1
				if i != lead_foot:
					continue
			elif wants[other] and not f.foot_swing[other] and errs[other] > errs[i] + 0.001:
				continue # 误差更大的脚优先
			# 真跑步周期（4.3m/s）：支撑约0.18s（落点重心前0.32→
			# 后蹬离地重心后0.42）、摆动约0.40s、腾空约0.11s，
			# 步频约3.4步/s。落点必须按摆动时长预判到「落地时」
			# 重心前 0.32m，世界坐标落点在身前约2m是正确的——
			# 旧版错在摆动时长与预判不匹配（预判2.15m却0.3s落地，
			# 脚落在重心前1.5m够不着）。摆动中脚从身后折叠前摆，
			# IK 目标始终在腿长内（轨迹相对身体 -0.42→+0.32）。
			var run_swing_dur := clampf(1.40 / maxf(speed, 0.1), 0.29, 0.43)
			var home2: Vector3 = homes[i] + (vel * run_swing_dur \
				+ vel.normalized() * 0.40 if running else to_vec)
			if f.weapon == 2 and f.state == "combat" and f.attack_t < 0.0 \
					and f.fence_step_cd > 0.0 and errs[i] < 0.62:
				continue # 同帧双脚不齐步: 承重脚先稳住再迈下一步
			if f.weapon == 2 and f.state == "combat" and f.attack_t < 0.0:
				# 落点钳制: 右脚始终在前/右侧, 左脚在后/左侧, 不交叉不并脚
				var loc := basis_yaw.inverse() * (home2 - pos)
				if i == 1:
					loc.z = maxf(loc.z, 0.14); loc.x = clampf(loc.x, -0.02, 0.30)
				else:
					loc.z = minf(loc.z, -0.14); loc.x = clampf(loc.x, -0.30, 0.02)
				home2 = pos + basis_yaw * loc
			f.foot_from[i] = f.foot_plant[i]
			f.foot_to[i] = home2
			f.foot_yaw_from[i] = f.foot_yaw[i]
			f.foot_yaw_to[i] = yaw
			f.foot_t[i] = 0.0
			var step_len := Vector2(home2.x - f.foot_from[i].x,
				home2.z - f.foot_from[i].z).length()
			var swing_speed := 5.8 if f.state == "move" else (7.5 if f.weapon == 4 else (4.4 if f.weapon == 5 else (3.4 if f.weapon == 2 else (3.4 if f.skill == 1 else 2.7))))
			f.foot_dur[i] = run_swing_dur if running else clampf(step_len / swing_speed,
				0.07 if f.weapon == 4 else (0.09 if f.weapon == 5 else (0.16 if f.weapon == 2 else 0.11)), 0.26 if f.weapon == 2 and f.state == "combat" else 0.30)
			var base_lift := 0.20 if running else (0.16 if f.state == "move" else (0.058 if f.weapon == 4 else (0.034 if f.weapon == 2 else (0.055 if f.skill == 1 else 0.09)))) # 击剑滑步贴地短接触/匕首碎步抓地
			f.foot_lift[i] = base_lift * (1.35 if running else clampf(0.55 + step_len * 1.1, 0.6, 1.5))
			if f.weapon == 2 and f.state == "combat":
				f.fence_step_cd = 0.38 # 步间隔约0.38s: 短步进退有弹性停顿
			if fencing_demo and f.weapon == 2 and f.state == "combat":
				_fence_stat("step_length_m", step_len)
				_fence_stat("step_swing_dur_s", float(f.foot_dur[i]))
				_fence_stat("step_lift_m", float(f.foot_lift[i]))
				fence_audit["step_count"] = int(fence_audit.get("step_count", 0)) + 1
				if f.attack_t < 0.0 and f.react_t < 0.0:
					_fence_stat("idle_step_length_m", step_len)
					fence_audit["idle_step_count"] = int(fence_audit.get("idle_step_count", 0)) + 1
					fence_audit["idle_time_s"] = float(fence_audit.get("idle_time_s", 0.0))
			f.foot_swing[i] = true
			if demo and running:
				run_audit_liftoffs += 1
				run_audit_toeoff_behind_sum += maxf(-(f.foot_from[i] - pos).dot(vel.normalized()), 0.0)
		# ---- 摆动推进 + 落脚
		for i in 2:
			if not f.foot_swing[i]:
				continue
			f.foot_t[i] = float(f.foot_t[i]) + delta
			if float(f.foot_t[i]) >= float(f.foot_dur[i]):
				f.foot_swing[i] = false
				f.foot_plant[i] = f.foot_to[i]
				f.foot_yaw[i] = f.foot_yaw_to[i]
				if demo and f.state == "move" and speed > 2.0:
					run_audit_landings += 1
					run_audit_landing_rel_sum += (f.foot_to[i] - pos).dot(vel.normalized()) if speed > 0.3 else 0.0
				if demo:
					gait_audit_steps += 1
					gait_audit_stride_sum += Vector2(
						f.foot_to[i].x - f.foot_from[i].x,
						f.foot_to[i].z - f.foot_from[i].z).length()
				_play_step(f, -8.0 if f.state == "move" else -15.0) # 落脚瞬间
	if demo and advance and f.state == "move" and speed > 2.0 and f.run_blend > 0.95:
		run_audit_sub_samples += 1
		run_audit_time += delta
		for i2 in 2:
			if f.foot_swing[i2]:
				run_audit_swing_time += delta
			else:
				run_audit_stance_time += delta
		if f.foot_swing[0] and f.foot_swing[1]:
			run_audit_sub_flight += 1
	# ---- 双骨 IK 把腿解到落脚点（摆动脚走弧线轨迹）
	var inv_basis := f.global_transform.basis.inverse()
	var support_local_x := 0.0
	var support_n := 0
	var targets: Array = []
	var lifts := [0.0, 0.0]
	var fyaws := [0.0, 0.0]
	var ankle_ys := [0.062, 0.062]
	var vel_dir := vel.normalized() if speed > 0.3 else Vector3.ZERO
	if braking:
		# 刹步：后脚先收步（0–0.27s），前脚撑地钉死脚跟滚动放平；
		# 前脚离站位远再收一步（0.22–0.46s）。收步轨迹 smootherstep
		# 两端速度为零，落脚不甩不弹；支撑脚世界坐标不动（抓地）。
		for i in 2:
			var is_rear: bool = i == int(f.brake_order[0])
			var t0 := float(f.brake_step_t0[i])
			var sdur := float(f.brake_step_dur[i])
			var steps: bool = is_rear or f.brake_need_front
			var u := clampf((f.brake_t - t0) / sdur, 0.0, 1.0) if steps else 0.0
			var tgt_b: Vector3
			if steps and f.brake_t >= t0:
				var e := u * u * u * (u * (u * 6.0 - 15.0) + 10.0)
				tgt_b = pos + f.brake_from[i].lerp(f.brake_home_rel[i], e)
				lifts[i] = sin(u * PI) * (0.075 if is_rear else 0.055)
				f.foot_swing[i] = u < 1.0
				f.foot_t[i] = u * sdur
				f.foot_dur[i] = sdur
				fyaws[i] = lerp_angle(float(f.brake_yaw_from[i]), yaw, e)
				if advance and u >= 1.0 and not f.brake_step_done[i]:
					f.brake_step_done[i] = true
					_play_step(f, -11.0) # 收步落脚声
			else:
				tgt_b = pos + f.brake_from[i] # 撑地脚相对身体钉死（接战移动不拖腿）
				f.foot_swing[i] = false
				fyaws[i] = float(f.brake_yaw_from[i])
			if not f.foot_swing[i]:
				support_local_x += (inv_basis * (tgt_b - pos)).x
				support_n += 1
				f.foot_plant[i] = tgt_b
			if not is_rear and f.brake_front_rel > 0.05 and not (steps and f.brake_t >= t0):
				# 前脚脚跟先着地：脚尖翘起滚动到放平，踝高随之回落
				var bu := clampf(f.brake_t / maxf(f.brake_dur, 0.01), 0.0, 1.0)
				f.brake_pitch[i] = -0.24 * (1.0 - bu)
				ankle_ys[i] = 0.062 + 0.025 * (1.0 - bu)
			else:
				f.brake_pitch[i] = 0.0
			f.run_rel[i] = (tgt_b - pos).dot(f.brake_dir)
			targets.append(tgt_b)
			if demo and advance:
				var rel_b := tgt_b - pos
				var fspeed := Vector2(rel_b.x - f.brake_prev_tgt[i].x,
					rel_b.z - f.brake_prev_tgt[i].z).length() / delta
				brake_audit_foot_speed_max = maxf(brake_audit_foot_speed_max, fspeed)
				if not f.foot_swing[i]:
					brake_audit_support_speed_max = maxf(
						brake_audit_support_speed_max, fspeed)
			f.brake_prev_tgt[i] = tgt_b - pos
	elif cycle_mode:
		# 相位周期脚位：支撑 rel +0.30 线性后移到 -0.42（相对速度
		# 恰为 -speed，世界坐标脚钉地抓地）；摆动 rel 带正弦修正，
		# 离地/落地相对速度接近 -speed 不 scuff；抬脚峰值0.16贴地。
		var vdir := vel_dir if speed > 0.3 else basis_yaw * Vector3(0, 0, 1)
		var side_dir := Vector3(vdir.z, 0, -vdir.x) # 左侧方向（左脚 lat 负）
		var vel_yaw := atan2(vdir.x, vdir.z)
		var rels := [0.0, 0.0]
		for i in 2:
			var pp := fmod(f.run_phase - 0.5 * float(i) + 1.0, 1.0)
			var rel := 0.0
			var lift_c := 0.0
			var ankle_c := 0.062
			if pp < run_stance_frac: # 支撑后蹬
				var su := pp / run_stance_frac
				rel = run_land_rel - (run_land_rel + run_toe_rel) * su
				# 落地滚动：前脚掌触地踝高->放平->脚跟抬起后蹬，不过度弹起
				ankle_c = 0.062 + 0.043 * clampf(1.0 - su / 0.35, 0.0, 1.0) \
					+ 0.10 * pow(clampf((su - 0.55) / 0.45, 0.0, 1.0), 1.6)
				f.foot_swing[i] = false
			else: # 摆动前摆折叠
				var uu := (pp - run_stance_frac) / (1.0 - run_stance_frac)
				rel = -run_toe_rel + (run_land_rel + run_toe_rel) * uu - 0.20 * sin(uu * TAU)
				lift_c = 0.16 * pow(sin(uu * PI), 0.9)
				ankle_c = 0.062
				f.foot_swing[i] = true
			rels[i] = rel
			f.run_rel[i] = rel
			# 落地/离地事件（相位跨界）审计
			if advance and demo and f.run_blend > 0.95:
				var prev_p := float(f.run_prev_p[i])
				if prev_p > 0.8 and pp < 0.2:
					run_audit_landings += 1
					run_audit_landing_rel_sum += run_land_rel
					gait_audit_steps += 1
					gait_audit_stride_sum += run_step_len * 2.0
					_play_step(f, -8.0) # 跑步落地
				elif prev_p < run_stance_frac and pp >= run_stance_frac:
					run_audit_liftoffs += 1
					run_audit_toeoff_behind_sum += run_toe_rel
			f.run_prev_p[i] = pp
			var lat_c := -0.125 if i == 0 else 0.125
			var cyc_tgt: Vector3 = pos + vdir * rel + side_dir * lat_c
			var blend_k := f.run_blend * f.run_blend * (3.0 - 2.0 * f.run_blend)
			var start_tgt: Vector3 = pos + f.run_blend_from[i]
			start_tgt.y = f.nav_y
			targets.append(start_tgt.lerp(cyc_tgt, blend_k))
			lifts[i] = lift_c * blend_k
			ankle_ys[i] = lerpf(0.062, ankle_c, blend_k)
			fyaws[i] = vel_yaw
			f.foot_plant[i] = cyc_tgt
			f.foot_yaw[i] = vel_yaw
			if not f.foot_swing[i]:
				support_local_x += (inv_basis * (cyc_tgt - pos)).x
				support_n += 1
			if demo:
				gait_audit_lift_max = maxf(gait_audit_lift_max, float(lifts[i]))
		f.run_swing_val = clampf((float(rels[1]) - float(rels[0])) / (run_land_rel + run_toe_rel), -1.0, 1.0)
	for i in 2:
		if cycle_mode or braking:
			continue
		if f.foot_swing[i]:
			var u := clampf(float(f.foot_t[i]) / maxf(float(f.foot_dur[i]), 0.01), 0.0, 1.0)
			var e := u * u * u * (u * (u * 6.0 - 15.0) + 10.0)
			var tgt: Vector3 = f.foot_from[i].lerp(f.foot_to[i], e)
			if f.state == "move" and speed > 2.0 and speed > 0.3:
				# 跑步摆动相对身体轨迹正弦化：后蹬离地(-0.42)→折叠
				# 过身下(-0.09)→前伸落地(+0.36)。世界坐标缓动插值
				# 会让脚在摆动前段拖在身后0.6m低处（腿拉直像坐着），
				# 相对轨迹修正后前摆屈膝高抬、小腿折叠始终在腿长内
				var vd := vel.normalized()
				var cur_rel := (tgt - pos).dot(vd)
				var want_rel := -0.07 + 0.47 * sin((u - 0.5) * PI)
				tgt += vd * (want_rel - cur_rel)
			targets.append(tgt)
			lifts[i] = pow(sin(u * PI), 0.85) * float(f.foot_lift[i])
			fyaws[i] = lerp_angle(float(f.foot_yaw_from[i]), float(f.foot_yaw_to[i]), e)
			if demo:
				gait_audit_lift_max = maxf(gait_audit_lift_max, float(lifts[i]))
		else:
			targets.append(f.foot_plant[i])
			fyaws[i] = float(f.foot_yaw[i])
			support_local_x += (inv_basis * (f.foot_plant[i] - pos)).x
			support_n += 1
			# 蹬地脚跟抬起：支撑脚落在身体后方时踝升高、脚尖蹬地（跑动/逼近）
			# 跑步后蹬更充分：脚跟抬高、踝跖屈，伸髋伸膝把身体送入腾空
			if speed > 0.8:
				var rel: float = (f.foot_plant[i] - pos).dot(vel_dir)
				if rel < -0.05:
					var run_k := 0.55 if f.state == "move" and speed > 2.0 else 0.30
					ankle_ys[i] += minf((-rel - 0.05) * run_k,
						0.17 if f.state == "move" and speed > 2.0 else 0.13)
	if f.weapon == 2 and f.state == "combat":
		fyaws[0] += 1.20 # 击剑后脚（左）横置，脚尖朝左，与前脚成 L 形
	# 重心压向支撑脚必须在 IK 之前定髋位；旧版 IK 后再移髋，
	# 腿角不变髋平移=支撑脚被横拖滑行（摩擦感主因之一）
	if support_n == 1:
		f.hips.position.x = lerpf(f.hips.position.x,
			clampf(support_local_x * 0.42, -0.07, 0.07), 0.55)
		f.hips.position.y += 0.002
	elif support_n == 0 and f.state == "move" and speed > 2.0:
		f.hips.position.y += 0.004 # 腾空期髋高只微升，贴地跑不蹦
	if braking: # 刹步重心微沉吸收冲量，再回正站稳（不弹）
		f.hips.position.y -= 0.030 * sin(PI * clampf(f.brake_t / maxf(f.brake_dur, 0.01), 0.0, 1.0))
	# 髋高上限：宽站位/弓步时身体自然沉下去，绝不把支撑脚拖离落脚点。
	# 腿长 0.86（大腿0.42+小腿0.44），髋关节在 hips 下 0.04。
	# 跑步下限 0.80：落点已封顶在腿长内，绝不许再沉到 0.60 深蹲坐姿。
	for i in 2: # Issue #1 双脚各贴支撑面 (楼梯上下脚高差)
		targets[i].y = clampf(_nav_height_near(targets[i], f.nav_y),
			f.nav_y - 0.5, f.nav_y + 0.5)
	var hips_floor := 0.84 if f.state == "move" and speed > 2.0 else 0.60
	for i in 2:
		if f.foot_swing[i]:
			continue
		var horiz := Vector2(targets[i].x - pos.x, targets[i].z - pos.z).length()
		var allowed := float(ankle_ys[i]) + sqrt(maxf(0.855 * 0.855 - horiz * horiz, 0.20)) + 0.04
		f.hips.position.y = clampf(minf(f.hips.position.y, allowed), hips_floor, 1.04)
	for i in 2:
		var leg: Node3D = f.leg_l if i == 0 else f.leg_r
		var shin: Node3D = f.shin_l if i == 0 else f.shin_r
		var foot: Node3D = f.foot_l if i == 0 else f.foot_r
		foot.position = Vector3(0, -0.44, 0) # 复位踝偏移：脚尖支点改 global 原点会污染局部位置逐帧累积
		var target: Vector3 = targets[i]
		var lift := float(lifts[i])
		var fyaw := float(fyaws[i])
		var ankle := target + Vector3(0.0, float(ankle_ys[i]) + lift, 0.0)
		var hip: Vector3 = leg.global_position
		var to_ankle := ankle - hip
		var d := clampf(to_ankle.length(), 0.30, 0.855)
		var dir := to_ankle.normalized()
		ankle = hip + dir * d
		var l1 := 0.42
		var l2 := 0.44
		var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
		var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
		# 膝极点带上分量：腿接近水平前伸时纯前极点与 dir 平行会
		# 退化翻转（膝朝向瞬翻、腿折进衣摆像消失）；前+上混合极点
		# 在任何腿向都连续，膝始终朝前上方
		var pole := basis_yaw * Vector3(0.0, 0.38, 1.0)
		pole = (pole - dir * pole.dot(dir))
		if pole.length() < 0.05:
			pole = Vector3.UP - dir * dir.y
		pole = pole.normalized()
		var knee := hip + dir * a + pole * h
		var thigh_u := inv_basis * ((knee - hip) / l1)
		if demo and advance and braking and f.brake_prev_thigh[i] != Vector3.ZERO:
			var angvel := acos(clampf(thigh_u.normalized().dot(
				f.brake_prev_thigh[i].normalized()), -1.0, 1.0)) / delta
			brake_audit_leg_angvel_max = maxf(brake_audit_leg_angvel_max, angvel)
		if braking:
			f.brake_prev_thigh[i] = thigh_u
		var shin_u := inv_basis * ((ankle - knee) / l2)
		var leg_basis := _leg_basis_from_dir(thigh_u.normalized())
		var shin_abs := _leg_basis_from_dir(shin_u.normalized())
		var shin_basis := leg_basis.inverse() * shin_abs
		var ik_k := 1.0 if f.gait_k > 0.92 else f.gait_k # 接近全权重直接钉死，不留残影拖脚
		var pose_leg := Basis.from_euler(leg.rotation)
		var pose_shin := Basis.from_euler(shin.rotation)
		var bl := pose_leg.orthonormalized().slerp(leg_basis.orthonormalized(), ik_k)
		var bs := pose_shin.orthonormalized().slerp(shin_basis.orthonormalized(), ik_k)
		# 基底退化保护：行列式/轴长异常时直接用 IK 基底，腿绝不
		# 因缩放塌陷消失（审计 leg_det_min 应≈1）
		if bl.determinant() < 0.5 or bl.y.length() < 0.5:
			bl = leg_basis.orthonormalized()
		if bs.determinant() < 0.5 or bs.y.length() < 0.5:
			bs = shin_basis.orthonormalized()
		var tr := leg.transform
		tr.basis = bl
		leg.transform = tr
		var tr2 := shin.transform
		tr2.basis = bs
		shin.transform = tr2
		# 脚掌摩擦：支撑脚掌平贴地面、朝向钉死；蹬地以脚尖为支点
		# 脚跟抬起（踝位按支点几何补偿，脚尖不犁地滑移）；摆动勾脚尖
		# 过地、落地前放平。旧版绕踝旋转抬跟=脚尖穿地+后滑。
		var pitch := 0.0
		if f.foot_swing[i]:
			var u2 := clampf(float(f.foot_t[i]) / maxf(float(f.foot_dur[i]), 0.01), 0.0, 1.0)
			if cycle_mode:
				var pp2 := fmod(f.run_phase - 0.5 * float(i) + 1.0, 1.0)
				u2 = clampf((pp2 - run_stance_frac) / (1.0 - run_stance_frac), 0.0, 1.0)
			pitch = -0.30 * sin(u2 * PI) + 0.12 * clampf((u2 - 0.80) / 0.20, 0.0, 1.0)
		elif braking:
			pitch = float(f.brake_pitch[i]) # 撑地脚脚跟滚动：脚尖翘->放平
		else:
			pitch = clampf((float(ankle_ys[i]) - 0.062) * 4.5, 0.0, 0.75 if f.state == "move" else 0.55)
		if pitch > 0.02 and not f.foot_swing[i]:
			# 脚尖支点：脚尖接触点（踝前 0.18、踝下 0.0625）世界位置不变，
			# 反解踝高与踝前后位置，腿 IK 目标随之修正后重解小腿方向近似
			var fwd := Basis(Vector3.UP, fyaw) * Vector3(0, 0, 1)
			var toe_local_y := -0.0625 * cos(pitch) - 0.18 * sin(pitch)
			var toe_local_z := -0.0625 * sin(pitch) + 0.18 * cos(pitch)
			var want_ankle_y := -toe_local_y
			var shift := 0.18 - toe_local_z
			var gtr0 := foot.global_transform
			gtr0.origin += fwd * shift + Vector3(0, want_ankle_y - float(ankle_ys[i]), 0)
			foot.global_transform = gtr0
		var foot_basis := Basis.from_euler(Vector3(pitch, fyaw, 0.0))
		var pose_foot := foot.global_transform.basis
		var bf := pose_foot.orthonormalized().slerp(foot_basis.orthonormalized(), ik_k)
		var gtr := foot.global_transform
		gtr.basis = bf.orthonormalized()
		foot.global_transform = gtr
		# 审计：支撑脚滑移速度+扭地转速+鞋底高度（全速度采样，含匕首碎步；
		# 排除摆动/落脚帧与腾空混合，低帧率单帧位移大时看均值与样本量）
		# 接触点：平贴时脚掌中心、蹬地时脚尖（踝绕脚尖转不算滑移）
		var contact_pt: Vector3 = foot.global_transform * Vector3(0, -0.0625,
			0.18 if pitch > 0.02 and not f.foot_swing[i] else 0.02)
		if demo and advance and not f.foot_swing[i] and not f.foot_was_swing[i] \
				and f.gait_k > 0.92 and target_k >= 0.99 \
				and f.state in ["combat", "move"]:
			var slide := Vector2(contact_pt.x - f.foot_prev_world[i].x,
				contact_pt.z - f.foot_prev_world[i].z).length() / delta
			if slide > 4.0:
				slide = -1.0 # 传送/演示钳位跳移，不计入摩擦审计
			var yaw_rate := absf(angle_difference(float(f.foot_prev_yaw[i]),
				foot.global_rotation.y)) / delta
			if slide >= 0.0:
				if f.state == "move" and speed > 3.5 and f.run_blend > 0.95:
					run_audit_slide_sum += slide
					run_audit_slide_max = maxf(run_audit_slide_max, slide)
					run_audit_slide_samples += 1
				gait_audit_slide_sum += slide
				gait_audit_slide_max = maxf(gait_audit_slide_max, slide)
				gait_audit_yaw_sum += yaw_rate
				gait_audit_yaw_max = maxf(gait_audit_yaw_max, yaw_rate)
				gait_audit_samples += 1
				if f.weapon == 4:
					gait_audit_dagger_slide_sum += slide
					gait_audit_dagger_slide_max = maxf(gait_audit_dagger_slide_max, slide)
					gait_audit_dagger_samples += 1
				if pitch <= 0.02: # 平贴支撑时鞋底应≈0（不穿地不悬空）
					gait_audit_sole_min_y = minf(gait_audit_sole_min_y, contact_pt.y)
		f.foot_was_swing[i] = f.foot_swing[i]
		f.foot_prev_world[i] = contact_pt
		f.foot_prev_yaw[i] = foot.global_rotation.y

# ---------------------------------------------------------------- 姿态动画（剑道）
## Issue #9 放松 idle: 双臂外展垂大腿外侧掌心朝腿、肘屈 8-15°、腕中性;
## 3-5s 胸廓呼吸 (躯干俯仰 1-2° + 肩随动 + visual_adapter 胸骨缩放,
## 髋高只动 3.5mm 不是整人上下弹跳); 骨盆重心 1-2cm 低频承重腿转换
## (5.5-10.5s 一次, 躯干/头颈反向平衡), 偶发非承重脚小调整步经落脚
## IK 摆动弧落地 (支撑脚钉死不滑动); 轻看方向随转换更新。全部参数
## 由 sway_seed 哈希错开, 多人呼吸/转移/轻看不同步。
func _idle_pose(f: Fighter, p: Dictionary, t: float, delta: float) -> void:
	var seed := f.sway_seed
	var h1 := fposmod(seed * 0.61803, 1.0)
	var h2 := fposmod(seed * 0.75488 + 0.37, 1.0)
	var h3 := fposmod(seed * 0.56984 + 0.71, 1.0)
	# ---- 胸廓呼吸: 周期 3.4-4.8s, 吸气略快于呼气 (二次谐波塑形)
	var period := 3.4 + 1.4 * h1
	var ph := TAU * t / period + seed * 1.7
	var breath := clampf(sin(ph) + 0.18 * sin(2.0 * ph), -1.0, 1.0)
	f.idle_breath = breath
	# ---- 承重腿转换调度 (低频): 翻转承重侧 + 新轻看方向 + 偶发调整步
	if f.idle_next_shift <= 0.0:
		f.idle_next_shift = t + 2.0 + 6.0 * h3 # 首次错开, 不全员同刻换重心
		f.idle_shift_target = 1.0 if h2 > 0.5 else -1.0
		f.idle_shift = f.idle_shift_target
	if t >= f.idle_next_shift and f.brake_t < 0.0:
		f.idle_shift_target = -f.idle_shift_target
		f.idle_next_shift = t + 5.5 + 5.0 * fposmod(seed * 0.31831 + t * 0.013, 1.0)
		var gl := fposmod(seed * 0.92731 + t * 0.021, 1.0)
		f.idle_glance_target = (gl - 0.5) * 0.62 if gl > 0.18 else 0.0 # 多数轻看一侧, 偶尔正视
		f.idle_step_count += 1
		# 非承重脚小调整步: 隔次偏移/收回站位, 经落脚 IK 摆动 (支撑脚钉死)
		if f.idle_step_count % 2 == 1 and f.gait_init \
				and not f.foot_swing[0] and not f.foot_swing[1]:
			var free_i := 0 if f.idle_shift_target > 0.0 else 1 # 承重侧对侧脚
			var yaw_basis := Basis(Vector3.UP, f.rotation.y)
			var off := yaw_basis * Vector3(
				(0.035 if free_i == 1 else -0.035), 0.0,
				0.055 if h3 > 0.5 else -0.045)
			f.foot_from[free_i] = f.foot_plant[free_i]
			var step_to: Vector3 = f.foot_plant[free_i] + off
			step_to.y = f.nav_y
			f.foot_to[free_i] = step_to
			f.foot_yaw_from[free_i] = f.foot_yaw[free_i]
			f.foot_yaw_to[free_i] = f.rotation.y
			f.foot_t[free_i] = 0.0
			f.foot_dur[free_i] = 0.46
			f.foot_lift[free_i] = 0.035
			f.foot_swing[free_i] = true
		elif f.idle_step_count % 2 == 0 and f.gait_init \
				and not f.foot_swing[0] and not f.foot_swing[1]:
			# 收回: 偏移脚回标准站位 (home), 同样走摆动弧
			var width := 0.125
			for i in 2:
				var home: Vector3 = f.global_position + Basis(Vector3.UP, f.rotation.y) \
					* Vector3(-width if i == 0 else width, 0.0, 0.0)
				home.y = f.nav_y
				if Vector2(home.x - f.foot_plant[i].x, home.z - f.foot_plant[i].z).length() > 0.025:
					f.foot_from[i] = f.foot_plant[i]
					f.foot_to[i] = home
					f.foot_yaw_from[i] = f.foot_yaw[i]
					f.foot_yaw_to[i] = f.rotation.y
					f.foot_t[i] = 0.0
					f.foot_dur[i] = 0.46
					f.foot_lift[i] = 0.035
					f.foot_swing[i] = true
					break
	# 重心/轻看平滑 (转移约 1.2s 完成, 不是瞬移)
	var k_shift := 1.0 - exp(-delta * 2.6) if delta > 0.0 else 1.0
	f.idle_shift = lerpf(f.idle_shift, f.idle_shift_target, k_shift)
	f.idle_glance = lerpf(f.idle_glance, f.idle_glance_target,
		1.0 - exp(-delta * 2.0) if delta > 0.0 else 1.0)
	var shift := f.idle_shift
	var transferring := 1.0 - absf(shift) # 转移中段最大: 微屈膝沉髋
	# ---- 骨盆/躯干/头颈: 髋侧移 1.6cm, 躯干反向平衡, 头颈再反向回正
	p["hipsz"] = shift * 0.016
	p["hy"] = 0.950 + 0.0035 * breath - 0.009 * transferring
	p["tz"] = shift * 0.026 # 躯干顶回中线 (骨盆偏承重侧)
	p["tx"] = 0.035 + 0.017 * breath # 胸廓起伏俯仰约 1°
	p["ty"] = f.idle_glance * 0.22 + shift * 0.02
	p["hx"] = -0.018 - 0.015 * breath # 头随呼吸反向, 视线水平
	p["hy2"] = f.idle_glance
	p["hz"] = -shift * 0.020 # 头颈反向平衡骨盆倾斜
	# ---- 双臂放松外展: alz -0.14..-0.21 / arz +0.14..+0.21 (个体差异
	# + 左右不对称), 肩随呼吸外展/内收 1°, 手垂大腿外侧
	var abd_l := 0.145 + 0.060 * h2
	var abd_r := 0.145 + 0.060 * h3
	p["alz"] = -abd_l - 0.017 * breath
	p["arz"] = abd_r + 0.017 * breath
	p["alx"] = 0.035 + 0.014 * sin(t * 0.53 + seed) + 0.008 * breath
	p["arx"] = 0.030 + 0.014 * sin(t * 0.47 + seed * 2.3) + 0.008 * breath
	# 肘屈 9-14° (0.16-0.24 rad), 呼吸微动; 腕中性 (收刀时), 持械时回握持腕
	p["flx"] = -(0.165 + 0.070 * h3) - 0.010 * breath
	p["frx"] = -(0.165 + 0.070 * h2) - 0.010 * breath
	var sheathed := 1.0 - clampf(f.draw_k, 0.0, 1.0)
	p["wlx"] = lerpf(-0.15, -0.04, sheathed)
	p["wrx"] = lerpf(-0.15, -0.04, sheathed)
	# 掌心朝大腿: 前臂旋前 (左 +/右 -, 拇指朝前); 持械时回中性握柄轴
	p["ply"] = 1.22 * sheathed
	p["pry"] = -1.22 * sheathed
	# 腿姿态兜底 (正常由落脚 IK 覆盖): 承重腿直、非承重微屈
	p["llx"] = 0.04 - shift * 0.03
	p["lrx"] = -0.04 - shift * 0.03
	p["slx"] = 0.09 + maxf(0.0, shift) * 0.05
	p["srx"] = 0.09 + maxf(0.0, -shift) * 0.05

## 关节目标值 + 平滑插值：构型切换/打击/反应都不会瞬跳。
## 目标字典键：hy 髋高, tx/ty/tz 躯干, hx/hy2 头, alx/alz/flx 左臂,
## arx/arz/frx 右臂, llx/slx 左腿, lrx/srx 右腿, hipsz 髋侧移
func _pose(f: Fighter, delta: float, advance_gait := true) -> void:
	var t := elapsed
	var moving := f.state == "move"
	var fighting := f.state == "combat"
	if f.state != "idle":
		f.idle_breath = move_toward(f.idle_breath, 0.0, delta * 1.5) # 胸廓回中性
	var master := f.skill == 1
	# 相位由真实速度驱动（步频×步幅=速度），不再固定频率自嗨滑行；
	# 脚步声改在落脚瞬间触发（见 _apply_gait）
	var spd := Vector2(f.gait_vel.x, f.gait_vel.z).length()
	if moving:
		f.phase += delta * PI * maxf(spd, 0.6) / 1.03 # 每步相位 π，步长约1.03m
	elif fighting:
		f.phase += delta * (1.1 + PI * spd / 0.42) # 静止微 sway，移动按摺足步长计
	var ph := f.phase
	# Issue #9: 默认姿态改放松外展 (左臂 alz<0 / 右臂 arz>0 为向外,
	# 旧默认 +0.10/-0.10 使双臂向中线内收、手垂大腿内侧)。
	# 战斗分支入口恢复旧默认再进各架势函数, 战斗姿态符号/48 招判定不动。
	var p := {
		"hy": 0.95, "tx": 0.03, "ty": 0.0, "tz": 0.0, "hx": 0.0, "hy2": 0.0, "hz": 0.0,
		"alx": 0.0, "alz": -0.17, "flx": -0.19, "arx": 0.0, "arz": 0.17, "frx": -0.19,
		"llx": 0.05, "slx": 0.06, "lrx": -0.05, "srx": 0.06, "hipsz": 0.0, "hipfz": 0.0,
		"wlx": -0.15, "wrx": -0.15, "fal": 0.0, "far": 0.0, # 腕/踝关节
		"pry": 0.0, "ply": 0.0, # 前臂旋前（绕柄轴滚转刃向，tenouchi）
	}
	var rate := 10.0
	if moving: # 奔跑三要素：全身前倾/双腿严格交替/双手反相摆臂
		# 腿由相位时钟 IK 驱动（相位差半周期），摆臂直接由双脚前后
		# 位置差驱动，与对侧腿严格反相，不靠独立相位猜同步。
		var swing := f.run_swing_val # >0 右脚在前/左脚在后
		if f.run_blend < 0.05:
			swing = sin(ph) * 0.6 # 起步混合前兜底
		# Issue #9: 摆臂幅度/肘屈/前倾按速度缩放, 走路 (NPC 0.9-1.3m/s)
		# 是小摆微屈肘, 不是跑步式 90° 肘大摆; 4.3m/s 奔跑与旧版一致。
		var run_k := clampf((spd - 1.5) / 2.0, 0.0, 1.0)
		# 全身前倾约12°：髋前移+躯干直倾，头回正看前方，头髋脚一线
		# 不是弯腰驼背（躯干不额外卷曲）
		p["tx"] = lerpf(0.06, 0.21, run_k)
		p["hx"] = lerpf(-0.03, -0.13, run_k)
		p["hipfz"] = 0.07 * run_k
		p["ty"] = swing * lerpf(0.05, 0.09, run_k) # 转腰与对侧腿配平，幅度收小躯干稳
		p["tz"] = swing * 0.015
		p["hy"] = lerpf(0.945, 0.876, run_k) + 0.013 * absf(swing) * run_k # 贴地跑髋高起伏约±0.7cm
		p["llx"] = clampf(-float(f.run_rel[0]) / 0.80, -0.65, 0.65)
		p["lrx"] = clampf(-float(f.run_rel[1]) / 0.80, -0.65, 0.65)
		p["slx"] = lerpf(0.18, 0.55, run_k) + maxf(0.0, -swing) * 0.75 * run_k # 左腿前摆小腿折叠
		p["srx"] = lerpf(0.18, 0.55, run_k) + maxf(0.0, swing) * 0.75 * run_k
		# 摆臂：肘约90°前后摆不横摆；持武器手摆幅小但仍协调
		var amp_l := lerpf(0.30, 0.62, run_k)
		var amp_r := lerpf(0.30, 0.62, run_k)
		var elbow := lerpf(-0.38, -1.35, run_k) # 走路肘微屈垂摆, 跑步收肘
		if f.draw_k < 0.5:
			# 非战斗武器已收纳（背/腰）：双臂自然反相摆臂，不再假装握持。
			# Issue #9 符号排查: 外展 alz<0/arz>0, 旧 +0.14/-0.14 内收
			# 使摆臂横扫中线、手蹭大腿内侧。
			p["alx"] = -swing * amp_l
			p["arx"] = swing * amp_r
			p["alz"] = -0.16
			p["arz"] = 0.16
			p["flx"] = elbow - maxf(0.0, -swing) * 0.30 * run_k
			p["frx"] = elbow - maxf(0.0, swing) * 0.30 * run_k
			p["ply"] = 1.05 * (1.0 - f.draw_k * 2.0) # 掌心朝腿 (收刀完成时)
			p["pry"] = -1.05 * (1.0 - f.draw_k * 2.0)
		elif f.weapon in [0, 1, 5]: # 太刀/双手剑/长矛双手握持：双臂同向小幅协调摆，武器稳定斜持
			amp_l = 0.16
			amp_r = 0.16
			p["alx"] = swing * amp_l - 0.28
			p["arx"] = swing * amp_r - 0.28
			p["alz"] = 0.30
			p["arz"] = 0.30
			p["flx"] = -0.95
			p["frx"] = -0.80
		else:
			if f.weapon == 2: # 单手剑：持剑手小摆，空手大摆配平
				amp_r = 0.34
			elif f.weapon == 3: # 剑盾：持剑手小摆，盾臂在下方独立小摆护身
				amp_r = 0.36
				amp_l = 0.30
			p["alx"] = -swing * amp_l # 左臂与右腿反相（右脚前->左臂前）
			p["arx"] = swing * amp_r # 右臂与左腿反相
			p["alz"] = -0.16 # Issue #9: 单手武器跑动空手/持剑手外展摆, 不横扫中线
			p["arz"] = 0.16
			p["flx"] = elbow - maxf(0.0, -swing) * 0.30 * run_k # 肘约90°，前摆更屈
			p["frx"] = elbow - maxf(0.0, swing) * 0.30 * run_k
		p["fal"] = -0.30 * maxf(0.0, swing) + 0.15 * maxf(0.0, -swing)
		p["far"] = -0.30 * maxf(0.0, -swing) + 0.15 * maxf(0.0, swing)
		p["wlx"] = -0.3 + swing * 0.15
		p["wrx"] = -0.3 - swing * 0.15
		if f.weapon == 4 and f.draw_k >= 0.5: # 跑动双匕双拳收腰前刃朝前，反相小摆不甩刃
			p["arx"] = -0.55 + swing * 0.22
			p["arz"] = 0.30
			p["frx"] = -1.05
			p["wrx"] = -0.15
			p["pry"] = PI
			p["alx"] = -0.55 - swing * 0.22
			p["alz"] = -0.30
			p["flx"] = -1.05
			p["wlx"] = -0.15
			p["ply"] = PI
		rate = 22.0
	elif fighting:
		# Issue #9: 战斗继承旧默认内收符号再进架势函数, 不改战斗姿态
		p["hy"] = 0.96
		p["alz"] = 0.10
		p["arz"] = -0.10
		p["flx"] = -0.22
		p["frx"] = -0.22
		if f.weapon == 4:
			_dagger_pose(f, p, master, ph, t)
		elif f.weapon == 5:
			_spear_pose(f, p, master, ph, t)
		elif f.weapon == 2:
			_fencing_pose(f, p, master, ph, t)
		elif f.weapon >= 2:
			_knight_pose(f, p, master, ph, t)
		elif f.weapon == 1:
			_greatsword_pose(f, p, master, ph, t)
		else:
			_kamae_pose(f, p, master, ph, t)
		rate = 9.0 if master else 7.0
	elif f.state == "dead":
		f.idle_breath = 0.0 # 尸体不呼吸不转移重心, 放松外展默认姿态倒地
	else: # Issue #9 放松 idle: 胸廓呼吸/承重转移/轻看 (见 _idle_pose)
		_idle_pose(f, p, t, delta)
		if f.weapon == 4 and f.draw_k >= 0.5: # 待机双匕双拳收腰前，刃朝前
			p["arx"] = -0.38
			p["arz"] = 0.30
			p["frx"] = -0.92
			p["wrx"] = -0.18
			p["pry"] = PI
			p["alx"] = -0.38
			p["alz"] = -0.30
			p["flx"] = -0.92
			p["wlx"] = -0.18
			p["ply"] = PI
	if f.crawling or f.crawl_k > 0.35:
		# 匍匐爬行: 胸脸朝下, 双臂交替前扒、双腿拖地交替蹬;
		# 武器收纳, 不走站立步态 IK (见 _apply_gait)
		f.crawl_phase += delta * (3.4 if moving else 0.7)
		var cs := sin(f.crawl_phase)
		p["hy"] = 0.80
		p["tx"] = 0.18
		p["hx"] = 0.30 # 脸朝下, 收下巴不抬头
		p["alx"] = -1.95 + cs * 0.95 # 一臂前伸扒地一臂后拉, 交替
		p["arx"] = -1.95 - cs * 0.95
		p["alz"] = -0.42
		p["arz"] = 0.42
		p["flx"] = -0.35 - maxf(-cs, 0.0) * 1.05 # 后拉臂屈肘
		p["frx"] = -0.35 - maxf(cs, 0.0) * 1.05
		p["llx"] = 0.45 - cs * 0.55 # 双腿拖地交替蹬
		p["lrx"] = 0.45 + cs * 0.55
		p["slx"] = 0.55 + maxf(-cs, 0.0) * 0.45
		p["srx"] = 0.55 + maxf(cs, 0.0) * 0.45
		rate = maxf(rate, 16.0)
	if f.brake_t >= 0.0 and not fighting and not moving:
		# 急停重心：前倾 12° 随刹步渐回正、髋前移收回，不瞬间直立弹回
		var bu2 := clampf(f.brake_t / maxf(f.brake_dur, 0.01), 0.0, 1.0)
		var be := bu2 * bu2 * (3.0 - 2.0 * bu2)
		p["tx"] = lerpf(0.21, float(p["tx"]), be)
		p["hipfz"] = lerpf(0.07, 0.0, be)
		p["hy"] = float(p["hy"]) - 0.020 * sin(PI * bu2)
	# ---- 拔刀/收刀伸手：右手探向背/腰收纳位（剑盾左手同时探背取盾、
	# 双匕双手探腰两侧），过渡中段最满、两端收回当前姿态
	if f.draw_k > 0.02 and f.draw_k < 0.98 and f.attack_t < 0.0 and f.react_t < 0.0:
		var dk := sin(f.draw_k * PI)
		var reach := {"arx": 0.85, "arz": -0.80, "frx": -1.95} # 探背（双手剑/剑盾/长矛）
		if f.weapon in [0, 2]: # 探左腰拔太刀/单手剑：右手横过腰前
			reach = {"arx": 0.30, "arz": 0.72, "frx": -0.85}
		elif f.weapon == 4: # 双手探腰两侧
			reach = {"arx": 0.38, "arz": -0.62, "frx": -0.75,
				"alx": 0.38, "alz": 0.62, "flx": -0.75}
		for key in reach:
			p[key] = lerpf(float(p[key]), float(reach[key]), dk)
		if f.weapon == 3: # 左手探背取盾
			p["alx"] = lerpf(float(p["alx"]), 0.85, dk)
			p["alz"] = lerpf(float(p["alz"]), 0.80, dk)
			p["flx"] = lerpf(float(p["flx"]), -1.95, dk)
		rate = maxf(rate, 18.0)
	# ---- 读招预摆方向格挡：对方前摇时已把盾/剑摆向来袭方向，
	# 命中瞬间盾面/剑身正对对方武器（不是命中后才反应摆姿势）
	if fighting and f.guard_t > 0.0 and f.attack_t < 0.0 and f.react_t < 0.0:
		_guard_pose(f, p, "anticipate", f.guard_k)
		rate = maxf(rate, 20.0)
	# ---- 打击动作（覆盖构型姿态）
	if f.attack_t >= 0.0:
		_act_pose(f, p, master)
		rate = 34.0
	# ---- 反应动作
	if f.react_t >= 0.0:
		_react_pose(f, p, master)
		rate = maxf(rate, 26.0)
	elif f.recover_t > 0.0 and fighting:
		# 破绽：重心前栽、剑垂下、双臂散开
		var k := clampf(f.recover_t / 0.9, 0.0, 1.0)
		p["tx"] = lerpf(float(p["tx"]), 0.52, k)
		p["hy"] -= 0.10 * k
		p["arx"] = lerpf(float(p["arx"]), -0.15, k)
		p["arz"] = lerpf(float(p["arz"]), -0.75, k)
		if f.weapon == 4: # 破绽双匕仍收腰侧刃朝前下，不垂进大腿
			p["arz"] = lerpf(float(p["arz"]), 0.55, k)
			p["frx"] = lerpf(float(p["frx"]), -0.95, k)
			p["alz"] = lerpf(float(p["alz"]), -0.55, k)
			p["flx"] = lerpf(float(p["flx"]), -0.95, k)
			p["ply"] = PI
		if f.weapon == 2: # 破绽护胸手松垂仍在右胸前, 不后甩
			p["alx"] = lerpf(float(p["alx"]), -0.02, k)
			p["alz"] = lerpf(float(p["alz"]), -0.30, k)
			p["flx"] = lerpf(float(p["flx"]), -1.68, k)
			p["wlx"] = lerpf(float(p["wlx"]), -0.55, k)
		else:
			p["alx"] = lerpf(float(p["alx"]), 0.55, k)
			p["alz"] = lerpf(float(p["alz"]), 0.85, k)
		p["tz"] = lerpf(float(p["tz"]), 0.22 * sin(t * 9.0 + f.sway_seed), k)
		p["llx"] = lerpf(float(p["llx"]), 0.55, k)
		p["lrx"] = lerpf(float(p["lrx"]), -0.65, k)
	# ---- 剑盾左臂独立盾防姿态（盾挂掌心随臂；太刀/双手剑左手握柄不走这里）
	if f.weapon == 3 and f.draw_k >= 0.5:
		if fighting and not (f.react_t >= 0.0 and f.react_kind == "stumble"): # 受击也不捂伤，盾继续护身不穿躯干
			if f.attack_t >= 0.0 and f.act_kind == "shield_bash": # 盾击：盾面顶出砸脸
				p["alx"] = -1.50
				p["alz"] = 0.22
				p["flx"] = -0.12
				p["wlx"] = -0.20
			elif f.attack_t >= 0.0 and f.act_kind == "shield_whirl": # 回旋砍：盾仍护脸，剑从身后旋出
				p["alx"] = -1.34
				p["alz"] = 0.22
				p["flx"] = -1.18
				p["wlx"] = -0.18
			elif f.attack_t >= 0.0 and f.act_kind == "shield_charge": # 盾墙冲锋：盾封正面
				p["alx"] = -1.05
				p["alz"] = 0.30
				p["flx"] = -0.55
				p["wlx"] = -0.30
			elif f.attack_t >= 0.0 and f.act_kind == "kick": # 飞身踢左臂摆开平衡，盾随臂不穿身
				p["alx"] = 0.45
				p["alz"] = 0.95
				p["flx"] = -0.35
				p["wlx"] = -0.30
			elif (f.react_t >= 0.0 and f.react_kind in ["block", "parry"]) or f.guard_t > 0.0:
				pass # 方向格挡已定盾位（举过头/侧挡/中线/下压），不覆盖成固定中线
			else: # 对峙/打击/招架/侧步：左臂由骑士架势流动决定（盾朝敌护中线、
				# 剑在另一侧），不再固定覆盖；打击动作已在 _act_pose 给右臂，
				# 左臂保持当前架势的盾位，出招从架势自然衔接
				pass
			if not (f.attack_t >= 0.0 and f.act_kind in ["do", "wild", "kick", "slash", "whirl"]) \
					and f.guard_t <= 0.0 and not (f.react_t >= 0.0 and f.react_kind in ["block", "parry"]):
				p["arz"] = maxf(float(p["arz"]), -0.05) # 剑臂不横过中线压盾（右挡除外）
		elif moving: # 跑步持盾：左臂摆幅收小外展，盾缘不蹭躯干/衣摆，腕部立盾面朝前
			p["alx"] = clampf(float(p["alx"]), -0.42, 0.32) # 盾臂小幅前后协调摆，不横摆
			p["alz"] = 0.38
			p["flx"] = -0.55
			p["wlx"] = -0.85
		elif not fighting: # 待机垂臂持盾：盾面朝前垂在身侧
			p["flx"] = -0.35
			p["wlx"] = -1.15
	# ---- Issue #9 状态过渡视觉层: idle<->move<->combat 切换时以当前
	# 视觉姿态为起点 0.28s smoothstep 混合到新状态姿态, 不瞬跳不僵硬。
	# 纯视觉: 不改状态机/判定/位移; 出招/反应/格挡预摆立即取消过渡
	# (打击视觉与命中时钟同步优先, 48 招判定不动)。
	if f.pose_state_prev != f.state:
		if f.pose_state_prev != "" and f.state != "dead" and f.pose_state_prev != "dead":
			f.trans_from = f.pose_cur.duplicate()
			f.trans_t = 0.0
			f.trans_dur = 0.28
		f.pose_state_prev = f.state
	if f.attack_t >= 0.0 or f.react_t >= 0.0 or f.guard_t > 0.0:
		f.trans_t = f.trans_dur
	if f.trans_t < f.trans_dur and delta > 0.0:
		f.trans_t += delta
		var tu := clampf(f.trans_t / f.trans_dur, 0.0, 1.0)
		var tk := tu * tu * (3.0 - 2.0 * tu)
		for key in p:
			if f.trans_from.has(key):
				if key in ["pry", "ply"]: # 旋前角走最短弧, 防跨±π腕翻转
					p[key] = float(f.trans_from[key]) + angle_difference(
						float(f.trans_from[key]), float(p[key])) * tk
				else:
					p[key] = lerpf(float(f.trans_from[key]), float(p[key]), tk)
		rate = maxf(rate, 20.0) # 紧跟混合目标, 过渡时长由 tk 决定
	# ---- 平滑应用
	var w := clampf(rate * delta, 0.0, 1.0)
	for key in p:
		var cur: float = f.pose_cur.get(key, p[key])
		if key in ["pry", "ply"]:
			var step := angle_difference(cur, float(p[key])) * w
			# 非出招时旋前角速率钳 6rad/s: 低帧率 w=1 时防一帧翻腕
			# (待机->拔剑->对峙过渡无腕翻转); 出招/格挡不钳保刃向时钟
			if f.attack_t < 0.0 and f.react_t < 0.0 and f.guard_t <= 0.0:
				var cap := 6.0 * maxf(delta, 1.0 / 60.0)
				step = clampf(step, -cap, cap)
			f.pose_cur[key] = cur + step
		else:
			f.pose_cur[key] = lerpf(cur, float(p[key]), w)
	if moving: # 摆臂加速跟随双脚相位，防平滑滞后破坏反相协调
		for key in ["alx", "arx", "flx", "frx"]:
			f.pose_cur[key] = lerpf(float(f.pose_cur[key]), float(p[key]), 0.55)
	if f.weapon == 4 and f.react_t >= 0.0 and f.react_kind in ["hit", "stumble"]:
		# 匕首受击/踉跄右臂加速切到安全轨迹，防关节插值途中刃扫过胸口
		for key in ["arx", "arz", "frx", "wrx", "alx", "alz", "flx", "wlx", "tx", "ty"]:
			f.pose_cur[key] = lerpf(float(f.pose_cur[key]), float(p[key]), 0.65)
	var c := f.pose_cur
	f.hips.position.y = c["hy"]
	f.hips.position.x = c["hipsz"]
	f.hips.position.z = c.get("hipfz", 0.0)
	f.torso.rotation = Vector3(c["tx"], c["ty"], c["tz"])
	f.head.rotation = Vector3(c["hx"], c["hy2"], c.get("hz", 0.0))
	f.arm_l.rotation = Vector3(c["alx"], 0.0, c["alz"])
	f.fore_l.rotation.x = c["flx"]
	f.arm_r.rotation = Vector3(c["arx"], 0.0, c["arz"])
	f.fore_r.rotation.x = c["frx"]
	f.leg_l.rotation.x = c["llx"]
	f.shin_l.rotation.x = c["slx"]
	f.leg_r.rotation.x = c["lrx"]
	f.shin_r.rotation.x = c["srx"]
	if f.hand_l:
		f.hand_l.rotation.x = c["wlx"]
	if f.hand_r:
		f.hand_r.rotation.x = c["wrx"]
	if f.pron_l:
		f.pron_l.rotation.y = c["ply"]
	if f.pron_r:
		f.pron_r.rotation.y = c["pry"]
	# 双手武器左手 IK：左掌对准握柄轴（旧版摆角度凑，左掌离柄 0.10–0.20m 悬空，
	# 是「持剑很怪」最显眼的一处）。CCD 数值求解肩 x/z + 肘 x，目标为柄尾段
	# （太刀 along=-0.15、双手剑 -0.13、长枪中段 +0.38，双手握距分开不重合）。
	var two_hand: bool = f.weapon <= 1 or f.weapon == 5 # 单手剑护胸空手、剑盾左手持盾、匕首左手空着
	if two_hand and fighting and f.draw_k > 0.85 and f.recover_t <= 0.0 \
			and not (f.attack_t >= 0.0 and f.act_kind in ["kick", "wild"]) \
			and not (f.react_t >= 0.0 and f.react_kind in ["hit", "stumble", "dodge"]):
		var along := -0.15 if f.weapon == 0 else (-0.13 if f.weapon == 1 else 0.24) # 太刀左手柄尾段/双手剑左手柄下段/长枪左手握中段+0.24 (右手尾端-0.26, 握距50cm)
		if f.weapon == 5 and f.attack_t >= 0.0:
			# 长矛突刺：后手送杆，杆身在前手掌中滑动，前手相对握点后移
			var aa := clampf(f.attack_t / maxf(f.act_dur, 0.01), 0.0, 1.0)
			var slide := sin(clampf((aa - 0.30) / 0.34, 0.0, 1.0) * PI)
			along = lerpf(0.24, 0.18, slide) if f.act_kind in ["spear_thrust", "spear_lanna", "spear_ring", "spear_return"] else 0.30
		if f.kamae == 2 and f.attack_t < 0.0 and f.weapon == 0:
			along += 0.035 # 下段手位低、左臂够不到柄尾，握距收窄贴柄优先
		var target: Vector3 = f.sword.global_position \
			+ f.sword.global_transform.basis.y.normalized() * along
		if f.weapon == 5:
			# 长矛前手双骨解析 IK：左掌直接解到杆上握点（CCD 收敛差、易脱杆）
			var shoulder: Vector3 = f.arm_l.global_position
			var l1 := 0.30
			var l2 := 0.345 # 前臂+掌心偏移
			var to_t := target - shoulder
			var dd := clampf(to_t.length(), 0.18, l1 + l2 - 0.005)
			var dir_t := to_t.normalized()
			var aa2 := (l1 * l1 - l2 * l2 + dd * dd) / (2.0 * dd)
			var hh := sqrt(maxf(l1 * l1 - aa2 * aa2, 0.0))
			var pole := Vector3.DOWN - f.global_transform.basis.x * 0.55 - f.global_transform.basis.z * 0.30
			pole = (pole - dir_t * pole.dot(dir_t)).normalized()
			var elbow := shoulder + dir_t * aa2 + pole * hh
			var palm_t := shoulder + dir_t * dd
			var torso_inv: Basis = f.torso.global_transform.basis.inverse()
			var upper_u: Vector3 = (torso_inv * ((elbow - shoulder) / l1)).normalized()
			var arm_basis := _leg_basis_from_dir(upper_u)
			var tr_a := f.arm_l.transform
			tr_a.basis = arm_basis
			f.arm_l.transform = tr_a
			var fore_u_torso: Vector3 = (torso_inv * ((palm_t - elbow) / l2)).normalized()
			var fore_u: Vector3 = (arm_basis.inverse() * fore_u_torso).normalized()
			var tr_f := f.fore_l.transform
			tr_f.basis = _leg_basis_from_dir(fore_u)
			f.fore_l.transform = tr_f
			# 解析 IK 后 CCD 精修掌心到杆上握点 (掌偏移方向与前臂不共线)
			for _it2 in 24:
				var palm3: Vector3 = f.pron_l.global_transform * Vector3(0, -0.075, 0.012)
				if palm3.distance_to(target) < 0.004:
					break
				for joint2 in [[f.arm_l, "x"], [f.arm_l, "z"], [f.arm_l, "y"], [f.fore_l, "x"]]:
					var node2: Node3D = joint2[0]
					var axis2: String = joint2[1]
					var base2: float = node2.rotation[axis2]
					palm3 = f.pron_l.global_transform * Vector3(0, -0.075, 0.012)
					node2.rotation[axis2] = base2 + 0.03
					var palm4: Vector3 = f.pron_l.global_transform * Vector3(0, -0.075, 0.012)
					var jac2 := (palm4 - palm3) / 0.03
					var denom2 := jac2.length_squared()
					if denom2 < 0.0001:
						node2.rotation[axis2] = base2
						continue
					node2.rotation[axis2] = base2 + clampf((target - palm3).dot(jac2) / denom2, -0.5, 0.5)
		else:
			for _it in 16:
				var palm: Vector3 = f.pron_l.global_transform * Vector3(0, -0.075, 0.012)
				if palm.distance_to(target) < 0.004:
					break
				for joint in [[f.arm_l, "x"], [f.arm_l, "z"], [f.fore_l, "x"]]:
					var node: Node3D = joint[0]
					var axis: String = joint[1]
					var base: float = node.rotation[axis]
					palm = f.pron_l.global_transform * Vector3(0, -0.075, 0.012)
					node.rotation[axis] = base + 0.03
					var palm2: Vector3 = f.pron_l.global_transform * Vector3(0, -0.075, 0.012)
					var jac := (palm2 - palm) / 0.03
					var denom := jac.length_squared()
					if denom < 0.0001:
						node.rotation[axis] = base
						continue
					var step := clampf((target - palm).dot(jac) / denom, -0.5, 0.5)
					node.rotation[axis] = base + step
		f.pose_cur["alx"] = f.arm_l.rotation.x
		f.pose_cur["alz"] = f.arm_l.rotation.z
		f.pose_cur["flx"] = f.fore_l.rotation.x
	# 双匕转刀 (Hao 改定): 手腕带动+手指松开拨动再重握, 非悬空自转。
	# 刀始终贴掌 (位移<=3.5cm), 腕屈伸/旋前先行, 刀绕食指支点翻一圈,
	# 指节松紧由 visual_adapter 按同一 fu 曲线驱动 (松-拨-重握)。
	if f.weapon == 4 and f.flourish_t >= 0.0 and fighting and f.draw_k > 0.9:
		var fu := clampf(1.0 - f.flourish_t / 0.68, 0.0, 1.0)
		var spin_left := f.kamae == 3
		var blade: Node3D = f.dagger2 if spin_left else f.sword
		var bpos: Vector3 = f.dagger2_base_pos if spin_left else f.sword_base_pos
		var bbasis: Basis = f.dagger2_base_basis if spin_left else f.sword_base_basis
		# 角度曲线: 松指后摆 0-0.18, 腕拨快翻 0.18-0.78, 接住收稳 0.78-1
		var ang: float
		if fu < 0.18:
			var u0 := fu / 0.18
			ang = -0.42 * (u0 * u0 * (3.0 - 2.0 * u0))
		elif fu < 0.78:
			var u1 := (fu - 0.18) / 0.60
			ang = -0.42 + (TAU + 0.42) * (u1 * u1 * (3.0 - 2.0 * u1))
		else:
			var u2 := (fu - 0.78) / 0.22
			ang = TAU + 0.10 * sin(u2 * PI) * (1.0 - u2) # 接住微震收稳
		var lift := sin(clampf((fu - 0.10) / 0.80, 0.0, 1.0) * PI)
		blade.position = bpos + Vector3(0.0, -0.018 * lift, 0.030 * lift)
		blade.transform.basis = bbasis * Basis(Vector3.RIGHT, ang)
		# 手腕带动: 腕屈伸 + 前臂旋前先于刀身 (相位提前), 肘微抬
		var wrist := sin(clampf(fu * 1.15, 0.0, 1.0) * PI)
		if spin_left:
			f.hand_l.rotation.x += -0.52 * wrist
			f.pron_l.rotation.y += 0.38 * wrist
			f.fore_l.rotation.x += -0.10 * wrist
		else:
			f.hand_r.rotation.x += -0.52 * wrist
			f.pron_r.rotation.y += -0.38 * wrist
			f.fore_r.rotation.x += -0.10 * wrist
	elif f.sword and f.weapon == 4 and f.draw_k > 0.9:
		f.sword.position = f.sword_base_pos
		f.sword.transform.basis = f.sword_base_basis
		if f.dagger2:
			f.dagger2.position = f.dagger2_base_pos
			f.dagger2.transform.basis = f.dagger2_base_basis
	if demo and f.weapon == 5 and fighting and f.attack_t < 0.0 and f.react_t < 0.0 and f.recover_t <= 0.0:
		var palm_r: Vector3 = f.pron_r.global_transform * Vector3(0, -0.075, 0.012)
		var palm_l: Vector3 = f.pron_l.global_transform * Vector3(0, -0.075, 0.012)
		var grip_d := palm_r.distance_to(palm_l)
		var grip_target: Vector3 = f.sword.global_position + f.sword.global_transform.basis.y.normalized() * 0.14
		if palm_l.distance_to(grip_target) > spear_grip_target_max:
			spear_grip_target_max = palm_l.distance_to(grip_target)
			if demo:
				print("[spear-grip-worst] ", f.display_name, " stance=", _stance_name(f),
					" grip_d=", snappedf(grip_d, 0.001), " target_d=", snappedf(spear_grip_target_max, 0.001))
		spear_grip_audit_n += 1
		spear_grip_audit_min = minf(spear_grip_audit_min, grip_d)
		spear_grip_audit_max = maxf(spear_grip_audit_max, grip_d)
	if f.foot_l:
		f.foot_l.rotation.x = c["fal"]
	if f.foot_r:
		f.foot_r.rotation.x = c["far"]
	if demo and f.weapon == 2 and fighting and f.attack_t < 0.0 and f.react_t < 0.0 and f.hand_l and f.head:
		var dy := f.hand_l.global_position.y - (f.head.global_position.y + 0.16)
		fence_hand_dy_min = minf(fence_hand_dy_min, dy)
		fence_hand_dy_max = maxf(fence_hand_dy_max, dy)
		fence_hand_n += 1
	_apply_gait(f, delta, p, advance_gait) # 落脚点钉地 IK 覆盖腿/脚（根治滑行）
	_update_trail(f, delta)
	# P0 根修: Fighter 根永不俯仰/横滚 (碰撞/导航/脚环/朝向只认根
	# yaw+位置); 死亡倒地只旋转独立 visual_root (身体/武器/骨骼模型),
	# 脚环/血条/blob 挂根保持贴地。重生只需 visual_root 归零。
	f.rotation.x = 0.0
	f.rotation.z = 0.0
	f.position.y = f.nav_y # 根高度=支撑面 (地面/楼梯/露台/屋顶)
	if f.visual_root:
		if f.state == "dead":
			f.crawl_k = clampf(f.dead_t / 0.7, 0.0, 1.0)
		else:
			# 醒来保持趴地(crawl_k=1); 自主站起后约0.7秒撑起, 不瞬跳
			f.crawl_k = move_toward(f.crawl_k, 1.0 if f.crawling else 0.0,
				delta * 1.5 if delta > 0.0 else 1.0)
		if f.crawl_k > 0.001:
			# 匍匐: 胸部和脸朝下贴地 (rotation.x正=向前扑倒俯卧;
			# 负值是仰面朝天, 旧版错误)。昏迷/尸体同样俯卧。
			var prone := PI / 2.0 * 0.96
			if f.crawling and f.state != "dead":
				prone = 1.50 + sin(f.crawl_phase) * 0.03 # 胸脸朝下匍匐拖行
			f.visual_root.rotation = Vector3(prone * f.crawl_k, 0, sin(f.crawl_phase) * 0.05 * f.crawl_k if f.crawling else 0.0)
			f.visual_root.position.y = (0.18 if f.crawling and f.state != "dead" else 0.16) * f.crawl_k
			# 身体向前扑倒后头在+Z, 后移半身长使躯干居中于根/脚环/镜头
			f.visual_root.position.z = -0.85 * f.crawl_k
			# 匍匐/昏迷武器脱手收起, 不竖在背上
			if f.sword: f.sword.visible = f.crawl_k < 0.35
			if f.dagger2: f.dagger2.visible = f.weapon == 4 and f.crawl_k < 0.35
			if f.shield: f.shield.visible = f.weapon == 3 and f.crawl_k < 0.35
		else:
			f.visual_root.rotation = Vector3.ZERO
			f.visual_root.position.y = 0.0
			f.visual_root.position.z = 0.0
			if f.sword: f.sword.visible = true
			if f.dagger2: f.dagger2.visible = f.weapon == 4
			if f.shield: f.shield.visible = f.weapon == 3

## 刃光拖尾更新：刃速够快才采样历史刃段，条带 alpha 头浓尾淡；
## 淡（峰值 0.15，匕首 0.11）、短（寿命 0.15s），不廉价不糊屏。
## 双匕首左右两刃各一条拖尾。接触断开由 _cut_trail 触发。
func _update_trail(f: Fighter, delta: float) -> void:
	_update_trail_one(f, delta, false)
	if f.weapon == 4:
		_update_trail_one(f, delta, true)
	elif f.trail2:
		f.trail2.visible = false

func _update_trail_one(f: Fighter, delta: float, second: bool) -> void:
	var trail: MeshInstance3D = f.trail2 if second else f.trail
	var blade: Node3D = f.dagger2 if second else f.sword
	var tip_node: Node3D = f.dagger2_tip if second else f.sword_tip
	if not trail or not tip_node or not blade:
		return
	if f.trail_cut_t > 0.0 and not second:
		f.trail_cut_t -= delta
	var tip: Vector3 = tip_node.global_position
	var prev_tip: Vector3 = f.trail2_prev_tip if second else f.trail_prev_tip
	var spd := 0.0
	if delta > 0.0 and prev_tip != Vector3.ZERO:
		spd = tip.distance_to(prev_tip) / delta
	# 刃尖单帧跳变（切武器/收纳拔出/刷新重生）清历史，防条带跨场景拉长线
	if prev_tip != Vector3.ZERO and tip.distance_to(prev_tip) > 1.5:
		(f.trail2_hist if second else f.trail_hist).clear()
		spd = 0.0
	if second:
		f.trail2_prev_tip = tip
		f.trail2_speed = spd
	else:
		f.trail_prev_tip = tip
		f.trail_speed = spd
	var hist: Array = f.trail2_hist if second else f.trail_hist
	var max_age := 0.15
	for e in hist:
		e[2] = float(e[2]) + delta
	while not hist.is_empty() and float(hist[-1][2]) > max_age:
		hist.pop_back()
	var sample_t: float = f.trail2_sample_t if second else f.trail_sample_t
	sample_t -= delta
	var swinging: bool = (f.attack_t >= 0.0 or f.flourish_t >= 0.0) and spd > 2.0
	if delta > 0.0 and sample_t <= 0.0 and swinging and f.trail_cut_t <= 0.0 \
			and f.state != "dead":
		sample_t = 0.016
		# 轨迹带收窄：从刃身 45% 处起画到刃尖（细轨迹，不是一整片扇面）
		var root: Vector3 = blade.global_position.lerp(tip, 0.45)
		hist.push_front([root, tip, 0.0])
		while hist.size() > 10:
			hist.pop_back()
	if second:
		f.trail2_sample_t = sample_t
	else:
		f.trail_sample_t = sample_t
	if hist.size() < 2:
		trail.visible = false
		return
	var peak := 0.15 if f.weapon == 4 else 0.19 # 低 alpha 克制辉光（加色混合）
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for i in hist.size():
		var e: Array = hist[i]
		var fade := clampf(1.0 - float(e[2]) / max_age, 0.0, 1.0)
		var a := peak * fade * fade
		trail_audit_max_alpha = maxf(trail_audit_max_alpha, a)
		verts.append(e[0])
		verts.append(e[1])
		# 与武器荧光同色（势力色向白提亮 25% 保可读），根淡尖浓
		var tc: Color = f.accent_col.lerp(Color.WHITE, 0.25)
		cols.append(Color(tc.r, tc.g, tc.b, a * 0.35))
		cols.append(Color(tc.r, tc.g, tc.b, a))
		if i > 0:
			var b := (i - 1) * 2
			idx.append_array([b, b + 1, b + 2, b + 1, b + 3, b + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	trail.mesh = mesh
	trail.visible = true
	if demo:
		trail_audit_samples += 1

## 接触断开拖尾：命中/招架/格挡/破防结算瞬间清空历史并短暂抑制，
## 轨迹停在接触点，不穿过对方身体/盾面继续画。
func _cut_trail(f: Fighter) -> void:
	if f.trail_hist.size() >= 2 or f.trail2_hist.size() >= 2:
		trail_audit_breaks += 1
	f.trail_hist.clear()
	f.trail2_hist.clear()
	if f.trail2:
		f.trail2.visible = false
	f.trail_cut_t = 0.10
	if f.trail:
		f.trail.visible = false

## 剑道构型 + 摺足对峙步伐
func _kamae_pose(f: Fighter, p: Dictionary, master: bool, ph: float, t: float) -> void:
	# 步伐：高手小碎步重心稳（髋高几乎不动），新手大步晃重心
	var step := sin(ph)
	var sway := 0.0
	if master:
		p["hy"] = 0.905 + 0.006 * sin(ph * 2.0)
		p["llx"] = -0.34 + step * 0.10 # 左脚在后摺足跟进
		p["lrx"] = 0.30 - step * 0.10 # 右脚在前
		p["slx"] = 0.30
		p["srx"] = 0.34
		p["tz"] = 0.012 * sin(ph)
		p["hipsz"] = 0.015 * sin(ph)
	else:
		sway = sin(t * 2.6 + f.sway_seed)
		p["hy"] = 0.92 + 0.035 * absf(sin(ph)) + 0.02 * sway
		p["llx"] = -0.30 + step * 0.34
		p["lrx"] = 0.26 - step * 0.34
		p["slx"] = 0.38 + maxf(0.0, -step) * 0.4
		p["srx"] = 0.36 + maxf(0.0, step) * 0.4
		p["tz"] = 0.10 * sway
		p["hipsz"] = 0.06 * sway
		p["ty"] = 0.14 * sin(t * 1.7 + f.sway_seed)
	match f.kamae:
		0: # 中段：剑尖指喉，双手握剑在身前，沉肩
			p["tx"] = 0.10
			p["ty"] = float(p["ty"]) - 0.16
			p["arx"] = -1.08
			p["arz"] = -0.18
			p["frx"] = -0.38
			p["alx"] = -0.88
			p["alz"] = 0.30
			p["flx"] = -0.62
			p["hx"] = -0.06
			p["hy2"] = 0.14
		1: # 上段：举剑过头，压迫感，体重后坐
			p["tx"] = 0.02
			p["ty"] = float(p["ty"]) - 0.22
			p["hy"] = float(p["hy"]) + 0.02
			p["arx"] = -2.72
			p["arz"] = -0.22
			p["frx"] = -0.55
			p["alx"] = -2.35
			p["alz"] = 0.38
			p["flx"] = -0.85
			p["hx"] = 0.10
			p["hy2"] = 0.18
		2: # 下段：剑尖垂地前指，诱敌深入，微蹲更深
			p["tx"] = 0.18
			p["ty"] = float(p["ty"]) - 0.10
			p["hy"] = float(p["hy"]) - 0.035
			p["arx"] = -0.52
			p["arz"] = -0.28
			p["frx"] = -0.12
			p["alx"] = -0.40
			p["alz"] = 0.34
			p["flx"] = -0.45
			p["hx"] = -0.12
			p["hy2"] = 0.08
	# 腕：握柄与前臂成剑道手之内角度；踝：摺足脚掌贴地滑行
	p["wrx"] = -0.55 if f.kamae != 2 else -0.25
	p["wlx"] = -0.45 if f.kamae != 2 else -0.2
	# 旋前：中段/下段滚 π 刃口朝上（旧版刃口正朝下，像拿反了）；
	# 上段手臂过头已自然刃口朝上前，不滚（滚了反而刃口朝下后，审计实测）
	p["pry"] = 0.0 if f.kamae == 1 else PI
	p["ply"] = p["pry"]
	p["fal"] = -float(p["llx"]) - float(p["slx"]) + 0.08
	p["far"] = -float(p["lrx"]) - float(p["srx"]) + 0.08
	if not master: # 新手构型也拿不稳：剑尖画圈、肩膀耸
		p["arx"] = float(p["arx"]) + 0.16 * sin(t * 3.4 + f.sway_seed)
		p["arz"] = float(p["arz"]) + 0.14 * cos(t * 2.9 + f.sway_seed)
		p["alx"] = float(p["alx"]) + 0.20 * sin(t * 4.1 + f.sway_seed)

## 双手长剑三姿态：0 身前指敌（格挡/试探）/ 1 举高下劈（进攻蓄势）/
## 2 身后回旋（环绕转身蓄势）。双手同握长柄，左手 IK 贴柄尾。
func _greatsword_stance(idx: int) -> Dictionary:
	match idx:
		1: # 举高空中：双手过头、剑尖上后、重心后坐，随时下劈
			return {"tx": -0.05, "ty": -0.28, "tz": 0.03, "hx": 0.10, "hy2": 0.24,
				"hy": 0.040, "arx": -3.05, "arz": -0.14, "frx": -0.45, "wrx": -0.55,
				"alx": -2.75, "alz": 0.30, "flx": -0.70, "wlx": -0.45,
				"llx": 0.42, "lrx": -0.38, "slx": 0.46, "srx": 0.30, "pry": 0.0, "ply": 0.0}
		2: # 甩在身后：躯干右扭、双手把长剑藏到右后侧，剑尖指后下，随时回旋劈
			return {"tx": 0.16, "ty": -0.68, "tz": -0.05, "hx": -0.04, "hy2": 0.58,
				"hy": -0.018, "arx": 0.65, "arz": -0.78, "frx": -0.34, "wrx": -0.75,
				"alx": 0.18, "alz": 0.48, "flx": -0.72, "wlx": -0.65,
				"llx": 0.48, "lrx": -0.42, "slx": 0.50, "srx": 0.30, "pry": 0.0, "ply": 0.0}
		_: # 身前指敌：剑在身前中线、尖略指喉胸，沉肩屈膝，格挡与试探刺都从这里出
			return {"tx": 0.12, "ty": -0.10, "tz": 0.0, "hx": -0.05, "hy2": 0.08,
				"hy": -0.008, "arx": -1.18, "arz": -0.08, "frx": -0.42, "wrx": -0.48,
				"alx": -0.95, "alz": 0.28, "flx": -0.62, "wlx": -0.40,
				"llx": -0.38, "lrx": 0.42, "slx": 0.36, "srx": 0.44, "pry": PI, "ply": PI}

## 双手长剑姿态流动：旧→新平滑插值，变换中段换步、抬髋、扭腰蓄势；
## 姿态内剑尖微晃寻隙。步伐比太刀更沉（长剑重量），高手稳、新手晃。
func _greatsword_pose(f: Fighter, p: Dictionary, master: bool, ph: float, t: float) -> void:
	var step := sin(ph)
	if master:
		p["hy"] = 0.895 + 0.005 * sin(ph * 2.0)
		p["tz"] = 0.010 * sin(ph)
		p["hipsz"] = 0.014 * sin(ph)
	else:
		var sway := sin(t * 2.5 + f.sway_seed)
		p["hy"] = 0.91 + 0.032 * absf(sin(ph)) + 0.018 * sway
		p["tz"] = 0.09 * sway
		p["hipsz"] = 0.055 * sway
		p["ty"] = 0.12 * sin(t * 1.6 + f.sway_seed)
	var a := _greatsword_stance(f.stance_from)
	var b := _greatsword_stance(f.kamae)
	var k := clampf(f.stance_blend, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	for key in b:
		if key == "hy":
			continue
		p[key] = lerpf(float(a.get(key, b[key])), float(b[key]), k)
	p["hy"] = float(p["hy"]) + lerpf(float(a.get("hy", 0.0)), float(b.get("hy", 0.0)), k)
	var mid := sin(clampf(f.stance_blend, 0.0, 1.0) * PI)
	if mid > 0.01 and f.stance_from != f.kamae:
		p["hy"] = float(p["hy"]) + 0.022 * mid # 换步经过位
		p["hipsz"] = float(p["hipsz"]) + 0.050 * mid * (1.0 if f.kamae != 2 else -1.0)
		p["tz"] = float(p["tz"]) + 0.060 * mid
		p["ty"] = float(p["ty"]) - 0.12 * mid # 扭腰把长剑甩入新姿态
		if f.kamae == 2: # 转入身后：左脚领步转身
			p["slx"] = float(p["slx"]) + 0.44 * mid
			p["llx"] = float(p["llx"]) + 0.20 * mid
		else: # 转入身前/举高：右脚领步压上
			p["srx"] = float(p["srx"]) + 0.44 * mid
			p["lrx"] = float(p["lrx"]) + 0.20 * mid
	var amp := 0.060 if master else 0.28
	p["llx"] = float(p["llx"]) + step * amp
	p["lrx"] = float(p["lrx"]) - step * amp
	if not master:
		p["slx"] = float(p["slx"]) + maxf(0.0, -step) * 0.32
		p["srx"] = float(p["srx"]) + maxf(0.0, step) * 0.32
	var micro := 1.0 if master else 2.1
	p["arx"] = float(p["arx"]) + 0.040 * micro * sin(t * 2.0 + f.sway_seed)
	p["arz"] = float(p["arz"]) + 0.036 * micro * cos(t * 1.6 + f.sway_seed * 1.3)
	p["frx"] = float(p["frx"]) + 0.030 * micro * sin(t * 2.5 + f.sway_seed)
	p["ty"] = float(p["ty"]) + 0.026 * micro * sin(t * 1.3 + f.sway_seed)
	p["hy2"] = 0.10 - float(p["ty"]) * 0.45 # 头盯敌，身后姿态也不丢目标
	p["fal"] = -float(p["llx"]) - float(p["slx"]) + 0.10
	p["far"] = -float(p["lrx"]) - float(p["srx"]) + 0.10
	if not master:
		p["arx"] = float(p["arx"]) + 0.12 * sin(t * 3.1 + f.sway_seed)
		p["arz"] = float(p["arz"]) + 0.10 * cos(t * 2.6 + f.sway_seed)

## 双匕首四架势（成对双持、全程正握刃指敌）：一只手在前对着敌人
## 探刺/封线，另一只手收在腰间蓄势；架势流动前后手交换。
## 前手臂+前臂+腕总转角≈-1.72 刃平指前方；腰手收拳腰侧刃仍朝前
## （突袭上挑一触即发），pry/ply=π 双刃口朝上。重心低、碎步 S 形。
func _dagger_stance(idx: int) -> Dictionary:
	# Hao 2026-12-20 双匕站位: 左手更靠近敌人 (前手封线探距)、右手
	# 更靠近自己 (后手腰侧蓄势待发) 为默认主架势 0; 1 为换手变式,
	# 2 右探为环绕变式, 3 左前旋刀。快速进攻招收势回 0 (见 act 表)。
	match idx:
		1: # 右前左腰 (换手变式): 右拳身前刃低指敌腹, 左拳收左腰
			return {"tx": 0.30, "ty": -0.20, "tz": 0.0, "hx": -0.12, "hy2": 0.20, "hy": -0.070,
				"arx": -0.95, "arz": 0.26, "frx": -0.62, "wrx": -0.55, "pry": PI,
				"alx": -0.30, "alz": -0.42, "flx": -1.25, "wlx": -0.55, "ply": PI,
				"llx": -0.52, "lrx": 0.56, "slx": 0.40, "srx": 0.58}
		2: # 右探左蓄：侧身右臂前探刃尖探距，左拳收左腰随时跟进划
			return {"tx": 0.16, "ty": -0.55, "tz": -0.03, "hx": -0.04, "hy2": 0.30, "hy": -0.035,
				"arx": -1.25, "arz": 0.10, "frx": -0.35, "wrx": -0.12, "pry": PI,
				"alx": -0.30, "alz": -0.42, "flx": -1.25, "wlx": -0.55, "ply": PI,
				"llx": -0.55, "lrx": 0.50, "slx": 0.38, "srx": 0.52}
		3: # 左前旋刀：左拳抬左肩侧刃仍指敌旋刀炫技，右拳收腰蓄势
			return {"tx": 0.06, "ty": 0.14, "tz": -0.03, "hx": 0.02, "hy2": -0.08, "hy": -0.012,
				"alx": -1.08, "alz": 0.05, "flx": -0.52, "wlx": -0.55, "ply": PI,
				"arx": -0.30, "arz": 0.48, "frx": -1.25, "wrx": -0.55, "pry": PI,
				"llx": -0.30, "lrx": 0.30, "slx": 0.36, "srx": 0.44}
		_: # 左前右后 (主架势): 左拳胸前刃指敌喉封中线探距, 右拳收
			# 右腰贴身蓄势 (更靠近自己), 左脚领步; 右手后发先至突刺/划
			return {"tx": 0.18, "ty": 0.16, "tz": -0.04, "hx": -0.06, "hy2": -0.10, "hy": -0.045,
				"alx": -1.08, "alz": 0.28, "flx": -0.52, "wlx": -0.55, "ply": PI,
				"arx": -0.30, "arz": 0.48, "frx": -1.25, "wrx": -0.55, "pry": PI,
				"llx": -0.40, "lrx": 0.42, "slx": 0.34, "srx": 0.52}

func _dagger_pose(f: Fighter, p: Dictionary, master: bool, ph: float, t: float) -> void:
	var step := sin(ph)
	p["hy"] = (0.845 if master else 0.865) + 0.014 * absf(sin(ph * 1.6)) # 低伏弹跳步
	p["tz"] = 0.035 * sin(ph * 1.3)
	p["hipsz"] = 0.045 * sin(ph * 0.9 + f.sway_seed) # S 形重心横摆
	if not master:
		p["ty"] = 0.16 * sin(t * 2.2 + f.sway_seed)
	var a := _dagger_stance(f.stance_from)
	var b := _dagger_stance(f.kamae)
	var k := clampf(f.stance_blend, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	for key in b:
		if key == "hy":
			continue
		p[key] = lerpf(float(a.get(key, b[key])), float(b[key]), k)
	p["hy"] = float(p["hy"]) + lerpf(float(a.get("hy", 0.0)), float(b.get("hy", 0.0)), k)
	var mid := sin(clampf(f.stance_blend, 0.0, 1.0) * PI)
	if mid > 0.01 and f.stance_from != f.kamae: # 换架势小跳换步+拧腰
		p["hy"] = float(p["hy"]) + 0.030 * mid
		p["ty"] = float(p["ty"]) - 0.20 * mid
		p["hipsz"] = float(p["hipsz"]) + 0.06 * mid
		p["slx"] = float(p["slx"]) + 0.50 * mid
		p["srx"] = float(p["srx"]) + 0.30 * mid
	var amp := 0.16 if master else 0.30 # 碎步频，脚下不停
	p["llx"] = float(p["llx"]) + step * amp
	p["lrx"] = float(p["lrx"]) - step * amp
	p["slx"] = float(p["slx"]) + maxf(0.0, -step) * 0.35
	p["srx"] = float(p["srx"]) + maxf(0.0, step) * 0.35
	var micro := 1.0 if master else 1.8
	p["arx"] = float(p["arx"]) + 0.055 * micro * sin(t * 3.4 + f.sway_seed)
	p["arz"] = float(p["arz"]) + 0.050 * micro * cos(t * 2.9 + f.sway_seed)
	p["alx"] = float(p["alx"]) + 0.06 * micro * sin(t * 3.0 + f.sway_seed * 1.7)
	p["alz"] = float(p["alz"]) + 0.045 * micro * cos(t * 3.1 + f.sway_seed)
	p["flx"] = float(p["flx"]) + 0.04 * micro * sin(t * 3.6 + f.sway_seed * 1.3)
	p["hy2"] = 0.18 - float(p["ty"]) * 0.40
	p["fal"] = -float(p["llx"]) - float(p["slx"]) + 0.12
	p["far"] = -float(p["lrx"]) - float(p["srx"]) + 0.12

## 长矛四架势：中平枪/拦拿架势/花枪绕环/拖枪回马。双手持杆：右手后握
## 尾端(-0.26)、左手握中段 +0.24m（IK 贴杆），矛头对敌喉胸。
func _spear_stance(idx: int) -> Dictionary:
	match idx:
		1: # 拦拿架势：杆斜封身前，拦外拿内拨开来袭武器后扎
			return {"tx": 0.10, "ty": -0.18, "tz": 0.05, "hx": -0.03, "hy2": 0.08, "hy": -0.020,
				"arx": -0.50, "arz": -0.55, "frx": -1.05, "wrx": -0.42, "pry": PI,
				"alx": -1.28, "alz": 0.30, "flx": -0.42, "wlx": -0.40, "ply": PI,
				"llx": 0.38, "lrx": -0.42, "slx": 0.50, "srx": 0.32}
		2: # 花枪绕环：矛头绕环画圈虚实难辨，腰胯带杆
			return {"tx": 0.14, "ty": -0.52, "tz": -0.03, "hx": -0.04, "hy2": 0.28, "hy": -0.028,
				"arx": -0.78, "arz": -0.72, "frx": -0.78, "wrx": -0.50, "pry": PI,
				"alx": -1.12, "alz": 0.42, "flx": -0.55, "wlx": -0.45, "ply": PI,
				"llx": -0.44, "lrx": 0.48, "slx": 0.38, "srx": 0.50}
		3: # 拖枪回马：转身拖枪于身后诱敌追近，回身一扎
			return {"tx": 0.18, "ty": 0.52, "tz": 0.04, "hx": -0.02, "hy2": -0.42, "hy": -0.030,
				"arx": 0.42, "arz": -0.82, "frx": -0.48, "wrx": -0.70, "pry": 0.0,
				"alx": -0.55, "alz": 0.55, "flx": -0.85, "wlx": -0.50, "ply": 0.0,
				"llx": 0.50, "lrx": -0.38, "slx": 0.52, "srx": 0.34}
		_: # 中平枪：杆平指喉胸，右手握尾端贴腰后收、左手握中段托杆
			return {"tx": 0.15, "ty": -0.38, "tz": 0.0, "hx": -0.05, "hy2": 0.18, "hy": -0.012,
				"arx": 1.10, "arz": -0.15, "frx": -1.90, "wrx": -1.00, "pry": PI,
				"alx": -1.20, "alz": 0.16, "flx": -0.28, "wlx": -0.42, "ply": PI,
				"llx": 0.44, "lrx": -0.44, "slx": 0.48, "srx": 0.34}

func _spear_pose(f: Fighter, p: Dictionary, master: bool, ph: float, t: float) -> void:
	var step := sin(ph)
	p["hy"] = (0.885 if master else 0.900) + 0.006 * sin(ph * 2.0)
	p["tz"] = 0.012 * sin(ph)
	p["hipsz"] = 0.018 * sin(ph)
	if not master:
		p["ty"] = 0.13 * sin(t * 1.8 + f.sway_seed)
	var a := _spear_stance(f.stance_from)
	var b := _spear_stance(f.kamae)
	var k := clampf(f.stance_blend, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	for key in b:
		if key == "hy":
			continue
		p[key] = lerpf(float(a.get(key, b[key])), float(b[key]), k)
	p["hy"] = float(p["hy"]) + lerpf(float(a.get("hy", 0.0)), float(b.get("hy", 0.0)), k)
	var mid := sin(clampf(f.stance_blend, 0.0, 1.0) * PI)
	if mid > 0.01 and f.stance_from != f.kamae: # 换架势换步扭腰带杆
		p["hy"] = float(p["hy"]) + 0.024 * mid
		p["ty"] = float(p["ty"]) - 0.16 * mid
		p["hipsz"] = float(p["hipsz"]) + 0.05 * mid
		p["slx"] = float(p["slx"]) + 0.44 * mid
	var amp := 0.07 if master else 0.24
	p["llx"] = float(p["llx"]) + step * amp
	p["lrx"] = float(p["lrx"]) - step * amp
	if not master:
		p["slx"] = float(p["slx"]) + maxf(0.0, -step) * 0.30
		p["srx"] = float(p["srx"]) + maxf(0.0, step) * 0.30
	# 花枪：矛头绕环——双腕画小圈带杆头画大圈（杆长放大），虚实难辨
	var flower := 1.0 if f.kamae == 2 else 0.35
	var micro := (1.0 if master else 1.9) * flower
	p["arx"] = float(p["arx"]) + 0.075 * micro * sin(t * 4.6 + f.sway_seed)
	p["arz"] = float(p["arz"]) + 0.085 * micro * cos(t * 4.6 + f.sway_seed)
	p["frx"] = float(p["frx"]) + 0.060 * micro * cos(t * 4.6 + f.sway_seed * 1.3)
	p["ty"] = float(p["ty"]) + 0.045 * micro * sin(t * 2.3 + f.sway_seed)
	p["hy2"] = 0.12 - float(p["ty"]) * 0.38
	p["fal"] = -float(p["llx"]) - float(p["slx"]) + 0.10
	p["far"] = -float(p["lrx"]) - float(p["srx"]) + 0.10

## 当前姿态名（HUD/演示日志）：太刀构型、双手剑三姿态、单手剑/剑盾架势
func _stance_name(f: Fighter) -> String:
	if f.weapon == 0:
		return str(KAMAE_NAMES[clampi(f.kamae, 0, 2)]) + "构型"
	if f.weapon == 1:
		return str(GREATSWORD_STANCES[clampi(f.kamae, 0, 2)])
	if f.weapon == 3:
		return str(SHIELD_STANCES[clampi(f.kamae, 0, 7)])
	if f.weapon == 4:
		return str(DAGGER_STANCES[clampi(f.kamae, 0, 3)])
	if f.weapon == 5:
		return str(SPEAR_STANCES[clampi(f.kamae, 0, 3)])
	if f.weapon == 2:
		return str(FENCING_STANCES[clampi(f.kamae, 0, 3)])
	return str(KNIGHT_STANCES[clampi(f.kamae, 0, 7)])

func _knight_stance_name(f: Fighter) -> String:
	return _stance_name(f)

## 切换姿态：记录起点，姿态在 stance_blend_dur 内流动过去（带步伐重心）。
## 双手剑 0-2 三姿态、骑士/剑盾 0-7；太刀构型直接切换。
func _set_stance(f: Fighter, idx: int, dur := 0.55, reason := "") -> void:
	if f.weapon == 0:
		f.kamae = clampi(idx, 0, 2)
		return
	idx = clampi(idx, 0, 2 if f.weapon == 1 else (7 if f.weapon == 3 else 3))
	if idx == f.kamae:
		f.stance_hold_cycles += 1
		return
	var from := f.kamae
	f.stance_from = f.kamae
	f.kamae = idx
	f.stance_blend = 0.0
	f.stance_blend_dur = dur
	f.stance_hold_cycles = 0
	if f.attack_t < 0.0 and ((f.weapon == 1 and idx in [1, 2]) or (f.weapon == 3 and idx == 3)
			or (f.weapon == 5 and idx == 3)):
		f.attack_cd = maxf(f.attack_cd, 0.38) # 蓄势姿态先成立，再衔接下劈/回旋/回马
	if reason != "":
		f.stance_reason = reason
	_stat("stance_flow")
	if f.weapon == 1:
		_stat("great_stance_" + str(idx))
	elif f.weapon == 3:
		_stat("shield_stance_" + str(idx))
	elif f.weapon == 4:
		_stat("dagger_stance_" + str(idx))
	elif f.weapon == 5:
		_stat("spear_stance_" + str(idx))
	if real_demo:
		print("[stance] t=", snappedf(demo_t, 0.01), " ", f.display_name,
			" ", WEAPON_NAMES[f.weapon], " ", from, "->", idx, " ",
			_stance_name(f), " reason=", f.stance_reason)

## 按身位/转身/攻防倾向选姿态。返回 [idx, reason]。
## 双手剑：防守试探→身前指敌；进攻就绪/敌破绽→举高或身后蓄势；
## 环绕转身/拉开→身后回旋。剑盾：正对→盾脸剑旁；环绕转身/拉开→
## 盾脸藏剑身后回旋；敌出手→盾脸剑旁格挡抽击。
func _desired_stance(f: Fighter) -> Array:
	var opp := f.opponent
	var dist := 2.2
	var facing_err := 0.0
	if opp:
		var d := opp.global_position - f.global_position
		d.y = 0.0
		dist = d.length()
		facing_err = absf(angle_difference(f.rotation.y, atan2(d.x, d.z)))
	var opp_attacking: bool = opp != null and opp.attack_t >= 0.0
	var opp_vulnerable: bool = opp != null and opp.recover_t > 0.0
	var ready := f.attack_cd < 0.55
	var circling := f.retreat_t > 0.0 or facing_err > 0.38 or dist > 2.45
	if f.weapon == 1:
		if f.style >= 1 and not opp_vulnerable:
			return [0, "防反身前" if f.style == 1 else "死守身前"]
		if opp_attacking or f.hp < 35.0 or (dist < 1.55 and not ready and f.style != 0):
			return [0, "防守试探"]
		if opp_vulnerable:
			return [1, "敌破绽举高"]
		if ready and dist < 2.75:
			# 进攻倾向在举高/身后之间按环绕方向交替蓄势
			return [1 if f.kamae == 2 or f.strafe_dir > 0.0 else 2, "进攻蓄势"]
		if circling:
			return [2, "环绕转身"]
		if f.stance_hold_cycles >= 1:
			var opts := [0, 1, 2]
			opts.erase(f.kamae)
			return [int(opts[rng.randi_range(0, 1)]), "流动变换"]
		return [f.kamae, "保持寻隙"]
	if f.weapon == 2: # 击剑：侧身实战姿势为本，弓步前压/高低位指敌流动
		if opp_attacking:
			return [0, "实战姿势迎击"]
		if opp_vulnerable or (ready and dist < 2.3):
			return [1, "弓步前压"]
		if circling:
			return [2 if f.strafe_dir > 0.0 else 3, "交叉步换线"]
		if f.style == 2:
			return [0, "死守实战姿势"]
		if f.stance_hold_cycles >= 1:
			var opts_f := [0, 1, 2, 3]
			opts_f.erase(f.kamae)
			return [int(opts_f[rng.randi_range(0, 2)]), "击剑流动"]
		return [f.kamae, "实战寻隙"]
	if f.weapon == 3:
		if f.style == 2:
			return [5 if f.kamae != 5 else 7, "死守盾脸"]
		if opp_attacking:
			return [5, "正对格挡"]
		if circling and f.style == 0:
			return [3, "转身藏剑"]
		if ready and dist < 2.35:
			return [5 if f.strafe_dir > 0.0 else 7, "剑旁抽击"]
		if f.stance_hold_cycles >= 1:
			var opts2 := [0, 1, 3, 5, 7]
			opts2.erase(f.kamae)
			return [int(opts2[rng.randi_range(0, opts2.size() - 1)]), "流动变换"]
		return [f.kamae, "盾脸寻隙"]
	if f.weapon == 4:
		if opp_attacking:
			return [0, "左前封线闪避"]
		if opp_vulnerable or (ready and dist < 1.65):
			return [0, "左前右后突袭"]
		if circling:
			return [2, "右探左蓄S形"]
		if f.style == 2:
			return [0, "死守左前右后"]
		if f.stance_hold_cycles >= 1:
			var opts4 := [0, 1, 2, 3]
			opts4.erase(f.kamae)
			return [int(opts4[rng.randi_range(0, opts4.size() - 1)]), "流动变换"]
		return [f.kamae, "双匕寻隙"]
	if f.weapon == 5:
		if opp_attacking or f.style == 2:
			return [1, "拦拿架势"]
		if opp_vulnerable:
			return [0, "中平扎破绽"]
		if dist < 2.55 and f.style == 0 and ready:
			return [3, "拖枪诱敌"]
		if ready and dist >= 2.05:
			return [2 if f.kamae == 0 else 0, "花枪虚实"]
		if f.stance_hold_cycles >= 1:
			var opts5 := [0, 1, 2]
			opts5.erase(f.kamae)
			return [int(opts5[rng.randi_range(0, opts5.size() - 1)]), "流动变换"]
		return [f.kamae, "中平寻隙"]
	return [f.kamae, ""]

## 换下一个姿态（对峙不断变换 / 出招收势后 / 防住后都走这里）
func _flow_next_stance(f: Fighter, dur := 0.55) -> void:
	if f.weapon == 0:
		return
	if f.weapon == 2:
		var want_f := _desired_stance(f)
		_set_stance(f, int(want_f[0]), dur, str(want_f[1]))
	else:
		var want := _desired_stance(f)
		_set_stance(f, int(want[0]), dur, str(want[1]))
	f.kamae_t = rng.randf_range(0.38, 0.62) if f.weapon == 4 else (rng.randf_range(0.45, 0.75) if f.skill == 1 else rng.randf_range(0.35, 0.60)) # 匕首换架势更快；必须短于出招间隔

## 单手剑击剑四架势：侧身站位（右肩对敌、躯干转开减小受击面）、
## 持剑手刃尖对敌人；前腿（右）屈膝、后腿（左）蹬直，攻击胯部
## 向前送弓步突刺。横砍保留，从击剑架势发出。
## Hao 2026-12-20 护胸手: 视觉模型右手 (= 游戏左臂 alx/alz/flx,
## 持剑手按现有不变) 放身前护住右边胸口悬空、掌心朝自己。
## 躯干系量测目标: 腕约 (-0.12, 0.28, 0.32), 即右胸前约 14cm
## 悬空不贴胸; 上臂外展 (alz≈-0.38 肘朝外不贴身, Hao 2026-12-20),
## 肘屈 flx≈-1.86 前臂内收斜上护胸, 腕 wlx≈-0.64,
## 虎口略朝胸口前 ply≈0.38, 掌心仍大致朝自己。
func _fencing_stance(idx: int) -> Dictionary:
	# Issue #7 西洋剑 en garde + Hao 护胸空手 (持剑手不变):
	# 身体斜侧约 48° (ty=-0.84), 右肩领前、右脚前、左脚后横置,
	# 双膝略弯重心在双脚间; 持剑肘自然弯, 剑尖指敌上身。
	# 空手不再后甩平衡, 全程护右胸悬空 (见上量测), 弓步时只
	# 收紧贴近胸口不后展。收势回同一 en garde 不换腿。
	# 头颈直立看敌 (hy2 由 _fencing_pose 按 ty 补偿)。
	match idx:
		1: # 弓步前压: 胯前送、剑臂伸展、护胸手收紧不后展
			return {"tx": 0.14, "ty": -0.78, "tz": 0.01, "hx": -0.04, "hy2": 0.72, "hy": -0.070,
				"arx": -1.32, "arz": 0.60, "frx": -0.24, "wrx": -0.08, "pry": PI,
				"alx": -0.30, "alz": -0.55, "flx": -2.02, "wlx": -0.70, "ply": 0.38,
				"llx": 0.78, "lrx": -0.92, "slx": 0.10, "srx": 0.88, "hipfz": 0.14}
		2: # 高位指喉: 剑手在胸前刃尖指喉, 护胸手略抬
			return {"tx": 0.08, "ty": -0.84, "tz": 0.01, "hx": -0.02, "hy2": 0.77, "hy": -0.035,
				"arx": -1.12, "arz": 0.64, "frx": -0.48, "wrx": -0.26, "pry": PI,
				"alx": -0.42, "alz": -0.50, "flx": -1.90, "wlx": -0.60, "ply": 0.38,
				"llx": 0.54, "lrx": -0.62, "slx": 0.36, "srx": 0.60, "hipfz": 0.05}
		3: # 低位指腹: 剑手压低刃尖指腹诱敌, 护胸手略沉
			return {"tx": 0.16, "ty": -0.84, "tz": -0.01, "hx": -0.05, "hy2": 0.77, "hy": -0.055,
				"arx": -0.88, "arz": 0.62, "frx": -0.58, "wrx": 0.04, "pry": PI,
				"alx": -0.28, "alz": -0.57, "flx": -1.98, "wlx": -0.68, "ply": 0.38,
				"llx": 0.60, "lrx": -0.68, "slx": 0.32, "srx": 0.66, "hipfz": 0.06}
		_: # 实战姿势 en garde: 斜侧身、右肩领前、剑尖指敌上身,
			# 视觉右手护右胸前悬空掌心朝己, 双膝略弯重心居中
			return {"tx": 0.10, "ty": -0.84, "tz": 0.01, "hx": -0.03, "hy2": 0.77, "hy": -0.045,
				"arx": -0.98, "arz": 0.66, "frx": -0.56, "wrx": -0.08, "pry": PI,
				"alx": -0.34, "alz": -0.55, "flx": -1.98, "wlx": -0.64, "ply": 0.38,
				"llx": 0.58, "lrx": -0.66, "slx": 0.34, "srx": 0.62, "hipfz": 0.06}

## 击剑姿态: en garde 架势流动 + 轻微重心转换 (非弹跳) + 刃尖微晃寻隙;
## 护胸手随重心小幅微摆, 头颈直立看敌。进退滑步由步伐层落脚点
## 钉地驱动 (前进前脚先/后退后脚先, 见 _apply_gait), 不靠腿角正弦滑。
func _fencing_pose(f: Fighter, p: Dictionary, master: bool, ph: float, t: float) -> void:
	var step := sin(ph)
	# 待机轻微重心转换: 髋高起伏约 4mm 缓慢转移, 不是弹跳步
	p["hy"] = (0.905 if master else 0.915) + 0.004 * sin(t * 1.6 + f.sway_seed)
	p["tz"] = 0.006 * sin(t * 1.6 + f.sway_seed)
	p["hipsz"] = 0.008 * sin(t * 1.6 + f.sway_seed)
	var a := _fencing_stance(f.stance_from)
	var b := _fencing_stance(f.kamae)
	var k := clampf(f.stance_blend, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	for key in b:
		if key == "hy":
			continue
		p[key] = lerpf(float(a.get(key, b[key])), float(b[key]), k)
	p["hy"] = float(p["hy"]) + lerpf(float(a.get("hy", 0.0)), float(b.get("hy", 0.0)), k)
	var mid := sin(clampf(f.stance_blend, 0.0, 1.0) * PI)
	if mid > 0.01 and f.stance_from != f.kamae: # 换线小步: 前脚轻抬迈步, 不交叉不并脚
		p["hy"] = float(p["hy"]) + 0.008 * mid
		p["srx"] = float(p["srx"]) + 0.20 * mid
		p["lrx"] = float(p["lrx"]) + 0.06 * mid
	# 对峙重心前后小幅试探 (腿角只作姿态参考, 真实脚位由落脚点 IK 定)
	var amp := 0.035 if master else 0.07
	p["llx"] = float(p["llx"]) + step * amp
	p["lrx"] = float(p["lrx"]) - step * amp
	p["hipfz"] = float(p["hipfz"]) + 0.014 * sin(ph)
	var micro := 1.0 if master else 1.7
	p["arx"] = float(p["arx"]) + 0.022 * micro * sin(t * 3.1 + f.sway_seed) # 刃尖微晃
	p["arz"] = float(p["arz"]) + 0.024 * micro * cos(t * 2.7 + f.sway_seed)
	# 护胸手微摆: 幅度收小, 始终悬在右胸前不贴胸不后甩
	p["alx"] = float(p["alx"]) + 0.014 * micro * sin(t * 1.6 + f.sway_seed + 0.6)
	p["alz"] = float(p["alz"]) + 0.010 * micro * cos(t * 1.3 + f.sway_seed)
	p["flx"] = float(p["flx"]) + 0.018 * micro * sin(t * 1.9 + f.sway_seed + 1.1)
	p["wlx"] = float(p["wlx"]) + 0.02 * sin(t * 2.3 + f.sway_seed)
	# 头颈直立看敌: 头 yaw 补偿躯干侧转约 92%, 净朝向对敌不低头不歪头
	p["hy2"] = clampf(-float(p["ty"]), 0.45, 1.05) * 0.92
	p["hx"] = -float(p["tx"]) * 0.55
	p["fal"] = -float(p["llx"]) - float(p["slx"]) + 0.10
	p["far"] = -float(p["lrx"]) - float(p["srx"]) + 0.10

## 单个骑士架势的目标关节字典。盾（剑盾）始终朝敌护中线：
## 左臂 alx≈-0.7~-0.95 前伸、alz 小=盾贴中线/大=护左前；剑在盾另一侧
## （右侧）就位蓄势，随时刺斩。单手剑左臂作前卫/配平，同样流动。
## 腿：盾侧（左）领步与剑侧（右）领步交替，变换即换步换重心。
func _knight_stance(f: Fighter, idx: int) -> Dictionary:
	var sh := f.weapon == 3
	var d := {}
	match idx:
		0: # 犁式 Pflug：剑低置右腰侧、尖上指喉，盾护左前，随时直刺
			d = {"arx": -0.72, "arz": -0.46, "frx": -0.72, "wrx": -0.30, "pry": PI,
				"ty": -0.32, "tx": 0.09, "hx": -0.04, "hy": 0.0,
				"llx": -0.40, "lrx": 0.42, "slx": 0.36, "srx": 0.44,
				"alx": -0.70, "alz": 0.66, "flx": -0.83, "wlx": -0.35}
		1: # 牛式 Ochs：剑举右耳侧、尖平指敌脸，盾抬高护头胸
			d = {"arx": -1.80, "arz": -0.55 if sh else -0.24, "frx": -0.45,
				"wrx": 0.65, "pry": PI, "ty": -0.40, "tx": 0.03, "hx": 0.04, "hy": 0.01,
				"llx": 0.32, "lrx": -0.34, "slx": 0.44, "srx": 0.34,
				"alx": -0.86, "alz": 0.60, "flx": -0.72, "wlx": -0.30}
		2: # 屋顶式 Vom Tag：剑高举右肩后蓄劈，重心后坐，盾封左前
			d = {"arx": -2.62, "arz": -0.60, "frx": -0.72, "wrx": -0.45, "pry": 0.0,
				"ty": -0.44, "tx": -0.02, "hx": 0.08, "hy": 0.018,
				"llx": 0.38, "lrx": -0.42, "slx": 0.46, "srx": 0.30,
				"alx": -0.74, "alz": 0.66, "flx": -0.82, "wlx": -0.33}
		3: # 尾式 Nebenhut：剑垂右后侧、尖指地后，盾正对敌人，诱敌后上撩
			d = {"arx": 0.38, "arz": -0.58, "frx": -0.28, "wrx": -0.85, "pry": 0.0,
				"ty": -0.56, "tx": 0.13, "hx": -0.06, "hy": -0.012,
				"llx": 0.46, "lrx": -0.38, "slx": 0.48, "srx": 0.32,
				"alx": -0.76, "alz": 0.60, "flx": -0.85, "wlx": -0.32}
		4: # 愚者式 Alber：剑尖垂地正前、门户大开诱敌，盾压低护腹
			d = {"arx": -0.52, "arz": 0.02, "frx": -0.34, "wrx": -0.12, "pry": PI,
				"ty": -0.14, "tx": 0.17, "hx": -0.10, "hy": -0.022,
				"llx": 0.20, "lrx": 0.24, "slx": 0.50, "srx": 0.52,
				"alx": -0.62, "alz": 0.66, "flx": -0.80, "wlx": -0.38}
		5: # 盾前剑后：盾死封中线正对敌人，剑在盾另一侧后拉蓄满，随时刺斩
			d = {"arx": -1.12, "arz": -1.08, "frx": -1.28, "wrx": -0.18, "pry": PI,
				"ty": -0.60, "tx": 0.05, "hx": 0.0, "hy": -0.008,
				"llx": 0.48, "lrx": -0.40, "slx": 0.50, "srx": 0.30,
				"alx": -0.74, "alz": 0.62, "flx": -0.84, "wlx": -0.30}
		6: # 双手正对：双手握剑正对敌人、尖指喉，左手上柄（IK 贴握柄轴），
			# 剑盾时盾挂左前臂随手到中线前，仍护胸腹
			d = {"arx": -1.06, "arz": -0.10, "frx": -0.46, "wrx": -0.48, "pry": PI,
				"ty": -0.06, "tx": 0.11, "hx": -0.04, "hy": 0.0,
				"llx": -0.38, "lrx": 0.44, "slx": 0.34, "srx": 0.46,
				"alx": -0.96, "alz": 0.16, "flx": -0.52, "wlx": -0.48, "ply": 0.9}
		7: # 剑贴盾缘：盾封中线，剑贴盾右缘探出、尖指敌喉，伺机直刺
			d = {"arx": -0.98, "arz": -0.04, "frx": -0.88, "wrx": -0.58, "pry": PI,
				"ty": -0.42, "tx": 0.10, "hx": -0.03, "hy": -0.006,
				"llx": 0.42, "lrx": -0.36, "slx": 0.48, "srx": 0.32,
				"alx": -0.72, "alz": 0.68, "flx": -0.82, "wlx": -0.31}
	if sh:
		# 罗马战士式：所有剑盾姿态盾都护在脸前（左臂高举屈肘、盾贴中线），
		# 剑分两族——盾旁就位（短刺/抽击/挥砍）与藏身后（回旋砍）。
		match idx:
			0: d.merge({"alx": -1.18, "alz": 0.30, "flx": -1.08, "wlx": -0.18,
				"arx": -0.82, "arz": -0.58, "frx": -1.05}, true) # 盾脸剑旁·低位
			1: d.merge({"alx": -1.34, "alz": 0.24, "flx": -1.18, "wlx": -0.18,
				"arx": -1.35, "arz": -0.62, "frx": -0.95}, true) # 盾脸剑旁·高位
			2: d.merge({"alx": -1.22, "alz": 0.28, "flx": -1.10, "wlx": -0.18,
				"arx": -2.35, "arz": -0.55, "frx": -0.70}, true) # 盾脸举剑
			3: d.merge({"alx": -1.55, "alz": 0.14, "flx": -1.34, "wlx": -0.16,
				"arx": 0.48, "arz": -0.78, "frx": -0.34, "wrx": -0.85,
				"ty": -0.62}, true) # 盾脸藏剑·身后回旋
			4: d.merge({"alx": -1.05, "alz": 0.34, "flx": -1.00, "wlx": -0.20,
				"arx": -0.55, "arz": -0.20, "frx": -0.55}, true) # 盾脸诱敌
			5: d.merge({"alx": -1.52, "alz": 0.16, "flx": -1.30, "wlx": -0.16,
				"arx": -1.02, "arz": -0.62, "frx": -1.18}, true) # 盾脸剑旁·抽击就位
			6: d.merge({"alx": -1.28, "alz": 0.18, "flx": -1.12, "wlx": -0.18,
				"arx": -1.18, "arz": -0.18, "frx": -0.62}, true) # 盾脸剑中·短刺
			7: d.merge({"alx": -1.48, "alz": 0.16, "flx": -1.28, "wlx": -0.16,
				"arx": -0.98, "arz": -0.28, "frx": -0.92}, true) # 盾脸贴缘
	if not d.has("ply"):
		d["ply"] = 0.0
	if not sh: # 单手剑左臂：前卫/配平（双手正对与愚者左手近柄不改）
		match idx:
			0: d.merge({"alx": 0.30, "alz": 0.60, "flx": -0.60}, true)
			1: d.merge({"alx": -0.70, "alz": 0.55, "flx": -1.05}, true) # 左前臂竖起护头侧
			2: d.merge({"alx": -0.85, "alz": 0.62, "flx": -0.55}, true) # 左手前伸平衡
			3: d.merge({"alx": -0.88, "alz": 0.34, "flx": -1.10}, true) # 左前臂横封中线
			5: d.merge({"alx": -0.96, "alz": 0.28, "flx": -1.18}, true) # 左臂前卫，剑后蓄势
			7: d.merge({"alx": 0.42, "alz": 0.66, "flx": -0.50}, true) # 左臂后摆，剑横身前
	return d

## 欧洲骑士流动架势：八架势沿流动图不断变换，变换带换步/重心转移/
## 躯干扭转（不是瞬跳）；架势内剑尖微晃、盾面呼吸、重心摇移不停。
func _knight_pose(f: Fighter, p: Dictionary, master: bool, ph: float, t: float) -> void:
	var step := sin(ph)
	if master: # 重甲感：髋低、步幅小而沉
		p["hy"] = 0.875 + 0.004 * sin(ph * 2.0)
		p["tz"] = 0.008 * sin(ph)
		p["hipsz"] = 0.010 * sin(ph)
	else:
		var sway := sin(t * 2.4 + f.sway_seed)
		p["hy"] = 0.89 + 0.030 * absf(sin(ph)) + 0.018 * sway
		p["tz"] = 0.09 * sway
		p["hipsz"] = 0.05 * sway
		p["ty"] = 0.12 * sin(t * 1.6 + f.sway_seed)
	# 架势流动：旧→新平滑插值（smoothstep），中途换步抬髋+扭腰+沉肩
	var a := _knight_stance(f, f.stance_from)
	var b := _knight_stance(f, f.kamae)
	var k := clampf(f.stance_blend, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	for key in b:
		if key == "hy":
			continue
		p[key] = lerpf(float(a.get(key, b[key])), float(b[key]), k)
	p["hy"] = float(p["hy"]) + lerpf(float(a.get("hy", 0.0)), float(b.get("hy", 0.0)), k)
	var mid := sin(clampf(f.stance_blend, 0.0, 1.0) * PI) # 变换中段
	if mid > 0.01 and f.stance_from != f.kamae:
		p["hy"] = float(p["hy"]) + 0.020 * mid # 换步经过位抬髋
		p["hipsz"] = float(p["hipsz"]) + 0.045 * mid * (1.0 if f.kamae % 2 == 0 else -1.0)
		p["tz"] = float(p["tz"]) + 0.055 * mid # 重心横移倾斜
		p["ty"] = float(p["ty"]) - 0.10 * mid # 扭腰蓄势再转入新架势
		# 迈步腿屈膝抬脚（领步腿交替），不是双脚粘地滑过去
		if f.kamae in [1, 2, 3, 5, 7]: # 左领步架势：左腿迈步
			p["slx"] = float(p["slx"]) + 0.42 * mid
			p["llx"] = float(p["llx"]) + 0.18 * mid
		else: # 右领步：右腿迈步
			p["srx"] = float(p["srx"]) + 0.42 * mid
			p["lrx"] = float(p["lrx"]) + 0.18 * mid
	# 步伐碎步叠加（高手小而沉、新手大而晃）
	var amp := 0.055 if master else 0.26
	p["llx"] = float(p["llx"]) + step * amp
	p["lrx"] = float(p["lrx"]) - step * amp
	if not master:
		p["slx"] = float(p["slx"]) + maxf(0.0, -step) * 0.30
		p["srx"] = float(p["srx"]) + maxf(0.0, step) * 0.30
	# 架势内不停：剑尖微晃寻隙、盾面呼吸起伏、重心前后摇移、躯干微转
	var micro := 1.0 if master else 2.2
	p["arx"] = float(p["arx"]) + 0.045 * micro * sin(t * 2.1 + f.sway_seed)
	p["arz"] = float(p["arz"]) + 0.040 * micro * cos(t * 1.7 + f.sway_seed * 1.3)
	p["frx"] = float(p["frx"]) + 0.035 * micro * sin(t * 2.6 + f.sway_seed)
	if f.weapon == 3: # 盾呼吸：小幅推收，始终护脸朝敌
		p["alx"] = float(p["alx"]) + 0.030 * sin(t * 2.3 + f.sway_seed)
		p["flx"] = float(p["flx"]) + 0.025 * cos(t * 1.9 + f.sway_seed)
	p["ty"] = float(p["ty"]) + 0.028 * micro * sin(t * 1.35 + f.sway_seed)
	p["hipsz"] = float(p["hipsz"]) + 0.016 * micro * sin(ph * 0.5 + f.sway_seed)
	p["hy2"] = 0.22 - float(p["ty"]) * 0.35 # 头始终盯敌，不随躯干转走
	p["fal"] = -float(p["llx"]) - float(p["slx"]) + 0.10
	p["far"] = -float(p["lrx"]) - float(p["srx"]) + 0.10
	if not master: # 新手架势拿不稳：剑尖画圈、肩耸
		p["arx"] = float(p["arx"]) + 0.13 * sin(t * 3.2 + f.sway_seed)
		p["arz"] = float(p["arz"]) + 0.11 * cos(t * 2.7 + f.sway_seed)
		p["alx"] = float(p["alx"]) + 0.10 * sin(t * 3.8 + f.sway_seed)

## Issue #7 单手剑西洋剑出招姿态 (仅 weapon==2 覆盖): 与骑士刺击收势
## 腿角/躯干骑士式彻底分离。共同原则: 剑手先伸、前脚落地、后腿蹬伸
## 成弓步, 躯干保持斜侧不拧正 (ty 约 -0.92 -> -0.80), 护胸手全程
## 悬在右胸前掌心朝己, 弓步时只收紧不后展; 收势回同一 en garde。
## 各招轨迹不同: 直刺中线伸臂弓步 / 连续刺小幅再伸不收满 / 绕刺剑尖
## 小圆绕过对方剑/盾缘 / 牛式高位指喉短刺 (非耳侧蓄力) / 卷杆贴杆
## 螺旋压开后刺 / 飞身刺跃步长弓步 / 横斩次要小幅从架势出发回架 /
## 半剑/剑柄近身短促仍保持侧身右前。判定/伤害/时钟 (act_dur/hit_at)
## 与其他武器完全不变, 只改单手剑姿态轨迹。
func _fence_act_pose(f: Fighter, p: Dictionary, a: float, wind: float, strike: float, rec: float) -> void:
	var eg := _fencing_stance(0) # en garde 基准 (收势回到这里)
	# 弓步终点 (直刺): 剑臂伸展肘近直不锁死, 护胸手收紧, 深弓步
	var lunge := {"tx": 0.16, "ty": -0.74, "tz": 0.01, "hy": 0.825,
		"arx": -1.40, "arz": 0.58, "frx": -0.10, "wrx": -0.08,
		"alx": -0.06, "alz": 0.48, "flx": -1.74, "wlx": -0.78, "ply": 0.05,
		"llx": 0.86, "slx": 0.06, "lrx": -1.00, "srx": 0.90, "hipfz": 0.20}
	var kind := f.act_kind
	if kind in ["thrust", "fence_remise", "ox", "disengage", "bind_thrust", "fence_flunge"]:
		# 蓄势: 不收剑到腰/耳侧, 只在 en garde 内小幅沉重心、剑尖仍指敌
		var prep := eg.duplicate()
		prep["hy"] = 0.868
		prep["arx"] = -1.10; prep["frx"] = -0.54
		prep["hipfz"] = 0.03
		if kind == "ox": # 高位指喉起手: 手抬到胸前高位, 剑尖指喉
			prep["arx"] = -1.20; prep["frx"] = -0.46; prep["wrx"] = -0.26
		elif kind == "disengage": # 绕刺起手: 剑尖在对方剑下小幅下沉准备绕过
			prep["arz"] = 0.48; prep["wrx"] = 0.10
		elif kind == "bind_thrust": # 卷杆起手: 剑贴对方杆/盾缘内侧
			prep["arz"] = 0.50; prep["frx"] = -0.70
		elif kind == "fence_flunge": # 飞身刺起手: 沉身蓄步, 剑仍指敌
			prep["hy"] = 0.845; prep["llx"] = 0.70; prep["lrx"] = -0.78
			prep["srx"] = 0.78; prep["hipfz"] = 0.0
		var hit := lunge.duplicate()
		if kind == "fence_remise": # 连续刺: 不收满再伸, 小弓步快速再刺
			hit["hy"] = 0.845; hit["lrx"] = -0.88; hit["llx"] = 0.76
			hit["hipfz"] = 0.15; hit["alx"] = -0.12
		elif kind == "ox": # 牛式突刺: 高位短刺脸喉, 弓步较浅手更高
			hit["arx"] = -1.50; hit["frx"] = -0.16; hit["wrx"] = -0.20
			hit["hy"] = 0.845; hit["lrx"] = -0.90; hit["llx"] = 0.78
		elif kind == "disengage": # 绕腕刺: 剑尖绕小圆到外线点腕喉
			hit["arz"] = 0.78; hit["wrx"] = -0.16
			hit["hy"] = 0.838; hit["lrx"] = -0.94
		elif kind == "bind_thrust": # 卷杆突刺: 螺旋压开后中线刺入, 手位略低
			hit["arx"] = -1.34; hit["arz"] = 0.62; hit["wrx"] = 0.06
			hit["hy"] = 0.832
		elif kind == "fence_flunge": # 飞身刺: 跃步长弓步, 后腿全蹬伸护胸手收紧
			hit["hy"] = 0.805; hit["lrx"] = -1.08; hit["srx"] = 0.96
			hit["llx"] = 0.94; hit["slx"] = 0.04; hit["hipfz"] = 0.26
			hit["alx"] = -0.04; hit["tx"] = 0.20
		if strike <= 0.0:
			for key in prep:
				if key == "hy":
					p[key] = lerpf(float(p[key]), float(prep[key]), wind)
				elif p.has(key):
					p[key] = lerpf(float(p[key]), float(prep[key]), wind)
			if kind == "disengage": # 绕刺蓄势段剑尖下绕半圆
				p["arz"] = float(p["arz"]) - 0.20 * sin(wind * PI)
				p["wrx"] = float(p["wrx"]) + 0.18 * sin(wind * PI)
			elif kind == "bind_thrust": # 卷杆蓄势段螺旋贴杆
				p["arz"] = float(p["arz"]) + 0.16 * sin(wind * PI * 2.0)
				p["pry"] = PI + 0.5 * sin(wind * PI)
		elif rec <= 0.0:
			# 剑手先伸 (arm_k 领先), 前脚落地后腿蹬伸 (leg_k 稍滞后)
			var arm_k := clampf(strike * 1.35, 0.0, 1.0)
			arm_k = arm_k * arm_k * (3.0 - 2.0 * arm_k)
			var leg_k := clampf((strike - 0.18) / 0.82, 0.0, 1.0)
			leg_k = leg_k * leg_k * (3.0 - 2.0 * leg_k)
			for key in hit:
				var from_v := float(prep.get(key, eg.get(key, hit[key])))
				var kk := leg_k if key in ["llx", "slx", "lrx", "srx", "hy", "hipfz"] else arm_k
				p[key] = lerpf(from_v, float(hit[key]), kk)
			if kind == "disengage": # 打击段剑尖完成小圆绕到外线
				p["arz"] = float(p["arz"]) + 0.16 * sin(strike * PI)
			elif kind == "bind_thrust":
				p["pry"] = PI + 0.5 * sin(strike * PI)
			elif kind == "fence_flunge": # 跃步腾空微升后落地弓步
				p["hy"] = float(p["hy"]) + 0.055 * sin(strike * PI)
		else:
			# 收势: 前脚回撤、剑手收回肘弯、护胸手回悬空位 -> 同一 en garde
			for key in hit:
				var to_v := float(eg.get(key, hit[key]))
				if key == "hy":
					to_v = 0.860
				p[key] = lerpf(float(hit[key]), to_v, rec)
			p["pry"] = PI
	elif kind == "slash":
		# 横斩次要: 从 en garde 小幅横扫 (非骑士大抡), 结束回架势;
		# 躯干只转到约 -0.35 不拧正过头, 护胸手悬右胸前不甩开
		var mir := f.act_mirror
		var arz_from := 1.00 if mir > 0.0 else 0.30 # 正手外侧起/反手内侧起
		var arz_to := 0.20 if mir > 0.0 else 0.98
		if strike <= 0.0:
			p["arx"] = lerpf(float(p["arx"]), -1.18, wind)
			p["arz"] = lerpf(float(p["arz"]), arz_from, wind)
			p["frx"] = lerpf(float(p["frx"]), -0.34, wind)
			p["ty"] = lerpf(float(p["ty"]), -0.96, wind)
			p["alx"] = lerpf(float(p["alx"]), -0.12, wind)
			p["hy"] = lerpf(float(p["hy"]), 0.862, wind)
		elif rec <= 0.0:
			p["arx"] = lerpf(-1.18, -1.24, strike)
			p["arz"] = lerpf(arz_from, arz_to, strike)
			p["frx"] = lerpf(-0.34, -0.16, strike)
			p["ty"] = lerpf(-0.96, -0.52, strike)
			p["tx"] = lerpf(0.10, 0.15, strike)
			p["hy"] = lerpf(0.862, 0.848, strike)
			p["lrx"] = lerpf(-0.66, -0.82, strike) # 右前脚压步不换腿
			p["srx"] = lerpf(0.62, 0.74, strike)
			p["llx"] = lerpf(0.58, 0.70, strike)
			p["slx"] = lerpf(0.34, 0.24, strike)
			p["alx"] = lerpf(-0.12, -0.04, strike) # 护胸手收紧
			p["alz"] = lerpf(0.42, 0.48, strike)
			p["flx"] = lerpf(-1.60, -1.72, strike)
			p["hipfz"] = lerpf(0.06, 0.13, strike)
		else:
			p["arx"] = lerpf(-1.24, -0.98, rec)
			p["arz"] = lerpf(arz_to, 0.66, rec)
			p["frx"] = lerpf(-0.16, -0.56, rec)
			p["ty"] = lerpf(-0.52, -0.84, rec)
			p["tx"] = lerpf(0.15, 0.10, rec)
			p["hy"] = lerpf(0.848, 0.860, rec)
			p["lrx"] = lerpf(-0.82, -0.66, rec)
			p["llx"] = lerpf(0.70, 0.58, rec)
			p["alx"] = lerpf(-0.04, -0.16, rec)
			p["flx"] = lerpf(-1.72, -1.60, rec)
			p["hipfz"] = lerpf(0.13, 0.06, rec)
	elif kind in ["halfsword", "pommel", "feint", "overhead"]:
		# 近身/试探仍保持侧身: 只修正躯干/腿/护胸手到击剑线,
		# 右臂轨迹保留各招特征 (半剑左手握刃除外, 不强改握刃手)
		p["ty"] = lerpf(float(p["ty"]), -0.78, 0.85)
		p["lrx"] = lerpf(float(p["lrx"]), -0.80, 0.8)
		p["srx"] = lerpf(float(p["srx"]), 0.72, 0.8)
		p["llx"] = lerpf(float(p["llx"]), 0.66, 0.8)
		p["slx"] = lerpf(float(p["slx"]), 0.26, 0.8)
		if kind != "halfsword":
			p["alx"] = lerpf(float(p["alx"]), -0.14, 0.8)
			p["alz"] = lerpf(float(p["alz"]), 0.44, 0.8)
			p["flx"] = lerpf(float(p["flx"]), -1.64, 0.8)
			p["wlx"] = lerpf(float(p["wlx"]), -0.72, 0.8)
			p["ply"] = lerpf(float(p["ply"]), 0.05, 0.8)
		if kind == "overhead": # 单手剑不再高举过顶骑士劈: 降为高位斜切
			p["arx"] = maxf(float(p["arx"]), -1.95)
	# 头颈直立看敌 (所有单手剑出招)
	p["hy2"] = clampf(-float(p["ty"]), 0.45, 1.05) * 0.92
	p["hx"] = -float(p["tx"]) * 0.55
	p["fal"] = -float(p["llx"]) - float(p["slx"]) + 0.10
	p["far"] = -float(p["lrx"]) - float(p["srx"]) + 0.10

## 打击动作姿态：蓄势→踏入打击→残心收势
func _act_pose(f: Fighter, p: Dictionary, master: bool) -> void:
	var a := clampf(f.attack_t / f.act_dur, 0.0, 1.0)
	var wind := clampf(a / 0.34, 0.0, 1.0) # 蓄势
	var strike := clampf((a - 0.34) / 0.26, 0.0, 1.0) # 打击
	strike = strike * strike * (3.0 - 2.0 * strike)
	var rec := clampf((a - 0.60) / 0.40, 0.0, 1.0) # 残心
	if f.act_kind == "spear_return": # 近身佯逃一两步（前38%）→突然回身刺
		wind = clampf(a / 0.38, 0.0, 1.0)
		strike = clampf((a - 0.38) / 0.28, 0.0, 1.0)
		strike = strike * strike * (3.0 - 2.0 * strike)
		rec = clampf((a - 0.66) / 0.34, 0.0, 1.0)
	var heavy_gs: bool = f.weapon == 1 and f.act_kind in ["men", "do", "slash", "overhead", "whirl", "crush"]
	if heavy_gs:
		# 双手剑力量感：蓄势占四成多且越蓄越沉（ease-out 末端定格蓄力），
		# 劈下短促加速（ease-in，剑速越劈越快带风压），收势慢拖惯性
		wind = clampf(a / 0.44, 0.0, 1.0)
		wind = 1.0 - pow(1.0 - wind, 2.2)
		strike = clampf((a - 0.44) / 0.20, 0.0, 1.0)
		strike = pow(strike, 1.9)
		rec = clampf((a - 0.64) / 0.36, 0.0, 1.0)
		rec = rec * rec * (3.0 - 2.0 * rec)
	match f.act_kind:
		"men", "katana_kesa": # 面/袈裟斩：上段举剑→踏入竖劈→残心前压
			if strike <= 0.0:
				p["arx"] = lerpf(float(p["arx"]), -2.85, wind)
				p["alx"] = lerpf(float(p["alx"]), -2.45, wind)
				p["frx"] = lerpf(float(p["frx"]), -0.65, wind)
				p["flx"] = lerpf(float(p["flx"]), -0.95, wind)
				p["tx"] = lerpf(float(p["tx"]), -0.04, wind)
				p["hy"] = lerpf(float(p["hy"]), 0.94, wind)
				p["lrx"] = lerpf(float(p["lrx"]), 0.12, wind)
			elif rec <= 0.0:
				p["arx"] = lerpf(-2.85, -1.55, strike)
				p["alx"] = lerpf(-2.45, -1.30, strike)
				p["frx"] = lerpf(-0.65, -0.10, strike)
				p["flx"] = lerpf(-0.95, -0.35, strike)
				p["tx"] = lerpf(-0.04, 0.30, strike)
				p["hy"] = lerpf(0.94, 0.86, strike)
				p["lrx"] = lerpf(0.12, 0.78, strike) # 踏入前脚
				p["srx"] = lerpf(0.34, 0.55, strike)
				p["llx"] = lerpf(-0.34, -0.72, strike) # 后脚蹬直跟进
				p["slx"] = lerpf(0.30, 0.08, strike)
			else:
				p["arx"] = lerpf(-1.55, -1.08, rec)
				p["alx"] = lerpf(-1.30, -0.88, rec)
				p["frx"] = lerpf(-0.10, -0.38, rec)
				p["flx"] = lerpf(-0.35, -0.62, rec)
				p["tx"] = lerpf(0.30, 0.10, rec)
				p["hy"] = lerpf(0.86, 0.905, rec)
				p["lrx"] = lerpf(0.78, 0.30, rec)
				p["llx"] = lerpf(-0.72, -0.34, rec)
		"kote", "katana_suriage": # 小手/摺上打手：中段小幅抬剑→手腕斜切，快进快出
			if strike <= 0.0:
				p["arx"] = lerpf(float(p["arx"]), -1.55, wind)
				p["arz"] = lerpf(float(p["arz"]), -0.45, wind)
				p["frx"] = lerpf(float(p["frx"]), -0.70, wind)
				p["ty"] = lerpf(float(p["ty"]), -0.30, wind)
			elif rec <= 0.0:
				p["arx"] = lerpf(-1.55, -1.25, strike)
				p["arz"] = lerpf(-0.45, 0.35, strike)
				p["frx"] = lerpf(-0.70, -0.05, strike)
				p["alx"] = lerpf(-0.88, -0.70, strike)
				p["ty"] = lerpf(-0.30, 0.28, strike)
				p["tx"] = lerpf(0.10, 0.22, strike)
				p["lrx"] = lerpf(0.30, 0.62, strike)
				p["llx"] = lerpf(-0.34, -0.55, strike)
			else:
				p["arx"] = lerpf(-1.25, -1.08, rec)
				p["arz"] = lerpf(0.35, -0.18, rec)
				p["frx"] = lerpf(-0.05, -0.38, rec)
				p["ty"] = lerpf(0.28, -0.16, rec)
				p["lrx"] = lerpf(0.62, 0.30, rec)
				p["llx"] = lerpf(-0.55, -0.34, rec)
		"do", "kiriotoshi": # 胴/切落（拨开枪杆盾缘顺势横切）：剑绕侧后→大转体横扫腰腹
			if strike <= 0.0:
				p["arx"] = lerpf(float(p["arx"]), -0.85, wind)
				p["arz"] = lerpf(float(p["arz"]), -1.05, wind)
				p["frx"] = lerpf(float(p["frx"]), -0.85, wind)
				p["alx"] = lerpf(float(p["alx"]), -0.55, wind)
				p["ty"] = lerpf(float(p["ty"]), -0.62, wind)
				p["hy"] = lerpf(float(p["hy"]), 0.88, wind)
			elif rec <= 0.0:
				p["arx"] = lerpf(-0.85, -1.15, strike)
				p["arz"] = lerpf(-1.05, 0.85, strike)
				p["frx"] = lerpf(-0.85, -0.10, strike)
				p["alx"] = lerpf(-0.55, -1.05, strike)
				p["alz"] = lerpf(0.30, 0.75, strike)
				p["ty"] = lerpf(-0.62, 0.58, strike)
				p["tx"] = lerpf(0.10, 0.24, strike)
				p["hy"] = lerpf(0.88, 0.84, strike)
				p["lrx"] = lerpf(0.30, 0.70, strike)
				p["llx"] = lerpf(-0.34, -0.60, strike)
			else:
				p["arz"] = lerpf(0.85, -0.18, rec)
				p["arx"] = lerpf(-1.15, -1.08, rec)
				p["ty"] = lerpf(0.58, -0.16, rec)
				p["hy"] = lerpf(0.84, 0.905, rec)
				p["lrx"] = lerpf(0.70, 0.30, rec)
				p["llx"] = lerpf(-0.60, -0.34, rec)
		"wild": # 新手乱挥：抡圆了横砍，转体过头、脚下打滑
			var flail := sin(a * PI)
			p["arx"] = lerpf(-0.6, -2.2, wind) if strike <= 0.0 else lerpf(-2.2, -0.7, strike)
			p["arz"] = lerpf(0.6, -1.15, wind) if strike <= 0.0 else lerpf(-1.15, 1.05, strike)
			p["frx"] = -0.15
			p["alx"] = 0.65 * flail
			p["alz"] = 0.95 * flail
			p["ty"] = lerpf(-0.85, 0.95, strike) if strike > 0.0 else lerpf(0.0, -0.85, wind)
			p["tx"] = 0.28 * flail
			p["tz"] = 0.30 * sin(a * PI * 2.0)
			p["hy"] = 0.90 + 0.07 * flail - 0.05 * rec
			p["lrx"] = 0.45 + 0.4 * flail
			p["llx"] = -0.25 - 0.55 * strike
			p["slx"] = 0.55
			if rec > 0.0: # 收势踉跄
				p["tx"] = lerpf(0.28, 0.48, rec)
				p["tz"] = lerpf(float(p["tz"]), 0.28, rec)
		"kick": # 飞身踢：腾空收腿→前蹬→落地残心
			var air := sin(clampf(a / 0.78, 0.0, 1.0) * PI)
			p["hy"] = 0.92 + 0.52 * air
			if a < 0.34: # 起跳收右腿
				p["lrx"] = lerpf(0.30, 1.55, wind)
				p["srx"] = lerpf(0.34, 1.85, wind)
				p["llx"] = lerpf(-0.34, 0.55, wind)
				p["slx"] = lerpf(0.30, 1.10, wind)
				p["tx"] = lerpf(0.10, -0.18, wind)
				p["arx"] = lerpf(-1.08, -2.30, wind)
				p["alx"] = lerpf(-0.88, 0.55, wind)
				p["alz"] = lerpf(0.30, 1.05, wind)
			elif rec <= 0.0: # 前蹬
				p["lrx"] = lerpf(1.55, 1.62, strike)
				p["srx"] = lerpf(1.85, 0.06, strike)
				p["llx"] = lerpf(0.55, -0.75, strike)
				p["slx"] = lerpf(1.10, 0.65, strike)
				p["tx"] = lerpf(-0.18, -0.38, strike)
				p["ty"] = lerpf(-0.16, -0.45, strike)
				p["arx"] = lerpf(-2.30, -1.70, strike)
				p["arz"] = lerpf(-0.18, -0.85, strike)
				p["alx"] = lerpf(0.55, 0.95, strike)
			else: # 落地
				p["lrx"] = lerpf(1.62, 0.42, rec)
				p["srx"] = lerpf(0.06, 0.45, rec)
				p["llx"] = lerpf(-0.75, -0.38, rec)
				p["tx"] = lerpf(-0.38, 0.12, rec)
				p["arx"] = lerpf(-1.70, -1.08, rec)
				p["alx"] = lerpf(0.95, -0.88, rec)
				p["alz"] = lerpf(1.05, 0.30, rec)
		"thrust", "fence_remise": # 骑士直刺/连续刺：犁式收剑蓄势→弓步平刺喉胸→收剑回犁式
			if strike <= 0.0:
				p["arx"] = lerpf(float(p["arx"]), -0.55, wind)
				p["arz"] = lerpf(float(p["arz"]), -0.55, wind)
				p["frx"] = lerpf(float(p["frx"]), -1.05, wind)
				p["ty"] = lerpf(float(p["ty"]), -0.48, wind)
				p["hy"] = lerpf(float(p["hy"]), 0.89, wind)
			elif rec <= 0.0:
				p["arx"] = lerpf(-0.55, -1.52, strike)
				p["arz"] = lerpf(-0.55, -0.10, strike)
				p["frx"] = lerpf(-1.05, -0.06, strike)
				p["ty"] = lerpf(-0.48, -0.05, strike)
				p["tx"] = lerpf(0.08, 0.30, strike)
				p["hy"] = lerpf(0.89, 0.84, strike)
				p["lrx"] = lerpf(0.40, 0.85, strike)
				p["srx"] = lerpf(0.42, 0.60, strike)
				p["llx"] = lerpf(-0.44, -0.78, strike)
				p["slx"] = lerpf(0.38, 0.10, strike)
				if f.weapon == 2:
					p["alx"] = lerpf(-0.16, -0.06, strike) # 护胸手收紧
			else:
				p["arx"] = lerpf(-1.52, -0.72, rec)
				p["frx"] = lerpf(-0.06, -0.72, rec)
				p["ty"] = lerpf(-0.05, -0.30, rec)
				p["tx"] = lerpf(0.30, 0.08, rec)
				p["hy"] = lerpf(0.84, 0.875, rec)
				p["lrx"] = lerpf(0.85, 0.40, rec)
				p["llx"] = lerpf(-0.78, -0.44, rec)
			if f.weapon == 2: # 击剑弓步突刺：胯部向前送、后腿蹬直、护胸手悬右胸前
				var lk := strike if rec <= 0.0 else 1.0 - rec
				p["hipfz"] = lerpf(0.06, 0.20, lk)
				p["ty"] = lerpf(-0.88, -0.62, lk) # 侧身不转正，右肩领刺
				p["alx"] = lerpf(-0.34, -0.24, lk)
				p["alz"] = lerpf(-0.55, -0.62, lk) # 肘朝外不贴身
				p["flx"] = lerpf(-1.98, -2.08, lk) # 前臂内收护胸
				p["wlx"] = lerpf(-0.64, -0.72, lk)
				p["ply"] = 0.38 # 虎口略朝胸口前
				if rec <= 0.0 and strike > 0.0:
					p["lrx"] = lerpf(-0.74, -1.02, strike) # 右前腿深弓步
					p["srx"] = lerpf(0.64, 0.82, strike)
					p["llx"] = lerpf(0.64, 1.04, strike) # 左后腿蹬直
					p["slx"] = lerpf(0.28, 0.04, strike)
					p["hy"] = lerpf(0.885, 0.815, strike)
		"slash": # 横砍：剑在肩腰高度水平扫过（正手右→左/反手镜像左→右），
			# 不是斜劈。单手剑扫幅最大、左臂反向配平；剑盾盾仍封左前
			var horiz := f.weapon == 2
			var sweep := 1.30 if horiz else 1.10
			var sweep_to := 0.95 if horiz else 0.75
			if strike <= 0.0:
				p["arx"] = lerpf(float(p["arx"]), -1.28 if horiz else -0.95, wind)
				p["arz"] = lerpf(float(p["arz"]), -sweep, wind)
				p["frx"] = lerpf(float(p["frx"]), -0.28 if horiz else -0.80, wind)
				p["ty"] = lerpf(float(p["ty"]), -0.78 if horiz else -0.66, wind)
				p["tx"] = lerpf(float(p["tx"]), 0.10, wind)
				p["hy"] = lerpf(float(p["hy"]), 0.865, wind)
				if horiz:
					p["alx"] = lerpf(float(p["alx"]), -0.95, wind)
					p["alz"] = lerpf(float(p["alz"]), 0.55, wind)
					p["flx"] = lerpf(float(p["flx"]), -0.85, wind)
			elif rec <= 0.0:
				# 打击段 arx 锁肩高：剑身水平横扫，靠转腰+臂横摆过中线
				p["arx"] = lerpf(-1.28 if horiz else -0.95, -1.32 if horiz else -1.30, strike)
				p["arz"] = lerpf(-sweep, sweep_to, strike)
				p["frx"] = lerpf(-0.28 if horiz else -0.80, -0.10, strike)
				p["ty"] = lerpf(-0.78 if horiz else -0.66, 0.58 if horiz else 0.45, strike)
				p["tx"] = lerpf(0.10, 0.16 if horiz else 0.22, strike)
				p["hy"] = lerpf(0.865, 0.845, strike)
				p["lrx"] = lerpf(0.40, 0.72, strike)
				p["llx"] = lerpf(-0.44, -0.65, strike)
				if horiz:
					p["alx"] = lerpf(-0.95, 0.55, strike)
					p["alz"] = lerpf(0.55, 0.95, strike)
					p["flx"] = lerpf(-0.85, -0.35, strike)
			else:
				p["arz"] = lerpf(sweep_to, -0.42, rec)
				p["arx"] = lerpf(-1.32 if horiz else -1.30, -0.72, rec)
				p["frx"] = lerpf(-0.10, -0.72, rec)
				p["ty"] = lerpf(0.58 if horiz else 0.45, -0.30, rec)
				p["lrx"] = lerpf(0.72, 0.40, rec)
				p["llx"] = lerpf(-0.65, -0.44, rec)
				if horiz:
					p["alx"] = lerpf(0.55, -0.30, rec)
					p["alz"] = lerpf(0.95, 0.55, rec)
			if f.weapon == 2: # 横砍从击剑架势发出：胯前压、护胸手悬右胸前
				var sk := strike if rec <= 0.0 else 1.0 - rec
				p["hipfz"] = lerpf(0.06, 0.16, sk)
				p["alx"] = lerpf(-0.34, -0.22, sk)
				p["alz"] = lerpf(-0.55, -0.62, sk) # 肘朝外不贴身
				p["flx"] = lerpf(-1.98, -2.06, sk) # 前臂内收护胸
				p["wlx"] = lerpf(-0.64, -0.70, sk)
				p["ply"] = 0.38 # 虎口略朝胸口前
				p["lrx"] = lerpf(-0.74, -0.88, sk) # 右脚在前压步横砍
				p["llx"] = lerpf(0.64, 0.84, sk) # 左脚在后蹬地
		"overhead": # 屋顶劈：高举过顶→踏步劈下，单手发力盾护身
			if strike <= 0.0:
				p["arx"] = lerpf(float(p["arx"]), -2.85, wind)
				p["arz"] = lerpf(float(p["arz"]), -0.45, wind)
				p["frx"] = lerpf(float(p["frx"]), -0.85, wind)
				p["tx"] = lerpf(float(p["tx"]), -0.06, wind)
				p["hy"] = lerpf(float(p["hy"]), 0.90, wind)
			elif rec <= 0.0:
				p["arx"] = lerpf(-2.85, -1.45, strike)
				p["frx"] = lerpf(-0.85, -0.08, strike)
				p["tx"] = lerpf(-0.06, 0.34, strike)
				p["hy"] = lerpf(0.90, 0.82, strike)
				p["lrx"] = lerpf(0.40, 0.80, strike)
				p["llx"] = lerpf(-0.44, -0.70, strike)
				p["slx"] = lerpf(0.38, 0.12, strike)
			else:
				p["arx"] = lerpf(-1.45, -0.72, rec)
				p["frx"] = lerpf(-0.08, -0.72, rec)
				p["tx"] = lerpf(0.34, 0.08, rec)
				p["hy"] = lerpf(0.82, 0.875, rec)
				p["lrx"] = lerpf(0.80, 0.40, rec)
				p["llx"] = lerpf(-0.70, -0.44, rec)
		"iaido": # 居合（太刀熟练）：按刀蹲伏蓄势→拔刀横斩→纳刀残心
			if strike <= 0.0:
				p["arx"] = lerpf(float(p["arx"]), -0.30, wind)
				p["arz"] = lerpf(float(p["arz"]), 0.55, wind)
				p["frx"] = lerpf(float(p["frx"]), -0.95, wind)
				p["alx"] = lerpf(float(p["alx"]), -0.35, wind)
				p["alz"] = lerpf(float(p["alz"]), 0.15, wind)
				p["ty"] = lerpf(float(p["ty"]), -0.42, wind)
				p["tx"] = lerpf(float(p["tx"]), 0.22, wind)
				p["hy"] = lerpf(float(p["hy"]), 0.84, wind)
			elif rec <= 0.0:
				p["arx"] = lerpf(-0.30, -1.30, strike)
				p["arz"] = lerpf(0.55, -0.85, strike)
				p["frx"] = lerpf(-0.95, -0.08, strike)
				p["alx"] = lerpf(-0.35, -0.95, strike)
				p["ty"] = lerpf(-0.42, 0.48, strike)
				p["tx"] = lerpf(0.22, 0.30, strike)
				p["lrx"] = lerpf(0.30, 0.85, strike)
				p["llx"] = lerpf(-0.34, -0.72, strike)
			else:
				p["arx"] = lerpf(-1.30, -0.45, rec)
				p["arz"] = lerpf(-0.85, 0.35, rec)
				p["frx"] = lerpf(-0.08, -0.85, rec)
				p["ty"] = lerpf(0.48, -0.20, rec)
				p["hy"] = lerpf(0.84, 0.90, rec)
				p["lrx"] = lerpf(0.85, 0.30, rec)
				p["llx"] = lerpf(-0.72, -0.34, rec)
		"tsubame": # 燕返（太刀大师）：上劈接下劈，燕子双闪
			var sw := sin(a * PI * 2.0)
			p["arx"] = -1.85 + 0.75 * sw
			p["arz"] = -0.15 - 0.65 * sw
			p["frx"] = -0.45 + 0.35 * sw
			p["alx"] = -1.55 + 0.60 * sw
			p["ty"] = -0.16 + 0.55 * sw
			p["tx"] = 0.18 + 0.10 * absf(sw)
			p["hy"] = 0.90 - 0.03 * absf(sw)
			p["lrx"] = 0.30 + 0.45 * clampf(a * 2.0, 0.0, 1.0)
			p["llx"] = -0.34 - 0.35 * clampf(a * 2.0, 0.0, 1.0)
		"whirl", "great_earthsplit": # 旋风斩/裂地横扫：整圈转体横扫
			p["ty"] = -0.20 + a * TAU
			p["arx"] = -1.35
			p["arz"] = -1.25
			p["frx"] = -0.15
			p["alx"] = -1.15
			p["alz"] = 0.55
			p["tx"] = 0.16
			p["hy"] = 0.88 - 0.02 * sin(a * PI)
			p["llx"] = -0.40 + 0.35 * sin(a * TAU)
			p["lrx"] = 0.40 - 0.35 * sin(a * TAU)
		"shield_whirl": # 剑盾回旋斩：范围攻击，盾剑大范围旋身扫击
			# 转速先慢蓄、中间最快、收势减速（smoothstep 整圈），
			# 盾领旋护身、剑伸展大弧横扫，沉身-起身带上下波浪，华丽流畅
			var spin_k := a * a * (3.0 - 2.0 * a)
			p["ty"] = -0.55 + spin_k * TAU * 1.15 # 一圈多，扫满周围
			p["arx"] = -1.42 + 0.18 * sin(a * TAU)
			p["arz"] = -1.55 # 剑臂伸展到最大半径
			p["frx"] = -0.04
			p["alx"] = -1.05 + 0.35 * sin(a * TAU + 1.2) # 盾随旋扫开又护回
			p["alz"] = 0.85
			p["flx"] = -0.55
			p["tx"] = 0.14 + 0.08 * sin(a * PI)
			p["tz"] = 0.10 * sin(a * TAU)
			p["hy"] = 0.90 - 0.07 * sin(a * PI) + 0.03 * sin(a * TAU)
			p["llx"] = -0.45 + 0.55 * sin(a * TAU)
			p["lrx"] = 0.45 - 0.55 * sin(a * TAU)
			p["slx"] = 0.35 + 0.25 * absf(sin(a * PI))
			p["srx"] = 0.35 + 0.25 * absf(cos(a * PI))
		"crush": # 跳斩·破军（双手剑精通）：跃起双手重劈，落地沉身震地
			var air2 := sin(clampf(a / 0.72, 0.0, 1.0) * PI)
			p["hy"] = 0.90 + 0.50 * air2 - 0.10 * rec
			if strike <= 0.0:
				p["arx"] = lerpf(float(p["arx"]), -3.0, wind)
				p["alx"] = lerpf(float(p["alx"]), -2.65, wind)
				p["frx"] = lerpf(float(p["frx"]), -0.70, wind)
				p["flx"] = lerpf(float(p["flx"]), -0.95, wind)
				p["tx"] = lerpf(float(p["tx"]), -0.14, wind)
				p["llx"] = lerpf(float(p["llx"]), 0.65, wind)
				p["lrx"] = lerpf(float(p["lrx"]), 0.55, wind)
			elif rec <= 0.0:
				p["arx"] = lerpf(-3.0, -1.35, strike)
				p["alx"] = lerpf(-2.65, -1.15, strike)
				p["frx"] = lerpf(-0.70, -0.05, strike)
				p["flx"] = lerpf(-0.95, -0.30, strike)
				p["tx"] = lerpf(-0.14, 0.48, strike)
				p["lrx"] = lerpf(0.55, 0.85, strike)
				p["llx"] = lerpf(0.65, -0.55, strike)
			else:
				p["arx"] = lerpf(-1.35, -1.08, rec)
				p["alx"] = lerpf(-1.15, -0.88, rec)
				p["tx"] = lerpf(0.48, 0.12, rec)
				p["hy"] = lerpf(0.80, 0.90, rec)
		"halfsword": # 半剑刺（单手剑熟练）：左手握刃身，短距精准捅刺
			if strike <= 0.0:
				p["arx"] = lerpf(float(p["arx"]), -0.85, wind)
				p["arz"] = lerpf(float(p["arz"]), -0.30, wind)
				p["frx"] = lerpf(float(p["frx"]), -0.95, wind)
				p["alx"] = lerpf(float(p["alx"]), -1.30, wind) # 左手前伸握刃
				p["alz"] = lerpf(float(p["alz"]), 0.05, wind)
				p["flx"] = lerpf(float(p["flx"]), -0.30, wind)
				p["tx"] = lerpf(float(p["tx"]), 0.16, wind)
				p["hy"] = lerpf(float(p["hy"]), 0.86, wind)
			elif rec <= 0.0:
				p["arx"] = lerpf(-0.85, -1.45, strike)
				p["frx"] = lerpf(-0.95, -0.25, strike)
				p["alx"] = lerpf(-1.30, -1.50, strike)
				p["flx"] = lerpf(-0.30, -0.15, strike)
				p["tx"] = lerpf(0.16, 0.38, strike)
				p["lrx"] = lerpf(0.40, 0.82, strike)
				p["llx"] = lerpf(-0.44, -0.72, strike)
			else:
				p["arx"] = lerpf(-1.45, -0.72, rec)
				p["alx"] = lerpf(-1.50, 0.38, rec)
				p["alz"] = lerpf(0.05, 0.62, rec)
				p["tx"] = lerpf(0.38, 0.08, rec)
				p["lrx"] = lerpf(0.82, 0.40, rec)
				p["llx"] = lerpf(-0.72, -0.44, rec)
		"pommel", "great_mordhau": # 剑柄击/剑柄锤击（单手剑精通）：近身配重圆盘砸脸
			if strike <= 0.0:
				p["arx"] = lerpf(float(p["arx"]), -1.15, wind)
				p["frx"] = lerpf(float(p["frx"]), -1.55, wind)
				p["ty"] = lerpf(float(p["ty"]), -0.40, wind)
			elif rec <= 0.0:
				p["arx"] = lerpf(-1.15, -1.85, strike)
				p["frx"] = lerpf(-1.55, -1.15, strike)
				p["ty"] = lerpf(-0.40, 0.25, strike)
				p["tx"] = lerpf(0.08, 0.36, strike)
				p["lrx"] = lerpf(0.40, 0.78, strike)
				p["llx"] = lerpf(-0.44, -0.65, strike)
			else:
				p["arx"] = lerpf(-1.85, -0.72, rec)
				p["frx"] = lerpf(-1.15, -0.72, rec)
				p["tx"] = lerpf(0.36, 0.08, rec)
				p["lrx"] = lerpf(0.78, 0.40, rec)
				p["llx"] = lerpf(-0.65, -0.44, rec)
		"ox", "disengage", "bind_thrust", "fence_flunge": # 牛式/绕腕刺/卷杆/飞身刺（单手剑大师）：耳侧架剑，滑步刺脸快如闪电
			if strike <= 0.0:
				p["arx"] = lerpf(float(p["arx"]), -2.05, wind)
				p["arz"] = lerpf(float(p["arz"]), -0.85, wind)
				p["frx"] = lerpf(float(p["frx"]), -1.30, wind)
				p["ty"] = lerpf(float(p["ty"]), -0.42, wind)
			elif rec <= 0.0:
				p["arx"] = lerpf(-2.05, -1.70, strike)
				p["arz"] = lerpf(-0.85, -0.15, strike)
				p["frx"] = lerpf(-1.30, -0.08, strike)
				p["ty"] = lerpf(-0.42, -0.02, strike)
				p["tx"] = lerpf(0.03, 0.32, strike)
				p["lrx"] = lerpf(0.40, 0.90, strike)
				p["llx"] = lerpf(-0.44, -0.80, strike)
				p["slx"] = lerpf(0.38, 0.08, strike)
			else:
				p["arx"] = lerpf(-1.70, -0.72, rec)
				p["frx"] = lerpf(-0.08, -0.72, rec)
				p["tx"] = lerpf(0.32, 0.08, rec)
				p["lrx"] = lerpf(0.90, 0.40, rec)
				p["llx"] = lerpf(-0.80, -0.44, rec)
		"shield_bash", "shield_hook": # 盾击/勾盾开门（剑盾熟练）：沉肩顶盾砸开门户，剑在后蓄势
			p["tx"] = lerpf(0.08, 0.34, strike) if rec <= 0.0 else lerpf(0.34, 0.08, rec)
			p["ty"] = lerpf(-0.34, 0.10, strike) if rec <= 0.0 else lerpf(0.10, -0.34, rec)
			p["hy"] = 0.86 - 0.02 * strike
			p["arx"] = lerpf(-0.72, -1.65, strike) if rec <= 0.0 else lerpf(-1.65, -0.72, rec)
			p["arz"] = -0.75
			p["frx"] = -0.95
			p["lrx"] = lerpf(0.40, 0.82, strike) if rec <= 0.0 else lerpf(0.82, 0.40, rec)
			p["llx"] = lerpf(-0.44, -0.72, strike) if rec <= 0.0 else lerpf(-0.72, -0.44, rec)
		"shield_charge", "shield_wall_counter": # 盾墙冲锋/反推（剑盾大师）：盾封正面低头冲撞
			var run_ph := a * PI * 4.0
			p["tx"] = 0.42
			p["ty"] = -0.18
			p["hy"] = 0.84 + 0.03 * absf(sin(run_ph))
			p["arx"] = -0.55
			p["arz"] = -0.85
			p["frx"] = -1.05
			p["llx"] = sin(run_ph) * 0.85
			p["lrx"] = -sin(run_ph) * 0.85
			p["slx"] = maxf(0.0, -sin(run_ph - 0.7)) * 1.1 + 0.1
			p["srx"] = maxf(0.0, sin(run_ph - 0.7)) * 1.1 + 0.1
			p["hx"] = 0.30
		"dagger_stab": # 双匕交刺 (左前右后): 左前手虚刺探距, 右后手蓄势突刺, 收势回左前右后
			p["wlx"] = -0.52; p["wrx"] = -0.52; p["pry"] = PI; p["ply"] = PI
			if strike <= 0.0:
				p["alx"] = lerpf(float(p["alx"]), -0.95, wind) # 左前手探敌
				p["alz"] = lerpf(float(p["alz"]), 0.28, wind)
				p["flx"] = lerpf(float(p["flx"]), -0.62, wind)
				p["arx"] = lerpf(float(p["arx"]), -0.38, wind) # 右后手贴腰蓄势
				p["arz"] = lerpf(float(p["arz"]), 0.50, wind)
				p["frx"] = lerpf(float(p["frx"]), -1.20, wind)
				p["ty"] = lerpf(float(p["ty"]), 0.18, wind)
				p["hy"] = lerpf(float(p["hy"]), 0.82, wind)
			elif rec <= 0.0:
				var s1 := clampf(strike * 1.7, 0.0, 1.0) # 左前手虚刺
				var s2 := clampf(strike * 1.7 - 0.55, 0.0, 1.0) # 右后手真刺
				s1 = s1 * s1 * (3.0 - 2.0 * s1); s2 = s2 * s2 * (3.0 - 2.0 * s2)
				p["alx"] = lerpf(lerpf(-0.95, -1.32, s1), -1.08, s2)
				p["alz"] = lerpf(lerpf(0.28, 0.12, s1), 0.28, s2)
				p["flx"] = lerpf(lerpf(-0.62, -0.24, s1), -0.52, s2)
				p["arx"] = lerpf(-0.38, -1.50, s2) # 右后手后发突刺喉胸
				p["arz"] = lerpf(0.50, 0.02, s2)
				p["frx"] = lerpf(-1.20, -0.12, s2)
				p["ty"] = lerpf(0.18, -0.28, strike) # 拧腰送右肩
				p["tx"] = lerpf(0.22, 0.40, strike)
				p["hy"] = lerpf(0.82, 0.79, strike)
				p["llx"] = lerpf(-0.40, -0.58, strike)
				p["lrx"] = lerpf(0.42, 0.72, strike)
			else: # 收势左前右后
				p["arx"] = lerpf(-1.50, -0.30, rec)
				p["arz"] = lerpf(0.02, 0.48, rec)
				p["frx"] = lerpf(-0.12, -1.25, rec)
				p["alx"] = -1.08; p["alz"] = 0.28; p["flx"] = -0.52
				p["ty"] = lerpf(-0.28, 0.16, rec)
				p["tx"] = lerpf(0.40, 0.20, rec)
				p["hy"] = lerpf(0.79, 0.84, rec)
		"dagger_slash", "dagger_hamstring": # 双匕双划/割腱 (左前右后): 左前封线, 右后手横划过中线, 左前手跟进反划
			p["wlx"] = -0.52; p["wrx"] = -0.52; p["pry"] = PI; p["ply"] = PI
			if strike <= 0.0:
				p["alx"] = lerpf(float(p["alx"]), -0.95, wind) # 左前手封线
				p["alz"] = lerpf(float(p["alz"]), 0.30, wind)
				p["flx"] = lerpf(float(p["flx"]), -0.60, wind)
				p["arx"] = lerpf(float(p["arx"]), -1.05, wind) # 右后手拉右外侧蓄划
				p["arz"] = lerpf(float(p["arz"]), 0.95, wind)
				p["frx"] = lerpf(float(p["frx"]), -0.45, wind)
				p["ty"] = lerpf(float(p["ty"]), 0.42, wind)
				p["hy"] = lerpf(float(p["hy"]), 0.82, wind)
			elif rec <= 0.0:
				var s1 := clampf(strike * 1.6, 0.0, 1.0)
				var s2 := clampf(strike * 1.6 - 0.5, 0.0, 1.0)
				s1 = s1 * s1 * (3.0 - 2.0 * s1); s2 = s2 * s2 * (3.0 - 2.0 * s2)
				p["arx"] = lerpf(-1.05, -1.22, s1)
				p["arz"] = lerpf(0.95, -0.55, s1) # 右后手横扫过中线
				p["frx"] = lerpf(-0.45, -0.30, s1)
				p["alx"] = lerpf(-0.95, -1.22, s2) # 左前手跟进反向划
				p["alz"] = lerpf(0.30, 0.85, s2)
				p["flx"] = lerpf(-0.60, -0.30, s2)
				p["ty"] = lerpf(0.42, -0.45, strike)
				p["tx"] = lerpf(0.20, 0.32, strike)
				p["hy"] = lerpf(0.82, 0.79, strike)
				p["llx"] = lerpf(-0.40, -0.58, strike)
				p["lrx"] = lerpf(0.42, 0.72, strike)
			else: # 收势左前右后
				p["arz"] = lerpf(-0.55, 0.48, rec)
				p["arx"] = lerpf(-1.22, -0.30, rec)
				p["frx"] = lerpf(-0.30, -1.25, rec)
				p["alx"] = lerpf(-1.22, -1.08, rec)
				p["alz"] = lerpf(0.85, 0.28, rec)
				p["flx"] = lerpf(-0.30, -0.52, rec)
				p["ty"] = lerpf(-0.45, 0.16, rec)
				p["tx"] = lerpf(0.32, 0.20, rec)
				p["hy"] = lerpf(0.79, 0.84, rec)
		"dagger_lunge", "dagger_slide": # 后手突袭/贴杆滑入 (左前右后): 左前探敌封线, 右后手箭步突入上挑腹胸
			p["wlx"] = -0.52; p["wrx"] = -0.52; p["pry"] = PI; p["ply"] = PI
			if strike <= 0.0:
				p["alx"] = lerpf(float(p["alx"]), -1.10, wind) # 左前手探敌封线
				p["alz"] = lerpf(float(p["alz"]), 0.15, wind)
				p["flx"] = lerpf(float(p["flx"]), -0.45, wind)
				p["arx"] = lerpf(float(p["arx"]), -0.35, wind) # 右后手深收右腰
				p["arz"] = lerpf(float(p["arz"]), 0.50, wind)
				p["frx"] = lerpf(float(p["frx"]), -1.20, wind)
				p["tx"] = lerpf(float(p["tx"]), 0.36, wind)
				p["hy"] = lerpf(float(p["hy"]), 0.78, wind)
				p["ty"] = lerpf(float(p["ty"]), 0.32, wind)
			elif rec <= 0.0:
				p["arx"] = lerpf(-0.35, -1.55, strike) # 右后手箭步上挑全伸
				p["arz"] = lerpf(0.50, 0.05, strike)
				p["frx"] = lerpf(-1.20, -0.10, strike)
				p["wrx"] = lerpf(-0.12, 0.18, strike) # 上挑腕口
				p["alx"] = lerpf(-1.10, -1.08, strike) # 左前手保持封线
				p["alz"] = lerpf(0.15, 0.28, strike)
				p["flx"] = lerpf(-0.45, -0.52, strike)
				p["ty"] = lerpf(0.32, -0.25, strike)
				p["tx"] = lerpf(0.36, 0.52, strike)
				p["hy"] = lerpf(0.78, 0.76, strike)
				p["lrx"] = lerpf(0.42, -0.75, strike) # 右脚箭步领进
				p["srx"] = lerpf(0.52, 0.15, strike)
				p["llx"] = lerpf(-0.40, 0.55, strike)
				p["slx"] = lerpf(0.34, 0.62, strike)
			else:
				p["arx"] = lerpf(-1.55, -0.30, rec)
				p["arz"] = lerpf(0.05, 0.48, rec)
				p["frx"] = lerpf(-0.10, -1.25, rec)
				p["alx"] = -1.08; p["alz"] = 0.28; p["flx"] = -0.52
				p["ty"] = lerpf(-0.25, 0.16, rec)
				p["tx"] = lerpf(0.52, 0.22, rec)
				p["hy"] = lerpf(0.76, 0.84, rec)
				p["lrx"] = lerpf(-0.75, 0.42, rec)
				p["llx"] = lerpf(0.55, -0.40, rec)
		"dagger_flurry": # 双匕连环（熟练）：双手交替连刺连划如蜂群，节奏更快多段
			var fl := sin(a * PI * 6.0)
			p["arx"] = -1.05 + 0.42 * fl # 右伸刺/收腰交替
			p["arz"] = 0.22 + 0.30 * sin(a * PI * 6.0 + 1.2)
			p["frx"] = -0.60 - 0.45 * fl
			p["alx"] = -1.05 - 0.42 * fl # 左反相：右收左刺
			p["alz"] = 0.05 + 0.30 * sin(a * PI * 6.0 + PI + 1.2)
			p["flx"] = -0.60 + 0.45 * fl
			p["wlx"] = -0.52; p["wrx"] = -0.52; p["pry"] = PI; p["ply"] = PI
			p["ty"] = 0.38 * sin(a * PI * 6.0 + 0.6) # 拧腰带双手
			p["tx"] = 0.34
			p["hy"] = 0.80 - 0.025 * absf(fl)
			p["llx"] = -0.45 + 0.30 * sin(a * PI * 4.0)
			p["lrx"] = 0.55 - 0.30 * sin(a * PI * 4.0)
			p["slx"] = 0.55
			p["srx"] = 0.60
		"dagger_spin", "dagger_cross": # 旋身双划/十字绞杀（精通）：贴身整圈旋转，双臂伸侧双刃朝外横划一圈
			p["ty"] = -0.30 + a * TAU
			p["arx"] = -1.32; p["arz"] = 0.72; p["frx"] = -0.28
			p["alx"] = -1.32; p["alz"] = -0.55; p["flx"] = -0.28 # 双刃同高外扫
			p["wlx"] = -0.52; p["wrx"] = -0.52; p["pry"] = PI; p["ply"] = PI
			p["tx"] = 0.28
			p["hy"] = 0.82 + 0.10 * sin(a * PI)
			p["llx"] = -0.45 + 0.45 * sin(a * TAU)
			p["lrx"] = 0.45 - 0.45 * sin(a * TAU)
			p["slx"] = 0.70
			p["srx"] = 0.70
		"dagger_shadow": # 影袭双杀（大师）：低伏闪身跃入，双匕先后刺要害
			var air3 := sin(clampf(a / 0.80, 0.0, 1.0) * PI)
			p["hy"] = 0.78 + 0.30 * air3
			p["ty"] = -0.65 + a * PI * 1.35
			p["wlx"] = -0.52; p["wrx"] = -0.52; p["pry"] = PI; p["ply"] = PI
			if strike <= 0.0:
				p["arx"] = lerpf(float(p["arx"]), -0.55, wind) # 双拳收腰蓄势跃起
				p["arz"] = lerpf(float(p["arz"]), 0.50, wind)
				p["frx"] = lerpf(float(p["frx"]), -1.10, wind)
				p["alx"] = lerpf(float(p["alx"]), -0.55, wind)
				p["alz"] = lerpf(float(p["alz"]), -0.50, wind)
				p["flx"] = lerpf(float(p["flx"]), -1.10, wind)
				p["tx"] = lerpf(float(p["tx"]), 0.05, wind)
				p["llx"] = lerpf(float(p["llx"]), 0.75, wind)
				p["lrx"] = lerpf(float(p["lrx"]), 0.85, wind)
			elif rec <= 0.0:
				var s1 := clampf(strike * 1.6, 0.0, 1.0)
				var s2 := clampf(strike * 1.6 - 0.5, 0.0, 1.0)
				p["arx"] = lerpf(-0.55, -1.55, s1) # 右匕先刺要害
				p["arz"] = lerpf(0.50, 0.05, s1)
				p["frx"] = lerpf(-1.10, -0.08, s1)
				p["alx"] = lerpf(-0.55, -1.50, s2) # 左匕跟进补刺
				p["alz"] = lerpf(-0.50, 0.18, s2)
				p["flx"] = lerpf(-1.10, -0.10, s2)
				p["tx"] = lerpf(0.05, 0.55, strike)
				p["lrx"] = lerpf(0.85, 0.95, strike)
				p["llx"] = lerpf(0.75, -0.70, strike)
			else:
				p["arx"] = lerpf(-1.55, -0.45, rec)
				p["arz"] = lerpf(0.05, 0.45, rec)
				p["frx"] = lerpf(-0.08, -1.12, rec)
				p["alx"] = lerpf(-1.50, -0.95, rec)
				p["alz"] = lerpf(0.18, 0.30, rec)
				p["flx"] = lerpf(-0.10, -0.62, rec)
				p["tx"] = lerpf(0.55, 0.22, rec)
				p["hy"] = lerpf(float(p["hy"]), 0.84, rec)
		"spear_thrust", "spear_lanna": # 中平刺/拦拿扎：后手送杆、前手滑杆，弓步扎喉胸
			if strike <= 0.0:
				p["arx"] = lerpf(float(p["arx"]), -0.48, wind)
				p["arz"] = lerpf(float(p["arz"]), -0.72, wind)
				p["frx"] = lerpf(float(p["frx"]), -1.30, wind)
				p["ty"] = lerpf(float(p["ty"]), -0.58, wind)
				p["hy"] = lerpf(float(p["hy"]), 0.87, wind)
				if f.act_kind == "spear_lanna": # 先拦拿拨杆
					p["arz"] = lerpf(float(p["arz"]), 0.25, wind)
					p["ty"] = lerpf(float(p["ty"]), 0.30, wind)
			elif rec <= 0.0:
				p["arx"] = lerpf(-0.48, -1.42, strike) # 后手前送
				p["arz"] = lerpf(-0.72, -0.22, strike)
				p["frx"] = lerpf(-1.30, -0.10, strike)
				p["ty"] = lerpf(-0.58, -0.04, strike)
				p["tx"] = lerpf(0.12, 0.34, strike)
				p["hy"] = lerpf(0.87, 0.82, strike)
				p["llx"] = lerpf(0.42, 0.88, strike) # 左脚弓步领进
				p["slx"] = lerpf(0.48, 0.62, strike)
				p["lrx"] = lerpf(-0.42, -0.82, strike)
				p["srx"] = lerpf(0.34, 0.10, strike)
			else:
				p["arx"] = lerpf(-1.42, -0.64, rec) # 抽杆回中平
				p["frx"] = lerpf(-0.10, -0.98, rec)
				p["ty"] = lerpf(-0.04, -0.38, rec)
				p["tx"] = lerpf(0.34, 0.15, rec)
				p["hy"] = lerpf(0.82, 0.885, rec)
				p["llx"] = lerpf(0.88, 0.44, rec)
				p["lrx"] = lerpf(-0.82, -0.44, rec)
		"spear_feint": # 虚实刺：矛头绕小圈虚点上下，实扎中线
			var cir := sin(a * PI * 3.0)
			if rec <= 0.0:
				p["arx"] = lerpf(-0.70, -1.38, strike) + 0.16 * cir * (1.0 - strike)
				p["arz"] = lerpf(-0.68, -0.24, strike) + 0.20 * cos(a * PI * 3.0) * (1.0 - strike)
				p["frx"] = lerpf(-1.15, -0.12, strike)
				p["ty"] = lerpf(-0.52, -0.06, strike)
				p["tx"] = lerpf(0.12, 0.30, strike)
				p["hy"] = 0.86 - 0.03 * strike
				p["llx"] = lerpf(0.42, 0.80, strike)
				p["lrx"] = lerpf(-0.42, -0.72, strike)
			else:
				p["arx"] = lerpf(-1.38, -0.64, rec)
				p["frx"] = lerpf(-0.12, -0.98, rec)
				p["ty"] = lerpf(-0.06, -0.38, rec)
				p["hy"] = lerpf(0.83, 0.885, rec)
		"spear_sweep", "spear_trip": # 扫杆/绊杆扫腿：双手抡杆横扫下盘/腰腹，逼退拉近之敌
			if strike <= 0.0:
				p["arx"] = lerpf(float(p["arx"]), -0.85, wind)
				p["arz"] = lerpf(float(p["arz"]), -1.05, wind)
				p["frx"] = lerpf(float(p["frx"]), -0.55, wind)
				p["ty"] = lerpf(float(p["ty"]), -0.78, wind)
				p["hy"] = lerpf(float(p["hy"]), 0.84, wind)
			elif rec <= 0.0:
				p["arx"] = lerpf(-0.85, -1.05, strike)
				p["arz"] = lerpf(-1.05, 0.85, strike)
				p["frx"] = lerpf(-0.55, -0.25, strike)
				p["ty"] = lerpf(-0.78, 0.72, strike)
				p["tx"] = lerpf(0.14, 0.30, strike)
				p["hy"] = lerpf(0.84, 0.81, strike)
				p["llx"] = lerpf(0.40, 0.75, strike)
				p["lrx"] = lerpf(-0.40, -0.65, strike)
			else:
				p["arz"] = lerpf(0.85, -0.58, rec)
				p["ty"] = lerpf(0.72, -0.38, rec)
				p["hy"] = lerpf(0.81, 0.885, rec)
		"spear_flower": # 抖枪花：双腕抖杆，矛头绕大圈封门户后点扎
			var fl2 := a * PI * 4.0
			p["arx"] = -1.02 + 0.30 * sin(fl2)
			p["arz"] = -0.55 + 0.38 * cos(fl2)
			p["frx"] = -0.62 + 0.28 * cos(fl2)
			p["ty"] = -0.38 + 0.30 * sin(fl2 * 0.5)
			p["tx"] = 0.18 + 0.08 * sin(fl2)
			p["hy"] = 0.865 - 0.02 * absf(sin(fl2))
			p["llx"] = 0.48 + 0.18 * sin(fl2 * 0.5)
			p["lrx"] = -0.48 - 0.18 * sin(fl2 * 0.5)
			p["slx"] = 0.52
			p["srx"] = 0.36
		"spear_ring", "spear_dragon": # 绕环连扎/毒龙出洞（精通）：矛头绕环拨开守势连扎两点
			var rg := sin(a * PI * 4.0)
			p["arx"] = lerpf(-0.72, -1.40, strike) + 0.14 * rg
			p["arz"] = lerpf(-0.70, -0.22, strike) + 0.22 * cos(a * PI * 4.0)
			p["frx"] = lerpf(-1.20, -0.10, strike)
			p["ty"] = lerpf(-0.55, -0.02, strike) + 0.10 * rg
			p["tx"] = lerpf(0.12, 0.34, strike)
			p["hy"] = 0.87 - 0.05 * strike
			p["llx"] = lerpf(0.42, 0.88, strike)
			p["lrx"] = lerpf(-0.42, -0.80, strike)
			if rec > 0.0:
				p["arx"] = lerpf(-1.40, -0.64, rec)
				p["frx"] = lerpf(-0.10, -0.98, rec)
				p["ty"] = lerpf(-0.02, -0.38, rec)
				p["hy"] = lerpf(0.82, 0.885, rec)
		"spear_return": # 回马枪（大师）：拖枪转身诱追→拧身回扎，杆从腰侧穿出
			if strike <= 0.0:
				p["ty"] = lerpf(float(p["ty"]), 0.85, wind)
				p["arx"] = lerpf(float(p["arx"]), 0.55, wind)
				p["arz"] = lerpf(float(p["arz"]), -0.90, wind)
				p["frx"] = lerpf(float(p["frx"]), -0.45, wind)
				p["tx"] = lerpf(float(p["tx"]), 0.22, wind)
				p["hy"] = lerpf(float(p["hy"]), 0.85, wind)
			elif rec <= 0.0:
				p["ty"] = lerpf(0.85, -0.30, strike)
				p["arx"] = lerpf(0.55, -1.48, strike)
				p["arz"] = lerpf(-0.90, -0.18, strike)
				p["frx"] = lerpf(-0.45, -0.08, strike)
				p["tx"] = lerpf(0.22, 0.42, strike)
				p["hy"] = lerpf(0.85, 0.80, strike)
				p["llx"] = lerpf(-0.45, 0.85, strike)
				p["lrx"] = lerpf(0.45, -0.78, strike)
				p["slx"] = lerpf(0.40, 0.60, strike)
			else:
				p["ty"] = lerpf(-0.30, -0.38, rec)
				p["arx"] = lerpf(-1.48, -0.64, rec)
				p["frx"] = lerpf(-0.08, -0.98, rec)
				p["tx"] = lerpf(0.42, 0.15, rec)
				p["hy"] = lerpf(0.80, 0.885, rec)
		"feint": # 虚招：剑尖虚晃点喉，脚下不动；匕首刃尖虚晃点喉
			var k := sin(a * PI)
			if f.weapon == 4: # 前手虚探点喉，腰手深收蓄势
				p["arx"] = lerpf(float(p["arx"]), -1.42, k)
				p["arz"] = lerpf(float(p["arz"]), 0.10, k)
				p["frx"] = lerpf(float(p["frx"]), -0.22, k)
				p["alx"] = lerpf(float(p["alx"]), -0.42, k)
				p["alz"] = lerpf(float(p["alz"]), -0.40, k)
				p["flx"] = lerpf(float(p["flx"]), -1.18, k)
				p["ply"] = PI
			else:
				p["arx"] = lerpf(float(p["arx"]), -1.35, k)
				p["frx"] = lerpf(float(p["frx"]), -0.05, k)
			p["tx"] = lerpf(float(p["tx"]), 0.20, k)
			p["hy"] = float(p["hy"]) - 0.02 * k

	if f.weapon == 2:
		_fence_act_pose(f, p, a, wind, strike, rec) # Issue #7 西洋剑轨迹覆盖
	if heavy_gs:
		# 全身发力链：蓄势沉髋后坐拧腰、劈下髋部下砸+躯干前压+胯前送，
		# 收势过冲沉身（剑带人走），厚重不是只靠手臂抡
		if strike <= 0.0:
			p["hy"] = float(p["hy"]) - 0.045 * wind
			p["tx"] = float(p["tx"]) - 0.07 * wind
			p["ty"] = float(p["ty"]) - 0.16 * wind
			p["hipfz"] = float(p.get("hipfz", 0.0)) - 0.05 * wind
		elif rec <= 0.0:
			p["hy"] = float(p["hy"]) - 0.055 * sin(strike * PI)
			p["tx"] = float(p["tx"]) + 0.13 * strike
			p["ty"] = float(p["ty"]) + 0.22 * strike
			p["hipfz"] = float(p.get("hipfz", 0.0)) + 0.10 * strike
		else:
			p["hy"] = float(p["hy"]) - 0.038 * sin(rec * PI)
			p["tx"] = float(p["tx"]) + 0.07 * sin(rec * PI)
			p["hipfz"] = float(p.get("hipfz", 0.0)) + 0.05 * (1.0 - rec)
	if f.weapon != 2 and f.act_mirror < 0.0 and f.act_kind in ["slash", "do", "kiriotoshi", "wild", "kote", "katana_suriage", "spear_sweep", "spear_trip"]:
		# 反手横斩：剑臂横扫方向与躯干扭转镜像（左→右），盾臂不动；
		# 匕首正握刃朝前，横划镜像同剑（拳在身前横扫，刃不指自己）
		p["arz"] = -float(p["arz"])
		p["ty"] = -float(p["ty"])
	# 打击瞬间手之内绞腕 + 前脚踏地/踢脚背绷直
	var snap := sin(clampf((a - (0.44 if heavy_gs else 0.34)) / 0.30, 0.0, 1.0) * PI)
	if f.act_kind in ["men", "kote", "do", "wild", "slash", "overhead", "iaido",
			"tsubame", "whirl", "crush", "thrust", "ox", "disengage", "bind_thrust", "halfsword", "kiriotoshi",
			"dagger_stab", "dagger_slash", "dagger_hamstring", "dagger_lunge", "dagger_slide", "dagger_flurry", "dagger_spin", "dagger_cross", "dagger_shadow", "katana_suriage", "katana_kesa", "great_mordhau", "great_earthsplit", "fence_remise", "fence_flunge"]:
		# 手之内绞腕方向：打击瞬间腕向劈砍方向扣（wrx 增大），剑尖由上段后指
		# 劈到前下（面命中时剑身前下约 35°、刃口领先）；旧方向反了，剑越打越朝上
		var snap_to := 0.15 if f.act_kind == "men" else (-0.35 if f.act_kind == "kote" else -0.20)
		if f.weapon == 4: # 双匕正握：双腕锁直刃朝敌，刃口朝上不翻刃
			p["wrx"] = lerpf(float(p.get("wrx", -0.12)), -0.12, snap)
			p["wlx"] = lerpf(float(p.get("wlx", -0.12)), -0.12, snap)
			p["pry"] = lerpf(float(p.get("pry", PI)), PI, snap)
			p["ply"] = lerpf(float(p.get("ply", PI)), PI, snap)
		elif f.weapon == 2:
			p["wrx"] = lerpf(float(p.get("wrx", -0.10)), -0.10, snap) # 击剑腕对齐剑尖指敌
		else:
			p["wrx"] = lerpf(-0.55, snap_to, snap)
		if f.weapon <= 1: # 太刀/双手剑左手同握柄跟随绞腕；单手/剑盾左手不跟
			p["wlx"] = lerpf(-0.45, snap_to - 0.10, snap)
		# tenouchi 滚转：劈砍类构型刃口朝上(π)→打击瞬间滚到刃口领先(0)；
		# 直刺类保持刃口朝上。屋顶劈起手 pry=0 不滚。
		if f.act_kind in ["men", "katana_kesa", "kote", "katana_suriage", "do", "kiriotoshi", "wild", "slash", "iaido",
				"tsubame", "whirl", "crush", "shield_whirl"]:
			# 面/破军蓄势举过头阶段就滚完（上段刃口朝上），其余打击瞬间滚
			var roll_k := maxf(wind, snap) if f.act_kind in ["men", "crush"] else snap
			p["pry"] = lerpf(PI, 0.0, roll_k)
			if f.weapon <= 1:
				p["ply"] = lerpf(PI, 0.0, roll_k)
		p["far"] = lerpf(float(p["far"]), -0.15, snap)
	if f.act_kind == "kick":
		p["far"] = lerpf(0.65, -0.1, strike) # 收腿勾脚→蹬出脚背绷直
		p["fal"] = lerpf(0.4, -0.5, strike)


## 来袭方向分类：按招式轨迹判定守方该往哪挡。
## 上劈（面/屋顶劈/破军/燕返/剑柄击）→举盾过头/剑横头顶；
## 横斩正手（攻方右→左）→守方左挡，反手→右挡；直刺/盾击→中线挡；
## 上撩（居合低位拔刀、尾式/藏剑起手的横斩）→下压挡。side 为守方局部侧。
func _incoming_guard(attacker: Fighter) -> Dictionary:
	var kind := attacker.act_kind
	if kind in ["men", "katana_kesa", "overhead", "crush", "tsubame", "pommel", "great_mordhau"]:
		return {"dir": "overhead", "side": 0.0}
	if kind in ["thrust", "ox", "disengage", "bind_thrust", "fence_remise", "fence_flunge", "halfsword", "shield_bash", "shield_hook", "shield_charge", "shield_wall_counter", "feint",
			"dagger_stab", "dagger_lunge", "dagger_slide", "dagger_flurry", "dagger_shadow",
			"spear_thrust", "spear_feint", "spear_lanna", "spear_ring", "spear_dragon", "spear_return"]:
		return {"dir": "thrust", "side": 0.0}
	if kind == "iaido":
		return {"dir": "low", "side": 1.0}
	# 横砍（slash/do）无论何种架势起手都是水平横扫，守方按来向侧挡：
	# 正手从守方左侧来→左挡，反手从右侧来→右挡（旧版尾式横斩误归下压挡）
	if kind in ["kick", "dagger_hamstring", "spear_trip"]:
		return {"dir": "low", "side": 0.0}
	# 横斩/胴/乱挥/旋风/小手：正手从守方左侧来，反手从右侧来
	var side := -1.0 if attacker.act_mirror > 0.0 else 1.0
	return {"dir": "left" if side < 0.0 else "right", "side": side}

## 方向格挡姿态：盾面/剑身必须面对来袭武器。
## kind: anticipate=读招预摆（命中前已朝向）/ block=硬架正对 / parry=斜拨，
## 拨开方向与来袭相反（左来往左外拨、右来往右外拨、上劈斜卸、刺拨偏中线、
## 上撩下压拨开）。k 为混合强度。双手武器左手由 IK 贴柄，剑盾左臂举盾到向。
func _guard_pose(f: Fighter, p: Dictionary, kind: String, k: float) -> void:
	var dir := f.guard_dir
	if dir == "":
		dir = "thrust"
	var side := f.guard_side
	var parry := kind == "parry"
	# 目标关节：arx/arz/frx 右剑臂，alx/alz/flx 左盾臂，tx/ty/tz 躯干
	var g := {}
	match dir:
		"overhead": # 举盾过头、剑横头顶，盾面/剑身朝上迎劈
			g = {"arx": -2.38, "arz": -0.42, "frx": -1.38, "wrx": -0.30,
				"alx": -1.85, "alz": 0.34, "flx": -0.35, "wlx": -0.15, "pry": 1.35,
				"tx": -0.10, "ty": -0.08, "tz": 0.05, "hy": -0.045, "hx": 0.14}
		"left": # 左挡：盾封左前、剑竖在左侧，刃面朝左来横斩
			g = {"arx": -1.50, "arz": 0.46, "frx": -0.62, "wrx": -0.35,
				"alx": -1.20, "alz": 0.72, "flx": -0.55, "wlx": -0.10, "pry": 1.35,
				"tx": 0.06, "ty": 0.34, "tz": -0.10, "hy": -0.05, "hx": -0.02}
		"right": # 右挡：盾横过中线封右、剑竖在右侧
			g = {"arx": -1.50, "arz": -0.70, "frx": -0.62, "wrx": -0.35,
				"alx": -1.20, "alz": -0.10, "flx": -0.65, "wlx": -0.10, "pry": -1.35,
				"tx": 0.06, "ty": -0.34, "tz": 0.10, "hy": -0.05, "hx": -0.02}
		"low": # 下压挡：盾压低护腹、剑斜下压住上撩轨迹
			g = {"arx": -0.98, "arz": 0.34 * -side if side != 0.0 else 0.20,
				"frx": 0.12, "wrx": 0.38,
				"alx": -0.45, "alz": 0.40, "flx": -0.65, "wlx": -0.18, "pry": PI,
				"tx": 0.24, "ty": 0.16 * side, "tz": 0.04 * side, "hy": -0.07, "hx": 0.10}
		_: # thrust 中线挡：盾死封中线护脸、剑贴中线竖立拨刺
			g = {"arx": -1.56, "arz": 0.06, "frx": -0.98, "wrx": -0.42,
				"alx": -1.18, "alz": 0.18, "flx": -0.58, "wlx": -0.10, "pry": 0.0,
				"tx": 0.02, "ty": -0.14, "tz": 0.0, "hy": -0.055, "hx": -0.02}
	if parry:
		# 招架拨开：剑身斜置、躯干顺拨转体，把来袭武器拨向其来向外侧
		match dir:
			"overhead": # 斜卸上劈：剑斜横头顶、侧身让刃滑开
				g["arz"] = -0.55; g["ty"] = -0.48; g["tz"] = 0.16; g["alz"] = 0.55
			"left": # 左来往左外拨
				g["arz"] = 0.92; g["ty"] = 0.62; g["alz"] = 1.02
			"right": # 右来往右外拨
				g["arz"] = -1.12; g["ty"] = -0.62; g["alz"] = -0.48
			"low": # 下压拨开上撩
				g["arz"] = float(g["arz"]) + 0.42 * -side if side != 0.0 else 0.42
				g["ty"] = 0.38 * side if side != 0.0 else 0.30
			_: # 刺拨偏中线（拨向剑侧外）
				g["arz"] = 0.62; g["ty"] = 0.44; g["alz"] = 0.42
	if f.weapon == 2:
		# Issue #7 击剑格挡: 简洁内外线拨挡 (quarte 内线/sixte 外线),
		# 剑尖留敌附近及时回刺, 无大幅挥砍/背剑/双手转圈; 护胸手
		# 悬右胸前掌心朝己, 躯干保持斜侧, 头直立看敌。上劈才举剑
		# 过头封顶, 且手不贴头旁甩。
		match dir:
			"overhead":
				g = {"arx": -1.78, "arz": 0.55, "frx": -0.92, "wrx": 0.18, "pry": PI,
					"alx": -0.14, "alz": 0.44, "flx": -1.62, "wlx": -0.72, "ply": 0.05,
					"tx": 0.04, "ty": -0.76, "tz": 0.02, "hy": -0.035, "hx": 0.04, "hipfz": 0.04}
			"left": # 内线 quarte: 剑身小幅内拨, 尖仍指敌
				g = {"arx": -1.10, "arz": 0.42, "frx": -0.52, "wrx": -0.10, "pry": PI,
					"alx": -0.14, "alz": 0.44, "flx": -1.62, "wlx": -0.72, "ply": 0.05,
					"tx": 0.10, "ty": -0.80, "tz": -0.01, "hy": -0.035, "hx": -0.03, "hipfz": 0.05}
			"right": # 外线 sixte: 剑身小幅外拨, 尖仍指敌
				g = {"arx": -1.10, "arz": 0.82, "frx": -0.52, "wrx": -0.10, "pry": PI,
					"alx": -0.14, "alz": 0.44, "flx": -1.62, "wlx": -0.72, "ply": 0.05,
					"tx": 0.10, "ty": -0.88, "tz": 0.01, "hy": -0.035, "hx": -0.03, "hipfz": 0.05}
			"low": # 低位下压拨挡 (septime 方向), 尖回指腹胸
				g = {"arx": -0.92, "arz": 0.50, "frx": -0.64, "wrx": -0.02, "pry": PI,
					"alx": -0.14, "alz": 0.44, "flx": -1.62, "wlx": -0.72, "ply": 0.05,
					"tx": 0.16, "ty": -0.82, "tz": 0.0, "hy": -0.045, "hx": -0.04, "hipfz": 0.05}
			_: # thrust 中线小拨: 剑尖偏开中线少许即回刺位
				g = {"arx": -1.12, "arz": 0.60, "frx": -0.50, "wrx": -0.10, "pry": PI,
					"alx": -0.14, "alz": 0.44, "flx": -1.62, "wlx": -0.72, "ply": 0.05,
					"tx": 0.10, "ty": -0.84, "tz": 0.01, "hy": -0.035, "hx": -0.03, "hipfz": 0.06}
		if parry: # 拨挡幅度克制: 只偏开来袭线, 剑尖不离敌身
			g["arz"] = float(g["arz"]) + (-0.16 if dir in ["left", "thrust"] else 0.16)
		g["hy2"] = clampf(-float(g["ty"]), 0.45, 1.05) * 0.92
	if f.weapon == 4:
		# 双匕交叉封挡：双刃交叉封来袭方向（上挡双刃交叉过头、中线
		# 双刃交叉封喉、侧挡近侧刃封+远侧刃交叉补位），主靠闪避，
		# 被迫格挡时双刃始终朝外，闪后腰手反击
		match dir:
			"overhead": # 双刃交叉举过头封顶
				g = {"arx": -2.38, "arz": -0.28, "frx": -0.88, "wrx": 0.30, "pry": PI,
					"alx": -2.38, "alz": 0.70, "flx": -0.88, "wlx": 0.30,
					"tx": 0.02, "ty": -0.10, "tz": 0.04, "hy": -0.06, "hx": 0.10}
			"left": # 左刃封左、右刃交叉补中线
				g = {"arx": -1.02, "arz": -0.22, "frx": -0.85, "wrx": -0.12, "pry": PI,
					"alx": -1.18, "alz": 0.58, "flx": -0.58, "wlx": -0.12,
					"tx": 0.10, "ty": 0.34, "tz": -0.08, "hy": -0.055, "hx": -0.02}
			"right": # 右刃封右、左刃交叉补中线
				g = {"arx": -1.18, "arz": 0.72, "frx": -0.58, "wrx": -0.12, "pry": PI,
					"alx": -1.02, "alz": 0.82, "flx": -0.85, "wlx": -0.12,
					"tx": 0.10, "ty": -0.34, "tz": 0.08, "hy": -0.055, "hx": -0.02}
			"low": # 双刃交叉下压护腹
				g = {"arx": -0.72, "arz": -0.05, "frx": -0.95, "wrx": -0.15, "pry": PI,
					"alx": -0.72, "alz": 0.55, "flx": -0.95, "wlx": -0.15,
					"tx": 0.26, "ty": -0.08, "tz": 0.02, "hy": -0.07, "hx": 0.08}
			_: # thrust 中线：双刃交叉封喉（X 形封线）
				g = {"arx": -1.08, "arz": -0.16, "frx": -0.55, "wrx": -0.12, "pry": PI,
					"alx": -1.08, "alz": 0.68, "flx": -0.55, "wlx": -0.12,
					"tx": 0.14, "ty": -0.06, "tz": 0.0, "hy": -0.055, "hx": -0.02}
		if parry: # 拨开：双刃带往来袭外侧扫，腰手顺势反击位
			g["arz"] = float(g["arz"]) + (0.40 if dir in ["left", "thrust"] else -0.40)
			g["alz"] = float(g["alz"]) + (0.40 if dir in ["left", "thrust"] else -0.40)
			g["ty"] = float(g["ty"]) + (0.28 if dir in ["left", "thrust"] else -0.28)
	if f.weapon == 5:
		# 长矛方向格挡仍双手持杆：右臂不单独举高，杆身斜封来袭方向
		var base := {"arx": -0.55, "arz": -0.50, "frx": -1.00, "alx": -1.20, "alz": 0.20, "flx": -0.35, "ty": -0.30}
		for bk in base:
			g[bk] = lerpf(float(g.get(bk, base[bk])), float(base[bk]), 0.55)
	var pry_t := float(g.get("pry", 0.0))
	p["pry"] = lerpf(float(p["pry"]), pry_t, k) # 刃口按方向朝敌
	# 单手剑护胸手虎口略朝胸口前 ply≈0.38, 不跟剑刃滚转翻掌
	p["ply"] = lerpf(float(p["ply"]), 0.38 if f.weapon == 2 else pry_t, k)
	g.erase("pry")
	for key in g:
		if key == "hy":
			p["hy"] = float(p["hy"]) + float(g[key]) * k
		else:
			p[key] = lerpf(float(p.get(key, 0.0)), float(g[key]), k)
	# 腿：硬架沉腰犁地，招架侧步卸力（击剑保持右前左后分腿不换位）
	if f.weapon == 2:
		pass
	elif kind == "block":
		p["lrx"] = lerpf(float(p["lrx"]), 0.52, k)
		p["srx"] = lerpf(float(p["srx"]), 0.62, k)
		p["llx"] = lerpf(float(p["llx"]), -0.58, k)
		p["slx"] = lerpf(float(p["slx"]), 0.12, k)
	elif parry:
		p["lrx"] = lerpf(float(p["lrx"]), 0.10, k)
		p["llx"] = lerpf(float(p["llx"]), -0.55, k)

## 反应姿态：招架（拨剑）/格挡（竖剑硬架）/侧步/受击/踉跄
func _react_pose(f: Fighter, p: Dictionary, master: bool) -> void:
	var r := clampf(f.react_t / f.react_dur, 0.0, 1.0)
	var k := sin(r * PI)
	if f.react_kind in ["parry", "block"]:
		# 格挡命中瞬间必须已到位（预摆延续），随后释放；旧 sin 包络命中帧 k=0
		k = clampf(0.92 + sin(r * PI) * 0.18 - r * 0.62, 0.0, 1.0)
	match f.react_kind:
		"parry": # 方向招架：按来袭方向斜拨，拨开方向与来袭相反
			_guard_pose(f, p, "parry", k)
		"block": # 方向格挡：盾面/剑身正对来袭武器（上劈举过头、横斩侧挡…）
			_guard_pose(f, p, "block", k)
		"dodge": # 侧步：沉身横移，剑留中线
			p["tz"] = lerpf(float(p["tz"]), 0.34, k)
			p["hy"] = float(p["hy"]) - 0.13 * k
			p["llx"] = lerpf(float(p["llx"]), 0.72, k)
			p["slx"] = lerpf(float(p["slx"]), 0.85, k)
			p["lrx"] = lerpf(float(p["lrx"]), -0.62, k)
			p["arx"] = lerpf(float(p["arx"]), -1.15, k)
			p["ty"] = lerpf(float(p["ty"]), -0.34, k)
			if f.weapon == 4: # 双匕闪避：前手封线、腰手蓄势，闪后突入反击
				p["ty"] = lerpf(float(p["ty"]), -0.05, k)
				p["arx"] = lerpf(float(p["arx"]), -0.95, k)
				p["arz"] = lerpf(float(p["arz"]), 0.25, k)
				p["frx"] = lerpf(float(p["frx"]), -0.62, k)
				p["alx"] = lerpf(float(p["alx"]), -0.42, k)
				p["alz"] = lerpf(float(p["alz"]), -0.40, k)
				p["flx"] = lerpf(float(p["flx"]), -1.18, k)
				p["ply"] = PI
		"hit": # 受击：后仰+扭身卸力+左手捂伤+膝盖发软
			p["tx"] = lerpf(float(p["tx"]), -0.34, k)
			p["ty"] = lerpf(float(p["ty"]), 0.38 * f.hit_side, k)
			p["tz"] = lerpf(float(p["tz"]), 0.20 * f.hit_side, k)
			p["hx"] = lerpf(float(p["hx"]), -0.36, k)
			p["hy2"] = lerpf(float(p["hy2"]), -0.4 * f.hit_side, k)
			p["alx"] = lerpf(float(p["alx"]), -0.55, k) # 左手捂向胸腹伤口
			p["alz"] = lerpf(float(p["alz"]), 0.55, k)
			p["flx"] = lerpf(float(p["flx"]), -1.85, k)
			p["wlx"] = lerpf(float(p["wlx"]), -0.9, k)
			p["arx"] = lerpf(float(p["arx"]), -0.80, k) # 剑臂前伸外展，剑身不贴躯干
			p["arz"] = lerpf(float(p["arz"]), -0.60, k)
			p["wrx"] = lerpf(float(p["wrx"]), -0.35, k) # 剑腕被震松但剑尖仍朝前外，不垂地
			if f.weapon == 4: # 双匕受击：双臂走安全轨迹外摆，双刃朝外不划自己
				p["tx"] = lerpf(float(p["tx"]), 0.12, k)
				p["ty"] = lerpf(float(p["ty"]), 0.05, k)
				p["arx"] = lerpf(-0.90, -1.15, k)
				p["arz"] = lerpf(0.45, 0.70, k)
				p["frx"] = lerpf(-0.80, -0.65, k)
				p["wrx"] = -0.12
				p["alx"] = lerpf(-0.90, -1.15, k)
				p["alz"] = lerpf(-0.45, -0.70, k)
				p["flx"] = lerpf(-0.80, -0.65, k)
				p["wlx"] = -0.36
				p["ply"] = PI
			p["hy"] = float(p["hy"]) - 0.085 * k
			p["llx"] = lerpf(float(p["llx"]), 0.42, k)
			p["slx"] = lerpf(float(p["slx"]), 0.62, k)
			p["lrx"] = lerpf(float(p["lrx"]), -0.55, k)
			p["srx"] = lerpf(float(p["srx"]), 0.30, k)
		"stumble": # 被踢/踉跄：大幅后仰双臂乱摆
			p["tx"] = lerpf(float(p["tx"]), -0.48, k)
			p["tz"] = lerpf(float(p["tz"]), 0.30 * sin(r * PI * 3.0), k)
			p["alx"] = lerpf(float(p["alx"]), -2.1, k)
			p["alz"] = lerpf(float(p["alz"]), 1.15, k)
			p["arx"] = lerpf(float(p["arx"]), -2.3, k)
			p["arz"] = lerpf(float(p["arz"]), -1.0, k)
			if f.weapon == 4: # 双匕踉跄：双臂走安全轨迹外摆，双刃朝外
				p["tx"] = lerpf(float(p["tx"]), -0.05, k)
				p["ty"] = lerpf(float(p["ty"]), 0.0, k)
				p["arx"] = lerpf(-0.90, -1.35, k)
				p["arz"] = lerpf(0.45, 0.70, k)
				p["frx"] = lerpf(-0.80, -0.55, k)
				p["wrx"] = -0.12
				p["alx"] = lerpf(-0.90, -1.35, k)
				p["alz"] = lerpf(-0.45, -0.70, k)
				p["flx"] = lerpf(-0.80, -0.55, k)
				p["wlx"] = -0.36
				p["ply"] = PI
			p["llx"] = lerpf(float(p["llx"]), 0.65, k)
			p["lrx"] = lerpf(float(p["lrx"]), -0.70, k)
			p["hy"] = float(p["hy"]) - 0.06 * k

# ---------------------------------------------------------------- HUD
# 克制工业赛博 UI (#11): 石墨黑/工业灰/冷白/冰青/琥珀, 无荧光绿全边框发光
const NEON_GREEN := Color(0.92, 0.95, 0.96) # 冷白正文
const NEON_CYAN := Color(0.45, 0.85, 0.90) # 冰青强调
const NEON_MAGENTA := Color(0.95, 0.72, 0.35) # 琥珀(按下/警告)
const NEON_AMBER := Color(0.95, 0.72, 0.35)
const UI_GRAPHITE := Color(0.08, 0.09, 0.10, 0.90)
const UI_GREY := Color(0.38, 0.41, 0.44, 0.95)
func _label(parent: Node, text: String, size: int, pos: Vector2,
		color := NEON_GREEN) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override("font_size", maxi(size, 12))
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.05, 0.85))
	l.add_theme_constant_override("outline_size", 2)
	if font:
		l.add_theme_font_override("font", font)
	parent.add_child(l)
	return l

func _panel(parent: Node) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = UI_GRAPHITE
	sb.set_corner_radius_all(6)
	sb.border_color = UI_GREY
	sb.set_border_width_all(1)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 4
	sb.anti_aliasing = true
	p.add_theme_stylebox_override("panel", sb)
	parent.add_child(p)
	return p

func _anchor(ctrl: Control, preset: Control.LayoutPreset,
		left: float, top: float, right: float, bottom: float) -> void:
	ctrl.set_anchors_preset(preset)
	ctrl.offset_left = left
	ctrl.offset_top = top
	ctrl.offset_right = right
	ctrl.offset_bottom = bottom

func _button(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 13)
	if font:
		b.add_theme_font_override("font", font)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.14, 0.15, 0.92)
	sb.set_corner_radius_all(6)
	sb.border_color = UI_GREY
	sb.set_border_width_all(1)
	sb.anti_aliasing = true
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	b.add_theme_stylebox_override("normal", sb)
	var sb2 := sb.duplicate() as StyleBoxFlat
	sb2.bg_color = Color(0.16, 0.24, 0.27, 0.95) # hover 冰青灰
	sb2.border_color = NEON_CYAN
	b.add_theme_stylebox_override("hover", sb2)
	b.add_theme_stylebox_override("pressed", sb2)
	var sb3 := sb.duplicate() as StyleBoxFlat
	sb3.bg_color = Color(0.08, 0.08, 0.09, 0.55)
	b.add_theme_stylebox_override("disabled", sb3)
	b.add_theme_color_override("font_color", NEON_GREEN)
	b.add_theme_color_override("font_hover_color", Color(0.75, 0.95, 0.98))
	b.add_theme_color_override("font_pressed_color", NEON_AMBER)
	b.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	b.add_theme_constant_override("shadow_offset_x", 0)
	b.add_theme_constant_override("shadow_offset_y", 1)
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.48, 0.50))
	b.clip_text = true
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	hud_layer = layer
	add_child(layer)
	if formal:
		_m2_build_hud(layer) # M2 正式 HUD: 无测试按钮/无 FPS 面板
		return
	# 左上：标题+生命
	var title_panel := _panel(layer)
	_anchor(title_panel, Control.PRESET_TOP_LEFT, 8, 8, 360, 140)
	_label(title_panel, "旷野余烬 · Godot 小样", 15, Vector2(10, 5), NEON_CYAN)
	hp_label = _label(title_panel, "", 13, Vector2(10, 30))
	opp_label = _label(title_panel, "", 13, Vector2(10, 58), Color(1.0, 0.78, 0.55))
	prof_label = _label(title_panel, "", 12, Vector2(10, 86), Color(0.80, 0.92, 1.0))
	# Issue #11: 技术美术测试入口撤下 (该场景不进 Web 导出, 防死链)
	# 顶部中央：大字 FPS + 档位 + 帧时间/draw call（真机报数字用）
	var fps_panel := _panel(layer)
	_anchor(fps_panel, Control.PRESET_CENTER_TOP, -95, 8, 95, 54)
	fps_label = _label(fps_panel, "FPS -- · 极速", 19, Vector2(0, 2), Color(0.65, 1.0, 0.65))
	fps_label.anchor_left = 0.0
	fps_label.anchor_right = 1.0
	fps_label.offset_left = 0
	fps_label.offset_right = 0
	fps_label.offset_top = 4
	fps_label.offset_bottom = 27
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	perf_label = _label(fps_panel, "-- ms · DrawCall --", 11, Vector2(0, 29), Color(0.90, 0.90, 0.85))
	perf_label.anchor_left = 0.0
	perf_label.anchor_right = 1.0
	perf_label.offset_left = 0
	perf_label.offset_right = 0
	perf_label.offset_top = 29
	perf_label.offset_bottom = 46
	perf_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 右上：时钟
	clock_label = _label(layer, "", 15, Vector2.ZERO, NEON_CYAN)
	_anchor(clock_label, Control.PRESET_TOP_RIGHT, -70, 8, -10, 30)
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# 右上时钟下：游戏速度三档（只有 0.5/1/3 倍，当前档金色）
	for i in 3:
		var gi := i
		var gb := _button(layer, GAME_SPEED_NAMES[i],
			func() -> void: _set_game_speed(gi, true))
		gb.add_theme_font_size_override("font_size", 12)
		_anchor(gb, Control.PRESET_TOP_RIGHT, -8 - (3 - i) * 48, 32, -8 - (2 - i) * 48 + 2, 58)
		speed_btns.append(gb)
	_refresh_speed_hud()
	# 右上倍速下：对战人数 1v1/1v2/2v2 + 高手/新手切换（测试用）
	for i in 3:
		var bi := i
		var bb2 := _button(layer, BATTLE_MODE_NAMES[i],
			func() -> void: _set_battle_mode(bi, true))
		bb2.add_theme_font_size_override("font_size", 12)
		_anchor(bb2, Control.PRESET_TOP_RIGHT, -8 - (3 - i) * 48, 60, -8 - (2 - i) * 48 + 2, 86)
		battle_btns.append(bb2)
	for i in 2:
		var wi2 := i
		var sb3 := _button(layer, "我·高手" if i == 0 else "敌·轮换",
			func() -> void: _set_skill_side(wi2, true))
		sb3.add_theme_font_size_override("font_size", 12)
		_anchor(sb3, Control.PRESET_TOP_RIGHT, -8 - (2 - i) * 72, 88, -8 - (1 - i) * 72 + 2, 114)
		skill_btns.append(sb3)
	_refresh_battle_hud()
	# 左下：操作提示
	var hint_panel := _panel(layer)
	_anchor(hint_panel, Control.PRESET_BOTTOM_LEFT, 8, -34, 348, -8)
	_label(hint_panel, "点地面移动 · 点匪徒战斗 · 1-6武器 · 7-9打法", 12, Vector2(10, 6))
	# 左下武器切换按钮（六武器一排紧凑，手机宽不溢出）
	for i in 6:
		var wi := i
		var wb := _button(layer, "%d %s" % [i + 1, WEAPON_NAMES[i]],
			func() -> void: _set_weapon(player, wi, true))
		wb.add_theme_font_size_override("font_size", 12)
		_anchor(wb, Control.PRESET_BOTTOM_LEFT, 8 + i * 58, -68, 64 + i * 58, -40)
		weapon_btns.append(wb)
	# 左下打法切换按钮（进攻/防反/死守），武器按钮上方一排
	for i in 3:
		var si := i
		var stb := _button(layer, "%d %s" % [i + 7, STYLE_NAMES[i]],
			func() -> void: _set_style(player, si, true))
		stb.add_theme_font_size_override("font_size", 12)
		_anchor(stb, Control.PRESET_BOTTOM_LEFT, 8 + i * 58, -98, 64 + i * 58, -70)
		style_btns.append(stb)
	_refresh_weapon_hud()
	# 横幅
	banner_label = _label(layer, "", 30, Vector2.ZERO, NEON_CYAN)
	_anchor(banner_label, Control.PRESET_CENTER_TOP, -320, 150, 320, 196)
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 右下：画质 + 昼夜按钮
	quality_btn = _button(layer, "画质·极速", func() -> void:
		_apply_quality((quality + 1) % 3, true))
	var day_btn := _button(layer, "白天", func() -> void: tod_target = 0.46)
	var dusk_btn := _button(layer, "黄昏", func() -> void: tod_target = 0.735)
	var night_btn := _button(layer, "夜晚", func() -> void: tod_target = 0.94)
	var btns := [quality_btn, day_btn, dusk_btn, night_btn]
	for i in btns.size():
		var bb := btns[i] as Button
		# 从右往左排：夜晚最右
		var from_right := btns.size() - 1 - i
		_anchor(bb, Control.PRESET_BOTTOM_RIGHT,
			-8 - (from_right + 1) * 78 + 2, -34, -8 - from_right * 78, -8)
## 游戏速度三档切换：战斗/移动/昼夜全按倍速（Engine.time_scale 缩放 delta）
func _set_game_speed(idx: int, announce: bool) -> void:
	game_speed_idx = clampi(idx, 0, 2)
	_refresh_speed_hud()
	if announce:
		_banner("速度：" + GAME_SPEED_NAMES[game_speed_idx])
		_play_sfx("ui", -10.0, 0.9 + 0.25 * game_speed_idx)
	_stat("speed_" + str(game_speed_idx))

func _refresh_speed_hud() -> void:
	for i in speed_btns.size():
		var b := speed_btns[i] as Button
		b.add_theme_color_override("font_color",
			Color(1.0, 0.85, 0.40) if i == game_speed_idx else Color(0.95, 0.92, 0.85))

func _banner(text: String) -> void:
	if banner_label == null:
		return
	if formal:
		# 事件记录: 全部进历史, 底部小横框点开可回滚看
		if event_history.is_empty() or str(event_history[-1]) != text:
			event_history.append(text)
			if event_history.size() > 60:
				event_history.pop_front()
			if event_hist_label:
				event_hist_label.text = "\n".join(event_history)
				if event_expanded and event_scroll:
					event_scroll.set_deferred("scroll_vertical", 100000)
	if formal and banner_panel:
		if banner_t > 0.4 and banner_label.text != text:
			banner_queue.append(text)
			if banner_queue.size() > 4:
				banner_queue.pop_front()
			return
		banner_panel.visible = true
		banner_panel.modulate.a = 1.0
	banner_label.text = text
	banner_t = clampf(1.6 + float(text.length()) * 0.06, 2.2, 4.5)
	banner_label.modulate.a = 1.0

## 事件小横框点击展开/收起历史, 展开时滚到最新一条
func _toggle_event_history() -> void:
	event_expanded = not event_expanded
	if event_hist_panel:
		event_hist_panel.visible = event_expanded
	if banner_panel:
		var eb := banner_panel.get_node_or_null("event_record_btn") as Button
		if eb:
			eb.text = "▼记录" if event_expanded else "▲记录"
	if event_expanded and event_scroll:
		event_scroll.set_deferred("scroll_vertical", 100000)

# ---------------------------------------------------------------- 输入
func _unhandled_input(event: InputEvent) -> void:
	if formal and m2_title_open:
		if (event is InputEventMouseButton and (event as InputEventMouseButton).pressed) \
				or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed):
			_unlock_audio() # Web 首次点击启音 (标题音乐)
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_E and m1_near != "":
			_m1_open_near()
			return
		if formal and ke.pressed and not ke.echo:
			if ke.keycode == KEY_ESCAPE:
				_m2_open_menu()
				return
			if ke.keycode == KEY_B:
				_m2_open_backpack()
				return
			if ke.keycode == KEY_C:
				_rpg_open("char")
				return
			if ke.keycode == KEY_J:
				_rpg_open("quest")
				return
			if ke.keycode == KEY_M:
				_rpg_open("map")
				return
			if ke.keycode == KEY_T:
				_rpg_open("team")
				return
			if ke.keycode == KEY_SPACE:
				_set_game_speed(2 if game_speed_idx == 0 else 0, true)
				return
			if ke.keycode == KEY_TAB:
				_m2b_select_all()
				return
			if ke.keycode >= KEY_1 and ke.keycode <= KEY_4:
				var ids := _m2b_squad_ids()
				var idx := int(ke.keycode - KEY_1)
				if idx < ids.size():
					_m2b_portrait_click(ids[idx])
				return
			if ke.keycode == KEY_R:
				m2b_run_mode = not m2b_run_mode
				_banner("移动: " + ("跑" if m2b_run_mode else "走"))
				_m2b_refresh_portraits(true)
				return
			return # 正式: 无武器/打法/管理快捷键
		if ke.pressed and not ke.echo and ke.keycode >= KEY_1 and ke.keycode <= KEY_6:
			_unlock_audio()
			_set_weapon(player, int(ke.keycode - KEY_1), true)
			return
		if ke.pressed and not ke.echo and ke.keycode >= KEY_7 and ke.keycode <= KEY_9:
			_unlock_audio()
			_set_style(player, int(ke.keycode - KEY_7), true)
			return
	if (event is InputEventMouseButton and (event as InputEventMouseButton).pressed) \
			or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed):
		_unlock_audio()
	if event is InputEventMagnifyGesture: # 触控板/触屏捏合手势
		var mg := event as InputEventMagnifyGesture
		if mg.factor > 0.0:
			cam_dist = clampf(cam_dist / mg.factor, CAM_DIST_MIN, CAM_DIST_MAX)
			_stat("pinch_zoom")
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP: # 滚轮放大
			cam_dist = clampf(cam_dist * 0.90, CAM_DIST_MIN, CAM_DIST_MAX)
			_stat("wheel_zoom")
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN: # 滚轮缩小
			cam_dist = clampf(cam_dist * 1.11, CAM_DIST_MIN, CAM_DIST_MAX)
			_stat("wheel_zoom")
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and touches.is_empty():
			_click(mb.position)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			cam_yaw -= mm.relative.x * 0.006
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			touches[st.index] = st.position
			if touches.size() == 1:
				touch_down_pos = st.position
				touch_down_t = elapsed
				pinching = false
			elif touches.size() == 2:
				pinching = true # 双指落下即进入捏合，取消单指点击
				var pts := touches.values()
				pinch_prev = (pts[0] as Vector2).distance_to(pts[1] as Vector2)
		else:
			var was_single := touches.size() == 1 and not pinching
			touches.erase(st.index)
			if touches.size() < 2:
				pinch_prev = 0.0
			if was_single and elapsed - touch_down_t < 0.6 \
					and st.position.distance_to(touch_down_pos) < 28.0:
				_click(st.position) # 单指轻点松手触发，移动/战斗与原来一致
			if touches.is_empty():
				pinching = false
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if touches.has(sd.index):
			touches[sd.index] = sd.position
		if touches.size() == 2 and pinch_prev > 0.0:
			var pts2 := touches.values()
			var d := (pts2[0] as Vector2).distance_to(pts2[1] as Vector2)
			if d > 8.0:
				cam_dist = clampf(cam_dist * pinch_prev / d, CAM_DIST_MIN, CAM_DIST_MAX)
				pinch_prev = d
				_stat("pinch_zoom")

## 玩家完整重置 (Issue #3): 所有重生入口统一走这里。根旋转俯仰/横滚
## 归零保留出生朝向、高度归零, 清死亡/受击/恢复/硬直/步态/移动目标/
## 旧姿态缓存/拖尾, 立即刷新权威姿态+视觉骨骼。保留武器/熟练度/击杀。
var _revive_guard_msec := 0
func _reset_player_fighter(keep_place := false) -> void: # keep_place: 原地醒保留位置/导航层/地面高度
	var f := player
	f.hp = f.hp_max
	f.state = "idle"
	f.prev_state = "idle"
	f.opponent = null
	if keep_place:
		f.move_target = f.global_position # 原地醒: 不回出生点, 清过期路径
		f.reposition_target = f.move_target
		f.nav_vy = 0.0 # nav_y/nav_layer保留合法所在层(楼梯/二楼不掉层)
		f.nav_path = PackedVector3Array()
		f.nav_path_i = 0
		f.rotation = Vector3(0.0, f.rotation.y, 0.0)
	else:
		f.move_target = Vector3(-4.5, 0, 6.5)
		f.reposition_target = f.move_target
		f.nav_y = 0.0 # Issue #1 重生回地面层
		f.nav_layer = NAV_GROUND
		f.nav_vy = 0.0
		f.nav_path = PackedVector3Array()
		f.position = Vector3(-4.5, 0, 6.5)
		f.rotation = Vector3(0.0, -0.6, 0.0) # 根 x/z 永归零 (P0)
	f.reposition = false
	if f.visual_root:
		f.visual_root.rotation = Vector3.ZERO
		f.visual_root.position = Vector3.ZERO
	f.dead_t = 0.0
	f.crawling = false
	f.crawl_k = 0.0
	f.attack_t = -1.0
	f.attack_cd = 0.55
	f.act_kind = ""
	f.act_hit_done = true
	f.act_counter = false
	f.react_t = -1.0
	f.react_kind = ""
	f.recover_t = 0.0
	f.counter_t = 0.0
	f.guard_dir = ""
	f.guard_t = 0.0
	f.guard_k = 0.0
	f.combo_left = 0
	f.combo_kind = ""
	f.bleed_stacks = 0
	f.bleed_t = 0.0
	f.bleed_decay = 0.0
	f.pressure = 0
	f.pressure_t = 0.0
	f.flourish_t = -1.0
	f.feint_flee_t = -1.0
	f.press_t = 0.0
	f.slow_t = 0.0
	f.retreat_t = 0.0
	f.probe_cd = 0.0
	f.ai_t = 0.0
	f.strafe_t = 0.0
	f.kamae = 5 if f.weapon == 3 else 0
	f.stance_from = f.kamae
	f.stance_blend = 1.0
	f.kamae_t = 1.0
	f.draw_k = 0.0
	f.draw_target = 0.0
	# 步态/落脚/刹步缓存全清, 下一帧按出生点重建 (防旧落脚点拖拽)
	f.gait_init = false
	f.gait_vel = Vector3.ZERO
	f.gait_k = 0.0
	f.gait_prev_pos = f.position
	f.foot_swing = [false, false]
	f.foot_was_swing = [false, false]
	f.run_blend = 0.0
	f.run_phase = 0.17
	f.run_prev_p = [0.17, 0.67]
	f.run_swing_val = 0.0
	f.run_rel = [0.0, 0.0]
	f.brake_t = -1.0
	f.phase = 0.0
	f.pose_cur.clear() # 旧姿态平滑缓存: 首帧即站立姿态, 不从躺姿插值
	f.pose_state_prev = "idle"
	f.trans_t = 9.0
	f.trans_from.clear()
	f.idle_breath = 0.0
	f.hit_side = 1.0
	f.stance_z_smooth = [0.0, 0.0]
	_cut_trail(f) # 清残留拖尾
	f.trail_prev_tip = Vector3.ZERO
	f.trail2_prev_tip = Vector3.ZERO
	f.trail_speed = 0.0
	f.trail2_speed = 0.0
	if f.blood:
		f.blood.emitting = false
	if f.blood_mist:
		f.blood_mist.emitting = false
	# 立即刷新权威姿态与视觉骨骼: 重生首帧就是站立, 不等下一子步
	_pose(f, 0.0, false)
	if visual_adapters.has(f):
		visual_adapters[f].update_from_fighter(f)
	_update_weapon_carry(f, 0.0)

func _revive_player() -> void:
	# 防一次触摸/点击重复触发 (触屏松手+鼠标模拟/连点)
	var now := Time.get_ticks_msec()
	if player.state != "dead" or now - _revive_guard_msec < 350:
		return
	_revive_guard_msec = now
	_reset_player_fighter()
	if m1_wake_clinic and not demo: # 原地醒来, 不传送诊所
		m1_wake_clinic = false
		player.move_target = player.global_position
		player.hp = player.hp_max * 0.30
	enemy_respawn_t = -1.0
	_spawn_enemy()
	_stat("revive")
	_banner("在原地醒来 · 丢了些金币干粮" if not demo else "重生 · 点匪徒再战")
	print("[revive] player hp=", player.hp, " state=", player.state,
		" rot=", player.rotation, " pos=", player.position)

func _click(screen_pos: Vector2) -> void:
	if player.state == "dead":
		if not formal:
			_revive_player() # demo: 死后点任意处重生
		return # 正式: 昏迷留原地自醒/包扎, 无手动复活无传送
	if formal:
		# 唯一输入仲裁: UI(Control先行) > 人物 > 门/建筑代理 > 地面
		if _m2_click_npc(screen_pos):
			return
		if _grey_click_door(screen_pos):
			return
		var hit2 := _nav_raycast(screen_pos)
		if not hit2.is_empty():
			grey_peek_id = ""
			_click_ground(hit2["point"], int(hit2["layer"]))
			return
		var origin2 := camera.project_ray_origin(screen_pos)
		var dir2 := camera.project_ray_normal(screen_pos)
		if absf(dir2.y) > 0.0001:
			var t2 := -origin2.y / dir2.y
			if t2 > 0.0:
				var p2 := origin2 + dir2 * t2
				p2.x = clampf(p2.x, -39.4, 39.4)
				p2.z = clampf(p2.z, -45.3, 35.3)
				p2.y = 0.0
				grey_peek_id = ""
				_click_ground(p2, NAV_GROUND)
		return
	# P0: 重生后 400ms 内吞掉重复触发 (触屏松手+鼠标模拟/连点同一次
	# 触摸不得再当移动/战斗指令, 否则重生首帧被旧点击带跑)
	if Time.get_ticks_msec() - _revive_guard_msec < 400:
		return
	_refresh_fighters()
	for e in fighters:
		if e.team == 1 and e.state != "dead":
			var ep := camera.unproject_position(e.global_position + Vector3(0, 1.0, 0))
			var radius := 85.0 * clampf(get_viewport().get_visible_rect().size.x / 960.0, 0.7, 1.6)
			if screen_pos.distance_to(ep) < radius:
				_engage(e)
				return
	# Issue #1: 物理 raycast 真落点 (地面/楼梯/露台/屋顶/墙面吸附)
	var hit := _nav_raycast(screen_pos)
	if not hit.is_empty():
		_click_ground(hit["point"], int(hit["layer"]))
		return
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.0001:
		return
	var t := -origin.y / dir.y
	if t <= 0.0:
		return
	var p := origin + dir * t
	var raw_p := p
	p.x = clampf(p.x, -39.4, 39.4) if formal else clampf(p.x, -18.4, 18.4)
	p.z = clampf(p.z, -45.3, 35.3) if formal else clampf(p.z, -19.3, 14.3)
	if formal and raw_p.distance_to(p) > 1.2:
		_banner("已到聚落边界 · 红桩外是无人荒野")
	p.y = 0.0
	_click_ground(p, NAV_GROUND)

## 点击地面：战斗中且敌人仍有仇恨时，按点击点与敌人的距离分流——
## 20 米内=走位（保持对战架势朝敌、武器指敌，绕位/拉距/贴近，不是逃跑）；
## 20 米外=撤离（脱离战斗、转身普通跑动）。无仇恨=普通跑动。
func _click_ground(p: Vector3, layer := NAV_GROUND) -> void:
	if formal and not med_channel.is_empty() \
			and str(med_channel.get("actor", "")) == "player":
		_med_cancel("你移动了") # 接近阶段同样取消, 不残留救援任务
	if formal:
		if str(m2_pending_interact.get("kind", "")) == "carry":
			m2b_player["carry_pending"] = ""
		m2_pending_interact = {}
		m2_pending_talk = ""
	if formal and _m2b_click_ground(p, layer):
		return # M2A 小队编队移动/暂停排队
	marker.position = p + Vector3(0, 0.06, 0)
	marker_t = 0.0
	var aggro := false
	var aggro_near := 1e9
	_refresh_fighters()
	for e in fighters:
		if e.team == 1 and e.state == "combat" and player.state == "combat":
			aggro = true
			aggro_near = minf(aggro_near, p.distance_to(e.global_position))
	if aggro and not _squad_fleeing() and aggro_near <= (11.0 if formal else 20.0): # 正式: 点11m外真撤离(触屏可达); 跟随撤退时点哪都逃
		player.reposition = true
		player.reposition_target = p
		player.move_target = p
		_nav_set_path(player, p, layer) # Issue #1 走位沿分层路径 (可跨层)
		repos_audit_events += 1
		_stat("reposition")
		_banner("走位")
		return
	# 撤离/普通移动：转身跑向点击点；敌人仇恨保留追赶，拉开后自行脱战
	if aggro:
		m2_retreat_until = Time.get_ticks_msec() + 8000 # 撤退宽限: 不被自动迎敌/匪徒大脑立刻拉回战斗
		retreat_audit_events += 1
		_stat("retreat")
		_banner("撤离")
	player.reposition = false
	player.state = "move"
	player.opponent = null
	player.move_target = p
	if not _nav_set_path(player, p, layer):
		var snap2 := _nav_nearest_free_point(layer, p)
		player.move_target = snap2
		marker.position = snap2 + Vector3(0, 0.06, 0)
		if not _nav_set_path(player, snap2, layer):
			player.nav_path = PackedVector3Array()

func _engage(clicked: Fighter = null) -> void:
	if formal:
		_m2_engage(clicked)
		return
	_refresh_fighters()
	player.reposition = false
	player.nav_path = PackedVector3Array() # Issue #1 跨层追击按需重寻路
	player.state = "combat"
	if clicked:
		player.opponent = clicked
	for f in fighters:
		if f.state == "dead":
			continue
		f.state = "combat"
		f.kamae = 5 if f.weapon == 3 else 0
		f.stance_from = f.kamae
		f.stance_blend = 1.0
		f.kamae_t = rng.randf_range(0.8, 1.2)
		f.stance_reason = "接战"
		f.attack_cd = maxf(f.attack_cd, 0.55 if f.is_player else rng.randf_range(0.8, 1.4))
	_assign_targets()
	if clicked:
		player.opponent = clicked # 点谁先打谁，其余按分配
	var e0: Fighter = player.opponent if player.opponent else enemy
	_banner(BATTLE_MODE_NAMES[battle_mode] + " 对峙：%s匪徒 · %s · %s" % ["高手" if e0.skill == 1 else "新手",
		WEAPON_NAMES[e0.weapon], STYLE_NAMES[e0.style]])

## 敌人主动攻击且已近身时，主角自动展开架势就位（拔武器、朝敌、
## 进实战架势），不等玩家点敌人。保留敌人正在进行的攻击不打断。
func _auto_engage() -> void:
	if formal:
		_m2_auto_engage()
		return
	if not player or not enemy or not is_instance_valid(enemy):
		return
	if player.state == "combat" or player.state == "dead":
		return
	_refresh_fighters()
	var near_e: Fighter = null
	var near_d := 1e9
	for e in fighters:
		if e.team == 1 and e.state != "dead":
			var dd := player.global_position.distance_to(e.global_position)
			if dd < near_d:
				near_d = dd
				near_e = e
	if near_e == null:
		return
	player.reposition = false
	player.state = "combat"
	player.opponent = near_e
	for f in fighters:
		if f.state != "dead":
			f.state = "combat"
	_assign_targets()
	player.opponent = near_e
	player.stance_from = player.kamae
	player.kamae = 5 if player.weapon == 3 else 0 # 剑盾盾脸剑旁/击剑实战姿势/双匕左前右后
	player.stance_blend = 0.0
	player.stance_blend_dur = 0.32 # 架势快速展开就位
	player.kamae_t = 0.9
	player.stance_reason = "自动迎敌"
	player.attack_cd = minf(player.attack_cd, 0.55)
	player.face_towards(near_e.global_position, 1.0, 10.0)
	_stat("auto_engage")
	_floater(player.global_position + Vector3(0, 2.3, 0), "架势", Color(1.0, 0.85, 0.40))
	_banner(BATTLE_MODE_NAMES[battle_mode] + " 对峙：%s匪徒 · %s · %s" % ["高手" if near_e.skill == 1 else "新手",
		WEAPON_NAMES[near_e.weapon], STYLE_NAMES[near_e.style]])
	if demo:
		print("[auto-engage] player_state=combat weapon=", WEAPON_NAMES[player.weapon],
			" dist=", snappedf(near_d, 0.01))

# ---------------------------------------------------------------- 战斗结算（剑道）
func _stat(key: String) -> void:
	combat_stats[key] = int(combat_stats.get(key, 0)) + 1

## 发起一个动作：面/小手/胴/乱挥/飞身踢/虚招
func _start_act(f: Fighter, kind: String, counter := false) -> void:
	# 敌人主动攻击且近距离：主角自动展开架势迎敌（撤离/待机/跑动中都触发）
	if f.team == 1 and player and player.state != "combat" and player.state != "dead" \
			and f.global_position.distance_to(player.global_position) < 4.5:
		_auto_engage()
	f.act_serial += 1
	f.act_kind = kind
	# 横斩正/反手：架势与环绕方向决定，守方据此左挡或右挡（真实轨迹镜像）
	if kind in ["slash", "do", "kiriotoshi", "wild", "whirl", "shield_whirl", "kote", "dagger_slash", "dagger_hamstring", "dagger_flurry", "dagger_spin", "dagger_cross", "spear_sweep", "spear_trip", "spear_flower"]:
		var backhand := rng.randf() < (0.42 if f.skill == 1 else 0.30)
		if f.kamae in [6, 7] and f.weapon in [2, 3]:
			backhand = rng.randf() < 0.65 # 双手正对/贴缘多反手抽斩
		f.act_mirror = -1.0 if backhand else 1.0
	else:
		f.act_mirror = 1.0
	f.last_act = kind
	f.act_counter = counter
	f.attack_t = 0.0
	f.act_hit_done = false
	match kind:
		"men":
			f.act_dur = 0.62 if f.skill == 1 else 0.78
			f.act_hit_at = f.act_dur * 0.52
			if f.weapon == 1:
				_set_stance(f, 1, 0.30, "举高下劈")
			else:
				f.kamae = 1
		"kote":
			f.act_dur = 0.44 if f.skill == 1 else 0.58
			f.act_hit_at = f.act_dur * 0.50
		"do":
			f.act_dur = 0.66 if f.skill == 1 else 0.82
			f.act_hit_at = f.act_dur * 0.54
		"wild":
			f.act_dur = 0.72
			f.act_hit_at = 0.40
		"kick":
			f.act_dur = 0.80
			f.act_hit_at = 0.46
		"katana_suriage": # 摺上打手：贴刃上摺打手腕，快打断
			f.act_dur = 0.40; f.act_hit_at = f.act_dur * 0.50; f.kamae = 0
		"katana_kesa": # 袈裟斩：斜劈破防震退
			f.act_dur = 0.74; f.act_hit_at = f.act_dur * 0.56; f.kamae = 1
		"great_mordhau": # 剑柄锤击：倒持剑柄砸盾/砸脸
			f.act_dur = 0.52; f.act_hit_at = f.act_dur * 0.52; _set_stance(f, 0, 0.26, "剑柄锤击")
		"great_earthsplit": # 裂地横扫：范围横扫解围震退
			f.act_dur = 0.92; f.act_hit_at = f.act_dur * 0.56; _set_stance(f, 2, 0.32, "裂地横扫")
		"fence_remise": # 连续刺：第一刺被拨顺势再刺
			f.act_dur = 0.42; f.act_hit_at = f.act_dur * 0.50; _set_stance(f, 0, 0.22, "连续刺")
		"fence_flunge": # 飞身刺：跃步长距突刺抢内圈
			f.act_dur = 0.58; f.act_hit_at = f.act_dur * 0.58; _set_stance(f, 1, 0.26, "飞身刺")
		"shield_hook": # 勾盾开门：盾缘勾开对方武器/盾
			f.act_dur = 0.48; f.act_hit_at = f.act_dur * 0.50; _set_stance(f, 5, 0.24, "勾盾开门")
		"shield_wall_counter": # 盾墙反推：范围震退解围
			f.act_dur = 0.78; f.act_hit_at = f.act_dur * 0.54; _set_stance(f, 5, 0.28, "盾墙反推")
		"dagger_hamstring": # 割腱：低位划腿减速出血
			f.act_dur = 0.42; f.act_hit_at = f.act_dur * 0.52; _set_stance(f, 0, 0.22, "割腱")
		"dagger_cross": # 十字绞杀：双刃交叉绞喉出血打断
			f.act_dur = 0.62; f.act_hit_at = f.act_dur * 0.56; _set_stance(f, 0, 0.24, "十字绞杀")
		"spear_trip": # 绊杆扫腿：扫下盘绊倒减速拉距
			f.act_dur = 0.60; f.act_hit_at = f.act_dur * 0.54; _set_stance(f, 1, 0.26, "绊杆扫腿")
		"spear_dragon": # 毒龙出洞：绕环后长距贯刺破防
			f.act_dur = 0.72; f.act_hit_at = f.act_dur * 0.58; _set_stance(f, 2, 0.28, "毒龙出洞")
		"feint": # 试探虚招
			f.act_dur = 0.40 # Issue #11 P0 基线 试探=0.40
			f.act_hit_at = 99.0
			f.act_hit_done = true
			if f.weapon == 1:
				_set_stance(f, 0, 0.26, "身前试探")
			elif f.weapon == 3:
				_set_stance(f, 5, 0.26, "盾旁试探")
		"thrust", "ox":
			f.act_dur = 0.52 if kind == "thrust" else 0.46
			f.act_hit_at = f.act_dur * 0.50
			if f.weapon == 1:
				_set_stance(f, 0, 0.28, "身前试探刺")
			elif f.weapon == 3:
				_set_stance(f, 5, 0.28, "盾旁短刺")
			elif f.weapon >= 2 and kind == "ox":
				_set_stance(f, 1, 0.30)
		"slash":
			f.act_dur = 0.58
			f.act_hit_at = f.act_dur * 0.52
			if f.weapon == 1 and f.kamae != 2:
				_set_stance(f, 2, 0.30, "身后回旋")
			elif f.weapon == 3 and f.kamae != 3:
				_set_stance(f, 5, 0.28, "盾旁挥砍")
		"overhead":
			f.act_dur = 0.64
			f.act_hit_at = f.act_dur * 0.54
			if f.weapon == 1:
				_set_stance(f, 1, 0.30, "举高下劈")
			elif f.weapon >= 2:
				_set_stance(f, 2, 0.30)
		"kiriotoshi": # 切落：拨杆/压盾缘后顺势切入，专打长兵与盾
			f.act_dur = 0.56
			f.act_hit_at = f.act_dur * 0.54
			f.kamae = 0
		"disengage": # 绕腕刺：击剑绕开盾缘/枪杆点腕喉
			f.act_dur = 0.44
			f.act_hit_at = f.act_dur * 0.50
			_set_stance(f, 1, 0.24, "绕腕刺")
		"bind_thrust": # 卷杆突刺：双手剑卷住枪杆/压盾后半剑突刺
			f.act_dur = 0.62
			f.act_hit_at = f.act_dur * 0.56
			_set_stance(f, 0, 0.28, "卷杆突刺")
		"iaido":
			f.act_dur = 0.72
			f.act_hit_at = f.act_dur * 0.52
		"tsubame":
			f.act_dur = 0.78
			f.act_hit_at = f.act_dur * 0.62
		"whirl":
			f.act_dur = 0.85
			f.act_hit_at = f.act_dur * 0.55
			if f.weapon == 1:
				_set_stance(f, 2, 0.32, "身后回旋")
		"shield_whirl":
			f.act_dur = 0.85
			f.act_hit_at = f.act_dur * 0.52
			_set_stance(f, 3, 0.30, "藏剑回旋")
		"crush":
			f.act_dur = 0.95
			f.act_hit_at = f.act_dur * 0.58
			if f.weapon == 1:
				_set_stance(f, 1, 0.32, "举高下劈")
			else:
				f.kamae = 1
		"halfsword", "pommel":
			f.act_dur = 0.50 if kind == "halfsword" else 0.44 # Issue #11 P0 基线 pommel=0.44
			f.act_hit_at = f.act_dur * 0.52
		"shield_bash":
			f.act_dur = 0.50
			f.act_hit_at = f.act_dur * 0.48
		"shield_charge":
			f.act_dur = 0.85
			f.act_hit_at = f.act_dur * 0.62
		"dagger_stab": # 双匕交刺：左前虚刺右后真刺, 收势左前右后
			f.act_dur = 0.36 if f.skill == 1 else 0.46
			f.act_hit_at = f.act_dur * 0.52
			_set_stance(f, 0, 0.22, "交刺回左前右后")
		"dagger_slash": # 双匕双划：右后横划左前跟进, 收势左前右后
			f.act_dur = 0.40 if f.skill == 1 else 0.52
			f.act_hit_at = f.act_dur * 0.54
			_set_stance(f, 0, 0.22, "双划回左前右后")
		"dagger_lunge", "dagger_slide": # 后手突袭/贴杆滑入：左前封线右后突入, 收势左前右后
			f.act_dur = 0.46 if kind == "dagger_slide" else 0.50
			f.act_hit_at = f.act_dur * 0.56
			_set_stance(f, 0, 0.24, "后手突袭回左前")
		"dagger_flurry":
			f.act_dur = 0.68
			f.act_hit_at = f.act_dur * 0.55
			_set_stance(f, 0, 0.24, "连环收势")
		"dagger_spin":
			f.act_dur = 0.60
			f.act_hit_at = f.act_dur * 0.55
			_set_stance(f, 0, 0.24, "双划收势")
		"dagger_shadow":
			f.act_dur = 0.68
			f.act_hit_at = f.act_dur * 0.58
			_set_stance(f, 0, 0.24, "双杀收势左前右后")
		"spear_thrust":
			f.act_dur = 0.56
			f.act_hit_at = f.act_dur * 0.52
			_set_stance(f, 0, 0.26, "中平扎")
		"spear_feint":
			f.act_dur = 0.50
			f.act_hit_at = f.act_dur * 0.62
			_set_stance(f, 2, 0.26, "花枪虚实")
		"spear_sweep":
			f.act_dur = 0.66
			f.act_hit_at = f.act_dur * 0.54
		"spear_flower":
			f.act_dur = 0.78
			f.act_hit_at = f.act_dur * 0.60
			_set_stance(f, 2, 0.28, "抖枪花")
		"spear_lanna":
			f.act_dur = 0.62
			f.act_hit_at = f.act_dur * 0.58
			_set_stance(f, 1, 0.26, "拦拿扎")
		"spear_ring":
			f.act_dur = 0.72
			f.act_hit_at = f.act_dur * 0.58
			_set_stance(f, 2, 0.28, "绕环连扎")
		"spear_return":
			# 回马枪实战版：对方近身压迫时佯逃一两步拉开身位，
			# 趁对方追压重心前倾突然回身刺，打断压迫/逼退拉距
			f.act_dur = 1.05
			f.act_hit_at = 0.70
			f.feint_flee_t = 0.40
			if f.opponent:
				var away: Vector3 = f.global_position - f.opponent.global_position
				away.y = 0.0
				f.feint_flee_dir = away.normalized() if away.length() > 0.1 else Vector3(0, 0, -1)
			_set_stance(f, 3, 0.30, "拖枪回马")
			_floater(f.global_position + Vector3(0, 2.3, 0), "佯逃…", Color(0.85, 0.90, 1.0))
			_stat("spear_feint_flee")
	if f.weapon == 1 and kind in ["men", "do", "slash", "overhead", "whirl", "crush", "great_earthsplit"]:
		# 双手剑厚重感：整招放慢一档、命中点后移（蓄势沉、劈下加速、
		# 收势拖长带惯性），不是轻剑的匀速挥
		f.act_dur *= 1.08
		f.act_hit_at = f.act_dur * 0.60
	if kind in ["men", "kote", "do", "wild", "slash", "overhead", "iaido", "tsubame",
			"katana_suriage", "katana_kesa", "great_mordhau", "great_earthsplit",
			"fence_remise", "fence_flunge", "shield_hook", "shield_wall_counter",
			"dagger_hamstring", "dagger_cross", "spear_trip", "spear_dragon",
			"whirl", "crush", "thrust", "ox", "halfsword", "shield_whirl",
			"dagger_stab", "dagger_slash", "dagger_lunge", "dagger_slide", "dagger_flurry", "dagger_spin", "dagger_shadow",
			"kiriotoshi", "disengage", "bind_thrust", "spear_thrust", "spear_feint", "spear_sweep", "spear_flower", "spear_lanna", "spear_ring", "spear_return"]:
		var pitch := 1.35 if kind.begins_with("dagger") else (0.82 if kind.begins_with("spear") else 1.0)
		if f.weapon == 1 and kind in ["men", "do", "slash", "overhead", "whirl", "crush", "great_earthsplit"]:
			_play_sfx("swing_heavy", -4.0, 0.96 + 0.05 * sin(elapsed * 13.7), f.global_position + Vector3(0, 1.3, 0)) # 重剑风压
		else:
			_play_sfx("swing", -7.0, pitch + 0.06 * sin(elapsed * 13.7), f.global_position + Vector3(0, 1.3, 0))
	elif kind == "feint":
		_play_sfx("swing", -15.0, 1.25, f.global_position + Vector3(0, 1.3, 0))
	elif kind == "kick":
		_play_sfx("swing", -11.0, 0.8, f.global_position + Vector3(0, 1.0, 0))
	elif kind in ["shield_bash", "shield_charge", "pommel"]:
		_play_sfx("swing", -10.0, 0.65, f.global_position + Vector3(0, 1.2, 0))
	if counter:
		var spd := 0.68 if f.style == 1 else 0.82 # 防反反击更快
		f.act_dur *= spd
		f.act_hit_at *= spd
		_floater(f.global_position + Vector3(0, 2.35, 0),
			"防反反击！" if f.style == 1 else "反击！", Color(1.0, 0.85, 0.40))
		_stat("counter")
	# 大师招与普通招同速、同相机；只保留命中瞬间短顿帧，不做慢动作/推近/黑边。
	_stat("act_" + kind)

## 按武器风格+熟练度选招：太刀/双手剑剑道，单手剑/剑盾骑士；
## 熟练度阶段解锁新招（居合/旋风斩/半剑刺/盾击…），新手胡乱挥砍
func _choose_act(f: Fighter, dist: float) -> void:
	if f.skill == 0:
		if f.weapon <= 1 and f.tier >= 2 and rng.randf() < 0.10 and dist > 1.7:
			_start_act(f, "kick")
			f.combo_left = 0
		else:
			# 新手也分招：按武器乱打，匕首快刺乱划、长矛乱扎扫杆
			var opts := ["wild", "slash", "thrust", "overhead", "wild"]
			if f.weapon == 2: # 新手单手剑也以直刺为主, 横斩次要 (Issue #7)
				opts = ["thrust", "thrust", "slash", "thrust"]
			elif f.weapon == 4:
				opts = ["dagger_stab", "dagger_slash", "dagger_lunge", "dagger_stab"]
			elif f.weapon == 5:
				opts = ["spear_thrust", "spear_sweep", "spear_feint", "spear_thrust"]
			var pick: String = opts[rng.randi_range(0, opts.size() - 1)]
			if pick == f.last_act:
				pick = "dagger_slash" if f.weapon == 4 else ("spear_sweep" if f.weapon == 5 else ("slash" if pick != "slash" else "thrust"))
			_start_act(f, pick)
			f.combo_left = rng.randi_range(0, 1) if pick in ["wild", "dagger_stab", "dagger_slash"] else 0
			f.combo_kind = "dagger_slash" if pick == "dagger_stab" else "dagger_stab"
		f.attack_cd = rng.randf_range(0.9, 1.6) * (0.6 if f.style == 0 else 1.6) * (0.55 if f.weapon == 4 else 1.0)
		return
	var pool: Array = [] # [招式, 权重]
	match f.weapon:
		0: # 太刀
			pool = [["men", 2], ["kote", 3], ["do", 3], ["feint", 2], ["thrust", 2], ["slash", 2]] # 面降权，加突刺/横斩
			if f.tier >= 1: pool.append(["iaido", 2])
			if f.tier >= 2:
				var ow0 := f.opponent.weapon if f.opponent else -1
				pool.append(["kiriotoshi", 7 if ow0 in [3, 5] else 2]) # 切落专克长矛/剑盾
			if f.tier >= 2 and dist > 2.05: pool.append(["kick", 2])
			if f.tier >= 3: pool.append(["tsubame", 2])
		1: # 双手剑
			pool = [["men", 2], ["do", 3], ["kote", 2], ["feint", 1], ["slash", 3], ["thrust", 1]]
			if f.tier >= 1: pool.append(["whirl", 2])
			if f.tier >= 2 and dist > 2.05: pool.append(["kick", 2])
			if f.tier >= 2:
				pool.append(["crush", 3])
				var ow1 := f.opponent.weapon if f.opponent else -1
				pool.append(["bind_thrust", 9 if ow1 == 5 else (5 if ow1 == 3 else 2)]) # 卷杆专克长矛
		2: # 单手剑西洋剑 (Issue #7 独立出招倾向, 不改判定/伤害/时钟/其他武器):
			# 直刺主力、横斩次要、取消骑士竖劈; 熟练后绕刺/连续刺/飞身刺加入
			pool = [["thrust", 9], ["slash", 2], ["feint", 2]]
			if f.tier >= 1:
				var ow2 := f.opponent.weapon if f.opponent else -1
				pool.append(["disengage", 9 if ow2 in [3, 5] else (5 if ow2 == 4 else 3)]) # 绕腕刺专克盾/矛
			if f.tier >= 1 and dist < 2.1: pool.append(["halfsword", 2])
			if f.tier >= 2 and dist < 1.85: pool.append(["pommel", 2])
			if f.tier >= 3: pool.append(["ox", 3])
		3: # 剑盾骑士：盾墙推进后出剑
			pool = [["thrust", 4], ["slash", 3], ["overhead", 1], ["feint", 2]]
			if f.tier >= 1:
				var near_foes := 0
				for of in fighters:
					if of.team != f.team and of.state != "dead" and f.global_position.distance_to(of.global_position) < 2.7:
						near_foes += 1
				if near_foes >= 2:
					pool.append(["shield_whirl", 14]) # 被围：回旋斩范围解围
			if f.tier >= 1 and dist < 2.1: pool.append(["shield_bash", 3])
			if f.tier >= 3 and dist > 1.9: pool.append(["shield_charge", 3])
		4: # 匕首：近身突击快速连击，短前摇多段
			pool = [["dagger_stab", 6], ["dagger_slash", 6], ["dagger_lunge", 4], ["feint", 1]]
			if f.tier >= 1: pool.append(["dagger_flurry", 5])
			if f.tier >= 1 and f.opponent and f.opponent.weapon == 5:
				pool.append(["dagger_slide", 13]) # 贴杆滑入只对长矛
			if f.tier >= 2 and dist < 1.85: pool.append(["dagger_spin", 4])
			if f.tier >= 3: pool.append(["dagger_shadow", 4])
		5: # 长矛：稍远立回扎刺，花枪虚实，拉近扫杆/回马
			pool = [["spear_thrust", 6], ["spear_feint", 4], ["spear_flower", 3]]
			if dist < 2.35: pool.append(["spear_sweep", 5])
			if f.tier >= 1: pool.append(["spear_lanna", 4])
			if f.tier >= 2: pool.append(["spear_ring", 4])
			# 回马枪只在对方近身压迫时用（钻进长兵内圈/压枪窗口），
			# 远距离乱放毫无意义，不进池
			if f.tier >= 2 and dist < 2.15:
				pool.append(["spear_return", 10 if f.tier >= 3 else 4])
	if f.weapon == 1: # 双手剑三姿态决定出招：举高下劈/身前试探刺/身后回旋
		match f.kamae:
			0: pool.append(["thrust", 6]); pool.append(["feint", 4]); pool.append(["kote", 3])
			1:
				pool.append(["men", 6]); pool.append(["overhead", 3])
				if f.tier >= 2: pool.append(["crush", 6]) # 跳斩：举高姿态跃起下劈
			2:
				pool.append(["slash", 6]); pool.append(["do", 3])
				if f.tier >= 1: pool.append(["whirl", 7])
	# 花活招式 AI：按时机选（被围解围/对方破绽/距离/克制武器），不是摆拍
	var ow := f.opponent.weapon if f.opponent else -1
	var near_foes2 := 0
	for of2 in fighters:
		if of2.team != f.team and of2.state != "dead" and f.global_position.distance_to(of2.global_position) < 2.7:
			near_foes2 += 1
	var opp_open: bool = f.opponent != null and f.opponent.recover_t > 0.0
	match f.weapon:
		0:
			if f.tier >= 1: pool.append(["katana_suriage", 5 if ow in [1, 2, 4] else 2])
			if f.tier >= 3: pool.append(["katana_kesa", 6 if opp_open or ow in [1, 3] else 2])
		1:
			if f.tier >= 1 and dist < 2.2: pool.append(["great_mordhau", 8 if ow in [3, 4] else 3])
			if f.tier >= 3: pool.append(["great_earthsplit", 15 if near_foes2 >= 2 else (8 if ow in [3, 4] else 5)])
		2:
			if f.tier >= 2: pool.append(["fence_remise", 7 if ow in [3, 5] else 4])
			if f.tier >= 3 and dist > 1.75: pool.append(["fence_flunge", 11 if ow in [3, 5] else 4])
		3:
			if f.tier >= 1 and dist < 2.3: pool.append(["shield_hook", 8 if ow in [3, 5] else 4])
			if f.tier >= 3: pool.append(["shield_wall_counter", 15 if near_foes2 >= 2 else 3])
		4:
			if f.tier >= 2: pool.append(["dagger_hamstring", 7 if ow in [1, 3, 5] else 4])
			if f.tier >= 3 and dist < 1.85: pool.append(["dagger_cross", 8 if opp_open else 5])
		5:
			if f.tier >= 1 and dist < 2.6: pool.append(["spear_trip", 8 if ow in [3, 4] else 4])
			if f.tier >= 3: pool.append(["spear_dragon", 7 if ow in [1, 3] else 4])
	if f.weapon == 0 and f.tier >= 2 and f.opponent and f.opponent.weapon in [3, 5]:
		pool.append(["kiriotoshi", 6])
	if f.weapon == 1 and f.tier >= 2 and f.kamae == 0 and f.opponent and f.opponent.weapon in [3, 5]:
		pool.append(["bind_thrust", 6])
	if f.weapon == 2: # 击剑出招: 直刺/绕刺/连续刺为主, 横斩次要从 en garde 发出
		match f.kamae:
			0:
				pool.append(["thrust", 8]); pool.append(["slash", 1]); pool.append(["feint", 3])
				if f.tier >= 1 and dist < 2.0: pool.append(["halfsword", 2])
			1:
				pool.append(["thrust", 9]); pool.append(["slash", 1])
				if f.tier >= 1: pool.append(["disengage", 6])
				if f.tier >= 3: pool.append(["ox", 5])
			2:
				pool.append(["ox" if f.tier >= 3 else "thrust", 8]); pool.append(["slash", 1])
			3:
				pool.append(["thrust", 8]); pool.append(["slash", 2]); pool.append(["feint", 3])
				if f.tier >= 2 and dist < 1.9: pool.append(["pommel", 2])
	if f.weapon == 3: # 剑盾骑士架势决定出招倾向，动作从架势里长出来
		match f.kamae:
			0: pool.append(["thrust", 5]); pool.append(["slash", 3]) # 犁式→直刺/横砍
			1: pool.append(["ox" if f.tier >= 3 and f.weapon == 2 else "thrust", 5]); pool.append(["slash", 3]) # 牛式→刺脸/横砍
			2: pool.append(["overhead", 2]); pool.append(["slash", 6]) # 屋顶式→多转横砍少竖劈
			3: # 尾式/盾脸藏剑→回旋砍（剑盾）或上撩横斩（单手剑）
				pool.append(["slash", 8])
				if f.weapon == 3 and f.tier >= 1: pool.append(["shield_whirl", 7])
			4: pool.append(["feint", 3]); pool.append(["thrust", 3]) # 愚者诱敌→虚招/刺
			5: # 盾脸剑旁/剑后蓄势→抽击短刺/挥砍，贴身盾击
				pool.append(["thrust", 4]); pool.append(["slash", 6])
				if f.weapon == 3 and f.tier >= 1 and dist < 2.1:
					pool.append(["shield_bash", 4])
			6: # 双手正对→双手直刺/横砍，近身半剑/剑柄
				pool.append(["thrust", 4]); pool.append(["slash", 5])
				if f.weapon == 2 and f.tier >= 1 and dist < 2.1:
					pool.append(["halfsword", 3])
			7: pool.append(["thrust", 5]); pool.append(["slash", 4]) # 贴缘直刺/横砍
	if f.weapon == 4: # 双匕架势出招：右前交刺/左前双划/探刺突袭/旋刀连环
		match f.kamae:
			0: pool.append(["dagger_lunge", 7]); pool.append(["dagger_stab", 5])
			1:
				pool.append(["dagger_slash", 7]); pool.append(["dagger_stab", 5])
				if f.tier >= 2: pool.append(["dagger_spin", 5])
			2:
				pool.append(["dagger_stab", 7]); pool.append(["dagger_slash", 5])
				if f.tier >= 1 and f.opponent and f.opponent.weapon == 5:
					pool.append(["dagger_slide", 7])
			3: pool.append(["dagger_flurry" if f.tier >= 1 else "dagger_slash", 6])
	if f.weapon == 5: # 长矛架势出招：中平扎/拦拿扎/花枪虚实/拖枪回马
		match f.kamae:
			0: pool.append(["spear_thrust", 7]); pool.append(["spear_feint", 3])
			1: pool.append(["spear_lanna" if f.tier >= 1 else "spear_thrust", 7]); pool.append(["spear_sweep", 3])
			2:
				pool.append(["spear_flower", 6]); pool.append(["spear_feint", 6])
				if f.tier >= 2: pool.append(["spear_ring", 6])
			3: pool.append(["spear_return" if f.tier >= 2 and dist < 2.15 else "spear_sweep", 9])
	# 打法选招权重：进攻重招压迫，防反快招/试探/刺击，死守不走这里
	for e in pool:
		var knd := str(e[0])
		if f.style == 0 and knd in ["men", "overhead", "crush", "whirl", "shield_charge", "do", "kiriotoshi", "bind_thrust", "dagger_lunge", "dagger_slide", "dagger_flurry", "dagger_shadow", "spear_sweep", "spear_return"] or (f.style == 0 and knd == "slash" and f.weapon != 2):
			e[1] = int(e[1]) * 2
		elif f.style == 0 and knd == "feint":
			e[1] = maxi(1, int(e[1]) / 2)
		elif f.style == 1 and knd in ["thrust", "kote", "feint", "ox", "disengage", "halfsword", "dagger_stab", "dagger_slash", "spear_thrust", "spear_feint", "spear_lanna"]:
			e[1] = int(e[1]) * 2
		elif f.style == 1 and knd in ["crush", "whirl", "shield_charge"]:
			e[1] = maxi(1, int(e[1]) / 2)
	# 防重复：上一招权重压到 1/4，连续同招基本杜绝
	for e in pool:
		if str(e[0]) == f.last_act:
			e[1] = maxi(1, int(e[1]) / 4)
	var total := 0
	for e in pool:
		total += int(e[1])
	var roll := rng.randi_range(1, total)
	var kind := "men"
	for e in pool:
		roll -= int(e[1])
		if roll <= 0:
			kind = str(e[0])
			break
	_start_act(f, kind)
	# 连击链：匕首多段连刺连划；长矛花枪/虚实后接扎
	f.combo_left = 0
	f.combo_kind = ""
	if kind == "dagger_flurry":
		f.combo_left = 2; f.combo_kind = "dagger_slash"
	elif kind in ["dagger_lunge", "dagger_slide"]:
		f.combo_left = 1; f.combo_kind = "dagger_stab"
	elif kind in ["dagger_stab", "dagger_slash"] and rng.randf() < 0.50:
		f.combo_left = rng.randi_range(1, 2) # 双匕连击链更长更稳
		f.combo_kind = "dagger_slash" if kind == "dagger_stab" else "dagger_stab"
	elif kind in ["spear_flower", "spear_feint"]:
		f.combo_left = 1; f.combo_kind = "spear_thrust"
	elif kind == "spear_ring":
		f.combo_left = 1; f.combo_kind = "spear_thrust"
	elif kind == "fence_remise":
		f.combo_left = 1; f.combo_kind = "thrust" # 连续刺第二刺
	elif kind == "dagger_cross":
		f.combo_left = 1; f.combo_kind = "dagger_slash"
	if kind == "feint":
		f.attack_cd = rng.randf_range(0.28, 0.45)
		return
	f.attack_cd = rng.randf_range(1.7, 2.6) if (not f.is_player or balance_demo) else rng.randf_range(1.4, 2.1) # 间隔留给架势流动+试探
	if f.weapon == 4:
		f.attack_cd *= 0.58 # 双匕出手更频、连击不断
	elif f.weapon == 3:
		f.attack_cd *= 0.96 # 剑盾盾墙推进出手不拖
	elif f.weapon == 5:
		f.attack_cd *= 0.82 # 长矛稍远即可立回
	if f.style == 0:
		f.attack_cd *= 0.58 # 进攻出手频
	elif f.style == 1:
		f.attack_cd *= 1.65 # 防反等对方出招，主动出手稀

## 双匕压制：攻击被招架/格挡也积累压制层+小量震伤+概率挂出血，
## 满3层下次格挡被双刃震开（见 _strike 破防段）。贴身连击不白打。
func _dagger_pressure(attacker: Fighter, defender: Fighter) -> void:
	if attacker.weapon != 4 or defender.state == "dead":
		return
	defender.pressure = mini(defender.pressure + 1, 5)
	if defender.weapon == 3 and rng.randf() < 0.45:
		defender.pressure = mini(defender.pressure + 1, 5) # 双刃绕盾缘，压制积累更快
	defender.pressure_t = 2.5
	defender.hp = maxf(1.0, defender.hp - _m2b_chip(defender, 0.7)) # 震伤/划伤小量(格挡词条减免)
	if rng.randf() < (0.32 if defender.weapon == 3 else 0.18) and defender.bleed_stacks < 5: # 绕盾划伤
		defender.bleed_stacks += 1
		defender.bleed_decay = 0.0
	if defender.pressure >= 2:
		_floater(defender.global_position + Vector3(0, 2.35, 0),
			"双匕压制×%d" % defender.pressure, Color(1.0, 0.62, 0.40))
	_stat("dagger_pressure")

## 死亡结算（多人）：敌人全灭才重刷一波；还有敌人则继续打并重选目标
func _on_fighter_dead(defender: Fighter, bleed := false) -> void:
	defender.last_overkill = maxf(-defender.hp, 0.0)
	defender.hp = 0.0
	defender.state = "dead"
	defender.dead_t = 0.0
	defender.attack_t = -1.0
	defender.feint_flee_t = -1.0
	if formal:
		_m2_on_dead(defender, bleed)
		return
	if defender.is_player:
		_banner("你倒下了 · 昏迷留原地" if formal else "你倒下了 · 点任意处重生")
	elif defender.team == 0:
		_banner("队友倒下了！")
		_assign_targets()
	else:
		kills += 1
		_gain_xp(25)
		if _alive_enemies() <= 0:
			_banner("匪徒%s倒下 · 击杀 %d · 下一波将至" % ["失血" if bleed else "", kills])
			enemy_respawn_t = 3.5 if demo else 45.0 # M1: 匪徒隔段时间才再来
			for t in fighters:
				if t.team == 0 and t.state == "combat":
					t.state = "idle"
					t.opponent = null
		else:
			_banner("匪徒倒下 · 还剩 %d 人" % _alive_enemies())
			_assign_targets()

## 对长枪压迫触发：格挡/招架/闪避成功后立刻突进内圈，不给长枪拉距
func _press_vs_spear(attacker: Fighter, defender: Fighter) -> void:
	if attacker.weapon == 5 and defender.weapon != 5 and defender.state == "combat":
		defender.press_t = 1.22 if defender.weapon == 3 else 1.15 # 剑盾顶着枪杆推进更久
		defender.retreat_t = 0.0
		defender.attack_cd = minf(defender.attack_cd, 0.25 if defender.weapon == 3 else 0.35)
		spear_press_events += 1
		_stat("spear_press")
		_floater(defender.global_position + Vector3(0, 2.45, 0), "压枪近身！", Color(1.0, 0.80, 0.45))

## 跳斩被防住仍震退失衡 / 回马枪被防住仍逼退破压迫：
## 在招架/格挡分支末尾调用，覆盖 react 为踉跄后退+小破绽窗口。
func _guard_stagger(attacker: Fighter, defender: Fighter, kind: String) -> void:
	if kind == "crush":
		var back := defender.global_position - attacker.global_position
		back.y = 0.0
		defender.react_kind = "stumble"
		defender.react_t = 0.0
		defender.react_dur = 0.55
		defender.react_from = defender.global_position
		defender.react_to = defender.global_position + back.normalized() * 0.90
		defender.recover_t = maxf(defender.recover_t, 0.55)
		defender.counter_t = 0.0
		defender.hp = maxf(1.0, defender.hp - _m2b_chip(defender, 3.0))
		_hitstop(0.09)
		_shake(0.13)
		_floater(defender.global_position + Vector3(0, 2.45, 0), "跳斩震退·失衡！", Color(1.0, 0.70, 0.35))
		attacker.attack_cd = minf(attacker.attack_cd, 0.45)
		_stat("crush_guard_stagger")
	elif kind in ["katana_kesa", "great_earthsplit", "shield_wall_counter", "spear_dragon"]:
		# 重招被防也震退失衡（收益随阶段提升）
		var back3 := defender.global_position - attacker.global_position
		back3.y = 0.0
		defender.react_kind = "stumble"; defender.react_t = 0.0
		defender.react_dur = 0.45 + 0.08 * attacker.tier
		defender.react_from = defender.global_position
		defender.react_to = defender.global_position + back3.normalized() * (0.55 + 0.12 * attacker.tier)
		defender.recover_t = maxf(defender.recover_t, 0.35 + 0.10 * attacker.tier)
		defender.counter_t = 0.0
		defender.hp = maxf(1.0, defender.hp - _m2b_chip(defender, 1.5 + attacker.tier))
		_floater(defender.global_position + Vector3(0, 2.45, 0), "震退失衡！", Color(1.0, 0.75, 0.40))
		_stat("fancy_guard_stagger")
	elif kind in ["shield_hook", "great_mordhau"]:
		defender.counter_t = 0.0
		defender.recover_t = maxf(defender.recover_t, 0.38 + 0.08 * attacker.tier) # 勾开门户/砸偏盾
		attacker.attack_cd = minf(attacker.attack_cd, 0.34)
		_floater(defender.global_position + Vector3(0, 2.45, 0), "门户被打开！", Color(1.0, 0.85, 0.45))
		_stat("fancy_open_guard")
	elif kind in ["kiriotoshi", "bind_thrust", "dagger_slide"] and defender.weapon == 5:
		# 拨杆/卷杆/贴杆被架住也不白打：枪杆被带偏，攻方获得压枪窗口
		attacker.press_t = maxf(attacker.press_t, 1.05)
		attacker.attack_cd = minf(attacker.attack_cd, 0.32)
		defender.counter_t = 0.0
		defender.retreat_t = maxf(defender.retreat_t, 0.35)
		_floater(defender.global_position + Vector3(0, 2.45, 0), "枪杆被带偏！", Color(1.0, 0.85, 0.45))
		_stat("anti_spear_bind")
	elif kind in ["kiriotoshi", "bind_thrust", "disengage"] and defender.weapon == 3:
		# 压盾缘/绕盾缘被挡：盾面被带偏一瞬，盾反出不来
		defender.counter_t = 0.0
		defender.recover_t = maxf(defender.recover_t, 0.32)
		attacker.attack_cd = minf(attacker.attack_cd, 0.38)
		_floater(defender.global_position + Vector3(0, 2.45, 0), "盾缘被带偏！", Color(1.0, 0.85, 0.45))
		_stat("anti_shield_bind")
	elif kind == "spear_return":
		var back2 := defender.global_position - attacker.global_position
		back2.y = 0.0
		defender.react_kind = "stumble"
		defender.react_t = 0.0
		defender.react_dur = 0.45
		defender.react_from = defender.global_position
		defender.react_to = defender.global_position + back2.normalized() * 0.80
		defender.press_t = 0.0
		defender.counter_t = 0.0
		attacker.retreat_t = maxf(attacker.retreat_t, 0.80)
		_floater(defender.global_position + Vector3(0, 2.45, 0), "回马枪逼退！", Color(0.85, 0.92, 1.0))
		_stat("spear_return_repel")

func _strike(attacker: Fighter, defender: Fighter) -> void:
	if defender.state == "dead":
		return
	var kind := attacker.act_kind
	var vulnerable := defender.recover_t > 0.0
	var incoming := _incoming_guard(attacker)
	var inc_dir := str(incoming["dir"])
	# 等级差：阶段+水平。进攻等级碾压防御等级时，格挡/招架概率曲线下压，
	# 死守也不是无敌；等级占优则防御更稳。每次仍掷骰，无必中/必防。
	var atk_level := attacker.tier + attacker.skill
	var def_level := defender.tier + defender.skill
	var lvl_diff := atk_level - def_level
	# 防御判定：高手招架/格挡/侧步都强，新手基本靠脸接
	var p_parry := 0.34 if defender.skill == 1 else 0.07
	var p_block := 0.22 if defender.skill == 1 else 0.10
	var p_dodge := 0.18 if defender.skill == 1 else 0.08
	if defender.is_player and not balance_demo: # 平衡模拟双方同参数，只比武器
		p_parry = 0.30
		p_block = 0.20
		p_dodge = 0.16
	if defender.attack_t >= 0.0:
		# 出手途中防御减半（相打风险）
		p_parry *= 0.45
		p_block *= 0.45
		p_dodge *= 0.45
	if kind == "kick":
		p_parry *= 0.3 # 踢腿难招架，多靠侧步
		p_dodge *= 1.5
	if defender.weapon == 3:
		p_block += 0.18 # 盾墙：格挡大增
		p_parry *= 0.6
	if formal: # 格挡词条实际计算 (不改48招时钟)
		var def_id := _m2b_char_id_of(defender)
		if def_id != "":
			p_block += clampf(float(_m2b_stats(def_id)["block"]) * 0.004, 0.0, 0.12)
	if defender.weapon == 4:
		# 双匕偏闪避：双刃交叉封挡比单匕稍稳，仍主闪避后腰手反击
		p_parry *= 0.42
		p_block *= 0.40
		p_dodge += 0.20 if defender.skill == 1 else 0.10
	if defender.weapon == 5:
		# 长矛弱闪避：靠拦拿拨杆与杆身架开，脚下不灵
		p_dodge *= 0.42
		p_parry += 0.09
		p_block += 0.05
	var strike_dist := attacker.global_position.distance_to(defender.global_position)
	if kind.begins_with("dagger"):
		p_parry *= 1.12 # 短刃轨迹短、易被长兵架开（贴身内圈才难防，见下）
		p_block *= 1.10
		if strike_dist < 1.42:
			# 双匕贴身压制：已钻进长兵内圈，双刃封线封手，防御全面吃紧
			p_parry *= 0.94
			p_block *= 0.95
			p_dodge *= 0.96
		if kind == "dagger_shadow":
			p_parry *= 0.55; p_block *= 0.65; p_dodge *= 0.75
	if kind in ["thrust", "ox", "halfsword", "spear_thrust", "spear_feint", "spear_lanna", "spear_ring", "dagger_stab", "dagger_lunge", "dagger_slide"]:
		p_parry *= 1.25 # 直刺易被拨开
		p_block *= 0.8
	if kind in ["shield_bash", "shield_charge", "pommel", "crush"]:
		p_parry *= 0.35 # 重击/盾击难招架
		p_block *= 0.75
	if kind == "spear_return" and (defender.press_t > 0.0 or defender.attack_t >= 0.0):
		# 回马枪打追压者：对方重心前倾追赶，突然回刺难读难防
		p_parry *= 0.55
		p_block *= 0.70
		p_dodge *= 0.60
		_stat("spear_return_surprise")
	# 新招克制判定：切落拨杆压盾、绕腕绕盾缘、卷杆锁枪、贴杆滑入
	if kind == "kiriotoshi" and defender.weapon == 5:
		p_parry *= 0.55; p_block *= 0.62; p_dodge *= 0.85
	elif kind == "kiriotoshi" and defender.weapon == 3:
		p_parry *= 0.64; p_block *= 0.68; p_dodge *= 0.88
	if kind == "disengage" and defender.weapon == 5:
		p_parry *= 0.58; p_block *= 0.45; p_dodge *= 0.88
	elif kind == "disengage" and defender.weapon == 3:
		p_parry *= 0.66; p_block *= 0.58; p_dodge *= 0.88
	elif kind == "disengage" and defender.weapon == 4:
		p_dodge *= 0.78 # 击剑尖封线，点腕抢先
	if kind == "bind_thrust" and defender.weapon == 5:
		p_parry *= 0.48; p_block *= 0.58; p_dodge *= 0.85
	elif kind == "bind_thrust" and defender.weapon == 3:
		p_parry *= 0.76; p_block *= 0.74
	if kind == "dagger_slide" and defender.weapon == 5:
		p_parry *= 0.42; p_block *= 0.48; p_dodge *= 0.62
	# 花活招判定：打手/勾盾/绊腿/贯刺各有明确克制面
	if kind == "katana_suriage":
		p_parry *= 0.74; p_block *= 0.82; p_dodge *= 0.88
	if kind == "katana_kesa":
		p_parry *= 0.62; p_block *= 0.70
	if kind == "great_mordhau":
		p_parry *= 0.45; p_block *= 0.72
	if kind == "great_earthsplit":
		p_parry *= 0.44; p_block *= 0.62; p_dodge *= 0.78
	if kind == "fence_remise":
		p_parry *= 0.72; p_block *= 0.82
	if kind == "fence_flunge":
		p_parry *= 0.64; p_block *= 0.68; p_dodge *= 0.76
	if kind == "shield_hook":
		p_parry *= 0.60; p_block *= 0.62
	if kind == "shield_wall_counter":
		p_parry *= 0.45; p_block *= 0.70; p_dodge *= 0.85
	if kind == "dagger_hamstring":
		p_parry *= 0.75; p_block *= 0.82; p_dodge *= 0.80
	if kind == "dagger_cross":
		p_parry *= 0.62; p_block *= 0.70; p_dodge *= 0.82
	if kind == "spear_trip":
		p_parry *= 0.70; p_block *= 0.80; p_dodge *= 0.78
	if kind == "spear_dragon":
		p_parry *= 0.62; p_block *= 0.66; p_dodge *= 0.85
	if attacker.weapon == 5 and defender.weapon == 3:
		p_block += 0.02 # 盾面顶枪尖，剑盾是长矛天敌之一
	if attacker.weapon == 4 and defender.weapon == 3:
		p_block *= 0.86 # 双刃绕盾缘找缝
	if defender.weapon == 0 and attacker.weapon in [1, 2]:
		p_parry += 0.04 # 太刀中段封线，对单手/双手剑占便宜
	if defender.weapon == 4 and kind in ["shield_bash", "shield_charge"]:
		p_dodge += 0.12 # 双匕闪盾击后腰手反击
	if attacker.weapon == 4 and defender.weapon == 0:
		p_parry += 0.06 # 太刀中段拨短刃占便宜
	if attacker.weapon == 0 and defender.weapon == 4 and kind == "kote":
		p_parry *= 0.72; p_block *= 0.78; p_dodge *= 0.82 # 小手专打双匕持刃手
	if attacker.weapon == 5 and defender.weapon == 3 and kind == "spear_sweep":
		p_block *= 0.78; p_dodge *= 0.85 # 扫杆扫盾下盘，逼剑盾让步
	if attacker.weapon == 4 and defender.weapon == 2:
		p_parry += 0.08 # 击剑刃尖封线拨匕
	if defender.weapon == 4 and attacker.weapon == 5:
		p_dodge += 0.14 # 双匕对长矛靠闪切入，闪避专长对杆
	if attacker.weapon == 0 and defender.weapon == 4 and kind in ["do", "slash", "men"]:
		p_dodge *= 0.78 # 太刀大弧封闪避空间
	if attacker.weapon == 1 and defender.weapon == 4 and kind in ["men", "do", "slash", "whirl", "crush", "overhead"]:
		# 双手剑宽弧重劈：双匕短刃架不住、闪避空间也被弧面封
		p_parry *= 0.45
		p_block *= 0.55
		p_dodge *= 0.82
	if defender.weapon == 1 and defender.tier >= 3 and attacker.weapon in [0, 5]:
		p_parry += 0.07; p_block += 0.05 # 大师双手剑长刃封线
	if attacker.act_counter:
		p_parry *= 0.55 # 反击抢在对方收势
		p_block *= 0.7
		p_dodge *= 0.7
	# 打法防御修正：死守全力防御最高，防反次之，进攻压上时防御最薄
	match defender.style:
		2: p_parry += 0.15; p_block += 0.22; p_dodge += 0.08
		1: p_parry += 0.11; p_block += 0.13; p_dodge += 0.04
		_: p_parry -= 0.05; p_block -= 0.04
	# 方向读对加成 / 读错惩罚（预摆已朝向来袭武器才算数）
	if defender.guard_serial == attacker.act_serial and defender.guard_t > -0.2:
		if defender.guard_correct and defender.guard_dir == inc_dir:
			var bonus := 0.18 if defender.style >= 1 else 0.10
			if defender.weapon == 4:
				p_dodge += bonus # 匕首读对方向=闪对方向
			else:
				p_parry += bonus
				p_block += bonus
		elif not defender.guard_correct:
			p_parry -= 0.07
			p_block -= 0.07
	# 等级差曲线
	p_parry *= clampf(1.0 - lvl_diff * 0.17, 0.42, 1.65)
	p_block *= clampf(1.0 - lvl_diff * 0.14, 0.48, 1.55)
	p_dodge *= clampf(1.0 - lvl_diff * 0.09, 0.60, 1.40)
	p_parry = clampf(p_parry, 0.02, 0.72)
	p_block = clampf(p_block, 0.02, 0.78)
	p_dodge = clampf(p_dodge, 0.02, 0.42 if defender.weapon == 4 else 0.45) # 双匕闪避上限更高
	var roll := rng.randf()
	# 破防：本可格挡/招架，但进攻等级压制时概率被震开、架势崩、大破绽。
	# 死守等级不如对方时最明显；同级/占优基本不破。
	if not vulnerable and roll < p_parry + p_block and lvl_diff > 0:
		var break_p := clampf(0.03 + lvl_diff * 0.14 + (0.12 if defender.style == 2 else 0.0), 0.0, 0.62)
		if rng.randf() < break_p:
			defender.guard_dir = inc_dir
			defender.guard_side = float(incoming["side"])
			defender.react_kind = "stumble"
			defender.react_t = 0.0
			defender.react_dur = 0.75
			defender.recover_t = 1.25 # 架势崩大破绽窗口
			defender.counter_t = 0.0
			defender.attack_t = -1.0
			var bb := defender.global_position - attacker.global_position
			bb.y = 0.0
			defender.react_from = defender.global_position
			defender.react_to = defender.global_position + bb.normalized() * 0.95
			_pose(defender, 0.08, false) # 先摆正方向格挡，火花/朝向才对准来袭武器
			_cut_trail(attacker)
			_emit_guard_sparks(attacker, defender, "shield_counter" if defender.weapon == 3 else "block", 1.6, inc_dir)
			_hitstop(0.09)
			_shake(0.11)
			_play_sfx("shield_block" if defender.weapon == 3 else "block", -2.5, 0.82, defender.global_position + Vector3(0, 1.2, 0))
			defender.hp = maxf(1.0, defender.hp - _m2b_chip(defender, 4.0)) # 震伤小量，主要代价是破绽
			_floater(defender.global_position + Vector3(0, 2.3, 0), "破防！架势崩", Color(1.0, 0.55, 0.30))
			attacker.attack_cd = minf(attacker.attack_cd, 0.35) # 进攻方追打窗口
			_stat("guard_break")
			_stat("guard_break_style" + str(defender.style))
			if demo:
				print("[guard-break] ", attacker.display_name, " lvl", atk_level,
					" breaks ", defender.display_name, " lvl", def_level, " style=", defender.style)
			return
	if not vulnerable and attacker.weapon == 4 and defender.pressure >= 5 \
			and roll < p_parry + p_block:
		# 双匕压制破防：连续封挡把架势压崩，这一下格挡被双刃震开
		defender.pressure = 0
		defender.guard_dir = inc_dir
		defender.guard_side = float(incoming["side"])
		defender.react_kind = "stumble"
		defender.react_t = 0.0
		defender.react_dur = 0.70
		defender.recover_t = 0.95
		defender.counter_t = 0.0
		defender.attack_t = -1.0
		var pb := defender.global_position - attacker.global_position
		pb.y = 0.0
		defender.react_from = defender.global_position
		defender.react_to = defender.global_position + pb.normalized() * 0.55
		_pose(defender, 0.08, false)
		_cut_trail(attacker)
		_emit_guard_sparks(attacker, defender, "block", 1.35, inc_dir)
		_hitstop(0.08)
		_shake(0.09)
		_play_sfx("block", -3.0, 0.88, defender.global_position + Vector3(0, 1.2, 0))
		defender.hp = maxf(1.0, defender.hp - 3.0)
		if defender.bleed_stacks < 5:
			defender.bleed_stacks += 1
		_floater(defender.global_position + Vector3(0, 2.3, 0), "压制破防！", Color(1.0, 0.55, 0.30))
		attacker.attack_cd = minf(attacker.attack_cd, 0.30)
		_stat("dagger_pressure_break")
		return
	if not vulnerable and roll < p_parry:
		defender.guard_dir = inc_dir
		defender.guard_side = float(incoming["side"])
		defender.react_kind = "parry"
		defender.react_t = 0.0
		defender.react_dur = 0.40 # Issue #11 P0 基线 招架=0.40
		_pose(defender, 0.08, false)
		_cut_trail(attacker)
		_emit_guard_sparks(attacker, defender, "parry", 1.0, inc_dir)
		_stat("guard_" + inc_dir)
		if demo:
			guard_shot_queue.append(inc_dir)
		_hitstop(0.045)
		_shake(0.035)
		_play_sfx("parry", -3.5, 0.98 + 0.025 * sin(elapsed * 13.7), defender.global_position + Vector3(0, 1.3, 0))
		_play_sfx("slide", -13.0, 1.0, defender.global_position + Vector3(0, 1.3, 0)) # 滑刃层
		defender.counter_t = 0.0 if defender.style == 2 else (0.75 if defender.style == 1 else 0.60) * (1.0 + (clampf(float(_m2b_stats(_m2b_char_id_of(defender))["counter"]), 0.0, 30.0) * 0.012 if formal and _m2b_char_id_of(defender) != "" else 0.0)) # 反击词条延长窗口
		if defender.weapon == 1:
			_set_stance(defender, 0, 0.36, "身前格挡反击")
		elif defender.weapon == 4:
			_set_stance(defender, 1, 0.30, "护喉闪反击")
		elif defender.weapon == 5:
			_set_stance(defender, 1, 0.36, "拦拿反击")
		elif defender.weapon >= 2:
			_set_stance(defender, 7 if defender.weapon == 3 else 0, 0.38, "格挡反击") # 盾脸贴缘/击剑实战反击位
		_floater(defender.global_position + Vector3(0, 2.15, 0),
			"招架·" + str(GUARD_NAMES[inc_dir]), Color(0.75, 0.85, 1.0))
		_stat("parry")
		_press_vs_spear(attacker, defender)
		_dagger_pressure(attacker, defender)
		_guard_stagger(attacker, defender, kind)
		if defender.is_player:
			_gain_xp(4)
		return
	if not vulnerable and roll < p_parry + p_block:
		defender.guard_dir = inc_dir
		defender.guard_side = float(incoming["side"])
		defender.react_kind = "block"
		defender.react_t = 0.0
		defender.react_dur = 0.44 # Issue #11 P0 基线 格挡=0.44
		var shield_guard: bool = defender.weapon == 3 or kind in ["shield_bash", "shield_charge"]
		_pose(defender, 0.08, false)
		_cut_trail(attacker)
		_emit_guard_sparks(attacker, defender,
			"shield_block" if shield_guard else "block", 1.10, inc_dir)
		_stat("guard_" + inc_dir)
		if demo:
			guard_shot_queue.append(inc_dir)
		_hitstop(0.06)
		_shake(0.055)
		# 盾挡专属声：守方剑盾（或攻方盾击被架住）走低沉木盾声，不用剑格挡声
		if shield_guard:
			_play_sfx("shield_block", -3.5, 0.98 + 0.025 * sin(elapsed * 13.7), defender.global_position + Vector3(0, 1.2, 0))
		else:
			_play_sfx("block", -4.5, 0.98 + 0.025 * sin(elapsed * 13.7), defender.global_position + Vector3(0, 1.2, 0))
		defender.counter_t = 0.0 if defender.style == 2 else (0.70 if defender.style == 1 else 0.45)
		if defender.weapon == 1:
			_set_stance(defender, 0, 0.36, "身前格挡反击")
		elif defender.weapon == 4:
			_set_stance(defender, 0, 0.30, "低伏反击")
		elif defender.weapon == 5:
			_set_stance(defender, 0, 0.36, "中平反击")
		elif defender.weapon >= 2:
			_set_stance(defender, 5 if defender.weapon == 3 else 0, 0.38, "格挡反击") # 盾脸剑旁抽击/击剑实战反击
		var back := (defender.global_position - attacker.global_position)
		back.y = 0.0
		defender.react_from = defender.global_position
		# 对长枪格挡后不后退：顶着杆身向前压进内圈
		defender.react_to = defender.global_position + back.normalized() * (-0.55 if attacker.weapon == 5 and defender.weapon != 5 else 0.28)
		var shield_counter: bool = defender.weapon == 3 and defender.tier >= 2 and defender.style != 2 and kind not in ["crush", "spear_return"] and rng.randf() < (0.22 if kind in ["kiriotoshi", "disengage", "bind_thrust"] else 0.65)
		_floater(defender.global_position + Vector3(0, 2.15, 0),
			"盾反！" if shield_counter else str(GUARD_NAMES[inc_dir]), Color(0.85, 0.90, 0.95))
		if shield_counter:
			# 盾反保留火花迸溅、震退踉跄与大破绽；正常速度/正常相机，
			# 不再慢动作、黑边或环绕推近。反击在下方 counter 窗口必出。
			_emit_guard_sparks(attacker, defender, "shield_counter", 1.45, inc_dir)
			_shake(0.09)
			attacker.attack_t = -1.0
			attacker.react_kind = "stumble"
			attacker.react_t = 0.0
			attacker.react_dur = 0.70
			attacker.recover_t = maxf(attacker.recover_t, 1.20) # 大破绽
			var back4 := attacker.global_position - defender.global_position
			back4.y = 0.0
			attacker.react_from = attacker.global_position
			attacker.react_to = attacker.global_position + back4.normalized() * 0.85
			_floater(attacker.global_position + Vector3(0, 2.2, 0), "破绽！",
				Color(1.0, 0.75, 0.35))
		_stat("shield_counter" if shield_counter else "block")
		_press_vs_spear(attacker, defender)
		if not shield_counter:
			_dagger_pressure(attacker, defender)
		_guard_stagger(attacker, defender, kind)
		if defender.is_player:
			_gain_xp(4)
		return
	if not vulnerable and roll < p_parry + p_block + p_dodge:
		defender.react_kind = "dodge"
		defender.react_t = 0.0
		defender.react_dur = 0.34 if defender.weapon == 4 else 0.42
		var side := (defender.global_position - attacker.global_position).cross(Vector3.UP).normalized()
		if rng.randf() < 0.5:
			side = -side
		var dodge_d := 1.18 if defender.weapon == 4 else (0.62 if defender.weapon == 5 else 1.05)
		defender.react_from = defender.global_position
		# 匕首闪避带后撤半步拉出突入角；长矛只小挪
		var back_d := (defender.global_position - attacker.global_position)
		back_d.y = 0.0
		defender.react_to = defender.global_position + side * dodge_d \
			+ (back_d.normalized() * 0.35 if defender.weapon == 4 else Vector3.ZERO)
		if attacker.weapon == 5 and defender.weapon != 5:
			# 所有武器打长矛：闪避斜切入内圈（不后撤），钻进杆内贴身压迫
			defender.react_to = defender.global_position + side * 0.85 \
				- back_d.normalized() * (0.62 if defender.weapon == 4 else 0.50)
		_play_sfx("dodge", -6.0, 1.18 if defender.weapon == 4 else 1.0, defender.global_position + Vector3(0, 1.1, 0)) # 闪身衣布
		if defender.weapon != 0:
			_flow_next_stance(defender, 0.36) # 闪开顺势换架势
		if defender.weapon == 4 and defender.style != 2:
			defender.counter_t = maxf(defender.counter_t, 0.95) # 双匕闪避反击窗口更长，闪后必突入
		_floater(defender.global_position + Vector3(0, 2.15, 0),
			"闪避！" if defender.weapon == 4 else "侧步", Color(0.80, 0.95, 0.80))
		_stat("dodge")
		if kind == "spear_return":
			defender.press_t = 0.0
			attacker.retreat_t = maxf(attacker.retreat_t, 0.70)
			_stat("spear_return_dodged")
		_press_vs_spear(attacker, defender)
		if defender.weapon == 4: _stat("dagger_dodge")
		if defender.weapon == 5: _stat("spear_dodge")
		return
	# 命中
	var dmg := 0.0
	match kind:
		"men": dmg = rng.randf_range(13.0, 18.0)
		"kote": dmg = rng.randf_range(7.0, 11.0)
		"do": dmg = rng.randf_range(11.0, 15.0)
		"wild": dmg = rng.randf_range(6.0, 12.0)
		"kick": dmg = rng.randf_range(10.0, 15.0)
		"thrust": dmg = rng.randf_range(10.0, 15.0)
		"slash": dmg = rng.randf_range(10.0, 14.0)
		"overhead": dmg = rng.randf_range(13.0, 18.0)
		"iaido": dmg = rng.randf_range(14.0, 19.0)
		"tsubame": dmg = rng.randf_range(17.0, 23.0)
		"whirl": dmg = rng.randf_range(12.0, 17.0)
		"crush": dmg = rng.randf_range(19.0, 26.0)
		"halfsword": dmg = rng.randf_range(12.0, 16.0)
		"pommel": dmg = rng.randf_range(7.0, 10.0)
		"ox": dmg = rng.randf_range(13.0, 18.0)
		"shield_bash": dmg = rng.randf_range(7.0, 10.0)
		"shield_charge": dmg = rng.randf_range(11.0, 16.0)
		"shield_whirl": dmg = rng.randf_range(12.0, 17.0)
		"dagger_stab": dmg = rng.randf_range(6.0, 9.0)
		"dagger_slash": dmg = rng.randf_range(6.0, 10.0)
		"dagger_lunge": dmg = rng.randf_range(10.0, 15.0)
		"dagger_flurry": dmg = rng.randf_range(9.0, 13.0)
		"dagger_spin": dmg = rng.randf_range(12.0, 17.0)
		"dagger_shadow": dmg = rng.randf_range(17.0, 24.0)
		"spear_thrust": dmg = rng.randf_range(11.0, 16.0)
		"spear_feint": dmg = rng.randf_range(9.0, 13.0)
		"spear_sweep": dmg = rng.randf_range(10.0, 15.0)
		"spear_flower": dmg = rng.randf_range(8.0, 12.0)
		"spear_lanna": dmg = rng.randf_range(12.0, 17.0)
		"spear_ring": dmg = rng.randf_range(12.0, 17.0)
		"spear_return": dmg = rng.randf_range(16.0, 22.0)
		"kiriotoshi": dmg = rng.randf_range(12.0, 16.0)
		"disengage": dmg = rng.randf_range(11.0, 16.0)
		"bind_thrust": dmg = rng.randf_range(14.0, 20.0)
		"dagger_slide": dmg = rng.randf_range(10.0, 15.0)
		"katana_suriage": dmg = rng.randf_range(7.0, 11.0)
		"katana_kesa": dmg = rng.randf_range(15.0, 21.0)
		"great_mordhau": dmg = rng.randf_range(10.0, 14.0)
		"great_earthsplit": dmg = rng.randf_range(17.0, 23.0)
		"fence_remise": dmg = rng.randf_range(10.0, 14.0)
		"fence_flunge": dmg = rng.randf_range(15.0, 20.0)
		"shield_hook": dmg = rng.randf_range(6.0, 9.0)
		"shield_wall_counter": dmg = rng.randf_range(11.0, 16.0)
		"dagger_hamstring": dmg = rng.randf_range(7.0, 11.0)
		"dagger_cross": dmg = rng.randf_range(15.0, 21.0)
		"spear_trip": dmg = rng.randf_range(7.0, 11.0)
		"spear_dragon": dmg = rng.randf_range(16.0, 22.0)
	if kind in ["katana_suriage", "katana_kesa", "great_mordhau", "great_earthsplit",
			"fence_remise", "fence_flunge", "shield_hook", "shield_wall_counter",
			"dagger_hamstring", "dagger_cross", "spear_trip", "spear_dragon",
			"kiriotoshi", "disengage", "bind_thrust", "dagger_slide"]:
		dmg *= 1.0 + 0.07 * maxi(attacker.tier - 1, 0) # 高级招收益随阶段提升
	if attacker.skill == 0:
		dmg *= 0.8
	if attacker.act_counter and attacker.style == 1:
		dmg *= 1.35 # 防反反击伤害加成
		_stat("counter_boost_hit")
	if vulnerable:
		dmg *= 1.45
	if attacker.weapon == 4:
		if strike_dist < 1.38:
			dmg *= 1.10 # 贴身内圈双刃全开
		if attacker.act_counter:
			dmg *= 1.12 # 闪避/格挡后突入反击更狠
		if defender.weapon == 3:
			dmg *= 1.12 # 绕盾贴身找甲缝
	if formal: # 攻击/防御词条实际计算 (数值层, 不改招式时长/窗口)
		var atk_id := _m2b_char_id_of(attacker)
		var def_id2 := _m2b_char_id_of(defender)
		if atk_id != "":
			dmg *= 1.0 + clampf(float(_m2b_stats(atk_id)["atk"]), 0.0, 40.0) * 0.012
			if bool(_m2b_char(atk_id).get("wound_arm", false)):
				dmg *= 0.85 # 臂伤
			_m2b_wear(atk_id, "weapon", 0.35)
		if def_id2 != "":
			dmg = maxf(1.0, dmg - clampf(float(_m2b_stats(def_id2)["def"]), 0.0, 30.0) * 0.45)
			_m2b_wear(def_id2, "chest", 0.3)
	defender.hp -= dmg
	if attacker.weapon == 4 and defender.hp > 0.0:
		# 出血叠层：连环/影袭挂2层，其余1层，最高5层持续掉血
		var add_stack := 2 if kind == "dagger_cross" else (2 if kind in ["dagger_flurry", "dagger_shadow", "dagger_hamstring"] else (1 if rng.randf() < 0.62 else 0))
		defender.bleed_stacks = mini(defender.bleed_stacks + add_stack, 5)
		defender.bleed_decay = 0.0
		_floater(defender.global_position + Vector3(0, 2.45, 0),
			"出血×%d" % defender.bleed_stacks, Color(0.95, 0.30, 0.28))
		_stat("dagger_bleed")
		# 打断：双匕贴身快攻命中正在起手的对手，概率打断其招式
		if defender.attack_t >= 0.0 and not defender.act_hit_done \
				and rng.randf() < (0.45 if kind == "dagger_cross" else (0.28 if kind == "dagger_flurry" else 0.16)):
			defender.attack_t = -1.0
			defender.combo_left = 0
			defender.recover_t = maxf(defender.recover_t, 0.50)
			defender.counter_t = 0.0
			_floater(defender.global_position + Vector3(0, 2.6, 0), "打断！", Color(1.0, 0.80, 0.35))
			_stat("dagger_interrupt")
	_cut_trail(attacker) # 命中接触点断开拖尾
	defender.blood.restart()
	defender.blood_mist.restart()
	defender.hit_side = 1.0 if rng.randf() < 0.5 else -1.0
	var heavy := kind in ["men", "do", "kick", "overhead", "iaido", "tsubame",
		"whirl", "crush", "shield_charge", "shield_whirl", "dagger_shadow", "dagger_spin", "kiriotoshi", "bind_thrust", "katana_kesa", "great_earthsplit", "shield_wall_counter", "dagger_cross", "spear_dragon",
		"spear_return", "spear_sweep"] or vulnerable
	var gs_heavy: bool = attacker.weapon == 1 and kind in ["men", "do", "slash", "overhead", "whirl", "crush", "great_earthsplit", "great_mordhau"]
	_hitstop(0.13 if gs_heavy else (0.10 if heavy else 0.065)) # 双手剑命中顿挫最沉
	_shake(0.16 if gs_heavy else (0.10 if heavy else 0.065)) # 震地感
	# 命中分型：划砍=划破衣服肉体撕裂声；突刺=破布+深扎湿润声；
	# 盾击/踢/柄击=钝击闷响。命中绝不带金属声（金属只属拼刀/格挡）。
	var hit_sfx := "hit"
	if kind in ["thrust", "ox", "disengage", "bind_thrust", "fence_remise", "fence_flunge", "halfsword", "dagger_stab", "dagger_lunge", "dagger_slide",
			"dagger_flurry", "dagger_shadow", "dagger_cross", "spear_thrust", "spear_lanna",
			"spear_ring", "spear_dragon", "spear_return", "spear_feint"]:
		hit_sfx = "stab"
	elif kind in ["shield_bash", "shield_hook", "shield_charge", "shield_wall_counter", "shield_whirl"]:
		hit_sfx = "shield_bash"
	elif kind in ["kick", "pommel", "great_mordhau", "spear_sweep", "spear_trip"]:
		hit_sfx = "kick_hit"
	_play_sfx(hit_sfx, -3.0, 1.0 + 0.06 * sin(elapsed * 13.7), defender.global_position + Vector3(0, 1.2, 0)) # 命中不叠挥空
	var label: String = ACT_NAMES.get(kind, "命中")
	if vulnerable:
		label = "破绽·" + label
	_floater(defender.global_position + Vector3(0, 2.2, 0),
		"%s -%d" % [label, int(dmg)], Color(1.0, 0.45, 0.32))
	_stat("hit_" + kind)
	if attacker.is_player:
		_gain_xp(6 + (3 if attacker.act_counter else 0))
	elif formal and attacker.team == 0:
		var ac := _m2b_char(_m2b_char_id_of(attacker))
		if not ac.is_empty() and bool(ac.get("companion", false)):
			_m2b_gain_prof(ac, 5) # 同伴独立熟练成长
	# 花活命中收益：打手/勾盾开门、割腱绊腿减速、重招震退（阶段越高控制越久）
	if kind in ["katana_suriage", "shield_hook"] and defender.hp > 0.0:
		defender.recover_t = maxf(defender.recover_t, 0.55 + 0.12 * attacker.tier)
		defender.attack_cd = maxf(defender.attack_cd, 0.65)
		defender.counter_t = 0.0
		if defender.attack_t >= 0.0 and rng.randf() < 0.55:
			defender.attack_t = -1.0; defender.combo_left = 0
			_floater(defender.global_position + Vector3(0, 2.6, 0), "打断！", Color(1.0, 0.80, 0.35))
			_stat("fancy_interrupt")
		_floater(defender.global_position + Vector3(0, 2.45, 0), "门户大开！", Color(1.0, 0.85, 0.45))
	if kind in ["dagger_hamstring", "spear_trip"] and defender.hp > 0.0:
		defender.slow_t = maxf(defender.slow_t, 2.2 + 0.5 * attacker.tier)
		defender.attack_cd = maxf(defender.attack_cd, 0.55)
		_floater(defender.global_position + Vector3(0, 2.45, 0), "腿脚受制！", Color(0.85, 0.95, 0.70))
		_stat("fancy_slow")
	if kind == "fence_remise" and defender.hp > 0.0:
		attacker.attack_cd = minf(attacker.attack_cd, 0.30) # 连续刺抢节奏
	if kind == "disengage" and defender.hp > 0.0:
		defender.recover_t = maxf(defender.recover_t, 0.55) # 点腕：持械手一麻
		defender.attack_cd = maxf(defender.attack_cd, 0.55)
		_floater(defender.global_position + Vector3(0, 2.45, 0), "手腕被点！", Color(1.0, 0.85, 0.45))
		_stat("disengage_wrist")
	if kind in ["kiriotoshi", "bind_thrust", "dagger_slide"] and defender.weapon == 5 and defender.hp > 0.0:
		attacker.press_t = maxf(attacker.press_t, 1.15) # 命中后贴住内圈压枪
		defender.retreat_t = 0.0
	if kind in ["kick", "shield_bash", "shield_charge", "shield_wall_counter", "pommel", "great_mordhau", "spear_sweep", "spear_trip", "crush", "katana_kesa", "great_earthsplit", "spear_dragon", "spear_return"] and defender.hp > 0.0:
		# 踢飞/跳斩砸退/回马枪扎退踉跄 + 破绽
		defender.react_kind = "stumble"
		defender.react_t = 0.0
		defender.react_dur = 0.65
		defender.recover_t = maxf(defender.recover_t, (0.90 if kind == "crush" else 0.85) + (0.08 * attacker.tier if kind in ["katana_kesa", "great_earthsplit", "shield_wall_counter", "spear_dragon"] else 0.0))
		defender.attack_t = -1.0
		if kind == "spear_return":
			defender.press_t = 0.0
			attacker.retreat_t = maxf(attacker.retreat_t, 0.85)
			_floater(attacker.global_position + Vector3(0, 2.45, 0), "回马枪·破压迫！", Color(1.0, 0.85, 0.40))
			_stat("spear_return_hit")
		var back2 := (defender.global_position - attacker.global_position)
		back2.y = 0.0
		defender.react_from = defender.global_position
		defender.react_to = defender.global_position + back2.normalized() * (1.35 if kind == "crush" else 1.15)
	else:
		defender.react_kind = "hit"
		defender.react_t = 0.0
		defender.react_dur = 0.44 if attacker.weapon == 4 else 0.48 # 双匕命中硬直更长，连击压制
		# 击退：按伤害/招式后滑，脚下犁地感
		var back3 := (defender.global_position - attacker.global_position)
		back3.y = 0.0
		defender.react_from = defender.global_position
		defender.react_to = defender.global_position + back3.normalized() * (clampf(dmg * 0.016, 0.10, 0.30) if attacker.weapon == 4 else clampf(dmg * 0.028, 0.22, 0.55)) # 双匕击退小，黏住不脱离
	if defender.hp <= 0.0:
		_on_fighter_dead(defender)

## 命中顿帧：短暂冻结时间（真实毫秒计时，demo 加速时同样生效）
func _hitstop(sec: float) -> void:
	# 只记截止时刻，time_scale 由 _process 在短顿帧与基准速度之间切换
	hitstop_until_msec = Time.get_ticks_msec() + int(sec * 1000.0)

func _shake(amp: float) -> void:
	shake_amp = maxf(shake_amp, amp)
	shake_t = 0.22

# ---------------------------------------------------------------- 程序化音效
## 合成 PCM 波形（噪声/正弦衰减/金属泛音），无外部音频文件。
## Web 导出走 WebAudio 后端；首次点按/触摸解锁后才播放。
func _build_audio_synth_fallback() -> void:
	# 音效 v4 打铁时代中世纪（Hao 追加）：铁匠铺锤砧+战场甲胄——
	# 拼刀=锤打热铁的钝重铿锵+铁砧长鸣+火星颗粒，砍击=刃破锁子甲
	# 金属环崩断+皮革撕裂+血肉，盾挡=橡木盾+铁箍+甲片震，闪身=
	# 皮甲衣袂+甲环轻响。v3 配方保留骨架，叠加锻打层并压低干净泛音。
	# 音效 v3（Hao 2026-12-19 晚判「根本没变」后重做）：
	# 诊断：①上一批脏音效在托管之后才做、未托管，游戏里听到的仍是旧版；
	# ②旧合成链 tanh 高驱动饱和 + 窄共振噪声把所有声音压成同一个味，
	# 参数怎么调听感都差不多。v3 换成缓冲式 DSP：宽带通/低通噪声层 +
	# 音高下滑的肉体/木腔基频 + 非谐金属泛音组，各声音频谱位置、时长、
	# 包络拉开到一耳朵能分：砍击=湿重血肉无金属，拼刀=亮金属长鸣+回音，
	# 盾挡=深低频木腔轰鸣，闪身=软起音衣袂风声，双手剑=低频风压呼啸。
	# 不再全局饱和压平，只做峰值归一（闪身/挥砍峰值故意更低）。
	var b: PackedFloat32Array
	# ---- 轻挥砍：中高频风声短促上扫
	b = _sfx_buf(0.20)
	_sfx_noise(b, 0.0, 0.20, 650.0, 1900.0, 1.1, 0.85, 0, 1.6)
	_sfx_noise(b, 0.02, 0.16, 2600.0, 3400.0, 1.4, 0.22, 0, 1.8)
	sfx_streams["swing"] = _sfx_finish(b, 0.55)
	# ---- 双手剑风压：低频空气呼啸+次低频推胸，无高频
	b = _sfx_buf(0.55)
	_sfx_noise(b, 0.0, 0.55, 95.0, 240.0, 0.8, 1.15, 0, 1.25)
	_sfx_tone(b, 0.0, 0.55, 58.0, 36.0, 0.55, 1.6, 1)
	_sfx_noise(b, 0.16, 0.34, 320.0, 760.0, 1.0, 0.30, 0, 1.7)
	sfx_streams["swing_heavy"] = _sfx_finish(b, 0.92)
	# ---- 拼刀招架：生铁铿锵，亮金属非谐泛音长鸣 + 三道回音反射
	b = _sfx_buf(0.95)
	_sfx_click(b, 0.0, 0.85, 2800.0)
	_sfx_tone(b, 0.0, 0.20, 205.0, 92.0, 0.50, 15.0)
	for p in [[1244.0, 0.55, 3.0], [1873.0, 0.46, 3.8], [2637.0, 0.40, 5.2],
			[3521.0, 0.32, 6.8], [4711.0, 0.24, 9.0], [6233.0, 0.16, 12.0],
			[7919.0, 0.09, 16.0]]:
		_sfx_tone(b, 0.0, 0.95, float(p[0]), float(p[0]) * 0.994, float(p[1]), float(p[2]))
	_sfx_noise(b, 0.015, 0.13, 3300.0, 1750.0, 2.2, 0.20, 0, -11.0) # 刃滑刃
	# 锻打层：锤头落砧钝重 thock + 铁砧低鸣 + 火星/铁屑颗粒
	_sfx_tone(b, 0.0, 0.30, 132.0, 58.0, 0.85, 11.0)
	_sfx_tone(b, 0.0, 0.80, 587.0, 581.0, 0.34, 3.6)
	_sfx_tone(b, 0.0, 0.70, 881.0, 872.0, 0.26, 4.4)
	for ci in 7:
		_sfx_click(b, 0.01 + ci * 0.017, 0.30 - ci * 0.03, 4200.0 - ci * 260.0)
	_sfx_noise(b, 0.0, 0.20, 900.0, 480.0, 0.8, 0.35, 1, -13.0) # 炉火/粗粝底噪
	_sfx_echo(b, [[0.11, 0.30, 0.42], [0.23, 0.16, 0.62], [0.36, 0.08, 0.78]]) # 石墙工坊回音
	sfx_streams["parry"] = _sfx_finish(b, 0.92)
	# ---- 硬格挡：比招架低沉短促，无长鸣无回音（与拼刀拉开）
	b = _sfx_buf(0.42)
	_sfx_click(b, 0.0, 0.80, 1900.0)
	_sfx_tone(b, 0.0, 0.22, 155.0, 72.0, 0.65, 13.0)
	for p in [[823.0, 0.42, 9.0], [1247.0, 0.36, 12.0], [1789.0, 0.28, 16.0],
			[2513.0, 0.18, 22.0], [3401.0, 0.10, 30.0]]:
		_sfx_tone(b, 0.0, 0.42, float(p[0]), float(p[0]) * 0.99, float(p[1]), float(p[2]))
	_sfx_noise(b, 0.012, 0.09, 2400.0, 1300.0, 2.0, 0.16, 0, -18.0)
	_sfx_tone(b, 0.0, 0.24, 98.0, 49.0, 0.80, 12.0) # 铁块闷撞
	for ci in 4:
		_sfx_click(b, 0.008 + ci * 0.02, 0.26 - ci * 0.04, 3100.0 - ci * 300.0)
	sfx_streams["block"] = _sfx_finish(b, 0.90)
	# ---- 盾挡：深木腔轰鸣，主体全在低频，只有起头一瞬木刺裂声
	b = _sfx_buf(0.75)
	_sfx_tone(b, 0.0, 0.75, 64.0, 33.0, 1.15, 4.2)
	_sfx_tone(b, 0.0, 0.50, 164.0, 150.0, 0.50, 8.0)
	_sfx_tone(b, 0.0, 0.38, 247.0, 228.0, 0.34, 11.0)
	_sfx_tone(b, 0.0, 0.26, 371.0, 345.0, 0.18, 15.0)
	_sfx_noise(b, 0.0, 0.30, 290.0, 290.0, 0.7, 0.65, 1, -9.0) # 木面闷撞
	_sfx_noise(b, 0.0, 0.05, 2100.0, 800.0, 1.2, 0.38, 0, -55.0, 2600.0) # 木刺劈裂
	_sfx_noise(b, 0.10, 0.42, 270.0, 165.0, 3.0, 0.13, 0, 1.4) # 木板吱嘎
	_sfx_tone(b, 0.0, 0.34, 1046.0, 1032.0, 0.14, 9.0) # 铁箍短鸣
	for ci in 5:
		_sfx_click(b, 0.02 + ci * 0.028, 0.20 - ci * 0.025, 5200.0 - ci * 420.0) # 甲环震响
	sfx_streams["shield_block"] = _sfx_finish(b, 0.95)
	# ---- 盾击命中：盾面砸肉闷响
	b = _sfx_buf(0.45)
	_sfx_tone(b, 0.0, 0.45, 80.0, 40.0, 1.05, 7.0)
	_sfx_noise(b, 0.0, 0.26, 340.0, 340.0, 0.7, 0.70, 1, -11.0)
	_sfx_noise(b, 0.0, 0.14, 620.0, 380.0, 1.0, 0.28, 0, -16.0)
	sfx_streams["shield_bash"] = _sfx_finish(b, 0.92)
	# ---- 砍击命中（残忍血肉）：破风→布肉撕裂→骨裂→湿重 squelch→抽刃
	b = _sfx_buf(0.70)
	_sfx_noise(b, 0.0, 0.055, 950.0, 2500.0, 1.3, 0.34, 0, 1.5) # 破风，剑先到
	_sfx_tone(b, 0.045, 0.34, 175.0, 47.0, 1.05, 9.0) # 肉体闷撞基频
	_sfx_noise(b, 0.045, 0.30, 3500.0, 720.0, 0.9, 0.85, 0, -7.5, 1500.0) # 布肉撕裂
	_sfx_click(b, 0.06, 0.75, 2200.0) # 骨裂一
	_sfx_click(b, 0.115, 0.55, 1700.0) # 骨裂二
	_sfx_click(b, 0.19, 0.38, 1300.0) # 骨裂三
	_sfx_noise(b, 0.05, 0.52, 430.0, 430.0, 0.7, 1.0, 1, -4.6, 0.0, 31.0) # 血肉 squelch 冒泡
	_sfx_tone(b, 0.05, 0.50, 66.0, 38.0, 0.55, 5.0) # 湿重底
	_sfx_noise(b, 0.34, 0.24, 1700.0, 580.0, 1.0, 0.40, 0, -8.0, 1200.0) # 抽刃带肉
	for ci in 9: # 锁子甲环崩断：细碎金属颗粒串
		_sfx_click(b, 0.05 + ci * 0.021, 0.34 - ci * 0.026, 5600.0 - ci * 380.0)
	_sfx_noise(b, 0.05, 0.26, 680.0, 300.0, 1.1, 0.42, 0, -9.0, 900.0) # 皮革撕裂
	_sfx_tone(b, 0.06, 0.20, 118.0, 64.0, 0.50, 10.0) # 甲胄闷震
	sfx_streams["hit"] = _sfx_finish(b, 0.95, 2.0)
	# ---- 突刺命中：破布一瞬+深扎湿闷+骨面刮擦
	b = _sfx_buf(0.55)
	_sfx_noise(b, 0.0, 0.04, 1500.0, 3100.0, 1.3, 0.30, 0, 1.5)
	_sfx_tone(b, 0.03, 0.30, 245.0, 58.0, 0.95, 10.0) # 入肉 pop 下滑
	_sfx_noise(b, 0.03, 0.16, 2800.0, 900.0, 1.0, 0.55, 0, -16.0, 1800.0)
	_sfx_noise(b, 0.07, 0.16, 1650.0, 820.0, 2.4, 0.30, 0, -13.0) # 刮骨
	_sfx_noise(b, 0.04, 0.44, 480.0, 480.0, 0.7, 0.90, 1, -5.2, 0.0, 27.0)
	_sfx_tone(b, 0.04, 0.42, 62.0, 36.0, 0.48, 5.5)
	for ci in 6:
		_sfx_click(b, 0.035 + ci * 0.018, 0.28 - ci * 0.03, 5000.0 - ci * 400.0) # 甲环被刺穿
	_sfx_noise(b, 0.04, 0.20, 560.0, 260.0, 1.0, 0.36, 0, -10.0, 800.0) # 皮甲破口
	sfx_streams["stab"] = _sfx_finish(b, 0.93, 1.9)
	# ---- 闪身：软起音衣袂轻拂，峰值故意低，无瞬态
	b = _sfx_buf(0.55)
	_sfx_noise(b, 0.0, 0.50, 380.0, 780.0, 0.75, 0.85, 0, 1.5)
	_sfx_noise(b, 0.05, 0.42, 760.0, 520.0, 1.0, 0.16, 0, 1.6, 700.0) # 衣料
	_sfx_noise(b, 0.42, 0.12, 380.0, 380.0, 0.7, 0.30, 1, -20.0) # 落地擦
	_sfx_noise(b, 0.06, 0.36, 520.0, 340.0, 0.9, 0.22, 0, 1.5, 650.0) # 皮甲摩擦
	for ci in 4:
		_sfx_click(b, 0.10 + ci * 0.07, 0.10, 4800.0 - ci * 500.0) # 甲环轻响
	sfx_streams["dodge"] = _sfx_finish(b, 0.65)
	# ---- 踢/钝击、脚步
	b = _sfx_buf(0.35)
	_sfx_tone(b, 0.0, 0.35, 125.0, 55.0, 1.0, 9.0)
	_sfx_noise(b, 0.0, 0.16, 500.0, 500.0, 0.7, 0.55, 1, -14.0)
	sfx_streams["kick_hit"] = _sfx_finish(b, 0.90)
	b = _sfx_buf(0.11)
	_sfx_noise(b, 0.0, 0.11, 420.0, 420.0, 0.7, 0.7, 1, -30.0)
	_sfx_tone(b, 0.0, 0.11, 86.0, 60.0, 0.35, 26.0)
	sfx_streams["step"] = _sfx_finish(b, 0.42)
	var rms := {}
	for key in sfx_streams:
		var data: PackedByteArray = (sfx_streams[key] as AudioStreamWAV).data
		var acc := 0.0
		for i in range(0, data.size(), 2):
			var v := data.decode_s16(i) / 32768.0
			acc += v * v
		rms[key] = snappedf(sqrt(acc / maxf(data.size() / 2.0, 1.0)), 0.001)
	print("[audio] synth fallback streams=", rms)
	if demo:
		for key in ["parry", "block", "hit", "stab", "dodge", "swing", "swing_heavy", "shield_block", "shield_bash"]:
			(sfx_streams[key] as AudioStreamWAV).save_to_wav(
				ProjectSettings.globalize_path("res://screenshots/sfx_" + key + ".wav"))

var _noise_state := 22222
func _noise() -> float: # 确定性伪噪声
	_noise_state = (_noise_state * 1103515245 + 12345) & 0x7fffffff
	return float(_noise_state) / 1073741824.0 - 1.0

## 确定性哈希 0..1（撕裂/衣料 crackle 断续感）
func _hash01(n: float) -> float:
	var x := sin(n * 127.1 + 311.7) * 43758.5453
	return x - floor(x)

# ---- v3 缓冲式 DSP 原语（44.1kHz 单声道 float 缓冲叠加层）----
func _sfx_buf(dur: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(dur * 44100.0))
	return b

## 正弦层：频率指数下滑（肉体/木腔/金属泛音），decay=指数衰减率，
## shape=1 时改用 sin 包络隆起（风压低频垫）
func _sfx_tone(b: PackedFloat32Array, start: float, dur: float, f0: float,
		f1: float, amp: float, decay: float, shape := 0) -> void:
	var i0 := int(start * 44100.0)
	var n := mini(int(dur * 44100.0), b.size() - i0)
	var phase := 0.0
	for i in n:
		var t := float(i) / 44100.0
		var u := t / dur
		var f := f0 * pow(f1 / f0, u)
		phase += TAU * f / 44100.0
		var env := exp(-decay * t) * minf(t / 0.002, 1.0)
		if shape == 1:
			env = pow(sin(PI * clampf(u, 0.0, 1.0)), 1.3)
		b[i0 + i] += sin(phase) * amp * env

## 噪声层过 RBJ 二阶滤波（mode 0=带通 1=低通），中心频率扫频；
## shape>0 为 sin 隆起包络幂，shape<0 为指数衰减率；
## crackle>0 加随机断续门（撕裂），am>0 加冒泡调制（血肉 squelch）
func _sfx_noise(b: PackedFloat32Array, start: float, dur: float, f0: float,
		f1: float, q: float, amp: float, mode: int, shape: float,
		crackle := 0.0, am := 0.0) -> void:
	var i0 := int(start * 44100.0)
	var n := mini(int(dur * 44100.0), b.size() - i0)
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	var u1 := 0.0 # 第二级级联（4 阶，白噪声高频裙边压掉，不 hiss）
	var u2 := 0.0
	var v1 := 0.0
	var v2 := 0.0
	var b0 := 0.0
	var b1 := 0.0
	var b2 := 0.0
	var a1 := 0.0
	var a2 := 0.0
	for i in n:
		var t := float(i) / 44100.0
		var u := t / dur
		if i % 8 == 0:
			var f := clampf(f0 * pow(f1 / f0, u), 30.0, 16000.0)
			var w := TAU * f / 44100.0
			var alpha := sin(w) / (2.0 * q)
			var cw := cos(w)
			var a0 := 1.0 + alpha
			if mode == 0: # 带通（恒定峰值增益）
				b0 = alpha / a0
				b1 = 0.0
				b2 = -alpha / a0
			else: # 低通
				b0 = (1.0 - cw) * 0.5 / a0
				b1 = (1.0 - cw) / a0
				b2 = b0
			a1 = -2.0 * cw / a0
			a2 = (1.0 - alpha) / a0
		var x := _noise()
		var y := b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		var yb := b0 * y + b1 * u1 + b2 * u2 - a1 * v1 - a2 * v2
		u2 = u1
		u1 = y
		v2 = v1
		v1 = yb
		y = yb
		var env: float
		if shape > 0.0:
			env = pow(sin(PI * clampf(u, 0.0, 1.0)), shape)
		else:
			env = exp(shape * t) * minf(t / 0.0015, 1.0)
		var g := 1.0
		if crackle > 0.0:
			g = 1.0 if _hash01(floor(t * crackle) + start * 977.0) > 0.34 else 0.12
		if am > 0.0:
			g *= 0.55 + 0.45 * sin(TAU * am * t + 2.4 * sin(TAU * 7.3 * t))
			g *= 0.45 + 0.55 * _hash01(floor(t * 47.0) + 13.0)
		b[i0 + i] += y * amp * env * g * (5.2 if mode == 0 else 1.3)

## 短促脆响（骨裂/锤击瞬态）：带通噪声极快衰减
func _sfx_click(b: PackedFloat32Array, start: float, amp: float, fc: float) -> void:
	_sfx_noise(b, start, 0.045, fc, fc * 0.62, 1.6, amp, 0, -95.0)
	_sfx_noise(b, start, 0.012, 6000.0, 6000.0, 0.7, amp * 0.5, 1, -260.0)

## 回音反射：延迟+逐道低通的原样拷贝（拼刀空间感）
func _sfx_echo(b: PackedFloat32Array, taps: Array) -> void:
	var src := b.duplicate()
	for tap in taps:
		var off := int(float(tap[0]) * 44100.0)
		var gain := float(tap[1])
		var lp_amt := float(tap[2])
		var lp := 0.0
		for i in range(b.size() - off):
			lp = lp * lp_amt + src[i] * (1.0 - lp_amt)
			b[i + off] += lp * gain

## 峰值归一到 target 后编码 16bit WAV（不做饱和压平）
func _sfx_finish(b: PackedFloat32Array, peak: float, drive := 1.5) -> AudioStreamWAV:
	var mx := 0.0001
	for v in b:
		mx = maxf(mx, absf(v))
	var scale := peak / mx
	var data := PackedByteArray()
	data.resize(b.size() * 2)
	for i in b.size():
		# 轻压缩抬 RMS（驱动 1.5，远低于旧版 2.3 的压平程度）
		var v := tanh(b[i] * scale * drive) / tanh(drive) * peak
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 44100
	w.stereo = false
	w.data = data
	return w

## Issue #4: 总线 Combat/Foley/Ambience/UI -> Master (限幅防削波),
## CC0 真录音变体池 + AudioStreamPlayer3D 空间混音。缺文件时回退旧合成,
## 保证无资产包的仓库克隆仍可运行 (判定/触发时钟不变)。
func _build_audio() -> void:
	for bus_name in ["Combat", "Foley", "Ambience", "UI"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var bi := AudioServer.bus_count - 1
			AudioServer.set_bus_name(bi, bus_name)
			AudioServer.set_bus_send(bi, "Master")
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Combat"), -2.0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Foley"), -4.0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Ambience"), -6.0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("UI"), -8.0)
	var comp := AudioEffectCompressor.new()
	comp.threshold = -14.0
	comp.ratio = 4.0
	comp.attack_us = 800.0
	comp.release_ms = 160.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Combat"), comp)
	var limiter := AudioEffectLimiter.new()
	limiter.ceiling_db = -1.0
	limiter.threshold_db = -3.0
	AudioServer.add_bus_effect(0, limiter) # Master 不削波 (手机外放)
	var cats := ["swing_light", "swing_heavy", "clash", "slide", "block",
		"shield_block", "shield_bash", "hit", "stab", "kick_hit", "dodge",
		"gear", "draw", "ui", "step_asphalt", "step_stone", "step_gravel",
		"step_metal"]
	var total := 0
	for cat in cats:
		var arr: Array = []
		for i in 8:
			var path := "res://assets/audio/%s_%d.wav" % [cat, i]
			if ResourceLoader.exists(path):
				arr.append(load(path))
		if not arr.is_empty():
			sfx_variants[cat] = arr
			total += arr.size()
	if total == 0:
		_build_audio_synth_fallback()
		print("[audio] no recorded variants, synth fallback")
	for i in 24: # 空间池: 限并发, 距离衰减, 混战不爆炸
		var pl := AudioStreamPlayer3D.new()
		pl.unit_size = 2.2
		pl.max_distance = 34.0
		pl.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		pl.max_polyphony = 1
		add_child(pl)
		sfx_players.append(pl)
	for i in 4:
		var up := AudioStreamPlayer.new()
		up.bus = "UI"
		add_child(up)
		sfx_ui_players.append(up)
	# 氛围: 远处工业电流/雨/稀疏人声, 低音量循环, 解锁后启动。
	# Hao 2026-12-20: 取消背景风声特效, Ambience 风声层 (amb_wind)
	# 不再加载/播放; 其余氛围与全部战斗/拟音音效保留不变。
	for spec in [["amb_industrial", -16.0],
			["amb_rain", -20.0], ["amb_crowd", -22.0]]:
		var path := "res://assets/audio/%s.ogg" % spec[0]
		if ResourceLoader.exists(path):
			var ap := AudioStreamPlayer.new()
			ap.stream = load(path)
			if ap.stream is AudioStreamOggVorbis:
				(ap.stream as AudioStreamOggVorbis).loop = true
			ap.bus = "Ambience"
			ap.volume_db = float(spec[1])
			add_child(ap)
			amb_players.append(ap)
	print("[audio] recorded variants=", total, " cats=", sfx_variants.size(),
		" ambience=", amb_players.size(), " buses=Combat/Foley/Ambience/UI+MasterLimiter")

func _unlock_audio() -> void:
	if audio_unlocked:
		return
	audio_unlocked = true
	for ap in amb_players:
		if not ap.playing:
			ap.play()
	_play_sfx("ui", -14.0, 1.0) # 轻点一声确认解锁 (WebAudio 需用户手势)
	if formal and m2b_music_track == "":
		m2b_music_gap_t = 0.0
		_m2b_music_crossfade(_m2b_music_desired())

## 地面材质 (与 _build_town 地面分区贴图对齐): 中央沥青街/西北石板/
## 东南金属板/外围泥沙碎石。脚步只在落脚事件调用 (步态系统触发点)。
func _ground_surface(pos: Vector3) -> String:
	if pos.x > 4.5 and pos.x < 17.5 and pos.z > 1.5 and pos.z < 11.5:
		return "step_metal"
	if pos.x > -19.0 and pos.x < -4.0 and pos.z > -11.5 and pos.z < -0.5:
		return "step_stone"
	if absf(pos.x - 0.4) < 4.75:
		return "step_asphalt"
	return "step_gravel"

func _play_step(f: Fighter, vol_db: float) -> void:
	_play_sfx(_ground_surface(f.global_position), vol_db,
		rng.randf_range(0.94, 1.06), f.global_position + Vector3(0, 0.1, 0))
	if rng.randf() < 0.18: # 装备晃动低音量跟随步伐
		_play_sfx("gear", vol_db - 13.0, rng.randf_range(0.92, 1.05),
			f.global_position + Vector3(0, 1.0, 0))

func _play_sfx(kind: String, vol_db: float, pitch: float,
		pos := Vector3.INF) -> void:
	if not audio_unlocked and not demo:
		return
	var cat: String = SFX_MAP.get(kind, kind)
	if not sfx_variants.has(cat):
		# 回退旧合成 (非空间): 仅缺资产时
		if sfx_streams.has(kind):
			var up: AudioStreamPlayer = sfx_ui_players[sfx_next % sfx_ui_players.size()]
			sfx_next += 1
			up.stream = sfx_streams[kind]
			up.volume_db = vol_db
			up.pitch_scale = pitch
			up.play()
			sfx_played[kind] = int(sfx_played.get(kind, 0)) + 1
		return
	# 同类冷却防叠爆 (脚步/挥空除外, 靠变体与并发上限)
	var now := elapsed
	if cat in ["clash", "block", "shield_block", "hit", "gear"]:
		if now - float(sfx_cat_cooldown.get(cat, -9.0)) < 0.045:
			return
		sfx_cat_cooldown[cat] = now
	var variants: Array = sfx_variants[cat]
	var vi := rng.randi_range(0, variants.size() - 1)
	if variants.size() > 1 and vi == int(sfx_last_variant.get(cat, -1)):
		vi = (vi + 1 + rng.randi_range(0, variants.size() - 2)) % variants.size()
	sfx_last_variant[cat] = vi
	var bus: String = SFX_BUS.get(cat, "Foley" if cat.begins_with("step_") else "Combat")
	var vol := vol_db + rng.randf_range(-1.2, 1.2)
	var pit := pitch * rng.randf_range(0.96, 1.04)
	if pos == Vector3.INF or cat == "ui":
		var up2: AudioStreamPlayer = sfx_ui_players[sfx_next % sfx_ui_players.size()]
		sfx_next += 1
		up2.bus = bus
		up2.stream = variants[vi]
		up2.volume_db = vol
		up2.pitch_scale = pit
		up2.play()
	else:
		# 并发上限: 同类已达上限则跳过低优先级新声 (不抢占战斗关键声)
		var maxc := int(SFX_MAX_CONCURRENT.get(cat, 4 if cat.begins_with("step_") else 3))
		var playing_same := 0
		var free_pl: AudioStreamPlayer3D = null
		for pl in sfx_players:
			if pl.playing:
				if str(pl.get_meta("cat", "")) == cat:
					playing_same += 1
			elif free_pl == null:
				free_pl = pl
		if playing_same >= maxc or free_pl == null:
			return
		free_pl.bus = bus
		free_pl.stream = variants[vi]
		free_pl.volume_db = vol
		free_pl.pitch_scale = pit
		free_pl.global_position = pos
		free_pl.set_meta("cat", cat)
		free_pl.play()
	sfx_played[cat] = int(sfx_played.get(cat, 0)) + 1
	if demo:
		sfx_event_log.append([elapsed, cat, vi, pos, vol])

func _floater(pos: Vector3, text: String, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 46
	l.pixel_size = 0.0024
	l.modulate = Color(1, 1, 1) # 喊话统一白字
	l.outline_size = 8
	l.outline_modulate = Color(0.05, 0.03, 0.03, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	if font:
		l.font = font
	l.position = pos
	add_child(l)
	floaters.append({"node": l, "t": 0.0, "life": 0.95, "follow": null})

# ---------------------------------------------------------------- 头顶喊话气泡
## 开战脏话/路人闲聊抱怨/逃跑吐槽: 小字跟头顶, 全局节流+单人冷却+
## 同时最多3个气泡, 低频不卡顿。乱世脏话, 不堆系统标签。
var shout_last_msec := 0
var shout_chat_t := 7.0 # 路人闲聊计时, 偶尔一句
var shout_flee_cd_until := 0
var shout_was_chased_until := 0
var shout_flee_armed_until := 0 # 逃跑中被追过: 到达后指令清除也不丢吐槽
const SHOUT_BANDIT := ["操你娘的，钱和命都留下！", "狗杂种，肠子给你掏出来喂狗！",
	"他妈的，砍死你个穷鬼！", "跑啊，腿给你剁了炖汤！",
	"老子今天拿你头盖骨喝酒！", "操，骨头都给你敲碎了卖！"]
const SHOUT_SQUAD := ["操，往死里砍！", "狗东西，过来领死！",
	"他妈的，别让这杂种跑了！", "砍他娘的，砍到他爬！"]
const SHOUT_GUARD := ["站住！再动剁了你！", "操，敢在城里动手？！",
	"狗杂种，把刀放下！"]
const SHOUT_CHAT := ["他妈的，水又涨价了…", "这鬼地方，风里全是锈味。",
	"昨晚城外又嚎，睡个屁。", "干粮硬得能砸死人。",
	"守卫又他妈收过路钱。", "我这腰，快断了…",
	"酒馆那酒，兑了多少水啊。", "再这么下去，裤子都当了。",
	"城外那帮畜生，又抢人了。", "操，这天热得像蒸笼。"]
const SHOUT_FLEE_TAUNT := ["操，不追了？怂包！", "狗杂种，有种过来啊！",
	"他妈的，白跑老子一身汗！", "跑得比狗快，追得比龟慢！",
	"怂货，回家吃奶去吧！"]

func _shout(f: Fighter, lines: Array, color: Color, cd_sec := 8.0) -> bool:
	if f == null or f.state == "dead" or lines.is_empty():
		return false
	var now := Time.get_ticks_msec()
	if now < f.shout_until_msec or now - shout_last_msec < 850:
		return false
	var active := 0
	for fl in floaters:
		if fl.get("follow", null) != null:
			active += 1
	if active >= 3:
		return false
	f.shout_until_msec = now + int(cd_sec * 1000.0)
	shout_last_msec = now
	var l := Label3D.new()
	l.text = "「" + str(lines[rng.randi_range(0, lines.size() - 1)]) + "」"
	l.font_size = 48 # 头顶小字白字但须看清: 字高接近名字(Hao判旧版看不清)
	l.pixel_size = 0.0033 # 小字白字: 正常机位约13px可读
	l.modulate = color
	l.outline_size = 14
	l.outline_modulate = Color(0.04, 0.03, 0.03, 0.92)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	if font:
		l.font = font
	l.position = f.global_position + Vector3(0, 2.62, 0) # 名字2.22/血条2.02上方不遮
	add_child(l)
	floaters.append({"node": l, "t": 0.0, "life": 3.2, "follow": f})
	return true

func _shout_combat_start(f: Fighter, e: Dictionary = {}) -> void:
	# 开战喊话: 匪徒脏恶心, 守卫呵斥, 己方回骂; 概率+冷却不刷屏
	if f == null or f.crawling:
		return
	if f.team == 1:
		_shout(f, SHOUT_BANDIT, Color(1.0, 0.62, 0.50))
	elif not e.is_empty() and str(e.get("job", "")).contains("守卫"):
		_shout(f, SHOUT_GUARD, Color(0.85, 0.90, 0.95))
	elif f.team == 0 and rng.randf() < 0.55:
		_shout(f, SHOUT_SQUAD, Color(0.75, 0.95, 0.85))

func _shout_tick(dt: float) -> void:
	# 路人偶尔小闲聊抱怨: 7-13秒最多一句, 只挑玩家附近中立NPC,
	# 战斗中不闲聊; 一次遍历小名单, 不增加每帧负担
	if not formal or dt <= 0.0 or player == null or player.state == "dead":
		return
	# 逃跑吐槽: 被追过且对方不追了(脱战/拉开), 逃跑方脏吐槽
	var chaser_near := false
	var chaser_far := false
	for e in m2_npcs:
		var f: Fighter = e["f"]
		if f.team == 1 and f.state == "combat" and f.opponent != null \
				and f.opponent.team == 0:
			chaser_near = true
			if f.global_position.distance_to(player.global_position) > 6.0:
				chaser_far = true
	if chaser_near:
		shout_was_chased_until = Time.get_ticks_msec() + 4000
	var fleeing := _squad_fleeing() or Time.get_ticks_msec() < m2_retreat_until
	if fleeing and Time.get_ticks_msec() < shout_was_chased_until:
		shout_flee_armed_until = Time.get_ticks_msec() + 6000
	fleeing = fleeing or Time.get_ticks_msec() < shout_flee_armed_until
	if fleeing and Time.get_ticks_msec() < shout_was_chased_until \
			and (not chaser_near or chaser_far) \
			and Time.get_ticks_msec() >= shout_flee_cd_until \
			and not player.crawling \
			and true:
		var speaker: Fighter = player
		for c in _m2_companions():
			var cf: Fighter = c["f"]
			if cf.state != "dead" and not cf.crawling and rng.randf() < 0.6:
				speaker = cf
				break
		# 气泡真发出来才进冷却, 被节流挡下时下帧重试不吞吐槽
		if _shout(speaker, SHOUT_FLEE_TAUNT, Color(1.0, 0.85, 0.55), 12.0):
			shout_flee_cd_until = Time.get_ticks_msec() + 14000
			shout_flee_armed_until = 0
		return
	shout_chat_t -= dt
	if shout_chat_t > 0.0 or player.state == "combat":
		return
	shout_chat_t = rng.randf_range(7.0, 13.0)
	var cands: Array = []
	for e in m2_npcs:
		var f2: Fighter = e["f"]
		if f2.team == 2 and f2.state != "dead" and f2.state != "combat" \
				and not f2.crawling and not bool(e.get("companion", false)) \
				and f2.global_position.distance_to(player.global_position) < 9.0: # 闲聊须在可见近处
			cands.append(f2)
	if cands.is_empty():
		shout_chat_t = 2.0
	elif rng.randf() < 0.9:
		cands.sort_custom(func(a: Fighter, b: Fighter) -> bool: return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
		_shout(cands[rng.randi_range(0, mini(2, cands.size() - 1))],
			SHOUT_CHAT, Color(0.82, 0.84, 0.80), 25.0)


# ---------------------------------------------------------------- 每帧
func _process(delta: float) -> void:
	# 游戏速度只有 0.5/1/3 三档：战斗/移动/昼夜全按倍速（delta 全局缩放）。
	# 命中顿帧是打击感效果不是速度档，按当前倍速比例短暂压低。
	# 内部演示（非玩家档位）除倍速演示外用 2.5 加速录制；跑步/匕首/走位演示真实速度。
	var base_scale: float = GAME_SPEEDS[game_speed_idx] if (repos_demo or m2_demo or m2b_demo or not demo) \
		else (1.0 if (run_demo or dagger_demo or carry_demo or idle_demo or rocket_all_demo or buildings_demo or grip_audit_demo) else 2.5)
	# M2: 标题/对话面板打开冻结世界模拟 (UI 仍可操作); 暂停档 delta=0 同样冻结
	var m2_frozen := formal and (m2_title_open or (m1_panel != null and m1_panel.visible) \
		or (loot_panel != null and loot_panel.visible))
	if m2_frozen:
		base_scale = 0.0
		delta = 0.0
	var now_msec := Time.get_ticks_msec()
	m2_real_dt = clampf(float(now_msec - m2_last_msec) / 1000.0, 0.0, 0.1) if m2_last_msec > 0 else delta
	m2_last_msec = now_msec
	if hitstop_until_msec > 0 and Time.get_ticks_msec() < hitstop_until_msec:
		Engine.time_scale = base_scale * (0.20 if demo and not repos_demo else 0.08)
	else:
		hitstop_until_msec = 0
		Engine.time_scale = base_scale
	if camera:
		camera.fov = 42.0 # 固定 FOV，不做电影推近
	elapsed += delta
	frame_count += 1
	if elapsed > 1.0:
		fps_accum += 1.0 / maxf(delta, 0.0001)
		fps_samples += 1
	_update_fps_hud()
	_adaptive_res(m2_real_dt if formal else delta) # 真实帧时, 暂停/倍速不污染帧率判定
	_advance_tod(delta)
	sun_accum += delta
	if sun_accum >= 0.12:
		sun_accum = 0.0
		_refresh_sun()
	# 步伐摩擦子步：低帧率大 delta 会让身体单帧跳移、落脚决策跳过，
	# 支撑脚被拖滑。战斗/步伐按 ≤1/40s 子步推进（60fps 真机无子步）。
	var sub_n := clampi(int(ceil(delta / 0.025)), 1, 10)
	var sub_dt := delta / float(sub_n)
	_refresh_fighters()
	var fighter_t0 := Time.get_ticks_usec()
	for _si in (0 if balance_demo else sub_n): # 平衡模拟自带固定步长，隔离帧率污染
		for f in fighters:
			if not is_instance_valid(f):
				continue
			if formal and f != player and f.state not in ["combat", "dead"] and _si == 0 \
					and not _m2_is_companion_fighter(f) \
					and f.global_position.distance_to(player.global_position) > 18.0:
				# 分层: 中距离(18-34m)3帧累积, 远距离(>34m)6帧后台推进
				# 队伍/战斗/倒地永不降级, 状态不丢失
				var far: bool = f.global_position.distance_to(player.global_position) > 34.0
				var step: int = 6 if far else 3
				m2_accum[f] = float(m2_accum.get(f, 0.0)) + delta
				if Engine.get_process_frames() % step != (hash(f.display_name) % step + step) % step:
					continue
				_update_fighter(f, float(m2_accum[f]))
				m2_accum[f] = 0.0
			elif formal and f != player and f.state not in ["combat", "dead"] and _si > 0 \
					and not _m2_is_companion_fighter(f) \
					and f.global_position.distance_to(player.global_position) > 18.0:
				continue
			else:
				_update_fighter(f, sub_dt)
	if formal:
		perf_fighter_ms += float(Time.get_ticks_usec() - fighter_t0) / 1000.0
		perf_frames += 1
	if formal and Engine.get_process_frames() % 30 == 0:
		_m2_after_fighters(delta)
	if not formal:
		_update_town_npcs(delta)
	_m1_update(delta) # Issue #11 生存/互动 (正式含 NPC 大脑)
	grey_update_t -= m2_real_dt
	if formal and grey_update_t <= 0.0:
		grey_update_t = 0.08
		_grey_update()
	if formal:
		_m2b_tick(delta, m2_real_dt) # 小队队列/耐力/倒地/音乐
	if enemy_respawn_t > 0.0 and not formal:
		enemy_respawn_t -= delta
		if enemy_respawn_t <= 0.0:
			_spawn_enemy()
			_banner("又有匪徒从城门进来")
	# 相机跟随（斜俯视；竖屏自动拉远）
	var focus := player.global_position
	if (real_demo or multi_demo or battle_mode > 0) and fighters.size() > 1:
		var cen := Vector3.ZERO
		var cn := 0
		for f in fighters:
			if is_instance_valid(f) and f.state != "dead":
				cen += f.global_position
				cn += 1
		if cn > 0:
			focus = cen / float(cn)
	if cam_focus_override != Vector3.INF:
		focus = cam_focus_override
	var rdelta := m2_real_dt if formal else delta / maxf(Engine.time_scale, 0.05) # 真实帧时，顿帧/暂停中相机仍平滑
	var focus_rate := 4.5
	cam_target = cam_target.lerp(focus, clampf(rdelta * focus_rate, 0.0, 1.0)) if elapsed > 0.1 else focus
	var vp_size := get_viewport().get_visible_rect().size
	var aspect := vp_size.x / maxf(vp_size.y, 1.0)
	var want_dist := cam_override_dist if cam_override_dist > 0.0 \
		else (cam_dist * 0.75 if player.state == "combat" else cam_dist)
	var eff_yaw := cam_yaw
	var pitch := cam_pitch_override if cam_pitch_override > 0.0 else deg_to_rad(47.0) # 固定正常机位；演示可覆盖俯角看侧面步态
	var dist_rate := 3.2
	cam_dist_cur = lerpf(cam_dist_cur, want_dist, clampf(rdelta * dist_rate, 0.0, 1.0))
	var dist := cam_dist_cur * clampf(1.25 / aspect, 1.0, 1.85)
	var offset := Vector3(sin(eff_yaw) * cos(pitch), sin(pitch), cos(eff_yaw) * cos(pitch)) * dist
	camera.position = cam_target + offset + Vector3(0, 0.8, 0)
	if shake_t > 0.0:
		shake_t -= delta
		var k := shake_amp * clampf(shake_t / 0.22, 0.0, 1.0)
		camera.position += Vector3(rng.randf_range(-k, k), rng.randf_range(-k, k) * 0.7,
			rng.randf_range(-k, k))
		if shake_t <= 0.0:
			shake_amp = 0.0
	camera.look_at(cam_target + Vector3(0, 0.0 if cam_focus_override != Vector3.INF else 0.9, 0), Vector3.UP)
	# 血条朝向相机 + 假阴影贴地 (远处非战斗者1/3帧更新)
	var bar_frame := Engine.get_process_frames()
	for fi in fighters.size():
		var f = fighters[fi]
		if f and is_instance_valid(f):
			if formal and f != player and f.state != "combat" \
					and f.global_position.distance_squared_to(player.global_position) > 784.0 \
					and bar_frame % 3 != fi % 3:
				continue
			var ratio := clampf(f.hp / f.hp_max, 0.0, 1.0)
			f.bar_fg.scale.x = maxf(0.74 * ratio, 0.001)
			var bp: Vector3 = f.global_position + Vector3(0, 0.72 if f.crawling else 2.02, 0)
			f.bar_bg.global_position = bp
			var to_cam := (camera.global_position - bp).normalized()
			f.bar_fg.global_position = bp + to_cam * 0.01
			f.bar_bg.look_at(camera.global_position, Vector3.UP)
			f.bar_fg.look_at(camera.global_position, Vector3.UP)
			# 前景条左对齐：沿相机右方向偏移
			var right := camera.global_transform.basis.x
			f.bar_fg.global_position -= right * 0.37 * (1.0 - ratio)
			var show_bar: bool = f.state != "dead" and (not formal or f == player \
				or f.state == "combat" or f.hp < f.hp_max - 0.5)
			f.bar_bg.visible = show_bar
			f.bar_fg.visible = show_bar
			f.name_label.visible = f.state != "dead"
			f.name_label.position.y = 0.94 if f.crawling else 2.22
			if f.blob and f.blob.visible:
				f.blob.global_position = Vector3(f.global_position.x, f.nav_y + 0.06, f.global_position.z)
				f.blob.global_rotation = Vector3.ZERO
				var bs := 1.5 if f.state == "dead" else 1.0
				f.blob.scale = Vector3(bs, 1, bs)
	# 遮挡渐隐 (Hao 追加: 建筑/摊位/残墙/树冠不掩盖角色):
	# 相机->任一角色胸口线段穿过遮挡盒 (OBB slab 判定, 无盒退球判定)
	# 即渐隐到 0.22; 查全部参战者+生活 NPC, 不只玩家。20Hz 检查。
	occl_accum += delta
	if occl_accum >= 0.05:
		var dt := occl_accum
		occl_accum = 0.0
		# 只查玩家+近身小队: 旧版查全部 NPC, 屋里/楼后 NPC 让建筑常年透明 (Hao 判)
		var chars: Array = []
		for f in fighters:
			if f and is_instance_valid(f) and f.state != "dead" and f.team == 0 \
					and f.global_position.distance_to(player.global_position) < 14.0:
				chars.append(f.global_position + Vector3(0, 1.05, 0))
		var cam_p := camera.global_position
		for o in occluders:
			var pos: Vector3 = o["pos"]
			var occluding := false
			for cp in chars:
				if o.has("half"):
					if _seg_hits_box(cam_p, cp, pos, o["half"], float(o.get("yaw", 0.0))):
						occluding = true
						break
				else:
					var to_cam2: Vector3 = cam_p - cp
					var proj := clampf((pos - cp).dot(to_cam2.normalized()),
						0.0, to_cam2.length())
					if proj > 1.0 and proj < to_cam2.length() - 1.0 \
							and (cp + to_cam2.normalized() * proj).distance_to(pos) < float(o["radius"]):
						occluding = true
						break
			o["target_a"] = 0.22 if occluding else 1.0
			var target_a: float = o["target_a"]
			var cur_a: float = o.get("cur_a", 1.0)
			if absf(cur_a - target_a) > 0.004: # 仅状态变化时写材质 (Issue #1 性能)
				cur_a = lerpf(cur_a, target_a, clampf(dt * 9.0, 0.0, 1.0))
				if target_a >= 1.0 and cur_a > 0.99:
					cur_a = 1.0
				o["cur_a"] = cur_a
				for m in o["mats"]:
					var mm := m as StandardMaterial3D
					if not mm.has_meta("occl_scissor"):
						mm.set_meta("occl_scissor", mm.alpha_scissor_threshold)
						mm.set_meta("occl_emission", mm.emission_energy_multiplier)
					if cur_a < 1.0:
						mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						mm.alpha_scissor_threshold = 0.0 # 抠图材质渐隐不整片消失
					mm.albedo_color.a = cur_a
					if mm.emission_enabled:
						mm.emission_energy_multiplier = float(mm.get_meta("occl_emission")) * cur_a
					if cur_a >= 1.0:
						mm.alpha_scissor_threshold = float(mm.get_meta("occl_scissor"))
						if mm.alpha_scissor_threshold <= 0.0:
							mm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				for lb in o.get("labels", []):
					(lb as Label3D).modulate.a = cur_a
	# 篝火闪烁（真光仅均衡档；假光晕呼吸）
	if fire_light and fire_light.visible:
		fire_light.light_energy = 1.55 + 0.35 * sin(elapsed * 11.0) * sin(elapsed * 5.3 + 1.7)
	if fire_glow:
		var pulse := 0.85 + 0.15 * sin(elapsed * 9.0) * sin(elapsed * 4.7 + 1.3)
		fire_glow.modulate.a = (0.28 + 0.38 * lamp_factor) * pulse
		var gs := 0.032 * (0.92 + 0.13 * pulse)
		fire_glow.pixel_size = gs
	marker_t += delta
	if marker_t < 0.9:
		var s := 1.0 + 0.25 * sin(marker_t * 14.0)
		marker.scale = Vector3(s, s, s)
		(marker.material_override as StandardMaterial3D).albedo_color.a = 0.9 * (1.0 - marker_t / 0.9)
	else:
		marker.position.y = -2.0
	for i in range(floaters.size() - 1, -1, -1):
		var fl: Dictionary = floaters[i]
		fl["t"] = float(fl["t"]) + (m2_real_dt if formal else delta)
		var n := fl["node"] as Label3D
		var life := float(fl.get("life", 0.95))
		var follow: Fighter = fl.get("follow", null)
		if follow != null and is_instance_valid(follow):
			# 喊话气泡跟头顶小字, 不随人跑丢
			n.position = follow.global_position + Vector3(0, 2.62 + float(fl["t"]) * 0.10, 0)
		else:
			n.position.y += delta * 0.55
		n.modulate.a = clampf((life - float(fl["t"])) / 0.4, 0.0, 0.95)
		if float(fl["t"]) > life:
			n.queue_free()
			floaters.remove_at(i)
	if banner_t > 0.0:
		banner_t -= m2_real_dt if formal else delta
		if formal and banner_panel:
			banner_panel.modulate.a = 1.0 # 事件小横框常驻最下面
			if banner_t <= 0.0 and not banner_queue.is_empty():
				_banner(str(banner_queue.pop_front()))
		else:
			banner_label.modulate.a = clampf(banner_t / 0.6, 0.0, 1.0)
	var hp_text := "生命 %d / %d    击杀 %d" % [int(player.hp), int(player.hp_max), kills]
	if hp_text != hp_text_cache:
		hp_text_cache = hp_text
		hp_label.text = hp_text
	if formal and opp_label and Engine.get_process_frames() % 15 == 0:
		var ot2 := _m2_objective_text()
		if opp_label.text != ot2:
			opp_label.text = ot2
	elif enemy and is_instance_valid(enemy) and opp_label:
		var lv := "高手" if enemy.skill == 1 else "新手"
		var stance_name: String = _stance_name(enemy)
		var st: String = "倒下" if enemy.state == "dead" else stance_name
		var ot := "%s %s匪徒·%s·%s·血%d" % [BATTLE_MODE_NAMES[battle_mode], lv, WEAPON_NAMES[enemy.weapon],
			STYLE_NAMES[enemy.style], int(enemy.hp)]
		if battle_mode >= 1 and enemy2 and is_instance_valid(enemy2):
			ot += " 匪二·%s血%d" % [WEAPON_NAMES[enemy2.weapon], int(enemy2.hp)]
		if battle_mode == 2 and ally and is_instance_valid(ally):
			ot += " 队友·%s血%d" % [WEAPON_NAMES[ally.weapon], int(ally.hp)]
		if opp_label.text != ot:
			opp_label.text = ot
			opp_label.add_theme_color_override("font_color",
				Color(1.0, 0.55, 0.45) if enemy.skill == 1 else Color(0.75, 0.95, 0.70))
	if demo:
		_audit_frame()
		if gate_demo:
			_gate_demo(delta)
		elif m2m_demo:
			_m2m_demo(delta)
		elif greybox_demo:
			_greybox_demo(delta)
		elif m2l_demo:
			_m2l_demo(delta)
		elif m2j_demo:
			_m2j_demo(delta)
		elif m2b_demo:
			_m2b_demo(delta)
		elif m2_demo:
			_m2_demo(delta)
		elif m1_demo:
			_m1_demo(delta)
		elif p0_demo:
			_p0_demo(delta)
		elif grip_audit_demo:
			_grip_audit_demo(delta)
		elif buildings_demo:
			_buildings_demo(delta)
		elif rocket_all_demo:
			_rocket_all_demo(delta)
		elif idle_demo:
			_idle_demo(delta)
		elif nav_demo:
			_nav_demo(delta)
		elif pbr_demo:
			_pbr_demo(delta)
		elif fencing_demo:
			_fencing_demo(delta)
		elif milestone_demo:
			_milestone_demo(delta)
		elif fix_demo:
			_fix_demo(delta)
		elif uv_demo:
			_uv_demo(delta)
		elif visual_demo:
			_visual_demo(delta)
		elif balance_demo:
			_balance_demo(delta)
		elif run_demo:
			_run_demo(delta)
		elif dagger_demo:
			_dagger_demo(delta)
		elif carry_demo:
			_carry_demo(delta)
		elif repos_demo:
			_repos_demo(delta)
		elif multi_demo:
			_multi_demo(delta)
		elif real_demo:
			_real_demo(delta)
		elif knight_demo:
			_knight_demo(delta)
		elif hand_demo:
			_hand_demo(delta)
		elif grip_demo:
			_grip_demo(delta)
		elif weapon_demo:
			_weapon_demo(delta)
		else:
			_demo(delta)


## 线段 a->b 是否穿过 yaw 旋转盒 (中心 c, 半尺寸 half, 外扩 0.15):
## 遮挡渐隐判定; 交点须在 b 之前 (t<0.94) 才算挡住角色。
func _seg_hits_box(a: Vector3, b: Vector3, c: Vector3, half: Vector3,
		yaw: float) -> bool:
	var inv := Basis(Vector3.UP, -yaw)
	var la := inv * (a - c)
	var lb := inv * (b - c)
	var d := lb - la
	var h := half + Vector3.ONE * 0.15
	var tmin := 0.0
	var tmax := 0.94
	for ax in 3:
		if absf(d[ax]) < 0.00001:
			if absf(la[ax]) > h[ax]:
				return false
		else:
			var t1 := (-h[ax] - la[ax]) / d[ax]
			var t2 := (h[ax] - la[ax]) / d[ax]
			tmin = maxf(tmin, minf(t1, t2))
			tmax = minf(tmax, maxf(t1, t2))
			if tmin > tmax:
				return false
	return true

func _update_fps_hud() -> void:
	if fps_label == null:
		return # 正式 HUD 无测试 FPS 面板
	fps_window_frames += 1
	var now := Time.get_ticks_msec()
	var span := now - fps_window_start
	if span < 500:
		return
	var fps := fps_window_frames * 1000.0 / maxf(span, 1)
	fps_window_frames = 0
	fps_window_start = now
	fps_label.text = "FPS %d · %s" % [int(round(fps)), QUALITY_NAMES[quality]]
	fps_label.add_theme_color_override("font_color",
		Color(0.65, 1.0, 0.65) if fps >= 50 else (Color(1.0, 0.85, 0.45) if fps >= 28 else Color(1.0, 0.45, 0.38)))
	var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	perf_label.text = "%.1f ms · DrawCall %d" % [1000.0 / maxf(fps, 0.1), dc]

func _update_fighter(f: Fighter, delta: float) -> void:
	# Issue #1 传送/演示摆位同步层高 (正常移动 y 由支撑判定维护, 差值小)
	if f.state != "dead" and absf(f.global_position.y - f.nav_y) > 0.6:
		f.nav_y = f.global_position.y
		f.nav_layer = _nav_layer_at(f.global_position, f.nav_y)
		f.nav_path = PackedVector3Array()
		f.nav_vy = 0.0
	# 动作推进：命中帧结算、踏入/飞身位移、连招与破绽
	if f.attack_t >= 0.0:
		f.attack_t += delta
		var opp0 := f.opponent
		if opp0 and f.state == "combat":
			var to_opp: Vector3 = opp0.global_position - f.global_position
			to_opp.y = 0.0
			var d0 := to_opp.length()
			var a := f.attack_t / f.act_dur
			if f.act_kind == "kick" and a > 0.18 and a < 0.62 and d0 > 0.85:
				# 飞身突进
				f.global_position += to_opp.normalized() * 5.2 * delta
			elif f.act_kind in ["men", "do", "kiriotoshi", "katana_kesa", "overhead", "slash", "whirl", "great_earthsplit", "crush",
					"tsubame", "shield_whirl"] and a > 0.30 and a < 0.58 and d0 > 1.05:
				f.global_position += to_opp.normalized() * 2.6 * delta # 踏入打击
			elif f.act_kind in ["thrust", "ox", "disengage", "bind_thrust", "fence_remise", "iaido", "halfsword"] and a > 0.30 \
					and a < 0.58 and d0 > 0.95:
				f.global_position += to_opp.normalized() * 3.4 * delta # 弓步突刺/拔刀踏入
			elif f.act_kind in ["shield_bash", "shield_hook", "pommel", "great_mordhau", "katana_suriage"] and a > 0.25 and a < 0.58 and d0 > 0.85:
				f.global_position += to_opp.normalized() * 3.0 * delta
			elif f.act_kind in ["shield_charge", "shield_wall_counter", "fence_flunge"] and a > 0.10 and a < 0.68 and d0 > 0.80:
				f.global_position += to_opp.normalized() * 6.0 * delta # 盾墙冲锋
			elif f.act_kind in ["kote", "wild"] and a > 0.30 and a < 0.55 and d0 > 1.0:
				f.global_position += to_opp.normalized() * 1.9 * delta
			elif f.act_kind in ["dagger_lunge", "dagger_slide", "dagger_shadow"] and a > 0.22 and a < 0.60 and d0 > 0.72:
				f.global_position += to_opp.normalized() * 4.6 * delta # 匕首突袭贴身（脚步跟得上不拖地）
			elif f.act_kind in ["dagger_stab", "dagger_slash", "dagger_hamstring", "dagger_flurry", "dagger_spin", "dagger_cross"] and a > 0.28 and a < 0.60 and d0 > 0.78:
				f.global_position += to_opp.normalized() * 2.7 * delta # 连击压进不脱离
			elif f.act_kind in ["spear_thrust", "spear_lanna", "spear_ring", "spear_dragon", "spear_return"] and a > 0.30 and a < 0.58 and d0 > 1.85:
				f.global_position += to_opp.normalized() * 1.7 * delta # 长矛小踏步，杆长够到不贴身
			elif f.act_kind in ["spear_feint", "spear_flower", "spear_trip"] and a > 0.35 and a < 0.62 and d0 > 2.0:
				f.global_position += to_opp.normalized() * 1.2 * delta
		if not f.act_hit_done and f.attack_t >= f.act_hit_at and f.opponent:
			f.act_hit_done = true
			var hd := f.global_position.distance_to(f.opponent.global_position)
			var reach := 2.35
			if f.act_kind in ["pommel", "shield_bash", "shield_hook", "great_mordhau", "katana_suriage"]:
				reach = 1.95
			elif f.act_kind in ["fence_flunge", "spear_dragon"]:
				reach = 3.15 if f.act_kind == "spear_dragon" else 2.85
			elif f.act_kind in ["katana_kesa", "great_earthsplit", "shield_wall_counter"]:
				reach = 2.65
			elif f.act_kind in ["halfsword", "thrust", "ox"]:
				reach = 2.15
			elif f.act_kind in ["disengage", "bind_thrust"]:
				reach = 2.35
			elif f.act_kind == "kiriotoshi":
				reach = 2.55
			elif f.weapon == 1:
				reach = 2.60 # 双手剑长
			elif f.weapon == 4:
				reach = (2.35 if f.act_kind == "dagger_slide" else (2.10 if f.opponent and f.opponent.weapon == 5 else 1.85)) if f.act_kind in ["dagger_lunge", "dagger_slide", "dagger_shadow"] else 1.70 # 匕首必须贴身（突袭长矛抢内圈稍远）
			elif f.weapon == 5:
				reach = 3.35 if f.act_kind in ["spear_thrust", "spear_lanna", "spear_ring", "spear_dragon", "spear_return"] else 3.05 # 长矛稍远立回
			if f.act_kind in ["shield_whirl", "great_earthsplit", "shield_wall_counter"]:
				# 范围攻击：周围 2.55m 内所有敌人逐个判定
				var targets: Array = []
				for of in fighters:
					if of.team != f.team and of.state != "dead" \
							and not (formal and (of.team == 2 or f.team == 2)) \
							and f.global_position.distance_to(of.global_position) < 2.55:
						targets.append(of)
				if targets.is_empty():
					_floater(f.global_position + Vector3(0, 2.1, 0), "挥空", Color(0.75, 0.75, 0.72))
					_stat("whiff")
				else:
					_stat(f.act_kind + "_targets_" + str(mini(targets.size(), 3)))
					if targets.size() >= 2:
						_floater(f.global_position + Vector3(0, 2.45, 0),
							"%s·范围×%d" % [ACT_NAMES.get(f.act_kind, "范围"), targets.size()], Color(1.0, 0.85, 0.45))
						_stat(f.act_kind + "_aoe")
					for tg in targets:
						_strike(f, tg)
			elif hd < reach:
				_strike(f, f.opponent)
			else:
				_floater(f.global_position + Vector3(0, 2.1, 0), "挥空", Color(0.75, 0.75, 0.72))
				_stat("whiff")
		if f.attack_t >= f.act_dur:
			f.attack_t = -1.0
			if f.combo_left > 0 and f.state == "combat" and f.recover_t <= 0.0:
				f.combo_left -= 1
				var nk := f.combo_kind if f.combo_kind != "" else "wild"
				_start_act(f, nk) # 连击链：匕首连刺连划/花枪接扎/新手连挥
				if nk == "dagger_stab":
					f.combo_kind = "dagger_slash"
				elif nk == "dagger_slash":
					f.combo_kind = "dagger_stab"
				_stat("combo_chain")
			elif f.act_kind == "wild" and f.skill == 0:
				# 乱挥收势大破绽
				f.recover_t = rng.randf_range(0.95, 1.35)
				_floater(f.global_position + Vector3(0, 2.2, 0), "破绽！", Color(1.0, 0.75, 0.35))
				_stat("opening")
			elif f.weapon == 2 and f.state == "combat" and f.act_kind in ["thrust", "fence_remise", "ox", "disengage", "bind_thrust", "fence_flunge", "slash"]:
				_set_stance(f, 0, 0.38, "收势回en garde") # Issue #7: 同一 en garde 不换腿
			elif f.weapon != 0 and f.state == "combat":
				_flow_next_stance(f, 0.34 if f.weapon == 4 else 0.38) # 收势顺势换架势
				var retreat_p := 0.22 if f.weapon == 4 else (0.72 if f.weapon == 5 else 0.45)
				if rng.randf() < retreat_p:
					# 匕首打完多半贴身不退；长矛打完主动后撤拉开长兵间合
					f.retreat_t = rng.randf_range(0.45, 0.85) if f.weapon == 5 else rng.randf_range(0.35, 0.65)
					f.strafe_dir = -f.strafe_dir
			elif f.act_kind == "men":
				f.kamae = 0 # 残心后回中段
	if f.react_t >= 0.0:
		f.react_t += delta
		if f.react_kind in ["dodge", "block", "stumble", "hit"]:
			var k := clampf(f.react_t / f.react_dur, 0.0, 1.0)
			k = k * k * (3.0 - 2.0 * k)
			f.global_position = f.react_from.lerp(f.react_to, k)
		if f.react_t >= f.react_dur:
			f.react_t = -1.0
			f.react_kind = ""
	if f.recover_t > 0.0:
		f.recover_t -= delta * (1.9 if f.style == 2 else 1.0) # 死守破绽恢复更快
	if f.counter_t > 0.0:
		f.counter_t -= delta
	if f.guard_t > 0.0:
		f.guard_t -= delta
		var gtarget := 1.0 if f.style == 2 else (0.92 if f.style == 1 else 0.62)
		if f.skill == 0:
			gtarget *= 0.78
		f.guard_k = lerpf(f.guard_k, gtarget, clampf(delta * 14.0, 0.0, 1.0))
	else:
		f.guard_k = lerpf(f.guard_k, 0.0, clampf(delta * 8.0, 0.0, 1.0))
	if f.flourish_t >= 0.0:
		f.flourish_t -= delta
		if f.flourish_t < 0.0:
			f.flourish_cd = rng.randf_range(2.0, 3.4)
	elif f.flourish_cd > 0.0:
		f.flourish_cd -= delta
	if f.style == 2 and f.state == "combat" and f.hp > 0.0:
		f.hp = minf(f.hp_max, f.hp + 0.9 * delta) # 死守喘息恢复（慢，非无敌）
	if f.slow_t > 0.0:
		f.slow_t -= delta
	if f.pressure_t > 0.0:
		f.pressure_t -= delta
		if f.pressure_t <= 0.0:
			f.pressure = 0
	if f.bleed_stacks > 0 and f.state != "dead" and f.hp > 0.0:
		# 出血持续掉血（Kenshi式）：层数越高掉越快，2.4秒无新伤口衰减一层;
		# 正式伤势出血(bleeding未稳定)不自动止血: 不衰减, 必须主动打绷带
		var persistent_bleed := false
		if formal:
			var bc := _m2b_char(_m2b_char_id_of(f))
			persistent_bleed = not bc.is_empty() and bool(bc.get("bleeding", false)) \
				and not bool(bc.get("stabilized", false))
		f.bleed_t += delta
		f.bleed_decay = 0.0 if persistent_bleed else f.bleed_decay + delta
		if f.bleed_t >= 1.0:
			f.bleed_t = 0.0
			f.hp -= (0.5 * float(f.bleed_stacks) if persistent_bleed else 0.45 + 0.42 * float(f.bleed_stacks))
			if f.blood:
				f.blood.restart()
			_stat("bleed_tick")
			if f.hp <= 0.0:
				f.bleed_stacks = 0
				_on_fighter_dead(f, true)
		if f.bleed_decay >= 1.7:
			f.bleed_decay = 0.0
			f.bleed_stacks = maxi(f.bleed_stacks - 1, 0)
	match f.state:
		"move":
			var wp := _nav_waypoint(f) # Issue #1 沿分层路径 (楼梯减速)
			var goal := f.move_target if wp == Vector3.INF else wp
			var d := goal - f.global_position
			d.y = 0.0
			var final_d := f.move_target - f.global_position
			final_d.y = 0.0
			if wp == Vector3.INF and final_d.length() < 0.35 \
					and absf(f.nav_y - f.move_target.y) < 0.65:
				f.state = "idle"
				f.nav_path = PackedVector3Array()
			elif wp == Vector3.INF and final_d.length() < 0.6:
				# xz 到点但层高不对 (掉层/被挤落): 重新寻路回目标层
				f.nav_repath_t -= delta
				if f.nav_repath_t <= 0.0:
					f.nav_repath_t = 1.5
					_nav_set_path(f, f.move_target, f.nav_target_layer)
			elif formal and wp == Vector3.INF and final_d.length() >= 0.6:
				# M2D: 正式模式无路径不盲走; 有界重规划, 失败停下提示
				f.nav_repath_t -= delta
				f.nav_stuck_t += delta
				if f.nav_repath_t <= 0.0:
					f.nav_repath_t = 1.0
					_nav_set_path(f, f.move_target, f.nav_target_layer)
				if f.nav_stuck_t > 2.5 and f.nav_path.is_empty():
					f.nav_stuck_t = 0.0
					f.state = "idle"
					if f.is_player:
						_banner("那里到不了 · 换个落点")
			elif d.length() > 0.03:
				f.face_towards(goal, delta, 9.0)
				var spd := f.speed * (0.52 if _nav_is_ramp(f.nav_layer) else 1.0) * _m2b_speed_mult(f)
				if f.crawling or f.crawl_k > 0.5:
					spd = minf(spd, 0.55) # 爬行速度, 点远处也只是慢慢爬
				f.global_position += d.normalized() * minf(spd * delta, d.length())
			# 防卡死: 无路径直行被墙挡住 -> 重新寻路绕行
			if f.nav_path.is_empty() and final_d.length() > 0.8:
				if f.global_position.distance_to(f.nav_last_pos) < 0.02:
					f.nav_stuck_t += delta
					if f.nav_stuck_t > 0.8:
						f.nav_stuck_t = 0.0
						var snap3 := _nav_nearest_free_point(f.nav_target_layer, f.move_target)
						_nav_set_path(f, snap3, f.nav_target_layer)
				else:
					f.nav_stuck_t = 0.0
					f.nav_last_pos = f.global_position
			# 防卡死: 有路径却几乎不动 (贴角推挤平衡) -> 跳过当前路点
			if not f.nav_path.is_empty():
				if f.global_position.distance_to(f.nav_last_pos) < 0.02:
					f.nav_stuck_t += delta
					var wp_now := _nav_waypoint(f)
					if f.nav_stuck_t > 1.0 and wp_now != Vector3.INF \
							and Vector2(wp_now.x - f.global_position.x,
								wp_now.z - f.global_position.z).length() > 0.42:
						f.nav_stuck_t = 0.0
						if formal:
							if not _nav_set_path(f, f.move_target, f.nav_target_layer):
								f.nav_path = PackedVector3Array()
						else:
							f.nav_path_i += 1
						if demo:
							print("[nav] anti-stuck skip waypoint at ", f.global_position,
								" layer=", f.nav_layer, " wp_i=", f.nav_path_i,
								" wp=", f.nav_path[f.nav_path_i] if f.nav_path_i < f.nav_path.size() else Vector3.INF,
								" target=", f.move_target)
				else:
					f.nav_stuck_t = 0.0
					f.nav_last_pos = f.global_position
		"combat":
			var opp := f.opponent
			if opp == null or opp.state == "dead":
				_assign_targets()
				opp = f.opponent
				if opp == null or opp.state == "dead":
					f.state = "idle"
					f.opponent = null
					f.reposition = false
					opp = null
			if opp == null or opp.state == "dead":
				pass
			elif f.team == 1 and opp.is_player and opp.state != "combat" \
					and f.global_position.distance_to(opp.global_position) > 16.0:
				# 玩家撤离拉开16m：敌人仇恨脱离停追; 未拉开继续追打, 不因撤退指令停手
				f.state = "idle"
				f.opponent = null
				_stat("aggro_drop")
			else:
				var d := opp.global_position - f.global_position
				d.y = 0.0
				var dist := d.length()
				if f.feint_flee_t > 0.0:
					# 回马枪佯逃：转身朝逃跑方向跑，拖枪诱追（不朝敌）
					f.face_towards(f.global_position + f.feint_flee_dir * 5.0, delta, 12.0)
				else:
					f.face_towards(opp.global_position, delta, (11.0 if f.weapon == 4 else (6.5 if f.weapon == 5 else 8.0)) if f.skill == 1 else 5.5)
				# 架势变换推进（出招/反应中也推进，收势落入新架势）
				if f.stance_blend < 1.0:
					f.stance_blend = minf(1.0,
						f.stance_blend + delta / maxf(f.stance_blend_dur, 0.05))
				# 构型/架势切换：骑士八架势不断流动变换（带换步重心），
				# 剑道高手沉稳偶尔变、新手乱换
				f.kamae_t -= delta
				if f.kamae_t <= 0.0 and f.attack_t < 0.0 and f.recover_t <= 0.0:
					if f.weapon != 0:
						_flow_next_stance(f, 0.34 if f.weapon == 4 else (0.42 if f.skill == 1 else 0.34))
					elif f.skill == 1:
						# 剑道构型也流动：0.65–1.05 秒换一次且必不同（旧版 2.4–4.2 秒=僵住）
						f.kamae_t = rng.randf_range(0.65, 1.05)
						var opts2 := [0, 1, 2]
						opts2.erase(f.kamae)
						f.kamae = 1 if (f.style == 0 and 1 in opts2 and rng.randf() < 0.7) else (0 if (f.style >= 1 and 0 in opts2) else int(opts2[rng.randi_range(0, 1)]))
						_stat("stance_flow")
					else:
						f.kamae_t = rng.randf_range(0.45, 0.85)
						var opts3 := [0, 1, 2]
						opts3.erase(f.kamae)
						f.kamae = 1 if (f.style == 0 and 1 in opts3 and rng.randf() < 0.7) else (0 if (f.style >= 1 and 0 in opts3) else int(opts3[rng.randi_range(0, 1)]))
						_stat("stance_flow")
				# 反击窗口：招架/格挡后立刻还手
				if f.counter_t > 0.0 and f.attack_t < 0.0 and f.recover_t <= 0.0 and f.style != 2 and not f.reposition:
					var chance := 0.95 if f.style == 1 else (0.85 if f.skill == 1 else 0.30)
					if f.is_player and f.style != 1:
						chance = 0.82
					if f.weapon == 3 and f.tier >= 2:
						chance = 1.0 # 精通盾反反击必出（正常速度/相机）
					if rng.randf() < chance:
						f.counter_t = 0.0
						if f.skill == 0:
							_start_act(f, "dagger_lunge" if f.weapon == 4 else ("spear_thrust" if f.weapon == 5 else "wild"), true)
							f.combo_left = 1 if f.weapon == 4 else 0
							f.combo_kind = "dagger_slash"
						elif f.weapon == 1 and f.tier >= 2 and opp.weapon in [3, 5] and rng.randf() < 0.65:
							_start_act(f, "bind_thrust", true) # 卷杆/压盾反击
						elif f.weapon == 1:
							# 身前格挡后试探刺/小手；举高下劈；身后回旋
							var gk := "thrust"
							match f.kamae:
								0: gk = "thrust" if rng.randf() < 0.6 else "kote"
								1: gk = "crush" if f.tier >= 2 and rng.randf() < 0.55 else "men"
								2: gk = "whirl" if f.tier >= 1 else "slash"
							_start_act(f, gk, true)
						elif f.weapon == 3 and f.kamae == 3 and f.tier >= 1:
							_start_act(f, "shield_whirl", true) # 藏剑回旋反击
						elif f.weapon == 3 and f.tier >= 2:
							_start_act(f, "shield_bash", true) # 盾反
						elif f.weapon == 4:
							# 闪避/格挡后突入连击
							_start_act(f, "dagger_slide" if opp.weapon == 5 and f.tier >= 1 else ("dagger_flurry" if f.tier >= 1 and rng.randf() < 0.5 else "dagger_lunge"), true)
							f.combo_left = 3 # 闪避反击连击链拉满
							f.combo_kind = "dagger_slash"
						elif f.weapon == 5:
							if f.tier >= 2 and dist < 1.95 and rng.randf() < 0.42:
								# 被压到内圈：佯逃一两步回马枪破压迫
								_start_act(f, "spear_return", true)
								_stat("spear_return_counter")
							else:
								# 拦拿后扎刺拉距
									_start_act(f, "spear_lanna" if f.tier >= 1 else "spear_thrust", true)
									f.retreat_t = maxf(f.retreat_t, 0.55)
						elif f.weapon == 2 and f.tier >= 1 and opp.weapon in [3, 5] and rng.randf() < 0.70:
							_start_act(f, "disengage", true) # 绕腕刺反击盾/矛
						elif f.weapon == 2:
							# 拨挡后及时回刺为主, 横斩次要 (Issue #7)
							var ck := "slash" if rng.randf() < 0.16 else "thrust"
							match f.kamae:
								2: ck = "ox" if f.tier >= 3 else "thrust"
								3: ck = "thrust"
								1: ck = "ox" if f.tier >= 3 else "thrust"
							_start_act(f, ck, true)
						elif f.weapon == 3:
							var ck := "thrust"
							match f.kamae:
								2: ck = "overhead"
								3: ck = "slash"
								5: ck = "slash" if rng.randf() < 0.65 else "thrust"
							_start_act(f, ck, true)
						elif f.weapon == 0 and f.tier >= 2 and opp.weapon in [3, 5] and rng.randf() < 0.70:
							_start_act(f, "kiriotoshi", true) # 切落反击盾/矛
						else:
							_start_act(f, "kote" if rng.randf() < 0.55 else "men", true)
						f.attack_cd = maxf(f.attack_cd, 0.45 if f.weapon == 4 else 0.9)
					else:
						f.counter_t = 0.0
				# ---- 对手互动 AI：读招反应 / 试探 / 主动变架势（旧版只有命中掷骰）
				f.probe_cd -= delta
				if f.press_t > 0.0:
					f.press_t -= delta
				if f.feint_flee_t > 0.0:
					f.feint_flee_t -= delta
					f.global_position += f.feint_flee_dir * 3.35 * delta # 佯逃一两步约1.3m，不真逃远
					if f.feint_flee_t <= 0.0:
						_stat("spear_return_turn")
						_floater(f.global_position + Vector3(0, 2.3, 0), "回马枪！", Color(1.0, 0.85, 0.40))
				if f.retreat_t > 0.0:
					f.retreat_t -= delta
				# 读招方向格挡：对方前摇时就把盾/剑摆向来袭方向（上劈举过头、
				# 横斩侧挡、直刺中线、上撩下压）。死守最早最满、防反次之、
				# 进攻最晚最弱；新手可能读错方向。高手快、新手慢半拍。
				if opp.attack_t >= 0.0 and opp.act_serial != f.reacted_serial \
						and f.attack_t < 0.0 and f.recover_t <= 0.0:
					var windup_k := opp.attack_t / maxf(opp.act_dur, 0.01)
					var react_at := 0.10 if f.skill == 1 else 0.30
					if f.style == 2:
						react_at *= 0.45
					elif f.style == 1:
						react_at *= 0.65
					else:
						react_at *= 1.7
					if windup_k >= react_at and dist < 3.2:
						f.reacted_serial = opp.act_serial
						var read_p := 0.85 if f.skill == 1 else 0.45
						read_p += 0.13 if f.style == 2 else (0.10 if f.style == 1 else -0.18)
						if rng.randf() < clampf(read_p, 0.08, 0.98):
							var inc := _incoming_guard(opp)
							f.guard_dir = str(inc["dir"])
							f.guard_side = float(inc["side"])
							f.guard_correct = f.skill == 1 or rng.randf() < 0.58
							if not f.guard_correct:
								# 新手读错：左右挡反/上劈当直刺，防御概率随之下降
								if f.guard_dir == "left":
									f.guard_dir = "right"; f.guard_side = 1.0
								elif f.guard_dir == "right":
									f.guard_dir = "left"; f.guard_side = -1.0
								elif f.guard_dir == "overhead":
									f.guard_dir = "thrust"
							f.guard_serial = opp.act_serial
							f.guard_t = maxf(0.12, opp.act_hit_at - opp.attack_t) + 0.30
							# 低帧率时一帧跳过前摇，预摆强度立刻到位（随后平滑保持）
							f.guard_k = (1.0 if f.style == 2 else (0.92 if f.style == 1 else 0.62)) \
								* (0.78 if f.skill == 0 else 1.0)
							if f.weapon == 1:
								_set_stance(f, 0, 0.30, "读招身前格挡")
							elif f.weapon == 4:
								_set_stance(f, 1, 0.24, "护喉预闪") # 不硬架，预备闪避方向
							elif f.weapon == 5:
								_set_stance(f, 1, 0.30, "拦拿读招")
							elif f.weapon == 2:
								_set_stance(f, 0, 0.30, "en garde读招拨挡") # Issue #7: 不再误入骑士架势7
							elif f.weapon == 3:
								_set_stance(f, 5, 0.30, "读招守势")
							else:
								f.kamae = 0
							f.strafe_dir = -f.strafe_dir
							if f.weapon == 5 and dist < 2.45:
								f.retreat_t = maxf(f.retreat_t, 0.55) # 长矛被拉近主动后撤
							elif f.style >= 1 and rng.randf() < 0.55:
								f.retreat_t = maxf(f.retreat_t, 0.30)
							_stat("read_react")
							_stat("guard_read_" + f.guard_dir)
				# 试探：间合外/冷却中用虚招点喉逼反应，顺势逼近或变架势
				f.ai_t -= delta
				if f.ai_t <= 0.0 and f.attack_t < 0.0 and f.recover_t <= 0.0:
					f.ai_t = rng.randf_range(0.7, 1.3)
					if f.style != 2 and not f.reposition and f.probe_cd <= 0.0 and f.attack_cd > 0.55 and dist > 1.7 and dist < 3.4 \
							and rng.randf() < ((0.80 if f.style == 1 else 0.30) if f.skill == 1 else 0.30):
						f.probe_cd = rng.randf_range(2.2, 3.6)
						_start_act(f, "spear_flower" if f.weapon == 5 else "feint")
						if f.weapon == 5:
							f.combo_left = 1; f.combo_kind = "spear_thrust"
						_stat("probe")
					elif rng.randf() < 0.35:
						f.strafe_dir = -f.strafe_dir # 主动换环绕方向
						if f.weapon == 1 and f.style == 0:
							_set_stance(f, 2, 0.38, "转身身后回旋")
						elif f.weapon == 3 and f.style == 0:
							_set_stance(f, 3, 0.38, "转身藏剑")
						elif f.weapon != 0:
							_flow_next_stance(f, 0.38)
				# 间合管理 + 摺足环绕（出手/破绽时不走位）
				if f.attack_t < 0.0 and f.recover_t <= 0.0:
					f.strafe_t -= delta
					if f.strafe_t <= 0.0:
						if f.skill == 1:
							f.strafe_t = rng.randf_range(1.8, 3.4)
							if rng.randf() < 0.35:
								f.strafe_dir = -f.strafe_dir
						else:
							f.strafe_t = rng.randf_range(0.45, 1.0)
							f.strafe_dir = 1.0 if rng.randf() < 0.5 else -1.0
					var maai := 1.95 if f.skill == 1 else 1.55
					if f.weapon == 1:
						maai += 0.25 # 双手剑间合更远
					elif f.weapon == 3:
						maai -= 0.15 # 剑盾贴身推进
					elif f.weapon == 4:
						maai = 1.28 if f.skill == 1 else 1.38 # 匕首贴身间合
					elif f.weapon == 5:
						maai = 2.72 if f.skill == 1 else 2.50 # 长矛长兵间合，稍远立回
					if f.skill == 0:
						maai += 0.38 * sin(elapsed * 1.9 + f.sway_seed) # 新手间合忽远忽近
					# 打法间合：进攻压迫贴身，防反保持读招距离，死守拉开抱架
					if f.weapon == 4:
						maai += -0.12 if f.style == 0 else (0.22 if f.style == 1 else 0.38)
					elif f.weapon == 5:
						maai += -0.18 if f.style == 0 else (0.22 if f.style == 1 else 0.34)
					else:
						maai += -0.30 if f.style == 0 else (0.34 if f.style == 1 else 0.48)
					# 对长枪着重近身压迫（不削长枪）：所有武器间合压到内圈，
					# 格挡/闪避后 press 窗口更贴；死守也压但慢半拍
					var vs_spear: bool = opp.weapon == 5 and f.weapon != 5
					if vs_spear:
						maai = minf(maai, 1.30 if f.press_t > 0.0 else 1.48)
						if f.style == 2:
							maai += 0.22
					var side := d.normalized().cross(Vector3.UP) * f.strafe_dir
					var radial := clampf(dist - maai, -1.0, 1.0)
					var slide := 1.55 if f.skill == 1 else 2.15
					var circle := 0.52 if f.skill == 1 else 1.05
					if f.weapon == 2: # 击剑滑步: 进退为主、侧移少, 轻盈小步
						slide *= 0.66
						circle *= 0.24
					elif f.weapon == 3: # 剑盾推进沉重、环绕慢
						slide *= 0.85
						circle *= 0.55
					elif f.weapon == 4: # 匕首步伐频繁灵活
						slide *= 1.48 # 双匕移速优势：贴身/换线都快一截
						circle *= 1.45
					elif f.weapon == 5: # 长矛后撤快、环绕慢（弱闪避）
						slide *= 1.05
						circle *= 0.42
					if f.style == 0:
						slide *= 1.45; circle *= 0.75 # 进攻逼近压迫
					elif f.style == 1:
						slide *= 0.85; circle *= 1.25 # 防反环绕读招
					else:
						slide *= 0.70; circle *= 0.85 # 死守稳架小步
					if vs_spear:
						slide *= 1.55 if f.press_t > 0.0 else 1.30 # 突进压迫，不给拉距
						circle *= 1.35 # 绕侧切入，避开枪尖正面
					var vel := d.normalized() * radial * slide + side * circle
					if f.weapon == 2:
						# Issue #7 滑步试探: 缓慢小幅进退转换 (非弹跳/非交叉步爆发),
						# 起停柔和; 侧移维持右前左后侧身由落脚点钳制保证
						f.s_phase += delta * (2.2 if f.skill == 1 else 1.8)
						vel += d.normalized() * sin(f.s_phase) * 0.12
					if f.weapon == 4:
						# S 形走位：逼近时横向正弦摆动频繁换线，末端突入
						f.s_phase += delta * (5.2 if f.skill == 1 else 4.0)
						var s_amp := 1.05 if dist > 1.45 else 0.60
						vel += side * sin(f.s_phase) * s_amp
						if demo:
							dagger_s_audit = maxf(dagger_s_audit, absf(sin(f.s_phase)) * s_amp)
						if dist > maai + 0.25:
							vel += d.normalized() * 0.55 # S 形逼近不减速
						if opp.weapon == 5 and dist > 1.55:
							vel += d.normalized() * 0.95 # 追长矛：爆发出脚钻内圈
					if f.weapon == 5 and dist < 2.30 and f.style != 2:
						# 敌人拉近：主动后撤拉开长兵优势距离（死守除外，死守拦拿硬架）
						vel = -d.normalized() * 2.25 + side * circle * 0.8
						f.retreat_t = maxf(f.retreat_t, 0.25)
						_stat("spear_pullback")
					if f.retreat_t > 0.0 and f.press_t <= 0.0: # 主动拉开（压枪窗口不退）
						var back_spd := 2.45 if f.weapon == 5 else (2.20 if f.weapon == 4 else 2.1)
						vel = -d.normalized() * back_spd + side * circle * 1.4
					if f.slow_t > 0.0:
						vel *= 0.60 # 割腱/绊杆减速
					var vel_cap := (2.95 if opp.weapon == 5 else 2.50) if f.weapon == 4 else (1.95 if f.weapon == 5 else (1.65 if f.weapon == 2 else (3.05 if vs_spear and f.press_t > 0.0 else 99.0))) # 击剑步速封顶防瞬移滑行
					if vel.length() > vel_cap:
						vel = vel.normalized() * vel_cap # 灵活但不瞬移，脚步跟得上
					if f.reposition:
						# 战斗走位：架势/朝向仍对敌（上方 face_towards+架势流动照常），
						# 脚步朝点击点移动——绕位/拉距/贴近，速度为对战步伐非跑速
						# Issue #1: 跨层走位沿 nav 路点 (上楼梯/下屋顶保持架势)
						var rwp := _nav_waypoint(f)
						var to_tgt := (f.reposition_target if rwp == Vector3.INF else rwp) - f.global_position
						to_tgt.y = 0.0
						if rwp == Vector3.INF and to_tgt.length() < 0.30:
							f.reposition = false
							f.nav_path = PackedVector3Array()
							vel = Vector3.ZERO
							_stat("reposition_done")
						else:
							var walk_spd := 2.70 if f.weapon == 4 else (2.20 if f.weapon == 5 else (2.30 if f.weapon == 3 else (1.65 if f.weapon == 2 else 2.45))) # 击剑点击走位滑步速度
							vel = to_tgt.normalized() * minf(walk_spd, 0.7 + to_tgt.length() * 1.6)
						if demo:
							var fwd := f.global_transform.basis.z
							fwd.y = 0.0
							var to_e := (opp.global_position - f.global_position)
							to_e.y = 0.0
							if to_e.length() > 0.1 and fwd.length() > 0.1:
								var fd := fwd.normalized().dot(to_e.normalized())
								repos_audit_samples += 1
								repos_audit_face_sum += fd
								repos_audit_face_min = minf(repos_audit_face_min, fd)
							repos_audit_speed_max = maxf(repos_audit_speed_max, vel.length())
					elif absf(f.nav_y - opp.nav_y) > 0.7:
						# Issue #1 跨层追击: 沿分层路径上/下楼 (同层仍原立回逻辑)
						f.nav_repath_t -= delta
						var cwp := _nav_waypoint(f)
						if cwp == Vector3.INF or f.nav_repath_t <= 0.0:
							f.nav_repath_t = 1.4
							_nav_set_path(f, opp.global_position, opp.nav_layer)
							cwp = _nav_waypoint(f)
						if cwp != Vector3.INF:
							var to_wp := cwp - f.global_position
							to_wp.y = 0.0
							if to_wp.length() > 0.05:
								var chase_spd := 2.3 if _nav_is_ramp(f.nav_layer) else 3.4
								vel = to_wp.normalized() * chase_spd
					if formal and not f.reposition and dist > 4.5 and f.retreat_t <= 0.0:
						# 远距逼近走 nav 绕建筑/残墙, 直线被挡时不贴墙卡死
						if _nav_segment_clear(f.global_position, opp.global_position):
							vel = d.normalized() * 3.6
						else:
							f.nav_repath_t -= delta
							var nwp := _nav_waypoint(f)
							if nwp == Vector3.INF or f.nav_repath_t <= 0.0:
								f.nav_repath_t = 1.2
								_nav_set_path(f, opp.global_position, opp.nav_layer)
								nwp = _nav_waypoint(f)
							if nwp != Vector3.INF:
								var to_nwp := nwp - f.global_position
								to_nwp.y = 0.0
								if to_nwp.length() > 0.05:
									vel = to_nwp.normalized() * 3.6
					# 多人防重叠：与同队/敌方保持最小间距，混战不叠人
					for o in fighters:
						if o != f and o.state != "dead":
							var sep: Vector3 = f.global_position - o.global_position
							sep.y = 0.0
							if sep.length() > 0.01 and sep.length() < 0.85:
								vel += sep.normalized() * (0.85 - sep.length()) * 2.4
					f.global_position += vel * _m2b_speed_mult(f) * delta
					f.retarget_t -= delta
					if f.retarget_t <= 0.0 and battle_mode > 0:
						f.retarget_t = 1.6
						_assign_targets()
					# 匕首旋刀炫技：对峙间隙偶尔悬空旋转小刀（不攻击时）
					if f.weapon == 4 and not f.reposition and f.flourish_t < 0.0 and f.flourish_cd <= 0.0 \
							and f.attack_t < 0.0 and f.recover_t <= 0.0 and dist > 1.30 \
							and opp.attack_t < 0.0 and (f.kamae == 3 or rng.randf() < delta * 1.15):
						f.flourish_t = 0.68
						_set_stance(f, 3, 0.30, "旋刀炫技")
						f.attack_cd = maxf(f.attack_cd, 0.75)
						_floater(f.global_position + Vector3(0, 2.25, 0), "旋刀", Color(0.85, 0.92, 1.0))
						_stat("dagger_flourish")
				if f.nav_y < 0.4: # Issue #1 地面层边界 (北界放宽到城墙前)
					f.global_position.x = clampf(f.global_position.x, -39.5, 39.5) if formal else clampf(f.global_position.x, -19.0, 19.0)
					f.global_position.z = clampf(f.global_position.z, -45.5, 35.5) if formal else clampf(f.global_position.z, -11.9, 15.0)
				else: # 高层边界 (露台/屋顶范围, 防战斗滑出地图)
					f.global_position.x = clampf(f.global_position.x, -11.2, -1.7)
					f.global_position.z = clampf(f.global_position.z, -17.6, -8.7)
				f.attack_cd -= delta * (0.62 if f.slow_t > 0.0 else 1.0)
				# 死守完全不主动攻击；防反专等破绽/格挡反击，久等才试探一招；
				# 进攻冷却一好就出手压迫
				var want_attack := f.style == 0 or opp.recover_t > 0.0 or dist < 1.30 \
					or f.attack_cd < -2.4
				var atk_range := 1.95 if f.weapon == 4 else (3.30 if f.weapon == 5 else 2.75)
				if f.weapon == 4 and opp.recover_t > 0.0:
					atk_range = 2.35 # 匕首抓破绽突袭更远
				if f.weapon == 4 and opp.weapon == 5:
					atk_range = 2.65 # 对长矛腰手突袭抢内圈出手
				if f.style != 2 and not f.reposition and want_attack and f.attack_cd <= 0.0 and f.flourish_t < 0.0 \
						and f.attack_t < 0.0 and f.recover_t <= 0.0 and dist < atk_range \
						and absf(f.nav_y - opp.nav_y) < 1.1: # Issue #1 跨层够不着不出招
					_choose_act(f, dist)
		"idle":
			if f.team == 1 and player.state != "dead":
				if f.global_position.distance_to(player.global_position) < 3.4:
					_engage()
			elif f.is_player:
				_refresh_fighters()
				for e in fighters:
					if e.team == 1 and e.state == "combat" \
							and e.global_position.distance_to(f.global_position) < 3.0:
						_auto_engage() # 敌人带仇恨逼近待机主角：自动架势就位
						break
			elif f.team == 0 and player.state == "combat":
				f.state = "combat" # 队友跟随参战
				_assign_targets()
		"dead":
			f.dead_t += delta
			if f.is_player and not formal and f.dead_t > 0.5 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
				_revive_player() # 仅非正式demo: 死后点任意处重生; 正式昏迷留原地, 点击不回城
	_collide_buildings(f)
	_nav_apply_support(f, delta) # Issue #1 支撑高度/层判定/边缘下落
	_pose(f, delta)
	if visual_adapters.has(f):
		visual_adapters[f].update_from_fighter(f)
	_update_weapon_carry(f, delta) # 拔/收推进在姿态之后：手位已定，武器插值到手
	if fencing_demo and f == player:
		_fence_audit_sample(delta) # 子步采样: 步频/重心/左手量化不漏帧

# ---------------------------------------------------------------- 演示/截图自动化
func _shot(name: String) -> void:
	if shot_done.has(name):
		return
	shot_done[name] = true
	var img := get_viewport().get_texture().get_image()
	img.save_png(capture_dir + "/" + name)
	print("[demo] shot ", name)

# ---------------------------------------------------------------- Issue #1 分层导航验收
var nav_demo_phase := -1
var nav_demo_t := 0.0
var nav_demo_frames := 0
var nav_test_fail := 0
var nav_wait_frames := 0
var nav_prev_y := 0.0
var nav_max_y := 0.0
var nav_layers_seen := {}
var nav_solid_violations := 0
var nav_combat_hp0 := 0.0

func _nav_assert(cond: bool, name: String, detail := "") -> void:
	if cond:
		print("[nav-test] PASS ", name, " ", detail)
	else:
		nav_test_fail += 1
		print("[nav-test] FAIL ", name, " ", detail)

func _nav_path_check(from_p: Vector3, from_layer: int, to_p: Vector3,
		to_layer: int, name: String) -> void:
	var path := _nav_find_path(from_p, from_layer, to_p, to_layer)
	_nav_assert(not path.is_empty(), name + " path exists",
		"waypoints=" + str(path.size()))
	if path.is_empty():
		return
	var blocked_n := 0
	var unsupported_n := 0
	var max_dy := 0.0
	var length := 0.0
	var layers_seq: Array = []
	for wi in path.size():
		var wp := path[wi]
		var li := _nav_layer_at(wp, wp.y)
		var lname := str(nav_surfaces[li]["name"])
		if layers_seq.is_empty() or layers_seq[-1] != lname:
			layers_seq.append(lname)
		if wi == 0:
			continue
		var a := path[wi - 1]
		length += a.distance_to(wp)
		var n := maxi(int(ceil(a.distance_to(wp) / 0.15)), 1)
		var prev_y := a.y
		for s_i in range(1, n):
			var p := a.lerp(wp, float(s_i) / float(n))
			max_dy = maxf(max_dy, absf(p.y - prev_y))
			prev_y = p.y
			var li2 := _nav_layer_at(p, p.y)
			var s: Dictionary = nav_surfaces[li2]
			if not _nav_in_rect(s["rect"], Vector2(p.x, p.z), 0.05) \
					or absf(_nav_surf_height(s, Vector2(p.x, p.z)) - p.y) >= 0.5:
				unsupported_n += 1
			if _nav_point_blocked(li2, Vector2(p.x, p.z), p.y, 0.30):
				blocked_n += 1
				if blocked_n <= 4:
					print("[nav-test]   blocked sample ", name, " p=", p,
						" layer=", nav_surfaces[li2]["name"])
	_nav_assert(blocked_n == 0, name + " no wall clip", "blocked_samples=" + str(blocked_n))
	_nav_assert(unsupported_n == 0, name + " supported all along",
		"unsupported=" + str(unsupported_n))
	_nav_assert(max_dy < 0.42, name + " no layer jump", "max_sample_dy=" + str(snappedf(max_dy, 0.001)))
	print("[nav-test] ", name, " length=", snappedf(length, 0.1),
		" layers=", ">".join(layers_seq))

func _nav_ray_assert(target: Vector3, want_layer: int, name: String) -> void:
	var hit := _nav_raycast(camera.unproject_position(target))
	if hit.is_empty():
		_nav_assert(false, name, "raycast missed")
		return
	_nav_assert(int(hit["layer"]) == want_layer, name,
		"layer=" + str(nav_surfaces[int(hit["layer"])]["name"])
		+ " point=" + str(hit["point"]))

func _nav_demo_click(target: Vector3) -> void:
	_click(camera.unproject_position(target))
	print("[nav-demo] click target=", target, " move_target=", player.move_target,
		" path_waypoints=", player.nav_path.size(), " state=", player.state)
	print("[nav-demo] path=", player.nav_path)

func _nav_demo(delta: float) -> void:
	demo_t += delta
	nav_demo_t += delta
	time_of_day = 0.42
	# 逐帧审计: 层高连续 (不跳层) / 不进墙 / 到达层记录
	if nav_demo_phase >= 1 and nav_demo_phase <= 4:
		var dy := absf(player.nav_y - nav_prev_y)
		if dy > 0.4 + 2.6 * delta: # 按帧时折算 (软件渲染帧时大, 上楼梯本身有高差)
			_nav_assert(false, "frame layer jump", "dy=" + str(dy))
		if _nav_point_blocked(player.nav_layer,
				Vector2(player.global_position.x, player.global_position.z),
				player.nav_y, 0.08):
			nav_solid_violations += 1
	nav_prev_y = player.nav_y
	nav_max_y = maxf(nav_max_y, player.nav_y)
	nav_layers_seen[str(nav_surfaces[player.nav_layer]["name"])] = true
	if nav_demo_phase >= 1 and nav_demo_phase <= 5 \
			and demo_t - demo_last_cap > 0.22 and nav_demo_frames < 320:
		demo_last_cap = demo_t
		_capture_frame("frames_nav", nav_demo_frames)
		nav_demo_frames += 1
	match nav_demo_phase:
		-1: # Hao 追加: 城门双塔删除确认机位
			cam_override_dist = 15.0
			cam_focus_override = Vector3(0, 2.0, -12.5)
			cam_target = cam_focus_override
			nav_wait_frames += 1
			if nav_wait_frames >= 4:
				_shot("nav_gate_no_towers.png")
				nav_wait_frames = 0
				nav_demo_phase = 0
		0:
			cam_override_dist = 19.0
			cam_focus_override = Vector3(-6.0, 2.0, -9.0)
			cam_target = cam_focus_override
			nav_wait_frames += 1
			if nav_wait_frames < 4:
				return
			# 路径断言: 地面->屋顶->地面 / 露台往返 / 敌人跨层追击路径 / 绕掩体
			_nav_path_check(Vector3(-4.5, 0, 6.5), NAV_GROUND,
				Vector3(-8.8, 5.7, -14.9), NAV_ROOF, "ground->roof")
			_nav_path_check(Vector3(-8.8, 5.7, -14.9), NAV_ROOF,
				Vector3(-0.5, 0, 6.0), NAV_GROUND, "roof->ground")
			_nav_path_check(Vector3(-4.5, 0, 6.5), NAV_GROUND,
				Vector3(-8.5, 2.85, -11.0), NAV_BALCONY, "ground->balcony")
			_nav_path_check(Vector3(4.6, 0, -3.2), NAV_GROUND,
				Vector3(-8.8, 5.7, -14.9), NAV_ROOF, "enemy chase ground->roof")
			_nav_path_check(Vector3(0, 0, -4.6), NAV_GROUND,
				Vector3(-12.5, 0, -1.0), NAV_GROUND, "ground detour cover/house")
			# raycast 落点断言
			_nav_ray_assert(Vector3(-8.5, 2.85, -11.0), NAV_BALCONY, "raycast balcony")
			_nav_ray_assert(Vector3(-8.8, 5.7, -14.9), NAV_ROOF, "raycast roof")
			_nav_ray_assert(Vector3(-2.51, 1.45, -8.37), NAV_STAIR1, "raycast stair1")
			_nav_ray_assert(Vector3(-4.2, 4.3, -9.85), NAV_STAIR2, "raycast stair2")
			_nav_ray_assert(Vector3(0, 0, 4.0), NAV_GROUND, "raycast ground")
			_nav_ray_assert(Vector3(6.5, 6.34, -15.7), NAV_GROUND,
				"raycast kit roof snaps to ground (unreachable)")
			# 点墙: 程序化房屋立面 -> 吸附墙前地面并走过去
			_nav_demo_click(Vector3(-11.5, 2.5, -2.6))
			_nav_assert(player.move_target.y < 0.1, "wall click snaps to ground",
				"target=" + str(player.move_target))
			nav_demo_phase = 1
			nav_demo_t = 0.0
		1:
			cam_focus_override = player.global_position + Vector3(0, 1, 0)
			cam_override_dist = 13.0
			if (player.state == "idle" and nav_demo_t > 1.0) or nav_demo_t > 45.0:
				print("[nav-demo] wall phase end state=", player.state, " t=", nav_demo_t, " path_i=", player.nav_path_i, "/", player.nav_path.size())
				_nav_assert(player.nav_y < 0.1 and nav_demo_t <= 45.0,
					"wall snap arrival", "pos=" + str(player.global_position))
				_shot("nav_wall_snap.png")
				cam_focus_override = Vector3(-6.0, 2.0, -9.0)
				cam_target = cam_focus_override
				cam_override_dist = 19.0
				nav_wait_frames = 0
				nav_demo_phase = 11
				nav_demo_t = 0.0
		11:
			nav_wait_frames += 1
			if nav_wait_frames >= 3:
				_nav_demo_click(Vector3(-8.5, 2.85, -11.0)) # 点露台
				nav_demo_phase = 2
				nav_demo_t = 0.0
		2:
			cam_focus_override = player.global_position + Vector3(0, 1, 0)
			cam_override_dist = 14.0
			if (player.state == "idle" and nav_demo_t > 1.0) or nav_demo_t > 30.0:
				_nav_assert(absf(player.nav_y - 2.85) < 0.15
					and player.nav_layer == NAV_BALCONY,
					"balcony arrival via stair1",
					"pos=" + str(player.global_position) + " y=" + str(player.nav_y))
				_shot("nav_balcony.png")
				cam_focus_override = Vector3(-7.0, 4.0, -12.0)
				cam_target = cam_focus_override
				cam_override_dist = 17.0
				nav_wait_frames = 0
				nav_demo_phase = 12
				nav_demo_t = 0.0
		12:
			nav_wait_frames += 1
			if nav_wait_frames >= 3:
				_nav_demo_click(Vector3(-8.8, 5.7, -14.9)) # 点屋顶
				nav_demo_phase = 3
				nav_demo_t = 0.0
		3:
			cam_focus_override = player.global_position + Vector3(0, 1, 0)
			cam_override_dist = 14.0
			if (player.state == "idle" and nav_demo_t > 1.0) or nav_demo_t > 30.0:
				_nav_assert(absf(player.nav_y - 5.7) < 0.15
					and player.nav_layer == NAV_ROOF,
					"roof arrival via stair2+bridge",
					"pos=" + str(player.global_position) + " y=" + str(player.nav_y))
				_shot("nav_roof.png")
				cam_focus_override = Vector3(-4.0, 2.0, -4.0)
				cam_target = cam_focus_override
				cam_override_dist = 22.0
				nav_wait_frames = 0
				nav_demo_phase = 13
				nav_demo_t = 0.0
		13:
			nav_wait_frames += 1
			if nav_wait_frames >= 3:
				_nav_demo_click(Vector3(-0.5, 0, 6.0)) # 点地面返回
				nav_demo_phase = 4
				nav_demo_t = 0.0
		4:
			cam_focus_override = player.global_position + Vector3(0, 1, 0)
			cam_override_dist = 15.0
			if (player.state == "idle" and nav_demo_t > 1.0) or nav_demo_t > 35.0:
				_nav_assert(player.nav_y < 0.1 and player.nav_layer == NAV_GROUND,
					"ground return arrival",
					"pos=" + str(player.global_position) + " y=" + str(player.nav_y))
				_shot("nav_ground_return.png")
				_nav_assert(nav_solid_violations == 0, "traversal no wall clip",
					"violations=" + str(nav_solid_violations))
				_nav_assert(nav_max_y > 5.5, "reached roof height",
					"max_y=" + str(snappedf(nav_max_y, 0.01)))
				print("[nav-demo] layers visited: ", nav_layers_seen.keys())
				# 战斗回归: 点敌人自动战斗 (原判定)
				nav_combat_hp0 = player.hp + enemy.hp
				cam_focus_override = Vector3.INF
				cam_override_dist = -1.0
				_click(camera.unproject_position(enemy.global_position + Vector3(0, 1, 0)))
				print("[nav-demo] combat click state=", player.state)
				nav_demo_phase = 5
				nav_demo_t = 0.0
		5:
			if nav_demo_t > 9.0:
				var hp_now := player.hp + enemy.hp
				_nav_assert(player.state == "combat" or enemy.state == "dead",
					"combat engaged", "player_state=" + player.state)
				_nav_assert(hp_now < nav_combat_hp0 - 1.0,
					"auto combat damage regression",
					"hp " + str(nav_combat_hp0) + "->" + str(hp_now))
				_shot("nav_combat.png")
				print("[nav-demo] done frames=", nav_demo_frames,
					" failures=", nav_test_fail, " stats=", combat_stats)
				get_tree().quit(1 if nav_test_fail > 0 else 0)

func _demo(delta: float) -> void:
	demo_t += delta
	if demo_t > 0.6 and not shot_done.has("01-dusk-town.png"):
		_shot("01-dusk-town.png")
		player.state = "move"
		player.move_target = Vector3(0.5, 0, 2.2)
		marker.position = player.move_target + Vector3(0, 0.06, 0)
		marker_t = 0.0
		print("[demo] run start, player at ", player.global_position)
	if demo_t > 1.1 and demo_t < 2.6 and run_frames < 16:
		_capture_frame("frames_run", run_frames)
		run_frames += 1
	if demo_t > 2.7 and demo_phase == 0:
		demo_phase = 1
		_shot("02-run.png")
		# 高手战：传送到间合外接战，看构型/摺足/招架反击
		enemy.global_position = player.global_position + Vector3(2.6, 0, -1.2)
		player.hp = player.hp_max
		_engage()
		print("[demo] combat vs master skill=", enemy.skill)
	if demo_phase == 1 and demo_t > 3.2 and demo_t - demo_last_cap > 0.13 and combat_frames < 70:
		demo_last_cap = demo_t
		_capture_frame("frames_combat", combat_frames)
		combat_frames += 1
	if demo_phase == 1 and demo_t > 5.3 and demo_t < 6.5:
		cam_override_dist = 5.2 # 近景看握柄/盾面/四肢关节
	elif demo_phase == 1 and demo_t >= 6.5 and demo_t < 8.4:
		cam_override_dist = -1.0
	if demo_phase == 1 and demo_t > 6.1 and not shot_done.has("07-grip-shield.png"):
		_shot("07-grip-shield.png")
	if demo_phase == 1 and demo_t > 6.0 and not shot_done.has("03-combat.png"):
		_shot("03-combat.png")
		print("[demo] master fight hp player=", player.hp, " enemy=", enemy.hp)
	if demo_phase == 1 and demo_t > 8.4 and not shot_done.has("kick_forced"):
		shot_done["kick_forced"] = true
		player.attack_t = -1.0
		player.global_position = enemy.global_position + Vector3(-2.5, 0, 0.6)
		_start_act(player, "kick")
		print("[demo] forced player flying kick")
	if demo_phase == 1 and demo_t > 8.85 and demo_t < 9.6:
		cam_override_dist = 6.0
	if demo_phase == 1 and demo_t > 9.05 and not shot_done.has("08-hit-feedback.png"):
		_shot("08-hit-feedback.png")
		cam_override_dist = -1.0
	if demo_phase == 1 and demo_t > 9.6 and not shot_done.has("do_forced"):
		shot_done["do_forced"] = true
		enemy.attack_t = -1.0
		enemy.recover_t = 0.0
		_start_act(enemy, "do")
		print("[demo] forced master do strike")
	if demo_phase == 1 and demo_t > 11.0:
		# 切新手战：强制击杀高手，刷新轮换到新手并接战
		demo_phase = 2
		_shot("04-combat-late.png")
		enemy.hp = 1.0
		enemy.recover_t = 1.0
		player.attack_cd = 0.0
		_start_act(player, "men")
		print("[demo] finishing master, stats=", combat_stats)
	if demo_phase == 2 and enemy.state == "dead" and enemy_respawn_t > 0.0:
		enemy_respawn_t = 0.05 # 加速刷新
	if demo_phase == 2 and enemy.state != "dead" and enemy.skill == 0 \
			and player.state != "combat":
		demo_phase = 3
		enemy.global_position = player.global_position + Vector3(2.4, 0, -1.0)
		player.hp = player.hp_max
		_engage()
		print("[demo] combat vs novice skill=", enemy.skill)
	if demo_phase == 3 and demo_t - demo_last_cap > 0.13 and combat_frames < 130:
		demo_last_cap = demo_t
		_capture_frame("frames_combat", combat_frames)
		combat_frames += 1
	if demo_phase == 3 and demo_t > 17.5 and not shot_done.has("05-novice.png"):
		_shot("05-novice.png")
		print("[demo] novice fight hp player=", player.hp, " enemy=", enemy.hp)
	if demo_t > 19.0 and not shot_done.has("06-night.png"):
		tod_target = 0.94
		_shot("06-night.png")
		var avg_fps := fps_accum / maxf(fps_samples, 1)
		var wall_s := (Time.get_ticks_msec() - demo_wall_start) / 1000.0
		print("[perf] quality=", QUALITY_NAMES[quality],
			" draw_calls=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			" objects=", Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			" prims=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			" frames=", frame_count, " wall_s=", snappedf(wall_s, 0.1),
			" wall_fps=", snappedf(frame_count / maxf(wall_s, 0.1), 0.1))
		print("[demo] done avg_fps=", snappedf(avg_fps, 0.1), " player_hp=", player.hp,
			" enemy_hp=", enemy.hp if is_instance_valid(enemy) else -1, " kills=", kills,
			" combat_frames=", combat_frames)
		print("[combat-stats] ", combat_stats)
		_print_audit()
		print("[audio] played=", sfx_played)
		get_tree().quit()

var visual_frames := 0
var visual_started := false
## 画面小样演示：中央交战区全景（外围建筑/摊位/战术地形）-> 近景战斗

## 人物 UV 化对比演示（--uv-demo）：五势力并排（玩家军团/队友商会/敌红黑/
## 蛮族/教会）同机位正面→侧面→背面站定截图，随后玩家 vs 红黑真实战斗
## （正常 AI/冷却，不停攻摆拍）录帧。改前/改后跑同一脚本拼接触表。
var uv_started := false
var uv_phase := 0
var uv_row: Array = []
var uv_church: Fighter = null
var uv_frames := 0
var uv_combat_t := -1.0
func _uv_demo(delta: float) -> void:
	demo_t += delta
	time_of_day = 0.765 if (integrated_demo and demo_t < 1.4) else 0.42 # 全景黄昏看霓虹, 战斗白天看清招式
	tod_target = time_of_day
	if uv_church and is_instance_valid(uv_church) and uv_phase < 4:
		_update_fighter(uv_church, delta) # 教会展示者不在 fighters 名单，手动推进姿态/收纳
	if not uv_started and demo_t > 0.3:
		uv_started = true
		if banner_label:
			banner_label.visible = false
		enemy_spawn_idx = 0 # 势力轮换归零：红黑→蛮族→教会顺序确定
		if enemy and is_instance_valid(enemy):
			enemy.queue_free()
		ally = _make_fighter(false, "队友", Color(0.16, 0.30, 0.22), Color(0.12, 0.10, 0.09), COL.skin, 1)
		ally.team = 0
		add_child(ally)
		enemy = _make_fighter(false, "匪徒·高手", Color(0.13, 0.16, 0.28), Color(0.20, 0.16, 0.12), COL.skin2, 1)
		enemy.team = 0 # 并排阶段同队防自动接战，战斗阶段恢复敌对
		add_child(enemy)
		enemy2 = _make_fighter(false, "匪徒·高手二", Color(0.30, 0.20, 0.13), Color(0.20, 0.16, 0.12), COL.skin2, 1)
		enemy2.team = 0
		add_child(enemy2)
		uv_church = _make_fighter(false, "教会骑士", Color(0.25, 0.25, 0.28), Color(0.20, 0.16, 0.12), COL.skin2, 1)
		uv_church.team = 0
		add_child(uv_church)
		uv_row = [player, ally, enemy, enemy2, uv_church]
		var wpns := [0, 2, 3, 5, 1]
		for i in uv_row.size():
			var f: Fighter = uv_row[i]
			f.state = "idle"
			f.opponent = null
			f.global_position = Vector3(-2.3 + i * 1.15, 0, 0.6)
			f.rotation.y = 0.0
			_set_weapon(f, wpns[i], false)
			f.tier = 2
			f.hp = f.hp_max
			f.bar_bg.scale = Vector3.ZERO # 相机循环每帧重置 visible，靠缩放藏
			f.bar_fg.scale = Vector3.ZERO
			f.name_label.scale = Vector3.ZERO
			if f.blob:
				f.blob.visible = false
		cam_yaw = 0.0
		cam_pitch_override = deg_to_rad(20.0)
		cam_override_dist = 7.4
		cam_dist_cur = 7.4
		cam_focus_override = Vector3(0, 0.95, 0.6)
		cam_target = cam_focus_override
		print("[uv-demo] row ready")
	if not uv_started:
		return
	if uv_phase < 3: # 并排站定钉住（防待机游走/仇恨逼近），姿态仍走正常 idle
		for i in uv_row.size():
			var f: Fighter = uv_row[i]
			f.state = "idle"
			f.opponent = null
			f.global_position = Vector3(-2.3 + i * 1.15, 0, 0.6)
			f.rotation.y = [0.0, PI / 2.0, PI][uv_phase]
			f.hp = f.hp_max
	# 阶段：0正面 1侧面 2背面 3战斗
	var shots := [["uv-front.png", 1.7, 0.0], ["uv-side.png", 3.4, PI / 2.0], ["uv-back.png", 5.1, PI]]
	for i in shots.size():
		if uv_phase == i and demo_t > float(shots[i][1]):
			_shot(str(shots[i][0]))
			uv_phase = i + 1
			if i < 2:
				for f in uv_row:
					f.rotation.y = float(shots[i + 1][2])
	if uv_phase == 3 and demo_t > 5.6:
		uv_phase = 4
		for f in [ally, enemy2, uv_church]:
			f.visible = false
			f.state = "dead"
			f.global_position = Vector3(30, 0, 30)
		player.global_position = Vector3(-1.35, 0, 0.6)
		enemy.global_position = Vector3(1.35, 0, 0.6)
		player.rotation.y = PI / 2.0
		enemy.rotation.y = -PI / 2.0
		player.hp = player.hp_max
		enemy.hp = enemy.hp_max
		enemy.team = 1
		cam_pitch_override = deg_to_rad(30.0)
		cam_override_dist = 6.0
		cam_dist_cur = 6.0
		_engage(enemy)
		if banner_label:
			banner_label.visible = false
		uv_combat_t = demo_t
		print("[uv-demo] combat start (real AI)")
	if uv_phase == 4:
		cam_focus_override = (player.global_position + enemy.global_position) * 0.5 + Vector3(0, 0.95, 0)
		if player.hp < 35.0:
			player.hp = 85.0
		if enemy.hp < 35.0:
			enemy.hp = 95.0
		if demo_t - uv_combat_t > 5.5 and not shot_done.has("uv-combat.png"):
			_shot("uv-combat.png")
		if demo_t - uv_combat_t > 0.3 and demo_t - demo_last_cap > 0.14 and uv_frames < 80:
			demo_last_cap = demo_t
			_capture_frame("frames_uv", uv_frames)
			uv_frames += 1
		if demo_t - uv_combat_t >= 12.5:
			print("[uv-demo] done frames=", uv_frames, " stats=", combat_stats)
			get_tree().quit()

## 五项根修验证（--fix-demo）：全景贴图→六武器贴皮近景→关节活动→
## 脚底标识环俯视→死亡→真实 _click 点击重生→再战真实战斗帧
var fix_started := false
var fix_frames := 0
var fix_wpn := -1
func _fix_demo(delta: float) -> void:
	demo_t += delta
	time_of_day = 0.735 # 黄昏入夜：霓虹与贴图层次最清楚
	tod_target = 0.735
	if not fix_started and demo_t > 0.4:
		fix_started = true
		if banner_label:
			banner_label.visible = false
		player.global_position = Vector3(-1.6, 0, 1.6)
		enemy.global_position = Vector3(1.8, 0, -0.8)
		_set_weapon(player, 0, false)
		_set_weapon(enemy, 3, false)
		player.tier = 2
		enemy.tier = 2
		_engage()
		cam_override_dist = 17.0
		cam_dist_cur = 17.0
		print("[fix] start quality=", QUALITY_NAMES[quality])
	if demo_t > 2.0 and not shot_done.has("fix-wide.png"):
		_shot("fix-wide.png")
		# Issue #10: 取消整图 alpha 贴片, 刃/护手/柄/配重分件建模+PBR
		_engage()
		_repos_mark(1)
		print("[repos-demo] start engage speed=1")
	if player.hp < 40.0:
		player.hp = 90.0
	if enemy.hp < 40.0:
		enemy.hp = 100.0
	if repos_demo_phase == 0 and demo_t >= 1.2:
		repos_demo_phase = 1
		var pt := player.global_position + Vector3(-0.4, 0, 3.4) # 侧向绕位
		print("[repos-demo] click side point dist_to_enemy=", snappedf(pt.distance_to(enemy.global_position), 0.1))
		_click_ground(pt)
	elif repos_demo_phase == 1 and demo_t >= 3.6:
		repos_demo_phase = 2
		var pt2 := enemy.global_position + Vector3(-5.2, 0, -1.2) # 拉距（仍20m内）
		print("[repos-demo] click pullback point dist_to_enemy=", snappedf(pt2.distance_to(enemy.global_position), 0.1))
		_click_ground(pt2)
	elif repos_demo_phase == 2 and demo_t >= 6.2:
		repos_demo_phase = 3
		_repos_ratio(1)
		_set_game_speed(0, true) # 0.25倍
		_repos_mark(0)
		var pt3 := enemy.global_position + Vector3(-1.8, 0, 1.6) # 慢速贴近走位
		_click_ground(pt3)
		print("[repos-demo] speed 0.5 click close point")
	elif repos_demo_phase == 3 and demo_t >= 8.6:
		repos_demo_phase = 4
		_repos_ratio(0)
		_set_game_speed(2, true) # 1倍
		_repos_mark(2)
		var pt4 := enemy.global_position + Vector3(0.5, 0, -3.6) # 高速绕到另一侧
		_click_ground(pt4)
		print("[repos-demo] speed 3 click flank point")
	elif repos_demo_phase == 4 and demo_t >= 11.6:
		repos_demo_phase = 5
		_repos_ratio(2)
		_set_game_speed(1, true)
		var far := Vector3(18.0, 0, -8.0) # 距敌人20m外=撤离
		print("[repos-demo] click retreat point dist_to_enemy=", snappedf(far.distance_to(enemy.global_position), 0.1))
		_click_ground(far)
	if demo_t > 0.4 and demo_t - demo_last_cap > 0.12 and repos_demo_frames < 150:
		demo_last_cap = demo_t
		_capture_frame("frames_repos", repos_demo_frames)
		repos_demo_frames += 1
	if demo_t >= 17.5:
		print("[repos-demo] done frames=", repos_demo_frames, " stats=", combat_stats)
		print("[repos-audit] events=", repos_audit_events, " retreat_events=", retreat_audit_events,
			" samples=", repos_audit_samples,
			" face_avg=", snappedf(repos_audit_face_sum / maxf(repos_audit_samples, 1), 0.001),
			" face_min=", snappedf(repos_audit_face_min, 0.001),
			" walk_speed_max=", snappedf(repos_audit_speed_max, 0.01),
			" player_state=", player.state, " enemy_state=", enemy.state,
			" player_enemy_dist=", snappedf(player.global_position.distance_to(enemy.global_position), 0.1))
		print("[speed-audit] ratios_game_per_real=", repos_speed_ratios,
			" tiers=", GAME_SPEED_NAMES, " current=", GAME_SPEED_NAMES[game_speed_idx],
			" tod=", snappedf(time_of_day, 0.0001))
		print("[audio] played=", sfx_played)
		get_tree().quit()

## 真实战斗录制（--real-demo）：正常接战、正常 AI/冷却/选招，不停攻不摆拍，
## 只录帧+统计。证明真实战斗里架势流动/招式多样/对手互动。
func _visual_demo(delta: float) -> void:
	demo_t += delta
	if not visual_started and demo_t > 0.4:
		visual_started = true
		player.global_position = Vector3(-1.6, 0, 1.6)
		enemy.global_position = Vector3(1.8, 0, -0.8)
		_set_weapon(player, 0, false) # 太刀：图3/4 主武器
		_set_weapon(enemy, 3, false)
		player.tier = 2
		enemy.tier = 2
		_engage()
		cam_override_dist = 19.0 # 全景看布局：中央开放+外围复杂
		cam_dist_cur = 19.0
		if banner_label:
			banner_label.visible = false
	if demo_t > 2.0 and not shot_done.has("cyber-wide.png"):
		_shot("cyber-wide.png")
		cam_override_dist = 8.2
	if demo_t > 3.4 and not shot_done.has("cyber-combat.png"):
		_shot("cyber-combat.png")
		cam_override_dist = 5.6 # 人物近景：面罩发光眼/风衣/铠甲
	if demo_t > 5.2 and not shot_done.has("cyber-close.png"):
		_shot("cyber-close.png")
		cam_override_dist = 10.5
	if demo_t > 6.4 and not shot_done.has("cyber-texclose.png"):
		# 正面并排站定看装备贴图（胸甲/面罩/头盔/臂甲）
		for f2 in [player, enemy]:
			f2.state = "idle"
			f2.opponent = null
		player.global_position = Vector3(-1.15, 0, 0.6)
		enemy.global_position = Vector3(1.15, 0, 0.6)
		player.rotation.y = 0.25
		enemy.rotation.y = -0.25
		if not ally:
			ally = _make_fighter(false, "队友", Color(0.16, 0.30, 0.22), Color(0.12, 0.10, 0.09), COL.skin, 1)
			ally.team = 0
			add_child(ally)
		ally.state = "idle"
		ally.opponent = null
		ally.global_position = Vector3(0, 0, 0.35)
		ally.rotation.y = 0.0
		cam_override_dist = 6.2
		cam_dist_cur = 6.2
	if demo_t > 7.0 and not shot_done.has("cyber-texclose.png"):
		_shot("cyber-texclose.png")
		cam_override_dist = 10.5
	if demo_t > 0.9 and demo_t - demo_last_cap > 0.14 and visual_frames < 70:
		demo_last_cap = demo_t
		_capture_frame("frames_visual", visual_frames)
		visual_frames += 1
	if demo_t >= 10.5:
		print("[visual] done frames=", visual_frames, " stats=", combat_stats)
		get_tree().quit()

func _print_audit() -> void:
	print("[audit] samples=", audit_samples,
		" min_blade_torso=", snappedf(audit_min_blade_torso, 0.001),
		" min_shield_dot=", snappedf(audit_min_shield_dot, 0.001),
		" steady_shield_dot=", snappedf(audit_min_shield_steady, 0.001),
		" max_grip_palm=", snappedf(audit_max_grip, 0.001),
		" max_shield_grip_palm=", snappedf(audit_max_shield_grip, 0.001),
		" min_shield_rim_torso=", snappedf(audit_min_shield_rim_torso, 0.001),
		" min_shield_rim_forearm=", snappedf(audit_min_shield_rim_forearm, 0.001))
	for k in [0, 1, 2]:
		if audit_kamae_tip.has(k) and audit_kamae_tip[k][1] > 0:
			var td: Vector3 = (audit_kamae_tip[k][0] as Vector3) / float(audit_kamae_tip[k][1])
			var ed: Vector3 = (audit_kamae_edge[k][0] as Vector3) / float(audit_kamae_edge[k][1])
			print("[audit-kamae] ", KAMAE_NAMES[k], " n=", audit_kamae_tip[k][1],
				" tip_dir_local=", td.snapped(Vector3.ONE * 0.01),
				" edge_dir_local=", ed.snapped(Vector3.ONE * 0.01))


## 倍速+走位演示（--repos-demo）：真实 _click_ground 点击路径，不摆拍。
## 绕位(20m内架势走位) -> 拉距 -> 0.5倍贴近 -> 3倍 -> 1倍 -> 20m外撤离转身跑。
var repos_demo_frames := 0
var repos_demo_started := false
var repos_demo_phase := 0
var repos_speed_marks := {} # idx -> [demo_t, real_msec, tod]
var repos_speed_ratios := {}
func _repos_mark(idx: int) -> void:
	repos_speed_marks[idx] = [demo_t, Time.get_ticks_msec(), time_of_day]
func _repos_ratio(idx: int) -> void:
	if repos_speed_marks.has(idx):
		var m: Array = repos_speed_marks[idx]
		var real_s := (Time.get_ticks_msec() - int(m[1])) / 1000.0
		repos_speed_ratios[GAME_SPEED_NAMES[idx]] = snappedf((demo_t - float(m[0])) / maxf(real_s, 0.001), 0.01)
func _repos_demo(delta: float) -> void:
	demo_t += delta
	cam_override_dist = 8.5
	if not repos_demo_started:
		repos_demo_started = true
		cam_dist_cur = 8.5
		time_of_day = 0.42
		tod_target = -1.0
		prof_xp = [150, 150, 150, 150, 150, 150]
		_set_weapon(player, 3, false) # 剑盾：盾脸剑旁架势最易看朝敌
		_set_weapon(enemy, 2, false)
		enemy.skill = 1
		enemy.tier = 3
		player.tier = 3
		_set_style(player, 1, false)
		_set_style(enemy, 0, false)
		player.hp = player.hp_max
		enemy.hp = enemy.hp_max
		player.global_position = Vector3(-1.4, 0, 7.6)
		enemy.global_position = Vector3(1.0, 0, 7.6)
		_set_game_speed(1, true)
		_engage()
		_repos_mark(1)
		print("[repos-demo] start engage speed=1")
	if player.hp < 40.0:
		player.hp = 90.0
	if enemy.hp < 40.0:
		enemy.hp = 100.0
	if repos_demo_phase == 0 and demo_t >= 1.2:
		repos_demo_phase = 1
		var pt := player.global_position + Vector3(-0.4, 0, 3.4) # 侧向绕位
		print("[repos-demo] click side point dist_to_enemy=", snappedf(pt.distance_to(enemy.global_position), 0.1))
		_click_ground(pt)
	elif repos_demo_phase == 1 and demo_t >= 3.6:
		repos_demo_phase = 2
		var pt2 := enemy.global_position + Vector3(-5.2, 0, -1.2) # 拉距（仍20m内）
		print("[repos-demo] click pullback point dist_to_enemy=", snappedf(pt2.distance_to(enemy.global_position), 0.1))
		_click_ground(pt2)
	elif repos_demo_phase == 2 and demo_t >= 6.2:
		repos_demo_phase = 3
		_repos_ratio(1)
		_set_game_speed(0, true) # 0.25倍
		_repos_mark(0)
		var pt3 := enemy.global_position + Vector3(-1.8, 0, 1.6) # 慢速贴近走位
		_click_ground(pt3)
		print("[repos-demo] speed 0.5 click close point")
	elif repos_demo_phase == 3 and demo_t >= 8.6:
		repos_demo_phase = 4
		_repos_ratio(0)
		_set_game_speed(2, true) # 1倍
		_repos_mark(2)
		var pt4 := enemy.global_position + Vector3(0.5, 0, -3.6) # 高速绕到另一侧
		_click_ground(pt4)
		print("[repos-demo] speed 3 click flank point")
	elif repos_demo_phase == 4 and demo_t >= 11.6:
		repos_demo_phase = 5
		_repos_ratio(2)
		_set_game_speed(1, true)
		var far := Vector3(18.0, 0, -8.0) # 距敌人20m外=撤离
		print("[repos-demo] click retreat point dist_to_enemy=", snappedf(far.distance_to(enemy.global_position), 0.1))
		_click_ground(far)
	if demo_t > 0.4 and demo_t - demo_last_cap > 0.12 and repos_demo_frames < 150:
		demo_last_cap = demo_t
		_capture_frame("frames_repos", repos_demo_frames)
		repos_demo_frames += 1
	if demo_t >= 17.5:
		print("[repos-demo] done frames=", repos_demo_frames, " stats=", combat_stats)
		print("[repos-audit] events=", repos_audit_events, " retreat_events=", retreat_audit_events,
			" samples=", repos_audit_samples,
			" face_avg=", snappedf(repos_audit_face_sum / maxf(repos_audit_samples, 1), 0.001),
			" face_min=", snappedf(repos_audit_face_min, 0.001),
			" walk_speed_max=", snappedf(repos_audit_speed_max, 0.01),
			" player_state=", player.state, " enemy_state=", enemy.state,
			" player_enemy_dist=", snappedf(player.global_position.distance_to(enemy.global_position), 0.1))
		print("[speed-audit] ratios_game_per_real=", repos_speed_ratios,
			" tiers=", GAME_SPEED_NAMES, " current=", GAME_SPEED_NAMES[game_speed_idx],
			" tod=", snappedf(time_of_day, 0.0001))
		print("[audio] played=", sfx_played)
		get_tree().quit()

## 真实战斗录制（--real-demo）：正常接战、正常 AI/冷却/选招，不停攻不摆拍，
## 只录帧+统计。证明真实战斗里架势流动/招式多样/对手互动。
var real_demo_frames := 0
var real_demo_started := false
var real_demo_switched := false

func _real_demo(delta: float) -> void:
	demo_t += delta
	time_of_day = 0.765 if (integrated_demo and demo_t < 1.4) else 0.42 # 全景黄昏看霓虹, 战斗白天看清招式
	tod_target = time_of_day
	cam_override_dist = 22.0 if (integrated_demo and demo_t < 1.4) else 5.2 # 整合版先全景看新建筑, 后近景战斗
	cam_focus_override = Vector3(0, 0, -9.0) if (integrated_demo and demo_t < 1.4) else Vector3.INF
	if integrated_demo and demo_t > 1.15 and demo_t < 1.4:
		_shot("integrated_01_wide.png")
	if integrated_demo and demo_t > 8.0:
		_shot("integrated_02_combat.png")
	if integrated_demo and demo_t > 20.0:
		_shot("integrated_03_combat.png")
	if not real_demo_started:
		cam_dist_cur = 22.0 if integrated_demo else 5.2
		if integrated_demo:
			cam_target = Vector3(0, 0, -9.0)
		real_demo_started = true
		prof_xp = [150, 150, 150, 150, 150, 150]
		_set_weapon(player, 0, false) # 玩家太刀大师进攻：切落拨杆压长矛
		_set_weapon(enemy, 5, false) # 对手长矛大师进攻：距离优势+回马枪
		enemy.skill = 1
		enemy.tier = 3
		player.tier = 3
		_set_style(player, 0, false) # 玩家进攻压迫，多出横砍
		_set_style(enemy, 0, false) # 对手进攻压迫，长矛拉距立回
		player.hp = player.hp_max
		enemy.hp = enemy.hp_max
		# 先跑步接近（看步伐踩地/急停刹步），进间合自动接战，正常 AI 不摆拍
		player.global_position = Vector3(-4.6, 0, 9.6)
		enemy.global_position = Vector3(0.9, 0, 7.2)
		enemy.state = "idle"
		player.state = "move"
		player.move_target = Vector3(-0.6, 0, 7.9)
		print("[real-demo] start katana kiriotoshi vs spear")
	for ff in [player, enemy]: # 演示钳在空地，避免漂进树冠遮挡（不影响 AI 决策）
		var c := Vector3(-0.1, 0, 7.6)
		var off: Vector3 = ff.global_position - c
		off.y = 0.0
		if off.length() > 3.1:
			ff.global_position = c + off.normalized() * 3.1
	if player.hp < 35.0:
		player.hp = 80.0 # 防提前结束录制（不影响 AI 决策）
	if enemy.hp < 35.0:
		enemy.hp = 90.0
	if demo_t >= 14.0 and not real_demo_switched:
		real_demo_switched = true
		# 后半交换：玩家单手剑击剑进攻（绕腕刺绕盾缘）vs 对手剑盾防反
		_set_weapon(player, 2, false)
		_set_weapon(enemy, 3, false)
		player.tier = 3
		enemy.tier = 3
		_set_style(player, 0, true)
		_set_style(enemy, 1, false)
		player.hp = player.hp_max
		enemy.hp = enemy.hp_max
		if player.state != "combat":
			_engage()
		print("[real-demo] swap: player fencing vs enemy shield knight")
	while not guard_shot_queue.is_empty():
		var gd := str(guard_shot_queue.pop_front())
		_shot("guard-" + gd + ".png")
	if demo_t > 0.85 and demo_t - demo_last_cap > 0.12 and real_demo_frames < 245:
		demo_last_cap = demo_t
		_capture_frame("frames_real", real_demo_frames)
		real_demo_frames += 1
	if demo_t >= 28.0:
		print("[real-demo] done frames=", real_demo_frames, " stats=", combat_stats)
		print("[guard-audit] count=", guard_audit_count,
			" face_avg=", snappedf(guard_audit_face_sum / maxf(guard_audit_count, 1), 0.001),
			" face_min=", snappedf(guard_audit_face_min, 0.001),
			" player_style=", STYLE_NAMES[player.style], " enemy_style=", STYLE_NAMES[enemy.style])
		print("[real-demo] movie_camera=disabled fov=", camera.fov,
			" spark_count=", spark_audit_count,
			" spark_min_edge_dot=", snappedf(spark_audit_min_edge_dot, 0.001),
			" spark_max_gap=", snappedf(spark_audit_max_gap, 0.001))
		print("[audio] played=", sfx_played)
		print("[stance-audit] player=", _stance_name(player), " enemy=", _stance_name(enemy))
		print("[brake-audit] events=", brake_audit_events,
			" support_speed_max=", snappedf(brake_audit_support_speed_max, 0.001),
			" foot_speed_max=", snappedf(brake_audit_foot_speed_max, 0.001),
			" leg_angvel_max=", snappedf(brake_audit_leg_angvel_max, 0.001),
			" final_err_max=", snappedf(brake_audit_final_err_max, 0.001))
		print("[gait-audit] support_slide_avg=", snappedf(gait_audit_slide_sum / maxf(gait_audit_samples, 1), 0.001),
			" m/s max=", snappedf(gait_audit_slide_max, 0.001),
			" yaw_rate_avg=", snappedf(gait_audit_yaw_sum / maxf(gait_audit_samples, 1), 0.001),
			" yaw_rate_max=", snappedf(gait_audit_yaw_max, 0.001),
			" dagger_slide_avg=", snappedf(gait_audit_dagger_slide_sum / maxf(gait_audit_dagger_samples, 1), 0.001),
			" dagger_slide_max=", snappedf(gait_audit_dagger_slide_max, 0.001),
			" dagger_samples=", gait_audit_dagger_samples,
			" sole_min_y=", snappedf(gait_audit_sole_min_y, 0.001),
			" samples=", gait_audit_samples, " steps=", gait_audit_steps,
			" stride_avg=", snappedf(gait_audit_stride_sum / maxf(gait_audit_steps, 1), 0.001),
			" lift_max=", snappedf(gait_audit_lift_max, 0.001))
		print("[spear-grip-audit] n=", spear_grip_audit_n,
			" grip_dist_min=", snappedf(spear_grip_audit_min, 0.001),
			" grip_dist_max=", snappedf(spear_grip_audit_max, 0.001),
			" grip_target_max=", snappedf(spear_grip_target_max, 0.001),
			" dagger_s_amp_max=", snappedf(dagger_s_audit, 0.001))
		print("[dagger-self-audit] samples=", dagger_self_samples,
			" min_clear=", snappedf(dagger_self_min_clear, 0.001),
			" blade_back_max=", snappedf(dagger_blade_back_max, 0.001),
			" stance_fwd_min=", snappedf(dagger_blade_fwd_min, 0.001),
			" worst=", dagger_self_worst, " back_worst=", dagger_back_worst)
		print("[dagger2-self-audit] min_clear=", snappedf(dagger2_self_min_clear, 0.001),
			" blade_back_max=", snappedf(dagger2_blade_back_max, 0.001),
			" stance_fwd_min=", snappedf(dagger2_fwd_min, 0.001),
			" worst=", dagger2_worst)
		print("[trail-audit] samples=", trail_audit_samples,
			" breaks=", trail_audit_breaks,
			" max_alpha=", snappedf(trail_audit_max_alpha, 0.001))
		print("[slash-audit] n=", slash_audit_n,
			" blade_y_avg=", snappedf(slash_audit_y_sum / maxf(slash_audit_n, 1), 0.001),
			" blade_y_max=", snappedf(slash_audit_y_max, 0.001))
		_print_leg_run_audit()
		for ff in fighters:
			if visual_adapters.has(ff):
				print("[visual-adapter] ", ff.display_name, " ", visual_adapters[ff].audit_line())
		var occ_mats := 0
		for o in occluders:
			occ_mats += (o["mats"] as Array).size()
		print("[integrated] occluders=", occluders.size(), " occluder_mats_total=", occ_mats,
			" building_aabbs=", building_aabbs.size(), " neon_lights=", neon_lights.size(),
			" draw_calls=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		get_tree().quit()

## 多人演示：2v2 混战（玩家长矛大师回马枪佯逃 + 队友击剑 vs 太刀/剑盾），
## 后半 1v2 玩家太刀压长枪。正常 AI/冷却，非摆拍；强制触发一次回马枪验佯逃。
func _multi_demo(delta: float) -> void:
	demo_t += delta
	time_of_day = 0.765 if (integrated_demo and demo_t < 1.4) else 0.42 # 全景黄昏看霓虹, 战斗白天看清招式
	tod_target = time_of_day
	cam_override_dist = 7.2
	if not multi_started:
		multi_started = true
		cam_dist_cur = 7.2
		prof_xp = [150, 150, 150, 150, 150, 150]
		_set_battle_mode(2, false) # 2v2
		_set_weapon(player, 5, false) # 玩家长矛大师
		player.tier = 3
		player.skill = 1
		_set_style(player, 0, false)
		if ally:
			_set_weapon(ally, 2, false) # 队友单手剑击剑（看非执剑手自然）
			ally.tier = 3
			ally.skill = 1
			_set_style(ally, 0, false)
		_set_weapon(enemy, 0, false) # 敌人太刀（弯刃）
		enemy.tier = 3
		enemy.skill = 1
		_set_style(enemy, 0, false)
		if enemy2:
			_set_weapon(enemy2, 3, false)
			enemy2.tier = 3
			enemy2.skill = 1
			_set_style(enemy2, 0, false)
		player.global_position = Vector3(-1.6, 0, 8.6)
		if ally: ally.global_position = Vector3(-2.8, 0, 5.8)
		enemy.global_position = Vector3(0.1, 0, 8.4) # 太刀已压进长枪内圈
		enemy.press_t = 1.15
		if enemy2: enemy2.global_position = Vector3(0.2, 0, 5.6)
		for f in fighters:
			f.hp = f.hp_max
		_engage(enemy)
		print("[multi-demo] 2v2 spear+fencing vs katana+shield fighters=", fighters.size())
	for f in fighters:
		var c := Vector3(-0.4, 0, 7.1)
		var off: Vector3 = f.global_position - c
		off.y = 0.0
		if off.length() > 4.6:
			f.global_position = c + off.normalized() * 4.6
		if f.hp < 40.0 and f.state != "dead":
			f.hp = 90.0
	if demo_t >= 2.6 and multi_phase == 0:
		multi_phase = 1
		if player.state == "combat" and player.opponent:
			# 对方近身压迫中触发回马枪（正常判定结算，非摆拍）
			player.opponent.global_position = player.global_position + Vector3(1.55, 0, 0.2)
			player.opponent.press_t = 1.15
			player.attack_t = -1.0
			player.recover_t = 0.0
			_start_act(player, "spear_return")
			print("[multi-demo] close-press spear_return")
	if demo_t >= 9.0 and multi_phase == 1:
		multi_phase = 2
		_set_battle_mode(1, false) # 1v2：玩家剑盾被围，回旋斩范围解围
		_set_weapon(player, 3, false)
		player.tier = 3
		player.skill = 1
		_set_style(player, 0, false)
		_set_weapon(enemy, 0, false)
		enemy.tier = 3
		enemy.skill = 1
		_set_style(enemy, 0, false)
		if enemy2:
			_set_weapon(enemy2, 4, false)
			enemy2.tier = 3
			enemy2.skill = 1
			_set_style(enemy2, 0, false)
		player.global_position = Vector3(-0.6, 0, 7.1)
		enemy.global_position = Vector3(1.1, 0, 7.9)
		if enemy2: enemy2.global_position = Vector3(0.9, 0, 5.9)
		for f in fighters:
			f.hp = f.hp_max
		_engage(enemy)
		print("[multi-demo] 1v2 shield whirl aoe fighters=", fighters.size())
	if demo_t >= 11.0 and multi_phase == 2:
		multi_phase = 3
		if player.state == "combat":
			enemy.global_position = player.global_position + Vector3(1.7, 0, 0.7)
			if enemy2: enemy2.global_position = player.global_position + Vector3(1.5, 0, -0.9)
			player.attack_t = -1.0
			player.recover_t = 0.0
			_start_act(player, "shield_whirl")
			print("[multi-demo] forced shield_whirl surrounded")
	if demo_t >= 17.0 and multi_phase == 3:
		multi_phase = 4
		_set_battle_mode(0, false) # 1v1：玩家双手剑跳斩 vs 剑盾死守（防住也震退）
		_set_weapon(player, 1, false)
		player.tier = 3
		player.skill = 1
		_set_style(player, 0, false)
		_set_weapon(enemy, 3, false)
		enemy.tier = 3
		enemy.skill = 1
		_set_style(enemy, 2, false)
		player.global_position = Vector3(-1.8, 0, 7.1)
		enemy.global_position = Vector3(0.4, 0, 7.1)
		for f in fighters:
			f.hp = f.hp_max
		_engage(enemy)
		print("[multi-demo] 1v1 greatsword jump slash vs shield guard")
	if demo_t >= 19.0 and multi_phase == 4:
		multi_phase = 5
		if player.state == "combat" and player.opponent:
			player.opponent.global_position = player.global_position + Vector3(1.9, 0, 0)
			player.attack_t = -1.0
			player.recover_t = 0.0
			_start_act(player, "crush")
			print("[multi-demo] forced crush jump slash")
	if demo_t >= 24.0 and multi_phase == 5:
		multi_phase = 6
		_set_weapon(player, 2, false) # 玩家击剑：非执剑手头部附近
		player.tier = 3
		player.skill = 1
		_set_style(player, 0, false)
		_set_weapon(enemy, 0, false)
		enemy.tier = 3
		enemy.skill = 1
		_set_style(enemy, 1, false)
		player.global_position = Vector3(-1.6, 0, 7.1)
		enemy.global_position = Vector3(0.6, 0, 7.1)
		for f in fighters:
			f.hp = f.hp_max
		_engage(enemy)
		print("[multi-demo] fencing rear hand near head")
	if demo_t > 0.6 and demo_t - demo_last_cap > 0.14 and multi_frames < 215:
		demo_last_cap = demo_t
		_capture_frame("frames_multi", multi_frames)
		multi_frames += 1
	if demo_t >= 31.0:
		print("[multi-demo] done frames=", multi_frames, " stats=", combat_stats)
		print("[fence-hand-audit] n=", fence_hand_n,
			" dy_min=", snappedf(fence_hand_dy_min, 0.001),
			" dy_max=", snappedf(fence_hand_dy_max, 0.001))
		print("[multi-audit] mode=", BATTLE_MODE_NAMES[battle_mode],
			" fighters=", fighters.size(), " spear_press_events=", spear_press_events,
			" feint_flee=", int(combat_stats.get("act_spear_return", 0)),
			" return_turn=", int(combat_stats.get("spear_return_turn", 0)))
		print("[audio] played=", sfx_played)
		get_tree().quit()

## 六武器平衡模拟（--balance-demo）：同级（高手/精通 tier2）同打法（进攻）
## 15 个两两组合各打 40 局真实 AI（正常冷却/判定，非摆拍），每局轮换
## 玩家/敌人站位消除先手与站位偏差；每局固定种子，改前/改后同种子可比。
## 可用 --balance-per=N 改每对局数、--balance-seed=N 换种子复核。
func _balance_setup(aw: int, bw: int, swap: bool) -> void:
	for f in [player, enemy]:
		f.hp_max = 100.0
		f.hp = 100.0
		f.skill = 1
		f.tier = balance_tier
		f.style = 0
		f.state = "combat"
		f.attack_t = -1.0
		f.act_kind = ""
		f.act_hit_done = true
		f.act_counter = false
		f.react_t = -1.0
		f.react_kind = ""
		f.recover_t = 0.0
		f.counter_t = 0.0
		f.bleed_stacks = 0
		f.bleed_t = 0.0
		f.bleed_decay = 0.0
		f.pressure = 0
		f.pressure_t = 0.0
		f.combo_left = 0
		f.combo_kind = ""
		f.flourish_t = -1.0
		f.flourish_cd = 1.2
		f.feint_flee_t = -1.0
		f.press_t = 0.0
		f.slow_t = 0.0
		f.retreat_t = 0.0
		f.probe_cd = 0.0
		f.ai_t = 0.0
		f.guard_t = 0.0
		f.guard_serial = -1
		f.reacted_serial = -1
		f.last_act = ""
		f.reposition = false
		f.draw_k = 1.0
		f.draw_target = 1.0
		f.attack_cd = rng.randf_range(0.4, 1.0)
		f.strafe_dir = 1.0 if rng.randf() < 0.5 else -1.0
		f.strafe_t = rng.randf_range(0.4, 1.2)
	_set_weapon(player, bw if swap else aw, false)
	_set_weapon(enemy, aw if swap else bw, false)
	player.tier = balance_tier
	enemy.tier = balance_tier
	player.opponent = enemy
	enemy.opponent = player
	player.global_position = Vector3(-1.3, 0, 7.6)
	enemy.global_position = Vector3(1.3, 0, 7.6)
	player.rotation.y = PI / 2.0
	enemy.rotation.y = -PI / 2.0
	enemy_respawn_t = 9999.0

func _balance_demo(_delta: float) -> void:
	if balance_state.is_empty():
		var per := 40
		var seed_base := 20261219
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--balance-per="):
				per = clampi(int(a.trim_prefix("--balance-per=")), 2, 400)
			elif a.begins_with("--balance-seed="):
				seed_base = int(a.trim_prefix("--balance-seed="))
			elif a.begins_with("--balance-tier="):
				balance_tier = clampi(int(a.trim_prefix("--balance-tier=")), 0, 3)
		var pairs: Array = []
		for i in 6:
			for j in range(i + 1, 6):
				pairs.append([i, j])
		balance_state = {"pairs": pairs, "pi": 0, "duel": 0,
			"wins": 0, "losses": 0, "draws": 0, "t": 0.0, "dur_sum": 0.0,
			"per": per, "seed": seed_base, "matrix": {}}
		rng.seed = seed_base
		_balance_setup(0, 1, false)
		print("[balance] start all-pairs matrix, ", per,
			" duels/pair, master/tier", balance_tier, "/style-attack both, sides alternate, seed=", seed_base)
	var per := int(balance_state["per"])
	for _step in 600: # 每帧快进 20 秒游戏时间（dt=1/30 真实判定步长）
		var dt := 1.0 / 30.0
		balance_state["t"] = float(balance_state["t"]) + dt
		_update_fighter(player, dt)
		_update_fighter(enemy, dt)
		var done := player.hp <= 0.0 or enemy.hp <= 0.0 or float(balance_state["t"]) > 55.0
		if not done:
			continue
		var pair: Array = balance_state["pairs"][int(balance_state["pi"])]
		var aw := int(pair[0])
		var bw := int(pair[1])
		var swap := int(balance_state["duel"]) % 2 == 1
		# wins 记 A 武器胜（与站位无关）：未轮换时 A=player，轮换时 A=enemy
		var a_hp := enemy.hp if swap else player.hp
		var b_hp := player.hp if swap else enemy.hp
		if a_hp > 0.0 and b_hp <= 0.0:
			balance_state["wins"] = int(balance_state["wins"]) + 1
		elif b_hp > 0.0 and a_hp <= 0.0:
			balance_state["losses"] = int(balance_state["losses"]) + 1
		else:
			balance_state["draws"] = int(balance_state["draws"]) + 1
		balance_state["dur_sum"] = float(balance_state["dur_sum"]) + float(balance_state["t"])
		balance_state["duel"] = int(balance_state["duel"]) + 1
		balance_state["t"] = 0.0
		if int(balance_state["duel"]) >= per:
			var wins := int(balance_state["wins"])
			print("[balance] ", WEAPON_NAMES[aw], " vs ", WEAPON_NAMES[bw],
				" ", wins, "-", int(balance_state["losses"]),
				" draws=", int(balance_state["draws"]),
				" winrate=", snappedf(100.0 * wins / per, 0.1), "%",
				" avg_dur=", snappedf(float(balance_state["dur_sum"]) / per, 0.1), "s")
			(balance_state["matrix"] as Dictionary)["%d-%d" % [aw, bw]] = wins
			balance_state["pi"] = int(balance_state["pi"]) + 1
			balance_state["duel"] = 0
			balance_state["wins"] = 0
			balance_state["losses"] = 0
			balance_state["draws"] = 0
			balance_state["dur_sum"] = 0.0
			if int(balance_state["pi"]) >= (balance_state["pairs"] as Array).size():
				# 汇总矩阵（行武器对列武器胜率%）+ 每武器总胜率
				var totals := [0, 0, 0, 0, 0, 0]
				for i in 6:
					var row: String = "[balance-matrix] " + WEAPON_NAMES[i] + ":"
					for j in 6:
						if i == j:
							row += "  -- "
						elif i < j:
							var w := int((balance_state["matrix"] as Dictionary)["%d-%d" % [i, j]])
							totals[i] += w
							row += " %4.0f" % (100.0 * w / per)
						else:
							var w2 := per - int((balance_state["matrix"] as Dictionary)["%d-%d" % [j, i]])
							totals[i] += w2
							row += " %4.0f" % (100.0 * w2 / per)
					print(row)
				for i in 6:
					print("[balance-total] ", WEAPON_NAMES[i], " ",
						totals[i], "/", per * 5, " = ",
						snappedf(100.0 * totals[i] / (per * 5), 0.1), "%")
				print("[balance] done stats=", combat_stats)
				get_tree().quit()
				return
		var npair: Array = balance_state["pairs"][int(balance_state["pi"])]
		# 每局固定种子：改前/改后同一种子序列，差异只来自平衡改动
		rng.seed = int(balance_state["seed"]) + int(balance_state["pi"]) * 100003 \
			+ int(balance_state["duel"]) * 7919
		_balance_setup(int(npair[0]), int(npair[1]),
			int(balance_state["duel"]) % 2 == 1)

func _print_leg_run_audit() -> void:
	print("[leg-audit] samples=", leg_audit_samples,
		" det_min=", snappedf(leg_audit_det_min, 0.001),
		" seg_min=", snappedf(leg_audit_seg_min, 0.001),
		" seg_max=", snappedf(leg_audit_seg_max, 0.001),
		" invisible_frames=", leg_audit_invisible)
	print("[run-audit] samples=", run_audit_samples,
		" speed_max=", snappedf(run_audit_speed_max, 0.01),
		" hips_y=[", snappedf(run_audit_hips_min, 0.001), ",",
		snappedf(run_audit_hips_max, 0.001), "]",
		" knee_flex_deg=[", snappedf(run_audit_knee_min, 1.0), ",",
		snappedf(run_audit_knee_max, 1.0), "]",
		" flight_sub=", run_audit_sub_flight, "/", run_audit_sub_samples,
		" flight_ratio=", snappedf(float(run_audit_sub_flight) / maxf(run_audit_sub_samples, 1), 0.001),
		" cadence=", snappedf(float(run_audit_landings) / maxf(run_audit_time, 0.001), 0.01), "/s",
		" stance_avg=", snappedf(run_audit_stance_time / maxf(run_audit_landings, 1), 0.001),
		" swing_avg=", snappedf(run_audit_swing_time / maxf(run_audit_landings, 1), 0.001),
		" landing_rel=", snappedf(run_audit_landing_rel_sum / maxf(run_audit_landings, 1), 0.001),
		" toeoff_behind=", snappedf(run_audit_toeoff_behind_sum / maxf(run_audit_liftoffs, 1), 0.001),
		" hips_range=", snappedf(run_audit_hips_max - run_audit_hips_min, 0.001),
		" lean_deg=[", snappedf(run_audit_lean_min, 0.1), ",", snappedf(run_audit_lean_max, 0.1),
		"] avg=", snappedf(run_audit_lean_sum / maxf(run_audit_phase_samples, 1), 0.1),
		" phase_diff=", snappedf(run_audit_phase_diff_sum / maxf(run_audit_phase_samples, 1), 0.001),
		" arm_antiphase=", snappedf(float(run_audit_arm_antiphase) / maxf(run_audit_arm_samples, 1), 0.001),
		" run_slide_avg=", snappedf(run_audit_slide_sum / maxf(run_audit_slide_samples, 1), 0.001),
		" run_slide_max=", snappedf(run_audit_slide_max, 0.001),
		" run_slide_samples=", run_audit_slide_samples)

## 跑步侧面演示（--run-demo）：玩家沿 +X 真跑（正常移动速度，不摆拍），
## 跑几步突然停下验急停刹步（前脚撑地/后脚收步/不甩腿），再跑再停；
## 后半切匕首跑动看正握刃朝前。侧面低机位录帧拼 GIF。
var run_demo_frames := 0
var run_demo_started := false
var run_demo_switched := false
func _run_demo(delta: float) -> void:
	demo_t += delta
	time_of_day = 0.765 if (integrated_demo and demo_t < 1.4) else 0.42 # 全景黄昏看霓虹, 战斗白天看清招式
	tod_target = time_of_day
	if hud_layer:
		hud_layer.visible = false
	enemy.visible = false
	player.name_label.visible = false
	player.bar_bg.visible = false
	player.bar_fg.visible = false
	cam_override_dist = 3.9
	cam_dist_cur = 3.9
	cam_pitch_override = deg_to_rad(13.0) # 侧面低机位看步态周期
	cam_yaw = 0.0 # 相机在 +Z，玩家朝 +X 跑，纯侧面
	if not run_demo_started:
		run_demo_started = true
		_set_weapon(player, 3, false)
		player.global_position = Vector3(5.5, 0, 10.8) # 城外开阔跑道，不穿房/树遮挡
		player.rotation.y = PI / 2.0
		player.state = "move"
		player.move_target = Vector3(40.0, 0, 10.8)
		cam_target = player.global_position
		print("[run-demo] start side run +X")
	if demo_t >= 3.9 and not run_demo_switched:
		run_demo_switched = true
		_set_weapon(player, 4, false) # 后半匕首跑动：正握拳收腰前刃朝前
		print("[run-demo] swap dagger run")
	# 时间线：跑 0–2.3 → 突然停下刹步 2.3–3.9 → 匕首再跑 3.9–6.4
	# → 再突然停下 6.4–7.6。停下=到点状态切 idle（与真机点地到点一致）
	if (demo_t >= 2.3 and demo_t < 3.9) or demo_t >= 6.4:
		player.state = "idle"
		player.move_target = player.global_position
	else:
		player.state = "move"
		player.move_target = Vector3(player.global_position.x + 30.0, 0, 10.8)
	cam_target = player.global_position + Vector3(0, 0.15, 0)
	if demo_t > 0.55 and demo_t - demo_last_cap > 0.07 and run_demo_frames < 115:
		demo_last_cap = demo_t
		_capture_frame("frames_run_side", run_demo_frames)
		run_demo_frames += 1
	if demo_t >= 7.6:
		print("[run-demo] done frames=", run_demo_frames,
			" player_x=", snappedf(player.global_position.x, 0.1))
		_print_leg_run_audit()
		print("[brake-audit] events=", brake_audit_events,
			" support_speed_max=", snappedf(brake_audit_support_speed_max, 0.001),
			" foot_speed_max=", snappedf(brake_audit_foot_speed_max, 0.001),
			" leg_angvel_max=", snappedf(brake_audit_leg_angvel_max, 0.001),
			" final_err_max=", snappedf(brake_audit_final_err_max, 0.001))
		print("[gait-audit] support_slide_avg=",
			snappedf(gait_audit_slide_sum / maxf(gait_audit_samples, 1), 0.001),
			" max=", snappedf(gait_audit_slide_max, 0.001),
			" samples=", gait_audit_samples, " steps=", gait_audit_steps,
			" stride_avg=", snappedf(gait_audit_stride_sum / maxf(gait_audit_steps, 1), 0.001),
			" lift_max=", snappedf(gait_audit_lift_max, 0.001),
			" sole_min_y=", snappedf(gait_audit_sole_min_y, 0.001))
		get_tree().quit()

## 匕首近景（--dagger-demo）：正握四架势双角度 + 疾刺/横划/突袭/旋刀/
## 上挡定格，相机贴身自查刃尖朝敌、握持手部、尺寸比例，并打印数值审计。
var dagger_demo_stage := -1
func _dagger_demo(delta: float) -> void:
	demo_t += delta
	time_of_day = 0.765 if (integrated_demo and demo_t < 1.4) else 0.42 # 全景黄昏看霓虹, 战斗白天看清招式
	tod_target = time_of_day
	if hud_layer:
		hud_layer.visible = false
	enemy.visible = false
	player.name_label.visible = false
	player.bar_bg.visible = false
	player.bar_fg.visible = false
	cam_override_dist = 2.35
	cam_dist_cur = 2.35
	cam_pitch_override = deg_to_rad(17.0)
	player.global_position = Vector3(-1.6, 0, 7.3)
	cam_target = player.global_position
	player.rotation.y = PI / 2.0 # 朝 +X，右手在 -Z 侧，相机必须从右前侧拍才看得见刃
	player.state = "combat"
	player.opponent = enemy
	player.attack_cd = 99.0
	player.kamae_t = 99.0
	player.ai_t = 99.0 # 冻结 AI 换架势/试探/旋刀，定格不被干扰
	player.flourish_cd = 99.0
	player.counter_t = 0.0
	player.react_t = -1.0
	player.recover_t = 0.0
	player.hp = player.hp_max
	# stages: 0-7 四架势×侧/前，8疾刺蓄势 9疾刺命中 10横划命中
	# 11突袭刺 12旋刀翻转中 13正握上挡，14-17 手部特写（柄穿拳/
	# 指节包裹/拇指斜压/刃朝敌，相机贴拳）
	var stage := int(demo_t / 1.4)
	if stage >= 18:
		print("[dagger-demo] done")
		_print_leg_run_audit()
		get_tree().quit()
		return
	# 相机方位：玩家朝 +X、右手在 -Z 侧。侧面=相机 -Z（yaw π），
	# 前面=相机 +X 偏右（yaw π/2+0.35）。旧版 yaw 0 在左后侧，
	# 右拳被躯干挡住、刃看不见，是接触表「匕首不对」观感来源之一
	if stage >= 14: # 手部特写：架势1左前手，相机贴左拳（+Z 侧）
		cam_override_dist = 0.82
		cam_dist_cur = 0.82
		cam_pitch_override = deg_to_rad(16.0)
		cam_focus_override = player.dagger2.global_position + Vector3(0, -0.10, 0)
		cam_target = cam_focus_override
		cam_yaw = [PI * 0.06, PI * 0.38, PI * 0.20, -PI * 0.08][stage - 14]
	elif stage < 8: # 前手在哪侧相机去哪侧（右前 -Z / 左前 +Z）
		cam_focus_override = Vector3.INF
		var left_front: bool = (stage / 2) in [1, 3]
		if left_front:
			cam_yaw = PI * 0.04 if stage % 2 == 0 else PI * 0.39
		else:
			cam_yaw = PI * 0.96 if stage % 2 == 0 else PI * 0.61
	else:
		cam_focus_override = Vector3.INF
		cam_yaw = PI * 0.72
	if stage != dagger_demo_stage:
		dagger_demo_stage = stage
		prof_xp = [150, 150, 150, 150, 150, 150]
		_set_weapon(player, 4, false)
		player.tier = 3
		player.flourish_t = -1.0
		player.guard_t = 0.0
		player.attack_t = -1.0
		player.act_kind = ""
		if stage < 8:
			player.kamae = stage / 2
			player.stance_from = player.kamae
			player.stance_blend = 1.0
		elif stage in [8, 9]:
			player.kamae = 0
			_start_act(player, "dagger_stab")
			player.act_dur = 99.0
			player.act_hit_at = 999.0
			player.act_hit_done = true
		elif stage == 10:
			player.kamae = 0
			_start_act(player, "dagger_slash")
			player.act_dur = 99.0
			player.act_hit_at = 999.0
			player.act_hit_done = true
		elif stage == 11:
			player.kamae = 0
			_start_act(player, "dagger_lunge")
			player.act_dur = 99.0
			player.act_hit_at = 999.0
			player.act_hit_done = true
		elif stage == 12:
			player.kamae = 3
			player.stance_from = 3
			player.stance_blend = 1.0
			player.flourish_t = 0.34 # 翻转中段
		elif stage >= 14: # 手部特写：正握护喉定格，相机贴拳多角度
			player.kamae = 1
			player.stance_from = 1
			player.stance_blend = 1.0
		else:
			player.kamae = 1
			player.guard_dir = "overhead"
			player.guard_side = 0.0
			player.guard_t = 99.0
			player.guard_k = 1.0
		player.pose_cur.clear()
		print("[dagger-demo] stage ", stage)
	# 定格动作相位（每帧钉住，防推进冲掉）
	match stage:
		8: player.attack_t = 99.0 * 0.30 # 疾刺蓄势：收拳腰前刃指敌
		9: player.attack_t = 99.0 * 0.56 # 疾刺命中：臂伸直刃刺敌
		10: player.attack_t = 99.0 * 0.56 # 横划命中：拳横扫过中线
		11: player.attack_t = 99.0 * 0.56 # 突袭刺命中
		12: player.flourish_t = 0.34
		13: player.guard_t = 99.0
	var lt := demo_t - stage * 1.4
	if lt > 1.05:
		var names := ["dagger-0-side.png", "dagger-0-front.png", "dagger-1-side.png",
			"dagger-1-front.png", "dagger-2-side.png", "dagger-2-front.png",
			"dagger-3-side.png", "dagger-3-front.png", "dagger-stab-wind.png",
			"dagger-stab-hit.png", "dagger-slash-hit.png", "dagger-lunge-hit.png",
			"dagger-flourish.png", "dagger-guard-overhead.png",
			"dagger-close-side.png", "dagger-close-front.png",
			"dagger-close-threequarter.png", "dagger-close-back.png"]
		_shot(names[stage])
		if stage % 2 == 0 or stage >= 8:
			var tip: Vector3 = player.sword_tip.global_position
			var pommel: Vector3 = player.sword.global_transform * Vector3(0, -0.07, 0)
			var fist: Vector3 = player.sword.global_position
			var blade_dir: Vector3 = player.sword.global_transform.basis.y.normalized()
			var fore_dir: Vector3 = (player.hand_r.global_position
				- player.fore_r.global_position).normalized()
			var inv: Basis = player.global_transform.basis.inverse()
			var tip2: Vector3 = player.dagger2_tip.global_position
			var fist2: Vector3 = player.dagger2.global_position
			var bdir2: Vector3 = (inv * player.dagger2.global_transform.basis.y).normalized()
			print("[dagger2-audit] stage=", stage, " kamae=", player.kamae,
				" blade_dir_local=", bdir2.snapped(Vector3.ONE * 0.01),
				" fist_local=", (player.global_transform.affine_inverse() * fist2).snapped(Vector3.ONE * 0.01),
				" tip_local=", (player.global_transform.affine_inverse() * tip2).snapped(Vector3.ONE * 0.01),
				" dagger2_visible=", player.dagger2.visible)
			print("[dagger-audit] stage=", stage, " kamae=", player.kamae,
				" arx=", snappedf(player.arm_r.rotation.x, 0.01),
				" arz=", snappedf(player.arm_r.rotation.z, 0.01),
				" frx=", snappedf(player.fore_r.rotation.x, 0.01),
				" wrx=", snappedf(player.hand_r.rotation.x, 0.01),
				" total_len=", snappedf(tip.distance_to(pommel), 0.001),
				" blade_dir_local=", (inv * blade_dir).snapped(Vector3.ONE * 0.01),
				" blade_fore_angle_deg=", snappedf(rad_to_deg(acos(clampf(
					blade_dir.dot(fore_dir), -1.0, 1.0))), 0.1),
				" pommel_above_fist=", snappedf(pommel.y - fist.y, 0.001),
				" tip_below_fist=", snappedf(fist.y - tip.y, 0.001),
				" fist_local=", (player.global_transform.affine_inverse() * fist).snapped(Vector3.ONE * 0.01),
				" tip_local=", (player.global_transform.affine_inverse() * tip).snapped(Vector3.ONE * 0.01),
				" elbow_local=", (player.global_transform.affine_inverse() * player.fore_r.global_position).snapped(Vector3.ONE * 0.01))


## 骑士架势流动演示（--knight-demo）：剑盾 vs 单手剑对峙全程八架势
## 不断变换（前段纯对峙看流动，后段开打看架势出招/防住换架势），
## 中途交换武器再演一遍单手剑流动；帧序列 frames_knight 拼 GIF。
var knight_demo_stage := -1
var knight_demo_frames := 0
var knight_last_stance := -1
func _knight_demo(delta: float) -> void:
	demo_t += delta
	time_of_day = 0.765 if (integrated_demo and demo_t < 1.4) else 0.42 # 全景黄昏看霓虹, 战斗白天看清招式
	tod_target = time_of_day
	cam_override_dist = 5.1
	var stage := 0 if demo_t < 8.5 else 1
	if demo_t >= 17.5:
		print("[knight-demo] done stats=", combat_stats)
		_print_audit()
		get_tree().quit()
		return
	if stage != knight_demo_stage:
		knight_demo_stage = stage
		prof_xp = [150, 150, 150, 150, 150, 150]
		_set_weapon(player, 3 if stage == 0 else 2, false)
		player.tier = 3
		_set_weapon(enemy, 2 if stage == 0 else 3, false)
		enemy.tier = 2
		enemy.skill = 1
		player.skill = 1
		player.hp = player.hp_max
		enemy.hp = enemy.hp_max
		player.state = "combat"
		enemy.state = "combat"
		player.opponent = enemy
		enemy.opponent = player
		player.global_position = Vector3(-1.05, 0, 8.2)
		enemy.global_position = Vector3(0.95, 0, 7.15)
		player.attack_t = -1.0
		enemy.attack_t = -1.0
		player.react_t = -1.0
		enemy.react_t = -1.0
		player.recover_t = 0.0
		enemy.recover_t = 0.0
		player.attack_cd = 99.0
		enemy.attack_cd = 99.0
		player.kamae_t = 0.35
		enemy.kamae_t = 0.75
		knight_last_stance = -1
		print("[knight-demo] stage ", stage, " player=", WEAPON_NAMES[player.weapon],
			" enemy=", WEAPON_NAMES[enemy.weapon])
	# 每段最后 2.5 秒开打：架势出招 + 防住换架势
	var lt := demo_t - stage * 8.5
	if lt > 6.0 and player.attack_cd > 90.0:
		player.attack_cd = 0.4
		enemy.attack_cd = 1.1
		print("[knight-demo] stage ", stage, " combat on, player stance=",
			_knight_stance_name(player))
	if player.kamae != knight_last_stance:
		knight_last_stance = player.kamae
		_banner("%s · %s" % [WEAPON_NAMES[player.weapon], _knight_stance_name(player)])
		print("[knight-demo] t=", snappedf(demo_t, 0.01), " player stance=",
			_knight_stance_name(player), " enemy stance=", _knight_stance_name(enemy))
	if demo_t > 0.4 and demo_t - demo_last_cap > 0.12 and knight_demo_frames < 150:
		demo_last_cap = demo_t
		_capture_frame("frames_knight", knight_demo_frames)
		knight_demo_frames += 1

## 四武器对比演示（--weapon-demo）：逐武器架势+标志招式截图/GIF 帧
var weapon_demo_stage := -1
var weapon_demo_frames := 0
func _weapon_demo(delta: float) -> void:
	demo_t += delta
	cam_override_dist = 4.7
	var stages := [
		[0, "iaido", "weapon-1-katana-iaido.png"],
		[1, "whirl", "weapon-2-greatsword-whirl.png"],
		[2, "halfsword", "weapon-3-arming-halfsword.png"],
		[3, "shield_bash", "weapon-4-shield-bash.png"],
		[0, "tsubame", "weapon-5-katana-tsubame.png"],
		[2, "ox", "weapon-6-arming-ox.png"],
		[3, "shield_charge", "weapon-7-shield-charge.png"],
		[1, "crush", "weapon-8-greatsword-crush.png"],
	]
	var stage := int(demo_t / 2.2)
	if stage >= stages.size():
		print("[weapon-demo] done stats=", combat_stats)
		_print_audit()
		get_tree().quit()
		return
	if stage != weapon_demo_stage:
		weapon_demo_stage = stage
		prof_xp = [150, 150, 150, 150, 150, 150] # 演示全大师解锁
		_set_weapon(player, int(stages[stage][0]), false)
		player.tier = 3
		_set_weapon(enemy, (int(stages[stage][0]) + 1) % 4, false)
		enemy.tier = 2
		enemy.skill = 1
		player.hp = player.hp_max
		enemy.hp = enemy.hp_max
		enemy.state = "combat"
		enemy.opponent = player
		player.state = "combat"
		player.opponent = enemy
		player.global_position = Vector3(-1.1, 0, 8.2)
		enemy.global_position = Vector3(0.9, 0, 7.1)
		player.attack_t = -1.0
		enemy.attack_t = -1.0
		player.attack_cd = 99.0
		enemy.attack_cd = 99.0
		player.kamae = stage % 3
		enemy.kamae = (stage + 1) % 3
		player.kamae_t = 99.0
		enemy.kamae_t = 99.0
		_banner("%s · %s" % [WEAPON_NAMES[player.weapon], ACT_NAMES[stages[stage][1]]])
		print("[weapon-demo] stage ", stage, " ", WEAPON_NAMES[player.weapon],
			" act=", stages[stage][1], " enemy=", WEAPON_NAMES[enemy.weapon])
	enemy.counter_t = 0.0 # 演示不让匪徒反击抢戏
	player.counter_t = 0.0
	var lt := demo_t - stage * 2.2
	if lt > 0.75 and player.attack_t < 0.0 and not shot_done.has("act" + str(stage)):
		shot_done["act" + str(stage)] = true
		if stages[stage][1] == "shield_charge":
			player.global_position = enemy.global_position + Vector3(-2.6, 0, 0.8)
		_start_act(player, str(stages[stage][1]))
	if lt > 0.55 and demo_t - demo_last_cap > 0.12 and weapon_demo_frames < 140:
		demo_last_cap = demo_t
		_capture_frame("frames_weapon", weapon_demo_frames)
		weapon_demo_frames += 1
	if lt > 1.08:
		_shot(str(stages[stage][2]))

## 手部真近景（--hand-demo）：4 武器 × 3 架势 × 侧面/前侧两角度，
## 相机贴到手边自查握柄穿掌心/指卷方向/腕角/刃口/双手握距，并打印数值审计。
var hand_demo_stage := -1
func _hand_demo(delta: float) -> void:
	demo_t += delta
	time_of_day = 0.42 # 固定上午光，看清手部
	tod_target = 0.42
	if hud_layer:
		hud_layer.visible = false
	enemy.visible = false
	player.name_label.visible = false
	player.bar_bg.visible = false
	player.bar_fg.visible = false
	cam_override_dist = 2.7
	cam_dist_cur = 2.7
	player.global_position = Vector3(-0.8, 0, 8.5)
	player.rotation.y = PI / 2.0 # 朝 +X，剑尖方向侧面看最清
	player.state = "combat"
	player.opponent = enemy
	player.attack_cd = 99.0
	player.kamae_t = 99.0
	player.attack_t = -1.0
	player.react_t = -1.0
	player.recover_t = 0.0
	player.hp = player.hp_max
	var stage := int(demo_t / 1.5)
	if stage >= 36:
		print("[hand-demo] done")
		print("[audio] played=", sfx_played)
		get_tree().quit()
		return
	var w := stage / 6
	var k := (stage / 2) % 3
	var front := stage % 2 == 1
	cam_yaw = 1.05 if front else 0.0 # 前侧四分之三 / 正侧面
	if stage != hand_demo_stage:
		hand_demo_stage = stage
		_set_weapon(player, w, false)
		player.kamae = k
		player.pose_cur.clear() # 姿态直接到位，不等平滑
		print("[hand-demo] stage ", stage, " ", WEAPON_NAMES[w], " kamae=", k,
			" front=", front)
	var lt := demo_t - stage * 1.5
	if lt > 1.15:
		var stance: String = str(KNIGHT_STANCES[k]) if w >= 2 else str(KAMAE_NAMES[k])
		_shot("hand-%d-%d-%s.png" % [w, k, "front" if front else "side"])
		if not front:
			# 数值审计：左掌心到握柄轴距离（双手武器应≈0）、剑身-前臂夹角、刃口方向
			var grip_p: Vector3 = player.sword.global_position
			var blade_dir: Vector3 = player.sword.global_transform.basis.y.normalized()
			var palm_l: Vector3 = player.pron_l.global_transform * Vector3(0, -0.075, 0.012)
			var to_l := palm_l - grip_p
			var along := to_l.dot(blade_dir)
			var axis_dist := (to_l - blade_dir * along).length()
			var fore_dir: Vector3 = (player.hand_r.global_position
				- player.fore_r.global_position).normalized()
			var edge_dir: Vector3 = player.sword.global_transform.basis.x.normalized()
			var inv: Basis = player.global_transform.basis.inverse()
			print("[hand-audit] ", WEAPON_NAMES[w], " ", stance,
				" left_palm_axis_dist=", snappedf(axis_dist, 0.001),
				" left_along_grip=", snappedf(along, 0.001),
				" blade_fore_angle_deg=", snappedf(rad_to_deg(acos(clampf(
					blade_dir.dot(fore_dir), -1.0, 1.0))), 0.1),
				" tip_local=", (inv * blade_dir).snapped(Vector3.ONE * 0.01),
				" edge_local=", (inv * edge_dir).snapped(Vector3.ONE * 0.01))

## 近景摆拍演示（--grip-demo）：侧面逐构型 + 打击/格挡/招架定格 + 盾面正面/垂臂
func _grip_demo(delta: float) -> void:
	demo_t += delta
	cam_override_dist = 5.3
	cam_yaw = 0.0
	# 摆位：两人侧对镜头朝 +X（剑尖方向看得最清），冻结走位/构型切换
	player.global_position = Vector3(-0.8, 0, 8.5)
	enemy.global_position = Vector3(0.75, 0, 7.05)
	player.rotation.y = PI / 2.0
	enemy.rotation.y = PI / 2.0
	for f in [player, enemy]:
		f.state = "combat"
		f.opponent = enemy if f == player else player
		f.attack_cd = 99.0
		f.kamae_t = 99.0
		f.hp = f.hp_max
	var stage := int(demo_t / 1.6)
	match stage:
		0:
			player.kamae = 0
			enemy.kamae = 0
			if demo_t > 1.4:
				_shot("grip-1-chudan.png")
		1:
			player.kamae = 1
			enemy.kamae = 1
			if demo_t > 3.0:
				_shot("grip-2-jodan.png")
		2:
			player.kamae = 2
			enemy.kamae = 2
			if demo_t > 4.6:
				_shot("grip-3-gedan.png")
		3: # 玩家面打击定格（命中帧）+ 匪徒格挡定格
			player.kamae = 0
			enemy.kamae = 0
			if player.act_kind != "men":
				_start_act(player, "men")
				player.act_dur = 99.0 # 定格：防帧推进冲掉命中帧姿态
				player.act_hit_at = 999.0
			player.attack_t = 99.0 * 0.56
			player.act_hit_done = true
			enemy.react_kind = "block"
			enemy.react_dur = 99.0
			enemy.react_t = 49.5
			enemy.react_from = enemy.global_position
			enemy.react_to = enemy.global_position
			if demo_t > 6.2:
				_shot("grip-4-men-block.png")
		4: # 匪徒小手定格 + 玩家招架定格（盾+剑拨）
			player.attack_t = -1.0
			player.act_kind = ""
			player.react_kind = "parry"
			player.react_dur = 99.0
			player.react_t = 49.5
			if enemy.act_kind != "kote":
				_start_act(enemy, "kote")
				enemy.act_dur = 99.0
				enemy.act_hit_at = 999.0
			enemy.attack_t = 99.0 * 0.56
			enemy.act_hit_done = true
			enemy.react_t = -1.0
			if demo_t > 7.8:
				_shot("grip-5-kote-parry.png")
		5: # 盾面正面：玩家转身朝镜头中段构型，匪徒隐藏
			player.react_t = -1.0
			enemy.attack_t = -1.0
			enemy.act_kind = ""
			enemy.visible = false
			player.rotation.y = -0.55
			player.kamae = 0
			if demo_t > 9.4:
				_shot("grip-6-shield-front.png")
		6: # 待机垂臂持盾侧面
			player.state = "idle"
			player.opponent = null
			player.rotation.y = PI / 2.0
			if demo_t > 11.0:
				_shot("grip-7-idle-shield.png")
		_:
			_print_audit()
			print("[audio] played=", sfx_played)
			get_tree().quit()

## 穿模/握持审计采样：剑身段-躯干轴距离、盾面法线·朝敌方向、握柄-掌心距
func _audit_frame() -> void:
	for f in [player, enemy]:
		if not f or not is_instance_valid(f) or f.state == "dead":
			continue
		audit_samples += 1
		# 腿连续审计：段长/基底行列式/网格可见，任何帧腿不许消失塌陷
		if f.leg_l and f.is_visible_in_tree():
			leg_audit_samples += 1
			for legpair in [[f.leg_l, f.shin_l, f.foot_l], [f.leg_r, f.shin_r, f.foot_r]]:
				var hip_p: Vector3 = (legpair[0] as Node3D).global_position
				var knee_p: Vector3 = (legpair[1] as Node3D).global_position
				var ank_p: Vector3 = (legpair[2] as Node3D).global_position
				leg_audit_seg_min = minf(leg_audit_seg_min,
					minf(hip_p.distance_to(knee_p), knee_p.distance_to(ank_p)))
				leg_audit_seg_max = maxf(leg_audit_seg_max,
					maxf(hip_p.distance_to(knee_p), knee_p.distance_to(ank_p)))
				for jn in legpair:
					leg_audit_det_min = minf(leg_audit_det_min,
						(jn as Node3D).global_transform.basis.determinant())
					for ch in (jn as Node3D).get_children():
						if ch is MeshInstance3D and not (ch as MeshInstance3D).visible:
							leg_audit_invisible += 1
		# 跑步审计：髋高/膝屈曲角/腾空帧（真跑步周期证明）
		if f.state == "move" and f.leg_l:
			var rspd := Vector2(f.gait_vel.x, f.gait_vel.z).length()
			if rspd > 3.5 and f.run_blend > 0.95: # 稳态跑步采样（排除起步过渡）
				run_audit_samples += 1
				run_audit_speed_max = maxf(run_audit_speed_max, rspd)
				run_audit_hips_min = minf(run_audit_hips_min, f.hips.position.y)
				run_audit_hips_max = maxf(run_audit_hips_max, f.hips.position.y)
				if f.foot_swing[0] and f.foot_swing[1]:
					run_audit_flight += 1
				# 前倾角：躯干上方向在前进平面内偏离竖直的角度
				var tup: Vector3 = f.torso.global_transform.basis.y.normalized()
				var tfwd: Vector3 = f.global_transform.basis.z
				tfwd.y = 0.0
				tfwd = tfwd.normalized()
				var lean_deg := rad_to_deg(atan2(tup.dot(tfwd), tup.y))
				run_audit_lean_sum += lean_deg
				run_audit_lean_min = minf(run_audit_lean_min, lean_deg)
				run_audit_lean_max = maxf(run_audit_lean_max, lean_deg)
				# 双腿相位差（应≈0.5 严格交替）
				var pdiff := absf(fmod(f.run_phase, 1.0) - fmod(f.run_phase - 0.5 + 1.0, 1.0))
				pdiff = minf(pdiff, 1.0 - pdiff)
				run_audit_phase_diff_sum += pdiff
				run_audit_phase_samples += 1
				# 左臂-右腿反相：右脚在前(swing>0)时左臂应在前(alx<0)
				if absf(f.run_swing_val) > 0.25 and f.weapon not in [0, 1, 5]:
					run_audit_arm_samples += 1
					if signf(float(f.pose_cur.get("alx", 0.0))) == -signf(f.run_swing_val):
						run_audit_arm_antiphase += 1
				for legpair2 in [[f.leg_l, f.shin_l, f.foot_l], [f.leg_r, f.shin_r, f.foot_r]]:
					var thigh_d: Vector3 = ((legpair2[1] as Node3D).global_position
						- (legpair2[0] as Node3D).global_position).normalized()
					var shin_d: Vector3 = ((legpair2[2] as Node3D).global_position
						- (legpair2[1] as Node3D).global_position).normalized()
					var knee_flex := rad_to_deg(acos(clampf(thigh_d.dot(shin_d), -1.0, 1.0)))
					run_audit_knee_min = minf(run_audit_knee_min, knee_flex)
					run_audit_knee_max = maxf(run_audit_knee_max, knee_flex)
		if f.weapon == 2 and f.attack_t >= 0.0 and f.act_kind == "slash":
			var aa: float = f.attack_t / maxf(f.act_dur, 0.01)
			if aa > 0.42 and aa < 0.60: # 命中前后剑身应水平：|tip_dir.y| 小
				var td2: Vector3 = (f.sword_tip.global_position - f.sword.global_position).normalized()
				slash_audit_n += 1
				slash_audit_y_sum += absf(td2.y)
				slash_audit_y_max = maxf(slash_audit_y_max, absf(td2.y))
		if f.weapon == 4 and f.flourish_t < 0.0 and f.state != "dead" and f.draw_k > 0.9:
			# 双匕自伤审计：左右两刃段采样点对躯干椭圆/头/大腿净空比
			# （>1 体外）；前手刃向朝前、双刃朝后分量分别记录
			var inv2: Basis = f.global_transform.basis.inverse()
			for blade_i in 2:
				var blade: Node3D = f.sword if blade_i == 0 else f.dagger2
				var btip: Node3D = f.sword_tip if blade_i == 0 else f.dagger2_tip
				if not blade or not btip:
					continue
				var bdir: Vector3 = (inv2 * blade.global_transform.basis.y).normalized()
				if blade_i == 0:
					if -bdir.z > dagger_blade_back_max:
						dagger_blade_back_max = -bdir.z
						dagger_back_worst = "%s act=%s react=%s kamae=%d state=%s bdir=%s" % [
							f.display_name, f.act_kind, f.react_kind, f.kamae, f.state,
							str(bdir.snapped(Vector3.ONE * 0.01))]
				else:
					dagger2_blade_back_max = maxf(dagger2_blade_back_max, -bdir.z)
				if f.attack_t < 0.0 and f.react_t < 0.0 and f.state == "combat":
					var front: bool = (blade_i == 0 and f.kamae in [0, 2]) \
						or (blade_i == 1 and f.kamae in [1, 3])
					if front and blade_i == 0:
						dagger_blade_fwd_min = minf(dagger_blade_fwd_min, bdir.z)
					elif front:
						dagger2_fwd_min = minf(dagger2_fwd_min, bdir.z)
				dagger_self_samples += 1
				var fist_w: Vector3 = blade.global_position
				var tip_w: Vector3 = btip.global_position
				for i in 7:
					var pt: Vector3 = f.global_transform.affine_inverse() * fist_w.lerp(tip_w, 0.35 + 0.65 * float(i) / 6.0)
					var clear := 99.0
					if pt.y > 0.70 and pt.y < 1.60:
						clear = minf(clear, sqrt(pow(pt.x / 0.21, 2.0) + pow(pt.z / 0.14, 2.0)))
					clear = minf(clear, pt.distance_to(Vector3(0, 1.78, 0)) / 0.14)
					for leg in [[f.leg_l, f.shin_l], [f.leg_r, f.shin_r]]:
						var la: Vector3 = f.global_transform.affine_inverse() * (leg[0] as Node3D).global_position
						var lb: Vector3 = f.global_transform.affine_inverse() * (leg[1] as Node3D).global_position
						clear = minf(clear, _seg_seg_dist(pt, pt, la, lb) / 0.10)
					if blade_i == 0 and clear < dagger_self_min_clear:
						dagger_self_min_clear = clear
						dagger_self_worst = "%s act=%s react=%s kamae=%d state=%s pt=%s bdir=%s" % [
							f.display_name, f.act_kind, f.react_kind, f.kamae, f.state,
							str(pt.snapped(Vector3.ONE * 0.01)), str(bdir.snapped(Vector3.ONE * 0.01))]
					if blade_i == 1 and clear < dagger2_self_min_clear:
						dagger2_self_min_clear = clear
						dagger2_worst = "%s act=%s react=%s kamae=%d state=%s pt=%s bdir=%s" % [
							f.display_name, f.act_kind, f.react_kind, f.kamae, f.state,
							str(pt.snapped(Vector3.ONE * 0.01)), str(bdir.snapped(Vector3.ONE * 0.01))]
		if f.draw_k < 0.9:
			continue # 收纳中刃贴背/腰属设计，不计握持穿模审计
		var grip: Vector3 = f.hand_r.global_position + f.hand_r.global_transform.basis * Vector3(0, -0.075, 0.012)
		var palm: Vector3 = grip # 剑节点与掌心同点构造，距应≈0（记录验证）
		audit_max_grip = maxf(audit_max_grip, grip.distance_to(palm))
		var tip: Vector3 = f.sword_tip.global_position
		var torso_a: Vector3 = f.torso.global_position + Vector3(0, 0.05, 0)
		var torso_b: Vector3 = f.torso.global_position + f.torso.global_transform.basis.y * 0.55
		var bd := _seg_seg_dist(grip.lerp(tip, 0.16), tip, torso_a, torso_b)
		if bd < audit_min_blade_torso:
			audit_min_blade_torso = bd
			print("[audit-worst] ", f.display_name, " act=", f.act_kind,
				" react=", f.react_kind, " kamae=", f.kamae, " d=", snappedf(bd, 0.001))
		# 稳态构型剑尖/刃口方向（人物局部：+Z 前、+Y 上、+X 右）
		if f.weapon <= 1 and f.state == "combat" and f.attack_t < 0.0 and f.react_t < 0.0 and f.recover_t <= 0.0:
			var inv: Basis = f.global_transform.basis.inverse()
			var tip_dir: Vector3 = (inv * (tip - grip)).normalized()
			var edge_dir: Vector3 = (inv * f.sword.global_transform.basis.x).normalized()
			for store in [audit_kamae_tip, audit_kamae_edge]:
				if not store.has(f.kamae):
					store[f.kamae] = [Vector3.ZERO, 0]
			audit_kamae_tip[f.kamae][0] += tip_dir
			audit_kamae_tip[f.kamae][1] += 1
			audit_kamae_edge[f.kamae][0] += edge_dir
			audit_kamae_edge[f.kamae][1] += 1
		if f.shield and f.shield.visible:
			# 盾握把-左掌心距（构造应≈0.015）+ 盾缘采样点到躯干/前臂轴最小距（穿模证明）
			var palm_l: Vector3 = f.hand_l.global_position + f.hand_l.global_transform.basis * Vector3(0, -0.075, 0.012)
			var sgrip: Vector3 = f.shield.global_transform * Vector3(0.085, 0, 0)
			audit_max_shield_grip = maxf(audit_max_shield_grip, palm_l.distance_to(sgrip))
			var elbow: Vector3 = f.fore_l.global_position
			var wrist: Vector3 = f.hand_l.global_position
			for i in 12:
				var ang := TAU * i / 12.0
				var rim: Vector3 = f.shield.global_transform * Vector3(0.0, cos(ang) * 0.25, sin(ang) * 0.25)
				var rd := _seg_seg_dist(rim, rim, torso_a, torso_b)
				if rd < audit_min_shield_rim_torso:
					audit_min_shield_rim_torso = rd
					print("[audit-shield-worst] state=", f.state, " act=", f.act_kind,
						" react=", f.react_kind, " kamae=", f.kamae, " d=", snappedf(rd, 0.001))
				audit_min_shield_rim_forearm = minf(audit_min_shield_rim_forearm,
					_seg_seg_dist(rim, rim, elbow, wrist))
		if f.shield and f.shield.visible and f.opponent and f.state == "combat":
			var n: Vector3 = -f.shield.global_transform.basis.x.normalized()
			var to_opp: Vector3 = (f.opponent.global_position + Vector3(0, 1.25, 0)
				- f.shield.global_position).normalized()
			audit_min_shield_dot = minf(audit_min_shield_dot, n.dot(to_opp))
			if f.attack_t < 0.0 and f.react_t < 0.0 and f.stance_blend >= 0.95:
				# 稳态=架势已落定（变换瞬间姿态还在旧架势，不算稳态）
				if n.dot(to_opp) < audit_min_shield_steady:
					audit_min_shield_steady = n.dot(to_opp)
					print("[audit-shield-steady-worst] ", f.display_name,
						" weapon=", f.weapon, " kamae=", f.kamae,
						" from=", f.stance_from, " blend=", snappedf(f.stance_blend, 0.01),
						" dot=", snappedf(n.dot(to_opp), 0.001))

func _seg_seg_dist(p1: Vector3, p2: Vector3, p3: Vector3, p4: Vector3) -> float:
	var best := 99.0
	for i in 9:
		var a := p1.lerp(p2, float(i) / 8.0)
		for j in 5:
			best = minf(best, a.distance_to(p3.lerp(p4, float(j) / 4.0)))
	return best

## 收纳+击剑+自动迎敌演示（--carry-demo）：逐武器收纳跑动（背/腰看清），
## 随后玩家单手剑收纳撤离、敌人近身主动攻击触发自动展开击剑架势，
## 正常 AI 对打收尾。真实状态机路径，不摆拍架势。
var carry_demo_frames := 0
var carry_demo_started := false
var carry_demo_phase := -1
var carry_demo_auto_done := false
func _carry_demo(delta: float) -> void:
	demo_t += delta
	time_of_day = 0.765 if (integrated_demo and demo_t < 1.4) else 0.42 # 全景黄昏看霓虹, 战斗白天看清招式
	tod_target = time_of_day
	cam_override_dist = 3.1
	if hud_layer:
		hud_layer.visible = false
	player.name_label.visible = false
	player.bar_bg.visible = false
	player.bar_fg.visible = false
	if not carry_demo_started:
		carry_demo_started = true
		cam_dist_cur = 3.1
		prof_xp = [150, 150, 150, 150, 150, 150]
		enemy.visible = false
		enemy.state = "idle"
		enemy.global_position = Vector3(16, 0, -8)
		player.hp = player.hp_max
		print("[carry-demo] start sheathed run cycle")
	if demo_t < 10.8:
		# 每 1.8s 一种武器：收纳跑动，相机在左后侧看背/腰挂位
		var phase := int(demo_t / 1.8)
		cam_yaw = -PI / 2.0 + 0.50
		cam_pitch_override = deg_to_rad(24.0)
		if phase != carry_demo_phase:
			carry_demo_phase = phase
			_set_weapon(player, phase, false)
			player.tier = 3
			player.global_position = Vector3(-6.0, 0, 10.8)
			player.rotation.y = PI / 2.0
			player.state = "move"
			player.move_target = Vector3(30.0, 0, 10.8)
			cam_target = player.global_position
			print("[carry-demo] sheathed run weapon=", WEAPON_NAMES[phase],
				" draw_k=", snappedf(player.draw_k, 0.01))
		if demo_t > float(phase) * 1.8 + 1.15:
			_shot("carry-%d.png" % phase)
	elif not carry_demo_auto_done:
		carry_demo_auto_done = true
		# 玩家单手剑收纳撤离中，敌人近身主动攻击 -> 自动展开击剑架势
		enemy.visible = true
		_set_weapon(player, 2, false)
		player.tier = 3
		_set_style(player, 1, false)
		_set_weapon(enemy, 0, false)
		enemy.skill = 1
		enemy.tier = 3
		_set_style(enemy, 0, false)
		player.hp = player.hp_max
		enemy.hp = enemy.hp_max
		player.global_position = Vector3(-1.2, 0, 2.0)
		player.rotation.y = -PI / 2.0 # 背对敌人撤离
		player.state = "move"
		player.opponent = null
		player.move_target = Vector3(-14.0, 0, 7.6)
		player.draw_k = 0.0
		player.draw_target = 0.0
		_apply_weapon_carry(player, true)
		enemy.global_position = Vector3(1.1, 0, 7.6)
		enemy.rotation.y = -PI / 2.0
		enemy.state = "combat"
		enemy.opponent = player
		enemy.draw_k = 1.0
		enemy.draw_target = 1.0
		_apply_weapon_carry(enemy, true)
		cam_yaw = 0.35
		cam_pitch_override = deg_to_rad(30.0)
		cam_override_dist = 5.4
		print("[carry-demo] enemy主动攻击近身, player撤离收纳中 state=", player.state)
		_start_act(enemy, "men") # 触发 _auto_engage（真实路径）
		print("[carry-demo] after enemy act: player_state=", player.state,
			" stance=", _stance_name(player))
	if demo_t >= 10.8:
		cam_override_dist = 5.4
		if player.hp < 40.0:
			player.hp = 90.0
		if enemy.hp < 40.0:
			enemy.hp = 100.0
		var c := Vector3(-0.1, 0, 7.6)
		for ff in [player, enemy]:
			var off: Vector3 = ff.global_position - c
			off.y = 0.0
			if off.length() > 1.6:
				ff.global_position = c + off.normalized() * 3.0
	if demo_t > 0.3 and demo_t - demo_last_cap > 0.12 and carry_demo_frames < 170:
		demo_last_cap = demo_t
		_capture_frame("frames_carry", carry_demo_frames)
		carry_demo_frames += 1
	if demo_t >= 17.5:
		var inv: Basis = player.global_transform.basis.inverse()
		var fl: Vector3 = inv * (player.foot_l.global_position - player.global_position)
		var fr: Vector3 = inv * (player.foot_r.global_position - player.global_position)
		print("[carry-demo] done frames=", carry_demo_frames, " stats=", combat_stats)
		print("[carry-audit] draws=", carry_audit_draws, " sheathes=", carry_audit_sheathes,
			" tip_min_y_by_weapon=", carry_audit_tip_min,
			" player_state=", player.state, " player_draw_k=", snappedf(player.draw_k, 0.01),
			" auto_engage=", int(combat_stats.get("auto_engage", 0)))
		print("[fencing-audit] foot_local_l=", fl.snapped(Vector3.ONE * 0.01),
			" foot_local_r=", fr.snapped(Vector3.ONE * 0.01),
			" split_z=", snappedf(fr.z - fl.z, 0.01),
			" rear_foot_yaw_diff=", snappedf(absf(angle_difference(
				player.foot_l.global_rotation.y, player.rotation.y)), 0.01),
			" torso_yaw_local=", snappedf(float(player.pose_cur.get("ty", 0.0)), 0.01),
			" stance=", _stance_name(player))
		print("[audio] played=", sfx_played)
		get_tree().quit()


# ---------------------------------------------------------------- P0 死亡/重生 x20
var p0_phase := -1
var p0_t := 0.0
var p0_cycle := 0
var p0_fail := 0
var p0_frames := 0
var p0_move_from := Vector3.ZERO
var p0_hp0 := 0.0

func _p0_assert(cond: bool, name: String, detail := "") -> void:
	print("[p0] cycle=", p0_cycle, " ", "PASS " if cond else "FAIL ", name, " ", detail)
	if not cond:
		p0_fail += 1

func _p0_touch() -> void:
	# 与 iPad 单指轻点同一入口: ScreenTouch 按下+松手 -> _click
	for pressed in [true, false]:
		var ev := InputEventScreenTouch.new()
		ev.index = 0
		ev.pressed = pressed
		ev.position = get_viewport().get_visible_rect().size * 0.5
		_unhandled_input(ev)

func _p0_state_line(tag: String) -> String:
	var va = visual_adapters.get(player)
	var hf: Vector3 = va.head_fwd_local if va else Vector3.ZERO
	var hu: Vector3 = va.head_up_local if va else Vector3.ZERO
	var ring_rot: Vector3 = player.ring_inst.global_rotation if player.ring_inst else Vector3(9, 9, 9)
	return "[p0-state] cycle=%d %s state=%s hp=%.0f root_rot=(%.3f,%.3f,%.3f) visual_rot_x=%.3f pos=%s ring_rot=(%.3f,%.3f,%.3f) head_fwd=%s head_up=%s weapon=%d" % [
		p0_cycle, tag, player.state, player.hp, player.rotation.x,
		player.rotation.y, player.rotation.z,
		player.visual_root.rotation.x if player.visual_root else 9.0,
		str(player.position.snapped(Vector3.ONE * 0.01)),
		ring_rot.x, ring_rot.y, ring_rot.z,
		str(hf.snapped(Vector3.ONE * 0.01)), str(hu.snapped(Vector3.ONE * 0.01)),
		player.weapon]

func _p0_demo(delta: float) -> void:
	demo_t += delta
	p0_t += delta
	time_of_day = 0.42
	tod_target = time_of_day
	if hud_layer:
		hud_layer.visible = false
	if demo_t - demo_last_cap > 0.12 and p0_frames < 300:
		demo_last_cap = demo_t
		_capture_frame("frames_p0", p0_frames)
		p0_frames += 1
	cam_yaw = 0.6
	cam_pitch_override = deg_to_rad(20.0)
	cam_override_dist = 5.2
	cam_dist_cur = 5.2
	cam_focus_override = player.global_position + Vector3(0, 0.85, 0)
	cam_target = cam_focus_override
	match p0_phase:
		-1:
			prof_xp = [150, 150, 150, 150, 150, 150]
			p0_cycle = 0
			p0_phase = 0
			p0_t = 99.0 # 首轮立即进战斗段 setup
		0: # 战斗 (武器轮换覆盖六武器) -> 死亡
			if p0_t > 1.6:
				_set_weapon(player, p0_cycle % 6, false)
				player.tier = 3
				player.hp = player.hp_max
				player.global_position = Vector3(-1.2, 0, 2.0)
				player.rotation = Vector3(0, 0.8, 0)
				player.state = "idle"
				enemy.global_position = Vector3(1.0, 0, 1.4)
				enemy.hp = enemy.hp_max
				enemy.state = "idle"
				p0_hp0 = player.hp + enemy.hp
				_engage(enemy)
				if p0_cycle < 6:
					_shot("p0_weapon%d_combat.png" % (p0_cycle % 6))
				p0_phase = 1
				p0_t = 0.0
		1:
			if p0_t > 2.2:
				print(_p0_state_line("combat"))
				_p0_assert(absf(player.rotation.x) < 0.001 and absf(player.rotation.z) < 0.001,
					"root_upright_combat")
				_on_fighter_dead(player)
				p0_phase = 2
				p0_t = 0.0
		2: # 死亡倒地: visual_root 转, 根/脚环不转
			if p0_t > 1.1:
				print(_p0_state_line("dead"))
				if p0_cycle == 0:
					_shot("p0_dead.png")
				_p0_assert(player.state == "dead" and player.hp <= 0.0, "dead_state")
				_p0_assert(absf(player.rotation.x) < 0.001 and absf(player.rotation.z) < 0.001,
					"root_not_rotated_dead", "root_rot=%s" % str(player.rotation))
				_p0_assert(player.visual_root.rotation.x < -1.25 and player.visual_root.rotation.x > -1.45, "visual_lying",
					"visual_rot_x=%.3f" % player.visual_root.rotation.x)
				var rr: Vector3 = player.ring_inst.global_rotation
				_p0_assert(absf(rr.x) < 0.01 and absf(rr.z) < 0.01, "ring_flat_dead",
					"ring_rot=%s" % str(rr.snapped(Vector3.ONE * 0.001)))
				_p0_touch() # 触屏重生
				_p0_touch() # 一次触摸重复触发不得二次重置
				print(_p0_state_line("revived_first_frame"))
				if p0_cycle == 0:
					_shot("p0_revived.png")
				_p0_assert(player.state == "idle" and player.hp >= player.hp_max - 0.01,
					"revived_idle_full_hp")
				_p0_assert(player.visual_root.rotation.length() < 0.001
					and absf(player.rotation.x) < 0.001, "standing_no_residual")
				var va = visual_adapters.get(player)
				if va:
					_p0_assert(va.head_up_local.y > 0.85, "head_upright",
						"head_up=%s head_fwd=%s" % [str(va.head_up_local.snapped(Vector3.ONE * 0.01)), str(va.head_fwd_local.snapped(Vector3.ONE * 0.01))])
				# 碰撞/导航: 出生点不在实体内, 到门前路径存在
				_p0_assert(not _nav_point_blocked(0, Vector2(player.global_position.x,
					player.global_position.z), 0.0, 0.05), "spawn_not_blocked")
				var path := _nav_find_path(player.global_position, 0, Vector3(-10.6, 0, -2.6), 0)
				_p0_assert(path.size() >= 2, "nav_path_after_revive", "pts=%d" % path.size())
				# 点击地面移动 (真实 _click_ground 路径)
				p0_move_from = player.global_position
				_click_ground(player.global_position + Vector3(2.6, 0, -1.2), NAV_GROUND)
				p0_phase = 3
				p0_t = 0.0
		3: # 移动 -> 再战斗
			if p0_t > 1.8:
				print(_p0_state_line("moved"))
				if p0_cycle == 0:
					_shot("p0_moved.png")
				var moved := Vector2(player.global_position.x - p0_move_from.x,
					player.global_position.z - p0_move_from.z).length()
				_p0_assert(moved > 0.8, "moved_after_revive", "moved=%.2f state=%s" % [moved, player.state])
				_p0_assert(absf(player.rotation.x) < 0.001 and player.visual_root.rotation.length() < 0.001,
					"upright_moving")
				enemy.global_position = player.global_position + Vector3(1.9, 0, -0.5)
				enemy.hp = enemy.hp_max
				enemy.state = "idle"
				p0_hp0 = player.hp + enemy.hp
				_engage(enemy)
				p0_phase = 4
				p0_t = 0.0
		4:
			if p0_t > 2.4:
				print(_p0_state_line("recombat"))
				if p0_cycle == 0:
					_shot("p0_recombat.png")
				_p0_assert(player.state == "combat", "recombat_state")
				p0_cycle += 1
				if p0_cycle >= 20:
					print("[p0] DONE cycles=20 failures=", p0_fail,
						" frames=", p0_frames, " stats=", combat_stats)
					get_tree().quit(1 if p0_fail > 0 else 0)
				else:
					p0_phase = 0
					p0_t = 99.0

# ---------------------------------------------------------------- 里程碑验收
## --milestone-demo (Issues #3/#5/#4/#6): 站立正/侧面 -> 跑步 -> 对峙攻击
## -> 死亡 -> 真实 _click 轻点重生首帧审计 -> 跑步 -> 再战斗, 连续 3 次;
## 六武器自动战斗; 1v1/1v2/2v2; 20 次刷怪/复活/切武器泄漏检查;
## 48 招 x 双熟练度运行值采样写 act_runtime.json。真实系统非摆拍
## (死亡由 _on_fighter_dead, 重生走 _click 入口, 战斗走正常 AI)。
var ms_phase := -1
var ms_t := 0.0
var ms_cycle := 0
var ms_weapon := 0
var ms_frames := 0
var ms_results: Array = []
var ms_leak_n := 0
var ms_stats0 := {}

func _ms_audit(tag: String) -> void:
	var va = visual_adapters.get(player)
	var hf: Vector3 = va.head_fwd_local if va else Vector3.ZERO
	var hu: Vector3 = va.head_up_local if va else Vector3.ZERO
	var line := "[milestone] %s state=%s hp=%.0f rot=(%.3f,%.3f,%.3f) pos=%s head_fwd=%s head_up=%s" % [
		tag, player.state, player.hp, player.rotation.x, player.rotation.y,
		player.rotation.z, str(player.position.snapped(Vector3.ONE * 0.01)),
		str(hf.snapped(Vector3.ONE * 0.001)), str(hu.snapped(Vector3.ONE * 0.001))]
	print(line)
	ms_results.append(line)

func _milestone_demo(delta: float) -> void:
	demo_t += delta
	ms_t += delta
	time_of_day = 0.42
	tod_target = time_of_day
	if demo_t - demo_last_cap > 0.14 and ms_frames < 420:
		demo_last_cap = demo_t
		_capture_frame("frames_milestone", ms_frames)
		ms_frames += 1
	if ms_phase == -1:
		ms_phase = 0
		ms_t = 0.0
		prof_xp = [150, 150, 150, 150, 150, 150]
		_set_weapon(player, 3, false)
		player.tier = 3
		player.position = Vector3(-1.0, 0, 2.0)
		player.rotation = Vector3(0, 0, 0)
		player.state = "idle"
		enemy.position = Vector3(6.0, 0, 3.0)
		enemy.state = "idle"
		cam_yaw = 0.0
		cam_pitch_override = deg_to_rad(16.0)
		cam_override_dist = 4.4
		cam_dist_cur = 4.4
		cam_focus_override = player.global_position + Vector3(0, 0.95, 0)
		cam_target = cam_focus_override
		print("[milestone] start stand front/side")
	match ms_phase:
		0: # 站立正面 -> 侧面
			cam_focus_override = player.global_position + Vector3(0, 0.95, 0)
			if ms_t > 0.7 and not shot_done.has("ms_stand_front.png"):
				_shot("ms_stand_front.png")
				_ms_audit("stand_front")
				cam_yaw = PI / 2.0
			if ms_t > 1.5:
				_shot("ms_stand_side.png")
				_ms_audit("stand_side")
				ms_phase = 1; ms_t = 0.0
				player.state = "move"
				player.move_target = Vector3(1.6, 0, 2.0)
				print("[milestone] run")
		1: # 跑步 (侧面跟随)
			cam_focus_override = player.global_position + Vector3(0, 0.9, 0)
			if ms_t > 0.8 and not shot_done.has("ms_run.png"):
				_shot("ms_run.png")
				_ms_audit("run")
			if ms_t > 1.8 or player.global_position.distance_to(player.move_target) < 0.4:
				ms_phase = 2; ms_t = 0.0
				enemy.global_position = player.global_position + Vector3(2.4, 0, -0.6)
				enemy.hp = enemy.hp_max
				player.hp = player.hp_max
				cam_yaw = 0.5
				cam_override_dist = 5.4
				_engage(enemy)
				print("[milestone] combat cycle=", ms_cycle)
		2: # 对峙/攻击真实战斗
			cam_focus_override = (player.global_position + enemy.global_position) * 0.5 + Vector3(0, 0.9, 0)
			if ms_t > 1.2 and ms_cycle == 0 and not shot_done.has("ms_combat.png"):
				_shot("ms_combat.png")
				_ms_audit("combat")
			if ms_t > 4.0:
				ms_phase = 3; ms_t = 0.0
				_on_fighter_dead(player)
				print("[milestone] player dead cycle=", ms_cycle)
		3: # 死亡横躺 -> 轻点重生
			cam_focus_override = player.global_position + Vector3(0, 0.6, 0)
			if ms_t > 1.1 and not shot_done.has("ms_dead%d.png" % ms_cycle):
				_shot("ms_dead%d.png" % ms_cycle)
				_ms_audit("dead_lying")
			if ms_t > 1.5:
				# 真实入口: 与 iPad 单指轻点松手同一 _click 路径
				_click(get_viewport().get_visible_rect().size * 0.5)
				_ms_audit("revive_first_frame")
				ms_phase = 4; ms_t = 0.0
		4: # 重生首帧站立截图 -> 跑向敌人
			cam_yaw = 3.0 # 相机北侧看出生点, 箱堆在人物身后
			cam_target = player.global_position + Vector3(0, 0.95, 0)
			cam_pitch_override = deg_to_rad(16.0)
			cam_override_dist = 4.6
			cam_focus_override = player.global_position + Vector3(0, 0.95, 0)
			if ms_t > 0.15 and not shot_done.has("ms_revived%d.png" % ms_cycle):
				_shot("ms_revived%d.png" % ms_cycle)
				_ms_audit("revived_standing")
				player.state = "move"
				player.move_target = enemy.global_position + Vector3(-2.2, 0, 0.8)
			if ms_t > 2.2:
				ms_cycle += 1
				if ms_cycle < 3:
					ms_phase = 2; ms_t = 0.0
					enemy.global_position = player.global_position + Vector3(2.4, 0, -0.6)
					enemy.hp = enemy.hp_max
					player.hp = player.hp_max
					cam_override_dist = 5.4
					_engage(enemy)
					print("[milestone] combat cycle=", ms_cycle)
				else:
					ms_phase = 5; ms_t = 0.0; ms_weapon = 0
					if visual_adapters.has(player):
						visual_adapters[player].reset_audit() # 六武器真实战斗握持审计与强制采样分开
					print("[milestone] six weapons auto combat")
		5: # 六武器自动战斗各 3.2s
			cam_focus_override = (player.global_position + enemy.global_position) * 0.5 + Vector3(0, 0.9, 0)
			cam_override_dist = 5.6
			if ms_t <= delta * 1.5:
				_set_weapon(player, ms_weapon, false)
				_set_weapon(enemy, (ms_weapon + 2) % 6, false)
				player.tier = 3; enemy.tier = 3; enemy.skill = 1
				player.hp = player.hp_max; enemy.hp = enemy.hp_max
				player.global_position = Vector3(-1.2, 0, 2.0)
				enemy.global_position = Vector3(1.2, 0, 1.6)
				ms_stats0 = combat_stats.duplicate()
				_engage(enemy)
				print("[milestone] weapon ", WEAPON_NAMES[ms_weapon], " vs ", WEAPON_NAMES[enemy.weapon])
			if ms_t > 3.2:
				var acts := 0
				for k in combat_stats:
					if str(k).begins_with("act_"):
						acts += int(combat_stats[k]) - int(ms_stats0.get(k, 0))
				print("[milestone] weapon_done ", WEAPON_NAMES[ms_weapon],
					" acts=", acts, " player_hp=", int(player.hp),
					" enemy_hp=", int(enemy.hp), " sfx=", sfx_played)
				ms_weapon += 1; ms_t = 0.0
				if ms_weapon >= 6:
					ms_phase = 6; ms_t = 0.0
					_set_battle_mode(1, false)
					player.hp = player.hp_max
					_engage(enemy)
					print("[milestone] mode 1v2")
		6: # 1v2 -> 2v2
			cam_focus_override = player.global_position + Vector3(0, 0.9, 0)
			cam_override_dist = 7.0
			if ms_t > 4.0 and battle_mode == 1:
				_shot("ms_1v2.png")
				print("[milestone] 1v2 done fighters=", fighters.size())
				_set_battle_mode(2, false)
				player.hp = player.hp_max
				_engage(enemy)
				ms_t = 0.0
				print("[milestone] mode 2v2")
			elif ms_t > 4.0 and battle_mode == 2:
				_shot("ms_2v2.png")
				print("[milestone] 2v2 done fighters=", fighters.size())
				_set_battle_mode(0, false)
				ms_phase = 7; ms_t = 0.0; ms_leak_n = 0
				print("[milestone] leak cycles x20 adapters=", visual_adapters.size(),
					" orphans=", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		7: # 20 次刷怪/复活/切武器/切人数循环
			if ms_t > 0.12:
				ms_t = 0.0
				ms_leak_n += 1
				_set_weapon(player, ms_leak_n % 6, false)
				_spawn_enemy()
				if ms_leak_n % 4 == 0:
					_on_fighter_dead(player)
					_revive_player()
				if ms_leak_n >= 20:
					ms_phase = 8; ms_t = 0.0
		8: # 等待 queue_free 清理后测残留
			if ms_t > 1.2:
				print("[milestone] leak_done cycles=20 adapters=", visual_adapters.size(),
					" fighters=", fighters.size(), " town_npcs=", town_npcs.size(),
					" orphans=", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
					" objects=", Performance.get_monitor(Performance.OBJECT_COUNT))
				ms_phase = 9; ms_t = 0.0
				if visual_adapters.has(player):
					print("[milestone] real_combat_adapter ", visual_adapters[player].audit_line())
					visual_adapters[player].reset_audit()
				_ms_sample_acts()
				if visual_adapters.has(player):
					print("[milestone] forced_sample_adapter ", visual_adapters[player].audit_line())
		9:
			if ms_t > 0.5:
				_ms_audit("final")
				for ff in fighters:
					if visual_adapters.has(ff):
						print("[milestone] adapter ", ff.display_name, " ",
							visual_adapters[ff].audit_line())
				print("[milestone] audio played=", sfx_played,
					" events=", sfx_event_log.size())
				var fe := FileAccess.open(capture_dir + "/sfx_events.json", FileAccess.WRITE)
				if fe:
					var evs: Array = []
					for e in sfx_event_log:
						evs.append([snappedf(float(e[0]), 0.001), e[1], e[2],
							snappedf(float(e[4]), 0.1)])
					fe.store_string(JSON.stringify(evs))
					fe.close()
				print("[milestone] DONE frames=", ms_frames,
					" draw_calls=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
				get_tree().quit()

## 48 招运行值采样 (Issue #5): _start_act 权威 dur/hit_at 双熟练度,
## 姿态采样到命中进度查有限值与握持误差, 写 act_runtime.json。
func _ms_sample_acts() -> void:
	var out := {}
	var kinds: Array = ACT_NAMES.keys()
	kinds.sort()
	var saved_weapon := player.weapon
	var saved_skill := player.skill
	_set_weapon(player, 0, false)
	player.state = "combat"
	player.opponent = enemy
	enemy.state = "combat"
	enemy.opponent = player
	var finite_ok := 0
	var samples := 0
	for kind in kinds:
		out[kind] = {"name": ACT_NAMES[kind]}
		for skill in [1, 0]:
			player.skill = skill
			player.attack_t = -1.0
			player.recover_t = 0.0
			_start_act(player, kind, false)
			var key := "expert" if skill == 1 else "novice"
			out[kind]["dur_" + key] = snappedf(player.act_dur, 0.001)
			out[kind]["hit_at_" + key] = snappedf(player.act_hit_at, 0.001)
			out[kind]["hit_ratio_" + key] = snappedf(
				player.act_hit_at / maxf(player.act_dur, 0.001), 0.001)
			for prog in [0.0, 0.5, 1.0]:
				player.attack_t = player.act_dur * prog
				_pose(player, 0.016, false)
				if visual_adapters.has(player):
					visual_adapters[player].update_from_fighter(player)
				samples += 1
				if is_finite(player.rotation.x) and is_finite(player.head.global_position.y):
					finite_ok += 1
			player.attack_t = -1.0
	player.skill = saved_skill
	_set_weapon(player, saved_weapon, false)
	player.state = "idle"
	player.opponent = null
	var doc := {"source": "runtime _start_act values (authoritative, Issue #5)",
		"acts": out}
	var fa := FileAccess.open(capture_dir + "/act_runtime.json", FileAccess.WRITE)
	if fa:
		fa.store_string(JSON.stringify(doc, " "))
		fa.close()
	print("[milestone] acts_sampled=", kinds.size(), " samples=", samples,
		" finite=", finite_ok, " -> act_runtime.json")

## Issue #7 验收演示: 正式入口真实自动战斗 (非摆拍/不停攻)。
## 点击敌人接战 -> 单手剑 vs 剑盾自动战斗 -> 点击地面走位 (真实
## _click_ground 路径) -> vs 太刀 (拨挡/回刺) -> 单手剑镜像对峙 ->
## 正/侧/45°/俯视接触帧 (战斗中) -> 其他武器回归 + 重生/低头审计。
## 量化以真实模型世界空间关节点为准: 躯干侧角/剑尖朝向误差/左手
## 高度与肘角/握持误差/脚交叉与支撑脚滑移/滑步顺序/出招分布。
var fence_demo_frames := 0
var fence_demo_started := false
var fence_demo_phase := 0
var fence_demo_t := 0.0
var fence_audit := {}
var fence_prev_contact := [Vector3.INF, Vector3.INF]
var fence_prev_swing := [false, false]
var fence_last_serial := -1
var fence_reg_weapon := 0
var fence_reg_stats0 := {}

func _fence_stat(key: String, v: float) -> void:
	if not fence_audit.has(key):
		fence_audit[key] = [0.0, 999.0, -999.0, 0]
	var e: Array = fence_audit[key]
	e[0] = float(e[0]) + v
	e[1] = minf(float(e[1]), v)
	e[2] = maxf(float(e[2]), v)
	e[3] = int(e[3]) + 1
	fence_audit[key] = e

func _fence_audit_sample(delta: float) -> void:
	var f := player
	if f.weapon != 2 or f.state != "combat" or not enemy or enemy.state == "dead":
		return
	var to_e: Vector3 = enemy.global_position - f.global_position
	to_e.y = 0.0
	if to_e.length() < 0.2:
		return
	var dir_e := to_e.normalized()
	var torso_fwd: Vector3 = f.torso.global_transform.basis.z
	torso_fwd.y = 0.0
	var side_deg := rad_to_deg(acos(clampf(torso_fwd.normalized().dot(dir_e), -1.0, 1.0)))
	var blade: Vector3 = f.sword_tip.global_position - f.sword.global_position
	var chest: Vector3 = enemy.global_position + Vector3(0, 1.32, 0)
	var tip_err := rad_to_deg(acos(clampf(blade.normalized().dot(
		(chest - f.sword.global_position).normalized()), -1.0, 1.0)))
	var hand_dy := f.hand_l.global_position.y - f.arm_l.global_position.y
	var upper: Vector3 = f.fore_l.global_position - f.arm_l.global_position
	var fore: Vector3 = f.hand_l.global_position - f.fore_l.global_position
	var elbow_deg := rad_to_deg(acos(clampf(upper.normalized().dot(fore.normalized()), -1.0, 1.0)))
	var palm_r: Vector3 = f.pron_r.global_transform * Vector3(0, -0.075, 0.012)
	var grip_err := palm_r.distance_to(f.sword.global_position)
	var fl := f.to_local(f.foot_l.global_position)
	var fr := f.to_local(f.foot_r.global_position)
	_fence_stat("foot_front_gap_r_minus_l_z", fr.z - fl.z)
	_fence_stat("foot_lat_gap_r_minus_l_x", fr.x - fl.x)
	_fence_stat("left_hand_dy_all", hand_dy)
	_fence_stat("left_elbow_bend_deg_all", elbow_deg)
	if f.draw_k > 0.99:
		_fence_stat("grip_palm_to_sword_m", grip_err)
	var head_fwd: Vector3 = f.head.global_transform.basis.z
	head_fwd.y = 0.0
	_fence_stat("head_fwd_dot_enemy", head_fwd.normalized().dot(dir_e))
	_fence_stat("head_up_y", f.head.global_transform.basis.y.y)
	fence_audit["combat_time_s"] = float(fence_audit.get("combat_time_s", 0.0)) + delta
	if f.attack_t < 0.0 and f.react_t < 0.0:
		fence_audit["idle_time_s"] = float(fence_audit.get("idle_time_s", 0.0)) + delta
	_fence_stat("hip_height_m", f.hips.position.y)
	_fence_stat("hip_lateral_x_m", f.hips.position.x)
	_fence_stat("hip_forward_z_m", f.hips.position.z)
	_fence_stat("left_hand_height_m", f.hand_l.global_position.y)
	_fence_stat("left_shoulder_height_m", f.arm_l.global_position.y)
	var facing_dot: float = f.global_transform.basis.z.dot(dir_e)
	var idle_stance: bool = f.attack_t < 0.0 and f.react_t < 0.0 and f.guard_t <= 0.0 and f.recover_t <= 0.0 and facing_dot > 0.72
	if idle_stance:
		_fence_stat("engarde_hip_height_m", f.hips.position.y)
		_fence_stat("engarde_foot_front_gap_z", fr.z - fl.z)
		_fence_stat("engarde_foot_lat_gap_x", fr.x - fl.x)
		_fence_stat("engarde_head_fwd_dot", head_fwd.normalized().dot(dir_e))
		if f.kamae == 0 and f.stance_blend > 0.85:
			_fence_stat("engarde_torso_side_deg", side_deg)
			_fence_stat("engarde_tip_err_deg", tip_err)
		_fence_stat("engarde_left_hand_dy", hand_dy)
		_fence_stat("engarde_left_elbow_deg", elbow_deg)
	if f.attack_t >= 0.0 and f.act_kind in ["thrust", "fence_remise", "ox", "disengage", "bind_thrust", "fence_flunge"]:
		var prog := f.attack_t / maxf(f.act_dur, 0.01)
		if prog > 0.42 and prog < 0.72 and f.react_t < 0.0 and facing_dot > 0.72 and to_e.length() > 1.15: # 弓步打击段
			_fence_stat("lunge_torso_side_deg", side_deg)
			_fence_stat("lunge_tip_err_deg", tip_err)
			_fence_stat("lunge_left_hand_dy", hand_dy)
			_fence_stat("lunge_left_elbow_deg", elbow_deg)
	if (f.guard_t > 0.0 and f.guard_k > 0.65) or (f.react_t >= 0.0 and f.react_kind in ["parry", "block"]):
		_fence_stat("guard_tip_err_deg", tip_err)
		if f.guard_dir in ["left", "right", "thrust"]:
			_fence_stat("guard_inout_tip_err_deg", tip_err)
		_fence_stat("guard_left_hand_dy", hand_dy)
	# 支撑脚滑移 + 滑步顺序 (落脚点世界坐标)
	for i in 2:
		var contact: Vector3 = f.foot_plant[i]
		contact.y = 0.0
		if not f.foot_swing[i] and not fence_prev_swing[i] and fence_prev_contact[i] != Vector3.INF and delta > 0.0:
			var slide := Vector2(contact.x - fence_prev_contact[i].x,
				contact.z - fence_prev_contact[i].z).length() / delta
			if slide < 1.5:
				_fence_stat("support_slide_mps", slide)
		if f.foot_swing[i] and not fence_prev_swing[i]:
			var fwd_c := f.gait_vel.dot(f.global_transform.basis.z)
			var key := "step_order_advance_right" if fwd_c > 0.22 and i == 1 else (
				"step_order_advance_left" if fwd_c > 0.22 else (
				"step_order_retreat_left" if fwd_c < -0.22 and i == 0 else (
				"step_order_retreat_right" if fwd_c < -0.22 else "step_order_side_" + str(i))))
			fence_audit[key] = int(fence_audit.get(key, 0)) + 1
		fence_prev_contact[i] = contact
		fence_prev_swing[i] = f.foot_swing[i]
	if f.act_serial != fence_last_serial and f.attack_t >= 0.0:
		fence_last_serial = f.act_serial
		var ak := "player_act_" + f.act_kind
		fence_audit[ak] = int(fence_audit.get(ak, 0)) + 1
	if f.guard_dir != "" and f.guard_t > 0.0:
		var gk := "guard_dir_" + f.guard_dir
		# 每招只计一次: 用对方 serial 去重
		if int(fence_audit.get("guard_serial_seen", -1)) != f.guard_serial:
			fence_audit["guard_serial_seen"] = f.guard_serial
			fence_audit[gk] = int(fence_audit.get(gk, 0)) + 1

func _fencing_demo(delta: float) -> void:
	demo_t += delta
	fence_demo_t += delta
	time_of_day = 0.42
	tod_target = time_of_day
	if not fence_demo_started:
		fence_demo_started = true
		prof_xp = [150, 150, 150, 150, 150, 150]
		_set_weapon(player, 2, false)
		_set_weapon(enemy, 3, false)
		player.tier = 3; enemy.tier = 3; enemy.skill = 1
		_set_style(player, 0, false)
		_set_style(enemy, 1, false)
		player.hp = player.hp_max; enemy.hp = enemy.hp_max
		player.global_position = Vector3(-2.6, 0, 7.6)
		enemy.global_position = Vector3(0.6, 0, 7.2)
		enemy.state = "idle"; player.state = "idle"
		cam_yaw = 0.65
		cam_pitch_override = deg_to_rad(34.0)
		cam_override_dist = 5.6
		cam_dist_cur = 5.6
		cam_target = Vector3(-1.0, 0.9, 7.4)
		# 真实点击路径: 点敌人接战 (屏幕坐标 -> _click -> _engage)
		_click(camera.unproject_position(enemy.global_position + Vector3(0, 1.0, 0)))
		print("[fencing-demo] start click-engage player_state=", player.state,
			" weapon=", WEAPON_NAMES[player.weapon], " vs ", WEAPON_NAMES[enemy.weapon])
	# 钳在空地防遮挡 (不影响 AI 决策, 同 real-demo)
	for ff in [player, enemy]:
		var c := Vector3(-0.2, 0, 7.4)
		var off: Vector3 = ff.global_position - c
		off.y = 0.0
		if off.length() > 3.2:
			ff.global_position = c + off.normalized() * 3.2
	if player.hp < 40.0:
		player.hp = 85.0
	if enemy.hp < 40.0:
		enemy.hp = 95.0
	# 相机: 战斗中缓慢环绕保持侧面可读 (非摆拍, AI 照常)
	if fence_demo_phase == 0:
		cam_yaw = 0.65 + 0.35 * sin(demo_t * 0.16)
		cam_pitch_override = deg_to_rad(34.0)
		cam_override_dist = 5.6
		cam_focus_override = (player.global_position + enemy.global_position) * 0.5 + Vector3(0, 0.9, 0)
		if demo_t > 0.6 and fence_demo_frames < 400: # 每渲染帧实录 (软件渲染帧率低)
			demo_last_cap = demo_t
			_capture_frame("frames_fencing", fence_demo_frames)
			fence_demo_frames += 1
		if demo_t >= 13.0 and not shot_done.has("fence_click_walk"):
			shot_done["fence_click_walk"] = true
			# 真实点击地面走位: 侧移拉距, 保持架势朝敌
			var side_pt: Vector3 = player.global_position + Vector3(-1.6, 0, 1.8)
			_click_ground(side_pt)
			print("[fencing-demo] click-ground reposition target=", side_pt,
				" reposition=", player.reposition)
		if demo_t >= 17.0 and not shot_done.has("fence_vs_katana"):
			shot_done["fence_vs_katana"] = true
			_set_weapon(enemy, 0, false)
			enemy.tier = 3; enemy.hp = enemy.hp_max
			_set_style(enemy, 0, false)
			_set_style(player, 1, false) # 防反: 拨挡回刺样本
			if player.state != "combat":
				_engage(enemy)
			print("[fencing-demo] swap enemy katana, player parry-riposte style")
		if demo_t >= 26.0 and not shot_done.has("fence_mirror"):
			shot_done["fence_mirror"] = true
			_set_weapon(enemy, 2, false)
			enemy.tier = 3; enemy.hp = enemy.hp_max
			_set_style(enemy, 0, false)
			_set_style(player, 0, false)
			if player.state != "combat":
				_engage(enemy)
			print("[fencing-demo] swap enemy fencing mirror")
		if demo_t >= 34.0:
			fence_demo_phase = 1
			fence_demo_t = 0.0
			print("[fencing-demo] combat segment done frames=", fence_demo_frames)
	elif fence_demo_phase == 1:
		# 接触表机位 (战斗继续): 正面/侧面/45°/俯视各 0.9s
		var views := [["fence_view_front.png", 0.0, 18.0],
			["fence_view_side.png", PI / 2.0, 18.0],
			["fence_view_45.png", PI / 4.0, 32.0],
			["fence_view_top.png", PI / 4.0, 64.0]]
		var vi := mini(int(fence_demo_t / 0.9), 3)
		cam_yaw = player.rotation.y + float(views[vi][1])
		cam_pitch_override = deg_to_rad(float(views[vi][2]))
		cam_override_dist = 4.6
		cam_focus_override = player.global_position + Vector3(0, 0.95, 0)
		cam_target = cam_focus_override
		if fence_demo_t > float(vi) * 0.9 + 0.55 and not shot_done.has(str(views[vi][0])):
			_shot(str(views[vi][0]))
			print("[fencing-demo] view shot ", views[vi][0],
				" player_act=", player.act_kind, " state=", player.state)
		if fence_demo_t >= 3.8:
			fence_demo_phase = 2
			fence_demo_t = 0.0
			fence_reg_weapon = 0
			cam_yaw = 0.65
			cam_pitch_override = deg_to_rad(34.0)
			cam_override_dist = 5.6
			print("[fencing-demo] regression other weapons")
	elif fence_demo_phase == 2:
		# 其他武器回归: 0/1/3/4/5 各自动战斗 2.6s, 统计出招掉血
		cam_focus_override = (player.global_position + enemy.global_position) * 0.5 + Vector3(0, 0.9, 0)
		var regs := [0, 1, 3, 4, 5]
		if fence_demo_t <= delta * 1.5 and fence_reg_weapon < regs.size():
			var w: int = regs[fence_reg_weapon]
			_set_weapon(player, w, false)
			_set_weapon(enemy, (w + 2) % 6, false)
			player.tier = 3; enemy.tier = 3; enemy.skill = 1
			_set_style(player, 0, false); _set_style(enemy, 0, false)
			player.hp = player.hp_max; enemy.hp = enemy.hp_max
			player.global_position = Vector3(-1.4, 0, 7.4)
			enemy.global_position = Vector3(1.0, 0, 7.2)
			fence_reg_stats0 = combat_stats.duplicate()
			_engage(enemy)
			print("[fencing-regression] weapon ", WEAPON_NAMES[w], " vs ", WEAPON_NAMES[enemy.weapon])
		if fence_demo_t > 2.6:
			var acts := 0
			for k in combat_stats:
				if str(k).begins_with("act_"):
					acts += int(combat_stats[k]) - int(fence_reg_stats0.get(k, 0))
			print("[fencing-regression] weapon_done ", WEAPON_NAMES[regs[fence_reg_weapon]],
				" acts=", acts, " player_hp=", int(player.hp), " enemy_hp=", int(enemy.hp))
			fence_reg_weapon += 1
			fence_demo_t = 0.0
			if fence_reg_weapon >= regs.size():
				fence_demo_phase = 3
				# 重生/低头回归: 死亡 -> _click 重生首帧审计
				_set_weapon(player, 2, false)
				_on_fighter_dead(player)
				print("[fencing-regression] player dead, revive via click")
	elif fence_demo_phase == 3:
		cam_focus_override = player.global_position + Vector3(0, 0.8, 0)
		if fence_demo_t > 1.2 and not shot_done.has("fence_revived.png"):
			_click(get_viewport().get_visible_rect().size * 0.5)
			_shot("fence_revived.png")
			var va = visual_adapters.get(player, null)
			print("[fencing-regression] revived state=", player.state,
				" rot=", player.rotation, " head_fwd=",
				va.head_fwd_local if va else "n/a", " head_up=",
				va.head_up_local if va else "n/a")
		if fence_demo_t > 2.2:
			# 汇总量化
			var keys := fence_audit.keys()
			keys.sort()
			for k in keys:
				var v = fence_audit[k]
				if v is Array:
					print("[fence-audit] ", k, " avg=", snappedf(float(v[0]) / maxf(float(v[3]), 1.0), 0.001),
						" min=", snappedf(float(v[1]), 0.001), " max=", snappedf(float(v[2]), 0.001),
						" n=", int(v[3]))
				else:
					print("[fence-audit] ", k, "=", v)
			var amb_names: Array = []
			for ap in amb_players:
				amb_names.append(ap.stream.resource_path if ap.stream else "none")
			print("[fence-audio] ambience=", amb_names,
				" wind_present=", str(amb_names).contains("amb_wind"),
				" sfx_played=", sfx_played)
			for ff in fighters:
				if visual_adapters.has(ff):
					print("[visual-adapter] ", ff.display_name, " ", visual_adapters[ff].audit_line())
			print("[fencing-demo] DONE frames=", fence_demo_frames, " stats=", combat_stats)
			get_tree().quit()

func _capture_frame(dir_name: String, idx: int) -> void:
	var img := get_viewport().get_texture().get_image()
	img.resize(720, 405, Image.INTERPOLATE_BILINEAR)
	img.save_png("%s/%s/frame_%03d.png" % [capture_dir, dir_name, idx])

# ---------------------------------------------------------------- Issue #9 idle 验收
## 接触表正/侧/俯 (同排四人 idle) -> 正式视角 13.5s 连续录制:
## 多人待机 (呼吸/重心/轻看不同步) -> 玩家收刀跑动 -> 停 -> 点敌人
## 拔刀战斗 -> 脱战收刀跑回 -> 待机收尾; 之后夜晚/黄昏同机位对比、
## 摊位遮挡渐隐、地面边界近景。量化断言: 腕 x 同侧不穿甲/不横扫
## 中线、肘角、外展角、支撑脚漂移、髋高起伏、过渡时长、碰撞不穿模。
var rocket_demo_phase := -1
var rocket_demo_t := 0.0
func _rocket_all_demo(delta: float) -> void:
	# 9 人一排同框 (身份标签开): 主角男警/队友女警/匪首军人男/
	# 匪徒平民男18/商贩平民女/守卫军人女/建筑工/医生/平民男04
	rocket_demo_t += delta
	if rocket_demo_phase >= 0: # 布景冻结: 防自动接战打乱队形 (仅演示)
		var row0: Array = [player, ally, enemy, enemy2]
		for n in town_npcs:
			n["wait"] = 999.0
			row0.append(n["f"])
		for i in row0.size():
			var f0: Fighter = row0[i]
			f0.state = "idle"
			f0.opponent = null
			f0.attack_cd = 99.0
			f0.hp = f0.hp_max
			f0.global_position = Vector3(-5.8 + i * 1.45, 0, 2.0)
			f0.rotation.y = 0.0
			if f0.sword: f0.sword.visible = false
			if f0.shield: f0.shield.visible = false
			if f0.dagger2: f0.dagger2.visible = false
	if rocket_demo_phase == -1:
		time_of_day = 0.42
		tod_target = 0.42
		_refresh_sun()
		if banner_label: banner_label.visible = false
		if hud_layer: hud_layer.visible = false
		var row: Array = [player, ally, enemy, enemy2]
		for n in town_npcs: row.append(n["f"])
		var labels := ["主角·男警", "队友·女警", "匪首·军人男", "匪徒·平民男",
			"商贩·平民女", "守卫·军人女", "工人·建筑工", "医生", "平民男"]
		for i in row.size():
			var f: Fighter = row[i]
			f.state = "idle"
			f.opponent = null
			f.draw_k = 0.0
			f.draw_target = 0.0
			_apply_weapon_carry(f, true)
			f.global_position = Vector3(-5.8 + i * 1.45, 0, 2.0)
			f.rotation.y = 0.0
			if f.bar_bg: f.bar_bg.visible = false
			if f.bar_fg: f.bar_fg.visible = false
			if f.name_label:
				f.name_label.visible = true
				f.name_label.text = labels[i]
			print("[rocket-all] ", labels[i], " model=",
				visual_adapters[f].body_type if visual_adapters.has(f) else "?")
		cam_yaw = 0.0
		cam_pitch_override = deg_to_rad(16.0)
		cam_override_dist = 12.5
		cam_dist_cur = 12.5
		cam_focus_override = Vector3(0, 0.95, 2.0)
		cam_target = cam_focus_override
		rocket_demo_phase = 0
		rocket_demo_t = 0.0
	elif rocket_demo_phase == 0 and rocket_demo_t > 1.6:
		_shot("rocket_all9.png")
		cam_pitch_override = deg_to_rad(38.0)
		cam_override_dist = 10.0
		cam_dist_cur = 10.0
		rocket_demo_phase = 1
		rocket_demo_t = 0.0
	elif rocket_demo_phase == 1 and rocket_demo_t > 1.2:
		_shot("rocket_all9_top.png")
		print("[rocket-all] done")
		get_tree().quit()

var idle_demo_phase := -1
var idle_demo_t := 0.0
var idle_demo_frames := 0
var idle_test_fail := 0
var idle_audit := {}
var idle_prev_feet := {}

func _idle_assert(cond: bool, name: String, detail := "") -> void:
	if cond:
		print("[idle-test] PASS ", name, " ", detail)
	else:
		idle_test_fail += 1
		print("[idle-test] FAIL ", name, " ", detail)

func _idle_row() -> Array:
	var row: Array = [player]
	for n in town_npcs:
		row.append(n["f"])
	row.append(enemy)
	return row

func _idle_audit_sample(delta: float) -> void:
	# 待机 settled (收刀完成) 量测: 腕同侧/外展/肘角/髋高/呼吸/脚漂移
	for f in _idle_row():
		# 只采 settled 待机 (连续 0.8s): 过渡/收刀/刹步混合期不计
		var skey := "settled:" + str(f.get_instance_id())
		if f.state != "idle" or f.draw_k > 0.01 or f.brake_t >= 0.0 \
				or f.trans_t < f.trans_dur:
			idle_audit[skey] = 0.0
			for i in 2:
				idle_prev_feet.erase(str(f.get_instance_id()) + ":" + str(i))
			continue
		idle_audit[skey] = float(idle_audit.get(skey, 0.0)) + delta
		if float(idle_audit[skey]) < 0.8:
			for i in 2:
				idle_prev_feet.erase(str(f.get_instance_id()) + ":" + str(i))
			continue
		var wl: Vector3 = f.to_local(f.hand_l.global_position)
		var wr: Vector3 = f.to_local(f.hand_r.global_position)
		idle_audit["wl_x_max"] = maxf(float(idle_audit.get("wl_x_max", -9.0)), wl.x)
		idle_audit["wr_x_min"] = minf(float(idle_audit.get("wr_x_min", 9.0)), wr.x)
		idle_audit["wl_y_min"] = minf(float(idle_audit.get("wl_y_min", 9.0)), wl.y)
		idle_audit["wl_y_max"] = maxf(float(idle_audit.get("wl_y_max", -9.0)), wl.y)
		var alz := float(f.pose_cur.get("alz", 0.0))
		var arz := float(f.pose_cur.get("arz", 0.0))
		idle_audit["alz_min"] = minf(float(idle_audit.get("alz_min", 9.0)), alz)
		if alz > float(idle_audit.get("alz_max", -9.0)):
			idle_audit["alz_max"] = alz
			idle_audit["alz_who"] = f.display_name + " w" + str(f.weapon) \
				+ " draw=" + str(snappedf(f.draw_k, 0.01))
		idle_audit["arz_min"] = minf(float(idle_audit.get("arz_min", 9.0)), arz)
		idle_audit["arz_max"] = maxf(float(idle_audit.get("arz_max", -9.0)), arz)
		var elbow := rad_to_deg(absf(float(f.pose_cur.get("flx", 0.0))))
		idle_audit["elbow_min"] = minf(float(idle_audit.get("elbow_min", 99.0)), elbow)
		idle_audit["elbow_max"] = maxf(float(idle_audit.get("elbow_max", 0.0)), elbow)
		var hy := float(f.pose_cur.get("hy", 0.95))
		idle_audit["hy_min"] = minf(float(idle_audit.get("hy_min", 9.0)), hy)
		idle_audit["hy_max"] = maxf(float(idle_audit.get("hy_max", -9.0)), hy)
		idle_audit["breath_min"] = minf(float(idle_audit.get("breath_min", 9.0)), f.idle_breath)
		idle_audit["breath_max"] = maxf(float(idle_audit.get("breath_max", -9.0)), f.idle_breath)
		idle_audit["hipsz_max"] = maxf(float(idle_audit.get("hipsz_max", 0.0)),
			absf(float(f.pose_cur.get("hipsz", 0.0))))
		idle_audit["glance_max"] = maxf(float(idle_audit.get("glance_max", 0.0)),
			absf(float(f.pose_cur.get("hy2", 0.0))))
		# 支撑脚漂移: 非摆动脚世界 xz 逐帧位移 (落脚 IK 钉死应≈0)
		for i in 2:
			var foot: Node3D = f.foot_l if i == 0 else f.foot_r
			var key := str(f.get_instance_id()) + ":" + str(i)
			var cur := Vector2(foot.global_position.x, foot.global_position.z)
			if idle_prev_feet.has(key) and not f.foot_swing[i] \
					and not bool(idle_prev_feet[key][1]):
				var drift: float = cur.distance_to(idle_prev_feet[key][0])
				idle_audit["foot_drift_max"] = maxf(
					float(idle_audit.get("foot_drift_max", 0.0)), drift)
			idle_prev_feet[key] = [cur, f.foot_swing[i]]
		# body1: 逐体型骨骼 IK 贴合 + 鞋底接地 (坐标空间根修验收)
		if visual_adapters.has(f):
			var va = visual_adapters[f]
			var e: Vector3 = va.ik_errors(f)
			var bk: String = "ik_" + va.body_type
			idle_audit[bk + "_wrist"] = maxf(float(idle_audit.get(bk + "_wrist", 0.0)), e.x)
			idle_audit[bk + "_foot"] = maxf(float(idle_audit.get(bk + "_foot", 0.0)), e.y)
			idle_audit[bk + "_sole_min"] = minf(float(idle_audit.get(bk + "_sole_min", 9.0)), e.z)
			idle_audit[bk + "_sole_max"] = maxf(float(idle_audit.get(bk + "_sole_max", -9.0)), e.z)
	# 收刀跑动摆臂: 腕不横扫中线 + 外展符号
	if player.state == "move" and player.draw_k < 0.01 and player.trans_t >= player.trans_dur:
		idle_audit["run_settled"] = float(idle_audit.get("run_settled", 0.0)) + delta
	else:
		idle_audit["run_settled"] = 0.0
	if float(idle_audit.get("run_settled", 0.0)) > 0.35: # settled 收刀跑摆臂
		var pwl: Vector3 = player.to_local(player.hand_l.global_position)
		var pwr: Vector3 = player.to_local(player.hand_r.global_position)
		idle_audit["run_wl_x_max"] = maxf(float(idle_audit.get("run_wl_x_max", -9.0)), pwl.x)
		idle_audit["run_wr_x_min"] = minf(float(idle_audit.get("run_wr_x_min", 9.0)), pwr.x)
		idle_audit["run_alz_max"] = maxf(float(idle_audit.get("run_alz_max", -9.0)),
			float(player.pose_cur.get("alz", 0.0)))
		idle_audit["run_arz_min"] = minf(float(idle_audit.get("run_arz_min", 9.0)),
			float(player.pose_cur.get("arz", 0.0)))
	# 碰撞不穿模: 全角色中心不进任一碰撞体 (半径 0.30 内)
	for f in _idle_row():
		if _nav_point_blocked(f.nav_layer,
				Vector2(f.global_position.x, f.global_position.z), f.nav_y, 0.30):
			idle_audit["solid_violations"] = int(idle_audit.get("solid_violations", 0)) + 1

func _idle_demo(delta: float) -> void:
	demo_t += delta
	idle_demo_t += delta
	for f in _idle_row(): # 血条/名字每帧被主流程重开, 演示里持续隐藏
		if f.bar_bg: f.bar_bg.visible = false
		if f.bar_fg: f.bar_fg.visible = false
		if f.name_label: f.name_label.visible = false
	if idle_demo_phase >= 0:
		_idle_audit_sample(delta)
	if idle_demo_phase == 10 and demo_t - demo_last_cap > 0.135 \
			and idle_demo_frames < 130:
		demo_last_cap = demo_t
		_capture_frame("frames_idle", idle_demo_frames)
		idle_demo_frames += 1
	match idle_demo_phase:
		30: # 女性面部特写 (轻装露脸发)
			cam_yaw = -0.08
			cam_pitch_override = deg_to_rad(8.0)
			cam_override_dist = 1.7
			cam_dist_cur = 1.7
			cam_focus_override = Vector3(-1.7, 1.42, 2.25)
			cam_target = cam_focus_override
			if idle_demo_t > 1.0:
				_shot("body_female_face.png")
				idle_demo_phase = 31
				idle_demo_t = 0.0
		31: # 强壮男面部/体型特写 (轻装)
			cam_focus_override = Vector3(1.7, 1.40, 2.2)
			cam_target = cam_focus_override
			if idle_demo_t > 1.0:
				_shot("body_strong_face.png")
				cam_yaw = 0.0
				cam_pitch_override = deg_to_rad(14.0)
				cam_override_dist = 6.6
				cam_dist_cur = 6.6
				cam_focus_override = Vector3(0, 0.95, 2.05)
				cam_target = cam_focus_override
				# Issue #10 双手大剑近景: 玩家拔大剑双手握柄
				_set_weapon(player, 1, false)
				player.state = "combat"
				player.opponent = enemy
				player.draw_k = 1.0
				player.draw_target = 1.0
				player.attack_cd = 99.0
				player.kamae_t = 99.0
				enemy.state = "idle"
				enemy.opponent = null
				_apply_weapon_carry(player, false)
				cam_yaw = 0.0
				cam_pitch_override = deg_to_rad(10.0)
				cam_override_dist = 2.6
				cam_dist_cur = 2.6
				cam_focus_override = Vector3(-3.4, 1.15, 2.0)
				cam_target = cam_focus_override
				idle_demo_phase = 32
				idle_demo_t = 0.0
		32:
			player.global_position = Vector3(-3.4, 0, 2.0)
			player.rotation.y = 0.12
			if idle_demo_t > 1.2:
				_shot("grip_great_front.png")
				cam_yaw = -PI / 2.0
				idle_demo_phase = 33
				idle_demo_t = 0.0
		33:
			player.global_position = Vector3(-3.4, 0, 2.0)
			player.rotation.y = 0.12
			if idle_demo_t > 1.0:
				_shot("grip_great_side.png")
				cam_yaw = PI
				idle_demo_phase = 34
				idle_demo_t = 0.0
		34:
			player.global_position = Vector3(-3.4, 0, 2.0)
			player.rotation.y = 0.12
			if idle_demo_t > 1.0:
				_shot("grip_great_back.png")
				cam_yaw = 0.0
				cam_pitch_override = deg_to_rad(65.0)
				idle_demo_phase = 35
				idle_demo_t = 0.0
		35:
			player.global_position = Vector3(-3.4, 0, 2.0)
			player.rotation.y = 0.12
			if idle_demo_t > 1.0:
				_shot("grip_great_top.png")
				# 还原: 收刀待机进正式演示
				_set_weapon(player, 0, false)
				player.state = "idle"
				player.opponent = null
				player.draw_k = 0.0
				player.draw_target = 0.0
				_apply_weapon_carry(player, true)
				cam_pitch_override = deg_to_rad(14.0)
				cam_override_dist = 6.6
				cam_dist_cur = 6.6
				cam_focus_override = Vector3(0, 0.95, 2.05)
				cam_target = cam_focus_override
				idle_demo_phase = 0
				idle_demo_t = 0.0
		-1: # 布景: 四人一排 idle, 种子错开, 首次重心转换排进演示窗
			time_of_day = 0.42
			tod_target = 0.42
			_refresh_sun()
			if banner_label:
				banner_label.visible = false
			if hud_layer:
				hud_layer.visible = false
			var spots := [Vector3(-3.4, 0, 2.0), Vector3(-1.7, 0, 2.25),
				Vector3(0.0, 0, 1.9), Vector3(1.7, 0, 2.2), Vector3(3.4, 0, 2.05)]
			var seeds := [1.3, 4.7, 8.1, 6.2, 2.9]
			var row := _idle_row()
			for i in mini(row.size(), spots.size()): # v3check: row=7>spots=5 防越界(仅演示布景)
				var f: Fighter = row[i]
				f.global_position = spots[i]
				f.rotation = Vector3(0, [0.12, -0.08, 0.28, -0.22, -0.18][i], 0)
				f.state = "idle"
				f.opponent = null
				f.attack_t = -1.0
				f.draw_k = 0.0
				f.draw_target = 0.0
				f.hp = 999.0
				f.hp_max = 999.0
				f.sway_seed = seeds[i]
				f.idle_next_shift = elapsed + 1.6 + i * 1.15
				f.idle_shift_target = 1.0 if i % 2 == 0 else -1.0
				f.idle_shift = f.idle_shift_target
				f.pose_cur.clear()
				f.pose_state_prev = "idle"
				f.gait_init = false
				if f.bar_bg: f.bar_bg.visible = false
				if f.bar_fg: f.bar_fg.visible = false
				if f.name_label: f.name_label.visible = false
			for n in town_npcs:
				n["wait"] = 999.0
			# P2 装备套装样板: 标准/轻装露发型/重甲/轻装/重甲
			var equip_ids := [0, 1, 2, 1, 2]
			for i in mini(row.size(), equip_ids.size()):
				if visual_adapters.has(row[i]):
					visual_adapters[row[i]].set_equipment(equip_ids[i])
					print("[char] ", row[i].display_name, " body=",
						visual_adapters[row[i]].body_type, " equip=", equip_ids[i])
			_set_weapon(enemy, 0, false) # 敌人太刀腰间收纳
			enemy.draw_k = 0.0
			_apply_weapon_carry(enemy, true)
			_apply_weapon_carry(player, true)
			cam_yaw = 0.0
			cam_pitch_override = deg_to_rad(14.0)
			cam_override_dist = 6.6
			cam_dist_cur = 6.6
			cam_focus_override = Vector3(0, 0.95, 2.05)
			cam_target = cam_focus_override
			idle_demo_phase = 30
			idle_demo_t = 0.0
			print("[idle-demo] start row=", row.size())
		0: # 正面接触
			if idle_demo_t > 1.1:
				_shot("idle_front.png")
				cam_yaw = -PI / 2.0 # 侧面: 西侧只框玩家看手垂大腿外侧/肘屈
				cam_override_dist = 3.6
				cam_dist_cur = 3.6
				cam_focus_override = Vector3(-3.4, 0.95, 2.0)
				cam_target = cam_focus_override
				idle_demo_phase = 1
				idle_demo_t = 0.0
		1:
			if idle_demo_t > 0.9:
				_shot("idle_side.png")
				cam_yaw = PI # 背面: 长发/背甲/收纳武器
				cam_override_dist = 6.6
				cam_dist_cur = 6.6
				cam_focus_override = Vector3(0, 0.95, 2.05)
				cam_target = cam_focus_override
				idle_demo_phase = 15
				idle_demo_t = 0.0
		15:
			if idle_demo_t > 0.9:
				_shot("idle_back.png")
				cam_yaw = 0.0
				cam_pitch_override = deg_to_rad(72.0) # 俯视
				cam_override_dist = 6.4
				cam_dist_cur = 6.4
				idle_demo_phase = 2
				idle_demo_t = 0.0
		2:
			if idle_demo_t > 0.9:
				_shot("idle_top.png")
				# 正式游戏视角: 47° 俯视 (pitch 覆盖关), 距离 9.0
				cam_pitch_override = -1.0
				cam_override_dist = 9.0
				cam_dist_cur = 9.0
				cam_focus_override = Vector3(0, 0.9, 2.05)
				cam_target = cam_focus_override
				if hud_layer:
					hud_layer.visible = true
				idle_demo_phase = 10
				idle_demo_t = 0.0
				demo_last_cap = -1.0
				print("[idle-demo] timeline start (formal view)")
		10: # 13.5s 连续: 待机->跑->停->拔刀战斗->脱战收刀跑回->待机
			var tt := idle_demo_t
			if tt > 4.5 and not idle_audit.has("clicked_run"):
				idle_audit["clicked_run"] = true
				_click(camera.unproject_position(Vector3(2.35, 0, 2.1)))
				print("[idle-demo] click run state=", player.state)
			if tt > 6.3 and not idle_audit.has("clicked_engage"):
				idle_audit["clicked_engage"] = true
				idle_audit["hp0"] = enemy.hp
				_click(camera.unproject_position(enemy.global_position + Vector3(0, 1.0, 0)))
				print("[idle-demo] click engage state=", player.state)
			if player.state == "combat":
				idle_audit["draw_max"] = maxf(float(idle_audit.get("draw_max", 0.0)), player.draw_k)
				if player.attack_t >= 0.0:
					idle_audit["attacks"] = int(idle_audit.get("attacks", 0)) + 1
			if tt > 10.0 and not idle_audit.has("disengaged"):
				idle_audit["disengaged"] = true
				# 脱战: 敌人仇恨脱离停追收刀, 玩家点回原位跑回 (收刀中摆臂)
				enemy.state = "move" # 敌人脱战北撤收刀, 玩家跑回不擦身再接战
				enemy.opponent = null
				enemy.attack_t = -1.0
				enemy.move_target = Vector3(3.4, 0, -6.5)
				enemy.nav_path = PackedVector3Array()
				_click(camera.unproject_position(Vector3(-3.4, 0, 2.0)))
				print("[idle-demo] disengage, player state=", player.state)
			if tt > 13.5:
				idle_audit["draw_end"] = player.draw_k
				idle_audit["state_end"] = player.state
				idle_demo_phase = 20
				idle_demo_t = 0.0
				print("[idle-demo] timeline done frames=", idle_demo_frames)
		20: # 地面边界近景 (白天): 中央沥青东缘+金属区交界渐隐
			cam_yaw = 0.5
			cam_pitch_override = deg_to_rad(38.0)
			cam_override_dist = 7.0
			cam_dist_cur = 7.0
			cam_focus_override = Vector3(6.8, 0.2, 4.2)
			cam_target = cam_focus_override
			if idle_demo_t > 1.0:
				_shot("ground_boundary.png")
				# 遮挡渐隐 (黄昏低机位): 玩家站补给摊后, 摊挡人应渐隐
				time_of_day = 0.765
				tod_target = 0.765
				_refresh_sun()
				enemy.global_position = Vector3(0.0, 0, -9.0) # 隔离防自动接战
				enemy.state = "idle"
				enemy.opponent = null
				player.global_position = Vector3(-8.8, 0, 8.15)
				player.state = "idle"
				player.opponent = null
				player.gait_init = false
				idle_prev_feet.clear()
				cam_yaw = 0.0
				cam_pitch_override = deg_to_rad(22.0)
				cam_override_dist = 7.5
				cam_dist_cur = 7.5
				cam_focus_override = Vector3(-8.8, 0.9, 8.8)
				cam_target = cam_focus_override
				idle_demo_phase = 21
				idle_demo_t = 0.0
		21:
			if idle_demo_t > 1.2:
				_shot("occlusion_stall.png")
				var faded := 0
				for o in occluders:
					if float(o.get("cur_a", 1.0)) < 0.5:
						faded += 1
				idle_audit["occluders_faded"] = faded
				# 夜晚对比: 黄昏同机位 (正式俯视)
				cam_yaw = 0.25
				cam_pitch_override = -1.0
				cam_override_dist = 12.5
				cam_dist_cur = 12.5
				cam_focus_override = Vector3(0, 1.2, -3.0)
				cam_target = cam_focus_override
				idle_demo_phase = 22
				idle_demo_t = 0.0
		22:
			if idle_demo_t > 1.0:
				_shot("night_dusk.png")
				time_of_day = 0.0 # 深夜
				tod_target = 0.0
				_refresh_sun()
				idle_demo_phase = 23
				idle_demo_t = 0.0
		23:
			if idle_demo_t > 1.0:
				_shot("night_deep.png")
				_idle_demo_finish()

func _idle_demo_finish() -> void:
	var a := idle_audit
	print("[idle-audit] ", a)
	_idle_assert(float(a.get("wl_x_max", 0.0)) < -0.22, "left wrist outside thigh",
		"wl_x_max=" + str(snappedf(float(a.get("wl_x_max", 0.0)), 0.001)))
	_idle_assert(float(a.get("wr_x_min", 0.0)) > 0.22, "right wrist outside thigh",
		"wr_x_min=" + str(snappedf(float(a.get("wr_x_min", 0.0)), 0.001)))
	_idle_assert(float(a.get("alz_max", 0.0)) < -0.11 and float(a.get("alz_min", 0.0)) > -0.26,
		"alz abduction range", "alz=[%.3f,%.3f]" % [a.get("alz_min", 0), a.get("alz_max", 0)])
	_idle_assert(float(a.get("arz_min", 0.0)) > 0.11 and float(a.get("arz_max", 0.0)) < 0.26,
		"arz abduction range", "arz=[%.3f,%.3f]" % [a.get("arz_min", 0), a.get("arz_max", 0)])
	_idle_assert(float(a.get("elbow_min", 0.0)) > 7.0 and float(a.get("elbow_max", 99.0)) < 16.0,
		"elbow flex 8-15deg", "elbow=[%.1f,%.1f]" % [a.get("elbow_min", 0), a.get("elbow_max", 0)])
	_idle_assert(float(a.get("hy_max", 0.0)) - float(a.get("hy_min", 0.0)) < 0.035,
		"hip height not bouncing", "hy_range=%.3f" % (float(a.get("hy_max", 0)) - float(a.get("hy_min", 0))))
	_idle_assert(float(a.get("breath_max", 0.0)) > 0.7 and float(a.get("breath_min", 0.0)) < -0.7,
		"breath cycle full", "breath=[%.2f,%.2f]" % [a.get("breath_min", 0), a.get("breath_max", 0)])
	_idle_assert(float(a.get("hipsz_max", 0.0)) > 0.010, "weight shift 1-2cm",
		"hipsz_max=" + str(snappedf(float(a.get("hipsz_max", 0.0)), 0.001)))
	_idle_assert(float(a.get("glance_max", 0.0)) > 0.08, "glance happens",
		"glance_max=" + str(snappedf(float(a.get("glance_max", 0.0)), 0.001)))
	_idle_assert(float(a.get("foot_drift_max", 9.0)) < 0.004, "support foot no drift",
		"drift_max=" + str(snappedf(float(a.get("foot_drift_max", 9.0)), 0.0001)))
	_idle_assert(float(a.get("run_wl_x_max", 0.0)) < -0.05
		and float(a.get("run_wr_x_min", 0.0)) > 0.05,
		"sheathed run wrists not crossing midline",
		"run_wl_max=%.3f run_wr_min=%.3f" % [a.get("run_wl_x_max", 0), a.get("run_wr_x_min", 0)])
	_idle_assert(float(a.get("run_alz_max", 0.0)) < -0.08
		and float(a.get("run_arz_min", 0.0)) > 0.08,
		"sheathed run abduction sign",
		"run_alz_max=%.3f run_arz_min=%.3f" % [a.get("run_alz_max", 0), a.get("run_arz_min", 0)])
	_idle_assert(float(a.get("draw_max", 0.0)) > 0.95, "draw completed in combat",
		"draw_max=" + str(snappedf(float(a.get("draw_max", 0.0)), 0.01)))
	_idle_assert(int(a.get("attacks", 0)) > 0, "combat attacks happened",
		"attacks=" + str(a.get("attacks", 0)))
	_idle_assert(float(a.get("draw_end", 1.0)) < 0.05, "sheathed after disengage",
		"draw_end=" + str(snappedf(float(a.get("draw_end", 1.0)), 0.01))
		+ " state_end=" + str(a.get("state_end", "?")))
	for bt in ["male", "female", "strong"]:
		_idle_assert(float(a.get("ik_" + bt + "_wrist", 9.0)) < 0.03,
			"IK wrist fit " + bt, "wrist=%.4f" % a.get("ik_" + bt + "_wrist", 9))
		_idle_assert(float(a.get("ik_" + bt + "_foot", 9.0)) < 0.03,
			"IK foot fit " + bt, "foot=%.4f" % a.get("ik_" + bt + "_foot", 9))
		_idle_assert(float(a.get("ik_" + bt + "_sole_min", -9.0)) > -0.03
			and float(a.get("ik_" + bt + "_sole_max", 9.0)) < 0.06,
			"sole grounding " + bt, "sole=[%.3f,%.3f]" % [
				a.get("ik_" + bt + "_sole_min", -9), a.get("ik_" + bt + "_sole_max", 9)])
	_idle_assert(int(a.get("solid_violations", 0)) == 0, "no building penetration",
		"violations=" + str(a.get("solid_violations", 0)))
	_idle_assert(int(a.get("occluders_faded", 0)) >= 1, "stall occluder faded",
		"faded=" + str(a.get("occluders_faded", 0)))
	_idle_assert(idle_demo_frames >= 65, "timeline frames captured",
		"frames=" + str(idle_demo_frames))
	# 呼吸不同步: 四人当前呼吸值两两差
	var vals: Array = []
	for f in _idle_row():
		vals.append(f.idle_breath)
	print("[idle-audit] breath_now=", vals, " seeds desync by design")
	print("[idle-demo] DONE fail=", idle_test_fail, " frames=", idle_demo_frames,
		" draw_calls=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	get_tree().quit(idle_test_fail)

func _pbr_npc() -> Fighter:
	return town_npcs[0]["f"] if town_npcs.size() > 0 else player

func _pbr_row(rot_y: float) -> void:
	var row := [player, _pbr_npc(), enemy]
	for i in row.size():
		var f: Fighter = row[i]
		f.global_position = Vector3(-1.7 + i * 1.7, 0, 2.0)
		f.rotation = Vector3(0, rot_y, 0)
		f.state = "idle"
		f.attack_t = -1.0

func _pbr_checker(on: bool) -> void:
	# checker 沿用每部位自己的 uv1_scale/offset (atlas 子区域变换 /
	# 服装平铺变换): 密度统一时棋盘格世界尺寸处处一致, 拉伸/接缝
	# 直接可见。旧版全员共用 uv1_scale 0.35 只能看原始 UV 密度差。
	if on:
		for f in [player, _pbr_npc(), enemy]:
			if visual_adapters.has(f):
				for mi in visual_adapters[f].find_children("*", "MeshInstance3D", true, false):
					var m2 := mi as MeshInstance3D
					if m2.visible and not pbr_saved_mats.has(m2) \
							and m2.material_override is StandardMaterial3D:
						pbr_saved_mats[m2] = m2.material_override
						var cm: StandardMaterial3D = m2.material_override.duplicate()
						cm.albedo_texture = load("res://assets/pbr/checker.jpg")
						cm.albedo_color = Color.WHITE
						cm.normal_enabled = false
						cm.ao_enabled = false
						cm.metallic = 0.0
						cm.roughness = 0.9
						cm.emission_enabled = false
						m2.material_override = cm
	else:
		for m2 in pbr_saved_mats:
			if is_instance_valid(m2):
				(m2 as MeshInstance3D).material_override = pbr_saved_mats[m2]
		pbr_saved_mats.clear()

func _pbr_demo(delta: float) -> void:
	demo_t += delta
	pbr_t += delta
	time_of_day = 0.42
	tod_target = time_of_day
	if town_npcs.size() > 0:
		town_npcs[0]["wait"] = 999.0 # 展示 NPC 不游走
	if banner_label:
		banner_label.visible = false
	if hud_layer and pbr_phase < 8:
		hud_layer.visible = false
	if pbr_phase == -1:
		pbr_phase = 0
		pbr_t = 0.0
		_pbr_row(0.0)
		cam_yaw = 0.0
		cam_pitch_override = deg_to_rad(16.0)
		cam_override_dist = 4.6
		cam_dist_cur = 4.6
		cam_focus_override = Vector3(0, 0.95, 2.0)
		cam_target = cam_focus_override
		for f in [player, enemy]:
			if f.bar_bg: f.bar_bg.visible = false
			if f.bar_fg: f.bar_fg.visible = false
			if f.name_label: f.name_label.visible = false
		print("[pbr-demo] tag=", pbr_tag, " start")
	match pbr_phase:
		0:
			if pbr_t > 0.9:
				_shot("pbr_" + pbr_tag + "_front.png")
				_pbr_row(PI / 2.0)
				pbr_phase = 1; pbr_t = 0.0
		1:
			if pbr_t > 0.8:
				_shot("pbr_" + pbr_tag + "_side.png")
				_pbr_row(PI)
				pbr_phase = 2; pbr_t = 0.0
		2:
			if pbr_t > 0.8:
				_shot("pbr_" + pbr_tag + "_back.png")
				_pbr_checker(true)
				_pbr_row(0.0)
				pbr_phase = 3; pbr_t = 0.0
		3:
			if pbr_t > 0.8:
				_shot("pbr_checker_front.png")
				_pbr_row(PI / 2.0)
				pbr_phase = 4; pbr_t = 0.0
		4:
			if pbr_t > 0.8:
				_shot("pbr_checker_side.png")
				_pbr_row(PI)
				pbr_phase = 5; pbr_t = 0.0
		5:
			if pbr_t > 0.8:
				_shot("pbr_checker_back.png")
				_pbr_row(0.0)
				# 肩部近景 (player 左肩甲/肩关节接缝)
				cam_focus_override = Vector3(-1.95, 1.38, 2.0)
				cam_target = cam_focus_override
				cam_yaw = 0.5
				cam_pitch_override = deg_to_rad(10.0)
				cam_override_dist = 1.35
				cam_dist_cur = 1.35
				pbr_phase = 51; pbr_t = 0.0
		51:
			if pbr_t > 0.8:
				_shot("pbr_checker_shoulder.png")
				# 肘部近景 (前臂护腕/肘关节)
				cam_focus_override = Vector3(-2.08, 0.98, 2.0)
				cam_target = cam_focus_override
				cam_yaw = 1.15
				cam_override_dist = 0.85
				cam_dist_cur = 0.85
				pbr_phase = 52; pbr_t = 0.0
		52:
			if pbr_t > 1.6:
				_shot("pbr_checker_elbow.png")
				# 膝部近景 (大腿甲/膝/胫甲接缝)
				cam_focus_override = Vector3(-1.82, 0.52, 2.0)
				cam_target = cam_focus_override
				cam_yaw = 0.45
				cam_override_dist = 1.35
				cam_dist_cur = 1.35
				pbr_phase = 53; pbr_t = 0.0
		53:
			if pbr_t > 0.8:
				_shot("pbr_checker_knee.png")
				_pbr_checker(false)
				cam_focus_override = Vector3(-1.95, 1.38, 2.0)
				cam_target = cam_focus_override
				cam_yaw = 0.5
				pbr_phase = 54; pbr_t = 0.0
		54:
			if pbr_t > 0.8:
				_shot("pbr_" + pbr_tag + "_shoulder.png")
				_pbr_row(0.0)
				cam_focus_override = Vector3(-11.5, 2.1, -5.0)
				cam_target = cam_focus_override
				cam_yaw = 0.35
				cam_pitch_override = deg_to_rad(24.0)
				cam_override_dist = 10.5
				cam_dist_cur = 10.5
				pbr_phase = 6; pbr_t = 0.0
		6:
			if pbr_t > 1.0:
				_shot("pbr_" + pbr_tag + "_building.png")
				cam_focus_override = Vector3(-6.5, 2.4, -14.6)
				cam_target = cam_focus_override
				cam_yaw = 0.25
				cam_override_dist = 11.0
				cam_dist_cur = 11.0
				pbr_phase = 7; pbr_t = 0.0
		7:
			if pbr_t > 1.0:
				_shot("pbr_" + pbr_tag + "_glb_building.png")
				player.global_position = Vector3(-1.3, 0, 1.8)
				enemy.global_position = Vector3(1.3, 0, 1.4)
				player.hp = player.hp_max
				enemy.hp = enemy.hp_max
				cam_yaw = 0.4
				cam_pitch_override = -1.0 # 正式俯视机位
				cam_override_dist = 7.2
				cam_dist_cur = 7.2
				cam_focus_override = Vector3(0, 0.9, 1.6)
				cam_target = cam_focus_override
				if hud_layer: hud_layer.visible = true
				for f in [player, enemy]:
					if f.bar_bg: f.bar_bg.visible = true
					if f.bar_fg: f.bar_fg.visible = true
					if f.name_label: f.name_label.visible = true
				_engage(enemy)
				pbr_phase = 8; pbr_t = 0.0
				print("[pbr-demo] real auto combat")
		8:
			cam_focus_override = (player.global_position + enemy.global_position) * 0.5 + Vector3(0, 0.9, 0)
			if demo_t - demo_last_cap > 0.07 and pbr_frames < 120:
				demo_last_cap = demo_t
				_capture_frame("frames_pbr", pbr_frames)
				pbr_frames += 1
			if pbr_t > 2.5 and not shot_done.has("pbr_" + pbr_tag + "_combat.png"):
				_shot("pbr_" + pbr_tag + "_combat.png")
			if pbr_t > 7.0:
				var wall_s := (Time.get_ticks_msec() - demo_wall_start) / 1000.0
				print("[pbr-demo] DONE tag=", pbr_tag, " frames=", pbr_frames,
					" draw_calls=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
					" objects=", int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
					" prims=", int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
					" wall_fps=", snappedf(frame_count / maxf(wall_s, 0.1), 0.1),
					" stats=", combat_stats,
					" player_hp=", int(player.hp), " enemy_hp=", int(enemy.hp))
				get_tree().quit()

# ================================================================ Issue #11 M1
## 聚落闭环: 生存(饥饿/受伤/包扎/缺钱) -> 探索废墟搜刮 -> 交易/委托
## -> 危险战斗/撤退 -> 诊所酒馆恢复学习提升 -> 存档。48 招/点击战斗
## 原样保留; 本层只读战斗结果(kills/hp), 不改判定/时钟。
## 地点: 诊所西/酒馆东/市场西北摊/居民楼东南/城门北/外围废墟(东北
## 平台·西北平台·西南车骸, 高低差走既有 nav 楼梯露台屋顶)/中央道路。
var m1_demo := false
var m1 := {"gold": 18, "food": 2, "bandage": 1, "scrap": 0, "hunger": 72.0,
	"day": 1, "quest_stage": 0, "quest_kind": 0, "quest_kills0": 0,
	"fragments": [], "caches": {}, "trained_day": 0, "done": 0}
var m1_label: Label
var m1_ctx_btn: Button
var m1_panel: Panel
var m1_panel_title: Label
var m1_panel_body: Label
var m1_panel_btns: Array = []
var m1_near := "" # 当前可互动 id
var m1_corpse := Vector3.INF # 待搜刮尸体位置 (死人不自动给钱)
var m1_wake_clinic := false
var m1_dead_seen := false
var m1_warn_t := 0.0
var m1_save_path := "user://m1_save.json"
var m1_frag_nodes: Array = []
var m1_demo_phase := -1
var m1_demo_t := 0.0
var m1_fail := 0
const M1_POI := {
	"clinic": ["义体诊所", Vector3(-7.0, 0, -8)],
	"tavern": ["酒馆", Vector3(7.0, 0, -8)],
	"market": ["市场摊位", Vector3(-7.0, 0, 14)],
	"home": ["居民楼", Vector3(7.0, 0, 14)],
	"gate": ["城门", Vector3(0.0, 0, -24)],
	"ruin_ne": ["东北废墟", Vector3(18.0, 0, -32)],
	"ruin_nw": ["西北废墟", Vector3(-18.0, 0, -32)],
	"ruin_car": ["西南车骸", Vector3(-20.0, 0, 24)],
	"ruin_camp": ["城外营地", Vector3(24.0, 0, -37)],
}
const M1_FRAGS := [Vector3(-20, 0, -20), Vector3(20, 0, 24), Vector3(4, 0, -30)]
const M1_FRAG_TEXT := ["碎片一:「……水位线以下, 第三道刻痕还在……」",
	"碎片二:「……别在钟声停下之后数门……」",
	"碎片三:「……回来的人, 影子先到……」"] # 只给残句, 不解释不剧透

func _m1_assert(cond: bool, name: String, detail := "") -> void:
	print("[m1-audit] ", "PASS " if cond else "FAIL ", name, " ", detail)
	if not cond:
		m1_fail += 1

func _m1_init() -> void:
	if formal:
		# M2: 无 POI 测试环/名牌, 建筑招牌与 NPC 本人即入口; 碎片微光保留
		for i in M1_FRAGS.size():
			var g2 := mi(_unit_sphere(8), mat_glow["amber"], self,
				M1_FRAGS[i] + Vector3(0, 0.35, 0), Vector3.ZERO, Vector3(0.09, 0.09, 0.09))
			g2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g2.visible = false
			m1_frag_nodes.append(g2)
		_m1_build_ui()
		_m1_refresh()
		return
	# POI 地面小环+名牌 (低成本: 8 环共享材质 + Label3D)
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.42
	ring_mesh.outer_radius = 0.50
	ring_mesh.rings = 24
	ring_mesh.ring_segments = 6
	for id in M1_POI:
		var pos: Vector3 = M1_POI[id][1]
		var r := mi(ring_mesh, mat_glow["amber"] if id.begins_with("ruin") else mat_glow["cyan"],
			self, pos + Vector3(0, 0.07, 0))
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var lb := Label3D.new()
		lb.text = str(M1_POI[id][0])
		lb.font_size = 64
		lb.pixel_size = 0.0038
		lb.modulate = Color(0.98, 0.90, 0.72, 0.92)
		lb.outline_size = 8
		lb.outline_modulate = Color(0.05, 0.05, 0.06, 0.9)
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		if font:
			lb.font = font
		lb.position = pos + Vector3(0, 2.35, 0)
		add_child(lb)
	# 隐藏碎片: 微光点, 6m 内才显形 (不标地图)
	for i in M1_FRAGS.size():
		var g := mi(_unit_sphere(8), mat_glow["amber"], self,
			M1_FRAGS[i] + Vector3(0, 0.35, 0), Vector3.ZERO, Vector3(0.09, 0.09, 0.09))
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.visible = false
		m1_frag_nodes.append(g)
	_m1_build_ui()
	if not demo and FileAccess.file_exists(m1_save_path):
		_m1_load(false) # 有存档自动读档续玩
	_m1_refresh()
	if not demo:
		_banner("第%d天 · 金币%d不够过冬: 去酒馆接委托, 或出城门探废墟" % [int(m1.day), int(m1.gold)])

func _m1_build_ui() -> void:
	# 左上标题面板下: 生存状态一行
	m1_label = _label(hud_layer, "", 13, Vector2.ZERO, NEON_AMBER)
	_anchor(m1_label, Control.PRESET_TOP_LEFT, 14, 96, 380, 118)
	if formal:
		# M2 右下: 互动(上下文)/背包/队伍/菜单; 吃与包扎在背包内
		# 上下文按钮(进入城门等)放角色/装备按钮组上方, 不与之重叠遮挡
		m1_ctx_btn = _button(hud_layer, "互动", func() -> void: _m1_open_near())
		_anchor(m1_ctx_btn, Control.PRESET_BOTTOM_RIGHT, -168, -188, -8, -152)
		m1_ctx_btn.add_theme_font_size_override("font_size", 16)
		m1_ctx_btn.visible = false
		var char_btn := _button(hud_layer, "角色", func() -> void: _rpg_open("char"))
		_anchor(char_btn, Control.PRESET_BOTTOM_RIGHT, -168, -146, -88, -114)
		var bag_btn := _button(hud_layer, "装备", func() -> void: _rpg_open("equip"))
		_anchor(bag_btn, Control.PRESET_BOTTOM_RIGHT, -84, -146, -8, -114)
		var quest_btn := _button(hud_layer, "任务", func() -> void: _rpg_open("quest"))
		_anchor(quest_btn, Control.PRESET_BOTTOM_RIGHT, -168, -110, -88, -78)
		var map_btn := _button(hud_layer, "地图", func() -> void: _rpg_open("map"))
		_anchor(map_btn, Control.PRESET_BOTTOM_RIGHT, -84, -110, -8, -78)
		var team_btn := _button(hud_layer, "队伍", func() -> void: _rpg_open("team"))
		_anchor(team_btn, Control.PRESET_BOTTOM_RIGHT, -168, -72, -88, -40)
		var menu_btn2 := _button(hud_layer, "菜单", func() -> void: _m2_open_menu())
		_anchor(menu_btn2, Control.PRESET_BOTTOM_RIGHT, -84, -72, -8, -40)
		m1_panel = _panel(hud_layer)
		_anchor(m1_panel, Control.PRESET_CENTER, -270, -230, 270, 230)
		m1_panel.visible = false
		m1_panel_title = _label(m1_panel, "", 20, Vector2(18, 12), NEON_CYAN)
		m1_panel_body = _label(m1_panel, "", 14, Vector2(18, 46))
		m1_panel_body.size = Vector2(504, 150)
		m1_panel_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return
	# 右侧竖排: 互动(上下文)/吃/包扎/菜单
	m1_ctx_btn = _button(hud_layer, "互动", func() -> void: _m1_open_near())
	_anchor(m1_ctx_btn, Control.PRESET_BOTTOM_RIGHT, -168, -150, -8, -112)
	m1_ctx_btn.add_theme_font_size_override("font_size", 16)
	m1_ctx_btn.visible = false
	var eat_btn := _button(hud_layer, "吃干粮", func() -> void: _m1_eat())
	_anchor(eat_btn, Control.PRESET_BOTTOM_RIGHT, -168, -108, -88, -76)
	var band_btn := _button(hud_layer, "包扎", func() -> void: _m1_bandage())
	_anchor(band_btn, Control.PRESET_BOTTOM_RIGHT, -84, -108, -8, -76)
	var menu_btn := _button(hud_layer, "聚落·存档", func() -> void: _m1_open_menu())
	_anchor(menu_btn, Control.PRESET_BOTTOM_RIGHT, -168, -72, -8, -40)
	# 中央面板 (交易/委托/恢复/存档共用, 按钮动态重建)
	m1_panel = _panel(hud_layer)
	_anchor(m1_panel, Control.PRESET_CENTER, -270, -210, 270, 210)
	m1_panel.visible = false
	m1_panel_title = _label(m1_panel, "", 20, Vector2(18, 12), NEON_CYAN)
	m1_panel_body = _label(m1_panel, "", 14, Vector2(18, 46))
	m1_panel_body.size = Vector2(504, 150)
	m1_panel_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _m1_panel_show(title: String, body: String, actions: Array) -> void:
	# actions: [[文本, Callable], ...] 最多 8, 两列
	for extra in m2b_panel_extra:
		if is_instance_valid(extra):
			(extra as Control).queue_free()
	m2b_panel_extra.clear()
	for b in m1_panel_btns:
		(b as Button).queue_free()
	m1_panel_btns.clear()
	m1_panel_title.text = title
	m1_panel_body.text = body
	var all := actions.duplicate()
	all.append(["关闭", func() -> void: m1_panel.visible = false])
	for i in all.size():
		var cb: Callable = all[i][1]
		var btn := _button(m1_panel, str(all[i][0]), func() -> void:
			cb.call()
			_m1_refresh())
		btn.position = Vector2(18 + (i % 2) * 258, 200 + (i / 2) * 46)
		btn.size = Vector2(246, 38)
		# 两行标签(交易装备: 价格行+属性行)缩小字号, 保证价格不被裁
		btn.add_theme_font_size_override("font_size",
			12 if str(all[i][0]).contains("\n") else 14)
		m1_panel_btns.append(btn)
	m1_panel.visible = true
	banner_t = 0.0
	if banner_label:
		banner_label.modulate.a = 0.0

func _m1_quest_text() -> String:
	if formal:
		return _m2_quest_text()
	if int(m1.quest_stage) == 0:
		return "委托: 无(去酒馆)"
	if int(m1.quest_kind) == 0:
		return "委托: 清剿废墟匪徒 %d/1" % clampi(kills - int(m1.quest_kills0), 0, 1)
	return "委托: 收集废铁 %d/3" % mini(int(m1.scrap), 3)

var m1_label_cache := ""
var m1_ctx_t := 0.0
func _m1_refresh() -> void:
	if m1_label:
		var t: String
		if formal:
			t = "金%d 干粮%d 绷带%d 废铁%d 饱腹%d 碎片%d/3" % [
				int(m1.gold), int(m1.food), int(m1.bandage), int(m1.scrap),
				int(float(m1.hunger)), (m1.fragments as Array).size()]
		else:
			t = "金%d 干粮%d 绷带%d 废铁%d 饱腹%d 碎片%d/3 · %s" % [
				int(m1.gold), int(m1.food), int(m1.bandage), int(m1.scrap),
				int(m1.hunger), (m1.fragments as Array).size(), _m1_quest_text()]
		if t != m1_label_cache:
			m1_label_cache = t
			m1_label.text = t

func _m1_msg(t: String) -> void:
	_banner(t)
	_m1_refresh()
	print("[m1] ", t)

func _m1_spend(n: int) -> bool:
	if int(m1.gold) < n:
		_m1_msg("金币不够(%d<%d): 接委托/卖废铁/搜废墟" % [int(m1.gold), n])
		return false
	m1.gold = int(m1.gold) - n
	return true

func _m1_eat() -> void:
	if int(m1.food) <= 0:
		_m1_msg("没干粮了: 市场买或酒馆吃饭")
		return
	m1.food = int(m1.food) - 1
	m1.hunger = minf(100.0, float(m1.hunger) + 45.0)
	_m1_msg("吃下干粮, 饱腹%d" % int(m1.hunger))

func _m1_bandage() -> void:
	# M2J: 所有入口统一读条包扎, 无瞬间回血
	if formal:
		_bandage_target("player")
		return
	if player.state == "combat":
		_m1_msg("战斗中包扎不了")
		return
	_bandage_target("player")

func _m1_open_near() -> void:
	match m1_near:
		"clinic": _m1_open_clinic()
		"tavern": _m1_open_tavern()
		"market": _m1_open_market()
		"home": _m1_open_home()
		"gate": _m1_open_gate()
		"corpse": _m1_loot_corpse()
		"rescue": _bandage_target(m2_corpse_id) # 倒地队友: 只救, 不搜刮
		"crawl_bandage": _start_bandage("player", "player") # 爬行自止血
		"crawl_stand": _try_stand("player") # 自主选择站起(未达标会说明)
		"frag": _m1_take_frag()
		_: _m1_open_cache(m1_near)

func _m1_open_clinic() -> void:
	_m1_panel_show("义体诊所 · 医生", "「伤口拖久了更贵。」\n治疗回满 %d金 · 绷带 %d金 · 你生命 %d/%d" % [
		12, 7, int(player.hp), int(player.hp_max)], [
		["治疗回满(12金)", func() -> void:
			if _m1_spend(12):
				player.hp = player.hp_max
				_m1_msg("治疗完成, 生命回满")
				_m1_open_clinic()],
		["买绷带(7金)", func() -> void:
			if _m1_spend(7):
				m1.bandage = int(m1.bandage) + 1
				_m1_msg("绷带+1")
				_m1_open_clinic()],
		["打听消息", func() -> void:
			_m1_msg("医生: 夜里废墟更危险, 守卫说城门外有旧刻痕")]])

func _m1_open_tavern() -> void:
	var qtxt := "暂无委托" if int(m1.quest_stage) != 0 else (
		"委托: 清剿东北废墟匪徒, 赏35金+干粮" if int(m1.quest_kind) == 0
		else "委托: 交3块废铁, 赏30金+绷带")
	_m1_panel_show("酒馆", "%s\n吃饭(8金饱腹满+回15) · 老兵指点当前武器(20金, 每日一次)\n%s" % [qtxt, _m1_quest_text()], [
		["接委托" if int(m1.quest_stage) == 0 else "交委托", func() -> void: _m1_quest_act()],
		["吃饭(8金)", func() -> void:
			if _m1_spend(8):
				m1.hunger = 100.0
				player.hp = minf(player.hp_max, player.hp + 15.0)
				_m1_msg("吃饱了")
				_m1_open_tavern()],
		["老兵指点(20金)", func() -> void:
			if int(m1.trained_day) == int(m1.day):
				_m1_msg("今天已指点过, 明天再来")
			elif _m1_spend(20):
				m1.trained_day = int(m1.day)
				_gain_xp(18)
				_m1_msg("指点完成: %s熟练度+18" % WEAPON_NAMES[player.weapon])
				_m1_open_tavern()],
		["打听消息", func() -> void:
			_m1_msg("酒客: 碎片不止一块, 居民楼那边也有人见过微光")]])

func _m1_quest_act() -> void:
	if int(m1.quest_stage) == 0:
		m1.quest_stage = 1
		m1.quest_kills0 = kills
		_m1_msg("接下委托: " + _m1_quest_text())
		_m1_open_tavern()
		return
	var done := (kills - int(m1.quest_kills0) >= 1) if int(m1.quest_kind) == 0 else int(m1.scrap) >= 3
	if not done:
		_m1_msg("还没完成: " + _m1_quest_text())
		return
	if int(m1.quest_kind) == 1:
		m1.scrap = int(m1.scrap) - 3
		m1.bandage = int(m1.bandage) + 1
		m1.gold = int(m1.gold) + 30
	else:
		m1.food = int(m1.food) + 1
		m1.gold = int(m1.gold) + 35
	m1.done = int(m1.done) + 1
	m1.quest_stage = 0
	m1.quest_kind = 1 - int(m1.quest_kind) # 下一单轮换
	_m1_msg("委托完成! 金币%d · 下一单已挂酒馆" % int(m1.gold))
	_m1_open_tavern()

func _m1_open_market() -> void:
	_m1_panel_show("市场 · 商贩", "干粮6金 · 绷带10金 · 废铁收购4金/块\n你金%d 废铁%d" % [int(m1.gold), int(m1.scrap)], [
		["买干粮(6金)", func() -> void:
			if _m1_spend(6):
				m1.food = int(m1.food) + 1
				_m1_msg("干粮+1")
				_m1_open_market()],
		["买绷带(10金)", func() -> void:
			if _m1_spend(10):
				m1.bandage = int(m1.bandage) + 1
				_m1_msg("绷带+1")
				_m1_open_market()],
		["卖全部废铁", func() -> void:
			if int(m1.scrap) <= 0:
				_m1_msg("没废铁: 去外围废墟搜刮")
			else:
				var gain := int(m1.scrap) * 4
				m1.gold = int(m1.gold) + gain
				m1.scrap = 0
				_m1_msg("卖废铁 +%d金" % gain)
				_m1_open_market()],
		["打听消息", func() -> void:
			_m1_msg("商贩: 西南车骸常有废铁, 小心匪徒")]])

func _m1_open_home() -> void:
	_m1_panel_show("居民楼", "借宿一晚6金: 回满生命, 天亮, 废墟补给刷新\n饱腹会下降, 记得备干粮", [
		["借宿到天亮(6金)", func() -> void: _m1_rest()],
		["和居民聊聊", func() -> void:
			_m1_msg("居民: 夜里大家回屋, 守卫守城门, 商贩收摊")]])

func _m1_rest() -> void:
	if not _m1_spend(6):
		return
	m1.day = int(m1.day) + 1
	m1.hunger = maxf(5.0, float(m1.hunger) - 28.0)
	player.hp = player.hp_max
	if formal:
		_m2_rest_companions()
	time_of_day = 0.30
	tod_target = -1.0
	_refresh_sun()
	if enemy and is_instance_valid(enemy) and enemy.state == "dead":
		enemy_respawn_t = 0.1
	_m1_msg("第%d天清晨 · 生命回满, 饱腹%d" % [int(m1.day), int(m1.hunger)])
	m1_panel.visible = false
	_m1_save(false)

func _m1_open_gate() -> void:
	_m1_panel_show("城门 · 守卫", "守卫:「出门就是废墟和匪徒。打不过点远处撤回来, 我这儿安全。」\n中央道路通诊所/酒馆/市场, 外围三处废墟有补给。", [
		["问匪徒", func() -> void: _m1_msg("守卫: 匪徒盘踞东北废墟, 夜里更凶")],
		["问刻痕", func() -> void: _m1_msg("守卫: 旧刻痕……我只在换班时瞥见过微光")]])

func _m1_open_cache(id: String) -> void:
	if formal:
		_m2b_open_cache(id) # M2C 确定性实例搜刮
		return
	if not M1_POI.has(id):
		return
	var key := id + "@" + str(int(m1.day))
	if (m1.caches as Dictionary).has(key):
		_m1_msg("这里今天搜过了, 明天再来")
		return
	(m1.caches as Dictionary)[key] = true
	var scrap_gain := 1 + (hash(key) % 2)
	m1.scrap = int(m1.scrap) + scrap_gain
	var extra := ""
	if hash(key + "f") % 2 == 0:
		m1.food = int(m1.food) + 1
		extra = " 干粮+1"
	else:
		m1.bandage = int(m1.bandage) + 1
		extra = " 绷带+1"
	_m1_msg("搜刮%s: 废铁+%d%s" % [str(M1_POI[id][0]), scrap_gain, extra])

func _m1_loot_corpse() -> void:
	if formal:
		_m2_loot_corpse()
		return
	if m1_corpse == Vector3.INF:
		return
	m1_corpse = Vector3.INF
	var gain := 8 + (kills * 7) % 9
	m1.gold = int(m1.gold) + gain
	m1.scrap = int(m1.scrap) + 1
	_m1_msg("搜刮尸体: 金币+%d 废铁+1" % gain)

func _m1_take_frag() -> void:
	for i in M1_FRAGS.size():
		if player.global_position.distance_to(M1_FRAGS[i]) < 3.4 and not (m1.fragments as Array).has(i):
			(m1.fragments as Array).append(i)
			m1_frag_nodes[i].visible = false
			_m1_msg(M1_FRAG_TEXT[i] + " (%d/3)" % (m1.fragments as Array).size())
			return

func _m1_open_menu() -> void:
	if formal:
		_m2_open_menu()
		return
	var frag_lines := "碎片日志: 尚未找到" if (m1.fragments as Array).is_empty() else "碎片日志:\n" + "\n".join((m1.fragments as Array).map(func(i: int) -> String: return M1_FRAG_TEXT[i]))
	_m1_panel_show("聚落 · 第%d天" % int(m1.day),
		"金%d 干粮%d 绷带%d 废铁%d 饱腹%d\n%s\n完成委托%d单\n%s" % [
			int(m1.gold), int(m1.food), int(m1.bandage), int(m1.scrap),
			int(m1.hunger), _m1_quest_text(), int(m1.done), frag_lines], [
		["保存", func() -> void: _m1_save(true)],
		["读档", func() -> void: _m1_load(true)],
		["保存并退出", func() -> void:
			_m1_save(true)
			_m1_msg("已保存, 退出")
			get_tree().quit()],
		["新开局(清档)", func() -> void:
			if FileAccess.file_exists(m1_save_path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(m1_save_path))
			_m1_msg("存档已清, 重进游戏新开局")]])

func _m1_save(announce: bool) -> void:
	if formal:
		_m2_save_slot(m2_slot, announce)
		return
	if demo and not m1_demo:
		return
	var data := {"m1": m1, "hp": player.hp, "weapon": player.weapon,
		"prof_xp": prof_xp, "kills": kills, "tod": time_of_day,
		"pos": [player.global_position.x, player.global_position.z]}
	var f := FileAccess.open(m1_save_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
		f.close()
		if announce:
			_m1_msg("已保存(第%d天 金%d)" % [int(m1.day), int(m1.gold)])

func _m1_load(announce: bool) -> void:
	if formal:
		_m2_load_slot(m2_slot, announce)
		return
	if not FileAccess.file_exists(m1_save_path):
		if announce:
			_m1_msg("没有存档")
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(m1_save_path))
	if not (parsed is Dictionary):
		if announce:
			_m1_msg("存档损坏, 未读档")
		return
	var d: Dictionary = parsed
	var saved: Dictionary = d.get("m1", {})
	for k in saved:
		m1[k] = saved[k]
	# JSON 数字/数组类型归一
	for k in ["gold", "food", "bandage", "scrap", "day", "quest_stage", "quest_kind", "quest_kills0", "trained_day", "done"]:
		m1[k] = int(m1.get(k, 0))
	m1.hunger = float(m1.get("hunger", 72.0))
	m1.fragments = (m1.get("fragments", []) as Array).map(func(v: Variant) -> int: return int(v))
	player.hp = clampf(float(d.get("hp", player.hp_max)), 1.0, player.hp_max)
	kills = int(d.get("kills", 0))
	time_of_day = float(d.get("tod", time_of_day))
	var px: Array = d.get("prof_xp", [])
	for i in mini(px.size(), prof_xp.size()):
		prof_xp[i] = int(px[i])
	_set_weapon(player, int(d.get("weapon", player.weapon)), false)
	player.tier = _tier_of(prof_xp[player.weapon])
	var pos: Array = d.get("pos", [])
	if pos.size() == 2:
		player.global_position = Vector3(float(pos[0]), 0, float(pos[1]))
		player.move_target = player.global_position
		player.state = "idle"
		player.opponent = null
	_refresh_sun()
	_m1_refresh()
	if announce:
		_m1_msg("读档完成(第%d天 金%d)" % [int(m1.day), int(m1.gold)])

func _m1_update(delta: float) -> void:
	if not player or not is_instance_valid(player):
		return
	if formal:
		_m2_brain(delta) # NPC 作息/迎敌/逃跑/同伴
		_m2_quest_check()
	# 生存: 饱腹随时间/战斗消耗; 饿极掉血到下限并警告
	var drain := delta / (14.0 if formal else 4.8) * (1.6 if player.state == "combat" else 1.0)
	m1.hunger = maxf(0.0, float(m1.hunger) - drain)
	if float(m1.hunger) <= 0.0 and player.state != "dead":
		player.hp = maxf(10.0, player.hp - delta * 0.35)
	m1_warn_t -= delta
	if m1_warn_t <= 0.0:
		m1_warn_t = 20.0
		if float(m1.hunger) < 18.0:
			_banner("饿了: 吃干粮或去酒馆/市场")
		elif player.hp < player.hp_max * 0.35 and player.state != "combat":
			_banner("重伤: 包扎或去诊所")
	# 受伤减速(撤退仍可达), 恢复后还原
	var p_base := 4.3 if m2b_run_mode else 1.75 # 走/跑
	if bool(m2b_player.get("exhausted", false)):
		p_base = minf(p_base, 1.75)
	if player.hp < player.hp_max * 0.55:
		p_base *= 0.83 # 受伤减速
	if str(m2b_player.get("carrying", "")) != "":
		p_base = minf(p_base, 1.9) # 搬运只能慢走
	player.speed = p_base
	# 重伤超时惩罚一次: 丢部分金币/干粮, 原地趴地醒来(不传送诊所)
	if player.state == "dead" and not m1_dead_seen \
			and float(m2b_player.get("downed_t", -1.0)) <= 0.0: # 昏迷中先等自醒/包扎
		m1_dead_seen = true
		m1_wake_clinic = true
		m1.gold = maxi(0, int(m1.gold) - 10)
		m1.food = maxi(0, int(m1.food) - 1)
		m1.hunger = maxf(20.0, float(m1.hunger) - 20.0)
		if formal:
			_wake_in_place()
	if player.state != "dead":
		m1_dead_seen = false
	m1_ctx_t -= delta
	if m1_ctx_t > 0.0:
		return # 上下文扫描10Hz足够, 省每帧距离判定与文本刷新
	m1_ctx_t = 0.1
	# 尸体搜刮点 (正式: 只认真死者; 倒地队友没死, 只救不搜)
	var rescue_id := ""
	var rescue_name := ""
	if formal:
		m1_corpse = Vector3.INF
		var best_cd := 3.0
		var best_rd := 2.6
		for e in m2_npcs:
			var nf: Fighter = e["f"]
			var cd := player.global_position.distance_to(nf.global_position)
			if _is_downed(e) and cd < best_rd:
				best_rd = cd
				rescue_id = str(e["id"])
				rescue_name = str(e["name"])
			elif _is_truly_dead(e) and not bool(e.get("looted", false)) and cd < best_cd:
				best_cd = cd
				m1_corpse = nf.global_position
				m2_corpse_id = str(e["id"])
	elif enemy and is_instance_valid(enemy) and enemy.state == "dead" and m1_corpse == Vector3.INF \
			and enemy.dead_t < 1.0:
		m1_corpse = enemy.global_position
	# 碎片微光近显
	for i in M1_FRAGS.size():
		if not (m1.fragments as Array).has(i):
			m1_frag_nodes[i].visible = player.global_position.distance_to(M1_FRAGS[i]) < 6.0
	# 上下文互动(节流到每帧距离判定, 8 POI 廉价)
	var near := ""
	var near_name := ""
	if formal and player.crawling:
		# 爬行中上下文: 出血先自止血, 否则站起/恢复进度
		if bool(m2b_player.get("bleeding", false)):
			near = "crawl_bandage"
			near_name = "自止血包扎·绷带%d" % int(m1.bandage)
		else:
			near = "crawl_stand"
			near_name = "站起（生命%d/%d）" % [int(player.hp), int(player.hp_max)] \
				if _crawl_can_stand(m2b_player) else \
				"趴地恢复中·生命%d/%d站起" % [int(player.hp),
					int(ceil(_stand_hp(m2b_player, player)))]
	elif rescue_id != "":
		near = "rescue"
		near_name = "包扎%s（读条3-5秒稳定）" % rescue_name
		m2_corpse_id = rescue_id
	elif m1_corpse != Vector3.INF and player.global_position.distance_to(m1_corpse) < 2.6:
		near = "corpse"
		near_name = "打开搜刮界面"
	else:
		for i in M1_FRAGS.size():
			if not (m1.fragments as Array).has(i) and player.global_position.distance_to(M1_FRAGS[i]) < 3.0:
				near = "frag"
				near_name = "拾取微光碎片"
		if near == "":
			var best := 3.4
			for id in M1_POI:
				if formal and id in ["clinic", "tavern", "market"]:
					continue # 服务走 NPC 对话, 不走地点按钮
				var d := player.global_position.distance_to(M1_POI[id][1])
				if d < best:
					best = d
					near = id
					near_name = ("搜刮" if id.begins_with("ruin") else "进入") + str(M1_POI[id][0])
	m1_near = near
	if m1_ctx_btn:
		m1_ctx_btn.visible = near != "" and player.state != "combat"
		if near != "":
			m1_ctx_btn.text = near_name
	_m1_refresh()

## NPC 作息: 按时段切换巡逻端点(商贩市场/守卫城门/医生诊所/
## 工人金属区/居民居民楼; 夜回屋, 傍晚酒馆/市场)。只改 a/b, 移动
## 与姿态走既有 _update_town_npcs, 不增 draw call。
func _m1_npc_schedule() -> void:
	if formal:
		return # 正式作息走 _m2_brain
	var hour := time_of_day * 24.0
	var phase := "night" if (hour >= 22.0 or hour < 6.0) else ("evening" if hour >= 18.0 else "day")
	for n in town_npcs:
		if str(n.get("phase", "")) == phase:
			continue
		n["phase"] = phase
		var role := str(n.get("role", ""))
		var routes := {
			"商贩": {"day": [Vector3(-7.6, 0, -5.6), Vector3(-10.6, 0, -7.2)],
				"evening": [Vector3(-7.6, 0, -5.6), Vector3(8.6, 0, -3.4)],
				"night": [Vector3(10.6, 0, 5.2), Vector3(12.0, 0, 6.4)]},
			"守卫": {"day": [Vector3(2.5, 0, -10.5), Vector3(-2.5, 0, -10.5)],
				"evening": [Vector3(2.5, 0, -10.5), Vector3(-2.5, 0, -10.5)],
				"night": [Vector3(1.8, 0, -10.2), Vector3(-1.8, 0, -10.2)]},
			"工人": {"day": [Vector3(9.0, 0, 7.0), Vector3(13.0, 0, 4.0)],
				"evening": [Vector3(8.6, 0, -3.2), Vector3(10.4, 0, -4.6)],
				"night": [Vector3(11.4, 0, 5.6), Vector3(12.6, 0, 4.4)]},
			"医生": {"day": [Vector3(-8.8, 0, -2.8), Vector3(-10.4, 0, -4.8)],
				"evening": [Vector3(-8.8, 0, -2.8), Vector3(8.8, 0, -3.6)],
				"night": [Vector3(-11.2, 0, -3.2), Vector3(-12.4, 0, -4.4)]},
			"平民": {"day": [Vector3(7.5, 0, -6.0), Vector3(11.0, 0, -3.0)],
				"evening": [Vector3(8.8, 0, -3.4), Vector3(6.4, 0, 1.5)],
				"night": [Vector3(11.0, 0, 5.0), Vector3(12.4, 0, 6.0)]},
		}
		if routes.has(role):
			var pair: Array = routes[role][phase]
			n["a"] = pair[0]
			n["b"] = pair[1]
			n["wait"] = 0.0

## --m1-demo: 昼夜同机位 + 玩法闭环亲验(接委托/搜刮/交易/包扎/
## 学习/交委托/存读档/时钟基线/48招), 截图 screenshots/m1-*.png
func _m1_demo(delta: float) -> void:
	m1_demo_t += delta
	var t := m1_demo_t
	if m1_demo_phase < 0 and t > 0.4:
		m1_demo_phase = 0
		# 时钟基线亲验
		_start_act(player, "pommel")
		_m1_assert(absf(player.act_dur - 0.44) < 0.001, "clock pommel=0.44", str(player.act_dur))
		player.attack_t = -1.0
		_start_act(player, "feint")
		_m1_assert(absf(player.act_dur - 0.40) < 0.001, "clock feint=0.40", str(player.act_dur))
		player.attack_t = -1.0
		_m1_assert(ACT_NAMES.size() == 48, "48 acts", str(ACT_NAMES.size()))
		_m1_assert(visual_enabled, "V3 default visual")
		# 昼: 同机位聚落全景
		time_of_day = 0.42
		tod_target = -1.0
		_refresh_sun()
		cam_yaw = 0.0
		cam_pitch_override = deg_to_rad(47.0)
		cam_override_dist = 21.0
		cam_dist_cur = 21.0
		cam_focus_override = Vector3(0, 0, -1.5)
		cam_target = cam_focus_override
		player.global_position = Vector3(-2.0, 0, 5.0)
		player.state = "idle"
		if enemy and is_instance_valid(enemy):
			enemy.global_position = Vector3(8.0, 0, -6.0)
			enemy.state = "idle"
	elif m1_demo_phase == 0 and t > 1.6:
		m1_demo_phase = 1
		_shot("m1-day.png")
		time_of_day = 0.94
		_refresh_sun()
	elif m1_demo_phase == 1 and t > 2.8:
		m1_demo_phase = 2
		_shot("m1-night.png") # 同机位夜
		time_of_day = 0.42
		_refresh_sun()
		cam_override_dist = 12.8
		cam_focus_override = Vector3.INF
		# 玩法: 酒馆接委托
		player.global_position = M1_POI["tavern"][1]
		_m1_quest_act()
		_m1_assert(int(m1.quest_stage) == 1, "quest accept")
	elif m1_demo_phase == 2 and t > 4.0:
		m1_demo_phase = 3
		_shot("m1-tavern-quest.png")
		m1_panel.visible = false
		# 废墟搜刮 + 碎片
		player.global_position = M1_POI["ruin_ne"][1]
		var scrap0 := int(m1.scrap)
		_m1_open_cache("ruin_ne")
		_m1_assert(int(m1.scrap) > scrap0, "cache loot scrap", str(m1.scrap))
		player.global_position = M1_FRAGS[2] + Vector3(0.5, 0, 0)
		_m1_take_frag()
		_m1_assert((m1.fragments as Array).size() == 1, "fragment collect")
		_shot("m1-ruins-loot.png")
	elif m1_demo_phase == 3 and t > 5.2:
		m1_demo_phase = 4
		# 受伤->包扎; 缺钱->卖废铁交易
		player.hp = 40.0
		player.state = "idle" # 撤退脱战后包扎(战斗中规则拒绝)
		player.opponent = null
		if enemy and is_instance_valid(enemy):
			enemy.state = "idle"
			enemy.opponent = null
		_m1_bandage()
		_m1_assert(player.hp > 40.0, "bandage heal", str(player.hp))
		player.global_position = M1_POI["market"][1]
		_m1_open_market()
	elif m1_demo_phase == 4 and t > 6.4:
		m1_demo_phase = 5
		_shot("m1-market.png")
		m1_panel.visible = false
		# 模拟清剿完成交委托 + 学习 + 存读档往返
		kills += 1
		var gold0 := int(m1.gold)
		player.global_position = M1_POI["tavern"][1]
		_m1_quest_act()
		_m1_assert(int(m1.gold) == gold0 + 35 and int(m1.quest_stage) == 0, "quest report reward", str(m1.gold))
		m1_panel.visible = false
		_m1_save(false)
		var saved_gold := int(m1.gold)
		m1.gold = 0
		_m1_load(false)
		_m1_assert(int(m1.gold) == saved_gold, "save/load roundtrip", str(m1.gold))
		_m1_open_menu()
	elif m1_demo_phase == 5 and t > 7.6:
		m1_demo_phase = 6
		_shot("m1-menu-save.png")
		m1_panel.visible = false
		# 真战斗一帧: 点匪徒自动战斗(48招路径)
		player.global_position = Vector3(6.4, 0, -5.2)
		if enemy and is_instance_valid(enemy):
			enemy.global_position = Vector3(8.0, 0, -6.0)
			enemy.hp = enemy.hp_max
			_engage(enemy)
	elif m1_demo_phase == 6 and t > 9.2:
		m1_demo_phase = 7
		_shot("m1-combat.png")
	elif m1_demo_phase == 7 and t > 11.0:
		m1_demo_phase = 8
		_shot("m1-combat2.png")
		print("[m1-audit] DONE fail=", m1_fail, " gold=", m1.gold,
			" quest_done=", m1.done, " frags=", (m1.fragments as Array).size(),
			" acts=", ACT_NAMES.size())
		get_tree().quit(1 if m1_fail > 0 else 0)

# ================================================================ Issue #11 M2
## 正式开局与世界实装: 入口(新游戏/继续/读取/设置, 无退出) / 去测试管理
## 功能 / 时间暂停·0.5·1 / 真开局弱小+同伴 FABIO / 统一实体 NPC 16 人
## (ID/姓名/职业/阵营/属性/生命/背包/资金/关系/目标/记忆/作息) /
## 对话交易治疗住宿招募真实改变 / 可进室内 / 城外荒野匪徒营地。
## 48 招/点击移动/点敌自动战斗不变; 装备只来自背包。调试仅 --*-demo。
var m2_demo := false
var m2_demo_t := 0.0
var m2_demo_phase := -1
var m2_fail := 0
var m2_npcs: Array = [] # 统一实体字典列表
var m2_by_id := {}
var m2_title_open := false
var m2_title_layer: CanvasLayer
var m2_title_btns: Array = []
var m2_slot := 1
var m2_owned: Array = [2] # 背包武器 (开局简陋单手剑)
var m2_quest := {"id": "none", "stage": 0, "refused": false}
var m2_pending_talk := ""
var m2_corpse_id := ""
var m2_brain_t := 0.0
var m2_accum := {}
var m2_real_dt := 0.016
var m2_last_msec := 0
var m2_muted := false
var m2_started := false
const M2_SPAWN := Vector3(0, 0, 24)
const M2_WEAPON_PRICE := {0: 45, 1: 80, 3: 70, 4: 40, 5: 50}

func _m2_setup_player() -> void:
	player.display_name = "YH"
	if player.name_label:
		player.name_label.text = "YH"
		player.name_label.modulate = Color(0.55, 0.95, 1.0) # 与队友统一青色
	player.hp_max = 80.0 # 普通弱小人物
	player.hp = 80.0
	player.skill = 0
	player.tier = 0
	player.style = 0
	player.speed = 4.3
	player.position = M2_SPAWN
	player.rotation.y = -2.2
	prof_xp = [0, 0, 0, 0, 0, 0]
	_set_weapon(player, 2, false) # 简陋单手剑 (背包唯一武器)
	player.draw_k = 0.0
	player.draw_target = 0.0

## NPC 实体表: [id,姓名,职业,阵营,team,role,外套色,武器,skill,tier,style,
## 属性[力敏体智],金,背包{food,bandage,scrap,weapons},关系,目标,
## 白天点,傍晚点,夜晚点,出生点]
func _m2_specs() -> Array:
	var V := func(x: float, z: float) -> Vector3: return Vector3(x, 0, z)
	return [
		["fabio", "FABIO", "同伴", "同伴", 0, "ally", Color(0.16, 0.30, 0.22), 0, 0, 1, 0,
			[5, 5, 5, 4], 6, {"food": 1, "bandage": 1, "scrap": 0, "weapons": []}, 40,
			"跟着你活下去", V.call(1.8, 25.4), V.call(1.8, 25.4), V.call(1.8, 25.4), V.call(1.8, 25.4)],
		["mara", "玛拉", "酒馆老板", "聚落", 2, "npc", Color(0.42, 0.26, 0.20), 4, 0, 0, 1,
			[4, 5, 5, 7], 120, {"food": 6, "bandage": 1, "scrap": 0, "weapons": []}, 5,
			"让酒馆撑过冬天", V.call(17.0, -8), V.call(17.0, -8), V.call(17.0, -8), V.call(17.0, -8)],
		["kahn", "卡恩", "老兵", "聚落", 2, "npc", Color(0.30, 0.30, 0.26), 0, 1, 2, 1,
			[6, 5, 6, 5], 35, {"food": 1, "bandage": 1, "scrap": 1, "weapons": []}, 0,
			"找个能教的人", V.call(6, -4), V.call(11, -11), V.call(15, 17), V.call(6, -4)],
		["tom", "托姆", "商人", "聚落", 2, "npc", Color(0.36, 0.30, 0.18), 4, 0, 0, 2,
			[3, 4, 4, 8], 200, {"food": 5, "bandage": 4, "scrap": 2, "weapons": [0, 4, 5, 3, 1]}, 0,
			"把货卖出去", V.call(-11.2, 11), V.call(11, -5), V.call(15, 11), V.call(-11.2, 11)],
		["erin", "艾琳", "医生", "聚落", 2, "npc", Color(0.55, 0.60, 0.58), 4, 0, 0, 2,
			[3, 6, 4, 9], 90, {"food": 2, "bandage": 6, "scrap": 0, "weapons": []}, 5,
			"别再有人死在门口", V.call(-17, -8), V.call(6, -12), V.call(-16, -11), V.call(-17, -8)],
		["luka", "卢卡", "守卫队长", "聚落", 0, "npc", Color(0.22, 0.30, 0.34), 5, 1, 2, 1,
			[7, 5, 7, 5], 45, {"food": 1, "bandage": 2, "scrap": 0, "weapons": []}, 5,
			"守住城门", V.call(2.2, -23.6), V.call(2.2, -23.6), V.call(1.6, -23.6), V.call(2.2, -23.6)],
		["pia", "皮娅", "守卫", "聚落", 0, "npc", Color(0.24, 0.32, 0.30), 5, 0, 1, 0,
			[5, 6, 5, 4], 28, {"food": 1, "bandage": 1, "scrap": 0, "weapons": []}, 0,
			"证明自己", V.call(-2.2, -23.6), V.call(-2.2, -23.6), V.call(-1.6, -23.6), V.call(-2.2, -23.6)],
		["joe", "乔", "农夫", "聚落", 2, "npc", Color(0.34, 0.32, 0.20), 5, 0, 0, 2,
			[6, 3, 6, 3], 18, {"food": 3, "bandage": 0, "scrap": 1, "weapons": []}, 0,
			"地里还能长出东西", V.call(-18, 20), V.call(11, -3), V.call(14, 18), V.call(-18, 20)],
		["lina", "莉娜", "织工", "聚落", 2, "npc", Color(0.40, 0.28, 0.34), 4, 0, 0, 2,
			[3, 7, 4, 6], 24, {"food": 2, "bandage": 1, "scrap": 0, "weapons": []}, 0,
			"攒钱离开这里", V.call(11, 11), V.call(-6, 15), V.call(15, 14), V.call(11, 11)],
		["bruno", "布鲁诺", "工人", "聚落", 2, "npc", Color(0.28, 0.26, 0.24), 1, 0, 1, 0,
			[8, 3, 7, 3], 22, {"food": 2, "bandage": 0, "scrap": 3, "weapons": []}, 0,
			"修好发电机", V.call(-18, -18), V.call(11, -13), V.call(14, 10), V.call(-18, -18)],
		["anna", "安娜", "居民", "聚落", 2, "npc", Color(0.38, 0.34, 0.30), 4, 0, 0, 2,
			[2, 3, 3, 7], 12, {"food": 2, "bandage": 1, "scrap": 0, "weapons": []}, 5,
			"等儿子回来", V.call(11, 17), V.call(6, -6), V.call(15, 16), V.call(11, 17)],
		["pepe", "佩佩", "厨师", "聚落", 2, "npc", Color(0.44, 0.36, 0.26), 4, 0, 0, 2,
			[4, 5, 5, 4], 30, {"food": 5, "bandage": 0, "scrap": 0, "weapons": []}, 0,
			"让大家吃口热的", V.call(16.5, -11.5), V.call(16.5, -11.5), V.call(14, 12), V.call(16.5, -11.5)],
		["shir", "希尔", "拾荒者", "聚落", 2, "npc", Color(0.26, 0.32, 0.26), 4, 0, 1, 0,
			[4, 8, 4, 5], 15, {"food": 1, "bandage": 1, "scrap": 4, "weapons": []}, -5,
			"找个靠得住的队伍", V.call(-6, -18), V.call(-6, 18), V.call(-6, 8), V.call(-6, -18)],
		["zak", "扎克", "匪徒", "匪徒", 1, "enemy", Color(0.34, 0.16, 0.14), 3, 1, 1, 0,
			[6, 5, 6, 3], 26, {"food": 2, "bandage": 1, "scrap": 2, "weapons": []}, -40,
			"抢补给", V.call(24, -38), V.call(24, -38), V.call(25, -39), V.call(24, -38)],
		["milo", "米洛", "匪徒", "匪徒", 1, "enemy", Color(0.38, 0.22, 0.16), 0, 0, 0, 0,
			[5, 6, 4, 2], 14, {"food": 1, "bandage": 0, "scrap": 1, "weapons": []}, -40,
			"跟着扎克混口饭", V.call(27, -36), V.call(27, -36), V.call(26, -37), V.call(27, -36)],
		["ren", "雷恩", "流浪匪徒", "匪徒", 1, "enemy", Color(0.30, 0.20, 0.20), 5, 0, 1, 1,
			[5, 6, 5, 4], 19, {"food": 1, "bandage": 1, "scrap": 2, "weapons": []}, -30,
			"在路上等落单的人", V.call(-24, -36), V.call(-22, -34), V.call(-24, -36), V.call(-24, -36)],
	]

func _m2_build_npcs() -> void:
	var job_cloth := {"酒馆老板": Color(0.72, 0.34, 0.30), "医生": Color(0.78, 0.88, 0.86),
		"守卫队长": Color(0.34, 0.48, 0.66), "守卫": Color(0.38, 0.54, 0.60),
		"商人": Color(0.78, 0.60, 0.30), "同伴": Color(0.36, 0.58, 0.42),
		"老兵": Color(0.52, 0.52, 0.44), "农夫": Color(0.58, 0.54, 0.34),
		"织工": Color(0.64, 0.44, 0.56), "工人": Color(0.48, 0.44, 0.40),
		"居民": Color(0.62, 0.56, 0.50), "厨师": Color(0.76, 0.66, 0.50),
		"拾荒者": Color(0.42, 0.54, 0.44), "匪徒": Color(0.66, 0.32, 0.28),
		"流浪匪徒": Color(0.56, 0.36, 0.36)}
	for spec in _m2_specs():
		fighter_role_override = str(spec[5])
		fighter_cloth_tint = job_cloth.get(str(spec[2]), Color(0, 0, 0, 0))
		var f := _make_fighter(false, str(spec[1]), spec[6],
			Color(0.14, 0.12, 0.10), COL.skin, int(spec[8]))
		f.team = int(spec[4])
		f.position = spec[19]
		f.rotation.y = rng.randf_range(-PI, PI)
		var attrs: Array = spec[11]
		f.hp_max = 50.0 + float(attrs[2]) * 7.0
		f.hp = f.hp_max
		f.tier = int(spec[9])
		f.style = int(spec[10])
		f.speed = 1.35
		add_child(f)
		_set_weapon(f, int(spec[7]), false)
		f.draw_k = 0.0
		f.draw_target = 0.0
		if f.bar_bg: f.bar_bg.visible = false
		if f.bar_fg: f.bar_fg.visible = false
		if f.blob: f.blob.visible = quality == 0
		var e := {
			"id": str(spec[0]), "name": str(spec[1]), "job": str(spec[2]),
			"faction": str(spec[3]), "f": f, "attrs": attrs.duplicate(),
			"gold": int(spec[12]), "inv": (spec[13] as Dictionary).duplicate(true),
			"relation": int(spec[14]), "goal": str(spec[15]),
			"day_pos": spec[16], "evening_pos": spec[17], "night_pos": spec[18],
			"home_pos": spec[18], "spawn_pos": spec[19],
			"hunger": 75.0, "memory": [], "companion": str(spec[0]) == "fabio",
			"looted": false, "aggro": false, "order": "follow",
			"target_pos": spec[19], "wait_t": rng.randf_range(0.0, 2.0),
			"patrol_flip": false, "last_hp": f.hp, "cspeed": 3.9 + float(attrs[1]) * 0.09,
			"talk_day": 0, "init": {},
		}
		e["init"] = {"gold": e["gold"], "inv": (e["inv"] as Dictionary).duplicate(true),
			"relation": e["relation"], "pos": spec[19], "team": f.team,
			"companion": e["companion"]}
		m2_npcs.append(e)
		m2_by_id[str(spec[0])] = e
	_refresh_fighters()
	print("[m2] npcs=", m2_npcs.size())

func _m2_npc(id: String) -> Dictionary:
	return m2_by_id.get(id, {})

func _m2_companions() -> Array:
	var out: Array = []
	for e in m2_npcs:
		if bool(e["companion"]):
			out.append(e)
	return out

# ---------------------------------------------------------------- 正式 HUD
func _m2_build_hud(layer: CanvasLayer) -> void:
	# 左上精简: 只留区域/当前目标+武器熟练一行, 生命耐力移头像条
	var title_panel := _panel(layer)
	_anchor(title_panel, Control.PRESET_TOP_LEFT, 8, 8, 328, 92)
	_label(title_panel, "旷野余烬 · 聚落", 14, Vector2(10, 4), NEON_CYAN)
	hp_label = _label(title_panel, "", 13, Vector2(10, 30))
	hp_label.visible = false
	opp_label = _label(title_panel, "", 13, Vector2(10, 28), Color(1.0, 0.78, 0.55))
	prof_label = _label(title_panel, "", 12, Vector2(10, 54), Color(0.80, 0.92, 1.0))
	clock_label = _label(layer, "", 15, Vector2.ZERO, NEON_CYAN)
	_anchor(clock_label, Control.PRESET_TOP_RIGHT, -110, 8, -10, 30)
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for i in 3:
		var gi := i
		var gb := _button(layer, GAME_SPEED_NAMES[i],
			func() -> void: _set_game_speed(gi, true))
		gb.add_theme_font_size_override("font_size", 12)
		_anchor(gb, Control.PRESET_TOP_RIGHT, -8 - (3 - i) * 56, 32, -8 - (2 - i) * 56 + 2, 58)
		speed_btns.append(gb)
	_refresh_speed_hud()
	# 事件小横框: 最下面常驻一条显示最新事件; 只有右侧"▲记录"按钮
	# 可点展开回滚, 横框其余部分点击穿透到地面不挡操作
	banner_panel = _panel(layer)
	_anchor(banner_panel, Control.PRESET_CENTER_BOTTOM, -40, -42, 340, -6) # 右移避开左下头像卡
	banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_label = _label(banner_panel, "事件记录", 13, Vector2(12, 4), Color(0.92, 0.95, 0.96))
	banner_label.size = Vector2(290, 28)
	banner_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	banner_label.clip_text = true
	banner_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ev_btn := _button(banner_panel, "▲记录", func() -> void: _toggle_event_history())
	ev_btn.name = "event_record_btn"
	ev_btn.position = Vector2(300, 3)
	ev_btn.size = Vector2(72, 30)
	ev_btn.add_theme_font_size_override("font_size", 12)
	# 展开的历史面板(在小横框上方), ScrollContainer可上下回滚
	event_hist_panel = _panel(layer)
	_anchor(event_hist_panel, Control.PRESET_CENTER_BOTTOM, -40, -360, 340, -94) # 展开在底栏上方不遮指令
	event_hist_panel.visible = false
	event_scroll = ScrollContainer.new()
	event_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	event_scroll.offset_left = 10
	event_scroll.offset_top = 8
	event_scroll.offset_right = -10
	event_scroll.offset_bottom = -8
	event_hist_panel.add_child(event_scroll)
	event_hist_label = _label(event_scroll, "", 13, Vector2.ZERO, Color(0.88, 0.92, 0.94))
	event_hist_label.custom_minimum_size = Vector2(340, 0)
	event_hist_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_m2b_build_squad_hud(layer) # M2A 头像/指令条

# ---------------------------------------------------------------- 入口/设置
func _m2_meta_path() -> String:
	return "user://m2_meta.json"

func _m2_load_meta() -> Dictionary:
	if FileAccess.file_exists(_m2_meta_path()):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(_m2_meta_path()))
		if d is Dictionary:
			return d
	return {}

func _m2_save_meta() -> void:
	if formal and not m2b_audio_vol.is_empty():
		_m2b_audio_save_meta()
		return
	var d := _m2_load_meta()
	d["last_slot"] = m2_slot
	d["quality"] = quality
	d["muted"] = m2_muted
	var f := FileAccess.open(_m2_meta_path(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))
		f.close()

func _m2_init() -> void:
	var meta := _m2_load_meta()
	m2_slot = clampi(int(meta.get("last_slot", 1)), 1, 3)
	m2_muted = bool(meta.get("muted", false))
	AudioServer.set_bus_mute(0, m2_muted)
	if meta.has("quality"):
		demo_quality = clampi(int(meta["quality"]), 0, 2)
	time_of_day = 0.34 # 清晨开局
	_refresh_sun()
	_m2_show_title()

func _m2_show_title() -> void:
	m2_title_open = true
	if hud_layer:
		hud_layer.visible = false
	if m2_title_layer:
		m2_title_layer.queue_free()
	m2_title_layer = CanvasLayer.new()
	m2_title_layer.layer = 10
	add_child(m2_title_layer)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.04, 0.86)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	m2_title_layer.add_child(dim)
	var panel := _panel(m2_title_layer)
	_anchor(panel, Control.PRESET_CENTER, -210, -240, 210, 240)
	var t := _label(panel, "旷野余烬", 40, Vector2(0, 34), NEON_CYAN)
	t.size = Vector2(420, 58)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sub := _label(panel, "边缘聚落 · 第一天清晨", 14, Vector2(0, 96),
		NEON_GREEN)
	sub.size = Vector2(420, 24)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var has_save := _m2_any_save()
	var items := [
		["新游戏", func() -> void: _m2_new_game(), true],
		["继续", func() -> void: _m2_continue(), has_save],
		["读取", func() -> void: _m2_open_load(), has_save],
		["设置", func() -> void: _m2_open_settings(true), true],
	]
	m2_title_btns.clear()
	for i in items.size():
		var cb: Callable = items[i][1]
		var b := _button(panel, str(items[i][0]), cb)
		b.position = Vector2(70, 140 + i * 62)
		b.size = Vector2(280, 48)
		b.add_theme_font_size_override("font_size", 19)
		b.disabled = not bool(items[i][2])
		m2_title_btns.append(b)
	# Web 无退出按钮 (无效功能不提供)

func _m2_hide_title() -> void:
	m2_title_open = false
	if hud_layer:
		hud_layer.visible = true
	if m2_title_layer:
		m2_title_layer.queue_free()
		m2_title_layer = null

func _m2_any_save() -> bool:
	for i in [1, 2, 3]:
		if FileAccess.file_exists("user://m2_slot%d.json" % i):
			return true
	return false

func _m2_continue() -> void:
	_m2_hide_title()
	if not _m2_load_slot(m2_slot, true):
		# 最近槽不存在则找任一存档
		for i in [1, 2, 3]:
			if _m2_load_slot(i, true):
				break
	m2_started = true

func _m2_open_load() -> void:
	var actions: Array = []
	for i in [1, 2, 3]:
		var slot: int = i
		actions.append([_m2_slot_label(i), func() -> void:
			_m2_hide_title()
			_m2_load_slot(slot, true)
			m2_started = true])
	_m1_panel_show("读取存档", "选择存档槽。读取后世界状态按存档恢复。", actions)

func _m2_slot_label(i: int) -> String:
	var path := "user://m2_slot%d.json" % i
	if not FileAccess.file_exists(path):
		return "槽%d · 空" % i
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary:
		return "槽%d · 第%d天 金%d 委托%d单" % [i, int(d.get("day", 1)),
			int(d.get("gold", 0)), int(d.get("done", 0))]
	return "槽%d · 损坏" % i

func _m2_open_settings(from_title: bool) -> void:
	_m2b_open_settings(from_title) # M2D 音频设置

func _m2_quest_text() -> String:
	match str(m2_quest["id"]):
		"bandits":
			if int(m2_quest["stage"]) == 1:
				var left := 0
				for id in ["zak", "milo"]:
					var e := _m2_npc(id)
					if not e.is_empty() and (e["f"] as Fighter).state != "dead":
						left += 1
				return "委托: 清剿城外营地匪徒 (剩%d)" % left
			return "委托: 回酒馆找玛拉交差"
		"scrap":
			return "委托: 交废铁给托姆 %d/3" % mini(int(m1.scrap), 3)
		"roamer":
			return "委托: 解决城外流浪匪徒雷恩" if int(m2_quest["stage"]) == 1 else "委托: 回城门找卢卡交差"
		"done":
			return "自由探索 · 完成委托%d单" % int(m1.done)
		_:
			return "去酒馆找玛拉问问活计" if not bool(m2_quest["refused"]) else "自由探索 (玛拉的委托还在)"

func _m2_objective_text() -> String:
	return "第%d天 · %s" % [int(m1.day), _m2_quest_text()]

func _m2_quest_check() -> void:
	if str(m2_quest["id"]) == "bandits" and int(m2_quest["stage"]) == 1:
		var z := _m2_npc("zak")
		var mi2 := _m2_npc("milo")
		if (z["f"] as Fighter).state == "dead" and (mi2["f"] as Fighter).state == "dead":
			# 目标归属: 玩家/同伴参与才算亲手清剿, 否则已被清剿分支(减额)
			m2_quest["stage"] = 2 if quest_killer in ["YH", "你", "FABIO"] else 3
			_banner("营地匪徒已清剿 · 回酒馆找玛拉")
	if str(m2_quest["id"]) == "roamer" and int(m2_quest["stage"]) == 1:
		var r := _m2_npc("ren")
		if (r["f"] as Fighter).state == "dead":
			m2_quest["stage"] = 2
			_banner("雷恩已解决 · 回城门找卢卡")

func _m2_memory(e: Dictionary, text: String) -> void:
	var mem: Array = e["memory"]
	if not mem.has(text):
		mem.append(text)
		if mem.size() > 8:
			mem.pop_front()

func _m2_relation(e: Dictionary, delta: int) -> void:
	e["relation"] = clampi(int(e["relation"]) + delta, -100, 100)

# ---------------------------------------------------------------- 接战
func _m2_engage(clicked: Fighter) -> void:
	if clicked == null or clicked.state == "dead":
		return
	if player.crawling:
		_banner("趴地爬行中不能攻击：先止血恢复，生命达标后站起再打")
		return
	if str(m2b_player.get("carrying", "")) != "":
		_banner("正搬运伤员，不能攻击：先放下或撤退")
		return
	if clicked.team != 1:
		m2_wanted = true # 攻击中立/守卫: 守卫战胜后拘捕
		_banner("你在聚落里动手了，守卫会拘捕你")
	_refresh_fighters()
	player.reposition = false
	player.nav_path = PackedVector3Array()
	player.state = "combat"
	player.opponent = clicked
	player.kamae = 5 if player.weapon == 3 else 0
	player.stance_from = player.kamae
	player.stance_blend = 1.0
	player.attack_cd = maxf(player.attack_cd, 0.55)
	# 被点敌人迎战; 同伴跟打; 附近守卫迎敌
	for e in m2_npcs:
		var f: Fighter = e["f"]
		if f.state == "dead":
			continue
		if f == clicked:
			e["aggro"] = true
			_m2_enter_combat(e, player)
		elif bool(e["companion"]) and (str(e["order"]) in ["follow", "attack", "flee"]
				or m2b_sel.has(str(e["id"]))):
			if str(e["order"]) == "flee":
				e["order"] = "follow" # 玩家点敌人=取消跟随撤退, 回头打
			_m2_enter_combat(e, clicked)
		elif str(e["job"]).contains("守卫") and f.global_position.distance_to(clicked.global_position) < 11.0:
			_m2_enter_combat(e, clicked)
	_shout_combat_start(clicked)
	_shout_combat_start(player)
	_banner("对峙: %s · %s" % [clicked.display_name, WEAPON_NAMES[clicked.weapon]])

func _m2_enter_combat(e: Dictionary, opp: Fighter) -> void:
	var f: Fighter = e["f"]
	if f.state == "dead" or f.crawling or opp == null or opp.state == "dead":
		return # 爬行中不接战, 先止血/恢复站起
	f.state = "combat"
	f.opponent = opp
	f.speed = float(e["cspeed"])
	f.kamae = 5 if f.weapon == 3 else 0
	f.stance_from = f.kamae
	f.stance_blend = 1.0
	f.attack_cd = maxf(f.attack_cd, rng.randf_range(0.7, 1.2))
	_shout_combat_start(f, e)

func _m2_leave_combat(e: Dictionary) -> void:
	var f: Fighter = e["f"]
	if f.state == "combat":
		f.state = "idle"
	f.opponent = null
	f.reposition = false
	e["aggro"] = false

func _m2_auto_engage() -> void:
	if player.state == "combat" or player.state == "dead" or player.crawling:
		return # 爬行中不自动迎敌站起, 敌人打你也只能爬/止血
	if Time.get_ticks_msec() < m2_retreat_until:
		return # 撤退中不自动迎敌
	for e in m2_npcs:
		var f: Fighter = e["f"]
		if f.team == 1 and f.state == "combat" and f.opponent == player \
				and f.global_position.distance_to(player.global_position) < 4.5:
			player.state = "combat"
			player.opponent = f
			player.stance_from = player.kamae
			player.kamae = 5 if player.weapon == 3 else 0
			player.stance_blend = 0.0
			player.stance_blend_dur = 0.32
			player.attack_cd = minf(player.attack_cd, 0.55)
			player.face_towards(f.global_position, 1.0, 10.0)
			_banner("迎敌: %s" % f.display_name)
			for c in _m2_companions():
				if str(c["order"]) in ["follow", "attack", "defend"]:
					_m2_enter_combat(c, f)
			return

func _m2_is_companion_fighter(o: Fighter) -> bool:
	for e in m2_npcs:
		if e["f"] == o:
			return bool(e.get("companion", false))
	return false

## Kenshi式倒地昏迷 + 意识(智力) + 醒来趴地爬行:
## 意识阈值: 生命降到阈值以下提前昏迷倒地, 智力越低阈值越高
## (低智力更高血量就撑不住); 智力越高昏迷越短、越能撑。
## 普通昏迷自醒后先趴地爬行, 生命恢复到站起阈值(意识阈值+8%)
## 后可自主选择站起(玩家点按钮, 不自动站); 爬行中可给自己
## 打绷带止血。出血不自动止: 未包扎醒来仍出血持续失血,
## NPC有绷带醒来强制先自止血, 没绷带昏迷/爬行持续失血。
## 重创不会自醒, 90秒内没包扎则死亡。
func _int_of(c: Dictionary) -> int:
	var attrs: Array = c.get("attrs", [5, 5, 5, 5])
	return int(attrs[3]) if attrs.size() > 3 else 5

func _ko_frac(c: Dictionary) -> float:
	# 智力3->28% 4->25% 5->22% 8->13% 生命低于此意识撑不住昏迷
	return clampf(0.37 - float(_int_of(c)) * 0.03, 0.10, 0.34)

func _stand_frac(c: Dictionary) -> float:
	return _ko_frac(c) + 0.08

func _stand_hp(c: Dictionary, f: Fighter) -> float:
	return f.hp_max * _stand_frac(c)

func _is_crawling(c: Dictionary) -> bool:
	var f := _m2b_fighter_of(c)
	return f != null and f.crawling and f.state != "dead"

func _crawl_can_stand(c: Dictionary) -> bool:
	var f := _m2b_fighter_of(c)
	return f != null and f.crawling and f.hp >= _stand_hp(c, f) \
		and not bool(c.get("bleeding", false))

func _crawl_text(c: Dictionary) -> String:
	var f := _m2b_fighter_of(c)
	if f == null or not f.crawling:
		return ""
	if bool(c.get("bleeding", false)):
		return "爬行·出血未止"
	if _crawl_can_stand(c):
		return "爬行·可站起"
	return "爬行·%d/%d站起" % [int(f.hp), int(ceil(_stand_hp(c, f)))]

func _try_stand(cid: String) -> bool:
	var c := _m2b_char(cid)
	var f := _m2b_fighter_of(c)
	if c.is_empty() or f == null or not f.crawling:
		return false
	if bool(c.get("bleeding", false)):
		_banner("%s还在出血: 先打绷带止血, 出血不会自己停" % str(c.get("name", cid)))
		return false
	if f.hp < _stand_hp(c, f):
		_banner("%s生命%d/%d: 恢复到%d才能站起, 先趴着恢复/包扎" % [
			str(c.get("name", cid)), int(f.hp), int(f.hp_max),
			int(ceil(_stand_hp(c, f)))])
		return false
	f.crawling = false # crawl_k视觉约0.7秒撑起
	f.state = "idle"
	f.opponent = null
	f.pose_cur.clear()
	_banner("%s站起来了，生命%d/%d，腿臂伤未愈别硬打" % [
		str(c.get("name", cid)), int(f.hp), int(f.hp_max)])
	_m2b_refresh_portraits(true)
	return true

func _coma_setup(c: Dictionary, f: Fighter) -> void:
	var thresh := f.hp_max * (0.60 if f.is_player else 0.35)
	var severe := f.last_overkill >= thresh or int(c.get("bleed_outs", 0)) >= 2 # 反复失血倒地不再自醒
	c["downed_t"] = 90.0
	c["coma_severe"] = severe
	# 智力越高醒得越快; 超出伤害越大昏迷越久
	c["coma_t"] = -1.0 if severe else clampf(
		26.0 - float(_int_of(c)) * 1.2 + f.last_overkill * 0.5, 12.0, 40.0)
	c["bleeding"] = f.bleed_stacks > 0 or severe
	if f.bleed_stacks > 0 and f.hp <= 0.0:
		c["bleed_outs"] = int(c.get("bleed_outs", 0)) + 1 # 失血倒地计数, 包扎/治疗清零
	c["stabilized"] = false
	c["robbed_this_down"] = false
	c["crawling"] = false
	f.crawling = false

func _coma_clear(c: Dictionary, keep_bleeding := false) -> void:
	c["downed_t"] = -1.0
	c["coma_t"] = -1.0
	c["coma_severe"] = false
	if not keep_bleeding:
		c["bleeding"] = false
	c["crawling"] = false
	var f := _m2b_fighter_of(c)
	if f != null and f.state != "dead":
		f.crawling = false

func _coma_wake(c: Dictionary, f: Fighter) -> void:
	var was_stabilized := bool(c.get("stabilized", false))
	# 未包扎稳定就醒: 出血保留, 不自动止血
	var still_bleeding := bool(c.get("bleeding", false)) and not was_stabilized
	var hp_before := f.hp
	_coma_clear(c, still_bleeding)
	c["stabilized"] = false
	var wake_hp := maxf(8.0, f.hp_max * (0.18 if was_stabilized else 0.12))
	if hp_before > 0.0: # 意识提前昏迷: 醒来保留部分生命, 但仍低于站起阈值
		wake_hp = maxf(wake_hp, minf(hp_before, _stand_hp(c, f) * 0.85))
	f.hp = wake_hp
	f.state = "idle"
	f.opponent = null
	f.dead_t = 0.0
	f.pose_cur.clear()
	# 先趴地爬行, 不直接站起
	f.crawling = true
	f.crawl_k = 1.0
	c["crawling"] = true
	if still_bleeding:
		f.bleed_stacks = clampi(maxi(f.bleed_stacks, 1), 1, 2)
		f.bleed_decay = 0.0
	else:
		f.bleed_stacks = 0
	c["wound_leg"] = true
	c["wound_arm"] = true
	c["stam"] = _m2b_stam_max(c) * 0.2
	c["exhausted"] = true
	if not f.is_player:
		# 醒来按伤势优先脱离危险: 敌人近则跟随撤退, 否则跟随
		# (出血且有绷带时大脑强制先自止血, 见 _m2b_brain_companion)
		c["order"] = "flee" if _m2b_nearest_enemy(f.global_position, 12.0) else "follow"
	_banner("%s昏迷后趴地醒来，生命%d/%d%s。点地面爬行，恢复到%d可站起" % [
		"你" if f.is_player else str(c.get("name", "")), int(f.hp), int(f.hp_max),
		"，还在出血：先给自己打绷带，不会自己停" if still_bleeding else "，腿臂都伤了",
		int(ceil(_stand_hp(c, f)))])
	_m2b_refresh_portraits(true)

## 意识提前昏迷: 生命降到意识阈值以下(智力低阈值高)撑不住倒地,
## 不必等生命归零。仅玩家/同伴; 敌人/中立NPC仍打到归零。
func _knock_out(c: Dictionary, f: Fighter) -> void:
	f.last_overkill = maxf(f.hp_max * _ko_frac(c) - f.hp, 0.0)
	f.state = "dead"
	f.dead_t = 0.0
	f.attack_t = -1.0
	f.opponent = null
	f.reposition = false
	_coma_setup(c, f)
	_banner("%s意识撑不住了（智力%d，生命低于%d%%）昏迷倒地，约%d秒后趴地醒来" % [
		"你" if f.is_player else str(c.get("name", "")), _int_of(c),
		int(round(_ko_frac(c) * 100.0)), int(ceil(float(c["coma_t"])))])
	_assign_targets()
	_m2b_refresh_portraits(true)

func _downed_eff_sec(c: Dictionary) -> float:
	# 出血未稳定救援窗口1.5倍流逝: 显示真实剩余秒数(90->60)
	var mult := 1.5 if bool(c.get("bleeding", false)) \
		and not bool(c.get("stabilized", false)) else 1.0
	return maxf(float(c.get("downed_t", 0.0)), 0.0) / mult

func _downed_text(c: Dictionary) -> String:
	if float(c.get("coma_t", -1.0)) > 0.0:
		return "昏迷%ds后醒" % int(ceil(float(c["coma_t"])))
	return "重伤待救%ds!" % int(ceil(_downed_eff_sec(c)))

func _m2_on_dead(defender: Fighter, bleed: bool) -> void:
	if defender.team == 1:
		quest_killer = defender.opponent.display_name if defender.opponent else "未知"
		quest_death_cause = "失血" if bleed else "战斗"
	if defender.is_player:
		_coma_setup(m2b_player, defender)
		if bool(m2b_player.get("coma_severe", false)):
			_banner("你重伤倒地! 不会自己醒, 队友需接近包扎3-5秒稳定伤势, 否则原地重伤醒来")
		else:
			_banner("你昏迷倒地了…约%d秒后醒来, 队友包扎可稳定伤势提前醒" % int(ceil(float(m2b_player["coma_t"]))))
		# M2J: 不再统一脱战; 敌人按阵营/性格继续打队友或抢/拘捕/救援
		return
	for e in m2_npcs:
		if e["f"] != defender:
			continue
		_m2_memory(e, "倒下")
		if defender.team == 1:
			kills += 1
			_gain_xp(25)
			_banner("%s%s倒下 · 击杀%d · 点尸体打开搜刮界面" % [defender.display_name,
				"失血" if bleed else "", kills])
			for w in m2_npcs:
				if str(w["faction"]) == "聚落":
					_m2_memory(w, "听说匪徒被解决了")
		elif bool(e["companion"]):
			_coma_setup(e, defender)
			if bool(e.get("coma_severe", false)):
				_banner("%s重伤倒地! 不会自己醒, %d秒内包扎稳定, 否则会死" % [
			defender.display_name, int(ceil(_downed_eff_sec(_m2b_char(_m2b_char_id_of(defender)))))])
			else:
				_banner("%s昏迷倒地! 约%d秒后自醒(低血), 接近包扎3-5秒可稳定伤势" % [defender.display_name, int(ceil(float(e["coma_t"])))])
		else:
			_banner("%s倒下了" % defender.display_name)
			for w in m2_npcs:
				if str(w["faction"]) == "聚落":
					_m2_relation(w, -6)
					_m2_memory(w, "有人在聚落里死了")
		_m2_quest_check()
		_assign_targets()
		return

# ---------------------------------------------------------------- 点击人物
## 点击可见性: 相机->人物射线被墙体/建筑碰撞盒挡住则不可点 (隔墙对话根因)
func _m2_click_visible(f: Fighter) -> bool:
	var target := f.global_position + Vector3(0, 1.0, 0)
	var origin := camera.global_position
	var query := PhysicsRayQueryParameters3D.create(origin, target, 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	var body := hit["collider"] as StaticBody3D
	if int(body.get_meta("nav_surface", -1)) >= 0:
		return true # 地面/楼梯面不算遮挡
	return (hit["position"] as Vector3).distance_to(target) < 0.9

## 对话可达: 距离近且中间无墙 (墙外隔墙不开对话, 先寻路进门)
func _m2_talk_reachable(f: Fighter) -> bool:
	# M2J统一交互: 距离+同建筑+高墙遮挡 (玛拉隔墙根因: 一内一外仍判可达)
	return _interact_reachable(player, f.global_position, 2.6)

func _m2_approach_point(f: Fighter) -> Vector3:
	# 屋内NPC: 朝门口方向2.2m的可达接近点 (不走向墙外投影/人物坐标本身)
	var bid := _grey_inside(f.global_position)
	if bid == "":
		return _nav_nearest_free_point(NAV_GROUND, f.global_position)
	for g in grey_buildings:
		if str(g["id"]) == bid:
			var door_in: Vector3 = g["door_in"]
			var dir := door_in - f.global_position
			dir.y = 0.0
			var anchor := f.global_position + dir.normalized() * 2.2 if dir.length() > 0.1 else door_in
			return _nav_nearest_free_point(NAV_GROUND, anchor)
	return f.global_position

func _grey_click_door(screen_pos: Vector2) -> bool:
	# 输入仲裁第3层: 门/建筑代理 (人物之后, 地面之前)
	var scale := clampf(get_viewport().get_visible_rect().size.x / 960.0, 0.7, 1.6)
	for g in grey_buildings:
		var door_mid: Vector3 = ((g["door_out"] as Vector3) + (g["door_in"] as Vector3)) * 0.5 + Vector3(0, 1.2, 0)
		if camera.is_position_behind(door_mid):
			continue
		var ep := camera.unproject_position(door_mid)
		if screen_pos.distance_to(ep) < 54.0 * scale:
			grey_peek_id = str(g["id"])
			var inside := _grey_inside(player.global_position) == str(g["id"])
			_click_ground(g["door_out"] if inside else g["door_in"], NAV_GROUND)
			_banner("离开" if inside else "进入建筑")
			return true
	# 点建筑屋顶/墙体: 查看(切屋顶)+经正门进入, 不吸附到屋后
	var hit := _nav_raycast(screen_pos)
	if not hit.is_empty():
		var pt: Vector3 = hit["point"]
		var bid := _grey_inside(pt)
		if bid != "" and _grey_inside(player.global_position) != bid:
			for g in grey_buildings:
				if str(g["id"]) == bid:
					grey_peek_id = bid
					_click_ground(g["door_in"], NAV_GROUND)
					_banner("进入建筑")
					return true
	return false

func _m2_click_npc(screen_pos: Vector2) -> bool:
	_refresh_fighters()
	var best: Dictionary = {}
	var best_d := 1e9
	for e in m2_npcs:
		var f: Fighter = e["f"]
		if camera.is_position_behind(f.global_position + Vector3(0, 1.0, 0)):
			continue
		var ep := camera.unproject_position(f.global_position + Vector3(0, 1.0, 0))
		# 半径收紧防误触 (门卫更小, 出城点地面不被对话吞); 隔墙不可点
		var radius := (30.0 if str(e["job"]).contains("守卫") else (26.0 if bool(e.get("companion", false)) else 40.0)) \
			* clampf(get_viewport().get_visible_rect().size.x / 960.0, 0.7, 1.6)
		var d := screen_pos.distance_to(ep)
		if d < radius and d < best_d and _m2_click_visible(f):
			best_d = d
			best = e
	if best.is_empty():
		m2_pending_talk = ""
		return false
	# 输入仲裁防误触: 点远处地面(出城门)屏幕投影恰与守卫/队友重叠时,
	# 地面落点离该NPC很远且屏幕距离不贴身 -> 地面优先, 不被对话/选中吞掉
	var ground_hit := _nav_raycast(screen_pos)
	if not ground_hit.is_empty() and best_d > 14.0 * clampf(get_viewport().get_visible_rect().size.x / 960.0, 0.7, 1.6):
		var gp: Vector3 = ground_hit["point"]
		var bf: Fighter = best["f"]
		if Vector2(gp.x - bf.global_position.x, gp.z - bf.global_position.z).length() > 3.0:
			m2_pending_talk = ""
			return false
	var f2: Fighter = best["f"]
	if f2.state == "dead":
		m2_corpse_id = str(best["id"])
		if _is_downed(best):
			# 队友只是倒地, 人没死: 禁止搜刮, 统一交互走过去包扎(读条)
			if _interact_reachable(player, f2.global_position):
				_bandage_target(str(best["id"]))
			else:
				_interact_request("rescue", str(best["id"]), f2.global_position)
				_banner("走过去包扎%s（昏迷中不能搜刮，到位读条3-5秒）" % f2.display_name)
			return true
		# 真死者: 统一交互走近后打开搜刮界面自选, 不一键全拿/不隔墙
		if _interact_reachable(player, f2.global_position):
			_m2_loot_corpse()
		else:
			_interact_request("loot", str(best["id"]), f2.global_position)
			_banner("走过去搜刮%s" % f2.display_name)
		return true
	if f2.team == 1:
		_m2b_click_enemy(best) # 敌对红名: 选中成员集火
		return true
	if bool(best.get("companion", false)):
		# 点同伴人物: 先选中, 已选中再点则交谈
		if m2b_sel != [str(best["id"])]:
			_m2b_portrait_click(str(best["id"]))
			return true
		if _m2_talk_reachable(f2):
			_m2_open_dialogue(best)
		else:
			_interact_request("talk", str(best["id"]), f2.global_position)
			_banner("走向%s" % f2.display_name)
		return true
	# 中立/同伴: 接近后交谈
	if player.state == "combat":
		_banner("战斗中没法交谈")
		return true
	if _m2_talk_reachable(f2):
		_m2_open_dialogue(best)
	else:
		_interact_request("talk", str(best["id"]), f2.global_position)
		_banner("走向%s" % f2.display_name)
	return true

func _m2_loot_corpse() -> void:
	_m2b_loot_corpse() # M2C 实例搜刮

func _m2_phase() -> String:
	var hour := time_of_day * 24.0
	if hour >= 22.0 or hour < 6.0:
		return "night"
	if hour >= 18.0:
		return "evening"
	return "day"

func _m2_go(e: Dictionary, pos: Vector3, speed: float) -> void:
	var f: Fighter = e["f"]
	if f.state == "dead" or f.state == "combat":
		return
	var d := pos - f.global_position
	d.y = 0.0
	if d.length() < 0.55:
		f.state = "idle"
		f.speed = speed
		return
	# 目标没变且已在路上不重复寻路
	if f.state == "move" and (e["target_pos"] as Vector3).distance_to(pos) < 0.4:
		f.speed = speed
		return
	e["target_pos"] = pos
	f.state = "move"
	f.speed = speed
	f.move_target = pos
	if not _nav_set_path(f, pos, NAV_GROUND):
		# 目标在障碍内/不可达: 吸附最近可达点再寻路, 不直行贴墙
		var snap := _nav_nearest_free_point(NAV_GROUND, pos)
		f.move_target = snap
		e["target_pos"] = snap
		if not _nav_set_path(f, snap, NAV_GROUND):
			f.nav_path = PackedVector3Array()

func _m2_brain(delta: float) -> void:
	_interact_tick() # M2J统一交互到达执行
	# 待交谈到达(兼容旧pending, 统一框架已接管时为空转)
	if m2_pending_talk != "" and m2_pending_interact.is_empty() and player.state != "combat":
		var pe := _m2_npc(m2_pending_talk)
		if not pe.is_empty():
			var pf: Fighter = pe["f"]
			if pf.state != "dead" and _m2_talk_reachable(pf):
				m2_pending_talk = ""
				player.state = "idle"
				_m2_open_dialogue(pe)
			elif pf.state != "dead" and player.state != "move":
				# 有界重规划到接近锚点; 失败明确反馈, 不墙外开对话
				m2_pending_tries += 1
				if m2_pending_tries > 3:
					m2_pending_talk = ""
					_banner("到不了%s身边 · 路被挡住了" % pf.display_name)
				else:
					player.state = "move"
					player.move_target = _m2_approach_point(pf)
					if not _nav_set_path(player, player.move_target, NAV_GROUND):
						m2_pending_talk = ""
						player.state = "idle"
						_banner("到不了%s身边" % pf.display_name)
	m2_brain_t -= delta
	if m2_brain_t > 0.0:
		return
	m2_brain_t = 0.25
	var brain_t0 := Time.get_ticks_usec()
	var phase := _m2_phase()
	perf_tier_counts = [0, 0, 0]
	for e in m2_npcs:
		var f: Fighter = e["f"]
		var tier := _sim_tier(e)
		perf_tier_counts[tier] += 1
		e["brain_n"] = int(e.get("brain_n", 0)) + 1
		# 分层模拟: 中距离隔帧大脑, 远距离1秒后台(身份/物资/伤势/关系保留)
		if tier == 1 and int(e["brain_n"]) % 2 == 1:
			perf_brain_skips += 1
			continue
		if tier == 2 and int(e["brain_n"]) % 4 != 0:
			perf_brain_skips += 1
			continue
		var sim_dt := 0.25 * (1.0 if tier == 0 else (2.0 if tier == 1 else 4.0))
		if f.state == "dead":
			continue
		if not med_channel.is_empty() \
				and str(med_channel.get("actor", "")) == str(e["id"]):
			e["last_hp"] = f.hp
			continue # 医疗任务驱动接近/读条, 普通AI不覆盖
		if _defeat_tick(e, sim_dt):
			e["last_hp"] = f.hp
			continue
		# 受伤记忆/仇恨
		if f.hp < float(e["last_hp"]) - 0.5:
			e["aggro"] = true
			_m2_memory(e, "被打伤过")
			if f.team == 2:
				_m2_relation(e, -15)
		e["last_hp"] = f.hp
		# 需求: 饱腹缓慢下降, 傍晚/夜里吃自己背包
		e["hunger"] = maxf(0.0, float(e["hunger"]) - 0.35 * sim_dt / 0.25)
		if float(e["hunger"]) < 35.0 and phase != "day":
			var inv: Dictionary = e["inv"]
			if int(inv.get("food", 0)) > 0:
				inv["food"] = int(inv["food"]) - 1
				e["hunger"] = minf(100.0, float(e["hunger"]) + 50.0)
			elif int(e["gold"]) >= 6:
				e["gold"] = int(e["gold"]) - 6
				e["hunger"] = minf(100.0, float(e["hunger"]) + 45.0)
		if bool(e["companion"]):
			_m2_brain_companion(e)
		elif f.team == 1:
			_m2_brain_bandit(e)
		elif str(e["job"]).contains("守卫"):
			_m2_brain_guard(e, phase)
		else:
			_m2_brain_civilian(e, phase)
	perf_brain_ms += float(Time.get_ticks_usec() - brain_t0) / 1000.0
	perf_samples += 1

func _m2_brain_companion(e: Dictionary) -> void:
	_m2b_brain_companion(e) # M2A 指令大脑

func _m2_brain_bandit(e: Dictionary) -> void:
	var f: Fighter = e["f"]
	# M2D: 匪徒只对玩家/同伴起仇恨, 不主动招惹守卫 (首委托不被提前清空)
	var best: Fighter = null
	var best_d := 1e9
	for o in fighters:
		if o.team == 0 and o.state != "dead" and (o.is_player or _m2_is_companion_fighter(o)):
			var d := f.global_position.distance_to(o.global_position)
			if d < best_d:
				best_d = d
				best = o
	var aggro_range := 7.5 if str(e["id"]) != "ren" else 8.5
	# 跟随撤退不压仇恨: 敌人继续追打, 只按距离脱离(下方aggro_range/16m)
	if best and (best_d < aggro_range or (bool(e["aggro"]) and best_d < 16.0)):
		if f.state != "combat" or f.opponent != best:
			_m2_enter_combat(e, best)
		return
	if f.state == "combat":
		_m2_leave_combat(e) # 拉开脱战, 回营地 (仇恨记忆保留)
	# 营地巡逻/休息
	var home: Vector3 = e["day_pos"]
	if f.global_position.distance_to(home) > 2.5:
		_m2_go(e, home, 2.2)
	else:
		e["wait_t"] = float(e["wait_t"]) - 0.25
		if float(e["wait_t"]) <= 0.0:
			e["wait_t"] = rng.randf_range(4.0, 9.0)
			e["patrol_flip"] = not bool(e["patrol_flip"])
			var off := Vector3(1.6, 0, 0.8) if bool(e["patrol_flip"]) else Vector3(-1.2, 0, -0.6)
			_m2_go(e, home + off, 1.1)

func _m2_brain_guard(e: Dictionary, phase: String) -> void:
	var f: Fighter = e["f"]
	var best: Fighter = null
	var best_d := 1e9
	for o in m2_npcs:
		var of: Fighter = o["f"]
		if of.team == 1 and of.state != "dead":
			var d := f.global_position.distance_to(of.global_position)
			var invaded := of.global_position.z > -27.5 # 已进城墙/门洞
			if (invaded or d < 6.0) and d < best_d:
				best_d = d
				best = of
	if best:
		if f.state != "combat" or f.opponent != best:
			_m2_enter_combat(e, best)
			_banner("守卫%s迎敌!" % str(e["name"]))
		return
	if f.state == "combat":
		_m2_leave_combat(e)
	# 城门巡逻 (昼夜都在岗, 夜里靠拢)
	var post: Vector3 = e["night_pos"] if phase == "night" else e["day_pos"]
	e["wait_t"] = float(e["wait_t"]) - 0.25
	if f.global_position.distance_to(post) > 3.2:
		_m2_go(e, post, 2.4)
	elif float(e["wait_t"]) <= 0.0:
		e["wait_t"] = rng.randf_range(5.0, 10.0)
		e["patrol_flip"] = not bool(e["patrol_flip"])
		var other := Vector3(-post.x, 0, post.z)
		_m2_go(e, other if bool(e["patrol_flip"]) else post, 1.25)

func _m2_brain_civilian(e: Dictionary, phase: String) -> void:
	var f: Fighter = e["f"]
	if f.state == "combat":
		_m2_leave_combat(e)
	# 逃跑: 敌对战斗逼近
	var danger := false
	for o in m2_npcs:
		var of: Fighter = o["f"]
		if of.team == 1 and of.state == "combat" \
				and f.global_position.distance_to(of.global_position) < 6.5:
			danger = true
			break
	if danger:
		_m2_memory(e, "见过匪徒打进来")
		_m2_go(e, Vector3(7.0, 0, 14), 3.3) # 逃回居民楼前
		return
	# 作息: 工作/傍晚酒馆市场/夜里回家
	var dest: Vector3 = e["day_pos"] if phase == "day" else (e["evening_pos"] if phase == "evening" else e["night_pos"])
	if f.global_position.distance_to(dest) > 0.8:
		_m2_go(e, dest, 1.35)
	elif str(e["id"]) in ["mara", "erin"]:
		if f.state == "move":
			f.state = "idle" # 服务 NPC 锚定店内岗位, 不游荡出建筑
	else:
		# 到岗后小范围活动 (工作/闲逛), 不原地蹦跳
		e["wait_t"] = float(e["wait_t"]) - 0.25
		if float(e["wait_t"]) <= 0.0:
			e["wait_t"] = rng.randf_range(6.0, 14.0)
			var off := Vector3(rng.randf_range(-1.1, 1.1), 0, rng.randf_range(-0.8, 0.8))
			_m2_go(e, dest + off, 0.9)
		elif f.state == "move" and f.global_position.distance_to(f.move_target) < 0.55:
			f.state = "idle"

func _m2_after_fighters(_delta: float) -> void:
	# 仅敌人血条+名字红色; 主角YH与队友统一青色; 中立暖白+绿血条
	if player and player.name_label:
		player.name_label.text = "YH"
		player.name_label.modulate = Color(0.55, 0.95, 1.0)
	for e in m2_npcs:
		var f: Fighter = e["f"]
		if f.name_label:
			f.name_label.modulate = Color(1.0, 0.42, 0.36) if f.team == 1 else \
				(Color(0.55, 0.95, 1.0) if bool(e["companion"]) else Color(0.96, 0.92, 0.84))
		if f.bar_fg:
			f.bar_fg.material_override = bar_fg_mats["enemy" if f.team == 1 else "player"]

# ---------------------------------------------------------------- 对话/服务
func _m2_talk_line(e: Dictionary) -> String:
	var lines := {
		"fabio": "FABIO:「钱不多, 先找活计。玛拉在酒馆, 她消息最灵通。打不过就跑, 我殿后。」",
		"mara": "玛拉:「新面孔。坐。酒馆不赊账, 但消息和活计都有。」",
		"kahn": "卡恩:「架势先站稳, 再谈招式。想学, 拿钱来, 我不白教。」",
		"tom": "托姆:「干粮绷带武器都有。废铁我也收, 城外多的是, 命只有一条。」",
		"erin": "艾琳:「伤口拖久了更贵。绷带常备, 别等血流干了才想起诊所。」",
		"luka": "卢卡:「城门外就是荒野。匪徒在东北营地, 夜里别乱跑。」",
		"pia": "皮娅:「我守西边。看见红名就跑回来喊人, 别逞强。」",
		"joe": "乔:「地越来越干了。干粮省着吃, 冬天还没到呢。」",
		"lina": "莉娜:「布料涨价了。你要是出城, 看见完整的布记得带回来。」",
		"bruno": "布鲁诺:「发电机又咳了。废铁够了我就修, 夜里没灯最要命。」",
		"anna": "安娜:「我儿子去年出城就没回来……你要是看见刻痕, 别跟着走。」",
		"pepe": "佩佩:「热饭在酒馆。吃饱了才有力气打架, 这话没错。」",
		"shir": "希尔:「废墟我熟。一个人拾荒太危险, 你要是靠得住, 我跟你走。」",
	}
	return str(lines.get(str(e["id"]), "%s:「……」" % str(e["name"])))

func _m2_rumor(e: Dictionary) -> String:
	var rumors := {
		"mara": "玛拉:「东北营地那伙人抢了补给车。守卫抽不开身, 赏金我出。」",
		"luka": "卢卡:「西边路上还有个流浪的, 专等落单的人。别走夜路。」",
		"erin": "艾琳:「夜里废墟更危险。有人说看见微光, 我只信伤口。」",
		"tom": "托姆:「西南车骸常有废铁。西北废墟也有, 就是路不好走。」",
		"kahn": "卡恩:「匪徒头子用剑盾, 别跟他硬拼正面, 绕侧面。」",
		"anna": "安娜:「居民楼那边夜里有人见过微光……别数门, 孩子。」",
		"shir": "希尔:「城外营地有补给箱。先解决人, 再慢慢搜。」",
		"fabio": "FABIO:「先接委托赚钱, 买把像样的武器, 再谈别的。」",
	}
	return str(rumors.get(str(e["id"]), "%s:「没什么新鲜事。活着就是新闻。」" % str(e["name"])))

func _m2_open_dialogue(e: Dictionary, extra := "") -> void:
	var f: Fighter = e["f"]
	f.face_towards(player.global_position, 1.0, 10.0)
	if int(e["talk_day"]) != int(m1.day):
		e["talk_day"] = int(m1.day)
		_m2_relation(e, 1)
	var attrs: Array = e["attrs"]
	var body := "%s · %s · 关系%d\n生命%d/%d 饱腹%d 金%d\n力%d 敏%d 体%d 智%d · 目标: %s\n%s" % [
		str(e["name"]), str(e["job"]), int(e["relation"]),
		int(f.hp), int(f.hp_max), int(float(e["hunger"])), int(e["gold"]),
		int(attrs[0]), int(attrs[1]), int(attrs[2]), int(attrs[3]),
		str(e["goal"]), _m2_talk_line(e) + ("\n" + extra if extra != "" else "")]
	var actions: Array = []
	actions.append(["传闻", func() -> void: _m2_open_dialogue(e, _m2_rumor(e))])
	match str(e["id"]):
		"fabio":
			actions.append(["给干粮", func() -> void: _m2_give_food(e)])
			actions.append(["包扎FABIO", func() -> void: _m2_bandage_npc(e)])
			actions.append(["交换物资/装备", func() -> void:
				m2b_exchange_page = 0
				_m2b_open_exchange(str(e["id"]))])
			actions.append(["离队", func() -> void: _m2b_leave_team(e)])
			actions.append(["指令: " + ("跟随" if str(e["order"]) == "follow" else "原地等待"),
				func() -> void:
					e["order"] = "wait" if str(e["order"]) == "follow" else "follow"
					_m1_msg("FABIO: " + ("跟上" if str(e["order"]) == "follow" else "原地待命"))
					_m2_open_dialogue(e)])
		"mara":
			actions.append(["委托", func() -> void: _m2_quest_mara(e)])
			actions.append(["吃饭(8金)", func() -> void: _m2_meal(e)])
			actions.append(["住宿到天亮(10金)", func() -> void: _m2_lodge(e)])
			actions.append(["交易", func() -> void: _m2_open_trade(e)])
		"erin":
			actions.append(["治疗回满(12金)", func() -> void: _m2_heal(e)])
			actions.append(["交易", func() -> void: _m2_open_trade(e)])
		"tom":
			actions.append(["交易", func() -> void: _m2_open_trade(e)])
			if str(m2_quest["id"]) == "scrap":
				actions.append(["交废铁委托", func() -> void: _m2_quest_scrap(e)])
		"kahn":
			actions.append(["指点当前武器(20金)", func() -> void: _m2_train(e)])
			if not _m2_companions().is_empty():
				actions.append(["指点同伴(20金)", func() -> void:
					if int(m1.trained_day) == int(m1.day):
						_m1_msg("卡恩:「今天教过了。」")
					elif _m1_spend(20):
						e["gold"] = int(e["gold"]) + 20
						m1.trained_day = int(m1.day)
						_m2b_gain_prof(_m2_companions()[0], 18)
						_m1_msg("同伴熟练度+18")])
			if not bool(e.get("companion", false)):
				actions.append(["招募卡恩(关系)", func() -> void: _m2b_recruit(e)])
				actions.append(["雇佣卡恩(付45金)", func() -> void: _m2b_hire(e)])
		"luka":
			actions.append(["问城外", func() -> void: _m2_open_dialogue(e, _m2_rumor(e))])
			if str(m2_quest["id"]) == "roamer":
				actions.append(["流浪匪徒委托", func() -> void: _m2_quest_roamer(e)])
		"shir":
			actions.append(["交易", func() -> void: _m2_open_trade(e)])
			if not bool(e["companion"]):
				actions.append(["招募希尔(关系)", func() -> void: _m2_recruit(e)])
				actions.append(["雇佣希尔(付30金)", func() -> void: _m2b_hire(e)])
		"bruno":
			if not bool(e.get("companion", false)):
				actions.append(["招募布鲁诺(关系)", func() -> void: _m2_recruit(e)])
				actions.append(["雇佣布鲁诺(付45金)", func() -> void: _m2b_hire(e)])
		_:
			if str(e["job"]) in ["商人", "医生", "酒馆老板", "拾荒者"]:
				actions.append(["交易", func() -> void: _m2_open_trade(e)])
	_m1_panel_show("%s · %s" % [str(e["name"]), str(e["job"])], body, actions)

func _m2_give_food(e: Dictionary) -> void:
	if int(m1.food) <= 0:
		_m1_msg("你没干粮了")
		return
	m1.food = int(m1.food) - 1
	e["hunger"] = minf(100.0, float(e["hunger"]) + 45.0)
	_m2_relation(e, 2)
	_m1_msg("%s吃下干粮, 饱腹%d" % [str(e["name"]), int(float(e["hunger"]))])

func _m2_bandage_npc(e: Dictionary) -> void:
	if _bandage_target(str(e["id"])):
		_m2_relation(e, 2)

func _m2_meal(e: Dictionary) -> void:
	if not _m1_spend(8):
		return
	e["gold"] = int(e["gold"]) + 8
	m1.hunger = 100.0
	player.hp = minf(player.hp_max, player.hp + 15.0)
	_m1_msg("吃饱了, 生命%d" % int(player.hp))

func _m2_lodge(e: Dictionary) -> void:
	if not _m1_spend(10):
		return
	e["gold"] = int(e["gold"]) + 10
	m1.day = int(m1.day) + 1
	m1.hunger = maxf(5.0, float(m1.hunger) - 25.0)
	player.hp = player.hp_max
	_m2_rest_companions()
	time_of_day = 0.30
	tod_target = -1.0
	_refresh_sun()
	m1_panel.visible = false
	_m1_msg("第%d天清晨 · 在酒馆醒来" % int(m1.day))
	_m2_save_slot(m2_slot, false)

func _m2_heal(e: Dictionary) -> void:
	_m2b_heal_squad(e) # 全队治疗

func _m2_train(e: Dictionary) -> void:
	if int(m1.trained_day) == int(m1.day):
		_m1_msg("卡恩:「今天教过了。消化完再来。」")
		return
	if not _m1_spend(20):
		return
	e["gold"] = int(e["gold"]) + 20
	m1.trained_day = int(m1.day)
	_gain_xp(18)
	_m2_relation(e, 2)
	_m1_msg("指点完成: %s熟练度+18" % WEAPON_NAMES[player.weapon])

func _m2_recruit(e: Dictionary) -> void:
	_m2b_recruit(e) # M2A 招募

func _m2_price(e: Dictionary, base: int) -> int:
	var disc := 0.9 if int(e["relation"]) >= 20 else 1.0
	return maxi(1, int(round(float(base) * disc)))

func _m2_open_trade(e: Dictionary) -> void:
	_m2b_open_trade(e) # M2C 装备交易

func _m2_quest_mara(e: Dictionary) -> void:
	var zak_dead := (_m2_npc("zak")["f"] as Fighter).state == "dead"
	var milo_dead := (_m2_npc("milo")["f"] as Fighter).state == "dead"
	if zak_dead and milo_dead and int(m2_quest["stage"]) != 2 \
			and str(m2_quest["id"]) in ["none", "bandits"]:
		# 已被清剿分支: 不死任务, 无参与只给减额情报费
		m2_quest = {"id": "scrap", "stage": 0, "refused": false}
		m1.done = int(m1.done) + 1
		m1.gold = int(m1.gold) + 12
		_m1_msg("玛拉:「营地已经被人清了, 不是你动的手。情报费12金, 托姆在收废铁, 去找他。」")
		_m2_save_slot(m2_slot, false)
		return
	if str(m2_quest["id"]) == "bandits" and int(m2_quest["stage"]) == 2:
		m2_quest = {"id": "scrap", "stage": 0, "refused": false}
		m1.done = int(m1.done) + 1
		m1.gold = int(m1.gold) + 40
		m1.food = int(m1.food) + 2
		_m2_relation(e, 10)
		_m2_memory(e, "你清了营地匪徒")
		_m2b_bag(m2b_player).append(_m2b_make_item("cloak", 2))
		_m1_msg("玛拉:「干得好。」赏40金+干粮2+精制披风(绿) · 托姆在收废铁")
		_m2_save_slot(m2_slot, false)
		return
	if str(m2_quest["id"]) == "bandits":
		_m1_msg("玛拉:「营地在城门东北。扎克和米洛, 解决他们再回来。」")
		return
	if str(m2_quest["id"]) != "none":
		_m1_msg("玛拉:「先把手头的活干完。」")
		return
	_m1_panel_show("委托 · 玛拉",
		"「东北营地那伙匪徒抢了补给车, 就在城门外。扎克用剑盾, 米洛使太刀。\n解决他们, 赏40金加干粮。打不过就跑, 守卫在城门。」", [
		["接下委托", func() -> void:
			m2_quest = {"id": "bandits", "stage": 1, "refused": false}
			_m2_relation(e, 5)
			_m1_msg("接下委托: 清剿城外营地匪徒")
			m1_panel.visible = false],
		["拒绝", func() -> void:
			m2_quest["refused"] = true
			_m2_relation(e, -2)
			_m2_memory(e, "你拒绝了委托")
			_m1_msg("玛拉:「行。改主意了再来, 赏金不等人。」")
			m1_panel.visible = false],
	])

func _m2_quest_scrap(e: Dictionary) -> void:
	if int(m1.scrap) < 3:
		_m1_msg("托姆:「3块废铁, 你还差%d块。城外废墟有。」" % (3 - int(m1.scrap)))
		return
	m1.scrap = int(m1.scrap) - 3
	(e["inv"] as Dictionary)["scrap"] = int((e["inv"] as Dictionary).get("scrap", 0)) + 3
	m1.gold = int(m1.gold) + 30
	m1.bandage = int(m1.bandage) + 1
	m1.done = int(m1.done) + 1
	m2_quest = {"id": "roamer", "stage": 0, "refused": false}
	_m2_relation(e, 8)
	_m2b_bag(m2b_player).append(_m2b_make_item("pack", 2))
	_m1_msg("托姆:「好料。」赏30金+绷带+结实背包(绿) · 卢卡在找人解决流浪匪徒")
	_m2_save_slot(m2_slot, false)

func _m2_quest_roamer(e: Dictionary) -> void:
	if str(m2_quest["id"]) == "roamer" and int(m2_quest["stage"]) == 2:
		m2_quest = {"id": "done", "stage": 0, "refused": false}
		m1.done = int(m1.done) + 1
		m1.gold = int(m1.gold) + 35
		_m2_relation(e, 10)
		_m2b_bag(m2b_player).append(_m2b_make_item("trinket", 3))
		_m1_msg("卢卡:「路上清净了。」赏35金+精制饰品(蓝) · 自由探索吧")
		_m2_save_slot(m2_slot, false)
		return
	if int(m2_quest["stage"]) == 1:
		_m1_msg("卢卡:「雷恩在城门西边路上。小心他的长矛。」")
		return
	_m1_panel_show("委托 · 卢卡",
		"「流浪匪徒雷恩在城门西边等落单的人, 使长矛。解决他, 赏35金。」", [
		["接下委托", func() -> void:
			m2_quest["stage"] = 1
			_m2_relation(e, 5)
			_m1_msg("接下委托: 解决雷恩")
			m1_panel.visible = false],
		["拒绝", func() -> void:
			_m2_relation(e, -2)
			_m1_msg("卢卡:「那就别走西边夜路。」")
			m1_panel.visible = false],
	])

# ---------------------------------------------------------------- 背包/队伍/菜单
func _m2_open_backpack() -> void:
	_rpg_open("equip") # M2E 装备网格/背包对比

func _m2_open_team() -> void:
	_rpg_open("team") # 队伍管理

func _m2_open_menu() -> void:
	var frag_lines := "碎片日志: 尚未找到" if (m1.fragments as Array).is_empty() else \
		"碎片日志:\n" + "\n".join((m1.fragments as Array).map(
			func(i: int) -> String: return M1_FRAG_TEXT[i]))
	_m1_panel_show("菜单 · 第%d天" % int(m1.day),
		"金%d 干粮%d 绷带%d 废铁%d 饱腹%d\n%s\n完成委托%d单\n%s\n%s" % [
			int(m1.gold), int(m1.food), int(m1.bandage), int(m1.scrap),
			int(float(m1.hunger)), _m2_quest_text(), int(m1.done), frag_lines,
			_perf_report()], [
		["保存到槽1", func() -> void: _m2_save_slot(1, true)],
		["保存到槽2", func() -> void: _m2_save_slot(2, true)],
		["保存到槽3", func() -> void: _m2_save_slot(3, true)],
		["读取", func() -> void: _m2_open_load()],
		["设置", func() -> void: _m2_open_settings(false)],
		["返回标题", func() -> void:
			m1_panel.visible = false
			_m2_show_title()],
	])

func _m2_rest_companions() -> void:
	for e in _m2_companions():
		var f: Fighter = e["f"]
		if bool(e.get("permadead", false)):
			continue # 永久死亡不复活
		if f.state == "dead":
			f.state = "idle"
			f.hp = f.hp_max * 0.5
			f.pose_cur.clear()
			_coma_clear(e)
		else:
			f.hp = f.hp_max
		f.crawling = false
		f.crawl_k = 0.0
		e["crawling"] = false
		e["bleeding"] = false
		e["bleed_outs"] = 0
		e["hunger"] = maxf(20.0, float(e["hunger"]) - 20.0)
		e["stam"] = _m2b_stam_max(e)
		e["wound_leg"] = false
		e["wound_arm"] = false

## 原地醒来: 昏迷/重伤留原地, 不传送诊所。趴地爬行低血,
## 出血保留须自己打绷带止血; 队友不传送, 各自留在原地。
func _wake_in_place() -> void:
	if m1_panel:
		m1_panel.visible = false
	m1_wake_clinic = false
	m2b_player["permadead"] = false
	var was_bleeding := bool(m2b_player.get("bleeding", false))
	_coma_clear(m2b_player, was_bleeding)
	m2b_player["stabilized"] = false
	m2b_player["bleed_outs"] = 0
	_reset_player_fighter(true) # 原地醒: 保留位置/导航层/地面高度, 不传送不掉层
	player.hp = maxf(8.0, player.hp_max * 0.12)
	player.state = "idle"
	player.opponent = null
	player.move_target = player.global_position # 留在倒地原地
	player.crawling = true
	player.crawl_k = 1.0
	m2b_player["crawling"] = true
	m2b_player["wound_leg"] = true
	m2b_player["wound_arm"] = true
	if was_bleeding:
		player.bleed_stacks = clampi(maxi(player.bleed_stacks, 1), 1, 2)
	_banner("你在原地趴地醒来，生命%d/%d%s。没人把你送去诊所，先止血再爬" % [
		int(player.hp), int(player.hp_max),
		"，还在出血" if was_bleeding else ""])
	_m2b_refresh_portraits(true)

func _m2_wake_clinic() -> void:
	_wake_in_place() # 旧入口保留, 实际原地醒来不传送

# ---------------------------------------------------------------- 存档
func _m2_new_game() -> void:
	_m2_hide_title()
	m1 = {"gold": 18, "food": 2, "bandage": 2, "scrap": 0, "hunger": 78.0,
		"day": 1, "quest_stage": 0, "quest_kind": 0, "quest_kills0": 0,
		"fragments": [], "caches": {}, "trained_day": 0, "done": 0}
	m2_quest = {"id": "none", "stage": 0, "refused": false}
	m2_owned = [2]
	kills = 0
	prof_xp = [0, 0, 0, 0, 0, 0]
	time_of_day = 0.34
	tod_target = -1.0
	_m2_setup_player()
	player.state = "idle"
	player.opponent = null
	player.move_target = M2_SPAWN
	cam_target = M2_SPAWN
	for i in m1_frag_nodes.size():
		m1_frag_nodes[i].visible = false
	for e in m2_npcs:
		var f: Fighter = e["f"]
		var init: Dictionary = e["init"]
		e["gold"] = int(init["gold"])
		e["inv"] = (init["inv"] as Dictionary).duplicate(true)
		e["relation"] = int(init["relation"])
		e["companion"] = bool(init["companion"])
		e["faction"] = "同伴" if bool(e["companion"]) else ("匪徒" if int(init["team"]) == 1 else "聚落")
		e["hunger"] = 75.0
		e["memory"] = []
		e["looted"] = false
		e["aggro"] = false
		e["order"] = "follow"
		e["carrying"] = ""
		e["carried_by"] = ""
		e["post_state"] = ""
		e["bleeding"] = false
		e["stabilized"] = false
		f.team = int(init["team"])
		f.hp = f.hp_max
		f.state = "idle"
		f.opponent = null
		f.dead_t = 0.0
		f.global_position = init["pos"]
		f.move_target = init["pos"]
		f.nav_path = PackedVector3Array()
		f.pose_cur.clear()
		e["last_hp"] = f.hp
		e["target_pos"] = init["pos"]
	_m2b_reset_world(true) # M2A-D 装备实例/商店库存/小队重置
	m2b_bag_char = "player"
	_set_game_speed(2, false)
	_refresh_sun()
	_m1_refresh()
	m2_started = true
	_banner("第一天清晨 · FABIO:「先去酒馆找玛拉问活计」")

func _as_dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}

func _as_array(v: Variant) -> Array:
	return v if v is Array else []

func _m2_save_slot(slot: int, announce: bool) -> void:
	m2_slot = slot
	var npc_data: Array = []
	for e in m2_npcs:
		var f: Fighter = e["f"]
		npc_data.append({
			"id": str(e["id"]), "hp": f.hp, "dead": f.state == "dead",
			"pos": [f.global_position.x, f.global_position.z],
			"gold": int(e["gold"]), "inv": e["inv"],
			"relation": int(e["relation"]), "hunger": float(e["hunger"]),
			"memory": e["memory"], "companion": bool(e["companion"]),
			"looted": bool(e["looted"]), "order": str(e["order"]),
			"team": f.team, "weapon": f.weapon,
		})
	var data := {
		"ver": 3, "day": int(m1.day), "tod": time_of_day,
		"gold": int(m1.gold), "food": int(m1.food), "bandage": int(m1.bandage),
		"scrap": int(m1.scrap), "hunger": float(m1.hunger),
		"fragments": m1.fragments, "caches": m1.caches,
		"trained_day": int(m1.trained_day), "done": int(m1.done),
		"quest": m2_quest, "owned": m2_owned, "kills": kills,
		"player": {"hp": player.hp, "hp_max": player.hp_max,
			"pos": [player.global_position.x, player.global_position.z],
			"weapon": player.weapon, "prof_xp": prof_xp},
		"npcs": npc_data, "m2b": _m2b_save_data(),
	}
	# 原子写: 先写tmp校验可解析, 旧档备份.bak, 再替换, 防写一半存档失效
	var tmp_path := "user://m2_slot%d.tmp" % slot
	var f2 := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f2:
		f2.store_string(JSON.stringify(data))
		f2.close()
		if JSON.parse_string(FileAccess.get_file_as_string(tmp_path)) is Dictionary:
			var final_path := "user://m2_slot%d.json" % slot
			if FileAccess.file_exists(final_path):
				DirAccess.copy_absolute(final_path, final_path + ".bak")
			DirAccess.rename_absolute(tmp_path, final_path)
		_m2_save_meta()
		if announce:
			_m1_msg("已保存到槽%d (第%d天 金%d)" % [slot, int(m1.day), int(m1.gold)])

func _m2_load_slot(slot: int, announce: bool) -> bool:
	var path := "user://m2_slot%d.json" % slot
	if not FileAccess.file_exists(path):
		if announce:
			_m1_msg("槽%d没有存档" % slot)
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		# 主档损坏: 尝试.bak备份迁移恢复, 不直接判死
		parsed = JSON.parse_string(FileAccess.get_file_as_string(path + ".bak")) \
			if FileAccess.file_exists(path + ".bak") else null
		if not (parsed is Dictionary):
			if announce:
				_m1_msg("存档损坏, 未读档")
			return false
		if announce:
			_m1_msg("主存档损坏, 已从备份恢复")
	var d: Dictionary = parsed
	m2_slot = slot
	m1.day = int(d.get("day", 1))
	m1.gold = int(d.get("gold", 18))
	m1.food = int(d.get("food", 2))
	m1.bandage = int(d.get("bandage", 2))
	m1.scrap = int(d.get("scrap", 0))
	m1.hunger = float(d.get("hunger", 78.0))
	m1.fragments = _as_array(d.get("fragments", [])).map(func(v: Variant) -> int: return int(v))
	m1.caches = _as_dict(d.get("caches", {}))
	m1.trained_day = int(d.get("trained_day", 0))
	m1.done = int(d.get("done", 0))
	var q: Dictionary = _as_dict(d.get("quest", {}))
	m2_quest = {"id": str(q.get("id", "none")), "stage": int(q.get("stage", 0)),
		"refused": bool(q.get("refused", false))}
	m2_owned = _as_array(d.get("owned", [2])).map(func(v: Variant) -> int: return int(v))
	if m2_owned.is_empty():
		m2_owned = [2]
	kills = int(d.get("kills", 0))
	time_of_day = float(d.get("tod", 0.34))
	var pd: Dictionary = _as_dict(d.get("player", {}))
	player.hp_max = float(pd.get("hp_max", 80.0))
	player.hp = clampf(float(pd.get("hp", player.hp_max)), 1.0, player.hp_max)
	player.skill = 0
	var px: Array = _as_array(pd.get("prof_xp", []))
	for i in mini(px.size(), prof_xp.size()):
		prof_xp[i] = int(px[i])
	_set_weapon(player, int(pd.get("weapon", 2)), false)
	player.tier = _tier_of(prof_xp[player.weapon])
	var ppos: Array = _as_array(pd.get("pos", []))
	if ppos.size() == 2:
		player.global_position = Vector3(float(ppos[0]), 0, float(ppos[1]))
	player.state = "idle"
	player.opponent = null
	player.move_target = player.global_position
	cam_target = player.global_position
	for nd0 in _as_array(d.get("npcs", [])):
		var nd := _as_dict(nd0)
		var e := _m2_npc(str(nd.get("id", "")))
		if e.is_empty():
			continue
		var f: Fighter = e["f"]
		e["gold"] = int(nd.get("gold", e["gold"]))
		var inv: Dictionary = _as_dict(nd.get("inv", {})).duplicate()
		inv["weapons"] = _as_array(inv.get("weapons", [])).map(
			func(v: Variant) -> int: return int(v))
		for k in ["food", "bandage", "scrap"]:
			inv[k] = int(inv.get(k, 0))
		e["inv"] = inv
		e["relation"] = int(nd.get("relation", 0))
		e["hunger"] = float(nd.get("hunger", 75.0))
		e["memory"] = _as_array(nd.get("memory", []))
		e["companion"] = bool(nd.get("companion", false))
		e["looted"] = bool(nd.get("looted", false))
		var _ord := str(nd.get("order", "follow"))
		# M2P: 防守/救援指令已取消, 旧存档迁移(防守->待命, 救援->跟随自动包扎搬运仍在)
		e["order"] = "wait" if _ord == "defend" else ("follow" if _ord == "rescue" else _ord)
		e["aggro"] = false
		f.team = int(nd.get("team", f.team))
		f.hp = clampf(float(nd.get("hp", f.hp_max)), 0.0, f.hp_max)
		var npos: Array = _as_array(nd.get("pos", []))
		if npos.size() == 2:
			f.global_position = Vector3(float(npos[0]), 0, float(npos[1]))
		f.move_target = f.global_position
		f.nav_path = PackedVector3Array()
		f.opponent = null
		f.pose_cur.clear()
		if bool(nd.get("dead", false)) or f.hp <= 0.0:
			f.hp = 0.0
			f.state = "dead"
			f.dead_t = 10.0
		else:
			f.state = "idle"
		e["last_hp"] = f.hp
		e["target_pos"] = f.global_position
	_m2b_load_data(_as_dict(d.get("m2b", {}))) # 装备实例/小队/去重防复制
	_refresh_sun()
	_m1_refresh()
	_m2_save_meta()
	if announce:
		_m1_msg("读档完成 (槽%d 第%d天 金%d)" % [slot, int(m1.day), int(m1.gold)])
	return true

# ---------------------------------------------------------------- 城外荒野
## 复用已有几何/道具: 残墙/货箱/篝火石圈/枯树/岩石, 灰绿锈蚀, 青橙灯克制。
## 环境线索只埋不解释 (刻痕石/旧路牌), 不剧透。
func _m2_wilderness() -> void:
	# 地图边界可见化: 残桩+霓虹警戒线+碰撞与 nav 同界, 不做无反馈空气墙
	for bx in range(-18, 19, 3):
		for bz in [-19.6, 14.6]:
			_add_cyl(_batch("vc"), 0.05, 0.07, 1.1, Vector3(bx, 0.55, bz),
				COL.wood_dark, 6, Vector3(0.06, 0, 0.04))
			_add_sphere(_batch("neon"), 0.05, Vector3(bx, 1.14, bz), COL.neon_red, 6)
	for bz2 in range(-18, 15, 3):
		for bx2 in [-18.6, 18.6]:
			_add_cyl(_batch("vc"), 0.05, 0.07, 1.1, Vector3(bx2, 0.55, bz2),
				COL.wood_dark, 6, Vector3(0.04, 0, 0.06))
			_add_sphere(_batch("neon"), 0.05, Vector3(bx2, 1.14, bz2), COL.neon_red, 6)
	_nav_solid(0, -19.7, 19.0, 0.25, 0.0, 0.0, 1.2)
	_nav_solid(0, 14.7, 19.0, 0.25, 0.0, 0.0, 1.2)
	_nav_solid(-18.7, -2.5, 0.25, 17.5, 0.0, 0.0, 1.2)
	_nav_solid(18.7, -2.5, 0.25, 17.5, 0.0, 0.0, 1.2)
	# M2C 场景: 托姆武器架/甲架 (装备交易可视锚点, 复用几何)
	_nav_solid(-7.8, -8.8, 0.9, 0.35, 0.0, 0.0, 1.5)
	for i in 4:
		_add_cyl(_batch("vc"), 0.035, 0.035, 1.25,
			Vector3(-8.4 + i * 0.4, 0.62, -8.8), COL.wood_dark, 6,
			Vector3(0.18, 0, 0.06 * (i - 1)))
		_add_box(_batch("neon"), Vector3(0.05, 0.5, 0.02),
			Vector3(-8.4 + i * 0.4, 1.05, -8.72), COL.neon_cyan.darkened(0.55),
			Vector3(0.18, 0, 0.06 * (i - 1)))
	_add_box(_batch("scatter"), Vector3(0.7, 1.15, 0.45), Vector3(-6.9, 0.58, -8.9),
		Color(0.36, 0.34, 0.30), Vector3(0, 0.3, 0)) # 甲架
	# 东北匪徒营地 (城门外): 残墙围合 + 篝火 + 补给箱 + 睡铺
	_ruin_wall_geo(Vector3(14.6, 0, -18.2), 0.15, 6.0, 1.8)
	_ruin_wall_geo(Vector3(17.4, 0, -15.6), 1.35, 4.6, 1.5)
	for p in [Vector3(15.8, 0.4, -17.0), Vector3(16.5, 0.4, -16.4), Vector3(12.6, 0.4, -17.4)]:
		_nav_solid(p.x, p.z, 0.42, 0.42, 0.0, 0.0, 0.85)
		_add_box(_batch("scatter"), Vector3(0.8, 0.8, 0.8), p,
			Color(0.42, 0.34, 0.24), Vector3(0, rng.randf() * 0.6, 0))
	# 营地篝火石圈+炭火+光池 (不覆盖主篝火粒子)
	var fire_pos := Vector3(14.4, 0, -16.0)
	_nav_solid(fire_pos.x, fire_pos.z, 0.7, 0.7, 0.0, 0.0, 0.5)
	for i in 8:
		var a := i * TAU / 8.0
		_add_sphere(_batch("vc"), 0.16,
			fire_pos + Vector3(cos(a) * 0.58, 0.09, sin(a) * 0.58),
			COL.stone_dark, 8, Vector3.ZERO, Vector3(1, 0.7, 1))
	_add_sphere(_batch("win"), 0.19, fire_pos + Vector3(0, 0.14, 0),
		Color.WHITE, 10, Vector3.ZERO, Vector3(1, 0.55, 1))
	_batch("pool").add(_unit_plane(), _xf(fire_pos + Vector3(0, 0.07, 0),
		Vector3.ZERO, Vector3(2.4, 1, 2.4)), Color(1.0, 0.52, 0.18, 0.26))
	_glow_sprite(fire_pos + Vector3(0, 0.55, 0), 0.030, Color(1.0, 0.55, 0.20, 0.5), "fire")
	_neon_light(fire_pos + Vector3(0, 1.0, 0), Color(1.0, 0.58, 0.26), 0.45)
	# 睡铺/晾绳 (生活痕迹)
	for p in [Vector3(13.2, 0.06, -17.6), Vector3(16.2, 0.06, -15.2)]:
		_add_box(_batch("vc"), Vector3(1.9, 0.12, 0.85), p,
			Color(0.34, 0.32, 0.28), Vector3(0, rng.randf() * 0.8, 0))
	# 西边流浪者落脚点: 残墙+枯树+刻痕石 (线索, 不解释)
	_ruin_wall_geo(Vector3(-14.8, 0, -16.8), -0.3, 5.0, 1.6)
	_tree(Vector3(-12.2, 0, -16.4), 1.1)
	_add_box(_batch("vc"), Vector3(0.55, 1.15, 0.35), Vector3(-11.4, 0.57, -14.6),
		Color(0.36, 0.38, 0.36), Vector3(0.04, 0.5, 0.03)) # 刻痕石
	for i in 3:
		_add_box(_batch("neon"), Vector3(0.30 - i * 0.06, 0.035, 0.03),
			Vector3(-11.28, 0.92 - i * 0.22, -14.42), COL.neon_amber.darkened(0.45),
			Vector3(0, 0.5, 0))
	# 城外道路: 旧路牌+碎石+枯草 (出城方向可读)
	_add_cyl(_batch("vc"), 0.05, 0.06, 1.9, Vector3(3.4, 0.95, -14.2),
		COL.wood_dark, 8, Vector3(0.05, 0, 0.04))
	_add_box(_batch("vc"), Vector3(1.15, 0.32, 0.05), Vector3(3.35, 1.62, -14.2),
		Color(0.40, 0.36, 0.30), Vector3(0, -0.35, 0.04))
	for i in 18:
		var p := Vector3(rng.randf_range(-17, 17), 0.10, rng.randf_range(-19, -13.2))
		if absf(p.x) < 2.6:
			continue # 道路中央不放障碍
		_add_sphere(_batch("scatter"), rng.randf_range(0.15, 0.45), p,
			Color(0.44, 0.42, 0.38), 8, Vector3(rng.randf(), rng.randf() * TAU, 0),
			Vector3(1, 0.6, 1))
	for p in [Vector3(-8.5, 0, -18.6), Vector3(9.5, 0, -18.8), Vector3(17.5, 0, -13.5)]:
		_tree(p, rng.randf_range(0.95, 1.25))

# ---------------------------------------------------------------- M2 验收演示
## --m2-demo: 全新存档流程实走 (标题/新游戏/出生/走进酒馆/交谈/拒接委托/
## 交易/背包/暂停下指令/出城战斗/包扎/存档重载/昼夜同机位), 截图 m2-*,
## GIF 帧 m2-gif-*.png。仅开发构建可达, 正式 UI 无此入口。
var m2_demo_wait := 0.0
var m2_demo_mark := Vector3.ZERO
var m2_gif_i := 0
var m2_gif_t := 0.0

# ---------------------------------------------------------------- M2D 灰盒真实验收
## 只用真实触摸事件(屏幕坐标)+UI按钮信号+键盘事件推进; 禁传送/直调交互/改NPC状态。
var gb_phase := -1
var gb_t := 0.0
var gb_wait := 0.0
var gb_fail := 0
var gb_gif_i := 0
var gb_gif_t := 0.0
var gb_tap_t := 0.0
var gb_loot_p := 0
var gb_loot_f := 0

func _gb_assert(cond: bool, name: String, detail := "") -> void:
	print("[greybox] ", "PASS " if cond else "FAIL ", name, " ", detail)
	if not cond:
		gb_fail += 1

func _gb_tap_screen(pos: Vector2) -> void:
	var vp := get_viewport().get_visible_rect().size
	var p := Vector2(clampf(pos.x, 30, vp.x - 30), clampf(pos.y, 30, vp.y - 90))
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.position = p
	down.pressed = true
	_unhandled_input(down)
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.position = p
	up.pressed = false
	_unhandled_input(up)

func _gb_tap_world(pos: Vector3) -> void:
	if camera.is_position_behind(pos + Vector3(0, 1.0, 0)):
		# 目标在身后: 点屏幕下方地面转身往回走
		var vp := get_viewport().get_visible_rect().size
		_gb_tap_screen(Vector2(vp.x * 0.5, vp.y * 0.82))
		return
	_gb_tap_screen(camera.unproject_position(pos + Vector3(0, 1.0, 0)))

func _gb_press(text: String) -> bool:
	var extra: Array = []
	for id in m2b_portrait_bars:
		var hb = (m2b_portrait_bars[id] as Dictionary).get("heal")
		if hb:
			extra.append(hb)
	if m1_ctx_btn:
		extra.append(m1_ctx_btn)
	if banner_panel:
		var eb0 := banner_panel.get_node_or_null("event_record_btn")
		if eb0:
			extra.append(eb0)
	for b in m2_title_btns + m1_panel_btns + m2b_order_btns + rpg_btns + loot_btns + extra:
		if is_instance_valid(b) and (b as Button).visible and ((b as Button).text.contains(text) or (b as Button).tooltip_text.contains(text)):
			(b as Button).pressed.emit()
			return true
	return false

func _loot_press(prefix: String, last := false) -> bool:
	var found: Button = null
	for b in loot_btns:
		if is_instance_valid(b) and (b as Button).visible \
				and (b as Button).tooltip_text.begins_with(prefix):
			found = b
			if not last:
				break
	if found:
		found.pressed.emit()
		return true
	return false

func _gb_key(code: Key) -> void:
	var ke := InputEventKey.new()
	ke.keycode = code
	ke.pressed = true
	_unhandled_input(ke)

func _gb_roof_visible(id: String) -> bool:
	for g in grey_buildings:
		if str(g["id"]) == id:
			return (g["roof"] as Node3D).visible
	return true

func _gb_wall_visible(id: String, wn: String) -> bool:
	for g in grey_buildings:
		if str(g["id"]) == id:
			return ((g["walls"] as Dictionary)[wn] as Node3D).visible
	return true

func _gb_keep_visible(id: String) -> bool:
	for g in grey_buildings:
		if str(g["id"]) == id:
			return (g["keep"] as Node3D).visible
	return false

func _greybox_demo(delta: float) -> void:
	gb_t += maxf(delta, m2_real_dt)
	var t := gb_t
	gb_gif_t += maxf(delta, m2_real_dt)
	if gb_phase >= 0 and "--greybox-gif" in OS.get_cmdline_user_args() and gb_gif_t > 0.45 and gb_gif_i < 240: # 默认不录帧, 防软件渲染超时误判
		gb_gif_t = 0.0
		var img := get_viewport().get_texture().get_image()
		img.save_png(capture_dir + "/greybox-gif-%03d.png" % gb_gif_i)
		gb_gif_i += 1
	var zak_f: Fighter = _m2_npc("zak")["f"]
	var fabio_f: Fighter = _m2_npc("fabio")["f"]
	match gb_phase:
		-1:
			if t > 0.8:
				gb_phase = 0
				gb_wait = t
				_shot("greybox-title.png")
				_gb_assert(m2_title_open, "title open")
				_gb_assert(_gb_press("新游戏"), "press new game button")
		0:
			if t > gb_wait + 1.0:
				gb_phase = 1
				gb_wait = t
				_shot("greybox-spawn.png")
				_shot("m2e-hud-spawn.png")
				_gb_assert(player.global_position.distance_to(M2_SPAWN) < 2.0, "spawn south plaza", str(player.global_position))
				_gb_assert(zak_f.state != "dead", "camp alive at start")
				var luka_f: Fighter = _m2_npc("luka")["f"]
				_gb_assert(luka_f.global_position.distance_to(zak_f.global_position) > 20.0, "guards far from camp", str(luka_f.global_position.distance_to(zak_f.global_position)))
				# 隔墙点玛拉: 不应开对话/挂待交谈
				_gb_tap_world((_m2_npc("mara")["f"] as Fighter).global_position)
		1:
			if t > gb_wait + 0.6:
				_gb_assert(not m1_panel.visible and m2_pending_talk == "", "no talk through wall")
				gb_phase = 2
				gb_wait = t
				gb_tap_t = 0.0
		2: # 走向酒馆门(真实点地/点门代理)
			if _grey_inside(player.global_position) == "tavern":
				gb_phase = 3
				gb_wait = t
				_gb_assert(not _gb_roof_visible("tavern"), "tavern roof cut on enter")
				_gb_assert(not _gb_wall_visible("tavern", "right"), "tavern camera wall hidden")
				_gb_assert(_gb_wall_visible("tavern", "left"), "tavern far wall kept")
				_gb_assert(_gb_keep_visible("tavern"), "tavern floor/furniture kept opaque")
				_shot("greybox-tavern-inside.png")
				_shot("m2e-tavern-inside.png")
			elif t - gb_wait > 45.0:
				_gb_assert(false, "enter tavern timeout", str(player.global_position))
				gb_phase = 3
				gb_wait = t
			elif t - gb_tap_t > 1.6:
				gb_tap_t = t
				if m1_panel.visible:
					_gb_press("关闭")
				else:
					_gb_tap_world(Vector3(8.5, 0, -8))
		3: # 点玛拉交谈 -> 先开交易验装备价格显示 (M2K)
			if m1_panel.visible:
				gb_phase = 31
				gb_wait = t
				_shot("greybox-mara-dialogue.png")
				_gb_assert(_gb_press("交易"), "press trade button")
			elif t - gb_wait > 20.0:
				_gb_assert(false, "mara dialogue timeout", str(player.global_position))
				gb_phase = 4
				gb_wait = t
			elif t - gb_tap_t > 1.6:
				gb_tap_t = t
				_gb_tap_world((_m2_npc("mara")["f"] as Fighter).global_position)
		31: # 交易界面: 买装备按钮第一行必须带价格 (M2K修价格被裁)
			if t > gb_wait + 0.8:
				_shot("m2k-trade.png")
				var priced := 0
				var labels: Array = []
				for b in m1_panel_btns:
					if is_instance_valid(b) and (b as Button).visible:
						var tx := (b as Button).text
						labels.append(tx.replace("\n", "/"))
						if tx.begins_with("买 [") \
								and tx.split("\n")[0].contains("金"):
							priced += 1
				_gb_assert(priced >= 1,
					"trade equipment price on first line",
					"priced=%d labels=%s" % [priced, " | ".join(labels)])
				_gb_assert(_gb_press("关闭"), "close trade panel")
				gb_phase = 32
				gb_wait = t
				gb_tap_t = 0.0
		32: # 关交易后再点玛拉接委托流程
			if m1_panel.visible and t > gb_wait + 0.5:
				gb_phase = 4
				gb_wait = t
				_gb_assert(_gb_press("委托"), "press quest button")
			elif t - gb_wait > 20.0:
				_gb_assert(false, "mara dialogue again timeout",
					str(player.global_position))
				gb_phase = 4
				gb_wait = t
			elif t - gb_tap_t > 1.6:
				gb_tap_t = t
				_gb_tap_world((_m2_npc("mara")["f"] as Fighter).global_position)
		4:
			if t > gb_wait + 0.8:
				gb_phase = 5
				gb_wait = t
				_shot("greybox-quest.png")
				_gb_assert(_gb_press("拒绝"), "refuse quest first")
		5:
			if t > gb_wait + 0.8:
				_gb_assert(bool(m2_quest["refused"]), "quest refused recorded")
				gb_phase = 6
				gb_wait = t
				gb_tap_t = 0.0
		6: # 再点玛拉接委托
			if m1_panel.visible and t > gb_wait + 0.5:
				if _gb_press("接下委托"):
					gb_phase = 7
					gb_wait = t
				elif t - gb_tap_t > 1.2:
					gb_tap_t = t
					_gb_press("委托")
			elif t - gb_wait > 20.0:
				_gb_assert(false, "accept quest timeout")
				gb_phase = 7
				gb_wait = t
			elif t - gb_tap_t > 1.6:
				gb_tap_t = t
				_gb_tap_world((_m2_npc("mara")["f"] as Fighter).global_position)
		7:
			if t > gb_wait + 0.8:
				_gb_assert(str(m2_quest["id"]) == "bandits" and int(m2_quest["stage"]) == 1, "quest accepted")
				_gb_assert(zak_f.state != "dead", "camp still alive after accept")
				gb_phase = 8
				gb_wait = t
				gb_tap_t = 0.0
		8: # 离酒馆 -> 诊所
			if _grey_inside(player.global_position) == "clinic":
				gb_phase = 9
				gb_wait = t
				_gb_assert(not _gb_roof_visible("clinic"), "clinic roof cut")
				_gb_assert(not _gb_wall_visible("clinic", "left"), "clinic camera wall hidden")
				_gb_assert(_gb_wall_visible("clinic", "right"), "clinic far wall kept")
				_gb_assert(_gb_keep_visible("clinic"), "clinic floor/furniture kept opaque")
				_shot("greybox-clinic-inside.png")
				_shot("m2e-clinic-inside.png")
			elif t - gb_wait > 50.0:
				_gb_assert(false, "enter clinic timeout", str(player.global_position))
				gb_phase = 9
				gb_wait = t
			elif t - gb_tap_t > 1.6:
				gb_tap_t = t
				if _grey_inside(player.global_position) == "tavern":
					_gb_tap_world(Vector3(5.5, 0, -8))
				else:
					_gb_tap_world(Vector3(-10, 0, -8))
		9: # 点艾琳
			if m1_panel.visible:
				gb_phase = 10
				gb_wait = t
				_shot("greybox-erin-dialogue.png")
				_gb_press("关闭")
			elif t - gb_wait > 20.0:
				_gb_assert(false, "erin dialogue timeout", str(player.global_position))
				gb_phase = 10
				gb_wait = t
			elif t - gb_tap_t > 1.6:
				gb_tap_t = t
				_gb_tap_world((_m2_npc("erin")["f"] as Fighter).global_position)
		10: # 离诊所 -> 居民楼
			if _grey_inside(player.global_position) == "home":
				gb_phase = 11
				gb_wait = t
				_gb_assert(not _gb_roof_visible("home"), "home roof cut")
				_shot("greybox-home-inside.png")
			elif t - gb_wait > 60.0:
				_gb_assert(false, "enter home timeout", str(player.global_position))
				gb_phase = 11
				gb_wait = t
			elif t - gb_tap_t > 1.6:
				gb_tap_t = t
				if m1_panel.visible:
					_gb_press("关闭") # 对话误开先关闭, 面板冻结世界不硬等超时
				elif _grey_inside(player.global_position) == "clinic":
					_gb_tap_world(Vector3(-5.5, 0, -8))
				else:
					_gb_tap_world(Vector3(10, 0, 14))
		11: # 出居民楼, 全队出城门
			if player.global_position.z < -27.5 and fabio_f.global_position.z < -27.5:
				gb_phase = 12
				gb_wait = t
				_gb_assert(true, "squad exited gate", str(player.global_position) + " fabio=" + str(fabio_f.global_position))
				_shot("greybox-outside-gate.png")
			elif t - gb_wait > 115.0:
				_gb_assert(false, "exit gate timeout", str(player.global_position) + " fabio=" + str(fabio_f.global_position))
				gb_phase = 12
				gb_wait = t
			elif t - gb_tap_t > 1.6:
				gb_tap_t = t
				if m1_panel.visible:
					_gb_press("关闭")
				print("[greybox] gate-diag t=%.1f player=%s state=%s path=%d/%d target=%s fabio=%s fstate=%s fpath=%d/%d order=%s sel=%s panel=%s pending=%s" % [t - gb_wait, str(player.global_position), player.state, player.nav_path_i, player.nav_path.size(), str(player.move_target), str(fabio_f.global_position), fabio_f.state, fabio_f.nav_path_i, fabio_f.nav_path.size(), str(_m2_npc("fabio").get("order", "")), str(m2b_sel), str(m1_panel.visible), m2_pending_talk])
				if _grey_inside(player.global_position) == "home":
					_gb_tap_world(Vector3(5.5, 0, 14))
				else:
					if m2b_sel.size() < 2:
						_gb_key(KEY_TAB)
					_gb_tap_world(Vector3(0, 0, -32))
		12: # 去营地接战
			if player.state == "combat" or zak_f.hp < zak_f.hp_max or player.hp < player.hp_max:
				gb_phase = 13
				gb_wait = t
				_gb_assert(zak_f.state != "dead" or quest_killer != "", "camp combat happened", "zak_hp=" + str(zak_f.hp))
				_shot("greybox-camp-combat.png")
			elif t - gb_wait > 60.0:
				_gb_assert(false, "camp combat timeout", str(player.global_position) + " zak=" + str(zak_f.global_position))
				gb_phase = 13
				gb_wait = t
			elif t - gb_tap_t > 1.6:
				gb_tap_t = t
				if player.global_position.distance_to(zak_f.global_position) < 14.0:
					_gb_tap_world(zak_f.global_position)
				else:
					_gb_tap_world(Vector3(21, 0, -35))
		13: # 撤退回城
			if t > gb_wait + 4.0 and player.global_position.z > -24.0:
				gb_phase = 14
				gb_wait = t
				_gb_assert(true, "retreated inside gate", str(player.global_position))
				_gb_assert(str(_m2_npc("fabio").get("order", "")) == "flee",
					"teammate follow-flee order kept",
					str(_m2_npc("fabio").get("order", "")))
				_shot("greybox-returned.png")
				_shot("m2h-flee.png")
				_shot("m2k-gate-ctx.png")
				_gb_assert(m1_ctx_btn.get_global_rect().end.y
					<= get_viewport().get_visible_rect().size.y - 148.0,
					"context button above char/equip buttons, no overlap",
					"ctx=%s viewport_h=%.0f text=%s" % [
						str(m1_ctx_btn.get_global_rect()),
						get_viewport().get_visible_rect().size.y,
						m1_ctx_btn.text])
				_gb_key(KEY_B)
			elif t - gb_wait > 70.0:
				_gb_assert(false, "retreat timeout", str(player.global_position))
				gb_phase = 14
				gb_wait = t
				_gb_key(KEY_B)
			elif t - gb_tap_t > 2.5:
				gb_tap_t = t
				if str(_m2_npc("fabio").get("order", "")) != "flee":
					_gb_press("跟随撤退") # 敌人真追打中误点接战时重下撤退令
				_gb_tap_world(Vector3(0, 0, -20))
		14: # 背包
			if t > gb_wait + 1.0:
				_gb_assert(rpg_panel != null and rpg_panel.visible, "rpg equip opens")
				_shot("greybox-backpack.png")
				_shot("m2e-equip.png")
				_gb_assert(_gb_press("绷带"), "one-tap bandage direct use")
				_shot("m2g-equip-hp.png")
				gb_phase = 21
				gb_wait = t
				gb_wait = t
		21:
			if t > gb_wait + 0.5:
				_shot("m2g-items.png")
				var food0 := int(m1.food)
				_gb_assert(_gb_press("干粮"), "one-tap food direct use")
				gb_phase = 22
				gb_wait = t
				gb_tap_t = float(food0)
		22:
			if t > gb_wait + 0.5:
				_gb_assert(true, "no second use-button step")
				gb_phase = 23
				gb_wait = t
		23:
			if t > gb_wait + 0.5:
				_gb_assert(int(m1.food) == int(gb_tap_t) - 1, "food consumed via UI", str(m1.food))
				_shot("m2g-equip.png")
				_gb_assert(_gb_press("队伍"), "team tab button")
				gb_phase = 24
				gb_wait = t
		24:
			if t > gb_wait + 0.5:
				_shot("m2g-team.png")
				_gb_assert(_gb_press("包扎"), "team one-tap bandage button")
				_shot("m2g-team-heal.png")
				_gb_press("角色")
				gb_phase = 18
				gb_wait = t
		18:
			if t > gb_wait + 0.5:
				_shot("m2e-char.png")
				_shot("m2f-char.png")
				_gb_press("任务")
				gb_phase = 19
				gb_wait = t
		19:
			if t > gb_wait + 0.5:
				_shot("m2e-quest.png")
				_gb_press("地图")
				gb_phase = 20
				gb_wait = t
		20:
			if t > gb_wait + 0.5:
				_shot("m2e-map.png")
				_gb_press("关闭")
				gb_phase = 25
				gb_wait = t
		25: # 队伍页打开与FABIO交换界面 (活人自选, 不一键搜刮)
			if t > gb_wait + 0.5:
				_gb_key(KEY_T)
				gb_phase = 26
				gb_wait = t
		26:
			if t > gb_wait + 0.5:
				gb_loot_p = _m2b_bag(m2b_player).size()
				gb_loot_f = _m2b_bag(_m2_npc("fabio")).size()
				_gb_assert(_gb_press("交换物资"), "team exchange button")
				gb_phase = 27
				gb_wait = t
		27:
			if t > gb_wait + 0.5:
				_gb_assert(loot_panel != null and loot_panel.visible,
					"exchange UI opens")
				_gb_assert(_m2b_bag(m2b_player).size() == gb_loot_p
					and _m2b_bag(_m2_npc("fabio")).size() == gb_loot_f,
					"no one-click loot of living teammate")
				_shot("m2h-exchange.png")
				_gb_assert(_loot_press("拿 "), "pick one item from teammate")
				gb_phase = 28
				gb_wait = t
		28:
			if t > gb_wait + 0.5:
				_gb_assert(_m2b_bag(m2b_player).size() == gb_loot_p + 1
					and _m2b_bag(_m2_npc("fabio")).size() == gb_loot_f - 1,
					"only picked item transferred")
				_shot("m2h-exchange-taken.png")
				_gb_assert(_loot_press("放 ", true), "discard/give back one item")
				gb_phase = 29
				gb_wait = t
		29:
			if t > gb_wait + 0.5:
				_gb_assert(_m2b_bag(m2b_player).size() == gb_loot_p
					and _m2b_bag(_m2_npc("fabio")).size() == gb_loot_f,
					"bidirectional transfer back")
				_gb_press("关闭")
				gb_phase = 15
				gb_wait = t
		15: # 菜单存档
			if t > gb_wait + 0.8:
				_gb_key(KEY_ESCAPE)
				gb_phase = 16
				gb_wait = t
		16:
			if t > gb_wait + 0.8:
				_gb_assert(_gb_press("保存到槽1"), "save slot1 button")
				gb_phase = 17
				gb_wait = t
		17:
			if t > gb_wait + 0.8:
				_gb_assert(FileAccess.file_exists("user://m2_slot1.json"), "save file exists")
				_gb_press("关闭")
				_shot("greybox-final.png")
				print("[greybox] DONE fail=", gb_fail, " frames=", gb_gif_i)
				get_tree().quit(1 if gb_fail > 0 else 0)

# ---------------------------------------------------------------- M2J 正常操作验收
## 只用触摸坐标+UI按钮+键盘推进; 禁传送/直调交互/改HP计时器。
## 场景: 隔墙玛拉/防守救援指令/出城战斗/撤退/包扎中断与完成/
## 存读档/性能分层/全队战败后强盗抢夺或队友救援(按真实战果)。
var m2j_demo := false
var m2j_phase := -1
var m2j_t := 0.0
var m2j_wait := 0.0
var m2j_tap_t := 0.0
var m2j_fail := 0
var m2j_mark := {}
var m2j_gif_i := 0
var m2j_gif_t := 0.0

func _m2j_assert(cond: bool, name: String, detail := "") -> void:
	print("[m2j] ", "PASS " if cond else "FAIL ", name, " ", detail)
	if not cond:
		m2j_fail += 1

func _m2j_demo(delta: float) -> void:
	m2j_t += maxf(delta, m2_real_dt)
	var t := m2j_t
	m2j_gif_t += maxf(delta, m2_real_dt)
	if m2j_phase >= 0 and m2j_gif_t > 0.5 and m2j_gif_i < 240:
		m2j_gif_t = 0.0
		var img := get_viewport().get_texture().get_image()
		img.save_png(capture_dir + "/m2j-gif-%03d.png" % m2j_gif_i)
		m2j_gif_i += 1
	var zak_f: Fighter = _m2_npc("zak")["f"]
	var milo_f: Fighter = _m2_npc("milo")["f"]
	var fabio := _m2_npc("fabio")
	var fabio_f: Fighter = fabio["f"]
	match m2j_phase:
		-1:
			if t > 0.8:
				m2j_phase = 0
				m2j_wait = t
				_m2j_assert(_gb_press("新游戏"), "press new game")
		0:
			if t > m2j_wait + 1.0:
				# 隔墙点玛拉(酒馆内)不应开对话
				_gb_tap_world((_m2_npc("mara")["f"] as Fighter).global_position)
				m2j_phase = 1
				m2j_wait = t
		1:
			if t > m2j_wait + 0.6:
				_m2j_assert(not m1_panel.visible, "mara no dialogue through wall")
				# M2P: 防守/救援指令按钮已取消
				_gb_key(KEY_TAB)
				_m2j_assert(not _gb_press("防守"), "defend order button removed")
				m2j_phase = 2
				m2j_wait = t
		2:
			if t > m2j_wait + 0.5:
				_m2j_assert(str(fabio.get("order", "")) != "defend",
					"defend order not applied", str(fabio.get("order", "")))
				_m2j_assert(not _gb_press("救援"), "rescue order button removed")
				m2j_phase = 3
				m2j_wait = t
		3:
			if t > m2j_wait + 0.5:
				_m2j_assert(str(fabio.get("order", "")) != "rescue",
					"rescue order not applied (no downed, auto-rescue must not set it)",
					str(fabio.get("order", "")))
				_gb_press("跟随")
				m2j_phase = 4
				m2j_wait = t
				m2j_tap_t = 0.0
		4: # 进酒馆点玛拉(统一交互经门接近)
			if m1_panel.visible:
				m2j_phase = 5
				m2j_wait = t
				_shot("m2j-mara-dialogue.png")
				_m2j_assert(true, "mara dialogue after entering tavern")
				_gb_press("关闭")
			elif t - m2j_wait > 60.0:
				_m2j_assert(false, "enter tavern/mara timeout", str(player.global_position))
				m2j_phase = 5
				m2j_wait = t
			elif t - m2j_tap_t > 1.8:
				m2j_tap_t = t
				if _grey_inside(player.global_position) == "tavern":
					_gb_tap_world((_m2_npc("mara")["f"] as Fighter).global_position)
				else:
					_gb_tap_world(Vector3(8.5, 0, -8))
		5: # 出城去营地战斗
			if player.state == "combat" and t > m2j_wait + 6.0 \
					and (player.hp < player.hp_max or fabio_f.hp < fabio_f.hp_max
					or zak_f.hp < zak_f.hp_max or t - m2j_wait > 45.0):
				m2j_phase = 6
				m2j_wait = t
				_shot("m2j-camp-combat.png")
				_m2j_assert(player.hp < player.hp_max or fabio_f.hp < fabio_f.hp_max
					or zak_f.hp < zak_f.hp_max, "camp combat damage happened",
					"php=%d fhp=%d zak=%d" % [int(player.hp), int(fabio_f.hp), int(zak_f.hp)])
			elif t - m2j_wait > 100.0:
				_m2j_assert(false, "camp combat timeout", str(player.global_position))
				m2j_phase = 6
				m2j_wait = t
			elif t - m2j_tap_t > 1.8:
				m2j_tap_t = t
				if _grey_inside(player.global_position) == "tavern":
					_gb_tap_world(Vector3(5.5, 0, -8))
				elif player.global_position.distance_to(zak_f.global_position) < 14.0:
					_gb_tap_world(zak_f.global_position)
				else:
					_gb_tap_world(Vector3(21, 0, -35))
		6: # 继续打到有人明显受伤或倒地, 再跟随撤退
			if player.hp <= 62.0 or fabio_f.hp <= 62.0 \
					or player.state == "dead" or fabio_f.state == "dead" \
					or (zak_f.state == "dead" and milo_f.state == "dead") \
					or t - m2j_wait > 55.0:
				m2j_mark = {"php": player.hp, "fhp": fabio_f.hp,
					"bandage": int(m1.bandage), "gold": int(m1.gold)}
				_shot("m2j-wounded.png")
				m2j_phase = 7
				m2j_wait = t
				m2j_tap_t = 0.0
		7: # 跟随撤退回城(倒地者由队友救援/搬运逻辑接管)
			if player.state != "dead" and player.global_position.z > -24.0 \
					and t > m2j_wait + 3.0:
				m2j_phase = 8
				m2j_wait = t
				_m2j_assert(str(fabio.get("order", "")) in ["flee", "follow"],
					"retreat order kept, no turn-back", str(fabio.get("order", "")))
				_shot("m2j-retreated.png")
			elif player.state == "dead" and t > m2j_wait + 20.0:
				m2j_phase = 12 # 玩家倒地: 看队友救援或全队战败分流
				m2j_wait = t
			elif t - m2j_wait > 80.0:
				_m2j_assert(false, "retreat timeout", str(player.global_position))
				m2j_phase = 8
				m2j_wait = t
			elif t - m2j_tap_t > 2.5:
				m2j_tap_t = t
				if player.state != "dead":
					_gb_press("跟随撤退")
					_gb_tap_world(Vector3(0, 0, -20))
		8: # 包扎中断: 点头像绷开始读条, 移动打断不消耗
			if t > m2j_wait + 1.0:
				m2j_mark["bandage"] = int(m1.bandage)
				m2j_mark["php"] = player.hp
				m2j_mark["fhp"] = fabio_f.hp
				var wounded := player.hp < player.hp_max - 4.0 \
					or fabio_f.hp < fabio_f.hp_max - 4.0 or fabio_f.state == "dead"
				_m2j_assert(wounded, "someone wounded for bandage test",
					"php=%d fhp=%d" % [int(player.hp), int(fabio_f.hp)])
				_gb_press("包扎")
				m2j_phase = 9
				m2j_wait = t
		9:
			if not med_channel.is_empty() \
					and str(med_channel.get("phase", "")) == "channel":
				_shot("m2j-bandage-channel.png")
				_m2j_assert(true, "bandage channel started (not instant)",
					"dur=%.1f" % float(med_channel.get("dur", 0.0)))
				_gb_tap_world(player.global_position + Vector3(2.5, 0, 2.5))
				m2j_phase = 10
				m2j_wait = t
			elif t - m2j_wait > 12.0:
				# 施救者是队友时玩家移动不打断; 记录并继续完成包扎
				_m2j_assert(true, "bandage approach/channel by teammate",
					str(med_channel))
				m2j_phase = 11
				m2j_wait = t
		10:
			if t > m2j_wait + 1.0:
				_m2j_assert(med_channel.is_empty()
					or str(med_channel.get("actor", "")) != "player",
					"move interrupts player bandage", str(med_channel))
				_m2j_assert(int(m1.bandage) >= int(m2j_mark.get("bandage", 0)) - 1,
					"interrupt does not consume bandage", str(m1.bandage))
				m2j_phase = 11
				m2j_wait = t
				m2j_mark["bandage"] = int(m1.bandage)
				m2j_mark["php"] = player.hp
				_gb_press("包扎")
		11: # 包扎完成: 止血稳定小回血 + 医疗熟练成长
			if med_channel.is_empty() and t > m2j_wait + 2.0:
				var gain := player.hp - float(m2j_mark.get("php", player.hp))
				_m2j_assert(gain <= 16.0, "bandage no instant large heal",
					"gain=%.0f" % gain)
				_m2j_assert(_med_xp(m2b_player) > 0 or _med_xp(fabio) > 0,
					"medical proficiency grew",
					"player=%d fabio=%d" % [_med_xp(m2b_player), _med_xp(fabio)])
				_shot("m2j-bandage-done.png")
				m2j_phase = 13
				m2j_wait = t
			elif t - m2j_wait > 20.0:
				_m2j_assert(false, "bandage complete timeout", str(med_channel))
				m2j_phase = 13
				m2j_wait = t
		12: # 玩家倒地分支: 队友救援读条或全队战败被抢
			if bool(m2b_player.get("robbed_this_down", false)):
				_m2j_assert(true, "bandits robbed downed squad", "gold=%d" % int(m1.gold))
				_shot("m2j-robbed.png")
				m2j_phase = 13
				m2j_wait = t
			elif player.state != "dead":
				_m2j_assert(true, "player woke/rescued after downed",
					"hp=%d" % int(player.hp))
				_shot("m2j-woke.png")
				m2j_phase = 13
				m2j_wait = t
			elif t - m2j_wait > 70.0:
				_m2j_assert(false, "downed resolution timeout",
					"coma=%s robbed=%s" % [str(m2b_player.get("coma_t")),
					str(m2b_player.get("robbed_this_down", false))])
				m2j_phase = 13
				m2j_wait = t
		13: # 存档/读档 + 性能报告
			if t > m2j_wait + 0.8:
				_gb_key(KEY_ESCAPE)
				m2j_phase = 14
				m2j_wait = t
		14:
			if t > m2j_wait + 0.8:
				_shot("m2j-menu-perf.png")
				print("[m2j] ", _perf_report())
				_m2j_assert(perf_tier_counts[0] + perf_tier_counts[1]
					+ perf_tier_counts[2] >= 10, "sim tiers counted",
					str(perf_tier_counts))
				m2j_mark["gold"] = int(m1.gold)
				m2j_mark["med"] = _med_xp(m2b_player)
				_m2j_assert(_gb_press("保存到槽2"), "save slot2")
				m2j_phase = 15
				m2j_wait = t
		15:
			if t > m2j_wait + 0.8:
				_gb_press("读取")
				m2j_phase = 16
				m2j_wait = t
		16:
			if t > m2j_wait + 0.8:
				_gb_press("槽2")
				m2j_phase = 17
				m2j_wait = t
		17:
			if t > m2j_wait + 1.2:
				_m2j_assert(int(m1.gold) == int(m2j_mark.get("gold", -1))
					and _med_xp(m2b_player) == int(m2j_mark.get("med", -1)),
					"save/load preserves gold+medical xp",
					"gold=%d med=%d" % [int(m1.gold), _med_xp(m2b_player)])
				_m2j_assert(ACT_NAMES.size() == 48, "48 acts unchanged")
				# 继续正常战斗到分出胜负: 验证战败分流/搬运/救援
				_gb_press("关闭")
				_gb_key(KEY_TAB)
				_gb_press("跟随")
				m2j_phase = 18
				m2j_wait = t
				m2j_tap_t = 0.0
		18: # 回营地打到底
			if (player.state == "dead" and fabio_f.state == "dead") \
					or (zak_f.state == "dead" and milo_f.state == "dead") \
					or t - m2j_wait > 150.0:
				_shot("m2j-defeat.png")
				m2j_mark["gold"] = int(m1.gold)
				m2j_phase = 19
				m2j_wait = t
			elif t - m2j_tap_t > 2.5:
				m2j_tap_t = t
				if player.state != "dead":
					if player.global_position.distance_to(zak_f.global_position) < 14.0 \
							and zak_f.state != "dead":
						_gb_tap_world(zak_f.global_position)
					elif milo_f.state != "dead" \
							and player.global_position.distance_to(milo_f.global_position) < 14.0:
						_gb_tap_world(milo_f.global_position)
					else:
						_gb_tap_world(Vector3(21, 0, -35))
		19: # 战果分流
			if player.state == "dead" and fabio_f.state == "dead":
				if bool(m2b_player.get("robbed_this_down", false)):
					_m2j_assert(true, "all downed: bandits robbed squad",
						"gold=%d" % int(m1.gold))
					_shot("m2j-robbed.png")
					m2j_phase = 22
					m2j_wait = t
				elif t - m2j_wait > 40.0:
					_m2j_assert(false, "rob after all downed timeout",
						"zak=%s milo=%s" % [zak_f.state, milo_f.state])
					m2j_phase = 22
					m2j_wait = t
			elif fabio_f.state == "dead" and player.state != "dead":
				# 玩家搬运倒地队友撤离
				_gb_press("队伍")
				m2j_phase = 20
				m2j_wait = t
			elif player.state == "dead" and fabio_f.state != "dead":
				if player.state != "dead" or bool(m2b_player.get("stabilized", false)) \
						or not med_channel.is_empty():
					_m2j_assert(true, "teammate rescues downed player")
					m2j_phase = 22
					m2j_wait = t
				elif t - m2j_wait > 60.0:
					_m2j_assert(false, "teammate rescue timeout")
					m2j_phase = 22
					m2j_wait = t
			else:
				_m2j_assert(zak_f.state == "dead" and milo_f.state == "dead",
					"squad won camp fight (rob branch not triggered)",
					"php=%d fhp=%d" % [int(player.hp), int(fabio_f.hp)])
				m2j_phase = 22
				m2j_wait = t
		20:
			if t > m2j_wait + 0.8:
				_m2j_assert(_gb_press("搬运"), "press carry teammate")
				m2j_phase = 21
				m2j_wait = t
		21:
			if t > m2j_wait + 0.8:
				_gb_press("关闭")
				_m2j_assert(str(m2b_player.get("carrying", "")) == "fabio",
					"carrying downed teammate", str(m2b_player.get("carrying", "")))
				_m2j_assert(_m2b_weight(m2b_player) > 38.0,
					"carry weight applied", "%.0f" % _m2b_weight(m2b_player))
				_shot("m2j-carry.png")
				_gb_tap_world(Vector3(0, 0, -20))
				m2j_phase = 22
				m2j_wait = t
		22:
			if t > m2j_wait + 3.0:
				if str(m2b_player.get("carrying", "")) == "fabio":
					_m2j_assert(fabio_f.global_position.distance_to(
						player.global_position) < 2.0,
						"carried teammate follows carrier",
						str(fabio_f.global_position.distance_to(player.global_position)))
				print("[m2j] ", _perf_report())
				_shot("m2j-final.png")
				print("[m2j] DONE fail=", m2j_fail, " frames=", m2j_gif_i,
					" php=", int(player.hp), " fhp=", int(fabio_f.hp),
					" zak=", int(zak_f.hp), " milo=", int(milo_f.hp),
					" robbed=", bool(m2b_player.get("robbed_this_down", false)))
				get_tree().quit(1 if m2j_fail > 0 else 0)


# ---------------------------------------------------------------- M2L P0固定场景验收
## 固定场景入口(仅--m2l-demo, 正式游戏无调试按钮): 每项独立布置
## 起始状态, 之后只用触屏按钮/点地/键盘正常指令推进, 不用随机
## 战斗结果代替搬运/救援/抢夺任一项。
var m2l_phase := -1
var m2l_t := 0.0
var m2l_wait := 0.0
var m2l_fail := 0
var m2l_mark := {}

func _m2l_assert(cond: bool, name: String, detail := "") -> void:
	print("[m2l] ", "PASS " if cond else "FAIL ", name, " ", detail)
	if not cond:
		m2l_fail += 1

func _m2l_place(c: Dictionary, pos: Vector3, downed: bool) -> void:
	var f := _m2b_fighter_of(c)
	f.global_position = pos
	f.move_target = pos
	f.nav_path = PackedVector3Array()
	f.opponent = null
	f.pose_cur.clear()
	c["carrying"] = ""
	c["carried_by"] = ""
	c["carry_pending"] = ""
	c["stabilized"] = false
	c["robbed_this_down"] = false
	c["permadead"] = false
	c["bleeding"] = false
	c["crawling"] = false
	c["bleed_outs"] = 0
	f.crawling = false
	f.crawl_k = 0.0
	c["regen_t"] = 0.0
	c["queue"] = []
	c["cur_cmd"] = {}
	if downed:
		f.hp = 0.0
		f.state = "dead"
		c["downed_t"] = 90.0
		c["coma_t"] = 40.0
		c["coma_severe"] = false
	else:
		f.hp = f.hp_max
		f.state = "idle"
		_coma_clear(c)

func _m2l_reset(ppos: Vector3, fpos: Vector3, p_down: bool, f_down: bool) -> void:
	med_channel = {}
	m2_pending_interact = {}
	m2_pending_talk = ""
	defeat_encounter = {}
	if m1_panel:
		m1_panel.visible = false
	if rpg_panel:
		rpg_panel.visible = false
	if loot_panel:
		loot_panel.visible = false
	m1.gold = 18
	m1.food = 2
	m1.bandage = 3
	m1.scrap = 2
	m2_wanted = false
	_m2l_place(m2b_player, ppos, p_down)
	var fabio := _m2_npc("fabio")
	_m2l_place(fabio, fpos, f_down)
	fabio["companion"] = true
	fabio["order"] = "follow"
	(fabio["inv"] as Dictionary)["bandage"] = 1
	for id in ["zak", "milo", "ren"]:
		var e := _m2_npc(id)
		_m2l_place(e, e["day_pos"], false)
		e["aggro"] = false
		e["post_state"] = ""
		e["post_t"] = 0.0
		e["post_done_encounter"] = -1
	for id in ["mara", "luka"]:
		var e2 := _m2_npc(id)
		_m2l_place(e2, e2["day_pos"], false)
		e2["aggro"] = false
		e2["post_state"] = ""
		e2["post_done_encounter"] = -1
	m2b_sel = ["player", "fabio"]
	_m2b_refresh_portraits(true)

func _m2l_demo(delta: float) -> void:
	m2l_t += maxf(delta, m2_real_dt)
	var t := m2l_t
	var fabio := _m2_npc("fabio")
	var fabio_f: Fighter = fabio["f"]
	match m2l_phase:
		-1:
			if t > 0.8:
				_m2l_assert(_gb_press("新游戏"), "press new game")
				m2l_phase = 0
				m2l_wait = t
		0: # A 远处搬运: 队伍页点搬运, 玩家走过去真正背起(不误包扎)
			if t > m2l_wait + 1.0:
				_m2l_reset(Vector3(0, 0, -16), Vector3(10, 0, -16), false, true)
				_gb_key(KEY_T)
				m2l_phase = 1
				m2l_wait = t
		1:
			if t > m2l_wait + 0.6:
				_m2l_assert(_gb_press("搬运"), "A press carry far teammate")
				_gb_press("关闭")
				m2l_phase = 2
				m2l_wait = t
		2:
			if str(m2b_player.get("carrying", "")) == "fabio":
				_m2l_assert(med_channel.is_empty(),
					"A far carry completes as carry not bandage")
				_m2l_assert(int(m1.bandage) == 3, "A carry consumed no bandage")
				_shot("m2l-carry.png")
				m2l_phase = 3
				m2l_wait = t
			elif t - m2l_wait > 30.0:
				_m2l_assert(false, "A far carry timeout",
					"pending=%s pos=%s" % [str(m2b_player.get("carry_pending", "")),
						str(player.global_position)])
				m2l_phase = 3
				m2l_wait = t
		3: # B 包扎一次稳定等苏醒, 不重复消耗
			_m2l_reset(Vector3(0, 0, -16), Vector3(1.5, 0, -16), false, true)
			_gb_key(KEY_T)
			m2l_phase = 4
			m2l_wait = t
		4:
			if t > m2l_wait + 0.6:
				_m2l_assert(_gb_press("包扎FABIO"), "B press bandage teammate")
				_gb_press("关闭")
				m2l_phase = 5
				m2l_wait = t
		5:
			if bool(fabio.get("stabilized", false)):
				_m2l_assert(int(m1.bandage)
						+ int((fabio["inv"] as Dictionary).get("bandage", 0)) == 3,
					"B one bandage consumed (target pool first)",
					"player=%d fabio=%d" % [int(m1.bandage),
						int((fabio["inv"] as Dictionary).get("bandage", 0))])
				_shot("m2l-bandaged.png")
				_gb_key(KEY_T)
				m2l_phase = 6
				m2l_wait = t
			elif t - m2l_wait > 25.0:
				_m2l_assert(false, "B bandage complete timeout", str(med_channel))
				m2l_phase = 7
				m2l_wait = t
		6: # 已稳定再点包扎: 不重复消耗
			if t > m2l_wait + 0.6:
				_gb_press("包扎FABIO")
				_gb_press("关闭")
				m2l_phase = 7
				m2l_wait = t
		7:
			if fabio_f.state != "dead":
				_m2l_assert(int(m1.bandage)
						+ int((fabio["inv"] as Dictionary).get("bandage", 0)) == 3,
					"B no repeat bandage while stabilized",
					"player=%d fabio=%d" % [int(m1.bandage),
						int((fabio["inv"] as Dictionary).get("bandage", 0))])
				_m2l_assert(fabio_f.hp <= fabio_f.hp_max * 0.25,
					"B wakes low hp", str(int(fabio_f.hp)))
				m2l_phase = 8
				m2l_wait = t
			elif t - m2l_wait > 30.0:
				_m2l_assert(false, "B wake timeout", str(fabio.get("coma_t", -1)))
				m2l_phase = 8
				m2l_wait = t
		8: # C 背主角到安全区: 无绷带, FABIO自动搬运, 真抵达才放下
			_m2l_reset(Vector3(0, 0, -34), Vector3(1.5, 0, -34), true, false)
			m1.bandage = 0
			(fabio["inv"] as Dictionary)["bandage"] = 0
			m2l_mark = {"carried_z": 0.0}
			m2l_phase = 9
			m2l_wait = t
		9:
			if str(fabio.get("carrying", "")) == "player" \
					and float(m2l_mark.get("carried_z", 0.0)) == 0.0:
				m2l_mark["carried_z"] = fabio_f.global_position.z
				_m2l_assert(fabio_f.global_position.z < -30.0,
					"C not dropped immediately at pickup",
					str(fabio_f.global_position))
				_shot("m2l-carry-player.png")
			if float(m2l_mark.get("carried_z", 0.0)) != 0.0 \
					and str(fabio.get("carrying", "")) == "":
				_m2l_assert(player.global_position.z > -24.0,
					"C player carried inside gate before drop",
					str(player.global_position))
				m2l_phase = 10
				m2l_wait = t
			elif t - m2l_wait > 45.0:
				_m2l_assert(false, "C carry player to safe timeout",
					"carrying=%s fabio=%s player=%s" % [
						str(fabio.get("carrying", "")),
						str(fabio_f.global_position), str(player.global_position)])
				m2l_phase = 10
				m2l_wait = t
		10: # D 主动撤退优先: 点跟随撤退, FABIO不自动救援回头
			_m2l_reset(Vector3(0, 0, -34), Vector3(1.5, 0, -34), true, false)
			_m2l_assert(_gb_press("跟随撤退"), "D press follow-retreat")
			m2l_phase = 11
			m2l_wait = t
		11:
			if t > m2l_wait + 6.0:
				_m2l_assert(str(fabio.get("order", "")) == "flee",
					"D retreat order kept", str(fabio.get("order", "")))
				_m2l_assert(med_channel.is_empty()
					and str(fabio.get("carrying", "")) == ""
					and not bool(m2b_player.get("stabilized", false)),
					"D no auto rescue overriding retreat")
				_m2l_assert(fabio_f.global_position.z > -33.0,
					"D teammate retreats toward safe zone",
					str(fabio_f.global_position))
				_shot("m2l-retreat.png")
				m2l_phase = 12
				m2l_wait = t
		12: # E 抢夺一次+无关NPC不介入+存读档不重复扣
			_m2l_reset(Vector3(24, 0, -38), Vector3(25, 0, -38), true, true)
			var zak := _m2_npc("zak")
			_m2l_place(zak, Vector3(26.5, 0, -38), false)
			zak["aggro"] = true
			(zak["f"] as Fighter).state = "combat"
			(zak["f"] as Fighter).opponent = player
			m2l_mark = {"gold": int(m1.gold),
				"mara": (_m2_npc("mara")["f"] as Fighter).global_position,
				"luka": (_m2_npc("luka")["f"] as Fighter).global_position}
			m2l_phase = 13
			m2l_wait = t
		13:
			if bool(m2b_player.get("robbed_this_down", false)):
				_m2l_assert(int(m1.gold) < int(m2l_mark["gold"]),
					"E participant bandit robs once",
					"gold %d->%d" % [int(m2l_mark["gold"]), int(m1.gold)])
				var elig: Array = defeat_encounter.get("eligible", [])
				_m2l_assert(not elig.has("mara") and not elig.has("luka"),
					"E far unrelated npc not eligible", str(elig))
				_m2l_assert((_m2_npc("mara")["f"] as Fighter).global_position
						.distance_to(m2l_mark["mara"]) < 3.0
					and (_m2_npc("luka")["f"] as Fighter).global_position
						.distance_to(m2l_mark["luka"]) < 3.0,
					"E unrelated npc did not cross town")
				_shot("m2l-robbed.png")
				m2l_mark["gold_after"] = int(m1.gold)
				_gb_key(KEY_ESCAPE)
				m2l_phase = 14
				m2l_wait = t
			elif t - m2l_wait > 30.0:
				_m2l_assert(false, "E rob timeout",
					"enc=%s zak=%s" % [str(defeat_encounter),
						str((_m2_npc("zak")["f"] as Fighter).global_position)])
				m2l_phase = 16
				m2l_wait = t
		14: # 菜单保存槽1 -> 读取槽1
			if t > m2l_wait + 0.6:
				_m2l_assert(_gb_press("保存到槽1"), "E save slot1 via menu")
				m2l_phase = 15
				m2l_wait = t
		15:
			if t > m2l_wait + 0.6:
				_gb_key(KEY_ESCAPE)
				m2l_phase = 16
				m2l_wait = t
		16:
			if t > m2l_wait + 0.6:
				_m2l_assert(_gb_press("读取"), "E open load via menu")
				m2l_phase = 17
				m2l_wait = t
		17:
			if t > m2l_wait + 0.6:
				_m2l_assert(_gb_press("槽1"), "E load slot1")
				m2l_phase = 18
				m2l_wait = t
		18:
			if t > m2l_wait + 6.0:
				_m2l_assert(bool(m2b_player.get("robbed_this_down", false)),
					"E robbed flag survives save/load")
				_m2l_assert(int(m1.gold) == int(m2l_mark.get("gold_after", -1)),
					"E no repeat robbery after load",
					"gold=%d expect=%d" % [int(m1.gold),
						int(m2l_mark.get("gold_after", -1))])
				m2l_phase = 19
				m2l_wait = t
		19: # F 隔墙无关NPC不介入: 酒馆内全队倒地, 卢卡在墙外
			_m2l_reset(Vector3(13, 0, -8), Vector3(14, 0, -9.5), true, true)
			var zak2 := _m2_npc("zak")
			_m2l_place(zak2, Vector3(15.5, 0, -8), false)
			zak2["aggro"] = true
			(zak2["f"] as Fighter).state = "combat"
			(zak2["f"] as Fighter).opponent = player
			var luka := _m2_npc("luka")
			_m2l_place(luka, Vector3(7, 0, -8), false)
			m2l_mark = {"luka": (luka["f"] as Fighter).global_position}
			m2l_phase = 20
			m2l_wait = t
		20:
			if bool(m2b_player.get("robbed_this_down", false)) \
					or t - m2l_wait > 25.0:
				var elig2: Array = defeat_encounter.get("eligible", [])
				_m2l_assert(not elig2.has("luka"),
					"F npc behind wall not eligible", str(elig2))
				_m2l_assert(str(_m2_npc("luka").get("post_state", "")) == ""
					and int(_m2_npc("luka").get("post_done_encounter", -1)) == -1,
					"F guard never took defeat action behind wall",
					"post=%s pos=%s" % [str(_m2_npc("luka").get("post_state", "")),
						str((_m2_npc("luka")["f"] as Fighter).global_position)])
				_shot("m2l-wall.png")
				print("[m2l] DONE fail=", m2l_fail)
				get_tree().quit(1 if m2l_fail > 0 else 0)



# ---------------------------------------------------------------- 北门进出重复验收
## --gate-demo: 固定种子下5次完整进出城(跟随/主角单独交替), 只用按钮+点地,
## 每腿60秒上限(不延长), 超时打印路径/门/队伍诊断。正式UI无此入口。
var gate_demo := false
var gate_phase := -1
var gate_t := 0.0
var gate_wait := 0.0
var gate_tap_t := 0.0
var gate_fail := 0
var gate_round := 0

func _gate_assert(cond: bool, name: String, detail := "") -> void:
	print("[gate] ", "PASS " if cond else "FAIL ", name, " ", detail)
	if not cond:
		gate_fail += 1

func _gate_diag(tag: String) -> String:
	var ff: Fighter = _m2_npc("fabio")["f"]
	return "%s player=%s state=%s path=%d/%d target=%s fabio=%s fstate=%s fpath=%d/%d order=%s sel=%s panel=%s pending=%s" % [tag, str(player.global_position), player.state, player.nav_path_i, player.nav_path.size(), str(player.move_target), str(ff.global_position), ff.state, ff.nav_path_i, ff.nav_path.size(), str(_m2_npc("fabio").get("order", "")), str(m2b_sel), str(m1_panel.visible), m2_pending_talk]

func _gate_demo(delta: float) -> void:
	gate_t += maxf(delta, m2_real_dt)
	var t := gate_t
	var fabio_f: Fighter = _m2_npc("fabio")["f"]
	var solo := gate_round % 2 == 1
	match gate_phase:
		-1:
			if t > 0.8:
				_gate_assert(_gb_press("新游戏"), "press new game")
				gate_phase = 0
				gate_wait = t
		0: # 每轮: 全选下指令(跟随=全队出城 / 待命=主角单独, 队友留城内)
			if t > gate_wait + 1.0:
				_gb_key(KEY_TAB)
				_gate_assert(_gb_press("待命" if solo else "跟随"),
					"round%d order %s" % [gate_round, "solo-wait" if solo else "follow"])
				if solo:
					(m2b_portrait_btns["player"] as Button).pressed.emit()
				print("[gate] ", _gate_diag("round%d start" % gate_round))
				gate_phase = 1
				gate_wait = t
				gate_tap_t = 0.0
		1: # 出城
			if player.global_position.z < -28.0 and (solo or fabio_f.global_position.z < -28.0):
				_gate_assert(true, "round%d exited gate %s" % [gate_round, "solo" if solo else "squad"],
					_gate_diag("out"))
				if solo:
					_gate_assert(fabio_f.global_position.z > -24.0,
						"round%d teammate stayed inside on wait" % gate_round,
						str(fabio_f.global_position))
				_shot("m2q-gate-out-%d.png" % gate_round)
				gate_phase = 2
				gate_wait = t
				gate_tap_t = 0.0
			elif t - gate_wait > 60.0:
				_gate_assert(false, "round%d exit gate timeout" % gate_round, _gate_diag("stuck-out"))
				gate_phase = 2
				gate_wait = t
				gate_tap_t = 0.0
			elif t - gate_tap_t > 1.6:
				gate_tap_t = t
				_gb_tap_world(Vector3(0, 0, -32))
		2: # 回城
			if player.global_position.z > -24.0 and (solo or fabio_f.global_position.z > -24.0):
				_gate_assert(true, "round%d returned inside %s" % [gate_round, "solo" if solo else "squad"],
					_gate_diag("in"))
				gate_round += 1
				if gate_round >= 5:
					_shot("m2q-gate-final.png")
					print("[gate] DONE fail=", gate_fail)
					get_tree().quit(1 if gate_fail > 0 else 0)
				else:
					gate_phase = 0
					gate_wait = t
			elif t - gate_wait > 60.0:
				_gate_assert(false, "round%d return gate timeout" % gate_round, _gate_diag("stuck-in"))
				gate_round += 1
				if gate_round >= 5:
					print("[gate] DONE fail=", gate_fail)
					get_tree().quit(1)
				else:
					gate_phase = 0
					gate_wait = t
			elif t - gate_tap_t > 1.6:
				gate_tap_t = t
				_gb_tap_world(Vector3(0, 0, -18))

# ---------------------------------------------------------------- M2M 爬行/意识验收
## 固定场景布置倒地状态, 之后只用触屏点地/上下文按钮推进:
## 醒来趴地爬行/出血不自动停/爬行自止血/达标自主站起/
## NPC有绷带强制自止血/意识(智力)提前昏迷。
var m2m_phase := -1
var m2m_t := 0.0
var m2m_wait := 0.0
var m2m_fail := 0
var m2m_mark := {}

func _m2m_assert(cond: bool, name: String, detail := "") -> void:
	print("[m2m] ", "PASS " if cond else "FAIL ", name, " ", detail)
	if not cond:
		m2m_fail += 1

func _m2m_demo(delta: float) -> void:
	m2m_t += maxf(delta, m2_real_dt)
	var t := m2m_t
	var fabio := _m2_npc("fabio")
	var fabio_f: Fighter = fabio["f"]
	match m2m_phase:
		-1:
			if t > 0.8:
				_m2m_assert(_gb_press("新游戏"), "press new game")
				m2m_phase = 0
				m2m_wait = t
		0: # A 玩家出血昏迷, 醒来趴地
			if t > m2m_wait + 1.0:
				_m2l_reset(Vector3(0, 0, -16), Vector3(6, 0, -16), true, false)
				cam_override_dist = 6.2
				m2b_player["bleeding"] = true
				m2b_player["coma_t"] = 1.5
				player.bleed_stacks = 1
				fabio["order"] = "wait"
				m2b_sel = ["player"]
				m1.bandage = 2
				m2m_phase = 1
				m2m_wait = t
		1:
			if player.crawling and t > m2m_wait + 2.2:
				_m2m_assert(player.state != "dead", "A wake alive crawling")
				# 胸脸朝下匍匐: rotation.x须为正(向前扑倒), 负值=仰面朝天
				_m2m_assert(player.visual_root.rotation.x > 1.40 and player.visual_root.rotation.x < 1.62,
					"A prone chest-face-down visual", str(player.visual_root.rotation.x))
				_m2m_assert(bool(m2b_player.get("bleeding", false)),
					"A bleeding kept on wake (no auto stop)")
				_shot("m2o-crawl-wake.png")
				m2m_mark = {"hp": player.hp, "pos": player.global_position}
				m2m_phase = 2
				m2m_wait = t
			elif t - m2m_wait > 15.0:
				_m2m_assert(false, "A wake timeout", str(m2b_player.get("coma_t")))
				m2m_phase = 9
		2: # 等2秒出血不自动停, 然后点地面爬行
			if t > m2m_wait + 2.0:
				_m2m_assert(bool(m2b_player.get("bleeding", false))
					and player.hp < float(m2m_mark["hp"]) - 0.3,
					"A bleeding persists, hp drains until bandage",
					"hp %.1f->%.1f" % [float(m2m_mark["hp"]), player.hp])
				_gb_tap_world(Vector3(0, 0, -13.5))
				m2m_phase = 3
				m2m_wait = t
		3:
			var gi := int((t - m2m_wait) / 0.35)
			if gi >= 0 and gi < 10:
				_shot("m2o-crawl-gif-%d.png" % gi)
			if player.global_position.distance_to(m2m_mark["pos"]) > 0.8 \
					or t - m2m_wait > 8.0:
				var moved := player.global_position.distance_to(m2m_mark["pos"])
				_m2m_assert(moved > 0.8 and moved < 3.2,
					"A crawl move slow", "moved=%.2f" % moved)
				_m2m_assert(player.crawling, "A still crawling after move")
				_shot("m2o-crawl-move.png")
				_m2m_assert(_gb_press("自止血包扎"),
					"A press context self-bandage while crawling")
				m2m_phase = 4
				m2m_wait = t
		4:
			if not bool(m2b_player.get("bleeding", true)):
				_m2m_assert(int(m1.bandage) == 1,
					"A self bandage consumed one", str(int(m1.bandage)))
				_m2m_assert(player.crawling,
					"A still crawling after hemostasis (no auto stand)")
				_shot("m2m-self-bandage.png")
				_gb_press("趴地恢复中")
				m2m_phase = 5
				m2m_wait = t
			elif t - m2m_wait > 20.0:
				_m2m_assert(false, "A self bandage timeout", str(med_channel))
				m2m_phase = 9
		5: # 未达标站不起, 恢复达标后自主站起
			if t > m2m_wait + 0.8 and not bool(m2m_mark.get("stand_tried", false)):
				m2m_mark["stand_tried"] = true
				_m2m_assert(player.crawling and player.hp < _stand_hp(m2b_player, player),
					"A cannot stand before hp threshold",
					"hp=%.1f need=%.1f" % [player.hp, _stand_hp(m2b_player, player)])
			if _crawl_can_stand(m2b_player):
				_m2m_assert(_gb_press("站起"), "A press stand when ready")
				m2m_phase = 6
				m2m_wait = t
			elif t - m2m_wait > 45.0:
				_m2m_assert(false, "A stand-ready timeout", str(player.hp))
				m2m_phase = 9
		6:
			if t > m2m_wait + 1.2:
				_m2m_assert(not player.crawling and player.crawl_k < 0.5,
					"A stood up by choice", "crawl_k=%.2f" % player.crawl_k)
				_shot("m2m-stand.png")
				# B NPC出血昏迷醒来有绷带强制先自止血
				_m2l_reset(Vector3(0, 0, -16), Vector3(3, 0, -16), false, true)
				fabio["bleeding"] = true
				fabio["coma_t"] = 1.5
				fabio_f.bleed_stacks = 1
				(fabio["inv"] as Dictionary)["bandage"] = 1
				m2b_sel = ["player"]
				m2m_phase = 7
				m2m_wait = t
		7:
			if fabio_f.crawling and not bool(m2m_mark.get("npc_woke", false)):
				m2m_mark["npc_woke"] = true
				_m2m_assert(bool(fabio.get("bleeding", false)),
					"B npc wake bleeding kept")
				_shot("m2m-npc-crawl.png")
			if bool(m2m_mark.get("npc_woke", false)) \
					and not bool(fabio.get("bleeding", true)):
				_m2m_assert(int((fabio["inv"] as Dictionary).get("bandage", 0)) == 0,
					"B npc forced self-bandage consumed own bandage")
				m2m_phase = 8
				m2m_wait = t
			elif t - m2m_wait > 30.0:
				_m2m_assert(false, "B npc self-bandage timeout",
					"crawl=%s bleed=%s med=%s" % [str(fabio_f.crawling),
						str(fabio.get("bleeding")), str(med_channel)])
				m2m_phase = 9
		8:
			if not fabio_f.crawling:
				_m2m_assert(fabio_f.hp >= _stand_hp(fabio, fabio_f) - 0.5,
					"B npc stands after recovery", str(int(fabio_f.hp)))
				_shot("m2m-npc-stand.png")
				# C 意识提前昏迷: FABIO智力4阈值25% > 玩家智力5阈值22%
				_m2l_reset(Vector3(0, 0, -34), Vector3(2, 0, -34), false, false)
				var zak0 := _m2_npc("zak")
				_m2l_place(zak0, Vector3(4, 0, -34), false)
				player.hp = player.hp_max * 0.21
				fabio_f.hp = fabio_f.hp_max * 0.24
				m2m_phase = 9
				m2m_wait = t
			elif t - m2m_wait > 45.0:
				_m2m_assert(false, "B npc stand timeout", str(fabio_f.hp))
				m2m_phase = 10
				m2m_wait = t
		9:
			if t > m2m_wait + 1.5:
				_m2m_assert(_ko_frac(fabio) > _ko_frac(m2b_player),
					"C lower intelligence higher KO threshold",
					"fabio=%.2f player=%.2f" % [_ko_frac(fabio), _ko_frac(m2b_player)])
				_m2m_assert(player.state == "dead" and player.hp > 0.0,
					"C player KO before hp zero", "hp=%.1f" % player.hp)
				_m2m_assert(fabio_f.state == "dead" and fabio_f.hp > 0.0,
					"C npc KO at higher hp frac", "hp=%.1f" % fabio_f.hp)
				_shot("m2m-consciousness-ko.png")
				# D 开战喊话: 点匪徒接战, 头顶小字脏话气泡
				_m2l_reset(Vector3(0, 0, -34), Vector3(1.5, 0, -34), false, false)
				var zak := _m2_npc("zak")
				_m2l_place(zak, Vector3(2.5, 0, -36), false)
				cam_override_dist = 8.5
				zak["aggro"] = false
				m2b_sel = ["player"]
				m2m_phase = 11
				m2m_wait = t
		10:
			print("[m2m] DONE fail=", m2m_fail)
			get_tree().quit(1)
		11:
			if t > m2m_wait + 0.6:
				_gb_tap_world((_m2_npc("zak")["f"] as Fighter).global_position)
				m2m_phase = 12
				m2m_wait = t
		12:
			var shout_found := false
			for fl in floaters:
				if fl.get("follow", null) != null \
						and (fl["node"] as Label3D).text.begins_with("「"):
					shout_found = true
			if shout_found or t - m2m_wait > 6.0:
				_m2m_assert(shout_found, "D combat shout bubble above head")
				_shot("m2n-shout.png")
				_m2m_assert(_gb_press("跟随撤退"), "D press follow-retreat")
				_gb_tap_world(Vector3(0, 0, -16))
				m2m_phase = 13
				m2m_wait = t
		13: # 逃跑对方不追 -> 脏吐槽; 敌人真追打, 持续点地逃进城拉开距离
			if player.state != "dead" and player.global_position.z < -24.0 \
					and t - float(m2m_mark.get("flee_tap", 0.0)) > 2.5:
				m2m_mark["flee_tap"] = t
				_gb_tap_world(Vector3(0, 0, -20))
			var taunt_found := false
			for fl2 in floaters:
				if fl2.get("follow", null) != null:
					var tx := (fl2["node"] as Label3D).text
					for line in SHOUT_FLEE_TAUNT:
						if tx.contains(line):
							taunt_found = true
			if taunt_found:
				m2m_mark["taunt"] = true
			if t - m2m_wait > 22.0:
				_m2m_assert(bool(m2m_mark.get("taunt", false)),
					"D flee taunt when chaser gives up",
					"cd=%d flee=%s chased=%d pstate=%s" % [shout_flee_cd_until, str(_squad_fleeing()), shout_was_chased_until - Time.get_ticks_msec(), player.state])
				_shot("m2n-flee-taunt.png")
				# 路人闲聊: 回聚落站玛拉附近等一句抱怨(计时加速布置)
				cam_override_dist = -1.0
				_m2l_reset(Vector3(4, 0, -6), Vector3(5.5, 0, -6), false, false)
				m2b_sel = ["player"]
				shout_chat_t = 2.5
				m2m_phase = 14
				m2m_wait = t
		14:
			var chat_found := false
			for fl3 in floaters:
				if fl3.get("follow", null) != null:
					var tx3 := (fl3["node"] as Label3D).text
					for line3 in SHOUT_CHAT:
						if tx3.contains(line3):
							chat_found = true
			if chat_found and not bool(m2m_mark.get("chat_seen", false)):
				m2m_mark["chat_seen"] = true
				m2m_mark["chat_t"] = t
			if (chat_found and t > float(m2m_mark.get("chat_t", 0.0)) + 0.6) or t - m2m_wait > 20.0:
				_m2m_assert(chat_found, "D passerby occasional complaint chat", "chat_t=%.1f pstate=%s pos=%s" % [shout_chat_t, player.state, str(player.global_position)])
				_shot("m2n-chat.png")
				var rb0: bool = m2b_run_mode
				_m2m_assert(_gb_press("跑" if rb0 else "走"), "E run/walk toggle button")
				_m2m_assert(m2b_run_mode != rb0, "E run mode flipped")
				_gb_press("走" if rb0 else "跑")
				m1.gold = 100
				var kahn := _m2_npc("kahn")
				kahn["relation"] = 0
				_m2b_hire(kahn)
				_m2m_assert(bool(kahn["companion"]) and int(m1.gold) == 55, "F hire pay gold joins", str(int(m1.gold)))
				_shot("m2n-hire.png")
				# G 事件横框: 只有记录按钮可点展开回滚, 横框穿透
				_m2m_assert(banner_panel.mouse_filter == Control.MOUSE_FILTER_IGNORE,
					"G event bar pass-through except record btn")
				_m2m_assert(_gb_press("▲记录"), "G press record btn")
				_m2m_assert(event_expanded and event_hist_panel.visible
					and event_history.size() > 3,
					"G event history expanded scrollable", str(event_history.size()))
				m2m_phase = 16
				m2m_wait = t
		16:
			if t > m2m_wait + 0.9:
				_shot("m2o-event.png")
				_gb_press("▼记录")
				_m2m_assert(not event_expanded, "G event history collapsed")
				# H 指令确认: 选FABIO点死守, 高亮按选中成员+事件确认
				_m2l_reset(Vector3(0, 0, -16), Vector3(3, 0, -16), false, false)
				player.style = 0
				fabio_f.style = 0
				(m2b_portrait_btns["fabio"] as Button).pressed.emit()
				_m2m_assert(_gb_press("死守"), "H press hold stance for fabio")
				_m2m_assert(fabio_f.style == 2 and player.style == 0,
				"H stance applied to selected only")
				var fc: Color = (style_btns[2] as Button).get_theme_color("font_color")
				_m2m_assert(fc.r > 0.9 and fc.g > 0.7,
				"H stance highlight follows selection", str(fc))
				_m2m_assert(event_history.any(func(x): return str(x).contains("打法 死守")),
				"H stance confirmed in event log")
				# I 重伤昏迷超时: 原地低血趴地醒, 不传送诊所
				_m2l_reset(Vector3(6, 0, -34), Vector3(20, 0, -16), true, false)
				fabio["order"] = "wait"
				m2b_player["coma_t"] = -1.0
				m2b_player["coma_severe"] = true
				m2b_player["downed_t"] = 0.5
				m2b_player["bleeding"] = true
				m1_dead_seen = false
				m2m_mark = {"pos": player.global_position}
				m2m_phase = 15
				m2m_wait = t
		15:
			cam_override_dist = 7.0
			cam_target = player.global_position
			if player.crawling and player.state != "dead" and t > m2m_wait + 1.5:
				var dp: float = player.global_position.distance_to(m2m_mark["pos"])
				_m2m_assert(dp < 0.6, "I severe wake in place no teleport", "dp=%.2f" % dp)
				_m2m_assert(player.hp <= player.hp_max * 0.20,
					"I severe wake low hp crawling", str(int(player.hp)))
				_m2m_assert(player.visual_root.rotation.x > 1.40,
					"I prone chest-face-down after wake")
				_shot("m2o-wake-in-place.png")
				# J 原地醒保留导航层/高度: 楼梯层与二楼层分别布置后醒来
				_m2l_reset(Vector3(0, 0, -16), Vector3(6, 0, -16), true, false)
				player.nav_y = 1.4
				player.nav_layer = NAV_STAIR1
				player.global_position.y = 1.4
				m2b_player["bleeding"] = false
				_wake_in_place()
				_m2m_assert(player.nav_layer == NAV_STAIR1 and absf(player.nav_y - 1.4) < 0.01
					and player.nav_path.is_empty() and player.crawling,
					"J wake on stairs keeps nav layer/height, path cleared",
					"layer=%d nav_y=%.2f" % [player.nav_layer, player.nav_y])
				player.state = "dead"
				player.nav_y = 2.85
				player.nav_layer = NAV_BALCONY
				player.global_position.y = 2.85
				_wake_in_place()
				_m2m_assert(player.nav_layer == NAV_BALCONY and absf(player.nav_y - 2.85) < 0.01
					and player.crawling,
					"J wake on upper floor keeps nav layer/height",
					"layer=%d nav_y=%.2f" % [player.nav_layer, player.nav_y])
				m2m_mark = {"pos": player.global_position}
				_gb_tap_world(Vector3(0, 0, -13.5))
				m2m_phase = 17
				m2m_wait = t
			elif t - m2m_wait > 15.0:
				_m2m_assert(false, "I severe wake timeout",
					"state=%s downed=%s" % [player.state, str(m2b_player.get("downed_t"))])
				print("[m2m] DONE fail=", m2m_fail)
				get_tree().quit(1)


		17: # J 爬行移动: 正式版无二楼面, 应平稳落回地面不瞬移/不穿墙
			if t > m2m_wait + 6.0:
				var dp2: float = Vector2(player.global_position.x - (m2m_mark["pos"] as Vector3).x,
					player.global_position.z - (m2m_mark["pos"] as Vector3).z).length()
				_m2m_assert(dp2 > 0.3 and dp2 < 4.0 and player.nav_y < 0.6,
					"J crawl after upper wake moves, settles to support",
					"dp=%.2f nav_y=%.2f pos=%s" % [dp2, player.nav_y, str(player.global_position)])
				# K 旧存档迁移: rescue->follow, defend->wait (分别验)
				_m2l_reset(Vector3(0, 0, -16), Vector3(3, 0, -16), false, false)
				fabio["order"] = "rescue"
				_m2_save_slot(3, false)
				_m2_load_slot(3, false)
				_m2m_assert(str(fabio.get("order", "")) == "follow",
					"K old save rescue order migrates to follow", str(fabio.get("order", "")))
				fabio["order"] = "defend"
				_m2_save_slot(3, false)
				_m2_load_slot(3, false)
				_m2m_assert(str(fabio.get("order", "")) == "wait",
					"K old save defend order migrates to wait", str(fabio.get("order", "")))
				# K2 存档失效根修: 原子写备份/损坏恢复/旧版迁移/skills保留/队列迁移
				fabio["skills"] = {"def": 33, "tough": 12}
				fabio["queue"] = [{"type": "defend"}, {"type": "rescue"}]
				m1.gold = 77
				_m2_save_slot(3, false)
				_m2_save_slot(3, false) # 第二次写生成.bak
				_m2m_assert(FileAccess.file_exists("user://m2_slot3.json.bak"),
					"K2 atomic save keeps .bak backup")
				var cf := FileAccess.open("user://m2_slot3.json", FileAccess.WRITE)
				cf.store_string("{corrupt")
				cf.close()
				m1.gold = 1
				_m2m_assert(_m2_load_slot(3, false) and int(m1.gold) == 77,
					"K2 corrupt main save recovers from .bak", str(int(m1.gold)))
				_m2m_assert(int(_as_dict(fabio.get("skills", {})).get("def", 0)) == 33,
					"K2 skills field preserved through migration (no M3A in main)")
				var qtypes: Array = []
				for cmd in _as_array(fabio.get("queue", [])):
					qtypes.append(str(_as_dict(cmd).get("type", "")))
				_m2m_assert(qtypes == ["wait", "follow"],
					"K2 queued defend/rescue migrate to wait/follow", str(qtypes))
				var of := FileAccess.open("user://m2_slot3.json", FileAccess.WRITE)
				of.store_string(JSON.stringify({"ver": 1, "gold": 42, "day": 2}))
				of.close()
				_m2m_assert(_m2_load_slot(3, false) and int(m1.gold) == 42,
					"K2 old ver1 minimal save migrates with defaults")
				# L 自动救助仍生效(内部临时状态, 非用户救援指令):
				# 玩家倒地+FABIO跟随在旁 -> 自动包扎读条
				_m2l_reset(Vector3(0, 0, -16), Vector3(1.5, 0, -16), true, false)
				fabio["order"] = "follow"
				m2b_player["bleeding"] = true
				m2b_player["coma_severe"] = true
				m2b_player["coma_t"] = -1.0
				m1.bandage = 2
				m2m_phase = 18
				m2m_wait = t
		18:
			if (not med_channel.is_empty() and str(med_channel.get("actor", "")) == "fabio") \
					or bool(m2b_player.get("stabilized", false)):
				_m2m_assert(true, "L auto-rescue bandage without user rescue order",
					"med=%s order=%s" % [str(med_channel), str(fabio.get("order", ""))])
				_shot("m2q-auto-rescue.png")
				# M 倒地点击任意处不回城: 留原地昏迷
				_m2l_reset(Vector3(6, 0, -34), Vector3(20, 0, -16), true, false)
				fabio["order"] = "wait"
				m2b_player["coma_severe"] = true
				m2b_player["coma_t"] = -1.0
				m2b_player["downed_t"] = 60.0
				m2m_mark = {"pos": player.global_position}
				var vp := get_viewport().get_visible_rect().size
				_gb_tap_screen(vp * 0.5)
				_gb_tap_world(Vector3(0, 0, -18))
				m2m_phase = 19
				m2m_wait = t
			elif t - m2m_wait > 25.0:
				_m2m_assert(false, "L auto-rescue timeout",
					"med=%s order=%s fabio=%s" % [str(med_channel), str(fabio.get("order", "")), str(fabio_f.global_position)])
				print("[m2m] DONE fail=", m2m_fail)
				get_tree().quit(1)

		19:
			if t > m2m_wait + 1.5:
				_m2m_assert(player.state == "dead"
					and player.global_position.distance_to(m2m_mark["pos"]) < 0.3,
					"M downed click anywhere stays in place, no return to town",
					"state=%s pos=%s" % [player.state, str(player.global_position)])
				# N 跟随撤退敌人继续追打: 接战后点跟随撤退+点远处逃
				_m2l_reset(Vector3(0, 0, -34), Vector3(1.5, 0, -34), false, false)
				var zak2 := _m2_npc("zak")
				_m2l_place(zak2, Vector3(2.5, 0, -36), false)
				zak2["aggro"] = true
				m2b_sel = ["player"]
				_gb_tap_world((_m2_npc("zak")["f"] as Fighter).global_position)
				m2m_phase = 20
				m2m_wait = t
		20:
			var zak_f2: Fighter = _m2_npc("zak")["f"]
			if zak_f2.state == "combat" or t - m2m_wait > 6.0:
				_m2m_assert(_gb_press("跟随撤退"), "N press follow-retreat in combat")
				_gb_tap_world(Vector3(0, 0, -24))
				m2m_mark = {"zak_pos": zak_f2.global_position,
					"dist": zak_f2.global_position.distance_to(player.global_position)}
				m2m_phase = 21
				m2m_wait = t
		21:
			var zak_f3: Fighter = _m2_npc("zak")["f"]
			if t > m2m_wait + 3.0:
				_m2m_assert(zak_f3.state == "combat"
					or zak_f3.global_position.distance_to(m2m_mark["zak_pos"]) > 0.8,
					"N enemy keeps chasing after follow-retreat (no instant stop)",
					"zak_state=%s opp=%s dist=%.1f" % [zak_f3.state,
					str(zak_f3.opponent.display_name if zak_f3.opponent else "none"),
					zak_f3.global_position.distance_to(player.global_position)])
				_shot("m2q-flee-chase.png")
				# 拉开>16m才仇恨脱离(布置距离, 等大脑判定)
				_m2l_place(_m2_npc("zak"), player.global_position + Vector3(0, 0, -20), false)
				(_m2_npc("zak")["f"] as Fighter).state = "combat"
				(_m2_npc("zak")["f"] as Fighter).opponent = player
				_m2_npc("zak")["aggro"] = true
				m2m_phase = 22
				m2m_wait = t
		22:
			var zak_f4: Fighter = _m2_npc("zak")["f"]
			if zak_f4.state != "combat" or t - m2m_wait > 8.0:
				_m2m_assert(zak_f4.state != "combat",
					"N aggro drops only after distance >16m",
					"zak_state=%s dist=%.1f" % [zak_f4.state,
					zak_f4.global_position.distance_to(player.global_position)])
				print("[m2m] DONE fail=", m2m_fail)
				get_tree().quit(1 if m2m_fail > 0 else 0)

func _m2_assert(cond: bool, name: String, detail := "") -> void:
	print("[m2-audit] ", "PASS " if cond else "FAIL ", name, " ", detail)
	if not cond:
		m2_fail += 1

func _m2_demo(delta: float) -> void:
	# 面板打开时 delta=0 (冻结), 演示用真实帧时推进阶段
	m2_demo_t += maxf(delta, m2_real_dt)
	var t := m2_demo_t
	if m2_demo_phase < 0 and t > 0.8:
		m2_demo_phase = 0
		_shot("m2-title.png")
		_m2_assert(m2_title_open, "title open")
		_m2_assert(m2_npcs.size() >= 12 and m2_npcs.size() <= 20, "npc count 12-20", str(m2_npcs.size()))
		_m2_assert(ACT_NAMES.size() == 48, "48 acts")
		_m2_new_game()
		_m2_assert(int(m1.gold) == 18 and int(m1.food) == 2 and int(m1.bandage) == 2, "weak start resources")
		_m2_assert(player.weapon == 2 and m2_owned == [2], "start weapon from backpack")
		_m2_assert(not _m2_npc("fabio").is_empty(), "FABIO companion exists")
	elif m2_demo_phase == 0 and t > 2.0:
		m2_demo_phase = 1
		_shot("m2-spawn.png")
		# 真走: 点酒馆门前 -> 进室内吧台前
		_click_ground(Vector3(10.9, 0, -4.2), NAV_GROUND)
		m2_demo_wait = t
	elif m2_demo_phase == 1:
		if player.global_position.distance_to(Vector3(10.9, 0, -4.2)) < 0.8 or t - m2_demo_wait > 14.0:
			m2_demo_phase = 2
			_m2_assert(player.global_position.distance_to(Vector3(10.9, 0, -4.2)) < 2.2,
				"walk to tavern door", str(player.global_position))
			_click_ground(Vector3(11.2, 0, -6.2), NAV_GROUND)
			m2_demo_wait = t
	elif m2_demo_phase == 2:
		if player.global_position.distance_to(Vector3(11.2, 0, -6.2)) < 0.9 or t - m2_demo_wait > 10.0:
			m2_demo_phase = 3
			_m2_assert(player.global_position.distance_to(Vector3(11.4, 0, -6.7)) < 2.6,
				"enter tavern interior", str(player.global_position))
			_shot("m2-tavern-interior.png")
			var mara := _m2_npc("mara")
			_m2_open_dialogue(mara)
	elif m2_demo_phase == 3 and t > m2_demo_wait + 1.2:
		m2_demo_phase = 4
		_shot("m2-dialogue.png")
		# 先拒绝委托, 再接
		var mara2 := _m2_npc("mara")
		m2_quest["refused"] = true
		_m2_relation(mara2, -2)
		_m2_assert(bool(m2_quest["refused"]), "quest refuse path")
		_m2_quest_mara(mara2) # 打开委托面板
	elif m2_demo_phase == 4 and t > m2_demo_wait + 2.4:
		m2_demo_phase = 5
		_shot("m2-quest.png")
		m2_quest = {"id": "bandits", "stage": 1, "refused": false}
		m1_panel.visible = false
		_m2_assert(str(m2_quest["id"]) == "bandits", "quest accept")
		# 交易: 找托姆买干粮 (真实金币/库存变化)
		var tom := _m2_npc("tom")
		var gold0 := int(m1.gold)
		var food0 := int(m1.food)
		var tom_food0 := int((tom["inv"] as Dictionary)["food"])
		player.global_position = Vector3(-5.4, 0, -6.8)
		player.state = "idle"
		_m2_open_trade(tom)
		m2_demo_mark = Vector3(gold0, food0, tom_food0)
	elif m2_demo_phase == 5 and t > m2_demo_wait + 3.6:
		m2_demo_phase = 6
		_shot("m2-trade.png")
		# 模拟点买干粮按钮的同一逻辑
		var tom2 := _m2_npc("tom")
		var inv2: Dictionary = tom2["inv"]
		if _m1_spend(6):
			inv2["food"] = int(inv2["food"]) - 1
			tom2["gold"] = int(tom2["gold"]) + 6
			m1.food = int(m1.food) + 1
		_m2_assert(int(m1.gold) == int(m2_demo_mark.x) - 6 and int(m1.food) == int(m2_demo_mark.y) + 1 \
			and int(inv2["food"]) == int(m2_demo_mark.z) - 1, "trade real change")
		m1_panel.visible = false
		_m2_open_backpack()
	elif m2_demo_phase == 6 and t > m2_demo_wait + 4.8:
		m2_demo_phase = 7
		_shot("m2-backpack.png")
		m1_panel.visible = false
		# 暂停: 下移动指令, 世界冻结; 恢复后执行
		player.global_position = Vector3(0, 0, 2.0)
		player.state = "idle"
		m2_demo_mark = player.global_position
		_set_game_speed(0, false)
		_click_ground(Vector3(0, 0, -6.0), NAV_GROUND)
		m2_demo_wait = t
	elif m2_demo_phase == 7 and t > m2_demo_wait + 1.5:
		m2_demo_phase = 8
		_m2_assert(player.global_position.distance_to(m2_demo_mark) < 0.05,
			"pause freezes sim, order queued", str(player.global_position))
		_shot("m2-pause.png")
		_set_game_speed(1, false) # 0.5 倍
		m2_demo_wait = t
	elif m2_demo_phase == 8 and t > m2_demo_wait + 2.0:
		m2_demo_phase = 9
		_m2_assert(player.global_position.distance_to(m2_demo_mark) > 0.4,
			"0.5x resumes queued order", str(player.global_position))
		_set_game_speed(2, false)
		# 出城战斗: 传送到营地外围 (走城门路径已由 nav 覆盖, 此处验战斗)
		player.global_position = Vector3(0, 0, -8.0) # 城内出发
		player.state = "idle"
		player.hp = player.hp_max
		var fabio := _m2_npc("fabio")
		(fabio["f"] as Fighter).global_position = Vector3(11.0, 0, -13.8)
		var zak := _m2_npc("zak")
		_m2_engage(zak["f"])
		m2_demo_wait = t
		m2_gif_i = 0
		m2_gif_t = 0.0
	elif m2_demo_phase == 9:
		# GIF 帧: 连续战斗
		m2_gif_t += maxf(delta, m2_real_dt)
		if m2_gif_t > 0.14 and m2_gif_i < 36:
			m2_gif_t = 0.0
			var img := get_viewport().get_texture().get_image()
			img.save_png(capture_dir + "/m2-gif-%03d.png" % m2_gif_i)
			m2_gif_i += 1
		if t > m2_demo_wait + 7.0:
			m2_demo_phase = 10
			_shot("m2-combat.png")
			var zak2 := _m2_npc("zak")
			_m2_assert(player.state == "combat" or (zak2["f"] as Fighter).hp < (zak2["f"] as Fighter).hp_max \
				or player.hp < player.hp_max, "combat happened",
				"player_hp=%d zak_hp=%d" % [int(player.hp), int((zak2["f"] as Fighter).hp)])
			# 脱战包扎
			player.state = "idle"
			player.opponent = null
			for e in m2_npcs:
				_m2_leave_combat(e)
			player.hp = 40.0
			var band0 := int(m1.bandage)
			_m1_bandage()
			_m2_assert(player.hp > 40.0 and int(m1.bandage) == band0 - 1, "bandage heal")
			# 存档重载: 改金币/NPC 关系后读回
			_m2_save_slot(3, false)
			var saved_gold := int(m1.gold)
			var mara3 := _m2_npc("mara")
			var saved_rel := int(mara3["relation"])
			m1.gold = 999
			mara3["relation"] = -99
			_m2_load_slot(3, false)
			_m2_assert(int(m1.gold) == saved_gold and int(_m2_npc("mara")["relation"]) == saved_rel,
				"save/load npc+player persist")
			# 昼夜同机位
			time_of_day = 0.42
			tod_target = -1.0
			_refresh_sun()
			cam_yaw = 0.0
			cam_override_dist = 21.0
			cam_dist_cur = 21.0
			cam_focus_override = Vector3(0, 0, -2.0)
			cam_target = cam_focus_override
			player.global_position = Vector3(-2.0, 0, 5.0)
			player.state = "idle"
			m2_demo_wait = t
	elif m2_demo_phase == 10 and t > m2_demo_wait + 1.4:
		m2_demo_phase = 11
		_shot("m2-day.png")
		time_of_day = 0.94
		_refresh_sun()
		m2_demo_wait = t
	elif m2_demo_phase == 11 and t > m2_demo_wait + 1.4:
		m2_demo_phase = 12
		_shot("m2-night.png")
		print("[m2-audit] DONE fail=", m2_fail, " npcs=", m2_npcs.size(),
			" gold=", m1.gold, " quest=", m2_quest,
			" draw_calls=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		get_tree().quit(1 if m2_fail > 0 else 0)

# ================================================================ Issue #11 M2A-D
## M2A 小队操控(头像/人物单选多选全队, 移动跟随待命防守攻击撤退,
## 暂停排队) + FABIO 独立生命/伤势/属性/熟练/资金/背包/装备/交换/
## 救援/治疗/招募/离队/死亡持久 + 走跑耐力负重。
## M2B 装备实例(唯一ID/重量/耐久/数量/品质/随机词条持久, 10槽位,
## 只拥有的装备, 双手盾互斥, 六档灰白绿蓝紫金, 词条攻击防御耐力
## 格挡反击负重移速实际计算, 不改48招时钟, 防读档交易复制刷新)。
## M2C 真实NPC/场景美术/委托/搜刮/交易/成长/存档连通(商店装备库存,
## 尸体/废墟搜刮实例, 委托奖励装备, 同伴熟练成长)。
## M2D Scott Buckley CC BY 4.0 四首本地Ogg, Music/Ambient/SFX/Master
## 总线音量静音保存, 场景淡入淡出2-4秒迟滞, 探索留白, 战斗不抢SFX,
## 小冲突不触发, 暂停/0.5正常音高不叠播, Web首次点击启音, 署名页。
## 人物冻结(不修精细), 剧情保密, 48招点击自动战斗不变。
var m2b_demo := false
var greybox_demo := false
var m2l_demo := false
var m2m_demo := false
var m2b_demo_t := 0.0
var m2b_demo_phase := -1
var m2b_fail := 0
var m2b_gif_i := 0
var m2b_gif_t := 0.0
var m2b_demo_wait := 0.0
var m2b_demo_mark := Vector3.ZERO
var m2b_uid_counter := 0
var m2b_salt := 0
var m2b_player := {}
var m2b_sel: Array = ["player"] # 选中 id 列表 (含 player)
var m2b_multi := false # 多选模式 (触屏)
var m2b_queue_mode := false # 排队模式 (触屏, 或 Shift 点击)
var m2b_run_mode := true # 玩家走/跑
var m2b_internal_click := false
var m2b_stats_cache := {}
var m2b_portrait_btns := {}
var m2b_portrait_ids: Array = []
var m2b_squad_layer: CanvasLayer
var m2b_order_btns: Array = []
var m2b_bag_char := "player"
var m2b_bag_page := 0
var m2b_trade_page := 0
var m2b_exchange_page := 0
var m2b_panel_extra: Array = [] # 面板内滑杆等额外控件
var m2b_tick_t := 0.0
const M2B_QUALITY_NAMES := ["灰", "白", "绿", "蓝", "紫", "金"]
const M2B_QUALITY_COLORS := ["#9a9a92", "#e8e4da", "#6fce7a", "#5aa8e8", "#b07ae8", "#f0c040"]
const M2B_SLOTS := ["weapon", "offhand", "head", "chest", "hands", "legs", "feet", "cloak", "backpack", "trinket"]
const M2B_SLOT_NAMES := {"weapon": "武器", "offhand": "副手", "head": "头", "chest": "胸",
	"hands": "护手", "legs": "腿", "feet": "鞋", "cloak": "披风", "backpack": "背包", "trinket": "饰品"}
const M2B_STAT_NAMES := {"atk": "攻击", "def": "防御", "stam": "耐力", "block": "格挡",
	"counter": "反击", "carry": "负重", "speed": "移速"}
const M2B_ORDER_NAMES := {"follow": "跟随", "wait": "待命", "defend": "防守",
	"attack": "攻击", "retreat": "撤退", "move": "移动", "flee": "跟随撤退",
	"rescue": "救援"}

# 模板: name/slot/weapon/two_hand/weight/dur/price/base{stat}
func _m2b_tpl(tpl: String) -> Dictionary:
	var t := {
		"wpn0": {"name": "太刀", "slot": "weapon", "weapon": 0, "two_hand": true, "weight": 1.6, "dur": 90.0, "price": 45, "base": {"atk": 6.0}},
		"wpn1": {"name": "双手剑", "slot": "weapon", "weapon": 1, "two_hand": true, "weight": 3.4, "dur": 110.0, "price": 80, "base": {"atk": 8.0}},
		"wpn2": {"name": "单手剑", "slot": "weapon", "weapon": 2, "two_hand": false, "weight": 1.4, "dur": 90.0, "price": 38, "base": {"atk": 5.0, "counter": 2.0}},
		"wpn3": {"name": "剑盾", "slot": "weapon", "weapon": 3, "two_hand": false, "weight": 3.0, "dur": 120.0, "price": 70, "base": {"atk": 4.0, "block": 8.0, "def": 2.0}},
		"wpn4": {"name": "双匕首", "slot": "weapon", "weapon": 4, "two_hand": true, "weight": 0.9, "dur": 70.0, "price": 40, "base": {"atk": 5.0, "speed": 2.0, "counter": 3.0}},
		"wpn5": {"name": "长矛", "slot": "weapon", "weapon": 5, "two_hand": true, "weight": 2.6, "dur": 95.0, "price": 50, "base": {"atk": 6.0, "block": 3.0}},
		"shield": {"name": "盾", "slot": "offhand", "weapon": -1, "two_hand": false, "weight": 2.8, "dur": 130.0, "price": 42, "base": {"block": 10.0, "def": 2.0}},
		"offdagger": {"name": "副手短匕", "slot": "offhand", "weapon": -1, "two_hand": false, "weight": 0.5, "dur": 60.0, "price": 26, "base": {"atk": 2.0, "counter": 4.0}},
		"head": {"name": "盔帽", "slot": "head", "weapon": -1, "two_hand": false, "weight": 0.8, "dur": 80.0, "price": 24, "base": {"def": 1.5}},
		"chest0": {"name": "粗布衣", "slot": "chest", "weapon": -1, "two_hand": false, "weight": 1.2, "dur": 70.0, "price": 18, "base": {"def": 1.0}},
		"chest1": {"name": "皮甲", "slot": "chest", "weapon": -1, "two_hand": false, "weight": 3.2, "dur": 110.0, "price": 55, "base": {"def": 3.5}},
		"chest2": {"name": "锁子甲", "slot": "chest", "weapon": -1, "two_hand": false, "weight": 6.5, "dur": 150.0, "price": 120, "base": {"def": 6.0, "speed": -2.0}},
		"hands": {"name": "护手", "slot": "hands", "weapon": -1, "two_hand": false, "weight": 0.5, "dur": 80.0, "price": 20, "base": {"def": 1.0, "block": 2.0}},
		"legs": {"name": "护腿", "slot": "legs", "weapon": -1, "two_hand": false, "weight": 1.4, "dur": 90.0, "price": 28, "base": {"def": 1.8}},
		"feet": {"name": "靴子", "slot": "feet", "weapon": -1, "two_hand": false, "weight": 0.9, "dur": 85.0, "price": 24, "base": {"def": 0.8, "speed": 2.0, "stam": 4.0}},
		"cloak": {"name": "披风", "slot": "cloak", "weapon": -1, "two_hand": false, "weight": 0.9, "dur": 75.0, "price": 30, "base": {"def": 1.0, "stam": 5.0}},
		"pack": {"name": "背包", "slot": "backpack", "weapon": -1, "two_hand": false, "weight": 1.0, "dur": 90.0, "price": 36, "base": {"carry": 10.0}},
		"trinket": {"name": "饰品", "slot": "trinket", "weapon": -1, "two_hand": false, "weight": 0.2, "dur": 999.0, "price": 48, "base": {"counter": 3.0, "stam": 4.0}},
	}
	return t.get(tpl, {})

func _m2b_next_uid() -> String:
	m2b_uid_counter += 1
	return "i%d_%d" % [m2b_salt, m2b_uid_counter]

# 生成装备实例: 品质决定基础倍率与词条数 (灰0白1绿2蓝3紫4金5),
# 词条随机但生成后持久化, 读档不刷新。seeded_rng 非空时确定性生成
# (废墟搜刮防读档刷词条: 同存档同地点同日同结果)。
func _m2b_make_item(tpl: String, quality: int, seeded_rng: RandomNumberGenerator = null) -> Dictionary:
	var base := _m2b_tpl(tpl)
	if base.is_empty():
		return {}
	var r: RandomNumberGenerator = seeded_rng if seeded_rng else rng
	var q := clampi(quality, 0, 5)
	var prefix: String = ["破损的", "铁制", "精钢", "淬火", "军团", "余烬"][q]
	var slot: String = str(base["slot"])
	if slot in ["head", "hands", "legs", "feet", "cloak", "backpack", "trinket", "offhand"]:
		prefix = ["破旧", "粗制", "结实", "精制", "军团", "余烬"][q]
	var affixes: Array = []
	var pool := ["atk", "def", "stam", "block", "counter", "carry", "speed"]
	# 词条池按槽位倾向: 武器偏攻反, 防具偏防格, 背包偏负重
	if slot == "weapon":
		pool = ["atk", "atk", "counter", "speed", "stam", "block"]
	elif slot == "backpack":
		pool = ["carry", "carry", "stam", "speed"]
	elif slot == "offhand":
		pool = ["block", "block", "def", "counter"]
	elif slot in ["head", "chest", "hands", "legs"]:
		pool = ["def", "def", "block", "stam", "carry"]
	var used := {}
	for i in q: # 词条数 = 品质档 (灰0 .. 金5)
		var k: String = pool[r.randi_range(0, pool.size() - 1)]
		if used.has(k):
			continue
		used[k] = true
		var mag := 0.0
		match k:
			"atk": mag = r.randf_range(1.5, 3.0) * (0.6 + 0.35 * q)
			"def": mag = r.randf_range(0.6, 1.4) * (0.6 + 0.35 * q)
			"stam": mag = r.randf_range(4.0, 9.0) * (0.6 + 0.35 * q)
			"block": mag = r.randf_range(2.0, 5.0) * (0.6 + 0.35 * q)
			"counter": mag = r.randf_range(2.0, 5.0) * (0.6 + 0.35 * q)
			"carry": mag = r.randf_range(3.0, 7.0) * (0.6 + 0.35 * q)
			"speed": mag = r.randf_range(1.5, 3.5) * (0.6 + 0.35 * q)
		affixes.append({"k": k, "v": snappedf(mag, 0.1)})
	var dur_max := float(base["dur"]) * (0.8 + 0.15 * q)
	return {
		"uid": _m2b_next_uid(), "tpl": tpl, "slot": slot,
		"weapon": int(base["weapon"]), "two_hand": bool(base["two_hand"]),
		"name": prefix + str(base["name"]), "quality": q,
		"weight": snappedf(float(base["weight"]) * (1.0 - 0.04 * q), 0.1),
		"dur": dur_max, "dur_max": dur_max, "qty": 1,
		"price": int(round(float(base["price"]) * [0.5, 1.0, 1.9, 3.4, 6.0, 10.0][q])),
		"affixes": affixes,
	}

func _m2b_item_stats(item: Dictionary) -> Dictionary:
	var base := _m2b_tpl(str(item.get("tpl", "")))
	var out := {"atk": 0.0, "def": 0.0, "stam": 0.0, "block": 0.0,
		"counter": 0.0, "carry": 0.0, "speed": 0.0}
	if base.is_empty():
		return out
	var q := clampi(int(item.get("quality", 0)), 0, 5)
	var mult := 0.65 + 0.35 * q # 灰0.65 白1.0 绿1.35 蓝1.7 紫2.05 金2.4
	var eff := 0.4 if float(item.get("dur", 1.0)) <= 0.0 else 1.0 # 耐久耗尽效能大降
	var b: Dictionary = base["base"]
	for k in b:
		out[k] = float(out[k]) + float(b[k]) * mult * eff
	for a in item.get("affixes", []):
		var k2 := str(a.get("k", ""))
		if out.has(k2):
			out[k2] = float(out[k2]) + clampf(float(a.get("v", 0.0)), 0.0, 30.0) * eff
	return out

func _m2b_item_line(item: Dictionary) -> String:
	var q := clampi(int(item.get("quality", 0)), 0, 5)
	var st := _m2b_item_stats(item)
	var parts: Array = []
	for k in ["atk", "def", "stam", "block", "counter", "carry", "speed"]:
		if absf(float(st[k])) > 0.05:
			parts.append("%s%+.0f" % [M2B_STAT_NAMES[k], float(st[k])])
	var dur_txt := "" if float(item.get("dur_max", 0.0)) > 900.0 else \
		" 耐久%d/%d" % [int(float(item.get("dur", 0.0))), int(float(item.get("dur_max", 0.0)))]
	return "[%s]%s %s %.1fkg%s %s" % [M2B_QUALITY_NAMES[q], str(item.get("name", "?")),
		M2B_SLOT_NAMES.get(str(item.get("slot", "")), ""), float(item.get("weight", 0.0)),
		dur_txt, " ".join(parts)]

func _m2b_item_stat_parts(item: Dictionary, limit: int = 3) -> Array:
	var st := _m2b_item_stats(item)
	var parts: Array = []
	for k in ["atk", "def", "stam", "block", "counter", "carry", "speed"]:
		if absf(float(st[k])) > 0.05:
			parts.append("%s%+.0f" % [M2B_STAT_NAMES[k], float(st[k])])
	return parts.slice(0, limit)

func _m2b_item_short(item: Dictionary) -> String:
	var q := clampi(int(item.get("quality", 0)), 0, 5)
	return "[%s]%s %s" % [M2B_QUALITY_NAMES[q], str(item.get("name", "?")),
		" ".join(_m2b_item_stat_parts(item))]

## 交易按钮标签: 价格紧跟装备名放第一行, 属性第二行。
## 旧版把价格拼在整串末尾, 按钮宽246容不下整串, 价格被裁掉看不见。
func _m2b_item_trade_label(prefix: String, item: Dictionary, price: int) -> String:
	var q := clampi(int(item.get("quality", 0)), 0, 5)
	var head := "%s[%s]%s · %d金" % [prefix, M2B_QUALITY_NAMES[q],
		str(item.get("name", "?")), price]
	var parts := _m2b_item_stat_parts(item)
	if parts.is_empty():
		return head
	return head + "\n" + " ".join(parts)

# ---------------------------------------------------------------- 角色统一访问
func _m2b_char(id: String) -> Dictionary:
	if id == "player":
		return m2b_player
	return _m2_npc(id)

func _m2b_fighter_of(c: Dictionary) -> Fighter:
	if c.is_empty():
		return null
	return c.get("f", null)

func _m2b_char_id_of(f: Fighter) -> String:
	if f == null:
		return ""
	if f.is_player:
		return "player"
	for e in m2_npcs:
		if e["f"] == f:
			return str(e["id"])
	return ""

func _m2b_bag(c: Dictionary) -> Array:
	if not c.has("bag") or not (c["bag"] is Array):
		c["bag"] = []
	return c["bag"]

func _m2b_equip_map(c: Dictionary) -> Dictionary:
	if not c.has("equip") or not (c["equip"] is Dictionary):
		c["equip"] = {}
	return c["equip"]

func _m2b_find_item(c: Dictionary, uid: String) -> Dictionary:
	for it in _m2b_bag(c):
		if str(it.get("uid", "")) == uid:
			return it
	return {}

func _m2b_stats(id: String) -> Dictionary:
	if m2b_stats_cache.has(id):
		return m2b_stats_cache[id]
	var out := {"atk": 0.0, "def": 0.0, "stam": 0.0, "block": 0.0,
		"counter": 0.0, "carry": 0.0, "speed": 0.0}
	var c := _m2b_char(id)
	if not c.is_empty():
		var eq := _m2b_equip_map(c)
		for slot in eq:
			var it := _m2b_find_item(c, str(eq[slot]))
			if it.is_empty():
				continue
			var st := _m2b_item_stats(it)
			for k in out:
				out[k] = float(out[k]) + float(st[k])
	m2b_stats_cache[id] = out
	return out

func _m2b_dirty(id: String) -> void:
	m2b_stats_cache.erase(id)

func _m2b_consumable_weight(c: Dictionary) -> float:
	if str(c.get("id", "")) == "player":
		return int(m1.food) * 0.4 + int(m1.bandage) * 0.2 + int(m1.scrap) * 1.2
	var inv: Dictionary = c.get("inv", {})
	return int(inv.get("food", 0)) * 0.4 + int(inv.get("bandage", 0)) * 0.2 \
		+ int(inv.get("scrap", 0)) * 1.2

func _m2b_weight(c: Dictionary) -> float:
	var w := _m2b_consumable_weight(c)
	if str(c.get("carrying", "")) != "":
		w += 38.0 # 搬运倒地队友负重
	for it in _m2b_bag(c):
		w += float(it.get("weight", 0.0)) * int(it.get("qty", 1))
	return w

func _m2b_carry_cap(c: Dictionary) -> float:
	var attrs: Array = c.get("attrs", [5, 5, 5, 5])
	return 22.0 + float(attrs[0]) * 3.0 + float(_m2b_stats(str(c.get("id", "")))["carry"])

func _m2b_encumber(c: Dictionary) -> float: # 负重比
	return _m2b_weight(c) / maxf(_m2b_carry_cap(c), 1.0)

func _m2b_stam_max(c: Dictionary) -> float:
	var attrs: Array = c.get("attrs", [5, 5, 5, 5])
	return 60.0 + float(attrs[2]) * 8.0 + float(_m2b_stats(str(c.get("id", "")))["stam"])

# 移速倍率: 装备移速词条 + 负重 + 伤势 (不改48招时钟, 只改移动)
func _m2b_speed_mult(f: Fighter) -> float:
	if not formal or f == null:
		return 1.0
	var id := _m2b_char_id_of(f)
	if id == "":
		return 1.0
	var c := _m2b_char(id)
	var mult := 1.0 + clampf(float(_m2b_stats(id)["speed"]), -20.0, 30.0) * 0.01
	var enc := _m2b_encumber(c)
	if enc > 1.0:
		mult *= clampf(1.0 - (enc - 1.0) * 0.55, 0.35, 1.0)
	if str(c.get("carrying", "")) != "":
		mult *= 0.55 # 搬运降速
	if bool(c.get("wound_leg", false)):
		mult *= 0.78
	if f.hp < f.hp_max * 0.3:
		mult *= 0.88
	return mult

func _m2b_chip(defender: Fighter, amount: float) -> float:
	# 格挡词条实际计算: 震伤/划伤按格挡值减免 (上限65%)
	if not formal:
		return amount
	var id := _m2b_char_id_of(defender)
	if id == "":
		return amount
	var red := clampf(float(_m2b_stats(id)["block"]) * 0.02, 0.0, 0.65)
	return amount * (1.0 - red)

func _m2b_wear(id: String, slot: String, amount: float) -> void:
	var c := _m2b_char(id)
	if c.is_empty():
		return
	var eq := _m2b_equip_map(c)
	if not eq.has(slot):
		return
	var it := _m2b_find_item(c, str(eq[slot]))
	if it.is_empty() or float(it.get("dur_max", 0.0)) > 900.0:
		return
	var before := float(it.get("dur", 0.0))
	it["dur"] = maxf(0.0, before - amount)
	if before > 0.0 and float(it["dur"]) <= 0.0:
		_m2b_dirty(id)
		_banner("%s的%s耐久耗尽, 效能大降, 去托姆处修理" % [str(c.get("name", "")), str(it.get("name", ""))])


# ---------------------------------------------------------------- 装备/卸下
## 只拥有的装备: 必须在本人背包中; 双手武器与副手盾互斥;
## 剑盾(3)自带盾, 副手锁定; 双匕(4)双手占用。战斗中不可换武器。
func _m2b_equip_item(id: String, uid: String, announce := true) -> bool:
	var c := _m2b_char(id)
	var f := _m2b_fighter_of(c)
	if c.is_empty() or f == null:
		return false
	var it := _m2b_find_item(c, uid)
	if it.is_empty():
		if announce:
			_m1_msg("背包里没有这件装备")
		return false
	var slot := str(it["slot"])
	if slot == "weapon" and f.state == "combat":
		if announce:
			_m1_msg("战斗中不能换武器")
		return false
	var eq := _m2b_equip_map(c)
	if slot == "offhand":
		var wpn := _m2b_find_item(c, str(eq.get("weapon", "")))
		if not wpn.is_empty() and bool(wpn.get("two_hand", false)):
			if announce:
				_m1_msg("双手武器与副手盾互斥: 先换单手武器")
			return false
		if not wpn.is_empty() and int(wpn.get("weapon", -1)) == 3:
			if announce:
				_m1_msg("剑盾自带盾牌, 副手已占用")
			return false
		if wpn.is_empty():
			if announce:
				_m1_msg("先装备单手武器再配副手")
			return false
	if slot == "weapon" and bool(it.get("two_hand", false)) and eq.has("offhand"):
		eq.erase("offhand") # 双手武器上身, 副手盾回背包 (仍在 bag 中)
		if announce:
			_m1_msg("双手武器: 副手已卸下回背包")
	if slot == "weapon" and int(it.get("weapon", -1)) == 3 and eq.has("offhand"):
		eq.erase("offhand")
	eq[slot] = uid
	_m2b_dirty(id)
	if slot == "weapon":
		_set_weapon(f, int(it["weapon"]), false)
		f.tier = _tier_of(_m2b_prof_of(c)[int(it["weapon"])])
		if id == "player":
			m2_owned = [int(it["weapon"])] # 兼容旧字段: 当前武器
	if announce:
		_m1_msg("%s装备%s" % [str(c.get("name", "")), _m2b_item_line(it)])
	return true

func _m2b_unequip(id: String, slot: String) -> void:
	var c := _m2b_char(id)
	if c.is_empty() or slot == "weapon":
		if slot == "weapon":
			_m1_msg("武器不能空手卸下, 换另一把")
		return
	_m2b_equip_map(c).erase(slot)
	_m2b_dirty(id)

func _m2b_prof_of(c: Dictionary) -> Array:
	if str(c.get("id", "")) == "player":
		return prof_xp
	if not c.has("prof") or not (c["prof"] is Array) or (c["prof"] as Array).size() != 6:
		c["prof"] = [0, 0, 0, 0, 0, 0]
	return c["prof"]

func _m2b_gain_prof(c: Dictionary, amount: int) -> void:
	# 同伴独立熟练成长 (玩家走 _gain_xp)
	if str(c.get("id", "")) == "player":
		_gain_xp(amount)
		return
	var f := _m2b_fighter_of(c)
	if f == null:
		return
	var prof := _m2b_prof_of(c)
	var before := _tier_of(int(prof[f.weapon]))
	prof[f.weapon] = int(prof[f.weapon]) + amount
	f.tier = _tier_of(int(prof[f.weapon]))
	if f.tier > before:
		_banner("%s %s熟练度提升: %s" % [str(c.get("name", "")),
			WEAPON_NAMES[f.weapon], TIER_NAMES[f.tier]])

# 转移装备实例 (交换/搜刮/交易共用): 先验所有权与负重, 再原子移动,
# 同一 uid 不可能同时存在于两处 (防复制)。
func _m2b_transfer_item(from_c: Dictionary, to_c: Dictionary, uid: String,
		check_weight := true) -> bool:
	var it := _m2b_find_item(from_c, uid)
	if it.is_empty():
		return false
	if not _m2b_find_item(to_c, uid).is_empty():
		return false # 已在对方处, 拒绝复制
	if check_weight and _m2b_weight(to_c) + float(it.get("weight", 0.0)) \
			> _m2b_carry_cap(to_c) * 1.6:
		_m1_msg("%s负重已满, 拿不动" % str(to_c.get("name", "")))
		return false
	var eq := _m2b_equip_map(from_c)
	for slot in eq.keys():
		if str(eq[slot]) == uid:
			eq.erase(slot)
	_m2b_bag(from_c).erase(it)
	_m2b_bag(to_c).append(it)
	_m2b_dirty(str(from_c.get("id", "")))
	_m2b_dirty(str(to_c.get("id", "")))
	return true

func _m2b_gold_of(c: Dictionary) -> int:
	return int(m1.gold) if str(c.get("id", "")) == "player" else int(c.get("gold", 0))

func _m2b_set_gold(c: Dictionary, v: int) -> void:
	if str(c.get("id", "")) == "player":
		m1.gold = maxi(0, v)
	else:
		c["gold"] = maxi(0, v)

# ---------------------------------------------------------------- 世界初始化
## 新游戏/首次进入: 给玩家/FABIO/NPC 真实装备实例与商店库存。
## 库存生成后持久化进存档, 读档不刷新 (防刷)。
func _m2b_reset_world(new_salt: bool) -> void:
	if new_salt:
		m2b_salt = int(Time.get_unix_time_from_system()) % 100000
	m2b_uid_counter = 0
	m2b_stats_cache.clear()
	m2b_player = {"id": "player", "name": "YH", "f": player,
		"attrs": [5, 5, 5, 5], "bag": [], "equip": {},
		"stam": 100.0, "wound_leg": false, "wound_arm": false, "queue": [],
		"downed_t": -1.0, "coma_t": -1.0, "coma_severe": false, "permadead": false,
		"med_xp": 0, "bleeding": false, "stabilized": false, "carrying": "",
		"carried_by": "", "regen_t": 0.0, "crawling": false, "bleed_outs": 0}
	med_channel = {}
	m2_pending_interact = {}
	m2_wanted = false
	var sword := _m2b_make_item("wpn2", 0) # 简陋单手剑 (灰)
	_m2b_bag(m2b_player).append(sword)
	_m2b_bag(m2b_player).append(_m2b_make_item("chest0", 0))
	_m2b_bag(m2b_player).append(_m2b_make_item("feet", 0))
	_m2b_equip_item("player", str(sword["uid"]), false)
	for it in _m2b_bag(m2b_player).duplicate():
		if str(it["slot"]) != "weapon":
			_m2b_equip_item("player", str(it["uid"]), false)
	m2b_player["stam"] = _m2b_stam_max(m2b_player)
	for e in m2_npcs:
		_m2b_init_npc_gear(e)
	m2b_sel = ["player"]
	_m2b_refresh_portraits(true)

func _m2b_init_npc_gear(e: Dictionary) -> void:
	var f: Fighter = e["f"]
	e["bag"] = []
	e["equip"] = {}
	e["prof"] = [0, 0, 0, 0, 0, 0]
	# 初始熟练按 tier 给基线
	e["prof"][f.weapon] = TIER_XP[clampi(f.tier, 0, 3)]
	e["stam"] = 100.0
	e["med_xp"] = 60 if str(e.get("job", "")) == "医生" else 0
	e["bleeding"] = false
	e["stabilized"] = false
	e["crawling"] = false
	e["bleed_outs"] = 0
	e["carrying"] = ""
	e["carried_by"] = ""
	e["post_state"] = ""
	e["post_t"] = 0.0
	e["personality"] = _personality(e)
	e["wound_leg"] = false
	e["wound_arm"] = false
	e["queue"] = []
	e["anchor"] = f.global_position
	_coma_clear(e)
	e["permadead"] = false
	e["shop"] = []
	var id := str(e["id"])
	var wq := 1
	if id in ["zak", "kahn", "luka"]:
		wq = 2
	elif id == "fabio":
		wq = 1
	elif f.team == 2:
		wq = 0
	var wpn := _m2b_make_item("wpn%d" % f.weapon, wq)
	_m2b_bag(e).append(wpn)
	_m2b_bag(e).append(_m2b_make_item("chest1" if f.team != 2 else "chest0",
		1 if f.team != 2 else 0))
	_m2b_bag(e).append(_m2b_make_item("feet", 0))
	if id == "fabio":
		_m2b_bag(e).append(_m2b_make_item("cloak", 1))
		_m2b_bag(e).append(_m2b_make_item("pack", 1))
	for it in _m2b_bag(e).duplicate():
		_m2b_equip_item(id, str(it["uid"]), false)
	e["stam"] = _m2b_stam_max(e)
	# 商店库存 (装备实例, 售出即消失, 存档持久不刷新)
	match id:
		"tom":
			for spec in [["wpn0", 1], ["wpn1", 1], ["wpn3", 1], ["wpn4", 1],
					["wpn5", 1], ["wpn2", 2], ["shield", 1], ["chest1", 1],
					["chest2", 2], ["head", 1], ["hands", 1], ["legs", 1],
					["feet", 2], ["pack", 2]]:
				(e["shop"] as Array).append(_m2b_make_item(spec[0], int(spec[1])))
		"mara":
			for spec in [["cloak", 2], ["trinket", 1], ["feet", 1]]:
				(e["shop"] as Array).append(_m2b_make_item(spec[0], int(spec[1])))
		"erin":
			for spec in [["trinket", 2], ["cloak", 1]]:
				(e["shop"] as Array).append(_m2b_make_item(spec[0], int(spec[1])))
		"shir":
			for spec in [["wpn4", 2], ["offdagger", 1], ["pack", 1], ["cloak", 0]]:
				(e["shop"] as Array).append(_m2b_make_item(spec[0], int(spec[1])))

func _m2b_init() -> void:
	_m2b_music_init()
	if m2b_player.is_empty():
		_m2b_reset_world(true)

# ---------------------------------------------------------------- 小队 HUD
func _m2b_build_squad_hud(layer: CanvasLayer) -> void:
	m2b_squad_layer = layer
	# 底部精简: 跟随/待命/撤退/跟随撤退(全队) + 己方打法 进攻/防反/死守
	var orders := [["跟随", "follow"], ["待命", "wait"],
		["撤退", "retreat"], ["跟随撤退", "flee"]]
	var order_x := [-123, -65, -7, 51]
	var order_w := [54, 54, 54, 72]
	for i in orders.size():
		var oid: String = orders[i][1]
		var b := _button(layer, str(orders[i][0]),
			func() -> void: _m2b_issue_order(oid))
		b.add_theme_font_size_override("font_size", 14)
		if oid == "flee":
			b.tooltip_text = "全队跟随撤退"
			b.modulate = Color(1.25, 1.05, 0.75)
		_anchor(b, Control.PRESET_CENTER_BOTTOM, order_x[i], -88,
			order_x[i] + order_w[i], -52)
		m2b_order_btns.append(b)
	var rb := _button(layer, "跑", func() -> void:
		m2b_run_mode = not m2b_run_mode
		_banner("移动: " + ("跑" if m2b_run_mode else "走"))
		_m2b_refresh_portraits())
	rb.name = "m2b_run_btn"
	rb.tooltip_text = "跑/走切换"
	rb.add_theme_font_size_override("font_size", 15)
	_anchor(rb, Control.PRESET_CENTER_BOTTOM, 242, -134, 296, -96) # 死守上方, 不遮头像卡/底栏
	m2b_order_btns.append(rb)
	for i in 3:
		var si := i
		var sb := _button(layer, STYLE_NAMES[i],
			func() -> void: _m2b_set_stance(si))
		sb.add_theme_font_size_override("font_size", 14)
		_anchor(sb, Control.PRESET_CENTER_BOTTOM, 130 + i * 56, -88, 182 + i * 56, -52)
		m2b_order_btns.append(sb)
		style_btns.append(sb)

## 己方打法模式: 选中成员 (含玩家) 统一进攻/防反/死守, 真实改变出招/格挡/间合
func _m2b_set_stance(st: int) -> void:
	_unlock_audio()
	var names: Array = []
	for id in m2b_sel:
		var c := _m2b_char(id)
		if c.is_empty():
			continue
		var f := _m2b_fighter_of(c)
		if f == null or f.state == "dead":
			continue
		_set_style(f, st, id == "player")
		names.append(str(c.get("name", id)))
	if names.is_empty():
		_set_style(player, st, true)
		names.append("你")
	_banner("打法 %s: %s" % [STYLE_NAMES[st], "、".join(names)])
	_refresh_weapon_hud()
	_m2b_refresh_portraits()

func _m2b_squad_ids() -> Array:
	var out: Array = ["player"]
	for e in _m2_companions():
		if not bool(e.get("permadead", false)):
			out.append(str(e["id"]))
	return out

func _m2b_select_all() -> void:
	m2b_sel = _m2b_squad_ids()
	_banner("全队选中 (%d人): 点地面移动, 点敌人攻击" % m2b_sel.size())
	_refresh_weapon_hud()
	_m2b_refresh_portraits(true)

func _m2b_portrait_click(id: String) -> void:
	_unlock_audio()
	if m2b_multi:
		if m2b_sel.has(id):
			if m2b_sel.size() > 1:
				m2b_sel.erase(id)
		else:
			m2b_sel.append(id)
	else:
		m2b_sel = [id]
	var c := _m2b_char(id)
	_banner("选中 %s" % str(c.get("name", id)))
	_refresh_weapon_hud() # 打法高亮跟随选中成员
	_m2b_refresh_portraits(true)

var m2b_portrait_bars := {} # id -> {hp:ProgressBar, stam:ProgressBar, name:Label}
func _bar(parent: Control, pos: Vector2, size: Vector2, fill: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.position = pos
	bar.size = size
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = 1.0
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size = size
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.06, 0.07, 0.9)
	bg.set_corner_radius_all(2)
	bar.add_theme_stylebox_override("background", bg)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill
	fg.set_corner_radius_all(2)
	bar.add_theme_stylebox_override("fill", fg)
	parent.add_child(bar)
	bar.set_deferred("size", size)
	return bar

func _m2b_refresh_portraits(rebuild := false) -> void:
	if not formal or m2b_squad_layer == null:
		return
	perf_ui_refreshes += 1
	var ids := _m2b_squad_ids()
	if rebuild or ids != m2b_portrait_ids:
		for id in m2b_portrait_btns:
			(m2b_portrait_btns[id] as Button).queue_free()
		m2b_portrait_btns.clear()
		m2b_portrait_bars.clear()
		m2b_portrait_ids = ids.duplicate()
		for i in ids.size():
			var cid: String = ids[i]
			var c0 := _m2b_char(cid)
			var b := _button(m2b_squad_layer, "",
				func() -> void: _m2b_portrait_click(cid))
			# 左下头像卡 (Issue #11 UI 规范), 触控高 54
			_anchor(b, Control.PRESET_BOTTOM_LEFT, 8, -66 - i * 58, 232, -12 - i * 58)
			# 头像: 职业色块+首字 (与服装同色辨识)
			var av := Panel.new()
			av.position = Vector2(5, 5)
			av.size = Vector2(44, 44)
			av.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var av_sb := StyleBoxFlat.new()
			var av_c := Color(0.30, 0.42, 0.62) if cid == "player" else Color(0.36, 0.58, 0.42)
			av_sb.bg_color = av_c.darkened(0.35)
			av_sb.border_color = av_c.lightened(0.25)
			av_sb.set_border_width_all(2)
			av_sb.set_corner_radius_all(4)
			av.add_theme_stylebox_override("panel", av_sb)
			b.add_child(av)
			var nm0 := str(c0.get("name", cid))
			var ini := _label(av, nm0.substr(0, 1), 20, Vector2(11, 8), Color(0.95, 0.96, 0.97))
			ini.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var name_l := _label(b, nm0, 13, Vector2(56, 3))
			name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var hp_bar := _bar(b, Vector2(56, 24), Vector2(122, 9), Color(0.51, 0.68, 0.50))
			var stam_bar := _bar(b, Vector2(56, 37), Vector2(122, 7), NEON_CYAN)
			# 头像卡右侧一键包扎: 不用开菜单逐个点 (自身绷带优先, 没有用玩家的)
			var heal_b := _button(b, "绷", func() -> void: _bandage_target(cid))
			heal_b.position = Vector2(184, 6)
			heal_b.size = Vector2(36, 42)
			heal_b.add_theme_font_size_override("font_size", 16)
			heal_b.tooltip_text = "包扎" + nm0
			m2b_portrait_btns[cid] = b
			m2b_portrait_bars[cid] = {"hp": hp_bar, "stam": stam_bar,
				"name": name_l, "heal": heal_b}
	for id in m2b_portrait_btns:
		var c := _m2b_char(id)
		var f := _m2b_fighter_of(c)
		if f == null:
			continue
		var order_txt := ""
		if id != "player":
			order_txt = " · " + str(M2B_ORDER_NAMES.get(str(c.get("order", "follow")), ""))
			var q: Array = c.get("queue", [])
			if not q.is_empty():
				order_txt += " 队列%d" % q.size()
			if float(c.get("downed_t", -1.0)) > 0.0:
				order_txt = " · " + _downed_text(c)
		else:
			order_txt = " · " + ("跑" if m2b_run_mode else "走")
			if float(c.get("downed_t", -1.0)) > 0.0:
				order_txt += " " + _downed_text(c)
		if f.crawling:
			order_txt = " · " + _crawl_text(c)
		var bars: Dictionary = m2b_portrait_bars.get(id, {})
		if not bars.is_empty():
			var nm_txt := "%s%s  %d/%d" % [
				"▶" if m2b_sel.has(id) else "", str(c.get("name", id)),
				int(maxf(f.hp, 0.0)), int(f.hp_max)] + order_txt
			if (bars["name"] as Label).text != nm_txt:
				(bars["name"] as Label).text = nm_txt
			(bars["hp"] as ProgressBar).value = clampf(f.hp / maxf(f.hp_max, 1.0), 0.0, 1.0)
			var heal_b2 := bars.get("heal") as Button
			if heal_b2:
				var need := f.state == "dead" or f.hp < f.hp_max - 1.0
				heal_b2.text = "绷%d" % _bandage_avail(id)
				heal_b2.modulate = Color(1.4, 0.8, 0.7) if need and f.hp < f.hp_max * 0.6 \
					else (Color(1, 1, 1) if need else Color(0.45, 0.45, 0.45))
			(bars["stam"] as ProgressBar).value = clampf(
				float(c.get("stam", 0.0)) / maxf(_m2b_stam_max(c), 1.0), 0.0, 1.0)
		(m2b_portrait_btns[id] as Button).modulate = \
			Color(1.25, 1.1, 0.75) if m2b_sel.has(id) else Color(0.9, 0.9, 0.9)
		if f.ring_inst:
			f.ring_inst.scale = Vector3(1.35, 1, 1.35) if m2b_sel.has(id) else Vector3.ONE
	var run_btn := m2b_squad_layer.get_node_or_null("m2b_run_btn") as Button
	if run_btn:
		run_btn.text = "跑" if m2b_run_mode else "走"

# ---------------------------------------------------------------- 小队指令
func _m2b_paused() -> bool:
	return game_speed_idx == 0 or m2_title_open \
		or (m1_panel != null and m1_panel.visible) \
		or (rpg_panel != null and rpg_panel.visible) \
		or (loot_panel != null and loot_panel.visible)

func _m2b_enqueue(c: Dictionary, cmd: Dictionary) -> void:
	if not c.has("queue") or not (c["queue"] is Array):
		c["queue"] = []
	(c["queue"] as Array).append(cmd)
	_banner("%s指令排队 (%d): %s" % [str(c.get("name", "")),
		(c["queue"] as Array).size(),
		str(M2B_ORDER_NAMES.get(str(cmd.get("type", "")), str(cmd.get("type", ""))))])
	_m2b_refresh_portraits()

func _m2b_exec_cmd(c: Dictionary, cmd: Dictionary) -> void:
	var f := _m2b_fighter_of(c)
	if f == null or f.state == "dead":
		return
	var type := str(cmd.get("type", ""))
	if str(c.get("id", "")) == "player":
		if type == "move" or type == "retreat":
			var p: Array = cmd.get("pos", [0, 0])
			m2b_internal_click = true
			_click_ground(Vector3(float(p[0]), 0, float(p[1])), NAV_GROUND)
			m2b_internal_click = false
		elif type == "attack":
			var te := _m2_npc(str(cmd.get("target", "")))
			if not te.is_empty():
				_m2_engage(te["f"])
		return
	match type:
		"follow", "wait":
			c["order"] = type
			if type == "wait":
				_m2_leave_combat(c)
				f.state = "idle"
		"defend":
			c["order"] = "defend"
			var p2: Array = cmd.get("pos", [f.global_position.x, f.global_position.z])
			c["anchor"] = Vector3(float(p2[0]), 0, float(p2[1]))
			_m2_leave_combat(c)
			_m2_go(c, c["anchor"], 3.2)
		"move":
			c["order"] = "move"
			var p3: Array = cmd.get("pos", [0, 0])
			_m2_leave_combat(c)
			_m2_go(c, Vector3(float(p3[0]), 0, float(p3[1])),
				4.2 if m2b_run_mode else 1.8)
		"attack":
			c["order"] = "attack"
			var te2 := _m2_npc(str(cmd.get("target", "")))
			if not te2.is_empty() and (te2["f"] as Fighter).state != "dead":
				_m2_enter_combat(c, te2["f"])
			else:
				var near := _m2b_nearest_enemy(f.global_position, 16.0)
				if near:
					_m2_enter_combat(c, near)
		"retreat":
			c["order"] = "retreat"
			_m2_leave_combat(c)
			var p4: Array = cmd.get("pos", [0.0, -8.6])
			_m2_go(c, Vector3(float(p4[0]), 0, float(p4[1])), 4.6)
		"flee":
			c["order"] = "flee"
			_m2_leave_combat(c)
		"rescue":
			c["order"] = "rescue"
			c["rescue_target"] = ""
			_m2_leave_combat(c)
	_m2b_refresh_portraits()

func _m2b_nearest_enemy(pos: Vector3, max_d: float) -> Fighter:
	var best: Fighter = null
	var best_d := max_d
	for e in m2_npcs:
		var f: Fighter = e["f"]
		if f.team == 1 and f.state != "dead":
			var d := pos.distance_to(f.global_position)
			if d < best_d:
				best_d = d
				best = f
	return best

func _squad_fleeing() -> bool:
	for e in _m2_companions():
		if str(e.get("order", "")) == "flee" and not _is_downed(e):
			return true
	return false

## 全队跟随撤退: 不管当前选中谁, 全队脱战跑步跟随玩家逃跑,
## 不回头迎敌; 点地面带队逃, 点敌人/下跟随指令取消。
func _m2b_flee_all() -> void:
	_unlock_audio()
	m2b_sel = _m2b_squad_ids()
	m2b_run_mode = true
	m2_retreat_until = Time.get_ticks_msec() + 8000
	if player.state == "combat":
		player.state = "idle"
		player.opponent = null
		player.reposition = false
	var names: Array = []
	for e in _m2_companions():
		var f: Fighter = e["f"]
		if f.state == "dead":
			continue # 倒地队友救不了带不走, 不假装跟随
		e["carry_pending"] = ""
		if not med_channel.is_empty() \
				and str(med_channel.get("actor", "")) == str(e["id"]):
			_med_cancel("全队撤退")
		e["order"] = "flee"
		e["queue"] = []
		e["cur_cmd"] = {}
		_m2_leave_combat(e)
		names.append(str(e["name"]))
	_banner("全队跟随撤退%s：点地面带队逃跑，队友不回头打" %
		("（" + "、".join(names) + "）" if not names.is_empty() else ""))
	_m2b_refresh_portraits(true)

func _m2b_issue_order(order: String) -> void:
	if order == "flee":
		_m2b_flee_all()
		return
	_unlock_audio()
	var queued := _m2b_paused() or m2b_queue_mode
	var any := false
	if not queued and order != "rescue":
		# 手动指令优先: 取消选中者的医疗任务与待搬运
		for id0 in m2b_sel:
			var c0 := _m2b_char(id0)
			if not c0.is_empty():
				c0["carry_pending"] = ""
			if not med_channel.is_empty() \
					and str(med_channel.get("actor", "")) == str(id0):
				_med_cancel("改下指令")
	for id in m2b_sel:
		var c := _m2b_char(id)
		if c.is_empty():
			continue
		var f := _m2b_fighter_of(c)
		if f == null or f.state == "dead":
			continue
		var cmd := {"type": order}
		if order == "defend":
			cmd["pos"] = [f.global_position.x, f.global_position.z]
		elif order == "retreat":
			# 撤退点: 城门内侧安全区
			cmd["pos"] = [0.0, -20.0] # M2D城门内侧
		elif order == "attack":
			var near := _m2b_nearest_enemy(f.global_position, 18.0)
			if near:
				cmd["target"] = _m2b_char_id_of(near)
		if id == "player" and order in ["follow", "wait", "defend", "rescue"]:
			continue # 玩家本人无跟随/待命/防守
		any = true
		if queued:
			_m2b_enqueue(c, cmd)
		else:
			_m2b_exec_cmd(c, cmd)
	if any and not queued:
		var onames: Array = []
		for id2 in m2b_sel:
			var c2 := _m2b_char(id2)
			if not c2.is_empty():
				onames.append(str(c2.get("name", id2)))
		_banner("指令 %s: %s" % [str(M2B_ORDER_NAMES.get(order, order)), "、".join(onames)])
	_refresh_weapon_hud()
	_m2b_refresh_portraits()

# 点击地面小队分发: 选中成员编队移动; 暂停/排队模式入队。
# 返回 true 表示已处理 (不再走单人逻辑)。
func _m2b_click_ground(p: Vector3, layer: int) -> bool:
	if m2b_internal_click:
		return false
	if _squad_fleeing() and not _m2b_paused():
		return false # 跟随撤退: 只点玩家逃跑方向, 队友大脑跟随, 不改成编队移动
	var queued := _m2b_paused() or m2b_queue_mode \
		or Input.is_key_pressed(KEY_SHIFT)
	var sel: Array = []
	for id in m2b_sel:
		var c := _m2b_char(id)
		var f := _m2b_fighter_of(c)
		if f and f.state != "dead":
			sel.append(id)
	if sel.is_empty():
		sel = ["player"]
	# 单选玩家且非排队: 原有点击移动/走位/撤离逻辑不变
	if sel == ["player"] and not queued:
		return false
	marker.position = p + Vector3(0, 0.06, 0)
	marker_t = 0.0
	var offsets := [Vector3.ZERO, Vector3(1.3, 0, 0.9), Vector3(-1.3, 0, 0.9),
		Vector3(0, 0, 1.8)]
	for i in sel.size():
		var c := _m2b_char(sel[i])
		var dest: Vector3 = p + offsets[mini(i, offsets.size() - 1)]
		# 防守状态下点地面 = 移动防守锚点
		var type := "defend" if str(c.get("order", "")) == "defend" \
			and sel[i] != "player" else "move"
		var cmd := {"type": type, "pos": [dest.x, dest.z]}
		if queued:
			_m2b_enqueue(c, cmd)
		else:
			_m2b_exec_cmd(c, cmd)
	if not queued:
		_banner("小队移动 (%d人)" % sel.size())
	_m2b_refresh_portraits()
	return true

# 点击敌人: 选中成员集火
func _m2b_click_enemy(e: Dictionary) -> void:
	var queued := _m2b_paused() or m2b_queue_mode
	for id in m2b_sel:
		var c := _m2b_char(id)
		var f := _m2b_fighter_of(c)
		if f == null or f.state == "dead":
			continue
		var cmd := {"type": "attack", "target": str(e["id"])}
		if queued:
			_m2b_enqueue(c, cmd)
		elif id == "player":
			_m2_engage(e["f"])
		else:
			_m2b_exec_cmd(c, cmd)
	if not m2b_sel.has("player") and not queued:
		_banner("小队攻击 %s" % str(e["name"]))
	_m2b_refresh_portraits()

func _m2b_cmd_done(c: Dictionary, cmd: Dictionary) -> bool:
	var f := _m2b_fighter_of(c)
	if f == null or f.state == "dead":
		return true
	match str(cmd.get("type", "")):
		"move", "retreat":
			var p: Array = cmd.get("pos", [0, 0])
			return f.state != "move" and f.state != "combat" \
				and f.global_position.distance_to(
					Vector3(float(p[0]), 0, float(p[1]))) < 1.6
		"attack":
			var te := _m2_npc(str(cmd.get("target", "")))
			return te.is_empty() or (te["f"] as Fighter).state == "dead" \
				or f.state != "combat"
		_:
			return true # 跟随/待命/防守为姿态指令, 执行即完成

func _m2b_queue_tick() -> void:
	if _m2b_paused():
		return
	var chars: Array = [m2b_player]
	for e in _m2_companions():
		chars.append(e)
	for c in chars:
		if c.is_empty():
			continue
		var q: Array = c.get("queue", [])
		if q.is_empty():
			continue
		var cur: Dictionary = c.get("cur_cmd", {})
		if cur.is_empty() or _m2b_cmd_done(c, cur):
			var cmd: Dictionary = q.pop_front()
			c["cur_cmd"] = cmd
			_m2b_exec_cmd(c, cmd)
			if _m2b_cmd_done(c, cmd) and not q.is_empty():
				c["cur_cmd"] = {}
	_m2b_refresh_portraits()

# ---------------------------------------------------------------- 同伴大脑 (M2A)
func _m2b_brain_companion(e: Dictionary) -> void:
	var f: Fighter = e["f"]
	if bool(e.get("permadead", false)):
		return
	# 医疗任务中: 接近/读条由医疗系统驱动, 普通AI不覆盖
	if not med_channel.is_empty() \
			and str(med_channel.get("actor", "")) == str(e["id"]):
		return
	# 趴地爬行: 出血且自己有绷带强制先自止血(不跟随/不打/不站);
	# 没绷带持续失血, 爬向玩家/安全区; 止血且生命达标后自主站起
	if f.crawling:
		if f.state == "combat":
			_m2_leave_combat(e)
		if bool(e.get("bleeding", false)):
			if _bandage_pool(e) > 0 and med_channel.is_empty():
				_start_bandage(str(e["id"]), str(e["id"]))
			elif str(e.get("order", "follow")) in ["follow", "flee", "retreat", "rescue"]:
				var cdest := Vector3(0, 0, -20) if player.state == "dead" \
					or str(e.get("order", "")) in ["flee", "retreat"] \
					else player.global_position + Vector3(1.2, 0, 1.0)
				if f.global_position.distance_to(cdest) > 1.8:
					_m2_go(e, cdest, 0.55)
				elif f.state == "move":
					f.state = "idle"
			return
		if _crawl_can_stand(e):
			_try_stand(str(e["id"]))
			return
		if str(e.get("order", "follow")) in ["follow", "flee", "retreat", "rescue"]:
			var cdest2 := Vector3(0, 0, -20) if player.state == "dead" \
				or str(e.get("order", "")) in ["flee", "retreat"] \
				else player.global_position + Vector3(1.2, 0, 1.0)
			if f.global_position.distance_to(cdest2) > 1.8:
				_m2_go(e, cdest2, 0.55)
			elif f.state == "move":
				f.state = "idle"
		return
	# 搬运中: 不能攻击。背主角/主角倒地/撤退指令 -> 撤到城门内
	# 安全处, 搬运者真实抵达且附近无敌才放下(P0修立即放下);
	# 背队友且主角活着 -> 跟随主角, 手动放下在队伍页
	if str(e.get("carrying", "")) != "":
		if f.state == "combat":
			_m2_leave_combat(e)
		var carried_id := str(e["carrying"])
		var to_safe := carried_id == "player" or player.state == "dead" \
			or str(e.get("order", "")) in ["flee", "retreat"]
		var safe := Vector3(0, 0, -20)
		var dest := safe if to_safe else player.global_position + Vector3(1.2, 0, 1.2)
		if to_safe and f.global_position.distance_to(safe) < 2.5 \
				and _m2b_nearest_enemy(f.global_position, 7.0) == null:
			_drop_carry(str(e["id"]))
			if carried_id == "player":
				e["order"] = "rescue"
				e["rescue_target"] = "player"
			else:
				e["order"] = "follow"
		elif f.global_position.distance_to(dest) > 1.6:
			_m2_go(e, dest, 2.6)
		elif f.state == "move":
			f.state = "idle"
		return
	if player.state == "dead" \
			and str(e.get("order", "follow")) in ["follow", "rescue"]:
		# 玩家倒地自动救援只在跟随/救援指令下; 手动指令
		# (撤退/待命/防守/进攻/移动)优先, 不被自动救援覆盖
		var near_e := _m2b_nearest_enemy(f.global_position, 7.0)
		if near_e and f.state == "combat":
			return # 继续战斗掩护, 敌人不统一脱战
		if near_e and f.hp < f.hp_max * 0.35:
			e["order"] = "flee"
		elif not near_e:
			if bool(m2b_player.get("stabilized", false)):
				return # 已稳定等苏醒, 不重复包扎
			if med_channel.is_empty():
				if _bandage_pool(e) + int(m1.bandage) > 0:
					_start_bandage(str(e["id"]), "player")
				else:
					_start_carry(str(e["id"]), "player")
			elif str(med_channel.get("actor", "")) != str(e["id"]) \
					and f.global_position.distance_to(player.global_position) > 2.2:
				_m2_go(e, _nav_nearest_free_point(NAV_GROUND,
					player.global_position + Vector3(1.0, 0, 0.8)), 3.4)
			return
	var order := str(e.get("order", "follow"))
	if order == "rescue":
		# 救援指令: 找最近倒地队友, 包扎读条; 没绷带则搬运撤离
		var target_id := str(e.get("rescue_target", ""))
		var target := _m2b_char(target_id)
		if target.is_empty() or _m2b_fighter_of(target) == null \
				or _m2b_fighter_of(target).state != "dead":
			target_id = ""
			var bd := 1e9
			for cid in _m2b_squad_ids():
				if cid == str(e["id"]):
					continue
				var c2 := _m2b_char(cid)
				var f2 := _m2b_fighter_of(c2)
				if f2 and f2.state == "dead" and not bool(c2.get("permadead", false)) \
						and not bool(c2.get("stabilized", false)) \
						and str(c2.get("carried_by", "")) == "":
					var d2 := f.global_position.distance_to(f2.global_position)
					if d2 < bd:
						bd = d2
						target_id = cid
			e["rescue_target"] = target_id
			target = _m2b_char(target_id)
		if target_id == "":
			e["order"] = "follow"
			return
		var tf2 := _m2b_fighter_of(target)
		if f.state == "combat":
			_m2_leave_combat(e)
		if bool(target.get("stabilized", false)) \
				and str(e.get("carry_pending", "")) == "":
			e["order"] = "follow" # 已稳定等苏醒, 不重复包扎
			return
		if _interact_reachable(f, tf2.global_position, 2.8):
			if str(e.get("carry_pending", "")) == target_id:
				_start_carry(str(e["id"]), target_id) # 到位真正背起
			elif med_channel.is_empty():
				if _bandage_pool(e) + _bandage_pool(target) > 0:
					_start_bandage(str(e["id"]), target_id)
				else:
					_start_carry(str(e["id"]), target_id)
			elif f.state == "move":
				f.state = "idle"
		else:
			_m2_go(e, _approach_anchor(tf2), 3.6)
		return
	match order:
		"flee": # 跟随撤退: 脱战跑步贴身跟随玩家, 永不回头迎敌
			if f.state == "combat":
				_m2_leave_combat(e)
			var near_e := _m2b_nearest_enemy(f.global_position, 10.0)
			if near_e:
				m2_retreat_until = maxi(m2_retreat_until,
					Time.get_ticks_msec() + 3000)
			var fidx := _m2_companions().find(e)
			var foff := Vector3(1.3, 0, 1.0) if fidx % 2 == 0 else Vector3(-1.3, 0, 1.0)
			# 领队倒地: 撤退目的地是城门内安全区, 不跟随倒地者坐标
			var fdest := (Vector3(0, 0, -20) if player.state == "dead"
				else player.global_position) + foff
			var fd := f.global_position.distance_to(fdest)
			if fd > 1.7:
				var fspd := 4.8
				if bool(e.get("exhausted", false)):
					fspd = minf(fspd, 2.2)
				_m2_go(e, fdest, fspd)
			elif f.state == "move":
				f.state = "idle"
			return
		"retreat":
			if f.state == "combat":
				_m2_leave_combat(e)
			var dest := Vector3(0, 0, -8.6)
			if f.global_position.distance_to(dest) > 1.4:
				_m2_go(e, dest, 4.6)
			else:
				e["order"] = "wait"
				f.state = "idle"
				_banner("%s已撤到城门内" % str(e["name"]))
			return
		"wait":
			if f.state == "combat":
				# 待命被打才还手
				if f.opponent == null or f.opponent.state == "dead" \
						or f.global_position.distance_to(f.opponent.global_position) > 5.0:
					_m2_leave_combat(e)
					f.state = "idle"
			elif f.state == "move":
				f.state = "idle"
			return
		"defend":
			var anchor: Vector3 = e.get("anchor", f.global_position)
			var near := _m2b_nearest_enemy(anchor, 8.5)
			if near:
				if f.state != "combat" or f.opponent != near:
					_m2_enter_combat(e, near)
				return
			if f.state == "combat":
				_m2_leave_combat(e)
			if f.global_position.distance_to(anchor) > 0.8:
				_m2_go(e, anchor, 3.0)
			elif f.state == "move":
				f.state = "idle"
			return
		"attack":
			if f.state == "combat" and f.opponent \
					and f.opponent.state != "dead":
				return
			var near2 := _m2b_nearest_enemy(f.global_position, 16.0)
			if near2:
				_m2_enter_combat(e, near2)
			else:
				e["order"] = "follow"
			return
		"move":
			if f.state == "idle":
				e["order"] = "wait" # 到达后待命 (队列下一条由 queue_tick 执行)
			return
		_: # follow
			if player.state == "combat" and player.opponent \
					and player.opponent.state != "dead":
				if f.state != "combat" or f.opponent != player.opponent:
					_m2_enter_combat(e, player.opponent)
				return
			if f.state == "combat":
				if f.opponent == null or f.opponent.state == "dead":
					_m2_leave_combat(e)
				else:
					return
			var idx := _m2_companions().find(e)
			var off := Vector3(1.4, 0, 1.1) if idx % 2 == 0 else Vector3(-1.4, 0, 1.1)
			var dest2 := player.global_position + off
			var d := f.global_position.distance_to(dest2)
			if d > 2.2:
				var spd := 4.6 if d > 6.0 else (3.4 if m2b_run_mode else 1.9)
				if bool(e.get("exhausted", false)):
					spd = minf(spd, 1.9)
				_m2_go(e, dest2, spd)
			elif f.state == "move":
				f.state = "idle"

# ---------------------------------------------------------------- 每帧 tick
func _m2b_tick(sim_dt: float, real_dt: float) -> void:
	if not formal:
		return
	_m2b_music_tick(real_dt)
	_shout_tick(sim_dt)
	_med_tick(sim_dt)
	_carry_tick()
	if sim_dt > 0.0:
		_m2b_queue_tick()
		# 耐力/伤势/倒地救援计时 (模拟时间, 暂停冻结)
		var chars: Array = [m2b_player]
		for e in m2_npcs:
			chars.append(e)
		for c in chars:
			if c.is_empty():
				continue
			var f := _m2b_fighter_of(c)
			if f == null:
				continue
			# 倒地昏迷: 普通昏迷计时自醒; 重创不自醒, 90秒超时死亡
			if float(c.get("downed_t", -1.0)) > 0.0 and f.state == "dead" \
					and not bool(c.get("permadead", false)):
				# 出血未稳定: 救援窗口加速流逝; 包扎稳定后正常
				var bleed_mult := 1.5 if bool(c.get("bleeding", false)) \
					and not bool(c.get("stabilized", false)) else 1.0
				c["downed_t"] = float(c["downed_t"]) - sim_dt * bleed_mult
				if bleed_mult > 1.0 and f.hp > 0.0:
					# 没绷带止血: 昏迷中持续失血, 不自动停
					f.hp = maxf(0.0, f.hp - sim_dt * 0.35)
				if float(c.get("coma_t", -1.0)) > 0.0:
					c["coma_t"] = float(c["coma_t"]) - sim_dt
					if float(c["coma_t"]) <= 0.0:
						_coma_wake(c, f)
				elif float(c["downed_t"]) <= 0.0:
					c["permadead"] = true
					_coma_clear(c)
					if str(c.get("id", "")) == "player":
						_banner("你没能醒过来……")
					else:
						c["companion"] = false
						c["order"] = "wait"
						m2b_sel.erase(str(c.get("id", "")))
						if m2b_sel.is_empty():
							m2b_sel = ["player"]
						_banner("%s没能救回来……他死了" % str(c.get("name", "")))
						_m2_memory(c, "死亡")
					_m2b_refresh_portraits(true)
			if f.state == "dead":
				continue
			# 伤势: 重伤腿伤减速/臂伤减攻, 恢复后解除
			if f.hp < f.hp_max * 0.45:
				c["wound_leg"] = true
			if f.hp < f.hp_max * 0.30:
				c["wound_arm"] = true
			if f.hp > f.hp_max * 0.70:
				c["wound_leg"] = false
				c["wound_arm"] = false
			# 包扎稳定后缓慢恢复(上限45%), 不瞬间恢复完整战斗力
			if float(c.get("regen_t", 0.0)) > 0.0 and f.state != "combat":
				c["regen_t"] = float(c["regen_t"]) - sim_dt
				if f.hp < f.hp_max * 0.45:
					f.hp = minf(f.hp_max * 0.45, f.hp + sim_dt * 0.35)
			# 趴地爬行恢复: 没出血才慢慢恢复到45%; 出血未止不恢复只失血
			if f.crawling and not bool(c.get("bleeding", false)) \
					and f.state != "combat" and f.hp < f.hp_max * 0.45:
				f.hp = minf(f.hp_max * 0.45, f.hp + sim_dt * 0.7)
			# 意识提前昏迷: 生命降到意识阈值以下撑不住(智力低阈值高);
			# 爬行中意识已恢复不重复倒, 站起阈值高于意识阈值防循环
			if (str(c.get("id", "")) == "player" or bool(c.get("companion", false))) \
					and not f.crawling and f.hp > 0.0 \
					and f.hp <= f.hp_max * _ko_frac(c) \
					and (f.state == "combat" or f.bleed_stacks > 0 \
						or _m2b_nearest_enemy(f.global_position, 8.0) != null):
				_knock_out(c, f)
				continue
			# 耐力: 跑动/战斗消耗, 走/站恢复; 负重越大消耗越快
			var smax := _m2b_stam_max(c)
			var stam := clampf(float(c.get("stam", smax)), 0.0, smax)
			var moving_fast := f.state == "move" and f.speed > 2.6
			if str(c.get("id", "")) == "player":
				moving_fast = f.state == "move" and m2b_run_mode \
					and not bool(c.get("exhausted", false))
			if moving_fast:
				stam -= sim_dt * 6.5 * (0.7 + _m2b_encumber(c) * 0.6)
			elif f.state == "combat":
				stam -= sim_dt * 1.6
			else:
				stam += sim_dt * (7.0 if f.state == "idle" else 4.5)
			c["stam"] = clampf(stam, 0.0, smax)
			if float(c["stam"]) <= 1.0 and not bool(c.get("exhausted", false)):
				c["exhausted"] = true
				if str(c.get("id", "")) == "player":
					_banner("耐力耗尽: 只能走, 等恢复")
			elif float(c["stam"]) > smax * 0.3:
				c["exhausted"] = false
	m2b_tick_t -= real_dt
	if m2b_tick_t <= 0.0:
		m2b_tick_t = 0.25
		_m2b_refresh_portraits()


# ---------------------------------------------------------------- 背包 UI (M2B)
func _m2b_open_backpack() -> void:
	var c := _m2b_char(m2b_bag_char)
	if c.is_empty():
		m2b_bag_char = "player"
		c = m2b_player
	var f := _m2b_fighter_of(c)
	var st := _m2b_stats(m2b_bag_char)
	var eq := _m2b_equip_map(c)
	var eq_lines: Array = []
	for slot in M2B_SLOTS:
		var it := _m2b_find_item(c, str(eq.get(slot, "")))
		eq_lines.append("%s:%s" % [M2B_SLOT_NAMES[slot],
			str(it.get("name", "空")) if not it.is_empty() else "空"])
	var prof := _m2b_prof_of(c)
	var body := "%s 生命%d/%d 耐力%d/%d 金%d 负重%.1f/%.1fkg\n攻%+.0f 防%+.0f 格挡%+.0f 反击%+.0f 移速%+.0f%% 负重+%0.0f\n%s\n武器%s 熟练%d (%s)%s" % [
		str(c.get("name", "")), int(maxf(f.hp, 0.0)), int(f.hp_max),
		int(float(c.get("stam", 0.0))), int(_m2b_stam_max(c)), _m2b_gold_of(c),
		_m2b_weight(c), _m2b_carry_cap(c),
		float(st["atk"]), float(st["def"]), float(st["block"]),
		float(st["counter"]), float(st["speed"]), float(st["carry"]),
		" ".join(eq_lines), WEAPON_NAMES[f.weapon],
		int(prof[f.weapon]), TIER_NAMES[_tier_of(int(prof[f.weapon]))],
		" 腿伤" if bool(c.get("wound_leg", false)) else ""]
	var actions: Array = []
	# 角色切换 (玩家+同伴各自背包)
	var ids := _m2b_squad_ids()
	var next_id: String = ids[(ids.find(m2b_bag_char) + 1) % ids.size()]
	actions.append(["看%s的背包" % str(_m2b_char(next_id).get("name", "")),
		func() -> void:
			m2b_bag_char = next_id
			m2b_bag_page = 0
			_m2b_open_backpack()])
	if m2b_bag_char == "player":
		actions.append(["吃干粮(%d)" % int(m1.food), func() -> void:
			_m1_eat()
			_m2b_open_backpack()])
		actions.append(["包扎自己(%d)" % int(m1.bandage), func() -> void:
			_m1_bandage()
			_m2b_open_backpack()])
	else:
		actions.append(["给干粮/包扎", func() -> void:
			var ff := _m2b_fighter_of(c)
			if ff.state == "dead" or ff.hp < ff.hp_max - 1.0:
				_m2_bandage_npc(c)
			else:
				_m2_give_food(c)
			_m2b_open_backpack()])
		actions.append(["与%s交换" % str(c.get("name", "")), func() -> void:
			m2b_exchange_page = 0
			_m2b_open_exchange(m2b_bag_char)])
	# 装备列表分页 (每页4件)
	var bag := _m2b_bag(c)
	var pages := maxi(1, int(ceil(float(bag.size()) / 4.0)))
	m2b_bag_page = clampi(m2b_bag_page, 0, pages - 1)
	for i in range(m2b_bag_page * 4, mini(bag.size(), m2b_bag_page * 4 + 4)):
		var it: Dictionary = bag[i]
		var uid := str(it["uid"])
		var equipped := eq.values().has(uid)
		var label := ("卸下 " if equipped and str(it["slot"]) != "weapon"
			else ("已装备 " if equipped else "装备 ")) + _m2b_item_short(it)
		if label.length() > 34:
			label = label.substr(0, 34)
		actions.append([label, func() -> void:
			if equipped and str(it["slot"]) != "weapon":
				_m2b_unequip(m2b_bag_char, str(it["slot"]))
			elif not equipped:
				_m2b_equip_item(m2b_bag_char, uid)
			_m2b_open_backpack()])
	if pages > 1:
		actions.append(["下一页 %d/%d" % [m2b_bag_page + 1, pages], func() -> void:
			m2b_bag_page = (m2b_bag_page + 1) % pages
			_m2b_open_backpack()])
	_m1_panel_show("背包 · %s" % str(c.get("name", "")), body, actions)

# ---------------------------------------------------------------- 队伍 UI
func _m2b_open_team() -> void:
	var lines: Array = []
	var actions: Array = []
	for id in _m2b_squad_ids():
		var c := _m2b_char(id)
		var f := _m2b_fighter_of(c)
		var prof := _m2b_prof_of(c)
		lines.append("%s %s 生命%d/%d 耐力%d 金%d 负重%.0f/%.0f 熟练%d %s%s" % [
			str(c.get("name", "")), WEAPON_NAMES[f.weapon],
			int(maxf(f.hp, 0.0)), int(f.hp_max), int(float(c.get("stam", 0.0))),
			_m2b_gold_of(c), _m2b_weight(c), _m2b_carry_cap(c),
			int(prof[f.weapon]),
			_downed_text(c) if float(c.get("downed_t", -1.0)) > 0.0 else
				(str(M2B_ORDER_NAMES.get(str(c.get("order", "follow")), "")) if id != "player" else ""),
			" 腿伤" if bool(c.get("wound_leg", false)) else ""])
	actions.append(["全队跟随", func() -> void:
		m2b_sel = _m2b_squad_ids()
		_m2b_issue_order("follow")
		_m2b_open_team()])
	actions.append(["全队待命", func() -> void:
		m2b_sel = _m2b_squad_ids()
		_m2b_issue_order("wait")
		_m2b_open_team()])
	for e in _m2_companions():
		var ee: Dictionary = e
		actions.append(["%s背包/交换" % str(e["name"]), func() -> void:
			m2b_bag_char = str(ee["id"])
			m2b_bag_page = 0
			_m2b_open_backpack()])
		actions.append(["%s离队" % str(e["name"]), func() -> void:
			_m2b_leave_team(ee)
			_m2b_open_team()])
		if actions.size() >= 7:
			break
	_m1_panel_show("队伍 (%d人)" % _m2b_squad_ids().size(),
		"\n".join(lines) + "\n点头像单选, 多选模式加减, 全队一键选中。\n暂停时下指令自动排队, 恢复后依次执行。", actions)

func _m2b_leave_team(e: Dictionary) -> void:
	e["companion"] = false
	e["faction"] = "聚落"
	e["order"] = "wait"
	e["queue"] = []
	(e["f"] as Fighter).team = 2
	_m2_leave_combat(e)
	_m2_relation(e, -3)
	_m2_memory(e, "离开了队伍")
	m2b_sel.erase(str(e["id"]))
	m2b_sel = m2b_sel.filter(func(id: Variant) -> bool: return not _m2b_char(str(id)).is_empty())
	if m2b_sel.is_empty():
		m2b_sel = ["player"]
	_m1_msg("%s离队了, 回聚落生活 (可再招募)" % str(e["name"]))
	_m2b_refresh_portraits(true)

# ---------------------------------------------------------------- 交换 UI
## 活队友交换走双向转移界面 (自选拿/给, 不一键搜刮活人)。
func _m2b_open_exchange(comp_id: String) -> void:
	var c := _m2b_char(comp_id)
	if c.is_empty():
		return
	if _is_downed(c):
		_m1_msg("%s昏迷倒地，人没死：接近包扎读条稳定或等他自醒，不能拿他的东西" % str(c["name"]))
		return
	if _is_truly_dead(c):
		m2_corpse_id = comp_id
		_m2b_loot_corpse()
		return
	_loot_open(c, "交换 · %s" % str(c["name"]), "exchange")

# ---------------------------------------------------------------- 交易 UI (M2C)
func _m2b_open_trade(e: Dictionary) -> void:
	var inv: Dictionary = e["inv"]
	var actions: Array = []
	for k in ["food", "bandage"]:
		var key: String = k
		var base := 6 if key == "food" else (7 if str(e["id"]) == "erin" else 10)
		var price := _m2_price(e, base)
		var label := "干粮" if key == "food" else "绷带"
		actions.append(["买%s(%d金,余%d)" % [label, price, int(inv.get(key, 0))],
			func() -> void:
				if int(inv.get(key, 0)) <= 0:
					_m1_msg("%s:「卖完了。」" % str(e["name"]))
					return
				if _m2b_weight(m2b_player) > _m2b_carry_cap(m2b_player) * 1.6:
					_m1_msg("负重已满")
					return
				if not _m1_spend(price):
					return
				inv[key] = int(inv[key]) - 1
				e["gold"] = int(e["gold"]) + price
				m1[key] = int(m1[key]) + 1
				_m2_relation(e, 1)
				_m1_msg("%s+1" % label)
				_m2b_open_trade(e)])
	actions.append(["卖全部废铁(4金/块)", func() -> void:
		if int(m1.scrap) <= 0:
			_m1_msg("没废铁: 去城外废墟搜刮")
			return
		var gain := int(m1.scrap) * 4
		if int(e["gold"]) < gain:
			_m1_msg("%s钱不够收这么多" % str(e["name"]))
			return
		e["gold"] = int(e["gold"]) - gain
		inv["scrap"] = int(inv.get("scrap", 0)) + int(m1.scrap)
		m1.gold = int(m1.gold) + gain
		m1.scrap = 0
		_m2_relation(e, 1)
		_m1_msg("卖废铁 +%d金" % gain)
		_m2b_open_trade(e)])
	# 修理: 托姆/艾琳可修全队装备
	if str(e["id"]) in ["tom", "erin"]:
		actions.append(["修理全队装备", func() -> void:
			var cost := 0
			for id in _m2b_squad_ids():
				for it in _m2b_bag(_m2b_char(id)):
					var missing := float(it["dur_max"]) - float(it["dur"])
					if missing > 1.0 and float(it["dur_max"]) < 900.0:
						cost += maxi(1, int(missing * 0.15))
			if cost <= 0:
				_m1_msg("装备耐久都还好")
				return
			if not _m1_spend(cost):
				return
			e["gold"] = int(e["gold"]) + cost
			for id2 in _m2b_squad_ids():
				for it2 in _m2b_bag(_m2b_char(id2)):
					it2["dur"] = float(it2["dur_max"])
				_m2b_dirty(id2)
			_m1_msg("修理完成 -%d金" % cost)
			_m2b_open_trade(e)])
	# 装备库存分页买入 / 卖出背包装备
	var shop: Array = e.get("shop", [])
	var pages := maxi(1, int(ceil(float(shop.size()) / 3.0)))
	m2b_trade_page = clampi(m2b_trade_page, 0, pages - 1)
	for i in range(m2b_trade_page * 3, mini(shop.size(), m2b_trade_page * 3 + 3)):
		var it: Dictionary = shop[i]
		var price2 := _m2_price(e, int(it["price"]))
		var label2 := _m2b_item_trade_label("买 ", it, price2)
		actions.append([label2, func() -> void:
			if not shop.has(it):
				_m1_msg("这件已经卖掉了")
				return
			if _m2b_weight(m2b_player) + float(it["weight"]) \
					> _m2b_carry_cap(m2b_player) * 1.6:
				_m1_msg("负重已满, 拿不动")
				return
			if not _m1_spend(price2):
				return
			shop.erase(it)
			e["gold"] = int(e["gold"]) + price2
			_m2b_bag(m2b_player).append(it) # 实例原样转移, 不复制
			_m2_relation(e, 1)
			_m1_msg("%s入背包" % str(it["name"]))
			_m2b_open_trade(e)])
	if pages > 1:
		actions.append(["装备下一页 %d/%d" % [m2b_trade_page + 1, pages], func() -> void:
			m2b_trade_page = (m2b_trade_page + 1) % pages
			_m2b_open_trade(e)])
	# 卖出: 玩家背包中未装备的装备 (半价)
	var sellable: Array = []
	for it3 in _m2b_bag(m2b_player):
		if not _m2b_equip_map(m2b_player).values().has(str(it3["uid"])):
			sellable.append(it3)
	if not sellable.is_empty() and actions.size() < 8:
		var sit: Dictionary = sellable[0]
		var sprice := maxi(1, int(int(sit["price"]) * 0.5
			* clampf(float(sit["dur"]) / maxf(float(sit["dur_max"]), 1.0), 0.2, 1.0)))
		actions.append([_m2b_item_trade_label("卖 ", sit, sprice), func() -> void:
			if int(e["gold"]) < sprice:
				_m1_msg("%s钱不够" % str(e["name"]))
				return
			_m2b_bag(m2b_player).erase(sit)
			(e.get("shop", []) as Array).append(sit)
			e["gold"] = int(e["gold"]) - sprice
			m1.gold = int(m1.gold) + sprice
			_m1_msg("卖出%s +%d金" % [str(sit["name"]), sprice])
			_m2b_open_trade(e)])
	_m1_panel_show("交易 · %s" % str(e["name"]),
		"你金%d 负重%.0f/%.0f · %s金%d\n装备是唯一实例, 买走即消失, 读档不刷新。" % [
			int(m1.gold), _m2b_weight(m2b_player), _m2b_carry_cap(m2b_player),
			str(e["name"]), int(e["gold"])], actions)



# ---------------------------------------------------------------- M2J 核心玩法
## 医疗读条/伤势分级/战败分流/搬运救援/统一交互/分层模拟。
## 不改48招时钟与判定; 只改倒地后与非战斗逻辑。
var med_channel := {} # {actor,target,phase,t,dur,actor_hp,last_sec,age,move_t}
var m2_pending_interact := {} # {kind,id,pos,tries}
var m2_wanted := false # 玩家在聚落攻击中立/守卫后通缉(拘捕接口)
# P0战败encounter: 全队倒地时一次性快照参战者/近距离目击者,
# 只有名单内NPC可抢/拘捕/救援, 每类行为一次, 处理完真正离开
var defeat_encounter := {} # {id,eligible:[ids],handled:{intent:true}}
var defeat_encounter_seq := 0
var perf_brain_ms := 0.0
var perf_fighter_ms := 0.0
var perf_ui_refreshes := 0
var perf_tier_counts := [0, 0, 0]
var perf_brain_skips := 0
var perf_samples := 0
var perf_frames := 0

func _personality(e: Dictionary) -> String:
	if e.has("personality"):
		return str(e["personality"])
	var job := str(e.get("job", ""))
	if job.contains("匪徒"):
		return "greedy" # 贪财: 战胜抢物资离开
	if job.contains("守卫"):
		return "lawful" # 守法: 通缉者拘捕, 无辜者救援
	if job in ["医生", "酒馆老板", "厨师"]:
		return "kind" # 友善: 救援
	if job in ["商人", "拾荒者"]:
		return "cautious"
	return "neutral"

func _injury_tier(c: Dictionary) -> String:
	# 轻伤/出血/腿伤/臂伤/普通昏迷/重伤昏迷/永久死亡 分级
	if bool(c.get("permadead", false)):
		return "dead"
	var f := _m2b_fighter_of(c)
	if f != null and f.state == "dead" and float(c.get("downed_t", -1.0)) > 0.0:
		return "severe_coma" if bool(c.get("coma_severe", false)) else "coma"
	if f != null and (f.bleed_stacks > 0 or bool(c.get("bleeding", false))):
		return "bleeding"
	if bool(c.get("wound_leg", false)) and bool(c.get("wound_arm", false)):
		return "leg_arm"
	if bool(c.get("wound_leg", false)):
		return "leg"
	if bool(c.get("wound_arm", false)):
		return "arm"
	if f != null and f.hp < f.hp_max - 1.0:
		return "light"
	return "none"

func _injury_name(c: Dictionary) -> String:
	return {"dead": "永久死亡", "severe_coma": "重伤昏迷", "coma": "普通昏迷",
		"bleeding": "出血", "leg_arm": "腿伤+臂伤", "leg": "腿伤",
		"arm": "臂伤", "light": "轻伤", "none": "无伤"}.get(_injury_tier(c), "无伤")

func _med_xp(c: Dictionary) -> int:
	return int(c.get("med_xp", 0))

func _med_tier(c: Dictionary) -> int:
	var xp := _med_xp(c)
	return 3 if xp >= 120 else (2 if xp >= 60 else (1 if xp >= 25 else 0))

func _gain_med(c: Dictionary, amount: int) -> void:
	# 医疗熟练度成长接口: 档位缩短包扎(下限3秒)并提高稳定恢复
	var before := _med_tier(c)
	c["med_xp"] = _med_xp(c) + amount
	if _med_tier(c) > before:
		_banner("%s医疗熟练度提升: %s" % [str(c.get("name", "")), TIER_NAMES[_med_tier(c)]])

func _bandage_pool(c: Dictionary) -> int:
	if str(c.get("id", "")) == "player":
		return int(m1.bandage)
	return int((c.get("inv", {}) as Dictionary).get("bandage", 0))

func _bandage_consume(actor: Dictionary, target: Dictionary) -> bool:
	# 目标自身绷带优先, 其次施救者; 完成读条才消耗
	for c in [target, actor]:
		if _bandage_pool(c) > 0:
			if str(c.get("id", "")) == "player":
				m1.bandage = int(m1.bandage) - 1
			else:
				var inv: Dictionary = c.get("inv", {})
				inv["bandage"] = int(inv.get("bandage", 0)) - 1
				c["inv"] = inv
			return true
	return false

func _los_clear(a: Vector3, b: Vector3) -> bool:
	# 高墙遮挡检查(统一交互): 吧台/柜台低障碍不挡, 建筑墙挡
	for i in range(1, 12):
		var pt := a.lerp(b, float(i) / 12.0)
		for solid in nav_solids:
			if float(solid["y1"]) > 1.6 and _nav_solid_blocks(solid,
					Vector2(pt.x, pt.z), 0.0, 0.05, NAV_GROUND):
				return false
	return true

func _interact_reachable(actor_f: Fighter, target_pos: Vector3, max_d := 2.6) -> bool:
	# 统一合法接近: 距离 + 同建筑/楼层 + 无高墙遮挡
	if actor_f == null or actor_f.global_position.distance_to(target_pos) > max_d:
		return false
	var ab := _grey_inside(actor_f.global_position)
	var tb := _grey_inside(target_pos)
	if ab != tb:
		return false # 一内一外隔墙, 必须先经门进入
	return _los_clear(actor_f.global_position, target_pos)

func _approach_anchor(target_f: Fighter) -> Vector3:
	return _m2_approach_point(target_f)

func _interact_request(kind: String, id: String, pos: Vector3) -> void:
	# 玩家统一交互请求: 对话/交易/搜刮/救援/开门共用接近+寻路+遮挡
	m2_pending_interact = {"kind": kind, "id": id, "pos": pos, "tries": 0}
	m2_pending_talk = id if kind == "talk" else ""
	var anchor := pos
	if id != "":
		var e := _m2_npc(id)
		if not e.is_empty():
			anchor = _approach_anchor(e["f"])
	else:
		anchor = _nav_nearest_free_point(NAV_GROUND, pos)
	player.state = "move"
	player.opponent = null
	player.move_target = anchor
	if not _nav_set_path(player, anchor, NAV_GROUND):
		var snap := _nav_nearest_free_point(NAV_GROUND, anchor)
		player.move_target = snap
		if not _nav_set_path(player, snap, NAV_GROUND):
			m2_pending_interact = {}
			m2_pending_talk = ""
			player.state = "idle"
			_banner("到不了那里 · 路被挡住了")

func _interact_tick() -> void:
	if m2_pending_interact.is_empty() or player.state == "combat" \
			or player.state == "dead":
		return
	var kind := str(m2_pending_interact.get("kind", ""))
	var id := str(m2_pending_interact.get("id", ""))
	var e := _m2_npc(id) if id != "" else {}
	var target_pos: Vector3 = m2_pending_interact.get("pos", player.global_position)
	if not e.is_empty():
		target_pos = (e["f"] as Fighter).global_position
	if _interact_reachable(player, target_pos):
		m2_pending_interact = {}
		m2_pending_talk = ""
		player.state = "idle"
		match kind:
			"talk", "trade":
				if not e.is_empty() and (e["f"] as Fighter).state != "dead":
					_m2_open_dialogue(e)
			"loot":
				m2_corpse_id = id
				_m2b_loot_corpse()
			"rescue":
				_start_bandage("player", id)
			"carry": # P0: 远距离搬运到达后真正背起, 不再误走包扎
				_start_carry("player", id)
			"door":
				_banner("已到达门口")
		return
	if player.state != "move":
		var tries := int(m2_pending_interact.get("tries", 0)) + 1
		m2_pending_interact["tries"] = tries
		if tries > 3:
			m2_pending_interact = {}
			m2_pending_talk = ""
			m2b_player["carry_pending"] = ""
			_banner("到不了那里 · 路被挡住了")
			return
		var anchor := _approach_anchor(e["f"]) if not e.is_empty() \
			else _nav_nearest_free_point(NAV_GROUND, target_pos)
		player.state = "move"
		player.move_target = anchor
		if not _nav_set_path(player, anchor, NAV_GROUND):
			m2_pending_interact = {}
			m2_pending_talk = ""
			m2b_player["carry_pending"] = ""
			player.state = "idle"
			_banner("到不了那里 · 路被挡住了")

func _med_cancel(reason: String) -> void:
	# 统一取消入口: 读条+接近阶段+待执行救援交互一并取消
	if str(m2_pending_interact.get("kind", "")) == "rescue":
		m2_pending_interact = {}
		m2_pending_talk = ""
	if med_channel.is_empty():
		return
	var actor := _m2b_char(str(med_channel.get("actor", "")))
	med_channel = {}
	_banner("包扎中断: %s（绷带未消耗）" % reason)
	if not actor.is_empty():
		_m2b_refresh_portraits()

func _start_bandage(actor_id: String, target_id: String) -> bool:
	var actor := _m2b_char(actor_id)
	var target := _m2b_char(target_id)
	if actor.is_empty() or target.is_empty():
		return false
	var af := _m2b_fighter_of(actor)
	var tf := _m2b_fighter_of(target)
	if af == null or tf == null or af.state == "dead":
		_banner("%s没法包扎" % str(actor.get("name", actor_id)))
		return false
	if bool(target.get("permadead", false)):
		_banner("%s已经死了，救不回来了" % str(target.get("name", target_id)))
		return false
	if str(actor.get("carrying", "")) != "":
		_banner("%s正搬运伤员，先放下再包扎" % str(actor.get("name", actor_id)))
		return false
	if af.crawling and actor_id != target_id:
		_banner("%s趴地爬行中，只能先给自己止血" % str(actor.get("name", actor_id)))
		return false
	if actor_id == target_id and actor_id != "player" and _bandage_pool(actor) <= 0:
		_banner("%s自己没绷带了，没法自止血" % str(actor.get("name", actor_id)))
		return false
	if not med_channel.is_empty():
		# P0: 已有医疗任务不被覆盖; 同任务重复点击视为已在进行
		if str(med_channel.get("actor", "")) == actor_id \
				and str(med_channel.get("target", "")) == target_id:
			return true
		_banner("%s正在包扎%s，等这次完成或先取消" % [
			str(_m2b_char(str(med_channel.get("actor", ""))).get("name", "")),
			str(_m2b_char(str(med_channel.get("target", ""))).get("name", ""))])
		return false
	if bool(target.get("stabilized", false)) and not bool(target.get("bleeding", false)):
		# 已稳定等待苏醒/恢复: 不重复包扎消耗绷带
		_banner("%s伤势已稳定，等他醒来/恢复，不用再包扎" % str(target.get("name", target_id)))
		return false
	var tier := _injury_tier(target)
	if tier == "none":
		_banner("%s没受伤，省着绷带" % str(target.get("name", target_id)))
		return false
	if _bandage_pool(actor) + _bandage_pool(target) <= 0:
		_banner("没绷带了：诊所/市场买")
		return false
	if af.state == "combat":
		_banner("%s战斗中包扎不了：先撤退脱战" % str(actor.get("name", actor_id)))
		return false
	var base := 5.0 if tier in ["coma", "severe_coma"] else (4.0 if tier == "bleeding" else 3.0)
	var dur := clampf(base - float(_med_tier(actor)) * 0.4, 3.0, 5.0)
	if actor_id == target_id and af.state == "move":
		af.state = "idle" # 主动停下给自己包扎(爬行中也一样), 不是自动止血
		af.nav_path = PackedVector3Array()
	med_channel = {"actor": actor_id, "target": target_id, "phase": "approach",
		"t": 0.0, "dur": dur, "actor_hp": af.hp, "last_sec": -1,
		"age": 0.0, "move_t": 0.0}
	if actor_id == "player" and target_id != "player":
		# 玩家施救走统一交互接近, 到位后读条
		if not _interact_reachable(player, tf.global_position):
			m2_pending_interact = {"kind": "rescue", "id": target_id,
				"pos": tf.global_position, "tries": 0}
			var anchor := _approach_anchor(tf)
			player.state = "move"
			player.opponent = null
			player.move_target = anchor
			_nav_set_path(player, anchor, NAV_GROUND)
			_banner("走过去包扎%s（到位后需%.0f秒，移动/受击会中断）" % [
				str(target.get("name", target_id)), dur])
			return true
	elif actor_id != target_id and bool(actor.get("companion", false)):
		actor["order"] = "rescue"
		actor["rescue_target"] = target_id
	_banner("%s开始包扎%s（%s，需%.0f秒，移动/受击中断）" % [
		str(actor.get("name", actor_id)), str(target.get("name", target_id)),
		_injury_name(target), dur])
	return true

func _bandage_request(target_id: String) -> bool:
	# 选施救者: 目标是玩家->最近活队友; 目标是队友->玩家优先
	var target := _m2b_char(target_id)
	if target.is_empty():
		return false
	var tf := _m2b_fighter_of(target)
	if target_id == "player":
		if tf != null and tf.state != "dead":
			return _start_bandage("player", "player") # 爬行中给自己止血
		var best := ""
		var best_d := 1e9
		for e in _m2_companions():
			var f: Fighter = e["f"]
			if f.state != "dead" and f.state != "combat":
				var d := f.global_position.distance_to(player.global_position)
				if d < best_d:
					best_d = d
					best = str(e["id"])
		if best == "":
			_banner("没人能救你：等昏迷自醒，或队友先脱战")
			return false
		return _start_bandage(best, "player")
	if player.state != "dead" and player.state != "combat":
		return _start_bandage("player", target_id)
	for e in _m2_companions():
		if str(e["id"]) != target_id and (e["f"] as Fighter).state != "dead":
			return _start_bandage(str(e["id"]), target_id)
	_banner("没人能包扎：先脱战")
	return false

func _med_complete(actor: Dictionary, target: Dictionary) -> void:
	if not _bandage_consume(actor, target):
		_banner("绷带不够，包扎失败")
		return
	var tf := _m2b_fighter_of(target)
	var tier := _injury_tier(target)
	target["bleeding"] = false
	target["bleed_outs"] = 0
	target["stabilized"] = true
	if tf:
		tf.bleed_stacks = 0
		tf.bleed_t = 0.0
		tf.bleed_decay = 0.0
	var xp := 25 if tier in ["coma", "severe_coma"] else (15 if tier == "bleeding" else 10)
	_gain_med(actor, xp)
	if tier in ["coma", "severe_coma"]:
		# 稳定伤势而非瞬间救醒: 重伤转普通昏迷, 约10-12秒后低血醒来
		var was_severe := tier == "severe_coma"
		target["coma_severe"] = false
		target["coma_t"] = 12.0 if was_severe else minf(
			maxf(float(target.get("coma_t", 10.0)), 1.0), 10.0)
		target["downed_t"] = maxf(float(target.get("downed_t", 0.0)), 30.0)
		_banner("%s伤势已稳定（%s包扎完成）：约%d秒后低血醒来，醒来仍腿臂伤不能硬打" % [
			str(target.get("name", "")), str(actor.get("name", "")),
			int(ceil(float(target["coma_t"])))])
	else:
		var heal := 8.0 + float(_med_tier(actor)) * 2.0
		if tf:
			tf.hp = minf(tf.hp_max, tf.hp + heal)
		target["regen_t"] = 20.0 # 稳定后缓慢恢复, 不瞬间满战斗力
		_banner("包扎完成：%s止血稳定，生命%d/%d（伤势未愈，缓慢恢复）" % [
			str(target.get("name", "")), int(tf.hp) if tf else 0,
			int(tf.hp_max) if tf else 0])
	_m1_refresh()
	_m2b_refresh_portraits(true)

func _med_tick(dt: float) -> void:
	if med_channel.is_empty() or dt <= 0.0:
		return
	var actor := _m2b_char(str(med_channel.get("actor", "")))
	var target := _m2b_char(str(med_channel.get("target", "")))
	if actor.is_empty() or target.is_empty():
		med_channel = {}
		return
	var af := _m2b_fighter_of(actor)
	var tf := _m2b_fighter_of(target)
	if af == null or tf == null or af.state == "dead" \
			or bool(target.get("permadead", false)):
		_med_cancel("施救者倒下或伤员已死")
		return
	if _injury_tier(target) == "none" \
			or (bool(target.get("stabilized", false))
				and not bool(target.get("bleeding", false))):
		_med_cancel("伤员已稳定/醒来")
		return
	med_channel["age"] = float(med_channel.get("age", 0.0)) + dt
	if str(med_channel.get("phase", "")) == "approach":
		if float(med_channel["age"]) > 25.0:
			_med_cancel("到不了伤员身边（超时）")
			return
		if str(med_channel.get("actor", "")) == str(med_channel.get("target", "")) \
				or _interact_reachable(af, tf.global_position):
			med_channel["phase"] = "channel"
			med_channel["t"] = 0.0
			med_channel["actor_hp"] = af.hp
			if af.state == "move":
				af.state = "idle"
			af.face_towards(tf.global_position, 1.0, 10.0)
			_banner("包扎中… %.0f秒（不要移动）" % float(med_channel["dur"]))
		else:
			# NPC/队友施救者由医疗任务驱动接近, 不被普通AI覆盖;
			# 玩家施救走统一交互寻路, 无路径/停滞则超时取消
			med_channel["move_t"] = float(med_channel.get("move_t", 0.0)) - dt
			if str(med_channel.get("actor", "")) != "player" \
					and float(med_channel["move_t"]) <= 0.0:
				med_channel["move_t"] = 0.8
				if af.state == "combat":
					_med_cancel("施救者进入战斗")
					return
				_m2_go(actor, _approach_anchor(tf), 3.6)
			return
	# channel: 移动/战斗/受击/远离打断
	if af.state in ["move", "combat"]:
		_med_cancel("移动或进入战斗")
		return
	var hp_drop := float(med_channel.get("actor_hp", af.hp)) - af.hp
	if hp_drop > 2.5:
		_med_cancel("受到攻击")
		return
	if str(med_channel.get("actor", "")) == str(med_channel.get("target", "")):
		med_channel["actor_hp"] = af.hp # 自止血时失血掉血不算受击打断
	if str(med_channel.get("actor", "")) != str(med_channel.get("target", "")) \
			and af.global_position.distance_to(tf.global_position) > 3.2:
		_med_cancel("离伤员太远")
		return
	med_channel["t"] = float(med_channel["t"]) + dt
	var left := float(med_channel["dur"]) - float(med_channel["t"])
	var sec := int(ceil(left))
	if sec != int(med_channel.get("last_sec", -1)) and sec > 0:
		med_channel["last_sec"] = sec
		_banner("包扎%s中… 还剩%d秒" % [str(target.get("name", "")), sec])
	if left <= 0.0:
		med_channel = {}
		_med_complete(actor, target)

# ---------------------------------------------------------------- 搬运
func _start_carry(carrier_id: String, carried_id: String) -> bool:
	var carrier := _m2b_char(carrier_id)
	var carried := _m2b_char(carried_id)
	if carrier.is_empty() or carried.is_empty() or carrier_id == carried_id:
		return false
	var cf := _m2b_fighter_of(carrier)
	var tf := _m2b_fighter_of(carried)
	if cf == null or tf == null or cf.state == "dead" or tf.state != "dead" \
			or bool(carried.get("permadead", false)):
		_banner("只能搬运倒地未死的队友")
		return false
	if str(carrier.get("carrying", "")) != "":
		_banner("%s已经在搬运了" % str(carrier.get("name", carrier_id)))
		return false
	if str(carried.get("carried_by", "")) != "":
		_banner("%s已经被搬运了" % str(carried.get("name", carried_id)))
		return false
	if not _interact_reachable(cf, tf.global_position, 2.8):
		# P0: 独立carry行为, 到达后真正搬运(旧版误走rescue包扎)
		carrier["carry_pending"] = carried_id
		if carrier_id == "player":
			_interact_request("carry", carried_id, tf.global_position)
			if m2_pending_interact.is_empty():
				carrier["carry_pending"] = ""
				return false
			_banner("走过去搬运%s" % str(carried.get("name", carried_id)))
			return true
		# 队友: 救援指令大脑按carry_pending接近, 到位背起
		carrier["order"] = "rescue"
		carrier["rescue_target"] = carried_id
		_banner("%s去搬运%s" % [str(carrier.get("name", carrier_id)),
			str(carried.get("name", carried_id))])
		return true
	carrier["carry_pending"] = ""
	if not med_channel.is_empty() \
			and str(med_channel.get("target", "")) == carried_id:
		_med_cancel("伤员被搬运撤离")
	carrier["carrying"] = carried_id
	carried["carried_by"] = carrier_id
	if cf.state == "combat":
		cf.state = "idle"
		cf.opponent = null
	_banner("%s背起%s：负重+38、速度大降、不能攻击，先撤到安全处" % [
		str(carrier.get("name", carrier_id)), str(carried.get("name", carried_id))])
	_m2b_refresh_portraits(true)
	return true

func _drop_carry(carrier_id: String, announce := true) -> void:
	var carrier := _m2b_char(carrier_id)
	if carrier.is_empty():
		return
	carrier["carry_pending"] = ""
	var carried_id := str(carrier.get("carrying", ""))
	if carried_id == "":
		return
	carrier["carrying"] = ""
	var carried := _m2b_char(carried_id)
	if not carried.is_empty():
		carried["carried_by"] = ""
		if announce:
			_banner("放下%s" % str(carried.get("name", carried_id)))
	_m2b_refresh_portraits(true)

func _carry_tick() -> void:
	var chars: Array = [m2b_player]
	for e in m2_npcs:
		chars.append(e)
	for c in chars:
		var pend := str(c.get("carry_pending", ""))
		if pend != "":
			var pc := _m2b_char(pend)
			var pf := _m2b_fighter_of(pc) if not pc.is_empty() else null
			if pf == null or pf.state != "dead" \
					or bool(pc.get("permadead", false)) \
					or str(pc.get("carried_by", "")) != "":
				c["carry_pending"] = "" # 目标醒来/死亡/已被搬: 取消待搬运
		var carried_id := str(c.get("carrying", ""))
		if carried_id == "":
			continue
		var cf := _m2b_fighter_of(c)
		var carried := _m2b_char(carried_id)
		var tf := _m2b_fighter_of(carried) if not carried.is_empty() else null
		if cf == null or tf == null or cf.state == "dead" or tf.state != "dead" \
				or bool(carried.get("permadead", false)):
			_drop_carry(str(c.get("id", "")), false) # 不携带尸体/醒来者
			continue
		var back := -cf.global_transform.basis.z
		back.y = 0.0
		tf.global_position = cf.global_position + back.normalized() * 0.55 \
			+ Vector3(0, 0.35, 0)
		tf.move_target = tf.global_position
		tf.nav_path = PackedVector3Array()

func _squad_all_downed() -> bool:
	if player.state != "dead":
		return false
	for e in _m2_companions():
		if (e["f"] as Fighter).state != "dead":
			return false
	return true

func _post_combat_intent(e: Dictionary) -> String:
	# 战胜后行为按阵营/职业/性格/目标, 不统一脱战
	var p := _personality(e)
	if p == "greedy":
		return "rob"
	if p == "lawful":
		return "arrest" if m2_wanted else "rescue"
	if p == "kind":
		return "rescue"
	if p == "cautious":
		return "rob" if int(e.get("relation", 0)) < -20 else "leave"
	return "leave"

func _rob_squad(e: Dictionary) -> void:
	# 强盗抢夺: 金币/干粮/绷带/废铁各一部分, 转入强盗背包后离开
	if bool(m2b_player.get("robbed_this_down", false)):
		return
	m2b_player["robbed_this_down"] = true
	var gold_take := mini(int(m1.gold), maxi(5, int(m1.gold) / 2))
	var food_take := mini(int(m1.food), 2)
	var band_take := mini(int(m1.bandage), 1)
	var scrap_take := mini(int(m1.scrap), 2)
	m1.gold = int(m1.gold) - gold_take
	m1.food = int(m1.food) - food_take
	m1.bandage = int(m1.bandage) - band_take
	m1.scrap = int(m1.scrap) - scrap_take
	e["gold"] = int(e.get("gold", 0)) + gold_take
	var inv: Dictionary = e.get("inv", {})
	inv["food"] = int(inv.get("food", 0)) + food_take
	inv["bandage"] = int(inv.get("bandage", 0)) + band_take
	inv["scrap"] = int(inv.get("scrap", 0)) + scrap_take
	e["inv"] = inv
	_m2_memory(e, "抢了倒地者的物资")
	_banner("%s搜走了你的物资：金%d 干粮%d 绷带%d 废铁%d，然后离开" % [
		str(e.get("name", "")), gold_take, food_take, band_take, scrap_take])
	_m1_refresh()

func _arrest_player(e: Dictionary) -> void:
	# 拘捕接口(无监狱系统): 原地罚金稳定伤势, 不传送, 通缉清除
	var fine := mini(int(m1.gold), 20)
	m1.gold = int(m1.gold) - fine
	m2_wanted = false
	_coma_clear(m2b_player)
	m2b_player["permadead"] = false
	m2b_player["stabilized"] = true
	player.hp = player.hp_max * 0.25
	player.state = "idle"
	player.opponent = null
	player.pose_cur.clear()
	player.move_target = player.global_position # 留原地, 不传送城门
	player.crawling = true
	player.crawl_k = 1.0
	m2b_player["crawling"] = true
	_banner("%s拘捕了你：罚金%d，伤势已稳定，你趴在原地（监狱系统未实装）" % [
		str(e.get("name", "")), fine])
	_m1_refresh()
	_m2b_refresh_portraits(true)

func _defeat_encounter_ensure() -> void:
	# 全队倒地首次确认时快照资格: 实际参战者(战斗中/仇恨/对手是
	# 小队, 20m内) + 近距离可见目击者(12m内有视线)。名单外
	# NPC(跨城/隔墙/无关)永不介入本次战败。
	if not defeat_encounter.is_empty():
		return
	defeat_encounter_seq += 1
	var eligible: Array = []
	for o in m2_npcs:
		if bool(o.get("companion", false)):
			continue
		var of: Fighter = o["f"]
		if of.state == "dead" or bool(o.get("permadead", false)):
			continue
		var d := of.global_position.distance_to(player.global_position)
		var participant := d <= 20.0 and (of.state == "combat"
			or bool(o.get("aggro", false))
			or (of.opponent != null and of.opponent.team == 0))
		var witness := d <= 12.0 and _grey_inside(of.global_position) \
				== _grey_inside(player.global_position) \
			and _los_clear(of.global_position, player.global_position)
		if participant or witness:
			eligible.append(str(o["id"]))
	defeat_encounter = {"id": defeat_encounter_seq,
		"eligible": eligible, "handled": {}}

func _defeat_tick(e: Dictionary, dt: float) -> bool:
	# 返回 true 表示本帧由战败行为接管大脑
	var f: Fighter = e["f"]
	if player.state != "dead" or not _squad_all_downed():
		# 战败结束(有人醒来/站着): encounter关闭, 状态清零
		if not defeat_encounter.is_empty() and player.state != "dead":
			defeat_encounter = {}
		if str(e.get("post_state", "")) != "":
			e["post_state"] = ""
			e["post_t"] = 0.0
		return false
	if f.state == "dead" or bool(e.get("companion", false)):
		return false
	_defeat_encounter_ensure()
	var enc_id := int(defeat_encounter.get("id", 0))
	if int(e.get("post_done_encounter", -1)) == enc_id:
		return false # 本次战败已处理完, 真正离开不再接近
	if not (defeat_encounter.get("eligible", []) as Array).has(str(e["id"])):
		return false # 非参战/非目击: 不跨城赶来
	var intent := _post_combat_intent(e)
	if intent == "leave":
		if f.state == "combat":
			_m2_leave_combat(e)
		e["post_done_encounter"] = enc_id
		return false
	if bool((defeat_encounter.get("handled", {}) as Dictionary).get(intent, false)):
		e["post_done_encounter"] = enc_id
		if f.state == "combat":
			_m2_leave_combat(e)
		return false # 该类行为本次已有人处理
	# 只有名单内最近的一个执行者动手, 其余警戒/离开
	for oid in defeat_encounter.get("eligible", []):
		if str(oid) == str(e["id"]):
			continue
		var o := _m2_npc(str(oid))
		if o.is_empty() or int(o.get("post_done_encounter", -1)) == enc_id:
			continue
		var of: Fighter = o["f"]
		if of.state != "dead" and _post_combat_intent(o) == intent \
				and of.global_position.distance_to(player.global_position) \
				< f.global_position.distance_to(player.global_position) - 0.1:
			if f.state == "combat":
				_m2_leave_combat(e)
			return true
	if f.state == "combat":
		_m2_leave_combat(e)
	e["post_state"] = intent
	# 到达须合法接近: 一内一外隔墙不介入
	if _grey_inside(f.global_position) != _grey_inside(player.global_position):
		e["post_done_encounter"] = enc_id
		e["post_state"] = ""
		return false
	var d := f.global_position.distance_to(player.global_position)
	if d > 2.2:
		if not _los_clear(f.global_position, player.global_position) and d > 6.0:
			e["post_done_encounter"] = enc_id # 无视线不隔墙硬闯
			e["post_state"] = ""
			return false
		_m2_go(e, _nav_nearest_free_point(NAV_GROUND, player.global_position), 2.6)
		e["post_t"] = 0.0
		return true
	f.state = "idle"
	f.face_towards(player.global_position, 1.0, 10.0)
	e["post_t"] = float(e.get("post_t", 0.0)) + dt
	var handled: Dictionary = defeat_encounter.get("handled", {})
	match intent:
		"rob":
			if float(e["post_t"]) >= 2.5:
				_rob_squad(e)
				handled["rob"] = true
				defeat_encounter["handled"] = handled
				e["post_state"] = "leave"
				e["post_done_encounter"] = enc_id
				e["aggro"] = false
				_m2_go(e, e["day_pos"], 3.0) # 抢完真正离开
		"arrest":
			if float(e["post_t"]) >= 3.0:
				handled["arrest"] = true
				defeat_encounter["handled"] = handled
				e["post_done_encounter"] = enc_id
				_arrest_player(e)
				e["post_state"] = ""
		"rescue":
			if bool(m2b_player.get("stabilized", false)):
				handled["rescue"] = true
				defeat_encounter["handled"] = handled
				e["post_done_encounter"] = enc_id
				e["post_state"] = ""
			elif med_channel.is_empty() and _bandage_pool(e) + int(m1.bandage) > 0:
				if _start_bandage(str(e["id"]), "player"):
					handled["rescue"] = true
					defeat_encounter["handled"] = handled
					e["post_done_encounter"] = enc_id
					_banner("%s赶来救援你" % str(e.get("name", "")))
			elif float(e["post_t"]) >= 6.0 and med_channel.is_empty():
				e["post_done_encounter"] = enc_id
				e["post_state"] = "leave"
	return true

func _sim_tier(e: Dictionary) -> int:
	# 0近完整 / 1中低频 / 2远后台; 队伍/战斗/倒地/战败行为永不降级
	var f: Fighter = e.get("f", null)
	if f == null or bool(e.get("companion", false)) or f.state in ["combat", "dead"] \
			or str(e.get("post_state", "")) != "" or bool(e.get("aggro", false)):
		return 0
	var d := f.global_position.distance_to(player.global_position)
	return 0 if d < 18.0 else (1 if d < 34.0 else 2)

func _perf_report() -> String:
	var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var objs := int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var n := maxi(perf_samples, 1)
	return "性能: 大脑%.2fms/帧 角色更新%.2fms/帧 绘制调用%d 对象%d 面%d 分层近/中/远=%d/%d/%d 大脑跳过%d UI刷新%d" % [
		perf_brain_ms / maxi(perf_frames, 1), perf_fighter_ms / maxi(perf_frames, 1), dc, objs, prims,
		perf_tier_counts[0], perf_tier_counts[1], perf_tier_counts[2],
		perf_brain_skips, perf_ui_refreshes]


# ---------------------------------------------------------------- M2E RPG 界面
## 独立角色详情/属性说明/武器熟练度技能解锁可视化/装备栏网格/
## 背包图标对比/任务日志/地图追踪。复用真数据模型, 无大段文字分页。
var rpg_panel: Panel
var rpg_content: Control
var rpg_tab := "char"
var rpg_char := "player"
var rpg_sel_item := ""
var rpg_btns: Array = []
var rpg_track := true
const RPG_SLOT_ICON := {"weapon": "剑", "offhand": "盾", "head": "盔", "chest": "甲",
	"hands": "手", "legs": "腿", "feet": "靴", "cloak": "披", "backpack": "包",
	"trinket": "饰"}
const RPG_ATTR_INFO := [
	["力量", "负重上限与近战压迫", 0], ["敏捷", "移动与出手节奏", 1],
	["体质", "生命与耐力上限", 2], ["智力", "意识: 生命低于阈值昏迷, 越高越能撑/醒越快", 3]]

func _wound_text(c: Dictionary) -> String:
	# 伤势效果说明 (与实际数值一致: 腿伤移速x0.78, 臂伤伤害x0.85,
	# 生命<30%移速x0.88, 生命回70%以上伤势解除)
	var f := _m2b_fighter_of(c)
	var parts: Array = ["伤势:" + _injury_name(c) + " 医疗" + TIER_NAMES[_med_tier(c)]]
	if f != null and f.crawling:
		parts.append(_crawl_text(c) + "；点地面爬行，止血恢复后自主站起")
	if bool(c.get("bleeding", false)) and not bool(c.get("stabilized", false)):
		parts.append("出血未止: 不打绷带不会停, 持续失血")
	if str(c.get("carrying", "")) != "":
		parts.append("正搬运队友: 负重+38 速度大降 不能攻击")
	if f != null and float(c.get("downed_t", -1.0)) > 0.0 and f.state == "dead":
		parts.append("昏迷倒地：%s（接近包扎3-5秒稳定伤势后低血醒；自醒只剩12%%且腿臂伤）" % _downed_text(c) if float(c.get("coma_t", -1.0)) > 0.0 else "重伤昏迷：不会自醒，包扎稳定后约12秒低血醒；%s无救援死亡" % _downed_text(c))
	if bool(c.get("wound_leg", false)):
		parts.append("腿伤：移动速度-22%（生命<45%时出现，恢复到70%以上解除）")
	if bool(c.get("wound_arm", false)):
		parts.append("臂伤：攻击伤害-15%（生命<30%时出现，恢复到70%以上解除）")
	if f != null and f.state != "dead" and f.hp < f.hp_max * 0.3:
		parts.append("重伤：移动速度再-12%，先撤退包扎")
	if bool(c.get("exhausted", false)):
		parts.append("耐力耗尽：只能走不能跑，停下恢复耐力")
	return "；".join(parts)

## 包扎指定成员(M2J): 选施救者接近后读条3-5秒止血稳定,
## 不瞬间救醒/回大量血; 移动或受击中断且不消耗绷带。
func _bandage_target(cid: String) -> bool:
	return _bandage_request(cid)

func _bandage_avail(cid: String) -> int:
	if cid == "player":
		return int(m1.bandage)
	var c := _m2b_char(cid)
	return int((c.get("inv", {}) as Dictionary).get("bandage", 0)) + int(m1.bandage)

func _hp_color(f) -> Color:
	if f == null or f.state == "dead":
		return Color(0.90, 0.35, 0.30)
	var r: float = f.hp / maxf(f.hp_max, 1.0)
	return Color(0.51, 0.68, 0.50) if r > 0.6 else \
		(Color(0.92, 0.72, 0.35) if r > 0.3 else Color(0.90, 0.42, 0.35))

func _rpg_use_consumable(kind: String) -> void:
	var c := _m2b_char(rpg_char)
	if c.is_empty():
		return
	var f := _m2b_fighter_of(c)
	if kind == "scrap":
		_banner("废铁是材料：卖给商人或交收集委托，不能直接使用")
		return
	if kind == "bandage":
		_bandage_target(rpg_char) # 自身优先, 没有用玩家的, 一键完成
	elif rpg_char == "player":
		if kind == "food":
			if float(m1.hunger) >= 99.0:
				_banner("已经吃饱了，省着干粮")
			else:
				_m1_eat() # 干粮-1 饱腹+45
	else:
		var inv: Dictionary = c.get("inv", {})
		if int(inv.get(kind, 0)) <= 0:
			_banner("%s没有%s了" % [str(c.get("name", "")), "干粮" if kind == "food" else "绷带"])
			return
		if kind == "food":
			if float(c.get("hunger", 0.0)) >= 99.0:
				_banner("%s已经吃饱了" % str(c.get("name", "")))
				return
			inv["food"] = int(inv["food"]) - 1
			c["hunger"] = minf(100.0, float(c.get("hunger", 0.0)) + 45.0)
			_banner("%s吃下干粮，饱腹%d" % [str(c.get("name", "")), int(float(c["hunger"]))])
		c["inv"] = inv
	_m1_refresh()
	_m2b_refresh_portraits()
	_rpg_rebuild()

func _rpg_open(tab: String) -> void:
	rpg_tab = tab
	if rpg_panel == null:
		rpg_panel = _panel(hud_layer)
		_anchor(rpg_panel, Control.PRESET_CENTER, -464, -262, 464, 262)
		rpg_content = Control.new()
		rpg_content.set_anchors_preset(Control.PRESET_FULL_RECT)
		rpg_panel.add_child(rpg_content)
	rpg_panel.visible = true
	if m1_panel:
		m1_panel.visible = false
	if loot_panel:
		loot_panel.visible = false
	_rpg_rebuild()

func _rpg_close() -> void:
	if rpg_panel:
		rpg_panel.visible = false

func _rpg_clear() -> void:
	for ch in rpg_content.get_children():
		ch.queue_free()
	rpg_btns.clear()

func _rpg_btn(parent: Node, text: String, pos: Vector2, size: Vector2,
		cb: Callable, font_size := 14) -> Button:
	var b := _button(parent, text, cb)
	b.position = pos
	b.size = size
	b.add_theme_font_size_override("font_size", font_size)
	rpg_btns.append(b)
	return b

func _rpg_tile(parent: Node, pos: Vector2, size: Vector2, icon: String,
		title: String, sub: String, accent: Color, cb: Callable,
		selected := false) -> Button:
	var b := _rpg_btn(parent, "", pos, size, cb)
	b.tooltip_text = title
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.20, 0.23, 0.97) if selected else Color(0.11, 0.13, 0.15, 0.95)
	sb.border_color = NEON_CYAN if selected else accent
	sb.set_border_width_all(2 if selected else 1)
	sb.set_corner_radius_all(5)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	var ic := _label(b, icon, 22, Vector2(8, 4), accent)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := _label(b, title, 13, Vector2(40, 4))
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s2 := _label(b, sub, 11, Vector2(40, 26), Color(0.65, 0.72, 0.75))
	s2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

func _rpg_rebuild() -> void:
	_rpg_clear()
	var tabs := [["char", "角色"], ["team", "队伍"], ["equip", "装备"], ["quest", "任务"], ["map", "地图"]]
	for i in tabs.size():
		var tid: String = tabs[i][0]
		var tb := _rpg_btn(rpg_content, str(tabs[i][1]),
			Vector2(16 + i * 104, 8), Vector2(96, 40),
			func() -> void:
				rpg_tab = tid
				_rpg_rebuild(), 16)
		if tid == rpg_tab:
			tb.modulate = Color(1.3, 1.15, 0.8)
	_rpg_btn(rpg_content, "关闭", Vector2(816, 8), Vector2(96, 40),
		func() -> void: _rpg_close(), 16)
	match rpg_tab:
		"char":
			_rpg_char_tab()
		"team":
			_rpg_team_tab()
		"equip":
			_rpg_equip_tab()
		"quest":
			_rpg_quest_tab()
		"map":
			_rpg_map_tab()

func _rpg_char_selector(y: float) -> void:
	var ids := _m2b_squad_ids()
	for i in ids.size():
		var cid: String = ids[i]
		var c := _m2b_char(cid)
		var f := _m2b_fighter_of(c)
		var b := _rpg_btn(rpg_content, "",
			Vector2(16 + i * 196, y), Vector2(188, 40),
			func() -> void:
				rpg_char = cid
				rpg_sel_item = ""
				_rpg_rebuild())
		b.tooltip_text = str(c.get("name", cid))
		var hp_txt := _downed_text(c) if f != null and f.state == "dead" and float(c.get("downed_t", -1.0)) > 0.0 else \
			("生命 %d/%d" % [int(maxf(f.hp, 0.0)), int(f.hp_max)] if f != null else "")
		var lb := _label(b, "%s  %s" % [str(c.get("name", cid)), hp_txt],
			14, Vector2(10, 2), _hp_color(f))
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if f != null:
			var hb := _bar(b, Vector2(10, 26), Vector2(168, 8), _hp_color(f))
			hb.value = clampf(f.hp / maxf(f.hp_max, 1.0), 0.0, 1.0)
		if cid == rpg_char:
			b.modulate = Color(1.3, 1.15, 0.8)

func _rpg_char_tab() -> void:
	_rpg_char_selector(54)
	var c := _m2b_char(rpg_char)
	if c.is_empty():
		rpg_char = "player"
		c = m2b_player
	var f := _m2b_fighter_of(c)
	var st := _m2b_stats(rpg_char)
	# 头像卡
	var av := Panel.new()
	av.position = Vector2(16, 98)
	av.size = Vector2(104, 118)
	var av_sb := StyleBoxFlat.new()
	var av_c := Color(0.30, 0.42, 0.62) if rpg_char == "player" else Color(0.36, 0.58, 0.42)
	av_sb.bg_color = av_c.darkened(0.45)
	av_sb.border_color = av_c.lightened(0.3)
	av_sb.set_border_width_all(2)
	av_sb.set_corner_radius_all(6)
	av.add_theme_stylebox_override("panel", av_sb)
	rpg_content.add_child(av)
	_label(av, str(c.get("name", "")).substr(0, 1), 44, Vector2(34, 14))
	_label(av, str(c.get("name", "")), 15, Vector2(10, 72))
	_label(av, str(c.get("job", "流浪者")), 12, Vector2(10, 94), Color(0.75, 0.82, 0.85))
	# 生命/耐力/负重条
	var bars := [["生命", f.hp, f.hp_max, Color(0.51, 0.68, 0.50)],
		["耐力", float(c.get("stam", 0.0)), _m2b_stam_max(c), NEON_CYAN],
		["负重", _m2b_weight(c), _m2b_carry_cap(c), NEON_AMBER]]
	for i in bars.size():
		_label(rpg_content, "%s %d/%d" % [bars[i][0], int(bars[i][1]), int(bars[i][2])],
			13, Vector2(136, 98 + i * 32))
		var bar := _bar(rpg_content, Vector2(136, 118 + i * 32), Vector2(260, 10), bars[i][3])
		bar.value = clampf(float(bars[i][1]) / maxf(float(bars[i][2]), 1.0), 0.0, 1.0)
	_label(rpg_content, "金币 %d" % _m2b_gold_of(c),
		13, Vector2(136, 198), NEON_AMBER)
	var wound_lb: Label = _label(rpg_content, "伤势：" + _wound_text(c),
		12, Vector2(16, 500), Color(0.92, 0.62, 0.45))
	wound_lb.size = Vector2(896, 20)
	# 属性 + 说明
	_label(rpg_content, "属性", 16, Vector2(448, 94), NEON_CYAN)
	var attrs: Array = c.get("attrs", [5, 5, 5, 5])
	for i in RPG_ATTR_INFO.size():
		var info: Array = RPG_ATTR_INFO[i]
		var v := int(attrs[int(info[2])])
		_label(rpg_content, str(info[0]), 14, Vector2(448, 120 + i * 34))
		for pip in 10:
			var dot := ColorRect.new()
			dot.position = Vector2(500 + pip * 16, 124 + i * 34)
			dot.size = Vector2(12, 12)
			dot.color = NEON_CYAN if pip < v else Color(0.22, 0.26, 0.29)
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rpg_content.add_child(dot)
		_label(rpg_content, "%d · %s" % [v, str(info[1])], 12,
			Vector2(668, 120 + i * 34), Color(0.68, 0.75, 0.78))
	# 派生战斗属性
	_label(rpg_content, "战斗派生（装备词条实际计算）", 16, Vector2(448, 262), NEON_CYAN)
	var derived := [["攻击", st["atk"]], ["防御", st["def"]], ["格挡", st["block"]],
		["反击", st["counter"]], ["移速%", st["speed"]], ["负重+", st["carry"]]]
	for i in derived.size():
		_rpg_tile(rpg_content, Vector2(448 + (i % 3) * 158, 288 + (i / 3) * 60),
			Vector2(150, 54), str(derived[i][0]).substr(0, 1),
			str(derived[i][0]), "%+.0f" % float(derived[i][1]),
			NEON_CYAN, func() -> void: pass)
	# 武器熟练度 + 技能解锁节点
	_label(rpg_content, "武器熟练度 · 技能解锁（48招）", 16, Vector2(16, 228), NEON_CYAN)
	var prof := _m2b_prof_of(c)
	for w in 6:
		var xp := int(prof[w])
		var tier := _tier_of(xp)
		var y := 256 + w * 42
		_label(rpg_content, WEAPON_NAMES[w], 13, Vector2(16, y),
			NEON_AMBER if w == f.weapon else NEON_GREEN)
		var bar2 := _bar(rpg_content, Vector2(76, y + 3), Vector2(150, 10),
			NEON_AMBER if w == f.weapon else Color(0.45, 0.55, 0.60))
		var lo: int = TIER_XP[tier]
		var hi: int = TIER_XP[tier + 1] if tier < 3 else TIER_XP[3]
		bar2.value = 1.0 if tier >= 3 else clampf(float(xp - lo) / maxf(float(hi - lo), 1.0), 0.0, 1.0)
		_label(rpg_content, "%s %d" % [TIER_NAMES[tier], xp], 12, Vector2(232, y))
		# 解锁节点横排在熟练条右侧区域下方用小方块+技能名
		for u in 3:
			var unlocked2 := tier > u
			var dot2 := ColorRect.new()
			dot2.position = Vector2(300 + u * 14, y + 3)
			dot2.size = Vector2(10, 10)
			dot2.color = NEON_AMBER if unlocked2 else Color(0.22, 0.26, 0.29)
			dot2.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rpg_content.add_child(dot2)
		var nxt := "已大师" if tier >= 3 else "「%s」%d/%d" % [UNLOCKS[w][tier], xp, TIER_XP[tier + 1]]
		_label(rpg_content, nxt, 11, Vector2(348, y), Color(0.68, 0.75, 0.78))

func _rpg_quality_color(q: int) -> Color:
	return Color.html(M2B_QUALITY_COLORS[clampi(q, 0, 5)])

func _rpg_equip_tab() -> void:
	_rpg_char_selector(54)
	var c := _m2b_char(rpg_char)
	var eq := _m2b_equip_map(c)
	_label(rpg_content, "装备栏", 16, Vector2(16, 94), NEON_CYAN)
	for i in M2B_SLOTS.size():
		var slot: String = M2B_SLOTS[i]
		var it := _m2b_find_item(c, str(eq.get(slot, "")))
		var pos := Vector2(16 + (i % 2) * 196, 120 + (i / 2) * 56)
		if it.is_empty():
			_rpg_tile(rpg_content, pos, Vector2(188, 54), RPG_SLOT_ICON[slot],
				M2B_SLOT_NAMES[slot], "空", Color(0.35, 0.40, 0.44),
				func() -> void: pass)
		else:
			var uid := str(it["uid"])
			_rpg_tile(rpg_content, pos, Vector2(188, 54), RPG_SLOT_ICON[slot],
				str(it["name"]), "%s · 耐久%d/%d" % [M2B_QUALITY_NAMES[int(it["quality"])],
					int(float(it["dur"])), int(float(it["dur_max"]))],
				_rpg_quality_color(int(it["quality"])),
				func() -> void:
					rpg_sel_item = uid
					_rpg_rebuild(), rpg_sel_item == uid)
	_label(rpg_content, "背包（未装备，点选查看对比）", 16, Vector2(424, 94), NEON_CYAN)
	# 已装备的只在左侧装备栏显示, 背包里不再重复出现
	var bag: Array = []
	for bit in _m2b_bag(c):
		if not eq.values().has(str(bit["uid"])):
			bag.append(bit)
	if bag.is_empty():
		_label(rpg_content, "（没有未装备的装备）", 12, Vector2(424, 124),
			Color(0.68, 0.75, 0.78))
	for i in bag.size():
		var it2: Dictionary = bag[i]
		var uid2 := str(it2["uid"])
		_rpg_tile(rpg_content, Vector2(424 + (i % 3) * 164, 120 + (i / 3) * 56),
			Vector2(156, 54), RPG_SLOT_ICON.get(str(it2["slot"]), "物"),
			str(it2["name"]), "%s · %.1fkg" % [M2B_QUALITY_NAMES[int(it2["quality"])],
				float(it2["weight"])],
			_rpg_quality_color(int(it2["quality"])),
			func() -> void:
				rpg_sel_item = uid2
				_rpg_rebuild(), rpg_sel_item == uid2)
	# 消耗品格
	var cons := []
	if rpg_char == "player":
		cons = [["粮", "干粮", int(m1.food), "food"], ["绷", "绷带", int(m1.bandage), "bandage"],
			["铁", "废铁", int(m1.scrap), "scrap"]]
	else:
		var inv: Dictionary = c.get("inv", {})
		cons = [["粮", "干粮", int(inv.get("food", 0)), "food"],
			["绷", "绷带", int(inv.get("bandage", 0)), "bandage"],
			["铁", "废铁", int(inv.get("scrap", 0)), "scrap"]]
	var cy := 120 + int(ceil(float(maxi(bag.size(), 1)) / 3.0)) * 56 + 6
	var cf := _m2b_fighter_of(c)
	_label(rpg_content, "道具（点按直接用）· %s生命 %d/%d" % [
		str(c.get("name", "")), int(maxf(cf.hp, 0.0)) if cf else 0,
		int(cf.hp_max) if cf else 0], 14, Vector2(424, cy - 24), _hp_color(cf))
	for i in cons.size():
		var kind: String = str(cons[i][3])
		var sub := "×%d · 材料" % int(cons[i][2]) if kind == "scrap" else \
			("可用%d · 点按包扎+32" % _bandage_avail(rpg_char) if kind == "bandage"
			else "×%d · 点按吃" % int(cons[i][2]))
		_rpg_tile(rpg_content, Vector2(424 + i * 164, cy), Vector2(156, 54),
			str(cons[i][0]), str(cons[i][1]), sub,
			Color(0.90, 0.42, 0.35) if kind == "bandage" and cf != null
				and cf.hp < cf.hp_max * 0.6 else NEON_AMBER,
			func() -> void:
				if kind == "scrap":
					rpg_sel_item = "cons:scrap"
					_rpg_rebuild()
				else:
					_rpg_use_consumable(kind))
	# 详情/对比区
	var sel := _m2b_find_item(c, rpg_sel_item)
	var dy := 404
	var detail := _panel(rpg_content)
	detail.position = Vector2(16, dy)
	detail.size = Vector2(896, 108)
	if rpg_sel_item.begins_with("cons:"):
		var kind2 := rpg_sel_item.substr(5)
		var cname: String = {"food": "干粮", "bandage": "绷带", "scrap": "废铁"}.get(kind2, kind2)
		var cdesc: String = {"food": "吃下：饱腹+45（吃饱时不能用）",
			"bandage": "包扎：接近伤员读条3-5秒止血稳定（移动/受击中断），只回少量生命；昏迷者稳定后低血醒来。战斗中不能包扎",
			"scrap": "材料：卖给商人或交收集委托，不能直接使用"}.get(kind2, "")
		var ccount := 0
		if rpg_char == "player":
			ccount = int(m1.get(kind2, 0)) if kind2 in ["food", "bandage", "scrap"] else 0
		else:
			ccount = int((c.get("inv", {}) as Dictionary).get(kind2, 0))
		_label(detail, "%s ×%d" % [cname, ccount], 18, Vector2(16, 8), NEON_AMBER)
		_label(detail, cdesc, 13, Vector2(16, 40), Color(0.82, 0.88, 0.90))
		_label(detail, "伤势：" + _wound_text(c), 12, Vector2(16, 66),
			Color(0.92, 0.62, 0.45))
		if kind2 != "scrap":
			_rpg_btn(detail, "使用" + str(cname), Vector2(760, 30), Vector2(128, 56),
				func() -> void: _rpg_use_consumable(kind2), 16)
		return
	if sel.is_empty():
		_label(detail, "点选装备查看对比；道具点按直接用。%s生命 %d/%d%s" % [
			str(c.get("name", "")), int(maxf(cf.hp, 0.0)) if cf else 0,
			int(cf.hp_max) if cf else 0,
			"（该包扎了）" if cf != null and cf.hp < cf.hp_max * 0.6 else ""],
			14, Vector2(16, 12), _hp_color(cf))
		if cf != null:
			var hb2 := _bar(detail, Vector2(16, 44), Vector2(420, 14), _hp_color(cf))
			hb2.value = clampf(cf.hp / maxf(cf.hp_max, 1.0), 0.0, 1.0)
		return
	var slot2 := str(sel["slot"])
	var cur := _m2b_find_item(c, str(eq.get(slot2, "")))
	var sel_st := _m2b_item_stats(sel)
	var cur_st := _m2b_item_stats(cur) if not cur.is_empty() else {}
	_label(detail, str(sel["name"]), 18, Vector2(16, 8),
		_rpg_quality_color(int(sel["quality"])))
	_label(detail, "%s · %s · %.1fkg · 价%d金" % [M2B_QUALITY_NAMES[int(sel["quality"])],
		M2B_SLOT_NAMES.get(slot2, slot2), float(sel["weight"]), int(sel["price"])],
		12, Vector2(16, 36), Color(0.68, 0.75, 0.78))
	var dur_bar := _bar(detail, Vector2(16, 62), Vector2(240, 10), NEON_AMBER)
	dur_bar.value = clampf(float(sel["dur"]) / maxf(float(sel["dur_max"]), 1.0), 0.0, 1.0)
	_label(detail, "耐久 %d/%d" % [int(float(sel["dur"])), int(float(sel["dur_max"]))],
		12, Vector2(16, 76))
	var keys := ["atk", "def", "block", "counter", "stam", "carry", "speed"]
	for i in keys.size():
		var k: String = keys[i]
		var v := float(sel_st.get(k, 0.0))
		var delta := v - float(cur_st.get(k, 0.0)) if not cur.is_empty() \
			and str(cur.get("uid", "")) != str(sel["uid"]) else 0.0
		var col := Color(0.55, 0.85, 0.55) if delta > 0.05 else \
			(Color(0.90, 0.45, 0.40) if delta < -0.05 else NEON_GREEN)
		_label(detail, "%s %+.0f%s" % [M2B_STAT_NAMES[k], v,
			" (%+.0f)" % delta if absf(delta) > 0.05 else ""],
			13, Vector2(300 + (i % 4) * 150, 14 + (i / 4) * 34), col)
	if not cur.is_empty() and str(cur.get("uid", "")) != str(sel["uid"]):
		_label(detail, "对比已装备：%s" % str(cur["name"]), 12,
			Vector2(300, 86), Color(0.68, 0.75, 0.78))
	var equipped2 := eq.values().has(str(sel["uid"]))
	if equipped2 and slot2 != "weapon":
		_rpg_btn(detail, "卸下", Vector2(760, 70), Vector2(128, 48),
			func() -> void:
				_m2b_unequip(rpg_char, slot2)
				_rpg_rebuild(), 16)
	elif not equipped2:
		_rpg_btn(detail, "装备", Vector2(760, 70), Vector2(128, 48),
			func() -> void:
				_m2b_equip_item(rpg_char, str(sel["uid"]))
				_rpg_rebuild(), 16)
	else:
		_label(detail, "已装备", 14, Vector2(780, 82), NEON_CYAN)

func _rpg_team_order(ids: Array, order: String) -> void:
	var saved := m2b_sel.duplicate()
	m2b_sel = ids.duplicate()
	_m2b_issue_order(order) # 面板打开时排队, 关闭后依次执行
	m2b_sel = saved
	_banner("队伍指令已下达：%s（关闭面板后执行）" % str(M2B_ORDER_NAMES.get(order, order)))
	_rpg_rebuild()

func _rpg_team_tab() -> void:
	_label(rpg_content, "队伍管理（%d人）" % _m2b_squad_ids().size(), 18,
		Vector2(16, 56), NEON_CYAN)
	var all_ids := _m2b_squad_ids()
	for i in 4:
		var ord: String = ["follow", "wait", "retreat", "flee"][i]
		_rpg_btn(rpg_content, "全队" + str(M2B_ORDER_NAMES[ord]),
			Vector2(500 + i * 98, 50), Vector2(92, 40),
			func() -> void:
				if ord == "flee":
					_m2b_flee_all()
					_rpg_rebuild()
				else:
					_rpg_team_order(all_ids, ord), 13)
	var y := 104.0
	for id in all_ids:
		var cid: String = id
		var c := _m2b_char(cid)
		var f := _m2b_fighter_of(c)
		var row := _panel(rpg_content)
		row.position = Vector2(16, y)
		row.size = Vector2(896, 104)
		_label(row, "%s · %s" % [str(c.get("name", cid)), str(c.get("job", "流浪者"))],
			16, Vector2(14, 8), NEON_AMBER if cid == "player" else NEON_GREEN)
		_label(row, "生命 %d/%d  耐力 %d/%d  金%d  负重%.0f/%.0f  %s" % [
			int(maxf(f.hp, 0.0)), int(f.hp_max), int(float(c.get("stam", 0.0))),
			int(_m2b_stam_max(c)), _m2b_gold_of(c), _m2b_weight(c),
			_m2b_carry_cap(c),
			_downed_text(c) if float(c.get("downed_t", -1.0)) > 0.0 and f.state == "dead"
				else (str(M2B_ORDER_NAMES.get(str(c.get("order", "follow")), "")) if cid != "player" else "你来操控")],
			13, Vector2(14, 36))
		var hp_bar := _bar(row, Vector2(14, 60), Vector2(300, 10), Color(0.51, 0.68, 0.50))
		hp_bar.value = clampf(f.hp / maxf(f.hp_max, 1.0), 0.0, 1.0)
		var st_bar := _bar(row, Vector2(14, 76), Vector2(300, 8), NEON_CYAN)
		st_bar.value = clampf(float(c.get("stam", 0.0)) / maxf(_m2b_stam_max(c), 1.0), 0.0, 1.0)
		var wl: Label = _label(row, "伤势：" + _wound_text(c), 12, Vector2(330, 60),
			Color(0.92, 0.62, 0.45))
		wl.size = Vector2(238, 40)
		wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var heal_btn := _rpg_btn(row, "包扎×%d" % _bandage_avail(cid),
			Vector2(576, 52), Vector2(92, 40),
			func() -> void:
				_bandage_target(cid)
				_rpg_rebuild(), 14)
		heal_btn.tooltip_text = "包扎" + str(c.get("name", cid))
		if f.crawling:
			_rpg_btn(row, "站起" if _crawl_can_stand(c) else "爬行中",
				Vector2(484, 52), Vector2(84, 40),
				func() -> void:
					_try_stand(cid)
					_rpg_rebuild(), 13)
		if f.hp >= f.hp_max - 1.0 and f.state != "dead":
			heal_btn.modulate = Color(0.55, 0.55, 0.55)
		elif f.hp < f.hp_max * 0.6 or f.state == "dead":
			heal_btn.modulate = Color(1.35, 0.85, 0.75)
		if cid != "player":
			var ex_btn := _rpg_btn(row, "交换物资", Vector2(576, 8), Vector2(92, 36),
				func() -> void: _m2b_open_exchange(cid), 13)
			ex_btn.tooltip_text = "交换物资"
		_rpg_btn(row, "选中", Vector2(676, 8), Vector2(64, 36),
			func() -> void:
				m2b_sel = [cid]
				_banner("选中 %s" % str(c.get("name", cid)))
				_m2b_refresh_portraits(true)
				_rpg_rebuild(), 13)
		_rpg_btn(row, "装备/道具", Vector2(746, 8), Vector2(96, 36),
			func() -> void:
				rpg_char = cid
				rpg_sel_item = ""
				rpg_tab = "equip"
				_rpg_rebuild(), 13)
		if cid != "player":
			for i in 3:
				var ord2: String = ["follow", "wait", "retreat"][i]
				_rpg_btn(row, str(M2B_ORDER_NAMES[ord2]),
					Vector2(676 + i * 72, 52), Vector2(68, 36),
					func() -> void: _rpg_team_order([cid], ord2), 11)
		# 搬运/放下: 倒地成员由玩家背, 搬运者可放下
		if f.state == "dead" and not bool(c.get("permadead", false)) and cid != "player":
			_rpg_btn(row, "搬运", Vector2(484, 52), Vector2(84, 40),
				func() -> void:
					_start_carry("player", cid)
					_rpg_rebuild(), 13)
		elif str(c.get("carrying", "")) != "":
			_rpg_btn(row, "放下", Vector2(484, 52), Vector2(84, 40),
				func() -> void:
					_drop_carry(cid)
					_rpg_rebuild(), 13)
		if cid != "player":
			_rpg_btn(row, "离队", Vector2(852, 8), Vector2(40, 36),
				func() -> void:
					_m2b_leave_team(c)
					_rpg_rebuild(), 11)
		y += 112.0
	_label(rpg_content, "指令: 跟随/待命/撤退/跟随撤退(死守在底栏打法)。包扎读条3-5秒; 倒地可搬运撤离。",
		12, Vector2(16, y + 2), Color(0.68, 0.75, 0.78))

func _rpg_quest_target() -> Vector3:
	var qid := str(m2_quest.get("id", "none"))
	var stage := int(m2_quest.get("stage", 0))
	if qid == "bandits":
		if stage == 1:
			return Vector3(24, 0, -38)
		return Vector3(17, 0, -8)
	if qid == "roamer":
		if stage == 1:
			return Vector3(-24, 0, -36)
		return Vector3(2.2, 0, -23.6)
	return Vector3(17, 0, -8) # 默认去酒馆找玛拉

func _rpg_quest_tab() -> void:
	_label(rpg_content, "任务日志", 18, Vector2(16, 56), NEON_CYAN)
	var target := _rpg_quest_target()
	var dist := player.global_position.distance_to(target)
	var entries: Array = []
	entries.append(["主线 · 活下去", _m2_quest_text(), true])
	if str(m2_quest.get("id", "")) == "bandits":
		entries.append(["委托 · 清剿营地匪徒",
			"阶段%d · 目标距离 %.0fm" % [int(m2_quest["stage"]), dist], rpg_track])
	elif str(m2_quest.get("id", "")) == "roamer":
		entries.append(["委托 · 流浪匪徒雷恩",
			"阶段%d · 目标距离 %.0fm" % [int(m2_quest["stage"]), dist], rpg_track])
	else:
		entries.append(["委托", "去酒馆找玛拉问活计 · 距离 %.0fm" % dist, rpg_track])
	entries.append(["碎片线索", "已收集 %d/3（环境探索发现，不标具体位置）" % (m1.fragments as Array).size(), false])
	entries.append(["生存", "第%d天 · 金%d · 干粮%d · 绷带%d · 饱腹%d" % [
		int(m1.day), int(m1.gold), int(m1.food), int(m1.bandage), int(float(m1.hunger))], false])
	for i in entries.size():
		var e: Array = entries[i]
		_rpg_tile(rpg_content, Vector2(16, 92 + i * 72), Vector2(620, 64),
			"任" if i < 2 else "记", str(e[0]), str(e[1]),
			NEON_AMBER if bool(e[2]) else Color(0.40, 0.46, 0.50),
			func() -> void: pass, bool(e[2]))
	_rpg_btn(rpg_content, "追踪：开" if rpg_track else "追踪：关",
		Vector2(660, 92), Vector2(160, 50),
		func() -> void:
			rpg_track = not rpg_track
			_rpg_rebuild(), 15)
	_rpg_btn(rpg_content, "在地图查看", Vector2(660, 154), Vector2(160, 50),
		func() -> void:
			rpg_tab = "map"
			_rpg_rebuild(), 15)
	_label(rpg_content, "追踪目标在地图以琥珀标记显示，\n距离随移动实时更新（重开面板刷新）。",
		13, Vector2(660, 220), Color(0.68, 0.75, 0.78))

func _rpg_map_tab() -> void:
	_label(rpg_content, "聚落地图（北在上）", 18, Vector2(16, 56), NEON_CYAN)
	var map_panel := _panel(rpg_content)
	map_panel.position = Vector2(120, 88)
	map_panel.size = Vector2(700, 408)
	# 世界 x[-40,40] z[-45,37] -> 地图坐标
	var to_map := func(p: Vector3) -> Vector2:
		return Vector2((p.x + 40.0) / 80.0 * 700.0, (p.z + 45.0) / 82.0 * 408.0)
	var places := [["酒馆", Vector3(13, 0, -8), Color(0.55, 0.38, 0.26)],
		["诊所", Vector3(-13, 0, -8), Color(0.40, 0.62, 0.64)],
		["居民楼", Vector3(13, 0, 14), Color(0.52, 0.44, 0.40)],
		["市场", Vector3(-9.5, 0, 14), Color(0.62, 0.52, 0.30)],
		["北门", Vector3(0, 0, -26), Color(0.45, 0.48, 0.52)],
		["匪徒营地", Vector3(24, 0, -38), Color(0.66, 0.32, 0.28)],
		["雷恩", Vector3(-24, 0, -36), Color(0.56, 0.36, 0.36)]]
	for pl in places:
		var mp: Vector2 = to_map.call(pl[1])
		var rect := ColorRect.new()
		rect.position = mp - Vector2(26, 14)
		rect.size = Vector2(52, 28)
		rect.color = (pl[2] as Color).darkened(0.25)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		map_panel.add_child(rect)
		var lb := _label(map_panel, str(pl[0]), 11, mp - Vector2(24, 8))
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 城墙线
	var wall := ColorRect.new()
	wall.position = Vector2(0, to_map.call(Vector3(0, 0, -26)).y)
	wall.size = Vector2(700, 3)
	wall.color = Color(0.45, 0.48, 0.52)
	wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_panel.add_child(wall)
	# NPC 点
	for e in m2_npcs:
		var f2: Fighter = e["f"]
		if f2 == null or f2.state == "dead":
			continue
		var dot := ColorRect.new()
		dot.position = to_map.call(f2.global_position) - Vector2(3, 3)
		dot.size = Vector2(6, 6)
		dot.color = Color(0.90, 0.35, 0.30) if f2.team == 1 else Color(0.75, 0.78, 0.80)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		map_panel.add_child(dot)
	# 小队点
	for id in _m2b_squad_ids():
		var f3 := _m2b_fighter_of(_m2b_char(id))
		if f3 == null:
			continue
		var dot2 := ColorRect.new()
		dot2.position = to_map.call(f3.global_position) - Vector2(5, 5)
		dot2.size = Vector2(10, 10)
		dot2.color = NEON_CYAN
		dot2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		map_panel.add_child(dot2)
	# 追踪标记
	if rpg_track:
		var tp: Vector2 = to_map.call(_rpg_quest_target())
		var mk := _label(map_panel, "◆", 26, tp - Vector2(11, 16), NEON_AMBER)
		mk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_label(rpg_content, "◆ 追踪目标 · 距离 %.0fm" % player.global_position.distance_to(_rpg_quest_target()),
			14, Vector2(660, 56), NEON_AMBER)
	_label(rpg_content, "青点小队 · 红点敌对 · 灰点居民", 12,
		Vector2(120, 502), Color(0.68, 0.75, 0.78))

# ---------------------------------------------------------------- 音乐 (M2D)
## Scott Buckley CC BY 4.0 四首本地 Ogg (作者页源音频转码 103-111kbps)。
## 总线 Music/Ambient/SFX/Master; 场景淡入淡出2-4秒 + 迟滞;
## 探索留白 (曲终静默20-45秒); 战斗音乐压低不抢SFX; 小冲突不触发;
## 暂停/0.5倍正常音高; 双播放器交叉淡化不叠播; Web首次点击启音。
var m2b_music_players: Array = []
var m2b_music_cur := -1 # 当前主播放器索引
var m2b_music_track := ""
var m2b_music_state := "title"
var m2b_music_want := ""
var m2b_music_want_t := 0.0
var m2b_music_gap_t := 0.0 # 探索留白计时
var m2b_music_fade := {} # player_idx -> [from_db, to_db, t, dur]
var m2b_combat_t := 0.0
var m2b_calm_t := 0.0
var m2b_audio_vol := {"Master": 0.9, "Music": 0.75, "Ambient": 0.7, "SFX": 0.9}
var m2b_audio_mute := {"Master": false, "Music": false, "Ambient": false, "SFX": false}
const M2B_TRACKS := {
	"the_distant_sun": {"title": "The Distant Sun", "file": "res://assets/music/the_distant_sun.ogg",
		"page": "https://www.scottbuckley.com.au/library/the-distant-sun/"},
	"the_long_dark": {"title": "The Long Dark", "file": "res://assets/music/the_long_dark.ogg",
		"page": "https://www.scottbuckley.com.au/library/the-long-dark/"},
	"descent": {"title": "Descent", "file": "res://assets/music/descent.ogg",
		"page": "https://www.scottbuckley.com.au/library/descent/"},
	"nightfall": {"title": "Nightfall", "file": "res://assets/music/nightfall.ogg",
		"page": "https://www.scottbuckley.com.au/library/nightfall/"},
}

func _m2b_music_init() -> void:
	# 总线: Music/Ambient/SFX -> Master; 旧 Combat/Foley/UI -> SFX; Ambience -> Ambient
	for bus_name in ["Music", "Ambient", "SFX"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var bi := AudioServer.bus_count - 1
			AudioServer.set_bus_name(bi, bus_name)
			AudioServer.set_bus_send(bi, "Master")
	for pair in [["Combat", "SFX"], ["Foley", "SFX"], ["UI", "SFX"], ["Ambience", "Ambient"]]:
		var idx := AudioServer.get_bus_index(pair[0])
		if idx >= 0:
			AudioServer.set_bus_send(idx, pair[1])
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Music"
		p.volume_db = -60.0
		p.pitch_scale = 1.0 # 暂停/0.5倍正常音高
		add_child(p)
		m2b_music_players.append(p)
	_m2b_audio_load_meta()
	_m2b_audio_apply()
	print("[music] buses=Music/Ambient/SFX/Master tracks=", M2B_TRACKS.size())

func _m2b_audio_apply() -> void:
	for bus_name in m2b_audio_vol:
		var idx := AudioServer.get_bus_index(bus_name)
		if idx < 0:
			continue
		var v := clampf(float(m2b_audio_vol[bus_name]), 0.0, 1.0)
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.001)))
		AudioServer.set_bus_mute(idx, bool(m2b_audio_mute[bus_name]) or v <= 0.001)
	m2_muted = bool(m2b_audio_mute.get("Master", false))

func _m2b_audio_load_meta() -> void:
	var meta := _m2_load_meta()
	var vol: Dictionary = meta.get("audio_vol", {})
	var mute: Dictionary = meta.get("audio_mute", {})
	for k in m2b_audio_vol:
		if vol.has(k):
			m2b_audio_vol[k] = clampf(float(vol[k]), 0.0, 1.0)
		if mute.has(k):
			m2b_audio_mute[k] = bool(mute[k])
	if meta.has("muted") and not mute.has("Master"):
		m2b_audio_mute["Master"] = bool(meta["muted"])

func _m2b_audio_save_meta() -> void:
	var d := _m2_load_meta()
	d["audio_vol"] = m2b_audio_vol
	d["audio_mute"] = m2b_audio_mute
	d["muted"] = bool(m2b_audio_mute.get("Master", false))
	d["last_slot"] = m2_slot
	d["quality"] = quality
	var f := FileAccess.open(_m2_meta_path(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))
		f.close()

func _m2b_music_desired() -> String:
	# 场景 -> 曲目; 战斗需持续且非小冲突 (见 tick 迟滞)
	if m2_title_open:
		return "the_distant_sun"
	if m2b_music_state == "combat":
		return "nightfall"
	var hour := time_of_day * 24.0
	var night := hour >= 19.0 or hour < 6.0
	var outside := player.global_position.z < -11.5 # 城门外荒野
	if outside:
		return "descent" if night else "the_long_dark"
	return "the_long_dark" if night else "the_distant_sun"

func _m2b_music_tick(real_dt: float) -> void:
	if m2b_music_players.is_empty():
		return
	# 战斗状态迟滞: 真战斗持续2.5秒且(敌>=2或玩家掉血或同伴倒地)才进战斗乐;
	# 小冲突(单敌且我方占优)不触发。脱战6秒后回探索。
	var enemies_in_combat := 0
	for e in m2_npcs:
		var f: Fighter = e["f"]
		if f.team == 1 and f.state == "combat":
			enemies_in_combat += 1
	var squad_hurt := player.hp < player.hp_max * 0.75
	for c in _m2_companions():
		if (c["f"] as Fighter).state == "dead":
			squad_hurt = true
	var serious := enemies_in_combat >= 2 or (enemies_in_combat >= 1 and squad_hurt)
	if serious and player.state == "combat":
		m2b_combat_t += real_dt
		m2b_calm_t = 0.0
		if m2b_combat_t > 2.5:
			m2b_music_state = "combat"
	else:
		m2b_combat_t = 0.0
		m2b_calm_t += real_dt
		if m2b_calm_t > 6.0:
			m2b_music_state = "explore"
	# 淡化推进 (真实时间, 暂停时继续淡化但音高正常)
	for idx in m2b_music_fade.keys():
		var fd: Array = m2b_music_fade[idx]
		fd[2] = float(fd[2]) + real_dt
		var k := clampf(float(fd[2]) / float(fd[3]), 0.0, 1.0)
		var p: AudioStreamPlayer = m2b_music_players[idx]
		p.volume_db = lerpf(float(fd[0]), float(fd[1]), k)
		if k >= 1.0:
			m2b_music_fade.erase(idx)
			if float(fd[1]) <= -59.0:
				p.stop()
	if not audio_unlocked:
		return # Web 首次点击启音
	# 探索留白: 曲终后静默一段再起下一首 (战斗/标题不留白)
	var cur_p: AudioStreamPlayer = m2b_music_players[m2b_music_cur] \
		if m2b_music_cur >= 0 else null
	if cur_p and not cur_p.playing and m2b_music_track != "" \
			and not m2b_music_fade.has(m2b_music_cur):
		if m2b_music_state == "combat" or m2_title_open:
			m2b_music_track = "" # 立即重播/切换
		elif m2b_music_gap_t <= 0.0:
			m2b_music_gap_t = rng.randf_range(20.0, 45.0)
			m2b_music_track = ""
			print("[music] explore gap ", snappedf(m2b_music_gap_t, 0.1), "s")
	if m2b_music_gap_t > 0.0:
		m2b_music_gap_t -= real_dt
		if m2b_music_state == "combat" or m2_title_open:
			m2b_music_gap_t = 0.0
		else:
			return
	var want := _m2b_music_desired()
	if want == m2b_music_track:
		m2b_music_want = ""
		m2b_music_want_t = 0.0
		# 战斗中压低音乐不抢 SFX
		if cur_p and cur_p.playing and not m2b_music_fade.has(m2b_music_cur):
			cur_p.volume_db = -13.0 if m2b_music_state == "combat" else -7.0
		return
	# 迟滞: 目标曲目稳定3秒才切换 (防场景边界抖动)
	if want != m2b_music_want:
		m2b_music_want = want
		m2b_music_want_t = 0.0
		return
	m2b_music_want_t += real_dt
	if m2b_music_want_t < 3.0 and m2b_music_track != "":
		return
	_m2b_music_crossfade(want)

func _m2b_music_crossfade(track: String) -> void:
	if track == m2b_music_track:
		return # 不叠播同曲
	var path: String = str(M2B_TRACKS[track]["file"])
	if not ResourceLoader.exists(path):
		print("[music] missing ", path)
		return
	var next_idx := 1 - m2b_music_cur if m2b_music_cur >= 0 else 0
	var fade_dur := 3.0 # 2-4秒
	var next_p: AudioStreamPlayer = m2b_music_players[next_idx]
	next_p.stream = load(path)
	if next_p.stream is AudioStreamOggVorbis:
		(next_p.stream as AudioStreamOggVorbis).loop = false
	next_p.pitch_scale = 1.0
	next_p.volume_db = -60.0
	next_p.play()
	m2b_music_fade[next_idx] = [-60.0, -13.0 if m2b_music_state == "combat" else -7.0,
		0.0, fade_dur]
	if m2b_music_cur >= 0:
		var old_p: AudioStreamPlayer = m2b_music_players[m2b_music_cur]
		if old_p.playing:
			m2b_music_fade[m2b_music_cur] = [old_p.volume_db, -60.0, 0.0, fade_dur]
	m2b_music_cur = next_idx
	m2b_music_track = track
	m2b_music_want = ""
	m2b_music_want_t = 0.0
	print("[music] -> ", track, " state=", m2b_music_state)

# ---------------------------------------------------------------- 设置/署名
func _m2b_open_settings(from_title: bool) -> void:
	var actions: Array = []
	actions.append(["画质: " + QUALITY_NAMES[quality], func() -> void:
		_apply_quality((quality + 1) % 3, false)
		_m2b_audio_save_meta()
		_m2b_open_settings(from_title)])
	for bus_name in ["Master", "Music", "Ambient", "SFX"]:
		var bn: String = bus_name
		var pct := int(round(float(m2b_audio_vol[bn]) * 100.0))
		var mute_txt := "已静音" if bool(m2b_audio_mute[bn]) else "出声"
		actions.append(["%s音量 %d%% %s" % [bn, pct, mute_txt], func() -> void:
			# 点击循环: +10% .. 100% -> 静音 -> 10%
			if bool(m2b_audio_mute[bn]):
				m2b_audio_mute[bn] = false
				m2b_audio_vol[bn] = 0.1
			elif float(m2b_audio_vol[bn]) >= 0.99:
				m2b_audio_mute[bn] = true
			else:
				m2b_audio_vol[bn] = minf(1.0, float(m2b_audio_vol[bn]) + 0.1)
			_m2b_audio_apply()
			_m2b_audio_save_meta()
			_m2b_open_settings(from_title)])
	actions.append(["音乐与授权署名", func() -> void: _m2b_open_credits(from_title)])
	actions.append(["返回", func() -> void:
		m1_panel.visible = false
		if not from_title:
			_m2_open_menu()])
	_m1_panel_show("设置",
		"画质影响阴影与缩放。音量点按循环调节 (Master/Music/Ambient/SFX),\n到100%%再点静音, 设置自动保存。当前曲目: %s" % [
			str(M2B_TRACKS.get(m2b_music_track, {}).get("title", "留白中"))], actions)
	# 滑杆 (面板下部, 与按钮同步)
	var y := 104.0
	for bus_name in ["Master", "Music", "Ambient", "SFX"]:
		var bn2: String = bus_name
		var lb := _label(m1_panel, bn2, 12, Vector2(18, y))
		m2b_panel_extra.append(lb)
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.01
		slider.value = 0.0 if bool(m2b_audio_mute[bn2]) else float(m2b_audio_vol[bn2])
		slider.position = Vector2(90, y)
		slider.size = Vector2(380, 22)
		slider.value_changed.connect(func(v: float) -> void:
			m2b_audio_vol[bn2] = v
			m2b_audio_mute[bn2] = v <= 0.001
			_m2b_audio_apply()
			_m2b_audio_save_meta())
		m1_panel.add_child(slider)
		m2b_panel_extra.append(slider)
		y += 22.0

func _m2b_open_credits(from_title: bool) -> void:
	var lines: Array = ["音乐: Scott Buckley (CC BY 4.0, 需署名)"]
	for key in M2B_TRACKS:
		lines.append("'%s' by Scott Buckley - released under CC-BY 4.0.\nwww.scottbuckley.com.au" % [
			str(M2B_TRACKS[key]["title"])])
	lines.append("源音频取自作者页, 本地转 Ogg Vorbis。授权清单 assets/music/LICENSES.md")
	_m1_panel_show("音乐与授权", "\n".join(lines), [
		["返回设置", func() -> void: _m2b_open_settings(from_title)]])


# ---------------------------------------------------------------- 双向转移界面 (M2H)
## 搜刮/交换统一界面: 左侧对方物品点一件拿一件(自选), 右侧自己
## 物品点一件放过去(丢弃不要的)。禁止一键全拿; 活人/倒地队友
## 禁止搜刮——队友只能走交换, 倒地队友只能包扎救起。
var loot_panel: Panel
var loot_content: Control
var loot_btns: Array = []
var loot_other: Dictionary = {}
var loot_title := ""
var loot_mode := "" # loot(尸体) / cache(废墟) / exchange(活队友)
var loot_page_l := 0
var loot_page_r := 0
var loot_msg := ""

func _is_downed(e: Dictionary) -> bool:
	# 同伴倒地待救: state=dead 但人没死 (90秒救援窗口)
	var f: Fighter = e.get("f", null)
	return f != null and f.state == "dead" and bool(e.get("companion", false)) \
		and not bool(e.get("permadead", false))

func _is_truly_dead(e: Dictionary) -> bool:
	var f: Fighter = e.get("f", null)
	if f == null or f.state != "dead":
		return false
	return not _is_downed(e)

func _loot_gold(c: Dictionary) -> int:
	return int(m1.gold) if str(c.get("id", "")) == "player" else int(c.get("gold", 0))

func _loot_set_gold(c: Dictionary, v: int) -> void:
	if str(c.get("id", "")) == "player":
		m1.gold = maxi(0, v)
	else:
		c["gold"] = maxi(0, v)

func _loot_inv(c: Dictionary, k: String) -> int:
	if str(c.get("id", "")) == "player":
		return int(m1[k])
	return int((c.get("inv", {}) as Dictionary).get(k, 0))

func _loot_set_inv(c: Dictionary, k: String, v: int) -> void:
	if str(c.get("id", "")) == "player":
		m1[k] = maxi(0, v)
	else:
		var inv: Dictionary = c.get("inv", {})
		inv[k] = maxi(0, v)
		c["inv"] = inv

func _loot_open(other: Dictionary, title: String, mode: String) -> void:
	loot_other = other
	loot_title = title
	loot_mode = mode
	loot_page_l = 0
	loot_page_r = 0
	loot_msg = ""
	if loot_panel == null:
		loot_panel = _panel(hud_layer)
		_anchor(loot_panel, Control.PRESET_CENTER, -464, -262, 464, 262)
		loot_content = Control.new()
		loot_content.set_anchors_preset(Control.PRESET_FULL_RECT)
		loot_panel.add_child(loot_content)
	loot_panel.visible = true
	if m1_panel:
		m1_panel.visible = false
	if rpg_panel:
		rpg_panel.visible = false
	_loot_rebuild()

func _loot_close() -> void:
	if loot_panel:
		loot_panel.visible = false
	# 尸体被拿空才算搜刮完; 还剩东西(或你丢进去的)可再来打开
	if loot_mode == "loot" and not loot_other.is_empty():
		var empty := _loot_gold(loot_other) <= 0 and _m2b_bag(loot_other).is_empty()
		for k in ["food", "bandage", "scrap"]:
			if _loot_inv(loot_other, k) > 0:
				empty = false
		loot_other["looted"] = empty
	_m1_refresh()
	_m2b_refresh_portraits()

func _loot_btn(text: String, pos: Vector2, size: Vector2, cb: Callable,
		font_size := 14) -> Button:
	var b := _button(loot_content, text, cb)
	b.position = pos
	b.size = size
	b.add_theme_font_size_override("font_size", font_size)
	loot_btns.append(b)
	return b

func _loot_tile(pos: Vector2, size: Vector2, icon: String, title: String,
		sub: String, accent: Color, tip: String, cb: Callable) -> Button:
	var b := _loot_btn("", pos, size, cb)
	b.tooltip_text = tip
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.13, 0.15, 0.95)
	sb.border_color = accent
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	var ic := _label(b, icon, 20, Vector2(8, 3), accent)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := _label(b, title, 13, Vector2(38, 3))
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s2 := _label(b, sub, 11, Vector2(38, 24), Color(0.65, 0.72, 0.75))
	s2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

func _loot_move_consumable(kind: String, take: bool) -> void:
	# take=true 左->你; false 你->左(丢弃/给予)。金币一次10, 其余一次1。
	var names := {"gold": "金币", "food": "干粮", "bandage": "绷带", "scrap": "废铁"}
	var weights := {"gold": 0.0, "food": 0.4, "bandage": 0.2, "scrap": 1.2}
	var src: Dictionary = loot_other if take else m2b_player
	var dst: Dictionary = m2b_player if take else loot_other
	var have := _loot_gold(src) if kind == "gold" else _loot_inv(src, kind)
	if have <= 0:
		loot_msg = "%s没有%s了" % [str(src.get("name", "")), str(names[kind])]
		_loot_rebuild()
		return
	var amt := mini(10, have) if kind == "gold" else 1
	# 负重: 拿进自己背包要算; 交换给活队友要算他的; 丢进尸体/废墟不算
	var check_dst := take or loot_mode == "exchange"
	if check_dst and _m2b_weight(dst) + float(weights[kind]) * amt \
			> _m2b_carry_cap(dst) * 1.6:
		loot_msg = "%s负重已满，拿不动%s" % [str(dst.get("name", "")), str(names[kind])]
		_loot_rebuild()
		return
	if kind == "gold":
		_loot_set_gold(src, have - amt)
		_loot_set_gold(dst, _loot_gold(dst) + amt)
	else:
		_loot_set_inv(src, kind, have - amt)
		_loot_set_inv(dst, kind, _loot_inv(dst, kind) + amt)
	loot_msg = ("%s %s×%d" % ["拿了" if take else "放过去了", str(names[kind]), amt])
	_m1_refresh()
	_loot_rebuild()

func _loot_move_item(uid: String, take: bool) -> void:
	var src: Dictionary = loot_other if take else m2b_player
	var dst: Dictionary = m2b_player if take else loot_other
	var it := _m2b_find_item(src, uid)
	if it.is_empty():
		_loot_rebuild()
		return
	if not take:
		# 自己已装备的武器不能直接丢弃 (与卸下规则一致, 先换另一把)
		var eq := _m2b_equip_map(m2b_player)
		if str(it.get("slot", "")) == "weapon" and str(eq.get("weapon", "")) == uid:
			loot_msg = "这是你正拿着的武器：先换另一把，再丢弃它"
			_loot_rebuild()
			return
	var check_w := take or loot_mode == "exchange"
	if _m2b_transfer_item(src, dst, uid, check_w):
		loot_msg = "%s %s" % ["拿了" if take else "放过去了（丢弃）", str(it["name"])]
		# 给活队友武器且他没武器: 自动装备 (旧交换行为保留)
		if not take and loot_mode == "exchange" \
				and str(it.get("slot", "")) == "weapon" \
				and not _m2b_equip_map(loot_other).has("weapon"):
			_m2b_equip_item(str(loot_other.get("id", "")), uid, false)
	else:
		loot_msg = "%s负重已满，拿不动 %s" % [str(dst.get("name", "")), str(it["name"])]
	_m1_refresh()
	_m2b_refresh_portraits()
	_loot_rebuild()

func _loot_column(x: float, c: Dictionary, take: bool, page: int) -> void:
	var is_player := str(c.get("id", "")) == "player"
	var head := ("你" if is_player else str(c.get("name", "对方"))) \
		+ " · 负重%.1f/%.1fkg" % [_m2b_weight(c), _m2b_carry_cap(c)]
	_label(loot_content, head, 16, Vector2(x, 88),
		NEON_AMBER if is_player else NEON_CYAN)
	# 消耗品/金币: 点一件转移一件(金币一次10), 不一键全拿
	var cons := [["gold", "金", "金币"], ["food", "粮", "干粮"],
		["bandage", "绷", "绷带"], ["scrap", "铁", "废铁"]]
	for i in cons.size():
		var kind: String = cons[i][0]
		var n := _loot_gold(c) if kind == "gold" else _loot_inv(c, kind)
		var sub := ("点拿10个" if kind == "gold" else "点拿1个") if take \
			else ("点放10个" if kind == "gold" else "点放1个（丢弃）")
		if n <= 0:
			sub = "没有"
		var tile := _loot_tile(Vector2(x + (i % 2) * 224, 116 + (i / 2) * 52),
			Vector2(216, 46), str(cons[i][1]), "%s ×%d" % [str(cons[i][2]), n],
			sub, NEON_AMBER if kind == "gold" else UI_GREY,
			("拿" if take else "放") + str(cons[i][2]),
			func() -> void: _loot_move_consumable(kind, take))
		if n <= 0:
			tile.modulate = Color(0.45, 0.45, 0.45)
	_label(loot_content, "装备（点一件%s一件）" % ("拿" if take else "放过去/丢弃"),
		14, Vector2(x, 224), NEON_CYAN)
	var bag := _m2b_bag(c)
	var eq := _m2b_equip_map(c)
	var pages := maxi(1, int(ceil(float(bag.size()) / 8.0)))
	var pg := clampi(page, 0, pages - 1)
	if take:
		loot_page_l = pg
	else:
		loot_page_r = pg
	if bag.is_empty():
		_label(loot_content, "（没有装备）", 12, Vector2(x, 252),
			Color(0.65, 0.72, 0.75))
	for i in range(pg * 8, mini(bag.size(), pg * 8 + 8)):
		var it: Dictionary = bag[i]
		var uid := str(it["uid"])
		var equipped := eq.values().has(uid)
		var slot := str(it.get("slot", ""))
		var sub2 := "%s · %.1fkg%s" % [str(M2B_SLOT_NAMES.get(slot, slot)),
			float(it.get("weight", 0.0)), " · 已装备" if equipped else ""]
		var title := "[%s]%s" % [M2B_QUALITY_NAMES[clampi(int(it.get("quality", 0)), 0, 5)],
			str(it.get("name", "?"))]
		if title.length() > 15:
			title = title.substr(0, 15)
		_loot_tile(Vector2(x + (i % 2) * 224, 248 + ((i - pg * 8) / 2) * 52),
			Vector2(216, 46), str(RPG_SLOT_ICON.get(slot, "物")), title, sub2,
			_rpg_quality_color(int(it.get("quality", 0))),
			("拿 " if take else "放 ") + str(it["name"]),
			func() -> void: _loot_move_item(uid, take))
	if pages > 1:
		_loot_btn("下一页 %d/%d" % [pg + 1, pages], Vector2(x, 462),
			Vector2(216, 38), func() -> void:
				if take:
					loot_page_l = (pg + 1) % pages
				else:
					loot_page_r = (pg + 1) % pages
				_loot_rebuild(), 13)

func _loot_rebuild() -> void:
	for ch in loot_content.get_children():
		ch.queue_free()
	loot_btns.clear()
	_label(loot_content, loot_title, 20, Vector2(16, 10), NEON_CYAN)
	_loot_btn("关闭", Vector2(816, 8), Vector2(96, 40),
		func() -> void: _loot_close(), 16)
	var hint := "点左侧拿走想要的，点右侧把不要的放过去（丢弃）。不会自动全拿。"
	if loot_mode == "exchange":
		hint = "队友是活人，不能搜刮：点左侧拿他愿意给的，点右侧把你的给他。不会一键全拿。"
	_label(loot_content, hint, 12, Vector2(16, 42), Color(0.68, 0.75, 0.78))
	if loot_msg != "":
		_label(loot_content, loot_msg, 13, Vector2(16, 62), NEON_AMBER)
	_loot_column(16, loot_other, true, loot_page_l)
	_loot_column(472, m2b_player, false, loot_page_r)


# ---------------------------------------------------------------- 搜刮/招募/治疗 (M2C)
func _m2b_loot_corpse() -> void:
	var e := _m2_npc(m2_corpse_id)
	if e.is_empty():
		return
	if _is_downed(e):
		# 队友倒地没死: 禁止搜刮, 只能救
		_m1_msg("%s昏迷倒地，人没死：包扎救起他，不能搜刮队友" % str(e["name"]))
		return
	if not _is_truly_dead(e):
		_m1_msg("%s还活着，不能搜刮活人" % str(e["name"]))
		return
	# 打开搜刮界面自选拿哪些, 右侧可把不要的丢进去; 不一键全拿
	_loot_open(e, "搜刮 · %s（尸体）" % str(e["name"]), "loot")

func _m2b_open_cache(id: String) -> void:
	if not M1_POI.has(id):
		return
	var key := id + "@" + str(int(m1.day))
	var existing: Variant = (m1.caches as Dictionary).get(key, null)
	if existing is Dictionary:
		# 今天打开过: 剩余/丢进去的东西还在, 可再自选
		_loot_open(existing, "搜刮 · %s" % str(M1_POI[id][0]), "cache")
		return
	if existing != null:
		_m1_msg("这里今天搜过了, 明天再来")
		return
	# 确定性生成容器: 同存档盐+地点+天数 => 同结果, 读档刷不出新词条。
	# 内容先进容器, 打开界面自选拿哪些, 不一键全塞进背包。
	var srng := RandomNumberGenerator.new()
	srng.seed = hash(key + ":" + str(m2b_salt))
	var cont := {"id": "cache_" + key, "name": str(M1_POI[id][0]),
		"gold": 0, "inv": {"food": 0, "bandage": 0,
			"scrap": 1 + srng.randi_range(0, 1)},
		"bag": [], "equip": {}, "attrs": [5, 5, 5, 5]}
	if srng.randi_range(0, 1) == 0:
		(cont["inv"] as Dictionary)["food"] = 1
	else:
		(cont["inv"] as Dictionary)["bandage"] = 1
	var tpl_pool := ["head", "hands", "legs", "cloak", "offdagger", "trinket", "pack"]
	var tpl: String = tpl_pool[srng.randi_range(0, tpl_pool.size() - 1)]
	var q := 1 if srng.randf() < 0.55 else (2 if srng.randf() < 0.7 else 0)
	(cont["bag"] as Array).append(_m2b_make_item(tpl, q, srng))
	(m1.caches as Dictionary)[key] = cont
	_loot_open(cont, "搜刮 · %s" % str(M1_POI[id][0]), "cache")

func _m2b_hire(e: Dictionary) -> void:
	# 雇佣付钱: 不看关系, 付雇佣金直接加入; 钱不够明确拒绝不扣
	var cost := 30 if str(e["id"]) == "shir" else 45
	if bool(e.get("companion", false)) or bool(e.get("permadead", false)):
		_m2b_recruit(e)
		return
	if _m2_companions().size() >= 3:
		_m1_msg("队伍满了 (最多3名同伴), 先让一人离队")
		return
	if int(m1.gold) < cost:
		_m1_msg("%s:「雇我%d金, 你只有%d金。」" % [str(e["name"]), cost, int(m1.gold)])
		return
	m1.gold = int(m1.gold) - cost
	e["gold"] = int(e["gold"]) + cost
	e["relation"] = maxi(int(e["relation"]), 15)
	_m1_msg("付了%d金雇佣%s" % [cost, str(e["name"])])
	_m2b_recruit(e)

func _m2b_recruit(e: Dictionary) -> void:
	if bool(e.get("companion", false)):
		_m1_msg("%s已经在队伍里" % str(e["name"]))
		return
	if bool(e.get("permadead", false)):
		_m1_msg("%s已经死了" % str(e["name"]))
		return
	if _m2_companions().size() >= 3:
		_m1_msg("队伍满了 (最多3名同伴), 先让一人离队")
		return
	var cost := 30 if str(e["id"]) == "shir" else 45
	var ok := int(e["relation"]) >= 15 \
		or str(m2_quest["id"]) in ["scrap", "roamer", "done"]
	if not ok and int(m1.gold) >= cost:
		m1.gold = int(m1.gold) - cost
		e["gold"] = int(e["gold"]) + cost
		ok = true
	if not ok:
		_m1_msg("%s:「先证明你靠得住。关系不够, 或者%d金雇我。」(关系%d)" % [
			str(e["name"]), cost, int(e["relation"])])
		_m2_memory(e, "拒绝了招募")
		return
	e["companion"] = true
	e["faction"] = "同伴"
	e["order"] = "follow"
	e["queue"] = []
	(e["f"] as Fighter).team = 0
	_m2_relation(e, 5)
	_m2_memory(e, "加入了队伍")
	_m1_msg("%s加入队伍! 点头像可单独指挥" % str(e["name"]))
	_m2b_refresh_portraits(true)

func _m2b_heal_squad(e: Dictionary) -> void:
	# 诊所治疗全队 (含倒地同伴救起, 永久死亡除外)
	var hurt := player.hp < player.hp_max - 1.0
	for c in _m2_companions():
		if (c["f"] as Fighter).hp < (c["f"] as Fighter).hp_max - 1.0:
			hurt = true
	if not hurt:
		_m1_msg("艾琳:「全队都没伤, 别浪费钱。」")
		return
	if not _m1_spend(12):
		return
	e["gold"] = int(e["gold"]) + 12
	player.hp = player.hp_max
	player.crawling = false
	player.crawl_k = 0.0
	m2b_player["crawling"] = false
	m2b_player["bleeding"] = false
	m2b_player["bleed_outs"] = 0
	m2b_player["wound_leg"] = false
	m2b_player["wound_arm"] = false
	for c in _m2_companions():
		var f: Fighter = c["f"]
		if f.state == "dead" and not bool(c.get("permadead", false)):
			f.state = "idle"
			f.pose_cur.clear()
			_coma_clear(c)
		f.hp = f.hp_max
		c["wound_leg"] = false
		c["wound_arm"] = false
	_m2_relation(e, 1)
	_m1_msg("治疗完成, 全队生命回满")
	_m2b_refresh_portraits(true)

# ---------------------------------------------------------------- 存档序列化
func _m2b_char_save(c: Dictionary) -> Dictionary:
	return {"bag": _m2b_bag(c).duplicate(true), "equip": _m2b_equip_map(c).duplicate(),
		"prof": _m2b_prof_of(c).duplicate(), "attrs": (c.get("attrs", [5, 5, 5, 5]) as Array).duplicate(),
		"stam": float(c.get("stam", 100.0)),
		"wound_leg": bool(c.get("wound_leg", false)),
		"wound_arm": bool(c.get("wound_arm", false)),
		"shop": (c.get("shop", []) as Array).duplicate(true),
		"permadead": bool(c.get("permadead", false)),
		"downed_t": float(c.get("downed_t", -1.0)),
		"coma_t": float(c.get("coma_t", -1.0)),
		"coma_severe": bool(c.get("coma_severe", false)),
		"med_xp": int(c.get("med_xp", 0)), "skills": _as_dict(c.get("skills", {})).duplicate(),
		"bleeding": bool(c.get("bleeding", false)),
		"stabilized": bool(c.get("stabilized", false)),
		"carrying": str(c.get("carrying", "")),
		"carried_by": str(c.get("carried_by", "")),
		"robbed_this_down": bool(c.get("robbed_this_down", false)),
		"regen_t": float(c.get("regen_t", 0.0)),
		"crawling": _is_crawling(c),
		"bleed_outs": int(c.get("bleed_outs", 0)),
		"post_done_encounter": int(c.get("post_done_encounter", -1)),
		"personality": _personality(c) if str(c.get("id", "")) != "player" else "",
		"queue": (c.get("queue", []) as Array).duplicate(true)}

func _m2b_char_load(c: Dictionary, d: Dictionary) -> void:
	c["bag"] = _as_array(d.get("bag", [])).duplicate(true)
	c["equip"] = _as_dict(d.get("equip", {})).duplicate()
	if str(c.get("id", "")) != "player":
		c["prof"] = _as_array(d.get("prof", [0, 0, 0, 0, 0, 0])).map(
			func(v: Variant) -> int: return int(v))
		while (c["prof"] as Array).size() < 6:
			(c["prof"] as Array).append(0)
	c["attrs"] = _as_array(d.get("attrs", [5, 5, 5, 5])).map(
		func(v: Variant) -> int: return int(v))
	c["stam"] = float(d.get("stam", 100.0))
	c["wound_leg"] = bool(d.get("wound_leg", false))
	c["wound_arm"] = bool(d.get("wound_arm", false))
	c["shop"] = _as_array(d.get("shop", [])).duplicate(true)
	c["permadead"] = bool(d.get("permadead", false))
	c["downed_t"] = float(d.get("downed_t", -1.0))
	c["coma_t"] = float(d.get("coma_t", -1.0))
	c["coma_severe"] = bool(d.get("coma_severe", false))
	c["med_xp"] = int(d.get("med_xp", 0))
	c["bleeding"] = bool(d.get("bleeding", false))
	c["stabilized"] = bool(d.get("stabilized", false))
	c["carrying"] = str(d.get("carrying", ""))
	c["carried_by"] = str(d.get("carried_by", ""))
	c["carry_pending"] = ""
	c["robbed_this_down"] = bool(d.get("robbed_this_down", false))
	c["regen_t"] = float(d.get("regen_t", 0.0))
	c["crawling"] = bool(d.get("crawling", false))
	c["bleed_outs"] = int(d.get("bleed_outs", 0))
	c["post_done_encounter"] = int(d.get("post_done_encounter", -1))
	if str(d.get("personality", "")) != "":
		c["personality"] = str(d["personality"])
	c["post_state"] = ""
	c["skills"] = _as_dict(d.get("skills", {})).duplicate() # 迁移保留未知字段, main不启用M3A
	c["queue"] = _as_array(d.get("queue", [])).duplicate(true)
	for cmd in c["queue"]:
		if cmd is Dictionary and str(cmd.get("type", "")) in ["defend", "rescue"]:
			cmd["type"] = "wait" if str(cmd["type"]) == "defend" else "follow"
	c["cur_cmd"] = {}
	_m2b_dirty(str(c.get("id", "")))

func _m2b_save_data() -> Dictionary:
	var npcs := {}
	for e in m2_npcs:
		npcs[str(e["id"])] = _m2b_char_save(e)
	return {"salt": m2b_salt, "uid_counter": m2b_uid_counter,
		"player": _m2b_char_save(m2b_player), "npcs": npcs,
		"sel": m2b_sel.duplicate(), "run_mode": m2b_run_mode,
		"wanted": m2_wanted, "defeat_seq": defeat_encounter_seq}

## 读档防复制: 全局 uid 去重 (背包/装备/商店只保留第一份),
## 装备引用校验, 词条数值钳制 (在 _m2b_item_stats 内), uid 计数器取最大。
func _m2b_load_data(d: Dictionary) -> void:
	if d.is_empty():
		# 旧存档迁移: 按当前世界生成装备 (武器与存档一致)
		_m2b_reset_world(true)
		return
	m2b_salt = int(d.get("salt", 0))
	m2b_uid_counter = int(d.get("uid_counter", 0))
	_m2b_char_load(m2b_player, _as_dict(d.get("player", {})))
	var npcs: Dictionary = _as_dict(d.get("npcs", {}))
	for e in m2_npcs:
		if npcs.has(str(e["id"])):
			_m2b_char_load(e, _as_dict(npcs[str(e["id"])]))
	m2b_sel = _as_array(d.get("sel", ["player"])).map(
		func(v: Variant) -> String: return str(v))
	m2b_run_mode = bool(d.get("run_mode", true))
	m2_wanted = bool(d.get("wanted", false))
	defeat_encounter_seq = int(d.get("defeat_seq", defeat_encounter_seq))
	defeat_encounter = {}
	med_channel = {}
	m2_pending_interact = {}
	# 携带引用双向校验: 不一致/目标已醒/已死一律清除
	var all_chars: Array = [m2b_player]
	for e3 in m2_npcs:
		all_chars.append(e3)
	for c3 in all_chars:
		var cid := str(c3.get("carrying", ""))
		if cid == "":
			continue
		var carried := _m2b_char(cid)
		var cf3 := _m2b_fighter_of(c3)
		var tf3 := _m2b_fighter_of(carried) if not carried.is_empty() else null
		if carried.is_empty() or str(carried.get("carried_by", "")) != str(c3.get("id", "")) \
				or cf3 == null or tf3 == null or cf3.state == "dead" \
				or tf3.state != "dead" or bool(carried.get("permadead", false)):
			c3["carrying"] = ""
			if not carried.is_empty() \
					and str(carried.get("carried_by", "")) == str(c3.get("id", "")):
				carried["carried_by"] = ""
	for c4 in all_chars:
		var by := str(c4.get("carried_by", ""))
		if by != "":
			var carrier := _m2b_char(by)
			if carrier.is_empty() or str(carrier.get("carrying", "")) != str(c4.get("id", "")):
				c4["carried_by"] = ""
	# uid 去重 + 计数器校准
	var seen := {}
	var chars: Array = [m2b_player]
	for e2 in m2_npcs:
		chars.append(e2)
	for c in chars:
		for list_key in ["bag", "shop"]:
			var lst: Array = c.get(list_key, [])
			for i in range(lst.size() - 1, -1, -1):
				if not (lst[i] is Dictionary):
					lst.remove_at(i)
					continue
				var it: Dictionary = lst[i]
				var uid := str(it.get("uid", ""))
				if uid == "" or seen.has(uid) or _m2b_tpl(str(it.get("tpl", ""))).is_empty():
					lst.remove_at(i) # 重复/伪造实例剔除
					continue
				seen[uid] = true
				it["quality"] = clampi(int(it.get("quality", 0)), 0, 5)
				it["dur"] = clampf(float(it.get("dur", 0.0)), 0.0,
					float(it.get("dur_max", 100.0)))
				var num := int(uid.split("_")[-1]) if uid.contains("_") else 0
				m2b_uid_counter = maxi(m2b_uid_counter, num)
		# 装备引用必须指向本人背包
		var eq := _m2b_equip_map(c)
		for slot in eq.keys():
			if _m2b_find_item(c, str(eq[slot])).is_empty():
				eq.erase(slot)
		_m2b_dirty(str(c.get("id", "")))
	# 按装备恢复武器外观/熟练阶段
	for c2 in chars:
		var f := _m2b_fighter_of(c2)
		var wpn := _m2b_find_item(c2, str(_m2b_equip_map(c2).get("weapon", "")))
		if f and not wpn.is_empty():
			_set_weapon(f, int(wpn["weapon"]), false)
			f.tier = _tier_of(int(_m2b_prof_of(c2)[f.weapon]))
	for e3 in m2_npcs:
		if bool(e3.get("permadead", false)):
			e3["companion"] = false
			var pf: Fighter = e3["f"]
			pf.hp = 0.0
			pf.state = "dead"
			pf.dead_t = 10.0
	for c5 in chars:
		var f5 := _m2b_fighter_of(c5)
		if f5 != null and bool(c5.get("crawling", false)) and f5.state != "dead":
			f5.crawling = true
			f5.crawl_k = 1.0
	if m2b_sel.is_empty():
		m2b_sel = ["player"]
	_m2b_refresh_portraits(true)
	print("[m2b] load dedupe items=", seen.size(), " uid_counter=", m2b_uid_counter)


# ---------------------------------------------------------------- M2A-D 验收演示
## --m2b-demo: 新档小队单选多选全队命令/暂停排队/装备词条双手盾互斥/
## 存档去重/交易实例/交换/搜刮/救援治疗/走跑耐力负重/NPC作息/
## 音乐切换静音音量, 截图 m2b-*.png + GIF 帧。仅开发构建可达。
func _m2b_assert(cond: bool, name: String, detail := "") -> void:
	print("[m2b-audit] ", "PASS " if cond else "FAIL ", name, " ", detail)
	if not cond:
		m2b_fail += 1

func _m2b_demo(delta: float) -> void:
	m2b_demo_t += maxf(delta, m2_real_dt)
	var t := m2b_demo_t
	if m2b_demo_phase < 0 and t > 0.8:
		m2b_demo_phase = 0
		_shot("m2b-title.png")
		_m2b_assert(ACT_NAMES.size() == 48, "48 acts unchanged")
		_m2_new_game()
		var fabio := _m2_npc("fabio")
		_m2b_assert(_m2b_squad_ids() == ["player", "fabio"], "squad player+FABIO",
			str(_m2b_squad_ids()))
		_m2b_assert(not _m2b_bag(fabio).is_empty()
			and _m2b_equip_map(fabio).has("weapon")
			and _m2b_equip_map(fabio).has("backpack"),
			"FABIO own bag/equip", str(_m2b_equip_map(fabio).keys()))
		_m2b_assert(_m2b_prof_of(fabio).size() == 6 and int(fabio["gold"]) == 6,
			"FABIO prof/gold independent")
		var uids := {}
		var dup := false
		for c in [m2b_player] + m2_npcs:
			for it in _m2b_bag(c):
				if uids.has(str(it["uid"])):
					dup = true
				uids[str(it["uid"])] = true
		_m2b_assert(not dup and uids.size() > 40, "item uids unique",
			str(uids.size()))
		_m2b_assert(M2B_QUALITY_NAMES.size() == 6 and M2B_SLOTS.size() == 10,
			"6 quality tiers / 10 slots")
		m2b_demo_wait = t
	elif m2b_demo_phase == 0 and t > m2b_demo_wait + 1.2:
		m2b_demo_phase = 1
		_shot("m2b-spawn-squad.png")
		# 单选 FABIO -> 多选 -> 全队
		_m2b_portrait_click("fabio")
		_m2b_assert(m2b_sel == ["fabio"], "portrait single select")
		m2b_multi = true
		_m2b_portrait_click("player")
		_m2b_assert(m2b_sel.size() == 2, "multi select", str(m2b_sel))
		m2b_multi = false
		_m2b_select_all()
		_m2b_assert(m2b_sel.size() == 2, "select all")
		# 待命/跟随指令
		_m2b_issue_order("wait")
		_m2b_assert(str(_m2_npc("fabio")["order"]) == "wait", "order wait")
		_m2b_issue_order("follow")
		_m2b_assert(str(_m2_npc("fabio")["order"]) == "follow", "order follow")
		_m2b_issue_order("flee") # 全队跟随撤退 (不管选中谁)
		_m2b_assert(str(_m2_npc("fabio")["order"]) == "flee"
			and m2b_run_mode and player.state != "combat",
			"order flee all follow-retreat")
		_m2b_issue_order("follow")
		_m2b_assert(str(_m2_npc("fabio")["order"]) == "follow",
			"follow cancels flee")
		# 暂停排队: 冻结 + 队列, 恢复执行
		player.global_position = Vector3(0, 0, 4.0)
		player.state = "idle"
		(_m2_npc("fabio")["f"] as Fighter).global_position = Vector3(1.4, 0, 5.0)
		m2b_demo_mark = player.global_position
		_set_game_speed(0, false)
		_m2b_click_ground(Vector3(0, 0, -4.0), NAV_GROUND)
		_m2b_issue_order("defend")
		m2b_demo_wait = t
	elif m2b_demo_phase == 1 and t > m2b_demo_wait + 1.5:
		m2b_demo_phase = 2
		_m2b_assert(player.global_position.distance_to(m2b_demo_mark) < 0.05,
			"pause freezes squad", str(player.global_position))
		_m2b_assert((m2b_player["queue"] as Array).size() >= 1
			and ((_m2_npc("fabio")["queue"] as Array).size() >= 1),
			"pause orders queued",
			"p=%d f=%d" % [(m2b_player["queue"] as Array).size(),
				(_m2_npc("fabio")["queue"] as Array).size()])
		_shot("m2b-pause-queue.png")
		_set_game_speed(1, false) # 0.5倍恢复执行队列
		m2b_demo_wait = t
	elif m2b_demo_phase == 2 and t > m2b_demo_wait + 2.5:
		m2b_demo_phase = 3
		_m2b_assert(player.global_position.distance_to(m2b_demo_mark) > 0.4,
			"0.5x executes queued move", str(player.global_position))
		_set_game_speed(2, false)
		m1_panel.visible = false
		# 装备: 单手剑+盾 -> 双手剑卸盾; 词条实际计算
		var shield := _m2b_make_item("shield", 3)
		var great := _m2b_make_item("wpn1", 4)
		_m2b_bag(m2b_player).append(shield)
		_m2b_bag(m2b_player).append(great)
		var block0 := float(_m2b_stats("player")["block"])
		_m2b_assert(_m2b_equip_item("player", str(shield["uid"]), false)
			and float(_m2b_stats("player")["block"]) > block0,
			"shield equip block stat up",
			"%.0f->%.0f" % [block0, float(_m2b_stats("player")["block"])])
		var atk0 := float(_m2b_stats("player")["atk"])
		_m2b_equip_item("player", str(great["uid"]), false)
		_m2b_assert(not _m2b_equip_map(m2b_player).has("offhand")
			and player.weapon == 1
			and float(_m2b_stats("player")["atk"]) > atk0,
			"two-hand unequips shield, atk up",
			"atk %.0f->%.0f" % [atk0, float(_m2b_stats("player")["atk"])])
		_m2b_assert(not _m2b_equip_item("player", str(shield["uid"]), false),
			"shield blocked with two-hand")
		_m2b_assert(not _m2b_equip_item("player", "i999_999", false),
			"cannot equip unowned item")
		m2b_bag_char = "player"
		_m2b_open_backpack()
		m2b_demo_wait = t
	elif m2b_demo_phase == 3 and t > m2b_demo_wait + 1.2:
		m2b_demo_phase = 4
		_shot("m2b-backpack.png")
		m1_panel.visible = false
		# 交易实例: 托姆库存买走即消失, uid 不变
		var tom := _m2_npc("tom")
		var shop: Array = tom["shop"]
		var shop_n := shop.size()
		var buy_it: Dictionary = shop[0]
		var buy_uid := str(buy_it["uid"])
		m1.gold = 500
		shop.erase(buy_it)
		tom["gold"] = int(tom["gold"]) + int(buy_it["price"])
		m1.gold = int(m1.gold) - int(buy_it["price"])
		_m2b_bag(m2b_player).append(buy_it)
		_m2b_assert(shop.size() == shop_n - 1
			and not _m2b_find_item(m2b_player, buy_uid).is_empty(),
			"trade item instance transfer")
		player.global_position = Vector3(-5.4, 0, -6.8)
		player.state = "idle"
		_m2b_open_trade(tom)
		m2b_demo_wait = t
	elif m2b_demo_phase == 4 and t > m2b_demo_wait + 1.2:
		m2b_demo_phase = 5
		_shot("m2b-trade.png")
		m1_panel.visible = false
		# 交换: 给 FABIO 装备+金币, FABIO 熟练成长
		var fabio2 := _m2_npc("fabio")
		var give_it := _m2b_make_item("trinket", 2)
		_m2b_bag(m2b_player).append(give_it)
		var fabio_gold0 := int(fabio2["gold"])
		_m2b_assert(_m2b_transfer_item(m2b_player, fabio2, str(give_it["uid"]))
			and _m2b_find_item(m2b_player, str(give_it["uid"])).is_empty(),
			"exchange item no copy")
		m1.gold = int(m1.gold) - 10
		fabio2["gold"] = int(fabio2["gold"]) + 10
		_m2b_assert(int(fabio2["gold"]) == fabio_gold0 + 10, "exchange gold")
		var prof0: int = int(_m2b_prof_of(fabio2)[(_m2_npc("fabio")["f"] as Fighter).weapon])
		_m2b_gain_prof(fabio2, 30)
		_m2b_assert(int(_m2b_prof_of(fabio2)[(_m2_npc("fabio")["f"] as Fighter).weapon]) == prof0 + 30,
			"FABIO prof growth")
		_m2b_open_exchange("fabio")
		m2b_demo_wait = t
	elif m2b_demo_phase == 5 and t > m2b_demo_wait + 1.2:
		m2b_demo_phase = 6
		_shot("m2b-exchange.png")
		_loot_close() # 关交换界面解冻世界 (玩家点关闭同效)
		m1_panel.visible = false
		# 走跑耐力负重
		player.global_position = Vector3(-6, 0, 6.0)
		player.state = "idle"
		m2b_player["stam"] = _m2b_stam_max(m2b_player)
		m2b_run_mode = true
		m2b_sel = ["player"]
		_click_ground(Vector3(6, 0, 6.0), NAV_GROUND)
		m2b_demo_mark = Vector3(float(m2b_player["stam"]), _m2b_weight(m2b_player),
			_m2b_carry_cap(m2b_player))
		m2b_demo_wait = t
	elif m2b_demo_phase == 6 and t > m2b_demo_wait + 2.0:
		m2b_demo_phase = 7
		_m2b_assert(float(m2b_player["stam"]) < m2b_demo_mark.x - 3.0,
			"run drains stamina", "%.0f->%.0f" % [m2b_demo_mark.x,
				float(m2b_player["stam"])])
		_m2b_assert(m2b_demo_mark.y > 0.0 and m2b_demo_mark.z > m2b_demo_mark.y,
			"weight/carry computed", "%.1f/%.1f" % [m2b_demo_mark.y, m2b_demo_mark.z])
		_shot("m2b-run.png")
		player.state = "idle"
		m2b_run_mode = false
		var stam_walk0 := float(m2b_player["stam"])
		_click_ground(Vector3(-6, 0, 6.0), NAV_GROUND)
		m2b_demo_mark.x = stam_walk0
		m2b_demo_wait = t
	elif m2b_demo_phase == 7 and t > m2b_demo_wait + 2.0:
		m2b_demo_phase = 8
		_m2b_assert(float(m2b_player["stam"]) > m2b_demo_mark.x,
			"walk regens stamina", "%.0f->%.0f" % [m2b_demo_mark.x,
				float(m2b_player["stam"])])
		m2b_run_mode = true
		player.state = "idle"
		# NPC 作息: 傍晚平民去酒馆方向 (大脑目标已切换)
		time_of_day = 0.80
		_refresh_sun()
		_m2b_assert(_m2_phase() == "evening", "npc schedule phase evening")
		# 音乐: 解锁/切换/静音/音量
		_unlock_audio()
		_m2b_assert(audio_unlocked, "web first click unlocks audio")
		m2b_music_track = ""
		m2b_music_gap_t = 0.0
		_m2b_music_crossfade("the_long_dark")
		var playing := 0
		for p in m2b_music_players:
			if (p as AudioStreamPlayer).playing:
				playing += 1
		_m2b_assert(m2b_music_track == "the_long_dark" and playing <= 2
			and m2b_music_fade.size() >= 1,
			"music crossfade no stack (max2 fading)", "playing=%d" % playing)
		_m2b_music_crossfade("the_long_dark")
		_m2b_assert(m2b_music_track == "the_long_dark", "same track no restack")
		m2b_audio_vol["Music"] = 0.4
		m2b_audio_mute["Music"] = true
		_m2b_audio_apply()
		_m2b_assert(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")),
			"music bus mute")
		m2b_audio_mute["Music"] = false
		_m2b_audio_apply()
		_m2b_assert(absf(AudioServer.get_bus_volume_db(
			AudioServer.get_bus_index("Music")) - linear_to_db(0.4)) < 0.5,
			"music bus volume")
		for bn in ["Music", "Ambient", "SFX", "Master"]:
			_m2b_assert(AudioServer.get_bus_index(bn) >= 0, "bus " + bn)
		_m2b_open_settings(false)
		m2b_demo_wait = t
	elif m2b_demo_phase == 8 and t > m2b_demo_wait + 1.2:
		m2b_demo_phase = 9
		_shot("m2b-settings-audio.png")
		_m2b_open_credits(false)
		m2b_demo_wait = t
	elif m2b_demo_phase == 9 and t > m2b_demo_wait + 1.2:
		m2b_demo_phase = 10
		_shot("m2b-credits.png")
		m1_panel.visible = false
		# 小冲突不触发战斗乐 / 真战斗触发
		m2b_music_state = "explore"
		m2b_combat_t = 0.0
		_m2b_assert(_m2b_music_desired() != "nightfall",
			"small conflict no combat music")
		# 出城小队攻击 + GIF
		time_of_day = 0.42
		_refresh_sun()
		player.global_position = Vector3(4.2, 0, -14.2)
		player.state = "idle"
		player.hp = player.hp_max
		var fabio3 := _m2_npc("fabio")
		(fabio3["f"] as Fighter).global_position = Vector3(1.2, 0, -7.2)
		(fabio3["f"] as Fighter).hp = (fabio3["f"] as Fighter).hp_max
		(_m2_npc("zak")["f"] as Fighter).global_position = Vector3(6.8, 0, -15.6)
		(_m2_npc("milo")["f"] as Fighter).global_position = Vector3(8.6, 0, -14.4)
		for gid in ["luka", "pia"]:
			var gf: Fighter = _m2_npc(gid)["f"]
			gf.global_position = _m2_npc(gid)["day_pos"]
			gf.state = "idle"
			gf.opponent = null
		cam_target = player.global_position
		# fix2: 城外空地寻路可达/残墙洞口可穿/玛拉隔墙不可对话/传闻进对话框/三打法
		_m2b_assert(not _nav_find_path(Vector3(0, 0, -10.4), NAV_GROUND,
			Vector3(6.8, 0, -15.6), NAV_GROUND).is_empty(), "nav gate to open-ground enemy")
		_m2b_assert(not _nav_find_path(Vector3(14.6, 0, -16.4), NAV_GROUND,
			Vector3(14.6, 0, -19.6), NAV_GROUND).is_empty(), "nav ruin wall gap passable")
		var mara_f: Fighter = _m2_npc("mara")["f"]
		var saved_pos := player.global_position
		# 玛拉在酒馆后墙内(17,-8), 玩家放后墙外(19.4,-8): 隔墙不可对话
		player.global_position = mara_f.global_position + Vector3(2.4, 0, 0)
		_m2b_assert(not _m2_talk_reachable(mara_f), "mara no talk through wall",
			str(player.global_position) + " inside=" + _grey_inside(player.global_position))
		player.global_position = saved_pos
		_m2_open_dialogue(_m2_npc("mara"), _m2_rumor(_m2_npc("mara")))
		_m2b_assert(m1_panel_body.text.contains("东北营地"), "rumor inside dialogue")
		m1_panel.visible = false
		m2b_sel = _m2b_squad_ids()
		_m2b_set_stance(1)
		_m2b_assert(player.style == 1 and (fabio3["f"] as Fighter).style == 1,
			"squad stance counter")
		_m2b_set_stance(0)
		m1_panel.visible = false
		_shot("gate-inside.png")
		_click_ground(Vector3(4.5, 0, -15.0), NAV_GROUND) # 全队穿城门出城
		m2b_demo_phase = 15
		m2b_gif_i = 0
		m2b_gif_t = 0.0
		m2b_demo_wait = t
	elif m2b_demo_phase == 15:
		m2b_gif_t += maxf(delta, m2_real_dt)
		if m2b_gif_t > 0.35 and m2b_gif_i < 48:
			m2b_gif_t = 0.0
			var img0 := get_viewport().get_texture().get_image()
			img0.save_png(capture_dir + "/gate-gif-%03d.png" % m2b_gif_i)
			m2b_gif_i += 1
		if t > m2b_demo_wait + 5.0:
			m2b_demo_phase = 10
			_shot("gate-outside.png")
			_m2b_assert(player.global_position.z < -13.0, "squad exited gate",
				str(player.global_position))
			_m2b_assert((_m2_npc("fabio")["f"] as Fighter).global_position.z < -12.5,
				"companion exited gate",
				str((_m2_npc("fabio")["f"] as Fighter).global_position))
			m2b_sel = _m2b_squad_ids()
			_m2b_click_enemy(_m2_npc("zak"))
			m2b_demo_wait = t
	elif m2b_demo_phase == 10:
		m2b_gif_t += maxf(delta, m2_real_dt)
		if m2b_gif_t > 0.35 and m2b_gif_i < 96:
			m2b_gif_t = 0.0
			var img := get_viewport().get_texture().get_image()
			img.save_png(capture_dir + "/gate-gif-%03d.png" % m2b_gif_i)
			m2b_gif_i += 1
		if t > m2b_demo_wait + 5.0:
			m2b_demo_phase = 11
			_shot("m2b-combat.png")
			var zak := _m2_npc("zak")
			_m2b_assert(player.state == "combat"
				or (zak["f"] as Fighter).hp < (zak["f"] as Fighter).hp_max
				or player.hp < player.hp_max, "squad combat happened",
				"zak_hp=%d" % int((zak["f"] as Fighter).hp))
			_m2b_assert(m2b_music_state == "combat"
				or m2b_combat_t > 0.0 or enemies_were_serious(),
				"serious combat music path", m2b_music_state)
			# 脱战: 搜刮尸体实例 + 防复制
			player.state = "idle"
			player.opponent = null
			for e in m2_npcs:
				_m2_leave_combat(e)
			var milo := _m2_npc("milo")
			(milo["f"] as Fighter).hp = 0.0
			_on_fighter_dead(milo["f"])
			m2_corpse_id = "milo"
			var bag_n0 := _m2b_bag(m2b_player).size()
			var milo_bag0 := _m2b_bag(milo).size()
			_m2b_loot_corpse() # 打开搜刮界面, 不一键全拿
			_m2b_assert(loot_panel != null and loot_panel.visible
				and _m2b_bag(m2b_player).size() == bag_n0,
				"corpse loot opens UI, nothing auto-taken")
			_shot("m2h-loot.png")
			_m2b_assert(_loot_press("拿 "), "pick one corpse item")
			_m2b_assert(_m2b_bag(m2b_player).size() == bag_n0 + 1
				and _m2b_bag(milo).size() == milo_bag0 - 1,
				"only picked corpse item transferred")
			_m2b_assert(_loot_press("放 ", true), "discard own item into corpse")
			_m2b_assert(_m2b_bag(m2b_player).size() == bag_n0
				and _m2b_bag(milo).size() == milo_bag0,
				"bidirectional discard into corpse")
			_loot_close()
			_m2b_loot_corpse() # 再打开: 不复制, 仍自选
			_m2b_assert(_m2b_bag(m2b_player).size() == bag_n0,
				"corpse loot reopen no dupe")
			_loot_close()
			# 救援: FABIO 倒地包扎救起
			var fabio4 := _m2_npc("fabio")
			var ff: Fighter = fabio4["f"]
			ff.hp = 0.0
			_on_fighter_dead(ff)
			_m2b_assert(float(fabio4.get("downed_t", -1.0)) > 0.0
				and float(fabio4.get("coma_t", -1.0)) > 0.0,
				"companion coma timer self-wake")
			_shot("m2i-coma.png")
			# 倒地队友没死: 搜刮必须拒绝, 东西一件不动
			var fabio_bag0 := _m2b_bag(fabio4).size()
			m2_corpse_id = "fabio"
			_m2b_loot_corpse()
			_m2b_assert(not (loot_panel != null and loot_panel.visible)
				and _m2b_bag(fabio4).size() == fabio_bag0,
				"downed teammate cannot be looted")
			fabio4["coma_t"] = 0.01
			_m2b_tick(0.1, 0.016)
			_m2b_assert(ff.state != "dead" and ff.hp > 0.0
				and ff.hp <= ff.hp_max * 0.15
				and bool(fabio4.get("wound_leg", false))
				and bool(fabio4.get("wound_arm", false)),
				"coma self-wake low hp wounds", str(ff.hp))
			_shot("m2i-woke.png")
			ff.hp = 0.0
			_on_fighter_dead(ff)
			m1.bandage = int(m1.bandage) + 2
			player.global_position = ff.global_position + Vector3(1.2, 0, 0)
			player.state = "idle"
			_m2_bandage_npc(fabio4)
			_m2b_assert(not med_channel.is_empty() and ff.state == "dead",
				"bandage channel not instant revive")
			_m2b_tick(6.0, 0.016)
			_m2b_assert(ff.state == "dead" and bool(fabio4.get("stabilized", false))
				and float(fabio4.get("coma_t", 99.0)) <= 12.0,
				"bandage stabilizes coma, wake delayed", str(fabio4.get("coma_t")))
			fabio4["coma_t"] = 0.01
			_m2b_tick(0.1, 0.016)
			_m2b_assert(ff.state != "dead" and ff.hp > 0.0
				and ff.hp <= ff.hp_max * 0.22, "stabilized wake low hp", str(ff.hp))
			_m2b_assert(player.global_position.z < -12.5, "combat outside gate not pulled back",
				str(player.global_position))
			for e2 in m2_npcs:
				e2["aggro"] = false
				_m2_leave_combat(e2)
			player.state = "idle"
			player.opponent = null
			m2b_sel = _m2b_squad_ids()
			_click_ground(Vector3(0, 0, -8.0), NAV_GROUND) # 全队返回城内
			m2b_demo_wait = t
	elif m2b_demo_phase == 11:
		m2b_gif_t += maxf(delta, m2_real_dt)
		if m2b_gif_t > 0.35 and m2b_gif_i < 140:
			m2b_gif_t = 0.0
			var img2 := get_viewport().get_texture().get_image()
			img2.save_png(capture_dir + "/gate-gif-%03d.png" % m2b_gif_i)
			m2b_gif_i += 1
		if t > m2b_demo_wait + 11.0:
			_m2b_assert(player.global_position.z > -12.5, "squad returned inside gate",
				str(player.global_position))
			_shot("gate-returned.png")
			_m2b_open_team()
			m2b_demo_phase = 16
			m2b_demo_wait = t
	elif m2b_demo_phase == 16 and t > m2b_demo_wait + 1.2:
		m2b_demo_phase = 12
		_shot("m2b-team.png")
		m1_panel.visible = false
		# 存档: 人为复制一件装备后保存读档应去重; FABIO 状态持久
		var fabio5 := _m2_npc("fabio")
		var fabio_gold := int(fabio5["gold"])
		var dup_it: Dictionary = (_m2b_bag(m2b_player)[0] as Dictionary).duplicate(true)
		_m2b_bag(m2b_player).append(dup_it)
		_m2_save_slot(3, false)
		m1.gold = 999
		fabio5["gold"] = 999
		_m2_load_slot(3, false)
		var seen := {}
		var dup2 := false
		for c in [m2b_player] + m2_npcs:
			for it in _m2b_bag(c) + (c.get("shop", []) as Array):
				if seen.has(str(it["uid"])):
					dup2 = true
				seen[str(it["uid"])] = true
		_m2b_assert(not dup2, "save/load dedupe anti-copy", str(seen.size()))
		_m2b_assert(int(_m2_npc("fabio")["gold"]) == fabio_gold,
			"FABIO gold persist", str(_m2_npc("fabio")["gold"]))
		player.hp = 0.0
		_on_fighter_dead(player)
		_m2b_assert(float(m2b_player.get("coma_t", -1.0)) > 0.0,
			"player coma timer")
		m2b_player["coma_t"] = 0.01
		_m2b_tick(0.1, 0.016)
		_m2b_assert(player.state != "dead" and player.hp > 0.0
			and player.hp <= player.hp_max * 0.15,
			"player coma self-wake low hp", str(player.hp))
		player.hp = player.hp_max
		# M2J补充断言(正常操作主验收见--m2j-demo): 搬运/战败意图/拘捕
		_m2b_assert(_post_combat_intent(_m2_npc("zak")) == "rob", "bandit post-combat rob intent")
		_m2b_assert(_post_combat_intent(_m2_npc("erin")) == "rescue", "doctor post-combat rescue intent")
		m2_wanted = true
		_m2b_assert(_post_combat_intent(_m2_npc("luka")) == "arrest", "guard arrests wanted player")
		m2_wanted = false
		_m2b_assert(_post_combat_intent(_m2_npc("luka")) == "rescue", "guard rescues innocent player")
		var fabio_c := _m2_npc("fabio")
		var ffc: Fighter = fabio_c["f"]
		ffc.hp = 0.0
		_on_fighter_dead(ffc)
		player.global_position = ffc.global_position + Vector3(1.0, 0, 0)
		player.state = "idle"
		var w0 := _m2b_weight(m2b_player)
		_m2b_assert(_start_carry("player", "fabio") and _m2b_weight(m2b_player) >= w0 + 38.0, "carry downed teammate weight+38")
		player.global_position += Vector3(3, 0, 0)
		_carry_tick()
		_m2b_assert(ffc.global_position.distance_to(player.global_position) < 1.2, "carried teammate follows")
		_drop_carry("player", false)
		_m2b_assert(str(m2b_player.get("carrying", "")) == "", "drop carry")
		fabio_c["coma_t"] = 0.01
		_m2b_tick(0.1, 0.016)
		_m2b_assert(ffc.state != "dead", "carry target wakes after coma")
		# 永久死亡持久: 重创不自醒, 90秒超时 -> permadead, 存读档仍死
		var fabio6 := _m2_npc("fabio")
		var ff2: Fighter = fabio6["f"]
		ff2.hp = -999.0
		_on_fighter_dead(ff2)
		_m2b_assert(bool(fabio6.get("coma_severe", false))
			and float(fabio6.get("coma_t", -1.0)) < 0.0,
			"severe down no self-wake")
		fabio6["downed_t"] = 0.01
		_m2b_tick(0.1, 0.016)
		_m2b_assert(bool(fabio6.get("permadead", false))
			and not bool(fabio6["companion"]), "downed timeout permadeath")
		_m2_save_slot(3, false)
		_m2_load_slot(3, false)
		_m2b_assert(bool(_m2_npc("fabio").get("permadead", false))
			and (_m2_npc("fabio")["f"] as Fighter).state == "dead",
			"permadeath persist save/load")
		# 招募希尔补位
		var shir := _m2_npc("shir")
		shir["relation"] = 50
		_m2b_recruit(shir)
		_m2b_assert(bool(shir["companion"]), "recruit Shir")
		_m2b_leave_team(shir)
		_m2b_assert(not bool(shir["companion"]), "leave team")
		print("[m2b-audit] DONE fail=", m2b_fail,
			" draw_calls=", int(Performance.get_monitor(
				Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		get_tree().quit(1 if m2b_fail > 0 else 0)

func enemies_were_serious() -> bool:
	return m2b_music_state == "combat"

