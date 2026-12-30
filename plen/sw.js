// Plen service worker: makes Plen installable and opens it fast.
// Plen's own files: always try the network first (so updates show right away), fall back to the saved copy when offline.
// Posts, accounts and photos (Google) are never touched here.
const V = 'plen-v1';
const SHELL = ['./', './config.js', './manifest.json', './icon-192.png', './icon-512.png', './apple-touch-icon.png'];
self.addEventListener('install', e => { e.waitUntil(caches.open(V).then(c => c.addAll(SHELL))); self.skipWaiting(); });
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== V).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET' || u.origin !== location.origin) return;
  const key = u.pathname.endsWith('/index.html') ? u.pathname.replace(/index\.html$/, '') : u.pathname;
  e.respondWith(
    fetch(u.href, { cache: 'no-cache' })
      .then(r => { if (r.ok) { const copy = r.clone(); caches.open(V).then(c => c.put(key, copy)); } return r; })
      .catch(() => caches.match(key).then(r => r || caches.match('./')))
  );
});
