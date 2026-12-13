export function TempPinBox({ title, pin, note }: { title: string; pin: string; note: string }) {
  return (
    <div role="status" className="rounded-lg border border-amber-300 bg-amber-50 p-4">
      <p className="text-sm text-amber-900">{title}</p>
      <p className="my-2 font-mono text-3xl font-semibold tracking-widest">{pin}</p>
      <p className="text-sm text-amber-900">{note}</p>
    </div>
  );
}
