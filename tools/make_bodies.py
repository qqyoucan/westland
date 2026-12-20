#!/usr/bin/env python3
"""Generate three INDEPENDENT skinned human GLBs (male/female/strong).

Not morphs of one mesh: each body has its own joint rest positions,
cross-section profiles, head/face topology parameters, hair construction
and skin tone. Shared only: bone names/hierarchy + segment lengths
(upper .30 / fore .27 / thigh .42 / shin .42) so the authoritative
48-move pose chain + IK targets stay valid for every body.
Face: shaped cranium/jaw/cheek/brow, nose, lips, ears, eyes with
iris/pupil/lashes (female larger eyes, arched brows, fuller lips,
narrow jaw, long hair). Skin UV: cylindrical unwrap per part,
face front centred u=0.5. Vertex colours carry lips/brow/iris detail;
adapter applies skin PBR (diffuse/normal/ORM) on top.
"""
import json, math, struct, os

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "models")

JOINTS = ["root","pelvis","spine","chest","head","upper_arm-1","lower_arm-1","hand-1",
          "upper_arm1","lower_arm1","hand1","thigh-1","shin-1","foot-1",
          "thigh1","shin1","foot1"]
# Issue #10 手指骨: 四指 3 节 + 拇指 2 节, 双手共 28 骨 (握姿由适配层驱动)
FINGERS = ["index","middle","ring","pinky"]
for _side in ("-1","1"):
    for _f in FINGERS:
        for _i in (1,2,3): JOINTS.append(f"{_f}{_i}{_side}")
    for _i in (1,2): JOINTS.append(f"thumb{_i}{_side}")
JI = {n:i for i,n in enumerate(JOINTS)}
PARENT = {"root":None,"pelvis":"root","spine":"pelvis","chest":"spine","head":"chest",
 "upper_arm-1":"chest","lower_arm-1":"upper_arm-1","hand-1":"lower_arm-1",
 "upper_arm1":"chest","lower_arm1":"upper_arm1","hand1":"lower_arm1",
 "thigh-1":"pelvis","shin-1":"thigh-1","foot-1":"shin-1",
 "thigh1":"pelvis","shin1":"thigh1","foot1":"shin1"}
for _side in ("-1","1"):
    for _f in FINGERS:
        PARENT[f"{_f}1{_side}"] = "hand"+_side
        PARENT[f"{_f}2{_side}"] = f"{_f}1{_side}"
        PARENT[f"{_f}3{_side}"] = f"{_f}2{_side}"
    PARENT[f"thumb1{_side}"] = "hand"+_side
    PARENT[f"thumb2{_side}"] = f"thumb1{_side}"

BODIES = {
 # shoulder_x, pelvis_x, torso profile scale, limb radii, head params, skin, hair
 "male": dict(sh_x=0.215, hip_x=0.105, chest_w=0.205, chest_d=0.125, waist_w=0.155,
   pelvis_w=0.175, pelvis_d=0.115, upper_r=0.058, fore_r=0.046, thigh_r=0.082, shin_r=0.058,
   neck_r=0.052, head_w=0.093, head_h=0.125, head_d=0.105, jaw=0.72, cheek=0.92,
   brow=1.0, eye=0.0135, lip=0.010, nose=1.0, bust=0.0, skin=(0.62,0.44,0.32),
   hair=(0.10,0.08,0.07), hair_style="short", beard=0.0, trap=0.05),
 "female": dict(sh_x=0.185, hip_x=0.115, chest_w=0.175, chest_d=0.115, waist_w=0.128,
   pelvis_w=0.185, pelvis_d=0.120, upper_r=0.047, fore_r=0.038, thigh_r=0.078, shin_r=0.050,
   neck_r=0.042, head_w=0.084, head_h=0.118, head_d=0.098, jaw=0.58, cheek=1.0,
   brow=0.7, eye=0.0165, lip=0.014, nose=0.82, bust=0.038, skin=(0.72,0.52,0.40),
   hair=(0.16,0.09,0.06), hair_style="long", beard=0.0, trap=0.03),
 "strong": dict(sh_x=0.245, hip_x=0.115, chest_w=0.240, chest_d=0.145, waist_w=0.185,
   pelvis_w=0.195, pelvis_d=0.130, upper_r=0.075, fore_r=0.058, thigh_r=0.098, shin_r=0.068,
   neck_r=0.065, head_w=0.098, head_h=0.128, head_d=0.110, jaw=0.82, cheek=0.88,
   brow=1.25, eye=0.013, lip=0.009, nose=1.12, bust=0.0, skin=(0.58,0.40,0.29),
   hair=(0.24,0.15,0.09), hair_style="mohawk", beard=1.0, trap=0.075),
}

def _finger_joints(p):
    # 指根在掌远端 (腕 y .89, 掌长约 .09), 指节沿 -Y, 拇指在掌内侧前
    out={}
    lens={"index":(0.040,0.026,0.020),"middle":(0.044,0.030,0.022),
          "ring":(0.041,0.028,0.021),"pinky":(0.032,0.020,0.016)}
    for s,side in ((-1,"-1"),(1,"1")):
        hx=s*(p["sh_x"]+0.075)
        for fi,f in enumerate(FINGERS):
            # 指序沿 z (掌宽方向): 食指靠前 +z, 小指靠后
            fz=0.027-fi*0.018; y=0.802
            for i,l in enumerate(lens[f],1):
                out[f"{f}{i}{side}"]=(hx,y,fz); y-=l
        out[f"thumb1{side}"]=(hx-s*0.030,0.845,0.030)
        out[f"thumb2{side}"]=(hx-s*0.042,0.805,0.042)
    return out

def joints(p):
    # world rest positions; segment lengths identical across bodies
    return {
     "root":(0,0,0), "pelvis":(0,0.92,0), "spine":(0,1.06,0), "chest":(0,1.30,0),
     "head":(0,1.52,0),
     "upper_arm-1":(-p["sh_x"],1.46,0), "lower_arm-1":(-p["sh_x"]-0.045,1.16,0),
     "hand-1":(-p["sh_x"]-0.075,0.89,0),
     "upper_arm1":(p["sh_x"],1.46,0), "lower_arm1":(p["sh_x"]+0.045,1.16,0),
     "hand1":(p["sh_x"]+0.075,0.89,0),
     "thigh-1":(-p["hip_x"],0.92,0), "shin-1":(-p["hip_x"]-0.01,0.50,0),
     "foot-1":(-p["hip_x"]-0.01,0.08,0),
     "thigh1":(p["hip_x"],0.92,0), "shin1":(p["hip_x"]+0.01,0.50,0),
     "foot1":(p["hip_x"]+0.01,0.08,0),
     **_finger_joints(p)}

class Mesh:
    def __init__(self): self.v=[];self.uv=[];self.col=[];self.j=[];self.w=[];self.idx=[]
    def add(self,pos,uv,col,joints):
        self.v.append(pos);self.uv.append(uv);self.col.append(col)
        js=[JI[n] for n,_ in joints]+[0]*(4-len(joints))
        ws=[w for _,w in joints]+[0.0]*(4-len(joints))
        s=sum(ws) or 1.0
        self.j.append(js[:4]);self.w.append([x/s for x in ws[:4]])
        return len(self.v)-1
    def tri(self,a,b,c): self.idx += [a,b,c]
    def quad(self,a,b,c,d): self.tri(a,b,c);self.tri(a,c,d)

def blend(j1,j2,t):
    if t<=0: return [(j1,1.0)]
    if t>=1: return [(j2,1.0)]
    return [(j1,1-t),(j2,t)]

def tube(m, rings, seg=18, cap_start=True, cap_end=True, arc=None):
    """rings: list of (center, rx, rz, joints, color, v). arc=(a0,a1) partial."""
    a0,a1 = arc if arc else (0.0, 2*math.pi)
    n = seg if arc else seg
    rows=[]
    for (c,rx,rz,joints,col,v) in rings:
        row=[]
        for i in range(n+1):
            a=a0+(a1-a0)*i/n
            # a=pi/2 -> +Z front, u centred 0.5 at front
            x=c[0]+rx*math.cos(a); z=c[2]+rz*math.sin(a)
            u=0.5+(a-math.pi/2)/(2*math.pi)
            row.append(m.add((x,c[1],z),(u%1.0,v),col,joints))
        rows.append(row)
    for r in range(len(rows)-1):
        for i in range(n):
            m.quad(rows[r][i],rows[r][i+1],rows[r+1][i+1],rows[r+1][i])
    if not arc:
        for row,cj,flip in ((rows[0],rings[0],True),(rows[-1],rings[-1],False)):
            c=cj[0]; ci=m.add(c,(0.5,cj[5]),cj[4],cj[3])
            for i in range(n):
                if flip: m.tri(ci,row[i+1],row[i])
                else: m.tri(ci,row[i],row[i+1])
    return rows

def ellipsoid(m,c,r,joints,col,seg=20,rings=14,phi_max=math.pi,shape=None):
    rows=[]
    for ri in range(rings+1):
        phi=phi_max*ri/rings  # 0 top
        row=[]
        for i in range(seg+1):
            a=2*math.pi*i/seg
            x=math.sin(phi)*math.cos(a); y=math.cos(phi); z=math.sin(phi)*math.sin(a)
            px,py,pz=c[0]+r[0]*x,c[1]+r[1]*y,c[2]+r[2]*z
            if shape: px,py,pz=shape(px,py,pz,x,y,z)
            u=0.5+(a-math.pi/2)/(2*math.pi)
            row.append(m.add((px,py,pz),(u%1.0,ri/rings),col,joints))
        rows.append(row)
    for ri in range(rings):
        for i in range(seg):
            m.quad(rows[ri][i],rows[ri][i+1],rows[ri+1][i+1],rows[ri+1][i])

def box(m,c,s,joints,col,rot_z=0.0,rot_x=0.0):
    # axis box with slight rotations, uv 0..1 per face-ish
    cs,sn=math.cos(rot_z),math.sin(rot_z); cx,sx=math.cos(rot_x),math.sin(rot_x)
    corners=[]
    for dx in (-.5,.5):
     for dy in (-.5,.5):
      for dz in (-.5,.5):
        x,y,z=dx*s[0],dy*s[1],dz*s[2]
        y,z=y*cx-z*sx,y*sx+z*cx
        x,y=x*cs-y*sn,x*sn+y*cs
        corners.append(m.add((c[0]+x,c[1]+y,c[2]+z),((dx+.5),(dy+.5)),col,joints))
    F=[(0,1,3,2),(4,6,7,5),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)]
    for a,b,cc,d in F: m.quad(corners[a],corners[b],corners[cc],corners[d])

WHITE=(1,1,1)
def build(body):
    p=BODIES[body]; J=joints(p); parts={}
    def part(name):
        parts.setdefault(name,Mesh()); return parts[name]
    skin=p["skin"]
    # ---- garment: torso profile (independent per body) ----
    g=part("Continuous skinned garment mesh")
    prof=[ # y, rx, rz, joint blend
      (0.78,p["pelvis_w"]*1.02,p["pelvis_d"]*1.05,("pelvis","pelvis",0)),
      (0.88,p["pelvis_w"],p["pelvis_d"],("pelvis","pelvis",0)),
      (0.98,p["waist_w"]*1.05,p["pelvis_d"]*0.92,("pelvis","spine",0.4)),
      (1.08,p["waist_w"],p["chest_d"]*0.82,("spine","spine",0)),
      (1.20,p["chest_w"]*0.92,p["chest_d"]*0.95,("spine","chest",0.5)),
      (1.32,p["chest_w"],p["chest_d"]*(1.0+p["bust"]*2.2),("chest","chest",0)),
      (1.42,p["chest_w"]*0.94,p["chest_d"]*0.92,("chest","chest",0)),
      (1.50,p["chest_w"]*0.62,p["chest_d"]*0.78,("chest","head",0.25)),
      (1.54,p["neck_r"]*1.5,p["neck_r"]*1.4,("chest","head",0.5))]
    rings=[]
    for y,rx,rz,(j1,j2,t) in prof:
        rings.append(((0,y,0),rx,rz,blend(j1,j2,t),WHITE,y*2.2))
    tube(g,rings,seg=24)
    # bust/trapezius 不用独立球体 (球感), 由躯干截面 profile 承担
    # coat skirt back/side flare
    tube(g,[((0,0.86,-0.01),p["pelvis_w"]*1.06,p["pelvis_d"]*1.12,[("pelvis",1)],WHITE,1.9),
            ((0,0.62,-0.035),p["pelvis_w"]*1.22,p["pelvis_d"]*1.35,[("pelvis",1)],WHITE,1.4)],
         seg=20,arc=(math.pi*0.95,math.pi*2.05))
    # legs (pants) + arms (sleeves)
    for s,side in ((-1,"-1"),(1,"1")):
        hip=J["thigh"+side]; knee=J["shin"+side]; ank=J["foot"+side]
        tube(g,[((hip[0],0.96,0),p["thigh_r"]*1.12,p["thigh_r"]*1.05,[("pelvis",0.4),("thigh"+side,0.6)],WHITE,2.0),
                ((hip[0],0.78,0),p["thigh_r"],p["thigh_r"]*0.95,blend("thigh"+side,"shin"+side,0.15),WHITE,1.7),
                ((knee[0],0.52,0.005),p["thigh_r"]*0.72,p["thigh_r"]*0.72,blend("thigh"+side,"shin"+side,0.85),WHITE,1.2),
                ((knee[0],0.44,-0.008),p["shin_r"]*1.18,p["shin_r"]*1.25,[("shin"+side,1)],WHITE,1.0),
                ((ank[0],0.24,-0.004),p["shin_r"]*0.92,p["shin_r"],[("shin"+side,1)],WHITE,0.6),
                ((ank[0],0.11,0),p["shin_r"]*0.78,p["shin_r"]*0.82,blend("shin"+side,"foot"+side,0.3),WHITE,0.3)],seg=18)
        sh=J["upper_arm"+side]; el=J["lower_arm"+side]; wr=J["hand"+side]
        tube(g,[((sh[0],1.48,0),p["upper_r"]*1.25,p["upper_r"]*1.25,[("chest",0.35),("upper_arm"+side,0.65)],WHITE,3.2),
                (((sh[0]+el[0])/2,1.31,0),p["upper_r"],p["upper_r"],blend("upper_arm"+side,"lower_arm"+side,0.2),WHITE,2.9),
                ((el[0],1.17,0),p["upper_r"]*0.78,p["upper_r"]*0.78,blend("upper_arm"+side,"lower_arm"+side,0.85),WHITE,2.6)],seg=16)
    # ---- skin: neck, forearms, hands ----
    sk=part("Skin body")
    tube(sk,[((0,1.46,0),p["neck_r"]*1.15,p["neck_r"]*1.1,[("chest",0.6),("head",0.4)],skin,0.2),
             ((0,1.56,0.004),p["neck_r"],p["neck_r"]*0.95,[("head",1)],skin,0.35),
             ((0,1.60,0.006),p["neck_r"]*0.92,p["neck_r"]*0.9,[("head",1)],skin,0.45)],seg=16)
    for s,side in ((-1,"-1"),(1,"1")):
        el=J["lower_arm"+side]; wr=J["hand"+side]
        tube(sk,[((el[0],1.18,0),p["fore_r"]*1.12,p["fore_r"]*1.1,blend("upper_arm"+side,"lower_arm"+side,0.8),skin,0.8),
                 (((el[0]+wr[0])/2,1.03,0),p["fore_r"],p["fore_r"]*0.92,[("lower_arm"+side,1)],skin,0.6),
                 ((wr[0],0.90,0),p["fore_r"]*0.72,p["fore_r"]*0.68,blend("lower_arm"+side,"hand"+side,0.4),skin,0.4)],seg=16)
        # Issue #10 写实手 (独立 Hand 部件): 扁掌+掌丘/虎口+指节骨蒙皮
        hd=part("Hand "+side)
        hx=wr[0]
        # 掌体: 扁平有厚度 (x 厚 .034, z 宽 .082), 背侧微隆
        ellipsoid(hd,(hx,0.848,0.0),(0.019,0.052,0.041),[("hand"+side,1)],skin,seg=16,rings=12)
        # 大鱼际 (拇指根掌丘, 内侧前) + 小鱼际
        ellipsoid(hd,(hx-s*0.010,0.852,0.026),(0.020,0.038,0.022),[("hand"+side,0.7),(f"thumb1{side}",0.3)],skin,seg=12,rings=10)
        ellipsoid(hd,(hx-s*0.008,0.845,-0.028),(0.017,0.034,0.018),[("hand"+side,1)],skin,seg=12,rings=10)
        # 指根丘 (掌指关节) 一排
        lens={"index":(0.040,0.026,0.020),"middle":(0.044,0.030,0.022),
              "ring":(0.041,0.028,0.021),"pinky":(0.032,0.020,0.016)}
        radii={"index":0.0082,"middle":0.0086,"ring":0.0082,"pinky":0.0072}
        for fi,fname in enumerate(FINGERS):
            fz=0.027-fi*0.018; y=0.802; r=radii[fname]
            ellipsoid(hd,(hx,y+0.004,fz),(r*1.25,r*1.3,r*1.25),
                      [("hand"+side,0.5),(f"{fname}1{side}",0.5)],skin,seg=10,rings=8)
            for i,l in enumerate(lens[fname],1):
                jn=f"{fname}{i}{side}"
                nxt=f"{fname}{i+1}{side}" if i<3 else jn
                tube(hd,[((hx,y,fz),r*(1.0-0.12*(i-1)),r*(1.0-0.12*(i-1)),
                          [(jn,0.75),(nxt,0.25)] if i<3 else [(jn,1)],skin,0.5-i*0.1),
                         ((hx,y-l,fz),r*(0.88-0.12*(i-1)),r*(0.88-0.12*(i-1)),
                          [(nxt,1)],skin,0.45-i*0.1)],seg=10)
                if i<3: # 指间关节丘
                    ellipsoid(hd,(hx,y-l,fz),(r*1.08,r*1.05,r*1.08),
                              [(jn,0.5),(nxt,0.5)],tuple(c*0.96 for c in skin),seg=10,rings=8)
                y-=l
            # 指甲 (指尖背侧, 外侧 +s x)
            ellipsoid(hd,(hx+s*r*0.75,y+0.010,fz),(0.0035,0.009,r*0.8),
                      [(f"{fname}3{side}",1)],tuple(min(1,c*1.35+0.08) for c in skin),seg=8,rings=6)
        # 拇指两节对掌: 根节斜向前内, 末节收合
        tube(hd,[((hx-s*0.026,0.855,0.028),0.0105,0.0105,[("hand"+side,0.4),(f"thumb1{side}",0.6)],skin,0.5),
                 ((hx-s*0.042,0.805,0.042),0.0092,0.0092,[(f"thumb1{side}",0.5),(f"thumb2{side}",0.5)],skin,0.4),
                 ((hx-s*0.046,0.768,0.038),0.0078,0.0078,[(f"thumb2{side}",1)],skin,0.3)],seg=10)
        ellipsoid(hd,(hx-s*0.042,0.805,0.042),(0.010,0.010,0.010),
                  [(f"thumb1{side}",0.5),(f"thumb2{side}",0.5)],tuple(c*0.96 for c in skin),seg=10,rings=8)
        tube(sk,[((hx-s*0.034,0.86,0.014),0.009,0.009,[("hand"+side,1)],skin,0.3),
                 ((hx-s*0.046,0.815,0.026),0.0075,0.0075,[("hand"+side,1)],skin,0.2)],seg=8)
    # ---- face / head (independent topology params) ----
    f=part("Face")
    hc=(0,1.655,0.008); hr=(p["head_w"],p["head_h"],p["head_d"])
    def head_shape(px,py,pz,x,y,z):
        # jaw taper + chin, cheekbones, brow ridge, flatter back
        t=(py-(hc[1]-hr[1]))/(2*hr[1])  # 0 chin .. 1 crown
        if t<0.42:
            k=p["jaw"]+(1-p["jaw"])*(t/0.42)
            px*=k
            if z>0: pz*=0.92+0.08*(t/0.42)
        cheek=math.exp(-((t-0.52)/0.13)**2)
        px*=1+ (p["cheek"]-0.92)*0.35*cheek*(1 if abs(x)>0.4 else 0.3)
        if z>0.55 and 0.62<t<0.78: pz+=0.006*p["brow"]  # brow ridge
        if z<-0.6: pz*=0.96
        return px,py,pz
    ellipsoid(f,hc,hr,[("head",1)],skin,seg=28,rings=20,shape=head_shape)
    # nose: bridge + tip + nostril base
    nz=hc[2]+hr[2]
    tube(f,[((0,1.685,nz-0.018),0.011*p["nose"],0.010,[("head",1)],skin,0.55),
            ((0,1.655,nz+0.006*p["nose"]),0.013*p["nose"],0.014,[("head",1)],skin,0.5),
            ((0,1.632,nz+0.002),0.017*p["nose"],0.010,[("head",1)],skin,0.45)],seg=10)
    # lips (vertex colour) upper/lower
    lip_c=(0.62,0.30,0.28) if body=="female" else (0.55,0.34,0.30)
    ellipsoid(f,(0,1.600,nz-0.028),(0.026,0.0075,p["lip"]),[("head",1)],lip_c,seg=14,rings=8)
    ellipsoid(f,(0,1.588,nz-0.030),(0.022,0.0085,p["lip"]*0.95),[("head",1)],
              tuple(min(1,c*1.12) for c in lip_c),seg=14,rings=8)
    # ears
    for s in (-1,1):
        ellipsoid(f,(s*(hr[0]*0.98),1.655,0.0),(0.012,0.028,0.020),[("head",1)],
                  tuple(c*0.94 for c in skin),seg=10,rings=8)
    if p["beard"]>0:
        ellipsoid(f,(0,1.585,0.045),(hr[0]*0.82,0.055,hr[2]*0.72),[("head",1)],
                  p["hair"],seg=18,rings=10,phi_max=math.pi*0.62)
    # eyes: sclera + iris + pupil + upper lash line; brows
    e=part("Eyes")
    for s in (-1,1):
        ex=s*hr[0]*0.38; ey=1.678; ez=nz-0.020
        ellipsoid(e,(ex,ey,ez),(p["eye"]*1.25,p["eye"]*0.82,p["eye"]*0.7),
                  [("head",1)],(0.92,0.90,0.86),seg=14,rings=10)
        iris=(0.16,0.28,0.34) if body=="female" else (0.24,0.16,0.10)
        ellipsoid(e,(ex,ey,ez+p["eye"]*0.55),(p["eye"]*0.52,p["eye"]*0.52,p["eye"]*0.3),
                  [("head",1)],iris,seg=12,rings=8)
        ellipsoid(e,(ex,ey,ez+p["eye"]*0.78),(p["eye"]*0.24,p["eye"]*0.24,p["eye"]*0.18),
                  [("head",1)],(0.03,0.03,0.03),seg=10,rings=8)
        # lash / eyelid line + brow (arched thinner for female)
        box(e,(ex,ey+p["eye"]*0.85,ez+p["eye"]*0.5),(p["eye"]*2.5,0.0035,0.006),
            [("head",1)],(0.08,0.06,0.05),rot_z=s*(0.10 if body=="female" else 0.04))
        box(e,(ex,ey+0.030,ez+0.004),(0.042,0.006*p["brow"],0.010),
            [("head",1)],p["hair"],rot_z=s*(-0.16 if body=="female" else -0.06))
    # ---- hair (own construction per body) ----
    h=part("Hair")
    if p["hair_style"]=="long":
        ellipsoid(h,(0,1.685,-0.018),(hr[0]*1.10,hr[1]*1.08,hr[2]*1.10),[("head",1)],
                  p["hair"],seg=24,rings=14,phi_max=math.pi*0.72)
        # back fall to mid-back + side locks + ponytail
        tube(h,[((0,1.70,-0.085),0.085,0.045,[("head",1)],p["hair"],0.9),
                ((0,1.45,-0.115),0.095,0.040,blend("head","chest",0.4),p["hair"],0.6),
                ((0,1.22,-0.125),0.080,0.034,[("chest",1)],p["hair"],0.3),
                ((0,1.08,-0.115),0.052,0.026,[("chest",1)],p["hair"],0.1)],seg=16)
        for s in (-1,1):
            tube(h,[((s*0.082,1.68,-0.01),0.026,0.030,[("head",1)],p["hair"],0.8),
                    ((s*0.095,1.46,0.015),0.022,0.026,blend("head","chest",0.5),p["hair"],0.5),
                    ((s*0.10,1.30,0.03),0.016,0.020,[("chest",1)],p["hair"],0.25)],seg=10)
    elif p["hair_style"]=="mohawk":
        box(h,(0,1.795,-0.01),(0.035,0.085,0.20),[("head",1)],p["hair"],rot_x=-0.08)
        ellipsoid(h,(0,1.70,-0.03),(hr[0]*1.02,hr[1]*0.95,hr[2]*1.02),[("head",1)],
                  tuple(c*0.8 for c in p["hair"]),seg=20,rings=10,phi_max=math.pi*0.45)
    else:
        ellipsoid(h,(0,1.685,-0.016),(hr[0]*1.07,hr[1]*1.04,hr[2]*1.07),[("head",1)],
                  p["hair"],seg=24,rings=12,phi_max=math.pi*0.60)
    # ---- armor parts (names match atlas PART_UV) ----
    for s,side in ((-1,"-1"),(1,"1")):
        cp=part("Chest plate "+side)
        # curved front shell sector, bust-aware for female
        rings=[]
        for y,rx,rz in [(1.16,p["chest_w"]*0.98,p["chest_d"]*1.10),
                        (1.30,p["chest_w"]*1.06,p["chest_d"]*1.16),
                        (1.43,p["chest_w"]*1.0,p["chest_d"]*1.10)]:
            rings.append(((0,y,0.004),rx,rz,[("chest",1)],WHITE,(y-1.1)*2))
        tube(cp,rings,seg=12,arc=(math.pi*0.08 if s>0 else math.pi*0.42,
                                  math.pi*0.58 if s>0 else math.pi*0.92))
        sh=J["upper_arm"+side]
        ss=part("Shoulder shell "+side)
        ellipsoid(ss,(sh[0]+s*0.02,1.50,0),(0.095 if body!="strong" else 0.115,0.045,0.10),
                  [("upper_arm"+side,0.8),("chest",0.2)],WHITE,seg=16,rings=10,phi_max=math.pi*0.72)
        el=J["lower_arm"+side]; wr=J["hand"+side]
        va=part("Forearm vambrace "+side)
        tube(va,[(((el[0]+wr[0])/2,1.06,0),p["fore_r"]*1.22,p["fore_r"]*1.22,[("lower_arm"+side,1)],WHITE,0.7),
                 ((wr[0],0.93,0),p["fore_r"]*1.05,p["fore_r"]*1.05,blend("lower_arm"+side,"hand"+side,0.3),WHITE,0.4)],
             seg=14,arc=(-0.4,math.pi+0.4))
        hip=J["thigh"+side]; knee=J["shin"+side]; ank=J["foot"+side]
        ta=part("Thigh armor "+side)
        tube(ta,[((hip[0],0.84,0.01),p["thigh_r"]*1.14,p["thigh_r"]*1.10,[("thigh"+side,1)],WHITE,0.8),
                 ((knee[0],0.58,0.012),p["thigh_r"]*0.88,p["thigh_r"]*0.86,blend("thigh"+side,"shin"+side,0.6),WHITE,0.4)],
             seg=14,arc=(0.1,math.pi-0.1))
        sg=part("Shin guard "+side)
        tube(sg,[((knee[0],0.46,0.006),p["shin_r"]*1.30,p["shin_r"]*1.30,[("shin"+side,1)],WHITE,0.8),
                 ((ank[0],0.16,0.004),p["shin_r"]*1.12,p["shin_r"]*1.12,[("shin"+side,1)],WHITE,0.3)],
             seg=14,arc=(-0.3,math.pi+0.3))
        bt=part("Boot ankle "+side)
        tube(bt,[((ank[0],0.16,0),p["shin_r"]*1.02,p["shin_r"]*1.02,[("shin"+side,0.6),("foot"+side,0.4)],WHITE,0.5),
                 ((ank[0],0.07,0.01),0.052,0.058,[("foot"+side,1)],WHITE,0.3)],seg=14)
        # foot: sole at y=0.005, toe +Z (ankle joint y=0.08 authoritative)
        ellipsoid(bt,(ank[0],0.038,0.055),(0.050,0.034,0.115),[("foot"+side,1)],WHITE,seg=14,rings=10)
        box(bt,(ank[0],0.012,0.045),(0.096,0.024,0.26),[("foot"+side,1)],WHITE)
    helm=part("Fitted helmet shell")
    ellipsoid(helm,(0,1.675,-0.012),(hr[0]*1.22,hr[1]*1.16,hr[2]*1.20),[("head",1)],
              WHITE,seg=22,rings=12,phi_max=math.pi*0.58)
    mask=part("Angular mask")
    tube(mask,[((0,1.64,0.01),hr[0]*1.08,hr[2]*1.08,[("head",1)],WHITE,0.6),
               ((0,1.555,0.012),hr[0]*0.92,hr[2]*0.95,[("head",1)],WHITE,0.3)],
         seg=14,arc=(math.pi*0.18,math.pi*0.82))
    vis=part("Thin visor light")
    box(vis,(0,1.685,hr[2]*1.02),(0.13,0.016,0.014),[("head",1)],(0.4,0.9,1.0))
    belt=part("Utility belt")
    tube(belt,[((0,1.005,0),p["waist_w"]*1.10,p["chest_d"]*0.98,[("pelvis",0.5),("spine",0.5)],WHITE,0.5),
               ((0,0.955,0),p["pelvis_w"]*1.04,p["pelvis_d"]*1.06,[("pelvis",1)],WHITE,0.3)],seg=20)
    return p,J,parts

def normals(m):
    n=[[0.0,0.0,0.0] for _ in m.v]
    for i in range(0,len(m.idx),3):
        a,b,c=m.idx[i:i+3]
        A,B,C=m.v[a],m.v[b],m.v[c]
        u=[B[k]-A[k] for k in range(3)]; v=[C[k]-A[k] for k in range(3)]
        cr=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]]
        for idx in (a,b,c):
            for k in range(3): n[idx][k]+=cr[k]
    out=[]
    for x,y,z in n:
        l=math.sqrt(x*x+y*y+z*z) or 1.0
        out.append((x/l,y/l,z/l))
    return out

def write_glb(body):
    p,J,parts=build(body)
    buf=bytearray(); views=[]; accessors=[]; meshes=[]; nodes=[]
    def add_accessor(data,comp,typ,count,minv=None,maxv=None):
        while len(buf)%4: buf.append(0)
        off=len(buf); buf.extend(data)
        views.append({"buffer":0,"byteOffset":off,"byteLength":len(data)})
        acc={"bufferView":len(views)-1,"componentType":comp,"count":count,"type":typ}
        if minv is not None: acc["min"]=minv; acc["max"]=maxv
        accessors.append(acc); return len(accessors)-1
    # inverse bind matrices (identity rotation, -joint translation), column-major
    ibm=b""
    for name in JOINTS:
        x,y,z=J[name]
        ibm+=struct.pack("<16f",1,0,0,0, 0,1,0,0, 0,0,1,0, -x,-y,-z,1)
    ibm_acc=add_accessor(ibm,5126,"MAT4",len(JOINTS))
    mats=[{"name":"body","pbrMetallicRoughness":{"baseColorFactor":[1,1,1,1],
           "metallicFactor":0.0,"roughnessFactor":0.8}}]
    for name,m in parts.items():
        nor=normals(m)
        pos=b"".join(struct.pack("<3f",*v) for v in m.v)
        minv=[min(v[k] for v in m.v) for k in range(3)]
        maxv=[max(v[k] for v in m.v) for k in range(3)]
        attrs={
         "POSITION":add_accessor(pos,5126,"VEC3",len(m.v),minv,maxv),
         "NORMAL":add_accessor(b"".join(struct.pack("<3f",*v) for v in nor),5126,"VEC3",len(m.v)),
         "TEXCOORD_0":add_accessor(b"".join(struct.pack("<2f",*v) for v in m.uv),5126,"VEC2",len(m.v)),
         "COLOR_0":add_accessor(b"".join(struct.pack("<3f",*v) for v in m.col),5126,"VEC3",len(m.v)),
         "JOINTS_0":add_accessor(b"".join(struct.pack("<4B",*v) for v in m.j),5121,"VEC4",len(m.v)),
         "WEIGHTS_0":add_accessor(b"".join(struct.pack("<4f",*v) for v in m.w),5126,"VEC4",len(m.v)),
        }
        idx_acc=add_accessor(b"".join(struct.pack("<I",i) for i in m.idx),5125,"SCALAR",len(m.idx))
        meshes.append({"name":name,"primitives":[{"attributes":attrs,"indices":idx_acc,"material":0}]})
    # nodes: joints first (indices = JOINTS order), then mesh nodes, then root rig
    for name in JOINTS:
        par=PARENT[name]
        t=list(J[name]) if par is None else [J[name][k]-J[par][k] for k in range(3)]
        node={"name":name,"translation":t}
        ch=[JOINTS.index(c) for c in JOINTS if PARENT[c]==name]
        if ch: node["children"]=ch
        nodes.append(node)
    mesh_nodes=[]
    for i,name in enumerate(parts):
        nodes.append({"name":name,"mesh":i,"skin":0}); mesh_nodes.append(len(nodes)-1)
    nodes.append({"name":"BodyRig_"+body,"children":mesh_nodes+[0]})
    gltf={"asset":{"version":"2.0","generator":"make_bodies.py independent "+body},
      "scene":0,"scenes":[{"name":"Scene","nodes":[len(nodes)-1]}],
      "nodes":nodes,"meshes":meshes,"materials":mats,
      "skins":[{"name":"BodyRig_"+body,"inverseBindMatrices":ibm_acc,
                "joints":list(range(len(JOINTS))),"skeleton":0}],
      "accessors":accessors,"bufferViews":views,
      "buffers":[{"byteLength":len(buf)}]}
    js=json.dumps(gltf).encode()
    while len(js)%4: js+=b" "
    while len(buf)%4: buf.append(0)
    out=os.path.join(OUT,"Body_%s.glb"%body)
    with open(out,"wb") as fh:
        fh.write(struct.pack("<III",0x46546C67,2,12+8+len(js)+8+len(buf)))
        fh.write(struct.pack("<II",len(js),0x4E4F534A)); fh.write(js)
        fh.write(struct.pack("<II",len(buf),0x004E4942)); fh.write(buf)
    verts=sum(len(m.v) for m in parts.values()); tris=sum(len(m.idx)//3 for m in parts.values())
    print(body,out,os.path.getsize(out),"verts",verts,"tris",tris,"parts",list(parts))

if __name__=="__main__":
    for b in ("male","female","strong"): write_glb(b)
