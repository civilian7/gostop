unit Gostop.Board.Controller.Countdown;

// 게임종료 팝업 방치 자동진행 카운트다운 컨트롤러. 게임속도(배속)와 무관하게 절대 초(벽시계)로
// 흐르며 — FMX 타이머는 UI가 바쁠 때 틱을 흘리므로 스톱워치 실측으로 뺀다 — 일시정지 구간은
// 기준점을 당겨 제외한다(호스트 GetGameSpeed=0 규약). 만료 시 OnExpired 로 보드가 자동진행을 잇는다.

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Diagnostics,
  FMX.Types,
  Gostop.Board.Animation;
{$ENDREGION}

type
  /// <summary>
  ///   벽시계 기준 카운트다운(자동진행용). Remain 은 정산 다이얼로그가 숫자 축소 애니메이션에 읽고,
  ///   만료 시 OnExpired 가 1회 호출된다(오링→타이틀/아니면 다음 판 결정은 보드 몫 — 완료 연속이라
  ///   콜백). 판 정리·버튼 클릭 등 모든 이탈 경로는 반드시 Stop 을 호출한다(내부 게임 상태 가드 없음).
  /// </summary>
  TAutoAdvanceCountdown = class
  strict private
    FHost: IAnimationHost;
    FLastSec: Double;     // 직전 틱에서 읽은 경과 초(일시정지 구간을 빼기 위함)
    FRemain: Single;      // 남은 시간(초, 실수 — 숫자 축소 애니메이션용)
    FSw: TStopwatch;      // 벽시계(틱 누적이 아니라 실제 경과 시간)
    FTimer: TTimer;

    FOnExpired: TProc;
    procedure TimerTick(Sender: TObject);
  public
    constructor Create(const AHost: IAnimationHost);
    destructor Destroy; override;
    /// <summary>카운트다운 진행 중인가(정산 다이얼로그의 카운트다운 표시 여부).</summary>
    function  Active: Boolean;
    /// <summary>지정 초부터 카운트다운을 시작한다.</summary>
    procedure Start(const ASeconds: Single);
    /// <summary>카운트다운을 중지한다(버튼 클릭·판 정리 — 만료 콜백은 호출되지 않는다).</summary>
    procedure Stop;
    /// <summary>남은 시간(초) — 정산 다이얼로그가 숫자 축소 애니메이션에 읽는다.</summary>
    property Remain: Single read FRemain;
    /// <summary>만료 시 1회 호출 — 보드가 자동진행(타이틀 복귀/다음 판)을 결정한다.</summary>
    property OnExpired: TProc read FOnExpired write FOnExpired;
  end;

implementation

{$REGION 'TAutoAdvanceCountdown'}
constructor TAutoAdvanceCountdown.Create(const AHost: IAnimationHost);
begin
  inherited Create;
  FHost := AHost;
  FTimer := TTimer.Create(nil);
  FTimer.Interval := 16;   // ~60fps(숫자 축소 애니메이션용)
  FTimer.Enabled := False;
  FTimer.OnTimer := TimerTick;
end;

destructor TAutoAdvanceCountdown.Destroy;
begin
  FTimer.Free;
  inherited Destroy;
end;

function TAutoAdvanceCountdown.Active: Boolean;
begin
  Result := FTimer.Enabled;
end;

procedure TAutoAdvanceCountdown.Start(const ASeconds: Single);
begin
  FRemain := ASeconds;
  FSw := TStopwatch.StartNew;
  FLastSec := 0;
  FTimer.Enabled := True;
end;

procedure TAutoAdvanceCountdown.Stop;
begin
  FTimer.Enabled := False;
end;

// 방치 카운트다운 진행. 다 되면 만료 콜백(자동진행은 보드가 결정)
procedure TAutoAdvanceCountdown.TimerTick(Sender: TObject);
begin
  if FHost.GetGameSpeed <= 0 then
  begin
    // 일시정지 — 시간이 흐르지 않게 기준점만 현재로 당겨 둔다
    FLastSec := FSw.Elapsed.TotalSeconds;
    Exit;
  end;

  // 게임속도(배속)와 무관하게 절대 초로 흘러야 함(속도를 올려도 다음 판까지 기다리는
  // 시간이 짧아지지 않게) — 애니메이션과 달리 배속을 곱하지 않는다.
  //
  // 타이머 간격을 그대로 빼면 안 된다. FMX 타이머는 UI가 바쁠 때(AI 연산·리페인트) 틱을
  // 흘려버려서, 16ms씩 누적하면 5초 카운트다운이 실제로는 그보다 오래 걸린다.
  // 스톱워치로 실제 경과 시간을 재서 빼야 표시되는 초가 진짜 초가 된다.
  var LNow := FSw.Elapsed.TotalSeconds;
  FRemain := FRemain - (LNow - FLastSec);
  FLastSec := LNow;
  if FRemain > 0 then
  begin
    FHost.RequestRepaint;
    Exit;
  end;

  FTimer.Enabled := False;
  if Assigned(FOnExpired) then
  begin
    FOnExpired();   // 오링이면 타이틀로, 아니면 다음 판 — 결정은 보드가 한다
  end;
end;
{$ENDREGION}

end.
