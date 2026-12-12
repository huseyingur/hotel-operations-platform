import { PendingButton } from "@/components/pending-button";
import { completeTaskAction, reopenTaskAction, setItemAction } from "./actions";

export type TaskItem = { id: string; label: string; sort_order: number; done: boolean };

export type TaskRow = {
  id: string;
  title: string;
  description: string | null;
  priority: string;
  status: string;
  business_date: string;
  due_at: string | null;
  shift_id: string | null;
  department_id: string | null;
  completed_at: string | null;
  task_items: TaskItem[];
};

export type TaskCardLabels = {
  complete: string;
  undo: string;
  overdue: string;
  progress: string;
  priority: Record<string, string>;
};

type Props = {
  task: TaskRow;
  overdue: boolean;
  tags: string[];
  dueLabel?: string;
  labels: TaskCardLabels;
};

export function TaskCard({ task, overdue, tags, dueLabel, labels }: Props) {
  const items = [...task.task_items].sort((a, b) => a.sort_order - b.sort_order);
  const doneCount = items.filter((i) => i.done).length;
  const isDone = task.status === "done";
  const urgent = task.priority === "urgent" || task.priority === "high";

  return (
    <li className={"rounded-lg border bg-white p-4 " + (overdue ? "border-red-300" : "border-slate-200")}>
      <div className="flex flex-wrap items-center gap-2 text-xs">
        {overdue ? <span className="rounded bg-red-100 px-2 py-0.5 font-medium text-danger">{labels.overdue}</span> : null}
        {urgent ? (
          <span className="rounded bg-amber-100 px-2 py-0.5 font-medium text-amber-800">
            {labels.priority[task.priority]}
          </span>
        ) : null}
        {tags.map((tag) => (
          <span key={tag} className="rounded bg-slate-100 px-2 py-0.5 text-slate-700">
            {tag}
          </span>
        ))}
        {dueLabel ? <span className="text-muted">{dueLabel}</span> : null}
      </div>

      <h3 className={"mt-2 text-base font-medium " + (isDone ? "text-muted line-through" : "")}>{task.title}</h3>
      {task.description ? <p className="mt-1 text-sm text-muted">{task.description}</p> : null}

      {!isDone && items.length > 0 ? (
        <div className="mt-3">
          <p className="text-xs text-muted">
            {labels.progress.replace("{done}", String(doneCount)).replace("{total}", String(items.length))}
          </p>
          <ul className="mt-1 divide-y divide-slate-100">
            {items.map((item) => (
              <li key={item.id}>
                <form action={setItemAction}>
                  <input type="hidden" name="itemId" value={item.id} />
                  <input type="hidden" name="done" value={String(!item.done)} />
                  <PendingButton
                    type="submit"
                    aria-pressed={item.done}
                    className="flex min-h-12 w-full items-center gap-3 text-left"
                  >
                    <span aria-hidden="true" className="text-xl">
                      {item.done ? "☑" : "☐"}
                    </span>
                    <span className={item.done ? "text-muted line-through" : ""}>{item.label}</span>
                  </PendingButton>
                </form>
              </li>
            ))}
          </ul>
        </div>
      ) : null}

      {!isDone && items.length === 0 ? (
        <form action={completeTaskAction} className="mt-3">
          <input type="hidden" name="taskId" value={task.id} />
          <PendingButton type="submit" className="min-h-12 w-full rounded-md bg-brand px-4 py-3 font-medium text-brand-fg">
            {labels.complete}
          </PendingButton>
        </form>
      ) : null}

      {isDone ? (
        <form action={reopenTaskAction} className="mt-2">
          <input type="hidden" name="taskId" value={task.id} />
          <PendingButton type="submit" className="text-sm text-brand underline">
            {labels.undo}
          </PendingButton>
        </form>
      ) : null}
    </li>
  );
}
