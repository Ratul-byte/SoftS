"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useState, type FormEvent } from "react";
import { FormMessage } from "@/components/auth/FormMessage";
import { MIN_PASSWORD_LENGTH, USERNAME_HELP, validateUsername } from "@/lib/auth/username";
import { createClient } from "@/lib/supabase/client";
import { isSupabaseConfigured } from "@/lib/supabase/env";

export function SignUpForm({ next }: { next: string }) {
  const router = useRouter();
  const [email, setEmail] = useState("");
  const [username, setUsername] = useState("");
  const [password, setPassword] = useState("");
  const [confirm, setConfirm] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [sentTo, setSentTo] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    setError(null);
    const usernameError = validateUsername(username);
    if (usernameError) return setError(usernameError);
    if (password.length < MIN_PASSWORD_LENGTH) return setError(`Password must be at least ${MIN_PASSWORD_LENGTH} characters.`);
    if (password !== confirm) return setError("Passwords do not match.");

    setBusy(true);
    const supabase = createClient();

    // Friendly pre-check. The database unique index is still the real guarantee.
    const { data: available, error: checkError } = await supabase.rpc("is_username_available", { p_username: username });
    if (checkError) {
      setError("Could not check the username. Please try again.");
      return setBusy(false);
    }
    if (!available) {
      setError("That username is taken or reserved. Please choose another.");
      return setBusy(false);
    }

    const { data, error } = await supabase.auth.signUp({
      email: email.trim(),
      password,
      options: {
        data: { username },
        emailRedirectTo: `${window.location.origin}/auth/callback?next=${encodeURIComponent(next)}`,
      },
    });
    if (error) {
      // The sign-up trigger raises a database error when a username was claimed a moment ago.
      setError(/database error/i.test(error.message) ? "That username was just taken. Please choose another." : error.message);
      return setBusy(false);
    }
    if (data.session) {
      // Email confirmation is switched off in Supabase: the user is already signed in.
      router.replace(next);
      router.refresh();
      return;
    }
    setSentTo(email.trim());
    setBusy(false);
  }

  if (sentTo) {
    return (
      <div className="space-y-4">
        <FormMessage tone="ok">We sent a confirmation link to {sentTo}. Open it to activate your account, then log in.</FormMessage>
        <p className="text-sm text-fg-muted">Nothing arrived? Check your spam folder, or try again in a few minutes.</p>
        <Link href={`/login?next=${encodeURIComponent(next)}`} className="btn-ghost w-full">Go to log in</Link>
      </div>
    );
  }

  return (
    <form onSubmit={onSubmit} className="space-y-4" noValidate>
      <div>
        <label htmlFor="email" className="field-label">Email</label>
        <input id="email" type="email" autoComplete="email" required className="input" value={email} onChange={(e) => setEmail(e.target.value)} />
      </div>
      <div>
        <label htmlFor="username" className="field-label">Username</label>
        <input id="username" type="text" autoComplete="username" required maxLength={20} aria-describedby="username-help" className="input" value={username} onChange={(e) => setUsername(e.target.value)} />
        <p id="username-help" className="mt-1 text-xs text-fg-faint">{USERNAME_HELP} Must be unique. Choose a name that does not reveal your real identity.</p>
      </div>
      <div>
        <label htmlFor="password" className="field-label">Password</label>
        <input id="password" type="password" autoComplete="new-password" required minLength={MIN_PASSWORD_LENGTH} className="input" value={password} onChange={(e) => setPassword(e.target.value)} />
        <p className="mt-1 text-xs text-fg-faint">At least {MIN_PASSWORD_LENGTH} characters.</p>
      </div>
      <div>
        <label htmlFor="confirm" className="field-label">Confirm password</label>
        <input id="confirm" type="password" autoComplete="new-password" required className="input" value={confirm} onChange={(e) => setConfirm(e.target.value)} />
      </div>
      {error && <FormMessage tone="error">{error}</FormMessage>}
      <button type="submit" className="btn-primary w-full" disabled={busy || !isSupabaseConfigured || !email || !username || !password || !confirm}>{busy ? "Creating account…" : "Create account"}</button>
      <p className="text-center text-sm text-fg-muted">Already registered? <Link href={`/login?next=${encodeURIComponent(next)}`} className="text-brand hover:underline">Log in</Link></p>
    </form>
  );
}
