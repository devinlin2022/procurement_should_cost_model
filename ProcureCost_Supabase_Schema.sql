-- ProcureCost / 五金件 Should Cost 工作台
-- 在 Supabase 新项目的 SQL Editor 中完整执行一次。
-- 本脚本不会 DROP 业务表，也不会清空任何数据。
-- 第一次执行后，请先在 Authentication > Users 创建管理员账号，
-- 再把下方示例邮箱改成你的邮箱并单独执行管理员激活语句。

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text unique,
  display_name text not null default '新用户',
  role text not null default 'viewer' check (role in ('admin', 'buyer', 'viewer')),
  is_active boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.materials (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  category text not null,
  grade text not null,
  density_kg_m3 numeric,
  base_price_per_kg numeric not null default 0 check (base_price_per_kg >= 0),
  scrap_price_per_kg numeric not null default 0 check (scrap_price_per_kg >= 0),
  default_loss_rate numeric not null default 0.15 check (default_loss_rate >= 0 and default_loss_rate < 1),
  currency text not null default 'CNY',
  tax_rate numeric not null default 0.13 check (tax_rate >= 0 and tax_rate < 1),
  region text not null default '中国',
  price_source text not null default '',
  effective_from date not null default current_date,
  effective_to date,
  low_price_threshold numeric not null default 0.75 check (low_price_threshold > 0 and low_price_threshold <= 1),
  notes text not null default '',
  is_active boolean not null default true,
  is_demo boolean not null default false,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.processes (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  category text not null,
  pricing_unit text not null check (pricing_unit in ('hour', 'kg', 'm2', 'piece', 'point', 'batch')),
  rate numeric not null default 0 check (rate >= 0),
  currency text not null default 'CNY',
  setup_minutes numeric not null default 0 check (setup_minutes >= 0),
  default_yield_rate numeric not null default 0.98 check (default_yield_rate > 0 and default_yield_rate <= 1),
  effective_from date not null default current_date,
  notes text not null default '',
  is_active boolean not null default true,
  is_demo boolean not null default false,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.parts (
  id uuid primary key default gen_random_uuid(),
  part_number text not null unique,
  name text not null,
  drawing_number text not null default '',
  revision text not null default 'A',
  material_id uuid references public.materials(id),
  blank_dimensions text not null default '',
  net_weight_kg numeric not null default 0 check (net_weight_kg >= 0),
  gross_weight_kg numeric not null default 0 check (gross_weight_kg >= 0),
  surface_area_m2 numeric not null default 0 check (surface_area_m2 >= 0),
  masking_points integer not null default 0 check (masking_points >= 0),
  annual_volume numeric not null default 0 check (annual_volume >= 0),
  owner_id uuid references public.profiles(id),
  status text not null default '草稿' check (status in ('草稿', '测算中', '已批准', '已停用')),
  notes text not null default '',
  is_demo boolean not null default false,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (gross_weight_kg = 0 or net_weight_kg = 0 or gross_weight_kg >= net_weight_kg)
);

create table if not exists public.part_processes (
  id uuid primary key default gen_random_uuid(),
  part_id uuid not null references public.parts(id) on delete cascade,
  process_id uuid not null references public.processes(id),
  sequence_no integer not null check (sequence_no > 0),
  quantity_per_part numeric not null default 0 check (quantity_per_part >= 0),
  setup_minutes numeric not null default 0 check (setup_minutes >= 0),
  batch_size numeric not null default 1 check (batch_size > 0),
  notes text not null default '',
  is_demo boolean not null default false,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(part_id, sequence_no)
);

create table if not exists public.cost_models (
  id uuid primary key default gen_random_uuid(),
  part_id uuid not null references public.parts(id) on delete cascade,
  version integer not null default 1,
  status text not null default '草稿' check (status in ('草稿', '已批准', '已归档')),
  manufacturing_loss_rate numeric not null default 0.03 check (manufacturing_loss_rate >= 0 and manufacturing_loss_rate < 1),
  overhead_rate numeric not null default 0.08 check (overhead_rate >= 0 and overhead_rate < 1),
  profit_rate numeric not null default 0.10 check (profit_rate >= 0 and profit_rate < 1),
  vat_rate numeric not null default 0.13 check (vat_rate >= 0 and vat_rate < 1),
  tooling_per_part numeric not null default 0,
  packaging_per_part numeric not null default 0,
  logistics_per_part numeric not null default 0,
  direct_cost numeric not null default 0,
  tax_exclusive_target numeric not null default 0,
  tax_inclusive_target numeric not null default 0,
  approved_by uuid references public.profiles(id),
  approved_at timestamptz,
  is_demo boolean not null default false,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(part_id, version)
);

create table if not exists public.cost_lines (
  id uuid primary key default gen_random_uuid(),
  model_id uuid not null references public.cost_models(id) on delete cascade,
  line_type text not null,
  description text not null,
  process_id uuid references public.processes(id),
  quantity numeric not null default 0,
  unit text not null default '',
  unit_rate numeric not null default 0,
  amount numeric not null default 0,
  sort_order integer not null default 1,
  is_demo boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.drawing_revisions (
  id uuid primary key default gen_random_uuid(),
  part_id uuid not null references public.parts(id) on delete cascade,
  revision text not null,
  file_name text not null,
  storage_path text not null default '',
  file_size bigint not null default 0,
  mime_type text not null default '',
  sha256 text not null default '',
  uploaded_by uuid references public.profiles(id),
  sign_off_note text not null,
  signed_at timestamptz not null default now(),
  is_demo boolean not null default false,
  created_at timestamptz not null default now(),
  unique(part_id, revision)
);

create table if not exists public.suppliers (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  tax_number text not null default '',
  country text not null default '中国',
  province text not null default '',
  city text not null default '',
  address text not null default '',
  contact_name text not null default '',
  contact_email text not null default '',
  contact_phone text not null default '',
  internal_owner_id uuid references public.profiles(id),
  status text not null default '潜在' check (status in ('潜在', '合格', '冻结', '退出')),
  currency text not null default 'CNY',
  capabilities text[] not null default '{}',
  monthly_capacity numeric,
  capacity_unit text not null default '件/月',
  quality_score numeric not null default 0 check (quality_score >= 0 and quality_score <= 100),
  delivery_score numeric not null default 0 check (delivery_score >= 0 and delivery_score <= 100),
  technical_score numeric not null default 0 check (technical_score >= 0 and technical_score <= 100),
  certifications text not null default '',
  notes text not null default '',
  is_demo boolean not null default false,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.supplier_quotes (
  id uuid primary key default gen_random_uuid(),
  supplier_id uuid not null references public.suppliers(id),
  part_id uuid not null references public.parts(id) on delete cascade,
  cost_model_id uuid references public.cost_models(id),
  quote_date date not null default current_date,
  quoted_price_tax_included numeric not null check (quoted_price_tax_included >= 0),
  currency text not null default 'CNY',
  tax_rate numeric not null default 0.13,
  moq numeric not null default 1,
  lead_time_days integer not null default 0,
  valid_until date,
  status text not null default '有效' check (status in ('有效', '已过期', '已拒绝', '已定点')),
  notes text not null default '',
  is_demo boolean not null default false,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.purchase_orders (
  id uuid primary key default gen_random_uuid(),
  po_number text not null unique,
  supplier_id uuid not null references public.suppliers(id),
  part_id uuid references public.parts(id),
  order_date date not null,
  quantity numeric not null default 0,
  unit_price_tax_included numeric not null default 0,
  currency text not null default 'CNY',
  tax_rate numeric not null default 0.13,
  sap_reference text not null default '',
  status text not null default '已导入',
  is_demo boolean not null default false,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.savings_projects (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  title text not null,
  part_id uuid references public.parts(id),
  supplier_id uuid references public.suppliers(id),
  owner_id uuid references public.profiles(id),
  stage text not null default '机会识别' check (stage in ('机会识别', '数据核查', '供应商谈判', '验证切换', '已实现', '已关闭')),
  baseline_price numeric not null default 0,
  target_price numeric not null default 0,
  annual_volume numeric not null default 0,
  identified_savings numeric not null default 0,
  realized_savings numeric not null default 0,
  start_date date,
  due_date date,
  next_action text not null default '',
  is_demo boolean not null default false,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.import_batches (
  id uuid primary key default gen_random_uuid(),
  file_name text not null,
  target_module text not null default '多工作表',
  import_mode text not null default 'update',
  record_count integer not null default 0,
  error_count integer not null default 0,
  skipped_count integer not null default 0,
  status text not null default '待确认',
  error_details jsonb not null default '[]'::jsonb,
  imported_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);

create table if not exists public.audit_logs (
  id bigint generated always as identity primary key,
  table_name text not null,
  row_id text,
  action text not null,
  old_data jsonb,
  new_data jsonb,
  actor_id uuid references public.profiles(id),
  created_at timestamptz not null default now()
);

create index if not exists idx_parts_material on public.parts(material_id);
create index if not exists idx_parts_owner on public.parts(owner_id);
create index if not exists idx_part_processes_part on public.part_processes(part_id);
create index if not exists idx_cost_models_part on public.cost_models(part_id);
create index if not exists idx_cost_lines_model on public.cost_lines(model_id);
create index if not exists idx_drawings_part on public.drawing_revisions(part_id);
create index if not exists idx_quotes_part_date on public.supplier_quotes(part_id, quote_date desc);
create index if not exists idx_quotes_supplier on public.supplier_quotes(supplier_id);
create index if not exists idx_orders_supplier_date on public.purchase_orders(supplier_id, order_date desc);
create index if not exists idx_projects_owner on public.savings_projects(owner_id);
create index if not exists idx_audit_created on public.audit_logs(created_at desc);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.profiles (id, email, display_name, role, is_active)
  values (
    new.id,
    new.email,
    coalesce(nullif(new.raw_user_meta_data ->> 'display_name', ''), split_part(coalesce(new.email, '新用户'), '@', 1)),
    'viewer',
    false
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

-- 如果账号先于本脚本创建，也为已有 Auth 用户补齐资料，默认仍是未激活的只读角色。
insert into public.profiles (id, email, display_name, role, is_active)
select id, email, coalesce(nullif(raw_user_meta_data ->> 'display_name', ''), split_part(coalesce(email, '新用户'), '@', 1)), 'viewer', false
from auth.users
on conflict (id) do nothing;

create or replace function public.is_active_member()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
set row_security = off
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and is_active = true
  );
$$;

create or replace function public.can_edit()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
set row_security = off
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and is_active = true and role in ('admin', 'buyer')
  );
$$;

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
set row_security = off
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and is_active = true and role = 'admin'
  );
$$;

grant execute on function public.is_active_member() to authenticated;
grant execute on function public.can_edit() to authenticated;
grant execute on function public.is_admin() to authenticated;

create or replace function public.record_audit()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  old_row jsonb;
  new_row jsonb;
begin
  old_row := case when tg_op in ('UPDATE', 'DELETE') then to_jsonb(old) else null end;
  new_row := case when tg_op in ('INSERT', 'UPDATE') then to_jsonb(new) else null end;
  insert into public.audit_logs(table_name, row_id, action, old_data, new_data, actor_id)
  values(tg_table_name, coalesce(new_row ->> 'id', old_row ->> 'id'), tg_op, old_row, new_row, auth.uid());
  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

alter table public.profiles enable row level security;
drop policy if exists profiles_select on public.profiles;
create policy profiles_select on public.profiles for select to authenticated
using (id = auth.uid() or (public.is_active_member() and is_active = true) or public.is_admin());
drop policy if exists profiles_admin_update on public.profiles;
create policy profiles_admin_update on public.profiles for update to authenticated
using (public.is_admin()) with check (public.is_admin());

alter table public.audit_logs enable row level security;
drop policy if exists audit_admin_select on public.audit_logs;
create policy audit_admin_select on public.audit_logs for select to authenticated
using (public.is_admin());

do $$
declare
  t text;
  tables text[] := array[
    'materials', 'processes', 'parts', 'part_processes', 'cost_models',
    'cost_lines', 'drawing_revisions', 'suppliers', 'supplier_quotes',
    'purchase_orders', 'savings_projects', 'import_batches'
  ];
begin
  foreach t in array tables loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists member_read on public.%I', t);
    execute format('create policy member_read on public.%I for select to authenticated using (public.is_active_member())', t);
    execute format('drop policy if exists editor_insert on public.%I', t);
    execute format('create policy editor_insert on public.%I for insert to authenticated with check (public.can_edit())', t);
    execute format('drop policy if exists editor_update on public.%I', t);
    execute format('create policy editor_update on public.%I for update to authenticated using (public.can_edit()) with check (public.can_edit())', t);
    execute format('drop policy if exists editor_delete on public.%I', t);
    execute format('create policy editor_delete on public.%I for delete to authenticated using (public.can_edit())', t);
  end loop;
end;
$$;

do $$
declare
  t text;
  tables text[] := array[
    'profiles', 'materials', 'processes', 'parts', 'part_processes',
    'cost_models', 'suppliers', 'supplier_quotes', 'purchase_orders', 'savings_projects'
  ];
begin
  foreach t in array tables loop
    execute format('drop trigger if exists set_updated_at on public.%I', t);
    execute format('create trigger set_updated_at before update on public.%I for each row execute function public.set_updated_at()', t);
  end loop;
end;
$$;

do $$
declare
  t text;
  tables text[] := array[
    'materials', 'processes', 'parts', 'part_processes', 'cost_models',
    'drawing_revisions', 'suppliers', 'supplier_quotes', 'purchase_orders', 'savings_projects'
  ];
begin
  foreach t in array tables loop
    execute format('drop trigger if exists record_audit on public.%I', t);
    execute format('create trigger record_audit after insert or update or delete on public.%I for each row execute function public.record_audit()', t);
  end loop;
end;
$$;

insert into storage.buckets (id, name, public, file_size_limit)
values ('part-drawings', 'part-drawings', false, 26214400)
on conflict (id) do update set public = false, file_size_limit = 26214400;

drop policy if exists drawings_member_read on storage.objects;
create policy drawings_member_read on storage.objects for select to authenticated
using (bucket_id = 'part-drawings' and public.is_active_member());

drop policy if exists drawings_editor_insert on storage.objects;
create policy drawings_editor_insert on storage.objects for insert to authenticated
with check (
  bucket_id = 'part-drawings'
  and public.can_edit()
  and (storage.foldername(name))[1] = 'drawings'
);

drop policy if exists drawings_editor_update on storage.objects;
create policy drawings_editor_update on storage.objects for update to authenticated
using (bucket_id = 'part-drawings' and public.can_edit())
with check (bucket_id = 'part-drawings' and public.can_edit());

drop policy if exists drawings_editor_delete on storage.objects;
create policy drawings_editor_delete on storage.objects for delete to authenticated
using (bucket_id = 'part-drawings' and public.can_edit());

-- 首次设置管理员：
-- 1. 先在 Authentication > Users 点击 Add user，创建你自己的邮箱和密码。
-- 2. 将下面语句中的邮箱替换为该账号邮箱，取消注释并执行。
-- update public.profiles set role = 'admin', is_active = true where email = 'YOUR_EMAIL@example.com';

-- 后续用户同样先由管理员在 Authentication > Users 创建，
-- 再由管理员把角色改为 buyer 或 viewer，并将 is_active 改为 true。
-- 不要在网页、GitHub 或前端配置中填写 service_role、secret key 或数据库密码。
