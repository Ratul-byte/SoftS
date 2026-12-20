import type { ReactNode } from "react";
import { MainLayout } from "@/components/layout/MainLayout";
import { isSupabaseConfigured } from "@/lib/supabase/env";

export function AuthCard({ title, subtitle, children }: { title: string; subtitle?: string; children: ReactNode }) {
  return (
    <MainLayout>
      <div className="mx-auto max-w-md animate-rise">
        <div className="panel p-6 sm:p-8">
          <p className="eyebrow">Account</p>
          <h1 className="mt-2 text-2xl font-semibold">{title}</h1>
          {subtitle && <p className="mt-2 text-sm leading-relaxed text-fg-muted">{subtitle}</p>}
          {!isSupabaseConfigured && (
            <p role="alert" className="mt-4 rounded-lg border border-warn/30 bg-warn/10 p-3 text-sm text-warn">
              Supabase is not configured. Set NEXT_PUBLIC_SUPABASE_URL and NEXT_PUBLIC_SUPABASE_ANON_KEY in .env.local, then restart the dev server.
            </p>
          )}
          <div className="mt-6">{children}</div>
        </div>
      </div>
    </MainLayout>
  );
}
