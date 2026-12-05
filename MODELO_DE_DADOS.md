# Modelo de Dados — Playboxd

Banco **PostgreSQL** (hospedado no Neon), acessado apenas pelo backend Node.js em [`backend/backend/server.js`](backend/backend/server.js).
O script completo de criação e migração está em [`backend/backend/schema.sql`](backend/backend/schema.sql).

## Diagrama entidade-relacionamento

```mermaid
erDiagram
    USERS ||--o{ LIBRARY : "tem na biblioteca"
    USERS ||--o{ REVIEWS : "escreve"
    USERS ||--o{ EMAIL_CODES : "recebe"
    USERS ||--o{ REVIEW_REPORTS : "denuncia"
    REVIEWS |o--o{ REVIEW_REPORTS : "recebe denúncias"
    USERS ||--o{ USER_BLOCKS : "bloqueia"
    IGDB_GAME ||--o{ LIBRARY : "referenciado por game_id"
    IGDB_GAME ||--o{ REVIEWS : "referenciado por game_id"

    USERS {
        int id PK
        text username
        text email UK
        text password "hash bcrypt; nulo em contas Google"
        text google_id UK
        text avatar_url
        text avatar_color "green, blue, red, purple ou nulo"
        boolean email_verified
        boolean username_set
        int token_version
        boolean profile_public "falso = perfil privado"
        timestamp terms_accepted_at "aceite dos termos"
        timestamp created_at
    }

    LIBRARY {
        int id PK
        int user_id FK
        int game_id "ID do jogo na IGDB"
        text game_name
        text cover_url
        text status "playing, completed, dropped"
        int progress
        timestamp created_at
    }

    REVIEWS {
        int id PK
        int user_id FK
        int game_id "ID do jogo na IGDB"
        text game_name
        text cover_url
        int rating "1 a 5"
        text review_text "até 2000 caracteres"
        boolean hidden "oculta após 3 denúncias"
        timestamp created_at
    }

    EMAIL_CODES {
        int id PK
        int user_id FK
        text purpose "verify ou reset"
        text code_hash
        int attempts
        timestamp expires_at
        timestamp created_at
    }

    REVIEW_REPORTS {
        int id PK
        int review_id FK "nulo se a review foi apagada"
        int reporter_id FK
        int reported_user_id FK
        text reason
        text details
        text review_text_snapshot
        text kind "review ou user"
        boolean resolved
        timestamp created_at
    }

    USER_BLOCKS {
        int blocker_id PK, FK
        int blocked_id PK, FK
        timestamp created_at
    }

    IGDB_GAME {
        int id PK "entidade externa (API IGDB)"
        text name
        text cover
        text platforms
    }
```

> **IGDB_GAME não é uma tabela do banco.** Os jogos vêm da API externa [IGDB](https://api-docs.igdb.com/) (Twitch).
> O banco guarda só o `game_id` e uma cópia do nome e da capa (`game_name`, `cover_url`) para exibir a biblioteca e as reviews sem consultar a API.

## Diagrama no dbdiagram.io

- [Versão atual](https://dbdiagram.io/d/Modelo-de-dados-Playboxd-6af1b223f837a113b8187619)
- [Primeira versão](https://dbdiagram.io/d/6ab2ced70f25a52d01d837f3)

## Relacionamentos

| Relacionamento | Cardinalidade | Regra |
| --- | --- | --- |
| `users` → `library` | 1 : N | Um usuário tem vários jogos na biblioteca; cada jogo aparece **uma vez** por usuário (`UNIQUE (user_id, game_id)`) |
| `users` → `reviews` | 1 : N | Um usuário escreve várias reviews; **uma** por jogo (`UNIQUE (user_id, game_id)`) |
| `users` → `email_codes` | 1 : N | Códigos de verificação de e-mail e de recuperação de senha |
| `users` → `review_reports` | 1 : N | Um usuário denuncia várias reviews; **uma** denúncia por review (`UNIQUE (review_id, reporter_id)`) |
| `reviews` → `review_reports` | 1 : N | Com 3 denúncias em aberto de pessoas diferentes, a review fica oculta (`hidden`) até a moderação analisar |
| `users` → `user_blocks` | N : N | Bloqueio entre usuários; os dois deixam de ver as reviews e o perfil um do outro |
| Exclusão de conta | — | `ON DELETE CASCADE`: apagar o usuário apaga biblioteca, reviews, códigos, denúncias e bloqueios |

## Dicionário de dados

### `users` — contas
| Coluna | Tipo | Restrição | Descrição |
| --- | --- | --- | --- |
| `id` | SERIAL | PK | Identificador |
| `username` | TEXT | NOT NULL | Nome exibido no app |
| `email` | TEXT | NOT NULL, UNIQUE | E-mail de login |
| `password` | TEXT | — | Hash bcrypt da senha; nulo em contas só com Google |
| `google_id` | TEXT | UNIQUE | ID da conta Google, quando usa login Google |
| `avatar_url` | TEXT | — | Foto da conta Google (reservado) |
| `avatar_color` | TEXT | — | Cor do avatar: `green`, `blue`, `red`, `purple` ou nulo (inicial padrão) |
| `email_verified` | BOOLEAN | NOT NULL, padrão `false` | Contas por e-mail só entram após confirmar o código |
| `username_set` | BOOLEAN | NOT NULL, padrão `true` | `false` quando a conta Google ainda não escolheu o nome |
| `token_version` | INTEGER | NOT NULL, padrão `0` | Vai no token JWT; somar 1 encerra todas as sessões (ex.: ao redefinir a senha) |
| `profile_public` | BOOLEAN | NOT NULL, padrão `true` | `false` deixa o perfil privado: outros jogadores veem só o nome e o avatar |
| `terms_accepted_at` | TIMESTAMP | — | Quando o usuário aceitou os Termos de Uso e a Política de Privacidade; nulo em contas anteriores ao aceite obrigatório (nov/2026) |
| `created_at` | TIMESTAMP | padrão `NOW()` | Data de cadastro |

### `library` — biblioteca de jogos
| Coluna | Tipo | Restrição | Descrição |
| --- | --- | --- | --- |
| `id` | SERIAL | PK | Identificador |
| `user_id` | INTEGER | FK → `users.id` | Dono da biblioteca |
| `game_id` | INTEGER | NOT NULL | ID do jogo na IGDB |
| `game_name` | TEXT | NOT NULL | Nome do jogo (cópia) |
| `cover_url` | TEXT | — | Capa do jogo (cópia) |
| `status` | TEXT | NOT NULL | `playing`, `completed` ou `dropped` |
| `progress` | INTEGER | padrão `0` | Progresso do jogo |
| `created_at` | TIMESTAMP | padrão `NOW()` | Data em que foi adicionado |

### `reviews` — avaliações
| Coluna | Tipo | Restrição | Descrição |
| --- | --- | --- | --- |
| `id` | SERIAL | PK | Identificador |
| `user_id` | INTEGER | FK → `users.id` | Autor |
| `game_id` | INTEGER | NOT NULL | ID do jogo na IGDB |
| `game_name` | TEXT | NOT NULL | Nome do jogo (cópia) |
| `cover_url` | TEXT | — | Capa do jogo (cópia) |
| `rating` | INTEGER | NOT NULL, `CHECK 1–5` | Nota |
| `review_text` | TEXT | — | Texto da review (até 2000 caracteres, validado na API) |
| `hidden` | BOOLEAN | NOT NULL, padrão `false` | `true` quando a review recebe 3 denúncias em aberto; só o autor continua vendo |
| `created_at` | TIMESTAMP | padrão `NOW()` | Data da review |

### `email_codes` — códigos por e-mail
| Coluna | Tipo | Restrição | Descrição |
| --- | --- | --- | --- |
| `id` | SERIAL | PK | Identificador |
| `user_id` | INTEGER | NOT NULL, FK → `users.id` | Dono do código |
| `purpose` | TEXT | NOT NULL | `verify` (confirmar e-mail) ou `reset` (redefinir senha) |
| `code_hash` | TEXT | NOT NULL | Hash do código de 6 dígitos (o código nunca é salvo em texto) |
| `attempts` | INTEGER | NOT NULL, padrão `0` | Tentativas erradas |
| `expires_at` | TIMESTAMP | NOT NULL | Validade do código |
| `created_at` | TIMESTAMP | NOT NULL, padrão `NOW()` | Data de envio |

### `review_reports` — denúncias de reviews
| Coluna | Tipo | Restrição | Descrição |
| --- | --- | --- | --- |
| `id` | SERIAL | PK | Identificador |
| `review_id` | INTEGER | FK → `reviews.id` (ON DELETE SET NULL) | Review denunciada; nula se o autor apagou depois |
| `reporter_id` | INTEGER | NOT NULL, FK → `users.id` | Quem denunciou |
| `reported_user_id` | INTEGER | NOT NULL, FK → `users.id` | Autor da review denunciada |
| `reason` | TEXT | NOT NULL | Review: `offensive`, `harassment`, `sexual`, `spam`, `spoiler` ou `other`. Perfil: `offensive_name`, `impersonation`, `harassment`, `spam` ou `other` |
| `details` | TEXT | — | Detalhes opcionais (até 500 caracteres) |
| `review_text_snapshot` | TEXT | — | Cópia do texto da review no momento da denúncia |
| `kind` | TEXT | NOT NULL, padrão `review` | `review` (denúncia de review) ou `user` (denúncia de perfil, sem `review_id`) |
| `username_snapshot` | TEXT | — | Denúncia de perfil: nome de usuário no momento da denúncia |
| `resolved` | BOOLEAN | NOT NULL, padrão `false` | `true` depois da análise da moderação |
| `created_at` | TIMESTAMP | NOT NULL, padrão `NOW()` | Data da denúncia |

### `user_blocks` — bloqueios
| Coluna | Tipo | Restrição | Descrição |
| --- | --- | --- | --- |
| `blocker_id` | INTEGER | PK, FK → `users.id` | Quem bloqueou |
| `blocked_id` | INTEGER | PK, FK → `users.id`, diferente de `blocker_id` | Quem foi bloqueado |
| `created_at` | TIMESTAMP | NOT NULL, padrão `NOW()` | Data do bloqueio |

## Índices

| Índice | Tabela | Colunas | Finalidade |
| --- | --- | --- | --- |
| `library_user_game_unique` | `library` | `user_id, game_id` | Impede jogo repetido na biblioteca |
| `reviews_user_game_unique` | `reviews` | `user_id, game_id` | Uma review por jogo |
| `idx_reviews_user_id` | `reviews` | `user_id` | Listar as reviews de um usuário |
| `email_codes_user_purpose_idx` | `email_codes` | `user_id, purpose` | Buscar o código ativo do usuário |
| `review_reports_unique` | `review_reports` | `review_id, reporter_id` | Uma denúncia por pessoa em cada review |
| `idx_review_reports_review` | `review_reports` | `review_id` | Contar as denúncias de uma review |
| `idx_user_blocks_blocked` | `user_blocks` | `blocked_id` | Achar quem bloqueou o usuário |
| `review_reports_user_open_unique` | `review_reports` | `reported_user_id, reporter_id` (só `kind = user` em aberto) | Uma denúncia em aberto por pessoa contra cada perfil |

> Colunas legadas ainda presentes no banco e não usadas pelo código: `library.game_image`, `reviews.game_image` e `reviews.review` (substituídas por `cover_url` e `review_text`).
