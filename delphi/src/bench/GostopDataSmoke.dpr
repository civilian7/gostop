program GostopDataSmoke;

// Gostop.Data(SQLite 데이터 계층) 헤드리스 스모크. 임시 db로 프로필 CRUD·전적·이어하기 스냅샷을 확인한다.
// 빌드: dcc64 -U..\engine;..\thirdparty (sqlite3.dll 을 산출 exe 옆에 둘 것)

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  System.IOUtils,
  SQLite in '..\thirdparty\SQLite.pas',
  Gostop.Data in '..\engine\Gostop.Data.pas';

var
  GFail: Integer = 0;

procedure Check(const ACond: Boolean; const AName: string);
begin
  if ACond then
  begin
    Writeln('  PASS  ' + AName);
  end
  else
  begin
    Writeln('  FAIL  ' + AName);
    Inc(GFail);
  end;
end;

begin
  try
    var LPath := TPath.Combine(TPath.GetTempPath, 'gostop_smoke.db');
    if TFile.Exists(LPath) then
    begin
      TFile.Delete(LPath);
    end;

    Writeln('Gostop.Data 스모크: ' + LPath);
    TGostopData.Open(LPath);
    try
      Check(TGostopData.IsOpen, 'IsOpen');

      // 초기 프로필: 미설정
      var LP := TGostopData.LoadProfile;
      Check(not LP.IsSet, '초기 미설정(AvatarIndex=-1)');
      Check(LP.Nickname = '나', '초기 닉네임 기본값');

      // 신원 저장
      TGostopData.SaveProfileIdentity('테스트', 3);
      LP := TGostopData.LoadProfile;
      Check(LP.IsSet, '저장 후 IsSet');
      Check(LP.Nickname = '테스트', '닉네임 저장(한글)');
      Check(LP.AvatarIndex = 3, '아바타 인덱스 저장');

      // 전적 증가: 승1 킬2 + 나가리1 + 4인죽음1
      TGostopData.BumpStats(1, 0, 1, 1, 0, 2, 0);
      TGostopData.BumpStats(0, 1, 0, 0, 0, 0, 0);   // 패1
      LP := TGostopData.LoadProfile;
      Check(LP.Wins = 1, 'wins=1');
      Check(LP.Losses = 1, 'losses=1');
      Check(LP.Nagaris = 1, 'nagaris=1');
      Check(LP.Deaths4p = 1, 'deaths_4p=1');
      Check(LP.Kills = 2, 'kills=2');
      Check(LP.GameCount = 4, 'GameCount=승1+패1+나가리1+죽음1+광0=4');
      Check(LP.WinRate = 50, 'WinRate=승1/(승1+패1)=50%');

      // 광팔기는 게임수에 포함되나 승률에는 미포함
      TGostopData.BumpStats(0, 0, 0, 0, 1, 0, 0);   // 광팔기1
      LP := TGostopData.LoadProfile;
      Check(LP.GwangSales = 1, 'gwang_sales=1');
      Check(LP.GameCount = 5, 'GameCount=이전4+광1=5');
      Check(LP.WinRate = 50, 'WinRate는 광팔기 무관(여전히 50%)');

      // 오링 로그
      TGostopData.LogBankruptcy(3, 70, -1000);

      // 이어하기 스냅샷
      var LSnap: string;
      Check(not TGostopData.LoadResume(LSnap), '초기 이어하기 없음');
      TGostopData.SaveResume('{"mode":3}');
      Check(TGostopData.LoadResume(LSnap) and (LSnap = '{"mode":3}'), '스냅샷 저장/로드');
      TGostopData.ClearResume;
      Check(not TGostopData.LoadResume(LSnap), '스냅샷 삭제');

      // 빈 문자열 저장 = 삭제
      TGostopData.SaveResume('{"x":1}');
      TGostopData.SaveResume('');
      Check(not TGostopData.LoadResume(LSnap), '빈 스냅샷=삭제');
    finally
      TGostopData.Close;
    end;

    Writeln('');
    if GFail = 0 then
    begin
      Writeln('[성공] 모든 검증 통과');
    end
    else
    begin
      Writeln(Format('[실패] %d건 실패', [GFail]));
      ExitCode := 1;
    end;
  except
    on E: Exception do
    begin
      Writeln(Format('[예외] %s: %s', [E.ClassName, E.Message]));
      ExitCode := 2;
    end;
  end;
end.
