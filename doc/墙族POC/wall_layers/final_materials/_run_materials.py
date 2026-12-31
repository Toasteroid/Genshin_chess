from pathlib import Path
import json, base64, urllib.request, time
base=Path('doc/墙族POC/wall_layers/final_materials'); cfg=json.load(open(r'C:\Users\DELL\.dsh\game-material-master\config.json',encoding='utf-8')); key=cfg['minimaxApiKey']
refs=[Path('game/assets/ui/furniture_hd/armchair_N.png'),Path('game/assets/ui/furniture_hd/tablelong_N.png')]
ref_imgs=[{'image_url':'data:image/png;base64,'+base64.b64encode(p.read_bytes()).decode('ascii')} for p in refs]
jobs=json.loads((base/'jobs.json').read_text(encoding='utf-8')); log=[]
for j in jobs:
    out=Path(j['out'])
    if out.exists():
        print(j['id'],'SKIP exists',flush=True); log.append({'id':j['id'],'ok':True,'skipped':True}); continue
    payload={'model':'MiniMax-H3-Image','prompt':j['prompt'],'images':ref_imgs,'size':'1024x1024','n':1,'output_format':'png','response_format':'b64_json'}
    ok=False; last=''
    for attempt in (1,2,3):
        try:
            req=urllib.request.Request('https://api.minimaxi.com/v1/images/edits',data=json.dumps(payload).encode('utf-8'),headers={'Authorization':'Bearer '+key,'Content-Type':'application/json'},method='POST')
            with urllib.request.urlopen(req,timeout=600) as r: data=json.load(r)
            item=(data.get('data') or [{}])[0]
            if 'b64_json' in item:
                out.write_bytes(base64.b64decode(item['b64_json'])); ok=True
                print(j['id'],'OK attempt',attempt,flush=True)
                log.append({'id':j['id'],'ok':True,'attempt':attempt,'request_id':data.get('request_id',''),'file':str(out)})
                break
            last=str(item)[:200]; print(j['id'],'item err',last,flush=True)
        except Exception as e:
            last=str(e)[:200]; print(j['id'],'ERR',last,flush=True)
        time.sleep(15)
    if not ok: log.append({'id':j['id'],'ok':False,'error':last})
    (base/'gen_log.json').write_text(json.dumps(log,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    time.sleep(2)
print('DONE ok',sum(1 for r in log if r.get('ok')),'/',len(jobs),flush=True)
