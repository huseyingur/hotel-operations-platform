import tr from "@/messages/tr.json";
import en from "@/messages/en.json";

export const locales = ["tr", "en"] as const;
export type Locale = (typeof locales)[number];
export const defaultLocale: Locale = "tr";

export type Messages = typeof tr;

// Typing `en` as Messages makes the compiler reject a missing or extra key in the English file.
const catalogs: Record<Locale, Messages> = { tr, en };

export function isLocale(value: unknown): value is Locale {
  return typeof value === "string" && (locales as readonly string[]).includes(value);
}

/** First valid candidate wins (user choice, then hotel default); falls back to Turkish. */
export function resolveLocale(...candidates: unknown[]): Locale {
  for (const candidate of candidates) {
    if (isLocale(candidate)) return candidate;
  }
  return defaultLocale;
}

export function getMessages(locale: Locale): Messages {
  return catalogs[locale];
}

export function flattenKeys(obj: Record<string, unknown>, prefix = ""): string[] {
  return Object.entries(obj).flatMap(([key, value]) => {
    const path = prefix ? `${prefix}.${key}` : key;
    return value !== null && typeof value === "object"
      ? flattenKeys(value as Record<string, unknown>, path)
      : [path];
  });
}
