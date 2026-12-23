package models

import (
	"encoding/json"
	"time"
)

type UserProfile struct {
	UserID       string   `json:"user_id"`
	EmployeeID   *string  `json:"employee_id,omitempty"`
	Username     string   `json:"username"`
	Email        string   `json:"email"`
	FullName     string   `json:"full_name"`
	Designation  *string  `json:"designation,omitempty"`
	Roles        []string `json:"roles"`
	Permissions  []string `json:"permissions"`
}

type Employee struct {
	EmployeeID       string  `json:"employee_id"`
	EmployeeCode     string  `json:"employee_code"`
	FirstName        string  `json:"first_name"`
	LastName         *string `json:"last_name,omitempty"`
	Email            *string `json:"email,omitempty"`
	Phone            *string `json:"phone,omitempty"`
	Designation      *string `json:"designation,omitempty"`
	DepartmentID     *string `json:"department_id,omitempty"`
	EmploymentStatus string  `json:"employment_status"`
	IsActive         bool    `json:"is_active"`
}

type Project struct {
	ProjectID     string    `json:"project_id"`
	ProjectCode   string    `json:"project_code"`
	ProjectName   string    `json:"project_name"`
	Description   *string   `json:"description,omitempty"`
	StartDate     *string   `json:"start_date,omitempty"`
	EndDate       *string   `json:"end_date,omitempty"`
	ProjectStatus string    `json:"project_status"`
	CreatedBy     *string   `json:"created_by,omitempty"`
	CreatedAt     time.Time `json:"created_at"`
	UpdatedAt     time.Time `json:"updated_at"`
	MemberCount   int       `json:"member_count,omitempty"`
	SiteCount     int        `json:"site_count,omitempty"`
	TaskCount     int        `json:"task_count,omitempty"`
	DoneTaskCount int        `json:"done_task_count,omitempty"`
	Members       []Employee `json:"members,omitempty"`
}

type Site struct {
	SiteID             string    `json:"site_id"`
	ProjectID          string    `json:"project_id"`
	ProjectCode        string    `json:"project_code,omitempty"`
	ProjectName        string    `json:"project_name,omitempty"`
	SiteCode           string    `json:"site_code"`
	SiteName           string    `json:"site_name"`
	Address            *string   `json:"address,omitempty"`
	City               *string   `json:"city,omitempty"`
	State              *string   `json:"state,omitempty"`
	PostalCode         *string   `json:"postal_code,omitempty"`
	Country            *string   `json:"country,omitempty"`
	Latitude           *float64  `json:"latitude,omitempty"`
	Longitude          *float64  `json:"longitude,omitempty"`
	SiteStatus         string    `json:"site_status"`
	ScheduledAt        *time.Time `json:"scheduled_at,omitempty"`
	ClientName         *string   `json:"client_name,omitempty"`
	ContactInfo        *string   `json:"contact_info,omitempty"`
	InChargeEmployeeID *string   `json:"in_charge_employee_id,omitempty"`
	CreatedAt          time.Time `json:"created_at"`
	UpdatedAt          time.Time `json:"updated_at"`
	TaskCount          int        `json:"task_count,omitempty"`
	VisitCount         int        `json:"visit_count,omitempty"`
	Members            []Employee `json:"members,omitempty"`
}

type SiteVisit struct {
	VisitID    string     `json:"visit_id"`
	SiteID     string     `json:"site_id"`
	SiteName   string     `json:"site_name,omitempty"`
	ProjectCode string    `json:"project_code,omitempty"`
	VisitedAt  time.Time  `json:"visited_at"`
	Purpose    string     `json:"purpose"`
	Notes      *string    `json:"notes,omitempty"`
	LoggedBy   *string    `json:"logged_by,omitempty"`
	Visitors   []Employee `json:"visitors,omitempty"`
	CreatedAt  time.Time  `json:"created_at"`
}

type Task struct {
	TaskID         string     `json:"task_id"`
	ProjectID      string     `json:"project_id"`
	ProjectCode    string     `json:"project_code,omitempty"`
	ProjectName    string     `json:"project_name,omitempty"`
	SiteID         *string    `json:"site_id,omitempty"`
	SiteName       *string    `json:"site_name,omitempty"`
	ParentTaskID   *string    `json:"parent_task_id,omitempty"`
	TaskCode       string     `json:"task_code"`
	Title          string     `json:"title"`
	Description    *string    `json:"description,omitempty"`
	Priority       string     `json:"priority"`
	TaskStatus     string     `json:"task_status"`
	StartDate      *string    `json:"start_date,omitempty"`
	DueDate        *string    `json:"due_date,omitempty"`
	CompletedAt    *time.Time `json:"completed_at,omitempty"`
	ElapsedMinutes int        `json:"elapsed_minutes"`
	Version         int        `json:"version"`
	CreatedBy       *string    `json:"created_by,omitempty"`
	CreatedByName   string     `json:"created_by_name,omitempty"`
	CreatedAt       time.Time  `json:"created_at"`
	UpdatedAt      time.Time  `json:"updated_at"`
	CommentCount    int        `json:"comment_count,omitempty"`
	AttachmentCount int        `json:"attachment_count,omitempty"`
	Assignees       []Employee `json:"assignees,omitempty"`
}

type TaskComment struct {
	CommentID       string           `json:"comment_id"`
	TaskID          string           `json:"task_id"`
	ParentCommentID *string          `json:"parent_comment_id,omitempty"`
	EmployeeID      *string          `json:"employee_id,omitempty"`
	AuthorName      string           `json:"author_name,omitempty"`
	CommentText     string           `json:"comment_text"`
	ContentDelta    json.RawMessage  `json:"content_delta,omitempty"`
	Attachments     []TaskAttachment `json:"attachments,omitempty"`
	CreatedAt       time.Time        `json:"created_at"`
	UpdatedAt       time.Time        `json:"updated_at"`
}

type TaskAttachment struct {
	AttachmentID  string    `json:"attachment_id"`
	TaskID        string    `json:"task_id"`
	CommentID     *string   `json:"comment_id,omitempty"`
	FileName      string    `json:"file_name"`
	FilePath      string    `json:"file_path"`
	MimeType      *string   `json:"mime_type,omitempty"`
	FileSizeBytes *int64    `json:"file_size_bytes,omitempty"`
	UploadedBy    *string   `json:"uploaded_by,omitempty"`
	UploadedAt    time.Time `json:"uploaded_at"`
}

type TaskTimeLog struct {
	LogID      string    `json:"log_id"`
	TaskID     string    `json:"task_id"`
	EmployeeID *string   `json:"employee_id,omitempty"`
	Minutes    int       `json:"minutes"`
	Note       *string   `json:"note,omitempty"`
	LoggedAt   time.Time `json:"logged_at"`
}
