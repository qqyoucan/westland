#!/usr/bin/env python3
"""v0.8 真实拟音选材剪辑: Hao 上传 CC0 包 weapons-apparel (127 wav)
-> assets/audio/foley/<cat>_<i>.ogg (只选需要的, mono 44.1k ogg q5)
做法: onset 对齐截段 + 淡出 + 峰值归一 + 类别 EQ(ffmpeg) + 混层/变调派生。
缺口派生: 真挥空破风=arrow-feathers/unsheathe 短切带通; 肉体命中=
thermos-hit 低沉撞击(仅1个源, 变调+EQ 派生4变体)叠轻刀刃 clash 高通层。
用法: python3 tools/make_foley.py <zip路径>
"""
import subprocess, sys, zipfile, io, os
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio", "foley")
_cache = {}

def load(zf, name):
    if name not in _cache:
        raw = zf.read("sfx/" + name)
        p = subprocess.run(["ffmpeg", "-v", "error", "-i", "pipe:0", "-ac", "1",
                            "-ar", str(SR), "-f", "f32le", "-"],
                           input=raw, capture_output=True, check=True)
        _cache[name] = np.frombuffer(p.stdout, dtype=np.float32).copy()
    return _cache[name]

def seg(zf, name, dur, start=None, pitch=1.0):
    x = load(zf, name)
    if start is None:  # onset: 首个超过峰值12%的采样, 回退5ms
        peak = np.abs(x).max()
        idx = int(np.argmax(np.abs(x) > peak * 0.12))
        start = max(0.0, idx / SR - 0.005)
    a = int(start * SR)
    x = x[a:a + int(dur * SR * pitch) + 1]
    if pitch != 1.0 and len(x) > 2:  # 变调(重采样)
        n = int(len(x) / pitch)
        x = np.interp(np.linspace(0, len(x) - 1, n), np.arange(len(x)), x).astype(np.float32)
    return x

def finish(x, peak_db=-3.0, fade=0.06):
    if len(x) == 0:
        return x
    n = min(len(x), int(fade * SR))
    x = x.copy()
    x[-n:] *= np.linspace(1, 0, n, dtype=np.float32) ** 1.5
    x[:int(0.003 * SR)] *= np.linspace(0, 1, int(0.003 * SR), dtype=np.float32)
    peak = np.abs(x).max()
    if peak > 0:
        x *= (10 ** (peak_db / 20.0)) / peak
    return x

def mix(*layers):  # (array, gain, delay_s)
    total = max(len(a) + int(d * SR) for a, g, d in layers)
    out = np.zeros(total, dtype=np.float32)
    for a, g, d in layers:
        o = int(d * SR)
        out[o:o + len(a)] += a * g
    return out

def encode(x, path, eq=""):
    pcm = np.clip(x, -1, 1).astype(np.float32).tobytes()
    cmd = ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "pipe:0"]
    if eq:
        cmd += ["-af", eq]
    cmd += ["-c:a", "libvorbis", "-q:a", "5", path]
    subprocess.run(cmd, input=pcm, check=True)

def main():
    zf = zipfile.ZipFile(sys.argv[1])
    os.makedirs(OUT, exist_ok=True)
    for f in os.listdir(OUT):
        os.remove(os.path.join(OUT, f))
    jobs = []  # (cat, [ (samples, eq) ... ])

    # 挥空破风(派生): feathers 羽毛破风 + unsheathe 短切, 带通去金属感
    whoosh_eq = "highpass=f=900,lowpass=f=6500"
    jobs.append(("whoosh_light", [
        (seg(zf, "arrow-feathers-03.wav", 0.22), whoosh_eq),
        (seg(zf, "arrow-feathers-01.wav", 0.26, pitch=1.08), whoosh_eq),
        (seg(zf, "knife-unsheathe-02.wav", 0.20, pitch=1.15), whoosh_eq),
        (seg(zf, "arrow-feathers-02.wav", 0.24, start=0.10, pitch=1.12), whoosh_eq),
    ]))
    jobs.append(("whoosh_heavy", [  # 重刃/长矛: 更低更长
        (seg(zf, "seax-unsheathe-03.wav", 0.34, pitch=0.88), "highpass=f=500,lowpass=f=5200"),
        (seg(zf, "seax-unsheathe-01.wav", 0.34, pitch=0.85), "highpass=f=500,lowpass=f=5200"),
        (seg(zf, "knife-unsheathe-03.wav", 0.32, pitch=0.90), "highpass=f=500,lowpass=f=5200"),
        (seg(zf, "arrow-feathers-01.wav", 0.36, pitch=0.82), "highpass=f=450,lowpass=f=4800"),
    ]))
    # 命中肉体(派生): thermos-hit 低沉撞击变调 + 轻刀刃层(clash 高通小音量)
    blade = ["sword-knife-clash-14.wav", "sword-knife-clash-15.wav",
             "sword-knife-clash-16.wav", "sword-knife-clash-29.wav"]
    jobs.append(("hit_flesh", [
        (mix((seg(zf, "sword-thermos-hit-01.wav", 0.42, pitch=p), 1.0, 0),
             (seg(zf, blade[i], 0.16), 0.16, 0.005)),
         "lowpass=f=4200")
        for i, p in enumerate([0.90, 0.97, 1.04, 1.10])
    ]))
    jobs.append(("stab_flesh", [  # 突刺: 撞击更短 + unsheathe 刃声更明显
        (mix((seg(zf, "sword-thermos-hit-01.wav", 0.30, pitch=p), 0.9, 0),
             (seg(zf, u, 0.22), 0.30, 0)),
         "lowpass=f=5500")
        for p, u in [(1.02, "knife-unsheathe-04.wav"), (1.08, "seax-unsheathe-01.wav"),
                     (0.96, "knife-unsheathe-02.wav")]
    ]))
    # 格挡清脆金属: 短亮 clash 截段
    jobs.append(("clash", [
        (seg(zf, n, 0.50), "highpass=f=700")
        for n in ["sword-knife-clash-33.wav", "sword-knife-clash-29.wav",
                  "sword-knife-clash-42.wav", "sword-knife-clash-28.wav",
                  "sword-knife-clash-30.wav", "sword-knife-clash-38.wav"]
    ]))
    # 重刃格挡/重拼: 长低 clash 截段降调
    jobs.append(("clash_heavy", [
        (seg(zf, n, 0.70, pitch=0.92), "highpass=f=400,lowpass=f=8000")
        for n in ["sword-knife-clash-04.wav", "sword-knife-clash-05.wav",
                  "sword-knife-clash-09.wav", "sword-knife-clash-12.wav"]
    ]))
    # 拼刀摩擦(只在招架/拼刀叠加): scrape 中段
    jobs.append(("scrape", [
        (seg(zf, "sword-table-leg-scrape-02.wav", 0.34, start=0.14), "highpass=f=1200,lowpass=f=9000"),
        (seg(zf, "sword-table-leg-scrape-03.wav", 0.34, start=0.12), "highpass=f=1200,lowpass=f=9000"),
        (seg(zf, "sword-thermos-scrape-04.wav", 0.32, start=0.05), "highpass=f=1500,lowpass=f=9500"),
        (seg(zf, "sword-thermos-scrape-05.wav", 0.32, start=0.16), "highpass=f=1500,lowpass=f=9500"),
    ]))
    # 盾挡闷击(派生): thermos 低通闷撞 + dull clash
    jobs.append(("block_shield", [
        (mix((seg(zf, "sword-thermos-hit-01.wav", 0.40, pitch=p), 1.0, 0),
             (seg(zf, c, 0.30), 0.22, 0.004)),
         "lowpass=f=2600")
        for p, c in [(0.86, "sword-knife-clash-13.wav"), (0.92, "sword-knife-clash-20.wav"),
                     (0.98, "sword-knife-clash-24.wav"), (1.03, "sword-knife-clash-25.wav")]
    ]))
    # 脚步: 走(boots-step 全段) / 跑(jump 落地重) / 战斗碎步(短截+去低频, 更轻)
    jobs.append(("step_walk", [
        (seg(zf, f"boots-leather-step-0{i}.wav", 0.42), "lowpass=f=6000") for i in range(1, 5)
    ]))
    jobs.append(("step_run", [
        (seg(zf, "boots-leather-jump-01.wav", 0.40, pitch=1.05), "lowpass=f=6500"),
        (seg(zf, "boots-leather-jump-03.wav", 0.40, pitch=1.08), "lowpass=f=6500"),
        (seg(zf, "boots-leather-jump-02.wav", 0.42, start=0.30, pitch=1.10), "lowpass=f=6500"),
        (seg(zf, "boots-leather-step-02.wav", 0.38, pitch=1.12), "lowpass=f=6500"),
    ]))
    jobs.append(("step_combat", [
        (seg(zf, f"boots-leather-step-0{i}.wav", 0.26, pitch=1.10), "highpass=f=350,lowpass=f=5500")
        for i in [2, 4, 1, 3]
    ]))
    # 皮革装备: 包扎/搜刮/换装
    jobs.append(("gear_leather", [
        (seg(zf, n, 0.55), "lowpass=f=7000")
        for n in ["sheath-squeeze-01.wav", "quiver-leather-squeeze-05.wav",
                  "sheath-squeeze-02.wav", "quiver-leather-squeeze-07.wav",
                  "belt-buckle-05.wav"]
    ]))
    # 拔刀/换武器/解锁确认
    jobs.append(("draw", [
        (seg(zf, n, 0.55), "highpass=f=600")
        for n in ["knife-unsheathe-03.wav", "seax-unsheathe-03.wav",
                  "knife-unsheathe-04.wav", "seax-unsheathe-01.wav"]
    ]))
    jobs.append(("sheathe", [
        (seg(zf, n, 0.50), "highpass=f=500,lowpass=f=8000")
        for n in ["knife-sheathe-02.wav", "seax-sheathe-05.wav", "knife-sheathe-03.wav"]
    ]))
    # 闪身: feathers 软破风 + 皮革轻响
    jobs.append(("dodge", [
        (mix((seg(zf, "arrow-feathers-01.wav", 0.30, pitch=p), 0.8, 0),
             (seg(zf, "quiver-leather-squeeze-08.wav", 0.30), 0.25, 0.02)),
         "highpass=f=700,lowpass=f=6000")
        for p in [1.05, 1.12, 0.98]
    ]))
    # UI: belt buckle 金属小扣(真实, 非卡通)
    jobs.append(("ui", [
        (seg(zf, n, 0.28), "highpass=f=900")
        for n in ["belt-buckle-01.wav", "belt-buckle-04.wav", "belt-buckle-05.wav"]
    ]))

    total = 0
    for cat, variants in jobs:
        for i, (x, eq) in enumerate(variants):
            peak = -9.0 if cat.startswith("step_") else -3.0
            path = os.path.join(OUT, f"{cat}_{i}.ogg")
            encode(finish(x, peak_db=peak), path, eq)
            total += os.path.getsize(path)
            print(cat, i, os.path.getsize(path), f"{len(x)/SR:.2f}s")
    print("TOTAL", total, "bytes", sum(len(v) for _, v in jobs), "files")

if __name__ == "__main__":
    main()
