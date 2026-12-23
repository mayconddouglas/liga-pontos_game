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

-- Duelo online: sala por código, cada jogador com semente própria (mesma
-- receita de dificuldade, desenho diferente) e resultado lacrado até os
-- dois terminarem. Acesso só pelas funções RPC (security definer); a tabela
-- não tem policies, então ninguém lê/escreve direto pela API.
create table if not exists public.duel_rooms (
  code text primary key check (code ~ '^[A-Z2-9]{6}$'),
  base integer not null check (base in (1, 9, 21)),
  lvl integer not null check (lvl between 1 and 100),
  round integer not null default 1 check (round between 1 and 999),
  host_name text not null check (char_length(host_name) between 1 and 16),
  guest_name text check (guest_name is null or char_length(guest_name) between 1 and 16),
  host_token uuid not null,
  guest_token uuid,
  host_seed bigint not null,
  guest_seed bigint not null,
  host_time bigint check (host_time is null or host_time between 0 and 3600000),
  guest_time bigint check (guest_time is null or guest_time between 0 and 3600000),
  host_moves integer check (host_moves is null or host_moves between 0 and 500),
  guest_moves integer check (guest_moves is null or guest_moves between 0 and 500),
  host_undos integer check (host_undos is null or host_undos between 0 and 500),
  guest_undos integer check (guest_undos is null or guest_undos between 0 and 500),
  host_ideal integer check (host_ideal is null or host_ideal between 0 and 30),
  guest_ideal integer check (guest_ideal is null or guest_ideal between 0 and 30),
  host_score integer not null default 0,
  guest_score integer not null default 0,
  scored boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '7 days'
);
alter table public.duel_rooms enable row level security;

create or replace function public.duel_new_code() returns text
language plpgsql as $$
declare c text; chars text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
begin
  loop
    c := '';
    for i in 1..6 loop c := c || substr(chars, 1 + floor(random() * length(chars))::int, 1); end loop;
    exit when not exists (select 1 from public.duel_rooms where code = c);
  end loop;
  return c;
end $$;

create or replace function public.duel_create(p_name text, p_base integer)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.duel_rooms;
begin
  if p_base not in (1, 9, 21) then raise exception 'dificuldade inválida'; end if;
  delete from public.duel_rooms where expires_at < now();
  insert into public.duel_rooms (code, base, lvl, host_name, host_token, host_seed, guest_seed)
  values (public.duel_new_code(), p_base, p_base + floor(random() * 4)::int,
          left(coalesce(nullif(trim(p_name), ''), 'Jogador 1'), 16),
          gen_random_uuid(), floor(random() * 2147483647)::bigint, floor(random() * 2147483647)::bigint)
  returning * into r;
  return jsonb_build_object('code', r.code, 'token', r.host_token, 'role', 0,
    'lvl', r.lvl, 'base', r.base, 'round', r.round, 'my_seed', r.host_seed,
    'host_name', r.host_name, 'guest_name', r.guest_name);
end $$;

create or replace function public.duel_join(p_code text, p_name text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.duel_rooms;
begin
  select * into r from public.duel_rooms where code = upper(trim(p_code)) and expires_at > now() for update;
  if not found then raise exception 'sala não encontrada'; end if;
  if r.guest_token is not null then raise exception 'sala cheia'; end if;
  update public.duel_rooms set
    guest_name = left(coalesce(nullif(trim(p_name), ''), 'Jogador 2'), 16),
    guest_token = gen_random_uuid(), updated_at = now()
  where code = r.code returning * into r;
  return jsonb_build_object('code', r.code, 'token', r.guest_token, 'role', 1,
    'lvl', r.lvl, 'base', r.base, 'round', r.round, 'my_seed', r.guest_seed,
    'host_name', r.host_name, 'guest_name', r.guest_name);
end $$;

create or replace function public.duel_state(p_code text, p_token uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.duel_rooms; me integer; done boolean;
begin
  select * into r from public.duel_rooms where code = upper(trim(p_code)) and expires_at > now();
  if not found then raise exception 'sala não encontrada'; end if;
  me := case when p_token = r.host_token then 0 when p_token = r.guest_token then 1 else -1 end;
  if me < 0 then raise exception 'sem acesso a esta sala'; end if;
  done := r.host_time is not null and r.guest_time is not null;
  return jsonb_build_object(
    'code', r.code, 'role', me, 'lvl', r.lvl, 'base', r.base, 'round', r.round,
    'my_seed', case when me = 0 then r.host_seed else r.guest_seed end,
    'host_name', r.host_name, 'guest_name', r.guest_name,
    'host_score', r.host_score, 'guest_score', r.guest_score,
    'me_done', case when me = 0 then r.host_time is not null else r.guest_time is not null end,
    'opp_done', case when me = 0 then r.guest_time is not null else r.host_time is not null end,
    'both_done', done,
    -- resultado só é revelado quando os dois terminam (tempo lacrado)
    'host_time', case when done then r.host_time end,
    'guest_time', case when done then r.guest_time end,
    'host_moves', case when done then r.host_moves end,
    'guest_moves', case when done then r.guest_moves end,
    'host_undos', case when done then r.host_undos end,
    'guest_undos', case when done then r.guest_undos end,
    'host_ideal', case when done then r.host_ideal end,
    'guest_ideal', case when done then r.guest_ideal end);
end $$;

create or replace function public.duel_submit(p_code text, p_token uuid, p_time bigint, p_moves integer, p_undos integer, p_ideal integer)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.duel_rooms; adj_h bigint; adj_g bigint;
begin
  select * into r from public.duel_rooms where code = upper(trim(p_code)) and expires_at > now() for update;
  if not found then raise exception 'sala não encontrada'; end if;
  if p_token = r.host_token then
    if r.host_time is not null then raise exception 'resultado já enviado'; end if;
    update public.duel_rooms set host_time = least(greatest(p_time, 0), 3600000),
      host_moves = least(greatest(p_moves, 0), 500), host_undos = least(greatest(p_undos, 0), 500),
      host_ideal = least(greatest(p_ideal, 0), 30), updated_at = now()
    where code = r.code returning * into r;
  elsif p_token = r.guest_token then
    if r.guest_time is not null then raise exception 'resultado já enviado'; end if;
    update public.duel_rooms set guest_time = least(greatest(p_time, 0), 3600000),
      guest_moves = least(greatest(p_moves, 0), 500), guest_undos = least(greatest(p_undos, 0), 500),
      guest_ideal = least(greatest(p_ideal, 0), 30), updated_at = now()
    where code = r.code returning * into r;
  else raise exception 'sem acesso a esta sala'; end if;
  if r.host_time is not null and r.guest_time is not null and not r.scored then
    adj_h := r.host_time + greatest(0, r.host_moves - r.host_ideal) * 2000 + r.host_undos * 1000;
    adj_g := r.guest_time + greatest(0, r.guest_moves - r.guest_ideal) * 2000 + r.guest_undos * 1000;
    update public.duel_rooms set scored = true,
      host_score = host_score + case when adj_h < adj_g then 1 else 0 end,
      guest_score = guest_score + case when adj_g < adj_h then 1 else 0 end,
      updated_at = now()
    where code = r.code;
  end if;
  return public.duel_state(p_code, p_token);
end $$;

create or replace function public.duel_rematch(p_code text, p_token uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.duel_rooms;
begin
  select * into r from public.duel_rooms where code = upper(trim(p_code)) and expires_at > now() for update;
  if not found then raise exception 'sala não encontrada'; end if;
  if p_token not in (r.host_token, r.guest_token) then raise exception 'sem acesso a esta sala'; end if;
  if r.host_time is not null and r.guest_time is not null then
    update public.duel_rooms set round = round + 1,
      lvl = base + floor(random() * 4)::int,
      host_seed = floor(random() * 2147483647)::bigint,
      guest_seed = floor(random() * 2147483647)::bigint,
      host_time = null, guest_time = null, host_moves = null, guest_moves = null,
      host_undos = null, guest_undos = null, host_ideal = null, guest_ideal = null,
      scored = false, updated_at = now(), expires_at = now() + interval '7 days'
    where code = r.code;
  end if;
  return public.duel_state(p_code, p_token);
end $$;

revoke all on function public.duel_new_code() from public, anon, authenticated;
grant execute on function public.duel_create(text, integer) to anon, authenticated;
grant execute on function public.duel_join(text, text) to anon, authenticated;
grant execute on function public.duel_state(text, uuid) to anon, authenticated;
grant execute on function public.duel_submit(text, uuid, bigint, integer, integer, integer) to anon, authenticated;
grant execute on function public.duel_rematch(text, uuid) to anon, authenticated;
