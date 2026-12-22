CREATE SCHEMA pvz;
SET search_path TO pvz;
CREATE TABLE status(code text PRIMARY KEY, name text NOT NULL UNIQUE, sort_order smallint NOT NULL UNIQUE);
INSERT INTO status VALUES ('received','Принята',1),('stored','На хранении',2),('issued','Выдана',3),('returned','Возвращена',4),('disposed','Утилизирована',5),('problem','Проблемная',6);
CREATE TABLE cell(id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, number text NOT NULL UNIQUE, size text NOT NULL, zone text NOT NULL, faulty boolean NOT NULL DEFAULT false);
CREATE TABLE operator(id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, full_name text NOT NULL, login text NOT NULL UNIQUE, active boolean NOT NULL DEFAULT true);
CREATE TABLE package(id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, track_no text NOT NULL UNIQUE, recipient text NOT NULL, weight numeric(8,3) NOT NULL CHECK(weight>0), length_cm numeric(7,2) NOT NULL CHECK(length_cm>0), width_cm numeric(7,2) NOT NULL CHECK(width_cm>0), height_cm numeric(7,2) NOT NULL CHECK(height_cm>0), received_at timestamptz NOT NULL, status_code text NOT NULL REFERENCES status(code), cell_id bigint UNIQUE REFERENCES cell(id), CHECK ((status_code='stored' AND cell_id IS NOT NULL) OR (status_code='problem') OR (status_code NOT IN ('stored','problem') AND cell_id IS NULL)));
CREATE TABLE operation(id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, package_id bigint NOT NULL REFERENCES package(id), operator_id bigint NOT NULL REFERENCES operator(id), kind text NOT NULL CHECK(kind IN ('receive','store','issue','return','dispose','problem')), occurred_at timestamptz NOT NULL, status_code text NOT NULL REFERENCES status(code), comment text);
CREATE INDEX operation_package_time ON operation(package_id,occurred_at);
CREATE INDEX operation_kind_time ON operation(kind,occurred_at);
CREATE INDEX operation_operator ON operation(operator_id);
CREATE INDEX package_status ON package(status_code);
CREATE FUNCTION apply_operation() RETURNS trigger LANGUAGE plpgsql SET search_path=pvz,pg_temp AS $$
DECLARE p package%ROWTYPE; target text;
BEGIN
 SELECT * INTO STRICT p FROM package WHERE id=NEW.package_id FOR UPDATE;
 IF NOT EXISTS(SELECT 1 FROM operator WHERE id=NEW.operator_id AND active) THEN RAISE EXCEPTION 'Inactive operator'; END IF;
 IF NEW.occurred_at<p.received_at OR EXISTS(SELECT 1 FROM operation WHERE package_id=p.id AND occurred_at>NEW.occurred_at) THEN RAISE EXCEPTION 'Invalid operation time'; END IF;
 target:=CASE NEW.kind WHEN 'receive' THEN 'received' WHEN 'store' THEN 'stored' WHEN 'issue' THEN 'issued' WHEN 'return' THEN 'returned' WHEN 'dispose' THEN 'disposed' ELSE 'problem' END;
 IF NEW.status_code<>target THEN RAISE EXCEPTION 'Invalid resulting status'; END IF;
 IF p.status_code IN ('issued','returned','disposed') THEN RAISE EXCEPTION 'Terminal status'; END IF;
 IF NEW.kind='issue' AND p.status_code<>'stored' THEN RAISE EXCEPTION 'Package not stored'; END IF;
 IF NEW.kind='receive' AND (p.status_code<>'received' OR EXISTS(SELECT 1 FROM operation WHERE package_id=p.id)) THEN RAISE EXCEPTION 'Already received'; END IF;
 IF NEW.kind='store' AND (p.cell_id IS NULL OR EXISTS(SELECT 1 FROM cell WHERE id=p.cell_id AND faulty)) THEN RAISE EXCEPTION 'Invalid cell'; END IF;
 UPDATE package SET status_code=target,cell_id=CASE WHEN target IN ('stored','problem') THEN cell_id ELSE NULL END WHERE id=p.id;
 RETURN NEW;
END $$;
CREATE TRIGGER operation_apply BEFORE INSERT ON operation FOR EACH ROW EXECUTE FUNCTION apply_operation();
CREATE VIEW cell_state AS SELECT c.*, CASE WHEN faulty THEN 'неисправна' WHEN p.id IS NOT NULL THEN 'занята' ELSE 'свободна' END AS state FROM cell c LEFT JOIN package p ON p.cell_id=c.id;
