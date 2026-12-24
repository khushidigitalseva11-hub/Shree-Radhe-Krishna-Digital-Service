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

function htmlCandidates(html: string, source: any) {
  const body = html.replace(/<(script|style|noscript)\b[^>]*>[\s\S]*?<\/\1\s*>/gi, " ");
  const found: Array<{title:string;link:string;summary:string;publishedAt:string|null;identity:string}> = [];
  const seen = new Set<string>();
  const relevant = /\b(advt|advert|advertisement|advertisment|recruit|recruitment|vacan|job|result|exam|hall.?ticket|call.?letter|answer.?key|corrigendum|merit|provisional|document.?verification)\b|જાહેરાત|ભરતી|નોકરી|પરિણામ|પરીક્ષા|કોલ.?લેટર|પ્રવેશ.?પત્ર|જાહેરનામું|મેરીટ|રોજગાર/i;
  const gpscDoc = /\/documents\/advertismentdocument\/|\/documents\/advertisementdocument\//i;
  for (const match of body.matchAll(/<a\b([^>]*)>([\s\S]*?)<\/a\s*>/gi)) {
    const attrs = match[1] || "";
    const rawHref = attrs.match(/\bhref\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))/i);
    const href = xmlDecode(rawHref?.[1] || rawHref?.[2] || rawHref?.[3] || "");
    if (!href || /^(?:javascript:|mailto:|tel:|#)/i.test(href)) continue;
    const rawTitle = attrs.match(/\btitle\s*=\s*(?:"([^"]*)"|'([^']*)')/i);
    const aria = attrs.match(/\baria-label\s*=\s*(?:"([^"]*)"|'([^']*)')/i);
    const label = clean(xmlDecode(match[2].replace(/<[^>]+>/g, " ")));
    const title = (label || xmlDecode(rawTitle?.[1] || rawTitle?.[2] || "") || xmlDecode(aria?.[1] || aria?.[2] || "")).trim();
    if (title.length < 4) continue;
    const target = (title + " " + href).toLowerCase();
    const pdfLike = /\.pdf(?:[?#]|$)/i.test(href);
    const hasGpscDocumentRoute = gpscDoc.test(href);
    const advNumber = /\b\d{1,4}[/-]20\d{2}(?:-\d{1,2})?\b/.test(target);
    if (!relevant.test(target) && !(pdfLike && (advNumber || hasGpscDocumentRoute))) continue;
    let fullLink = "";
    try { fullLink = new URL(href, source.source_url).toString(); } catch { continue; }
    if (!allowedFeed(fullLink, source.source_url) || seen.has(fullLink)) continue;
    seen.add(fullLink);
    found.push({
      title: title.slice(0, 240),
      link: fullLink,
      summary: "અધિકૃત ભરતી / પરીક્ષા પોર્ટલ પરથી મળેલી નોટિસ લિંક. તારીખો, પાત્રતા અને અરજીની વિગતો મૂળ જાહેરાતમાં ચકાસો.",
      publishedAt: null,
      identity: fullLink
    });
    if (found.length >= 30) break;
  }
  return found;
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
  const processSource = async (source: any) => {
    try {
      if (!allowedFeed(source.feed_url, source.source_url))
        throw new Error("Feed URL must use the same official domain as the source URL.");
      const response = await fetch(source.feed_url, {
        headers: { "Accept": "application/rss+xml, application/atom+xml, application/xml, text/xml" },
        signal: AbortSignal.timeout(20000),
        redirect: "follow"
      });
      if (!allowedFeed(response.url, source.source_url)) throw new Error("Feed redirected outside the registered official domain.");
      if (!response.ok) throw new Error("Feed returned HTTP " + response.status);
      const documentText = await response.text();
      if (documentText.length > 2_000_000) throw new Error("Source page exceeds 2 MB limit");
      let candidates: Array<{title:string;link:string;summary:string;publishedAt:string|null;identity:string}> = [];
      if (/<(?:[\w.-]+:)?(?:rss|feed|rdf:RDF)\b/i.test(documentText)) {
        const entries = [...documentText.matchAll(/<(?:[\w.-]+:)?(item|entry)\b[^>]*>([\s\S]*?)<\/(?:[\w.-]+:)?\1\s*>/gi)].slice(0, 30).map(m => m[2]);
        candidates = entries.map(entry => {
          const title = tagText(entry, ["title"]);
          const link = entryLink(entry);
          return {
            title: title.slice(0, 240),
            link: link ? new URL(link, source.source_url).toString() : "",
            summary: clean(tagText(entry, ["description", "summary", "content"])),
            publishedAt: published(entry),
            identity: tagText(entry, ["guid", "id"]) || link
          };
        }).filter(item => item.title.length >= 5 && item.link);
      } else if (/<(?:!doctype\s+html|html|head|body|a)\b/i.test(documentText)) {
        candidates = htmlCandidates(documentText, source);
      } else {
        throw new Error("Response is neither RSS/Atom XML nor a readable HTML notice page");
      }
      for (const item of candidates) {
        if (!allowedFeed(item.link, source.source_url)) continue;
        const fp = await fingerprint(source.id + "|" + (item.identity || item.link) + "|" + item.title);
        const { data: insertedRows, error: insertError } = await db.from("government_updates").upsert({
          title: item.title.slice(0, 240), summary: item.summary, content: item.summary,
          category: source.category, source_name: source.source_name, source_url: item.link,
          status: "pending", source_published_at: item.publishedAt,
          collected_at: new Date().toISOString(), fingerprint: fp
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
  };
  const sourceList = sources ?? [];
  for (let i = 0; i < sourceList.length; i += 4) {
    await Promise.all(sourceList.slice(i, i + 4).map(processSource));
  }
  return json({ checked, inserted, issues });
});