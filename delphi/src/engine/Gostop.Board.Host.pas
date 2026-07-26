unit Gostop.Board.Host;

// 보드가 협력자(유닛 컨트롤러·턴 애니)에게 제공하는 공식 표면(SPI). IAnimationHost(좁은 애니 소비
// 표면)를 상속해 확장하므로, TGostopBoard 는 이 최종 인터페이스 하나만 나열하면 된다.
//
// 멤버 추가 기준: "질의(좌표·이름·상태 읽기)와 통지(표시·상태 변경 알림)"만 여기에 둔다.
// 완료 연속(OnDone/OnFinish/Proceed — "끝나면 다음은 이것")은 호출 시점에 결정되는 흐름 제어라
// 인터페이스가 아니라 콜백(클로저)으로 유지한다 — 흐름 제어가 여기 들어오기 시작하면 위험 신호.
// 허용 예외: 특정 화면/컴포넌트 전용의 좁은 질의(예: TSlotSpin.OnPickTarget, 정산 다이얼로그의
// 라이브 TFunc 접근자)는 공식 표면을 넓히지 않기 위해 콜백으로 위임한다.

interface

{$REGION 'uses'}
uses
  System.Types,
  System.Generics.Collections,
  Gostop.Engine.Cards,
  Gostop.Board.Layout,
  Gostop.Board.Animation;
{$ENDREGION}

type
  /// <summary>
  ///   보드의 공식 제공 표면. 유닛 컨트롤러(TGiriRite·TSeonPick)와 턴 애니가 이 타입으로 보드에
  ///   질의·통지한다. 일반 애니·매니저는 여전히 조상(IAnimationHost) 타입으로 좁게 받는다.
  /// </summary>
  IGostopBoard = interface(IAnimationHost)
    ['{C8F5E2B3-4D6A-4C9E-AF1B-2E3D4C5B6A79}']
    // ── 좌표·도메인 질의 ──
    /// <summary>먹은 패·뺏어온 피가 빨려들어갈 좌석 앵커(아바타 카드 중심).</summary>
    function  CapturedAnchor(const AActor: Integer): TPointF;
    /// <summary>주어진 바닥 목록에서 해당 카드의 중심 좌표(바닥 레이아웃 계산은 보드 소유).</summary>
    function  CardCenterInFloor(const AFloor: TList<THwatuCard>; const AAssetId: string): TPointF;
    /// <summary>기리 컷 인덱스(-1=퉁 버튼) → 카드들이 모여들 화면 좌표(히트 rect 는 보드 소유).</summary>
    function  GiriCutPoint(const ACutIndex: Integer): TPointF;
    /// <summary>자리의 표시 이름(아래=닉네임, 그 외=아바타 이름).</summary>
    function  SeatDisplayName(const APos: TSeatPos): string;

    // ── 통지·표시 ──
    /// <summary>이번 턴 이벤트 배너(뻑/따닥 등)를 큐에 올린다 — 문구 계산·큐는 보드 소유.</summary>
    procedure CollectTurnEffects;
    /// <summary>보드 상태 변경을 외부(폼)로 중계한다(OnStateChanged 이벤트 발화).</summary>
    procedure NotifyStateChanged;
    /// <summary>안내 배너 한 줄 추가('한장 더~' 등).</summary>
    procedure QueueEffect(const AText: string);
    /// <summary>하단 안내 상태 문구를 바꾼다.</summary>
    procedure SetStatus(const AText: string);
  end;

implementation

end.
