unit Gostop.Board.Animation;

// 보드 애니메이션 프레임워크. Gostop.Board 가 비대해져(1만 줄+) 개별 연출마다 타이머·시작·틱·
// 렌더 세트를 중복 보유하던 것을, 단일 타이머로 구동되는 애니메이션 매니저 + 추상 애니 클래스로
// 분리한다. 각 애니는 IAnimationHost 로 보드의 최소 표면(Canvas·좌표·카드 렌더·배속 등)에만
// 접근하므로 보드 내부 필드에 강결합되지 않는다. 첫 입주자는 나가리(무승부) 연출.

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.UITypes,
  System.Diagnostics,
  System.Generics.Collections,
  FMX.Types,
  FMX.Graphics,
  Gostop.Cards,
  Gostop.Board.Layout;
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

  /// <summary>모든 보드 애니메이션의 추상 기반. 시간축(델타 ms)으로 진행하며 스스로 렌더한다.</summary>
  TBoardAnimation = class abstract
  protected
    FHost: IAnimationHost;
    FDone: Boolean;
    FOnDone: TProc;
  public
    constructor Create(const AHost: IAnimationHost);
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

  /// <summary>나가리 던지기 렌더에 쓰는 먹은 패 한 장의 스냅샷(출발=좌석 아바타, 도착=중앙 바닥).</summary>
  TNagariCard = record
    AssetId: string;
    FromX: Single;   // 출발 중심(좌석 아바타)
    FromY: Single;
    ToX: Single;     // 도착 중심(중앙 바닥에 흩뿌려짐)
    ToY: Single;
    Delay: Single;   // 던지기 시작 지연(정규화 진행도 0~NAGARI_THROW_WINDOW)
    Rot: Single;     // 도착 시 회전각(도)
  end;

  /// <summary>
  ///   나가리(무승부) 연출. 시작 시 받은 '먹은 패' 스냅샷들을 각 좌석 아바타에서 중앙 바닥으로
  ///   시차를 두고 우르르 던져 쌓은 뒤, 가운데 '나가리' 붉은 도장이 크게 나타나 제 크기로
  ///   정착(쾅)하며 화면을 흔든다. 좌표 스냅샷만 받으므로 게임 상태에 의존하지 않는 자기완결형.
  /// </summary>
  TNagariAnimation = class(TBoardAnimation)
  strict private
    FT: Single;                  // 진행도 0~1
    FCards: TArray<TNagariCard>;
    FStamped: Boolean;           // 쾅 시점(흔들림·소리)을 한 번만 발동
    procedure DrawThrownCards;
    procedure DrawStamp;
  public
    constructor Create(const AHost: IAnimationHost; const ACards: TArray<TNagariCard>);
    procedure Update(const ADeltaMs: Single); override;
    procedure Draw; override;
  end;

  /// <summary>
  ///   딜 직전 셔플 연출. 바닥 중앙에 뒷면 카드 다발을 무작위 위치·각도로 짧은 주기마다 재배치하며
  ///   잠시 보여줘 '섞는' 느낌을 준다. 단계형 전체화면(PaintGame 이 이 단계에서 Exit)으로, 배경
  ///   패널까지 스스로 그린다. 게임 데이터에 의존하지 않는 자기완결형.
  /// </summary>
  TShuffleAnimation = class(TBoardAnimation)
  strict private
    FElapsed: Single;            // 전체 경과(초)
    FFlicker: Single;            // 다음 재배치까지 남은 시간(초)
    FPts: TArray<TPointF>;       // 카드별 무작위 위치
    FAngles: TArray<Single>;     // 카드별 무작위 각도
    procedure RandomizeLayout;
  public
    constructor Create(const AHost: IAnimationHost);
    procedure Update(const ADeltaMs: Single); override;
    procedure Draw; override;
  end;

  /// <summary>딜 애니메이션에서 카드 한 장의 착지 정보(Board 가 좌표·각도·스케일을 계산해 채운다).</summary>
  TDealFly = record
    Target: TPointF;     // 착지 지점(중심)
    Card: THwatuCard;    // 바닥 카드의 앞면 표시용(손패는 미사용)
    IsFloor: Boolean;    // True=바닥, False=손패(뒷면)
    Reveal: Boolean;     // True면 바닥패가 앞면으로 착지(4인은 1장만 True)
    Pos: TSeatPos;       // 손패 대상 자리
    Angle: Single;       // 착지 각도(좌/우 자리는 90/270)
    Scale: Single;       // 카드 크기 배율
  end;

  /// <summary>
  ///   딜(패 돌리기) 연출. Board 가 계산한 착지 정보 배열을 받아, 뒷패 더미에서 한 장씩 각 목적지로
  ///   ease-out 비행시켜 순서대로 착지시킨다(공개 바닥패는 중간에 앞면으로 플립). 단계형 전체화면.
  /// </summary>
  TDealAnimation = class(TBoardAnimation)
  strict private
    FFlies: TArray<TDealFly>;
    FLanded: Integer;            // 착지 완료 장수
    FT: Single;                  // 현재 카드 비행 진행(0~1)
  public
    constructor Create(const AHost: IAnimationHost; const AFlies: TArray<TDealFly>);
    procedure Update(const ADeltaMs: Single); override;
    procedure Draw; override;
  end;

  /// <summary>
  ///   화면 흔들기 연출(값 제공형). 스스로 그리는 것은 없고 현재 좌우 오프셋(OffsetX)만 제공하며,
  ///   그 값을 CenterRegion·배너·나가리 도장 등이 참조해 함께 떨린다. 감쇠 사인파로 진폭이 0으로
  ///   수렴한다. 진행 중 다시 시작되면 Restart 로 처음부터 다시 흔든다.
  /// </summary>
  TShakeAnimation = class(TBoardAnimation)
  strict private
    FT: Single;                  // 진행도 0~1(1=정지)
    FAmp: Single;                // 진폭 배율(흔들기 1.0, 폭탄 등은 더 크게)
  public
    constructor Create(const AHost: IAnimationHost; const AAmplitude: Single);
    procedure Restart(const AAmplitude: Single);
    function OffsetX: Single;     // 현재 좌우 오프셋(px)
    procedure Update(const ADeltaMs: Single); override;
    procedure Draw; override;     // 그리는 것 없음(no-op)
  end;

  /// <summary>새 도전자 등장 연출에서 아바타 한 명의 스냅샷(도착 좌석 사각형·비트맵·등장 방향).</summary>
  TSeatEntrant = record
    Bmp: TBitmap;        // 등장하는 아바타(보드 풀 참조 — 소유하지 않음)
    Target: TRectF;      // 도착할 좌석 아바타 사각형
    FromLeft: Boolean;   // True=화면 왼쪽 밖에서, False=오른쪽 밖에서 등장
  end;

  /// <summary>
  ///   오링(파산)된 상대 자리에 새 캐릭터가 등장하는 연출. 도전자를 한 명씩 순차로 소개한다 —
  ///   화면 밖에서 중앙으로 큰 그림으로 입장(+'선수 입장~' 안내) → 1초 대기 → 빈 좌석으로 축소 이동.
  ///   2명이면 이 소개를 두 번 반복하고, 이미 도착한 도전자는 자기 자리에 계속 유지한다. 딤 배경을
  ///   스스로 그리는 오버레이형이며, 좌표·비트맵 스냅샷만 받아 게임 상태에 의존하지 않는 자기완결형.
  ///   완료 시 매니저가 OnDone 을 호출하면 보드가 매치 필드 리셋 + 다음 판 진입(도메인)을 처리한다.
  /// </summary>
  TSeatEntranceAnimation = class(TBoardAnimation)
  strict private
    FElapsed: Single;                  // 전체 경과(ms) — 도전자 1명당 ENTRANCE_PER_MS 씩 순차 소비
    FBounds: TRectF;                   // 보드 전체 영역(딤·중앙 대형·화면 밖 시작점 기준)
    FEntrants: TArray<TSeatEntrant>;
    function  LargeRect: TRectF;                                    // 중앙 대형 아바타 사각형
    procedure DrawAvatar(const ARect: TRectF; const ABmp: TBitmap); // 테두리 포함 아바타 1장
    procedure DrawMessage(const AAlpha: Single);                    // '선수 입장~'(중앙 대형 아래)
    procedure DrawCurrent(const AIndex: Integer; const ALocalMs: Single);
  public
    constructor Create(const AHost: IAnimationHost; const ABounds: TRectF; const AEntrants: TArray<TSeatEntrant>);
    procedure Update(const ADeltaMs: Single); override;
    procedure Draw; override;
  end;

  /// <summary>
  ///   지정 시간(초)이 지나면 완료되는 순수 지연 애니(그리는 것 없음). 완료 시 매니저가 OnDone 을
  ///   호출하므로 "N초 뒤 무엇을 하기"를 OnDone 클로저로 선언적으로 표현할 수 있다(개별 타이머 없이).
  ///   아바타 표정 홀드·말풍선 표시 시간 등에 공용으로 쓰인다.
  /// </summary>
  TDelayAnimation = class(TBoardAnimation)
  strict private
    FRemainMs: Single;
  public
    constructor Create(const ASeconds: Single);
    procedure Update(const ADeltaMs: Single); override;
    procedure Draw; override;
  end;

  /// <summary>
  ///   시간 진행만 담당하는 값 제공형 애니(그리는 것 없음 — TShakeAnimation 과 같은 유형). 보드가
  ///   참조를 들고 Progress(0~1)를 읽어 기존 z-순서 그대로 자기 렌더 경로에서 그릴 때 쓴다 —
  ///   개별 TTimer + 진행도 필드 세트를 대체한다. 완료 시 매니저가 OnDone 을 호출한다
  ///   (보드 참조의 nil 처리도 OnDone 클로저에서 한다).
  /// </summary>
  TProgressAnimation = class(TBoardAnimation)
  strict private
    FDurationMs: Single;
    FElapsedMs: Single;
  public
    constructor Create(const ADurationMs: Single);
    /// <summary>진행도 0~1.</summary>
    function Progress: Single;
    procedure Update(const ADeltaMs: Single); override;
    procedure Draw; override;
  end;

  /// <summary>
  ///   정산창 머니 카운트 연출(값 제공형 — 그리는 것 없음). 대기(초, 배속 무관) 후 900ms(배속 반영)
  ///   동안 진행도가 0→1로 차오르며, 진행 중 일정 간격(배속 무관)으로 동전 소리를 낸다. 정산창의
  ///   모든 줄이 이 하나의 진행도를 공유해 동시 시작·종료된다. 완료 시 매니저가 OnDone 을 호출한다
  ///   (보드가 자동진행 카운트다운·버튼 활성화를 그때 켠다).
  /// </summary>
  TMoneyCountAnimation = class(TBoardAnimation)
  strict private
    FDelayRemain: Single;   // 카운트 시작 전 남은 대기(초, 배속 무관)
    FT: Single;             // 진행도 0~1(배속 반영)
    FTickAcc: Single;       // 동전 소리 간격 누적(초, 배속 무관)
  public
    constructor Create(const AHost: IAnimationHost; const ADelaySeconds: Single);
    /// <summary>진행도 0~1.</summary>
    function Progress: Single;
    procedure Update(const ADeltaMs: Single); override;
    procedure Draw; override;
  end;

  /// <summary>
  ///   국진 → 쌍피 이동 연출. 정산이 국진을 쌍피로 해석했을 때 획득 더미 안에서 열끗 무리 → 피 무리로
  ///   한 장이 떠올라 날아간다. 좌표·에셋을 시작 시 스냅샷하는 자기완결형. z-순서(획득 더미 위·효과
  ///   배너 아래)를 지켜야 하므로 매니저의 최상단 DrawAll 에서는 그리지 않고(Draw 는 no-op), 보드가
  ///   자기 렌더 경로의 원래 위치에서 DrawFlying 을 부른다. Seat/PileIndex 는 보드가 더미 렌더에서
  ///   이동 중인 카드를 빼는(skip) 판정에 쓴다.
  /// </summary>
  TGukjinMoveAnimation = class(TBoardAnimation)
  strict private
    FT: Single;            // 진행도 0~1
    FSeat: TSeatPos;       // 이동 중인 자리(물리)
    FPileIndex: Integer;   // Captured 안에서의 국진 인덱스(더미 렌더에서 뺄 대상)
    FFrom: TRectF;         // 열끗 자리
    FTo: TRectF;           // 피 자리
    FAssetId: string;      // 국진 카드 에셋(시작 시 스냅샷)
  public
    constructor Create(const AHost: IAnimationHost; const ASeat: TSeatPos; const APileIndex: Integer;
      const AFrom, ATo: TRectF; const AAssetId: string);
    /// <summary>이동 중인 국진 한 장을 그린다(보드 렌더 경로의 원래 z-순서 위치에서 호출).</summary>
    procedure DrawFlying;
    procedure Update(const ADeltaMs: Single); override;
    procedure Draw; override;
    /// <summary>Captured 안에서의 국진 인덱스 — 보드가 더미 렌더에서 이 카드를 뺀다.</summary>
    property PileIndex: Integer read FPileIndex;
    /// <summary>이동 중인 자리(물리).</summary>
    property Seat: TSeatPos read FSeat;
  end;

  /// <summary>
  ///   4인 협상에서 빠지는(포기/광 판매) 자리의 손패가 뒷패 더미로 빨려들어가는 연출. 카드별 출발점·
  ///   각도를 시작 시 스냅샷하고, 도착점(뒷패 위치)은 흔들림 오프셋이 반영된 호스트 CenterRegion 에서
  ///   매 프레임 계산한다. 보드가 배경(자리·중앙·패널)과 안내 라벨을 그리는 전체화면 단계 안에서
  ///   쓰이므로 Draw 는 no-op 이고 보드가 그 단계에서 DrawCards 를 부른다.
  /// </summary>
  TSitOutFoldAnimation = class(TBoardAnimation)
  strict private
    FT: Single;                  // 진행도 0~1
    FFrom: TArray<TPointF>;      // 카드별 출발점
    FAngle: TArray<Single>;      // 카드별 출발 각도
  public
    constructor Create(const AHost: IAnimationHost; const AFrom: TArray<TPointF>; const AAngle: TArray<Single>);
    /// <summary>날아가는 손패들을 그린다(보드의 접기 단계 화면에서 호출).</summary>
    procedure DrawCards;
    procedure Update(const ADeltaMs: Single); override;
    procedure Draw; override;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Math.Vectors,
  Gostop.Canvas.Helper,
  Gostop.Fonts,
  Gostop.Palette;
{$ENDREGION}

const
  // 나가리 연출 타이밍(진행도 FT 0~1 기준). 총 지속은 NAGARI_DURATION_MS(배속 미적용 기준).
  NAGARI_DURATION_MS = 1500.0;
  NAGARI_THROW_WINDOW = 0.34;   // 카드들이 던져지기 시작하는 시차 창(정규화) — 이 안에서 우르르 출발
  NAGARI_FLY_T = 0.26;          // 카드 한 장이 아바타→중앙으로 날아가는 소요(정규화)
  // 마지막 카드 도착 = THROW_WINDOW + FLY_T = 0.60. 그 뒤 도장을 찍는다.
  NAGARI_STAMP_IN_T = 0.62;     // '나가리' 도장이 나타나기 시작하는 진행도
  NAGARI_STAMP_SET_T = 0.82;    // 도장이 제 크기로 정착(쾅)하는 진행도 — 이때 흔들림·소리

  // 셔플 연출 타이밍(초 단위, 배속은 매니저가 델타에 반영).
  SHUFFLE_DURATION_SECONDS = 1.1;   // 셔플 연출 총 길이
  SHUFFLE_FLICKER_SECONDS = 0.14;   // 카드 다발 재배치 주기
  SHUFFLE_CARD_COUNT = 12;          // 흩어져 보일 카드 장수

  // 흔들기 연출.
  SHAKE_DURATION_MS = 700.0;        // 진동 지속 시간
  SHAKE_CYCLES = 4.0;               // 지속 시간 동안의 좌우 왕복 횟수
  SHAKE_AMP_RATIO = 0.34;           // 진폭 = 카드 폭 × 이 비율(High-DPI에서도 비율 유지)

  // 새 도전자 등장 연출(도전자 1명당 3구간을 순차 진행).
  ENTRANCE_CENTER_IN_MS = 400.0;    // 화면 밖 → 중앙 대형 슬라이드-인
  ENTRANCE_HOLD_MS = 1000.0;        // 중앙에서 '선수 입장~' 대기(1초)
  ENTRANCE_TO_SEAT_MS = 500.0;      // 중앙 대형 → 빈 좌석 축소 이동
  ENTRANCE_PER_MS = 1900.0;         // 도전자 1명당 총 시간(위 3구간 합)
  ENTRANCE_LARGE_RATIO = 0.42;      // 중앙 대형 아바타 크기 = min(보드폭,높이) × 이 비율

  // 국진 → 쌍피 이동 연출.
  GUKJIN_MOVE_MS = 620.0;           // 열끗 무리 → 피 무리 비행 시간

  // 4인 접기(포기/광 판매로 빠지는 자리) 연출.
  FOLD_DURATION_MS = 750.0;         // 손패가 뒷패로 합쳐지는 데 걸리는 시간
  FOLD_STAGGER = 0.65;              // 카드 간 출발 시차(0=동시, 1=완전 순차)

  // 정산창 머니 카운트 연출.
  MONEY_COUNT_MS = 900.0;           // 금액이 차오르는/깎이는 총 시간(배속 반영)
  MONEY_TICK_INTERVAL = 0.09;       // 카운트 중 동전 소리 간격(초, 배속 무관)

{$REGION 'TBoardAnimation'}
constructor TBoardAnimation.Create(const AHost: IAnimationHost);
begin
  inherited Create;
  FHost := AHost;
  FDone := False;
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

  // 완료 콜백은 순회를 마친 뒤 일괄 호출한다 — 콜백(새 판 시작 등)이 Clear/Add 로 FAnims 를
  // 재진입 변형해도 순회 중 인덱스가 어긋나지 않도록(범위 예외 방지)
  var LCallbacks: TArray<TProc>;
  for var I := FAnims.Count - 1 downto 0 do
  begin
    var LAnim := FAnims[I];
    LAnim.Update(LDelta);
    if LAnim.Done then
    begin
      if Assigned(LAnim.OnDone) then
      begin
        LCallbacks := LCallbacks + [LAnim.OnDone];
      end;

      FAnims.Delete(I);   // OwnsObjects → 애니 객체 해제
    end;
  end;

  for var LCallback in LCallbacks do
  begin
    LCallback();   // 정산창 진행 등 후속 흐름(해제된 애니를 참조하지 않는다)
  end;

  FHost.RequestRepaint;

  if FAnims.Count = 0 then
  begin
    FTimer.Enabled := False;
  end;
end;
{$ENDREGION}

{$REGION 'TNagariAnimation'}
constructor TNagariAnimation.Create(const AHost: IAnimationHost; const ACards: TArray<TNagariCard>);
begin
  inherited Create(AHost);
  FCards := ACards;
  FT := 0;
  FStamped := False;
end;

procedure TNagariAnimation.Update(const ADeltaMs: Single);
begin
  FT := FT + ADeltaMs / NAGARI_DURATION_MS;

  // 도장이 정착하는 순간: 화면을 흔들고 무승부 소리를 낸다(한 번만)
  if (not FStamped) and (FT >= NAGARI_STAMP_SET_T) then
  begin
    FStamped := True;
    FHost.BeginShakeEffect(1.4);
    FHost.PlaySound('draw');
  end;

  if FT >= 1 then
  begin
    FT := 1;
    FDone := True;
  end;
end;

// 먹은 패를 각 좌석 아바타(출발)에서 중앙 바닥(도착)으로 시차를 두고 날려 그린다.
// 아직 던질 차례가 안 된 카드(로컬 진행 <=0)는 그리지 않는다(원본 먹은패 더미가 그 자리에 있음).
procedure TNagariAnimation.DrawThrownCards;
begin
  var LCS := FHost.CardSize;
  for var I := 0 to High(FCards) do
  begin
    var LCard := FCards[I];
    var LP := (FT - LCard.Delay) / NAGARI_FLY_T;
    if LP <= 0 then
    begin
      Continue;
    end;

    if LP > 1 then
    begin
      LP := 1;
    end;

    var LEase := 1 - Sqr(1 - LP);   // ease-out(빠르게 날아가 부드럽게 안착)
    var LX := LCard.FromX + (LCard.ToX - LCard.FromX) * LEase;
    var LY := LCard.FromY + (LCard.ToY - LCard.FromY) * LEase;
    FHost.DrawCardRotated(LX, LY, LCS.Width, LCS.Height, LCard.Rot * LEase, LCard.AssetId, False);
  end;
end;

// 가운데 '나가리' 붉은 인주 도장. 큰 크기로 나타나 제 크기로 감속하며 정착한다.
procedure TNagariAnimation.DrawStamp;
begin
  if FT < NAGARI_STAMP_IN_T then
  begin
    Exit;
  end;

  var LS := (FT - NAGARI_STAMP_IN_T) / (NAGARI_STAMP_SET_T - NAGARI_STAMP_IN_T);
  if LS > 1 then
  begin
    LS := 1;
  end;

  var LScale := 1.0 + Sqr(1 - LS) * 1.1;   // 2.1배 → 1.0배로 감속
  var LAlpha := LS;                        // 등장하며 서서히 진해짐

  var LCanvas := FHost.GetCanvas;
  var LCen := FHost.CenterRegion;
  var LCx := (LCen.Left + LCen.Right) / 2 - FHost.ShakeOffsetX;   // 도장은 흔들림에 같이 떨지 않게 상쇄
  var LCy := (LCen.Top + LCen.Bottom) / 2;
  var LR0 := System.Math.Min(LCen.Width, LCen.Height) * 0.30;

  var LSaved := LCanvas.Matrix;
  var LMatrix := TMatrix.CreateTranslation(-LCx, -LCy) *
    TMatrix.CreateScaling(LScale, LScale) *
    TMatrix.CreateRotation(DegToRad(-8)) *
    TMatrix.CreateTranslation(LCx, LCy);
  LCanvas.SetMatrix(LMatrix * LSaved);
  try
    var LOuter := RectF(LCx - LR0, LCy - LR0, LCx + LR0, LCy + LR0);
    var LInner := RectF(LCx - LR0 * 0.80, LCy - LR0 * 0.80, LCx + LR0 * 0.80, LCy + LR0 * 0.80);
    var LFillAlpha := Round(LAlpha * $42);
    var LLineAlpha := Round(LAlpha * $FF);
    var LLineColor := TAlphaColor((Cardinal(LLineAlpha) shl 24) or TPalette.StampLineRgb);

    LCanvas.FillCircle(LOuter, TAlphaColor((Cardinal(LFillAlpha) shl 24) or TPalette.StampFillRgb));
    LCanvas.StrokeCircle(LOuter, LLineColor, System.Math.Max(3.0, LR0 * 0.06));
    LCanvas.StrokeCircle(LInner, LLineColor, System.Math.Max(2.0, LR0 * 0.03));

    LCanvas.Fill.Kind := TBrushKind.Solid;
    LCanvas.Fill.Color := TAlphaColor((Cardinal(LLineAlpha) shl 24) or TPalette.StampTextRgb);
    TGostopFonts.Apply(LCanvas, LR0 * 0.42, True);
    LCanvas.FillText(LOuter, '나가리', False, 1, [], TTextAlign.Center, TTextAlign.Center);
  finally
    LCanvas.SetMatrix(LSaved);
  end;
end;

procedure TNagariAnimation.Draw;
begin
  DrawThrownCards;
  DrawStamp;
end;
{$ENDREGION}

{$REGION 'TShuffleAnimation'}
constructor TShuffleAnimation.Create(const AHost: IAnimationHost);
begin
  inherited Create(AHost);
  FElapsed := 0;
  FFlicker := 0;
  RandomizeLayout;
end;

// 카드 다발이 뭉쳐 보이도록 좁은 반경 안에서 무작위 위치·각도로 재배치한다.
procedure TShuffleAnimation.RandomizeLayout;
begin
  var LCen := FHost.CenterRegion;
  var LCS := FHost.CardSize;
  var LMidX := (LCen.Left + LCen.Right) / 2;
  var LMidY := (LCen.Top + LCen.Bottom) / 2;
  var LSpreadX := LCS.Width * 0.55;
  var LSpreadY := LCS.Height * 0.45;
  SetLength(FPts, SHUFFLE_CARD_COUNT);
  SetLength(FAngles, SHUFFLE_CARD_COUNT);
  for var I := 0 to SHUFFLE_CARD_COUNT - 1 do
  begin
    FPts[I] := PointF(LMidX + (Random - 0.5) * LSpreadX, LMidY + (Random - 0.5) * LSpreadY);
    FAngles[I] := Random * 50 - 25;   // -25~+25도, 흐트러진 느낌
  end;
end;

procedure TShuffleAnimation.Update(const ADeltaMs: Single);
begin
  var LDt := ADeltaMs / 1000;   // 초 단위(매니저가 배속을 이미 반영)
  FElapsed := FElapsed + LDt;
  FFlicker := FFlicker + LDt;
  if FFlicker >= SHUFFLE_FLICKER_SECONDS then
  begin
    FFlicker := 0;
    RandomizeLayout;
    FHost.PlaySound('card_flip');
  end;

  if FElapsed >= SHUFFLE_DURATION_SECONDS then
  begin
    FDone := True;
  end;
end;

procedure TShuffleAnimation.Draw;
begin
  FHost.DrawPanels;   // 단계형 전체화면 — 배경 패널까지 스스로 그린다

  var LCS := FHost.CardSize;
  for var I := 0 to High(FPts) do
  begin
    FHost.DrawCardRotated(FPts[I].X, FPts[I].Y, LCS.Width * 0.6, LCS.Height * 0.6, FAngles[I], '', True);
  end;
end;
{$ENDREGION}

{$REGION 'TDealAnimation'}
constructor TDealAnimation.Create(const AHost: IAnimationHost; const AFlies: TArray<TDealFly>);
begin
  inherited Create(AHost);
  FFlies := AFlies;
  FLanded := 0;
  FT := 0;
end;

procedure TDealAnimation.Update(const ADeltaMs: Single);
begin
  // 원본: 틱(16ms)마다 진행 0.22×배속. 매니저 ADeltaMs=16×배속이므로 동일하게 환산.
  FT := FT + 0.22 * ADeltaMs / 16;
  if FT >= 1 then
  begin
    FT := 0;
    Inc(FLanded);
    FHost.PlaySound('card_place');
    if FLanded >= Length(FFlies) then
    begin
      FDone := True;
    end;
  end;
end;

procedure TDealAnimation.Draw;
begin
  FHost.DrawPanels;   // 딜 중에도 아바타·정보 패널 유지

  var LCS := FHost.CardSize;
  var LDeckPt := FHost.DealDeckPoint;

  // 뒷패 스택(뒷면 겹침)
  for var I := 2 downto 0 do
  begin
    FHost.DrawCardRotated(LDeckPt.X - I * 2, LDeckPt.Y - I * 2, LCS.Width * 0.8, LCS.Height * 0.8, 0, '', True);
  end;

  // 착지한 카드
  for var I := 0 to FLanded - 1 do
  begin
    var LF := FFlies[I];
    FHost.DrawCardRotated(LF.Target.X, LF.Target.Y, LCS.Width * LF.Scale, LCS.Height * LF.Scale, LF.Angle,
      LF.Card.AssetId, not (LF.IsFloor and LF.Reveal));
  end;

  // 비행 중 카드(뒷패 → 착지 지점, ease-out. 공개되는 바닥 카드만 중간에 앞면으로 플립)
  if FLanded <= High(FFlies) then
  begin
    var LF := FFlies[FLanded];
    var LE := 1 - Sqr(1 - FT);
    var LX := LDeckPt.X + (LF.Target.X - LDeckPt.X) * LE;
    var LY := LDeckPt.Y + (LF.Target.Y - LDeckPt.Y) * LE;
    var LBack := (not LF.IsFloor) or (not LF.Reveal) or (FT < 0.5);
    FHost.DrawCardRotated(LX, LY, LCS.Width * LF.Scale, LCS.Height * LF.Scale, LF.Angle * LE, LF.Card.AssetId, LBack);
  end;
end;
{$ENDREGION}

{$REGION 'TShakeAnimation'}
constructor TShakeAnimation.Create(const AHost: IAnimationHost; const AAmplitude: Single);
begin
  inherited Create(AHost);
  FAmp := AAmplitude;
  FT := 0;
end;

procedure TShakeAnimation.Restart(const AAmplitude: Single);
begin
  FAmp := AAmplitude;
  FT := 0;
  FDone := False;
end;

// 감쇠 사인파 — 왕복하며 진폭이 0으로 수렴한다.
function TShakeAnimation.OffsetX: Single;
begin
  if FT >= 1 then
  begin
    Exit(0);
  end;

  var LAmp := FHost.CardSize.Width * SHAKE_AMP_RATIO * FAmp * (1 - FT);
  Result := LAmp * Sin(FT * 2 * Pi * SHAKE_CYCLES);
end;

procedure TShakeAnimation.Update(const ADeltaMs: Single);
begin
  FT := FT + ADeltaMs / SHAKE_DURATION_MS;
  if FT >= 1 then
  begin
    FT := 1;   // 오프셋 0으로 복귀
    FDone := True;
  end;
end;

procedure TShakeAnimation.Draw;
begin
  // 그리는 것 없음 — OffsetX 값만 제공한다
end;
{$ENDREGION}

{$REGION 'TSeatEntranceAnimation'}
constructor TSeatEntranceAnimation.Create(const AHost: IAnimationHost; const ABounds: TRectF; const AEntrants: TArray<TSeatEntrant>);
begin
  inherited Create(AHost);
  FBounds := ABounds;
  FEntrants := AEntrants;
  FElapsed := 0;
end;

procedure TSeatEntranceAnimation.Update(const ADeltaMs: Single);
begin
  FElapsed := FElapsed + ADeltaMs;
  if FElapsed >= Length(FEntrants) * ENTRANCE_PER_MS then
  begin
    FDone := True;
  end;
end;

// 중앙 대형 아바타 사각형(보드 중앙, 아래에 메시지 자리를 남기려 살짝 위로).
function TSeatEntranceAnimation.LargeRect: TRectF;
begin
  var LSz := System.Math.Min(FBounds.Width, FBounds.Height) * ENTRANCE_LARGE_RATIO;
  var LCx := (FBounds.Left + FBounds.Right) / 2;
  var LCy := (FBounds.Top + FBounds.Bottom) / 2 - LSz * 0.10;
  Result := RectF(LCx - LSz / 2, LCy - LSz / 2, LCx + LSz / 2, LCy + LSz / 2);
end;

procedure TSeatEntranceAnimation.DrawAvatar(const ARect: TRectF; const ABmp: TBitmap);
begin
  if not Assigned(ABmp) then
  begin
    Exit;
  end;

  var LCanvas := FHost.GetCanvas;
  LCanvas.DrawBitmap(ABmp, RectF(0, 0, ABmp.Width, ABmp.Height), ARect, 1, False);
  LCanvas.StrokeRound(ARect, 8, TPalette.Gold, 2);
end;

// '선수 입장~' — 중앙 대형 아바타 바로 아래에 고정 표시(좌석 이동 구간에 AAlpha 로 페이드아웃).
procedure TSeatEntranceAnimation.DrawMessage(const AAlpha: Single);
begin
  var LA := EnsureRange(AAlpha, 0, 1);
  if LA <= 0 then
  begin
    Exit;
  end;

  var LColor := TAlphaColor((Cardinal(Round(LA * $FF)) shl 24) or (Cardinal(TAlphaColors.Gold) and $00FFFFFF));
  var LTop := LargeRect.Bottom + 18;
  FHost.GetCanvas.DrawLabel(RectF(FBounds.Left, LTop, FBounds.Right, LTop + 44), '선수 입장~', LColor, 32);
end;

// 현재 소개 중인 도전자를 로컬 경과(ALocalMs)에 따라 3구간으로 그린다: 입장 → 대기 → 좌석 이동.
procedure TSeatEntranceAnimation.DrawCurrent(const AIndex: Integer; const ALocalMs: Single);
begin
  var LE := FEntrants[AIndex];
  var LLarge := LargeRect;

  // 1) 화면 밖 → 중앙 대형(가로 슬라이드-인)
  if ALocalMs < ENTRANCE_CENTER_IN_MS then
  begin
    var LT := 1 - Power(1 - ALocalMs / ENTRANCE_CENTER_IN_MS, 3);
    var LLargeCx := (LLarge.Left + LLarge.Right) / 2;
    var LStartCx := FBounds.Right + LLarge.Width;
    if LE.FromLeft then
    begin
      LStartCx := FBounds.Left - LLarge.Width;
    end;

    var LDx := (LStartCx + (LLargeCx - LStartCx) * LT) - LLargeCx;
    DrawAvatar(RectF(LLarge.Left + LDx, LLarge.Top, LLarge.Right + LDx, LLarge.Bottom), LE.Bmp);
    DrawMessage(1);
    Exit;
  end;

  // 2) 중앙 대형 유지 + 메시지(1초 대기)
  if ALocalMs < ENTRANCE_CENTER_IN_MS + ENTRANCE_HOLD_MS then
  begin
    DrawAvatar(LLarge, LE.Bmp);
    DrawMessage(1);
    Exit;
  end;

  // 3) 중앙 대형 → 빈 좌석(위치·크기 함께 보간), 메시지 페이드아웃
  var LT := 1 - Power(1 - (ALocalMs - ENTRANCE_CENTER_IN_MS - ENTRANCE_HOLD_MS) / ENTRANCE_TO_SEAT_MS, 3);
  DrawAvatar(RectF(
    LLarge.Left   + (LE.Target.Left   - LLarge.Left)   * LT,
    LLarge.Top    + (LE.Target.Top    - LLarge.Top)    * LT,
    LLarge.Right  + (LE.Target.Right  - LLarge.Right)  * LT,
    LLarge.Bottom + (LE.Target.Bottom - LLarge.Bottom) * LT), LE.Bmp);
  DrawMessage(1 - LT);
end;

// 딤 → 이미 도착한 도전자(정적) → 현재 소개 중인 도전자 순으로 그린다.
procedure TSeatEntranceAnimation.Draw;
begin
  if Length(FEntrants) = 0 then
  begin
    Exit;
  end;

  FHost.GetCanvas.FillRound(FBounds, 0, TPalette.EntranceDim);

  var LCur := Trunc(FElapsed / ENTRANCE_PER_MS);

  // 이미 소개를 마친 도전자는 자기 좌석에 계속 유지(다음 도전자 연출 중 사라지지 않게)
  for var I := 0 to LCur - 1 do
  begin
    if I <= High(FEntrants) then
    begin
      DrawAvatar(FEntrants[I].Target, FEntrants[I].Bmp);
    end;
  end;

  if LCur <= High(FEntrants) then
  begin
    DrawCurrent(LCur, FElapsed - LCur * ENTRANCE_PER_MS);
  end;
end;
{$ENDREGION}

{$REGION 'TDelayAnimation'}
constructor TDelayAnimation.Create(const ASeconds: Single);
begin
  inherited Create(nil);   // 호스트 불필요(Draw 없음)
  FRemainMs := ASeconds * 1000;
end;

procedure TDelayAnimation.Update(const ADeltaMs: Single);
begin
  FRemainMs := FRemainMs - ADeltaMs;
  if FRemainMs <= 0 then
  begin
    FDone := True;   // 완료 시 매니저가 OnDone 을 호출한다
  end;
end;

procedure TDelayAnimation.Draw;
begin
  // 그리는 것 없음 — 시간만 잰다
end;
{$ENDREGION}

{$REGION 'TProgressAnimation'}
constructor TProgressAnimation.Create(const ADurationMs: Single);
begin
  inherited Create(nil);   // 호스트 불필요(Draw 없음 — 보드가 Progress 를 읽어 그린다)
  FDurationMs := Max(ADurationMs, 1.0);
end;

function TProgressAnimation.Progress: Single;
begin
  Result := EnsureRange(FElapsedMs / FDurationMs, 0, 1);
end;

procedure TProgressAnimation.Update(const ADeltaMs: Single);
begin
  FElapsedMs := FElapsedMs + ADeltaMs;
  if FElapsedMs >= FDurationMs then
  begin
    FDone := True;   // 완료 시 매니저가 OnDone 을 호출한다
  end;
end;

procedure TProgressAnimation.Draw;
begin
  // 값 제공형 — 그리는 것 없음
end;
{$ENDREGION}

{$REGION 'TMoneyCountAnimation'}
constructor TMoneyCountAnimation.Create(const AHost: IAnimationHost; const ADelaySeconds: Single);
begin
  inherited Create(AHost);
  FDelayRemain := ADelaySeconds;
  FTickAcc := MONEY_TICK_INTERVAL;   // 첫 동전 소리는 카운트 시작과 동시에
end;

function TMoneyCountAnimation.Progress: Single;
begin
  Result := EnsureRange(FT, 0, 1);
end;

procedure TMoneyCountAnimation.Update(const ADeltaMs: Single);
begin
  // 매니저 델타에는 배속이 곱해져 있다 — 대기·동전 소리 간격은 배속 무관(절대 시간)이라 나눠 복원.
  // Update 는 배속>0 일 때만 호출되므로(일시정지 시 매니저가 동결) 0 나눗셈은 없다
  var LSpeed := FHost.GetGameSpeed;
  var LRealSec: Single := 0;
  if LSpeed > 0 then
  begin
    LRealSec := (ADeltaMs / LSpeed) / 1000;
  end;

  if FDelayRemain > 0 then
  begin
    FDelayRemain := FDelayRemain - LRealSec;
    Exit;
  end;

  FT := FT + ADeltaMs / MONEY_COUNT_MS;

  // 금액이 차오르는 동안 동전 소리를 일정 간격으로 흘려 숫자가 도는 것을 귀로도 알게 한다
  if FT < 1 then
  begin
    FTickAcc := FTickAcc + LRealSec;
    if FTickAcc >= MONEY_TICK_INTERVAL then
    begin
      FTickAcc := 0;
      FHost.PlaySound('sfx_coin');
    end;
  end;

  if FT >= 1 then
  begin
    FT := 1;
    FDone := True;   // 완료 시 매니저가 OnDone 호출 — 보드가 카운트다운·버튼 활성화
  end;
end;

procedure TMoneyCountAnimation.Draw;
begin
  // 값 제공형 — 정산 다이얼로그가 Progress 를 읽어 그린다
end;
{$ENDREGION}

{$REGION 'TGukjinMoveAnimation'}
constructor TGukjinMoveAnimation.Create(const AHost: IAnimationHost; const ASeat: TSeatPos;
  const APileIndex: Integer; const AFrom, ATo: TRectF; const AAssetId: string);
begin
  inherited Create(AHost);
  FSeat := ASeat;
  FPileIndex := APileIndex;
  FFrom := AFrom;
  FTo := ATo;
  FAssetId := AAssetId;
end;

procedure TGukjinMoveAnimation.Update(const ADeltaMs: Single);
begin
  FT := FT + ADeltaMs / GUKJIN_MOVE_MS;
  if FT >= 1 then
  begin
    FT := 1;
    FDone := True;   // 완료 시 매니저가 OnDone 호출 — 보드가 FGukjinAsPi 유지·정산 진행
  end;
end;

procedure TGukjinMoveAnimation.Draw;
begin
  // z-순서(획득 더미 위·효과 배너 아래) 유지를 위해 최상단 단계에서는 그리지 않는다 — 보드가 DrawFlying 호출
end;

procedure TGukjinMoveAnimation.DrawFlying;
begin
  // ease-in-out — 출발·도착을 부드럽게
  var LT := EnsureRange(FT, 0, 1);
  var LE := LT * LT * (3 - 2 * LT);

  var LR := RectF(
    FFrom.Left + (FTo.Left - FFrom.Left) * LE,
    FFrom.Top + (FTo.Top - FFrom.Top) * LE,
    FFrom.Right + (FTo.Right - FFrom.Right) * LE,
    FFrom.Bottom + (FTo.Bottom - FFrom.Bottom) * LE);

  // 가운데서 살짝 떠오르게 — 더미 위를 넘어가는 느낌
  var LLift := Sin(LT * Pi) * LR.Height * 0.35;
  LR.Offset(0, -LLift);

  // 떠 있는 동안 조금 커지고 그림자를 깐다
  var LPop := 1 + Sin(LT * Pi) * 0.12;
  LR.Inflate(LR.Width * (LPop - 1) / 2, LR.Height * (LPop - 1) / 2);

  var LShadow := LR;
  LShadow.Offset(3, 4);
  FHost.GetCanvas.FillRound(LShadow, 4, $55000000);

  var LAngle := 0.0;
  if FSeat = spLeft then
  begin
    LAngle := 90;
  end
  else
  if FSeat = spRight then
  begin
    LAngle := 270;
  end;

  if IsZero(LAngle) then
  begin
    FHost.DrawCardRotated(LR.CenterPoint.X, LR.CenterPoint.Y, LR.Width, LR.Height, 0, FAssetId, False);
  end
  else
  begin
    // 좌/우 자리는 회전 부채라 회전시켜 그린다(rect 의 가로/세로가 뒤바뀐 상태)
    FHost.DrawCardRotated(LR.CenterPoint.X, LR.CenterPoint.Y, LR.Height, LR.Width, LAngle, FAssetId, False);
  end;

  FHost.GetCanvas.StrokeRound(LR, 4, $FFFFE082, 2);
end;
{$ENDREGION}

{$REGION 'TSitOutFoldAnimation'}
constructor TSitOutFoldAnimation.Create(const AHost: IAnimationHost; const AFrom: TArray<TPointF>;
  const AAngle: TArray<Single>);
begin
  inherited Create(AHost);
  FFrom := AFrom;
  FAngle := AAngle;
end;

procedure TSitOutFoldAnimation.Update(const ADeltaMs: Single);
begin
  FT := FT + ADeltaMs / FOLD_DURATION_MS;
  if FT >= 1 then
  begin
    FT := 1;
    FDone := True;   // 완료 시 매니저가 OnDone 호출 — 보드가 다음 단계(딜/광 발표)로 진행
  end;
end;

procedure TSitOutFoldAnimation.Draw;
begin
  // 보드가 배경(자리·중앙·패널)·라벨과 함께 접기 단계 화면에서 DrawCards 를 호출한다
end;

procedure TSitOutFoldAnimation.DrawCards;
begin
  var CS := FHost.CardSize;
  var LC := FHost.CenterRegion;
  var LTo := PointF(LC.Right - 40, (LC.Top + LC.Bottom) / 2);   // 뒷패 위치(StartTurnAnimation과 동일 기준)

  for var I := 0 to High(FFrom) do
  begin
    // 카드마다 시차를 두고 출발해 한 장씩 빨려들어가는 느낌
    var LSpan := 1 + FOLD_STAGGER;
    var LStart := (I / Max(Length(FFrom), 1)) * FOLD_STAGGER;
    var LP := EnsureRange((FT * LSpan - LStart), 0, 1);
    if LP <= 0 then
    begin
      LP := 0;
    end;

    // 감속(ease-out) — 뒷패에 닿을 때 부드럽게 멎는다
    var LE := 1 - Sqr(1 - LP);

    var LX := FFrom[I].X + (LTo.X - FFrom[I].X) * LE;
    var LY := FFrom[I].Y + (LTo.Y - FFrom[I].Y) * LE;
    var LScale := 0.45 + (1.0 - 0.45) * LE;     // 쌓여 있던 작은 크기 → 뒷패 크기
    var LAngle := FAngle[I] * (1 - LE);         // 흐트러진 각도 → 반듯하게

    FHost.DrawCardRotated(LX, LY, CS.Width * LScale, CS.Height * LScale, LAngle, '', True);
  end;
end;
{$ENDREGION}

end.
