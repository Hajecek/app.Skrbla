#!/bin/sh
# Sestaví Skrbla/Assistant/Mascot.html z webové verze bot-avatars (MIT).
# Použití: Tools/mascot/build.sh   (potřebuje git, node a npm)
set -e
REV=9194b0e215390773abbc753da506b35a081ad501
HERE=$(cd "$(dirname "$0")" && pwd)
OUT="$HERE/../../Skrbla/Assistant/Mascot.html"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

git init -q "$TMP/lib"
git -C "$TMP/lib" fetch -q --depth 1 https://github.com/Jakubantalik/Libraries.dev "$REV"
git -C "$TMP/lib" checkout -q FETCH_HEAD
cp "$HERE/entry.jsx" "$TMP/"
cd "$TMP"
npm init -y >/dev/null
npm install --silent --ignore-scripts --no-audit --no-fund react@18.3.1 react-dom@18.3.1 esbuild@0.25.0
NODE_PATH="$TMP/node_modules" npx esbuild entry.jsx --bundle --minify --format=iife --jsx=automatic \
  --target=safari18 --charset=utf8 --define:process.env.NODE_ENV='"production"' \
  --alias:bot-avatars-src="$TMP/lib/packages/bot-avatars/src/index.ts" --legal-comments=inline --outfile=out.js

node - "$OUT" <<'N'
const fs = require('fs');
const js = fs.readFileSync('out.js', 'utf8').replace(/<\/script/gi, '<\\/script');
const license = fs.readFileSync('lib/packages/bot-avatars/LICENSE', 'utf8').trim();
const react = fs.readFileSync('node_modules/react/LICENSE', 'utf8').trim();
fs.writeFileSync(process.argv[2], `<!DOCTYPE html>
<!-- Vygenerováno skriptem Tools/mascot/build.sh, neupravovat ručně.

bot-avatars: ${license}

React: ${react}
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
N
