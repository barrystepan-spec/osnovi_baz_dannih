-- Все ожидаемые ошибки локально ловятся, затем транзакция откатывается.
BEGIN;
DO $$
DECLARE rejected BOOLEAN;
BEGIN
 rejected:=FALSE;
 BEGIN PERFORM pvz.receive_parcel('PVZ-1001','Дубль','+700000','olga','2026-12-05 09:00+03');
 EXCEPTION WHEN unique_violation THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T06 duplicate track unexpectedly accepted'; END IF;

 rejected:=FALSE;
 BEGIN PERFORM pvz.do_parcel_operation('PVZ-1003','olga','place','2026-12-02 12:00+03','A-02');
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T07 placement of occupied parcel unexpectedly accepted'; END IF;

 rejected:=FALSE;
 BEGIN PERFORM pvz.do_parcel_operation('PVZ-1002','max','issue','2026-12-03 10:00+03');
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T08 repeated issue unexpectedly accepted'; END IF;

 rejected:=FALSE;
 BEGIN PERFORM pvz.do_parcel_operation('PVZ-1001','denis','issue','2026-12-05 10:00+03');
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T09 inactive operator unexpectedly accepted'; END IF;

 rejected:=FALSE;
 BEGIN PERFORM pvz.do_parcel_operation('PVZ-1001','olga','issue','2026-11-30 10:00+03');
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T10 early timestamp unexpectedly accepted'; END IF;

 rejected:=FALSE;
 BEGIN INSERT INTO pvz.parcel_operation(parcel_id,operator_id,operation_type,operated_at)
 VALUES(999999,1,'issue',now());
 EXCEPTION WHEN foreign_key_violation THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T11 invalid FK unexpectedly accepted'; END IF;

 rejected:=FALSE;
 BEGIN UPDATE pvz.parcel SET status_code='invalid' WHERE track_number='PVZ-1001';
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T12 direct state update unexpectedly accepted'; END IF;

 rejected:=FALSE;
 BEGIN DELETE FROM pvz.parcel_operation WHERE id=1;
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T13 history deletion unexpectedly accepted'; END IF;

 rejected:=FALSE;
 BEGIN PERFORM pvz.do_parcel_operation('PVZ-1005','olga','place','2026-12-05 12:00+03','B-03');
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T14 faulty-cell move unexpectedly accepted'; END IF;

 RAISE NOTICE 'Negative tests T06-T14 passed (transaction will roll back)';
END $$;
ROLLBACK;
