SET search_path TO pvz;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM package WHERE track_no='PVZ001';
EXPLAIN (ANALYZE, BUFFERS) SELECT count(*) FROM operation WHERE kind='issue' AND occurred_at>=current_date;
