unit Gostop.Board.Animation;

// 보드 애니메이션 프레임워크(코어). 단일 타이머로 구동되는 애니메이션 매니저 + 추상 베이스 +
// 범용 애니(지연·진행)만 담는다. 구체 연출(나가리·딜·등장·소품·턴)은 Gostop.Board.Animation.*
// 서브유닛이 이 베이스를 상속해 구현한다. 각 애니는 IAnimationHost 로 보드의 최소 표면에만
// 접근하며, 호스트 주입은 매니저가 Add 에서 1회 수행한다(Started 훅).

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Diagnostics,
  System.Generics.Collections,
  FMX.Types,
  FMX.Graphics;
{$ENDREGION}

type
  /// <summary>
  ///   애니메이션이 보드(호스트)에 요구하는 최소 표면. TGostopBoard 가 구현한다.
  ///   여기에 없는 보드 내부 상태에는 애니가 접근하지 못하도록 의도적으로 좁게 유지한다.
  /// </summary>
  IAnimationHost = interface
    ['{A3F1C2D4-5E6B-4A7C-8D9E-0F1A2B3C4D5E}']
    /// <summary>렌더 대상 Canvas.</summary>
    function GetCanvas: TCanvas;
    /// <summary>애니 속도 배율(0.5~2.0). 매니저가 델타에 곱해 전달하므로 애니는 직접 곱하지 않아도 된다.
    /// 일시정지 중에는 0 을 반환한다 — 매니저가 진행을 멈춰 모든 연출이 함께 정지한다.</summary>
    function GetGameSpeed: Single;
    /// <summary>바닥·더미가 놓이는 중앙 영역(흔들림 오프셋 반영됨).</summary>
    function CenterRegion: TRectF;
    /// <summary>공동 영역(바닥·뒷패가 놓이는 판 중앙, 사람 위까지 확장). 섞기 연출은 이 중앙을 기준으로 한다.</summary>
    function CommonAreaRect: TRectF;
    /// <summary>현재 카드 한 장의 크기.</summary>
    function CardSize: TSizeF;
    /// <summary>흔들기 연출의 현재 좌우 오프셋(px). 고정 표시물은 이 값을 상쇄해 안 떨게 한다.</summary>
    function ShakeOffsetX: Single;
    /// <summary>중심 좌표·각도로 카드 한 장을 그린다(보드의 렌더 프리미티브 위임).</summary>
    procedure DrawCardRotated(const ACenterX, ACenterY, ACardW, ACardH, AAngle: Single; const AAssetId: string; const ABack: Boolean);
    /// <summary>플레이어 패널(아바타·점수·머니 등)을 그린다. 단계형 전체화면 연출의 배경용.</summary>
    procedure DrawPanels;
    /// <summary>딜/보너스에서 카드가 출발하는 뒷패(더미) 중심 좌표.</summary>
    function DealDeckPoint: TPointF;
    /// <summary>화면 흔들림 연출을 시작한다.</summary>
    procedure BeginShakeEffect(const AAmplitude: Single);
    /// <summary>효과음을 재생한다.</summary>
    procedure PlaySound(const AName: string);
    /// <summary>보드에 다시 그리기를 요청한다.</summary>
    procedure RequestRepaint;
  end;

  /// <summary>
  ///   모든 보드 애니메이션의 추상 기반. 시간축(델타 ms)으로 진행하며 스스로 렌더한다.
  ///   생성자는 순수 데이터만 받는다 — 호스트는 매니저가 Add 에서 1회 주입하고 Started 를 부른다
  ///   (애니를 만들 때마다 호스트를 끼워 넣지 않는다).
  /// </summary>
  TBoardAnimation = class abstract
  protected
    FHost: IAnimationHost;
    FDone: Boolean;
    FOnDone: TProc;
    /// <summary>매니저 등록 직후(호스트 연결 후) 1회 호출되는 훅.
    /// 호스트가 필요한 초기화(좌표 계산 등)는 생성자 대신 여기서 한다.</summary>
    procedure Started; virtual;
  public
    constructor Create;
    /// <summary>배속이 이미 반영된 델타(ms)만큼 진행시킨다. 끝나면 FDone 을 True 로 세운다.</summary>
    procedure Update(const ADeltaMs: Single); virtual; abstract;
    /// <summary>현재 진행 상태를 Canvas 에 그린다.</summary>
    procedure Draw; virtual; abstract;
    /// <summary>연출이 끝났는가.</summary>
    property Done: Boolean read FDone;
    /// <summary>연출 완료 시 매니저가 한 번 호출하는 콜백(정산창 진행 등).</summary>
    property OnDone: TProc read FOnDone write FOnDone;
  end;

  /// <summary>
  ///   지속시간 기반 애니의 공통 베이스. 진행도(0~1) 전진·클램프·완료 판정을 공통으로 처리하고,
  ///   하위는 진행 훅(DoProgress)과 렌더만 구현한다 — 애니마다 반복되던 FT/지속시간 보일러플레이트 제거.
  /// </summary>
  TTimedAnimation = class abstract(TBoardAnimation)
  strict private
    FDurationMs: Single;
    FT: Single;   // 진행도 0~1(클램프됨)
  protected
    /// <summary>진행도 갱신 직후 호출되는 훅(진행도 임계 트리거 — 소리·흔들림 등). 기본은 no-op.</summary>
    procedure DoProgress(const AT: Single); virtual;
    /// <summary>진행을 처음부터 다시 시작한다(Restart 류 하위 전용).</summary>
    procedure ResetTime;
  public
    constructor Create(const ADurationMs: Single);
    /// <summary>진행도 0~1.</summary>
    function Progress: Single;
    procedure Update(const ADeltaMs: Single); override; final;
  end;

  /// <summary>
  ///   활성 애니메이션들을 단일 타이머(~60fps)로 함께 구동하는 매니저. 완료된 애니는 OnDone 을
  ///   호출한 뒤 해제한다. 남은 애니가 없으면 타이머를 멈춰 유휴 부하를 없앤다.
  /// </summary>
  TAnimationManager = class
  strict private
    FHost: IAnimationHost;
    FAnims: TObjectList<TBoardAnimation>;
    FTickWatch: TStopwatch;   // 틱 간 실측 경과 시간(명목 Interval 대신 시간축 델타)
    FTimer: TTimer;
    procedure TimerTick(Sender: TObject);
  public
    constructor Create(const AHost: IAnimationHost);
    destructor Destroy; override;
    /// <summary>애니를 등록하고 구동을 시작한다.</summary>
    procedure Add(const AAnim: TBoardAnimation);
    /// <summary>등록된 모든 애니를 그린다(보드의 최상단 렌더 단계에서 호출).</summary>
    procedure DrawAll;
    /// <summary>모든 애니를 즉시 제거한다(판 전환·타이틀 복귀 등).</summary>
    procedure Clear;
    /// <summary>진행 중인 애니가 있는가.</summary>
    function Busy: Boolean;
  end;

  /// <summary>
  ///   지정 시간(초)이 지나면 완료되는 순수 지연 애니(그리는 것 없음). 완료 시 매니저가 OnDone 을
  ///   호출하므로 "N초 뒤 무엇을 하기"를 OnDone 클로저로 선언적으로 표현할 수 있다(개별 타이머 없이).
  ///   아바타 표정 홀드·말풍선 표시 시간 등에 공용으로 쓰인다.
  /// </summary>
  TDelayAnimation = class(TTimedAnimation)
  public
    constructor Create(const ASeconds: Single);
    procedure Draw; override;
  end;

  /// <summary>
  ///   시간 진행만 담당하는 값 제공형 애니(그리는 것 없음 — TShakeAnimation 과 같은 유형). 보드가
  ///   참조를 들고 Progress(0~1)를 읽어 기존 z-순서 그대로 자기 렌더 경로에서 그릴 때 쓴다 —
  ///   개별 TTimer + 진행도 필드 세트를 대체한다. 완료 시 매니저가 OnDone 을 호출한다
  ///   (보드 참조의 nil 처리도 OnDone 클로저에서 한다).
  /// </summary>
  TProgressAnimation = class(TTimedAnimation)
  public
    procedure Draw; override;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

{$REGION 'TBoardAnimation'}
constructor TBoardAnimation.Create;
begin
  inherited Create;
  FDone := False;
end;

procedure TBoardAnimation.Started;
begin
  // 기본은 할 일 없음 — 호스트가 필요한 초기화가 있는 애니만 오버라이드한다
end;
{$ENDREGION}

{$REGION 'TTimedAnimation'}
constructor TTimedAnimation.Create(const ADurationMs: Single);
begin
  inherited Create;
  FDurationMs := Max(ADurationMs, 1.0);
end;

procedure TTimedAnimation.DoProgress(const AT: Single);
begin
  // 기본은 할 일 없음 — 진행도 임계 트리거가 있는 애니만 오버라이드한다
end;

function TTimedAnimation.Progress: Single;
begin
  Result := FT;
end;

procedure TTimedAnimation.ResetTime;
begin
  FT := 0;
  FDone := False;
end;

procedure TTimedAnimation.Update(const ADeltaMs: Single);
begin
  FT := FT + ADeltaMs / FDurationMs;
  if FT >= 1 then
  begin
    FT := 1;
    FDone := True;   // 완료 시 매니저가 OnDone 을 호출한다
  end;

  DoProgress(FT);
end;
{$ENDREGION}

{$REGION 'TAnimationManager'}
constructor TAnimationManager.Create(const AHost: IAnimationHost);
begin
  inherited Create;
  FHost := AHost;
  FAnims := TObjectList<TBoardAnimation>.Create(True);   // OwnsObjects — 완료 시 해제
  FTimer := TTimer.Create(nil);
  FTimer.Interval := 16;   // ~60fps
  FTimer.Enabled := False;
  FTimer.OnTimer := TimerTick;
end;

destructor TAnimationManager.Destroy;
begin
  FTimer.Free;
  FAnims.Free;
  inherited;
end;

procedure TAnimationManager.Add(const AAnim: TBoardAnimation);
begin
  // 호스트 주입은 여기 한 곳에서만 한다 — 등록 직후 Started 훅으로 호스트 의존 초기화를 잇는다
  AAnim.FHost := FHost;
  AAnim.Started;
  FAnims.Add(AAnim);
  if not FTimer.Enabled then
  begin
    FTickWatch := TStopwatch.StartNew;   // 첫 틱 델타의 기준점(유휴 구간이 델타에 섞이지 않게)
    FTimer.Enabled := True;
  end;
end;

procedure TAnimationManager.Clear;
begin
  FAnims.Clear;
  FTimer.Enabled := False;
end;

function TAnimationManager.Busy: Boolean;
begin
  Result := FAnims.Count > 0;
end;

procedure TAnimationManager.DrawAll;
begin
  for var I := 0 to FAnims.Count - 1 do
  begin
    FAnims[I].Draw;
  end;
end;

procedure TAnimationManager.TimerTick(Sender: TObject);
begin
  if FAnims.Count = 0 then
  begin
    FTimer.Enabled := False;
    Exit;
  end;

  // 일시정지(속도 0) 중에는 진행을 멈춘다. 기준점은 계속 갱신해 재개 시 정지 시간이 델타로 튀지 않게 한다
  var LSpeed := FHost.GetGameSpeed;
  if LSpeed <= 0 then
  begin
    FTickWatch := TStopwatch.StartNew;
    Exit;
  end;

  // 명목 Interval(16ms) 대신 틱 간 실측 경과 시간을 델타로 쓴다 — 무거운 프레임·타이머 경합으로
  // 틱이 밀려도 애니메이션이 실제 시간축을 따라간다(늘어짐 방지). 디버그 정지 등 비정상 간격은 클램프.
  var LElapsedMs := EnsureRange(FTickWatch.Elapsed.TotalMilliseconds, 1.0, 100.0);
  FTickWatch := TStopwatch.StartNew;

  // 배속을 여기서 한 번 곱해 전달하면 각 애니는 순수 진행만 신경 쓰면 된다
  var LDelta: Single := LElapsedMs * LSpeed;

  // 완료 애니는 즉시 해제하지 않고 목록에서만 뺀다(Extract) — 같은 틱의 후속 Update/조회
  // (예: 흔들기 완료 직후 턴 애니 스테이지 전환이 ShakeOffsetX 를 경유해 완료된 shake 를 읽는 경로)가
  // 보드 참조 필드를 통해 이 객체에 닿아도 안전하도록, 해제는 완료 콜백까지 끝난 뒤로 미룬다.
  // 콜백도 순회 밖에서 일괄 호출한다 — 콜백(새 판 시작 등)이 Clear/Add 로 FAnims 를 재진입
  // 변형해도 순회 인덱스가 어긋나지 않도록(범위 예외 방지).
  var LDoneAnims: TArray<TBoardAnimation>;
  for var I := FAnims.Count - 1 downto 0 do
  begin
    var LAnim := FAnims[I];
    LAnim.Update(LDelta);
    if LAnim.Done then
    begin
      FAnims.Extract(LAnim);   // 소유권만 회수(해제 안 함) — Extract 는 OwnsObjects 를 우회한다
      LDoneAnims := LDoneAnims + [LAnim];
    end;
  end;

  // 완료 콜백 일괄 호출. 보드 OnDone 규약: 첫 줄에서 자기 참조 필드를 nil 한 뒤 후속 흐름을 잇는다
  for var LAnim in LDoneAnims do
  begin
    if Assigned(LAnim.OnDone) then
    begin
      LAnim.OnDone();
    end;
  end;

  // 이제야 해제 — 콜백 시점까지 객체가 유효했으므로 틱 내 댕글링 창이 없다.
  // (콜백이 FAnimMgr.Clear 를 불러도 완료 애니는 이미 목록 밖이라 이중 해제 없음)
  for var LAnim in LDoneAnims do
  begin
    LAnim.Free;
  end;

  FHost.RequestRepaint;

  if FAnims.Count = 0 then
  begin
    FTimer.Enabled := False;
  end;
end;
{$ENDREGION}

{$REGION 'TDelayAnimation'}
constructor TDelayAnimation.Create(const ASeconds: Single);
begin
  inherited Create(ASeconds * 1000);
end;

procedure TDelayAnimation.Draw;
begin
  // 그리는 것 없음 — 시간만 잰다
end;
{$ENDREGION}

{$REGION 'TProgressAnimation'}
procedure TProgressAnimation.Draw;
begin
  // 값 제공형 — 그리는 것 없음
end;
{$ENDREGION}


end.
