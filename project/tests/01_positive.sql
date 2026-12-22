-- Тесты проходят в транзакции с откатом, демоданные не изменяются.
BEGIN;
DO $$
DECLARE n BIGINT; count_cells BIGINT; p_id BIGINT;
BEGIN
 SELECT COUNT(*) INTO count_cells FROM pvz.storage_cell WHERE number='A-02';
 IF count_cells<>1 THEN RAISE EXCEPTION 'T01: no cell A-02'; END IF;
 SELECT COUNT(*) INTO n FROM pvz.parcel WHERE track_number='PVZ-1001' AND status_code='stored';
 IF n<>1 THEN RAISE EXCEPTION 'T02: parcel not stored'; END IF;
 SELECT COUNT(*) INTO n FROM pvz.parcel_operation WHERE operation_type='receive';
 IF n<>8 THEN RAISE EXCEPTION 'T03: unexpected reception count %',n; END IF;
 PERFORM pvz.do_parcel_operation('PVZ-1001','olga','issue','2026-12-05 13:00+03');
 SELECT COUNT(*) INTO n FROM pvz.parcel WHERE track_number='PVZ-1001'
 AND status_code='issued' AND cell_id IS NULL;
 IF n<>1 THEN RAISE EXCEPTION 'T04: successful issue not reflected'; END IF;
 SELECT COUNT(*) INTO n FROM pvz.storage_cell c
 WHERE number='A-02' AND NOT EXISTS(SELECT 1 FROM pvz.parcel p WHERE p.cell_id=c.id);
 IF n<>1 THEN RAISE EXCEPTION 'T05: cell was not freed'; END IF;
 RAISE NOTICE 'Positive tests T01-T05 passed (transaction will roll back)';
END $$;
ROLLBACK;
