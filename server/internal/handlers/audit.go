package handlers

import (
	"context"
	"encoding/json"
	"net/http"

	"github.com/go-chi/chi/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"workops-server/internal/middleware"
)

// LogAudit inserts a row into wms.audit_logs (best-effort, never breaks main request).
func LogAudit(
	ctx context.Context,
	db *pgxpool.Pool,
	userID string,
	action string,
	entityType string,
	entityID string,
	oldValues any,
	newValues any,
) {
	var oldJSON, newJSON []byte
	if oldValues != nil {
		oldJSON, _ = json.Marshal(oldValues)
	}
	if newValues != nil {
		newJSON, _ = json.Marshal(newValues)
	}
	_, _ = db.Exec(ctx, `
		INSERT INTO wms.audit_logs (user_id, action, entity_type, entity_id, old_values, new_values)
		VALUES (NULLIF($1::text, '')::uuid, $2, $3, NULLIF($4::text, '')::uuid, $5, $6)
	`, userID, action, entityType, entityID, oldJSON, newJSON)
}

// NotifyEmployee creates a notification in wms.notifications for the user linked to employeeID.
func NotifyEmployee(
	ctx context.Context,
	db *pgxpool.Pool,
	employeeID string,
	title string,
	message string,
	notifType string,
	refType string,
	refID string,
) {
	if employeeID == "" {
		return
	}
	_, _ = db.Exec(ctx, `
		INSERT INTO wms.notifications (user_id, title, message, notification_type, reference_type, reference_id)
		SELECT u.user_id, $2, $3, $4, $5, NULLIF($6::text, '')::uuid
		FROM wms.users u
		WHERE u.employee_id = $1::uuid AND u.is_active = true
	`, employeeID, title, message, notifType, refType, refID)
}

type NotificationHandler struct {
	DB *pgxpool.Pool
}

func (h *NotificationHandler) List(w http.ResponseWriter, r *http.Request) {
	claims, ok := middleware.GetClaims(r.Context())
	if !ok {
		WriteError(w, http.StatusUnauthorized, "unauthorized")
		return
	}

	rows, err := h.DB.Query(r.Context(), `
		SELECT notification_id::text, title, message, notification_type,
		       reference_type, reference_id::text, is_read, read_at, created_at
		FROM wms.notifications
		WHERE user_id = $1::uuid
		ORDER BY created_at DESC
		LIMIT 30
	`, claims.UserID)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to load notifications")
		return
	}
	defer rows.Close()

	items := make([]map[string]any, 0)
	unread := 0
	for rows.Next() {
		var id, title, msg, ntype string
		var refType, refID *string
		var isRead bool
		var readAt, createdAt any
		if err := rows.Scan(&id, &title, &msg, &ntype, &refType, &refID, &isRead, &readAt, &createdAt); err == nil {
			if !isRead {
				unread++
			}
			items = append(items, map[string]any{
				"notification_id":   id,
				"title":             title,
				"message":           msg,
				"notification_type": ntype,
				"reference_type":    refType,
				"reference_id":      refID,
				"is_read":           isRead,
				"read_at":           readAt,
				"created_at":        createdAt,
			})
		}
	}

	WriteJSON(w, http.StatusOK, map[string]any{
		"unread_count":  unread,
		"notifications": items,
	})
}

func (h *NotificationHandler) MarkRead(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	notifID := chi.URLParam(r, "notificationId")
	_, _ = h.DB.Exec(r.Context(), `
		UPDATE wms.notifications
		SET is_read = true, read_at = now()
		WHERE notification_id = $1::uuid AND user_id = $2::uuid
	`, notifID, claims.UserID)
	WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func (h *NotificationHandler) MarkAllRead(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	_, _ = h.DB.Exec(r.Context(), `
		UPDATE wms.notifications
		SET is_read = true, read_at = now()
		WHERE user_id = $1::uuid AND is_read = false
	`, claims.UserID)
	WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}
