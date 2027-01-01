// tools/serve.mjs — local static preview server for site/dist
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const DIST = path.resolve(here, '../dist');
const PORT = Number(process.env.PORT || 8787);
const HOST = '127.0.0.1';
const TYPES = { '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.json': 'application/json; charset=utf-8', '.svg': 'image/svg+xml', '.webp': 'image/webp', '.png': 'image/png', '.jpg': 'image/jpeg', '.woff2': 'font/woff2', '.woff': 'font/woff', '.ttf': 'font/ttf', '.otf': 'font/otf', '.txt': 'text/plain; charset=utf-8', '.xml': 'application/xml; charset=utf-8' };

http.createServer((req, res) => {
  try {
    const u = new URL(req.url, 'http://' + HOST + ':' + PORT);
    let rel = decodeURIComponent(u.pathname);
    const PREFIX = '/Genshin_chess';
    if (rel === '/' || rel === PREFIX) { res.writeHead(302, { Location: PREFIX + '/' }); res.end(); return; }
    if (rel.startsWith(PREFIX + '/')) rel = rel.slice(PREFIX.length);
    else if (rel !== PREFIX) { res.writeHead(302, { Location: PREFIX + rel }); res.end(); return; }
    if (rel.endsWith('/')) rel += 'index.html';
    let file = path.normalize(path.join(DIST, rel));
    if (!file.startsWith(DIST)) { res.writeHead(403); res.end('forbidden'); return; }
    if (!fs.existsSync(file) || fs.statSync(file).isDirectory()) {
      const alt = file.endsWith('index.html') ? file : path.join(file, 'index.html');
      if (fs.existsSync(alt) && fs.statSync(alt).isFile()) file = alt;
      else { res.writeHead(404, { 'Content-Type': 'text/html; charset=utf-8' }); res.end(fs.readFileSync(path.join(DIST, '404.html'))); return; }
    }
    const type = TYPES[path.extname(file).toLowerCase()] || 'application/octet-stream';
    res.writeHead(200, { 'Content-Type': type, 'Cache-Control': 'no-store' });
    fs.createReadStream(file).pipe(res);
  } catch (e) {
    res.writeHead(500); res.end('server error');
  }
}).listen(PORT, HOST, () => console.log('preview http://' + HOST + ':' + PORT + '/'));
