import { AuthCard } from "@/components/auth/AuthCard";
import { LoginForm } from "@/components/auth/LoginForm";
import { safeNext } from "@/lib/auth/redirect";

export const metadata = { title: "Log in · AI Developer Quest" };

export default function LoginPage({ searchParams }: { searchParams: { next?: string; error?: string } }) {
  const notice = searchParams.error === "confirmation_failed"
    ? "That link is invalid or has expired. Log in, or request a new link."
    : undefined;
  return (
    <AuthCard title="Log in" subtitle="Use the email address you registered with.">
      <LoginForm next={safeNext(searchParams.next)} notice={notice} />
    </AuthCard>
  );
}
