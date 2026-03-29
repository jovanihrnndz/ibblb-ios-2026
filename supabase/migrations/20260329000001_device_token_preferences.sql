alter table device_tokens
  add column if not exists sermons_enabled    boolean not null default true,
  add column if not exists events_enabled     boolean not null default true,
  add column if not exists livestream_enabled boolean not null default true;
