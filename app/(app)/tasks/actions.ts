"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { z } from "zod";
import { getSession } from "@/lib/auth/session";
import { getHotelContext } from "@/lib/data/hotel";
import { createClient } from "@/lib/supabase/server";
import { businessDateOf, dueAtFor } from "@/lib/time/business-date";

const optionalUuid = z.preprocess((v) => (v === "" || v === null ? undefined : v), z.string().uuid().optional());

const createSchema = z.object({
  title: z.string().trim().min(1).max(200),
  description: z.string().trim().max(4000).optional(),
  category: optionalUuid,
  priority: z.enum(["low", "normal", "high", "urgent"]),
  department: optionalUuid,
  shift: optionalUuid,
  due: z.preprocess((v) => (v === "" || v === null ? undefined : v), z.string().regex(/^\d{2}:\d{2}$/).optional()),
  items: z.string().max(5000).optional(),
});

const TABS = ["open", "done", "cancelled"];
function tabOf(value: FormDataEntryValue | null): string {
  return typeof value === "string" && TABS.includes(value) ? value : "open";
}

export async function createTaskAction(formData: FormData) {
  const parsed = createSchema.safeParse({
    title: formData.get("title"),
    description: formData.get("description") ?? undefined,
    category: formData.get("category"),
    priority: formData.get("priority"),
    department: formData.get("department"),
    shift: formData.get("shift"),
    due: formData.get("due"),
    items: formData.get("items") ?? undefined,
  });
  const assignees = z.array(z.string().uuid()).safeParse(formData.getAll("assignees"));
  const session = await getSession();
  if (!parsed.success || !assignees.success || !session?.member) redirect("/tasks/new?error=1");

  const hotelId = session.member.hotel.id; // never taken from the form
  const ctx = await getHotelContext(hotelId);
  const businessDate = businessDateOf(new Date(), ctx.timezone, ctx.dayStart);
  const d = parsed.data;
  const items = (d.items ?? "")
    .split("\n")
    .map((line) => line.trim())
    .filter(Boolean)
    .slice(0, 50);

  const supabase = await createClient();
  const { error } = await supabase.rpc("create_task", {
    p_hotel: hotelId,
    p_title: d.title,
    p_description: d.description || null,
    p_category: d.category ?? null,
    p_priority: d.priority,
    p_business_date: businessDate,
    p_shift: d.shift ?? null,
    p_department: d.department ?? null,
    p_due_at: d.due ? dueAtFor(businessDate, d.due, ctx.timezone, ctx.dayStart).toISOString() : null,
    p_assignees: assignees.data,
    p_items: items,
  });
  if (error) redirect("/tasks/new?error=1");
  revalidatePath("/tasks");
  revalidatePath("/today");
  redirect("/tasks");
}

export async function cancelTaskAction(formData: FormData) {
  const id = z.string().uuid().safeParse(formData.get("taskId"));
  const reason = z.string().trim().min(3).max(500).safeParse(formData.get("reason"));
  if (!id.success || !reason.success) redirect("/tasks?error=1");
  const tab = tabOf(formData.get("status"));
  const supabase = await createClient();
  const { error } = await supabase.rpc("cancel_task", { p_task: id.data, p_reason: reason.data });
  revalidatePath("/tasks");
  revalidatePath("/today");
  if (error) redirect(`/tasks?status=${tab}&error=1`);
  redirect(`/tasks?status=${tab}`);
}

export async function reopenTaskFromListAction(formData: FormData) {
  const id = z.string().uuid().safeParse(formData.get("taskId"));
  if (!id.success) redirect("/tasks?error=1");
  const tab = tabOf(formData.get("status"));
  const supabase = await createClient();
  const { error } = await supabase.rpc("reopen_task", { p_task: id.data });
  revalidatePath("/tasks");
  revalidatePath("/today");
  if (error) redirect(`/tasks?status=${tab}&error=1`);
  redirect(`/tasks?status=${tab}`);
}
