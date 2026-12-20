"use client";

import { Activity, CheckCheck, Download, FlaskConical, ShieldAlert, Trophy, UserMinus, Users } from "lucide-react";
import { useEffect, useState } from "react";
import { MainLayout } from "@/components/layout/MainLayout";
import { BarList } from "@/components/researcher/BarList";
import { DemoBadge, LoadingState } from "@/components/shared/primitives";
import { ResearchStatCard } from "@/components/shared/ResearchStatCard";
import type { ResearchSummary } from "@/types/research";

export default function ResearcherPage() {
  const [data, setData] = useState<ResearchSummary | null>(null);
  const [error, setError] = useState<string | null>(null);
  useEffect(() => {
    fetch("/api/researcher/summary", { cache: "no-store" })
      .then(async (response) => {
        if (!response.ok) throw new Error("The researcher summary could not be loaded.");
        return response.json() as Promise<ResearchSummary>;
      })
      .then(setData)
      .catch((cause: Error) => setError(cause.message));
  }, []);
  return (
    <MainLayout wide>
      <div className="mb-6 flex flex-col gap-3 rounded-2xl border border-warn/30 bg-warn/10 p-4 sm:flex-row sm:items-center">
        <ShieldAlert className="h-6 w-6 shrink-0 text-warn" aria-hidden />
        <div className="flex-1">
          <p className="text-sm font-semibold text-warn">Researcher area</p>
          <p className="text-xs text-fg-muted">Restricted study data. This view is available only to the authorized researcher account.</p>
        </div>
        <DemoBadge>Live database</DemoBadge>
      </div>
      {error ? <p role="alert" className="panel p-6 text-sm text-bad">{error}</p> :
      !data ? <LoadingState label="Loading research summary" /> : (
        <div className="space-y-6 animate-rise">
          <h1 className="text-3xl font-semibold tracking-tight">Study overview</h1>
          <div className="grid grid-cols-2 gap-4 lg:grid-cols-4">
            <ResearchStatCard icon={Users} label="Total participants" value={data.totalParticipants} />
            <ResearchStatCard icon={Activity} label="Active sessions" value={data.activeSessions} />
            <ResearchStatCard icon={CheckCheck} label="Completed sessions" value={data.completedSessions} />
            <ResearchStatCard icon={UserMinus} label="Dropouts" value={data.dropouts} hint={`${Math.round((data.dropouts / data.totalParticipants) * 100)}% of participants`} />
          </div>
          <div className="grid gap-6 lg:grid-cols-2">
            <section className="panel p-6"><h2 className="mb-4 font-semibold">Task completion overview</h2><BarList items={data.taskCompletion} /></section>
            <section className="panel p-6">
              <h2 className="mb-4 font-semibold">Experimental condition summary</h2>
              <div className="overflow-x-auto"><table className="w-full text-left text-sm">
                <caption className="sr-only">Conditions (synthetic)</caption>
                <thead className="text-xs text-fg-faint"><tr><th scope="col" className="pb-2">Condition</th><th scope="col" className="pb-2 text-right">n</th><th scope="col" className="pb-2 text-right">Completion</th><th scope="col" className="pb-2 text-right">Runs</th><th scope="col" className="pb-2 text-right">Prompts</th></tr></thead>
                <tbody className="divide-y divide-line">{data.conditions.map((c) => <tr key={c.id}><td className="py-2.5 pr-3">{c.label}</td><td className="text-right tabular-nums">{c.n}</td><td className="text-right tabular-nums">{c.completion}%</td><td className="text-right tabular-nums">{c.avgTestRuns}</td><td className="text-right tabular-nums">{c.avgAiPrompts}</td></tr>)}</tbody>
              </table></div>
            </section>
          </div>
          <div className="grid gap-6 lg:grid-cols-2">
            <section className="panel p-6"><h2 className="mb-4 flex items-center gap-2 font-semibold"><FlaskConical className="h-4 w-4 text-brand" aria-hidden /> Test success statistics</h2>
              <div className="grid grid-cols-2 gap-3">
                <ResearchStatCard label="Avg test runs" value={data.testStats.avgRuns} />
                <ResearchStatCard label="Avg minutes" value={data.testStats.avgMinutes} />
                <ResearchStatCard label="First-run pass rate" value={`${data.testStats.firstRunPassRate}%`} />
                <ResearchStatCard label="Final pass rate" value={`${data.testStats.finalPassRate}%`} />
              </div></section>
            <section className="panel p-6"><h2 className="mb-4 font-semibold">AI interaction statistics</h2>
              <div className="grid grid-cols-2 gap-3">
                <ResearchStatCard label="Avg prompts" value={data.aiStats.avgPrompts} />
                <ResearchStatCard label="Used the assistant" value={data.aiStats.participantsUsingAi} hint="participants" />
                <ResearchStatCard label="Avg response time" value={`${data.aiStats.avgResponseSeconds}s`} />
                <ResearchStatCard label="Tested after AI reply" value={`${data.aiStats.verifiedAfterAi}%`} />
              </div></section>
          </div>
          <section className="panel p-6">
            <h2 className="mb-1 font-semibold">Management and export</h2>
            <p className="mb-4 text-xs text-fg-muted">Placeholders. These require a backend, which this prototype does not have.</p>
            <div className="flex flex-wrap gap-3">
              {[{ icon: Trophy, label: "Manage leaderboard" }, { icon: Download, label: "Export research data (CSV)" }].map(({ icon: Icon, label }) => (
                <button key={label} type="button" disabled aria-describedby="backend-note" className="btn-ghost"><Icon className="h-4 w-4" aria-hidden /> {label}</button>
              ))}
            </div>
            <p id="backend-note" className="mt-3 text-xs text-fg-faint">Disabled: available once a backend and researcher authentication are connected.</p>
          </section>
        </div>
      )}
    </MainLayout>
  );
}
