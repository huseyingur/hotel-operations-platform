"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { z } from "zod";
import { generateTempPin } from "@/lib/auth/pin";
import { getSession } from "@/lib/auth/session";
import { loginEmail, normalizeUsername } from "@/lib/auth/username";
import { createAdminClient } from "@/lib/supabase/admin";
import { createClient } from "@/lib/supabase/server";

export type PinResult = {
  error?: "invalid" | "taken" | "forbidden" | "failed";
  pin?: string;
  username?: string;
};

const uuid = z.string().uuid();
const uuidList = z.array(uuid);

async function manager() {
  const session = await getSession();
  if (!session?.member || !session.permissions.includes("people.manage")) return null;
  return { session, member: session.member };
}

/** Creates the sign-in account, then the profile, membership, roles and departments in one database call. */
export async function createPersonAction(_prev: PinResult, formData: FormData): Promise<PinResult> {
  const ctx = await manager();
  if (!ctx) return { error: "forbidden" };

  const name = z.string().trim().min(1).max(120).safeParse(formData.get("displayName"));
  const username = normalizeUsername(String(formData.get("username") ?? ""));
  const roles = uuidList.safeParse(formData.getAll("roles"));
  const departments = uuidList.safeParse(formData.getAll("departments"));
  if (!name.success || !username || !roles.success || !departments.success || roles.data.length === 0) {
    return { error: "invalid" };
  }

  const admin = createAdminClient();
  const pin = generateTempPin();
  const { data: created, error } = await admin.auth.admin.createUser({
    email: loginEmail(ctx.member.hotel.slug, username),
    password: pin,
    email_confirm: true,
    app_metadata: { provider: "email", providers: ["email"], must_change_pin: true },
  });
  if (error || !created.user) {
    return { error: /already|registered|exists/i.test(error?.message ?? "") ? "taken" : "failed" };
  }

  const { error: dbError } = await admin.rpc("admin_create_member", {
    p_actor: ctx.session.userId,
    p_hotel: ctx.member.hotel.id,
    p_user: created.user.id,
    p_username: username,
    p_display_name: name.data,
    p_roles: roles.data,
    p_departments: departments.data,
  });
  if (dbError) {
    await admin.auth.admin.deleteUser(created.user.id); // do not leave an orphan sign-in account
    return { error: dbError.code === "42501" ? "forbidden" : dbError.code === "23505" ? "taken" : "failed" };
  }

  revalidatePath("/people");
  return { pin, username };
}

/** New temporary PIN; the person must set their own at the next sign-in. */
export async function resetPinAction(_prev: PinResult, formData: FormData): Promise<PinResult> {
  const ctx = await manager();
  const memberId = uuid.safeParse(formData.get("memberId"));
  if (!ctx) return { error: "forbidden" };
  if (!memberId.success) return { error: "invalid" };

  const admin = createAdminClient();
  const { data: userId, error } = await admin.rpc("admin_member_user", {
    p_actor: ctx.session.userId,
    p_member: memberId.data,
  });
  if (error || typeof userId !== "string") return { error: "forbidden" };

  const { data: existing } = await admin.auth.admin.getUserById(userId);
  const pin = generateTempPin();
  const { error: updateError } = await admin.auth.admin.updateUserById(userId, {
    password: pin,
    app_metadata: { ...(existing.user?.app_metadata ?? {}), must_change_pin: true },
  });
  if (updateError) return { error: "failed" };
  return { pin };
}

export async function setStatusAction(formData: FormData) {
  const ctx = await manager();
  const memberId = uuid.safeParse(formData.get("memberId"));
  if (!ctx || !memberId.success) redirect("/people?error=1");
  const active = formData.get("active") === "true";

  const admin = createAdminClient();
  const { data: userId, error } = await admin.rpc("admin_set_member_status", {
    p_actor: ctx.session.userId,
    p_member: memberId.data,
    p_active: active,
  });
  if (error || typeof userId !== "string") redirect(`/people/${memberId.data}?error=1`);
  // a deactivated person cannot sign in at all; reactivating lifts the ban
  await admin.auth.admin.updateUserById(userId, { ban_duration: active ? "none" : "876000h" });
  revalidatePath("/people");
  redirect(`/people/${memberId.data}?saved=1`);
}

export async function updateAccessAction(formData: FormData) {
  const ctx = await manager();
  const memberId = uuid.safeParse(formData.get("memberId"));
  const roles = uuidList.safeParse(formData.getAll("roles"));
  const departments = uuidList.safeParse(formData.getAll("departments"));
  if (!ctx || !memberId.success || !roles.success || !departments.success || roles.data.length === 0) {
    redirect(memberId.success ? `/people/${memberId.data}?error=1` : "/people?error=1");
  }
  const back = `/people/${memberId.data}`;

  const admin = createAdminClient();
  const { data: userId, error } = await admin.rpc("admin_member_user", {
    p_actor: ctx.session.userId,
    p_member: memberId.data,
  });
  if (error || typeof userId !== "string" || userId === ctx.session.userId) redirect(`${back}?error=1`);

  // The user's own session does the writes, so row level security has the final say.
  const supabase = await createClient();
  const hotelId = ctx.member.hotel.id;
  const [{ data: curRoles }, { data: curDeps }] = await Promise.all([
    supabase.from("member_roles").select("role_id").eq("member_id", memberId.data),
    supabase.from("member_departments").select("department_id").eq("member_id", memberId.data),
  ]);
  const haveRoles = new Set(((curRoles ?? []) as { role_id: string }[]).map((r) => r.role_id));
  const haveDeps = new Set(((curDeps ?? []) as { department_id: string }[]).map((r) => r.department_id));

  const addRoles = roles.data.filter((r) => !haveRoles.has(r));
  const dropRoles = [...haveRoles].filter((r) => !roles.data.includes(r));
  const addDeps = departments.data.filter((d) => !haveDeps.has(d));
  const dropDeps = [...haveDeps].filter((d) => !departments.data.includes(d));

  const results = await Promise.all([
    addRoles.length
      ? supabase.from("member_roles").insert(addRoles.map((role_id) => ({ hotel_id: hotelId, member_id: memberId.data, role_id })))
      : null,
    dropRoles.length ? supabase.from("member_roles").delete().eq("member_id", memberId.data).in("role_id", dropRoles) : null,
    addDeps.length
      ? supabase
          .from("member_departments")
          .insert(addDeps.map((department_id) => ({ hotel_id: hotelId, member_id: memberId.data, department_id })))
      : null,
    dropDeps.length
      ? supabase.from("member_departments").delete().eq("member_id", memberId.data).in("department_id", dropDeps)
      : null,
  ]);
  revalidatePath("/people");
  if (results.some((r) => r?.error)) redirect(`${back}?error=1`);
  redirect(`${back}?saved=1`);
}
