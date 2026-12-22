-- Диагностика планов (НЕ заменяет нагрузочных тестов П1–П5).
-- Запуск после 01_schema.sql и 02_seed.sql.
SET search_path=library,public;
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM v_available_books WHERE genre_name='Классика' AND hall_name='Абонемент';
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM book_copy WHERE inventory_no='INV-002';
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM v_active_loans WHERE reader_ticket='R001';
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM v_hall_load ORDER BY hall_name;
-- Время вставки выдачи П2 измерять в изолированном тесте с откатом,
-- иначе измерение изменяет набор исходных данных.
