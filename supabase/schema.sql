-- Sesli Defter — Supabase PostgreSQL Schema (v2: per-device owner_id isolation)
-- Safe to run on fresh or existing databases.

create table if not exists public.ledger_entries (
  id uuid primary key,
  owner_id text not null default 'default',
  type text not null check (type in ('income', 'expense', 'receivable', 'payable')),
  amount numeric(12, 2) not null check (amount >= 0),
  person_name text,
  person_key text,
  note text not null default '',
  raw_transcript text,
  entry_date timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  is_deleted boolean not null default false
);

alter table public.ledger_entries
  add column if not exists owner_id text not null default 'default';

create index if not exists idx_ledger_entries_owner_updated
  on public.ledger_entries (owner_id, updated_at desc);

create index if not exists idx_ledger_entries_entry_date
  on public.ledger_entries (entry_date desc);

create index if not exists idx_ledger_entries_person_key
  on public.ledger_entries (person_key);

create index if not exists idx_ledger_entries_updated_at
  on public.ledger_entries (updated_at desc);

create table if not exists public.monthly_summaries (
  owner_id text not null default 'default',
  month_key text not null,
  summary_text text not null,
  model_used text not null default 'gemma-4-31b',
  generated_at timestamptz not null default now(),
  primary key (owner_id, month_key)
);

-- Upgrade existing v1 monthly_summaries table to composite primary key (owner_id, month_key)
do $$
begin
  if not exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and table_name = 'monthly_summaries'
      and column_name = 'owner_id'
  ) then
    alter table public.monthly_summaries
      add column owner_id text not null default 'default';
    alter table public.monthly_summaries
      drop constraint if exists monthly_summaries_pkey;
    alter table public.monthly_summaries
      add primary key (owner_id, month_key);
  end if;
end $$;

-- Grant table privileges to Supabase API roles
grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on table public.ledger_entries to anon, authenticated;
grant select, insert, update, delete on table public.monthly_summaries to anon, authenticated;

-- Enable Row Level Security
alter table public.ledger_entries enable row level security;
alter table public.monthly_summaries enable row level security;

drop policy if exists "sesli_defter_entries_all" on public.ledger_entries;
create policy "sesli_defter_entries_all"
  on public.ledger_entries
  for all
  to anon, authenticated
  using (true)
  with check (true);

drop policy if exists "sesli_defter_summaries_all" on public.monthly_summaries;
create policy "sesli_defter_summaries_all"
  on public.monthly_summaries
  for all
  to anon, authenticated
  using (true)
  with check (true);
