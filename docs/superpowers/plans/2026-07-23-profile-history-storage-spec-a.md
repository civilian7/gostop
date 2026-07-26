# 프로필·이어하기·전적 저장 (Spec A) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 프로필(닉네임·아바타)을 한 번만 설정하고, 게임 데이터(프로필·전적·이어하기 스냅샷)를 SQLite에 안정적으로 저장하도록 저장 계층을 도입하고, 이어하기를 "직전 매치 계속"으로 재정의한다.

**Architecture:** TSQLite(경량 래퍼) + 공식 sqlite3.dll 위에 얇은 데이터 계층(`Gostop.Data`)을 두고, 프로필은 별도 FMX 폼(`TfrmProfile`)으로 편집한다. 보드는 프로필 유무로 새게임/이어하기를 게이팅하고, 이어하기는 매치 스냅샷(DB)만 사용한다(중간재개 제거).

**Tech Stack:** Delphi 13(Studio 37.0) · FMX · TSQLite(stijnsanders) · sqlite3.dll · dcc64.

## Global Constraints

- dcc64: `C:/Program Files (x86)/Embarcadero/Studio/37.0/bin/dcc64.exe` (다른 버전 금지).
- Win64 기본 타깃. `.pas`/`.dpr`/`.fmx` = UTF-8 BOM + CRLF(저장 hook 자동 보정).
- 코딩 규약: `L`/`A`/`F` 접두어, 인라인 var 우선, 1행 1변수, Allman 블록, `Exit`/`raise` 단독 행, `with`/`goto` 금지, 정규 네임스페이스(`System.SysUtils` 등).
- 로깅은 `TSCLog.Instance`(SCLog). 커밋·푸시는 **사용자 요청 시에만**(각 Task 끝 "Commit" 스텝은 요청 대기 지점으로 본다).
- 테스트 코드(DUnitX)는 자동 작성 금지 — 데이터 계층 검증은 헤드리스 스모크 `.dpr`(dcc64 단독 컴파일)로, UI는 실플레이 확인.
- 빌드 확인: 프로덕션 `build.ps1`, 재생 `build.ps1 -Simulator`.

---

## File Structure

- **신설**
  - `src/thirdparty/SQLite.pas` — TSQLite(stijnsanders) 래퍼 유닛(외부에서 가져와 배치).
  - `src/engine/Gostop.Data.pas` — DB 데이터 계층(스키마·프로필·resume·bankruptcy_log·ini 이관). SQL은 여기서만.
  - `src/Profile.pas` + `src/Profile.fmx` — `TfrmProfile`(프로필 편집 폼).
  - `src/bench/GostopDataSmoke.dpr` — 데이터 계층 헤드리스 스모크(콘솔).
  - `lib/dll/sqlite3.dll` — 공식 sqlite3.dll(64비트). (32비트 필요 시 `lib/dll/win32/sqlite3.dll`)
- **수정**
  - `src/engine/Gostop.Engine.Settings.pas` — `[Player]` 전적·닉네임 INI 입출력 제거(순수 설정만).
  - `src/engine/Gostop.Board.pas` — 타이틀 프로필 버튼·게이팅·`FOnEditProfile` 콜백, 새게임 아바타/닉네임 제거, 이어하기 재작업(중간재개 제거·스냅샷 DB·삭제경로·게이팅), 판 종료 카운터 갱신.
  - `src/Main.pas` — `FOnEditProfile` 처리(`TfrmProfile.ShowModal`), 앱 시작 시 `Gostop.Data.Open`.
  - `src/Gostop.dpr` — `Profile`·`Gostop.Data`·`SQLite` 유닛 등록(폼 주석 포함).
  - `build.ps1` — `lib/dll/sqlite3.dll`을 `bin/`으로 복사.

---

## Task 1: TSQLite + sqlite3.dll 도입

**Files:**
- Create: `src/thirdparty/SQLite.pas` (stijnsanders/TSQLite에서 가져옴)
- Create: `lib/dll/sqlite3.dll` (공식 배포본)
- Modify: `build.ps1` (dll 복사)

**Interfaces:**
- Produces: TSQLite 유닛의 공개 타입(`TSQLiteDatabase`, `TSQLiteStatement` 등 — 실제 이름은 가져온 유닛에 맞춤). 이후 Task 2가 이 위에 `Gostop.Data`를 얹는다.

- [ ] **Step 1: TSQLite 유닛 확보**
  https://github.com/stijnsanders/TSQLite 에서 `SQLite.pas`(단일 래퍼 유닛)를 받아 `src/thirdparty/SQLite.pas`로 저장. 네임스페이스 충돌 없으면 원본 유지, 있으면 유닛명만 조정.

- [ ] **Step 2: sqlite3.dll 확보·배치**
  http://sqlite.org/download.html 의 **64-bit DLL(Precompiled Binaries for Windows, x64)** 을 받아 `lib/dll/sqlite3.dll`로 저장.

- [ ] **Step 3: build.ps1에 dll 복사 추가**
  `build.ps1`에서 exe 산출 후 `bin/`으로 복사하는 지점에 아래를 추가(기존 res/asset 복사부 근처):
  ```powershell
  Copy-Item "$Root\lib\dll\sqlite3.dll" "$Root\bin\sqlite3.dll" -Force
  ```

- [ ] **Step 4: 컴파일 확인(스모크 준비)**
  Task 2에서 실제 컴파일 확인. 여기서는 파일 배치만.

- [ ] **Step 5: Commit(요청 시)**
  `git add src/thirdparty/SQLite.pas lib/dll/sqlite3.dll build.ps1`
  `git commit -m "chore(data): TSQLite 래퍼 + 공식 sqlite3.dll 도입"`

---

## Task 2: 데이터 계층 `Gostop.Data` + 헤드리스 스모크

**Files:**
- Create: `src/engine/Gostop.Data.pas`
- Create: `src/bench/GostopDataSmoke.dpr`
- Test: 위 스모크로 CRUD·이관 확인

**Interfaces:**
- Consumes: TSQLite 유닛(Task 1).
- Produces: 아래 공개 API(이후 Task 3~7이 소비).
  ```pascal
  type
    TProfileData = record
      Nickname: string;
      AvatarIndex: Integer;   // -1 = 미설정
      Wins: Integer;
      Losses: Integer;
      Nagaris: Integer;
      Deaths4p: Integer;
      GwangSales: Integer;
      Kills: Integer;
      Refills: Integer;
      function IsSet: Boolean;       // AvatarIndex >= 0
      function GameCount: Integer;   // Wins+Losses+Nagaris+Deaths4p
      function WinRate: Integer;     // round(Wins*100/(Wins+Losses)), 0 if none
    end;

    TGostopData = class
    public
      class procedure Open(const APath: string);   // 파일 열고 스키마 생성(IF NOT EXISTS) + ini 이관
      class procedure Close;
      class function IsOpen: Boolean;
      class function LoadProfile: TProfileData;
      class procedure SaveProfileIdentity(const ANickname: string; const AAvatarIndex: Integer);
      class procedure BumpStats(const AWinsDelta, ALossesDelta, ANagarisDelta,
        ADeaths4pDelta, AGwangSalesDelta, AKillsDelta, ARefillsDelta: Integer);
      class procedure LogBankruptcy(const APlayerCount, ASkill, AMoneyBefore: Integer);
      class procedure SaveResume(const ASnapshotJson: string);   // '' 이면 삭제
      class function LoadResume(out ASnapshotJson: string): Boolean;
      class procedure ClearResume;
    end;
  ```

- [ ] **Step 1: `Gostop.Data.pas` 작성 — 스키마·Open/Close**
  `Open`은 `CREATE TABLE IF NOT EXISTS`로 `profile`/`bankruptcy_log`/`resume`(spec의 스키마) 생성. `profile`에 `id=1` 행 없으면 기본값 INSERT. 열기 실패 시 `TSCLog.Instance.Error(...,'DATA')` 후 예외 전파.

- [ ] **Step 2: 프로필 CRUD 구현**
  `LoadProfile`(id=1 SELECT), `SaveProfileIdentity`(nickname·avatar_index UPDATE), `BumpStats`(각 카운터 += delta, 단일 UPDATE, 트랜잭션), `LogBankruptcy`(INSERT).

- [ ] **Step 3: resume 구현**
  `SaveResume('')`→DELETE(또는 snapshot=NULL), 그 외 UPSERT. `LoadResume`(snapshot 있으면 True), `ClearResume`.

- [ ] **Step 4: ini `[Player]` 일회성 이관**
  `Open` 끝에서, DB `profile`이 "미이관 상태"(예: 최초 생성)이고 `gostop.ini`에 `[Player]`가 있으면 nickname·wins·losses·kills·refills·gwang_sales를 DB로 복사 후 ini `[Player]` 섹션 삭제. 이관 여부는 profile에 플래그 컬럼 대신 "avatar_index=-1 & 통계 0 & ini 존재"로 1회 판단(간단).

- [ ] **Step 5: 헤드리스 스모크 `GostopDataSmoke.dpr` 작성**
  `{$APPTYPE CONSOLE}`. 임시 db 경로로 `Open` → `SaveProfileIdentity('테스트',3)` → `BumpStats(1,0,0,0,0,2,0)` → `LoadProfile` 후 `Nickname='테스트'`, `AvatarIndex=3`, `Wins=1`, `Kills=2`, `IsSet=True`, `GameCount=1`, `WinRate=100` 검증(Writeln PASS/FAIL). resume 저장→로드→클리어 확인. 실패 시 `ExitCode:=1`.

- [ ] **Step 6: 스모크 빌드·실행**
  Run: `dcc64`로 `GostopDataSmoke.dpr` 단독 컴파일(`-U`에 `src/engine;src/thirdparty`, sqlite3.dll을 산출 옆에) → 실행.
  Expected: 모든 PASS, ExitCode 0.

- [ ] **Step 7: Commit(요청 시)**
  `git commit -m "feat(data): Gostop.Data SQLite 데이터 계층 + 스모크"`

---

## Task 3: Settings에서 전적·닉네임 INI 제거

**Files:**
- Modify: `src/engine/Gostop.Engine.Settings.pas`

**Interfaces:**
- Consumes: `Gostop.Data`(닉네임·전적은 이제 DB 소유).
- Produces: `TGameConfig`에서 전적·닉네임 필드/INI 입출력 제거(또는 닉네임은 런타임 캐시로만 유지).

- [ ] **Step 1: INI 입출력 정리**
  `LoadFrom`/`SaveTo`에서 `Nickname`·`KillCount`·`RefillCount`·`Wins`·`Losses`·`GwangSaleCount` 읽기/쓰기 제거(AiSkill만 유지). 이 값들은 `Gostop.Data`가 소유. `TGameConfig`의 해당 필드는 런타임 표시 캐시로 남기되 INI와 무관하게 둔다(또는 제거하고 보드가 `TProfileData`를 직접 참조 — 보드 수정량 고려해 캐시 유지 권장).

- [ ] **Step 2: 컴파일 확인**
  Run: `build.ps1` → 0 에러(보드가 아직 이 필드를 참조하면 Task 5에서 정리).

- [ ] **Step 3: Commit(요청 시)**
  `git commit -m "refactor(settings): 전적·닉네임 INI 제거(→ DB 소유)"`

---

## Task 4: 프로필 폼 `TfrmProfile`

**Files:**
- Create: `src/Profile.pas`, `src/Profile.fmx`
- Modify: `src/Gostop.dpr` (유닛 등록)

**Interfaces:**
- Consumes: `Gostop.Data.LoadProfile`/`SaveProfileIdentity`, 아바타 이미지 소스(기존 `FRoster`/아바타 에셋 로더 재사용 경로 확인).
- Produces:
  ```pascal
  // True = 저장됨(호출측이 프로필 재로드). False = 취소.
  function EditProfile: Boolean;   // 폼 생성→ShowModal→저장 시 DB 반영 후 True
  ```

- [ ] **Step 1: 폼 스켈레톤(.pas+.fmx)**
  `TfrmProfile = class(TForm)` + 대응 `Profile.fmx`(필수 쌍). 컨트롤: `edtNickname: TEdit`, `imgAvatarPreview: TImage`, `flowAvatars: TFlowLayout`(스크롤 컨테이너 내), 전적 라벨들(TLabel), `btnSave`/`btnCancel`. `implementation`에 `{$R *.fmx}`.

- [ ] **Step 2: 로드 — 프로필·전적 표시**
  폼 표시 시 `TGostopData.LoadProfile`로 닉네임·아바타·전적을 채운다. 전적 라벨: 게임수(`GameCount`)·승·패·무승부·승률(`WinRate`)·4인죽음·오링당함·오링시킴·광팔기.

- [ ] **Step 3: 아바타 그리드**
  20종 아바타를 `flowAvatars`에 `TImage`(또는 클릭 가능한 프레임)로 나열, 클릭 시 선택 인덱스 갱신 + `imgAvatarPreview` 반영 + 선택 강조. 아바타 이미지는 기존 로더(예: `Gostop.Media`/`FRoster` 경로) 재사용.

- [ ] **Step 4: 저장/취소**
  `btnSave`: 닉네임 Trim(빈 문자열이면 '나'), 아바타 미선택(-1)이면 저장 불가(안내). `TGostopData.SaveProfileIdentity` 후 `ModalResult := mrOk`. `btnCancel`: `mrCancel`.

- [ ] **Step 5: `EditProfile` 함수**
  폼 생성→`ShowModal`→`mrOk`면 True(취소 False). 폼 해제.

- [ ] **Step 6: dpr 등록**
  `src/Gostop.dpr` uses에 `SQLite in 'thirdparty\SQLite.pas'`, `Gostop.Data in 'engine\Gostop.Data.pas'`, `Profile in 'Profile.pas' {frmProfile}` 추가.

- [ ] **Step 7: 빌드 확인**
  Run: `build.ps1` → 0 에러.

- [ ] **Step 8: Commit(요청 시)**
  `git commit -m "feat(profile): TfrmProfile 프로필 편집 폼(닉네임·아바타·전적)"`

---

## Task 5: 타이틀 프로필 버튼 + 게이팅 + 새게임 아바타 제거

**Files:**
- Modify: `src/engine/Gostop.Board.pas`, `src/Main.pas`

**Interfaces:**
- Consumes: `EditProfile`(Task 4), `TGostopData.LoadProfile`.
- Produces: 보드 콜백 `property OnEditProfile: TNotifyEvent`(또는 `TProc`), 프로필 상태 조회 `function HasProfile: Boolean`.

- [ ] **Step 1: 보드에 프로필 상태·콜백**
  `FProfile: TProfileData`(앱 시작 시 로드), `FOnEditProfile`, `FBtnMenuProfile: TRectF`. `HasProfile := FProfile.IsSet`. 사람 좌석 닉네임/아바타는 `FProfile` 사용(기존 `FConfig.Nickname`/`FHumanAvatarIdx` 참조를 `FProfile`로 대체).

- [ ] **Step 2: 타이틀 메뉴 렌더/클릭에 "프로필 설정" 추가**
  타이틀 메뉴(이어하기/새게임/프로그램정보/끝내기)에 "프로필 설정" 버튼 배치. 클릭 시 `if Assigned(FOnEditProfile) then FOnEditProfile(Self)`.

- [ ] **Step 3: 게이팅**
  `not HasProfile`이면 새게임·이어하기 버튼을 **비활성(회색·클릭 무시)**로 렌더/처리.

- [ ] **Step 4: Main에서 콜백 처리**
  `FBoard.OnEditProfile := ...` → `if EditProfile then FBoard.ReloadProfile`(보드가 `FProfile` 재로드 + 리페인트, 게이팅 갱신).

- [ ] **Step 5: 새게임에서 아바타·닉네임 제거**
  `TSettingsDialog`(새게임)에서 아바타·닉네임 UI/콜백 제거 — 인원수·난이도만. 새 게임 시작 시 사람 좌석은 `FProfile`의 아바타·닉네임 사용.

- [ ] **Step 6: 빌드 확인**
  Run: `build.ps1` → 0 에러.

- [ ] **Step 7: Commit(요청 시)**
  `git commit -m "feat(profile): 타이틀 프로필 버튼·게이팅 + 새게임 아바타 제거"`

---

## Task 6: 이어하기 재정의 + "자꾸 풀림" 수정

**Files:**
- Modify: `src/engine/Gostop.Board.pas` (+ 필요 시 `Gostop.Engine.SaveGame` 정리)

**Interfaces:**
- Consumes: `TGostopData.SaveResume`/`LoadResume`/`ClearResume`.
- Produces: (없음 — 내부 동작 변경)

- [ ] **Step 1: 근본 원인 진단(systematic-debugging)**
  "이어하기가 자꾸 풀린다"의 삭제 경로를 추적: `ClearGame(True)`·타이틀 복귀·`SaveMatchSnapshot`의 삭제 조건을 확인해 어느 경로가 스냅샷을 부당 삭제하는지 근거 확보(수정 전).

- [ ] **Step 2: 중간재개 제거**
  `SaveCurrentGame`(진행 중 전체 저장) 호출부 제거, `LoadSavedGame`의 비-MatchOnly 복원 분기 제거(매치 스냅샷 전용). `CanSaveGame` 등 관련 데드코드 정리.

- [ ] **Step 3: 스냅샷 저장/삭제를 DB로 + 삭제경로 정리**
  `SaveMatchSnapshot`을 매치 스냅샷 JSON → `TGostopData.SaveResume(json)`로. 오링/관전이면 `SaveResume('')`(삭제). **타이틀 복귀에서는 스냅샷 삭제하지 않는다**(삭제는 오링·새게임 시작 때만). `LoadSavedGame` → `TGostopData.LoadResume` 기반.

- [ ] **Step 4: 이어하기 가능 판정**
  `CanResumeMatch := (FGame = nil) and (not FSpectator) and (사람 오링 아님) and TGostopData.LoadResume(_)`(파일/DB 존재 기반, 앱 재시작에도 유지).

- [ ] **Step 5: 빌드 확인**
  Run: `build.ps1` + `build.ps1 -Simulator` → 0 에러.

- [ ] **Step 6: Commit(요청 시)**
  `git commit -m "fix(continue): 이어하기 DB 스냅샷화·중간재개 제거·삭제경로 수정"`

---

## Task 7: 판 종료 카운터 갱신 + 오링 로그

**Files:**
- Modify: `src/engine/Gostop.Board.pas`

**Interfaces:**
- Consumes: `TGostopData.BumpStats`/`LogBankruptcy`.

- [ ] **Step 1: 결과별 카운터 반영**
  판 종료(정산 확정) 지점에서 사람 결과에 따라 `BumpStats`: 승→wins+1, 패→losses+1, 나가리→nagaris+1. 정산에서 새로 파산한 상대 수만큼 kills+.

- [ ] **Step 2: 4인 죽음(사출) 카운터**
  4인에서 사람이 이번 판 사출(죽음/광팔기)이면 deaths_4p+1(광 판 경우 gwang_sales+1). 사출 판정 지점(협상/사출 좌석 확정)에서 반영.

- [ ] **Step 3: 오링 로그**
  사람이 이번 판으로 오링되면 `refills+1` + `LogBankruptcy(playerCount, skill, moneyBefore)` + resume 삭제(Task 6과 일치).

- [ ] **Step 4: 프로필 캐시 갱신**
  `BumpStats` 후 `FProfile := TGostopData.LoadProfile`(상단 바·프로필 표시 최신화).

- [ ] **Step 5: 빌드 확인**
  Run: `build.ps1` → 0 에러.

- [ ] **Step 6: Commit(요청 시)**
  `git commit -m "feat(profile): 판 종료 전적 카운터·오링 로그 반영"`

---

## Task 8: 앱 시작 배선 + 실플레이 검증

**Files:**
- Modify: `src/Main.pas`

- [ ] **Step 1: 앱 시작 시 DB 열기**
  `FormCreate`(또는 초기화)에서 `TGostopData.Open(<exe옆 gostop.db>)`. 종료 시 `Close`. 실패 시 안내(로깅).

- [ ] **Step 2: 실플레이 검증(사용자)**
  - 첫 실행(프로필 없음) → 새게임·이어하기 비활성, 프로필 설정만 활성.
  - 프로필 설정(닉네임·아바타·전적 표시) → 저장 → 새게임 활성.
  - 새게임(아바타 선택 없음, 프로필 아바타 사용) 진행 → 판 종료 후 전적 반영.
  - 타이틀 복귀 후 이어하기 유지, 앱 재시작에도 유지. 오링 후 이어하기 불가.

- [ ] **Step 3: Commit(요청 시)**
  `git commit -m "feat(profile): 앱 시작 DB 열기 배선"`

---

## Self-Review 결과

- **Spec 커버리지**: 저장 계층(T1·T2) / 프로필 폼(T4) / 게이팅·새게임(T5) / 이어하기 재정의·버그(T6) / 카운터·오링로그(T7) / 배선(T8) — spec의 각 절이 태스크로 매핑됨.
- **Placeholder**: 없음(각 스텝에 파일·API·검증 명시). 단, TSQLite/아바타 로더의 정확한 심볼명은 도입·기존 코드 확인 후 확정(T1·T4 스텝에 명시).
- **타입 일관성**: `TProfileData`/`TGostopData` API를 T2에서 정의하고 T3~T7이 동일 시그니처로 소비.
- **미해결(구현 중 확정)**: (a) TSQLite 공개 심볼명, (b) 아바타 이미지 로더 재사용 경로, (c) 4인 사출/오링 판정의 정확한 훅 지점 — 각 태스크 첫 스텝에서 코드 확인 후 진행.
