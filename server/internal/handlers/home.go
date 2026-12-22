package handlers

import (
	"net/http"

	"github.com/jackc/pgx/v5/pgxpool"

	"workops-server/internal/middleware"
)

type HomeHandler struct {
	DB *pgxpool.Pool
}

func (h *HomeHandler) Get(w http.ResponseWriter, r *http.Request) {
	claims, ok := middleware.GetClaims(r.Context())
	if !ok {
		WriteError(w, http.StatusUnauthorized, "unauthorized")
		return
	}
	ctx := r.Context()

	// 1. My tasks overdue or due today
	dueTasks := make([]map[string]any, 0)
	if claims.EmployeeID != "" {
		rows, err := h.DB.Query(ctx, `
			SELECT t.task_id::text, t.task_code, t.title, t.task_status, t.priority,
			       t.due_date::text, p.project_code, s.site_name
			FROM wms.tasks t
			JOIN wms.task_assignments ta ON ta.task_id = t.task_id
			JOIN wms.projects p ON p.project_id = t.project_id
			LEFT JOIN wms.sites s ON s.site_id = t.site_id
			WHERE ta.employee_id = $1::uuid
			  AND t.task_status NOT IN ('completed', 'cancelled')
			  AND t.due_date <= CURRENT_DATE
			ORDER BY t.due_date ASC
			LIMIT 20
		`, claims.EmployeeID)
		if err == nil {
			defer rows.Close()
			for rows.Next() {
				var id, code, title, status, priority, dueDate, projCode string
				var siteName *string
				if err := rows.Scan(&id, &code, &title, &status, &priority, &dueDate, &projCode, &siteName); err == nil {
					dueTasks = append(dueTasks, map[string]any{
						"task_id": id, "task_code": code, "title": title,
						"task_status": status, "priority": priority,
						"due_date": dueDate, "project_code": projCode, "site_name": siteName,
					})
				}
			}
		}
	}

	// 2. My upcoming site visits
	upcomingVisits := make([]map[string]any, 0)
	if claims.EmployeeID != "" {
		rows, err := h.DB.Query(ctx, `
			SELECT DISTINCT sv.visit_id::text, sv.site_id::text, s.site_name, p.project_code,
			       sv.visited_at, sv.purpose
			FROM wms.site_visits sv
			JOIN wms.sites s ON s.site_id = sv.site_id
			JOIN wms.projects p ON p.project_id = s.project_id
			LEFT JOIN wms.site_visit_visitors svv ON svv.visit_id = sv.visit_id
			LEFT JOIN wms.site_members sm ON sm.site_id = s.site_id
			WHERE sv.visited_at >= date_trunc('day', now())
			  AND (svv.employee_id = $1::uuid OR sm.employee_id = $1::uuid)
			ORDER BY sv.visited_at ASC
			LIMIT 15
		`, claims.EmployeeID)
		if err == nil {
			defer rows.Close()
			for rows.Next() {
				var vid, sid, sname, pcode, purpose string
				var visitedAt any
				if err := rows.Scan(&vid, &sid, &sname, &pcode, &visitedAt, &purpose); err == nil {
					upcomingVisits = append(upcomingVisits, map[string]any{
						"visit_id": vid, "site_id": sid, "site_name": sname,
						"project_code": pcode, "visited_at": visitedAt, "purpose": purpose,
					})
				}
			}
		}
	}

	// 3. Manager strip (overdue per project + visiting today)
	var managerStrip map[string]any
	if claims.HasRole("admin") || claims.HasRole("manager") {
		overduePerProj := make([]map[string]any, 0)
		pRows, err := h.DB.Query(ctx, `
			SELECT p.project_id::text, p.project_code, p.project_name, count(t.task_id) AS overdue_count
			FROM wms.projects p
			JOIN wms.tasks t ON t.project_id = p.project_id
			WHERE t.task_status NOT IN ('completed', 'cancelled')
			  AND t.due_date < CURRENT_DATE
			GROUP BY p.project_id, p.project_code, p.project_name
			ORDER BY overdue_count DESC
		`)
		if err == nil {
			defer pRows.Close()
			for pRows.Next() {
				var pid, code, name string
				var cnt int
				if err := pRows.Scan(&pid, &code, &name, &cnt); err == nil {
					overduePerProj = append(overduePerProj, map[string]any{
						"project_id": pid, "project_code": code, "project_name": name, "overdue_count": cnt,
					})
				}
			}
		}

		visitingToday := make([]map[string]any, 0)
		vRows, err := h.DB.Query(ctx, `
			SELECT sv.visit_id::text, sv.site_id::text, s.site_name, sv.visited_at, sv.purpose
			FROM wms.site_visits sv
			JOIN wms.sites s ON s.site_id = sv.site_id
			WHERE sv.visited_at >= date_trunc('day', now())
			  AND sv.visited_at < date_trunc('day', now()) + interval '1 day'
			ORDER BY sv.visited_at ASC
		`)
		if err == nil {
			defer vRows.Close()
			for vRows.Next() {
				var vid, sid, sname, purpose string
				var visitedAt any
				if err := vRows.Scan(&vid, &sid, &sname, &visitedAt, &purpose); err == nil {
					visitingToday = append(visitingToday, map[string]any{
						"visit_id": vid, "site_id": sid, "site_name": sname,
						"visited_at": visitedAt, "purpose": purpose,
					})
				}
			}
		}

		managerStrip = map[string]any{
			"overdue_per_project": overduePerProj,
			"visiting_today":      visitingToday,
		}
	}

	WriteJSON(w, http.StatusOK, map[string]any{
		"due_tasks":       dueTasks,
		"upcoming_visits": upcomingVisits,
		"manager_strip":   managerStrip,
	})
}
