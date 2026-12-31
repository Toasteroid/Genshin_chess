from pathlib import Path
import json, base64, urllib.request, time
mb=Path('doc/家具波_样张/minimax/b9'); raw=mb/'raw'
cfg=json.load(open(r'C:\Users\DELL\.dsh\game-material-master\config.json',encoding='utf-8')); key=cfg['minimaxApiKey']
jobs=json.loads((mb/'jobs.json').read_text(encoding='utf-8')); res=[]
for j in jobs:
    out=raw/f'{j["object"]}_raw.png'
    img_b64=base64.b64encode(Path(j['init']).read_bytes()).decode('ascii')
    payload={'model':'MiniMax-H3-Image','prompt':j['prompt'],'images':[{'image_url':'data:image/png;base64,'+img_b64}],'size':'1024x1024','n':1,'output_format':'png','response_format':'b64_json'}
    last=''
    for attempt in (1,2,3):
        try:
            req=urllib.request.Request('https://api.minimaxi.com/v1/images/edits',data=json.dumps(payload).encode('utf-8'),headers={'Authorization':'Bearer '+key,'Content-Type':'application/json'},method='POST')
            with urllib.request.urlopen(req,timeout=600) as r: data=json.load(r)
            item=(data.get('data') or [{}])[0]
            if 'b64_json' in item:
                out.write_bytes(base64.b64decode(item['b64_json'])); print(j['object'],'OK attempt',attempt,item.get('size'),flush=True)
                res.append({'object':j['object'],'path':j['path'],'ok':True,'attempt':attempt,'request_id':data.get('request_id',''),'revised_prompt':item.get('revised_prompt',''),'file':str(out)}); break
            last=str(item)[:250]; print(j['object'],'item err',last,flush=True)
        except Exception as e: last=str(e)[:250]; print(j['object'],'ERR',last,flush=True)
        time.sleep(3)
    else: res.append({'object':j['object'],'path':j['path'],'ok':False,'error':last})
(mb/'batch_log.json').write_text(json.dumps(res,ensure_ascii=False,indent=2)+'\n',encoding='utf-8'); print('DONE ok',sum(1 for r in res if r.get('ok')),'/',len(res),flush=True)
