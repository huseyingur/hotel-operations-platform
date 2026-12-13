import { describe, expect, it } from "vitest";
import { generateTempPin } from "@/lib/auth/pin";

describe("generateTempPin", () => {
  it("is always 8 digits", () => {
    for (let i = 0; i < 200; i++) expect(generateTempPin()).toMatch(/^\d{8}$/);
  });

  it("does not repeat", () => {
    const pins = new Set(Array.from({ length: 50 }, () => generateTempPin()));
    expect(pins.size).toBeGreaterThan(45);
  });
});
