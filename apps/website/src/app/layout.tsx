import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  metadataBase: new URL("https://website-ruddy-chi-60.vercel.app"),
  title: "Abbas Buddy — Your personal video downloader",
  description:
    "Abbas Buddy for Windows and Android. Paste a link, choose quality up to 1080p TV-compatible MP4, and download. Simple, personal, no complexity.",
  icons: { icon: "/icon-192.png", apple: "/icon-192.png" },
  manifest: "/manifest.webmanifest",
  appleWebApp: { capable: true, title: "Abbas Buddy", statusBarStyle: "black-translucent" },
  openGraph: {
    title: "Abbas Buddy",
    description: "Paste a link. Choose quality. Download. For Windows and Android.",
    images: ["/abbas-buddy-logo-frameless.png"],
  },
};

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en-GB">
      <body>{children}</body>
    </html>
  );
}
