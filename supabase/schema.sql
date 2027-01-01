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
    'guest_joined', r.guest_token is not null,
    'opp_prog', case when p_token = r.host_token then r.guest_prog else r.host_prog end,
    'host_score', r.host_score, 'guest_score', r.guest_score,
    'me_done', case when me = 0 then r.host_time is not null else r.guest_time is not null end,
    'opp_done', case when me = 0 then r.guest_time is not null else r.host_time is not null end,
    'both_done', done, 'rematch_by', r.rematch_by,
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

-- Social (login opcional): perfil com @nick único, amizades e presente de
-- moedas. Acesso só por RPC security definer com auth.uid(); tabelas sem
-- policies. Perfil/estatísticas só aparecem para amigos aceitos.
create table if not exists public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  nick text not null unique check (nick ~ '^[a-z0-9_]{3,16}$'),
  created_at timestamptz not null default now()
);
create table if not exists public.friendships (
  requester uuid not null references auth.users(id) on delete cascade,
  addressee uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted')),
  created_at timestamptz not null default now(),
  primary key (requester, addressee),
  check (requester <> addressee)
);
create table if not exists public.coin_gifts (
  id bigint generated always as identity primary key,
  sender uuid not null references auth.users(id) on delete cascade,
  receiver uuid not null references auth.users(id) on delete cascade,
  amount integer not null check (amount between 1 and 100),
  claimed boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.profiles enable row level security;
alter table public.friendships enable row level security;
alter table public.coin_gifts enable row level security;

create or replace function public.profile_me() returns jsonb
language sql security definer set search_path = public as $$
  select jsonb_build_object('nick', nick) from public.profiles where user_id = auth.uid()
$$;

create or replace function public.profile_set(p_nick text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare n text := lower(trim(p_nick));
begin
  if auth.uid() is null then raise exception 'faça login primeiro'; end if;
  if n !~ '^[a-z0-9_]{3,16}$' then raise exception 'nick inválido: use 3 a 16 letras minúsculas, números ou _'; end if;
  if exists (select 1 from public.profiles where nick = n and user_id <> auth.uid()) then
    raise exception 'esse nick já está em uso';
  end if;
  -- primeiro nick é grátis; trocar depois exige recorde de 50.000 pontos na Corrida
  if exists (select 1 from public.profiles where user_id = auth.uid() and nick <> n) then
    if coalesce((select score from public.rush_leaderboard where user_id = auth.uid()), 0) < 50000 then
      raise exception 'trocar de nick exige 50.000 pontos de recorde na Corrida pelo Ranking (seu recorde atual: %)',
        coalesce((select score from public.rush_leaderboard where user_id = auth.uid()), 0);
    end if;
  end if;
  insert into public.profiles (user_id, nick) values (auth.uid(), n)
  on conflict (user_id) do update set nick = excluded.nick;
  return jsonb_build_object('nick', n);
end $$;

create or replace function public.friend_search(p_nick text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare t uuid; rel text;
begin
  if auth.uid() is null then raise exception 'faça login primeiro'; end if;
  select user_id into t from public.profiles where nick = lower(trim(p_nick));
  if t is null then return jsonb_build_object('found', false); end if;
  if t = auth.uid() then return jsonb_build_object('found', true, 'nick', lower(trim(p_nick)), 'relation', 'me'); end if;
  select case when status = 'accepted' then 'friends'
              when requester = auth.uid() then 'sent' else 'received' end
    into rel from public.friendships
   where (requester = auth.uid() and addressee = t) or (requester = t and addressee = auth.uid());
  return jsonb_build_object('found', true, 'nick', lower(trim(p_nick)), 'relation', coalesce(rel, 'none'));
end $$;

create or replace function public.friend_request(p_nick text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare t uuid;
begin
  if auth.uid() is null then raise exception 'faça login primeiro'; end if;
  if not exists (select 1 from public.profiles where user_id = auth.uid()) then
    raise exception 'crie seu nick primeiro';
  end if;
  select user_id into t from public.profiles where nick = lower(trim(p_nick));
  if t is null then raise exception 'nick não encontrado'; end if;
  if t = auth.uid() then raise exception 'você não pode adicionar a si mesmo'; end if;
  if exists (select 1 from public.friendships where requester = t and addressee = auth.uid() and status = 'pending') then
    update public.friendships set status = 'accepted', accepted_at = now(), seen_by_requester = false where requester = t and addressee = auth.uid();
    return jsonb_build_object('relation', 'friends');
  end if;
  insert into public.friendships (requester, addressee) values (auth.uid(), t)
  on conflict (requester, addressee) do nothing;
  return public.friend_search(p_nick);
end $$;

create or replace function public.friend_respond(p_nick text, p_accept boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare t uuid;
begin
  select user_id into t from public.profiles where nick = lower(trim(p_nick));
  if t is null then raise exception 'nick não encontrado'; end if;
  if p_accept then
    update public.friendships set status = 'accepted'
     where requester = t and addressee = auth.uid() and status = 'pending';
  else
    delete from public.friendships
     where ((requester = t and addressee = auth.uid()) or (requester = auth.uid() and addressee = t));
  end if;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.friend_list() returns jsonb
language sql security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by x->>'nick'), '[]'::jsonb) from (
    select jsonb_build_object(
      'nick', p.nick,
      'avatar', p.avatar_url,
      'fase', coalesce(gs.best, 1),
      'estrelas', coalesce((select sum(v::int) from jsonb_each_text(gs.got) as e(k, v)), lb.stars, 0),
      'conquistas', coalesce(case when jsonb_typeof(gs.cfg->'ach') = 'array' then jsonb_array_length(gs.cfg->'ach') end, 0),
      'sequencia', coalesce(nullif((gs.cfg->>'str')::int, 0), lb.streak, 0),
      'corrida', coalesce(rl.score, 0),
      'online', coalesce(p.last_seen > now() - interval '2 minutes', false),
      'visto', p.last_seen
    ) as x
    from public.friendships f
    join public.profiles p on p.user_id = case when f.requester = auth.uid() then f.addressee else f.requester end
    left join public.game_saves gs on gs.user_id = p.user_id
    left join public.leaderboard lb on lb.user_id = p.user_id
    left join public.rush_leaderboard rl on rl.user_id = p.user_id
    where f.status = 'accepted' and auth.uid() in (f.requester, f.addressee)
  ) s
$$;

create or replace function public.friend_requests() returns jsonb
language sql security definer set search_path = public as $$
  select coalesce(jsonb_agg(p.nick order by f.created_at), '[]'::jsonb)
  from public.friendships f
  join public.profiles p on p.user_id = f.requester
  where f.addressee = auth.uid() and f.status = 'pending'
$$;

create or replace function public.coin_send(p_nick text, p_amount integer) returns jsonb
language plpgsql security definer set search_path = public as $$
declare t uuid; bal integer; sent_today integer;
begin
  if auth.uid() is null then raise exception 'faça login primeiro'; end if;
  if p_amount < 1 or p_amount > 100 then raise exception 'envie de 1 a 100 moedas por vez'; end if;
  select user_id into t from public.profiles where nick = lower(trim(p_nick));
  if t is null then raise exception 'nick não encontrado'; end if;
  if not exists (select 1 from public.friendships where status = 'accepted'
                 and ((requester = auth.uid() and addressee = t) or (requester = t and addressee = auth.uid()))) then
    raise exception 'só dá para enviar moedas para amigos';
  end if;
  select coalesce(sum(amount), 0) into sent_today from public.coin_gifts
   where sender = auth.uid() and created_at >= date_trunc('day', now());
  if sent_today + p_amount > 100 then raise exception 'limite de 100 moedas enviadas por dia'; end if;
  select coalesce((wal->>'c')::int, 0) into bal from public.game_saves where user_id = auth.uid() for update;
  if bal is null or bal < p_amount then raise exception 'moedas insuficientes na conta (jogue um pouco e tente de novo)'; end if;
  update public.game_saves
     set wal = jsonb_set(wal, '{c}', to_jsonb(bal - p_amount)), updated_at = now()
   where user_id = auth.uid();
  insert into public.coin_gifts (sender, receiver, amount) values (auth.uid(), t, p_amount);
  return jsonb_build_object('ok', true, 'saldo', bal - p_amount);
end $$;

create or replace function public.coin_claim() returns jsonb
language plpgsql security definer set search_path = public as $$
declare total integer; quem jsonb;
begin
  if auth.uid() is null then raise exception 'faça login primeiro'; end if;
  select coalesce(sum(g.amount), 0),
         coalesce(jsonb_agg(jsonb_build_object('de', p.nick, 'amount', g.amount)), '[]'::jsonb)
    into total, quem
    from public.coin_gifts g
    left join public.profiles p on p.user_id = g.sender
   where g.receiver = auth.uid() and not g.claimed;
  update public.coin_gifts set claimed = true where receiver = auth.uid() and not claimed;
  return jsonb_build_object('total', total, 'presentes', quem);
end $$;

grant execute on function public.profile_me() to authenticated;
grant execute on function public.profile_set(text) to authenticated;
grant execute on function public.friend_search(text) to authenticated;
grant execute on function public.friend_request(text) to authenticated;
grant execute on function public.friend_respond(text, boolean) to authenticated;
grant execute on function public.friend_list() to authenticated;
grant execute on function public.friend_requests() to authenticated;
grant execute on function public.coin_send(text, integer) to authenticated;
grant execute on function public.coin_claim() to authenticated;

-- Notificações: pedidos de amizade pendentes + presentes de moedas a resgatar
create or replace function public.notifications() returns jsonb
language sql security definer set search_path = public as $$
  select jsonb_build_object(
    'pedidos', coalesce((select jsonb_agg(p.nick order by f.created_at)
      from public.friendships f join public.profiles p on p.user_id = f.requester
      where f.addressee = auth.uid() and f.status = 'pending'), '[]'::jsonb),
    'presentes', coalesce((select jsonb_agg(jsonb_build_object('de', p.nick, 'amount', g.amount) order by g.created_at)
      from public.coin_gifts g left join public.profiles p on p.user_id = g.sender
      where g.receiver = auth.uid() and not g.claimed), '[]'::jsonb),
    'total', (select count(*) from public.friendships where addressee = auth.uid() and status = 'pending')
           + (select count(*) from public.coin_gifts where receiver = auth.uid() and not claimed)
  )
$$;
grant execute on function public.notifications() to authenticated;

-- Desafio direto: desafiar um amigo cai como notificação para ele aceitar
alter table public.duel_rooms add column if not exists host_user uuid references auth.users(id) on delete set null;
alter table public.duel_rooms add column if not exists guest_user uuid references auth.users(id) on delete set null;

create or replace function public.duel_challenge(p_nick text, p_base integer)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.duel_rooms; t uuid; meu text;
begin
  if auth.uid() is null then raise exception 'faça login primeiro'; end if;
  if p_base not in (1, 9, 21) then raise exception 'dificuldade inválida'; end if;
  select nick into meu from public.profiles where user_id = auth.uid();
  if meu is null then raise exception 'crie seu nick primeiro'; end if;
  select user_id into t from public.profiles where nick = lower(trim(p_nick));
  if t is null then raise exception 'nick não encontrado'; end if;
  if not exists (select 1 from public.friendships where status = 'accepted'
                 and ((requester = auth.uid() and addressee = t) or (requester = t and addressee = auth.uid()))) then
    raise exception 'só dá para desafiar amigos';
  end if;
  delete from public.duel_rooms where expires_at < now();
  insert into public.duel_rooms (code, base, lvl, host_name, guest_name, host_token, host_seed, guest_seed, host_user, guest_user)
  values (public.duel_new_code(), p_base, p_base + floor(random() * 4)::int,
          meu, lower(trim(p_nick)), gen_random_uuid(),
          floor(random() * 2147483647)::bigint, floor(random() * 2147483647)::bigint,
          auth.uid(), t)
  returning * into r;
  return jsonb_build_object('code', r.code, 'token', r.host_token, 'role', 0,
    'lvl', r.lvl, 'base', r.base, 'round', r.round, 'my_seed', r.host_seed,
    'host_name', r.host_name, 'guest_name', r.guest_name);
end $$;

create or replace function public.duel_accept(p_code text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.duel_rooms;
begin
  if auth.uid() is null then raise exception 'faça login primeiro'; end if;
  select * into r from public.duel_rooms
   where code = upper(trim(p_code)) and guest_user = auth.uid() and expires_at > now() for update;
  if not found then raise exception 'desafio não encontrado'; end if;
  if r.guest_token is null then
    update public.duel_rooms set guest_token = gen_random_uuid(), updated_at = now()
     where code = r.code returning * into r;
  end if;
  return jsonb_build_object('code', r.code, 'token', r.guest_token, 'role', 1,
    'lvl', r.lvl, 'base', r.base, 'round', r.round, 'my_seed', r.guest_seed,
    'host_name', r.host_name, 'guest_name', r.guest_name);
end $$;

create or replace function public.notifications() returns jsonb
language sql security definer set search_path = public as $$
  select jsonb_build_object(
    'pedidos', coalesce((select jsonb_agg(p.nick order by f.created_at)
      from public.friendships f join public.profiles p on p.user_id = f.requester
      where f.addressee = auth.uid() and f.status = 'pending'), '[]'::jsonb),
    'presentes', coalesce((select jsonb_agg(jsonb_build_object('de', p.nick, 'amount', g.amount) order by g.created_at)
      from public.coin_gifts g left join public.profiles p on p.user_id = g.sender
      where g.receiver = auth.uid() and not g.claimed), '[]'::jsonb),
    'desafios', coalesce((select jsonb_agg(jsonb_build_object('code', d.code, 'de', d.host_name, 'base', d.base) order by d.created_at)
      from public.duel_rooms d
      where d.guest_user = auth.uid() and d.guest_token is null and d.expires_at > now()), '[]'::jsonb),
    'total', (select count(*) from public.friendships where addressee = auth.uid() and status = 'pending')
           + (select count(*) from public.coin_gifts where receiver = auth.uid() and not claimed)
           + (select count(*) from public.duel_rooms where guest_user = auth.uid() and guest_token is null and expires_at > now())
  )
$$;

grant execute on function public.duel_challenge(text, integer) to authenticated;
grant execute on function public.duel_accept(text) to authenticated;
grant execute on function public.notifications() to authenticated;

-- Aviso de amizade aceita no sino (some depois de visto)
alter table public.friendships add column if not exists accepted_at timestamptz;
alter table public.friendships add column if not exists seen_by_requester boolean not null default true;

create or replace function public.friend_respond(p_nick text, p_accept boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare t uuid;
begin
  select user_id into t from public.profiles where nick = lower(trim(p_nick));
  if t is null then raise exception 'nick não encontrado'; end if;
  if p_accept then
    update public.friendships set status = 'accepted', accepted_at = now(), seen_by_requester = false
     where requester = t and addressee = auth.uid() and status = 'pending';
  else
    delete from public.friendships
     where ((requester = t and addressee = auth.uid()) or (requester = auth.uid() and addressee = t));
  end if;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.notifications_seen() returns jsonb
language sql security definer set search_path = public as $$
  update public.friendships set seen_by_requester = true
   where requester = auth.uid() and status = 'accepted' and not seen_by_requester
  returning jsonb_build_object('ok', true)
$$;

create or replace function public.notifications() returns jsonb
language sql security definer set search_path = public as $$
  select jsonb_build_object(
    'pedidos', coalesce((select jsonb_agg(p.nick order by f.created_at)
      from public.friendships f join public.profiles p on p.user_id = f.requester
      where f.addressee = auth.uid() and f.status = 'pending'), '[]'::jsonb),
    'aceitas', coalesce((select jsonb_agg(p.nick order by f.accepted_at)
      from public.friendships f join public.profiles p on p.user_id = f.addressee
      where f.requester = auth.uid() and f.status = 'accepted' and not f.seen_by_requester), '[]'::jsonb),
    'presentes', coalesce((select jsonb_agg(jsonb_build_object('de', p.nick, 'amount', g.amount) order by g.created_at)
      from public.coin_gifts g left join public.profiles p on p.user_id = g.sender
      where g.receiver = auth.uid() and not g.claimed), '[]'::jsonb),
    'desafios', coalesce((select jsonb_agg(jsonb_build_object('code', d.code, 'de', d.host_name, 'base', d.base) order by d.created_at)
      from public.duel_rooms d
      where d.guest_user = auth.uid() and d.guest_token is null and d.expires_at > now()), '[]'::jsonb),
    'total', (select count(*) from public.friendships where addressee = auth.uid() and status = 'pending')
           + (select count(*) from public.friendships where requester = auth.uid() and status = 'accepted' and not seen_by_requester)
           + (select count(*) from public.coin_gifts where receiver = auth.uid() and not claimed)
           + (select count(*) from public.duel_rooms where guest_user = auth.uid() and guest_token is null and expires_at > now())
  )
$$;

grant execute on function public.friend_respond(text, boolean) to authenticated;
grant execute on function public.notifications_seen() to authenticated;
grant execute on function public.notifications() to authenticated;

-- Presença: online agora / última vez visto (só amigos veem)
alter table public.profiles add column if not exists last_seen timestamptz;

create or replace function public.presence_ping() returns jsonb
language sql security definer set search_path = public as $$
  update public.profiles set last_seen = now() where user_id = auth.uid()
  returning jsonb_build_object('ok', true)
$$;
grant execute on function public.presence_ping() to authenticated;

-- Ranking da campanha: só amigos que se seguem (+ você)
create or replace function public.campaign_friends_rank() returns jsonb
language sql security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by (x->>'fase')::int desc, (x->>'estrelas')::int desc), '[]'::jsonb)
  from (
    select jsonb_build_object(
      'user_id', p.user_id, 'nick', p.nick,
      'avatar', p.avatar_url,
      'fase', coalesce(gs.best, 1),
      'estrelas', coalesce((select sum(v::int) from jsonb_each_text(coalesce(gs.got, '{}'::jsonb)) as e(k, v)), 0),
      'sequencia', coalesce((gs.cfg->>'str')::int, 0),
      'online', coalesce(p.last_seen > now() - interval '2 minutes', false)
    ) as x
    from public.profiles p
    left join public.game_saves gs on gs.user_id = p.user_id
    where p.user_id = auth.uid()
       or exists (select 1 from public.friendships f where f.status = 'accepted'
                  and ((f.requester = auth.uid() and f.addressee = p.user_id)
                    or (f.requester = p.user_id and f.addressee = auth.uid())))
  ) s
$$;
grant execute on function public.campaign_friends_rank() to authenticated;

-- Ranking da Corrida: todos os perfis cadastrados que já jogaram
create or replace function public.rush_rank_all() returns jsonb
language sql security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by (x->>'score')::int desc), '[]'::jsonb)
  from (
    select jsonb_build_object(
      'user_id', rl.user_id, 'nick', p.nick, 'score', rl.score,
      'stages', rl.stages, 'best_combo', rl.best_combo
    ) as x
    from public.rush_leaderboard rl
    join public.profiles p on p.user_id = rl.user_id
    order by rl.score desc limit 20
  ) s
$$;
grant execute on function public.rush_rank_all() to anon, authenticated;

-- Espectador do duelo: progresso ao vivo do tabuleiro de cada um
alter table public.duel_rooms add column if not exists host_prog jsonb;
alter table public.duel_rooms add column if not exists guest_prog jsonb;

create or replace function public.duel_progress(p_code text, p_token uuid, p_prog jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.duel_rooms;
begin
  select * into r from public.duel_rooms where code = upper(trim(p_code)) for update;
  if not found then raise exception 'sala não encontrada'; end if;
  if p_token = r.host_token then
    update public.duel_rooms set host_prog = p_prog, updated_at = now() where code = r.code;
  elsif p_token = r.guest_token then
    update public.duel_rooms set guest_prog = p_prog, updated_at = now() where code = r.code;
  else
    raise exception 'token inválido';
  end if;
  return jsonb_build_object('ok', true);
end $$;
grant execute on function public.duel_progress(text, uuid, jsonb) to anon, authenticated;

-- Desafio em tempo real: recusar e saber quando o rival aceitou
create or replace function public.duel_decline(p_code text) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  delete from public.duel_rooms
   where code = upper(trim(p_code)) and guest_user = auth.uid() and guest_token is null;
  return jsonb_build_object('ok', true);
end $$;
grant execute on function public.duel_decline(text) to authenticated;

create or replace function public.my_accepted_challenges() returns jsonb
language sql security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'code', d.code, 'token', d.host_token, 'role', 0, 'lvl', d.lvl, 'base', d.base,
    'round', d.round, 'my_seed', d.host_seed, 'host_name', d.host_name, 'guest_name', d.guest_name
  ) order by d.created_at desc), '[]'::jsonb)
  from public.duel_rooms d
  where d.host_user = auth.uid() and d.guest_token is not null
    and d.host_time is null and d.created_at > now() - interval '15 minutes'
$$;
grant execute on function public.my_accepted_challenges() to authenticated;

-- Etapa 1 da 1.5 (24/12/2026): blindagem do servidor.
-- O cliente calcula, mas o banco confere plausibilidade e apara excessos:
-- adulterar valores no navegador não infla ranking nem saldo.
create or replace function public.sanitize_rush()
returns trigger language plpgsql as $$
begin
  new.stages := least(greatest(new.stages,0),60);
  new.best_combo := least(greatest(new.best_combo,0),new.stages+1);
  -- teto generoso por fase vencida (recorde real: ~1.800 pts/fase)
  new.score := least(greatest(new.score,0), new.stages*5000);
  return new;
end $$;
drop trigger if exists trg_sanitize_rush on public.rush_leaderboard;
create trigger trg_sanitize_rush before insert or update on public.rush_leaderboard
  for each row execute function public.sanitize_rush();

create or replace function public.sanitize_leaderboard()
returns trigger language plpgsql as $$
begin
  new.best := least(greatest(new.best,1),101);
  new.stars := least(greatest(new.stars,0),300);
  new.streak := least(greatest(new.streak,0),366);
  return new;
end $$;
drop trigger if exists trg_sanitize_leaderboard on public.leaderboard;
create trigger trg_sanitize_leaderboard before insert or update on public.leaderboard
  for each row execute function public.sanitize_leaderboard();

create or replace function public.sanitize_save()
returns trigger language plpgsql as $$
declare c numeric;
begin
  new.best := least(greatest(new.best,1),101);
  new.hints := least(greatest(new.hints,0),999);
  c := coalesce((new.wal->>'c')::numeric,0);
  if c < 0 or c > 100000 then
    new.wal := jsonb_set(new.wal,'{c}',to_jsonb(least(greatest(c,0),100000)));
  end if;
  return new;
end $$;
drop trigger if exists trg_sanitize_save on public.game_saves;
create trigger trg_sanitize_save before insert or update on public.game_saves
  for each row execute function public.sanitize_save();

-- Revisão de segurança 24/12/2026 (antes da Etapa 2):
-- 1) Supabase concede privilégios amplos por padrão; RLS protege linhas,
--    mas TRUNCATE/REFERENCES/TRIGGER não devem ficar com anon/authenticated.
revoke all on public.duel_rooms, public.profiles, public.friendships, public.coin_gifts from anon, authenticated;
revoke truncate, references, trigger on public.game_saves, public.leaderboard, public.rush_leaderboard from anon, authenticated;
revoke insert, update, delete on public.game_saves from anon;
revoke insert, update, delete on public.leaderboard, public.rush_leaderboard from anon;
-- 2) coin_claim atômico: resgate simultâneo não duplica presente.
create or replace function public.coin_claim() returns jsonb
language plpgsql security definer set search_path = public as $$
declare total integer; quem jsonb;
begin
  if auth.uid() is null then raise exception 'faça login primeiro'; end if;
  with resgatados as (
    update public.coin_gifts set claimed = true
     where receiver = auth.uid() and not claimed
    returning sender, amount
  )
  select coalesce(sum(r.amount),0),
         coalesce(jsonb_agg(jsonb_build_object('de', p.nick, 'amount', r.amount)),'[]'::jsonb)
    into total, quem
    from resgatados r left join public.profiles p on p.user_id = r.sender;
  return jsonb_build_object('total', total, 'presentes', quem);
end $$;
grant execute on function public.coin_claim() to authenticated;
-- 3) sanitize_save tolera wal.c não-numérico sem quebrar a sincronização.
create or replace function public.sanitize_save()
returns trigger language plpgsql as $$
declare c numeric;
begin
  new.best := least(greatest(new.best,1),101);
  new.hints := least(greatest(new.hints,0),999);
  if coalesce(new.wal->>'c','') ~ '^-?[0-9]+(\.[0-9]+)?$' then
    c := (new.wal->>'c')::numeric;
    if c < 0 or c > 100000 then
      new.wal := jsonb_set(new.wal,'{c}',to_jsonb(least(greatest(c,0),100000)));
    end if;
  else
    new.wal := jsonb_set(coalesce(new.wal,'{}'::jsonb),'{c}','0'::jsonb);
  end if;
  return new;
end $$;

-- Etapa 3 da 1.5: medição mínima e anônima (sem dado pessoal).
create table if not exists public.analytics_events (
  id bigint generated always as identity primary key,
  event text not null check (event in ('open_day','daily_done','rush_done','duel_done')),
  day date not null default current_date,
  created_at timestamptz not null default now()
);
alter table public.analytics_events enable row level security;
revoke all on public.analytics_events from anon, authenticated;
create or replace function public.track_event(p_event text) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if p_event not in ('open_day','daily_done','rush_done','duel_done') then
    raise exception 'evento inválido';
  end if;
  insert into public.analytics_events (event) values (p_event);
  return jsonb_build_object('ok', true);
end $$;
grant execute on function public.track_event(text) to anon, authenticated;

-- Duelo online: mesmo tabuleiro para os dois (simultâneo e cego)
create or replace function public.duel_same_board() returns trigger language plpgsql as $$
begin new.guest_seed := new.host_seed; return new; end $$;
drop trigger if exists duel_same_board_trg on public.duel_rooms;
create trigger duel_same_board_trg before insert or update of host_seed, guest_seed on public.duel_rooms
for each row execute function public.duel_same_board();

-- Variedade total de tabuleiros no duelo

create or replace function public.duel_variety() returns trigger language plpgsql as $$
begin
  -- variedade total: sorteia a fase dentro da faixa inteira da dificuldade
  if new.base=1 then new.lvl := 1 + floor(random()*20)::int;
  elsif new.base=9 then new.lvl := 21 + floor(random()*40)::int;
  else new.lvl := 61 + floor(random()*40)::int;
  end if;
  return new;
end $$;
drop trigger if exists duel_variety_trg on public.duel_rooms;
create trigger duel_variety_trg before insert or update of round on public.duel_rooms
for each row execute function public.duel_variety();

-- foto do Google no perfil (2026-12-30)
alter table public.profiles add column if not exists avatar_url text;
create or replace function public.profile_avatar(p_url text) returns jsonb language plpgsql security definer set search_path=public as $$ begin if auth.uid() is null then raise exception 'login'; end if; if p_url is not null and p_url !~ '^https://' then raise exception 'url invalida'; end if; update public.profiles set avatar_url=p_url where user_id=auth.uid(); return jsonb_build_object('ok',true); end $$;
grant execute on function public.profile_avatar(text) to authenticated;

-- Liga Pontos — temporada mensal de verdade da Corrida (2027-01-01)
-- Decisão do Maycon: arquiva dezembro de 2026 e zera janeiro de 2027.
-- rush_leaderboard continua sendo o RECORDE HISTÓRICO (títulos, troca de
-- nick e lista de amigos leem dele). O placar do mês vive em
-- rush_season_scores, uma linha por jogador por temporada ('YYYY-MM',
-- fuso America/Sao_Paulo). Mês que vira fica arquivado com o campeão;
-- mês novo começa zerado porque ainda não tem linhas. Sem prêmio
-- automático. Idempotente: pode rodar mais de uma vez sem duplicar nem
-- apagar histórico.

create table if not exists public.rush_seasons (
  season text primary key check (season ~ '^\d{4}-\d{2}$'),
  archived_at timestamptz,
  champion_user_id uuid references auth.users (id) on delete set null,
  champion_nick text,
  champion_score integer,
  created_at timestamptz not null default now()
);

create table if not exists public.rush_season_scores (
  season text not null references public.rush_seasons (season),
  user_id uuid not null references auth.users (id) on delete cascade,
  nick text not null check (char_length(nick) between 2 and 18),
  score integer not null default 0 check (score >= 0 and score <= 9999999),
  stages integer not null default 0 check (stages >= 0 and stages <= 9999),
  best_combo integer not null default 0 check (best_combo >= 0 and best_combo <= 999),
  updated_at timestamptz not null default now(),
  primary key (season, user_id)
);
create index if not exists rush_season_scores_rank_idx
  on public.rush_season_scores (season, score desc);

alter table public.rush_seasons enable row level security;
alter table public.rush_season_scores enable row level security;
-- Acesso só pelas RPCs abaixo (security definer), igual a profiles.
revoke all on public.rush_seasons, public.rush_season_scores from anon, authenticated;

-- Mesmo teto anti-trapaça do recorde histórico.
drop trigger if exists trg_sanitize_rush_season on public.rush_season_scores;
create trigger trg_sanitize_rush_season before insert or update on public.rush_season_scores
  for each row execute function public.sanitize_rush();

create or replace function public.rush_current_season() returns text
language sql stable as $$
  select to_char(now() at time zone 'America/Sao_Paulo', 'YYYY-MM')
$$;

-- Virada mensal idempotente: garante a temporada atual e arquiva (uma
-- única vez) toda temporada passada ainda aberta, registrando o campeão.
create or replace function public.rush_ensure_seasons() returns text
language plpgsql security definer set search_path = public as $$
declare cur text := public.rush_current_season();
begin
  insert into public.rush_seasons (season) values (cur)
  on conflict (season) do nothing;
  update public.rush_seasons s
     set archived_at = now(),
         champion_user_id = (select user_id from public.rush_season_scores
                              where season = s.season
                              order by score desc, stages desc, updated_at asc limit 1),
         champion_nick = (select nick from public.rush_season_scores
                           where season = s.season
                           order by score desc, stages desc, updated_at asc limit 1),
         champion_score = (select score from public.rush_season_scores
                            where season = s.season
                            order by score desc, stages desc, updated_at asc limit 1)
   where s.season < cur and s.archived_at is null;
  return cur;
end $$;
revoke all on function public.rush_current_season(), public.rush_ensure_seasons() from public, anon, authenticated;

-- Arquivo de dezembro de 2026: copia o placar acumulado que existia
-- (recorde histórico) como placar da temporada 2026-12, preservando
-- jogador, nick, pontuação, fases e combo. on conflict do nothing:
-- rodar de novo não sobrescreve o arquivo.
insert into public.rush_seasons (season) values ('2026-12')
on conflict (season) do nothing;
insert into public.rush_season_scores (season, user_id, nick, score, stages, best_combo, updated_at)
select '2026-12', rl.user_id, coalesce(p.nick, rl.nick), rl.score, rl.stages, rl.best_combo, rl.updated_at
  from public.rush_leaderboard rl
  left join public.profiles p on p.user_id = rl.user_id
 where rl.score > 0
on conflict (season, user_id) do nothing;

-- Fecha dezembro (campeão registrado) e abre a temporada atual zerada.
select public.rush_ensure_seasons();

-- Ranking da Corrida = temporada atual. hist_score é o recorde
-- histórico, para o título continuar valendo mesmo com o mês zerado.
create or replace function public.rush_rank_all() returns jsonb
language plpgsql security definer set search_path = public as $$
declare cur text := public.rush_ensure_seasons();
begin
  return coalesce((
    select jsonb_agg(x order by (x->>'score')::int desc, (x->>'stages')::int desc)
    from (
      select jsonb_build_object(
        'user_id', ss.user_id, 'nick', p.nick, 'score', ss.score,
        'stages', ss.stages, 'best_combo', ss.best_combo,
        'season', ss.season, 'hist_score', coalesce(rl.score, ss.score)
      ) as x
      from public.rush_season_scores ss
      join public.profiles p on p.user_id = ss.user_id
      left join public.rush_leaderboard rl on rl.user_id = ss.user_id
      where ss.season = cur and ss.score > 0
      order by ss.score desc, ss.stages desc limit 20
    ) s
  ), '[]'::jsonb);
end $$;
grant execute on function public.rush_rank_all() to anon, authenticated;

-- Última temporada arquivada (campeão + top 10), para mostrar no jogo.
create or replace function public.rush_last_season() returns jsonb
language plpgsql security definer set search_path = public as $$
declare cur text := public.rush_ensure_seasons(); prev text;
begin
  select max(season) into prev from public.rush_seasons
   where season < cur and archived_at is not null;
  if prev is null then return null; end if;
  return jsonb_build_object(
    'season', prev,
    'champion', (select jsonb_build_object('nick', champion_nick, 'score', champion_score)
                   from public.rush_seasons where season = prev),
    'top', coalesce((
      select jsonb_agg(x order by (x->>'score')::int desc, (x->>'stages')::int desc)
      from (
        select jsonb_build_object('nick', ss.nick, 'score', ss.score,
                 'stages', ss.stages, 'best_combo', ss.best_combo) as x
        from public.rush_season_scores ss
        where ss.season = prev and ss.score > 0
        order by ss.score desc, ss.stages desc limit 10
      ) s
    ), '[]'::jsonb)
  );
end $$;
grant execute on function public.rush_last_season() to anon, authenticated;

-- Publica um resultado: atualiza o recorde histórico (sempre o maior) e,
-- se p_season, o placar da temporada atual (só o maior do mês). Quem
-- republica o recorde antigo usa p_season=false para não poluir o mês.
create or replace function public.rush_publish(
  p_nick text, p_score integer, p_stages integer, p_best_combo integer,
  p_season boolean default true
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  cur text; n text; st integer; cb integer; sc integer;
begin
  if auth.uid() is null then raise exception 'faça login primeiro'; end if;
  select nick into n from public.profiles where user_id = auth.uid();
  n := coalesce(n, nullif(left(regexp_replace(coalesce(p_nick, ''), '[^a-zA-Z0-9À-ÿ _\-]', '', 'g'), 18), ''));
  if n is null or char_length(n) < 2 then raise exception 'crie seu nick primeiro'; end if;
  st := least(greatest(coalesce(p_stages, 0), 0), 60);
  cb := least(greatest(coalesce(p_best_combo, 0), 0), st + 1);
  sc := least(greatest(coalesce(p_score, 0), 0), st * 5000);
  if sc <= 0 then raise exception 'pontuação vazia'; end if;

  insert into public.rush_leaderboard (user_id, nick, score, stages, best_combo, updated_at)
  values (auth.uid(), n, sc, st, cb, now())
  on conflict (user_id) do update set
    nick = excluded.nick,
    stages = case when excluded.score > public.rush_leaderboard.score then excluded.stages else public.rush_leaderboard.stages end,
    best_combo = case when excluded.score > public.rush_leaderboard.score then excluded.best_combo else public.rush_leaderboard.best_combo end,
    score = greatest(public.rush_leaderboard.score, excluded.score),
    updated_at = now();

  cur := public.rush_ensure_seasons();
  if coalesce(p_season, true) then
    insert into public.rush_season_scores (season, user_id, nick, score, stages, best_combo, updated_at)
    values (cur, auth.uid(), n, sc, st, cb, now())
    on conflict (season, user_id) do update set
      nick = excluded.nick,
      stages = case when excluded.score > public.rush_season_scores.score then excluded.stages else public.rush_season_scores.stages end,
      best_combo = case when excluded.score > public.rush_season_scores.score then excluded.best_combo else public.rush_season_scores.best_combo end,
      score = greatest(public.rush_season_scores.score, excluded.score),
      updated_at = now();
  end if;

  return jsonb_build_object(
    'ok', true, 'season', cur,
    'season_score', (select score from public.rush_season_scores where season = cur and user_id = auth.uid()),
    'hist_score', (select score from public.rush_leaderboard where user_id = auth.uid())
  );
end $$;
grant execute on function public.rush_publish(text, integer, integer, integer, boolean) to authenticated;

-- Remover meu nome: sai da temporada atual e do recorde histórico.
-- Temporadas arquivadas ficam (são o histórico do jogo).
create or replace function public.rush_remove() returns jsonb
language plpgsql security definer set search_path = public as $$
declare cur text := public.rush_ensure_seasons();
begin
  if auth.uid() is null then raise exception 'faça login primeiro'; end if;
  delete from public.rush_season_scores where season = cur and user_id = auth.uid();
  delete from public.rush_leaderboard where user_id = auth.uid();
  return jsonb_build_object('ok', true, 'season', cur);
end $$;
grant execute on function public.rush_remove() to authenticated;
