-- Private FCM device registrations and idempotent delivery tracking.
-- Device tokens are written through the authenticated Edge Function only;
-- they are never exposed to anon/authenticated PostgREST clients.

create table if not exists public.device_push_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  token text not null unique,
  platform text not null default 'android'
    check (platform in ('android', 'ios')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists device_push_tokens_user_active_idx
  on public.device_push_tokens (user_id, is_active);

alter table public.device_push_tokens enable row level security;
revoke all on table public.device_push_tokens from public, anon, authenticated;
grant select, insert, update, delete on table public.device_push_tokens to service_role;

create table if not exists public.device_notification_deliveries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  notification_id uuid not null references public.notifications (id) on delete cascade,
  device_push_token_id uuid not null
    references public.device_push_tokens (id) on delete cascade,
  status text not null default 'queued'
    check (status in ('queued', 'sent', 'failed')),
  attempted_at timestamptz not null default now(),
  delivered_at timestamptz,
  failure_detail text,
  unique (notification_id, device_push_token_id)
);

create index if not exists device_notification_deliveries_user_idx
  on public.device_notification_deliveries (user_id, attempted_at desc);

alter table public.device_notification_deliveries enable row level security;
revoke all on table public.device_notification_deliveries
  from public, anon, authenticated;
grant select, insert, update, delete
  on table public.device_notification_deliveries to service_role;
