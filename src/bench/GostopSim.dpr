program GostopSim;

// [시뮬레이터 전용 콘솔 앱 — SIMULATOR 정의 빌드] 하드코딩하기 힘든 특수 상황(총통·역고·4고·쇼당 등)을
// 재현할 '플레이 레코드'를 생성한다. 판을 반복해서 돌리다 목표 상황이 나오면 그 판의 { 설정 + 딜 덱 순서 +
// 진행 수 }를 파일로 저장한다. 앱을 Gostop.exe --replay <파일> 로 실행하면 그 상황을 바로 재현·검증할 수 있다.
//
// 파라미터 없이 실행하면 사용법을 보여준다.
//
// 빌드: build-sim.ps1 (dcc64 -DSIMULATOR, {$APPTYPE CONSOLE})

{$APPTYPE CONSOLE}
{$DEFINE SIMULATOR}

uses
  System.SysUtils,
  System.Math,
  System.Generics.Collections,
  Gostop.Engine.Cards in '..\engine\Gostop.Engine.Cards.pas',
  Gostop.Engine.Deck in '..\engine\Gostop.Engine.Deck.pas',
  Gostop.Engine.Deal in '..\engine\Gostop.Engine.Deal.pas',
  Gostop.Engine.Score in '..\engine\Gostop.Engine.Score.pas',
  Gostop.Engine.Play in '..\engine\Gostop.Engine.Play.pas',
  Gostop.Engine.AI in '..\engine\Gostop.Engine.AI.pas',
  Gostop.Engine.Shodang in '..\engine\Gostop.Engine.Shodang.pas',
  Gostop.Sim.Replay in '..\engine\Gostop.Sim.Replay.pas';

type
  // 목표 상황 카탈로그. Deal=딜(덱)만으로 재현되는지(True) / 플레이 진행이 필요한지(False).
  TTargetInfo = record
    Key: string;
    Deal: Boolean;
    Desc: string;
  end;

const
  // 고스톱 4인은 광팔기/죽음으로 항상 3명이 친다 → 시뮬은 2/3인만 다룬다(4인 전용 광팔기는 제외).
  TARGETS: array [0 .. 18] of TTargetInfo = (
    (Key: '탄';     Deal: False; Desc: '최대 점수 판(3인) — 판 조작 재현(점수 최대화 탐색)'),
    (Key: '총통';   Deal: True;  Desc: '손패 같은 월 4장 → 즉시 승리'),
    (Key: '첫뻑';   Deal: True;  Desc: '딜 시 바닥 같은 월 3장'),
    (Key: '보너스'; Deal: True;  Desc: '보너스패가 손패에'),
    (Key: '쇼당';   Deal: False; Desc: '3인 쇼당 성립(받기/거절 UI)'),
    (Key: '고';     Deal: False; Desc: '3점 이상 → 고/스톱 UI'),
    (Key: '3고';    Deal: False; Desc: '고 3회'),
    (Key: '4고';    Deal: False; Desc: '고 4회'),
    (Key: '역고';   Deal: False; Desc: '상대가 내 뒤 고'),
    (Key: '뻑';     Deal: False; Desc: '캡처 뻑'),
    (Key: '따닥';   Deal: False; Desc: '따닥'),
    (Key: '쪽';     Deal: False; Desc: '쪽'),
    (Key: '싹쓸이'; Deal: False; Desc: '싹쓸이'),
    (Key: '폭탄';   Deal: False; Desc: '폭탄 선언'),
    (Key: '흔들기'; Deal: False; Desc: '흔들기 선언'),
    (Key: '나가리'; Deal: False; Desc: '무승부'),
    (Key: '광박';   Deal: False; Desc: '정산 광박'),
    (Key: '피박';   Deal: False; Desc: '정산 피박'),
    (Key: '고박';   Deal: False; Desc: '정산 고박')
  );

// ── 사용법 ──────────────────────────────────────────────────────────────────
procedure PrintUsage;
begin
  Writeln('고스톱 시뮬레이터 — 특수 상황 재현용 플레이 레코드 생성');
  Writeln('');
  Writeln('사용법:');
  Writeln('  GostopSim <목표> <출력파일> [옵션]');
  Writeln('');
  Writeln('옵션:');
  Writeln('  -n <판수>     최대 시도 판수 (기본 200000)');
  Writeln('  -p <인원>     인원수 2/3 (기본 3). 고스톱 4인은 광팔기/죽음으로 결국 3명이 치므로 2/3만 지원');
  Writeln('  -d <난이도>   30/50/70/100 (기본 70)');
  Writeln('  -m <점수>     [탄 전용] 승자 Net이 이 점수 이상인 판이 나올 때까지 탐색(기본 0=최고값)');
  Writeln('  --list        목표 목록 출력');
  Writeln('  --verify <파일>  저장된 레코드를 헤드리스로 재생해 결정론 재현을 검증');
  Writeln('');
  Writeln('목표(target): 재현할 상황 키 (--list 로 전체 확인)');
  Writeln('  딜만으로 재현:     총통, 첫뻑, 보너스');
  Writeln('  플레이(현재 지원): 고, 3고, 4고, 역고, 나가리, 폭탄, 흔들기');
  Writeln('  최대 점수 판:      탄 (3인 전용 · 점수 최대화 탐색)');
  Writeln('  플레이(미지원):    쇼당, 뻑, 따닥, 쪽, 싹쓸이, 광박, 피박, 고박');
  Writeln('');
  Writeln('예:');
  Writeln('  GostopSim 총통 records\chongtong.rec');
  Writeln('  GostopSim 4고 records\4go.rec -p 3 -n 500000');
  Writeln('  GostopSim 탄 records\tan.rec -m 2000 -n 500000   (2000점 이상 나올 때까지)');
  Writeln('  GostopSim --verify records\4go.rec');
end;

procedure PrintList;
begin
  Writeln('목표 카탈로그:');
  Writeln(Format('  %-8s %-6s %s', ['키', '재현', '설명']));
  for var LT in TARGETS do
  begin
    var LKind: string := '딜';
    if not LT.Deal then
    begin
      LKind := '플레이';
    end;

    Writeln(Format('  %-8s %-6s %s', [LT.Key, LKind, LT.Desc]));
  end;
end;

function FindTarget(const AKey: string; out AInfo: TTargetInfo): Boolean;
begin
  for var LT in TARGETS do
  begin
    if SameText(LT.Key, AKey) then
    begin
      AInfo := LT;
      Exit(True);
    end;
  end;

  Result := False;
end;

// ── 딜 기반 탐지기 ───────────────────────────────────────────────────────────
// 손패에 같은 월 4장(총통)이 있으면 그 플레이어 인덱스, 없으면 -1.
function DetectChongtong(const ATable: TTableState): Integer;
begin
  for var P := 0 to ATable.PlayerCount - 1 do
  begin
    var LMonth: array [1 .. 12] of Integer;
    for var M := 1 to 12 do
    begin
      LMonth[M] := 0;
    end;

    for var LCard in ATable.Hand(P) do
    begin
      if (LCard.Month >= 1) and (LCard.Month <= 12) then
      begin
        Inc(LMonth[LCard.Month]);
        if LMonth[LCard.Month] >= 4 then
        begin
          Exit(P);
        end;
      end;
    end;
  end;

  Result := -1;
end;

// 바닥에 같은 월 3장(첫뻑)이면 True.
function DetectFirstBbeok(const ATable: TTableState): Boolean;
begin
  var LMonth: array [1 .. 12] of Integer;
  for var M := 1 to 12 do
  begin
    LMonth[M] := 0;
  end;

  for var LCard in ATable.Floor do
  begin
    if (LCard.Month >= 1) and (LCard.Month <= 12) then
    begin
      Inc(LMonth[LCard.Month]);
      if LMonth[LCard.Month] >= 3 then
      begin
        Exit(True);
      end;
    end;
  end;

  Result := False;
end;

// 손패에 보너스패가 있으면 True.
function DetectBonus(const ATable: TTableState): Boolean;
begin
  for var P := 0 to ATable.PlayerCount - 1 do
  begin
    for var LCard in ATable.Hand(P) do
    begin
      if LCard.Kind = hkBonus then
      begin
        Exit(True);
      end;
    end;
  end;

  Result := False;
end;

function DealMatches(const AKey: string; const ATable: TTableState): Boolean;
begin
  if SameText(AKey, '총통') then
  begin
    Exit(DetectChongtong(ATable) >= 0);
  end;

  if SameText(AKey, '첫뻑') then
  begin
    Exit(DetectFirstBbeok(ATable));
  end;

  if SameText(AKey, '보너스') then
  begin
    Exit(DetectBonus(ATable));
  end;

  Result := False;
end;

// ── 딜 기반 상황 탐색·저장 ───────────────────────────────────────────────────
function RunDealSearch(const AKey, AOut: string; const APlayers, ASkill, AMaxTries: Integer): Boolean;
begin
  Result := False;
  var LOptions := TDeckOptions.WithBonus(3);   // 보너스 포함(총통·보너스 탐지에 유리)
  var LConfig := TDealConfig.ForPlayers(APlayers);

  for var LTry := 1 to AMaxTries do
  begin
    var LDeck := TDeck.Create(LOptions);
    try
      LDeck.ShuffleSecure;

      // 딜 전 덱 순서 스냅샷(재현용)
      var LDeckAssets: TArray<string>;
      SetLength(LDeckAssets, LDeck.Cards.Count);
      for var I := 0 to LDeck.Cards.Count - 1 do
      begin
        LDeckAssets[I] := LDeck.Cards[I].AssetId;
      end;

      var LTable := TDealer.Deal(LDeck, LConfig);
      try
        if DealMatches(AKey, LTable) then
        begin
          var LRec := Default(TPlayRecord);
          LRec.PlayerCount := APlayers;
          LRec.AiSkill := ASkill;
          LRec.HumanRow := -1;   // 관전(전 AI)로 재생
          LRec.Bonus := True;
          LRec.DeckAssets := LDeckAssets;
          LRec.SeonWinner := -1;
          LRec.TargetSituation := AKey;
          LRec.Note := Format('%d인 · 시도 %d회차', [APlayers, LTry]);
          LRec.SaveToFile(AOut);

          Writeln(Format('발견! (시도 %d회) → %s', [LTry, AOut]));
          Exit(True);
        end;
      finally
        LTable.Free;
      end;
    finally
      LDeck.Free;
    end;

    if (LTry mod 20000) = 0 then
    begin
      Writeln(Format('  ...%d회 시도 중', [LTry]));
    end;
  end;

  Writeln(Format('%d회 안에 "%s" 상황을 못 찾았습니다. -n 으로 시도 횟수를 늘려보세요.', [AMaxTries, AKey]));
end;

// ── 플레이 기반 탐지(이동 로그 + 결과) ──────────────────────────────────────
// 목표 키가 '기록된 수(move) + 승자'만으로 탐지 가능한 것인지.
// (뻑·따닥·쪽·싹쓸이·광박·피박·고박은 이벤트/정산 내역이 필요해 아직 미지원, 쇼당은 3인 전용 별도 경로.)
function IsMoveDetectable(const AKey: string): Boolean;
begin
  Result := SameText(AKey, '고') or SameText(AKey, '3고') or SameText(AKey, '4고')
    or SameText(AKey, '역고') or SameText(AKey, '나가리') or SameText(AKey, '폭탄')
    or SameText(AKey, '흔들기');
end;

// AWinner: 승자 인덱스(-1=나가리).
function PlayMatches(const AKey: string; const AMoves: TArray<TSimMove>;
  const AWinner: Integer): Boolean;
begin
  var LGo: array [0 .. 3] of Integer;
  for var I := 0 to 3 do
  begin
    LGo[I] := 0;
  end;

  var LHasBomb := False;
  var LHasShake := False;
  for var LM in AMoves do
  begin
    case LM.Kind of
      smkGo:
        begin
          if (LM.Player >= 0) and (LM.Player <= 3) then
          begin
            Inc(LGo[LM.Player]);
          end;
        end;
      smkBomb:
        begin
          LHasBomb := True;
        end;
      smkShake:
        begin
          LHasShake := True;
        end;
    end;
  end;

  var LMaxGo := 0;
  var LGoers := 0;
  for var I := 0 to 3 do
  begin
    if LGo[I] > LMaxGo then
    begin
      LMaxGo := LGo[I];
    end;

    if LGo[I] > 0 then
    begin
      Inc(LGoers);
    end;
  end;

  if SameText(AKey, '4고') then
  begin
    Exit(LMaxGo >= 4);
  end;

  if SameText(AKey, '3고') then
  begin
    Exit(LMaxGo >= 3);
  end;

  if SameText(AKey, '고') then
  begin
    Exit(LMaxGo >= 1);
  end;

  if SameText(AKey, '역고') then
  begin
    Exit(LGoers >= 2);
  end;

  if SameText(AKey, '나가리') then
  begin
    Exit(AWinner < 0);
  end;

  if SameText(AKey, '폭탄') then
  begin
    Exit(LHasBomb);
  end;

  if SameText(AKey, '흔들기') then
  begin
    Exit(LHasShake);
  end;

  Result := False;
end;

// 2/3인 한 판을 엔진으로 직접 돌린다(협상 없음). 실제 진행 엔진만 SimRecord로 기록.
// AWinner=승자 인덱스(-1=나가리), AWinnerNet=승자 순손익(정산 점수 규모, 나가리·미종료 시 0). 반환=진행한 수.
function RunEngineGame(const ADeck: TDeck; const AAis: TArray<IPlayerAgent>; const APlayers: Integer;
  const AOptions: TScoreOptions; out AWinner: Integer; out AWinnerNet: Integer;
  out ASettle: TArray<TPlayerResult>): Integer;
const
  PLAY_CAP = 2000;   // 정상 판은 수십 수. 폭주 방어용 상한.
begin
  AWinner := -1;
  AWinnerNet := 0;
  Result := 0;

  var LNames: TArray<string>;
  SetLength(LNames, APlayers);
  for var S := 0 to APlayers - 1 do
  begin
    LNames[S] := 'P' + IntToStr(S);
  end;

  // 보드와 동일한 피박 기준(SetupAgentsAndEngine): 3인+ 5피 이하, 2인 7피 이하.
  // 이걸 맞춰야 정산 점수(탄 Net 등)가 실제 화면 표시와 일치한다.
  var LOpt := AOptions;
  if APlayers >= 3 then
  begin
    LOpt.PibakMaxJunk := 5;
  end
  else
  begin
    LOpt.PibakMaxJunk := 7;
  end;

  var LTable := TDealer.Deal(ADeck, TDealConfig.ForPlayers(APlayers));
  try
    var LGame := TGameSetup.FromDeal(LTable, LNames);
    try
      var LEngine := TTurnEngine.Create(LGame, LOpt);
      try
        LEngine.SimRecord := True;   // 이 엔진의 액션만 기록(AI 수읽기 시뮬 엔진은 기록 안 함)
        // 딜 직후 자동 처리(보드와 동일 순서)
        LEngine.ApplyFloorBonus;
        LEngine.ApplyFloorChongtong;
        LEngine.ApplyHandChongtong;
        LEngine.ApplyFloorBbeok;

        while (LGame.Phase <> gpFinished) and (Result < PLAY_CAP) do
        begin
          AAis[LGame.Current].Act(LEngine);
          Inc(Result);
        end;

        ASettle := LEngine.FinalSettlement;   // 정산 확정
        AWinner := LGame.Winner;
        if (AWinner >= 0) and (AWinner <= High(ASettle)) then
        begin
          AWinnerNet := ASettle[AWinner].Net;
        end;
      finally
        LEngine.Free;
      end;
    finally
      LGame.Free;
    end;
  finally
    LTable.Free;
  end;
end;

// 2/3인 한 판을 AI로 돌리며 엔진 액션을 기록하고, 목표 상황이면 레코드를 저장한다.
function RunPlaySearch(const AKey, AOut: string; const APlayers, ASkill, AMaxTries: Integer): Boolean;
begin
  Result := False;
  var LOptions := TScoreOptions.Default;

  for var LTry := 1 to AMaxTries do
  begin
    var LDeck := TDeck.Create(TDeckOptions.WithBonus(3));
    var LAis: TArray<TAiPlayer>;
    SetLength(LAis, APlayers);
    for var S := 0 to APlayers - 1 do
    begin
      LAis[S] := TAiPlayer.Create(ASkill, UInt64(LTry) * 4 + Cardinal(S) + 1);
    end;

    try
      LDeck.ShuffleSecure;

      var LDeckAssets: TArray<string>;
      SetLength(LDeckAssets, LDeck.Cards.Count);
      for var I := 0 to LDeck.Cards.Count - 1 do
      begin
        LDeckAssets[I] := LDeck.Cards[I].AssetId;
      end;

      var LWinner := -1;
      var LWinnerNet := 0;

      // 엔진 직접 구동(TAiPlayer → IPlayerAgent). 실제 진행 엔진만 기록.
      var LIfaces: TArray<IPlayerAgent>;
      SetLength(LIfaces, APlayers);
      for var S := 0 to APlayers - 1 do
      begin
        LIfaces[S] := LAis[S];
      end;

      var LSettle: TArray<TPlayerResult>;
      SimBeginRecord;
      RunEngineGame(LDeck, LIfaces, APlayers, LOptions, LWinner, LWinnerNet, LSettle);
      GSimMode := smIdle;
      var LMoves := SimRecordedMoves;

      if PlayMatches(AKey, LMoves, LWinner) then
      begin
        var LRec := Default(TPlayRecord);
        LRec.PlayerCount := APlayers;
        LRec.AiSkill := ASkill;
        LRec.HumanRow := -1;
        LRec.Bonus := True;
        LRec.DeckAssets := LDeckAssets;
        LRec.SeonWinner := -1;
        LRec.TargetSituation := AKey;
        LRec.Note := Format('%d인 · 시도 %d회차 · 수 %d개', [APlayers, LTry, Length(LMoves)]);
        for var LM in LMoves do
        begin
          LRec.Moves := LRec.Moves + [LM];
        end;

        LRec.SaveToFile(AOut);
        Writeln(Format('발견! (시도 %d회, 수 %d개) → %s', [LTry, Length(LMoves), AOut]));
        Result := True;
      end;
    finally
      LDeck.Free;
      for var S := 0 to APlayers - 1 do
      begin
        LAis[S].Free;
      end;
    end;

    if Result then
    begin
      Exit;
    end;

    if (LTry mod 5000) = 0 then
    begin
      Writeln(Format('  ...%d회 시도 중', [LTry]));
    end;
  end;

  Writeln(Format('%d회 안에 "%s" 상황을 못 찾았습니다. -n 으로 늘려보세요.', [AMaxTries, AKey]));
end;

// ── 탄(최대 점수 판) 탐색 ────────────────────────────────────────────────────
// 탄 = 최대 점수가 나오도록 조작된 판. 여기서는 공격적 AI(배짱·욕심 최대)로 3인 판을 N번 돌려,
// 승자 순손익(정산 규모)이 가장 큰 판을 탄으로 저장한다(덱+수 레코드 → 그대로 재현 가능).
// AMinScore>0 이면 승자 Net이 그 값 이상인 판이 나오는 즉시 저장하고 멈춘다(목표 도달 탐색).
// 0 이면 AMaxTries 판 중 최고 Net 을 저장한다(기존 동작).
function RunTanSearch(const AOut: string; const ASkill, AMaxTries, AMinScore: Integer): Boolean;
begin
  Result := False;
  var LOptions := TScoreOptions.Default;
  var LBestNet := 0;
  var LBestMoves: TArray<TSimMove>;
  var LBestDeck: TArray<string>;
  var LBestTry := 0;
  var LReached := False;

  for var LTry := 1 to AMaxTries do
  begin
    // 조작된 판(탄): 강한 공격자 1명 + 약한 희생자 2명. 한 명이 판을 쓸어담아 두 패자 모두
    // 광박·피박·멍박이 걸리고 고 수도 커져 큰 점수가 나올 확률이 급증한다.
    var LDeck := TDeck.Create(TDeckOptions.WithBonus(3));
    var LAis: TArray<TAiPlayer>;
    SetLength(LAis, 3);
    for var S := 0 to 2 do
    begin
      if S = 0 then
      begin
        // 강한 공격자: 판을 쓸어담고 고를 계속 불러 배수를 키운다
        LAis[S] := TAiPlayer.Create(100, UInt64(LTry) * 4 + Cardinal(S) + 1);
        LAis[S].GoBias := 95;
        LAis[S].Greed := 95;
      end
      else
      begin
        // 약한 희생자: 잘 못 먹어 광박·피박·멍박에 걸린다
        LAis[S] := TAiPlayer.Create(25, UInt64(LTry) * 4 + Cardinal(S) + 1);
        LAis[S].GoBias := 10;
        LAis[S].Greed := 15;
      end;
    end;

    try
      LDeck.ShuffleSecure;

      var LDeckAssets: TArray<string>;
      SetLength(LDeckAssets, LDeck.Cards.Count);
      for var I := 0 to LDeck.Cards.Count - 1 do
      begin
        LDeckAssets[I] := LDeck.Cards[I].AssetId;
      end;

      var LWinner := -1;
      var LNet := 0;
      var LIfaces: TArray<IPlayerAgent>;
      SetLength(LIfaces, 3);
      for var S := 0 to 2 do
      begin
        LIfaces[S] := LAis[S];
      end;

      var LSettle: TArray<TPlayerResult>;
      SimBeginRecord;
      RunEngineGame(LDeck, LIfaces, 3, LOptions, LWinner, LNet, LSettle);
      GSimMode := smIdle;

      if (LWinner >= 0) and (LNet > LBestNet) then
      begin
        LBestNet := LNet;
        LBestMoves := Copy(SimRecordedMoves);
        LBestDeck := Copy(LDeckAssets);
        LBestTry := LTry;
        Writeln(Format('  신기록 Net=%d (시도 %d, 수 %d개)', [LBestNet, LTry, Length(LBestMoves)]));
        if (AMinScore > 0) and (LBestNet >= AMinScore) then
        begin
          LReached := True;
        end;
      end;
    finally
      LDeck.Free;
      for var S := 0 to 2 do
      begin
        LAis[S].Free;
      end;
    end;

    if LReached then
    begin
      Writeln(Format('  목표 %d점 도달! (Net=%d, 시도 %d)', [AMinScore, LBestNet, LBestTry]));
      Break;
    end;

    if (LTry mod 5000) = 0 then
    begin
      Writeln(Format('  ...%d회 시도 중 (현재 최고 Net=%d)', [LTry, LBestNet]));
    end;
  end;

  if LBestNet > 0 then
  begin
    var LRec := Default(TPlayRecord);
    LRec.PlayerCount := 3;
    LRec.AiSkill := ASkill;
    LRec.HumanRow := -1;
    LRec.Bonus := True;
    LRec.DeckAssets := LBestDeck;
    LRec.SeonWinner := -1;
    LRec.TargetSituation := '탄';
    LRec.Note := Format('3인 탄 · 최고 Net=%d · 시도 %d회차 · 수 %d개', [LBestNet, LBestTry, Length(LBestMoves)]);
    LRec.Moves := LBestMoves;
    LRec.SaveToFile(AOut);
    Writeln(Format('탄 저장! 최고 점수(Net)=%d (시도 %d회, 수 %d개) → %s',
      [LBestNet, LBestTry, Length(LBestMoves), AOut]));
    Result := True;
  end
  else
  begin
    Writeln('탄을 못 만들었습니다(승자 있는 판이 없음). -n 으로 늘려보세요.');
  end;
end;

function EventKindName(const AKind: TPlayEventKind): string; forward;

// 멍박(열끗박)은 정상 플레이에서 거의 안 나오므로(승자 열끗 7+·패자 열끗 0), 로직이 살아 있는지 구성 테스트로
// 직접 확인한다: 열끗 7장을 가진 승자 vs 열끗 0장인 패자로 정산해 Meongbak 플래그가 서는지 본다.
function RunMeongbakCheck: Boolean;
begin
  var LOptions := TScoreOptions.Default;
  LOptions.PibakMaxJunk := 5;

  var LWin := TList<THwatuCard>.Create;
  var LLose := TList<THwatuCard>.Create;
  try
    // 승자: 광 3장(광으로 이김) + 열끗(hkAnimal) 7장 → 열끗으로 이긴 게 아니라 '열끗 7장 보유'가 핵심
    var LGwang := 0;
    for var LC in THwatuCatalog.Standard do
    begin
      if (LC.Kind = hkBright) and (LGwang < 3) then
      begin
        LWin.Add(LC);
        Inc(LGwang);
      end;
    end;

    for var LC in THwatuCatalog.Standard do
    begin
      var LAn := 0;
      for var LW in LWin do
      begin
        if LW.Kind = hkAnimal then
        begin
          Inc(LAn);
        end;
      end;

      if (LC.Kind = hkAnimal) and (LAn < 7) then
      begin
        LWin.Add(LC);
      end;
    end;

    // 패자: 열끗 0장(피만 몇 장)
    var LPi := 0;
    for var LC in THwatuCatalog.Standard do
    begin
      if (LC.Kind = hkJunk) and (LPi < 4) then
      begin
        LLose.Add(LC);
        Inc(LPi);
      end;
    end;

    var LWinBd := TScorer.Evaluate(LWin, LOptions);
    var LLoseBd := TScorer.Evaluate(LLose, LOptions);
    var LSettle := TScorer.Settle(LWinBd, LLoseBd, 0, 0, LOptions);

    Writeln(Format('멍박 로직 확인: 승자 광 %d장(광점 %d)·열끗 %d장 · 패자 열끗 %d장 → 멍박=%s (기대 True)',
      [LWinBd.BrightCount, LWinBd.BrightPoints, LWinBd.AnimalCount, LLoseBd.AnimalCount, BoolToStr(LSettle.Meongbak, True)]));
    Result := LSettle.Meongbak;
    if not Result then
    begin
      Writeln('  [경고] 조건을 만족하는데 멍박이 서지 않음 — 로직 점검 필요.');
    end;
  finally
    LWin.Free;
    LLose.Free;
  end;
end;


// ── 이벤트/룰 커버리지 ───────────────────────────────────────────────────────
// 전원 AI로 N판 돌려 모든 이벤트 종류와 박(정산 룰)의 발생 횟수를 센다. 0회면 미검증(특수 셋업 필요)
// 또는 죽은 로직 후보다. memory: 발동 카운터로 확인.
function RunEventCoverage(const AGames: Integer): Boolean;
var
  LEvtCount: array [TPlayEventKind] of Integer;
begin
  var LOptions := TScoreOptions.Default;
  LOptions.PibakMaxJunk := 5;

  for var LK := Low(TPlayEventKind) to High(TPlayEventKind) do
  begin
    LEvtCount[LK] := 0;
  end;

  var LPibak := 0;
  var LGwangbak := 0;
  var LMeongbak := 0;
  var LGobak := 0;
  var LReverseGo := 0;
  var LNagari := 0;
  var LFinished := 0;

  for var G := 0 to AGames - 1 do
  begin
    var LDeck := TDeck.Create(TDeckOptions.WithBonus(3));
    try
      LDeck.ShuffleSecure;
      var LTable := TDealer.Deal(LDeck, TDealConfig.ForPlayers(3));
      try
        var LGame := TGameSetup.FromDeal(LTable, ['P0', 'P1', 'P2']);
        try
          var LEngine := TTurnEngine.Create(LGame, LOptions);
          try
            LEngine.SimRecord := False;
            LEngine.OnEvent := procedure(AEvt: TPlayEvent)
              begin
                Inc(LEvtCount[AEvt.Kind]);
              end;

            LEngine.ApplyFloorBonus;
            LEngine.ApplyFloorChongtong;
            LEngine.ApplyHandChongtong;
            LEngine.ApplyFloorBbeok;

            var LAis: TArray<TAiPlayer>;
            SetLength(LAis, 3);
            for var P := 0 to 2 do
            begin
              LAis[P] := TAiPlayer.Create(100, UInt64(5000011 * (G + 1) + P * 89 + 7));
            end;

            try
              var LGuard := 0;
              while (LGame.Phase <> gpFinished) and (LGuard < 2000) do
              begin
                LAis[LGame.Current].Act(LEngine);
                Inc(LGuard);
              end;

              if LGame.Winner >= 0 then
              begin
                Inc(LFinished);
                var LSettle := LEngine.FinalSettlement;
                var LHasP := False;
                var LHasG := False;
                var LHasM := False;
                var LHasGo := False;
                var LHasR := False;
                for var I := 0 to High(LSettle) do
                begin
                  if LSettle[I].Pibak then LHasP := True;
                  if LSettle[I].Gwangbak then LHasG := True;
                  if LSettle[I].Meongbak then LHasM := True;
                  if LSettle[I].Gobak then LHasGo := True;
                  if LSettle[I].ReverseGo then LHasR := True;
                end;

                if LHasP then Inc(LPibak);
                if LHasG then Inc(LGwangbak);
                if LHasM then Inc(LMeongbak);
                if LHasGo then Inc(LGobak);
                if LHasR then Inc(LReverseGo);
              end
              else
              begin
                Inc(LNagari);
              end;
            finally
              for var P := 0 to 2 do
              begin
                LAis[P].Free;
              end;
            end;
          finally
            LEngine.Free;
          end;
        finally
          LGame.Free;
        end;
      finally
        LTable.Free;
      end;
    finally
      LDeck.Free;
    end;
  end;

  Writeln(Format('이벤트/룰 커버리지 · %d판(전원 AI 실력100) · 승부 %d / 나가리 %d:', [AGames, LFinished, LNagari]));
  Writeln('[이벤트 종류별 발생 횟수]');
  for var LK := Low(TPlayEventKind) to High(TPlayEventKind) do
  begin
    var LMark := '';
    if LEvtCount[LK] = 0 then
    begin
      LMark := '   ← 0회(미발생)';
    end;

    Writeln(Format('  %-14s %6d%s', [EventKindName(LK), LEvtCount[LK], LMark]));
  end;

  Writeln('[정산 룰(박) 발생 판수]');
  Writeln(Format('  피박 %d · 광박 %d · 멍박 %d · 고박 %d · 역고 %d', [LPibak, LGwangbak, LMeongbak, LGobak, LReverseGo]));
  Result := True;
end;

// ── 쇼당 상황 감사 ───────────────────────────────────────────────────────────
// 여러 판을 돌려 쇼당 성립 국면을 N개 찾고, 각각이 정석대로인지 요약한다: 위협(비광/고 규칙 통과) +
// 호출자가 '그냥 쳤을 때' 승률(낮아야 정상 — 지는 자가 건다) + 두 상대의 수락/거절(약자가 수락).
function RunShodangAudit(const ACount: Integer): Boolean;
const
  PLAY_CAP = 2000;
  WIN_SIMS = 24;   // 호출자 계속-승률 측정용 클론 판수
begin
  var LOptions := TScoreOptions.Default;
  LOptions.PibakMaxJunk := 5;

  Writeln(Format('쇼당 상황 감사 · 목표 %d개(실력100):', [ACount]));
  var LFound := 0;
  var LTry := 0;
  while (LFound < ACount) and (LTry < 200000) do
  begin
    Inc(LTry);
    var LDeck := TDeck.Create(TDeckOptions.WithBonus(3));
    try
      LDeck.ShuffleSecure;
      var LTable := TDealer.Deal(LDeck, TDealConfig.ForPlayers(3));
      try
        var LGame := TGameSetup.FromDeal(LTable, ['P0', 'P1', 'P2']);
        try
          var LEngine := TTurnEngine.Create(LGame, LOptions);
          try
            LEngine.SimRecord := False;
            LEngine.ApplyFloorBonus;
            LEngine.ApplyFloorChongtong;
            LEngine.ApplyHandChongtong;
            LEngine.ApplyFloorBbeok;

            var LAis: TArray<TAiPlayer>;
            SetLength(LAis, 3);
            for var P := 0 to 2 do
            begin
              LAis[P] := TAiPlayer.Create(100, UInt64(LTry) * 7 + Cardinal(P) + 1);
            end;

            try
              var LHit := False;
              var LPlays := 0;
              while (LGame.Phase <> gpFinished) and (LPlays < PLAY_CAP) do
              begin
                if (LGame.Phase = gpPlaying) and TShodang.Detect(LGame, LGame.Current).Callable
                  and LAis[LGame.Current].ShouldCallShodang(LEngine) then
                begin
                  LHit := True;
                  Break;
                end;

                LAis[LGame.Current].Act(LEngine);
                Inc(LPlays);
              end;

              if LHit then
              begin
                Inc(LFound);
                var LCaller := LGame.Current;
                var LDet := TShodang.Detect(LGame, LCaller);
                var LThreats := '';
                for var LT in LDet.Threats do
                begin
                  LThreats := LThreats + Format('P%d:%s ', [LT.Opponent, LT.Group]);
                end;

                // 호출자가 그냥 쳤을 때(쇼당 안 걸고 계속) 승률 — 지는 자가 걸어야 정상이므로 낮아야 한다
                var LCallerWins := 0;
                for var S := 0 to WIN_SIMS - 1 do
                begin
                  var LG := LGame.Clone;
                  try
                    var LE := TTurnEngine.Create(LG, LOptions);
                    try
                      var LSimAis: TArray<TAiPlayer>;
                      SetLength(LSimAis, 3);
                      for var P := 0 to 2 do
                      begin
                        LSimAis[P] := TAiPlayer.Create(100, UInt64(9000011 * (S + 1) + P * 97 + 3));
                      end;

                      try
                        var LG2 := 0;
                        while (LG.Phase <> gpFinished) and (LG2 < PLAY_CAP) do
                        begin
                          LSimAis[LG.Current].Act(LE);
                          Inc(LG2);
                        end;

                        if LG.Winner = LCaller then
                        begin
                          Inc(LCallerWins);
                        end;
                      finally
                        for var P := 0 to 2 do
                        begin
                          LSimAis[P].Free;
                        end;
                      end;
                    finally
                      LE.Free;
                    end;
                  finally
                    LG.Free;
                  end;
                end;

                // 두 상대의 수락/거절
                var LOpps: TArray<Integer> := nil;
                for var P := 0 to 2 do
                begin
                  if P <> LCaller then
                  begin
                    LOpps := LOpps + [P];
                  end;
                end;

                var LAcc0 := LAis[LOpps[0]].DecideShodangAccept(LEngine, LOpps[0], LCaller, LOpps[1]);
                var LAcc1 := LAis[LOpps[1]].DecideShodangAccept(LEngine, LOpps[1], LCaller, LOpps[0]);

                Writeln(Format('  #%d 호출자 P%d · 위협[%s] · 호출자 계속승률 %d%%(낮을수록 정상) · 수락 P%d=%s P%d=%s',
                  [LFound, LCaller, Trim(LThreats), Round(LCallerWins / WIN_SIMS * 100),
                   LOpps[0], BoolToStr(LAcc0, True), LOpps[1], BoolToStr(LAcc1, True)]));
              end;
            finally
              for var P := 0 to 2 do
              begin
                LAis[P].Free;
              end;
            end;
          finally
            LEngine.Free;
          end;
        finally
          LGame.Free;
        end;
      finally
        LTable.Free;
      end;
    finally
      LDeck.Free;
    end;
  end;

  Writeln(Format('총 %d개 찾음(%d판 탐색).', [LFound, LTry]));
  Result := LFound > 0;
end;

// ── 쇼당 탐색 ────────────────────────────────────────────────────────────────
// 3인 판을 돌리며 매 턴 시작 시 현재 차례 플레이어가 쇼당을 걸 수 있는 상태(TShodang.Detect.Callable)가
// 되는지 검사한다. 성립하면 그 직전까지의 수를 기록으로 저장한다. 재생 시 그 상태에 도달하면 보드가
// 쇼당 UI(받기/거절)를 발동한다(재생은 쇼당 감지를 켜서 진행).
function RunShodangSearch(const AOut: string; const ASkill, AMaxTries: Integer): Boolean;
const
  PLAY_CAP = 2000;
begin
  Result := False;
  var LOptions := TScoreOptions.Default;
  LOptions.PibakMaxJunk := 5;   // 3인 보드 룰

  for var LTry := 1 to AMaxTries do
  begin
    var LDeck := TDeck.Create(TDeckOptions.WithBonus(3));
    var LAis: TArray<TAiPlayer>;
    SetLength(LAis, 3);
    for var S := 0 to 2 do
    begin
      LAis[S] := TAiPlayer.Create(ASkill, UInt64(LTry) * 4 + Cardinal(S) + 1);
    end;

    try
      LDeck.ShuffleSecure;

      var LDeckAssets: TArray<string>;
      SetLength(LDeckAssets, LDeck.Cards.Count);
      for var I := 0 to LDeck.Cards.Count - 1 do
      begin
        LDeckAssets[I] := LDeck.Cards[I].AssetId;
      end;

      var LNames: TArray<string> := ['P0', 'P1', 'P2'];
      var LTable := TDealer.Deal(LDeck, TDealConfig.ForPlayers(3));
      var LFound := False;
      try
        var LGame := TGameSetup.FromDeal(LTable, LNames);
        try
          var LEngine := TTurnEngine.Create(LGame, LOptions);
          try
            LEngine.SimRecord := True;
            LEngine.ApplyFloorBonus;
            LEngine.ApplyFloorChongtong;
            LEngine.ApplyHandChongtong;
            LEngine.ApplyFloorBbeok;

            SimBeginRecord;
            var LPlays := 0;
            while (LGame.Phase <> gpFinished) and (LPlays < PLAY_CAP) do
            begin
              // 보드와 동일: 손패 낼 차례(gpPlaying)에 현재 플레이어가 쇼당을 걸 수 있고, 또 실제로 걸
              // 판단(그냥 쳐서 이기지 못함 → ShouldCallShodang)이면 여기서 멈춘다. 실전에서 걸릴 상황만 기록.
              if (LGame.Phase = gpPlaying) and TShodang.Detect(LGame, LGame.Current).Callable
                and LAis[LGame.Current].ShouldCallShodang(LEngine) then
              begin
                LFound := True;
                Break;
              end;

              LAis[LGame.Current].Act(LEngine);
              Inc(LPlays);
            end;

            GSimMode := smIdle;
            if LFound then
            begin
              var LMoves := SimRecordedMoves;
              var LRec := Default(TPlayRecord);
              LRec.PlayerCount := 3;
              LRec.AiSkill := ASkill;
              LRec.HumanRow := -1;
              LRec.Bonus := True;
              LRec.DeckAssets := LDeckAssets;
              LRec.SeonWinner := -1;
              LRec.TargetSituation := '쇼당';
              LRec.Note := Format('3인 쇼당 · 시도 %d회차 · 수 %d개(쇼당 성립 직전까지)', [LTry, Length(LMoves)]);
              LRec.Moves := LMoves;
              LRec.SaveToFile(AOut);
              Writeln(Format('쇼당 발견! (시도 %d회, 수 %d개) → %s', [LTry, Length(LMoves), AOut]));
              Result := True;
            end;
          finally
            LEngine.Free;
          end;
        finally
          LGame.Free;
        end;
      finally
        LTable.Free;
      end;
    finally
      LDeck.Free;
      for var S := 0 to 2 do
      begin
        LAis[S].Free;
      end;
    end;

    if Result then
    begin
      Exit;
    end;

    if (LTry mod 5000) = 0 then
    begin
      Writeln(Format('  ...%d회 시도 중', [LTry]));
    end;
  end;

  Writeln(Format('%d회 안에 쇼당 성립 판을 못 찾았습니다. -n 으로 늘려보세요.', [AMaxTries]));
end;

// ── 쇼당 레코드 상태 진단 ────────────────────────────────────────────────────
// 쇼당 레코드를 로드해 수를 되먹인 뒤, 도달한 상태가 실제로 쇼당 성립인지(호출자·위협·각자 먹은 패) 출력한다.
function RunShodangCheck(const APath: string): Boolean;
begin
  Result := False;
  if not SimLoadReplay(APath) then
  begin
    Writeln('레코드 로드 실패: ' + APath);
    Exit;
  end;

  var LRec := SimReplayRecord;
  var LOptions := TScoreOptions.Default;
  LOptions.PibakMaxJunk := 5;

  var LDeck := TDeck.Create(TDeckOptions.WithBonus(3));
  try
    SimInjectDeck(LDeck);
    var LTable := TDealer.Deal(LDeck, TDealConfig.ForPlayers(3));
    try
      var LGame := TGameSetup.FromDeal(LTable, ['P0', 'P1', 'P2']);
      try
        var LEngine := TTurnEngine.Create(LGame, LOptions);
        try
          LEngine.SimRecord := False;
          LEngine.ApplyFloorBonus;
          LEngine.ApplyFloorChongtong;
          LEngine.ApplyHandChongtong;
          LEngine.ApplyFloorBbeok;

          var LAgent := SimCreateReplayAgent;
          var LN := 0;
          while (SimReplayRemaining > 0) and (LGame.Phase <> gpFinished) and (LN < 500) do
          begin
            LAgent.Act(LEngine);
            Inc(LN);
          end;

          Writeln(Format('되먹인 수 %d개 · 남은 %d개 · phase=%d · 현재차례 P%d',
            [LN, SimReplayRemaining, Ord(LGame.Phase), LGame.Current]));

          var LDet := TShodang.Detect(LGame, LGame.Current);
          Writeln(Format('  P%d 쇼당 Callable=%s · 위협 %d건', [LGame.Current, BoolToStr(LDet.Callable, True), Length(LDet.Threats)]));
          for var LT in LDet.Threats do
          begin
            Writeln(Format('    → 상대 P%d의 %s 완성 위협 (내 완성패 %s)', [LT.Opponent, LT.Group, LT.CardId]));
          end;

          // 각 플레이어가 먹은 패
          for var P := 0 to 2 do
          begin
            var LCaps := '';
            for var LC in LGame.Player(P).Captured do
            begin
              LCaps := LCaps + LC.AssetId + ' ';
            end;

            Writeln(Format('  P%d 먹은패: %s', [P, LCaps]));
          end;

          Result := LDet.Callable;
        finally
          LEngine.Free;
        end;
      finally
        LGame.Free;
      end;
    finally
      LTable.Free;
    end;
  finally
    LDeck.Free;
  end;
end;

// ── 고박 유도 피드 검증 ──────────────────────────────────────────────────────
// 전원 AI 3인 게임을 N판 돌려, 고박 유도 피드가 실제로 발동하는지(카운터)와 정산에서 고박이
// 얼마나 나오는지 측정한다. memory: 죽은 로직이 그럴듯한 숫자를 낼 수 있으니 발동 카운터로 확인.
function RunGobakBench(const AGames: Integer): Boolean;
begin
  var LOptions := TScoreOptions.Default;
  LOptions.PibakMaxJunk := 5;

  Writeln(Format('고박 유도 피드 검증 · %d판(전원 AI 실력100) · 같은 딜에서 켬/끔 비교:', [AGames]));

  var LFeedFires := 0;
  // 두 모드를 같은 딜 시드로 돌려 비교(모드 0=끔, 1=켬)
  var LGobak: array [0 .. 1] of Integer;
  var LFinished: array [0 .. 1] of Integer;
  LGobak[0] := 0;
  LGobak[1] := 0;
  LFinished[0] := 0;
  LFinished[1] := 0;

  for var G := 0 to AGames - 1 do
  begin
    // 딜을 판마다 한 번만 섞어 두 모드가 '같은 딜'을 쓰게 한다(ShuffleSecure는 매번 다른 난수라
    // 모드별로 따로 섞으면 서로 다른 딜을 비교하게 된다 — 그래서 순서를 떠서 재사용한다).
    var LFixed := TDeck.Create(TDeckOptions.WithBonus(3));
    var LCards: TArray<THwatuCard>;
    try
      LFixed.ShuffleSecure;
      LCards := LFixed.Cards.ToArray;
    finally
      LFixed.Free;
    end;

    for var LMode := 0 to 1 do
    begin
      var LDeck := TDeck.Create(TDeckOptions.WithBonus(3));
      try
        LDeck.Cards.Clear;
        LDeck.Cards.AddRange(LCards);   // 같은 딜 주입
        var LTable := TDealer.Deal(LDeck, TDealConfig.ForPlayers(3));
        try
          var LGame := TGameSetup.FromDeal(LTable, ['P0', 'P1', 'P2']);
          try
            var LEngine := TTurnEngine.Create(LGame, LOptions);
            try
              LEngine.SimRecord := False;
              LEngine.ApplyFloorBonus;
              LEngine.ApplyFloorChongtong;
              LEngine.ApplyHandChongtong;
              LEngine.ApplyFloorBbeok;

              var LAis: TArray<TAiPlayer>;
              SetLength(LAis, 3);
              for var P := 0 to 2 do
              begin
                LAis[P] := TAiPlayer.Create(100, UInt64(3000017 * (G + 1) + P * 131 + 5));
                LAis[P].GobakFeedEnabled := LMode = 1;
              end;

              try
                var LGuard := 0;
                while (LGame.Phase <> gpFinished) and (LGuard < 2000) do
                begin
                  LAis[LGame.Current].Act(LEngine);
                  Inc(LGuard);
                end;

                if LMode = 1 then
                begin
                  for var P := 0 to 2 do
                  begin
                    LFeedFires := LFeedFires + LAis[P].GobakFeedCount;
                  end;
                end;

                if LGame.Winner >= 0 then
                begin
                  Inc(LFinished[LMode]);
                  var LSettle := LEngine.FinalSettlement;
                  for var I := 0 to High(LSettle) do
                  begin
                    if LSettle[I].Gobak then
                    begin
                      Inc(LGobak[LMode]);
                      Break;   // 판당 한 번만 집계
                    end;
                  end;
                end;
              finally
                for var P := 0 to 2 do
                begin
                  LAis[P].Free;
                end;
              end;
            finally
              LEngine.Free;
            end;
          finally
            LGame.Free;
          end;
        finally
          LTable.Free;
        end;
      finally
        LDeck.Free;
      end;
    end;
  end;

  Writeln(Format('  고박 유도 피드 발동 %d회 (판당 %.2f)', [LFeedFires, LFeedFires / AGames]));
  Writeln(Format('  정산 고박: 끔 %d/%d판(%.0f%%) → 켬 %d/%d판(%.0f%%)',
    [LGobak[0], LFinished[0], LGobak[0] / Max(LFinished[0], 1) * 100,
     LGobak[1], LFinished[1], LGobak[1] / Max(LFinished[1], 1) * 100]));
  Result := LFeedFires > 0;
  if not Result then
  begin
    Writeln('  [경고] 고박 유도 피드가 한 번도 발동하지 않음 — 로직 점검 필요.');
  end;
end;

// ── 쇼당 3케이스 검증 ────────────────────────────────────────────────────────
// 쇼당 성립 지점에서 세 결과를 모두 검증한다:
//   ① 둘 다 받음 → 나가리(무효)
//   ② 하나만 받음 → 점수날 때까지 진행 후, 수락자가 이기면 거절자 독박(아니면 일반)
//   ③ 둘 다 안 받음 → 계속 진행(독박 없음)
function RunShodangCases(const APath: string): Boolean;
begin
  Result := False;
  if not SimLoadReplay(APath) then
  begin
    Writeln('레코드 로드 실패: ' + APath);
    Exit;
  end;

  var LOptions := TScoreOptions.Default;
  LOptions.PibakMaxJunk := 5;

  var LDeck := TDeck.Create(TDeckOptions.WithBonus(3));
  try
    SimInjectDeck(LDeck);
    var LTable := TDealer.Deal(LDeck, TDealConfig.ForPlayers(3));
    try
      var LBase := TGameSetup.FromDeal(LTable, ['P0', 'P1', 'P2']);
      try
        var LE0 := TTurnEngine.Create(LBase, LOptions);
        try
          LE0.SimRecord := False;
          LE0.BonusDrawEnabled := False;
          LE0.PlayerLuck := [];
          LE0.ApplyFloorBonus;
          LE0.ApplyFloorChongtong;
          LE0.ApplyHandChongtong;
          LE0.ApplyFloorBbeok;

          var LAgent := SimCreateReplayAgent;
          while (SimReplayRemaining > 0) and (LBase.Phase <> gpFinished) do
          begin
            LAgent.Act(LE0);
          end;

          if (LBase.Phase <> gpPlaying) or (not TShodang.Detect(LBase, LBase.Current).Callable) then
          begin
            Writeln('되먹인 뒤 쇼당 성립 지점이 아닙니다.');
            Exit;
          end;

          var LCaller := LBase.Current;
          var LOpps: TArray<Integer> := nil;
          for var P := 0 to 2 do
          begin
            if P <> LCaller then
            begin
              LOpps := LOpps + [P];
            end;
          end;

          Writeln(Format('쇼당 성립 · 호출자 P%d · 상대 P%d, P%d', [LCaller, LOpps[0], LOpps[1]]));

          // ① 둘 다 받음 → 나가리
          var LDec1 := TShodang.Resolve(LCaller, LOpps[0], LOpps[1], True, True);
          var LG1 := LBase.Clone;
          try
            var LE1 := TTurnEngine.Create(LG1, LOptions);
            try
              LE1.DeclareNagari;
              Writeln(Format('① 둘 다 받음: Resolve=%d(0=나가리) · DeclareNagari 후 phase=%d Winner=%d (기대: 종료·무승부 -1)',
                [Ord(LDec1.Outcome), Ord(LG1.Phase), LG1.Winner]));
            finally
              LE1.Free;
            end;
          finally
            LG1.Free;
          end;

          // ② 하나만 받음(수락자=상대0, 거절자=상대1) → 진행 후 독박 판정
          var LDec2 := TShodang.Resolve(LCaller, LOpps[0], LOpps[1], True, False);
          var LAccepter := LDec2.Accepter;
          var LDecliner := LDec2.Decliner;
          var LAccWins := 0;
          var LDokbakApplied := 0;
          var LRuns := 60;
          for var S := 0 to LRuns - 1 do
          begin
            var LG := LBase.Clone;
            try
              var LE := TTurnEngine.Create(LG, LOptions);
              try
                var LAis: TArray<TAiPlayer>;
                SetLength(LAis, 3);
                for var P := 0 to 2 do
                begin
                  LAis[P] := TAiPlayer.Create(100, UInt64(4000037 * (S + 1) + P * 149 + 3));
                end;

                try
                  LAis[LCaller].FeedTarget := LAccepter;   // 밀어주기
                  var LGuard := 0;
                  while (LG.Phase <> gpFinished) and (LGuard < 2000) do
                  begin
                    LAis[LG.Current].Act(LE);
                    Inc(LGuard);
                  end;

                  if LG.Winner = LAccepter then
                  begin
                    Inc(LAccWins);
                    var LSettle := LE.FinalSettlement;
                    if TShodang.ApplyDokbak(LSettle, 3, LG.Winner, LCaller, LAccepter, LDecliner) = LDecliner then
                    begin
                      Inc(LDokbakApplied);
                    end;
                  end;
                finally
                  for var P := 0 to 2 do
                  begin
                    LAis[P].Free;
                  end;
                end;
              finally
                LE.Free;
              end;
            finally
              LG.Free;
            end;
          end;

          Writeln(Format('② 하나만 받음: Resolve=%d(2=밀어주기) 수락자 P%d/거절자 P%d · %d판 진행 → 수락자 승 %d판, 그중 거절자 독박 적용 %d판',
            [Ord(LDec2.Outcome), LAccepter, LDecliner, LRuns, LAccWins, LDokbakApplied]));

          // ③ 둘 다 안 받음 → 계속 진행(독박 없음)
          var LDec3 := TShodang.Resolve(LCaller, LOpps[0], LOpps[1], False, False);
          var LWinCnt: array [0 .. 2] of Integer;
          LWinCnt[0] := 0;
          LWinCnt[1] := 0;
          LWinCnt[2] := 0;
          for var S := 0 to LRuns - 1 do
          begin
            var LG := LBase.Clone;
            try
              var LE := TTurnEngine.Create(LG, LOptions);
              try
                var LAis: TArray<TAiPlayer>;
                SetLength(LAis, 3);
                for var P := 0 to 2 do
                begin
                  LAis[P] := TAiPlayer.Create(100, UInt64(4000037 * (S + 1) + P * 149 + 3));
                end;

                try
                  var LGuard := 0;
                  while (LG.Phase <> gpFinished) and (LGuard < 2000) do
                  begin
                    LAis[LG.Current].Act(LE);
                    Inc(LGuard);
                  end;

                  if LG.Winner >= 0 then
                  begin
                    Inc(LWinCnt[LG.Winner]);
                  end;
                finally
                  for var P := 0 to 2 do
                  begin
                    LAis[P].Free;
                  end;
                end;
              finally
                LE.Free;
              end;
            finally
              LG.Free;
            end;
          end;

          Writeln(Format('③ 둘 다 안 받음: Resolve=%d(1=계속) · %d판 진행(독박 없음) → 승: P%d %d판, P%d %d판, P%d %d판',
            [Ord(LDec3.Outcome), LRuns, 0, LWinCnt[0], 1, LWinCnt[1], 2, LWinCnt[2]]));

          Result := (LDec1.Outcome = soNagari) and (LDec2.Outcome = soPushed) and (LDec3.Outcome = soContinue);
        finally
          LE0.Free;
        end;
      finally
        LBase.Free;
      end;
    finally
      LTable.Free;
    end;
  finally
    LDeck.Free;
  end;
end;

// ── 쇼당 AI 결정 검증 ────────────────────────────────────────────────────────
// 쇼당 성립 지점까지 되먹인 뒤 (1) 각 상대의 수락/거절 결정이 살아 있는지(여러 시드 수락률)와
// (2) 밀어주기 피드가 실제로 수락자를 돕는지(피드 vs 노피드에서 수락자 평균 Net·승률)를 측정한다.
// memory: 죽은 로직이 그럴듯한 숫자를 낼 수 있으니 발동 카운터로 확인한다.
function RunShodangAi(const APath: string): Boolean;
begin
  Result := False;
  if not SimLoadReplay(APath) then
  begin
    Writeln('레코드 로드 실패: ' + APath);
    Exit;
  end;

  var LRec := SimReplayRecord;
  var LOptions := TScoreOptions.Default;
  LOptions.PibakMaxJunk := 5;

  var LDeck := TDeck.Create(TDeckOptions.WithBonus(3));
  try
    SimInjectDeck(LDeck);
    var LTable := TDealer.Deal(LDeck, TDealConfig.ForPlayers(3));
    try
      var LGame := TGameSetup.FromDeal(LTable, ['P0', 'P1', 'P2']);
      try
        // 쇼당 성립 지점까지 되먹임
        var LEngine := TTurnEngine.Create(LGame, LOptions);
        try
          LEngine.SimRecord := False;
          LEngine.ApplyFloorBonus;
          LEngine.ApplyFloorChongtong;
          LEngine.ApplyHandChongtong;
          LEngine.ApplyFloorBbeok;

          var LAgent := SimCreateReplayAgent;
          while (SimReplayRemaining > 0) and (LGame.Phase <> gpFinished) do
          begin
            LAgent.Act(LEngine);
          end;

          if (LGame.Phase <> gpPlaying) or (not TShodang.Detect(LGame, LGame.Current).Callable) then
          begin
            Writeln('되먹인 뒤 쇼당 성립 지점이 아닙니다(phase/Callable 불일치).');
            Exit;
          end;

          var LCaller := LGame.Current;
          var LOpps: TArray<Integer> := nil;
          for var P := 0 to 2 do
          begin
            if P <> LCaller then
            begin
              LOpps := LOpps + [P];
            end;
          end;

          Writeln(Format('쇼당 성립 · 호출자 P%d · 상대 P%d, P%d', [LCaller, LOpps[0], LOpps[1]]));

          // ① 수락/거절: 상대별로 여러 시드의 결정을 모아 수락률(로직이 살아 있고 시드에 반응하는지)
          Writeln('① 수락/거절 결정(실력100, 시드 40개 수락률):');
          for var K := 0 to 1 do
          begin
            var LOpp := LOpps[K];
            var LOther := LOpps[1 - K];
            var LAcc := 0;
            for var S := 0 to 39 do
            begin
              var LAi := TAiPlayer.Create(100, UInt64(1000003 * (S + 1) + 777));
              try
                if LAi.DecideShodangAccept(LEngine, LOpp, LCaller, LOther) then
                begin
                  Inc(LAcc);
                end;
              finally
                LAi.Free;
              end;
            end;

            Writeln(Format('  P%d 수락 %d/40 (%.0f%%)', [LOpp, LAcc, LAcc / 40 * 100]));
          end;

          // ② 밀어주기 피드: 두 상대를 각각 수락자로 가정해, 피드 vs 노피드에서 수락자 평균 Net·승률 비교.
          // (실제로 수락하는 약자를 피드했을 때 도움이 되는지가 핵심.)
          Writeln('② 밀어주기 피드 검증(각 수락자 가정, 각 60판):');
          for var LAccIdx := 0 to 1 do
          begin
          var LAccepter := LOpps[LAccIdx];
          var LDecliner := LOpps[1 - LAccIdx];
          Writeln(Format('  [수락자 P%d / 거절자 P%d]', [LAccepter, LDecliner]));
          for var LMode := 0 to 1 do   // 0=노피드, 1=피드
          begin
            var LSumNet: Double := 0;
            var LWins := 0;
            for var S := 0 to 59 do
            begin
              var LG := LGame.Clone;
              try
                var LE := TTurnEngine.Create(LG, LOptions);
                try
                  var LAis: TArray<TAiPlayer>;
                  SetLength(LAis, 3);
                  for var P := 0 to 2 do
                  begin
                    LAis[P] := TAiPlayer.Create(70, UInt64(2000003 * (S + 1) + P * 101 + 9));
                  end;

                  try
                    if LMode = 1 then
                    begin
                      LAis[LCaller].FeedTarget := LAccepter;
                    end;

                    var LGuard := 0;
                    while (LG.Phase <> gpFinished) and (LGuard < 2000) do
                    begin
                      LAis[LG.Current].Act(LE);
                      Inc(LGuard);
                    end;

                    if LG.Winner >= 0 then
                    begin
                      var LSettle := LE.FinalSettlement;
                      if LMode = 1 then
                      begin
                        TShodang.ApplyDokbak(LSettle, 3, LG.Winner, LCaller, LAccepter, LDecliner);
                      end;

                      LSumNet := LSumNet + LSettle[LAccepter].Net;
                      if LG.Winner = LAccepter then
                      begin
                        Inc(LWins);
                      end;
                    end;
                  finally
                    for var P := 0 to 2 do
                    begin
                      LAis[P].Free;
                    end;
                  end;
                finally
                  LE.Free;
                end;
              finally
                LG.Free;
              end;
            end;

            var LTag := '노피드';
            if LMode = 1 then
            begin
              LTag := '피드  ';
            end;

            Writeln(Format('    %s: 수락자 평균 Net %.1f · 승 %d/60 (%.0f%%)',
              [LTag, LSumNet / 60, LWins, LWins / 60 * 100]));
          end;
          end;

          Result := True;
        finally
          LEngine.Free;
        end;
      finally
        LGame.Free;
      end;
    finally
      LTable.Free;
    end;
  finally
    LDeck.Free;
  end;
end;

// ── 이벤트 덤프 진단 ─────────────────────────────────────────────────────────
// 레코드를 재생하며 각 수(move)와 그때 엔진이 발생시킨 이벤트를 순서대로 출력한다.
// (쪽/따닥/뻑/피뺏김 등 특수 이벤트가 실제로 재생 중 생성되는지 확인용.)
function MoveKindName(const AKind: TSimMoveKind): string;
begin
  case AKind of
    smkPlayCard: Result := '손패';
    smkFlipChoice: Result := '뒤집기선택';
    smkBonusDraw: Result := '보너스뽑기';
    smkGo: Result := '고';
    smkStop: Result := '스톱';
    smkNagari: Result := '나가리';
    smkChongtong: Result := '총통';
    smkShake: Result := '흔들기';
    smkBomb: Result := '폭탄';
    smkFlipOnly: Result := '뒤집기만';
    smkNegotiation: Result := '협상';
    smkShodang: Result := '쇼당';
    smkGiriCut: Result := '기리컷';
  else
    Result := '?';
  end;
end;

function EventKindName(const AKind: TPlayEventKind): string;
begin
  case AKind of
    pekPlace: Result := 'Place';
    pekCapture: Result := 'Capture';
    pekBonusCapture: Result := 'BonusCapture';
    pekBbeok: Result := 'Bbeok';
    pekJabbeok: Result := 'Jabbeok';
    pekYeonbbeok: Result := 'Yeonbbeok';
    pekCheotbbeok: Result := 'Cheotbbeok';
    pekSambbeok: Result := 'Sambbeok';
    pekJjok: Result := 'Jjok(쪽)';
    pekTtadak: Result := 'Ttadak(따닥)';
    pekSseul: Result := 'Sseul(싹쓸이)';
    pekBomb: Result := 'Bomb';
    pekShake: Result := 'Shake';
    pekChongtong: Result := 'Chongtong';
    pekPiSteal: Result := 'PiSteal(피뺏김)';
    pekGoStop: Result := 'GoStop';
    pekGo: Result := 'Go';
    pekReverseGo: Result := 'ReverseGo';
    pekStop: Result := 'Stop';
    pekTurnPass: Result := 'TurnPass';
    pekFinished: Result := 'Finished';
  else
    Result := '?';
  end;
end;

function RunEventsDump(const APath: string): Boolean;
begin
  Result := False;
  if not SimLoadReplay(APath) then
  begin
    Writeln('레코드 로드 실패: ' + APath);
    Exit;
  end;

  var LRec := SimReplayRecord;
  var LOptions := TScoreOptions.Default;
  if LRec.PlayerCount >= 3 then
  begin
    LOptions.PibakMaxJunk := 5;
  end
  else
  begin
    LOptions.PibakMaxJunk := 7;
  end;

  Writeln(Format('이벤트 덤프: %s · %d인 · 목표=%s · 수 %d개',
    [APath, LRec.PlayerCount, LRec.TargetSituation, Length(LRec.Moves)]));

  var LDeck := TDeck.Create(TDeckOptions.WithBonus(3));
  try
    SimInjectDeck(LDeck);
    var LNames: TArray<string>;
    SetLength(LNames, LRec.PlayerCount);
    for var S := 0 to LRec.PlayerCount - 1 do
    begin
      LNames[S] := 'P' + IntToStr(S);
    end;

    var LTable := TDealer.Deal(LDeck, TDealConfig.ForPlayers(LRec.PlayerCount));
    try
      var LGame := TGameSetup.FromDeal(LTable, LNames);
      try
        var LEngine := TTurnEngine.Create(LGame, LOptions);
        try
          LEngine.SimRecord := False;
          LEngine.BonusDrawEnabled := False;
          LEngine.PlayerLuck := [];
          LEngine.OnEvent := procedure(AEvt: TPlayEvent)
            begin
              Writeln(Format('      · %-16s P%d 월%d victim=%d  "%s"',
                [EventKindName(AEvt.Kind), AEvt.PlayerIndex, AEvt.Month, AEvt.VictimIndex, AEvt.Text]));
            end;

          LEngine.ApplyFloorBonus;
          LEngine.ApplyFloorChongtong;
          LEngine.ApplyHandChongtong;
          LEngine.ApplyFloorBbeok;

          var LAgent := SimCreateReplayAgent;
          var LN := 0;
          while (SimReplayRemaining > 0) and (LGame.Phase <> gpFinished) and (LN < 500) do
          begin
            // 이번에 되먹일 수를 미리 들여다본다(커서는 건드리지 않음 — 재생 레코드 참조).
            var LMoveIdx := Length(LRec.Moves) - SimReplayRemaining;
            var LMv := LRec.Moves[LMoveIdx];
            var LCardInfo := '';
            if (LMv.Kind = smkPlayCard) and (LMv.Player = LGame.Current)
              and (LMv.A >= 0) and (LMv.A < LGame.Player(LMv.Player).Hand.Count) then
            begin
              var LHc := LGame.Player(LMv.Player).Hand[LMv.A];
              // 바닥에 이 월의 카드가 몇 장 있는지(0=빈 바닥 → 쪽 후보) + 손패 잔량(마지막 장 여부)
              var LFloorSame := 0;
              for var LFc in LGame.Floor do
              begin
                if LFc.Month = LHc.Month then
                begin
                  Inc(LFloorSame);
                end;
              end;

              LCardInfo := Format(' 낸패=%s(월%d) 바닥동월=%d 손패잔량=%d',
                [LHc.AssetId, LHc.Month, LFloorSame, LGame.Player(LMv.Player).Hand.Count]);
            end;

            Writeln(Format('  [수 %d] P%d %s A=%d B=%d C=%d%s (phase=%d)',
              [LN, LMv.Player, MoveKindName(LMv.Kind), LMv.A, LMv.B, LMv.C, LCardInfo, Ord(LGame.Phase)]));

            LAgent.Act(LEngine);
            Inc(LN);
          end;

          Writeln(Format('되먹인 수 %d개 · 남은 %d개 · phase=%d · 승자 P%d',
            [LN, SimReplayRemaining, Ord(LGame.Phase), LGame.Winner]));

          // 최종 피값·광 장수(피박/광박 판정 근거) — 피값 0이면 피박 면제(빈털터리)
          Writeln('최종 먹은패 평가(패자 기준 — 피박 판정용):');
          for var P := 0 to LRec.PlayerCount - 1 do
          begin
            var LBd := TScorer.EvaluateAsLoser(LGame.Player(P).Captured, LOptions);
            var LPibakSafe := (LBd.JunkValue = 0) or (LBd.JunkValue > LOptions.PibakMaxJunk);
            Writeln(Format('  P%d 피값=%d 광=%d 열끗=%d 띠=%d · 피박기준%d → %s',
              [P, LBd.JunkValue, LBd.BrightCount, LBd.AnimalCount, LBd.RibbonCount, LOptions.PibakMaxJunk,
               BoolToStr(LPibakSafe, True).Replace('True', '피박면제').Replace('False', '피박대상')]));
          end;

          Result := True;
        finally
          LEngine.Free;
        end;
      finally
        LGame.Free;
      end;
    finally
      LTable.Free;
    end;
  finally
    LDeck.Free;
  end;
end;

// ── 리플레이 결정론 검증 ─────────────────────────────────────────────────────
// 두 수 시퀀스가 완전히 동일한지(종류·주체·A/B/C 모두).
function MovesEqual(const A, B: TArray<TSimMove>): Boolean;
begin
  if Length(A) <> Length(B) then
  begin
    Exit(False);
  end;

  for var I := 0 to High(A) do
  begin
    if (A[I].Kind <> B[I].Kind) or (A[I].Player <> B[I].Player)
      or (A[I].A <> B[I].A) or (A[I].B <> B[I].B) or (A[I].C <> B[I].C) then
    begin
      Exit(False);
    end;
  end;

  Result := True;
end;

// 레코드를 로드해 덱을 주입하고 기록된 수를 되먹여, 재현된 수가 원본과 정확히 일치하는지 검증한다.
// (앱 GUI 리플레이의 핵심 메커니즘을 헤드리스로 증명 — 딜/진행이 기록과 어긋나면 실패.)
function RunVerify(const APath: string): Boolean;
begin
  Result := False;
  if not SimLoadReplay(APath) then
  begin
    Writeln('레코드 로드 실패: ' + APath);
    Exit;
  end;

  var LRec := SimReplayRecord;
  var LOptions := TScoreOptions.Default;
  var LOriginal := LRec.Moves;

  Writeln(Format('검증: %s · %d인 · 목표=%s · 원본 엔진 수 %d개',
    [APath, LRec.PlayerCount, LRec.TargetSituation, Length(LOriginal)]));

  var LDeck := TDeck.Create(TDeckOptions.WithBonus(3));
  var LWinner := -1;
  var LWinnerNet := 0;
  var LOk := True;
  var LSettle: TArray<TPlayerResult>;
  try
    SimInjectDeck(LDeck);   // 셔플 대신 기록 순서 주입

    // 전 시트를 재생 에이전트로(전역 큐 공유)
    var LAgents: TArray<IPlayerAgent>;
    SetLength(LAgents, LRec.PlayerCount);
    for var S := 0 to LRec.PlayerCount - 1 do
    begin
      LAgents[S] := SimCreateReplayAgent;
    end;

    SimBeginRecord;   // 재현되는 수를 캡처(재생 큐/커서는 그대로 유지)

    try
      RunEngineGame(LDeck, LAgents, LRec.PlayerCount, LOptions, LWinner, LWinnerNet, LSettle);
    except
      on E: Exception do
      begin
        Writeln(Format('  [예외] 재생 중 발산: %s: %s', [E.ClassName, E.Message]));
        LOk := False;
      end;
    end;
  finally
    GSimMode := smIdle;
    LDeck.Free;
  end;

  if not LOk then
  begin
    Exit(False);
  end;

  var LRepro := SimRecordedMoves;
  var LRemain := SimReplayRemaining;
  var LIdentical := MovesEqual(LOriginal, LRepro);

  Writeln(Format('  재현 수 %d개 · 남은 수 %d개 · 원본과 일치 %s · 승자 %d · 정산 Net %d(보드 룰)',
    [Length(LRepro), LRemain, BoolToStr(LIdentical, True), LWinner, LWinnerNet]));

  // 정산 상세: 박(광박·피박·멍박)은 패자마다 개별 적용 → 총 Net은 두 패자 지불액의 합
  Writeln('  정산 상세(점, 박은 패자별 개별 적용):');
  for var LP := 0 to High(LSettle) do
  begin
    var LR := LSettle[LP];
    var LTags := '';
    if LR.Gwangbak then LTags := LTags + ' 광박';
    if LR.Pibak then LTags := LTags + ' 피박';
    if LR.Meongbak then LTags := LTags + ' 멍박';
    if LR.Gobak then LTags := LTags + ' 고박';
    if LR.ReverseGo then LTags := LTags + ' 역고';
    var LRole := '패자';
    if LP = LWinner then LRole := '승자';
    Writeln(Format('    P%d[%s] Net=%d · 승자 %d고(×%d)%s', [LP, LRole, LR.Net, LR.GoCount, LR.GoMultiplier, LTags]));
  end;

  if LIdentical and (LRemain = 0) then
  begin
    Writeln('  [성공] 결정론 재현 — 덱 주입 + 기록 되먹임이 원판을 정확히 복원합니다.');
    Result := True;
  end
  else
  begin
    Writeln('  [실패] 재생이 기록과 어긋났습니다(발산).');
    Result := False;
  end;
end;

// ── 인자 파싱 ────────────────────────────────────────────────────────────────
function ArgValue(const AFlag: string; const ADefault: Integer): Integer;
begin
  Result := ADefault;
  for var I := 1 to ParamCount - 1 do
  begin
    if SameText(ParamStr(I), AFlag) then
    begin
      Result := StrToIntDef(ParamStr(I + 1), ADefault);
      Exit;
    end;
  end;
end;

begin
  try
    // 파라미터 없음 → 사용법
    if ParamCount = 0 then
    begin
      PrintUsage;
      Exit;
    end;

    if SameText(ParamStr(1), '--list') then
    begin
      PrintList;
      Exit;
    end;

    // 이벤트/룰 커버리지: --event-coverage [판수]
    if SameText(ParamStr(1), '--event-coverage') then
    begin
      if not RunEventCoverage(StrToIntDef(ParamStr(2), 500)) then
      begin
        ExitCode := 2;
      end;

      Exit;
    end;

    // 멍박 로직 확인: --meongbak-check
    if SameText(ParamStr(1), '--meongbak-check') then
    begin
      if not RunMeongbakCheck then
      begin
        ExitCode := 2;
      end;

      Exit;
    end;

    // 쇼당 상황 감사: --shodang-audit [개수]
    if SameText(ParamStr(1), '--shodang-audit') then
    begin
      if not RunShodangAudit(StrToIntDef(ParamStr(2), 10)) then
      begin
        ExitCode := 2;
      end;

      Exit;
    end;

    // 쇼당 3케이스 검증: --shodang-cases <레코드파일>
    if SameText(ParamStr(1), '--shodang-cases') then
    begin
      if ParamCount < 2 then
      begin
        Writeln('사용법: GostopSim --shodang-cases <레코드파일>');
        ExitCode := 1;
        Exit;
      end;

      if not RunShodangCases(ParamStr(2)) then
      begin
        ExitCode := 2;
      end;

      Exit;
    end;

    // 고박 유도 피드 검증: --gobak-bench [판수]
    if SameText(ParamStr(1), '--gobak-bench') then
    begin
      var LGames := StrToIntDef(ParamStr(2), 300);
      if not RunGobakBench(LGames) then
      begin
        ExitCode := 2;
      end;

      Exit;
    end;

    // 쇼당 AI 결정 검증: --shodang-ai <레코드파일>
    if SameText(ParamStr(1), '--shodang-ai') then
    begin
      if ParamCount < 2 then
      begin
        Writeln('사용법: GostopSim --shodang-ai <레코드파일>');
        ExitCode := 1;
        Exit;
      end;

      if not RunShodangAi(ParamStr(2)) then
      begin
        ExitCode := 2;
      end;

      Exit;
    end;

    // 이벤트 덤프 진단: --events <레코드파일>
    if SameText(ParamStr(1), '--events') then
    begin
      if ParamCount < 2 then
      begin
        Writeln('사용법: GostopSim --events <레코드파일>');
        ExitCode := 1;
        Exit;
      end;

      if not RunEventsDump(ParamStr(2)) then
      begin
        ExitCode := 2;
      end;

      Exit;
    end;

    // 리플레이 결정론 검증: --verify <레코드파일>
    if SameText(ParamStr(1), '--verify') then
    begin
      if ParamCount < 2 then
      begin
        Writeln('사용법: GostopSim --verify <레코드파일>');
        ExitCode := 1;
        Exit;
      end;

      if not RunVerify(ParamStr(2)) then
      begin
        ExitCode := 2;
      end;

      Exit;
    end;

    // 쇼당 레코드 상태 진단: --shodang <레코드파일>
    if SameText(ParamStr(1), '--shodang') then
    begin
      if ParamCount < 2 then
      begin
        Writeln('사용법: GostopSim --shodang <레코드파일>');
        ExitCode := 1;
        Exit;
      end;

      if not RunShodangCheck(ParamStr(2)) then
      begin
        ExitCode := 2;
      end;

      Exit;
    end;

    if ParamCount < 2 then
    begin
      Writeln('오류: <목표>와 <출력파일>이 필요합니다.');
      Writeln('');
      PrintUsage;
      ExitCode := 1;
      Exit;
    end;

    var LKey := ParamStr(1);
    var LOut := ParamStr(2);

    var LInfo: TTargetInfo;
    if not FindTarget(LKey, LInfo) then
    begin
      Writeln(Format('오류: 알 수 없는 목표 "%s". --list 로 목록을 확인하세요.', [LKey]));
      ExitCode := 1;
      Exit;
    end;

    var LPlayers := ArgValue('-p', 3);
    var LSkill := ArgValue('-d', 70);
    var LMaxTries := ArgValue('-n', 200000);

    if (LPlayers < 2) or (LPlayers > 3) then
    begin
      Writeln(Format('오류: 인원수는 2/3만 가능합니다(-p %d). 4인은 광팔기/죽음으로 결국 3명이 칩니다.', [LPlayers]));
      ExitCode := 1;
      Exit;
    end;

    Writeln(Format('목표=%s · 인원=%d · 난이도=%d · 최대 %d회', [LKey, LPlayers, LSkill, LMaxTries]));

    // 탄: 최대 점수 판(3인 전용). -m 지정 시 그 점수 이상 나올 때까지 탐색.
    if SameText(LKey, '탄') then
    begin
      var LMin := ArgValue('-m', 0);
      if not RunTanSearch(LOut, LSkill, LMaxTries, LMin) then
      begin
        ExitCode := 2;
      end;

      Exit;
    end;

    // 쇼당: 3인 쇼당 성립 상태까지 진행한 판(재생 시 쇼당 UI 발동)
    if SameText(LKey, '쇼당') then
    begin
      if not RunShodangSearch(LOut, LSkill, LMaxTries) then
      begin
        ExitCode := 2;
      end;

      Exit;
    end;

    if LInfo.Deal then
    begin
      if not RunDealSearch(LKey, LOut, LPlayers, LSkill, LMaxTries) then
      begin
        ExitCode := 2;
      end;
    end
    else
    begin
      // 플레이 기반: 아직 수(move)/승자로 탐지 가능한 목표만 지원.
      if not IsMoveDetectable(LKey) then
      begin
        Writeln(Format('아직 자동 탐지를 지원하지 않는 플레이 목표입니다: "%s".', [LKey]));
        Writeln('  지원: 고, 3고, 4고, 역고, 나가리, 폭탄, 흔들기');
        Writeln('  미지원(이벤트/정산·쇼당 경로 필요): 쇼당, 뻑, 따닥, 쪽, 싹쓸이, 광박, 피박, 고박');
        ExitCode := 3;
        Exit;
      end;

      if not RunPlaySearch(LKey, LOut, LPlayers, LSkill, LMaxTries) then
      begin
        ExitCode := 2;
      end;
    end;
  except
    on E: Exception do
    begin
      Writeln(Format('예외: %s: %s', [E.ClassName, E.Message]));
      ExitCode := 10;
    end;
  end;
end.
