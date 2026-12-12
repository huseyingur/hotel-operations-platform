"use server";

import { redirect } from "next/navigation";
import { z } from "zod";
import { createClient } from "@/lib/supabase/server";
import { createAdminClient } from "@/lib/supabase/admin";

export type PinState = { error?: "mismatch" | "tooShort" | "failed" };

const pinSchema = z.string().regex(/^\d{6,12}$/);

export async function changePin(_prev: PinState, formData: FormData): Promise<PinState> {
  const pin = String(formData.get("pin") ?? "");
  const confirm = String(formData.get("confirm") ?? "");
  if (!pinSchema.safeParse(pin).success) return { error: "tooShort" };
  if (pin !== confirm) return { error: "mismatch" };

  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) redirect("/login");

  try {
    const { error } = await supabase.auth.updateUser({ password: pin });
    if (error) return { error: "failed" };
    if (user.app_metadata?.must_change_pin === true) {
      const { error: flagError } = await createAdminClient().auth.admin.updateUserById(user.id, {
        app_metadata: { ...user.app_metadata, must_change_pin: false },
      });
      if (flagError) return { error: "failed" };
      await supabase.auth.refreshSession(); // new token without the temporary-PIN flag
    }
  } catch {
    return { error: "failed" };
  }
  redirect("/");
}
