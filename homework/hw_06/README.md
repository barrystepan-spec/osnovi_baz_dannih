# Этап 2. Концептуальная модель

| Таблица | PK | Атрибуты и FK |
|---|---|---|
| status | code | name, sort_order |
| cell | id | number, size, zone, faulty |
| operator | id | full_name, login, active |
| package | id | track_no, recipient, weight, length_cm, width_cm, height_cm, received_at, status_code FK, cell_id FK |
| operation | id | package_id FK, operator_id FK, kind, occurred_at, status_code FK, comment |

```mermaid
erDiagram
 STATUS ||--o{ PACKAGE : state
 CELL o|--o| PACKAGE : stores
 PACKAGE ||--o{ OPERATION : history
 OPERATOR ||--o{ OPERATION : performs
 STATUS ||--o{ OPERATION : resulting_state
```

Посылка имеет один статус и не более одной ячейки. Ячейка свободна либо содержит одну посылку. Оператор выполняет множество операций; операция относится к одной посылке и одному оператору. Статус операции отражает результат. Слабых сущностей нет: идентификаторы независимы. Получатель хранится атрибутом посылки, отдельная сущность не вводится.

[Полный этап проекта](../../project/stage_02/README.md)
