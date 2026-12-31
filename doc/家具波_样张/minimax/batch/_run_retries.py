from pathlib import Path
import json, base64, urllib.request, time
mb=Path('doc/家具波_样张/minimax/batch'); raw=mb/'raw'
for p in ['barrel_a_N_raw.png','barrel_a_E_raw.png','tableshort_E_raw.png','tableshort_S_raw.png']:
    if (raw/p).exists() and not (raw/('v1_'+p)).exists(): (raw/p).rename(raw/('v1_'+p))
cfg=json.load(open(r'C:\Users\DELL\.dsh\game-material-master\config.json',encoding='utf-8')); key=cfg['minimaxApiKey']
def run(name, ref_path, prompt, size='1024x1024'):
    img_b64=base64.b64encode(Path(ref_path).read_bytes()).decode('ascii')
    payload={'model':'MiniMax-H3-Image','prompt':prompt,'images':[{'image_url':'data:image/png;base64,'+img_b64}],'size':size,'n':1,'output_format':'png','response_format':'b64_json'}
    for attempt in (1,2,3):
        try:
            req=urllib.request.Request('https://api.minimaxi.com/v1/images/edits',data=json.dumps(payload).encode('utf-8'),headers={'Authorization':'Bearer '+key,'Content-Type':'application/json'},method='POST')
            with urllib.request.urlopen(req,timeout=600) as r: data=json.load(r)
            item=data['data'][0]
            if 'b64_json' in item:
                (raw/name).write_bytes(base64.b64decode(item['b64_json'])); print(name,'OK attempt',attempt,'rid',data.get('request_id'),flush=True); return
            print(name,'item err',str(item)[:200],flush=True)
        except Exception as e: print(name,'ERR',type(e).__name__,str(e)[:200],flush=True)
        time.sleep(3)
common=('严格保持图1中物体的精确视角、透视、外轮廓、结构比例、部件位置与画布占位；只允许在轮廓内增加手绘水彩细节、材质纹理与霜白；'
 '低饱和、晨雪冷调，手绘水彩+细线，平涂平光；背景纯色绿幕 #00FF00，均匀无阴影；只画这一个物体，不要地面、房间、背景杂物、投影、阴影、其他物体、人物、文字、水印、标签。')
barrel=('以图1为参考：图1是同一只木桶的 S 前视（已生成）。这是**一只木桶/圆桶**（竖向木板+深色铁箍+旧木色+霜白），不是书、不是本子、不是盒子、不是柜子、不是门。'
 '请生成同一只木桶的 {view}（镜头在木桶{cam}、正对{face}、略俯视约45°）。严格保持木桶造型/比例/材质/画布占位；不要改变视角、不要3/4、不要旋转；不要出现打开的书页/书脊/封面/纸页。'+common)
run('barrel_a_N_raw.png', raw/'barrel_a_S_raw.png', barrel.format(view='N 后视',cam='正后方',face='背面'))
run('barrel_a_E_raw.png', raw/'barrel_a_S_raw.png', barrel.format(view='E 右侧视',cam='正右方',face='右侧面'))
table=('以图1为参考：图1是同一张短桌的 N 后视（略俯视约45°，能看到米白方形桌面、桌面厚度与深木桌腿）。'
 '请生成同一张短桌的 {view}（镜头在桌子{cam}、正对{face}、略俯视约45°）。严格保持米白方形桌面、深木桌腿、比例与画布占位；正交/平行投影、无3/4偏转、无旋转、无透视变形；'
 '必须能看到桌面厚度和桌腿，不要纯俯视/平面图；不要改变轮廓/结构/部件位置；只增加手绘水彩细节、木纹、霜白；低饱和、晨雪冷调，手绘水彩+细线，平涂平光；'
 '背景纯色绿幕 #00FF00，均匀无阴影；只画这一张短桌，不要地面、房间、背景杂物、投影、阴影、其他物体、人物、文字、水印、标签。')
run('tableshort_E_raw.png', raw/'tableshort_N_raw.png', table.format(view='E 右侧视',cam='正右方',face='右侧面'))
run('tableshort_S_raw.png', raw/'tableshort_N_raw.png', table.format(view='S 前视',cam='正前方',face='正面'))
