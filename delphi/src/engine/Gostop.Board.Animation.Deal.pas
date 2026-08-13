unit Gostop.Board.Animation.Deal;

// 딜 전·딜 연출 — 셔플(카드 다발 재배치 깜빡임)과 딜(뒷패에서 각 자리로 한 장씩 비행·착지).
// 착지 좌표는 보드가 계산해 TDealFly 배열로 넘긴다(베이스·매니저는 Gostop.Board.Animation).

interface

{$REGION 'uses'}
uses
  System.Types,
  Gostop.Engine.Cards,
  Gostop.Board.Layout,
  Gostop.Board.Animation;
{$ENDREGION}

type
  /// <summary>
  ///   딜 직전 셔플 연출. 바닥 중앙에 뒷면 카드 다발을 무작위 위치·각도로 짧은 주기마다 재배치하며
  ///   잠시 보여줘 '섞는' 느낌을 준다. 단계형 전체화면(PaintGame 이 이 단계에서 Exit)으로, 배경
  ///   패널까지 스스로 그린다. 게임 데이터에 의존하지 않는 자기완결형.
  /// </summary>
  TShuffleAnimation = class(TBoardAnimation)
  strict private
    FElapsed: Single;            // 전체 경과(초)
    FFlicker: Single;            // 다음 재배치까지 남은 시간(초)
    FPts: TArray<TPointF>;       // 카드별 무작위 위치
    FAngles: TArray<Single>;     // 카드별 무작위 각도
    procedure RandomizeLayout;
  public
    procedure Started; override;   // 초기 무작위 배치는 호스트 연결 후
    procedure Update(const ADeltaMs: Single); override;
    procedure Draw; override;
  end;

  /// <summary>딜 애니메이션에서 카드 한 장의 착지 정보(Board 가 좌표·각도·스케일을 계산해 채운다).</summary>
  TDealFly = record
    Target: TPointF;     // 착지 지점(중심)
    Card: THwatuCard;    // 바닥 카드의 앞면 표시용(손패는 미사용)
    IsFloor: Boolean;    // True=바닥, False=손패(뒷면)
    Reveal: Boolean;     // True면 바닥패가 앞면으로 착지(4인은 1장만 True)
    Pos: TSeatPos;       // 손패 대상 자리
    Angle: Single;       // 착지 각도(좌/우 자리는 90/270)
    Scale: Single;       // 카드 크기 배율
    Group: Integer;      // 같이 나가는 묶음 번호(바닥 3장 한 묶음 / 한 자리에 주는 4·3장 한 묶음)
    IndexInGroup: Integer;   // 묶음 안에서의 순번(아주 살짝 어긋나게 날리는 용도)
  end;

  /// <summary>
  ///   딜(패 돌리기) 연출. Board 가 계산한 착지 정보 배열을 받아, 뒷패 더미에서 각 목적지로
  ///   ease-out 비행시킨다(공개 바닥패는 중간에 앞면으로 플립). 카드마다 출발 시차(STAGGER)를 두어
  ///   여러 장이 동시에 겹쳐 날아가는 자연스러운 '패 돌리기' 느낌을 준다(TNagariAnimation과 동일한
  ///   시차 스냅샷 패턴). 단계형 전체화면.
  /// </summary>
  TDealAnimation = class(TBoardAnimation)
  strict private
    FFlies: TArray<TDealFly>;
    FElapsedMs: Single;           // 전체 경과(ms, 배속 반영됨)
    FSwooshed: TArray<Boolean>;   // 묶음별 '슉' 1회 재생 가드(묶음 첫 장 인덱스에만 사용)
  public
    constructor Create(const AFlies: TArray<TDealFly>);
    /// <summary>
    ///   그 카드가 출발하는 시각(ms). 같은 묶음은 거의 동시에 나가고, 다음 묶음은 앞 묶음이
    ///   착지한 뒤에 시작한다 — 실물처럼 "바닥에 3장 착, 그 다음 자리에 4장 착"으로 보이게 하는 규칙.
    /// </summary>
    class function StartDelayMs(const AGroup, AIndexInGroup: Integer): Single; static;
    procedure Update(const ADeltaMs: Single); override;
    procedure Draw; override;
  end;

implementation

const
  // 셔플 연출 타이밍(초 단위, 배속은 매니저가 델타에 반영).
  SHUFFLE_DURATION_SECONDS = 1.1;   // 셔플 연출 총 길이
  SHUFFLE_FLICKER_SECONDS = 0.14;   // 카드 다발 재배치 주기
  SHUFFLE_CARD_COUNT = 12;          // 흩어져 보일 카드 장수

  // 딜 연출 타이밍(ms 단위, 배속은 매니저가 델타에 반영).
  // 실물 화투는 한 장씩 돌리지 않는다 — 바닥에 3장을 한 번에 깔고, 각 사람에게 4장·3장을 묶음으로 준다.
  // 그래서 시차를 두 층으로 둔다: 묶음 안은 거의 동시(살짝만 어긋나게), 묶음과 묶음 사이는 착지 후 다음.
  DEAL_FLY_MS = 260.0;             // 카드 한 장의 비행 소요 시간
  // 묶음 안 간격은 2인 손패 5장(가장 큰 묶음)에서도 묶음이 뭉치로 보이게 짧게 잡는다 —
  // 55ms 로 두면 5장이 220ms 에 걸쳐 흩어져 묶음 간격(300ms)과 구분이 안 됐다.
  DEAL_CARD_STAGGER_MS = 35.0;     // 같은 묶음 안 카드 간 간격
  DEAL_GROUP_STAGGER_MS = 340.0;   // 묶음과 묶음 사이 간격(> FLY 라 앞 묶음이 내려앉은 뒤 다음이 나간다)

{$REGION 'TShuffleAnimation'}
procedure TShuffleAnimation.Started;
begin
  inherited;
  RandomizeLayout;   // 중앙 영역·카드 크기가 필요해 호스트 연결 후 배치한다
end;

// 카드 다발이 뭉쳐 보이도록 좁은 반경 안에서 무작위 위치·각도로 재배치한다.
procedure TShuffleAnimation.RandomizeLayout;
begin
  var LCen := FHost.CommonAreaRect;   // 공동영역 중앙에서 섞는다(예전엔 상단 얇은 CenterRegion 기준)
  var LCS := FHost.CardSize;
  var LMidX := (LCen.Left + LCen.Right) / 2;
  var LMidY := (LCen.Top + LCen.Bottom) / 2;
  var LSpreadX := LCS.Width * 0.55;
  var LSpreadY := LCS.Height * 0.45;
  SetLength(FPts, SHUFFLE_CARD_COUNT);
  SetLength(FAngles, SHUFFLE_CARD_COUNT);
  for var I := 0 to SHUFFLE_CARD_COUNT - 1 do
  begin
    FPts[I] := PointF(LMidX + (Random - 0.5) * LSpreadX, LMidY + (Random - 0.5) * LSpreadY);
    FAngles[I] := Random * 50 - 25;   // -25~+25도, 흐트러진 느낌
  end;
end;

procedure TShuffleAnimation.Update(const ADeltaMs: Single);
begin
  var LDt := ADeltaMs / 1000;   // 초 단위(매니저가 배속을 이미 반영)
  FElapsed := FElapsed + LDt;
  FFlicker := FFlicker + LDt;
  if FFlicker >= SHUFFLE_FLICKER_SECONDS then
  begin
    FFlicker := 0;
    RandomizeLayout;
    FHost.PlaySound('card_flip');
  end;

  if FElapsed >= SHUFFLE_DURATION_SECONDS then
  begin
    FDone := True;
  end;
end;

procedure TShuffleAnimation.Draw;
begin
  FHost.DrawPanels;   // 단계형 전체화면 — 배경 패널까지 스스로 그린다

  var LCS := FHost.CardSize;
  for var I := 0 to High(FPts) do
  begin
    FHost.DrawCardRotated(FPts[I].X, FPts[I].Y, LCS.Width * 0.6, LCS.Height * 0.6, FAngles[I], '', True);
  end;
end;
{$ENDREGION}

{$REGION 'TDealAnimation'}
constructor TDealAnimation.Create(const AFlies: TArray<TDealFly>);
begin
  inherited Create;
  FFlies := AFlies;
  FElapsedMs := 0;
  SetLength(FSwooshed, Length(FFlies));
end;

class function TDealAnimation.StartDelayMs(const AGroup, AIndexInGroup: Integer): Single;
begin
  Result := AGroup * DEAL_GROUP_STAGGER_MS + AIndexInGroup * DEAL_CARD_STAGGER_MS;
end;

procedure TDealAnimation.Update(const ADeltaMs: Single);
begin
  FElapsedMs := FElapsedMs + ADeltaMs;

  // 묶음이 출발할 때마다 '슉' 한 번 — 한 뭉치가 날아가는 소리라 착지가 아니라 출발에 맞춘다.
  // (예전엔 카드마다 착지음(card_place)을 냈는데, 묶음 시차로 몰리면서 탁탁탁 기관총처럼 들렸다.)
  for var I := 0 to High(FFlies) do
  begin
    if FFlies[I].IndexInGroup <> 0 then
    begin
      Continue;   // 묶음의 첫 장만 소리를 낸다
    end;

    if (not FSwooshed[I]) and (FElapsedMs >= StartDelayMs(FFlies[I].Group, 0)) then
    begin
      FSwooshed[I] := True;
      FHost.PlaySound('card_swoosh');
    end;
  end;

  // 마지막 카드까지 착지하면 연출 종료(묶음 시차라 배열 마지막이 곧 가장 늦은 카드다)
  var LTotalMs: Single := 0;
  for var I := 0 to High(FFlies) do
  begin
    var LEnd := StartDelayMs(FFlies[I].Group, FFlies[I].IndexInGroup) + DEAL_FLY_MS;
    if LEnd > LTotalMs then
    begin
      LTotalMs := LEnd;
    end;
  end;
  if FElapsedMs >= LTotalMs then
  begin
    FDone := True;
  end;
end;

procedure TDealAnimation.Draw;
begin
  FHost.DrawPanels;   // 딜 중에도 아바타·정보 패널 유지

  var LCS := FHost.CardSize;
  var LDeckPt := FHost.DealDeckPoint;

  // 뒷패 스택(뒷면 겹침) — 플레이 중 뒷패와 같은 풀 크기로(예전엔 0.8배라 딜 때 작아 보였다)
  for var I := 2 downto 0 do
  begin
    FHost.DrawCardRotated(LDeckPt.X - I * 2, LDeckPt.Y - I * 2, LCS.Width, LCS.Height, 0, '', True);
  end;

  // 카드마다 출발 시차를 둔 개별 진행도로 그린다 — 여러 장이 동시에 겹쳐 날아가는 것처럼 보인다.
  for var I := 0 to High(FFlies) do
  begin
    var LLocalMs := FElapsedMs - StartDelayMs(FFlies[I].Group, FFlies[I].IndexInGroup);
    if LLocalMs <= 0 then
    begin
      Continue;   // 아직 출발 전(뒷패 더미 안에 있는 것으로 취급 — 따로 그리지 않음)
    end;

    var LF := FFlies[I];
    if LLocalMs >= DEAL_FLY_MS then
    begin
      // 착지 완료
      FHost.DrawCardRotated(LF.Target.X, LF.Target.Y, LCS.Width * LF.Scale, LCS.Height * LF.Scale, LF.Angle,
        LF.Card.AssetId, not (LF.IsFloor and LF.Reveal));
      Continue;
    end;

    // 비행 중(뒷패 → 착지 지점, ease-out). 공개되는 바닥 카드만 중간(50%)에 앞면으로 플립.
    var LP := LLocalMs / DEAL_FLY_MS;
    var LE := 1 - Sqr(1 - LP);
    var LX := LDeckPt.X + (LF.Target.X - LDeckPt.X) * LE;
    var LY := LDeckPt.Y + (LF.Target.Y - LDeckPt.Y) * LE;
    var LBack := (not LF.IsFloor) or (not LF.Reveal) or (LP < 0.5);
    FHost.DrawCardRotated(LX, LY, LCS.Width * LF.Scale, LCS.Height * LF.Scale, LF.Angle * LE, LF.Card.AssetId, LBack);
  end;
end;
{$ENDREGION}

end.
