# 旷野余烬 · Godot 4 对比小样

## 项目规矩（Hao 2026-12-20 定）

1. 托管与同步 GitHub `qqyoucan/westland` Hao 已授权默认允许（2026-12-20 12:48「不要每次询问我 所有都允许」），直接做并回报；上传时提交注明版本号、修改内容、测试结果、已知问题、下一步计划，并更新本 README。
2. 新增/修改的二进制资产单独做增量资产包，不重复全打包。
3. 完成 GitHub Issues 技术任务后，更新对应任务状态（评论反馈结果/测试数据/未解决项）。
4. 每轮开发前检查 GitHub Issues；ChatGPT 负责技术支持/代码审查/技术验收，Muse 负责主要开发/整合/发布。
5. 正式玩法基准 = 原版战斗小样 `main.tscn`/`scripts/main.gd`；新版街区只是美术测试，不开发摇杆/手动按钮模式；新美术以视觉层整合进原版，不在街区重写战斗。
6. 每轮先截图/GIF 给 Hao 确认，点头再托管。

## v2026.12.21-m2i Kenshi式昏迷自醒 + YH名牌 (2026-12-21)

Hao问倒地能否像Kenshi自己醒, 确认后实装: 玩家与队友普通倒地
进入昏迷, 按致倒超出伤害昏迷20-45秒后自醒, 只剩12%生命+
腿伤臂伤+耐力耗尽, 队友醒来先跟随撤离不回头迎敌; 绷带立即
救醒35%生命, 比自醒快且血多(玩家昏迷点头像「绷」让队友包扎);
重创(超出生命>=队友35%/玩家60%上限)不会自醒, 90秒内没包扎
则死亡保留(队友永久死亡, 玩家诊所醒来丢金币干粮)。昏迷中
禁止搜刮不变, 头像/队伍/角色页显示昏迷倒计时, 存读档保留
昏迷状态。另: 主角名改为YH, 与队友统一青色名字; 仅敌人
红名+红血条(根因NPC血条创建时全用敌方红材质, 现按阵营
刷新, 中立暖白名+绿血条)。48招/人物/字体配色未动。验收
--greybox-demo真操作40/40 PASS fail=0; --m2b-demo新增队友
昏迷计时/自醒低血伤势/玩家自醒/重创不自醒断言全PASS, 另1项
已知mara隔墙环境时序失败。截图 m2i-coma/m2i-yh.png。Web pck
54320780 sha256
592d916977b12c5a9caab5684fc5dc3fb5c905d84d0083c811851cbfcf33dab3
托管包 export/hosting-m2i 17分片校验一致下载约85.5MB交父代理
托管原地址不重新share。已知: iPad真机帧率/触屏/出声未测,
不宣称流畅; 未验收不进M3。下一步: Hao实机验收昏迷自醒。

## v2026.12.21-m2h 搜刮自选双向界面 + 全队跟随撤退 (2026-12-21)

Hao实测两问题修复: (1)不能一键搜刮队友、人没死——根因是倒地
队友state=dead被当尸体一键全拿。现分三类: 真死者点尸体打开
搜刮界面自选拿哪些(左侧点一件拿一件,金币一次10消耗品一次1,
负重校验),右侧自己物品点一件放过去(丢弃不要的,已装备武器
先换另一把才能丢),双向转移不复制,拿空才算搜刮完剩东西可
再打开;废墟搜刮同界面(容器内容持久,当天剩余/丢入可再取,
确定性生成防刷不变);活队友只能交换(同一双向界面自选拿/给,
队伍页新增「交换物资」入口),倒地队友禁止搜刮/交换,点他/
上下文按钮=包扎救起。(2)全队跟随撤退选项: 底栏新增「跟随
撤退」+队伍页「全队跟随撤退」,不管选中谁全队脱战、玩家切
跑步,队友跑步贴身跟随玩家逃跑永不回头迎敌(匪徒拉开不追打
拖回),点地面带队逃(不改编队移动/走位架势),点敌人或下跟随
指令取消。48招/人物/字体配色未动。验收 --greybox-demo 真触摸
/UI操作40/40 PASS fail=0(营地接战后点跟随撤退带队回城内、
FABIO保持flee指令;队伍页开交换界面打开时一件不动、点拿一件
只转一件、点放一件双向转回),截图 m2h-exchange/m2h-flee.png;
--m2b-demo 新增尸体自选/丢弃/倒地拒搜/flee断言全PASS,该演示
另有2项与M2G基线相同环境时序失败(mara隔墙/回城超时)。
Web pck 54319564 sha256
ff28b2092b4a455c1ae38c5159ddb58cb7a25fd6147698f9c42119f55390b77c
托管包 export/hosting-m2h 17分片校验一致下载约85.5MB交父代理
托管原地址不重新share。已知: iPad真机帧率/触屏/出声未测,
不宣称流畅;未验收不进M3。下一步: Hao实机验收搜刮界面与
跟随撤退。

## v2026.12.21-m2g 一键包扎/血量可视/卡顿优化 (2026-12-21)

Hao实测三问题修复: (1)直接给队友用绷带简化: HUD头像卡右侧
「绷N」一键包扎该成员, 队伍页每行「包扎×N」一键, 装备页道具
格点按直接使用(取消点选+下方使用两步); 统一规则自身绷带优先,
队友没有则用玩家绷带直接给, 横幅报生命变化与来源, 满血/战斗中/
无绷带明确拒绝, 倒地救醒35%不变。(2)装备界面可视血量: 角色
选择条每人名字+生命数值+绿/黄/红血条, 道具区标题与详情区显示
当前角色血量条, 绷带格显示可用总数, 血量<60%绷带格与包扎按钮
变红提示该加血。(3)卡顿优化: 动态分辨率改1秒窗fps<45即降档
(旧2秒窗fps<27才降, 30-45fps卡顿永不触发)下限0.45, 极低帧再
关辉光/阴影, >57才回升; 真实帧时判定不受暂停/倍速污染; HUD
文本缓存不每帧排版, 上下文扫描降10Hz, 目标文本4Hz, 远处血条
1/3帧, 名字颜色降频。验收 --greybox-demo 真操作32/32 PASS
fail=0(新增一键绷带/一键干粮真扣/队伍包扎按钮断言), 截图
m2g-equip-hp/m2g-team/m2g-items.png。Web pck 54309596
sha256 7e3cc5f7474fbe2e58a33497095da0344538bc8f8bac15e47a2ff086fbebca57
托管包 export/hosting-m2g 17分片校验一致下载约85.4MB交父代理
托管原地址不重新share。已知: iPad真机帧率/触屏/出声未测,
不宣称流畅; 未验收不进M3。下一步: Hao实机验收一键包扎与流畅度。

## v2026.12.21-m2f 道具/队伍/背包/伤势修复 (2026-12-21)

Hao实测四问题修复: (1)道具能用: 装备页消耗品格改为点选道具,
下方详情显示效果与「使用」按钮真扣数量真生效——干粮饱腹+45
(吃饱拒绝), 绷带生命+32/倒地同伴救醒35%(战斗中/满血拒绝),
同伴用自己背包里的干粮绷带, 废铁说明为材料不能直接用。
(2)队伍管理菜单恢复: 右下HUD新增「队伍」按钮(与菜单并排)+
RPG面板新增队伍页签+T键, 每名成员生命/耐力条/金币负重/当前
指令/伤势说明, 全队跟随待命撤退、单人跟随待命撤退、选中、
装备/道具跳转、离队, 指令走原小队系统(面板打开时排队关闭后
执行)。(3)已装备不再显示在背包: 背包只列未装备装备, 已装备
只在左侧装备栏(点装备栏仍可查看/卸下)。(4)伤势效果说明:
角色页/队伍页/道具详情统一显示——腿伤移速-22%(生命<45%出现,
恢复70%以上解除), 臂伤攻击伤害-15%(生命<30%出现), 重伤
(生命<30%)移速再-12%, 耐力耗尽只能走, 倒地90秒内绷带救起
否则永久死亡, 与实际数值一致。验收 --greybox-demo 真操作
fail=0(新增选绷带/选干粮/使用干粮真扣1/队伍页签断言), 截图
m2f-items/m2f-equip/m2f-team/m2f-char.png。Web pck 54304396
sha256 0e400cada7c686d5f1ce785597aa71e8467bb4dd8388a50effe87161c71c33fa
托管包 export/hosting-m2f 17分片校验一致下载约85.5MB交父代理
托管原地址不重新share。已知: iPad真机未测不宣称流畅; 未验收
不进M3。下一步: Hao实机验收四项修复。

## v2026.12.21-m2e 建筑遮挡重做 + RPG界面 (2026-12-21)

建筑透明不合格整改: 禁止整栋建筑/家具统一降透明。灰盒建筑拆为
地板家具组(永不渐隐)与四面墙独立节点(独立材质, 内衬随墙), 进入
或点选建筑只隐藏屋顶与外法线朝相机(dot>0.25)的遮挡墙, 完整保留
室内地板/家具/未遮挡墙/正常光影, focused时室内暖/冷灯点亮。摊位
柜台货物永不渐隐, 仅篷布立柱渐隐。室内外材质区分: 酒馆暖木地板
木衬桌灯/诊所冷青地砖拼缝青十字青被褥/居民楼灰褐木地毯红褐被褥,
外墙混凝土PBR。NPC按职业服装色(酒馆老板酒红/医生青白/守卫钢蓝/
商人琥珀棕/FABIO绿/匪徒锈红等)。HUD左上精简为标题/目标/武器
熟练一行, 小队头像卡移左下含职业色头像+生命条+耐力条, 删左下
提示面板。RPG界面(角色/装备/任务/地图四页签, 右下入口+B/C/J/M键,
打开暂停): 角色页小队切换/头像/生命耐力负重条/金币伤势/力量敏捷
体质智力点阵+说明/六战斗派生格/六武器熟练条+档位+三技能解锁
节点+下一解锁; 装备页10装备栏网格(槽位图标品质色边框)/背包网格
(图标品质重量已装备标记)/消耗品/详情对比(耐久条七属性差值绿红
装备卸下); 任务页主线委托碎片生存条目+追踪开关+地图查看; 地图页
聚落示意图建筑色块/城墙/NPC灰红点/小队青点/琥珀追踪标记+距离。
取消大段文字分页, 复用数据模型与48招, 保留思源黑体/Rajdhani与
石墨黑工业灰冰青琥珀配色, 未验收不进M3。验收 --greybox-demo 真
操作全程PASS fail=0(含酒馆右墙隐藏左墙保留/诊所左墙隐藏右墙保留/
地板家具不透明/RPG装备页打开断言), 截图 m2e-tavern-inside/
m2e-clinic-inside/m2e-hud-spawn/m2e-char/m2e-equip/m2e-quest/
m2e-map.png, 录屏 screenshots/m2e-roundtrip.gif。Web pck 54299084
sha256 54dc8e4698c25762ce8f002d3d6db8ea0d2d8f9c6c212e5f8aabb3fb5c6085ff
托管包 export/hosting-m2e 17分片校验一致下载约85.4MB交父代理托管
原地址不重新share。已知: iPad真机帧率/触屏/出声未测不宣称流畅;
软件渲染演示偶发阶段超时(本轮全过); 两昼夜长跑未实测。下一步:
Hao实机验收M2E, 点头后再议M3。

## v2026.12.21-m2d 正式聚落灰盒重规划 + UI 字体配色 (2026-12-21)

按 Issue #11 M2C 复验失败整改, 不再局部修补: 正式区域重规划为
80x82m, 主街6m/横街6m, 酒馆/诊所/居民楼各12x9m门净宽1.8m朝主街,
市场西南两摊, 城墙z=-26门洞5m, 东北营地(24,-38)远离守卫, 西北
雷恩(-24,-36), 边界残桩与nav同界。建筑登记门外/门内点, 进入或点
建筑切除屋顶渲染(碰撞保留), 选中队员名牌墙后可见。唯一输入仲裁
UI>人物>门/建筑代理>地面, 屋内NPC走门内接近锚点, 隔墙不可交谈;
正式移动无路径不盲走不跳路点, 有界重规划失败停下提示。守卫只防
入侵(z>-27.5或6m内), 匪徒只对玩家/同伴起仇恨, 首委托记击杀者/
死亡原因, 已被清剿分支减额12金不死任务。撤退宽限8秒不被自动
迎敌拉回。UI取消像素字体与荧光绿全边框发光: 英文/数值Rajdhani
SemiBold, 中文思源黑体(Noto Sans CJK SC)子集, 石墨黑/工业灰/
冷白/冰青/琥珀统一主菜单/HUD/对话/背包/装备。48招/人物不变,
M3暂停。真实验收 --greybox-demo 只用触摸屏幕坐标+UI按钮+键盘从
新游戏连续走: 出生/隔墙点玛拉不对话/进酒馆屋顶切除/拒接再接
委托/诊所点艾琳/居民楼/全队出城门/营地接战/撤退回城/背包/存档
槽1, 20/20 PASS fail=0, 录屏 screenshots/greybox-roundtrip.gif。
Web pck 54277132 sha256
365ab946eec412e8c1fa8dc5ba1849bde8ed668780b866e76f8ee3676d22e994
托管包 export/hosting-m2d 17分片校验一致下载约85.4MB交父代理托管
原地址不重新share。字体增量包 westland-increment-font-m2d.zip
解压到项目根目录。已知: iPad真机帧率/触屏/出声未测不宣称流畅;
两昼夜等待未实跑(以守卫-营地25.5m距离+仇恨规则断言替代, 需真机
或长跑复核); 灰盒美术待Hao确认后再完善。下一步: Hao验收灰盒。

## v2026.12.21-m2c 清理重叠/空气墙/出城往返 (2026-12-21)

按 Issue #11 最新 M2C 不通过整改: 正式版删除旧测试残留——北侧 GLB
城镇楼/kit 楼 (压城外荒野)、战术平台 (压酒馆)、与功能建筑重复的
摊位、战术地形面片道具, 连同其 nav_solid/occluder 一并删除; 只保留
诊所/酒馆/居民楼三栋功能建筑+两摊+城门+荒野。球形卡通树冠删除,
统一废土枯树 (干+分叉枯枝, 碰撞只在树干), 面片树随战术地形删除。
地面重复贴图清理: 只留中央沥青路+城外荒野沙土带。正式版 nav 只建
ground 层删悬空上层。地图边界可见化: 残桩+红色霓虹警戒线与 nav
同界, 点界外横幅提示不再无反馈空气墙。实测 --m2b-demo 全 PASS
fail=0: 全队城内穿城门出城 (主角/同伴均 z<-12.5)、城外战斗不被拉
回、点击返回城内 z>-12.5, 连续录屏 gate-roundtrip.gif。Web pck
53597356 sha256
c354c96b397f52442c66a9783b66fc713bef8576045c5c6900cd533e49ba3f48
托管 export/hosting-m2c 原地址不重新share。已知: iPad真机未测不宣称
流畅; 布局仍为小场景未扩图。下一步: Hao 实机验收出城/布局后 M3。

## v2026.12.21-fix2 寻路/任务位置/对话/底栏/打法 (2026-12-21)

寻路根因: 残墙视觉洞口但 nav 碰撞整段封死, 改分段留洞; 战斗地面
北界旧值 -11.9 卡住城外战斗, 正式版放宽 -19.4; 远距接战直线被挡改
走 nav 绕行; 点击/NPC 目标不可达吸附最近可达点再寻路, 无路径直行
卡住自动重寻路。首任务扎克/米洛移城门外东侧空地 (6.8,-15.6)/
(8.6,-14.4), 雷恩移西侧空地, 营地保留搜刮。玛拉锚定酒馆吧台后
(12.14,-8.55) 不游荡出建筑; 点击人物半径 80->46 (守卫34) 防误触,
相机射线隔墙不可点, 对话须无高墙阻隔 (吧台可隔着说), 隔墙先寻路
进门不在墙外开对话。传闻/问城外进对话框正文不再只飘横幅。底部
菜单精简: 跟随/待命/撤退 + 进攻/防反/死守, 删防守/攻击/全队/
多选/排队/跑; 打法对选中己方 (含玩家) 真实改变出招/格挡/间合。
验证 --m2b-demo 全 PASS fail=0 (新增 nav 空地/残墙洞口/玛拉隔墙/
传闻对话框/小队打法 5 断言)。Web pck 53594652 sha256
95c48501d2a0253c308a7254134576785a239495875cb638710548e297b628c3
托管包 export/hosting-fix2 17分片重组校验一致下载约84.5MB交父代理
托管原地址不重新share。已知: iPad真机未测不宣称流畅。
下一步: Hao 实机验收寻路/对话/底栏后 M3。

## v2026.12.21-neon1 光影/字体/霓虹UI/建筑透明/UV/地图 (2026-12-21)

白天光影: 环境光0.78->0.40, 方向光2.3->2.9, 天空深青灰, 雾变暗变薄,
饱和0.60->0.82, 对比1.24, 曝光1.02, 白天影子opacity0.92, 去惨白平光。
字体乱码根因: 旧子集缺193字。换 Fusion Pixel 12px (OFL, assets/
font_pixel_OFL.txt) 子集含代码全部字符+GB2312一级3944字形, 像素字关
抗锯齿, 旧字体作fallback。界面赛博霓虹: 暗夜绿字/荧光蓝边框面板/
按钮绿边蓝hover品红按下, 标题横幅青字+品红错位色差阴影, 硬边2px。
建筑常年透明根因: 遮挡渐隐查全部NPC, 屋里NPC触发整栋透明; 改只查
玩家+14m内小队。GLB源材质非玻璃强制不透明。无UV物体补蒙皮: 顶点色
材质加板条颗粒纹理, Merger/GLB合批无UV时世界投影生成UV。
地图: 两段楼梯衔接平台(下平台接露台东口/上平台接天桥南口+支柱栏杆),
右下树(12.5,11)移(15.8,13.8)出家具墙, 城门树(3.5,-12.5)移(5.5,-10.5)
出城墙。全图导航审计: ground->roof/roof->ground/ground->balcony/敌追击
路径全PASS无穿墙无悬空 (nav-demo实走因软件渲染超时未跑完, 如实标注)。
卡顿: 流畅档缩放0.85->0.75, MSAA只均衡档, 动态分辨率帧率<27自动降
缩放至0.5下限, >55回升。验证 --m2b-demo 47/47 PASS exit0。
Web pck 53592604 sha256 637c5e89ddfcefbbfe424db56863dd6838535b7a5ade4926650d4b3a9c3e1770
托管包 export/hosting-neon1 17分片重组校验一致下载约84.5MB交父代理托管
原地址不重新share。字体增量包 westland-increment-neon1.zip 解压到项目根。
已知: iPad真机帧率/亮度未测不宣称流畅; DrawCall既存偏高靠动态分辨率兜底。
下一步: Hao真机验收光影/UI/帧率后M3。

## Issue #11 M2A-D 小队/装备/连通/音乐 (2026-12-20, 评论 7896676935)

M2A 小队操控: 左侧头像 (生命/耐力/指令/倒地计时) 点选单选, 多选模式
加减成员, 全队一键, 点同伴人物先选中再点交谈, 键盘1-4/Tab/R;
指令条跟随/待命/防守(锚点迎敌回位)/攻击(集火)/撤退(城门内)/
移动(编队偏移), 暂停或排队模式/Shift点击入队, 恢复后依次执行
(移动/攻击完成才下一条); FABIO 独立生命/伤势(腿伤减速臂伤减攻)/
属性/六武器熟练(命中成长, 卡恩可指点同伴)/资金/背包/装备, 交换
(装备实例/金币/干粮绷带双向, 负重校验), 倒地90秒救援窗口包扎救起,
超时永久死亡持久 (休息/诊所不复活), 招募希尔/布鲁诺/卡恩 (上限3同伴)
与离队再招募; 走/跑切换耐力消耗恢复, 负重超限减速, 力竭只能走。
M2B 装备实例: 唯一ID (盐+计数器) /重量/耐久(耗尽效能0.4, 托姆艾琳
修理)/数量/品质/随机词条生成后持久; 10槽位武器副手头胸护手腿鞋
披风背包饰品, 只拥有的装备 (背包校验), 双手武器卸副手盾/盾被双手
阻挡/剑盾副手锁定; 六档灰白绿蓝紫金 (基础倍率0.65-2.4, 词条数0-5),
词条攻击防御耐力格挡反击负重移速全部实际计算 (伤害/减伤/格挡率与
震伤减免/反击窗口/负重上限/耐力上限/移速倍率), 不改48招时钟;
防复制: 交易/交换/搜刮实例原子转移, 读档全局uid去重剔伪造,
商店库存与搜刮标记存档持久不刷新, 废墟搜刮确定性生成防读档刷词条。
M2C 连通: 托姆/玛拉/艾琳/希尔装备商店库存, 尸体搜刮装备实例,
委托奖励装备 (绿披风/绿背包/蓝饰品), 诊所全队治疗, 武器架场景锚点,
NPC作息/委托/交易/成长/存档(v3, 旧档迁移)全连通。
M2D 音乐: Scott Buckley CC BY 4.0 四首作者页源音频本地转Ogg
103-111kbps共14.1MB (The Long Dark/The Distant Sun/Descent/Nightfall,
清单 assets/music/LICENSES.md, 游戏内设置署名页); 总线
Music/Ambient/SFX/Master (旧Combat/Foley/UI->SFX, Ambience->Ambient)
滑杆+点按音量静音保存; 标题/探索昼夜/荒野/战斗场景选曲, 3秒交叉
淡化+3秒迟滞, 探索曲终留白20-45秒, 战斗乐压低不抢SFX, 小冲突
(单敌我方未伤)不触发, 真战斗持续2.5秒触发脱战6秒退出, 暂停/0.5
正常音高双播放器不叠播, Web首次点击启音。
验证: --m2b-demo 47/47 PASS exit0 (新档小队单选多选全队命令/暂停
排队冻结与0.5执行/双手盾互斥词条计算/交易交换实例/搜刮防复制/
救援与永久死亡持久/走跑耐力负重/NPC作息/音乐切换静音音量总线),
--m2-demo 回归16/16 PASS; 截图 screenshots/m2b-{title,spawn-squad,
pause-queue,backpack,trade,exchange,run,settings-audio,credits,
combat,team}.png + m2b-combat.gif 31帧。Web导出 export/web-m2b
pck 53302088 sha256 30232db9bb081e2cd3c7c44604aebfdc67a45d80335ea3531de52e29fdf11ad0
含四首音乐无rocketbox/astro; 托管包 export/hosting-m2b 17分片逐片
解码重组校验一致下载约84.1MB交父代理托管原地址。音乐增量包
westland-increment-music-m2b.zip 14.0MB (<=25MB) 解压到项目根目录。
已知: Xvfb软件渲染帧率低; iPad真机首载/内存/FPS/触屏/亮度/音乐
未测, 不宣称流畅; 下载量因音乐+约19MB。下一步: Hao试玩验收后M3。

## Issue #11 M2 正式开局与世界实装 (2026-12-20, 评论 7896316149)

正式入口新游戏/继续/读取/设置 (Web 无退出); 正式场景删全部测试
按钮/管理功能/快捷键 (武器敌人选择/1v1/1v2/2v2/打法选择/敌人生成/
无限资源血量/手动复活/昼夜强制切换/FPS测试HUD), 调试只留独立
demo 参数不从正式 UI 可达; 时间只暂停/0.5倍/1倍, 暂停与面板打开
冻结世界模拟与战斗计时, 可看背包/下移动队伍指令恢复后执行,
UI 相机横幅走真实帧时不卡死; 48 招/点击移动/点敌自动战斗/原判定
不变, 装备必须来自真实背包 (托姆售六武器/尸体搜刮入包, 战斗中
不可换武器)。
真开局: 边缘聚落居民楼旁第一天清晨, 普通弱小 (生命80/金18/干粮2/
绷带2/简陋单手剑/六武器熟练全0), 同伴 FABIO 独立属性需求;
首委托酒馆老板玛拉对话自然触发可拒绝 (拒降关系记记忆仍可再接),
委托链地方匪患营地->托姆废铁->守卫队长流浪匪徒->自由探索,
不开局战争不剧透。
NPC 16 名统一实体 (稳定ID/姓名/职业/阵营/属性力敏体智/生命伤势/
背包装备/资金/关系/目标/记忆/饱腹/作息): 删 13 名假行人面片,
全员 V3 几何人物正常步态; 昼工作点/傍晚酒馆市场/夜回家真实导航,
守卫城门巡逻迎敌, 平民敌近逃跑, 匪徒营地巡逻/脱战回营/仇恨保留,
中立不参战不被选目标, 远距 (>18m) 低频模拟; 点击中立接近后
交谈/传闻/交易/治疗/住宿/吃饭/指点/招募按身份可用, 资金库存关系
真实改变, 招募失败有反馈记记忆, 敌对红名直接攻击, 尸体手动搜刮
(死人不自动给钱); 死亡诊所醒来扣金粮, 存档 3 槽+继续/读取/设置
(画质/声音) 持久化玩家与全部 NPC 状态, 死亡离开读档不重置世界。
场景: 删圆桶面片/散布木桶/草锥等无意义障碍; 诊所/酒馆/居民楼
可进室内 (地板/内墙/吊灯/诊台病床/吧台圆桌/床桌衣柜, 分段墙
碰撞留门洞, 上层实体防穿层); 城外荒野匪徒营地 (残墙/补给箱/篝火/
睡铺) 与流浪者落脚点 (刻痕石只埋线索不解释), 旧路牌碎石枯树,
导航地面扩至城门外; 住宅/市场/酒馆/诊所/守卫岗位明确, 灰绿锈蚀
青橙灯阴影接地夜可读, 复用已有模块贴图不整图贴墙, 人物不修精细。
验证: --m2-demo 全新存档流程审计 16/16 PASS exit0 (标题无退出/
16NPC/48招/弱开局/背包武器/FABIO/真走至酒馆进室内/拒委托/接委托/
交易买卖真实改变/暂停冻结指令排队/0.5倍恢复执行/离城营地战斗/
脱战包扎/存档篡改后读档恢复 NPC 与玩家状态); 截图
screenshots/m2-{title,spawn,tavern-interior,dialogue,quest,trade,
backpack,pause,combat,day,night}.png (昼夜同机位) + m2-combat.gif
31 帧连续战斗。Web 导出 export/web-m2 pck 38718264 字节 sha256
669b8b65e405cdc94b8ae46862b72dc26b0ec1db18db649693fed6ba3cc334c7
含 Body_v3male 无 rocketbox/astro 冲突模型; 托管包 export/hosting-m2
逐片解码 loader 12 分片重组校验一致下载约 64.7MB 交父代理托管
原地址。无新增二进制资产无增量包。
已知: Xvfb 软件渲染帧率低 DrawCall~2473 为既存问题; iPad 真机
首载/内存/FPS/触屏/亮度未测, 不宣称流畅; 场景美术与面板 UI
待 Hao 真机验收。下一步: Hao 试玩反馈后按 #11 推进 M3。

## Issue #11 M1 聚落闭环 (2026-12-20, GitHub de37185 基线, 未托管)

P0: 时钟基线恢复 pommel 0.44/招架 0.40/格挡 0.44/试探(feint) 0.40;
_uv_part/_uv_tube/_uv_disc 现行模式不可见不再建 (原 return 未入树节点
=孤儿泄漏); 人物锁定全员 V3 (visual_adapter setup 强制 v3male, 不要
宇航员); Web 导出排除 astro/rocketbox/grab3d/旧体型/candidates 等,
本地导出 export/web-m1 pck 37MB, 含 Body_v3male 无冲突模型。
M1: 诊所/酒馆/市场/居民楼/城门/道路/外围三废墟/高低差(nav 既有)/
昼夜; 生存(金18开局缺钱/饱腹/受伤减速/脱战包扎/死亡诊所醒来扣金粮)、
探索搜刮(废墟每日刷新+尸体搜刮)、交易(干粮/绷带/废铁)、委托轮换
(清剿匪徒/交废铁)、危险(匪徒盘踞东北废墟, 点远撤离脱战)、学习
(酒馆老兵指点+18熟练度/日)、借宿天亮、存档(user://m1_save.json
保存/读档/保存退出/启动自动读档)、NPC 作息(昼工作/傍晚酒馆市场/
夜回屋, 守卫守城门)、隐藏碎片3块(近显微光, 残句日志不剧透)。
48 招/点击移动/点敌自动战斗不变。验证: --m1-demo 审计 10/10 PASS
exit0, 截图 screenshots/m1-{day,night,tavern-quest,ruins-loot,market,
menu-save,combat,combat2}.png (昼夜同机位); 正常启动无脚本错误。
已知: Xvfb 软件渲染 FPS1/DrawCall~850-1330 为既存, iPad 真机帧率
未测不宣称流畅; 面板为功能 UI 待 Hao 验收美术。

## v2026.12.20-lowfix1 — V3 低模基础外观修正 (保留低模)

Hao 选历届#4 V3 人体为默认后仅一次基础修正, 限
scripts/visual_adapter.gd 覆盖件+姿态微调, 不重制人体/不改骨骼
枢轴/不重做动画/不动 main.gd 48 招数值/视角/音频:
布料大护肩+袖筒完全遮肩关节黑球, 高腰布裹+腰封+前后侧垂片
完全遮腰胯黑关节, 立领围巾遮颈缝, 肘垫/袖口/膝垫/靴口遮
肘腕膝踝缝, 衣服裤子完整无黑球露出 (近景正侧背/脸部截图
screenshots/lowfix1-close-{front,side,back,face}.png +
lowfix1-before-after.png 亲眼核对); 骨姿态缩放收肩宽/袖筒/
髋宽调比例, 脱战躯干少前探+双臂外展离腿+抬头平视自然站姿,
放松手指半屈自然张合, 持械手骨沿误差微移粘连手柄 (袖口遮腕),
霓虹机械横条眼罩 (势力色: 军团青/蛮族红/城镇琥珀), 服装
低饱和废土染色。验证 Xvfb: --grip-audit-demo failures=3
(w2/w4 右掌 2.0cm 临界, 长矛左掌 4.5cm 臂长极限, 与 v3check1
基线同为 3; 护胸手/匕首刃向/转刀/过渡 pass);
--fencing-demo exit=0 正式自动战斗+五武器回归+死亡重生;
--idle-demo 正侧背截图, fail=9 为旧 male/female/strong 审计
项在全员 v3 下无样本的既有失效 (v3 本体 IK 腕 4.3cm 含脱战
外展偏移/脚 1.2cm), 其余 idle 项 pass。已知: 长矛左掌距
4.5cm, 近景五官仍低模, iPad 真机未测不宣称流畅。
Web 导出 export/web-lowfix1 pck 41,214,940 字节 sha256
0c4eb66d4bff07830625f33300bc7705f66ba42de2cad48d3b001db01d0429ce,
托管包 export/hosting-lowfix1 (12 分片逐片解码重组一致,
下载约 68.0MB) 替换同一 slug 不重新 share。无新二进制资产,
无增量包。下一步: Hao 验收后冻结人物转游戏系统/NPC 社会/
势力/剧情。

## v2026.12.20-stick1 — 取消兜帽全员回滚无贴图火柴人

Hao 2026-12-20 21:15/21:36 定: 取消兜帽系列, 全员
回滚最早无贴图火柴人为默认 (非带贴图几何人):
visual_enabled 默认关, 装甲身体网格隐藏, 每关节细
胶囊段+球头纯色 (势力色偏), 武器/盾/收纳保留;
--visual-body 才启用模型层。grab/rocket 已从 Web
导出排除 (pck 63.0MB->40.9MB)。
保留: 48 招/判定/操作未改, 武器修 (匕首真握刃朝上
倾对手/太刀弯曲不反/双手剑宽刃十字护手/长矛尾端
-0.20+中段+0.24 握段, 前掌沿轴实测 0.201 落握段内),
单手剑护右胸悬空掌心朝自己三项量测 pass。
视角保持现默认不动 (三角度图仅保留备选), 音频不动。
验证 Xvfb: --grip-audit-demo failures=2 (长矛左掌
4.8cm/转刀手指量测无模型层不适用;
护胸手/匕首刃向/太刀双手剑握距/虎口/转刀/过渡 pass),
截图 screenshots/stick-rollback-contact.png。
Web 导出 export/web-stick1 pck 40,947,684 字节 sha256
4c7d8c3d428d858ceeaad4f5293e211fdd08cad14e2121e1a9008c2dd2525223,
托管包 export/hosting-stick1 (12 分片逐片解码重组一致,
下载约 67.6MB) 替换同一 slug 不重新 share。
无新二进制资产, 无增量包。已知: 上述掌距超标,
iPad 真机未测不宣称流畅。下一步: Hao 验收后冻结
人物转游戏系统/NPC 社会/势力/剧情。

## v2026.12.20-weaponfix1 — 护胸手+武器修+视角三选一 (#10 最新)

Hao 2026-12-20 晚四项: (1) 单手剑空手改身前护右胸悬空、
手心朝自己 (持剑手不变, 四架势/弓步/横斩/格挡/破绽同步,
半剑握刃除外), 量测 torso_hand=(-0.05,0.31,0.31) gap=0.13
palm_dir_torso z=-0.75 pass, 截图 guardhand-contact.png。
(2) 整体视角倾角三选一同场景编号图 camangle-contact.png:
1 初版原角度 47° (现默认不改) / 2 更倾斜 40° / 3 更倾斜
33°, 等 Hao 选定再改默认。注: 项目记录正式小样长期 47°,
样板街区规格曾写 55°, 若 Hao 指 55° 再补对照。
(3) 武器修 weaponfix-contact.png: 匕首刃长 23->16cm 真握
(柄11cm护手贴食指) 刃朝上稍倾对手 dir_y=0.34 fwd=0.94;
太刀长柄+六段弯刃中段向刃口凸弧/刀尖回向刀背不反弯,
双手握距沿轴 0.045/-0.148; 双手剑恢复之前模型图样式
宽刃四段收窄+血槽+大十字护手下弯端珠+圆盘配重, 去直
荧光棒盖刃 (太刀/双手剑/匕首同), 握距 0.06/-0.136;
长枪右手握尾端 -0.26 贴腰后收/左手握中段 +0.24 (解析
IK+CCD 精修), 杆尾缩短 butt -0.34。
(4) 最早几何人体 (--legacy-visual 程序化身体) 对照图
legacy-geom-compare-contact.png, 仅截图对照不覆盖默认
兜帽游侠主角。
48 招伤害/范围/判定/时钟/冷却/窗口/点击移动/点敌人
自动战斗未改, 仅视觉网格/挂点/姿态/IK。
验证 Xvfb 1280x720: --grip-audit-demo failures=8
(掌距太刀右2.3/左2.7、单手剑右2.3、双手剑左2.6、匕首
右2.7/左3.5、长枪左5.6cm 超 2cm 目标如实标注; 护胸手
三项/匕首刃向/太刀双手剑握距/虎口/转刀/过渡 pass;
长枪前手沿轴 0.17 未达 +0.24 目标, 臂长极限待验收);
--fencing-demo exit=0 正式自动战斗+五武器回归+死亡重生;
--legacy-visual grip-audit failures=3 仅出对照图。
Web 导出 export/web-weaponfix1 pck 63,034,424 字节
sha256 de798078854fc92ca7415ad3011d1fa273c725fad7686c2f95a67c3a9738f74d,
托管包 export/hosting-weaponfix1 (12 分片重组校验一致)
替换同一 slug kuang-ye-yu-jin-godotxiao-yang 不重新 share。
无新二进制资产, 无增量包。已知: 掌距多项超标 (见上),
手指卷握幅度有限, iPad 真机首载/内存/FPS/触屏/亮度
未测不宣称流畅。下一步: Hao 选视角角度+验收武器护胸手,
后冻结人物武器转游戏系统/NPC 社会/势力/剧情。

## v2026.12.20-rogue1 — 兜帽游侠默认主角 (#10 最新)

执行 Issue #10 最新评论 (7893184032) + Hao 附件 mx.zip:
hooded-rogue-grip.glb (Grab3D CC0 AI-assisted, 原 24 骨/
13500 三角/UV/材质不变, Grip_L/R POSITION morph) 为默认
主角 grab_rogue, 义体佣兵 grab_cyber 留队友/NPC 备选,
--v3/--v4/--legacy 回退保留。形态键只用 0..1 禁外推:
放松 0.12 / 单手剑后手约 0.30 / 持械 1.0。删除手骨平移
吸附 (旧 7.5cm/腕下 0.155m), 改整臂 IK 握点: 模型握柄
中心腕下约 0.105m, 持械 IK 目标沿 pron 后移 0.030m;
臂段拉长 (兜帽 22%) 移到 IK 前且 IK 长度同步缩放, 腕骨
不脱离前臂。盾 ShieldGrip: 盾中心外移至左手 -0.210m,
握把横杆局部 x=0.135 对齐左掌, 支座加长, 盾背与前臂/
躯干留隙; 背挂 carry_shield 独立不变, 格挡判定不变。
48 招权威时钟/伤害/点击移动/点击敌人自动战斗/建筑未改。
验证 Xvfb: --grip-audit-demo 18 PASS failures=5 (掌距
太刀右 2.3/左 2.7、单手剑右 2.3、匕首右 2.2、长矛右
3.2cm 超 2cm 目标, 伸展架势臂长极限, 如实标注; 剑盾
右 1.0cm/盾握 0.0cm/双手剑/待机掌心朝大腿/击剑后手/
转刀/过渡 pass); --fencing-demo exit=0 正式自动战斗
101 帧+五武器回归+死亡重生。截图
screenshots/rogue-contact.png, GIF rogue-combat.gif。
Web 导出 export/web-rogue1 pck 63,030,280 字节 sha256
ce1a0059aac2e334b7fcc18483869896ab47fae33e3c33264420787c588fcbd2,
托管包 export/hosting-rogue1 (12 分片重组校验一致) 替换
同一 slug kuang-ye-yu-jin-godotxiao-yang 不重新 share。
增量包 westland-increment-rogue1.zip 1.2MB sha256
50ac0aee7026b767c47b1f19d2a7b3b5da3bc76c23a3b5f7a606d813a1e1c7c4
解压到项目根目录。已知: morph 卷指幅度有限/拇指未独立
驱动, 伸展架势掌距 2.2-3.2cm, iPad 真机未测不宣称流畅。
人物冻结, 下一步转游戏系统/NPC 社会/势力/剧情。

## v2026.12.20-grip3 — Grip 修复 (morph 持械 1.55 / 掌心贴柄 -0.155)

仅 scripts/visual_adapter.gd: Grip_L/R morph 持械外推
0.12+1.43*pow((g-0.22)/0.78,1.15), 持械 g=1 时 1.55
(morph 1.0 实测仅半卷, 指尖离柄张开; 放松仍 0.12 不握拳);
握柄吸附掌心估计改腕下 0.155m (本模型手长 ~23cm,
卷指包柄中心), 偏移钳制 7.5cm 不变。main.gd/48 招/
判定/操作/建筑未动, 无新二进制资产, 无增量包。
验证 Xvfb: --grip-audit-demo 22 PASS failures=1
(太刀 w1 左手掌距 2.9cm 超标, 其余右手 0.2cm/左手
双手类 0.2-2.0cm/转刀/虎口/待机 pass, 如实标注);
Web 导出 export/web-grip3 成功 pck 58,989,412 字节
sha256 bc093ab0b57abfc0aad012a02c5062cdeef6065055dc09b31c19599460e42c96,
托管包 export/hosting-grip3 (12 分片重组校验一致,
wasm 与 grab2 逐字节一致) 替换同一 slug
kuang-ye-yu-jin-godotxiao-yang 不重新 share。
已知: w1 左手掌距 2.9cm 待 Hao 实机验收裁决,
morph 近景局部不自然, iPad 真机未测不宣称流畅。
下一步: Hao 验收后转玩法/NPC 社会/势力/剧情。

## v2026.12.20-grab2 — 主角手部开合 morph (Grip_L/R)

Hao 附件 Westland-548c17a1.zip: cyberpunk-character-grip.glb
替换主角 cyberpunk-character-optimized (同 24 骨/mesh/UV/权重/
走跑动画, 仅追加两组 POSITION morph Grip_L/Grip_R, 解剖左右:
L=左义体手=游戏右手持械, R=右裸手=游戏左手; CC0 AI-assisted
许可同 grab1, 对照图 screenshots/grip2-reference.png)。
队友 hooded-rogue 不动。仅 visual_adapter: 遍历 blend shape
名字找索引 (count=2), 按持握状态驱动 (收刀放松 0.18/单手剑
后手 0.30/双手握柄 0.95/持械手 1.0/双匕转刀松指同步, 拔收
平滑过渡, 不全局握拳); 持械手手骨平移吸附柄轴校准掌心接触
(本模型手长 ~23cm, 包柄中心腕下 ~11cm; 偏移钳制 7.5cm,
袖口遮盖, 不硬旋转手腕)。main.gd/48 招/判定/操作/建筑未动,
不重制人体/手指骨骼。
验证 Xvfb: 手部近景 放松/单手剑/双手大剑/双匕 x 正侧背
screenshots/grip2-contact.png 亲眼核对 (手指在柄处弯曲包柄,
大剑右手偏护手/左手掌心托握为 morph 与姿态上限, 如实标注);
--grip-audit-demo exit=0 failures=0 (23 PASS, 掌距右手
0.2-1.6cm/左手双手类 0.2-1.4cm, grab1 为 failures=9 掌距
3.3-7.6cm 超标); --fencing-demo exit=0 正式战斗 101 帧+
五武器回归, GIF screenshots/grip2-combat.gif。
托管包 export/hosting-grab2 替换同一 slug
kuang-ye-yu-jin-godotxiao-yang 不重新 share; 增量包
westland-increment-grab2.zip 解压到项目根目录。
已知: morph 近景局部不自然 (拇指/指节), iPad 真机未测
不宣称流畅。下一步: Hao 验收后转玩法/NPC 社会/势力/剧情。

## v2026.12.20-grab1 — Grab3D CC0 两模型主角/队友

Hao 附件 Westland.zip: cyberpunk-character-optimized.glb
(13498 三角) 主角 / hooded-rogue-optimized.glb (13500 三角)
队友, CC0 AI-assisted (license 在 assets/models/grab3d/),
24 骨无指骨静态手掌, 匪徒/NPC 保持 rocket3 对应。
适配仅 visual_adapter: Mixamo 骨名映射 (游戏左=解剖右),
cm 骨架单位换算, 手终端校准指尖朝握把掌心贴合 (手不反,
正/侧/背+手部近景 screenshots/newmodels-contact.png,
握持 screenshots/grab3d-contact2.png), 臂段拉长 16% 补偿
臂长不足够不到握把。48 招/判定/操作/建筑未动。
验证 Xvfb: fencing exit=0 正式战斗 101 帧+回归+重生;
grip-audit failures=9 (掌距 3.3-7.6cm 超标, 静态手掌无
指骨不能卷握, 如实标注; 待机掌心朝大腿/击剑后手 pass)。
托管包 export/hosting-grab1 替换同一 slug 不重新 share;
增量包 westland-increment-grab1.zip 解压到项目根目录。
已知: 手掌静态开合不能, iPad 真机未测不宣称流畅。

## v2026.12.20-rocket3 — #10 手指轴/固定外观收尾, 人物冻结

执行 Issue #10 最新评论 (7891070342) 一次性收尾, 禁重新建模/
圆柱人物/改战斗: 固定外观 主角 Male_Adult_18 兜帽男 / 队友
Female_Adult_04 夹克长靴女 / 匪徒 Male_Adult_04 深色夹克,
其他 NPC 职业保持 (商贩平民女/守卫军人女/工人/医生/平民),
军警仅罕见旧文明遗迹精锐储备。势力旗贴改按 team/faction
派发 (legion 蓝/barbarian 红/town 无), 不再按 body_type。
手指逐关节缓存 rest 局部 flex_axis: 四指 cross(指段方向,
掌心法线-手骨局部Y) 正角卷向掌心, 拇指单独对掌
cross(拇指段, 指向食指根), 末节用前一段方向;
pose=rest_local_q*Quaternion(flex_axis,curl), 取消统一 UP 轴
盲乘左右符号。实测 index 根轴 (0,0.002,-1.000) 与审查
[0,0,-1] 一致, 每人缓存 28 关节。
验证 (Xvfb 软件渲染): --grip-audit-demo failures=2 既存
(单手剑右掌距 3.2cm/剑盾 4.0cm, 其余六武器/双匕转刀/
虎口/待机掌心朝大腿 pass); --fencing-demo exit=0 正式
自动战斗 101 帧+五武器回归+死亡重生, 48 招时钟未改。
截图 screenshots/rocket3-grip-contact.png, GIF
screenshots/rocket3-combat.gif。托管包 export/hosting-rocket3
(pck 47,643,368 字节, 12 分片重组校验一致) 替换 slug
kuang-ye-yu-jin-godotxiao-yang, 公开链接不重新 share;
本轮无新二进制资产, 无增量包。已知: 单手剑/剑盾掌距既存
超标, 现代服装非最终废土美术, iPad 真机未测不宣称流畅。
人物开发冻结, 下一步转游戏系统/NPC 社会/势力/剧情。

## v2026.12.20-rocket2 — Rocketbox 9 模型批量身份对应

Hao「批量看看 注意角色的对应性」: 9 个现成模型全部上场,
身份/性别对号入座 (真不同模型, 非换贴图/换色):
主角 Police_Male_02 (男警) / 队友 Police_Female_01 (女警) /
匪徒高手 Military_Male_01 (军人男) / 匪徒新手 Male_Adult_18
(平民男) / 商贩 Female_Adult_04 (平民女) / 守卫
Military_Female_01 (军人女) / 工人 Construction_Male_01
(建筑工) / 医生 Medical_Male_01 / 平民 Male_Adult_04。
城镇生活 NPC 3->5 人 (新增医生/平民作息往返)。
势力辨识: 蓝环+蓝旗贴=军团 (主角/队友), 红环+红旗贴=
蛮族 (匪徒), 琥珀环=城镇中立; 武器/盾独立挂载不变,
整套外观随模型切换, 动作共用同一权威姿态链 (48 招/判定/
操作/建筑未动, 不按角色分别开发动作)。远 NPC (>18m)
姿态/蒙皮每 3 帧更新降频。Rocketbox 贴图导入改有损
(quality 0.85) 控包体: 9 模型贴图 ctex 合计约 3.8MB,
pck 44.8->47.6MB。
验证 (Xvfb 软件渲染): --rocket-all-demo 9 人同框
screenshots/rocket_all9.png + rocket_all9_top.png (身份标签),
日志逐人 model= 对应无误; --fencing-demo exit=0 正式自动
战斗 102 帧 + 五武器回归 + 死亡点击重生, 48 招未改。
已知: 现代制服非最终废土美术, 腕/踝贴合逊于旧定制骨长
模型, iPad 真机未测不宣称流畅。
托管包 export/hosting-rocket2 (pck 47,640,360 字节, 12 分片
重组校验一致, 下载约 76.6MB) 替换 slug
kuang-ye-yu-jin-godotxiao-yang, 公开链接不重新 share;
二进制增量包 westland-increment-rocket2a.zip (21.7MB,
女警/军人男女/医生) + rocket2b.zip (22.8MB, 建筑工/平民
男女/男警贴图设置), 解压到项目根目录。
下一步: 转玩法/NPC 社会/势力/剧情, 不再打磨人物。

## v2026.12.20-rocket1 — Rocketbox 现成模型主角 (Police_Male_02)

Hao 附件 Westland_Rocketbox 角色资产包解压确认 9 个 GLB:
Police_Male_02 / Police_Female_01 / Military_Male_01 /
Military_Female_01 / Male_Adult_04 / Male_Adult_18 /
Female_Adult_04 / Medical_Male_01 / Construction_Male_01
(Microsoft Rocketbox MIT, LICENSE/CREDITS 在 assets/models/rocketbox/)。
停止自行重建人体/服装: 主角默认加载实际路径
res://assets/models/rocketbox/Police_Male_02.glb (9787 三角,
源材质/贴图/UV/蒙皮原样, 不套旧 atlas 覆盖), 仅 visual_adapter
做 Bip01 骨名映射 (游戏左 -X=解剖 R, 游戏右 +X=解剖 L 与旧
hand-1/hand1 空间一致)、中间骨 (Clavicle/Neck/Spine1) 父级基
推导、手终端校准 (指骨局部 +X=手指方向) 与指骨 rest 叠加卷曲、
髋降 2cm 补腿长差。main.gd/48 招/判定/操作/Buildings1 未动;
--v4-body/--v3-body/--legacy-body 回退旧主角。未用 8 模型
export 排除减包体, 验收后再逐个扩 NPC/势力。
验证 (Xvfb 软件渲染): --idle-demo 正式视角待机/走跑/拔刀自动
战斗/收刀, ik 腕 13.1mm/踝 19.6mm/鞋底 -12..+2mm;
--grip-audit-demo failures=2 为既存 (单手剑右掌距 3.2cm/
剑盾 4.0cm, 其余六武器/双匕转刀/击剑后手 pass)。
截图 screenshots/rocket_police_contact.png (正/侧/背/俯, 主角
为最左战术警察) + rocket_police_combat.png (击剑对峙)。
已知: 腕/踝贴合逊于旧定制骨长模型 (骨段长差), 现代战术装
非最终废土美术, iPad 真机未测不宣称流畅。
托管包 export/hosting-rocket1 (pck 44.8MB, 12 分片重组校验
一致) 替换 slug kuang-ye-yu-jin-godotxiao-yang, 公开链接不
重新 share; 二进制增量包 westland-increment-rocket1.zip
(<=25MB, 解压到项目根目录, 含 Police_Male_02 及导入贴图/许可)。
下一步: Hao 验收主角后转玩法/NPC 社会/势力/剧情, 不再打磨人物。

## v2026.12.20-clothingrebuild1 — Character V3 Clothing Rebuild (独立服装)

Polish1 美术验收不通过后按 Hao 细则重做: 停用人体表面挤出服装,
改用 MakeHuman 官方 CC0 系统资产包 (makehuman_system_assets_cc0.zip
sha256 b542127a..., 每件 .mhclo/.mhmat 头注明 CC0) 真实独立网格:
male_casualsuit02 长袖上衣+长裤 / shoes03 完整黑靴 / short04 短发 /
young_asian_male 皮肤。tools/rebuild_clothing_v3.py: 服装顶点位置=
.mhclo 三个原始 hm08 人体顶点 (asian/caucasian-male-young 各 0.5
同锁定人体) 重心混合 + mhclo offset 按 x/y/z_scale 参考距缩放;
权重=同一重心混合原始人体权重转现有 45 骨; 再经与锁定人体相同
逐骨 rest 重定向进游戏姿态。禁止索引直套减面人体、禁加厚、禁缩
人体: 骨架节点/IBM 与 Polish1 逐项一致 (脚本校验), 皮肤位置未动。
body masking: suit+boots 的 mhclo delete_verts 转移到减面皮肤
(最近原始顶点) + 几何距离/肩缝补充, 遮挡面组独立 "Skin masked"
761 三角装备状态隐藏, --show-masked-body 可恢复。第一阶段只有
短发+长袖+长裤+完整靴, 无盔甲/背包/围巾/绑带装饰, 只一名角色,
main.gd/48 招/判定/操作/Buildings1 未动, 旧模型保留回退
(backup/pre-clothing-rebuild-2026-12-20/)。
总三角 9996 -> 9097 (<=10000): 可见皮肤 2273 + 遮挡 761 +
服装 3274 + 靴 1748 + 发 801 + 眼 240。贴图 1024: 服装自带
diffuse/normal/AO 派生 (去橙色 logo/条纹, 低饱和灰褐旧布),
靴皮革, 发 alpha-scissor, 真皮肤 diffuse (不再叠顶点色)。
源数据: MH_DIR=/tmp/mh (base.obj 8e761e66.../default_weights.mhw
0f3641d6.../双 target), MH_SYS=/tmp/mhassets/sys (系统包解压);
改 GLB 后 godot --headless --import。

验证 (Xvfb 软件渲染 960x540, 0 脚本错误): --idle-demo fail=0
(呼吸/走跑/拔刀战斗收刀, ik 腕 3.7mm/踝 10.5mm/鞋底 -10..-3mm);
--fencing-demo exit=0 正式自动战斗 101 帧; --p0-demo 20 次死亡
重生 failures=0; --buildings-demo failures=0; --grip-audit-demo
failures=2 (单手剑右掌距 3.8cm/剑盾 2.8cm 既存, 六武器/双匕转刀/
大剑握持其余 pass)。同 demo/光照/机位新旧对比
screenshots/clothingrebuild-compare.png (正/侧/背/俯, 头皮肩背
小腿无露肤), 战斗 GIF screenshots/clothingrebuild-combat.gif
(51 帧正式自动战斗)。已知: 肩缝极端姿态仍可能小肤斑, 脸低模,
手部近景偏白, 单手剑/剑盾掌距既存超标, iPad 真机未测不宣称流畅。
托管包 export/hosting-clothingrebuild (pck 41.2MB, 12 分片重组
校验一致) 替换 slug kuang-ye-yu-jin-godotxiao-yang, 公开链接不
重新 share; 二进制增量包 westland-increment-clothingrebuild.zip
(<=25MB, 解压到项目根目录)。

## v2026.12.20-charv3polish1 — Character V3 Polish (锁定人体局部增量)

基础技术验收通过后锁定人体不重建: 骨架 45 骨/IBM/原 16 网格权重/
UV/索引与 charv3fix 逐项一致 (脚本校验), 总三角 9258 -> 9996
(<=10000), main.gd/48 招判定/建筑/操作未动。tools/polish_character_v3.py
在锁定 GLB 上局部编辑 (重跑前先恢复 backup/pre-charv3polish-2026-12-20/
的 GLB, 脚本有防重复守卫), 改 GLB 后 godot --headless --import。

1. 平滑法线: 全部件面积加权+重合顶点焊接+折痕角阈值 (皮肤/服装/
   发 180 度全平滑, 甲片/盔/靴 55 度), 皮肤/服装轻 Taubin 平滑
   (脸/手/脚锁定) 减低模切面; 服装法线强度 0.85->0.42, 甲/皮革
   0.85->0.58 减碎光。
2. 肩甲缩小: 顶高 1.536->1.497, 外缘 0.278->0.257, 下沉 14mm;
   服装肩部去膨/领口降低内收, 消耸肩膨胀轮廓。
3. 穿插修复: 胸甲顶边下移 12mm 离颈, 护臂肘端收紧, 服装肘部内收,
   覆盖区皮肤颈/肩/肘/背腰/胸前再内缩 4-10mm。
4. 拇指对掌: 拇指权重顶点绕指根旋转 (尖端 x 0.281->0.257,
   向下向前沿食指), adapter 指姿握紧/放松对掌角加大; 握持审计
   与锁定版一致。
5. 真实贴图: 皮肤改 CC0 皮革 (Poly Haven fabric_leather_01 已处理
   leather_*) 毛孔结构派生 (近白低对比, 肤色仍走顶点色), 旧布/
   皮革/磨损金属沿用 CC0 fabric/leather/painted_metal, 程序化噪声
   皮肤贴图退役。服装改暖灰褐旧布色。
6. 废土生存者细节 (+738 三角, 单骨刚性权重): 围巾环/斜挎胸带+
   钢扣/腰包/背部铺盖卷/前臂绑带/腕套/小腿绑腿/护膝/大腿补丁;
   皮带/绑带贴图 CC0 皮革/布料派生+缝线/补丁绘制
   (assets/pbr/charv3/strap|wrap_*, ORM 无损 PNG, 其余 JPG)。

验证 (Xvfb 软件渲染 960x540, 0 脚本错误): --idle-demo fail=0;
--grip-audit-demo failures=2 (单手剑右掌距 3.8cm/剑盾 2.8cm 既存,
其余六武器/转刀/击剑后手/待机掌心朝腿 pass; 个别轮次软件渲染
时序抖动出现额外 fail, 复跑恢复); --fencing-demo exit=0 正式自动
战斗 101 帧; --p0-demo 20 次死亡重生 failures=0; --buildings-demo
failures=0。对比图 screenshots/charv3polish-compare.png (同 demo/
光照/机位新旧), 战斗 GIF screenshots/charv3polish-combat.gif。
已知: 肩部极端姿态仍有小块皮肤斑, 脸仍低模, 单手剑/剑盾掌距
既存超标, iPad 真机未测不宣称流畅。托管包 export/hosting-charv3polish
(pck 39.1MB, 12 分片重组校验一致) 替换 slug
kuang-ye-yu-jin-godotxiao-yang, 公开链接不重新 share; 二进制增量包
westland-increment-charv3polish.zip (<=25MB, 解压到项目根目录)。

## v2026.12.20-charv3fix1 — Character V3 六项定点修复 (Issue #8 审查)

按 Issue #8 最新独立审查修复, 保留 V3 基础不推倒, 总三角 9380 -> 9258
(不增面): 人体 4796->4390, 服装 1480->1952, 头盔 328->570, 眼
384->240, 发 430->324, 其余装备微调。main.gd/48 招判定/建筑未动,
仅 tools/make_character_v3.py + visual_adapter 服装亮度 (0.52->0.68)。

1. UV 接缝: 按 (位置,UV) 拆分面角顶点保留原始 UV 岛, QEM 增加
   UV 距离惩罚禁止跨岛塌缩, 重合顶点法线焊接; 皮肤贴图降对比/
   法线强度 (平铺环绕不变)。checker 正侧背/脸连续无拉伸条纹,
   UV 密度 sqrt(uv/3d) 中位 0.63, p10-p90 0.40-1.14 (MH 原始分布)。
2. 皮肤穿模: 衣甲/发覆盖区皮肤内缩 20mm (肩/膝/脊柱接缝加深,
   边界平滑, 生成器内可逆遮罩), 袖口/护臂/裤腿/靴筒覆盖重叠,
   服装与胸甲权重 head->chest 防姿态分离, 壳减面边界+高曲率保护。
3. 肩甲轮廓: 偏移 20->17mm, 边缘羽化收边贴合三角肌, 服装偏移
   23->16mm 去膨。
4. 脸部精度: 面数从眼球/发/靴挪给脸手重要性减面, 眼窝加深/
   眉骨/鼻/唇微雕 (不加面), 眼球缩小后移虹膜收小。
5. 拇指: 基节拉伸 1.94->1.45, 权重平滑旋转对掌 (尖向下前沿
   食指), 不再横伸/前伸。
6. 头盔结构: 参数化实体盔取代贴头壳 — 厚穹顶+内衬+盔檐前峰+
   侧/颈护片+下颌带+中央脊, 绕序向外 (背面剔除正确)。

源数据: MakeHuman CC0 (github makehumancommunity/makehuman master:
data/3dobjs/base.obj sha256 8e761e66..., data/rigs/default_weights.mhw
0f3641d6..., data/targets/macrodetails/{asian,caucasian}-male-young.target),
放 MH_DIR (默认 /tmp/mh) 后 python3 tools/make_character_v3.py;
改 GLB 后必须 godot --headless --import 再跑 (否则用旧导入缓存)。

验证 (Xvfb 软件渲染, 强制 import 后, 0 脚本错误): --idle-demo
fail=0; --fencing-demo exit=0; --buildings-demo failures=0;
--p0-demo 20 次死亡重生 failures=0; --grip-audit-demo failures=2
(单手剑右掌距 3.9cm/剑盾 2.8cm, 既存; 长矛左手 4.7->0.9cm 转
pass, 双匕转刀 pass)。截图 screenshots/charv3fix-contact.png
(正式正侧背俯视+大剑/单手剑/双匕/长矛+脸肩手盔近景+UV checker,
近景为 bind 软件渲染已标注), GIF screenshots/charv3fix-motion.gif
(待机呼吸/跑/战斗/击剑/转刀帧)。已知: 极端双匕姿态背/腰仍有
小块皮肤斑, bind 拇指仍偏突出, 脸仍低模, iPad 真机未测不宣称
流畅。托管包 export/hosting-charv3fix (pck 36.8MB, 12 分片重组
校验一致) 待替换 slug kuang-ye-yu-jin-godotxiao-yang, 公开链接
不重新 share; 二进制增量包 westland-increment-charv3fix.zip
(<=25MB, 解压到项目根目录) 单独交付并附 SHA256。

## v2026.12.20-charv3 — Character V3 成年男性样板 (MakeHuman CC0, 未托管)

数据源 MPFB/MakeHuman CC0 (hm08 base.obj + asian/caucasian-male-young
target 各 0.5 + default_weights.mhw, 文件头 CC0); 无 Blender 环境,
tools/make_character_v3.py 纯 Python/numpy 等价管线: 权重映射到现有
骨名 (finger1=拇指, MH .L->游戏侧 1), 逐骨帧重定向 MH rest pose
(臂斜下前伸/宽站姿) -> 游戏 rest (臂下垂掌心朝大腿, 指根/腕/踝与
现有骨架同名同位同 IBM, 48 招判定/时钟/操作未动, main.gd 未改),
QEM 减面 (脸/手重要性保护), 人体区域偏移挤出轻型废土装备
(布衣裤/胸甲/肩甲/护臂/胫甲/靴/腰带/发型/盔壳, 双层实体化+边缘,
权重取人体), 皮肤 MH 原始 UV + 程序化 skin_v3male 1024 PBR
(diffuse/normal/ORM), 眼球独立网格, 装备沿用现有 CC0 PBR 与
adapter 材质/显隐名。仅玩家默认 v3male 轻装露脸发, enemy/npc
保持旧体型, 旧 Body_*.glb 保留; --legacy-body 回退旧男体,
--legacy-visual 回退旧程序化身体。Buildings1 建筑保留。
总三角面 9380 (人体 4796 + 装备/发/眼 4584), 身高约 1.72m。

验证 (Xvfb 软件渲染, 0 脚本错误): --idle-demo fail=0 (呼吸/走跑/
拔刀战斗收刀, ik_v3male 腕误差 3.7mm/踝 10.5mm/鞋底估计
-10..-3mm 与旧体型同量级); --grip-audit-demo 六武器掌-柄轴距
右 太刀1.3/双手剑1.3/单手剑3.8/剑盾2.8/匕首1.1/长矛0.0cm,
左 0.3/1.3/0.0/4.7cm, 盾握1.5cm, 双匕转刀手指松开重握 pass,
单手剑后手/击剑架势 pass; 失败 2 项 (单手剑/剑盾右手掌距)
与 --legacy-body 旧体型完全一致为既存问题。--fencing-demo
exit=0; --p0-demo 20 次死亡重生 failures=0; --buildings-demo
failures=0。截图 screenshots/charv3-contact.png (正侧背俯视+
脸手近景+握持/战斗), GIF screenshots/charv3-idle-combat.gif。
已知缺陷: 肩部偏膨、肘/胫局部皮肤戳出装备小斑、盔壳偏贴头、
拇指 bind 姿偏前伸、脸部低模眼窝浅; iPad 真机未测不宣称流畅。
托管包 export/hosting-charv3 (内嵌分片, pck 37.2MB) 已备未托管,
等 Hao 看图点头; 二进制增量包见 your_files。

## v2026.12.20-buildings1 — Issue #8 建筑整改三栋样板 + Issue #10 握持/转刀

贴图审计 (assets/tex 140 文件, 代码引用 87): 完整立面参考图
fac_clinic/tavern/home_a/home_b/inn/pawn/weaponshop 未被代码引用,
未用作建筑; 发现并清除建筑类整图误绑 9 处: 背景房招牌图/屋顶
空调水箱太阳能风管天线抠图、摊位整图、城门集装箱整图、战术掩体
与小巷残墙废墟抠图、外围废墟大图、岗亭整图, 全部改真实几何;
盾面整图圆盘改几何辐条。GLB 内嵌图仅混凝土/沥青材质, 运行时
已重绑独立 PBR 不采样。非建筑抠图 (车辆/家具/树木/NPC 立绘等)
本轮未动, 不宣称全游戏清除。

建筑: 模块化几何系统 (分段墙体真实门窗洞口+墙厚/窗框玻璃窗台/
雨棚阳台栏杆楼梯管道水箱空调天线太阳能招牌霓虹边条), 按材质
类别静态合并, 世界尺度三面投影 UV (3.2m/贴图) 防拉伸, 沿用
assets/pbr CC0 体系 (concrete/concrete_layers/painted_metal/
rusty_metal/shutter_rust/bare_steel/wood/fabric + 玻璃/霓虹
emissive 独立几何+局部光)。三栋整合正式城镇, 中央战斗区开阔,
保留碰撞/遮挡渐隐/分层导航:
- 义体诊所: 双开门+青色橱窗+铁栅窗, 二层退台露台, 金属雨棚,
  青十字霓虹, 屋顶水箱/空调/太阳能/天线, 外置管道。
- 酒馆: 石基+木构二层挑出门廊柱, 双坡锈蚀屋顶+烟囱, 木构架
  斜撑, 阳台+布雨棚+悬挂圆招, 外楼梯, 暖光灯笼, 酒桶桌椅。
- 居民楼 (余烬楼): 三层错层退台+楼梯塔扩建, 双阳台错位, 晾衣,
  多空调/管道, 屋顶水箱/太阳能/天线, 暖/暗/帘/栅/板封窗混排。
三栋合计 draw call 40 (13/14/13), 三角面 40796; 战斗机位总
draw call 356。软件渲染 FPS 不代表 iPad 真机, 真机未测。

武器/握持 (Issue #10): 逐武器握点偏移 (太刀/双手剑靠护手,
匕首靠柄尾), 逐武器指节弯曲 (单手剑食指伸直贴护手/匕首卷紧/
长矛略松), 武器细节补件 (镡上铜套/目贯/笼手/矛套筒环/护手
端珠等几何), 双手 CCD 16 迭代, 长矛前手握点收到可达区,
旋前角最短弧插值防跨±π腕翻转。匕首转刀重做: 手腕带动+手指
松开拨动再重握, 刀贴掌不悬空自转 (最大离掌 0.6cm, 腕转
0.49rad, 指握 0.34→1.00)。
掌-柄轴距实测 (适配层腕骨估计): 右手 太刀1.3/双手剑1.3/
单手剑3.8/剑盾2.8/匕首1.1/长矛0.0 cm; 左手 太刀0.3/
双手剑1.3/匕首0.0/长矛4.7 cm; 盾握 1.5cm。单手剑/剑盾右手
与长矛左手未达 1-2cm (模型臂长/伸展姿态限制), 已知未解决。

测试 (软件渲染): --buildings-demo 全过 (遮挡渐隐 alpha .22/
三栋碰撞推出/三门导航路径/室内阻挡/真实自动战斗 hp215→175);
--grip-audit-demo 17/20 过 (3 项掌距超标见上, 待机掌心朝腿/
击剑后手后下方/转刀/过渡无腕翻转过); --idle-demo fail=0;
--fencing-demo 六武器出招过; --nav-demo failures=0; 脚本错误 0。48 招判定/时钟未改。
截图 screenshots/buildings_*.png (正式/近景/三栋/同机位灰模/
遮挡/战斗), grip_audit_*.png, dagger_twirl.gif,
buildings_combat.gif, 均亲眼核对。

已知/下一步: 其余背景房/GLB 建筑未重建 (验收三栋后再批量);
非建筑抠图待逐类几何化; 掌距 3 项超标待臂长/姿态专项;
iPad 真机 FPS/触屏/亮度未测不宣称流畅。Issue #8/#10 保持开放。

## v2026.12.20-body2 — Issue #10 手指握持 + 武器分件 (含 body1)

- 手部: 三体型 GLB 新增手指骨 (四指3节+拇指2节, 双手28骨), 扁掌/
  大小鱼际/虎口/指根丘/指甲/指间负空间独立 Hand 部件; 适配层按
  draw_k+武器驱动放松半屈/单手握剑/双手握柄/盾握持/左匕, 拔收刀
  平滑过渡, 拇指对掌收合。左手握点修正落入可用柄区 (太刀 -0.105,
  双手剑 -0.12, 旧 -0.17/-0.20 落出柄尾悬空), 大剑柄加长+配重盘。
- 武器: 六武器全部取消整图 alpha 海报贴片; 按刃/护手配重/柄/缨
  分件网格, 分别 bare_steel/brass钢/leather/fabric PBR 各自 UV。
- 测试: --idle-demo 27/27 PASS (含大剑双手近景正侧背俯截图
  grip_great_*.png, 接触表 body-grip-contact.png); --fencing-demo
  PASS 六武器出招伤害, 腕误差峰值 .205m (旧 .404, Issue #5 继续)。
  48 招判定/时钟未改。软件渲染不代表真机。
- 托管 export/hosting-body2, GitHub 同步, 二进制增量包单独交付。

## v2026.12.20-body1 — 独立人体/脸部模型 + IK 坐标空间根修

Hao: Idle1 方向保留; 先修不同体型骨骼 IK 坐标空间, 再做真正独立
写实人体/脸部/皮肤 UV, 不再同模型变形; 优先女性辨识度/比例/面部;
验六武器握持与脚底接地; 48 招逻辑不变。托管上传默认允许直接做。

修改内容:
- IK 坐标空间根因: 权威目标在 fighter 空间直喂骨骼空间 _ik, 再叠
  非均匀 inst.scale (女 0.97/0.965, 强壮 1.03/1.015) => 腕/脚贴合
  随体型系统性偏移; 髋抬 +2cm 使髋-踝距超腿长和 .84 致脚 IK 钳制
  差 3cm。修复: 世界点先变换骨骼空间 (_to_skel_pos) 再解 IK, 髋偏移
  经相对基变换, 去髋抬, inst 不再缩放。
- 三套独立 GLB (tools/make_bodies.py 生成 Body_male/female/strong):
  各自关节 rest (肩宽 .37/.43/.49, 髋宽/截面 profile/四肢半径不同),
  各自脸部拓扑参数 (女窄下颌/大眼/拱眉/丰唇/长发侧锁, 强壮宽颌/
  粗眉/莫西干+须, 标准男短发), 鼻/唇/耳/眼球虹膜瞳孔睫毛眉毛几何,
  手掌手指拇指。仅骨名层级与骨段长 (.30/.27/.42/.42) 共享保 48 招
  权威姿态链; morph 代码已删除, 不再同模型变形。
- 皮肤 PBR (tools/make_skin.py, assets/pbr/skin/): 每体型 diffuse
  (近白肤质变化, 肤色/唇色走顶点色不双重压暗) + normal + ORM
  (R=AO G=rough B=metal=0), 圆柱 UV 脸部正面居中 u=0.5。
- 甲片改 painted_metal/leather 真 PBR 直贴 (旧 atlas UV 界为旧战士
  部件, 新模型采样偏绿); 默认套装女轻装露脸发/强壮重甲/男标准甲。

测试 (软件渲染, 不代表真机):
- --idle-demo 27/27 PASS (新增逐体型 IK 断言): 腕误差男 .0040/
  女 .0050/强壮 .0031 m, 脚踝误差约 .010 m, 鞋底 y [-.012,-.003]
  接地; Idle1 待机/呼吸/重心/碰撞/遮挡/夜晚断言全过, draw call 401。
- --fencing-demo PASS: 六武器 (单手剑击剑链 + 太刀/双手剑/剑盾/
  双匕/长矛回归) 均出招造成伤害, 复活/头朝向正常, 48 招未改。
  已知极端招式腕误差峰值 .404m (Issue #5 旧项, 平均 .113m)。
- 亲眼核对 screenshots/body_female_face.png, body_strong_face.png,
  idle_front/side/back/top, idle-demo.gif 连续演示。
- Web 导出 export/web-body1 pck 35213968, 托管包 export/hosting-body1
  (12 分片重组校验一致), 下载约 59.6MB。

已知: 程序化生成人体非手工雕刻, 面部真实感为样板级; iPad 真机
FPS/手感/亮度未测不宣称流畅; 极端招式握持峰值误差待 #5 继续。
下一步: Hao 真机验收女性辨识度/面部; 通过后批量发型装备变体。

## v2026.12.20-idle1 — Issue #9 Idle 重做 + 碰撞/遮挡/地面/夜晚 + 人物系统三样板 (P0-P2)

Hao 已选择「托管并上传 GitHub」: 托管包 export/hosting-idle1/ 已就绪
(同 slug kuang-ye-yu-jin-godotxiao-yang 原样替换, 公开链接不重新 share;
托管审计结果待补), 文本同步 GitHub qqyoucan/westland 本轮提交,
字体子集二进制走增量包 (连接器推不了二进制)。Issue #9 已回评,
不关闭, 等 Hao 真机验收。
正式玩法基准不变: 点击移动/点敌人自动战斗/48 招判定伤害时钟未改,
战斗姿态符号未改 (战斗分支恢复旧默认再进架势), 无摇杆。

修改内容:
- Idle 重做 (scripts/main.gd _idle_pose + visual_adapter 胸廓呼吸):
  放松外展 alz -0.13~-0.22 / arz +0.13~+0.22 (个体 sway_seed 哈希
  左右不对称), 肘屈 9.5-13.5°, 腕中性, 掌心朝腿 (前臂旋前 1.22,
  持械回中性不转握柄), 双手垂大腿外侧。3.4-4.8s 呼吸 (吸快呼慢):
  胸骨/脊柱骨骼缩放扩胸 (只扩胸不缩放整人), 肩随动约 1°, 胸廓
  俯仰约 1°, 头颈反向平衡, 髋高仅 ±3.5mm 非整人弹跳。骨盆重心
  转移 1.6cm + 躯干反向倾, 每 5.5-10.5s 承重腿转换 + 轻看方向
  (±0.31rad), 非承重脚小调整步经落脚 IK (支撑脚钉死无漂移)。
  sway_seed 错开多人节奏不同步。
- 状态过渡视觉层: idle/move/combat 切换 0.28s smoothstep 混合
  (attack/react/guard 预摆立即取消, 打击时钟同步优先), 纯视觉。
- 收刀走跑摆臂符号排查: 旧 alz=+0.14/arz=-0.14 内收横扫中线翻为
  外展 ∓0.16 + 掌心朝腿; 摆幅/肘屈/前倾按速度缩放 (走路小摆,
  4.3m/s 奔跑与旧版一致)。保留未改: 双手武器跑动双手收向握柄、
  剑盾持盾跑动盾护身前 (战斗 carry 姿态), 双匕本已外展。
- 建筑碰撞补漏: 生活 NPC 纳入碰撞推挤 (此前完全没走), 补树干/
  散布木桶货箱/摊位侧货箱油桶/房前货箱油桶碰撞体, 推挤半径
  0.35->0.37 两遍收墙角。
- 遮挡渐隐重做: 相机->任一角色胸口线段穿遮挡盒才渐隐到 0.22
  (旧: 只查玩家球判定 0.30), 20Hz, OBB slab 判定; 摊位/残墙改
  独立合并注册遮挡体 (此前并入全局批可掩盖角色); 抠图材质渐隐
  临时关 scissor, emission/招牌同步淡。
- 地面边界柔化: 6 块分区地面 quad 换顶点 alpha 渐隐网格 (过渡带
  约 1.8m + 正弦扰动破直边), 尺寸略放大交叠。
- 夜晚蓝调霓虹 HAZY: 天顶/地平线/雾/环境光改蓝调抬升 (环境光
  夜 1.65 能量), 月光 0.95 蓝, 夜曝光 1.14/对比 0.98/饱和 0.80,
  glow 夜 intensity 0.62/strength 1.05/bloom 0.18; 霓虹灯/摊位灯/
  GLB 内嵌灯随夜幕增强, 每摊位新增同色动态灯, 城门粉色灯带+
  粉/青竖招+动态灯, 窗光/霓虹材质 emission 随夜幕过辉光阈值。
  地面 tint 蓝灰提亮防死黑。
- P1 人物三体型 (visual_adapter): 标准男/标准女/强壮男同一骨骼
  连续蒙皮, 顶点 morph 按 rest 高度带塑形 (女: 窄肩-10% 细腰
  -15% 宽髋+7% 胸部隆起四肢纤细; 强壮: 宽肩厚胸+13% 粗臂
  腰髋腿+9%), 身高 scale 女 0.965/强壮 1.015。权重/UV 不动,
  肩肘膝变形连续; 装备件同 morph 贴合防穿模拉伸。玩家=标准男,
  队友=标准女, 敌人=强壮男, 生活 NPC 三体型轮换。
- P2 模块化装备: set_equipment(0 标准甲/1 轻装/2 重甲) 部件显隐
  +材质类别 (非换色): 轻装去盔露发型 (女长发马尾/男短发/强壮
  莫西干胡须) 去肩甲胸甲皮靴皮臂甲; 重甲全甲钢材质。部件
  UV/atlas PBR 不变。

测试 (软件渲染, 不代表真机帧率):
- --idle-demo 18/18 PASS: settled 待机左腕 x<=-0.283 右腕 x>=0.294
  (大腿外侧不穿甲), alz [-0.217,-0.131] arz [0.143,0.189],
  肘 [9.9,11.8]°, 髋高范围 0.015 (非弹跳), 呼吸全周期,
  重心转移 0.016m, 轻看 0.30rad, 支撑脚漂移 ~0, 收刀跑腕不横扫
  中线且外展符号正确, 拔刀完成/战斗出招/脱战收刀, 建筑穿模
  violations=0, 摊位遮挡渐隐生效, 正式视角 13.5s 时间线 71 帧。
- --fencing-demo 回归 PASS: 六武器均出招 (单手剑击剑动作链完整),
  48 招判定未破。
- 亲眼核对: 正/侧/背/俯接触表手垂大腿外侧掌心朝腿不僵硬,
  三体型+三套装剪影可辨, 遮挡渐隐人可见, 地面无硬边,
  黄昏 vs 深夜同机位蓝调不死黑霓虹泛射。
- 产物: screenshots/idle-demo.gif (71 帧 13.5s 多人待机+收刀跑+
  拔刀自动战斗+脱战收刀), idle-contact.png, night-compare.png。

字体: idle1 未新增渲染中文; 顺手补旧缺字「贩」(商贩) 重做
assets/font_subset.ttf 子集 (Noto Sans CJK HK, 覆盖全部脚本字符,
无 tofu), 二进制增量包单独交付。

已知问题:
- 演示脱战为编排 (敌人北撤+玩家跑回), 真实撤离需拉开距离。
- iPad 真机 FPS/手感/亮度未测 (软件渲染约 3-5 FPS, draw call
  约 400-470), 不宣称流畅; 三体型 morph 为程序化塑形样板,
  非独立建模, 女体型在正式俯视距离差异偏含蓄。
- 剑盾持盾跑动/双手武器跑动内收为有意 carry 姿态保留。

下一步: Hao iPad 真机验收 (FPS/手感/亮度/女体型俯视辨识度);
三样板验收后再批量扩装备/发型; 脱战真实撤离编排待后续。

## v2026.12.20-nav1 — 分层 navmesh/楼梯屋顶通行/raycast 落点 (Issue #1) + 删双塔

未托管未推 GitHub (先截图/GIF 给 Hao 确认, 是否上传由 Hao 当次选择)。
正式玩法基准不变: 点击移动/点敌人自动战斗/48 招判定伤害时钟未改,
无摇杆。仅新增跨层规则: 高度差 >1.1m 不出招 (够不着), 跨层沿
nav 路径追击/走位。

修改内容:
- 分层 navmesh (scripts/main.gd 分层导航段): 6 层可走面各自栅格化
  (地面 3641 / 楼梯1 52 / 露台 46 / 楼梯2 52 / 天桥 36 / 屋顶 178
  自由节点), 层间只经 5 个 portal (楼梯口/天桥口) 连接, A* 寻路 +
  视线拉直 (跨高差/两楼梯间不斜切, 保留楼梯中线与露台落点)。
  路线: 地面 -> 左栋现成外楼梯 -> 露台 (y2.85) -> 新增外挂楼梯
  (模块 Stair_3m_Rise, 露台南侧) -> 天桥 (桥面/栏杆/支柱, 新增
  几何) -> 屋顶 (y5.7) -> 原路返回。楼梯减速 0.52, 双脚各贴
  支撑面高度, 支撑判定/边缘下落/防卡死/掉层重寻路齐全。
- 点击改物理 raycast 真落点: StaticBody3D 简化碰撞体 (layer 2,
  可走面 6 + 墙体 47), 点地面/楼梯/露台/屋顶去对应层, 点墙体/
  屋顶障碍按高度带吸附最近可达点 (净空 > 碰撞半径)。点敌人
  优先接战不变; raycast 未命中回退原地面平面投射。
- 建筑简化碰撞: 47 个 OBB (6 程序化房屋/6 摊位/掩体/残墙/平台/
  废墟柱/车骸/城墙/门柱/篝火/左右 GLB 楼体/走廊/屋顶障碍/支柱)
  xz 推挤, 按高度层过滤 (屋顶上不被楼体推出, 露台不穿墙),
  替代旧两栋 GLB AABB 推挤。地面可走北界放宽到城墙前 (z-11.9)。
- Hao 追加删双塔: 原版谷仓样中世纪双塔 (圆塔身/锥顶/塔影/塔灯)
  删除, 换细钢门柱 + 青色霓虹边撑门梁/「余烬市集」招牌; 塔的
  碰撞/导航引用一并清除 (只剩门柱小碰撞), 截图
  screenshots/nav_gate_no_towers.png 确认无残留。

测试结果 (Xvfb 软件渲染 960x540, --nav-demo, 软件 FPS 约 2 不代表真机):
- 自动断言 35 PASS / 0 FAIL, 退出码 0: 5 条路径 (地面->屋顶
  27.5m / 屋顶->地面 / 地面->露台 / 敌人跨层追击路径 / 地面绕
  掩体) 逐段采样断言不穿墙 (blocked=0)、全程有支撑、不跳层
  (max_sample_dy<=0.134); 6 项 raycast 落点层断言 (露台/屋顶/
  楼梯1/楼梯2/地面/右栋屋顶吸附地面); 真实点击全程实走
  点墙吸附->露台->屋顶->地面返回, 逐帧审计层高连续/不进墙
  (violations=0), 六层全 visited; 返回地面点敌人自动战斗
  回归掉血 (hp 215->约176, 多招命中格挡反击)。
- GIF screenshots/nav-traversal.gif (90 帧实走录制压缩),
  接触表 screenshots/nav-contact.png (城门无双塔/点墙/露台/
  屋顶/返回/战斗), 单图 nav_*.png。
- 回归 --real-demo 真实自动战斗跑通退出码 0, 无脚本错误
  (仅软件 GL 退出泄漏警告, 既有)。

已知问题:
- 右栋模块建筑楼梯与走廊错位且隔城墙, 屋顶/走廊不可达, 点击
  吸附城墙南侧地面 (如实标注, 未硬接假路径); 左栋为完整路线。
- 台阶平台 (东北/西北) 简化为障碍不可站; 摊位/掩体等不可攀爬。
- 敌人跨层追击已接路径跟随, 本轮以路径断言验证, 未做敌人
  上楼实录; 战斗中被挤下露台/屋顶会坠落地面 (无坠落伤害)。
- 西侧建筑群走廊窄, 点击西侧目标可能绕行较远 (navmesh 按
  障碍净空如实绕行); 生活 NPC 仍走原直线作息不走 nav。
- 真机 FPS/触摸手感未测, 不宣称流畅; 软件渲染帧时大, 低帧率
  大步切角已做支撑贴合/防卡死, 真机 60fps 步长更小。

下一步: Hao 看 GIF/接触表确认路线与删塔效果; 点头后托管试玩
回收真机手感; 后续可接右栋走廊/屋顶 (需改楼梯位置或加外挂梯)、
敌人上楼实录、台阶平台可站。

## v2026.12.20-atlas-orm1 — 角色 atlas + ORM 打包 + texel 密度统一 (任务B)

未托管未推 GitHub (父级统一推)。正式玩法基准不变: 点击移动/点敌人
自动战斗/48 招判定伤害时钟未改, 无摇杆。回退 backup/pre-atlas-orm-2026-12-20/。

模型 UV 现状 (实测 GLB, 如实标注):
- WastelandWarrior.glb 与 WastelandWarrior_uv.glb 均为 28 个蒙皮网格,
  全部带 TEXCOORD_0, 无一部位缺 UV (城镇/模块 GLB 499/163 prim
  同样全带 UV)。原版 UV 为逐部位 0..1 归一化; _uv 版 (现行) 为
  tools/make_uv_glb.py 前投影: 甲片类 norm 映射贴图子区, 服装/靴/
  腰带类世界尺度平铺 2.4 uv/m。原始密度极不统一: uv/m x 向
  胸甲 1.58 / 肩甲 4.24 / 胫甲 6.85 / 面罩 4.22 / 服装 2.4, 且
  各向异性大 (胫甲 x6.85/y2.69, 面罩 x4.22/y6.67); 前投影使侧面/
  背面 z 向塌陷拉伸 (checker 背面服装格子横向拉长即此, 非 atlas
  引入, 根治需重做展开 UV, 本轮不改 GLB)。
- 代码配件 (天线/宽檐/兜帽/背包 Box/Cylinder) 用图元原始 UV 0..1;
  Thin visor light 走源自发光材质不进 atlas。

修改内容:
- 角色 atlas (tools/make_atlas_orm.py 可复现生成): player/enemy/npc
  各一张 1024 diffuse (assets/pbr/atlas/atlas_<role>_diffuse.png,
  现有 CC0 素材按部位区域拼: paint 448x512 / helm 288x512 /
  steel 288x512 / leather 256x256 / rubber 256x512 / cloth 320x320 /
  visor 192x192, 势力 tint 烘入), normal/ORM 三角色共用同一布局
  (atlas_normal.png / atlas_orm.png, tint 不影响故不存三份)。
  visual_adapter.gd 按部位 UV 区域采样: uv1_scale/offset 把部位
  原始有界 UV 映射进 atlas 子区域 (scripts/atlas_layout.gd 生成表,
  左右件 UV 范围不同逐件算, 如 Chest plate -1/1 offset 差 0.30)。
  texture_repeat 关闭 + 子区域内缩 8px gutter 防 mip 跨区渗色。
- texel density 统一: 子区域像素 = 部位世界尺寸 x 1500 tex/m
  (钳制于区域内: 头盔 x 向 1478, 面甲 1148, 腰带 698 为仅有例外,
  腰带/腹甲/腰包现隐藏), 各向异性被子区域宽高比纠正。例:
  胸甲 uv1_scale (0.928,0.824), 肩甲 (0.346,0.606), 胫甲
  (0.214,0.544), 前臂 (0.345,0.327), 头盔 (0.415,0.538),
  面罩 (0.348,0.220), 靴 (0.507,0.610)。全表见
  assets/pbr/atlas/atlas_layout.json。
- 连续服装例外 (说明): Continuous 服装是世界尺度平铺 UV
  (u -1.38..3.72 / v 0.29..3.72), 进 atlas 区域会毁掉 repeat
  且密度崩塌, 故保留 fabric 平铺材质 + fabric_orm.png,
  uv1_scale 0.6104 = 同一 1500 tex/m 目标换算, 与 atlas 统一。
  配件布/钢采样 atlas cloth/steel 区域子块。
- ORM 打包: 11 类 assets/pbr/<cat>_orm.png (512, R=AO G=rough
  B=metal, 无损 PNG, 读回逐像素校验; 源 ao/rough/metal 为 JPG,
  PNG 只保证此后不再有损)。金属掩膜不再走 JPG: visual_adapter
  与 main.gd _pbr_mat 全部改 ORM, 通道 ao=RED / roughness=GREEN /
  metallic=BLUE (ao_texture_channel 等), 导入 compress/mode=0
  无损 + mipmap。旧 *_ao/_rough/_metal.jpg 不再被代码引用 (保留
  文件作源)。atlas_orm 源 512 放大至 1024 布局, 有效密度减半。
- checker 演示改沿用每部位自己的 uv1_scale/offset (旧版全员
  0.35 只能看原始密度差): 密度统一时棋盘格世界尺寸处处一致。
  --pbr-demo 新增肩/肘/膝 checker 近景 + atlas 肩近景机位。

测试结果 (Xvfb 软件渲染 960x540, --pbr-demo=d, wall_fps 约 1.4
不代表真机):
- 接触表 screenshots/atlas-orm-contact.png (atlas 正/侧/背三角色,
  checker 正/侧/背 + 肩/肘/膝近景, atlas 肩近景, 真实战斗,
  atlas 图面); 真实自动战斗 GIF screenshots/atlas-orm-combat.gif
  (22 帧, 正常 AI 非摆拍)。
- 战斗回归 7 秒: slash/thrust/feint/overhead/shield_bash/
  shield_whirl 多招, parry/block/counter/guard_break 触发,
  player_hp 100->58, 0 脚本错误; draw_calls 404, prims 221k
  (与 cc0pbr1 的 403-411 同量级, atlas 未增加 draw call)。
- 新增纹理: ORM 11 张 + atlas 5 张共约 9.1MB (PNG 无损代价,
  旧 JPG 掩膜约 0.9MB; 托管 pck 将相应增大, 父级统一处理)。

已知问题:
- 前投影 UV 侧/背面拉伸仍在 (checker 肩侧/背面可见), atlas
  只统一了正面密度与各向异性; 根治需重新展开 GLB UV。
- 1500 tex/m 低于旧平铺的 4000-17000 tex/m, 近景材质细节变软
  (换取统一与单图集); 服装 fabric 平铺周期由 14cm 变 68cm,
  图案尺度变大, 待 Hao 真机判断是否回调目标密度。
- NPC 背包/敌人旗布区图案仍偏粗粒; 肘部近景机位偏 torso,
  前臂在画面左侧。真机 FPS/手感未测, 不宣称流畅。

下一步: Hao 看接触表/GIF 点头后由父级托管+推 GitHub; 按反馈
调目标密度/tint; 后续 GLB 重展开 UV 根治侧面拉伸。

## v2026.12.20-cc0pbr1 — 真实 CC0 PBR 材质 + 灰绿氛围 (Issue #8)

Hao 已授权直接部署正式可玩版 (托管 slug kuang-ye-yu-jin-godotxiao-yang),
原版 main.tscn 点击移动/点敌人自动战斗/48 招判定伤害时钟不变, 无摇杆。

修改内容:
- 真实 CC0 素材 11 类 1K (Poly Haven/ambientCG, 来源许可见
  assets/pbr/SOURCES.md): painted_metal=green_metal_rust (指定
  PaintedMetal015 带迷彩文字不适用已换), bare_steel=metal_plate_02
  (MetalPlates001 点阵孔板不适用已换), leather/fabric/concrete/
  concrete_layers/rusty_metal/shutter_rust/worn_asphalt 按指定,
  追加 rubber=Rubber001, wood=wood_planks_grey。原始下载
  assets/pbr_cc0_raw/ (已 .gdignore + 导出排除, 不进包不进仓库)。
- 不只同名替换: 逐材质降饱和压暗灰绿/灰褐校正, 牛仔去蓝转灰橄榄;
  合成掉漆露钢 (写入 metal 掩膜)/锈斑/雨痕锈水/裂缝接缝/褪色脏污/
  油渍浮尘, 周期噪声无缝平铺; rough 地板抬高防塑料光泽。
- 人物按部位 UV 适配: 甲=painted_metal, 护腕饰条=bare_steel,
  面罩腰带=leather, 布衣=fabric, 靴=rubber 哑光; 势力 tint 压暗去粉彩。
- 建筑保留门窗招牌结构: 招牌发光 0.55->0.22 防过曝; 局部模型改进
  雨棚+撑杆/门阶门框/窗台十字框/墙基潮湿带/空调外机格栅/垂招/
  门边货箱油桶 (并入 Merger 零新增 draw call); GLB 木质改 wood PBR,
  GLB tint 压暗灰绿防薄荷粉彩。
- 环境光去灰白粉彩: 环境光能量昼 1.15->0.78, 曝光 1.32->1.16,
  饱和 0.74->0.60, 对比 1.14, 天空/雾灰绿压暗, 阳光昼 2.3 做主光。

测试结果 (Xvfb 软件渲染 960x540, --pbr-demo=c, 软件 FPS 约 2 不代表真机):
- 新旧同机位接触表 screenshots/pbr-cc0-contact.png (人物/商铺/GLB/
  正式俯视战斗), 真实自动战斗 GIF screenshots/pbr-cc0-combat.gif。
- 战斗回归 7 秒多招命中格挡反击, 0 脚本错误; draw call 约 403-411,
  prims 约 196-203k。Web 导出 pck 24,056,200 字节 (CC0 贴图增量),
  托管 pck base64 8 分片往返校验一致。
- 增量资产包 westland-pbr-cc0-increment.zip (assets/pbr 全部 jpg+.import
  +SOURCES.md, <25MB)。

已知问题:
- 人物整体偏暗沉 (灰绿废土取向), 真机亮度待 Hao 判断。
- leather 缝线每 tile 重复; bare_steel 钢板接缝网格尺度随 UV;
  GLB UV texel 密度不均; 下载总量约 45MB 较里程碑版增大。
- 真机 FPS/手感/外放未测, 不宣称流畅。

下一步: Hao 真机看亮度与材质; 按反馈微调 tint/曝光; GLB texel 校准。

## v2026.12.20-pbr1 — PBR 材质专项 (Issue #8)

未托管: 先 A/B 接触表/GIF 给 Hao 确认, 点头再托管 (规矩 6)。正式玩法
基准不变: 点击移动/点敌人自动战斗/48 招判定伤害时钟未改 (main.gd
只动材质函数与 --pbr-demo 演示机位), 无摇杆/手动按钮。

素材来源 (如实说明): Issue #8 评论中的外部下载链接本轮未执行下载
(链接需 Hao 确认), 未下载任何 CC0 素材。改用本地程序化生成同类
1K PBR (tools/make_pbr.py, numpy/PIL 固定种子可复现, 自有生成):
painted_metal (喷漆护甲, 边缘刮擦露金属) / bare_steel (裸钢拉丝) /
leather (旧皮革) / fabric (灰橄榄织物编织纹) / concrete /
concrete_layers (破损分层) / rusty_metal / shutter_rust (卷帘横条锈) /
worn_asphalt, 共 9 类 tileable; 每类 diffuse 1024 sRGB + normal
1024 OpenGL + rough/AO/metal 512 线性灰度, 另 checker.jpg UV 检查图。
assets/pbr/ 共 46 文件 3.13MB (jpg q80/85), 增量包
westland-pbr-increment-pbr1.zip 仅含 assets/pbr 新增文件。

修改内容:
- 人物 (visual_adapter.gd _equip_material): 按部位分材质, 不再共用
  chest AI 图整贴。胸/肩/胫/腿甲=painted_metal, 护腕/饰条=bare_steel,
  盔=painted_metal 深色变体, 面罩/靴/腰带/腰包=leather, 布衣=fabric。
  势力色仅 tint: player 冷灰蓝 / enemy 深红褐 / npc 暖褐, 不整身染色;
  势力轮廓配件保留。物理值: 涂漆甲 metallic 0.9 x metal 掩膜
  (涂漆区掩膜 0 实际非金属, 刮擦露钢区 1), 裸钢 0.85, 皮/布 0;
  roughness/AO/normal 贴图齐全, uv1_scale 甲片 2.5/布 3.0 平铺保
  texel 密度, mipmap anisotropic, 共享材质缓存不逐人复制。
- 建筑 (main.gd _pbr_mat/_pbr_quad/_glb_dedup_mats/_house): 门面 AI 图
  整张贴+整图 emission 取消, 正面 concrete/concrete_layers PBR 按
  世界尺度平铺 (tile 3.2m), 招牌改独立小面片仅招牌区发光+霓虹边条;
  侧面 concrete/rusty_metal, 屋顶 rusty_metal/shutter_rust, 地面与
  中央街道 worn_asphalt PBR。GLB 建筑材质按名称/颜色分类映射 PBR
  (混凝土/锈/卷帘/钢/木/布), 不再统一乘灰绿 tint 压暗, 金属度按类;
  霓虹/玻璃/植被保留源材质。静态合批保留。
- 验收演示 --pbr-demo=a|b: 三角色 (player/npc/enemy) 正/侧/背 +
  UV checker 正/侧/背 + 程序化房屋/GLB 建筑各一栋 A/B 同机位 +
  正式俯视真实自动战斗录帧。

测试结果 (Xvfb 软件渲染 960x540, --pbr-demo, 软件 FPS 约 2 不代表真机):
- 改前 A / 改后 B 同机位截图 pbr_a_*.png / pbr_b_*.png, checker
  pbr_checker_*.png, 接触表 screenshots/pbr-contact.png, 战斗 GIF
  screenshots/pbr-combat.gif (22 帧真实自动战斗, 正常 AI 非摆拍)。
- 战斗回归: B 版 7 秒自动战斗多招命中/格挡/反击 (act_thrust/
  slash/overhead/feint 等), player_hp 100->61, 0 脚本错误。
- 性能数据: draw call A 412 / B 404 (战斗瞬间采样, 含 HUD),
  GLB 合批 town 498 面->15 draw call (A 10), kit 297 面->14 (A 9),
  分类 tint 变体使 GLB 合批 +9, 总量未涨; prims 约 204k。
  纹理新增 46 文件 3.13MB。

已知问题:
- 程序化素材质感上限低于真 CC0 照片扫描; 链接确认后可同名替换
  assets/pbr/ 文件, 代码不用改。
- GLB 建筑 UV 尺度不一, PBR repeat 统一 2, 个别面 texel 密度不均。
- 招牌面片为现有 stall/sign 图, 与店型不完全对应; 门窗为几何盒
  叠在混凝土立面上, 无凹进深度。
- 真机 FPS/手感未测, 软件渲染帧率不代表真机。

下一步: Hao 看 A/B 接触表点头后托管; 确认外部素材链接后评估替换
程序化贴图; GLB texel 密度按建筑 AABB 世界尺度校准。

## v2026.12.20-fencing1 — 单手剑西洋剑专项 + 关背景风声 (Issue #7)

未托管: 先 GIF/接触表给 Hao 确认, 点头再托管 (规矩 6)。正式入口
main.tscn/main.gd 原版点击移动/点敌人自动战斗/48 招判定伤害时钟不变,
无摇杆/手动按钮。

修改内容:
- en garde 重做: 身体斜侧约 48-53°, 右肩领前, 右脚前朝敌左脚后横,
  双膝略弯, 剑尖指敌上身, 持剑肘自然弯。根因校准: 躯干斜侧后敌方向
  在躯干系为右前方, 持剑臂 arz 改正值 (+0.66) 剑尖才指敌 (旧负值
  偏离约 80°); 后手 alz 改负值 (-0.58) 左手才落身后左后侧肩下
  (旧正值左手绕到身体右侧异常扭转)。左手取消固定高举: 肩下沉、
  上臂靠后、肘微弯、掌放松, 随重心小幅平衡; 弓步自然后展, 收势
  回位, 拨挡不抬头旁不甩胸前。头颈直立看敌 (头 yaw 补偿躯干侧转)。
  待机取消弹跳, 只做约 4mm 缓慢重心转换。
- 出招专用轨迹 _fence_act_pose (只改姿态, 不改判定/伤害/时钟):
  直刺剑手先伸-前脚落地-后腿蹬伸弓步, 躯干不拧正, 收势前脚回撤
  恢复同一 en garde 不换腿; 连续刺小弓步快速再伸; 高位指喉短刺;
  绕刺剑尖小圆绕过对方剑/盾缘; 飞身刺跃步长弓步; 横斩次要小幅
  横扫从架势出发结束回架; 半剑/柄击/虚招/劈砍收进击剑线。
- 格挡收紧为 quarte/sixte 内外线小幅拨挡, 剑尖留敌附近, 拨挡后
  以回刺为主 (横斩反击概率 0.5->0.16)。修复读招架势索引误入骑士
  架势的 bug。
- 出招倾向独立调整并记录 (不改其他武器): 单手剑基础池横砍权重
  7->2、直刺 3->9, 各架势追加以 thrust/ox/disengage 为主, 进攻
  打法不再翻倍横砍, 新手池改为刺为主。
- 步法: 进退滑步前进右脚先/后退左脚先, 落点钳制右脚前右侧左脚
  后左侧不交叉不并脚, 贴地短接触 (抬脚约 3.4cm), 步间隔约 0.38s
  弹性承重停顿防碎步抖动, 战斗步速封顶 1.65m/s, 侧移维持右前
  左后, 删除弹跳步与交叉步横移爆发, 近敌走位保持侧身。
- 背景风声取消 (Hao 2026-12-20 追加): Ambience 移除 amb_wind,
  工业/雨/人声氛围与全部战斗/拟音保留。

测试结果 (--fencing-demo 正式自动战斗实录, Xvfb 软件渲染 960x540,
FPS 约 3 不代表真机; 点击接战->点击地面走位->换太刀防反拨挡->
单手剑镜像, 34 秒战斗段 101 帧):
- GIF screenshots/fencing-combat.gif (101 帧, 140ms/帧压缩约 14 秒),
  接触表 screenshots/fencing-contact.png (正/侧/45°/俯视, 战斗中拍)。
- 躯干侧角 en garde avg 52.7° (n=39 稳态样本); 剑尖朝向误差
  en garde avg 28.3° min 18.8° (含架势过渡样本), 弓步打击段
  avg 16.5° min 1.9°, 内外线拨挡 avg 31.4° min 0.6° (拨挡瞬间
  剑尖本就偏离中线)。
- 左手 (最高关注): en garde 相对左肩高度 avg -0.379m, 全样本
  max -0.168m (始终肩下), 肘弯 avg 16.5° (6.3-23.7°); 弓步
  avg -0.224m 肘弯 9.3°; 格挡 avg -0.420m。无高举/反关节。
- 步法: 非攻击滑步 49 步/14.7s = 3.3 步/s, 步距 avg 0.42m,
  摆动时长 avg 0.17s, 抬脚 avg 3.4cm; 前进右脚先 37 vs 左 38,
  后退左脚先 44 vs 右 41 (含跟步计数); 支撑脚滑移 0.0m/s
  (落脚点钉死, n=1047); 脚前后间距 avg 0.72m 横向 0.15m,
  过渡瞬间横向 min -0.11m 仍有短暂交叉。
- 重心: 髋高 en garde avg 0.794m, 横向摆动 ±0.042m, 前移
  avg 0.081m; 头朝向 dot 敌方 avg 0.995, 头 up y avg 0.976。
- 握持: 右掌心到剑节点 avg/max 0.000m (拔剑完成样本 n=1132)。
- 出招分布 (玩家 39 招): thrust 16, disengage 7, slash 6,
  fence_remise 4, ox 3, feint 2, fence_flunge 1。刺系为主,
  横斩次要。
- 拨挡方向: left 4, right 3, thrust 12, overhead 1 (左右拨挡
  均在实录中出现)。
- 音频: ambience=[industrial, rain, crowd], wind_present=false;
  挥空/撞击/格挡/盾/刺/闪身/四地面脚步/装备/拔刀均触发。
- 回归: 太刀/双手剑/剑盾/双匕首/长矛各自动战斗 4-6 招均掉血;
  死亡后 _click 重生 state=idle rot=(0,-0.6,0) head_fwd y=-0.03
  head_up y=1.0, 低头/横躺未回退。无脚本错误。

已知问题:
- en garde 剑尖误差 avg 仍含架势/格挡过渡样本 (max 73°), 稳态
  视觉剑尖指胸已成立但量化口径未完全隔离过渡帧。
- 脚横向间距过渡瞬间 min -0.11m, 攻击/反应瞬间仍有短暂交叉;
  非攻击落点钳制已防交叉, 攻击踏入未钳制。
- 左手全程 max +0.31m 来自半剑握刃/受击反应等非架势状态,
  en garde/弓步/格挡三态均在肩下。
- GIF 为软件渲染低帧率实录压缩 (101 帧/34 秒游戏时长), 动作
  连贯性以真机为准; 真机 FPS/手感/外放未测, 不宣称流畅。
- 未托管, 待 Hao 看 GIF 点头; GitHub 推送与 Issue 评论由父代理执行。

下一步: Hao 确认左手姿态与步法节奏后托管试玩; 按真机反馈微调
步频/剑尖稳态误差; 后续武器专项沿用世界空间关节点量化验收。

## v2026.12.20-milestone1 — 低头/重生根修 + 写实拟音 + 握持/验收 (Issues #1-#6)

Hao 睡觉授权里程碑版可直接托管供明天试玩 (原版 main.tscn 玩法/48 招
判定数值操作不变, 无摇杆)。回退: backup/pre-milestone-2026-12-20/。

修改内容:
- #3 P0 低头根因: GLB head rest 全局基=单位矩阵、面罩朝前 +Z 实测确认;
  旧 seg_local=UP 对齐前向致面罩朝下约 90°。头/手/脚终端骨骼改完整基
  变换 (权威节点基 x rest_global), 保留跑步前倾/搏斗动态低头/腕旋前/
  踝屈伸, 不锁头。重生统一 _reset_player_fighter: 根旋转 x/z 归零保留
  朝向、高度/死亡/受击/恢复/硬直/步态/移动目标/姿态缓存/拖尾全清,
  立即刷新权威姿态+骨骼, 防重复触发, 保留武器熟练度; _click/鼠标按住/
  切人数三入口统一; 活人根俯仰每帧防御归零。
- #5 握持: IK 目标改腕骨原点对权威 pron 原点 (旧拿腕贴掌心天然差一掌),
  两轮迭代, 髋抬 3cm 对齐肩线, 小件网格剔除减 draw call。
  legacy_act_data.json 以运行值 _start_act 为权威更新 (48 招双熟练度,
  含 crush/whirl/overhead/great_earthsplit 双手剑修正与 dagger_lunge/
  ox/pommel 差异), 不改战斗逻辑。适配器字典泄漏清理 (_spawn_enemy)。
- #4 音效: CC0 真录音拟音替代核心合成 (freesound HQ 预览, 原 WAV 需
  登录; 来源/许可证/加工见 assets/audio/AUDIO_SOURCES.md, 工具
  tools/make_audio.py)。89 变体: 轻重挥空/钢刃撞击滑刃/格挡/盾闷撞/
  护甲受击/衣布皮革/四地面脚步 (沥青/石板/碎石/金属, 落地触发)/
  装备晃动/拔刀; 氛围风/工业电流/雨/稀疏人声 OGG 循环。
  AudioStreamPlayer3D 空间池 24 + 并发上限/同类冷却/变体防重复/
  随机音高音量; Combat/Foley/Ambience/UI 总线 + Combat 压缩 +
  Master 限幅不削波。缺音频文件时回退旧合成 (仓库克隆可运行)。
- #6 美术第一批: 势力轮廓差异 (玩家天线/不对称肩甲/青光条, 敌人宽檐/
  背旗/宽厚体型, NPC 兜帽/背包/瘦高), 城镇生活 NPC 3 名 (商贩守摊/
  守卫巡逻城门/工人往返, 走动-停留作息, 不参战无头顶标签)。
- 验收演示 --milestone-demo: 站立正侧面->跑步->对峙攻击->死亡->_click
  轻点重生首帧审计->跑步->再战斗 x3, 六武器自动战斗, 1v1/1v2/2v2,
  20 次刷怪/复活/切武器循环, 48 招采样。

测试结果 (Xvfb 软件渲染 960x540 极速档, 不代表真机):
- 站立 head_fwd=(0,-0.03,1.0) head_up=(0,1.0,0.03) 不低头; 死亡
  rot.x=-1.477 横躺, 重生首帧 3/3 rot=(0,-0.6,0) 立即站立再战斗。
- 六武器自动战斗均出招掉血 (每段 4-9 招); 1v2/2v2 正常接战。
- 真实战斗握持 hand_err_avg=0.022m max=0.148m (旧极端 0.396m);
  强制逐招采样 (武器不匹配的假设试验) avg=0.030 max=0.382 仍存,
  48 招 288 采样全有限。20 循环后 adapters=5 (玩家+敌人+3NPC)
  orphans 176 前后不变无增长。DrawCall 终局 178/战斗约 300 (极速档)。
- 音频事件 669 次 (脚步四地面/挥空/撞击/滑刃/格挡/盾/命中/衣布/
  装备/拔刀均触发); A/B 与 30s 战斗混音见 screenshots/ab_*.wav,
  combat_mix_30s.wav (事件日志离线混音, 非声卡录制, 如实标注)。
- Web 导出成功 pck 17,786,072 字节; 托管包 export/hosting-milestone/
  (loader 常量对齐) 已替换托管 slug kuang-ye-yu-jin-godotxiao-yang,
  审计结果见 Issues #1-#6 评论。

已知问题:
- iPad 真机 FPS/触摸/外放未测, 不宣称流畅; 软件渲染 FPS 1-6 不代表真机。
- 强制采样极端招式握持偏差仍 0.38m (真实战斗 max 0.148m); 手指无骨骼。
- 建筑分层导航/raycast 点击未做 (#1 后续); 城镇美术仅第一批轮廓+NPC,
  一条街新旧对照与昼夜组图未全 (#6 后续)。退出时渲染器泄漏警告仍存
  (软件 GL 退出路径, 20 循环运行期无增长)。
- freesound 原始 WAV 需登录, 本轮用官方 HQ 预览加工; Kenney 包 403 未用。

下一步: Hao 明天真机试玩回收 FPS/手感/音量; ChatGPT 按 #3/#5/#4
清单复测; 后续 #6 一条街对照扩城镇、#1 分层导航与性能。

## v2026.12.20-integrated1 — 原版玩法 + 新版美术整合（Issues #1 #2）

修改内容：
- 正式入口改回 `main.tscn`；样板街区删除手动挥砍/格挡/闪避按钮并标注「技术美术测试（非正式玩法）」。
- 新增视觉适配层 `scripts/visual_adapter.gd`：以 `main.gd` 战斗状态为唯一权威时钟，逐帧读旧 Fighter 关节方向重定向到 `WastelandWarrior_uv.glb` 骨骼（方向驱动 + 双骨 IK 贴合手掌/脚踝），动画不反向决定伤害/位移/命中/AI。48 招全部经同一权威姿态链驱动（`attack_t/act_dur` 归一化进度、格挡/反击/闪避/受击/倒地同链），无逐招硬编码时长、无未迁移招式冒充。旧身体网格隐藏作驱动代理，`--legacy-visual` 可回退；六武器/盾/收纳仍旧网格旧轨迹，数值判定不变。
- GLB 建筑整合进原版城镇北侧（替代两栋程序化房屋，布局/中央交战区不变）：整栋样板 + 模块拼装（楼梯/露台/屋顶种植/走廊/霓虹几何），灰绿低饱和染色、局部动态霓虹光（青蓝/橙红/暖黄，流畅/均衡档）、地面层 AABB 碰撞推挤不可穿墙。
- 遮挡性能根修：材质同源去重（样板左楼 499→11 份、右楼 297→9 份且修复右楼 mats 为空）、仅遮挡状态变化时写材质、GLB 建筑按材质静态合批（795 面 → 19 draw call）、角色装备材质全角色共享缓存。

测试结果（Xvfb 软件渲染，`--integrated-demo` 真实自动战斗非摆拍，28 秒）：
- 无脚本错误；太刀 vs 长矛、单手剑 vs 剑盾两段真实交锋，格挡/反击/压枪/回马枪均触发。
- 适配层实际驱动招式：玩家 9 种、敌方 10 种（本轮录制样本；机制覆盖 48/48）；手-掌心误差均值 0.064–0.105m（臂长差上限）、脚踝误差最大约 0.11m。
- DrawCall 全景 222、战斗约 285（合批前同场景 838–1057）。软件渲染 FPS 不代表真机，未宣称流畅，待 Hao iPad 实测。

已知问题：
- 手部贴合受骨骼臂长差限制，极端招式手-握把仍有约 0.2m 偏差；手指无骨骼，握持细节不如旧程序化手。
- 建筑屋顶/楼梯/平台动线与分层 navmesh 未接（地面层碰撞已接）；点击仍为地面平面投射。
- iPad 真机 FPS/触摸未测；48 招逐招同帧对照（start/hit/recover 截图）未全量做完，本轮为机制覆盖 + 样本录制。

下一步计划：
1. Hao 看截图/GIF 点头后托管试玩，回收 iPad FPS/手感。
托管记录（2026-12-20，Hao 点头）：整合版已托管 slug `kuang-ye-yu-jin-godotxiao-yang`，正式入口 `main.tscn`；Web pck 15,983,380 字节，pck base64 拆 8 分片内嵌加载。审计 pass：桌面+手机 390 宽进入原版战斗城镇、无控制台错误、无横向溢出、无摇杆/手动按钮；软件渲染 FPS 不代表真机，待 Hao 实测。公开链接仍为上一版，未重新 share。本轮无二进制资产变更，无增量资产包。

2. 48 招逐招同帧验收表（start/hit/recover + 格挡反击窗口）与手部贴合再收紧。
3. 建筑分层导航（地面→楼梯→平台→屋顶）与物理 raycast 点击落点。

## 外部提交流程（GitHub 协作）

本仓库是《旷野余烬》Godot 项目的同步仓库，外部贡献者请按以下流程提交更新：

1. **不要直接改 `main` 分支。** 从 `main` 新建自己的分支（如 `feature/xxx`、`fix/xxx`），在分支上修改。
2. 改完后向 `main` 发起 **Pull Request**，说明改了什么、为什么改、怎么验证（截图/GIF 更好）。
3. 项目维护者（Muse / Hao）会拉取 PR、在本地运行验证（画面、战斗、性能），确认无误后合并到 `main`，再导出托管试玩版。
4. 战斗数值、判定窗口、招式逻辑属于核心系统，改动请在 PR 里单独说明，不要混在美术/场景改动里。
5. 不要提交导出包（`export/`、`*.pck`）、截图目录、`.godot/` 缓存和任何密钥/个人信息，见 `.gitignore`。

本地运行：用 Godot 4.8 打开本目录的 `project.godot` 即可。**正式入口 `main.tscn`**（原版玩法：点击移动、点击敌人自动战斗、48 招、立回/格挡/反击、队伍控制）；`sample_retarget.tscn` / `techart_test.tscn` 仅技术美术测试，不是正式玩法，无摇杆/手动技能按钮。

> 注意：二进制资产（`assets/` 下的 GLB 模型、贴图、字体）体积较大，未随源码快照同步到本仓库；克隆后如缺资产，请联系维护者获取资产包再放入 `assets/` 对应路径。

---

与现有 Three.js 版对比用。托管 slug `kuang-ye-yu-jin-godotxiao-yang`。

- 引擎：Godot 4.8 stable，Compatibility 渲染器，GDScript，单脚本程序化场景（`scripts/main.gd`）
- 内容：斜俯视即时 3D、点地跑步（身体前倾/摆臂摆腿）、点匪徒自动战斗（绕圈对峙、蓄力劈砍、招架/闪避/受击、掉血飘字、血条）、昼夜循环（白天/黄昏/夜晚按钮）、废土城镇一角（5 栋房屋、城门双塔+半开木门+「余烬镇」牌匾、篝火、灯笼、树木/房屋遮挡半透明）
- 素材：全部程序化建模与动画，无外部素材；中文字体为 Noto Sans CJK SC 子集（OFL 许可，175KB）
- 操作：点地面跑步 · 点匪徒自动战斗 · 滚轮缩放 · 右键拖动转视角 · 触屏点按 · 右下「画质」切档

## 性能优化版（2026-12-19，Hao 真机判「画面很卡」后激进优化）

根因：上一版整镇 420+ 独立 MeshInstance，445–477 draw calls，阴影遍再翻倍，
加上 3 个 OmniLight、遍地透明材质、环境光天空辐照度随太阳每帧更新。

改动：
- 静态城镇按材质合并为个位数 ArrayMesh（顶点色）：整镇约 7 个 draw call；
  房屋整栋合并（5）、树冠合并（9）、人物按肢体合并（每人约 16 个网格，原约 35）
- 画质三档，默认「极速」：3D 缩放 0.5 / 无阴影（假阴影圆片）/ 无雾 /
  无 OmniLight（灯笼、篝火改假光晕+地面光池）/ 烟与火星粒子关、火焰 8 粒
  「流畅」：缩放 0.65 / 阴影 512 / 雾开；「均衡」：缩放 0.8 / 阴影 1024 /
  雾 + 篝火 OmniLight + 全部粒子。右下按钮切换，顶部大字 FPS+档位+帧时间+DrawCall
- 环境光改纯色（天空辐照度降到 32 并增量更新）、关色彩调整、相机远面 220→130、
  散布批 60m 可见距离剔除、网格分段下调、地面/噪声纹理减半
- 每帧工作节流：太阳/天空/时钟 8Hz、遮挡检查 12Hz、FPS/HUD 文本 2Hz 且只在变化时写；
  遮挡材质不透明时关透明通道；max_fps 60、物理帧率 30（本作无物理体）
- 修旧 bug：`directional_shadow_orthogonal_size` 不是 Godot 4.8 的属性
  （旧代码赋值报错，编辑器运行会中断环境构建、相机不生成；release 版容忍了它）

本机测量（Xvfb llvmpipe 软件渲染 960×540，demo 同一脚本，**不代表真机**）：
- 优化前：draw calls 445–477，prims 约 77–79k，avg_fps 3.9–4.6
- 极速档：draw calls 约 85，prims 约 36k，avg_fps 19–21
- 流畅档：draw calls 约 123，avg_fps 约 9.6；均衡档：约 125，avg_fps 约 7.3
真机帧率未测，不要宣称流畅，等 Hao 报顶部 FPS 数字。

画质代价：极速档画面明显更糊（0.5 缩放）、无长影只有脚下假阴影、
夜晚靠假光晕+抬高的月光环境光（不如真 OmniLight 有体积感）、无雾。

## 构建

```sh
# 本机引擎（已存在，未重新下载）
~/workspace/tools/godot/Godot_v4.8-stable_linux.x86_64 --headless --path . --export-release Web export/web/index.html
# 演示自动化（跑步→战斗→夜晚，截图+帧序列；--quality=0/1/2 选档）
xvfb-run -a ~/workspace/tools/godot/Godot_v4.8-stable_linux.x86_64 --path . --resolution 960x540 -- --demo --quality=0
```

Web 导出在 `export/web/`（index.wasm 32MB，gzip 约 9.5MB；index.pck 约 206KB）。
托管包在 `export/hosting-v2/`（与 Space 同结构：wasm gzip base64 内嵌 8 个
JS script 加载，pck/worklet 同样内嵌，不要改回 fetch 分片，真机被挡过）。
单线程导出，不需要 SharedArrayBuffer 特殊响应头。

## 验证记录

- 2026-12-19 优化版原生 demo 三档跑通：跑步到位、自动接战、双方掉血、
  夜晚窗光/光晕亮起，无脚本错误（ALSA 无声卡报错为本机环境，与游戏无关）
- 托管包 loader 校验：8 分片解码+gzip 解压与 wasm 逐字节一致，
  pck/worklet/各文件字节数与 index.html 常量对齐，全部 JS 语法通过
- 本机 Chrome 被 WebGL 域策略拦截，网页版桌面/手机截图靠托管审计；
  已知短板：程序化低多边形精细度不如 Three.js 版；无音效；无寻路；
  战斗只有 1 名匪徒循环刷新

## 剑道战斗重做（2026-12-19，Hao 判动作笨拙单一后，未托管等点头）
- 构型：中段（剑尖指喉双手握剑）/上段（举剑过头）/下段（剑尖垂地诱敌），自动切换，HUD 显示对手水平+当前构型
- 步伐：摺足环绕保持间合（高手 1.95m 小碎步重心稳；新手间合忽远忽近、大步晃重心、剑尖画圈）
- 打击：面（上段踏入竖劈）/小手（手腕斜切）/胴（转体横扫）/虚招/飞身踢（腾空前蹬，踢中踉跄破绽），刀光弧+火花+飘字标招式
- 防御：招架（斜拨借力）/格挡（竖剑硬架退步）/侧步（沉身横移），招架格挡后反击窗口自动还手
- 高手：出手间隔长、招架/格挡/侧步率高、反击果断、血 115、红头带深蓝衣
- 新手：胡乱挥砍连招 2-3 下、收势大破绽（破绽命中 1.45 倍）、防御低、血 72、破帽棕衣
- 匪徒每次刷新高手/新手轮换；战斗时相机自动拉近看动作；极速档/FPS 显示保留
- 演示：`--demo` 自动打高手→新手两段并打印动作计数，帧序列在 screenshots/frames_combat，GIF screenshots/kendo-combat.gif

## 打击感/四肢/握持/音效（2026-12-19，Hao 追加，未托管等点头）
- 打击感：命中顿帧（重击 100ms/轻击 65ms，招架 45ms/格挡 60ms，真实时间计时）、
  击退（按伤害 0.22–0.55m 后滑，飞身踢 1.15m 踉跄）、受击后仰+扭身+左手捂伤+膝软、
  血粒 26 + 血雾 16（大而慢）、相机微震（重击 0.10/轻击 0.065，0.22s 衰减）
- 四肢三段：上臂（肩球+肌腹收细）/前臂（肘球+收细袖口）/手（腕关节+掌+卷曲手指），
  大腿/小腿（膝球+腓肠肌+鞋筒）/脚（踝关节+脚掌鞋尖鞋跟）；腕参与构型手之内与
  打击绞腕，踝参与摺足贴地、跑步蹬地勾脚、飞身踢脚背绷直
- 握持：剑柄穿掌心（配重球/缠绳环/护手/刃口亮线在劈砍侧/血槽），匪徒左手卷指同握；
  盾贴左前臂外侧、凸脐铆钉面每帧校正朝敌人、绑带握把在背面（修：旋转圆柱被
  Merger 全局缩放压成方板，盾面改压扁球体）
- 穿模审计（demo 全程采样）：剑身段-躯干轴最小距 0.185m（受击姿态曾 0.118，
  已改剑臂前伸外展）、稳态盾面法线·朝敌方向 ≥0.962、握柄-掌心距 0
- 跳字缩小：字号 72→46、pixel_size 0.0036→0.0024、存活 1.15→0.95s
- 音效：程序化合成 PCM（挥砍风声/招架金属泛音/格挡闷响+金属/命中闷响/
  飞身踢重击/脚步擦地），12 路播放池，首次点按/触摸解锁，Web 走 WebAudio 后端
- 极速档/FPS/高手新手保留；demo draw call 约 82–92（软件渲染，不代表真机）
- 截图 screenshots/07-grip-shield.png、08-hit-feedback.png、impact-contact.png，
  GIF screenshots/impact-combat.gif

## 持剑方向/盾穿模/金属音效修复（2026-12-19，Hao 实测判词后，未托管等点头）
- 持剑根因：剑节点挂载 rotation.x=-1.35 与臂/腕角度叠加，剑尖朝下；手模型手指
  方向为 hand 局部 -Y，剑身 +Y 须沿 -Y。改显式基底：剑身沿手指方向、刃口
  （剑局部 +X）朝劈砍侧（中段刃口下前、竖劈领先、格挡朝敌）。打击绞腕方向
  同步反转（旧方向越打剑越朝上），面命中剑身前下、刃口领先
- 稳态剑尖方向审计（人物局部 +Z 前/+Y 上）：中段 (-0.22,0.34,0.91) 指喉斜上；
  上段 (0.08,0.79,-0.61) 过头后指；下段 (-0.22,-0.74,0.63) 垂地前指
- 盾根因：独立节点每帧自动瞄准漂浮 + 半径 0.29 + 握把伸进前臂。改中心握把
  圆盾挂左掌心随左臂动（半径 0.25，握把横杆穿拳心，左手改握拳），玩家左臂
  独立盾防姿态（对峙护左前/格挡顶中线/飞踢摆开/受击不捂伤/跑步收摆外展/
  待机垂臂盾面朝前），剑臂不横过中线压盾
- 穿模审计（实战 demo 全程采样）：盾缘-躯干轴最小 0.22m、盾缘-左前臂轴
  0.268m、剑身-躯干 0.273m、盾握把-掌心 0.015m、稳态盾面朝敌 dot 0.79
- 音效根因：22050Hz + 全局低通把高频泛音抹掉。改 44100Hz、金属声直通不低通、
  非谐泛音列（招架 2093–13180Hz 七泛音、格挡 1244–7460Hz 六泛音+闷响底）、
  撞击瞬态 + 剑刃摩擦共振噪声扫频下滑；命中保留低闷响区分。高频能量比：
  招架 0.284 / 格挡 0.062 / 命中 0.017；FFT 验证泛音峰在位（screenshots/sfx_*.wav）
- 近景摆拍：`--grip-demo` 逐构型/面vs格挡/小手vs招架/盾面正面/垂臂截图
  screenshots/grip-*.png、接触表 grip-contact.png、实战 GIF grip-combat.gif

## 四武器风格/熟练度（2026-12-19，Hao 追加，未托管等点头）
- 武器切换：左下按钮+快捷键 1-4。太刀（弯刃圆镡）/双手剑（长刃大护手）剑道式
  （中段/上段/下段构型、摺足）；单手剑/剑盾欧洲骑士式（犁式/牛式/屋顶式架势、
  沉重宽稳步伐、盾墙推进、直刺/横斩/屋顶劈），盾仅剑盾显示，左手握持随武器变
- 熟练度每武器独立（命中+6/反击命中+9/招架格挡+4/击杀+25），阶段
  新手0/熟练25/精通70/大师150，HUD 显示阶段与下一解锁，升级横幅+飘字提示
- 解锁：太刀 居合→飞身踢→燕返；双手剑 旋风斩→飞身踢→破军；
  单手剑 半剑刺→剑柄击→牛式突刺；剑盾 盾击→盾反（格挡后盾击反击）→盾墙冲锋
- 匪徒轮换四种武器（高手精通带解锁招、新手基础乱挥），HUD/横幅标武器与架势
- 演示 `--weapon-demo` 八段标志招截图 screenshots/weapon-*.png、接触表
  weapon-contact.png、GIF weapon-combat.gif；字体子集已重生成含新用字

## 盾挡音效/持剑怪修复/电影镜头（2026-12-19，Hao 实测追加，未托管等点头）
- 盾挡音效：新增 shield_block（木盾闷响+木敲泛音+金属盾脐短鸣+刃口劈木瞬态，
  与剑招架高音钢鸣区分）、shield_bash（盾面砸肉重闷响+盾脐鸣）；守方剑盾格挡、
  盾击被架、盾击/盾反/盾墙冲锋命中分别触发。demo 验证 shield_block×3、
  shield_bash×1、剑格挡仍走 block×2；试听 screenshots/sfx_shield_*.wav
- 持剑怪根因（--hand-demo 真近景逐武器逐架势审计）：①双手武器左手摆角度凑，
  左掌离握柄轴中段 0.20m/上段 0.18m/下段 0.10m 悬空没握住；②四指横排同一
  高度像梳子、掌平板、左右手不镜像；③中段/犁式刃口正朝下像拿反；
  ④牛式剑尖朝后上。修复：左臂 CCD IK 对准握柄轴（中段 0.000m/上段 0.003m/
  下段 0.022m，握距右手柄首左手柄尾）；手指沿柄轴叠排卷握+圆润掌丘+左右
  镜像拇指；前臂旋前节点 tenouchi（构型刃口朝上、劈砍瞬间滚到刃口领先、
  格挡刃口朝敌、上段不滚）；牛式角度重算剑尖平指敌脸刃口朝上
- 盾反演出：触发瞬间慢动作（0.20 倍、1.05 秒真实时间包络回速）+双方火花
  迸溅+攻方震退踉跄大破绽（recover 1.2s）+相机环绕推近至 4.9m 低机位+
  电影黑边，守方随即盾击反击
- 大师电影镜头：燕返/破军/盾墙冲锋/牛式突刺触发 0.85 秒慢动作（0.28 倍）
  +相机环绕推近 5.4m+黑边+FOV 42→35 推近（Compatibility 渲染器无真景深，
  黑边+FOV 模拟），冷却 4 秒防刷屏，之后自动恢复不拖节奏；
  time_scale 由 _process 仲裁（电影>顿帧>基准）
- 演示：--hand-demo 接触表 screenshots/hand-contact.png、GIF hand-grip.gif；
  --cine-demo 接触表 cine-contact.png、GIF cine.gif（盾反/燕返/破军/盾墙冲锋）
- Web 导出成功 pck 183748 字节；未托管，等 Hao 点头

## 电影镜头时机修复（2026-12-19，Hao 判镜头推近时已打完，未托管等点头）
- 根因：旧版固定真实时长（大师 0.85s/盾反 1.05s）+ 相机慢速 lerp，
  命中时相机还没推到位、收势前镜头已结束
- 改按招式阶段驱动：大师招在 _start_act 起手瞬间触发，盾反在格挡成立
  瞬间（盾击反击出招之前）触发且反击必出；慢动作前摇 0.55→命中窗
  (hit_at±~0.05) 最慢 0.16→收势 0.42→尾段 350ms 回速，覆盖全过程
- 相机/黑边前摇头 280/150ms 到位并保持，剩余环绕方位角随招式进度转完；
  本招结束/被打断/被连招替换（act_serial 判定）才进尾段释放
- 镜头计时改累计真实帧时（不用墙钟，卡帧/暂停/fixed-fps 演示都准）
- 验证 --cine-demo（fixed-fps 15 确定性）：盾反/燕返/破军/盾墙冲锋四段
  命中审计 cam_dist 均已到目标（4.9/5.4）、bar_k=1、cam_k=1、phase=strike，
  镜头总时长 1.6/2.0/2.27/2.2 秒真实时间；GIF screenshots/cine.gif、
  接触表 cine-contact.png；Web 导出成功 pck 186196 字节；未托管

## 骑士流动架势（2026-12-19，Hao 判单手剑架势怪/要不断变换，未托管等点头）
- 根因：骑士只有犁/牛/屋顶 3 架势、2.4–4.2 秒才换一次，且剑盾左臂被
  固定盾防姿态覆盖（alx/alz/flx 写死），对峙大半时间僵在同一姿势
- 八架势流动图不断变换（高手 0.95–1.55 秒/次、新手 0.6–1.0 秒/次）：
  犁式/牛式/屋顶式/尾式（剑垂右后诱敌）/愚者式（尖垂地门户大开）/
  盾前剑后（盾死封中线、剑在盾另一侧后拉蓄满）/双手正对（双手握剑
  正对敌人、左手 IK 贴柄，剑盾时盾挂左前臂旋前转回朝敌）/剑贴盾缘
  （剑贴盾右缘探出伺机直刺）；单手剑对应剑后蓄势/剑横身前，左臂前卫配平
- 变换带步伐重心：旧→新 smoothstep 流动 0.42–0.55 秒，中段换步抬髋、
  迈步腿屈膝、重心横移倾斜、扭腰蓄势，盾侧/剑侧领步交替；架势内
  剑尖微晃、盾面呼吸推收、重心摇移不停，头始终盯敌
- 盾始终朝敌护中线（稳态盾面 dot 审计 0.785，含双手正对；盾臂角度
  回到验证区间 alz 0.60–0.68，躯干扭转把盾带到中线），剑在另一侧就位
- 出招按当前架势加权（屋顶式→屋顶劈、尾式→上撩横斩、盾前剑后→刺/斩/
  盾击、剑贴盾缘→贴缘直刺、双手正对→双手刺/半剑…），前摇从当前架势
  姿态衔接；收势顺势换架势不回固定犁式；招架后转剑贴盾缘/犁式、
  格挡后转盾前剑后/双手正对、侧步后沿流动图换架势，反击按架势选招
- 演示 `--knight-demo`：剑盾 vs 单手剑对峙流动→开打→交换武器再演，
  17.5 秒变换 32 次，GIF screenshots/knight-flow.gif、接触表
  knight-contact.png；字体子集补尾/愚/盾前剑后/双手正对/贴缘等新字
- 常规 demo 回归跑通 0 脚本错误；未托管，等 Hao 点头

## 真实战斗流动修复（2026-12-19，Hao 判词：没流动/只会竖劈/对手不互动）
- 根因：骑士 demo 是 attack_cd=99 纯对峙摆拍；真实战斗出招间隔短于架势变换间隔（0.95–1.55s），动作姿势全程覆盖架势，流动看不见。首只匪徒太刀高手构型 2.4–4.2s 才换、面权重最高；新手只有乱挥；对手防御只是命中瞬间掷骰，无读招/试探/拉开。
- 修复：架势变换 0.45–0.75s（剑道构型 0.65–1.05s 必换不同）、出招间隔拉长留流动空间；选招防重复（上一招权重 1/4）、竖劈降权、太刀加突刺/横斩、新手多招轮换；对手读招（对方前摇即变守势+换环绕+小退）、间合外虚招试探、打完主动拉开；首只匪徒改剑盾骑士。
- 验证 `--real-demo`：正常接战正常 AI 不摆拍录制，17s 统计架势变换 67、读招 14、试探 6、直刺 10/横斩 8/虚招 8/半剑刺 1、竖劈 0。GIF screenshots/real-combat.gif。未托管，等 Hao 点头。

## 沉闷碰撞声 + 格挡火花 + 取消电影镜头（2026-12-19，Hao 追加，未托管等点头）
- 音效：招架/格挡降低频重心、加厚低频共鸣与衰减、削尖锐高泛音和撞击瞬态，
  刃口摩擦降到中低频；盾挡/盾击更低沉，以木盾低频腔体和木敲泛音为主，
  盾脐只留弱短鸣。频谱质心：招架 2597→582Hz、格挡 456→201Hz、
  盾挡 111→70Hz；3kHz 以上能量占比三者均约 0。试听文件
  screenshots/sfx_parry.wav、sfx_block.wav、sfx_shield_block.wav、sfx_shield_bash.wav。
- 火花：删除人物前方固定位置的旧粒子，改世界坐标双层粒子池（白热芯+橙色火星）。
  招架/剑格挡在两刃最近点、守方刃身处发射；盾挡接触点钳在盾面圆盘内；
  盾反同点加强一轮。主方向沿攻方刃口，叠加沿刃身滑开/向外反弹/上扬，
  并限制向下喷泉。真实战斗审计 spark_count=10（招架5/格挡1/盾挡2/盾反2），
  方向与刃口最小点积 0.509。
- 电影镜头取消：删除大师招/盾反慢动作、黑边、FOV 推近、环绕推近和
  --cine-demo；大师招与盾反恢复正常速度、正常相机、固定 FOV 42，
  只保留命中/格挡短顿帧与相机微震。盾反反击仍必出。
- 验证 `--real-demo`：玩家剑盾大师 vs 太刀大师，正常 AI 不摆拍 20 秒，
  0 脚本错误；GIF screenshots/real-combat.gif、接触表 real-contact.png。
  Web 导出成功，index.pck 221396 字节。未托管，等 Hao 点头。

## 双手长剑三姿态 + 罗马剑盾姿态（2026-12-19 并入同一批，未托管等点头）

- 双手长剑三姿态：身前指敌（剑在身前中线、尖略指喉胸，格挡/试探刺/虚招）、
  举高下劈（双手过头蓄势，面/屋顶劈/破军）、身后回旋（躯干扭转、长剑甩在
  身后，旋风斩/横斩/胴）。姿态由攻防倾向、距离、环绕转身、敌出手/破绽决定：
  防守试探回身前，进攻就绪在举高/身后交替蓄势，环绕转身入身后；变换带换步、
  抬髋、扭腰，蓄势姿态先成立 0.38s 再出招。左手 IK 继续贴长柄。
- 剑盾罗马战士式：所有姿态盾护脸前（左臂高举屈肘、盾贴中线）。正对敌人时
  盾脸剑旁（剑在盾侧就位，短刺/抽击挥砍/盾击/盾反）；环绕转身、拉开或换
  环绕方向时盾脸藏剑（剑藏身后蓄势，新增回旋砍整圈旋出、盾仍护脸）；
  读到敌出手立刻回盾脸剑旁格挡抽击。侧身/贴缘/高低位变体继续流动。
- HUD 显示玩家当前姿态与对手姿态；字体子集已补齐新姿态汉字（无方框）。
- 真实战斗验证（--real-demo，玩家双手剑大师 vs 对手剑盾大师，正常 AI 无强制
  出招，24s）：双手剑姿态切换身前 11 / 举高 5 / 身后 11；剑盾藏剑 16 /
  剑旁 16 / 贴缘 3 / 举剑 1；出招含旋风斩 2、回旋砍 3、屋顶劈 3、面 1、
  直刺 5、虚招 7；盾挡火花 5、盾反 5、格挡 2、招架 1；0 脚本错误。
  GIF `screenshots/real-combat.gif`、接触表 `screenshots/real-contact.png`。
- 常规 --demo 回归通过（剑盾回旋砍/盾挡火花/解锁正常，0 脚本错误）；
  Web 导出成功，pck 257156 字节。未托管，等 Hao 看 GIF 点头。

## 方向格挡 + 三打法（进攻/防反/死守）（2026-12-19，Hao 追加，未托管等点头）
- 方向格挡：来袭按轨迹分类——上劈（面/屋顶劈/破军/燕返）举盾过头/剑横头顶，
  横斩正手左挡、反手右挡（横斩新增正/反手镜像轨迹），直刺/盾击中线挡，
  上撩（居合、尾式/藏剑起手横斩）下压挡。读招在对方前摇就预摆盾/剑朝向
  来袭武器，命中瞬间姿势已到位（反应包络改命中帧满格），火花落在对应
  盾面/剑身接触点（上挡头顶、侧挡身侧、中线脸前、下压腹前），飘字标
  上挡/左挡/右挡/中线挡/下压挡。招架拨开方向与来袭相反（左来左外拨等）。
  新手可能读错方向，防御概率随之下降；读对有概率加成。
- 三打法（玩家 HUD 按钮/按键 5-7，匪徒生成定倾向，HUD/横幅标明）：
  进攻=间合压迫贴身、出手间隔×0.58、蓄势姿态与重招权重高、防御最薄；
  防反=保持读招距离、主动出手稀（专等破绽/格挡反击）、方向格挡率更高、
  反击速度×0.68 伤害×1.35；死守=完全不主动攻击（含不反击）、全力方向
  防御概率最高、破绽恢复×1.9+缓慢回血。
- 概率化与等级差：每次攻击掷骰决定招架/格挡/侧步/命中，无必中必防；
  等级=熟练度阶段+水平，等级差压低/抬高防御概率曲线。死守（及一般格挡）
  在进攻等级压制时概率破防：格挡被震开、架势崩、1.25s 大破绽+小量震伤，
  进攻方得追打窗口；同级/占优基本不破，高手死守非无敌、碾压能破防。
- 姿态/步伐/选招随打法：进攻多举高/身后/藏剑蓄势与重招，防反/死守多
  身前指敌/盾脸剑旁/贴缘守势与刺击试探；间合与环绕速度按打法调。
- 验证 --real-demo 真实战斗（前半玩家防反 vs 对手进攻，13s 切玩家进攻 vs
  对手死守低两阶）：方向格挡上挡3/左挡4/中线挡4，读招14，破防3次
  （死守被等级碾压震开），朝向审计 face_avg=0.516（盾上挡 0.91-1.00），
  0 脚本错误。GIF screenshots/real-combat.gif、接触表 real-contact.png。
  常规 --demo 回归通过；Web 导出成功 pck 226KB；字体子集补齐新字。
  已知：演示软件渲染帧率低，GIF 帧率不代表真机；个别格挡朝向审计有
  负值离群（双方身位交错时），真机手感等 Hao 试。

## 步伐钉地 + 单手剑横砍（2026-12-19，Hao 判脚在动人滑行/单手剑要有横砍，未托管等点头）
- 根因：脚按固定相位正弦摆、身体按另一套速度平移，必然滑行。改世界坐标
  落脚点系统：支撑脚钉死地面（朝向也钉死，转身不跟着转），落脚点离站位
  太远/朝向差太多才抬脚迈步，落点按真实速度预判（步幅×步频=速度），
  摆动脚弧线抬起前送、落脚出声；腿双骨 IK 解到落脚点，宽站位/弓步髋高
  动态下沉绝不拖脚，蹬地脚跟抬起脚尖下压，急停收脚刹步，重心压支撑脚。
  相位改真实速度驱动。腾空招（飞身踢/破军/盾墙冲锋/旋风）退回姿态腿。
- 单手剑横砍：打击段剑身锁肩腰高度水平扫过中线（正手右→左/反手左→右
  镜像），扫幅加大、左臂反向配平转腰；选招权重横砍主力（基础 7、架势
  3-8、反击 50-65%），竖劈降为点缀。横砍/胴无论架势起手都按来向侧挡
  （旧版尾式横斩误归下压挡），正手→左挡、反手→右挡。
- 验证 --real-demo 真实战斗（跑步接近→玩家单手剑进攻 vs 剑盾防反，
  13s 交换武器打法，正常 AI 不摆拍，镜头拉近居中）：横砍 13、左挡 6/
  右挡 3（对横砍侧挡 face 0.68-1.00）、步伐审计支撑脚滑移均值
  0.01 m/s（max 0.26，身体速度>0.35 时采样 165）、步数 312、
  平均步长 0.70m、摆动抬脚 max 0.082m；横砍命中段剑身 |y| 均值 0.218。
  GIF screenshots/real-combat.gif、接触表 real-contact.png。
  常规 --demo 回归 0 脚本错误；Web 导出成功 pck 242356 字节。
  未托管，等 Hao 看 GIF 点头。已知：演示软件渲染帧率低，GIF 不代表真机。

## 匕首 + 长矛（2026-12-19，Hao 追加，未托管等点头）
- 武器扩至六种：1太刀 2双手剑 3单手剑 4剑盾 5匕首 6长矛（HUD 按钮一排
  紧凑排布）；打法按键顺延 7进攻 8防反 9死守，避免与武器键冲突。
  匪徒轮换六武器（首只剑盾，其后匕首/长矛/单手剑/太刀/双手剑）。
- 匕首：四架势低伏藏锋/反握护喉/侧身探步/旋刀炫技，流动变换；近身
  突击快速连击（疾刺/连划短前摇、突袭刺、连击链多段），防御偏闪避
  （招架格挡概率大幅压低、闪避大增，闪后突入反击），步伐频繁 S 形
  走位逼近（横向正弦换线），对峙间隙偶尔悬空旋转小刀炫技再接住。
  熟练度解锁：疾风连刺→旋身割喉→影袭绝杀。贴身间合约1.28m。
- 长矛：约2.1m木杆红缨叶形矛头，双手持杆（右手后握、左手前握杆上
  0.38m，双骨解析 IK 把左掌解到握点，突刺后手送杆前手滑杆）；四架势
  中平枪/拦拿架势/花枪绕环/拖枪回马；花哨花枪（抖枪花矛头绕环、
  虚实刺、扫杆、绕环连扎），弱闪避靠拦拿拨杆，稍远（约2.72m间合、
  3.3m出手）即可立回，敌人拉近主动后撤拉开长兵距离。熟练度解锁：
  拦拿扎→绕环连扎→回马枪。方向格挡/三打法/概率破防系统兼容
  （匕首读对方向加闪避、长矛格挡仍双手持杆）。
- 验证 --real-demo 真实战斗（前半玩家匕首进攻 vs 长矛防反，14s 交换
  玩家长矛进攻 vs 匕首防反，正常 AI 不摆拍，28s）：匕首疾刺6/连划10/
  突袭7/连刺4/旋身1/影袭1、连击链19、闪避9（全为匕首）、旋刀炫技3；
  长矛中平刺7/拦拿扎7/扫杆4/虚实2/抖枪花1/绕环1/回马3、主动后撤
  拉距24；方向格挡上/左/中线均出现。GIF screenshots/real-combat.gif、
  接触表 real-contact.png。常规 --demo 回归 0 脚本错误（刷新轮换到
  匕首匪徒正常战斗）；Web 导出成功 pck 247284 字节；字体子集重生成
  59KB 补齐新字。
- 已知：演示软件渲染约10fps（游戏时间步长0.25s），步伐滑移审计
  （均值1.94m/s）为低帧率下单帧位移过大所致，不代表真机60fps；
  长矛稳态双手间距审计0.22–0.27m、前手到握点最大差0.34m（个别
  拦拿/格挡帧前手仍够不到理想握点），真机手感与握持观感等 Hao 试。
  未托管，等 Hao 看 GIF 点头。

## 匕首改短反握 + 脚步摩擦根治（2026-12-19，Hao 判匕首太长/要反持刀柄朝上/注意脚步摩擦，未托管等点头）
- 尺寸：旧刃 37cm 总长 51cm 是短剑。改刃 23cm、总长 34.8cm、柄 9.5cm
  正好一拳，小护手，刃根到尖收窄。审计 total_len=0.348。
- 反握：握持基底整把翻转（刃尖沿小臂外侧朝下、刀柄朝上柄尾越过拳顶），
  右手网格按反握重建（食指在柄尾端、拇指压柄尾帽、小指在出刃端）；
  刃线偏移到小臂外侧露出（旧版刃轴与前臂轴重合整刃埋进袖筒）。
  四架势全反握（低伏藏锋/反握护喉/侧身探步/旋刀炫技），招式改冰锥轨迹：
  疾刺/突袭/影袭=举拳过顶锤式下扎（肘保持弯曲刃朝下，不伸直前臂），
  连划/旋身=拳横扫刃贴臂横划，连刺=上下锤扎交替；旋刀沿柄尾方向上抛
  翻转两圈落回仍是反握接住；被迫格挡前臂竖封刃朝下。跑动/待机收拳腰侧。
  近景演示 --dagger-demo，接触表 screenshots/dagger-contact.png。
- 脚步摩擦根因（多处）：①IK 后移髋重心，腿角不变髋平移拖支撑脚；
  ②gait_k 渐近混合永不到 1，姿态腿残影拖脚；③脚尖支点改 global 原点
  污染脚局部位置逐帧累积，脚 overshoot 穿地；④腿 IK 欧拉反解方向有偏，
  改正交基底直接构造；⑤鞋跟底穿地 18mm；⑥转身阈值 0.62rad 扭地，
  改 0.38 靠抬脚换步；⑦低帧率大 delta 身体跳移，战斗/步伐子步 ≤1/40s；
  ⑧落点预判随速度加大、匕首碎步贴地低抬脚快速摆动、宁可深蹲沉髋
  不拖支撑脚、蹬地以脚尖为支点脚跟抬起。
- 验证 --real-demo 真实战斗 28s（匕首 vs 长矛后交换，正常 AI 不摆拍）：
  支撑脚接触点滑移均值 0.051 m/s（匕首碎步单独 0.090，样本 282）、
  扭地转速均值 0.001 rad/s、平贴鞋底最低 -0.001m（不穿地）；
  匕首下扎/横划/连刺/旋身/影袭/闪避/旋刀均出现，0 脚本错误。
  GIF screenshots/real-combat.gif、接触表 real-contact.png。
  常规 --demo 回归 0 脚本错误；Web 导出成功 pck 254948 字节。
- 已知：演示软件渲染 FPS 3-10，GIF 帧率不代表真机；滑移最大值 2.27 m/s
  为击退/反应位移瞬间样本。未托管，等 Hao 看接触表/GIF 点头。

## 匕首刃向根修（2026-12-19，Hao 判「匕首插自己了/刀身朝下一些」，未托管等点头）
- 根因：刃与小臂完全反平行（夹角约170°）且四架势前臂折叠总量只有
  约-2.9rad、右拳横过身体中线（fist_local x≈0），刃向朝下后
  （blade_dir_local z=-0.26~-0.79）直指自己胸喉大腿；招式命中帧
  同样朝后（下扎 z=-0.73、突袭 z=-0.83）。受击/踉跄/破绽/虚招/闪避
  套用通用姿态（arz 负值压拳回中线、虚招伸直前臂）也会把刃翻进身体。
- 修法：①握持基底刃轴自小臂轴向小指侧外翻约17°，刃尖在拳下方
  朝下略外翻，柄尾朝上拇指压帽不变，拳眼/指节与柄轴对齐；
  ②四架势/下扎/横划/连刺/旋身/影袭/突袭/方向格挡/跑动待机全部
  重调：右拳留在身右侧（本骨骼 arz 正值=右臂外展）、前臂折叠
  近竖直，刃向朝下分量 0.88-1.00、朝后分量 ≤0.23（横划命中
  0.50 但刃尖在身前 0.35m 外）；横划刃始终朝下、刃口领先横扫，
  反手镜像不再翻 arz 压拳；③匕首受击/踉跄右臂走安全轨迹并加速
  切入、限制扭身后仰，闪避/破绽/虚招匕首专用姿态刃朝下；
  切武器取消进行中招式，防旧招姿态套新武器；旋刀上抛更外更高。
- 新增连续自伤审计（--real-demo 打印 dagger-self-audit）：刃段采样
  对躯干椭圆/头/大腿最小净空比 >1 为体外。三轮真实战斗
  min_clear=1.07/1.35/1.13，架势刃朝下分量最小 0.84-0.88，
  0 脚本错误。近景接触表 screenshots/dagger-contact.png
  （四架势侧/前+下扎蓄势命中+横划+突袭+旋刀+上挡），
  真实战斗 GIF screenshots/real-combat.gif。
- 常规 --demo 回归 0 脚本错误；Web 导出成功 pck 257972 字节。
  已知：演示软件渲染帧率低，GIF 不代表真机；架势变换瞬间刃向
  朝后分量最大约 0.55（刃仍朝下 0.71+、刃尖在体外），
  真机观感等 Hao 看接触表/GIF 点头，未托管。

## 跑步坐姿/腿消失/匕首反握根修（2026-12-19，Hao 实测判，未托管等点头）
- 跑步坐姿根因：步伐预判 lead 是「秒」却随速度增大，4.3m/s 时
  home 在身前 vel*0.34≈1.46m、落点 vel*0.50≈2.15m，远超腿长
  0.86m，髋高被压到深蹲下限 0.60（坐着跑）、IK 把腿拉向够不着
  的点（腿水平藏进衣摆/膝极点翻转像消失）。改真跑步周期：
  落点按摆动时长预判到落地时重心前约0.4m、支撑脚到重心后
  0.54m 后蹬离地（伸髋伸膝、脚跟抬起脚尖蹬地）、摆动约0.33s
  相对身体正弦轨迹（后蹬→折叠过身下→前伸落地，前摆屈膝高抬
  小腿折叠）、双脚腾空期髋高升至峰值、躯干前倾摆臂配平；
  髋高下限跑步 0.80，绝不深蹲。新增 --run-demo 侧面低机位
  真跑录制（前半剑盾后半匕首），GIF screenshots/run-side.gif、
  接触表 run-side-contact.png。
- 腿消失多重根因修复：①落点超腿长（上）；②膝极点纯向前、
  腿接近水平时退化翻转，改前+上混合极点连续；③人物部件
  ArrayMesh 自动 AABB 视锥误裁风险，给宽裕 custom_aabb；
  ④衣摆下摆 hips-0.25 半径0.30 藏整段大腿，收短收窄到
  hips-0.15；⑤小腿加粗防极速档低分辨率闪没；⑥IK 基底
  行列式退化保护。新增连续腿审计（段长/行列式/网格可见）。
- 匕首反握根因：旧版整把偏移 (-0.052, z0.040) 悬在拳外前方、
  柄不穿拳，刃口朝手背、刃面不贴小臂；且接触表机位在左后侧，
  右拳被躯干挡住看不见刃。改对照真实冰锥反握：刀柄穿拳心
  （微偏小指侧12mm）、柄尾朝上在拇指侧越过拳顶拇指压帽、
  刃从小指侧出拳朝下沿小臂外侧、刃面贴小臂刃口朝外、刃轴
  外翻30°露出袖筒；刃身略宽。匕首演示改从右前侧拍并加
  14-17 手部特写阶段（相机贴拳），接触表 dagger-contact.png
  含四架势侧/前+下扎/横划/突袭/旋刀/上挡+四特写。
- 验证：--run-demo 真跑 7.2s（正常速度不摆拍）：髋高
  [0.80,0.981]、膝屈曲 [10°,94°]、腾空子步占比 0.56、
  支撑脚滑移均值 0.000-0.001 m/s、步数26、抬脚 max0.27m、
  鞋底最低 -0.001m；腿审计 det_min=1.0、段长[0.41,0.44]、
  不可见帧 0。--dagger-demo：刃向朝下分量 0.93-0.97、
  柄尾高出拳 0.065m、刃尖低于拳 0.26m、总长0.348m。
  --real-demo 真实战斗 28s：匕首自伤 min_clear=1.11、
  架势刃朝下 min0.93、腿不可见帧0、0脚本错误，GIF
  real-combat.gif。常规 --demo 回归通过；Web 导出成功
  pck 262932 字节。已知：演示软件渲染帧率低，GIF 不代表
  真机；腾空占比仍偏高（短腿+4.3m/s），髋高偶触0.80下限
  （加速段），真机观感等 Hao 看 GIF/接触表点头，未托管。

## 贴地跑根修（2026-12-19，Hao 判跑步像兔子跳，未托管等点头）
- 根因：双脚落脚点对称、迈步误差相等，两脚同一帧一起离地同步蹦
  （腾空占比 0.56≈摆动占比）；落点身前 0.40/离地身后 0.54 使髋高
  被 IK 上限压到 0.80、腾空升 0.98，起伏 18cm。
- 改奔跑相位时钟严格交替：左脚相位 run_phase、右脚差半周期；
  支撑期脚相对身体匀速后移（世界坐标钉地，稳态滑移 0.006m/s）、
  摆动前摆折叠抬脚峰值 0.16m；落点身前 0.30/离地身后 0.42，
  落地前脚掌滚动、后蹬脚跟抬起不过度弹起；起步 0.3s 混合衔接。
- 三要素：全身前倾 12°（髋前移+躯干直倾+头回正，头髋脚一线不驼背）；
  双腿相位差 0.5 严格交替；摆臂由双脚前后差驱动与对侧腿反相
  （反相率 0.96），肘约 90° 前后摆不横摆，持剑/盾手小摆、
  太刀/双手剑/长矛双手同向小幅协调摆、匕首收拳小摆。
- 稳态审计（4.3m/s）：腾空占比 0.31、步频 4.1 步/s、步长约 1.03m、
  支撑 0.17s/摆动 0.32s、髋高 [0.882,0.892] 起伏 1.0cm、
  前倾 [12.0,12.1]°、相位差 0.500、膝屈曲 [12,87]°、腿不可见帧 0。
- GIF screenshots/run-side.gif、对比 screenshots/run-compare.gif、
  接触表 run-side-contact.png；--demo/--real-demo 回归 0 脚本错误；
  Web 导出 pck 268068 字节。演示软件渲染帧率不代表真机。

## 2026-12-19 晚 音效分型+急停刹步+匕首正握+击剑+刃光拖尾（本地未托管）
- 音效分型（程序化 PCM 重做）：命中=布料撕裂 crackle+湿润切入（无金属泛音），
  突刺类=stab 布破+深湿入肉，拼刀招架=清脆金属（830–6644Hz 非谐泛音+摩擦扫频，
  频谱质心 2831Hz），剑身格挡=沉重 clang（934Hz），盾挡=闷木盾（634Hz 低频腔体），
  闪避=whoosh 扫频+衣料+落地擦（3845Hz）。触发按招式分类（突刺/横砍/盾击/踢击），
  闪避不再借脚步声。试听 screenshots/sfx_{parry,block,shield_block,hit,stab,dodge}.wav。
- 急停刹步：跑动中停下/接战触发刹步状态——相位时钟冻结不再扫腿，后脚按距离
  缩放时长收步（峰值脚速≈1.95m/s），前脚相对身体钉死撑地+脚跟滚动（在身前时），
  重心前移回正+髋部下沉吸收，双脚并拢站稳；身体相对坐标，接战移动不拖腿。
  审计：撑地脚速 0.004–0.005m/s、收步脚速峰值 1.95–1.96、腿角速度峰值
  5.0–7.2rad/s、落点误差 0。GIF screenshots/run-stop.gif。
- 匕首改正握刃指敌（覆盖反持）：四架势低伏指敌/正握护喉/侧身探刺/旋刀炫技，
  疾刺/横划/突袭刺/连刺/旋身割/影袭/旋刀翻转接回全部刃向敌，方向格挡正握封线。
  架势刃向朝前分量 0.93–1.00，真实战斗架势最小 0.891，刃尖离身体最小净空
  3.85×刃长（旋身割时刃相对躯干朝后属转身正常）。接触表 dagger-contact.png。
- 单手剑改击剑：侧身站位、刃尖指敌、后手朝后伸展平衡，四架势实战姿势/弓步
  前压/高位指喉/低位指腹；弓步突刺胯部前送+后手甩直，横砍从击剑架势发出，
  步伐前进后退滑步+交叉步侧移爆发；方向格挡小幅挑拨刃尖仍指敌。剑盾仍骑士式。
- 刃光拖尾：刃根-刃尖历史条带（0.15s 寿命、峰值 alpha 0.15/匕首 0.11、淡青白），
  只在出招挥动且刃速>2m/s 时采样，各武器适用；命中/招架/格挡/破防结算瞬间
  清空历史，轨迹在接触点断开。真实战斗断开 26 次。
- 真实战斗回归（匕首正握 vs 长矛，后半击剑 vs 剑盾）0 脚本错误；音效触发
  dodge6/stab7/hit1/parry6/block5/shield_block3/shield_bash3；GIF real-combat.gif。
  字体子集补击剑新字（339 字形零缺失）。Web 导出 pck 272868 字节，未托管。

## 2026-12-19 晚 音效质感重做（本地未托管，等 Hao 试听点头）
- Hao 判：命中要武侠剑砍身体、拼刀要生铁撞击/铸剑敲击、盾挡更厚重、
  闪身厚重轻拂。四音效（+stab 同步层次）程序化合成重做：
  hit=破风上扫→布裂 crackle 下滑→湿润入肉+肉感基频+一丝刃鸣（0.40s，
  低中频能量 27%→46%）；parry=锤打铁砧 thock+523–3136Hz 中频非谐泛音
  +颗粒粗粝噪声（0.62s，质心 2831→1148Hz，不再清脆电子）；
  shield_block=64→36Hz 木腔+128–384Hz 木敲+铁箍弱鸣+木板吱嘎（0.60s，
  质心 634→561Hz，RMS 0.184→0.204）；dodge=240→670→320Hz 沉稳风声
  +衣袂轻拂+风压低频（0.50s，质心 3845→1863Hz，不尖细）。
- 试听 screenshots/sfx_{hit,parry,shield_block,dodge}.wav，旧版备份
  screenshots/sfx_old/，四连听 sfx_compare_new.wav（砍/拼/盾/闪顺序）。
- --demo 回归完成，音效触发 hit2/parry2/shield_block3/dodge1 正常；
  Web 导出 pck 273748 字节。未托管。

## 2026-12-19 晚 双匕首成对双持 + 音效残忍/回音（本地未托管）
- 匕首改成对双持（武器名「双匕首」）：双手各持短匕首正握刃指敌，
  一只手在前对敌探刺/封线、另一只手收腰间蓄势；四架势右前左腰/
  左前右腰/右探左蓄/左前旋刀，流动前后手交换，左匕同网格同握持
  （柄穿左掌心），双刃各一条刃光拖尾，跑动/待机双拳收腰。
- 招式重做：双匕交刺（前手刺腰手跟进、收势换手）、双匕双划（交错
  双弧）、腰手突袭（前手封线腰手箭步上挑）、双匕连环（熟练，双手
  反相连刺连划）、旋身双划（精通）、影袭双杀（大师，双匕先后刺）；
  双刃交叉封挡（上挡交叉过头/中线 X 封/侧挡补位），闪避前手封线
  腰手蓄势反击；连击链更长、出手间隔再缩。熟练度解锁同步改名。
- 音效：砍击更残忍（骨裂两记+湿重撕裂+深层血肉 squelch+抽刃
  第二道撕裂+血沫尾，0.55s；突刺同步骨面刮擦），拼刀更金属带
  少许回音（泛音 523–5274Hz 拉满+85/170ms 两道短回声，0.85s，
  生铁颗粒保留）。试听 sfx_{hit,stab,parry}.wav、四连 sfx_compare_new.wav
  （砍/刺/拼顺序）。
- 验证：--dagger-demo 近景（接触表 dagger-contact.png，前手侧机位+
  左拳特写）双刃 blade_dir_local z≈0.91–0.96、总长 0.348m；
  --real-demo 真实战斗（双匕进攻 vs 长矛防反，后半击剑 vs 剑盾，
  正常 AI 不摆拍）交刺6/双划5/腰手突袭3/连环2/双杀2/旋刀2/闪避5，
  双刃自伤净空 min_clear 右3.62/左3.66、前手刃向朝前 min 右0.955/
  左0.878，0 脚本错误；--demo 回归通过；字体子集重打补腰/封等新字
  （322 字形零缺失）；Web 导出 pck 279908 字节。GIF real-combat.gif、
  接触表 real-contact.png。演示软件渲染帧率低，GIF 不代表真机。
  未托管，等 Hao 看 GIF/近景+试听点头。

## 2026-12-19 晚 倍速三档 + 战斗走位/撤离（本地未托管）
- 游戏速度只有 0.5倍 / 1倍 / 3倍三档：右上时钟下 HUD 三按钮切换、当前档
  金色，Engine.time_scale 缩放 delta，战斗/移动/昼夜全按倍速；命中顿帧
  按当前倍速比例压低（打击感效果，非速度档）。无其他玩家速度档位。
- 战斗中点击地面（敌人仍有仇恨）：点击点距敌人 ≤20 米 = 走位，保持
  combat 状态与对战架势、朝向/武器指敌，以对战步伐（剑盾2.3/匕首2.7/
  长矛2.2/其他2.45 m/s）绕位/拉距/贴近，走位中不主动攻击/反击/试探，
  读招方向格挡照常，到点恢复战斗 AI；点击点距敌人 >20 米 = 撤离，
  脱离战斗转身普通跑动，敌人追赶、拉开 >11 米仇恨脱离停追。
- 验证 --repos-demo（真实 _click_ground 路径：侧向绕位→拉距→0.5倍贴近
  →3倍绕侧→1倍点 26 米外撤离）：走位 4 次/撤离 1 次/脱战 1 次，走位
  朝敌 dot 均值 0.996、最小 0.982，步伐速度峰值 2.3 m/s；倍速实测
  游戏/真实时间比 1倍 0.85（软件渲染低帧+顿帧）、0.5倍 0.49、3倍 2.88。
  GIF screenshots/repos-combat.gif、接触表 repos-contact.png。--demo 回归
  0 脚本错误；字体子集重打（334 字形零缺失，补倍/走/撤等新字）；
  Web 导出 pck 371652 字节。演示软件渲染帧率不代表真机，未托管。

## 2026-12-19 晚 武器收纳 + 严格击剑 + 自动迎敌（本地未托管）
- 非战斗武器收纳：双手剑斜背背上剑身朝下不触地；双匕首挂腰间两侧
  刃朝下；剑盾交叉放背上（盾面朝后、剑斜压盾上剑身朝下）；太刀/
  单手剑挂左腰斜向后下；长矛斜背矛头越肩。进战斗自动拔出、脱战
  自动收回，拔/收有伸手探背/探腰动作与全局插值轨迹，非战斗双臂
  自然摆臂不再假装握持。收纳刃尖/杆尾最低高度审计（跑动中）：
  太刀0.24/双手剑0.36/单手剑0.28/剑盾0.68/双匕0.70/长矛0.59m，
  均不触地。接触表 screenshots/carry-contact.png。
- 单手剑严格击剑：侧身对敌人（躯干转开约45°、右肩领前）、持剑手
  在前刃尖对敌、后手朝后上方伸展、双手朝两侧张开少许；右脚在前
  脚尖对敌、左脚在后横置 L 形站位（后脚朝向差约1.2rad），双腿
  分开前后约0.7m、双膝弯曲，前进后退弹跳步不交叉不并拢，弓步
  突刺右前腿深弓、左后腿蹬直、胯前送。修正旧版右手持剑却左脚在前。
- 自动迎敌：敌人主动攻击且近距离（起手时<4.5m）或带仇恨逼近待机
  主角（<3m）时，主角自动拔武器展开架势就位朝敌，不等玩家点；
  撤离中被追上攻击同样触发，敌人攻击不被打断。
- 验证 --carry-demo（逐武器收纳跑动→单手剑收纳撤离被敌人近身攻击
  自动迎敌→正常 AI 对打）：auto_engage=1、draw_k=1、击剑分腿
  split_z=0.81、躯干侧身 ty=-0.78，0 脚本错误；GIF
  screenshots/carry-combat.gif。--demo 回归完成；Web 导出 pck
  372KB。演示软件渲染帧率不代表真机，未托管。

## 2026-12-19 晚 双匕平衡+手指关节+击剑展开+双手剑厚重/脏音效（本地未托管）
- 双匕平衡：出血叠层（最高5层持续掉血、1.7秒衰减）、被招架/格挡积累
  压制层（满5层下次格挡被震开破防）、贴身命中概率打断起手、闪避反击
  窗口0.95秒+连击链拉满、移速/出手优势、对长矛闪切入内圈+突袭抢距、
  绕盾缘压制。新增 --balance-demo 同级同打法真实AI逐武器40局：
  双匕 vs 太刀21/40、双手剑26/40、单手剑23/40、剑盾20/40、长矛14/40
  （长矛仍克双匕，但不明显吃亏；其余不无敌）。
- 手指关节：四指三指节分段卷握握把（近/中/远节+关节球+深色指褶环+
  指甲、长度粗细按指别），拇指两节+关节+指甲扣指背/压帽；六武器
  近景 hand-contact.png / hand-closeup.png。
- 单手剑架势按 Hao 原话：侧身对敌人、手臂展开、双腿分开、右手拿剑
  对着敌人、左手朝反方向举着（四架势+弓步/横砍全同步）。
- 双手剑厚重：整招放慢、蓄势四成沉髋拧腰、劈下加速、收势过冲沉身、
  全身发力链、命中顿帧/震屏最沉、新增 swing_heavy 低频风压声。
- 音效去优质卡通（参考暗黑破坏神/Kenshi）：泛音全非谐失谐、噪声颗粒
  断续、饱和失真+采样保持粗糙感、衰减更干、回声只留脏短反射、盾挡
  加木纤维劈裂、命中压掉干净正弦靠血肉噪声。试听 sfx_compare_new.wav
  （重剑风压→砍击→拼刀→盾挡→闪身）。
- 验证：--real-demo 真实战斗（前半双匕压制出血 vs 双手剑厚重挥砍，
  后半击剑展开 vs 剑盾）0脚本错误，GIF real-combat.gif；--demo 回归
  通过；字体子集补制/失/断等新字零缺失；Web 导出 pck 458196 字节。
  演示软件渲染帧率低，GIF 不代表真机。未托管，等 Hao 看/听点头。

## 2026-12-19 晚 长线根因修复（本地未托管）
- Hao 判「模型出问题、好几条长线」：长线是手指指褶环。根因 `_xf()`
  用 `Basis.from_euler(rot).scaled(scl)`——`scaled` 是全局轴缩放，
  旋转过的图元缩放不作用到自身轴：指褶环圆柱转 90° 后高度缩放
  0.0045 完全失效，1m 长单位圆柱原样伸出，每指 2 环重叠、每手
  4 条平行长线（Godot 实测 Basis.y 长度 scaled=1.0 / scaled_local
  =0.0045）。改 `scaled_local`（先缩放再旋转）一处根治，全项目
  旋转图元（指褶环/树枝/篝火木柴/刃尖压扁/指甲等）恢复设计尺寸。
- 刃光拖尾加刃尖单帧跳变 >1.5m 清历史，防切武器/收纳/重生时
  条带跨场景拉长线（拖尾本身审计正常：alpha≤0.15、接触断开）。
- 篝火长凳圆木恢复真尺寸后显巨型放射状，改切向摆放并收细收短
  （r0.125/长1.15m）。
- 验证：--hand-demo 六武器近景无长线（hand-closeup.png 重打）；
  --real-demo 真实战斗 105 帧 GIF real-combat.gif + 接触表
  real-contact.png 无长线/拉伸网格，leg-audit invisible_frames=0；
  --demo 回归完成 0 脚本错误（ALSA 无声卡报错为本机环境）；
  Web 导出 pck 447KB。演示软件渲染帧率不代表真机。未托管。

## 2026-12-19 晚 音效 v3 重做（本地未托管）
- Hao 判「音效根本没变」。诊断：①上一批脏音效在 21:36 托管之后才做、
  未托管，游戏里听到的仍是旧版；②旧合成链 tanh 高驱动（2.0–2.3）饱和
  + 窄共振噪声把所有声音压成同一味，调参数听感不变。
- v3 换缓冲式 DSP（`_sfx_buf/_sfx_tone/_sfx_noise/_sfx_click/_sfx_echo/
  _sfx_finish`）：4 阶 RBJ 带通/低通噪声层、音高下滑基频、非谐金属
  泛音组，只做峰值归一+轻压缩。五声频谱/时长/包络拉开：双手剑风压
  质心 2704→593Hz（0.55s 低频呼啸）、砍击低频能量 6%→57%（破风→
  布肉撕裂→三记骨裂→血肉 squelch→抽刃，0.70s 无金属）、拼刀能量
  91% 落 0.8–2.5kHz 金属区+三道回音长鸣 0.95s（旧版 47% 在低频）、
  盾挡质心 1432→151Hz（0.75s 木腔轰鸣）、闪身软起音衣袂峰值压低。
- A/B 试听：screenshots/sfx_ab_all.wav（五组旧→新，顺序风压/砍击/
  拼刀/盾挡/闪身）+ sfx_ab_<key>.wav 单组；旧版存 screenshots/sfx_prev/。
- 验证：--demo 0 脚本错误，parry/hit/stab/shield_block/dodge/block
  均实际触发；Web 导出成功。未托管，等 Hao 试听点头。

## 2026-12-19 晚 回马枪佯逃+压长枪+太刀弯刃+等级/人数切换（本地未托管）
- 长枪回马枪真佯逃：转身跑 0.85 秒拖枪诱追（飘字「佯逃…」），突然回身
  刺击（飘字「回马枪！」，总时长 1.55 秒、命中 1.18 秒）；大师高权重、
  精通小概率。演示中自然+强制共触发 4 次。
- 不削长枪，对手着重近身压迫：所有非长枪武器对长枪间合压到 1.48m
  （格挡/招架/闪避成功后 press 窗口 1.15 秒压到 1.30m、突进加速、
  绕侧切入）；格挡后顶杆前压不后退，闪避斜切入内圈，飘字「压枪近身！」。
  演示压枪触发 10 次。长矛本身拉距/拦拿/回马不变。
- 单手剑非执剑手自然化：左臂降低张开度（alz 1.14→0.80）、肘部自然
  弯曲（flx -0.07→-0.40），仍反向举着平衡但不僵硬。
- 音效 v4 打铁时代中世纪：拼刀叠锤砧 thock+铁砧低鸣+火星颗粒+石墙
  回音，砍击叠锁子甲环崩断+皮革撕裂+甲胄闷震，盾挡铁箍短鸣+甲环震，
  闪身皮甲摩擦+甲环轻响。A/B 试听 screenshots/sfx_ab_forge.wav
  （拼刀/砍击/盾挡/闪身，每组旧 v3→新 v4），旧版存 screenshots/sfx_v3/。
- 太刀刀身朝上弯曲：五段弯刃弧度肉眼可见（刃尖侧弯 0.16m），总长
  约 1.13m，比双手剑 1.49m 略短。
- HUD 右上新增：对战人数 1v1/1v2/2v2 按钮；「我·高手/新手」与
  「敌·轮换/高手/新手」等级切换按钮（立即作用于在场者，方便测试）。
- 多人对战：队友 AI 参战（绿血条）、第二敌人，目标分配最近敌对者+
  集火惩罚分开打+黏性不乱换，防重叠间距，点任意敌人开打/先打点中者，
  敌人全灭才重刷一波，相机取参战者重心。演示 --multi-demo：前半 2v2
  （玩家长矛+队友击剑 vs 太刀/剑盾），后半 1v2（玩家太刀压长矛+双匕），
  GIF screenshots/multi-combat.gif、接触表 multi-contact.png。
- 验证：--multi-demo 0 脚本错误（压枪 10/回马枪 4），--demo 回归通过
  （仅本机 ALSA 无声卡报错）；字体子集重打 323 字形零缺失；Web 导出
  pck 406964 字节。演示软件渲染帧率低，GIF 不代表真机。未托管。

## 2026-12-19 晚 击剑左手头高+回马枪实战+回旋斩范围+跳斩震退（本地未托管）
- 单手剑非执剑手抬起在头部附近：四架势左臂 alx 1.60–1.74/alz≈1.0/
  flx 0.84–0.98（上臂后抬、肘弯前臂上举），弓步突刺/横砍同步抬高；
  审计左手相对头中心 dy_max=+0.021m（架势采样，含换武器过渡低值）。
- 回马枪有实战意义：只在对方近身压迫（dist<2.15m 钻进内圈）才进
  选招池，远距不乱放；佯逃缩短为一两步（0.40s 约1.3m，总时长
  1.05s），追压者（press 窗口/出手中）防御概率被突袭压低；命中
  打断压迫+扎退踉跄+拉回间合，被招架/格挡也逼退 0.8m 清 press，
  被闪开同样断压迫节奏。反击窗口被压内圈 60% 出回马枪。
- 剑盾回旋斩范围攻击：命中帧周围 2.55m 内所有敌人逐个判定
  （被围时选招权重 14 主动解围）；姿态独立重做，smoothstep 整圈
  多转速、盾领旋护身、剑伸展最大半径、沉身起身波浪，华丽流畅。
- 双手剑跳斩·破军：精通（tier2）即可用，跃起更高（hy+0.50）；
  即使对方招架/格挡成功也震退 0.9m 失衡+0.55s 小破绽+震伤、
  无反击、盾反压不住；命中砸退 1.35m 重伤。
- 验证：--multi-demo 真实战斗 31s（2v2 长枪近身回马枪+队友击剑→
  1v2 剑盾被围回旋斩→1v1 跳斩 vs 死守剑盾→击剑左手），回马枪
  3 次（命中2/突袭判定2）、回旋斩范围×2 判定、跳斩被防震退 3 次，
  0 脚本错误；--demo 回归通过；字体子集重打 356 字形零缺失；
  Web 导出成功。演示软件渲染帧率不代表真机。未托管。

## 2026-12-19 深夜 六武器平衡自测+每武器花活招（本地未托管）
- 自测方法：--balance-demo 全武器两两（15 对），双方高手/精通 tier2/
  进攻打法、真实 AI 正常冷却判定、左右边逐局互换、每对 80 局
  （共 1200 局），另 --balance-tier=3 大师档每对 40 局复测。
- 改前矩阵总胜率：太刀38.0 双手剑42.5 单手剑34.0 剑盾60.5
  双匕53.0 长矛72.0（长矛碾压、单手剑/太刀弱）。
- 补强招：太刀「切落」拨杆压盾、单手剑「绕腕刺」绕盾缘枪杆、
  双手剑「卷杆突刺」锁枪压盾、双匕「贴杆滑入」钻长矛内圈；
  盾反改概率触发、回马枪降频降伤、各武器针对性微调。
- 每武器至少 4 花活（熟练度分级解锁，AI 按距离/被围/破绽/
  对手武器选招，收益随阶段提升：伤害×(1+0.07×(tier-1))、
  控制时长随 tier 增长）：
  太刀 摺上打手(打断开门)/切落/飞身踢/袈裟斩(被防震退)；
  双手剑 剑柄锤击(开门)/卷杆突刺/旋风斩/裂地横扫(范围解围震退)；
  单手剑 绕腕刺(手腕麻痹)/连续刺(抢节奏连刺)/半剑刺/飞身刺(位移抢内圈)；
  剑盾 勾盾开门/盾反/回旋斩/盾墙反推(范围震退解围)；
  双匕 贴杆滑入/割腱(减速+出血)/旋身双划/十字绞杀(出血+打断)；
  长矛 绊杆扫腿(减速拉距)/绕环连扎/抖枪花/毒龙出洞(贯刺震退)+回马枪。
  减速=移速×0.60 且攻击冷却恢复×0.62，持续 2.2+0.5×tier 秒。
- 改后 tier2 矩阵（行胜率%，列序 太/双/单/盾/匕/矛）：
  太刀 -- 51 49 44 52 56（总50.5）；双手剑 49 -- 56 46 42 45（47.8）；
  单手剑 51 44 -- 48 61 45（49.8）；剑盾 56 54 52 -- 50 51（52.8）；
  双匕 48 58 39 50 -- 49（48.5）；长矛 44 55 55 49 51 --（50.8）。
  全部对局 39–61%，总胜率 47.8–52.8%，克制轻微明确不碾压。
- 大师 tier3（40局/对）总胜率：太刀40.5 双手剑53.5 单手剑46.5
  剑盾56.5 双匕54.5 长矛48.5；个别对局 35/65（样本小、噪声大）。
- 验证：--real-demo 真实战斗（太刀切落/摺上/袈裟 vs 长矛回马枪→
  击剑绕腕/连续/飞身刺 vs 剑盾勾盾/盾墙反推）0 脚本错误，
  GIF screenshots/balance-fancy-combat.gif；--demo 回归通过；
  字体子集重打 386 字形零缺失；Web 导出成功 pck 499K。
  软件渲染帧率不代表真机。未托管，等 Hao 看 GIF 点头。

## 2026-12-19 深夜 赛博朋克+废土画面小样（本地未托管）
- Hao 参考图定画风：图1 等距霓虹市场街区（青色霓虹描边建筑/摊位招牌）、
  图2 黑暗废土城市夜景（低饱和+局部霓虹/火光）、图3/4 人物（面罩头盔
  发光眼/破烂长风衣披风/机械铠甲/太刀）；地形示意：复杂建筑遗迹分布
  外围、中央保留开放战斗区域。
- 场景：暗沥青十字街+霓虹路缘短段+水洼反光、平屋顶女儿墙青色霓虹
  描边+竖向灯管+屋顶空调/水箱/天线红灯、势力垂旗（左青右红）、六个
  市场摊位（黑市/义体维修/酒馆/当铺/补给/武器霓虹招牌字+篷沿灯带+
  地面光洒）、远景废土高楼剪影零星霓虹窗、城门改「余烬市集」红霓虹。
  起始时间 18:22 黄昏入夜，雾全档开、低饱和调色、流畅/均衡档辉光。
- 地形服务近战：中央半径约 9m 开放交战区无建筑高障碍；外围建筑群+
  摊位+城墙；战术地形贴边缘：四段腰高掩体墙（警示灯带）、北侧巷口
  残墙卡位、东北/西北两级台阶平台（高低差）、废墟柱/车骸/瓦砾绕行
  障碍、电线杆。注：当前无碰撞/高度判定系统，地形为布局视觉占位，
  碰撞与高低差收益后续接（不改战斗逻辑）。
- 人物：面罩+呼吸滤孔+目镜发光眼条（我方青/敌高手红/新手琥珀）、
  玩家头盔侧圆灯+天线、敌高手斗笠、机械胸甲/腹板/肩甲/臂甲/胫甲/
  膝甲分件+灯线、胸口发光核心、破烂长风衣后侧衣片垂小腿（前敞不藏
  腿）、腰包+背部斜挂轨（与武器收纳挂点对齐）、机械手套/战靴、势力
  脚底标识环、盾缘霓虹环、六武器刃口微光线（青/红/琥珀）。
- 设计规格核对：镜头 47° 斜俯视（40-50°内）、相机拉近人物占比放大；
  武器轮廓+刃光拖尾轨迹、命中火花/血液、格挡接触火花+受力反馈、
  对峙架势试探、群战防重叠间距、建筑遮挡半透明渐隐均为既有系统。
- 验证：--visual-demo 全景/战斗/近景截图 cyber-wide/combat/close.png、
  GIF cyber-combat.gif、接触表 cyber-contact.png，0 脚本错误；--demo
  回归通过；字体子集重打 397 字形零缺失（补招牌字）；Web 导出成功。
  演示软件渲染帧率低不代表真机。未托管，等 Hao 看图点头。
- 与参考图差距（如实）：程序化低多边形无手绘贴图/精灵，建筑细节密度、
  人物面部与布料质感远不及参考图；霓虹靠 unshaded+辉光，无真光照溢色
  （极速档无辉光）；风衣衣片静态不飘动。方向对了再投入贴图/资产层。

## 2026-12-19 深夜 Hao 贴图应用（本地未托管）
- Hao 发四张 ChatGPT 生成图：装备图集/建筑墙面/道具图集/地面。
  裁切 23 张入 assets/tex/（墙面整图+两张拼板、地面、摊位食/修/武、
  集装箱两型、MARKET 黑市招牌、货箱/油桶/废车/路障/发电机抠图、
  胸甲/破风衣/面罩/头盔/围巾/臂甲/腰包抠图、布料），单张 ≤640px，
  alpha 图转 WebP+边缘洪泛抠图，源文件合计约 0.9MB；导入改有损压缩
  (mode=1,q0.75)+mipmap，Web pck 445K→1.49MB（无损时曾 3.7MB）。
- 应用方式（面片式，非真 UV 模型贴图）：地面贴图平铺全场（撤扁平
  马路盒，中央开放区即废土街道）；建筑正面墙面整图立面片（黑市/修理
  霓虹在图内+同图自发光）两侧拼板片，材质入 occluder 一起渐隐；
  六摊位正面食/修/武立面片；城门集装箱墙片+MARKET 招牌片；掩体/
  巷口墙贴图片；车骸两侧抠图片；货箱油桶发电机路障抠图片置外围；
  人物胸甲正面片/破风衣背面片/面罩片/玩家头盔片/臂甲片/腰包片，
  发光眼条与胸口核心前移盖过面片。战斗逻辑与中央开放区未动。
- 局限（如实）：面片是平面贴在低模表面，侧面/转身时是纸片感，装备
  不随关节形变；地面平铺有重复图案；抠图边缘深色处略吃边；建筑
  立面与屋顶/侧墙衔接仍是低模。真模型 UV 贴图需建模展开，当前
  程序化低模做不到。
- 验证：--visual-demo 全景/战斗/近景/装备正面近景截图与 GIF
  (cyber-wide/combat/close/texclose.png, cyber-combat.gif,
  对比表 cyber-tex-compare.png) 0 脚本错误；--demo 回归通过；
  Web 导出成功 pck 1.49MB。软件渲染帧率不代表真机。未托管，
  等 Hao 看图点头。

## 2026-12-20 Hao 10 张新贴图应用（本地未托管）
- 废墟墙三型/沙土/石板/敌红黑装备/家具/自然/屋顶道具/沥青/金属地板/
  女性装备，裁切 33 张入 assets/tex/（抠图 WebP+边缘洪泛，地面/屋顶
  jpg，单张 ≤640px，有损导入+mipmap），Web pck 1.49MB→2.7MB。
- 地面分区轮换：中央沥青街道（标线在图内，撤旧虚线盒）、西北市场
  石板、东南金属地板、外围沙土；建筑正面四型/侧面四型/屋顶四型+
  屋顶道具五型按栋轮换；掩体/巷口废墟墙三型轮换+外围废墟墙段；
  平台金属地板面；东南篝火家具营地角（床桌平铺+椅货架油灯火炉立面）
  +西北货架油灯；枯树十字面片/岩石/杂草外围点缀。中央交战区清晰。
- 人物按势力：敌方红黑胸甲/披风/面具+高手斗笠面片，队友女性轻甲/
  斗篷/面罩/马尾发型片，玩家原装备。visual-demo 装备近景三人并排。
- 局限：仍面片式非真 UV；地面分区边缘硬切；斗笠/发型俯视偏暗。
- 验证：--visual-demo（流畅档）全景/战斗/三人装备近景+GIF 0 脚本
  错误，--demo 回归跑通，Web 导出成功。软件渲染帧率不代表真机。

## 2026-12-20 地面网格取消+HUD 按钮缩小（托管试玩）
- Hao：取消地面网格、重叠按钮变小不遮挡、试玩。撤青色路缘灯段
  （地面网格线来源）；HUD 全面缩小：标题面板 430x130→348x88、
  FPS 面板 300x72→190x46、倍速/人数键 58x40→46x26、高手新手键
  89x40→70x26、武器/打法键 60x42→56x28 字号 15→12（原文字溢出
  互相重叠，根因修复+clip_text）、提示条与右下画质昼夜键同步缩小。
- 验证：--visual-demo 截图 cyber-wide.png 网格消失、按钮无重叠
  无溢出，0 脚本错误；Web 导出 pck 2737428 字节，hosting-v2
  pck-b64 重打往返校验通过，loader PCK_BYTES 对齐。托管 slug
  kuang-ye-yu-jin-godotxiao-yang（含赛博废土贴图版一并上线）。
- 追加双指捏合（iPad）+滚轮缩放：cam_dist 7.0-24.0 钳制（最近
  47°俯角相机高约5.9m不穿地、最远人物仍清晰），战斗距离改
  cam_dist*0.75（默认 9.6 不变，战斗中缩放也生效）；单指轻点
  松手触发点击（双指落下取消点击防误移动），鼠标点击不变；
  关 emulate_touch/mouse 互模拟防重复点击。合成事件实测：滚轮
  12.8→11.52、捏合放大钳制 7.0、捏合缩小钳制 24.0。iPad 真机
  捏合未验，等 Hao 回报。
- 追加倍速改 0.25/0.5/1 三档（去掉 3 倍，默认 1 倍）。
- 追加 Hao 7 张贴图：门面八型贴建筑正面轮换、载具三型/街道设施
  九件/容器五件/武器展示四件点缀外围、路人 NPC 十三人站街区
  （静态面片不参与战斗）、势力装备（玩家军团/队友商会/敌方红黑·
  蛮族·教会轮换+对应头盔）、盾面贴武器图集盾。裁切 51 张 WebP
  有损导入，中央开放区保持清晰。注：新贴图须先 --import 生成
  ctex，自造 .import 哈希会导致加载失败白面（已根修）。

## 五项根修（2026-12-20，Hao 实测判贴图粗糙/标识圈方向错/死后无法重生/武器没贴皮/关节穿贴图，未托管）
- 贴图粗糙根因：默认极速档 scaling_3d=0.5 全屏糊 + 51/107 贴图无 mipmap + 地面单张 448px 拉伸 34m + 立面按楼体硬拉伸。修：默认流畅档，缩放 0.65/0.85/1.0，流畅以上 MSAA2x；全部贴图 mipmap+各向异性过滤，导入 lossy 0.75→0.85；地面分区平铺重复（每格约 3.8m）；门面按原图比例 fit 底边落地、侧墙平铺、NPC 按原图比例、废墟墙按面片比例重裁；大图从原图集模板匹配高清重裁（地面/墙 768→平铺后 512、胸甲 576、载具 768、废墟 800 等，源图每格原生约 330px 的门面/NPC 已是原生分辨率）。pck 3.38→6.0MB。
- 脚底标识环方向：TorusMesh 本在 XZ 平面贴地，旧版多转 PI/2 成竖环；玩家/敌人标识环、点击标记环去掉旋转，盾缘环改绕 Z 转与盾面一致。
- 死后无法重生：横幅写「点任意处重生」但 _click 死亡直接 return 无实现。新增 _revive_player：满血清状态回出生点、敌人重置一波，保留武器/熟练度/击杀；--fix-demo 走真实 _click 验证 dead→idle hp100。
- 武器贴皮：武器图集裁六件（wpn_skin_*.webp，抠底旋转刃朝上），双面 alpha 片贴六武器模型两面，长度/中心与柄尾-刃尖对齐，左手匕首同步。
- 关节穿贴图：肩甲旧固定躯干、手臂旋转穿过甲盒→改挂上臂关节随臂动并收小；胸甲宽 ≤0.46 避肩关节、披风收窄后移、腰包内收、面罩收薄、臂甲缩短避肘。
- 验证：--fix-demo（均衡档）全景/六武器近景/关节抬臂/标识环俯视/死亡点击重生截图 fix-*.png + fix-contact.png + fix-combat.gif，0 脚本错误；--demo 回归通过。软件渲染 FPS 不代表真机。

## 2026-12-20 人物 UV 化分件对比（本地未托管）
- 做法：人物装备平面面片（`_tex_quad`）全撤，改真 UV 分件模型。
  新增 `_uv_part`（锥台盒 ArrayMesh，两表面：前脸 UV 展开装备贴图
  alpha 剪影、侧/背面/顶底 UV 展开 cloth.jpg 布料图按势力染色，
  顶/底截面 taper 收腰 flare）与 `_uv_disc`（圆盘/锥面：盾面前盖
  平面 UV、侧环布料厚度边；红黑斗笠锥面平面投影 UV）。
- 覆盖：胸甲（五势力 fac_legion/guild/enemy/barbarian/church，前脸
  UV 裁贴图中心躯干区避图集两侧臂甲挤成围兜）、风衣/披风、腰包、
  肩甲（挂上臂关节随臂动）、臂甲（包前臂随肘动）、面罩、军团盔/
  蛮族骨盔/教会盔/女性马尾/红黑斗笠、盾面。发光眼条、胸口核心保留
  并贴到新前脸外。旧合并胸板/腹板撤（遮 UV 前脸）；斗笠几何只给
  红黑高手（蛮族/教会/队友不再叠斗笠）。战斗逻辑/六武器/打法/缩放/
  HUD/中央开放区未动。
- 对比：新增 `--uv-demo`（五势力并排同机位正面/侧面/背面站定 +
  玩家 vs 红黑真实 AI 战斗录帧），改前先拍基线再改模型同脚本重拍。
  接触表 screenshots/uv-compare-contact.png（左改前右改后四行），
  单图 uv-before/after-{front,side,back,combat}.png，真实战斗 GIF
  screenshots/uv-combat.gif（38 帧，正常 AI/冷却非摆拍）。注：改前/
  改后之间主线另有地面贴图/标识环/画质缩放修正并行落地，接触表里
  地面与脚下环的差异来自那批修正，非 UV 分件本身。
- 验证：--uv-demo/--visual-demo/--demo 均 0 脚本错误，战斗统计正常
  （招架/格挡/命中实际触发）；Web 导出成功 pck 6199256 字节。
  未托管、未 share，等 Hao 看对比图点头。软件渲染 FPS 1-2 不代表
  真机，不宣称流畅；DrawCall 对比机位约 446（分件两表面/件，
  每人约 10 件）。
- 局限（如实）：分件是锥台盒/圆盘低模，前脸贴图、侧面布料染色，
  不是手绘展开的完整角色模型；头盔/披风侧面仍偏方盒/板感，胸甲
  前脸裁中心区有横向拉伸；装备不随布料形变。纸片感（侧面一条线、
  背面无厚度）已消除，转身侧面/背面均有体积与贴图面。

## 肩球/武器荧光/全身包裹/暗红血（2026-12-20，Hao 追加，未托管）
- 肩膀圆球根因：躯干合并肩甲球露在 UV 肩甲外+肩关节球内侧露出。撤合并
  肩甲球/下沿/固定肩灯，UV 肩甲放大 0.21x0.19x0.24 包住关节，肩关节球
  缩至 0.72 藏入甲内，肩甲外侧加随臂荧光饰线。
- 武器荧光没体现根因：刃线厚 0.012 被夹在贴皮双面片 z=±0.010 之间。
  刃口线加厚 0.026+刃脊能量线+护手能量核心，HDR 1.3 倍细线辉光；
  挥砍轨迹改与武器同势力色、加色混合、峰值 alpha 0.19/匕首 0.15、
  寿命 0.15s、轨迹带从刃身 45% 起收窄，不光污染。
- 人物贴图没贴对/没包裹全身根因：胸甲贴图透明边透出染色内壁成蓝绿
  色块、四肢裸底色胶囊、底层躯干衣摆底色外露。修：装备贴图做不透明
  底版 *_op.webp（透明区填暗甲色，导入 lossy0.85+mipmap 同旧），胸甲
  放大 0.44 宽包住躯干且 UV 对齐各势力躯干区；新增 _uv_tube 圆筒 UV
  包裹大腿/小腿/上臂/前臂/腰裙（贴图绕圆周整圈）；侧面布料染色去饱和
  0.82+压暗，底层 coat 底色中性化。四面截图自查无裸色块。
- 血液：暗红细液滴（0.30,0.025,0.025）粒径 0.013x46 粒+暗红细雾，
  去自发光改湿润光泽，液体抛物线沉降。
- 验证：--uv-demo 五势力正面/侧面/背面+真实战斗 0 脚本错误，接触表
  screenshots/glow-wrap-contact.png，GIF glow-wrap-combat.gif；Web 导出
  成功 pck 6695752 字节。未托管等 Hao 点头。软件渲染 FPS 不代表真机。

## 技术美术重构验收街道 (2026-12-20, 未托管)
- 独立场景 `techart_test.tscn` / `scripts/techart_test.gd`, 不动 main.gd 玩法/存档。
- 人物优先导入 Hao 提供的 `assets/models/WastelandWarrior.glb` (源 .blend 在 user/files):
  17 骨 (root/pelvis/spine/chest/head/双臂三段/双腿三段), 28 个蒙皮网格全带 UV+权重,
  原生动画 Idle/Walk/Run/Combat_Guard/Melee_Attack; 无手指/脚趾/颈/锁骨骨, 无贴图(纯色材质x7)。
  缺失片段 (block/counter/dodge/hit/fall/getup/draw/probe) 由方向驱动烘焙骨骼关键帧补齐,
  AnimationTree 状态机 0.18s 交叉淡入。武器独立网格绑 hand-1 骨, 荧光刃口。
- 备选评估: CesiumMan (CC-BY) 约5头身扁盘头弃用; Soldier/Xbot (Mixamo, three.js 示例)
  比例达标带 Idle/Walk/Run, 存 assets/models 备选, 许可证说明见 LICENSE-Soldier.txt。
- 街道: 三栋模块化建筑 (正/侧/背/屋顶独立映射, 门/招牌/管道/空调/水箱/天线独立模块),
  派生法线图 assets/tex/normal/, 金属/布料/混凝土粗糙度金属度分离, 招牌自发光克制,
  45度正交俯视, 人行道/金属平台高差, 建筑遮挡半透明, 群战分离+攻击槽位轮换+侧翼包抄。
- 验收演示 `--techart-demo`: 正侧背/走/跑/90转身/对峙/挥砍格挡/反击闪避/命中/多人/倒地起身,
  截图 screenshots/techart_*.png, 接触表 techart-contact.png, GIF techart-combat.gif。
  已知短板: 人物材质偏白需压暗染色, 地面贴图偏忙, 建筑门模块有黑块待修, min_sep 实测 0.6m,
  脚滑仅按片段时长配速未逐帧量测, 未托管未扩世界, 等 Hao 看图点头。

## 技术美术街道第二轮修正 (2026-12-20, Hao 判方向对, 未托管)
- 人物发白根因: 环境光 0.75+太阳 1.5+作者材质金属度 0.72 反射环境色。
  环境光降 0.5、太阳 1.3、材质金属度钳 0.35; 玩家冷灰蓝/NPC 暖褐/
  敌人深红褐染色 (旧敌方乘色在灰甲上成粉, 已去粉)。
- UV 根因: WastelandWarrior.glb 无 TEXCOORD_0 通道 (上一轮"全带 UV"
  说法错误), 贴图只能采单像素成胸甲小黑块。tools/make_uv_glb.py
  生成平面投影 UV 派生模型 WastelandWarrior_uv.glb (原文件不动):
  胸甲/腹甲映射装备贴图中央甲片区左右拼合, 肩/臂/胫/腿/盔/面罩
  包围盒归一化, 服装世界尺度平铺。装备按部位贴势力贴图
  (玩家军团/NPC 商会/敌红黑+臂甲/布料)。
- 地面降忙降红: 派生 ground_calm.jpg/ground_stone_calm.jpg
  (去饱和 0.42/0.55+压暗+轻模糊), 平铺周期放大, 地面压暗。
  近景仍能看出 B-03 图案重复, 彻底解决需无缝地面图。
- 门模块黑块: 纯黑盒改纹理门板+门框+把手+门槛; 招牌整块发光条
  改细霓虹条。广角相机正交 12.5->14.2 目标北移, 屋顶不裁切。
- 群战间距: 分离改硬约束 (建筑推出后 4 次迭代全量推出, 量测在
  约束后), min_sep 实测 0.85m 达标 (本轮演示 1.64, 约束下限 0.85)。
- 脚滑逐帧量测: 软件渲染约 5fps 逐帧采样两次差 25% 不可用, 改
  离线 seek 片段 120Hz 采样脚骨支撑期后退速度中位数。实测走
  0.89m/s (步幅 0.5m/周期 1.03s)、跑 2.05m/s (0.77m/0.77s),
  片段本身是慢走慢跑, 旧配速 1.45/3.6 确实在滑; 现按实测配速
  无滑行但移动偏慢, 提速需给走/跑状态加 TimeScale 节点同步提
  动画与根速度 (下一轮可选)。探针: --stride-probe headless 量测。
- 验证: --techart-demo 16 截图 0 脚本错误, 接触表/GIF 更新。
  未托管未扩世界, 等 Hao 看图点头。软件渲染 FPS 不代表真机。

## 样板街区+新旧对照+GLB资源整合 (2026-12-20, 未托管未推广)
- 规格: 仅人物/骨骼/蒙皮/材质/动作视觉升级, 不推翻战斗系统。main.gd 未改
  (与 backup/legacy_2026-12-20/main.gd 逐字节一致); 旧模型/动画备份同目录,
  可回退。48 招时长/命中点从 _start_act 提取至 scripts/legacy_act_data.json,
  数值/判定/冷却/窗口不变。
- 新场景 sample_retarget.tscn / scripts/sample_retarget.gd (继承 techart 适配层):
  左旧立方体代理 (旧姿态方向数据驱动, 隐藏驱动代理可视化) / 右新骨骼蒙皮
  (方向驱动重定向烘焙, 不复制旧几何位置旋转; 武器绑 hand-1; AnimationTree
  0.18s 过渡), 同一旧时间轴对照: 对峙试探/面(0.62s,命中0.322s同步截图)/
  格挡/反击/闪避/受击/倒地/起身。
- Hao 资源包整合 (不另起项目): Wasteland_Town_Sample.glb 整栋作左楼
  (窗框门洞外部楼梯露台屋顶种植霓虹真实几何), Wasteland_Modular_Kit.glb
  12 模块拆分拼右楼 (卷帘门/门墙/窗墙两层/楼板/走廊/楼梯/灯管/种植箱/
  桌凳/空调); 灰绿混凝土/潮湿沥青贴图降采样入 assets/tex/embers_*.jpg
  作人行道/街道。图集未整张拉伸。城镇自带院地面隐藏用项目街道。
- 氛围: 55度斜俯视弱透视 FOV32, 灰绿/暗灰/褐低饱和 (饱和0.70/对比0.92),
  轻雾, 霓虹独立自发光+局部动态光 (青蓝轮廓/橙红店铺/暖黄生活), 无Bloom;
  地面积水/裂缝/落叶/杂草/污渍不规则细节避中央交战区。
- NPC 生活: 酒馆外对谈/屋顶种植/商店整理货箱/军人走动/居民平台休息。
- 碰撞/导航/遮挡: 建筑 AABB 不可行走区+遮挡材质渐隐 (城镇499材质复制收集);
  群战间距0.85硬约束同高层; 屋顶 NPC 不参与地面分离。楼梯为真实几何,
  可行走路径未接导航网格 (样板阶段如实标注)。
- 根因记录: GLB 内嵌点光强度 4891/5435 (KHR_lights_punctual 物理单位)
  直接导入整街爆光发白, 已压至 0.35/6m/衰减1.6。
- 验证: Xvfb 软件渲染实机跑通 8 截图 sample_01..08 + 接触表
  sample-contact.png + GIF sample-combat.gif, 0 脚本错误。软件帧率不代表真机。
  未托管, 等 Hao 看图点头再推广全世界/替换全部角色。
- 局限: 旧代理仍方块分段 (对照用); 新模型动作逐招适配目前覆盖代表招式,
  48 招全量逐一对照未完; GLB 两文件 13MB 包体未优化; 导航网格/楼梯通行未接。

## 样板+重定向托管 (2026-12-20, Hao 点头托管试玩)
- 入口改 sample_retarget.tscn 样板街道可试玩: 点地面/WASD 移动、Shift 跑、
  J/按钮挥砍 K格挡 空格闪避 (旧代理同步姿态)、滚轮/捏合缩放、相机跟随、
  FPS 显示、右上进入战斗小样/测试街道; 战斗小样返回按钮改样板街道。
  演示时间线保留为 --sample-demo (跑完退出+截图), 试玩模式不退出不截图。
- 包体优化: Town/Modular GLB 内嵌 PNG (1254) 转 1024 JPEG q82,
  两文件 13.6MB->3.68MB (原件 backup/glb-originals/); GLB 提取贴图与
  embers 地面改有损导入 (mode=1,q0.85); 导出排除 backup/tools/probe。
  Web pck 15,965,976 字节 (上一托管版 12.42MB, 增量为样板 GLB 几何/贴图)。
- 托管: hosting-v2 内嵌 pck-b64 重打往返校验, loader PCK_BYTES 对齐。
