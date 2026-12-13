import { redirect } from "next/navigation";
import { getSession } from "@/lib/auth/session";
import { getHotelContext } from "@/lib/data/hotel";
import { getMessages } from "@/lib/i18n";
import { getRequestLocale } from "@/lib/i18n/server";
import { createClient } from "@/lib/supabase/server";
import { NewPersonForm } from "./new-person-form";

export default async function NewPersonPage() {
  const session = await getSession();
  if (!session?.member) redirect("/login");
  if (!session.permissions.includes("people.manage")) redirect("/today");
  const t = getMessages(await getRequestLocale(session)).people;
  const ctx = await getHotelContext();

  const supabase = await createClient();
  const { data } = await supabase.from("roles").select("id, key, name").eq("hotel_id", session.member.hotel.id).order("name");
  const canGrantAdmin = session.permissions.includes("roles.manage");
  const roles = ((data ?? []) as { id: string; key: string; name: string }[])
    .filter((r) => r.key !== "admin" || canGrantAdmin)
    .map((r) => ({ id: r.id, name: r.name, checked: r.key === "staff" }));

  return (
    <main className="mx-auto max-w-xl p-4 md:p-8">
      <h1 className="mb-4 text-2xl font-semibold text-brand">{t.add}</h1>
      <NewPersonForm
        labels={{ ...t, errors: t.errors }}
        roles={roles}
        departments={ctx.departments.map((d) => ({ id: d.id, name: d.name }))}
      />
    </main>
  );
}
