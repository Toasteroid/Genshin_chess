import fs from 'node:fs';
import path from 'node:path';
import { createImageJob, readImageJob, writeImageJob, generateImageItem } from 'file:///C:/Users/DELL/.dsh/profiles/desktop/node_modules/dsh-game-material-master/lib/imagegen.js';
const ROOT = 'D:/Genshin_chess';
const base = path.join(ROOT, 'doc/P2植被波_样张/batch');
const JOB_ROOT = 'C:/Users/DELL/.dsh/game-material-master/image-jobs';
const items = JSON.parse(fs.readFileSync(path.join(base, 'batch.json'), 'utf8'));
const style = path.join(ROOT, 'game/assets_map_master/style/style_master.png');
const jobs = [];
for (const it of items) {
  const created = await createImageJob('P2植被波_' + it.id + '_v1');
  const jobId = typeof created === 'string' ? created : (created.id || created.jobId);
  const job = await readImageJob(jobId);
  const refsDir = path.join(JOB_ROOT, jobId, 'refs');
  fs.mkdirSync(refsDir, { recursive: true });
  fs.copyFileSync(style, path.join(refsDir, 'style_master.png'));
  fs.copyFileSync(it.ref_old, path.join(refsDir, it.id + '_old512.png'));
  job.refs = [{ file: 'refs/style_master.png', name: 'style_master' }, { file: 'refs/' + it.id + '_old512.png', name: it.id + '_old512' }];
  job.prompt = fs.readFileSync(it.prompt_file, 'utf8').replace(/\r\n/g, '\n');
  job.settings = { ...job.settings, model: 'doubao-seedream-5-5-261028', sizeMode: 'custom', size: '2048x2048', count: 1, watermark: false };
  job.keying = { ...job.keying, enabled: false };
  job.reviewMode = 'auto';
  await writeImageJob(job);
  jobs.push({ id: it.id, jobId, kind: it.kind, batch: it.batch, runtime_size: it.runtime_size, old_path: it.old_path });
  console.log('created', it.id, jobId);
}
fs.writeFileSync(path.join(base, 'jobs.json'), JSON.stringify(jobs, null, 2) + '\n', 'utf8');
fs.mkdirSync(path.join(base, 'raw'), { recursive: true });
const todo = jobs.slice();
const results = [];
async function worker() {
  while (todo.length) {
    const j = todo.shift();
    try {
      await generateImageItem(j.jobId, 0);
      const job = await readImageJob(j.jobId);
      const item = job.items[0];
      const ok = item && item.status === 'ready';
      const src = path.join(JOB_ROOT, j.jobId, item.file);
      const dst = path.join(base, 'raw', j.id + '_raw.png');
      if (ok) fs.copyFileSync(src, dst);
      results.push({ ...j, ok, status: item ? item.status : 'missing', error: item ? item.error : 'no item', raw: ok ? dst : null });
      console.log('DONE', j.id, j.jobId, item ? item.status : 'missing', item ? (item.error || '') : '');
    } catch (e) {
      results.push({ ...j, ok: false, status: 'error', error: String(e && e.message ? e.message : e) });
      console.log('ERR', j.id, j.jobId, String(e && e.message ? e.message : e));
    }
  }
}
await Promise.all([worker(), worker(), worker(), worker(), worker()]);
results.sort((a, b) => a.id.localeCompare(b.id));
fs.writeFileSync(path.join(base, 'results.json'), JSON.stringify(results, null, 2) + '\n', 'utf8');
console.log('FINISHED', results.filter(r => r.ok).length, '/', results.length, 'failed', results.filter(r => !r.ok).map(r => r.id).join(','));
