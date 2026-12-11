import { describe, expect, it } from "vitest";
import { clientIp, hashIp } from "@/lib/auth/ip";
import { loginEmail, normalizeUsername, throttleUserKey } from "@/lib/auth/username";

describe("normalizeUsername", () => {
  it("is case-insensitive and trims", () => {
    expect(normalizeUsername("HGUR")).toBe("hgur");
    expect(normalizeUsername("  Ab.c_d-1 ")).toBe("ab.c_d-1");
  });

  it("rejects invalid names", () => {
    expect(normalizeUsername("a")).toBeNull();
    expect(normalizeUsername("a b")).toBeNull();
    expect(normalizeUsername("-ab")).toBeNull();
    expect(normalizeUsername("ab@x")).toBeNull();
    expect(normalizeUsername("x".repeat(40))).toBeNull();
    expect(normalizeUsername("")).toBeNull();
  });
});

describe("login identifiers", () => {
  it("builds an internal, hotel-scoped address", () => {
    expect(loginEmail("grand-sapphire", "hgur")).toBe("hgur@grand-sapphire.onburo.local");
  });

  it("scopes the throttle key to the hotel", () => {
    expect(throttleUserKey("grand-sapphire", "hgur")).toBe("grand-sapphire:hgur");
  });
});

describe("ip helpers", () => {
  it("takes the first forwarded address", () => {
    const h = new Headers({ "x-forwarded-for": "203.0.113.7, 10.0.0.1" });
    expect(clientIp(h)).toBe("203.0.113.7");
  });

  it("falls back to unknown", () => {
    expect(clientIp(new Headers())).toBe("unknown");
  });

  it("stores only a hash", () => {
    const hash = hashIp("203.0.113.7");
    expect(hash).toHaveLength(32);
    expect(hash).not.toContain("203");
    expect(hashIp("203.0.113.7")).toBe(hash);
  });
});
