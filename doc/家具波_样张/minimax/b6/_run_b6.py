from pathlib import Path
import json, base64, urllib.request, urllib.error, time
from concurrent.futures import ThreadPoolExecutor, as_completed
mb=Path('doc/家具波_样张/minimax/b6'); raw=mb/'raw'
cfg=json.load(open(r'C:\Users\DELL\.dsh\game-material-master\config.json',encoding='utf-8')); key=cfg['minimaxApiKey']
jobs=json.loads((mb/'jobs.json').read_text(encoding='utf-8'))
def run(j):
    o,v=j['object'],j['view']; out=raw/f'{o}_{v}_raw.png'
    if out.exists(): return {'object':o,'view':v,'ok':True,'skipped':True}
    img_b64=base64.b64encode(Path(j['init']).read_bytes()).decode('ascii')
    payload={'model':'MiniMax-H3-Image','prompt':j['prompt'],'images':[{'image_url':'data:image/png;base64,'+img_b64}],'size':j['size'],'n':1,'output_format':'png','response_format':'b64_json'}
    last=''
    for attempt in (1,2,3):
        try:
            req=urllib.request.Request('https://api.minimaxi.com/v1/images/edits',data=json.dumps(payload).encode('utf-8'),headers={'Authorization':'Bearer '+key,'Content-Type':'application/json'},method='POST')
            with urllib.request.urlopen(req,timeout=600) as r: data=json.load(r)
            item=(data.get('data') or [{}])[0]
            if 'b64_json' in item:
                out.write_bytes(base64.b64decode(item['b64_json'])); print(f'{j["batch"]} {o} {v} OK attempt={attempt} size={item.get("size")} rid={data.get("request_id","")}',flush=True)
                return {'batch':j['batch'],'object':o,'view':v,'ok':True,'attempt':attempt,'request_id':data.get('request_id',''),'size':item.get('size'),'revised_prompt':item.get('revised_prompt',''),'file':str(out)}
            last=str(item)[:300]; print(o,v,'item-error',last,flush=True)
        except Exception as e:
            last=str(e)[:300]; print(o,v,'ERR',last,'attempt',attempt,flush=True)
        time.sleep(3)
    return {'batch':j['batch'],'object':o,'view':v,'ok':False,'error':last}
res=[]
with ThreadPoolExecutor(max_workers=2) as ex:
    fs=[ex.submit(run,j) for j in jobs]
    for f in as_completed(fs): res.append(f.result())
res.sort(key=lambda r:(r.get('batch',''),r.get('object',''),r.get('view','')))
(mb/'batch_log.json').write_text(json.dumps(res,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
print('DONE ok',sum(1 for r in res if r.get('ok')),'/',len(res),flush=True)
