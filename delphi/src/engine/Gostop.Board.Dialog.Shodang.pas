unit Gostop.Board.Dialog.Shodang;

// 쇼당(AI가 쇼당을 걸어 사람에게 수락/거절을 묻는) 다이얼로그. TGostopDialog 분리의 세 번째 사례이자
// "게임 카드를 그리는" 첫 다이얼로그 — 공개 위협 패를 캔버스 무관 렌더러(TCardFaceRender)로 자기
// Canvas 에 그린다(이미지 캐시는 보드 소유를 참조만). 결과(받기/거절)는 콜백으로 반환하고, 표시/숨김은
// 보드가 게임 상태(FShodangPending)를 설정/응답 두 지점에서 토글한다.

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  FMX.Types,
  FMX.Graphics,
  Gostop.Board.Dialog,
  Gostop.Media.CardImages;
{$ENDREGION}

type
  /// <summary>AI 쇼당 → 사람 수락/거절 다이얼로그(공개 위협 패 + [받기]/[거절]). 결과는 OnRespond 콜백.
  /// 재생(관전)에선 버튼 없이 잠깐 보여준 뒤 자동 결정(PresentAuto) — 고/스톱의 AI 고민 모드와 동일.</summary>
  TShodangDialog = class(TGostopDialog)
  strict private
    FCards: TArray<string>;      // 공개 위협 패(AssetId)
    FCardW: Single;              // 원본 카드 폭(표시 시 0.7배)
    FCardH: Single;
    FImages: TCardImageCache;    // 카드 이미지 캐시(보드 소유 — 참조만)
    FOnRespond: TProc<Boolean>;  // 결과 콜백(True=받기, False=거절)
    FBtnYes: TDialogButton;
    FBtnNo: TDialogButton;

    FAvatar: TBitmap;            // 호출자 고민 아바타(보드 소유 — 참조만)
    FPhase: Single;              // 아바타 흔들림 위상
    FAiMode: Boolean;            // True면 버튼 없이 잠깐 보여준 뒤 자동 결정(재생/관전)
    FTimer: TTimer;              // 흔들림(~60fps) + 자동 결정 대기 계측
    FPonderMs: Single;
    FElapsedMs: Single;
    FOnAuto: TProc;              // 대기 종료 콜백(보드가 실제 쇼당을 자동 해결)
    procedure TimerTick(Sender: TObject);
  strict protected
    procedure BuildButtons; override;
    procedure DrawContent(const ACanvas: TCanvas; const APanel: TRectF); override;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>공개 패·아바타·콜백을 세팅하고 다이얼로그를 띄운다(사람 응답용, 버튼 표시).</summary>
    procedure Present(const ACallerName: string; const ACards: TArray<string>;
      const ACardW, ACardH: Single; const AImages: TCardImageCache; const AAvatar: TBitmap; const AOnRespond: TProc<Boolean>);
    /// <summary>버튼 없이 APonderMs 동안(제목·아바타 지정) 보여준 뒤 AOnDone 을 호출(재생 자동 결정용).</summary>
    procedure PresentAuto(const ATitle: string; const ACards: TArray<string>;
      const ACardW, ACardH: Single; const AImages: TCardImageCache; const AAvatar: TBitmap;
      const APonderMs: Single; const AOnDone: TProc);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Math.Vectors,
  System.UITypes,
  Gostop.Draw.Canvas,
  Gostop.Board.Render.Card,
  Gostop.Board.Render.Widgets;
{$ENDREGION}

{$REGION 'TShodangDialog'}
constructor TShodangDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 16;   // ~60fps(아바타 흔들림 + 자동 결정 계측)
  FTimer.Enabled := False;
  FTimer.OnTimer := TimerTick;
end;

procedure TShodangDialog.Present(const ACallerName: string; const ACards: TArray<string>;
  const ACardW, ACardH: Single; const AImages: TCardImageCache; const AAvatar: TBitmap; const AOnRespond: TProc<Boolean>);
begin
  FAiMode := False;
  SetupDialog(Format('%s 쇼당! — 받으시겠습니까?', [ACallerName]), Max(Width * 0.4, 420.0), 356.0);
  FCards := ACards;
  FCardW := ACardW;
  FCardH := ACardH;
  FImages := AImages;
  FAvatar := AAvatar;
  FPhase := 0;
  FOnRespond := AOnRespond;
  FTimer.Enabled := True;   // 흔들림(고민)만, 자동 결정은 없음
  Popup;
end;

procedure TShodangDialog.PresentAuto(const ATitle: string; const ACards: TArray<string>;
  const ACardW, ACardH: Single; const AImages: TCardImageCache; const AAvatar: TBitmap;
  const APonderMs: Single; const AOnDone: TProc);
begin
  FAiMode := True;
  SetupDialog(ATitle, Max(Width * 0.4, 420.0), 356.0);
  FCards := ACards;
  FCardW := ACardW;
  FCardH := ACardH;
  FImages := AImages;
  FAvatar := AAvatar;
  FPhase := 0;
  FOnAuto := AOnDone;
  FPonderMs := APonderMs;
  FElapsedMs := 0;
  FTimer.Enabled := True;
  Popup;
end;

procedure TShodangDialog.TimerTick(Sender: TObject);
begin
  if not Visible then
  begin
    FTimer.Enabled := False;
    Exit;
  end;

  FPhase := FPhase + 0.13;   // 아바타 흔들흔들(고민)

  if FAiMode then
  begin
    FElapsedMs := FElapsedMs + FTimer.Interval;
    if FElapsedMs >= FPonderMs then
    begin
      FTimer.Enabled := False;
      if Assigned(FOnAuto) then
      begin
        FOnAuto();   // 보드가 실제 쇼당을 자동 해결하고 닫는다
      end;

      Exit;
    end;
  end;

  Repaint;
end;

procedure TShodangDialog.BuildButtons;
begin
  // 자동(재생) 모드에서는 버튼을 만들지 않는다 — 사람이 대신 누르지 못하게, 잠깐 보여준 뒤 자동 결정만
  if FAiMode then
  begin
    Exit;
  end;

  FBtnYes := AddButton('받기', dbkPrimary,
    procedure
    begin
      if Assigned(FOnRespond) then
      begin
        FOnRespond(True);
      end;
    end);

  FBtnNo := AddButton('거절', dbkDanger,
    procedure
    begin
      if Assigned(FOnRespond) then
      begin
        FOnRespond(False);
      end;
    end);
end;

procedure TShodangDialog.DrawContent(const ACanvas: TCanvas; const APanel: TRectF);
begin
  var LCX := (APanel.Left + APanel.Right) / 2;

  // 고민 아바타(제목 아래) — 응답을 기다리는 동안 좌우로 살짝 흔들흔들(중심 기준 회전), go/스톱과 동일
  var LAvSz := 84.0;
  var LAvR := RectF(LCX - LAvSz / 2, APanel.Top + 66, LCX + LAvSz / 2, APanel.Top + 66 + LAvSz);
  var LAvCx := (LAvR.Left + LAvR.Right) / 2;
  var LAvCy := (LAvR.Top + LAvR.Bottom) / 2;
  var LAngle := Sin(FPhase) * 5.0;

  var LSaved := ACanvas.Matrix;
  var LRot := TMatrix.CreateTranslation(-LAvCx, -LAvCy) * TMatrix.CreateRotation(DegToRad(LAngle)) *
    TMatrix.CreateTranslation(LAvCx, LAvCy);
  ACanvas.SetMatrix(LRot * LSaved);
  try
    if Assigned(FAvatar) and (FAvatar.Width > 0) then
    begin
      ACanvas.DrawBitmap(FAvatar, RectF(0, 0, FAvatar.Width, FAvatar.Height), LAvR, 1, False);
    end
    else
    begin
      ACanvas.FillRound(LAvR, 12, TAlphaColor($40FFFFFF));
    end;

    ACanvas.StrokeRound(LAvR, 12, TAlphaColor($FFE6B84E), 2);
  finally
    ACanvas.SetMatrix(LSaved);
  end;

  // 공개 위협 패(아바타 아래, 가로로 겹쳐 나열, 원본 카드 크기의 0.7배)
  var LCW := FCardW * 0.7;
  var LCH := FCardH * 0.7;
  var LN := Length(FCards);
  if LN > 0 then
  begin
    var LTotW := LCW + (LN - 1) * LCW * 1.2;
    var LSX := LCX - LTotW / 2;
    var LCY := LAvR.Bottom + 12;
    for var I := 0 to LN - 1 do
    begin
      TCardFaceRender.Front(ACanvas, RectF(LSX + I * LCW * 1.2, LCY, LSX + I * LCW * 1.2 + LCW, LCY + LCH),
        FImages, FCards[I]);
    end;
  end;

  if FAiMode then
  begin
    // 자동(재생) 모드: 버튼 없이 안내 문구만
    ACanvas.DrawLabel(RectF(APanel.Left, APanel.Bottom - 60, APanel.Right, APanel.Bottom - 34),
      '상대 응답 중...', $FFB8C4B8, 15);
    Exit;
  end;

  ACanvas.DrawLabel(RectF(APanel.Left, APanel.Bottom - 96, APanel.Right, APanel.Bottom - 74),
    '받으면 이 판 나가리(둘 다 받을 때), 거절 시 밀리면 독박', $FFB8C4B8, 13);

  var LBtnW := 130.0;
  var LBtnH := 46.0;
  var LGap := 24.0;
  var LBtnY := APanel.Bottom - LBtnH - 16;

  FBtnYes.Rect := RectF(LCX - LBtnW - LGap / 2, LBtnY, LCX - LGap / 2, LBtnY + LBtnH);
  FBtnNo.Rect := RectF(LCX + LGap / 2, LBtnY, LCX + LGap / 2 + LBtnW, LBtnY + LBtnH);
end;
{$ENDREGION}

end.
