# Этап 3. Логическая модель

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

## Нормализация
1NF: габариты разделены на три атомарных поля. 2NF: все неключевые поля зависят от полного простого ключа. 3NF: имена статусов и операторов не дублируются в посылках и операциях. Занятость ячейки вычисляется представлением, а не хранится повторно. Текущий статус посылки поддерживается совместно с журналом в транзакции.

| № | Правило | Реализация |
|---|---|---|
| 1 | Уникальный трек-номер | UNIQUE |
| 2 | Одна ячейка на посылку | Один FK cell_id |
| 3 | Одна посылка на ячейку | UNIQUE(cell_id) |
| 4 | Запрет повторной выдачи и выдачи возвращённых или утилизированных | Проверка перехода статуса |
| 5 | Операция не раньше приёмки | Триггер |
| 6 | Каждая операция имеет оператора | NOT NULL, FK |
| 7 | Статус из справочника | FK |

Удаление связанных строк ограничено FK; история сохраняется. Трек, номер ячейки и логин — альтернативные ключи.

[Полный этап проекта](../../project/stage_03/README.md)
