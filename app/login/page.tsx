import { cookies } from "next/headers";
import { redirect } from "next/navigation";
import { getSession } from "@/lib/auth/session";
import { getMessages, resolveLocale } from "@/lib/i18n";
import { LoginForm } from "./login-form";

export default async function LoginPage() {
  if (await getSession()) redirect("/");
  const store = await cookies();
  const messages = getMessages(resolveLocale(store.get("locale")?.value));
  return (
    <main className="mx-auto flex min-h-screen max-w-sm flex-col justify-center gap-6 p-6">
      <div>
        <h1 className="text-2xl font-semibold text-brand">{messages.app.name}</h1>
        <p className="text-muted">{messages.login.title}</p>
      </div>
      <LoginForm labels={messages.login} />
    </main>
  );
}
