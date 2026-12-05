-- =============================================================
-- Playboxd: estrutura do banco de dados (PostgreSQL / Neon)
-- =============================================================
-- Reflete o banco de produção em 2026-11-08.
-- Tabelas *_old# são backups manuais e não fazem parte da estrutura.
--
-- Recriar o banco do zero:
--   psql "$DATABASE_URL" -f schema.sql
--
-- Pode ser executado mais de uma vez: só cria o que não existe.
-- Ao mudar a estrutura do banco, atualize este arquivo junto.
-- =============================================================


-- -------------------------------------------------------------
-- Usuários
-- -------------------------------------------------------------
CREATE TABLE IF NOT EXISTS users (
  id              SERIAL PRIMARY KEY,
  username        TEXT NOT NULL,
  email           TEXT NOT NULL UNIQUE,
  -- NULL em contas criadas só com o Google
  password        TEXT,
  -- Foto da conta Google (não exibida pelo app)
  avatar_url      TEXT,
  -- NULL = inicial do nome no estilo padrão; ou 'green' | 'blue' | 'red' | 'purple'
  avatar_color    TEXT,
  created_at      TIMESTAMP DEFAULT NOW(),
  google_id       TEXT UNIQUE,
  -- Contas por e-mail só entram depois de confirmar o código
  email_verified  BOOLEAN NOT NULL DEFAULT false,
  -- false: conta criada pelo Google que ainda não escolheu o nome
  username_set    BOOLEAN NOT NULL DEFAULT true,
  -- Vai no JWT; somar 1 derruba todas as sessões (ex.: ao redefinir a senha)
  token_version   INTEGER NOT NULL DEFAULT 0,
  -- false: outros jogadores veem só nome e avatar no perfil
  profile_public  BOOLEAN NOT NULL DEFAULT true,
  -- Quando marcou "Li e concordo" com os Termos e a Privacidade.
  -- NULL em contas criadas antes do aceite obrigatório (nov/2026)
  terms_accepted_at TIMESTAMP
);

-- Migração de bancos criados antes dessas colunas
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'users' AND column_name = 'username_set'
  ) THEN
    ALTER TABLE users ADD COLUMN username_set BOOLEAN NOT NULL DEFAULT true;
    -- Contas só do Google ainda não escolheram o nome
    UPDATE users SET username_set = false
    WHERE google_id IS NOT NULL AND password IS NULL;
  END IF;
END $$;

ALTER TABLE users ADD COLUMN IF NOT EXISTS token_version INTEGER NOT NULL DEFAULT 0;
ALTER TABLE users ADD COLUMN IF NOT EXISTS avatar_color TEXT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS profile_public BOOLEAN NOT NULL DEFAULT true;
ALTER TABLE users ADD COLUMN IF NOT EXISTS terms_accepted_at TIMESTAMP;


-- -------------------------------------------------------------
-- Biblioteca (jogos de cada usuário)
-- -------------------------------------------------------------
-- game_id é o ID do jogo no IGDB.
CREATE TABLE IF NOT EXISTS library (
  id          SERIAL PRIMARY KEY,
  user_id     INTEGER REFERENCES users(id) ON DELETE CASCADE,
  game_id     INTEGER NOT NULL,
  game_name   TEXT NOT NULL,
  game_image  TEXT,  -- legado: não é mais usado pelo código (usa cover_url)
  status      TEXT NOT NULL,  -- 'playing' | 'completed' | 'dropped'
  created_at  TIMESTAMP DEFAULT NOW(),
  cover_url   TEXT,
  progress    INTEGER DEFAULT 0,
  CONSTRAINT library_user_game_unique UNIQUE (user_id, game_id)
);


-- -------------------------------------------------------------
-- Reviews
-- -------------------------------------------------------------
CREATE TABLE IF NOT EXISTS reviews (
  id           SERIAL PRIMARY KEY,
  user_id      INTEGER REFERENCES users(id) ON DELETE CASCADE,
  game_id      INTEGER NOT NULL,
  game_name    TEXT NOT NULL,
  game_image   TEXT,  -- legado: não é mais usado pelo código (usa cover_url)
  rating       INTEGER NOT NULL,
  review       TEXT,  -- legado: substituída por review_text
  created_at   TIMESTAMP DEFAULT NOW(),
  cover_url    TEXT,
  review_text  TEXT,
  -- true: oculta após denúncias de várias pessoas, até a moderação analisar
  hidden       BOOLEAN NOT NULL DEFAULT false,
  -- Uma review por usuário em cada jogo, com nota de 1 a 5
  CONSTRAINT reviews_user_game_unique UNIQUE (user_id, game_id),
  CONSTRAINT reviews_rating_range CHECK (rating BETWEEN 1 AND 5)
);

-- Migração de bancos criados antes dessas regras: apaga as reviews
-- antigas fora do padrão e cria as regras
DO $$
BEGIN
  -- Primeiro as notas inválidas, para uma duplicata válida não ser
  -- apagada no lugar de uma mais recente com nota inválida
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'reviews'::regclass AND conname = 'reviews_rating_range'
  ) THEN
    DELETE FROM reviews WHERE rating NOT BETWEEN 1 AND 5;

    ALTER TABLE reviews ADD CONSTRAINT reviews_rating_range CHECK (rating BETWEEN 1 AND 5);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'reviews'::regclass AND conname = 'reviews_user_game_unique'
  ) THEN
    -- Mais de uma review do mesmo usuário no mesmo jogo: fica só a mais recente
    DELETE FROM reviews r
    USING reviews newer
    WHERE newer.user_id = r.user_id
      AND newer.game_id = r.game_id
      AND newer.id > r.id;

    ALTER TABLE reviews ADD CONSTRAINT reviews_user_game_unique UNIQUE (user_id, game_id);
  END IF;
END $$;

ALTER TABLE reviews ADD COLUMN IF NOT EXISTS hidden BOOLEAN NOT NULL DEFAULT false;

CREATE INDEX IF NOT EXISTS idx_reviews_user_id ON reviews (user_id);


-- -------------------------------------------------------------
-- Denúncias de reviews
-- -------------------------------------------------------------
-- Uma denúncia por pessoa em cada review. Com 3 denúncias em aberto de
-- pessoas diferentes, a review fica oculta (reviews.hidden) até a análise.
CREATE TABLE IF NOT EXISTS review_reports (
  id                    SERIAL PRIMARY KEY,
  -- NULL quando o autor apagou a review depois da denúncia (o registro fica)
  review_id             INTEGER REFERENCES reviews(id) ON DELETE SET NULL,
  reporter_id           INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  reported_user_id      INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  -- 'offensive' | 'harassment' | 'sexual' | 'spam' | 'spoiler' | 'other'
  reason                TEXT NOT NULL,
  details               TEXT,
  -- Cópia do texto no momento da denúncia (o autor pode editar depois)
  review_text_snapshot  TEXT,
  -- true: já analisada pela moderação (não conta mais para ocultar)
  resolved              BOOLEAN NOT NULL DEFAULT false,
  created_at            TIMESTAMP NOT NULL DEFAULT NOW(),
  CONSTRAINT review_reports_unique UNIQUE (review_id, reporter_id)
);

CREATE INDEX IF NOT EXISTS idx_review_reports_review ON review_reports (review_id);

-- Denúncias de perfil (nome ou avatar ofensivo, se passar por outra pessoa...)
-- ficam na mesma tabela, com kind = 'user' e sem review_id.
ALTER TABLE review_reports ADD COLUMN IF NOT EXISTS kind TEXT NOT NULL DEFAULT 'review';
-- Cópia do nome de usuário no momento da denúncia (ele pode trocar depois)
ALTER TABLE review_reports ADD COLUMN IF NOT EXISTS username_snapshot TEXT;

-- Uma denúncia em aberto por pessoa contra cada perfil
CREATE UNIQUE INDEX IF NOT EXISTS review_reports_user_open_unique
  ON review_reports (reported_user_id, reporter_id)
  WHERE kind = 'user' AND resolved = false;


-- -------------------------------------------------------------
-- Bloqueios entre usuários
-- -------------------------------------------------------------
-- Quem bloqueia e quem foi bloqueado deixam de ver as reviews e o perfil
-- um do outro.
CREATE TABLE IF NOT EXISTS user_blocks (
  blocker_id  INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  blocked_id  INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at  TIMESTAMP NOT NULL DEFAULT NOW(),
  PRIMARY KEY (blocker_id, blocked_id),
  CONSTRAINT user_blocks_not_self CHECK (blocker_id <> blocked_id)
);

CREATE INDEX IF NOT EXISTS idx_user_blocks_blocked ON user_blocks (blocked_id);


-- -------------------------------------------------------------
-- Códigos enviados por e-mail (verificação e recuperação de senha)
-- -------------------------------------------------------------
-- O código fica guardado só como hash (bcrypt).
CREATE TABLE IF NOT EXISTS email_codes (
  id          SERIAL PRIMARY KEY,
  user_id     INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  purpose     TEXT NOT NULL,  -- 'verify' | 'reset'
  code_hash   TEXT NOT NULL,
  attempts    INTEGER NOT NULL DEFAULT 0,
  expires_at  TIMESTAMP NOT NULL,
  created_at  TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS email_codes_user_purpose_idx ON email_codes (user_id, purpose);
