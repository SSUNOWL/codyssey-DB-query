-- 01_schema.sql과 02_seed.sql 실행 후 사용한다.
-- SQLite 전용 설정. 새 연결에서도 외래 키를 검사한다.
PRAGMA foreign_keys = ON;

-- 기본 조회

-- Q01. 판매 중인 4,500원 이하 커피를 저렴한 순으로 찾는다.
SELECT menu_id, menu_name, price
FROM menu
WHERE category = '커피' AND is_available = 1 AND price <= 4500
ORDER BY price, menu_id;

-- Q02. 이름에 '라테'가 들어가는 메뉴의 가격과 판매 여부를 확인한다.
SELECT menu_name, price, is_available
FROM menu
WHERE menu_name LIKE '%라테%'
ORDER BY is_available DESC, price, menu_id;

-- Q03. 판매 중인 메뉴에서 가격이 높은 3개를 확인한다.
-- Q03, Q04, Q10의 LIMIT은 SQLite에서 결과 행 수를 제한하는 문법이다.
SELECT menu_name, category, price
FROM menu
WHERE is_available = 1
ORDER BY price DESC, menu_id
LIMIT 3;

-- Q04. 1번 고객의 최근 주문 3건을 최신순으로 확인한다.
SELECT order_id, ordered_at, status
FROM cafe_order
WHERE customer_id = 1
ORDER BY ordered_at DESC, order_id DESC
LIMIT 3;

-- 조인

-- Q05. 준비 중인 주문과 고객 이름을 접수 순서대로 확인한다.
SELECT o.order_id, c.customer_name, o.ordered_at
FROM cafe_order AS o
INNER JOIN customer AS c ON c.customer_id = o.customer_id
WHERE o.status = 'PREPARING'
ORDER BY o.ordered_at, o.order_id;

-- Q06. 1001번 영수증에서 현재 가격과 주문 당시 단가를 비교하고 항목별 금액을 구한다.
SELECT m.menu_name, m.price AS current_price, i.unit_price, i.quantity,
       i.unit_price * i.quantity AS line_total
FROM order_item AS i
INNER JOIN menu AS m ON m.menu_id = i.menu_id
WHERE i.order_id = 1001
ORDER BY i.menu_id;

-- Q07. LEFT JOIN으로 주문 이력이 한 건도 없는 고객을 찾는다.
SELECT c.customer_id, c.customer_name
FROM customer AS c
LEFT JOIN cafe_order AS o ON o.customer_id = c.customer_id
WHERE o.order_id IS NULL
ORDER BY c.customer_id;

-- Q08. 치즈케이크를 구매한 고객과 주문별 구매 수량을 확인한다.
SELECT o.order_id, c.customer_name, m.menu_name, i.quantity
FROM customer AS c
INNER JOIN cafe_order AS o ON o.customer_id = c.customer_id
INNER JOIN order_item AS i ON i.order_id = o.order_id
INNER JOIN menu AS m ON m.menu_id = i.menu_id
WHERE m.menu_name = '치즈케이크' AND o.status = 'COMPLETED'
ORDER BY o.ordered_at, o.order_id;

-- 집계 지표는 완료된 주문만 대상으로 한다.

-- Q09. 일별 완료 주문 건수와 매출을 구한다.
-- SQLite의 date()로 시각에서 날짜만 추출한다. 상세가 여러 줄이어도 한 주문은 한 번만 센다.
SELECT date(o.ordered_at) AS sales_date,
       COUNT(DISTINCT o.order_id) AS order_count,
       SUM(i.quantity * i.unit_price) AS revenue
FROM cafe_order AS o
INNER JOIN order_item AS i ON i.order_id = o.order_id
WHERE o.status = 'COMPLETED'
GROUP BY date(o.ordered_at)
ORDER BY sales_date;

-- Q10. 판매 수량 기준 인기 메뉴 5개와 각 메뉴의 매출을 구한다.
SELECT m.menu_name, SUM(i.quantity) AS units_sold,
       SUM(i.quantity * i.unit_price) AS revenue
FROM menu AS m
INNER JOIN order_item AS i ON i.menu_id = m.menu_id
INNER JOIN cafe_order AS o ON o.order_id = i.order_id
WHERE o.status = 'COMPLETED'
GROUP BY m.menu_id, m.menu_name
ORDER BY units_sold DESC, m.menu_id
LIMIT 5;

-- Q11. 두 번 이상 구매한 고객별로 주문 1건당 평균 결제액을 구한다.
-- 상세 금액을 먼저 주문별로 합쳐야 메뉴가 많은 주문도 평균에 한 번만 반영된다.
SELECT c.customer_id, c.customer_name, COUNT(*) AS order_count,
       ROUND(AVG(t.order_total), 0) AS avg_order_amount
FROM customer AS c
INNER JOIN (
    SELECT o.order_id, o.customer_id, SUM(i.quantity * i.unit_price) AS order_total
    FROM cafe_order AS o
    INNER JOIN order_item AS i ON i.order_id = o.order_id
    WHERE o.status = 'COMPLETED'
    GROUP BY o.order_id, o.customer_id
) AS t ON t.customer_id = c.customer_id
GROUP BY c.customer_id, c.customer_name
HAVING COUNT(*) >= 2
ORDER BY avg_order_amount DESC, c.customer_id;

-- 서브쿼리

-- Q12. NOT EXISTS로 주문 이력이 한 건도 없는 고객을 찾아 Q07과 비교한다.
SELECT c.customer_id, c.customer_name
FROM customer AS c
WHERE NOT EXISTS (
    SELECT 1
    FROM cafe_order AS o
    WHERE o.customer_id = c.customer_id
)
ORDER BY c.customer_id;

-- 수정과 삭제는 한 트랜잭션 안에서 실습한다.
-- SQLite의 RETURNING으로 변경한 행을 확인한 뒤 두 변경을 함께 되돌린다.
BEGIN TRANSACTION;

-- Q13. 1021번 주문이 준비 중이면 완료로 바꾸고 변경된 상태를 확인한다.
UPDATE cafe_order
SET status = 'COMPLETED'
WHERE order_id = 1021 AND status = 'PREPARING'
RETURNING order_id, status;

-- Q14. 판매 중단된 12번 메뉴를 주문 이력이 없는 경우에만 삭제하고 삭제된 행을 확인한다.
DELETE FROM menu
WHERE menu_id = 12 AND is_available = 0
  AND NOT EXISTS (
      SELECT 1 FROM order_item AS i WHERE i.menu_id = menu.menu_id
  )
RETURNING menu_id, menu_name, is_available;

ROLLBACK;

-- 인덱스

-- Q15. Q04에서 고객별 최근 주문을 별도 정렬 없이 읽도록 검색 조건과 정렬 순서에 맞춰 인덱스를 만든다.
CREATE INDEX IF NOT EXISTS idx_order_customer_recent
    ON cafe_order (customer_id, ordered_at DESC, order_id DESC);
