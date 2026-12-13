import type { HotelContext } from "@/lib/auth/session";

export type TemplateDefaults = {
  title?: string;
  description?: string | null;
  category_id?: string | null;
  priority?: string;
  department_id?: string | null;
  shift_id?: string | null;
  due_time?: string | null;
  items?: string;
};

export type TemplateFieldLabels = {
  name: string;
  description: string;
  category: string;
  priority: string;
  department: string;
  allDepartments: string;
  shift: string;
  anyShift: string;
  due: string;
  items: string;
  priorities: Record<string, string>;
};

const input = "rounded-md border border-slate-300 bg-white px-3 py-3 text-base";

/** Form fields shared by "new template" and "edit template". */
export function TemplateFields({
  ctx,
  labels,
  defaults = {},
}: {
  ctx: HotelContext;
  labels: TemplateFieldLabels;
  defaults?: TemplateDefaults;
}) {
  return (
    <>
      <label className="flex flex-col gap-1 text-sm font-medium">
        {labels.name}
        <input name="title" required maxLength={200} defaultValue={defaults.title ?? ""} className={input} />
      </label>
      <label className="flex flex-col gap-1 text-sm font-medium">
        {labels.description}
        <textarea name="description" rows={3} maxLength={4000} defaultValue={defaults.description ?? ""} className={input} />
      </label>
      <div className="grid grid-cols-2 gap-3">
        <label className="flex flex-col gap-1 text-sm font-medium">
          {labels.category}
          <select name="category" defaultValue={defaults.category_id ?? ""} className={input}>
            <option value="">—</option>
            {ctx.categories.map((c) => (
              <option key={c.id} value={c.id}>
                {c.name}
              </option>
            ))}
          </select>
        </label>
        <label className="flex flex-col gap-1 text-sm font-medium">
          {labels.priority}
          <select name="priority" defaultValue={defaults.priority ?? "normal"} className={input}>
            {(["low", "normal", "high", "urgent"] as const).map((p) => (
              <option key={p} value={p}>
                {labels.priorities[p]}
              </option>
            ))}
          </select>
        </label>
        <label className="flex flex-col gap-1 text-sm font-medium">
          {labels.department}
          <select name="department" defaultValue={defaults.department_id ?? ""} className={input}>
            <option value="">{labels.allDepartments}</option>
            {ctx.departments.map((d) => (
              <option key={d.id} value={d.id}>
                {d.name}
              </option>
            ))}
          </select>
        </label>
        <label className="flex flex-col gap-1 text-sm font-medium">
          {labels.shift}
          <select name="shift" defaultValue={defaults.shift_id ?? ""} className={input}>
            <option value="">{labels.anyShift}</option>
            {ctx.shifts.map((s) => (
              <option key={s.id} value={s.id}>
                {s.code}
              </option>
            ))}
          </select>
        </label>
      </div>
      <label className="flex flex-col gap-1 text-sm font-medium">
        {labels.due}
        <input name="due" type="time" defaultValue={defaults.due_time?.slice(0, 5) ?? ""} className={input} />
      </label>
      <label className="flex flex-col gap-1 text-sm font-medium">
        {labels.items}
        <textarea name="items" rows={6} maxLength={5000} defaultValue={defaults.items ?? ""} className={input} />
      </label>
    </>
  );
}
