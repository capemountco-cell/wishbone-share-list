-- Wishbone: caches SerpAPI answers (photo choices, product fallbacks) so repeat lookups cost nothing.
create table if not exists public.wb_serp_cache (
  key text primary key,
  value jsonb not null,
  created_at timestamptz not null default now()
);
alter table public.wb_serp_cache enable row level security;
revoke all on public.wb_serp_cache from anon, authenticated;
