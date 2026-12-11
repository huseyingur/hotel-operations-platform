import { cookies } from "next/headers";
import { redirect } from "next/navigation";
import { getSession } from "@/lib/auth/session";
import { getMessages, resolveLocale } from "@/lib/i18n";
import { PinForm } from "./pin-form";

export default async function ChangePinPage() {
  const session = await getSession();
  if (!session) redirect("/login");
  const store = await cookies();
  const t = getMessages(resolveLocale(session.locale, store.get("locale")?.value)).account.pin;
  return (
    <main className="mx-auto flex min-h-screen max-w-sm flex-col justify-center gap-6 p-6">
      <div>
        <h1 className="text-2xl font-semibold text-brand">{t.title}</h1>
        {session.mustChangePin ? <p className="text-muted">{t.intro}</p> : null}
      </div>
      <PinForm labels={t} />
    </main>
  );
}
