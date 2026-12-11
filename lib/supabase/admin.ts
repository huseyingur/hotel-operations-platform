import { createClient } from "@supabase/supabase-js";
import { getServerEnv } from "@/lib/env";

/** Service-role client. Server-side only: it bypasses RLS. Never import it into a client component. */
export function createAdminClient() {
  if (typeof window !== "undefined") {
    throw new Error("The admin client must never run in the browser");
  }
  const env = getServerEnv();
  return createClient(env.NEXT_PUBLIC_SUPABASE_URL, env.SUPABASE_SERVICE_ROLE_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
}
