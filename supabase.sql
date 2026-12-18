-- GoodHunt: base de dados para o Supabase
-- Cola tudo no SQL Editor do Supabase e carrega em "Run".
-- Os jogadores nunca leem as tabelas diretamente: só chamam as funções abaixo,
-- que validam posição e resposta no servidor antes de revelar o posto seguinte.

create table if not exists games (
  id          uuid primary key default gen_random_uuid(),
  code        text unique not null,
  name        text not null,
  radius_m    int  not null default 25 check (radius_m between 5 and 200),
  admin_token uuid not null default gen_random_uuid(),
  created_at  timestamptz not null default now()
);

create table if not exists points (
  id       bigint generated always as identity primary key,
  game_id  uuid not null references games(id) on delete cascade,
  seq      int  not null,
  lat      double precision not null,
  lng      double precision not null,
  question text not null,
  options  jsonb not null,
  correct  int  not null,
  unique (game_id, seq)
);

create table if not exists players (
  id           uuid primary key default gen_random_uuid(),
  game_id      uuid not null references games(id) on delete cascade,
  nickname     text not null check (char_length(nickname) between 1 and 30),
  token        uuid not null unique default gen_random_uuid(),
  step         int  not null default 0,          -- postos já resolvidos
  wrong_count  int  not null default 0,
  locked_until timestamptz,                      -- bloqueio após resposta errada
  started_at   timestamptz not null default now(),
  finished_at  timestamptz
);
-- Código curto que o jogador usa para retomar o jogo noutro telemóvel
alter table players add column if not exists recovery text;

-- Ninguém lê nem escreve nas tabelas diretamente.
alter table games   enable row level security;
alter table points  enable row level security;
alter table players enable row level security;
revoke all on games, points, players from anon, authenticated;

-- Distância em metros (Haversine)
create or replace function _dist_m(lat1 float8, lng1 float8, lat2 float8, lng2 float8)
returns float8 language sql immutable set search_path = '' as $$
  select 2 * 6371000 * asin(sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2) +
    cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lng2 - lng1) / 2), 2)
  ))
$$;

-- Estado do jogador: só revela as coordenadas do posto atual
create or replace function _state(pl players)
returns jsonb language plpgsql security definer set search_path = public as $$
declare g games; t points; total int;
begin
  select * into g from games where id = pl.game_id;
  select count(*) into total from points where game_id = g.id;
  select * into t from points where game_id = g.id and seq = pl.step + 1;
  return jsonb_build_object(
    'token', pl.token, 'nickname', pl.nickname,
    'code', g.code, 'game_name', g.name, 'radius', g.radius_m,
    'total', total, 'step', pl.step,
    'finished', pl.finished_at is not null,
    'started_at', pl.started_at, 'finished_at', pl.finished_at,
    'locked_until', pl.locked_until, 'recovery', pl.recovery,
    'target', case when t.id is null then null
                   else jsonb_build_object('lat', t.lat, 'lng', t.lng) end
  );
end $$;

-- Código de recuperação: 4 caracteres sem letras ou números que se confundam
create or replace function _recovery_code()
returns text language sql volatile set search_path = '' as $$
  select string_agg(substr('ABCDEFGHJKMNPQRSTUVWXYZ23456789', 1 + floor(random() * 31)::int, 1), '')
  from generate_series(1, 4)
$$;

create or replace function create_game(p_name text, p_radius int, p_points jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare g games; c text; i int := 0; p jsonb;
  alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
begin
  if p_points is null or jsonb_array_length(p_points) < 2 then
    raise exception 'São precisos pelo menos 2 postos';
  end if;
  loop
    c := '';
    for k in 1..6 loop
      c := c || substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1);
    end loop;
    exit when not exists (select 1 from games where code = c);
  end loop;
  insert into games (code, name, radius_m)
  values (c, coalesce(nullif(trim(p_name), ''), 'Caça ao tesouro'), coalesce(p_radius, 25))
  returning * into g;
  for p in select value from jsonb_array_elements(p_points) loop
    i := i + 1;
    insert into points (game_id, seq, lat, lng, question, options, correct)
    values (g.id, i, (p->>'lat')::float8, (p->>'lng')::float8,
            p->>'question', p->'options', (p->>'correct')::int);
  end loop;
  return jsonb_build_object('code', g.code, 'admin_token', g.admin_token, 'name', g.name);
end $$;

create or replace function join_game(p_code text, p_nickname text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare g games; pl players;
begin
  select * into g from games where code = upper(trim(p_code));
  if not found then raise exception 'Código de jogo não encontrado'; end if;
  if coalesce(trim(p_nickname), '') = '' then raise exception 'Indica o teu nome'; end if;
  insert into players (game_id, nickname, recovery)
  values (g.id, left(trim(p_nickname), 30), _recovery_code())
  returning * into pl;
  return _state(pl);
end $$;

create or replace function get_state(p_token uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare pl players;
begin
  select * into pl from players where token = p_token;
  if not found then raise exception 'Jogador desconhecido'; end if;
  if pl.recovery is null then   -- jogadores que entraram antes de haver código
    update players set recovery = _recovery_code() where id = pl.id returning * into pl;
  end if;
  return _state(pl);
end $$;

-- Retomar noutro telemóvel: código do jogo + nome + código de recuperação
create or replace function recover_player(p_code text, p_nickname text, p_recovery text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare pl players;
begin
  select p.* into pl from players p join games g on g.id = p.game_id
  where g.code = upper(trim(p_code))
    and lower(p.nickname) = lower(left(trim(p_nickname), 30))
    and p.recovery = upper(trim(p_recovery))
  order by p.started_at desc limit 1;
  if not found then raise exception 'Nome ou código de recuperação errados'; end if;
  return _state(pl);
end $$;

-- O jogador diz "cheguei": o servidor mede a distância e só então mostra a pergunta
create or replace function check_in(p_token uuid, p_lat float8, p_lng float8)
returns jsonb language plpgsql security definer set search_path = public as $$
declare pl players; g games; t points; d float8;
begin
  select * into pl from players where token = p_token;
  if not found then raise exception 'Jogador desconhecido'; end if;
  if pl.finished_at is not null then
    return jsonb_build_object('ok', false, 'finished', true);
  end if;
  select * into g from games where id = pl.game_id;
  select * into t from points where game_id = pl.game_id and seq = pl.step + 1;
  d := _dist_m(p_lat, p_lng, t.lat, t.lng);
  if d > g.radius_m then
    return jsonb_build_object('ok', false, 'distance', round(d));
  end if;
  return jsonb_build_object('ok', true, 'distance', round(d),
    'question', t.question, 'options', t.options, 'locked_until', pl.locked_until);
end $$;

create or replace function answer(p_token uuid, p_lat float8, p_lng float8, p_choice int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare pl players; g games; t points; d float8; total int; rnk int;
begin
  select * into pl from players where token = p_token for update;
  if not found then raise exception 'Jogador desconhecido'; end if;
  if pl.finished_at is not null then
    return jsonb_build_object('correct', true, 'state', _state(pl));
  end if;
  if pl.locked_until is not null and pl.locked_until > now() then
    return jsonb_build_object('correct', false, 'locked_until', pl.locked_until, 'state', _state(pl));
  end if;
  select * into g from games where id = pl.game_id;
  select * into t from points where game_id = pl.game_id and seq = pl.step + 1;
  d := _dist_m(p_lat, p_lng, t.lat, t.lng);
  if d > g.radius_m then raise exception 'Estás fora do raio do posto'; end if;

  if p_choice is distinct from t.correct then
    update players set wrong_count = wrong_count + 1,
                       locked_until = now() + interval '30 seconds'
    where id = pl.id returning * into pl;
    return jsonb_build_object('correct', false, 'locked_until', pl.locked_until, 'state', _state(pl));
  end if;

  select count(*) into total from points where game_id = pl.game_id;
  update players set step = step + 1, locked_until = null,
                     finished_at = case when step + 1 >= total then now() else null end
  where id = pl.id returning * into pl;
  if pl.finished_at is not null then
    select count(*) + 1 into rnk from players
    where game_id = pl.game_id and finished_at is not null and finished_at < pl.finished_at;
  end if;
  return jsonb_build_object('correct', true, 'rank', rnk, 'state', _state(pl));
end $$;

-- Classificação: ordenada por quem terminou primeiro (hora do servidor)
create or replace function leaderboard(p_code text)
returns jsonb language sql security definer set search_path = public as $$
  select jsonb_build_object(
    'game_name', g.name, 'code', g.code, 'now', now(),
    'total', (select count(*) from points where game_id = g.id),
    'players', coalesce((
      select jsonb_agg(jsonb_build_object(
               'nickname', p.nickname, 'step', p.step, 'wrong', p.wrong_count,
               'started_at', p.started_at, 'finished_at', p.finished_at)
             order by p.finished_at asc nulls last, p.step desc, p.started_at asc)
      from players p where p.game_id = g.id), '[]'::jsonb))
  from games g where g.code = upper(trim(p_code))
$$;

-- Organizador volta a abrir o seu jogo (precisa do token de administração)
create or replace function admin_game(p_code text, p_admin_token uuid)
returns jsonb language sql security definer set search_path = public as $$
  select jsonb_build_object('code', g.code, 'name', g.name, 'radius', g.radius_m,
    'points', coalesce((select jsonb_agg(jsonb_build_object(
        'lat', p.lat, 'lng', p.lng, 'question', p.question,
        'options', p.options, 'correct', p.correct) order by p.seq)
      from points p where p.game_id = g.id), '[]'::jsonb))
  from games g where g.code = upper(trim(p_code)) and g.admin_token = p_admin_token
$$;

-- Permissões: a app (anon) só pode chamar estas funções
revoke all on function _state(players) from public, anon, authenticated;
revoke all on function _dist_m(float8, float8, float8, float8) from public, anon, authenticated;
revoke all on function _recovery_code() from public, anon, authenticated;
revoke all on function create_game(text, int, jsonb), join_game(text, text), get_state(uuid),
  check_in(uuid, float8, float8), answer(uuid, float8, float8, int),
  leaderboard(text), admin_game(text, uuid), recover_player(text, text, text) from public;
grant execute on function create_game(text, int, jsonb), join_game(text, text), get_state(uuid),
  check_in(uuid, float8, float8), answer(uuid, float8, float8, int),
  leaderboard(text), admin_game(text, uuid), recover_player(text, text, text) to anon, authenticated;
