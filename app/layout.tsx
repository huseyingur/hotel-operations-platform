import type { Metadata } from "next";
import { cookies } from "next/headers";
import "./globals.css";
import { getMessages, resolveLocale } from "@/lib/i18n";

export async function generateMetadata(): Promise<Metadata> {
  const store = await cookies();
  const messages = getMessages(resolveLocale(store.get("locale")?.value));
  return { title: messages.app.name, description: messages.app.tagline };
}

export default async function RootLayout({ children }: { children: React.ReactNode }) {
  const store = await cookies();
  const locale = resolveLocale(store.get("locale")?.value);
  return (
    <html lang={locale}>
      <body>{children}</body>
    </html>
  );
}
