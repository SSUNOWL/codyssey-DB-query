# 카페 주문 DB · 정보를 깔끔하게 정리하는 디지털 서랍장 만들기

카페에서 일주일간 받은 주문 21건을 SQLite로 관리한다. 고객별 주문 내역과 영수증을 조회하고, 완료된 주문 18건에서 매출 **215,100원**을 계산했다.

[Docker 시연](#docker-시연) · [SQL 15개](03_queries.sql) · [실행 결과](docs/logs/queries.md) · [무결성 검증](docs/logs/checks.md) · [ERD](docs/images/cafe-erd.svg)

## 1. 미션 개요

고객과 메뉴를 먼저 등록하고 주문과 주문 상세를 연결한다. 한 주문에 여러 메뉴가 담길 때 **주문 건수**, **상세 행 수**, **판매 수량**이 어떻게 달라지는지 확인하는 실습이다.

## 2. 주제와 데이터 모델

1001번 주문에는 아메리카노 두 잔, 카페라테 한 잔, 버터스콘 한 개가 담겼다. 영수증 한 장에 메뉴 세 줄, 상품 네 개가 기록된다. 이 차이를 표현하기 위해 주문과 주문 상세를 분리했다.

![고객과 주문, 주문과 주문 상세, 메뉴와 주문 상세의 일대다 관계](docs/images/cafe-erd.svg)

| 부모 → 자식 | 연결 키 | 관계의 의미 |
| --- | --- | --- |
| `customer` → `cafe_order` | `customer_id` | 고객은 주문을 여러 번 할 수 있다. 가입만 한 고객도 있다. |
| `cafe_order` → `order_item` | `order_id` | 주문 한 건에 여러 메뉴를 담을 수 있다. |
| `menu` → `order_item` | `menu_id` | 같은 메뉴가 여러 주문에 등장할 수 있다. |

## 3. 요구사항 체크리스트

| 항목 | 확인 결과 | 근거 |
| --- | --- | --- |
| 로컬 DB와 SQL 실행 도구 | SQLite CLI로 실행 | 4~5절 |
| 테이블 4개 이상, 1:N 관계 2개 이상 | 테이블 4개, 관계 3개, 모든 테이블에 PK | [스키마](01_schema.sql) |
| 제약조건 | FK, NOT NULL, UNIQUE, CHECK 위반 차단 | [오류 재현](docs/logs/checks.md) |
| 테이블마다 10행 이상 | 고객 12명, 메뉴 12개, 주문 21건, 상세 42행 | [샘플 데이터](02_seed.sql) |
| 기본 조회 4개 | WHERE, LIKE, ORDER BY, LIMIT | [Q01~Q04](03_queries.sql#L7-L32) |
| 조인 4개 | INNER JOIN 3개, LEFT JOIN 1개 | [Q05~Q08](03_queries.sql#L36-L65) |
| 집계 3개 | GROUP BY, COUNT, SUM, AVG, HAVING | [Q09~Q11](03_queries.sql#L69-L105) |
| 서브쿼리 1개 | NOT EXISTS | [Q12](03_queries.sql#L109-L117) |
| 수정과 삭제 | UPDATE, DELETE 실행 후 원상 복구 | [Q13~Q14](03_queries.sql#L119-L137) |
| 인덱스 1개 | 복합 인덱스 생성 및 실행 계획 비교 | [Q15](03_queries.sql#L141-L143) |
| 쿼리별 설명과 실행 증거 | SQL 주석 및 전체 결과 표 | [결과 폴더](docs/logs/) |
| 사용 범위 | 백엔드 프레임워크, 뷰, 프로시저, 트리거 사용 없음 | SQL 파일 3개 |
| 보너스 3종 | 두 풀이 비교, FK 오류 실험, 지표 3개 | 11절 |

## 4. 실행 환경

Docker 시연에는 Linux 컨테이너를 실행할 수 있는 Docker와 Compose가 필요하다. SQLite는 이미지에 포함된다.

PC에서 직접 실행할 때는 `STRICT` 테이블을 지원하는 **SQLite 3.37.0 이상**이 필요하다. Windows 11의 SQLite CLI 3.50.6으로 SQL 결과를 검증했다. CLI는 [SQLite 공식 다운로드](https://www.sqlite.org/download.html)에서 받을 수 있다.

## 5. 실행 방법

### Docker 시연

Docker Desktop을 시작하고 `compose.yaml`이 있는 프로젝트 폴더에서 실행한다. **시연 전에** 이미지를 빌드하고 Q06의 영수증을 확인해 둔다. 첫 빌드에는 인터넷 연결이 필요하다.

```powershell
docker version
docker compose build cafe
docker compose run --rm cafe Q06
```

`docker version`에 Client와 Server가 모두 표시되어야 한다. Q06에서 아메리카노의 현재 가격은 4,000원, 주문 당시 단가는 3,500원, 두 잔의 금액은 7,000원이다.

**발표할 때는 다음 명령을 한 줄씩 실행한다.** 각 번호는 [03_queries.sql](03_queries.sql)의 설명과 SQL을 그대로 읽어 결과와 함께 표시한다.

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

## 6. 학습 정리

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

### 6-2. SQLite 설정과 문법

- `PRAGMA foreign_keys = ON`은 현재 연결에서 외래 키를 검사한다. 파일을 다시 열면 트랜잭션 시작 전에 설정한다.
- `STRICT`는 열의 자료형을 검사한다. 가격과 수량은 정수로, 날짜와 시각은 일정한 형식의 TEXT로 저장한다.
- `date()`와 `datetime()`은 날짜와 시각을 검사하는 데 사용한다. Q09는 `date()`로 주문 시각에서 날짜를 추출한다.
- `RETURNING`은 수정한 뒤의 값이나 삭제하기 직전의 값을 돌려준다. Q13~Q14에서 실제로 영향을 받은 행을 확인할 수 있다.

### 6-3. 한 시트와 관계형 DB의 차이

한 시트에 메뉴마다 고객 정보를 반복해서 쓰면 한 고객의 이메일을 여러 곳에서 고쳐야 한다. 여기서는 고객 정보가 한 행에 있고 주문에는 그 행의 기본 키(PK)를 저장한다. 외래 키(FK) 제약은 주문에 적은 고객 번호가 실제로 존재하는지 검사한다.

### 6-4. 설계 결정

| 결정 | 이유 |
| --- | --- |
| 상세의 기본 키는 `(order_id, menu_id)` | 같은 주문의 같은 메뉴는 한 줄에 모으고 여러 개를 사면 `quantity`를 늘린다. |
| 주문 당시의 `unit_price` 보존 | 6월 4일 아메리카노 가격이 3,500원에서 4,000원으로 올랐다. 현재 가격으로 1001번 영수증을 계산하면 1,000원 더 나온다. |
| 주문 합계는 조회할 때 계산 | 수량이나 단가가 바뀌어도 따로 저장한 합계와 불일치할 일이 없다. |
| 고객 번호와 주문 시각, 주문 번호 순으로 인덱스 구성 | Q04에서 고객을 먼저 찾고 최신순으로 세 건만 읽는다. 시각이 같으면 주문 번호가 큰 건부터 읽는다. |

### 6-5. 설명해 볼 질문

**Q09에서 왜 COUNT(DISTINCT order_id)를 쓸까?** 완료된 주문을 상세와 연결하면 38행이 된다. 중복된 주문 번호를 한 번씩만 세면 실제 주문 수인 18건이 나온다.

**Q11에서 왜 두 번 묶을까?** 한 번은 영수증별 합계를 구하고, 다음은 고객별 평균을 구한다. 상세 금액을 바로 평균 내면 한 줄당 평균 금액이 된다.

**인덱스가 많으면 항상 좋을까?** 검색과 정렬 작업을 줄일 수 있지만 저장 공간이 필요하고 데이터를 변경할 때 인덱스도 갱신해야 한다. Q15는 실행 계획의 변화를 확인하는 실습이다.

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
| [Dockerfile](Dockerfile) · [compose.yaml](compose.yaml) | SQLite와 실습 파일이 담긴 이미지를 만들고 네트워크 없이 시연 컨테이너 실행 |
| [docker/demo.sh](docker/demo.sh) | 전체 실행, 번호별 실행, 대화형 콘솔 선택 |
| [.dockerignore](.dockerignore) · [.gitattributes](.gitattributes) | 빌드에 필요한 파일만 전달하고 Windows에서도 셸 스크립트의 LF 줄바꿈 유지 |
| [docs/logs/queries.md](docs/logs/queries.md) | 번호별 결과와 인덱스 생성 전후 실행 계획 |
| [docs/logs/checks.md](docs/logs/checks.md) | 행 수, 제약조건 오류, 매출 대조, 복원 결과 |
| [docs/images/cafe-erd.svg](docs/images/cafe-erd.svg) | 기본 키, 외래 키, 관계를 표시한 ERD |

## 9. 검증 방법

- `PRAGMA foreign_keys;`가 1이고 `PRAGMA foreign_key_check;`가 빈 결과이면 외래 키 검사가 활성화되어 있고 위반 행이 없다.
- `PRAGMA integrity_check;`가 `ok`를 반환하는지 확인한다.
- 같은 연결에서 `.read 03_queries.sql`을 두 번 실행한다. Q13과 Q14는 매번 한 행씩 반환하고 Q15는 같은 이름의 인덱스를 중복 생성하지 않는다.

[실제 검사 결과 및 실패를 재현하는 SQL](docs/logs/checks.md)

## 10. 오류를 재현하고 해결하기

| 증상 | 원인과 해결 방법 |
| --- | --- |
| `docker version`에 Server가 표시되지 않음 | Docker Desktop에서 Linux 엔진이 시작됐는지 확인한다. 시작이 반복해서 실패하면 디스크 여유 공간과 메모리를 확인한다. |
| SQL을 수정해도 이전 내용이 출력됨 | 빌드 시점에 파일이 이미지에 복사된다. `docker compose build cafe` 후 다시 실행한다. |
| `FOREIGN KEY constraint failed` | 고객 999번이 없는 상태에서 주문을 넣었다. 고객을 먼저 등록하거나 실제 고객 번호를 사용한다. |
| `UNIQUE constraint failed: order_item.order_id, order_item.menu_id` | 1001번 주문에 이미 있는 1번 메뉴를 또 넣었다. 동일 메뉴를 추가하려면 기존 행의 수량을 늘린다. |

## 11. 보너스 과제

### 같은 질문을 두 가지로 풀기

Q07의 `LEFT JOIN`은 고객을 모두 남겨 두고 연결된 주문 번호가 NULL인 행을 찾는다. Q12의 `NOT EXISTS`는 고객마다 일치하는 주문이 존재하는지 검사한다. 두 쿼리 모두 **강다은과 문태윤**을 반환했다. 취소 주문도 주문 이력에 포함하므로 임지호는 제외된다.

### 외래 키 오류 실험

[실패한 입력과 수정한 입력](docs/logs/checks.md#외래-키-오류-재현)을 비교했다. 같은 주문에서 고객 번호를 999에서 1로 바꾸면 입력에 성공한다. 테스트 주문은 확인 직후 되돌렸다.

### 미니 리포트 · 2026년 6월 1~7일

완료된 주문만 포함한다. 지표 이름을 클릭하면 계산에 사용한 SQL을 볼 수 있다.

| 지표 | 계산 기준 | 결과 |
| --- | --- | --- |
| [일별 매출](03_queries.sql#L69-L78) | 주문일별로 수량 × 주문 당시 단가를 합산 | 총 215,100원. 6월 4일이 41,500원으로 가장 높았다. |
| [판매 수량 상위 5개](03_queries.sql#L80-L89) | 메뉴별 수량 합계가 큰 순으로 정렬 | 아메리카노가 10잔으로 1위였고 매출은 38,500원이었다. |
| [재구매 고객의 평균 주문 금액](03_queries.sql#L91-L105) | 완료 주문이 2건 이상인 고객별로 영수증 합계를 평균 | 6명 중 박서준이 3건 평균 12,667원으로 가장 높았다. |

## 12. 참고 자료

SQLite 공식 문서에서 [CLI 사용법](https://www.sqlite.org/cli.html), [외래 키 설정](https://www.sqlite.org/foreignkeys.html), [STRICT 테이블](https://www.sqlite.org/stricttables.html), [RETURNING](https://www.sqlite.org/lang_returning.html), [실행 계획 읽기](https://www.sqlite.org/eqp.html)를 확인할 수 있다.

Docker의 [일회성 컨테이너 실행 옵션](https://docs.docker.com/reference/cli/docker/compose/run/)과 Alpine의 [SQLite 패키지](https://pkgs.alpinelinux.org/package/v3.23/main/x86_64/sqlite)를 참고했다.
