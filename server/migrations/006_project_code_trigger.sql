-- Auto-generate next sequential project_code (last numeric code + 1, starting at 101)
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

DROP TRIGGER IF EXISTS trg_projects_auto_code ON wms.projects;
CREATE TRIGGER trg_projects_auto_code
    BEFORE INSERT ON wms.projects
    FOR EACH ROW
    EXECUTE FUNCTION wms.fn_auto_project_code();
