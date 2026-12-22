SET search_path TO pvz;
BEGIN;
INSERT INTO operation(package_id,operator_id,kind,occurred_at,status_code) SELECT id,1,'issue',now(),'issued' FROM package WHERE track_no='PVZ001';
DO $$ BEGIN IF NOT EXISTS(SELECT 1 FROM package WHERE track_no='PVZ001' AND status_code='issued' AND cell_id IS NULL) THEN RAISE EXCEPTION 'Issue test failed'; END IF; END $$;
ROLLBACK;
