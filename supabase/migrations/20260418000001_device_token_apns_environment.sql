alter table device_tokens
  add column if not exists apns_environment text
    not null
    default 'production'
    check (apns_environment in ('production', 'development'));

create index if not exists idx_device_tokens_apns_environment
  on device_tokens (apns_environment);
