"use client";

import Link from "next/link";
import { useState, type FormEvent } from "react";
import { FormMessage } from "@/components/auth/FormMessage";
import { createClient } from "@/lib/supabase/client";
import { isSupabaseConfigured } from "@/lib/supabase/env";

export function ForgotPasswordForm() {
  const [email, setEmail] = useState("");
  const [done, setDone] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    setError(null);
    setBusy(true);
    const { error } = await createClient().auth.resetPasswordForEmail(email.trim(), {
      redirectTo: `${window.location.origin}/auth/callback?next=${encodeURIComponent("/reset-password")}`,
    });
    setBusy(false);
    if (error) return setError(error.message);
    setDone(true); // Same message whether or not the address has an account.
  }

  if (done) {
    return <FormMessage tone="ok">If an account exists for that email, a reset link is on its way.</FormMessage>;
  }
  return (
    <form onSubmit={onSubmit} className="space-y-4" noValidate>
      <div>
        <label htmlFor="email" className="field-label">Email</label>
        <input id="email" type="email" autoComplete="email" required className="input" value={email} onChange={(e) => setEmail(e.target.value)} />
      </div>
      {error && <FormMessage tone="error">{error}</FormMessage>}
      <button type="submit" className="btn-primary w-full" disabled={busy || !isSupabaseConfigured || !email}>{busy ? "Sending…" : "Send reset link"}</button>
      <p className="text-center text-sm"><Link href="/login" className="text-brand hover:underline">Back to log in</Link></p>
    </form>
  );
}
