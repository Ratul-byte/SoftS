import { NextResponse } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { createClient } from "@/lib/supabase/server";

export async function GET() {
  const signedIn = createClient();
  const { data: { user } } = await signedIn.auth.getUser();

  if (!user || user.is_anonymous || user.email?.toLowerCase() !== "triozentlab@gmail.com") {
    return NextResponse.json({ error: "Forbidden" }, { status: 403 });
  }

  const admin = createAdminClient();
  if (user.app_metadata?.role !== "researcher") {
    const { data: participant } = await admin
      .from("participants")
      .select("role")
      .eq("id", user.id)
      .maybeSingle();
    if (participant?.role !== "researcher") {
      return NextResponse.json({ error: "Forbidden" }, { status: 403 });
    }
  }

  const [participants, sessions, tasks, conditions] = await Promise.all([
    admin.from("participants").select("id", { count: "exact", head: true }),
    admin.from("study_sessions").select("id, task_id, condition_id, session_status", { count: "exact" }),
    admin.from("tasks").select("id, title"),
    admin.from("conditions").select("id, label"),
  ]);

  const allSessions = sessions.data ?? [];
  const activeSessions = allSessions.filter((s) => s.session_status === "active" || s.session_status === "paused").length;
  const completedSessions = allSessions.filter((s) => s.session_status === "completed").length;
  const dropouts = allSessions.filter((s) => s.session_status === "abandoned").length;

  const taskRows = tasks.data ?? [];
  const taskCompletion = taskRows.map((task) => {
    const matching = allSessions.filter((s) => s.task_id === task.id);
    const completed = matching.filter((s) => s.session_status === "completed").length;
    return {
      label: task.title,
      value: matching.length === 0 ? 0 : Math.round((completed / matching.length) * 100),
    };
  });

  const conditionRows = conditions.data ?? [];
  const conditionSummary = conditionRows.map((condition) => {
    const matching = allSessions.filter((s) => s.condition_id === condition.id);
    const completed = matching.filter((s) => s.session_status === "completed").length;
    return {
      id: condition.id,
      label: condition.label,
      n: matching.length,
      completion: matching.length === 0 ? 0 : Math.round((completed / matching.length) * 100),
      avgTestRuns: 0,
      avgAiPrompts: 0,
    };
  });

  return NextResponse.json({
    totalParticipants: participants.count ?? 0,
    activeSessions,
    completedSessions,
    dropouts,
    taskCompletion,
    conditions: conditionSummary,
    testStats: { avgRuns: 0, firstRunPassRate: 0, finalPassRate: 0, avgMinutes: 0 },
    aiStats: { avgPrompts: 0, participantsUsingAi: 0, avgResponseSeconds: 0, verifiedAfterAi: 0 },
  });
}
