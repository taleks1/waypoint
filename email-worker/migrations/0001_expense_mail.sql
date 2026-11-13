CREATE TABLE IF NOT EXISTS expense_mail (
 id TEXT PRIMARY KEY,
 owner_hash TEXT NOT NULL,
 sender_hash TEXT NOT NULL,
 payload_hash TEXT NOT NULL,
 recipient_count INTEGER NOT NULL CHECK (recipient_count BETWEEN 1 AND 20),
 created_at INTEGER NOT NULL,
 attempt_at INTEGER NOT NULL,
 attempts INTEGER NOT NULL,
 status TEXT NOT NULL CHECK (status IN ('pending','failed','accepted'))
);
CREATE INDEX IF NOT EXISTS expense_mail_owner_day ON expense_mail(owner_hash,created_at);
CREATE INDEX IF NOT EXISTS expense_mail_sender_day ON expense_mail(sender_hash,created_at);
CREATE INDEX IF NOT EXISTS expense_mail_day ON expense_mail(created_at);
