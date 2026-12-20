#!/usr/bin/env python3
"""CC0 PBR -> game textures. All procedural overlays are tileable (wrap-blurred noise)."""
import os, numpy as np
from PIL import Image, ImageFilter
BASE=os.path.expanduser("~/workspace/games/godot-sample")
RAW=os.path.join(BASE,"assets/pbr_cc0_raw"); OUT=os.path.join(BASE,"assets/pbr")
rng=np.random.default_rng(20261220)

def load(p,size=None,mode="RGB"):
    im=Image.open(p).convert(mode)
    if size: im=im.resize(size,Image.LANCZOS)
    return np.asarray(im).astype(np.float32)/255.0
def wrap_blur(a,sigma):
    # a: HxW or HxWx3 float; blur with wrap padding -> tileable
    r=int(max(3,sigma*3)); ap=np.pad(a,((r,r),(r,r))+(((0,0),) if a.ndim==3 else ()),mode='wrap')
    im=Image.fromarray((np.clip(ap,0,1)*255).astype(np.uint8))
    im=im.filter(ImageFilter.GaussianBlur(sigma))
    b=np.asarray(im).astype(np.float32)/255.0
    return b[r:-r,r:-r]
def fbm(shape,seed,octaves=((6,0.5),(14,0.3),(34,0.2))):
    r=np.random.default_rng(seed); out=np.zeros(shape,np.float32); tot=0
    for sigma,w in octaves:
        n=wrap_blur(r.random(shape).astype(np.float32),sigma)
        n=(n-n.min())/(n.max()-n.min()+1e-6); out+=n*w; tot+=w
    return out/tot
def smoothstep(x,a,b):
    t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def grade(rgb,desat,bright,tint,gamma=1.0,contrast=0.06):
    lum=(rgb*np.array([0.299,0.587,0.114],np.float32)).sum(-1,keepdims=True)
    x=rgb*(1-desat)+lum*desat
    x=np.clip((x-0.5)*(1+contrast)+0.5,0,1)
    x=np.power(np.clip(x,0,1),gamma)*bright*np.array(tint,np.float32)
    return np.clip(x,0,1)
def blend(base,color,mask):
    c=np.array(color,np.float32); return base*(1-mask[...,None])+c*mask[...,None]
def normal_grad(nor):
    gx=np.abs(np.roll(nor,-1,1)-np.roll(nor,1,1)).mean(-1)
    gy=np.abs(np.roll(nor,-1,0)-np.roll(nor,1,0)).mean(-1)
    g=gx+gy; return np.clip(g/np.percentile(g,99),0,1)
def save(arr,path,q=85,sub=1):
    Image.fromarray((np.clip(arr,0,1)*255).astype(np.uint8)).save(path,quality=q,subsampling=sub if arr.ndim==3 else 0)
    print(os.path.basename(path), Image.open(path).size, os.path.getsize(path))

# source spec: out -> (kind, id, params)
SPECS={
 "painted_metal":("ph","green_metal_rust",dict(desat=.48,bright=.98,tint=(.92,1.0,.94),cat="armor")),  # PaintedMetal015 rejected: SECTOR 4B text/camo
 "bare_steel":("ph","metal_plate_02",dict(desat=.62,bright=1.08,tint=(.95,.99,1.03),cat="armor")),  # MetalPlates001 rejected: dot-grid pattern
 "rubber":("ambient","Rubber001",dict(desat=.70,bright=1.45,tint=(.98,1.0,.98),gamma=.9,cat="rubber")),
 "leather":("ph","fabric_leather_01",dict(desat=.45,bright=.84,tint=(.98,.94,.88),cat="leather")),
 "fabric":("ph","denmin_fabric_02",dict(desat=.93,bright=1.28,tint=(.88,1.0,.72),cat="fabric")),
 "concrete":("ph","concrete",dict(desat=.58,bright=.88,tint=(.94,1.0,.95),cat="building")),
 "concrete_layers":("ph","concrete_layers",dict(desat=.52,bright=.90,tint=(.95,1.0,.96),cat="building")),
 "rusty_metal":("ph","rusty_metal_02",dict(desat=.52,bright=.66,tint=(.97,.93,.86),cat="rust")),
 "shutter_rust":("ph","rusty_metal",dict(desat=.56,bright=.60,tint=(.97,.93,.87),cat="rust")),
 "worn_asphalt":("ph","worn_asphalt",dict(desat=.66,bright=.98,tint=(.96,.99,1.0),cat="asphalt")),
 "wood":("ph","wood_planks_grey",dict(desat=.32,bright=1.06,tint=(1.02,.98,.90),cat="wood")),
}
for idx,(out,(kind,sid,p)) in enumerate(SPECS.items()):
    d=os.path.join(RAW,sid)
    if kind=="ambient":
        diff=load(f"{d}/{sid}_1K-JPG_Color.jpg",(1024,1024))
        nor=load(f"{d}/{sid}_1K-JPG_NormalGL.jpg",(1024,1024))
        rough=load(f"{d}/{sid}_1K-JPG_Roughness.jpg",(1024,1024),"L")
        mp=f"{d}/{sid}_1K-JPG_Metalness.jpg"; metal=load(mp,(1024,1024),"L") if os.path.exists(mp) else np.zeros((1024,1024),np.float32)
        ap=f"{d}/{sid}_1K-JPG_AmbientOcclusion.jpg"
        if os.path.exists(ap): ao=load(ap,(1024,1024),"L")
        else:
            disp=load(f"{d}/{sid}_1K-JPG_Displacement.jpg",(1024,1024),"L")
            dn=(disp-disp.min())/(disp.max()-disp.min()+1e-6)
            ao=np.clip(0.72+0.28*wrap_blur(dn,2),0,1)  # derived, no AO in source
    else:
        diff=load(f"{d}/{sid}_diff_1k.jpg",(1024,1024))
        nor=load(f"{d}/{sid}_nor_gl_1k.jpg",(1024,1024))
        rough=load(f"{d}/{sid}_rough_1k.jpg",(1024,1024),"L")
        arm=load(f"{d}/{sid}_arm_1k.jpg",(1024,1024))
        ao,metal=arm[...,0],arm[...,2]
    cat=p.pop("cat"); rgb=grade(diff,**p)
    ng=normal_grad(nor); blotch=fbm((1024,1024),100+idx); blotch2=fbm((1024,1024),200+idx,((3,.5),(9,.3),(22,.2)))
    wear=np.zeros((1024,1024),np.float32)
    if cat=="armor":
        # chipped paint / edge wear: normal edges + rough patches + speckle, gated by blotch
        speck=smoothstep(fbm((1024,1024),300+idx,((1.2,.6),(3,.4))),0.62,0.85)
        wear=np.clip(smoothstep(ng,0.35,0.9)*0.75 + speck*smoothstep(blotch,0.45,0.75)*0.8
                     + smoothstep(rough,0.55,0.9)*smoothstep(blotch2,0.55,0.85)*0.5,0,1)
        steel=np.clip((0.42+0.35*(diff.mean(-1)))[...,None]*np.array([.92,.97,1.0],np.float32),0,1)
        rgb=rgb*(1-wear[...,None]*0.85)+steel*(wear[...,None]*0.85)
        rustm=smoothstep(blotch2,0.68,0.92)*smoothstep(rough,0.4,0.8)*0.45
        rgb=blend(rgb,(0.30,0.19,0.11),rustm)
        rgb*= (0.84+0.16*blotch)[...,None]                      # grime
        rgb*= (0.88+0.12*ao)[...,None]
        rough=np.clip(rough*0.75+0.22-wear*0.25,0.28,0.95) if out=="painted_metal" else np.clip(rough*0.55+0.06-wear*0.15,0.30,0.78)  # paint matte; bare steel smoother
        metal=np.clip(np.maximum(metal,wear*0.92),0,1) if out=="painted_metal" else np.clip(metal,0.75,1)
        ao=0.30+0.70*ao
    elif cat in ("leather","fabric","wood"):
        rgb*= (0.86+0.14*blotch)[...,None]
        rgb*= (0.82+0.18*ao)[...,None] if cat!="fabric" else (0.90+0.10*ao)[...,None]
        if cat=="fabric":  # sun-faded patches + dirt
            rgb=blend(rgb,(0.42,0.44,0.34),smoothstep(blotch2,0.6,0.9)*0.35)
            rgb*= (1-0.22*smoothstep(blotch,0.62,0.95))[...,None]
        if cat=="leather":
            rgb=blend(rgb,(0.16,0.11,0.07),smoothstep(blotch2,0.66,0.95)*0.35)
        rough=np.clip(rough*0.55+0.42,0.62,0.98); metal=np.zeros_like(metal); ao=0.35+0.65*ao
    elif cat=="building":
        # vertical rain streaks: column noise (periodic in x), modulated vertically by fbm
        col=fbm((1024,1024),400+idx,((5,.6),(16,.4)))
        col=wrap_blur(col.mean(0,keepdims=True).repeat(1024,0),1.5)
        streak=smoothstep(col,0.58,0.9)*smoothstep(blotch,0.35,0.8)
        rgb*= (1-0.26*streak)[...,None]
        rgb=blend(rgb,(0.32,0.22,0.14),streak*smoothstep(blotch2,0.6,0.92)*0.4)  # rust weep
        rgb*= (0.82+0.18*blotch)[...,None]
        rgb*= (1-0.30*smoothstep(ng,0.4,0.95))[...,None]       # crack/seam darkening
        rgb*= (0.88+0.12*ao)[...,None]
        rough=np.clip(rough*0.5+0.45,0.7,0.98); metal=np.zeros_like(metal); ao=0.30+0.70*ao
    elif cat=="rust":
        rgb*= (0.80+0.20*blotch)[...,None]
        rgb=blend(rgb,(0.13,0.09,0.06),smoothstep(blotch2,0.62,0.95)*0.45)  # dark pits/grime
        rgb*= (0.85+0.15*ao)[...,None]
        exposed=np.clip((0.5-rough),0,0.5)*2
        metal=np.clip(exposed*0.35,0,0.35)
        rough=np.clip(rough*0.7+0.28,0.45,0.98); ao=0.30+0.70*ao
    elif cat=="asphalt":
        rgb*= (1-0.30*smoothstep(blotch,0.6,0.95))[...,None]   # oil stains
        rgb=blend(rgb,(0.30,0.29,0.26),smoothstep(blotch2,0.66,0.95)*0.25)  # dusty patches
        rgb*= (0.88+0.12*ao)[...,None]
        rough=np.clip(rough*0.55+0.42,0.7,0.98); metal=np.zeros_like(metal); ao=0.35+0.65*ao
    elif cat=="rubber":
        rgb=blend(rgb,(0.20,0.20,0.18),smoothstep(blotch,0.62,0.95)*0.30)  # dust film
        rgb*= (0.88+0.12*blotch2)[...,None]
        rough=np.clip(rough*0.5+0.48,0.72,0.98); metal=np.zeros_like(metal); ao=0.45+0.55*ao
    # outputs
    save(np.clip(rgb,0,1),f"{OUT}/{out}_diffuse.jpg",sub=2)
    save(nor,f"{OUT}/{out}_normal.jpg")  # OpenGL, untouched orientation
    for name,arr in (("rough",rough),("ao",ao),("metal",metal)):
        small=np.asarray(Image.fromarray((np.clip(arr,0,1)*255).astype(np.uint8)).resize((512,512),Image.LANCZOS)).astype(np.float32)/255
        save(small,f"{OUT}/{out}_{name}.jpg")
    print(out,"diffuse mean",np.round(np.clip(rgb,0,1).reshape(-1,3).mean(0)*255,1),
          "rough",round(float(rough.mean())*255),"ao",round(float(ao.mean())*255),"metal",round(float(metal.mean())*255))
