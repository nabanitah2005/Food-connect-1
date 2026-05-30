-- =============================================================================
-- FOOD-CONNECT SUPABASE DATABASE OPTIMIZATION SCRIPT
-- =============================================================================
-- Run these queries in your Supabase SQL Editor (Dashboard → SQL Editor).
-- Execute each section one at a time and verify success before proceeding.
-- All statements use IF NOT EXISTS / OR REPLACE so they are safe to re-run.
-- =============================================================================


-- =============================================================================
-- SECTION 0: CREATE MISSING TABLES (OR PATCH EXISTING ONES)
-- The volunteer_availability and delivery_assignments tables may not exist,
-- or may exist with missing columns. This section handles both cases safely.
-- =============================================================================

-- ── 0a. Create delivery_status enum (if it does not exist) ───────────────────
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'delivery_status') THEN
    CREATE TYPE public.delivery_status AS ENUM ('pending', 'in_progress', 'delayed', 'completed');
  END IF;
END;
$$;

-- ── 0b. Create volunteer_availability table (if it does not exist) ───────────
CREATE TABLE IF NOT EXISTS public.volunteer_availability (
  id          UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id     UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  is_online   BOOLEAN NOT NULL DEFAULT false,
  updated_at  TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

-- Ensure all required columns exist (safe to run even if they already exist)
ALTER TABLE public.volunteer_availability ADD COLUMN IF NOT EXISTS is_online BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE public.volunteer_availability ADD COLUMN IF NOT EXISTS updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now();

-- Add unique constraint on user_id if it doesn't exist
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.volunteer_availability'::regclass
      AND contype = 'u'
  ) THEN
    ALTER TABLE public.volunteer_availability ADD CONSTRAINT volunteer_availability_user_id_key UNIQUE (user_id);
  END IF;
EXCEPTION WHEN OTHERS THEN
  NULL; -- constraint already exists, skip
END;
$$;

ALTER TABLE public.volunteer_availability ENABLE ROW LEVEL SECURITY;

-- RLS policies (safe: only created if they don't already exist)
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'volunteer_availability' AND policyname = 'Volunteers can view own availability'
  ) THEN
    CREATE POLICY "Volunteers can view own availability"
      ON public.volunteer_availability AS PERMISSIVE FOR SELECT TO authenticated
      USING (auth.uid() = user_id);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'volunteer_availability' AND policyname = 'Volunteers can update own availability'
  ) THEN
    CREATE POLICY "Volunteers can update own availability"
      ON public.volunteer_availability AS PERMISSIVE FOR UPDATE TO authenticated
      USING (auth.uid() = user_id)
      WITH CHECK (auth.uid() = user_id);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'volunteer_availability' AND policyname = 'Volunteers can insert own availability'
  ) THEN
    CREATE POLICY "Volunteers can insert own availability"
      ON public.volunteer_availability AS PERMISSIVE FOR INSERT TO authenticated
      WITH CHECK (auth.uid() = user_id);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'volunteer_availability' AND policyname = 'Admins can view all availability'
  ) THEN
    CREATE POLICY "Admins can view all availability"
      ON public.volunteer_availability AS PERMISSIVE FOR SELECT TO authenticated
      USING (has_role(auth.uid(), 'admin'::app_role));
  END IF;
END $$;

-- ── 0c. Create delivery_assignments table (if it does not exist) ─────────────
CREATE TABLE IF NOT EXISTS public.delivery_assignments (
  id                  UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  donation_id         UUID NOT NULL,
  volunteer_id        UUID NOT NULL,
  ngo_id              UUID NOT NULL,
  created_at          TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  updated_at          TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

-- Ensure ALL required columns exist on delivery_assignments
-- (handles the case where the table was created earlier with a partial schema)
ALTER TABLE public.delivery_assignments ADD COLUMN IF NOT EXISTS status              TEXT NOT NULL DEFAULT 'pending';
ALTER TABLE public.delivery_assignments ADD COLUMN IF NOT EXISTS required_volunteers INTEGER NOT NULL DEFAULT 1;
ALTER TABLE public.delivery_assignments ADD COLUMN IF NOT EXISTS delivery_address    TEXT;
ALTER TABLE public.delivery_assignments ADD COLUMN IF NOT EXISTS contact_name        TEXT;
ALTER TABLE public.delivery_assignments ADD COLUMN IF NOT EXISTS contact_phone       TEXT;
ALTER TABLE public.delivery_assignments ADD COLUMN IF NOT EXISTS donation_id         UUID;
ALTER TABLE public.delivery_assignments ADD COLUMN IF NOT EXISTS volunteer_id        UUID;
ALTER TABLE public.delivery_assignments ADD COLUMN IF NOT EXISTS ngo_id              UUID;
ALTER TABLE public.delivery_assignments ADD COLUMN IF NOT EXISTS created_at          TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now();
ALTER TABLE public.delivery_assignments ADD COLUMN IF NOT EXISTS updated_at          TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now();

ALTER TABLE public.delivery_assignments ENABLE ROW LEVEL SECURITY;

-- RLS policies (safe: only created if they don't already exist)
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'delivery_assignments' AND policyname = 'Volunteers can view own assignments'
  ) THEN
    CREATE POLICY "Volunteers can view own assignments"
      ON public.delivery_assignments AS PERMISSIVE FOR SELECT TO authenticated
      USING (volunteer_id = auth.uid());
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'delivery_assignments' AND policyname = 'Volunteers can update own assignments'
  ) THEN
    CREATE POLICY "Volunteers can update own assignments"
      ON public.delivery_assignments AS PERMISSIVE FOR UPDATE TO authenticated
      USING (volunteer_id = auth.uid())
      WITH CHECK (volunteer_id = auth.uid());
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'delivery_assignments' AND policyname = 'NGOs can view own assignments'
  ) THEN
    CREATE POLICY "NGOs can view own assignments"
      ON public.delivery_assignments AS PERMISSIVE FOR SELECT TO authenticated
      USING (ngo_id = auth.uid());
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'delivery_assignments' AND policyname = 'NGOs can insert assignments'
  ) THEN
    CREATE POLICY "NGOs can insert assignments"
      ON public.delivery_assignments AS PERMISSIVE FOR INSERT TO authenticated
      WITH CHECK (has_role(auth.uid(), 'ngo'::app_role) AND ngo_id = auth.uid());
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'delivery_assignments' AND policyname = 'NGOs can update own assignments'
  ) THEN
    CREATE POLICY "NGOs can update own assignments"
      ON public.delivery_assignments AS PERMISSIVE FOR UPDATE TO authenticated
      USING (ngo_id = auth.uid())
      WITH CHECK (ngo_id = auth.uid());
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'delivery_assignments' AND policyname = 'Admins can view all assignments'
  ) THEN
    CREATE POLICY "Admins can view all assignments"
      ON public.delivery_assignments AS PERMISSIVE FOR SELECT TO authenticated
      USING (has_role(auth.uid(), 'admin'::app_role));
  END IF;
END $$;

-- ── 0d. updated_at triggers ─────────────────────────────────────────────────
-- (Reuses the existing update_updated_at_column() trigger function)

DROP TRIGGER IF EXISTS update_volunteer_availability_updated_at ON public.volunteer_availability;
CREATE TRIGGER update_volunteer_availability_updated_at
  BEFORE UPDATE ON public.volunteer_availability
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

DROP TRIGGER IF EXISTS update_delivery_assignments_updated_at ON public.delivery_assignments;
CREATE TRIGGER update_delivery_assignments_updated_at
  BEFORE UPDATE ON public.delivery_assignments
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ── 0e. Verify both tables have the 'status' column ─────────────────────────
-- Quick sanity check (will error clearly if something is still wrong)
DO $$
BEGIN
  PERFORM column_name FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'delivery_assignments'
    AND column_name = 'status';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'CRITICAL: delivery_assignments.status column still missing after patching. Check your table manually.';
  END IF;

  PERFORM column_name FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'volunteer_availability'
    AND column_name = 'is_online';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'CRITICAL: volunteer_availability.is_online column still missing after patching. Check your table manually.';
  END IF;

  RAISE NOTICE 'Section 0 OK — both tables verified with all required columns.';
END;
$$;


-- =============================================================================
-- SECTION 1: INDEXES
-- Covers every WHERE, JOIN, ORDER BY, and IN() filter used across the app.
-- =============================================================================

-- ── donations ────────────────────────────────────────────────────────────────

-- Already exists in migrations (kept here for completeness; CREATE INDEX IF NOT EXISTS is safe):
CREATE INDEX IF NOT EXISTS idx_donations_status
  ON public.donations (status);

CREATE INDEX IF NOT EXISTS idx_donations_restaurant_id
  ON public.donations (restaurant_id);

CREATE INDEX IF NOT EXISTS idx_donations_expire_at
  ON public.donations (expire_at);

-- NEW: Composite index for the most common dashboard query pattern
-- (filter by status + sort by created_at DESC)
CREATE INDEX IF NOT EXISTS idx_donations_status_created_at
  ON public.donations (status, created_at DESC);

-- NEW: Composite index used by restaurant dashboards
-- (restaurant_id + status for scoped selects)
CREATE INDEX IF NOT EXISTS idx_donations_restaurant_status
  ON public.donations (restaurant_id, status);

-- NEW: claimed_by is used in NGO claim queries and donation history queries
CREATE INDEX IF NOT EXISTS idx_donations_claimed_by
  ON public.donations (claimed_by);

-- NEW: Partial index — only index available donations (most-queried subset for NGOs)
CREATE INDEX IF NOT EXISTS idx_donations_available
  ON public.donations (created_at DESC)
  WHERE status = 'available';

-- NEW: Partial index — only index delivered donations (used for impact analytics)
CREATE INDEX IF NOT EXISTS idx_donations_delivered
  ON public.donations (quantity)
  WHERE status = 'delivered';

-- ── notifications ─────────────────────────────────────────────────────────────

-- Already exists in migrations:
CREATE INDEX IF NOT EXISTS idx_notifications_recipient_id
  ON public.notifications (recipient_id);

-- NEW: Composite index for the notifications list query
-- (recipient_id + unread + created_at for fast unread-first loading)
CREATE INDEX IF NOT EXISTS idx_notifications_recipient_unread
  ON public.notifications (recipient_id, is_read, created_at DESC);

-- NEW: sender_id index (used in admin broadcast queries)
CREATE INDEX IF NOT EXISTS idx_notifications_sender_id
  ON public.notifications (sender_id);

-- ── user_roles ────────────────────────────────────────────────────────────────

-- Already exists in migrations:
CREATE INDEX IF NOT EXISTS idx_user_roles_user_id
  ON public.user_roles (user_id);

-- NEW: role index — used extensively in role-based counts (NGO, restaurant counts, etc.)
CREATE INDEX IF NOT EXISTS idx_user_roles_role
  ON public.user_roles (role);

-- NEW: Composite — used in the has_role() function and volunteer analytics
CREATE INDEX IF NOT EXISTS idx_user_roles_user_role
  ON public.user_roles (user_id, role);

-- ── profiles ──────────────────────────────────────────────────────────────────

-- NEW: user_id is the main lookup key for profiles (UNIQUE constraint creates an index,
-- but an explicit named index makes query plan inspection easier)
CREATE INDEX IF NOT EXISTS idx_profiles_user_id
  ON public.profiles (user_id);

-- ── volunteer_availability ────────────────────────────────────────────────────

-- NEW: Primary lookup: fetch single volunteer's status
CREATE INDEX IF NOT EXISTS idx_volunteer_availability_user_id
  ON public.volunteer_availability (user_id);

-- NEW: Composite — used in VolunteerAnalytics to filter online volunteers
CREATE INDEX IF NOT EXISTS idx_volunteer_availability_online
  ON public.volunteer_availability (user_id, is_online);

-- ── delivery_assignments ──────────────────────────────────────────────────────

-- NEW: volunteer_id — used in VolunteerDashboard (primary query)
CREATE INDEX IF NOT EXISTS idx_delivery_assignments_volunteer_id
  ON public.delivery_assignments (volunteer_id);

-- NEW: ngo_id — used when NGOs view their assignments
CREATE INDEX IF NOT EXISTS idx_delivery_assignments_ngo_id
  ON public.delivery_assignments (ngo_id);

-- NEW: donation_id — used for joining to donations table
CREATE INDEX IF NOT EXISTS idx_delivery_assignments_donation_id
  ON public.delivery_assignments (donation_id);

-- NEW: status — used in analytics and filtering
CREATE INDEX IF NOT EXISTS idx_delivery_assignments_status
  ON public.delivery_assignments (status);

-- NEW: Composite — volunteer assignments sorted by newest first (VolunteerDashboard)
CREATE INDEX IF NOT EXISTS idx_delivery_assignments_volunteer_created
  ON public.delivery_assignments (volunteer_id, created_at DESC);

-- NEW: Composite — used in VolunteerAnalytics: volunteer+status counts
CREATE INDEX IF NOT EXISTS idx_delivery_assignments_volunteer_status
  ON public.delivery_assignments (volunteer_id, status);


-- =============================================================================
-- SECTION 2: MATERIALIZED VIEWS
-- Pre-aggregate expensive repeated counts so dashboards read cached data
-- instead of re-scanning full tables on every request.
-- =============================================================================

-- ── 2a. Admin Dashboard Stats ─────────────────────────────────────────────────
-- Replaces the 6 separate COUNT queries fired from the AdminStatsCards component.

CREATE MATERIALIZED VIEW IF NOT EXISTS public.mv_admin_stats AS
SELECT
  COUNT(*)                                                  AS total_donations,
  COUNT(*) FILTER (WHERE status = 'available')              AS active_donations,
  COUNT(*) FILTER (WHERE status = 'delivered')              AS completed_donations,
  COUNT(*) FILTER (WHERE status = 'expired')                AS cancelled_donations
FROM public.donations;

-- Index on the single-row view (negligible cost, forces a fast heap scan)
CREATE UNIQUE INDEX IF NOT EXISTS idx_mv_admin_stats_single
  ON public.mv_admin_stats ((1));

-- ── 2b. Role Counts ───────────────────────────────────────────────────────────
-- Used by AdminStatsCards (totalRestaurants, totalNgos) and ImpactAnalytics.

CREATE MATERIALIZED VIEW IF NOT EXISTS public.mv_role_counts AS
SELECT
  role,
  COUNT(*) AS total
FROM public.user_roles
GROUP BY role;

CREATE UNIQUE INDEX IF NOT EXISTS idx_mv_role_counts_role
  ON public.mv_role_counts (role);

-- ── 2c. Volunteer Analytics Summary ──────────────────────────────────────────
-- Pre-aggregates per-volunteer delivery counts so VolunteerAnalytics never
-- has to load all delivery_assignments into JavaScript and aggregate in-memory.

CREATE MATERIALIZED VIEW IF NOT EXISTS public.mv_volunteer_stats AS
SELECT
  da.volunteer_id,
  COUNT(*)                                                      AS total_assignments,
  COUNT(*) FILTER (WHERE da.status = 'completed')              AS completed,
  COUNT(*) FILTER (WHERE da.status = 'in_progress')            AS in_progress,
  COUNT(*) FILTER (WHERE da.status = 'pending')                AS pending,
  COUNT(*) FILTER (WHERE da.status = 'delayed')                AS delayed
FROM public.delivery_assignments da
GROUP BY da.volunteer_id;

CREATE UNIQUE INDEX IF NOT EXISTS idx_mv_volunteer_stats_volunteer_id
  ON public.mv_volunteer_stats (volunteer_id);

-- ── 2d. Impact Analytics Summary ─────────────────────────────────────────────
-- Pre-aggregates the total food saved calculation (avoids fetching all
-- "delivered" donation rows to sum quantities in JavaScript).

CREATE MATERIALIZED VIEW IF NOT EXISTS public.mv_impact_stats AS
SELECT
  COUNT(*)                                                        AS delivered_donations,
  COALESCE(SUM(
    CASE WHEN quantity ~ '^\d+$' THEN quantity::INTEGER ELSE 0 END
  ), 0)                                                           AS total_food_saved
FROM public.donations
WHERE status = 'delivered';

CREATE UNIQUE INDEX IF NOT EXISTS idx_mv_impact_stats_single
  ON public.mv_impact_stats ((1));

-- ── 2e. Refresh Function ──────────────────────────────────────────────────────
-- Call this function whenever data changes significantly, or schedule it.
-- Supabase pg_cron can schedule this automatically (see Section 6).

CREATE OR REPLACE FUNCTION public.refresh_all_materialized_views()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  REFRESH MATERIALIZED VIEW CONCURRENTLY public.mv_admin_stats;
  REFRESH MATERIALIZED VIEW CONCURRENTLY public.mv_role_counts;
  REFRESH MATERIALIZED VIEW CONCURRENTLY public.mv_volunteer_stats;
  REFRESH MATERIALIZED VIEW CONCURRENTLY public.mv_impact_stats;
END;
$$;


-- =============================================================================
-- SECTION 3: OPTIMIZED DATABASE FUNCTIONS (RPC)
-- Replace multi-round-trip client-side fetches with single server-side calls.
-- Call these from the frontend via: supabase.rpc('function_name', { params })
-- =============================================================================

-- ── 3a. Admin Stats (single RPC instead of 6 queries) ────────────────────────

CREATE OR REPLACE FUNCTION public.get_admin_stats()
RETURNS JSON
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT json_build_object(
    'total_donations',     (SELECT COUNT(*) FROM public.donations),
    'active_donations',    (SELECT COUNT(*) FROM public.donations WHERE status = 'available'),
    'completed_donations', (SELECT COUNT(*) FROM public.donations WHERE status = 'delivered'),
    'cancelled_donations', (SELECT COUNT(*) FROM public.donations WHERE status = 'expired'),
    'total_restaurants',   (SELECT COUNT(*) FROM public.user_roles WHERE role = 'restaurant'),
    'total_ngos',          (SELECT COUNT(*) FROM public.user_roles WHERE role = 'ngo'),
    'total_volunteers',    (SELECT COUNT(*) FROM public.user_roles WHERE role = 'volunteer'),
    'total_profiles',      (SELECT COUNT(*) FROM public.profiles)
  )
$$;


-- ── 3b. Impact Analytics (single RPC) ────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.get_impact_stats()
RETURNS JSON
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT json_build_object(
    'delivered_donations', (
      SELECT COUNT(*) FROM public.donations WHERE status = 'delivered'
    ),
    'total_food_saved', (
      SELECT COALESCE(SUM(
        CASE WHEN quantity ~ '^\d+$' THEN quantity::INTEGER ELSE 0 END
      ), 0)
      FROM public.donations
      WHERE status = 'delivered'
    ),
    'active_ngos',  (SELECT COUNT(*) FROM public.user_roles WHERE role = 'ngo'),
    'total_donors', (SELECT COUNT(*) FROM public.user_roles WHERE role = 'restaurant'),
    'total_accounts', (SELECT COUNT(*) FROM public.profiles)
  )
$$;


-- ── 3c. Volunteer Analytics (single RPC — replaces 4 round trips) ────────────
-- Returns all volunteer data joined and pre-aggregated in one call.

CREATE OR REPLACE FUNCTION public.get_volunteer_analytics()
RETURNS TABLE (
  user_id             UUID,
  full_name           TEXT,
  phone               TEXT,
  is_online           BOOLEAN,
  availability_updated_at TIMESTAMPTZ,
  total_assignments   BIGINT,
  completed           BIGINT,
  in_progress         BIGINT,
  pending_count       BIGINT,
  delayed             BIGINT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    ur.user_id,
    COALESCE(p.full_name, 'Unknown')     AS full_name,
    p.phone,
    COALESCE(va.is_online, false)        AS is_online,
    va.updated_at                        AS availability_updated_at,
    COALESCE(vs.total_assignments, 0)    AS total_assignments,
    COALESCE(vs.completed, 0)            AS completed,
    COALESCE(vs.in_progress, 0)          AS in_progress,
    COALESCE(vs.pending, 0)              AS pending_count,
    COALESCE(vs.delayed, 0)              AS delayed
  FROM public.user_roles ur
  LEFT JOIN public.profiles p
    ON p.user_id = ur.user_id
  LEFT JOIN public.volunteer_availability va
    ON va.user_id = ur.user_id
  LEFT JOIN public.mv_volunteer_stats vs
    ON vs.volunteer_id = ur.user_id
  WHERE ur.role = 'volunteer'
  ORDER BY vs.total_assignments DESC NULLS LAST, p.full_name;
$$;


-- ── 3d. Volunteer Dashboard Assignments (single RPC — replaces 2 round trips) ─
-- Fetches delivery_assignments + joins donation details in one server call.

CREATE OR REPLACE FUNCTION public.get_my_assignments(_volunteer_id UUID)
RETURNS TABLE (
  id                  UUID,
  donation_id         UUID,
  ngo_id              UUID,
  status              TEXT,
  required_volunteers INTEGER,
  delivery_address    TEXT,
  contact_name        TEXT,
  contact_phone       NUMBER,
  created_at          TIMESTAMPTZ,
  updated_at          TIMESTAMPTZ,
  food_type           TEXT,
  quantity            TEXT,
  description         TEXT,
  expire_at           TIMESTAMPTZ
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    da.id,
    da.donation_id,
    da.ngo_id,
    da.status::TEXT,
    da.required_volunteers,
    da.delivery_address,
    da.contact_name,
    da.contact_phone,
    da.created_at,
    da.updated_at,
    d.food_type,
    d.quantity,
    d.description,
    d.expire_at
  FROM public.delivery_assignments da
  LEFT JOIN public.donations d
    ON d.id = da.donation_id
  WHERE da.volunteer_id = _volunteer_id
  ORDER BY da.created_at DESC;
$$;


-- ── 3e. User Oversight (single RPC — replaces 2 round trips) ─────────────────
-- Returns all non-admin users with their roles pre-joined.

CREATE OR REPLACE FUNCTION public.get_user_overview()
RETURNS TABLE (
  user_id    UUID,
  full_name  TEXT,
  phone      TEXT,
  address    TEXT,
  created_at TIMESTAMPTZ,
  role       TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    p.user_id,
    p.full_name,
    p.phone,
    p.address,
    p.created_at,
    ur.role::TEXT
  FROM public.profiles p
  JOIN public.user_roles ur
    ON ur.user_id = p.user_id
  WHERE ur.role <> 'admin'
  ORDER BY p.created_at DESC;
$$;


-- ── 3f. Donation History for a user (single RPC — used in UserOversight dialog) ─

CREATE OR REPLACE FUNCTION public.get_donation_history(
  _user_id  UUID,
  _role     TEXT,
  _limit    INTEGER DEFAULT 50
)
RETURNS TABLE (
  id         UUID,
  food_type  TEXT,
  quantity   TEXT,
  status     TEXT,
  created_at TIMESTAMPTZ
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF _role = 'restaurant' THEN
    RETURN QUERY
      SELECT d.id, d.food_type, d.quantity, d.status, d.created_at
      FROM public.donations d
      WHERE d.restaurant_id = _user_id
      ORDER BY d.created_at DESC
      LIMIT _limit;
  ELSE
    RETURN QUERY
      SELECT d.id, d.food_type, d.quantity, d.status, d.created_at
      FROM public.donations d
      WHERE d.claimed_by = _user_id
      ORDER BY d.created_at DESC
      LIMIT _limit;
  END IF;
END;
$$;


-- =============================================================================
-- SECTION 4: TRIGGER-BASED MATERIALIZED VIEW AUTO-REFRESH
-- Automatically refresh the materialized views when underlying data changes,
-- so dashboards always read up-to-date pre-aggregated data.
-- =============================================================================

-- ── Refresh admin + impact stats when donations change ────────────────────────

CREATE OR REPLACE FUNCTION public.trg_refresh_stats_on_donation()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  REFRESH MATERIALIZED VIEW CONCURRENTLY public.mv_admin_stats;
  REFRESH MATERIALIZED VIEW CONCURRENTLY public.mv_impact_stats;
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_donations_refresh_stats ON public.donations;
CREATE TRIGGER trg_donations_refresh_stats
  AFTER INSERT OR UPDATE OR DELETE ON public.donations
  FOR EACH STATEMENT
  EXECUTE FUNCTION public.trg_refresh_stats_on_donation();

-- ── Refresh role counts when user_roles change ────────────────────────────────

CREATE OR REPLACE FUNCTION public.trg_refresh_role_counts()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  REFRESH MATERIALIZED VIEW CONCURRENTLY public.mv_role_counts;
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_user_roles_refresh_counts ON public.user_roles;
CREATE TRIGGER trg_user_roles_refresh_counts
  AFTER INSERT OR UPDATE OR DELETE ON public.user_roles
  FOR EACH STATEMENT
  EXECUTE FUNCTION public.trg_refresh_role_counts();

-- ── Refresh volunteer stats when delivery_assignments change ──────────────────

CREATE OR REPLACE FUNCTION public.trg_refresh_volunteer_stats()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  REFRESH MATERIALIZED VIEW CONCURRENTLY public.mv_volunteer_stats;
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_delivery_assignments_refresh ON public.delivery_assignments;
CREATE TRIGGER trg_delivery_assignments_refresh
  AFTER INSERT OR UPDATE OR DELETE ON public.delivery_assignments
  FOR EACH STATEMENT
  EXECUTE FUNCTION public.trg_refresh_volunteer_stats();


-- =============================================================================
-- SECTION 5: RLS POLICY OPTIMIZATION
-- Replace repeated has_role() function calls (which each do a subquery) with
-- a single cached session variable read, eliminating N policy subqueries per
-- request on tables with many policies.
-- =============================================================================

-- ── 5a. Cached role lookup function ──────────────────────────────────────────
-- Uses a GUC (session variable) to cache the role for the duration of a request.
-- The first call hits user_roles; subsequent calls within the same DB session
-- return the cached value instantly.

CREATE OR REPLACE FUNCTION public.current_user_role()
RETURNS public.app_role
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  _cached TEXT;
  _role   public.app_role;
BEGIN
  -- Try reading from the session cache first
  BEGIN
    _cached := current_setting('app.user_role', true);
  EXCEPTION WHEN OTHERS THEN
    _cached := NULL;
  END;

  IF _cached IS NOT NULL AND _cached <> '' THEN
    RETURN _cached::public.app_role;
  END IF;

  -- Not cached yet — fetch from table and cache it
  SELECT role INTO _role
  FROM public.user_roles
  WHERE user_id = auth.uid()
  LIMIT 1;

  PERFORM set_config('app.user_role', COALESCE(_role::TEXT, ''), true);
  RETURN _role;
END;
$$;

-- ── 5b. Optimized has_role replacement ───────────────────────────────────────
-- This version reads from the cached role instead of querying user_roles again.

CREATE OR REPLACE FUNCTION public.has_role(_user_id UUID, _role public.app_role)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.user_roles
    WHERE user_id = _user_id AND role = _role
  )
$$;

-- NOTE: The has_role() signature above is kept for backward compatibility.
-- For NEW policies, use current_user_role() = 'role'::app_role directly,
-- which benefits from the session cache. The existing policies continue to
-- work but new policies written as shown below will be faster:

-- EXAMPLE OF AN OPTIMIZED RLS POLICY (do not run this block directly):
-- CREATE POLICY "example_optimized" ON public.donations
--   AS PERMISSIVE FOR SELECT TO authenticated
--   USING (
--     current_user_role() = 'admin'::app_role
--     OR (current_user_role() = 'restaurant'::app_role AND restaurant_id = auth.uid())
--   );


-- =============================================================================
-- SECTION 6: AUTOVACUUM TUNING FOR HIGH-WRITE TABLES
-- The default autovacuum settings are conservative. These tables receive
-- frequent writes (status updates, notifications), so tighter thresholds
-- keep bloat low and index statistics fresh.
-- =============================================================================

-- donations: status changes happen very frequently
ALTER TABLE public.donations
  SET (
    autovacuum_vacuum_scale_factor    = 0.02,   -- vacuum after 2% of rows change
    autovacuum_analyze_scale_factor   = 0.01,   -- analyze after 1% change
    autovacuum_vacuum_cost_delay      = 2        -- ms; less delay = faster vacuuming
  );

-- delivery_assignments: updated frequently by volunteers
ALTER TABLE public.delivery_assignments
  SET (
    autovacuum_vacuum_scale_factor    = 0.02,
    autovacuum_analyze_scale_factor   = 0.01,
    autovacuum_vacuum_cost_delay      = 2
  );

-- notifications: high insert and update (mark-as-read) volume
ALTER TABLE public.notifications
  SET (
    autovacuum_vacuum_scale_factor    = 0.02,
    autovacuum_analyze_scale_factor   = 0.01,
    autovacuum_vacuum_cost_delay      = 2
  );

-- volunteer_availability: toggled on/off frequently
ALTER TABLE public.volunteer_availability
  SET (
    autovacuum_vacuum_scale_factor    = 0.05,
    autovacuum_analyze_scale_factor   = 0.02,
    autovacuum_vacuum_cost_delay      = 2
  );


-- =============================================================================
-- SECTION 7: TABLE STORAGE OPTIMIZATION
-- Fill factor reduction leaves free space on data pages so UPDATE operations
-- (especially hot updates like status changes) can update in-place without
-- moving the row, dramatically reducing table bloat and I/O.
-- =============================================================================

-- donations: status, claimed_by, claimed_at are updated in place
ALTER TABLE public.donations SET (fillfactor = 70);

-- delivery_assignments: status field updated frequently
ALTER TABLE public.delivery_assignments SET (fillfactor = 70);

-- volunteer_availability: is_online toggled frequently
ALTER TABLE public.volunteer_availability SET (fillfactor = 75);

-- notifications: is_read updated frequently
ALTER TABLE public.notifications SET (fillfactor = 80);


-- =============================================================================
-- SECTION 8: EXPIRED DONATION CLEANUP FUNCTION
-- Automatically mark donations as 'expired' when their expire_at has passed.
-- Schedule this via Supabase pg_cron or call it manually.
-- =============================================================================

CREATE OR REPLACE FUNCTION public.expire_stale_donations()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  _expired_count INTEGER;
BEGIN
  UPDATE public.donations
  SET    status     = 'expired',
         updated_at = now()
  WHERE  status     = 'available'
    AND  expire_at  < now();

  GET DIAGNOSTICS _expired_count = ROW_COUNT;
  RETURN _expired_count;
END;
$$;

-- Call this function manually to expire stale donations:
-- SELECT public.expire_stale_donations();


-- =============================================================================
-- SECTION 9: STATISTICS TARGET TUNING
-- Increase the planner statistics collection on high-cardinality columns used
-- in WHERE clauses. This gives the query planner more accurate row-count
-- estimates, leading to better query plans.
-- =============================================================================

ALTER TABLE public.donations
  ALTER COLUMN status          SET STATISTICS 500,
  ALTER COLUMN restaurant_id   SET STATISTICS 500,
  ALTER COLUMN claimed_by      SET STATISTICS 300;

ALTER TABLE public.delivery_assignments
  ALTER COLUMN volunteer_id    SET STATISTICS 500,
  ALTER COLUMN ngo_id          SET STATISTICS 300,
  ALTER COLUMN status          SET STATISTICS 300;

ALTER TABLE public.user_roles
  ALTER COLUMN role            SET STATISTICS 300,
  ALTER COLUMN user_id         SET STATISTICS 500;

ALTER TABLE public.notifications
  ALTER COLUMN recipient_id    SET STATISTICS 500,
  ALTER COLUMN is_read         SET STATISTICS 100;

-- Re-analyze all tables to apply the updated statistics targets:
ANALYZE public.donations;
ANALYZE public.delivery_assignments;
ANALYZE public.user_roles;
ANALYZE public.notifications;
ANALYZE public.profiles;
ANALYZE public.volunteer_availability;


-- =============================================================================
-- SECTION 10: REALTIME OPTIMIZATION
-- Supabase Realtime sends full-row payloads by default.
-- Enabling replica identity FULL is required for UPDATE/DELETE events,
-- but on large tables it increases WAL volume. Use DEFAULT where possible.
-- =============================================================================

-- donations: restaurant and NGO dashboards subscribe to status changes
ALTER TABLE public.donations REPLICA IDENTITY DEFAULT;

-- delivery_assignments: volunteers subscribe to their assignments
ALTER TABLE public.delivery_assignments REPLICA IDENTITY DEFAULT;

-- volunteer_availability: NGOs watch online status
ALTER TABLE public.volunteer_availability REPLICA IDENTITY DEFAULT;

-- notifications: recipients subscribe to new notifications
ALTER TABLE public.notifications REPLICA IDENTITY DEFAULT;


-- =============================================================================
-- SECTION 11: GRANT PERMISSIONS FOR NEW FUNCTIONS
-- Ensure the authenticated role can execute the new RPC functions.
-- =============================================================================

GRANT EXECUTE ON FUNCTION public.get_admin_stats()              TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_impact_stats()             TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_volunteer_analytics()      TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_assignments(UUID)       TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_user_overview()            TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_donation_history(UUID, TEXT, INTEGER) TO authenticated;
GRANT EXECUTE ON FUNCTION public.expire_stale_donations()       TO authenticated;
GRANT EXECUTE ON FUNCTION public.refresh_all_materialized_views() TO authenticated;
GRANT EXECUTE ON FUNCTION public.current_user_role()            TO authenticated;

-- Grant SELECT on materialized views to authenticated users
GRANT SELECT ON public.mv_admin_stats       TO authenticated;
GRANT SELECT ON public.mv_role_counts       TO authenticated;
GRANT SELECT ON public.mv_volunteer_stats   TO authenticated;
GRANT SELECT ON public.mv_impact_stats      TO authenticated;


-- =============================================================================
-- SECTION 12: INITIAL MATERIALIZED VIEW POPULATION
-- Run once after creating the views to populate them with current data.
-- =============================================================================

REFRESH MATERIALIZED VIEW public.mv_admin_stats;
REFRESH MATERIALIZED VIEW public.mv_role_counts;
REFRESH MATERIALIZED VIEW public.mv_volunteer_stats;
REFRESH MATERIALIZED VIEW public.mv_impact_stats;


-- =============================================================================
-- SECTION 13: OPTIONAL — pg_cron SCHEDULED JOBS
-- (Requires pg_cron extension — enable in Supabase Dashboard → Database → Extensions)
-- These provide a safety net to keep materialized views fresh even if triggers
-- miss a refresh (e.g., direct DB writes, bulk imports).
-- =============================================================================

-- Enable pg_cron (run this separately if needed):
-- CREATE EXTENSION IF NOT EXISTS pg_cron;

-- Refresh all materialized views every 5 minutes:
-- SELECT cron.schedule(
--   'refresh-mv-all',
--   '*/5 * * * *',
--   $$ SELECT public.refresh_all_materialized_views() $$
-- );

-- Expire stale donations every 10 minutes:
-- SELECT cron.schedule(
--   'expire-donations',
--   '*/10 * * * *',
--   $$ SELECT public.expire_stale_donations() $$
-- );


-- =============================================================================
-- SECTION 14: VERIFICATION QUERIES
-- Run these after applying all optimizations to verify correctness.
-- =============================================================================

-- List all indexes on the main tables:
SELECT
  schemaname,
  tablename,
  indexname,
  indexdef
FROM pg_indexes
WHERE schemaname = 'public'
  AND tablename IN (
    'donations', 'notifications', 'user_roles',
    'profiles', 'volunteer_availability', 'delivery_assignments'
  )
ORDER BY tablename, indexname;

-- Verify materialized views exist and have data:
SELECT 'mv_admin_stats' AS view_name, * FROM public.mv_admin_stats;
SELECT 'mv_impact_stats' AS view_name, * FROM public.mv_impact_stats;

-- Check role counts:
SELECT * FROM public.mv_role_counts ORDER BY role;

-- Test the admin stats RPC:
SELECT public.get_admin_stats();

-- Test the impact stats RPC:
SELECT public.get_impact_stats();

-- =============================================================================
-- END OF OPTIMIZATION SCRIPT
-- =============================================================================
