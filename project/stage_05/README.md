# Этап 5. Реализация и тестирование базы данных ПВЗ

**Кейс:** «Учёт в пункте выдачи заказов».  
**СУБД:** PostgreSQL 15+.  
**Основа:** пять предметных таблиц этапа 4, семь обязательных бизнес-правил этапа 1.  
**Важно:** приведены исполняемые скрипты, ожидаемые результаты и тесты. На реальном сервере PostgreSQL в этой работе они ещё **не запускались**; никаких чужих или вымышленных скриншотов выполнения нет.

## 1. Подготовка окружения и запуск

Нужны PostgreSQL и пользователь с правом создавать учебную БД, схему, таблицы и функции. Используется пустая учебная база `pvz_course`.

```bash
createdb pvz_course
psql -v ON_ERROR_STOP=1 -d pvz_course -f project/sql/01_schema.sql
psql -v ON_ERROR_STOP=1 -d pvz_course -f project/sql/02_seed.sql
psql -v ON_ERROR_STOP=1 -d pvz_course -f project/sql/03_queries.sql
psql -v ON_ERROR_STOP=1 -d pvz_course -f project/tests/01_positive.sql
psql -v ON_ERROR_STOP=1 -d pvz_course -f project/tests/02_negative.sql
```

Команды запускаются из корня репозитория. В Windows подходят PowerShell и Git Bash, если каталог `bin` PostgreSQL доступен в PATH. Для подключения по паролю укажите `-U` и `-h`. Скрипт [`00_reset.sql`](../sql/00_reset.sql) удаляет учебную схему целиком; он **не нужен** на первом запуске и опасен при наличии ценных данных.

## 2. Создание БД и таблиц — DDL

Ниже приведено **полное содержимое** исполняемого [`01_schema.sql`](../sql/01_schema.sql) на момент составления отчёта. Оно создаёт пять таблиц, ключи, ограничения, индексы, функции и триггеры.

```sql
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
```

### 2.1. Обоснование специальных механизмов

- `UNIQUE(parcel.track_number)` решает Б1.
- `UNIQUE(parcel.cell_id)` вместе с NULL решает Б2–Б3.
- `apply_parcel_operation()` запрещает недопустимую выдачу и проверяет время, активность оператора, вместимость и состояние ячейки.
- `pvz_operator` и `parcel_status` — FK-цели журнала и посылок.
- Защитный триггер не допускает обычного UPDATE текущего статуса без оформления операции.
- Журнал `parcel_operation` сделан append-only.
- `v_cells` показывает фактическую доступность по текущим связям.

### 2.2. Пример транзакционно безопасной выдачи

```sql
SELECT pvz.do_parcel_operation(
  'PVZ-1001', 'olga', 'issue',
  '2026-12-05 13:00+03'
);
```

Функция получает посылку по треку, устанавливает блокировку, проверяет состояние `stored` и активность оператора, очищает текущую ячейку, меняет статус на `issued` и создаёт событие. При исключении всё изменение откатывается.

## 3. Наполнение начальных данных — INSERT / DML

В отличие от случайных тестовых записей, демонстрационный набор покрывает основные состояния и пограничные случаи.

| Сущность | Количество в наборе | Варианты |
|---|---:|---|
| Статусы | 6 | Принята, хранится, выдана, возвращена, утилизирована, проблемная |
| Ячейки | 8 | S/M/L; зоны A/B/C; одна неисправная |
| Операторы | 4 | 2 активных оператора, администратор, 1 неактивный |
| Посылки | 8 | Все шесть состояний представлены событиями |
| События | 18 | 8 приёмок, 6 размещений, 1 выдача, 1 возврат, 1 утилизация, 1 проблема |

**Полный исполняемый [`02_seed.sql`](../sql/02_seed.sql):**

```sql
-- Вводить только после 01_schema.sql, на чистой учебной схеме.
BEGIN;
INSERT INTO pvz.storage_cell(number,size_code,zone,is_faulty) VALUES
('A-01','S','A',false),('A-02','M','A',false),('A-03','L','A',false),
('B-01','M','B',false),('B-02','L','B',false),('B-03','S','B',true),
('C-01','M','C',false),('C-02','S','C',false);
INSERT INTO pvz.pvz_operator(full_name,login,role_code,is_active) VALUES
('Ольга Сергеева','olga','operator',true),
('Максим Лебедев','max','operator',true),
('Елена Васильева','admin','admin',true),
('Денис Климов','denis','operator',false);
SELECT pvz.receive_parcel('PVZ-1001','Ирина Волкова','+79990000001','olga','2026-12-01 09:00+03',1.300,'M');
SELECT pvz.receive_parcel('PVZ-1002','Андрей Петров','+79990000002','max','2026-12-01 09:25+03',0.400,'S');
SELECT pvz.receive_parcel('PVZ-1003','Анна Котова','+79990000003','olga','2026-12-01 09:40+03',3.200,'L');
SELECT pvz.receive_parcel('PVZ-1004','Олег Миронов','+79990000004','max','2026-12-01 10:10+03',1.100,'M');
SELECT pvz.receive_parcel('PVZ-1005','Мария Соколова','+79990000005','olga','2026-12-01 11:00+03',0.200,'S');
SELECT pvz.receive_parcel('PVZ-1006','Павел Орлов','+79990000006','max','2026-12-01 11:20+03',1.800,'M');
SELECT pvz.receive_parcel('PVZ-1007','Алина Смирнова','+79990000007','olga','2026-12-01 12:00+03',0.550,'S');
SELECT pvz.receive_parcel('PVZ-1008','Никита Егоров','+79990000008','max','2026-12-01 12:30+03',0.710,'S');
SELECT pvz.do_parcel_operation('PVZ-1001','olga','place','2026-12-01 09:05+03','A-02');
SELECT pvz.do_parcel_operation('PVZ-1002','max','place','2026-12-01 09:32+03','A-01');
SELECT pvz.do_parcel_operation('PVZ-1003','olga','place','2026-12-01 09:50+03','A-03');
SELECT pvz.do_parcel_operation('PVZ-1004','max','place','2026-12-01 10:18+03','B-01');
SELECT pvz.do_parcel_operation('PVZ-1005','olga','place','2026-12-01 11:08+03','C-02');
SELECT pvz.do_parcel_operation('PVZ-1006','max','place','2026-12-01 11:28+03','C-01');
SELECT pvz.do_parcel_operation('PVZ-1002','max','issue','2026-12-02 10:00+03');
SELECT pvz.do_parcel_operation('PVZ-1004','olga','return','2026-12-03 14:15+03',NULL,'Истёк срок хранения');
SELECT pvz.do_parcel_operation('PVZ-1007','olga','dispose','2026-12-04 10:00+03',NULL,'Повреждена упаковка');
SELECT pvz.do_parcel_operation('PVZ-1008','max','problem','2026-12-04 11:00+03',NULL,'Проверка штрихкода');
COMMIT;
```

### 3.1. Ожидаемые состояния после наполнения

| Трек | Текущее состояние | Текущая ячейка | Пояснение |
|---|---|---|---|
| PVZ-1001 | stored | A-02 | Размещена |
| PVZ-1002 | issued | NULL | Выдана, A-01 освобождена |
| PVZ-1003 | stored | A-03 | Крупная посылка |
| PVZ-1004 | returned | NULL | Возвращена, B-01 свободна |
| PVZ-1005 | stored | C-02 | Размещена |
| PVZ-1006 | stored | C-01 | Размещена |
| PVZ-1007 | disposed | NULL | Утилизирована без размещения |
| PVZ-1008 | problem | NULL | Проблемное отправление |

По исходным INSERT должно получиться **4 занятые, 3 свободные и 1 неисправная ячейка**. Это ожидаемые значения, рассчитанные по скрипту, не фактический вывод сервера.

## 4. Каталог запросов и привязка к требованиям

| № | Запрос | Связь с этапом 1 | Используемые средства SQL |
|---|---|---|---|
| Q1 | Найти посылку по треку | Очень частый поиск | UNIQUE, WHERE |
| Q2 | Текущий статус и ячейка | Показ карточки | JOIN / VIEW |
| Q3 | Содержимое конкретной ячейки | Поиск места хранения | VIEW, WHERE |
| Q4 | Количество выдач за день | Главный оперативный отчёт | COUNT, диапазон даты |
| Q5 | Свободные исправные ячейки | Размещение | LEFT JOIN, фильтр |
| Q6 | Распределение по статусам | Статистика | LEFT JOIN, GROUP BY |
| Q7 | Нагрузка операторов | Административный отчёт | JOIN, GROUP BY |
| Q8 | История конкретной посылки | Аудит | JOIN, ORDER BY |
| Q9 | Длительно хранящиеся посылки | Контроль хранения | Временное условие |
| Q10 | Загрузка зон | Инвентаризация | GROUP BY |
| Q11 | Среднее время до выдачи | Аналитика | AVG, EXTRACT |
| Q12 | Доля типов операций | Аналитика | Оконная функция |

### 4.1. Полный каталог SELECT

```sql
-- Каталог запросов. PostgreSQL, после 01_schema.sql и 02_seed.sql.
SET search_path = pvz, pg_temp;
-- Q1. Поиск по треку: используется уникальный B-tree.
SELECT * FROM v_parcels WHERE track_number='PVZ-1001';
-- Q2. Текущий статус и место всех посылок.
SELECT track_number,status,cell_number FROM v_parcels ORDER BY track_number;
-- Q3. Содержимое конкретной ячейки.
SELECT * FROM v_cells WHERE number='A-02';
-- Q4. Число выдач за текущий день; время отсчитывается по часовому поясу сеанса.
SELECT * FROM v_today_issues;
-- Q5. Свободные и исправные ячейки нужного размера.
SELECT number,zone,size_code FROM v_cells WHERE computed_status='свободна' AND size_code IN ('M','L') ORDER BY zone,number;
-- Q6. Распределение посылок по статусам, включая статусы без посылок.
SELECT s.name,COUNT(p.id) AS packages FROM parcel_status s LEFT JOIN parcel p ON p.status_code=s.code GROUP BY s.code,s.name,s.sort_order ORDER BY s.sort_order;
-- Q7. Нагрузка операторов за интервал.
SELECT o.login,po.operation_type,COUNT(*) AS actions
FROM parcel_operation po JOIN pvz_operator o ON o.id=po.operator_id
WHERE po.operated_at>='2026-12-01'::timestamptz AND po.operated_at<'2027-01-01'::timestamptz
GROUP BY o.login,po.operation_type ORDER BY o.login,po.operation_type;
-- Q8. Хронология конкретной посылки.
SELECT po.operated_at,po.operation_type,o.full_name,c.number AS cell_number,po.comment
FROM parcel_operation po JOIN parcel p ON p.id=po.parcel_id
 JOIN pvz_operator o ON o.id=po.operator_id
 LEFT JOIN storage_cell c ON c.id=po.cell_id
WHERE p.track_number='PVZ-1002' ORDER BY po.operated_at,po.id;
-- Q9. Длительное хранение: фиксированный момент позволяет воспроизводить пример.
SELECT track_number,received_at FROM parcel
WHERE status_code='stored' AND received_at<'2026-12-10 00:00+03'::timestamptz
ORDER BY received_at;
-- Q10. Заполнение зон: свободные/занятые/неисправные ячейки.
SELECT zone,computed_status,COUNT(*) FROM v_cells GROUP BY zone,computed_status ORDER BY zone,computed_status;
-- Q11. Среднее время от приёма до выдачи в часах.
SELECT ROUND(AVG(EXTRACT(EPOCH FROM (o.operated_at-p.received_at))/3600)::NUMERIC,2) AS avg_hours
FROM parcel_operation o JOIN parcel p ON p.id=o.parcel_id WHERE o.operation_type='issue';
-- Q12. Доля операций по типу за отчётный период.
SELECT operation_type,COUNT(*) AS total,
ROUND(100*COUNT(*)::NUMERIC/NULLIF(SUM(COUNT(*)) OVER (),0),1) AS percent
FROM parcel_operation WHERE operated_at::DATE BETWEEN DATE '2026-12-01' AND DATE '2026-12-31'
GROUP BY operation_type ORDER BY total DESC;
```

### 4.2. Как интерпретировать результаты

**Q1** должен возвращать одну строку для существующего трека благодаря `UNIQUE`. **Q3** возвращает состояние выбранной ячейки, даже если она пустая. **Q4** использует сегодняшнюю дату сервера; для сценария с событиями декабря 2026 при запуске в другой день число может быть нулём. **Q6** выводит даже статусы без посылок за счёт `LEFT JOIN`. **Q8** показывает, кто и когда выполнял каждое действие, включая бывшее место хранения. **Q11** вычисляет длительность только по завершённым операциям выдачи. **Q12** использует оконный знаменатель для доли каждого типа события.

## 5. Проверка выполнения бизнес-правил

Тестовая стратегия разделена на позитивные проверки штатной работы и негативные проверки отказов. Обе группы обёрнуты в транзакцию с `ROLLBACK`, поэтому после тестов исходный набор сохраняется.

### 5.1. Позитивные тесты T01–T05

```sql
-- Тесты проходят в транзакции с откатом, демоданные не изменяются.
BEGIN;
DO $$
DECLARE n BIGINT; count_cells BIGINT; p_id BIGINT;
BEGIN
 SELECT COUNT(*) INTO count_cells FROM pvz.storage_cell WHERE number='A-02';
 IF count_cells<>1 THEN RAISE EXCEPTION 'T01: no cell A-02'; END IF;
 SELECT COUNT(*) INTO n FROM pvz.parcel WHERE track_number='PVZ-1001' AND status_code='stored';
 IF n<>1 THEN RAISE EXCEPTION 'T02: parcel not stored'; END IF;
 SELECT COUNT(*) INTO n FROM pvz.parcel_operation WHERE operation_type='receive';
 IF n<>8 THEN RAISE EXCEPTION 'T03: unexpected reception count %',n; END IF;
 PERFORM pvz.do_parcel_operation('PVZ-1001','olga','issue','2026-12-05 13:00+03');
 SELECT COUNT(*) INTO n FROM pvz.parcel WHERE track_number='PVZ-1001'
 AND status_code='issued' AND cell_id IS NULL;
 IF n<>1 THEN RAISE EXCEPTION 'T04: successful issue not reflected'; END IF;
 SELECT COUNT(*) INTO n FROM pvz.storage_cell c
 WHERE number='A-02' AND NOT EXISTS(SELECT 1 FROM pvz.parcel p WHERE p.cell_id=c.id);
 IF n<>1 THEN RAISE EXCEPTION 'T05: cell was not freed'; END IF;
 RAISE NOTICE 'Positive tests T01-T05 passed (transaction will roll back)';
END $$;
ROLLBACK;
```

Ожидается: необходимая ячейка существует, тестовая посылка хранится, приёмки внесены, выдача разрешённой посылки меняет её статус и освобождает ячейку. После ROLLBACK состояние возвращается к исходному.

### 5.2. Негативные тесты T06–T16

```sql
-- Негативные проверки выполняются внутри транзакции с итоговым ROLLBACK.
-- Каждый тест ловит ожидаемую ошибку и считает успехом именно отказ.
BEGIN;
DO $$
DECLARE rejected BOOLEAN;
BEGIN
 -- T06: Уникальный трек.
 rejected:=FALSE;
 BEGIN PERFORM pvz.receive_parcel('PVZ-1001','Дублирование','+700000','olga','2026-12-05 09:00+03');
 EXCEPTION WHEN unique_violation THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T06 failed: duplicate track allowed'; END IF;

 -- T07: Вторая посылка в уже занятой ячейке A-02.
 rejected:=FALSE;
 BEGIN PERFORM pvz.do_parcel_operation('PVZ-1008','olga','place','2026-12-05 10:00+03','A-02');
 EXCEPTION WHEN unique_violation THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T07 failed: occupied cell allowed'; END IF;

 -- T08: Повторная выдача уже выданного отправления.
 rejected:=FALSE;
 BEGIN PERFORM pvz.do_parcel_operation('PVZ-1002','max','issue','2026-12-05 10:01+03');
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T08 failed: second issue allowed'; END IF;

 -- T09: Неактивный оператор.
 rejected:=FALSE;
 BEGIN PERFORM pvz.do_parcel_operation('PVZ-1001','denis','issue','2026-12-05 10:02+03');
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T09 failed: inactive operator allowed'; END IF;

 -- T10: Операция раньше приёмки.
 rejected:=FALSE;
 BEGIN PERFORM pvz.do_parcel_operation('PVZ-1001','olga','issue','2026-11-30 10:00+03');
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T10 failed: early timestamp allowed'; END IF;

 -- T11: Событие без оператора запрещено.
 rejected:=FALSE;
 BEGIN INSERT INTO pvz.parcel_operation(parcel_id,operator_id,operation_type,operated_at)
 VALUES((SELECT id FROM pvz.parcel WHERE track_number='PVZ-1001'),NULL,'issue','2026-12-05 10:10+03');
 EXCEPTION WHEN raise_exception OR not_null_violation THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T11 failed: missing operator allowed'; END IF;

 -- T12: Некорректный статус отсутствует в справочнике.
 rejected:=FALSE;
 BEGIN INSERT INTO pvz.parcel(track_number,recipient_name,recipient_phone,received_at,status_code)
 VALUES('PVZ-INVALID','Тест','+700000','2026-12-05 10:00+03','does-not-exist');
 EXCEPTION WHEN foreign_key_violation THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T12 failed: invalid status allowed'; END IF;

 -- T13: Прямое изменение статуса без регистрации события.
 rejected:=FALSE;
 BEGIN UPDATE pvz.parcel SET status_code='issued',cell_id=NULL WHERE track_number='PVZ-1001';
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T13 failed: direct status update allowed'; END IF;

 -- T14: Нельзя занять неисправную ячейку.
 rejected:=FALSE;
 BEGIN PERFORM pvz.do_parcel_operation('PVZ-1008','olga','place','2026-12-05 12:00+03','B-03');
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T14 failed: faulty cell allowed'; END IF;

 -- T15: Большая посылка в маленькую ячейку.
 PERFORM pvz.receive_parcel('PVZ-BIG-TEST','Тест размера','+700001','olga','2026-12-05 12:00+03',3.100,'L');
 rejected:=FALSE;
 BEGIN PERFORM pvz.do_parcel_operation('PVZ-BIG-TEST','olga','place','2026-12-05 12:05+03','A-01');
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T15 failed: wrong size allowed'; END IF;

 -- T16: Журнал только для добавления.
 rejected:=FALSE;
 BEGIN DELETE FROM pvz.parcel_operation WHERE id=1;
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T16 failed: event deletion allowed'; END IF;

 RAISE NOTICE 'Expected rejections passed: T06-T16';
END $$;
ROLLBACK;
```

Тесты специально должны вызвать ошибку, а затем проверить её ожидаемый класс. Положительный итог — **отклонение некорректного действия**, а не отсутствие ошибки в SQL.

### 5.3. Матрица тестирования

| Тест | Проверяемое свойство | Ожидаемое поведение |
|---|---|---|
| T01 | Существует ячейка A-02 | Найдена ровно одна |
| T02 | PVZ-1001 хранится | Статус `stored` |
| T03 | Каждая начальная посылка получила событие | Восемь приёмок |
| T04 | Допустимая выдача | Статус `issued`, место NULL |
| T05 | Освобождение места | Ячейка A-02 свободна |
| T06 | Уникальность трека | `unique_violation` |
| T07 | Вторая посылка в занятой ячейке | `unique_violation` |
| T08 | Повторная выдача | Отклонена переходом |
| T09 | Неактивный оператор | Отказ функции |
| T10 | Время раньше приёмки | Отказ триггера |
| T11 | Операция без сотрудника | Отказ по обязательности |
| T12 | Несуществующий статус | `foreign_key_violation` |
| T13 | Обход журнала прямым UPDATE | Отказ защитного триггера |
| T14 | Неисправная ячейка | Отказ размещения |
| T15 | Несоответствие размера | Отказ размещения |
| T16 | Удаление исторического события | Отказ защитного триггера |

### 5.4. Проверка конкуренции

Для доказательства Б3 под нагрузкой нужны два параллельных сеанса PostgreSQL. В каждом открыть транзакцию и попытаться разместить **разные** принятые посылки в **одну** свободную ячейку. Ожидается, что после блокировок и уникального ограничения будет зафиксировано не более одной успешной связи. Тест в двух одновременных сеансах здесь **не выполнен**.

## 6. Анализ производительности

В проекте подготовлен `04_explain.sql`: анализ поиска трека, журнала посылки и подсчёта выдач по периоду.

```sql
-- Сравнение планов на демонстрационных данных не является измерением продуктивной нагрузки.
SET search_path = pvz, pg_temp;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM parcel WHERE track_number='PVZ-1001';
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM parcel_operation WHERE parcel_id=1 ORDER BY operated_at DESC LIMIT 10;
EXPLAIN (ANALYZE, BUFFERS) SELECT COUNT(*) FROM parcel_operation
WHERE operation_type='issue' AND operated_at>='2026-12-01 00:00+03'::timestamptz
AND operated_at<'2027-01-01 00:00+03'::timestamptz;
```

Для репрезентативной оценки нужно увеличить объём до прогнозных 30–50 тыс. посылок и 80–150 тыс. событий, выполнить `ANALYZE`, сравнить планы и собрать p95 из повторных запусков. На восьми тестовых посылках оптимизатор может выбрать последовательное сканирование, и такие результаты нельзя экстраполировать на нагрузку реального ПВЗ.

## 7. Итоговое соответствие требованиям

| Бизнес-правило | Механизм | Тест |
|---|---|---|
| Б1. Уникальность трека | UQ `track_number` | T06 |
| Б2. Одна текущая ячейка посылки | Одиночный FK `cell_id` | T02, T04 |
| Б3. Одна текущая посылка на ячейку | UQ `parcel.cell_id`, транзакции | T07 |
| Б4. Нельзя повторно выдать | Переходы в `apply_parcel_operation()` | T08 |
| Б5. Событие не раньше приёмки | Сравнение `operated_at` и `received_at` | T10 |
| Б6. Оператор у каждого события | NN + FK + проверка активности | T09, T11 |
| Б7. Статус из справочника | FK `status_code` | T12 |

Дополнительные правила: неисправность и размер ячейки — T14 и T15; контроль неизменяемости журнала — T16. Тесты обозначены заранее и не заменяют фактический протокол выполнения.

## 8. Ограничения и дальнейшая работа

1. Нет подключённого промышленного приложения и полноценной настройки пользовательских ролей СУБД.
2. Реальное исполнение DDL, тестов и конкурентных сценариев на PostgreSQL следует проверить отдельно.
3. Приёмка прямо в таблицу `parcel` владельцем схемы технически возможна; для приложения необходимо запретить прямой DML и разрешить только доверенные функции.
4. Хранение персональных контактов требует политики безопасности, архивирования и удаления.
5. Нагрузочные метрики из этапа 1 остаются целевыми, пока не проведено испытание на соответствующем объёме.

## 9. Вывод

Представлена реализация пяти-сущностной модели ПВЗ: SQL-схема, справочник статусов, атомарное оформление операций, начальные данные, двенадцать запросов и шестнадцать проверок, включая ожидаемые отказы. Текст отчёта и SQL связаны ссылками и должны оставаться согласованными при следующих изменениях.