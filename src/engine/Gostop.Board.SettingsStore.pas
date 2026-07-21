unit Gostop.Board.SettingsStore;

// 보드에서 빠져나온 설정 영속화 스토어. 실행 파일 옆 gostop.ini(포터블)에 게임 설정(TGameConfig)과
// UI 레벨 설정(아바타 선택·배속·볼륨·음소거)을 읽고 쓴다. INI 키·섹션 지식을 여기로 모아, 보드는
// "어떤 값을 지속하는지"만 알고 "어디에 어떤 키로 저장하는지"는 몰라도 되게 한다. 게임 설정 자체의
// 직렬화는 TGameConfig.LoadFrom/SaveTo 가 소유하고, 이 스토어는 파일 오케스트레이션 + UI 키를 맡는다.

interface

{$REGION 'uses'}
uses
  Gostop.Engine.Settings;
{$ENDREGION}

type
  /// <summary>게임 설정(TGameConfig) 외에 지속되는 UI 레벨 값. Load 는 현재값을 기본값 삼아 덮어 읽는다.</summary>
  TBoardUISettings = record
    Avatar: Integer;      // 사람이 고른 아바타 인덱스(-1=랜덤)
    GameSpeed: Single;    // 배속(0.5~2.0)
    Volume: Single;       // 볼륨(0~1)
    Muted: Boolean;       // 음소거
  end;

  /// <summary>설정 영속화 스토어(gostop.ini IO). 게임 설정 + UI 설정을 함께 읽고 쓴다.</summary>
  TSettingsStore = record
  public
    /// <summary>INI에서 설정 로드(없으면 넘어온 값이 기본값으로 유지). AConfig 는 Validate 로 보정되고,
    /// AUI.GameSpeed 는 0.5~2.0 으로 clamp 된다. 파일이 없으면 기본값 그대로.</summary>
    class procedure Load(var AConfig: TGameConfig; var AUI: TBoardUISettings); static;
    /// <summary>설정을 INI에 저장. 쓰기 실패(권한 없는 폴더 등)는 게임 진행에 무관하므로 조용히 무시.</summary>
    class procedure Save(const AConfig: TGameConfig; const AUI: TBoardUISettings); static;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.IOUtils,
  System.IniFiles;
{$ENDREGION}

// 설정 파일 경로(실행 파일 옆 gostop.ini — 포터블)
function SettingsPath: string;
begin
  Result := TPath.Combine(TPath.GetDirectoryName(ParamStr(0)), 'gostop.ini');
end;

class procedure TSettingsStore.Load(var AConfig: TGameConfig; var AUI: TBoardUISettings);
begin
  var LIni := TIniFile.Create(SettingsPath);
  try
    AConfig.LoadFrom(LIni);
    AUI.Avatar := LIni.ReadInteger('UI', 'Avatar', AUI.Avatar);
    AUI.GameSpeed := LIni.ReadFloat('UI', 'GameSpeed', AUI.GameSpeed);
    AUI.Volume := LIni.ReadFloat('UI', 'Volume', AUI.Volume);
    AUI.Muted := LIni.ReadBool('UI', 'Muted', AUI.Muted);
  finally
    LIni.Free;
  end;

  AConfig.Validate;   // 수동 편집 대비 값 보정
  AUI.GameSpeed := EnsureRange(AUI.GameSpeed, 0.5, 2.0);
end;

class procedure TSettingsStore.Save(const AConfig: TGameConfig; const AUI: TBoardUISettings);
begin
  try
    var LIni := TIniFile.Create(SettingsPath);
    try
      AConfig.SaveTo(LIni);
      LIni.WriteInteger('UI', 'Avatar', AUI.Avatar);
      LIni.WriteFloat('UI', 'GameSpeed', AUI.GameSpeed);
      LIni.WriteFloat('UI', 'Volume', AUI.Volume);
      LIni.WriteBool('UI', 'Muted', AUI.Muted);
    finally
      LIni.Free;
    end;
  except
    // 설정 저장 실패(쓰기 금지 폴더 등)는 게임 진행에 영향이 없으므로 무시한다
  end;
end;

end.
