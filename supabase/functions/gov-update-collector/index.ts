import { createClient } from "npm:@supabase/supabase-js@2.121.0";

const cors = {
  "Access-Control-Allow-Origin": "https://srkdigital.online",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-cron-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS"
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const clean = (s: string) => s.replace(/<[^>]*>/g, " ").replace(/\s+/g, " ").trim().slice(0, 1200);
function allowedFeed(feed: string, site: string) {
  const f = new URL(feed), s = new URL(site);
  if (f.protocol !== "https:" || s.protocol !== "https:") return false;
  const host = f.hostname.toLowerCase(), base = s.hostname.toLowerCase();
  return host === base || host.endsWith("." + base);
}
function xmlDecode(value: string) {
  return value.replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, "$1")
    .replace(/&#(x[0-9a-f]+|\d+);/gi, (_m, n) => String.fromCodePoint(n[0].toLowerCase() === "x" ? parseInt(n.slice(1), 16) : parseInt(n, 10)))
    .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'").replace(/&amp;/g, "&").trim();
}
function tagText(xml: string, names: string[]) {
  for (const name of names) {
    const pattern = "<(?:[\\w.-]+:)?" + name + "(?:\\s[^>]*)?>([\\s\\S]*?)<\\/(?:[\\w.-]+:)?" + name + "\\s*>";
    const match = xml.match(new RegExp(pattern, "i"));
    if (match) return xmlDecode(match[1].replace(/<[^>]+>/g, " "));
  }
  return "";
}
function entryLink(entry: string) {
  const link = entry.match(/<(?:[\w.-]+:)?link\b([^>]*)\/?>(?:([\s\S]*?)<\/(?:[\w.-]+:)?link\s*>)?/i);
  const href = link?.[1].match(/\bhref\s*=\s*["']([^"']+)["']/i)?.[1];
  return (href ? xmlDecode(href) : xmlDecode(link?.[2] || "")) || tagText(entry, ["guid", "id"]);
}
function published(entry: string) {
  const raw = tagText(entry, ["pubDate", "published", "updated"]);
  const d = raw ? new Date(raw) : null;
  return d && !Number.isNaN(d.getTime()) ? d.toISOString() : null;
}
async function fingerprint(s: string) {
  const hash = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(hash)].map(x => x.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "POST required" }, 405);

  const url = Deno.env.get("SUPABASE_URL")!;
  const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const db = createClient(url, serviceKey);

  const auth = req.headers.get("Authorization") || "";
  const token = auth.replace(/^Bearer\s+/i, "");
  if (token) {
    const userClient = createClient(url, anon, { global: { headers: { Authorization: "Bearer " + token } } });
    const { data: userData, error: userError } = await userClient.auth.getUser();
    if (userError || !userData.user) return json({ error: "Invalid session" }, 401);
    const { data: isAdmin, error: adminError } = await userClient.rpc("is_admin");
    if (adminError || isAdmin !== true) return json({ error: "Admin access required" }, 403);
  } else {
    const cronSecret = req.headers.get("x-cron-secret") || "";
    if (!cronSecret) return json({ error: "Authentication required" }, 401);
    const { data: valid, error: secretError } = await db.rpc("verify_gov_updates_cron_secret", { p_secret: cronSecret });
    if (secretError || valid !== true) return json({ error: "Invalid scheduler credential" }, 401);
  }

  const { data: sources, error } = await db.from("government_update_sources")
    .select("*").eq("is_active", true).not("feed_url", "is", null).limit(40);
  if (error) return json({ error: "Could not load sources" }, 500);

  let checked = 0, inserted = 0;
  const issues: string[] = [];
  for (const source of sources ?? []) {
    try {
      if (!allowedFeed(source.feed_url, source.source_url))
        throw new Error("Feed URL must use the same official domain as the source URL.");
      const response = await fetch(source.feed_url, {
        headers: { "Accept": "application/rss+xml, application/atom+xml, application/xml, text/xml" },
        signal: AbortSignal.timeout(12000),
        redirect: "follow"
      });
      if (!allowedFeed(response.url, source.source_url)) throw new Error("Feed redirected outside the registered official domain.");
      if (!response.ok) throw new Error("Feed returned HTTP " + response.status);
      const xml = await response.text();
      if (xml.length > 2_000_000) throw new Error("Feed exceeds 2 MB limit");
      if (!/<(?:[\w.-]+:)?(?:rss|feed|rdf:RDF)\b/i.test(xml)) throw new Error("Response is not an RSS/Atom feed");
      const entries = [...xml.matchAll(/<(?:[\w.-]+:)?(item|entry)\b[^>]*>([\s\S]*?)<\/(?:[\w.-]+:)?\1\s*>/gi)].slice(0, 30).map(m => m[2]);
      for (const entry of entries) {
        const title = tagText(entry, ["title"]);
        const link = entryLink(entry);
        if (!title || title.length < 5 || !link) continue;
        const fullLink = new URL(link, source.source_url).toString();
        if (!allowedFeed(fullLink, source.source_url)) continue;
        const summary = clean(tagText(entry, ["description", "summary", "content"]));
        const id = tagText(entry, ["guid", "id"]) || fullLink;
        const fp = await fingerprint(source.id + "|" + id + "|" + title);
        const { data: insertedRows, error: insertError } = await db.from("government_updates").upsert({
          title: title.slice(0, 240), summary, content: summary, category: source.category,
          source_name: source.source_name, source_url: fullLink, status: "pending",
          source_published_at: published(entry), collected_at: new Date().toISOString(), fingerprint: fp
        }, { onConflict: "fingerprint", ignoreDuplicates: true }).select("id");
        if (insertError) throw insertError;
        if (insertedRows?.length) inserted++;
      }
      checked++;
      await db.from("government_update_sources")
        .update({ last_checked_at: new Date().toISOString(), last_error: null }).eq("id", source.id);
    } catch (e) {
      const message = String((e as Error)?.message || e).slice(0, 500);
      issues.push(source.source_name + ": " + message);
      await db.from("government_update_sources")
        .update({ last_checked_at: new Date().toISOString(), last_error: message }).eq("id", source.id);
    }
  }
  return json({ checked, inserted, issues });
});