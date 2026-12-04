// This service worker intentionally unregisters itself to clean up stale registrations.
self.addEventListener('install', function() {
  self.skipWaiting();
});
self.addEventListener('activate', function() {
  self.registration.unregister().then(function() {
    return self.clients.matchAll();
  }).then(function(clients) {
    clients.forEach(function(client) {
      if (client.url && 'navigate' in client) {
        client.navigate(client.url);
      }
    });
  });
});
