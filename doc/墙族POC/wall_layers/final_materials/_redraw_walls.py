from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import numpy as np, json, glob
base=Path('doc/墙族POC/wall_layers'); fm=base/'final_materials'; out=base/'walls'/'design_v3_redraw'; tiles=[f'r{r}c{c}' for r in range(4) for c in range(4)]
ROLES={'r0c0':'SW','r0c1':'NSW','r0c2':'ESW','r0c3':'NESW','r1c0':'W','r1c1':'NW','r1c2':'EW','r1c3':'NEW','r2c0':'S','r2c1':'NS','r2c2':'ES','r2c3':'NES','r3c0':'','r3c1':'N','r3c2':'E','r3c3':'NE'}
TYPES={
 'A':{'types':['wall_atlas_bricks','wall_atlas_planks','wall_atlas_smooth'],'band':(5,26,5,26),'top_h':12,'flank':6,'outer':{'wall_atlas_bricks':'outer_brick','wall_atlas_planks':'outer_plank','wall_atlas_smooth':'outer_smooth'},'top':'top_stone','side':'side_stone','mats_dir':'A_v2','kind':'stone'},
 'B':{'types':['compactedmachinery_atlas','rock_atlas','rockflecked_atlas','rockflecked_atlas_m'],'band':(4,27,4,27),'top_h':12,'flank':5,'outer':{'compactedmachinery_atlas':'outer_metal','rock_atlas':'outer_rock','rockflecked_atlas':'outer_fleck','rockflecked_atlas_m':'outer_moss'},'top':'top_stone','side':'side_stone','mats_dir':'A_v2','kind':'stone'},
 'C':{'types':['sandbags_atlas'],'band':(6,25,6,25),'top_h':10,'flank':5,'outer':{},'top':'sandbag_ochre','side':'sandbag_ochre','mats_dir':'','kind':'sandbag'},}
def loadmat(name,grp):
    if name=='sandbag_ochre': p=fm/'materials_derived'/'sandbag_ochre_256.png'
    elif grp=='A' or name in ('top_stone','side_stone'): p=fm/'runtime256'/'A_v2'/f'{name}.png'
    else: p=fm/'runtime256'/f'{name}.png'
    return np.asarray(Image.open(p).convert('RGB')).astype(np.float32)/255.0
def up(m): return np.asarray(Image.fromarray((m.astype(np.uint8))*255).resize((256,256),Image.Resampling.NEAREST))>127
def erode2(a):
    er=a.copy()
    for dy in (-2,-1,0,1,2):
        for dx in (-2,-1,0,1,2):
            if dx==0 and dy==0: continue
            sh=np.roll(np.roll(a,dy,0),dx,1)
            if dy<0: sh[dy:,:]=False
            if dy>0: sh[:dy,:]=False
            if dx<0: sh[:,dx:]=False
            if dx>0: sh[:,:dx]=False
            er &= sh
    return er
def build_type(grp,at):
    cfg=TYPES[grp]; x0,x1,y0,y1=cfg['band']; top_h=cfg['top_h']; flank=cfg['flank']; kind=cfg['kind']; oy0=y0+top_h
    alpha={}; masks={}
    for t in tiles:
        c=ROLES[t]; op=np.zeros((32,32),bool); top=np.zeros((32,32),bool); side=np.zeros((32,32),bool); outer=np.zeros((32,32),bool)
        def R(xa,ya,xb,yb,m):
            xa=max(0,xa); ya=max(0,ya); xb=min(31,xb); yb=min(31,yb)
            if xb>=xa and yb>=ya: m[ya:yb+1,xa:xb+1]=True; op[ya:yb+1,xa:xb+1]=True
        # center block + arms
        R(x0,y0,x1,y1,top)
        if 'E' in c: R(x1,y0,31,y1,top)
        if 'W' in c: R(0,y0,x0,y1,top)
        if 'N' in c: R(x0,0,x1,y0,top)
        if 'S' in c: R(x0,y1,x1,31,top)
        vert=('N' in c or 'S' in c); horiz=('E' in c or 'W' in c)
        if kind!='sandbag':
            # outer front face: bottom strip of horizontal arms / isolated
            ox0=ox1=None
            if 'E' in c and 'W' in c: ox0,ox1=0,31
            elif 'E' in c: ox0,ox1=((x1+1) if vert else x0),31
            elif 'W' in c: ox0,ox1=0,((x0-1) if vert else x1)
            elif not c: ox0,ox1=x0,x1
            if ox0 is not None:
                R(ox0,oy0,ox1,y1-1,outer)
            # side bevels: horizontal top row + bottom row; vertical flanks
            hd = [d for d in ('E','W') if d in c]; vd = [d for d in ('N','S') if d in c]
            is_corner = (len(hd) == 1 and len(vd) == 1)
            if 'E' in c or 'W' in c:
                xh0=0 if 'W' in c else x0; xh1=31 if 'E' in c else x1
                # 顶部倒角：N 向角块只画横臂（不横穿竖臂顶面）；其余整条
                if is_corner and vd[0] == 'N':
                    if 'E' in c: R(x1+1,y0,31,y0,side)
                    if 'W' in c: R(0,y0,x0-1,y0,side)
                else:
                    R(xh0,y0,xh1,y0,side)
                # 底部倒角：S 向角块只画横臂（否则会在竖臂顶面横穿出一条白线）；其余整条
                if is_corner and vd[0] == 'S':
                    if 'E' in c: R(x1+1,y1,31,y1,side)
                    if 'W' in c: R(0,y1,x0-1,y1,side)
                else:
                    R(xh0,y1,xh1,y1,side)
            if 'N' in c or 'S' in c:
                yv0=0 if 'N' in c else y0; yv1=31 if 'S' in c else y1
                R(x0,yv0,x0+flank-1,yv1,side); R(x1-flank+1,yv0,x1,yv1,side)
            # 角部转弯：竖臂的“内侧翼”在横臂顶面范围内让位，保证顶面 L 形连续（否则竖臂内侧浅色翼会切断横臂顶面，看起来转不过去）
            if is_corner:
                # 只清横臂顶面内部行（y0+1..oy0-1）；保留 y0 那一行顶部倒角，否则角部外缘的细白边会断一截
                if hd[0] == 'E':
                    side[y0+1:oy0, x1-flank+1:x1+1] = False
                else:
                    side[y0+1:oy0, x0:x0+flank] = False
            top = op & ~outer & ~side
        else:
            # sandbags: whole alpha uses sandbag; seams added in trim
            top = op.copy()
        # design trim ring 1px@32
        er=op.copy()
        for dy,dx in [(0,1),(0,-1),(1,0),(-1,0)]: er &= np.roll(op,(dy,dx),(0,1))
        trim=op&~er
        alpha[t]=op; masks[t]={'top':top,'side':side,'outer':outer,'trim':trim}
    return alpha,masks
# materials
mats={}
for grp,cfg in TYPES.items():
    mats[grp]={}
    for name in set([cfg['top'],cfg['side']]+list(cfg['outer'].values())):
        mats[grp][name]=loadmat(name,grp)
    mats[grp]['trim']=np.asarray(Image.open(fm/'runtime256'/'trim.png').convert('RGB')).astype(np.float32)/255.0
    mats[grp]['trim_brown']=np.asarray(Image.open(fm/'runtime256'/'D_v3'/'fence_frame.png').convert('RGB')).astype(np.float32)/255.0
# build finals, design masks, edge checks
allalpha={}
for grp,cfg in TYPES.items():
    for at in cfg['types']:
        alpha,masks=build_type(grp,at); allalpha[(grp,at)]=alpha
        d=out/grp/at; 
        for k in ['alpha','top','side','outer','trim']: (d/'masks'/k).mkdir(parents=True,exist_ok=True)
        for t in tiles:
            op=alpha[t]; mk=masks[t]
            for k in ['top','side','outer','trim']:
                Image.fromarray((mk[k]*255).astype(np.uint8)).save(d/'masks'/k/f'{t}.png')
            Image.fromarray((op*255).astype(np.uint8)).save(d/'masks'/'alpha'/f'{t}.png')
            # face id
            rgb=np.zeros((32,32,3),np.uint8); rgb[:]=[20,20,24]; rgb[op]=[255,255,255]; rgb[mk['top']]=[150,150,150]; rgb[mk['side']]=[120,180,255]; rgb[mk['outer']]=[245,170,70]; rgb[mk['trim']]=[40,190,90]
            Image.fromarray(rgb,'RGB').save(d/f'{t}_face32.png')
            # final 256
            a256=up(op); img=np.zeros((256,256,3),np.float32); tmat=mats[grp][cfg['top']]; img[:]=tmat
            for key,matname in [('outer',cfg['outer'].get(at,'')),('side',cfg['side'])]:
                if not matname: continue
                m=up(mk[key]); img[m]=mats[grp][matname][m]
            # 外部轮廓描边：只画不与邻格连接的边（避免连续墙出现拼砖网格）
            ring=a256&~erode2(a256); c=ROLES[t]
            if 'E' in c: ring[:,-2:]=False
            if 'W' in c: ring[:,:2]=False
            if 'N' in c: ring[:2,:]=False
            if 'S' in c: ring[-2:,:]=False
            if grp=='C':
                tr=ring.copy()
                for yy in range(0,256,80): tr[yy:min(256,yy+2),:]=True
                for xx in range(0,256,80): tr[:,xx:min(256,xx+2)]=True
                tr &= a256
                if 'E' in c: tr[:,-2:]=False
                if 'W' in c: tr[:,:2]=False
                if 'N' in c: tr[:2,:]=False
                if 'S' in c: tr[-2:,:]=False
                img[tr]=mats[grp]['trim_brown'][tr]
            else:
                img[ring]=mats[grp]['trim'][ring]
            Image.fromarray((np.clip(np.dstack([img,a256.astype(np.float32)]),0,1)*255).astype(np.uint8),'RGBA').save(fm/'final_tiles'/grp/f'{at}__{t}.png')
print('redraw walls built')
# edge alpha pairs
pairs=[]
for fn in glob.glob('game/data/maps/*.json'):
    d=json.load(open(fn,encoding='utf-8')); layers=d.get('layers',{}); pal=d.get('palette',{})
    arr=layers.get('walls'); palette=pal.get('walls',[])
    if not arr or not palette: continue
    cells=[]
    if isinstance(arr[0],list) and arr[0] and isinstance(arr[0][0],list):
        for row in arr:
            for run in row: cells += [int(run[1])]*int(run[0])
    else: continue
    w,h=d['size'][0],d['size'][1]
    if len(cells)!=w*h: continue
    for i,v in enumerate(cells):
        if v<0 or v>=len(palette): continue
        path=str(palette[v]);
        if '/wall/' not in path: continue
        at=path.split('/wall/')[1].split('/')[0]
        grp=next((g for g,c in TYPES.items() if at in c['types']),None)
        if grp is None: continue
        for di,cond,ori in [(1,i%w+1<w,'h'),(w,i+w<w*h,'v')]:
            if not cond: continue
            v2=cells[i+di]; p2=str(palette[v2]) if 0<=v2<len(palette) else ''
            if '/wall/' in p2 and p2.split('/wall/')[1].split('/')[0]==at: pairs.append((grp,at,Path(path).stem,Path(p2).stem,ori))
worst=0; bad=0; cnt={}
for grp,at,t1,t2,ori in pairs:
    f1=allalpha[(grp,at)][t1]; f2=allalpha[(grp,at)][t2]; ea=f1[:,-1] if ori=='h' else f1[-1,:]; eb=f2[:,0] if ori=='h' else f2[0,:]
    m=float(((ea>0)!=(eb>0)).mean()); worst=max(worst,m); bad+=(m>0); cnt[grp]=cnt.get(grp,0)+1
print('wall alpha edge pairs',len(pairs),'by',cnt,'bad',bad,'worst',worst)
