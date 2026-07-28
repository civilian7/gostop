unit Gostop.Medal.Badge;

// 훈장 메달 배지. 동/은/금 메달을 그리는 자기완결형 클래스.
// 프로필 UI와 아바타 액터에서 공유해서 사용한다.

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.UITypes,
  System.Math,
  FMX.Types,
  FMX.Graphics,
  Gostop.Engine.Cards;
{$ENDREGION}

type
  /// <summary>
  ///   훈장 메달 배지. 난이도별(초급=동/중급=은/고급=금) 올인 횟수를 보유하고,
  ///   개수가 1개 이상인 메달만 왼쪽부터 순서대로(동→은→금) 그린다.
  /// </summary>
  TMedalBadge = class
  private
    FCounts: array [TBadgeMedalType] of Integer;
  public
    constructor Create;
    /// <summary>난이도별 획득 개수를 설정한다(초급=동/중급=은/고급=금).</summary>
    procedure SetCounts(const ABronze, ASilver, AGold: Integer);
    /// <summary>
    ///   개수가 1개 이상인 메달만 AAvatarRect 좌하단부터 오른쪽으로 나란히 그린다.
    ///   메달 안에는 보유 개수를 숫자로 표시한다. 개수 0개인 메달은 아예 그리지 않는다.
    /// </summary>
    procedure DrawAtBottomLeft(const ACanvas: TCanvas; const AAvatarRect: TRectF; const AMedalSize: Single);
    /// <summary>메달 등급의 배경색(동/은/금).</summary>
    class function MedalColor(const AMedalType: TBadgeMedalType): TAlphaColor; static;
    /// <summary>메달 배경색과 대비되는 안쪽 숫자·글자 색.</summary>
    class function TextColor(const AMedalType: TBadgeMedalType): TAlphaColor; static;
  end;

implementation

constructor TMedalBadge.Create;
begin
  inherited Create;
  FCounts[bmtBronze] := 0;
  FCounts[bmtSilver] := 0;
  FCounts[bmtGold] := 0;
end;

procedure TMedalBadge.SetCounts(const ABronze, ASilver, AGold: Integer);
begin
  FCounts[bmtBronze] := ABronze;
  FCounts[bmtSilver] := ASilver;
  FCounts[bmtGold] := AGold;
end;

class function TMedalBadge.MedalColor(const AMedalType: TBadgeMedalType): TAlphaColor;
begin
  case AMedalType of
    bmtBronze:
      Result := TAlphaColor($FFA0622D);   // 동색(갈색)
    bmtSilver:
      Result := TAlphaColor($FFC0C0C0);   // 은색
    bmtGold:
      Result := TAlphaColor($FFFFD700);   // 금색
  else
    Result := TAlphaColors.Gray;
  end;
end;

class function TMedalBadge.TextColor(const AMedalType: TBadgeMedalType): TAlphaColor;
begin
  // 메달 색상에 따라 텍스트 색상 조정(명도 대비 확보)
  case AMedalType of
    bmtBronze:
      Result := TAlphaColor($FFFFFFFF);   // 동메달: 흰색
    bmtSilver:
      Result := TAlphaColor($FF000000);   // 은메달: 검은색
    bmtGold:
      Result := TAlphaColor($FF1A1A1A);   // 금메달: 어두운 회색
  else
    Result := TAlphaColors.Black;
  end;
end;

procedure TMedalBadge.DrawAtBottomLeft(const ACanvas: TCanvas; const AAvatarRect: TRectF;
  const AMedalSize: Single);
begin
  var LGap := AMedalSize * 0.2;
  var LX := AAvatarRect.Left + 4;
  var LY := AAvatarRect.Bottom - AMedalSize - 4;

  for var LType := Low(TBadgeMedalType) to High(TBadgeMedalType) do
  begin
    var LCount := FCounts[LType];
    if LCount <= 0 then
    begin
      Continue;   // 보유하지 않은 등급은 그리지 않는다
    end;

    var LRect := RectF(LX, LY, LX + AMedalSize, LY + AMedalSize);

    // 메달 원형
    ACanvas.Fill.Kind := TBrushKind.Solid;
    ACanvas.Fill.Color := MedalColor(LType);
    ACanvas.FillEllipse(LRect, 1);

    ACanvas.Stroke.Color := TAlphaColor($FFE6B84E);
    ACanvas.Stroke.Thickness := 1.5;
    ACanvas.DrawEllipse(LRect, 1);

    // 메달 안 숫자(보유 개수)
    ACanvas.Fill.Color := TextColor(LType);
    ACanvas.Font.Size := Max(8, Trunc(AMedalSize * 0.55));
    ACanvas.FillText(LRect, IntToStr(LCount), False, 1, [], TTextAlign.Center, TTextAlign.Center);

    LX := LX + AMedalSize + LGap;
  end;
end;

end.
