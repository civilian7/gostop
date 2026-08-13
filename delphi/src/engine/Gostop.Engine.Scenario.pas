unit Gostop.Engine.Scenario;

// 딜 시점에 확정되는 상황(폭탄 가능·총통·보너스 등)을 만족하는 덱 시드를 찾아 준다.
// 원하는 상황이 우연히 나올 때까지 판을 반복하는 대신, 시드를 지정해 그 판으로 바로 시작하기 위한 것.
//
// 진행에 따라 갈리는 상황(뻑·따닥·쪽·고박)은 여기서 다루지 않는다 — 사람이 어떻게 치느냐에 달려
// 시드로 보장할 수 없고, 그건 기록-재생(리플레이)의 영역이다.

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  Gostop.Engine.Cards,
  Gostop.Engine.Deck,
  Gostop.Engine.Deal;
{$ENDREGION}

type
  /// <summary>딜만으로 판정할 수 있는 시나리오 종류.</summary>
  TScenarioKind = (
    sckNone,
    sckBomb,        // 손패에 같은 월 3장 + 바닥에도 그 월 → 폭탄을 칠 수 있다
    sckShake,       // 손패에 같은 월 3장 → 흔들 수 있다
    sckChongtong,   // 손패에 같은 월 4장 → 총통(즉시 승리)
    sckBonus,       // 손패에 보너스패
    sckBbeok        // 바닥에 같은 월 3장 → 첫뻑
  );

  TScenarioKindHelper = record helper for TScenarioKind
    function ToString: string;
  end;

  /// <summary>딜을 반복 생성해 시나리오 조건을 만족하는 덱 시드를 찾는 탐색기.</summary>
  TScenarioFinder = record
  private
    class function MonthCountInHand(const ATable: TTableState; const ASeatIndex: Integer;
      const AMonth: Integer): Integer; static;
    class function MonthCountOnFloor(const ATable: TTableState; const AMonth: Integer): Integer; static;
  public
    /// <summary>명령행 키워드를 시나리오 종류로 해석합니다(대소문자 무시).</summary>
    /// <param name="AText">시나리오 키(bomb/shake/chongtong/bonus/bbeok).</param>
    /// <param name="AKind">해석된 종류.</param>
    /// <returns>알려진 키면 True.</returns>
    class function Parse(const AText: string; out AKind: TScenarioKind): Boolean; static;

    /// <summary>사용할 수 있는 시나리오 키 목록(안내 문구용).</summary>
    class function KeyList: string; static;

    /// <summary>딜 결과가 지정 좌석 기준으로 시나리오 조건을 만족하는지 판정합니다.</summary>
    /// <param name="ATable">판정할 딜 결과.</param>
    /// <param name="AKind">시나리오 종류. <c>sckNone</c>이면 항상 True.</param>
    /// <param name="ASeatIndex">조건을 볼 좌석(게임 인덱스). 바닥 조건에는 쓰이지 않습니다.</param>
    class function Matches(const ATable: TTableState; const AKind: TScenarioKind;
      const ASeatIndex: Integer): Boolean; static;

    /// <summary>
    ///   시드를 <c>AStartSeed</c>부터 1씩 올려 가며 딜해 보고, 조건을 만족하는 첫 시드를 돌려줍니다.
    ///   딜만 수행하고 플레이는 돌리지 않으므로 수천 시드도 즉시 훑습니다.
    /// </summary>
    /// <param name="AKind">찾을 시나리오.</param>
    /// <param name="AOptions">덱 구성(보너스패 포함 여부 등) — 실제 게임과 같아야 합니다.</param>
    /// <param name="APlayerCount">인원수(2·3).</param>
    /// <param name="ASeonIndex">선(先)의 게임 인덱스 — 딜 순서가 달라지므로 실제와 같아야 합니다.</param>
    /// <param name="ASeatIndex">조건을 볼 좌석(보통 사람).</param>
    /// <param name="AStartSeed">탐색 시작 시드.</param>
    /// <param name="AMaxTries">최대 시도 횟수.</param>
    /// <param name="ASeed">찾은 시드.</param>
    /// <returns>찾았으면 True. 못 찾으면 False(이때 <paramref name="ASeed"/>는 0).</returns>
    class function FindSeed(const AKind: TScenarioKind; const AOptions: TDeckOptions;
      const APlayerCount, ASeonIndex, ASeatIndex: Integer;
      const AStartSeed: Cardinal; const AMaxTries: Integer; out ASeed: Cardinal): Boolean; static;
  end;

implementation

{$REGION 'TScenarioKindHelper'}
function TScenarioKindHelper.ToString: string;
begin
  case Self of
    sckBomb:
      begin
        Result := '폭탄';
      end;
    sckShake:
      begin
        Result := '흔들기';
      end;
    sckChongtong:
      begin
        Result := '총통';
      end;
    sckBonus:
      begin
        Result := '보너스패';
      end;
    sckBbeok:
      begin
        Result := '첫뻑';
      end;
  else
    begin
      Result := '없음';
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TScenarioFinder'}
class function TScenarioFinder.KeyList: string;
begin
  Result := 'bomb, shake, chongtong, bonus, bbeok';
end;

class function TScenarioFinder.MonthCountInHand(const ATable: TTableState; const ASeatIndex: Integer;
  const AMonth: Integer): Integer;
begin
  Result := 0;
  for var LCard in ATable.Hand(ASeatIndex) do
  begin
    if LCard.Month = AMonth then
    begin
      Inc(Result);
    end;
  end;
end;

class function TScenarioFinder.MonthCountOnFloor(const ATable: TTableState; const AMonth: Integer): Integer;
begin
  Result := 0;
  for var LCard in ATable.Floor do
  begin
    if LCard.Month = AMonth then
    begin
      Inc(Result);
    end;
  end;
end;

class function TScenarioFinder.Matches(const ATable: TTableState; const AKind: TScenarioKind;
  const ASeatIndex: Integer): Boolean;
begin
  if AKind = sckNone then
  begin
    Exit(True);
  end;

  if (ASeatIndex < 0) or (ASeatIndex >= ATable.PlayerCount) then
  begin
    Exit(False);
  end;

  if AKind = sckBonus then
  begin
    for var LCard in ATable.Hand(ASeatIndex) do
    begin
      if LCard.Kind = hkBonus then
      begin
        Exit(True);
      end;
    end;

    Exit(False);
  end;

  if AKind = sckBbeok then
  begin
    for var LMonth := 1 to 12 do
    begin
      if MonthCountOnFloor(ATable, LMonth) >= 3 then
      begin
        Exit(True);
      end;
    end;

    Exit(False);
  end;

  // 나머지는 모두 '손패의 같은 월 장수' 조건 — 폭탄만 바닥까지 함께 본다
  for var LMonth := 1 to 12 do
  begin
    var LInHand := MonthCountInHand(ATable, ASeatIndex, LMonth);
    case AKind of
      sckBomb:
        begin
          if (LInHand >= 3) and (MonthCountOnFloor(ATable, LMonth) >= 1) then
          begin
            Exit(True);
          end;
        end;
      sckShake:
        begin
          if LInHand >= 3 then
          begin
            Exit(True);
          end;
        end;
      sckChongtong:
        begin
          if LInHand >= 4 then
          begin
            Exit(True);
          end;
        end;
    end;
  end;

  Result := False;
end;

class function TScenarioFinder.Parse(const AText: string; out AKind: TScenarioKind): Boolean;
begin
  AKind := sckNone;
  var LKey := LowerCase(Trim(AText));
  if LKey = 'bomb' then
  begin
    AKind := sckBomb;
  end
  else
  if LKey = 'shake' then
  begin
    AKind := sckShake;
  end
  else
  if LKey = 'chongtong' then
  begin
    AKind := sckChongtong;
  end
  else
  if LKey = 'bonus' then
  begin
    AKind := sckBonus;
  end
  else
  if LKey = 'bbeok' then
  begin
    AKind := sckBbeok;
  end;

  Result := AKind <> sckNone;
end;

class function TScenarioFinder.FindSeed(const AKind: TScenarioKind; const AOptions: TDeckOptions;
  const APlayerCount, ASeonIndex, ASeatIndex: Integer;
  const AStartSeed: Cardinal; const AMaxTries: Integer; out ASeed: Cardinal): Boolean;
begin
  ASeed := 0;
  if AKind = sckNone then
  begin
    Exit(False);
  end;

  var LConfig := TDealConfig.ForPlayers(APlayerCount);
  for var I := 0 to AMaxTries - 1 do
  begin
    var LSeed := AStartSeed + Cardinal(I);
    var LDeck := TDeck.Create(AOptions);
    try
      LDeck.Shuffle(LSeed);
      var LTable := TDealer.Deal(LDeck, LConfig, ASeonIndex);
      try
        if Matches(LTable, AKind, ASeatIndex) then
        begin
          ASeed := LSeed;
          Exit(True);
        end;
      finally
        LTable.Free;
      end;
    finally
      LDeck.Free;
    end;
  end;

  Result := False;
end;
{$ENDREGION}

end.
