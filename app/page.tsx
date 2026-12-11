import { cookies } from "next/headers";
import Link from "next/link";
import { redirect } from "next/navigation";
import { getSession } from "@/lib/auth/session";
import { getMessages, resolveLocale } from "@/lib/i18n";
import { signOut } from "./actions";

export default async function HomePage() {
  const session = await getSession();
  if (!session) redirect("/login");
  if (session.mustChangePin) redirect("/account/pin");

  const store = await cookies();
  const messages = getMessages(resolveLocale(session.locale, store.get("locale")?.value));

  return (
    <main className="mx-auto flex min-h-screen max-w-md flex-col justify-center gap-4 p-6">
      <h1 className="text-2xl font-semibold text-brand">
        {messages.home.welcome.replace("{name}", session.displayName)}
      </h1>
      {session.member ? (
        <p className="text-muted">{session.member.hotel.name}</p>
      ) : (
        <p role="alert" className="text-danger">
          {messages.home.notMember}
        </p>
      )}
      <div className="flex gap-3">
        <Link href="/account/pin" className="rounded-md border border-slate-300 bg-white px-4 py-2">
          {messages.home.changePin}
        </Link>
        <form action={signOut}>
          <button type="submit" className="rounded-md bg-brand px-4 py-2 text-brand-fg">
            {messages.home.signOut}
          </button>
        </form>
      </div>
    </main>
  );
}
