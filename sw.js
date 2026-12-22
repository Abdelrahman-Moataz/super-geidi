// سوبر جعيدي — service worker
// The app shell is cached so the second open is instant and the game works
// offline. Everything else on this origin is cached the first time it is
// fetched (the game code, the CanvasKit runtime, the fonts, the sounds when
// they are first played).
//
// Updates: the cache name carries the build version, and the deploy script
// rewrites 1.0.41-b7ffaed8 on every upload, so the browser sees a changed worker,
// installs it, and drops the previous cache. Navigations are network-first,
// so a new deploy is picked up on the next load rather than being stuck on the
// cached shell.
const VERSION = '1.0.41-b7ffaed8';
const CACHE = 'supergeidi-' + VERSION;
const SHELL = ['./', 'index.html', 'manifest.json', 'flutter_bootstrap.js'];

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    // one at a time: addAll fails the whole install if any single file 404s
    for (const url of SHELL) {
      try {
        await cache.add(new Request(url, { cache: 'reload' }));
      } catch (e) {
        // a missing shell file must not stop the worker from installing
      }
    }
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    const names = await caches.keys();
    await Promise.all(
        names.filter((n) => n.startsWith('supergeidi-') && n !== CACHE)
            .map((n) => caches.delete(n)));
    await self.clients.claim();
  })());
});

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;

  // the page itself: always try the network first, so a deploy lands
  if (req.mode === 'navigate' || url.pathname.endsWith('/') ||
      url.pathname.endsWith('index.html')) {
    event.respondWith((async () => {
      try {
        const fresh = await fetch(req, { cache: 'no-store' });
        const cache = await caches.open(CACHE);
        cache.put(req, fresh.clone());
        return fresh;
      } catch (e) {
        const cache = await caches.open(CACHE);
        const hit = await cache.match(req) ||
            await cache.match('index.html') || await cache.match('./');
        return hit || Response.error();
      }
    })());
    return;
  }

  // everything else: cache first, then network, and keep what we fetched
  event.respondWith((async () => {
    const cache = await caches.open(CACHE);
    const hit = await cache.match(req);
    if (hit) {
      // refresh in the background so a changed file is picked up next time
      fetch(req).then((res) => {
        if (res && res.ok) cache.put(req, res);
      }).catch(() => {});
      return hit;
    }
    const res = await fetch(req);
    if (res && res.ok) cache.put(req, res.clone());
    return res;
  })());
});
