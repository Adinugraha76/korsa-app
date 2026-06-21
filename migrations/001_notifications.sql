-- ============================================================
-- KORSA HRIS – Migration 001: Notifications Table
-- Jalankan query ini di Supabase SQL Editor
-- ============================================================

CREATE TABLE IF NOT EXISTS public.notifications (
  id          UUID          PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     UUID          NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title       TEXT          NOT NULL,
  body        TEXT          NOT NULL,
  type        TEXT          NOT NULL DEFAULT 'general',
  -- Tipe: check_in | check_out | late | leave_approved | leave_rejected |
  --        overtime | new_leave_request | employee_late | employee_alpha |
  --        contract_expiring | employee_overtime | general
  is_read     BOOLEAN       NOT NULL DEFAULT FALSE,
  data        JSONB         NOT NULL DEFAULT '{}',
  created_at  TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

-- Index untuk query cepat per user
CREATE INDEX IF NOT EXISTS idx_notifications_user_id
  ON public.notifications (user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_notifications_unread
  ON public.notifications (user_id, is_read)
  WHERE is_read = FALSE;

-- ============================================================
-- Row Level Security
-- ============================================================

ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

-- Setiap user hanya bisa baca notifikasi miliknya sendiri
CREATE POLICY "users_view_own_notifications"
  ON public.notifications FOR SELECT
  USING (auth.uid() = user_id);

-- User yang sudah login boleh menyisipkan notifikasi
-- (termasuk service layer yang memanggil insert on behalf of current user)
CREATE POLICY "authenticated_insert_notifications"
  ON public.notifications FOR INSERT
  WITH CHECK (auth.role() = 'authenticated');

-- User hanya bisa update (mark as read) notifikasi miliknya
CREATE POLICY "users_update_own_notifications"
  ON public.notifications FOR UPDATE
  USING (auth.uid() = user_id);

-- User hanya bisa hapus notifikasi miliknya
CREATE POLICY "users_delete_own_notifications"
  ON public.notifications FOR DELETE
  USING (auth.uid() = user_id);

-- ============================================================
-- Verifikasi
-- ============================================================
-- SELECT * FROM public.notifications LIMIT 5;
