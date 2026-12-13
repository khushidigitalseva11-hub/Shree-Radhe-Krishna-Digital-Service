// Browser-only Sentry initialization. Never add user PII or secrets to this file.
import * as Sentry from "https://cdn.jsdelivr.net/npm/@sentry/browser@10/+esm";

Sentry.init({
  dsn: "https://a045304a4328c5fab793fc71f1fdba2f@o4512592676847616.ingest.de.sentry.io/4512592774037584",
  environment: "production",
  sendDefaultPii: false,
  tracesSampleRate: 0.05,
  replaysSessionSampleRate: 0,
  replaysOnErrorSampleRate: 0,
  enableLogs: false,
});
