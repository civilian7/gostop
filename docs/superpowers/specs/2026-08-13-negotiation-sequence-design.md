# 4인 협상 순차 연출 — 설계

- 작성일: 2026-08-13
- 대상: `delphi/src/engine/Gostop.Board.Controller.Negotiation.pas`(신규), `Gostop.Board.pas`

## 배경

4인은 딜 후 참가·포기를 정한다. 결정 **규칙**은 이미 순차적이다 — 2등이 먼저 정하고, 2등이 참가한 경우에만
3등이 정하며, 둘 다 참가하면 말번이 빠진다(`TFourPlayer.Resolve`).

문제는 **연출**이다. AI 결정이 딜 완료 콜백 한 덩어리 안에서 즉시 끝나 버려, 플레이어 눈에는 딜 직후
결과만 툭 나타난다. 사람이 2·3등일 때만 다이얼로그가 뜬다. 실제 판에서 한 사람씩 돌아가며 "치겠다 /
죽겠다"를 말하는 흐름이 화면에 없다.

## 결정 사항

| 항목 | 결정 |
|------|------|
| 연출 | **자리 스포트라이트 + 말풍선**. 차례인 자리만 밝고 나머지는 어둡게 |
| 순서 | 2등 → 3등 → 말번. 선(1등)은 무조건 참가라 비트 없음 |
| 말번 | 결정권 없음 — 앞 결과에 밀려 참가하거나, 광을 팔거나, 팔 광도 없이 빠진다 |
| 대사 | 공통 문구 + 변형 몇 개를 무작위로. 캐릭터별 대사는 별건 |

## 1. 비트 구성

| 종류 | 언제 | 대사 예 |
|---|---|---|
| `nbkDecide` | 결정권이 있는 좌석(2등, 그리고 2등이 참가했을 때의 3등) | "못 먹어도 고!" / "에잇~ 죽어!" |
| `nbkForcedJoin` | 연사(직전 판에 포기) — 포기 불가 | "연사라 못 죽지, 간다!" |
| `nbkAutoJoin` | 앞자리가 죽어 3등의 결정권이 사라짐 | "앞자리가 죽었네, 난 낀다" |
| `nbkPushedIn` | 말번: 앞에서 누가 죽어 밀려서 참가 | "어어? 나까지 껴?" |
| `nbkSellGwang` | 말번: 둘 다 참가 + 광 보유 | "그럼 난 광 팔고 빠지지" |
| `nbkStepAside` | 말번: 둘 다 참가 + 광 없음 | "팔 것도 없네, 빠진다" |

연사는 지금 배너 한 줄을 던지고 지나가는데, 이 흐름에서는 자기 순서가 왔을 때의 비트로 들어간다.

## 2. `Gostop.Board.Controller.Negotiation.pas` (신규)

순차 진행의 상태 머신만 담는다. `Gostop.Board.pas`는 이미 크고 애니·컨트롤러 분리가 진행 중이라
새 흐름 제어를 보드 안에 더 쌓지 않는다.

- 비트 목록을 미리 만들지 않고 **한 비트씩 진행하며 다음을 결정한다** — 사람 결정이 중간에 끼면
  이후 분기가 달라지기 때문이다.
- 컨트롤러는 AI도, 연사 기록도, 좌석 매핑도 모른다. 필요한 판단은 전부 호스트에게 묻는다.
- 사람 차례에 `AskHuman`을 호출하고 **멈춘다**. 보드가 기존 다이얼로그를 띄우고 결과를
  `HumanDecided(AJoin)`로 돌려주면 재개한다.
- 끝나면 `Done(P2Give, P3Give, P4Sell)`을 호출한다 → 보드가 기존 `ResolveNegotiation`을 그대로 부른다.
  **결정 규칙(`TFourPlayer.Resolve`)은 손대지 않는다.**

```pascal
INegotiationHost = interface
  function  GetGameSpeed: Single;                          // 0 = 일시정지
  function  NegIsHumanSeat(const ALogical: Integer): Boolean;
  function  NegIsForcedJoin(const ALogical: Integer): Boolean;   // 연사
  function  NegAiGivesUp(const ALogical: Integer): Boolean;
  function  NegMalbeonHasGwang: Boolean;
  procedure NegSpotlight(const ALogical: Integer);         // -1 = 해제
  procedure NegSpeak(const ALogical: Integer; const AText: string);
  procedure NegAskHuman(const ALogical: Integer);
  procedure NegDone(const AP2Give, AP3Give, AP4Sell: Boolean);
  procedure NegRepaint;
end;
```

타이밍은 33ms 틱에 `GetGameSpeed`를 곱해 누적한다(속도 배율·일시정지가 그대로 반영된다).
좌석당 뜸들이기 500ms + 말풍선 유지 700ms. 사람 차례는 시간 제한 없이 대기한다.

## 3. 보드 쪽 변경

- `StartNegotiationDeal`의 딜 완료 콜백에 있던 결정 로직 덩어리를 `FNegFlow.Start`로 대체한다.
- `INegotiationHost`를 보드가 구현한다(이미 `IGostopBoard`·`IAnimationHost`를 구현하는 것과 같은 방식).
- `NegotiationDecide(AJoin)`는 결과를 직접 계산하지 않고 `FNegFlow.HumanDecided(AJoin)`로 넘긴다.
- **렌더**: 순차 진행 중에는 `FNegotiating`을 켜 둔다. `DrawNegotiation`이 이미 4자리 영역을 그리므로,
  거기에 플레이어 패널(아바타)과 스포트라이트 딤을 얹는다. 스포트라이트 좌석은 컨트롤러가 논리 좌석으로
  노출하고 보드가 `SeatPosOfLogical`로 물리 좌석에 매핑해 그린다.
- 말풍선은 아바타 액터(`ShowSpeech`)를 그대로 쓰되, **말풍선 옵션(`FConfig.Speech`)과 무관하게 표시한다** —
  이 대사는 잡담이 아니라 지금 무슨 일이 일어나는지를 알리는 게임 정보다. 그래서 `ForceSpeech`(옵션 게이트가
  있는 경로) 대신 액터를 직접 호출한다.

**주의**: 4인 협상 시점에는 `FGame`이 아직 nil이고 바닥은 `FTable4`에 있다. 이 단계에서 `FGame`/`RState`를
건드리면 AV가 난다. `DrawPlayerPanel`은 `FGame = nil`을 이미 방어하고 있어 그대로 쓸 수 있다.

## 4. 검증

컨트롤러는 UI 없이 검증한다 — 가짜 호스트를 물려 네 분기(2등 포기 / 3등 포기 / 둘 다 참가+광 있음 /
둘 다 참가+광 없음)와 연사 케이스에서 **비트 순서**와 최종 `(P2Give, P3Give, P4Sell)`이 기대대로 나오는지
확인한다. 사람 차례가 낀 경우도 `AskHuman` → `HumanDecided` 왕복으로 검사한다.

화면 확인은 4인 게임을 직접 시작해야 한다 — 시드 모드(`--scenario`)는 협상 분기가 별도 경로라 2·3인만
지원한다. 4인까지 넓히는 건 별건.

## 범위 밖

- 캐릭터별 협상 대사(`docs/game-feel-audit.md`의 미해결 항목) — 이번엔 공통 문구 + 변형으로 두고,
  나중에 이 상수 배열을 캐릭터 조회로 바꾸면 된다.
- 광팔기 결정 화면(사람이 말번일 때) — 기존 경로 그대로 둔다.
