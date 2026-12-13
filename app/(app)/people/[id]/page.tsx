import { notFound, redirect } from "next/navigation";
import { z } from "zod";
import { PendingButton } from "@/components/pending-button";
import { ErrorState } from "@/components/states";
import { getSession } from "@/lib/auth/session";
import { getHotelContext } from "@/lib/data/hotel";
import { getMessages } from "@/lib/i18n";
import { getRequestLocale } from "@/lib/i18n/server";
import { createClient } from "@/lib/supabase/server";
import { setStatusAction, updateAccessAction } from "../actions";
import { ResetPinForm } from "./reset-pin-form";

type MemberRow = {
  id: string;
  user_id: string;
  username: string;
  status: string;
  profiles: { display_name: string } | { display_name: string }[] | null;
  member_roles: { role_id: string }[];
  member_departments: { department_id: string }[];
};

export default async function PersonPage({
  params,
  searchParams,
}: {
  params: Promise<{ id: string }>;
  searchParams: Promise<{ error?: string; saved?: string }>;
}) {
  const { id } = await params;
  const sp = await searchParams;
  if (!z.string().uuid().safeParse(id).success) notFound();

  const session = await getSession();
  if (!session?.member) redirect("/login");
  if (!session.permissions.includes("people.manage")) redirect("/today");
  const hotelId = session.member.hotel.id;
  const t = getMessages(await getRequestLocale(session)).people;
  const ctx = await getHotelContext();

  const supabase = await createClient();
  const [memberRes, rolesRes] = await Promise.all([
    supabase
      .from("hotel_members")
      .select("id, user_id, username, status, profiles(display_name), member_roles(role_id), member_departments(department_id)")
      .eq("id", id)
      .eq("hotel_id", hotelId)
      .maybeSingle(),
    supabase.from("roles").select("id, key, name").eq("hotel_id", hotelId).order("name"),
  ]);
  const member = memberRes.data as unknown as MemberRow | null;
  if (!member) notFound();

  const allRoles = (rolesRes.data ?? []) as { id: string; key: string; name: string }[];
  const adminRoleId = allRoles.find((r) => r.key === "admin")?.id;
  const profile = Array.isArray(member.profiles) ? member.profiles[0] : member.profiles;
  const myRoles = new Set(member.member_roles.map((r) => r.role_id));
  const myDeps = new Set(member.member_departments.map((d) => d.department_id));
  const isSelf = member.user_id === session.userId;
  const isAdminTarget = adminRoleId ? myRoles.has(adminRoleId) : false;
  const locked = isSelf || (isAdminTarget && !session.permissions.includes("roles.manage"));
  const canGrantAdmin = session.permissions.includes("roles.manage");
  const visibleRoles = allRoles.filter((r) => r.key !== "admin" || canGrantAdmin);
  const active = member.status === "active";

  return (
    <main className="mx-auto max-w-xl p-4 md:p-8">
      <h1 className="text-2xl font-semibold text-brand">{profile?.display_name ?? member.username}</h1>
      <p className="mb-4 text-sm text-muted">
        {member.username}
        {!active ? ` · ${t.inactive}` : ""}
      </p>

      {sp.error ? <ErrorState title={t.errors.failed} /> : null}
      {sp.saved ? (
        <p role="status" className="mb-4 text-sm text-brand">
          {t.saved}
        </p>
      ) : null}
      {isSelf ? <p className="mb-4 text-sm text-muted">{t.selfLocked}</p> : null}
      {!isSelf && locked ? <p className="mb-4 text-sm text-muted">{t.adminLocked}</p> : null}

      <form action={updateAccessAction} className="mb-8 flex flex-col gap-4">
        <input type="hidden" name="memberId" value={member.id} />
        <fieldset disabled={locked}>
          <legend className="mb-1 text-sm font-medium">{t.roles}</legend>
          {visibleRoles.map((r) => (
            <label key={r.id} className="flex min-h-10 items-center gap-3">
              <input type="checkbox" name="roles" value={r.id} defaultChecked={myRoles.has(r.id)} />
              {r.name}
            </label>
          ))}
        </fieldset>
        <fieldset disabled={locked}>
          <legend className="mb-1 text-sm font-medium">{t.departments}</legend>
          {ctx.departments.map((d) => (
            <label key={d.id} className="flex min-h-10 items-center gap-3">
              <input type="checkbox" name="departments" value={d.id} defaultChecked={myDeps.has(d.id)} />
              {d.name}
            </label>
          ))}
        </fieldset>
        {!locked ? (
          <PendingButton className="rounded-md bg-brand px-4 py-3 font-medium text-brand-fg">{t.saveAccess}</PendingButton>
        ) : null}
      </form>

      {!locked ? (
        <section className="flex flex-col gap-4">
          <ResetPinForm
            memberId={member.id}
            labels={{ resetPin: t.resetPin, tempPin: t.tempPin, tempPinNote: t.tempPinNote, errors: t.errors }}
          />
          <form action={setStatusAction}>
            <input type="hidden" name="memberId" value={member.id} />
            <input type="hidden" name="active" value={String(!active)} />
            <PendingButton className={"rounded-md px-4 py-3 " + (active ? "border border-red-300 text-danger" : "bg-brand text-brand-fg")}>
              {active ? t.deactivate : t.reactivate}
            </PendingButton>
          </form>
        </section>
      ) : null}
    </main>
  );
}
