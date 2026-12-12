import { redirect } from "next/navigation";
import { getSession } from "@/lib/auth/session";
import { getHotelContext } from "@/lib/data/hotel";
import { getMessages } from "@/lib/i18n";
import { getRequestLocale } from "@/lib/i18n/server";
import { createClient } from "@/lib/supabase/server";
import { businessDateOf } from "@/lib/time/business-date";
import { formatBusinessDate, formatTime } from "@/lib/time/format";
import { EmptyState, ErrorState } from "@/components/states";
import { TaskCard, type TaskRow } from "./task-card";

const TASK_SELECT =
  "id, title, description, priority, status, business_date, due_at, shift_id, department_id, completed_at, task_items(id, label, sort_order, done)";

export default async function TodayPage({ searchParams }: { searchParams: Promise<{ error?: string }> }) {
  const { error } = await searchParams;
  const session = await getSession();
  if (!session?.member) redirect("/login");
  const { member } = session;

  const locale = await getRequestLocale(session);
  const messages = getMessages(locale);
  const t = messages.today;
  const ctx = await getHotelContext(member.hotel.id);
  const now = new Date();
  const today = businessDateOf(now, ctx.timezone, ctx.dayStart);

  const supabase = await createClient();
  const [openRes, doneRes, shiftRes] = await Promise.all([
    supabase
      .from("tasks")
      .select(TASK_SELECT)
      .eq("hotel_id", member.hotel.id)
      .eq("status", "open")
      .lte("business_date", today)
      .order("business_date", { ascending: true })
      .limit(200),
    supabase
      .from("tasks")
      .select(TASK_SELECT)
      .eq("hotel_id", member.hotel.id)
      .eq("status", "done")
      .eq("business_date", today)
      .order("completed_at", { ascending: false })
      .limit(50),
    supabase.from("shift_assignments").select("shift_id").eq("member_id", member.memberId).eq("business_date", today),
  ]);

  const myShifts = new Set(((shiftRes.data ?? []) as { shift_id: string }[]).map((r) => r.shift_id));
  const inMyShift = (task: TaskRow) => !task.shift_id || myShifts.size === 0 || myShifts.has(task.shift_id);

  const isOverdue = (task: TaskRow) =>
    task.business_date < today || (task.due_at !== null && new Date(task.due_at).getTime() < now.getTime());

  const open = ((openRes.data ?? []) as unknown as TaskRow[]).filter(inMyShift).sort((a, b) => {
    const oa = isOverdue(a) ? 0 : 1;
    const ob = isOverdue(b) ? 0 : 1;
    if (oa !== ob) return oa - ob;
    const da = a.due_at ? new Date(a.due_at).getTime() : Number.MAX_SAFE_INTEGER;
    const db = b.due_at ? new Date(b.due_at).getTime() : Number.MAX_SAFE_INTEGER;
    return da - db;
  });
  const done = ((doneRes.data ?? []) as unknown as TaskRow[]).filter(inMyShift);

  const deptName = new Map(ctx.departments.map((d) => [d.id, d.name]));
  const shiftCode = new Map(ctx.shifts.map((s) => [s.id, s.code]));
  const labels = {
    complete: t.complete,
    undo: t.undo,
    overdue: t.overdue,
    progress: t.progress,
    priority: messages.priority as Record<string, string>,
  };
  const tagsOf = (task: TaskRow) =>
    [task.department_id ? deptName.get(task.department_id) : undefined, task.shift_id ? shiftCode.get(task.shift_id) : undefined].filter(
      (x): x is string => Boolean(x),
    );
  const dueOf = (task: TaskRow) =>
    task.due_at
      ? t.due.replace("{time}", formatTime(task.due_at, ctx.timezone, locale))
      : task.business_date < today
        ? formatBusinessDate(task.business_date, locale)
        : undefined;

  return (
    <main className="mx-auto max-w-2xl p-4 md:p-8">
      <header className="mb-4">
        <h1 className="text-2xl font-semibold text-brand">{t.title}</h1>
        <p className="text-sm text-muted">{formatBusinessDate(today, locale)}</p>
      </header>

      {error ? <ErrorState title={t.error} /> : null}

      {open.length === 0 ? (
        <EmptyState title={t.empty} />
      ) : (
        <ul className="flex flex-col gap-3">
          {open.map((task) => (
            <TaskCard
              key={task.id}
              task={task}
              overdue={isOverdue(task)}
              tags={tagsOf(task)}
              dueLabel={dueOf(task)}
              labels={labels}
            />
          ))}
        </ul>
      )}

      {done.length > 0 ? (
        <section className="mt-8">
          <h2 className="mb-2 text-sm font-medium text-muted">
            {t.doneToday} ({done.length})
          </h2>
          <ul className="flex flex-col gap-3">
            {done.map((task) => (
              <TaskCard key={task.id} task={task} overdue={false} tags={tagsOf(task)} labels={labels} />
            ))}
          </ul>
        </section>
      ) : null}
    </main>
  );
}
