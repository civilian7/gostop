unit Gostop.Sim.Replay;

// [시뮬레이터/리플레이 전용 — {$IFDEF SIMULATOR} 빌드에서만 실체가 컴파일된다]
// 하드코딩하기 힘든 상황(역고·3고·4고·총통·쇼당 등)을 재현하기 위한 '플레이 레코드' 포맷.
// 시뮬레이터가 판을 돌리다 목표 상황이 나오면 그 판의 { 설정 + 딜 덱 순서 + 선(先) + 결정 수 시퀀스 }를
// 이 포맷으로 파일에 저장하고, 앱이 --replay 로 그 파일을 받아 그대로 재생(주입·적용)한다.
// RNG 결정론이 아니라 '기록된 결과를 되먹임'하는 방식이라 재현이 완벽하다.
//
// SIMULATOR 정의가 없으면 이 유닛은 빈 유닛으로 컴파일되어 프로덕션 빌드에 아무 영향이 없다.

interface

{$IFDEF SIMULATOR}
{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.JSON,
  System.IOUtils,
  System.Generics.Collections,
  Gostop.Engine.Deck,
  Gostop.Engine.Play;
{$ENDREGION}

type
  /// <summary>기록되는 결정(수)의 종류. 파라미터(A/B/C)의 의미는 종류별로 다르다.
  /// 엔진 액션과 1:1 대응(재생 시 리플레이 에이전트가 같은 엔진 메서드를 호출).</summary>
  TSimMoveKind = (
    smkPlayCard,      // PlayHandCard  — A=손패 인덱스, B=바닥 선택(0=자동/없음)
    smkFlipChoice,    // ResolveFlipChoice — A=선택지 ordinal
    smkBonusDraw,     // ResolveBonusDraw  — A=뒷패(스톡) 인덱스
    smkGo,            // DeclareGo
    smkStop,          // DeclareStop
    smkNagari,        // DeclareNagari (쇼당 둘 다 수락)
    smkChongtong,     // DeclareChongtong — A=플레이어 인덱스
    smkShake,         // DeclareShake — A=월
    smkBomb,          // PlayBomb — A=월
    smkFlipOnly,      // FlipOnly (카드빚 뒤집기만)
    smkNegotiation,   // 4인 광 협상 — A=P2포기?(1/0), B=P3포기?, C=P4광팔기?
    smkShodang,       // 3인 쇼당 — A=1이면 받기(수락), 0이면 거절
    smkGiriCut        // 기리 컷 — A=컷 인덱스(-1=퉁)
  );

  /// <summary>한 개의 기록된 결정.</summary>
  TSimMove = record
    Kind: TSimMoveKind;
    Player: Integer;   // 결정 주체(게임 인덱스). 재생 시 검증·표시용(적용은 순서대로).
    A: Integer;
    B: Integer;
    C: Integer;
  end;

  /// <summary>
  ///   한 판의 완결적 플레이 레코드. 이것만 있으면 그 판을 그대로 재생할 수 있다.
  ///   딜 덱은 셔플된 전체 순서를 AssetId 로 담아 딜을 정확히 재현하고, 선(先)·협상·쇼당·플레이·고스톱 등
  ///   모든 결정은 Moves 시퀀스로 되먹인다.
  /// </summary>
  TPlayRecord = record
  public
    // ── 설정 ──
    PlayerCount: Integer;    // 2/3/4
    AiSkill: Integer;        // 게임 레벨(30/50/70/100)
    HumanRow: Integer;       // 사람 시트 행(-1=관전/전 AI — 재생은 항상 관전으로)
    Bonus: Boolean;          // 보너스패 3장 포함 여부(덱 구성)

    // ── 딜 재현 ──
    DeckAssets: TArray<string>;   // 딜에 쓰인 셔플된 덱 전체(위→아래 순서, AssetId)
    SeonWinner: Integer;          // 선(先) 물리 위치(Ord). -1=미기록(재생 시 결정)

    // ── 진행 재현 ──
    Moves: TArray<TSimMove>;

    // ── 메타(참고용) ──
    TargetSituation: string;      // 무엇을 노려 저장했는지(예: '4고', '총통', '쇼당')
    Note: string;

    /// <summary>레코드를 JSON 으로 직렬화한다.</summary>
    function ToJson: string;
    /// <summary>JSON 문자열에서 레코드를 복원한다.</summary>
    class function FromJson(const AJson: string): TPlayRecord; static;
    /// <summary>파일로 저장한다(UTF-8).</summary>
    procedure SaveToFile(const APath: string);
    /// <summary>파일에서 로드한다(UTF-8). 없거나 손상되면 예외.</summary>
    class function LoadFromFile(const APath: string): TPlayRecord; static;

    /// <summary>수(move)를 하나 추가한다(기록 시).</summary>
    procedure AddMove(const AKind: TSimMoveKind; const APlayer, AA, AB, AC: Integer);
  end;

  /// <summary>전역 시뮬레이터 모드.</summary>
  TSimMode = (
    smIdle,
    smRecording,
    smReplaying
  );

var
  /// <summary>전역 기록/재생 모드. 엔진 액션 훅({$IFDEF SIMULATOR})이 이 값을 보고 동작한다.</summary>
  GSimMode: TSimMode;

/// <summary>새 판 기록을 시작한다(누적 버퍼를 비우고 모드를 기록으로).</summary>
procedure SimBeginRecord;
/// <summary>엔진 액션 훅 — 기록 모드일 때만 수를 누적한다(그 외 무시).</summary>
procedure SimRecordMove(const AKind: TSimMoveKind; const APlayer, AA, AB, AC: Integer);
/// <summary>기록된 수 시퀀스를 반환한다(판 종료 후).</summary>
function SimRecordedMoves: TArray<TSimMove>;
/// <summary>레코드의 수 시퀀스로 재생 큐를 준비한다(모드를 재생으로).</summary>
procedure SimBeginReplay(const ARecord: TPlayRecord);
/// <summary>재생: 다음 수를 꺼낸다. 더 없으면 False.</summary>
function SimNextMove(out AMove: TSimMove): Boolean;

// ── 리플레이(파일 재생) API ──────────────────────────────────────────────────
/// <summary>
///   플레이 레코드 파일을 로드해 재생 준비를 마친다(성공 True). 선두의 협상(smkNegotiation) 수는
///   분리해 두고, 엔진 수 큐 커서는 그 다음부터 시작한다. 로드/파싱 실패 시 False.
/// </summary>
function SimLoadReplay(const APath: string): Boolean;
/// <summary>리플레이 모드가 활성(파일 로드 성공)인가.</summary>
function SimReplayActive: Boolean;
/// <summary>로드된 재생 레코드(설정·덱·선 등 참조용).</summary>
function SimReplayRecord: TPlayRecord;
/// <summary>
///   덱을 레코드의 DeckAssets 순서(위→아래)로 재구성한다(셔플 대체). 재생 시 딜을 정확히 재현하기 위해
///   셔플/기리 대신 이 함수로 덱 순서를 주입한다.
/// </summary>
/// <exception cref="Exception">알 수 없는 AssetId 가 있으면 발생.</exception>
procedure SimInjectDeck(const ADeck: TDeck);
/// <summary>
///   4인 광 협상(선두 smkNegotiation) 결정을 돌려준다(A=P2포기, B=P3포기, C=P4광팔기). 협상 수가
///   있으면 True(4인 레코드), 없으면 False(2/3인). 재생 시 협상 UI를 스킵하고 이 값으로 자동 처리한다.
/// </summary>
function SimReplayNegotiation(out AP2GiveUp, AP3GiveUp, AP4Sell: Boolean): Boolean;
/// <summary>남은(아직 소비 안 된) 엔진 수의 개수. 0이면 큐 소진(정상 종료 검증용).</summary>
function SimReplayRemaining: Integer;
/// <summary>
///   기록된 수를 순서대로 꺼내 엔진에 되먹이는 재생 에이전트를 만든다(IPlayerAgent). 전 시트가 같은
///   전역 큐를 공유하므로, 게임이 기록 순서대로 Act를 호출하면 그대로 원판이 재현된다.
/// </summary>
function SimCreateReplayAgent: IPlayerAgent;
{$ENDIF}

implementation

{$IFDEF SIMULATOR}
{$REGION 'uses'}
uses
  Gostop.Engine.Cards;   // AssetId → THwatuCard 매핑(카탈로그)
{$ENDREGION}

{$REGION 'TPlayRecord'}
procedure TPlayRecord.AddMove(const AKind: TSimMoveKind; const APlayer, AA, AB, AC: Integer);
begin
  var LMove: TSimMove;
  LMove.Kind := AKind;
  LMove.Player := APlayer;
  LMove.A := AA;
  LMove.B := AB;
  LMove.C := AC;
  Moves := Moves + [LMove];
end;

function TPlayRecord.ToJson: string;
begin
  var LRoot := TJSONObject.Create;
  try
    LRoot.AddPair('playerCount', TJSONNumber.Create(PlayerCount));
    LRoot.AddPair('aiSkill', TJSONNumber.Create(AiSkill));
    LRoot.AddPair('humanRow', TJSONNumber.Create(HumanRow));
    LRoot.AddPair('bonus', TJSONBool.Create(Bonus));
    LRoot.AddPair('seonWinner', TJSONNumber.Create(SeonWinner));
    LRoot.AddPair('targetSituation', TargetSituation);
    LRoot.AddPair('note', Note);

    var LDeck := TJSONArray.Create;
    for var LAsset in DeckAssets do
    begin
      LDeck.Add(LAsset);
    end;

    LRoot.AddPair('deck', LDeck);

    var LMoves := TJSONArray.Create;
    for var LMove in Moves do
    begin
      var LObj := TJSONObject.Create;
      LObj.AddPair('k', TJSONNumber.Create(Ord(LMove.Kind)));
      LObj.AddPair('p', TJSONNumber.Create(LMove.Player));
      LObj.AddPair('a', TJSONNumber.Create(LMove.A));
      LObj.AddPair('b', TJSONNumber.Create(LMove.B));
      LObj.AddPair('c', TJSONNumber.Create(LMove.C));
      LMoves.Add(LObj);
    end;

    LRoot.AddPair('moves', LMoves);

    Result := LRoot.Format(2);
  finally
    LRoot.Free;
  end;
end;

class function TPlayRecord.FromJson(const AJson: string): TPlayRecord;
begin
  Result := Default(TPlayRecord);
  Result.SeonWinner := -1;
  Result.HumanRow := -1;

  var LValue := TJSONObject.ParseJSONValue(AJson);
  if not (LValue is TJSONObject) then
  begin
    LValue.Free;
    raise Exception.Create('플레이 레코드 JSON 형식이 아닙니다.');
  end;

  try
    var LRoot := TJSONObject(LValue);
    Result.PlayerCount := LRoot.GetValue<Integer>('playerCount', 2);
    Result.AiSkill := LRoot.GetValue<Integer>('aiSkill', 70);
    Result.HumanRow := LRoot.GetValue<Integer>('humanRow', -1);
    Result.Bonus := LRoot.GetValue<Boolean>('bonus', True);
    Result.SeonWinner := LRoot.GetValue<Integer>('seonWinner', -1);
    Result.TargetSituation := LRoot.GetValue<string>('targetSituation', '');
    Result.Note := LRoot.GetValue<string>('note', '');

    var LDeck: TJSONArray;
    if LRoot.TryGetValue<TJSONArray>('deck', LDeck) then
    begin
      SetLength(Result.DeckAssets, LDeck.Count);
      for var I := 0 to LDeck.Count - 1 do
      begin
        Result.DeckAssets[I] := LDeck.Items[I].Value;
      end;
    end;

    var LMoves: TJSONArray;
    if LRoot.TryGetValue<TJSONArray>('moves', LMoves) then
    begin
      SetLength(Result.Moves, LMoves.Count);
      for var I := 0 to LMoves.Count - 1 do
      begin
        var LObj := LMoves.Items[I] as TJSONObject;
        Result.Moves[I].Kind := TSimMoveKind(LObj.GetValue<Integer>('k', 0));
        Result.Moves[I].Player := LObj.GetValue<Integer>('p', -1);
        Result.Moves[I].A := LObj.GetValue<Integer>('a', 0);
        Result.Moves[I].B := LObj.GetValue<Integer>('b', 0);
        Result.Moves[I].C := LObj.GetValue<Integer>('c', 0);
      end;
    end;
  finally
    LValue.Free;
  end;
end;

procedure TPlayRecord.SaveToFile(const APath: string);
begin
  TFile.WriteAllText(APath, ToJson, TEncoding.UTF8);
end;

class function TPlayRecord.LoadFromFile(const APath: string): TPlayRecord;
begin
  if not TFile.Exists(APath) then
  begin
    raise Exception.CreateFmt('플레이 레코드 파일이 없습니다: %s', [APath]);
  end;

  Result := FromJson(TFile.ReadAllText(APath, TEncoding.UTF8));
end;
{$ENDREGION}

{$REGION '전역 기록/재생'}
var
  GRecBuffer: TArray<TSimMove>;
  GReplayMoves: TArray<TSimMove>;
  GReplayCursor: Integer;
  GReplayRecord: TPlayRecord;
  GReplayActive: Boolean;
  GReplayNegoPresent: Boolean;
  GReplayP2GiveUp: Boolean;
  GReplayP3GiveUp: Boolean;
  GReplayP4Sell: Boolean;

procedure SimBeginRecord;
begin
  SetLength(GRecBuffer, 0);
  GSimMode := smRecording;
end;

procedure SimRecordMove(const AKind: TSimMoveKind; const APlayer, AA, AB, AC: Integer);
begin
  if GSimMode <> smRecording then
  begin
    Exit;
  end;

  var LMove: TSimMove;
  LMove.Kind := AKind;
  LMove.Player := APlayer;
  LMove.A := AA;
  LMove.B := AB;
  LMove.C := AC;
  GRecBuffer := GRecBuffer + [LMove];
end;

function SimRecordedMoves: TArray<TSimMove>;
begin
  Result := GRecBuffer;
end;

procedure SimBeginReplay(const ARecord: TPlayRecord);
begin
  GReplayMoves := ARecord.Moves;
  GReplayCursor := 0;
  GSimMode := smReplaying;
end;

function SimNextMove(out AMove: TSimMove): Boolean;
begin
  if GReplayCursor > High(GReplayMoves) then
  begin
    Exit(False);
  end;

  AMove := GReplayMoves[GReplayCursor];
  Inc(GReplayCursor);
  Result := True;
end;
{$ENDREGION}

{$REGION '리플레이(파일 재생)'}
type
  // 기록된 수를 순서대로 꺼내 엔진에 되먹이는 재생 에이전트. 전 시트가 전역 큐를 공유한다.
  TSimReplayAgent = class(TInterfacedObject, IPlayerAgent)
  public
    procedure Act(const AEngine: TTurnEngine);
  end;

procedure TSimReplayAgent.Act(const AEngine: TTurnEngine);
begin
  var LMove: TSimMove;
  if not SimNextMove(LMove) then
  begin
    Exit;   // 큐 소진 — 더 둘 수 없음(호출자가 처리)
  end;

  case LMove.Kind of
    smkPlayCard:
      begin
        AEngine.PlayHandCard(LMove.A, LMove.B);
      end;
    smkFlipChoice:
      begin
        AEngine.ResolveFlipChoice(LMove.A);
      end;
    smkBonusDraw:
      begin
        AEngine.ResolveBonusDraw(LMove.A);
      end;
    smkGo:
      begin
        AEngine.DeclareGo;
      end;
    smkStop:
      begin
        AEngine.DeclareStop;
      end;
    smkNagari:
      begin
        AEngine.DeclareNagari;
      end;
    smkChongtong:
      begin
        AEngine.DeclareChongtong(LMove.A);
      end;
    smkShake:
      begin
        AEngine.DeclareShake(LMove.A);
      end;
    smkBomb:
      begin
        AEngine.PlayBomb(LMove.A);
      end;
    smkFlipOnly:
      begin
        AEngine.FlipOnly;
      end;
  end;
end;

// AssetId 로 카탈로그(표준 48 + 보너스)에서 카드를 찾는다. 없으면 예외.
function CardByAssetId(const AId: string): THwatuCard;
begin
  for var LCard in THwatuCatalog.Standard do
  begin
    if LCard.AssetId = AId then
    begin
      Exit(LCard);
    end;
  end;

  for var LCard in THwatuCatalog.Bonus do
  begin
    if LCard.AssetId = AId then
    begin
      Exit(LCard);
    end;
  end;

  raise Exception.CreateFmt('알 수 없는 카드 AssetId: %s', [AId]);
end;

function SimLoadReplay(const APath: string): Boolean;
begin
  try
    GReplayRecord := TPlayRecord.LoadFromFile(APath);
  except
    // 로드/파싱 실패는 False 반환으로 알린다(호출자가 사용법·오류 출력)
    Exit(False);
  end;

  SimBeginReplay(GReplayRecord);   // GReplayMoves 세팅, 커서 0, 모드 재생

  // 선두 협상(smkNegotiation) 수 분리 — 엔진 수 커서는 그 다음부터
  GReplayNegoPresent := (Length(GReplayMoves) > 0) and (GReplayMoves[0].Kind = smkNegotiation);
  if GReplayNegoPresent then
  begin
    GReplayP2GiveUp := GReplayMoves[0].A = 1;
    GReplayP3GiveUp := GReplayMoves[0].B = 1;
    GReplayP4Sell := GReplayMoves[0].C = 1;
    GReplayCursor := 1;
  end;

  GReplayActive := True;
  Result := True;
end;

function SimReplayActive: Boolean;
begin
  Result := GReplayActive;
end;

function SimReplayRecord: TPlayRecord;
begin
  Result := GReplayRecord;
end;

procedure SimInjectDeck(const ADeck: TDeck);
begin
  ADeck.Cards.Clear;
  for var LId in GReplayRecord.DeckAssets do
  begin
    ADeck.Cards.Add(CardByAssetId(LId));
  end;
end;

function SimReplayNegotiation(out AP2GiveUp, AP3GiveUp, AP4Sell: Boolean): Boolean;
begin
  AP2GiveUp := GReplayP2GiveUp;
  AP3GiveUp := GReplayP3GiveUp;
  AP4Sell := GReplayP4Sell;
  Result := GReplayNegoPresent;
end;

function SimReplayRemaining: Integer;
begin
  Result := High(GReplayMoves) - GReplayCursor + 1;
  if Result < 0 then
  begin
    Result := 0;
  end;
end;

function SimCreateReplayAgent: IPlayerAgent;
begin
  Result := TSimReplayAgent.Create;
end;
{$ENDREGION}
{$ENDIF}

end.
