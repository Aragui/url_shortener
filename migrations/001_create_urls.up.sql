CREATE TABLE IF NOT EXISTS urls (
    code         TEXT        PRIMARY KEY CHECK (btrim(code) <> ''),
    original_url TEXT        NOT NULL CHECK (original_url ~* '^https?://' AND char_length(original_url) <= 2048),
    created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at   TIMESTAMPTZ CHECK (expires_at IS NULL OR expires_at > created_at),
    clicks       BIGINT      NOT NULL DEFAULT 0 CHECK (clicks >= 0)
);

CREATE INDEX IF NOT EXISTS idx_urls_expires_at
    ON urls (expires_at)
    WHERE expires_at IS NOT NULL;
