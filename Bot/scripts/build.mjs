// Sestaví bota do jednoho offline souboru pro aplikaci: Skrbla/Assistant/Mascot.html
import { build } from 'esbuild';
import { readFile, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

const path = (p) => fileURLToPath(new URL(p, import.meta.url));

export async function buildApp() {
  const result = await build({
    entryPoints: [path('../app.jsx')],
    bundle: true, minify: true, write: false, format: 'iife', jsx: 'automatic',
    target: 'safari18', charset: 'utf8', legalComments: 'inline',
    define: { 'process.env.NODE_ENV': '"production"' },
  });
  const js = result.outputFiles[0].text.replace(/<\/script/gi, '<\\/script');
  const license = async (p) => (await readFile(path(p), 'utf8')).trim();
  await writeFile(path('../../Skrbla/Assistant/Mascot.html'), `<!DOCTYPE html>
<!-- Vygenerováno ze složky Bot (npm run build), neupravovat ručně.

Základ bota, bot-avatars: ${await license('../engine/LICENSE')}

React: ${await license('../node_modules/react/LICENSE')}
-->
<html>
<head>
<meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'">
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
<style>
html, body { margin: 0; height: 100%; overflow: hidden; background: transparent; -webkit-user-select: none; -webkit-touch-callout: none; -webkit-tap-highlight-color: transparent; }
#root { height: 100%; display: flex; align-items: center; justify-content: center; }
</style>
</head>
<body><div id="root"></div><script>${js}</script></body>
</html>
`);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  await buildApp();
  console.log('Hotovo: Skrbla/Assistant/Mascot.html');
}
