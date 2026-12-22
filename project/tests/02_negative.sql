SET search_path TO pvz;
BEGIN;
DO $$ BEGIN
 BEGIN UPDATE package SET track_no='PVZ001' WHERE track_no='PVZ002'; RAISE EXCEPTION 'Expected unique violation'; EXCEPTION WHEN unique_violation THEN NULL; END;
 BEGIN UPDATE package SET cell_id=1,status_code='stored' WHERE track_no='PVZ002'; RAISE EXCEPTION 'Expected occupied cell rejection'; EXCEPTION WHEN unique_violation THEN NULL; END;
 BEGIN UPDATE package SET status_code='unknown' WHERE track_no='PVZ002'; RAISE EXCEPTION 'Expected FK violation'; EXCEPTION WHEN foreign_key_violation THEN NULL; END;
END $$;
ROLLBACK;
