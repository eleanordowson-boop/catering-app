-- ============================================
-- CATERING MANAGER - COMPLETE DATABASE SETUP
-- ============================================
-- Copy and paste this ENTIRE file into Supabase SQL Editor
-- Then click "Run" or press Ctrl+Enter

-- Enable UUID extension
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ============================================
-- TABLES
-- ============================================

-- Profiles table (stores user info)
CREATE TABLE IF NOT EXISTS profiles (
  id UUID REFERENCES auth.users ON DELETE CASCADE PRIMARY KEY,
  email TEXT UNIQUE,
  full_name TEXT NOT NULL,
  phone_number TEXT,
  is_owner BOOLEAN DEFAULT FALSE,
  hourly_rate DECIMAL(10,2) DEFAULT 0,
  profile_image_url TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT TIMEZONE('utc'::text, NOW()),
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT TIMEZONE('utc'::text, NOW())
);

-- Jobs table
CREATE TABLE IF NOT EXISTS jobs (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  title TEXT NOT NULL,
  description TEXT,
  job_type TEXT CHECK (job_type IN ('wedding', 'funeral', 'party', 'corporate', 'other')),
  date DATE NOT NULL,
  start_time TIME,
  end_time TIME,
  location TEXT,
  status TEXT DEFAULT 'pending' CHECK (status IN ('pending', 'in_progress', 'completed', 'cancelled')),
  created_by UUID REFERENCES profiles(id),
  created_at TIMESTAMP WITH TIME ZONE DEFAULT TIMEZONE('utc'::text, NOW()),
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT TIMEZONE('utc'::text, NOW())
);

-- Job assignments (which staff are assigned to which jobs)
CREATE TABLE IF NOT EXISTS job_assignments (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  job_id UUID REFERENCES jobs(id) ON DELETE CASCADE,
  staff_id UUID REFERENCES profiles(id) ON DELETE CASCADE,
  status TEXT DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'declined')),
  start_time TIMESTAMP WITH TIME ZONE,
  end_time TIMESTAMP WITH TIME ZONE,
  hours_worked DECIMAL(10,2),
  travel_expenses DECIMAL(10,2) DEFAULT 0,
  notes TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT TIMEZONE('utc'::text, NOW()),
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT TIMEZONE('utc'::text, NOW()),
  UNIQUE(job_id, staff_id)
);

-- Chat channels (group chats per job + DMs)
CREATE TABLE IF NOT EXISTS chat_channels (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  name TEXT NOT NULL,
  job_id UUID REFERENCES jobs(id) ON DELETE CASCADE,
  channel_type TEXT CHECK (channel_type IN ('job_main', 'job_group', 'direct_message')),
  created_by UUID REFERENCES profiles(id),
  created_at TIMESTAMP WITH TIME ZONE DEFAULT TIMEZONE('utc'::text, NOW())
);

-- Channel members (who's in each chat)
CREATE TABLE IF NOT EXISTS channel_members (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  channel_id UUID REFERENCES chat_channels(id) ON DELETE CASCADE,
  user_id UUID REFERENCES profiles(id) ON DELETE CASCADE,
  joined_at TIMESTAMP WITH TIME ZONE DEFAULT TIMEZONE('utc'::text, NOW()),
  UNIQUE(channel_id, user_id)
);

-- Messages
CREATE TABLE IF NOT EXISTS messages (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  channel_id UUID REFERENCES chat_channels(id) ON DELETE CASCADE,
  sender_id UUID REFERENCES profiles(id) ON DELETE CASCADE,
  content TEXT NOT NULL,
  message_type TEXT DEFAULT 'text' CHECK (message_type IN ('text', 'image', 'poll')),
  metadata JSONB, -- For storing poll data, image URLs, etc.
  created_at TIMESTAMP WITH TIME ZONE DEFAULT TIMEZONE('utc'::text, NOW())
);

-- ============================================
-- ROW LEVEL SECURITY (RLS) POLICIES
-- ============================================

ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE jobs ENABLE ROW LEVEL SECURITY;
ALTER TABLE job_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE chat_channels ENABLE ROW LEVEL SECURITY;
ALTER TABLE channel_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE messages ENABLE ROW LEVEL SECURITY;

-- Profiles policies
CREATE POLICY "Users can view their own profile" ON profiles
  FOR SELECT USING (auth.uid() = id);

CREATE POLICY "Owners can view all profiles" ON profiles
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid() AND is_owner = true
    )
  );

CREATE POLICY "Users can update their own profile" ON profiles
  FOR UPDATE USING (auth.uid() = id);

CREATE POLICY "Owners can update staff profiles" ON profiles
  FOR UPDATE USING (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid() AND is_owner = true
    )
  );

CREATE POLICY "Anyone can insert their profile" ON profiles
  FOR INSERT WITH CHECK (auth.uid() = id);

CREATE POLICY "Owners can delete staff profiles" ON profiles
  FOR DELETE USING (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid() AND is_owner = true
    ) AND is_owner = false
  );

-- Jobs policies
CREATE POLICY "Anyone can view jobs" ON jobs
  FOR SELECT USING (true);

CREATE POLICY "Owners can create jobs" ON jobs
  FOR INSERT WITH CHECK (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid() AND is_owner = true
    )
  );

CREATE POLICY "Owners can update jobs" ON jobs
  FOR UPDATE USING (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid() AND is_owner = true
    )
  );

CREATE POLICY "Owners can delete jobs" ON jobs
  FOR DELETE USING (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid() AND is_owner = true
    )
  );

-- Job assignments policies
CREATE POLICY "Staff can view their own assignments" ON job_assignments
  FOR SELECT USING (staff_id = auth.uid());

CREATE POLICY "Owners can view all assignments" ON job_assignments
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid() AND is_owner = true
    )
  );

CREATE POLICY "Owners can create assignments" ON job_assignments
  FOR INSERT WITH CHECK (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid() AND is_owner = true
    )
  );

CREATE POLICY "Staff can update their assignment status" ON job_assignments
  FOR UPDATE USING (staff_id = auth.uid());

CREATE POLICY "Owners can update all assignments" ON job_assignments
  FOR UPDATE USING (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid() AND is_owner = true
    )
  );

CREATE POLICY "Owners can delete assignments" ON job_assignments
  FOR DELETE USING (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid() AND is_owner = true
    )
  );

-- Chat channels policies
CREATE POLICY "Users can view channels they're members of" ON chat_channels
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM channel_members
      WHERE channel_id = chat_channels.id AND user_id = auth.uid()
    ) OR created_by = auth.uid()
  );

CREATE POLICY "Owners can create channels" ON chat_channels
  FOR INSERT WITH CHECK (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid() AND is_owner = true
    )
  );

CREATE POLICY "Owners can delete channels" ON chat_channels
  FOR DELETE USING (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid() AND is_owner = true
    )
  );

-- Channel members policies
CREATE POLICY "Users can view channel members" ON channel_members
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM channel_members cm
      WHERE cm.channel_id = channel_members.channel_id AND cm.user_id = auth.uid()
    )
  );

CREATE POLICY "Owners can manage channel members" ON channel_members
  FOR ALL USING (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE id = auth.uid() AND is_owner = true
    )
  );

-- Messages policies
CREATE POLICY "Users can view messages in their channels" ON messages
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM channel_members
      WHERE channel_id = messages.channel_id AND user_id = auth.uid()
    )
  );

CREATE POLICY "Users can send messages to their channels" ON messages
  FOR INSERT WITH CHECK (
    sender_id = auth.uid() AND
    EXISTS (
      SELECT 1 FROM channel_members
      WHERE channel_id = messages.channel_id AND user_id = auth.uid()
    )
  );

-- ============================================
-- FUNCTIONS & TRIGGERS
-- ============================================

-- Function to update updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ language 'plpgsql';

-- Triggers to auto-update updated_at
DROP TRIGGER IF EXISTS update_profiles_updated_at ON profiles;
CREATE TRIGGER update_profiles_updated_at BEFORE UPDATE ON profiles
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

DROP TRIGGER IF EXISTS update_jobs_updated_at ON jobs;
CREATE TRIGGER update_jobs_updated_at BEFORE UPDATE ON jobs
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

DROP TRIGGER IF EXISTS update_job_assignments_updated_at ON job_assignments;
CREATE TRIGGER update_job_assignments_updated_at BEFORE UPDATE ON job_assignments
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- Function to auto-create main job chat when job is created
CREATE OR REPLACE FUNCTION create_job_main_chat()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO chat_channels (name, job_id, channel_type, created_by)
  VALUES (
    NEW.title || ' - Main Chat',
    NEW.id,
    'job_main',
    NEW.created_by
  );
  RETURN NEW;
END;
$$ language 'plpgsql';

DROP TRIGGER IF EXISTS auto_create_job_chat ON jobs;
CREATE TRIGGER auto_create_job_chat
  AFTER INSERT ON jobs
  FOR EACH ROW EXECUTE FUNCTION create_job_main_chat();

-- Function to auto-add staff to job chat when assigned
CREATE OR REPLACE FUNCTION add_staff_to_job_chat()
RETURNS TRIGGER AS $$
BEGIN
  -- Add staff to main job chat
  INSERT INTO channel_members (channel_id, user_id)
  SELECT id, NEW.staff_id
  FROM chat_channels
  WHERE job_id = NEW.job_id AND channel_type = 'job_main'
  ON CONFLICT (channel_id, user_id) DO NOTHING;
  
  RETURN NEW;
END;
$$ language 'plpgsql';

DROP TRIGGER IF EXISTS auto_add_to_chat ON job_assignments;
CREATE TRIGGER auto_add_to_chat
  AFTER INSERT ON job_assignments
  FOR EACH ROW EXECUTE FUNCTION add_staff_to_job_chat();

-- ============================================
-- INDEXES FOR PERFORMANCE
-- ============================================

CREATE INDEX IF NOT EXISTS idx_jobs_date ON jobs(date);
CREATE INDEX IF NOT EXISTS idx_jobs_status ON jobs(status);
CREATE INDEX IF NOT EXISTS idx_job_assignments_staff ON job_assignments(staff_id);
CREATE INDEX IF NOT EXISTS idx_job_assignments_job ON job_assignments(job_id);
CREATE INDEX IF NOT EXISTS idx_messages_channel ON messages(channel_id);
CREATE INDEX IF NOT EXISTS idx_messages_created ON messages(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_channel_members_user ON channel_members(user_id);
CREATE INDEX IF NOT EXISTS idx_channel_members_channel ON channel_members(channel_id);

-- ============================================
-- SAMPLE DATA (OPTIONAL - FOR TESTING)
-- ============================================
-- Uncomment the lines below if you want some test data

-- INSERT INTO profiles (id, email, full_name, phone_number, is_owner, hourly_rate) VALUES
--   ('00000000-0000-0000-0000-000000000001'::uuid, 'owner@test.com', 'Business Owner', '+44 7000 000001', true, 0),
--   ('00000000-0000-0000-0000-000000000002'::uuid, 'staff1@test.com', 'John Chef', '+44 7000 000002', false, 12.50),
--   ('00000000-0000-0000-0000-000000000003'::uuid, 'staff2@test.com', 'Sarah Waiter', '+44 7000 000003', false, 10.00);

-- ============================================
-- SUCCESS!
-- ============================================
-- If you see "Success. No rows returned" above, everything worked!
-- Your database is now ready to use.
