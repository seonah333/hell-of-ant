-- 랜덤 놀러가기: "내가 3개 다 쓴 곳 빼기" → 5개로 (쪽지 제한이 5개라서. 20261208_rolling_paper_list.sql 다음에 실행)
-- 바뀌는 것은 숫자 하나(3 → 5)뿐, 나머지는 원래 함수 그대로
-- 되돌리기: 20261208_rolling_paper_list.sql 의 rp_random 부분을 다시 실행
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
    and coalesce(x.m, 0) < 5
    and (p_exclude is null or r.id <> p_exclude)
  order by (coalesce(x.m, 0) > 0), random() * (1 + coalesce(x.c, 0))
  limit 1
$$;
revoke all on function public.rp_random(uuid) from public;
grant execute on function public.rp_random(uuid) to anon, authenticated;
