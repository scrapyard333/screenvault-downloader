/* Abbas Buddy service worker — app shell only.
 *
 * Caches ONLY same-origin GET requests for the page shell and static
 * assets, so the installed app opens instantly. It must NEVER cache:
 *   - helper API calls (different port: 8765, and any /downloads,
 *     /analyse, /pair, /devices, /mobile, /health, /settings paths)
 *   - non-GET requests
 *   - cross-origin requests (thumbnails etc.)
 * Downloads and pairing always go straight to the network.
 */
const CACHE = "abbas-buddy-shell-v1";
const SHELL = ["/", "/manifest.webmanifest", "/icons/icon-192.png", "/icons/icon-512.png"];
const API_PATHS = ["/downloads", "/analyse", "/pair", "/devices", "/mobile", "/health", "/settings", "/updates"];

self.addEventListener("install", (event) => {
  event.waitUntil(
    caches
      .open(CACHE)
      .then((cache) => cache.addAll(SHELL))
      .then(() => self.skipWaiting())
      .catch(() => self.skipWaiting()),
  );
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) => Promise.all(keys.filter((key) => key !== CACHE).map((key) => caches.delete(key))))
      .then(() => self.clients.claim()),
  );
});

self.addEventListener("fetch", (event) => {
  const { request } = event;
  if (request.method !== "GET") return;

  const url = new URL(request.url);
  if (url.origin !== self.location.origin) return; // helper API + thumbnails
  if (url.port === "8765") return; // helper, even if same host
  if (API_PATHS.some((path) => url.pathname === path || url.pathname.startsWith(`${path}/`))) return;

  // Navigations: network first (fresh page), cached shell when offline.
  if (request.mode === "navigate") {
    event.respondWith(
      fetch(request)
        .then((response) => {
          const copy = response.clone();
          caches.open(CACHE).then((cache) => cache.put("/", copy));
          return response;
        })
        .catch(() => caches.match("/")),
    );
    return;
  }

  // Static assets (hashed Next.js chunks, icons, manifest): cache first.
  const isStatic =
    url.pathname.startsWith("/_next/static/") ||
    url.pathname.startsWith("/icons/") ||
    url.pathname === "/manifest.webmanifest";
  if (!isStatic) return;

  event.respondWith(
    caches.match(request).then(
      (cached) =>
        cached ??
        fetch(request).then((response) => {
          if (response.ok) {
            const copy = response.clone();
            caches.open(CACHE).then((cache) => cache.put(request, copy));
          }
          return response;
        }),
    ),
  );
});
