// Service worker: التطبيق شبكة-أولاً. مفيش أي نسخة مخزّنة من index.html
// عشان أي تحديث يوصل لكل الناس بمجرد ما يعملوا refresh.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => {
  e.waitUntil(caches.keys().then((ks) => Promise.all(ks.map((k) => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener('fetch', (e) => {
  const u = new URL(e.request.url);
  if (u.origin !== location.origin) return;                       // supabase والملفات الخارجية: شبكة مباشرة
  if (e.request.mode === 'navigate' || e.request.destination === 'document') return; // الهيكل دايماً من الشبكة
  if (/\.(png|jpg|jpeg|svg|ico|webp)$/.test(u.pathname) && !/^\/avatars\//.test(u.pathname)) {
    e.respondWith(caches.open('sallef-assets-v4').then(async (c) => {
      const hit = await c.match(e.request);
      const net = fetch(e.request).then((r) => { c.put(e.request, r.clone()); return r; }).catch(() => hit);
      return hit || net;
    }));
  }
});
// ---- push notifications ----
self.addEventListener('push', (e) => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch (_) { d = { body: e.data ? e.data.text() : '' }; }
  e.waitUntil(self.registration.showNotification(d.title || 'سلّف مهارة', {
    body: d.body || '', icon: './icon-192.png', badge: './icon-192.png', dir: 'rtl', lang: 'ar',
    tag: d.tag || 'sallef', renotify: true, data: { url: d.url || './' }
  }));
});
self.addEventListener('notificationclick', (e) => {
  e.notification.close();
  const target = (e.notification.data && e.notification.data.url) || './';
  const abs = new URL(target, self.location.origin + '/').href;
  e.waitUntil((async () => {
    const list = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    for (const c of list) {
      if (c.url.startsWith(self.location.origin)) { try { await c.focus(); c.postMessage({ go: abs }); return; } catch (_) {} }
    }
    await self.clients.openWindow(abs);
  })());
});
