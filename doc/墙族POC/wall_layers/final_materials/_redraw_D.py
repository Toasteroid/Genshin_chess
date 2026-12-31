from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import numpy as np, json
root=Path('game/assets/ui/fence'); tiles=[f'r{r}c{c}' for r in range(4) for c in range(4)]; used=['Solidfence','Picket_Planks','Brickfence_short']; base=Path('doc/墙族POC/wall_layers'); fm=base/'final_materials'; out=base/'fences'/'design_v3_redraw'
def sig(a):
    seg=[]; cur=int(a[0]); n=1
    for v in a[1:]:
        if int(v)==cur: n+=1
        else: seg.append((cur,n)); cur=int(v); n=1
    seg.append((cur,n)); return seg
def classify(arr, profiles):
    s=sig(arr)
    for k,v in profiles.items():
        if s==v: return k
    return '?'
cfg={
 'Picket_Planks':{'H':[(0,12),(1,5),(0,2),(1,5),(0,8)],'V':[(0,13),(1,6),(0,13)],'PE':[(0,5),(1,23),(0,4)],'P8':[(0,12),(1,8),(0,12)],'kind':'picket'},
 'Solidfence':{'H':[(0,7),(1,20),(0,5)],'V':[(0,12),(1,8),(0,12)],'PE':[(0,4),(1,24),(0,4)],'P8':[(0,12),(1,8),(0,12)],'kind':'solid'},
 'Brickfence_short':{'H':[(0,8),(1,17),(0,7)],'V':[(0,12),(1,8),(0,12)],'PE':[(0,6),(1,20),(0,6)],'P8':[(0,12),(1,8),(0,12)],'kind':'brick'}}
roles={}
for at in used:
    roles[at]={}
    for t in tiles:
        a=(np.asarray(Image.open(root/at/f'{t}.png').convert('RGBA'))[...,3]>127).astype(int); c=cfg[at]
        roles[at][t]={'N':classify(a[0,:],{'V':c['V'],'P8':c['P8']}),'E':classify(a[:,-1],{'H':c['H'],'PE':c['PE']}),'S':classify(a[-1,:],{'V':c['V'],'P8':c['P8']}),'W':classify(a[:,0],{'H':c['H'],'PE':c['PE']})}
def gen(at):
    kind=cfg[at]['kind']; res={}
    for t in tiles:
        r=roles[at][t]; op=np.zeros((32,32),bool); topm=np.zeros((32,32),bool); sidem=np.zeros((32,32),bool); outm=np.zeros((32,32),bool)
        def rect(x0,y0,x1,y1,mask):
            x0=max(0,x0); y0=max(0,y0); x1=min(31,x1); y1=min(31,y1)
            if x1>=x0 and y1>=y0: mask[y0:y1+1,x0:x1+1]=True; op[y0:y1+1,x0:x1+1]=True
        cpost = r['N'] in ('V','P8') or r['S'] in ('V','P8'); epe=r['E']=='PE'; wpe=r['W']=='PE'
        x0=None; x1=None
        if r['W']=='H' and r['E']=='H': x0,x1=0,31
        elif r['E']=='H': x0=19 if cpost else (8 if wpe else 0); x1=31
        elif r['W']=='H': x0=0; x1=12 if cpost else (23 if epe else 31)
        if x0 is not None:
            if kind=='picket':
                for yy in [(12,16),(19,23)]: rect(x0,yy[0],x1,yy[1],sidem)
                for cx in [5,16,27]:
                    if not (x0+2 <= cx <= x1-2): continue
                    if cpost and 11 <= cx <= 20: continue
                    if epe and cx >= 23: continue
                    if wpe and cx <= 8: continue
                    for yy,w in [(5,2),(6,4),(7,6)]: rect(cx-(w//2),yy,cx-(w//2)+w-1,yy,outm)
                    rect(cx-3,8,cx+2,27,outm)
            else:
                y0,y1=(7,26) if kind=='solid' else (8,24); rect(x0,y0,x1,y1,outm)
        if cpost:
            y0=0 if r['N'] in ('V','P8') else 5; y1=31 if r['S'] in ('V','P8') else 27
            if kind=='picket':
                rect(13,y0,18,y1,sidem)
                if r['N']=='P8': rect(12,0,19,2,sidem)
                if r['S']=='P8': rect(12,29,19,31,sidem)
            else: rect(12,y0,19,y1,sidem)
        elif r['N']=='?' and r['S']=='?' and r['E']=='?' and r['W']=='?': rect(12,5,19,27,sidem)
        if epe: rect(24,4 if kind=='solid' else (5 if kind=='picket' else 6),31,27 if kind!='brick' else 25,sidem)
        if wpe: rect(0,4 if kind=='solid' else (5 if kind=='picket' else 6),7,27 if kind!='brick' else 25,sidem)
        if kind=='picket':
            if cpost and r['N'] not in ('V','P8'): rect(13,2,18,4,topm)
            if epe: rect(24,2,30,4,topm)
            if wpe: rect(1,2,7,4,topm)
            if not cpost and not epe and not wpe: rect(13,2,18,4,topm)
        else:
            if cpost and r['N'] not in ('V','P8'): rect(12,2,19,4,topm)
            if epe: rect(24,1 if kind=='solid' else 3,31,3 if kind=='solid' else 5,topm)
            if wpe: rect(0,1 if kind=='solid' else 3,7,3 if kind=='solid' else 5,topm)
            if not cpost and not epe and not wpe: rect(12,2,19,4,topm)
        # picket/panel in front of rails: remove from side; then trim ring
        sidem &= ~outm
        er=op.copy()
        for dy,dx in [(0,1),(0,-1),(1,0),(-1,0)]: er &= np.roll(op,(dy,dx),(0,1))
        trim=op&~er
        res[t]={'alpha':op,'outer':outm,'side':sidem,'top':topm,'trim':trim}
    return res
def up(m): return np.asarray(Image.fromarray((m.astype(np.uint8))*255).resize((256,256),Image.Resampling.NEAREST))>127
M={'oak':np.asarray(Image.open(fm/'runtime256'/'D_v3'/'fence_solid.png').convert('RGB')).astype(np.float32)/255.0,'mid':np.asarray(Image.open(fm/'materials_derived'/'fence_midbrown_256.png').convert('RGB')).astype(np.float32)/255.0,'cap':np.asarray(Image.open(fm/'runtime256'/'D_v3'/'fence_cap.png').convert('RGB')).astype(np.float32)/255.0,'dark':np.asarray(Image.open(fm/'runtime256'/'D_v3'/'fence_frame.png').convert('RGB')).astype(np.float32)/255.0,'brick':np.asarray(Image.open(fm/'runtime256'/'A_v2'/'outer_brick.png').convert('RGB')).astype(np.float32)/255.0}
newalpha={}
for at in used:
    res=gen(at); newalpha[at]=res
    for t in tiles:
        d=res[t]; op=d['alpha']; rgb=np.zeros((32,32,3),np.uint8); rgb[:]=[20,20,24]; rgb[op]=[245,170,70]; rgb[d['side']]=[180,110,60]; rgb[d['top']]=[250,240,210]; rgb[d['trim']]=[40,190,90]
        Image.fromarray(rgb,'RGB').save(out/'layers'/at/'face_id'/f'{t}_face32.png')
        for key in ['outer','side','top','trim']: Image.fromarray((d[key]*255).astype(np.uint8)).save(out/'layers'/at/'masks'/key/f'{t}.png')
        Image.fromarray(((~op)*255).astype(np.uint8)).save(out/'layers'/at/'masks'/'void'/f'{t}.png')
        a256=up(op); img=np.zeros((256,256,3),np.float32); base_mat=M['brick'] if at=='Brickfence_short' else M['oak']; img[:]=base_mat
        sm=up(d['side']); tm=up(d['top']); img[sm]=M['mid'][sm]; img[tm]=M['cap'][tm]
        # 细描边：256 空间 2px 内环（不是 1px@32=8px 的粗环，粗环会盖住尖桩尖成倒三角）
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
        trm=a256&~er; img[trm]=M['dark'][trm]
        Image.fromarray((np.clip(np.dstack([img,a256.astype(np.float32)]),0,1)*255).astype(np.uint8),'RGBA').save(fm/'final_tiles'/'D'/f'{at}__{t}.png')
# edge pairs
pairs=[]
for fn in __import__('glob').glob('game/data/maps/*.json'):
    d=json.load(open(fn,encoding='utf-8')); layers=d.get('layers',{}); pal=d.get('palette',{})
    for layer in ['fences','walls','props']:
        arr=layers.get(layer); palette=pal.get(layer,[])
        if not arr or not palette: continue
        cells=[]
        if isinstance(arr[0],list) and arr[0] and isinstance(arr[0][0],list):
            for row in arr:
                for run in row: cells += [int(run[1])]*int(run[0])
        else:
            for run in arr: cells += [int(run[1])]*int(run[0])
        w,h=d['size'][0],d['size'][1]
        if len(cells)!=w*h: continue
        for i,v in enumerate(cells):
            if v<0 or v>=len(palette): continue
            path=str(palette[v])
            if '/fence/' not in path: continue
            at=path.split('/fence/')[1].split('/')[0]
            if at not in used: continue
            for di,cond,ori in [(1,i%w+1<w,'h'),(w,i+w<w*h,'v')]:
                if not cond: continue
                v2=cells[i+di]; p2=str(palette[v2]) if 0<=v2<len(palette) else ''
                if '/fence/' in p2 and p2.split('/fence/')[1].split('/')[0]==at: pairs.append((at,Path(path).stem,Path(p2).stem,ori))
worst=0; bad=0
for at,t1,t2,ori in pairs:
    f1=newalpha[at][t1]['alpha']; f2=newalpha[at][t2]['alpha']; ea=f1[:,-1] if ori=='h' else f1[-1,:]; eb=f2[:,0] if ori=='h' else f2[0,:]
    m=float(((ea>0)!=(eb>0)).mean()); worst=max(worst,m); bad+=(m>0)
print('edge pairs',len(pairs),'bad',bad,'worst',worst)
# zoom
def font(sz):
    try: return ImageFont.truetype('C:/Windows/Fonts/msyh.ttc',sz)
    except Exception: return ImageFont.load_default()
d=json.load(open('game/data/maps/fairy_village_trainground.json',encoding='utf-8')); arr=d['layers']['walls']; p=d['palette']['walls']; cells=[]
for row in arr:
    for run in row: cells += [int(run[1])]*int(run[0])
w,h=d['size'][0],d['size'][1]; cw,ch,x0,y0,cell=14,10,6,53,88; W=2*cw*cell+40; H=ch*cell+90; b=Image.new('RGB',(W,H),(22,22,24)); dr=ImageDraw.Draw(b); dr.text((12,10),'D 重画 v10：16 块新几何（尖桩在横档前，等宽尖桩/横档/柱/压顶；不用旧 alpha）· fairy_village_trainground 6,53 14×10',font=font(12),fill=(240,240,240))
for side,xoff in [(0,12),(1,32+cw*cell)]:
    bg=Image.new('RGB',(cw*cell,ch*cell),(44,46,52)); bg2=Image.new('RGBA',(cw*cell,ch*cell),(0,0,0,0))
    for dy in range(ch):
        for dx in range(cw):
            v=cells[(y0+dy)*w+x0+dx]
            if v<0 or v>=len(p): continue
            path=str(p[v]); img=None
            if side==1 and '/fence/' in path and path.split('/fence/')[1].split('/')[0] in used:
                at=path.split('/fence/')[1].split('/')[0]; img=Image.open(fm/'final_tiles'/'D'/f'{at}__{Path(path).stem}.png').convert('RGBA').resize((cell,cell),Image.Resampling.LANCZOS)
            if img is None: img=Image.open('game/'+path.replace('res://','')).convert('RGBA').resize((cell,cell),Image.Resampling.LANCZOS)
            bg2.alpha_composite(img,(dx*cell,dy*cell))
    bg.paste(bg2,(0,0),bg2); b.paste(bg,(xoff,50)); dr.text((xoff,30),'旧 32' if side==0 else 'D 重画 v10（新几何）',font=font(13),fill=(255,220,120))
b.save(fm/'zoom'/'zoom_D_v10_redraw.jpg',quality=95)
# sets
sh=Image.new('RGB',(3*410+20,440),(22,22,24)); dd=ImageDraw.Draw(sh); dd.text((10,8),'D 重画 v10：三个类型 16 块新几何（4×4）',font=font(12),fill=(240,240,240))
for ci,at in enumerate(used):
    x0g=20+ci*410
    for i,t in enumerate(tiles):
        im=Image.open(fm/'final_tiles'/'D'/f'{at}__{t}.png').convert('RGBA').resize((96,96),Image.Resampling.LANCZOS); bg=Image.new('RGB',(96,96),(60,62,68)); bg.paste(im,(0,0),im); sh.paste(bg,(x0g+(i%4)*96,50+(i//4)*96))
    dd.text((x0g,28),at,font=font(11),fill=(255,220,120))
sh.save(fm/'D_v10_redraw_sets.jpg',quality=94); print('saved')
