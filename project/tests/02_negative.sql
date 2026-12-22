\set ON_ERROR_STOP on
BEGIN;
SET search_path=library,public;
CREATE TEMP TABLE negative_results(test_name TEXT PRIMARY KEY, passed BOOLEAN NOT NULL);
-- Каждая попытка в собственном блоке EXCEPTION с откатом этой попытки.
DO $$ BEGIN
 BEGIN
   INSERT INTO loan(reader_ticket,isbn,inventory_no,employee_no,loan_date,term_days,issue_place)
    VALUES ('R004','9785389174371','INV-004','E001','2026-12-15',14,'на дом');
   INSERT INTO negative_results VALUES ('Б1 duplicate active copy',FALSE);
 EXCEPTION WHEN OTHERS THEN INSERT INTO negative_results VALUES ('Б1 duplicate active copy',TRUE); END;
 BEGIN
   INSERT INTO reader(ticket_no,last_name,first_name,birth_date,reader_type) VALUES
    ('R001','Тест','Тест','2000-01-01','обычный');
   INSERT INTO negative_results VALUES ('Б9 duplicate reader ticket',FALSE);
 EXCEPTION WHEN OTHERS THEN INSERT INTO negative_results VALUES ('Б9 duplicate reader ticket',TRUE); END;
 BEGIN
   INSERT INTO employee(employee_no,last_name,first_name,position,hall_name)
     VALUES ('E100','Тест','Тест','библиотекарь',NULL);
   INSERT INTO negative_results VALUES ('Б10 missing librarian hall',FALSE);
 EXCEPTION WHEN OTHERS THEN INSERT INTO negative_results VALUES ('Б10 missing librarian hall',TRUE); END;
 BEGIN
   INSERT INTO loan(reader_ticket,isbn,inventory_no,employee_no,loan_date,term_days,issue_place)
     VALUES ('R006','9785446107422','INV-005','E002','2026-12-15',14,'на дом');
   INSERT INTO negative_results VALUES ('Б3/B7 rare home issue',FALSE);
 EXCEPTION WHEN OTHERS THEN INSERT INTO negative_results VALUES ('Б3/B7 rare home issue',TRUE); END;
 BEGIN
   UPDATE loan SET renewal_count=2 WHERE loan_id=5;
   INSERT INTO negative_results VALUES ('Б5 waiting queue',FALSE);
 EXCEPTION WHEN OTHERS THEN INSERT INTO negative_results VALUES ('Б5 waiting queue',TRUE); END;
 BEGIN
   UPDATE loan SET returned_at='2026-11-01' WHERE loan_id=7;
   INSERT INTO negative_results VALUES ('Б4 return before issue',FALSE);
 EXCEPTION WHEN OTHERS THEN INSERT INTO negative_results VALUES ('Б4 return before issue',TRUE); END;
 BEGIN
   UPDATE book_copy SET hall_name='Научный фонд',shelf_no=2 WHERE inventory_no='INV-002';
   INSERT INTO negative_results VALUES ('Composite FK shelf in hall',FALSE);
 EXCEPTION WHEN OTHERS THEN INSERT INTO negative_results VALUES ('Composite FK shelf in hall',TRUE); END;
 BEGIN
   -- Б2: в рамках одной транзакции шестая активная выдача должна быть отвергнута.
   -- Весь блок (включая первые пять INSERT) откатывается при ожидаемой ошибке.
   INSERT INTO loan(reader_ticket,isbn,inventory_no,employee_no,loan_date,term_days,issue_place) VALUES
    ('R006','9785170906303','INV-001','E001','2026-12-15',14,'на дом'),
    ('R006','9785170906303','INV-002','E001','2026-12-15',14,'на дом'),
    ('R006','9785446107422','INV-005','E002','2026-12-15',7,'читальный зал'),
    ('R006','9785171502931','INV-008','E001','2026-12-15',14,'на дом'),
    ('R006','9785389174371','INV-011','E001','2026-12-15',14,'на дом');
   INSERT INTO loan(reader_ticket,isbn,inventory_no,employee_no,loan_date,term_days,issue_place)
     VALUES ('R006','9785389161142','INV-012','E001','2026-12-15',14,'на дом');
   INSERT INTO negative_results VALUES ('Б2 sixth simultaneous active loan',FALSE);
 EXCEPTION WHEN OTHERS THEN INSERT INTO negative_results VALUES ('Б2 sixth simultaneous active loan',TRUE); END;
 BEGIN
   UPDATE book_copy SET status='на полке' WHERE inventory_no='INV-004';
   INSERT INTO negative_results VALUES ('Cannot overwrite active status',FALSE);
 EXCEPTION WHEN OTHERS THEN INSERT INTO negative_results VALUES ('Cannot overwrite active status',TRUE); END;
END $$;
TABLE negative_results;
DO $$ DECLARE n INT; BEGIN
 SELECT COUNT(*) INTO n FROM negative_results WHERE passed;
 IF n<>9 THEN RAISE EXCEPTION 'Не прошли проверки ограничений: %/9',n; END IF;
END $$;
ROLLBACK;
\echo 'PASS: 9 negative checks (changes rolled back)'
