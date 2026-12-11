import { describe, expect, it } from "vitest";
import { getPublicEnv, getServerEnv } from "@/lib/env";

const valid = {
  NEXT_PUBLIC_SUPABASE_URL: "https://example.supabase.co",
  NEXT_PUBLIC_SUPABASE_ANON_KEY: "x".repeat(30),
};

describe("getPublicEnv", () => {
  it("rejects missing variables", () => {
    expect(() => getPublicEnv({})).toThrow();
  });

  it("rejects an invalid URL", () => {
    expect(() => getPublicEnv({ ...valid, NEXT_PUBLIC_SUPABASE_URL: "not a url" })).toThrow();
  });

  it("accepts valid values", () => {
    expect(getPublicEnv(valid).NEXT_PUBLIC_SUPABASE_URL).toBe("https://example.supabase.co");
  });
});

describe("getServerEnv", () => {
  it("requires the service-role key and a valid hotel slug", () => {
    expect(() => getServerEnv(valid)).toThrow();
    expect(() =>
      getServerEnv({ ...valid, SUPABASE_SERVICE_ROLE_KEY: "k".repeat(30), HOTEL_SLUG: "Bad Slug" }),
    ).toThrow();
  });

  it("accepts a complete configuration", () => {
    const env = getServerEnv({
      ...valid,
      SUPABASE_SERVICE_ROLE_KEY: "k".repeat(30),
      HOTEL_SLUG: "grand-sapphire",
    });
    expect(env.HOTEL_SLUG).toBe("grand-sapphire");
  });
});
