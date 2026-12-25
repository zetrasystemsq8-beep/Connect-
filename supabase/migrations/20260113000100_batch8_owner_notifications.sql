-- =====================================================================
-- Batch 8 add-on: tell business owners (and admins) when something changes.
-- Uses triggers only. No Batch 8 function or table is changed or replaced.
-- A failure here can never break an approval: every trigger swallows its own errors.
-- Owners are not notified about their own actions. Phone push follows automatically.
-- =====================================================================

create or replace function public.connect_biz_notify_user(p_user uuid, p_title text, p_body text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_user is null then return; end if;
  if not public.connect_wants_notification(p_user, 'system') then return; end if;
  insert into public.connect_notifications (user_id, kind, title, body, link)
  values (p_user, 'system', p_title, left(coalesce(p_body, ''), 200), '/explore');
exception when others then
  null;
end $$;

create or replace function public.connect_biz_notify_admins(p_title text, p_body text)
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into public.connect_notifications (user_id, kind, title, body, link)
  select distinct r.user_id, 'system', p_title, left(coalesce(p_body, ''), 200), '/profile/admin'
  from public.connect_user_roles r
  where r.role in ('admin', 'super_admin') and r.user_id is distinct from auth.uid();
exception when others then
  null;
end $$;

-- ---------- businesses ----------
create or replace function public.connect_biz_trg_business_status()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status is not distinct from old.status then return new; end if;
  if new.status = 'pending' then
    perform public.connect_biz_notify_admins('New business waiting for approval', new.name);
  elsif auth.uid() is distinct from new.owner_id then
    if new.status = 'approved' and old.status = 'suspended' then
      perform public.connect_biz_notify_user(new.owner_id, 'Your business is back', new.name || ' is visible in the directory again.');
    elsif new.status = 'approved' then
      perform public.connect_biz_notify_user(new.owner_id, 'Your business is live', new.name || ' was approved and is now in the directory.');
    elsif new.status = 'rejected' then
      perform public.connect_biz_notify_user(new.owner_id, 'Business not approved',
        new.name || ': ' || coalesce(nullif(new.review_note, ''), 'open it to see what to fix, then submit again.'));
    elsif new.status = 'suspended' then
      perform public.connect_biz_notify_user(new.owner_id, 'Business suspended',
        new.name || ': ' || coalesce(nullif(new.suspended_reason, ''), 'contact an administrator for details.'));
    end if;
  end if;
  return new;
exception when others then
  return new;
end $$;

drop trigger if exists connect_biz_notify_business on public.connect_biz_businesses;
create trigger connect_biz_notify_business
  after update of status on public.connect_biz_businesses
  for each row execute function public.connect_biz_trg_business_status();

-- ---------- verification (separate from payments, as always) ----------
create or replace function public.connect_biz_trg_verif_status()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_owner uuid; v_name text;
begin
  select b.owner_id, b.name into v_owner, v_name from public.connect_biz_businesses b where b.id = new.business_id;
  if tg_op = 'INSERT' then
    if new.status = 'pending' then
      perform public.connect_biz_notify_admins('New business verification request', v_name);
    end if;
    return new;
  end if;
  if new.status is not distinct from old.status then return new; end if;
  if new.status = 'pending' then
    perform public.connect_biz_notify_admins('New business verification request', v_name);
  elsif auth.uid() is distinct from v_owner then
    if new.status in ('approved', 'verified') then
      perform public.connect_biz_notify_user(v_owner, 'Your business is verified', v_name || ' now shows the Verified badge.');
    elsif new.status = 'rejected' then
      perform public.connect_biz_notify_user(v_owner, 'Verification not approved',
        v_name || ': ' || coalesce(nullif(new.note, ''), 'open it to see what to fix.'));
    elsif new.status = 'revoked' then
      perform public.connect_biz_notify_user(v_owner, 'Verification removed',
        v_name || ': ' || coalesce(nullif(new.note, ''), 'contact an administrator for details.'));
    end if;
  end if;
  return new;
exception when others then
  return new;
end $$;

drop trigger if exists connect_biz_notify_verif on public.connect_biz_verifications;
create trigger connect_biz_notify_verif
  after insert or update of status on public.connect_biz_verifications
  for each row execute function public.connect_biz_trg_verif_status();

-- ---------- ad campaigns ----------
create or replace function public.connect_biz_trg_campaign_status()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_owner uuid;
begin
  select b.owner_id into v_owner from public.connect_biz_businesses b where b.id = new.business_id;
  if tg_op = 'UPDATE' and new.status is not distinct from old.status then return new; end if;
  if new.status = 'pending' then
    perform public.connect_biz_notify_admins('Ad campaign waiting for approval', new.title);
  elsif auth.uid() is distinct from v_owner then
    if new.status = 'approved' and tg_op = 'UPDATE' and old.status = 'paused' then
      perform public.connect_biz_notify_user(v_owner, 'Campaign resumed', new.title || ' is running again.');
    elsif new.status = 'approved' then
      perform public.connect_biz_notify_user(v_owner, 'Ad campaign approved', new.title || ' will run from its start date.');
    elsif new.status = 'rejected' then
      perform public.connect_biz_notify_user(v_owner, 'Ad campaign not approved',
        new.title || ': ' || coalesce(nullif(new.review_note, ''), 'open it to see what to change.'));
    elsif new.status = 'paused' then
      perform public.connect_biz_notify_user(v_owner, 'Ad campaign paused',
        new.title || ': ' || coalesce(nullif(new.review_note, ''), 'an administrator paused it.'));
    elsif new.status = 'ended' then
      perform public.connect_biz_notify_user(v_owner, 'Ad campaign finished',
        new.title || ': ' || coalesce(new.impressions_total, 0) || ' views and ' || coalesce(new.clicks_total, 0) || ' clicks.');
    end if;
  end if;
  return new;
exception when others then
  return new;
end $$;

drop trigger if exists connect_biz_notify_campaign on public.connect_ads_campaigns;
create trigger connect_biz_notify_campaign
  after insert or update of status on public.connect_ads_campaigns
  for each row execute function public.connect_biz_trg_campaign_status();

-- internal only
revoke all on function public.connect_biz_notify_user(uuid, text, text) from public, anon, authenticated;
revoke all on function public.connect_biz_notify_admins(text, text) from public, anon, authenticated;
revoke all on function public.connect_biz_trg_business_status() from public, anon, authenticated;
revoke all on function public.connect_biz_trg_verif_status() from public, anon, authenticated;
revoke all on function public.connect_biz_trg_campaign_status() from public, anon, authenticated;
