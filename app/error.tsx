"use client";

import { ErrorState } from "@/components/states";
import { getMessages, defaultLocale } from "@/lib/i18n";

export default function ErrorPage({ reset }: { error: Error; reset: () => void }) {
  const t = getMessages(defaultLocale).common;
  return (
    <ErrorState
      title={t.error}
      action={
        <button
          type="button"
          onClick={reset}
          className="mt-4 rounded-md bg-brand px-4 py-2 text-brand-fg"
        >
          {t.retry}
        </button>
      }
    />
  );
}
