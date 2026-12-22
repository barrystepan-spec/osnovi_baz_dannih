# Проверки PostgreSQL

Основные файлы:
- `01_positive.sql`: пять ожидаемых успешных проверок T01–T05.
- `02_negative.sql`: одиннадцать ожидаемых отказов T06–T16.
- `run.ps1`: последовательный запуск из Windows PowerShell на уже созданной **пустой** БД `pvz_course`.

Порядок выполнения из корня репозитория:

```powershell
createdb -U postgres -h localhost pvz_course
powershell -File project/tests/run.ps1 -Database pvz_course -User postgres -HostName localhost
```

В Unix-подобном терминале:
```bash
createdb pvz_course
psql -v ON_ERROR_STOP=1 -d pvz_course -f project/sql/01_schema.sql
psql -v ON_ERROR_STOP=1 -d pvz_course -f project/sql/02_seed.sql
psql -v ON_ERROR_STOP=1 -d pvz_course -f project/tests/01_positive.sql
psql -v ON_ERROR_STOP=1 -d pvz_course -f project/tests/02_negative.sql
```

Тесты T01–T16 предназначены для учебного демонстрационного набора, создаваемого `02_seed.sql`. Оба файла используют ROLLBACK. Запускать `01_schema.sql` и `02_seed.sql` повторно в той же базе без очистки нельзя.

**Контроль конкуренции:** дополнительно выполнить две одновременные попытки размещения разных посылок в одной ячейке. Уникальность `parcel.cell_id` должна разрешить не более одного размещения.

**Проверка непрерывной интеграции:** [workflow](../../.github/workflows/pvz-postgres.yml) запускает эти скрипты в контейнере PostgreSQL 15. До появления успешного run в GitHub Actions не утверждается, что проверки на сервере завершились успешно.
