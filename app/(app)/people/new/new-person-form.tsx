"use client";

import { useActionState } from "react";
import { PendingButton } from "@/components/pending-button";
import { TempPinBox } from "@/components/temp-pin-box";
import { createPersonAction, type PinResult } from "../actions";

type Option = { id: string; name: string; checked?: boolean };

export type NewPersonLabels = {
  displayName: string;
  username: string;
  usernameHint: string;
  roles: string;
  departments: string;
  create: string;
  tempPin: string;
  tempPinNote: string;
  errors: { invalid: string; taken: string; forbidden: string; failed: string };
};

const input = "rounded-md border border-slate-300 bg-white px-3 py-3 text-base";

export function NewPersonForm({
  labels,
  roles,
  departments,
}: {
  labels: NewPersonLabels;
  roles: Option[];
  departments: Option[];
}) {
  const [state, action] = useActionState<PinResult, FormData>(createPersonAction, {});

  if (state.pin) {
    return <TempPinBox title={`${labels.tempPin} (${state.username})`} pin={state.pin} note={labels.tempPinNote} />;
  }

  return (
    <form action={action} className="flex flex-col gap-4">
      <label className="flex flex-col gap-1 text-sm font-medium">
        {labels.displayName}
        <input name="displayName" required maxLength={120} className={input} />
      </label>
      <label className="flex flex-col gap-1 text-sm font-medium">
        {labels.username}
        <input
          name="username"
          required
          autoCapitalize="none"
          autoCorrect="off"
          pattern="[A-Za-z0-9][A-Za-z0-9._\-]{1,38}"
          className={input}
        />
        <span className="text-xs font-normal text-muted">{labels.usernameHint}</span>
      </label>
      <fieldset>
        <legend className="mb-1 text-sm font-medium">{labels.roles}</legend>
        {roles.map((r) => (
          <label key={r.id} className="flex min-h-10 items-center gap-3">
            <input type="checkbox" name="roles" value={r.id} defaultChecked={r.checked} />
            {r.name}
          </label>
        ))}
      </fieldset>
      <fieldset>
        <legend className="mb-1 text-sm font-medium">{labels.departments}</legend>
        {departments.map((d) => (
          <label key={d.id} className="flex min-h-10 items-center gap-3">
            <input type="checkbox" name="departments" value={d.id} />
            {d.name}
          </label>
        ))}
      </fieldset>
      {state.error ? (
        <p role="alert" className="text-sm text-danger">
          {labels.errors[state.error]}
        </p>
      ) : null}
      <PendingButton className="rounded-md bg-brand px-4 py-3 font-medium text-brand-fg">{labels.create}</PendingButton>
    </form>
  );
}
