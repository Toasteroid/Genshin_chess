from pathlib import Path
import json, base64, urllib.request, time
base=Path('doc/墙族POC/wall_layers/final_materials'); cfg=json.load(open(r'C:\Users\DELL\.dsh\game-material-master\config.json',encoding='utf-8')); key=cfg['minimaxApiKey']
refs=[Path('game/assets/ui/furniture_hd/armchair_N.png'),Path('game/assets/ui/furniture_hd/tablelong_N.png')]
ref_imgs=[{'image_url':'data:image/png;base64,'+base64.b64encode(p.read_bytes()).decode('ascii')} for p in refs]
COMMON=('生成一张**四方连续无缝平铺材质贴图（tileable seamless texture）**，正方形 1024×1024；材质铺满整张画面、四边到边，上下左右可无缝循环；只画材质本身；不要墙、门、栅栏、家具、房间、地面、场景、边框、相框、内边距、暗角、中心主体、地平线、透视、人物、文字、水印、logo；平光、均匀漫射、无强方向光；日系奇幻手绘水彩+细线、低饱和晨雪冷调；'
 '图1/图2 只参考画风、笔触、纸面质感（忽略家具形状/内容）。')
jobs=[
 ('top_stone','冷灰石质顶面：**中深冷灰**（颜色接近旧墙顶灰，约 #666A70–#7E8288），低对比、细节克制；细石纹、极浅薄霜、水彩颗粒；**不要大理石粗纹/大裂纹/深色脉纹/强斑块**；整张均匀中深灰；'),
 ('side_stone','浅一档的**中冷灰石立面**（约 #8E9298–#A2A6AA）：细凿痕、轻微竖向石纹、极浅薄霜；低对比、不要大理石粗纹/强斑块；作为外侧/内侧立面与上缘第三材质；'),
 ('outer_brick','**细密米白/灰白砖面**（接近旧墙白砖，约 #D8D6CC–#EDEAE0）：整张约 **16 行细砖**（每行窄、砖块小而密、错缝），砖缝为深蓝灰细线；低对比、砖面浅色水彩与薄霜；**不要大砖块、不要强对比、不要红砖/暖黄砖**；'),
 ('outer_plank','**细密浅色木板**（接近旧墙浅木板，约 #C9C2B2–#E2DDD0）：整张约 **14–16 条细竖板**（每条窄），细木纹、低对比深色板缝、薄霜；**不要粗大木板、不要深褐色、不要强对比**；'),
 ('outer_smooth','**米白/浅灰灰泥墙面**（接近旧光面墙，约 #DBD8CE–#EEECE4）：细腻颗粒、极浅细裂纹、薄霜；低对比；**不要粗裂纹、不要大理石纹、不要强斑块**；'),
]
log=[]
for mid,desc in jobs:
    out=base/'candidates'/f'{mid}_v2_A.png'
    if out.exists(): print(mid,'skip'); continue
    prompt=COMMON+'\n材质内容：'+desc+'\n重要：这是平铺材质，不是物体插画；纹理均匀分布、无主次/中心构图；不要出现墙角/边缘/破洞/地面接触线。'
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
    (base/'gen_log_A_v2.json').write_text(json.dumps(log,ensure_ascii=False,indent=2)+'\n',encoding='utf-8'); time.sleep(2)
print('DONE',sum(1 for x in log if x.get('ok')),'/',len(jobs),flush=True)
