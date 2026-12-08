-- 롤링페이퍼: 배경 6종 모두 한 장에 10자리로 통일
-- 이미 20261207_rolling_paper.sql 을 실행한 DB에서 이것만 실행하면 돼요.

-- 1) 자리 수 함수: 모두 10
create or replace function public.rp_slot_count(p_bg text) returns int
language sql immutable as $$
  select 10  -- 배경 6종 모두 한 장에 10자리
$$;

-- 2) 이미 10번째 자리 이후(slot 10, 11)에 달린 쪽지가 있으면 빈 자리로 옮기기
do $$
declare r record; v_page int; v_slot int;
begin
  for r in select id, paper_id from public.rp_notes where slot >= 10 order by created_at loop
    perform pg_advisory_xact_lock(hashtext(r.paper_id::text));
    select pg.p, s.s into v_page, v_slot
      from generate_series(0, (select coalesce(max(page), 0) + 1 from public.rp_notes where paper_id = r.paper_id)) pg(p),
           generate_series(0, 9) s(s)
     where not exists (select 1 from public.rp_notes x where x.paper_id = r.paper_id and x.page = pg.p and x.slot = s.s)
     order by pg.p, s.s limit 1;
    update public.rp_notes set page = v_page, slot = v_slot where id = r.id;
  end loop;
end $$;
