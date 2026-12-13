import { describe, expect, it } from "vitest";
import { describeRule } from "@/lib/templates/schedule";

const t = {
  daily: "Every day",
  weekly: "Weekly: {days}",
  monthDay: "Day {day} of every month",
  monthLast: "Last day of every month",
  weekdays: { "1": "Mon", "2": "Tue", "3": "Wed", "4": "Thu", "5": "Fri", "6": "Sat", "7": "Sun" },
};

describe("describeRule", () => {
  it("describes daily, weekly and monthly rules", () => {
    expect(describeRule({ frequency: "daily", weekdays: [], month_day: null }, t)).toBe("Every day");
    expect(describeRule({ frequency: "weekly", weekdays: [3, 1], month_day: null }, t)).toBe("Weekly: Mon, Wed");
    expect(describeRule({ frequency: "monthly", weekdays: [], month_day: 15 }, t)).toBe("Day 15 of every month");
    expect(describeRule({ frequency: "monthly", weekdays: [], month_day: 0 }, t)).toBe("Last day of every month");
  });
});
