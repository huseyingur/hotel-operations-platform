"use server";

import { headers } from "next/headers";
import { redirect } from "next/navigation";
import { z } from "zod";
import { createClient } from "@/lib/supabase/server";
import { getServerEnv } from "@/lib/env";
import { clientIp, hashIp } from "@/lib/auth/ip";
import { loginWaitSeconds, recordLogin } from "@/lib/auth/throttle";
import { loginEmail, normalizeUsername, throttleUserKey } from "@/lib/auth/username";

export type LoginState = { error?: "invalid" | "wait" | "unavailable"; waitSeconds?: number };

const schema = z.object({
  username: z.string().min(1).max(60),
  pin: z.string().regex(/^\d{4,12}$/),
});

export async function signIn(_prev: LoginState, formData: FormData): Promise<LoginState> {
  const parsed = schema.safeParse({
    username: formData.get("username"),
    pin: formData.get("pin"),
  });
  const username = parsed.success ? normalizeUsername(parsed.data.username) : null;
  if (!parsed.success || !username) return { error: "invalid" };

  let outcome: LoginState | null = null;
  try {
    const slug = getServerEnv().HOTEL_SLUG;
    const userKey = throttleUserKey(slug, username);
    const ipKey = hashIp(clientIp(await headers()));

    const wait = await loginWaitSeconds(userKey, ipKey);
    if (wait > 0) {
      outcome = { error: "wait", waitSeconds: wait };
    } else {
      const supabase = await createClient();
      const { error } = await supabase.auth.signInWithPassword({
        email: loginEmail(slug, username),
        password: parsed.data.pin,
      });
      await recordLogin(userKey, ipKey, !error);
      if (error) outcome = { error: "invalid" }; // same answer for unknown user and wrong PIN
    }
  } catch {
    return { error: "unavailable" };
  }

  if (outcome) return outcome;
  redirect("/");
}
