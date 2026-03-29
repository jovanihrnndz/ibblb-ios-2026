-- Remove the cron job created with unconfigured app settings.
-- The check-livestream-reminders cron is configured via Supabase Dashboard:
-- Database > Cron Jobs > New cron job
--   Name: check-livestream-reminders
--   Schedule: */5 * * * *
--   Function: check-livestream-reminders
select cron.unschedule('check-livestream-reminders');
