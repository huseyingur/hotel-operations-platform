import { redirect } from "next/navigation";
import { PendingButton } from "@/components/pending-button";
import { ErrorState } from "@/components/states";
import { getPermissions, getSession } from "@/lib/auth/session";
import { getHotelContext } from "@/lib/data/hotel";
import { getMessages } from "@/lib/i18n";
import { getRequestLocale } from "@/lib/i18n/server";
import { createClient } from "@/lib/supabase/server";
import { createTaskAction } from "../actions";

type MemberRow = { id: string; username: string; profiles: { display_name: string } | { display_name: string }[] | null };

const input = "rounded-md border border-slate-300 bg-white px-3 py-3 text-base";

export default async function NewTaskPage({ searchParams }: { searchParams: Promise<{ error?: string }> }) {
  const { error } = await searchParams;
  const session = await getSession();
  if (!session?.member) redirect("/login");
  const hotelId = session.member.hotel.id;
  const permissions = await getPermissions(hotelId);
  if (!permissions.includes("tasks.create")) redirect("/today");

  const messages = getMessages(await getRequestLocale(session));
  const t = messages.newTask;
  const ctx = await getHotelContext(hotelId);

  const supabase = await createClient();
  const { data } = await supabase
    .from("hotel_members")
    .select("id, username, profiles(display_name)")
    .eq("hotel_id", hotelId)
    .eq("status", "active")
    .order("username");
  const members = ((data ?? []) as unknown as MemberRow[]).map((m) => {
    const p = Array.isArray(m.profiles) ? m.profiles[0] : m.profiles;
    return { id: m.id, name: p?.display_name ?? m.username };
  });

  return (
    <main className="mx-auto max-w-xl p-4 md:p-8">
      <h1 className="mb-4 text-2xl font-semibold text-brand">{t.title}</h1>
      {error ? <ErrorState title={t.error} /> : null}
      <form action={createTaskAction} className="flex flex-col gap-4">
        <label className="flex flex-col gap-1 text-sm font-medium">
          {t.name}
          <input name="title" required maxLength={200} className={input} />
        </label>
        <label className="flex flex-col gap-1 text-sm font-medium">
          {t.description}
          <textarea name="description" rows={3} maxLength={4000} className={input} />
        </label>
        <div className="grid grid-cols-2 gap-3">
          <label className="flex flex-col gap-1 text-sm font-medium">
            {t.category}
            <select name="category" className={input} defaultValue="">
              <option value="">—</option>
              {ctx.categories.map((c) => (
                <option key={c.id} value={c.id}>
                  {c.name}
                </option>
              ))}
            </select>
          </label>
          <label className="flex flex-col gap-1 text-sm font-medium">
            {t.priority}
            <select name="priority" className={input} defaultValue="normal">
              {(["low", "normal", "high", "urgent"] as const).map((p) => (
                <option key={p} value={p}>
                  {messages.priority[p]}
                </option>
              ))}
            </select>
          </label>
          <label className="flex flex-col gap-1 text-sm font-medium">
            {t.department}
            <select name="department" className={input} defaultValue="">
              <option value="">{t.allDepartments}</option>
              {ctx.departments.map((d) => (
                <option key={d.id} value={d.id}>
                  {d.name}
                </option>
              ))}
            </select>
          </label>
          <label className="flex flex-col gap-1 text-sm font-medium">
            {t.shift}
            <select name="shift" className={input} defaultValue="">
              <option value="">{t.anyShift}</option>
              {ctx.shifts.map((s) => (
                <option key={s.id} value={s.id}>
                  {s.code}
                </option>
              ))}
            </select>
          </label>
        </div>
        <label className="flex flex-col gap-1 text-sm font-medium">
          {t.due}
          <input name="due" type="time" className={input} />
        </label>
        <fieldset className="flex flex-col gap-1">
          <legend className="mb-1 text-sm font-medium">{t.assignees}</legend>
          <div className="max-h-48 overflow-y-auto rounded-md border border-slate-300 bg-white p-2">
            {members.map((m) => (
              <label key={m.id} className="flex min-h-10 items-center gap-3 px-1">
                <input type="checkbox" name="assignees" value={m.id} />
                <span>{m.name}</span>
              </label>
            ))}
          </div>
        </fieldset>
        <label className="flex flex-col gap-1 text-sm font-medium">
          {t.items}
          <textarea name="items" rows={4} maxLength={5000} className={input} />
        </label>
        <PendingButton type="submit" className="rounded-md bg-brand px-4 py-3 font-medium text-brand-fg">
          {t.submit}
        </PendingButton>
      </form>
    </main>
  );
}
