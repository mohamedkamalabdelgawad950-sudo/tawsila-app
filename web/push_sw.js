// توصيلة — service worker واحد للموقع كله.
//
// شغلتين بس:
// ١) التنقل بين الصفحات (index.html) بيتجاب من الشبكة الأول دايمًا، والكاش
//    بيلزم بس لو النت قطع. كده العميل بياخد آخر نسخة من الصفحة على طول،
//    والصفحة دي بتشاور على main.dart.js?v=<بصمة الكوميت>، فمستحيل تتقابل
//    مع ملف كود قديم.
// ٢) إشعارات الويب: بيستقبل push من السيرفر ويعرض إشعار، ولما المستخدم
//    يدوس عليه بيفتح التطبيق.
//
// أي طلب تاني (ملفات الكود، الصور، السوبابيز) مابنلمسوش خالص.

var HTML_CACHE = 'tawsila-html-v1';

self.addEventListener('install', function () {
  self.skipWaiting();
});

self.addEventListener('activate', function (event) {
  event.waitUntil(
    (async function () {
      try {
        var keys = await caches.keys();
        var stale = keys.filter(function (k) {
          return k.indexOf('tawsila-html-') === 0 && k !== HTML_CACHE;
        });
        await Promise.all(
          stale.map(function (k) {
            return caches.delete(k);
          }),
        );
      } catch (e) {}
      await self.clients.claim();
    })(),
  );
});

self.addEventListener('fetch', function (event) {
  var req = event.request;
  if (req.method !== 'GET') return;
  // بس التنقل بين الصفحات. أي حاجة تانية بتكمل على المتصفح زي ما هي.
  if (req.mode !== 'navigate') return;
  var key = self.registration.scope;
  event.respondWith(
    (async function () {
      try {
        var fresh = await fetch(req, { cache: 'no-store' });
        if (fresh && fresh.ok) {
          try {
            var cache = await caches.open(HTML_CACHE);
            await cache.put(key, fresh.clone());
          } catch (e) {}
        }
        return fresh;
      } catch (e) {
        try {
          var cached = await caches.match(key);
          if (cached) return cached;
        } catch (e2) {}
        throw e;
      }
    })(),
  );
});

self.addEventListener('push', function (event) {
  var data = {};
  try {
    data = event.data ? event.data.json() : {};
  } catch (e) {
    data = { title: 'توصيلة', body: event.data ? event.data.text() : '' };
  }
  var title = data.title || 'توصيلة';
  var options = {
    body: data.body || '',
    icon: 'icons/Icon-192.png',
    badge: 'icons/Icon-192.png',
    dir: 'rtl',
    lang: 'ar',
    tag: data.tag || undefined,
    renotify: !!data.tag,
    data: { url: data.url || './', order_id: data.order_id || null },
  };
  // بنسجل آخر إشعار في الكاش (بنستخدمه للتأكد إن الإشعار وصل فعلًا).
  var logged = (async function () {
    try {
      var c = await caches.open('tawsila-push-log');
      await c.put(
        '/last-push',
        new Response(JSON.stringify({ at: new Date().toISOString(), data: data }), {
          headers: { 'content-type': 'application/json' },
        }),
      );
    } catch (e) {}
  })();
  event.waitUntil(
    Promise.all([logged, self.registration.showNotification(title, options)]).catch(function () {
      return self.registration.showNotification(title, options);
    }),
  );
});

self.addEventListener('notificationclick', function (event) {
  event.notification.close();
  var target = (event.notification.data && event.notification.data.url) || './';
  event.waitUntil(
    self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function (list) {
      for (var i = 0; i < list.length; i++) {
        var c = list[i];
        if (c.url.indexOf(self.registration.scope) === 0) {
          return c.focus();
        }
      }
      if (self.clients.openWindow) {
        return self.clients.openWindow(target);
      }
    }),
  );
});
