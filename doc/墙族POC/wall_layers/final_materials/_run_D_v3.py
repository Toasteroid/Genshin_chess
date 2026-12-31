from pathlib import Path
import json, base64, urllib.request, time
base=Path('doc/墙族POC/wall_layers/final_materials'); cfg=json.load(open(r'C:\Users\DELL\.dsh\game-material-master\config.json',encoding='utf-8')); key=cfg['minimaxApiKey']
refs=[Path('game/assets/ui/furniture_hd/tablelong_N.png')]
ref_imgs=[{'image_url':'data:image/png;base64,'+base64.b64encode(p.read_bytes()).decode('ascii')} for p in refs]
COMMON=('生成一张**四方连续无缝平铺材质贴图（tileable seamless texture）**，正方形 1024×1024；材质铺满整张画面、四边到边，上下左右可无缝循环；只画材质本身；不要墙、门、栅栏、家具、房间、地面、场景、边框、相框、内边距、暗角、中心主体、地平线、透视、人物、文字、水印、logo；平光、均匀漫射、无强方向光；日系奇幻手绘水彩+细线、低饱和晨雪冷调；'
 '**这是木头材质：要有清楚的木纹与木板/木料质感，暖木色（棕/蜜/胡桃），不要白色/象牙/白漆、不要石材、不要铁艺/铆钉/黑点/锈迹/深色噪点；低对比、干净**；图1 只参考画风、水彩笔触与木纹画法，忽略桌子形状/构图。')
jobs=[
 ('fence_solid','**浅橡木/暖蜂蜜色实心木板面**：竖向木板、细木纹、浅板缝，暖木色（约 #C9A46A–#B58A52），低对比、干净；不要白色/白漆；'),
 ('fence_picket','**暖蜂蜜/浅胡桃色木尖桩材质**：竖向木纹、细而浅的板缝、极少木节，暖木色（约 #B98A4E–#A9723A），低对比、干净；不要白色/白漆/深色木槽/黑点；'),
 ('fence_frame','**深胡桃/暖褐木柱与横档材质**：细木纹、低对比、比 outer 深一档（约 #6E4E32–#8A623C）；**不要黑色铁艺/铆钉/网格/黑点/锈；不要白/象牙**；'),
 ('fence_cap','**暖蜜色木压顶/横梁木纹**：细木纹、少量薄雪轻覆，整体是木头（约 #B58A52–#C9A46A）；**不要白色石材/白色/晶洞/黑点/深蓝纹**；')]
log=[]
for mid,desc in jobs:
    out=base/'candidates'/f'{mid}_v3_wood.png'
    if out.exists(): print(mid,'skip'); continue
    prompt=COMMON+'\n材质内容：'+desc+'\n重要：这是平铺材质，不是物体插画；整张均匀暖木色；不要出现墙角/边缘/破洞/地面接触线。'
    payload={'model':'MiniMax-H3-Image','prompt':prompt,'images':ref_imgs,'size':'1024x1024','n':1,'output_format':'png','response_format':'b64_json'}
    ok=False; last=''
    for attempt in (1,2,3):
        try:
            req=urllib.request.Request('https://api.minimaxi.com/v1/images/edits',data=json.dumps(payload).encode('utf-8'),headers={'Authorization':'Bearer '+key,'Content-Type':'application/json'},method='POST')
            with urllib.request.urlopen(req,timeout=600) as r: data=json.load(r)
            item=(data.get('data') or [{}])[0]
            if 'b64_json' in item:
                out.write_bytes(base64.b64decode(item['b64_json'])); ok=True; print(mid,'OK attempt',attempt,flush=True); log.append({'id':mid,'ok':True,'attempt':attempt,'rid':data.get('request_id','')}); break
            last=str(item)[:200]
        except Exception as e: last=str(e)[:200]
        time.sleep(12)
    if not ok: print(mid,'FAIL',last,flush=True); log.append({'id':mid,'ok':False,'error':last})
    (base/'gen_log_D_v3.json').write_text(json.dumps(log,ensure_ascii=False,indent=2)+'\n',encoding='utf-8'); time.sleep(2)
print('DONE',sum(1 for x in log if x.get('ok')),'/',len(jobs),flush=True)
