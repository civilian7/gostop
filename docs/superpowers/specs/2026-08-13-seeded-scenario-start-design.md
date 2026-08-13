# 시드·시나리오 지정 게임 시작 — 설계

- 작성일: 2026-08-13
- 대상: `delphi/src/engine/Gostop.Engine.Scenario.pas`(신규), `Gostop.Board.pas`, `Main.pas`

## 배경

특정 상황(폭탄·총통·보너스 등)을 UI에서 확인하려면 지금은 그 상황이 우연히 나올 때까지 계속 새 판을
돌려야 한다. 기존 리플레이(`--replay`)는 기록된 수를 되먹이는 **관전 재생**이라 직접 플레이할 수 없다.

딜을 결정하는 것은 **덱 순서 · 기리(커팅) · 선(先)** 셋뿐이다. 운(`PlayerLuck`)은 뒤집기에만 작용하고
딜에는 개입하지 않는다(`TDealer.LuckReassign`은 선언만 있고 호출부가 없는 죽은 코드다 — 별건).
따라서 이 셋을 고정하면 시드 하나로 딜이 완전히 재현된다.

## 결정 사항

| 항목 | 결정 |
|------|------|
| 보장 범위 | **딜 시점에 확정되는 조건만**. 뻑·따닥·쪽처럼 진행에 따라 갈리는 건 리플레이의 영역 |
| 조작 | `--seed <N>`(재현) / `--scenario <키>`(조건 만족 시드 자동 탐색) |
| 빌드 | 일반 exe에 포함(별도 SIMULATOR 빌드 아님). `--help` 미노출 숨김 인자 |
| 인자 없을 때 | 지금과 100% 동일(`ShuffleSecure` + 기리 + 선뽑기) |

## 1. `Gostop.Engine.Scenario.pas` (신규)

시드 탐색을 UI와 분리된 순수 로직으로 담는다. 보드는 이미 큰 유닛이라 탐색을 넣지 않는다.

```pascal
TScenarioKind = (
  sckNone,
  sckBomb,        // 손패 같은 월 3장 + 바닥에 그 월
  sckShake,       // 손패 같은 월 3장
  sckChongtong,   // 손패 같은 월 4장
  sckBonus,       // 손패에 보너스패
  sckBbeok        // 바닥에 같은 월 3장(첫뻑)
);

TScenarioFinder = record
  class function Parse(const AText: string; out AKind: TScenarioKind): Boolean; static;
  class function Matches(const ATable: TTableState; const AKind: TScenarioKind;
    const ASeatIndex: Integer): Boolean; static;
  class function FindSeed(const AKind: TScenarioKind; const AOptions: TDeckOptions;
    const APlayerCount, ASeonIndex, ASeatIndex: Integer;
    const AStartSeed: Cardinal; const AMaxTries: Integer; out ASeed: Cardinal): Boolean; static;
end;
```

`FindSeed`는 시드마다 `TDeck.Shuffle(seed)` → `TDealer.Deal` 만 수행하고 `Matches`로 판정한다.
플레이를 돌리지 않으므로 수천 시드를 순식간에 훑는다. 못 찾으면 False(호출측이 일반 시작으로 폴백).

## 2. 보드 — 시드 주입 훅

- 필드: `FSeedMode: Boolean`, `FSeedValue: Cardinal`
- `NewGame`의 새 매치 분기에서, 리플레이가 쓰는 것과 같은 자리에 시드 분기를 나란히 둔다:
  선뽑기를 건너뛰고 선을 사람(`spBottom`)으로 고정한 뒤 `ProceedAfterSeon`으로 직행한다.
- 딜 경로에서 `ShuffleSecure` + `RequestGiri` 대신 `Shuffle(FSeedValue)` 후 곧바로 딜한다
  (기리가 끼면 시드만으로 딜이 정해지지 않는다).
- `RandSeed := FSeedValue`를 함께 걸어 운 굴림까지 재현한다.
- 공개 진입점:

```pascal
/// <summary>지정 시드로 딜을 고정해 새 판을 시작합니다(기리·선뽑기 생략, 선은 사람).</summary>
procedure StartSeededGame(const APlayerCount, AiSkill: Integer; const ASeed: Cardinal);
/// <summary>조건을 만족하는 시드를 찾아 그 판으로 시작합니다. 못 찾으면 False.</summary>
function StartScenarioGame(const APlayerCount, AiSkill: Integer; const AKind: TScenarioKind): Boolean;
/// <summary>이번 판을 시작한 시드(시드 모드가 아니면 0).</summary>
property SeedValue: Cardinal read FSeedValue;
```

## 3. `Main.pas` — 인자 파싱과 시드 표시

`--seed <N>` / `--scenario <키>`를 읽어 해당 진입점을 호출한다. 사용된 시드는 **폼 타이틀**에
`고스톱 — seed 12345`로 표시한다. 상태줄(`FStatus`)은 매 턴 덮어써서 부적합하다.
그래야 `--scenario bomb`으로 만난 판을 나중에 `--seed 12345`로 다시 부를 수 있다.

인원수·난이도는 저장된 설정을 따르고, 시나리오를 못 찾으면 타이틀 화면으로 남긴다.

## 4. 검증

- 헤드리스 스크래치로 `FindSeed`가 각 키에 대해 시드를 찾고, 찾은 시드로 다시 딜하면
  같은 손패·바닥이 나오는지(재현성) 확인한다.
- `--scenario bomb`으로 앱을 띄워 사람 손패에 같은 월 3장이 실제로 들어오는지 본다.

## 범위 밖

- 진행이 필요한 상황(뻑·따닥·쪽·고박) — 기존 리플레이 담당
- 4인(협상) 시드 고정 — 협상 분기가 별도 경로라 2/3인부터 지원한다
