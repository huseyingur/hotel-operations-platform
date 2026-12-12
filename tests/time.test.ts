import { describe, expect, it } from "vitest";
import { businessDateOf, dueAtFor } from "@/lib/time/business-date";
import { addDays, zonedDateTimeToUtc } from "@/lib/time/zoned";

const TZ = "Europe/Nicosia";

describe("businessDateOf", () => {
  it("belongs to the previous day before the day start (winter, UTC+2)", () => {
    expect(businessDateOf(new Date("2026-12-11T05:59:00Z"), TZ, "08:00:00")).toBe("2026-12-10");
    expect(businessDateOf(new Date("2026-12-11T06:00:00Z"), TZ, "08:00:00")).toBe("2026-12-11");
  });

  it("handles summer time (UTC+3) and the midnight hour", () => {
    expect(businessDateOf(new Date("2026-07-01T04:59:00Z"), TZ, "08:00")).toBe("2026-06-30");
    expect(businessDateOf(new Date("2026-07-01T05:00:00Z"), TZ, "08:00")).toBe("2026-07-01");
    expect(businessDateOf(new Date("2026-12-11T22:30:00Z"), TZ, "08:00")).toBe("2026-12-11");
  });
});

describe("zonedDateTimeToUtc", () => {
  it("converts local wall-clock time to the real instant", () => {
    expect(zonedDateTimeToUtc("2026-12-11", "08:00", TZ).toISOString()).toBe("2026-12-11T06:00:00.000Z");
    expect(zonedDateTimeToUtc("2026-07-01", "08:00", TZ).toISOString()).toBe("2026-07-01T05:00:00.000Z");
  });
});

describe("dueAtFor", () => {
  it("puts early-morning deadlines on the next calendar day", () => {
    expect(dueAtFor("2026-12-11", "14:30", TZ, "08:00").toISOString()).toBe("2026-12-11T12:30:00.000Z");
    expect(dueAtFor("2026-12-11", "02:00", TZ, "08:00").toISOString()).toBe("2026-12-12T00:00:00.000Z");
  });
});

describe("addDays", () => {
  it("crosses month and year boundaries", () => {
    expect(addDays("2026-12-31", 1)).toBe("2027-01-01");
    expect(addDays("2026-03-01", -1)).toBe("2026-02-28");
  });
});
