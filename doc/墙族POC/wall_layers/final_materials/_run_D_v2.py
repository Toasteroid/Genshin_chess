from pathlib import Path
import json, base64, urllib.request, time
base=Path('doc/墙族POC/wall_layers/final_materials'); cfg=json.load(open(r'C:\Users\DELL\.dsh\game-material-master\config.json',encoding='utf-8')); key=cfg['minimaxApiKey']
refs=[Path('game/assets/ui/furniture_hd/armchair_N.png'),Path('game/assets/ui/furniture_hd/tablelong_N.png')]
ref_imgs=[{'image_url':'data:image/png;base64,'+base64.b64encode(p.read_bytes()).decode('ascii')} for p in refs]
COMMON=('生成一张**四方连续无缝平铺材质贴图（tileable seamless texture）**，正方形 1024×1024；材质铺满整张画面、四边到边，上下左右可无缝循环；只画材质本身；不要墙、门、栅栏、家具、房间、地面、场景、边框、相框、内边距、暗角、中心主体、地平线、透视、人物、文字、水印、logo；平光、均匀漫射、无强方向光；日系奇幻手绘水彩+细线、低饱和晨雪冷调；'
 '**整体必须干净、明亮、浅色、低对比；不要黑色小点、黑色颗粒、黑色铆钉、铁艺网格、深色花纹、锈斑、污渍、高对比暗部或噪点**；图1/图2 只参考画风/纸面质感，忽略家具内容。')
jobs=[
 ('fence_solid','干净象牙白/浅奶油色**实心板面**：细腻抹灰/极浅木纹、极低对比、浅色细板缝；无深色斑点/黑洞/铆钉/花纹；'),
 ('fence_picket','干净象牙白/浅暖灰**木竖板**：细木纹、板缝细而浅、极低对比；**无深色凹槽/黑点/锈迹/深色木节**；'),
 ('fence_brick','干净**浅米白/浅暖灰细砖**：砖块小而密，浅灰细砖缝、低对比；**无深色砖/无蓝灰重砖/无黑点/无暗缝**；'),
 ('fence_frame','干净**浅暖灰木/浅石柱面**：细木纹/细石纹、低对比、比 outer 略深一档；**无铁艺铆钉/无黑色铁箍/无深色网格/无黑点/无锈**；'),
 ('fence_cap','干净**哑光浅石/薄雪压顶**：细腻颗粒、极浅水彩、低对比；**无深色晶洞/无黑点/无深蓝纹/无深色裂纹**；')]
log=[]
for mid,desc in jobs:
    out=base/'candidates'/f'{mid}_v2_D.png'
    if out.exists(): print(mid,'skip'); continue
    prompt=COMMON+'\n材质内容：'+desc+'\n重要：这是平铺材质，不是物体插画；整张均匀浅色；不要出现墙角/边缘/破洞/地面接触线。'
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
    (base/'gen_log_D_v2.json').write_text(json.dumps(log,ensure_ascii=False,indent=2)+'\n',encoding='utf-8'); time.sleep(2)
print('DONE',sum(1 for x in log if x.get('ok')),'/',len(jobs),flush=True)
