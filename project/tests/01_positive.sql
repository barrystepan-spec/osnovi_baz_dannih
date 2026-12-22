\set ON_ERROR_STOP on
BEGIN;
SET search_path=library,public;
-- Должно быть ровно 10 таблиц (9 предметных + очередь резервирования).
DO $$ DECLARE n INT; BEGIN
 SELECT COUNT(*) INTO n FROM information_schema.tables WHERE table_schema='library' AND table_type='BASE TABLE';
 IF n<>10 THEN RAISE EXCEPTION 'Ожидалось 10 таблиц, найдено %',n; END IF;
END $$;
DO $$ DECLARE n INT; BEGIN
 SELECT COUNT(*) INTO n FROM loan WHERE returned_at IS NULL AND inventory_no='INV-004';
 IF n<>1 THEN RAISE EXCEPTION 'Отсутствует активная выдача INV-004'; END IF;
 IF (SELECT status FROM book_copy WHERE inventory_no='INV-004')<>'выдана' THEN
   RAISE EXCEPTION 'Не синхронизирован статус INV-004'; END IF;
 IF (SELECT fine_amount FROM loan WHERE loan_id=1)<>50.00 THEN
   RAISE EXCEPTION 'Неверный штраф по возврату'; END IF;
END $$;
-- Тестовый сценарий, отменяется целиком.
INSERT INTO loan(reader_ticket,isbn,inventory_no,employee_no,loan_date,term_days,issue_place)
 VALUES ('R006','9785170906303','INV-002','E001','2026-12-14',14,'на дом');
DO $$ BEGIN IF (SELECT status FROM book_copy WHERE inventory_no='INV-002')<>'выдана' THEN
 RAISE EXCEPTION 'Статус после выдачи не обновлён'; END IF; END $$;
UPDATE loan SET returned_at='2026-12-30' WHERE inventory_no='INV-002' AND returned_at IS NULL;
DO $$ BEGIN IF (SELECT status FROM book_copy WHERE inventory_no='INV-002')<>'на полке' THEN
 RAISE EXCEPTION 'Статус после возврата не обновлён'; END IF; END $$;
ROLLBACK;
\echo 'PASS: positive checks (changes rolled back)'
