import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "ScreenVault Downloader",
  description: "Kian's private personal video downloader",
};

// Apply the saved appearance before first paint so there is no flash of
// the wrong theme. "system" (the default) follows the device setting.
const themeInitScript = `(function(){try{var t=localStorage.getItem("screenvault-theme");if(t!=="light"&&t!=="dark"&&t!=="system")t="system";document.documentElement.dataset.theme=t;}catch(e){document.documentElement.dataset.theme="system";}})();`;

export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="en" suppressHydrationWarning>
      <head>
        <script dangerouslySetInnerHTML={{ __html: themeInitScript }} />
      </head>
      <body>{children}</body>
    </html>
  );
}
