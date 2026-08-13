# 카드빚(폭탄) 뒤집기만 — 설계

- 작성일: 2026-08-13
- 대상: `delphi/src/engine/Gostop.Engine.Play.pas`, `Gostop.Board.pas`, `Gostop.Engine.AI.pas`

## 배경

폭탄을 치면 한 턴에 손패 3장을 내므로 일반 턴(1장) 대비 2장의 **카드빚**(`CardDebt`)이 생긴다.
카드빚은 이후 턴에서 "손패를 내지 않고 뒷패만 뒤집는" 것으로 갚는다.

엔진은 이 규칙을 이미 정확히 구현하고 있다.

```pascal
// Gostop.Engine.Play.pas
function TTurnEngine.CanFlipOnly: Boolean;
begin
  Result := (FState.Phase = gpPlaying) and (FState.CurrentPlayer.CardDebt > 0) and (FState.Stock.Count > 0);
end;
```

손패 장수 조건이 없다 — 카드빚이 남아 있으면 손패가 있어도 뒤집기만 하는 것이 합법이다.

**문제는 UI다.** 보드는 `Hand.Count = 0`일 때만 자동으로 `FlipOnly`를 호출하고(`Gostop.Board.pas:2606`),
사람이 "이번 턴은 안 내고 뒤집겠다"고 지시할 수단이 없다. 그래서 손패가 남아 있으면 무조건 손패를 내야 한다.

## 결정 사항

| 항목 | 결정 |
|------|------|
| 발동 조건 | 카드빚이 있으면 **언제든**(손패 유무 무관) |
| 사람 조작 | **뒷패 더미 클릭** |
| AI | 후보 수(`amkFlipOnly`)에 추가 — 발동 빈도·승률 프로브로 검증 |
| 강제 스톱 버그 | 같은 변경에 포함 |

## 1. 엔진 — `CanAct` 공개

규칙 로직 변경 없음. 보드가 "이 플레이어가 더 둘 게 남았는가"를 물을 수 있도록
`CanAct(const APlayerIndex: Integer): Boolean`를 private → public 으로 올린다.
`HasMoreToPlay`(손패 > 0 또는 카드빚 > 0 & 뒷패 > 0)는 private 유지.

## 2. 사람 조작 — 뒷패 더미 클릭

- `FStockRect: TRectF` 필드 추가. `DrawCenter`의 뒷패 그리기에서 겹친 층 전체를 감싸는 bounds 를 저장하고,
  뒷패가 0장이면 빈 rect 로 초기화한다(스테일 rect 클릭 방지).
- `FHoverStock: Boolean` — `MouseMove`에서 갱신. **뒤집기만이 가능한 순간에만** True.
- 렌더: `FHoverStock`이면 뒷패 맨 위 장에 금색 테두리 + 밝기 상승. 카드빚이 없으면 뒷패는 반응 없음
  (전역 규칙: 모든 클릭 대상은 호버·눌림 상태 효과를 가진다).
- `MouseDown`: 사람 차례 · `gpPlaying` · `FEngine.CanFlipOnly` · `FStockRect` 히트 → `HumanFlipOnly`.
  기존 애니메이션 가드(`FTurnAnim`/`FDealing`/…) 아래, 손패 히트 테스트 앞에 둔다.
- 상태 문구: `내 차례 — 낼 패를 클릭 (뒷패를 눌러 카드빚 N장 갚기)`.
- 사운드: `ui_click`.

## 3. `HumanFlipOnly` 헬퍼

`PlayChosen`과 같은 형태의 사람 액션 단일 진입점.

```pascal
procedure TGostopBoard.HumanFlipOnly;
begin
  FChoice.FloorActive := False;
  FHoverHand := -1;
  FTurnEvents.Clear;
  FEngine.FlipChoiceEnabled := True;   // 사람 차례 → 뒤집기 선택 허용
  var LBefore := FGame.Clone;
  FAwaitingGoStop := FEngine.FlipOnly;
  StartTurnAnimation(LBefore,
    procedure
    begin
      if FGame.Phase = gpAwaitingFlipChoice then
      begin
        EnterFlipChoice;
      end
      else
      begin
        AutoStopIfLastCard;
        AfterAction;
      end;
    end);
end;
```

`AfterAction`의 손패 0장 자동 분기도 이 헬퍼를 호출하도록 통일한다.

**함께 해소되는 결함**: 기존 자동 분기는 `FlipChoiceEnabled`를 세우지 않고 `gpAwaitingFlipChoice`도
처리하지 않았다. 직전 AI 턴이 남긴 `False`가 그대로 적용돼, 자동 뒤집기로 바닥 2장(서로 다른 종류)이
걸려도 사람이 가져갈 패를 고르지 못했다.

## 4. 강제 스톱 버그

```pascal
// 현재 — 카드빚이 남아 더 뒤집을 수 있는데도 강제 스톱
if FAwaitingGoStop and (FHumanIndex >= 0) and (FGame.Player(FHumanIndex).Hand.Count = 0) then
```

`Hand.Count = 0` → `not FEngine.CanAct(FHumanIndex)`로 교체한다. 카드빚이 남았으면 마지막 장이 아니므로
고/스톱을 정상적으로 묻는다. 엔진 `ScoreAndFinish`(`HasMoreToPlay` 기준) 및 `docs/game-rules.md:127`
("폭탄으로 생긴 카드빚이 남아 뒤집기를 더 해야 하면 아직 마지막 장이 아니다")과 기준이 일치한다.

## 5. AI 대칭성

`amkFlipOnly`는 `TAiMoveKind`와 `ExecuteMove`에 이미 있고 `GenerateMoves`가 내보내지 않을 뿐이다.

- `GenerateMoves`: `AEngine.CanFlipOnly`이면 `amkFlipOnly` 후보를 1개 추가.
- 1-플라이 평가값: 상수로 시작한다. 먹는 수는 이보다 높고 그냥 버리는 수는 낮게 나오는 지점을 잡는 것이 목표.
- 손패 0장일 때의 기존 강제 분기(`DoPlay`)는 그대로 둔다 — 후보가 그것뿐이므로 결과가 같다.

### 검증 결과 (완료)

스크래치 `FlipOnlyProbe.dpr`(커밋하지 않음)로 2인·실력100·P0만 켬·같은 딜 A/B를 12,000판 × 시드 3세트
= 36,000판 측정했다. 상세는 `docs/balance.md` 11절.

- 발동: 판당 0.085회로 세 세트 모두 안정 — 죽은 로직 아님
- 승률: +0.17%p(평균), 순손익 차이는 시드마다 부호가 뒤집힘(-0.59 / +0.78 / +0.19) → **중립**
- `FLIP_ONLY_VALUE`는 (0, 3] 구간에서 결과가 완전히 동일 — 민감한 노브가 아니다. 채택값 1.5

## 범위 밖

- 카드빚 표시 UI(내 아바타 옆 배지 등) — 상태 문구로 충분한지 먼저 본다.
- 흔들기 카드빚 등 다른 빚 개념 — 존재하지 않는다.
