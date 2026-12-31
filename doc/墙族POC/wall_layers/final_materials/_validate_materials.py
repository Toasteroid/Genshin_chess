from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import numpy as np, json
base=Path('doc/墙族POC/wall_layers/final_materials'); m=json.load(open(base/'material_manifest.json',encoding='utf-8')); ids=[x['id'] for x in m['materials']]
def font(sz):
    try: return ImageFont.truetype('C:/Windows/Fonts/msyh.ttc',sz)
    except Exception: return ImageFont.load_default()
metrics={}; missing=[]; imgs={}
for mid in ids:
    p=base/'candidates'/f'{mid}_v1.png'
    if not p.exists(): missing.append(mid); continue
    im=Image.open(p).convert('RGB'); imgs[mid]=im
    a=np.asarray(im.resize((256,256),Image.Resampling.LANCZOS)).astype(np.float32)
    lr=float(np.abs(a[:,0,:]-a[:,-1,:]).mean()); tb=float(np.abs(a[0,:,:]-a[-1,:,:]).mean())
    g=a.mean(axis=2); sat=(a.max(axis=2)-a.min(axis=2))/np.maximum(a.max(axis=2),1e-6)
    metrics[mid]={'size':im.size,'wrap_lr':round(lr,2),'wrap_tb':round(tb,2),'luma':round(float(g.mean()),1),'sat':round(float(sat.mean()),3)}
print('missing',missing)
for k,v in metrics.items(): print(k,v)
(base/'materials_metrics_v1.json').write_text(json.dumps(metrics,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
# contact sheet 5x5
ids_done=[i for i in ids if i in imgs]; cols=5; rows=(len(ids_done)+cols-1)//cols; cell=230; W=cols*cell+20; H=50+rows*(cell+26)+10
sheet=Image.new('RGB',(W,H),(22,22,24)); dr=ImageDraw.Draw(sheet); dr.text((10,8),'最终材质候选 v1（25 料 × 1 候选；1024 原图缩略；零手拼；平铺检查见 metrics）',font=font(13),fill=(240,240,240))
for i,mid in enumerate(ids_done):
    x=10+(i%cols)*cell; y=40+(i//cols)*(cell+26)
    im=imgs[mid].resize((cell-10,cell-10),Image.Resampling.LANCZOS); sheet.paste(im,(x,y)); dr.text((x,y+cell-8),mid,font=font(11),fill=(255,220,120))
sheet.save(base/'materials_contact_sheet_v1.jpg',quality=94); print('sheet',sheet.size)
