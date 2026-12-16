-- A short free-text note on a shared list (sizes, colours, anything worth knowing).
alter table public.wb_lists add column if not exists notes text;
