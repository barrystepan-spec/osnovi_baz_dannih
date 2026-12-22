-- Демоданные: запускать сразу после 01_schema.sql.
BEGIN;
SET search_path = library, public;
INSERT INTO genre(name) VALUES ('Классика'),('Фантастика'),('Наука'),('История'),('Детская литература');
INSERT INTO hall(name,capacity) VALUES ('Абонемент',300),('Читальный зал',120),('Научный фонд',150);
INSERT INTO shelf(hall_name,shelf_no,capacity) VALUES
 ('Абонемент',1,60),('Абонемент',2,60),('Абонемент',3,60),
 ('Читальный зал',1,45),('Читальный зал',2,45),('Научный фонд',1,50);
INSERT INTO reader(ticket_no,last_name,first_name,middle_name,birth_date,reader_type,registered_at) VALUES
 ('R001','Иванов','Алексей','Петрович','2002-04-14','студент','2025-09-01'),
 ('R002','Смирнова','Анна','Игоревна','1998-06-09','обычный','2025-10-12'),
 ('R003','Орлов','Максим',NULL,'1972-11-07','обычный','2025-11-10'),
 ('R004','Федорова','Мария','Ильинична','1954-02-20','пенсионер','2025-11-11'),
 ('R005','Белов','Денис','Олегович','2003-08-03','студент','2026-01-19'),
 ('R006','Николаева','Дарья',NULL,'1990-04-30','обычный','2026-02-01');
INSERT INTO reader_phone(phone,reader_ticket) VALUES
 ('+79001110001','R001'),('+79001110002','R001'),('+79001110003','R002'),
 ('+79001110004','R003'),('+79001110005','R004'),('+79001110006','R005'),('+79001110007','R006');
INSERT INTO book(isbn,title,publication_year,genre_name,reading_room_only) VALUES
 ('9785170906303','Преступление и наказание',2020,'Классика',FALSE),
 ('9785171183666','Мастер и Маргарита',2021,'Классика',FALSE),
 ('9785389174371','Пикник на обочине',2019,'Фантастика',FALSE),
 ('9785446107422','Основы алгоритмов',2022,'Наука',TRUE),
 ('9785001312359','История науки',2018,'История',FALSE),
 ('9785389161142','Маленький принц',2020,'Детская литература',FALSE),
 ('9785171502931','Собачье сердце',2022,'Классика',FALSE),
 ('9785001690501','Космос и время',2023,'Наука',TRUE);
INSERT INTO book_copy(isbn,inventory_no,condition,status,hall_name,shelf_no) VALUES
 ('9785170906303','INV-001','хорошее','на полке','Абонемент',1),
 ('9785170906303','INV-002','отличное','на полке','Абонемент',1),
 ('9785171183666','INV-003','хорошее','на полке','Абонемент',1),
 ('9785389174371','INV-004','отличное','на полке','Абонемент',2),
 ('9785446107422','INV-005','хорошее','на полке','Читальный зал',1),
 ('9785001312359','INV-006','изношенное','на полке','Научный фонд',1),
 ('9785389161142','INV-007','хорошее','на полке','Абонемент',3),
 ('9785171502931','INV-008','отличное','на полке','Абонемент',2),
 ('9785001690501','INV-009','хорошее','на полке','Читальный зал',2),
 ('9785171183666','INV-010','повреждено','в ремонте','Абонемент',1),
 ('9785389174371','INV-011','изношенное','на полке','Абонемент',2),
 ('9785389161142','INV-012','отличное','на полке','Абонемент',3);
INSERT INTO employee(employee_no,last_name,first_name,middle_name,position,hall_name) VALUES
 ('E001','Козлова','Елена',NULL,'библиотекарь','Абонемент'),
 ('E002','Морозов','Илья',NULL,'библиотекарь','Читальный зал'),
 ('E003','Соколова','Нина',NULL,'библиотекарь','Научный фонд'),
 ('E004','Васильев','Павел','Андреевич','администратор',NULL);

-- Исторические и активные выдачи. Триггеры синхронизируют статусы экземпляров.
INSERT INTO loan(reader_ticket,isbn,inventory_no,employee_no,loan_date,term_days,issue_place)
 VALUES ('R001','9785170906303','INV-001','E001','2026-11-01',14,'на дом');
UPDATE loan SET returned_at='2026-11-20' WHERE loan_id=1; -- 5 дней * 10 = 50 руб.
INSERT INTO loan(reader_ticket,isbn,inventory_no,employee_no,loan_date,term_days,issue_place)
 VALUES ('R002','9785446107422','INV-005','E002','2026-11-22',7,'читальный зал');
UPDATE loan SET returned_at='2026-11-27' WHERE loan_id=2;
INSERT INTO loan(reader_ticket,isbn,inventory_no,employee_no,loan_date,term_days,issue_place)
 VALUES ('R003','9785001312359','INV-006','E003','2026-12-01',14,'на дом');
INSERT INTO loan(reader_ticket,isbn,inventory_no,employee_no,loan_date,term_days,issue_place)
 VALUES ('R001','9785389174371','INV-004','E001','2026-12-02',14,'на дом');
INSERT INTO loan(reader_ticket,isbn,inventory_no,employee_no,loan_date,term_days,issue_place)
 VALUES ('R002','9785171183666','INV-003','E001','2026-12-03',14,'на дом');
UPDATE loan SET renewal_count=1 WHERE loan_id=5;
INSERT INTO loan(reader_ticket,isbn,inventory_no,employee_no,loan_date,term_days,issue_place)
 VALUES ('R004','9785001690501','INV-009','E002','2026-12-10',7,'читальный зал');
INSERT INTO loan(reader_ticket,isbn,inventory_no,employee_no,loan_date,term_days,issue_place)
 VALUES ('R005','9785389161142','INV-007','E001','2026-12-11',14,'на дом');
INSERT INTO reservation(isbn,reader_ticket,reserved_at) VALUES
 ('9785389174371','R006','2026-12-12 11:00:00+03'),
 ('9785171183666','R004','2026-12-13 12:00:00+03');
COMMIT;
