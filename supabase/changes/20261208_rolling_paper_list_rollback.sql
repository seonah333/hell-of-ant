-- 20261208_rolling_paper_list.sql 되돌리기
drop function if exists public.rp_random(uuid);
drop function if exists public.rp_list(int, int);
drop function if exists public.rp_paper(uuid);
drop policy if exists rp_papers_read_own on public.rp_papers;
drop policy if exists rp_papers_read on public.rp_papers;
create policy rp_papers_read on public.rp_papers for select to anon, authenticated using (true);
alter table public.rp_papers drop column if exists owner_nick;
alter table public.rp_papers drop column if exists listed;
