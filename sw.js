// Newest version first; the saved copy is only used when there is no connection.
const CACHE = "pixel-hospital-1", FILES = ["./", "manifest.webmanifest", "icon-192.png", "icon-512.png"];
self.addEventListener("install", (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(FILES)).then(() => self.skipWaiting()));
});
self.addEventListener("activate", (e) => {
  e.waitUntil(
    caches.keys().then((all) => Promise.all(all.filter((k) => k.startsWith("pixel-hospital-") && k !== CACHE).map((k) => caches.delete(k)))).then(() => self.clients.claim())
  );
});
self.addEventListener("fetch", (e) => {
  const url = new URL(e.request.url), page = e.request.mode === "navigate";
  if (e.request.method !== "GET" || url.origin !== location.origin) return;
  const key = page ? "./" : e.request;
  e.respondWith(
    fetch(e.request).then((res) => {
      if (res.ok) {
        const copy = res.clone();
        e.waitUntil(caches.open(CACHE).then((c) => c.put(key, copy)));
      }
      return res;
    }).catch(() => caches.open(CACHE).then((c) => c.match(key)).then((hit) => hit || Response.error()))
  );
});
