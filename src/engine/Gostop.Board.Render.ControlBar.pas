unit Gostop.Board.Render.ControlBar;

// 보드에서 빠져나온 하단 컨트롤 바 렌더러(캔버스 무관, 게임 상태 비의존). 제작자 크레딧 + 게임레벨
// 표시 + (관전 뱃지) + 일시정지·자동 버튼 + 음소거·볼륨 슬라이더·속도 슬라이더를 그린다. 게임 상태에
// 의존하지 않고 표시값(TControlBarModel)만 값으로 받아 그리며, 클릭 판정용 히트 rect(TControlBarHit)를
// 돌려준다 — 보드가 이 rect 들을 필드에 보관해 MouseDown 에서 소비한다. 호버는 보드가 계산한
// InputEnabled + MousePos 로 유닛 안에서 판정한다(마우스가 rect 위 & 입력 가능 상태).

interface

{$REGION 'uses'}
uses
  System.Types,
  System.UITypes,
  FMX.Graphics;
{$ENDREGION}

type
  /// <summary>컨트롤 바가 그릴 표시값(보드가 게임 상태에서 값으로 뽑아 넘긴다).</summary>
  TControlBarModel = record
    Width: Single;          // 보드 폭
    Height: Single;         // 보드 높이
    Spectator: Boolean;     // 관전 모드(관전 뱃지 표시)
    LevelText: string;      // 게임레벨 표시 문자열(난이도 라벨 또는 'Lv.N')
    Paused: Boolean;        // 일시정지 상태(버튼 아이콘·문구 전환)
    HasHuman: Boolean;      // 사람이 있는 판(자동 버튼 표시)
    AutoPlay: Boolean;      // 자동 진행 켜짐(자동 버튼 강조)
    GameSpeed: Single;      // 배속(0.5~2.0)
    Muted: Boolean;         // 음소거
    Volume: Single;         // 볼륨(0~1)
    MousePos: TPointF;      // 현재 마우스 위치(호버 판정)
    InputEnabled: Boolean;  // 입력 가능 상태(애니 중이면 False → 호버 끔)
  end;

  /// <summary>컨트롤 바 클릭 판정용 히트 rect 모음(보드가 필드에 보관해 MouseDown 에서 소비).</summary>
  TControlBarHit = record
    Credit: TRectF;    // 제작자 크레딧(GitHub)
    Pause: TRectF;     // 일시정지/재개
    Auto: TRectF;      // 자동 진행(사람 없으면 Empty)
    Mute: TRectF;      // 음소거 토글
    VolTrack: TRectF;  // 볼륨 슬라이더 트랙
    Speed: TRectF;     // 속도 슬라이더 트랙
  end;

  /// <summary>하단 컨트롤 바 렌더러(캔버스 무관, 게임 상태 비의존).</summary>
  TControlBarRender = record
  public
    /// <summary>컨트롤 바를 그리고 클릭 판정용 히트 rect 를 돌려준다.</summary>
    class function Draw(const ACanvas: TCanvas; const AModel: TControlBarModel): TControlBarHit; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Math.Vectors,
  FMX.Types,
  Gostop.Draw.Canvas,
  Gostop.Draw.Fonts;
{$ENDREGION}

const
  ALL_CORNERS = [TCorner.TopLeft, TCorner.TopRight, TCorner.BottomLeft, TCorner.BottomRight];

{$REGION 'TControlBarRender'}
class function TControlBarRender.Draw(const ACanvas: TCanvas; const AModel: TControlBarModel): TControlBarHit;
begin
  var LWidth := AModel.Width;
  var LHeight := AModel.Height;

  // 우하단 제작자 크레딧(오른쪽·아래 8px 여백. 클릭 = GitHub 저장소)
  Result.Credit := RectF(LWidth - 168, LHeight - 25, LWidth - 8, LHeight - 8);
  ACanvas.Fill.Kind := TBrushKind.Solid;
  ACanvas.Fill.Color := $A0FFE082;
  TGostopFonts.Apply(ACanvas, 12);
  ACanvas.FillText(Result.Credit, '@시골프로그래머', False, 1, [], TTextAlign.Trailing, TTextAlign.Center);

  var LBarH := 32.0;
  var LMidX := LWidth / 2;
  var LTop := LHeight - LBarH - 6;
  var LBarW := 710.0;   // 게임레벨 섹션 추가분(약 146px) 반영해 기존 560에서 확장
  if AModel.Spectator then
  begin
    LBarW := LBarW + 60;   // 관전 뱃지 추가분
  end;

  var LBar := RectF(LMidX - LBarW / 2, LTop, LMidX + LBarW / 2, LTop + LBarH);
  var LCY := (LBar.Top + LBar.Bottom) / 2;

  ACanvas.FillRound(LBar, 15, $C0424242);

  // 게임레벨(표시 전용 — 클릭 불가. 변경은 새 게임 설정에서만 가능)
  ACanvas.DrawLabel(RectF(LBar.Left + 12, LBar.Top, LBar.Left + 68, LBar.Bottom), '게임레벨', $FFD8E0D0, 12);
  ACanvas.DrawLabel(RectF(LBar.Left + 70, LBar.Top, LBar.Left + 138, LBar.Bottom), AModel.LevelText, $FFFFE082, 13);

  var LLevelEndX := LBar.Left + 138;
  if AModel.Spectator then
  begin
    var LSpecR := RectF(LLevelEndX + 6, LBar.Top + 4, LLevelEndX + 60, LBar.Bottom - 4);
    ACanvas.FillRound(LSpecR, LSpecR.Height / 2, $FF37474F);
    ACanvas.DrawLabel(LSpecR, '관전', $FFFFE082, 12);
    LLevelEndX := LSpecR.Right;
  end;

  ACanvas.Stroke.Kind := TBrushKind.Solid;
  ACanvas.Stroke.Color := $30FFFFFF;
  ACanvas.Stroke.Thickness := 1;
  ACanvas.DrawLine(PointF(LLevelEndX + 8, LBar.Top + 6), PointF(LLevelEndX + 8, LBar.Bottom - 6), 1);

  // 일시정지/재개 버튼(스페이스바와 동일 동작) — 아이콘 + 설명 텍스트(잘리지 않게 넉넉한 폭)
  Result.Pause := RectF(LLevelEndX + 16, LBar.Top + 3, LLevelEndX + 114, LBar.Bottom - 3);
  var LPauseHot := AModel.InputEnabled and Result.Pause.Contains(AModel.MousePos);
  ACanvas.FillRound(Result.Pause, 6, IfThen(LPauseHot, $50FFFFFF, $30FFFFFF));
  if AModel.Paused then
  begin
    // 재생 삼각형(재개)
    var LTri: TPolygon;
    SetLength(LTri, 3);
    LTri[0] := PointF(Result.Pause.Left + 12, LCY - 7);
    LTri[1] := PointF(Result.Pause.Left + 12, LCY + 7);
    LTri[2] := PointF(Result.Pause.Left + 22, LCY);
    ACanvas.Fill.Color := $FF80CBC4;
    ACanvas.FillPolygon(LTri, 1);
    ACanvas.DrawLabel(RectF(Result.Pause.Left + 26, LBar.Top, Result.Pause.Right - 2, LBar.Bottom), '재개', TAlphaColors.White, 12.5);
  end
  else
  begin
    // 일시정지 막대 두 개
    ACanvas.Fill.Color := $FFFFD54A;
    ACanvas.FillRect(RectF(Result.Pause.Left + 12, LCY - 7, Result.Pause.Left + 16, LCY + 7), 1, 1, [], 1);
    ACanvas.FillRect(RectF(Result.Pause.Left + 19, LCY - 7, Result.Pause.Left + 23, LCY + 7), 1, 1, [], 1);
    ACanvas.DrawLabel(RectF(Result.Pause.Left + 26, LBar.Top, Result.Pause.Right - 2, LBar.Bottom), '일시정지', TAlphaColors.White, 12.5);
  end;

  // 자동 진행 버튼(이번 판 한정 — 내 턴도 AI가 대신 결정) — 사람이 있는 판에서만 표시.
  // 문구는 항상 "자동"으로 고정(켜짐 여부는 색으로만 구분)해 텍스트 폭 걱정 없이 확실히 표시되게 한다
  var LAfterAuto := Result.Pause;
  if AModel.HasHuman then
  begin
    Result.Auto := RectF(Result.Pause.Right + 8, LBar.Top + 3, Result.Pause.Right + 66, LBar.Bottom - 3);
    if AModel.AutoPlay then
    begin
      ACanvas.FillRound(Result.Auto, 6, $FF2E7D32);
    end
    else
    begin
      var LAutoHot := AModel.InputEnabled and Result.Auto.Contains(AModel.MousePos);
      ACanvas.FillRound(Result.Auto, 6, IfThen(LAutoHot, $50FFFFFF, $30FFFFFF));
    end;

    ACanvas.DrawLabel(Result.Auto, '자동', TAlphaColors.White, 12.5);
    LAfterAuto := Result.Auto;
  end
  else
  begin
    Result.Auto := TRectF.Empty;
  end;

  // "소리" 설명 라벨(속도 라벨과 동일 패턴)
  ACanvas.DrawLabel(RectF(LAfterAuto.Right + 8, LBar.Top, LAfterAuto.Right + 40, LBar.Bottom), '소리', $FFD8E0D0, 12);

  // 스피커 아이콘(클릭=음소거 토글)
  Result.Mute := RectF(LAfterAuto.Right + 42, LBar.Top + 3, LAfterAuto.Right + 70, LBar.Bottom - 3);
  ACanvas.Fill.Color := TAlphaColors.White;
  ACanvas.FillRect(RectF(Result.Mute.Left + 2, LCY - 4, Result.Mute.Left + 8, LCY + 4), 1, 1, ALL_CORNERS, 1);
  var LCone: TPolygon;
  SetLength(LCone, 4);
  LCone[0] := PointF(Result.Mute.Left + 8, LCY - 4);
  LCone[1] := PointF(Result.Mute.Left + 15, LCY - 9);
  LCone[2] := PointF(Result.Mute.Left + 15, LCY + 9);
  LCone[3] := PointF(Result.Mute.Left + 8, LCY + 4);
  ACanvas.FillPolygon(LCone, 1);
  if AModel.Muted then
  begin
    ACanvas.Stroke.Kind := TBrushKind.Solid;
    ACanvas.Stroke.Color := $FFE53935;
    ACanvas.Stroke.Thickness := 2.5;
    ACanvas.DrawLine(PointF(Result.Mute.Left + 1, LCY + 10), PointF(Result.Mute.Left + 24, LCY - 10), 1);
  end
  else
  begin
    ACanvas.Stroke.Kind := TBrushKind.Solid;
    ACanvas.Stroke.Color := TAlphaColors.White;
    ACanvas.Stroke.Thickness := 2;
    ACanvas.DrawArc(PointF(Result.Mute.Left + 16, LCY), PointF(4, 5), -60, 120, 1);
    ACanvas.DrawArc(PointF(Result.Mute.Left + 16, LCY), PointF(8, 9), -60, 120, 1);
  end;

  // 볼륨 슬라이더
  var LTrack := RectF(Result.Mute.Right + 10, LCY - 3, Result.Mute.Right + 10 + 110, LCY + 3);
  Result.VolTrack := RectF(LTrack.Left - 8, LBar.Top, LTrack.Right + 8, LBar.Bottom);
  ACanvas.FillRound(LTrack, 3, $50FFFFFF);
  var LKX := LTrack.Left + LTrack.Width * AModel.Volume;
  ACanvas.Fill.Color := $FFFFD54A;
  ACanvas.FillRect(RectF(LTrack.Left, LTrack.Top, LKX, LTrack.Bottom), 3, 3, ALL_CORNERS, 1);
  ACanvas.Fill.Color := TAlphaColors.White;
  ACanvas.FillEllipse(RectF(LKX - 7, LCY - 7, LKX + 7, LCY + 7), 1);

  // 속도 슬라이더(0.5~2.0)
  ACanvas.DrawLabel(RectF(LTrack.Right + 14, LBar.Top, LTrack.Right + 48, LBar.Bottom), '속도', $FFD8E0D0, 12);
  var LSpd := RectF(LTrack.Right + 52, LCY - 3, LTrack.Right + 52 + 90, LCY + 3);
  Result.Speed := RectF(LSpd.Left - 8, LBar.Top, LSpd.Right + 8, LBar.Bottom);
  ACanvas.FillRound(LSpd, 3, $50FFFFFF);
  var LST := (AModel.GameSpeed - 0.5) / 1.5;   // 0.5~2.0 → 0~1
  var LSX := LSpd.Left + LSpd.Width * LST;
  ACanvas.Fill.Color := $FF80CBC4;
  ACanvas.FillRect(RectF(LSpd.Left, LSpd.Top, LSX, LSpd.Bottom), 3, 3, ALL_CORNERS, 1);
  ACanvas.Fill.Color := TAlphaColors.White;
  ACanvas.FillEllipse(RectF(LSX - 7, LCY - 7, LSX + 7, LCY + 7), 1);
  ACanvas.DrawLabel(RectF(LSpd.Right + 10, LBar.Top, LBar.Right - 4, LBar.Bottom), Format('×%.1f', [AModel.GameSpeed]), $FFFFE082, 12);
end;
{$ENDREGION}

end.
