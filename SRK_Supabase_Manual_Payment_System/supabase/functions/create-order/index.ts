import { corsHeaders, json, serviceClient } from "../_shared.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  try {
    const body = await req.json();
    const customerName = String(body.customerName ?? "").trim();
    const phone = String(body.phone ?? "").replace(/\D/g, "");
    const serviceCode = String(body.serviceCode ?? "").trim();
    const serviceName = String(body.serviceName ?? "").trim();
    const amount = Number(body.amount);
    if (customerName.length < 2 || phone.length !== 10 || !serviceCode || !serviceName ||
        !Number.isFinite(amount) || amount <= 0 || amount > 100000) {
      return json({ error: "Invalid order details" }, 400);
    }
    const db = serviceClient();
    const orderNumber = `SRK-${new Date().toISOString().slice(0,10).replaceAll("-","")}-${crypto.randomUUID().slice(0,8).toUpperCase()}`;
    const { data, error } = await db.from("orders").insert({
      order_number: orderNumber,
      customer_name: customerName,
      customer_phone: phone,
      service_code: serviceCode,
      service_name: serviceName,
      booking_date: body.bookingDate || null,
      booking_time: body.bookingTime || null,
      amount_due: amount,
      customer_note: String(body.note ?? "").slice(0,1000),
      status: "pending_payment",
    }).select("id,order_number,amount_due,status").single();
    if (error) throw error;
    return json({ order: data });
  } catch (e) {
    return json({ error: e instanceof Error ? e.message : "Unable to create order" }, 400);
  }
});
