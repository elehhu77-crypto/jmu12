/* جملتي kr — Service Worker
   - يحفظ الصفحة والأيقونات ليفتح التطبيق بدون إنترنت.
   - لا يلمس أبداً طلبات Supabase (rest / auth / functions): تبقى مباشرة على الشبكة.
   - عند تحديث index.html يصل التحديث تلقائياً عند توفر الإنترنت (النسخة المحفوظة فوراً، والجديدة عند الفتح التالي).
   لإجبار تحديث الكاش بعد تعديل هذا الملف غيّر رقم VERSION. */
const VERSION = 'v607';
const SHELL = 'jk-shell-' + VERSION;
const RUNTIME = 'jk-rt-' + VERSION;
const SHELL_URLS = ['./index.html', './manifest.json', './icon-192.png', './icon-512.png',
  './pay-sadad.png', './pay-mobicash.png', './pay-masrafi.png', './pay-sahara.png', './pay-evo.png', './pay-hawali.png',
  './vendor/jsQR.js', './vendor/zxing.min.js', './vendor/maplibre-gl.js', './vendor/maplibre-gl.css'];
const RT_HOSTS = ['cdnjs.cloudflare.com', 'cdn.jsdelivr.net', 'unpkg.com', 'fonts.googleapis.com', 'fonts.gstatic.com'];
// ملفات خارجية تُحفظ مسبقاً عند أول فتح بالإنترنت: قارئ الباركود/QR والخط
const EXTRA_SCRIPTS = [
  'https://cdnjs.cloudflare.com/ajax/libs/jsQR/1.4.0/jsQR.min.js',
  'https://cdn.jsdelivr.net/npm/@zxing/library@0.21.3/umd/index.min.js'
];
const FONT_CSS = 'https://fonts.googleapis.com/css2?family=Cairo:wght@400;500;600;700;800&display=swap';
const RT_MAX = 150;

async function precacheExtras() {
  try {
    const rt = await caches.open(RUNTIME);
    await Promise.all(EXTRA_SCRIPTS.map(async (u) => {
      try { if (!(await rt.match(u))) { const r = await fetch(u, { mode: 'cors' }); if (r.ok) await rt.put(u, r); } } catch (_) {}
    }));
    let css = await rt.match(FONT_CSS);
    if (!css) { try { const r = await fetch(FONT_CSS, { mode: 'cors' }); if (r.ok) { await rt.put(FONT_CSS, r.clone()); css = r; } } catch (_) {} }
    if (css) {
      const txt = await css.clone().text();
      const urls = [...new Set((txt.match(/https:\/\/fonts\.gstatic\.com[^)'"\s]+/g) || []))];
      await Promise.all(urls.map(async (u) => {
        try { if (!(await rt.match(u))) { const r = await fetch(u, { mode: 'cors' }); if (r.ok) await rt.put(u, r); } } catch (_) {}
      }));
    }
  } catch (_) {}
}

self.addEventListener('install', (e) => {
  e.waitUntil((async () => {
    const c = await caches.open(SHELL);
    await Promise.all(SHELL_URLS.map((u) => c.add(new Request(u, { cache: 'reload' })).catch(() => {})));
    await self.skipWaiting();
  })());
  e.waitUntil(precacheExtras());
});

self.addEventListener('activate', (e) => {
  e.waitUntil((async () => {
    const keep = [SHELL, RUNTIME, 'jk-nav'];
    for (const k of await caches.keys()) if (!keep.includes(k)) await caches.delete(k);
    await self.clients.claim();
  })());
});

function isAppNav(url) {
  const p = url.pathname;
  return p.endsWith('/') || p.endsWith('/index.html') || !/\.[a-z0-9]+$/i.test(p);
}

function isRuntimeCacheable(url) {
  if (RT_HOSTS.includes(url.hostname)) return true;
  // صور المتاجر والمنتجات فقط، وليس واجهات البيانات
  return url.hostname.endsWith('.supabase.co') && url.pathname.startsWith('/storage/');
}

async function trim(cache, max) {
  const keys = await cache.keys();
  for (let i = 0; i < keys.length - max; i++) await cache.delete(keys[i]);
}

async function staleWhileRevalidate(req, name, max) {
  const cache = await caches.open(name);
  const hit = await cache.match(req);
  const net = fetch(req).then((res) => {
    if (res && (res.ok || res.type === 'opaque')) {
      cache.put(req, res.clone()).then(() => max && trim(cache, max)).catch(() => {});
    }
    return res;
  }).catch(() => null);
  return hit || (await net) || Response.error();
}

async function navigate(e) {
  const cache = await caches.open(SHELL);
  const cached = await cache.match('./index.html');
  // no-cache: يتأكد من وجود نسخة أحدث بدل انتظار انتهاء كاش الاستضافة
  const net = fetch('./index.html', { cache: 'no-cache' }).then((res) => {
    if (res && res.ok) cache.put('./index.html', res.clone()).catch(() => {});
    return res;
  });
  e.waitUntil(net.catch(() => {}));
  if (!cached) {
    return net.catch(() => new Response(
      '<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">' +
      '<body dir="rtl" style="font-family:sans-serif;text-align:center;padding:48px 20px">' +
      '<h2>لا يوجد اتصال بالإنترنت</h2><p>افتح التطبيق مرة واحدة وأنت متصل ليعمل بعدها بدون إنترنت.</p></body>',
      { status: 503, headers: { 'Content-Type': 'text/html; charset=utf-8' } }));
  }
  // اعرض النسخة المحفوظة فوراً، والتحديث ينزل في الخلفية ويظهر عند الفتح التالي
  return cached;
}

self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin === self.location.origin) {
    if (req.mode === 'navigate') {
      if (isAppNav(url)) e.respondWith(navigate(e));
      return;
    }
    if (SHELL_URLS.some((u) => new URL(u, self.location.href).pathname === url.pathname)) {
      e.respondWith(staleWhileRevalidate(req, SHELL));
    }
    return;
  }
  if (isRuntimeCacheable(url)) e.respondWith(staleWhileRevalidate(req, RUNTIME, RT_MAX));
  // كل ما عدا ذلك (rest/v1 و auth/v1 و functions/v1 وخرائط وعناوين) يمر مباشرة بدون تدخل
});

// إشعارات النسخة المثبتة: تنبيه ورقم على أيقونة التطبيق
self.addEventListener('push', (e) => {
  let d = {};
  try { d = e.data.json(); } catch (_) {}
  e.waitUntil((async () => {
    const n = Number(d.n) || 0;
    try { if (n > 0 && self.navigator.setAppBadge) await self.navigator.setAppBadge(n); } catch (_) {}
    await self.registration.showNotification(d.t || 'جملتي kr', { body: d.b || '', icon: './icon-192.png', badge: './icon-192.png', dir: 'rtl', lang: 'ar', tag: d.e || 'jk', renotify: true, data: { v: d.v || '', i: d.i || '' } });
    for (const c of await self.clients.matchAll({ type: 'window', includeUncontrolled: true })) c.postMessage({ jk: 'push', v: d.v || '' });
  })());
});
// الضغط يفتح الصفحة التي فيها التحديث: الوجهة تُكتب في الكاش وتقرؤها الصفحة (jk-push-go)
self.addEventListener('notificationclick', (e) => {
  e.notification.close();
  const d = e.notification.data || {};
  e.waitUntil((async () => {
    if (d.v) {
      try { await (await caches.open('jk-nav')).put('./__open', new Response(JSON.stringify({ v: d.v, i: d.i, at: Date.now() }))); } catch (_) {}
    }
    const all = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    const c = all.find((x) => x.visibilityState === 'visible') || all[0];
    if (c) {
      try { await c.focus(); c.postMessage({ jk: 'open' }); return; } catch (_) {}
    }
    return self.clients.openWindow('./');
  })());
});
