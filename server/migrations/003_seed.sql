-- 003_seed.sql
-- Idempotent seed data for system roles, permissions, default department,
-- and initial dev users (password for all dev users: "Admin@123" — bcrypt cost 10).
-- Replace password_hash or change passwords immediately in production.

INSERT INTO wms.roles (role_name, description, is_system_role)
VALUES
    ('admin', 'Full system administration and configuration access', true),
    ('manager', 'Manage projects, sites, visits, tasks, and team workload', true),
    ('employee', 'Work on assigned tasks, log time, post comments, and log site visits', true)
ON CONFLICT (role_name) DO NOTHING;

INSERT INTO wms.permissions (permission_key, module_name, description)
VALUES
    ('projects.read', 'projects', 'View projects'),
    ('projects.write', 'projects', 'Create and update projects and members'),
    ('sites.read', 'sites', 'View sites and visits'),
    ('sites.write', 'sites', 'Create and update sites, members, and visits'),
    ('tasks.read', 'tasks', 'View tasks'),
    ('tasks.write', 'tasks', 'Create, update, comment, and log time on tasks'),
    ('reports.read', 'reports', 'View overview, workload, project, and site visit reports'),
    ('users.manage', 'users', 'Manage employees, users, and roles')
ON CONFLICT (permission_key) DO NOTHING;

-- Admin gets all permissions
INSERT INTO wms.role_permissions (role_id, permission_id)
SELECT r.role_id, p.permission_id
FROM wms.roles r
CROSS JOIN wms.permissions p
WHERE r.role_name = 'admin'
ON CONFLICT DO NOTHING;

-- Manager gets everything except users.manage
INSERT INTO wms.role_permissions (role_id, permission_id)
SELECT r.role_id, p.permission_id
FROM wms.roles r
JOIN wms.permissions p ON p.permission_key <> 'users.manage'
WHERE r.role_name = 'manager'
ON CONFLICT DO NOTHING;

-- Employee gets read + tasks.write + sites.read
INSERT INTO wms.role_permissions (role_id, permission_id)
SELECT r.role_id, p.permission_id
FROM wms.roles r
JOIN wms.permissions p ON p.permission_key IN ('projects.read', 'sites.read', 'tasks.read', 'tasks.write', 'reports.read')
WHERE r.role_name = 'employee'
ON CONFLICT DO NOTHING;

INSERT INTO wms.departments (department_name, description)
VALUES
    ('Operations', 'Field and site operations'),
    ('Engineering', 'Software and telemetry engineering')
ON CONFLICT (department_name) DO NOTHING;

-- Default employees
INSERT INTO wms.employees (employee_code, first_name, last_name, email, designation, department_id)
SELECT 'EMP-001', 'Lalit', 'Rawat', 'lalit@workops.local', 'Senior Admin', d.department_id
FROM wms.departments d WHERE d.department_name = 'Operations'
ON CONFLICT (employee_code) DO NOTHING;

INSERT INTO wms.employees (employee_code, first_name, last_name, email, designation, department_id)
SELECT 'EMP-002', 'Priya', 'Verma', 'priya@workops.local', 'Project Manager', d.department_id
FROM wms.departments d WHERE d.department_name = 'Operations'
ON CONFLICT (employee_code) DO NOTHING;

INSERT INTO wms.employees (employee_code, first_name, last_name, email, designation, department_id)
SELECT 'EMP-003', 'Aarav', 'Sharma', 'aarav@workops.local', 'Backend Engineer', d.department_id
FROM wms.departments d WHERE d.department_name = 'Engineering'
ON CONFLICT (employee_code) DO NOTHING;

INSERT INTO wms.employees (employee_code, first_name, last_name, email, designation, department_id)
SELECT 'EMP-004', 'Rohan', 'Mehta', 'rohan@workops.local', 'Field Engineer', d.department_id
FROM wms.departments d WHERE d.department_name = 'Operations'
ON CONFLICT (employee_code) DO NOTHING;

INSERT INTO wms.employees (employee_code, first_name, last_name, email, designation, department_id)
SELECT 'EMP-005', 'Neha', 'Kapoor', 'neha@workops.local', 'QA Engineer', d.department_id
FROM wms.departments d WHERE d.department_name = 'Engineering'
ON CONFLICT (employee_code) DO NOTHING;
