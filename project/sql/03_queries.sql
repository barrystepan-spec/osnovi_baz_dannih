-- Запросы для требований этапа 1. Запуск в psql: \i project/sql/03_queries.sql
SET search_path = library, public;

-- З1 / П1: свободные экземпляры по жанру и залу.
SELECT genre_name, hall_name, title, inventory_no
FROM v_available_books
WHERE genre_name = 'Классика' AND hall_name = 'Абонемент'
ORDER BY title, inventory_no;

-- З2 / П3: доступность конкретного экземпляра.
SELECT c.inventory_no, c.status,
       NOT EXISTS (SELECT 1 FROM loan l WHERE l.isbn=c.isbn
                   AND l.inventory_no=c.inventory_no AND l.returned_at IS NULL) AS no_active_loan
FROM book_copy c WHERE inventory_no='INV-002';

-- З3 / П5: активные выдачи читателя и просрочка.
SELECT * FROM v_active_loans WHERE reader_ticket='R001' ORDER BY due_date;

-- З4: история выдач и начисленные штрафы читателя.
SELECT l.loan_id,b.title,l.loan_date,l.returned_at,l.fine_amount
FROM loan l JOIN book b ON b.isbn=l.isbn
WHERE l.reader_ticket='R001' ORDER BY l.loan_date DESC;

-- З5 / П4: загрузка залов (по фонду).
SELECT *, ROUND(100.0*total_copies/NULLIF(capacity,0),1) AS occupancy_percent
FROM v_hall_load ORDER BY hall_name;

-- З6: число выдач по залам за квартал (выдача зафиксирована по текущему залу экземпляра).
SELECT c.hall_name,COUNT(*) AS loans_in_quarter
FROM loan l JOIN book_copy c ON c.isbn=l.isbn AND c.inventory_no=l.inventory_no
WHERE l.loan_date >= DATE '2026-10-01' AND l.loan_date < DATE '2027-01-01'
GROUP BY c.hall_name ORDER BY loans_in_quarter DESC;

-- З7: штрафы по сотрудникам и месяцам (месяц фактического возврата).
SELECT e.employee_no,e.last_name,DATE_TRUNC('month',l.returned_at::TIMESTAMP)::DATE AS month,
       COUNT(*) AS fines_count,SUM(l.fine_amount) AS total_fines
FROM loan l JOIN employee e ON e.employee_no=l.employee_no
WHERE l.fine_amount>0 GROUP BY e.employee_no,e.last_name,month ORDER BY month,e.employee_no;

-- З8: самые востребованные книги за период.
SELECT b.isbn,b.title,COUNT(l.loan_id) AS issue_count
FROM book b LEFT JOIN loan l ON l.isbn=b.isbn
 AND l.loan_date BETWEEN DATE '2026-11-01' AND DATE '2026-12-31'
GROUP BY b.isbn,b.title ORDER BY issue_count DESC,b.title LIMIT 10;

-- З9: очередь на книгу (только ожидающие).
SELECT b.title,r.reader_ticket,r.reserved_at
FROM reservation r JOIN book b ON b.isbn=r.isbn
WHERE r.status='ожидает' ORDER BY b.title,r.reserved_at;

-- З10: книжные экземпляры со статусами и полками.
SELECT b.title,c.inventory_no,c.condition,c.status,c.hall_name,c.shelf_no
FROM book_copy c JOIN book b ON b.isbn=c.isbn ORDER BY c.hall_name,c.shelf_no,b.title;
