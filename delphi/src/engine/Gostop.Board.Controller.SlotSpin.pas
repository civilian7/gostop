unit Gostop.Board.Controller.SlotSpin;

// 대전 설정의 슬롯머신 릴 컨트롤러. AI 행마다 타깃 아바타를 뽑아 릴을 돌리고(45ms 스텝, 마지막
// 6스텝은 절반 속도로 감속), 행별 시차를 두고 타깃에 착지시킨다. 릴 표시값(Disp)·회전 여부(Spinning)·
// 확정 타깃(Target)은 보드/대전설정 다이얼로그가 읽는다. 타깃 선정(사람 아바타·기존 타깃 중복 회피)은
// 보드 도메인이라 OnPickTarget 으로 위임받는다. 일시정지는 호스트 GetGameSpeed=0 규약.
// 취소·시작 확정 등 모든 이탈 경로는 Stop/SettleAll 을 호출한다(내부에 다이얼로그 상태 가드 없음).

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  FMX.Types,
  Gostop.Board.Animation,
  Gostop.Board.Avatar.Roster,
  Gostop.Media.Audio;
{$ENDREGION}

type
  /// <summary>슬롯머신 릴(대전 설정) — 스텝·감속·착지·타깃 소유. 시트 도메인(인원/내 행)은 Spin 인자로 받는다.</summary>
  TSlotSpin = class
  strict private
    FHost: IAnimationHost;
    FRoster: TAvatarRoster;               // 아바타 풀(참조 — 소유하지 않음)
    FCount: Integer;                      // 시트 수(마지막 Spin 기준)
    FHumanRow: Integer;                   // 내 시트 행(-1=관전, 마지막 Spin 기준)
    FTarget: array [0 .. 3] of Integer;   // 행별 확정 타깃 아바타(릴이 착지할 값, -1=없음)
    FDisp: array [0 .. 3] of Integer;     // 릴에 현재 표시 중인 아바타
    FRemain: array [0 .. 3] of Integer;   // 남은 스핀 스텝(0=정지)
    FTick: Integer;
    FTimer: TTimer;

    FOnPickTarget: TFunc<Integer>;
    function  GetDisp(const ARow: Integer): Integer;
    function  GetSpinning(const ARow: Integer): Boolean;
    function  GetTarget(const ARow: Integer): Integer;
    procedure TimerTick(Sender: TObject);
  public
    constructor Create(const AHost: IAnimationHost; const ARoster: TAvatarRoster);
    destructor Destroy; override;
    /// <summary>모든 릴·타깃을 초기화한다(표시 -1·정지) — 대전 설정 열기.</summary>
    procedure Clear;
    /// <summary>지정 행의 릴·타깃만 비운다(관전 해제로 그 행이 내 자리가 될 때).</summary>
    procedure ClearRow(const ARow: Integer);
    /// <summary>남은 릴을 즉시 타깃에 착지시키고 멈춘다(시작 확정).</summary>
    procedure SettleAll;
    /// <summary>AI 행에 새 타깃 아바타를 뽑고 릴을 돌린다(AOnlyRow>=0면 그 행만).</summary>
    /// <param name="ACount">시트 수(2~4).</param>
    /// <param name="AHumanRow">내 시트 행(-1=관전 — 전 행이 AI).</param>
    procedure Spin(const ACount, AHumanRow: Integer; const AOnlyRow: Integer = -1);
    /// <summary>스핀을 멈춘다(취소 — 착지 확정 없음).</summary>
    procedure Stop;
    /// <summary>릴에 현재 표시 중인 아바타(-1=없음).</summary>
    property Disp[const ARow: Integer]: Integer read GetDisp;
    /// <summary>이 행의 릴이 아직 돌고 있는가.</summary>
    property Spinning[const ARow: Integer]: Boolean read GetSpinning;
    /// <summary>행별 확정 타깃 아바타(-1=없음) — 시작 확정 시 좌석 배정에 쓴다.</summary>
    property Target[const ARow: Integer]: Integer read GetTarget;
    /// <summary>중복 회피 타깃 선정(사람 아바타·기존 타깃 회피 — 보드 도메인이라 위임).</summary>
    property OnPickTarget: TFunc<Integer> read FOnPickTarget write FOnPickTarget;
  end;

implementation

{$REGION 'TSlotSpin'}
constructor TSlotSpin.Create(const AHost: IAnimationHost; const ARoster: TAvatarRoster);
begin
  inherited Create;
  FHost := AHost;
  FRoster := ARoster;
  FTimer := TTimer.Create(nil);
  FTimer.Interval := 45;   // 릴 1스텝 간격
  FTimer.Enabled := False;
  FTimer.OnTimer := TimerTick;
end;

destructor TSlotSpin.Destroy;
begin
  FTimer.Free;
  inherited Destroy;
end;

procedure TSlotSpin.Clear;
begin
  for var R := Low(FDisp) to High(FDisp) do
  begin
    FTarget[R] := -1;
    FDisp[R] := -1;
    FRemain[R] := 0;
  end;

  FTimer.Enabled := False;
end;

procedure TSlotSpin.ClearRow(const ARow: Integer);
begin
  FTarget[ARow] := -1;
  FRemain[ARow] := 0;
end;

function TSlotSpin.GetDisp(const ARow: Integer): Integer;
begin
  Result := FDisp[ARow];
end;

function TSlotSpin.GetSpinning(const ARow: Integer): Boolean;
begin
  Result := FRemain[ARow] > 0;
end;

function TSlotSpin.GetTarget(const ARow: Integer): Integer;
begin
  Result := FTarget[ARow];
end;

procedure TSlotSpin.SettleAll;
begin
  FTimer.Enabled := False;
  for var R := 0 to FCount - 1 do
  begin
    if (R <> FHumanRow) and (FRemain[R] > 0) then
    begin
      FRemain[R] := 0;
      FDisp[R] := FTarget[R];
    end;
  end;
end;

// 스핀 시작: AI 행에 새 타깃 아바타를 뽑고 릴을 돌린다(AOnlyRow>=0면 그 행만)
procedure TSlotSpin.Spin(const ACount, AHumanRow: Integer; const AOnlyRow: Integer);
begin
  FCount := ACount;
  FHumanRow := AHumanRow;
  FRoster.EnsurePool;
  if FRoster.Pool.Count = 0 then
  begin
    Exit;
  end;

  for var R := 0 to FCount - 1 do
  begin
    if R = FHumanRow then
    begin
      FTarget[R] := -1;
      FRemain[R] := 0;
      Continue;
    end;

    if (AOnlyRow >= 0) and (R <> AOnlyRow) then
    begin
      Continue;
    end;

    FTarget[R] := -1;   // 먼저 비워 중복 회피 계산(OnPickTarget이 Target을 본다)에서 제외
    if Assigned(FOnPickTarget) then
    begin
      FTarget[R] := FOnPickTarget();
    end;

    FDisp[R] := Random(FRoster.Pool.Count);
    FRemain[R] := 14 + R * 5 + Random(4);   // 행마다 시차를 두고 멈춤(예전보다 짧게)
  end;

  FTick := 0;
  FTimer.Enabled := True;
  TGostopAudio.Instance.Play('card_deal');
end;

procedure TSlotSpin.Stop;
begin
  FTimer.Enabled := False;
end;

procedure TSlotSpin.TimerTick(Sender: TObject);
begin
  if FHost.GetGameSpeed <= 0 then
  begin
    Exit;   // 일시정지
  end;

  Inc(FTick);
  var LSpinning := False;
  for var R := 0 to FCount - 1 do
  begin
    if FRemain[R] <= 0 then
    begin
      Continue;
    end;

    // 마지막 6스텝은 절반 속도로 감속(슬롯머신 느낌)
    if (FRemain[R] > 6) or ((FTick and 1) = 0) then
    begin
      Dec(FRemain[R]);
      if FRemain[R] = 0 then
      begin
        FDisp[R] := FTarget[R];   // 타깃에 착지
        TGostopAudio.Instance.Play('card_place');
      end
      else
      begin
        FDisp[R] := (FDisp[R] + 1) mod FRoster.Pool.Count;
      end;
    end;

    if FRemain[R] > 0 then
    begin
      LSpinning := True;
    end;
  end;

  if not LSpinning then
  begin
    FTimer.Enabled := False;
  end;

  FHost.RequestRepaint;
end;
{$ENDREGION}

end.
