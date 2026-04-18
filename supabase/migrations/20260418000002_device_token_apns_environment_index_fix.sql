drop index if exists idx_device_tokens_apns_environment;

create index if not exists idx_device_tokens_platform_env
  on device_tokens (platform, apns_environment);
