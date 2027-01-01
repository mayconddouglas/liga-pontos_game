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
