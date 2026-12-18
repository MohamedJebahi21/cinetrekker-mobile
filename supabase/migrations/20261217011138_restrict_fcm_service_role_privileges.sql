-- The FCM service role needs CRUD on these tables, not schema-management
-- privileges such as TRUNCATE, REFERENCES, or TRIGGER.
revoke truncate, references, trigger
  on table public.device_push_tokens,
    public.device_notification_deliveries
  from service_role;
