# 카페 주문 DB · 정보를 깔끔하게 정리하는 디지털 서랍장 만들기

2026년 6월 1일부터 7일까지 카페에서 받은 주문 21건을 SQLite에 저장했다. 취소 1건과 준비 중 2건을 제외한 **완료 주문 18건의 매출은 215,100원**이다.

[실행 스크린샷 15장과 결과 표](docs/logs/queries.md) · [INNER JOIN과 LEFT JOIN 비교](#inner-join과-left-join의-결과-차이) · [설계와 쿼리 해설](#6-설계와-쿼리-해설) · [Docker 실행](#docker-실행) · [SQL 원문](03_queries.sql) · [무결성 검증](docs/logs/checks.md) · [ERD](docs/images/cafe-erd.svg)

## 1. 미션 개요

김하늘 고객의 1001번 영수증에는 **주문 1건, 상세 3행, 판매 수량 4개**가 기록된다. `cafe_order`에는 영수증 한 장을 한 행으로 저장한다. `order_item`에는 메뉴별로 한 행을 저장하므로 아메리카노 두 잔은 수량이 2인 한 행이 된다.

| 1001번 주문 | 주문 당시 단가 | 수량 | 금액 |
| --- | ---: | ---: | ---: |
| 아메리카노 | 3,500원 | 2 | 7,000원 |
| 카페라테 | 4,500원 | 1 | 4,500원 |
| 버터스콘 | 3,200원 | 1 | 3,200원 |
| **합계** | | **4** | **14,700원** |

6월 4일에 아메리카노 가격이 4,000원으로 올랐다. 6월 1일 영수증에 인상된 가격을 적용하면 두 잔에서 1,000원이 더해진다. 그래서 Q06은 메뉴의 현재 가격과 주문 당시 단가를 나란히 보여 주고, 금액은 주문 당시 단가로 계산한다.

![Q06 실행 화면. 1001번 주문의 현재 가격, 주문 단가, 수량, 항목별 금액](docs/screenshots/Q06.png)

## 2. 주제와 데이터 모델

### 테이블마다 한 행이 뜻하는 것

| 테이블 | 한 행의 의미와 역할 | 실제 샘플 |
| --- | --- | --- |
| `customer` | 고객 한 명의 이름, 이메일, 가입일을 한 곳에서 관리한다. | 1번 김하늘은 4번 주문했다. 11번 강다은은 가입 후 주문한 적이 없다. |
| `menu` | 메뉴 한 종류의 이름, 분류, 현재 가격, 판매 여부를 관리한다. | 1번 아메리카노는 현재 4,000원이다. 12번 딸기라테는 판매를 중단했다. |
| `cafe_order` | 영수증 한 장에 공통인 고객 번호, 주문 시각, 상태를 저장한다. | 1001번은 6월 1일 08시 10분에 접수한 1번 고객의 완료 주문이다. |
| `order_item` | 한 주문에 담긴 메뉴 한 종류의 수량과 당시 단가를 기록한다. | `(1001, 1, 2, 3500)`은 1001번 주문에서 1번 메뉴를 개당 3,500원에 두 개 샀다는 뜻이다. |

![고객과 주문, 주문과 주문 상세, 메뉴와 주문 상세의 일대다 관계](docs/images/cafe-erd.svg)

### 기본 키와 외래 키로 연결한 세 가지 1:N 관계

**기본 키(PK)**는 한 테이블에서 각 행을 유일하게 식별한다. 예를 들어 고객 이름이 같아도 `customer_id`로 두 고객을 구별한다.

**외래 키(FK)**는 자식 행이 어느 부모 행을 참조하는지 나타낸다. 부모 한 행의 번호가 여러 자식 행에서 반복될 수 있어 1:N 관계가 된다.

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
| 로컬 DB와 SQL 실행 도구 | SQLite CLI로 실행 | 4~5절 |
| 테이블 4개 이상, 1:N 관계 2개 이상 | 테이블 4개, 관계 3개, 모든 테이블에 PK | [스키마](01_schema.sql) |
| 제약조건 | FK, NOT NULL, UNIQUE, CHECK 위반 차단 | [오류 재현](docs/logs/checks.md) |
| 테이블마다 10행 이상 | 고객 12명, 메뉴 12개, 주문 21건, 상세 42행 | [샘플 데이터](02_seed.sql) |
| 핵심 쿼리 15개 | 기본 조회 4개, 조인 4개, 집계 3개, 서브쿼리·수정·삭제·인덱스 각 1개 | [유형별 SQL과 실행 화면](#쿼리별-실행-스크린샷) |
| 쿼리별 설명과 실행 증거 | SQL 주석, 실행 화면 15장, 전체 결과 표 | [스크린샷](docs/screenshots/) · [결과 표](docs/logs/queries.md) |
| 사용 범위 | 백엔드 프레임워크, 뷰, 프로시저, 트리거 사용 없음 | SQL 파일 3개 |
| 보너스 3종 | 두 풀이 비교, FK 오류 실험, 지표 3개 | 11절 |

### 쿼리별 실행 스크린샷

아래 쿼리 번호를 누르면 **SQL과 실행 결과가 함께 나온 스크린샷**이 열린다. [실행 기록](docs/logs/queries.md)에서는 Q01~Q15의 결과 표 아래에 해당 스크린샷을 첨부했다.

Windows에서 Git Bash와 SQLite CLI 3.50.6으로 `sh docker/demo.sh Q06`처럼 번호를 지정해 실행하고, 브라우저 터미널(xterm.js)에 출력된 화면을 캡처했다. 각 쿼리의 원문은 [03_queries.sql](03_queries.sql)에 있다.

| 유형별 SQL | 핵심 문법 | 실행 스크린샷 | 확인할 내용 |
| --- | --- | --- | --- |
| [기본 조회 4개](03_queries.sql#L7-L32) | WHERE, LIKE, ORDER BY, LIMIT | [Q01](docs/screenshots/Q01.png) · [Q02](docs/screenshots/Q02.png) · [Q03](docs/screenshots/Q03.png) · [Q04](docs/screenshots/Q04.png) | 가격 필터, 이름 검색, 가격 상위 3개, 최근 주문 3건 |
| [조인 4개](03_queries.sql#L36-L65) | INNER JOIN 3개, LEFT JOIN 1개 | [Q05](docs/screenshots/Q05.png) · [Q06](docs/screenshots/Q06.png) · [Q07](docs/screenshots/Q07.png) · [Q08](docs/screenshots/Q08.png) | 준비 중 주문, 영수증, 주문 없는 고객, 치즈케이크 구매 내역 |
| [집계 3개](03_queries.sql#L69-L105) | GROUP BY, COUNT, SUM, AVG, HAVING | [Q09](docs/screenshots/Q09.png) · [Q10](docs/screenshots/Q10.png) · [Q11](docs/screenshots/Q11.png) | 일별 매출, 판매 수량 순위, 재구매 고객의 평균 주문 금액 |
| [서브쿼리 1개](03_queries.sql#L109-L117) | NOT EXISTS | [Q12](docs/screenshots/Q12.png) | Q07과 동일한 고객 2명 |
| [수정 1개](03_queries.sql#L123-L127) | UPDATE | [Q13](docs/screenshots/Q13.png) | 1021번 주문의 변경된 상태와 ROLLBACK |
| [삭제 1개](03_queries.sql#L129-L135) | DELETE | [Q14](docs/screenshots/Q14.png) | 삭제 대상인 12번 딸기라테와 ROLLBACK |
| [인덱스 1개](03_queries.sql#L141-L143) | CREATE INDEX | [Q15](docs/screenshots/Q15.png) | 같은 Q04를 인덱스 생성 전후로 비교한 실행 계획 |

## 4. 실행 환경

Docker로 실행하려면 Linux 컨테이너를 지원하는 Docker와 Compose가 필요하다. SQLite는 이미지에 포함된다.

PC에서 직접 실행할 때는 `STRICT` 테이블을 지원하는 **SQLite 3.37.0 이상**이 필요하다. Windows 11의 SQLite CLI 3.50.6으로 SQL 결과를 검증했다. CLI는 [SQLite 공식 다운로드](https://www.sqlite.org/download.html)에서 받을 수 있다.

## 5. 실행 방법

### Docker 실행

```powershell
docker version
docker compose build cafe
docker compose run --rm cafe Q06
```

`docker version`에 Client와 Server가 모두 표시되어야 한다. Q06에서 아메리카노의 현재 가격은 4,000원, 주문 당시 단가는 3,500원, 두 잔의 금액은 7,000원이다.

```powershell
# 일별 매출과 주문 수를 확인한다. 6월 4일은 3건, 41,500원이다.
docker compose run --rm cafe Q09

# 준비 중인 주문을 확인하고 1021번을 완료로 변경한 뒤 되돌린다.
docker compose run --rm cafe Q05
docker compose run --rm cafe Q13

# 주문 이력이 없는 딸기라테를 삭제한 뒤 되돌린다.
docker compose run --rm cafe Q14

# Q04 실행 계획에서 전체 스캔이 인덱스 검색으로 바뀌는지 비교한다.
docker compose run --rm cafe Q15
```

| 목적 | 실행 명령 |
| --- | --- |
| 15개 전체 실행과 무결성 확인 | `docker compose run --rm cafe` |
| 한 쿼리만 실행 | `docker compose run --rm cafe Q01`에서 번호를 Q01~Q15로 변경 |
| 샘플이 들어 있는 SQLite 콘솔 열기 | `docker compose run --rm cafe shell` |
| 빈 DB에서 7절의 단계별 실습 시작 | `docker compose run --rm cafe empty` |

`shell` 모드에서는 `sqlite>`가 보이면 다음을 한 줄씩 입력한다. 외래 키 검사는 1, 주문 상세는 42행이 나와야 한다. 같은 세션에서 직접 작성한 SQL도 실행할 수 있다.

```text
.tables
.schema order_item
PRAGMA foreign_keys;
SELECT COUNT(*) FROM order_item;
.quit
```

**초기화와 종료** · 실행할 때마다 메모리에 새 DB를 만든다. 세션을 종료하면 `--rm`이 컨테이너를 삭제한다. 다시 실행하면 원래 샘플로 돌아오며 PC의 `cafe.db`는 그대로 남는다. SQL이나 실행 스크립트를 수정한 경우 `docker compose build cafe`로 이미지를 다시 만든다.

Docker의 [일회성 컨테이너 실행 옵션](https://docs.docker.com/reference/cli/docker/compose/run/)과 Alpine의 [SQLite 패키지](https://pkgs.alpinelinux.org/package/v3.23/main/x86_64/sqlite)를 참고했다.

### PC에서 SQLite로 직접 실행하기

SQL 파일 세 개가 있는 폴더에서 실행한다. `:memory:`를 사용하므로 다시 실행할 때마다 빈 DB로 시작한다.

```sh
sqlite3 -batch -bail -header -markdown ":memory:" ".read 01_schema.sql" ".read 02_seed.sql" ".read 03_queries.sql"
```

Windows PowerShell에서 Android SDK에 포함된 SQLite를 쓸 때는 다음 명령으로 실행할 수 있다.

```powershell
$sqlite = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\sqlite3.exe"
& $sqlite -batch -bail -header -markdown ":memory:" ".read 01_schema.sql" ".read 02_seed.sql" ".read 03_queries.sql"
```

Q01~Q14는 표를 출력한다. Q15의 `CREATE INDEX`는 성공해도 결과 행이 없으므로 7절에서 생성 여부를 따로 확인한다.

## 6. 설계와 쿼리 해설

### 6-1. 명령어와 SQL의 역할

| 명령 | 이 실습에서 하는 일 |
| --- | --- |
| `.read 파일명` | SQLite CLI가 파일에 적힌 SQL을 순서대로 실행한다. |
| `-batch -bail` | 대화형 입력 없이 실행하고 첫 오류에서 멈춘다. |
| `-header -markdown` | 열 이름을 포함해 결과를 마크다운 표로 출력한다. |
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

### 6-3. 고객 정보의 중복과 참조 무결성

한 시트에서 1001번 영수증을 메뉴별 세 줄로 적으면 김하늘의 이메일도 세 번 반복될 수 있다. 한 줄만 수정하면 같은 고객에게 서로 다른 이메일이 남는다. 이 문제를 줄이기 위해 다음 순서로 데이터를 분리했다.

1. 메뉴마다 반복되는 주문 시각과 상태를 `cafe_order`에 한 번만 기록한다. 주문을 취소할 때도 한 행만 바꾸면 된다.
2. 여러 주문에서 반복되는 고객 정보와 메뉴 정보를 각각 `customer`, `menu`로 옮긴다. 김하늘의 이메일은 고객 한 행에서 관리한다.
3. 주문과 메뉴의 조합마다 달라지는 수량과 주문 당시 단가는 `order_item`에 남긴다. 메뉴의 현재 가격과 과거 판매 단가는 서로 다른 시점의 값이므로 둘 다 필요하다.

테이블을 나눈 뒤에는 잘못된 번호로 연결되는 일을 막아야 한다. 각 SQL 파일은 트랜잭션을 시작하기 전에 `PRAGMA foreign_keys = ON`으로 외래 키 검사를 켠다. [고객 999번으로 주문을 등록한 실험](docs/logs/checks.md#외래-키-오류-재현)에서 DB는 존재하지 않는 고객을 참조하는 행을 거절했다.

### 6-4. Q01~Q04의 검색 조건과 정렬 순서

기본 조회는 `WHERE`로 대상 행을 고르고, `ORDER BY`로 순서를 정한 뒤, 필요한 경우 `LIMIT`으로 개수를 제한한다. 순위를 구할 때는 어떤 행을 먼저 제외하는지가 중요하다.

| 쿼리 | 조건을 적용하는 과정 | 결과를 결정하는 이유 |
| --- | --- | --- |
| [Q01](03_queries.sql#L7-L11) | 커피이면서 판매 중이고 4,500원 이하인 메뉴를 고른다. | `<=`는 경곗값을 포함한다. 아메리카노 4,000원과 카페라테 4,500원이 남는다. |
| [Q02](03_queries.sql#L13-L17) | `LIKE '%라테%'`에서 양쪽의 `%`는 길이가 0 이상인 문자열과 일치한다. | 이름에 ‘라테’가 들어간 4개를 찾는다. 판매 여부로 정렬하므로 판매를 중단한 딸기라테도 마지막에 나온다. |
| [Q03](03_queries.sql#L19-L25) | 판매 중인 메뉴만 가격 내림차순으로 정렬하고 3개를 남긴다. | 5,800원인 딸기라테가 먼저 제외돼 치즈케이크, 자몽에이드, 말차라테가 나온다. |
| [Q04](03_queries.sql#L27-L32) | 고객 1번의 주문 4건을 최신순으로 정렬한 뒤 3건을 고른다. | 1019, 1013, 1006번이 남는다. 시각이 같으면 주문 번호가 큰 행을 먼저 읽는다. |

### 6-5. Q05~Q08의 조인 조건과 결과

#### INNER JOIN과 LEFT JOIN의 결과 차이

**INNER JOIN은 양쪽 테이블에서 `ON` 조건이 일치하는 행만 반환한다. LEFT JOIN은 일치하는 행이 없어도 왼쪽 테이블의 행을 보존하고, 오른쪽 테이블의 열을 NULL로 채운다.** 두 방식 모두 한 고객에게 주문이 여러 건 있으면 주문 수만큼 행이 나온다.

아래 두 쿼리는 왼쪽에 고객(`c`), 오른쪽에 주문(`o`)을 두고 같은 고객 10~12번을 조회한다. 조인 방식만 바꿔 차이를 확인할 수 있다.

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

임지호는 주문을 취소했지만 1009번 기록이 남아 있다. `ON` 조건은 고객 번호만 비교하므로 양쪽 결과에 모두 포함된다. 강다은과 문태윤은 주문 기록 자체가 없다.

**Q07에서 LEFT JOIN이 필요한 이유**는 주문이 없는 고객을 찾기 위해서다. 전체 고객으로 범위를 넓히면 INNER JOIN은 주문 21행, LEFT JOIN은 주문 21행에 미주문 고객 2행을 더한 23행을 반환한다. 여기에 `WHERE o.order_id IS NULL`을 적용하면 INNER JOIN은 0행, LEFT JOIN은 아래 두 행을 반환한다. 실제 주문의 기본 키는 NULL일 수 없으므로 연결에 실패한 행만 남는다.

![Q07 실행 스크린샷. LEFT JOIN과 IS NULL로 주문이 없는 강다은과 문태윤 조회](docs/screenshots/Q07.png)

#### 조인할 테이블을 선택하는 기준

- **[Q05 준비 중인 주문](docs/screenshots/Q05.png)** · 주문의 고객 번호로 이름을 찾고 `WHERE o.status = 'PREPARING'`으로 걸러 낸다. 접수 순서대로 1020번 오민재와 1021번 한유진이 남는다.
- **[Q06 영수증](docs/screenshots/Q06.png)** · `order_item`과 `menu`를 `menu_id`로 연결한다. 메뉴명과 현재 가격은 `menu`에서, 단가와 수량은 `order_item`에서 읽는다. 주문 번호가 이미 상세에 있으므로 이 조회에는 고객과 주문 테이블이 필요 없다.
- **[Q08 치즈케이크 구매 내역](docs/screenshots/Q08.png)** · 고객명, 주문 상태, 구매 수량, 메뉴명이 각각 다른 테이블에 있어 네 테이블을 연결한다. 완료 주문 5건 중 1011번에서 두 개를 구매했으므로 치즈케이크 판매 수량은 6개다.

### 6-6. Q09~Q11의 그룹 기준과 집계 단위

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

**[Q11 재구매 고객의 평균 주문 금액](docs/screenshots/Q11.png)** · 고객 한 명의 주문마다 상세 행 수가 다르므로 주문별 합계를 먼저 구하고 고객별로 평균을 낸다. 박서준의 주문은 다음 두 단계를 거친다.

1. **상세 7행 → 영수증 3장**. 안쪽 쿼리에서 주문별로 합산하면 1002번 9,500원, 1008번 15,000원, 1018번 13,500원이다.
2. **영수증 3장 → 고객 1명**. 바깥 쿼리에서 고객별로 묶고 `HAVING COUNT(*) >= 2`로 재구매 고객을 고른다. `AVG(order_total)`을 원 단위로 반올림하면 38,000원 ÷ 3건 ≈ **12,667원**이다.

상세 금액에 바로 평균을 적용하면 38,000원 ÷ 7행 ≈ 5,429원으로, 메뉴 한 줄당 평균이 나온다.

**WHERE와 HAVING의 차이**는 조건을 검사하는 시점과 대상이다.

| Q11의 처리 단계 | 조건과 계산 | 남는 데이터 |
| --- | --- | --- |
| 집계 전 행 필터 | `WHERE o.status = 'COMPLETED'`로 취소·준비 중 주문을 제외한다. | 완료 주문의 상세 38행 |
| 주문별 중간 집계 | 주문 번호와 고객 번호로 묶고 `SUM(quantity * unit_price)`를 구한다. | 영수증 18장 |
| 고객별 최종 집계 | 고객별로 영수증을 묶어 `COUNT(*)`와 `AVG(order_total)`을 구한다. | 구매 고객 9명 |
| 집계 후 그룹 필터 | `HAVING COUNT(*) >= 2`로 영수증이 한 장인 고객을 제외한다. | 재구매 고객 6명 |

### 6-7. Q12의 상관 서브쿼리와 NOT EXISTS

[Q12](03_queries.sql#L109-L117)의 안쪽 쿼리는 바깥쪽 고객 행의 `c.customer_id`를 참조한다. 이렇게 바깥 행의 값에 따라 조건이 달라지는 쿼리를 상관 서브쿼리라고 한다. `EXISTS`는 일치하는 행의 존재 여부만 확인하므로 `SELECT 1`의 1은 주문 건수와 무관하다.

| 바깥쪽 고객 | 안쪽에서 찾은 주문 | `NOT EXISTS` 결과 |
| --- | --- | --- |
| 10번 임지호 | 취소한 1009번 주문이 있다. | 거짓이므로 제외한다. |
| 11번 강다은 | 주문이 없다. | 참이므로 포함한다. |

조건에 `AND o.status = 'COMPLETED'`를 추가하면 질문이 ‘완료한 주문이 없는 고객’으로 바뀐다. 이때는 임지호도 포함되어 결과가 2명에서 3명으로 늘어난다.

### 6-8. Q13~Q14의 변경 조건과 트랜잭션

[Q13](docs/screenshots/Q13.png)은 1021번 주문이 준비 중일 때만 완료로 변경한다. [Q14](docs/screenshots/Q14.png)는 12번 딸기라테가 판매 중단 상태이고 주문 이력도 없을 때만 삭제한다. `RETURNING`으로 수정 직후와 삭제 직전의 행을 확인한다. 그 후 `ROLLBACK`으로 되돌리면 [1021번은 다시 준비 중이고 딸기라테도 남는다](docs/logs/checks.md#rollback).

Q13의 `order_id = 1021`은 대상 주문을 한 건으로 좁힌다. 여기에 `status = 'PREPARING'`을 더하면 처리 직전에 1021번이 취소됐더라도 상태를 덮어쓰지 않는다. 이때 변경되는 행은 0개다.

Q14의 `NOT EXISTS`는 주문 이력이 있는 메뉴를 삭제 대상에서 미리 제외한다. 이 조건으로 제외되면 문장이 정상 실행되면서 삭제 건수가 0이 된다. 반면 주문이 참조하는 메뉴를 직접 삭제하려 하면 외래 키 검사가 이를 거부해 오류가 발생한다.

### 6-9. Q15의 복합 인덱스와 실행 계획

[Q04](03_queries.sql#L27-L32)는 1번 고객의 최근 주문 3건을 찾는다. Q15의 인덱스는 **고객 번호 → 주문 시각 내림차순 → 주문 번호 내림차순**으로 정렬한다. 고객 번호로 범위를 좁힌 뒤 최신순으로 읽을 수 있고, 주문 시각이 같을 때도 순서가 일정하다.

| Q04 실행 계획 | SQLite가 선택한 방법 |
| --- | --- |
| 생성 전 | `SCAN cafe_order`로 테이블을 훑고 `USE TEMP B-TREE FOR ORDER BY`로 따로 정렬한다. |
| 생성 후 | `SEARCH cafe_order USING INDEX idx_order_customer_recent`로 해당 고객을 찾는다. 별도 정렬 단계가 사라졌다. |

![Q15 실행 화면. 인덱스 생성 전후 Q04의 EXPLAIN QUERY PLAN 비교](docs/screenshots/Q15.png)

이 실험에서 확인한 것은 실행 계획의 변화다. 실제 시간 단축 폭은 측정하지 않았다. 인덱스는 저장 공간을 차지하고 데이터 변경 때 갱신해야 하므로 조회 조건과 정렬 순서를 보고 선택한다.

## 7. 단계별 재현

아래 예시는 SQLite CLI에서 한 줄씩 실행한다. 터미널에서 `sqlite3 :memory:`로 시작한다. 파일로 보관하려면 새 파일명으로 `sqlite3 cafe.db`를 실행한다. PowerShell에서 5절의 경로를 지정했다면 `& $sqlite ":memory:"`로 시작할 수 있다.

**① 스키마 확인** · `.tables`에 `cafe_order`, `customer`, `menu`, `order_item`이 나타난다.

```text
.read 01_schema.sql
.tables
```

**② 샘플 입력** · 상세 행 수는 42이고 외래 키 위반은 없어야 한다.

```text
.read 02_seed.sql
SELECT COUNT(*) FROM order_item;
PRAGMA foreign_key_check;
```

**③ 조회와 변경 실습** · 마지막 두 표에는 완료로 바뀐 1021번 주문과 삭제한 딸기라테가 표시된다. 인덱스 목록에 `idx_order_customer_recent`가 나타난다.

```text
.headers on
.mode markdown
.read 03_queries.sql
.indexes cafe_order
```

**④ 복원 및 인덱스 확인** · 주문 상태는 다시 `PREPARING`이고 12번 메뉴도 남는다. 마지막 실행 계획에서 `USING INDEX idx_order_customer_recent`를 확인한다.

```sql
SELECT status FROM cafe_order WHERE order_id = 1021;
SELECT menu_name FROM menu WHERE menu_id = 12;
EXPLAIN QUERY PLAN
SELECT order_id, ordered_at, status
FROM cafe_order WHERE customer_id = 1
ORDER BY ordered_at DESC, order_id DESC LIMIT 3;
```

이미 초기화된 `cafe.db`는 ③부터 실행한다. Q13~Q14는 `BEGIN`부터 `ROLLBACK`까지 함께 실행해야 샘플이 복원된다. 종료 명령은 `.quit`이다.

## 8. 제출 파일

| 파일 | 역할 |
| --- | --- |
| [01_schema.sql](01_schema.sql) | 테이블과 제약조건 생성 |
| [02_seed.sql](02_seed.sql) | 가상 고객과 메뉴, 주문, 주문 상세 입력 |
| [03_queries.sql](03_queries.sql) | 설명을 붙인 핵심 쿼리 15개 |
| [Dockerfile](Dockerfile) · [compose.yaml](compose.yaml) | SQLite와 실습 파일이 담긴 이미지를 만들고 네트워크 없이 컨테이너 실행 |
| [docker/demo.sh](docker/demo.sh) | 전체 실행, 번호별 실행, 대화형 콘솔 선택 |
| [.dockerignore](.dockerignore) · [.gitattributes](.gitattributes) | 빌드에 필요한 파일만 전달하고 Windows에서도 셸 스크립트의 LF 줄바꿈 유지 |
| [docs/logs/queries.md](docs/logs/queries.md) | 쿼리별 결과 표와 스크린샷, 인덱스 생성 전후 실행 계획 |
| [docs/screenshots/](docs/screenshots/) | Q01~Q15의 SQL 및 실행 결과를 캡처한 PNG 15장 |
| [docs/logs/checks.md](docs/logs/checks.md) | 행 수, 제약조건 오류, 매출 대조, 복원 결과 |
| [docs/images/cafe-erd.svg](docs/images/cafe-erd.svg) | 기본 키, 외래 키, 관계를 표시한 ERD |

## 9. 검증 방법

### 집계 검산

5절의 `shell` 모드나 7절에서 샘플을 읽은 SQLite 콘솔에서 아래 SQL을 실행한다. 일별로 묶지 않고 전체 기간을 한 번에 계산해 Q09의 합계와 대조한다.

```sql
SELECT COUNT(DISTINCT o.order_id) AS order_count,
       COUNT(*) AS item_rows,
       SUM(i.quantity) AS units_sold,
       SUM(i.quantity * i.unit_price) AS revenue
FROM cafe_order AS o
INNER JOIN order_item AS i ON i.order_id = o.order_id
WHERE o.status = 'COMPLETED';
```

기대 결과는 순서대로 `18`, `38`, `50`, `215100`이다. Q09의 날짜별 주문 건수와 매출을 더하면 각각 18건과 215,100원이 된다.

### 무결성과 반복 실행

| 확인할 사항 | 실행 명령 | 정상 결과 |
| --- | --- | --- |
| 현재 연결에서 FK 검사 여부 | `PRAGMA foreign_keys;` | 1 |
| 잘못된 부모를 참조하는 기존 행 | `PRAGMA foreign_key_check;` | 출력 0행 |
| SQLite 파일의 내부 무결성 | `PRAGMA integrity_check;` | `ok` |
| 반복 실행 | 같은 연결에서 `.read 03_queries.sql`을 두 번 실행 | 두 번 모두 Q13과 Q14가 각각 한 행을 반환하고 Q15 인덱스는 한 개만 남는다. |

[실제 검사 결과 및 실패를 재현하는 SQL](docs/logs/checks.md)

## 10. 오류를 재현하고 해결하기

### 외래 키 오류

**재현** · 7절의 ②까지 진행한 로컬 SQLite 콘솔에서 다음 문장을 실행한다.

```sql
INSERT INTO cafe_order (order_id, customer_id, ordered_at, status)
VALUES (9999, 999, '2026-06-07 12:00:00', 'PREPARING');
```

**원인 확인** · `FOREIGN KEY constraint failed`가 발생한다. `SELECT customer_id FROM customer WHERE customer_id = 999;`를 실행하면 참조할 고객이 없어 0행이 나온다.

**해결과 검증** · 신규 고객이면 먼저 고객을 등록한다. 아래 실험에서는 기존 고객 1번으로 바꾼다. `RETURNING`이 `9999, 1, PREPARING`을 반환하면 입력이 성공한 것이다. 마지막에 테스트 주문을 되돌린다.

```sql
BEGIN;
INSERT INTO cafe_order (order_id, customer_id, ordered_at, status)
VALUES (9999, 1, '2026-06-07 12:00:00', 'PREPARING')
RETURNING order_id, customer_id, status;
ROLLBACK;
```

### 중복 메뉴와 Docker 실행 문제

| 증상 | 원인 | 조치 | 재검증 |
| --- | --- | --- | --- |
| `(1001, 1)`을 다시 INSERT하면 UNIQUE 오류가 난다. | 주문 번호와 메뉴 번호의 조합이 이미 존재한다. | 기존 상세의 수량을 변경한다. | 아래 실습에서 변경 후 3, 복원 후 2를 확인한다. |
| `docker version`에 Server가 나타나지 않는다. | CLI가 Docker 엔진에 연결할 수 없다. | Docker Desktop에서 Linux 엔진을 시작하고 디스크와 메모리 여유를 확인한다. | `docker version`에 Client와 Server가 모두 나타나는지 확인한다. |
| SQL 수정 후에도 Q06에 이전 내용이 보인다. | 이미지에는 빌드 당시의 파일이 들어 있다. | `docker compose build cafe`로 이미지를 다시 만든다. | `docker compose run --rm cafe Q06`에 수정한 SQL이 출력되는지 확인한다. |

```sql
BEGIN;
UPDATE order_item SET quantity = quantity + 1
WHERE order_id = 1001 AND menu_id = 1
RETURNING quantity;
ROLLBACK;
SELECT quantity FROM order_item WHERE order_id = 1001 AND menu_id = 1;
```

## 11. 보너스 과제

### 같은 질문을 두 가지로 풀기

[Q07](docs/screenshots/Q07.png)은 `LEFT JOIN`으로 주문과 연결되지 않은 고객을 남긴 뒤 `IS NULL`로 찾는다. [Q12](docs/screenshots/Q12.png)는 `NOT EXISTS`로 고객별 주문의 존재 여부를 검사한다. 두 쿼리 모두 **강다은과 문태윤**을 반환했다. [INNER JOIN으로 같은 조건을 적용하면](#inner-join과-left-join의-결과-차이) 주문 없는 고객이 조인 단계에서 빠지므로 결과가 0행이다.

### 외래 키 오류 실험

[실패한 입력과 수정한 입력](docs/logs/checks.md#외래-키-오류-재현)을 비교했다. 같은 주문에서 고객 번호를 999에서 1로 바꾸면 입력에 성공한다. 테스트 주문은 확인 직후 되돌렸다.

### 미니 리포트 · 2026년 6월 1~7일

완료된 주문만 포함한다. 지표 이름을 클릭하면 계산에 사용한 SQL을 볼 수 있다.

| 지표 | 계산 기준 | 결과 |
| --- | --- | --- |
| [일별 매출](03_queries.sql#L69-L78) | 주문일별로 수량 × 주문 당시 단가를 합산 | 총 215,100원. 6월 4일이 41,500원으로 가장 높았다. |
| [판매 수량 상위 5개](03_queries.sql#L80-L89) | 메뉴별 수량 합계가 큰 순으로 정렬 | 아메리카노가 10잔으로 1위였고 매출은 38,500원이었다. |
| [재구매 고객의 평균 주문 금액](03_queries.sql#L91-L105) | 완료 주문이 2건 이상인 고객별로 영수증 합계를 평균 | 6명 중 박서준이 3건 평균 12,667원으로 가장 높았다. |
