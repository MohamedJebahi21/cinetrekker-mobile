import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const authorization = req.headers.get("authorization");
  if (!supabaseUrl || !serviceRoleKey || !authorization?.startsWith("Bearer ")) {
    return json({ error: "Unauthorized" }, 401);
  }

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  const accessToken = authorization.slice("Bearer ".length).trim();
  const { data: authData, error: authError } = await admin.auth.getUser(accessToken);
  if (authError || !authData.user) return json({ error: "Unauthorized" }, 401);

  let payload: { action?: unknown; token?: unknown; previous_token?: unknown };
  try {
    payload = await req.json();
  } catch {
    return json({ error: "Invalid JSON body" }, 400);
  }

  const action = payload.action;
  const token = payload.token;
  const previousToken = payload.previous_token;
  if (action !== "register" && action !== "unregister") {
    return json({ error: "Unsupported action" }, 400);
  }
  if (typeof token !== "string" || token.length < 20 || token.length > 4096) {
    return json({ error: "Invalid FCM registration token" }, 400);
  }
  if (previousToken !== undefined &&
      (typeof previousToken !== "string" || previousToken.length > 4096)) {
    return json({ error: "Invalid previous FCM token" }, 400);
  }

  if (action === "unregister") {
    const { error } = await admin
      .from("device_push_tokens")
      .delete()
      .eq("user_id", authData.user.id)
      .eq("token", token);
    if (error) {
      console.error("FCM token removal failed", error.code);
      return json({ error: "Device registration could not be removed" }, 500);
    }
    return json({ ok: true });
  }

  if (typeof previousToken === "string" && previousToken.length >= 20 &&
      previousToken !== token) {
    const { error } = await admin
      .from("device_push_tokens")
      .delete()
      .eq("user_id", authData.user.id)
      .eq("token", previousToken);
    if (error) {
      console.error("Previous FCM token cleanup failed", error.code);
    }
  }

  const { error } = await admin.from("device_push_tokens").upsert(
    {
      user_id: authData.user.id,
      token,
      platform: "android",
      is_active: true,
      updated_at: new Date().toISOString(),
    },
    { onConflict: "token" },
  );
  if (error) {
    console.error("FCM token registration failed", error.code);
    return json({ error: "Device registration could not be saved" }, 500);
  }

  return json({ ok: true });
});
