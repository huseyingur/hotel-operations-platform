import Link from "next/link";
import { redirect } from "next/navigation";
import { EmptyState, ErrorState } from "@/components/states";
import { getSession } from "@/lib/auth/session";
import { getHotelContext } from "@/lib/data/hotel";
import { getMessages } from "@/lib/i18n";
import { getRequestLocale } from "@/lib/i18n/server";
import { createClient } from "@/lib/supabase/server";
import { describeRule } from "@/lib/templates/schedule";

type Row = {
  id: string;
  title: string;
  active: boolean;
  department_id: string | null;
  shift_id: string | null;
  due_time: string | null;
  task_template_items: { id: string }[];
  recurrence_rules: { id: string; frequency: string; weekdays: number[]; month_day: number | null; active: boolean }[];
};

export default async function TemplatesPage({ searchParams }: { searchParams: Promise<{ error?: string }> }) {
  const { error } = await searchParams;
  const session = await getSession();
  if (!session?.member) redirect("/login");
  if (!session.permissions.includes("checklists.manage")) redirect("/today");

  const messages = getMessages(await getRequestLocale(session));
  const t = messages.templates;
  const ctx = await getHotelContext();
  const supabase = await createClient();
  const { data } = await supabase
    .from("task_templates")
    .select(
      "id, title, active, department_id, shift_id, due_time, task_template_items(id), recurrence_rules(id, frequency, weekdays, month_day, active)",
    )
    .eq("hotel_id", session.member.hotel.id)
    .order("title");
  const rows = (data ?? []) as unknown as Row[];
  const deptName = new Map(ctx.departments.map((d) => [d.id, d.name]));
  const shiftCode = new Map(ctx.shifts.map((s) => [s.id, s.code]));

  return (
    <main className="mx-auto max-w-3xl p-4 md:p-8">
      <header className="mb-4 flex items-center justify-between gap-3">
        <h1 className="text-2xl font-semibold text-brand">{t.title}</h1>
        <Link href="/templates/new" className="rounded-md bg-brand px-4 py-2 text-brand-fg">
          {t.new}
        </Link>
      </header>
      {error ? <ErrorState title={t.errors.failed} /> : null}
      {rows.length === 0 ? (
        <EmptyState title={t.empty} />
      ) : (
        <ul className="flex flex-col gap-3">
          {rows.map((row) => {
            const activeRules = row.recurrence_rules.filter((r) => r.active);
            return (
              <li key={row.id}>
                <Link href={`/templates/${row.id}`} className="block rounded-lg border border-slate-200 bg-white p-4 hover:border-brand">
                  <div className="flex items-center justify-between gap-2">
                    <span className="font-medium">{row.title}</span>
                    {!row.active ? <span className="rounded bg-slate-200 px-2 py-0.5 text-xs">{t.inactive}</span> : null}
                  </div>
                  <p className="text-sm text-muted">
                    {[
                      row.department_id ? deptName.get(row.department_id) : null,
                      row.shift_id ? shiftCode.get(row.shift_id) : null,
                      row.due_time ? row.due_time.slice(0, 5) : null,
                      row.task_template_items.length ? t.itemCount.replace("{n}", String(row.task_template_items.length)) : null,
                    ]
                      .filter(Boolean)
                      .join(" · ")}
                  </p>
                  {activeRules.length > 0 ? (
                    <p className="mt-1 text-sm text-brand">
                      {activeRules.map((r) => describeRule(r, t.schedule)).join(" · ")}
                    </p>
                  ) : null}
                </Link>
              </li>
            );
          })}
        </ul>
      )}
    </main>
  );
}
