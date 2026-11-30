-- Studio H — Digital invitations
-- Isolated migration: does not modify the existing CRM / UGC tables.

create table if not exists public.invitation_events (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  slug text not null unique,
  event_type text not null check (event_type in ('wedding', 'birthday', 'baptism', 'engagement', 'corporate', 'other')),
  title text not null,
  hosts text,
  event_date timestamptz,
  venue_name text,
  venue_address text,
  maps_url text,
  cover_image_url text,
  gallery jsonb not null default '[]'::jsonb,
  schedule jsonb not null default '[]'::jsonb,
  design jsonb not null default '{}'::jsonb,
  settings jsonb not null default '{}'::jsonb,
  status text not null default 'draft' check (status in ('draft', 'published', 'archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint invitation_events_slug_format check (slug ~ '^[a-z0-9]+([ -][a-z0-9]+)*$')
);

create index if not exists invitation_events_owner_id_idx
  on public.invitation_events(owner_id);
create index if not exists invitation_events_status_idx
  on public.invitation_events(status);

create table if not exists public.invitation_guests (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.invitation_events(id) on delete cascade,
  full_name text not null,
  email text,
  phone text,
  attendance text not null check (attendance in ('yes', 'no', 'maybe')),
  party_size integer not null default 1 check (party_size between 1 and 20),
  message text,
  created_at timestamptz not null default now()
);

create index if not exists invitation_guests_event_id_idx
  on public.invitation_guests(event_id);
create index if not exists invitation_guests_created_at_idx
  on public.invitation_guests(created_at desc);

alter table public.invitation_events enable row level security;
alter table public.invitation_guests enable row level security;

-- Published invitations are readable publicly; owners can also read drafts.
drop policy if exists "Published invitations are public" on public.invitation_events;
create policy "Published invitations are public"
  on public.invitation_events for select
  to anon, authenticated
  using (status = 'published');

drop policy if exists "Owners can manage their invitations" on public.invitation_events;
create policy "Owners can manage their invitations"
  on public.invitation_events for all
  to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

-- Guests can submit an RSVP only for an existing published invitation.
-- Guest records are never publicly readable.
drop policy if exists "Public can submit RSVP to published invitations" on public.invitation_guests;
create policy "Public can submit RSVP to published invitations"
  on public.invitation_guests for insert
  to anon, authenticated
  with check (
    exists (
      select 1
      from public.invitation_events e
      where e.id = event_id
        and e.status = 'published'
    )
  );

-- Only the invitation owner can view and manage the guest list.
drop policy if exists "Owners can view guests for their invitations" on public.invitation_guests;
create policy "Owners can view guests for their invitations"
  on public.invitation_guests for select
  to authenticated
  using (
    exists (
      select 1
      from public.invitation_events e
      where e.id = event_id
        and e.owner_id = (select auth.uid())
    )
  );

drop policy if exists "Owners can manage guests for their invitations" on public.invitation_guests;
create policy "Owners can manage guests for their invitations"
  on public.invitation_guests for all
  to authenticated
  using (
    exists (
      select 1
      from public.invitation_events e
      where e.id = event_id
        and e.owner_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1
      from public.invitation_events e
      where e.id = event_id
        and e.owner_id = (select auth.uid())
    )
  );

grant select on public.invitation_events to anon, authenticated;
grant insert, update, delete on public.invitation_events to authenticated;
grant insert on public.invitation_guests to anon, authenticated;
grant select, update, delete on public.invitation_guests to authenticated;
