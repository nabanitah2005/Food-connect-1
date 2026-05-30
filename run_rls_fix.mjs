// Run this with: node run_rls_fix.mjs
// This script applies RLS policy fixes using the Supabase Management API

const SUPABASE_URL = "https://pmsurflajlpzjypvkjvs.supabase.co";

// We need the service_role key (not anon key) to bypass RLS and run admin SQL
// The anon key cannot modify RLS policies - only the service_role key or dashboard can

console.log(`
╔══════════════════════════════════════════════════════════════╗
║                   ⚠️  IMPORTANT NOTICE                      ║
╠══════════════════════════════════════════════════════════════╣
║                                                              ║
║  The SQL fix needs to be run in the Supabase SQL Editor.     ║
║                                                              ║
║  Please follow these steps:                                  ║
║                                                              ║
║  1. Open your browser                                        ║
║  2. Go to: https://supabase.com/dashboard                    ║
║  3. Log in to your account                                   ║
║  4. Select your project                                      ║
║  5. Click "SQL Editor" in the left sidebar                   ║
║  6. Click "+ New Query"                                      ║
║  7. Copy ALL the SQL below and paste it                      ║
║  8. Click "Run" (or press Ctrl+Enter)                        ║
║                                                              ║
╚══════════════════════════════════════════════════════════════╝
`);

// Print the SQL for easy copy
const sql = `
-- ============================================================
-- SUPABASE RLS POLICY FIX v2 (fixes recursion issue)
-- ============================================================

-- STEP 0: Create SECURITY DEFINER helper function
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS boolean
LANGUAGE sql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.user_roles
    WHERE user_id = auth.uid()
    AND role = 'admin'
  );
$$;

CREATE OR REPLACE FUNCTION public.get_user_role(_user_id uuid)
RETURNS text
LANGUAGE sql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
  SELECT role::text FROM public.user_roles
  WHERE user_id = _user_id
  LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.has_role(_user_id uuid, _role text)
RETURNS boolean
LANGUAGE sql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.user_roles
    WHERE user_id = _user_id
    AND role = _role::app_role
  );
$$;

-- USER_ROLES TABLE
DO $$ DECLARE pol RECORD; BEGIN FOR pol IN SELECT policyname FROM pg_policies WHERE tablename = 'user_roles' AND schemaname = 'public' LOOP EXECUTE format('DROP POLICY IF EXISTS %I ON public.user_roles', pol.policyname); END LOOP; END $$;

ALTER TABLE user_roles ENABLE ROW LEVEL SECURITY;
CREATE POLICY "user_roles_select_all" ON user_roles FOR SELECT TO authenticated USING (true);
CREATE POLICY "user_roles_insert_own" ON user_roles FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);
CREATE POLICY "user_roles_insert_admin" ON user_roles FOR INSERT TO authenticated WITH CHECK (public.is_admin());
CREATE POLICY "user_roles_update_admin" ON user_roles FOR UPDATE TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());
CREATE POLICY "user_roles_delete_admin" ON user_roles FOR DELETE TO authenticated USING (public.is_admin());

-- DONATIONS TABLE
DO $$ DECLARE pol RECORD; BEGIN FOR pol IN SELECT policyname FROM pg_policies WHERE tablename = 'donations' AND schemaname = 'public' LOOP EXECUTE format('DROP POLICY IF EXISTS %I ON public.donations', pol.policyname); END LOOP; END $$;

ALTER TABLE donations ENABLE ROW LEVEL SECURITY;
CREATE POLICY "donations_select_all" ON donations FOR SELECT TO authenticated USING (true);
CREATE POLICY "donations_insert_restaurant" ON donations FOR INSERT TO authenticated WITH CHECK (auth.uid() = restaurant_id);
CREATE POLICY "donations_update_own" ON donations FOR UPDATE TO authenticated USING (auth.uid() = restaurant_id) WITH CHECK (auth.uid() = restaurant_id);
CREATE POLICY "donations_update_ngo" ON donations FOR UPDATE TO authenticated USING (public.has_role(auth.uid(), 'ngo')) WITH CHECK (public.has_role(auth.uid(), 'ngo'));
CREATE POLICY "donations_update_volunteer" ON donations FOR UPDATE TO authenticated USING (public.has_role(auth.uid(), 'volunteer')) WITH CHECK (public.has_role(auth.uid(), 'volunteer'));
CREATE POLICY "donations_select_admin" ON donations FOR SELECT TO authenticated USING (public.is_admin());
CREATE POLICY "donations_insert_admin" ON donations FOR INSERT TO authenticated WITH CHECK (public.is_admin());
CREATE POLICY "donations_update_admin" ON donations FOR UPDATE TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());
CREATE POLICY "donations_delete_admin" ON donations FOR DELETE TO authenticated USING (public.is_admin());

-- NOTIFICATIONS TABLE
DO $$ DECLARE pol RECORD; BEGIN FOR pol IN SELECT policyname FROM pg_policies WHERE tablename = 'notifications' AND schemaname = 'public' LOOP EXECUTE format('DROP POLICY IF EXISTS %I ON public.notifications', pol.policyname); END LOOP; END $$;

ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;
CREATE POLICY "notifications_select_own" ON notifications FOR SELECT TO authenticated USING (auth.uid() = recipient_id OR auth.uid() = sender_id);
CREATE POLICY "notifications_select_admin" ON notifications FOR SELECT TO authenticated USING (public.is_admin());
CREATE POLICY "notifications_insert_own" ON notifications FOR INSERT TO authenticated WITH CHECK (auth.uid() = sender_id);
CREATE POLICY "notifications_insert_admin" ON notifications FOR INSERT TO authenticated WITH CHECK (public.is_admin());
CREATE POLICY "notifications_update_own" ON notifications FOR UPDATE TO authenticated USING (auth.uid() = recipient_id) WITH CHECK (auth.uid() = recipient_id);
CREATE POLICY "notifications_update_admin" ON notifications FOR UPDATE TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());

-- PROFILES TABLE
DO $$ DECLARE pol RECORD; BEGIN FOR pol IN SELECT policyname FROM pg_policies WHERE tablename = 'profiles' AND schemaname = 'public' LOOP EXECUTE format('DROP POLICY IF EXISTS %I ON public.profiles', pol.policyname); END LOOP; END $$;

ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
CREATE POLICY "profiles_select_all" ON profiles FOR SELECT TO authenticated USING (true);
CREATE POLICY "profiles_insert_own" ON profiles FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);
CREATE POLICY "profiles_update_own" ON profiles FOR UPDATE TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
CREATE POLICY "profiles_update_admin" ON profiles FOR UPDATE TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());
CREATE POLICY "profiles_insert_admin" ON profiles FOR INSERT TO authenticated WITH CHECK (public.is_admin());
`;

console.log(sql);
console.log("\n✅ Copy everything above and paste it in the Supabase SQL Editor, then click Run.\n");
