-- 롤링페이퍼: 다른 크루원 롤링페이퍼 리스트 + 랜덤으로 놀러가기
-- 20261207_rolling_paper.sql (+ slots10) 실행 후에 실행해요.
-- 공개 방식: 기본 공개(listed = true), 주인이 끌 수 있음 (기존 RLS update 정책 그대로 사용)

alter table public.rp_papers add column if not exists listed boolean not null default true;
alter table public.rp_papers add column if not exists owner_nick text
  check (owner_nick is null or char_length(owner_nick) between 1 and 12);

-- 리스트에서 숨긴 롤링페이퍼가 테이블 직접 조회로 드러나지 않도록:
-- 테이블 select는 '내 것'만, 링크로 여는 단건 조회는 rp_paper() 함수로
drop policy if exists rp_papers_read on public.rp_papers;
drop policy if exists rp_papers_read_own on public.rp_papers;
create policy rp_papers_read_own on public.rp_papers for select to authenticated using (owner_id = auth.uid());

create or replace function public.rp_paper(p_paper uuid)
returns table (id uuid, title text, bg text, owner_id uuid, listed boolean, owner_nick text)
language sql stable security definer set search_path = public as $$
  select r.id, r.title, r.bg, r.owner_id, r.listed, r.owner_nick from rp_papers r where r.id = p_paper
$$;

-- 리스트: 공개된 롤링페이퍼만, 내 것은 빼고, 쪽지 적은 순 → 최근 만든 순
-- 내용(본문)은 절대 내보내지 않고 제목·배경·주인 닉네임·쪽지 수·내가 쓴 수만
create or replace function public.rp_list(p_limit int default 30, p_offset int default 0)
returns table (id uuid, title text, bg text, owner_nick text, note_count int, my_count int)
language sql stable security definer set search_path = public as $$
  select r.id, r.title, r.bg, r.owner_nick,
         coalesce(x.c, 0)::int as note_count, coalesce(x.m, 0)::int as my_count
  from rp_papers r
  left join lateral (
    select count(*) filter (where not n.hidden) as c,
           count(*) filter (where n.author_id = auth.uid()) as m
    from rp_notes n where n.paper_id = r.id
  ) x on true
  where r.listed and r.owner_id is distinct from auth.uid()
  order by note_count asc, r.created_at desc, r.id
  limit least(greatest(coalesce(p_limit, 30), 1), 50) offset greatest(coalesce(p_offset, 0), 0)
$$;

-- 랜덤: 공개 + 내 것 아님 + 내가 3개 다 쓰지 않은 곳
-- 아직 안 쓴 곳 우선, 쪽지가 적을수록 더 잘 뽑힘. p_exclude = 지금 보고 있는 롤링페이퍼(연속으로 같은 곳 방지)
create or replace function public.rp_random(p_exclude uuid default null)
returns uuid
language sql volatile security definer set search_path = public as $$
  select r.id
  from rp_papers r
  left join lateral (
    select count(*) filter (where not n.hidden) as c,
           count(*) filter (where n.author_id = auth.uid()) as m
    from rp_notes n where n.paper_id = r.id
  ) x on true
  where r.listed and r.owner_id is distinct from auth.uid()
    and coalesce(x.m, 0) < 3
    and (p_exclude is null or r.id <> p_exclude)
  order by (coalesce(x.m, 0) > 0), random() * (1 + coalesce(x.c, 0))
  limit 1
$$;

revoke all on function public.rp_paper(uuid) from public;
revoke all on function public.rp_list(int, int) from public;
revoke all on function public.rp_random(uuid) from public;
grant execute on function public.rp_paper(uuid) to anon, authenticated;
grant execute on function public.rp_list(int, int) to anon, authenticated;
grant execute on function public.rp_random(uuid) to anon, authenticated;
