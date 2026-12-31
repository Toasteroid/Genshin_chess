from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import numpy as np, json
base=Path('doc/墙族POC/wall_layers'); fm=base/'final_materials'; out=base/'doors'/'redraw_v2'; out.mkdir(parents=True,exist_ok=True)
tiles=['door_doorsimple']
# 32px geometry: 30x21 solid footprint x1..30,y5..25; symmetric double door
op=np.zeros((32,32),bool); top=np.zeros((32,32),bool); side=np.zeros((32,32),bool); outer=np.zeros((32,32),bool); trim=np.zeros((32,32),bool)
def R(x0,y0,x1,y1,m):
    op[y0:y1+1,x0:x1+1]=True; m[y0:y1+1,x0:x1+1]=True
R(1,5,30,25,outer)          # base footprint
R(4,8,14,22,outer); R(17,8,27,22,outer)  # panels
R(1,7,30,7,side); R(1,25,30,25,side)     # top/bottom frame bars
R(1,8,3,24,side); R(28,8,30,24,side)     # posts
R(15,8,16,22,side)                        # center seam
R(1,5,30,6,top)                            # lintel
R(4,23,27,24,top)                          # sill
# handles (dark)
R(13,14,14,16,trim); R(17,14,18,16,trim)
# trim ring at 256 later; masks at 32: trim handles + ring
# build 256
def up(m): return np.asarray(Image.fromarray((m.astype(np.uint8))*255).resize((256,256),Image.Resampling.NEAREST))>127
M={'oak':np.asarray(Image.open(fm/'runtime256'/'D_v3'/'fence_solid.png').convert('RGB')).astype(np.float32)/255.0,
   'mid':np.asarray(Image.open(fm/'materials_derived'/'fence_midbrown_256.png').convert('RGB')).astype(np.float32)/255.0,
   'cap':np.asarray(Image.open(fm/'runtime256'/'D_v3'/'fence_cap.png').convert('RGB')).astype(np.float32)/255.0,
   'dark':np.asarray(Image.open(fm/'runtime256'/'D_v3'/'fence_frame.png').convert('RGB')).astype(np.float32)/255.0}
a256=up(op); img=np.zeros((256,256,3),np.float32); img[:]=M['oak']
for key,mat in [('side','mid'),('top','cap')]:
    m=up(globals()[key]); img[m]=M[mat][m]
# thin 2px ring at 256
er=a256.copy()
for dy in (-2,-1,0,1,2):
    for dx in (-2,-1,0,1,2):
        if dx==0 and dy==0: continue
        sh=np.roll(np.roll(a256,dy,0),dx,1)
        if dy<0: sh[dy:,:]=False
        if dy>0: sh[:dy,:]=False
        if dx<0: sh[:,dx:]=False
        if dx>0: sh[:,:dx]=False
        er &= sh
ring=a256&~er
hm=up(trim); trm=ring|hm
img[trm]=M['dark'][trm]
arr=np.clip(np.dstack([img,a256.astype(np.float32)]),0,1)
arr[:,128:]=arr[:,:128][:,::-1]  # strict mirror
Image.fromarray((arr*255).astype(np.uint8),'RGBA').save(fm/'final_tiles'/'door'/'door_doorsimple.png')
# save masks 32 + face
for k,a in [('void',~op),('outer',outer),('side',side),('top',top),('trim',trim)]:
    (out/'masks'/k).mkdir(parents=True,exist_ok=True); Image.fromarray((a*255).astype(np.uint8)).save(out/'masks'/k/'door_doorsimple.png')
rgb=np.zeros((32,32,3),np.uint8); rgb[:]=[20,20,24]; rgb[op]=[245,170,70]; rgb[side]=[180,110,60]; rgb[top]=[250,240,210]; rgb[trim]=[40,190,90]
Image.fromarray(rgb,'RGB').save(out/'face_door_doorsimple_32.png')
# symmetry check
aa=np.asarray(Image.open(fm/'final_tiles'/'door'/'door_doorsimple.png').convert('RGBA')); print('door alpha rows',[(y,int((aa[y,:,3]>127).sum())) for y in range(0,256,32)]); print('mirror diff',int((aa[:, :128]!=aa[:, 128:][:, ::-1]).sum()))
print('door rebuilt')
