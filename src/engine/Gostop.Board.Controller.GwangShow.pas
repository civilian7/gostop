unit Gostop.Board.Controller.GwangShow;

// 광 판매 발표 표시 컨트롤러(4인 협상 후 광을 판 경우). 발표 진행 게이팅(입력·렌더 가드)과
// 자동진행 타이머를 소유하고, 끝나면(클릭 스킵/시간 경과 공용) OnFinished 로 보드가 다음 흐름
// (다이얼로그 숨김 + 접기 연출 → 플레이 시작)을 잇는다. 렌더·클릭은 자기완결 다이얼로그(TGwangSaleDialog).
// 일시정지는 호스트 GetGameSpeed=0 규약.

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  FMX.Types,
  Gostop.Board.Animation;
{$ENDREGION}

type
  /// <summary>
  ///   광 판매 발표 게이팅 + 자동진행. Start 로 표시를 열고, 시간이 지나거나(자동) 사용자가 클릭해
  ///   스킵하면(Finish — 멱등) OnFinished 가 1회 호출된다.
  /// </summary>
  TGwangSaleShow = class
  strict private
  const
    SHOW_MS = 2600;   // 발표 표시 시간(자동진행까지)
  var
    FHost: IAnimationHost;
    FActive: Boolean;   // 발표 진행 중(입력·렌더 게이팅)
    FTimer: TTimer;

    FOnFinished: TProc;
    procedure TimerTick(Sender: TObject);
  public
    constructor Create(const AHost: IAnimationHost);
    destructor Destroy; override;
    /// <summary>발표를 끝낸다(클릭 스킵·자동진행 공용, 멱등). 진행 중이었으면 OnFinished 를 호출한다.</summary>
    procedure Finish;
    /// <summary>발표 없이 조용히 끈다(판 정리 — OnFinished 는 호출되지 않는다).</summary>
    procedure Reset;
    /// <summary>발표를 시작한다(표시 게이팅 + 자동진행 타이머).</summary>
    procedure Start;
    /// <summary>발표 진행 중인가(입력·렌더·busy 가드).</summary>
    property Active: Boolean read FActive;
    /// <summary>발표 종료 시 1회 호출 — 보드가 다이얼로그 숨김 + 접기 연출 → 플레이 시작을 잇는다.</summary>
    property OnFinished: TProc read FOnFinished write FOnFinished;
  end;

implementation

{$REGION 'TGwangSaleShow'}
constructor TGwangSaleShow.Create(const AHost: IAnimationHost);
begin
  inherited Create;
  FHost := AHost;
  FTimer := TTimer.Create(nil);
  FTimer.Interval := SHOW_MS;
  FTimer.Enabled := False;
  FTimer.OnTimer := TimerTick;
end;

destructor TGwangSaleShow.Destroy;
begin
  FTimer.Free;
  inherited Destroy;
end;

procedure TGwangSaleShow.Start;
begin
  FActive := True;
  FTimer.Enabled := True;
end;

procedure TGwangSaleShow.Finish;
begin
  FTimer.Enabled := False;
  if not FActive then
  begin
    Exit;
  end;

  FActive := False;
  if Assigned(FOnFinished) then
  begin
    FOnFinished();   // 다이얼로그 숨김 + 접기 연출 → 플레이 시작(보드 몫)
  end;
end;

procedure TGwangSaleShow.Reset;
begin
  FTimer.Enabled := False;
  FActive := False;
end;

procedure TGwangSaleShow.TimerTick(Sender: TObject);
begin
  if FHost.GetGameSpeed <= 0 then
  begin
    Exit;   // 일시정지
  end;

  Finish;
end;
{$ENDREGION}

end.
