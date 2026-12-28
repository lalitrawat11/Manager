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
		        SELECT GREATEST(
		            COALESCE(
		                MAX(NULLIF(regexp_replace(project_code, '[^0-9]', '', 'g'), '')::integer),
		                100
		            ) + 1,
		            101
		        )
		        INTO next_num
		        FROM wms.projects;
		        NEW.project_code := next_num::text;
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

	return pool, nil
}
