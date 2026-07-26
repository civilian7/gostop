# 프로필·이어하기·전적 저장 시스템 (설계)

작성일: 2026-07-23

## 배경 / 전체 비전

새 게임마다 프로필(닉네임·아바타)을 설정하는 현재 흐름이 어색하다. 프로필은 **한 번만** 설정하고,
게임 데이터(프로필·전적·판별 풀 레코드)는 **SQLite로 안정적으로** 저장해 추후 **랭킹·전적보기(관전 재생)**
로 활용한다. 규모가 커서 3개 하위 프로젝트로 나눠 순차 진행한다.

- **Spec A(이 문서)** — 저장 계층(SQLite) + 프로필 시스템 + 이어하기 재정의/버그수정
- **Spec B(추후)** — 실전 판 풀 레코드 기록(record/replay 프로덕션화 + 결정론 검증)
- **Spec C(추후)** — 전적보기 UI(목록 + 관전 재생)

---

## 저장소 구성 (현행 → 목표)

| 저장소 | 현행 | 목표 |
|--------|------|------|
| gostop.ini | 설정 + `[Player]` 전적·닉네임 | **순수 설정만**(난이도·소리·배속) |
| **SQLite DB**(신설) | — | **프로필 + 전적 + 이어하기 스냅샷 + (B에서)게임 히스토리** |

- **SQLite 래퍼**: [stijnsanders/TSQLite](https://github.com/stijnsanders/TSQLite) 경량 단일유닛(FireDAC 미사용 — 불필요 기능 과다).
- **sqlite3.dll**: 공식 http://sqlite.org/download.html 에서 확보. 배포 규약 — 64비트 `lib/dll/sqlite3.dll`,
  32비트 필요 시 `lib/dll/win32/sqlite3.dll`(폴더로 비트 구분). `build.ps1`이 exe 옆으로 복사.
- **DB 파일 위치**: 실행 파일 옆 `gostop.db`(gostop.ini와 동일 위치).

---

## Spec A 상세

### 1. 데이터 계층 (`Gostop.Data`)

TSQLite를 감싼 얇은 저장 계층 유닛. 앱은 이 유닛으로만 DB에 접근(SQL 노출 최소화).

**스키마(Spec A 범위):**

```sql
-- 프로필(단일 행, id=1 고정) — 신원 + 평생 전적 카운터
CREATE TABLE profile (
  id           INTEGER PRIMARY KEY CHECK (id = 1),
  nickname     TEXT NOT NULL DEFAULT '나',
  avatar_index INTEGER NOT NULL DEFAULT -1,   -- -1 = 미설정
  wins         INTEGER NOT NULL DEFAULT 0,    -- 승
  losses       INTEGER NOT NULL DEFAULT 0,    -- 패
  nagaris      INTEGER NOT NULL DEFAULT 0,    -- 무승부(내가 친 나가리 판)
  deaths_4p    INTEGER NOT NULL DEFAULT 0,    -- 4인 죽음(죽거나 광 판 판 = 사출). 광팔기 포함
  gwang_sales  INTEGER NOT NULL DEFAULT 0,    -- 광 팔기(deaths_4p 중 광 판 경우)
  kills        INTEGER NOT NULL DEFAULT 0,    -- 오링 시킴(남을 파산시킨 횟수)
  refills      INTEGER NOT NULL DEFAULT 0     -- 오링 당함(내가 파산한 횟수)
);

-- 오링 이벤트 로그(내가 파산할 때마다 1건)
CREATE TABLE bankruptcy_log (
  id           INTEGER PRIMARY KEY AUTOINCREMENT,
  ts           TEXT NOT NULL,      -- 오링 일시(ISO8601)
  player_count INTEGER,            -- 인원 모드
  skill        INTEGER,            -- 난이도
  money_before INTEGER             -- 오링 직전 잔액(참고)
);

-- 이어하기 스냅샷(단일 행, id=1). 직전 완료 판의 매치 상태(JSON 직렬화).
CREATE TABLE resume (
  id       INTEGER PRIMARY KEY CHECK (id = 1),
  snapshot TEXT              -- 매치 스냅샷 JSON. NULL/없음 = 이어하기 불가
);
```

- **게임수·승률 계산**(저장 아닌 유도값):
  - `게임수 = wins + losses + nagaris + deaths_4p` (함께한 모든 판)
  - `승률 = round(wins*100 / (wins+losses))`, `wins+losses=0`이면 0 (무승부·죽음은 분모 제외)
- `game_history`(풀 레코드) 테이블은 **Spec B**에서 추가(`CREATE TABLE IF NOT EXISTS` + `schema_version` 관리).
- 쓰기는 트랜잭션. 판 종료 시 결과에 따라 프로필 카운터 1회 UPDATE(오링이면 `refills`+1 및 `bankruptcy_log` INSERT).
- **ini `[Player]` → DB 이관**: 최초 실행 시 ini에 기존 전적(닉네임·wins·losses·kills·refills·gwang_sales)이 있으면 DB로 옮기고 ini에서 제거(일회성). `nagaris`·`deaths_4p`는 신규(0부터).

### 2. 프로필 시스템

- **프로필 설정됨 판정** = `avatar_index >= 0`.
- **타이틀 "프로필 설정" 버튼 신설**(`FBtnMenuProfile`).
- **게이팅**: 프로필 미설정이면 타이틀의 **새게임·이어하기 버튼 비활성(회색·클릭 불가)**. 프로필 설정만 활성.
  설정 완료 후 활성화.
- **새게임(TSettingsDialog)**: **아바타·닉네임 선택 제거**(프로필로 이관). 남는 선택 = **인원수 + 난이도**
  (룰 토글은 이미 표준 고정). 사람 좌석은 프로필의 아바타·닉네임 사용.

#### 2-1. 프로필 폼 (`TfrmProfile` — 별도 FMX Form)

캔버스 오버레이 다이얼로그(`TGostopDialog`)가 아닌 **별도 FMX 폼**으로 만든다(의도적 예외).
근거: **닉네임은 네이티브 `TEdit`가 필수**(한글 IME·편집·포커스). 현재 앱엔 인앱 텍스트 입력이 없다(과거 제거됨).

- **표시/편집**: 닉네임(`TEdit`) + 선택 아바타 미리보기 + 아바타 그리드(`TFlowLayout`, 20종 클릭 선택) + **전적 카드(읽기 전용)**.
- **띄우기**: 타이틀 "프로필 설정" → 보드가 앱 레벨 콜백(`FOnEditProfile`) 발생 → `Main`이 `TfrmProfile.ShowModal` →
  저장 시 DB `profile` UPDATE → 보드가 프로필 재로드(닉네임·아바타 반영).
- **폼/`.fmx` 쌍 필수**(프로젝트 GUI 규약). 외관은 게임 톤에 맞춰 스타일링(원하면).

**레이아웃:**

```
╔══════════════════════════════════════════════════════╗
║  내 프로필                                      [ ✕ ] ║
╠══════════════════════════════════════════════════════╣
║   ┌──────────┐   닉네임                                ║
║   │ 선택된    │   ┌────────────────────┐  (TEdit)      ║
║   │ 아바타    │   │ 나                  │               ║
║   │ (미리보기) │   └────────────────────┘               ║
║   └──────────┘   ┌── 전적 ─────────────────────────┐  ║
║                  │  게임수 72       승률   58%       │  ║
║                  │  승 42           패     30        │  ║
║                  │  무승부 3        4인죽음 2         │  ║
║                  │  오링당함 2      오링시킴 5        │  ║
║                  │  광팔기 1                          │  ║
║                  └───────────────────────────────────┘  ║
║   ── 아바타 선택 ──────────────────────────────────    ║
║   [20종 아바타 그리드 · FlowLayout · 클릭 선택·강조]    ║
╠══════════════════════════════════════════════════════╣
║                                  [ 취소 ]   [ 저장 ]   ║
╚══════════════════════════════════════════════════════╝
```

- **전적 카드 항목**: 게임수 · 승 · 패 · 무승부 · 승률 · 4인죽음 · 오링당함 · 오링시킴 · 광팔기(유도값은 위 계산식).

### 3. 이어하기 재정의 + 버그 수정

**정의**: 이어하기는 *중단된 판의 재개가 아니라*, **직전에 참여한 매치 설정(인원·난이도)으로 머니·전적을 유지한 채 다음 판을 시작**하는 것.

- **중간재개 제거**: `SaveCurrentGame`(진행 중 전체 게임 상태 저장)과 `LoadSavedGame`의 비-MatchOnly 복원
  경로를 삭제. 도중 타이틀로 나가면 그 판은 버려지고, 다음 이어하기는 **직전 완료 판** 기준.
- **스냅샷 저장**: 판 종료(정산) 후 매치 스냅샷을 DB `resume`에 기록(`SaveMatchSnapshot` → DB).
- **"자꾸 풀림" 버그 수정**: 타이틀 복귀(홈) 등에서 스냅샷을 지우던 경로를 정리 — 스냅샷 삭제는
  **오링(사람 파산)·새게임 시작 때만**. (근본 원인은 구현 시 systematic-debugging으로 확정.)
- **이어하기 가능 조건** = `resume.snapshot` 존재 AND 사람 오링 아님. 오링 시 스냅샷 삭제.
- 이어하기 실행 = 스냅샷 로드 → 직전 승자 선(先) 유지 → 오링된 AI 자리 교체 → 다음 판(현행 `BeginSeatReplacement` 재사용).

### 데이터 흐름

```
앱 시작 → Gostop.Data.Open(gostop.db) → 프로필 로드
  프로필 미설정 → 타이틀에서 새게임/이어하기 비활성
  프로필 설정  → 새게임(인원·난이도) 또는 이어하기(스냅샷)
판 종료 → 프로필 카운터 UPDATE(아래) + resume 스냅샷 저장(오링이면 스냅샷 삭제)
```

**카운터 증가 시점**(사람 기준):
- 판을 쳐서 **이김 → wins+1**, **짐 → losses+1**, **나가리 → nagaris+1**.
- **4인에서 사출(죽음/광팔기) → deaths_4p+1**(그중 광 판 경우 gwang_sales+1).
- **상대를 오링시킴 → kills+1**(정산에서 새로 파산한 상대 수만큼).
- **내가 오링됨 → refills+1 + bankruptcy_log INSERT**, 그리고 resume 스냅샷 삭제(이어하기 불가).

### 오류 처리

- DB 열기 실패(파일 손상·DLL 없음) → 명확한 안내 후 프로필 기능 비활성(게임은 프로필 강제이므로 사실상 진행 불가).
  치명 실패는 로깅(SCLog) + 사용자 안내.
- 스냅샷 JSON 손상 → 이어하기 비활성(무시), 로깅.

### 테스트/검증

- 데이터 계층: 프로필 CRUD·스냅샷 저장/로드·ini 이관을 헤드리스 스모크로 확인(요청 시).
- 게이팅·이어하기 유지: 실플레이로 확인(프로필 미설정 게이팅, 타이틀 복귀 후 이어하기 유지, 오링 후 불가).

---

## 비목표(Spec A)

- 게임 히스토리 저장·풀 레코드 기록(→ Spec B)
- 전적보기 UI·랭킹(→ Spec C)
- record/replay 프로덕션화(→ Spec B)
- 룰 토글 UI(이미 표준 고정 — 범위 밖)
