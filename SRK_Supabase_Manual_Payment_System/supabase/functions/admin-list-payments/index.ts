import { corsHeaders, json, requireAdmin, serviceClient } from "../_shared.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  try {
    const db = serviceClient();
    await requireAdmin(req, db);
    const { data, error } = await db.from("payments")
      .select("id,order_id,amount_claimed,utr,status,submitted_at,orders(order_number,customer_name,customer_phone,service_name,amount_due,status),payment_proofs(id,storage_path,original_file_name,mime_type)")
      .order("submitted_at", { ascending: false }).limit(100);
    if (error) throw error;
    const rows = [];
    for (const p of data ?? []) {
      const proof = p.payment_proofs?.[0];
      let signedUrl = null;
      if (proof?.storage_path) {
        const { data: signed } = await db.storage.from("payment-proofs").createSignedUrl(proof.storage_path, 300);
        signedUrl = signed?.signedUrl ?? null;
      }
      rows.push({ ...p, screenshot_url: signedUrl });
    }
    return json({ payments: rows });
  } catch (e) {
    return json({ error: e instanceof Error ? e.message : "Unable to load payments" }, 403);
  }
});
