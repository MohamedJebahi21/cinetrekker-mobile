-- Optional TMDB media key displayed beside the profile avatar.
alter table public.profiles
  add column if not exists featured_media_key text;
