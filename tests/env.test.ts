import { describe, expect, it } from "vitest";
import { getPublicEnv } from "@/lib/env";

describe("getPublicEnv", () => {
  it("rejects missing variables", () => {
    expect(() => getPublicEnv({})).toThrow();
  });

  it("rejects an invalid URL", () => {
    expect(() =>
      getPublicEnv({
        NEXT_PUBLIC_SUPABASE_URL: "not a url",
        NEXT_PUBLIC_SUPABASE_ANON_KEY: "x".repeat(30),
      }),
    ).toThrow();
  });

  it("accepts valid values", () => {
    const env = getPublicEnv({
      NEXT_PUBLIC_SUPABASE_URL: "https://example.supabase.co",
      NEXT_PUBLIC_SUPABASE_ANON_KEY: "x".repeat(30),
    });
    expect(env.NEXT_PUBLIC_SUPABASE_URL).toBe("https://example.supabase.co");
  });
});
