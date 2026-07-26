unit Gostop.Board.Animation.Effects;

// 소품 연출 모음 — 화면 흔들기(값 제공형), 정산창 머니 카운트, 국진 → 쌍피 이동, 4인 접기.
// 전부 짧은 단발 연출로, 값 제공형이거나 보드가 지정 z-순서 위치에서 렌더를 호출하는 유형이다
// (베이스·매니저는 Gostop.Board.Animation).

interface

{$REGION 'uses'}
uses
  System.Types,
  Gostop.Board.Layout,
  Gostop.Board.Animation;
{$ENDREGION}

type
  /// <summary>
  ///   화면 흔들기 연출(값 제공형). 스스로 그리는 것은 없고 현재 좌우 오프셋(OffsetX)만 제공하며,
  ///   그 값을 CenterRegion·배너·나가리 도장 등이 참조해 함께 떨린다. 감쇠 사인파로 진폭이 0으로
  ///   수렴한다. 진행 중 다시 시작되면 Restart 로 처음부터 다시 흔든다.
  /// </summary>
  TShakeAnimation = class(TTimedAnimation)
  strict private
    FAmp: Single;                // 진폭 배율(흔들기 1.0, 폭탄 등은 더 크게)
  public
    constructor Create(const AAmplitude: Single);
    procedure Restart(const AAmplitude: Single);
    function OffsetX: Single;     // 현재 좌우 오프셋(px)
    procedure Draw; override;     // 그리는 것 없음(no-op)
  end;

  /// <summary>
  ///   정산창 머니 카운트 연출(값 제공형 — 그리는 것 없음). 대기(초, 배속 무관) 후 900ms(배속 반영)
  ///   동안 진행도가 0→1로 차오르며, 진행 중 일정 간격(배속 무관)으로 동전 소리를 낸다. 정산창의
  ///   모든 줄이 이 하나의 진행도를 공유해 동시 시작·종료된다. 완료 시 매니저가 OnDone 을 호출한다
  ///   (보드가 자동진행 카운트다운·버튼 활성화를 그때 켠다).
  /// </summary>
  TMoneyCountAnimation = class(TBoardAnimation)
  strict private
    FDelayRemain: Single;   // 카운트 시작 전 남은 대기(초, 배속 무관)
    FT: Single;             // 진행도 0~1(배속 반영)
    FTickAcc: Single;       // 동전 소리 간격 누적(초, 배속 무관)
  public
    constructor Create(const ADelaySeconds: Single);
    /// <summary>진행도 0~1.</summary>
    function Progress: Single;
    procedure Update(const ADeltaMs: Single); override;
    procedure Draw; override;
  end;

  /// <summary>
  ///   국진 → 쌍피 이동 연출. 정산이 국진을 쌍피로 해석했을 때 획득 더미 안에서 열끗 무리 → 피 무리로
  ///   한 장이 떠올라 날아간다. 좌표·에셋을 시작 시 스냅샷하는 자기완결형. z-순서(획득 더미 위·효과
  ///   배너 아래)를 지켜야 하므로 매니저의 최상단 DrawAll 에서는 그리지 않고(Draw 는 no-op), 보드가
  ///   자기 렌더 경로의 원래 위치에서 DrawFlying 을 부른다. Seat/PileIndex 는 보드가 더미 렌더에서
  ///   이동 중인 카드를 빼는(skip) 판정에 쓴다.
  /// </summary>
  TGukjinMoveAnimation = class(TTimedAnimation)
  strict private
    FSeat: TSeatPos;       // 이동 중인 자리(물리)
    FPileIndex: Integer;   // Captured 안에서의 국진 인덱스(더미 렌더에서 뺄 대상)
    FFrom: TRectF;         // 열끗 자리
    FTo: TRectF;           // 피 자리
    FAssetId: string;      // 국진 카드 에셋(시작 시 스냅샷)
  public
    constructor Create(const ASeat: TSeatPos; const APileIndex: Integer;
      const AFrom, ATo: TRectF; const AAssetId: string);
    /// <summary>이동 중인 국진 한 장을 그린다(보드 렌더 경로의 원래 z-순서 위치에서 호출).</summary>
    procedure DrawFlying;
    procedure Draw; override;
    /// <summary>Captured 안에서의 국진 인덱스 — 보드가 더미 렌더에서 이 카드를 뺀다.</summary>
    property PileIndex: Integer read FPileIndex;
    /// <summary>이동 중인 자리(물리).</summary>
    property Seat: TSeatPos read FSeat;
  end;

  /// <summary>
  ///   4인 협상에서 빠지는(포기/광 판매) 자리의 손패가 뒷패 더미로 빨려들어가는 연출. 카드별 출발점·
  ///   각도를 시작 시 스냅샷하고, 도착점(뒷패 위치)은 흔들림 오프셋이 반영된 호스트 CenterRegion 에서
  ///   매 프레임 계산한다. 보드가 배경(자리·중앙·패널)과 안내 라벨을 그리는 전체화면 단계 안에서
  ///   쓰이므로 Draw 는 no-op 이고 보드가 그 단계에서 DrawCards 를 부른다.
  /// </summary>
  TSitOutFoldAnimation = class(TTimedAnimation)
  strict private
    FFrom: TArray<TPointF>;      // 카드별 출발점
    FAngle: TArray<Single>;      // 카드별 출발 각도
  public
    constructor Create(const AFrom: TArray<TPointF>; const AAngle: TArray<Single>);
    /// <summary>날아가는 손패들을 그린다(보드의 접기 단계 화면에서 호출).</summary>
    procedure DrawCards;
    procedure Draw; override;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Gostop.Draw.Canvas;
{$ENDREGION}

const
  // 흔들기 연출.
  SHAKE_DURATION_MS = 700.0;        // 진동 지속 시간
  SHAKE_CYCLES = 4.0;               // 지속 시간 동안의 좌우 왕복 횟수
  SHAKE_AMP_RATIO = 0.34;           // 진폭 = 카드 폭 × 이 비율(High-DPI에서도 비율 유지)
  // 국진 → 쌍피 이동 연출.
  GUKJIN_MOVE_MS = 620.0;           // 열끗 무리 → 피 무리 비행 시간
  // 4인 접기(포기/광 판매로 빠지는 자리) 연출.
  FOLD_DURATION_MS = 750.0;         // 손패가 뒷패로 합쳐지는 데 걸리는 시간
  FOLD_STAGGER = 0.65;              // 카드 간 출발 시차(0=동시, 1=완전 순차)
  // 정산창 머니 카운트 연출.
  MONEY_COUNT_MS = 900.0;           // 금액이 차오르는/깎이는 총 시간(배속 반영)
  MONEY_TICK_INTERVAL = 0.09;       // 카운트 중 동전 소리 간격(초, 배속 무관)

{$REGION 'TShakeAnimation'}
constructor TShakeAnimation.Create(const AAmplitude: Single);
begin
  inherited Create(SHAKE_DURATION_MS);
  FAmp := AAmplitude;
end;

procedure TShakeAnimation.Restart(const AAmplitude: Single);
begin
  FAmp := AAmplitude;
  ResetTime;
end;

// 감쇠 사인파 — 왕복하며 진폭이 0으로 수렴한다.
function TShakeAnimation.OffsetX: Single;
begin
  var LT := Progress;
  if LT >= 1 then
  begin
    Exit(0);   // 진행 완료 = 오프셋 0 복귀
  end;

  var LAmp := FHost.CardSize.Width * SHAKE_AMP_RATIO * FAmp * (1 - LT);
  Result := LAmp * Sin(LT * 2 * Pi * SHAKE_CYCLES);
end;

procedure TShakeAnimation.Draw;
begin
  // 그리는 것 없음 — OffsetX 값만 제공한다
end;
{$ENDREGION}

{$REGION 'TMoneyCountAnimation'}
constructor TMoneyCountAnimation.Create(const ADelaySeconds: Single);
begin
  inherited Create;
  FDelayRemain := ADelaySeconds;
  FTickAcc := MONEY_TICK_INTERVAL;   // 첫 동전 소리는 카운트 시작과 동시에
end;

function TMoneyCountAnimation.Progress: Single;
begin
  Result := EnsureRange(FT, 0, 1);
end;

procedure TMoneyCountAnimation.Update(const ADeltaMs: Single);
begin
  // 매니저 델타에는 배속이 곱해져 있다 — 대기·동전 소리 간격은 배속 무관(절대 시간)이라 나눠 복원.
  // Update 는 배속>0 일 때만 호출되므로(일시정지 시 매니저가 동결) 0 나눗셈은 없다
  var LSpeed := FHost.GetGameSpeed;
  var LRealSec: Single := 0;
  if LSpeed > 0 then
  begin
    LRealSec := (ADeltaMs / LSpeed) / 1000;
  end;

  if FDelayRemain > 0 then
  begin
    FDelayRemain := FDelayRemain - LRealSec;
    Exit;
  end;

  FT := FT + ADeltaMs / MONEY_COUNT_MS;

  // 금액이 차오르는 동안 동전 소리를 일정 간격으로 흘려 숫자가 도는 것을 귀로도 알게 한다
  if FT < 1 then
  begin
    FTickAcc := FTickAcc + LRealSec;
    if FTickAcc >= MONEY_TICK_INTERVAL then
    begin
      FTickAcc := 0;
      FHost.PlaySound('sfx_coin');
    end;
  end;

  if FT >= 1 then
  begin
    FT := 1;
    FDone := True;   // 완료 시 매니저가 OnDone 호출 — 보드가 카운트다운·버튼 활성화
  end;
end;

procedure TMoneyCountAnimation.Draw;
begin
  // 값 제공형 — 정산 다이얼로그가 Progress 를 읽어 그린다
end;
{$ENDREGION}

{$REGION 'TGukjinMoveAnimation'}
constructor TGukjinMoveAnimation.Create(const ASeat: TSeatPos;
  const APileIndex: Integer; const AFrom, ATo: TRectF; const AAssetId: string);
begin
  inherited Create(GUKJIN_MOVE_MS);
  FSeat := ASeat;
  FPileIndex := APileIndex;
  FFrom := AFrom;
  FTo := ATo;
  FAssetId := AAssetId;
end;

procedure TGukjinMoveAnimation.Draw;
begin
  // z-순서(획득 더미 위·효과 배너 아래) 유지를 위해 최상단 단계에서는 그리지 않는다 — 보드가 DrawFlying 호출
end;

procedure TGukjinMoveAnimation.DrawFlying;
begin
  // ease-in-out — 출발·도착을 부드럽게
  var LT := Progress;
  var LE := LT * LT * (3 - 2 * LT);

  var LR := RectF(
    FFrom.Left + (FTo.Left - FFrom.Left) * LE,
    FFrom.Top + (FTo.Top - FFrom.Top) * LE,
    FFrom.Right + (FTo.Right - FFrom.Right) * LE,
    FFrom.Bottom + (FTo.Bottom - FFrom.Bottom) * LE);

  // 가운데서 살짝 떠오르게 — 더미 위를 넘어가는 느낌
  var LLift := Sin(LT * Pi) * LR.Height * 0.35;
  LR.Offset(0, -LLift);

  // 떠 있는 동안 조금 커지고 그림자를 깐다
  var LPop := 1 + Sin(LT * Pi) * 0.12;
  LR.Inflate(LR.Width * (LPop - 1) / 2, LR.Height * (LPop - 1) / 2);

  var LShadow := LR;
  LShadow.Offset(3, 4);
  FHost.GetCanvas.FillRound(LShadow, 4, $55000000);

  var LAngle := 0.0;
  if FSeat = spLeft then
  begin
    LAngle := 90;
  end
  else
  if FSeat = spRight then
  begin
    LAngle := 270;
  end;

  if IsZero(LAngle) then
  begin
    FHost.DrawCardRotated(LR.CenterPoint.X, LR.CenterPoint.Y, LR.Width, LR.Height, 0, FAssetId, False);
  end
  else
  begin
    // 좌/우 자리는 회전 부채라 회전시켜 그린다(rect 의 가로/세로가 뒤바뀐 상태)
    FHost.DrawCardRotated(LR.CenterPoint.X, LR.CenterPoint.Y, LR.Height, LR.Width, LAngle, FAssetId, False);
  end;

  FHost.GetCanvas.StrokeRound(LR, 4, $FFFFE082, 2);
end;
{$ENDREGION}

{$REGION 'TSitOutFoldAnimation'}
constructor TSitOutFoldAnimation.Create(const AFrom: TArray<TPointF>;
  const AAngle: TArray<Single>);
begin
  inherited Create(FOLD_DURATION_MS);
  FFrom := AFrom;
  FAngle := AAngle;
end;

procedure TSitOutFoldAnimation.Draw;
begin
  // 보드가 배경(자리·중앙·패널)·라벨과 함께 접기 단계 화면에서 DrawCards 를 호출한다
end;

procedure TSitOutFoldAnimation.DrawCards;
begin
  var CS := FHost.CardSize;
  // 뒷패는 공동영역 오른쪽·세로 중앙에 고정 — 그 뒷패 자리로 카드가 빨려들어간다(DrawCenter와 동일 기준)
  var LC := FHost.CommonAreaRect;
  var LTo := PointF(LC.Right - 12 - CS.Width / 2, (LC.Top + LC.Bottom) / 2);

  for var I := 0 to High(FFrom) do
  begin
    // 카드마다 시차를 두고 출발해 한 장씩 빨려들어가는 느낌
    var LSpan := 1 + FOLD_STAGGER;
    var LStart := (I / Max(Length(FFrom), 1)) * FOLD_STAGGER;
    var LP := EnsureRange((Progress * LSpan - LStart), 0, 1);
    if LP <= 0 then
    begin
      LP := 0;
    end;

    // 감속(ease-out) — 뒷패에 닿을 때 부드럽게 멎는다
    var LE := 1 - Sqr(1 - LP);

    var LX := FFrom[I].X + (LTo.X - FFrom[I].X) * LE;
    var LY := FFrom[I].Y + (LTo.Y - FFrom[I].Y) * LE;
    var LScale := 0.45 + (1.0 - 0.45) * LE;     // 쌓여 있던 작은 크기 → 뒷패 크기
    var LAngle := FAngle[I] * (1 - LE);         // 흐트러진 각도 → 반듯하게

    FHost.DrawCardRotated(LX, LY, CS.Width * LScale, CS.Height * LScale, LAngle, '', True);
  end;
end;
{$ENDREGION}

end.
