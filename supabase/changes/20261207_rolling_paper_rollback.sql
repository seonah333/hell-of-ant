-- 크리스마스 롤링페이퍼 되돌리기 (쪽지·롤링페이퍼 데이터가 모두 지워져요)
drop function if exists public.rp_report(uuid);
drop function if exists public.rp_hide(uuid);
drop function if exists public.rp_open(uuid);
drop function if exists public.rp_add_note(uuid, text, text, text, text, text, int, int);
drop function if exists public.rp_board(uuid);
drop function if exists public.rp_slot_count(text);
drop table if exists public.rp_reports;
drop table if exists public.rp_notes;
drop table if exists public.rp_papers;
