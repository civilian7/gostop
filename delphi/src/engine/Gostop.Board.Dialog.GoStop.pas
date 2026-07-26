unit Gostop.Board.Dialog.GoStop;

// 고·스톱 결정 다이얼로그. 두 가지 모드:
//   사람  - 3점 이상 내서 고/스톱을 직접 고른다([고]/[스톱] 버튼, OnGo/OnStop 콜백).
//   AI    - AI(또는 자동진행) 자리가 결정할 때 같은 화면으로 잠깐 '고민'을 연출하고(버튼 없이 '고민 중…'),
//           정해진 시간이 지나면 OnDecided 콜백으로 보드가 실제 결정(AiExecuteTurn)을 잇는다.
// 두 모드 모두 제목에 점수, 아래에 '고민하는' 아바타가 좌우로 흔들흔들 흔들린다.

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.UITypes,
  System.Classes,
  FMX.Types,
  FMX.Graphics,
  Gostop.Board.Dialog;
{$ENDREGION}

type
  /// <summary>고·스톱 결정 다이얼로그(점수 + '고민' 아바타 흔들림). 사람=[고]/[스톱], AI=고민 후 자동 결정.</summary>
  TGoStopPromptDialog = class(TGostopDialog)
  strict private
    FAvatar: TBitmap;          // '고민하는' 아바타(참조 — 보드 소유)
    FWobbleTimer: TTimer;      // 아바타 흔들림 애니 + AI 고민 시간 계측(~60fps)
    FPhase: Single;            // 흔들림 위상
    FAiMode: Boolean;          // AI 고민 모드(버튼 없음, 시간 경과 후 자동 결정)
    FPonderMs: Single;         // AI 고민 지속(ms)
    FElapsedMs: Single;        // AI 고민 경과(ms)
    FOnGo: TProc;
    FOnStop: TProc;
    FOnDecided: TProc;         // AI 모드: 고민 종료 시 1회 호출(보드가 실제 결정을 잇는다)
    FBtnGo: TDialogButton;
    FBtnStop: TDialogButton;
    procedure WobbleTick(Sender: TObject);
  strict protected
    procedure BuildButtons; override;
    procedure DrawContent(const ACanvas: TCanvas; const APanel: TRectF); override;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>사람 결정: 점수·아바타·콜백을 세팅하고 띄운다([고]/[스톱]).</summary>
    procedure Present(const AScore: Integer; const AAvatar: TBitmap; const AOnGo, AOnStop: TProc);
    /// <summary>AI 결정: 점수·아바타로 '고민'을 연출하고, APonderMs 후 AOnDecided 로 보드가 결정을 잇는다.</summary>
    procedure PresentAI(const AScore: Integer; const AAvatar: TBitmap; const APonderMs: Single; const AOnDecided: TProc);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Math.Vectors,
  Gostop.Draw.Canvas,
  Gostop.Board.Render.Widgets;
{$ENDREGION}

{$REGION 'TGoStopPromptDialog'}
constructor TGoStopPromptDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FWobbleTimer := TTimer.Create(Self);
  FWobbleTimer.Interval := 16;   // ~60fps
  FWobbleTimer.Enabled := False;
  FWobbleTimer.OnTimer := WobbleTick;
end;

procedure TGoStopPromptDialog.Present(const AScore: Integer; const AAvatar: TBitmap; const AOnGo, AOnStop: TProc);
begin
  FAiMode := False;
  FAvatar := AAvatar;
  SetupDialog(Format('%d점! 고냐, 스톱이냐!', [AScore]), Max(Width * 0.34, 340.0), 258.0);
  FOnGo := AOnGo;
  FOnStop := AOnStop;
  FPhase := 0;
  FWobbleTimer.Enabled := True;
  Popup;
end;

procedure TGoStopPromptDialog.PresentAI(const AScore: Integer; const AAvatar: TBitmap; const APonderMs: Single;
  const AOnDecided: TProc);
begin
  FAiMode := True;
  FAvatar := AAvatar;
  SetupDialog(Format('%d점! 고냐, 스톱이냐!', [AScore]), Max(Width * 0.34, 340.0), 258.0);
  FOnDecided := AOnDecided;
  FPhase := 0;
  FPonderMs := APonderMs;
  FElapsedMs := 0;
  FWobbleTimer.Enabled := True;
  Popup;
end;

procedure TGoStopPromptDialog.WobbleTick(Sender: TObject);
begin
  if not Visible then
  begin
    FWobbleTimer.Enabled := False;
    Exit;
  end;

  FPhase := FPhase + 0.13;

  // AI 모드: 고민 시간이 다 되면 1회 결정 콜백(보드가 실제 고/스톱을 잇고 닫는다)
  if FAiMode then
  begin
    FElapsedMs := FElapsedMs + FWobbleTimer.Interval;
    if FElapsedMs >= FPonderMs then
    begin
      FWobbleTimer.Enabled := False;
      if Assigned(FOnDecided) then
      begin
        FOnDecided();
      end;

      Exit;
    end;
  end;

  Repaint;
end;

procedure TGoStopPromptDialog.BuildButtons;
begin
  // AI 고민 모드에서는 버튼을 만들지 않는다(사람이 대신 누르지 못하게) — '고민 중…' 문구만 보인다
  if FAiMode then
  begin
    Exit;
  end;

  FBtnGo := AddButton('고', dbkPrimary,
    procedure
    begin
      if Assigned(FOnGo) then
      begin
        FOnGo();
      end;
    end);

  FBtnStop := AddButton('스톱', dbkDanger,
    procedure
    begin
      if Assigned(FOnStop) then
      begin
        FOnStop();
      end;
    end);
end;

procedure TGoStopPromptDialog.DrawContent(const ACanvas: TCanvas; const APanel: TRectF);
begin
  var LCX := (APanel.Left + APanel.Right) / 2;

  // '고민' 아바타(제목 아래) — 결정하는 동안 좌우로 살짝 흔들흔들(중심 기준 회전)
  var LAvSz := 96.0;
  var LAvR := RectF(LCX - LAvSz / 2, APanel.Top + 74, LCX + LAvSz / 2, APanel.Top + 74 + LAvSz);
  var LAvCx := (LAvR.Left + LAvR.Right) / 2;
  var LAvCy := (LAvR.Top + LAvR.Bottom) / 2;
  var LAngle := Sin(FPhase) * 5.0;   // ±5도 흔들림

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

  if FAiMode then
  begin
    // AI: 버튼 대신 '고민 중…' 문구
    ACanvas.DrawLabel(RectF(APanel.Left, APanel.Bottom - 52, APanel.Right, APanel.Bottom - 20),
      '고민 중…', TAlphaColor($FFEBD69E), 20);

    Exit;
  end;

  // [고]/[스톱] — 패널 하단(사람 모드)
  var LBtnW := 120.0;
  var LBtnH := 46.0;
  var LGap := 24.0;
  var LBtnY := APanel.Bottom - LBtnH - 16;

  FBtnGo.Rect := RectF(LCX - LBtnW - LGap / 2, LBtnY, LCX - LGap / 2, LBtnY + LBtnH);
  FBtnStop.Rect := RectF(LCX + LGap / 2, LBtnY, LCX + LGap / 2 + LBtnW, LBtnY + LBtnH);
end;
{$ENDREGION}

end.
