"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useState, type FormEvent } from "react";
import { FormMessage } from "@/components/auth/FormMessage";
import { createClient } from "@/lib/supabase/client";
import { isSupabaseConfigured } from "@/lib/supabase/env";

export function LoginForm({ next, notice }: { next: string; notice?: string }) {
  const router = useRouter();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    setError(null);
    setBusy(true);
    const { error } = await createClient().auth.signInWithPassword({ email: email.trim(), password });
    if (error) {
      setError(/not confirmed/i.test(error.message) ? "Please confirm your email first: check your inbox for the confirmation link." : "Incorrect email or password.");
      setBusy(false);
      return;
    }
    router.replace(next);
    router.refresh();
  }

  return (
    <form onSubmit={onSubmit} className="space-y-4" noValidate>
      {notice && <FormMessage tone="error">{notice}</FormMessage>}
      <div>
        <label htmlFor="email" className="field-label">Email</label>
        <input id="email" type="email" autoComplete="email" required className="input" value={email} onChange={(e) => setEmail(e.target.value)} />
      </div>
      <div>
        <div className="flex items-baseline justify-between">
          <label htmlFor="password" className="field-label">Password</label>
          <Link href="/forgot-password" className="text-xs text-brand hover:underline">Forgot password?</Link>
        </div>
        <input id="password" type="password" autoComplete="current-password" required className="input" value={password} onChange={(e) => setPassword(e.target.value)} />
      </div>
      {error && <FormMessage tone="error">{error}</FormMessage>}
      <button type="submit" className="btn-primary w-full" disabled={busy || !isSupabaseConfigured || !email || !password}>{busy ? "Signing in…" : "Log in"}</button>
      <p className="text-center text-sm text-fg-muted">New here? <Link href={`/signup?next=${encodeURIComponent(next)}`} className="text-brand hover:underline">Create an account</Link></p>
    </form>
  );
}
