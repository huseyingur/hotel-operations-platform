import { cache } from "react";
import { createClient } from "@/lib/supabase/server";
import { getServerEnv } from "@/lib/env";

export type HotelMembership = {
  memberId: string;
  username: string;
  hotel: { id: string; name: string; slug: string };
};

export type Session = {
  userId: string;
  displayName: string;
  locale: string | null;
  mustChangePin: boolean;
  member: HotelMembership | null;
};

type MemberRow = {
  id: string;
  username: string;
  hotels: { id: string; name: string; slug: string } | { id: string; name: string; slug: string }[] | null;
};

/** The signed-in user and their membership in this deployment's hotel (null when signed out). */
export const getSession = cache(async (): Promise<Session | null> => {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) return null;

  const slug = getServerEnv().HOTEL_SLUG;
  const [{ data: profile }, { data: rows }] = await Promise.all([
    supabase.from("profiles").select("display_name, locale").eq("id", user.id).maybeSingle(),
    supabase.from("hotel_members").select("id, username, hotels(id, name, slug)").eq("user_id", user.id).eq("status", "active"),
  ]);

  let member: HotelMembership | null = null;
  for (const row of (rows ?? []) as unknown as MemberRow[]) {
    const hotel = Array.isArray(row.hotels) ? row.hotels[0] : row.hotels;
    if (hotel && hotel.slug === slug) {
      member = { memberId: row.id, username: row.username, hotel };
      break;
    }
  }

  const p = profile as { display_name: string; locale: string | null } | null;
  return {
    userId: user.id,
    displayName: p?.display_name ?? user.email ?? "",
    locale: p?.locale ?? null,
    mustChangePin: user.app_metadata?.must_change_pin === true,
    member,
  };
});

export const getPermissions = cache(async (hotelId: string): Promise<string[]> => {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("my_permissions", { p_hotel: hotelId });
  if (error || !Array.isArray(data)) return [];
  return data as string[];
});

/** Server-side guard. Throws when the permission is missing. RLS remains the real authority. */
export async function requirePermission(hotelId: string, key: string): Promise<void> {
  const permissions = await getPermissions(hotelId);
  if (!permissions.includes(key)) throw new Error("forbidden");
}
