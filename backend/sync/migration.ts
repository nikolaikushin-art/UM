/**
 * The sync schema, as code. Idempotent: safe to run on every cold start and
 * from `npm run migrate`. Kept in step with migrations/001_sync.sql.
 */
export const MIGRATION_SQL = `
create sequence if not exists sync_rev_seq;

create table if not exists sync_records (
  studio      text        not null,
  collection  text        not null,
  id          text        not null,
  data        jsonb,
  deleted     boolean     not null default false,
  client_ts   bigint      not null default 0,
  device      text        not null default '',
  updated_at  timestamptz not null default now(),
  rev         bigint      not null default nextval('sync_rev_seq'),
  primary key (studio, collection, id)
);

create index if not exists sync_records_studio_rev on sync_records (studio, rev);

create or replace function sync_records_stamp() returns trigger
language plpgsql as $$
begin
  if tg_op = 'UPDATE' and new.client_ts < old.client_ts then
    old.rev := nextval('sync_rev_seq');
    return old;
  end if;
  new.rev := nextval('sync_rev_seq');
  new.updated_at := now();
  if new.deleted then new.data := null; end if;
  return new;
end
$$;

create or replace trigger sync_records_stamp
  before insert or update on sync_records
  for each row execute function sync_records_stamp();
`;
