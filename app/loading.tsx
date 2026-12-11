import { LoadingState } from "@/components/states";
import { getMessages, defaultLocale } from "@/lib/i18n";

export default function Loading() {
  return <LoadingState title={getMessages(defaultLocale).common.loading} />;
}
