SET search_path TO pvz;
INSERT INTO cell(number,size,zone) VALUES ('A01','M','A'),('A02','L','A'),('B01','S','B');
INSERT INTO operator(full_name,login) VALUES ('Анна Иванова','anna'),('Илья Смирнов','ilya');
INSERT INTO package(track_no,recipient,weight,length_cm,width_cm,height_cm,received_at,status_code) VALUES ('PVZ001','Получатель 1',1.2,20,15,10,now()-interval '2 hours','received'),('PVZ002','Получатель 2',0.5,10,10,5,now()-interval '1 hour','received');
INSERT INTO operation(package_id,operator_id,kind,occurred_at,status_code) SELECT id,1,'receive',received_at,'received' FROM package;
BEGIN;
UPDATE package SET cell_id=1,status_code='stored' WHERE track_no='PVZ001';
INSERT INTO operation(package_id,operator_id,kind,occurred_at,status_code) SELECT id,1,'store',now(),'stored' FROM package WHERE track_no='PVZ001';
COMMIT;
