unit Gostop.Board.Controller.Negotiation;

// 4인 협상(참가·포기)을 한 자리씩 순서대로 보여주는 진행 컨트롤러.
//
// 결정 '규칙'은 엔진(TFourPlayer.Resolve)이 이미 순차적이다 — 2등이 먼저 정하고, 2등이 참가한 경우에만
// 3등이 정하며, 둘 다 참가하면 말번이 빠진다. 여기서 담당하는 건 그 순서를 '눈에 보이게' 하는 것뿐이다:
// 차례인 자리에 스포트라이트를 주고, 그 자리가 뭐라고 말했는지 보여준 뒤 다음 자리로 넘긴다.
//
// 비트 목록을 미리 만들지 않고 한 비트씩 진행하며 다음을 정한다 — 사람 결정이 중간에 끼면 이후 분기가
// 달라지기 때문이다. AI 판단·연사 기록·좌석 매핑은 전부 호스트에게 묻는다(이 유닛은 보드를 모른다).
//
// 일시정지는 호스트 GetGameSpeed=0 규약(다른 컨트롤러와 동일).

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  FMX.Types;
{$ENDREGION}

type
  /// <summary>협상 진행 중 한 자리에서 일어나는 일의 종류.</summary>
  TNegBeatKind = (
    nbkDecide,       // 결정권이 있어 직접 고른다(참가 또는 포기)
    nbkForcedJoin,   // 연사 — 직전 판에 포기해서 이번엔 못 죽는다
    nbkAutoJoin,     // 앞자리가 죽어 결정권이 사라졌다(자동 참가)
    nbkPushedIn,     // 말번: 앞에서 누가 죽어 밀려서 참가한다
    nbkSellGwang,    // 말번: 앞이 다 참가해 빠지며, 광을 판다
    nbkStepAside     // 말번: 앞이 다 참가해 빠지며, 팔 광이 없다
  );

  /// <summary>
  ///   협상 순차 진행이 보드에 요구하는 것들. 이 컨트롤러는 AI·연사 기록·좌석 매핑을 모르므로
  ///   판단이 필요할 때마다 호스트에게 묻고, 화면 반영도 호스트에 맡긴다.
  ///   좌석은 모두 <b>논리 좌석</b>(0=선, 1=2등, 2=3등, 3=말번)이다.
  /// </summary>
  INegotiationHost = interface
    ['{6F2C9A31-4B7D-4E58-9C10-2D3E4F5A6B7C}']
    /// <summary>연출 속도 배율. 0이면 일시정지(진행이 멈춘다).</summary>
    function  GetGameSpeed: Single;
    /// <summary>이 자리가 사람인가(관전이면 전 좌석 False).</summary>
    function  NegIsHumanSeat(const ALogical: Integer): Boolean;
    /// <summary>연사(직전 판 포기)라 이번 판엔 포기할 수 없는 자리인가.</summary>
    function  NegIsForcedJoin(const ALogical: Integer): Boolean;
    /// <summary>이 AI 자리가 포기하는가.</summary>
    function  NegAiGivesUp(const ALogical: Integer): Boolean;
    /// <summary>말번이 팔 수 있는 광을 들고 있는가(없으면 그냥 빠진다).</summary>
    function  NegMalbeonHasGwang: Boolean;
    /// <summary>지금 차례인 자리를 강조한다. -1이면 강조 해제.</summary>
    procedure NegSpotlight(const ALogical: Integer);
    /// <summary>그 자리 아바타가 한마디 하게 한다(말풍선). AKind 는 지금 일어난 일의 종류다.</summary>
    procedure NegSpeak(const ALogical: Integer; const AKind: TNegBeatKind; const AText: string);
    /// <summary>사람 차례 — 참가·포기 다이얼로그를 띄운다. 결과는 HumanDecided 로 돌아온다.</summary>
    procedure NegAskHuman(const ALogical: Integer);
    /// <summary>순서가 다 끝났다. 보드가 이 결과로 기존 협상 확정(ResolveNegotiation)을 잇는다.</summary>
    procedure NegDone(const AP2Give, AP3Give, AP4Sell: Boolean);
    /// <summary>다시 그리기를 요청한다.</summary>
    procedure NegRepaint;
  end;

  /// <summary>
  ///   협상 순차 진행 상태 머신. <see cref="Start"/>로 시작해 2등 → 3등 → 말번 순으로 한 자리씩
  ///   진행하고, 끝나면 호스트의 <c>NegDone</c>을 1회 호출한다. 사람 차례에서는 스스로 멈춰
  ///   <see cref="HumanDecided"/>를 기다린다.
  /// </summary>
  TNegotiationFlow = class
  strict private
  const
    TICK_MS = 33;        // 틱 간격(속도 배율은 누적할 때 곱한다)
    THINK_MS = 500;      // 말하기 전 뜸들이는 시간
    HOLD_MS = 700;       // 말풍선을 보여주는 시간
  var
    FHost: INegotiationHost;
    FTimer: TTimer;
    FActive: Boolean;
    FWaitingHuman: Boolean;   // 사람 응답 대기 중(타이머는 돌지만 진행하지 않는다)
    FSpeaking: Boolean;       // False=뜸들이는 중, True=말풍선 표시 중
    FElapsed: Single;         // 현재 단계 경과(ms, 속도 배율 반영)
    FLogical: Integer;        // 지금 진행 중인 논리 좌석(1=2등, 2=3등, 3=말번)
    FPendingText: string;     // 뜸들이기가 끝나면 말할 대사
    FPendingKind: TNegBeatKind;   // 그때 알릴 비트 종류

    FP2Give: Boolean;
    FP3Give: Boolean;
    FP4Sell: Boolean;

    procedure Advance;
    procedure BeginSpeak(const AKind: TNegBeatKind; const AText: string);
    procedure EnterSeat(const ALogical: Integer);
    procedure Finish;
    function  PickLine(const ALines: array of string): string;
    procedure ResolveSeat2;
    procedure ResolveSeat3;
    procedure ResolveSeat4;
    procedure TimerTick(Sender: TObject);
  public
    constructor Create(const AHost: INegotiationHost);
    destructor Destroy; override;

    /// <summary>사람이 참가(True)·포기(False)를 골랐다. 대기 중이 아니면 무시한다.</summary>
    procedure HumanDecided(const AJoin: Boolean);
    /// <summary>연출 없이 조용히 끈다(판 정리 — NegDone 은 호출되지 않는다).</summary>
    procedure Reset;
    /// <summary>2등부터 순서를 시작한다.</summary>
    procedure Start;
    /// <summary>
    ///   경과 시간만큼 진행한다(ms, 속도 배율이 이미 곱해진 값). 평소엔 내부 타이머가 부르지만,
    ///   테스트는 타이머 없이 이걸 직접 불러 시간을 전진시킨다.
    /// </summary>
    procedure Tick(const ADeltaMs: Single);

    /// <summary>진행 중인가(렌더·입력 게이팅용).</summary>
    property Active: Boolean read FActive;
    /// <summary>지금 강조 중인 논리 좌석(-1=없음).</summary>
    property CurrentSeat: Integer read FLogical;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

const
  // 공통 문구 + 변형. 매번 똑같은 말이 나오지 않게 무작위로 하나 고른다.
  // 캐릭터별 전용 대사는 별건(docs/game-feel-audit.md) — 그때 이 표를 캐릭터 조회로 바꾸면 된다.
  JOIN_LINES: array [0 .. 3] of string = (
    '못 먹어도 고!',
    '쳐야지, 당연히!',
    '한번 가보자고~',
    '이 패로 왜 죽어?'
  );
  FOLD_LINES: array [0 .. 3] of string = (
    '에잇~ 죽어!',
    '난 빠질래...',
    '이건 못 치겠다',
    '오늘은 여기까지'
  );
  FORCED_LINES: array [0 .. 2] of string = (
    '연사라 못 죽지, 간다!',
    '지난 판에 죽었으니 별수 없네',
    '억지로라도 쳐야지'
  );
  AUTO_JOIN_LINES: array [0 .. 2] of string = (
    '앞자리가 죽었네, 난 낀다',
    '어차피 자동 참가지',
    '자리 났으니 들어가야지'
  );
  PUSHED_IN_LINES: array [0 .. 2] of string = (
    '어어? 나까지 껴?',
    '빠지려 했는데 밀려 들어왔네',
    '얼떨결에 치게 생겼다'
  );
  SELL_LINES: array [0 .. 2] of string = (
    '그럼 난 광 팔고 빠지지',
    '광값이나 챙기자',
    '자리 비켜주고 광값 받는다'
  );
  ASIDE_LINES: array [0 .. 2] of string = (
    '팔 것도 없네, 빠진다',
    '광도 없이 그냥 빠지네',
    '구경이나 해야겠다'
  );

{$REGION 'TNegotiationFlow'}
constructor TNegotiationFlow.Create(const AHost: INegotiationHost);
begin
  inherited Create;
  FHost := AHost;
  FLogical := -1;
  FTimer := TTimer.Create(nil);
  FTimer.Interval := TICK_MS;
  FTimer.Enabled := False;
  FTimer.OnTimer := TimerTick;
end;

destructor TNegotiationFlow.Destroy;
begin
  FTimer.Free;
  inherited Destroy;
end;

// 현재 자리의 표시가 끝났다 — 다음 자리로 넘어가거나, 말번까지 끝났으면 마무리한다
procedure TNegotiationFlow.Advance;
begin
  if FLogical >= 3 then
  begin
    Finish;
    Exit;
  end;

  EnterSeat(FLogical + 1);
end;

procedure TNegotiationFlow.BeginSpeak(const AKind: TNegBeatKind; const AText: string);
begin
  FPendingKind := AKind;
  FPendingText := AText;
  FSpeaking := False;
  FElapsed := 0;
end;

procedure TNegotiationFlow.EnterSeat(const ALogical: Integer);
begin
  FLogical := ALogical;
  FWaitingHuman := False;
  FHost.NegSpotlight(ALogical);
  FHost.NegRepaint;

  case ALogical of
    1:
      begin
        ResolveSeat2;
      end;
    2:
      begin
        ResolveSeat3;
      end;
  else
    begin
      ResolveSeat4;
    end;
  end;
end;

procedure TNegotiationFlow.Finish;
begin
  FTimer.Enabled := False;
  if not FActive then
  begin
    Exit;   // 멱등 — 정리 중 중복 호출 방지
  end;

  FActive := False;
  FLogical := -1;
  FHost.NegSpotlight(-1);
  FHost.NegDone(FP2Give, FP3Give, FP4Sell);
end;

procedure TNegotiationFlow.HumanDecided(const AJoin: Boolean);
begin
  if not (FActive and FWaitingHuman) then
  begin
    Exit;
  end;

  FWaitingHuman := False;
  if FLogical = 1 then
  begin
    FP2Give := not AJoin;
  end
  else
  begin
    FP3Give := not AJoin;
  end;

  // 사람은 이미 고민을 마친 뒤라 뜸들이기 없이 바로 말한다
  FPendingText := '';
  FSpeaking := True;
  FElapsed := 0;
  if AJoin then
  begin
    FHost.NegSpeak(FLogical, nbkDecide, PickLine(JOIN_LINES));
  end
  else
  begin
    FHost.NegSpeak(FLogical, nbkDecide, PickLine(FOLD_LINES));
  end;

  FHost.NegRepaint;
end;

function TNegotiationFlow.PickLine(const ALines: array of string): string;
begin
  Result := ALines[Random(Length(ALines))];
end;

procedure TNegotiationFlow.Reset;
begin
  FTimer.Enabled := False;
  FActive := False;
  FWaitingHuman := False;
  FLogical := -1;
end;

// 2등: 결정권이 있다. 연사면 포기 불가, 사람이면 다이얼로그, AI면 즉시 판단.
procedure TNegotiationFlow.ResolveSeat2;
begin
  if FHost.NegIsForcedJoin(1) then
  begin
    FP2Give := False;
    BeginSpeak(nbkForcedJoin, PickLine(FORCED_LINES));
    Exit;
  end;

  if FHost.NegIsHumanSeat(1) then
  begin
    FWaitingHuman := True;
    FHost.NegAskHuman(1);
    Exit;
  end;

  FP2Give := FHost.NegAiGivesUp(1);
  if FP2Give then
  begin
    BeginSpeak(nbkDecide, PickLine(FOLD_LINES));
  end
  else
  begin
    BeginSpeak(nbkDecide, PickLine(JOIN_LINES));
  end;
end;

// 3등: 2등이 죽었으면 결정권이 없다(자동 참가). 살아 있으면 2등과 같은 방식으로 정한다.
procedure TNegotiationFlow.ResolveSeat3;
begin
  if FP2Give then
  begin
    FP3Give := False;
    BeginSpeak(nbkAutoJoin, PickLine(AUTO_JOIN_LINES));
    Exit;
  end;

  if FHost.NegIsForcedJoin(2) then
  begin
    FP3Give := False;
    BeginSpeak(nbkForcedJoin, PickLine(FORCED_LINES));
    Exit;
  end;

  if FHost.NegIsHumanSeat(2) then
  begin
    FWaitingHuman := True;
    FHost.NegAskHuman(2);
    Exit;
  end;

  FP3Give := FHost.NegAiGivesUp(2);
  if FP3Give then
  begin
    BeginSpeak(nbkDecide, PickLine(FOLD_LINES));
  end
  else
  begin
    BeginSpeak(nbkDecide, PickLine(JOIN_LINES));
  end;
end;

// 말번: 결정권이 없다. 앞에서 누가 죽었으면 그 자리에 밀려 들어가고, 아니면 빠지면서 광을 판다.
procedure TNegotiationFlow.ResolveSeat4;
begin
  if FP2Give or FP3Give then
  begin
    FP4Sell := False;
    BeginSpeak(nbkPushedIn, PickLine(PUSHED_IN_LINES));
    Exit;
  end;

  FP4Sell := FHost.NegMalbeonHasGwang;
  if FP4Sell then
  begin
    BeginSpeak(nbkSellGwang, PickLine(SELL_LINES));
  end
  else
  begin
    BeginSpeak(nbkStepAside, PickLine(ASIDE_LINES));
  end;
end;

procedure TNegotiationFlow.Start;
begin
  FActive := True;
  FWaitingHuman := False;
  FP2Give := False;
  FP3Give := False;
  FP4Sell := False;
  FElapsed := 0;
  FTimer.Enabled := True;
  EnterSeat(1);
end;

procedure TNegotiationFlow.Tick(const ADeltaMs: Single);
begin
  if (not FActive) or FWaitingHuman then
  begin
    Exit;   // 사람 응답 대기 중엔 시간이 흐르지 않는다(제한 없음)
  end;

  FElapsed := FElapsed + ADeltaMs;

  if not FSpeaking then
  begin
    if FElapsed < THINK_MS then
    begin
      Exit;
    end;

    FSpeaking := True;
    FElapsed := 0;
    FHost.NegSpeak(FLogical, FPendingKind, FPendingText);
    FHost.NegRepaint;
    Exit;
  end;

  if FElapsed >= HOLD_MS then
  begin
    Advance;
  end;
end;

procedure TNegotiationFlow.TimerTick(Sender: TObject);
begin
  var LSpeed := FHost.GetGameSpeed;
  if LSpeed <= 0 then
  begin
    Exit;   // 일시정지
  end;

  Tick(TICK_MS * LSpeed);
end;
{$ENDREGION}

end.
