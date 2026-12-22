package handlers

import (
	"net/http"
	"strings"

	"github.com/jackc/pgx/v5/pgxpool"
)

type SearchHandler struct {
	DB *pgxpool.Pool
}

// Search performs dynamic pattern matching across projects, sites, tasks, and employees.
// Supports `*` wildcards translated safely to SQL ILIKE `%`.
func (h *SearchHandler) Search(w http.ResponseWriter, r *http.Request) {
	q := strings.TrimSpace(r.URL.Query().Get("q"))
	if q == "" {
		WriteJSON(w, http.StatusOK, map[string]any{
			"projects":  []any{},
			"sites":     []any{},
			"tasks":     []any{},
			"employees": []any{},
		})
		return
	}

	pattern := "%" + strings.ReplaceAll(q, "*", "%") + "%"
	ctx := r.Context()

	projects := make([]map[string]any, 0)
	if rows, err := h.DB.Query(ctx, `
		SELECT project_id::text, project_code, project_name, project_status
		FROM wms.projects
		WHERE project_code ILIKE $1 OR project_name ILIKE $1 OR COALESCE(description, '') ILIKE $1
		LIMIT 6
	`, pattern); err == nil {
		defer rows.Close()
		for rows.Next() {
			var id, code, name, status string
			if err := rows.Scan(&id, &code, &name, &status); err == nil {
				projects = append(projects, map[string]any{
					"project_id": id, "project_code": code, "project_name": name, "project_status": status,
				})
			}
		}
	}

	sites := make([]map[string]any, 0)
	if rows, err := h.DB.Query(ctx, `
		SELECT s.site_id::text, s.site_code, s.site_name, p.project_code, s.address
		FROM wms.sites s
		JOIN wms.projects p ON p.project_id = s.project_id
		WHERE s.site_code ILIKE $1 OR s.site_name ILIKE $1 OR COALESCE(s.address, '') ILIKE $1 OR COALESCE(s.client_name, '') ILIKE $1
		LIMIT 6
	`, pattern); err == nil {
		defer rows.Close()
		for rows.Next() {
			var id, code, name, pcode string
			var addr *string
			if err := rows.Scan(&id, &code, &name, &pcode, &addr); err == nil {
				sites = append(sites, map[string]any{
					"site_id": id, "site_code": code, "site_name": name, "project_code": pcode, "address": addr,
				})
			}
		}
	}

	tasks := make([]map[string]any, 0)
	if rows, err := h.DB.Query(ctx, `
		SELECT t.task_id::text, t.task_code, t.title, t.task_status, p.project_code
		FROM wms.tasks t
		JOIN wms.projects p ON p.project_id = t.project_id
		WHERE t.task_code ILIKE $1 OR t.title ILIKE $1 OR COALESCE(t.description, '') ILIKE $1
		LIMIT 10
	`, pattern); err == nil {
		defer rows.Close()
		for rows.Next() {
			var id, code, title, status, pcode string
			if err := rows.Scan(&id, &code, &title, &status, &pcode); err == nil {
				tasks = append(tasks, map[string]any{
					"task_id": id, "task_code": code, "title": title, "task_status": status, "project_code": pcode,
				})
			}
		}
	}

	employees := make([]map[string]any, 0)
	if rows, err := h.DB.Query(ctx, `
		SELECT employee_id::text, employee_code, trim(concat(first_name, ' ', last_name)), designation
		FROM wms.employees
		WHERE is_active = true
		  AND (first_name ILIKE $1 OR COALESCE(last_name, '') ILIKE $1 OR employee_code ILIKE $1 OR COALESCE(designation, '') ILIKE $1)
		LIMIT 6
	`, pattern); err == nil {
		defer rows.Close()
		for rows.Next() {
			var id, code, name string
			var role *string
			if err := rows.Scan(&id, &code, &name, &role); err == nil {
				employees = append(employees, map[string]any{
					"employee_id": id, "employee_code": code, "full_name": name, "designation": role,
				})
			}
		}
	}

	WriteJSON(w, http.StatusOK, map[string]any{
		"projects":  projects,
		"sites":     sites,
		"tasks":     tasks,
		"employees": employees,
	})
}
