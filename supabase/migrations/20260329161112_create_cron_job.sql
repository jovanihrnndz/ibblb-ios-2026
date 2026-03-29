select cron.schedule(
  'check-livestream-reminders',
  '*/5 * * * *',
  $$
  select net.http_post(
    url := 'https://kxqxnqbgebhqbvfbmgzv.supabase.co/functions/v1/check-livestream-reminders',
    headers := '{"Content-Type": "application/json", "Authorization": "Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imt4cXhucWJnZWJocWJ2ZmJtZ3p2Iiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTc2MzQ4NDM4MiwiZXhwIjoyMDc5MDYwMzgyfQ.rJStlfEqlbBlfCTO4xzse3kPiUOy9u7iSQ7gRorFfNY"}'::jsonb,
    body := '{}'::jsonb
  );
  $$
);