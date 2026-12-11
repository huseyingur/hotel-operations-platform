import type { ReactNode } from "react";

type StateProps = { title: string; children?: ReactNode };

export function EmptyState({ title, children }: StateProps) {
  return (
    <div role="status" className="rounded-lg border border-dashed border-slate-300 p-8 text-center text-muted">
      <p className="font-medium">{title}</p>
      {children}
    </div>
  );
}

export function LoadingState({ title }: { title: string }) {
  return (
    <div role="status" aria-live="polite" className="p-8 text-center text-muted">
      {title}
    </div>
  );
}

export function ErrorState({ title, action }: { title: string; action?: ReactNode }) {
  return (
    <div role="alert" className="rounded-lg border border-red-200 bg-red-50 p-8 text-center text-danger">
      <p className="font-medium">{title}</p>
      {action}
    </div>
  );
}
