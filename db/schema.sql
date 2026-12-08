-- The app's only table. Run by db/init.sh as an administrator, because app_rw
-- has no CREATE privilege. Must match the Item class in app/db.py.
CREATE TABLE IF NOT EXISTS items (
  id              INT          NOT NULL AUTO_INCREMENT PRIMARY KEY,
  title           VARCHAR(200) NOT NULL,
  description     TEXT         NOT NULL,
  company         VARCHAR(120) NOT NULL DEFAULT '',
  job_type        VARCHAR(20)  NOT NULL DEFAULT 'part-time',
  salary_kzt      INT          NULL,
  created_at      DATETIME     NOT NULL,
  attachment_key  VARCHAR(300) NULL,
  attachment_name VARCHAR(200) NULL,
  attachment_type VARCHAR(100) NULL
);
