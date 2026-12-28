-- Auto-generate next sequential employee_code (e.g., EMP-005 -> EMP-006)
-- whenever employee_code is NULL or blank on INSERT.
CREATE OR REPLACE FUNCTION wms.fn_auto_employee_code()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    next_num integer;
BEGIN
    IF NEW.employee_code IS NULL OR btrim(NEW.employee_code) = '' THEN
        -- Serialize concurrent inserts within this transaction to prevent code collisions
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

DROP TRIGGER IF EXISTS trg_employees_auto_code ON wms.employees;
CREATE TRIGGER trg_employees_auto_code
    BEFORE INSERT ON wms.employees
    FOR EACH ROW
    EXECUTE FUNCTION wms.fn_auto_employee_code();
