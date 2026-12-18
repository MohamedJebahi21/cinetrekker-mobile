-- Run after the followed-episode-notifications Edge Function is deployed.
-- Reuses the existing Supabase Vault URL and cron secret entries.
do $$
begin
  if not exists (
    select 1 from cron.job
    where jobname = 'cinetrekker-followed-episode-notifications'
  ) then
    perform cron.schedule(
      'cinetrekker-followed-episode-notifications',
      '0 */6 * * *',
      $job$
        select net.http_post(
          url := (
            select decrypted_secret
            from vault.decrypted_secrets
            where name = 'notification_delivery_project_url'
          ) || '/functions/v1/followed-episode-notifications',
          headers := jsonb_build_object(
            'Content-Type', 'application/json',
            'x-cron-secret', (
              select decrypted_secret
              from vault.decrypted_secrets
              where name = 'notification_delivery_cron_secret'
            )
          ),
          body := '{}'::jsonb
        );
      $job$
    );
  end if;
end
$$;
