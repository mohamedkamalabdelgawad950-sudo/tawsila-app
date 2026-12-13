// توصيلة — service worker للإشعارات
// بيستقبل push من السيرفر ويعرض إشعار، ولما المستخدم يدوس عليه بيفتح التطبيق.

self.addEventListener('install', function () {
  self.skipWaiting();
});

self.addEventListener('activate', function (event) {
  event.waitUntil(self.clients.claim());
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
