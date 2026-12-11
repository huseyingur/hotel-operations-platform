const USERNAME_RE = /^[a-z0-9][a-z0-9._-]{1,38}$/;

/** Usernames are case-insensitive: "HGUR" and "hgur" are the same account. */
export function normalizeUsername(input: string): string | null {
  const value = input.trim().toLowerCase();
  return USERNAME_RE.test(value) ? value : null;
}

/** Internal sign-in address. Never shown to users and never used for real email. */
export function loginEmail(hotelSlug: string, username: string): string {
  return `${username}@${hotelSlug}.onburo.local`;
}

export function throttleUserKey(hotelSlug: string, username: string): string {
  return `${hotelSlug}:${username}`;
}
