import Link from "next/link";
import { redirect } from "next/navigation";
import { getSession } from "@/lib/auth/session";
import { getMessages } from "@/lib/i18n";
import { getRequestLocale } from "@/lib/i18n/server";
import { signOut } from "../../actions";

export default async function MePage() {
  const session = await getSession();
  if (!session?.member) redirect("/login");
  const t = getMessages(await getRequestLocale(session)).me;
  const home = getMessages(await getRequestLocale(session)).home;

  return (
    <main className="mx-auto max-w-md p-4 md:p-8">
      <h1 className="mb-4 text-2xl font-semibold text-brand">{t.title}</h1>
      <dl className="mb-6 grid grid-cols-[auto_1fr] gap-x-4 gap-y-2">
        <dt className="text-muted">{t.name}</dt>
        <dd>{session.displayName}</dd>
        <dt className="text-muted">{t.username}</dt>
        <dd>{session.member.username}</dd>
        <dt className="text-muted">{t.hotel}</dt>
        <dd>{session.member.hotel.name}</dd>
      </dl>
      <div className="flex flex-col gap-3">
        <Link href="/account/pin" className="rounded-md border border-slate-300 bg-white px-4 py-3 text-center">
          {home.changePin}
        </Link>
        <form action={signOut}>
          <button type="submit" className="w-full rounded-md bg-brand px-4 py-3 text-brand-fg">
            {home.signOut}
          </button>
        </form>
      </div>
    </main>
  );
}
