unit Gostop.Board.Controller.EffectBanner;

// 효과 배너(쪽·따닥·폭탄·'한장 더~' 등) 큐 + 표시 페이싱 컨트롤러. 배너를 순서대로 하나씩, 사이에
// 짧은 공백(GAP)을 두고 보여준다 — 자체 타이머 소유. 렌더(DrawEffectBanner)는 보드가 Text 를 읽어
// 그린다. 일시정지는 호스트 GetGameSpeed=0 규약을 따른다(애니 매니저·컨트롤러 공통).

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  FMX.Types,
  Gostop.Board.Animation;
{$ENDREGION}

type
  /// <summary>
  ///   효과 배너 큐 + 표시 페이싱. Enqueue 로 쌓인 배너를 SHOW→GAP 리듬으로 하나씩 보여주고,
  ///   큐가 다 비면 OnDrained 를 호출한다(보드가 미뤄둔 정산창 진입을 잇는다 — 완료 연속이라 콜백).
  /// </summary>
  TEffectBanner = class
  strict private
  const
    SHOW_MS = 1500;   // 배너 1건 표시 시간
    GAP_MS = 300;     // 배너 사이 공백(서로 다른 이벤트임을 알 수 있게)
  var
    FHost: IAnimationHost;
    FGap: Boolean;             // 공백 구간 진행 중
    FQueue: TArray<string>;
    FQueueIdx: Integer;
    FText: string;             // 현재 표시 중인 문구('' = 없음)
    FTimer: TTimer;

    FOnDrained: TProc;
    procedure ShowNext;
    procedure TimerTick(Sender: TObject);
  public
    constructor Create(const AHost: IAnimationHost);
    destructor Destroy; override;
    /// <summary>표시·대기·공백 중 하나라도 진행 중인가(정산창 지연 판정용).</summary>
    function  Busy: Boolean;
    /// <summary>배너를 큐에 넣는다. 아무것도 진행 중이 아니면 즉시 표시를 시작한다.</summary>
    procedure Enqueue(const AText: string);
    /// <summary>
    ///   지금 표시 중이던 배너를 끊고 이 배너를 '즉시' 표시한다(현재 동작의 소리·흔들림과 동기를 맞추기
    ///   위함 — 예: 폭탄 소리는 그 순간 나는데 '폭탄!' 배너는 큐 지연으로 늦게 뜨는 문제 해소).
    ///   기존 큐에 남은 배너는 이 배너가 끝난 뒤 이어서 표시된다.
    /// </summary>
    procedure ShowNow(const AText: string);
    /// <summary>표시·큐·타이머를 모두 정리한다(판 전환·타이틀 복귀). OnDrained 는 호출되지 않는다.</summary>
    procedure Reset;
    /// <summary>현재 표시 중인 문구('' = 없음) — 렌더(DrawEffectBanner)가 읽는다.</summary>
    property Text: string read FText;
    /// <summary>큐가 다 비었을 때 1회 호출 — 보드가 미뤄둔 정산창 진입을 잇는다.</summary>
    property OnDrained: TProc read FOnDrained write FOnDrained;
  end;

implementation

{$REGION 'TEffectBanner'}
constructor TEffectBanner.Create(const AHost: IAnimationHost);
begin
  inherited Create;
  FHost := AHost;
  FTimer := TTimer.Create(nil);
  FTimer.Enabled := False;
  FTimer.OnTimer := TimerTick;
end;

destructor TEffectBanner.Destroy;
begin
  FTimer.Free;
  inherited Destroy;
end;

function TEffectBanner.Busy: Boolean;
begin
  Result := (FText <> '') or FGap or (Length(FQueue) > 0) or FTimer.Enabled;
end;

procedure TEffectBanner.Enqueue(const AText: string);
begin
  if AText = '' then
  begin
    Exit;
  end;

  // 지금 아무것도 표시/대기 중이 아니면(빈 큐 + 타이머 꺼짐) 바로 시작, 아니면 큐에 쌓아 순서를 지킴
  var LWasIdle := (FText = '') and (not FGap) and (not FTimer.Enabled);
  FQueue := FQueue + [AText];
  if LWasIdle then
  begin
    ShowNext;
  end;
end;

procedure TEffectBanner.ShowNow(const AText: string);
begin
  if AText = '' then
  begin
    Exit;
  end;

  // 표시 중이던(이전 턴의) 배너를 끊고 이 배너를 즉시 표시 — 소리·흔들림과 같은 순간에 뜨게 한다.
  // FQueue/FQueueIdx(남은 배너)는 그대로 두어, 이 배너 표시가 끝나면 TimerTick→ShowNext 로 이어진다.
  FText := AText;
  FGap := False;
  FTimer.Interval := SHOW_MS;
  FTimer.Enabled := False;
  FTimer.Enabled := True;
  FHost.RequestRepaint;
end;

procedure TEffectBanner.Reset;
begin
  FText := '';
  FQueue := nil;
  FQueueIdx := 0;
  FGap := False;
  FTimer.Enabled := False;
end;

procedure TEffectBanner.ShowNext;
begin
  if FQueueIdx > High(FQueue) then
  begin
    FText := '';
    FQueue := nil;
    FQueueIdx := 0;
    Exit;
  end;

  FText := FQueue[FQueueIdx];
  Inc(FQueueIdx);
  FGap := False;
  FTimer.Interval := SHOW_MS;
  FTimer.Enabled := False;
  FTimer.Enabled := True;
end;

procedure TEffectBanner.TimerTick(Sender: TObject);
begin
  if FHost.GetGameSpeed <= 0 then
  begin
    Exit;   // 일시정지
  end;

  FTimer.Enabled := False;

  if FGap then
  begin
    // 공백 구간이 끝났으면 다음 이벤트 배너를 이어서 표시
    ShowNext;
  end
  else
  begin
    FText := '';
    if FQueueIdx <= High(FQueue) then
    begin
      // 보여줄 배너가 더 있으면 곧바로 잇지 않고 짧은 공백을 둬 서로 다른 이벤트임을 알 수 있게 한다
      FGap := True;
      FTimer.Interval := GAP_MS;
      FTimer.Enabled := True;
    end
    else
    begin
      FQueue := nil;
      FQueueIdx := 0;
      if Assigned(FOnDrained) then
      begin
        FOnDrained();   // 배너가 다 끝났음 — 보드가 미뤄둔 정산창 진입을 잇는다
      end;
    end;
  end;

  FHost.RequestRepaint;
end;
{$ENDREGION}

end.
