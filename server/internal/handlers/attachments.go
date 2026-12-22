package handlers

import (
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"strings"

	"github.com/go-chi/chi/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"workops-server/internal/config"
	"workops-server/internal/middleware"
	"workops-server/internal/models"
)

type AttachmentHandler struct {
	DB  *pgxpool.Pool
	Cfg config.Config
}

var unsafeFilenameChars = regexp.MustCompile(`[^a-zA-Z0-9._-]+`)

func sanitizeFileName(name string) string {
	base := filepath.Base(strings.TrimSpace(name))
	if base == "" || base == "." || base == ".." {
		return "file"
	}
	clean := unsafeFilenameChars.ReplaceAllString(base, "_")
	if len(clean) > 120 {
		clean = clean[len(clean)-120:]
	}
	return clean
}

// UploadCommentAttachment handles multipart/form-data upload with field name "file".
func (h *AttachmentHandler) UploadCommentAttachment(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	taskID := chi.URLParam(r, "taskId")
	commentID := chi.URLParam(r, "commentId")

	// Verify comment belongs to task
	var exists bool
	if err := h.DB.QueryRow(r.Context(), `
		SELECT EXISTS(SELECT 1 FROM wms.task_comments WHERE comment_id = $1::uuid AND task_id = $2::uuid)
	`, commentID, taskID).Scan(&exists); err != nil || !exists {
		WriteError(w, http.StatusNotFound, "comment not found for task")
		return
	}

	r.Body = http.MaxBytesReader(w, r.Body, h.Cfg.MaxUploadBytes)
	if err := r.ParseMultipartForm(h.Cfg.MaxUploadBytes); err != nil {
		WriteError(w, http.StatusBadRequest, "file too large or invalid multipart form")
		return
	}

	file, header, err := r.FormFile("file")
	if err != nil {
		WriteError(w, http.StatusBadRequest, "missing multipart field 'file'")
		return
	}
	defer file.Close()

	safeName := sanitizeFileName(header.Filename)
	relDir := filepath.Join(sanitizeFileName(taskID), sanitizeFileName(commentID))
	absDir := filepath.Join(h.Cfg.UploadDir, relDir)
	if err := os.MkdirAll(absDir, 0o750); err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to prepare upload directory")
		return
	}

	diskName := fmt.Sprintf("%s_%s", generateRandomHex(8), safeName)
	relPath := filepath.ToSlash(filepath.Join(relDir, diskName))
	absPath := filepath.Join(absDir, diskName)

	dst, err := os.OpenFile(absPath, os.O_CREATE|os.O_WRONLY|os.O_EXCL, 0o640)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to create file on disk")
		return
	}

	written, copyErr := io.Copy(dst, file)
	closeErr := dst.Close()
	if copyErr != nil || closeErr != nil {
		_ = os.Remove(absPath)
		WriteError(w, http.StatusInternalServerError, "failed to save uploaded file")
		return
	}

	mimeType := header.Header.Get("Content-Type")
	if mimeType == "" {
		mimeType = "application/octet-stream"
	}

	var att models.TaskAttachment
	err = h.DB.QueryRow(r.Context(), `
		INSERT INTO wms.task_attachments (task_id, comment_id, file_name, file_path, mime_type, file_size_bytes, uploaded_by)
		VALUES ($1::uuid, $2::uuid, $3, $4, $5, $6, $7::uuid)
		RETURNING attachment_id::text, task_id::text, comment_id::text,
		          file_name, file_path, mime_type, file_size_bytes, uploaded_by::text, uploaded_at
	`, taskID, commentID, header.Filename, relPath, mimeType, written, claims.UserID).Scan(
		&att.AttachmentID, &att.TaskID, &att.CommentID,
		&att.FileName, &att.FilePath, &att.MimeType, &att.FileSizeBytes, &att.UploadedBy, &att.UploadedAt,
	)
	if err != nil {
		_ = os.Remove(absPath)
		WriteError(w, http.StatusInternalServerError, "failed to record attachment")
		return
	}

	WriteJSON(w, http.StatusCreated, att)
}

func (h *AttachmentHandler) Download(w http.ResponseWriter, r *http.Request) {
	attachmentID := chi.URLParam(r, "attachmentId")

	var fileName, relPath string
	var mimeType *string
	err := h.DB.QueryRow(r.Context(), `
		SELECT file_name, file_path, mime_type
		FROM wms.task_attachments
		WHERE attachment_id = $1::uuid
	`, attachmentID).Scan(&fileName, &relPath, &mimeType)
	if err != nil {
		WriteError(w, http.StatusNotFound, "attachment not found")
		return
	}

	baseAbs, err := filepath.Abs(h.Cfg.UploadDir)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "invalid upload dir")
		return
	}
	targetAbs, err := filepath.Abs(filepath.Join(h.Cfg.UploadDir, filepath.FromSlash(relPath)))
	if err != nil || !strings.HasPrefix(targetAbs, baseAbs+string(os.PathSeparator)) {
		WriteError(w, http.StatusForbidden, "invalid file path")
		return
	}

	if mimeType != nil && *mimeType != "" {
		w.Header().Set("Content-Type", *mimeType)
	}
	w.Header().Set("Content-Disposition", fmt.Sprintf(`inline; filename="%s"`, sanitizeFileName(fileName)))
	http.ServeFile(w, r, targetAbs)
}

func (h *AttachmentHandler) Delete(w http.ResponseWriter, r *http.Request) {
	attachmentID := chi.URLParam(r, "attachmentId")

	var relPath string
	err := h.DB.QueryRow(r.Context(), `
		DELETE FROM wms.task_attachments
		WHERE attachment_id = $1::uuid
		RETURNING file_path
	`, attachmentID).Scan(&relPath)
	if err != nil {
		WriteError(w, http.StatusNotFound, "attachment not found")
		return
	}

	if baseAbs, err := filepath.Abs(h.Cfg.UploadDir); err == nil {
		if targetAbs, err := filepath.Abs(filepath.Join(h.Cfg.UploadDir, filepath.FromSlash(relPath))); err == nil &&
			strings.HasPrefix(targetAbs, baseAbs+string(os.PathSeparator)) {
			_ = os.Remove(targetAbs)
		}
	}

	WriteJSON(w, http.StatusOK, map[string]bool{"deleted": true})
}
