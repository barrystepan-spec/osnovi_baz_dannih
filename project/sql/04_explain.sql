-- Сравнение планов на демонстрационных данных не является измерением продуктивной нагрузки.
SET search_path = pvz, pg_temp;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM parcel WHERE track_number='PVZ-1001';
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM parcel_operation WHERE parcel_id=1 ORDER BY operated_at DESC LIMIT 10;
EXPLAIN (ANALYZE, BUFFERS) SELECT COUNT(*) FROM parcel_operation
WHERE operation_type='issue' AND operated_at>='2026-12-01 00:00+03'::timestamptz
AND operated_at<'2027-01-01 00:00+03'::timestamptz;
