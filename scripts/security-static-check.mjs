import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";

const root = process.cwd();
const targets = [
  "index.html",
  "admin/index.html",
  "admin/services.html",
  "sentry-init.js",
];
const required = [
  ["index.html", /create_booking_hold/],
  ["index.html", /submit_booking_payment/],
  ["index.html", /booking-payment-proofs/],
  ["admin/index.html", /admin_get_all_bookings/],
  ["admin/index.html", /admin_get_pending_payments/],
  ["admin/index.html", /admin_verify_booking_payment/],
  ["admin/index.html", /rpc\(['"]is_admin['"]\)/],
  ["admin/services.html", /rpc\(['"]is_admin['"]\)/],
];

let failed = false;
const temp = fs.mkdtempSync(path.join(os.tmpdir(), "srk-security-check-"));

function fail(message) {
  console.error(`FAIL: ${message}`);
  failed = true;
}
function pass(message) {
  console.log(`PASS: ${message}`);
}

for (const relative of targets) {
  const full = path.join(root, relative);
  if (!fs.existsSync(full)) {
    fail(`Required file missing: ${relative}`);
    continue;
  }
  const html = fs.readFileSync(full, "utf8");
  if (relative.endsWith(".js")) {
    const check = spawnSync(process.execPath, ["--check", full], { encoding: "utf8" });
    if (check.status !== 0) fail("JavaScript syntax error in " + relative + ":\n" + (check.stderr || check.stdout));
    else pass("JavaScript syntax checked: " + relative);
    continue;
  }
  const scriptPattern = /<script\b([^>]*)>([\s\S]*?)<\/script\s*>/gi;
  let match;
  let index = 0;
  while ((match = scriptPattern.exec(html)) !== null) {
    if (/\bsrc\s*=/.test(match[1])) continue;
    const code = match[2].trim();
    if (!code) continue;
    const isModule = /\btype\s*=\s*["']module["']/.test(match[1]);
    const extension = isModule ? ".mjs" : ".js";
    const tempFile = path.join(temp, `${path.basename(relative)}-${index++}${extension}`);
    fs.writeFileSync(tempFile, code);
    const check = spawnSync(process.execPath, ["--check", tempFile], { encoding: "utf8" });
    if (check.status !== 0) {
      fail(`Inline JavaScript syntax error in ${relative}:\n${check.stderr || check.stdout}`);
    }
  }
  pass(`Inline JavaScript syntax checked: ${relative}`);

  if (/sb_secret_[A-Za-z0-9_-]+/.test(html) || /service_role\s*[:=]\s*["'][^"']{20,}/i.test(html)) {
    fail(`Potential Supabase secret/service-role credential found in ${relative}`);
  }
}

for (const [relative, pattern] of required) {
  const full = path.join(root, relative);
  if (!fs.existsSync(full) || !pattern.test(fs.readFileSync(full, "utf8"))) {
    fail(`Expected security/booking integration marker missing: ${relative} (${pattern})`);
  }
}
if (!failed) pass("Required booking and Admin authorization markers are present.");

fs.rmSync(temp, { recursive: true, force: true });
if (failed) process.exit(1);
