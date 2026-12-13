import { redirect } from "next/navigation";
import { NavLinks, type NavItem } from "@/components/nav-links";
import { getSession } from "@/lib/auth/session";
import { getMessages } from "@/lib/i18n";
import { getRequestLocale } from "@/lib/i18n/server";
import { signOut } from "../actions";

export default async function AppLayout({ children }: { children: React.ReactNode }) {
  const session = await getSession();
  if (!session) redirect("/login");
  if (session.mustChangePin) redirect("/account/pin");

  const messages = getMessages(await getRequestLocale(session));

  if (!session.member) {
    return (
      <main className="mx-auto flex min-h-screen max-w-md flex-col justify-center gap-4 p-6">
        <p role="alert" className="text-danger">
          {messages.home.notMember}
        </p>
        <form action={signOut}>
          <button type="submit" className="rounded-md bg-brand px-4 py-2 text-brand-fg">
            {messages.home.signOut}
          </button>
        </form>
      </main>
    );
  }

  const permissions = session.permissions;
  const items: NavItem[] = [{ href: "/today", label: messages.nav.today }];
  if (permissions.includes("tasks.create") || permissions.includes("tasks.view_all")) {
    items.push({ href: "/tasks", label: messages.nav.tasks });
  }
  if (permissions.includes("checklists.manage")) {
    items.push({ href: "/templates", label: messages.nav.templates });
  }
  if (permissions.includes("people.manage")) {
    items.push({ href: "/people", label: messages.nav.people });
  }
  items.push({ href: "/me", label: messages.nav.me });

  return (
    <div className="min-h-screen md:flex">
      <aside className="hidden border-r border-slate-200 bg-white p-4 md:block md:w-56">
        <p className="mb-4 px-3 font-semibold text-brand">{session.member.hotel.name}</p>
        <nav aria-label="Main">
          <NavLinks items={items} orientation="side" />
        </nav>
      </aside>
      <div className="flex-1 pb-20 md:pb-0">{children}</div>
      <nav
        aria-label="Main"
        className="fixed inset-x-0 bottom-0 border-t border-slate-200 bg-white md:hidden"
      >
        <NavLinks items={items} orientation="bottom" />
      </nav>
    </div>
  );
}
