# 훈장 시스템 설계 (All-In Badge System)

**작성일:** 2026-07-28  
**상태:** 승인됨  
**범위:** 올인 획득 훈장 표시 및 애니메이션

---

## 1. 개요

올인(all-in)하는 순간마다 훈장 배지를 획득하고, 획득 시 팝업 애니메이션으로 축하하며, 게임 중 자리 옆에 누적 횟수를 표시하는 기능입니다.

### 주요 요구사항
- **수집:** 올인 판정 시에만 훈장 획득 (다른 조건 없음)
- **표시:** 게임 중 내 자리 옆 배지 + 획득 순간 팝업 애니메이션
- **보존:** 프로필 DB에 올인 횟수 누적 저장
- **단위:** 올인 횟수를 숫자로 표현 (×1, ×2, ... ×N)

---

## 2. 아키텍처

### 2.1 계층 구조

```
┌─────────────────────────────────────┐
│      Gostop.Board (UI 렌더)          │
│  - 자리 배지 그리기                  │
│  - 팝업 애니메이션 관리              │
└─────────────────────────────────────┘
              ↑
         이벤트 구독
              ↓
┌─────────────────────────────────────┐
│   Gostop.Engine.Play (게임 로직)     │
│  - 올인 판정                        │
│  - pekAllInBadge 이벤트 생성        │
│  - DB 카운트 증가                   │
└─────────────────────────────────────┘
              ↓
         저장/로드
              ↓
┌─────────────────────────────────────┐
│   Profile.pas (데이터 영속성)        │
│  - AllInCount 필드                  │
│  - SQLite 동기화                    │
└─────────────────────────────────────┘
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
    Value: Integer;       // 새 올인 횟수 (카운트업 용도)
    Text: string;         // "올인!" 같은 메시지
  end;
```

### 3.2 프로필 필드 (Profile.pas)

```pascal
type
  TPlayerProfile = record
    // 기존 필드들...
    AllInCount: Integer;  // 올인 획득 횟수 (누적)
  end;
```

### 3.3 DB 스키마 변경

**테이블:** `players`  
**신규 컬럼:**
```sql
ALTER TABLE players ADD COLUMN all_in_count INTEGER DEFAULT 0;
```

---

## 4. 구현 흐름

### 4.1 올인 판정 → 이벤트 발생

**위치:** `Gostop.Engine.Play.pas` 의 올인 처리 로직  
**기존 코드 (예상):**
```pascal
if IsAllIn then
begin
  APlayer.AllInCount := APlayer.AllInCount + 1;
  // 여기에 DB 저장 로직
end;
```

**수정:**
```pascal
if IsAllIn then
begin
  APlayer.AllInCount := APlayer.AllInCount + 1;
  AddEvent(pekAllInBadge, FState.Current, APlayer.AllInCount,
    Format('%s 올인!', [APlayer.Name]));
  // DB 저장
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

### 5.2 자리 배지 (항상 표시)

**위치:** 해당 플레이어 자리 우측상단  
**크기:** 카드 크기의 약 1/4  
**디자인:**
- 원형 또는 육각형 배경 (고스톱 테마색)
- 중앙에 숫자 표시
- 미니 반짝임 1~2개 고정

**좌표 계산:**
```pascal
// 플레이어 자리 앵커 기준
LBadgeX := LSeatAnchor.X + 60;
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
AllInCount := FQuery.FieldByName('all_in_count').AsInteger;
```

**저장:**
```pascal
UpdateQuery.SQL.Text := 
  'UPDATE players SET all_in_count = :count WHERE player_id = :id';
UpdateQuery.ParamByName('count').AsInteger := AllInCount;
```

---

## 7. 이벤트 흐름 (시간축)

```
올인 판정 (엔진)
   ↓
  (즉시) DB 카운트 += 1
   ↓
  (즉시) pekAllInBadge 이벤트 생성 (value = 새 횟수)
   ↓
턴 애니메이션 단계 진행
   ↓
턴 종료 후 이벤트 수집
   ↓
  (보드) 팝업 애니메이션 큐 등록
   ↓
  (다음 프레임) 팝업 재생 (0.8초)
   ├─ 0~0.5초: 배지 팝업
   └─ 0.3~0.8초: 숫자 카운트업
   ↓
완료 → 자리 배지에 새 숫자 반영
```

---

## 8. 사용자 흐름

### 게임 중 올인 시:
1. 플레이어가 올인을 선택
2. 화면 중앙에 **팝업 배지** 튀어나옴 (크기+반짝임)
3. 숫자가 증가하는 애니메이션 (카운트업)
4. 0.8초 후 사라짐
5. 자리 배지에 새 숫자 반영 (이미 표시되고 있던 것 갱신)

### 게임 중 자리 배지:
- 항상 보임
- 게임 진행 중 갱신됨
- 게임 재개/프로필 로드 시 이전 값 유지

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
| 올인 1회 | 팝업 표시 + 숫자 "1" + DB 저장 |
| 올인 N회 | 카운트업 애니메이션 (1→N) |
| 게임 재개 | 프로필 로드 시 올인 카운트 복원 |
| 다중 플레이어 | 각 자리에 독립적 배지 표시 |
| 자리 배지 갱신 | 팝업 후 자리 배지 숫자 즉시 반영 |

---

## 11. 향후 확장 (Scope Out)

- 다른 훈장 조건 추가 (광 수집, 연승 등)
- 훈장 등급제 (동메달 @ 1회, 은메달 @ 5회, 금메달 @ 10회)
- 프로필 화면 훈장 전시
- 훈장 아이콘 커스터마이징

---

## 12. 파일 변경 사항 요약

| 파일 | 변경 내용 |
|------|---------|
| `Gostop.Engine.Play.pas` | pekAllInBadge 이벤트 추가, 올인 시 이벤트 생성 |
| `Profile.pas` | AllInCount 필드 추가, DB 마이그레이션 |
| `Gostop.Board.pas` | 자리 배지 렌더 추가, 팝업 애니메이션 큐 연동 |
| `Gostop.Board.Animation.Badge.pas` | 신규 파일 - TBadgePopupAnimation 구현 |

---

끝.
