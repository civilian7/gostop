unit Gostop.Board.Render.ControlBar;

// 게임 중 화면 상단에 고정되는 컨트롤 바 렌더러(캔버스 무관, 게임 상태 비의존). 왼쪽부터 로고(→GitHub) ·
// 내 프로필(아바타 + 전적·승률, 랭킹 자리는 추후) · 게임레벨·관전 뱃지 · 일시정지·자동 아이콘 버튼,
// 오른쪽에 음소거 버튼+볼륨 슬라이더 · 속도 버튼(1.0× 복귀)+속도 슬라이더+배속값을 그린다.
// 표시값(TControlBarModel)만 값으로 받아 그리며 클릭 판정용 히트 rect(TControlBarHit)를 돌려준다 —
// 보드가 이 rect 들을 필드에 보관해 MouseDown 에서 소비한다. 호버는 InputEnabled+MousePos 로 유닛 안 판정.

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
    Width: Single;          // 보드 폭(바는 상단 전체폭)
    AvatarBmp: TBitmap;     // 내 아바타(관전이면 nil — 자리표시 렌더)
    Wins: Integer;          // 총 승
    Losses: Integer;        // 총 패
    WinRate: Integer;       // 승률(%)
    Spectator: Boolean;     // 관전 모드(관전 뱃지 표시)
    LevelText: string;      // 게임레벨 뱃지 문자열(난이도 라벨 또는 'Lv.N')
    Paused: Boolean;        // 일시정지 상태(아이콘 전환)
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
    Logo: TRectF;        // 로고(→GitHub)
    Pause: TRectF;       // 일시정지/재개
    Auto: TRectF;        // 자동 진행(사람 없으면 Empty)
    Mute: TRectF;        // 음소거 토글
    VolTrack: TRectF;    // 볼륨 슬라이더 트랙
    Speed: TRectF;       // 속도 슬라이더 트랙
    SpeedReset: TRectF;  // 속도 1.0× 복귀 버튼
  end;

  /// <summary>상단 컨트롤 바 렌더러(캔버스 무관, 게임 상태 비의존).</summary>
  TControlBarRender = record
  public
    /// <summary>바 높이(px). 보드가 게임 요소를 이 아래로 배치할 때 참조.</summary>
    class function BarHeight: Single; static;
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
  Gostop.Draw.Canvas;
{$ENDREGION}

const
  ALL_CORNERS = [TCorner.TopLeft, TCorner.TopRight, TCorner.BottomLeft, TCorner.BottomRight];
  BAR_H = 46.0;

  // 색
  CLR_BAR      = TAlphaColor($E016191A);   // 어두운 유리 배경
  CLR_BRASS    = TAlphaColor($8CC9A24B);   // 하단 놋쇠 경계·뱃지 테두리
  CLR_SEP      = TAlphaColor($22FFFFFF);   // 구분선
  CLR_GOLD     = TAlphaColor($FFFFD54A);   // 로고·강조
  CLR_GOLDSOFT = TAlphaColor($FFFFE082);   // 전적·값
  CLR_LABEL    = TAlphaColor($FFD8E0D0);   // 일반 라벨
  CLR_ICONBG   = TAlphaColor($18FFFFFF);   // 아이콘 버튼 배경(기본)
  CLR_ICONBGH  = TAlphaColor($34FFFFFF);   // 아이콘 버튼 배경(호버)
  CLR_AUTOON   = TAlphaColor($FF2E7D32);   // 자동 켜짐(녹색)
  CLR_ICON     = TAlphaColor($FFFFFFFF);   // 아이콘 선/면
  CLR_TRACK    = TAlphaColor($50FFFFFF);   // 슬라이더 트랙
  CLR_VOLFILL  = TAlphaColor($FFFFD54A);   // 볼륨 채움
  CLR_SPDFILL  = TAlphaColor($FF80CBC4);   // 속도 채움

{$REGION 'TControlBarRender'}
class function TControlBarRender.BarHeight: Single;
begin
  Result := BAR_H;
end;

class function TControlBarRender.Draw(const ACanvas: TCanvas; const AModel: TControlBarModel): TControlBarHit;
const
  ICON = 30.0;   // 아이콘 버튼 한 변
var
  LCY: Single;

  // 아이콘 버튼 배경(정사각 라운드). AOn 이면 강조색, 아니면 호버/기본.
  procedure IconBg(const R: TRectF; const AHot, AOn: Boolean);
  begin
    if AOn then
    begin
      ACanvas.FillRound(R, 7, CLR_AUTOON);
    end
    else
    if AHot then
    begin
      ACanvas.FillRound(R, 7, CLR_ICONBGH);
    end
    else
    begin
      ACanvas.FillRound(R, 7, CLR_ICONBG);
    end;
  end;

  procedure Sep(const AX: Single);
  begin
    ACanvas.Stroke.Kind := TBrushKind.Solid;
    ACanvas.Stroke.Color := CLR_SEP;
    ACanvas.Stroke.Thickness := 1;
    ACanvas.DrawLine(PointF(AX, LCY - 13), PointF(AX, LCY + 13), 1);
  end;

  procedure PauseIcon(const ACx: Single; const APaused: Boolean);
  begin
    ACanvas.Fill.Kind := TBrushKind.Solid;
    ACanvas.Fill.Color := CLR_ICON;
    if APaused then
    begin
      // 재생 삼각형(재개)
      var LTri: TPolygon;
      SetLength(LTri, 3);
      LTri[0] := PointF(ACx - 5, LCY - 7);
      LTri[1] := PointF(ACx - 5, LCY + 7);
      LTri[2] := PointF(ACx + 7, LCY);
      ACanvas.FillPolygon(LTri, 1);
    end
    else
    begin
      ACanvas.FillRect(RectF(ACx - 6, LCY - 7, ACx - 2, LCY + 7), 1, 1, ALL_CORNERS, 1);
      ACanvas.FillRect(RectF(ACx + 2, LCY - 7, ACx + 6, LCY + 7), 1, 1, ALL_CORNERS, 1);
    end;
  end;

  // 자동 진행 = 로봇 얼굴
  procedure RobotIcon(const ACx: Single);
  begin
    ACanvas.FillRound(RectF(ACx - 8, LCY - 4, ACx + 8, LCY + 8), 3, CLR_ICON);
    // 안테나
    ACanvas.Stroke.Kind := TBrushKind.Solid;
    ACanvas.Stroke.Color := CLR_ICON;
    ACanvas.Stroke.Thickness := 1.6;
    ACanvas.DrawLine(PointF(ACx, LCY - 4), PointF(ACx, LCY - 8), 1);
    ACanvas.FillEllipse(RectF(ACx - 1.6, LCY - 10.6, ACx + 1.6, LCY - 7.4), 1);
    // 눈(어두운 점)
    ACanvas.Fill.Color := CLR_BAR;
    ACanvas.FillEllipse(RectF(ACx - 5, LCY, ACx - 2, LCY + 3), 1);
    ACanvas.FillEllipse(RectF(ACx + 2, LCY, ACx + 5, LCY + 3), 1);
    ACanvas.Fill.Color := CLR_ICON;
  end;

  procedure SpeakerIcon(const ALeft: Single; const AMuted: Boolean);
  begin
    ACanvas.Fill.Kind := TBrushKind.Solid;
    ACanvas.Fill.Color := CLR_ICON;
    ACanvas.FillRect(RectF(ALeft, LCY - 4, ALeft + 6, LCY + 4), 1, 1, ALL_CORNERS, 1);
    var LCone: TPolygon;
    SetLength(LCone, 4);
    LCone[0] := PointF(ALeft + 6, LCY - 4);
    LCone[1] := PointF(ALeft + 13, LCY - 9);
    LCone[2] := PointF(ALeft + 13, LCY + 9);
    LCone[3] := PointF(ALeft + 6, LCY + 4);
    ACanvas.FillPolygon(LCone, 1);
    if AMuted then
    begin
      ACanvas.Stroke.Kind := TBrushKind.Solid;
      ACanvas.Stroke.Color := TAlphaColor($FFE53935);
      ACanvas.Stroke.Thickness := 2.4;
      ACanvas.DrawLine(PointF(ALeft - 1, LCY + 10), PointF(ALeft + 20, LCY - 10), 1);
    end
    else
    begin
      ACanvas.Stroke.Kind := TBrushKind.Solid;
      ACanvas.Stroke.Color := CLR_ICON;
      ACanvas.Stroke.Thickness := 1.8;
      ACanvas.DrawArc(PointF(ALeft + 14, LCY), PointF(4, 5), -60, 120, 1);
    end;
  end;

  // 속도 복귀 = 빨리감기 이중 삼각형
  procedure FastForwardIcon(const ACx: Single);
  begin
    ACanvas.Fill.Kind := TBrushKind.Solid;
    ACanvas.Fill.Color := CLR_ICON;
    var LT: TPolygon;
    SetLength(LT, 3);
    LT[0] := PointF(ACx - 8, LCY - 6);
    LT[1] := PointF(ACx - 8, LCY + 6);
    LT[2] := PointF(ACx - 1, LCY);
    ACanvas.FillPolygon(LT, 1);
    LT[0] := PointF(ACx, LCY - 6);
    LT[1] := PointF(ACx, LCY + 6);
    LT[2] := PointF(ACx + 7, LCY);
    ACanvas.FillPolygon(LT, 1);
  end;

  // 슬라이더(트랙 + 채움 + 노브). 반환값은 넉넉한 히트 rect.
  function Slider(const ALeft, AWidth, AValue: Single; const AFill: TAlphaColor): TRectF;
  begin
    var LTrack := RectF(ALeft, LCY - 3, ALeft + AWidth, LCY + 3);
    ACanvas.FillRound(LTrack, 3, CLR_TRACK);
    var LKX := LTrack.Left + LTrack.Width * AValue;
    ACanvas.Fill.Kind := TBrushKind.Solid;
    ACanvas.Fill.Color := AFill;
    ACanvas.FillRect(RectF(LTrack.Left, LTrack.Top, LKX, LTrack.Bottom), 3, 3, ALL_CORNERS, 1);
    ACanvas.Fill.Color := CLR_ICON;
    ACanvas.FillEllipse(RectF(LKX - 7, LCY - 7, LKX + 7, LCY + 7), 1);
    Result := RectF(ALeft - 7, 0, ALeft + AWidth + 7, BAR_H);
  end;

begin
  LCY := BAR_H / 2;
  var LWidth := AModel.Width;

  // ── 바 배경 + 하단 놋쇠 경계 ──
  ACanvas.FillRound(RectF(0, 0, LWidth, BAR_H), 0, CLR_BAR);
  ACanvas.Stroke.Kind := TBrushKind.Solid;
  ACanvas.Stroke.Color := CLR_BRASS;
  ACanvas.Stroke.Thickness := 1.5;
  ACanvas.DrawLine(PointF(0, BAR_H), PointF(LWidth, BAR_H), 1);

  var LX := 12.0;

  // ── 로고(→GitHub) ──
  var LMark := RectF(LX, LCY - 15, LX + 21, LCY + 15);
  ACanvas.FillRound(LMark, 5, TAlphaColor($FFF0E6CC));
  ACanvas.StrokeRound(LMark, 5, TAlphaColor($FFEFE4C4), 1.5);
  ACanvas.Fill.Kind := TBrushKind.Solid;
  ACanvas.Fill.Color := TAlphaColor($FFC0392B);
  ACanvas.FillEllipse(RectF(LMark.Left + 6.5, LMark.Top + 5, LMark.Left + 14.5, LMark.Top + 13), 1);
  var LNameX := LMark.Right + 8;
  ACanvas.DrawLabelLeft(RectF(LNameX, 0, LNameX + 106, BAR_H), '루미 고스톱', CLR_GOLD, 15.5, True);
  Result.Logo := RectF(LX, 5, LNameX + 106, BAR_H - 5);
  LX := LNameX + 108;

  Sep(LX);
  LX := LX + 12;

  // ── 내 프로필: 아바타 + 전적·승률(한 줄) ──
  var LAv := RectF(LX, LCY - 16, LX + 32, LCY + 16);
  if Assigned(AModel.AvatarBmp) and (AModel.AvatarBmp.Width > 0) then
  begin
    ACanvas.DrawBitmap(AModel.AvatarBmp, RectF(0, 0, AModel.AvatarBmp.Width, AModel.AvatarBmp.Height), LAv, 1, False);
  end
  else
  begin
    ACanvas.FillRound(LAv, 7, TAlphaColor($40FFFFFF));
  end;
  ACanvas.StrokeRound(LAv, 7, CLR_GOLDSOFT, 1.5);
  var LStatX := LAv.Right + 8;
  var LStat := Format('%d승 %d패 · %d%%', [Max(AModel.Wins, 0), Max(AModel.Losses, 0), AModel.WinRate]);
  // 랭킹 자리: 랭킹 시스템 완성 시 이 문자열 뒤에 ' · 랭킹 N위' 이어붙임(현재 미표시)
  ACanvas.DrawLabelLeft(RectF(LStatX, 0, LStatX + 148, BAR_H), LStat, CLR_GOLDSOFT, 12.5);
  LX := LStatX + 150;

  Sep(LX);
  LX := LX + 12;

  // ── 게임레벨·관전 뱃지 ──
  var LLvl := RectF(LX, LCY - 11, LX + 44, LCY + 11);
  ACanvas.StrokeRound(LLvl, 8, CLR_BRASS, 1);
  ACanvas.DrawLabel(LLvl, AModel.LevelText, CLR_GOLDSOFT, 12);
  LX := LLvl.Right + 6;
  if AModel.Spectator then
  begin
    var LSpec := RectF(LX, LCY - 11, LX + 42, LCY + 11);
    ACanvas.FillRound(LSpec, 8, CLR_GOLDSOFT);
    ACanvas.DrawLabel(LSpec, '관전', TAlphaColor($FF241A08), 12);
    LX := LSpec.Right + 6;
  end;

  Sep(LX + 4);
  LX := LX + 16;

  // ── 일시정지·자동 아이콘 버튼 ──
  Result.Pause := RectF(LX, LCY - ICON / 2, LX + ICON, LCY + ICON / 2);
  IconBg(Result.Pause, AModel.InputEnabled and Result.Pause.Contains(AModel.MousePos), False);
  PauseIcon((Result.Pause.Left + Result.Pause.Right) / 2, AModel.Paused);
  LX := Result.Pause.Right + 6;

  if AModel.HasHuman then
  begin
    Result.Auto := RectF(LX, LCY - ICON / 2, LX + ICON, LCY + ICON / 2);
    IconBg(Result.Auto, AModel.InputEnabled and Result.Auto.Contains(AModel.MousePos), AModel.AutoPlay);
    RobotIcon((Result.Auto.Left + Result.Auto.Right) / 2);
  end
  else
  begin
    Result.Auto := TRectF.Empty;
  end;

  // ── 오른쪽: 음소거+볼륨, 속도복귀+속도+배속값 ──
  const VOL_W = 58.0;
  const SPD_W = 58.0;
  const VAL_W = 38.0;
  var LRightW := ICON + 6 + VOL_W + 16 + ICON + 6 + SPD_W + 6 + VAL_W;
  var LRX := LWidth - 12 - LRightW;

  Result.Mute := RectF(LRX, LCY - ICON / 2, LRX + ICON, LCY + ICON / 2);
  IconBg(Result.Mute, AModel.InputEnabled and Result.Mute.Contains(AModel.MousePos), False);
  SpeakerIcon(Result.Mute.Left + 7, AModel.Muted);
  LRX := Result.Mute.Right + 6;

  Result.VolTrack := Slider(LRX, VOL_W, EnsureRange(AModel.Volume, 0, 1), CLR_VOLFILL);
  LRX := LRX + VOL_W + 16;

  Result.SpeedReset := RectF(LRX, LCY - ICON / 2, LRX + ICON, LCY + ICON / 2);
  IconBg(Result.SpeedReset, AModel.InputEnabled and Result.SpeedReset.Contains(AModel.MousePos), False);
  FastForwardIcon((Result.SpeedReset.Left + Result.SpeedReset.Right) / 2);
  LRX := Result.SpeedReset.Right + 6;

  Result.Speed := Slider(LRX, SPD_W, EnsureRange((AModel.GameSpeed - 0.5) / 1.5, 0, 1), CLR_SPDFILL);
  LRX := LRX + SPD_W + 6;

  ACanvas.DrawLabelLeft(RectF(LRX, 0, LRX + VAL_W, BAR_H), Format('%.1f×', [AModel.GameSpeed]), CLR_GOLDSOFT, 11.5);
end;
{$ENDREGION}

end.
