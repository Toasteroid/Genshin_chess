from pathlib import Path
import json, base64, urllib.request, time
mb=Path('doc/家具波_样张/minimax/b7'); inits=mb/'inits'; rw=mb/'rework'
cfg=json.load(open(r'C:\Users\DELL\.dsh\game-material-master\config.json',encoding='utf-8')); key=cfg['minimaxApiKey']
STYLE=('统一画风：日系奇幻手绘水彩+细线游戏素材；清透水彩晕染 + 薄厚涂 + 克制的深蓝灰细线，平涂平光；低饱和、晨雪冷调；米白/灰白、浅旧木、深胡桃木、深灰蓝铁件为主，少量霜白；'
 '不要写实摄影、不要 3D/CG 塑料感、不要厚涂油画、不要像素风、不要高饱和、不要赛博/现代科幻。')
common=('严格保持图1的视角、朝向、透视、外轮廓、结构比例、部件位置、多格拼接关系与画布占比；不要旋转、不要斜视、不要改成 3/4 视角、不要改变视角、不要改变轮廓/结构/部件位置；'
 '只在轮廓内部增加手绘水彩细节、材质纹理、缝线/木纹/铁锈/玻璃反光/霜白与轻柔色系；'+STYLE+
 '背景为纯色绿幕（标准 chroma key 绿 #00FF00），均匀无阴影；只画这一个物体这一面，不要地面、房间、背景杂物、投影、阴影、其他物体、人物、文字、水印、标签；不要改变多格的格数/宽高比例。')
jobs=[
 {'object':'tablesmithingfueled','view':'S','out':'tablesmithingfueled_S_v2_raw.png','size':'3072x1024',
  'refs':[inits/'tablesmithingfueled_S_clean_green.png', mb/'keyed'/'tablesmithingfueled_N_keyed.png'],
  'prompt':('以图1为布局/占位参考（旧锻造台 S 的 3×1 横长布局，已去掉黑框）；图2是同一张锻造台 N 后视的已定稿画风/材质参考（只参考深胡桃木、深灰蓝铁件、铁砧/工具/炉火与手绘水彩质感，不参考图2的视角）。'
   '请重绘这张锻造台的 S 前视（镜头在正前方、正对台面正面、略俯视约45°；3×1 横长）：与图2同一张锻造台——深胡桃木台面、深灰蓝铁件、铁砧/铁锤/铁钳/铁条、右侧炉灶/铁炉门；'
   '不要玻璃、不要电视/显示屏/发光玻璃窗/霓虹灯/科幻面板；旧图中央的灰色面板请画成旧铁炉门或铁板/木格，不要玻璃反光；不要浅白台面；保持 3×1 布局；'+common)},
 {'object':'tablesculpting','view':'E','out':'tablesculpting_E_v2_raw.png','size':'1024x3072',
  'refs':[inits/'tablesculpting_E_clean_green.png', mb/'keyed'/'tablesculpting_N_keyed.png'],
  'prompt':('以图1为布局参考（旧雕刻台 E 的 1×3 竖长布局，已去掉黑框/黑边）；图2是同一张雕刻台 N 的已定稿画风/材质参考（只参考浅白石台、木料、石块、雕刻工具与手绘水彩质感，不参考图2的视角）。'
   '请重绘这张雕刻台的 E 右侧视（镜头在正右方、正对右侧面、略俯视约45°；1×3 竖长）：与图2同一张雕刻台——浅灰白/米白台面、石块/石料/木料/雕刻工具沿竖向分布；'
   '不要黑色边框、不要黑边/相框/画框；不要大面积留白/白板；物体充满 1×3 竖向画布（只留少量透明边）；保持与 N/S 同材质/同画风；'+common)},
]
out=[]
for j in jobs:
    images=[{'image_url':'data:image/png;base64,'+base64.b64encode(p.read_bytes()).decode('ascii')} for p in j['refs']]
    payload={'model':'MiniMax-H3-Image','prompt':j['prompt'],'images':images,'size':j['size'],'n':1,'output_format':'png','response_format':'b64_json'}
    for attempt in (1,2,3):
        try:
            req=urllib.request.Request('https://api.minimaxi.com/v1/images/edits',data=json.dumps(payload).encode('utf-8'),headers={'Authorization':'Bearer '+key,'Content-Type':'application/json'},method='POST')
            with urllib.request.urlopen(req,timeout=600) as r: data=json.load(r)
            item=(data.get('data') or [{}])[0]
            if 'b64_json' in item:
                (rw/j['out']).write_bytes(base64.b64decode(item['b64_json'])); print(j['object'],j['view'],'OK attempt',attempt,'size',item.get('size'),flush=True); out.append({'object':j['object'],'view':j['view'],'ok':True,'attempt':attempt,'request_id':data.get('request_id',''),'revised_prompt':item.get('revised_prompt','')}); break
            print('item err',str(item)[:200],flush=True)
        except Exception as e: print('ERR',type(e).__name__,str(e)[:200],flush=True)
        time.sleep(3)
    else: out.append({'object':j['object'],'view':j['view'],'ok':False})
(rw/'rework_log.json').write_text(json.dumps(out,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
