import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

Deno.serve(async (req) => {
  const cors = {
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  };
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const authHeader = req.headers.get("Authorization") || "";
    const url = Deno.env.get("SUPABASE_URL")!;
    const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

    const caller = createClient(url, anon, { global: { headers: { Authorization: authHeader } } });
    const { data: { user }, error: userError } = await caller.auth.getUser();
    if (userError || !user) throw new Error("CR login required");

    const admin = createClient(url, service);
    const { data: adminRow } = await admin.from("admin_users").select("user_id").eq("user_id", user.id).maybeSingle();
    if (!adminRow) throw new Error("CR admin only");

    const { request_id, password } = await req.json();
    if (!request_id || typeof password !== "string" || password.length < 8) throw new Error("Invalid request");

    const { data: resetRow, error: resetError } = await admin.from("password_reset_requests")
      .select("id,user_id,status").eq("id", request_id).eq("status", "pending").single();
    if (resetError || !resetRow) throw new Error("Pending request not found");

    const { error: updateError } = await admin.auth.admin.updateUserById(resetRow.user_id, { password });
    if (updateError) throw updateError;

    await admin.from("password_reset_requests").update({
      status: "completed", completed_at: new Date().toISOString(), completed_by: user.id
    }).eq("id", request_id);

    return new Response(JSON.stringify({ ok: true }), { headers: { ...cors, "Content-Type": "application/json" } });
  } catch (e) {
    return new Response(JSON.stringify({ error: e.message || "Request failed" }), {
      status: 400, headers: { ...cors, "Content-Type": "application/json" }
    });
  }
});
