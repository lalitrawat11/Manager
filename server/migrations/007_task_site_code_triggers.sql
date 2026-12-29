-- Auto-generate sequential TASK-101+ and SITE-101+ codes on INSERT when blank.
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

DROP TRIGGER IF EXISTS trg_tasks_auto_code ON wms.tasks;
CREATE TRIGGER trg_tasks_auto_code
    BEFORE INSERT ON wms.tasks
    FOR EACH ROW
    EXECUTE FUNCTION wms.fn_auto_task_code();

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

DROP TRIGGER IF EXISTS trg_sites_auto_code ON wms.sites;
CREATE TRIGGER trg_sites_auto_code
    BEFORE INSERT ON wms.sites
    FOR EACH ROW
    EXECUTE FUNCTION wms.fn_auto_site_code();
