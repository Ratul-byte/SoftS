import { AuthCard } from "@/components/auth/AuthCard";
import { SignUpForm } from "@/components/auth/SignUpForm";
import { safeNext } from "@/lib/auth/redirect";

export const metadata = { title: "Create account · AI Developer Quest" };

export default function SignUpPage({ searchParams }: { searchParams: { next?: string } }) {
  return (
    <AuthCard title="Create your account" subtitle="Your email is used only to sign in and for account messages. Your username is how you appear in the app.">
      <SignUpForm next={safeNext(searchParams.next)} />
    </AuthCard>
  );
}
