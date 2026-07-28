# 훈장 시스템 (All-In Badge System) 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 올인 판정 시 훈장 배지를 획득하고, 팝업 애니메이션으로 축하하며, 게임 중 자리 옆에 누적 횟수를 표시합니다.

**Architecture:** 이벤트 기반 아키텍처. 엔진에서 올인 판정 후 `pekAllInBadge` 이벤트를 생성하고 DB에 카운트 저장 → 보드가 이벤트를 수신해 팝업 애니메이션 재생 및 자리 배지 갱신.

**Tech Stack:** Delphi VCL, SQLite (프로필), TAnimationManager (기존 인프라)

## Global Constraints

- **파일 인코딩:** UTF-8 BOM + CRLF
- **들여쓰기:** 공백 2칸
- **변수 접두어:** 지역변수 `L`, 파라미터 `A`, 필드 `F`
- **인라인 변수 우선:** `var LCount := 0;` (var 블록 최소화)
- **클래스 선언:** 공개 메서드는 알파벳순, 프로퍼티 뒤에 이벤트
- **최소 지원:** Delphi 13 (Studio 37.0)
- **애니메이션 기준:** 기존 `TBoardAnimation` / `TAnimationManager` 패턴 준수

---

## Task 1: 이벤트 타입 정의

**Files:**
- Modify: `delphi/src/engine/Gostop.Engine.Cards.pas` (TPlayEventKind 열거형)

**Interfaces:**
- Produces: `pekAllInBadge` 이벤트 타입 (값: 새로운 올인 카운트)

**Steps:**

- [ ] **Step 1: Cards.pas 열기 및 TPlayEventKind 위치 확인**

`delphi/src/engine/Gostop.Engine.Cards.pas` 에서 `TPlayEventKind` 열거형을 찾습니다. 기존 항목들(`pekBomb`, `pekGo`, `pekStop` 등)을 확인합니다.

- [ ] **Step 2: pekAllInBadge 열거값 추가**

`TPlayEventKind` 열거형의 마지막 항목 뒤에 추가합니다:

```pascal
type
  TPlayEventKind = (
    pekTurnPass,
    pekPlace,
    pekCapture,
    pekBonusCapture,
    pekShake,
    // ... 기존 항목들 ...
    pekYeonbbeok,
    pekAllInBadge      // 신규: 올인 배지 획득
  );
```

- [ ] **Step 3: EventToString 함수 업데이트 (있으면)**

만약 `TPlayEventKind` 를 문자열로 변환하는 함수(또는 record helper)가 있으면, `pekAllInBadge` 케이스를 추가합니다:

```pascal
function EventToString(const AKind: TPlayEventKind): string;
begin
  case AKind of
    // ...
    pekAllInBadge: Result := 'AllInBadge';
    // ...
  end;
end;
```

(함수가 없으면 이 단계는 스킵)

- [ ] **Step 4: 컴파일 테스트**

```bash
cd delphi && .\build.ps1
```

예상: 컴파일 성공 (새 열거값 추가이므로 여타 코드는 영향 없음)

- [ ] **Step 5: 커밋**

```bash
git add delphi/src/engine/Gostop.Engine.Cards.pas
git commit -m "feat: add pekAllInBadge event type for all-in badge acquisition"
```

---

## Task 2: 프로필에 AllInCount 필드 추가

**Files:**
- Modify: `delphi/src/Profile.pas` (TPlayerProfile 레코드)

**Interfaces:**
- Produces: `AllInCount: Integer;` 필드 (기본값 0)

**Steps:**

- [ ] **Step 1: Profile.pas 열기 및 TPlayerProfile 찾기**

`delphi/src/Profile.pas` 에서 `TPlayerProfile` 레코드 선언부를 찾습니다. 기존 필드들(이름, 점수, 전적 등)을 확인합니다.

- [ ] **Step 2: AllInCount 필드 선언**

레코드 마지막에 새 필드를 추가합니다:

```pascal
type
  TPlayerProfile = record
    // 기존 필드들...
    TotalGames: Integer;
    Wins: Integer;
    // ...
    AllInCount: Integer;  // 신규: 올인 횟수
  end;
```

- [ ] **Step 3: 레코드 초기화 코드 업데이트**

프로필 로드/생성 시 기본값 설정 로직을 찾아 `AllInCount := 0;` 을 추가합니다:

```pascal
// 새 프로필 생성 예시
procedure CreateNewProfile;
begin
  var LProfile: TPlayerProfile;
  LProfile.Name := AName;
  // ... 기존 필드 초기화 ...
  LProfile.AllInCount := 0;  // 신규
end;
```

- [ ] **Step 4: 컴파일 테스트**

```bash
cd delphi && .\build.ps1
```

예상: 컴파일 성공

- [ ] **Step 5: 커밋**

```bash
git add delphi/src/Profile.pas
git commit -m "feat: add AllInCount field to TPlayerProfile record"
```

---

## Task 3: 프로필 DB 마이그레이션 추가

**Files:**
- Modify: `delphi/src/Profile.pas` (DB 버전 + 마이그레이션 로직)

**Interfaces:**
- Consumes: TPlayerProfile.AllInCount (Task 2에서)
- Produces: DB 테이블에 `all_in_count` 컬럼 추가

**Steps:**

- [ ] **Step 1: DB_VERSION 상수 찾기**

Profile.pas에서 데이터베이스 버전 상수를 찾습니다 (보통 `const DB_VERSION = ...` 형태). 현재 값을 확인합니다.

- [ ] **Step 2: DB_VERSION 증가**

```pascal
const
  DB_VERSION = 2;  // 기존 1 → 2로 증가
```

- [ ] **Step 3: 마이그레이션 함수 추가 또는 기존 함수 업데이트**

Profile.pas 에서 데이터베이스 스키마 마이그레이션을 처리하는 함수를 찾습니다 (보통 `procedure MigrateDatabase` 또는 `procedure CheckAndUpgradeSchema` 형태).

기존 마이그레이션 함수를 업데이트:

```pascal
procedure TProfileManager.CheckAndUpgradeSchema;
begin
  // 기존 마이그레이션...
  
  if FCurrentDbVersion < 2 then
  begin
    FQuery.SQL.Text := 
      'ALTER TABLE players ADD COLUMN all_in_count INTEGER NOT NULL DEFAULT 0';
    try
      FQuery.ExecSQL;
    except
      on E: Exception do
      begin
        if E.Message.Contains('duplicate column') then
        begin
          // 컬럼이 이미 존재 (재실행 시)
        end
        else
        begin
          raise;
        end;
      end;
    end;
    
    FCurrentDbVersion := 2;
  end;
end;
```

(정확한 함수명과 위치는 코드 구조에 따라 조정)

- [ ] **Step 4: 프로필 로드 시 all_in_count 읽기**

프로필을 DB에서 로드하는 함수에서 `all_in_count` 컬럼을 읽도록 추가:

```pascal
// 프로필 로드 예시
procedure TProfileManager.LoadProfile(const APlayerName: string; out AProfile: TPlayerProfile);
begin
  FQuery.SQL.Text := 'SELECT * FROM players WHERE name = :name';
  FQuery.ParamByName('name').AsString := APlayerName;
  FQuery.Open;
  
  if not FQuery.Eof then
  begin
    with AProfile do
    begin
      Name := FQuery.FieldByName('name').AsString;
      // ... 기존 필드 ...
      AllInCount := FQuery.FieldByName('all_in_count').AsInteger;  // 신규
    end;
  end;
  
  FQuery.Close;
end;
```

- [ ] **Step 5: 프로필 저장 시 all_in_count 쓰기**

프로필을 DB에 저장하는 함수에서 `all_in_count` 를 쓰도록 추가:

```pascal
// 프로필 저장 예시
procedure TProfileManager.SaveProfile(const AProfile: TPlayerProfile);
begin
  FQuery.SQL.Text := 
    'UPDATE players SET ' +
    '  name = :name, ' +
    '  ... (기존 필드) ... ' +
    '  all_in_count = :all_in_count ' +
    'WHERE player_id = :id';
  
  // ... 기존 파라미터 바인딩 ...
  FQuery.ParamByName('all_in_count').AsInteger := AProfile.AllInCount;  // 신규
  
  FQuery.ExecSQL;
end;
```

- [ ] **Step 6: 컴파일 테스트**

```bash
cd delphi && .\build.ps1
```

예상: 컴파일 성공

- [ ] **Step 7: 커밋**

```bash
git add delphi/src/Profile.pas
git commit -m "feat: add all_in_count database migration and load/save"
```

---

## Task 4: 엔진에서 올인 판정 시 이벤트 생성 및 DB 저장

**Files:**
- Modify: `delphi/src/engine/Gostop.Engine.Play.pas` (올인 판정 로직)

**Interfaces:**
- Consumes: `pekAllInBadge` 이벤트 (Task 1에서), `TPlayerProfile.AllInCount` (Task 2에서)
- Produces: `pekAllInBadge` 이벤트 발생 + DB 카운트 증가

**Steps:**

- [ ] **Step 1: Gostop.Engine.Play.pas 열기 및 올인 판정 위치 찾기**

엔진에서 올인을 판정하는 부분을 찾습니다. 보통 "all-in", "올인", "AllIn" 같은 키워드로 검색하면 됩니다.

기존 코드 예상:
```pascal
if IsPlayerAllIn(APlayer) then
begin
  // 올인 처리
end;
```

- [ ] **Step 2: 올인 판정 함수 또는 로직 확인**

올인인지 판정하는 로직을 이해합니다 (보통 `핸드의 코인 / 남은 판 수` 같은 조건).

- [ ] **Step 3: 올인 이벤트 생성 추가**

올인 판정 후 카운트 증가 직전 또는 직후에 이벤트를 생성합니다:

```pascal
if IsPlayerAllIn(APlayer) then
begin
  // 올인 카운트 증가
  APlayer.AllInCount := APlayer.AllInCount + 1;
  
  // 신규: 올인 배지 이벤트 생성
  AddEvent(
    pekAllInBadge,
    FState.Current,
    APlayer.AllInCount,  // Value: 새 올인 카운트
    Format('%s 올인!', [APlayer.Name])
  );
  
  // DB 저장 (기존 로직이 있으면 호출, 없으면 직접)
  SavePlayerProfile(APlayer);
end;
```

- [ ] **Step 4: 프로필 저장 함수 호출 확인**

엔진에서 프로필을 저장하는 함수가 이미 있는지 확인합니다. 없으면 Profile 매니저를 import하고 호출합니다:

```pascal
// uses 절에 추가 (이미 있으면 스킵)
// uses
//   Profile;

// 또는 싱글톤으로 사용
var LProfileMgr := TProfileManager.Instance;
LProfileMgr.SaveProfile(APlayer.Profile);
```

- [ ] **Step 5: 컴파일 테스트**

```bash
cd delphi && .\build.ps1
```

예상: 컴파일 성공

- [ ] **Step 6: 커밋**

```bash
git add delphi/src/engine/Gostop.Engine.Play.pas
git commit -m "feat: generate pekAllInBadge event and save all-in count to profile DB"
```

---

## Task 5: 팝업 애니메이션 클래스 (TBadgePopupAnimation) 스켈레톤

**Files:**
- Create: `delphi/src/Gostop.Board.Animation.Badge.pas`

**Interfaces:**
- Consumes: `TBoardAnimation` (기존 클래스)
- Produces: `TBadgePopupAnimation` 클래스 (프로퍼티 + 생성/소멸자)

**Steps:**

- [ ] **Step 1: 신규 파일 생성**

```pascal
unit Gostop.Board.Animation.Badge;

interface

uses
  System.SysUtils,
  System.Types,
  Gostop.Board.Animation;

type
  /// <summary>
  ///   올인 배지 팝업 애니메이션. 화면 중앙에서 0.8초 동안 배지가 튀어나오며
  ///   숫자가 카운트업되고 반짝임 효과가 함께 재생됩니다.
  /// </summary>
  TBadgePopupAnimation = class(TBoardAnimation)
  strict private
    FNewCount: Integer;           // 목표 숫자 (새 올인 횟수)
    FT: Single;                   // 진행도 (0~1)
    FCenter: TPointF;             // 화면 중앙
  protected
    procedure Started; override;
  public
    constructor Create(const ANewCount: Integer);
    procedure Update(const ADeltaMs: Single); override;
    procedure Draw; override;
  end;

implementation

constructor TBadgePopupAnimation.Create(const ANewCount: Integer);
begin
  inherited Create;
  FNewCount := ANewCount;
  FT := 0;
end;

procedure TBadgePopupAnimation.Started;
begin
  inherited;
  // 호스트 연결 후: 화면 중앙 좌표 계산
  var LC := FHost.CenterRegion;
  FCenter := PointF((LC.Left + LC.Right) / 2, (LC.Top + LC.Bottom) / 2 * 0.7);
end;

procedure TBadgePopupAnimation.Update(const ADeltaMs: Single);
const
  DURATION_MS = 800.0;  // 0.8초
begin
  FT := FT + ADeltaMs / DURATION_MS;
  if FT >= 1.0 then
  begin
    FT := 1.0;
    FDone := True;
  end;
end;

procedure TBadgePopupAnimation.Draw;
begin
  // 렌더는 Task 6에서 구현
end;

end.
```

- [ ] **Step 2: 파일 저장**

파일을 `delphi/src/Gostop.Board.Animation.Badge.pas` 에 저장합니다.

- [ ] **Step 3: 컴파일 테스트**

```bash
cd delphi && .\build.ps1
```

예상: 컴파일 성공

- [ ] **Step 4: 커밋**

```bash
git add delphi/src/Gostop.Board.Animation.Badge.pas
git commit -m "feat: add TBadgePopupAnimation class skeleton"
```

---

## Task 6: 팝업 애니메이션 렌더 로직 구현

**Files:**
- Modify: `delphi/src/Gostop.Board.Animation.Badge.pas` (Draw 메서드)

**Interfaces:**
- Consumes: `FNewCount`, `FT`, `FCenter`
- Produces: 팝업 배지 렌더 (크기, 숫자, 반짝임)

**Steps:**

- [ ] **Step 1: Draw 메서드 구현**

```pascal
procedure TBadgePopupAnimation.Draw;
begin
  // 팝업은 Board 렌더 경로에서 호출되므로, 여기서는 아무것도 안 해도 됨
  // 실제 렌더는 Board의 DrawFlyers 또는 별도 렌더 루프에서 호출하므로,
  // DrawFlyers 메서드를 추가하거나 Board와 협력해야 함 (Task 9에서 처리)
end;
```

- [ ] **Step 2: 렌더용 헬퍼 메서드 추가**

Board에서 호출할 수 있는 렌더 메서드를 추가:

```pascal
type
  TBadgePopupAnimation = class(TBoardAnimation)
  // ... 기존 코드 ...
  public
    /// <summary>배지 팝업을 화면에 그린다. Board의 DrawFlyers 또는 별도 렌더에서 호출.</summary>
    procedure DrawBadgePopup;
  end;

implementation

procedure TBadgePopupAnimation.DrawBadgePopup;
var
  LScale: Single;
  LAlpha: Single;
  LCardSize: TSizeF;
  LBadgeRadius: Single;
  LDigitX, LDigitY: Single;
  LDigitSize: Single;
begin
  // 단계 1 (0~0.5초): 배지 팝업
  if FT <= 0.5 then
  begin
    var LPopupT := FT / 0.5;
    // ease-out cubic: 0 → 1
    LScale := 1.0 - (1.0 - LPopupT) * (1.0 - LPopupT) * (1.0 - LPopupT);
    LScale := 0.2 + LScale * 1.2;  // 0.2 → 1.4 → 1.0 (1.2의 peak는 0.5 전에)
    
    // 실제로는 ease-out이므로 단순화: LScale := LPopupT * 1.2 * (1 - LPopupT * 0.5)
    // 더 간단하게: 0 → 1.2 → 1.0
    if LPopupT < 0.5 then
      LScale := LPopupT * 2.4  // 0 → 1.2
    else
      LScale := 1.0 + (1.0 - LPopupT) * 0.4;  // 1.2 → 1.0
    
    LAlpha := LPopupT;  // 0 → 1
  end
  else
  begin
    // 단계 2 (0.5~0.8초): 유지
    LScale := 1.0;
    LAlpha := 1.0 - (FT - 0.5) / 0.3;  // 1.0 → 0 (마지막 0.3초 페이드아웃)
    LAlpha := Max(0, LAlpha);
  end;

  // 배경 원형 배지 그리기
  LCardSize := FHost.CardSize;
  LBadgeRadius := LCardSize.Width * 0.25 * LScale;

  // 반짝임 원 배경
  FHost.Canvas.Brush.Color := clWhite;
  FHost.Canvas.Brush.Style := bsSolid;
  FHost.Canvas.Pen.Style := psClear;
  FHost.Canvas.Ellipse(
    Trunc(FCenter.X - LBadgeRadius),
    Trunc(FCenter.Y - LBadgeRadius),
    Trunc(FCenter.X + LBadgeRadius),
    Trunc(FCenter.Y + LBadgeRadius)
  );

  // 숫자 카운트업 (0.3~0.8초)
  if FT >= 0.3 then
  begin
    var LCountT := (FT - 0.3) / 0.5;  // 0~1
    LCountT := Min(1.0, LCountT);
    
    var LDisplayCount := Trunc(FNewCount * LCountT);
    if LDisplayCount = 0 then
      LDisplayCount := 1;  // 최소 1 표시
    
    LDigitSize := 28 * LScale;
    FHost.Canvas.Font.Size := Trunc(LDigitSize);
    FHost.Canvas.Font.Color := clBlack;
    FHost.Canvas.Font.Style := [fsBold];
    
    var LText := Format('×%d', [LDisplayCount]);
    var LTextSize := FHost.Canvas.TextExtent(LText);
    LDigitX := FCenter.X - LTextSize.cx / 2;
    LDigitY := FCenter.Y - LTextSize.cy / 2;
    
    FHost.Canvas.TextOut(Trunc(LDigitX), Trunc(LDigitY), LText);
  end;

  // 반짝임 파티클 (0~0.3초)
  if FT <= 0.3 then
  begin
    DrawSparkles;
  end;
end;

procedure TBadgePopupAnimation.DrawSparkles;
var
  I: Integer;
  LAngle: Single;
  LRadius: Single;
  LPx, LPy: Single;
  LSeed: Integer;
begin
  // 간단한 반짝임: 배지 주변 4개 점
  FHost.Canvas.Brush.Color := clYellow;
  FHost.Canvas.Pen.Style := psClear;
  
  for I := 0 to 3 do
  begin
    LAngle := (I / 4) * 2 * Pi;
    LRadius := FHost.CardSize.Width * 0.4 * (1 - FT / 0.3);  // 0.4 → 0 (페이드아웃)
    
    LPx := FCenter.X + Cos(LAngle) * LRadius;
    LPy := FCenter.Y + Sin(LAngle) * LRadius;
    
    var LSize := 8.0 * (1 - FT / 0.3);  // 8 → 0
    FHost.Canvas.Ellipse(
      Trunc(LPx - LSize),
      Trunc(LPy - LSize),
      Trunc(LPx + LSize),
      Trunc(LPy + LSize)
    );
  end;
end;
```

- [ ] **Step 3: 컴파일 및 테스트**

```bash
cd delphi && .\build.ps1
```

예상: 컴파일 성공

- [ ] **Step 4: 커밋**

```bash
git add delphi/src/Gostop.Board.Animation.Badge.pas
git commit -m "feat: implement TBadgePopupAnimation rendering with scale, digit, sparkles"
```

---

## Task 7: 보드에 자리 배지 렌더 추가

**Files:**
- Modify: `delphi/src/Gostop.Board.pas` (렌더 루프에 배지 그리기)

**Interfaces:**
- Consumes: `TGameState.Player(I).AllInCount`
- Produces: 각 자리 우측상단에 배지 표시

**Steps:**

- [ ] **Step 1: 보드 렌더 루프 찾기**

`Gostop.Board.pas` 에서 플레이어 자리를 렌더하는 부분을 찾습니다. 보통 `procedure Draw` 또는 `procedure DrawSeat` 같은 메서드에 있습니다.

- [ ] **Step 2: 자리 배지 렌더 헬퍼 메서드 추가**

```pascal
procedure TGostopBoard.DrawSeatBadge(const ASeatIndex: Integer; const AAllInCount: Integer);
var
  LSeatAnchor: TPointF;
  LBadgePos: TPointF;
  LBadgeRadius: Single;
  LCardSize: TSizeF;
begin
  if AAllInCount <= 0 then
    Exit;  // 0 이하면 표시 안 함

  // 자리 앵커 가져오기 (기존 함수 사용)
  LSeatAnchor := GetSeatAnchor(ASeatIndex);
  LCardSize := CardSize;
  
  // 배지 위치: 자리 우측상단
  LBadgePos.X := LSeatAnchor.X + 60;
  LBadgePos.Y := LSeatAnchor.Y - 40;
  LBadgeRadius := LCardSize.Width * 0.12;  // 카드 너비의 12%
  
  // 배경 원형
  Canvas.Brush.Color := clWhite;
  Canvas.Brush.Style := bsSolid;
  Canvas.Pen.Color := clBlack;
  Canvas.Pen.Width := 2;
  Canvas.Ellipse(
    Trunc(LBadgePos.X - LBadgeRadius),
    Trunc(LBadgePos.Y - LBadgeRadius),
    Trunc(LBadgePos.X + LBadgeRadius),
    Trunc(LBadgePos.Y + LBadgeRadius)
  );
  
  // 숫자 표시
  Canvas.Font.Size := 16;
  Canvas.Font.Color := clBlack;
  Canvas.Font.Style := [fsBold];
  
  var LText := Format('×%d', [AAllInCount]);
  var LTextSize := Canvas.TextExtent(LText);
  
  Canvas.TextOut(
    Trunc(LBadgePos.X - LTextSize.cx / 2),
    Trunc(LBadgePos.Y - LTextSize.cy / 2),
    LText
  );
end;
```

- [ ] **Step 3: 렌더 루프에서 호출**

자리 렌더 부분 이후에 배지를 그리도록 호출:

```pascal
// 보드의 Draw 메서드 (또는 DrawPlayers) 내에서
for var I := 0 to FGame.PlayerCount - 1 do
begin
  // 기존: 자리 렌더, 아바타 렌더 등
  DrawSeat(I);
  DrawAvatarAt(I);
  
  // 신규: 자리 배지
  DrawSeatBadge(I, FGame.Player(I).AllInCount);
end;
```

- [ ] **Step 4: 컴파일 테스트**

```bash
cd delphi && .\build.ps1
```

예상: 컴파일 성공, 자리 옆에 배지가 보임

- [ ] **Step 5: 커밋**

```bash
git add delphi/src/Gostop.Board.pas
git commit -m "feat: add seat badge rendering for all-in count display"
```

---

## Task 8: 보드에서 팝업 애니메이션 이벤트 연동

**Files:**
- Modify: `delphi/src/Gostop.Board.pas` (턴 이벤트 처리)

**Interfaces:**
- Consumes: `pekAllInBadge` 이벤트, `TBadgePopupAnimation` 클래스
- Produces: 팝업 애니메이션 인스턴스 생성 및 매니저 등록

**Steps:**

- [ ] **Step 1: uses 절에 Badge 애니메이션 추가**

Board.pas의 uses 절에 `Gostop.Board.Animation.Badge` 추가:

```pascal
uses
  // ... 기존 uses ...
  Gostop.Board.Animation.Badge;  // 신규
```

- [ ] **Step 2: 턴 완료 후 이벤트 처리 부분 찾기**

Board에서 게임 엔진 이벤트를 처리하는 부분을 찾습니다. 보통 `AfterAction` 또는 `ProcessTurnEvents` 같은 메서드입니다.

현재 코드 예상:
```pascal
procedure TGostopBoard.AfterAction;
begin
  // 턴 진행 후 이벤트 수집/처리
  var LEvents := FGame.GetTurnEvents;
  for var LEvent in LEvents do
  begin
    case LEvent.Kind of
      pekBomb: TGostopAudio.Instance.PlayEvent(pekBomb);
      // ... 기타 이벤트 ...
    end;
  end;
end;
```

- [ ] **Step 3: pekAllInBadge 케이스 추가**

이벤트 처리 루프에 새 케이스를 추가:

```pascal
procedure TGostopBoard.AfterAction;
begin
  var LEvents := FGame.GetTurnEvents;
  for var LEvent in LEvents do
  begin
    case LEvent.Kind of
      pekBomb:
      begin
        TGostopAudio.Instance.PlayEvent(pekBomb);
      end;
      // ... 기존 케이스들 ...
      pekAllInBadge:  // 신규
      begin
        // 팝업 애니메이션 생성
        var LAnim := TBadgePopupAnimation.Create(LEvent.Value);
        FAnimationManager.Add(LAnim);
        
        // (옵션) 효과음 재생
        // TGostopAudio.Instance.PlayEvent(pekAllInBadge);
      end;
    else
    begin
      // 처리 안 함
    end;
    end;
  end;
end;
```

- [ ] **Step 4: 팝업 렌더 연동**

Board의 렌더 루프에서 팝업 애니메이션을 그리도록 연결합니다. 기존 `DrawFlyers` 같은 메서드나 별도 메서드에서:

```pascal
// Board.Draw 메서드 내
procedure TGostopBoard.Draw;
begin
  // ... 기존 렌더 ...
  DrawBoard;
  DrawSeats;
  DrawAvatars;
  DrawSeatBadges;
  
  // 신규: 팝업 애니메이션 렌더 (모든 애니메이션이 여기서 Draw 호출)
  if Assigned(FAnimationManager) then
  begin
    // FAnimationManager가 TBadgePopupAnimation을 가진 경우
    // 각 애니메이션의 Draw를 호출 (기존 패턴 재사용)
  end;
  
  // 또는 직접 팝업만 렌더:
  for var I := 0 to FBadgeAnimations.Count - 1 do
  begin
    if FBadgeAnimations[I] is TBadgePopupAnimation then
    begin
      (FBadgeAnimations[I] as TBadgePopupAnimation).DrawBadgePopup;
    end;
  end;
end;
```

(기존 애니메이션 매니저 패턴에 따라 조정)

- [ ] **Step 5: 컴파일 테스트**

```bash
cd delphi && .\build.ps1
```

예상: 컴파일 성공, 팝업 애니메이션 렌더 연동됨

- [ ] **Step 6: 커밋**

```bash
git add delphi/src/Gostop.Board.pas
git commit -m "feat: wire up pekAllInBadge event to TBadgePopupAnimation"
```

---

## Task 9: 통합 테스트 및 검증

**Files:**
- Test: 게임 시뮬레이션에서 올인 배지 확인
- Test: 스모크 테스트 (`GostopDataSmoke.dpr`)

**Interfaces:**
- Consumes: 전 단계 구현 완료

**Steps:**

- [ ] **Step 1: 스모크 테스트 빌드**

```bash
cd delphi && dcc64 -B src/bench/GostopDataSmoke.dpr -o bin/GostopDataSmoke.exe
```

예상: 컴파일 성공 (올인 관련 로직이 단순하므로 대부분 오류 없음)

- [ ] **Step 2: 앱 실행 및 올인 플레이 테스트**

메인 앱을 실행하고:

```bash
cd delphi && bin/Gostop.exe
```

1. 새 게임 시작
2. 의도적으로 올인 상황 만들기 (매우 약한 손패에서 선택)
3. 화면 중앙에 팝업 배지가 튀어나오는지 확인
4. 0.8초 동안 애니메이션 재생되는지 확인
5. 숫자가 증가하는지 확인
6. 자리 옆 배지에 올인 횟수가 표시되는지 확인

- [ ] **Step 3: DB 저장 검증**

앱 종료 후 다시 실행:

1. 같은 프로필로 로드
2. 자리 배지에 이전 올인 횟수가 유지되는지 확인

- [ ] **Step 4: 다중 플레이어 테스트**

2~4인 게임에서:

1. 여러 플레이어가 각각 올인
2. 각 자리에 독립적 배지가 표시되는지 확인
3. 팝업이 순차적으로 나타나는지 (동시가 아니라) 확인

- [ ] **Step 5: 버그 리포팅**

발견된 버그:
- UI 깨짐, 숫자 오버플로우, 렌더 오류 등

해결 후 해당 Task 재실행

- [ ] **Step 6: 최종 커밋**

```bash
git add -A
git commit -m "test: verify all-in badge system end-to-end (popup animation, seat badge, DB persistence)"
```

---

## 요약

| Task | 완료 | 설명 |
|------|------|------|
| 1 | - [ ] | 이벤트 타입 정의 (`pekAllInBadge`) |
| 2 | - [ ] | 프로필 필드 추가 (`AllInCount`) |
| 3 | - [ ] | DB 마이그레이션 |
| 4 | - [ ] | 엔진 올인 이벤트 생성 + DB 저장 |
| 5 | - [ ] | 팝업 애니메이션 클래스 스켈레톤 |
| 6 | - [ ] | 팝업 애니메이션 렌더 구현 |
| 7 | - [ ] | 자리 배지 렌더 추가 |
| 8 | - [ ] | 팝업 이벤트 연동 |
| 9 | - [ ] | 통합 테스트 |

---

끝.
