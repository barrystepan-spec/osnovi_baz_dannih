# Итоговый проект по дисциплине «Основы баз данных»

**Тема:** система «Учёт книг в библиотеке». Предметная область и требования — собственные документы этапов 1–2 (Markdown-версии исходных архивов). Этапы 3–5 — новая реализация по этой теме с PostgreSQL 15+.

| Этап | Результат | Файлы |
|---|---|---|
| 1. Анализ требований | роли, 11 процессов, 11 бизнес-правил, 9 сущностей, 5 требований П1–П5 | [stage_01](stage_01/README.md) + [задание](stage_01/assignment.md) |
| 2. Концептуальная ER-модель | 9 сущностей, 2 слабые, 10 связей, ER в нотации Чена | [stage_02](stage_02/README.md) + [задание](stage_02/assignment.md) |
| 3. Логическая модель | реляционные таблицы, ключи, 3NF, диаграмма | [stage_03](stage_03/README.md) |
| 4. Физическая модель | типы PostgreSQL, индексы, ограничения, триггеры и представления | [stage_04](stage_04/README.md) |
| 5. Реализация | DDL, данные, 10 запросов, положительные/отрицательные SQL-тесты | [stage_05](stage_05/README.md) |

## Структура

```text
project/
├── stage_01/              # решение и задание в Markdown
├── stage_02/              # решение и задание в Markdown
├── stage_03/README.md     # логическое проектирование
├── stage_04/README.md     # физическое проектирование
├── stage_05/README.md     # реализация и тесты
├── diagrams/logical.dot   # исходник схемы Graphviz
├── diagrams/logical.svg   # готовая диаграмма
├── sql/00_reset.sql       # опасно: удаляет схему library
├── sql/01_schema.sql      # DDL и ограничения
├── sql/02_seed.sql        # данные
├── sql/03_queries.sql     # запросы
├── sql/04_explain.sql     # диагностика планов
├── tests/01_positive.sql
└── tests/02_negative.sql
```

## Быстрый запуск

```bash
createdb library_course
psql -v ON_ERROR_STOP=1 -d library_course -f project/sql/01_schema.sql
psql -v ON_ERROR_STOP=1 -d library_course -f project/sql/02_seed.sql
psql -v ON_ERROR_STOP=1 -d library_course -f project/tests/01_positive.sql
psql -v ON_ERROR_STOP=1 -d library_course -f project/tests/02_negative.sql
psql -v ON_ERROR_STOP=1 -d library_course -f project/sql/03_queries.sql
```

**Важно:** в оригинальном этапе 1 есть требование «нет очереди» для продления, но в исходных 9 сущностях нет модели бронирования. Добавлена **1 техническая таблица очереди `reservation`**; предметные 9 сущностей не заменялись. Также добавлено поле места выдачи для контроля книг только для читального зала. Штраф 10 ₽/день и +7 дней за продление — явно указанные учебные допущения (параметры отсутствуют в исходном задании).

**Проверка:** проверено наличие файлов и согласование названий. PostgreSQL-сервер в текущей среде отсутствует; выполнение SQL, конкурентные испытания и измерение П1–П5 требуют запуска на локальном PostgreSQL.
