// =============================================================================
// Supabase Edge Function: task-notifications
// Triggered by Supabase Database Webhook on `public.tasks` (INSERT & UPDATE)
//
// Handles 2 Push (FCM) notification types from PRD:
//   1. "Ditugaskan ke Anda" — when assignee_id changes to a user (excluding actor)
//   2. "Tugas tim diubah"   — when title, due_at, or status changes in a project
//                             workspace (throttled max 1 notif / task / 10 mins)
//
// Required Secrets (set via `supabase secrets set`):
//   - SUPABASE_URL
//   - SUPABASE_SERVICE_ROLE_KEY
//   - FIREBASE_SERVICE_ACCOUNT_JSON (stringified Firebase service account JSON)
//   - WEBHOOK_SECRET (optional shared header `x-webhook-secret` for verification)
// =============================================================================

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

interface TaskRecord {
  id: string;
  workspace_id: string;
  title: string;
  status: string;
  assignee_id: string | null;
  created_by: string;
  updated_by: string | null;
  due_at: string | null;
  deleted_at: string | null;
}

interface WebhookPayload {
  type: "INSERT" | "UPDATE" | "DELETE";
  table: string;
  record: TaskRecord;
  old_record: TaskRecord | null;
}

const THROTTLE_WINDOW_MS = 10 * 60 * 1000; // 10 minutes

// --- Google OAuth2 Access Token for FCM HTTP v1 API ---
async function getFcmAccessToken(serviceAccount: {
  client_email: string;
  private_key: string;
}): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = btoa(JSON.stringify({ alg: "RS256", typ: "JWT" }))
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");
  const claim = btoa(
    JSON.stringify({
      iss: serviceAccount.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      exp: now + 3600,
      iat: now,
    })
  )
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");

  const pemContents = serviceAccount.private_key
    .replace("-----BEGIN PRIVATE KEY-----", "")
    .replace("-----END PRIVATE KEY-----", "")
    .replace(/\s+/g, "");
  const binaryDer = Uint8Array.from(atob(pemContents), (c) => c.charCodeAt(0));

  const cryptoKey = await crypto.subtle.importKey(
    "pkcs8",
    binaryDer.buffer,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"]
  );

  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    cryptoKey,
    new TextEncoder().encode(`${header}.${claim}`)
  );

  const encodedSig = btoa(String.fromCharCode(...new Uint8Array(signature)))
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");

  const jwt = `${header}.${claim}.${encodedSig}`;

  const tokenRes = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });

  if (!tokenRes.ok) {
    throw new Error(`FCM OAuth token error: ${await tokenRes.text()}`);
  }
  const { access_token } = await tokenRes.json();
  return access_token;
}

async function sendFcmMessage(
  projectId: string,
  accessToken: string,
  token: string,
  title: string,
  body: string,
  data: Record<string, string>
): Promise<"ok" | "unregistered" | "error"> {
  const res = await fetch(
    `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        message: {
          token,
          notification: { title, body },
          data,
        },
      }),
    }
  );

  if (res.ok) return "ok";
  const errText = await res.text();
  if (errText.includes("UNREGISTERED") || errText.includes("NOT_FOUND")) {
    return "unregistered";
  }
  console.error("FCM send failed:", errText);
  return "error";
}

Deno.serve(async (req) => {
  try {
    const webhookSecret = Deno.env.get("WEBHOOK_SECRET");
    if (webhookSecret && req.headers.get("x-webhook-secret") !== webhookSecret) {
      return new Response("Unauthorized", { status: 401 });
    }

    const payload: WebhookPayload = await req.json();
    const record = payload.record;
    const oldRecord = payload.old_record;

    // Ignore soft-deleted tasks or delete events
    if (!record || record.deleted_at) {
      return new Response(JSON.stringify({ skipped: "deleted" }), { status: 200 });
    }

    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
    );

    // Only send team push notifications for Project Workspaces
    const { data: workspace } = await supabase
      .from("workspaces")
      .select("id, name, type")
      .eq("id", record.workspace_id)
      .single();

    if (!workspace || workspace.type !== "project") {
      return new Response(JSON.stringify({ skipped: "personal_workspace" }), {
        status: 200,
      });
    }

    const actorId = record.updated_by ?? record.created_by;
    const notifications: Array<{
      userId: string;
      notifType: "assigned" | "task_updated";
      title: string;
      body: string;
    }> = [];

    // 1. Check "Ditugaskan ke Anda"
    const assigneeChanged =
      record.assignee_id &&
      record.assignee_id !== oldRecord?.assignee_id &&
      record.assignee_id !== actorId;

    if (assigneeChanged && record.assignee_id) {
      notifications.push({
        userId: record.assignee_id,
        notifType: "assigned",
        title: `Ditugaskan ke Anda • ${workspace.name}`,
        body: record.title,
      });
    }

    // 2. Check "Tugas tim diubah" (title, due_at, or status changed)
    const significantChange =
      payload.type === "UPDATE" &&
      oldRecord &&
      (record.title !== oldRecord.title ||
        record.due_at !== oldRecord.due_at ||
        record.status !== oldRecord.status);

    if (significantChange) {
      const { data: members } = await supabase
        .from("workspace_members")
        .select("user_id")
        .eq("workspace_id", record.workspace_id);

      const nowMs = Date.now();
      for (const m of members ?? []) {
        // Never notify the actor, and skip if already receiving an "assigned" notif
        if (m.user_id === actorId) continue;
        if (assigneeChanged && m.user_id === record.assignee_id) continue;

        // Enforce 10-minute throttle per task per recipient
        const { data: throttle } = await supabase
          .from("task_notification_throttle")
          .select("last_sent_at")
          .eq("task_id", record.id)
          .eq("recipient_id", m.user_id)
          .eq("notif_type", "task_updated")
          .maybeSingle();

        if (
          throttle &&
          nowMs - new Date(throttle.last_sent_at).getTime() < THROTTLE_WINDOW_MS
        ) {
          continue;
        }

        notifications.push({
          userId: m.user_id,
          notifType: "task_updated",
          title: `Tugas diperbarui • ${workspace.name}`,
          body: record.title,
        });
      }
    }

    if (notifications.length === 0) {
      return new Response(JSON.stringify({ sent: 0 }), { status: 200 });
    }

    const saJson = Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON");
    if (!saJson) {
      console.warn("FIREBASE_SERVICE_ACCOUNT_JSON is not configured.");
      return new Response(
        JSON.stringify({ queued: notifications.length, warning: "FCM not configured" }),
        { status: 200 }
      );
    }

    const serviceAccount = JSON.parse(saJson);
    const accessToken = await getFcmAccessToken(serviceAccount);
    const recipientIds = [...new Set(notifications.map((n) => n.userId))];

    const { data: tokens } = await supabase
      .from("device_tokens")
      .select("id, user_id, fcm_token")
      .in("user_id", recipientIds);

    let sentCount = 0;
    const staleTokenIds: string[] = [];

    for (const notif of notifications) {
      const userTokens = (tokens ?? []).filter((t) => t.user_id === notif.userId);
      let delivered = false;

      for (const t of userTokens) {
        const result = await sendFcmMessage(
          serviceAccount.project_id,
          accessToken,
          t.fcm_token,
          notif.title,
          notif.body,
          {
            type: notif.notifType,
            task_id: record.id,
            workspace_id: record.workspace_id,
          }
        );
        if (result === "ok") {
          delivered = true;
          sentCount++;
        } else if (result === "unregistered") {
          staleTokenIds.push(t.id);
        }
      }

      if (delivered && notif.notifType === "task_updated") {
        await supabase.from("task_notification_throttle").upsert({
          task_id: record.id,
          recipient_id: notif.userId,
          notif_type: "task_updated",
          last_sent_at: new Date().toISOString(),
        });
      }
    }

    // Clean up expired FCM tokens
    if (staleTokenIds.length > 0) {
      await supabase.from("device_tokens").delete().in("id", staleTokenIds);
    }

    return new Response(JSON.stringify({ sent: sentCount }), {
      headers: { "Content-Type": "application/json" },
      status: 200,
    });
  } catch (err) {
    console.error("task-notifications error:", err);
    return new Response(JSON.stringify({ error: String(err) }), { status: 500 });
  }
});
