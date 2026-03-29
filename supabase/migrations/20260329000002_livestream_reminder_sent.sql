alter table livestream_events
  add column if not exists reminder_sent boolean not null default false;
