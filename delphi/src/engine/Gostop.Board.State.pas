unit Gostop.Board.State;

// 보드의 기능별 상태 묶음(행위 없는 상태백 — 공개 필드). 흩어져 있던 관련 필드를 의미 단위로 묶는다.
// 플로우·렌더·타이머는 전부 보드/컨트롤러 소유이고, 여기는 값과 최소한의 판정 메서드만 둔다.
// TSeatLedger 의 머니·전적은 이어하기 매치 스냅샷(Gostop.Data resume, JSON)으로 직렬화된다.

interface

{$REGION 'uses'}
uses
  Gostop.Board.Layout;
{$ENDREGION}

type
  /// <summary>쇼당(3인) 상태 묶음 — 성립(정산 대기)과 사람 수락/거절 대기. 플로우·다이얼로그는 보드 소유.</summary>
  TShodangState = class
  public
    // 성립 상태(수락자 승리 시 거절자 독박 — 정산까지 유지, 세이브 직렬화 대상)
    Active: Boolean;
    Caller: Integer;
    Accepter: Integer;
    Decliner: Integer;

    // AI 쇼당 → 사람 수락/거절 대기
    Pending: Boolean;
    PendCaller: Integer;
    PendAiOpp: Integer;
    PendAiAccept: Boolean;
    Cards: TArray<string>;   // 공개할 위협 패(AssetId)
  end;

  /// <summary>사람 차례의 카드 선택 대기 상태 — 바닥 짝 선택과 뒤집기 선택.</summary>
  TCardChoiceState = class
  public
    FloorActive: Boolean;                   // 바닥 짝 선택 대기(같은 월 2장 중 고르기)
    HandIndex: Integer;                     // 선택 중인 손패 인덱스
    Month: Integer;                         // 선택 중인 월
    FlipActive: Boolean;                    // 뒤집기 선택 대기(가져갈 패 고르기)
    FlipAssets: array [0 .. 1] of string;   // 뒤집기 선택지 2장(AssetId)
  end;

  /// <summary>4인 접기(빠지는 자리) 상태 — 안내 라벨·연출 대기분.</summary>
  TFoldState = class
  public
    Pos: TSeatPos;           // 빠지는 자리(물리) — 안내 라벨용
    Sold: Boolean;           // True=광 팔고 빠짐, False=포기(죽음) — 안내 라벨용
    PendingCount: Integer;   // 협상에서 정해진 빠지는 자리의 손패 장수(연출 대기분)
    PendingPos: TSeatPos;
  end;

  /// <summary>시드머니·전적·판돈 배수(물리 자리별, 판 간 지속 — 세이브 직렬화 대상).</summary>
  TSeatLedger = class
  public
    Stakes: Integer;                           // 판돈 배수(나가리 시 다음 판 ×2 이월, 승부 나면 1)
    Money: array [TSeatPos] of Integer;
    Wins: array [TSeatPos] of Integer;
    Losses: array [TSeatPos] of Integer;
    GaveUpLast: array [TSeatPos] of Boolean;   // 연사: 직전 게임 포기 여부(4인, 좌석별)
    /// <summary>이 자리가 오링(파산)인가.</summary>
    function IsBroke(const APos: TSeatPos): Boolean;
  end;

implementation

{$REGION 'TSeatLedger'}
function TSeatLedger.IsBroke(const APos: TSeatPos): Boolean;
begin
  Result := Money[APos] <= 0;
end;
{$ENDREGION}

end.
