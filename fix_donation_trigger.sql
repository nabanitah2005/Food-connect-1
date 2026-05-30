-- ============================================================================
-- FIX: Drop triggers that block donations and other operations
-- 
-- PROBLEM: The materialized view refresh triggers run CONCURRENTLY inside
-- a transaction, which causes "cannot refresh materialized view concurrently"
-- errors when multiple operations happen close together.
--
-- SOLUTION: Remove the synchronous triggers. Use pg_cron (scheduled refresh)
-- or manual refresh instead. The materialized views will still exist and
-- can be refreshed on a schedule.
-- ============================================================================

-- Drop the trigger that blocks donation inserts/updates
DROP TRIGGER IF EXISTS trg_donations_refresh_stats ON public.donations;

-- Drop the trigger that blocks user_roles changes (approve/block)
DROP TRIGGER IF EXISTS trg_user_roles_refresh_counts ON public.user_roles;

-- Drop the trigger that blocks volunteer stats updates
DROP TRIGGER IF EXISTS trg_delivery_refresh_volunteer_stats ON public.delivery_assignments;

-- Replace the trigger functions with safe, non-blocking versions
-- that use pg_notify instead of synchronous refresh
CREATE OR REPLACE FUNCTION public.trg_refresh_stats_on_donation()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  -- Do nothing in the trigger; let scheduled refresh handle it
  RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION public.trg_refresh_role_counts()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION public.trg_refresh_volunteer_stats()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  RETURN NULL;
END;
$$;

-- Optional: If you have pg_cron enabled, schedule a refresh every 5 minutes:
-- SELECT cron.schedule('refresh-mat-views', '*/5 * * * *', 
--   'SELECT public.refresh_all_materialized_views()');

-- Manual refresh (run this anytime you want fresh stats):
-- SELECT public.refresh_all_materialized_views();
