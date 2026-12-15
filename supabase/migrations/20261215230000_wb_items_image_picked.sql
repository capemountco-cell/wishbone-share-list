-- Wishbone: remembers when the person picked an item's photo, so "Refresh" keeps it.
alter table public.wb_items add column if not exists image_picked boolean not null default false;
