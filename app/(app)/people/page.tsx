import Link from "next/link";
import { redirect } from "next/navigation";
import { EmptyState, ErrorState } from "@/components/states";
import { getSession } from "@/lib/auth/session";
import { getHotelContext } from "@/lib/data/hotel";
import { getMessages } from "@/lib/i18n";
import { getRequestLocale } from "@/lib/i18n/server";
import { createClient } from "@/lib/supabase/server";

type Row = {
  id: string;
  username: string;
  status: string;
  profiles: { display_name: string } | { display_name: string }[] | null;
  member_roles: { role_id: string }[];
  member_departments: { department_id: string }[];
};

export default async function PeoplePage({ searchParams }: { searchParams: Promise<{ error?: string }> }) {
  const { error } = await searchParams;
  const session = await getSession();
  if (!session?.member) redirect("/login");
  if (!session.permissions.includes("people.manage")) redirect("/today");
  const hotelId = session.member.hotel.id;
  const messages = getMessages(await getRequestLocale(session));
  const t = messages.people;
  const ctx = await getHotelContext();

  const supabase = await createClient();
  const [membersRes, rolesRes] = await Promise.all([
    supabase
      .from("hotel_members")
      .select("id, username, status, profiles(display_name), member_roles(role_id), member_departments(department_id)")
      .eq("hotel_id", hotelId)
      .order("username"),
    supabase.from("roles").select("id, name").eq("hotel_id", hotelId),
  ]);
  const rows = (membersRes.data ?? []) as unknown as Row[];
  const roleName = new Map(((rolesRes.data ?? []) as { id: string; name: string }[]).map((r) => [r.id, r.name]));
  const deptName = new Map(ctx.departments.map((d) => [d.id, d.name]));

  return (
    <main className="mx-auto max-w-3xl p-4 md:p-8">
      <header className="mb-4 flex items-center justify-between gap-3">
        <h1 className="text-2xl font-semibold text-brand">{t.title}</h1>
        <Link href="/people/new" className="rounded-md bg-brand px-4 py-2 text-brand-fg">
          {t.add}
        </Link>
      </header>
      {error ? <ErrorState title={t.errors.failed} /> : null}
      {rows.length === 0 ? (
        <EmptyState title={messages.common.empty} />
      ) : (
        <ul className="flex flex-col gap-3">
          {rows.map((row) => {
            const p = Array.isArray(row.profiles) ? row.profiles[0] : row.profiles;
            const roles = row.member_roles.map((r) => roleName.get(r.role_id)).filter(Boolean).join(", ");
            const deps = row.member_departments.map((d) => deptName.get(d.department_id)).filter(Boolean).join(", ");
            return (
              <li key={row.id}>
                <Link
                  href={`/people/${row.id}`}
                  className="block rounded-lg border border-slate-200 bg-white p-4 hover:border-brand"
                >
                  <div className="flex items-center justify-between gap-2">
                    <span className="font-medium">{p?.display_name ?? row.username}</span>
                    {row.status !== "active" ? (
                      <span className="rounded bg-slate-200 px-2 py-0.5 text-xs">{t.inactive}</span>
                    ) : null}
                  </div>
                  <p className="text-sm text-muted">
                    {row.username}
                    {roles ? ` · ${roles}` : ""}
                    {deps ? ` · ${deps}` : ""}
                  </p>
                </Link>
              </li>
            );
          })}
        </ul>
      )}
    </main>
  );
}
