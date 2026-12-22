-- Вводить только после 01_schema.sql, на чистой учебной схеме.
BEGIN;
INSERT INTO pvz.storage_cell(number,size_code,zone,is_faulty) VALUES
('A-01','S','A',false),('A-02','M','A',false),('A-03','L','A',false),
('B-01','M','B',false),('B-02','L','B',false),('B-03','S','B',true),
('C-01','M','C',false),('C-02','S','C',false);
INSERT INTO pvz.pvz_operator(full_name,login,role_code,is_active) VALUES
('Ольга Сергеева','olga','operator',true),
('Максим Лебедев','max','operator',true),
('Елена Васильева','admin','admin',true),
('Денис Климов','denis','operator',false);
SELECT pvz.receive_parcel('PVZ-1001','Ирина Волкова','+79990000001','olga','2026-12-01 09:00+03',1.300,'M');
SELECT pvz.receive_parcel('PVZ-1002','Андрей Петров','+79990000002','max','2026-12-01 09:25+03',0.400,'S');
SELECT pvz.receive_parcel('PVZ-1003','Анна Котова','+79990000003','olga','2026-12-01 09:40+03',3.200,'L');
SELECT pvz.receive_parcel('PVZ-1004','Олег Миронов','+79990000004','max','2026-12-01 10:10+03',1.100,'M');
SELECT pvz.receive_parcel('PVZ-1005','Мария Соколова','+79990000005','olga','2026-12-01 11:00+03',0.200,'S');
SELECT pvz.receive_parcel('PVZ-1006','Павел Орлов','+79990000006','max','2026-12-01 11:20+03',1.800,'M');
SELECT pvz.receive_parcel('PVZ-1007','Алина Смирнова','+79990000007','olga','2026-12-01 12:00+03',0.550,'S');
SELECT pvz.receive_parcel('PVZ-1008','Никита Егоров','+79990000008','max','2026-12-01 12:30+03',0.710,'S');
SELECT pvz.do_parcel_operation('PVZ-1001','olga','place','2026-12-01 09:05+03','A-02');
SELECT pvz.do_parcel_operation('PVZ-1002','max','place','2026-12-01 09:32+03','A-01');
SELECT pvz.do_parcel_operation('PVZ-1003','olga','place','2026-12-01 09:50+03','A-03');
SELECT pvz.do_parcel_operation('PVZ-1004','max','place','2026-12-01 10:18+03','B-01');
SELECT pvz.do_parcel_operation('PVZ-1005','olga','place','2026-12-01 11:08+03','C-02');
SELECT pvz.do_parcel_operation('PVZ-1006','max','place','2026-12-01 11:28+03','C-01');
SELECT pvz.do_parcel_operation('PVZ-1002','max','issue','2026-12-02 10:00+03');
SELECT pvz.do_parcel_operation('PVZ-1004','olga','return','2026-12-03 14:15+03',NULL,'Истёк срок хранения');
SELECT pvz.do_parcel_operation('PVZ-1007','olga','dispose','2026-12-04 10:00+03',NULL,'Повреждена упаковка');
SELECT pvz.do_parcel_operation('PVZ-1008','max','problem','2026-12-04 11:00+03',NULL,'Проверка штрихкода');
COMMIT;
