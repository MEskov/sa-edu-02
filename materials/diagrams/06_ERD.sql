-- ERD AI-тьютора (EDU-02), PostgreSQL
-- Сущности ключевого сценария «вопрос → ответ со ссылкой» + эскалация

CREATE TABLE course (
  course_id      uuid PRIMARY KEY,
  lms_course_id  varchar(64)  NOT NULL UNIQUE,
  title          varchar(255) NOT NULL,
  tutor_enabled  boolean      NOT NULL DEFAULT false,
  starts_on      date         NOT NULL,
  ends_on        date         NOT NULL
);

CREATE TABLE consent (
  consent_id      uuid PRIMARY KEY,
  course_id       uuid        NOT NULL REFERENCES course(course_id),
  lms_user_id     varchar(64) NOT NULL,
  policy_version  varchar(16) NOT NULL,
  granted_at      timestamp   NOT NULL,
  revoked_at      timestamp
);

CREATE TABLE material (
  material_id      uuid PRIMARY KEY,
  course_id        uuid         NOT NULL REFERENCES course(course_id),
  lms_material_id  varchar(64)  NOT NULL UNIQUE,
  title            varchar(255) NOT NULL,
  material_type    varchar(16)  NOT NULL CHECK (material_type IN ('lecture','assignment','solution','info')),
  is_closed        boolean      NOT NULL DEFAULT false,  -- решения и ключи: в индекс не попадают
  current_version  integer      NOT NULL,
  status           varchar(16)  NOT NULL CHECK (status IN ('active','removed')),
  updated_at       timestamp    NOT NULL
);

CREATE TABLE material_fragment (
  fragment_id  uuid PRIMARY KEY,
  material_id  uuid         NOT NULL REFERENCES material(material_id),
  version      integer      NOT NULL,
  seq_no       integer      NOT NULL,
  text         text         NOT NULL,
  anchor       varchar(255) NOT NULL,  -- ссылка на раздел / страницу материала
  is_active    boolean      NOT NULL DEFAULT true
);

CREATE TABLE dialog (
  dialog_id    uuid PRIMARY KEY,
  course_id    uuid        NOT NULL REFERENCES course(course_id),
  consent_id   uuid        NOT NULL REFERENCES consent(consent_id),
  lms_user_id  varchar(64) NOT NULL,
  started_at   timestamp   NOT NULL,
  deleted_at   timestamp
);

CREATE TABLE message (
  message_id  uuid PRIMARY KEY,
  dialog_id   uuid        NOT NULL REFERENCES dialog(dialog_id),
  author      varchar(8)  NOT NULL CHECK (author IN ('student','tutor')),
  text        text        NOT NULL,
  mode        varchar(16) CHECK (mode IN ('normal','hint_only','no_source')),  -- только для ответов тьютора
  created_at  timestamp   NOT NULL
);

CREATE TABLE message_source (
  message_id   uuid     NOT NULL REFERENCES message(message_id),
  fragment_id  uuid     NOT NULL REFERENCES material_fragment(fragment_id),
  rank         smallint NOT NULL,
  PRIMARY KEY (message_id, fragment_id)
);

CREATE TABLE feedback (
  feedback_id         uuid PRIMARY KEY,
  message_id          uuid        NOT NULL REFERENCES message(message_id),
  author_lms_user_id  varchar(64) NOT NULL,
  author_role         varchar(16) NOT NULL CHECK (author_role IN ('student','teacher')),
  feedback_type       varchar(16) NOT NULL CHECK (feedback_type IN ('helpful','not_helpful','error')),
  comment             text,
  created_at          timestamp   NOT NULL
);

CREATE TABLE escalation (
  escalation_id         uuid PRIMARY KEY,
  message_id            uuid        NOT NULL UNIQUE REFERENCES message(message_id),  -- вопрос студента
  reason                varchar(16) NOT NULL CHECK (reason IN ('no_source','user_request','access_error')),
  status                varchar(16) NOT NULL CHECK (status IN ('new','in_progress','answered','closed')),
  assignee_lms_user_id  varchar(64),
  answer_text           text,
  created_at            timestamp   NOT NULL,
  answered_at           timestamp
);

-- Отдельное append-only хранилище: без внешних ключей, без UPDATE/DELETE
CREATE TABLE audit_event (
  event_id           bigint PRIMARY KEY,
  occurred_at        timestamp   NOT NULL,
  actor_lms_user_id  varchar(64) NOT NULL,
  actor_role         varchar(16) NOT NULL,
  action             varchar(32) NOT NULL,  -- consent_granted, consent_revoked, question, access_check_failed, dialog_viewed ...
  course_id          uuid,
  object_type        varchar(32),
  object_id          uuid,
  details            jsonb
);
