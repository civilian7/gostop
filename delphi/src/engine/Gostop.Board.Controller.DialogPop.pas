unit Gostop.Board.Controller.DialogPop;

// 표준 다이얼로그(DrawStdDialog) 등장 팝인 컨트롤러. (제목+크기) 키가 직전 프레임과 다르면 새로
// 등장한 것으로 보고 진행도를 0부터 다시 굴린다 — 모든 보드-그리기 팝업이 공용한다.
// 프레임 렌더(옻칠 목함)는 Gostop.Board.Dialog.Frame, 매트릭스 복원은 보드(EndStdDialog) 소유.
// 일시정지는 호스트 GetGameSpeed=0 규약.

interface

{$REGION 'uses'}
uses
  FMX.Types,
  Gostop.Board.Animation;
{$ENDREGION}

type
  /// <summary>
  ///   다이얼로그 팝인 진행(0~1). 매 프레임 BeginFrame(키)을 호출하면 키 변경(=새 팝업 등장)을
  ///   감지해 팝인을 처음부터 재생하고, 현재 진행도를 돌려준다(1=정착).
  /// </summary>
  TDialogPop = class
  strict private
  const
    POP_MS = 170;   // 등장 시작 ~ 정착까지
  var
    FHost: IAnimationHost;
    FKey: string;    // 마지막에 그린 다이얼로그 식별 키(제목+크기)
    FT: Single;      // 0~1, 등장 진행도(1=정착)
    FTimer: TTimer;
    procedure TimerTick(Sender: TObject);
  public
    constructor Create(const AHost: IAnimationHost);
    destructor Destroy; override;
    /// <summary>프레임 시작 — 키가 바뀌었으면 팝인을 처음부터 재생. 현재 진행도(0~1)를 반환한다.</summary>
    function BeginFrame(const AKey: string): Single;
  end;

implementation

{$REGION 'TDialogPop'}
constructor TDialogPop.Create(const AHost: IAnimationHost);
begin
  inherited Create;
  FHost := AHost;
  FT := 1;   // 열린 팝업 없음 상태
  FTimer := TTimer.Create(nil);
  FTimer.Interval := 16;   // ~60fps
  FTimer.Enabled := False;
  FTimer.OnTimer := TimerTick;
end;

destructor TDialogPop.Destroy;
begin
  FTimer.Free;
  inherited Destroy;
end;

function TDialogPop.BeginFrame(const AKey: string): Single;
begin
  if AKey <> FKey then
  begin
    FKey := AKey;
    FT := 0;
    FTimer.Enabled := True;
  end;

  Result := FT;
end;

// 등장 시작~정착까지 매 프레임 재생
procedure TDialogPop.TimerTick(Sender: TObject);
begin
  if FHost.GetGameSpeed <= 0 then
  begin
    Exit;   // 일시정지
  end;

  FT := FT + FTimer.Interval / POP_MS;
  if FT >= 1 then
  begin
    FT := 1;
    FTimer.Enabled := False;
  end;

  FHost.RequestRepaint;
end;
{$ENDREGION}

end.
