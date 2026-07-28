unit Gostop.Data;

// 게임 사용자 데이터(프로필·평생 전적·오링 로그·이어하기 스냅샷) SQLite 저장 계층.
// TSQLite(raw sqlite3 바인딩) 위에 얇게 얹은 데이터 계층 — SQL은 이 유닛에서만 다룬다.
// 정적 콘텐츠(아바타 페르소나 등)는 여기 저장하지 않는다(그건 JSON/에셋 소유).

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Gostop.Engine.Cards;
{$ENDREGION}

type
  /// <summary>프로필(신원 + 평생 전적) 값 타입. DB profile 단일 행과 1:1.</summary>
  TProfileData = record
  public
    Nickname: string;
    AvatarIndex: Integer;   // -1 = 미설정
    Wins: Integer;
    Losses: Integer;
    Nagaris: Integer;
    Deaths4p: Integer;
    GwangSales: Integer;
    Kills: Integer;
    Refills: Integer;
    AllInCountEasy: Integer;    // 초급 올인 횟수
    AllInCountNormal: Integer;  // 중급 올인 횟수
    AllInCountHard: Integer;    // 고급 올인 횟수

    /// <summary>프로필이 설정됐는가(아바타를 골랐는가).</summary>
    function IsSet: Boolean;
    /// <summary>함께한 모든 판 수(승+패+무승부+4인죽음).</summary>
    function GameCount: Integer;
    /// <summary>승률(%). 실제 친 판(승+패)만 분모. 0판이면 0.</summary>
    function WinRate: Integer;
  end;

  /// <summary>
  ///   사용자 데이터 저장소(SQLite). 앱 전역 단일 연결을 클래스 메서드로 노출한다.
  ///   Open으로 파일을 열고 스키마 생성·ini 이관까지 마친다. 실패 시 예외.
  /// </summary>
  TGostopData = class
  strict private
    class var FDb: Pointer;      // HSQLiteDB
    class var FPath: string;
    class procedure Check(const ARes: Integer; const AWhat: string); static;
    class procedure ExecSql(const ASql: string); static;
    class function Prepare(const ASql: string): Pointer; static;   // HSQLiteStatement
    class procedure BindText(const AStmt: Pointer; const AIndex: Integer; const AValue: string); static;
    class function ColText(const AStmt: Pointer; const AIndex: Integer): string; static;
    class function UserVersion: Integer; static;
    class procedure EnsureSchema; static;
    class procedure MigrateFromIni; static;
    class procedure MigrateSchema; static;
  public
    /// <summary>DB 파일을 열고 스키마 생성 + 최초 1회 ini 전적 이관을 수행한다.</summary>
    class procedure Open(const APath: string); static;
    /// <summary>연결을 닫는다(여러 번 호출 안전).</summary>
    class procedure Close; static;
    class function IsOpen: Boolean; static;

    /// <summary>프로필 단일 행을 읽는다(없으면 기본값).</summary>
    class function LoadProfile: TProfileData; static;
    /// <summary>닉네임·아바타(신원)만 갱신한다. 전적 카운터는 건드리지 않는다.</summary>
    class procedure SaveProfileIdentity(const ANickname: string; const AAvatarIndex: Integer); static;
    /// <summary>전적 카운터를 델타만큼 증가시킨다(판 종료 시 1회 호출).</summary>
    class procedure BumpStats(const AWinsDelta, ALossesDelta, ANagarisDelta, ADeaths4pDelta,
      AGwangSalesDelta, AKillsDelta, ARefillsDelta: Integer); static;
    /// <summary>
    ///   난이도별 훈장(올인 횟수)을 델타만큼 증가시킨다. 초급=동/중급=은/고급=금 메달에 대응한다.
    /// </summary>
    class procedure BumpAllInCount(const AMedalType: TBadgeMedalType; const ADelta: Integer); static;
    /// <summary>내가 오링된 사건을 로그에 남긴다.</summary>
    class procedure LogBankruptcy(const APlayerCount, ASkill, AMoneyBefore: Integer); static;

    /// <summary>이어하기 스냅샷(매치 상태 JSON)을 저장한다. 빈 문자열이면 삭제.</summary>
    class procedure SaveResume(const ASnapshotJson: string); static;
    /// <summary>이어하기 스냅샷을 읽는다. 있으면 True.</summary>
    class function LoadResume(out ASnapshotJson: string): Boolean; static;
    /// <summary>이어하기 스냅샷을 지운다.</summary>
    class procedure ClearResume; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.IniFiles,
  System.IOUtils,
  SQLite;
{$ENDREGION}

const
  SQLITE_TRANSIENT_PTR = Pointer(-1);   // 바인드 시 SQLite가 즉시 복사하도록
  DB_VERSION = 2;                       // 현재 DB 스키마 버전

{$REGION 'TProfileData'}
function TProfileData.IsSet: Boolean;
begin
  Result := AvatarIndex >= 0;
end;

// 참여한 모든 판 수 — 승·패·무(나가리)에 더해, 실제로 치지는 않았어도 판에 참여한
// 4인 죽음·광팔기까지 포함한다(승률 계산에서는 승·패만 쓰므로 별개).
function TProfileData.GameCount: Integer;
begin
  Result := Wins + Losses + Nagaris + Deaths4p + GwangSales;
end;

function TProfileData.WinRate: Integer;
begin
  var LPlayed := Wins + Losses;
  if LPlayed <= 0 then
  begin
    Exit(0);
  end;

  Result := Round(Wins * 100 / LPlayed);
end;
{$ENDREGION}

{$REGION 'TGostopData'}
class procedure TGostopData.Check(const ARes: Integer; const AWhat: string);
begin
  if (ARes <> SQLITE_OK) and (ARes <> SQLITE_ROW) and (ARes <> SQLITE_DONE) then
  begin
    var LMsg := '';
    if FDb <> nil then
    begin
      LMsg := UTF8ToString(sqlite3_errmsg(FDb));
    end;

    raise Exception.CreateFmt('SQLite %s 실패(%d): %s', [AWhat, ARes, LMsg]);
  end;
end;

class procedure TGostopData.ExecSql(const ASql: string);
begin
  var LU := UTF8Encode(ASql);
  var LErr: PAnsiChar := nil;
  var LRes := sqlite3_exec(FDb, PAnsiChar(LU), nil, nil, LErr);
  if LRes <> SQLITE_OK then
  begin
    var LMsg := '';
    if LErr <> nil then
    begin
      LMsg := UTF8ToString(LErr);
      sqlite3_free(LErr);
    end;

    raise Exception.CreateFmt('SQLite exec 실패(%d): %s', [LRes, LMsg]);
  end;
end;

class function TGostopData.Prepare(const ASql: string): Pointer;
begin
  var LU := UTF8Encode(ASql);
  var LStmt: HSQLiteStatement := nil;
  var LTail: PAnsiChar := nil;
  var LRes := sqlite3_prepare_v2(FDb, PAnsiChar(LU), -1, LStmt, LTail);
  Check(LRes, 'prepare');
  Result := LStmt;
end;

class procedure TGostopData.BindText(const AStmt: Pointer; const AIndex: Integer; const AValue: string);
begin
  var LU := UTF8Encode(AValue);
  // SQLITE_TRANSIENT: sqlite3_bind_text가 즉시 복사하므로 로컬 LU 수명과 무관하게 안전
  sqlite3_bind_text(AStmt, AIndex, PAnsiChar(LU), Length(LU), TSQLiteDestructor(SQLITE_TRANSIENT_PTR));
end;

class function TGostopData.ColText(const AStmt: Pointer; const AIndex: Integer): string;
begin
  var LP := sqlite3_column_text(AStmt, AIndex);
  if LP = nil then
  begin
    Exit('');
  end;

  Result := UTF8ToString(LP);
end;

class function TGostopData.UserVersion: Integer;
begin
  var LStmt := Prepare('PRAGMA user_version');
  try
    Result := 0;
    if sqlite3_step(LStmt) = SQLITE_ROW then
    begin
      Result := sqlite3_column_int(LStmt, 0);
    end;
  finally
    sqlite3_finalize(LStmt);
  end;
end;

class procedure TGostopData.EnsureSchema;
begin
  ExecSql(
    '''
    CREATE TABLE IF NOT EXISTS profile (
      id                  INTEGER PRIMARY KEY CHECK (id = 1),
      nickname            TEXT    NOT NULL DEFAULT '나',
      avatar_index        INTEGER NOT NULL DEFAULT -1,
      wins                INTEGER NOT NULL DEFAULT 0,
      losses              INTEGER NOT NULL DEFAULT 0,
      nagaris             INTEGER NOT NULL DEFAULT 0,
      deaths_4p           INTEGER NOT NULL DEFAULT 0,
      gwang_sales         INTEGER NOT NULL DEFAULT 0,
      kills               INTEGER NOT NULL DEFAULT 0,
      refills             INTEGER NOT NULL DEFAULT 0,
      all_in_count_easy   INTEGER NOT NULL DEFAULT 0,
      all_in_count_normal INTEGER NOT NULL DEFAULT 0,
      all_in_count_hard   INTEGER NOT NULL DEFAULT 0
    )
    ''');

  ExecSql(
    '''
    CREATE TABLE IF NOT EXISTS bankruptcy_log (
      id           INTEGER PRIMARY KEY AUTOINCREMENT,
      ts           TEXT    NOT NULL,
      player_count INTEGER,
      skill        INTEGER,
      money_before INTEGER
    )
    ''');

  ExecSql(
    '''
    CREATE TABLE IF NOT EXISTS resume (
      id       INTEGER PRIMARY KEY CHECK (id = 1),
      snapshot TEXT
    )
    ''');

  // 프로필 단일 행 보장(없으면 기본값)
  ExecSql('INSERT OR IGNORE INTO profile (id) VALUES (1)');
end;

class procedure TGostopData.MigrateFromIni;
begin
  // 최초 1회(user_version=0)만: gostop.ini [Player] 전적을 DB로 옮기고 그 섹션을 지운다.
  var LIniPath := TPath.Combine(TPath.GetDirectoryName(FPath), 'gostop.ini');
  if TFile.Exists(LIniPath) then
  begin
    var LIni := TIniFile.Create(LIniPath);
    try
      if LIni.SectionExists('Player') then
      begin
        var LNick := LIni.ReadString('Player', 'Nickname', '');
        var LWins := LIni.ReadInteger('Player', 'Wins', 0);
        var LLosses := LIni.ReadInteger('Player', 'Losses', 0);
        var LKills := LIni.ReadInteger('Player', 'KillCount', 0);
        var LRefills := LIni.ReadInteger('Player', 'RefillCount', 0);
        var LGwang := LIni.ReadInteger('Player', 'GwangSaleCount', 0);

        var LStmt := Prepare(
          'UPDATE profile SET nickname=?1, wins=?2, losses=?3, kills=?4, refills=?5, gwang_sales=?6 WHERE id=1');
        try
          if LNick.Trim <> '' then
          begin
            BindText(LStmt, 1, LNick);
          end
          else
          begin
            BindText(LStmt, 1, '나');
          end;

          sqlite3_bind_int(LStmt, 2, LWins);
          sqlite3_bind_int(LStmt, 3, LLosses);
          sqlite3_bind_int(LStmt, 4, LKills);
          sqlite3_bind_int(LStmt, 5, LRefills);
          sqlite3_bind_int(LStmt, 6, LGwang);
          Check(sqlite3_step(LStmt), 'migrate');
        finally
          sqlite3_finalize(LStmt);
        end;

        LIni.EraseSection('Player');
        LIni.UpdateFile;
      end;
    finally
      LIni.Free;
    end;
  end;

  ExecSql('PRAGMA user_version = 1');
end;

class procedure TGostopData.MigrateSchema;
begin
  // 난이도별 올인 횟수 컬럼 추가(user_version < 2 → 2)
  if UserVersion < 2 then
  begin
    // 각 컬럼 추가 시도. 이미 존재하면(기존 DB에서 EnsureSchema 후) 무시.
    try
      ExecSql('ALTER TABLE profile ADD COLUMN all_in_count_easy INTEGER NOT NULL DEFAULT 0');
    except
      on E: Exception do
      begin
        if not E.Message.Contains('duplicate column') then
        begin
          raise;
        end;
      end;
    end;

    try
      ExecSql('ALTER TABLE profile ADD COLUMN all_in_count_normal INTEGER NOT NULL DEFAULT 0');
    except
      on E: Exception do
      begin
        if not E.Message.Contains('duplicate column') then
        begin
          raise;
        end;
      end;
    end;

    try
      ExecSql('ALTER TABLE profile ADD COLUMN all_in_count_hard INTEGER NOT NULL DEFAULT 0');
    except
      on E: Exception do
      begin
        if not E.Message.Contains('duplicate column') then
        begin
          raise;
        end;
      end;
    end;

    ExecSql('PRAGMA user_version = 2');
  end;
end;

class procedure TGostopData.Open(const APath: string);
begin
  if FDb <> nil then
  begin
    Exit;
  end;

  FPath := APath;
  var LU := UTF8Encode(APath);
  var LDb: HSQLiteDB := nil;
  var LRes := sqlite3_open(PAnsiChar(LU), LDb);
  if LRes <> SQLITE_OK then
  begin
    if LDb <> nil then
    begin
      sqlite3_close(LDb);
    end;

    raise Exception.CreateFmt('SQLite DB 열기 실패(%d): %s', [LRes, APath]);
  end;

  FDb := LDb;
  ExecSql('PRAGMA journal_mode = WAL');
  ExecSql('PRAGMA foreign_keys = ON');
  EnsureSchema;

  if UserVersion < 1 then
  begin
    MigrateFromIni;
  end;

  if UserVersion < 2 then
  begin
    MigrateSchema;
  end;
end;

class procedure TGostopData.Close;
begin
  if FDb <> nil then
  begin
    sqlite3_close(FDb);
    FDb := nil;
  end;
end;

class function TGostopData.IsOpen: Boolean;
begin
  Result := FDb <> nil;
end;

class function TGostopData.LoadProfile: TProfileData;
begin
  Result := Default(TProfileData);
  Result.Nickname := '나';
  Result.AvatarIndex := -1;

  var LStmt := Prepare(
    'SELECT nickname, avatar_index, wins, losses, nagaris, deaths_4p, gwang_sales, kills, refills, all_in_count_easy, all_in_count_normal, all_in_count_hard FROM profile WHERE id=1');
  try
    if sqlite3_step(LStmt) = SQLITE_ROW then
    begin
      Result.Nickname := ColText(LStmt, 0);
      Result.AvatarIndex := sqlite3_column_int(LStmt, 1);
      Result.Wins := sqlite3_column_int(LStmt, 2);
      Result.Losses := sqlite3_column_int(LStmt, 3);
      Result.Nagaris := sqlite3_column_int(LStmt, 4);
      Result.Deaths4p := sqlite3_column_int(LStmt, 5);
      Result.GwangSales := sqlite3_column_int(LStmt, 6);
      Result.Kills := sqlite3_column_int(LStmt, 7);
      Result.Refills := sqlite3_column_int(LStmt, 8);
      Result.AllInCountEasy := sqlite3_column_int(LStmt, 9);
      Result.AllInCountNormal := sqlite3_column_int(LStmt, 10);
      Result.AllInCountHard := sqlite3_column_int(LStmt, 11);
    end;
  finally
    sqlite3_finalize(LStmt);
  end;
end;

class procedure TGostopData.SaveProfileIdentity(const ANickname: string; const AAvatarIndex: Integer);
begin
  var LNick := ANickname.Trim;
  if LNick = '' then
  begin
    LNick := '나';
  end;

  var LStmt := Prepare('UPDATE profile SET nickname=?1, avatar_index=?2 WHERE id=1');
  try
    BindText(LStmt, 1, LNick);
    sqlite3_bind_int(LStmt, 2, AAvatarIndex);
    Check(sqlite3_step(LStmt), 'save profile');
  finally
    sqlite3_finalize(LStmt);
  end;
end;

class procedure TGostopData.BumpStats(const AWinsDelta, ALossesDelta, ANagarisDelta, ADeaths4pDelta,
  AGwangSalesDelta, AKillsDelta, ARefillsDelta: Integer);
begin
  var LStmt := Prepare(
    '''
    UPDATE profile SET
      wins        = wins        + ?1,
      losses      = losses      + ?2,
      nagaris     = nagaris     + ?3,
      deaths_4p   = deaths_4p   + ?4,
      gwang_sales = gwang_sales + ?5,
      kills       = kills       + ?6,
      refills     = refills     + ?7
    WHERE id=1
    ''');
  try
    sqlite3_bind_int(LStmt, 1, AWinsDelta);
    sqlite3_bind_int(LStmt, 2, ALossesDelta);
    sqlite3_bind_int(LStmt, 3, ANagarisDelta);
    sqlite3_bind_int(LStmt, 4, ADeaths4pDelta);
    sqlite3_bind_int(LStmt, 5, AGwangSalesDelta);
    sqlite3_bind_int(LStmt, 6, AKillsDelta);
    sqlite3_bind_int(LStmt, 7, ARefillsDelta);
    Check(sqlite3_step(LStmt), 'bump stats');
  finally
    sqlite3_finalize(LStmt);
  end;
end;

class procedure TGostopData.BumpAllInCount(const AMedalType: TBadgeMedalType; const ADelta: Integer);
begin
  var LColumn := 'all_in_count_easy';
  case AMedalType of
    bmtSilver:
      LColumn := 'all_in_count_normal';
    bmtGold:
      LColumn := 'all_in_count_hard';
  end;

  ExecSql(Format('UPDATE profile SET %s = %s + %d WHERE id=1', [LColumn, LColumn, ADelta]));
end;

class procedure TGostopData.LogBankruptcy(const APlayerCount, ASkill, AMoneyBefore: Integer);
begin
  var LStmt := Prepare(
    'INSERT INTO bankruptcy_log (ts, player_count, skill, money_before) VALUES (?1, ?2, ?3, ?4)');
  try
    BindText(LStmt, 1, FormatDateTime('yyyy-mm-dd''T''hh:nn:ss', Now));
    sqlite3_bind_int(LStmt, 2, APlayerCount);
    sqlite3_bind_int(LStmt, 3, ASkill);
    sqlite3_bind_int(LStmt, 4, AMoneyBefore);
    Check(sqlite3_step(LStmt), 'log bankruptcy');
  finally
    sqlite3_finalize(LStmt);
  end;
end;

class procedure TGostopData.SaveResume(const ASnapshotJson: string);
begin
  if ASnapshotJson = '' then
  begin
    ClearResume;
    Exit;
  end;

  var LStmt := Prepare(
    'INSERT INTO resume (id, snapshot) VALUES (1, ?1) ON CONFLICT(id) DO UPDATE SET snapshot=?1');
  try
    BindText(LStmt, 1, ASnapshotJson);
    Check(sqlite3_step(LStmt), 'save resume');
  finally
    sqlite3_finalize(LStmt);
  end;
end;

class function TGostopData.LoadResume(out ASnapshotJson: string): Boolean;
begin
  ASnapshotJson := '';
  Result := False;
  var LStmt := Prepare('SELECT snapshot FROM resume WHERE id=1');
  try
    if sqlite3_step(LStmt) = SQLITE_ROW then
    begin
      if sqlite3_column_type(LStmt, 0) <> SQLITE_NULL then
      begin
        ASnapshotJson := ColText(LStmt, 0);
        Result := ASnapshotJson <> '';
      end;
    end;
  finally
    sqlite3_finalize(LStmt);
  end;
end;

class procedure TGostopData.ClearResume;
begin
  ExecSql('DELETE FROM resume WHERE id=1');
end;
{$ENDREGION}

end.
