import type { ReactNode } from "react";

export function FormMessage({ tone, children }: { tone: "error" | "ok"; children: ReactNode }) {
  return (
    <p role={tone === "error" ? "alert" : "status"} className={tone === "error" ? "rounded-lg border border-bad/30 bg-bad/10 p-3 text-sm text-bad" : "rounded-lg border border-ok/30 bg-ok/10 p-3 text-sm text-ok"}>
      {children}
    </p>
  );
}
