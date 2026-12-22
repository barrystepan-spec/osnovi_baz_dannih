-- Негативные проверки выполняются внутри транзакции с итоговым ROLLBACK.
-- Каждый тест ловит ожидаемую ошибку и считает успехом именно отказ.
BEGIN;
DO $$
DECLARE rejected BOOLEAN;
BEGIN
 -- T06: Уникальный трек.
 rejected:=FALSE;
 BEGIN PERFORM pvz.receive_parcel('PVZ-1001','Дублирование','+700000','olga','2026-12-05 09:00+03');
 EXCEPTION WHEN unique_violation THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T06 failed: duplicate track allowed'; END IF;

 -- T07: Вторая посылка в уже занятой ячейке A-02.
 rejected:=FALSE;
 BEGIN PERFORM pvz.do_parcel_operation('PVZ-1008','olga','place','2026-12-05 10:00+03','A-02');
 EXCEPTION WHEN unique_violation THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T07 failed: occupied cell allowed'; END IF;

 -- T08: Повторная выдача уже выданного отправления.
 rejected:=FALSE;
 BEGIN PERFORM pvz.do_parcel_operation('PVZ-1002','max','issue','2026-12-05 10:01+03');
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T08 failed: second issue allowed'; END IF;

 -- T09: Неактивный оператор.
 rejected:=FALSE;
 BEGIN PERFORM pvz.do_parcel_operation('PVZ-1001','denis','issue','2026-12-05 10:02+03');
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T09 failed: inactive operator allowed'; END IF;

 -- T10: Операция раньше приёмки.
 rejected:=FALSE;
 BEGIN PERFORM pvz.do_parcel_operation('PVZ-1001','olga','issue','2026-11-30 10:00+03');
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T10 failed: early timestamp allowed'; END IF;

 -- T11: Событие без оператора запрещено.
 rejected:=FALSE;
 BEGIN INSERT INTO pvz.parcel_operation(parcel_id,operator_id,operation_type,operated_at)
 VALUES((SELECT id FROM pvz.parcel WHERE track_number='PVZ-1001'),NULL,'issue','2026-12-05 10:10+03');
 EXCEPTION WHEN raise_exception OR not_null_violation THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T11 failed: missing operator allowed'; END IF;

 -- T12: Некорректный статус отсутствует в справочнике.
 rejected:=FALSE;
 BEGIN INSERT INTO pvz.parcel(track_number,recipient_name,recipient_phone,received_at,status_code)
 VALUES('PVZ-INVALID','Тест','+700000','2026-12-05 10:00+03','does-not-exist');
 EXCEPTION WHEN foreign_key_violation THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T12 failed: invalid status allowed'; END IF;

 -- T13: Прямое изменение статуса без регистрации события.
 rejected:=FALSE;
 BEGIN UPDATE pvz.parcel SET status_code='issued',cell_id=NULL WHERE track_number='PVZ-1001';
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T13 failed: direct status update allowed'; END IF;

 -- T14: Нельзя занять неисправную ячейку.
 rejected:=FALSE;
 BEGIN PERFORM pvz.do_parcel_operation('PVZ-1008','olga','place','2026-12-05 12:00+03','B-03');
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T14 failed: faulty cell allowed'; END IF;

 -- T15: Большая посылка в маленькую ячейку.
 PERFORM pvz.receive_parcel('PVZ-BIG-TEST','Тест размера','+700001','olga','2026-12-05 12:00+03',3.100,'L');
 rejected:=FALSE;
 BEGIN PERFORM pvz.do_parcel_operation('PVZ-BIG-TEST','olga','place','2026-12-05 12:05+03','A-01');
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T15 failed: wrong size allowed'; END IF;

 -- T16: Журнал только для добавления.
 rejected:=FALSE;
 BEGIN DELETE FROM pvz.parcel_operation WHERE id=1;
 EXCEPTION WHEN raise_exception THEN rejected:=TRUE; END;
 IF NOT rejected THEN RAISE EXCEPTION 'T16 failed: event deletion allowed'; END IF;

 RAISE NOTICE 'Expected rejections passed: T06-T16';
END $$;
ROLLBACK;
