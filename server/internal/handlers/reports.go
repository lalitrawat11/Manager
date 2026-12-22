package handlers

import (
	"net/http"
	"strconv"

	"github.com/jackc/pgx/v5/pgxpool"
)

type ReportHandler struct {
	DB *pgxpool.Pool
}

func parseDays(r *http.Request) int {
	raw := r.URL.Query().Get("days")
	if raw == "" {
		return 30
	}
	if n, err := strconv.Atoi(raw); err == nil && n > 0 && n <= 3650 {
		return n
	}
	return 30
}

func (h *ReportHandler) Overview(w http.ResponseWriter, r *http.Request) {
	days := parseDays(r)
	ctx := r.Context()

	var openCount, overdueCount, completedCount, visitsCount int
	_ = h.DB.QueryRow(ctx, `
		SELECT
			count(*) FILTER (WHERE task_status NOT IN ('completed', 'cancelled')),
			count(*) FILTER (WHERE task_status NOT IN ('completed', 'cancelled') AND due_date < CURRENT_DATE),
			count(*) FILTER (WHERE task_status = 'completed' AND completed_at >= now() - make_interval(days => $1))
		FROM wms.tasks
	`, days).Scan(&openCount, &overdueCount, &completedCount)

	_ = h.DB.QueryRow(ctx, `
		SELECT count(*) FROM wms.site_visits
		WHERE visited_at <= now() AND visited_at >= now() - make_interval(days => $1)
	`, days).Scan(&visitsCount)

	WriteJSON(w, http.StatusOK, map[string]any{
		"days":            days,
		"open_tasks":      openCount,
		"overdue_tasks":   overdueCount,
		"completed_tasks": completedCount,
		"visits_made":     visitsCount,
	})
}

func (h *ReportHandler) Workload(w http.ResponseWriter, r *http.Request) {
	days := parseDays(r)
	rows, err := h.DB.Query(r.Context(), `
		SELECT e.employee_id::text,
		       trim(concat(e.first_name, ' ', e.last_name)) AS full_name,
		       COALESCE(e.designation, ''),
		       count(t.task_id) FILTER (WHERE t.task_status NOT IN ('completed', 'cancelled')) AS open_tasks,
		       count(t.task_id) FILTER (WHERE t.task_status NOT IN ('completed', 'cancelled') AND t.due_date < CURRENT_DATE) AS overdue_tasks,
		       count(t.task_id) FILTER (WHERE t.task_status = 'completed' AND t.completed_at >= now() - make_interval(days => $1)) AS completed_tasks,
		       COALESCE(sum(t.elapsed_minutes), 0) AS total_minutes
		FROM wms.employees e
		LEFT JOIN wms.task_assignments ta ON ta.employee_id = e.employee_id
		LEFT JOIN wms.tasks t ON t.task_id = ta.task_id
		WHERE e.is_active = true
		GROUP BY e.employee_id, e.first_name, e.last_name, e.designation
		ORDER BY open_tasks DESC, full_name ASC
	`, days)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to load workload report")
		return
	}
	defer rows.Close()

	items := make([]map[string]any, 0)
	for rows.Next() {
		var id, name, role string
		var open, overdue, done, mins int
		if err := rows.Scan(&id, &name, &role, &open, &overdue, &done, &mins); err == nil {
			items = append(items, map[string]any{
				"employee_id": id, "full_name": name, "designation": role,
				"open_tasks": open, "overdue_tasks": overdue,
				"completed_tasks": done, "total_minutes": mins,
			})
		}
	}
	WriteJSON(w, http.StatusOK, map[string]any{"days": days, "workload": items})
}

func (h *ReportHandler) Projects(w http.ResponseWriter, r *http.Request) {
	rows, err := h.DB.Query(r.Context(), `
		SELECT p.project_id::text, p.project_code, p.project_name, p.project_status,
		       count(t.task_id) AS total_tasks,
		       count(t.task_id) FILTER (WHERE t.task_status NOT IN ('completed', 'cancelled')) AS open_tasks,
		       count(t.task_id) FILTER (WHERE t.task_status NOT IN ('completed', 'cancelled') AND t.due_date < CURRENT_DATE) AS overdue_tasks,
		       count(t.task_id) FILTER (WHERE t.task_status = 'completed') AS done_tasks,
		       COALESCE(sum(t.elapsed_minutes), 0) AS total_minutes
		FROM wms.projects p
		LEFT JOIN wms.tasks t ON t.project_id = p.project_id
		GROUP BY p.project_id, p.project_code, p.project_name, p.project_status
		ORDER BY overdue_tasks DESC, p.project_name ASC
	`)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to load projects report")
		return
	}
	defer rows.Close()

	items := make([]map[string]any, 0)
	for rows.Next() {
		var id, code, name, status string
		var total, open, overdue, done, mins int
		if err := rows.Scan(&id, &code, &name, &status, &total, &open, &overdue, &done, &mins); err == nil {
			items = append(items, map[string]any{
				"project_id": id, "project_code": code, "project_name": name, "project_status": status,
				"total_tasks": total, "open_tasks": open, "overdue_tasks": overdue,
				"done_tasks": done, "total_minutes": mins,
			})
		}
	}
	WriteJSON(w, http.StatusOK, map[string]any{"projects": items})
}

func (h *ReportHandler) SiteVisits(w http.ResponseWriter, r *http.Request) {
	days := parseDays(r)
	rows, err := h.DB.Query(r.Context(), `
		SELECT s.site_id::text, s.site_name, p.project_code,
		       count(sv.visit_id) FILTER (WHERE sv.visited_at <= now() AND sv.visited_at >= now() - make_interval(days => $1)) AS visits_in_period,
		       max(sv.visited_at) FILTER (WHERE sv.visited_at <= now()) AS last_visited_at
		FROM wms.sites s
		JOIN wms.projects p ON p.project_id = s.project_id
		LEFT JOIN wms.site_visits sv ON sv.site_id = s.site_id
		GROUP BY s.site_id, s.site_name, p.project_code
		ORDER BY visits_in_period DESC, s.site_name ASC
	`, days)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to load site visits report")
		return
	}
	defer rows.Close()

	items := make([]map[string]any, 0)
	for rows.Next() {
		var id, name, pcode string
		var cnt int
		var lastAt any
		if err := rows.Scan(&id, &name, &pcode, &cnt, &lastAt); err == nil {
			items = append(items, map[string]any{
				"site_id": id, "site_name": name, "project_code": pcode,
				"visits_in_period": cnt, "last_visited_at": lastAt,
			})
		}
	}
	WriteJSON(w, http.StatusOK, map[string]any{"days": days, "sites": items})
}
