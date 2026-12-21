import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "ScreenVault Downloader",
  description: "Kian's private personal video downloader",
};

export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="en">
      <body>{children}</body>
    </html>
  );
}
