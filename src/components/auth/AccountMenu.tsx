"use client";

import { LogOut, User } from "lucide-react";
import Link from "next/link";
import { useEffect, useState } from "react";
import { useQuest } from "@/hooks/use-quest";
import { createClient } from "@/lib/supabase/client";
import { isSupabaseConfigured } from "@/lib/supabase/env";

type Account = { loading: boolean; username: string | null };

/** Shows the signed-in username with a sign-out button, or log in / sign up links. */
export function AccountMenu() {
  const { resetDemo } = useQuest();
  const [account, setAccount] = useState<Account>({ loading: true, username: null });

  useEffect(() => {
    if (!isSupabaseConfigured) {
      setAccount({ loading: false, username: null });
      return;
    }
    const supabase = createClient();
    let active = true;

    async function load() {
      const { data: { user } } = await supabase.auth.getUser();
      if (!active) return;
      if (!user || user.is_anonymous) return setAccount({ loading: false, username: null });
      const { data } = await supabase.from("participants").select("username").eq("id", user.id).maybeSingle();
      if (active) setAccount({ loading: false, username: data?.username ?? user.email ?? "Account" });
    }

    load();
    // Avoid calling Supabase synchronously inside the auth callback.
    const { data: sub } = supabase.auth.onAuthStateChange(() => { setTimeout(load, 0); });
    return () => { active = false; sub.subscription.unsubscribe(); };
  }, []);

  async function signOut() {
    resetDemo(); // do not leave the previous participant's demo state in this tab
    await fetch("/auth/signout", { method: "POST" });
    window.location.assign("/");
  }

  if (account.loading) return null;
  if (!account.username) {
    if (!isSupabaseConfigured) return null;
    return (
      <div className="flex items-center gap-2">
        <Link href="/login" className="btn-quiet">Log in</Link>
        <Link href="/signup" className="btn-primary px-3 py-1.5">Sign up</Link>
      </div>
    );
  }
  return (
    <div className="flex items-center gap-2">
      <span className="chip" title="Signed-in username"><User className="h-3.5 w-3.5" aria-hidden /> {account.username}</span>
      <button type="button" onClick={signOut} className="btn-quiet" aria-label="Sign out"><LogOut className="h-4 w-4" aria-hidden /> Sign out</button>
    </div>
  );
}
