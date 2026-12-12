import { cache } from "react";
import { getSession, type HotelContext } from "@/lib/auth/session";

export type { HotelContext };

const FALLBACK: HotelContext = {
  timezone: "Europe/Nicosia",
  dayStart: "08:00:00",
  departments: [],
  shifts: [],
  categories: [],
};

/** Hotel settings and lookup lists, taken from the session (no extra database calls). */
export const getHotelContext = cache(async (): Promise<HotelContext> => {
  return (await getSession())?.context ?? FALLBACK;
});
