unit Gostop.Engine.AI;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  Gostop.Engine.Cards,
  Gostop.Engine.Score,
  Gostop.Engine.Play;
{$ENDREGION}

type
  /// <summary>AI가 선택할 행동의 종류.</summary>
  TAiMoveKind = (
    amkPlayHand,   // 손패를 냄
    amkBomb,       // 폭탄
    amkFlipOnly    // 뒤집기만(카드빚 갚기)
  );

  /// <summary>AI가 평가한 하나의 후보 수.</summary>
  TAiMove = record
    Kind: TAiMoveKind;
    HandIndex: Integer;   // amkPlayHand
    FloorChoice: Integer; // amkPlayHand: 바닥 2장 매칭 시 선택(0/1)
    Month: Integer;       // amkBomb
    Value: Double;        // 1-플라이 휴리스틱 평가값
  end;

  /// <summary>
  ///   능력치(0~100) 하나로 4축(실수·무작위성 / 고·스톱 위험판단 / 카드기억·상대패 추정 / 방어·방해)을
  ///   연동해 플레이하는 컴퓨터 플레이어.
  ///   능력치가 높으면 결정화 몬테카를로(안 보이는 카드를 크기 맞춰 무작위 분배한 가상 세계에서 게임 끝까지
  ///   시뮬레이션)로 수읽기를 하고, 낮으면 1-플라이 휴리스틱 + 무작위로 둔다. 시드 LCG로 결정론적.
  /// </summary>
  TAiPlayer = class(TObject, IPlayerAgent)
  protected
    // IInterface: 참조 카운팅 비활성(수명은 수동 관리)
    function QueryInterface(const IID: TGUID; out Obj): HResult; stdcall;
    function _AddRef: Integer; stdcall;
    function _Release: Integer; stdcall;
  private
    FSkill: Integer;
    FGoBias: Integer;   // 배짱(0~100, 기본 50): 고/스톱 판단을 고 쪽으로 기울임
    FGreed: Integer;    // 욕심(0~100, 기본 50): 높으면 득점 우선, 낮으면 방어(견제) 우선
    FSeed: UInt64;

    // 족보 완성 카드 봉쇄: MC 평가가 사실상 동점인 후보들 사이에서만, 상대 족보를
    // 완성시켜 주는 수를 피한다(후보 선별 자체는 건드리지 않는다)
    FDenyTieBreak: Boolean;   // 동점 갈림수 사용 여부(A/B 측정용)
    FDenyTieCount: Integer;   // 동점 갈림으로 선택이 바뀐 횟수(검증용)

    // 쇼당 밀어주기: 이 값(수락자 게임 인덱스)이 ≥0이면 평소 자기 득점 대신 수락자의 승리를 돕는 플레이를 한다.
    FFeedTarget: Integer;
    FGobakFeedEnabled: Boolean; // 고박 유도 피드 사용 여부(기본 켬 — A/B 검증용 토글).
    FGobakFeedCount: Integer;   // 고박 유도 피드가 발동한 누적 횟수(검증용). 0이면 로직이 죽어 있는 것이다.

    // 카드빚 '뒤집기만'을 손패가 남은 상태에서도 후보로 볼지(기본 켬 — A/B 검증용 토글)와 그 발동 횟수.
    FFlipOnlyMoveEnabled: Boolean;
    FFlipOnlyMoveCount: Integer;
    // 롤아웃(수읽기) 스코프: 시뮬 중 이 캐일러(≥0)의 차례엔 시뮬 수락자를 피드한다(accept/거절 MC 하위 롤아웃).
    FRollFeedCaller: Integer;
    FRollFeedTarget: Integer;
    FRollSuppress: Integer;   // 고박 유도: 피드 시 이 플레이어(고건 자, ≥0)의 득점은 깎아 견제한다.
    function NextRandom(const ABound: Integer): Integer;
    function NextFloat: Double;
    function SkillFactor: Double;
    function SimCount: Integer;
    function CardValue(const ACard: THwatuCard): Double;
    function OpponentThreat(const AState: TGameState; const ASelfIndex: Integer): Double;
    function OpponentGiftRisk(const AState: TGameState; const ASelfIndex: Integer;
      const ACard: THwatuCard): Double;
    function MoveGiftRisk(const AState: TGameState; const ASelfIndex: Integer;
      const AMove: TAiMove): Double;
    function BestFloorChoice(const AState: TGameState; const AMonth: Integer; out AChoiceValue: Double): Integer;
    function EvaluateHandMove(const AState: TGameState; const ASelfIndex: Integer; const AHandIndex: Integer;
      const AThreat: Double; out AFloorChoice: Integer): Double;
    function GenerateMoves(const AEngine: TTurnEngine): TArray<TAiMove>;
    function ChooseMove(const AMoves: TArray<TAiMove>): TAiMove;
    function PickWithMistakes(const AMoves: TArray<TAiMove>; const ABest: TAiMove): TAiMove;
    function TopKMoves(const AMoves: TArray<TAiMove>; const AK: Integer): TArray<TAiMove>;
    procedure ExecuteMove(const AEngine: TTurnEngine; const AMove: TAiMove);
    procedure ExecuteReal(const AEngine: TTurnEngine; const AMove: TAiMove);
    // 몬테카를로(수읽기)
    function Determinize(const AReal: TGameState; const ASelfIndex: Integer): TGameState;
    procedure RolloutStep(const AEngine: TTurnEngine);
    procedure RunToTerminal(const AEngine: TTurnEngine);
    function OutcomeFromEngine(const AEngine: TTurnEngine; const ASelfIndex: Integer): Double;
    function GreedyBest(const AMoves: TArray<TAiMove>): TAiMove;
    // 쇼당(수읽기): 밀어주기 결과의 독박 반영 순손익 / 피드 1-플라이 / 결과분기 시뮬
    function ShodangOutcome(const AEngine: TTurnEngine; const ASelf, ACaller, AAccepter, ADecliner: Integer): Double;
    function FeedGreedyBest(const AEngine: TTurnEngine; const AMoves: TArray<TAiMove>; const AFeedTarget: Integer): TAiMove;
    function CandidateExpectedNet(const AEngine: TTurnEngine; const AMove: TAiMove; const AOutcomeIndex, ASims: Integer): Double;
    function CandidateExpectedDiff(const AEngine: TTurnEngine; const AMove: TAiMove; const APlus, AMinus, ASims: Integer): Double;
    function BestPlayExpectedNet(const AEngine: TTurnEngine; const ASims: Integer): Double;
    function FeedWinRate(const AEngine: TTurnEngine; const ATarget, ASuppress, ASims: Integer): Double;
    function GobakFeed(const AEngine: TTurnEngine; out ATarget, ASuppress: Integer): Boolean;
    function BestMoveByOutcome(const AEngine: TTurnEngine; const ATopK: TArray<TAiMove>;
      const AOutcomeIndex, ASims: Integer; const AUseGiftBreak: Boolean): TAiMove;
    function BestMoveByDiff(const AEngine: TTurnEngine; const ATopK: TArray<TAiMove>;
      const APlus, AMinus, ASims: Integer): TAiMove;
    function SimShodangBranch(const AEngine: TTurnEngine; const ASelf, ACaller, AAccepter, ADecliner: Integer): Double;
    function SimContinueBranch(const AEngine: TTurnEngine; const ASelf: Integer): Double;
    procedure DoPlay(const AEngine: TTurnEngine);
    procedure DoGoStop(const AEngine: TTurnEngine);
  public
    /// <summary>능력치(0~100)와 난수 시드로 AI를 생성합니다.</summary>
    /// <param name="ASkill">0(초보)~100(고수). 범위를 벗어나면 보정.</param>
    /// <param name="ASeed">난수 시드(결정론적 재현용).</param>
    constructor Create(const ASkill: Integer; const ASeed: UInt64 = 88172645463325252);

    /// <summary>현재 게임 단계에 맞는 행동을 1회 수행합니다.</summary>
    /// <param name="AEngine">이 AI가 현재 차례인 턴 엔진.</param>
    procedure Act(const AEngine: TTurnEngine);

    /// <summary>
    ///   쇼당(3인) 수락/거절을 몬테카를로로 결정합니다. 상대 응답을 못 보므로 p=0.5로 두고,
    ///   수락(나가리 또는 내가 밀어줌 받음)과 거절(내가 독박 위험 또는 계속 진행)의 기대 순손익을
    ///   비교해 높은 쪽을 고릅니다. 능력이 낮으면 그만큼 무작위로 흔들립니다.
    /// </summary>
    /// <param name="AEngine">현재 턴 엔진(쇼당을 건 사람이 낼 차례).</param>
    /// <param name="ASelf">결정하는 나의 게임 인덱스.</param>
    /// <param name="ACaller">쇼당을 건 사람.</param>
    /// <param name="AOther">다른 상대(나머지 한 명).</param>
    /// <returns>수락하면 True.</returns>
    function DecideShodangAccept(const AEngine: TTurnEngine; const ASelf, ACaller, AOther: Integer): Boolean;

    /// <summary>
    ///   쇼당을 걸 수 있는 상황에서 실제로 걸지 판단합니다. 그냥 손패를 쳐서 이길 것 같으면
    ///   (최선 플레이의 기대 순손익이 양수면) 쇼당으로 나가리 위험을 지지 않고 걸지 않습니다.
    ///   저능력·판단 불가 시에는 걸도록(True) 둡니다.
    /// </summary>
    /// <param name="AEngine">현재 턴 엔진(내가 낼 차례).</param>
    /// <returns>쇼당을 걸어야 하면 True.</returns>
    function ShouldCallShodang(const AEngine: TTurnEngine): Boolean;

    /// <summary>
    ///   쇼당 밀어주기 대상(수락자) 게임 인덱스. ≥0이면 이 AI는 자기 득점 대신 수락자의 승리를
    ///   돕는 플레이를 합니다(호출자 전용). -1이면 평범 플레이.
    /// </summary>
    property FeedTarget: Integer read FFeedTarget write FFeedTarget;

    /// <summary>능력치(0~100).</summary>
    property Skill: Integer read FSkill write FSkill;
    /// <summary>배짱(0~100, 기본 50). 높을수록 고를 외치는 성향.</summary>
    property GoBias: Integer read FGoBias write FGoBias;
    /// <summary>욕심(0~100, 기본 50). 높을수록 득점 우선, 낮을수록 방어(상대 견제) 우선.</summary>
    property Greed: Integer read FGreed write FGreed;

    /// <summary>
    ///   수읽기 결과가 사실상 동점일 때 상대 족보를 완성시켜 주는 수를 피할지 여부(기본 켬).
    ///   후보 선별에는 개입하지 않으므로 실력에는 영향이 없고, 눈에 띄는 악수만 걸러낸다.
    /// </summary>
    property DenyTieBreak: Boolean read FDenyTieBreak write FDenyTieBreak;
    /// <summary>동점 갈림으로 선택이 바뀐 누적 횟수(검증용). 0이면 로직이 죽어 있는 것이다.</summary>
    property DenyTieCount: Integer read FDenyTieCount;
    /// <summary>고박 유도 피드 사용 여부(기본 켬). A/B 효과 검증 시 꺼서 baseline과 비교한다.</summary>
    property GobakFeedEnabled: Boolean read FGobakFeedEnabled write FGobakFeedEnabled;
    /// <summary>고박 유도 피드가 발동한 누적 횟수(검증용). 0이면 로직이 죽어 있는 것이다.</summary>
    property GobakFeedCount: Integer read FGobakFeedCount;
    /// <summary>
    ///   손패가 남아 있어도 카드빚을 갚는 '뒤집기만'을 후보 수로 볼지 여부(기본 켬).
    ///   끄면 손패가 다 떨어졌을 때만 뒤집는 예전 동작이 되어 A/B baseline 이 된다.
    /// </summary>
    property FlipOnlyMoveEnabled: Boolean read FFlipOnlyMoveEnabled write FFlipOnlyMoveEnabled;
    /// <summary>손패가 남은 상태에서 '뒤집기만'을 실제로 고른 누적 횟수(검증용). 0이면 로직이 죽어 있는 것이다.</summary>
    property FlipOnlyMoveCount: Integer read FFlipOnlyMoveCount;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Gostop.Engine.Shodang;   // 밀어주기 독박 재분배(ApplyDokbak) 재사용
{$ENDREGION}

const
  LCG_MULTIPLIER: UInt64 = 6364136223846793005;
  LCG_INCREMENT: UInt64 = 1442695040888963407;
  MAX_DETERMINIZATIONS = 12;   // 능력 100일 때 후보당 시뮬 세계 수
  TOP_K = 3;                   // 몬테카를로로 정밀 평가할 상위 후보 수
  ROLLOUT_ITER_CAP = 4000;     // 롤아웃 안전 상한
  // 수읽기 값이 이 폭 안이면 사실상 동점으로 보고, 상대 족보를 덜 완성시키는 쪽을 고른다.
  // 후보 선별에 봉쇄를 섞으면 좋은 수가 밀려나 손해였으므로(6,000판 실측 판당 -0.217,
  // docs/balance.md 9절) 봉쇄는 여기서만 쓴다.
  DENY_TIE_EPS = 0.3;
  // 카드빚 '뒤집기만'의 1-플라이 평가값. 먹는 수는 보통 5 이상, 그냥 버리는 수는 음수로 나오므로
  // 이 사이에 두면 "먹을 게 있으면 낸다 / 버릴 수밖에 없으면 손패를 아끼고 빚을 갚는다"가 된다.
  FLIP_ONLY_VALUE = 1.5;
  // 고박 유도 선별: 밀어줄 상대의 추정 승률이 이 값 이상일 때만 발동(가망 없으면 경쟁 플레이 유지).
  GOBAK_MIN_WINRATE = 0.5;
  GOBAK_PROBE_SIMS = 8;   // 선별용 승률 추정 롤아웃 수(하한)

{$REGION 'TAiPlayer'}
constructor TAiPlayer.Create(const ASkill: Integer; const ASeed: UInt64);
begin
  inherited Create;
  FSkill := EnsureRange(ASkill, 0, 100);
  FGoBias := 50;
  FGreed := 50;
  FDenyTieBreak := True;
  FDenyTieCount := 0;
  FFeedTarget := -1;
  FGobakFeedEnabled := True;
  FGobakFeedCount := 0;
  FFlipOnlyMoveEnabled := True;
  FFlipOnlyMoveCount := 0;
  FRollFeedCaller := -1;
  FRollFeedTarget := -1;
  FRollSuppress := -1;
  FSeed := ASeed;
  if FSeed = 0 then
  begin
    FSeed := 88172645463325252;
  end;
end;

function TAiPlayer.QueryInterface(const IID: TGUID; out Obj): HResult;
begin
  if GetInterface(IID, Obj) then
  begin
    Result := 0;   // S_OK
  end
  else
  begin
    Result := HResult($80004002);   // E_NOINTERFACE
  end;
end;

function TAiPlayer._AddRef: Integer;
begin
  Result := -1;   // 참조 카운팅 안 함
end;

function TAiPlayer._Release: Integer;
begin
  Result := -1;
end;

function TAiPlayer.NextRandom(const ABound: Integer): Integer;
begin
  if ABound <= 1 then
  begin
    Exit(0);
  end;

  FSeed := FSeed * LCG_MULTIPLIER + LCG_INCREMENT;
  Result := Integer((FSeed shr 33) mod UInt64(ABound));
end;

function TAiPlayer.NextFloat: Double;
begin
  FSeed := FSeed * LCG_MULTIPLIER + LCG_INCREMENT;
  Result := (FSeed shr 11) / 9007199254740992.0;
end;

function TAiPlayer.SkillFactor: Double;
begin
  Result := FSkill / 100.0;
end;

function TAiPlayer.SimCount: Integer;
begin
  // 능력치에 비례한 결정화 세계 수(수읽기 깊이). 능력 0이면 0(순수 휴리스틱).
  Result := Round(SkillFactor * MAX_DETERMINIZATIONS);
end;

function TAiPlayer.CardValue(const ACard: THwatuCard): Double;
begin
  case ACard.Kind of
    hkBright:
      begin
        Result := 20;
      end;
    hkAnimal:
      begin
        if ACard.IsGodori then
        begin
          Result := 13;
        end
        else
        if ACard.IsGukjin then
        begin
          Result := 11;
        end
        else
        begin
          Result := 8;
        end;
      end;
    hkRibbon:
      begin
        if ACard.Ribbon = rkNone then
        begin
          Result := 5;
        end
        else
        begin
          Result := 8;
        end;
      end;
    hkJunk:
      begin
        if ACard.JunkValue >= 2 then
        begin
          Result := 4;
        end
        else
        begin
          Result := 2;
        end;
      end;
    hkBonus:
      begin
        Result := 2 + ACard.JunkValue;
      end;
  else
    begin
      Result := 1;
    end;
  end;
end;

function TAiPlayer.OpponentThreat(const AState: TGameState; const ASelfIndex: Integer): Double;
begin
  Result := 0;
  for var P := 0 to AState.PlayerCount - 1 do
  begin
    if P = ASelfIndex then
    begin
      Continue;
    end;

    var LBreak := TScorer.Evaluate(AState.Player(P).Captured, TScoreOptions.Default);
    var LThreat: Double := LBreak.Total;
    if LBreak.BrightCount = 2 then
    begin
      LThreat := LThreat + 3;
    end;

    if LBreak.BrightCount = 4 then
    begin
      LThreat := LThreat + 2;
    end;

    Result := Max(Result, LThreat);
  end;
end;

// 이 카드를 바닥에 남기면 상대가 가져가 족보를 완성할 수 있는 위험도(상대 중 최대 상승 점수).
// 조건을 손으로 나열하는 대신 실제 채점기로 "상대가 이 카드를 먹었을 때 오르는 점수"를 직접 재
// 청단·홍단·초단·고도리·광은 물론 비광 삼광 같은 예외까지 규칙 그대로 반영된다.
function TAiPlayer.OpponentGiftRisk(const AState: TGameState; const ASelfIndex: Integer;
  const ACard: THwatuCard): Double;
begin
  Result := 0;
  var LWith := TList<THwatuCard>.Create;
  try
    for var P := 0 to AState.PlayerCount - 1 do
    begin
      if P = ASelfIndex then
      begin
        Continue;
      end;

      var LCaptured := AState.Player(P).Captured;
      var LBase := TScorer.Evaluate(LCaptured, TScoreOptions.Default).Total;

      LWith.Clear;
      LWith.AddRange(LCaptured);
      LWith.Add(ACard);
      Result := Max(Result, TScorer.Evaluate(LWith, TScoreOptions.Default).Total - LBase);
    end;
  finally
    LWith.Free;
  end;
end;

// 이 수를 두면 상대에게 족보 완성 카드를 내주게 되는가(바닥에 남는 경우만).
// 바닥에 같은 월이 있으면 내가 먹으므로 내주는 게 아니고, 보너스패도 바닥에 남지 않는다.
function TAiPlayer.MoveGiftRisk(const AState: TGameState; const ASelfIndex: Integer;
  const AMove: TAiMove): Double;
begin
  Result := 0;
  if AMove.Kind <> amkPlayHand then
  begin
    Exit;
  end;

  var LHand := AState.Player(ASelfIndex).Hand;
  if (AMove.HandIndex < 0) or (AMove.HandIndex >= LHand.Count) then
  begin
    Exit;
  end;

  var LCard := LHand[AMove.HandIndex];
  if LCard.Kind = hkBonus then
  begin
    Exit;
  end;

  for var I := 0 to AState.Floor.Count - 1 do
  begin
    if AState.Floor[I].Month = LCard.Month then
    begin
      Exit;   // 짝이 있어 내가 먹는다
    end;
  end;

  Result := OpponentGiftRisk(AState, ASelfIndex, LCard);
end;

function TAiPlayer.BestFloorChoice(const AState: TGameState; const AMonth: Integer; out AChoiceValue: Double): Integer;
begin
  Result := 0;
  AChoiceValue := 0;
  var LSeen := 0;
  for var I := 0 to AState.Floor.Count - 1 do
  begin
    if AState.Floor[I].Month = AMonth then
    begin
      var LV := CardValue(AState.Floor[I]);
      if LV > AChoiceValue then
      begin
        AChoiceValue := LV;
        Result := LSeen;
      end;

      Inc(LSeen);
    end;
  end;
end;

function TAiPlayer.EvaluateHandMove(const AState: TGameState; const ASelfIndex: Integer; const AHandIndex: Integer;
  const AThreat: Double; out AFloorChoice: Integer): Double;
begin
  var LCard := AState.Player(ASelfIndex).Hand[AHandIndex];

  // 보너스패는 공짜 획득 + 재행동이므로 항상 우선 사용(들고 있을 이유가 없음)
  if LCard.Kind = hkBonus then
  begin
    AFloorChoice := 0;
    Result := CardValue(LCard) + 5;
    Exit;
  end;

  var LMatchCount := 0;
  for var I := 0 to AState.Floor.Count - 1 do
  begin
    if AState.Floor[I].Month = LCard.Month then
    begin
      Inc(LMatchCount);
    end;
  end;

  AFloorChoice := 0;
  // 욕심이 높을수록 방어(견제) 가중을 줄이고 득점을 우선한다
  var LDefWeight := SkillFactor * (AThreat / 10.0) * ((100 - FGreed) / 50.0);

  if LMatchCount = 0 then
  begin
    // 상대 족보를 완성시키는 카드인지는 여기서 보지 않는다. 이 점수는 MC로 정밀 평가할
    // 상위 후보를 고르는 데 쓰이는데, 여기에 봉쇄 가중을 얹으면 정작 좋은 수가 후보에서
    // 밀려나 손해였다(6,000판 실측 판당 -0.217, docs/balance.md 9절).
    // 봉쇄는 MC 평가가 사실상 동점일 때의 갈림수로만 쓴다(DoPlay 참조).
    Result := -CardValue(LCard) * (0.2 + LDefWeight);
    Exit;
  end;

  var LChoiceValue: Double;
  AFloorChoice := BestFloorChoice(AState, LCard.Month, LChoiceValue);
  if LMatchCount >= 3 then
  begin
    LChoiceValue := 0;
    for var I := 0 to AState.Floor.Count - 1 do
    begin
      if AState.Floor[I].Month = LCard.Month then
      begin
        LChoiceValue := LChoiceValue + CardValue(AState.Floor[I]);
      end;
    end;
  end;

  Result := LChoiceValue + CardValue(LCard) * 0.5 + LChoiceValue * LDefWeight;
end;

function TAiPlayer.GenerateMoves(const AEngine: TTurnEngine): TArray<TAiMove>;
begin
  var LState := AEngine.State;
  var LSelf := LState.Current;
  var LThreat := OpponentThreat(LState, LSelf);
  var LList := TList<TAiMove>.Create;
  try
    var LHand := LState.CurrentPlayer.Hand;
    for var I := 0 to LHand.Count - 1 do
    begin
      var LMove: TAiMove;
      LMove.Kind := amkPlayHand;
      LMove.HandIndex := I;
      LMove.Month := LHand[I].Month;
      LMove.Value := EvaluateHandMove(LState, LSelf, I, LThreat, LMove.FloorChoice);
      LList.Add(LMove);
    end;

    var LSeenMonth: array [0 .. 12] of Boolean;
    for var M := 0 to 12 do
    begin
      LSeenMonth[M] := False;
    end;

    begin
      for var I := 0 to LHand.Count - 1 do
      begin
        var LM := LHand[I].Month;
        if (LM < 0) or (LM > 12) or LSeenMonth[LM] then
        begin
          Continue;
        end;

        LSeenMonth[LM] := True;
        if AEngine.CanBomb(LM) then
        begin
          var LBomb: TAiMove;
          LBomb.Kind := amkBomb;
          LBomb.Month := LM;
          LBomb.HandIndex := -1;
          LBomb.FloorChoice := 0;
          var LBombValue: Double := 6;
          for var J := 0 to LState.Floor.Count - 1 do
          begin
            if LState.Floor[J].Month = LM then
            begin
              LBombValue := LBombValue + CardValue(LState.Floor[J]);
            end;
          end;

          LBomb.Value := LBombValue;
          LList.Add(LBomb);
        end;
      end;
    end;

    // 카드빚(폭탄)이 남아 있으면 손패를 내지 않고 뒷패만 뒤집는 수도 후보다 — 손패가 비었을 때만이 아니라
    // 언제든 쓸 수 있다(사람과 동일 규칙). 손패를 아껴 두는 값이므로 평가값은 '먹는 수'보다는 낮고
    // '그냥 버리는 수'보다는 높은 지점에 둔다(FLIP_ONLY_VALUE — 발동 빈도 프로브로 정한 값).
    if FFlipOnlyMoveEnabled and AEngine.CanFlipOnly then
    begin
      var LFlip: TAiMove;
      LFlip.Kind := amkFlipOnly;
      LFlip.HandIndex := -1;
      LFlip.FloorChoice := 0;
      LFlip.Month := 0;
      LFlip.Value := FLIP_ONLY_VALUE;
      LList.Add(LFlip);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function TAiPlayer.GreedyBest(const AMoves: TArray<TAiMove>): TAiMove;
begin
  var LBestIdx := 0;
  for var I := 1 to High(AMoves) do
  begin
    if AMoves[I].Value > AMoves[LBestIdx].Value then
    begin
      LBestIdx := I;
    end;
  end;

  Result := AMoves[LBestIdx];
end;

function TAiPlayer.PickWithMistakes(const AMoves: TArray<TAiMove>; const ABest: TAiMove): TAiMove;
begin
  // 능력치가 낮을수록 최선수(ABest) 대신 무작위 수를 고른다(실수·무작위성 축).
  // 능력 0 → 15%만 최선수, 능력 100 → 항상 최선수.
  var LBestProb := 0.15 + 0.85 * SkillFactor;
  if (Length(AMoves) = 1) or (NextFloat <= LBestProb) then
  begin
    Result := ABest;
    Exit;
  end;

  Result := AMoves[NextRandom(Length(AMoves))];
end;

function TAiPlayer.ChooseMove(const AMoves: TArray<TAiMove>): TAiMove;
begin
  Result := PickWithMistakes(AMoves, GreedyBest(AMoves));
end;

function TAiPlayer.TopKMoves(const AMoves: TArray<TAiMove>; const AK: Integer): TArray<TAiMove>;
begin
  var LSorted := Copy(AMoves);
  // 값 내림차순 정렬(후보 수가 적어 선택정렬로 충분)
  for var I := 0 to High(LSorted) - 1 do
  begin
    for var J := I + 1 to High(LSorted) do
    begin
      if LSorted[J].Value > LSorted[I].Value then
      begin
        var LTmp := LSorted[I];
        LSorted[I] := LSorted[J];
        LSorted[J] := LTmp;
      end;
    end;
  end;

  var LN := Min(AK, Length(LSorted));
  SetLength(Result, LN);
  for var I := 0 to LN - 1 do
  begin
    Result[I] := LSorted[I];
  end;
end;

procedure TAiPlayer.ExecuteMove(const AEngine: TTurnEngine; const AMove: TAiMove);
begin
  case AMove.Kind of
    amkBomb:
      begin
        AEngine.PlayBomb(AMove.Month);
      end;
    amkFlipOnly:
      begin
        AEngine.FlipOnly;
      end;
  else
    begin
      AEngine.PlayHandCard(AMove.HandIndex, AMove.FloorChoice);
    end;
  end;
end;

// 실전(롤아웃이 아닌 진짜 판)의 수 실행. 검증용 카운터는 여기서만 올린다 — 롤아웃도 ExecuteMove 를
// 쓰기 때문에 카운터를 ExecuteMove 안에 두면 시뮬레이션 수까지 세어 숫자가 의미를 잃는다.
procedure TAiPlayer.ExecuteReal(const AEngine: TTurnEngine; const AMove: TAiMove);
begin
  if AMove.Kind = amkFlipOnly then
  begin
    // DoPlay 는 손패 0장이면 이 경로 앞에서 빠져나가므로, 여기 오는 뒤집기만은 전부 '손패가 남았는데 고른' 것이다
    Inc(FFlipOnlyMoveCount);
  end;

  ExecuteMove(AEngine, AMove);
end;

function TAiPlayer.Determinize(const AReal: TGameState; const ASelfIndex: Integer): TGameState;
begin
  Result := AReal.Clone;

  var LPool := TList<THwatuCard>.Create;
  var LSizes := TList<Integer>.Create;
  try
    // 안 보이는 카드 = 다른 플레이어 손패 + 뒷패 → 풀에 모아 무작위 재분배
    for var P := 0 to Result.PlayerCount - 1 do
    begin
      if P = ASelfIndex then
      begin
        LSizes.Add(-1);
        Continue;
      end;

      LSizes.Add(Result.Player(P).Hand.Count);
      LPool.AddRange(Result.Player(P).Hand);
      Result.Player(P).Hand.Clear;
    end;

    LPool.AddRange(Result.Stock);
    Result.Stock.Clear;

    for var I := LPool.Count - 1 downto 1 do
    begin
      var LJ := NextRandom(I + 1);
      var LTmp := LPool[I];
      LPool[I] := LPool[LJ];
      LPool[LJ] := LTmp;
    end;

    var LIdx := 0;
    for var P := 0 to Result.PlayerCount - 1 do
    begin
      if P = ASelfIndex then
      begin
        Continue;
      end;

      for var K := 0 to LSizes[P] - 1 do
      begin
        Result.Player(P).Hand.Add(LPool[LIdx]);
        Inc(LIdx);
      end;
    end;

    while LIdx < LPool.Count do
    begin
      Result.Stock.Add(LPool[LIdx]);
      Inc(LIdx);
    end;
  finally
    LSizes.Free;
    LPool.Free;
  end;
end;

procedure TAiPlayer.RolloutStep(const AEngine: TTurnEngine);
begin
  var LState := AEngine.State;

  if LState.Phase = gpAwaitingGoStop then
  begin
    var LMe := LState.Current;
    var LScore := AEngine.ScoreOf(LMe).Total;
    if (LState.CurrentPlayer.Hand.Count >= 2) and (LScore < 7) then
    begin
      AEngine.DeclareGo;
    end
    else
    begin
      AEngine.DeclareStop;
    end;

    Exit;
  end;

  if LState.Phase <> gpPlaying then
  begin
    Exit;
  end;

  if LState.CurrentPlayer.Hand.Count = 0 then
  begin
    if AEngine.CanFlipOnly then
    begin
      AEngine.FlipOnly;
    end;

    Exit;
  end;

  var LMoves := GenerateMoves(AEngine);
  if Length(LMoves) = 0 then
  begin
    Exit;
  end;

  // 밀어주기 시뮬: 이 캐일러의 차례엔 수락자를 돕는 수를(1-플라이), 그 외엔 평범 그리디.
  if (FRollFeedCaller >= 0) and (LState.Current = FRollFeedCaller) then
  begin
    ExecuteMove(AEngine, FeedGreedyBest(AEngine, LMoves, FRollFeedTarget));
  end
  else
  begin
    ExecuteMove(AEngine, GreedyBest(LMoves));
  end;
end;

procedure TAiPlayer.RunToTerminal(const AEngine: TTurnEngine);
begin
  var LIter := 0;
  while (AEngine.State.Phase <> gpFinished) and (LIter < ROLLOUT_ITER_CAP) do
  begin
    RolloutStep(AEngine);
    Inc(LIter);
  end;
end;

// 정산 순손익(고 보너스·배수·박 반영)을 결과값으로 — 고/스톱·수읽기 판단이 실제 손익과 일치
function TAiPlayer.OutcomeFromEngine(const AEngine: TTurnEngine; const ASelfIndex: Integer): Double;
begin
  if AEngine.State.Winner < 0 then
  begin
    Exit(0);
  end;

  var LSettle := AEngine.FinalSettlement;
  if (ASelfIndex >= 0) and (ASelfIndex <= High(LSettle)) then
  begin
    Result := LSettle[ASelfIndex].Net;
  end
  else
  begin
    Result := 0;
  end;
end;

// 밀어주기 결과의 순손익 — 정산에 독박(수락자 승리 시 거절자가 캐일러 몫까지 부담)을 국소 적용한 뒤
// ASelf의 Net을 돌려준다. 엔진 FinalSettlement는 독박을 반영하지 않으므로(보드 정산에서 별도 적용) 여기서 적용.
function TAiPlayer.ShodangOutcome(const AEngine: TTurnEngine; const ASelf, ACaller, AAccepter, ADecliner: Integer): Double;
begin
  if AEngine.State.Winner < 0 then
  begin
    Exit(0);   // 나가리(무승부)로 끝나면 아무도 주고받지 않음
  end;

  var LSettle := AEngine.FinalSettlement;
  TShodang.ApplyDokbak(LSettle, AEngine.State.PlayerCount, AEngine.State.Winner, ACaller, AAccepter, ADecliner);
  if (ASelf >= 0) and (ASelf <= High(LSettle)) then
  begin
    Result := LSettle[ASelf].Net;
  end
  else
  begin
    Result := 0;
  end;
end;

// 밀어주기 피드(1-플라이): 캐일러가 낼 수 있는 후보 중 수락자의 획득가치를 최대화하는 수를 고른다.
// 자기(캐일러) 획득은 절반 감점해, 수락자를 돕되 스스로 크게 먹지는 않도록 한다.
function TAiPlayer.FeedGreedyBest(const AEngine: TTurnEngine; const AMoves: TArray<TAiMove>; const AFeedTarget: Integer): TAiMove;
begin
  var LCaller := AEngine.State.Current;
  var LBest := AMoves[0];
  var LBestScore := -1.0e18;
  for var I := 0 to High(AMoves) do
  begin
    var LWorld := AEngine.State.Clone;
    try
      var LWEngine := TTurnEngine.Create(LWorld, AEngine.Rules);
      try
        LWEngine.CollectEvents := False;
        ExecuteMove(LWEngine, AMoves[I]);
        var LAccVal := TScorer.Evaluate(LWEngine.State.Player(AFeedTarget).Captured, TScoreOptions.Default).Total;
        var LCallVal := TScorer.Evaluate(LWEngine.State.Player(LCaller).Captured, TScoreOptions.Default).Total;
        var LScore := LAccVal - 0.5 * LCallVal;
        // 고박 유도: 견제 대상(고건 자)이 있으면 그의 득점만큼 깎아, 그를 돕는 수를 피한다.
        if FRollSuppress >= 0 then
        begin
          LScore := LScore - TScorer.Evaluate(LWEngine.State.Player(FRollSuppress).Captured, TScoreOptions.Default).Total;
        end;

        if LScore > LBestScore then
        begin
          LBestScore := LScore;
          LBest := AMoves[I];
        end;
      finally
        LWEngine.Free;
      end;
    finally
      LWorld.Free;
    end;
  end;

  Result := LBest;
end;

// 밀어주기 분기 시뮬: 결정화 세계에서 캐일러가 수락자를 피드하며 끝까지 진행 → 독박 반영 ASelf 순손익.
function TAiPlayer.SimShodangBranch(const AEngine: TTurnEngine; const ASelf, ACaller, AAccepter, ADecliner: Integer): Double;
begin
  var LWorld := Determinize(AEngine.State, ASelf);
  try
    var LWEngine := TTurnEngine.Create(LWorld, AEngine.Rules);
    try
      LWEngine.CollectEvents := False;
      FRollFeedCaller := ACaller;
      FRollFeedTarget := AAccepter;
      try
        RunToTerminal(LWEngine);
      finally
        FRollFeedCaller := -1;
        FRollFeedTarget := -1;
      end;

      Result := ShodangOutcome(LWEngine, ASelf, ACaller, AAccepter, ADecliner);
    finally
      LWEngine.Free;
    end;
  finally
    LWorld.Free;
  end;
end;

// 계속 진행 분기(둘 다 거절): 결정화 세계에서 전원 평범하게 끝까지 진행 → ASelf 순손익(독박 없음).
function TAiPlayer.SimContinueBranch(const AEngine: TTurnEngine; const ASelf: Integer): Double;
begin
  var LWorld := Determinize(AEngine.State, ASelf);
  try
    var LWEngine := TTurnEngine.Create(LWorld, AEngine.Rules);
    try
      LWEngine.CollectEvents := False;
      RunToTerminal(LWEngine);
      Result := OutcomeFromEngine(LWEngine, ASelf);
    finally
      LWEngine.Free;
    end;
  finally
    LWorld.Free;
  end;
end;

function TAiPlayer.DecideShodangAccept(const AEngine: TTurnEngine; const ASelf, ACaller, AOther: Integer): Boolean;
begin
  // 쇼당은 드물고 판을 좌우하는 국면이라 저능력이라도 최소 세계수를 확보한다.
  var LSims := Max(SimCount, 4);
  var LAcceptSum: Double := 0;
  var LDeclineSum: Double := 0;

  for var D := 1 to LSims do
  begin
    // 수락: 상대 Y도 수락(→나가리, 순손익 0) 또는 상대 거절(→내가 밀어줌 받고 Y가 독박). p=0.5.
    LAcceptSum := LAcceptSum
      + 0.5 * 0.0
      + 0.5 * SimShodangBranch(AEngine, ASelf, ACaller, ASelf, AOther);

    // 거절: 상대 Y가 수락(→Y가 밀어줌 받고 내가 독박) 또는 Y도 거절(→둘 다 거절, 계속 진행). p=0.5.
    LDeclineSum := LDeclineSum
      + 0.5 * SimShodangBranch(AEngine, ASelf, ACaller, AOther, ASelf)
      + 0.5 * SimContinueBranch(AEngine, ASelf);
  end;

  var LWantAccept := (LAcceptSum / LSims) > (LDeclineSum / LSims);

  // 능력 비례 실수: 고능력일수록 기대값 그대로, 저능력일수록 무작위로 흔들린다(고/스톱 저능력 로직과 동일 결.)
  var LQuality := 0.4 + 0.6 * SkillFactor;
  if NextFloat <= LQuality then
  begin
    Result := LWantAccept;
  end
  else
  begin
    Result := NextRandom(2) = 0;
  end;
end;

// 그냥 손패를 쳤을 때(내 관점) 최선 후보의 기대 순손익. 손패·후보 없으면 0.
function TAiPlayer.BestPlayExpectedNet(const AEngine: TTurnEngine; const ASims: Integer): Double;
begin
  var LState := AEngine.State;
  if LState.CurrentPlayer.Hand.Count = 0 then
  begin
    Exit(0);
  end;

  var LMoves := GenerateMoves(AEngine);
  if Length(LMoves) = 0 then
  begin
    Exit(0);
  end;

  var LTopK := TopKMoves(LMoves, TOP_K);
  Result := -1.0e18;
  for var C := 0 to High(LTopK) do
  begin
    Result := Max(Result, CandidateExpectedNet(AEngine, LTopK[C], LState.Current, ASims));
  end;
end;

function TAiPlayer.ShouldCallShodang(const AEngine: TTurnEngine): Boolean;
begin
  var LSims := SimCount;
  if LSims = 0 then
  begin
    Exit(True);   // 저능력: 판단 없이 건다
  end;

  // 그냥 쳐서 이길 손이면(기대 순손익 양수) 쇼당으로 나가리 위험을 지지 않고 그냥 친다.
  Result := BestPlayExpectedNet(AEngine, LSims) <= 0;
end;

// 밀어줄 대상(ATarget)을 계속 밀고 고건 자(ASuppress)를 견제하며 끝까지 갔을 때, 대상이 이길 확률을
// 결정화 롤아웃으로 추정한다(선별 트리거용 — 가망 없는 케이스는 밀지 않기 위함).
function TAiPlayer.FeedWinRate(const AEngine: TTurnEngine; const ATarget, ASuppress, ASims: Integer): Double;
begin
  var LState := AEngine.State;
  var LSelf := LState.Current;
  var LWins := 0;
  FRollFeedCaller := LSelf;
  FRollFeedTarget := ATarget;
  FRollSuppress := ASuppress;
  try
    for var D := 1 to ASims do
    begin
      var LWorld := Determinize(LState, LSelf);
      try
        var LWEngine := TTurnEngine.Create(LWorld, AEngine.Rules);
        try
          LWEngine.CollectEvents := False;
          RunToTerminal(LWEngine);
          if LWEngine.State.Winner = ATarget then
          begin
            Inc(LWins);
          end;
        finally
          LWEngine.Free;
        end;
      finally
        LWorld.Free;
      end;
    end;
  finally
    FRollFeedCaller := -1;
    FRollFeedTarget := -1;
    FRollSuppress := -1;
  end;

  Result := LWins / ASims;
end;

// 고박 유도 성립 판정: 상대가 이미 고를 선언했고 내 승산이 낮으며, 밀어줄 상대가 실제로 이길 가망이 있으면 True.
// ATarget=고 안 한 상대(밀어줄 대상), ASuppress=고를 부른 자(견제 대상). 그 대상이 이기면 고건 자가 고박을 문다.
function TAiPlayer.GobakFeed(const AEngine: TTurnEngine; out ATarget, ASuppress: Integer): Boolean;
begin
  Result := False;
  ATarget := -1;
  ASuppress := -1;
  if not FGobakFeedEnabled then
  begin
    Exit;
  end;

  var LSims := SimCount;
  if LSims = 0 then
  begin
    Exit;   // 저능력은 하지 않음
  end;

  var LState := AEngine.State;
  if LState.PlayerCount <> 3 then
  begin
    Exit;   // 킹메이커(밀어주기) 상황은 3인 기준
  end;

  var LSelf := LState.Current;

  // 고를 선언한 상대 + 고를 안 한 상대를 찾는다(둘 다 있어야 밀어줄 대상이 성립).
  var LGoOpp := -1;
  var LNonGoOpp := -1;
  for var P := 0 to LState.PlayerCount - 1 do
  begin
    if P = LSelf then
    begin
      Continue;
    end;

    if LState.Player(P).GoCount > 0 then
    begin
      LGoOpp := P;
    end
    else
    begin
      LNonGoOpp := P;
    end;
  end;

  if (LGoOpp < 0) or (LNonGoOpp < 0) then
  begin
    Exit;
  end;

  // 내 승산이 낮은가? 그냥 쳐서 이길 손이면(기대 순손익 양수) 스스로 친다.
  if BestPlayExpectedNet(AEngine, LSims) > 0 then
  begin
    Exit;
  end;

  // 선별: 비고 상대를 밀었을 때 그가 실제로 고건 자를 이길 가망이 있어야 발동한다. 가망이 없으면
  // 밀어봐야 헛일이고, 오히려 내 경쟁 플레이(자연 견제)를 버려 손해 → 이 경우 밀지 않는다.
  if FeedWinRate(AEngine, LNonGoOpp, LGoOpp, Max(LSims, GOBAK_PROBE_SIMS)) < GOBAK_MIN_WINRATE then
  begin
    Exit;
  end;

  ATarget := LNonGoOpp;   // 고 안 한 상대를 밀어주고
  ASuppress := LGoOpp;    // 고건 자를 견제해 고박을 씌운다
  Result := True;
end;

// 한 후보 수의 차등 기대값 — 결정화 세계에서 끝까지 진행한 (APlus의 Net − AMinus의 Net) 평균.
// 고박 유도에 쓴다: 밀어줄 상대(APlus)는 잘되고 고건 자(AMinus)는 못 되게 하는 수를 고르기 위함.
function TAiPlayer.CandidateExpectedDiff(const AEngine: TTurnEngine; const AMove: TAiMove; const APlus, AMinus, ASims: Integer): Double;
begin
  var LState := AEngine.State;
  var LSelf := LState.Current;
  var LSum: Double := 0;
  for var D := 1 to ASims do
  begin
    var LWorld := Determinize(LState, LSelf);
    try
      var LWEngine := TTurnEngine.Create(LWorld, AEngine.Rules);
      try
        LWEngine.CollectEvents := False;
        ExecuteMove(LWEngine, AMove);
        RunToTerminal(LWEngine);
        LSum := LSum + OutcomeFromEngine(LWEngine, APlus) - OutcomeFromEngine(LWEngine, AMinus);
      finally
        LWEngine.Free;
      end;
    finally
      LWorld.Free;
    end;
  end;

  Result := LSum / ASims;
end;

// 상위 후보를 차등 기대값(APlus − AMinus)으로 평가해 최선수를 고른다(고박 유도 전용).
function TAiPlayer.BestMoveByDiff(const AEngine: TTurnEngine; const ATopK: TArray<TAiMove>;
  const APlus, AMinus, ASims: Integer): TAiMove;
begin
  var LBestValue := -1.0e18;
  var LBestMove := ATopK[0];
  for var C := 0 to High(ATopK) do
  begin
    var LAvg := CandidateExpectedDiff(AEngine, ATopK[C], APlus, AMinus, ASims);
    if LAvg > LBestValue then
    begin
      LBestValue := LAvg;
      LBestMove := ATopK[C];
    end;
  end;

  Result := LBestMove;
end;

// 한 후보 수의 기대 순손익(AOutcomeIndex 관점) — 결정화 세계에서 그 수를 두고 끝까지 진행한 평균 Net.
function TAiPlayer.CandidateExpectedNet(const AEngine: TTurnEngine; const AMove: TAiMove; const AOutcomeIndex, ASims: Integer): Double;
begin
  var LState := AEngine.State;
  var LSelf := LState.Current;
  var LSum: Double := 0;
  for var D := 1 to ASims do
  begin
    var LWorld := Determinize(LState, LSelf);
    try
      var LWEngine := TTurnEngine.Create(LWorld, AEngine.Rules);
      try
        LWEngine.CollectEvents := False;
        ExecuteMove(LWEngine, AMove);
        RunToTerminal(LWEngine);
        LSum := LSum + OutcomeFromEngine(LWEngine, AOutcomeIndex);
      finally
        LWEngine.Free;
      end;
    finally
      LWorld.Free;
    end;
  end;

  Result := LSum / ASims;
end;

// 상위 후보를 결정화 몬테카를로로 정밀 평가해 최선수를 고른다. AOutcomeIndex의 순손익을 목적함수로
// 쓰므로, 평소엔 자기(=현재 플레이어) 인덱스를, 밀어주기 피드모드에선 수락자 인덱스를 넘긴다.
// AUseGiftBreak가 True면 사실상 동점인 후보들 사이에서 상대 족보를 덜 완성시켜 주는 쪽을 고른다(피드모드에선 끔).
function TAiPlayer.BestMoveByOutcome(const AEngine: TTurnEngine; const ATopK: TArray<TAiMove>;
  const AOutcomeIndex, ASims: Integer; const AUseGiftBreak: Boolean): TAiMove;
begin
  var LState := AEngine.State;
  var LSelf := LState.Current;
  var LBestValue := -1.0e18;
  var LBestMove := ATopK[0];
  var LBestGift := 1.0e18;   // 첫 후보가 항상 기준이 되도록 크게 시작
  for var C := 0 to High(ATopK) do
  begin
    var LAvg := CandidateExpectedNet(AEngine, ATopK[C], AOutcomeIndex, ASims);

    // 수읽기 값이 확실히 더 좋으면 그대로 채택하고, 사실상 동점이면 상대 족보를 덜
    // 완성시켜 주는 쪽을 고른다(상대가 청단 2장인데 3번째 청띠를 깔아주는 악수 회피).
    var LGift: Double := 0;
    if AUseGiftBreak then
    begin
      LGift := MoveGiftRisk(LState, LSelf, ATopK[C]);
    end;

    if LAvg > LBestValue + DENY_TIE_EPS then
    begin
      LBestValue := LAvg;
      LBestMove := ATopK[C];
      LBestGift := LGift;
    end
    else
    if AUseGiftBreak and (LAvg >= LBestValue - DENY_TIE_EPS) and (LGift < LBestGift) then
    begin
      // 동점 갈림 — 값은 그대로 두고(더 낮을 수 있으므로) 수만 바꾼다
      LBestValue := Max(LBestValue, LAvg);
      LBestMove := ATopK[C];
      LBestGift := LGift;
      Inc(FDenyTieCount);
    end
    else
    if LAvg > LBestValue then
    begin
      LBestValue := LAvg;
      LBestMove := ATopK[C];
      LBestGift := LGift;
    end;
  end;

  Result := LBestMove;
end;

procedure TAiPlayer.DoPlay(const AEngine: TTurnEngine);
begin
  var LState := AEngine.State;

  // 낼 손패가 없으면 카드빚을 뒤집기로 갚는다(강제)
  if LState.CurrentPlayer.Hand.Count = 0 then
  begin
    if AEngine.CanFlipOnly then
    begin
      AEngine.FlipOnly;
    end;

    Exit;
  end;

  var LMoves := GenerateMoves(AEngine);
  if Length(LMoves) = 0 then
  begin
    Exit;
  end;

  // 쇼당 밀어주기: 자기 득점 대신 수락자(FFeedTarget)의 순손익을 최대화하는 수를 고른다.
  // 드물고 중요한 국면이라 저능력이라도 최소 세계수를 확보한다(gift-avoidance 오버레이는 끔).
  // MC 롤아웃의 이후 진행에서도 내가 계속 피드하도록 롤아웃 스코프 피드를 켠다 — 이래야
  // "지금 이 수 + 앞으로도 계속 밀어줌"의 실제 가치를 평가한다(안 켜면 이후를 자기 그리디로 봐 과소평가).
  if FFeedTarget >= 0 then
  begin
    var LTopK := TopKMoves(LMoves, TOP_K);
    FRollFeedCaller := LState.Current;
    FRollFeedTarget := FFeedTarget;
    try
      var LBest := BestMoveByOutcome(AEngine, LTopK, FFeedTarget, Max(SimCount, 4), False);
      ExecuteReal(AEngine, PickWithMistakes(LMoves, LBest));
    finally
      FRollFeedCaller := -1;
      FRollFeedTarget := -1;
    end;

    Exit;
  end;

  // 고박 유도: 상대가 고를 했고 내 승산이 낮으면, 고 안 한 상대(밀어줄 대상)는 잘되고 고건 자는 못 되게
  // 하는 수를 고른다(차등 목적함수). 롤아웃 피드도 고건 자를 견제(FRollSuppress)해 미래에도 눌러둔다.
  var LGobTarget: Integer;
  var LGobSuppress: Integer;
  if GobakFeed(AEngine, LGobTarget, LGobSuppress) then
  begin
    Inc(FGobakFeedCount);
    var LTopK := TopKMoves(LMoves, TOP_K);
    // 차등 목적함수: 밀어줄 상대(LGobTarget)는 잘되고 고건 자(LGobSuppress)는 못 되게 하는 수. 롤아웃도 견제.
    FRollFeedCaller := LState.Current;
    FRollFeedTarget := LGobTarget;
    FRollSuppress := LGobSuppress;
    try
      var LBest := BestMoveByDiff(AEngine, LTopK, LGobTarget, LGobSuppress, Max(SimCount, 4));
      ExecuteReal(AEngine, PickWithMistakes(LMoves, LBest));
    finally
      FRollFeedCaller := -1;
      FRollFeedTarget := -1;
      FRollSuppress := -1;
    end;

    Exit;
  end;

  var LSims := SimCount;
  if LSims = 0 then
  begin
    // 저능력: 1-플라이 휴리스틱 + 무작위(실수)
    ExecuteReal(AEngine, ChooseMove(LMoves));
    Exit;
  end;

  // 고능력: 상위 후보를 결정화 몬테카를로로 정밀 평가(목적함수=자기 순손익)
  var LTopK := TopKMoves(LMoves, TOP_K);
  var LBest := BestMoveByOutcome(AEngine, LTopK, LState.Current, LSims, FDenyTieBreak);

  // MC 최선수에도 능력치 비례 실수를 적용(고수↔하수 격차 확대)
  ExecuteReal(AEngine, PickWithMistakes(LMoves, LBest));
end;

procedure TAiPlayer.DoGoStop(const AEngine: TTurnEngine);
begin
  // 밀어주기 중: 여기서 스톱하면 호출자(나)가 이겨 밀어주기가 무산된다. 고를 외쳐 판을 이어
  // 수락자가 이길 기회를 계속 준다(호출자는 피드 특성상 3점에 잘 닿지 않지만 방어적으로 처리).
  if FFeedTarget >= 0 then
  begin
    AEngine.DeclareGo;
    Exit;
  end;

  var LState := AEngine.State;
  var LSelf := LState.Current;
  var LScore := AEngine.ScoreOf(LSelf).Total;
  var LSims := SimCount;

  if LSims = 0 then
  begin
    // 저능력: 단순 휴리스틱 + 무작위(배짱이 높으면 고 쪽으로 기울임)
    var LGrowth := LState.CurrentPlayer.Hand.Count;
    var LThreat := OpponentThreat(LState, LSelf) * SkillFactor;
    var LWantGo := (LGrowth >= 2) and (LThreat < LScore + 2 + (FGoBias - 50) / 12.5) and (LScore < 7);
    var LQuality := 0.4 + 0.6 * SkillFactor;
    var LDecideGo: Boolean;
    if NextFloat <= LQuality then
    begin
      LDecideGo := LWantGo;
    end
    else
    begin
      LDecideGo := NextRandom(2) = 0;
    end;

    if LDecideGo then
    begin
      AEngine.DeclareGo;
    end
    else
    begin
      AEngine.DeclareStop;
    end;

    Exit;
  end;

  // 고능력: 스톱(지금 승리) vs 고(롤아웃 기대값)를 실제 정산 손익 기준으로 비교.
  // 스톱값 = 지금 스톱 시 내 순손익(고 보너스·박 반영)
  var LStopWorld := Determinize(LState, LSelf);
  var LStopValue: Double;
  try
    var LSE := TTurnEngine.Create(LStopWorld, AEngine.Rules);
    try
      LSE.CollectEvents := False;
      LSE.DeclareStop;
      LStopValue := OutcomeFromEngine(LSE, LSelf);
    finally
      LSE.Free;
    end;
  finally
    LStopWorld.Free;
  end;
  var LGoSum: Double := 0;
  for var D := 1 to LSims do
  begin
    var LWorld := Determinize(LState, LSelf);
    try
      var LWEngine := TTurnEngine.Create(LWorld, AEngine.Rules);
      try
        LWEngine.CollectEvents := False;
        LWEngine.DeclareGo;
        RunToTerminal(LWEngine);
        LGoSum := LGoSum + OutcomeFromEngine(LWEngine, LSelf);
      finally
        LWEngine.Free;
      end;
    finally
      LWorld.Free;
    end;
  end;

  // 배짱 보정: 높으면 고 기대값을 후하게 본다(±2점 범위)
  if (LGoSum / LSims) + (FGoBias - 50) / 25.0 > LStopValue then
  begin
    AEngine.DeclareGo;
  end
  else
  begin
    AEngine.DeclareStop;
  end;
end;

procedure TAiPlayer.Act(const AEngine: TTurnEngine);
begin
  case AEngine.State.Phase of
    gpPlaying:
      begin
        DoPlay(AEngine);
      end;
    gpAwaitingGoStop:
      begin
        DoGoStop(AEngine);
      end;
  end;
end;
{$ENDREGION}

end.
