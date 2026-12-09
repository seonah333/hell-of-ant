-- 행사 정보 "수정 요청" → 운영진 승인
-- · 로그인한 크루원(members.status = 'member')만 요청할 수 있어요
-- · 게시된(approved) 행사만, 바뀐 칸만 저장해요 (제목·날짜·시간·장소·장르·링크·오픈채팅·소개)
-- · 같은 사람이 같은 행사에 다시 요청하면 이전 대기 요청을 새 요청으로 바꿔요
-- · 운영진이 승인하면 행사에 반영되고, 행사 상세에 "정보 수정 도움: 닉네임"이 표시돼요
-- 여러 번 실행해도 괜찮아요. 되돌리기: 20261208_event_edit_requests_rollback.sql

alter table public.events add column if not exists edited_by_name text
  check (edited_by_name is null or char_length(edited_by_name) <= 30);

create table if not exists public.event_edits (
  id          uuid primary key default gen_random_uuid(),
  event_id    uuid not null references public.events(id) on delete cascade,
  user_id     uuid not null references auth.users(id) on delete cascade,
  nick        text not null check (char_length(nick) between 1 and 30),
  changes     jsonb not null,
  reason      text check (reason is null or char_length(reason) <= 200),
  status      text not null default 'pending' check (status in ('pending','approved','rejected')),
  created_at  timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id) on delete set null
);
create index if not exists event_edits_status_idx on public.event_edits (status, created_at);
create unique index if not exists event_edits_one_pending on public.event_edits (event_id, user_id) where status = 'pending';
alter table public.event_edits enable row level security;

-- 읽기: 운영진은 전부, 크루원은 자기 요청만 / 쓰기: 아래 함수로만
drop policy if exists "edits read" on public.event_edits;
create policy "edits read" on public.event_edits for select to authenticated
  using (public.is_admin() or user_id = auth.uid());
grant select on public.event_edits to authenticated;
revoke insert, update, delete on public.event_edits from anon, authenticated;

-- 수정 요청 보내기
create or replace function public.request_event_edit(p_event uuid, p_changes jsonb, p_reason text)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid(); v_nick text; e events%rowtype; c jsonb := '{}'::jsonb; v_id uuid;
  allowed text[] := array['MEET UP','TECHNO','HOUSE','TECH HOUSE','TRANCE','HARD DANCE','DNB','DUBSTEP','BASS','EDM','POP','ROCK','LIVE','ETC'];
  v text; g text[]; s date; en date;
begin
  if v_uid is null then raise exception 'login_required'; end if;
  select m.nickname into v_nick from members m where m.user_id = v_uid and m.status = 'member';
  if v_nick is null then raise exception 'member_only'; end if;
  select * into e from events where id = p_event and status = 'approved';
  if not found then raise exception 'not_found'; end if;
  if p_changes is null or jsonb_typeof(p_changes) <> 'object' then raise exception 'no_changes'; end if;
  if p_reason is not null and char_length(btrim(p_reason)) > 200 then raise exception 'invalid_reason'; end if;

  -- 칸마다 검사하고, 지금 값과 다른 것만 남겨요
  if p_changes ? 'title' then
    v := btrim(coalesce(p_changes->>'title', ''));
    if char_length(v) not between 1 and 90 then raise exception 'invalid_title'; end if;
    if v is distinct from e.title then c := c || jsonb_build_object('title', v); end if;
  end if;
  s := coalesce(nullif(p_changes->>'start_date', '')::date, e.start_date);
  en := case when p_changes ? 'end_date' then nullif(p_changes->>'end_date', '')::date else e.end_date end;
  if en is not null and en <= s then en := null; end if;
  if s is distinct from e.start_date then c := c || jsonb_build_object('start_date', s); end if;
  if en is distinct from e.end_date then c := c || jsonb_build_object('end_date', en); end if;
  if p_changes ? 'start_time' then
    v := nullif(btrim(coalesce(p_changes->>'start_time', '')), '');
    if v is not null and v !~ '^[0-2][0-9]:[0-5][0-9]$' then raise exception 'invalid_time'; end if;
    if v is distinct from e.start_time then c := c || jsonb_build_object('start_time', v); end if;
  end if;
  if p_changes ? 'venue' then
    v := nullif(btrim(coalesce(p_changes->>'venue', '')), '');
    if char_length(v) > 60 then raise exception 'invalid_venue'; end if;
    if v is distinct from e.venue then c := c || jsonb_build_object('venue', v); end if;
  end if;
  if p_changes ? 'genres' then
    if jsonb_typeof(p_changes->'genres') <> 'array' then raise exception 'invalid_genre'; end if;
    select coalesce(array_agg(x order by array_position(allowed, x)), '{}') into g
      from (select distinct jsonb_array_elements_text(p_changes->'genres') x) t;
    if not (g <@ allowed) then raise exception 'invalid_genre'; end if;
    if not (g @> e.genres and g <@ e.genres) then c := c || jsonb_build_object('genres', to_jsonb(g)); end if;
  end if;
  if p_changes ? 'url' then
    v := nullif(btrim(coalesce(p_changes->>'url', '')), '');
    if v is not null and (v !~* '^https?://' or char_length(v) > 300) then raise exception 'invalid_url'; end if;
    if v is distinct from e.url then c := c || jsonb_build_object('url', v); end if;
  end if;
  if p_changes ? 'kakao_url' then
    v := nullif(btrim(coalesce(p_changes->>'kakao_url', '')), '');
    if v is not null and (v !~* '^https://(open|pf|qr)\.kakao\.com/' or char_length(v) > 200) then raise exception 'invalid_kakao'; end if;
    if v is distinct from e.kakao_url then c := c || jsonb_build_object('kakao_url', v); end if;
  end if;
  if p_changes ? 'memo' then
    v := nullif(btrim(coalesce(p_changes->>'memo', '')), '');
    if char_length(v) > 600 then raise exception 'invalid_memo'; end if;
    if v is distinct from e.memo then c := c || jsonb_build_object('memo', v); end if;
  end if;
  if c = '{}'::jsonb then raise exception 'no_changes'; end if;

  -- 한 사람이 대기 중인 요청은 10건까지
  if (select count(*) from event_edits where user_id = v_uid and status = 'pending' and event_id <> p_event) >= 10 then
    raise exception 'too_many_requests';
  end if;
  delete from event_edits where event_id = p_event and user_id = v_uid and status = 'pending';
  insert into event_edits (event_id, user_id, nick, changes, reason)
  values (p_event, v_uid, left(v_nick, 30), c, nullif(btrim(coalesce(p_reason, '')), ''))
  returning id into v_id;
  return v_id;
end $$;

-- 운영진: 승인(행사에 반영) / 반려
create or replace function public.review_event_edit(p_edit uuid, p_approve boolean)
returns void
language plpgsql security definer set search_path = public as $$
declare r event_edits%rowtype; c jsonb;
begin
  if not public.is_admin() then raise exception 'admin_only'; end if;
  select * into r from event_edits where id = p_edit and status = 'pending' for update;
  if not found then raise exception 'not_found'; end if;
  if p_approve then
    c := r.changes;
    update events set
      title      = case when c ? 'title'      then c->>'title'                  else title end,
      start_date = case when c ? 'start_date' then (c->>'start_date')::date     else start_date end,
      end_date   = case when c ? 'end_date'   then (c->>'end_date')::date       else end_date end,
      start_time = case when c ? 'start_time' then c->>'start_time'             else start_time end,
      venue      = case when c ? 'venue'      then c->>'venue'                  else venue end,
      genres     = case when c ? 'genres'     then array(select jsonb_array_elements_text(c->'genres')) else genres end,
      url        = case when c ? 'url'        then c->>'url'                    else url end,
      kakao_url  = case when c ? 'kakao_url'  then c->>'kakao_url'              else kakao_url end,
      memo       = case when c ? 'memo'       then c->>'memo'                   else memo end,
      edited_by_name = r.nick
    where id = r.event_id;
  end if;
  update event_edits set status = case when p_approve then 'approved' else 'rejected' end,
         reviewed_at = now(), reviewed_by = auth.uid()
   where id = p_edit;
end $$;

revoke all on function public.request_event_edit(uuid, jsonb, text) from public, anon;
revoke all on function public.review_event_edit(uuid, boolean) from public, anon;
grant execute on function public.request_event_edit(uuid, jsonb, text) to authenticated;
grant execute on function public.review_event_edit(uuid, boolean) to authenticated;
