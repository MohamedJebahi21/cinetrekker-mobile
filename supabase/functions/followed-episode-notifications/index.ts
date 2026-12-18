import { createClient } from "npm:@supabase/supabase-js@2";

type FollowedShow = {
  user_id: string;
  show_id: number;
  show_name: string;
};

type Episode = {
  id?: number;
  name?: string;
  season_number?: number;
  episode_number?: number;
  air_date?: string | null;
};

type EpisodeNotification = {
  id: string;
  user_id: string;
  show_id: number;
  event_key: string;
  title: string;
  body: string;
};

type DeviceToken = {
  id: string;
  user_id: string;
  token: string;
};

type FirebaseServiceAccount = {
  project_id: string;
  client_email: string;
  private_key: string;
};

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-cron-secret",
};
const googleTokenUrl = "https://oauth2.googleapis.com/token";
const firebaseMessagingScope = "https://www.googleapis.com/auth/firebase.messaging";
const notificationWindowMs = 72 * 60 * 60 * 1000;

let cachedGoogleToken: { value: string; expiresAt: number } | null = null;

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function isAuthorized(req: Request): boolean {
  const expected = Deno.env.get("NOTIFICATION_DELIVERY_CRON_SECRET");
  const provided = req.headers.get("x-cron-secret");
  if (!expected || !provided || expected.length !== provided.length) return false;

  let difference = 0;
  for (let index = 0; index < expected.length; index++) {
    difference |= expected.charCodeAt(index) ^ provided.charCodeAt(index);
  }
  return difference === 0;
}

function base64Url(value: string | Uint8Array): string {
  const bytes = typeof value === "string" ? new TextEncoder().encode(value) : value;
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function pemToBytes(pem: string): Uint8Array {
  const base64 = pem
    .replace(/\\n/g, "\n")
    .replace(/-----BEGIN PRIVATE KEY-----/g, "")
    .replace(/-----END PRIVATE KEY-----/g, "")
    .replace(/\s/g, "");
  const binary = atob(base64);
  return Uint8Array.from(binary, (character) => character.charCodeAt(0));
}

async function getFirebaseAccessToken(account: FirebaseServiceAccount): Promise<string> {
  if (cachedGoogleToken && cachedGoogleToken.expiresAt > Date.now() + 60_000) {
    return cachedGoogleToken.value;
  }

  const issuedAt = Math.floor(Date.now() / 1000);
  const unsignedToken = `${base64Url(JSON.stringify({ alg: "RS256", typ: "JWT" }))}.${base64Url(JSON.stringify({
    iss: account.client_email,
    scope: firebaseMessagingScope,
    aud: googleTokenUrl,
    iat: issuedAt,
    exp: issuedAt + 3600,
  }))}`;
  const signingKey = await crypto.subtle.importKey(
    "pkcs8",
    pemToBytes(account.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    signingKey,
    new TextEncoder().encode(unsignedToken),
  );
  const assertion = `${unsignedToken}.${base64Url(new Uint8Array(signature))}`;
  const response = await fetch(googleTokenUrl, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!response.ok) {
    throw new Error(`Google OAuth token exchange failed (${response.status})`);
  }
  const payload = await response.json();
  if (typeof payload.access_token !== "string") {
    throw new Error("Google OAuth response did not contain an access token");
  }
  cachedGoogleToken = {
    value: payload.access_token,
    expiresAt: Date.now() + Number(payload.expires_in ?? 3600) * 1000,
  };
  return cachedGoogleToken.value;
}

async function sendFcmMessage(
  account: FirebaseServiceAccount,
  accessToken: string,
  token: string,
  notification: EpisodeNotification,
): Promise<{ ok: boolean; invalidToken: boolean; detail?: string }> {
  const response = await fetch(
    `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(account.project_id)}/messages:send`,
    {
      method: "POST",
      headers: {
        "Authorization": `Bearer ${accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        message: {
          token,
          notification: { title: notification.title, body: notification.body },
          data: {
            route: `/tv/${notification.show_id}`,
            show_id: String(notification.show_id),
            notification_id: notification.id,
          },
          android: {
            priority: "HIGH",
            notification: {
              channel_id: "episode_releases",
              tag: notification.event_key,
            },
          },
        },
      }),
    },
  );
  if (response.ok) return { ok: true, invalidToken: false };

  let detail = `FCM returned ${response.status}`;
  let invalidToken = response.status === 404 || response.status === 410;
  try {
    const body = await response.json();
    const fcmCode = body?.error?.details?.find(
      (entry: { errorCode?: string }) => typeof entry?.errorCode === "string",
    )?.errorCode;
    if (fcmCode === "UNREGISTERED") {
      invalidToken = true;
    }
    if (typeof body?.error?.status === "string") detail = body.error.status;
  } catch {
    // Keep only the HTTP status; response content may contain token details.
  }
  return { ok: false, invalidToken, detail };
}

async function sendOnce(
  supabase: ReturnType<typeof createClient>,
  account: FirebaseServiceAccount,
  accessToken: string,
  notification: EpisodeNotification,
  device: DeviceToken,
) {
  const { error: insertError } = await supabase
    .from("device_notification_deliveries")
    .insert({
      user_id: device.user_id,
      notification_id: notification.id,
      device_push_token_id: device.id,
      status: "queued",
      attempted_at: new Date().toISOString(),
    });

  if (insertError && insertError.code !== "23505") throw insertError;
  if (insertError?.code === "23505") {
    const { data: prior, error: priorError } = await supabase
      .from("device_notification_deliveries")
      .select("id,status,attempted_at")
      .eq("notification_id", notification.id)
      .eq("device_push_token_id", device.id)
      .maybeSingle();
    if (priorError) throw priorError;
    if (!prior || prior.status === "sent") return "skipped";
    const recentAttempt = Date.now() - Date.parse(prior.attempted_at) < 10 * 60 * 1000;
    if (prior.status === "queued" && recentAttempt) return "skipped";
    const { error: retryError } = await supabase
      .from("device_notification_deliveries")
      .update({ status: "queued", attempted_at: new Date().toISOString(), failure_detail: null })
      .eq("id", prior.id);
    if (retryError) throw retryError;
  }

  const result = await sendFcmMessage(account, accessToken, device.token, notification);
  if (result.invalidToken) {
    const { error } = await supabase
      .from("device_push_tokens")
      .update({ is_active: false, updated_at: new Date().toISOString() })
      .eq("id", device.id);
    if (error) throw error;
  }
  const { error: deliveryError } = await supabase
    .from("device_notification_deliveries")
    .update({
      status: result.ok ? "sent" : "failed",
      delivered_at: result.ok ? new Date().toISOString() : null,
      failure_detail: result.ok ? null : result.detail?.slice(0, 300),
    })
    .eq("notification_id", notification.id)
    .eq("device_push_token_id", device.id);
  if (deliveryError) throw deliveryError;
  return result.ok ? "sent" : "failed";
}

async function notifyUsersForEpisode(
  supabase: ReturnType<typeof createClient>,
  account: FirebaseServiceAccount,
  accessToken: string,
  follows: FollowedShow[],
  episode: Episode,
) {
  if (!episode.id || !episode.air_date) return { inserted: 0, sent: 0, failed: 0 };
  const airDate = Date.parse(`${episode.air_date}T00:00:00Z`);
  const now = Date.now();
  if (!Number.isFinite(airDate) || airDate > now || now - airDate > notificationWindowMs) {
    return { inserted: 0, sent: 0, failed: 0 };
  }

  let inserted = 0;
  let sent = 0;
  let failed = 0;
  for (const follow of follows) {
    const eventKey = `episode:${follow.show_id}:${episode.id}`;
    const episodeName = episode.name?.trim();
    const body = episodeName
      ? `${follow.show_name}: ${episodeName} is available.`
      : `A new episode of ${follow.show_name} is available.`;
    const { error: notificationError } = await supabase
      .from("notifications")
      .upsert(
        {
          user_id: follow.user_id,
          movie_id: `tv-${follow.show_id}`,
          type: "new_episode",
          message: body,
          event_key: eventKey,
        },
        { onConflict: "user_id,event_key", ignoreDuplicates: true },
      );
    if (notificationError) throw notificationError;

    const { data: row, error: rowError } = await supabase
      .from("notifications")
      .select("id")
      .eq("user_id", follow.user_id)
      .eq("event_key", eventKey)
      .maybeSingle();
    if (rowError) throw rowError;
    if (!row) continue;
    inserted++;

    const notification: EpisodeNotification = {
      id: row.id,
      user_id: follow.user_id,
      show_id: follow.show_id,
      event_key: eventKey,
      title: "New episode available",
      body,
    };
    const { data: devices, error: deviceError } = await supabase
      .from("device_push_tokens")
      .select("id,user_id,token")
      .eq("user_id", follow.user_id)
      .eq("is_active", true);
    if (deviceError) throw deviceError;

    for (const device of (devices ?? []) as DeviceToken[]) {
      const result = await sendOnce(supabase, account, accessToken, notification, device);
      if (result === "sent") sent++;
      if (result === "failed") failed++;
    }
  }
  return { inserted, sent, failed };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  if (!isAuthorized(req)) return json({ error: "Unauthorized" }, 401);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const tmdbApiKey = Deno.env.get("TMDB_API_KEY");
  const firebaseJson = Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON");
  if (!supabaseUrl || !serviceRoleKey || !tmdbApiKey || !firebaseJson) {
    return json({ error: "Episode push delivery is not configured" }, 503);
  }

  let account: FirebaseServiceAccount;
  try {
    account = JSON.parse(firebaseJson);
    if (!account.project_id || !account.client_email || !account.private_key) {
      return json({ error: "Firebase service account is incomplete" }, 503);
    }
  } catch {
    return json({ error: "Firebase service account is invalid" }, 503);
  }

  try {
    const supabase = createClient(supabaseUrl, serviceRoleKey);
    const accessToken = await getFirebaseAccessToken(account);
    const { data: follows, error: followsError } = await supabase
      .from("followed_shows")
      .select("user_id,show_id,show_name");
    if (followsError) throw followsError;

    const showsById = new Map<number, FollowedShow[]>();
    for (const follow of (follows ?? []) as FollowedShow[]) {
      if (!showsById.has(follow.show_id)) showsById.set(follow.show_id, []);
      showsById.get(follow.show_id)!.push(follow);
    }

    let showsChecked = 0;
    let notificationsCreated = 0;
    let notificationsSent = 0;
    let deliveriesFailed = 0;
    const shows = [...showsById.entries()];
    for (let index = 0; index < shows.length; index += 5) {
      const batch = shows.slice(index, index + 5);
      const results = await Promise.all(batch.map(async ([showId, showFollows]) => {
        try {
          const response = await fetch(
            `https://api.themoviedb.org/3/tv/${showId}?api_key=${encodeURIComponent(tmdbApiKey)}`,
          );
          if (!response.ok) throw new Error(`TMDB returned ${response.status}`);
          const details = await response.json();
          const episode = details.last_episode_to_air as Episode | undefined;
          if (!episode) return { checked: true, inserted: 0, sent: 0, failed: 0 };
          const result = await notifyUsersForEpisode(
            supabase,
            account,
            accessToken,
            showFollows,
            episode,
          );
          return { checked: true, ...result };
        } catch (error) {
          console.error("Episode check failed", showId, error instanceof Error ? error.message : "unknown error");
          return { checked: false, inserted: 0, sent: 0, failed: 0 };
        }
      }));
      for (const result of results) {
        if (result.checked) showsChecked++;
        notificationsCreated += result.inserted;
        notificationsSent += result.sent;
        deliveriesFailed += result.failed;
      }
    }

    return json({
      ok: true,
      showsChecked,
      notificationsCreated,
      notificationsSent,
      deliveriesFailed,
      checkedAt: new Date().toISOString(),
    });
  } catch (error) {
    console.error("Followed episode notification worker failed", error);
    return json({ error: "Episode notification worker failed" }, 500);
  }
});
