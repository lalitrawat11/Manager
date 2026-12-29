package handlers

import (
	"encoding/json"
	"net/http"
	"strings"

	"github.com/go-chi/chi/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"workops-server/internal/middleware"
	"workops-server/internal/models"
)

type TaskHandler struct {
	DB *pgxpool.Pool
}

func (h *TaskHandler) List(w http.ResponseWriter, r *http.Request) {
	projectID := strings.TrimSpace(r.URL.Query().Get("project_id"))
	siteID := strings.TrimSpace(r.URL.Query().Get("site_id"))
	status := strings.TrimSpace(r.URL.Query().Get("status"))
	overdueOnly := r.URL.Query().Get("overdue") == "true"

	rows, err := h.DB.Query(r.Context(), `
		SELECT t.task_id::text, COALESCE(t.project_id::text, ''),
		       COALESCE(p.project_code, ''), COALESCE(p.project_name, ''),
		       t.site_id::text, s.site_name, t.parent_task_id::text,
		       t.task_code, t.title, t.description, t.priority, t.task_status,
		       t.start_date::text, t.due_date::text, t.completed_at,
		       t.elapsed_minutes, t.version, t.created_by::text,
		       COALESCE(NULLIF(trim(concat(ce.first_name, ' ', ce.last_name)), ''), cu.username, ''),
		       t.created_at, t.updated_at,
		       (SELECT count(*) FROM wms.task_comments c WHERE c.task_id = t.task_id),
		       (SELECT count(*) FROM wms.task_attachments a WHERE a.task_id = t.task_id)
		FROM wms.tasks t
		LEFT JOIN wms.projects p ON p.project_id = t.project_id
		LEFT JOIN wms.sites s ON s.site_id = t.site_id
		LEFT JOIN wms.users cu ON cu.user_id = t.created_by
		LEFT JOIN wms.employees ce ON ce.employee_id = cu.employee_id
		WHERE ($1 = '' OR t.project_id::text = $1)
		  AND ($2 = '' OR t.site_id::text = $2)
		  AND ($3 = '' OR t.task_status = $3)
		  AND (NOT $4 OR (t.due_date < CURRENT_DATE AND t.task_status NOT IN ('completed', 'cancelled')))
		ORDER BY t.due_date ASC NULLS LAST, t.created_at DESC
	`, projectID, siteID, status, overdueOnly)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to list tasks")
		return
	}
	defer rows.Close()

	list := make([]models.Task, 0)
	byID := make(map[string]int)
	for rows.Next() {
		var t models.Task
		if err := rows.Scan(
			&t.TaskID, &t.ProjectID, &t.ProjectCode, &t.ProjectName,
			&t.SiteID, &t.SiteName, &t.ParentTaskID,
			&t.TaskCode, &t.Title, &t.Description, &t.Priority, &t.TaskStatus,
			&t.StartDate, &t.DueDate, &t.CompletedAt,
			&t.ElapsedMinutes, &t.Version, &t.CreatedBy, &t.CreatedByName, &t.CreatedAt, &t.UpdatedAt,
			&t.CommentCount, &t.AttachmentCount,
		); err != nil {
			WriteError(w, http.StatusInternalServerError, "failed to scan task")
			return
		}
		t.Assignees = make([]models.Employee, 0)
		byID[t.TaskID] = len(list)
		list = append(list, t)
	}

	// Single query for all task assignees (avoids N+1)
	if len(list) > 0 {
		if aRows, err := h.DB.Query(r.Context(), `
			SELECT ta.task_id::text, e.employee_id::text, e.employee_code,
			       e.first_name, e.last_name, e.email, e.phone,
			       e.designation, e.department_id::text, e.employment_status, e.is_active
			FROM wms.task_assignments ta
			JOIN wms.employees e ON e.employee_id = ta.employee_id
			ORDER BY ta.assigned_at ASC
		`); err == nil {
			defer aRows.Close()
			for aRows.Next() {
				var tid string
				var e models.Employee
				if err := aRows.Scan(
					&tid, &e.EmployeeID, &e.EmployeeCode, &e.FirstName, &e.LastName,
					&e.Email, &e.Phone, &e.Designation, &e.DepartmentID,
					&e.EmploymentStatus, &e.IsActive,
				); err == nil {
					if idx, ok := byID[tid]; ok {
						list[idx].Assignees = append(list[idx].Assignees, e)
					}
				}
			}
		}
	}

	WriteJSON(w, http.StatusOK, map[string]any{"tasks": list})
}

func (h *TaskHandler) ToggleAssignment(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	taskID := chi.URLParam(r, "taskId")

	var req struct {
		EmployeeID string `json:"employee_id"`
		Remove     bool   `json:"remove"`
	}
	if err := DecodeJSON(r, &req); err != nil || strings.TrimSpace(req.EmployeeID) == "" {
		WriteError(w, http.StatusBadRequest, "employee_id is required")
		return
	}

	if req.Remove {
		_, err := h.DB.Exec(r.Context(), `
			DELETE FROM wms.task_assignments
			WHERE task_id = $1::uuid AND employee_id = $2::uuid
		`, taskID, req.EmployeeID)
		if err != nil {
			WriteError(w, http.StatusBadRequest, "failed to remove assignee")
			return
		}
	} else {
		_, err := h.DB.Exec(r.Context(), `
			INSERT INTO wms.task_assignments (task_id, employee_id, assigned_by)
			VALUES ($1::uuid, $2::uuid, $3::uuid)
			ON CONFLICT (task_id, employee_id) DO NOTHING
		`, taskID, req.EmployeeID, claims.UserID)
		if err != nil {
			WriteError(w, http.StatusBadRequest, "failed to assign employee")
			return
		}
	}

	_, _ = h.DB.Exec(r.Context(), `UPDATE wms.tasks SET version = version + 1 WHERE task_id = $1::uuid`, taskID)
	if !req.Remove {
		var code, title string
		if err := h.DB.QueryRow(r.Context(), `SELECT task_code, title FROM wms.tasks WHERE task_id = $1::uuid`, taskID).Scan(&code, &title); err == nil {
			NotifyEmployee(r.Context(), h.DB, req.EmployeeID, "Assigned to "+code, title, "task_assigned", "task", taskID)
		}
	}
	LogAudit(r.Context(), h.DB, claims.UserID, "task.assignment", "task", taskID, nil, req)
	WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

type createTaskRequest struct {
	ProjectID    string   `json:"project_id"`
	SiteID       *string  `json:"site_id"`
	ParentTaskID *string  `json:"parent_task_id"`
	TaskCode     string   `json:"task_code"`
	Title        string   `json:"title"`
	Description  *string  `json:"description"`
	Priority     string   `json:"priority"`
	TaskStatus   string   `json:"task_status"`
	StartDate    *string  `json:"start_date"`
	DueDate      *string  `json:"due_date"`
	AssigneeIDs  []string `json:"assignee_ids"`
}

func (h *TaskHandler) Create(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	if !claims.HasRole("admin") && !claims.HasRole("manager") {
		WriteError(w, http.StatusForbidden, "only admin or manager can create tasks")
		return
	}
	var req createTaskRequest
	if err := DecodeJSON(r, &req); err != nil {
		WriteError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}
	req.TaskCode = strings.ToUpper(strings.TrimSpace(req.TaskCode))
	req.Title = strings.TrimSpace(req.Title)
	req.ProjectID = strings.TrimSpace(req.ProjectID)
	if req.Title == "" {
		WriteError(w, http.StatusBadRequest, "title is required")
		return
	}
	if req.Priority == "" {
		req.Priority = "medium"
	}
	if req.TaskStatus == "" {
		req.TaskStatus = "open"
	}

	tx, err := h.DB.Begin(r.Context())
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to start transaction")
		return
	}
	defer tx.Rollback(r.Context())

	var t models.Task
	err = tx.QueryRow(r.Context(), `
		INSERT INTO wms.tasks (
			project_id, site_id, parent_task_id, task_code, title, description,
			priority, task_status, start_date, due_date, created_by
		)
		VALUES (
			NULLIF($1::text, '')::uuid, NULLIF($2::text, '')::uuid, NULLIF($3::text, '')::uuid, NULLIF($4::text, ''), $5, $6,
			$7, $8, NULLIF($9::text, '')::date, NULLIF($10::text, '')::date, $11::uuid
		)
		RETURNING task_id::text, COALESCE(project_id::text, ''), site_id::text, parent_task_id::text,
		          task_code, title, description, priority, task_status,
		          start_date::text, due_date::text, completed_at,
		          elapsed_minutes, version, created_by::text, created_at, updated_at
	`, req.ProjectID, deref(req.SiteID), deref(req.ParentTaskID), req.TaskCode, req.Title,
		req.Description, req.Priority, req.TaskStatus, deref(req.StartDate), deref(req.DueDate),
		claims.UserID).Scan(
		&t.TaskID, &t.ProjectID, &t.SiteID, &t.ParentTaskID,
		&t.TaskCode, &t.Title, &t.Description, &t.Priority, &t.TaskStatus,
		&t.StartDate, &t.DueDate, &t.CompletedAt,
		&t.ElapsedMinutes, &t.Version, &t.CreatedBy, &t.CreatedAt, &t.UpdatedAt,
	)
	if err != nil {
		WriteError(w, http.StatusBadRequest, "failed to create task: "+err.Error())
		return
	}

	for _, eid := range req.AssigneeIDs {
		_, err := tx.Exec(r.Context(), `
			INSERT INTO wms.task_assignments (task_id, employee_id, assigned_by)
			VALUES ($1::uuid, $2::uuid, $3::uuid)
			ON CONFLICT DO NOTHING
		`, t.TaskID, eid, claims.UserID)
		if err != nil {
			WriteError(w, http.StatusBadRequest, "invalid assignee_id: "+eid)
			return
		}
	}

	if err := tx.Commit(r.Context()); err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to commit task")
		return
	}
	for _, eid := range req.AssigneeIDs {
		NotifyEmployee(r.Context(), h.DB, eid, "Assigned to "+t.TaskCode, t.Title, "task_assigned", "task", t.TaskID)
	}
	LogAudit(r.Context(), h.DB, claims.UserID, "task.create", "task", t.TaskID, nil, map[string]any{
		"task_code": t.TaskCode, "title": t.Title,
	})
	WriteJSON(w, http.StatusCreated, t)
}

func (h *TaskHandler) Patch(w http.ResponseWriter, r *http.Request) {
	taskID := chi.URLParam(r, "taskId")
	var req struct {
		Title       *string `json:"title"`
		TaskStatus  *string `json:"task_status"`
		Priority    *string `json:"priority"`
		DueDate     *string `json:"due_date"`
		Description *string `json:"description"`
		ProjectID   *string `json:"project_id"`
		Version     *int    `json:"version"`
	}
	if err := DecodeJSON(r, &req); err != nil {
		WriteError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}

	var t models.Task
	err := h.DB.QueryRow(r.Context(), `
		UPDATE wms.tasks
		SET title       = COALESCE(NULLIF(trim($2::text), ''), title),
		    description = COALESCE($7, description),
		    task_status = COALESCE($3, task_status),
		    priority    = COALESCE($4, priority),
		    due_date    = CASE WHEN $5::text IS NULL THEN due_date ELSE NULLIF($5::text, '')::date END,
		    project_id  = CASE WHEN $8::text IS NULL THEN project_id ELSE NULLIF($8::text, '')::uuid END,
		    site_id     = CASE WHEN $8::text IS NULL THEN site_id ELSE NULL END,
		    completed_at = CASE
		        WHEN COALESCE($3, task_status) = 'completed' AND completed_at IS NULL THEN now()
		        WHEN COALESCE($3, task_status) <> 'completed' THEN NULL
		        ELSE completed_at
		    END,
		    version     = version + 1
		WHERE task_id = $1::uuid
		  AND ($6::int IS NULL OR version = $6::int)
		RETURNING task_id::text, COALESCE(project_id::text, ''), site_id::text, parent_task_id::text,
		          task_code, title, description, priority, task_status,
		          start_date::text, due_date::text, completed_at,
		          elapsed_minutes, version, created_by::text, created_at, updated_at
	`, taskID, req.Title, req.TaskStatus, req.Priority, req.DueDate, req.Version, req.Description, req.ProjectID).Scan(
		&t.TaskID, &t.ProjectID, &t.SiteID, &t.ParentTaskID,
		&t.TaskCode, &t.Title, &t.Description, &t.Priority, &t.TaskStatus,
		&t.StartDate, &t.DueDate, &t.CompletedAt,
		&t.ElapsedMinutes, &t.Version, &t.CreatedBy, &t.CreatedAt, &t.UpdatedAt,
	)
	if err != nil {
		WriteError(w, http.StatusConflict, "task not found or version conflict")
		return
	}
	if claims, ok := middleware.GetClaims(r.Context()); ok {
		LogAudit(r.Context(), h.DB, claims.UserID, "task.update", "task", t.TaskID, nil, req)
	}
	WriteJSON(w, http.StatusOK, t)
}

func (h *TaskHandler) LogTime(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	taskID := chi.URLParam(r, "taskId")

	var req struct {
		AddMinutes   *int    `json:"add_minutes"`
		TotalMinutes *int    `json:"total_minutes"`
		Note         *string `json:"note"`
	}
	if err := DecodeJSON(r, &req); err != nil {
		WriteError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}
	if req.AddMinutes == nil && req.TotalMinutes == nil {
		WriteError(w, http.StatusBadRequest, "provide add_minutes or total_minutes")
		return
	}

	tx, err := h.DB.Begin(r.Context())
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to start transaction")
		return
	}
	defer tx.Rollback(r.Context())

	var newTotal int
	if req.AddMinutes != nil {
		if *req.AddMinutes <= 0 {
			WriteError(w, http.StatusBadRequest, "add_minutes must be > 0")
			return
		}
		_, err = tx.Exec(r.Context(), `
			INSERT INTO wms.task_time_logs (task_id, employee_id, minutes, note)
			VALUES ($1::uuid, NULLIF($2::text, '')::uuid, $3, $4)
		`, taskID, claims.EmployeeID, *req.AddMinutes, req.Note)
		if err != nil {
			WriteError(w, http.StatusBadRequest, "failed to record time log")
			return
		}
		err = tx.QueryRow(r.Context(), `
			UPDATE wms.tasks
			SET elapsed_minutes = elapsed_minutes + $2, version = version + 1
			WHERE task_id = $1::uuid
			RETURNING elapsed_minutes
		`, taskID, *req.AddMinutes).Scan(&newTotal)
	} else {
		if *req.TotalMinutes < 0 {
			WriteError(w, http.StatusBadRequest, "total_minutes must be >= 0")
			return
		}
		err = tx.QueryRow(r.Context(), `
			UPDATE wms.tasks
			SET elapsed_minutes = $2, version = version + 1
			WHERE task_id = $1::uuid
			RETURNING elapsed_minutes
		`, taskID, *req.TotalMinutes).Scan(&newTotal)
	}
	if err != nil {
		WriteError(w, http.StatusNotFound, "task not found")
		return
	}

	if err := tx.Commit(r.Context()); err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to commit time update")
		return
	}
	WriteJSON(w, http.StatusOK, map[string]any{"task_id": taskID, "elapsed_minutes": newTotal})
}

func (h *TaskHandler) ListComments(w http.ResponseWriter, r *http.Request) {
	taskID := chi.URLParam(r, "taskId")
	rows, err := h.DB.Query(r.Context(), `
		SELECT c.comment_id::text, c.task_id::text, c.parent_comment_id::text, c.employee_id::text,
		       COALESCE(trim(concat(e.first_name, ' ', e.last_name)), 'Unknown'),
		       c.comment_text, c.content_delta, c.created_at, c.updated_at
		FROM wms.task_comments c
		LEFT JOIN wms.employees e ON e.employee_id = c.employee_id
		WHERE c.task_id = $1::uuid
		ORDER BY c.created_at DESC
	`, taskID)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to list comments")
		return
	}
	defer rows.Close()

	comments := make([]models.TaskComment, 0)
	byID := make(map[string]int)
	for rows.Next() {
		var c models.TaskComment
		if err := rows.Scan(
			&c.CommentID, &c.TaskID, &c.ParentCommentID, &c.EmployeeID, &c.AuthorName,
			&c.CommentText, &c.ContentDelta, &c.CreatedAt, &c.UpdatedAt,
		); err != nil {
			WriteError(w, http.StatusInternalServerError, "failed to scan comment")
			return
		}
		c.Attachments = make([]models.TaskAttachment, 0)
		byID[c.CommentID] = len(comments)
		comments = append(comments, c)
	}

	// Single query for all comment attachments on this task (avoids N+1)
	if attRows, err := h.DB.Query(r.Context(), `
		SELECT attachment_id::text, task_id::text, comment_id::text,
		       file_name, file_path, mime_type, file_size_bytes, uploaded_by::text, uploaded_at
		FROM wms.task_attachments
		WHERE task_id = $1::uuid AND comment_id IS NOT NULL
		ORDER BY uploaded_at ASC
	`, taskID); err == nil {
		defer attRows.Close()
		for attRows.Next() {
			var a models.TaskAttachment
			if err := attRows.Scan(
				&a.AttachmentID, &a.TaskID, &a.CommentID,
				&a.FileName, &a.FilePath, &a.MimeType, &a.FileSizeBytes, &a.UploadedBy, &a.UploadedAt,
			); err == nil && a.CommentID != nil {
				if idx, ok := byID[*a.CommentID]; ok {
					comments[idx].Attachments = append(comments[idx].Attachments, a)
				}
			}
		}
	}

	WriteJSON(w, http.StatusOK, map[string]any{"comments": comments})
}

func (h *TaskHandler) UpdateComment(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	taskID := chi.URLParam(r, "taskId")
	commentID := chi.URLParam(r, "commentId")

	var ownerEmpID *string
	if err := h.DB.QueryRow(r.Context(), `
		SELECT employee_id::text FROM wms.task_comments
		WHERE comment_id = $1::uuid AND task_id = $2::uuid
	`, commentID, taskID).Scan(&ownerEmpID); err != nil {
		WriteError(w, http.StatusNotFound, "comment not found")
		return
	}
	if ownerEmpID == nil || *ownerEmpID != claims.EmployeeID {
		WriteError(w, http.StatusForbidden, "you can only edit your own comments")
		return
	}

	var req struct {
		CommentText  string          `json:"comment_text"`
		ContentDelta json.RawMessage `json:"content_delta"`
	}
	if err := DecodeJSON(r, &req); err != nil {
		WriteError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}
	req.CommentText = strings.TrimSpace(req.CommentText)
	if req.CommentText == "" {
		WriteError(w, http.StatusBadRequest, "comment_text is required")
		return
	}

	var c models.TaskComment
	err := h.DB.QueryRow(r.Context(), `
		UPDATE wms.task_comments
		SET comment_text = $3, content_delta = COALESCE($4, content_delta)
		WHERE comment_id = $1::uuid AND task_id = $2::uuid
		RETURNING comment_id::text, task_id::text, employee_id::text,
		          comment_text, content_delta, created_at, updated_at
	`, commentID, taskID, req.CommentText, req.ContentDelta).Scan(
		&c.CommentID, &c.TaskID, &c.EmployeeID, &c.CommentText, &c.ContentDelta, &c.CreatedAt, &c.UpdatedAt,
	)
	if err != nil {
		WriteError(w, http.StatusNotFound, "comment not found")
		return
	}
	WriteJSON(w, http.StatusOK, c)
}

func (h *TaskHandler) DeleteComment(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	taskID := chi.URLParam(r, "taskId")
	commentID := chi.URLParam(r, "commentId")

	var ownerEmpID *string
	if err := h.DB.QueryRow(r.Context(), `
		SELECT employee_id::text FROM wms.task_comments
		WHERE comment_id = $1::uuid AND task_id = $2::uuid
	`, commentID, taskID).Scan(&ownerEmpID); err != nil {
		WriteError(w, http.StatusNotFound, "comment not found")
		return
	}
	if ownerEmpID == nil || *ownerEmpID != claims.EmployeeID {
		WriteError(w, http.StatusForbidden, "you can only delete your own comments")
		return
	}

	tag, err := h.DB.Exec(r.Context(), `
		DELETE FROM wms.task_comments
		WHERE comment_id = $1::uuid AND task_id = $2::uuid
	`, commentID, taskID)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to delete comment")
		return
	}
	if tag.RowsAffected() == 0 {
		WriteError(w, http.StatusNotFound, "comment not found")
		return
	}
	WriteJSON(w, http.StatusOK, map[string]bool{"deleted": true})
}

func (h *TaskHandler) AddComment(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	taskID := chi.URLParam(r, "taskId")

	var req struct {
		CommentText        string          `json:"comment_text"`
		ContentDelta       json.RawMessage `json:"content_delta"`
		ParentCommentID    string          `json:"parent_comment_id"`
		MentionEmployeeIDs []string        `json:"mention_employee_ids"`
	}
	if err := DecodeJSON(r, &req); err != nil {
		WriteError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}
	req.CommentText = strings.TrimSpace(req.CommentText)
	if req.CommentText == "" {
		WriteError(w, http.StatusBadRequest, "comment_text is required")
		return
	}

	tx, err := h.DB.Begin(r.Context())
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to start transaction")
		return
	}
	defer tx.Rollback(r.Context())

	var c models.TaskComment
	err = tx.QueryRow(r.Context(), `
		INSERT INTO wms.task_comments (task_id, parent_comment_id, employee_id, comment_text, content_delta)
		VALUES ($1::uuid, NULLIF($2::text, '')::uuid, NULLIF($3::text, '')::uuid, $4, $5)
		RETURNING comment_id::text, task_id::text, parent_comment_id::text, employee_id::text,
		          comment_text, content_delta, created_at, updated_at
	`, taskID, strings.TrimSpace(req.ParentCommentID), claims.EmployeeID, req.CommentText, req.ContentDelta).Scan(
		&c.CommentID, &c.TaskID, &c.ParentCommentID, &c.EmployeeID, &c.CommentText, &c.ContentDelta, &c.CreatedAt, &c.UpdatedAt,
	)
	if err != nil {
		WriteError(w, http.StatusBadRequest, "failed to create comment: "+err.Error())
		return
	}

	for _, eid := range req.MentionEmployeeIDs {
		_, _ = tx.Exec(r.Context(), `
			INSERT INTO wms.comment_mentions (comment_id, employee_id)
			VALUES ($1::uuid, $2::uuid)
			ON CONFLICT DO NOTHING
		`, c.CommentID, eid)
	}

	if err := tx.Commit(r.Context()); err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to commit comment")
		return
	}
	if len(req.MentionEmployeeIDs) > 0 {
		var code string
		_ = h.DB.QueryRow(r.Context(), `SELECT task_code FROM wms.tasks WHERE task_id = $1::uuid`, taskID).Scan(&code)
		for _, eid := range req.MentionEmployeeIDs {
			NotifyEmployee(r.Context(), h.DB, eid, "Mentioned on "+code, req.CommentText, "mention", "task", taskID)
		}
	}
	LogAudit(r.Context(), h.DB, claims.UserID, "comment.create", "task", taskID, nil, map[string]any{
		"comment_id": c.CommentID,
	})
	WriteJSON(w, http.StatusCreated, c)
}
