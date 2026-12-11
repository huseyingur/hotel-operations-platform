import { describe, expect, it } from "vitest";
import tr from "@/messages/tr.json";
import en from "@/messages/en.json";
import { defaultLocale, flattenKeys, getMessages, resolveLocale } from "@/lib/i18n";

describe("message catalogs", () => {
  it("have identical keys in Turkish and English", () => {
    expect(flattenKeys(en).sort()).toEqual(flattenKeys(tr).sort());
  });

  it("have no empty strings", () => {
    const empty = (obj: Record<string, unknown>): boolean =>
      Object.values(obj).some((v) =>
        typeof v === "string" ? v.trim() === "" : empty(v as Record<string, unknown>),
      );
    expect(empty(tr)).toBe(false);
    expect(empty(en)).toBe(false);
  });
});

describe("resolveLocale", () => {
  it("defaults to Turkish", () => {
    expect(defaultLocale).toBe("tr");
    expect(resolveLocale(undefined, null, "de")).toBe("tr");
  });

  it("uses the first valid candidate (user choice before hotel default)", () => {
    expect(resolveLocale("en", "tr")).toBe("en");
    expect(resolveLocale(undefined, "en")).toBe("en");
  });

  it("returns the matching catalog", () => {
    expect(getMessages("en").login.submit).toBe("Sign in");
    expect(getMessages("tr").login.submit).toBe("Giriş");
  });
});
