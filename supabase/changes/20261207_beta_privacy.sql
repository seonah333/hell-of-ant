-- 베타 노출 좁히기 (데이터는 그대로)
-- 1) 회원 표: 직접 조회는 본인 행 + 운영진만. 다른 회원에게는 보일 4가지(닉네임·사진·인스타·장르)만 member_cards() 로
-- 2) 롤링페이퍼: 목록 조회를 막고, 번호(id)로 한 장만 rp_paper() 로
-- 되돌리기: 맨 아래 주석의 "되돌리기" 블록 실행

-- 1) 회원 표
drop policy if exists "members read" on public.members;
create policy "members read" on public.members for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

create or replace function public.member_cards()
returns table (user_id uuid, nickname text, avatar_url text, instagram text, genres text[])
language sql stable security definer set search_path = public as $$
  select m.user_id, m.nickname, m.avatar_url, m.instagram, m.genres
    from members m
   where (public.is_member() or public.is_admin())
     and (m.status = 'member' or m.user_id = auth.uid() or public.is_admin())
$$;
revoke all on function public.member_cards() from public, anon;
grant execute on function public.member_cards() to authenticated;

-- 2) 롤링페이퍼
drop policy if exists rp_papers_read on public.rp_papers;
create policy rp_papers_read on public.rp_papers for select to authenticated
  using (owner_id = auth.uid() and now() < timestamptz '2027-01-07 00:00:00+09');

create or replace function public.rp_paper(p_paper uuid)
returns table (id uuid, title text, bg text, owner_id uuid)
language plpgsql stable security definer set search_path = public as $$
begin
  if now() >= timestamptz '2027-01-07 00:00:00+09' then raise exception 'ended'; end if;
  return query select r.id, r.title, r.bg, r.owner_id from rp_papers r where r.id = p_paper;
end $$;
revoke all on function public.rp_paper(uuid) from public;
grant execute on function public.rp_paper(uuid) to anon, authenticated;

-- 되돌리기
-- drop policy if exists "members read" on public.members;
-- create policy "members read" on public.members for select to authenticated
--   using ((user_id = auth.uid()) or is_admin() or ((status = 'member') and is_member()));
-- drop function if exists public.member_cards();
-- drop policy if exists rp_papers_read on public.rp_papers;
-- create policy rp_papers_read on public.rp_papers for select to anon, authenticated using (now() < timestamptz '2027-01-07 00:00:00+09');
-- drop function if exists public.rp_paper(uuid);
