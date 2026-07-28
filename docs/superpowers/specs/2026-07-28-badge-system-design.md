# 훈장 시스템 설계 (All-In Badge System)

**작성일:** 2026-07-28  
**상태:** 승인됨  
**범위:** 올인 획득 훈장 표시 및 애니메이션

---

## 1. 개요

올인(all-in)하는 순간마다 훈장 배지를 획득하고, 획득 시 팝업 애니메이션으로 축하하며, 게임 중 자리 옆에 누적 횟수를 표시하는 기능입니다.

### 주요 요구사항
- **수집:** 올인 판정 시에만 훈장 획득 (다른 조건 없음)
- **표시:** 게임 중 내 자리 옆 메달 3개 + 획득 순간 팝업 애니메이션
- **보존:** 프로필 DB에 난이도별 올인 횟수 누적 저장
- **단위:** 난이도별 메달
  - 🥉 동메달: 초급 올인 1회 이상
  - 🥈 은메달: 중급 올인 1회 이상
  - 🥇 금메달: 고급 올인 1회 이상

---

## 2. 아키텍처

### 2.1 계층 구조

```
┌──────────────────────────────────────┐
│      Gostop.Board (UI 렌더)           │
│  - 자리 메달 3개 그리기               │
│  - 팝업 애니메이션 관리               │
└──────────────────────────────────────┘
               ↑
          이벤트 구독
               ↓
┌──────────────────────────────────────┐
│   Gostop.Engine.Play (게임 로직)      │
│  - 올인 판정 + 난이도 확인            │
│  - pekAllInBadge 이벤트 생성          │
│    (메달 타입 포함)                   │
│  - DB 난이도별 카운트 증가            │
└──────────────────────────────────────┘
               ↓
          저장/로드
               ↓
┌──────────────────────────────────────┐
│   Profile.pas (데이터 영속성)         │
│  - AllInCount{Easy,Normal,Hard}       │
│  - SQLite 동기화                     │
└──────────────────────────────────────┘
```

### 2.2 컴포넌트 책임

| 컴포넌트 | 책임 |
|---------|------|
| **Engine** | 올인 판정 → 이벤트 생성 → DB 카운트 증가 |
| **Board** | 이벤트 수신 → 팝업 애니메이션 재생 → 자리 배지 렌더 |
| **Profile** | 올인 횟수 저장/로드 |
| **Animation** | 팝업 효과 (크기, 카운트업, 반짝임) |

---

## 3. 데이터 구조

### 3.1 이벤트 타입 (Gostop.Engine.Play.pas)

```pascal
type
  TPlayEventKind = (
    // 기존 이벤트들...
    pekAllInBadge  // 신규: 올인 배지 획득
  );

  TPlayEvent = record
    Kind: TPlayEventKind;
    Player: Integer;      // 올인한 플레이어 인덱스
    Value: Integer;       // 메달 타입 (TBadgeMedalType cast)
    Text: string;         // "초급 올인!" 같은 메시지
  end;
```

### 3.2 메달 타입 (Gostop.Engine.Cards.pas)

```pascal
type
  TBadgeMedalType = (
    bmtBronze,    // 🥉 동메달 (초급 올인)
    bmtSilver,    // 🥈 은메달 (중급 올인)
    bmtGold       // 🥇 금메달 (고급 올인)
  );
```

### 3.3 프로필 필드 (Profile.pas)

```pascal
type
  TPlayerProfile = record
    // 기존 필드들...
    AllInCountEasy: Integer;    // 초급 올인 횟수
    AllInCountNormal: Integer;  // 중급 올인 횟수
    AllInCountHard: Integer;    // 고급 올인 횟수
  end;
```

### 3.4 DB 스키마 변경

**테이블:** `players`  
**신규 컬럼:**
```sql
ALTER TABLE players 
ADD COLUMN all_in_count_easy INTEGER NOT NULL DEFAULT 0,
ADD COLUMN all_in_count_normal INTEGER NOT NULL DEFAULT 0,
ADD COLUMN all_in_count_hard INTEGER NOT NULL DEFAULT 0;
```

---

## 4. 구현 흐름

### 4.1 올인 판정 → 이벤트 발생

**위치:** `Gostop.Engine.Play.pas` 의 올인 처리 로직  
**기존 코드 (예상):**
```pascal
if IsAllIn then
begin
  // 올인 처리
  // 여기에 DB 저장 로직
end;
```

**수정:**
```pascal
if IsAllIn then
begin
  // 난이도별 카운트 증가 (Difficulty enum 사용, 예: edNormal)
  var LMedalType: TBadgeMedalType;
  case FGameDifficulty of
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
  end;
  
  // 난이도별 이벤트 생성 (Value = 메달 타입)
  AddEvent(pekAllInBadge, FState.Current, Integer(LMedalType),
    Format('%s %s 올인!', [APlayer.Name, GetDifficultyName(FGameDifficulty)]));
  
  // DB 저장
  SavePlayerProfile(APlayer);
end;
```

### 4.2 이벤트 → 팝업 애니메이션

**위치:** Board의 턴 처리 루프  
**로직:**
```pascal
for var LEvent in ATurnEvents do
begin
  if LEvent.Kind = pekAllInBadge then
  begin
    var LAnim := TBadgePopupAnimation.Create(LEvent.Value);
    FAnimationManager.Add(LAnim);
  end;
end;
```

### 4.3 자리 배지 렌더

**위치:** Board의 주 렌더 루프 (좌석 렌더 이후)  
**로직:**
```pascal
// 각 플레이어별
var LPlayer := FGame.Player(I);
if LPlayer.AllInCount > 0 then
begin
  var LBadgePos := CalculateBadgePosition(I);  // 자리 옆 계산
  DrawBadge(LBadgePos, LPlayer.AllInCount);    // 배경 + 숫자
end;
```

---

## 5. 애니메이션 명세

### 5.1 팝업 애니메이션 (TBadgePopupAnimation)

**클래스 위치:** `Gostop.Board.Animation.Badge.pas` (신규)  
**상속:** `TBoardAnimation` (기존 패턴 준수)

**속성:**
```pascal
type
  TBadgePopupAnimation = class(TBoardAnimation)
  private
    FNewCount: Integer;           // 목표 숫자 (예: 5)
    FT: Single;                   // 진행도 (0~1)
    FDurationMs: Single;          // 0.8초
    FCenter: TPointF;             // 화면 중앙
  end;
```

**단계별 진행:**
- **0~0.5초:** 배지 팝업
  - 크기: 0 → 1.2 → 1.0 (ease-out cubic)
  - 위치: 중앙에 고정
  - 투명도: 0.3 → 1.0 (부드러운 등장)

- **0.3~0.8초 (겹침):** 숫자 카운트업
  - 이전 횟수 → 새 횟수로 증가
  - 글자 색 흰색 + 테두리
  - 크기는 배지와 함께 동작

- **반짝임 효과:**
  - 0.1~0.3초: 반짝임 파티클 4~6개 분산
  - 배지 주변 360도 방사상 산개

**렌더 좌표:**
```
화면 좌표 중앙에서 약간 상단
예: (화면_중앙_X, 화면_중앙_Y * 0.7)
```

### 5.2 자리 메달 (항상 표시)

**위치:** 해당 플레이어 자리 우측상단  
**개수:** 3개 (동/은/금 메달)  
**디자인:**
- 각각 원형 배지 (메달 색상: 동=주황, 은=흰색, 금=노랑)
- 메달 획득 상태: 획득 시 색상 표시, 미획득 시 회색
- 가로로 나열 (간격 5px)

**좌표 계산:**
```pascal
// 플레이어 자리 앵커 기준, 메달 3개 가로 배치
// 동메달: LBadgeX
// 은메달: LBadgeX + 25
// 금메달: LBadgeX + 50
LBadgeX := LSeatAnchor.X + 50;
LBadgeY := LSeatAnchor.Y - 40;
```

---

## 6. DB 마이그레이션

### 6.1 스키마 추가

**마이그레이션 버전:** (Profile.pas의 DB_VERSION 증가)  
**SQL:**
```sql
ALTER TABLE players ADD COLUMN all_in_count INTEGER NOT NULL DEFAULT 0;
```

### 6.2 로드/저장 로직 (Profile.pas)

**로드:**
```pascal
AllInCountEasy := FQuery.FieldByName('all_in_count_easy').AsInteger;
AllInCountNormal := FQuery.FieldByName('all_in_count_normal').AsInteger;
AllInCountHard := FQuery.FieldByName('all_in_count_hard').AsInteger;
```

**저장:**
```pascal
UpdateQuery.SQL.Text := 
  'UPDATE players SET ' +
  '  all_in_count_easy = :easy, ' +
  '  all_in_count_normal = :normal, ' +
  '  all_in_count_hard = :hard ' +
  'WHERE player_id = :id';
UpdateQuery.ParamByName('easy').AsInteger := AllInCountEasy;
UpdateQuery.ParamByName('normal').AsInteger := AllInCountNormal;
UpdateQuery.ParamByName('hard').AsInteger := AllInCountHard;
```

---

## 7. 이벤트 흐름 (시간축)

```
올인 판정 (엔진)
   ↓
  (즉시) 난이도 확인 (easy/normal/hard)
   ↓
  (즉시) 해당 난이도 DB 카운트 += 1
   ↓
  (즉시) pekAllInBadge 이벤트 생성 (value = 메달타입)
   ↓
턴 애니메이션 단계 진행
   ↓
턴 종료 후 이벤트 수집
   ↓
  (보드) 팝업 애니메이션 큐 등록 (메달 타입 전달)
   ↓
  (다음 프레임) 팝업 재생 (0.8초)
   ├─ 0~0.5초: 해당 메달 아이콘 팝업
   └─ 0.3~0.8초: 메달 색상 강조
   ↓
완료 → 자리 메달 3개 중 해당 색상 변경
```

---

## 8. 사용자 흐름

### 게임 중 올인 시:
1. 플레이어가 올인을 선택
2. 화면 중앙에 **메달 팝업** 튀어나옴 (해당 색상: 동/은/금)
3. 메달 아이콘이 강조되는 애니메이션
4. 0.8초 후 사라짐
5. 자리 메달 중 해당 메달 색상 변경 (회색→색상)

### 게임 중 자리 메달:
- 항상 3개 표시 (동메달, 은메달, 금메달)
- 획득한 메달: 색상 표시 (주황/흰색/노랑)
- 미획득 메달: 회색
- 게임 진행 중 갱신됨
- 게임 재개/프로필 로드 시 이전 상태 유지

---

## 9. 오류 처리

### DB 동기화 실패
- 올인 판정 완료 후 DB 저장 실패 → 로그만 남기고 게임 진행
- 게임 종료 시 다시 저장 시도

### 팝업 애니메이션 겹침
- 같은 턴에 여러 플레이어가 동시 올인 → 팝업 순차 큐 (50ms 간격)

---

## 10. 테스트 시나리오

| 시나리오 | 검증 항목 |
|---------|---------|
| 초급 올인 | 팝업 + 동메달 색상 표시 + DB 저장 |
| 중급 올인 | 팝업 + 은메달 색상 표시 + DB 저장 |
| 고급 올인 | 팝업 + 금메달 색상 표시 + DB 저장 |
| 게임 재개 | 프로필 로드 시 난이도별 카운트 복원 |
| 다중 플레이어 | 각 자리에 독립적 메달 3개 표시 |
| 자리 메달 갱신 | 팝업 후 자리 메달 색상 즉시 반영 |
| 메달 미획득 | 획득하지 않은 메달은 회색으로 표시 |

---

## 11. 향후 확장 (Scope Out)

- 다른 훈장 조건 추가 (광 수집, 연승 등)
- 메달 내 단계 추가 (동메달 1회→5회→10회 같은 세부 진행도)
- 프로필 화면에서 메달별 올인 횟수 상세 조회
- 메달 아이콘 커스터마이징 및 배경음향

---

## 12. 파일 변경 사항 요약

| 파일 | 변경 내용 |
|------|---------|
| `Gostop.Engine.Cards.pas` | TBadgeMedalType 열거형 추가 |
| `Gostop.Engine.Play.pas` | pekAllInBadge 이벤트 추가, 올인 시 난이도별 이벤트 생성 + 난이도별 DB 저장 |
| `Profile.pas` | AllInCount{Easy,Normal,Hard} 필드 추가, DB 마이그레이션 |
| `Gostop.Board.pas` | 자리 메달 3개 렌더 추가, 팝업 애니메이션 큐 연동 |
| `Gostop.Board.Animation.Badge.pas` | 신규 파일 - TBadgePopupAnimation 구현 (메달 색상 기반) |

---

끝.
