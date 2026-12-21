# 《霓虹余烬》夜市样板

2.5D 赛博朋克近战动作，《旷野余烬》姐妹作。2026-12-21 Hao 批准立案，
第一版只做夜市画风样板截图，先确认、未点头不托管不扩系统。
立案规格见 `DESIGN.md`。

## 运行 / 截图

```bash
# 首次先导入资源
godot --headless --import --path .
# 主截图 1920x1080
xvfb-run -a godot --path . \
  --resolution 1920x1080 -- --shot=$PWD/screenshots/neon-nightmarket.png
# 近景
xvfb-run -a godot --path . \
  --resolution 1920x1080 -- --closeup --shot=$PWD/screenshots/neon-closeup.png
```

## 复用资产

- `scripts/lowpoly_actor.gd`：复制自主线 godot-sample（七头身弱关节 LowPoly），
  仅改 `_box` 为逐件绘制（样板人物少；正式版再搬 MultiMesh 合批）。
- `assets/font_sc.otf`、混凝土/沥青/摊位/油桶贴图：复制自主线 assets。
- 条纹雨棚/海报/涂鸦/卷帘/石板/木箱/菜单贴图：`tools/make_textures.py` 程序化生成（克制低饱和）。
- 《旷野余烬》主线工程未做任何改动。

## 当前状态（2026-12-21 立项 v0.1）

- 已完成：立案文档 `DESIGN.md`、夜市画风样板场景（Godot 4.8 正交等距）、
  主图与近景截图（本地 `screenshots/neon-nightmarket.png`、`neon-closeup.png`）。
- 未完成/未验证：尚不可玩（无点击移动/战斗接入）、未托管、iPad/手机真机未测，
  不宣称流畅。画风与参考图差距、缺素材清单见 `DESIGN.md`。
- 二进制资产（20 张贴图/字体/2 张截图）已于 2026-12-21 经浏览器直传仓库
  （commit f7e869d/97c5b37/d237763），clone 后导入即可运行样板；增量包
  `neon-assets-v0.1.zip` 在 Google Drive 留作备份。
- 下一步：等 Hao 与外部审查确认画风后，再做可走夜市街 + 点击移动/点敌人
  自动战斗接 48 招判定 + 受伤昏迷被抢闭环。未经确认不扩系统。
- 审查分工：ChatGPT 负责技术支持/审查/验收，Muse 负责主开发/整合/发布；
  每轮在 Issues 反馈结果、测试与未解决问题。
