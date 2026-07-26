unit Gostop.Engine.Deal;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Generics.Collections,
  System.Generics.Defaults,
  Gostop.Engine.Cards,
  Gostop.Engine.Deck,
  Gostop.Engine.Play;
{$ENDREGION}

type
  /// <summary>딜 한 단계에서 나눠 주는 대상.</summary>
  TDealStepKind = (
    dskFloor,
    dskHand
  );

  /// <summary>딜 진행 순서의 한 단계(바닥 묶음 또는 플레이어당 손패 묶음).</summary>
  TDealStep = record
    /// <summary>이 단계가 바닥을 까는지, 손패를 돌리는지.</summary>
    Kind: TDealStepKind;
    /// <summary>바닥이면 까는 장수, 손패면 플레이어 1인당 장수.</summary>
    Count: Integer;
  end;

  /// <summary>딜(분배) 구성: 인원수·플레이어당 손패·바닥 장수.</summary>
  TDealConfig = record
    /// <summary>플레이어 수(2 이상).</summary>
    PlayerCount: Integer;
    /// <summary>플레이어당 손패 장수.</summary>
    HandSize: Integer;
    /// <summary>바닥에 까는 장수.</summary>
    FloorSize: Integer;

    /// <summary>인원수에 맞는 표준 구성을 반환합니다. 2인=10/8, 3·4인=7/6.</summary>
    /// <param name="APlayerCount">플레이어 수(2·3·4).</param>
    /// <exception cref="EHwatuError">표준값이 정의되지 않은 인원수면 발생(<see cref="Custom"/> 사용).</exception>
    class function ForPlayers(const APlayerCount: Integer): TDealConfig; static;
    /// <summary>사용자 지정 구성을 반환합니다.</summary>
    class function Custom(const APlayerCount: Integer; const AHandSize: Integer; const AFloorSize: Integer): TDealConfig; static;
    /// <summary>이 구성이 나눠 주는 총 장수(손패 합계 + 바닥).</summary>
    function DealtCount: Integer;
    /// <summary>
    ///   실물 화투 순서대로의 딜 단계 목록을 반환합니다. [바닥 묶음 → 플레이어별 손패 묶음]을
    ///   두 바퀴 돌며, 2로 나눠떨어지지 않는 잔여는 첫 바퀴가 흡수합니다
    ///   (2인=바닥4·각자5 ×2, 3·4인=바닥3·각자4 → 바닥3·각자3). 장수가 0인 단계는 제외됩니다.
    /// </summary>
    function Schedule: TArray<TDealStep>;
  end;

  /// <summary>
  ///   딜 직후의 게임 테이블 상태. 플레이어별 손패·바닥(패)·뒷패를 담으며,
  ///   담긴 모든 카드 목록의 수명을 소유한다. 각 목록에서 끝이 '맨 위(다음 뽑을 카드)'.
  /// </summary>
  TTableState = class
  private
    FHands: TObjectList<TList<THwatuCard>>;
    FFloor: TList<THwatuCard>;
    FSeonIndex: Integer;
    FStock: TList<THwatuCard>;
    function MonthWithCount(const ACards: TList<THwatuCard>; const AThreshold: Integer; out AMonth: Integer): Boolean;
  public
    /// <summary>플레이어 수만큼 빈 손패를 준비해 상태를 생성합니다.</summary>
    /// <param name="APlayerCount">플레이어 수.</param>
    constructor Create(const APlayerCount: Integer);
    destructor Destroy; override;

    /// <summary>지정한 플레이어의 손패 목록을 반환합니다(0-기반).</summary>
    function Hand(const APlayerIndex: Integer): TList<THwatuCard>;
    /// <summary>플레이어 수.</summary>
    function PlayerCount: Integer;

    /// <summary>바닥에 보너스패가 깔려 있으면 True.</summary>
    function FloorHasBonus: Boolean;
    /// <summary>바닥에 같은 월 4장(총통)이 있으면 True를 반환하고 그 월을 out으로 돌려줍니다.</summary>
    function FloorHasFourOfAKind(out AMonth: Integer): Boolean;
    /// <summary>지정 플레이어 손패에 같은 월 4장(총통)이 있으면 True를 반환하고 그 월을 out으로 돌려줍니다.</summary>
    function HandHasFourOfAKind(const APlayerIndex: Integer; out AMonth: Integer): Boolean;

    /// <summary>모든 손패를 월→종류 순으로 정렬합니다(표시용).</summary>
    procedure SortHands;
    /// <summary>사람이 읽을 수 있는 상태 요약 문자열(손패/바닥/뒷패 장수)을 반환합니다.</summary>
    function Summary: string;

    /// <summary>바닥(패) 목록. 끝이 맨 위.</summary>
    property Floor: TList<THwatuCard> read FFloor;
    /// <summary>이 딜에서 선(先)이었던 플레이어 인덱스. 첫 카드는 그 다음 자리가 받았다.</summary>
    property SeonIndex: Integer read FSeonIndex;
    /// <summary>뒷패 목록. 끝이 맨 위(다음 뽑을 카드).</summary>
    property Stock: TList<THwatuCard> read FStock;
  end;

  /// <summary>덱을 받아 고스톱 규칙대로 분배해 <see cref="TTableState"/>를 만드는 정적 딜러.</summary>
  TDealer = record
  public
    /// <summary>
    ///   주어진 덱을 실물 화투 순서(<see cref="TDealConfig.Schedule"/>)대로 분배합니다.
    ///   바닥 묶음과 손패 묶음을 번갈아 돌리며, 손패는 <b>선이 아니라 선 다음 자리부터</b> 받습니다.
    ///   남은 카드는 뒷패가 되고, 덱은 이 호출로 소진됩니다(전달한 덱의 카드 목록은 비워짐).
    /// </summary>
    /// <param name="ADeck">분배할 덱(셔플되어 있어야 함).</param>
    /// <param name="AConfig">딜 구성.</param>
    /// <param name="ASeonIndex">선(先)의 플레이어 인덱스. 첫 카드는 (선+1)번 자리가 받는다.</param>
    /// <returns>딜 결과 테이블 상태(호출자가 Free).</returns>
    /// <exception cref="EHwatuError">인원수가 2 미만이거나 덱 장수가 부족하면 발생.</exception>
    class function Deal(const ADeck: TDeck; const AConfig: TDealConfig; const ASeonIndex: Integer = 0): TTableState; static;
    /// <summary>
    ///   덱을 새로 만들어 셔플한 뒤 분배합니다. 바닥에 보너스패나 총통이 나오면 지정 횟수까지 다시 섞어 분배합니다.
    /// </summary>
    /// <param name="AConfig">딜 구성.</param>
    /// <param name="ADeckOptions">덱 구성 옵션(보너스 포함 여부 등).</param>
    /// <param name="AMaxRedeals">바닥이 무효일 때 재분배 최대 횟수. 0이면 재분배하지 않음.</param>
    /// <param name="ASeonIndex">선(先)의 플레이어 인덱스. 첫 카드는 (선+1)번 자리가 받는다.</param>
    /// <returns>딜 결과 테이블 상태(호출자가 Free).</returns>
    class function DealFresh(const AConfig: TDealConfig; const ADeckOptions: TDeckOptions; const AMaxRedeals: Integer = 0;
      const ASeonIndex: Integer = 0): TTableState; static;
    /// <summary>
    ///   손패의 시작 잠재력(광·고도리·쌍피·페어)을 점수화합니다. AFloor를 주면 바닥과의
    ///   월 매칭(첫 턴부터 먹을 기회)을 크게 가산합니다. 운 보정용 품질 지표.
    /// </summary>
    class function HandQuality(const AHand: TList<THwatuCard>; const AFloor: TList<THwatuCard> = nil): Double; static;
    /// <summary>
    ///   운 가중 손패 배정: 딜된 손패들을 품질 순으로 정렬해, 운이 높은 플레이어가 좋은 손패를
    ///   받을 확률이 높아지도록 가중 추첨으로 재배정합니다. 운이 전원 동일하면 균등 추첨과 같다.
    ///   딜 직후(이름·총통 검사 전) 1회 호출.
    /// </summary>
    /// <param name="ATable">딜 결과(손패가 교환된다).</param>
    /// <param name="ALuck">플레이어별 운(0~100). 길이는 PlayerCount와 같아야 함.</param>
    class procedure LuckReassign(const ATable: TTableState; const ALuck: array of Integer); static;
    /// <summary>바닥에 보너스패 또는 총통이 있어 재분배가 필요한지 판정합니다.</summary>
    class function NeedsRedeal(const AState: TTableState): Boolean; static;
  end;

  /// <summary>
  ///   딜 결과(<see cref="TTableState"/>)로부터 게임 상태(<see cref="TGameState"/>)를 구성하는 빌더.
  ///   턴 엔진(Gostop.Engine.Play)이 딜을 알 필요가 없도록 소비 방향(딜 → 게임 상태)만 여기서 잇는다.
  ///   (구 Gostop.Setup 유닛 — 함수 2개뿐이라 딜 산출물의 소비 지점인 이 유닛으로 병합.)
  /// </summary>
  TGameSetup = record
  public
    /// <summary>딜 결과로 기존 게임 상태의 손패·바닥·뒷패를 채웁니다(카드 값 복사).</summary>
    /// <param name="AGame">채울 게임 상태(플레이어 수가 딜과 일치해야 함).</param>
    /// <param name="ATable">분배 결과.</param>
    /// <exception cref="EHwatuError">플레이어 수가 다르면 발생.</exception>
    class procedure Load(const AGame: TGameState; const ATable: TTableState); static;
    /// <summary>딜 결과로 새 게임 상태를 만들어 반환합니다(호출자가 소유·해제).</summary>
    /// <param name="ATable">분배 결과.</param>
    /// <param name="ANames">플레이어 이름(딜 좌석 순서에 대응).</param>
    class function FromDeal(const ATable: TTableState; const ANames: array of string): TGameState; static;
  end;

implementation

{$REGION 'TDealConfig'}
class function TDealConfig.ForPlayers(const APlayerCount: Integer): TDealConfig;
begin
  case APlayerCount of
    2:
      begin
        Result := Custom(2, 10, 8);
      end;
    3:
      begin
        Result := Custom(3, 7, 6);
      end;
    4:
      begin
        Result := Custom(4, 7, 6);
      end;
  else
    begin
      raise EHwatuError.CreateFmt('%d인 표준 딜 구성이 정의되지 않았습니다. TDealConfig.Custom을 사용하세요.', [APlayerCount]);
    end;
  end;
end;

class function TDealConfig.Custom(const APlayerCount: Integer; const AHandSize: Integer; const AFloorSize: Integer): TDealConfig;
begin
  Result.PlayerCount := APlayerCount;
  Result.HandSize := AHandSize;
  Result.FloorSize := AFloorSize;
end;

function TDealConfig.DealtCount: Integer;
begin
  Result := PlayerCount * HandSize + FloorSize;
end;

function TDealConfig.Schedule: TArray<TDealStep>;

  function Step(const AKind: TDealStepKind; const ACount: Integer): TDealStep;
  begin
    Result.Kind := AKind;
    Result.Count := ACount;
  end;

begin
  // 실물 화투 리듬: [바닥 묶음 → 플레이어별 손패 묶음]을 두 바퀴 돈다.
  // 2로 나눠떨어지지 않는 잔여는 첫 바퀴가 흡수한다(3·4인 손패 7장 → 첫 바퀴 4장, 둘째 바퀴 3장).
  var LFloorLast := FloorSize div 2;
  var LHandLast := HandSize div 2;

  var LSteps := TList<TDealStep>.Create;
  try
    LSteps.Add(Step(dskFloor, FloorSize - LFloorLast));
    LSteps.Add(Step(dskHand, HandSize - LHandLast));
    LSteps.Add(Step(dskFloor, LFloorLast));
    LSteps.Add(Step(dskHand, LHandLast));

    // 장수가 0인 단계(예: 바닥 없는 커스텀 구성)는 순서에서 뺀다
    for var I := LSteps.Count - 1 downto 0 do
    begin
      if LSteps[I].Count <= 0 then
      begin
        LSteps.Delete(I);
      end;
    end;

    Result := LSteps.ToArray;
  finally
    LSteps.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TTableState'}
constructor TTableState.Create(const APlayerCount: Integer);
begin
  inherited Create;
  FHands := TObjectList<TList<THwatuCard>>.Create(True);
  for var I := 0 to APlayerCount - 1 do
  begin
    FHands.Add(TList<THwatuCard>.Create);
  end;

  FFloor := TList<THwatuCard>.Create;
  FStock := TList<THwatuCard>.Create;
end;

destructor TTableState.Destroy;
begin
  FreeAndNil(FStock);
  FreeAndNil(FFloor);
  FreeAndNil(FHands);
  inherited Destroy;
end;

function TTableState.Hand(const APlayerIndex: Integer): TList<THwatuCard>;
begin
  Result := FHands[APlayerIndex];
end;

function TTableState.PlayerCount: Integer;
begin
  Result := FHands.Count;
end;

function TTableState.MonthWithCount(const ACards: TList<THwatuCard>; const AThreshold: Integer; out AMonth: Integer): Boolean;
var
  LCounts: array [1 .. 12] of Integer;
begin
  for var M := 1 to 12 do
  begin
    LCounts[M] := 0;
  end;

  for var LCard in ACards do
  begin
    if (LCard.Month >= 1) and (LCard.Month <= 12) then
    begin
      Inc(LCounts[LCard.Month]);
    end;
  end;

  for var M := 1 to 12 do
  begin
    if LCounts[M] >= AThreshold then
    begin
      AMonth := M;
      Exit(True);
    end;
  end;

  AMonth := 0;
  Result := False;
end;

function TTableState.FloorHasBonus: Boolean;
begin
  for var LCard in FFloor do
  begin
    if LCard.Kind = hkBonus then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TTableState.FloorHasFourOfAKind(out AMonth: Integer): Boolean;
begin
  Result := MonthWithCount(FFloor, 4, AMonth);
end;

function TTableState.HandHasFourOfAKind(const APlayerIndex: Integer; out AMonth: Integer): Boolean;
begin
  Result := MonthWithCount(FHands[APlayerIndex], 4, AMonth);
end;

procedure TTableState.SortHands;
begin
  var LComparer := TComparer<THwatuCard>.Construct(
    function(const ALeft: THwatuCard; const ARight: THwatuCard): Integer
    begin
      Result := ALeft.Month - ARight.Month;
      if Result = 0 then
      begin
        Result := Ord(ALeft.Kind) - Ord(ARight.Kind);
      end;

      if Result = 0 then
      begin
        Result := ALeft.Ordinal - ARight.Ordinal;
      end;
    end);

  for var LHand in FHands do
  begin
    LHand.Sort(LComparer);
  end;
end;

function TTableState.Summary: string;
begin
  var LBuilder := TStringBuilder.Create;
  try
    for var I := 0 to FHands.Count - 1 do
    begin
      LBuilder.AppendFormat('P%d 손패=%d  ', [I + 1, FHands[I].Count]);
    end;

    LBuilder.AppendFormat('바닥=%d  뒷패=%d', [FFloor.Count, FStock.Count]);
    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TDealer'}
class function TDealer.Deal(const ADeck: TDeck; const AConfig: TDealConfig; const ASeonIndex: Integer): TTableState;
begin
  if AConfig.PlayerCount < 2 then
  begin
    raise EHwatuError.CreateFmt('플레이어 수는 2명 이상이어야 합니다(요청: %d).', [AConfig.PlayerCount]);
  end;

  if ADeck.Count < AConfig.DealtCount then
  begin
    raise EHwatuError.CreateFmt('덱이 %d장뿐이라 %d장을 분배할 수 없습니다.', [ADeck.Count, AConfig.DealtCount]);
  end;

  // 음수·범위 밖 인덱스도 좌석 순환으로 정규화
  var LSeon := ((ASeonIndex mod AConfig.PlayerCount) + AConfig.PlayerCount) mod AConfig.PlayerCount;

  Result := TTableState.Create(AConfig.PlayerCount);
  try
    Result.FSeonIndex := LSeon;

    for var LStep in AConfig.Schedule do
    begin
      case LStep.Kind of
        dskFloor:
          begin
            for var K := 1 to LStep.Count do
            begin
              Result.Floor.Add(ADeck.Draw);
            end;
          end;
        dskHand:
          begin
            // 선은 마지막에 받는다 — 첫 묶음은 선 다음 자리부터 좌석 순환으로
            for var LTurn := 1 to AConfig.PlayerCount do
            begin
              var LSeat := (LSeon + LTurn) mod AConfig.PlayerCount;
              for var K := 1 to LStep.Count do
              begin
                Result.Hand(LSeat).Add(ADeck.Draw);
              end;
            end;
          end;
      end;
    end;

    // 뒷패: 남은 카드를 순서 그대로(끝=맨 위) 이관
    Result.Stock.AddRange(ADeck.Cards);
    ADeck.Cards.Clear;
  except
    Result.Free;
    raise;
  end;
end;

class function TDealer.NeedsRedeal(const AState: TTableState): Boolean;
var
  LMonth: Integer;
begin
  Result := AState.FloorHasBonus or AState.FloorHasFourOfAKind(LMonth);
end;

class function TDealer.DealFresh(const AConfig: TDealConfig; const ADeckOptions: TDeckOptions; const AMaxRedeals: Integer;
  const ASeonIndex: Integer): TTableState;
begin
  var LDeck := TDeck.Create(ADeckOptions);
  try
    Result := nil;
    try
      var LAttempt := 0;
      while True do
      begin
        LDeck.Build(ADeckOptions);
        LDeck.Shuffle;

        FreeAndNil(Result);
        Result := Deal(LDeck, AConfig, ASeonIndex);

        if (LAttempt >= AMaxRedeals) or (not NeedsRedeal(Result)) then
        begin
          Break;
        end;

        Inc(LAttempt);
      end;
    except
      FreeAndNil(Result);
      raise;
    end;
  finally
    LDeck.Free;
  end;
end;

class function TDealer.HandQuality(const AHand: TList<THwatuCard>; const AFloor: TList<THwatuCard>): Double;
var
  LMonthCount: array [0 .. 12] of Integer;
  LFloorMonth: array [0 .. 12] of Integer;
begin
  Result := 0;
  for var M := 0 to 12 do
  begin
    LMonthCount[M] := 0;
    LFloorMonth[M] := 0;
  end;

  if AFloor <> nil then
  begin
    for var LCard in AFloor do
    begin
      if (LCard.Month >= 1) and (LCard.Month <= 12) then
      begin
        Inc(LFloorMonth[LCard.Month]);
      end;
    end;
  end;

  for var LCard in AHand do
  begin
    case LCard.Kind of
      hkBright:
        begin
          Result := Result + 3.0;
        end;
      hkAnimal:
        begin
          if LCard.IsGodori then
          begin
            Result := Result + 2.5;
          end
          else
          begin
            Result := Result + 1.2;
          end;
        end;
      hkRibbon:
        begin
          Result := Result + 1.2;
        end;
      hkJunk, hkBonus:
        begin
          Result := Result + LCard.JunkValue * 0.6;
        end;
    end;

    if (LCard.Month >= 1) and (LCard.Month <= 12) then
    begin
      Inc(LMonthCount[LCard.Month]);
    end;
  end;

  // 같은 월 페어/트리플은 먹을 기회·흔들기 잠재력
  for var M := 1 to 12 do
  begin
    if LMonthCount[M] = 2 then
    begin
      Result := Result + 0.8;
    end
    else
    if LMonthCount[M] >= 3 then
    begin
      Result := Result + 2.0;
    end;

    // 바닥과의 월 매칭: 첫 턴부터 먹을 수 있는 기회(가장 실효적인 이점)
    if (LMonthCount[M] > 0) and (LFloorMonth[M] > 0) then
    begin
      Result := Result + 1.5 * Min(LMonthCount[M], LFloorMonth[M]);
    end;
  end;
end;

class procedure TDealer.LuckReassign(const ATable: TTableState; const ALuck: array of Integer);
begin
  var LCount := ATable.PlayerCount;
  if (LCount < 2) or (Length(ALuck) < LCount) then
  begin
    Exit;
  end;

  // 손패 스냅샷 + 품질 내림차순 정렬
  var LHands: TArray<TArray<THwatuCard>>;
  var LQuality: TArray<Double>;
  var LOrder: TArray<Integer>;
  SetLength(LHands, LCount);
  SetLength(LQuality, LCount);
  SetLength(LOrder, LCount);
  for var I := 0 to LCount - 1 do
  begin
    LHands[I] := ATable.Hand(I).ToArray;
    LQuality[I] := HandQuality(ATable.Hand(I), ATable.Floor);   // 바닥 시너지 포함
    LOrder[I] := I;
  end;

  for var I := 0 to LCount - 2 do
  begin
    for var J := I + 1 to LCount - 1 do
    begin
      if LQuality[LOrder[J]] > LQuality[LOrder[I]] then
      begin
        var LTmp := LOrder[I];
        LOrder[I] := LOrder[J];
        LOrder[J] := LTmp;
      end;
    end;
  end;

  // 좋은 손패부터, 남은 플레이어 중 운 가중 추첨으로 주인 결정
  var LTaken: TArray<Boolean>;
  SetLength(LTaken, LCount);
  for var D := 0 to LCount - 1 do
  begin
    var LTotal := 0;
    for var P := 0 to LCount - 1 do
    begin
      if not LTaken[P] then
      begin
        LTotal := LTotal + ALuck[P] + 10;   // +10: 운 0도 최소 확률 보장
      end;
    end;

    var LPickValue := Random(LTotal);
    var LWinner := -1;
    for var P := 0 to LCount - 1 do
    begin
      if LTaken[P] then
      begin
        Continue;
      end;

      Dec(LPickValue, ALuck[P] + 10);
      if LPickValue < 0 then
      begin
        LWinner := P;
        Break;
      end;
    end;

    if LWinner < 0 then
    begin
      // 반올림 잔여 안전망: 남은 첫 플레이어
      for var P := 0 to LCount - 1 do
      begin
        if not LTaken[P] then
        begin
          LWinner := P;
          Break;
        end;
      end;
    end;

    LTaken[LWinner] := True;
    ATable.Hand(LWinner).Clear;
    ATable.Hand(LWinner).AddRange(LHands[LOrder[D]]);
  end;
end;
{$ENDREGION}

{$REGION 'TGameSetup'}
class procedure TGameSetup.Load(const AGame: TGameState; const ATable: TTableState);
begin
  if ATable.PlayerCount <> AGame.PlayerCount then
  begin
    raise EHwatuError.CreateFmt('딜 플레이어 수(%d)가 게임 상태(%d)와 다릅니다.', [ATable.PlayerCount, AGame.PlayerCount]);
  end;

  for var I := 0 to AGame.PlayerCount - 1 do
  begin
    AGame.Player(I).Hand.Clear;
    AGame.Player(I).Hand.AddRange(ATable.Hand(I));
    AGame.Player(I).Captured.Clear;
  end;

  AGame.Floor.Clear;
  AGame.Floor.AddRange(ATable.Floor);
  AGame.Stock.Clear;
  AGame.Stock.AddRange(ATable.Stock);
  AGame.Current := ATable.SeonIndex;   // 첫 차례는 선 — 딜 순서(선 다음부터 배분)와는 별개
  AGame.Phase := gpPlaying;
  AGame.Winner := -1;
  AGame.Events.Clear;
  AGame.BbeokCreator.Clear;
  AGame.PlayCount := 0;
end;

class function TGameSetup.FromDeal(const ATable: TTableState; const ANames: array of string): TGameState;
begin
  Result := TGameState.Create(ANames);
  try
    Load(Result, ATable);
  except
    Result.Free;
    raise;
  end;
end;
{$ENDREGION}

end.
