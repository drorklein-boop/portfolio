// SKYZO service worker (v106). האתר תמיד נטען מהרשת כשיש אינטרנט, ומהעותק השמור רק כשאין.
// מפות, תחזית, חיפוש, חשבונות וסטטיסטיקה לא נשמרים כאן אף פעם, כדי שלא יוצג מידע ישן.
const CACHE = 'skyzo-v1';
const LIBS = /^https:\/\/(unpkg\.com\/(maplibre-gl@|@mapbox\/mapbox-gl-rtl-text@)|cdn\.jsdelivr\.net\/npm\/@supabase\/supabase-js@)/;
const FONTS = /^https:\/\/fonts\.(googleapis|gstatic)\.com\//;

self.addEventListener('install', e => {
  e.waitUntil(caches.open(CACHE).then(c => c.addAll(['/', '/manifest.webmanifest', '/favicon-192.png'])).then(() => self.skipWaiting()));
});
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k.startsWith('skyzo-') && k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener('fetch', e => {
  const r = e.request, u = new URL(r.url);
  if (r.method !== 'GET') return;
  if (r.mode === 'navigate' && u.origin === location.origin) {
    // רק דף הבית נשמר, בלי הנקודה או קוד הכניסה שבכתובת
    const home = u.pathname === '/' || u.pathname === '/index.html';
    e.respondWith(fetch(r).then(res => {
      if (home && res.ok && !res.redirected) { const copy = res.clone(); e.waitUntil(caches.open(CACHE).then(c => c.put('/', copy)).catch(() => {})); }
      return res;
    }).catch(() => caches.match('/').then(m => m || Response.error())));
    return;
  }
  if (LIBS.test(r.url) || FONTS.test(r.url)) {
    e.respondWith(caches.match(r.url).then(m => m || fetch(r).then(res => {
      if (res.ok || res.type === 'opaque') { const copy = res.clone(); e.waitUntil(caches.open(CACHE).then(c => c.put(r.url, copy)).catch(() => {})); }
      return res;
    })));
  }
});
