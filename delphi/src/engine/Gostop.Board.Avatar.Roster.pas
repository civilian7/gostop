unit Gostop.Board.Avatar.Roster;

// 보드에서 빠져나온 아바타 에셋 로스터. 파일 아바타 풀(평상시/환호/슬픔/화남)과 AI 난이도 카드 전용
// 풀, 그리고 절차 생성 폴백 비트맵을 소유(TObjectList<TBitmap> OwnsObjects)하고 지연 로드한다. 좌석
// 배정(어느 좌석이 어느 풀 인덱스인지)은 게임 상태라 보드가 소유하고, 이 로스터는 "인덱스 → 비트맵/
// 상태별 비트맵" 제공과 리소스 수명만 책임진다. 캐릭터 이름·능력치는 TGostopCharacters, 에셋 경로는
// THwatuAssets 에 위임한다.

interface

{$REGION 'uses'}
uses
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  FMX.Graphics,
  Gostop.Board.Layout;
{$ENDREGION}

type
  /// <summary>아바타 에셋 로스터(비트맵 풀 소유·지연 로드·상태별 비트맵 제공).</summary>
  TAvatarRoster = class
  strict private
    FFallback: array [TSeatPos] of TBitmap;   // 자리별 절차 생성 아바타(파일 없을 때 폴백)
    FPool: TObjectList<TBitmap>;              // 파일 아바타 풀(assets\avatars\normal)
    FCheerPool: TObjectList<TBitmap>;         // 환호(승리) 상태 풀. FPool 과 인덱스 정렬(없으면 nil)
    FSadPool: TObjectList<TBitmap>;           // 슬픔(패배) 상태 풀. FPool 과 인덱스 정렬(없으면 nil)
    FAngryPool: TObjectList<TBitmap>;         // 화남(박 당함) 상태 풀. FPool 과 인덱스 정렬(없으면 nil)
    FDilemmaPool: TObjectList<TBitmap>;       // 고민(고·스톱 결정) 상태 풀. FPool 과 인덱스 정렬(없으면 nil)
    FSkillPool: TObjectList<TBitmap>;         // AI 난이도 카드 전용 인물 풀(assets\difficulty)
    function  LoadState(const AFile: string): TBitmap;
    function  GetFallback(const APos: TSeatPos): TBitmap;
  public
    destructor Destroy; override;
    /// <summary>assets\avatars\normal 의 avatar_*.png 를 풀로 지연 로드(1회). 환호·슬픔·화남 상태 풀도
    /// 같은 인덱스로 나란히 로드(파일 없으면 해당 슬롯 nil).</summary>
    procedure EnsurePool;
    /// <summary>assets\difficulty 의 diff_*.png 를 난이도 카드 전용 풀로 지연 로드(1회, 병아리/선수/타짜/신의손 순).</summary>
    procedure EnsureSkillPool;
    /// <summary>자리별 절차 생성 아바타를 만든다(1회, 파일 아바타가 없을 때 폴백).</summary>
    procedure GenerateFallbacks;
    /// <summary>정산 줄 아바타: 승자=환호, 박 당한 패자=화남, 그 외 패자=슬픔. 상태 이미지가 없으면
    /// 화남→슬픔→평상시 순으로 폴백. 인덱스 없으면 nil.</summary>
    function  ResultBitmap(const AAvatarIdx: Integer; const AIsWinner, AIsPenalized: Boolean): TBitmap;
    /// <summary>승패와 무관한 화면(기리·패선택 등)에서 쓰는 평상시(웃는) 아바타. 인덱스 없으면 nil.</summary>
    function  NormalBitmap(const AAvatarIdx: Integer): TBitmap;
    /// <summary>고민(고·스톱 결정) 상태 아바타. 없으면 평상시로 폴백. 인덱스 없으면 nil.</summary>
    function  DilemmaBitmap(const AAvatarIdx: Integer): TBitmap;

    /// <summary>파일 아바타 풀(지연 로드 전이면 nil). 장수·인덱스 접근은 Assigned 확인 후.</summary>
    property Pool: TObjectList<TBitmap> read FPool;
    property CheerPool: TObjectList<TBitmap> read FCheerPool;
    property SadPool: TObjectList<TBitmap> read FSadPool;
    property AngryPool: TObjectList<TBitmap> read FAngryPool;
    property DilemmaPool: TObjectList<TBitmap> read FDilemmaPool;
    /// <summary>AI 난이도 카드 전용 풀(지연 로드 전이면 nil).</summary>
    property SkillPool: TObjectList<TBitmap> read FSkillPool;
    /// <summary>자리별 절차 생성 폴백 비트맵(GenerateFallbacks 전이면 nil).</summary>
    property Fallback[const APos: TSeatPos]: TBitmap read GetFallback;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.IOUtils,
  System.Generics.Defaults,
  FMX.Types,
  Gostop.Media.Assets,
  Gostop.Engine.Characters;
{$ENDREGION}

destructor TAvatarRoster.Destroy;
begin
  for var LP := spTop to spRight do
  begin
    FreeAndNil(FFallback[LP]);
  end;

  FreeAndNil(FPool);
  FreeAndNil(FCheerPool);
  FreeAndNil(FSadPool);
  FreeAndNil(FAngryPool);
  FreeAndNil(FDilemmaPool);
  FreeAndNil(FSkillPool);
  inherited Destroy;
end;

function TAvatarRoster.GetFallback(const APos: TSeatPos): TBitmap;
begin
  Result := FFallback[APos];
end;

// 지정한 파일을 로드한다. 실패/미존재면 nil.
// 소스 파일이 이미 사각형·투명배경이므로 별도 가공 없이 그대로 사용(평상시 아바타와 동일 스타일).
function TAvatarRoster.LoadState(const AFile: string): TBitmap;
begin
  Result := nil;
  if not TFile.Exists(AFile) then
  begin
    Exit;
  end;

  try
    Result := TBitmap.CreateFromFile(AFile);
  except
    FreeAndNil(Result);
  end;
end;

procedure TAvatarRoster.EnsurePool;
begin
  if Assigned(FPool) then
  begin
    Exit;
  end;

  FPool := TObjectList<TBitmap>.Create(True);
  FCheerPool := TObjectList<TBitmap>.Create(True);
  FSadPool := TObjectList<TBitmap>.Create(True);
  FAngryPool := TObjectList<TBitmap>.Create(True);
  FDilemmaPool := TObjectList<TBitmap>.Create(True);
  var LDir := THwatuAssets.AvatarDir;
  if (LDir = '') or (not TDirectory.Exists(LDir)) then
  begin
    Exit;
  end;

  var LFiles := TDirectory.GetFiles(TPath.Combine(LDir, 'normal'), 'avatar_*.png');
  TArray.Sort<string>(LFiles);
  for var LFile in LFiles do
  begin
    var LBmp: TBitmap;
    try
      LBmp := TBitmap.CreateFromFile(LFile);
    except
      // 손상/열기 실패 파일을 건너뛰면 이후 항목의 풀 인덱스가 한 칸씩 밀려 "파일 순서 =
      // characters.json 인덱스" 불변식이 깨진다(다른 캐릭터의 표정 이미지가 매칭됨).
      // 빈 비트맵을 자리에 넣어 인덱스를 보존한다 — 해당 캐릭터만 빈 아바타로 표시될 뿐 매칭은 유지
      LBmp := TBitmap.Create(1, 1);
      LBmp.Clear(0);
    end;

    FPool.Add(LBmp);

    // 파일 순서 = characters.json 인덱스 순서(프로젝트 불변식) → 같은 인덱스로 상태 이미지 매칭
    var LIdx := FPool.Count - 1;
    FCheerPool.Add(LoadState(TPath.Combine(LDir, TGostopCharacters.CheerImageOf(LIdx))));
    FSadPool.Add(LoadState(TPath.Combine(LDir, TGostopCharacters.SadImageOf(LIdx))));
    FAngryPool.Add(LoadState(TPath.Combine(LDir, TGostopCharacters.AngryImageOf(LIdx))));
    FDilemmaPool.Add(LoadState(TPath.Combine(LDir, TGostopCharacters.DilemmaImageOf(LIdx))));
  end;
end;

procedure TAvatarRoster.EnsureSkillPool;
begin
  if Assigned(FSkillPool) then
  begin
    Exit;
  end;

  FSkillPool := TObjectList<TBitmap>.Create(True);
  var LDir := THwatuAssets.DifficultyDir;
  if (LDir = '') or (not TDirectory.Exists(LDir)) then
  begin
    Exit;
  end;

  var LFiles := TDirectory.GetFiles(LDir, 'diff_*.png');
  TArray.Sort<string>(LFiles);
  for var LFile in LFiles do
  begin
    var LBmp: TBitmap;
    try
      LBmp := TBitmap.CreateFromFile(LFile);
    except
      // 파일 순서 = 난이도 인덱스 — 건너뛰면 이후 난이도 아이콘이 밀리므로 빈 비트맵으로 자리 보존
      LBmp := TBitmap.Create(1, 1);
      LBmp.Clear(0);
    end;

    FSkillPool.Add(LBmp);
  end;
end;

procedure TAvatarRoster.GenerateFallbacks;
const
  BG: array [TSeatPos] of TAlphaColor = ($FF1565C0, $FFEF6C00, $FF2E7D32, $FF6A1B9A);
  ALL4 = [TCorner.TopLeft, TCorner.TopRight, TCorner.BottomLeft, TCorner.BottomRight];
begin
  for var LP := spTop to spRight do
  begin
    if Assigned(FFallback[LP]) then
    begin
      Continue;
    end;

    var LBmp := TBitmap.Create(96, 96);
    if LBmp.Canvas.BeginScene then
    begin
      try
        LBmp.Canvas.Clear(0);
        LBmp.Canvas.Fill.Kind := TBrushKind.Solid;
        LBmp.Canvas.Stroke.Kind := TBrushKind.Solid;

        // 배경 원
        LBmp.Canvas.Fill.Color := BG[LP];
        LBmp.Canvas.FillEllipse(RectF(2, 2, 94, 94), 1);

        // 얼굴
        LBmp.Canvas.Fill.Color := $FFFFDBAC;
        LBmp.Canvas.FillEllipse(RectF(24, 28, 72, 80), 1);

        // 머리카락(위 반원)
        LBmp.Canvas.Fill.Color := $FF3E2723;
        LBmp.Canvas.FillArc(PointF(48, 46), PointF(24, 18), 180, 180, 1);

        // 눈
        LBmp.Canvas.Fill.Color := $FF212121;
        LBmp.Canvas.FillEllipse(RectF(36, 50, 43, 58), 1);
        LBmp.Canvas.FillEllipse(RectF(53, 50, 60, 58), 1);

        // 자리별 개성
        case LP of
          spTop:
            begin
              // P1: 납작머리 + 무표정 입
              LBmp.Canvas.Fill.Color := $FF3E2723;
              LBmp.Canvas.FillRect(RectF(28, 22, 68, 34), 6, 6, ALL4, 1);
              LBmp.Canvas.Stroke.Color := $FF6D4C41;
              LBmp.Canvas.Stroke.Thickness := 3;
              LBmp.Canvas.DrawLine(PointF(41, 68), PointF(55, 68), 1);
            end;
          spLeft:
            begin
              // P2: 동그란 안경 + 작은 입
              LBmp.Canvas.Stroke.Color := $FF263238;
              LBmp.Canvas.Stroke.Thickness := 2.5;
              LBmp.Canvas.DrawEllipse(RectF(32, 46, 47, 61), 1);
              LBmp.Canvas.DrawEllipse(RectF(49, 46, 64, 61), 1);
              LBmp.Canvas.DrawLine(PointF(47, 53), PointF(49, 53), 1);
              LBmp.Canvas.Stroke.Color := $FF6D4C41;
              LBmp.Canvas.Stroke.Thickness := 3;
              LBmp.Canvas.DrawLine(PointF(43, 70), PointF(53, 70), 1);
            end;
          spBottom:
            begin
              // 나: 함박 미소 + 볼터치
              LBmp.Canvas.Stroke.Color := $FF6D4C41;
              LBmp.Canvas.Stroke.Thickness := 3;
              LBmp.Canvas.DrawArc(PointF(48, 62), PointF(11, 9), 25, 130, 1);
              LBmp.Canvas.Fill.Color := $60FF8A80;
              LBmp.Canvas.FillEllipse(RectF(28, 60, 38, 68), 1);
              LBmp.Canvas.FillEllipse(RectF(58, 60, 68, 68), 1);
            end;
        else
          begin
            // P4: 콧수염 + 입
            LBmp.Canvas.Fill.Color := $FF4E342E;
            LBmp.Canvas.FillRect(RectF(38, 62, 58, 67), 3, 3, ALL4, 1);
            LBmp.Canvas.Stroke.Color := $FF6D4C41;
            LBmp.Canvas.Stroke.Thickness := 3;
            LBmp.Canvas.DrawLine(PointF(42, 73), PointF(54, 73), 1);
          end;
        end;
      finally
        LBmp.Canvas.EndScene;
      end;
    end;

    FFallback[LP] := LBmp;
  end;
end;

function TAvatarRoster.ResultBitmap(const AAvatarIdx: Integer; const AIsWinner, AIsPenalized: Boolean): TBitmap;
begin
  Result := nil;
  if AAvatarIdx < 0 then
  begin
    Exit;
  end;

  EnsurePool;
  if AIsWinner then
  begin
    if Assigned(FCheerPool) and (AAvatarIdx < FCheerPool.Count) then
    begin
      Result := FCheerPool[AAvatarIdx];
    end;
  end
  else
  begin
    if AIsPenalized and Assigned(FAngryPool) and (AAvatarIdx < FAngryPool.Count) then
    begin
      Result := FAngryPool[AAvatarIdx];
    end;

    if (not Assigned(Result)) and Assigned(FSadPool) and (AAvatarIdx < FSadPool.Count) then
    begin
      Result := FSadPool[AAvatarIdx];
    end;
  end;

  if (not Assigned(Result)) and Assigned(FPool) and (AAvatarIdx < FPool.Count) then
  begin
    Result := FPool[AAvatarIdx];   // 상태 이미지가 없으면 평상시 아바타로 폴백
  end;
end;

function TAvatarRoster.NormalBitmap(const AAvatarIdx: Integer): TBitmap;
begin
  Result := nil;
  if AAvatarIdx < 0 then
  begin
    Exit;
  end;

  EnsurePool;
  if Assigned(FPool) and (AAvatarIdx < FPool.Count) then
  begin
    Result := FPool[AAvatarIdx];
  end;
end;

function TAvatarRoster.DilemmaBitmap(const AAvatarIdx: Integer): TBitmap;
begin
  Result := nil;
  if AAvatarIdx < 0 then
  begin
    Exit;
  end;

  EnsurePool;
  if Assigned(FDilemmaPool) and (AAvatarIdx < FDilemmaPool.Count) then
  begin
    Result := FDilemmaPool[AAvatarIdx];
  end;

  if (not Assigned(Result)) and Assigned(FPool) and (AAvatarIdx < FPool.Count) then
  begin
    Result := FPool[AAvatarIdx];   // 고민 이미지가 없으면 평상시로 폴백
  end;
end;

end.
