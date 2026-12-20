from PIL import Image
import random, math, os
random.seed(7)
os.makedirs("/home/hatch/workspace/games/godot-sample/assets/pbr/skin",exist_ok=True)
tones={"male":(199,148,112),"female":(219,166,133),"strong":(184,133,102)}
S=512
# tileable value noise
def noise_grid(n):
 g=[[random.random() for _ in range(n)] for __ in range(n)]
 def f(x,y):
  fx,fy=x*n,y*n; ix,iy=int(fx)%n,int(fy)%n; tx,ty=fx-int(fx),fy-int(fy)
  tx=tx*tx*(3-2*tx); ty=ty*ty*(3-2*ty)
  a=g[iy][ix];b=g[iy][(ix+1)%n];c=g[(iy+1)%n][ix];d=g[(iy+1)%n][(ix+1)%n]
  return a+(b-a)*tx+(c-a)*ty+(a-b-c+d)*tx*ty
 return f
n1,n2,n3=noise_grid(8),noise_grid(32),noise_grid(128)
height=[[0.55*n1(x/S,y/S)+0.3*n2(x/S,y/S)+0.15*n3(x/S,y/S) for x in range(S)] for y in range(S)]
for body,tone in tones.items():
 diff=Image.new("RGB",(S,S)); norm=Image.new("RGB",(S,S)); orm=Image.new("RGB",(S,S))
 dp=diff.load(); np_=norm.load(); op=orm.load()
 for y in range(S):
  for x in range(S):
   h=height[y][x]; pore=0.92+0.13*h
   # subtle warm blotching + freckle-ish speckle
   warm=1+0.05*(n2((x+90)/S,y/S)-0.5)
   # diffuse = near-white variation; actual tone in vertex colour (no double-darken)
   dp[x,y]=tuple(max(0,min(255,int(255*pore*(warm if i==0 else 0.99)))) for i in range(3))
   dx=(height[y][(x+1)%S]-height[y][(x-1)%S])*2.2
   dy=(height[(y+1)%S][x]-height[(y-1)%S][x])*2.2
   inv=1/math.sqrt(dx*dx+dy*dy+1)
   np_[x,y]=(int((-dx*inv*0.5+0.5)*255),int((dy*inv*0.5+0.5)*255),int((inv*0.5+0.5)*255))
   rough=int(140+50*h)  # ~0.55-0.75 skin, non-metal
   op[x,y]=(235,rough,0)
 base=f"/home/hatch/workspace/games/godot-sample/assets/pbr/skin/skin_{body}"
 diff.save(base+"_diffuse.png"); norm.save(base+"_normal.png"); orm.save(base+"_orm.png")
 print(body,"ok")
