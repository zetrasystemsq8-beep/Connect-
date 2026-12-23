-- Batch 7 Stage B corrective migration (append-only).
-- Why: ONE launch item per app opening (Batch 8 contract). The winner has priority; the Batch 8 ad picker is
-- asked ONLY when no winner will be shown, so ad caps are never spent on an ad that is not displayed.
-- The app now records impressions and clicks with the Batch 8 functions. Switch off any time with the flag
-- campus_star_launch_ads = false (Admin > Platform settings is not wired to it; use SQL).
insert into public.connect_platform_settings (key, bool_value, description)
values ('campus_star_launch_ads', true, 'Let the Campus Star launch composer also request a Batch 8 ad')
on conflict (key) do nothing;

create or replace function public.connect_star_launch()
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); today date := public.connect_star_lagos_today(); w record; show boolean;
        w_json jsonb := null; ad jsonb := null; src text := null;
begin
  if me is null then raise exception 'Not signed in'; end if;
  select coalesce((select show_spotlight from public.connect_user_settings where user_id = me), true) into show;
  if show then
    select * into w from public.connect_star_winners
     where status = 'published' and now() >= launch_starts_at and now() < launch_ends_at
     order by launch_starts_at desc limit 1;
    if w.id is not null and not exists (select 1 from public.connect_star_launch_seen s
         where s.user_id = me and s.kind = 'star_winner' and s.item_id = w.id and s.seen_on = today) then
      w_json := jsonb_build_object('id', w.id, 'full_name', w.full_name, 'department', w.department, 'faculty', w.faculty,
                'bio', w.bio, 'photo_path', w.photo_path, 'week_label', w.week_label, 'launch_ends_at', w.launch_ends_at);
    end if;
  end if;
  if w_json is null and public.connect_flag('campus_star_launch_ads') then
    if to_regprocedure('public.connect_ads_pick_launch_v2()') is not null then
      src := 'connect_ads_pick_launch_v2';
    elsif to_regprocedure('public.connect_ads_pick_launch()') is not null then
      src := 'connect_ads_pick_launch';
    end if;
    if src is not null then
      begin
        execute format('select to_jsonb(t) from public.%I() t limit 1', src) into ad;
      exception when others then
        ad := null; src := null;
      end;
    end if;
  end if;
  return jsonb_build_object('winner', w_json, 'ad', ad, 'ad_source', src);
end $$;
