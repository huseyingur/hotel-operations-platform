"use client";

import { useActionState } from "react";
import { PendingButton } from "@/components/pending-button";
import { TempPinBox } from "@/components/temp-pin-box";
import { resetPinAction, type PinResult } from "../actions";

export function ResetPinForm({
  memberId,
  labels,
}: {
  memberId: string;
  labels: { resetPin: string; tempPin: string; tempPinNote: string; errors: { invalid: string; taken: string; forbidden: string; failed: string } };
}) {
  const [state, action] = useActionState<PinResult, FormData>(resetPinAction, {});
  return (
    <div className="flex flex-col gap-3">
      <form action={action}>
        <input type="hidden" name="memberId" value={memberId} />
        <PendingButton className="rounded-md border border-slate-300 bg-white px-4 py-3">{labels.resetPin}</PendingButton>
      </form>
      {state.error ? (
        <p role="alert" className="text-sm text-danger">
          {labels.errors[state.error]}
        </p>
      ) : null}
      {state.pin ? <TempPinBox title={labels.tempPin} pin={state.pin} note={labels.tempPinNote} /> : null}
    </div>
  );
}
