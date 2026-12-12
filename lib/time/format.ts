const tag = (locale: string) => (locale === "tr" ? "tr-TR" : "en-GB");

export function formatTime(iso: string, timeZone: string, locale: string): string {
  return new Intl.DateTimeFormat(tag(locale), { timeZone, hour: "2-digit", minute: "2-digit" }).format(new Date(iso));
}

export function formatDay(iso: string, timeZone: string, locale: string): string {
  return new Intl.DateTimeFormat(tag(locale), { timeZone, day: "2-digit", month: "short" }).format(new Date(iso));
}

/** "2026-12-11" -> "11 Dec" (no time zone shifting: it is already a calendar date). */
export function formatBusinessDate(date: string, locale: string): string {
  const [y, m, d] = date.split("-").map(Number);
  return new Intl.DateTimeFormat(tag(locale), { timeZone: "UTC", day: "2-digit", month: "short" }).format(
    new Date(Date.UTC(y, m - 1, d)),
  );
}
