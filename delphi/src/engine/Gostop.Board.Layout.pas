unit Gostop.Board.Layout;

interface

{$REGION 'uses'}
uses
  System.Types,
  System.Math;
{$ENDREGION}

type
  /// <summary>보드 위 좌석의 화면 위치.</summary>
  TSeatPos = (
    spTop,
    spLeft,
    spBottom,
    spRight
  );

const
  // 아바타 카드(자리 정보 패널): 아바타가 상단을 가로로 꽉 채우고 그 아래에 정보가 쌓인다.
  PANEL_W = 112;
  // 아바타 원본이 정사각형(128x128)이라 폭을 꽉 채우면 높이도 PANEL_W가 된다.
  // 거기에 이름·머니·전적·배지가 들어갈 정보 영역을 더한 값이 카드 높이다.
  PANEL_INFO_H = 86;
  PANEL_H = PANEL_W + PANEL_INFO_H;   // 198

  // 사람(하단) 손패 카드 배율. 풀 크기면 먹은패가 위로 밀려 공동영역을 침범하므로 살짝 줄인다.
  // DrawHandList(그리기)와 CapturedFanRender.Spec(먹은패 기준 손패top)이 같은 값을 써야 한다.
  HUMAN_HAND_SCALE = 0.82;

type
  /// <summary>
  ///   보드 좌표 계산(순수 기하). 컨트롤 크기(Width·Height)만으로 좌석 영역·카드 크기·패널 위치를
  ///   결정한다. 렌더링·상태에 의존하지 않아 단독 테스트 가능.
  /// </summary>
  TBoardLayout = record
  public
    /// <summary>카드 한 장 크기(높이=보드의 15%, 화투 비율 600:978).</summary>
    class function CardSize(const AHeight: Single): TSizeF; static;
    // ATopInset: 화면 상단에 예약할 높이(px). 게임 중 상단 컨트롤 바 높이만큼 판 전체를 아래로 눌러
    // 겹치지 않게 한다. Y 좌표를 [ATopInset, AHeight] 범위로 remap한다(X·카드 크기는 불변). 기본 0.
    /// <summary>좌석 영역(항상 4인 구조 고정: 좌/우 세로 기둥, 상/하/중앙은 기둥 사이).</summary>
    class function SeatRegion(const AWidth, AHeight: Single; const APos: TSeatPos; const ATopInset: Single = 0): TRectF; static;
    /// <summary>중앙 영역(바닥패·뒷패).</summary>
    class function CenterRegion(const AWidth, AHeight: Single; const ATopInset: Single = 0): TRectF; static;
    /// <summary>좌석의 정보 패널 rect(크기 고정, 앵커만 자리별로 다름).</summary>
    class function PlayerPanelRect(const AWidth, AHeight: Single; const APos: TSeatPos; const ATopInset: Single = 0): TRectF; static;
    /// <summary>좌석에서 카드가 놓일 공간(정보 패널 제외 영역).</summary>
    class function SeatCardArea(const AWidth, AHeight: Single; const APos: TSeatPos; const ATopInset: Single = 0): TRectF; static;
    /// <summary>딜 애니메이션의 뒷패 위치(중앙 영역 우측).</summary>
    class function DealDeckPoint(const AWidth, AHeight: Single; const ATopInset: Single = 0): TPointF; static;
  end;

  /// <summary>대전 설정의 시트 행(0..3) → 물리 위치 매핑(2/3인 모드용).</summary>
  TSeatRowMap = array [0 .. 3] of TSeatPos;

  /// <summary>
  ///   좌석 매핑 순수 함수(게임 인덱스 ↔ 물리 위치 ↔ 논리 좌석). 보드 상태(인원수·선 위치·좌석맵)를
  ///   전부 파라미터로 받아 계산만 한다 — 렌더·상태 비의존이라 단독 테스트 가능.
  /// </summary>
  TSeatMapping = record
  public
    /// <summary>인원수별 활성 물리 좌석(표시 순: 위/아래 → 좌 → 우).</summary>
    class function ActiveSeats(const APlayerCount: Integer): TArray<TSeatPos>; static;
    /// <summary>물리 위치 → 선(ANextStart) 기준 논리 좌석(0=선). 반시계 진행 기준.</summary>
    class function LogicalSeatOf(const ANextStart: TSeatPos; const APos: TSeatPos): Integer; static;
    /// <summary>말번(선 바로 앞 차례)의 물리 위치 — 진행 사이클에서 선의 한 자리 앞.</summary>
    class function MalbeonPos(const APlayerCount: Integer; const ANextStart: TSeatPos): TSeatPos; static;
    /// <summary>게임 인덱스 → 물리 위치. 2/3인은 시트 행 매핑(ARowPos), 4인은 좌석맵 + 선 기준 반시계.</summary>
    class function PhysicalPos(const APlayerCount: Integer; const ARowPos: TSeatRowMap;
      const ASeatMap: TArray<Integer>; const ANextStart: TSeatPos; const AGameIndex: Integer): TSeatPos; static;
    /// <summary>
    ///   대전 설정의 시트 행 배치. 내 시트(AHumanRow)는 아래, 나머지는 위→좌→우 순으로 배정한다.
    ///   AHumanRow&lt;0(관전)이면 P1→위, P2→좌, P3→아래, P4→우. 인원수 밖 행은 spTop 으로 초기화.
    /// </summary>
    class function RowPositions(const ACount, AHumanRow: Integer): TSeatRowMap; static;
    /// <summary>인원수별 턴 진행 사이클(반시계 진행 순서, 선 뽑기 경합 순서와 동일).</summary>
    class function TurnCycle(const APlayerCount: Integer): TArray<TSeatPos>; static;
  end;

implementation

{$REGION 'TBoardLayout'}
class function TBoardLayout.CardSize(const AHeight: Single): TSizeF;
begin
  var LH := AHeight * 0.15;
  Result := TSizeF.Create(LH * 600 / 978, LH);
end;

class function TBoardLayout.SeatRegion(const AWidth, AHeight: Single; const APos: TSeatPos; const ATopInset: Single): TRectF;
begin
  // 상단 예약분을 뺀 유효 세로 프레임 [ATopInset, AHeight] 안으로 Y 비율을 remap한다
  var LT := ATopInset;
  var LH := AHeight - ATopInset;

  // 항상 4인 구조로 고정: 좌/우 좌석은 세로 전체, 상/하/중앙은 두 기둥 사이(서로 침범 없음)
  case APos of
    spTop:
      begin
        Result := RectF(AWidth * 0.21, LT + LH * 0.006, AWidth * 0.79, LT + LH * 0.245);
      end;
    spBottom:
      begin
        // 하단 중앙 패널 + 손패 + 획득 2행 공간 확보를 위해 위로 확장
        Result := RectF(AWidth * 0.21, LT + LH * 0.50, AWidth * 0.79, LT + LH * 0.994);
      end;
    spLeft:
      begin
        Result := RectF(AWidth * 0.004, LT + LH * 0.02, AWidth * 0.20, LT + LH * 0.994);
      end;
  else
    begin
      Result := RectF(AWidth * 0.80, LT + LH * 0.02, AWidth * 0.996, LT + LH * 0.994);
    end;
  end;
end;

class function TBoardLayout.CenterRegion(const AWidth, AHeight: Single; const ATopInset: Single): TRectF;
begin
  var LT := ATopInset;
  var LH := AHeight - ATopInset;
  // 상/하 구역 사이 정중앙(바닥패·뒷패). 좌우 기둥 안쪽
  Result := RectF(AWidth * 0.21, LT + LH * 0.255, AWidth * 0.79, LT + LH * 0.49);
end;

class function TBoardLayout.PlayerPanelRect(const AWidth, AHeight: Single; const APos: TSeatPos; const ATopInset: Single): TRectF;
begin
  // 아바타 카드는 자리 관계없이 전부 세로형(PANEL_W×PANEL_H). 위치만 자리별로 조정
  var LR := SeatRegion(AWidth, AHeight, APos, ATopInset);
  var LW := Min(Single(PANEL_W), LR.Width - 8);
  var LCx := (LR.Left + LR.Right) / 2;
  case APos of
    spTop:
      begin
        // P1(위): 상단 우측, 카드는 왼쪽
        Result := RectF(LR.Right - 6 - LW, LR.Top + 6, LR.Right - 6, LR.Top + 6 + PANEL_H);
      end;
    spBottom:
      begin
        // P3(아래/사람): 하단 좌측, 카드는 오른쪽 — 하단 컨트롤 바와 겹치지 않게 8px 위로
        Result := RectF(LR.Left + 6, LR.Bottom - 14 - PANEL_H, LR.Left + 6 + LW, LR.Bottom - 14);
      end;
    spLeft:
      begin
        // P2(왼쪽): 좌측 기둥 상단, 카드는 아래
        Result := RectF(LCx - LW / 2, LR.Top + 6, LCx + LW / 2, LR.Top + 6 + PANEL_H);
      end;
  else
    begin
      // P4(오른쪽): 우측 기둥 하단, 카드는 위 — 하단 컨트롤 바와 겹치지 않게 8px 위로
      Result := RectF(LCx - LW / 2, LR.Bottom - 14 - PANEL_H, LCx + LW / 2, LR.Bottom - 14);
    end;
  end;
end;

class function TBoardLayout.SeatCardArea(const AWidth, AHeight: Single; const APos: TSeatPos; const ATopInset: Single): TRectF;
begin
  // 패널이 각 변 중앙으로 이동 → 카드는 패널을 피해 안쪽(중앙 방향) 공간에 배치.
  // 상세 배치는 DrawOpponent/DrawHumanHand가 패널 위치 기준으로 처리하고,
  // 여기서는 사람(하단, 패널 위) 기준 영역만 제공한다.
  var LR := SeatRegion(AWidth, AHeight, APos, ATopInset);
  case APos of
    spBottom:
      begin
        // P3(아래/사람): 패널이 하단 중앙 → 카드 공간은 패널 위
        Result := RectF(LR.Left, LR.Top, LR.Right, LR.Bottom - PANEL_H - 10);
      end;
  else
    begin
      Result := LR;
    end;
  end;
end;

class function TBoardLayout.DealDeckPoint(const AWidth, AHeight: Single; const ATopInset: Single): TPointF;
begin
  var LCen := CenterRegion(AWidth, AHeight, ATopInset);
  Result := PointF(LCen.Right - CardSize(AHeight).Width * 0.7, (LCen.Top + LCen.Bottom) / 2);
end;
{$ENDREGION}

{$REGION 'TSeatMapping'}
class function TSeatMapping.ActiveSeats(const APlayerCount: Integer): TArray<TSeatPos>;
begin
  Result := [spTop, spBottom];
  if APlayerCount >= 3 then
  begin
    Result := Result + [spLeft];
  end;

  if APlayerCount >= 4 then
  begin
    Result := Result + [spRight];
  end;
end;

class function TSeatMapping.LogicalSeatOf(const ANextStart: TSeatPos; const APos: TSeatPos): Integer;
begin
  Result := (Ord(APos) - Ord(ANextStart) + 4) mod 4;
end;

class function TSeatMapping.MalbeonPos(const APlayerCount: Integer; const ANextStart: TSeatPos): TSeatPos;
begin
  var LCycle := TurnCycle(APlayerCount);
  var LSeonIdx := 0;
  for var I := 0 to High(LCycle) do
  begin
    if LCycle[I] = ANextStart then
    begin
      LSeonIdx := I;
      Break;
    end;
  end;

  Result := LCycle[(LSeonIdx - 1 + Length(LCycle)) mod Length(LCycle)];
end;

class function TSeatMapping.PhysicalPos(const APlayerCount: Integer; const ARowPos: TSeatRowMap;
  const ASeatMap: TArray<Integer>; const ANextStart: TSeatPos; const AGameIndex: Integer): TSeatPos;
begin
  // 2/3인: 대전 설정의 시트 행(P1..PN) = 게임 인덱스 → 물리 위치(내 시트=아래)
  if APlayerCount <= 3 then
  begin
    Result := ARowPos[EnsureRange(AGameIndex, 0, 3)];
    Exit;
  end;

  // 4인: 게임 인덱스 → 논리 좌석(ASeatMap) → 선(ANextStart) 기준 반시계 물리 위치
  Result := TSeatPos((Ord(ANextStart) + ASeatMap[AGameIndex]) mod 4);
end;

class function TSeatMapping.RowPositions(const ACount, AHumanRow: Integer): TSeatRowMap;
begin
  for var R := Low(Result) to High(Result) do
  begin
    Result[R] := spTop;
  end;

  if AHumanRow < 0 then
  begin
    // 관전: P1→위, P2→좌, P3→아래, P4→우 (2인은 위/아래)
    case ACount of
      2:
        begin
          Result[0] := spTop;
          Result[1] := spBottom;
        end;
      3:
        begin
          Result[0] := spTop;
          Result[1] := spLeft;
          Result[2] := spBottom;
        end;
    else
      begin
        Result[0] := spTop;
        Result[1] := spLeft;
        Result[2] := spBottom;
        Result[3] := spRight;
      end;
    end;

    Exit;
  end;

  var LOthers: TArray<TSeatPos>;
  case ACount of
    2:
      begin
        LOthers := [spTop];
      end;
    3:
      begin
        LOthers := [spTop, spLeft];
      end;
  else
    begin
      LOthers := [spTop, spLeft, spRight];
    end;
  end;

  Result[AHumanRow] := spBottom;
  var LK := 0;
  for var R := 0 to ACount - 1 do
  begin
    if R <> AHumanRow then
    begin
      Result[R] := LOthers[LK];
      Inc(LK);
    end;
  end;
end;

class function TSeatMapping.TurnCycle(const APlayerCount: Integer): TArray<TSeatPos>;
begin
  case APlayerCount of
    2:
      begin
        Result := [spTop, spBottom];
      end;
    3:
      begin
        Result := [spTop, spLeft, spBottom];
      end;
  else
    begin
      Result := [spTop, spLeft, spBottom, spRight];
    end;
  end;
end;
{$ENDREGION}

end.
