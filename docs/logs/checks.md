# 데이터와 제약조건 검증

SQLite 3.50.6 CLI에서 실행했다. 오류를 내는 예제는 매번 새 메모리 DB에 스키마와 샘플을 읽은 뒤 따로 실행했다. [핵심 쿼리 결과](queries.md)

## 테이블별 행 수

```sql
SELECT 'customer' AS table_name, COUNT(*) AS row_count FROM customer
UNION ALL SELECT 'menu', COUNT(*) FROM menu
UNION ALL SELECT 'cafe_order', COUNT(*) FROM cafe_order
UNION ALL SELECT 'order_item', COUNT(*) FROM order_item;
```

| table_name | row_count |
| --- | --- |
| customer | 12 |
| menu | 12 |
| cafe_order | 21 |
| order_item | 42 |

## 주문 건수와 매출 대조

한 주문에 메뉴가 여러 개일 수 있어 주문 번호의 개수와 상세 행 수를 구분한다. 아래 금액 중 완료 상태만 매출로 집계한다.

```sql
SELECT o.status, COUNT(DISTINCT o.order_id) AS orders,
       COUNT(*) AS item_rows, SUM(i.quantity * i.unit_price) AS amount
FROM cafe_order AS o
INNER JOIN order_item AS i ON i.order_id = o.order_id
GROUP BY o.status
ORDER BY o.status;
```

| status | orders | item_rows | amount |
| --- | --- | --- | --- |
| CANCELLED | 1 | 1 | 17500 |
| COMPLETED | 18 | 38 | 215100 |
| PREPARING | 2 | 3 | 17800 |

Q09의 일별 합계가 완료 18건, 215,100원과 일치한다. 완료 주문의 상세 38행을 그대로 세면 20건을 과대 집계한다.

## 외래 키와 DB 무결성

각 파일의 첫 설정은 `PRAGMA foreign_keys = ON;`이다. 첫 번째 결과의 1은 외래 키 검사가 켜졌다는 뜻이다. 두 번째 검사는 위반 행이 없어 아무 행도 출력하지 않았다. 마지막 검사는 DB 내부 구조를 검사한다.

```sql
PRAGMA foreign_keys;
PRAGMA foreign_key_check;
PRAGMA integrity_check;
```

| foreign_keys |
| --- |
| 1 |

| integrity_check |
| --- |
| ok |

## 외래 키 오류 재현

고객 테이블에 없는 999번 고객으로 주문을 만들었다.

```sql
INSERT INTO cafe_order (order_id, customer_id, ordered_at, status)
VALUES (9999, 999, '2026-06-07 12:00:00', 'PREPARING');
```

```text
Error: stepping, FOREIGN KEY constraint failed (19)
```

외래 키가 가리키는 고객이 없어서 SQLite가 입력을 거절했다. 신규 고객이라면 먼저 고객을 등록해야 한다. 여기서는 기존 1번 고객으로 바꿔 성공을 확인한 뒤 테스트 주문을 되돌렸다.

```sql
BEGIN TRANSACTION;
INSERT INTO cafe_order (order_id, customer_id, ordered_at, status)
VALUES (9999, 1, '2026-06-07 12:00:00', 'PREPARING')
RETURNING order_id, customer_id, status;
ROLLBACK;
```

| order_id | customer_id | status |
| --- | --- | --- |
| 9999 | 1 | PREPARING |

## 다른 제약조건 확인

각 명령은 별도로 실행했다. 모두 오류 코드 19로 거절됐다.

| 검사 | 실행한 SQL | SQLite 출력 |
| --- | --- | --- |
| 중복 이메일 | `UPDATE customer SET email = 'haneul@example.com' WHERE customer_id = 2;` | `Error: stepping, UNIQUE constraint failed: customer.email (19)` |
| 필수 이름 | `UPDATE customer SET customer_name = NULL WHERE customer_id = 1;` | `Error: stepping, NOT NULL constraint failed: customer.customer_name (19)` |
| 가입일 형식 | `UPDATE customer SET joined_on = '2026/01/05' WHERE customer_id = 1;` | `Error: stepping, CHECK constraint failed: date(joined_on) IS NOT NULL AND joined_on = date(joined_on) (19)` |
| 수량 하한 | `UPDATE order_item SET quantity = 0 WHERE order_id = 1001 AND menu_id = 1;` | `Error: stepping, CHECK constraint failed: quantity > 0 (19)` |
| 복합 기본 키 | `INSERT INTO order_item VALUES (1001, 1, 1, 3500);` | `Error: stepping, UNIQUE constraint failed: order_item.order_id, order_item.menu_id (19)` |
| 참조 중인 메뉴 | `DELETE FROM menu WHERE menu_id = 1;` | `Error: stepping, FOREIGN KEY constraint failed (19)` |

## ROLLBACK

Q13과 Q14의 변경을 되돌린 뒤 1021번 주문과 12번 메뉴가 모두 원래 값으로 남아 있는지 확인했다.

```sql
SELECT o.order_id, o.status, m.menu_id, m.menu_name, m.is_available
FROM cafe_order AS o CROSS JOIN menu AS m
WHERE o.order_id = 1021 AND m.menu_id = 12;
```

| order_id | status | menu_id | menu_name | is_available |
| --- | --- | --- | --- | --- |
| 1021 | PREPARING | 12 | 딸기라테 | 0 |

같은 연결에서 `03_queries.sql`을 두 번 연속 실행했을 때 두 출력은 동일했다. Q15의 인덱스는 ROLLBACK 다음에 만들어지므로 유지된다.
