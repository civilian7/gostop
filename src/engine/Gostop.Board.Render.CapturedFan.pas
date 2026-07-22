unit Gostop.Board.Render.CapturedFan;

// 보드에서 빠져나온 "획득 패 부채" 레이아웃/렌더러(캔버스 무관, 게임 상태 비의존). 각 자리의 먹은패를
// 광→열끗→띠→피 순으로 정렬해 촘촘한 부채(가로/세로)로 그리고 그룹별 장수 배지를 얹는다. 게임 상태
// (FGame 등)에 의존하지 않고 카드 리스트·좌석·카드크기·보드크기만 값으로 받는다. 카드 렌더는
// TCardFaceRender, 배지는 TOverlayRender, 좌석 기하는 TBoardLayout 에 위임한다.
//
// 카드 정렬 키(CardSortKey)는 손패 정렬(보드의 SortedIndices)과 획득패 정렬(여기 Sequence)이
// 공유하는 THwatuCard 도메인 순수 함수라 여기 interface 로 노출한다 — 보드가 uses 로 참조한다.

interface

{$REGION 'uses'}
uses
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  FMX.Graphics,
  Gostop.Engine.Cards,
  Gostop.Media.CardImages,
  Gostop.Board.Layout;
{$ENDREGION}

type
  /// <summary>
  ///   한 자리의 획득 패 부채 배치값. 그리기와 좌표 질의가 같은 값을 쓰도록 한 곳에서 계산한다.
  ///   가로형이면 A=왼쪽 X·B=오른쪽 X·C=위쪽 Y, 세로형이면 A=열 중심 X·B=위 Y·C=아래 Y.
  /// </summary>
  TCapturedFanSpec = record
    Vertical: Boolean;    // True=좌/우 자리(회전 부채)
    Scale: Single;        // 카드 크기 배율
    Angle: Single;        // 회전각(세로형만, 90/270)
    A: Single;
    B: Single;
    C: Single;
    AnchorEnd: Boolean;   // 가로=오른쪽 앵커, 세로=아래 앵커
    Reverse: Boolean;     // 그룹 순서 반전(세로형 P4)
    BadgeDir: Integer;    // 장수 배지를 붙일 방향(세로형, +1=오른쪽 -1=왼쪽)
  end;

  /// <summary>획득 패 부채 레이아웃/렌더러(캔버스 무관, 게임 상태 비의존).</summary>
  TCapturedFanRender = record
  public
    /// <summary>획득 더미 그룹별 장수 배지 크기(동그라미라 가로·세로 동일). 카드와 함께 스케일.</summary>
    class function  BadgeSize(const ACardSize: TSizeF): TSizeF; static;
    /// <summary>자리별 획득 부채의 배치 파라미터. 그리기와 좌표 질의가 반드시 같은 값을 쓰도록 여기서만
    /// 계산한다. 좌석 기하는 TBoardLayout(보드 폭·높이 필요)에 위임.</summary>
    class function  Spec(const APos: TSeatPos; const AIsHuman: Boolean; const ACardSize: TSizeF;
      const ABoardW, ABoardH: Single; const ATopInset: Single = 0): TCapturedFanSpec; static;
    /// <summary>획득 패를 광→열끗→띠→피 순으로 정렬한 인덱스 시퀀스(연속 부채용).</summary>
    class function  Sequence(const APile: TList<THwatuCard>; const AGukjinAsPi: Boolean = False): TArray<Integer>; static;
    /// <summary>가로 부채의 배치만 계산(그리기 없음). Result[K]=ASeq[K] 카드의 왼쪽 X.</summary>
    class function  Layout(const APile: TList<THwatuCard>; const AX, ARight, AScale: Single;
      const AAnchorRight, AGukjinAsPi: Boolean; const ACardSize: TSizeF; out ASeq: TArray<Integer>): TArray<Single>; static;
    /// <summary>세로 부채의 배치만 계산(그리기 없음). Result[K]=ASeq[K] 카드의 중심 Y.</summary>
    class function  LayoutV(const APile: TList<THwatuCard>; const ATopY, ABottomY, AScale: Single;
      const AAnchorBottom, AReverse, AGukjinAsPi: Boolean; const ACardSize: TSizeF; out ASeq: TArray<Integer>): TArray<Single>; static;
    /// <summary>획득 패를 하나의 촘촘한 가로 부채로 그린다(광→열끗→띠→피, 마지막 장이 온전히 보임).
    /// [AX..ARight] 폭 안에 들어가도록 겹침 자동 축소, 그룹마다 위쪽에 장수 배지.</summary>
    class procedure Draw(const ACanvas: TCanvas; const AImages: TCardImageCache; const ACardSize: TSizeF;
      const APile: TList<THwatuCard>; const AX, ARight, AY, AScale: Single;
      const AAnchorRight, AGukjinAsPi: Boolean; const ASkipPileIndex: Integer); static;
    /// <summary>세로 방향 촘촘 부채(좌/우 자리용, 90/270 회전). AReverse 면 그룹 순서 반전,
    /// ABadgeDir 로 배지를 카드 열의 어느 쪽에 붙일지 지정. 배지는 회전시키지 않는다.</summary>
    class procedure DrawV(const ACanvas: TCanvas; const AImages: TCardImageCache; const ACardSize: TSizeF;
      const APile: TList<THwatuCard>; const ACX, ATopY, ABottomY, AScale, AAngle: Single;
      const AAnchorBottom, AReverse: Boolean; const ABadgeDir: Integer;
      const AGukjinAsPi: Boolean; const ASkipPileIndex: Integer); static;
  end;

/// <summary>카드 정렬 키: 월(보너스=맨 뒤) → 종류(광·열끗·띠·피·보너스) → 순번.
/// 손패·획득패 정렬이 공유하는 순수 함수.</summary>
function CardSortKey(const ACard: THwatuCard): Integer;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Gostop.Board.Render.Card,
  Gostop.Board.Render.Overlay;
{$ENDREGION}

function CardSortKey(const ACard: THwatuCard): Integer;
begin
  var LMonth := ACard.Month;
  if LMonth <= 0 then
  begin
    LMonth := 13;
  end;

  var LKindRank := 4;
  case ACard.Kind of
    hkBright:
      begin
        LKindRank := 0;
      end;
    hkAnimal:
      begin
        LKindRank := 1;
      end;
    hkRibbon:
      begin
        LKindRank := 2;
      end;
    hkJunk:
      begin
        LKindRank := 3;
      end;
    hkBonus:
      begin
        LKindRank := 4;
      end;
  end;

  Result := LMonth * 100 + LKindRank * 10 + ACard.Ordinal;
end;

// 획득 더미 그룹: 0=광, 1=열끗, 2=띠, 3=피(피+보너스)
// AGukjinAsPi=True 면 (전환권이 남은) 국진을 피 무리로 본다 — 정산에서 쌍피로 해석됐을 때의 표시용.
function CapturedGroup(const ACard: THwatuCard; const AGukjinAsPi: Boolean = False): Integer;
begin
  if AGukjinAsPi and ACard.IsGukjin and (not ACard.GukjinLocked) then
  begin
    Exit(3);
  end;

  case ACard.Kind of
    hkBright:
      begin
        Result := 0;
      end;
    hkAnimal:
      begin
        Result := 1;
      end;
    hkRibbon:
      begin
        Result := 2;
      end;
  else
    begin
      Result := 3;
    end;
  end;
end;

// 배지에 더할 수. 피는 장수가 아니라 피 값(쌍피=2, 3피=3)을 더해야 실제 점수 기준(피 10 = 1점)과 맞는다.
// 광·열끗·띠는 한 장이 곧 한 개다.
function CapturedBadgeValue(const ACard: THwatuCard; const AGukjinAsPi: Boolean): Integer;
begin
  if CapturedGroup(ACard, AGukjinAsPi) = 3 then
  begin
    // 쌍피로 해석된 국진은 JunkValue 가 0이므로 쌍피 값 2로 센다
    if ACard.IsGukjin then
    begin
      Exit(2);
    end;

    Result := Max(ACard.JunkValue, 1);
  end
  else
  begin
    Result := 1;
  end;
end;

{$REGION 'TCapturedFanRender'}
class function TCapturedFanRender.BadgeSize(const ACardSize: TSizeF): TSizeF;
begin
  var LD := EnsureRange(ACardSize.Height * 0.18, 15.0, 30.0);
  Result := TSizeF.Create(LD, LD);
end;

class function TCapturedFanRender.Spec(const APos: TSeatPos; const AIsHuman: Boolean; const ACardSize: TSizeF;
  const ABoardW, ABoardH: Single; const ATopInset: Single): TCapturedFanSpec;
begin
  Result := Default(TCapturedFanSpec);

  var CS := ACardSize;
  var LRegion := TBoardLayout.SeatRegion(ABoardW, ABoardH, APos, ATopInset);
  var LPanel := TBoardLayout.PlayerPanelRect(ABoardW, ABoardH, APos, ATopInset);

  if AIsHuman then
  begin
    // 사람(하단): 패널 오른쪽부터, 손패 위에 얹는다. 상대보다 조금 크게 그린다.
    Result.Scale := 0.72;
    Result.A := LPanel.Right + 14;
    Result.B := LRegion.Right - 6;

    var LHandTop := LRegion.Bottom - CS.Height * HUMAN_HAND_SCALE - 8;
    Result.C := LHandTop - 12 - CS.Height * Result.Scale;
    if Result.C < LRegion.Top + 6 then
    begin
      Result.C := LRegion.Top + 6;
    end;

    Exit;
  end;

  Result.Scale := 0.66;
  case APos of
    spTop, spBottom:
      begin
        var LBackH := CS.Height * 0.5;
        if APos = spTop then
        begin
          Result.A := LRegion.Left + 6;
          Result.B := LPanel.Left - 14;
          Result.AnchorEnd := True;

          // 손패 아래. 먹은패 위에 장수 배지가 얹히므로 그만큼 간격을 더 벌린다
          var LHandY := LRegion.Top + 8;
          Result.C := LHandY + LBackH + 12 + BadgeSize(ACardSize).Height;
        end
        else
        begin
          Result.A := LPanel.Right + 14;
          Result.B := LRegion.Right - 6;

          var LHandY := LRegion.Bottom - LBackH - 8;
          Result.C := LHandY - 10 - CS.Height * Result.Scale;
        end;
      end;
  else
    begin
      Result.Vertical := True;

      var LColW := LRegion.Right - LRegion.Left;
      if APos = spLeft then
      begin
        Result.Angle := 90;
        Result.A := LRegion.Left + LColW * 0.70;
        Result.B := LPanel.Bottom + 14;
        Result.C := LRegion.Bottom - 6;
        Result.BadgeDir := 1;
      end
      else
      begin
        // P4(오른): 패널이 아래 → 아래 앵커 + 그룹 순서 반전(광이 맨 아래), 배지는 왼쪽
        Result.Angle := 270;
        Result.A := LRegion.Left + LColW * 0.30;
        Result.B := LRegion.Top + 6;
        Result.C := LPanel.Top - 14;
        Result.AnchorEnd := True;
        Result.Reverse := True;
        Result.BadgeDir := -1;
      end;
    end;
  end;
end;

class function TCapturedFanRender.Sequence(const APile: TList<THwatuCard>; const AGukjinAsPi: Boolean): TArray<Integer>;
begin
  // 매 프레임(자리당) 호출되는 경로 — 그룹별 임시 리스트 4개와 원소당 배열 재할당(O(n²) append) 대신
  // 단일 패스 + 제자리 삽입정렬로 처리한다(보드의 SortedIndices 와 같은 관용구).
  // 정렬 키를 (그룹, 카드 정렬 키) 합성으로 만들면 그룹별 분류와 그룹 내 정렬이 한 번에 된다.
  var LN := APile.Count;
  SetLength(Result, LN);

  var LKeys: TArray<Integer>;
  SetLength(LKeys, LN);
  for var I := 0 to LN - 1 do
  begin
    Result[I] := I;
    // CardSortKey 최댓값(13*100+4*10+순번)은 10000 미만 — 그룹을 상위 자리에 두면 그룹 우선 정렬
    LKeys[I] := CapturedGroup(APile[I], AGukjinAsPi) * 10000 + CardSortKey(APile[I]);
  end;

  for var I := 1 to LN - 1 do
  begin
    var LIdx := Result[I];
    var LKey := LKeys[LIdx];
    var J := I - 1;
    while (J >= 0) and (LKeys[Result[J]] > LKey) do
    begin
      Result[J + 1] := Result[J];
      Dec(J);
    end;

    Result[J + 1] := LIdx;
  end;
end;

class function TCapturedFanRender.Layout(const APile: TList<THwatuCard>; const AX, ARight, AScale: Single;
  const AAnchorRight, AGukjinAsPi: Boolean; const ACardSize: TSizeF; out ASeq: TArray<Integer>): TArray<Single>;
begin
  ASeq := Sequence(APile, AGukjinAsPi);
  Result := nil;

  var LN := Length(ASeq);
  if LN = 0 then
  begin
    Exit;
  end;

  var LW := ACardSize.Width * AScale;

  // 그룹(광/열끗/띠/피) 경계 수 — 그룹 사이에 간격을 줘 묶여 보이게
  var LBounds := 0;
  for var K := 1 to LN - 1 do
  begin
    if CapturedGroup(APile[ASeq[K]], AGukjinAsPi) <> CapturedGroup(APile[ASeq[K - 1]], AGukjinAsPi) then
    begin
      Inc(LBounds);
    end;
  end;

  // 그룹 사이 간격은 카드폭보다 커야 실제 빈 공간이 생긴다(스텝+간격 > 카드폭)
  var LGap := LW * 1.15;     // 그룹 사이 간격
  var LStep := LW * 0.3;     // 그룹 내 겹침
  var LAvail := ARight - AX;
  if LN > 1 then
  begin
    // 폭 초과 시 간격→겹침 순으로 축소(간격은 최소 0.8×카드폭 유지해 구분 보존)
    if LW + (LN - 1) * LStep + LBounds * LGap > LAvail then
    begin
      var LForSteps := LAvail - LW - LBounds * LGap;
      if LForSteps < (LN - 1) * 2 then
      begin
        LGap := LW * 0.8;
        LForSteps := LAvail - LW - LBounds * LGap;
      end;

      LStep := LForSteps / (LN - 1);
      if LStep < 2 then
      begin
        LStep := 2;
      end;
    end;
  end;

  // 오른쪽 앵커면 패널 쪽(오른쪽)에 붙도록 실제 폭만큼 시작점 이동
  var LX := AX;
  if AAnchorRight then
  begin
    LX := ARight - (LW + (LN - 1) * LStep + LBounds * LGap);
    if LX < AX then
    begin
      LX := AX;
    end;
  end;

  SetLength(Result, LN);
  for var K := 0 to LN - 1 do
  begin
    if (K > 0) and (CapturedGroup(APile[ASeq[K]], AGukjinAsPi) <> CapturedGroup(APile[ASeq[K - 1]], AGukjinAsPi)) then
    begin
      LX := LX + LGap;
    end;

    Result[K] := LX;
    LX := LX + LStep;
  end;
end;

class procedure TCapturedFanRender.Draw(const ACanvas: TCanvas; const AImages: TCardImageCache; const ACardSize: TSizeF;
  const APile: TList<THwatuCard>; const AX, ARight, AY, AScale: Single;
  const AAnchorRight, AGukjinAsPi: Boolean; const ASkipPileIndex: Integer);
begin
  if APile.Count = 0 then
  begin
    Exit;
  end;

  var LSeq: TArray<Integer>;
  var LXs := Layout(APile, AX, ARight, AScale, AAnchorRight, AGukjinAsPi, ACardSize, LSeq);
  var LN := Length(LSeq);
  var LW := ACardSize.Width * AScale;
  var LH := ACardSize.Height * AScale;

  // 그룹별 좌우 끝과 장수를 모아 두었다가, 카드를 다 그린 뒤 배지를 얹는다
  var LGCount: TArray<Integer>;
  var LGLeft: TArray<Single>;
  var LGRight: TArray<Single>;
  SetLength(LGCount, 4);
  SetLength(LGLeft, 4);
  SetLength(LGRight, 4);

  for var K := 0 to LN - 1 do
  begin
    var LX := LXs[K];
    var LG := CapturedGroup(APile[LSeq[K]], AGukjinAsPi);
    if LGCount[LG] = 0 then
    begin
      LGLeft[LG] := LX;
    end;

    Inc(LGCount[LG], CapturedBadgeValue(APile[LSeq[K]], AGukjinAsPi));
    LGRight[LG] := LX + LW;

    // 이동 연출 중인 카드는 더미에서 빼고 날아가는 쪽에서 그린다(자리는 이미 비워져 있다)
    if LSeq[K] <> ASkipPileIndex then
    begin
      TCardFaceRender.Front(ACanvas, RectF(LX, AY, LX + LW, AY + LH), AImages, APile[LSeq[K]].AssetId);
    end;
  end;

  var LBadgeH := BadgeSize(ACardSize).Height;
  for var G := 0 to 3 do
  begin
    if LGCount[G] > 0 then
    begin
      TOverlayRender.CapturedCount(ACanvas, (LGLeft[G] + LGRight[G]) / 2, AY - LBadgeH / 2 - 2, LGCount[G],
        BadgeSize(ACardSize));
    end;
  end;
end;

class function TCapturedFanRender.LayoutV(const APile: TList<THwatuCard>; const ATopY, ABottomY, AScale: Single;
  const AAnchorBottom, AReverse, AGukjinAsPi: Boolean; const ACardSize: TSizeF; out ASeq: TArray<Integer>): TArray<Single>;
begin
  ASeq := Sequence(APile, AGukjinAsPi);
  Result := nil;

  if AReverse then
  begin
    for var Lo := 0 to (Length(ASeq) div 2) - 1 do
    begin
      var LHi := High(ASeq) - Lo;
      var LTmp := ASeq[Lo];
      ASeq[Lo] := ASeq[LHi];
      ASeq[LHi] := LTmp;
    end;
  end;

  var LN := Length(ASeq);
  if LN = 0 then
  begin
    Exit;
  end;

  // 회전 시 세로로 쌓이는 시각 높이는 카드 폭(LW)
  var LW := ACardSize.Width * AScale;

  // 그룹(광/열끗/띠/피) 경계 수 — 그룹 사이 간격으로 묶여 보이게
  var LBounds := 0;
  for var K := 1 to LN - 1 do
  begin
    if CapturedGroup(APile[ASeq[K]], AGukjinAsPi) <> CapturedGroup(APile[ASeq[K - 1]], AGukjinAsPi) then
    begin
      Inc(LBounds);
    end;
  end;

  var LGap := LW * 1.15;   // 그룹 사이 간격
  var LStep := LW * 0.3;
  var LAvail := ABottomY - ATopY;
  if LN > 1 then
  begin
    if LW + (LN - 1) * LStep + LBounds * LGap > LAvail then
    begin
      var LForSteps := LAvail - LW - LBounds * LGap;
      if LForSteps < (LN - 1) * 2 then
      begin
        LGap := LW * 0.8;
        LForSteps := LAvail - LW - LBounds * LGap;
      end;

      LStep := LForSteps / (LN - 1);
      if LStep < 2 then
      begin
        LStep := 2;
      end;
    end;
  end;

  // 아래 앵커면 패널 쪽(아래)에 붙도록 실제 높이만큼 시작점 이동
  var LY := ATopY + LW / 2;
  if AAnchorBottom then
  begin
    LY := ABottomY - (LW + (LN - 1) * LStep + LBounds * LGap) + LW / 2;
    if LY < ATopY + LW / 2 then
    begin
      LY := ATopY + LW / 2;
    end;
  end;

  SetLength(Result, LN);
  for var K := 0 to LN - 1 do
  begin
    if (K > 0) and (CapturedGroup(APile[ASeq[K]], AGukjinAsPi) <> CapturedGroup(APile[ASeq[K - 1]], AGukjinAsPi)) then
    begin
      LY := LY + LGap;
    end;

    Result[K] := LY;
    LY := LY + LStep;
  end;
end;

class procedure TCapturedFanRender.DrawV(const ACanvas: TCanvas; const AImages: TCardImageCache; const ACardSize: TSizeF;
  const APile: TList<THwatuCard>; const ACX, ATopY, ABottomY, AScale, AAngle: Single;
  const AAnchorBottom, AReverse: Boolean; const ABadgeDir: Integer;
  const AGukjinAsPi: Boolean; const ASkipPileIndex: Integer);
begin
  if APile.Count = 0 then
  begin
    Exit;
  end;

  var LSeq: TArray<Integer>;
  var LYs := LayoutV(APile, ATopY, ABottomY, AScale, AAnchorBottom, AReverse, AGukjinAsPi, ACardSize, LSeq);
  var LN := Length(LSeq);
  var LW := ACardSize.Width * AScale;
  var LH := ACardSize.Height * AScale;

  // 그리기는 아래에서 위로(역순). 순서대로 그리면 나중에 그린 아래쪽 패가 위쪽 패를 덮어,
  // 위쪽 패가 아래로 들어간 것처럼 보인다.
  for var K := LN - 1 downto 0 do
  begin
    // 이동 연출 중인 카드는 더미에서 빼고 날아가는 쪽에서 그린다
    if LSeq[K] <> ASkipPileIndex then
    begin
      TCardFaceRender.FrontRotated(ACanvas, ACX, LYs[K], LW, LH, AAngle, AImages, APile[LSeq[K]].AssetId);
    end;
  end;

  // 그룹별 장수 배지 — 카드 열 옆(손패 반대쪽)에 그룹 중앙 높이로 붙인다.
  // 배지는 회전시키지 않는다(어느 자리든 똑바로 읽혀야 하므로).
  var LGCount: TArray<Integer>;
  var LGTop: TArray<Single>;
  var LGBottom: TArray<Single>;
  SetLength(LGCount, 4);
  SetLength(LGTop, 4);
  SetLength(LGBottom, 4);

  for var K := 0 to LN - 1 do
  begin
    var LG := CapturedGroup(APile[LSeq[K]], AGukjinAsPi);
    if LGCount[LG] = 0 then
    begin
      LGTop[LG] := LYs[K];
    end;

    Inc(LGCount[LG], CapturedBadgeValue(APile[LSeq[K]], AGukjinAsPi));
    LGBottom[LG] := LYs[K];
  end;

  var LBadgeX := ACX + ABadgeDir * (LH / 2 + BadgeSize(ACardSize).Width / 2 + 2);
  for var G := 0 to 3 do
  begin
    if LGCount[G] > 0 then
    begin
      TOverlayRender.CapturedCount(ACanvas, LBadgeX, (LGTop[G] + LGBottom[G]) / 2, LGCount[G], BadgeSize(ACardSize));
    end;
  end;
end;
{$ENDREGION}

end.
