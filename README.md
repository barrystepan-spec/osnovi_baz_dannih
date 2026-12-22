# Основы баз данных — учебный проект ПВЗ

**Тема:** система «Учёт в пункте выдачи заказов (ПВЗ)» на PostgreSQL 15+.

Основной результат — пять полноценных Markdown-отчётов, две самостоятельные ER-диаграммы, исполняемые SQL-скрипты, демонстрационные данные и тесты бизнес-правил. За основу принят предоставленный **первый этап** (пять сущностей и семь обязательных правил), без добавления чужой темы.

## Навигация

| Раздел | Содержание |
|---|---|
| [Проект](project/README.md) | Полные этапы 1–5, диаграммы, SQL и тесты |
| [Домашние работы](homework/README.md) | Девять самостоятельных учебных работ |

Референсы использовались для определения состава и глубины разделов, а не для копирования текста и диаграмм: [SATURN-8989](https://github.com/SATURN-8989/Baza_danuh_project), [SpideErik](https://github.com/SpideErik/db_basic/tree/main/prj_01/docs), [loveunites](https://github.com/loveunites/data-base/tree/main/final_project).

## Быстрый запуск

```bash
createdb pvz_course
psql -v ON_ERROR_STOP=1 -d pvz_course -f project/sql/01_schema.sql
psql -v ON_ERROR_STOP=1 -d pvz_course -f project/sql/02_seed.sql
psql -v ON_ERROR_STOP=1 -d pvz_course -f project/sql/03_queries.sql
psql -v ON_ERROR_STOP=1 -d pvz_course -f project/tests/01_positive.sql
psql -v ON_ERROR_STOP=1 -d pvz_course -f project/tests/02_negative.sql
```

Эта последовательность рассчитана на новую пустую БД. Наличие файлов и статическая согласованность документации не заменяют реальный запуск PostgreSQL; инструкции и ожидаемые результаты описаны в этапе 5.
