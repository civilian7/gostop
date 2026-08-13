unit Main;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.IOUtils,
  System.IniFiles,
  System.Classes,
  System.UITypes,
  FMX.Types,
  FMX.Controls,
  FMX.Forms,
  Gostop.Data,
  Profile,
  Gostop.Engine.Scenario,
  Gostop.Board;
{$ENDREGION}

type
  /// <summary>
  ///   메인 폼(초박형). 모든 UI(타이틀 메뉴·컨트롤 바·상태 문구·팝업)는 <see cref="TGostopBoard"/>가
  ///   자체 렌더링하고, 폼은 보드를 전체 화면으로 얹고 종료 요청·창 위치/크기 기억만 담당한다.
  /// </summary>
  TfrmMain = class(TForm)
    procedure FormCreate(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure FormKeyDown(Sender: TObject; var Key: Word; var KeyChar: WideChar; Shift: TShiftState);
  private
    FBoard: TGostopBoard;
    procedure BoardExitRequest(Sender: TObject);
    procedure BoardEditProfile(Sender: TObject);
    function IniPath: string;
    procedure LoadWindowGeometry;
    procedure SaveWindowGeometry;
    procedure ShowSeed(const ASeed: Cardinal);
    procedure StartFromCommandLine;
  end;

var
  frmMain: TfrmMain;

implementation

{$R *.fmx}

const
  MIN_WIDTH = 1024;   // 좌석 패널이 고정 픽셀 크기라 이보다 작으면 레이아웃이 깨짐
  MIN_HEIGHT = 768;
  WINDOW_TITLE = '고스톱';
  // --seed/--scenario 로 바로 시작할 때의 판 구성. 상황 확인이 목적이라 가장 단순한 2인 맞고로 고정한다.
  SEEDED_PLAYER_COUNT = 2;
  SEEDED_AI_SKILL = 70;

// 게임 본체(Gostop.Board.pas)와 같은 exe 옆 gostop.ini를 [Window] 섹션으로 공유
function TfrmMain.IniPath: string;
begin
  Result := TPath.Combine(TPath.GetDirectoryName(ParamStr(0)), 'gostop.ini');
end;

// 저장된 창 위치/크기가 있으면 그대로 복원하고, 없으면 디자인 크기 그대로 화면 중앙에 배치
procedure TfrmMain.LoadWindowGeometry;
begin
  var LIni := TIniFile.Create(IniPath);
  try
    if not LIni.ValueExists('Window', 'Width') then
    begin
      Position := TFormPosition.ScreenCenter;
      Exit;
    end;

    var LWidth := LIni.ReadInteger('Window', 'Width', Round(Width));
    var LHeight := LIni.ReadInteger('Window', 'Height', Round(Height));
    if (LWidth < MIN_WIDTH) or (LHeight < MIN_HEIGHT) then
    begin
      // 손상되었거나 너무 작게 저장된 값은 무시하고 기본 크기로 중앙 배치
      Position := TFormPosition.ScreenCenter;
      Exit;
    end;

    Position := TFormPosition.Designed;
    Width := LWidth;
    Height := LHeight;
    Left := LIni.ReadInteger('Window', 'Left', Round(Left));
    Top := LIni.ReadInteger('Window', 'Top', Round(Top));
  finally
    LIni.Free;
  end;
end;

procedure TfrmMain.SaveWindowGeometry;
begin
  try
    var LIni := TIniFile.Create(IniPath);
    try
      LIni.WriteInteger('Window', 'Left', Round(Left));
      LIni.WriteInteger('Window', 'Top', Round(Top));
      LIni.WriteInteger('Window', 'Width', Round(Width));
      LIni.WriteInteger('Window', 'Height', Round(Height));
    finally
      LIni.Free;
    end;
  except
    // 저장 실패(쓰기 금지 폴더 등)는 종료를 막지 않도록 무시
  end;
end;

procedure TfrmMain.FormCreate(Sender: TObject);
begin
  // 참고: 폼 Quality := HighQuality 는 원·테두리를 매끈하게 하지만 일부 환경에서 한글 폰트('맑은 고딕')
  // 렌더가 깨지는 부작용이 있어 사용하지 않는다(닉네임 깨짐). 선 배지 등은 레이어드 렌더로 완화한다.

  // 최소 창 크기(좌석 패널·공동영역이 고정 픽셀이라 이보다 작아지면 레이아웃이 깨진다) — 더 못 줄이게 제약
  Constraints.MinWidth := MIN_WIDTH;
  Constraints.MinHeight := MIN_HEIGHT;

  LoadWindowGeometry;

  // 사용자 데이터(프로필·전적·이어하기) SQLite 열기 — 보드 생성 전에 열어야 보드가 프로필을 읽는다
  try
    TGostopData.Open(TPath.Combine(TPath.GetDirectoryName(ParamStr(0)), 'gostop.db'));
  except
    on E: Exception do
    begin
      // DB 열기 실패(sqlite3.dll 없음·파일 손상 등) — 프로필/전적 기능이 사실상 막힌다. 로깅은 보드 SCLog에 위임.
    end;
  end;

  // 보드를 폼 전체에 얹는다(모든 기능은 보드 안에 있음)
  FBoard := TGostopBoard.Create(Self);
  FBoard.Parent := Self;   // Parent 먼저 지정
  FBoard.Align := TAlignLayout.Client;
  FBoard.OnExitRequest := BoardExitRequest;
  FBoard.OnEditProfile := BoardEditProfile;

  // 스페이스바 일시정지: 닉네임 입력 등 별도 컨트롤이 포커스를 갖지 않은 한 폼이 키를 받는다
  // (FMX는 VCL의 KeyPreview가 없음 — 포커스된 자식이 없을 때 폼으로 키 이벤트가 온다)
  OnKeyDown := FormKeyDown;

  StartFromCommandLine;

  {$IFDEF SIMULATOR}
  // --replay <파일>: 저장된 플레이 레코드를 관전 모드로 즉시 재생(타이틀·설정·선뽑기 스킵)
  for var I := 1 to ParamCount - 1 do
  begin
    if SameText(ParamStr(I), '--replay') then
    begin
      FBoard.StartReplayFromFile(ParamStr(I + 1));
      Break;
    end;
  end;
  {$ENDIF}
end;

// --seed <N> / --scenario <키>: 딜을 고정해 원하는 상황으로 바로 시작한다(검증용 숨김 인자).
// 인자가 없으면 아무것도 하지 않고 평소대로 타이틀 화면에 머문다.
procedure TfrmMain.StartFromCommandLine;
begin
  for var I := 1 to ParamCount - 1 do
  begin
    if SameText(ParamStr(I), '--seed') then
    begin
      var LSeed: Cardinal := StrToUIntDef(ParamStr(I + 1), 0);
      FBoard.StartSeededGame(SEEDED_PLAYER_COUNT, SEEDED_AI_SKILL, LSeed);
      ShowSeed(LSeed);
      Exit;
    end;

    if SameText(ParamStr(I), '--scenario') then
    begin
      var LKind: TScenarioKind;
      if not TScenarioFinder.Parse(ParamStr(I + 1), LKind) then
      begin
        Caption := Format('%s — 알 수 없는 시나리오(%s). 사용 가능: %s',
          [WINDOW_TITLE, ParamStr(I + 1), TScenarioFinder.KeyList]);
        Exit;
      end;

      if FBoard.StartScenarioGame(SEEDED_PLAYER_COUNT, SEEDED_AI_SKILL, LKind) then
      begin
        ShowSeed(FBoard.SeedValue);
      end
      else
      begin
        Caption := Format('%s — %s 조건을 만족하는 시드를 찾지 못했습니다', [WINDOW_TITLE, LKind.ToString]);
      end;

      Exit;
    end;
  end;
end;

// 이번 판의 시드를 창 제목에 남긴다 — 상태 문구는 매 턴 덮어써서 남지 않는다.
// 여기 적힌 번호를 --seed 로 그대로 넘기면 같은 판을 다시 부를 수 있다.
procedure TfrmMain.ShowSeed(const ASeed: Cardinal);
begin
  Caption := Format('%s — seed %u', [WINDOW_TITLE, ASeed]);
end;

procedure TfrmMain.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  SaveWindowGeometry;
  TGostopData.Close;
end;

procedure TfrmMain.FormKeyDown(Sender: TObject; var Key: Word; var KeyChar: WideChar; Shift: TShiftState);
begin
  if (Key = vkSpace) and Assigned(FBoard) and (not FBoard.IsTextInputActive) then
  begin
    FBoard.TogglePause;
    Key := 0;
    KeyChar := #0;
  end;
end;

procedure TfrmMain.BoardExitRequest(Sender: TObject);
begin
  Close;
end;

// 타이틀 '프로필 설정' → 프로필 편집 폼(모달). 저장되면 보드가 DB에서 프로필을 다시 읽어 반영.
procedure TfrmMain.BoardEditProfile(Sender: TObject);
begin
  if EditProfile then
  begin
    FBoard.ReloadProfile;
  end;
end;

end.
