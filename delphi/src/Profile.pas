unit Profile;

// 프로필 생성/변경 폼(별도 FMX Form). 닉네임(네이티브 TEdit·한글 IME) + 아바타 선택(5×4, 이름 포함) + 전적(도넛 차트).
// 게임 톤(짙은 펠트·금색 테두리·둥근 카드/버튼) · 보더리스 · 메인폼 중앙. UI는 코드에서 구성.

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.Types,
  FMX.Types,
  FMX.Controls,
  FMX.Forms,
  FMX.Graphics,
  FMX.Objects,
  FMX.Edit,
  FMX.StdCtrls,
  FMX.Layouts,
  FMX.Controls.Presentation;
{$ENDREGION}

type
  /// <summary>프로필 편집 폼. EditProfile 함수로만 사용한다.</summary>
  TfrmProfile = class(TForm)
  private
    FBg: TRectangle;
    FEdtNickname: TEdit;
    FImgPreview: TImage;
    FPreviewHint: TLabel;
    FDonut: TPaintBox;
    FAux: TLabel;
    FGrid: TLayout;
    FSelectedIdx: Integer;
    FFrames: TArray<TRectangle>;
    FBmps: TArray<TBitmap>;
    FResult: Boolean;
    FWins: Integer;
    FLosses: Integer;
    FNagaris: Integer;
    FDeaths: Integer;
    FGwangSales: Integer;
    FKills: Integer;
    FAllInCountEasy: Integer;    // 초급 올인 = 동메달
    FAllInCountNormal: Integer;  // 중급 올인 = 은메달
    FAllInCountHard: Integer;    // 고급 올인 = 금메달
    procedure BuildUI;
    procedure LoadAvatars;
    procedure LayoutAvatars;
    procedure LoadProfileData;
    procedure SelectAvatar(const AIndex: Integer);
    procedure AvatarClick(ASender: TObject);
    procedure SaveClick(ASender: TObject);
    procedure CancelClick(ASender: TObject);
    procedure FormResized(ASender: TObject);
    procedure DonutPaint(ASender: TObject; ACanvas: TCanvas);
    procedure MedalsPaint(ASender: TObject; ACanvas: TCanvas);
    function  StyledLabel(const AParent: TFmxObject; const AText: string; const ASize: Single;
      const AColor: TAlphaColor; const AAlign: TTextAlign = TTextAlign.Leading): TLabel;
    function  MakeButton(const AParent: TFmxObject; const AText: string; const AFill: TAlphaColor;
      const AOnClick: TNotifyEvent): TRectangle;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

/// <summary>프로필 편집 폼을 메인폼 중앙에 모달로 띄운다. 저장하면 DB 반영 후 True.</summary>
function EditProfile: Boolean;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Math,
  System.Generics.Collections,
  System.Generics.Defaults,
  FMX.Dialogs,
  Gostop.Data,
  Gostop.Media.Assets,
  Gostop.Engine.Characters;
{$ENDREGION}

{$R *.fmx}

const
  FONT_KR = 'Malgun Gothic';   // 한글 폰트(FMX 기본 폰트는 한글 미지원)
  PER_ROW = 5;                 // 아바타 행당 개수(5×4 = 20)

  CLR_PANEL = TAlphaColor($FF243026);   // 짙은 펠트(게임 배경 톤)
  CLR_GOLD  = TAlphaColor($FFE6B84E);   // 금색 테두리·강조
  CLR_TEXT  = TAlphaColor($FFEDECE0);   // 본문 밝은 글자
  CLR_CARD  = TAlphaColor($FF2E3B30);   // 내부 카드
  CLR_SAVE  = TAlphaColor($FF3E7D46);   // 저장(초록)
  CLR_CANCEL = TAlphaColor($FF7A3A33);  // 취소(적갈)

  CLR_WIN   = TAlphaColor($FF5FB865);   // 승(초록)
  CLR_LOSE  = TAlphaColor($FFD1584F);   // 패(적)
  CLR_DRAW  = TAlphaColor($FF9AA0A6);   // 무(회)
  CLR_DEAD  = TAlphaColor($FFB58A4A);   // 4인죽음(호박)
  CLR_GWANG = TAlphaColor($FF4FA3B8);   // 광팔기(청록)

function Comma(const AValue: Integer): string;
begin
  Result := FormatFloat('#,##0', AValue);
end;

function EditProfile: Boolean;
begin
  var LForm := TfrmProfile.Create(Application);
  try
    if Assigned(Application.MainForm) then
    begin
      var LM := Application.MainForm;
      LForm.Left := Round(LM.Left + (LM.Width - LForm.Width) / 2);
      LForm.Top := Round(LM.Top + (LM.Height - LForm.Height) / 2);
    end;

    LForm.ShowModal;
    Result := LForm.FResult;
  finally
    LForm.Free;
  end;
end;

{$REGION 'TfrmProfile'}
constructor TfrmProfile.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  BorderStyle := TFmxFormBorderStyle.None;   // 캡션바 숨김
  BorderIcons := [];
  Transparency := True;                      // 둥근 패널 밖(모서리)에 배경이 안 보이게
  Fill.Color := TAlphaColors.Null;
  Position := TFormPosition.Designed;
  Width := 546;
  Height := 800;
  FSelectedIdx := -1;
  FResult := False;
  OnResize := FormResized;

  BuildUI;
  LoadAvatars;
  LoadProfileData;
  LayoutAvatars;
end;

destructor TfrmProfile.Destroy;
begin
  for var LBmp in FBmps do
  begin
    LBmp.Free;
  end;

  inherited Destroy;
end;

function TfrmProfile.StyledLabel(const AParent: TFmxObject; const AText: string; const ASize: Single;
  const AColor: TAlphaColor; const AAlign: TTextAlign): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := AParent;
  Result.StyledSettings := [];
  Result.TextSettings.Font.Family := FONT_KR;
  Result.TextSettings.Font.Size := ASize;
  Result.TextSettings.FontColor := AColor;
  Result.TextSettings.HorzAlign := AAlign;
  Result.Text := AText;
end;

function TfrmProfile.MakeButton(const AParent: TFmxObject; const AText: string; const AFill: TAlphaColor;
  const AOnClick: TNotifyEvent): TRectangle;
begin
  Result := TRectangle.Create(Self);
  Result.Parent := AParent;
  Result.XRadius := 8;
  Result.YRadius := 8;
  Result.Fill.Color := AFill;
  Result.Stroke.Color := CLR_GOLD;
  Result.Stroke.Thickness := 1.5;
  Result.HitTest := True;
  Result.OnClick := AOnClick;

  var LLbl := StyledLabel(Result, AText, 18, TAlphaColors.White, TTextAlign.Center);
  LLbl.Align := TAlignLayout.Client;
  LLbl.TextSettings.VertAlign := TTextAlign.Center;
  LLbl.HitTest := False;
end;

procedure TfrmProfile.BuildUI;
begin
  FBg := TRectangle.Create(Self);
  FBg.Parent := Self;
  FBg.Align := TAlignLayout.Client;
  FBg.XRadius := 16;
  FBg.YRadius := 16;
  FBg.Fill.Color := CLR_PANEL;
  FBg.Stroke.Color := CLR_GOLD;
  FBg.Stroke.Thickness := 2;

  // 상단: 아바타 미리보기(좌) + 닉네임·전적(우)
  var LTop := TLayout.Create(Self);
  LTop.Parent := FBg;
  LTop.Align := TAlignLayout.Top;
  LTop.Height := 256;
  LTop.Padding.Rect := RectF(22, 18, 22, 6);

  var LPrevBox := TRectangle.Create(Self);
  LPrevBox.Parent := LTop;
  LPrevBox.Align := TAlignLayout.Left;
  LPrevBox.Width := 195;   // 미리보기 아바타를 크게 보이도록 폭 확대
  LPrevBox.XRadius := 10;
  LPrevBox.YRadius := 10;
  LPrevBox.Fill.Color := CLR_CARD;
  LPrevBox.Stroke.Color := CLR_GOLD;
  LPrevBox.Margins.Right := 18;

  FImgPreview := TImage.Create(Self);
  FImgPreview.Parent := LPrevBox;
  FImgPreview.Align := TAlignLayout.Client;
  FImgPreview.Margins.Rect := RectF(12, 12, 12, 12);
  FImgPreview.WrapMode := TImageWrapMode.Fit;
  FImgPreview.HitTest := False;

  FPreviewHint := StyledLabel(LPrevBox, '아바타를'#13#10'골라주세요', 14, TAlphaColor($FF9AA890), TTextAlign.Center);
  FPreviewHint.Align := TAlignLayout.Client;
  FPreviewHint.TextSettings.VertAlign := TTextAlign.Center;
  FPreviewHint.HitTest := False;

  var LRight := TLayout.Create(Self);
  LRight.Parent := LTop;
  LRight.Align := TAlignLayout.Client;

  // 닉네임 입력: 어두운 카드 박스 + 투명 TEdit(흰 배경 제거). 라벨 대신 힌트(TextPrompt)로 안내.
  var LEditBox := TRectangle.Create(Self);
  LEditBox.Parent := LRight;
  LEditBox.Align := TAlignLayout.Top;
  LEditBox.Height := 42;
  LEditBox.Margins.Bottom := 12;
  LEditBox.XRadius := 8;
  LEditBox.YRadius := 8;
  LEditBox.Fill.Color := CLR_CARD;
  LEditBox.Stroke.Color := CLR_GOLD;

  FEdtNickname := TEdit.Create(Self);
  FEdtNickname.Parent := LEditBox;
  FEdtNickname.Align := TAlignLayout.Client;
  FEdtNickname.Margins.Rect := RectF(10, 4, 10, 4);
  FEdtNickname.StyleLookup := 'transparentedit';
  FEdtNickname.StyledSettings := [];
  FEdtNickname.MaxLength := 12;
  FEdtNickname.TextPrompt := '닉네임 (미입력 시 "나")';   // 라벨 대신 힌트
  FEdtNickname.TextSettings.Font.Family := FONT_KR;
  FEdtNickname.TextSettings.Font.Size := 17;
  FEdtNickname.TextSettings.FontColor := CLR_TEXT;

  // 전적 카드: 도넛 차트(가운데 총 게임수, 승/패/무/죽음) + 아래 보조 수치(우정렬·천단위 컴마)
  var LStatCard := TRectangle.Create(Self);
  LStatCard.Parent := LRight;
  LStatCard.Align := TAlignLayout.Client;
  LStatCard.XRadius := 10;
  LStatCard.YRadius := 10;
  LStatCard.Fill.Color := CLR_CARD;
  LStatCard.Stroke.Color := TAlphaColor($40E6B84E);

  FAux := StyledLabel(LStatCard, '', 13, TAlphaColor($FFC9D2BE), TTextAlign.Trailing);
  FAux.Align := TAlignLayout.Bottom;
  FAux.Height := 22;
  FAux.Margins.Rect := RectF(10, 0, 12, 6);

  FDonut := TPaintBox.Create(Self);
  FDonut.Parent := LStatCard;
  FDonut.Align := TAlignLayout.Client;
  FDonut.Margins.Rect := RectF(8, 8, 8, 2);
  FDonut.HitTest := False;
  FDonut.OnPaint := DonutPaint;

  // 메달 섹션 (동/은/금 - 난이도별)
  var LMedalSection := TRectangle.Create(Self);
  LMedalSection.Parent := FBg;
  LMedalSection.Align := TAlignLayout.Bottom;
  LMedalSection.Height := 90;
  LMedalSection.Fill.Color := CLR_CARD;
  LMedalSection.Stroke.Color := TAlphaColor($40E6B84E);
  LMedalSection.Margins.Rect := RectF(12, 4, 12, 4);

  var LMedalLabel := StyledLabel(LMedalSection, '훈장', 11, TAlphaColor($FFA8B49E), TTextAlign.Leading);
  LMedalLabel.Align := TAlignLayout.Top;
  LMedalLabel.Margins.Rect := RectF(8, 4, 0, 0);

  var LMedalPaint := TPaintBox.Create(Self);
  LMedalPaint.Parent := LMedalSection;
  LMedalPaint.Align := TAlignLayout.Client;
  LMedalPaint.Margins.Rect := RectF(8, 16, 8, 4);
  LMedalPaint.HitTest := False;
  LMedalPaint.OnPaint := MedalsPaint;

  // 하단 버튼
  var LBottom := TLayout.Create(Self);
  LBottom.Parent := FBg;
  LBottom.Align := TAlignLayout.Bottom;
  LBottom.Height := 68;
  LBottom.Padding.Rect := RectF(24, 8, 24, 16);

  var LBtnSave := MakeButton(LBottom, '저장', CLR_SAVE, SaveClick);
  LBtnSave.Align := TAlignLayout.Right;
  LBtnSave.Width := 120;

  var LBtnCancel := MakeButton(LBottom, '취소', CLR_CANCEL, CancelClick);
  LBtnCancel.Align := TAlignLayout.Right;
  LBtnCancel.Width := 120;
  LBtnCancel.Margins.Right := 14;

  // 아바타 선택 그리드(스크롤 없이 5×4 딱 맞게)
  FGrid := TLayout.Create(Self);
  FGrid.Parent := FBg;
  FGrid.Align := TAlignLayout.Client;
  FGrid.Margins.Rect := RectF(20, 4, 20, 4);
end;

procedure TfrmProfile.DonutPaint(ASender: TObject; ACanvas: TCanvas);
begin
  // 도넛: 참여한 모든 판의 구성비(승/패/무/죽음/광팔기). 가운데는 총 게임수(다섯 값의 합).
  // 오링당함·오링시킴은 판 결과가 아니라 부수 사건이므로 도넛이 아닌 하단 보조 수치로 뺀다.
  var ARect := FDonut.LocalRect;
  ACanvas.Fill.Kind := TBrushKind.Solid;
  var LTotal := FWins + FLosses + FNagaris + FDeaths + FGwangSales;

  // 오른쪽 범례(라벨+값 2열)에 필요한 폭을 먼저 확보하고, 도넛은 남는 왼쪽 공간에 맞춰 크기를 정한다.
  // (%는 표시하지 않아 범례 폭을 좁게 잡을 수 있으므로 도넛이 그만큼 커진다.)
  var LLegendW := 120.0;
  var LDia := Min(ARect.Height - 6, ARect.Width - LLegendW - 24);
  if LDia < 48 then
  begin
    LDia := 48;
  end;

  var LRo := LDia / 2;
  var LRi := LRo * 0.62;
  var LCx := ARect.Left + LRo + 4;
  var LCy := ARect.Top + ARect.Height / 2;

  ACanvas.Font.Family := FONT_KR;

  if LTotal <= 0 then
  begin
    // 판이 없으면 회색 링만
    ACanvas.Fill.Color := TAlphaColor($30FFFFFF);
    ACanvas.FillArc(PointF(LCx, LCy), PointF(LRo, LRo), 0, 360, 1);
    ACanvas.Fill.Color := CLR_CARD;
    ACanvas.FillEllipse(RectF(LCx - LRi, LCy - LRi, LCx + LRi, LCy + LRi), 1);
  end
  else
  begin
    var LSegC: array [0 .. 4] of TAlphaColor;
    LSegC[0] := CLR_WIN;
    LSegC[1] := CLR_LOSE;
    LSegC[2] := CLR_DRAW;
    LSegC[3] := CLR_DEAD;
    LSegC[4] := CLR_GWANG;
    var LSegV: array [0 .. 4] of Integer;
    LSegV[0] := FWins;
    LSegV[1] := FLosses;
    LSegV[2] := FNagaris;
    LSegV[3] := FDeaths;
    LSegV[4] := FGwangSales;

    var LStart := -90.0;   // 12시부터
    for var I := 0 to 4 do
    begin
      if LSegV[I] > 0 then
      begin
        var LSweep := 360 * LSegV[I] / LTotal;
        ACanvas.Fill.Color := LSegC[I];
        ACanvas.FillArc(PointF(LCx, LCy), PointF(LRo, LRo), LStart, LSweep, 1);
        LStart := LStart + LSweep;
      end;
    end;

    // 가운데 구멍
    ACanvas.Fill.Color := CLR_CARD;
    ACanvas.FillEllipse(RectF(LCx - LRi, LCy - LRi, LCx + LRi, LCy + LRi), 1);
  end;

  // 가운데: 총 게임수
  ACanvas.Fill.Color := CLR_TEXT;
  ACanvas.Font.Size := 26;
  ACanvas.FillText(RectF(LCx - LRi, LCy - LRi, LCx + LRi, LCy + 2), Comma(LTotal), False, 1, [],
    TTextAlign.Center, TTextAlign.Center);
  ACanvas.Fill.Color := TAlphaColor($FFA8B49E);
  ACanvas.Font.Size := 12;
  ACanvas.FillText(RectF(LCx - LRi, LCy + 4, LCx + LRi, LCy + LRi), '게임', False, 1, [],
    TTextAlign.Center, TTextAlign.Center);

  // 오른쪽 범례
  var LLx := LCx + LRo + 16;
  var LNames: array [0 .. 4] of string;
  LNames[0] := '승';
  LNames[1] := '패';
  LNames[2] := '무';
  LNames[3] := '죽음';
  LNames[4] := '광팔기';
  var LVals: array [0 .. 4] of Integer;
  LVals[0] := FWins;
  LVals[1] := FLosses;
  LVals[2] := FNagaris;
  LVals[3] := FDeaths;
  LVals[4] := FGwangSales;
  var LCols: array [0 .. 4] of TAlphaColor;
  LCols[0] := CLR_WIN;
  LCols[1] := CLR_LOSE;
  LCols[2] := CLR_DRAW;
  LCols[3] := CLR_DEAD;
  LCols[4] := CLR_GWANG;

  // 값은 오른쪽 끝에서 우정렬해 숫자를 세로로 가지런히 맞추고, 라벨은 색 점 다음(LLx+16)부터
  // 값 열 왼쪽까지 좌정렬한다(범례 폭 LLegendW를 위에서 확보했으므로 라벨 폭은 항상 양수).
  var LValRight := ARect.Right;
  var LValLeft := LValRight - 56;

  var LRowH := 26.0;
  var LY := LCy - LRowH * 2.5;
  for var I := 0 to 4 do
  begin
    // 색 점
    ACanvas.Fill.Color := LCols[I];
    ACanvas.FillEllipse(RectF(LLx, LY + LRowH / 2 - 5, LLx + 10, LY + LRowH / 2 + 5), 1);

    ACanvas.Fill.Color := CLR_TEXT;
    ACanvas.Font.Size := 14;
    // 라벨(좌정렬)
    ACanvas.FillText(RectF(LLx + 16, LY, LValLeft, LY + LRowH), LNames[I], False, 1, [],
      TTextAlign.Leading, TTextAlign.Center);
    // 값(우정렬 — 천단위 컴마)
    ACanvas.FillText(RectF(LValLeft, LY, LValRight, LY + LRowH), Comma(LVals[I]), False, 1, [],
      TTextAlign.Trailing, TTextAlign.Center);

    LY := LY + LRowH;
  end;
end;

procedure TfrmProfile.MedalsPaint(ASender: TObject; ACanvas: TCanvas);
begin
  // 난이도별 메달 표시 (초급=동, 중급=은, 고급=금)
  ACanvas.Fill.Kind := TBrushKind.Solid;

  // 동메달 (초급 올인)
  ACanvas.Font.Size := 18;
  ACanvas.Font.Style := [TFontStyle.fsBold];
  ACanvas.Fill.Color := TAlphaColor($FFA0622D);
  ACanvas.FillEllipse(RectF(4, 6, 28, 30), 1);
  ACanvas.Stroke.Color := TAlphaColor($FFE6B84E);
  ACanvas.Stroke.Thickness := 1.5;
  ACanvas.DrawEllipse(RectF(4, 6, 28, 30), 1);
  ACanvas.Fill.Color := TAlphaColors.White;
  ACanvas.FillText(RectF(4, 6, 28, 30), IntToStr(FAllInCountEasy), False, 1, [],
    TTextAlign.Center, TTextAlign.Center);

  ACanvas.Font.Style := [];
  ACanvas.Font.Size := 13;
  ACanvas.Fill.Color := CLR_TEXT;
  ACanvas.FillText(RectF(36, 8, 120, 28), '초급 올인', False, 1, [],
    TTextAlign.Leading, TTextAlign.Center);

  // 은메달 (중급 올인)
  ACanvas.Font.Size := 18;
  ACanvas.Font.Style := [TFontStyle.fsBold];
  ACanvas.Fill.Color := TAlphaColor($FFC0C0C0);
  ACanvas.FillEllipse(RectF(4, 32, 28, 56), 1);
  ACanvas.Stroke.Color := TAlphaColor($FFE6B84E);
  ACanvas.Stroke.Thickness := 1.5;
  ACanvas.DrawEllipse(RectF(4, 32, 28, 56), 1);
  ACanvas.Fill.Color := TAlphaColor($FF000000);
  ACanvas.FillText(RectF(4, 32, 28, 56), IntToStr(FAllInCountNormal), False, 1, [],
    TTextAlign.Center, TTextAlign.Center);

  ACanvas.Font.Style := [];
  ACanvas.Font.Size := 13;
  ACanvas.Fill.Color := CLR_TEXT;
  ACanvas.FillText(RectF(36, 34, 120, 54), '중급 올인', False, 1, [],
    TTextAlign.Leading, TTextAlign.Center);

  // 금메달 (고급 올인)
  ACanvas.Font.Size := 18;
  ACanvas.Font.Style := [TFontStyle.fsBold];
  ACanvas.Fill.Color := TAlphaColor($FFFFD700);
  ACanvas.FillEllipse(RectF(4, 58, 28, 82), 1);
  ACanvas.Stroke.Color := TAlphaColor($FFE6B84E);
  ACanvas.Stroke.Thickness := 1.5;
  ACanvas.DrawEllipse(RectF(4, 58, 28, 82), 1);
  ACanvas.Fill.Color := TAlphaColor($FF1A1A1A);
  ACanvas.FillText(RectF(4, 58, 28, 82), IntToStr(FAllInCountHard), False, 1, [],
    TTextAlign.Center, TTextAlign.Center);

  ACanvas.Font.Style := [];
  ACanvas.Font.Size := 13;
  ACanvas.Fill.Color := CLR_TEXT;
  ACanvas.FillText(RectF(36, 60, 120, 80), '고급 올인', False, 1, [],
    TTextAlign.Leading, TTextAlign.Center);
end;

procedure TfrmProfile.LoadAvatars;
begin
  var LDir := TPath.Combine(THwatuAssets.AvatarDir, 'normal');
  if not TDirectory.Exists(LDir) then
  begin
    Exit;
  end;

  var LFiles := TDirectory.GetFiles(LDir, 'avatar_*.png');
  TArray.Sort<string>(LFiles);

  SetLength(FBmps, Length(LFiles));
  SetLength(FFrames, Length(LFiles));
  for var I := 0 to High(LFiles) do
  begin
    var LBmp := TBitmap.Create;
    try
      LBmp.LoadFromFile(LFiles[I]);
    except
      LBmp.SetSize(1, 1);
    end;

    FBmps[I] := LBmp;

    var LFrame := TRectangle.Create(Self);
    LFrame.Parent := FGrid;
    LFrame.Tag := I;
    LFrame.XRadius := 8;
    LFrame.YRadius := 8;
    LFrame.Fill.Color := CLR_CARD;
    LFrame.Stroke.Color := TAlphaColor($30FFFFFF);
    LFrame.Stroke.Thickness := 2;
    LFrame.HitTest := True;
    LFrame.OnClick := AvatarClick;

    var LName := '';
    if I < TGostopCharacters.Count then
    begin
      LName := TGostopCharacters.NameOf(I);
    end;

    var LLbl := StyledLabel(LFrame, LName, 12, CLR_TEXT, TTextAlign.Center);
    LLbl.Align := TAlignLayout.Bottom;
    LLbl.Height := 18;
    LLbl.Margins.Bottom := 4;
    LLbl.HitTest := False;

    var LImg := TImage.Create(Self);
    LImg.Parent := LFrame;
    LImg.Align := TAlignLayout.Client;
    LImg.Margins.Rect := RectF(8, 8, 8, 2);
    LImg.HitTest := False;
    LImg.WrapMode := TImageWrapMode.Fit;
    LImg.Bitmap.Assign(LBmp);

    FFrames[I] := LFrame;
  end;
end;

procedure TfrmProfile.LayoutAvatars;
begin
  if Length(FFrames) = 0 then
  begin
    Exit;
  end;

  var LRows := Ceil(Length(FFrames) / PER_ROW);
  var LGap := 8.0;
  var LCellW := (FGrid.Width - LGap * (PER_ROW - 1)) / PER_ROW;
  var LCellH := (FGrid.Height - LGap * (LRows - 1)) / LRows;
  if (LCellW < 10) or (LCellH < 10) then
  begin
    Exit;
  end;

  for var I := 0 to High(FFrames) do
  begin
    var LRow := I div PER_ROW;
    var LCol := I mod PER_ROW;
    FFrames[I].SetBounds(LCol * (LCellW + LGap), LRow * (LCellH + LGap), LCellW, LCellH);
  end;
end;

procedure TfrmProfile.LoadProfileData;
begin
  var LP := TGostopData.LoadProfile;
  // 기본값 '나'는 미입력 취급 — 빈 칸으로 두고 힌트를 보여준다(저장 시 빈 값이면 '나'로 저장).
  var LNick := LP.Nickname.Trim;
  if LNick = '나' then
  begin
    LNick := '';
  end;

  FEdtNickname.Text := LNick;
  SelectAvatar(LP.AvatarIndex);

  FWins := LP.Wins;
  FLosses := LP.Losses;
  FNagaris := LP.Nagaris;
  FDeaths := LP.Deaths4p;
  FGwangSales := LP.GwangSales;
  FKills := LP.Kills;
  FAllInCountEasy := LP.AllInCountEasy;
  FAllInCountNormal := LP.AllInCountNormal;
  FAllInCountHard := LP.AllInCountHard;

  // 보조 수치(천단위 컴마): 승률(승/(승+패))·오링당함·오링시킴. 광팔기는 도넛 구성비로 이동.
  FAux.Text := Format('승률 %d%%    오링당함 %s    오링시킴 %s',
    [LP.WinRate, Comma(LP.Refills), Comma(LP.Kills)]);

  FDonut.Repaint;
end;

procedure TfrmProfile.SelectAvatar(const AIndex: Integer);
begin
  FSelectedIdx := AIndex;

  for var I := 0 to High(FFrames) do
  begin
    if I = AIndex then
    begin
      FFrames[I].Stroke.Color := CLR_GOLD;
      FFrames[I].Stroke.Thickness := 3;
    end
    else
    begin
      FFrames[I].Stroke.Color := TAlphaColor($30FFFFFF);
      FFrames[I].Stroke.Thickness := 2;
    end;
  end;

  var LHasSel := (AIndex >= 0) and (AIndex <= High(FBmps));
  FPreviewHint.Visible := not LHasSel;
  FImgPreview.Visible := LHasSel;
  if LHasSel then
  begin
    FImgPreview.Bitmap.Assign(FBmps[AIndex]);
  end;
end;

procedure TfrmProfile.AvatarClick(ASender: TObject);
begin
  SelectAvatar(TRectangle(ASender).Tag);
end;

procedure TfrmProfile.SaveClick(ASender: TObject);
begin
  if FSelectedIdx < 0 then
  begin
    ShowMessage('아바타를 선택하세요.');
    Exit;
  end;

  TGostopData.SaveProfileIdentity(FEdtNickname.Text, FSelectedIdx);
  FResult := True;
  Close;
end;

procedure TfrmProfile.CancelClick(ASender: TObject);
begin
  FResult := False;
  Close;
end;

procedure TfrmProfile.FormResized(ASender: TObject);
begin
  LayoutAvatars;
end;
{$ENDREGION}

end.
