"use client";

import { useActionState } from "react";
import { signIn, type LoginState } from "./actions";

export type LoginLabels = {
  username: string;
  pin: string;
  submit: string;
  pending: string;
  errors: { invalid: string; wait: string; unavailable: string };
};

export function LoginForm({ labels }: { labels: LoginLabels }) {
  const [state, action, pending] = useActionState<LoginState, FormData>(signIn, {});
  const message = state.error
    ? labels.errors[state.error].replace("{seconds}", String(state.waitSeconds ?? ""))
    : null;

  return (
    <form action={action} className="flex flex-col gap-4">
      <label className="flex flex-col gap-1 text-sm font-medium">
        {labels.username}
        <input
          name="username"
          type="text"
          autoComplete="username"
          autoCapitalize="none"
          autoCorrect="off"
          required
          className="rounded-md border border-slate-300 bg-white px-3 py-3 text-base"
        />
      </label>
      <label className="flex flex-col gap-1 text-sm font-medium">
        {labels.pin}
        <input
          name="pin"
          type="password"
          inputMode="numeric"
          pattern="[0-9]*"
          autoComplete="current-password"
          required
          className="rounded-md border border-slate-300 bg-white px-3 py-3 text-base"
        />
      </label>
      {message ? (
        <p role="alert" className="text-sm text-danger">
          {message}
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
