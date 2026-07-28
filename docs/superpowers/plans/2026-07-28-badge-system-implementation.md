# 훈장 시스템 (Difficulty-Based Medal System) 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 올인 판정 시 난이도에 따라 동/은/금 메달을 획득하고, 팝업 애니메이션으로 축하하며, 게임 중 자리 옆에 메달 3개를 항상 표시합니다.

**Architecture:** 이벤트 기반 아키텍처. 엔진에서 올인 판정 후 난이도를 확인해 난이도별 `pekAllInBadge` 이벤트를 생성하고 DB에 난이도별 카운트 저장 → 보드가 이벤트를 수신해 해당 메달 팝업 애니메이션 재생 및 자리 메달 갱신.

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

## Task 1: 메달 타입 열거형 정의

**Files:**
- Modify: `delphi/src/engine/Gostop.Engine.Cards.pas`

**Interfaces:**
- Produces: `TBadgeMedalType` 열거형 (bmtBronze, bmtSilver, bmtGold)

**Steps:**

- [ ] **Step 1: Cards.pas 열기 및 적절한 위치 찾기**

`delphi/src/engine/Gostop.Engine.Cards.pas` 에서 타입 정의 섹션을 찾습니다.

- [ ] **Step 2: TBadgeMedalType 열거형 추가**

```pascal
type
  TBadgeMedalType = (
    bmtBronze,  // 🥉 동메달 (초급 올인)
    bmtSilver,  // 🥈 은메달 (중급 올인)
    bmtGold     // 🥇 금메달 (고급 올인)
  );
```

- [ ] **Step 3: 컴파일 테스트**

```bash
cd delphi && .\build.ps1
```

예상: 컴파일 성공

- [ ] **Step 4: 커밋**

```bash
git add delphi/src/engine/Gostop.Engine.Cards.pas
git commit -m "feat: add TBadgeMedalType enum for bronze/silver/gold medals"
```

---

## Task 2: 프로필에 난이도별 올인 카운트 필드 추가

**Files:**
- Modify: `delphi/src/Profile.pas`

**Interfaces:**
- Produces: `AllInCountEasy`, `AllInCountNormal`, `AllInCountHard` 필드

**Steps:**

- [ ] **Step 1: Profile.pas 열기 및 TPlayerProfile 찾기**

`TPlayerProfile` 레코드를 찾습니다.

- [ ] **Step 2: 난이도별 필드 추가**

```pascal
type
  TPlayerProfile = record
    // 기존 필드들...
    TotalGames: Integer;
    Wins: Integer;
    // ...
    AllInCountEasy: Integer;    // 초급 올인 횟수
    AllInCountNormal: Integer;  // 중급 올인 횟수
    AllInCountHard: Integer;    // 고급 올인 횟수
  end;
```

- [ ] **Step 3: 프로필 초기화 코드 업데이트**

프로필 생성/로드 시 기본값 설정:

```pascal
LProfile.AllInCountEasy := 0;
LProfile.AllInCountNormal := 0;
LProfile.AllInCountHard := 0;
```

- [ ] **Step 4: 컴파일 테스트**

```bash
cd delphi && .\build.ps1
```

예상: 컴파일 성공

- [ ] **Step 5: 커밋**

```bash
git add delphi/src/Profile.pas
git commit -m "feat: add AllInCount{Easy,Normal,Hard} fields to TPlayerProfile"
```

---

## Task 3: 프로필 DB 마이그레이션 (난이도별 컬럼)

**Files:**
- Modify: `delphi/src/Profile.pas` (DB 버전 + 마이그레이션)

**Interfaces:**
- Consumes: Task 2의 필드들
- Produces: DB에 `all_in_count_easy`, `all_in_count_normal`, `all_in_count_hard` 컬럼

**Steps:**

- [ ] **Step 1: DB_VERSION 증가**

```pascal
const
  DB_VERSION = 2;  // 또는 현재값 + 1
```

- [ ] **Step 2: 마이그레이션 함수 추가 또는 기존 함수 업데이트**

```pascal
procedure TProfileManager.CheckAndUpgradeSchema;
begin
  // ... 기존 마이그레이션 ...
  
  if FCurrentDbVersion < 2 then
  begin
    try
      FQuery.SQL.Text := 
        'ALTER TABLE players ADD COLUMN all_in_count_easy INTEGER NOT NULL DEFAULT 0';
      FQuery.ExecSQL;
    except
      on E: Exception do
        if not E.Message.Contains('duplicate column') then raise;
    end;
    
    try
      FQuery.SQL.Text := 
        'ALTER TABLE players ADD COLUMN all_in_count_normal INTEGER NOT NULL DEFAULT 0';
      FQuery.ExecSQL;
    except
      on E: Exception do
        if not E.Message.Contains('duplicate column') then raise;
    end;
    
    try
      FQuery.SQL.Text := 
        'ALTER TABLE players ADD COLUMN all_in_count_hard INTEGER NOT NULL DEFAULT 0';
      FQuery.ExecSQL;
    except
      on E: Exception do
        if not E.Message.Contains('duplicate column') then raise;
    end;
    
    FCurrentDbVersion := 2;
  end;
end;
```

- [ ] **Step 3: 프로필 로드 시 난이도별 값 읽기**

```pascal
procedure TProfileManager.LoadProfile(const APlayerName: string; out AProfile: TPlayerProfile);
begin
  // ... 기존 로드 ...
  with AProfile do
  begin
    AllInCountEasy := FQuery.FieldByName('all_in_count_easy').AsInteger;
    AllInCountNormal := FQuery.FieldByName('all_in_count_normal').AsInteger;
    AllInCountHard := FQuery.FieldByName('all_in_count_hard').AsInteger;
  end;
end;
```

- [ ] **Step 4: 프로필 저장 시 난이도별 값 쓰기**

```pascal
procedure TProfileManager.SaveProfile(const AProfile: TPlayerProfile);
begin
  FQuery.SQL.Text := 
    'UPDATE players SET ' +
    '  all_in_count_easy = :easy, ' +
    '  all_in_count_normal = :normal, ' +
    '  all_in_count_hard = :hard ' +
    'WHERE player_id = :id';
  
  FQuery.ParamByName('easy').AsInteger := AProfile.AllInCountEasy;
  FQuery.ParamByName('normal').AsInteger := AProfile.AllInCountNormal;
  FQuery.ParamByName('hard').AsInteger := AProfile.AllInCountHard;
  
  FQuery.ExecSQL;
end;
```

- [ ] **Step 5: 컴파일 테스트**

```bash
cd delphi && .\build.ps1
```

예상: 컴파일 성공

- [ ] **Step 6: 커밋**

```bash
git add delphi/src/Profile.pas
git commit -m "feat: add database migration for difficulty-based all-in counts"
```

---

## Task 4: 엔진에서 난이도별 올인 이벤트 생성 및 DB 저장

**Files:**
- Modify: `delphi/src/engine/Gostop.Engine.Play.pas`

**Interfaces:**
- Consumes: `TBadgeMedalType` (Task 1), 게임 난이도 정보
- Produces: `pekAllInBadge` 이벤트 (메달 타입 값) + 난이도별 DB 저장

**Steps:**

- [ ] **Step 1: Play.pas의 올인 판정 로직 찾기**

`IsAllIn` 판정이나 올인 처리 부분을 찾습니다.

- [ ] **Step 2: 게임 난이도 필드 확인**

현재 게임 상태에서 난이도를 가져오는 필드/함수를 확인합니다 (예: `FGameConfig.Difficulty` 등).

- [ ] **Step 3: 난이도별 이벤트 생성 로직 추가**

올인 판정 후:

```pascal
if IsAllIn then
begin
  var LMedalType: TBadgeMedalType;
  case FGameConfig.Difficulty of  // 실제 필드명 조정
    edEasy: begin
      APlayer.AllInCountEasy := APlayer.AllInCountEasy + 1;
      LMedalType := bmtBronze;
    end;
    edNormal: begin
      APlayer.AllInCountNormal := APlayer.AllInCountNormal + 1;
      LMedalType := bmtSilver;
    end;
    edHard: begin
      APlayer.AllInCountHard := APlayer.AllInCountHard + 1;
      LMedalType := bmtGold;
    end;
  else
  begin
    // 기본값 (난이도 정보 없으면 normal으로)
    APlayer.AllInCountNormal := APlayer.AllInCountNormal + 1;
    LMedalType := bmtSilver;
  end;
  end;
  
  // 이벤트 생성 (Value = 메달 타입)
  AddEvent(pekAllInBadge, FState.Current, Integer(LMedalType),
    Format('%s 올인!', [APlayer.Name]));
  
  // DB 저장
  SavePlayerProfile(APlayer);
end;
```

- [ ] **Step 4: uses 절에서 Profile 임포트 확인**

Profile 매니저를 사용할 수 있는지 확인하고, 필요하면 임포트합니다.

- [ ] **Step 5: 컴파일 테스트**

```bash
cd delphi && .\build.ps1
```

예상: 컴파일 성공

- [ ] **Step 6: 커밋**

```bash
git add delphi/src/engine/Gostop.Engine.Play.pas
git commit -m "feat: generate pekAllInBadge event by difficulty and save to profile DB"
```

---

## Task 5: 팝업 애니메이션 클래스 구현 (메달 색상 기반)

**Files:**
- Create: `delphi/src/Gostop.Board.Animation.Badge.pas`

**Interfaces:**
- Consumes: `TBadgeMedalType` (Task 1)
- Produces: `TBadgePopupAnimation` 클래스

**Steps:**

- [ ] **Step 1: 신규 파일 생성**

```pascal
unit Gostop.Board.Animation.Badge;

interface

uses
  System.SysUtils,
  System.Types,
  Gostop.Board.Animation,
  Gostop.Engine.Cards;

type
  /// <summary>
  ///   메달 팝업 애니메이션. 화면 중앙에서 0.8초 동안 메달 아이콘이 튀어나오며
  ///   색상이 강조됩니다.
  /// </summary>
  TBadgePopupAnimation = class(TBoardAnimation)
  strict private
    FMedalType: TBadgeMedalType;  // 동/은/금
    FT: Single;                   // 진행도 (0~1)
    FCenter: TPointF;             // 화면 중앙
    function  GetMedalColor: TColor;
  protected
    procedure Started; override;
  public
    constructor Create(const AMedalType: TBadgeMedalType);
    procedure Update(const ADeltaMs: Single); override;
    procedure Draw; override;
    procedure DrawMedalPopup;
  end;

implementation

constructor TBadgePopupAnimation.Create(const AMedalType: TBadgeMedalType);
begin
  inherited Create;
  FMedalType := AMedalType;
  FT := 0;
end;

procedure TBadgePopupAnimation.Started;
begin
  inherited;
  var LC := FHost.CenterRegion;
  FCenter := PointF((LC.Left + LC.Right) / 2, (LC.Top + LC.Bottom) / 2 * 0.7);
end;

function TBadgePopupAnimation.GetMedalColor: TColor;
begin
  case FMedalType of
    bmtBronze: Result := RGB(205, 127, 50);   // 동색
    bmtSilver: Result := RGB(192, 192, 192);  // 은색
    bmtGold:   Result := RGB(255, 215, 0);    // 금색
  else
    Result := clWhite;
  end;
end;

procedure TBadgePopupAnimation.Update(const ADeltaMs: Single);
const
  DURATION_MS = 800.0;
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
  // DrawMedalPopup 호출은 Board에서 담당
end;

procedure TBadgePopupAnimation.DrawMedalPopup;
var
  LScale: Single;
  LAlpha: Single;
  LCardSize: TSizeF;
  LMedalRadius: Single;
  LColor: TColor;
begin
  // 단계 1 (0~0.5초): 메달 팝업
  if FT <= 0.5 then
  begin
    var LPopupT := FT / 0.5;
    // ease-out
    if LPopupT < 0.5 then
      LScale := LPopupT * 2.4  // 0 → 1.2
    else
      LScale := 1.0 + (1.0 - LPopupT) * 0.4;  // 1.2 → 1.0
    
    LAlpha := LPopupT;
  end
  else
  begin
    // 단계 2 (0.5~0.8초): 유지 후 페이드아웃
    LScale := 1.0;
    LAlpha := 1.0 - (FT - 0.5) / 0.3;
    LAlpha := Max(0, LAlpha);
  end;

  // 메달 배경 원형
  LCardSize := FHost.CardSize;
  LMedalRadius := LCardSize.Width * 0.25 * LScale;
  LColor := GetMedalColor;

  FHost.Canvas.Brush.Color := LColor;
  FHost.Canvas.Brush.Style := bsSolid;
  FHost.Canvas.Pen.Color := clBlack;
  FHost.Canvas.Pen.Width := 2;
  FHost.Canvas.Ellipse(
    Trunc(FCenter.X - LMedalRadius),
    Trunc(FCenter.Y - LMedalRadius),
    Trunc(FCenter.X + LMedalRadius),
    Trunc(FCenter.Y + LMedalRadius)
  );

  // 메달 텍스트 아이콘
  FHost.Canvas.Font.Size := Trunc(32 * LScale);
  FHost.Canvas.Font.Color := clWhite;
  FHost.Canvas.Font.Style := [fsBold];
  
  var LText := case FMedalType of
    bmtBronze: '🥉';
    bmtSilver: '🥈';
    bmtGold:   '🥇';
  else
    '🎖';
  end;
  
  var LTextSize := FHost.Canvas.TextExtent(LText);
  FHost.Canvas.TextOut(
    Trunc(FCenter.X - LTextSize.cx / 2),
    Trunc(FCenter.Y - LTextSize.cy / 2),
    LText
  );

  // 반짝임 (0~0.3초)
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
begin
  FHost.Canvas.Brush.Color := clYellow;
  FHost.Canvas.Pen.Style := psClear;
  
  for I := 0 to 3 do
  begin
    LAngle := (I / 4) * 2 * Pi;
    LRadius := FHost.CardSize.Width * 0.4 * (1 - FT / 0.3);
    
    LPx := FCenter.X + Cos(LAngle) * LRadius;
    LPy := FCenter.Y + Sin(LAngle) * LRadius;
    
    var LSize := 8.0 * (1 - FT / 0.3);
    FHost.Canvas.Ellipse(
      Trunc(LPx - LSize),
      Trunc(LPy - LSize),
      Trunc(LPx + LSize),
      Trunc(LPy + LSize)
    );
  end;
end;

end.
```

- [ ] **Step 2: 파일 저장**

`delphi/src/Gostop.Board.Animation.Badge.pas` 에 저장합니다.

- [ ] **Step 3: 컴파일 테스트**

```bash
cd delphi && .\build.ps1
```

예상: 컴파일 성공

- [ ] **Step 4: 커밋**

```bash
git add delphi/src/Gostop.Board.Animation.Badge.pas
git commit -m "feat: implement TBadgePopupAnimation with medal-specific colors"
```

---

## Task 6: 보드에 자리 메달 3개 렌더 추가

**Files:**
- Modify: `delphi/src/Gostop.Board.pas`

**Interfaces:**
- Consumes: `AllInCountEasy`, `AllInCountNormal`, `AllInCountHard`
- Produces: 각 자리 옆에 메달 3개 표시

**Steps:**

- [ ] **Step 1: 보드 렌더 루프 찾기**

플레이어 자리 렌더 부분을 찾습니다.

- [ ] **Step 2: 메달 렌더 헬퍼 메서드 추가**

```pascal
procedure TGostopBoard.DrawSeatMedals(const ASeatIndex: Integer; 
  const AAllInCountEasy, AAllInCountNormal, AAllInCountHard: Integer);
var
  LSeatAnchor: TPointF;
  LMedalX, LMedalY: Single;
  LMedalRadius: Single;
  LCardSize: TSizeF;
  LMedalColors: array[0..2] of TColor;
  LMedalAcquired: array[0..2] of Boolean;
  I: Integer;
begin
  LSeatAnchor := GetSeatAnchor(ASeatIndex);
  LCardSize := CardSize;
  LMedalRadius := LCardSize.Width * 0.12;
  
  // 메달 색상 및 획득 여부
  LMedalColors[0] := RGB(205, 127, 50);   // 동색
  LMedalColors[1] := RGB(192, 192, 192);  // 은색
  LMedalColors[2] := RGB(255, 215, 0);    // 금색
  
  LMedalAcquired[0] := AAllInCountEasy > 0;
  LMedalAcquired[1] := AAllInCountNormal > 0;
  LMedalAcquired[2] := AAllInCountHard > 0;
  
  // 메달 3개 가로 배치
  for I := 0 to 2 do
  begin
    LMedalX := LSeatAnchor.X + 50 + I * 25;
    LMedalY := LSeatAnchor.Y - 40;
    
    // 메달 배경 원형
    if LMedalAcquired[I] then
    begin
      Canvas.Brush.Color := LMedalColors[I];
    end
    else
    begin
      Canvas.Brush.Color := clGray;  // 미획득: 회색
    end;
    
    Canvas.Brush.Style := bsSolid;
    Canvas.Pen.Color := clBlack;
    Canvas.Pen.Width := 1;
    Canvas.Ellipse(
      Trunc(LMedalX - LMedalRadius),
      Trunc(LMedalY - LMedalRadius),
      Trunc(LMedalX + LMedalRadius),
      Trunc(LMedalY + LMedalRadius)
    );
  end;
end;
```

- [ ] **Step 3: 렌더 루프에서 호출**

자리 렌더 후 메달 그리기:

```pascal
for var I := 0 to FGame.PlayerCount - 1 do
begin
  DrawSeat(I);
  DrawAvatarAt(I);
  
  // 신규: 자리 메달
  with FGame.Player(I) do
  begin
    DrawSeatMedals(I, AllInCountEasy, AllInCountNormal, AllInCountHard);
  end;
end;
```

- [ ] **Step 4: 컴파일 테스트**

```bash
cd delphi && .\build.ps1
```

예상: 컴파일 성공, 자리 옆에 메달 3개 표시

- [ ] **Step 5: 커밋**

```bash
git add delphi/src/Gostop.Board.pas
git commit -m "feat: add seat medal rendering (bronze/silver/gold)"
```

---

## Task 7: 보드에서 팝업 이벤트 연동

**Files:**
- Modify: `delphi/src/Gostop.Board.pas`

**Interfaces:**
- Consumes: `pekAllInBadge` 이벤트 (값 = TBadgeMedalType), `TBadgePopupAnimation`
- Produces: 팝업 애니메이션 매니저 연동

**Steps:**

- [ ] **Step 1: uses 절에 Badge 애니메이션 추가**

```pascal
uses
  // ... 기존 ...
  Gostop.Board.Animation.Badge;
```

- [ ] **Step 2: 턴 완료 후 이벤트 처리 부분 찾기**

Board의 이벤트 처리 루프를 찾습니다 (보통 `AfterAction` 등).

- [ ] **Step 3: pekAllInBadge 이벤트 처리 추가**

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
        var LMedalType := TBadgeMedalType(LEvent.Value);
        var LAnim := TBadgePopupAnimation.Create(LMedalType);
        FAnimationManager.Add(LAnim);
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

Board의 Draw 메서드에서 팝업 렌더를 호출하도록 추가:

```pascal
procedure TGostopBoard.DrawFlyers;  // 또는 기존 렌더 루프
begin
  // ... 기존 렌더 ...
  
  // 팝업 애니메이션 렌더
  for var I := 0 to FAnimationManager.Count - 1 do
  begin
    if FAnimationManager[I] is TBadgePopupAnimation then
    begin
      (FAnimationManager[I] as TBadgePopupAnimation).DrawMedalPopup;
    end;
  end;
end;
```

- [ ] **Step 5: 컴파일 테스트**

```bash
cd delphi && .\build.ps1
```

예상: 컴파일 성공, 팝업 애니메이션 렌더 연동

- [ ] **Step 6: 커밋**

```bash
git add delphi/src/Gostop.Board.pas
git commit -m "feat: wire up pekAllInBadge event to TBadgePopupAnimation with difficulty-based medal type"
```

---

## Task 8: 통합 테스트 및 검증

**Files:**
- Test: 게임 플레이에서 올인 메달 확인

**Steps:**

- [ ] **Step 1: 메인 앱 빌드 및 실행**

```bash
cd delphi && .\build.ps1
cd bin && .\Gostop.exe
```

- [ ] **Step 2: 초급 게임에서 올인 테스트**

1. 난이도를 초급으로 설정
2. 의도적으로 올인 상황 만들기
3. 화면 중앙에 **동메달(🥉)** 팝업이 튀어나오는지 확인
4. 0.8초 동안 애니메이션 재생되는지 확인
5. 자리 옆 메달 중 첫 번째(동메달)가 색상으로 변경되는지 확인

- [ ] **Step 3: 중급 게임에서 올인 테스트**

1. 난이도를 중급으로 설정
2. 올인
3. **은메달(🥈)** 팝업 확인
4. 자리 메달 중 두 번째(은메달)가 색상 변경 확인

- [ ] **Step 4: 고급 게임에서 올인 테스트**

1. 난이도를 고급으로 설정
2. 올인
3. **금메달(🥇)** 팝업 확인
4. 자리 메달 중 세 번째(금메달)가 색상 변경 확인

- [ ] **Step 5: DB 저장 검증**

앱 종료 후 다시 실행:

1. 같은 프로필로 로드
2. 자리 메달이 이전 상태로 유지되는지 확인

- [ ] **Step 6: 다중 플레이어 테스트**

2~4인 게임에서:

1. 여러 플레이어가 각각 올인
2. 각 자리에 독립적 메달이 표시되는지 확인
3. 팝업이 순차적으로 나타나는지 확인

- [ ] **Step 7: 버그 리포팅**

발견된 문제:
- UI 깨짐, 렌더 오류, 색상 혼동 등

해결 후 해당 Task 재실행

- [ ] **Step 8: 최종 커밋**

```bash
git add -A
git commit -m "test: verify difficulty-based medal system end-to-end (bronze/silver/gold popup, seat medals, DB persistence)"
```

---

## 요약

| Task | 완료 | 설명 |
|------|------|------|
| 1 | - [ ] | 메달 타입 열거형 (`TBadgeMedalType`) |
| 2 | - [ ] | 난이도별 올인 카운트 필드 |
| 3 | - [ ] | DB 마이그레이션 (3개 컬럼) |
| 4 | - [ ] | 엔진 난이도별 이벤트 생성 + DB 저장 |
| 5 | - [ ] | 팝업 애니메이션 (메달 색상 기반) |
| 6 | - [ ] | 자리 메달 3개 렌더 |
| 7 | - [ ] | 팝업 이벤트 연동 |
| 8 | - [ ] | 통합 테스트 |

---

끝.
