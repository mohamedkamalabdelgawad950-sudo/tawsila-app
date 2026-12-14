-- Item 36: referral codes. Records only, no rewards, easy to add rewards later.

alter table public.profiles add column if not exists referral_code text;

-- كود لكل حساب، بيتولد مرة واحدة
create or replace function public.make_referral_code()
returns text
language plpgsql
volatile
security definer
set search_path to ''
as $fn$
declare
  v_alphabet text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_code text;
  i int;
begin
  for attempt in 1..12 loop
    v_code := '';
    for i in 1..8 loop
      v_code := v_code || substr(v_alphabet, 1 + floor(random() * length(v_alphabet))::int, 1);
    end loop;
    if not exists (select 1 from public.profiles p where p.referral_code = v_code) then
      return v_code;
    end if;
  end loop;
  raise exception 'referral_code_generation_failed';
end;
$fn$;

create or replace function public.profiles_set_referral_code()
returns trigger
language plpgsql
security definer
set search_path to ''
as $fn$
begin
  if new.referral_code is null or btrim(new.referral_code) = '' then
    new.referral_code := public.make_referral_code();
  end if;
  return new;
end;
$fn$;

drop trigger if exists profiles_referral_code_trg on public.profiles;
create trigger profiles_referral_code_trg
  before insert on public.profiles
  for each row execute function public.profiles_set_referral_code();

update public.profiles set referral_code = public.make_referral_code()
 where referral_code is null or btrim(referral_code) = '';

create unique index if not exists profiles_referral_code_key
  on public.profiles (upper(referral_code)) where referral_code is not null;

-- جدول العلاقات: صف واحد لكل حساب جديد، ومفيش طريقة من العميل يغيّره
create table if not exists public.referrals (
  id uuid primary key default gen_random_uuid(),
  referrer_id uuid not null references public.profiles(id) on delete cascade,
  referred_id uuid not null references public.profiles(id) on delete cascade,
  code text not null,
  state text not null default 'recorded',
  reward_amount numeric not null default 0,
  note text,
  created_at timestamptz not null default now()
);
create unique index if not exists referrals_referred_key on public.referrals (referred_id);
create index if not exists referrals_referrer_idx on public.referrals (referrer_id, created_at desc);

alter table public.referrals enable row level security;
revoke all on table public.referrals from anon, authenticated;
grant select on table public.referrals to authenticated;

drop policy if exists referrals_read_own on public.referrals;
create policy referrals_read_own on public.referrals
  for select to authenticated
  using (referrer_id = auth.uid() or referred_id = auth.uid());

-- تسجيل العلاقة: مرة واحدة، ومفيش كود للحساب نفسه
create or replace function public.apply_referral(p_code text)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_code text := upper(btrim(coalesce(p_code, '')));
  v_referrer uuid;
  v_existing public.referrals;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if v_code = '' then
    return jsonb_build_object('ok', false, 'reason', 'empty_code');
  end if;
  select p.id into v_referrer from public.profiles p where upper(p.referral_code) = v_code limit 1;
  if v_referrer is null then
    return jsonb_build_object('ok', false, 'reason', 'unknown_code');
  end if;
  if v_referrer = v_uid then
    return jsonb_build_object('ok', false, 'reason', 'own_code');
  end if;
  select * into v_existing from public.referrals r where r.referred_id = v_uid;
  if v_existing.id is not null then
    return jsonb_build_object('ok', false, 'reason', 'already_referred', 'referrer', v_existing.referrer_id);
  end if;
  -- حساب عنده طلبات خلاص مش إحالة جديدة
  if exists (select 1 from public.orders o where o.customer_id = v_uid) then
    return jsonb_build_object('ok', false, 'reason', 'has_orders');
  end if;
  begin
    insert into public.referrals (referrer_id, referred_id, code)
    values (v_referrer, v_uid, v_code);
  exception when unique_violation then
    select * into v_existing from public.referrals r where r.referred_id = v_uid;
    return jsonb_build_object('ok', false, 'reason', 'already_referred', 'referrer', v_existing.referrer_id);
  end;
  return jsonb_build_object('ok', true, 'referrer', v_referrer);
end;
$fn$;
revoke all on function public.apply_referral(text) from public, anon;
grant execute on function public.apply_referral(text) to authenticated;

-- قراءة كود الحساب (لو حابب التطبيق يناديه بدل قراءة البروفايل مباشرة)
create or replace function public.my_referral_code()
returns text
language sql
stable security definer
set search_path to ''
as $$
  select p.referral_code from public.profiles p where p.id = auth.uid();
$$;
revoke all on function public.my_referral_code() from public, anon;
grant execute on function public.my_referral_code() to authenticated;
