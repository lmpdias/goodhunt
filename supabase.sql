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
-- Pista opcional (Hint) mostrada com a pergunta, e texto de conclusão mostrado
-- depois de acertar, antes de revelar o posto seguinte
alter table points add column if not exists hint       text;
alter table points add column if not exists conclusion text;
-- Pontos de cada posto: quanto vale acertar e quanto desconta cada resposta errada
alter table points add column if not exists points_ok    int not null default 5  check (points_ok between 0 and 1000);
alter table points add column if not exists points_wrong int not null default 2  check (points_wrong between 0 and 1000);
alter table points alter column points_ok set default 5;
-- Pontos que custa abrir a Hint (0 = grátis)
alter table points add column if not exists hint_cost int not null default 0 check (hint_cost between 0 and 1000);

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
-- Pontuação acumulada (pode ficar negativa). Ao criar a coluna, os jogadores que
-- já existiam ficam com a regra fixa anterior: 10 por posto, menos 2 por erro.
do $$ begin
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'players' and column_name = 'score') then
    alter table players add column score int not null default 0;
    update players set score = step * 10 - wrong_count * 2;
  end if;
end $$;

-- O organizador escolhe se o jogo aparece na lista do ecrã inicial
alter table games add column if not exists listed boolean not null default true;
-- "Simular posição" (tocar no mapa para mudar de posição) só aparece nos jogos em que o organizador a ativa
alter table games add column if not exists allow_simulate boolean not null default false;

-- Última posição conhecida de cada equipa, para o organizador acompanhar o jogo
alter table players add column if not exists last_lat  double precision;
alter table players add column if not exists last_lng  double precision;
alter table players add column if not exists last_acc  double precision;
alter table players add column if not exists last_seen timestamptz;

-- Hora a que cada equipa resolveu cada posto
create table if not exists solves (
  player_id uuid not null references players(id) on delete cascade,
  seq       int  not null,
  solved_at timestamptz not null default now(),
  primary key (player_id, seq)
);

-- Por equipa e por posto: se abriu a Hint e quantas respostas erradas deu
create table if not exists attempts (
  player_id uuid not null references players(id) on delete cascade,
  seq       int  not null,
  wrong     int  not null default 0,
  hint_at   timestamptz,
  primary key (player_id, seq)
);

-- Jogadores de cada equipa: o primeiro cria a equipa e os outros juntam-se com o código da equipa
-- (players.recovery). Cada um tem a sua chave e a sua posição; o progresso e os pontos são da equipa.
create table if not exists members (
  id        uuid primary key default gen_random_uuid(),
  player_id uuid not null references players(id) on delete cascade,
  name      text not null check (char_length(name) between 1 and 30),
  token     uuid not null unique default gen_random_uuid(),
  joined_at timestamptz not null default now(),
  last_lat  double precision,
  last_lng  double precision,
  last_acc  double precision,
  last_seen timestamptz
);
create index if not exists members_player_id on members (player_id);
-- Equipa criada com "Criar equipa" mas onde ainda ninguém entrou: não aparece na classificação
-- nem no Ao vivo, e o tempo só começa a contar quando entra o primeiro jogador
alter table players add column if not exists pending boolean not null default false;
-- Que jogador da equipa acertou cada posto (vazio nas equipas sem jogadores registados)
alter table solves add column if not exists member_id uuid references members(id) on delete set null;

-- Ninguém lê nem escreve nas tabelas diretamente.
alter table games   enable row level security;
alter table points  enable row level security;
alter table players enable row level security;
alter table solves  enable row level security;
alter table attempts enable row level security;
alter table members enable row level security;
revoke all on games, points, players, solves, attempts, members from anon, authenticated;

-- Distância em metros (Haversine)
create or replace function _dist_m(lat1 float8, lng1 float8, lat2 float8, lng2 float8)
returns float8 language sql immutable set search_path = '' as $$
  select 2 * 6371000 * asin(sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2) +
    cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lng2 - lng1) / 2), 2)
  ))
$$;

-- Substituída pela coluna players.score (pontos definidos em cada posto)
drop function if exists _score(int, int);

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
    'wrong', pl.wrong_count, 'score', pl.score, 'simulate', g.allow_simulate,
    'members', coalesce((select jsonb_agg(m.name order by m.joined_at) from members m where m.player_id = pl.id), '[]'::jsonb),
    'target', case when t.id is null then null
                   else jsonb_build_object('lat', t.lat, 'lng', t.lng) end
  );
end $$;

-- A chave que o telemóvel envia pode ser a de um jogador (members) ou, nas equipas
-- criadas antes de haver jogadores, a da própria equipa. Devolve a equipa.
create or replace function _team_id(p_token uuid)
returns uuid language sql stable set search_path = public as $$
  select coalesce((select id from players where token = p_token),
                  (select player_id from members where token = p_token))
$$;
-- Junta ao estado da equipa a chave e o nome do jogador deste telemóvel
create or replace function _me(p_token uuid)
returns jsonb language sql stable set search_path = public as $$
  select coalesce((select jsonb_build_object('token', m.token, 'player', m.name)
                   from members m where m.token = p_token), '{}'::jsonb)
$$;

-- Código de recuperação: 4 caracteres sem letras ou números que se confundam
create or replace function _recovery_code()
returns text language sql volatile set search_path = '' as $$
  select string_agg(substr('ABCDEFGHJKMNPQRSTUVWXYZ23456789', 1 + floor(random() * 31)::int, 1), '')
  from generate_series(1, 4)
$$;

-- Código de 6 caracteres sem letras ambíguas (sem I, L, O, 0, 1)
create or replace function _new_code()
returns text language plpgsql set search_path = public as $$
declare c text;
  alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
begin
  loop
    c := '';
    for k in 1..6 loop
      c := c || substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1);
    end loop;
    exit when not exists (select 1 from games where code = c);
  end loop;
  return c;
end $$;

-- Valida e grava os postos de um jogo (pela ordem do array)
create or replace function _insert_points(p_game uuid, p_points jsonb)
returns void language plpgsql set search_path = public as $$
declare i int := 0; p jsonb;
begin
  if p_points is null or jsonb_typeof(p_points) <> 'array' or jsonb_array_length(p_points) < 2 then
    raise exception 'São precisos pelo menos 2 postos';
  end if;
  for p in select value from jsonb_array_elements(p_points) loop
    i := i + 1;
    if coalesce(trim(p->>'question'), '') = '' then
      raise exception 'O posto % não tem pergunta', i;
    end if;
    if jsonb_typeof(p->'options') <> 'array' or jsonb_array_length(p->'options') < 2 then
      raise exception 'O posto % precisa de pelo menos 2 opções', i;
    end if;
    if (p->>'correct')::int not between 0 and jsonb_array_length(p->'options') - 1 then
      raise exception 'O posto % não tem resposta certa válida', i;
    end if;
    if coalesce((p->>'points_ok')::int, 5) not between 0 and 1000
       or coalesce((p->>'points_wrong')::int, 2) not between 0 and 1000
       or coalesce((p->>'hint_cost')::int, 0) not between 0 and 1000 then
      raise exception 'Os pontos do posto % têm de estar entre 0 e 1000', i;
    end if;
    insert into points (game_id, seq, lat, lng, question, options, correct, hint, conclusion, points_ok, points_wrong, hint_cost)
    values (p_game, i, (p->>'lat')::float8, (p->>'lng')::float8,
            trim(p->>'question'), p->'options', (p->>'correct')::int,
            nullif(trim(p->>'hint'), ''), nullif(trim(p->>'conclusion'), ''),
            coalesce((p->>'points_ok')::int, 5), coalesce((p->>'points_wrong')::int, 2),
            coalesce((p->>'hint_cost')::int, 0));
  end loop;
end $$;

-- Os jogos criam-se na área do organizador (admin_create_game, mais abaixo)
drop function if exists create_game(text, int, jsonb);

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
  select * into pl from players where id = _team_id(p_token);
  if not found then raise exception 'Jogador desconhecido'; end if;
  if pl.recovery is null then   -- jogadores que entraram antes de haver código
    update players set recovery = _recovery_code() where id = pl.id returning * into pl;
  end if;
  return _state(pl) || _me(p_token);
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

-- Criar uma equipa: nome da equipa e do primeiro jogador. O código da equipa (4 caracteres,
-- único no jogo) é o que os colegas usam para se juntarem e para voltar noutro telemóvel.
create or replace function create_team(p_code text, p_team text, p_player text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare g games; pl players; m members; c text;
begin
  select * into g from games where code = upper(trim(p_code));
  if not found then raise exception 'Código de jogo não encontrado'; end if;
  if coalesce(trim(p_team), '') = '' then raise exception 'Indica o nome da equipa'; end if;
  if coalesce(trim(p_player), '') = '' then raise exception 'Indica o teu nome'; end if;
  -- Só conta quem ainda está a jogar: depois de terminar pode-se jogar outra vez com o mesmo nome
  if exists (select 1 from players where game_id = g.id and finished_at is null
             and lower(nickname) = lower(left(trim(p_team), 30))) then
    raise exception 'Já há uma equipa com esse nome a jogar. Escolhe outro ou junta-te a ela com o código da equipa.';
  end if;
  loop
    c := _recovery_code();
    exit when not exists (select 1 from players where game_id = g.id and recovery = c);
  end loop;
  insert into players (game_id, nickname, recovery) values (g.id, left(trim(p_team), 30), c)
  returning * into pl;
  insert into members (player_id, name) values (pl.id, left(trim(p_player), 30)) returning * into m;
  return _state(pl) || _me(m.token);
end $$;

-- Juntar-se a uma equipa com o código da equipa. Se a equipa já tem um jogador com esse nome,
-- é a mesma pessoa noutro telemóvel: recebe a chave dela em vez de criar outro jogador.
create or replace function join_team(p_code text, p_team_code text, p_player text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare pl players; m members;
begin
  if coalesce(trim(p_player), '') = '' then raise exception 'Indica o teu nome'; end if;
  select p.* into pl from players p join games g on g.id = p.game_id
  where g.code = upper(trim(p_code)) and p.recovery = upper(trim(p_team_code))
  order by p.started_at desc limit 1;
  if not found then raise exception 'Código de equipa errado'; end if;
  if pl.pending then   -- primeiro jogador de uma equipa criada com "Criar equipa": o tempo começa agora
    update players set pending = false, started_at = now() where id = pl.id returning * into pl;
  end if;
  select * into m from members where player_id = pl.id and lower(name) = lower(left(trim(p_player), 30));
  if not found then
    insert into members (player_id, name) values (pl.id, left(trim(p_player), 30)) returning * into m;
  end if;
  return _state(pl) || _me(m.token);
end $$;

-- Nome aleatório para uma equipa nova, diferente das que estão a jogar neste jogo
create or replace function _team_name(p_game uuid)
returns text language plpgsql volatile set search_path = public as $$
declare
  animals constant text[] := array['Lobos','Linces','Falcões','Ursos','Texugos','Golfinhos',
                                   'Esquilos','Mochos','Javalis','Corvos','Veados','Castores'];
  adjs    constant text[] := array['Valentes','Velozes','Atentos','Curiosos','Audazes','Sagazes',
                                   'Destemidos','Astutos','Ágeis','Incansáveis','Matreiros','Bravos'];
  n text;
begin
  for i in 1..50 loop
    n := animals[1 + floor(random() * array_length(animals, 1))::int] || ' ' ||
         adjs[1 + floor(random() * array_length(adjs, 1))::int];
    if not exists (select 1 from players where game_id = p_game and finished_at is null
                   and lower(nickname) = lower(n)) then return n; end if;
  end loop;
  return n || ' ' || (10 + floor(random() * 90))::int;
end $$;

-- "Criar equipa": cria logo a equipa com código e nome aleatórios. O nome pode mudar-se
-- com rename_team; a equipa só conta quando o primeiro jogador entra (join_team).
create or replace function new_team(p_code text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare g games; pl players; c text;
begin
  select * into g from games where code = upper(trim(p_code));
  if not found then raise exception 'Código de jogo não encontrado'; end if;
  loop
    c := _recovery_code();
    exit when not exists (select 1 from players where game_id = g.id and recovery = c);
  end loop;
  insert into players (game_id, nickname, recovery, pending) values (g.id, _team_name(g.id), c, true)
  returning * into pl;
  return jsonb_build_object('team_code', pl.recovery, 'name', pl.nickname, 'members', '[]'::jsonb, 'finished', false);
end $$;

-- "Juntar-me": procura a equipa só pelo código. O nome não chega, para que ninguém entre
-- numa equipa que não é a sua só por saber como se chama.
create or replace function find_team(p_code text, p_team text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare pl players; x text := upper(trim(coalesce(p_team, '')));
begin
  if x = '' then raise exception 'Escreve o código da equipa'; end if;
  select p.* into pl from players p join games g on g.id = p.game_id
  where g.code = upper(trim(p_code)) and p.recovery = x
  order by p.started_at desc limit 1;
  if not found then raise exception 'Não encontrei esse código de equipa neste jogo. Confirma-o com a tua equipa.'; end if;
  return jsonb_build_object('team_code', pl.recovery, 'name', pl.nickname, 'finished', pl.finished_at is not null,
    'members', coalesce((select jsonb_agg(m.name order by m.joined_at) from members m where m.player_id = pl.id), '[]'::jsonb));
end $$;

-- Mudar o nome da equipa (precisa do código da equipa)
create or replace function rename_team(p_code text, p_team_code text, p_name text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare pl players; n text := left(trim(coalesce(p_name, '')), 30);
begin
  if n = '' then raise exception 'Escreve o nome da equipa'; end if;
  select p.* into pl from players p join games g on g.id = p.game_id
  where g.code = upper(trim(p_code)) and p.recovery = upper(trim(p_team_code))
  order by p.started_at desc limit 1;
  if not found then raise exception 'Código de equipa errado'; end if;
  if exists (select 1 from players where game_id = pl.game_id and id <> pl.id and finished_at is null
             and lower(nickname) = lower(n)) then
    raise exception 'Já há uma equipa com esse nome a jogar. Escolhe outro.';
  end if;
  update players set nickname = n where id = pl.id returning * into pl;
  return jsonb_build_object('team_code', pl.recovery, 'name', pl.nickname);
end $$;

-- O jogador diz "cheguei": o servidor mede a distância e só então mostra a pergunta
create or replace function check_in(p_token uuid, p_lat float8, p_lng float8)
returns jsonb language plpgsql security definer set search_path = public as $$
declare pl players; g games; t points; d float8; opened boolean;
begin
  select * into pl from players where id = _team_id(p_token);
  if not found then raise exception 'Jogador desconhecido'; end if;
  if pl.finished_at is not null then
    return jsonb_build_object('ok', false, 'finished', true);
  end if;
  update players set last_lat = p_lat, last_lng = p_lng, last_seen = now() where id = pl.id;
  update members set last_lat = p_lat, last_lng = p_lng, last_seen = now() where token = p_token;
  select * into g from games where id = pl.game_id;
  select * into t from points where game_id = pl.game_id and seq = pl.step + 1;
  d := _dist_m(p_lat, p_lng, t.lat, t.lng);
  if d > g.radius_m then
    return jsonb_build_object('ok', false, 'distance', round(d));
  end if;
  opened := exists (select 1 from attempts where player_id = pl.id and seq = t.seq and hint_at is not null);
  return jsonb_build_object('ok', true, 'distance', round(d), 'seq', t.seq,
    'question', t.question, 'options', t.options,
    'has_hint', t.hint is not null, 'hint_cost', t.hint_cost,
    'hint', case when opened then t.hint end,
    'points_ok', t.points_ok, 'points_wrong', t.points_wrong, 'locked_until', pl.locked_until);
end $$;

-- Abrir a Hint do posto atual: só junto ao posto, e desconta o custo uma vez
-- p_seq: o posto da pergunta que o telemóvel tem aberta. Uma equipa pode jogar em vários
-- telemóveis; se outro já passou esse posto, devolve 'stale' em vez de contar para o seguinte.
drop function if exists open_hint(uuid, float8, float8);
create or replace function open_hint(p_token uuid, p_lat float8, p_lng float8, p_seq int default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare pl players; g games; t points; d float8; a attempts;
begin
  select * into pl from players where id = _team_id(p_token) for update;
  if not found then raise exception 'Jogador desconhecido'; end if;
  if p_seq is not null and p_seq <> pl.step + 1 then
    return jsonb_build_object('stale', true, 'state', _state(pl) || _me(p_token));
  end if;
  if pl.finished_at is not null then raise exception 'O jogo já terminou'; end if;
  select * into g from games where id = pl.game_id;
  select * into t from points where game_id = pl.game_id and seq = pl.step + 1;
  if t.hint is null then raise exception 'Este posto não tem Hint'; end if;
  d := _dist_m(p_lat, p_lng, t.lat, t.lng);
  if d > g.radius_m then raise exception 'Estás fora do raio do posto'; end if;
  select * into a from attempts where player_id = pl.id and seq = t.seq;
  if a.hint_at is null then
    insert into attempts (player_id, seq, hint_at) values (pl.id, t.seq, now())
    on conflict (player_id, seq) do update set hint_at = now();
    update players set score = score - t.hint_cost where id = pl.id returning * into pl;
  end if;
  return jsonb_build_object('hint', t.hint, 'state', _state(pl) || _me(p_token));
end $$;

drop function if exists answer(uuid, float8, float8, int);
create or replace function answer(p_token uuid, p_lat float8, p_lng float8, p_choice int, p_seq int default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare pl players; g games; t points; d float8; total int; rnk int;
begin
  select * into pl from players where id = _team_id(p_token) for update;
  if not found then raise exception 'Jogador desconhecido'; end if;
  if p_seq is not null and p_seq <> pl.step + 1 then
    return jsonb_build_object('correct', false, 'stale', true, 'state', _state(pl) || _me(p_token));
  end if;
  if pl.finished_at is not null then
    return jsonb_build_object('correct', true, 'state', _state(pl) || _me(p_token));
  end if;
  if pl.locked_until is not null and pl.locked_until > now() then
    return jsonb_build_object('correct', false, 'locked_until', pl.locked_until, 'state', _state(pl) || _me(p_token));
  end if;
  select * into g from games where id = pl.game_id;
  select * into t from points where game_id = pl.game_id and seq = pl.step + 1;
  d := _dist_m(p_lat, p_lng, t.lat, t.lng);
  if d > g.radius_m then raise exception 'Estás fora do raio do posto'; end if;

  if p_choice is distinct from t.correct then
    update players set wrong_count = wrong_count + 1, score = score - t.points_wrong,
                       locked_until = now() + interval '30 seconds'
    where id = pl.id returning * into pl;
    insert into attempts (player_id, seq, wrong) values (pl.id, t.seq, 1)
    on conflict (player_id, seq) do update set wrong = attempts.wrong + 1;
    return jsonb_build_object('correct', false, 'locked_until', pl.locked_until, 'state', _state(pl) || _me(p_token));
  end if;

  select count(*) into total from points where game_id = pl.game_id;
  insert into solves (player_id, seq, member_id)
  values (pl.id, pl.step + 1, (select id from members where token = p_token)) on conflict do nothing;
  update players set step = step + 1, score = score + t.points_ok, locked_until = null,
                     last_lat = p_lat, last_lng = p_lng, last_seen = now(),
                     finished_at = case when step + 1 >= total then now() else null end
  where id = pl.id returning * into pl;
  if pl.finished_at is not null then
    select count(*) + 1 into rnk from players
    where game_id = pl.game_id and finished_at is not null and finished_at < pl.finished_at;
  end if;
  return jsonb_build_object('correct', true, 'rank', rnk, 'conclusion', t.conclusion, 'state', _state(pl) || _me(p_token));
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
               'members', coalesce((select jsonb_agg(m.name order by m.joined_at) from members m where m.player_id = p.id), '[]'::jsonb),
               'score', p.score, 'started_at', p.started_at, 'finished_at', p.finished_at,
               -- Por posto: tentativas até acertar (ou erros até agora, no posto atual) e se abriu a Hint
               'postos', coalesce((select jsonb_agg(jsonb_build_object(
                   'seq', s.n, 'solved', s.n <= p.step,
                   'tries', case when s.n <= p.step then coalesce(a.wrong, 0) + 1 else coalesce(a.wrong, 0) end,
                   'hint', a.hint_at is not null) order by s.n)
                 from generate_series(1, p.step + 1) s(n)
                 left join attempts a on a.player_id = p.id and a.seq = s.n
                 where s.n <= p.step or a.player_id is not null), '[]'::jsonb))
             order by p.finished_at asc nulls last, p.step desc, p.started_at asc)
      from players p where p.game_id = g.id and not p.pending), '[]'::jsonb))
  from games g where g.code = upper(trim(p_code))
$$;

-- A app do jogador envia a posição de tempos a tempos (só serve para o organizador acompanhar)
-- A posição fica no jogador (members) e na equipa (a do último que a enviou)
create or replace function report_position(p_token uuid, p_lat float8, p_lng float8, p_acc float8)
returns void language sql security definer set search_path = public as $$
  update members set last_lat = p_lat, last_lng = p_lng, last_acc = p_acc, last_seen = now()
  where token = p_token;
  update players set last_lat = p_lat, last_lng = p_lng, last_acc = p_acc, last_seen = now()
  where id = _team_id(p_token);
$$;

-- Função antiga, de antes da área do organizador: já não é usada e abria o jogo só com um token
drop function if exists admin_game(text, uuid);

-- ===== Área do organizador: organizadores com nome e PIN =====
-- Cada organizador entra com o nome e um PIN de 6 a 12 dígitos, guardado só em hash (bcrypt).
-- Depois de 5 PINs errados seguidos, esse organizador fica bloqueado 5 minutos (os outros não).
-- Ao entrar, recebe uma chave de sessão que vale 12 horas desde o último uso; as funções admin_*
-- recebem essa chave em vez do PIN e devolvem { error } em vez de lançar exceção.
-- Cada jogo tem um dono (games.owner_id). O organizador só vê e mexe nos seus; o super user vê e
-- mexe em todos. Um jogo com "Permitir duplicar" (games.allow_copy) pode ser duplicado por qualquer
-- organizador: a cópia leva só o nome, o raio e os postos, e fica dele.
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

-- PIN antigo, único para todos. Só serve para criar o super user da primeira vez.
create table if not exists settings (
  id               int primary key default 1 check (id = 1),
  admin_pin        text not null default '1234',
  pin_fails        int  not null default 0,
  pin_locked_until timestamptz
);
insert into settings (id) values (1) on conflict (id) do nothing;
alter table settings enable row level security;
revoke all on settings from anon, authenticated;

create table if not exists organizers (
  id               uuid primary key default gen_random_uuid(),
  name             text not null check (char_length(name) between 1 and 30),
  pin_hash         text not null,
  is_super         boolean not null default false,
  must_change      boolean not null default false,   -- tem de escolher um PIN novo ao entrar
  pin_fails        int not null default 0,
  pin_locked_until timestamptz,
  created_at       timestamptz not null default now()
);
create unique index if not exists organizers_name on organizers (lower(name));
alter table organizers enable row level security;
revoke all on organizers from anon, authenticated;

create table if not exists org_sessions (
  token        uuid primary key default gen_random_uuid(),
  organizer_id uuid not null references organizers(id) on delete cascade,
  expires_at   timestamptz not null
);
create index if not exists org_sessions_organizer on org_sessions (organizer_id);
alter table org_sessions enable row level security;
revoke all on org_sessions from anon, authenticated;

alter table games add column if not exists owner_id uuid references organizers(id) on delete set null;
alter table games add column if not exists allow_copy boolean not null default false;

-- Super user: criado uma vez com o PIN antigo. Se o PIN tiver menos de 6 dígitos, a app pede um novo.
insert into organizers (name, pin_hash, is_super, must_change)
select 'Luís', extensions.crypt(s.admin_pin, extensions.gen_salt('bf')), true, s.admin_pin !~ '^[0-9]{6,12}$'
from settings s where s.id = 1 and not exists (select 1 from organizers where is_super);
-- Super user principal (o primeiro, o Luís): ninguém lhe tira o papel, lhe dá um PIN novo nem o apaga
alter table organizers add column if not exists is_owner boolean not null default false;
update organizers set is_owner = true
where id = (select id from organizers where is_super order by created_at limit 1)
  and not exists (select 1 from organizers where is_owner);
-- Jogos sem dono (os de antes dos organizadores) passam para o super user
update games set owner_id = (select id from organizers where is_super order by created_at limit 1)
where owner_id is null;

-- Funções do PIN único, substituídas pelas de baixo
drop function if exists _pin_error(text);
drop function if exists admin_login(text);
drop function if exists admin_list_games(text);
drop function if exists admin_get_game(text, text);
drop function if exists admin_save_game(text, text, text, int, jsonb);
drop function if exists admin_copy_game(text, text, text);
drop function if exists admin_track_game(text, text);
drop function if exists admin_set_listed(text, text, boolean);
drop function if exists admin_set_simulate(text, text, boolean);
drop function if exists admin_delete_team(text, text, uuid);
drop function if exists admin_delete_game(text, text);
drop function if exists admin_create_game(text, text, int, jsonb);
drop function if exists admin_create_organizer(text, text, text);

-- Organizador da sessão (null se a chave não existe ou expirou). Cada uso prolonga a sessão.
create or replace function _org(p_sess text)
returns organizers language plpgsql set search_path = public as $$
declare o organizers; t uuid;
begin
  begin t := p_sess::uuid; exception when others then return null; end;
  select og.* into o from org_sessions s join organizers og on og.id = s.organizer_id
  where s.token = t and s.expires_at > now();
  if not found then return null; end if;
  update org_sessions set expires_at = now() + interval '12 hours' where token = t;
  return o;
end $$;

-- Resposta para uma sessão que não vale: a app volta ao ecrã de entrada
create or replace function _no_session()
returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('error', 'A sessão terminou. Entra outra vez.', 'login', true)
$$;

-- Jogo pelo código, se o organizador lhe pode mexer (dono ou super user) ou, com p_copy, duplicá-lo
create or replace function _org_game(o organizers, p_code text, p_copy boolean default false)
returns games language sql stable set search_path = public as $$
  select g.* from games g
  where g.code = upper(trim(p_code))
    and (o.is_super or g.owner_id = o.id or (p_copy and g.allow_copy))
$$;

create or replace function _org_info(o organizers)
returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object('name', o.name, 'super', o.is_super, 'must_change', o.must_change)
$$;

create or replace function admin_login(p_name text, p_pin text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o organizers; t uuid;
begin
  select * into o from organizers where lower(name) = lower(trim(p_name)) for update;
  if not found then return jsonb_build_object('error', 'Nome ou PIN errados'); end if;
  if o.pin_locked_until is not null and o.pin_locked_until > now() then
    return jsonb_build_object('error', format('Demasiadas tentativas erradas. Tenta daqui a %s min.',
                              ceil(extract(epoch from o.pin_locked_until - now()) / 60)));
  end if;
  if p_pin is null or o.pin_hash <> extensions.crypt(p_pin, o.pin_hash) then
    update organizers set pin_fails = case when pin_fails + 1 >= 5 then 0 else pin_fails + 1 end,
                          pin_locked_until = case when pin_fails + 1 >= 5 then now() + interval '5 minutes' end
    where id = o.id;
    return jsonb_build_object('error', 'Nome ou PIN errados');
  end if;
  update organizers set pin_fails = 0, pin_locked_until = null where id = o.id;
  delete from org_sessions where expires_at < now();
  insert into org_sessions (organizer_id, expires_at) values (o.id, now() + interval '12 hours') returning token into t;
  return _org_info(o) || jsonb_build_object('session', t);
end $$;

create or replace function admin_logout(p_sess text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  delete from org_sessions where token::text = p_sess;
  return jsonb_build_object('ok', true);
end $$;

-- Mudar o próprio PIN (pede o atual)
create or replace function admin_change_pin(p_sess text, p_old text, p_new text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o organizers := _org(p_sess);
begin
  if o.id is null then return _no_session(); end if;
  if p_old is null or o.pin_hash <> extensions.crypt(p_old, o.pin_hash) then
    return jsonb_build_object('error', 'O PIN atual está errado');
  end if;
  if coalesce(p_new, '') !~ '^[0-9]{6,12}$' then
    return jsonb_build_object('error', 'O PIN novo tem de ter de 6 a 12 algarismos');
  end if;
  if p_new = p_old then return jsonb_build_object('error', 'O PIN novo tem de ser diferente do atual'); end if;
  update organizers set pin_hash = extensions.crypt(p_new, extensions.gen_salt('bf')), must_change = false where id = o.id;
  return jsonb_build_object('ok', true);
end $$;

-- ----- Só o super user: organizadores -----
create or replace function admin_list_organizers(p_sess text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o organizers := _org(p_sess);
begin
  if o.id is null then return _no_session(); end if;
  if not o.is_super then return jsonb_build_object('error', 'Só o super user gere organizadores'); end if;
  return jsonb_build_object('organizers', coalesce((
    select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'super', x.is_super, 'owner', x.is_owner, 'me', x.id = o.id,
             'must_change', x.must_change, 'created_at', x.created_at,
             'games', (select count(*) from games where owner_id = x.id))
           order by x.is_super desc, lower(x.name))
    from organizers x), '[]'::jsonb));
end $$;

-- Com p_super, o organizador novo também é super user (vê e edita tudo e gere organizadores)
create or replace function admin_create_organizer(p_sess text, p_name text, p_pin text, p_super boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o organizers := _org(p_sess); n text := trim(coalesce(p_name, ''));
begin
  if o.id is null then return _no_session(); end if;
  if not o.is_super then return jsonb_build_object('error', 'Só o super user gere organizadores'); end if;
  if char_length(n) not between 1 and 30 then return jsonb_build_object('error', 'O nome tem de ter de 1 a 30 caracteres'); end if;
  if coalesce(p_pin, '') !~ '^[0-9]{6,12}$' then return jsonb_build_object('error', 'O PIN tem de ter de 6 a 12 algarismos'); end if;
  if exists (select 1 from organizers where lower(name) = lower(n)) then
    return jsonb_build_object('error', 'Já existe um organizador com esse nome');
  end if;
  insert into organizers (name, pin_hash, must_change, is_super)
  values (n, extensions.crypt(p_pin, extensions.gen_salt('bf')), true, coalesce(p_super, false));
  return jsonb_build_object('ok', true, 'name', n);
end $$;

-- Torna um organizador super user ou tira-lhe esse papel. Ninguém muda o próprio, para haver sempre um.
create or replace function admin_set_organizer_super(p_sess text, p_id uuid, p_super boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o organizers := _org(p_sess);
begin
  if o.id is null then return _no_session(); end if;
  if not o.is_super then return jsonb_build_object('error', 'Só o super user gere organizadores'); end if;
  if p_id = o.id then return jsonb_build_object('error', 'Não podes mudar o teu próprio papel'); end if;
  if exists (select 1 from organizers where id = p_id and is_owner) then
    return jsonb_build_object('error', 'Ninguém tira o papel ao super user principal');
  end if;
  update organizers set is_super = coalesce(p_super, false) where id = p_id;
  if not found then return jsonb_build_object('error', 'Organizador não encontrado'); end if;
  return jsonb_build_object('ok', true);
end $$;

-- PIN novo para quem se esqueceu: desbloqueia, termina as sessões dele e obriga-o a escolher outro
create or replace function admin_reset_organizer_pin(p_sess text, p_id uuid, p_pin text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o organizers := _org(p_sess);
begin
  if o.id is null then return _no_session(); end if;
  if not o.is_super then return jsonb_build_object('error', 'Só o super user gere organizadores'); end if;
  if p_id = o.id then return jsonb_build_object('error', 'Para o teu PIN usa Mudar PIN'); end if;
  if exists (select 1 from organizers where id = p_id and is_owner) then
    return jsonb_build_object('error', 'Só o super user principal muda o PIN dele');
  end if;
  if coalesce(p_pin, '') !~ '^[0-9]{6,12}$' then return jsonb_build_object('error', 'O PIN tem de ter de 6 a 12 algarismos'); end if;
  update organizers set pin_hash = extensions.crypt(p_pin, extensions.gen_salt('bf')), must_change = true,
                        pin_fails = 0, pin_locked_until = null
  where id = p_id;
  if not found then return jsonb_build_object('error', 'Organizador não encontrado'); end if;
  delete from org_sessions where organizer_id = p_id;
  return jsonb_build_object('ok', true);
end $$;

-- Apaga um organizador; os jogos dele passam para o super user que o apaga
create or replace function admin_delete_organizer(p_sess text, p_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o organizers := _org(p_sess); n int;
begin
  if o.id is null then return _no_session(); end if;
  if not o.is_super then return jsonb_build_object('error', 'Só o super user gere organizadores'); end if;
  if exists (select 1 from organizers where id = p_id and is_super) then
    return jsonb_build_object('error', 'Tira-lhe primeiro o papel de super user');
  end if;
  update games set owner_id = o.id where owner_id = p_id;
  get diagnostics n = row_count;
  delete from organizers where id = p_id;
  if not found then return jsonb_build_object('error', 'Organizador não encontrado'); end if;
  return jsonb_build_object('ok', true, 'games', n);
end $$;

-- ----- Jogos -----
-- Os meus jogos (o super user vê todos) e os que outros deixam duplicar
create or replace function admin_list_games(p_sess text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o organizers := _org(p_sess);
begin
  if o.id is null then return _no_session(); end if;
  return jsonb_build_object('me', _org_info(o), 'games', coalesce((
    select jsonb_agg(jsonb_build_object(
             'code', g.code, 'name', g.name, 'radius', g.radius_m, 'created_at', g.created_at,
             'listed', g.listed, 'simulate', g.allow_simulate, 'copy', g.allow_copy,
             'owner', ow.name, 'mine', g.owner_id = o.id, 'edit', o.is_super or g.owner_id = o.id,
             'points',   (select count(*) from points  where game_id = g.id),
             'players',  (select count(*) from players where game_id = g.id and not pending),
             'finished', (select count(*) from players where game_id = g.id and finished_at is not null))
           order by (g.owner_id = o.id) desc, g.created_at desc)
    from games g left join organizers ow on ow.id = g.owner_id
    where o.is_super or g.owner_id = o.id or g.allow_copy), '[]'::jsonb));
end $$;

create or replace function admin_create_game(p_sess text, p_name text, p_radius int, p_points jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o organizers := _org(p_sess); g games;
begin
  if o.id is null then return _no_session(); end if;
  insert into games (code, name, radius_m, owner_id)
  values (_new_code(), coalesce(nullif(trim(p_name), ''), 'Caça ao tesouro'), coalesce(p_radius, 25), o.id)
  returning * into g;
  perform _insert_points(g.id, p_points);
  return jsonb_build_object('code', g.code, 'name', g.name);
end $$;

create or replace function admin_get_game(p_sess text, p_code text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o organizers := _org(p_sess); g games;
begin
  if o.id is null then return _no_session(); end if;
  g := _org_game(o, p_code);
  if g.id is null then return jsonb_build_object('error', 'Jogo não encontrado'); end if;
  return jsonb_build_object('code', g.code, 'name', g.name, 'radius', g.radius_m, 'listed', g.listed,
    'simulate', g.allow_simulate, 'copy', g.allow_copy,
    'players', (select count(*) from players where game_id = g.id and not pending),
    'points', coalesce((select jsonb_agg(jsonb_build_object(
        'lat', p.lat, 'lng', p.lng, 'question', p.question,
        'options', p.options, 'correct', p.correct,
        'hint', p.hint, 'conclusion', p.conclusion,
        'points_ok', p.points_ok, 'points_wrong', p.points_wrong, 'hint_cost', p.hint_cost) order by p.seq)
      from points p where p.game_id = g.id), '[]'::jsonb));
end $$;

-- Substitui nome, raio e postos. O código mantém-se, por isso quem já tem o
-- código continua a entrar. Jogadores a meio que fiquem para lá do último
-- posto passam a ter o tesouro como posto atual.
create or replace function admin_save_game(p_sess text, p_code text, p_name text, p_radius int, p_points jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o organizers := _org(p_sess); g games; total int;
begin
  if o.id is null then return _no_session(); end if;
  g := _org_game(o, p_code);
  if g.id is null then return jsonb_build_object('error', 'Jogo não encontrado'); end if;
  update games set name = coalesce(nullif(trim(p_name), ''), 'Caça ao tesouro'),
                   radius_m = coalesce(p_radius, radius_m)
  where id = g.id returning * into g;
  delete from points where game_id = g.id;
  perform _insert_points(g.id, p_points);
  total := jsonb_array_length(p_points);
  update players set step = total - 1, locked_until = null
  where game_id = g.id and finished_at is null and step >= total;
  return jsonb_build_object('code', g.code, 'name', g.name);
end $$;

-- Cópia com código novo: só o nome, o raio e os postos, sem jogadores nem resultados. Fica de quem
-- duplica. A cópia de um jogo de outro organizador começa escondida da lista do ecrã inicial.
create or replace function admin_copy_game(p_sess text, p_code text, p_name text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o organizers := _org(p_sess); src games; g games;
begin
  if o.id is null then return _no_session(); end if;
  src := _org_game(o, p_code, true);
  if src.id is null then return jsonb_build_object('error', 'Jogo não encontrado'); end if;
  insert into games (code, name, radius_m, owner_id, listed)
  values (_new_code(), coalesce(nullif(trim(p_name), ''), src.name || ' (cópia)'), src.radius_m, o.id,
          src.owner_id is not distinct from o.id)
  returning * into g;
  insert into points (game_id, seq, lat, lng, question, options, correct, hint, conclusion, points_ok, points_wrong, hint_cost)
  select g.id, seq, lat, lng, question, options, correct, hint, conclusion, points_ok, points_wrong, hint_cost from points where game_id = src.id;
  return jsonb_build_object('code', g.code, 'name', g.name);
end $$;

-- Acompanhamento: postos com quem os descobriu e última posição de cada equipa
create or replace function admin_track_game(p_sess text, p_code text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o organizers := _org(p_sess); g games;
begin
  if o.id is null then return _no_session(); end if;
  g := _org_game(o, p_code);
  if g.id is null then return jsonb_build_object('error', 'Jogo não encontrado'); end if;
  return jsonb_build_object('code', g.code, 'name', g.name, 'radius', g.radius_m, 'now', now(),
    'points', coalesce((select jsonb_agg(jsonb_build_object(
        'seq', p.seq, 'lat', p.lat, 'lng', p.lng, 'question', p.question,
        'solved_by', coalesce((select jsonb_agg(jsonb_build_object('nickname', pl.nickname, 'solved_at', s.solved_at, 'by', m.name)
                                 order by s.solved_at)
                               from solves s join players pl on pl.id = s.player_id
                               left join members m on m.id = s.member_id
                               where pl.game_id = g.id and s.seq = p.seq), '[]'::jsonb))
        order by p.seq)
      from points p where p.game_id = g.id), '[]'::jsonb),
    'players', coalesce((select jsonb_agg(jsonb_build_object(
        'id', pl.id, 'nickname', pl.nickname, 'step', pl.step, 'wrong', pl.wrong_count,
        'score', pl.score, 'recovery', pl.recovery,
        'members', coalesce((select jsonb_agg(jsonb_build_object('name', m.name, 'lat', m.last_lat, 'lng', m.last_lng,
                     'acc', m.last_acc, 'last_seen', m.last_seen) order by m.joined_at)
                   from members m where m.player_id = pl.id), '[]'::jsonb),
        'started_at', pl.started_at, 'finished_at', pl.finished_at,
        'lat', pl.last_lat, 'lng', pl.last_lng, 'acc', pl.last_acc, 'last_seen', pl.last_seen)
        order by pl.finished_at asc nulls last, pl.step desc, pl.started_at)
      from players pl where pl.game_id = g.id and not pl.pending), '[]'::jsonb));
end $$;

-- Mostra ou esconde o jogo na lista do ecrã inicial
create or replace function admin_set_listed(p_sess text, p_code text, p_listed boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o organizers := _org(p_sess); g games;
begin
  if o.id is null then return _no_session(); end if;
  g := _org_game(o, p_code);
  if g.id is null then return jsonb_build_object('error', 'Jogo não encontrado'); end if;
  update games set listed = coalesce(p_listed, true) where id = g.id;
  return jsonb_build_object('ok', true);
end $$;

-- Liga ou desliga "Simular posição" num jogo
create or replace function admin_set_simulate(p_sess text, p_code text, p_simulate boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o organizers := _org(p_sess); g games;
begin
  if o.id is null then return _no_session(); end if;
  g := _org_game(o, p_code);
  if g.id is null then return jsonb_build_object('error', 'Jogo não encontrado'); end if;
  update games set allow_simulate = coalesce(p_simulate, false) where id = g.id;
  return jsonb_build_object('ok', true);
end $$;

-- Deixa (ou não) os outros organizadores duplicarem o jogo
create or replace function admin_set_copy(p_sess text, p_code text, p_copy boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o organizers := _org(p_sess); g games;
begin
  if o.id is null then return _no_session(); end if;
  g := _org_game(o, p_code);
  if g.id is null then return jsonb_build_object('error', 'Jogo não encontrado'); end if;
  update games set allow_copy = coalesce(p_copy, false) where id = g.id;
  return jsonb_build_object('ok', true);
end $$;

-- Lista pública do ecrã inicial: só nome, organizador, código e número de postos, nunca coordenadas
create or replace function list_games()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x.j order by x.created_at desc), '[]'::jsonb) from (
    select g.created_at, jsonb_build_object('code', g.code, 'name', g.name,
             'owner', (select name from organizers where id = g.owner_id),
             'points', (select count(*) from points where game_id = g.id)) j
    from games g where g.listed order by g.created_at desc limit 20) x
$$;


-- Exclui uma equipa: sai da classificação e do Ao vivo, com os jogadores, postos e tentativas dela.
-- Nos telemóveis da equipa aparece "Jogador desconhecido" e a app volta ao início.
create or replace function admin_delete_team(p_sess text, p_code text, p_team uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o organizers := _org(p_sess); g games;
begin
  if o.id is null then return _no_session(); end if;
  g := _org_game(o, p_code);
  if g.id is null then return jsonb_build_object('error', 'Jogo não encontrado'); end if;
  delete from players where id = p_team and game_id = g.id;
  if not found then return jsonb_build_object('error', 'Equipa não encontrada'); end if;
  return jsonb_build_object('ok', true);
end $$;

-- Apaga o jogo, os postos e os jogadores
create or replace function admin_delete_game(p_sess text, p_code text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o organizers := _org(p_sess); g games;
begin
  if o.id is null then return _no_session(); end if;
  g := _org_game(o, p_code);
  if g.id is null then return jsonb_build_object('error', 'Jogo não encontrado'); end if;
  delete from games where id = g.id;
  return jsonb_build_object('ok', true);
end $$;

-- Permissões: a app (anon) só pode chamar estas funções
revoke all on function _state(players) from public, anon, authenticated;
revoke all on function _dist_m(float8, float8, float8, float8) from public, anon, authenticated;
revoke all on function _recovery_code() from public, anon, authenticated;
revoke all on function _team_id(uuid), _me(uuid), _team_name(uuid) from public, anon, authenticated;
revoke all on function _new_code(), _insert_points(uuid, jsonb), _org(text), _no_session(),
  _org_game(organizers, text, boolean), _org_info(organizers)
  from public, anon, authenticated;
revoke all on function join_game(text, text), get_state(uuid),
  check_in(uuid, float8, float8), answer(uuid, float8, float8, int, int),
  leaderboard(text), recover_player(text, text, text), report_position(uuid, float8, float8, float8),
  list_games(), open_hint(uuid, float8, float8, int),
  create_team(text, text, text), join_team(text, text, text),
  new_team(text), find_team(text, text), rename_team(text, text, text),
  admin_login(text, text), admin_logout(text), admin_change_pin(text, text, text),
  admin_list_organizers(text), admin_create_organizer(text, text, text, boolean), admin_set_organizer_super(text, uuid, boolean),
  admin_reset_organizer_pin(text, uuid, text), admin_delete_organizer(text, uuid),
  admin_list_games(text), admin_create_game(text, text, int, jsonb), admin_get_game(text, text),
  admin_save_game(text, text, text, int, jsonb), admin_copy_game(text, text, text),
  admin_track_game(text, text), admin_set_listed(text, text, boolean),
  admin_set_simulate(text, text, boolean), admin_set_copy(text, text, boolean),
  admin_delete_team(text, text, uuid), admin_delete_game(text, text) from public;
grant execute on function join_game(text, text), get_state(uuid),
  check_in(uuid, float8, float8), answer(uuid, float8, float8, int, int),
  leaderboard(text), recover_player(text, text, text), report_position(uuid, float8, float8, float8),
  list_games(), open_hint(uuid, float8, float8, int),
  create_team(text, text, text), join_team(text, text, text),
  new_team(text), find_team(text, text), rename_team(text, text, text),
  admin_login(text, text), admin_logout(text), admin_change_pin(text, text, text),
  admin_list_organizers(text), admin_create_organizer(text, text, text, boolean), admin_set_organizer_super(text, uuid, boolean),
  admin_reset_organizer_pin(text, uuid, text), admin_delete_organizer(text, uuid),
  admin_list_games(text), admin_create_game(text, text, int, jsonb), admin_get_game(text, text),
  admin_save_game(text, text, text, int, jsonb), admin_copy_game(text, text, text),
  admin_track_game(text, text), admin_set_listed(text, text, boolean),
  admin_set_simulate(text, text, boolean), admin_set_copy(text, text, boolean),
  admin_delete_team(text, text, uuid), admin_delete_game(text, text) to anon, authenticated;
