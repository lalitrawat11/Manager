package db

import (
	"context"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
)

func Connect(ctx context.Context, databaseURL string) (*pgxpool.Pool, error) {
	cfg, err := pgxpool.ParseConfig(databaseURL)
	if err != nil {
		return nil, fmt.Errorf("parse database url: %w", err)
	}

	cfg.MaxConns = 20
	cfg.MinConns = 2
	cfg.MaxConnLifetime = 30 * time.Minute
	cfg.MaxConnIdleTime = 5 * time.Minute

	pool, err := pgxpool.NewWithConfig(ctx, cfg)
	if err != nil {
		return nil, fmt.Errorf("create pgx pool: %w", err)
	}

	pingCtx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	if err := pool.Ping(pingCtx); err != nil {
		pool.Close()
		return nil, fmt.Errorf("ping postgres: %w", err)
	}

	// Ensure lightweight additive schema columns & triggers exist on startup.
	_, _ = pool.Exec(pingCtx, `
		ALTER TABLE wms.task_comments
		    ADD COLUMN IF NOT EXISTS parent_comment_id uuid REFERENCES wms.task_comments(comment_id) ON DELETE CASCADE
	`)
	_, _ = pool.Exec(pingCtx, `
		ALTER TABLE wms.tasks
		ALTER COLUMN project_id DROP NOT NULL;
	`)
	_, _ = pool.Exec(pingCtx, `
		CREATE OR REPLACE FUNCTION wms.fn_auto_employee_code()
		RETURNS trigger
		LANGUAGE plpgsql
		AS $$
		DECLARE
		    next_num integer;
		BEGIN
		    IF NEW.employee_code IS NULL OR btrim(NEW.employee_code) = '' THEN
		        PERFORM pg_advisory_xact_lock(hashtext('wms.employees.employee_code'));
		        SELECT COALESCE(
		            MAX(NULLIF(regexp_replace(employee_code, '[^0-9]', '', 'g'), '')::integer),
		            0
		        ) + 1
		        INTO next_num
		        FROM wms.employees;
		        NEW.employee_code := 'EMP-' || LPAD(next_num::text, 3, '0');
		    END IF;
		    RETURN NEW;
		END;
		$$;
	`)
	_, _ = pool.Exec(pingCtx, `
		DROP TRIGGER IF EXISTS trg_employees_auto_code ON wms.employees;
		CREATE TRIGGER trg_employees_auto_code
		    BEFORE INSERT ON wms.employees
		    FOR EACH ROW
		    EXECUTE FUNCTION wms.fn_auto_employee_code();
	`)
	_, _ = pool.Exec(pingCtx, `
		CREATE OR REPLACE FUNCTION wms.fn_auto_project_code()
		RETURNS trigger
		LANGUAGE plpgsql
		AS $$
		DECLARE
		    next_num integer;
		BEGIN
		    IF NEW.project_code IS NULL OR btrim(NEW.project_code) = '' THEN
		        PERFORM pg_advisory_xact_lock(hashtext('wms.projects.project_code'));
		        SELECT COALESCE(
		            MAX(substring(project_code FROM '^PRO-([0-9]+)$')::integer),
		            100
		        ) + 1
		        INTO next_num
		        FROM wms.projects
		        WHERE project_code ~ '^PRO-[0-9]+$';
		        NEW.project_code := 'PRO-' || next_num::text;
		    END IF;
		    RETURN NEW;
		END;
		$$;
	`)
	_, _ = pool.Exec(pingCtx, `
		DROP TRIGGER IF EXISTS trg_projects_auto_code ON wms.projects;
		CREATE TRIGGER trg_projects_auto_code
		    BEFORE INSERT ON wms.projects
		    FOR EACH ROW
		    EXECUTE FUNCTION wms.fn_auto_project_code();
	`)
	_, _ = pool.Exec(pingCtx, `
		CREATE OR REPLACE FUNCTION wms.fn_auto_task_code()
		RETURNS trigger
		LANGUAGE plpgsql
		AS $$
		DECLARE
		    next_num integer;
		BEGIN
		    IF NEW.task_code IS NULL OR btrim(NEW.task_code) = '' THEN
		        PERFORM pg_advisory_xact_lock(hashtext('wms.tasks.task_code'));
		        SELECT COALESCE(
		            MAX(substring(task_code FROM '^TASK-([0-9]+)$')::integer),
		            100
		        ) + 1
		        INTO next_num
		        FROM wms.tasks
		        WHERE task_code ~ '^TASK-[0-9]+$';
		        NEW.task_code := 'TASK-' || next_num::text;
		    END IF;
		    RETURN NEW;
		END;
		$$;
	`)
	_, _ = pool.Exec(pingCtx, `
		DROP TRIGGER IF EXISTS trg_tasks_auto_code ON wms.tasks;
		CREATE TRIGGER trg_tasks_auto_code
		    BEFORE INSERT ON wms.tasks
		    FOR EACH ROW
		    EXECUTE FUNCTION wms.fn_auto_task_code();
	`)
	_, _ = pool.Exec(pingCtx, `
		CREATE OR REPLACE FUNCTION wms.fn_auto_site_code()
		RETURNS trigger
		LANGUAGE plpgsql
		AS $$
		DECLARE
		    next_num integer;
		BEGIN
		    IF NEW.site_code IS NULL OR btrim(NEW.site_code) = '' THEN
		        PERFORM pg_advisory_xact_lock(hashtext('wms.sites.site_code'));
		        SELECT COALESCE(
		            MAX(substring(site_code FROM '^SITE-([0-9]+)$')::integer),
		            100
		        ) + 1
		        INTO next_num
		        FROM wms.sites
		        WHERE site_code ~ '^SITE-[0-9]+$';
		        NEW.site_code := 'SITE-' || next_num::text;
		    END IF;
		    RETURN NEW;
		END;
		$$;
	`)
	_, _ = pool.Exec(pingCtx, `
		DROP TRIGGER IF EXISTS trg_sites_auto_code ON wms.sites;
		CREATE TRIGGER trg_sites_auto_code
		    BEFORE INSERT ON wms.sites
		    FOR EACH ROW
		    EXECUTE FUNCTION wms.fn_auto_site_code();
	`)

	return pool, nil
}
