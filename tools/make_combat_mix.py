#!/usr/bin/env python3
"""真实自动战斗事件日志混音: screenshots/sfx_events.json (milestone demo
真实 AI 战斗触发, 非摆拍) -> 30s 战斗录音 wav。空间增益按事件音量,
氛围层风+工业低音量垫底。注: 这是事件日志离线混音, 不是声卡录制;
游戏内实际播放走 AudioStreamPlayer3D 同一变体/音量。"""
import json, subprocess, numpy as np, os
SR=44100
ev=json.load(open('screenshots/sfx_events.json'))
# 取事件最密的 30s 窗口 (六武器段)
best=(0,0)
for t,_,_,_ in ev:
    n=sum(1 for e in ev if t<=e[0]<t+30)
    if n>best[1]: best=(t,n)
t0=best[0]; print('window start',t0,'events',best[1])
out=np.zeros(int(32*SR),dtype=np.float32)
cache={}
def load(cat,vi):
    k=(cat,vi)
    if k not in cache:
        path=f'assets/audio/{cat}_{vi}.wav'
        if not os.path.exists(path): path=f'assets/audio/{cat}_0.wav'
        raw=subprocess.run(["ffmpeg","-v","error","-i",path,"-ac","1","-ar",str(SR),"-f","f32le","-"],capture_output=True).stdout
        cache[k]=np.frombuffer(raw,dtype=np.float32).copy()
    return cache[k]
for t,cat,vi,vol in ev:
    if not (t0<=t<t0+30): continue
    x=load(cat,vi)*10**(vol/20)*0.9
    st=int((t-t0)*SR); out[st:st+len(x)]+=x[:len(out)-st]
for amb,g in [('amb_wind',0.25),('amb_industrial',0.18)]:
    raw=subprocess.run(["ffmpeg","-v","error","-i",f'assets/audio/{amb}.ogg',"-ac","1","-ar",str(SR),"-f","f32le","-"],capture_output=True).stdout
    x=np.frombuffer(raw,dtype=np.float32)
    reps=int(np.ceil(len(out)/len(x))); out+=np.tile(x,reps)[:len(out)]*g
out=np.tanh(out)*0.89
d=(out*32767).astype(np.int16)
subprocess.run(["ffmpeg","-v","error","-y","-f","s16le","-ar",str(SR),"-ac","1","-i","-","-c:a","pcm_s16le","screenshots/combat_mix_30s.wav"],input=d.tobytes(),check=True)
print('screenshots/combat_mix_30s.wav rms',round(20*np.log10(np.sqrt(np.mean(out**2))+1e-9),1),'peak',round(float(np.max(np.abs(out))),2))
