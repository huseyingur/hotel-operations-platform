import { cookies } from "next/headers";
import { resolveLocale, type Locale } from "@/lib/i18n";
import type { Session } from "@/lib/auth/session";

/** User choice first, then the locale cookie, then Turkish. */
export async function getRequestLocale(session?: Session | null): Promise<Locale> {
  const store = await cookies();
  return resolveLocale(session?.locale, store.get("locale")?.value);
}
