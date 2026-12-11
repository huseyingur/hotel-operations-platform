import { describe, expect, it } from "vitest";
import { buildCsp, createNonce } from "@/lib/security/csp";

describe("buildCsp", () => {
  it("uses the nonce and forbids framing and plugins", () => {
    const csp = buildCsp("abc123", false);
    expect(csp).toContain("'nonce-abc123'");
    expect(csp).toContain("frame-ancestors 'none'");
    expect(csp).toContain("object-src 'none'");
    expect(csp).toContain("wss://*.supabase.co");
  });

  it("allows eval only in development", () => {
    expect(buildCsp("n", false)).not.toContain("unsafe-eval");
    expect(buildCsp("n", true)).toContain("unsafe-eval");
  });

  it("creates a different nonce each time", () => {
    expect(createNonce()).not.toBe(createNonce());
  });
});
