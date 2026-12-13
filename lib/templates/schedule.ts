export type RuleLike = { frequency: string; weekdays: number[]; month_day: number | null };

export type ScheduleLabels = {
  daily: string;
  weekly: string; // contains {days}
  monthDay: string; // contains {day}
  monthLast: string;
  weekdays: Record<string, string>;
};

/** Human-readable schedule, e.g. "Weekly: Mon, Wed" or "Last day of every month". */
export function describeRule(rule: RuleLike, t: ScheduleLabels): string {
  if (rule.frequency === "daily") return t.daily;
  if (rule.frequency === "weekly") {
    const days = [...rule.weekdays].sort((a, b) => a - b).map((d) => t.weekdays[String(d)] ?? String(d));
    return t.weekly.replace("{days}", days.join(", "));
  }
  if (rule.frequency === "monthly") {
    return rule.month_day === 0 || rule.month_day === null ? t.monthLast : t.monthDay.replace("{day}", String(rule.month_day));
  }
  return "";
}
