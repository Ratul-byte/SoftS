"use client";

import { Menu, X } from "lucide-react";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { useState } from "react";
import { useEffect } from "react";
import { AccountMenu } from "@/components/auth/AccountMenu";
import { Logo } from "@/components/shared/primitives";
import { cn } from "@/utils/cn";
import { createClient } from "@/lib/supabase/client";
import { isSupabaseConfigured } from "@/lib/supabase/env";

const LINKS = [
  { href: "/quest", label: "Quest" },
  { href: "/achievements", label: "Achievements" },
  { href: "/leaderboard", label: "Leaderboard" },
];

export function TopNavigation() {
  const path = usePathname();
  const [open, setOpen] = useState(false);
  const [isResearcher, setIsResearcher] = useState(false);

  useEffect(() => {
    if (!isSupabaseConfigured) return;
    const supabase = createClient();
    let active = true;

    async function load() {
      const { data: { user } } = await supabase.auth.getUser();
      if (!active) return;
      if (!user || user.is_anonymous) {
        setIsResearcher(false);
        return;
      }
      const allowed = user.email?.toLowerCase() === "triozentlab@gmail.com";
      if (!allowed) {
        setIsResearcher(false);
        return;
      }
      if (user.app_metadata?.role === "researcher") {
        if (active) setIsResearcher(true);
        return;
      }
      const { data } = await supabase
        .from("participants")
        .select("role")
        .eq("id", user.id)
        .maybeSingle();
      if (active) setIsResearcher(data?.role === "researcher");
    }

    load();
    const { data: sub } = supabase.auth.onAuthStateChange(() => setTimeout(load, 0));
    return () => {
      active = false;
      sub.subscription.unsubscribe();
    };
  }, []);

  const researcherLinks = isResearcher
    ? [...LINKS, { href: "/researcher", label: "Researcher view" }]
    : LINKS;
  return (
    <header className="sticky top-0 z-40 border-b border-line bg-ink-900/80 backdrop-blur-xl">
      <nav aria-label="Primary" className="mx-auto flex h-14 max-w-7xl items-center justify-between px-4 sm:px-6">
        <Link href="/" aria-label="AI Developer Quest home"><Logo /></Link>
        <div className="hidden items-center gap-1 md:flex">
          {LINKS.map((l) => (
            <Link key={l.href} href={l.href} aria-current={path === l.href ? "page" : undefined} className={cn("rounded-lg px-3 py-1.5 text-sm transition", path === l.href ? "bg-ink-600 text-fg" : "text-fg-muted hover:text-fg")}>{l.label}</Link>
          ))}
          <span className="mx-2 h-5 w-px bg-line" aria-hidden />
          {isResearcher && <Link href="/researcher" className="rounded-lg border border-warn/30 px-3 py-1.5 text-xs font-medium text-warn hover:bg-warn/10">Researcher view</Link>}
          <span className="mx-2 h-5 w-px bg-line" aria-hidden />
          <AccountMenu />
        </div>
        <button type="button" className="btn-quiet md:hidden" onClick={() => setOpen((v) => !v)} aria-expanded={open} aria-label="Toggle menu">
          {open ? <X className="h-5 w-5" /> : <Menu className="h-5 w-5" />}
        </button>
      </nav>
      {open && (
        <div className="border-t border-line bg-ink-900 px-4 py-3 md:hidden">
          {researcherLinks.map((l) => (
            <Link key={l.href} href={l.href} onClick={() => setOpen(false)} className="block rounded-lg px-3 py-2 text-sm text-fg-muted hover:bg-ink-700 hover:text-fg">{l.label}</Link>
          ))}
          <div className="mt-2 border-t border-line pt-3"><AccountMenu /></div>
        </div>
      )}
    </header>
  );
}
