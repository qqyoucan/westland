#!/usr/bin/env python3
"""Issue #4 音效加工: CC0 真录音 (freesound HQ 预览, 原 WAV 需登录) 切片
变体 + 分层拟音 -> assets/audio/*.wav (单声道 44.1k/16bit) 与氛围 OGG。
来源/许可证见 assets/audio/AUDIO_SOURCES.md。原始预览放 /tmp/sfxsrc/raw。
加工: 起音检测切片、淡入淡出、RMS 规范增益+峰值上限、变调/低通派生
变体 (如实标注 derived)、分层 (盾=木+躯干闷响, 命中=躯干+衣布+甲环)。
"""
import subprocess, os, sys, math
import numpy as np

RAW = "/tmp/sfxsrc/raw"
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
SR = 44100
os.makedirs(OUT, exist_ok=True)
_cache = {}

def load(sid, maxdur=90.0, stereo=False):
    key = (sid, maxdur, stereo)
    if key in _cache: return _cache[key]
    ch = 2 if stereo else 1
    cmd = ["ffmpeg","-v","error","-t",str(maxdur),"-i",f"{RAW}/{sid}.mp3",
           "-ac",str(ch),"-ar",str(SR),"-f","f32le","-"]
    raw = subprocess.run(cmd, capture_output=True, check=True).stdout
    x = np.frombuffer(raw, dtype=np.float32).copy()
    if stereo: x = x.reshape(-1, 2)
    _cache[key] = x
    return x

def onsets(x, n, min_sep=0.32, dur=0.4):
    """包络峰值起音: 局部极大 + 相对阈值, 返回时间排序的 n 个最强事件"""
    hop = 256
    m = len(x)//hop
    env = np.sqrt(np.mean(x[:m*hop].reshape(m,hop)**2, axis=1)+1e-12)
    # 平滑 ~30ms
    k = 5
    env_s = np.convolve(env, np.ones(k)/k, mode="same")
    win = max(int(0.08*SR/hop), 1)
    cand = []
    for c in range(m):
        t = c*hop/SR
        if t + min(dur, 0.25) > len(x)/SR: continue
        if env_s[c] < np.max(env_s)*0.15: continue
        lo, hi = max(0,c-win), min(m,c+win)
        if env_s[c] >= np.max(env_s[lo:hi]):
            # 起音点回退到峰前包络升起处
            j = c
            while j > 0 and env_s[j-1] > env_s[c]*0.25 and c-j < win:
                j -= 1
            cand.append((env_s[c], j*hop/SR))
    cand.sort(reverse=True)
    picked = []
    for _, t in cand:
        if all(abs(t-p) > min_sep for p in picked):
            picked.append(t)
            if len(picked) >= n: break
    return sorted(picked)

def slice_at(x, t, dur, pre=0.008):
    i0 = max(int((t-pre)*SR), 0); i1 = i0 + int(dur*SR)
    seg = x[i0:i1].copy()
    if len(seg) < int(dur*SR): seg = np.pad(seg, (0, int(dur*SR)-len(seg)))
    return seg

def fade(seg, fin=0.004, fout=0.06):
    seg = seg.copy()
    ni, no = int(fin*SR), int(fout*SR)
    if ni: seg[:ni] *= np.linspace(0,1,ni)
    if no: seg[-no:] *= np.linspace(1,0,no)**1.5
    return seg

def lowpass(x, fc):
    a = 1-np.exp(-2*math.pi*fc/SR); y = np.empty_like(x); acc = 0.0
    for i,v in enumerate(x):
        acc += a*(v-acc); y[i] = acc
    return y

def highpass(x, fc):
    return x - lowpass(x, fc)

def pitch(x, ratio):
    n = int(len(x)/ratio)
    return np.interp(np.linspace(0,len(x)-1,n), np.arange(len(x)), x).astype(np.float32)

def norm(seg, rms_db, peak_cap=0.89):
    rms = np.sqrt(np.mean(seg**2)+1e-12)
    seg = seg * (10**(rms_db/20)/rms)
    # 软削波而非峰值缩放: 瞬态峰不把整段 RMS 压没 (旧合成廉价感来源之一)
    return peak_cap*np.tanh(seg/peak_cap)

def save_wav(name, seg):
    seg = np.clip(seg, -1, 1)
    data = (seg*32767).astype(np.int16)
    path = os.path.join(OUT, name+".wav")
    subprocess.run(["ffmpeg","-v","error","-y","-f","s16le","-ar",str(SR),"-ac","1",
                    "-i","-","-c:a","pcm_s16le",path], input=data.tobytes(), check=True)
    rms = 20*math.log10(np.sqrt(np.mean(seg**2))+1e-9)
    print(f"{name}.wav dur={len(seg)/SR:.2f}s rms={rms:.1f}dB peak={np.max(np.abs(seg)):.2f}")
    return name

def variants(cat, segs, rms_db, fout=0.06):
    for i, seg in enumerate(segs):
        save_wav(f"{cat}_{i}", norm(fade(seg, fout=fout), rms_db))

def slices(sid, n, dur, maxdur=90.0, min_sep=0.32):
    x = load(sid, maxdur)
    ts = onsets(x, n, min_sep=min_sep, dur=dur)
    if not ts:  # 短录音整段即一个事件 (挥空 0.42s)
        ts = [max(np.argmax(np.abs(x))/SR - 0.06, 0.0)]
    print(f"  src {sid}: onsets {[round(t,2) for t in ts]}")
    return [slice_at(x, t, dur) for t in ts]

def layer(a, b, gain_b=0.5, delay=0.0):
    n = max(len(a), len(b)+int(delay*SR))
    out = np.zeros(n, dtype=np.float32); out[:len(a)] += a
    d = int(delay*SR); out[d:d+len(b)] += b*gain_b
    return out

# ---------- 挥空: 竹棍/剑挥真录音, 轻重靠变调+低通派生 ----------
swing_src = slices(59992,1,0.42) + slices(60026,1,0.49) + slices(22428,1,0.45)
# 3 条真录音 x 变调/滤波派生 6 变体 (derived, 见 AUDIO_SOURCES)
variants("swing_light", [pitch(highpass(swing_src[i%3],180), r) for i,r in
         enumerate([1.0,0.94,1.06,1.14,0.88,1.2])], -19)
variants("swing_heavy", [lowpass(pitch(swing_src[i%3],r), 2600) for i,r in
         enumerate([0.66,0.72,0.6,0.76,0.64])], -16, fout=0.10)
# ---------- 钢刃撞击/滑刃 ----------
clash_src = (slices(326868,1,0.6) + slices(518992,2,0.6,20) +
             slices(568790,1,0.6,40) + slices(321481,1,0.52) +
             slices(658736,1,0.6,60))
variants("clash", clash_src, -15, fout=0.12)
_slide = slices(530075,2,0.45)
variants("slide", [pitch(_slide[i%len(_slide)], r) for i,r in enumerate([1.0,0.9,1.1,0.82])], -22)
# ---------- 格挡: 钢铁闷撞(低通变调)+木击 ----------
block_src = [lowpass(pitch(s,0.82),3200) for s in slices(321481,1,0.45)] + \
            slices(325274,2,0.45) + slices(319213,2,0.45,20)
variants("block", block_src, -16)
# ---------- 盾: 木击+躯干闷响分层 ----------
wood = slices(325274,3,0.55) + slices(319213,3,0.55,20)
body = slices(276600,2,0.5)
variants("shield_block", [layer(w, lowpass(body[i%len(body)],500), 0.55) for i,w in enumerate(wood)], -15)
variants("shield_bash", [layer(lowpass(body[i%len(body)],700), wood[i%len(wood)], 0.5) for i in range(4)], -15)
# ---------- 命中: 躯干+衣布+甲环轻层 (无挥空前置) ----------
cloth = slices(555307,4,0.5,20) + slices(611276,2,0.5,20)
clank = slices(616492,1,0.4) + slices(675817,2,0.4,20)
hit_segs = []
for i in range(6):
    s = layer(body[i%len(body)], highpass(cloth[i%len(cloth)],300), 0.35)
    s = layer(s, clank[i%len(clank)], 0.16, delay=0.015)
    hit_segs.append(s)
variants("hit", hit_segs, -15)
variants("stab", [layer(highpass(cloth[i%len(cloth)],400), lowpass(body[i%len(body)],600), 0.4)[:int(0.38*SR)]
                  for i in range(5)], -17)
variants("kick_hit", [lowpass(pitch(body[i%len(body)],r),900) for i,r in enumerate([0.85,0.78,0.92,0.82])], -15)
# ---------- 闪身衣布 / 装备晃动 / 拔刀 ----------
variants("dodge", [highpass(s,220) for s in cloth[:5]], -23, fout=0.10)
gear_src = slices(675817,3,0.45,20) + slices(584396,2,0.45,20) + slices(611460,1,0.45,20)
variants("gear", gear_src, -26)
_draw = slices(107590,1,0.5)
variants("draw", [pitch(_draw[0], r) for r in [1.0,0.92,1.08]], -20)
variants("ui", [clank[0][:int(0.18*SR)], clank[1][:int(0.18*SR)]], -28)
# ---------- 脚步四地面 (实际落地触发, 见 main.gd _play_step) ----------
variants("step_asphalt", slices(777606,6,0.30), -21)
variants("step_stone", slices(813622,6,0.30), -21)
variants("step_gravel", slices(750797,6,0.32), -21)
variants("step_metal", slices(208101,6,0.32), -22)

# ---------- 氛围 OGG: 风/工业电流/雨/稀疏远处人声, 30s 循环交叉淡化 ----------
def ambience(name, sid, start, dur=30.0, rms_db=-30, lp=None):
    x = load(sid, start+dur+5, stereo=True)
    i0 = int(start*SR); seg = x[i0:i0+int(dur*SR)].copy()
    if lp:  # 单极点低通 (逐声道)
        a = 1-np.exp(-2*math.pi*lp/SR)
        for c in range(2):
            acc = 0.0
            for i in range(len(seg)):
                acc += a*(seg[i,c]-acc); seg[i,c] = acc
    xf = int(2.0*SR)  # 首尾交叉淡化做无缝循环
    w = np.linspace(0,1,xf)[:,None]
    seg[:xf] = seg[:xf]*w + seg[-xf:]*(1-w)
    seg = seg[:-xf]
    rms = np.sqrt(np.mean(seg**2)+1e-12)
    seg *= 10**(rms_db/20)/rms
    seg = np.clip(seg, -0.89, 0.89)
    data = (seg*32767).astype(np.int16)
    path = os.path.join(OUT, name+".ogg")
    subprocess.run(["ffmpeg","-v","error","-y","-f","s16le","-ar",str(SR),"-ac","2",
                    "-i","-","-c:a","libvorbis","-q:a","3",path],
                   input=data.tobytes(), check=True)
    print(f"{name}.ogg dur={len(seg)/SR:.1f}s rms={rms_db}dB size={os.path.getsize(path)}")

ambience("amb_wind", 871969, 20.0, rms_db=-29)
ambience("amb_industrial", 324665, 0.3, dur=4.0, rms_db=-33, lp=2400)
ambience("amb_rain", 765980, 30.0, rms_db=-34, lp=5200)
ambience("amb_crowd", 640254, 40.0, rms_db=-36, lp=1600)
print("done ->", OUT)
