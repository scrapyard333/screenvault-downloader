"use client";

import { useEffect } from "react";

/**
 * Registers the app-shell service worker (public/sw.js) so Abbas Buddy can
 * be installed to a phone home screen and open instantly. Production only —
 * in development a cache would fight Next.js hot reloading.
 */
export function ServiceWorkerRegister() {
  useEffect(() => {
    if (process.env.NODE_ENV !== "production") return;
    if (!("serviceWorker" in navigator)) return;
    navigator.serviceWorker.register("/sw.js").catch(() => {
      // Offline shell is a nice-to-have; the app works without it.
    });
  }, []);
  return null;
}
