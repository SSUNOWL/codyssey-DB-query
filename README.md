# 카페 주문 DB · 정보를 깔끔하게 정리하는 디지털 서랍장 만들기

2026년 6월 1일부터 7일까지 카페에서 받은 주문은 총 21건이다. 취소 1건과 준비 중 2건을 제외한 **완료 주문 18건의 매출은 215,100원**이다.

[엑셀과 DB 비교](#엑셀과-관계형-db의-차이) · [INNER JOIN과 LEFT JOIN 비교](#inner-join과-left-join의-결과-차이) · [실행 결과와 스크린샷 15장](docs/logs/queries.md) · [설계와 쿼리 해설](#6-설계와-쿼리-해설) · [Docker 실행](#docker-실행) · [SQL 원문](03_queries.sql) · [무결성 검증](docs/logs/checks.md) · [ERD](docs/images/cafe-erd.svg)

## 1. 미션 개요

### 엑셀과 관계형 DB의 차이

김하늘의 1001번 주문에는 메뉴가 세 종류 있다. 이메일을 변경하거나 고객 번호를 잘못 입력하면 어떻게 될까?

| 비교 기준 | 엑셀 한 시트에 주문을 기록할 때 | 카페 주문 DB |
| --- | --- | --- |
| 관계와 중복 | 메뉴별 세 줄에 이메일을 반복해서 적으면 세 곳을 모두 고쳐야 한다. | 주문을 고객 번호로 연결하므로 `customer`에서 이메일 한 곳만 고친다. |
| 참조 무결성 | 별도 검증 규칙이 없으면 고객 명단에 없는 번호도 입력할 수 있다. | 외래 키(FK)가 고객 번호를 검사한다. 등록된 1번은 허용하고, 등록되지 않은 번호는 거부한다. |

### INNER JOIN과 LEFT JOIN의 결과 차이

고객을 왼쪽, 주문을 오른쪽에 두고 `customer_id`로 연결했다. 한 고객에게 주문이 여러 건이면 주문마다 한 행이 나온다.

| 조인 | 어떤 행을 남기는가 | 필터 적용 전 결과 |
| --- | --- | --- |
| `INNER JOIN` | 양쪽의 고객 번호가 일치하는 행만 반환한다. | 주문 이력이 있는 고객 10명의 주문 **21행** |
| `LEFT JOIN` | 왼쪽 고객을 모두 유지한다. 주문이 없으면 오른쪽 주문 열을 `NULL`로 채운다. | 주문 21행과 미주문 고객 2행을 합쳐 **23행** |

[Q07](docs/screenshots/Q07.png)은 `LEFT JOIN` 후 `WHERE o.order_id IS NULL`로 **강다은과 문태윤**만 찾는다. `INNER JOIN`에서는 두 고객이 조인 단계에서 빠져 같은 조건을 적용하면 0행이다.

### 1001번 영수증 읽기

김하늘의 1001번 영수증은 **주문 1건, 상세 3행, 판매 수량 4개**다. 아메리카노 두 잔은 상세 한 행에 수량 2로 기록한다.

| 1001번 주문 | 주문 당시 단가 | 수량 | 금액 |
| --- | ---: | ---: | ---: |
| 아메리카노 | 3,500원 | 2 | 7,000원 |
| 카페라테 | 4,500원 | 1 | 4,500원 |
| 버터스콘 | 3,200원 | 1 | 3,200원 |
| **합계** | | **4** | **14,700원** |

6월 4일에 아메리카노 가격이 4,000원으로 올랐다. 6월 1일 영수증에 인상된 가격을 적용하면 두 잔에서 1,000원이 더해진다. 그래서 Q06은 메뉴의 현재 가격과 주문 당시 단가를 나란히 보여 주고, 금액은 주문 당시 단가로 계산한다.

![Q06 실행 화면. 1001번 주문의 현재 가격, 주문 단가, 수량, 항목별 금액](docs/screenshots/Q06.png)

## 2. 주제와 데이터 모델

### 테이블의 역할과 기본 키

| 테이블 | 한 행에 저장하는 정보 | 기본 키(PK) | 대표 데이터 |
| --- | --- | --- | --- |
| `customer` | 고객 한 명의 이름, 이메일, 가입일 | `customer_id` | 1번 김하늘은 4회 주문했다. |
| `menu` | 메뉴 한 종류의 현재 가격과 판매 여부 | `menu_id` | 1번 아메리카노는 현재 4,000원이다. |
| `cafe_order` | 주문 한 건의 고객, 시각, 상태 | `order_id` | 1001번은 6월 1일 08시 10분에 접수한 1번 고객의 완료 주문이다. |
| `order_item` | 주문에 담긴 메뉴별 수량과 당시 단가 | `(order_id, menu_id)` | 1001번 주문에서 1번 메뉴를 잔당 3,500원에 두 잔 샀다. |

![고객과 주문, 주문과 주문 상세, 메뉴와 주문 상세의 일대다 관계](docs/images/cafe-erd.svg)

### 기본 키와 외래 키로 연결한 세 가지 1:N 관계

**기본 키(PK)**는 테이블 안의 한 행을 고유하게 식별한다. **외래 키(FK)**는 다른 테이블의 키를 참조해 행을 연결한다. 한 고객의 PK가 여러 주문의 FK로 반복되므로 고객과 주문은 1:N 관계다.

| 부모의 PK (1) | 자식의 FK (N) | 샘플에서 확인하는 관계 |
| --- | --- | --- |
| `customer.customer_id` | `cafe_order.customer_id` | 고객 1번은 주문 1001, 1006, 1013, 1019번에 연결된다. |
| `cafe_order.order_id` | `order_item.order_id` | 1001번 주문 번호가 아메리카노, 카페라테, 버터스콘 세 행에 반복된다. |
| `menu.menu_id` | `order_item.menu_id` | 메뉴 1번은 1001번과 1004번을 비롯한 여러 주문에 등장한다. |

한 주문에 여러 메뉴가 들어가고, 같은 메뉴가 여러 주문에 들어가므로 주문과 메뉴는 **다대다(N:M)** 관계다. 중간 테이블 `order_item`이 이 관계를 두 개의 1:N 관계로 나눈다.

| `order_item`의 기본 키 후보 | 1001번 주문에 적용했을 때 |
| --- | --- |
| `order_id` 하나 | 1001번이 이미 있으므로 두 번째 메뉴인 카페라테를 추가할 수 없다. |
| `menu_id` 하나 | 1번 아메리카노가 이미 팔렸으므로 1004번 주문에서 같은 메뉴를 다시 팔 수 없다. |
| `(order_id, menu_id)` 조합 | `(1001, 1)`, `(1001, 2)`, `(1004, 1)`을 모두 저장할 수 있다. 같은 주문에 아메리카노를 한 잔 더 담으면 `(1001, 1)`의 수량만 2에서 3으로 늘린다. |

**조회할 때**는 `WHERE customer_id = 1`로 `customer`의 기본 키를 검색하면 김하늘 한 명이 나온다. 같은 번호로 `cafe_order`의 외래 키를 검색하면 주문 네 건이 나온다. `JOIN`에서 두 열을 연결하면 각 주문 옆에 고객 이름을 표시할 수 있다.

**입력할 때**는 고객·메뉴 등록 → 주문 등록 → 주문 상세 등록 순서를 지킨다. 자식 행의 FK가 참조하는 부모가 이미 있어야 하기 때문이다. 예를 들어 `order_item`에 `(1001, 1)`을 넣으려면 주문 1001번과 메뉴 1번이 모두 존재해야 한다.

## 3. 요구사항 체크리스트

| 항목 | 확인 결과 | 근거 |
| --- | --- | --- |
| 로컬 DB와 SQL 실행 도구 | Docker Compose로 `cafe` 컨테이너 실행 | 4~5절 |
| 테이블 4개 이상, 1:N 관계 2개 이상 | 테이블 4개, 관계 3개, 모든 테이블에 PK | [스키마](01_schema.sql) |
| 제약조건 | FK 활성화와 참조 무결성 확인, NOT NULL·UNIQUE·CHECK 검증 | [검사 결과](docs/logs/checks.md) |
| 테이블마다 10행 이상 | 고객 12명, 메뉴 12개, 주문 21건, 상세 42행 | [샘플 데이터](02_seed.sql) |
| 핵심 쿼리 15개 | 기본 조회 4개, 조인 4개, 집계 3개, 서브쿼리·수정·삭제·인덱스 각 1개 | [유형별 SQL과 실행 화면](#쿼리별-실행-스크린샷) |
| 쿼리별 설명과 실행 증거 | SQL 주석, 실행 화면 15장, 전체 결과 표 | [스크린샷](docs/screenshots/) · [결과 표](docs/logs/queries.md) |
| 사용 범위 | 백엔드 프레임워크, 뷰, 프로시저, 트리거 사용 없음 | SQL 파일 3개 |

### 쿼리별 실행 스크린샷

쿼리 번호를 누르면 SQL과 실행 화면이 열린다. [결과 표](docs/logs/queries.md)와 [SQL 원문](03_queries.sql)도 함께 확인할 수 있다.

캡처 당시 DB 버전은 SQLite 3.50.6이다. Docker 재현 환경은 Engine 29.7.2, Compose 5.4.0, 컨테이너 내 SQLite 3.54.1이다. [이미지 빌드](#docker-실행) 후 `docker compose run --rm cafe Q07`처럼 번호를 지정한다.

| 유형별 SQL | 핵심 문법 | 실행 스크린샷 | 확인할 내용 |
| --- | --- | --- | --- |
| [기본 조회 4개](03_queries.sql#L7-L32) | WHERE, LIKE, ORDER BY, LIMIT | [Q01](docs/screenshots/Q01.png) · [Q02](docs/screenshots/Q02.png) · [Q03](docs/screenshots/Q03.png) · [Q04](docs/screenshots/Q04.png) | 가격 필터, 이름 검색, 가격 상위 3개, 최근 주문 3건 |
| [조인 4개](03_queries.sql#L36-L65) | INNER JOIN 3개, LEFT JOIN 1개 | [Q05](docs/screenshots/Q05.png) · [Q06](docs/screenshots/Q06.png) · [Q07](docs/screenshots/Q07.png) · [Q08](docs/screenshots/Q08.png) | 준비 중 주문, 영수증, 주문 없는 고객, 치즈케이크 구매 내역 |
| [집계 3개](03_queries.sql#L69-L105) | GROUP BY, COUNT, SUM, AVG, HAVING | [Q09](docs/screenshots/Q09.png) · [Q10](docs/screenshots/Q10.png) · [Q11](docs/screenshots/Q11.png) | 일별 매출, 판매 수량 순위, 재구매 고객의 평균 주문 금액 |
| [서브쿼리 1개](03_queries.sql#L109-L117) | AVG를 사용하는 스칼라 서브쿼리 | [Q12](docs/screenshots/Q12.png) | 판매 중인 메뉴의 평균 가격을 초과한 메뉴 6개 |
| [수정 1개](03_queries.sql#L123-L127) | UPDATE | [Q13](docs/screenshots/Q13.png) | 1021번 주문의 변경된 상태와 ROLLBACK |
| [삭제 1개](03_queries.sql#L129-L135) | DELETE | [Q14](docs/screenshots/Q14.png) | 삭제 대상인 12번 딸기라테와 ROLLBACK |
| [인덱스 1개](03_queries.sql#L141-L143) | CREATE INDEX | [Q15](docs/screenshots/Q15.png) | 같은 Q04를 인덱스 생성 전후로 비교한 실행 계획 |

## 4. 실행 환경

Linux 컨테이너를 지원하는 Docker와 Docker Compose가 필요하다. DB와 SQL 파일은 이미지에 포함된다. Docker 엔진을 시작한 뒤 [compose.yaml](compose.yaml)이 있는 프로젝트 폴더에서 실행한다.

## 5. 실행 방법

### Docker 실행

```powershell
docker version
docker compose build cafe
docker compose run --rm cafe
```

1. `docker version`에 Client와 Server가 모두 표시되는지 확인한다.
2. `docker compose build cafe`로 이미지를 만든다. SQL 파일이나 실행 스크립트를 수정했다면 이미지를 다시 빌드한다.
3. `docker compose run --rm cafe`로 테이블 생성, 샘플 입력, Q01~Q15 실행, 무결성 검사를 한 번에 진행한다. 마지막에 외래 키 위반 내역이 0행이고 `integrity_check` 결과가 `ok`인지 확인한다.

실행할 때마다 컨테이너 안에 새 DB가 만들어진다. 실행이 끝나면 `--rm` 옵션으로 컨테이너가 삭제된다. 특정 쿼리만 확인하려면 [7절](#7-단계별-재현)처럼 명령 끝에 쿼리 번호를 붙인다.

## 6. 설계와 쿼리 해설

### 6-1. SQL의 역할

| 명령 | 이 실습에서 하는 일 |
| --- | --- |
| `CREATE TABLE` | 테이블의 열과 기본 키, 외래 키, 제약조건을 정의한다. |
| `INSERT`, `SELECT` | 부모 행부터 입력한 다음 필요한 행과 열을 읽는다. |
| `UPDATE`, `DELETE` | WHERE로 범위를 정해 주문 상태를 바꾸거나 메뉴 행을 지운다. |
| `JOIN`, `GROUP BY` | 키가 일치하는 행을 연결하고 같은 날짜나 메뉴에 속한 행을 묶어 계산한다. |
| `BEGIN`, `ROLLBACK` | 실습 변경을 한 묶음으로 시작하고 변경 전 상태로 되돌린다. |

### 6-2. 자료형과 제약조건

SQLite의 `STRICT` 테이블은 각 열에 저장할 수 있는 자료형을 검사한다. 그 안에서 허용할 값의 범위는 `CHECK` 등으로 정했다.

| 주요 열 | 자료형을 고른 이유 | 검증 기준 |
| --- | --- | --- |
| `customer_id`, `order_id`, `menu_id` | INTEGER로 이름이 같은 대상도 번호로 구분한다. | 부모에서는 PK로 중복을 막고, 자식에서는 NOT NULL과 FK로 실제 부모를 참조하게 한다. |
| `customer_name`, `email`, `menu_name` | 길이가 달라지는 문자열이라 TEXT를 쓴다. | 모두 NOT NULL이다. 고객명은 공백만 입력할 수 없고 이메일과 메뉴명은 각각 UNIQUE다. |
| `category` | 메뉴를 분류명으로 검색하므로 TEXT로 저장한다. | CHECK로 커피, 음료, 차, 디저트 네 값만 허용한다. |
| `price`, `unit_price`, `quantity` | 가격은 원 단위, 수량은 개 단위라 INTEGER로 저장한다. | 모두 NOT NULL이고 0보다 커야 한다. |
| `joined_on`, `ordered_at` | SQLite에서 날짜와 시각을 고정된 형식의 TEXT로 저장하면 문자열 순서와 시간 순서가 일치한다. | `date()`, `datetime()`의 변환 결과가 NULL이 아니고 원래 값과 같은지 검사한다. |
| `status` | 주문 단계를 바로 읽을 수 있도록 TEXT로 저장한다. | `PREPARING`, `COMPLETED`, `CANCELLED`만 허용한다. |
| `is_available` | 판매 여부 두 가지를 INTEGER로 표시한다. | 판매 중은 1, 판매 중단은 0이다. 값을 생략하면 1이다. |

**NULL과 형식 오류는 별도로 검사한다.** 예를 들어 `joined_on`에 NULL을 넣으면 `NOT NULL`이 거절한다. `'2026/01/05'`는 문자열이지만 `date()`로 해석되지 않아 `CHECK`에서 거절된다. SQLite의 `CHECK`는 조건식의 결과가 NULL이면 통과할 수 있다. 그래서 `joined_on = date(joined_on)`에 더해 `date(joined_on) IS NOT NULL`도 확인한다. [오류를 재현한 SQL과 출력](docs/logs/checks.md#다른-제약조건-확인)

### 6-3. 정규화와 참조 무결성

| 단계 | 1001번 주문에 적용한 원칙 |
| --- | --- |
| 제1정규형(1NF) | 한 칸에 메뉴 목록을 넣지 않고 메뉴별로 한 행씩 기록한다. |
| 제2정규형(2NF) | 주문 시각은 주문 번호에만, 메뉴명은 메뉴 번호에만 달려 있다. 두 번호가 모두 필요한 수량과 주문 당시 단가만 상세에 둔다. |
| 제3정규형(3NF) | 고객 이메일은 고객 번호로 결정되므로 `customer`에 저장한다. 주문은 고객 번호로 이메일을 찾는다. |

각 연결에서 `PRAGMA foreign_keys = ON`으로 FK 검사를 켠다. 샘플 입력 후 [외래 키 검사](docs/logs/checks.md#외래-키와-db-무결성)에서 위반 행은 0건이었다.

### 6-4. Q01~Q04의 검색 조건과 정렬 순서

기본 조회는 `WHERE`로 대상 행을 고르고, `ORDER BY`로 순서를 정한 뒤, 필요한 경우 `LIMIT`으로 개수를 제한한다. 순위를 구할 때는 어떤 행을 먼저 제외하는지가 중요하다.

| 쿼리 | 조건을 적용하는 과정 | 결과를 결정하는 이유 |
| --- | --- | --- |
| [Q01](03_queries.sql#L7-L11) | 커피이면서 판매 중이고 4,500원 이하인 메뉴를 고른다. | `<=`는 경곗값을 포함한다. 아메리카노 4,000원과 카페라테 4,500원이 남는다. |
| [Q02](03_queries.sql#L13-L17) | `LIKE '%라테%'`에서 양쪽의 `%`는 길이가 0 이상인 문자열과 일치한다. | 이름에 ‘라테’가 들어간 4개를 찾는다. 판매 여부로 정렬하므로 판매를 중단한 딸기라테도 마지막에 나온다. |
| [Q03](03_queries.sql#L19-L25) | 판매 중인 메뉴만 가격 내림차순으로 정렬하고 3개를 남긴다. | 5,800원인 딸기라테가 먼저 제외돼 치즈케이크, 자몽에이드, 말차라테가 나온다. |
| [Q04](03_queries.sql#L27-L32) | 고객 1번의 주문 4건을 최신순으로 정렬한 뒤 3건을 고른다. | 1019, 1013, 1006번이 남는다. 시각이 같으면 주문 번호가 큰 행을 먼저 읽는다. |

### 6-5. Q05~Q08의 조인 조건과 결과

#### 고객 10~12번으로 두 조인 비교하기

[두 조인의 차이](#inner-join과-left-join의-결과-차이)를 확인하기 위해 같은 고객 세 명을 대상으로 조인 방식만 바꿨다.

```sql
-- INNER JOIN은 주문과 연결된 고객만 반환한다.
SELECT c.customer_id, c.customer_name, o.order_id, o.status
FROM customer AS c
INNER JOIN cafe_order AS o ON o.customer_id = c.customer_id
WHERE c.customer_id IN (10, 11, 12)
ORDER BY c.customer_id;

-- LEFT JOIN은 주문이 없는 고객도 반환한다.
SELECT c.customer_id, c.customer_name, o.order_id, o.status
FROM customer AS c
LEFT JOIN cafe_order AS o ON o.customer_id = c.customer_id
WHERE c.customer_id IN (10, 11, 12)
ORDER BY c.customer_id;
```

| 고객 | INNER JOIN 결과 (1행) | LEFT JOIN 결과 (3행) |
| --- | --- | --- |
| 10번 임지호 | 1009번 · CANCELLED | 1009번 · CANCELLED |
| 11번 강다은 | 결과에 없음 | 주문 번호와 상태가 모두 NULL |
| 12번 문태윤 | 결과에 없음 | 주문 번호와 상태가 모두 NULL |

임지호는 취소한 주문도 기록에 남아 두 결과에 모두 나온다. Q07에서 `o.order_id IS NULL`로 미주문 고객을 판별할 수 있는 이유는 실제 주문의 기본 키가 항상 값을 갖기 때문이다.

![Q07 실행 스크린샷. LEFT JOIN과 IS NULL로 주문이 없는 강다은과 문태윤 조회](docs/screenshots/Q07.png)

#### 조인할 테이블을 선택하는 기준

- **[Q05 준비 중인 주문](docs/screenshots/Q05.png)** · 주문의 고객 번호로 이름을 찾고 `WHERE o.status = 'PREPARING'`으로 걸러 낸다. 접수 순서대로 1020번 오민재와 1021번 한유진이 남는다.
- **[Q06 영수증](docs/screenshots/Q06.png)** · `order_item`과 `menu`를 `menu_id`로 연결한다. 메뉴명과 현재 가격은 `menu`에서, 단가와 수량은 `order_item`에서 읽는다. 주문 번호가 이미 상세에 있으므로 이 조회에는 고객과 주문 테이블이 필요 없다.
- **[Q08 치즈케이크 구매 내역](docs/screenshots/Q08.png)** · 고객명, 주문 상태, 구매 수량, 메뉴명이 각각 다른 테이블에 있어 네 테이블을 연결한다. 완료 주문 5건 중 1011번에서 두 개를 구매했으므로 치즈케이크 판매 수량은 6개다.

### 6-6. Q09~Q11의 그룹 기준과 집계 단위

`WHERE`로 집계할 행을 고르고 `GROUP BY`로 묶는다. 그룹마다 `COUNT`·`SUM`·`AVG`를 계산한 다음 `HAVING`으로 조건에 맞는 그룹을 남긴다.

**[Q09 일별 매출](03_queries.sql#L69-L78)** · 주문과 상세를 `order_id`로 연결하고 완료 주문만 남긴다. `date(o.ordered_at)`으로 시각을 제외한 뒤 `GROUP BY`로 날짜가 같은 행을 묶는다. 6월 1일 그룹을 영수증별로 펼치면 다음과 같다.

| 주문 번호 | 상세 행 수 | 판매 수량 | 주문 금액 |
| --- | ---: | ---: | ---: |
| 1001 | 3 | 4 | 14,700원 |
| 1002 | 2 | 3 | 9,500원 |
| 1003 | 2 | 2 | 11,300원 |
| **6월 1일 합계** | **7행** | **9개** | **35,500원** |

이 그룹에서 `COUNT(*)`는 7을 반환한다. Q09에서는 `COUNT(DISTINCT o.order_id)`로 중복된 주문 번호를 한 번씩만 세므로 [6월 1일 결과](docs/screenshots/Q09.png)는 **3건, 35,500원**이다. 매출은 각 상세 행의 금액을 모두 더한다. 서로 다른 두 주문의 결제액이 같더라도 둘 다 매출에 포함해야 한다.

Q09는 주문 건수와 매출을 출력한다. [9절 검산 쿼리](#집계-검산)는 여기에 상세 행 수와 판매 수량을 추가해 일주일 전체를 한 번에 계산한다.

| 무엇을 세는가 | 계산식 | 일주일 결과 |
| --- | --- | ---: |
| 영수증 수 | `COUNT(DISTINCT o.order_id)` | 18건 |
| 영수증에 적힌 메뉴 줄 수 | `COUNT(*)` | 38행 |
| 판매한 상품 수 | `SUM(i.quantity)` | 50개 |
| 주문 당시 가격으로 계산한 매출 | `SUM(i.quantity * i.unit_price)` | 215,100원 |

**[Q10 판매 수량 순위](docs/screenshots/Q10.png)** · 메뉴 번호와 이름으로 묶어 판매 수량을 합산한다. 6월 3일 취소된 5잔을 제외하고 아메리카노가 10잔으로 1위다. 판매량이 같은 버터스콘, 초코쿠키, 치즈케이크는 두 번째 정렬 기준인 메뉴 번호 순으로 표시된다.

**[Q11 재구매 고객의 평균 주문 금액](docs/screenshots/Q11.png)** · 영수증 한 장을 평균에 한 번씩 반영하려면 주문별 합계를 먼저 구해야 한다.

| 단계 | 처리 내용 | 결과 |
| --- | --- | --- |
| ① 주문별 중간 집계 | 주문과 상세를 연결해 `WHERE`로 완료 주문만 고르고 주문별로 `SUM(quantity * unit_price)`를 구한다. | 상세 38행 → 영수증 18장 |
| ② 고객 조인 | 영수증의 `customer_id`로 `customer`에서 이름을 가져온다. | 구매 고객 9명의 영수증 18장 |
| ③ 고객별 최종 집계 | 고객별 `AVG(order_total)`을 구하고 `HAVING COUNT(*) >= 2`로 두 번 이상 구매한 고객을 남긴다. | 재구매 고객 6명 |

박서준의 상세 7행은 영수증 3장(9,500원, 15,000원, 13,500원)이다. 주문당 평균은 **38,000원 ÷ 3건 ≈ 12,667원**이다. 상세 7행을 바로 평균 내면 메뉴 한 줄당 금액인 약 5,429원이 나온다.

### 6-7. Q12의 서브쿼리로 평균 가격을 구하는 과정

[Q12](03_queries.sql#L109-L117)는 판매 중인 각 메뉴의 가격을 전체 판매 메뉴의 평균과 비교한다. 안쪽 쿼리가 한 행, 한 열의 값 하나를 반환하므로 바깥쪽 `WHERE`에서 숫자처럼 사용할 수 있다. 이런 쿼리를 스칼라 서브쿼리라고 한다.

1. 안쪽 쿼리의 `AVG(price)`는 판매 중인 메뉴 11개의 가격 합계 50,200원을 11로 나눈다. 평균은 약 4,563.64원이다.
2. 바깥쪽 쿼리는 이 평균을 초과하는 판매 메뉴만 남긴다. 4,500원인 카페라테는 제외되고 4,800원인 콜드브루는 포함된다. [조회 결과](docs/screenshots/Q12.png)는 가격이 높은 순서로 6행이다.

안쪽의 `is_available = 1`은 평균을 계산할 범위를, 바깥쪽의 같은 조건은 결과에 표시할 범위를 정한다. 바깥쪽 조건을 빼면 판매를 중단한 5,800원짜리 딸기라테도 결과에 들어간다.

### 6-8. Q13~Q14의 변경 조건과 트랜잭션

[Q13](docs/screenshots/Q13.png)은 1021번 주문이 준비 중일 때만 완료로 변경한다. [Q14](docs/screenshots/Q14.png)는 12번 딸기라테가 판매 중단 상태이고 주문 이력도 없을 때만 삭제한다. `RETURNING`으로 수정 직후와 삭제 직전의 행을 확인한다. 그 후 `ROLLBACK`으로 되돌리면 [1021번은 다시 준비 중이고 딸기라테도 남는다](docs/logs/checks.md#rollback).

Q13의 `order_id = 1021`은 대상 주문을 한 건으로 좁힌다. 여기에 `status = 'PREPARING'`을 더하면 처리 직전에 1021번이 취소됐더라도 상태를 덮어쓰지 않는다. 이때 변경되는 행은 0개다.

Q14의 `NOT EXISTS`는 주문 이력이 있는 메뉴를 삭제 대상에서 미리 제외한다. 이 조건으로 제외되면 문장이 정상 실행되면서 삭제 건수가 0이 된다. 반면 주문이 참조하는 메뉴를 직접 삭제하려 하면 외래 키 검사가 이를 거부해 오류가 발생한다.

### 6-9. Q15의 복합 인덱스와 실행 계획

[Q04](03_queries.sql#L27-L32)는 1번 고객의 최근 주문 3건을 찾는다. Q15의 `EXPLAIN QUERY PLAN`은 이때 주문을 찾고 정렬하는 방법을 보여 준다.

| 인덱스 | Q04 실행 계획 | 의미 |
| --- | --- | --- |
| 생성 전 | `SCAN cafe_order` + `USE TEMP B-TREE FOR ORDER BY` | 전체 주문을 훑고 따로 정렬한다. |
| 고객 번호만 사용한 경우 | `SEARCH` + `USE TEMP B-TREE FOR ORDER BY` | 고객은 바로 찾지만 최신순 정렬이 남는다. |
| Q15 복합 인덱스 | `SEARCH cafe_order USING INDEX idx_order_customer_recent` | 고객 번호로 찾은 뒤 주문 시각과 주문 번호의 내림차순으로 읽는다. 별도 정렬이 사라진다. |

Q15 화면의 `(customer_id=?)`는 고객 번호로 검색한다는 뜻이다. Q04에서 이 값은 1이다. 고객 번호만 사용한 인덱스는 별도 컨테이너에서 비교했다.

![Q15 실행 화면. 인덱스 생성 전후 Q04의 EXPLAIN QUERY PLAN 비교](docs/screenshots/Q15.png)

실행 시간은 측정하지 않았다. 인덱스는 저장 공간과 갱신 비용이 들기 때문에 자주 쓰는 검색 조건과 정렬 순서에 맞춰 선택한다.

## 7. 단계별 재현

[5절](#docker-실행)에서 이미지를 빌드한 뒤 아래 명령을 실행한다. 각 명령은 같은 샘플 데이터로 시작하므로 원하는 단계만 실행해도 된다. 쿼리 번호는 `Q01`부터 `Q15`까지 지정할 수 있다.

### ① 영수증과 미주문 고객 조회

```powershell
docker compose run --rm cafe Q06
docker compose run --rm cafe Q07
```

- **Q06**에서 1001번 영수증의 아메리카노 두 잔은 주문 당시 단가 3,500원으로 계산해 7,000원이다. 현재 단가는 4,000원이다.
- **Q07**에서 주문 이력이 없는 강다은과 문태윤 두 명이 나온다.

### ② 일별 매출과 평균 가격 비교

```powershell
docker compose run --rm cafe Q09
docker compose run --rm cafe Q12
```

- **Q09**에서 6월 4일의 완료 주문은 3건, 매출은 41,500원이다.
- **Q12**에서 판매 중인 메뉴의 평균 가격 약 4,563.64원을 초과하는 메뉴 6개가 나온다.

### ③ 주문 수정과 메뉴 삭제

```powershell
docker compose run --rm cafe Q05
docker compose run --rm cafe Q13
docker compose run --rm cafe Q14
```

**Q05**에서 준비 중인 1021번 주문을 확인한다. **Q13**은 이 주문의 상태를 `COMPLETED`로 변경하고, **Q14**는 주문 이력이 없는 12번 딸기라테를 삭제한다. Q13과 Q14는 각각 `RETURNING`으로 변경한 행을 보여 준 뒤 `ROLLBACK`으로 원래 상태를 복원한다.

### ④ 인덱스 생성 전후 비교

```powershell
docker compose run --rm cafe Q15
```

**Q15**는 같은 컨테이너에서 인덱스를 만들기 전과 후에 Q04의 실행 계획을 출력한다. 생성 후에는 `USING INDEX idx_order_customer_recent`가 나타나고 별도 정렬 단계가 사라진다.

## 8. 제출 파일

| 파일 | 역할 |
| --- | --- |
| [01_schema.sql](01_schema.sql) | 테이블과 제약조건 생성 |
| [02_seed.sql](02_seed.sql) | 가상 고객과 메뉴, 주문, 주문 상세 입력 |
| [03_queries.sql](03_queries.sql) | 설명을 붙인 핵심 쿼리 15개 |
| [Dockerfile](Dockerfile) · [compose.yaml](compose.yaml) | DB와 실습 파일이 담긴 이미지를 만들고 네트워크 없이 컨테이너 실행 |
| [docker/demo.sh](docker/demo.sh) | 컨테이너에서 DB 초기화, 전체 실행 및 쿼리 번호별 실행 처리 |
| [.dockerignore](.dockerignore) · [.gitattributes](.gitattributes) | 빌드에 필요한 파일만 전달하고 Windows에서도 셸 스크립트의 LF 줄바꿈 유지 |
| [docs/logs/queries.md](docs/logs/queries.md) | 쿼리별 결과 표와 스크린샷, 인덱스 생성 전후 실행 계획 |
| [docs/screenshots/](docs/screenshots/) | Q01~Q15의 SQL 및 실행 결과를 캡처한 PNG 15장 |
| [docs/logs/checks.md](docs/logs/checks.md) | 행 수, 제약조건 오류, 매출 대조, 복원 결과 |
| [docs/images/cafe-erd.svg](docs/images/cafe-erd.svg) | 기본 키, 외래 키, 관계를 표시한 ERD |

## 9. 검증 방법

### 집계 검산

아래 블록 전체를 PowerShell에서 실행해 일주일 합계를 Q09의 일별 결과와 대조한다. `-T` 옵션은 가상 터미널 할당을 끈다. 파이프(`|`)를 통해 SQL을 컨테이너에 전달할 때 사용한다.

```powershell
@'
SELECT COUNT(DISTINCT o.order_id) AS order_count,
       COUNT(*) AS item_rows,
       SUM(i.quantity) AS units_sold,
       SUM(i.quantity * i.unit_price) AS revenue
FROM cafe_order AS o
INNER JOIN order_item AS i ON i.order_id = o.order_id
WHERE o.status = 'COMPLETED';
'@ | docker compose run --rm -T cafe shell
```

기대 결과는 순서대로 `18`, `38`, `50`, `215100`이다. Q09의 날짜별 주문 건수와 매출을 더하면 각각 18건과 215,100원이 된다.

### 무결성과 반복 실행

```powershell
'PRAGMA foreign_keys; PRAGMA foreign_key_check; PRAGMA integrity_check;' | docker compose run --rm -T cafe shell
```

| 검사 | 정상 결과 |
| --- | --- |
| `PRAGMA foreign_keys;` | `1`이면 외래 키 검사가 켜져 있다. |
| `PRAGMA foreign_key_check;` | 부모가 없는 자식 행이 없으므로 결과가 0행이다. |
| `PRAGMA integrity_check;` | DB 내부 구조에 문제가 없으면 `ok`가 나온다. |

`docker compose run --rm cafe`를 두 번 실행하면 매번 새 DB에서 시작한다. 두 번 모두 Q13과 Q14가 각각 한 행을 반환하고 마지막 무결성 검사 결과가 `ok`인지 확인한다.

[실제 검사 결과 및 실패를 재현하는 SQL](docs/logs/checks.md)

## 10. 발생한 문제와 해결 방법

| 증상 | 원인 | 조치 | 재검증 |
| --- | --- | --- | --- |
| Q09에서 완료 주문을 `COUNT(*)`로 세면 38건이 나온다. | 한 주문에 상세가 여러 행이다. | `COUNT(DISTINCT o.order_id)`로 주문 번호를 한 번씩 센다. | [검산 결과](#집계-검산)와 같은 18건이다. |
| `(1001, 1)`을 다시 INSERT하면 UNIQUE 오류가 난다. | 주문 번호와 메뉴 번호의 조합이 이미 존재한다. | 기존 상세의 수량을 변경한다. | 아래 실습에서 변경 후 3, 복원 후 2를 확인한다. |
| `docker version`에 Server가 나타나지 않는다. | Docker 엔진에 연결할 수 없다. | Docker Desktop에서 Linux 엔진을 시작하고 디스크와 메모리 여유를 확인한다. | `docker version`에 Client와 Server가 모두 나타나는지 확인한다. |
| SQL 수정 후에도 Q06에 이전 내용이 보인다. | 이미지에는 빌드 당시의 파일이 들어 있다. | `docker compose build cafe`로 이미지를 다시 만든다. | `docker compose run --rm cafe Q06`에 수정한 SQL이 출력되는지 확인한다. |

아래 PowerShell 명령으로 1001번 주문의 아메리카노 수량을 변경한 뒤 복원 결과까지 한 컨테이너에서 확인한다.

```powershell
@'
BEGIN;
UPDATE order_item SET quantity = quantity + 1
WHERE order_id = 1001 AND menu_id = 1
RETURNING quantity;
ROLLBACK;
SELECT quantity FROM order_item WHERE order_id = 1001 AND menu_id = 1;
'@ | docker compose run --rm -T cafe shell
```
