# WorkOps Go Backend (`apps/server`)

Standalone Go (`chi` + `pgx/v5`) REST API built directly on top of the `wms` PostgreSQL 18 schema, completely decoupled from the Flutter client (`apps/client`).

## Quick Start

1. **Apply PostgreSQL migrations** (in order):
   ```powershell
   # 1. Base schema (your schema_backup.sql)
   psql -U postgres -d workops -f C:\Users\lalit.rawat\Desktop\schema_backup.sql

   # 2. Additive UI-alignment migration (site_visits, task_time_logs, comment attachments, in_review, sessions)
   psql -U postgres -d workops -f migrations\002_ui_alignment.sql

   # 3. Roles, permissions, default department & employees
   psql -U postgres -d workops -f migrations\003_seed.sql
   ```

2. **Configure environment**:
   ```powershell
   Copy-Item .env.example .env
   # Edit .env with your PostgreSQL DATABASE_URL and a strong JWT_SECRET
   ```

3. **Download dependencies & run**:
   ```powershell
   go mod tidy
   go run .\cmd\api
   ```

4. **Verify health**:
   ```powershell
   Invoke-RestMethod http://localhost:8080/health
   ```
