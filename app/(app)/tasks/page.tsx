import Link from "next/link";
import { redirect } from "next/navigation";
import { PendingButton } from "@/components/pending-button";
import { EmptyState, ErrorState } from "@/components/states";
import { getPermissions, getSession } from "@/lib/auth/session";
import { getHotelContext } from "@/lib/data/hotel";
import { getMessages } from "@/lib/i18n";
import { getRequestLocale } from "@/lib/i18n/server";
import { createClient } from "@/lib/supabase/server";
import { formatBusinessDate, formatTime } from "@/lib/time/format";
import { cancelTaskAction, reopenTaskFromListAction } from "./actions";

type Row = {
  id: string;
  title: string;
  status: string;
  priority: string;
  business_date: string;
  due_at: string | null;
  department_id: string | null;
  shift_id: string | null;
  cancel_reason: string | null;
  task_items: { id: string; done: boolean }[];
};

const STATUSES = ["open", "done", "cancelled"] as const;

export default async function TasksPage({
  searchParams,
}: {
  searchParams: Promise<{ status?: string; error?: string }>;
}) {
  const params = await searchParams;
  const session = await getSession();
  if (!session?.member) redirect("/login");
  const hotelId = session.member.hotel.id;
  const permissions = await getPermissions(hotelId);
  if (!permissions.includes("tasks.create") && !permissions.includes("tasks.view_all")) redirect("/today");

  const locale = await getRequestLocale(session);
  const messages = getMessages(locale);
  const t = messages.tasks;
  const ctx = await getHotelContext(hotelId);
  const status = (STATUSES as readonly string[]).includes(params.status ?? "") ? (params.status as string) : "open";

  const supabase = await createClient();
  const { data } = await supabase
    .from("tasks")
    .select("id, title, status, priority, business_date, due_at, department_id, shift_id, cancel_reason, task_items(id, done)")
    .eq("hotel_id", hotelId)
    .eq("status", status)
    .order("business_date", { ascending: false })
    .order("created_at", { ascending: false })
    .limit(100);
  const rows = (data ?? []) as unknown as Row[];

  const deptName = new Map(ctx.departments.map((d) => [d.id, d.name]));
  const shiftCode = new Map(ctx.shifts.map((s) => [s.id, s.code]));
  const canCancel = permissions.includes("tasks.cancel");
  const tabLabel: Record<string, string> = { open: t.tabOpen, done: t.tabDone, cancelled: t.tabCancelled };

  return (
    <main className="mx-auto max-w-3xl p-4 md:p-8">
      <header className="mb-4 flex items-center justify-between gap-3">
        <h1 className="text-2xl font-semibold text-brand">{t.title}</h1>
        {permissions.includes("tasks.create") ? (
          <Link href="/tasks/new" className="rounded-md bg-brand px-4 py-2 text-brand-fg">
            {t.new}
          </Link>
        ) : null}
      </header>

      <nav className="mb-4 flex gap-2" aria-label="Status">
        {STATUSES.map((s) => (
          <Link
            key={s}
            href={`/tasks?status=${s}`}
            aria-current={s === status ? "page" : undefined}
            className={"rounded-full px-4 py-2 text-sm " + (s === status ? "bg-brand text-brand-fg" : "bg-white text-slate-700")}
          >
            {tabLabel[s]}
          </Link>
        ))}
      </nav>

      {params.error ? <ErrorState title={messages.today.error} /> : null}

      {rows.length === 0 ? (
        <EmptyState title={t.empty} />
      ) : (
        <ul className="flex flex-col gap-3">
          {rows.map((row) => {
            const doneItems = row.task_items.filter((i) => i.done).length;
            return (
              <li key={row.id} className="rounded-lg border border-slate-200 bg-white p-4">
                <div className="flex flex-wrap items-center gap-2 text-xs text-muted">
                  <span>{formatBusinessDate(row.business_date, locale)}</span>
                  {row.due_at ? <span>{formatTime(row.due_at, ctx.timezone, locale)}</span> : null}
                  {row.department_id ? <span>{deptName.get(row.department_id)}</span> : null}
                  {row.shift_id ? <span>{shiftCode.get(row.shift_id)}</span> : null}
                  {row.task_items.length > 0 ? (
                    <span>
                      {doneItems}/{row.task_items.length}
                    </span>
                  ) : null}
                </div>
                <h2 className="mt-1 font-medium">{row.title}</h2>
                {row.status === "cancelled" && row.cancel_reason ? (
                  <p className="mt-1 text-sm text-muted">{t.reason.replace("{reason}", row.cancel_reason)}</p>
                ) : null}

                <div className="mt-3 flex flex-wrap items-start gap-3">
                  {row.status === "open" && canCancel ? (
                    <details>
                      <summary className="cursor-pointer text-sm text-danger">{t.cancel}</summary>
                      <form action={cancelTaskAction} className="mt-2 flex flex-col gap-2">
                        <input type="hidden" name="taskId" value={row.id} />
                        <input type="hidden" name="status" value={status} />
                        <input
                          name="reason"
                          required
                          minLength={3}
                          maxLength={500}
                          placeholder={t.cancelReason}
                          className="rounded-md border border-slate-300 px-3 py-2"
                        />
                        <PendingButton type="submit" className="rounded-md bg-danger px-3 py-2 text-white">
                          {t.cancel}
                        </PendingButton>
                      </form>
                    </details>
                  ) : null}
                  {row.status !== "open" && (row.status === "done" || canCancel) ? (
                    <form action={reopenTaskFromListAction}>
                      <input type="hidden" name="taskId" value={row.id} />
                        <input type="hidden" name="status" value={status} />
                      <PendingButton type="submit" className="text-sm text-brand underline">
                        {t.reopen}
                      </PendingButton>
                    </form>
                  ) : null}
                </div>
              </li>
            );
          })}
        </ul>
      )}
    </main>
  );
}
