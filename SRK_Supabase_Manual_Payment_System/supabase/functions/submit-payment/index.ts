import { corsHeaders, json, serviceClient } from "../_shared.ts";

const MAX_BYTES = 5 * 1024 * 1024;
const ALLOWED = new Set(["image/jpeg", "image/png", "application/pdf"]);

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  let uploadedPath: string | null = null;
  try {
    const form = await req.formData();
    const orderId = String(form.get("orderId") ?? "");
    const utr = String(form.get("utr") ?? "").trim();
    const amount = Number(form.get("amount"));
    const file = form.get("screenshot");
    if (!orderId || utr.length < 6 || utr.length > 80 || !Number.isFinite(amount) || amount <= 0) {
      return json({ error: "Order ID, valid UTR and amount are required" }, 400);
    }
    if (!(file instanceof File) || !ALLOWED.has(file.type) || file.size <= 0 || file.size > MAX_BYTES) {
      return json({ error: "Upload JPG, PNG or PDF up to 5 MB" }, 400);
    }
    const db = serviceClient();
    const { data: order, error: orderError } = await db.from("orders")
      .select("id,amount_due,status").eq("id", orderId).single();
    if (orderError || !order || order.status === "confirmed" || order.status === "cancelled") {
      return json({ error: "Order not found or not payable" }, 404);
    }
    if (Number(order.amount_due) !== amount) return json({ error: "Submitted amount does not match order amount" }, 400);

    const ext = file.type === "image/jpeg" ? "jpg" : file.type === "image/png" ? "png" : "pdf";
    const path = `${orderId}/${crypto.randomUUID()}.${ext}`;
    const bytes = new Uint8Array(await file.arrayBuffer());
    const { error: uploadError } = await db.storage.from("payment-proofs").upload(path, bytes, {
      contentType: file.type, upsert: false,
    });
    if (uploadError) throw uploadError;
    uploadedPath = path;

    const { data: payment, error: paymentError } = await db.from("payments").insert({
      order_id: orderId, amount_claimed: amount, utr, status: "submitted",
    }).select("id,status,submitted_at").single();
    if (paymentError) throw paymentError;

    const { error: proofError } = await db.from("payment_proofs").insert({
      payment_id: payment.id, storage_path: path, original_file_name: file.name.slice(0,180),
      mime_type: file.type, file_size_bytes: file.size,
    });
    if (proofError) throw proofError;

    await db.from("orders").update({ status: "under_verification", updated_at: new Date().toISOString() }).eq("id", orderId);
    await db.from("payment_audit_logs").insert({
      payment_id: payment.id, order_id: orderId, action: "payment_submitted",
      details: { amount, file_type: file.type },
    });
    return json({ payment: { id: payment.id, status: payment.status }, message: "Payment proof submitted. Verification is pending." });
  } catch (e) {
    if (uploadedPath) {
      try { await serviceClient().storage.from("payment-proofs").remove([uploadedPath]); } catch { /* cleanup best effort */ }
    }
    const message = e instanceof Error ? e.message : "Unable to submit payment proof";
    const status = message.toLowerCase().includes("duplicate") ? 409 : 400;
    return json({ error: status === 409 ? "This UTR has already been submitted." : message }, status);
  }
});
