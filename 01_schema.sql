-- 새 SQLite DB에서 한 번 실행한다. 기존 테이블은 삭제하지 않는다.
-- SQLite 전용 설정. 외래 키 검사는 연결마다 트랜잭션 시작 전에 켠다.
PRAGMA foreign_keys = ON;

BEGIN TRANSACTION;

-- SQLite 3.37 이상에서 STRICT는 선언한 자료형을 강제한다.
-- SQLite에는 별도 날짜형이 없어 ISO 형식의 TEXT를 date(), datetime()으로 검사한다.
CREATE TABLE customer (
    customer_id   INTEGER PRIMARY KEY,
    customer_name TEXT NOT NULL CHECK (length(trim(customer_name)) > 0),
    email         TEXT NOT NULL UNIQUE,
    joined_on     TEXT NOT NULL CHECK (date(joined_on) IS NOT NULL AND joined_on = date(joined_on))
) STRICT;

CREATE TABLE menu (
    menu_id      INTEGER PRIMARY KEY,
    menu_name    TEXT NOT NULL UNIQUE,
    category     TEXT NOT NULL CHECK (category IN ('커피', '음료', '차', '디저트')),
    price        INTEGER NOT NULL CHECK (price > 0),
    is_available INTEGER NOT NULL DEFAULT 1 CHECK (is_available IN (0, 1))
) STRICT;

-- 고객 한 명이 여러 번 주문할 수 있다. 주문 시각은 매장 현지 시각이다.
CREATE TABLE cafe_order (
    order_id    INTEGER PRIMARY KEY,
    customer_id INTEGER NOT NULL,
    ordered_at  TEXT NOT NULL CHECK (
        datetime(ordered_at) IS NOT NULL AND ordered_at = datetime(ordered_at)
    ),
    status      TEXT NOT NULL CHECK (status IN ('PREPARING', 'COMPLETED', 'CANCELLED')),
    FOREIGN KEY (customer_id) REFERENCES customer (customer_id)
) STRICT;

-- 같은 주문의 같은 메뉴는 한 줄에 수량으로 합친다. unit_price는 주문 당시 원 단위 가격이다.
CREATE TABLE order_item (
    order_id   INTEGER NOT NULL,
    menu_id    INTEGER NOT NULL,
    quantity   INTEGER NOT NULL CHECK (quantity > 0),
    unit_price INTEGER NOT NULL CHECK (unit_price > 0),
    PRIMARY KEY (order_id, menu_id),
    FOREIGN KEY (order_id) REFERENCES cafe_order (order_id),
    FOREIGN KEY (menu_id) REFERENCES menu (menu_id)
) STRICT;

COMMIT;
