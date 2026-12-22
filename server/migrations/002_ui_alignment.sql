-- 002_ui_alignment.sql
-- Additive migration on top of 001_init.sql (wms schema) to support:
--   1. Site visits & visitors (Home upcoming visits, Today's visits, Site Visits report)
--   2. Comment-based attachments + rich-text Quill Delta JSON on comments
--   3. Task time logs & cached elapsed_minutes + optimistic locking version
--   4. Expanded task_status ('in_review') & site operational fields
--   5. Auth refresh sessions for logout / token revocation

-- 1. Align tasks: add in_review status, elapsed_minutes, and optimistic locking version
ALTER TABLE wms.tasks
    DROP CONSTRAINT IF EXISTS tasks_task_status_check;

ALTER TABLE wms.tasks
    ADD CONSTRAINT tasks_task_status_check
    CHECK (task_status IN ('open', 'in_progress', 'blocked', 'in_review', 'completed', 'cancelled'));

ALTER TABLE wms.tasks
    ADD COLUMN IF NOT EXISTS elapsed_minutes integer NOT NULL DEFAULT 0 CHECK (elapsed_minutes >= 0),
    ADD COLUMN IF NOT EXISTS version integer NOT NULL DEFAULT 1 CHECK (version >= 1);

CREATE INDEX IF NOT EXISTS idx_tasks_due_date ON wms.tasks (due_date) WHERE task_status NOT IN ('completed', 'cancelled');

-- 2. Task time logs (audit trail of every time entry per employee)
CREATE TABLE IF NOT EXISTS wms.task_time_logs (
    log_id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
    task_id uuid NOT NULL REFERENCES wms.tasks(task_id) ON DELETE CASCADE,
    employee_id uuid REFERENCES wms.employees(employee_id) ON DELETE SET NULL,
    minutes integer NOT NULL CHECK (minutes > 0),
    note text,
    logged_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_task_time_logs_task ON wms.task_time_logs (task_id, logged_at DESC);
CREATE INDEX IF NOT EXISTS idx_task_time_logs_employee ON wms.task_time_logs (employee_id, logged_at DESC);

-- 3. Align sites: add operational fields + on_hold status
ALTER TABLE wms.sites
    DROP CONSTRAINT IF EXISTS sites_site_status_check;

ALTER TABLE wms.sites
    ADD CONSTRAINT sites_site_status_check
    CHECK (site_status IN ('active', 'on_hold', 'inactive', 'completed', 'suspended'));

ALTER TABLE wms.sites
    ADD COLUMN IF NOT EXISTS scheduled_at timestamp with time zone,
    ADD COLUMN IF NOT EXISTS client_name character varying(200),
    ADD COLUMN IF NOT EXISTS contact_info character varying(200),
    ADD COLUMN IF NOT EXISTS in_charge_employee_id uuid REFERENCES wms.employees(employee_id) ON DELETE SET NULL;

-- 4. Site visits + visitors
CREATE TABLE IF NOT EXISTS wms.site_visits (
    visit_id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
    site_id uuid NOT NULL REFERENCES wms.sites(site_id) ON DELETE CASCADE,
    visited_at timestamp with time zone NOT NULL,
    purpose text NOT NULL,
    notes text,
    logged_by uuid REFERENCES wms.users(user_id) ON DELETE SET NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TRIGGER trg_site_visits_updated_at
    BEFORE UPDATE ON wms.site_visits
    FOR EACH ROW EXECUTE FUNCTION wms.set_updated_at();

CREATE INDEX IF NOT EXISTS idx_site_visits_site ON wms.site_visits (site_id, visited_at DESC);
CREATE INDEX IF NOT EXISTS idx_site_visits_visited_at ON wms.site_visits (visited_at DESC);

CREATE TABLE IF NOT EXISTS wms.site_visit_visitors (
    visit_id uuid NOT NULL REFERENCES wms.site_visits(visit_id) ON DELETE CASCADE,
    employee_id uuid NOT NULL REFERENCES wms.employees(employee_id) ON DELETE CASCADE,
    PRIMARY KEY (visit_id, employee_id)
);

CREATE INDEX IF NOT EXISTS idx_site_visit_visitors_employee ON wms.site_visit_visitors (employee_id);

-- 5. Comments: rich-text Quill Delta JSON + comment-based attachments + mentions
ALTER TABLE wms.task_comments
    ADD COLUMN IF NOT EXISTS content_delta jsonb;

ALTER TABLE wms.task_attachments
    ADD COLUMN IF NOT EXISTS comment_id uuid REFERENCES wms.task_comments(comment_id) ON DELETE CASCADE;

CREATE INDEX IF NOT EXISTS idx_task_attachments_comment ON wms.task_attachments (comment_id);

CREATE TABLE IF NOT EXISTS wms.comment_mentions (
    comment_id uuid NOT NULL REFERENCES wms.task_comments(comment_id) ON DELETE CASCADE,
    employee_id uuid NOT NULL REFERENCES wms.employees(employee_id) ON DELETE CASCADE,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    PRIMARY KEY (comment_id, employee_id)
);

CREATE INDEX IF NOT EXISTS idx_comment_mentions_employee ON wms.comment_mentions (employee_id, created_at DESC);

-- 6. User sessions (for refresh tokens & clean logout/revocation)
CREATE TABLE IF NOT EXISTS wms.user_sessions (
    session_id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES wms.users(user_id) ON DELETE CASCADE,
    refresh_token_hash text NOT NULL UNIQUE,
    user_agent text,
    ip_address inet,
    expires_at timestamp with time zone NOT NULL,
    revoked_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_user_sessions_user ON wms.user_sessions (user_id) WHERE revoked_at IS NULL;
