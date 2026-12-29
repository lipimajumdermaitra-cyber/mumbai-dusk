#!/usr/bin/env python3
"""Mumbai asset pipeline: textures -> materials -> one GLB per asset (+collision) -> manifest.
Run from project root: python3 pipeline/build_assets.py   (needs numpy, pillow)"""
import json, struct, os, math, numpy as np
from PIL import Image
OUT='assets'; TEX=OUT+'/textures'
rng=np.random.default_rng(5)

def noise(size=512):
    n=np.zeros((size,size))
    for o,a in ((4,.4),(16,.3),(64,.2),(256,.1)):
        im=Image.fromarray((rng.random((o,o))*255).astype(np.uint8))
        big=Image.new('L',(o*3,o*3))
        for i in range(3):
            for j in range(3): big.paste(im,(i*o,j*o))
        n+=a*np.asarray(big.resize((size*3,size*3),Image.BICUBIC).crop((size,size,size*2,size*2)),float)/255
    return n

# name: colour, roughness, metallic, variation, bump, pattern
MATS={'plaster_yellow':((190,160,110),.85,0,.35,2,None),'plaster_blue':((100,140,150),.85,0,.35,2,None),
 'concrete':((140,135,126),.9,0,.3,3,None),'asphalt':((55,55,57),.92,0,.45,4,None),
 'brick':((150,80,60),.88,0,.3,5,'brick'),'rust_metal':((125,80,55),.55,.6,.5,2,'ribs'),
 'wood':((115,75,42),.7,0,.4,2,'grain'),'paint_black':((18,18,20),.25,.2,.1,.3,None),
 'paint_yellow':((232,176,20),.28,.1,.1,.3,None),'paint_green':((30,105,55),.35,.1,.15,.3,None),
 'rubber':((25,25,26),.95,0,.2,1,None),'glass':((35,48,60),.08,0,.05,.1,None),
 'lamp':((255,235,190),.4,0,.02,.1,None),'road_white':((205,203,195),.75,0,.25,2,None)}

def textures(name):
    col,rough,metal,var,bump,pat=MATS[name]
    h=noise(); y,x=np.mgrid[0:512,0:512]
    if pat=='brick':
        row=y//32; mortar=((y%32)<4)|(((x+(row%2)*32)%64)<4); h=np.where(mortar,h*.3,h*.5+.5)
    if pat=='ribs': h=h*.5+.5*(.5+.5*np.sin(x*2*math.pi/32))
    if pat=='grain': h=h*.4+.6*(.5+.5*np.sin((x+h*90)*2*math.pi/24))
    k=1+var*(h-h.mean())*1.6
    alb=np.clip(np.array(col)*k[...,None],0,255)
    if pat=='brick': alb[mortar]=np.array((165,158,145))
    dx=(np.roll(h,-1,1)-np.roll(h,1,1))*bump*4; dy=(np.roll(h,-1,0)-np.roll(h,1,0))*bump*4
    nm=np.dstack([-dx,dy,np.ones_like(h)]); nm/=np.linalg.norm(nm,axis=2,keepdims=True)
    r=np.clip(rough+(noise()-.5)*.35*(1-.5*(rough<.3)),.04,1)
    orm=np.dstack([np.full_like(h,255),r*255,np.full_like(h,255)])
    for suf,a in (('albedo',alb),('normal',(nm*.5+.5)*255),('orm',orm)):
        Image.fromarray(a.astype(np.uint8)).save(f'{TEX}/{name}_{suf}.png')

# ---- geometry ----
class Asset:
    def __init__(s): s.parts={}; s.col=[]
    def tri(s,mat,p,n,uv):
        d=s.parts.setdefault(mat,([],[],[])); d[0].extend(p); d[1].extend(n); d[2].extend(uv)
    def box(s,mat,c,size,solid=False):
        c=np.array(c,float); h=np.array(size,float)/2
        for ax in range(3):
            for sg in (-1,1):
                u,v=[i for i in range(3) if i!=ax]
                q=[]
                for a,b in ((-1,-1),(1,-1),(1,1),(-1,1)):
                    p=c.copy(); p[ax]+=sg*h[ax]; p[u]+=a*h[u]; p[v]+=b*h[v]; q.append(p)
                n=np.zeros(3); n[ax]=sg
                if np.dot(np.cross(q[1]-q[0],q[2]-q[0]),n)<0: q=q[::-1]
                uv=[((p[2] if ax==0 else p[0])*.5,-(p[2] if ax==1 else p[1])*.5) for p in q]
                for i in (0,1,2,0,2,3): s.tri(mat,[q[i]],[n],[uv[i]])
        if solid: s.col.append((c,np.array(size,float)))
    def cyl(s,mat,c,r,length,axis=1,seg=16):
        c=np.array(c,float); u,v=(axis+1)%3,(axis+2)%3
        def pt(a,e):
            p=c.copy(); p[u]+=r*math.cos(a); p[v]+=r*math.sin(a); p[axis]+=e*length/2; return p
        def nr(a):
            n=np.zeros(3); n[u]=math.cos(a); n[v]=math.sin(a); return n
        for i in range(seg):
            a,b=2*math.pi*i/seg,2*math.pi*(i+1)/seg
            for k,e in ((a,-1),(b,-1),(b,1),(a,-1),(b,1),(a,1)):
                s.tri(mat,[pt(k,e)],[nr(k)],[(k*r*.5,-pt(k,e)[axis]*.5)])
            for e in (-1,1):
                m=c.copy(); m[axis]+=e*length/2; n=np.zeros(3); n[axis]=e
                for p in ((m,pt(a,e),pt(b,e)) if e>0 else (m,pt(b,e),pt(a,e))):
                    s.tri(mat,[p],[n],[(p[u]*.5,p[v]*.5)])

def save(a,aid):
    blob=bytearray(); views=[]; acc=[]
    def put(arr,t,mm=False):
        arr=np.asarray(arr,np.float32)
        views.append({'buffer':0,'byteOffset':len(blob),'byteLength':arr.nbytes}); blob.extend(arr.tobytes())
        d={'bufferView':len(views)-1,'componentType':5126,'count':len(arr),'type':t}
        if mm: d.update(min=arr.min(0).tolist(),max=arr.max(0).tolist())
        acc.append(d); return len(acc)-1
    images=[]; mats=[]; prims=[]
    for name,(p,n,uv) in a.parts.items():
        base=len(images); col,rough,metal=MATS[name][:3]
        images+= [{'uri':f'../textures/{name}_{x}.png'} for x in ('albedo','normal','orm')]
        m={'name':name,'pbrMetallicRoughness':{'baseColorTexture':{'index':base},'metallicRoughnessTexture':{'index':base+2},'metallicFactor':metal,'roughnessFactor':1},'normalTexture':{'index':base+1}}
        if name=='lamp': m['emissiveFactor']=[1,.85,.55]
        mats.append(m)
        prims.append({'attributes':{'POSITION':put(p,'VEC3',True),'NORMAL':put(n,'VEC3'),'TEXCOORD_0':put(uv,'VEC2')},'material':len(mats)-1})
    meshes=[{'name':aid,'primitives':prims}]; nodes=[{'name':aid,'mesh':0}]
    for i,(c,size) in enumerate(a.col):   # Godot turns "-colonly" meshes into static collision
        t=Asset(); t.box('concrete',c,size); p=t.parts['concrete'][0]
        meshes.append({'primitives':[{'attributes':{'POSITION':put(p,'VEC3',True)}}]})
        nodes.append({'name':f'col{i}-colonly','mesh':len(meshes)-1})
    g={'asset':{'version':'2.0'},'scene':0,'scenes':[{'nodes':list(range(len(nodes)))}],'nodes':nodes,'meshes':meshes,'materials':mats,
       'images':images,'textures':[{'source':i} for i in range(len(images))],'accessors':acc,'bufferViews':views,'buffers':[{'byteLength':len(blob)}]}
    j=json.dumps(g).encode(); j+=b' '*(-len(j)%4)
    open(f'{OUT}/models/{aid}.glb','wb').write(struct.pack('<4sII',b'glTF',2,28+len(j)+len(blob))+struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(blob),b'BIN\0')+blob)
    return sum(len(p[0]) for p in a.parts.values())//3

# ---- asset definitions: add a function, it gets built ----
def chawl(wall,floors):
    a=Asset(); H=floors*3
    a.box(wall,(0,H/2,0),(10,H,6),True)
    for f in range(floors):
        y=f*3
        for i in range(4):
            x=-3.75+i*2.5
            a.box('wood',(x-.5,y+1.1,3.03),(.8,2.1,.08)); a.box('glass',(x+.5,y+1.6,3.03),(.8,1,.08))
            a.box('concrete',(x+.5,y+2.2,3.15),(1,.08,.35))
        if f:
            a.box('concrete',(0,y,3.6),(10,.15,1.2)); a.box('rust_metal',(0,y+1,4.15),(10,.07,.07))
            for i in range(34): a.box('rust_metal',(-4.95+i*.3,y+.5,4.15),(.04,1,.04))
        a.box('concrete',(2.6,y+.9,-3.2),(.8,.55,.4))
    a.box('concrete',(0,H+.15,0),(10.3,.3,6.3))
    a.cyl('paint_black',(-3,H+1.1,-1),.8,1.6); a.cyl('rust_metal',(4.85,H/2,3.08),.07,H)
    return a
def shop():
    a=Asset(); a.box('brick',(0,1.5,-1),(4,3,2),True)
    a.box('wood',(0,.5,.4),(3.6,1,.7),True); a.box('rust_metal',(0,2.7,.6),(4.3,.08,1.4))
    a.box('paint_green',(0,3.3,.02),(3.8,.7,.1))
    for i in range(7): a.cyl('glass',(-1.5+i*.5,1.2,.4),.14,.35)
    return a
def wheels(a,xs,zs,r=.34,w=.22):
    for x in xs:
        for z in zs: a.cyl('rubber',(x,r,z),r,w,0); a.cyl('concrete',(x,r,z),r*.5,w+.02,0)
def taxi():
    a=Asset(); a.box('paint_black',(0,.72,0),(1.65,.55,3.9)); a.box('glass',(0,1.25,-.15),(1.5,.5,1.9))
    a.box('paint_yellow',(0,1.55,-.15),(1.55,.1,1.95))
    for x in (-.74,.74):
        for z in (-1.08,-.15,.78): a.box('paint_yellow',(x,1.25,z),(.06,.5,.08))
        a.box('glass',(x*1.28,1.1,.85),(.2,.14,.08)); a.box('lamp',(x*.8,.78,1.96),(.3,.16,.04))
    wheels(a,(-.82,.82),(-1.25,1.25)); a.col.append((np.array((0,.9,0.)),np.array((1.75,1.4,3.9)))); return a
def auto():
    a=Asset(); a.box('paint_green',(0,.65,-.25),(1.3,.55,1.9)); a.box('paint_black',(0,1.0,.85),(.7,.7,.4))
    a.box('paint_yellow',(0,1.85,-.15),(1.35,.14,2.1)); a.box('paint_black',(0,1.35,-1.15),(1.3,.9,.08))
    a.box('glass',(0,1.55,.9),(1.1,.5,.05))
    for x in (-.62,.62): a.cyl('paint_black',(x,1.35,.88),.035,1.0); a.cyl('paint_black',(x,1.35,-.6),.035,1.0)
    a.box('wood',(0,.98,-.75),(1.1,.12,.5)); a.cyl('lamp',(0,1.1,1.07),.1,.05,2)
    wheels(a,(-.66,.66),(-.85,),.27,.16); wheels(a,(0,),(1.05,),.27,.14)
    a.col.append((np.array((0,.95,0.)),np.array((1.45,1.9,2.6)))); return a
def streetlight():
    a=Asset(); a.cyl('concrete',(0,.2,0),.22,.4); a.cyl('rust_metal',(0,3,0),.08,6)
    a.box('rust_metal',(.6,6,0),(1.3,.1,.1)); a.box('lamp',(1.2,5.9,0),(.4,.15,.25))
    a.col.append((np.array((0,3,0.)),np.array((.3,6,.3)))); return a
def road():
    a=Asset(); a.box('asphalt',(0,-.1,0),(8,.2,10),True)
    for z in (-3.5,0,3.5): a.box('road_white',(0,.003,z),(.14,.004,1.8))
    for x in (-5,5): a.box('concrete',(x,0,0),(2,.3,10),True)
    return a
def bench():
    a=Asset()
    for i in range(3): a.box('wood',(0,.48,-.16+i*.16),(1.8,.05,.13)); a.box('wood',(0,.68+i*.14,-.27),(1.8,.11,.04))
    for x in (-.8,.8): a.box('paint_black',(x,.24,0),(.07,.48,.45)); a.box('paint_black',(x,.72,-.3),(.07,.5,.04))
    a.col.append((np.array((0,.45,0.)),np.array((1.8,.9,.55)))); return a

ASSETS={'building_chawl_yellow':('building',lambda:chawl('plaster_yellow',3)),'building_chawl_blue':('building',lambda:chawl('plaster_blue',4)),
 'shop_tea':('building',shop),'vehicle_taxi':('vehicle',taxi),'vehicle_auto':('vehicle',auto),
 'street_light':('prop',streetlight),'street_bench':('prop',bench),'road_straight':('road',road)}

os.makedirs(TEX,exist_ok=True); os.makedirs(OUT+'/models',exist_ok=True)
for m in MATS: textures(m)
man={}
for aid,(cat,fn) in ASSETS.items():
    a=fn(); tris=save(a,aid)
    man[aid]={'category':cat,'file':f'res://assets/models/{aid}.glb','tris':tris,'materials':list(a.parts),'collision_boxes':len(a.col)}
    assert a.col, aid+' has no collision'
json.dump(man,open(OUT+'/manifest.json','w'),indent=1)
for k,v in man.items(): print(k,v['tris'],v['collision_boxes'])
