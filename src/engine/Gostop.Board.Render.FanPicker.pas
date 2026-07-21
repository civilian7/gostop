unit Gostop.Board.Render.FanPicker;

// 보드에서 빠져나온 "부채꼴 뒷패 선택" 오버레이 렌더러(캔버스 무관). 기리(딜 전 말번 커팅)와
// 보너스 뽑기는 좌측 아바타 + 우측 부채꼴 뒷패라는 동일 레이아웃을 공유하므로, 레이아웃 계산과
// 렌더를 여기로 모은다. 게임 상태·애니 타이머·커팅/비행 로직은 보드가 소유하고, 이 유닛은 보드가
// 값으로 뽑아 넘긴 모델(TFanPickerModel)과 지오메트리만 받아 그린다. 카드 렌더는 TCardFaceRender에
// 위임(뒷면 전용). 카드 클릭 판정 rect 와 퉁 버튼 rect 는 out 으로 돌려준다(보드가 히트테스트).

interface

{$REGION 'uses'}
uses
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  FMX.Graphics,
  Gostop.Media.CardImages;
{$ENDREGION}

type
  /// <summary>부채꼴 카드 오버레이의 레이아웃 수치(카드 크기·간격·부채 각도·아바타 열 폭 등).
  /// 덱 옵션·카드 크기·보드 폭에서 계산되며, 패널 폭(PanelW)도 여기서 나온다.</summary>
  TFanGeometry = record
    PanelW: Single;
    CardW: Single;
    CardH: Single;
    Step: Single;
    HalfSpread: Single;
    ArcDrop: Single;
    AvColW: Single;
    TopPad: Single;
  end;

  /// <summary>부채꼴 뒷패 오버레이 렌더 모델. 기리/보너스 공통 필드 + 각 변형(기리 모으기·가르기·퉁 /
  /// 보너스 비행) 전용 필드를 함께 담는다. IsGiri 로 두 변형을 가른다.</summary>
  TFanPickerModel = record
    AvatarBmp: TBitmap;    // 좌측 아바타(보드 소유 — 참조만)
    AvatarName: string;    // 아바타 아래 닉네임
    CardCount: Integer;    // 부채꼴 카드 장수
    HoverIndex: Integer;   // 호버 카드(-1=없음)

    IsGiri: Boolean;       // true=기리, false=보너스 뽑기

    // 기리 전용: 결정 후 카드가 모여드는(Closing)/좌우로 갈랐다 합쳐지는(Splitting) 연출
    Closing: Boolean;
    CloseT: Single;
    Splitting: Boolean;
    SplitT: Single;
    PendingCut: Integer;   // >=0 컷 인덱스, -1=퉁
    ClosePt: TPointF;      // 카드들이 모여드는 목표점

    // 보너스 전용: 집은 카드가 자리로 날아가는 비행
    Flying: Boolean;
    FlyT: Single;
    FlyIndex: Integer;     // 비행 중인 카드(부채에서 빈자리로 둠)
    FlyFrom: TPointF;
    FlyTo: TPointF;
  end;

  /// <summary>부채꼴 뒷패 선택 오버레이 렌더러(캔버스 무관, 게임 상태 비의존).</summary>
  TFanPickerRender = record
  public
    /// <summary>덱 옵션의 참조 장수·카드 크기·보드 폭으로 오버레이 레이아웃 수치를 계산한다.</summary>
    class function  Geometry(const ACardSize: TSizeF; const ABoardWidth: Single;
      const ARefCardCount: Integer): TFanGeometry; static;
    /// <summary>부채꼴 오버레이 본문을 그린다(아바타·부채 카드·퉁 버튼/비행). 카드 클릭 판정 rect 를
    /// AHitRects 에 채우고(clear 후), 퉁 버튼 rect 를 ATungRect 로 돌려준다(기리·표시 중일 때만 유효,
    /// 그 외에는 빈 rect).</summary>
    class procedure Draw(const ACanvas: TCanvas; const AImages: TCardImageCache; const ABackColor: string;
      const APanel: TRectF; const AGeom: TFanGeometry; const AModel: TFanPickerModel;
      const AHitRects: TList<TRectF>; out ATungRect: TRectF); static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Gostop.Draw.Canvas,
  Gostop.Board.Render.Card;
{$ENDREGION}

{$REGION 'TFanPickerRender'}
class function TFanPickerRender.Geometry(const ACardSize: TSizeF; const ABoardWidth: Single;
  const ARefCardCount: Integer): TFanGeometry;
begin
  Result.CardW := ACardSize.Width * 1.0;
  Result.CardH := ACardSize.Height * 1.0;
  Result.AvColW := Max(130.0, 150.0);
  Result.TopPad := 54.0;

  var LMaxPanelW := ABoardWidth * 0.62;
  // 부채꼴 실폭 = Step*(N-1) + 카드폭(양끝 반폭)이므로, 간격 상한 계산 시 카드폭만큼 미리 빼 둬야
  // 실제 패널 폭이 LMaxPanelW를 넘지 않는다.
  var LFanAvailW := LMaxPanelW - Result.AvColW - 24 - 20 - 24 - 24 - Result.CardW;

  Result.Step := Result.CardW * 0.55;
  if ARefCardCount > 1 then
  begin
    var LMaxStep := LFanAvailW / (ARefCardCount - 1);
    if LMaxStep < Result.Step then
    begin
      Result.Step := LMaxStep;
    end;
  end;

  if Result.Step < 6 then
  begin
    Result.Step := 6;
  end;

  Result.HalfSpread := Min(14.0, 1.6 * (ARefCardCount - 1));
  Result.ArcDrop := Result.CardH * 0.18;

  var LRefTotalW := Result.Step * (ARefCardCount - 1) + Result.CardW;
  Result.PanelW := Result.AvColW + 24 + 20 + LRefTotalW + 48;
end;

class procedure TFanPickerRender.Draw(const ACanvas: TCanvas; const AImages: TCardImageCache; const ABackColor: string;
  const APanel: TRectF; const AGeom: TFanGeometry; const AModel: TFanPickerModel;
  const AHitRects: TList<TRectF>; out ATungRect: TRectF);
begin
  ATungRect := RectF(0, 0, 0, 0);

  var LBodyTop := APanel.Top + AGeom.TopPad;

  // 좌측: 말번/현재차례 아바타 + 아래에 닉네임
  var LAvSz := 130.0;
  var LAvCx := APanel.Left + 24 + AGeom.AvColW / 2;
  var LAvR := RectF(LAvCx - LAvSz / 2, LBodyTop, LAvCx + LAvSz / 2, LBodyTop + LAvSz);
  if Assigned(AModel.AvatarBmp) then
  begin
    ACanvas.DrawBitmap(AModel.AvatarBmp, RectF(0, 0, AModel.AvatarBmp.Width, AModel.AvatarBmp.Height), LAvR, 1, False);
  end;

  ACanvas.DrawLabel(RectF(LAvCx - AGeom.AvColW / 2, LAvR.Bottom + 8, LAvCx + AGeom.AvColW / 2, LAvR.Bottom + 34),
    AModel.AvatarName, TAlphaColors.Gold, 18);

  // 우측: 뒷패를 부채꼴로 펼침. 남는 카드 영역 안에서 가운데 정렬(장수가 적어도 카드 크기는 고정)
  AHitRects.Clear;
  var LCardAreaL := APanel.Left + 24 + AGeom.AvColW + 20;
  var LCardAreaR := APanel.Right - 24;
  var LN := AModel.CardCount;
  var LTotalW := AGeom.Step * (LN - 1) + AGeom.CardW;
  var LMidX := (LCardAreaL + LCardAreaR) / 2;
  var LStartX := LMidX - LTotalW / 2 + AGeom.CardW / 2;
  var LHoverRaise := AGeom.CardH * 0.22;   // 호버 시 위로 솟는 양
  var LRowY := LBodyTop + LHoverRaise + AGeom.CardH / 2;

  // 기리 컷일 때 카드들이 좌/우로 모여드는 지점(선택 카드 기준 앞은 왼쪽, 뒤는 오른쪽).
  // 컷 위치가 카드열 끝 쪽으로 치우쳐도 카드 영역을 벗어나지 않도록 clamp.
  var LSideOffset := Max(AGeom.CardW * 1.8, 110.0);
  var LGatherMinX := LCardAreaL + AGeom.CardW / 2;
  var LGatherMaxX := LCardAreaR - AGeom.CardW / 2;
  var LLeftPt := PointF(EnsureRange(AModel.ClosePt.X - LSideOffset, LGatherMinX, LGatherMaxX), AModel.ClosePt.Y);
  var LRightPt := PointF(EnsureRange(AModel.ClosePt.X + LSideOffset, LGatherMinX, LGatherMaxX), AModel.ClosePt.Y);
  var LIsCut := AModel.PendingCut >= 0;

  var LGatherEase: Single := 0;
  if AModel.Closing then
  begin
    LGatherEase := 1 - (1 - AModel.CloseT) * (1 - AModel.CloseT) * (1 - AModel.CloseT);
  end;

  var LMergeEase: Single := 0;
  if AModel.Splitting then
  begin
    LMergeEase := 1 - (1 - AModel.SplitT) * (1 - AModel.SplitT) * (1 - AModel.SplitT);
  end;

  for var I := 0 to LN - 1 do
  begin
    var LCX := LStartX + I * AGeom.Step;
    var LT: Single := 0;
    if LN > 1 then
    begin
      LT := (I / (LN - 1)) * 2 - 1;   // -1..1
    end;

    var LAngle := LT * AGeom.HalfSpread;
    var LCY := LRowY + Sqr(LT) * AGeom.ArcDrop;

    // 클릭·호버 판정 rect 는 원래(솟아오르기 전) 위치로 고정 — 판정이 흔들리지 않도록.
    // 기리는 결정 연출 중엔 판정을 멈춘다(보너스는 항상 판정).
    if AModel.IsGiri then
    begin
      if (not AModel.Closing) and (not AModel.Splitting) then
      begin
        AHitRects.Add(RectF(LCX - AGeom.CardW / 2, LCY - AGeom.CardH / 2, LCX + AGeom.CardW / 2, LCY + AGeom.CardH / 2));
      end;
    end
    else
    begin
      AHitRects.Add(RectF(LCX - AGeom.CardW / 2, LCY - AGeom.CardH / 2, LCX + AGeom.CardW / 2, LCY + AGeom.CardH / 2));
    end;

    // 보너스: 비행 중인 카드 자리는 비워 둔다
    if (not AModel.IsGiri) and AModel.Flying and (I = AModel.FlyIndex) then
    begin
      Continue;
    end;

    var LDrawY := LCY;
    if I = AModel.HoverIndex then
    begin
      LDrawY := LDrawY - LHoverRaise;
    end;

    var LDrawX := LCX;
    var LDrawW := AGeom.CardW;
    var LDrawH := AGeom.CardH;
    var LDrawAngle := LAngle;

    if AModel.IsGiri and AModel.Splitting then
    begin
      // 2단계(컷 전용): 좌/우로 모였던 자리에서 가운데(선택 지점)로 다시 모여 합쳐짐
      var LFrom: TPointF;
      if I < AModel.PendingCut then
      begin
        LFrom := LLeftPt;
      end
      else
      begin
        LFrom := LRightPt;
      end;

      LDrawX := LFrom.X + (AModel.ClosePt.X - LFrom.X) * LMergeEase;
      LDrawY := LFrom.Y + (AModel.ClosePt.Y - LFrom.Y) * LMergeEase;
      LDrawW := AGeom.CardW * 0.7;
      LDrawH := AGeom.CardH * 0.7;
      LDrawAngle := 0;
    end
    else
    if AModel.IsGiri and AModel.Closing then
    begin
      // 1단계: 컷이면 선택 카드 기준 앞쪽은 왼쪽, 뒤쪽은 오른쪽으로 모임.
      // 퉁이면(선택 지점=퉁 버튼) 그대로 한 점으로 모임.
      var LTo := AModel.ClosePt;
      if LIsCut then
      begin
        if I < AModel.PendingCut then
        begin
          LTo := LLeftPt;
        end
        else
        begin
          LTo := LRightPt;
        end;
      end;

      LDrawX := LCX + (LTo.X - LCX) * LGatherEase;
      LDrawY := LDrawY + (LTo.Y - LDrawY) * LGatherEase;
      LDrawW := AGeom.CardW * (1 - 0.3 * LGatherEase);
      LDrawH := AGeom.CardH * (1 - 0.3 * LGatherEase);
      LDrawAngle := LAngle * (1 - LGatherEase);
    end;

    TCardFaceRender.BackRotated(ACanvas, LDrawX, LDrawY, LDrawW, LDrawH, LDrawAngle, AImages, ABackColor);
  end;

  // 기리 퉁 버튼(연출 진행 중엔 더 이상 누를 수 없으므로 숨김)
  if AModel.IsGiri and (not AModel.Closing) and (not AModel.Splitting) then
  begin
    var LBtnH := 46.0;
    var LBtnY := LBodyTop + LHoverRaise + AGeom.CardH + AGeom.ArcDrop + 20;
    ATungRect := RectF(LMidX - 80, LBtnY, LMidX + 80, LBtnY + LBtnH);
    ACanvas.FillRound(ATungRect, 10, $FF8D6E30);
    ACanvas.StrokeRound(ATungRect, 10, $80FFFFFF, 1);
    ACanvas.DrawLabel(ATungRect, '퉁~ (그대로)', TAlphaColors.White, 18);
  end;

  // 보너스: 집은 카드 비행(ease-out)
  if (not AModel.IsGiri) and AModel.Flying then
  begin
    var LE := 1 - Sqr(1 - AModel.FlyT);
    var LX := AModel.FlyFrom.X + (AModel.FlyTo.X - AModel.FlyFrom.X) * LE;
    var LY := AModel.FlyFrom.Y + (AModel.FlyTo.Y - AModel.FlyFrom.Y) * LE;
    TCardFaceRender.Back(ACanvas, RectF(LX - AGeom.CardW / 2, LY - AGeom.CardH / 2,
      LX + AGeom.CardW / 2, LY + AGeom.CardH / 2), AImages, ABackColor);
  end;
end;
{$ENDREGION}

end.
