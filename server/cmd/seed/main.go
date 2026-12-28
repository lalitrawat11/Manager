package main

import (
	"context"
	"log"

	"golang.org/x/crypto/bcrypt"

	"workops-server/internal/config"
	"workops-server/internal/db"
)

type devUser struct {
	EmployeeCode string
	Username     string
	Email        string
	Role         string
}

func main() {
	cfg := config.Load()
	ctx := context.Background()

	pool, err := db.Connect(ctx, cfg.DatabaseURL)
	if err != nil {
		log.Fatalf("database connection failed: %v", err)
	}
	defer pool.Close()

	const defaultPassword = "Admin@123"
	hash, err := bcrypt.GenerateFromPassword([]byte(defaultPassword), bcrypt.DefaultCost)
	if err != nil {
		log.Fatalf("bcrypt failed: %v", err)
	}

	users := []devUser{
		{EmployeeCode: "EMP-001", Username: "lalit", Email: "lalit@workops.local", Role: "admin"},
		{EmployeeCode: "EMP-002", Username: "priya", Email: "priya@workops.local", Role: "manager"},
		{EmployeeCode: "EMP-003", Username: "aarav", Email: "aarav@workops.local", Role: "employee"},
		{EmployeeCode: "EMP-004", Username: "rohan", Email: "rohan@workops.local", Role: "employee"},
		{EmployeeCode: "EMP-005", Username: "neha", Email: "neha@workops.local", Role: "employee"},
	}

	for _, u := range users {
		var empID string
		if err := pool.QueryRow(ctx, `SELECT employee_id::text FROM wms.employees WHERE employee_code = $1`, u.EmployeeCode).Scan(&empID); err != nil {
			log.Printf("skip %s: employee %s not found (run migrations/003_seed.sql first)", u.Email, u.EmployeeCode)
			continue
		}

		var userID string
		err := pool.QueryRow(ctx, `
			INSERT INTO wms.users (employee_id, username, email, password_hash)
			VALUES ($1::uuid, $2, $3, $4)
			ON CONFLICT (employee_id) DO UPDATE SET updated_at = now()
			RETURNING user_id::text
		`, empID, u.Username, u.Email, string(hash)).Scan(&userID)
		if err != nil {
			log.Printf("failed to upsert user %s: %v", u.Email, err)
			continue
		}

		_, err = pool.Exec(ctx, `
			INSERT INTO wms.user_roles (user_id, role_id)
			SELECT $1::uuid, role_id FROM wms.roles WHERE role_name = $2
			ON CONFLICT DO NOTHING
		`, userID, u.Role)
		if err != nil {
			log.Printf("failed to assign role %s to %s: %v", u.Role, u.Email, err)
			continue
		}
		log.Printf("seeded user: %s (role=%s, password=%s)", u.Email, u.Role, defaultPassword)
	}
}
