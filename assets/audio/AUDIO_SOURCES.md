# 音效来源与许可证 (Issue #4, 2026-12-20)

全部为 freesound.org CC0 1.0 真录音 (页面标注可复制/修改/分发/商用,
无需许可)。原始 WAV 下载需 freesound 登录, 本轮使用官方 HQ 预览 MP3
(cdn.freesound.org/previews) 作为源, 切片/分层/变调/低通/RMS 规范增益
加工见 tools/make_audio.py。派生变体 (derived) 由同一录音变调/滤波生成,
如实标注, 不冒充独立录音。Kenney CC0 包本机下载被 403, 未使用。

| 用途 | freesound ID | 标题/作者 | 加工 |
|---|---|---|---|
| 石板脚步 step_stone | 813622 | Footsteps Stone/Rock/Concrete, SecureSubset | 6 切片 |
| 碎石脚步 step_gravel | 750797 | Gravel Footsteps 1, simonjeffery13 | 6 切片 |
| 沥青脚步 step_asphalt | 777606 | Footsteps boots run on asphalt, YannSauvin | 6 切片 |
| 金属脚步 step_metal | 208101 | Metal Steps, Phil25 | 6 切片 |
| 钢铁撞击 clash/block | 321481 | Metal Hit Clang, dslrguide | 切片+低通变调派生 |
| 剑刃撞击 clash | 326868/518992/568790/658736 | Sword Clash 系列, JohnBuhr/Amaiguri/Fenodyrie/courter | 切片 |
| 滑刃 slide | 530075 | Metal Scrape, magnuswaker | 切片+变调派生 |
| 挥空 swing | 59992/60026/22428 | Swosh Sword Swing/Whoosh, qubodup/kibibu | 3 录音变调/滤波派生轻重各 5-6 |
| 衣布 dodge/hit 层 | 555307/611276 | Foley Cloth Jacket, Nox_Sound / Clothes rustling running, xkeril | 切片分层 |
| 皮革 gear 层 | 584396/611460 | belt leather creaking, breadparticles / Creaking leather, guitargeorge-2 | 切片 |
| 护甲 gear/clank | 675817/616492 | metal armor helmet clanks, craigsmith / clank, Empiremonkey | 切片 |
| 木击 block/shield | 325274/319213 | Wood impact 2 / Wood Hitting wood | 切片+躯干层 |
| 躯干命中 hit/kick | 276600 | body_hit, insanity54 | 切片分层+变调派生 |
| 拔刀 draw | 107590 | sheath_sword, Qat | 切片+变调派生 |
| 风 amb_wind | 871969 | Generative Wind Gusts Loop, kkenny101 | 28s 循环交叉淡化 OGG |
| 工业电流 amb_industrial | 324665 | Electric machine hum, kentspublicdomain | 低通循环 OGG |
| 雨 amb_rain | 765980 | Rain ambience, SoundDesigner0101 | 低通循环 OGG |
| 远处人声 amb_crowd | 640254 | geroezemoes, gecop | 低通低音量循环 OGG |

格式: 短音效单声道 WAV 44.1kHz/16bit, RMS 规范 (战斗 -15~-19dB,
脚步 -21~-23dB, 衣布/装备 -23~-27dB), 软削波峰值 <=0.89;
长氛围立体声 OGG Vorbis q3。总量约 4.4MB。

## 音乐 (M2D)
Scott Buckley CC BY 4.0 四首 (The Long Dark / The Distant Sun /
Descent / Nightfall), 作者页源音频转 Ogg, 清单见
assets/music/LICENSES.md, 游戏内设置页署名。
