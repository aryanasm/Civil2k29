
import { createClient } from "npm:@supabase/supabase-js@2";
import webpush from "npm:web-push@3.6.7";

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const secret = req.headers.get("x-push-secret");
  if (!secret || secret !== Deno.env.get("PUSH_WEBHOOK_SECRET")) return new Response("Unauthorized", { status: 401 });

  const payload = await req.json();
  const record = payload.record ?? payload;
  const title = `${record.type === "Urgent" ? "🚨 " : "📢 "}${record.title || "Civil 2K29 Update"}`;
  const body = record.body || "Open the hub for details.";

  webpush.setVapidDetails(
    "mailto:" + Deno.env.get("VAPID_EMAIL"),
    Deno.env.get("VAPID_PUBLIC_KEY")!,
    Deno.env.get("VAPID_PRIVATE_KEY")!
  );

  const supabase = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { data: subs, error } = await supabase.from("push_subscriptions").select("*");
  if (error) return new Response(error.message, { status: 500 });

  let sent=0, removed=0;
  await Promise.all((subs || []).map(async (s:any) => {
    try {
      await webpush.sendNotification({ endpoint:s.endpoint, keys:{ p256dh:s.p256dh, auth:s.auth } },
        JSON.stringify({ title, body, url:"/", tag:"news-"+(record.id || Date.now()) }));
      sent++;
    } catch (e:any) {
      if (e?.statusCode === 404 || e?.statusCode === 410) {
        await supabase.from("push_subscriptions").delete().eq("endpoint", s.endpoint); removed++;
      }
    }
  }));
  return Response.json({ ok:true, sent, removed });
});
