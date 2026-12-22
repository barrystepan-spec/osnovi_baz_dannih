-- Этап 5. PostgreSQL 15+. Новая учебная база, запуск один раз.
-- Пять предметных таблиц; журнал операций является неизменяемым источником событий.
BEGIN;
CREATE SCHEMA pvz;
SET search_path = pvz, pg_temp;

CREATE TABLE parcel_status (
  code TEXT PRIMARY KEY,
  name TEXT NOT NULL UNIQUE,
  sort_order SMALLINT NOT NULL UNIQUE CHECK(sort_order>0)
);
INSERT INTO parcel_status (code,name,sort_order) VALUES
 ('accepted','Принята',1),
 ('stored','На хранении',2),
 ('issued','Выдана',3),
 ('returned','Возвращена отправителю',4),
 ('disposed','Утилизирована',5),
 ('problem','Проблемная',6);

CREATE TABLE storage_cell (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  number VARCHAR(20) NOT NULL UNIQUE,
  size_code CHAR(1) NOT NULL CHECK(size_code IN ('S','M','L')),
  zone VARCHAR(40) NOT NULL,
  is_faulty BOOLEAN NOT NULL DEFAULT FALSE
);
CREATE TABLE pvz_operator (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  full_name VARCHAR(150) NOT NULL,
  login VARCHAR(60) NOT NULL UNIQUE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  role_code VARCHAR(15) NOT NULL DEFAULT 'operator'
    CHECK(role_code IN ('operator','admin'))
);
CREATE TABLE parcel (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  track_number VARCHAR(50) NOT NULL UNIQUE,
  recipient_name VARCHAR(150) NOT NULL,
  recipient_phone VARCHAR(30) NOT NULL,
  weight_kg NUMERIC(8,3) CHECK(weight_kg>0),
  size_code CHAR(1) CHECK(size_code IN ('S','M','L')),
  received_at TIMESTAMPTZ NOT NULL,
  status_code TEXT NOT NULL DEFAULT 'accepted'
    REFERENCES parcel_status(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  cell_id BIGINT UNIQUE REFERENCES storage_cell(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT chk_storage_consistency CHECK(
    (status_code='stored' AND cell_id IS NOT NULL) OR
    (status_code<>'stored' AND cell_id IS NULL)
  ),
  CONSTRAINT chk_track_not_blank CHECK(length(trim(track_number))>0)
);
CREATE TABLE parcel_operation (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  parcel_id BIGINT NOT NULL REFERENCES parcel(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  operator_id BIGINT NOT NULL REFERENCES pvz_operator(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  operation_type VARCHAR(15) NOT NULL
    CHECK(operation_type IN ('receive','place','issue','return','dispose','problem')),
  operated_at TIMESTAMPTZ NOT NULL,
  cell_id BIGINT REFERENCES storage_cell(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  comment TEXT,
  CONSTRAINT chk_placement_cell CHECK(
    (operation_type='place' AND cell_id IS NOT NULL) OR
    (operation_type<>'place' AND cell_id IS NULL)
  )
);

-- Индексы по операциям поиска. UNIQUE автоматически создаёт B-tree.
CREATE INDEX idx_parcel_status ON parcel(status_code);
CREATE INDEX idx_operation_parcel_time ON parcel_operation(parcel_id,operated_at DESC,id DESC);
CREATE INDEX idx_operation_kind_time ON parcel_operation(operation_type,operated_at);
CREATE INDEX idx_operation_operator_time ON parcel_operation(operator_id,operated_at DESC);
CREATE INDEX idx_cell_zone ON storage_cell(zone);

-- Случайное изменение статуса или ячейки вне журнала отклоняется.
-- Это дисциплина записи; для строгой безопасности нужны права на таблицы и функции.
CREATE FUNCTION guard_parcel_update() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path=pvz,pg_temp AS $$
BEGIN
 IF NEW.status_code IS DISTINCT FROM OLD.status_code OR
    NEW.cell_id IS DISTINCT FROM OLD.cell_id OR
    NEW.received_at IS DISTINCT FROM OLD.received_at THEN
   IF current_setting('pvz.workflow_write',true) IS DISTINCT FROM 'yes' THEN
     RAISE EXCEPTION 'Change parcel status/cell using an operation, not UPDATE';
   END IF;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER trg_guard_parcel BEFORE UPDATE ON parcel
FOR EACH ROW EXECUTE FUNCTION guard_parcel_update();

-- Состояние изменяется вместе с INSERT события: при ошибке откатывается всё.
CREATE FUNCTION apply_parcel_operation() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path=pvz,pg_temp AS $$
DECLARE
 p parcel%ROWTYPE;
 c storage_cell%ROWTYPE;
 active_operator BOOLEAN;
 last_at TIMESTAMPTZ;
 BEGIN
 SELECT * INTO p FROM parcel WHERE id=NEW.parcel_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Unknown parcel'; END IF;
 SELECT is_active INTO active_operator FROM pvz_operator WHERE id=NEW.operator_id;
 IF active_operator IS DISTINCT FROM TRUE THEN
   RAISE EXCEPTION 'Operator is inactive or missing';
 END IF;
 IF NEW.operated_at<p.received_at THEN
   RAISE EXCEPTION 'Operation before parcel reception';
 END IF;
 SELECT MAX(operated_at) INTO last_at
 FROM parcel_operation WHERE parcel_id=NEW.parcel_id;
 IF last_at IS NOT NULL AND NEW.operated_at<last_at THEN
   RAISE EXCEPTION 'Operation time is older than preceding event';
 END IF;
 IF NEW.operation_type='receive' THEN
   IF p.status_code<>'accepted' OR p.cell_id IS NOT NULL OR
      NEW.operated_at<>p.received_at OR last_at IS NOT NULL THEN
     RAISE EXCEPTION 'Invalid reception event';
   END IF;
   RETURN NEW;
 END IF;
 IF last_at IS NULL THEN RAISE EXCEPTION 'Reception must be logged first'; END IF;
 IF p.status_code IN ('issued','returned','disposed') THEN
   RAISE EXCEPTION 'Terminal status % does not permit further operations',p.status_code;
 END IF;
 IF NEW.operation_type='place' THEN
   IF p.status_code NOT IN ('accepted','problem') OR p.cell_id IS NOT NULL THEN
     RAISE EXCEPTION 'Parcel cannot be placed in its present state';
   END IF;
   SELECT * INTO c FROM storage_cell WHERE id=NEW.cell_id FOR UPDATE;
   IF NOT FOUND OR c.is_faulty THEN
     RAISE EXCEPTION 'Cell missing or faulty';
   END IF;
   IF p.size_code IS NOT NULL AND
     (CASE p.size_code WHEN 'S' THEN 1 WHEN 'M' THEN 2 ELSE 3 END)>
     (CASE c.size_code WHEN 'S' THEN 1 WHEN 'M' THEN 2 ELSE 3 END) THEN
      RAISE EXCEPTION 'Cell is smaller than the parcel';
   END IF;
   PERFORM set_config('pvz.workflow_write','yes',true);
   UPDATE parcel SET cell_id=NEW.cell_id,status_code='stored' WHERE id=p.id;
   PERFORM set_config('pvz.workflow_write','no',true);
 ELSIF NEW.operation_type='issue' THEN
   IF p.status_code<>'stored' THEN RAISE EXCEPTION 'Only stored parcels can be issued'; END IF;
   PERFORM set_config('pvz.workflow_write','yes',true);
   UPDATE parcel SET cell_id=NULL,status_code='issued' WHERE id=p.id;
   PERFORM set_config('pvz.workflow_write','no',true);
 ELSIF NEW.operation_type IN ('return','dispose','problem') THEN
   PERFORM set_config('pvz.workflow_write','yes',true);
   UPDATE parcel SET cell_id=NULL,status_code=CASE NEW.operation_type
     WHEN 'return' THEN 'returned' WHEN 'dispose' THEN 'disposed' ELSE 'problem' END
   WHERE id=p.id;
   PERFORM set_config('pvz.workflow_write','no',true);
 ELSE
   RAISE EXCEPTION 'Unknown action';
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER trg_apply_operation BEFORE INSERT ON parcel_operation
FOR EACH ROW EXECUTE FUNCTION apply_parcel_operation();

CREATE FUNCTION prevent_event_rewrite() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN RAISE EXCEPTION 'Operation journal is append-only'; END $$;
CREATE TRIGGER trg_immutable_operations BEFORE UPDATE OR DELETE ON parcel_operation
FOR EACH ROW EXECUTE FUNCTION prevent_event_rewrite();

-- Безопасная предметная точка входа для получения посылки.
CREATE FUNCTION receive_parcel(
 p_track TEXT,p_recipient TEXT,p_phone TEXT,p_operator_login TEXT,
 p_time TIMESTAMPTZ,p_weight NUMERIC DEFAULT NULL,p_size CHAR(1) DEFAULT NULL
) RETURNS BIGINT
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pvz,pg_temp AS $$
DECLARE new_id BIGINT; op_id BIGINT;
BEGIN
 SELECT id INTO op_id FROM pvz_operator WHERE login=p_operator_login AND is_active;
 IF op_id IS NULL THEN RAISE EXCEPTION 'Unknown or inactive operator'; END IF;
 INSERT INTO parcel(track_number,recipient_name,recipient_phone,received_at,weight_kg,size_code)
 VALUES(p_track,p_recipient,p_phone,p_time,p_weight,p_size)
 RETURNING id INTO new_id;
 INSERT INTO parcel_operation(parcel_id,operator_id,operation_type,operated_at,comment)
 VALUES(new_id,op_id,'receive',p_time,'Первичная приёмка');
 RETURN new_id;
END $$;
CREATE FUNCTION do_parcel_operation(
 p_track TEXT,p_operator_login TEXT,p_kind TEXT,p_time TIMESTAMPTZ,
 p_cell_number TEXT DEFAULT NULL,p_comment TEXT DEFAULT NULL
) RETURNS BIGINT
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pvz,pg_temp AS $$
DECLARE parcel_key BIGINT;op_key BIGINT;cell_key BIGINT; event_key BIGINT;
BEGIN
 IF p_kind='receive' THEN RAISE EXCEPTION 'Use receive_parcel for registration'; END IF;
 SELECT id INTO parcel_key FROM parcel WHERE track_number=p_track;
 IF parcel_key IS NULL THEN RAISE EXCEPTION 'Unknown parcel'; END IF;
 SELECT id INTO op_key FROM pvz_operator WHERE login=p_operator_login AND is_active;
 IF op_key IS NULL THEN RAISE EXCEPTION 'Unknown or inactive operator'; END IF;
 IF p_kind='place' THEN
   SELECT id INTO cell_key FROM storage_cell WHERE number=p_cell_number;
   IF cell_key IS NULL THEN RAISE EXCEPTION 'Unknown cell'; END IF;
 ELSIF p_cell_number IS NOT NULL THEN
   RAISE EXCEPTION 'Cell number allowed for placement only';
 END IF;
 INSERT INTO parcel_operation(parcel_id,operator_id,operation_type,operated_at,cell_id,comment)
 VALUES(parcel_key,op_key,p_kind,p_time,cell_key,p_comment)
 RETURNING id INTO event_key;
 RETURN event_key;
END $$;

CREATE VIEW v_cells AS
SELECT c.id,c.number,c.size_code,c.zone,
 CASE WHEN c.is_faulty THEN 'неисправна'
      WHEN p.id IS NOT NULL THEN 'занята' ELSE 'свободна' END AS computed_status,
 p.track_number
FROM storage_cell c LEFT JOIN parcel p ON p.cell_id=c.id;
CREATE VIEW v_parcels AS
SELECT p.id,p.track_number,p.recipient_name,p.received_at,
 s.name AS status,c.number AS cell_number
FROM parcel p JOIN parcel_status s ON s.code=p.status_code
LEFT JOIN storage_cell c ON c.id=p.cell_id;
CREATE VIEW v_today_issues AS
SELECT count(*)::BIGINT AS issued_today FROM parcel_operation
WHERE operation_type='issue' AND operated_at>=CURRENT_DATE
  AND operated_at<CURRENT_DATE+INTERVAL '1 day';

-- Запрет обычным пользователям прямого редактирования таблиц:
REVOKE ALL ON ALL TABLES IN SCHEMA pvz FROM PUBLIC;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA pvz FROM PUBLIC;
REVOKE ALL ON FUNCTION receive_parcel(TEXT,TEXT,TEXT,TEXT,TIMESTAMPTZ,NUMERIC,CHAR) FROM PUBLIC;
REVOKE ALL ON FUNCTION do_parcel_operation(TEXT,TEXT,TEXT,TIMESTAMPTZ,TEXT,TEXT) FROM PUBLIC;
-- Для реальных логинов администратор отдельно создаёт роль и выдаёт
-- EXECUTE двух функций + SELECT нужных представлений.
COMMIT;
