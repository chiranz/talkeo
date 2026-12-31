import type { Metadata, Viewport } from "next";
import { Funnel_Display, Funnel_Sans } from "next/font/google";
import "./globals.css";

const display = Funnel_Display({ subsets: ["latin"], variable: "--font-display" });
const sans = Funnel_Sans({ subsets: ["latin"], variable: "--font-sans" });

const title = "Talkeo: free, offline voice typing";
const description =
  "Hold a key, talk, let go, and your words appear where the cursor is. Open source, for Mac, Windows and Linux. Your voice never leaves your computer.";

export const metadata: Metadata = {
  metadataBase: new URL("https://talkeo.chiranjibi.me"),
  title,
  description,
  alternates: { canonical: "/" },
  openGraph: { title, description, url: "/", siteName: "Talkeo", type: "website" },
  twitter: { card: "summary_large_image", title, description, creator: "@ChiranjibiPoudy" },
};

export const viewport: Viewport = { colorScheme: "dark", themeColor: "#0A0A12" };

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en" className={`${display.variable} ${sans.variable}`}>
      <body>{children}</body>
    </html>
  );
}
