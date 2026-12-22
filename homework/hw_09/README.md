# Этап 5. Реализация и тестирование

PostgreSQL 15+. Создать отдельную учебную БД и выполнить последовательно:

```bash
createdb pvz_course
psql -v ON_ERROR_STOP=1 -d pvz_course -f project/sql/01_schema.sql
psql -v ON_ERROR_STOP=1 -d pvz_course -f project/sql/02_seed.sql
psql -v ON_ERROR_STOP=1 -d pvz_course -f project/sql/03_queries.sql
psql -v ON_ERROR_STOP=1 -d pvz_course -f project/tests/01_positive.sql
psql -v ON_ERROR_STOP=1 -d pvz_course -f project/tests/02_negative.sql
```

Запросы: поиск по треку, статус и ячейка, содержимое ячейки, выдачи за день, свободные ячейки, распределение статусов, статистика операторов, история, длительное хранение, загрузка зон. [EXPLAIN](../sql/04_explain.sql) позволяет измерить планы. Фактический запуск не подтверждён.

| № | Правило | Реализация |
|---|---|---|
| 1 | Уникальный трек-номер | UNIQUE |
| 2 | Одна ячейка на посылку | Один FK cell_id |
| 3 | Одна посылка на ячейку | UNIQUE(cell_id) |
| 4 | Запрет повторной выдачи и выдачи возвращённых или утилизированных | Проверка перехода статуса |
| 5 | Операция не раньше приёмки | Триггер |
| 6 | Каждая операция имеет оператора | NOT NULL, FK |
| 7 | Статус из справочника | FK |

[Полный этап проекта](../../project/stage_05/README.md)
