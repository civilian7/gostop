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
    Deaths: Integer;        // 죽은 횟수(4인에서 죽어 빠진 누적, 오링됨과 별개)
    GwangSales: Integer;    // 광판 횟수(내가 광을 판 누적)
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
    Logo: TRectF;        // 로고 전체(→GitHub, 마크+텍스트)
    LogoMark: TRectF;    // 로고 마크 자리(보드가 실제 화투 3장을 그린다)
    Home: TRectF;        // 타이틀로 복귀(현재 게임 중지)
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

  // 색 — 옅은 회색조 바. 바에 직접 얹히는 요소(텍스트·뱃지·슬라이더)는 어두운 톤,
  // 아이콘은 어두운 칩(버튼 배경) 안의 밝은 글리프로 유지해 대비를 확보한다.
  // 딥 그린 글라스 — 펠트와 같은 녹색 계열이지만 조금 더 진한 반투명 유리 밴드. 아래 펠트가 살짝
  // 비친다. 바가 어두우므로 텍스트는 금색, 아이콘은 '어두운 녹색 칩' 안의 크림색 글리프로 둔다.
  CLR_BAR      = TAlphaColor($C81A3628);   // 짙은 포레스트 그린 반투명(alpha ~78% — 펠트 살짝 비침)
  CLR_BRASS    = TAlphaColor($B0C9A24B);   // 하단 경계·뱃지 테두리(금색 놋쇠)
  CLR_SEP      = TAlphaColor($26FFFFFF);   // 구분선(밝은 반투명 — 어두운 바 위)
  CLR_GOLD     = TAlphaColor($FFE6B84E);   // 로고 텍스트(금색)
  CLR_GOLDSOFT = TAlphaColor($FFEBD69E);   // 전적·값·레벨 텍스트(연금색 — 어두운 바에서 가독)
  CLR_LABEL    = TAlphaColor($FFD8E0D0);   // 일반 라벨(크림 그린)
  CLR_ICONBG   = TAlphaColor($33000000);   // 아이콘 칩 배경(어두운 녹색 — 크림 글리프 대비)
  CLR_ICONBGH  = TAlphaColor($4D000000);   // 아이콘 칩 배경(호버)
  CLR_ICONBGOFF = TAlphaColor($14000000);  // 아이콘 칩 배경(비활성)
  CLR_AUTOON   = TAlphaColor($FF3C9A42);   // 자동 켜짐(밝은 녹색 — 녹색 바에서 구분)
  CLR_ICON     = TAlphaColor($FFF4ECD6);   // 칩 안 아이콘(크림색)
  CLR_ICONOFF  = TAlphaColor($FF8A9384);   // 비활성 아이콘(흐린 회녹)
  CLR_ICONHOLE = TAlphaColor($FF14281B);   // 아이콘 내부 홈(로봇 눈·집 문 — 짙은 녹색 점)
  CLR_KNOB     = TAlphaColor($FFF4ECD6);   // 슬라이더 노브(크림색 — 어두운 트랙 대비)
  CLR_TRACK    = TAlphaColor($44FFFFFF);   // 슬라이더 트랙(밝은 반투명 — 어두운 바 위)
  CLR_VOLFILL  = TAlphaColor($FFE6B84E);   // 볼륨 채움(금색)
  CLR_SPDFILL  = TAlphaColor($FF80CBC4);   // 속도 채움(청록)
  CLR_SPECFILL = TAlphaColor($FFCBA258);   // 관전 뱃지 채움(금색 강조)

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

  // 자동 진행 = 로봇 얼굴. ADim=True 면 비활성(흐린 색).
  procedure RobotIcon(const ACx: Single; const ADim: Boolean);
  begin
    var LC := CLR_ICON;
    if ADim then
    begin
      LC := CLR_ICONOFF;
    end;

    ACanvas.FillRound(RectF(ACx - 8, LCY - 4, ACx + 8, LCY + 8), 3, LC);
    // 안테나
    ACanvas.Stroke.Kind := TBrushKind.Solid;
    ACanvas.Stroke.Color := LC;
    ACanvas.Stroke.Thickness := 1.6;
    ACanvas.DrawLine(PointF(ACx, LCY - 4), PointF(ACx, LCY - 8), 1);
    ACanvas.FillEllipse(RectF(ACx - 1.6, LCY - 10.6, ACx + 1.6, LCY - 7.4), 1);
    // 눈(어두운 점)
    ACanvas.Fill.Color := CLR_ICONHOLE;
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

  // 타이틀로 복귀 = 집 아이콘
  procedure HomeIcon(const ACx: Single);
  begin
    ACanvas.Fill.Kind := TBrushKind.Solid;
    ACanvas.Fill.Color := CLR_ICON;
    var LRoof: TPolygon;
    SetLength(LRoof, 3);
    LRoof[0] := PointF(ACx, LCY - 8);
    LRoof[1] := PointF(ACx - 9, LCY + 1);
    LRoof[2] := PointF(ACx + 9, LCY + 1);
    ACanvas.FillPolygon(LRoof, 1);
    ACanvas.FillRect(RectF(ACx - 6, LCY + 1, ACx + 6, LCY + 8), 1, 1, ALL_CORNERS, 1);
    // 문(어두운 점)
    ACanvas.Fill.Color := CLR_ICONHOLE;
    ACanvas.FillRect(RectF(ACx - 2, LCY + 3, ACx + 2, LCY + 8.5), 1, 1, ALL_CORNERS, 1);
    ACanvas.Fill.Color := CLR_ICON;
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
    ACanvas.Fill.Color := CLR_KNOB;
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

  // ── 로고(→GitHub): 마크 자리(화투 3장)는 보드가 실제 카드 이미지로 그린다(타이틀과 동일).
  //    렌더러는 자리(LogoMark)만 예약하고 금박 텍스트를 그린다. ──
  Result.LogoMark := RectF(LX, LCY - 16, LX + 34, LCY + 16);
  var LNameX := LX + 38;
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
  var LStat := Format('%d승 %d패 · %d%% · 죽음 %d · 광판 %d',
    [Max(AModel.Wins, 0), Max(AModel.Losses, 0), AModel.WinRate, Max(AModel.Deaths, 0), Max(AModel.GwangSales, 0)]);
  // 랭킹 자리: 랭킹 시스템 완성 시 이 문자열 뒤에 ' · 랭킹 N위' 이어붙임(현재 미표시)
  ACanvas.DrawLabelLeft(RectF(LStatX, 0, LStatX + 244, BAR_H), LStat, CLR_GOLDSOFT, 12.5);
  LX := LStatX + 246;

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
    ACanvas.FillRound(LSpec, 8, CLR_SPECFILL);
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

  // 자동: 사람이 없는 판(관전)에선 숨기지 않고 비활성으로만 표시(클릭·호버 없음)
  var LAutoRect := RectF(LX, LCY - ICON / 2, LX + ICON, LCY + ICON / 2);
  if AModel.HasHuman then
  begin
    IconBg(LAutoRect, AModel.InputEnabled and LAutoRect.Contains(AModel.MousePos), AModel.AutoPlay);
    RobotIcon((LAutoRect.Left + LAutoRect.Right) / 2, False);
    Result.Auto := LAutoRect;
  end
  else
  begin
    ACanvas.FillRound(LAutoRect, 7, CLR_ICONBGOFF);
    RobotIcon((LAutoRect.Left + LAutoRect.Right) / 2, True);
    Result.Auto := TRectF.Empty;   // 히트 없음 → 클릭 무시
  end;

  LX := LAutoRect.Right + 6;

  // ── 타이틀로 복귀(현재 게임 중지) ──
  Result.Home := RectF(LX, LCY - ICON / 2, LX + ICON, LCY + ICON / 2);
  IconBg(Result.Home, AModel.InputEnabled and Result.Home.Contains(AModel.MousePos), False);
  HomeIcon((Result.Home.Left + Result.Home.Right) / 2);

  // ── 오른쪽: 음소거+볼륨+볼륨%, 속도복귀+속도+배속값 ──
  const VOL_W = 54.0;
  const SPD_W = 54.0;
  const GAP_SV = 14.0;   // 슬라이더 노브(반경 7)와 수치 사이 여백 — 겹침 방지
  const VAL_VOL = 40.0;  // '100%'
  const VAL_SPD = 36.0;  // '2.0×'
  var LRightW := ICON + 6 + VOL_W + GAP_SV + VAL_VOL + 16 + ICON + 6 + SPD_W + GAP_SV + VAL_SPD;
  var LRX := LWidth - 12 - LRightW;

  Result.Mute := RectF(LRX, LCY - ICON / 2, LRX + ICON, LCY + ICON / 2);
  IconBg(Result.Mute, AModel.InputEnabled and Result.Mute.Contains(AModel.MousePos), False);
  SpeakerIcon(Result.Mute.Left + 7, AModel.Muted);
  LRX := Result.Mute.Right + 6;

  Result.VolTrack := Slider(LRX, VOL_W, EnsureRange(AModel.Volume, 0, 1), CLR_VOLFILL);
  LRX := LRX + VOL_W + GAP_SV;
  ACanvas.DrawLabelLeft(RectF(LRX, 0, LRX + VAL_VOL, BAR_H),
    Format('%d%%', [Round(EnsureRange(AModel.Volume, 0, 1) * 100)]), CLR_GOLDSOFT, 11.5);
  LRX := LRX + VAL_VOL + 16;

  Result.SpeedReset := RectF(LRX, LCY - ICON / 2, LRX + ICON, LCY + ICON / 2);
  IconBg(Result.SpeedReset, AModel.InputEnabled and Result.SpeedReset.Contains(AModel.MousePos), False);
  FastForwardIcon((Result.SpeedReset.Left + Result.SpeedReset.Right) / 2);
  LRX := Result.SpeedReset.Right + 6;

  Result.Speed := Slider(LRX, SPD_W, EnsureRange((AModel.GameSpeed - 0.5) / 1.5, 0, 1), CLR_SPDFILL);
  LRX := LRX + SPD_W + GAP_SV;

  ACanvas.DrawLabelLeft(RectF(LRX, 0, LRX + VAL_SPD, BAR_H), Format('%.1f×', [AModel.GameSpeed]), CLR_GOLDSOFT, 11.5);
end;
{$ENDREGION}

end.
