unit Gostop.Board.Animation.Medal;

// 훈장(메달) 획득 연출 — 내 아바타 위로 메달 배지가 톡 튀어오르며 나타나 잠시 머물다가
// 위로 떠오르며 옅어져 사라진다. 좌표·메달 등급·누적 개수 스냅샷만 받는 자기완결형(게임
// 상태에 의존하지 않음). 아이콘 색상은 Gostop.Medal.Badge(정적 배지)와 동일한 팔레트를 재사용한다.

interface

{$REGION 'uses'}
uses
  System.Types,
  Gostop.Board.Animation,
  Gostop.Engine.Cards;
{$ENDREGION}

type
  /// <summary>
  ///   메달 획득 팝업 연출. ACenter(아바타 상단 중심)에서 시작해 스케일 0→1(살짝 오버슈트)로
  ///   튀어오르듯 등장 → 잠시 유지하며 서서히 위로 떠오름 → 끝부분에서 페이드아웃.
  /// </summary>
  TMedalEarnedAnimation = class(TTimedAnimation)
  strict private
    FCenter: TPointF;
    FMedalType: TBadgeMedalType;
    FCount: Integer;
  public
    constructor Create(const ACenter: TPointF; const AMedalType: TBadgeMedalType; const ACount: Integer);
    procedure Draw; override;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.UITypes,
  System.Math,
  FMX.Types,
  FMX.Graphics,
  Gostop.Draw.Canvas,
  Gostop.Medal.Badge;
{$ENDREGION}

const
  MEDAL_ANIM_DURATION_MS = 1900.0;
  MEDAL_POP_IN_T = 0.16;     // 튀어오르며 등장 완료 시점(오버슈트 포함)
  MEDAL_FADE_OUT_T = 0.72;   // 이 시점부터 서서히 사라지기 시작
  MEDAL_RISE_PX = 70.0;      // 전체 구간 동안 위로 떠오르는 총 거리
  MEDAL_RADIUS = 30.0;

{$REGION 'TMedalEarnedAnimation'}
constructor TMedalEarnedAnimation.Create(const ACenter: TPointF; const AMedalType: TBadgeMedalType;
  const ACount: Integer);
begin
  inherited Create(MEDAL_ANIM_DURATION_MS);
  FCenter := ACenter;
  FMedalType := AMedalType;
  FCount := ACount;
end;

procedure TMedalEarnedAnimation.Draw;
begin
  var LT := Progress;

  // 스케일: 0~POP_IN_T 구간에서 0→1.15→1.0(오버슈트), 이후 유지
  var LScale: Single;
  if LT < MEDAL_POP_IN_T then
  begin
    var LP := LT / MEDAL_POP_IN_T;
    LScale := Sin(LP * Pi * 0.5) * 1.15;   // 0→1.15로 튀어오름
    if LP > 0.6 then
    begin
      LScale := 1.15 - (LP - 0.6) / 0.4 * 0.15;   // 1.15→1.0으로 안착
    end;
  end
  else
  begin
    LScale := 1.0;
  end;

  // 위로 떠오르는 정도(ease-out) — 전 구간에 걸쳐 서서히 상승
  var LRise := MEDAL_RISE_PX * (1 - Sqr(1 - LT));

  // 알파: 등장 시 서서히 진해지고, FADE_OUT_T 이후 서서히 사라짐
  var LAlpha: Single := 1;
  if LT < MEDAL_POP_IN_T then
  begin
    LAlpha := LT / MEDAL_POP_IN_T;
  end
  else
  if LT > MEDAL_FADE_OUT_T then
  begin
    LAlpha := 1 - (LT - MEDAL_FADE_OUT_T) / (1 - MEDAL_FADE_OUT_T);
  end;

  if LAlpha <= 0 then
  begin
    Exit;
  end;

  var LCx := FCenter.X;
  var LCy := FCenter.Y - LRise;
  var LR := MEDAL_RADIUS * LScale;
  var LRect := RectF(LCx - LR, LCy - LR, LCx + LR, LCy + LR);

  var LCanvas := FHost.GetCanvas;
  var LAlphaByte := Cardinal(Round(EnsureRange(LAlpha, 0, 1) * 255));

  // 은은한 후광(메달 색을 옅게 확대)
  var LGlowColor := TAlphaColor((Cardinal(Round(LAlphaByte * 0.35)) shl 24) or
    (Cardinal(TMedalBadge.MedalColor(FMedalType)) and $00FFFFFF));
  LCanvas.FillCircle(RectF(LCx - LR * 1.6, LCy - LR * 1.6, LCx + LR * 1.6, LCy + LR * 1.6), LGlowColor);

  // 메달 원판
  var LMedalColor := TAlphaColor((LAlphaByte shl 24) or (Cardinal(TMedalBadge.MedalColor(FMedalType)) and $00FFFFFF));
  LCanvas.FillCircle(LRect, LMedalColor);

  var LRingColor := TAlphaColor((LAlphaByte shl 24) or $00E6B84E);
  LCanvas.StrokeCircle(LRect, LRingColor, 2.5);

  // 메달 안 누적 개수
  var LTextColor := TAlphaColor((LAlphaByte shl 24) or (Cardinal(TMedalBadge.TextColor(FMedalType)) and $00FFFFFF));
  LCanvas.DrawLabel(LRect, IntToStr(FCount), LTextColor, LR * 0.85, True);

  // 메달 위 안내 문구('동메달 획득!' 등)
  var LLabelColor := TAlphaColor((LAlphaByte shl 24) or $00EDECE0);
  var LLabelRect := RectF(LCx - 100, LRect.Top - 30, LCx + 100, LRect.Top - 2);
  LCanvas.DrawLabel(LLabelRect, FMedalType.ToString + ' 획득!', LLabelColor, 18, True);
end;
{$ENDREGION}

end.
