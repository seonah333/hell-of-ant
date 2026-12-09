-- 20261208_event_edit_requests.sql 되돌리기
drop function if exists public.review_event_edit(uuid, boolean);
drop function if exists public.request_event_edit(uuid, jsonb, text);
drop table if exists public.event_edits;
alter table public.events drop column if exists edited_by_name;
