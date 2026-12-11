import { EmptyState } from "@/components/states";
import { getMessages, defaultLocale } from "@/lib/i18n";

export default function NotFound() {
  return <EmptyState title={getMessages(defaultLocale).common.notFound} />;
}
