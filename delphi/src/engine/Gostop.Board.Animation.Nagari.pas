unit Gostop.Board.Animation.Nagari;

// 나가리(무승부) 연출 — 모든 좌석의 먹은 패를 중앙 바닥으로 우르르 던지고 붉은 인주 도장을 쾅 찍는다.
// 좌표 스냅샷만 받아 게임 상태에 의존하지 않는 자기완결형(베이스·매니저는 Gostop.Board.Animation).

interface

{$REGION 'uses'}
uses
  Gostop.Board.Animation;
{$ENDREGION}

type
  /// <summary>나가리 던지기 렌더에 쓰는 먹은 패 한 장의 스냅샷(출발=좌석 아바타, 도착=중앙 바닥).</summary>
  TNagariCard = record
    AssetId: string;
    FromX: Single;   // 출발 중심(좌석 아바타)
    FromY: Single;
    ToX: Single;     // 도착 중심(중앙 바닥에 흩뿌려짐)
    ToY: Single;
    Delay: Single;   // 던지기 시작 지연(정규화 진행도 0~NAGARI_THROW_WINDOW)
    Rot: Single;     // 도착 시 회전각(도)
  end;

  /// <summary>
  ///   나가리(무승부) 연출. 시작 시 받은 '먹은 패' 스냅샷들을 각 좌석 아바타에서 중앙 바닥으로
  ///   시차를 두고 우르르 던져 쌓은 뒤, 가운데 '나가리' 붉은 도장이 크게 나타나 제 크기로
  ///   정착(쾅)하며 화면을 흔든다. 좌표 스냅샷만 받으므로 게임 상태에 의존하지 않는 자기완결형.
  /// </summary>
  TNagariAnimation = class(TTimedAnimation)
  strict private
    FCards: TArray<TNagariCard>;
    FStamped: Boolean;           // 쾅 시점(흔들림·소리)을 한 번만 발동
    procedure DrawThrownCards;
    procedure DrawStamp;
  protected
    procedure DoProgress(const AT: Single); override;   // 도장 정착 시점 트리거
  public
    constructor Create(const ACards: TArray<TNagariCard>);
    procedure Draw; override;
  end;

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.UITypes,
  System.Math,
  System.Math.Vectors,
  FMX.Types,
  FMX.Graphics,
  Gostop.Draw.Canvas,
  Gostop.Draw.Fonts,
  Gostop.Draw.Palette;
{$ENDREGION}

const
  // 나가리 연출 타이밍(진행도 FT 0~1 기준). 총 지속은 NAGARI_DURATION_MS(배속 미적용 기준).
  NAGARI_DURATION_MS = 1500.0;
  NAGARI_THROW_WINDOW = 0.34;   // 카드들이 던져지기 시작하는 시차 창(정규화) — 이 안에서 우르르 출발
  NAGARI_FLY_T = 0.26;          // 카드 한 장이 아바타→중앙으로 날아가는 소요(정규화)
  // 마지막 카드 도착 = THROW_WINDOW + FLY_T = 0.60. 그 뒤 도장을 찍는다.
  NAGARI_STAMP_IN_T = 0.62;     // '나가리' 도장이 나타나기 시작하는 진행도
  NAGARI_STAMP_SET_T = 0.82;    // 도장이 제 크기로 정착(쾅)하는 진행도 — 이때 흔들림·소리

{$REGION 'TNagariAnimation'}
constructor TNagariAnimation.Create(const ACards: TArray<TNagariCard>);
begin
  inherited Create(NAGARI_DURATION_MS);
  FCards := ACards;
  FStamped := False;
end;

// 도장이 정착하는 순간: 화면을 흔들고 무승부 소리를 낸다(한 번만)
procedure TNagariAnimation.DoProgress(const AT: Single);
begin
  inherited;
  if (not FStamped) and (AT >= NAGARI_STAMP_SET_T) then
  begin
    FStamped := True;
    FHost.BeginShakeEffect(1.4);
    FHost.PlaySound('draw');
  end;
end;

// 먹은 패를 각 좌석 아바타(출발)에서 중앙 바닥(도착)으로 시차를 두고 날려 그린다.
// 아직 던질 차례가 안 된 카드(로컬 진행 <=0)는 그리지 않는다(원본 먹은패 더미가 그 자리에 있음).
procedure TNagariAnimation.DrawThrownCards;
begin
  var LCS := FHost.CardSize;
  var LT := Progress;
  for var I := 0 to High(FCards) do
  begin
    var LCard := FCards[I];
    var LP := (LT - LCard.Delay) / NAGARI_FLY_T;
    if LP <= 0 then
    begin
      Continue;
    end;

    if LP > 1 then
    begin
      LP := 1;
    end;

    var LEase := 1 - Sqr(1 - LP);   // ease-out(빠르게 날아가 부드럽게 안착)
    var LX := LCard.FromX + (LCard.ToX - LCard.FromX) * LEase;
    var LY := LCard.FromY + (LCard.ToY - LCard.FromY) * LEase;
    FHost.DrawCardRotated(LX, LY, LCS.Width, LCS.Height, LCard.Rot * LEase, LCard.AssetId, False);
  end;
end;

// 가운데 '나가리' 붉은 인주 도장. 큰 크기로 나타나 제 크기로 감속하며 정착한다.
procedure TNagariAnimation.DrawStamp;
begin
  if Progress < NAGARI_STAMP_IN_T then
  begin
    Exit;
  end;

  var LS := (Progress - NAGARI_STAMP_IN_T) / (NAGARI_STAMP_SET_T - NAGARI_STAMP_IN_T);
  if LS > 1 then
  begin
    LS := 1;
  end;

  var LScale := 1.0 + Sqr(1 - LS) * 1.1;   // 2.1배 → 1.0배로 감속
  var LAlpha := LS;                        // 등장하며 서서히 진해짐

  var LCanvas := FHost.GetCanvas;
  var LCen := FHost.CenterRegion;
  var LCx := (LCen.Left + LCen.Right) / 2 - FHost.ShakeOffsetX;   // 도장은 흔들림에 같이 떨지 않게 상쇄
  var LCy := (LCen.Top + LCen.Bottom) / 2;
  var LR0 := System.Math.Min(LCen.Width, LCen.Height) * 0.30;

  var LSaved := LCanvas.Matrix;
  var LMatrix := TMatrix.CreateTranslation(-LCx, -LCy) *
    TMatrix.CreateScaling(LScale, LScale) *
    TMatrix.CreateRotation(DegToRad(-8)) *
    TMatrix.CreateTranslation(LCx, LCy);
  LCanvas.SetMatrix(LMatrix * LSaved);
  try
    var LOuter := RectF(LCx - LR0, LCy - LR0, LCx + LR0, LCy + LR0);
    var LInner := RectF(LCx - LR0 * 0.80, LCy - LR0 * 0.80, LCx + LR0 * 0.80, LCy + LR0 * 0.80);
    var LFillAlpha := Round(LAlpha * $42);
    var LLineAlpha := Round(LAlpha * $FF);
    var LLineColor := TAlphaColor((Cardinal(LLineAlpha) shl 24) or TPalette.StampLineRgb);

    LCanvas.FillCircle(LOuter, TAlphaColor((Cardinal(LFillAlpha) shl 24) or TPalette.StampFillRgb));
    LCanvas.StrokeCircle(LOuter, LLineColor, System.Math.Max(3.0, LR0 * 0.06));
    LCanvas.StrokeCircle(LInner, LLineColor, System.Math.Max(2.0, LR0 * 0.03));

    LCanvas.Fill.Kind := TBrushKind.Solid;
    LCanvas.Fill.Color := TAlphaColor((Cardinal(LLineAlpha) shl 24) or TPalette.StampTextRgb);
    TGostopFonts.Apply(LCanvas, LR0 * 0.42, True);
    LCanvas.FillText(LOuter, '나가리', False, 1, [], TTextAlign.Center, TTextAlign.Center);
  finally
    LCanvas.SetMatrix(LSaved);
  end;
end;

procedure TNagariAnimation.Draw;
begin
  DrawThrownCards;
  DrawStamp;
end;
{$ENDREGION}

end.
