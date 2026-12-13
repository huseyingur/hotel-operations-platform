import { notFound, redirect } from "next/navigation";
import { z } from "zod";
import { PendingButton } from "@/components/pending-button";
import { ErrorState } from "@/components/states";
import { getSession } from "@/lib/auth/session";
import { getHotelContext } from "@/lib/data/hotel";
import { getMessages } from "@/lib/i18n";
import { getRequestLocale } from "@/lib/i18n/server";
import { createClient } from "@/lib/supabase/server";
import { describeRule } from "@/lib/templates/schedule";
import {
  createFromTemplateAction,
  saveRuleAction,
  setRuleActiveAction,
  setTemplateActiveAction,
  updateTemplateAction,
} from "../actions";
import { TemplateFields } from "../template-fields";

type TemplateRow = {
  id: string;
  title: string;
  description: string | null;
  category_id: string | null;
  priority: string;
  department_id: string | null;
  shift_id: string | null;
  due_time: string | null;
  active: boolean;
  task_template_items: { label: string; sort_order: number }[];
  recurrence_rules: {
    id: string;
    frequency: string;
    weekdays: number[];
    month_day: number | null;
    start_date: string;
    end_date: string | null;
    active: boolean;
  }[];
};

const input = "rounded-md border border-slate-300 bg-white px-3 py-2 text-base";

export default async function TemplatePage({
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
  if (!session.permissions.includes("checklists.manage")) redirect("/today");

  const messages = getMessages(await getRequestLocale(session));
  const t = messages.templates;
  const ctx = await getHotelContext();
  const supabase = await createClient();
  const { data } = await supabase
    .from("task_templates")
    .select(
      "id, title, description, category_id, priority, department_id, shift_id, due_time, active, task_template_items(label, sort_order), recurrence_rules(id, frequency, weekdays, month_day, start_date, end_date, active)",
    )
    .eq("id", id)
    .eq("hotel_id", session.member.hotel.id)
    .maybeSingle();
  const tpl = data as unknown as TemplateRow | null;
  if (!tpl) notFound();

  const items = [...tpl.task_template_items].sort((a, b) => a.sort_order - b.sort_order).map((i) => i.label).join("\n");
  const canCreate = session.permissions.includes("tasks.create");

  return (
    <main className="mx-auto max-w-xl p-4 md:p-8">
      <h1 className="text-2xl font-semibold text-brand">{tpl.title}</h1>
      {!tpl.active ? <p className="mb-2 text-sm text-muted">{t.inactive}</p> : null}
      {sp.error ? <ErrorState title={t.errors.failed} /> : null}
      {sp.saved ? (
        <p role="status" className="my-2 text-sm text-brand">
          {t.saved}
        </p>
      ) : null}

      <section className="my-6">
        <h2 className="mb-2 font-medium">{t.rules}</h2>
        {tpl.recurrence_rules.length === 0 ? <p className="text-sm text-muted">{t.noRules}</p> : null}
        <ul className="flex flex-col gap-2">
          {tpl.recurrence_rules.map((r) => (
            <li key={r.id} className="flex items-center justify-between gap-3 rounded-lg border border-slate-200 bg-white p-3">
              <div className={r.active ? "" : "text-muted line-through"}>
                <p>{describeRule(r, t.schedule)}</p>
                <p className="text-xs text-muted">
                  {r.start_date}
                  {r.end_date ? ` → ${r.end_date}` : ""}
                </p>
              </div>
              <form action={setRuleActiveAction}>
                <input type="hidden" name="ruleId" value={r.id} />
                <input type="hidden" name="templateId" value={tpl.id} />
                <input type="hidden" name="active" value={String(!r.active)} />
                <PendingButton className="text-sm text-brand underline">{r.active ? t.pause : t.resume}</PendingButton>
              </form>
            </li>
          ))}
        </ul>

        <details className="mt-3 rounded-lg border border-slate-200 bg-white p-3">
          <summary className="font-medium text-brand">{t.addRule}</summary>
          <form action={saveRuleAction} className="mt-3 flex flex-col gap-3">
            <input type="hidden" name="templateId" value={tpl.id} />
            <label className="flex flex-col gap-1 text-sm font-medium">
              {t.frequency}
              <select name="frequency" defaultValue="daily" className={input}>
                <option value="daily">{t.schedule.daily}</option>
                <option value="weekly">{t.freqWeekly}</option>
                <option value="monthly">{t.freqMonthly}</option>
              </select>
            </label>
            <fieldset>
              <legend className="mb-1 text-sm font-medium">{t.weekdaysLabel}</legend>
              <div className="flex flex-wrap gap-3">
                {["1", "2", "3", "4", "5", "6", "7"].map((d) => (
                  <label key={d} className="flex items-center gap-1">
                    <input type="checkbox" name="weekdays" value={d} />
                    {t.schedule.weekdays[d as keyof typeof t.schedule.weekdays]}
                  </label>
                ))}
              </div>
            </fieldset>
            <label className="flex flex-col gap-1 text-sm font-medium">
              {t.monthDayLabel}
              <input name="monthDay" type="number" min={0} max={31} placeholder="0 = son gün / last day" className={input} />
            </label>
            <div className="grid grid-cols-2 gap-3">
              <label className="flex flex-col gap-1 text-sm font-medium">
                {t.startDate}
                <input name="start" type="date" className={input} />
              </label>
              <label className="flex flex-col gap-1 text-sm font-medium">
                {t.endDate}
                <input name="end" type="date" className={input} />
              </label>
            </div>
            <PendingButton className="rounded-md bg-brand px-4 py-3 font-medium text-brand-fg">{t.saveRule}</PendingButton>
          </form>
        </details>
      </section>

      {canCreate && tpl.active ? (
        <form action={createFromTemplateAction} className="mb-6">
          <input type="hidden" name="templateId" value={tpl.id} />
          <PendingButton className="rounded-md border border-slate-300 bg-white px-4 py-3">{t.createNow}</PendingButton>
        </form>
      ) : null}

      <form action={updateTemplateAction} className="flex flex-col gap-4">
        <input type="hidden" name="templateId" value={tpl.id} />
        <TemplateFields
          ctx={ctx}
          labels={{ ...messages.newTask, ...t.fields, priorities: messages.priority }}
          defaults={{ ...tpl, items }}
        />
        <PendingButton className="rounded-md bg-brand px-4 py-3 font-medium text-brand-fg">{t.save}</PendingButton>
      </form>

      <form action={setTemplateActiveAction} className="mt-6">
        <input type="hidden" name="templateId" value={tpl.id} />
        <input type="hidden" name="active" value={String(!tpl.active)} />
        <PendingButton className={"text-sm underline " + (tpl.active ? "text-danger" : "text-brand")}>
          {tpl.active ? t.archive : t.restore}
        </PendingButton>
      </form>
    </main>
  );
}
