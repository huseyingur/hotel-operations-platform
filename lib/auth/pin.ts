import { randomInt } from "node:crypto";

/** Random 8-digit temporary PIN (cryptographically secure). The person must change it at first sign-in. */
export function generateTempPin(): string {
  return String(randomInt(0, 100_000_000)).padStart(8, "0");
}
