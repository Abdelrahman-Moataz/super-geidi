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
print('head tags present' if 'apple-touch-icon-180' in s else 'HEAD TAGS FAILED')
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
echo "web build staged in build/web"
