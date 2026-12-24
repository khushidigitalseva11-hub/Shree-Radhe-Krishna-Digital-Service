import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";

const root=process.cwd();
const targets=["index.html","admin/index.html","admin/services.html","admin/promotions.html","admin/pvc-orders.html","sentry-init.js"];
let failed=false;
const temp=fs.mkdtempSync(path.join(os.tmpdir(),"srk-whatsapp-check-"));
function fail(message){console.error("FAIL: "+message);failed=true;}
function pass(message){console.log("PASS: "+message);}
for(const relative of targets){
 const full=path.join(root,relative);
 if(!fs.existsSync(full)){fail("Required file missing: "+relative);continue;}
 const source=fs.readFileSync(full,"utf8");
 if(relative.endsWith(".js")){
  const result=spawnSync(process.execPath,["--check",full],{encoding:"utf8"});
  if(result.status!==0)fail("JavaScript syntax error in "+relative+":\n"+(result.stderr||result.stdout));else pass("JavaScript syntax: "+relative);
  continue;
 }
 const scripts=/<script\b([^>]*)>([\s\S]*?)<\/script\s*>/gi;let match,index=0;
 while((match=scripts.exec(source))!==null){
  if(/\bsrc\s*=/.test(match[1]))continue;
  if(/\btype\s*=\s*["']application\/ld\+json["']/.test(match[1]))continue;
  const code=match[2].trim();if(!code)continue;
  const ext=/\btype\s*=\s*["']module["']/.test(match[1])?".mjs":".js";
  const file=path.join(temp,path.basename(relative)+"-"+index+++ext);
  fs.writeFileSync(file,code);
  const result=spawnSync(process.execPath,["--check",file],{encoding:"utf8"});
  if(result.status!==0)fail("Inline JS syntax error in "+relative+":\n"+(result.stderr||result.stdout));
 }
 pass("Inline JavaScript parsed: "+relative);
 if(/sb_secret_[A-Za-z0-9_-]+/.test(source)||/service_role\s*[:=]\s*["'][^"']{20,}/i.test(source))fail("Potential secret key in "+relative);
}
const publicFiles=["index.html","data.json","admin/services.html","terms.html","refund-policy.html","privacy-policy.html"];
for(const relative of publicFiles){
 const full=path.join(root,relative);if(!fs.existsSync(full))continue;
 const source=fs.readFileSync(full,"utf8");
 if(/₹|\bfee\b|ફી|service_charge|data-order-open|orderModal|submit_booking_payment|payment-qr|razorpay|upi[_ -]?id|utr_number/i.test(source))fail("Old price/payment UI marker remains in "+relative);
}
const html=fs.readFileSync(path.join(root,"index.html"),"utf8");
if(!html.includes("918511566026")||!html.includes("WhatsApp પર બુકિંગ મોકલો"))fail("Post-booking WhatsApp handoff missing");
if(!html.includes("persistSession: false")||!html.includes("autoRefreshToken: false")||!html.includes("detectSessionInUrl: false"))fail("Public website Supabase client must not reuse Admin/Auth sessions");

if(!html.includes('id="generalDocsSection"')||!html.includes('id="generalDocsStatusSection"')||!html.includes('id="pvcBookingOptions"'))fail("Separate standard-service and PVC booking sections missing");
if(!html.includes("generalStatus.hidden=!!isPvc")||!html.includes("if(!isPvc&&!docsStatus)"))fail("PVC booking still requires standard document readiness");

if(html.includes('href="https://wa.me/'))fail("Direct WhatsApp link appears before appointment booking");
const adminFiles=["admin/index.html","admin/services.html","admin/promotions.html","admin/pvc-orders.html"];
for(const relative of adminFiles){
 const source=fs.readFileSync(path.join(root,relative),"utf8");
 if(!source.includes("is_admin"))fail("Admin authorization check missing in "+relative);
}
const admin=fs.readFileSync(path.join(root,"admin/index.html"),"utf8");
if(!admin.includes("admin_mark_booking_completed")||!admin.includes("formatAdminTime"))fail("Admin booking completion or AM/PM time feature missing");
if(!admin.includes('id="exportMonth"')||!admin.includes("exportMonthBtn")||!admin.includes("exportAllBtn"))fail("Monthly / all-time Excel export controls missing");
if(!admin.includes("function zipXlsx")||!admin.includes("application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")||!admin.includes("formatAdminTime(b.booking_time)"))fail("Excel workbook export or AM/PM formatting missing");

const serviceAdmin=fs.readFileSync(path.join(root,"admin/services.html"),"utf8");
if(!serviceAdmin.includes('id="logoFile"')||!serviceAdmin.includes("service-logos")||!serviceAdmin.includes("logo_path"))fail("Admin service logo upload feature missing");
if(!serviceAdmin.includes("MAX_LOGO_BYTES")||!serviceAdmin.includes("createObjectURL"))fail("Service logo size validation or preview missing");
if(!html.includes("logo_path")||!html.includes("service-logos")||!html.includes("s.logoUrl"))fail("Homepage service cards do not render uploaded logos");
const promotions=fs.readFileSync(path.join(root,"admin/promotions.html"),"utf8");
if(!promotions.includes("marketing_promotions")||!promotions.includes("site-promotions")||!promotions.includes("video/mp4"))fail("Admin photo/video promotion manager incomplete");
if(!html.includes("marketing_promotions")||!html.includes("loadCampaignSlides"))fail("Homepage marketing promotion carousel missing");
if(!html.includes("admin/?reauth=1")||!admin.includes("signOut({scope:'local'})"))fail("Admin entry must request fresh credentials");
if(!failed)pass("WhatsApp-only website checks passed.");
fs.rmSync(temp,{recursive:true,force:true});
if(failed)process.exit(1);
