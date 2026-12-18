# Publishing the web build

`flutter build web --release` writes `<base href="/">`. This game is served from a
subpath, so every asset would be fetched from the site root and the page would
sit blank with no error. Before copying `build/web` into `flutter2/`:

    cd build/web
    sed -i 's|<base href="/">|<base href="/super-geidi/flutter2/">|' index.html
    b=$(sha1sum flutter_bootstrap.js | cut -c1-8)
    sed -i "s|<script src=\"flutter_bootstrap.js\"|<script src=\"flutter_bootstrap.js?v=$b\"|" index.html

The query on the bootstrap is what stops a cached bootstrap pointing at a file
that no longer exists. Then replace only `flutter2/` inside a fresh clone of
gh-pages and push. Never touch `/flutter/`, which is the old Godot build.
