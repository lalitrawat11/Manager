package handlers

import (
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"net/http"
	"strings"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/golang-jwt/jwt/v5"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"golang.org/x/crypto/bcrypt"

	"workops-server/internal/config"
	"workops-server/internal/middleware"
	"workops-server/internal/models"
)

type AuthHandler struct {
	DB  *pgxpool.Pool
	Cfg config.Config
}

type loginRequest struct {
	Identifier string `json:"identifier"` // email or username
	Password   string `json:"password"`
}

func (h *AuthHandler) Login(w http.ResponseWriter, r *http.Request) {
	var req loginRequest
	if err := DecodeJSON(r, &req); err != nil {
		WriteError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}
	ident := strings.ToLower(strings.TrimSpace(req.Identifier))
	if ident == "" || req.Password == "" {
		WriteError(w, http.StatusBadRequest, "identifier and password are required")
		return
	}

	var (
		userID       string
		employeeID   *string
		username     string
		email        string
		fullName     string
		designation  *string
		passwordHash string
		isActive     bool
	)

	err := h.DB.QueryRow(r.Context(), `
		SELECT u.user_id::text,
		       u.employee_id::text,
		       u.username,
		       u.email,
		       COALESCE(NULLIF(trim(concat(e.first_name, ' ', e.last_name)), ''), u.username),
		       e.designation,
		       u.password_hash,
		       u.is_active
		FROM wms.users u
		LEFT JOIN wms.employees e ON e.employee_id = u.employee_id
		WHERE lower(u.email) = $1 OR lower(u.username) = $1
		LIMIT 1
	`, ident).Scan(&userID, &employeeID, &username, &email, &fullName, &designation, &passwordHash, &isActive)
	if err == pgx.ErrNoRows {
		WriteError(w, http.StatusUnauthorized, "invalid credentials")
		return
	}
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to look up user")
		return
	}
	if !isActive {
		WriteError(w, http.StatusForbidden, "account is inactive")
		return
	}
	if err := bcrypt.CompareHashAndPassword([]byte(passwordHash), []byte(req.Password)); err != nil {
		WriteError(w, http.StatusUnauthorized, "invalid credentials")
		return
	}

	roles, perms, err := h.loadRolesAndPermissions(r, userID)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to load roles")
		return
	}

	eid := ""
	if employeeID != nil {
		eid = *employeeID
	}

	now := time.Now()
	claims := middleware.AuthClaims{
		UserID:      userID,
		EmployeeID:  eid,
		Roles:       roles,
		Permissions: perms,
		RegisteredClaims: jwt.RegisteredClaims{
			Subject:   userID,
			IssuedAt:  jwt.NewNumericDate(now),
			ExpiresAt: jwt.NewNumericDate(now.Add(h.Cfg.AccessTokenTTL)),
		},
	}

	accessToken, err := jwt.NewWithClaims(jwt.SigningMethodHS256, claims).SignedString([]byte(h.Cfg.JWTSecret))
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to sign token")
		return
	}

	rawRefresh := generateRandomHex(32)
	refreshHash := sha256Hex(rawRefresh)
	_, _ = h.DB.Exec(r.Context(), `
		INSERT INTO wms.user_sessions (user_id, refresh_token_hash, user_agent, expires_at)
		VALUES ($1::uuid, $2, $3, $4)
	`, userID, refreshHash, r.UserAgent(), now.Add(h.Cfg.RefreshTokenTTL))

	_, _ = h.DB.Exec(r.Context(), `UPDATE wms.users SET last_login_at = now() WHERE user_id = $1::uuid`, userID)

	WriteJSON(w, http.StatusOK, map[string]any{
		"access_token":  accessToken,
		"refresh_token": rawRefresh,
		"expires_in":    int(h.Cfg.AccessTokenTTL.Seconds()),
		"user": models.UserProfile{
			UserID:      userID,
			EmployeeID:  employeeID,
			Username:    username,
			Email:       email,
			FullName:    fullName,
			Designation: designation,
			Roles:       roles,
			Permissions: perms,
		},
	})
}

func (h *AuthHandler) Me(w http.ResponseWriter, r *http.Request) {
	claims, ok := middleware.GetClaims(r.Context())
	if !ok {
		WriteError(w, http.StatusUnauthorized, "unauthorized")
		return
	}

	var (
		userID      string
		employeeID  *string
		username    string
		email       string
		fullName    string
		designation *string
	)
	err := h.DB.QueryRow(r.Context(), `
		SELECT u.user_id::text,
		       u.employee_id::text,
		       u.username,
		       u.email,
		       COALESCE(NULLIF(trim(concat(e.first_name, ' ', e.last_name)), ''), u.username),
		       e.designation
		FROM wms.users u
		LEFT JOIN wms.employees e ON e.employee_id = u.employee_id
		WHERE u.user_id = $1::uuid
	`, claims.UserID).Scan(&userID, &employeeID, &username, &email, &fullName, &designation)
	if err != nil {
		WriteError(w, http.StatusNotFound, "user not found")
		return
	}

	WriteJSON(w, http.StatusOK, models.UserProfile{
		UserID:      userID,
		EmployeeID:  employeeID,
		Username:    username,
		Email:       email,
		FullName:    fullName,
		Designation: designation,
		Roles:       claims.Roles,
		Permissions: claims.Permissions,
	})
}

func (h *AuthHandler) Logout(w http.ResponseWriter, r *http.Request) {
	var body struct {
		RefreshToken string `json:"refresh_token"`
	}
	_ = DecodeJSON(r, &body)
	if body.RefreshToken != "" {
		_, _ = h.DB.Exec(r.Context(), `
			UPDATE wms.user_sessions SET revoked_at = now()
			WHERE refresh_token_hash = $1 AND revoked_at IS NULL
		`, sha256Hex(body.RefreshToken))
	}
	WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func (h *AuthHandler) Refresh(w http.ResponseWriter, r *http.Request) {
	var body struct {
		RefreshToken string `json:"refresh_token"`
	}
	if err := DecodeJSON(r, &body); err != nil || strings.TrimSpace(body.RefreshToken) == "" {
		WriteError(w, http.StatusBadRequest, "refresh_token is required")
		return
	}

	var (
		userID      string
		employeeID  *string
		username    string
		email       string
		fullName    string
		designation *string
		isActive    bool
	)
	err := h.DB.QueryRow(r.Context(), `
		SELECT u.user_id::text,
		       u.employee_id::text,
		       u.username,
		       u.email,
		       COALESCE(NULLIF(trim(concat(e.first_name, ' ', e.last_name)), ''), u.username),
		       e.designation,
		       u.is_active
		FROM wms.user_sessions s
		JOIN wms.users u ON u.user_id = s.user_id
		LEFT JOIN wms.employees e ON e.employee_id = u.employee_id
		WHERE s.refresh_token_hash = $1
		  AND s.revoked_at IS NULL
		  AND s.expires_at > now()
		LIMIT 1
	`, sha256Hex(body.RefreshToken)).Scan(&userID, &employeeID, &username, &email, &fullName, &designation, &isActive)
	if err != nil || !isActive {
		WriteError(w, http.StatusUnauthorized, "invalid or expired refresh token")
		return
	}

	roles, perms, err := h.loadRolesAndPermissions(r, userID)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to load roles")
		return
	}

	eid := ""
	if employeeID != nil {
		eid = *employeeID
	}

	now := time.Now()
	claims := middleware.AuthClaims{
		UserID:      userID,
		EmployeeID:  eid,
		Roles:       roles,
		Permissions: perms,
		RegisteredClaims: jwt.RegisteredClaims{
			Subject:   userID,
			IssuedAt:  jwt.NewNumericDate(now),
			ExpiresAt: jwt.NewNumericDate(now.Add(h.Cfg.AccessTokenTTL)),
		},
	}

	accessToken, err := jwt.NewWithClaims(jwt.SigningMethodHS256, claims).SignedString([]byte(h.Cfg.JWTSecret))
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to sign token")
		return
	}

	WriteJSON(w, http.StatusOK, map[string]any{
		"access_token":  accessToken,
		"refresh_token": body.RefreshToken,
		"expires_in":    int(h.Cfg.AccessTokenTTL.Seconds()),
		"user": models.UserProfile{
			UserID:      userID,
			EmployeeID:  employeeID,
			Username:    username,
			Email:       email,
			FullName:    fullName,
			Designation: designation,
			Roles:       roles,
			Permissions: perms,
		},
	})
}

type registerRequest struct {
	Username   string  `json:"username"`
	Email      string  `json:"email"`
	Password   string  `json:"password"`
	EmployeeID *string `json:"employee_id"`
	Role       string  `json:"role"`
}

// Register creates a new user account.
// If no users exist yet in wms.users, it allows bootstrapping the first admin user without auth.
// Otherwise, the caller must be authenticated with users.manage permission.
func (h *AuthHandler) Register(w http.ResponseWriter, r *http.Request) {
	ctx := r.Context()

	var userCount int
	if err := h.DB.QueryRow(ctx, `SELECT count(*) FROM wms.users`).Scan(&userCount); err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to check users")
		return
	}

	isBootstrap := userCount == 0
	if !isBootstrap {
		claims, ok := middleware.GetClaims(ctx)
		if !ok || !claims.HasPermission("users.manage") {
			WriteError(w, http.StatusForbidden, "only admins can register new users")
			return
		}
	}

	var req registerRequest
	if err := DecodeJSON(r, &req); err != nil {
		WriteError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}

	req.Username = strings.TrimSpace(req.Username)
	req.Email = strings.ToLower(strings.TrimSpace(req.Email))
	req.Role = strings.ToLower(strings.TrimSpace(req.Role))
	if req.Username == "" || req.Email == "" || len(req.Password) < 8 {
		WriteError(w, http.StatusBadRequest, "username, email, and password (min 8 chars) are required")
		return
	}
	if isBootstrap {
		req.Role = "admin"
	} else if req.Role == "" {
		req.Role = "employee"
	}

	hash, err := bcrypt.GenerateFromPassword([]byte(req.Password), bcrypt.DefaultCost)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to hash password")
		return
	}

	tx, err := h.DB.Begin(ctx)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to start transaction")
		return
	}
	defer tx.Rollback(ctx)

	var userID string
	err = tx.QueryRow(ctx, `
		INSERT INTO wms.users (employee_id, username, email, password_hash)
		VALUES (NULLIF($1::text, '')::uuid, $2, $3, $4)
		RETURNING user_id::text
	`, deref(req.EmployeeID), req.Username, req.Email, string(hash)).Scan(&userID)
	if err != nil {
		WriteError(w, http.StatusConflict, "username, email, or employee_id already in use")
		return
	}

	var roleID string
	if err := tx.QueryRow(ctx, `SELECT role_id::text FROM wms.roles WHERE role_name = $1`, req.Role).Scan(&roleID); err != nil {
		WriteError(w, http.StatusBadRequest, "unknown role: "+req.Role)
		return
	}

	if _, err := tx.Exec(ctx, `
		INSERT INTO wms.user_roles (user_id, role_id) VALUES ($1::uuid, $2::uuid)
	`, userID, roleID); err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to assign role")
		return
	}

	if err := tx.Commit(ctx); err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to commit user")
		return
	}

	WriteJSON(w, http.StatusCreated, map[string]any{
		"user_id":     userID,
		"username":    req.Username,
		"email":       req.Email,
		"employee_id": req.EmployeeID,
		"role":        req.Role,
	})
}

func (h *AuthHandler) ListEmployees(w http.ResponseWriter, r *http.Request) {
	rows, err := h.DB.Query(r.Context(), `
		SELECT employee_id::text, employee_code, first_name, last_name, email, phone,
		       designation, department_id::text, employment_status, is_active
		FROM wms.employees
		WHERE is_active = true
		ORDER BY first_name, last_name
	`)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to load employees")
		return
	}
	defer rows.Close()

	list := make([]models.Employee, 0)
	for rows.Next() {
		var e models.Employee
		if err := rows.Scan(
			&e.EmployeeID, &e.EmployeeCode, &e.FirstName, &e.LastName, &e.Email,
			&e.Phone, &e.Designation, &e.DepartmentID, &e.EmploymentStatus, &e.IsActive,
		); err != nil {
			WriteError(w, http.StatusInternalServerError, "failed to scan employee")
			return
		}
		list = append(list, e)
	}
	WriteJSON(w, http.StatusOK, map[string]any{"employees": list})
}

func (h *AuthHandler) loadRolesAndPermissions(r *http.Request, userID string) ([]string, []string, error) {
	roleRows, err := h.DB.Query(r.Context(), `
		SELECT r.role_name
		FROM wms.user_roles ur
		JOIN wms.roles r ON r.role_id = ur.role_id
		WHERE ur.user_id = $1::uuid
	`, userID)
	if err != nil {
		return nil, nil, err
	}
	defer roleRows.Close()

	roles := make([]string, 0)
	for roleRows.Next() {
		var name string
		if err := roleRows.Scan(&name); err == nil {
			roles = append(roles, name)
		}
	}

	permRows, err := h.DB.Query(r.Context(), `
		SELECT DISTINCT p.permission_key
		FROM wms.user_roles ur
		JOIN wms.role_permissions rp ON rp.role_id = ur.role_id
		JOIN wms.permissions p ON p.permission_id = rp.permission_id
		WHERE ur.user_id = $1::uuid
	`, userID)
	if err != nil {
		return roles, nil, err
	}
	defer permRows.Close()

	perms := make([]string, 0)
	for permRows.Next() {
		var key string
		if err := permRows.Scan(&key); err == nil {
			perms = append(perms, key)
		}
	}
	return roles, perms, nil
}

func (h *AuthHandler) ChangePassword(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	var req struct {
		CurrentPassword string `json:"current_password"`
		NewPassword     string `json:"new_password"`
	}
	if err := DecodeJSON(r, &req); err != nil {
		WriteError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}
	if len(req.NewPassword) < 8 {
		WriteError(w, http.StatusBadRequest, "new_password must be at least 8 characters")
		return
	}

	var existingHash string
	err := h.DB.QueryRow(r.Context(), `
		SELECT password_hash FROM wms.users WHERE user_id = $1::uuid AND is_active = true
	`, claims.UserID).Scan(&existingHash)
	if err != nil {
		WriteError(w, http.StatusNotFound, "user not found")
		return
	}
	if err := bcrypt.CompareHashAndPassword([]byte(existingHash), []byte(req.CurrentPassword)); err != nil {
		WriteError(w, http.StatusUnauthorized, "current password is incorrect")
		return
	}

	newHash, err := bcrypt.GenerateFromPassword([]byte(req.NewPassword), bcrypt.DefaultCost)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to hash password")
		return
	}

	_, err = h.DB.Exec(r.Context(), `
		UPDATE wms.users SET password_hash = $2, updated_at = now() WHERE user_id = $1::uuid
	`, claims.UserID, string(newHash))
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to update password")
		return
	}
	// Revoke older refresh sessions so stolen tokens cannot persist after password change.
	_, _ = h.DB.Exec(r.Context(), `
		UPDATE wms.user_sessions SET revoked_at = now()
		WHERE user_id = $1::uuid AND revoked_at IS NULL
	`, claims.UserID)

	LogAudit(r.Context(), h.DB, claims.UserID, "auth.change_password", "user", claims.UserID, nil, nil)
	WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func (h *AuthHandler) AdminResetPassword(w http.ResponseWriter, r *http.Request) {
	claims, _ := middleware.GetClaims(r.Context())
	targetUserID := chi.URLParam(r, "userId")

	var req struct {
		NewPassword string `json:"new_password"`
	}
	if err := DecodeJSON(r, &req); err != nil {
		WriteError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}
	if len(req.NewPassword) < 8 {
		WriteError(w, http.StatusBadRequest, "new_password must be at least 8 characters")
		return
	}

	newHash, err := bcrypt.GenerateFromPassword([]byte(req.NewPassword), bcrypt.DefaultCost)
	if err != nil {
		WriteError(w, http.StatusInternalServerError, "failed to hash password")
		return
	}

	tag, err := h.DB.Exec(r.Context(), `
		UPDATE wms.users SET password_hash = $2, updated_at = now() WHERE user_id = $1::uuid
	`, targetUserID, string(newHash))
	if err != nil || tag.RowsAffected() == 0 {
		WriteError(w, http.StatusNotFound, "user not found")
		return
	}
	_, _ = h.DB.Exec(r.Context(), `
		UPDATE wms.user_sessions SET revoked_at = now()
		WHERE user_id = $1::uuid AND revoked_at IS NULL
	`, targetUserID)

	LogAudit(r.Context(), h.DB, claims.UserID, "user.reset_password", "user", targetUserID, nil, nil)
	WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func generateRandomHex(nBytes int) string {
	b := make([]byte, nBytes)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}

func sha256Hex(v string) string {
	sum := sha256.Sum256([]byte(v))
	return hex.EncodeToString(sum[:])
}
