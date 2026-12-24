// Source mirror of the deployed Supabase Edge Function gov-update-collector.
// Deployment is managed in Supabase; keep this file in sync when changing the function.
import { createClient } from "npm:@supabase/supabase-js@2.121.0";
const cors = { "Access-Control-Allow-Origin": "https://srkdigital.online", "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
const clean = (s: string) => s.replace(/<[^>]*>/g, " ").replace(/\\s+/g, " ").trim().slice(0, 1200);
function allowedFeed(feed: string, site: string) { const f=new URL(feed),s=new URL(site); if(f.protocol!=="https:"||s.protocol!=="https:")return false;const h=f.hostname.toLowerCase(),b=s.hostname.toLowerCase();return h===b||h.endsWith("."+b); }
const textOf=(n:Element|null)=>n?.textContent?.trim()??"";
function entryLink(n:Element){const l=n.querySelector("link");return l?.getAttribute("href")||textOf(l)||textOf(n.querySelector("guid"));}
function published(n:Element){const raw=textOf(n.querySelector("pubDate, published, updated"));const d=raw?new Date(raw):null;return d&&!Number.isNaN(d.getTime())?d.toISOString():null;}
async function fingerprint(s:string){const h=await crypto.subtle.digest("SHA-256",new TextEncoder().encode(s));return [...new Uint8Array(h)].map(x=>x.toString(16).padStart(2,"0")).join("");}
Deno.serve(async(req)=>{if(req.method==="OPTIONS")return new Response("ok",{headers:cors});if(req.method!=="POST")return json({error:"POST required"},405);
const token=(req.headers.get("Authorization")||"").replace(/^Bearer\\s+/i,"");if(!token)return json({error:"Authentication required"},401);
const url=Deno.env.get("SUPABASE_URL")!,anon=Deno.env.get("SUPABASE_ANON_KEY")!,serviceKey=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const userClient=createClient(url,anon,{global:{headers:{Authorization:"Bearer "+token}}});const{data:userData,error:userError}=await userClient.auth.getUser();if(userError||!userData.user)return json({error:"Invalid session"},401);
const{data:isAdmin,error:adminError}=await userClient.rpc("is_admin");if(adminError||isAdmin!==true)return json({error:"Admin access required"},403);
const db=createClient(url,serviceKey);const{data:sources,error}=await db.from("government_update_sources").select("*").eq("is_active",true).not("feed_url","is",null).limit(40);if(error)return json({error:"Could not load sources"},500);
let checked=0,inserted=0;const issues:string[]=[];
for(const source of sources??[]){try{if(!allowedFeed(source.feed_url,source.source_url))throw new Error("Feed URL must use the same official domain as the source URL.");
const response=await fetch(source.feed_url,{headers:{"Accept":"application/rss+xml, application/atom+xml, application/xml, text/xml"},signal:AbortSignal.timeout(12000),redirect:"error"});if(!response.ok)throw new Error("Feed returned HTTP "+response.status);const xml=await response.text();if(xml.length>2_000_000)throw new Error("Feed exceeds 2 MB limit");
const doc=new DOMParser().parseFromString(xml,"text/xml");if(!doc||doc.querySelector("parsererror"))throw new Error("Invalid RSS/Atom XML");
for(const entry of [...doc.querySelectorAll("item, entry")].slice(0,30)){const title=textOf(entry.querySelector("title")),link=entryLink(entry);if(!title||title.length<5||!link)continue;const fullLink=new URL(link,source.source_url).toString();if(!allowedFeed(fullLink,source.source_url))continue;
const summary=textOf(entry.querySelector("description, summary, content")).replace(/<[^>]*>/g," ").replace(/\\s+/g," ").trim().slice(0,1200),guid=textOf(entry.querySelector("guid, id"))||fullLink,fp=await fingerprint(source.id+"|"+guid+"|"+title);
const{data:insertedRows,error:insertError}=await db.from("government_updates").upsert({title:title.slice(0,240),summary,content:summary,category:source.category,source_name:source.source_name,source_url:fullLink,status:"pending",source_published_at:published(entry),collected_at:new Date().toISOString(),fingerprint:fp},{onConflict:"fingerprint",ignoreDuplicates:true}).select("id");
if(insertError)throw insertError;if(insertedRows?.length)inserted++;
}checked++;await db.from("government_update_sources").update({last_checked_at:new Date().toISOString(),last_error:null}).eq("id",source.id);
}catch(e){const message=String((e as Error)?.message||e).slice(0,500);issues.push(source.source_name+": "+message);await db.from("government_update_sources").update({last_checked_at:new Date().toISOString(),last_error:message}).eq("id",source.id);}}
return json({checked,inserted,issues});});
