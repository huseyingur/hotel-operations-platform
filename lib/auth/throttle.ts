import { createAdminClient } from "@/lib/supabase/admin";

/** Seconds the caller must still wait before another attempt (0 = allowed). */
export async function loginWaitSeconds(userKey: string, ipKey: string): Promise<number> {
  const { data, error } = await createAdminClient().rpc("login_wait_seconds", {
    p_user: userKey,
    p_ip: ipKey,
  });
  if (error) throw error; // fail closed
  return typeof data === "number" ? data : 0;
}

export async function recordLogin(userKey: string, ipKey: string, success: boolean): Promise<void> {
  const { error } = await createAdminClient().rpc("login_record", {
    p_user: userKey,
    p_ip: ipKey,
    p_success: success,
  });
  if (error) throw error;
}
