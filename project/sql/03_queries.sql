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
