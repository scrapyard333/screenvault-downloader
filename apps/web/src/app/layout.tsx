import type { Metadata, Viewport } from "next";
import { ServiceWorkerRegister } from "@/components/service-worker-register";
import "./globals.css";

export const metadata: Metadata = {
  title: "Abbas Buddy",
  description: "Kian's private personal video downloader",
  applicationName: "Abbas Buddy",
  manifest: "/manifest.webmanifest",
  icons: {
    icon: [
      { url: "/icons/icon-192.png", sizes: "192x192", type: "image/png" },
      { url: "/icons/icon-512.png", sizes: "512x512", type: "image/png" },
    ],
    apple: [{ url: "/icons/apple-touch-icon.png", sizes: "180x180", type: "image/png" }],
  },
  appleWebApp: {
    capable: true,
    title: "Abbas Buddy",
    statusBarStyle: "default",
  },
};

export const viewport: Viewport = {
  width: "device-width",
  initialScale: 1,
  // Lets the page use the full phone screen; globals.css pads for the
  // home-indicator safe area at the bottom.
  viewportFit: "cover",
  themeColor: [
    { media: "(prefers-color-scheme: light)", color: "#faf6f0" },
    { media: "(prefers-color-scheme: dark)", color: "#07070b" },
  ],
};

// Apply the saved appearance before first paint so there is no flash of
// the wrong theme. "system" (the default) follows the device setting.
// Also migrates the pre-rebrand theme key (screenvault-theme).
const themeInitScript = `(function(){try{var t=localStorage.getItem("abbas-buddy-theme");if(t===null){t=localStorage.getItem("screenvault-theme");if(t!==null)localStorage.setItem("abbas-buddy-theme",t);}localStorage.removeItem("screenvault-theme");if(t!=="light"&&t!=="dark"&&t!=="system")t="system";document.documentElement.dataset.theme=t;}catch(e){document.documentElement.dataset.theme="system";}})();`;

export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="en" suppressHydrationWarning>
      <head>
        <script dangerouslySetInnerHTML={{ __html: themeInitScript }} />
      </head>
      <body>
        {children}
        <ServiceWorkerRegister />
      </body>
    </html>
  );
}
