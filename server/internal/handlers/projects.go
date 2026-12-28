package handlers

import (
	"net/http"
	"strings"

	"github.com/go-chi/chi/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"workops-server/internal/middleware"
	"workops-server/internal/models"
)

type ProjectHandler struct {
	DB *pgxpool.Pool
}

func (h *ProjectHandler) List(w http.ResponseWriter, r *http.Request) {
	status := strings.TrimSpace(r.URL.Query().Get("status"))
	q := strings.TrimSpace(r.URL.Query().Get("q"))

	rows, err := h.DB.Query(r.Context(), `
		SELECT p.project_id::text,
		       p.project_code,
		       p.project_name,
		       p.description,
		       p.start_date::text,
		       p.end_date::text,
		       p.project_status,
		       p.created_by::text,
		       p.created_at,
		       p.updated_at,
		       (SELECT count(*) FROM wms.project_members pm WHERE pm.project_id = p.project_id),
		       (SELECT count(*) FROM wms.sites s WHERE s.project_id = p.project_id),
		       (SELECT count(*) FROM wms.tasks t WHERE t.project_id = p.project_id),
		       (SELECT count(*) FROM wms.tasks t WHERE t.project_id = p.project_id AND t.task_status = 'completed')
		FROM wms.projects p
		WHERE ($1 = '' OR p.project_status = $1)
		  AND ($2 = '' OR p.project_name ILIKE '%' || $2 || '%' OR p.project_code ILIKE '%' || $2 || '%')
		ORDER BY p.created_at DESC
	`, status, q)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to list projects")
		return
	}
	defer rows.Close()

	list := make([]models.Project, 0)
	byID := make(map[string]int)
	for rows.Next() {
		var p models.Project
		if err := rows.Scan(
			&p.ProjectID, &p.ProjectCode, &p.ProjectName, &p.Description,
			&p.StartDate, &p.EndDate, &p.ProjectStatus, &p.CreatedBy,
			&p.CreatedAt, &p.UpdatedAt,
			&p.MemberCount, &p.SiteCount, &p.TaskCount, &p.DoneTaskCount,
		); err != nil {
			WriteError(w, http.StatusInternalServerError, "failed to scan project")
			return
		}
		p.Members = make([]models.Employee, 0)
		byID[p.ProjectID] = len(list)
		list = append(list, p)
	}

	if len(list) > 0 {
		if mRows, err := h.DB.Query(r.Context(), `
			SELECT pm.project_id::text, e.employee_id::text, e.employee_code,
			       e.first_name, e.last_name, e.email, e.phone,
			       e.designation, e.department_id::text, e.employment_status, e.is_active
			FROM wms.project_members pm
			JOIN wms.employees e ON e.employee_id = pm.employee_id
			ORDER BY pm.joined_at ASC
		`); err == nil {
			defer mRows.Close()
			for mRows.Next() {
				var pid string
				var e models.Employee
				if err := mRows.Scan(
					&pid, &e.EmployeeID, &e.EmployeeCode, &e.FirstName, &e.LastName,
					&e.Email, &e.Phone, &e.Designation, &e.DepartmentID,
					&e.EmploymentStatus, &e.IsActive,
				); err == nil {
					if idx, ok := byID[pid]; ok {
						list[idx].Members = append(list[idx].Members, e)
					}
				}
			}
		}
	}

	WriteJSON(w, http.StatusOK, map[string]any{"projects": list})
}

type createProjectRequest struct {
	ProjectCode   string            `json:"project_code"`
	ProjectName   string            `json:"project_name"`
	Description   *string           `json:"description"`
	StartDate     *string           `json:"start_date"`
	EndDate       *string           `json:"end_date"`
	ProjectStatus string            `json:"project_status"`
	MemberIDs     []string          `json:"member_ids"`
	MemberRoles   map[string]string `json:"member_roles"`
}

func (h *ProjectHandler) Create(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	var req createProjectRequest
	if err := DecodeJSON(r, &req); err != nil {
		WriteError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}

	req.ProjectCode = strings.ToUpper(strings.TrimSpace(req.ProjectCode))
	req.ProjectName = strings.TrimSpace(req.ProjectName)
	if req.ProjectCode == "" || req.ProjectName == "" {
		WriteError(w, http.StatusBadRequest, "project_code and project_name are required")
		return
	}
	if req.ProjectStatus == "" {
		req.ProjectStatus = "planned"
	}

	tx, err := h.DB.Begin(r.Context())
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to start transaction")
		return
	}
	defer tx.Rollback(r.Context())

	var p models.Project
	err = tx.QueryRow(r.Context(), `
		INSERT INTO wms.projects (project_code, project_name, description, start_date, end_date, project_status, created_by)
		VALUES ($1, $2, $3, NULLIF($4::text, '')::date, NULLIF($5::text, '')::date, $6, $7::uuid)
		RETURNING project_id::text, project_code, project_name, description,
		          start_date::text, end_date::text, project_status, created_by::text, created_at, updated_at
	`, req.ProjectCode, req.ProjectName, req.Description, deref(req.StartDate), deref(req.EndDate), req.ProjectStatus, claims.UserID).Scan(
		&p.ProjectID, &p.ProjectCode, &p.ProjectName, &p.Description,
		&p.StartDate, &p.EndDate, &p.ProjectStatus, &p.CreatedBy, &p.CreatedAt, &p.UpdatedAt,
	)
	if err != nil {
		WriteError(w, http.StatusBadRequest, "failed to create project: "+err.Error())
		return
	}

	for _, eid := range req.MemberIDs {
		role := strings.TrimSpace(req.MemberRoles[eid])
		_, err := tx.Exec(r.Context(), `
			INSERT INTO wms.project_members (project_id, employee_id, project_role)
			VALUES ($1::uuid, $2::uuid, NULLIF($3::text, ''))
			ON CONFLICT DO NOTHING
		`, p.ProjectID, eid, role)
		if err != nil {
			WriteError(w, http.StatusBadRequest, "invalid member_id: "+eid)
			return
		}
	}

	if err := tx.Commit(r.Context()); err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to commit project")
		return
	}

	LogAudit(r.Context(), h.DB, claims.UserID, "project.create", "project", p.ProjectID, nil, map[string]any{
		"project_code": p.ProjectCode, "project_name": p.ProjectName,
	})
	WriteJSON(w, http.StatusCreated, p)
}

func (h *ProjectHandler) ToggleMember(w http.ResponseWriter, r *http.Request) {
	projectID := chi.URLParam(r, "projectId")
	var req struct {
		EmployeeID  string  `json:"employee_id"`
		ProjectRole *string `json:"project_role"`
		Remove      bool    `json:"remove"`
	}
	if err := DecodeJSON(r, &req); err != nil || req.EmployeeID == "" {
		WriteError(w, http.StatusBadRequest, "employee_id is required")
		return
	}

	if req.Remove {
		_, err := h.DB.Exec(r.Context(), `
			DELETE FROM wms.project_members WHERE project_id = $1::uuid AND employee_id = $2::uuid
		`, projectID, req.EmployeeID)
		if err != nil {
			WriteError(w, http.StatusBadRequest, "failed to remove member")
			return
		}
	} else {
		_, err := h.DB.Exec(r.Context(), `
			INSERT INTO wms.project_members (project_id, employee_id, project_role)
			VALUES ($1::uuid, $2::uuid, $3)
			ON CONFLICT (project_id, employee_id) DO UPDATE SET project_role = EXCLUDED.project_role
		`, projectID, req.EmployeeID, req.ProjectRole)
		if err != nil {
			WriteError(w, http.StatusBadRequest, "failed to add member")
			return
		}
	}

	WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func (h *ProjectHandler) Patch(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	projectID := chi.URLParam(r, "projectId")

	var req struct {
		ProjectName   *string `json:"project_name"`
		Description   *string `json:"description"`
		StartDate     *string `json:"start_date"`
		EndDate       *string `json:"end_date"`
		ProjectStatus *string `json:"project_status"`
	}
	if err := DecodeJSON(r, &req); err != nil {
		WriteError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}

	var p models.Project
	err := h.DB.QueryRow(r.Context(), `
		UPDATE wms.projects
		SET project_name   = COALESCE(NULLIF(trim($2::text), ''), project_name),
		    description    = COALESCE($3, description),
		    start_date     = CASE WHEN $4::text IS NULL THEN start_date ELSE NULLIF($4::text, '')::date END,
		    end_date       = CASE WHEN $5::text IS NULL THEN end_date ELSE NULLIF($5::text, '')::date END,
		    project_status = COALESCE(NULLIF(trim($6::text), ''), project_status),
		    updated_at     = now()
		WHERE project_id = $1::uuid
		RETURNING project_id::text, project_code, project_name, description,
		          start_date::text, end_date::text, project_status, created_by::text, created_at, updated_at
	`, projectID, req.ProjectName, req.Description, req.StartDate, req.EndDate, req.ProjectStatus).Scan(
		&p.ProjectID, &p.ProjectCode, &p.ProjectName, &p.Description,
		&p.StartDate, &p.EndDate, &p.ProjectStatus, &p.CreatedBy, &p.CreatedAt, &p.UpdatedAt,
	)
	if err != nil {
		WriteError(w, http.StatusBadRequest, "failed to update project: "+err.Error())
		return
	}

	LogAudit(r.Context(), h.DB, claims.UserID, "project.update", "project", p.ProjectID, nil, req)
	WriteJSON(w, http.StatusOK, p)
}

func deref(s *string) string {
	if s == nil {
		return ""
	}
	return strings.TrimSpace(*s)
}
