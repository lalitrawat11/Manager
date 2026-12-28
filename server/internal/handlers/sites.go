package handlers

import (
	"net/http"
	"strings"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"workops-server/internal/middleware"
	"workops-server/internal/models"
)

type SiteHandler struct {
	DB *pgxpool.Pool
}

func (h *SiteHandler) List(w http.ResponseWriter, r *http.Request) {
	projectID := strings.TrimSpace(r.URL.Query().Get("project_id"))
	q := strings.TrimSpace(r.URL.Query().Get("q"))

	rows, err := h.DB.Query(r.Context(), `
		SELECT s.site_id::text, s.project_id::text, p.project_code, p.project_name,
		       s.site_code, s.site_name, s.address, s.city, s.state, s.postal_code, s.country,
		       s.latitude, s.longitude, s.site_status, s.scheduled_at, s.client_name,
		       s.contact_info, s.in_charge_employee_id::text, s.created_at, s.updated_at,
		       (SELECT count(*) FROM wms.tasks t WHERE t.site_id = s.site_id),
		       (SELECT count(*) FROM wms.site_visits sv WHERE sv.site_id = s.site_id)
		FROM wms.sites s
		JOIN wms.projects p ON p.project_id = s.project_id
		WHERE ($1 = '' OR s.project_id::text = $1)
		  AND ($2 = '' OR s.site_name ILIKE '%' || $2 || '%'
		       OR s.site_code ILIKE '%' || $2 || '%'
		       OR COALESCE(s.address, '') ILIKE '%' || $2 || '%'
		       OR COALESCE(s.client_name, '') ILIKE '%' || $2 || '%')
		ORDER BY s.created_at DESC
	`, projectID, q)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to list sites")
		return
	}
	defer rows.Close()

	list := make([]models.Site, 0)
	byID := make(map[string]int)
	for rows.Next() {
		var s models.Site
		if err := rows.Scan(
			&s.SiteID, &s.ProjectID, &s.ProjectCode, &s.ProjectName,
			&s.SiteCode, &s.SiteName, &s.Address, &s.City, &s.State, &s.PostalCode, &s.Country,
			&s.Latitude, &s.Longitude, &s.SiteStatus, &s.ScheduledAt, &s.ClientName,
			&s.ContactInfo, &s.InChargeEmployeeID, &s.CreatedAt, &s.UpdatedAt,
			&s.TaskCount, &s.VisitCount,
		); err != nil {
			WriteError(w, http.StatusInternalServerError, "failed to scan site")
			return
		}
		s.Members = make([]models.Employee, 0)
		byID[s.SiteID] = len(list)
		list = append(list, s)
	}

	if len(list) > 0 {
		if mRows, err := h.DB.Query(r.Context(), `
			SELECT sm.site_id::text, e.employee_id::text, e.employee_code,
			       e.first_name, e.last_name, e.email, e.phone,
			       e.designation, e.department_id::text, e.employment_status, e.is_active
			FROM wms.site_members sm
			JOIN wms.employees e ON e.employee_id = sm.employee_id
			ORDER BY sm.assigned_at ASC
		`); err == nil {
			defer mRows.Close()
			for mRows.Next() {
				var sid string
				var e models.Employee
				if err := mRows.Scan(
					&sid, &e.EmployeeID, &e.EmployeeCode, &e.FirstName, &e.LastName,
					&e.Email, &e.Phone, &e.Designation, &e.DepartmentID,
					&e.EmploymentStatus, &e.IsActive,
				); err == nil {
					if idx, ok := byID[sid]; ok {
						list[idx].Members = append(list[idx].Members, e)
					}
				}
			}
		}
	}

	WriteJSON(w, http.StatusOK, map[string]any{"sites": list})
}

type createSiteRequest struct {
	ProjectID          string     `json:"project_id"`
	SiteCode           string     `json:"site_code"`
	SiteName           string     `json:"site_name"`
	Address            *string    `json:"address"`
	City               *string    `json:"city"`
	State              *string    `json:"state"`
	PostalCode         *string    `json:"postal_code"`
	Country            *string    `json:"country"`
	Latitude           *float64   `json:"latitude"`
	Longitude          *float64   `json:"longitude"`
	SiteStatus         string     `json:"site_status"`
	ScheduledAt        *time.Time `json:"scheduled_at"`
	ClientName         *string    `json:"client_name"`
	ContactInfo        *string    `json:"contact_info"`
	InChargeEmployeeID *string    `json:"in_charge_employee_id"`
	MemberIDs          []string   `json:"member_ids"`
}

func (h *SiteHandler) Create(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	var req createSiteRequest
	if err := DecodeJSON(r, &req); err != nil {
		WriteError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}
	req.SiteCode = strings.ToUpper(strings.TrimSpace(req.SiteCode))
	req.SiteName = strings.TrimSpace(req.SiteName)
	if req.ProjectID == "" || req.SiteCode == "" || req.SiteName == "" {
		WriteError(w, http.StatusBadRequest, "project_id, site_code, and site_name are required")
		return
	}
	if req.SiteStatus == "" {
		req.SiteStatus = "active"
	}

	tx, err := h.DB.Begin(r.Context())
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to start transaction")
		return
	}
	defer tx.Rollback(r.Context())

	var s models.Site
	err = tx.QueryRow(r.Context(), `
		INSERT INTO wms.sites (
			project_id, site_code, site_name, address, city, state, postal_code, country,
			latitude, longitude, site_status, scheduled_at, client_name, contact_info,
			in_charge_employee_id, created_by
		)
		VALUES (
			$1::uuid, $2, $3, $4, $5, $6, $7, $8,
			$9, $10, $11, $12, $13, $14,
			NULLIF($15::text, '')::uuid, $16::uuid
		)
		RETURNING site_id::text, project_id::text, site_code, site_name, address, city, state,
		          postal_code, country, latitude, longitude, site_status, scheduled_at,
		          client_name, contact_info, in_charge_employee_id::text, created_at, updated_at
	`, req.ProjectID, req.SiteCode, req.SiteName, req.Address, req.City, req.State, req.PostalCode,
		req.Country, req.Latitude, req.Longitude, req.SiteStatus, req.ScheduledAt,
		req.ClientName, req.ContactInfo, deref(req.InChargeEmployeeID), claims.UserID).Scan(
		&s.SiteID, &s.ProjectID, &s.SiteCode, &s.SiteName, &s.Address, &s.City, &s.State,
		&s.PostalCode, &s.Country, &s.Latitude, &s.Longitude, &s.SiteStatus, &s.ScheduledAt,
		&s.ClientName, &s.ContactInfo, &s.InChargeEmployeeID, &s.CreatedAt, &s.UpdatedAt,
	)
	if err != nil {
		WriteError(w, http.StatusBadRequest, "failed to create site: "+err.Error())
		return
	}

	for _, eid := range req.MemberIDs {
		_, err := tx.Exec(r.Context(), `
			INSERT INTO wms.site_members (site_id, employee_id)
			VALUES ($1::uuid, $2::uuid)
			ON CONFLICT DO NOTHING
		`, s.SiteID, eid)
		if err != nil {
			WriteError(w, http.StatusBadRequest, "invalid member_id: "+eid)
			return
		}
	}

	if err := tx.Commit(r.Context()); err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to commit site")
		return
	}
	LogAudit(r.Context(), h.DB, claims.UserID, "site.create", "site", s.SiteID, nil, map[string]any{
		"site_code": s.SiteCode, "site_name": s.SiteName,
	})
	WriteJSON(w, http.StatusCreated, s)
}

func (h *SiteHandler) ListVisits(w http.ResponseWriter, r *http.Request) {
	siteID := chi.URLParam(r, "siteId")
	rows, err := h.DB.Query(r.Context(), `
		SELECT visit_id::text, site_id::text, visited_at, purpose, notes, logged_by::text, created_at
		FROM wms.site_visits
		WHERE site_id = $1::uuid
		ORDER BY visited_at DESC
	`, siteID)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to list visits")
		return
	}
	defer rows.Close()

	visits := make([]models.SiteVisit, 0)
	byID := make(map[string]int)
	for rows.Next() {
		var v models.SiteVisit
		if err := rows.Scan(&v.VisitID, &v.SiteID, &v.VisitedAt, &v.Purpose, &v.Notes, &v.LoggedBy, &v.CreatedAt); err != nil {
			WriteError(w, http.StatusInternalServerError, "failed to scan visit")
			return
		}
		v.Visitors = make([]models.Employee, 0)
		byID[v.VisitID] = len(visits)
		visits = append(visits, v)
	}

	if len(visits) > 0 {
		if vRows, err := h.DB.Query(r.Context(), `
			SELECT svv.visit_id::text, e.employee_id::text, e.employee_code,
			       e.first_name, e.last_name, e.email, e.phone,
			       e.designation, e.department_id::text, e.employment_status, e.is_active
			FROM wms.site_visit_visitors svv
			JOIN wms.site_visits sv ON sv.visit_id = svv.visit_id
			JOIN wms.employees e ON e.employee_id = svv.employee_id
			WHERE sv.site_id = $1::uuid
		`, siteID); err == nil {
			defer vRows.Close()
			for vRows.Next() {
				var vid string
				var e models.Employee
				if err := vRows.Scan(
					&vid, &e.EmployeeID, &e.EmployeeCode, &e.FirstName, &e.LastName,
					&e.Email, &e.Phone, &e.Designation, &e.DepartmentID,
					&e.EmploymentStatus, &e.IsActive,
				); err == nil {
					if idx, ok := byID[vid]; ok {
						visits[idx].Visitors = append(visits[idx].Visitors, e)
					}
				}
			}
		}
	}

	WriteJSON(w, http.StatusOK, map[string]any{"visits": visits})
}

func (h *SiteHandler) ToggleMember(w http.ResponseWriter, r *http.Request) {
	siteID := chi.URLParam(r, "siteId")
	var req struct {
		EmployeeID string  `json:"employee_id"`
		SiteRole   *string `json:"site_role"`
		Remove     bool    `json:"remove"`
	}
	if err := DecodeJSON(r, &req); err != nil || strings.TrimSpace(req.EmployeeID) == "" {
		WriteError(w, http.StatusBadRequest, "employee_id is required")
		return
	}

	if req.Remove {
		_, err := h.DB.Exec(r.Context(), `
			DELETE FROM wms.site_members WHERE site_id = $1::uuid AND employee_id = $2::uuid
		`, siteID, req.EmployeeID)
		if err != nil {
			WriteError(w, http.StatusBadRequest, "failed to remove site member")
			return
		}
	} else {
		_, err := h.DB.Exec(r.Context(), `
			INSERT INTO wms.site_members (site_id, employee_id, site_role)
			VALUES ($1::uuid, $2::uuid, $3)
			ON CONFLICT (site_id, employee_id) DO UPDATE SET site_role = EXCLUDED.site_role
		`, siteID, req.EmployeeID, req.SiteRole)
		if err != nil {
			WriteError(w, http.StatusBadRequest, "failed to add site member")
			return
		}
	}
	WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func (h *SiteHandler) Patch(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	siteID := chi.URLParam(r, "siteId")

	var req struct {
		SiteName    *string    `json:"site_name"`
		Address     *string    `json:"address"`
		City        *string    `json:"city"`
		State       *string    `json:"state"`
		PostalCode  *string    `json:"postal_code"`
		Country     *string    `json:"country"`
		ClientName  *string    `json:"client_name"`
		ContactInfo *string    `json:"contact_info"`
		SiteStatus  *string    `json:"site_status"`
		ScheduledAt *time.Time `json:"scheduled_at"`
	}
	if err := DecodeJSON(r, &req); err != nil {
		WriteError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}

	var s models.Site
	err := h.DB.QueryRow(r.Context(), `
		UPDATE wms.sites
		SET site_name    = COALESCE(NULLIF(trim($2::text), ''), site_name),
		    address      = COALESCE($3, address),
		    city         = COALESCE($4, city),
		    state        = COALESCE($5, state),
		    postal_code  = COALESCE($6, postal_code),
		    country      = COALESCE($7, country),
		    client_name  = COALESCE($8, client_name),
		    contact_info = COALESCE($9, contact_info),
		    site_status  = COALESCE(NULLIF(trim($10::text), ''), site_status),
		    scheduled_at = COALESCE($11, scheduled_at),
		    updated_at   = now()
		WHERE site_id = $1::uuid
		RETURNING site_id::text, project_id::text, site_code, site_name,
		          address, city, state, postal_code, country, latitude, longitude,
		          client_name, contact_info, in_charge_employee_id::text,
		          scheduled_at, site_status, created_at, updated_at
	`, siteID, req.SiteName, req.Address, req.City, req.State, req.PostalCode,
		req.Country, req.ClientName, req.ContactInfo, req.SiteStatus, req.ScheduledAt).Scan(
		&s.SiteID, &s.ProjectID, &s.SiteCode, &s.SiteName,
		&s.Address, &s.City, &s.State, &s.PostalCode, &s.Country, &s.Latitude, &s.Longitude,
		&s.ClientName, &s.ContactInfo, &s.InChargeEmployeeID,
		&s.ScheduledAt, &s.SiteStatus, &s.CreatedAt, &s.UpdatedAt,
	)
	if err != nil {
		WriteError(w, http.StatusBadRequest, "failed to update site: "+err.Error())
		return
	}

	LogAudit(r.Context(), h.DB, claims.UserID, "site.update", "site", s.SiteID, nil, req)
	WriteJSON(w, http.StatusOK, s)
}

func (h *SiteHandler) CreateVisit(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	siteID := chi.URLParam(r, "siteId")

	var req struct {
		VisitedAt  time.Time `json:"visited_at"`
		Purpose    string    `json:"purpose"`
		Notes      *string   `json:"notes"`
		VisitorIDs []string  `json:"visitor_ids"`
	}
	if err := DecodeJSON(r, &req); err != nil {
		WriteError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}
	req.Purpose = strings.TrimSpace(req.Purpose)
	if req.Purpose == "" || req.VisitedAt.IsZero() {
		WriteError(w, http.StatusBadRequest, "visited_at and purpose are required")
		return
	}

	tx, err := h.DB.Begin(r.Context())
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to start transaction")
		return
	}
	defer tx.Rollback(r.Context())

	var v models.SiteVisit
	err = tx.QueryRow(r.Context(), `
		INSERT INTO wms.site_visits (site_id, visited_at, purpose, notes, logged_by)
		VALUES ($1::uuid, $2, $3, $4, $5::uuid)
		RETURNING visit_id::text, site_id::text, visited_at, purpose, notes, logged_by::text, created_at
	`, siteID, req.VisitedAt, req.Purpose, req.Notes, claims.UserID).Scan(
		&v.VisitID, &v.SiteID, &v.VisitedAt, &v.Purpose, &v.Notes, &v.LoggedBy, &v.CreatedAt,
	)
	if err != nil {
		WriteError(w, http.StatusBadRequest, "failed to create visit: "+err.Error())
		return
	}

	for _, eid := range req.VisitorIDs {
		_, err := tx.Exec(r.Context(), `
			INSERT INTO wms.site_visit_visitors (visit_id, employee_id)
			VALUES ($1::uuid, $2::uuid)
			ON CONFLICT DO NOTHING
		`, v.VisitID, eid)
		if err != nil {
			WriteError(w, http.StatusBadRequest, "invalid visitor_id: "+eid)
			return
		}
	}

	if err := tx.Commit(r.Context()); err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to commit visit")
		return
	}
	LogAudit(r.Context(), h.DB, claims.UserID, "site_visit.create", "site_visit", v.VisitID, nil, map[string]any{
		"site_id": v.SiteID, "purpose": v.Purpose,
	})
	WriteJSON(w, http.StatusCreated, v)
}
