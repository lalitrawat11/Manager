package handlers

import (
	"net/http"
	"strings"

	"github.com/go-chi/chi/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"workops-server/internal/middleware"
	"workops-server/internal/models"
)

type AdminHandler struct {
	DB *pgxpool.Pool
}

func (h *AdminHandler) ListDepartments(w http.ResponseWriter, r *http.Request) {
	rows, err := h.DB.Query(r.Context(), `
		SELECT d.department_id::text, d.department_name, d.description, d.is_active,
		       (SELECT count(*) FROM wms.employees e WHERE e.department_id = d.department_id AND e.is_active = true)
		FROM wms.departments d
		ORDER BY d.department_name ASC
	`)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to list departments")
		return
	}
	defer rows.Close()

	list := make([]map[string]any, 0)
	for rows.Next() {
		var id, name string
		var desc *string
		var active bool
		var empCount int
		if err := rows.Scan(&id, &name, &desc, &active, &empCount); err == nil {
			list = append(list, map[string]any{
				"department_id":   id,
				"department_name": name,
				"description":     desc,
				"is_active":       active,
				"employee_count":  empCount,
			})
		}
	}
	WriteJSON(w, http.StatusOK, map[string]any{"departments": list})
}

func (h *AdminHandler) CreateDepartment(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	var req struct {
		DepartmentName string  `json:"department_name"`
		Description    *string `json:"description"`
	}
	if err := DecodeJSON(r, &req); err != nil {
		WriteError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}
	req.DepartmentName = strings.TrimSpace(req.DepartmentName)
	if req.DepartmentName == "" {
		WriteError(w, http.StatusBadRequest, "department_name is required")
		return
	}

	var id string
	err := h.DB.QueryRow(r.Context(), `
		INSERT INTO wms.departments (department_name, description)
		VALUES ($1, $2)
		RETURNING department_id::text
	`, req.DepartmentName, req.Description).Scan(&id)
	if err != nil {
		WriteError(w, http.StatusConflict, "department already exists or invalid")
		return
	}

	LogAudit(r.Context(), h.DB, claims.UserID, "department.create", "department", id, nil, req)
	WriteJSON(w, http.StatusCreated, map[string]any{
		"department_id":   id,
		"department_name": req.DepartmentName,
		"description":     req.Description,
	})
}

func (h *AdminHandler) CreateEmployee(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	var req struct {
		EmployeeCode string  `json:"employee_code"`
		FirstName    string  `json:"first_name"`
		LastName     *string `json:"last_name"`
		Email        *string `json:"email"`
		Phone        *string `json:"phone"`
		Designation  *string `json:"designation"`
		DepartmentID *string `json:"department_id"`
	}
	if err := DecodeJSON(r, &req); err != nil {
		WriteError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}
	req.EmployeeCode = strings.ToUpper(strings.TrimSpace(req.EmployeeCode))
	req.FirstName = strings.TrimSpace(req.FirstName)
	if req.FirstName == "" {
		WriteError(w, http.StatusBadRequest, "first_name is required")
		return
	}
	if p := deref(req.Phone); p != "" && !isTenDigitPhone(p) {
		WriteError(w, http.StatusBadRequest, "phone must be exactly 10 digits")
		return
	}

	var e models.Employee
	err := h.DB.QueryRow(r.Context(), `
		INSERT INTO wms.employees (employee_code, first_name, last_name, email, phone, designation, department_id)
		VALUES (NULLIF($1::text, ''), $2, $3, NULLIF($4::text, ''), NULLIF($5::text, ''), $6, NULLIF($7::text, '')::uuid)
		RETURNING employee_id::text, employee_code, first_name, last_name, email, phone,
		          designation, department_id::text, employment_status, is_active
	`, req.EmployeeCode, req.FirstName, req.LastName, deref(req.Email), deref(req.Phone), req.Designation, deref(req.DepartmentID)).Scan(
		&e.EmployeeID, &e.EmployeeCode, &e.FirstName, &e.LastName, &e.Email,
		&e.Phone, &e.Designation, &e.DepartmentID, &e.EmploymentStatus, &e.IsActive,
	)
	if err != nil {
		WriteError(w, http.StatusConflict, "failed to create employee: "+err.Error())
		return
	}

	LogAudit(r.Context(), h.DB, claims.UserID, "employee.create", "employee", e.EmployeeID, nil, e)
	WriteJSON(w, http.StatusCreated, e)
}

func (h *AdminHandler) UpdateEmployee(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	employeeID := chi.URLParam(r, "employeeId")

	var req struct {
		FirstName    *string `json:"first_name"`
		LastName     *string `json:"last_name"`
		Email        *string `json:"email"`
		Phone        *string `json:"phone"`
		Designation  *string `json:"designation"`
		DepartmentID *string `json:"department_id"`
		IsActive     *bool   `json:"is_active"`
	}
	if err := DecodeJSON(r, &req); err != nil {
		WriteError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}
	if p := deref(req.Phone); p != "" && !isTenDigitPhone(p) {
		WriteError(w, http.StatusBadRequest, "phone must be exactly 10 digits")
		return
	}

	var e models.Employee
	err := h.DB.QueryRow(r.Context(), `
		UPDATE wms.employees
		SET first_name    = COALESCE(NULLIF(trim($2::text), ''), first_name),
		    last_name     = COALESCE($3, last_name),
		    email         = COALESCE(NULLIF(trim($4::text), ''), email),
		    phone         = COALESCE($5, phone),
		    designation   = COALESCE($6, designation),
		    department_id = CASE WHEN $7::text IS NULL THEN department_id ELSE NULLIF($7::text, '')::uuid END,
		    is_active     = COALESCE($8, is_active),
		    updated_at    = now()
		WHERE employee_id = $1::uuid
		RETURNING employee_id::text, employee_code, first_name, last_name, email, phone,
		          designation, department_id::text, employment_status, is_active
	`, employeeID, req.FirstName, req.LastName, req.Email, req.Phone, req.Designation, req.DepartmentID, req.IsActive).Scan(
		&e.EmployeeID, &e.EmployeeCode, &e.FirstName, &e.LastName, &e.Email,
		&e.Phone, &e.Designation, &e.DepartmentID, &e.EmploymentStatus, &e.IsActive,
	)
	if err != nil {
		WriteError(w, http.StatusBadRequest, "failed to update employee: "+err.Error())
		return
	}

	LogAudit(r.Context(), h.DB, claims.UserID, "employee.update", "employee", e.EmployeeID, nil, e)
	WriteJSON(w, http.StatusOK, e)
}

func (h *AdminHandler) UpdateUser(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	userID := chi.URLParam(r, "userId")

	var req struct {
		IsActive *bool   `json:"is_active"`
		Role     *string `json:"role"`
	}
	if err := DecodeJSON(r, &req); err != nil {
		WriteError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}

	tx, err := h.DB.Begin(r.Context())
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to start transaction")
		return
	}
	defer tx.Rollback(r.Context())

	if req.IsActive != nil {
		tag, err := tx.Exec(r.Context(), `
			UPDATE wms.users SET is_active = $2, updated_at = now() WHERE user_id = $1::uuid
		`, userID, *req.IsActive)
		if err != nil || tag.RowsAffected() == 0 {
			WriteError(w, http.StatusNotFound, "user not found")
			return
		}
		if !*req.IsActive {
			_, _ = tx.Exec(r.Context(), `
				UPDATE wms.user_sessions SET revoked_at = now()
				WHERE user_id = $1::uuid AND revoked_at IS NULL
			`, userID)
		}
	}

	if req.Role != nil && strings.TrimSpace(*req.Role) != "" {
		roleName := strings.ToLower(strings.TrimSpace(*req.Role))
		var roleID string
		if err := tx.QueryRow(r.Context(), `
			SELECT role_id::text FROM wms.roles WHERE lower(role_name) = $1
		`, roleName).Scan(&roleID); err != nil {
			WriteError(w, http.StatusBadRequest, "unknown role: "+roleName)
			return
		}
		_, _ = tx.Exec(r.Context(), `DELETE FROM wms.user_roles WHERE user_id = $1::uuid`, userID)
		if _, err := tx.Exec(r.Context(), `
			INSERT INTO wms.user_roles (user_id, role_id) VALUES ($1::uuid, $2::uuid)
		`, userID, roleID); err != nil {
			WriteError(w, http.StatusInternalServerError, "failed to assign role")
			return
		}
	}

	if err := tx.Commit(r.Context()); err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to commit user update")
		return
	}

	LogAudit(r.Context(), h.DB, claims.UserID, "user.update", "user", userID, nil, req)
	WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func isTenDigitPhone(s string) bool {
	if len(s) != 10 {
		return false
	}
	for i := 0; i < 10; i++ {
		if s[i] < '0' || s[i] > '9' {
			return false
		}
	}
	return true
}

func (h *AdminHandler) ListUsers(w http.ResponseWriter, r *http.Request) {
	rows, err := h.DB.Query(r.Context(), `
		SELECT u.user_id::text, u.employee_id::text, u.username, u.email, u.is_active, u.last_login_at,
		       COALESCE(NULLIF(trim(concat(e.first_name, ' ', e.last_name)), ''), u.username) AS full_name,
		       e.designation,
		       COALESCE(array_agg(r.role_name) FILTER (WHERE r.role_name IS NOT NULL), '{}') AS roles
		FROM wms.users u
		LEFT JOIN wms.employees e ON e.employee_id = u.employee_id
		LEFT JOIN wms.user_roles ur ON ur.user_id = u.user_id
		LEFT JOIN wms.roles r ON r.role_id = ur.role_id
		GROUP BY u.user_id, u.employee_id, u.username, u.email, u.is_active, u.last_login_at, e.first_name, e.last_name, e.designation
		ORDER BY u.created_at DESC
	`)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to list users")
		return
	}
	defer rows.Close()

	list := make([]map[string]any, 0)
	for rows.Next() {
		var id, username, email, fullName string
		var empID, designation *string
		var active bool
		var lastLogin any
		var roles []string
		if err := rows.Scan(&id, &empID, &username, &email, &active, &lastLogin, &fullName, &designation, &roles); err == nil {
			list = append(list, map[string]any{
				"user_id":       id,
				"employee_id":   empID,
				"username":      username,
				"email":         email,
				"full_name":     fullName,
				"designation":   designation,
				"is_active":     active,
				"last_login_at": lastLogin,
				"roles":         roles,
			})
		}
	}
	WriteJSON(w, http.StatusOK, map[string]any{"users": list})
}

func (h *AdminHandler) ListAuditLogs(w http.ResponseWriter, r *http.Request) {
	rows, err := h.DB.Query(r.Context(), `
		SELECT a.audit_id::text, a.action, a.entity_type, a.entity_id::text,
		       COALESCE(u.username, 'system') AS actor, a.created_at
		FROM wms.audit_logs a
		LEFT JOIN wms.users u ON u.user_id = a.user_id
		ORDER BY a.created_at DESC
		LIMIT 60
	`)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to list audit logs")
		return
	}
	defer rows.Close()

	list := make([]map[string]any, 0)
	for rows.Next() {
		var id, action, entityType, actor string
		var entityID *string
		var createdAt any
		if err := rows.Scan(&id, &action, &entityType, &entityID, &actor, &createdAt); err == nil {
			list = append(list, map[string]any{
				"audit_id":    id,
				"action":      action,
				"entity_type": entityType,
				"entity_id":   entityID,
				"actor":       actor,
				"created_at":  createdAt,
			})
		}
	}
	WriteJSON(w, http.StatusOK, map[string]any{"audit_logs": list})
}
