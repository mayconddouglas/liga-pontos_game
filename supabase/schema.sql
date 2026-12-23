-- Liga Pontos — schema Supabase (migração do Firestore)
-- Coleções antigas: saves/{uid}, leaderboard/{uid}, rush_leaderboard/{uid}
-- Segurança equivalente às firestore.rules: save só do dono,
-- rankings com leitura pública e escrita só do dono.

create table if not exists public.game_saves (
  user_id uuid primary key references auth.users (id) on delete cascade,
  t bigint not null default 0 check (t >= 0 and t <= 9999999999999),
  slot integer not null default 0 check (slot >= 0 and slot <= 2),
  best integer not null default 1 check (best >= 1 and best < 100000),
  hints integer not null default 0 check (hints >= 0 and hints < 10000),
  card jsonb not null default '[null,null,null]'::jsonb
    check (jsonb_typeof(card) = 'array' and jsonb_array_length(card) = 3),
  got jsonb not null default '{}'::jsonb check (jsonb_typeof(got) = 'object'),
  wal jsonb not null default '{"c":0,"t":0,"f":0}'::jsonb check (jsonb_typeof(wal) = 'object'),
  cfg jsonb not null default '{}'::jsonb check (jsonb_typeof(cfg) = 'object'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.leaderboard (
  user_id uuid primary key references auth.users (id) on delete cascade,
  nick text not null check (char_length(nick) between 2 and 18),
  best integer not null default 1 check (best >= 1 and best < 100000),
  stars integer not null default 0 check (stars >= 0 and stars < 100000),
  streak integer not null default 0 check (streak >= 0 and streak <= 10000),
  updated_at timestamptz not null default now()
);

create table if not exists public.rush_leaderboard (
  user_id uuid primary key references auth.users (id) on delete cascade,
  nick text not null check (char_length(nick) between 2 and 18),
  score integer not null default 0 check (score >= 0 and score <= 9999999),
  stages integer not null default 0 check (stages >= 0 and stages <= 9999),
  best_combo integer not null default 0 check (best_combo >= 0 and best_combo <= 999),
  updated_at timestamptz not null default now()
);

create index if not exists leaderboard_best_idx
  on public.leaderboard (best desc, stars desc);
create index if not exists rush_leaderboard_score_idx
  on public.rush_leaderboard (score desc);

alter table public.game_saves enable row level security;
alter table public.leaderboard enable row level security;
alter table public.rush_leaderboard enable row level security;

-- Save: somente o dono lê e escreve.
drop policy if exists "game_saves_select_own" on public.game_saves;
create policy "game_saves_select_own" on public.game_saves
  for select to authenticated using (auth.uid() = user_id);
drop policy if exists "game_saves_insert_own" on public.game_saves;
create policy "game_saves_insert_own" on public.game_saves
  for insert to authenticated with check (auth.uid() = user_id);
drop policy if exists "game_saves_update_own" on public.game_saves;
create policy "game_saves_update_own" on public.game_saves
  for update to authenticated
  using (auth.uid() = user_id) with check (auth.uid() = user_id);
drop policy if exists "game_saves_delete_own" on public.game_saves;
create policy "game_saves_delete_own" on public.game_saves
  for delete to authenticated using (auth.uid() = user_id);

-- Ranking da campanha: leitura pública (sem e-mail, só apelido e placar),
-- escrita somente do dono.
drop policy if exists "leaderboard_select_public" on public.leaderboard;
create policy "leaderboard_select_public" on public.leaderboard
  for select to anon, authenticated using (true);
drop policy if exists "leaderboard_insert_own" on public.leaderboard;
create policy "leaderboard_insert_own" on public.leaderboard
  for insert to authenticated with check (auth.uid() = user_id);
drop policy if exists "leaderboard_update_own" on public.leaderboard;
create policy "leaderboard_update_own" on public.leaderboard
  for update to authenticated
  using (auth.uid() = user_id) with check (auth.uid() = user_id);
drop policy if exists "leaderboard_delete_own" on public.leaderboard;
create policy "leaderboard_delete_own" on public.leaderboard
  for delete to authenticated using (auth.uid() = user_id);

-- Ranking da Corrida: mesma regra.
drop policy if exists "rush_leaderboard_select_public" on public.rush_leaderboard;
create policy "rush_leaderboard_select_public" on public.rush_leaderboard
  for select to anon, authenticated using (true);
drop policy if exists "rush_leaderboard_insert_own" on public.rush_leaderboard;
create policy "rush_leaderboard_insert_own" on public.rush_leaderboard
  for insert to authenticated with check (auth.uid() = user_id);
drop policy if exists "rush_leaderboard_update_own" on public.rush_leaderboard;
create policy "rush_leaderboard_update_own" on public.rush_leaderboard
  for update to authenticated
  using (auth.uid() = user_id) with check (auth.uid() = user_id);
drop policy if exists "rush_leaderboard_delete_own" on public.rush_leaderboard;
create policy "rush_leaderboard_delete_own" on public.rush_leaderboard
  for delete to authenticated using (auth.uid() = user_id);

-- Acesso via Data API (PostgREST). O RLS acima continua valendo.
grant select, insert, update, delete on public.game_saves to authenticated;
grant select on public.leaderboard to anon, authenticated;
grant insert, update, delete on public.leaderboard to authenticated;
grant select on public.rush_leaderboard to anon, authenticated;
grant insert, update, delete on public.rush_leaderboard to authenticated;
