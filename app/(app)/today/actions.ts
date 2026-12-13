"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { z } from "zod";
import { createClient } from "@/lib/supabase/server";

async function run(fn: string, args: Record<string, unknown>) {
  const supabase = await createClient();
  const { error } = await supabase.rpc(fn, args);
  revalidatePath("/today");
  revalidatePath("/tasks");
  if (error) redirect("/today?error=1");
  redirect("/today");
}

const idSchema = z.string().uuid();

export async function completeTaskAction(formData: FormData) {
  const id = idSchema.safeParse(formData.get("taskId"));
  if (!id.success) redirect("/today?error=1");
  await run("complete_task", { p_task: id.data });
}

export async function reopenTaskAction(formData: FormData) {
  const id = idSchema.safeParse(formData.get("taskId"));
  if (!id.success) redirect("/today?error=1");
  await run("reopen_task", { p_task: id.data });
}

export async function setItemAction(formData: FormData) {
  const id = idSchema.safeParse(formData.get("itemId"));
  if (!id.success) redirect("/today?error=1");
  await run("set_task_item", { p_item: id.data, p_done: formData.get("done") === "true" });
}
