import { cookies } from "next/headers";
import { getMessages, resolveLocale } from "@/lib/i18n";

export default async function HomePage() {
  const store = await cookies();
  const messages = getMessages(resolveLocale(store.get("locale")?.value));
  return (
    <main className="mx-auto flex min-h-screen max-w-md flex-col justify-center gap-2 p-6">
      <h1 className="text-2xl font-semibold text-brand">{messages.app.name}</h1>
      <p className="text-muted">{messages.app.tagline}</p>
    </main>
  );
}
