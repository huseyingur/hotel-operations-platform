import { cache } from "react";
import { createClient } from "@/lib/supabase/server";
import { getServerEnv } from "@/lib/env";

export type HotelMembership = {
  memberId: string;
  username: string;
  hotel: { id: string; name: string; slug: string };
};

export type HotelContext = {
  timezone: string;
  dayStart: string;
  departments: { id: string; name: string }[];
  shifts: { id: string; code: string; kind: string }[];
  categories: { id: string; name: string }[];
};

export type Session = {
  userId: string;
  displayName: string;
  locale: string | null;
  mustChangePin: boolean;
  member: HotelMembership | null;
  permissions: string[];
  context: HotelContext;
};

type Claims = { sub?: string; email?: string; app_metadata?: { must_change_pin?: boolean } };

type ContextRow = {
  profile: { display_name: string; locale: string | null } | null;
  member: { id: string; username: string; hotel: { id: string; name: string; slug: string } } | null;
  permissions: string[];
  settings: { timezone: string; day_start: string } | null;
  departments: { id: string; name: string }[];
  shifts: { id: string; code: string; kind: string }[];
  categories: { id: string; name: string }[];
};

/**
 * The signed-in user, membership, permissions and hotel lookups. One token check (verified locally
 * where possible) and one database round trip per request.
 */
export const getSession = cache(async (): Promise<Session | null> => {
  const supabase = await createClient();
  const { data } = await supabase.auth.getClaims();
  const claims = data?.claims as unknown as Claims | undefined;
  if (!claims?.sub) return null;

  const { data: raw, error } = await supabase.rpc("my_context", { p_slug: getServerEnv().HOTEL_SLUG });
  if (error) throw error;
  if (!raw) return null;
  const ctx = raw as ContextRow;

  return {
    userId: claims.sub,
    displayName: ctx.profile?.display_name ?? claims.email ?? "",
    locale: ctx.profile?.locale ?? null,
    mustChangePin: claims.app_metadata?.must_change_pin === true,
    member: ctx.member
      ? { memberId: ctx.member.id, username: ctx.member.username, hotel: ctx.member.hotel }
      : null,
    permissions: ctx.permissions ?? [],
    context: {
      timezone: ctx.settings?.timezone ?? "Europe/Nicosia",
      dayStart: ctx.settings?.day_start ?? "08:00:00",
      departments: ctx.departments ?? [],
      shifts: ctx.shifts ?? [],
      categories: ctx.categories ?? [],
    },
  };
});

/** Server-side guard. Throws when the permission is missing. RLS remains the real authority. */
export async function requirePermission(key: string): Promise<void> {
  const session = await getSession();
  if (!session?.permissions.includes(key)) throw new Error("forbidden");
}
