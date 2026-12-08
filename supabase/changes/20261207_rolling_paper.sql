-- 크리스마스 롤링페이퍼 (베타 시험용)
-- 개봉: 2026-12-25 00:00 KST / 마감: 2027-01-01 00:00 KST (= 12/31 23:59)
-- 되돌리기: 20261207_rolling_paper_rollback.sql

create extension if not exists pgcrypto;

create table if not exists public.rp_papers (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null unique references auth.users(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 20),
  bg text not null default 'tree' check (bg in ('tree','snow','party','sock','wreath','snowman')),
  created_at timestamptz not null default now()
);

create table if not exists public.rp_notes (
  id uuid primary key default gen_random_uuid(),
  paper_id uuid not null references public.rp_papers(id) on delete cascade,
  author_id uuid not null references auth.users(id) on delete cascade,
  nick text not null check (char_length(nick) between 1 and 12),
  deco text not null check (deco in ('ball','star','bell','heart','candy','cookie','cocoa','gift','snowman','sock','mitten','hat')),
  color text not null check (color in ('red','green','gold','blue','purple','pink')),
  paper_style text not null check (paper_style in ('cream','check','snow','letter')),
  body text not null check (char_length(body) between 1 and 200),
  page int not null check (page >= 0),
  slot int not null check (slot >= 0),
  hidden boolean not null default false,
  created_at timestamptz not null default now(),
  unique (paper_id, page, slot)
);
create index if not exists rp_notes_paper_idx on public.rp_notes(paper_id);

create table if not exists public.rp_reports (
  note_id uuid not null references public.rp_notes(id) on delete cascade,
  reporter_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (note_id, reporter_id)
);

alter table public.rp_papers enable row level security;
alter table public.rp_notes enable row level security;
alter table public.rp_reports enable row level security;

-- 롤링페이퍼(제목·배경)는 링크를 아는 누구나 볼 수 있음. 만들기·수정은 본인만, 마감 전까지.
drop policy if exists rp_papers_read on public.rp_papers;
create policy rp_papers_read on public.rp_papers for select to anon, authenticated using (true);
drop policy if exists rp_papers_insert on public.rp_papers;
create policy rp_papers_insert on public.rp_papers for insert to authenticated
  with check (owner_id = auth.uid() and now() < timestamptz '2027-01-01 00:00:00+09');
drop policy if exists rp_papers_update on public.rp_papers;
create policy rp_papers_update on public.rp_papers for update to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());
-- rp_notes, rp_reports 는 정책 없음 = 직접 조회·수정 불가. 아래 함수로만 접근.

create or replace function public.rp_slot_count(p_bg text) returns int
language sql immutable as $$
  select 10  -- 배경 6종 모두 한 장에 10자리
$$;

-- 개봉 전 보드: 장식·색·닉네임·자리만 (내용 없음)
create or replace function public.rp_board(p_paper uuid)
returns table (id uuid, nick text, deco text, color text, page int, slot int, mine boolean)
language sql stable security definer set search_path = public as $$
  select n.id, n.nick, n.deco, n.color, n.page, n.slot, (n.author_id = auth.uid())
  from rp_notes n where n.paper_id = p_paper and not n.hidden
  order by n.page, n.slot
$$;

-- 쪽지 남기기: 자리는 서버가 최종 배정 (원하는 자리가 차 있으면 같은 페이지 빈자리 → 다른 페이지 → 새 페이지)
create or replace function public.rp_add_note(
  p_paper uuid, p_nick text, p_deco text, p_color text, p_style text, p_body text, p_page int, p_slot int)
returns table (id uuid, page int, slot int)
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid(); v_owner uuid; v_bg text; v_n int; v_page int; v_slot int; v_id uuid;
  v_max_page int;
begin
  if v_uid is null then raise exception 'login_required'; end if;
  if now() >= timestamptz '2027-01-01 00:00:00+09' then raise exception 'closed'; end if;
  select r.owner_id, r.bg into v_owner, v_bg from rp_papers r where r.id = p_paper;
  if v_owner is null then raise exception 'not_found'; end if;
  if v_owner = v_uid then raise exception 'own_paper'; end if;
  if (select count(*) from rp_notes x where x.paper_id = p_paper and x.author_id = v_uid) >= 3 then
    raise exception 'limit_3';
  end if;
  perform pg_advisory_xact_lock(hashtext(p_paper::text));
  v_n := rp_slot_count(v_bg);
  if p_page is not null and p_slot is not null and p_page >= 0 and p_slot >= 0 and p_slot < v_n
     and not exists (select 1 from rp_notes x where x.paper_id = p_paper and x.page = p_page and x.slot = p_slot) then
    v_page := p_page; v_slot := p_slot;
  else
    select coalesce(max(x.page), 0) into v_max_page from rp_notes x where x.paper_id = p_paper;
    select pg.p, s.s into v_page, v_slot
      from generate_series(0, v_max_page + 1) pg(p), generate_series(0, v_n - 1) s(s)
      where not exists (select 1 from rp_notes x where x.paper_id = p_paper and x.page = pg.p and x.slot = s.s)
      order by (pg.p <> coalesce(p_page, 0)), pg.p, s.s
      limit 1;
  end if;
  insert into rp_notes (paper_id, author_id, nick, deco, color, paper_style, body, page, slot)
  values (p_paper, v_uid, btrim(p_nick), p_deco, p_color, p_style, btrim(p_body), v_page, v_slot)
  returning rp_notes.id into v_id;
  return query select v_id, v_page, v_slot;
end $$;

-- 개봉 후 내용: 주인만, 12/25 0시(KST)부터
create or replace function public.rp_open(p_paper uuid)
returns table (id uuid, nick text, deco text, color text, paper_style text, body text, page int, slot int, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null or not exists (select 1 from rp_papers r where r.id = p_paper and r.owner_id = auth.uid()) then
    raise exception 'owner_only';
  end if;
  if now() < timestamptz '2026-12-25 00:00:00+09' then raise exception 'not_yet'; end if;
  return query select n.id, n.nick, n.deco, n.color, n.paper_style, n.body, n.page, n.slot, n.created_at
    from rp_notes n where n.paper_id = p_paper and not n.hidden order by n.page, n.slot;
end $$;

-- 주인이 쪽지 숨기기
create or replace function public.rp_hide(p_note uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update rp_notes n set hidden = true
   where n.id = p_note and exists (select 1 from rp_papers r where r.id = n.paper_id and r.owner_id = auth.uid());
  if not found then raise exception 'owner_only'; end if;
end $$;

-- 신고: 3번 쌓이면 자동 숨김
create or replace function public.rp_report(p_note uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'login_required'; end if;
  insert into rp_reports (note_id, reporter_id) values (p_note, auth.uid()) on conflict do nothing;
  update rp_notes set hidden = true
   where id = p_note and (select count(*) from rp_reports where note_id = p_note) >= 3;
end $$;

revoke all on function public.rp_board(uuid) from public;
revoke all on function public.rp_add_note(uuid, text, text, text, text, text, int, int) from public;
revoke all on function public.rp_open(uuid) from public;
revoke all on function public.rp_hide(uuid) from public;
revoke all on function public.rp_report(uuid) from public;
grant execute on function public.rp_board(uuid) to anon, authenticated;
grant execute on function public.rp_add_note(uuid, text, text, text, text, text, int, int) to authenticated;
grant execute on function public.rp_open(uuid) to authenticated;
grant execute on function public.rp_hide(uuid) to authenticated;
grant execute on function public.rp_report(uuid) to authenticated;
-- 테이블 권한 (RLS 정책이 실제 접근 범위를 제한함)
grant select on public.rp_papers to anon, authenticated;
grant insert, update on public.rp_papers to authenticated;
