unit Gostop.Board.Render.Widgets;

// 보드에서 빠져나온 공용 위젯 렌더러. 게임 상태에 의존하지 않고 Canvas·좌표·표시 데이터 + 호버/눌림
// Boolean 만 받아 그린다(호버·눌림 판정은 보드가 IsHot/IsPressed 로 계산해 넘긴다).
// 첫 입주: 표준 다이얼로그 버튼.

interface

{$REGION 'uses'}
uses
  System.Types,
  System.UITypes,
  FMX.Graphics;
{$ENDREGION}

type
  /// <summary>표준 다이얼로그 버튼 종류(색상 통일).</summary>
  TDlgBtnKind = (
    dbkNeutral,   // 회색(기본)
    dbkPrimary,   // 녹색(긍정/확인)
    dbkDanger,    // 빨강(취소/부정)
    dbkAccent     // 금색(강조)
  );

  /// <summary>공용 위젯 렌더러(순수 렌더 — 게임 상태 비의존).</summary>
  TWidgetRender = record
  public
    /// <summary>표준 다이얼로그 버튼을 그린다. 반환값은 클릭 판정용 rect(=ARect).</summary>
    class function StdButton(const ACanvas: TCanvas; const ARect: TRectF; const ACaption: string;
      const AKind: TDlgBtnKind; const AEnabled: Boolean; const AFontSize: Single;
      const AHover, APressed: Boolean): TRectF; static;
    /// <summary>설정 다이얼로그의 값 변경 버튼(텍스트형).</summary>
    class procedure CfgValueButton(const ACanvas: TCanvas; const ARect: TRectF; const AText: string;
      const AHover, APressed: Boolean); static;
    /// <summary>설정 다이얼로그의 켬/끔 토글 스위치.</summary>
    class procedure CfgToggle(const ACanvas: TCanvas; const ARect: TRectF;
      const AOn, AHover, APressed: Boolean); static;
  end;

implementation

{$REGION 'uses'}
uses
  Gostop.Draw.Canvas,
  Gostop.Draw.Palette;
{$ENDREGION}

{$REGION 'TWidgetRender'}
// 융기(3D) 버튼: 세로 그라디언트 + 아래 융기 그림자 + 상단 이너 하이라이트 + 눌림(내려앉음).
// 목업 타이틀 버튼 스타일 — 타이틀·모든 다이얼로그가 공용한다.
class function TWidgetRender.StdButton(const ACanvas: TCanvas; const ARect: TRectF; const ACaption: string;
  const AKind: TDlgBtnKind; const AEnabled: Boolean; const AFontSize: Single;
  const AHover, APressed: Boolean): TRectF;
const
  RADIUS = 11.0;
  RAISE_H = 4.0;   // 융기 그림자 높이(눌리지 않았을 때)
begin
  Result := ARect;

  if not AEnabled then
  begin
    ACanvas.FillRound(ARect, RADIUS, TPalette.BtnDisabledFill);
    ACanvas.StrokeRound(ARect, RADIUS, TPalette.BorderFaint, 1);
    ACanvas.DrawLabel(ARect, ACaption, TPalette.BtnDisabledText, AFontSize);
    Exit;
  end;

  // 종류별 그라디언트 상/하 색
  var LTop: TAlphaColor := TPalette.BtnNeutralTop;
  var LBottom: TAlphaColor := TPalette.BtnNeutralBottom;
  case AKind of
    dbkPrimary:
      begin
        LTop := TPalette.BtnPrimaryTop;
        LBottom := TPalette.BtnPrimaryBottom;
      end;
    dbkDanger:
      begin
        LTop := TPalette.BtnDangerTop;
        LBottom := TPalette.BtnDangerBottom;
      end;
    dbkAccent:
      begin
        LTop := TPalette.BtnAccentTop;
        LBottom := TPalette.BtnAccentBottom;
      end;
  end;

  if AHover then
  begin
    LTop := AdjustColor(LTop, 18);
    LBottom := AdjustColor(LBottom, 18);
  end;

  // 눌리면 융기 그림자를 없애고 버튼면을 그림자 높이만큼 아래로 내려 '내려앉는' 느낌
  var LDrop: Single := 0;
  if APressed then
  begin
    LDrop := RAISE_H;
    LTop := AdjustColor(LTop, -14);
    LBottom := AdjustColor(LBottom, -14);
  end
  else
  begin
    // 융기 그림자: 버튼면 아래에 살짝 튀어나온 어두운 바닥
    ACanvas.FillRound(RectF(ARect.Left, ARect.Top + RAISE_H, ARect.Right, ARect.Bottom), RADIUS, TPalette.BtnRaiseShadow);
  end;

  var LFace := RectF(ARect.Left, ARect.Top + LDrop, ARect.Right, ARect.Bottom - RAISE_H + LDrop);
  ACanvas.FillRoundGradient(LFace, RADIUS, LTop, LBottom);
  // 상단 모서리 하이라이트(윗변만 — 반높이 사각형을 stroke 하면 중앙에 가로선이 생기므로 선 하나로)
  ACanvas.Stroke.Kind := TBrushKind.Solid;
  ACanvas.Stroke.Color := TPalette.BtnTopHighlight;
  ACanvas.Stroke.Thickness := 1.4;
  ACanvas.DrawLine(PointF(LFace.Left + RADIUS, LFace.Top + 1.6), PointF(LFace.Right - RADIUS, LFace.Top + 1.6), 1);
  ACanvas.StrokeRound(LFace, RADIUS, TPalette.BorderSoft, 1);
  ACanvas.DrawLabel(LFace, ACaption, TPalette.BtnCaption, AFontSize);
end;

class procedure TWidgetRender.CfgValueButton(const ACanvas: TCanvas; const ARect: TRectF; const AText: string;
  const AHover, APressed: Boolean);
begin
  var LBtnColor: TAlphaColor := TPalette.PanelDark;
  var LBtnBorder: TAlphaColor := TPalette.BorderMild;
  if APressed then
  begin
    LBtnColor := AdjustColor(LBtnColor, -14);
  end
  else
  if AHover then
  begin
    LBtnColor := AdjustColor(LBtnColor, 18);
    LBtnBorder := TPalette.GoldHover;
  end;

  ACanvas.FillRound(ARect, 8, LBtnColor);
  ACanvas.StrokeRound(ARect, 8, LBtnBorder, 1);
  ACanvas.DrawLabel(ARect, AText, TPalette.GoldText, 15);
end;

class procedure TWidgetRender.CfgToggle(const ACanvas: TCanvas; const ARect: TRectF;
  const AOn, AHover, APressed: Boolean);
const
  TRACK_W = 50.0;
  TRACK_H = 26.0;
begin
  var LCy := (ARect.Top + ARect.Bottom) / 2;
  var LTrack := RectF(ARect.Right - TRACK_W, LCy - TRACK_H / 2, ARect.Right, LCy + TRACK_H / 2);

  var LTrackColor: TAlphaColor := TPalette.ToggleOff;
  if AOn then
  begin
    LTrackColor := TPalette.BtnPrimary;
  end;

  var LBorder: TAlphaColor := TPalette.BorderSoft;
  if APressed then
  begin
    LTrackColor := AdjustColor(LTrackColor, -24);
  end
  else
  if AHover then
  begin
    LTrackColor := AdjustColor(LTrackColor, 22);
    LBorder := TPalette.GoldHover;
  end;

  ACanvas.FillRound(LTrack, TRACK_H / 2, LTrackColor);
  ACanvas.StrokeRound(LTrack, TRACK_H / 2, LBorder, 1);

  var LKnobD := TRACK_H - 6;
  var LKnobX := LTrack.Left + 3;
  if AOn then
  begin
    LKnobX := LTrack.Right - 3 - LKnobD;
  end;

  ACanvas.FillCircle(RectF(LKnobX, LTrack.Top + 3, LKnobX + LKnobD, LTrack.Top + 3 + LKnobD), TAlphaColors.White);
end;
{$ENDREGION}

end.
