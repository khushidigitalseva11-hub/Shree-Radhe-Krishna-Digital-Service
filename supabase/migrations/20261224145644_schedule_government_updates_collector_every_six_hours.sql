-- Store a scheduler-only credential in Supabase Vault and schedule feed collection.
grant usage on schema vault to service_role;
grant select on table vault.decrypted_secrets to service_role;

create or replace function public.verify_gov_updates_cron_secret(p_secret text)
returns boolean
language sql stable security invoker set search_path = ''
as $$
  select exists (
    select 1 from vault.decrypted_secrets
    where name = 'gov_updates_cron_secret' and decrypted_secret = p_secret
  );
$$;
revoke all on function public.verify_gov_updates_cron_secret(text) from public, anon, authenticated;
grant execute on function public.verify_gov_updates_cron_secret(text) to service_role;

do $$
begin
  if not exists (select 1 from vault.decrypted_secrets where name = 'gov_updates_cron_secret') then
    perform vault.create_secret(gen_random_uuid()::text || gen_random_uuid()::text,
      'gov_updates_cron_secret','Shared secret for scheduled government updates feed collection');
  end if;
end
$$;

select cron.schedule(
  'government-updates-feed-collector',
  '0 */6 * * *',
  $job$
    select net.http_post(
      url := 'https://ajdomjtvrwtunuzvetir.supabase.co/functions/v1/gov-update-collector',
      body := '{}'::jsonb,
      headers := jsonb_build_object(
        'Content-Type','application/json',
        'apikey','sb_publishable_ZwmSeCNtHoGjI0Y8MFEloQ_RZz-5a-y',
        'x-cron-secret',(select decrypted_secret from vault.decrypted_secrets where name='gov_updates_cron_secret' limit 1)
      ),
      timeout_milliseconds := 15000
    );
  $job$
);
