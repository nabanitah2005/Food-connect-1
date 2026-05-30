-- ============================================================================
-- FIX: Enable Realtime + RLS policies for volunteer sync
-- Run this in your Supabase SQL Editor (Dashboard > SQL Editor > New Query)
-- ============================================================================

-- ── 1. Enable Realtime on the required tables ────────────────────────────────
-- Supabase Realtime only works on tables added to the 'supabase_realtime'
-- publication. Without this, postgres_changes subscriptions are silent.

ALTER PUBLICATION supabase_realtime ADD TABLE public.volunteer_availability;
ALTER PUBLICATION supabase_realtime ADD TABLE public.delivery_assignments;
ALTER PUBLICATION supabase_realtime ADD TABLE public.donations;
ALTER PUBLICATION supabase_realtime ADD TABLE public.notifications;

-- ── 2. Enable RLS on volunteer_availability ──────────────────────────────────

ALTER TABLE public.volunteer_availability ENABLE ROW LEVEL SECURITY;

-- ── 3. RLS Policies for volunteer_availability ───────────────────────────────
-- Allow authenticated users to READ all volunteer availability (needed by NGO + Admin)
DROP POLICY IF EXISTS "Anyone can read volunteer availability" ON public.volunteer_availability;
CREATE POLICY "Anyone can read volunteer availability"
  ON public.volunteer_availability
  FOR SELECT
  TO authenticated
  USING (true);

-- Allow volunteers to INSERT their own availability record
DROP POLICY IF EXISTS "Volunteers can insert own availability" ON public.volunteer_availability;
CREATE POLICY "Volunteers can insert own availability"
  ON public.volunteer_availability
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

-- Allow volunteers to UPDATE their own availability
DROP POLICY IF EXISTS "Volunteers can update own availability" ON public.volunteer_availability;
CREATE POLICY "Volunteers can update own availability"
  ON public.volunteer_availability
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

-- Allow admins to update any volunteer's availability (for deactivation)
DROP POLICY IF EXISTS "Admins can update any availability" ON public.volunteer_availability;
CREATE POLICY "Admins can update any availability"
  ON public.volunteer_availability
  FOR UPDATE
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.user_roles
      WHERE user_roles.user_id = auth.uid()
      AND user_roles.role = 'admin'
    )
  );

-- ── 4. RLS Policies for delivery_assignments ─────────────────────────────────

ALTER TABLE public.delivery_assignments ENABLE ROW LEVEL SECURITY;

-- Allow reading assignments for involved parties
DROP POLICY IF EXISTS "Users can read their assignments" ON public.delivery_assignments;
CREATE POLICY "Users can read their assignments"
  ON public.delivery_assignments
  FOR SELECT
  TO authenticated
  USING (
    volunteer_id = auth.uid()
    OR ngo_id = auth.uid()
    OR EXISTS (
      SELECT 1 FROM public.user_roles
      WHERE user_roles.user_id = auth.uid()
      AND user_roles.role = 'admin'
    )
  );

-- NGOs can create assignments
DROP POLICY IF EXISTS "NGOs can create assignments" ON public.delivery_assignments;
CREATE POLICY "NGOs can create assignments"
  ON public.delivery_assignments
  FOR INSERT
  TO authenticated
  WITH CHECK (ngo_id = auth.uid());

-- Volunteers can update their own assignments (status changes)
DROP POLICY IF EXISTS "Volunteers can update own assignments" ON public.delivery_assignments;
CREATE POLICY "Volunteers can update own assignments"
  ON public.delivery_assignments
  FOR UPDATE
  TO authenticated
  USING (volunteer_id = auth.uid())
  WITH CHECK (volunteer_id = auth.uid());

-- ── 5. Ensure unique constraint on volunteer_availability for upsert ─────────
-- The upsert uses onConflict: "user_id", so we need a unique constraint
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'volunteer_availability_user_id_key'
  ) THEN
    ALTER TABLE public.volunteer_availability
      ADD CONSTRAINT volunteer_availability_user_id_key UNIQUE (user_id);
  END IF;
END
$$;

-- ── 6. Verify everything is set up ──────────────────────────────────────────
SELECT 'Realtime enabled' AS status,
       tablename
FROM pg_publication_tables
WHERE pubname = 'supabase_realtime'
  AND tablename IN ('volunteer_availability', 'delivery_assignments', 'donations', 'notifications');
