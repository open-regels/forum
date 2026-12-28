// Command forum-prepare gets the forum ready before Answer starts. Safe to repeat.
//
// Answer's own unattended installation connects to PostgreSQL without TLS, which
// Azure refuses. So this program does three things at every start:
//
//  1. Write Answer's config.yaml from the environment: TLS as asked, and no public
//     API documentation. The database password is therefore never on a shared disk.
//  2. Install Answer if the database is empty, through its installer. That listens
//     on a port that is not published.
//  3. Correct the numbering of users. Answer gives the administrator number 1
//     without telling PostgreSQL, so that the first registration would fail.
package main

import (
	"bytes"
	"database/sql"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"os/exec"
	"regexp"
	"time"

	_ "github.com/lib/pq"
)

const (
	configFile  = "/data/conf/config.yaml"
	installPort = "8081"
)

// No quotes, spaces or backslashes: the values go into a connection string in YAML.
var safe = regexp.MustCompile(`^[A-Za-z0-9._~/-]+$`)

func env(name, fallback string) string {
	value := os.Getenv(name)
	if value == "" {
		value = fallback
	}
	if value == "" {
		log.Fatalf("%s is not set", name)
	}
	return value
}

func plain(name, fallback string) string {
	value := env(name, fallback)
	if !safe.MatchString(value) {
		log.Fatalf("%s may contain only letters, digits and . _ ~ / -", name)
	}
	return value
}

func connection() string {
	c := fmt.Sprintf("host=%s port=%s user=%s password=%s dbname=%s sslmode=%s",
		plain("DB_HOST", ""), plain("DB_PORT", "5432"), plain("DB_USERNAME", ""),
		plain("DB_PASSWORD", ""), plain("DB_NAME", ""), plain("DB_SSLMODE", "verify-full"))
	if os.Getenv("DB_SSLMODE") != "disable" {
		c += " sslrootcert=" + plain("DB_SSLROOTCERT", "/etc/ssl/certs/ca-certificates.crt")
	}
	return c
}

func writeConfig(connection string) error {
	config := fmt.Sprintf(`debug: false
server:
  http:
    addr: 0.0.0.0:%s
data:
  database:
    driver: postgres
    connection: %s
  cache:
    file_path: /data/cache/cache.db
i18n:
  bundle_dir: /data/i18n
service_config:
  upload_path: /data/uploads
  clean_up_uploads: true
  clean_orphan_uploads_period_hours: 48
  purge_deleted_files_period_days: 30
swaggerui:
  show: false
ui:
  base_url: ""
  api_base_url: ""
`, plain("FORUM_LISTEN_PORT", "8080"), connection)
	if err := os.MkdirAll("/data/conf", 0o700); err != nil {
		return err
	}
	if err := os.WriteFile(configFile, []byte(config), 0o600); err != nil {
		return err
	}
	return os.Chmod(configFile, 0o600) // also when the file existed
}

func waitForDatabase(db *sql.DB) error {
	var err error
	for range 30 {
		if err = db.Ping(); err == nil {
			return nil
		}
		time.Sleep(2 * time.Second)
	}
	return err
}

func installed(db *sql.DB) (bool, error) {
	var found bool
	err := db.QueryRow(`SELECT to_regclass('public.version') IS NOT NULL`).Scan(&found)
	return found, err
}

func install() error {
	body, err := json.Marshal(map[string]any{
		"lang":                     env("LANGUAGE", "nl_NL"),
		"site_name":                env("SITE_NAME", ""),
		"site_url":                 env("SITE_URL", ""),
		"contact_email":            env("CONTACT_EMAIL", ""),
		"name":                     env("ADMIN_NAME", ""),
		"password":                 env("ADMIN_PASSWORD", ""),
		"email":                    env("ADMIN_EMAIL", ""),
		"external_content_display": env("EXTERNAL_CONTENT_DISPLAY", "ask_before_display"),
	})
	if err != nil {
		return err
	}

	installer := exec.Command("/usr/bin/answer", "init")
	installer.Env = append(os.Environ(), "INSTALL_PORT="+installPort, "AUTO_INSTALL=")
	installer.Stdout, installer.Stderr = os.Stdout, os.Stderr
	if err := installer.Start(); err != nil {
		return err
	}

	url := "http://127.0.0.1:" + installPort + "/installation/base-info"
	client := &http.Client{Timeout: 2 * time.Minute}
	for range 30 {
		time.Sleep(time.Second)
		response, err := client.Post(url, "application/json", bytes.NewReader(body))
		if err != nil {
			continue // not listening yet
		}
		answer, _ := io.ReadAll(response.Body)
		_ = response.Body.Close()
		if response.StatusCode != http.StatusOK {
			_ = installer.Process.Kill()
			return fmt.Errorf("the installer refused: %s", answer)
		}
		return installer.Wait() // it stops by itself after a second
	}
	_ = installer.Process.Kill()
	return fmt.Errorf("the installer did not start")
}

func main() {
	log.SetFlags(0)
	log.SetPrefix("[prepare] ")

	c := connection()
	if err := writeConfig(c); err != nil {
		log.Fatal(err)
	}
	db, err := sql.Open("postgres", c)
	if err != nil {
		log.Fatal(err)
	}
	if err := waitForDatabase(db); err != nil {
		log.Fatalf("no connection to the database: %v", err)
	}
	done, err := installed(db)
	if err != nil {
		log.Fatal(err)
	}
	if done {
		log.Print("the database is already installed")
	} else if err := install(); err != nil {
		log.Fatal(err)
	}
	if _, err := db.Exec(`SELECT setval(pg_get_serial_sequence('"user"', 'id'), GREATEST((SELECT max(id) FROM "user"), (SELECT last_value FROM "user_id_seq")))`); err != nil {
		log.Fatalf("numbering of users: %v", err)
	}
	log.Print("ready")
}
