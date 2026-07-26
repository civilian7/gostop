unit Gostop.Board.Controller.SeonGiri;

// 보드에서 빠져나온 딜 전 의식(선 뽑기 · 기리) 흐름 컨트롤러. 보드가 개별 타이머 3개와 상태 필드
// 25개로 직접 굴리던 두 상태 머신을 자기완결 클래스로 분리한다. 렌더(DrawGiri/DrawSeonPick)와 히트
// rect(FGiriRects/FBtnTung/FSeonRect)는 보드에 남고, 여기는 진행 상태·타이머·전이만 소유한다 —
// 보드는 상태를 프로퍼티로 읽어 그리고, 클릭 판정 결과만 컨트롤러에 통지한다.
//
// 보드 접점은 IGostopBoard(질의·통지 표면) + 완료 콜백(OnFinish/AProceed — 흐름 제어)으로 한정한다.
// 일시정지는 호스트 GetGameSpeed=0 규약을 따른다(애니 매니저와 동일).

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  FMX.Types,
  Gostop.Engine.Cards,
  Gostop.Engine.Deck,
  Gostop.Board.Layout,
  Gostop.Board.Host;
{$ENDREGION}

type
  /// <summary>
  ///   기리(딜 전 말번 커팅) 의식 컨트롤러. 셔플된 덱을 받아 — 사람 말번이면 클릭을, AI/관전이면
  ///   훑어보기 연출 후 자동 결정을 — 기다렸다가, 모으기(퉁)·모으기+가르기(컷) 연출을 돌린 뒤 실제
  ///   컷을 적용하고 덱 소유권을 Proceed 콜백으로 넘긴다. 연출 진행 상태는 보드가 프로퍼티로 읽어
  ///   TFanPickerRender 모델에 채운다.
  /// </summary>
  TGiriRite = class
  private
    FHost: IGostopBoard;
    FActive: Boolean;              // 기리 진행 중(구 FGiriPhase)
    FDeck: TDeck;                  // 대기 중인 셔플 덱(소유 — Resolve 에서 콜백으로 소유권 이전)
    FProceed: TProc<TDeck>;        // 결정 후 실제 딜 진행(덱 소유권을 넘겨받아 해제 책임을 진다)
    FAiTimer: TTimer;              // AI(또는 관전) 말번의 훑어보기·자동 결정 지연 타이머
    FAiHoverStep: Integer;         // 결정 전 카드를 훑어보는 연출 단계(0=아직 안 봄)
    FHoverIndex: Integer;          // 현재 호버 카드(사람 마우스 또는 AI 훑어보기)
    FCloseTimer: TTimer;           // 모으기·가르기 연출 진행 타이머(~60fps)
    FClosing: Boolean;             // 덱이 결정 지점으로 모이는 연출 진행 중
    FCloseT: Single;               // 모으기 진행률(0~1)
    FClosePt: TPointF;             // 카드들이 모여드는 지점
    FPendingCut: Integer;          // 연출이 끝나면 적용할 컷 인덱스(-1=퉁)
    FSplitting: Boolean;           // 컷일 때: 모은 뒤 좌우로 갈라 자리를 바꾸는 연출 진행 중
    FSplitT: Single;               // 가르기 진행률(0~1)

    procedure AiTimerTick(Sender: TObject);
    procedure BeginClose(const APendingCut: Integer);
    procedure CloseTimerTick(Sender: TObject);
    procedure Resolve(const ACutIndex: Integer);
  public
    constructor Create(const AHost: IGostopBoard);
    destructor Destroy; override;

    /// <summary>클릭을 받을 수 있는 상태인가(결정 연출 중이 아님).</summary>
    function  CanAcceptClick: Boolean;
    /// <summary>사람 말번의 결정(카드 클릭=그 위치 컷, ACutIndex=-1 은 퉁). 모으기 연출로 이어진다.</summary>
    procedure HumanChoose(const ACutIndex: Integer);
    /// <summary>진행 중이면 모두 취소하고 초기 상태로(판 전환·타이틀 복귀). Proceed 는 호출되지 않는다.</summary>
    procedure Reset;
    /// <summary>
    ///   기리를 시작한다. 덱이 너무 작으면 연출 없이 곧바로 퉁으로 진행한다. AAuto 가 True(AI/관전
    ///   말번)면 훑어보기 연출 후 자동 결정, False(사람 말번)면 HumanChoose 를 기다린다.
    /// </summary>
    /// <param name="ADeck">셔플된 덱. 소유권을 컨트롤러가 가져가며, 결정 후 AProceed 로 이전한다.</param>
    /// <param name="AProceed">결정 후 실제 딜 진행. 전달받은 덱의 해제 책임을 진다 —
    /// 예외를 던질 수 있는 작업은 덱을 자기 소유 구조로 옮긴(또는 해제한) 뒤에 수행할 것.</param>
    procedure Start(const ADeck: TDeck; const AAuto: Boolean; const AProceed: TProc<TDeck>);

    /// <summary>기리 진행 중인가.</summary>
    property Active: Boolean read FActive;
    /// <summary>모으기 연출 진행 중.</summary>
    property Closing: Boolean read FClosing;
    /// <summary>카드들이 모여드는 지점.</summary>
    property ClosePt: TPointF read FClosePt;
    /// <summary>모으기 진행률(0~1).</summary>
    property CloseT: Single read FCloseT;
    /// <summary>대기 중인 덱(렌더의 장수 표시용). 진행 중이 아니면 nil.</summary>
    property Deck: TDeck read FDeck;
    /// <summary>현재 호버 카드(사람 마우스 이동은 보드가 써 준다).</summary>
    property HoverIndex: Integer read FHoverIndex write FHoverIndex;
    /// <summary>연출 후 적용할 컷 인덱스(-1=퉁).</summary>
    property PendingCut: Integer read FPendingCut;
    /// <summary>가르기 연출 진행 중.</summary>
    property Splitting: Boolean read FSplitting;
    /// <summary>가르기 진행률(0~1).</summary>
    property SplitT: Single read FSplitT;

  end;

  /// <summary>선 뽑기(밤일낮장) 단계.</summary>
  TSeonStep = (
    seReveal,    // 각 자리 카드 공개 대기(AI 자동·사람 클릭)
    seDecide,    // 선 확정 후 잠시 표시
    seTie        // 동점 → 재경합 대기
  );

  /// <summary>
  ///   선 뽑기(밤일낮장) 컨트롤러. 경합 자리마다 카드 한 장을 배정하고 — AI 는 자동으로, 사람은
  ///   클릭으로 — 공개시켜 낮=큰 월/밤=작은 월 규칙으로 선을 정한다. 동점이면 동점자만 재경합.
  ///   확정되면 OnFinish 로 승자 자리를 넘긴다. 렌더·히트 rect 는 보드 소유.
  /// </summary>
  TSeonPick = class
  private
    FHost: IGostopBoard;
    FActive: Boolean;                            // 선 뽑기 진행 중(구 FSeonPicking)
    FStep: TSeonStep;
    FIsDay: Boolean;                             // 낮(큰 월=선) / 밤(작은 월=선)
    FDeck: TDeck;                                // 뽑기용 셔플 덱(48장, 소유)
    FWinner: Integer;                            // 확정된 선 물리위치(Ord), -1=미결정
    FTicks: Integer;                             // 현재 단계 경과 틱(지연용)
    FHumanTimeoutTicks: Integer;                 // 사람 카드만 남아 대기 중인 경과 틱(방치 시 자동 공개)
    FTimer: TTimer;                              // AI 자동 공개·단계 페이싱
    FSpectator: Boolean;                         // 관전 모드(사람 자리도 자동 공개)
    FCard: array [TSeatPos] of THwatuCard;       // 각 물리 위치가 뒤집은 카드
    FHasCard: array [TSeatPos] of Boolean;       // 이번 라운드 경합자(카드 배정됨)
    FRevealed: array [TSeatPos] of Boolean;      // 앞면 공개됨
    FNotice: string;                             // 동점 처리 안내(종류 우선/재추첨) — 패널에 표시

    FOnFinish: TProc<TSeatPos>;
    procedure CheckRoundComplete;
    procedure DealRound;
    procedure Evaluate;
    procedure Finish;
    function  GetCard(const APos: TSeatPos): THwatuCard;
    function  GetHasCard(const APos: TSeatPos): Boolean;
    function  GetRevealed(const APos: TSeatPos): Boolean;
    procedure RevealPos(const APos: TSeatPos);
    procedure TimerTick(Sender: TObject);
  public
    constructor Create(const AHost: IGostopBoard);
    destructor Destroy; override;

    /// <summary>사람(spBottom) 카드를 지금 클릭으로 공개할 수 있는 상태인가.</summary>
    function  CanHumanReveal: Boolean;
    /// <summary>진행 중이면 모두 취소하고 초기 상태로. OnFinish 는 호출되지 않는다.</summary>
    procedure Reset;
    /// <summary>사람 카드를 공개한다(보드의 클릭 히트 판정 후 호출).</summary>
    procedure RevealHuman;
    /// <summary>선 뽑기를 시작한다. 낮/밤은 시스템 시계로 판정한다(06:00~17:59 = 낮).</summary>
    /// <param name="APositions">경합에 참여하는 물리 위치 목록.</param>
    /// <param name="ASpectator">관전 모드 — 사람 자리도 자동 공개.</param>
    procedure Start(const APositions: TArray<TSeatPos>; const ASpectator: Boolean);

    /// <summary>선 뽑기 진행 중인가.</summary>
    property Active: Boolean read FActive;
    /// <summary>이 자리가 뒤집은(배정된) 카드.</summary>
    property Card[const APos: TSeatPos]: THwatuCard read GetCard;
    /// <summary>이 자리가 이번 라운드 경합자인가.</summary>
    property HasCard[const APos: TSeatPos]: Boolean read GetHasCard;
    /// <summary>낮(큰 월=선) 여부.</summary>
    property IsDay: Boolean read FIsDay;
    /// <summary>동점 처리 안내(같은 월일 때 종류 우선으로 가림 / 완전 동점이라 재추첨). 없으면 ''.</summary>
    property Notice: string read FNotice;
    /// <summary>이 자리 카드가 공개됐는가.</summary>
    property Revealed[const APos: TSeatPos]: Boolean read GetRevealed;
    /// <summary>확정된 선 물리위치(Ord), -1=미결정.</summary>
    property Winner: Integer read FWinner;

    /// <summary>선 확정 시 승자 자리를 넘긴다(보드가 FNextStartPos 설정 + 딜 진행) — 완료 연속이라 콜백 유지.</summary>
    property OnFinish: TProc<TSeatPos> read FOnFinish write FOnFinish;
  end;

implementation

{$REGION 'uses'}
uses
  System.DateUtils,
  System.Generics.Collections;
{$ENDREGION}

{$REGION 'TGiriRite'}
constructor TGiriRite.Create(const AHost: IGostopBoard);
begin
  inherited Create;
  FHost := AHost;
  FHoverIndex := -1;
  FPendingCut := -1;
  FAiTimer := TTimer.Create(nil);
  FAiTimer.Interval := 380;   // 훑어보기 한 스텝 간격
  FAiTimer.Enabled := False;
  FAiTimer.OnTimer := AiTimerTick;
  FCloseTimer := TTimer.Create(nil);
  FCloseTimer.Interval := 16;   // ~60fps
  FCloseTimer.Enabled := False;
  FCloseTimer.OnTimer := CloseTimerTick;
end;

destructor TGiriRite.Destroy;
begin
  FAiTimer.Free;
  FCloseTimer.Free;
  FDeck.Free;
  inherited Destroy;
end;

procedure TGiriRite.Start(const ADeck: TDeck; const AAuto: Boolean; const AProceed: TProc<TDeck>);
begin
  FreeAndNil(FDeck);   // 재시작 방어 — 정상 흐름에선 Reset/Resolve 가 이미 비워 두지만 계약을 코드로 강제
  FDeck := ADeck;
  FProceed := AProceed;

  if ADeck.Count <= 10 then
  begin
    Resolve(-1);   // 컷할 여지가 너무 적으면 그대로(퉁) 진행
    Exit;
  end;

  FActive := True;
  FHost.RequestRepaint;
  FHost.NotifyStateChanged;

  if AAuto then
  begin
    // AI(또는 관전) 말번 → 카드를 몇 번 훑어보는 연출 후 자동으로 결정(과정이 보이도록)
    FAiHoverStep := 0;
    FAiTimer.Enabled := True;
  end;
  // 사람이 말번이면 여기서 더 할 일 없음 — 보드의 MouseDownGiri 가 클릭을 HumanChoose 로 넘긴다
end;

procedure TGiriRite.Reset;
begin
  FActive := False;
  FProceed := nil;
  FAiTimer.Enabled := False;
  FCloseTimer.Enabled := False;
  FClosing := False;
  FSplitting := False;
  FHoverIndex := -1;
  FreeAndNil(FDeck);
end;

function TGiriRite.CanAcceptClick: Boolean;
begin
  // 이미 결정 연출(모으기·가르기)이 진행 중이면 추가 클릭 무시
  Result := FActive and (not FClosing) and (not FSplitting);
end;

procedure TGiriRite.HumanChoose(const ACutIndex: Integer);
begin
  if not CanAcceptClick then
  begin
    Exit;
  end;

  BeginClose(ACutIndex);
end;

// AI(또는 관전) 말번의 기리 과정을 보여준다: 카드 몇 장을 훑어보듯 호버를 옮겨가며(소리 포함)
// 고민하는 연출을 몇 차례 반복한 뒤, 마지막에 60% 확률로 임의 위치 컷(아니면 퉁)을 확정한다
procedure TGiriRite.AiTimerTick(Sender: TObject);
const
  HOVER_PREVIEW_STEPS = 3;
begin
  if FHost.GetGameSpeed <= 0 then
  begin
    Exit;   // 일시정지
  end;

  if (not FActive) or (FDeck = nil) then
  begin
    FAiTimer.Enabled := False;
    Exit;
  end;

  Inc(FAiHoverStep);
  if FAiHoverStep <= HOVER_PREVIEW_STEPS then
  begin
    if FDeck.Count > 0 then
    begin
      var LNew := Random(FDeck.Count);
      if (LNew = FHoverIndex) and (FDeck.Count > 1) then
      begin
        LNew := (LNew + 1) mod FDeck.Count;
      end;

      FHoverIndex := LNew;
      FHost.PlaySound('ui_hover');
      FHost.RequestRepaint;
    end;

    Exit;   // 타이머 계속 반복 — 다음 훑어보기로
  end;

  FAiTimer.Enabled := False;
  FHoverIndex := -1;

  // 컷 60% / 퉁 40%
  var LCut := -1;
  if Random(100) < 60 then
  begin
    LCut := 4 + Random(FDeck.Count - 8);
  end;

  BeginClose(LCut);
end;

// 컷(또는 퉁) 결정 직후: 실제로 적용하기 전에, 카드들이 그 지점으로 모여드는 짧은 연출을 먼저 보여준다
procedure TGiriRite.BeginClose(const APendingCut: Integer);
begin
  FPendingCut := APendingCut;
  FClosing := True;
  FCloseT := 0;
  FHoverIndex := -1;

  // 모여들 지점(클릭한 카드 또는 퉁 버튼 중심)은 히트 rect 를 소유한 보드가 알려준다
  FClosePt := FHost.GiriCutPoint(APendingCut);

  FHost.PlaySound('card_flip');
  FCloseTimer.Enabled := True;
  FHost.RequestRepaint;
end;

// 위 연출 진행 타이머. 퉁은 "모으기"까지만, 컷은 "모으기" 후 "가르기"까지 이어간 뒤
// 그때 비로소 실제 컷/퉁을 적용하고 딜로 진행한다
procedure TGiriRite.CloseTimerTick(Sender: TObject);
begin
  var LSpeed := FHost.GetGameSpeed;
  if LSpeed <= 0 then
  begin
    Exit;   // 일시정지
  end;

  if FClosing then
  begin
    FCloseT := FCloseT + 0.045 * LSpeed;   // 모으기 총 ~350ms
    if FCloseT >= 1 then
    begin
      FCloseT := 1;
      FClosing := False;
      if FPendingCut >= 0 then
      begin
        // 컷이면 모은 뒤 갈라 자리를 바꾸는 연출로 이어감
        FSplitting := True;
        FSplitT := 0;
        FHost.PlaySound('card_flip');
      end
      else
      begin
        // 퉁이면 모으는 것으로 연출 종료 → 바로 적용
        FCloseTimer.Enabled := False;
        Resolve(FPendingCut);
        Exit;
      end;
    end;
  end
  else
  if FSplitting then
  begin
    FSplitT := FSplitT + 0.04 * LSpeed;   // 가르기 총 ~400ms
    if FSplitT >= 1 then
    begin
      FCloseTimer.Enabled := False;
      FSplitting := False;
      Resolve(FPendingCut);
      Exit;
    end;
  end
  else
  begin
    FCloseTimer.Enabled := False;
    Exit;
  end;

  FHost.RequestRepaint;
end;

// 기리 결정 적용: ACutIndex>=0이면 그 위치에서 컷, 아니면 퉁(그대로). 덱 소유권을 Proceed 로
// 이전하며 딜로 진행한다. Proceed 가 없으면(취소 경로) 덱을 여기서 해제한다.
procedure TGiriRite.Resolve(const ACutIndex: Integer);
begin
  FActive := False;
  FHoverIndex := -1;

  var LDeck := FDeck;
  FDeck := nil;
  if (ACutIndex >= 0) and Assigned(LDeck) then
  begin
    LDeck.Cut(ACutIndex);
  end;

  var LProceed := FProceed;
  FProceed := nil;
  if Assigned(LProceed) then
  begin
    LProceed(LDeck);   // 덱 해제 책임까지 넘어간다
  end
  else
  begin
    LDeck.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TSeonPick'}
constructor TSeonPick.Create(const AHost: IGostopBoard);
begin
  inherited Create;
  FHost := AHost;
  FWinner := -1;
  FTimer := TTimer.Create(nil);
  FTimer.Interval := 600;   // AI 자동 공개·단계 페이싱
  FTimer.Enabled := False;
  FTimer.OnTimer := TimerTick;
end;

destructor TSeonPick.Destroy;
begin
  FTimer.Free;
  FDeck.Free;
  inherited Destroy;
end;

procedure TSeonPick.Start(const APositions: TArray<TSeatPos>; const ASpectator: Boolean);
begin
  FreeAndNil(FDeck);
  FDeck := TDeck.Create;   // 표준 48장(보너스 제외 — 월 비교가 명확)
  FDeck.ShuffleSecure;
  FSpectator := ASpectator;

  // 낮/밤 판정: 시스템 시계(06:00~17:59 = 낮 → 큰 월이 선, 그 외 = 밤 → 작은 월이 선)
  FIsDay := (HourOf(Now) >= 6) and (HourOf(Now) < 18);
  FWinner := -1;
  FNotice := '';

  for var LP := spTop to spRight do
  begin
    FHasCard[LP] := False;
    FRevealed[LP] := False;
  end;

  for var LPos in APositions do
  begin
    FHasCard[LPos] := True;
  end;

  FActive := True;
  DealRound;

  FHost.RequestRepaint;
  FHost.NotifyStateChanged;
end;

procedure TSeonPick.Reset;
begin
  FActive := False;
  FTimer.Enabled := False;
  FreeAndNil(FDeck);
end;

function TSeonPick.CanHumanReveal: Boolean;
begin
  Result := FActive and (FStep = seReveal) and FHasCard[spBottom] and (not FRevealed[spBottom]);
end;

procedure TSeonPick.RevealHuman;
begin
  RevealPos(spBottom);
end;

function TSeonPick.GetCard(const APos: TSeatPos): THwatuCard;
begin
  Result := FCard[APos];
end;

function TSeonPick.GetHasCard(const APos: TSeatPos): Boolean;
begin
  Result := FHasCard[APos];
end;

function TSeonPick.GetRevealed(const APos: TSeatPos): Boolean;
begin
  Result := FRevealed[APos];
end;

procedure TSeonPick.DealRound;
begin
  // 경합자 수만큼 카드가 필요 — 부족하면 덱 재구성(동점 재경합이 많을 때 안전장치)
  var LNeed := 0;
  for var LP := spTop to spRight do
  begin
    if FHasCard[LP] then
    begin
      Inc(LNeed);
    end;
  end;

  if FDeck.Count < LNeed then
  begin
    FDeck.Build(TDeckOptions.Standard);
    FDeck.ShuffleSecure;
  end;

  for var LP := spTop to spRight do
  begin
    if FHasCard[LP] then
    begin
      FCard[LP] := FDeck.Draw;
      FRevealed[LP] := False;
    end;
  end;

  if FIsDay then
  begin
    FHost.SetStatus('밤일낮장(낮) — 큰 월이 선. 내 카드를 클릭해 뒤집으세요');
  end
  else
  begin
    FHost.SetStatus('밤일낮장(밤) — 작은 월이 선. 내 카드를 클릭해 뒤집으세요');
  end;

  FNotice := '';   // 새 라운드 — 이전 동점 안내 지움
  FStep := seReveal;
  FTicks := 0;
  FHumanTimeoutTicks := 0;
  FTimer.Enabled := True;
end;

procedure TSeonPick.RevealPos(const APos: TSeatPos);
begin
  if (not FHasCard[APos]) or FRevealed[APos] then
  begin
    Exit;
  end;

  FRevealed[APos] := True;
  FHost.PlaySound('card_flip');
  FHost.RequestRepaint;
  CheckRoundComplete;
end;

procedure TSeonPick.CheckRoundComplete;
begin
  if FStep <> seReveal then
  begin
    Exit;
  end;

  for var LP := spTop to spRight do
  begin
    if FHasCard[LP] and (not FRevealed[LP]) then
    begin
      Exit;   // 아직 안 뒤집은 자리 있음
    end;
  end;

  Evaluate;
end;

procedure TSeonPick.Evaluate;

  // 카드 우선순위 값(높을수록 선 우선): 광 > 열끗 > 띠 > 쌍피 > 피.
  // 피끼리는 피 값으로 더 가린다(똥쌍피=2 > 똥피=1 등).
  function CardRank(const ACard: THwatuCard): Integer;
  begin
    case ACard.Kind of
      hkBright:
        begin
          Result := 400;   // 광
        end;
      hkAnimal:
        begin
          Result := 300;   // 열끗
        end;
      hkRibbon:
        begin
          Result := 200;   // 띠
        end;
    else
      begin
        Result := 100 + ACard.JunkValue;   // 피: 3피(103)>쌍피(102)>피(101)
      end;
    end;
  end;

  // 안내용 종류 라벨(광/열끗/띠/쌍피/피).
  function RankLabel(const ACard: THwatuCard): string;
  begin
    case ACard.Kind of
      hkBright:
        begin
          Result := '광';
        end;
      hkAnimal:
        begin
          Result := '열끗';
        end;
      hkRibbon:
        begin
          Result := '띠';
        end;
    else
      begin
        if ACard.JunkValue >= 3 then
        begin
          Result := '3피';
        end
        else
        if ACard.JunkValue = 2 then
        begin
          Result := '쌍피';
        end
        else
        begin
          Result := '피';
        end;
      end;
    end;
  end;

begin
  // 1차: 경합자 중 낮=최대 월 / 밤=최소 월을 찾는다
  var LBestMonth := -1;
  for var LP := spTop to spRight do
  begin
    if FHasCard[LP] then
    begin
      var LM := FCard[LP].Month;
      if LBestMonth < 0 then
      begin
        LBestMonth := LM;
      end
      else
      if FIsDay and (LM > LBestMonth) then
      begin
        LBestMonth := LM;
      end
      else
      if (not FIsDay) and (LM < LBestMonth) then
      begin
        LBestMonth := LM;
      end;
    end;
  end;

  var LMonthTied := TList<TSeatPos>.Create;
  var LWinners := TList<TSeatPos>.Create;
  try
    for var LP := spTop to spRight do
    begin
      if FHasCard[LP] and (FCard[LP].Month = LBestMonth) then
      begin
        LMonthTied.Add(LP);
      end;
    end;

    // 2차: 같은 월이 여럿이면 카드 종류(광>열끗>띠>쌍피>피)로 가린다
    if LMonthTied.Count = 1 then
    begin
      LWinners.Add(LMonthTied[0]);
    end
    else
    begin
      var LBestRank := -1;
      for var LW in LMonthTied do
      begin
        var LR := CardRank(FCard[LW]);
        if LR > LBestRank then
        begin
          LBestRank := LR;
        end;
      end;

      for var LW in LMonthTied do
      begin
        if CardRank(FCard[LW]) = LBestRank then
        begin
          LWinners.Add(LW);
        end;
      end;
    end;

    if LWinners.Count = 1 then
    begin
      FWinner := Ord(LWinners[0]);
      if LMonthTied.Count > 1 then
      begin
        // 같은 월 동점을 종류 우선으로 가린 경우 — 왜 이 사람이 선인지 안내
        FNotice := Format('%d월 동점 → 종류 우선(광>열끗>띠>피)으로 %s(%s) 선(先)',
          [LBestMonth, FHost.SeatDisplayName(LWinners[0]), RankLabel(FCard[LWinners[0]])]);
      end;

      FHost.SetStatus(Format('%s 선(先)!', [FHost.SeatDisplayName(LWinners[0])]));
      FHost.PlaySound('sfx_go');
      FStep := seDecide;
      FTicks := 0;
    end
    else
    begin
      // 같은 월·같은 끗수 → 진짜 동점. 동점자만 재경합(나머지는 이번 선 후보에서 제외).
      for var LP := spTop to spRight do
      begin
        FHasCard[LP] := False;
      end;

      for var LW in LWinners do
      begin
        FHasCard[LW] := True;
      end;

      FNotice := Format('%d월 %s 진짜 동점! 같은 월·같은 끗수라 동점자끼리 다시 뽑습니다',
        [LBestMonth, RankLabel(FCard[LWinners[0]])]);
      FHost.SetStatus('진짜 동점! 재경합합니다');
      FStep := seTie;
      FTicks := 0;
    end;
  finally
    LWinners.Free;
    LMonthTied.Free;
  end;

  FHost.RequestRepaint;
  FHost.NotifyStateChanged;
end;

procedure TSeonPick.Finish;
begin
  FTimer.Enabled := False;
  FActive := False;
  FreeAndNil(FDeck);
  if Assigned(FOnFinish) then
  begin
    FOnFinish(TSeatPos(FWinner));   // 보드가 FNextStartPos 설정 + 딜 진행
  end;
end;

procedure TSeonPick.TimerTick(Sender: TObject);
begin
  if FHost.GetGameSpeed <= 0 then
  begin
    Exit;   // 일시정지
  end;

  if (not FActive) or (FDeck = nil) then
  begin
    FTimer.Enabled := False;
    Exit;
  end;

  Inc(FTicks);
  case FStep of
    seReveal:
      begin
        // AI 자리를 한 자리씩 자동 공개(사람=spBottom은 클릭 대기, 관전 모드면 전부 자동)
        for var LP := spTop to spRight do
        begin
          if FHasCard[LP] and (not FRevealed[LP]) and ((LP <> spBottom) or FSpectator) then
          begin
            RevealPos(LP);
            Exit;
          end;
        end;

        // 남은 것은 사람 클릭뿐 → 5초(절대 시간, 배속 무관) 방치되면 자동 공개
        if FHasCard[spBottom] and (not FRevealed[spBottom]) then
        begin
          Inc(FHumanTimeoutTicks);
          if FHumanTimeoutTicks * Integer(FTimer.Interval) >= 5000 then
          begin
            RevealPos(spBottom);
          end;
        end;
      end;
    seDecide:
      begin
        if FTicks >= 4 then   // ~2.4초 표시 후 진행(종류 우선 안내가 있으면 읽을 시간 확보)
        begin
          Finish;
        end;
      end;
    seTie:
      begin
        if FTicks >= 4 then   // ~2.4초 후 재경합(진짜 동점 안내를 읽을 시간 확보)
        begin
          DealRound;
        end;
      end;
  end;
end;
{$ENDREGION}

end.
