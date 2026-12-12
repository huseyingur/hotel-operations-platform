import { cache } from "react";
import { createClient } from "@/lib/supabase/server";

export type HotelContext = {
  timezone: string;
  dayStart: string;
  departments: { id: string; name: string }[];
  shifts: { id: string; code: string; kind: string }[];
  categories: { id: string; name: string }[];
};

/** Settings and lookup lists of one hotel (readable by every member through RLS). */
export const getHotelContext = cache(async (hotelId: string): Promise<HotelContext> => {
  const supabase = await createClient();
  const [settings, departments, shifts, categories] = await Promise.all([
    supabase.from("hotel_settings").select("timezone, operational_day_start").eq("hotel_id", hotelId).maybeSingle(),
    supabase.from("departments").select("id, name").eq("hotel_id", hotelId).eq("active", true).order("sort_order"),
    supabase.from("shift_definitions").select("id, code, kind").eq("hotel_id", hotelId).eq("active", true).order("sort_order"),
    supabase.from("task_categories").select("id, name").eq("hotel_id", hotelId).eq("active", true).order("sort_order"),
  ]);
  const s = settings.data as { timezone: string; operational_day_start: string } | null;
  return {
    timezone: s?.timezone ?? "Europe/Nicosia",
    dayStart: s?.operational_day_start ?? "08:00:00",
    departments: (departments.data ?? []) as { id: string; name: string }[],
    shifts: (shifts.data ?? []) as { id: string; code: string; kind: string }[],
    categories: (categories.data ?? []) as { id: string; name: string }[],
  };
});
