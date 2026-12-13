"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { z } from "zod";
import { getSession } from "@/lib/auth/session";
import { createClient } from "@/lib/supabase/server";

const optional = <T extends z.ZodTypeAny>(schema: T) =>
  z.preprocess((v) => (v === "" || v === null || v === undefined ? undefined : v), schema.optional());

const templateSchema = z.object({
  title: z.string().trim().min(1).max(200),
  description: optional(z.string().trim().max(4000)),
  category: optional(z.string().uuid()),
  priority: z.enum(["low", "normal", "high", "urgent"]),
  department: optional(z.string().uuid()),
  shift: optional(z.string().uuid()),
  due: optional(z.string().regex(/^\d{2}:\d{2}$/)),
  items: optional(z.string().max(5000)),
});

function parseTemplate(formData: FormData) {
  return templateSchema.safeParse({
    title: formData.get("title"),
    description: formData.get("description"),
    category: formData.get("category"),
    priority: formData.get("priority"),
    department: formData.get("department"),
    shift: formData.get("shift"),
    due: formData.get("due"),
    items: formData.get("items"),
  });
}

const lines = (text?: string) =>
  (text ?? "")
    .split("\n")
    .map((l) => l.trim())
    .filter(Boolean)
    .slice(0, 50);

export async function createTemplateAction(formData: FormData) {
  const session = await getSession();
  const parsed = parseTemplate(formData);
  if (!session?.member || !parsed.success) redirect("/templates/new?error=1");
  const d = parsed.data;
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("create_task_template", {
    p_hotel: session.member.hotel.id,
    p_title: d.title,
    p_description: d.description ?? null,
    p_category: d.category ?? null,
    p_priority: d.priority,
    p_department: d.department ?? null,
    p_shift: d.shift ?? null,
    p_due_time: d.due ?? null,
    p_items: lines(d.items),
  });
  if (error || typeof data !== "string") redirect("/templates/new?error=1");
  revalidatePath("/templates");
  redirect(`/templates/${data}?saved=1`);
}

export async function updateTemplateAction(formData: FormData) {
  const id = z.string().uuid().safeParse(formData.get("templateId"));
  const parsed = parseTemplate(formData);
  if (!id.success) redirect("/templates?error=1");
  if (!parsed.success) redirect(`/templates/${id.data}?error=1`);
  const d = parsed.data;
  const supabase = await createClient();
  const { error } = await supabase.rpc("update_task_template", {
    p_template: id.data,
    p_title: d.title,
    p_description: d.description ?? null,
    p_category: d.category ?? null,
    p_priority: d.priority,
    p_department: d.department ?? null,
    p_shift: d.shift ?? null,
    p_due_time: d.due ?? null,
    p_items: lines(d.items),
  });
  revalidatePath("/templates");
  redirect(`/templates/${id.data}?${error ? "error=1" : "saved=1"}`);
}

export async function setTemplateActiveAction(formData: FormData) {
  const id = z.string().uuid().safeParse(formData.get("templateId"));
  if (!id.success) redirect("/templates?error=1");
  const supabase = await createClient();
  const { error } = await supabase.rpc("set_template_active", {
    p_template: id.data,
    p_active: formData.get("active") === "true",
  });
  revalidatePath("/templates");
  redirect(`/templates/${id.data}?${error ? "error=1" : "saved=1"}`);
}

const ruleSchema = z
  .object({
    templateId: z.string().uuid(),
    frequency: z.enum(["daily", "weekly", "monthly"]),
    weekdays: z.array(z.coerce.number().int().min(1).max(7)),
    monthDay: optional(z.coerce.number().int().min(0).max(31)),
    start: optional(z.string().regex(/^\d{4}-\d{2}-\d{2}$/)),
    end: optional(z.string().regex(/^\d{4}-\d{2}-\d{2}$/)),
  })
  .refine((r) => r.frequency !== "weekly" || r.weekdays.length > 0)
  .refine((r) => r.frequency !== "monthly" || r.monthDay !== undefined);

export async function saveRuleAction(formData: FormData) {
  const session = await getSession();
  const parsed = ruleSchema.safeParse({
    templateId: formData.get("templateId"),
    frequency: formData.get("frequency"),
    weekdays: formData.getAll("weekdays"),
    monthDay: formData.get("monthDay"),
    start: formData.get("start"),
    end: formData.get("end"),
  });
  const templateId = z.string().uuid().safeParse(formData.get("templateId"));
  if (!templateId.success) redirect("/templates?error=1");
  if (!session?.member || !parsed.success) redirect(`/templates/${templateId.data}?error=1`);
  const r = parsed.data;
  const supabase = await createClient();
  const { error } = await supabase.rpc("save_recurrence_rule", {
    p_hotel: session.member.hotel.id,
    p_template: r.templateId,
    p_frequency: r.frequency,
    p_weekdays: r.frequency === "weekly" ? r.weekdays : [],
    p_month_day: r.frequency === "monthly" ? (r.monthDay ?? null) : null,
    p_start: r.start ?? null,
    p_end: r.end ?? null,
  });
  revalidatePath("/templates");
  revalidatePath("/tasks");
  revalidatePath("/today");
  redirect(`/templates/${r.templateId}?${error ? "error=1" : "saved=1"}`);
}

export async function setRuleActiveAction(formData: FormData) {
  const ruleId = z.string().uuid().safeParse(formData.get("ruleId"));
  const templateId = z.string().uuid().safeParse(formData.get("templateId"));
  if (!ruleId.success || !templateId.success) redirect("/templates?error=1");
  const supabase = await createClient();
  const { error } = await supabase.rpc("set_rule_active", {
    p_rule: ruleId.data,
    p_active: formData.get("active") === "true",
  });
  revalidatePath("/templates");
  revalidatePath("/today");
  redirect(`/templates/${templateId.data}?${error ? "error=1" : "saved=1"}`);
}

export async function createFromTemplateAction(formData: FormData) {
  const id = z.string().uuid().safeParse(formData.get("templateId"));
  if (!id.success) redirect("/templates?error=1");
  const supabase = await createClient();
  const { error } = await supabase.rpc("create_task_from_template", { p_template: id.data });
  if (error) redirect(`/templates/${id.data}?error=1`);
  revalidatePath("/tasks");
  revalidatePath("/today");
  redirect("/tasks");
}
