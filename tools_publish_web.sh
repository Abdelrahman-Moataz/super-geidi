#!/bin/bash
# Export the web build, add the icon/manifest tags the exported shell does not carry,
# and stage the icon files next to index.html. Safe to re-run.
set -e
cd "$(dirname "$0")"
export ANDROID_HOME=~/sdk/android-sdk JAVA_HOME=~/sdk/jdk
~/sdk/godot/Godot_v4.8-stable_linux.x86_64 --headless --path . --export-release "Web" build/web/index.html
cp icons/web/icon-192.png icons/web/icon-512.png icons/web/apple-touch-icon-180.png icons/web/favicon.ico build/web/
python3 - <<'PY'
p='build/web/index.html'; s=open(p, encoding='utf-8').read()
tags = """
    <link rel="icon" href="favicon.ico" sizes="any">
    <link rel="icon" type="image/png" sizes="192x192" href="icon-192.png">
    <link rel="icon" type="image/png" sizes="512x512" href="icon-512.png">
    <link rel="apple-touch-icon" sizes="180x180" href="apple-touch-icon-180.png">
    <link rel="manifest" href="manifest.webmanifest">
    <meta name="theme-color" content="#4FA8DC">
    <meta name="apple-mobile-web-app-capable" content="yes">
    <meta name="apple-mobile-web-app-title" content="Super Geidi">
    <meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
    <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no, viewport-fit=cover">
"""
if 'apple-touch-icon-180' not in s:
    s = s.replace('</head>', tags + '  </head>', 1)
    open(p,'w',encoding='utf-8').write(s)
overlay = """
  <style>
    #rotate-hint { display: none; }
    @media (orientation: portrait) {
      #rotate-hint {
        display: flex; position: fixed; inset: 0; z-index: 9999;
        align-items: center; justify-content: center; text-align: center;
        background: #12233a; color: #fff; font: 700 22px/1.6 system-ui, -apple-system, "Segoe UI", sans-serif;
        padding: 28px; direction: rtl;
      }
      canvas { visibility: hidden; }
    }
  </style>
  <div id="rotate-hint"><div>لف الموبايل أفقي<br><span style="font-weight:400;font-size:17px;opacity:.8">Rotate your phone to landscape</span></div></div>
"""
if 'rotate-hint' not in s:
    s = s.replace('</body>', overlay + '</body>', 1)
    open(p,'w',encoding='utf-8').write(s)
print('head tags present' if 'apple-touch-icon-180' in s else 'HEAD TAGS FAILED')
print('rotate hint present' if 'rotate-hint' in s else 'ROTATE HINT MISSING')
PY
cat > build/web/manifest.webmanifest <<'JSON'
{
  "name": "سوبر جعيدي",
  "short_name": "جعيدي",
  "description": "لعبة منصات مصرية بطابع صعيدي",
  "start_url": "./",
  "scope": "./",
  "display": "fullscreen",
  "orientation": "landscape",
  "background_color": "#4FA8DC",
  "theme_color": "#4FA8DC",
  "lang": "ar",
  "dir": "rtl",
  "icons": [
    { "src": "icon-192.png", "sizes": "192x192", "type": "image/png", "purpose": "any" },
    { "src": "icon-512.png", "sizes": "512x512", "type": "image/png", "purpose": "any" }
  ]
}
JSON
python3 - <<'PY2'
import hashlib, os, re
os.chdir('build/web')
h = hashlib.sha256(open('index.pck','rb').read()).hexdigest()[:10]
for ext in ('pck','wasm'):
    src = f'index.{ext}'
    dst = f'index-{h}.{ext}'
    if os.path.exists(src):
        os.replace(src, dst)
s = open('index.html', encoding='utf-8').read()
s = re.sub(r'"executable":"index"', f'"executable":"index-{h}"', s)
s = re.sub(r'"fileSizes":\{[^}]*\}', '"fileSizes":{"index-%s.pck":%d,"index-%s.wasm":%d}' % (
    h, os.path.getsize(f'index-{h}.pck'), h, os.path.getsize(f'index-{h}.wasm')), s)
open('index.html','w',encoding='utf-8').write(s)
print('versioned pack:', h)
PY2
echo "web build staged in build/web"
