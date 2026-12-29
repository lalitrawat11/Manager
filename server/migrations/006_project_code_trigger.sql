-- Auto-generate next sequential project_code (PRO-101, PRO-102, ...)
-- whenever project_code is NULL or blank on INSERT.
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

DROP TRIGGER IF EXISTS trg_projects_auto_code ON wms.projects;
CREATE TRIGGER trg_projects_auto_code
    BEFORE INSERT ON wms.projects
    FOR EACH ROW
    EXECUTE FUNCTION wms.fn_auto_project_code();
