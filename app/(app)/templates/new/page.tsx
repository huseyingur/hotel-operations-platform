import { redirect } from "next/navigation";
import { PendingButton } from "@/components/pending-button";
import { ErrorState } from "@/components/states";
import { getSession } from "@/lib/auth/session";
import { getHotelContext } from "@/lib/data/hotel";
import { getMessages } from "@/lib/i18n";
import { getRequestLocale } from "@/lib/i18n/server";
import { createTemplateAction } from "../actions";
import { TemplateFields } from "../template-fields";

export default async function NewTemplatePage({ searchParams }: { searchParams: Promise<{ error?: string }> }) {
  const { error } = await searchParams;
  const session = await getSession();
  if (!session?.member) redirect("/login");
  if (!session.permissions.includes("checklists.manage")) redirect("/today");
  const messages = getMessages(await getRequestLocale(session));
  const t = messages.templates;
  const ctx = await getHotelContext();

  return (
    <main className="mx-auto max-w-xl p-4 md:p-8">
      <h1 className="mb-4 text-2xl font-semibold text-brand">{t.new}</h1>
      {error ? <ErrorState title={t.errors.invalid} /> : null}
      <form action={createTemplateAction} className="flex flex-col gap-4">
        <TemplateFields ctx={ctx} labels={{ ...messages.newTask, ...t.fields, priorities: messages.priority }} />
        <PendingButton className="rounded-md bg-brand px-4 py-3 font-medium text-brand-fg">{t.create}</PendingButton>
      </form>
    </main>
  );
}
