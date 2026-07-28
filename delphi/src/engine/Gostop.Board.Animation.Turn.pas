unit Gostop.Board.Animation.Turn;

// 턴 애니메이션(놓기 → 뒤집기 → 멈춤 → 먹기) — Gostop.Board 에서 분리한 최대 연출.
// 실제 게임 상태(FGame)는 엔진이 이미 진행을 마친 뒤이므로, 시작 시 받은 '이전 상태' 클론(Display)을
// 소유하고 단계별로 전진시키며 그 위에 날아가는 카드(플라이어)를 얹어 그린다. 보드는 애니 진행 중
// RState 로 Display 를 읽어 판을 그린다 — 표시용 상태 조작이 이 클래스 안에 캡슐화된다.
// 진행 클록은 애니 매니저(TAnimationManager)가 공급하고(배속·일시정지 규약 공유), 플라이어 렌더는
// z-순서(판 요소 위·팝업 아래) 유지를 위해 보드가 자기 렌더 경로에서 DrawFlyers 를 부른다(Draw 는 no-op).
// 바닥 레이아웃·좌석 앵커·효과 배너 문구는 보드 소유라 IGostopBoard(확장 표면)로 위임받는다.

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Generics.Collections,
  Gostop.Engine.Cards,
  Gostop.Engine.Play,
  Gostop.Board.Animation,
  Gostop.Board.Host;
{$ENDREGION}

type
  /// <summary>
  ///   턴 애니메이션. 놓기(1) → 뒤집기(2) → 멈춤(3) → 먹기(4) 단계를 시간축으로 진행하며, 표시용
  ///   게임 상태 클론(Display)을 소유·전진시킨다. 내용 없는 단계는 건너뛰고, 전부 끝나면 매니저가
  ///   OnDone 을 호출한다. 생성은 <see cref="Start"/> 로만 한다(애니메이션할 것이 없으면 nil 반환).
  /// </summary>
  TTurnAnimation = class(TBoardAnimation)
  strict private
    FTurnHost: IGostopBoard;   // 보드 확장 표면(Started 에서 Supports 로 획득)
    FDisplay: TGameState;              // 표시용 클론(소유 — 소멸 시 해제)
    FActor: Integer;                   // 이번 턴 행위자(게임 인덱스)
    FPlayed: TArray<THwatuCard>;       // 손에서 낸 패
    FDrawn: TArray<THwatuCard>;        // 뒷패에서 뒤집은 패(뽑은 순서)
    FCaptured: TArray<THwatuCard>;     // 이번 턴에 먹은 패
    FStage: Integer;                   // 0=없음,1=놓기,2=뒤집기,3=멈춤,4=먹기
    FEffectStage: Integer;             // 뻑·따닥 등 효과 배너를 띄울 단계(결과가 눈에 보이는 시점)
    FT: Single;                        // 현재 단계 진행(0~1)
    FStealCount: Integer;              // 먹기 단계에서 상대 획득더미에서 뺏어온 피 장수
    FDrawSoundIdx: Integer;            // 뒤집기 소리를 재생한 마지막 카드 인덱스(보너스 다중 카드용)
    FPlayedFrom: TPointF;              // 놓기 출발점(사람=클릭 rect, AI=자리 중심)
    FDrawnFrom: TPointF;               // 뒤집기 출발점(뒷패 위치)
    FFlySources: TArray<TPointF>;
    FFlyTargets: TArray<TPointF>;
    FFlyIsPi: TArray<Boolean>;         // 먹기 단계: 상대에게서 뺏어온 피인지(2단 비행)
    FConvergePt: TPointF;              // 뺏은 피가 1단계로 모이는 지점(싼 무더기 자리)
    FRestCards: TArray<THwatuCard>;    // 먹히기 직전 짝 위에 얹혀 대기하는 카드
    FRestPts: TArray<TPointF>;
    FSpecialKind: TPlayEventKind;      // 이번 턴 대표 특수 이벤트(먹기 단계에 재생)
    FSpecialPri: Integer;
    procedure AdvanceStage;
    procedure ApplyStageStart(const AStage: Integer);
    procedure ApplyStageEnd(const AStage: Integer);
    procedure ComputeDrawWindows(out AWinStart, AFlyEnd, AWinEnd: TArray<Single>; out ATotalMs: Single);
    procedure DrawFlyerCard(const ACenter: TPointF; const AAssetId: string; const AFlip: Boolean;
      const AProgress: Single; const ASquashY: Single);
    function  FloorMonthCenter(const AMonth: Integer): TPointF;
    function  IsCapturedAsset(const AAssetId: string): Boolean;
  protected
    /// <summary>호스트 연결 후: 확장 표면(IGostopBoard) 획득 + 뒷패 출발점 계산 + 첫 단계 진입.</summary>
    procedure Started; override;
  public
    destructor Destroy; override;

    /// <summary>
    ///   턴 애니메이션을 준비합니다. ABefore(이전 상태 클론)와 AAfter(엔진이 진행을 마친 실제 상태)의
    ///   차이에서 낸/뒤집은/먹은 패를 계산하고, 이번 턴 대표 소리도 결정합니다.
    ///   애니메이션할 것이 없으면(고/스톱 등) 대표 소리만 재생하고 ABefore 를 해제한 뒤 nil 을
    ///   반환합니다 — 효과 배너 수집과 다음 흐름 진행은 호출측 책임입니다.
    ///   인스턴스를 반환하면 ABefore 의 소유권은 애니(Display)로 넘어가며, 매니저에 등록해야
    ///   진행됩니다(호스트는 매니저가 주입 — Started 에서 첫 단계에 진입).
    /// </summary>
    /// <param name="APlayedFrom">놓기 카드 출발점(사람=클릭한 손패 rect 중심, AI=자리 중심).</param>
    /// <param name="ATurnEvents">이번 턴 엔진 이벤트(대표 특수 소리 결정용).</param>
    class function Start(const ABefore, AAfter: TGameState; const APlayedFrom: TPointF;
      const ATurnEvents: TArray<TPlayEvent>): TTurnAnimation; static;

    /// <summary>날아가는 카드·짝 위 대기 카드를 그린다(보드 렌더 경로의 원래 z-순서 위치에서 호출).</summary>
    procedure DrawFlyers;
    procedure Update(const ADeltaMs: Single); override;
    procedure Draw; override;

    /// <summary>이번 턴 행위자(게임 인덱스) — 진행 중 자리 강조용.</summary>
    property Actor: Integer read FActor;
    /// <summary>표시용 게임 상태(보드 RState 가 애니 진행 중 이것을 읽는다).</summary>
    property Display: TGameState read FDisplay;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Gostop.Media.Audio;
{$ENDREGION}

// 두 목록의 차이: ABefore 에는 있으나 AAfter 에는 없는 카드들(원래 목록의 인덱스 순서)
function CardsRemoved(const ABefore, AAfter: TList<THwatuCard>): TArray<THwatuCard>;
begin
  var LSeen := TDictionary<string, Boolean>.Create;
  try
    for var LCard in AAfter do
    begin
      LSeen.AddOrSetValue(LCard.AssetId, True);
    end;

    var LList := TList<THwatuCard>.Create;
    try
      for var LCard in ABefore do
      begin
        if not LSeen.ContainsKey(LCard.AssetId) then
        begin
          LList.Add(LCard);
        end;
      end;

      Result := LList.ToArray;
    finally
      LList.Free;
    end;
  finally
    LSeen.Free;
  end;
end;

function CardsAdded(const ABefore, AAfter: TList<THwatuCard>): TArray<THwatuCard>;
begin
  Result := CardsRemoved(AAfter, ABefore);
end;

// AssetId로 목록에서 카드 1장 제거(있으면 True)
function RemoveCardByAsset(const AList: TList<THwatuCard>; const AAssetId: string): Boolean;
begin
  for var I := 0 to AList.Count - 1 do
  begin
    if AList[I].AssetId = AAssetId then
    begin
      AList.Delete(I);
      Exit(True);
    end;
  end;

  Result := False;
end;

// 턴 대표 사운드 우선순위(단일 채널이라 한 턴에 하나만 낸다). 0 = 특수 아님
function EventSoundPriority(const AKind: TPlayEventKind): Integer;
begin
  case AKind of
    pekBomb:
      begin
        Result := 100;
      end;
    pekChongtong:
      begin
        Result := 95;
      end;
    pekSambbeok:
      begin
        Result := 90;
      end;
    pekSseul:
      begin
        Result := 80;
      end;
    pekTtadak:
      begin
        Result := 75;
      end;
    pekJjok:
      begin
        Result := 70;
      end;
    pekShake:
      begin
        Result := 65;
      end;
    pekBbeok, pekJabbeok, pekYeonbbeok, pekCheotbbeok:
      begin
        Result := 60;
      end;
    pekReverseGo:
      begin
        Result := 85;   // 역고는 판을 뒤집는 선언이라 고/스톱보다 크게 알린다
      end;
    pekGo, pekStop:
      begin
        Result := 50;
      end;
  else
    begin
      Result := 0;
    end;
  end;
end;

{$REGION 'TTurnAnimation'}
class function TTurnAnimation.Start(const ABefore, AAfter: TGameState; const APlayedFrom: TPointF;
  const ATurnEvents: TArray<TPlayEvent>): TTurnAnimation;
begin
  var LActor := ABefore.Current;
  var LPlayed := CardsRemoved(ABefore.Player(LActor).Hand, AAfter.Player(LActor).Hand);
  var LDrawn := CardsRemoved(ABefore.Stock, AAfter.Stock);
  // 스톡은 맨 뒤(Count-1)부터 먼저 뽑히는데(DrawNonBonus 참조) CardsRemoved는 원래 리스트의
  // 오름차순 인덱스 순서로 돌려줘 실제 뽑은 순서와 반대다 — 보너스패 연쇄 애니메이션이 뽑힌 순서
  // 그대로(보너스패부터 → 마지막에 결과 카드) 재생되도록 순서를 뒤집는다
  for var LLo := 0 to (Length(LDrawn) div 2) - 1 do
  begin
    var LHi := High(LDrawn) - LLo;
    var LTmp := LDrawn[LLo];
    LDrawn[LLo] := LDrawn[LHi];
    LDrawn[LHi] := LTmp;
  end;

  var LCaptured := CardsAdded(ABefore.Player(LActor).Captured, AAfter.Player(LActor).Captured);

  // 손에서 낸 보너스패(조커)는 바닥을 거치지 않고 놓기(1단계)에서 곧장 획득더미로 날아간다 —
  // 먹기(4단계) 비행 대상에서 미리 빼 같은 카드가 두 번 움직이지 않게 한다
  for var LPlay in LPlayed do
  begin
    if LPlay.Kind = hkBonus then
    begin
      for var I := 0 to High(LCaptured) do
      begin
        if LCaptured[I].AssetId = LPlay.AssetId then
        begin
          Delete(LCaptured, I, 1);
          Break;
        end;
      end;
    end;
  end;

  // 이번 턴의 대표 특수 이벤트를 정해 둔다(먹기 단계에서 재생). 단일 채널이므로 하나만.
  var LSpecialKind := pekTurnPass;
  var LSpecialPri := 0;
  for var LEvt in ATurnEvents do
  begin
    var LPri := EventSoundPriority(LEvt.Kind);
    if LPri > LSpecialPri then
    begin
      LSpecialPri := LPri;
      LSpecialKind := LEvt.Kind;
    end;
  end;

  // 먹기(캡처)가 없으면 먹기 단계가 안 도니 특수/고·스톱 소리는 지금 재생
  if (LSpecialPri > 0) and (Length(LCaptured) = 0) then
  begin
    TGostopAudio.Instance.PlayEvent(LSpecialKind);
  end;

  // 애니메이션할 게 없으면(고/스톱 등) 즉시 nil — 효과 배너 수집·다음 진행은 호출측 책임
  if (Length(LPlayed) = 0) and (Length(LDrawn) = 0) and (Length(LCaptured) = 0) then
  begin
    ABefore.Free;
    Exit(nil);
  end;

  Result := TTurnAnimation.Create;
  Result.FActor := LActor;
  Result.FPlayed := LPlayed;
  Result.FDrawn := LDrawn;
  Result.FCaptured := LCaptured;
  Result.FSpecialKind := LSpecialKind;
  Result.FSpecialPri := LSpecialPri;
  Result.FPlayedFrom := APlayedFrom;

  // 뻑·따닥 등 효과 배너는 그 결과가 실제로 화면에 드러나는 단계에서 띄운다(먹기>뒤집기>놓기 순으로
  // 마지막에 벌어지는 단계) — 그래야 카드가 실제로 움직이기 전에 배너부터 먼저 뜨는 일이 없다
  if Length(LCaptured) > 0 then
  begin
    Result.FEffectStage := 4;
  end
  else
  if Length(LDrawn) > 0 then
  begin
    Result.FEffectStage := 2;
  end
  else
  begin
    Result.FEffectStage := 1;
  end;

  // 표시용 클론을 before로 시작해 단계별로 진행(소유권 이전). 첫 단계 진입은 호스트가
  // 연결되는 Started(매니저 Add)에서 한다.
  Result.FDisplay := ABefore;
end;

// 매니저가 호스트를 연결한 직후: 확장 표면 획득 → 뒷패 출발점 계산 → 첫 단계 진입
procedure TTurnAnimation.Started;
begin
  inherited;
  // 매니저는 좁은 IAnimationHost 로 주입한다 — 보드 확장 표면(IGostopBoard)은 질의로 얻는다.
  // 획득은 필수 부작용이므로 Assert 인자에 넣지 않는다({$C-} 빌드에서 Supports 가 통째로 빠지면 nil AV)
  if not Supports(FHost, IGostopBoard, FTurnHost) then
  begin
    raise EInvalidOpException.Create('턴 애니 호스트는 IGostopBoard 를 구현해야 합니다');
  end;

  // 뒷패 위치: 중앙 오른쪽
  var LC := FHost.CenterRegion;
  FDrawnFrom := PointF(LC.Right - 40, (LC.Top + LC.Bottom) / 2);

  FStage := 0;
  AdvanceStage;
end;

destructor TTurnAnimation.Destroy;
begin
  FDisplay.Free;
  inherited Destroy;
end;

function TTurnAnimation.IsCapturedAsset(const AAssetId: string): Boolean;
begin
  for var LCard in FCaptured do
  begin
    if LCard.AssetId = AAssetId then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TTurnAnimation.FloorMonthCenter(const AMonth: Integer): TPointF;
begin
  // 표시 클론 바닥에서 같은 월 카드(짝)의 위치 — 그 위에 얹기 위함
  for var LCard in FDisplay.Floor do
  begin
    if LCard.Month = AMonth then
    begin
      Exit(FTurnHost.CardCenterInFloor(FDisplay.Floor, LCard.AssetId));
    end;
  end;

  var LC := FHost.CenterRegion;
  Result := PointF((LC.Left + LC.Right) / 2, (LC.Top + LC.Bottom) / 2);
end;

procedure TTurnAnimation.ApplyStageStart(const AStage: Integer);
begin
  // 뻑·따닥 등 효과 배너는 그 결과가 실제로 보이는 단계가 시작될 때 띄운다(Start에서 계산한 FEffectStage).
  // 단, 보너스패로 여러 장을 이어 뒤집는 중이면(뒤집기 단계 시작 시점엔 아직 결과가 나온 게 아니라
  // "한장 더~"만 뜨는 상태) — 실제 결과 카드(마지막 장)의 구간이 시작될 때 Update에서 대신 띄운다.
  var LDeferToLastDraw := (AStage = 2) and (Length(FDrawn) > 1);
  if (AStage = FEffectStage) and (not LDeferToLastDraw) then
  begin
    FTurnHost.CollectTurnEffects;
  end;

  var CS := FHost.CardSize;
  // 먹는 패를 짝 위에 얹을 때 오른쪽-아래로 살짝 밀어 짝이 드러나게
  var LRestOff := PointF(CS.Width * 0.16, CS.Height * 0.26);

  case AStage of
    1:
      begin
        // 놓기 소리
        TGostopAudio.Instance.Play('card_place');
        // 손패에서 들어올림. 먹는 패는 짝 위(오버레이), 그냥 놓는 패는 제 슬롯
        for var LCard in FPlayed do
        begin
          RemoveCardByAsset(FDisplay.Player(FActor).Hand, LCard.AssetId);
        end;

        var LTemp := TList<THwatuCard>.Create;
        try
          LTemp.AddRange(FDisplay.Floor);
          for var LCard in FPlayed do
          begin
            if (LCard.Kind <> hkBonus) and (not IsCapturedAsset(LCard.AssetId)) then
            begin
              LTemp.Add(LCard);
            end;
          end;

          SetLength(FFlySources, Length(FPlayed));
          SetLength(FFlyTargets, Length(FPlayed));
          for var I := 0 to High(FPlayed) do
          begin
            FFlySources[I] := FPlayedFrom;
            if FPlayed[I].Kind = hkBonus then
            begin
              // 보너스패(조커): 바닥에 놓이지 않고 곧장 내 획득더미로 날아간다
              FFlyTargets[I] := FTurnHost.CapturedAnchor(FActor);
            end
            else
            if IsCapturedAsset(FPlayed[I].AssetId) then
            begin
              var LM := FloorMonthCenter(FPlayed[I].Month);
              // 폭탄처럼 같은 월 손패 여러 장이 한꺼번에 잡히면 목표점이 완전히 겹쳐 한 장처럼
              // 보이지 않도록, 같은 월 카드일수록 조금씩 더 벌려 쌓는다
              var LDup := 0;
              for var K := 0 to I - 1 do
              begin
                if IsCapturedAsset(FPlayed[K].AssetId) and (FPlayed[K].Month = FPlayed[I].Month) then
                begin
                  Inc(LDup);
                end;
              end;

              FFlyTargets[I] := PointF(LM.X + LRestOff.X + LDup * CS.Width * 0.12,
                LM.Y + LRestOff.Y + LDup * CS.Height * 0.10);
            end
            else
            begin
              FFlyTargets[I] := FTurnHost.CardCenterInFloor(LTemp, FPlayed[I].AssetId);
            end;
          end;
        finally
          LTemp.Free;
        end;
      end;
    2:
      begin
        // 뒤집기 소리(폴리포니라 놓기 소리와 겹쳐도 안 끊김) — 첫 장은 여기서, 나머지(보너스라
        // 다시 뒤집은 카드)는 Update가 각자의 구간이 시작될 때마다 재생한다
        TGostopAudio.Instance.Play('card_flip');
        FDrawSoundIdx := 0;

        // 첫 장부터 보너스패면 곧바로 "한장 더~" 안내(같은 월 뒤집기가 이어짐을 알림).
        // 단, 그 보너스패가 뒷패의 마지막 장이면 더 뒤집을 패가 없으므로 안내하지 않는다.
        if (Length(FDrawn) > 1) and (FDrawn[0].Kind = hkBonus) then
        begin
          FTurnHost.QueueEffect('한장 더~');
        end;

        // 뒷패에서 들어올림(놓기와 동일 처리)
        for var LCard in FDrawn do
        begin
          RemoveCardByAsset(FDisplay.Stock, LCard.AssetId);
        end;

        var LTemp := TList<THwatuCard>.Create;
        try
          LTemp.AddRange(FDisplay.Floor);
          for var LCard in FDrawn do
          begin
            if not IsCapturedAsset(LCard.AssetId) then
            begin
              LTemp.Add(LCard);
            end;
          end;

          SetLength(FFlySources, Length(FDrawn));
          SetLength(FFlyTargets, Length(FDrawn));
          for var I := 0 to High(FDrawn) do
          begin
            FFlySources[I] := FDrawnFrom;
            if IsCapturedAsset(FDrawn[I].AssetId) then
            begin
              var LM := FloorMonthCenter(FDrawn[I].Month);
              FFlyTargets[I] := PointF(LM.X + LRestOff.X, LM.Y + LRestOff.Y);
            end
            else
            begin
              FFlyTargets[I] := FTurnHost.CardCenterInFloor(LTemp, FDrawn[I].AssetId);
            end;
          end;
        finally
          LTemp.Free;
        end;
      end;
    4:
      begin
        // 먹기(가져가기) 소리: 특수가 있으면 특수, 없으면 슬라이드 '씁~~'
        if FSpecialPri > 0 then
        begin
          TGostopAudio.Instance.PlayEvent(FSpecialKind);
        end
        else
        begin
          TGostopAudio.Instance.Play('card_capture');
        end;

        // 소스: 얹혀있던 위치(FRest) > 바닥 위치 > 상대 획득더미(뺏어온 피). 타깃은 내 획득더미
        SetLength(FFlySources, Length(FCaptured));
        SetLength(FFlyTargets, Length(FCaptured));
        SetLength(FFlyIsPi, Length(FCaptured));
        var LAnchor := FTurnHost.CapturedAnchor(FActor);
        FConvergePt := LAnchor;   // 손패·바닥패(비-피)를 하나도 못 찾은 극단적 경우의 기본값
        var LConvergeSet := False;
        var LStolen := 0;
        for var I := 0 to High(FCaptured) do
        begin
          FFlyTargets[I] := LAnchor;
          FFlyIsPi[I] := False;
          var LAsset := FCaptured[I].AssetId;
          var LFound := False;

          // 짝 위에 얹혀 대기 중이던 패
          for var J := 0 to High(FRestCards) do
          begin
            if FRestCards[J].AssetId = LAsset then
            begin
              FFlySources[I] := FRestPts[J];
              LFound := True;
              Break;
            end;
          end;

          // 바닥에 있으면 바닥 제자리
          if not LFound then
          begin
            for var K := 0 to FDisplay.Floor.Count - 1 do
            begin
              if FDisplay.Floor[K].AssetId = LAsset then
              begin
                FFlySources[I] := FTurnHost.CardCenterInFloor(FDisplay.Floor, LAsset);
                LFound := True;
                Break;
              end;
            end;
          end;

          // 손패·바닥패(비-피) 중 처음 찾은 위치를 "싼 무더기가 있던 자리"로 삼는다(피가 1단계로 모일 지점)
          if LFound and (not LConvergeSet) then
          begin
            FConvergePt := FFlySources[I];
            LConvergeSet := True;
          end;

          // 그 외 = 상대에게서 뺏어온 피 → 그 상대 획득더미에서 날아옴(1단계: 싼 무더기 자리로 먼저 모임)
          if not LFound then
          begin
            var P := 0;
            while (not LFound) and (P < FDisplay.PlayerCount) do
            begin
              if P <> FActor then
              begin
                for var Q := 0 to FDisplay.Player(P).Captured.Count - 1 do
                begin
                  if FDisplay.Player(P).Captured[Q].AssetId = LAsset then
                  begin
                    FFlySources[I] := FTurnHost.CapturedAnchor(P);
                    FFlyIsPi[I] := True;
                    LFound := True;
                    Inc(LStolen);
                    Break;
                  end;
                end;
              end;

              Inc(P);
            end;
          end;

          if not LFound then
          begin
            FFlySources[I] := LAnchor;
          end;
        end;

        // 뺏어온 피가 있으면 뺏기 소리(폴리포니라 다른 소리와 겹쳐도 됨) + 눈에 띄도록 이 단계를 늦춤
        FStealCount := LStolen;
        if LStolen > 0 then
        begin
          TGostopAudio.Instance.Play('sfx_pi_steal');
        end;

        // 표시 클론의 바닥/획득더미에서 제거(FRest 카드는 표시에 없어 제거 대상 아님)
        for var LCard in FCaptured do
        begin
          if not RemoveCardByAsset(FDisplay.Floor, LCard.AssetId) then
          begin
            for var P := 0 to FDisplay.PlayerCount - 1 do
            begin
              if RemoveCardByAsset(FDisplay.Player(P).Captured, LCard.AssetId) then
              begin
                Break;
              end;
            end;
          end;
        end;
      end;
  end;
end;

procedure TTurnAnimation.ApplyStageEnd(const AStage: Integer);
begin
  case AStage of
    1:
      begin
        // 먹는 패는 짝 위에 얹어 대기(FRest), 그냥 놓는 패는 바닥에 안착.
        // 보너스패(조커)는 획득더미로 직행했으므로 표시 클론에도 바로 획득 반영
        for var I := 0 to High(FPlayed) do
        begin
          if FPlayed[I].Kind = hkBonus then
          begin
            FDisplay.Player(FActor).Captured.Add(FPlayed[I]);
          end
          else
          if IsCapturedAsset(FPlayed[I].AssetId) then
          begin
            var LN := Length(FRestCards);
            SetLength(FRestCards, LN + 1);
            SetLength(FRestPts, LN + 1);
            FRestCards[LN] := FPlayed[I];
            FRestPts[LN] := FFlyTargets[I];
          end
          else
          begin
            FDisplay.Floor.Add(FPlayed[I]);
          end;
        end;
      end;
    2:
      begin
        for var I := 0 to High(FDrawn) do
        begin
          if IsCapturedAsset(FDrawn[I].AssetId) then
          begin
            var LN := Length(FRestCards);
            SetLength(FRestCards, LN + 1);
            SetLength(FRestPts, LN + 1);
            FRestCards[LN] := FDrawn[I];
            FRestPts[LN] := FFlyTargets[I];
          end
          else
          begin
            FDisplay.Floor.Add(FDrawn[I]);
          end;
        end;
      end;
    4:
      begin
        for var LCard in FCaptured do
        begin
          FDisplay.Player(FActor).Captured.Add(LCard);
        end;
      end;
  end;
end;

procedure TTurnAnimation.AdvanceStage;
begin
  // 다음 '내용 있는' 단계로 진행하며 시작 훅 적용. 없으면 완료(매니저가 OnDone 호출 후 해제).
  repeat
    Inc(FStage);
    FT := 0;

    var LHasContent: Boolean;
    case FStage of
      1:
        begin
          LHasContent := Length(FPlayed) > 0;
        end;
      2:
        begin
          LHasContent := Length(FDrawn) > 0;
        end;
      3:
        begin
          // 뒤집기 후 멈춤(뒷패를 뒤집었을 때만)
          LHasContent := Length(FDrawn) > 0;
        end;
      4:
        begin
          LHasContent := Length(FCaptured) > 0;
        end;
    else
      begin
        FStage := 0;
        FDone := True;
        Exit;
      end;
    end;

    if LHasContent then
    begin
      ApplyStageStart(FStage);
      Exit;
    end;
  until False;
end;

// 보너스패로 여러 장을 순서대로 뒤집을 때 카드별 시간 구간을 계산한다. 보너스패는 착지 후
// BONUS_HOLD_MS만큼 그대로 멈춰 있어("한장 더~" 등 안내를 읽을 시간을 줌) 다음 장이 바로
// 이어 날아가지 않게 한다 — 후속이 있는 연출이 너무 빨리 지나가 버리는 문제 방지.
// AWinStart/AWinEnd = 전체(0~1) 중 그 카드의 구간, AFlyEnd = 그중 실제 날아가는(착지까지) 부분의 끝.
procedure TTurnAnimation.ComputeDrawWindows(out AWinStart, AFlyEnd, AWinEnd: TArray<Single>; out ATotalMs: Single);
const
  FLY_MS = 320.0;
  BONUS_HOLD_MS = 650.0;
begin
  var LN := Length(FDrawn);
  SetLength(AWinStart, LN);
  SetLength(AFlyEnd, LN);
  SetLength(AWinEnd, LN);
  if LN = 0 then
  begin
    ATotalMs := 1;
    Exit;
  end;

  var LDurs: TArray<Single>;
  SetLength(LDurs, LN);
  ATotalMs := 0;
  for var I := 0 to LN - 1 do
  begin
    LDurs[I] := FLY_MS;
    if FDrawn[I].Kind = hkBonus then
    begin
      LDurs[I] := LDurs[I] + BONUS_HOLD_MS;
    end;

    ATotalMs := ATotalMs + LDurs[I];
  end;

  var LCum := 0.0;
  for var I := 0 to LN - 1 do
  begin
    AWinStart[I] := LCum / ATotalMs;
    AFlyEnd[I] := (LCum + FLY_MS) / ATotalMs;
    LCum := LCum + LDurs[I];
    AWinEnd[I] := LCum / ATotalMs;
  end;
end;

procedure TTurnAnimation.Update(const ADeltaMs: Single);
begin
  if FDone or (FStage = 0) then
  begin
    Exit;
  end;

  // 단계별 지속시간(ms)
  var LDur: Single := 240.0;
  var LDrawWinStart, LDrawFlyEnd, LDrawWinEnd: TArray<Single>;
  case FStage of
    2:
      begin
        if Length(FDrawn) > 1 then
        begin
          // 보너스패가 나와 다시 뒤집은 경우: 카드별 구간(뒤집기+보너스 정지시간)을 계산해 총 시간으로 씀
          ComputeDrawWindows(LDrawWinStart, LDrawFlyEnd, LDrawWinEnd, LDur);
        end
        else
        begin
          LDur := 320;
        end;
      end;
    3:
      begin
        LDur := 220;   // 멈춤
      end;
    4:
      begin
        LDur := 260;
        if FStealCount > 0 then
        begin
          LDur := 620;   // 상대에게서 피를 뺏어올 땐 눈에 띄도록 느리게
        end;
      end;
  end;

  FT := FT + ADeltaMs / LDur;   // 매니저 델타에 배속이 이미 반영돼 있다

  // 보너스패로 여러 장을 순서대로 뒤집는 중이면, 새 카드의 구간에 들어설 때마다 뒤집기 소리 재생
  // + 그 카드도 보너스패면 "한장 더~" 안내를 다시 띄운다(또 이어서 뒤집힘을 알림)
  if (FStage = 2) and (Length(FDrawn) > 1) then
  begin
    var LWinIdx := 0;
    for var I := 0 to High(LDrawWinStart) do
    begin
      if FT >= LDrawWinStart[I] then
      begin
        LWinIdx := I;
      end;
    end;

    if LWinIdx > FDrawSoundIdx then
    begin
      FDrawSoundIdx := LWinIdx;
      TGostopAudio.Instance.Play('card_flip');
      // 이 보너스패가 뒷패의 마지막 장이면(체인에서 더 이어질 카드가 없으면) 안내하지 않는다.
      if (FDrawn[LWinIdx].Kind = hkBonus) and (LWinIdx < High(FDrawn)) then
      begin
        FTurnHost.QueueEffect('한장 더~');
      end;

      // 마지막 장(실제 결과가 나오는 카드)의 구간이 시작되면, 그제서야 이번 턴의 결과 배너(뻑! 등)를
      // 큐에 올린다 — "한장 더~"가 먼저 다 보인 뒤 이어서 결과 배너가 뜸(ApplyStageStart에서 미룸)
      if (LWinIdx = High(FDrawn)) and (FStage = FEffectStage) then
      begin
        FTurnHost.CollectTurnEffects;
      end;
    end;
  end;

  if FT >= 1 then
  begin
    ApplyStageEnd(FStage);
    AdvanceStage;
  end;
end;

procedure TTurnAnimation.Draw;
begin
  // z-순서(판 요소 위·팝업 아래) 유지를 위해 매니저 최상단 단계에서는 그리지 않는다 — 보드가 DrawFlyers 호출
end;

procedure TTurnAnimation.DrawFlyerCard(const ACenter: TPointF; const AAssetId: string; const AFlip: Boolean;
  const AProgress: Single; const ASquashY: Single);
begin
  var CS := FHost.CardSize;
  var LScaleX := 1.0;
  var LShowBack := False;
  if AFlip then
  begin
    LScaleX := Abs(1 - 2 * AProgress);   // 1→0→1: 중간에 얇아졌다가 다시 펴짐
    LShowBack := AProgress < 0.5;         // 전반부는 뒷면, 후반부는 앞면
  end;

  var LW := CS.Width * LScaleX;
  var LH := CS.Height * ASquashY;   // 착지 임팩트: 도착 막바지에 살짝 눌렸다 펴짐
  FHost.DrawCardRotated(ACenter.X, ACenter.Y, LW, LH, 0, AAssetId, LShowBack);
end;

procedure TTurnAnimation.DrawFlyers;
begin
  // 먹기 직전 짝 위에 얹혀 대기 중인 카드(뒤집기·멈춤 단계에서 표시) — 살짝 기울여 얹음
  if (FStage = 2) or (FStage = 3) then
  begin
    var CS := FHost.CardSize;
    for var I := 0 to High(FRestCards) do
    begin
      FHost.DrawCardRotated(FRestPts[I].X, FRestPts[I].Y, CS.Width, CS.Height, 10, FRestCards[I].AssetId, False);
    end;
  end;

  // 손으로 쥔 패를 내려치는 느낌: 초반에 빠르게 튀어나가 감속(ease-out cubic) + 이동 중 살짝
  // 떠오르는 아치(사인 곡선, 이동거리에 비례해 최대 높이 제한) + 도착 막바지 착지 스쿼시
  var LT := FT;
  var LEase := 1 - (1 - LT) * (1 - LT) * (1 - LT);   // ease-out cubic

  var LSquash := 1.0;
  if LT > 0.82 then
  begin
    var LK := (LT - 0.82) / 0.18;
    LSquash := 1 - 0.16 * Sin(LK * Pi);   // 눌렸다(중간) 다시 펴짐(끝)
  end;

  var LCards: TArray<THwatuCard>;
  var LFlip := False;
  case FStage of
    1:
      begin
        LCards := FPlayed;
      end;
    2:
      begin
        LCards := FDrawn;
        LFlip := True;
      end;
    4:
      begin
        LCards := FCaptured;
      end;
  else
    begin
      Exit;
    end;
  end;

  // 뻑 더미를 뺏기와 함께 먹는 경우(먹기 단계 + 뺏은 피 있음): 뺏은 피는 먼저 싼 무더기 자리로
  // 모이고(전반부), 그 다음 손패·바닥패와 함께 한꺼번에 내 자리로 날아간다(후반부) — 2단 비행
  var LTwoLeg := (FStage = 4) and (FStealCount > 0);

  // 뒤집었는데 보너스패(조커)라 다시 뒤집은 경우: 뒷패 여러 장이 한 번에 뒤집힌다.
  // 동시에 겹쳐 날아가면 몇 장이 어떻게 나왔는지 구분이 안 되므로, 순서대로 하나씩 뒤집혀 보이게
  // 카드별 구간(뒤집기+보너스면 정지시간 포함)을 나눠 쓴다(아직 차례가 안 된 카드는 그리지 않음).
  var LMultiDraw := (FStage = 2) and (Length(FDrawn) > 1);
  var LDrawWinStart, LDrawFlyEnd, LDrawWinEnd: TArray<Single>;
  if LMultiDraw then
  begin
    var LDummyMs: Single;
    ComputeDrawWindows(LDrawWinStart, LDrawFlyEnd, LDrawWinEnd, LDummyMs);
  end;

  // 각 카드가 출발점에서 제자리(타깃)로, 직선이 아니라 아치를 그리며 날아감
  for var I := 0 to High(LCards) do
  begin
    if (I > High(FFlySources)) or (I > High(FFlyTargets)) then
    begin
      Break;
    end;

    var LSrc := FFlySources[I];
    var LDst := FFlyTargets[I];
    var LLocalT := LT;
    var LLocalEase := LEase;

    if LMultiDraw and (I <= High(LDrawWinStart)) then
    begin
      if LT < LDrawWinStart[I] then
      begin
        Continue;   // 아직 이 카드 차례가 아님 — 뒷패에 남아있는 것처럼 그리지 않음
      end;

      // 구간 내에서: 앞부분(WinStart~FlyEnd)은 실제 날아가는 구간, 나머지(~WinEnd)는 착지 후
      // 그대로 멈춰 있는 정지시간(보너스패일 때만 존재 — 안내를 읽을 시간)
      if LT >= LDrawFlyEnd[I] then
      begin
        LLocalT := 1;
      end
      else
      begin
        LLocalT := (LT - LDrawWinStart[I]) / (LDrawFlyEnd[I] - LDrawWinStart[I]);
      end;

      LLocalEase := 1 - (1 - LLocalT) * (1 - LLocalT) * (1 - LLocalT);   // ease-out cubic
    end;

    if LTwoLeg and (I <= High(FFlyIsPi)) then
    begin
      if FFlyIsPi[I] then
      begin
        // 뺏은 피: 1구간(상대 자리 → 싼 무더기 자리), 2구간(싼 무더기 자리 → 내 자리)
        if LT < 0.5 then
        begin
          LDst := FConvergePt;
          LLocalT := LT / 0.5;
        end
        else
        begin
          LSrc := FConvergePt;
          LLocalT := (LT - 0.5) / 0.5;
        end;
      end
      else
      begin
        // 손패·바닥패 등: 전반부는 싼 무더기 자리에서 대기하다 후반부에 다 같이 이동
        if LT < 0.5 then
        begin
          LDst := LSrc;
          LLocalT := 0;
        end
        else
        begin
          LLocalT := (LT - 0.5) / 0.5;
        end;
      end;

      LLocalEase := 1 - (1 - LLocalT) * (1 - LLocalT) * (1 - LLocalT);   // ease-out cubic
    end;

    var LDX := LDst.X - LSrc.X;
    var LDY := LDst.Y - LSrc.Y;
    var LDist := Sqrt(LDX * LDX + LDY * LDY);
    var LArcH := Min(70.0, LDist * 0.14);
    var LArc := Sin(LLocalT * Pi) * LArcH;

    var LP := PointF(LSrc.X + LDX * LLocalEase, LSrc.Y + LDY * LLocalEase - LArc);
    DrawFlyerCard(LP, LCards[I].AssetId, LFlip, LLocalEase, LSquash);
  end;
end;
{$ENDREGION}

end.
