package config

import (
	"bufio"
	"fmt"
	"os"
	"strconv"
	"strings"
	"time"
)

const DefaultDevJWTSecret = "dev-insecure-secret-change-in-production"

type Config struct {
	Port            string
	Env             string
	DatabaseURL     string
	JWTSecret       string
	AccessTokenTTL  time.Duration
	RefreshTokenTTL time.Duration
	CORSOrigins     []string
	UploadDir       string
	MaxUploadBytes  int64
}

// Load reads environment variables (loading .env if present in the working dir).
func Load() Config {
	loadDotEnv(".env")

	accessMin := getEnvInt("ACCESS_TOKEN_TTL_MINUTES", 60)
	refreshDays := getEnvInt("REFRESH_TOKEN_TTL_DAYS", 14)
	maxUploadMB := getEnvInt("MAX_UPLOAD_MB", 25)

	rawOrigins := getEnv("CORS_ORIGINS", "*")
	origins := make([]string, 0)
	for _, o := range strings.Split(rawOrigins, ",") {
		if t := strings.TrimSpace(o); t != "" {
			origins = append(origins, t)
		}
	}

	return Config{
		Port:            getEnv("PORT", "8080"),
		Env:             getEnv("ENV", "development"),
		DatabaseURL:     getEnv("DATABASE_URL", "postgres://postgres:postgres@localhost:5432/workops?sslmode=disable"),
		JWTSecret:       getEnv("JWT_SECRET", DefaultDevJWTSecret),
		AccessTokenTTL:  time.Duration(accessMin) * time.Minute,
		RefreshTokenTTL: time.Duration(refreshDays) * 24 * time.Hour,
		CORSOrigins:     origins,
		UploadDir:       getEnv("UPLOAD_DIR", "./uploads"),
		MaxUploadBytes:  int64(maxUploadMB) * 1024 * 1024,
	}
}

// Validate enforces strict security invariants when running in production.
func (c Config) Validate() error {
	if strings.EqualFold(c.Env, "production") {
		if c.JWTSecret == "" || c.JWTSecret == DefaultDevJWTSecret || len(c.JWTSecret) < 32 {
			return fmt.Errorf("JWT_SECRET must be set to a strong secret (>= 32 chars) in production")
		}
		for _, o := range c.CORSOrigins {
			if o == "*" {
				return fmt.Errorf("CORS_ORIGINS cannot contain wildcard '*' in production")
			}
		}
	}
	return nil
}

func getEnv(key, fallback string) string {
	if v := strings.TrimSpace(os.Getenv(key)); v != "" {
		return v
	}
	return fallback
}

func getEnvInt(key string, fallback int) int {
	if v := strings.TrimSpace(os.Getenv(key)); v != "" {
		if n, err := strconv.Atoi(v); err == nil && n > 0 {
			return n
		}
	}
	return fallback
}

func loadDotEnv(path string) {
	f, err := os.Open(path)
	if err != nil {
		return
	}
	defer f.Close()

	scanner := bufio.NewScanner(f)
	for scanner.Scan() {
		line := strings.TrimSpace(scanner.Text())
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		k, v, ok := strings.Cut(line, "=")
		if !ok {
			continue
		}
		k = strings.TrimSpace(k)
		v = strings.Trim(strings.TrimSpace(v), `"'`)
		if k != "" && os.Getenv(k) == "" {
			_ = os.Setenv(k, v)
		}
	}
}
