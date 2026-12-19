// Zkušební stránka: npm run dev, pak http://localhost:4321
import { build } from 'esbuild';
import { createServer } from 'node:http';
import { readFile, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { buildApp } from './build.mjs';

const PORT = 4321;
const path = (p) => fileURLToPath(new URL(p, import.meta.url));
const HOSTS = [`localhost:${PORT}`, `127.0.0.1:${PORT}`];

async function body(req) {
  let text = '';
  for await (const chunk of req) {
    text += chunk;
    if (text.length > 100_000) throw new Error('Nastavení je moc velké');
  }
  return JSON.parse(text);
}

createServer(async (req, res) => {
  const send = (status, type, data) => {
    res.writeHead(status, { 'content-type': `${type}; charset=utf-8`, 'cache-control': 'no-store' });
    res.end(data);
  };
  try {
    // Jen pro tuhle stránku: cizí web nesmí přepsat nastavení.
    if (!HOSTS.includes(req.headers.host)) return send(403, 'text/plain', 'Jen localhost');
    if (req.method === 'GET' && req.url === '/') {
      return send(200, 'text/html', await readFile(path('../playground.html')));
    }
    if (req.method === 'GET' && req.url === '/playground.js') {
      const result = await build({
        entryPoints: [path('../playground.jsx')],
        bundle: true, write: false, format: 'iife', jsx: 'automatic', sourcemap: 'inline',
        define: { 'process.env.NODE_ENV': '"development"' },
      });
      return send(200, 'text/javascript', result.outputFiles[0].text);
    }
    if (req.method === 'POST' && req.url === '/save') {
      if (req.headers['content-type'] !== 'application/json') return send(415, 'text/plain', 'Čekám JSON');
      const look = await body(req);
      if (!look || typeof look !== 'object' || Array.isArray(look)) return send(400, 'text/plain', 'Čekám objekt');
      await writeFile(path('../bot.json'), JSON.stringify(look, null, 2) + '\n');
      await buildApp();
      return send(200, 'text/plain', 'ok');
    }
    send(404, 'text/plain', 'Nic tu není');
  } catch (error) {
    console.error(error);
    send(500, 'text/plain', String(error.message ?? error));
  }
}).listen(PORT, '127.0.0.1', () => console.log(`Bot běží na http://localhost:${PORT}`));
