"use client";

import { useActionState } from "react";
import { changePin, type PinState } from "./actions";

export type PinLabels = {
  newPin: string;
  confirm: string;
  submit: string;
  pending: string;
  errors: { mismatch: string; tooShort: string; failed: string };
};

export function PinForm({ labels }: { labels: PinLabels }) {
  const [state, action, pending] = useActionState<PinState, FormData>(changePin, {});
  return (
    <form action={action} className="flex flex-col gap-4">
      <label className="flex flex-col gap-1 text-sm font-medium">
        {labels.newPin}
        <input
          name="pin"
          type="password"
          inputMode="numeric"
          pattern="[0-9]*"
          autoComplete="new-password"
          required
          className="rounded-md border border-slate-300 bg-white px-3 py-3 text-base"
        />
      </label>
      <label className="flex flex-col gap-1 text-sm font-medium">
        {labels.confirm}
        <input
          name="confirm"
          type="password"
          inputMode="numeric"
          pattern="[0-9]*"
          autoComplete="new-password"
          required
          className="rounded-md border border-slate-300 bg-white px-3 py-3 text-base"
        />
      </label>
      {state.error ? (
        <p role="alert" className="text-sm text-danger">
          {labels.errors[state.error]}
        </p>
      ) : null}
      <button
        type="submit"
        disabled={pending}
        className="rounded-md bg-brand px-4 py-3 font-medium text-brand-fg disabled:opacity-60"
      >
        {pending ? labels.pending : labels.submit}
      </button>
    </form>
  );
}
