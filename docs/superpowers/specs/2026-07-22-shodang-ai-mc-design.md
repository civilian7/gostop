# 쇼당 AI 개선 — 몬테카를로 결정 (설계)

작성일: 2026-07-22

## 배경 / 현재 상태

- 쇼당(3인) 흐름은 **보드 소유**(`Gostop.Board.pas`, UI 협상). AI 유닛(`Gostop.Engine.AI.pas`)에 쇼당 로직 없음.
- 세 결정 모두 `Random(100) < 60` 고정 랜덤:
  - 수락/거절: `ResolveShodang(...)` 호출부 2곳(사람이 걸 때 `HumanCallShodang`, 전원 AI `AiCallShodang`), 재생 경로 별도.
- **독박(`TShodang.ApplyDokbak`)은 엔진 `FinalSettlement`가 아니라 `Gostop.Board.Settlement.pas`에서 적용** → AI 롤아웃의 `OutcomeFromEngine`→`FinalSettlement`는 독박 미반영.
- MC 인프라 재사용 가능: `Determinize` → `RunToTerminal`(1-플라이 `GreedyBest` 자기플레이) → `OutcomeFromEngine(engine, self)`(정산 Net).

## 스코프

1. **수락/거절 판단** — 랜덤 → MC 기대 Net.
2. **밀어주기(soPushed) 후 호출자 피드 플레이** — 평범 플레이 → 수락자 승리를 돕는 플레이.

**제외:** 쇼당 걸기 — "걸 수 있냐"(`Detect().Callable`)만 판단하면 되고, 걸면 나가리·밀어주기·계속 어느 쪽도 호출자에 손해 없어 무조건 건다(현행 유지).

## 아키텍처: Option A (자기완결 AI)

- 쇼당 흐름·정산 독박은 보드에 그대로. AI에 결정 로직 신설. MC 독박은 `TShodang.ApplyDokbak` 국소 재사용.
- 보드는 `Random(100)<60`(수락/거절) 2곳을 AI 결정 호출로 교체, 밀어주기 시 호출자 AI에 피드 대상 지정.
- 보드→AI 접근: 보드는 좌석별 `TAiPlayer`를 잡을 수 있어야 함(현 `FAgents: TArray<IPlayerAgent>` + `FAiObjects`). 좌석→`TAiPlayer` 매핑 헬퍼 추가.

## AI 신규 API (`TAiPlayer`)

```pascal
// 밀어주기 대상(수락자) 게임 인덱스. -1이면 평범 플레이.
property FeedTarget: Integer read FFeedTarget write FFeedTarget;

// 쇼당 수락/거절 결정(MC). ASelf=나, ACaller=건 사람, AOther=다른 상대.
function DecideShodangAccept(const AEngine: TTurnEngine;
  const ASelf, ACaller, AOther: Integer): Boolean;
```

### ① 수락/거절 (DecideShodangAccept)

응답자 X는 상대 Y의 선택을 못 봄 → **p=0.5 사전확률**. 각 결정화 세계에서:

- `EV_accept = 0.5·나가리(=0) + 0.5·pushed(X=수락자, 캐일러가 X를 피드, Y 독박)`
- `EV_decline = 0.5·pushed(Y=수락자, 캐일러가 Y를 피드, X 독박) + 0.5·continue(둘 다 거절→캐일러 평범 플레이)`

- 각 분기: 현재 엔진 상태(캐일러가 낼 차례)에서 롤아웃 → **`ShodangOutcome`**(독박 적용 후 X의 Net).
- 세계수 = `SimCount`(하한 두어 저실력도 최소한 판단), 저실력은 노이즈로 흔들림.
- `avg(EV_accept) > avg(EV_decline)` 이면 수락.

### ② 피드 플레이 (FeedTarget ≥ 0)

- `DoPlay`의 MC 목적함수를 `OutcomeFromEngine(engine, self)` → `OutcomeFromEngine(engine, FeedTarget)`로 스왑.
  - 수선택 MC 루프를 `outcome 대상 인덱스`로 파라미터화(gift-avoidance 오버레이는 피드모드에서 끔).
  - 피드는 드물고 중요 → 세계수 `Max(SimCount, 4)` 하한.
- 실전: 보드가 `soPushed` 후 호출자 턴 실행 전 `caller.FeedTarget := 수락자` 설정, 판 종료/턴 넘어가며 해제.

### 롤아웃 내 피드 (accept/decline MC 하위 롤아웃)

- 롤아웃 스코프 필드 `FRollFeedCaller`/`FRollFeedTarget`.
- `RolloutStep`에서 현재 플레이어가 `FRollFeedCaller`면 `FeedGreedyBest`(1-플라이: 수락자 획득가치 − 0.5·캐일러 획득가치 최대화), 그 외 기존 `GreedyBest`.

### 독박 반영 결과 (ShodangOutcome)

```pascal
function ShodangOutcome(const AEngine: TTurnEngine;
  const ASelf, ACaller, AAccepter, ADecliner: Integer): Double;
// Winner<0(나가리) → 0. 아니면 FinalSettlement 후 ApplyDokbak 국소 적용, settle[ASelf].Net 반환.
```

## 보드 변경

- 좌석→`TAiPlayer` 헬퍼(`AiAt(AIndex): TAiPlayer`).
- `HumanCallShodang`/`AiCallShodang`(전원 AI)의 `Random(100)<60` → 해당 AI의 `DecideShodangAccept` 호출.
  - 사람이 상대인 경로(`FShodang.PendAiAccept`)의 AI 결정도 교체.
  - 재생 자동결정 경로(`ShowShodangAutoReplay`)도 동일 교체(결정론 시드 유지).
- `ResolveShodang`에서 `soPushed` 확정 시 호출자 AI `FeedTarget := Accepter`, 게임 종료/새 판에서 해제.

## 결정론

- AI는 LCG 시드 기반 결정론. 새 MC도 같은 `NextRandom`/`NextFloat` 사용 → 재현성 유지.
- 재생 경로에서 랜덤을 AI 결정으로 바꾸면 **기존 쇼당 레코드와 결정이 달라질 수 있음**(레코드의 쇼당 수는 기록된 값을 되먹이므로 재생 자체는 무방, 단 관전 자동결정 연출 결과는 달라질 수 있음). 필요시 쇼당 레코드 재생성.

## 비목표(YAGNI)

- 쇼당 걸기 EV 판단(항상 건다).
- 응답자 Y의 재귀적 모델링(p=0.5 고정).
- 쇼당 상태의 엔진 이관(Option B) — 이번 스코프 아님.
