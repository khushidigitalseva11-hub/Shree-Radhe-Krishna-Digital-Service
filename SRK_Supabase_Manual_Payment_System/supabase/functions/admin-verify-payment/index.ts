import { corsHeaders, json, requireAdmin, serviceClient } from "../_shared.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  try {
    const db = serviceClient();
    const user = await requireAdmin(req, db);
    const body = await req.json();
    const paymentId = String(body.paymentId ?? "");
    const decision = String(body.decision ?? "");
    const note = String(body.note ?? "").slice(0,1000);
    const bankRef = String(body.bankCreditReference ?? "").slice(0,100);
    if (!paymentId || !["verify","reject"].includes(decision)) return json({ error: "Invalid decision" }, 400);

    const { data: payment, error: paymentError } = await db.from("payments")
      .select("id,order_id,status,amount_claimed,utr,orders(amount_due,status)")
      .eq("id", paymentId).single();
    if (paymentError || !payment) return json({ error: "Payment not found" }, 404);
    if (payment.status !== "submitted") return json({ error: "Payment has already been reviewed" }, 409);

    if (decision === "verify") {
      // Admin attests that the UTR and exact credited amount were checked in the bank/merchant statement.
      if (Number(payment.amount_claimed) !== Number(payment.orders.amount_due)) {
        return json({ error: "Claimed amount does not match the order amount" }, 409);
      }
      const { error } = await db.from("payments").update({
        status: "verified", verified_by: user.id, verified_at: new Date().toISOString(),
        bank_credit_reference: bankRef || null, admin_note: note || null,
      }).eq("id", paymentId).eq("status", "submitted");
      if (error) throw error;
      await db.from("orders").update({ status: "confirmed", updated_at: new Date().toISOString() }).eq("id", payment.order_id);
      await db.from("payment_audit_logs").insert({
        payment_id: paymentId, order_id: payment.order_id, actor_id: user.id,
        action: "payment_verified", details: { bank_credit_reference: bankRef || null, note },
      });
    } else {
      const { error } = await db.from("payments").update({
        status: "rejected", verified_by: user.id, verified_at: new Date().toISOString(), admin_note: note || "Rejected by admin",
      }).eq("id", paymentId).eq("status", "submitted");
      if (error) throw error;
      await db.from("orders").update({ status: "rejected", updated_at: new Date().toISOString() }).eq("id", payment.order_id);
      await db.from("payment_audit_logs").insert({
        payment_id: paymentId, order_id: payment.order_id, actor_id: user.id,
        action: "payment_rejected", details: { note },
      });
    }
    return json({ success: true, decision, orderStatus: decision === "verify" ? "confirmed" : "rejected" });
  } catch (e) {
    return json({ error: e instanceof Error ? e.message : "Unable to review payment" }, 403);
  }
});
