package router

import (
	"net/http"
	"time"

	"github.com/go-chi/chi/v5"
	chimw "github.com/go-chi/chi/v5/middleware"
	"github.com/jackc/pgx/v5/pgxpool"

	"workops-server/internal/config"
	"workops-server/internal/handlers"
	"workops-server/internal/middleware"
)

func New(pool *pgxpool.Pool, cfg config.Config) http.Handler {
	r := chi.NewRouter()

	r.Use(chimw.RequestID)
	r.Use(chimw.RealIP)
	r.Use(chimw.Logger)
	r.Use(chimw.Recoverer)
	r.Use(chimw.Timeout(30 * time.Second))
	r.Use(middleware.CORS(cfg.CORSOrigins))

	authH := &handlers.AuthHandler{DB: pool, Cfg: cfg}
	projH := &handlers.ProjectHandler{DB: pool}
	siteH := &handlers.SiteHandler{DB: pool}
	taskH := &handlers.TaskHandler{DB: pool}
	attH := &handlers.AttachmentHandler{DB: pool, Cfg: cfg}
	notifH := &handlers.NotificationHandler{DB: pool}
	adminH := &handlers.AdminHandler{DB: pool}
	homeH := &handlers.HomeHandler{DB: pool}
	repH := &handlers.ReportHandler{DB: pool}
	searchH := &handlers.SearchHandler{DB: pool}

	r.Get("/health", func(w http.ResponseWriter, r *http.Request) {
		if err := pool.Ping(r.Context()); err != nil {
			handlers.WriteError(w, http.StatusServiceUnavailable, "database unreachable")
			return
		}
		handlers.WriteJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	})

	r.Route("/api/v1", func(api chi.Router) {
		// Public auth endpoints (rate limited per IP)
		authLimit := middleware.RateLimitByIP(12, time.Minute)
		api.With(authLimit).Post("/auth/login", authH.Login)
		api.Post("/auth/refresh", authH.Refresh)
		api.Post("/auth/logout", authH.Logout)
		api.With(authLimit).Post("/auth/register", authH.Register) // Bootstrap first admin only; otherwise requires auth

		// Protected endpoints
		api.Group(func(priv chi.Router) {
			priv.Use(middleware.Authenticate(cfg.JWTSecret))

			priv.Get("/auth/me", authH.Me)
			priv.Post("/auth/change-password", authH.ChangePassword)
			priv.With(middleware.RequirePermission("users.manage")).Get("/users", adminH.ListUsers)
			priv.With(middleware.RequirePermission("users.manage")).Post("/users", authH.Register)
			priv.With(middleware.RequirePermission("users.manage")).Patch("/users/{userId}", adminH.UpdateUser)
			priv.With(middleware.RequirePermission("users.manage")).Post("/users/{userId}/reset-password", authH.AdminResetPassword)
			priv.Get("/employees", authH.ListEmployees)
			priv.With(middleware.RequirePermission("users.manage")).Post("/employees", adminH.CreateEmployee)
			priv.With(middleware.RequirePermission("users.manage")).Patch("/employees/{employeeId}", adminH.UpdateEmployee)
			priv.Get("/departments", adminH.ListDepartments)
			priv.With(middleware.RequirePermission("users.manage")).Post("/departments", adminH.CreateDepartment)
			priv.With(middleware.RequirePermission("users.manage")).Get("/audit-logs", adminH.ListAuditLogs)

			// Notifications
			priv.Get("/notifications", notifH.List)
			priv.Post("/notifications/read-all", notifH.MarkAllRead)
			priv.Post("/notifications/{notificationId}/read", notifH.MarkRead)

			priv.Get("/home", homeH.Get)
			priv.Get("/search", searchH.Search)

			// Projects
			priv.With(middleware.RequirePermission("projects.read")).Get("/projects", projH.List)
			priv.With(middleware.RequirePermission("projects.write")).Post("/projects", projH.Create)
			priv.With(middleware.RequirePermission("projects.write")).Patch("/projects/{projectId}", projH.Patch)
			priv.With(middleware.RequirePermission("projects.write")).Post("/projects/{projectId}/members", projH.ToggleMember)

			// Sites & Visits
			priv.With(middleware.RequirePermission("sites.read")).Get("/sites", siteH.List)
			priv.With(middleware.RequirePermission("sites.write")).Post("/sites", siteH.Create)
			priv.With(middleware.RequirePermission("sites.write")).Patch("/sites/{siteId}", siteH.Patch)
			priv.With(middleware.RequirePermission("sites.write")).Post("/sites/{siteId}/members", siteH.ToggleMember)
			priv.With(middleware.RequirePermission("sites.read")).Get("/sites/{siteId}/visits", siteH.ListVisits)
			priv.With(middleware.RequirePermission("tasks.write")).Post("/sites/{siteId}/visits", siteH.CreateVisit)

			// Tasks, Time Logs, Comments & Comment Attachments
			priv.With(middleware.RequirePermission("tasks.read")).Get("/tasks", taskH.List)
			priv.With(middleware.RequirePermission("tasks.write")).Post("/tasks", taskH.Create)
			priv.With(middleware.RequirePermission("tasks.write")).Patch("/tasks/{taskId}", taskH.Patch)
			priv.With(middleware.RequirePermission("tasks.write")).Post("/tasks/{taskId}/assignments", taskH.ToggleAssignment)
			priv.With(middleware.RequirePermission("tasks.write")).Post("/tasks/{taskId}/time", taskH.LogTime)
			priv.With(middleware.RequirePermission("tasks.read")).Get("/tasks/{taskId}/comments", taskH.ListComments)
			priv.With(middleware.RequirePermission("tasks.write")).Post("/tasks/{taskId}/comments", taskH.AddComment)
			priv.With(middleware.RequirePermission("tasks.write")).Patch("/tasks/{taskId}/comments/{commentId}", taskH.UpdateComment)
			priv.With(middleware.RequirePermission("tasks.write")).Delete("/tasks/{taskId}/comments/{commentId}", taskH.DeleteComment)
			priv.With(middleware.RequirePermission("tasks.write")).Post("/tasks/{taskId}/comments/{commentId}/attachments", attH.UploadCommentAttachment)
			priv.With(middleware.RequirePermission("tasks.read")).Get("/attachments/{attachmentId}", attH.Download)
			priv.With(middleware.RequirePermission("tasks.write")).Delete("/attachments/{attachmentId}", attH.Delete)

			// Reports
			priv.With(middleware.RequirePermission("reports.read")).Get("/reports/overview", repH.Overview)
			priv.With(middleware.RequirePermission("reports.read")).Get("/reports/workload", repH.Workload)
			priv.With(middleware.RequirePermission("reports.read")).Get("/reports/projects", repH.Projects)
			priv.With(middleware.RequirePermission("reports.read")).Get("/reports/site-visits", repH.SiteVisits)
		})
	})

	return r
}
