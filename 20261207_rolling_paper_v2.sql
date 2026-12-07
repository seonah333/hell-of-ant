-- 크리스마스 롤링페이퍼 v2 (20261207_rolling_paper.sql 다음에 실행)
-- 바뀌는 것
--   1) 쪽지 개수: 한 롤링페이퍼에 작성자당 3개 → 5개 (에러 코드 limit_5)
--   2) 1월 7일 0시(KST)부터 전부 닫힘: 보기·쓰기·열기·숨기기·신고 → 'ended'
--   3) 롤링페이퍼(제목·배경) 고치기에도 마감(1월 1일 0시) 적용
--   4) 쪽지 개수 세기를 줄 세우기(잠금) 뒤로 옮김 → 동시에 여러 번 보내도 5개를 넘지 않음
-- 되돌리기: 20261207_rolling_paper.sql 을 다시 실행하면 원래 함수·정책으로 돌아감(데이터는 그대로)

-- 2) 롤링페이퍼 읽기·고치기 정책
drop policy if exists rp_papers_read on public.rp_papers;
create policy rp_papers_read on public.rp_papers for select to anon, authenticated
  using (now() < timestamptz '2027-01-07 00:00:00+09');
drop policy if exists rp_papers_update on public.rp_papers;
create policy rp_papers_update on public.rp_papers for update to authenticated
  using (owner_id = auth.uid() and now() < timestamptz '2027-01-01 00:00:00+09')
  with check (owner_id = auth.uid() and now() < timestamptz '2027-01-01 00:00:00+09');

-- 보드
create or replace function public.rp_board(p_paper uuid)
returns table (id uuid, nick text, deco text, color text, page int, slot int, mine boolean)
language plpgsql stable security definer set search_path = public as $$
begin
  if now() >= timestamptz '2027-01-07 00:00:00+09' then raise exception 'ended'; end if;
  return query select n.id, n.nick, n.deco, n.color, n.page, n.slot, (n.author_id = auth.uid())
    from rp_notes n where n.paper_id = p_paper and not n.hidden
    order by n.page, n.slot;
end $$;

-- 1)·4) 쪽지 남기기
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
  perform pg_advisory_xact_lock(hashtext(p_paper::text));
  if (select count(*) from rp_notes x where x.paper_id = p_paper and x.author_id = v_uid) >= 5 then
    raise exception 'limit_5';
  end if;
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

-- 열기: 주인 + 12/25 0시부터 1/6 23:59 까지
create or replace function public.rp_open(p_paper uuid)
returns table (id uuid, nick text, deco text, color text, paper_style text, body text, page int, slot int, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if now() >= timestamptz '2027-01-07 00:00:00+09' then raise exception 'ended'; end if;
  if auth.uid() is null or not exists (select 1 from rp_papers r where r.id = p_paper and r.owner_id = auth.uid()) then
    raise exception 'owner_only';
  end if;
  if now() < timestamptz '2026-12-25 00:00:00+09' then raise exception 'not_yet'; end if;
  return query select n.id, n.nick, n.deco, n.color, n.paper_style, n.body, n.page, n.slot, n.created_at
    from rp_notes n where n.paper_id = p_paper and not n.hidden order by n.page, n.slot;
end $$;

create or replace function public.rp_hide(p_note uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if now() >= timestamptz '2027-01-07 00:00:00+09' then raise exception 'ended'; end if;
  update rp_notes n set hidden = true
   where n.id = p_note and exists (select 1 from rp_papers r where r.id = n.paper_id and r.owner_id = auth.uid());
  if not found then raise exception 'owner_only'; end if;
end $$;

create or replace function public.rp_report(p_note uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if now() >= timestamptz '2027-01-07 00:00:00+09' then raise exception 'ended'; end if;
  if auth.uid() is null then raise exception 'login_required'; end if;
  insert into rp_reports (note_id, reporter_id) values (p_note, auth.uid()) on conflict do nothing;
  update rp_notes set hidden = true
   where id = p_note and (select count(*) from rp_reports where note_id = p_note) >= 3;
end $$;

-- 권한은 v1 과 같음 (create or replace 는 기존 권한을 유지하지만 확실히 다시 적음)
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

-- 확인(실행 뒤):
--   select pg_get_functiondef('public.rp_add_note(uuid,text,text,text,text,text,int,int)'::regprocedure) like '%limit_5%';  -- true
--   select policyname, qual from pg_policies where tablename = 'rp_papers';
