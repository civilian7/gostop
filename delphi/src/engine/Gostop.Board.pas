unit Gostop.Board;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.DateUtils,
  System.IOUtils,
  System.IniFiles,
  System.Math,
  System.Math.Vectors,
  System.Diagnostics,
  System.Generics.Collections,
  System.JSON,
  Winapi.Windows,
  Winapi.ShellAPI,
  FMX.Types,
  FMX.Controls,
  FMX.Graphics,
  FMX.Edit,
  Gostop.Engine.Cards,
  Gostop.Engine.Deck,
  Gostop.Engine.Shodang,
  Gostop.Engine.Deal,
  Gostop.Engine.Scenario,
  Gostop.Board.Controller.Negotiation,
  Gostop.Engine.Score,
  Gostop.Engine.Play,
  Gostop.Engine.AI,
  Gostop.Engine.Characters,
  Gostop.Engine.Settings,
  Gostop.Board.Layout,
  Gostop.Board.Animation,
  Gostop.Board.Host,
  Gostop.Board.State,
  Gostop.Board.Controller.EffectBanner,
  Gostop.Board.Controller.Countdown,
  Gostop.Board.Controller.SlotSpin,
  Gostop.Board.Controller.DialogPop,
  Gostop.Board.Controller.GwangShow,
  Gostop.Board.Animation.Nagari,
  Gostop.Board.Animation.Deal,
  Gostop.Board.Animation.Entrance,
  Gostop.Board.Animation.Effects,
  Gostop.Board.Animation.Turn,
  Gostop.Board.Animation.Medal,
  Gostop.Board.Controller.SeonGiri,
  Gostop.Board.Avatar.Actor,
  Gostop.Board.Avatar.Roster,
  Gostop.Board.Render.Card,
  Gostop.Board.Render.CapturedFan,
  Gostop.Board.Render.ControlBar,
  Gostop.Board.Render.FanPicker,
  Gostop.Board.Dialog.Frame,
  Gostop.Board.Render.Widgets,
  Gostop.Board.Render.Overlay,
  Gostop.Board.SettingsStore,
  Gostop.Board.Dialog.ProgramInfo,
  Gostop.Board.Dialog.GoStop,
  Gostop.Board.Dialog.Shodang,
  Gostop.Board.Dialog.GwangSale,
  Gostop.Board.Dialog.Negotiation,
  Gostop.Board.Dialog.GameOver,
  Gostop.Board.Dialog.Settings,
  Gostop.Board.Dialog.MatchSetup,
  Gostop.Draw.Canvas,
  Gostop.Draw.Fonts,
  Gostop.Engine.FourPlayer,
  Gostop.Media.CardImages,
  Gostop.Media.Audio,
  Gostop.Data,
  Gostop.Board.Settlement;
{$ENDREGION}

type
  // TDlgBtnKind 는 Gostop.Board.Render.Widgets 유닛으로 이동(버튼 렌더러가 소유). uses 로 참조한다.
  // TDealFly 는 Gostop.Board.Animation 유닛으로 이동(딜 애니가 소유). uses 로 참조한다.
  // TSeonStep·TGiriRite·TSeonPick 은 Gostop.Board.Controller.SeonGiri 유닛으로 이동(선뽑기·기리 흐름 소유). uses 로 참조.

  // TCapturedFanSpec 는 Gostop.Board.Render.CapturedFan 유닛으로 이동(획득패 부채 렌더가 소유). uses 로 참조.

  /// <summary>
  ///   고스톱 플레이 보드(FMX 커스텀 컨트롤). 2/3/4인 모드·좌석 배치(반시계)·렌더링·클릭 입력·AI 진행·
  ///   4인 광팔기 협상·고/스톱을 모두 담당한다. 사람은 항상 아래 자리, 나머지는 AI.
  /// </summary>
  TGostopBoard = class(TControl, IGostopBoard, INegotiationHost)
  private
    FImages: TCardImageCache;
    FFeltTile: TBitmap;
    FFeltBrush: TBrush;   // 펠트 타일 브러시(1회 구성 재사용 — 매 프레임 Bitmap 대입=픽셀 복사 회피)
    FRoster: TAvatarRoster;                     // 아바타 에셋 풀 소유·지연 로드(Gostop.Board.Avatar.Roster)
    FSeatAvatar: array [TSeatPos] of Integer;   // 자리별 배정(풀 인덱스, -1=미배정)
    FHumanAvatarIdx: Integer;                   // 사람이 고른 아바타(-1=랜덤). 매치 간 유지
    FAvatarPicking: Boolean;                    // 아바타 선택 오버레이 표시 중
    FAvatarRects: TList<TRectF>;                // 선택 오버레이 아바타 rect
    FMyAvatarRect: TRectF;                      // 내 패널 아바타 rect(클릭 → 선택 열기)

    // 버튼 공용 호버/눌림 상태(모든 버튼이 참조 — 실시간 마우스 위치·좌클릭 유지 여부)
    FMousePos: TPointF;
    FMouseDown: Boolean;
    FHotZones: TList<TRectF>;    // 직전 페인트에서 IsHot 으로 질의된 호버 가능 rect 모음(호버 변화 감지용)
    FCollectHotZones: Boolean;   // Paint 진행 중에만 True — 그때의 IsHot 질의만 수집
    FLastHotZone: TRectF;        // 마우스가 마지막으로 올라 있던 호버 rect(없으면 Empty)

    // 일시정지(스페이스바) — 모든 진행 타이머가 이 플래그를 확인해 멈춘다
    FPaused: Boolean;
    FAutoPlay: Boolean;   // 이번 판 한정 — 켜져 있으면 내 턴도 AI가 대신 진행

    // 상단 컨트롤 바(로고·프로필·게임레벨·일시정지·자동·소리·게임속도) — 게임 중에만 표시
    FGameSpeed: Single;        // 애니·AI 대기 속도 배율(0.5~2.0)
    FVolDragging: Boolean;     // 볼륨 노브 드래그 중
    FSpdDragging: Boolean;     // 속도 노브 드래그 중
    FMuteRect: TRectF;
    FVolTrackRect: TRectF;
    FSpeedRect: TRectF;        // 속도 슬라이더 히트 영역
    FSpeedResetRect: TRectF;   // 속도 1.0× 복귀 버튼
    FHomeRect: TRectF;         // 상단 컨트롤 바의 타이틀 복귀(현재 게임 중지) 버튼
    FBtnPauseBar: TRectF;      // 상단 컨트롤 바의 일시정지/재개 버튼
    FBtnAutoBar: TRectF;       // 상단 컨트롤 바의 자동(이번 판 AI 대신) 버튼
    FBtnMenuNew: TRectF;        // 타이틀 '새게임' 버튼
    FBtnMenuExit: TRectF;
    FBtnMenuContinue: TRectF;  // 타이틀 '이어서 하기' 버튼(저장 파일 없으면 비활성 표시)
    FBtnMenuInfo: TRectF;      // 타이틀 '프로그램정보' 버튼
    FBtnMenuProfile: TRectF;   // 타이틀 '프로필 설정' 버튼
    FCreditRect: TRectF;       // 우하단 제작자 크레딧(클릭=GitHub)
    FOnExitRequest: TNotifyEvent;
    FOnEditProfile: TNotifyEvent;   // 타이틀 '프로필 설정' 클릭 → 앱(Main)이 프로필 폼을 띄운다

    // 프로그램 정보 다이얼로그(타이틀 화면 전용) — 자기완결 컴포넌트로 분리(Gostop.Board.Dialog.ProgramInfo).
    // 최초 열 때 생성해 보드 자식으로 얹고, 이후엔 Popup/Dismiss 로 표시/숨김만 한다.
    FInfoDlg: TProgramInfoDialog;

    // 새게임(설정) — 인원수·난이도·아바타 선택. 자기완결 다이얼로그(Gostop.Board.Dialog.Settings)로 분리.
    // 아바타 피커는 보드-그림 유지(아바타 카드 클릭 시 이 다이얼로그가 숨고 피커가 뜬다 — 교대 표시).
    FConfig: TGameConfig;        // 게임 룰·플레이어 설정(피박/광박/고박/보너스/금액/시드/난이도)
    FProfile: TProfileData;      // 프로필(닉네임·아바타·평생 전적) — DB 권위. 아래 런타임 필드로 미러 동기화.
    FResumeAvailable: Boolean;   // '이어하기' 가능 여부 캐시(타이틀 매 프레임 DB 조회 회피)
    FSettingsDlg: TSettingsDialog;

    // 대전 설정 — 슬롯머신 연출로 AI 배정, 관전 모드. 자기완결 다이얼로그(Gostop.Board.Dialog.MatchSetup).
    // 슬롯 스핀·배정·시작 로직은 보드 유지, 표시 행·관전 상태는 라이브 접근자로 다이얼로그에 전달.
    FMatchSetupDlg: TMatchSetupDialog;
    FSetupCount: Integer;                        // 시작할 인원(2/3/4)
    FSetupHumanRow: Integer;                     // 내 시트 행(0-기반), -1 = 관전(전원 AI)
    FSlot: TSlotSpin;                            // 슬롯머신 릴 컨트롤러(타깃·스텝·타이머 소유 — Gostop.Board.Controller.SlotSpin)

    // 매치 배치(대전 설정 결과, 매치 동안 유지)
    FSpectator: Boolean;                         // 관전 모드(사람 없음, 전원 AI)
    {$IFDEF SIMULATOR}
    FReplayActive: Boolean;                      // --replay 재생 모드(관전 + 전원 리플레이 에이전트, 딜/선/기리/luck 주입·스킵)
    FReplayPlayPending: Boolean;                 // 재생: 딜 완료 후 첫 턴 시작 전 대기(로드 후 5초 지연) 플래그
    FReplayAllowShodang: Boolean;                // 재생: 쇼당 레코드면 쇼당 감지를 켜 UI 발동(그 외 재생은 발산 방지 위해 끔)
    FReplayPath: string;                         // 재생 중인 레코드 경로(반복재생 재시작용)
    FReplayRestartPending: Boolean;              // 부분 판(큐 소진 후 정지) 결과를 잠깐 보여준 뒤 반복재생 재시작 대기
    FReplayAiTakeover: Boolean;                  // 재생: 쇼당 지점부터 실제 AI가 이어받아 계속 플레이(밀어주기 등 재현). 기록 소진 스톨 무시
    {$ENDIF}
    // 시드 고정 모드(--seed/--scenario): 덱을 시드로 섞고 기리·선뽑기를 건너뛰어 딜을 완전히 재현한다.
    // 딜을 정하는 건 덱 순서·기리 커팅·선(先) 셋뿐이라, 이 셋을 고정하면 시드 하나로 같은 판이 나온다.
    FSeedMode: Boolean;
    FSeedValue: Cardinal;                        // 이번 판을 시작한 시드(시드 모드가 아니면 0)
    FPendingSeedMode: Boolean;                   // StartSeededGame 이 세우고 다음 NewGame 이 한 번만 소비
    FPendingSeedValue: Cardinal;
    FRowPos: TSeatRowMap;                        // 시트 행 → 물리 위치(내 시트 = 아래)
    FSeatSkill: array [TSeatPos] of Integer;     // 자리별 AI 난이도
    FSeatLuckRoll: array [TSeatPos] of Integer;  // 이번 판 운 굴림(0=미굴림, 5~99)
    FGame: TGameState;
    FEngine: TTurnEngine;
    FAiObjects: TObjectList<TAiPlayer>;   // AI 객체 소유(OwnsObjects). 정리는 반드시 ClearAgents 경유
    FAgents: TArray<IPlayerAgent>;   // 게임 인덱스 → 에이전트(사람 자리는 nil). FAiObjects 의 객체를 참조
    FSeatAi: TArray<TAiPlayer>;      // 게임 인덱스 → TAiPlayer(사람/재생 자리는 nil). 쇼당 결정·피드 지정용
    FAiTimer: TTimer;
    FPlayerCount: Integer;
    FAiSkill: Integer;
    FHumanIndex: Integer;            // 사람의 게임 인덱스(-1이면 사람 빠짐/관전)
    FBackColor: string;
    FStatus: string;
    FResultRows: TArray<TResultRow>;
    FResultTitle: string;   // 정산창 제목(판돈 배수 안내, 없으면 빈 문자열) — FLedger.Stakes 갱신 전 값 보존
    FGameOverDlg: TGameOverDialog;   // 정산 다이얼로그(자기완결 컴포넌트) — 렌더만, 애니·플로우는 보드
    FAwaitingGoStop: Boolean;

    // 훈장 획득 팝업 대기(결산창은 자식 컨트롤이라 캔버스 애니 위에 항상 그려지므로, 결산창이
    // 닫히고 화면이 비는 다음판 시작 시점(SetupAgentsAndEngine)까지 미뤄서 재생한다).
    FPendingMedalPopup: Boolean;
    FPendingMedalType: TBadgeMedalType;
    FPendingMedalCount: Integer;

    // 정산창 머니 카운트 애니메이션(승자=백단위로 차오름/패자=백단위로 깎임, 모든 줄이 동시 시작·종료).
    // 순서: 정산창 등장 → 1초 대기 → 카운트(TMoneyCountAnimation, 매니저 소유 — 여기는 참조만) →
    // 완료(OnDone)돼야 다음 판 카운트다운·버튼 활성화
    FMoneyAnim: TMoneyCountAnimation;
    FGameOverReady: Boolean;      // 카운트 애니메이션 종료 후 True — 자동진행 카운트다운·버튼 활성화
    FGameOverPending: Boolean;    // 판은 끝났으나 진행 중인 연출(배너·흔들림)이 있어 정산창을 미루는 중

    // 4인 광팔기
    FNegotiating: Boolean;
    FNegDlg: TNegotiationDialog;   // 참가/포기 결정 다이얼로그(자기완결 컴포넌트)
    // 참가·포기를 2등 → 3등 → 말번 순으로 한 자리씩 보여주는 진행 컨트롤러(순서·타이밍은 이쪽 소유).
    // 강조 좌석은 컨트롤러가 논리 좌석으로 알려주고, 물리 좌석 변환·렌더는 보드가 한다.
    FNegFlow: TNegotiationFlow;
    FNegSpotlight: Integer;        // 지금 강조 중인 논리 좌석(-1=없음)
    FTable4: TTableState;
    FSeatMap: TArray<Integer>;       // 게임 인덱스 → 물리 좌석(0..3)
    FSitOutSeat: Integer;
    FGwang: TGwangSale;

    // 시드머니·전적(물리 자리별로 판 간 지속)
    FLedger: TSeatLedger;   // 시드머니·전적·판돈 배수(물리 자리별로 판 간 지속)

    // 쇼당(3인): 활성 상태·관련 플레이어(게임 인덱스)
    FShodang: TShodangState;                     // 쇼당 성립·수락 대기 상태(플로우는 보드 소유)
    FBtnShodang: TRectF;                         // 쇼당 걸기 버튼 영역
    FShodangDlg: TShodangDialog;                 // 수락/거절 다이얼로그(자기완결 컴포넌트)
    FBtnJoin: TRectF;
    FBtnGiveUp: TRectF;
    FCountdown: TAutoAdvanceCountdown;   // 게임종료 팝업 방치 자동진행(벽시계·일시정지 보정은 클래스가 소유)
    // 고·스톱 결정 다이얼로그(자기완결 컴포넌트) — 표시/숨김은 AfterAction 이 게임 상태로 동기화
    FGoStopDlg: TGoStopPromptDialog;
    FNextStartPos: TSeatPos;   // 선(P1)의 물리 위치. 반시계로 P1→P2→P3→P4 배정
    FHumanLogical: Integer;    // 4인에서 사람의 논리 좌석(0=선,1=P2,2=P3,3=P4)
    FNegIsSell: Boolean;       // 협상 버튼이 광팔기(True) / 참가·포기(False)
    FNegAnimTimer: TTimer;     // 협상 광 패 흔들림 애니(주기적 Repaint)
    FNegAnimPhase: Single;     // 흔들림 위상(0~2π 누적)

    // 흔들기·폭탄 연출: 바닥패·뒷패가 좌우로 진동한다. 실제 진행은 TShakeAnimation(매니저)이 맡고
    // 여기서는 참조만 둔다(오프셋 조회·정산 지연 판정용). 없으면 nil.
    FShakeAnim: TShakeAnimation;

    // 4인: 광을 팔거나 죽어서 빠지는 자리의 손패가 뒷패로 합쳐지는 연출.
    // 진행·카드 렌더는 TSitOutFoldAnimation(매니저 소유)이 맡고 여기서는 참조만 둔다(없으면 nil).
    FFoldAnim: TSitOutFoldAnimation;
    FFold: TFoldState;   // 빠지는 자리·광판매 여부·연출 대기분(안내 라벨·연출 시작 파라미터)

    // 광 판매 발표(협상 후 광을 판 경우: 판 광 패 발표) — 렌더/클릭은 자기완결 다이얼로그(FGwangDlg),
    // 게이팅·자동진행 타이머는 TGwangSaleShow 컨트롤러가 소유.
    FGwangSale: TGwangSaleShow;
    FGwangCards: TArray<THwatuCard>;   // 판매자가 판 광 패
    FGwangDlg: TGwangSaleDialog;       // 발표 다이얼로그(자기완결 컴포넌트)

    // 오링(파산) 좌석 신규 플레이어 교체 연출(최대 동시 2명, 화면 밖에서 등장→빈자리로).
    // 진행·렌더는 TSeatEntranceAnimation(애니 매니저)이 맡고, 여기서는 입력·렌더 게이팅만 한다.
    FReplacing: Boolean;   // 등장 연출 진행 중(입력 차단·게임오버 억제 가드)

    // 딜 전 의식(기리·선 뽑기) — 상태 머신·타이머는 Gostop.Board.Controller.SeonGiri 컨트롤러가 소유(보드 소유·해제).
    // 보드에는 렌더 히트 rect 만 남는다(TFanPickerRender/DrawSeonPick 이 채우고 MouseDown 이 소비).
    FGiriRite: TGiriRite;                          // 기리(딜 전 말번 커팅) 컨트롤러
    FGiriRects: TList<TRectF>;                     // 기리 카드 클릭 영역
    FBtnTung: TRectF;                              // 퉁(컷 안 함) 버튼
    FSeonPick: TSeonPick;                          // 선 뽑기(밤일낮장) 컨트롤러
    FSeonRect: array [TSeatPos] of TRectF;         // 선 뽑기 각 카드 rect(사람 클릭 히트)

    // 보너스 뽑기(뒷패 펼쳐 고르기) UI + 가져오기 비행 애니메이션.
    // 비행 진행은 TProgressAnimation(매니저 소유)이 맡고 여기서는 참조만 둔다(없으면 nil = 비행 없음).
    FBonusRects: TList<TRectF>;   // 펼쳐진 뒷패 카드 rect(인덱스 = 뒷패 인덱스)
    FPickAnim: TProgressAnimation;
    FPickIndex: Integer;
    FPickFrom: TPointF;
    FPickTo: TPointF;

    // 국진(9월 열끗) → 쌍피 이동 연출. 게임이 끝나고 정산이 국진을 쌍피로 해석했을 때,
    // 획득 더미 안에서 열끗 무리 → 피 무리로 카드가 옮겨가는 걸 보여준다.
    // 국진은 덱에 한 장뿐이라 대상은 항상 카드 1장·플레이어 1명이다.
    // 진행·비행 렌더는 TGukjinMoveAnimation(매니저 소유)이 맡고 여기서는 참조만 둔다(없으면 nil).
    FGukjinAsPi: array [TSeatPos] of Boolean;   // 이 자리의 국진을 피 무리로 그릴지(이동 완료 후 True)
    FGukjinAnim: TGukjinMoveAnimation;
    FGukjinMoveDone: Boolean;                   // 이번 판에서 이동 판정을 이미 했는지(중복 시작 방지)

    // 애니메이션 매니저 — 등록된 연출들을 단일 타이머로 구동한다(Gostop.Board.Animation).
    // 보드가 비대해져 개별 연출을 점진 이관 중이며, 나가리(무승부)가 첫 입주자다.
    // 나가리는 손패 소진·쇼당 모두 Winner<0 로 정산 직전 한 지점에서 시작된다.
    FAnimMgr: TAnimationManager;
    FNagariAnim: TNagariAnimation;   // 진행 중인 나가리 연출(없으면 nil). 바닥패 스킵·정산 지연 판정에 쓴다
    FNagariAnimDone: Boolean;        // 이번 판에서 이미 나가리 연출을 시작했는지(중복 방지)

    // 표준 다이얼로그(DrawStdDialog) 등장 팝인 — 키 감지·진행은 TDialogPop 컨트롤러가 소유(모든 팝업 공용)
    FDialogPop: TDialogPop;
    FDialogPreMatrix: TMatrix;   // DrawStdDialog 진입 전 매트릭스(EndStdDialog에서 복원)

    // 딜(패 돌리기) 단계 게이팅 플래그(입력·렌더 가드). 실제 연출은 TDealAnimation(매니저)
    FDealing: Boolean;

    // 셔플 연출(딜 직전) 단계 게이팅 플래그(입력·렌더 가드). 실제 연출은 TShuffleAnimation(매니저)
    FShuffling: Boolean;

    // 턴 애니메이션(놓기→뒤집기→먹기). 진행·표시용 상태(Display)·플라이어 렌더는
    // TTurnAnimation(Gostop.Board.Animation.Turn, 매니저 소유)이 맡고 여기서는 참조만 둔다(없으면 nil).
    // 진행 중이면 RState 가 애니의 Display 를 읽고, 입력·오버레이는 Assigned(FTurnAnim)으로 게이팅한다.
    FTurnAnim: TTurnAnimation;
    FClickRect: TRectF;             // 사람이 클릭한 손패 rect(놓기 애니 출발점)

    // 특수 상황(쪽·따닥·싹쓸이·폭탄·흔들기·뻑·총통 등) 배너 — 큐·페이싱·타이머는 TEffectBanner
    // (Gostop.Board.Controller.EffectBanner)가 소유. 여기는 이벤트 수집 목록과 배너 객체만 둔다.
    FTurnEvents: TList<TPlayEvent>;
    FEffect: TEffectBanner;
    // 좌석별 자기완결 아바타 액터(표정 상태·전환 애니를 스스로 관리). 화난 표정 등은
    // FAvatarActors[pos].HoldExpression 명령만 하면 지정시간 뒤 알아서 평상시로 돌아온다.
    FAvatarActors: array [TSeatPos] of TAvatarActor;

    // 캐릭터 말풍선(턴 시작마다 일정 확률로 그 좌석 캐릭터의 대사를 잠깐 띄움). 말풍선 상태·타이밍은
    // 좌석별 아바타 액터가 소유하고, 여기서는 "언제 말할지" 트리거 중복 방지 인덱스만 남긴다.
    FLastSpeechGameIndex: Integer;   // 마지막으로 말풍선을 시도한 게임 인덱스(같은 턴 중복 방지)

    // 입력/렌더 보조
    FHandRects: TList<TRectF>;
    FHandIndexMap: TList<Integer>;
    FFloorRects: TList<TRectF>;
    FFloorIndexMap: TList<Integer>;
    FChoice: TCardChoiceState;   // 바닥 짝 선택·뒤집기 선택 대기 상태
    FHoverHand: Integer;
    FHoverBonus: Integer;
    // 뒷패 더미 맨 위 장: 카드빚(폭탄)이 남은 내 턴엔 클릭해서 손패를 내지 않고 뒤집기만 할 수 있다.
    // rect 는 그릴 때 기록하고(뒷패가 없으면 비움) 클릭·호버 판정에 쓴다.
    FStockRect: TRectF;

    FOnStateChanged: TNotifyEvent;
    FOnGameOver: TNotifyEvent;

    procedure AiTimerTick(Sender: TObject);
    procedure ClearAgents;
    procedure ClearGame;
    procedure GenerateFeltTile;
    procedure AfterAction;
    procedure StartPlay;
    procedure SetupAgentsAndEngine(const AFreshDeal: Boolean);
    procedure SaveMatchSnapshot;
    function  LoadSavedGame: Boolean;
    function  CanResumeMatch: Boolean;
    procedure RefreshResumeAvailable;
    procedure StartNegotiation;
    procedure StartNegotiationDeal;
    procedure BeginNegotiationPrompt;
    procedure ShowNegotiationDialog;
    procedure NegotiationDecide(const AJoin: Boolean);
    function  SeatPosOfLogical(const ALogical: Integer): TSeatPos;
    function  IsHumanSeat(const ALogical: Integer): Boolean;
    function  AiGiveUp(const ALogicalSeat: Integer): Boolean;
    procedure ResolveNegotiation(const AP2Give, AP3Give, AP4Sell: Boolean);
    procedure DrawNegotiationSpotlight;

    // INegotiationHost — 협상 순차 진행 컨트롤러가 판단·화면 반영을 요청하는 창구
    function  NegIsHumanSeat(const ALogical: Integer): Boolean;
    function  NegIsForcedJoin(const ALogical: Integer): Boolean;
    function  NegAiGivesUp(const ALogical: Integer): Boolean;
    function  NegMalbeonHasGwang: Boolean;
    procedure NegSpotlight(const ALogical: Integer);
    procedure NegSpeak(const ALogical: Integer; const AKind: TNegBeatKind; const AText: string);
    procedure NegAskHuman(const ALogical: Integer);
    procedure NegDone(const AP2Give, AP3Give, AP4Sell: Boolean);
    procedure NegRepaint;
    procedure BeginSitOutFold(const APos: TSeatPos; const ACount: Integer; const ASold: Boolean; const AOnDone: TProc);
    procedure FoldSitOutThenPlay;
    procedure DrawSitOutFold;
    procedure ShowGwangSaleDialog;
    function  ActivePhysicalSeats: TArray<TSeatPos>;
    function  PickReplacementAvatar(const AExtraExclude: Integer): Integer;
    function  SeatAvatarRect(const APos: TSeatPos): TRectF;
    procedure BeginSeatReplacement(const AStartPos: TSeatPos);
    procedure NegAnimTick(Sender: TObject);
    procedure ProceedAfterSeon;
    function  MalbeonPos: TSeatPos;
    procedure RequestGiri(const ADeck: TDeck; const AProceed: TProc<TDeck>);
    function  FanGeometry: TFanGeometry;
    procedure DrawGiri;
    function  SeonActivePositions: TArray<TSeatPos>;
    function  SeonGameIndex: Integer;
    function  SeonPosLabel(const APos: TSeatPos): string;
    procedure DrawSeonPick;
    procedure BeginShuffleEffect(const AOnDone: TProc);
    procedure BeginDealAnimation(const AFloor: TArray<THwatuCard>; const AConfig: TDealConfig; const AOrder: TArray<TSeatPos>;
      const AOnDone: TProc);
    function  DealDeckPoint: TPointF;
    procedure StartBonusPick(const AStockIndex: Integer);
    procedure DrawBonusDraw;
    procedure BuildFinalSummary;
    function  PresentationBusy: Boolean;
    procedure MaybeBeginGameOver;
    procedure PlayChosen(const AHandIndex: Integer; const AFloorChoice: Integer);
    function  HumanCanFlipOnly: Boolean;
    procedure HumanFlipOnly;
    procedure AutoStopIfLastCard;
    procedure EnterFlipChoice;
    function RState: TGameState;
    procedure StartTurnAnimation(const ABefore: TGameState; const AOnDone: TProc);
    procedure DrawEffectBanner;
    procedure BeginNagariAnim;
    // IGostopBoard(⊃ IAnimationHost) 구현 — 나머지(CenterRegion·CardSize·ShakeOffsetX·DrawCardRotated·
    // BeginShakeEffect·CapturedAnchor·CardCenterInFloor·CollectTurnEffects·QueueEffect·SeatDisplayName)는
    // 기존 메서드가 그대로 인터페이스 계약을 만족한다.
    function  GetCanvas: TCanvas;
    function  GetGameSpeed: Single;
    function  GiriCutPoint(const ACutIndex: Integer): TPointF;
    procedure NotifyStateChanged;
    procedure PlaySound(const AName: string);
    procedure RequestRepaint;
    procedure SetStatus(const AText: string);
    procedure BeginShakeEffect(const AAmplitude: Single = 1.0);
    function  ShakeOffsetX: Single;
    procedure ForceSpeech(const ASeat: TSeatPos; const AText: string);
    procedure MaybeShowSpeech;
    procedure DrawSpeechBubble;
    procedure CollectTurnEffects;
    procedure QueueEffect(const AText: string);
    function CapturedAnchor(const AActor: Integer): TPointF;
    function FloorMatchOrdinal(const AFloorIndex, AMonth: Integer): Integer;
    function CanCaptureCard(const ACard: THwatuCard): Boolean;
    function PhysicalPos(const AGameIndex: Integer): TSeatPos;
    function SeatLabel(const APhysicalSeat: Integer): string;
    function LogicalSeatOf(const APos: TSeatPos): Integer;
    function CardSize: TSizeF;
    procedure DrawFront(const R: TRectF; const AAssetId: string);
    procedure DrawBack(const R: TRectF);
    procedure DrawLabel(const R: TRectF; const AText: string; const AColor: TAlphaColor;
      const ASize: Single; const ABold: Boolean = False);
    procedure DrawCapturedFan(const APile: TList<THwatuCard>; const AX, ARight, AY, AScale: Single;
      const AAnchorRight: Boolean = False; const AGukjinAsPi: Boolean = False; const ASkipPileIndex: Integer = -1);
    procedure DrawCapturedFanV(const APile: TList<THwatuCard>; const ACX, ATopY, ABottomY, AScale, AAngle: Single;
      const AAnchorBottom: Boolean = False; const AReverse: Boolean = False; const ABadgeDir: Integer = 1;
      const AGukjinAsPi: Boolean = False; const ASkipPileIndex: Integer = -1);
    function  CapturedFanSpec(const APos: TSeatPos; const AIsHuman: Boolean): TCapturedFanSpec;
    procedure BeginGukjinMove;
    function  GukjinSlotRect(const AGameIndex, APileIndex: Integer; const AGukjinAsPi: Boolean): TRectF;
    procedure DrawCardRotated(const ACenterX, ACenterY, ACardW, ACardH, AAngle: Single; const AAssetId: string; const ABack: Boolean);
    procedure DrawHumanHand(const ARegion: TRectF);
    procedure DrawHandList(const AHand: TList<THwatuCard>; const ARegion: TRectF; const AInteractive: Boolean;
      const ARaiseIds: TArray<string> = nil; const AScale: Single = 1.0);
    procedure DrawPlayerPanel(const APos: TSeatPos);
    procedure DrawPanels;
    procedure LoadAvatarPool;
    function  ResultAvatarBitmap(const AAvatarIdx: Integer; const AIsWinner, AIsPenalized: Boolean): TBitmap;
    function  NormalAvatarBitmap(const AAvatarIdx: Integer): TBitmap;
    procedure AssignAvatars;
    procedure SetHumanAvatar(const AIndex: Integer);
    procedure DrawAvatarPicker;
    procedure DrawControlBar;
    function  ShowControlBar: Boolean;
    function  BarInset: Single;
    procedure PaintGame;
    procedure DrawTitleMenu;
    procedure ShowSettingsDialog;
    // 선택형 아바타 카드 렌더는 Gostop.Board.Render.Card(TSelectCardRender)로 분리됨
    function  CfgScore: TScoreOptions;
    function  CfgRules: TRuleSet;
    function  CfgDeckOptions: TDeckOptions;
    procedure LoadSettings;
    procedure SaveSettings;
    function  GetHasProfile: Boolean;
    procedure LoadProfileFromDb;
    procedure SyncProfileToRuntime;
    procedure BumpProfileStats(const AWins, ALosses, ANagaris, ADeaths4p, AGwangSales, AKills, ARefills: Integer);
    function  AiSkillToMedalType(const AAiSkill: Integer): TBadgeMedalType;
    procedure DebugForceBankruptOpponent;
    procedure OpenMatchSetup(const ACount: Integer);
    procedure ShowMatchSetupDialog;
    function  MatchRowInfo(const ARow: Integer): TMatchRowInfo;
    procedure ToggleSpectator;
    procedure StartMatchFromSetup;
    function  PickUnusedAvatar: Integer;
    function  AvatarName(const AIndex: Integer): string;
    procedure RollSeatLuck;
    function  SeatDisplayName(const APos: TSeatPos): string;
    procedure SetVolumeFromX(const AX: Single);
    procedure SetSpeedFromX(const AX: Single);
    function  PlayerPanelRect(const APos: TSeatPos): TRectF;
    function  SeatCardArea(const APos: TSeatPos): TRectF;
    function PlayerAtPos(const APos: TSeatPos): Integer;
    procedure DrawOpponent(const AGameIndex: Integer; const APos: TSeatPos; const ARegion: TRectF);
    procedure DrawCommonArea;
    procedure DrawCenter(const ARegion: TRectF);
    function FloorLayout(const AFloor: TList<THwatuCard>): TArray<TRectF>;
    function CardCenterInFloor(const AFloor: TList<THwatuCard>; const AAssetId: string): TPointF;
    procedure DrawRegion(const ARegion: TRectF; const AHighlight: Boolean);
    function SeatRegion(const APos: TSeatPos): TRectF;
    function CenterRegion: TRectF;
    function CommonAreaRect: TRectF;
    procedure DrawNegotiation;
    procedure GameOverContinue;
    procedure GameOverQuit;
    procedure ShowGoStopDialog;
    procedure ShowAiGoStopDialog;
    procedure DrawShodangButton;
    function  AiAt(const AIndex: Integer): TAiPlayer;
    function  AiShodangAccept(const AResponder, ACaller, AOther: Integer): Boolean;
    function  HumanCanShodang: Boolean;
    procedure HumanCallShodang;
    procedure AiExecuteTurn;
    procedure AiCallShodang(const ACaller: Integer);
    procedure ResolveShodang(const ACaller, AOppA, AOppB: Integer; const AAccA, AAccB: Boolean);
    procedure ShowShodangFlow(const ACaller: Integer);
    {$IFDEF SIMULATOR}
    procedure InstallReplayAiTakeover;
    procedure RestartReplay;
    {$ENDIF}
    function  DrawStdDialog(const ATitle: string; const AWidth, AHeight: Single): TRectF;
    procedure EndStdDialog;
    function  AdjustColor(const AColor: TAlphaColor; const ADelta: Integer): TAlphaColor;
    function  HotZoneAt(const APoint: TPointF): TRectF;
    function  IsHot(const ARect: TRectF): Boolean;
    function  IsPressed(const ARect: TRectF): Boolean;
    function  DrawStdButton(const ARect: TRectF; const ACaption: string; const AKind: TDlgBtnKind;
      const AEnabled: Boolean = True; const AFontSize: Single = 17): TRectF;

    // MouseDown 디스패치 분기(화면/상태별로 분리 — 각자 원래 항상 Exit로 끝나던 블록 그대로)
    procedure MouseDownGiri(const LPoint: TPointF);
    procedure MouseDownTitleArea(const LPoint: TPointF);
    procedure MouseDownTitleButtons(const LPoint: TPointF);
    procedure MouseDownAvatarPicker(const LPoint: TPointF);
    procedure MouseDownSeonPick(const LPoint: TPointF);
    procedure MouseDownBonusDraw(const LPoint: TPointF);
    procedure ShowGameOverDialog;
    procedure MouseDownFlipChoice(const LPoint: TPointF);
    procedure MouseDownNegotiation(const LPoint: TPointF);
    procedure MouseDownFloorChoice(const LPoint: TPointF);
    procedure MouseDownPlayHand(const LPoint: TPointF);
  protected
    procedure DoPaintScene;
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Single); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Single); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Single); override;
    procedure DoMouseLeave; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>새 게임을 시작합니다.</summary>
    /// <param name="APlayerCount">플레이어 수(2/3/4). 4인은 광팔기 협상 후 3인이 친다.</param>
    /// <param name="AiSkill">AI 능력치(0~100).</param>
    /// <param name="AStartPos">선(먼저 두는 자리). 기본은 위(P1). '다음게임'에서 이전 승자 자리를 넘긴다.</param>
    /// <param name="ANewMatch">새 매치면 True(시드머니·전적 리셋). '다음게임'은 False로 이어간다.</param>
    procedure NewGame(const APlayerCount: Integer = 2; const AiSkill: Integer = 70; const AStartPos: TSeatPos = spTop; const ANewMatch: Boolean = True);

    /// <summary>
    ///   덱 시드를 고정해 새 판을 시작합니다. 기리(커팅)와 선뽑기를 건너뛰고 선을 사람으로 고정하므로
    ///   같은 시드는 언제나 같은 손패·바닥을 만듭니다. 원하는 상황을 반복 검증할 때 씁니다.
    /// </summary>
    /// <param name="APlayerCount">인원수(2·3). 4인은 협상 분기가 별도라 지원하지 않습니다.</param>
    /// <param name="AiSkill">AI 난이도(0~100).</param>
    /// <param name="ASeed">덱 셔플 시드. 전역 난수(운 굴림)도 같은 값으로 맞춥니다.</param>
    procedure StartSeededGame(const APlayerCount: Integer; const AiSkill: Integer; const ASeed: Cardinal);

    /// <summary>
    ///   지정한 시나리오 조건(딜 시점에 확정되는 것)을 만족하는 시드를 찾아 그 판으로 시작합니다.
    ///   딜만 반복해 판정하므로 즉시 끝납니다.
    /// </summary>
    /// <param name="APlayerCount">인원수(2·3).</param>
    /// <param name="AiSkill">AI 난이도(0~100).</param>
    /// <param name="AKind">찾을 시나리오.</param>
    /// <returns>조건을 만족하는 시드를 찾아 시작했으면 True. 못 찾으면 False(판을 시작하지 않음).</returns>
    function StartScenarioGame(const APlayerCount: Integer; const AiSkill: Integer;
      const AKind: TScenarioKind): Boolean;

    /// <summary>이번 판을 시작한 덱 시드. 시드 고정 모드가 아니면 0입니다.</summary>
    property SeedValue: Cardinal read FSeedValue;
    {$IFDEF SIMULATOR}
    /// <summary>
    ///   [SIMULATOR 전용] 저장된 플레이 레코드 파일을 로드해 그 판을 관전 모드로 그대로 재생한다.
    ///   타이틀·설정·선뽑기·기리를 건너뛰고 덱을 기록 순서로 주입, 전 시트를 리플레이 에이전트로 채워
    ///   기록된 수를 자동으로 되먹인다. 로드 실패 시 False(호출자가 타이틀 유지).
    /// </summary>
    function StartReplayFromFile(const APath: string): Boolean;
    {$ENDIF}
    /// <summary>사람이 '고'를 선언합니다(고/스톱 대기 중일 때만).</summary>
    procedure HumanGo;
    /// <summary>사람이 '스톱'을 선언합니다(고/스톱 대기 중일 때만).</summary>
    procedure HumanStop;
    /// <summary>일시정지 상태를 켜고 끕니다(스페이스바 등 외부 단축키에서 호출).</summary>
    procedure TogglePause;
    /// <summary>이번 판 한정 자동 진행(내 턴도 AI가 대신 결정)을 켜고 끕니다.</summary>
    procedure ToggleAutoPlay;
    /// <summary>현재 텍스트 입력(닉네임 편집 등)이 포커스를 갖고 있는지 — 단축키가 타이핑을 가로채지 않도록.</summary>
    function IsTextInputActive: Boolean;

    /// <summary>현재 상태 안내 문구.</summary>
    property StatusText: string read FStatus;
    /// <summary>사람이 고/스톱을 선택해야 하는 상태인지.</summary>
    property AwaitingGoStop: Boolean read FAwaitingGoStop;
    /// <summary>뒷장 색(red/blue/green/purple/black).</summary>
    property BackColor: string read FBackColor write FBackColor;
    /// <summary>타이틀 메뉴의 '종료' 클릭 시(폼이 닫기 처리).</summary>
    property OnExitRequest: TNotifyEvent read FOnExitRequest write FOnExitRequest;
    /// <summary>타이틀 '프로필 설정' 클릭 시(폼이 프로필 편집 모달을 띄우고, 저장되면 ReloadProfile 호출).</summary>
    property OnEditProfile: TNotifyEvent read FOnEditProfile write FOnEditProfile;
    /// <summary>프로필이 설정됐는가(아바타를 골랐는가). 미설정이면 새게임·이어하기 비활성.</summary>
    property HasProfile: Boolean read GetHasProfile;
    /// <summary>DB에서 프로필을 다시 읽어 런타임 미러(닉네임·아바타·전적)를 갱신하고 리페인트한다.</summary>
    procedure ReloadProfile;
    /// <summary>상태가 바뀔 때(폼이 버튼·상태표시 갱신용).</summary>
    property OnStateChanged: TNotifyEvent read FOnStateChanged write FOnStateChanged;
    /// <summary>게임이 끝났을 때.</summary>
    property OnGameOver: TNotifyEvent read FOnGameOver write FOnGameOver;
  end;

implementation

{$IFDEF SIMULATOR}
{$REGION 'uses'}
uses
  Gostop.Sim.Replay;   // [SIMULATOR] --replay 재생: 레코드 로드·덱 주입·리플레이 에이전트
{$ENDREGION}
{$ENDIF}

const
  GWANG_UNIT_PRICE = 1;      // 광 1개당 단가(광값 = 광개수 × 단가)
  // PANEL_W/PANEL_H는 Gostop.Board.Layout 유닛에 있음(uses로 참조)
  AI_SKILL_LABELS: array [0 .. 3] of string = ('병아리', '선수', '타짜', '신의손');
  AI_SKILL_VALUES: array [0 .. 3] of Integer = (30, 50, 70, 100);
  GAME_MODE_LABELS: array [2 .. 4] of string = ('맞고', '삼파전', '광팔어유');   // 2/3/4인 모드 별칭
  GAME_OVER_COUNTDOWN_SECONDS = 5.0;   // 게임종료 팝업 방치 시 자동진행까지의 대기 시간(초)
  // 테스트용: 매 판 정산 직후 상대 1명을 강제로 오링(파산)시켜 새 도전자 등장 애니·훈장 적립을 즉시 확인한다.
  // 확인이 끝나면 반드시 False로 되돌릴 것(정식 빌드에 남기지 않는다).
  DEBUG_FORCE_BANKRUPT_EACH_HAND = False;
  // --scenario 로 조건을 만족하는 시드를 찾을 때의 최대 시도 수. 딜만 돌려 판정하므로 충분히 크게 잡아도
  // 즉시 끝난다(가장 드문 총통도 이 안에서 잡힌다).
  SCENARIO_MAX_TRIES = 200000;

// 군용담요 텍스처용 결정론적 섬유 잡음(-32..31). 좌표 해시 기반(Random 미사용).
function FeltNoise(const AX, AY: Integer): Integer;
begin
  var LH: Cardinal := (Cardinal(AX) * 73856093) xor (Cardinal(AY) * 19349663);
  LH := (LH xor (LH shr 13)) * 1274126177;
  LH := LH xor (LH shr 16);
  Result := Integer(LH and $3F) - 32;
end;

// CardSortKey·CapturedGroup 는 Gostop.Board.Render.CapturedFan 유닛으로 이동(획득패 정렬/분류가 소유).
// CardSortKey 는 손패 정렬(아래 SortedIndices)도 쓰는 공용 순수 함수라 유닛 interface 로 노출됨 — uses 참조.

function SortedIndices(const AList: TList<THwatuCard>): TArray<Integer>;
begin
  SetLength(Result, AList.Count);
  for var I := 0 to AList.Count - 1 do
  begin
    Result[I] := I;
  end;

  for var I := 1 to High(Result) do
  begin
    var LIdx := Result[I];
    var LKey := CardSortKey(AList[LIdx]);
    var J := I - 1;
    while (J >= 0) and (CardSortKey(AList[Result[J]]) > LKey) do
    begin
      Result[J + 1] := Result[J];
      Dec(J);
    end;

    Result[J + 1] := LIdx;
  end;
end;

// CardsRemoved/CardsAdded/RemoveCardByAsset/EventSoundPriority 는 Gostop.Board.Animation.Turn 유닛으로
// 이동(턴 애니가 소유하는 상태 차이 계산·사운드 우선순위).

// 특수 상황 이벤트 → 배너 문구('' = 배너 없음)
function EventEffectLabel(const AKind: TPlayEventKind): string;
begin
  case AKind of
    pekJjok:
      begin
        Result := '쪽!';
      end;
    pekTtadak:
      begin
        Result := '따닥!';
      end;
    pekSseul:
      begin
        Result := '싹쓸이!';
      end;
    pekBomb:
      begin
        Result := '폭탄!';
      end;
    pekShake:
      begin
        Result := '흔들기!';
      end;
    pekReverseGo:
      begin
        Result := '역고!';
      end;
    pekBbeok:
      begin
        Result := '뻑!';
      end;
    pekJabbeok:
      begin
        Result := '자뻑!';
      end;
    pekYeonbbeok:
      begin
        Result := '연뻑!';
      end;
    pekCheotbbeok:
      begin
        Result := '첫뻑!';
      end;
    pekSambbeok:
      begin
        Result := '쓰리뻑!';
      end;
    pekChongtong:
      begin
        Result := '총통!';
      end;
    // pekBonusCapture는 배너 없음 — 뒤집기 중 조커는 "한장 더~"가 즉시 뜨고,
    // 손에서 낸 조커는 뒷패 고르기 다이얼로그가 떠서 별도 배너가 중복·잉여가 됨
    pekGo:
      begin
        Result := '고!';
      end;
  else
    begin
      Result := '';
    end;
  end;
end;

// SortIndexList 는 Gostop.Board.Render.CapturedFan 유닛으로 이동(획득패 정렬이 소유).

{$REGION 'TGostopBoard'}
constructor TGostopBoard.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  HitTest := True;

  // 클래스에는 IGostopBoard 만 나열돼 있어 조상(IAnimationHost) 타입 파라미터에 Self 를 직접 줄 수
  // 없다(E2010) — 하위 인터페이스 변수를 거치면 조상으로의 할당이 허용된다(인터페이스 간 호환)
  var LHost: IGostopBoard := Self;

  // 상태백(Gostop.Board.State) — 필드만 담는 묶음이라 기본 0 초기화로 충분
  FShodang := TShodangState.Create;
  FChoice := TCardChoiceState.Create;
  FFold := TFoldState.Create;
  FLedger := TSeatLedger.Create;
  FBackColor := 'red';
  FHoverHand := -1;
  FHoverBonus := -1;
  FStockRect := TRectF.Empty;
  FPlayerCount := 2;
  FAiSkill := 70;
  FStatus := '새 게임을 시작하세요';
  FGiriRects := TList<TRectF>.Create;
  FGiriRite := TGiriRite.Create(Self);
  FSeonPick := TSeonPick.Create(Self);
  FSeonPick.OnFinish :=
    procedure(AWinner: TSeatPos)
    begin
      FNextStartPos := AWinner;
      ProceedAfterSeon;
    end;
  FHandRects := TList<TRectF>.Create;
  FHandIndexMap := TList<Integer>.Create;
  FHotZones := TList<TRectF>.Create;
  FFloorRects := TList<TRectF>.Create;
  FFloorIndexMap := TList<Integer>.Create;
  FAiObjects := TObjectList<TAiPlayer>.Create(True);
  FRoster := TAvatarRoster.Create;
  FImages := TCardImageCache.Create;
  FAiTimer := TTimer.Create(Self);
  FAiTimer.Interval := 650;
  FAiTimer.Enabled := False;
  FAiTimer.OnTimer := AiTimerTick;
  FTurnEvents := TList<TPlayEvent>.Create;
  FEffect := TEffectBanner.Create(LHost);
  FEffect.OnDrained :=
    procedure
    begin
      MaybeBeginGameOver;   // 배너가 다 끝났으니 미뤄둔 정산창이 있으면 지금 띄운다
    end;
  FLastSpeechGameIndex := -1;
  FDialogPop := TDialogPop.Create(LHost);
  FBonusRects := TList<TRectF>.Create;
  FAvatarRects := TList<TRectF>.Create;
  FHumanAvatarIdx := -1;
  for var LP := spTop to spRight do
  begin
    FSeatAvatar[LP] := -1;
    FSeatSkill[LP] := 70;
  end;

  FSlot := TSlotSpin.Create(LHost, FRoster);
  FSlot.OnPickTarget :=
    function: Integer
    begin
      Result := PickUnusedAvatar;   // 사람 아바타·기존 타깃(FSlot.Target) 중복 회피
    end;
  // 협상 순차 진행(2등→3등→말번) — 판단·화면 반영은 보드(INegotiationHost)가 답한다
  FNegSpotlight := -1;
  FNegFlow := TNegotiationFlow.Create(Self);
  FGwangSale := TGwangSaleShow.Create(LHost);
  FGwangSale.OnFinished :=
    procedure
    begin
      if Assigned(FGwangDlg) then
      begin
        FGwangDlg.Visible := False;   // 다이얼로그 숨김(흔들림 타이머는 스스로 멈춘다)
      end;

      FoldSitOutThenPlay;   // 판 광 패 발표가 끝났으니 그 자리 손패를 뒷패로 합치는 연출
    end;
  FCountdown := TAutoAdvanceCountdown.Create(LHost);
  FCountdown.OnExpired :=
    procedure
    begin
      // 방치 자동진행: 오링된 휴먼이면 타이틀로, 아니면 다음 판
      if (not FSpectator) and (FHumanIndex >= 0) and FLedger.IsBroke(spBottom) then
      begin
        GameOverQuit;
      end
      else
      begin
        GameOverContinue;
      end;
    end;
  FNegAnimTimer := TTimer.Create(Self);
  FNegAnimTimer.Interval := 33;   // ~30fps 흔들림
  FNegAnimTimer.Enabled := False;
  FNegAnimTimer.OnTimer := NegAnimTick;
  FShakeAnim := nil;

  FAnimMgr := TAnimationManager.Create(LHost);
  for var LP := Low(TSeatPos) to High(TSeatPos) do
  begin
    FAvatarActors[LP] := TAvatarActor.Create(FAnimMgr);   // 매니저 생성 뒤에 주입
  end;
  FNagariAnim := nil;
  FSetupHumanRow := 0;
  FRowPos[0] := spTop;
  FRowPos[1] := spBottom;
  FRowPos[2] := spLeft;
  FRowPos[3] := spRight;

  FGameSpeed := 1.0;

  // 게임 룰 기본값(설정창에서 변경 가능)
  FConfig.Reset;

  Randomize;   // 아바타 랜덤 배정·AI 연출용(덱 셔플은 별도 보안 난수 사용)
  LoadSettings;   // INI(gostop.ini)에서 룰·볼륨·배속 복원
  LoadProfileFromDb;   // 프로필(닉네임·아바타·전적)은 DB(Gostop.Data)에서 — 런타임 필드로 미러
  RefreshResumeAvailable;   // 지난 세션의 이어하기 스냅샷 존재 여부 캐시(타이틀 버튼 활성 판정)
end;

destructor TGostopBoard.Destroy;
begin
  ClearGame;   // 앱 종료에 의한 정리(이어하기 스냅샷은 DB에 보존됨)
  FreeAndNil(FAiObjects);
  FreeAndNil(FTurnEvents);
  FreeAndNil(FBonusRects);
  FreeAndNil(FAvatarRects);
  FreeAndNil(FRoster);   // 아바타 풀·절차 폴백 비트맵 전부 해제(TAvatarRoster.Destroy)
  FreeAndNil(FFeltBrush);
  FreeAndNil(FFeltTile);
  FreeAndNil(FImages);
  FreeAndNil(FFloorIndexMap);
  FreeAndNil(FFloorRects);
  FreeAndNil(FHotZones);
  FreeAndNil(FHandIndexMap);
  FreeAndNil(FHandRects);
  FreeAndNil(FGiriRects);
  FreeAndNil(FGiriRite);   // 내부 타이머·대기 덱 함께 해제
  FreeAndNil(FSeonPick);   // 내부 타이머·뽑기 덱 함께 해제
  FreeAndNil(FEffect);     // 배너 큐·내부 타이머 함께 해제
  FreeAndNil(FCountdown);  // 카운트다운 내부 타이머 함께 해제
  FreeAndNil(FSlot);       // 슬롯 릴 내부 타이머 함께 해제
  FreeAndNil(FDialogPop);
  FreeAndNil(FNegFlow);   // 내부 타이머 함께 해제
  FreeAndNil(FGwangSale);
  FreeAndNil(FShodang);
  FreeAndNil(FChoice);
  FreeAndNil(FFold);
  FreeAndNil(FLedger);
  for var LP := Low(TSeatPos) to High(TSeatPos) do
  begin
    FAvatarActors[LP].Free;
  end;

  FNagariAnim := nil;         // 매니저가 소유(OwnsObjects) — 아래 매니저 해제 시 함께 정리
  FreeAndNil(FAnimMgr);
  inherited Destroy;
end;

// AI 에이전트 일괄 정리. 순서 계약: 반드시 인터페이스 배열(FAgents)을 먼저 비운 뒤 소유 리스트
// (FAiObjects)를 비운다 — TAiPlayer 는 참조 카운트 비활성(_AddRef/_Release=-1) 구현이라, 소유
// 리스트가 먼저 객체를 해제하면 FAgents 에 남은 인터페이스가 해제된 VMT 를 가리키는 AV 가 된다.
// 두 컬렉션을 따로 비우지 말고 항상 이 헬퍼를 경유할 것.
procedure TGostopBoard.ClearAgents;
begin
  FAgents := nil;
  FSeatAi := nil;   // FAiObjects 객체를 참조만 하므로 소유 리스트 해제 전에 함께 끊는다
  if Assigned(FAiObjects) then
  begin
    FAiObjects.Clear;
  end;
end;

procedure TGostopBoard.ClearGame;
begin
  FAiTimer.Enabled := False;

  // 기리 대기 상태 정리(대기 중 취소 시 덱 누수 방지 — 컨트롤러가 타이머·덱을 함께 정리)
  FGiriRite.Reset;

  // 쇼당 상태 정리
  FShodang.Active := False;
  FShodang.Pending := False;

  // 잔상·스테일 상태 리셋(타이틀 복귀 시 배너·고/스톱 플래그 잔존 방지)
  FAwaitingGoStop := False;
  FEffect.Reset;

  for var LP := Low(TSeatPos) to High(TSeatPos) do
  begin
    if Assigned(FAvatarActors[LP]) then
    begin
      FAvatarActors[LP].Reset;   // 표정 평상시로(홀드 애니는 아래 FAnimMgr.Clear 가 제거)
    end;
  end;
  FLastSpeechGameIndex := -1;   // 말풍선 상태 자체는 위 아바타 액터 Reset 이 이미 지움
  FResultRows := nil;
  FResultTitle := '';
  FSeonPick.Reset;       // 선 뽑기 취소(타이머·덱 정리)
  FDealing := False;     // 실제 딜 애니는 아래 FAnimMgr.Clear 가 정리
  FShuffling := False;   // 실제 셔플 애니는 아래 FAnimMgr.Clear 가 정리
  FPickAnim := nil;   // 매니저 소유 — 아래 FAnimMgr.Clear 가 해제
  FAvatarPicking := False;
  FTurnAnim := nil;   // 매니저 소유 — 아래 FAnimMgr.Clear 가 해제(표시용 Display 클론 포함)
  FChoice.FloorActive := False;
  FChoice.FlipActive := False;
  FNegotiating := False;
  if Assigned(FNegAnimTimer) then
  begin
    FNegAnimTimer.Enabled := False;
  end;

  FShakeAnim := nil;   // 흔들림 오프셋 제거(실제 애니는 아래 FAnimMgr.Clear 가 정리)
  FFoldAnim := nil;   // 매니저 소유 — 아래 FAnimMgr.Clear 가 해제(진행 중 취소 시 OnDone 미호출 = 기존 시맨틱)
  FGameOverPending := False;

  // 국진 → 쌍피 이동 상태도 판마다 초기화(안 하면 다음 판에서 이동을 건너뛰거나 표시가 남는다)
  FGukjinAnim := nil;   // 매니저 소유 — 아래 FAnimMgr.Clear 가 해제
  FGukjinMoveDone := False;
  for var LP := Low(TSeatPos) to High(TSeatPos) do
  begin
    FGukjinAsPi[LP] := False;
  end;

  // 나가리 연출 등 진행 중인 애니메이션도 판마다 초기화(잔상·중복 시작 방지)
  if Assigned(FAnimMgr) then
  begin
    FAnimMgr.Clear;
  end;

  FNagariAnim := nil;
  FNagariAnimDone := False;

  FGwangSale.Reset;
  if Assigned(FNegFlow) then
  begin
    FNegFlow.Reset;   // 협상 순서 연출 중단(타이머 정지 — 완료 콜백은 부르지 않는다)
  end;

  FNegSpotlight := -1;
  FCountdown.Stop;

  FMoneyAnim := nil;   // 매니저 소유 — 아래 FAnimMgr.Clear 가 해제
  FGameOverReady := False;

  FReplacing := False;   // 등장 연출 애니는 위 FAnimMgr.Clear 가 제거

  // 게임 중 다이얼로그(자식 컨트롤)는 판 정리 시 숨긴다
  if Assigned(FGoStopDlg) then
  begin
    FGoStopDlg.Visible := False;
  end;

  if Assigned(FShodangDlg) then
  begin
    FShodangDlg.Visible := False;
  end;

  if Assigned(FGwangDlg) then
  begin
    FGwangDlg.Visible := False;
  end;

  if Assigned(FNegDlg) then
  begin
    FNegDlg.Visible := False;
  end;

  if Assigned(FGameOverDlg) then
  begin
    FGameOverDlg.Visible := False;
  end;

  if Assigned(FSettingsDlg) then
  begin
    FSettingsDlg.Visible := False;
  end;

  if Assigned(FMatchSetupDlg) then
  begin
    FMatchSetupDlg.Visible := False;
  end;
  FSlot.Stop;   // 다이얼로그가 닫혔는데 릴 타이머만 남는 잔상 방지

  FHoverHand := -1;
  FHoverBonus := -1;
  FStockRect := TRectF.Empty;
  ClearAgents;

  FreeAndNil(FEngine);
  FreeAndNil(FGame);
  FreeAndNil(FTable4);

  // 이어하기 스냅샷(DB resume)은 여기서 건드리지 않는다 — 타이틀 복귀·새 게임 진입으로
  // 지워지면 안 되고(그게 "자꾸 풀림" 원인), 오직 판 종료 시 SaveMatchSnapshot 이
  // 저장/삭제(오링·관전)를 관리한다.
end;

procedure TGostopBoard.GenerateFeltTile;
const
  TILE = 128;
  BASE_R = 40;   // 기본 올리브-그린(군용담요 울)
  BASE_G = 66;
  BASE_B = 48;
begin
  FFeltTile := TBitmap.Create(TILE, TILE);
  var LData: TBitmapData;
  if FFeltTile.Map(TMapAccess.Write, LData) then
  begin
    try
      for var Y := 0 to TILE - 1 do
      begin
        for var X := 0 to TILE - 1 do
        begin
          var LShade := FeltNoise(X, Y) + (((X + Y) mod 4) - 2) * 5;
          var LR := EnsureRange(BASE_R + LShade, 0, 255);
          var LG := EnsureRange(BASE_G + LShade, 0, 255);
          var LB := EnsureRange(BASE_B + LShade, 0, 255);
          LData.SetPixel(X, Y, $FF000000 or (Cardinal(LR) shl 16) or (Cardinal(LG) shl 8) or Cardinal(LB));
        end;
      end;
    finally
      FFeltTile.Unmap(LData);
    end;
  end;

  // 브러시는 여기서 한 번만 구성한다 — TBrushBitmap.Bitmap 대입은 Assign(픽셀 복사)이라
  // 페인트 경로에서 매 프레임 반복하면 128×128 복사 + 텍스처 재준비 비용이 든다
  FFeltBrush := TBrush.Create(TBrushKind.Bitmap, 0);
  FFeltBrush.Bitmap.Bitmap := FFeltTile;
  FFeltBrush.Bitmap.WrapMode := TWrapMode.Tile;
end;

function TGostopBoard.SeatLabel(const APhysicalSeat: Integer): string;
begin
  // 논리 좌석(0=선) → 물리 위치의 표시 이름(나=닉네임, AI=아바타 닉네임)
  Result := SeatDisplayName(TSeatPos((Ord(FNextStartPos) + APhysicalSeat) mod 4));
end;

// 물리 위치의 선 기준 논리 좌석(0=선). 4인 역할 판정용
// 좌석 매핑 계산 본문은 Gostop.Board.Layout(TSeatMapping)으로 분리 — 보드 상태를 값으로 넘기는 위임 래퍼
function TGostopBoard.LogicalSeatOf(const APos: TSeatPos): Integer;
begin
  Result := TSeatMapping.LogicalSeatOf(FNextStartPos, APos);
end;

function TGostopBoard.PhysicalPos(const AGameIndex: Integer): TSeatPos;
begin
  Result := TSeatMapping.PhysicalPos(FPlayerCount, FRowPos, FSeatMap, FNextStartPos, AGameIndex);
end;

procedure TGostopBoard.StartSeededGame(const APlayerCount: Integer; const AiSkill: Integer; const ASeed: Cardinal);
begin
  FPendingSeedMode := True;
  FPendingSeedValue := ASeed;
  // 선(先)은 NewGame 의 시드 분기가 사람 자리로 고정한다 — 여기 AStartPos 는 그 전 단계 표시용
  NewGame(APlayerCount, AiSkill, spBottom, True);
end;

function TGostopBoard.StartScenarioGame(const APlayerCount: Integer; const AiSkill: Integer;
  const AKind: TScenarioKind): Boolean;
begin
  // 탐색은 실제 딜과 같은 조건이어야 의미가 있다 — 덱 구성·인원수·선 인덱스를 그대로 넘긴다.
  // 시드 모드의 선은 항상 사람(아래 자리)이고, 사람의 게임 인덱스도 같은 자리로 찾는다.
  var LCount := EnsureRange(APlayerCount, 2, 3);
  FPlayerCount := LCount;
  FNextStartPos := spBottom;
  var LSeon := SeonGameIndex;

  var LSeed: Cardinal;
  Result := TScenarioFinder.FindSeed(AKind, CfgDeckOptions, LCount, LSeon, LSeon,
    1, SCENARIO_MAX_TRIES, LSeed);
  if not Result then
  begin
    Exit;
  end;

  StartSeededGame(LCount, AiSkill, LSeed);
end;

procedure TGostopBoard.NewGame(const APlayerCount: Integer; const AiSkill: Integer; const AStartPos: TSeatPos; const ANewMatch: Boolean);
begin
  ClearGame;

  // 시드 고정은 StartSeededGame 이 예약해 둔 값을 이 판에서 한 번만 소비한다 —
  // 그래야 다음에 평범하게 새 판을 시작하면 자동으로 원래(보안 난수 셔플) 동작으로 돌아간다
  FSeedMode := FPendingSeedMode;
  FSeedValue := FPendingSeedValue;
  FPendingSeedMode := False;
  if FSeedMode then
  begin
    RandSeed := Integer(FSeedValue);   // 운 굴림·아바타 배정 등 전역 난수까지 재현
  end;

  FPlayerCount := EnsureRange(APlayerCount, 2, 4);
  FAiSkill := AiSkill;
  FNextStartPos := AStartPos;
  FAwaitingGoStop := False;
  FShodang.Active := False;   // 쇼당 상태 초기화(매 게임)
  FShodang.Pending := False;

  // 새 매치면 시드머니·전적·판돈 배수 리셋
  if ANewMatch then
  begin
    FLedger.Stakes := 1;
    for var LP := spTop to spRight do
    begin
      FLedger.Money[LP] := FConfig.SeedMoney;
      FLedger.Wins[LP] := 0;
      FLedger.Losses[LP] := 0;
      FLedger.GaveUpLast[LP] := False;   // 연사 추적 초기화
    end;
  end;

  // 아바타 배정은 대전 설정 다이얼로그가 담당 — 미배정(직접 호출 등)일 때만 폴백 랜덤
  if FSeatAvatar[spBottom] < 0 then
  begin
    AssignAvatars;
  end;

  // 판별 운 굴림(캐릭터 운 스탯 기반, 새 판마다) — 딜 보정과 패널 표시에 사용
  RollSeatLuck;

  // 새 매치는 '밤일낮장'으로 선을 뽑는다. '다음게임'(이어가기)은 승자가 선이므로 바로 진행.
  if ANewMatch then
  begin
    {$IFDEF SIMULATOR}
    if FReplayActive then
    begin
      // 재생: 선뽑기 연출 스킵 — 선은 기록 첫 수의 주체로 SetupAgentsAndEngine에서 고정한다
      ProceedAfterSeon;
      Exit;
    end;
    {$ENDIF}
    if FSeedMode then
    begin
      // 시드 고정: 선뽑기 연출을 건너뛰고 선을 사람(아래 자리)으로 고정한다 —
      // 선이 흔들리면 딜 순서가 달라져 같은 시드라도 다른 판이 된다
      FNextStartPos := spBottom;
      ProceedAfterSeon;
      Exit;
    end;

    // 선 뽑기 시작 — 흐름·타이머는 TSeonPick 소유. 확정 시 OnFinish(생성자 배선)가
    // FNextStartPos 설정 + ProceedAfterSeon 을 이어간다
    FSeonPick.Start(SeonActivePositions, FSpectator);
  end
  else
  begin
    ProceedAfterSeon;
  end;
end;

// 말번(마지막 차례) 물리 위치: 이번 판 선(FNextStartPos) 바로 앞(반시계 역방향) 좌석 = 한 바�퀴 돌아
// 선에게 넘어가기 직전 마지막으로 도는 사람. 인원수별 활성 좌석 순환(반시계: 위→왼쪽→아래→오른쪽,
// 2인은 왼쪽 자리를 건너뜀)에서 선의 바로 이전 자리를 찾는다.
// 주의: PhysicalPos(FPlayerCount - 1)로 계산하던 이전 방식은 2/3인에서 PhysicalPos가 매치 시작 시
// 고정된 FRowPos(=항상 사람이 마지막 행)만 참조해, 실제 이번 판 선이 누구든 상관없이 항상 사람
// 좌석을 말번으로 잘못 골랐다(맞고에서 사람이 선이어도 기리 화면에 사람이 뽑히던 버그).
function TGostopBoard.MalbeonPos: TSeatPos;
begin
  Result := TSeatMapping.MalbeonPos(FPlayerCount, FNextStartPos);
end;

// 기리: 딜 직전 말번에게 덱 커팅 권리. 기리 자체는 매번 실행되고(카드 장수가 너무 적을 때만 예외),
// 말번이 사람이든 AI든 화면에 부채꼴로 펼쳐 보여준다. 사람은 직접 클릭해서 컷/퉁을 고르고,
// AI(또는 관전)는 잠시 보여준 뒤 자동으로 결정한다(그 결정 확률은 GiriAiTimerTick 참조 — 컷 60%/퉁 40%).
// 기리(딜 전 말번 커팅) 시작 — 흐름·타이머는 TGiriRite 컨트롤러가 소유. 여기서는 말번이 자동
// (AI/관전)인지 판단해 넘기고, 덱 소유권과 진행 콜백(덱 해제 책임 포함)을 위임한다.
procedure TGostopBoard.RequestGiri(const ADeck: TDeck; const AProceed: TProc<TDeck>);
begin
  FGiriRite.Start(ADeck, FSpectator or (MalbeonPos <> spBottom), AProceed);
end;

// 기리/보너스 뽑기 다이얼로그 공통 지오메트리. 기리(딜 전 전체 덱 커팅)가 항상 최대 장수 케이스이므로
// 그 기준으로 카드 크기·부채각·패널 폭을 고정해 두고, 장수가 적은 보너스 뽑기도 그대로 재사용한다.
// 그러면 장수가 적을 때 카드가 커지거나 배치가 흔들리지 않고, 남는 공간만 좌우로 비워진 채 가운데 정렬된다.
// 부채꼴 오버레이(기리·보너스뽑기) 공용 레이아웃 — 덱 옵션의 참조 장수를 뽑아 TFanPickerRender 에 위임.
// 실제 수치 계산·패널 폭은 Gostop.Board.Render.FanPicker 가 소유한다.
function TGostopBoard.FanGeometry: TFanGeometry;
begin
  var LRefCount := 48;
  var LOpt := CfgDeckOptions;
  if LOpt.IncludeBonus then
  begin
    LRefCount := LRefCount + LOpt.BonusCount;
  end;

  Result := TFanPickerRender.Geometry(CardSize, Width, LRefCount);
end;

// 기리 화면: 말번(커팅 권리자) 아바타 + 셔플된 뒷패 부채꼴. 카드 클릭=그 위치 컷, 퉁=그대로.
// 렌더 본문은 Gostop.Board.Render.FanPicker(TFanPickerRender.Draw)로 분리됨 — 여기서는 애니 상태를 모델로 뽑아
// 넘기고, 카드 클릭 판정 rect(FGiriRects)와 퉁 버튼 rect(FBtnTung)를 돌려받는다.
procedure TGostopBoard.DrawGiri;
begin
  if FGiriRite.Deck = nil then
  begin
    Exit;
  end;

  var LGeom := FanGeometry;
  var LHoverRaise := LGeom.CardH * 0.22;   // 호버 시 위로 솟는 양(패널 높이 계산용)
  var LBtnH := 46.0;                        // 퉁 버튼 높이
  var LPanelH := LGeom.TopPad + LHoverRaise + LGeom.CardH + LGeom.ArcDrop + 20 + LBtnH + 20;
  var LPanel := DrawStdDialog('기리', LGeom.PanelW, LPanelH);

  var LMalbeon := MalbeonPos;
  var LModel := Default(TFanPickerModel);
  LModel.IsGiri := True;
  LModel.AvatarBmp := NormalAvatarBitmap(FSeatAvatar[LMalbeon]);
  LModel.AvatarName := SeatDisplayName(LMalbeon);
  LModel.CardCount := FGiriRite.Deck.Count;
  LModel.HoverIndex := FGiriRite.HoverIndex;
  LModel.Closing := FGiriRite.Closing;
  LModel.CloseT := FGiriRite.CloseT;
  LModel.Splitting := FGiriRite.Splitting;
  LModel.SplitT := FGiriRite.SplitT;
  LModel.PendingCut := FGiriRite.PendingCut;
  LModel.ClosePt := FGiriRite.ClosePt;

  TFanPickerRender.Draw(Canvas, FImages, FBackColor, LPanel, LGeom, LModel, FGiriRects, FBtnTung);

  EndStdDialog;
end;

// 선(FNextStartPos)이 정해진 뒤 실제 딜·플레이로 진입한다.
procedure TGostopBoard.ProceedAfterSeon;
begin
  if FPlayerCount = 4 then
  begin
    StartNegotiation;
  end
  else
  begin
    // 2/3인: 셔플 후 기리(말번 커팅) → 딜 → 플레이 (보너스패 3장 포함, 정통 51장)
    var LDeck := TDeck.Create(CfgDeckOptions);
    var LProceed: TProc<TDeck> :=
      procedure(ADeck: TDeck)
      var
        LConfig: TDealConfig;        // 클로저(딜 완료 콜백)가 캡처하므로 var 블록 선언(인라인 캡처 금지)
        LOrder: TArray<TSeatPos>;    // 실제 배분 순서(선 다음 자리부터)의 물리 위치 — 딜 애니가 그대로 재현
      begin
        LConfig := TDealConfig.ForPlayers(FPlayerCount);

        // 선은 마지막에 받는다 — 딜은 선 다음 자리부터 시작
        var LSeon := SeonGameIndex;
        SetLength(LOrder, FPlayerCount);
        for var I := 0 to FPlayerCount - 1 do
        begin
          LOrder[I] := PhysicalPos((LSeon + 1 + I) mod FPlayerCount);
        end;

        var LTable := TDealer.Deal(ADeck, LConfig, LSeon);
        try
          FSeatMap := nil;   // 2/3인은 좌석맵 미사용
          var LNames: TArray<string>;
          SetLength(LNames, FPlayerCount);
          FGame := TGameState.Create(LNames);
          TGameSetup.Load(FGame, LTable);
        finally
          LTable.Free;
        end;

        ADeck.Free;   // 기리(또는 재생 주입)가 넘긴 덱 — 해제 책임도 함께 넘어온다

        for var I := 0 to FPlayerCount - 1 do
        begin
          FGame.Player(I).Name := SeatDisplayName(PhysicalPos(I));
        end;

        // 딜 전에 바닥이 잠시 뒤섞이는 연출을 먼저 보여준 뒤 실제 딜 애니메이션 시작
        BeginShuffleEffect(
          procedure
          begin
            BeginDealAnimation(FGame.Floor.ToArray, LConfig, LOrder,
              procedure
              begin
                StartPlay;
              end);
          end);
      end;

    {$IFDEF SIMULATOR}
    if FReplayActive then
    begin
      // 재생: 셔플·기리 없이 기록된 덱 순서를 그대로 주입해 딜을 정확히 재현한다
      SimInjectDeck(LDeck);
      LProceed(LDeck);
      Exit;
    end;
    {$ENDIF}

    if FSeedMode then
    begin
      // 시드 고정: 기리(커팅)를 건너뛴다 — 커팅이 끼면 시드만으로 덱 순서가 정해지지 않는다
      LDeck.Shuffle(FSeedValue);
      LProceed(LDeck);
      Exit;
    end;

    LDeck.ShuffleSecure;
    RequestGiri(LDeck, LProceed);
  end;
end;

// 선 뽑기에 참여하는 물리 위치 목록(사람은 항상 아래=spBottom) — 턴 진행 사이클과 동일
function TGostopBoard.SeonActivePositions: TArray<TSeatPos>;
begin
  Result := TSeatMapping.TurnCycle(FPlayerCount);
end;

// 선(FNextStartPos)에 해당하는 딜 좌석 인덱스. FGame 없이도 계산 가능해 딜 직전에 쓸 수 있다.
// 4인은 딜 인덱스가 선 기준 논리 좌석이라 선이 항상 0(협상 전이라 FSeatMap도 아직 없다).
function TGostopBoard.SeonGameIndex: Integer;
begin
  Result := 0;
  if FPlayerCount >= 4 then
  begin
    Exit;
  end;

  for var I := 0 to FPlayerCount - 1 do
  begin
    if PhysicalPos(I) = FNextStartPos then
    begin
      Result := I;
      Break;
    end;
  end;
end;

function TGostopBoard.SeonPosLabel(const APos: TSeatPos): string;
begin
  Result := SeatDisplayName(APos);
end;

procedure TGostopBoard.DrawSeonPick;
begin
  // 자리 영역(포커테이블식) — 선 확정 자리는 강조
  for var LP := spTop to spRight do
  begin
    DrawRegion(SeatRegion(LP), FSeonPick.Winner = Ord(LP));
  end;

  // 게임 시작 최초 화면부터 아바타·정보 패널 표시
  DrawPanels;

  // 타이틀·안내는 다른 팝업들과 같은 다이얼로그 스타일(나무 결 패널+팝인)로 — 딤은 지금까지
  // 그린 것(자리 영역·패널)에만 적용되고, 이후 그리는 자리 카드는 딤 위에 밝게 얹힌다.
  // 동점 안내가 있으면 패널을 키워 한 줄 더 표시(같은 월 → 종류 우선 / 진짜 동점 → 재추첨)
  var LNotice := FSeonPick.Notice;
  var LDlgH := 130.0;
  if LNotice <> '' then
  begin
    LDlgH := 162.0;
  end;

  var LPanel := DrawStdDialog('', Max(Width * 0.34, 460.0), LDlgH);
  DrawLabel(RectF(LPanel.Left, LPanel.Top + 14, LPanel.Right, LPanel.Top + 46), '선(先) 뽑기 · 밤일낮장', TAlphaColors.White, 24);
  var LSub := '';
  if FSeonPick.IsDay then
  begin
    LSub := '낮 — 가장 큰 월이 선';
  end
  else
  begin
    LSub := '밤 — 가장 작은 월이 선';
  end;

  DrawLabel(RectF(LPanel.Left, LPanel.Top + 48, LPanel.Right, LPanel.Top + 74), LSub, $FFFFE08A, 15);

  // 확정 시 패널 안에 선 발표
  if FSeonPick.Winner >= 0 then
  begin
    DrawLabel(RectF(LPanel.Left, LPanel.Top + 82, LPanel.Right, LPanel.Top + 116),
      Format('▶ %s 선(先) ◀', [SeonPosLabel(TSeatPos(FSeonPick.Winner))]), $FFFFD54A, 20);
  end;

  // 동점 처리 안내(종류 우선으로 가림 / 진짜 동점이라 재추첨)
  if LNotice <> '' then
  begin
    DrawLabel(RectF(LPanel.Left + 12, LPanel.Bottom - 34, LPanel.Right - 12, LPanel.Bottom - 8), LNotice, $FFFFF176, 14);
  end;

  EndStdDialog;

  var CS := CardSize;
  for var LPos in SeonActivePositions do
  begin
    var LR := SeatRegion(LPos);
    var LCX := (LR.Left + LR.Right) / 2;
    var LCY := (LR.Top + LR.Bottom) / 2;
    var LRect := RectF(LCX - CS.Width / 2, LCY - CS.Height / 2, LCX + CS.Width / 2, LCY + CS.Height / 2);
    FSeonRect[LPos] := LRect;

    // 선 확정 강조 테두리
    if FSeonPick.Winner = Ord(LPos) then
    begin
      Canvas.StrokeRound(RectF(LRect.Left - 5, LRect.Top - 5, LRect.Right + 5, LRect.Bottom + 5), 7, $FFFFD54A, 4);
    end;

    if FSeonPick.Revealed[LPos] then
    begin
      DrawCardRotated(LCX, LCY, CS.Width, CS.Height, 0, FSeonPick.Card[LPos].AssetId, False);
    end
    else
    begin
      DrawCardRotated(LCX, LCY, CS.Width, CS.Height, 0, '', True);
    end;

    // 자리명(+ 공개 시 월)
    var LText := SeonPosLabel(LPos);
    if FSeonPick.Revealed[LPos] then
    begin
      LText := LText + Format('  %d월', [FSeonPick.Card[LPos].Month]);
    end;

    DrawLabel(RectF(LCX - 90, LCY + CS.Height / 2 + 4, LCX + 90, LCY + CS.Height / 2 + 28), LText, TAlphaColors.White, 15);

    // 선 라벨
    if FSeonPick.Winner = Ord(LPos) then
    begin
      DrawLabel(RectF(LCX - 60, LCY - CS.Height / 2 - 28, LCX + 60, LCY - CS.Height / 2 - 4), '선(先)', $FFFFD54A, 19);
    end;

    // 사람 클릭 유도(관전 모드엔 없음)
    if (LPos = spBottom) and (not FSpectator) and FSeonPick.HasCard[LPos] and (not FSeonPick.Revealed[LPos]) and (FSeonPick.Winner < 0) then
    begin
      DrawLabel(RectF(LCX - 90, LCY - CS.Height / 2 - 26, LCX + 90, LCY - CS.Height / 2 - 2), '클릭!', $FFFFF176, 17);
    end;
  end;
end;

// 딜 애니메이션 시작 전, 바닥에 뒷면 카드가 랜덤 배치로 깜빡이며 반복돼 "섞는" 연출을 준다.
// 실제 진행·렌더는 TShuffleAnimation(매니저)이 맡고, 여기서는 단계 플래그·상태문구·시작음만 세운다.
procedure TGostopBoard.BeginShuffleEffect(const AOnDone: TProc);
var
  LOnDone: TProc;   // 클로저가 캡처하므로 var 블록에 둔다
begin
  LOnDone := AOnDone;
  FShuffling := True;
  FStatus := '패를 섞는 중...';
  TGostopAudio.Instance.Play('card_deal');

  var LAnim := TShuffleAnimation.Create;
  LAnim.OnDone :=
    procedure
    begin
      FShuffling := False;
      if Assigned(LOnDone) then
      begin
        LOnDone();   // 실제 딜 애니메이션 시작
      end;
    end;

  FAnimMgr.Add(LAnim);
  Repaint;
end;

// 뒷패 위치 — 공동영역 오른쪽·세로 중앙(라이브 보드의 뒷패 자리와 정확히 이어지도록 DrawCenter와 동일 기준)
function TGostopBoard.DealDeckPoint: TPointF;
begin
  var LCommon := CommonAreaRect;
  Result := PointF(LCommon.Right - 12 - CardSize.Width / 2, (LCommon.Top + LCommon.Bottom) / 2);
end;

procedure TGostopBoard.BeginDealAnimation(const AFloor: TArray<THwatuCard>; const AConfig: TDealConfig; const AOrder: TArray<TSeatPos>;
  const AOnDone: TProc);
var
  LFlies: TList<TDealFly>;
  LFliesArr: TArray<TDealFly>;
  LOnDone: TProc;   // 클로저가 캡처하므로 var 블록에 둔다

  // 자리 APos에 떨어지는 손패 한 장의 착지 정보 — 아바타 카드로 빨려들어가듯 날아감
  function HandFly(const APos: TSeatPos): TDealFly;
  begin
    Result := Default(TDealFly);
    Result.IsFloor := False;
    Result.Pos := APos;

    // 딜 애니메이션은 모든 자리 동일 크기(관전 모드엔 사람이 없으므로 하단만 크게 줄 이유가 없다).
    Result.Scale := 0.45;

    // 어느 자리든 아바타 얼굴 '아래' 공간에 단정한 더미로 쌓이도록 통일한다. 카드는 착지점을
    // 중심으로 그려지므로, 카드 높이의 절반만큼 더 내려 카드 상단이 얼굴 아래에 오게 한다
    // (예전엔 중심을 아바타 바닥 근처에 둬 큰 카드가 얼굴 위로 겹쳤다 — 특히 P1·P4).
    var LAvatar := SeatAvatarRect(APos);
    var LCardHalfH := CardSize.Height * Result.Scale / 2;

    // P1(위)·P2(좌)는 패널이 상단 정렬이라 더미가 얼굴 바로 아래(높은 위치)에 놓인다 —
    // 하단 정렬인 P3(아래)·P4(우)처럼 플레이 영역 쪽으로 한 카드 높이만큼 더 내려 위치를 맞춘다.
    var LExtraDown := 0.0;
    if (APos = spTop) or (APos = spLeft) then
    begin
      LExtraDown := CardSize.Height * Result.Scale * 0.5;
    end;

    var LJitterX := (Random - 0.5) * LAvatar.Width * 0.32;
    var LJitterY := Random * 8.0;   // 아래쪽으로만 흐트러뜨려 얼굴 침범 방지
    Result.Target := PointF((LAvatar.Left + LAvatar.Right) / 2 + LJitterX,
      LAvatar.Bottom + 4 + LCardHalfH + LExtraDown + LJitterY);

    Result.Angle := (Random - 0.5) * 36;   // -18~+18도, 자리 무관 흐트러진 각도
  end;

  // 바닥 AIndex번째 카드의 착지 정보 — 착지 후 실제 배치(FloorLayout)와 동일한 위치·크기로.
  function FloorFly(const ACard: THwatuCard; const AIndex: Integer): TDealFly;
  begin
    Result := Default(TDealFly);
    Result.IsFloor := True;
    // 4인 맞고 정통 룰: 바닥패는 1장만 공개하고 나머지는 뒷면으로 둔다(광팔기 보장 목적).
    // 2/3인은 기존대로 전부 공개.
    Result.Reveal := (FPlayerCount <> 4) or (AIndex = 0);
    Result.Card := ACard;
    Result.Angle := 0;

    // 착지점을 실제 바닥 배치(FloorLayout)와 정확히 일치시킨다. 예전엔 CenterRegion 기반 임시
    // 그리드라 딜 중 바닥패가 공동영역 '위'로 벗어났다가 착지 후 아래로 튀어 내려오는 버그가 있었다.
    // 4인 협상 전 딜은 아직 FGame이 없고 바닥이 FTable4에 있으므로 그쪽을 쓴다(FGame 직접 참조 시 nil AV).
    var LFloorList: TList<THwatuCard> := nil;
    if Assigned(FGame) then
    begin
      LFloorList := FGame.Floor;
    end
    else
    if Assigned(FTable4) then
    begin
      LFloorList := FTable4.Floor;
    end;

    var LRects: TArray<TRectF> := nil;
    if Assigned(LFloorList) then
    begin
      LRects := FloorLayout(LFloorList);
    end;

    if (AIndex >= 0) and (AIndex <= High(LRects)) then
    begin
      var LR := LRects[AIndex];
      Result.Scale := LR.Width / CardSize.Width;
      Result.Target := PointF((LR.Left + LR.Right) / 2, (LR.Top + LR.Bottom) / 2);
    end
    else
    begin
      Result.Scale := 0.7;
      var LC := CommonAreaRect;
      Result.Target := PointF((LC.Left + LC.Right) / 2, (LC.Top + LC.Bottom) / 2);
    end;
  end;

begin
  // 첫 판 첫 프레임에 카드 PNG 디코드(~50장)가 몰려 생기는 히치 방지 — 딜 연출 시작 전에 전 카드 선로드.
  // 이미 로드된 카드는 딕셔너리 히트라 재호출 비용이 없다
  FImages.Preload(THwatuCatalog.Standard);
  FImages.Preload(THwatuCatalog.Bonus);

  LOnDone := AOnDone;
  LFlies := TList<TDealFly>.Create;
  try
    // 실제 분배(TDealer.Deal)와 같은 순서·리듬으로 날린다: 바닥 묶음 → 자리별 손패 묶음 ×2.
    // AOrder 는 선 다음 자리부터의 물리 위치 순서라, 화면에서도 선이 마지막에 받는다.
    //
    // 한 번에 나가는 단위를 '묶음'으로 표시한다 — 실물 화투는 한 장씩 돌리지 않는다.
    // 바닥 3장이 한 묶음, 한 자리에 주는 4장(둘째 바퀴 3장)이 한 묶음이다. 애니메이션은 이 번호로
    // 같은 묶음을 거의 동시에 날리고, 다음 묶음은 앞 묶음이 착지한 뒤에 내보낸다.
    var LFloorIdx := 0;
    var LGroup := 0;
    for var LStep in AConfig.Schedule do
    begin
      case LStep.Kind of
        dskFloor:
          begin
            var LInGroup := 0;
            for var K := 1 to LStep.Count do
            begin
              if LFloorIdx > High(AFloor) then
              begin
                Break;
              end;

              var LFly := FloorFly(AFloor[LFloorIdx], LFloorIdx);
              LFly.Group := LGroup;
              LFly.IndexInGroup := LInGroup;
              LFlies.Add(LFly);
              Inc(LInGroup);
              Inc(LFloorIdx);
            end;

            Inc(LGroup);   // 바닥 묶음 전체가 한 번에 깔린다
          end;
        dskHand:
          begin
            for var LP in AOrder do
            begin
              for var K := 1 to LStep.Count do
              begin
                var LFly := HandFly(LP);
                LFly.Group := LGroup;
                LFly.IndexInGroup := K - 1;
                LFlies.Add(LFly);
              end;

              Inc(LGroup);   // 자리마다 자기 묶음을 통째로 받는다
            end;
          end;
      end;
    end;

    LFliesArr := LFlies.ToArray;
  finally
    LFlies.Free;
  end;

  FDealing := True;
  FStatus := '패를 나누는 중...';
  TGostopAudio.Instance.Play('card_deal');

  var LAnim := TDealAnimation.Create(LFliesArr);
  LAnim.OnDone :=
    procedure
    begin
      FDealing := False;
      if Assigned(LOnDone) then
      begin
        LOnDone();   // 플레이 시작/협상 진행
      end;
    end;

  FAnimMgr.Add(LAnim);
  Repaint;
end;

// 보너스 뽑기: 펼쳐진 뒷패에서 AStockIndex 카드를 집어 현재 차례 자리로 날리는 애니 시작
procedure TGostopBoard.StartBonusPick(const AStockIndex: Integer);
const
  BONUS_PICK_MS = 267.0;   // 다른 카드 애니(놓기 240ms·먹기 260ms)와 비슷한 체감 속도
begin
  if (FGame = nil) or (FGame.Phase <> gpAwaitingBonusDraw) or Assigned(FPickAnim) then
  begin
    Exit;
  end;

  if (AStockIndex < 0) or (AStockIndex >= FGame.Stock.Count) then
  begin
    Exit;
  end;

  FHoverBonus := -1;
  FPickIndex := AStockIndex;

  // 출발점: 펼쳐진 카드 rect(직전 Paint에서 기록) — 없으면 중앙 뒷패 위치
  if AStockIndex < FBonusRects.Count then
  begin
    var LR := FBonusRects[AStockIndex];
    FPickFrom := PointF((LR.Left + LR.Right) / 2, (LR.Top + LR.Bottom) / 2);
  end
  else
  begin
    FPickFrom := DealDeckPoint;
  end;

  // 도착점: 현재 차례 자리의 카드 공간(사람이면 손패 줄)
  var LPos := PhysicalPos(FGame.Current);
  var LArea := SeatCardArea(LPos);
  if LPos = spBottom then
  begin
    FPickTo := PointF((LArea.Left + LArea.Right) / 2, LArea.Bottom - CardSize.Height / 2 - 8);
  end
  else
  begin
    FPickTo := PointF((LArea.Left + LArea.Right) / 2, (LArea.Top + LArea.Bottom) / 2);
  end;

  FPickAnim := TProgressAnimation.Create(BONUS_PICK_MS);
  FPickAnim.OnDone :=
    procedure
    begin
      FPickAnim := nil;
      if FEngine = nil then
      begin
        Exit;
      end;

      FEngine.ResolveBonusDraw(FPickIndex);
      TGostopAudio.Instance.Play('card_capture');
      AfterAction;   // 보너스를 집었으면 대기 유지 → 사람은 재선택, AI는 타이머로 재선택
    end;
  TGostopAudio.Instance.Play('card_flip');
  FAnimMgr.Add(FPickAnim);
  Repaint;
end;

// 보너스 뽑기 오버레이: 현재 차례 플레이어 아바타 + 남은 뒷패 부채꼴(클릭 선택). 집은 카드는 자리로
// 비행한다(비행 목적지=SeatCardArea 는 패널 밖이라 여전히 보드가 좌표를 계산해 모델로 넘긴다).
// 렌더 본문은 Gostop.Board.Render.FanPicker(TFanPickerRender.Draw)로 분리됨(기리와 동일 레이아웃 공유).
procedure TGostopBoard.DrawBonusDraw;
begin
  FBonusRects.Clear;
  var LCount := FGame.Stock.Count;
  if LCount = 0 then
  begin
    Exit;
  end;

  var LGeom := FanGeometry;
  var LHoverRaise := LGeom.CardH * 0.22;   // 호버 시 위로 솟는 양(패널 높이 계산용)
  var LPanelH := LGeom.TopPad + LHoverRaise + LGeom.CardH + LGeom.ArcDrop + 24;
  var LPanel := DrawStdDialog('패선택', LGeom.PanelW, LPanelH);

  var LCurPos := PhysicalPos(FGame.Current);
  var LModel := Default(TFanPickerModel);
  LModel.IsGiri := False;
  LModel.AvatarBmp := NormalAvatarBitmap(FSeatAvatar[LCurPos]);
  LModel.AvatarName := SeatDisplayName(LCurPos);
  LModel.CardCount := LCount;
  LModel.HoverIndex := FHoverBonus;
  LModel.Flying := Assigned(FPickAnim);
  LModel.FlyT := 0;
  if Assigned(FPickAnim) then
  begin
    LModel.FlyT := FPickAnim.Progress;
  end;

  LModel.FlyIndex := FPickIndex;
  LModel.FlyFrom := FPickFrom;
  LModel.FlyTo := FPickTo;

  var LTung: TRectF;   // 보너스에는 퉁 버튼이 없어 사용하지 않음
  TFanPickerRender.Draw(Canvas, FImages, FBackColor, LPanel, LGeom, LModel, FBonusRects, LTung);

  EndStdDialog;
end;

procedure TGostopBoard.StartNegotiation;
begin
  // 4인: 셔플 후 기리(말번 커팅) → 딜 → 협상
  var LDeck := TDeck.Create(CfgDeckOptions);
  LDeck.ShuffleSecure;
  RequestGiri(LDeck,
    procedure(ADeck: TDeck)
    begin
      // 4인은 딜 인덱스가 선 기준 논리 좌석이라 선이 0 — 첫 카드는 그 다음(P2)이 받는다
      FTable4 := TDealer.Deal(ADeck, TDealConfig.ForPlayers(4), 0);
      ADeck.Free;   // 기리가 넘긴 덱 — 해제 책임도 함께 넘어온다
      StartNegotiationDeal;
    end);
end;

// 딜 완료 후 협상 애니·진행(기리 콜백에서 호출)
procedure TGostopBoard.StartNegotiationDeal;
var
  LOrder: TArray<TSeatPos>;   // 셔플 연출 콜백(클로저)이 캡처하므로 var 블록 선언
begin
  // 딜 애니메이션(4자리 각 7장 + 바닥) 후 협상 진행
  // 배분 순서는 선 다음 논리 좌석(P2)부터 — 논리 좌석 → 물리 위치는 선 기준 반시계 배치
  SetLength(LOrder, 4);
  for var I := 0 to 3 do
  begin
    LOrder[I] := TSeatPos((Ord(FNextStartPos) + 1 + I) mod 4);
  end;

  // 딜 전에 바닥이 잠시 뒤섞이는 연출을 먼저 보여준 뒤 실제 딜 애니메이션 시작
  BeginShuffleEffect(
    procedure
    begin
      BeginDealAnimation(FTable4.Floor.ToArray, TDealConfig.ForPlayers(4), LOrder,
        procedure
        begin
          TGostopAudio.Instance.Play('sfx_negotiate');

          // 선 기준 사람의 논리 좌석(아래 자리 = 물리 spBottom)
          FHumanLogical := (Ord(spBottom) - Ord(FNextStartPos) + 4) mod 4;

          // 참가·포기를 2등 → 3등 → 말번 순으로 한 자리씩 보여준다. 순서·타이밍·대사는 컨트롤러가
          // 갖고, 판단(사람인가·연사인가·AI는 죽는가)은 아래 INegotiationHost 구현이 답한다.
          // 결정이 다 끝나면 NegDone 이 기존 ResolveNegotiation 을 그대로 잇는다.
          FNegotiating := True;   // 이 단계 렌더(4자리 영역 + 패널 + 스포트라이트)를 켠다
          FNegIsSell := False;
          FNegFlow.Start;
        end);
    end);
end;

// 사람이 참가·포기를 고르는 다이얼로그로 진입한다(4인 협상, 사람이 P2 또는 P3일 때만).
procedure TGostopBoard.BeginNegotiationPrompt;
begin
  FNegIsSell := False;
  FNegotiating := True;

  ShowNegotiationDialog;
  if Assigned(FOnStateChanged) then
  begin
    FOnStateChanged(Self);
  end;
end;

// 참가/포기 다이얼로그를 내 손패(정렬 + 팔 수 있는 패 들어올림)와 함께 띄운다(최초 1회 생성).
// 결과는 NegotiationDecide 콜백으로 돌아온다. 숨김은 ResolveNegotiation·ClearGame 에서 처리한다.
procedure TGostopBoard.ShowNegotiationDialog;
begin
  if FNegDlg = nil then
  begin
    FNegDlg := TNegotiationDialog.Create(Self);   // Owner=보드(자동 해제)
    FNegDlg.Parent := Self;                        // Parent 먼저 지정
    FNegDlg.Align := TAlignLayout.Contents;        // 보드 전체를 덮는 모달 오버레이
  end;

  var LHandAssets: TArray<string> := nil;
  var LRaiseIds: TArray<string> := nil;
  if (FTable4 <> nil) and (FTable4.PlayerCount = 4) then
  begin
    var LHand := FTable4.Hand(FHumanLogical);
    for var LIdx in SortedIndices(LHand) do
    begin
      LHandAssets := LHandAssets + [LHand[LIdx].AssetId];
    end;

    for var LSaleCard in TFourPlayer.SaleCards(LHand, CfgScore) do
    begin
      LRaiseIds := LRaiseIds + [LSaleCard.AssetId];
    end;
  end;

  var LCS := CardSize;
  FNegDlg.Present(LHandAssets, LRaiseIds, LCS.Width, LCS.Height, FImages,
    procedure(AJoin: Boolean)
    begin
      NegotiationDecide(AJoin);
    end);
end;

// 사람의 참가(AJoin=True)/포기 결정 → 좌석 참가 판정 후 협상 해결. (기존 MouseDownNegotiation 의 참가/포기
// 분기를 그대로 옮긴 것. 광팔기(FNegIsSell) 결정은 MouseDownNegotiation 에 남는다.)
// 사람이 참가·포기를 골랐다. 이후 자리들의 결정·연출은 컨트롤러가 이어서 진행한다
// (예전엔 여기서 남은 자리 결정까지 직접 계산해 곧바로 확정했다).
procedure TGostopBoard.NegotiationDecide(const AJoin: Boolean);
begin
  if Assigned(FNegDlg) then
  begin
    FNegDlg.Visible := False;   // 결정했으니 다이얼로그를 내리고 순서 연출을 계속 보여준다
  end;

  FNegFlow.HumanDecided(AJoin);
end;

{$REGION 'INegotiationHost'}
function TGostopBoard.NegIsHumanSeat(const ALogical: Integer): Boolean;
begin
  Result := IsHumanSeat(ALogical);
end;

// 연사: 직전 판에 포기한 자리는 이번 판에 포기할 수 없다(사람·AI 공통 규칙이지만, AI 쪽 판단은
// TFourPlayer.AiGiveUp 이 이미 연사를 반영하므로 여기서 강제되는 건 사실상 사람 자리다).
function TGostopBoard.NegIsForcedJoin(const ALogical: Integer): Boolean;
begin
  Result := IsHumanSeat(ALogical) and FLedger.GaveUpLast[SeatPosOfLogical(ALogical)];
end;

function TGostopBoard.NegAiGivesUp(const ALogical: Integer): Boolean;
begin
  Result := AiGiveUp(ALogical);
end;

// 말번이 팔 광이 있는가(0원 판매 방지 — 없으면 그냥 빠진다)
function TGostopBoard.NegMalbeonHasGwang: Boolean;
begin
  Result := (FTable4 <> nil) and (TFourPlayer.GwangCount(FTable4.Hand(3), CfgScore) > 0);
end;

procedure TGostopBoard.NegSpotlight(const ALogical: Integer);
begin
  FNegSpotlight := ALogical;
end;

// 협상 대사는 잡담이 아니라 "지금 무슨 일이 일어나는지"를 알리는 게임 정보다 — 그래서 말풍선
// 옵션(FConfig.Speech)으로 가려지는 ForceSpeech 대신 액터를 직접 호출한다.
procedure TGostopBoard.NegSpeak(const ALogical: Integer; const AKind: TNegBeatKind; const AText: string);
begin
  if AText = '' then
  begin
    Exit;
  end;

  FAvatarActors[SeatPosOfLogical(ALogical)].ShowSpeech(AText, 2.4);
end;

procedure TGostopBoard.NegAskHuman(const ALogical: Integer);
begin
  BeginNegotiationPrompt;
end;

procedure TGostopBoard.NegDone(const AP2Give, AP3Give, AP4Sell: Boolean);
begin
  ResolveNegotiation(AP2Give, AP3Give, AP4Sell);
end;

procedure TGostopBoard.NegRepaint;
begin
  Repaint;
end;
{$ENDREGION}

// 논리 좌석(0=선, 1=P2, 2=P3, 3=P4) → 물리 좌석. 선 기준 반시계로 배정된다.
function TGostopBoard.SeatPosOfLogical(const ALogical: Integer): TSeatPos;
begin
  Result := TSeatPos((Ord(FNextStartPos) + ALogical) mod 4);
end;

// 해당 논리 좌석이 사람 자리인지(관전 모드면 전원 AI이므로 항상 False).
function TGostopBoard.IsHumanSeat(const ALogical: Integer): Boolean;
begin
  Result := (not FSpectator) and (FHumanLogical = ALogical);
end;

// 4인 협상에서 AI(P2/P3)가 포기할지 — 판단 본문은 TFourPlayer.AiGiveUp(엔진 순수 판단, 임계값·노이즈
// 상수 포함)로 이관. 여기서는 보드 상태(좌석 난이도·연사)를 값으로 넘긴다. 벤치마크에서도 재사용 가능.
function TGostopBoard.AiGiveUp(const ALogicalSeat: Integer): Boolean;
begin
  var LPos := SeatPosOfLogical(ALogicalSeat);
  Result := TFourPlayer.AiGiveUp(FTable4, ALogicalSeat, FSeatSkill[LPos], FLedger.GaveUpLast[LPos]);
end;

procedure TGostopBoard.ResolveNegotiation(const AP2Give, AP3Give, AP4Sell: Boolean);
begin
  FNegotiating := False;
  FNegAnimTimer.Enabled := False;   // 광 패 흔들림 정지
  if Assigned(FNegDlg) then
  begin
    FNegDlg.Visible := False;   // 참가/포기 다이얼로그 숨김
  end;

  // 연사: 이번 판에 포기한 자리를 기록한다(다음 판 강제참가 판정). 사람·AI 구분 없이 전 좌석.
  // 선(0)과 말번(3)은 포기 개념이 없으므로 항상 False로 덮여 연사 상태가 풀린다.
  for var L := 0 to 3 do
  begin
    FLedger.GaveUpLast[SeatPosOfLogical(L)] := ((L = 1) and AP2Give) or ((L = 2) and AP3Give);
  end;

  var LRound := TFourPlayer.Resolve(FTable4, AP2Give, AP3Give, AP4Sell, GWANG_UNIT_PRICE, CfgScore);
  FSeatMap := LRound.PlaySeats;
  FSitOutSeat := LRound.SitOutSeat;
  FGwang := LRound.Gwang;

  // 광값 선불(선 제외, P2·P3 → P4). 즉시 FMoney에 반영해 판매 직후 바로 보이게 한다
  // (판돈 배수는 미적용 — 광값은 게임 정산과 별개). 논리 좌석 → 물리 위치 매핑.
  if FGwang.Sold then
  begin
    TGostopAudio.Instance.Play('sfx_gwang_sell');
    var LSellerPos := TSeatPos((Ord(FNextStartPos) + FGwang.SellerSeat) mod 4);

    // 내가(물리 좌석=하단) 광을 판 경우 광판 횟수 누적(관전이면 사람 아님)
    if (LSellerPos = spBottom) and (not FSpectator) then
    begin
      BumpProfileStats(0, 0, 0, 0, 1, 0, 0);   // 광팔기 +1
    end;

    for var LP := 0 to High(FGwang.PayerSeats) do
    begin
      var LPayerPos := TSeatPos((Ord(FNextStartPos) + FGwang.PayerSeats[LP]) mod 4);
      var LAmount := FGwang.ValuePerPayer * FConfig.MoneyPerPoint;
      FLedger.Money[LPayerPos] := FLedger.Money[LPayerPos] - LAmount;
      FLedger.Money[LSellerPos] := FLedger.Money[LSellerPos] + LAmount;
    end;
  end;

  // 치는 3인 이름(물리 좌석 기준)
  var LNames: TArray<string>;
  SetLength(LNames, Length(LRound.PlaySeats));
  for var I := 0 to High(LRound.PlaySeats) do
  begin
    LNames[I] := SeatLabel(LRound.PlaySeats[I]);
  end;

  FGame := TFourPlayer.BuildGame(FTable4, LRound, LNames);

  // 광을 판 경우: 판매자 손패에서 광 패를 캡처해 발표 오버레이로 보여준다
  FGwangCards := nil;
  if FGwang.Sold and (FTable4 <> nil) then
  begin
    // 광+조커 + 실제 보유한 족보(고도리·초단 등) 카드까지 발표에 표시
    FGwangCards := TFourPlayer.SaleCards(FTable4.Hand(FGwang.SellerSeat), CfgScore);
  end;

  // 빠지는 자리의 손패 장수(뒷패 합류 연출용) — FTable4를 놓기 전에 세어 둔다
  var LFoldCount := 0;
  if FTable4 <> nil then
  begin
    LFoldCount := FTable4.Hand(LRound.SitOutSeat).Count;
  end;

  FreeAndNil(FTable4);

  FFold.PendingCount := LFoldCount;
  FFold.PendingPos := SeatPosOfLogical(LRound.SitOutSeat);

  // 4인에서 사람이 광을 팔지 않고 죽어서 빠지면 '죽음' 1회 기록(광을 팔았으면 위에서 광팔기로 집계됨)
  if (not FSpectator) and (FFold.PendingPos = spBottom) and (not FGwang.Sold) then
  begin
    BumpProfileStats(0, 0, 0, 1, 0, 0, 0);   // 4인 죽음 +1
  end;

  if FGwang.Sold then
  begin
    FGwangSale.Start;   // 발표 후 자동으로 손패 합류 연출 → StartPlay(OnFinished)
    ShowGwangSaleDialog;           // 흔들림은 다이얼로그가 자체 타이머로 구동
  end
  else
  begin
    FoldSitOutThenPlay;
  end;
end;

// 빠지는 자리의 손패를 뒷패로 합치는 연출을 보여준 뒤 플레이를 시작한다.
procedure TGostopBoard.FoldSitOutThenPlay;
begin
  BeginSitOutFold(FFold.PendingPos, FFold.PendingCount, FGwang.Sold,
    procedure
    begin
      StartPlay;
    end);
end;

// 광팔기 다이얼로그·판매 발표의 패 좌우 흔들림(주기적 Repaint로 위상 진행)
procedure TGostopBoard.NegAnimTick(Sender: TObject);
begin
  if FPaused then
  begin
    Exit;
  end;

  if not ((FNegotiating and FNegIsSell) or FGwangSale.Active) then
  begin
    FNegAnimTimer.Enabled := False;
    Exit;
  end;

  FNegAnimPhase := FNegAnimPhase + 0.35;
  Repaint;
end;

// 4인에서 빠지는 자리(광을 팔았거나 죽은 자리)의 손패가 뒷패로 합쳐지는 연출을 시작한다.
// 카드 실물은 이미 BuildGame이 뒷패로 옮긴 뒤이므로, 이건 그 사실을 눈으로 보여주는 연출이다.
// 진행·카드 렌더는 TSitOutFoldAnimation(매니저)이 맡는다.
procedure TGostopBoard.BeginSitOutFold(const APos: TSeatPos; const ACount: Integer;
  const ASold: Boolean; const AOnDone: TProc);
begin
  if ACount <= 0 then
  begin
    if Assigned(AOnDone) then
    begin
      AOnDone();
    end;

    Exit;
  end;

  FFold.Pos := APos;
  FFold.Sold := ASold;
  var LFrom: TArray<TPointF>;
  var LAngles: TArray<Single>;
  SetLength(LFrom, ACount);
  SetLength(LAngles, ACount);

  // 출발점은 딜 애니메이션이 손패를 쌓아둔 곳(아바타 아래)과 같은 자리 — 화면에서 이어져 보이게 한다
  var LAvatar := SeatAvatarRect(APos);
  var LBaseAngle: Single := 0;
  case APos of
    spLeft:
      begin
        LBaseAngle := 90;
      end;
    spRight:
      begin
        LBaseAngle := 270;
      end;
  end;

  for var I := 0 to ACount - 1 do
  begin
    LFrom[I] := PointF((LAvatar.Left + LAvatar.Right) / 2 + (Random - 0.5) * LAvatar.Width * 0.6,
      LAvatar.Bottom + 16 + (Random - 0.5) * 12.0);
    LAngles[I] := LBaseAngle + (Random - 0.5) * 50;
  end;

  FFoldAnim := TSitOutFoldAnimation.Create(LFrom, LAngles);
  FFoldAnim.OnDone :=
    procedure
    begin
      FFoldAnim := nil;
      if Assigned(AOnDone) then
      begin
        AOnDone();
      end;
    end;
  FAnimMgr.Add(FFoldAnim);
  Repaint;
end;

procedure TGostopBoard.DrawSitOutFold;
begin
  // 자리 프레임 + 중앙(바닥·뒷패) + 패널까지 그려 판이 유지된 채로 손패만 빨려들어가게 한다.
  // 이 시점엔 아직 엔진이 없지만(StartPlay 전) DrawPlayerPanel이 FEngine nil을 방어한다.
  for var LP := spTop to spRight do
  begin
    DrawRegion(SeatRegion(LP), False);
  end;

  DrawCenter(CenterRegion);
  DrawPanels;

  // 날아가는 손패들은 애니가 그린다(진행·카드별 시차·감속 계산 포함)
  if Assigned(FFoldAnim) then
  begin
    FFoldAnim.DrawCards;
  end;

  // 무슨 일이 일어나는지 한 줄로 알려준다
  var LC := CenterRegion;
  var LLabel := SeatLabel(Ord(FFold.Pos));
  var LText := Format('%s 포기 — 손패가 뒷패로', [LLabel]);
  if FFold.Sold then
  begin
    LText := Format('%s 광 팔고 빠짐 — 손패가 뒷패로', [LLabel]);
  end;

  DrawLabel(RectF(0, LC.Top - 46, Width, LC.Top - 10), LText, $FFFFE082, 18);
end;

// 광 판매 발표 오버레이: 판 광 패 + "지불자들 → 판매자: 광값" 이동 표시(닉네임 사용)
// 광 팔기 발표 다이얼로그를 판매자 아바타·판 광 패와 함께 띄운다(최초 1회 생성). 클릭 스킵은
// FinishGwangSale 콜백으로, 자동진행은 FGwangTimer 로, 숨김은 FinishGwangSale 에서 처리한다.
procedure TGostopBoard.ShowGwangSaleDialog;
begin
  if FGwangDlg = nil then
  begin
    FGwangDlg := TGwangSaleDialog.Create(Self);   // Owner=보드(자동 해제)
    FGwangDlg.Parent := Self;                      // Parent 먼저 지정
    FGwangDlg.Align := TAlignLayout.Contents;      // 보드 전체를 덮는 모달 오버레이
  end;

  var LSellerPos := TSeatPos((Ord(FNextStartPos) + FGwang.SellerSeat) mod 4);
  var LAvBmp := ResultAvatarBitmap(FSeatAvatar[LSellerPos], True, False);   // 환호 포즈

  var LAssets: TArray<string> := nil;
  for var I := 0 to High(FGwangCards) do
  begin
    LAssets := LAssets + [FGwangCards[I].AssetId];
  end;

  var LCS := CardSize;
  FGwangDlg.Present(SeatLabel(FGwang.SellerSeat), LAvBmp, LAssets, LCS.Width, LCS.Height, FImages,
    procedure
    begin
      FGwangSale.Finish;
    end);
end;

procedure TGostopBoard.StartPlay;
begin
  SetupAgentsAndEngine(True);
end;

// 에이전트(사람/AI)·엔진 구성 — 새 딜(AFreshDeal=True)과 저장 게임 재개(False) 공용.
// 재개 시에는 FGame이 이미 완전히 채워진 상태로 들어오므로 선 지정·바닥 보너스 처리·딜 효과음은 건너뛴다.
procedure TGostopBoard.SetupAgentsAndEngine(const AFreshDeal: Boolean);
begin
  // 사람의 게임 인덱스(아래 자리) 찾기 — 관전 모드는 사람 없음(-1, 전원 AI)
  FHumanIndex := -1;
  if not FSpectator then
  begin
    for var I := 0 to FGame.PlayerCount - 1 do
    begin
      if PhysicalPos(I) = spBottom then
      begin
        FHumanIndex := I;
        Break;
      end;
    end;
  end;

  // 에이전트 구성(사람 자리는 nil, 나머지는 AI)
  SetLength(FAgents, FGame.PlayerCount);
  SetLength(FSeatAi, FGame.PlayerCount);   // 쇼당 결정·피드 지정용(사람/재생 자리는 nil)
  for var I := 0 to FGame.PlayerCount - 1 do
  begin
    FSeatAi[I] := nil;
    {$IFDEF SIMULATOR}
    if FReplayActive then
    begin
      // 재생: 전 시트를 리플레이 에이전트로(기록된 수를 순서대로 되먹임)
      FAgents[I] := SimCreateReplayAgent;
      Continue;
    end;
    {$ENDIF}
    if I = FHumanIndex then
    begin
      FAgents[I] := nil;
    end
    else
    begin
      var LAi := TAiPlayer.Create(FSeatSkill[PhysicalPos(I)], UInt64(987654321 + I * 1013904223));
      // 캐릭터 성향 주입: 배짱·욕심(스탯 5~40 → 20~90)
      LAi.GoBias := TGostopCharacters.NerveBias(FSeatAvatar[PhysicalPos(I)]);
      LAi.Greed := TGostopCharacters.GreedBias(FSeatAvatar[PhysicalPos(I)]);
      FAiObjects.Add(LAi);
      FAgents[I] := LAi;
      FSeatAi[I] := LAi;
    end;
  end;

  if AFreshDeal then
  begin
    // 선(먼저 두는 자리): 지정 위치에 해당하는 게임 인덱스부터 시작
    for var I := 0 to FGame.PlayerCount - 1 do
    begin
      if PhysicalPos(I) = FNextStartPos then
      begin
        FGame.Current := I;
        Break;
      end;
    end;

    FAutoPlay := False;   // 자동 진행은 이번 판 한정 — 새 판마다 꺼진 채로 시작(사람 자리는 위에서 이미 nil)

    {$IFDEF SIMULATOR}
    if FReplayActive and (Length(SimReplayRecord.Moves) > 0) then
    begin
      // 재생: 선(첫 차례)을 기록 첫 수의 주체로 고정 — 시뮬의 초기 Current 와 일치시켜 딜/수 정렬
      FGame.Current := SimReplayRecord.Moves[0].Player;
    end;
    {$ENDIF}
  end;

  // 피박 기준(피값): 2인 맞고 7 이하, 3인 이상 5 이하
  var LRules := CfgRules;
  if FGame.PlayerCount >= 3 then
  begin
    LRules.Score.PibakMaxJunk := 5;
  end
  else
  begin
    LRules.Score.PibakMaxJunk := 7;
  end;

  FEngine := TTurnEngine.Create(FGame, LRules);
  FEngine.BonusDrawEnabled := True;   // 보너스패를 내면 뒷패를 펼쳐 가져올 패를 고른다(사람·AI 모두 연출)

  // 이번 판 운 주입(게임 인덱스 순): 뒤집기 때 운이 높으면 유리한 카드가 나올 확률↑
  var LLuck: TArray<Integer>;
  SetLength(LLuck, FGame.PlayerCount);
  for var I := 0 to FGame.PlayerCount - 1 do
  begin
    LLuck[I] := FSeatLuckRoll[PhysicalPos(I)];
  end;

  FEngine.PlayerLuck := LLuck;

  {$IFDEF SIMULATOR}
  if FReplayActive then
  begin
    // 재생: 시뮬 기록 조건과 동일하게 맞춰 결정론 재현 — 보너스 뒷패는 자동 보충(대기 없음), 운 보정 없음
    FEngine.BonusDrawEnabled := False;
    FEngine.PlayerLuck := [];
  end;
  {$ENDIF}

  FEngine.OnEvent := procedure(AEvt: TPlayEvent)
    begin
      FTurnEvents.Add(AEvt);
    end;

  if AFreshDeal then
  begin
    FEngine.ApplyFloorBonus;   // 바닥에 깔린 보너스패는 선이 획득하고 뒷패에서 보충
    if not FEngine.ApplyFloorChongtong then   // 바닥에 처음부터 같은 월 4장이면 선 즉시 승리
    begin
      FEngine.ApplyHandChongtong;
      FEngine.ApplyFloorBbeok;   // 바닥에 처음부터 같은 월 3장이면 뻑 더미로 등록
    end;
    FAwaitingGoStop := False;
    TGostopAudio.Instance.Play('card_deal');
  end
  else
  begin
    FAwaitingGoStop := FGame.Phase = gpAwaitingGoStop;
  end;

  {$IFDEF SIMULATOR}
  if FReplayActive and AFreshDeal then
  begin
    // 재생: 딜된 판을 잠깐 보여준 뒤 시작 — 첫 AI 틱을 5초 뒤로 미룬다(첫 틱에서 정상 속도 복원)
    FReplayPlayPending := True;
    FAiTimer.Interval := 5000;
  end;
  {$ENDIF}

  // 자신(spBottom)의 훈장(난이도별 올인 횟수)을 아바타에 설정
  var LProfile := TGostopData.LoadProfile;
  FAvatarActors[spBottom].SetMedalCounts(LProfile.AllInCountEasy, LProfile.AllInCountNormal, LProfile.AllInCountHard);

  // 결산창에 가려 미뤄뒀던 훈장 획득 팝업을 화면이 빈 지금(새 판 시작) 재생한다.
  if FPendingMedalPopup then
  begin
    FPendingMedalPopup := False;
    var LAv := SeatAvatarRect(spBottom);
    var LPopupCenter := PointF((LAv.Left + LAv.Right) / 2, LAv.Top + LAv.Height * 0.35);
    FAnimMgr.Add(TMedalEarnedAnimation.Create(LPopupCenter, FPendingMedalType, FPendingMedalCount));
  end;

  AfterAction;
end;

// 판 종료 후 '매치 스냅샷'(인원·난이도·머니·전적)을 DB(resume)에 저장한다. 이어하기는 이 스냅샷으로
// 다음 판을 시작한다(중간 게임 상태는 저장하지 않음). 오링(사람 파산)·관전이면 스냅샷을 지운다(이어하기 불가).
procedure TGostopBoard.SaveMatchSnapshot;
begin
  if not TGostopData.IsOpen then
  begin
    Exit;
  end;

  if FSpectator or FLedger.IsBroke(spBottom) then
  begin
    TGostopData.SaveResume('');   // 이어하기 불가(오링/관전)
    FResumeAvailable := False;
    Exit;
  end;

  var LRoot := TJSONObject.Create;
  try
    LRoot.AddPair('players', TJSONNumber.Create(FPlayerCount));
    LRoot.AddPair('nextStart', TJSONNumber.Create(Ord(FNextStartPos)));
    LRoot.AddPair('stakes', TJSONNumber.Create(FLedger.Stakes));

    var LRow := TJSONArray.Create;
    for var S := 0 to 3 do
    begin
      LRow.Add(Ord(FRowPos[S]));
    end;

    LRoot.AddPair('rowPos', LRow);

    var LSeats := TJSONArray.Create;
    for var S := 0 to 3 do
    begin
      var LPos := TSeatPos(S);
      var LObj := TJSONObject.Create;
      LObj.AddPair('avatar', TJSONNumber.Create(FSeatAvatar[LPos]));
      LObj.AddPair('skill', TJSONNumber.Create(FSeatSkill[LPos]));
      LObj.AddPair('money', TJSONNumber.Create(FLedger.Money[LPos]));
      LObj.AddPair('wins', TJSONNumber.Create(FLedger.Wins[LPos]));
      LObj.AddPair('losses', TJSONNumber.Create(FLedger.Losses[LPos]));
      LObj.AddPair('gaveUp', TJSONBool.Create(FLedger.GaveUpLast[LPos]));
      LSeats.Add(LObj);
    end;

    LRoot.AddPair('seats', LSeats);
    TGostopData.SaveResume(LRoot.ToJSON);
    FResumeAvailable := True;
  finally
    LRoot.Free;
  end;
end;

// DB의 매치 스냅샷을 읽어 직전 매치 설정(인원·난이도·머니·전적)으로 다음 판을 시작한다. 실패 시 False.
function TGostopBoard.LoadSavedGame: Boolean;
begin
  Result := False;
  var LJson: string;
  if not (TGostopData.IsOpen and TGostopData.LoadResume(LJson)) then
  begin
    Exit;
  end;

  var LVal := TJSONObject.ParseJSONValue(LJson);
  if not (LVal is TJSONObject) then
  begin
    LVal.Free;
    Exit;
  end;

  try
    var LRoot := TJSONObject(LVal);
    ClearGame;   // 진행 게임 정리(DB resume은 ClearGame이 건드리지 않는다)

    FPlayerCount := EnsureRange(LRoot.GetValue<Integer>('players', 3), 2, 4);
    FSpectator := False;
    FNextStartPos := TSeatPos(EnsureRange(LRoot.GetValue<Integer>('nextStart', 1), 0, 3));
    FLedger.Stakes := Max(1, LRoot.GetValue<Integer>('stakes', 1));
    FSitOutSeat := -1;
    FSeatMap := nil;

    var LRow: TJSONArray;
    if LRoot.TryGetValue<TJSONArray>('rowPos', LRow) then
    begin
      for var S := 0 to Min(3, LRow.Count - 1) do
      begin
        var LNum := LRow.Items[S] as TJSONNumber;
        FRowPos[S] := TSeatPos(EnsureRange(LNum.AsInt, 0, 3));
      end;
    end;

    // 타이틀에서 곧바로 이어하기로 들어오면 아바타 풀이 아직 비어 있으므로 미리 로드
    LoadAvatarPool;

    var LSeats: TJSONArray;
    if LRoot.TryGetValue<TJSONArray>('seats', LSeats) then
    begin
      for var S := 0 to Min(3, LSeats.Count - 1) do
      begin
        var LPos := TSeatPos(S);
        var LObj := LSeats.Items[S] as TJSONObject;
        FSeatAvatar[LPos] := LObj.GetValue<Integer>('avatar', -1);
        FSeatSkill[LPos] := LObj.GetValue<Integer>('skill', FConfig.AiSkill);
        FLedger.Money[LPos] := LObj.GetValue<Integer>('money', FConfig.SeedMoney);
        FLedger.Wins[LPos] := LObj.GetValue<Integer>('wins', 0);
        FLedger.Losses[LPos] := LObj.GetValue<Integer>('losses', 0);
        FLedger.GaveUpLast[LPos] := LObj.GetValue<Boolean>('gaveUp', False);
      end;
    end;

    // AI 난이도는 사람이 아닌 자리에서 읽는다(사람 자리는 AI 레벨과 무관)
    FAiSkill := FSeatSkill[spTop];
    if FAiSkill <= 0 then
    begin
      FAiSkill := FConfig.AiSkill;
    end;

    BeginSeatReplacement(FNextStartPos);   // 오링된 AI 자리는 새 캐릭터로 교체 후 다음 판
    Result := True;
  finally
    LVal.Free;
  end;
end;

// '이어하기' 가능 여부: 지금 게임이 진행 중이 아니고, 관전이 아니며, DB에 매치 스냅샷이 남아 있는가.
// 스냅샷 존재 여부는 FResumeAvailable 캐시로 판정한다(타이틀 매 프레임 DB 조회 회피). 캐시는 판
// 종료(SaveMatchSnapshot)·앱 시작(RefreshResumeAvailable)에서 갱신된다. 타이틀 복귀(ClearGame)로는
// 스냅샷이 지워지지 않으므로 앱 재시작에도 유지된다("자꾸 풀림" 해결).
function TGostopBoard.CanResumeMatch: Boolean;
begin
  Result := (FGame = nil) and (not FSpectator) and FResumeAvailable;
end;

// DB에 이어하기 스냅샷이 남아 있는지 조회해 캐시를 갱신한다(앱 시작 시 1회).
procedure TGostopBoard.RefreshResumeAvailable;
begin
  var LDummy: string;
  FResumeAvailable := TGostopData.IsOpen and TGostopData.LoadResume(LDummy);
end;

// 정산 계산은 Gostop.Board.Settlement.TGostopSettlement.Build(순수 함수)에 위임하고,
// 여기서는 매치 상태를 입력으로 모아 전달한 뒤 결과를 그대로 필드에 반영만 한다.
procedure TGostopBoard.BuildFinalSummary;
begin
  var LInput: TSettlementInput;
  LInput.PlayerCount := FPlayerCount;
  LInput.MoneyPerPoint := FConfig.MoneyPerPoint;
  LInput.Stakes := FLedger.Stakes;
  LInput.NextStartPos := Ord(FNextStartPos);
  LInput.SeatMap := FSeatMap;
  LInput.SitOutSeat := FSitOutSeat;
  LInput.Spectator := FSpectator;
  LInput.ShodangActive := FShodang.Active;
  LInput.ShodangCaller := FShodang.Caller;
  LInput.ShodangAccepter := FShodang.Accepter;
  LInput.ShodangDecliner := FShodang.Decliner;

  SetLength(LInput.SeatAvatar, 4);
  SetLength(LInput.MoneyBefore, 4);
  for var S := 0 to 3 do
  begin
    LInput.SeatAvatar[S] := FSeatAvatar[TSeatPos(S)];
    LInput.MoneyBefore[S] := FLedger.Money[TSeatPos(S)];
  end;

  LInput.ActiveOpponentSeats := nil;
  for var LPos in ActivePhysicalSeats do
  begin
    if LPos <> spBottom then
    begin
      LInput.ActiveOpponentSeats := LInput.ActiveOpponentSeats + [Ord(LPos)];
    end;
  end;

  SetLength(LInput.GameToPhysical, FGame.PlayerCount);
  for var I := 0 to FGame.PlayerCount - 1 do
  begin
    LInput.GameToPhysical[I] := Ord(PhysicalPos(I));
  end;

  var LOut := TGostopSettlement.Build(FGame, FEngine, LInput);

  for var S := 0 to 3 do
  begin
    FLedger.Money[TSeatPos(S)] := LOut.MoneyAfter[S];
  end;

  // 매치 원장(FLedger)의 승/패는 참가한 전 좌석 기준으로 누적(승자/패자 배지 표시용)
  if LOut.WinnerSeat >= 0 then
  begin
    Inc(FLedger.Wins[TSeatPos(LOut.WinnerSeat)]);
    for var LSeat in LOut.ParticipantSeats do
    begin
      if LSeat <> LOut.WinnerSeat then
      begin
        Inc(FLedger.Losses[TSeatPos(LSeat)]);
      end;
    end;
  end;

  // 내 프로필 전적(DB 영구 누적) — 사람이 이번 판에 실제로 참가했을 때만 승/패/무를,
  // 그리고 이번 정산으로 새로 오링된 상대 수만큼 '오링시킴'을 반영한다(관전 제외).
  // NewlyBrokeCount 는 설정상 ActiveOpponentSeats 만 세므로 사람 자신은 절대 포함되지 않는다
  // (사람 오링은 타이틀로 나가며 GameOverQuit 에서 '오링됨'으로 집계).
  if not FSpectator then
  begin
    var LHumanPlayed := False;
    for var I := 0 to FGame.PlayerCount - 1 do
    begin
      if LInput.GameToPhysical[I] = Ord(spBottom) then
      begin
        LHumanPlayed := True;
      end;
    end;

    var LWinsD := 0;
    var LLossD := 0;
    var LNagariD := 0;
    if LHumanPlayed then
    begin
      if LOut.WinnerSeat = Ord(spBottom) then
      begin
        LWinsD := 1;
      end
      else
      if LOut.WinnerSeat >= 0 then
      begin
        LLossD := 1;
      end
      else
      begin
        LNagariD := 1;
      end;
    end;

    if (LWinsD > 0) or (LLossD > 0) or (LNagariD > 0) or (LOut.NewlyBrokeCount > 0) then
    begin
      BumpProfileStats(LWinsD, LLossD, LNagariD, 0, 0, LOut.NewlyBrokeCount, 0);
    end;
  end;

  FResultRows := LOut.ResultRows;
  FResultTitle := LOut.ResultTitle;
  FStatus := LOut.StatusText;
  FLedger.Stakes := LOut.NewStakes;
end;

// 화면에 아직 진행 중인 연출이 있는가(정산창은 이게 다 끝난 뒤에 띄운다).
// 말풍선은 아바타 옆에 뜨고 정산창을 가리지 않으므로 여기서 세지 않는다.
function TGostopBoard.PresentationBusy: Boolean;
begin
  Result := FEffect.Busy or (FShakeAnim <> nil) or Assigned(FGukjinAnim) or (FNagariAnim <> nil);
end;

// 판이 끝났을 때의 정산창 진입. 연출이 남아 있으면 미루고, 그 연출이 끝나는 시점
// (EffectTimerTick·GukjinMoveTick·흔들기/나가리 애니의 OnDone)에 다시 불려 그때 진입한다.
procedure TGostopBoard.MaybeBeginGameOver;
begin
  if (not FGameOverPending) or (FGame = nil) then
  begin
    Exit;
  end;

  if PresentationBusy then
  begin
    Exit;
  end;

  // 다른 연출이 모두 끝난 뒤에 국진 → 쌍피 이동을 보여준다. 여기서 시작해야 '국진 → 쌍피' 배너가
  // 카드 이동과 같이 나온다(AfterAction 에서 시작하면 직전 턴 배너가 남아 있는 동안 카드만 먼저 움직인다).
  // 이동이 시작되면 PresentationBusy 가 다시 참이 되므로, 끝날 때 GukjinMoveTick 이 여길 다시 부른다.
  if not FGukjinMoveDone then
  begin
    FGukjinMoveDone := True;
    BeginGukjinMove;
    if Assigned(FGukjinAnim) then
    begin
      Exit;
    end;
  end;

  // 나가리(무승부)면 정산창 직전에 먹은 패 던지기 + '나가리' 도장 연출을 먼저 보여준다. 연출이
  // 시작되면 PresentationBusy 가 참이 되어 정산창이 미뤄지고, 끝날 때 OnDone 이 여길 다시 부른다.
  if (FGame.Winner < 0) and (not FNagariAnimDone) then
  begin
    FNagariAnimDone := True;
    BeginNagariAnim;
    Exit;
  end;

  FGameOverPending := False;
  BuildFinalSummary;   // 여기서 이번 판 정산이 FMoney에 반영된다

  if DEBUG_FORCE_BANKRUPT_EACH_HAND then
  begin
    DebugForceBankruptOpponent;   // 테스트용: 상대 1명 강제 오링 → 다음판 진입 시 새 도전자 등장 애니 발화
  end;

  // 정산이 끝난 매치 상태를 남겨 둔다. 앱을 껐다 켜도 오링만 아니면 '이어하기'로 다음 판을 이어간다.
  SaveMatchSnapshot;

  // 정산창 머니 카운트 애니메이션 준비: 1초 대기 후 시작(승자 차오름/패자 깎임이 동시에 시작·종료).
  // 방치 시 자동진행 카운트다운·버튼 활성화는 애니 완료(OnDone)가 켠다.
  FGameOverReady := False;
  FMoneyAnim := TMoneyCountAnimation.Create(1.0);
  FMoneyAnim.OnDone :=
    procedure
    begin
      FMoneyAnim := nil;
      FGameOverReady := True;

      // 카운트다운은 벽시계 기준(클래스가 스톱워치·일시정지 보정 소유)
      FCountdown.Start(GAME_OVER_COUNTDOWN_SECONDS);
    end;
  FAnimMgr.Add(FMoneyAnim);

  if FGame.Winner < 0 then
  begin
    // 나가리는 도장 쾅 순간(BeginNagariAnim → NagariTimerTick)에 이미 'draw' 소리를 냈으므로 생략
  end
  else
  if FGame.Winner = FHumanIndex then
  begin
    TGostopAudio.Instance.Play('win');
  end
  else
  begin
    TGostopAudio.Instance.Play('lose');
  end;

  ShowGameOverDialog;   // 결과 줄·카운트다운·버튼은 자기완결 다이얼로그가 그린다(애니·플로우는 보드)
  Repaint;
end;

procedure TGostopBoard.AfterAction;
begin
  // 고·스톱 다이얼로그는 아래 "사람 차례 + 고/스톱 대기" 분기에서만 다시 띄운다 — 그 외 상태(AI 차례·
  // 종료·자동진행·보너스 등)에선 여기서 숨긴다. AfterAction 이 모든 액션의 단일 퍼널이므로 한 곳에서 동기화.
  if Assigned(FGoStopDlg) and FGoStopDlg.Visible then
  begin
    FGoStopDlg.Visible := False;
  end;

  if FGame = nil then
  begin
    FStatus := '새 게임을 시작하세요';
  end
  else
  if FGame.Phase = gpFinished then
  begin
    FAiTimer.Enabled := False;
    // 자동 진행은 이번 판 한정 — 이 판이 사람 턴 중 자동으로 마무리됐더라도 여기서 반드시 꺼야
    // 게임종료 팝업의 버튼 클릭이 위쪽 자동진행 클릭 무시 가드에 막히지 않는다
    FAutoPlay := False;

    // 정산창은 마지막 턴의 연출(특수 상황 배너·판 흔들림)이 다 끝난 뒤에 띄운다.
    // 바로 띄우면 아직 큐에 남은 배너가 정산창 위에 겹쳐 보인다.
    FGameOverPending := True;

    // 국진 → 쌍피 이동은 MaybeBeginGameOver 안에서(다른 연출이 다 끝난 뒤) 시작한다
    MaybeBeginGameOver;
  end
  else
  if (FGame.Current = FHumanIndex) and FAutoPlay then
  begin
    // 자동 진행: 내 턴이어도 AI 에이전트가 대신 결정한다. 고/스톱이면 다이얼로그로 고민 연출 후 결정.
    if FAwaitingGoStop then
    begin
      FStatus := Format('자동 진행 — %d점, 고민 중...', [FEngine.ScoreOf(FGame.Current).Total]);
      ShowAiGoStopDialog;
    end
    else
    begin
      FStatus := '자동 진행 중...';
      FAiTimer.Enabled := True;
    end;
  end
  else
  if FGame.Current = FHumanIndex then
  begin
    FAiTimer.Enabled := False;
    if FAwaitingGoStop then
    begin
      FStatus := Format('%d점! 고냐, 스톱이냐!', [FEngine.ScoreOf(FHumanIndex).Total]);
      ShowGoStopDialog;
    end
    else
    if FGame.Phase = gpAwaitingBonusDraw then
    begin
      FStatus := '보너스! 뒷패에서 가져올 패를 클릭하세요';
    end
    else
    if (FGame.Player(FHumanIndex).Hand.Count = 0) and FEngine.CanFlipOnly then
    begin
      // 폭탄으로 진 카드빚 때문에 손패가 남보다 먼저 떨어진 경우: 고를 여지가 없으니
      // 뒷패만 뒤집어 자동으로 턴을 진행한다(AI의 뒤집기만 처리와 동일한 규칙)
      FStatus := '카드빚 — 뒷패를 뒤집습니다...';
      HumanFlipOnly;
      Exit;
    end
    else
    if FEngine.CanFlipOnly then
    begin
      // 손패가 남아 있어도 카드빚이 있으면 안 내고 뒤집는 선택이 가능하다 — 뒷패가 클릭 대상임을 알린다
      FStatus := Format('내 차례 — 낼 패를 클릭 (뒷패를 눌러 카드빚 %d장 갚기)',
        [FGame.Player(FHumanIndex).CardDebt]);
    end
    else
    begin
      FStatus := '내 차례 — 낼 패를 클릭하세요';
    end;
  end
  else
  begin
    // AI 자리. 고/스톱이면 다이얼로그로 '고민' 연출 후 자동 결정, 아니면 평소대로 AI 타이머 진행.
    if FAwaitingGoStop then
    begin
      FStatus := Format('%s — %d점, 고민 중...', [FGame.CurrentPlayer.Name, FEngine.ScoreOf(FGame.Current).Total]);
      ShowAiGoStopDialog;
    end
    else
    begin
      FStatus := Format('%s 차례...', [FGame.CurrentPlayer.Name]);
      FAiTimer.Enabled := True;
    end;
  end;

  MaybeShowSpeech;

  // 중간재개(진행 중 게임 저장)는 제거됨 — 이어하기는 '직전 완료 판 매치 설정'만 재개한다(판 종료 시 스냅샷 저장).

  Repaint;
  if Assigned(FOnStateChanged) then
  begin
    FOnStateChanged(Self);
  end;

  if (FGame <> nil) and (FGame.Phase = gpFinished) and Assigned(FOnGameOver) then
  begin
    FOnGameOver(Self);
  end;
end;

procedure TGostopBoard.AiTimerTick(Sender: TObject);
begin
  if FPaused then
  begin
    Exit;
  end;

  {$IFDEF SIMULATOR}
  if FReplayRestartPending then
  begin
    // 부분 판 결과 감상 대기 종료 → 같은 레코드를 처음부터 반복재생
    FReplayRestartPending := False;
    FAiTimer.Enabled := False;
    RestartReplay;
    Exit;
  end;

  if FReplayPlayPending then
  begin
    // 재생 5초 대기 후 첫 틱 — 정상 속도로 복원하고 이 틱부터 실제 진행
    FReplayPlayPending := False;
    FAiTimer.Interval := Round(650 / FGameSpeed);
  end;
  {$ENDIF}

  if (FGame = nil) or (FGame.Phase = gpFinished)
    or ((FGame.Current = FHumanIndex) and not FAutoPlay) then
  begin
    FAiTimer.Enabled := False;
    Exit;
  end;

  // AI가 보너스패를 내고 뒷패 뽑기 대기 중이면, 펼쳐진 뒷패에서 한 장을 집는 연출로 진행
  if FGame.Phase = gpAwaitingBonusDraw then
  begin
    FAiTimer.Enabled := False;
    StartBonusPick(Random(FGame.Stock.Count));
    Exit;
  end;

  // AI 쇼당: 이 AI가 쇼당 상황이면 걸기 시도(3인). 대기/해결 후 흐름은 ResolveShodang이 잇는다
  // 재생 모드에선 쇼당을 걸지 않는다(시뮬 기록은 쇼당 없이 진행 — 걸면 기록과 발산)
  {$IFDEF SIMULATOR}
  var LAllowShodang := (not FReplayActive) or FReplayAllowShodang;   // 쇼당 레코드 재생 땐 켜서 UI 발동
  {$ELSE}
  const LAllowShodang = True;
  {$ENDIF}
  if LAllowShodang and (not FShodang.Active) and (not FShodang.Pending) and (FPlayerCount = 3)
    and (FGame.Phase = gpPlaying) and TShodang.Detect(FGame, FGame.Current).Callable then
  begin
    // 걸 수 있어도, 그냥 쳐서 이길 것 같으면(ShouldCallShodang=False) 나가리 위험을 안 지고 걸지 않는다.
    var LCallerAi := AiAt(FGame.Current);
    if (not Assigned(LCallerAi)) or LCallerAi.ShouldCallShodang(FEngine) then
    begin
      FAiTimer.Enabled := False;
      AiCallShodang(FGame.Current);
      Exit;
    end;
  end;

  AiExecuteTurn;
end;

// AI가 실제 턴을 수행(카드 내기 또는 고/스톱 결정 + 애니). 쇼당 계속 흐름에서도 재사용
procedure TGostopBoard.AiExecuteTurn;
begin
  if (FGame = nil) or (not (FGame.Phase in [gpPlaying, gpAwaitingGoStop])) then
  begin
    Exit;
  end;

  {$IFDEF SIMULATOR}
  // 재생 반복: 기록된 수가 다 소진됐는데 게임이 안 끝났으면(쇼당 등 부분 판) 결과를 잠깐 보여준 뒤 재시작.
  // 단, 쇼당 지점에서 AI가 이어받은 상태(FReplayAiTakeover)면 스톨하지 않고 AI가 자연 종료까지 계속 진행한다.
  if FReplayActive and (not FReplayAiTakeover) and (SimReplayRemaining = 0) and (not FReplayRestartPending) then
  begin
    FReplayRestartPending := True;
    FAiTimer.Interval := 3000;   // 결과 감상 후 재시작
    FAiTimer.Enabled := True;
    Exit;
  end;
  {$ENDIF}

  FTurnEvents.Clear;
  FEngine.FlipChoiceEnabled := False;   // AI는 자동(값 높은 패)
  var LBefore := FGame.Clone;
  if Assigned(FAgents[FGame.Current]) then
  begin
    FAgents[FGame.Current].Act(FEngine);
  end;

  // 카드를 내 3점 이상 도달하면 고/스톱 대기 단계가 된다 — 이 플래그를 세워야 AfterAction의 AI 분기가
  // ShowAiGoStopDialog('고민' 연출)를 띄운다(누락 시 타이머로 조용히 결정돼 다이얼로그가 안 뜬다).
  // 고/스톱 결정을 실행한 Act 뒤에는 단계가 바뀌어 자동으로 False가 된다.
  FAwaitingGoStop := FGame.Phase = gpAwaitingGoStop;

  StartTurnAnimation(LBefore,
    procedure
    begin
      AfterAction;
    end);
end;

procedure TGostopBoard.HumanGo;
begin
  if Assigned(FTurnAnim) or FDealing or FShuffling then
  begin
    Exit;
  end;

  if FAwaitingGoStop and (FGame <> nil) then
  begin
    TGostopAudio.Instance.Play('sfx_go');
    FEngine.DeclareGo;
    FAwaitingGoStop := False;
    AfterAction;
  end;
end;

procedure TGostopBoard.HumanStop;
begin
  if Assigned(FTurnAnim) or FDealing or FShuffling then
  begin
    Exit;
  end;

  if FAwaitingGoStop and (FGame <> nil) then
  begin
    TGostopAudio.Instance.Play('sfx_stop');
    FEngine.DeclareStop;
    FAwaitingGoStop := False;
    AfterAction;
  end;
end;

function TGostopBoard.CardSize: TSizeF;
begin
  Result := TBoardLayout.CardSize(Height);
end;

function TGostopBoard.CanCaptureCard(const ACard: THwatuCard): Boolean;
begin
  if FGame = nil then
  begin
    Exit(False);
  end;

  if ACard.Kind = hkBonus then
  begin
    Exit(FGame.Floor.Count > 0);
  end;

  for var LFloorCard in FGame.Floor do
  begin
    if LFloorCard.Month = ACard.Month then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

procedure TGostopBoard.DrawLabel(const R: TRectF; const AText: string; const AColor: TAlphaColor;
  const ASize: Single; const ABold: Boolean);
begin
  Canvas.DrawLabel(R, AText, AColor, ASize, ABold);   // Gostop.Draw.Canvas 로 공용화(위임)
end;

procedure TGostopBoard.DrawFront(const R: TRectF; const AAssetId: string);
begin
  TCardFaceRender.Front(Canvas, R, FImages, AAssetId);
end;

procedure TGostopBoard.DrawBack(const R: TRectF);
begin
  TCardFaceRender.Back(Canvas, R, FImages, FBackColor);
end;

// 획득 패 부채 렌더 본문은 Gostop.Board.Render.CapturedFan(TCapturedFanRender)로 분리됨. 아래는 얇은 위임
// 래퍼 — 보드가 소유한 CardSize·Width/Height·Canvas·FImages 를 값으로 넘기고, 계산/렌더는 유닛이 한다.
// (내부 전용 CapturedSequence·CapturedBadgeSize·CapturedBadgeValue·DrawCapturedCount 는 유닛으로 흡수됨)

// 자리별 획득 부채의 배치 파라미터. 그리기(DrawHumanHand·DrawOpponent)와 좌표 질의(GukjinSlotRect)가
// 반드시 같은 값을 쓰도록 유닛 한 곳에서만 계산한다.
function TGostopBoard.CapturedFanSpec(const APos: TSeatPos; const AIsHuman: Boolean): TCapturedFanSpec;
begin
  Result := TCapturedFanRender.Spec(APos, AIsHuman, CardSize, Width, Height, BarInset);
end;

procedure TGostopBoard.DrawCapturedFan(const APile: TList<THwatuCard>; const AX, ARight, AY, AScale: Single;
  const AAnchorRight: Boolean; const AGukjinAsPi: Boolean; const ASkipPileIndex: Integer);
begin
  TCapturedFanRender.Draw(Canvas, FImages, CardSize, APile, AX, ARight, AY, AScale, AAnchorRight, AGukjinAsPi,
    ASkipPileIndex);
end;

procedure TGostopBoard.DrawCapturedFanV(const APile: TList<THwatuCard>; const ACX, ATopY, ABottomY, AScale, AAngle: Single;
  const AAnchorBottom: Boolean; const AReverse: Boolean; const ABadgeDir: Integer;
  const AGukjinAsPi: Boolean; const ASkipPileIndex: Integer);
begin
  TCapturedFanRender.DrawV(Canvas, FImages, CardSize, APile, ACX, ATopY, ABottomY, AScale, AAngle, AAnchorBottom,
    AReverse, ABadgeDir, AGukjinAsPi, ASkipPileIndex);
end;

{$REGION '국진 → 쌍피 이동 연출'}
// 국진 카드가 놓일 화면 위치. AGukjinAsPi 에 따라 열끗 자리 / 피 자리가 나온다.
function TGostopBoard.GukjinSlotRect(const AGameIndex, APileIndex: Integer; const AGukjinAsPi: Boolean): TRectF;
begin
  Result := TRectF.Empty;

  var LPos := PhysicalPos(AGameIndex);
  var LSpec := CapturedFanSpec(LPos, (LPos = spBottom) and (AGameIndex = FHumanIndex));
  var LPile := RState.Player(AGameIndex).Captured;
  var LSeq: TArray<Integer>;
  var LW := CardSize.Width * LSpec.Scale;
  var LH := CardSize.Height * LSpec.Scale;

  if LSpec.Vertical then
  begin
    var LYs := TCapturedFanRender.LayoutV(LPile, LSpec.B, LSpec.C, LSpec.Scale, LSpec.AnchorEnd, LSpec.Reverse,
      AGukjinAsPi, CardSize, LSeq);
    for var K := 0 to High(LSeq) do
    begin
      if LSeq[K] = APileIndex then
      begin
        // 회전 부채: 중심 기준. 가로 두께가 LH, 세로 두께가 LW 다.
        Exit(RectF(LSpec.A - LH / 2, LYs[K] - LW / 2, LSpec.A + LH / 2, LYs[K] + LW / 2));
      end;
    end;

    Exit;
  end;

  var LXs := TCapturedFanRender.Layout(LPile, LSpec.A, LSpec.B, LSpec.Scale, LSpec.AnchorEnd, AGukjinAsPi,
    CardSize, LSeq);
  for var K := 0 to High(LSeq) do
  begin
    if LSeq[K] = APileIndex then
    begin
      Exit(RectF(LXs[K], LSpec.C, LXs[K] + LW, LSpec.C + LH));
    end;
  end;
end;

// 정산이 국진을 쌍피로 해석했으면, 획득 더미 안에서 열끗 무리 → 피 무리로 옮겨가는 연출을 시작한다.
// 국진은 덱에 한 장뿐이라 대상은 최대 한 명·한 장이다. 대상이 없으면 아무 일도 하지 않는다.
procedure TGostopBoard.BeginGukjinMove;
begin
  for var LP := Low(TSeatPos) to High(TSeatPos) do
  begin
    FGukjinAsPi[LP] := False;
  end;

  if (not Assigned(FGame)) or (not Assigned(FEngine)) then
  begin
    Exit;
  end;

  var LResults := FEngine.FinalSettlement;
  for var I := 0 to FGame.PlayerCount - 1 do
  begin
    if (I > High(LResults)) or (not LResults[I].GukjinAsPi) then
    begin
      Continue;
    end;

    // 이 플레이어의 더미에서 전환권이 남은 국진을 찾는다.
    // GukjinSlotRect 도 같은 더미(RState)를 보므로 인덱스가 어긋나지 않는다.
    var LPile := RState.Player(I).Captured;
    for var K := 0 to LPile.Count - 1 do
    begin
      if LPile[K].IsGukjin and (not LPile[K].GukjinLocked) then
      begin
        var LFrom := GukjinSlotRect(I, K, False);
        var LTo := GukjinSlotRect(I, K, True);
        if LFrom.IsEmpty or LTo.IsEmpty then
        begin
          Break;
        end;

        var LSeat := PhysicalPos(I);
        FGukjinAnim := TGukjinMoveAnimation.Create(LSeat, K, LFrom, LTo, LPile[K].AssetId);
        FGukjinAnim.OnDone :=
          procedure
          begin
            FGukjinAnim := nil;
            // 연출이 끝나야 정산 다이얼로그가 뜬다(PresentationBusy 가 이 참조를 본다)
            MaybeBeginGameOver;
          end;

        // 이동 중에도 나머지 패는 이미 '국진이 빠진' 배치로 그린다 — 그래야 착지할 빈자리가 보인다
        FGukjinAsPi[LSeat] := True;
        FAnimMgr.Add(FGukjinAnim);
        QueueEffect('국진 → 쌍피');
        Break;
      end;
    end;

    if Assigned(FGukjinAnim) then
    begin
      Break;
    end;
  end;
end;
{$ENDREGION}

// 게임판 상단 예약분 — 컨트롤 바가 보이는 게임 중엔 바 높이만큼, 아니면 0.
// 판 전체(좌석·중앙·패널·획득패)를 이 값만큼 아래로 눌러 상단 바와 겹치지 않게 한다.
function TGostopBoard.BarInset: Single;
begin
  if ShowControlBar then
  begin
    Result := TControlBarRender.BarHeight;
  end
  else
  begin
    Result := 0;
  end;
end;

function TGostopBoard.SeatRegion(const APos: TSeatPos): TRectF;
begin
  Result := TBoardLayout.SeatRegion(Width, Height, APos, BarInset);
end;

function TGostopBoard.CenterRegion: TRectF;
begin
  Result := TBoardLayout.CenterRegion(Width, Height, BarInset);

  // 흔들기 연출 중이면 중앙 영역을 통째로 좌우로 민다. 바닥 레이아웃·뒷패·날아가는 패의
  // 목적지·마우스 hit-test가 모두 이 영역을 기준으로 계산되므로 서로 어긋날 일이 없다.
  // (좌석·패널은 SeatRegion 기준이라 영향받지 않는다)
  var LDx := ShakeOffsetX;
  if not IsZero(LDx) then
  begin
    Result.Offset(LDx, 0);
  end;
end;

// 공동 영역(바닥패·뒷패가 놓이는 판 중앙) — 중앙영역을 사람(P3) 패널 위까지 아래로 확장한다.
// 플레이트 테두리·바닥패 세로 배치의 기준. x·흔들림은 CenterRegion 을 따른다.
function TGostopBoard.CommonAreaRect: TRectF;
begin
  Result := CenterRegion;

  // 위(P1) 패널은 패널 높이 때문에 자기 좌석 영역 아래로 넘쳐 내려온다 — 그 패널 바닥 아래로
  // 공동영역 top 을 내려 겹치지 않게 한다(패널은 상단 중앙 폭 [0.21,0.79] 안에 있어 플레이트와 x가 겹침).
  var LTopClear := PlayerPanelRect(spTop).Bottom + 10;
  if LTopClear > Result.Top then
  begin
    Result.Top := LTopClear;
  end;

  var LBottom := PlayerPanelRect(spBottom).Top - 14;
  if LBottom > Result.Bottom then
  begin
    Result.Bottom := LBottom;
  end;

  // 바닥패 위·아래 여백 확보 — 공동영역을 위/아래로 8px씩 확장
  Result.Top := Result.Top - 8;
  Result.Bottom := Result.Bottom + 8;
end;

procedure TGostopBoard.DrawRegion(const ARegion: TRectF; const AHighlight: Boolean);
begin
  // 시트 존은 그리지 않는다 — 세로 기둥에서 빈 여백처럼 보여 균형을 깬다(사용자 결정: 중앙 공동영역만
  // 강조). 포커테이블식 구분은 DrawCenter 의 공동영역 플레이트로만 표현하고, 현재 차례 강조는
  // 패널(DrawPlayerPanel)에서 처리한다.
end;

procedure TGostopBoard.DrawCardRotated(const ACenterX, ACenterY, ACardW, ACardH, AAngle: Single; const AAssetId: string; const ABack: Boolean);
begin
  var LR := RectF(ACenterX - ACardW / 2, ACenterY - ACardH / 2, ACenterX + ACardW / 2, ACenterY + ACardH / 2);
  if IsZero(AAngle) then
  begin
    if ABack then
    begin
      DrawBack(LR);
    end
    else
    begin
      DrawFront(LR, AAssetId);
    end;

    Exit;
  end;

  var LSaved := Canvas.Matrix;
  var LRot := TMatrix.CreateTranslation(-ACenterX, -ACenterY) * TMatrix.CreateRotation(DegToRad(AAngle)) * TMatrix.CreateTranslation(ACenterX, ACenterY);
  Canvas.SetMatrix(LRot * LSaved);
  try
    if ABack then
    begin
      DrawBack(LR);
    end
    else
    begin
      DrawFront(LR, AAssetId);
    end;
  finally
    Canvas.SetMatrix(LSaved);
  end;
end;

procedure TGostopBoard.DrawHandList(const AHand: TList<THwatuCard>; const ARegion: TRectF; const AInteractive: Boolean;
  const ARaiseIds: TArray<string>; const AScale: Single);
begin
  if AInteractive then
  begin
    FHandRects.Clear;
    FHandIndexMap.Clear;
  end;

  var LCount := AHand.Count;
  if LCount = 0 then
  begin
    Exit;
  end;

  var CS := CardSize;
  var LW := CS.Width * AScale;
  var LH := CS.Height * AScale;
  var LOrder := SortedIndices(AHand);
  // 겹쳐서(부채꼴) 표시해 공간 절약 — 오른쪽 카드가 위로 겹침
  var LStep := Min(LW * 0.62, (ARegion.Width - 20) / LCount);
  var LStartX := (ARegion.Left + ARegion.Right) / 2 - (LStep * (LCount - 1) + LW) / 2;
  var LY := ARegion.Bottom - LH - 8;

  for var D := 0 to LCount - 1 do
  begin
    var LRealIdx := LOrder[D];
    var LR := RectF(LStartX + D * LStep, LY, LStartX + D * LStep + LW, LY + LH);
    if AInteractive then
    begin
      FHandRects.Add(LR);
      FHandIndexMap.Add(LRealIdx);
    end;

    var LDrawR := LR;
    if AInteractive and (D = FHoverHand) then
    begin
      LDrawR.Offset(0, -LH * 0.16);
    end;

    // 지정된 패(예: 팔 수 있는 광·족보패)는 살짝 위로 들어 보여준다
    for var LRaiseId in ARaiseIds do
    begin
      if LRaiseId = AHand[LRealIdx].AssetId then
      begin
        LDrawR.Offset(0, -LH * 0.15);
        Break;
      end;
    end;

    DrawFront(LDrawR, AHand[LRealIdx].AssetId);

    // 먹을 수 있는 카드는 초록 테두리(플레이 중일 때만)
    if AInteractive and CanCaptureCard(AHand[LRealIdx]) then
    begin
      Canvas.StrokeRound(LDrawR, 4, $FF6CE04C, 3);
    end;
  end;
end;

procedure TGostopBoard.DrawHumanHand(const ARegion: TRectF);
begin
  FHandRects.Clear;
  FHandIndexMap.Clear;
  if FHumanIndex < 0 then
  begin
    Exit;
  end;

  // 가로형: 패널 왼쪽 / 오른쪽 위=먹은패 부채, 오른쪽 아래=손패(앞면) 부채
  var CS := CardSize;
  var LPanel := PlayerPanelRect(spBottom);
  var LCardsL := LPanel.Right + 14;
  var LCardsR := ARegion.Right - 6;

  // 손패(앞면) — 오른쪽 영역 하단에 부채. 살짝 축소해 먹은패가 공동영역을 침범하지 않게 한다.
  var LHandRegion := RectF(LCardsL, ARegion.Top, LCardsR + 6, ARegion.Bottom);
  DrawHandList(RState.Player(FHumanIndex).Hand, LHandRegion, not Assigned(FTurnAnim), nil, HUMAN_HAND_SCALE);

  // 먹은패 — 손패 위 촘촘 가로 부채. 배치값은 CapturedFanSpec 한 곳에서만 계산한다
  var LSpec := CapturedFanSpec(spBottom, True);

  // 국진이 쌍피로 해석돼 이동 중이면, 이동하는 그 카드는 더미에서 빼고 애니(DrawFlying)가 그린다
  var LSkip := -1;
  if Assigned(FGukjinAnim) and (FGukjinAnim.Seat = spBottom) then
  begin
    LSkip := FGukjinAnim.PileIndex;
  end;

  DrawCapturedFan(RState.Player(FHumanIndex).Captured, LSpec.A, LSpec.B, LSpec.C, LSpec.Scale,
    LSpec.AnchorEnd, FGukjinAsPi[spBottom], LSkip);
end;

function TGostopBoard.PlayerAtPos(const APos: TSeatPos): Integer;
begin
  for var I := 0 to FGame.PlayerCount - 1 do
  begin
    if PhysicalPos(I) = APos then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

// 자리의 정보 패널 rect — 크기는 전 자리 동일(PANEL_W×PANEL_H), 앵커만 자리별로 다름
// P1(위)=우상, 나(아래)=좌상, P2(좌)=좌상, P4(우)=좌하
function TGostopBoard.PlayerPanelRect(const APos: TSeatPos): TRectF;
begin
  Result := TBoardLayout.PlayerPanelRect(Width, Height, APos, BarInset);
end;

// 자리에서 카드가 놓일 공간(정보 패널 제외 영역)
function TGostopBoard.SeatCardArea(const APos: TSeatPos): TRectF;
begin
  Result := TBoardLayout.SeatCardArea(Width, Height, APos, BarInset);
end;

// 자리별 아바타 4종을 절차 생성(원형 배경 + 얼굴 + 자리별 개성: 머리/안경/미소/수염)
// 아바타 에셋 풀 소유·지연 로드·절차 폴백 생성은 Gostop.Board.Avatar.Roster(FRoster)로 이관됨.
// 아래는 얇은 위임 래퍼 — 기존 호출부(AssignAvatars·SetHumanAvatar·다이얼로그 모델 등)를 유지한다.
procedure TGostopBoard.LoadAvatarPool;
begin
  FRoster.EnsurePool;
end;

// 매치 시작 시 자리별 아바타 배정 — 사람은 선택값(없으면 랜덤), AI는 랜덤. 한 게임 내 중복 금지
procedure TGostopBoard.AssignAvatars;
begin
  LoadAvatarPool;
  for var LP := spTop to spRight do
  begin
    FSeatAvatar[LP] := -1;
  end;

  if FRoster.Pool.Count = 0 then
  begin
    Exit;   // 파일 없음 → 절차 생성 아바타 폴백
  end;

  var LHuman := FHumanAvatarIdx;
  if (LHuman < 0) or (LHuman >= FRoster.Pool.Count) then
  begin
    LHuman := Random(FRoster.Pool.Count);
  end;

  FSeatAvatar[spBottom] := LHuman;

  for var LP := spTop to spRight do
  begin
    if LP = spBottom then
    begin
      Continue;
    end;

    var LPick := Random(FRoster.Pool.Count);
    var LGuard := 0;
    while ((LPick = FSeatAvatar[spTop]) or (LPick = FSeatAvatar[spLeft]) or
      (LPick = FSeatAvatar[spBottom]) or (LPick = FSeatAvatar[spRight])) and (LGuard < FRoster.Pool.Count) do
    begin
      LPick := (LPick + 1) mod FRoster.Pool.Count;
      Inc(LGuard);
    end;

    FSeatAvatar[LP] := LPick;
  end;
end;

// 사람 아바타 선택 적용. 다른 자리와 겹치면 그 자리는 새 아바타로 교체(한 게임 내 중복 금지)
procedure TGostopBoard.SetHumanAvatar(const AIndex: Integer);
begin
  LoadAvatarPool;
  if (AIndex < 0) or (AIndex >= FRoster.Pool.Count) then
  begin
    Exit;
  end;

  FHumanAvatarIdx := AIndex;
  FSeatAvatar[spBottom] := AIndex;

  for var LP := spTop to spRight do
  begin
    if (LP <> spBottom) and (FSeatAvatar[LP] = AIndex) then
    begin
      var LPick := Random(FRoster.Pool.Count);
      var LGuard := 0;
      while ((LPick = FSeatAvatar[spTop]) or (LPick = FSeatAvatar[spLeft]) or
        (LPick = FSeatAvatar[spBottom]) or (LPick = FSeatAvatar[spRight])) and (LGuard < FRoster.Pool.Count) do
      begin
        LPick := (LPick + 1) mod FRoster.Pool.Count;
        Inc(LGuard);
      end;

      FSeatAvatar[LP] := LPick;
    end;
  end;

  SaveSettings;   // 아바타 선택 유지
end;

// 아바타 선택 오버레이(최상단): 풀 전체를 격자로 보여주고 클릭으로 선택
procedure TGostopBoard.DrawAvatarPicker;
begin
  FAvatarRects.Clear;
  if (not Assigned(FRoster.Pool)) or (FRoster.Pool.Count = 0) then
  begin
    FAvatarPicking := False;
    Exit;
  end;

  var LCols := 5;
  var LSize := 104.0;    // 아바타 한 변(기존 64 → 크게)
  var LNameH := 22.0;    // 아래 캐릭터 이름 줄
  var LGap := 14.0;
  var LCellH := LSize + LNameH;
  var LRows := (FRoster.Pool.Count + LCols - 1) div LCols;
  var LPanelW := LCols * LSize + (LCols - 1) * LGap + 44;
  var LPanelH := LRows * (LCellH + LGap) + 62;
  var LPanel := RectF(Width / 2 - LPanelW / 2, Height / 2 - LPanelH / 2,
    Width / 2 + LPanelW / 2, Height / 2 + LPanelH / 2);

  Canvas.FillRound(LPanel, 14, $F0101010);
  Canvas.StrokeRound(LPanel, 14, $60FFFFFF, 1);
  DrawLabel(RectF(LPanel.Left, LPanel.Top + 8, LPanel.Right, LPanel.Top + 38), '내 아바타 선택', TAlphaColors.Gold, 19);

  for var I := 0 to FRoster.Pool.Count - 1 do
  begin
    var LRow := I div LCols;
    var LCol := I mod LCols;
    var LX := LPanel.Left + 22 + LCol * (LSize + LGap);
    var LY := LPanel.Top + 48 + LRow * (LCellH + LGap);
    var LAvR := RectF(LX, LY, LX + LSize, LY + LSize);

    // 히트영역은 아바타 + 이름 전체(더 큰 클릭 타깃)
    FAvatarRects.Add(RectF(LX, LY, LX + LSize, LY + LCellH));

    var LBmp := FRoster.Pool[I];
    Canvas.DrawBitmap(LBmp, RectF(0, 0, LBmp.Width, LBmp.Height), LAvR, 1, False);

    // 현재 내 아바타=금색 / 호버=흰 강조 / 다른 자리 사용 중=회색
    var LIsMine := (I = FSeatAvatar[spBottom]) or (I = FHumanAvatarIdx);
    var LUsedByOther := False;
    for var LP := spTop to spRight do
    begin
      if (LP <> spBottom) and (FSeatAvatar[LP] = I) then
      begin
        LUsedByOther := True;
        Break;
      end;
    end;

    if LIsMine then
    begin
      Canvas.StrokeRound(LAvR, 10, $FFFFD54A, 3);
    end
    else
    if IsHot(FAvatarRects[I]) then
    begin
      Canvas.StrokeRound(LAvR, 10, TAlphaColors.White, 2);
    end
    else
    if LUsedByOther then
    begin
      Canvas.StrokeRound(LAvR, 10, $80B0B0B0, 2);
    end;

    // 캐릭터 이름(현재 내 아바타는 금색 굵게)
    var LNameColor: TAlphaColor := $FFCFD6C8;
    if LIsMine then
    begin
      LNameColor := TAlphaColors.Gold;
    end;

    DrawLabel(RectF(LX - 6, LAvR.Bottom + 1, LX + LSize + 6, LAvR.Bottom + LNameH), AvatarName(I), LNameColor, 12, LIsMine);
  end;
end;

// 하단 바: 게임레벨(표시 전용)·일시정지·자동·소리·게임속도를 항상 고정 표시 + 크레딧
// (하단 진행 메시지 박스는 제거 — 진행 메시지는 일단 숨김)
// 렌더 본문은 Gostop.Board.Render.ControlBar(TControlBarRender)로 분리됨. 여기서는 표시값을 모델로 뽑아
// 넘기고(게임레벨 라벨은 보드 상수로 계산), 돌려받은 히트 rect 를 필드에 보관(MouseDown 이 소비).
procedure TGostopBoard.DrawControlBar;
begin
  // 게임레벨 표시 문자열(난이도 라벨 또는 'Lv.N') — AI 난이도 상수를 아는 보드에서 계산한다.
  var LLevelText := '';
  for var LI := 0 to High(AI_SKILL_VALUES) do
  begin
    if AI_SKILL_VALUES[LI] = FConfig.AiSkill then
    begin
      LLevelText := AI_SKILL_LABELS[LI];
      Break;
    end;
  end;

  if LLevelText = '' then
  begin
    LLevelText := Format('Lv.%d', [FConfig.AiSkill]);
  end;

  var LAudio := TGostopAudio.Instance;
  var LModel := Default(TControlBarModel);
  LModel.Width := Width;
  LModel.Spectator := FSpectator;
  LModel.LevelText := LLevelText;
  LModel.Paused := FPaused;
  LModel.HasHuman := FHumanIndex >= 0;
  LModel.AutoPlay := FAutoPlay;
  LModel.GameSpeed := FGameSpeed;
  LModel.Muted := LAudio.Muted;
  LModel.Volume := LAudio.Volume;
  LModel.MousePos := FMousePos;
  // 내 프로필: 아바타 + 총전적·승률. 프로필은 '나' 정보이므로 관전 여부와 무관하게 내가 고른
  // 아바타(FHumanAvatarIdx)를 쓴다(관전 시 하단석은 AI라 그걸 쓰면 안 됨).
  LModel.AvatarBmp := NormalAvatarBitmap(FHumanAvatarIdx);
  LModel.Wins := FConfig.Wins;
  LModel.Losses := FConfig.Losses;
  LModel.WinRate := FConfig.WinRate;
  LModel.Deaths := FProfile.Deaths4p;   // '죽음' = 4인에서 죽은 횟수(오링됨과 별개)
  LModel.GwangSales := FConfig.GwangSaleCount;
  // 호버 판정용 입력 가능 상태(IsHot 과 동일 조건 — 애니 중이면 호버 끔)
  LModel.InputEnabled := (not Assigned(FTurnAnim)) and (not FDealing) and (not FShuffling) and (not FReplacing);

  var LHit := TControlBarRender.Draw(Canvas, LModel);

  // 로고 마크: 타이틀과 동일한 화투 3장(고도리) 미니 부채꼴을 실제 카드 이미지로 그린다.
  var LMark := LHit.LogoMark;
  var LMCx := (LMark.Left + LMark.Right) / 2;
  var LMCy := (LMark.Top + LMark.Bottom) / 2;
  var LLW := 17.0;
  var LLH := 26.0;
  DrawCardRotated(LMCx - 7, LMCy + 1, LLW, LLH, -16, 'february_tane', False);
  DrawCardRotated(LMCx + 7, LMCy + 1, LLW, LLH, 16, 'august_tane', False);
  DrawCardRotated(LMCx, LMCy, LLW, LLH, 0, 'april_tane', False);

  FCreditRect := LHit.Logo;   // 로고가 GitHub 링크를 겸한다
  FHomeRect := LHit.Home;
  FBtnPauseBar := LHit.Pause;
  FBtnAutoBar := LHit.Auto;
  FMuteRect := LHit.Mute;
  FVolTrackRect := LHit.VolTrack;
  FSpeedRect := LHit.Speed;
  FSpeedResetRect := LHit.SpeedReset;
end;

// 속도 슬라이더 트랙 X좌표 → 배속(0.5~2.0, 0.1 단위) 적용
procedure TGostopBoard.SetSpeedFromX(const AX: Single);
begin
  var LLeft := FSpeedRect.Left + 8;
  var LRight := FSpeedRect.Right - 8;
  if LRight <= LLeft then
  begin
    Exit;
  end;

  var LT := EnsureRange((AX - LLeft) / (LRight - LLeft), 0, 1);
  FGameSpeed := Round((0.5 + LT * 1.5) * 10) / 10;
  FAiTimer.Interval := Round(650 / FGameSpeed);
  Repaint;
end;

// 볼륨 슬라이더 트랙 X좌표 → 볼륨(0~1) 적용
procedure TGostopBoard.SetVolumeFromX(const AX: Single);
begin
  var LLeft := FVolTrackRect.Left + 8;
  var LRight := FVolTrackRect.Right - 8;
  if LRight <= LLeft then
  begin
    Exit;
  end;

  TGostopAudio.Instance.Volume := EnsureRange((AX - LLeft) / (LRight - LLeft), 0, 1);
  Repaint;
end;

// 설정 IO(gostop.ini)는 Gostop.Board.SettingsStore 로 이관됨. 보드는 어떤 값을 지속하는지만 알고
// (아래 UI 필드 ↔ TBoardUISettings 매핑), 파일 경로·INI 키·섹션 지식은 스토어가 소유한다.

// INI에서 설정 로드(없으면 현재값 유지)
procedure TGostopBoard.LoadSettings;
begin
  var LUI: TBoardUISettings;
  LUI.Avatar := FHumanAvatarIdx;
  LUI.GameSpeed := FGameSpeed;
  LUI.Volume := TGostopAudio.Instance.Volume;
  LUI.Muted := TGostopAudio.Instance.Muted;

  TSettingsStore.Load(FConfig, LUI);

  FHumanAvatarIdx := LUI.Avatar;
  FGameSpeed := LUI.GameSpeed;
  TGostopAudio.Instance.Volume := LUI.Volume;
  TGostopAudio.Instance.Muted := LUI.Muted;
  FAiTimer.Interval := Round(650 / FGameSpeed);
end;

// 설정을 INI에 저장(변경 시마다 호출)
procedure TGostopBoard.SaveSettings;
begin
  var LUI: TBoardUISettings;
  LUI.Avatar := FHumanAvatarIdx;
  LUI.GameSpeed := FGameSpeed;
  LUI.Volume := TGostopAudio.Instance.Volume;
  LUI.Muted := TGostopAudio.Instance.Muted;

  TSettingsStore.Save(FConfig, LUI);
end;

// 프로필(DB) — FProfile이 권위, 아래로 기존 런타임 필드에 미러 동기화(기존 코드 무수정 유지).
function TGostopBoard.GetHasProfile: Boolean;
begin
  Result := FProfile.IsSet;
end;

procedure TGostopBoard.SyncProfileToRuntime;
begin
  if FProfile.AvatarIndex >= 0 then
  begin
    FHumanAvatarIdx := FProfile.AvatarIndex;
  end;

  FConfig.Nickname := FProfile.Nickname;
  FConfig.Wins := FProfile.Wins;
  FConfig.Losses := FProfile.Losses;
  FConfig.KillCount := FProfile.Kills;
  FConfig.RefillCount := FProfile.Refills;
  FConfig.GwangSaleCount := FProfile.GwangSales;
end;

procedure TGostopBoard.LoadProfileFromDb;
begin
  if TGostopData.IsOpen then
  begin
    FProfile := TGostopData.LoadProfile;
    SyncProfileToRuntime;
  end;
end;

// 사람(하단) 프로필 전적을 DB에 누적하고 런타임 미러(FProfile·FConfig)를 즉시 갱신한다.
// 판 종료·광팔기·죽음·오링 시점에서 호출한다(관전 판정은 호출부 몫).
procedure TGostopBoard.BumpProfileStats(const AWins, ALosses, ANagaris, ADeaths4p, AGwangSales, AKills, ARefills: Integer);
begin
  if not TGostopData.IsOpen then
  begin
    Exit;
  end;

  TGostopData.BumpStats(AWins, ALosses, ANagaris, ADeaths4p, AGwangSales, AKills, ARefills);
  LoadProfileFromDb;   // 도넛·컨트롤바 통계가 곧바로 최신값을 읽도록 미러 재적재

  // 이번 정산으로 상대를 새로 오링시켰으면(AKills>0) 현재 게임 난이도에 해당하는 훈장도 함께 적립하고,
  // 내 아바타의 메달 표시를 즉시 갱신한다(다음 판까지 기다리지 않고 이번 판에서 바로 보이도록).
  // 팝업 연출은 여기서 바로 띄우지 않는다 — 결산창(자식 컨트롤)이 캔버스 애니 위에 항상 그려져 가려지므로,
  // 결산창이 닫히고 화면이 비는 다음판 시작(SetupAgentsAndEngine)까지 미뤄서 재생한다.
  if AKills > 0 then
  begin
    var LMedalType := AiSkillToMedalType(FAiSkill);
    TGostopData.BumpAllInCount(LMedalType, AKills);
    FProfile := TGostopData.LoadProfile;

    var LNewCount := FProfile.AllInCountEasy;
    case LMedalType of
      bmtSilver:
        LNewCount := FProfile.AllInCountNormal;
      bmtGold:
        LNewCount := FProfile.AllInCountHard;
    end;

    FPendingMedalPopup := True;
    FPendingMedalType := LMedalType;
    FPendingMedalCount := LNewCount;
  end;

  FAvatarActors[spBottom].SetMedalCounts(FProfile.AllInCountEasy, FProfile.AllInCountNormal, FProfile.AllInCountHard);
end;

// AI 난이도(30/50/70/100)를 3단 훈장 등급으로 매핑한다: 병아리=동, 선수·타짜=은, 신의손=금.
function TGostopBoard.AiSkillToMedalType(const AAiSkill: Integer): TBadgeMedalType;
begin
  if AAiSkill <= AI_SKILL_VALUES[0] then
  begin
    Result := bmtBronze;
  end
  else
  if AAiSkill <= AI_SKILL_VALUES[2] then
  begin
    Result := bmtSilver;
  end
  else
  begin
    Result := bmtGold;
  end;
end;

// 테스트용: 아직 파산하지 않은 상대(사람 제외) 한 명을 골라 즉시 파산(오링) 처리한다.
// 실제 오링과 동일하게 '오링시킴' 전적·현재 난이도 훈장을 적립하므로, 다음판 진입 시 BeginSeatReplacement가
// 이 좌석을 파산으로 인식해 새 도전자 등장 애니를 자연스럽게 재생한다.
procedure TGostopBoard.DebugForceBankruptOpponent;
begin
  if FSpectator then
  begin
    Exit;
  end;

  var LTarget := spTop;
  var LFound := False;
  for var LPos in ActivePhysicalSeats do
  begin
    if (LPos <> spBottom) and (FLedger.Money[LPos] > 0) then
    begin
      LTarget := LPos;
      LFound := True;
      Break;
    end;
  end;

  if not LFound then
  begin
    Exit;   // 이미 전원 파산 상태
  end;

  FLedger.Money[LTarget] := 0;
  BumpProfileStats(0, 0, 0, 0, 0, 1, 0);   // 오링시킴 +1(현재 난이도 훈장도 함께 적립)
end;

procedure TGostopBoard.ReloadProfile;
begin
  LoadProfileFromDb;
  Repaint;
end;

// 설정을 반영한 점수 옵션
function TGostopBoard.CfgScore: TScoreOptions;
begin
  Result := FConfig.ToScore;
end;

function TGostopBoard.CfgRules: TRuleSet;
begin
  Result := FConfig.ToRules;
end;

function TGostopBoard.CfgDeckOptions: TDeckOptions;
begin
  Result := FConfig.ToDeckOptions;
end;

// 새게임(설정) 다이얼로그를 띄운다(최초 1회 생성). 인원수·난이도·아바타 선택은 콜백으로 보드가
// 처리하고, 현재 선택값은 라이브 접근자로 넘겨 다이얼로그가 매 프레임 강조한다. 아바타 '변경'은 이
// 다이얼로그를 숨기고 보드가 그리는 아바타 피커를 연다(교대 표시라 z-order 안 겹침). 재개(피커 후)도 이걸로.
procedure TGostopBoard.ShowSettingsDialog;
begin
  if FSettingsDlg = nil then
  begin
    FSettingsDlg := TSettingsDialog.Create(Self);   // Owner=보드(자동 해제)
    FSettingsDlg.Parent := Self;                     // Parent 먼저 지정
    FSettingsDlg.Align := TAlignLayout.Contents;     // 보드 전체를 덮는 모달 오버레이
  end;

  LoadAvatarPool;
  FRoster.EnsureSkillPool;   // 난이도 아이콘 풀(설정 다이얼로그 표시용)

  var LModel: TSettingsModel;
  LModel.ModeLabels := [GAME_MODE_LABELS[2], GAME_MODE_LABELS[3], GAME_MODE_LABELS[4]];
  LModel.SkillLabels := [AI_SKILL_LABELS[0], AI_SKILL_LABELS[1], AI_SKILL_LABELS[2], AI_SKILL_LABELS[3]];
  LModel.SkillValues := [AI_SKILL_VALUES[0], AI_SKILL_VALUES[1], AI_SKILL_VALUES[2], AI_SKILL_VALUES[3]];
  LModel.AvatarPool := FRoster.Pool;
  LModel.SkillPool := FRoster.SkillPool;

  LModel.CurCount :=
    function: Integer
    begin
      Result := FSetupCount;
    end;
  LModel.CurSkill :=
    function: Integer
    begin
      Result := FConfig.AiSkill;
    end;
  LModel.CurAvatarIdx :=
    function: Integer
    begin
      Result := FHumanAvatarIdx;
    end;

  LModel.OnCount :=
    procedure(ACount: Integer)
    begin
      FSetupCount := ACount;
      Repaint;
    end;
  LModel.OnSkill :=
    procedure(ASkill: Integer)
    begin
      FConfig.AiSkill := ASkill;
      FConfig.SyncMoneyPerPoint;   // 점당 금액은 게임 레벨에 자동 연동
      SaveSettings;
      Repaint;
    end;
  LModel.OnAvatarClick :=
    procedure
    begin
      // 아바타 피커를 연다 — 이 다이얼로그는 숨고, 보드가 피커를 그린다(선택 후 다시 뜸)
      FSettingsDlg.Visible := False;
      LoadAvatarPool;
      if FRoster.Pool.Count > 0 then
      begin
        FAvatarPicking := True;
      end;

      Repaint;
    end;
  LModel.OnCancel :=
    procedure
    begin
      FSettingsDlg.Visible := False;   // 타이틀로 복귀
      Repaint;
    end;
  LModel.OnNext :=
    procedure
    begin
      FSettingsDlg.Visible := False;
      OpenMatchSetup(FSetupCount);
    end;

  FSettingsDlg.Present(LModel);
end;

// 아바타 인덱스 → 실명풍 이름(범위 밖이면 빈 문자열)
function TGostopBoard.AvatarName(const AIndex: Integer): string;
begin
  Result := TGostopCharacters.NameOf(AIndex);
end;

// 캐릭터 능력치 조회(0=수읽기, 1=침착, 2=배짱, 3=욕심, 4=운). 범위 밖 아바타는 평균 20
// 판별 운 굴림: 캐릭터 운 스탯 ×2 ± 15 (5~99). 새 판마다 호출
procedure TGostopBoard.RollSeatLuck;
begin
  for var LP := spTop to spRight do
  begin
    var LStat := TGostopCharacters.StatOf(FSeatAvatar[LP], 4);   // 4 = 운 스탯
    FSeatLuckRoll[LP] := EnsureRange(LStat * 2 + Random(31) - 15, 5, 99);
  end;
end;

// 자리의 표시 이름: 아래=나(닉네임, 관전이 아닐 때), 그 외/관전=아바타 이름(폴백: 자리 라벨)
function TGostopBoard.SeatDisplayName(const APos: TSeatPos): string;
begin
  if (APos = spBottom) and (not FSpectator) then
  begin
    Result := FConfig.Nickname;
    Exit;
  end;

  Result := AvatarName(FSeatAvatar[APos]);
  if Result <> '' then
  begin
    Exit;
  end;

  case APos of
    spTop:
      begin
        Result := 'P1';
      end;
    spLeft:
      begin
        Result := 'P2';
      end;
    spBottom:
      begin
        Result := 'P3';
      end;
  else
    begin
      Result := 'P4';
    end;
  end;
end;

// 설정 행들이 아직 안 쓰는 아바타 하나를 무작위로 고른다(사람 아바타 포함 중복 회피)
function TGostopBoard.PickUnusedAvatar: Integer;
begin
  LoadAvatarPool;
  if FRoster.Pool.Count = 0 then
  begin
    Exit(-1);
  end;

  Result := Random(FRoster.Pool.Count);
  var LGuard := 0;
  while LGuard < FRoster.Pool.Count do
  begin
    var LUsed := Result = FHumanAvatarIdx;
    for var R := 0 to FSetupCount - 1 do
    begin
      if FSlot.Target[R] = Result then
      begin
        LUsed := True;
      end;
    end;

    if not LUsed then
    begin
      Exit;
    end;

    Result := (Result + 1) mod FRoster.Pool.Count;
    Inc(LGuard);
  end;
end;

// 현재 인원수 기준 실제로 쓰이는 물리 좌석 목록(항상 위·아래, 3인+좌, 4인+우)
function TGostopBoard.ActivePhysicalSeats: TArray<TSeatPos>;
begin
  Result := TSeatMapping.ActiveSeats(FPlayerCount);
end;

// 오링 교체용 신규 아바타 하나를 고른다(사람·현재 착석 중인 모든 아바타 + 이번에 같이 교체되는 다른 좌석 회피)
function TGostopBoard.PickReplacementAvatar(const AExtraExclude: Integer): Integer;
begin
  LoadAvatarPool;
  if FRoster.Pool.Count = 0 then
  begin
    Exit(-1);
  end;

  Result := Random(FRoster.Pool.Count);
  var LGuard := 0;
  while LGuard < FRoster.Pool.Count do
  begin
    var LUsed := (Result = FHumanAvatarIdx) or (Result = AExtraExclude);
    for var LP := spTop to spRight do
    begin
      if FSeatAvatar[LP] = Result then
      begin
        LUsed := True;
      end;
    end;

    if not LUsed then
    begin
      Exit;
    end;

    Result := (Result + 1) mod FRoster.Pool.Count;
    Inc(LGuard);
  end;
end;

// 좌석 패널 안에서 아바타가 그려지는 정확한 사각형(패널 렌더·등장 애니 공용 — 도착 지점 일치 보장)
function TGostopBoard.SeatAvatarRect(const APos: TSeatPos): TRectF;
const
  AV_INSET = 2.0;   // 카드의 둥근 모서리를 침범하지 않을 만큼만 띄운다
begin
  // 아바타는 카드 상단을 가로로 꽉 채운다. 원본이 정사각형(128x128)이므로 높이 = 폭.
  // 예전에는 카드 안에 60x60 네모 상자를 따로 두고 그 안에 그려 아바타가 작아 보였다.
  var LBox := PlayerPanelRect(APos);
  var LSize := LBox.Width - AV_INSET * 2;
  Result := RectF(LBox.Left + AV_INSET, LBox.Top + AV_INSET,
    LBox.Right - AV_INSET, LBox.Top + AV_INSET + LSize);
end;

// 오링(파산)된 상대 자리를 새 캐릭터로 교체(최대 동시 2명). 없으면 즉시 다음 판 진행.
// 진행·렌더는 TSeatEntranceAnimation(애니 매니저)이 맡고, 등장이 끝나면 OnDone 에서 매치 필드를
// 리셋하고 다음 판을 시작한다(도메인은 보드가 처리 — 애니는 시각 연출만).
procedure TGostopBoard.BeginSeatReplacement(const AStartPos: TSeatPos);
var
  LBroke: TArray<TSeatPos>;      // 클로저가 캡처하므로 var 블록에 둔다
  LNewAvatars: TArray<Integer>;  // 클로저가 캡처
  LStartPos: TSeatPos;           // 클로저가 캡처
begin
  LBroke := nil;
  for var LPos in ActivePhysicalSeats do
  begin
    if (LPos <> spBottom) and (FLedger.Money[LPos] <= 0) then
    begin
      LBroke := LBroke + [LPos];
      if Length(LBroke) >= 2 then
      begin
        Break;   // 동시 교체는 최대 2명(나머지는 다음 기회에)
      end;
    end;
  end;

  if Length(LBroke) = 0 then
  begin
    NewGame(FPlayerCount, FAiSkill, AStartPos, False);
    Exit;
  end;

  LStartPos := AStartPos;
  SetLength(LNewAvatars, Length(LBroke));
  var LExtra := -1;
  for var I := 0 to High(LBroke) do
  begin
    LNewAvatars[I] := PickReplacementAvatar(LExtra);
    LExtra := LNewAvatars[I];
    FSeatAvatar[LBroke[I]] := -1;   // 등장 전까지 자리 비움(패널에 이전 아바타 안 보이게)
  end;

  // 등장 애니에 넘길 시각 스냅샷(도착 좌석 사각형·비트맵·등장 방향) — 게임 상태 비의존
  var LEntrants: TArray<TSeatEntrant>;
  SetLength(LEntrants, Length(LBroke));
  for var I := 0 to High(LBroke) do
  begin
    LEntrants[I].Target := SeatAvatarRect(LBroke[I]);
    LEntrants[I].FromLeft := (Length(LBroke) = 2) and (I = 0);   // 2명 중 첫 번째만 왼쪽에서
    LEntrants[I].Bmp := nil;
    if Assigned(FRoster.Pool) and (LNewAvatars[I] >= 0) and (LNewAvatars[I] < FRoster.Pool.Count) then
    begin
      LEntrants[I].Bmp := FRoster.Pool[LNewAvatars[I]];
    end;
  end;

  FReplacing := True;
  var LAnim := TSeatEntranceAnimation.Create(LocalRect, LEntrants);
  LAnim.OnDone :=
    procedure
    begin
      // 등장 완료 — 신규 캐릭터 확정(아바타·시드머니·난이도·전적 리셋) 후 다음 판 진행.
      for var I := 0 to High(LBroke) do
      begin
        var LPos := LBroke[I];
        FSeatAvatar[LPos] := LNewAvatars[I];
        FSeatSkill[LPos] := FConfig.AiSkill;   // 휴먼 제외 전원 동일 게임 레벨 유지
        FLedger.Money[LPos] := FConfig.SeedMoney;
        FLedger.Wins[LPos] := 0;
        FLedger.Losses[LPos] := 0;
        FLedger.GaveUpLast[LPos] := False;
      end;

      FReplacing := False;
      NewGame(FPlayerCount, FAiSkill, LStartPos, False);
    end;

  FAnimMgr.Add(LAnim);
  TGostopAudio.Instance.Play('sfx_negotiate');
  Repaint;
end;

// 대전 설정 열기: 기본 시트(마지막 행=나), AI 행 슬롯머신 스핀 시작
procedure TGostopBoard.OpenMatchSetup(const ACount: Integer);
begin
  FSetupCount := EnsureRange(ACount, 2, 4);
  LoadAvatarPool;
  FSetupHumanRow := FSetupCount - 1;   // 마지막 시트가 나(관전 모드로 전원 AI 가능)
  FSlot.Clear;
  ShowMatchSetupDialog;
  FSlot.Spin(FSetupCount, FSetupHumanRow);
end;

// 대전 설정 다이얼로그를 띄운다(최초 1회 생성). 표시 행·관전 상태는 라이브 접근자로, 버튼은 콜백으로.
procedure TGostopBoard.ShowMatchSetupDialog;
begin
  if FMatchSetupDlg = nil then
  begin
    FMatchSetupDlg := TMatchSetupDialog.Create(Self);   // Owner=보드(자동 해제)
    FMatchSetupDlg.Parent := Self;                       // Parent 먼저 지정
    FMatchSetupDlg.Align := TAlignLayout.Contents;       // 보드 전체를 덮는 모달 오버레이
  end;

  var LModel: TMatchSetupModel;
  LModel.Title := Format('대전 설정 — %s (%d인)', [GAME_MODE_LABELS[FSetupCount], FSetupCount]);
  LModel.Count := FSetupCount;
  LModel.RowInfo :=
    function(ARow: Integer): TMatchRowInfo
    begin
      Result := MatchRowInfo(ARow);
    end;
  LModel.IsSpectator :=
    function: Boolean
    begin
      Result := FSetupHumanRow < 0;
    end;
  LModel.OnSpin :=
    procedure
    begin
      FSlot.Spin(FSetupCount, FSetupHumanRow);
      Repaint;
    end;
  LModel.OnWatch :=
    procedure
    begin
      ToggleSpectator;
    end;
  LModel.OnStart :=
    procedure
    begin
      FMatchSetupDlg.Visible := False;
      StartMatchFromSetup;
    end;
  LModel.OnCancel :=
    procedure
    begin
      FMatchSetupDlg.Visible := False;
      FSlot.Stop;
      Repaint;
    end;

  FMatchSetupDlg.Present(LModel);
end;

// 한 좌석 행의 라이브 표시 데이터(릴 아바타·이름·휴먼 여부) — 다이얼로그가 매 프레임 호출한다.
function TGostopBoard.MatchRowInfo(const ARow: Integer): TMatchRowInfo;
begin
  Result.IsHuman := ARow = FSetupHumanRow;
  var LAvIdx := FSlot.Disp[ARow];
  if Result.IsHuman then
  begin
    LAvIdx := FHumanAvatarIdx;
    Result.Name := '나';
  end
  else
  begin
    Result.Name := AvatarName(LAvIdx);
    if FSlot.Spinning[ARow] then
    begin
      Result.Name := Result.Name + ' …';
    end;
  end;

  Result.AvatarBmp := nil;
  if Assigned(FRoster.Pool) and (LAvIdx >= 0) and (LAvIdx < FRoster.Pool.Count) then
  begin
    Result.AvatarBmp := FRoster.Pool[LAvIdx];
  end;
end;

// 관전 모드 토글: 켜면 내 시트도 AI로 채워 슬롯을 다시 돌리고, 끄면 마지막 시트를 내 자리로 복귀.
procedure TGostopBoard.ToggleSpectator;
begin
  if FSetupHumanRow >= 0 then
  begin
    var LOld := FSetupHumanRow;
    FSetupHumanRow := -1;
    FSlot.Spin(FSetupCount, FSetupHumanRow, LOld);
  end
  else
  begin
    FSetupHumanRow := FSetupCount - 1;
    FSlot.ClearRow(FSetupHumanRow);   // 내 자리가 된 행의 릴·타깃 비움
  end;

  Repaint;
end;

// 슬롯머신 릴 본문(스핀 시작·틱·감속·착지)은 TSlotSpin(중첩 클래스)으로 이관.

// 시트 행 → 물리 위치 매핑 계산(내 시트=아래, 나머지는 위→좌→우 순. 관전은 기본 배치)
// 설정 확정 → 자리별 아바타·난이도 반영 후 매치 시작
procedure TGostopBoard.StartMatchFromSetup;
begin
  FSlot.SettleAll;   // 릴 정지 확정(남은 릴은 즉시 타깃에 착지)
  FSpectator := FSetupHumanRow < 0;
  // 시트 행 → 물리 위치 매핑(내 시트=아래, 나머지 위→좌→우. 관전은 기본 배치)
  FRowPos := TSeatMapping.RowPositions(FSetupCount, FSetupHumanRow);

  // 사람 아바타 확정(미선택이면 랜덤)
  if (FHumanAvatarIdx < 0) and Assigned(FRoster.Pool) and (FRoster.Pool.Count > 0) then
  begin
    FHumanAvatarIdx := Random(FRoster.Pool.Count);
  end;

  for var R := 0 to FSetupCount - 1 do
  begin
    var LPos := FRowPos[R];
    if R = FSetupHumanRow then
    begin
      FSeatAvatar[LPos] := FHumanAvatarIdx;
      FSeatSkill[LPos] := FConfig.AiSkill;
    end
    else
    begin
      FSeatAvatar[LPos] := FSlot.Target[R];
      // AI 난이도는 '새게임' 단계에서 정한 게임 레벨(FConfig.AiSkill)을 모든 AI 좌석이 동일하게 사용
      FSeatSkill[LPos] := FConfig.AiSkill;
    end;
  end;

  NewGame(FSetupCount, FConfig.AiSkill);
end;

{$IFDEF SIMULATOR}
function TGostopBoard.StartReplayFromFile(const APath: string): Boolean;
begin
  Result := SimLoadReplay(APath);
  if not Result then
  begin
    Exit;
  end;

  var LRec := SimReplayRecord;
  var LCount := EnsureRange(LRec.PlayerCount, 2, 3);   // 재생은 2/3인만(4인 미기록)

  FReplayActive := True;
  FReplayPath := APath;           // 반복재생 재시작용
  FReplayRestartPending := False;
  FReplayAiTakeover := False;     // 매 재생 시작 시 리셋(쇼당 지점에서 다시 켠다)
  FReplayAllowShodang := SameText(LRec.TargetSituation, '쇼당');   // 쇼당 레코드면 쇼당 UI 발동 허용
  FSpectator := True;             // 관전(사람 없음, 전 시트 리플레이 에이전트)
  FSetupHumanRow := -1;
  FSetupCount := LCount;
  FConfig.AiSkill := LRec.AiSkill;
  FHumanAvatarIdx := -1;

  // 관전 좌석 배치 + 자리별 난이도(에이전트는 리플레이로 교체되나 표시·운 계산 필드는 채워 둔다)
  FRowPos := TSeatMapping.RowPositions(LCount, -1);
  for var R := 0 to LCount - 1 do
  begin
    FSeatSkill[FRowPos[R]] := LRec.AiSkill;
  end;

  FSeatAvatar[spBottom] := -1;   // NewGame이 AssignAvatars로 아바타를 채우도록 유도
  NewGame(LCount, LRec.AiSkill);
end;

// 반복재생: 같은 레코드를 처음부터 다시 재생한다(재생 큐 커서 리셋 + 덱 재주입은 StartReplayFromFile이 처리).
procedure TGostopBoard.RestartReplay;
begin
  if FReplayPath <> '' then
  begin
    StartReplayFromFile(FReplayPath);
  end;
end;
{$ENDIF}

// 타이틀 메뉴(게임 없음 상태): 로고 + 이어하기/새게임/끝내기 3버튼
procedure TGostopBoard.DrawTitleMenu;
begin
  var LMidX := Width / 2;

  // 장식: 고도리 3장(매조·흑싸리·공산 열끗) 부채꼴
  var CS := CardSize;
  var LCW := CS.Width * 1.2;
  var LCH := CS.Height * 1.2;
  var LCY := Height * 0.27;
  DrawCardRotated(LMidX - LCW * 1.0, LCY + 10, LCW, LCH, -16, 'february_tane', False);
  DrawCardRotated(LMidX + LCW * 1.0, LCY + 10, LCW, LCH, 16, 'august_tane', False);
  DrawCardRotated(LMidX, LCY, LCW, LCH, 0, 'april_tane', False);

  // 타이틀(그림자 + 금색)
  TGostopFonts.Apply(Canvas, 56);
  Canvas.Fill.Kind := TBrushKind.Solid;
  Canvas.Fill.Color := $C0000000;
  Canvas.FillText(RectF(3, Height * 0.40 + 3, Width + 3, Height * 0.40 + 75), '루미 고스톱',
    False, 1, [], TTextAlign.Center, TTextAlign.Center);
  Canvas.Fill.Color := TAlphaColors.Gold;
  Canvas.FillText(RectF(0, Height * 0.40, Width, Height * 0.40 + 72), '루미 고스톱',
    False, 1, [], TTextAlign.Center, TTextAlign.Center);
  DrawLabel(RectF(0, Height * 0.40 + 74, Width, Height * 0.40 + 100), '- 둘 부터 넷 까지. 정통 고스톱 -', $FFD8E0D0, 15);

  // 메뉴 버튼: 1행=이어하기·새게임·끝내기, 2행=프로필 설정·프로그램정보
  // 프로필 미설정이면 새게임·이어하기 비활성(프로필을 먼저 설정해야 게임 가능).
  var LBW := 170.0;
  var LBH := 56.0;
  var LGap := 24.0;
  var LRowGap := 16.0;
  var LBY := Height * 0.62;
  var LBY2 := LBY + LBH + LRowGap;
  var LProfileSet := HasProfile;

  FBtnMenuContinue := DrawStdButton(RectF(LMidX - LBW * 1.5 - LGap, LBY, LMidX - LBW * 0.5 - LGap, LBY + LBH),
    '이어하기', dbkAccent, LProfileSet and CanResumeMatch, 19);
  FBtnMenuNew := DrawStdButton(RectF(LMidX - LBW * 0.5, LBY, LMidX + LBW * 0.5, LBY + LBH), '새게임', dbkPrimary, LProfileSet, 19);
  FBtnMenuExit := DrawStdButton(RectF(LMidX + LBW * 0.5 + LGap, LBY, LMidX + LBW * 1.5 + LGap, LBY + LBH), '끝내기', dbkDanger, True, 19);

  FBtnMenuProfile := DrawStdButton(RectF(LMidX - LBW - LGap * 0.5, LBY2, LMidX - LGap * 0.5, LBY2 + LBH), '프로필 설정', dbkPrimary, True, 16);
  FBtnMenuInfo := DrawStdButton(RectF(LMidX + LGap * 0.5, LBY2, LMidX + LBW + LGap * 0.5, LBY2 + LBH), '프로그램정보', dbkNeutral, True, 16);
end;

// 타이틀 화면 '프로그램정보' 버튼의 오버레이 다이얼로그: 버전 + 오픈소스 출처 + 저작권
// 참여 자리의 정보 패널 일괄 그리기(선 뽑기·딜·플레이 공용)
procedure TGostopBoard.DrawPanels;
begin
  DrawPlayerPanel(spTop);
  DrawPlayerPanel(spBottom);
  if FPlayerCount >= 3 then
  begin
    DrawPlayerPanel(spLeft);
  end;

  if FPlayerCount >= 4 then
  begin
    DrawPlayerPanel(spRight);
  end;
end;

procedure TGostopBoard.DrawPlayerPanel(const APos: TSeatPos);
begin
  FRoster.GenerateFallbacks;   // 절차 생성 폴백 얼굴(지연 1회)

  // 참가자 식별(선 뽑기·딜 단계 등 게임 생성 전엔 -1)
  var LIdx := -1;
  if FGame <> nil then
  begin
    LIdx := PlayerAtPos(APos);
  end;

  // 라벨: 참가 중이면 이름, 게임 전이면 자리 기본 라벨, 4인 빠진 자리는 선 기준 논리 라벨
  var LLabel := '';
  if LIdx >= 0 then
  begin
    LLabel := FGame.Player(LIdx).Name;
  end
  else
  if FGame = nil then
  begin
    LLabel := SeonPosLabel(APos);
  end
  else
  begin
    LLabel := SeatLabel((Ord(APos) - Ord(FNextStartPos) + 4) mod 4);
  end;

  // 패널 배경
  var LBox := PlayerPanelRect(APos);
  // 현재 차례면 패널을 강조(자리 프레임 대신)
  var LIsCurrent := (FGame <> nil) and (LIdx >= 0) and (LIdx = FGame.Current) and (FGame.Phase = gpPlaying);
  // 관전(4인 빠진 자리)은 회색으로 흐리게
  var LIsSpectator := (FGame <> nil) and (LIdx < 0);
  if LIsCurrent then
  begin
    Canvas.FillRound(LBox, 10, $F03A4A32);          // 현재 차례(밝은 올리브)
    Canvas.StrokeRound(LBox, 10, $FFFFD54A, 3);
  end
  else
  if LIsSpectator then
  begin
    Canvas.FillRound(LBox, 10, $99525A52);          // 관전(회색·흐리게)
    Canvas.StrokeRound(LBox, 10, $22FFFFFF, 1);
  end
  else
  begin
    Canvas.FillRound(LBox, 10, $F0384038);          // 기본(밝은 다크 그린그레이)
    Canvas.StrokeRound(LBox, 10, $50FFFFFF, 1);
  end;

  // 세로형 통일: 아바타 위(가로 중앙) → 정보 아래
  var LAv := SeatAvatarRect(APos);
  var LInfo := RectF(LBox.Left + 8, LAv.Bottom + 6, LBox.Right - 8, LBox.Bottom - 4);

  // 아바타 그리기 — 표정→비트맵 선택은 아바타 액터가 소유(자기완결). 보드는 후보 비트맵만 뽑아 넘긴다.
  var LAvIdx := FSeatAvatar[APos];
  var LNormalBmp: TBitmap := nil;
  var LAngryBmp: TBitmap := nil;
  if Assigned(FRoster.Pool) and (LAvIdx >= 0) and (LAvIdx < FRoster.Pool.Count) then
  begin
    LNormalBmp := FRoster.Pool[LAvIdx];
    if Assigned(FRoster.AngryPool) and (LAvIdx < FRoster.AngryPool.Count) then
    begin
      LAngryBmp := FRoster.AngryPool[LAvIdx];
    end;
  end;

  FAvatarActors[APos].Draw(Canvas, LAv, LNormalBmp, LAngryBmp, FRoster.Fallback[APos]);

  // 훈장 메달(초급=동/중급=은/고급=금, 보유 개수 1개 이상인 것만) — 아바타 좌하단, 현재 크기의 50%
  if APos = spBottom then
  begin
    FAvatarActors[APos].DrawMedals(Canvas, LAv, 16.0);
  end;

  // 아바타가 카드 상단을 그대로 채우므로 예전처럼 네모 테두리를 두르지 않는다
  // (테두리가 있으면 '카드 안의 작은 상자'처럼 보인다)

  if APos = spBottom then
  begin
    FMyAvatarRect := LAv;
  end;

  // 정보 스택(LInfo 기준): 이름 → 머니 → 전적 → 배지
  var LIL := LInfo.Left;
  var LIR := LInfo.Right;
  var LIT := LInfo.Top;

  // 선 배지 — 카드 좌상단 코너(정보와 겹치지 않게). 선은 딜(패 돌리기)보다 먼저 정해지므로
  // FGame이 아직 없어도(4인은 협상 완료 전까지 FGame=nil) 셔플·딜·협상 중엔 이미 표시해야 한다.
  if ((FGame <> nil) or FDealing or FShuffling or FNegotiating) and (LogicalSeatOf(APos) = 0) then
  begin
    // 정사각 영역에 원을 그려야 찌그러지지 않는다(예전엔 24x20 둥근 사각형이라 타원처럼 보였다).
    // 짙은 마룬 바탕 → 빨강 원 → 흰 테두리를 겹쳐 작은 원의 가장자리 계단을 완화(매끈하게).
    const SEON_D = 25.0;
    var LSB := RectF(LBox.Left + 3, LBox.Top + 3, LBox.Left + 3 + SEON_D, LBox.Top + 3 + SEON_D);
    Canvas.FillCircle(LSB, $FF7E1616);
    var LSBIn := LSB;
    LSBIn.Inflate(-1.4, -1.4);
    Canvas.FillCircle(LSBIn, $FFD32F2F);
    Canvas.StrokeCircle(LSB, TAlphaColors.White, 1.4);
    DrawLabel(LSB, '선', TAlphaColors.White, 12);
  end;

  // 1) 이름 — 전체 폭 사용(잘림 방지)
  Canvas.Fill.Color := TAlphaColors.White;
  TGostopFonts.Apply(Canvas, 13);
  Canvas.FillText(RectF(LIL, LIT + 0, LIR - 2, LIT + 20), LLabel,
    False, 1, [], TTextAlign.Leading, TTextAlign.Center);

  // 2) 보유머니 — 우측 정렬
  Canvas.Fill.Color := TAlphaColors.White;
  TGostopFonts.Apply(Canvas, 13);
  Canvas.FillText(RectF(LIL, LIT + 21, LIR - 2, LIT + 39),
    Format('%s원', [FormatFloat('#,##0', FLedger.Money[APos])]), False, 1, [], TTextAlign.Trailing, TTextAlign.Center);

  // 3) 전적 — 승률(%) 표시, 우측 정렬 (운 별점은 숨김 — 내부 로직으로만 작동)
  var LTotalGames := FLedger.Wins[APos] + FLedger.Losses[APos];
  var LRecordText: string;
  if LTotalGames > 0 then
  begin
    var LWinRate := Round(FLedger.Wins[APos] / LTotalGames * 100);
    LRecordText := Format('%d승 %d패 (%d%%)', [FLedger.Wins[APos], FLedger.Losses[APos], LWinRate]);
  end
  else
  begin
    LRecordText := Format('%d승 %d패', [FLedger.Wins[APos], FLedger.Losses[APos]]);
  end;

  Canvas.Fill.Color := $FFB8C4B8;
  TGostopFonts.Apply(Canvas, 11);
  Canvas.FillText(RectF(LIL, LIT + 40, LIR - 2, LIT + 55),
    LRecordText, False, 1, [], TTextAlign.Trailing, TTextAlign.Center);

  // 4) 이번 게임 정보: 점수·고·흔들 배지 / 관전 / 게임 전엔 생략
  if (FGame <> nil) and (LIdx < 0) then
  begin
    Canvas.Fill.Color := $FF8A968A;
    TGostopFonts.Apply(Canvas, 12);
    Canvas.FillText(RectF(LIL, LIT + 57, LIR, LIT + 77), '관전',
      False, 1, [], TTextAlign.Leading, TTextAlign.Center);
    Exit;
  end;

  if (LIdx < 0) or (not Assigned(FEngine)) then
  begin
    Exit;
  end;

  var LScore := FEngine.ScoreOf(LIdx).Total;
  var LGo := FGame.Player(LIdx).GoCount;
  var LShake := FGame.Player(LIdx).ShakeCount;
  var LBX := LIL;
  var LBY := LIT + 57;

  // 점수 배지(항상 표시)
  Canvas.Fill.Color := $FF37474F;
  Canvas.FillRect(RectF(LBX, LBY, LBX + 26, LBY + 20), 5, 5,
    [TCorner.TopLeft, TCorner.TopRight, TCorner.BottomLeft, TCorner.BottomRight], 1);
  DrawLabel(RectF(LBX, LBY, LBX + 26, LBY + 20), Format('%d점', [LScore]), $FFFFE082, 11);
  LBX := LBX + 28;

  // 고 배지
  if LGo > 0 then
  begin
    Canvas.Fill.Color := $FFB35900;
    Canvas.FillRect(RectF(LBX, LBY, LBX + 20, LBY + 20), 5, 5,
      [TCorner.TopLeft, TCorner.TopRight, TCorner.BottomLeft, TCorner.BottomRight], 1);
    DrawLabel(RectF(LBX, LBY, LBX + 20, LBY + 20), Format('%d고', [LGo]), TAlphaColors.White, 11);
    LBX := LBX + 22;
  end;

  // 흔들기 배지
  if LShake > 0 then
  begin
    Canvas.Fill.Color := $FF8E2430;
    Canvas.FillRect(RectF(LBX, LBY, LBX + 24, LBY + 20), 5, 5,
      [TCorner.TopLeft, TCorner.TopRight, TCorner.BottomLeft, TCorner.BottomRight], 1);
    DrawLabel(RectF(LBX, LBY, LBX + 24, LBY + 20), Format('흔%d', [LShake]), TAlphaColors.White, 11);
  end;
end;

procedure TGostopBoard.DrawOpponent(const AGameIndex: Integer; const APos: TSeatPos; const ARegion: TRectF);
begin
  var CS := CardSize;
  var LBackW := CS.Width * 0.5;
  var LBackH := CS.Height * 0.5;
  var LHand := RState.Player(AGameIndex).Hand;
  var LCaptured := RState.Player(AGameIndex).Captured;
  var LHandCount := LHand.Count;
  var LHandStep := LBackW * 0.5;
  var LPanel := PlayerPanelRect(APos);

  case APos of
    spTop, spBottom:
      begin
        // 가로형. P1(위)=패널 오른쪽→카드 왼쪽 / P3자리(아래 관전)=패널 왼쪽→카드 오른쪽
        var LCardsL: Single;
        var LCardsR: Single;
        if APos = spTop then
        begin
          LCardsL := ARegion.Left + 6;
          LCardsR := LPanel.Left - 14;
        end
        else
        begin
          LCardsL := LPanel.Right + 14;
          LCardsR := ARegion.Right - 6;
        end;

        // 손패(뒷면) Y — P1(위)은 자리 맨 위, P3(아래)는 자리 맨 아래
        var LHandY := ARegion.Bottom - LBackH - 8;
        if APos = spTop then
        begin
          LHandY := ARegion.Top + 8;
        end;

        // 먹은패 배치값은 CapturedFanSpec 한 곳에서만 계산한다(좌표 질의와 어긋나지 않도록)
        var LSpecH := CapturedFanSpec(APos, False);

        var LSkipH := -1;
        if Assigned(FGukjinAnim) and (FGukjinAnim.Seat = APos) then
        begin
          LSkipH := FGukjinAnim.PileIndex;
        end;

        DrawCapturedFan(LCaptured, LSpecH.A, LSpecH.B, LSpecH.C, LSpecH.Scale, LSpecH.AnchorEnd,
          FGukjinAsPi[APos], LSkipH);

        // 손패(뒷면) 그리기 — 가로 부채. P1은 우측(패널쪽) 앵커
        var LStep := LHandStep;
        if LHandCount > 1 then
        begin
          var LMax := (LCardsR - LCardsL - LBackW) / (LHandCount - 1);
          if LMax < LStep then
          begin
            LStep := LMax;
          end;
        end;

        var LHandX0 := LCardsL;
        if APos = spTop then
        begin
          LHandX0 := LCardsR - (LBackW + (LHandCount - 1) * LStep);
          if LHandX0 < LCardsL then
          begin
            LHandX0 := LCardsL;
          end;
        end;

        for var I := 0 to LHandCount - 1 do
        begin
          DrawCardRotated(LHandX0 + LBackW / 2 + I * LStep, LHandY + LBackH / 2, LBackW, LBackH, 0, '', True);
        end;
      end;

    spLeft, spRight:
      begin
        // 세로형. P2(왼)=패널 위→카드 아래(90°) / P4(오른)=패널 아래→카드 위(270°)
        var LAng := 90.0;
        var LTop: Single;
        var LBot: Single;
        if APos = spLeft then
        begin
          LTop := LPanel.Bottom + 14;
          LBot := ARegion.Bottom - 6;
        end
        else
        begin
          LAng := 270.0;
          LTop := ARegion.Top + 6;
          LBot := LPanel.Top - 14;
        end;

        // 손패(뒷면) 열. P2(왼)는 손패가 바깥쪽(왼쪽), P4(오른)는 바깥쪽(오른쪽).
        // 먹은패 열 X 는 CapturedFanSpec 이 준다.
        var LColW := ARegion.Right - ARegion.Left;
        var LXHand := ARegion.Left + LColW * 0.30;
        if APos = spRight then
        begin
          LXHand := ARegion.Left + LColW * 0.70;
        end;

        // 손패(뒷면) 세로 부채
        var LStep := LHandStep;
        if LHandCount > 1 then
        begin
          var LMax := (LBot - LTop - LBackW) / (LHandCount - 1);
          if LMax < LStep then
          begin
            LStep := LMax;
          end;
        end;

        // P4(오른)은 패널(아래)에 붙여 아래 앵커
        var LHandY0 := LTop;
        if APos = spRight then
        begin
          LHandY0 := LBot - (LBackW + (LHandCount - 1) * LStep);
          if LHandY0 < LTop then
          begin
            LHandY0 := LTop;
          end;
        end;

        for var I := 0 to LHandCount - 1 do
        begin
          DrawCardRotated(LXHand, LHandY0 + LBackW / 2 + I * LStep, LBackW, LBackH, LAng, '', True);
        end;

        // 먹은패 세로 촘촘 부채. P4는 아래(패널쪽) 앵커 + 그룹 순서 반전(광이 맨 아래)
        // 배치값은 CapturedFanSpec 한 곳에서만 계산한다
        var LSpecV := CapturedFanSpec(APos, False);

        var LSkipV := -1;
        if Assigned(FGukjinAnim) and (FGukjinAnim.Seat = APos) then
        begin
          LSkipV := FGukjinAnim.PileIndex;
        end;

        DrawCapturedFanV(LCaptured, LSpecV.A, LSpecV.B, LSpecV.C, LSpecV.Scale, LSpecV.Angle,
          LSpecV.AnchorEnd, LSpecV.Reverse, LSpecV.BadgeDir, FGukjinAsPi[APos], LSkipV);
      end;
  end;
end;

function TGostopBoard.FloorLayout(const AFloor: TList<THwatuCard>): TArray<TRectF>;
begin
  var LCount := AFloor.Count;
  SetLength(Result, LCount);
  if LCount = 0 then
  begin
    Exit;
  end;

  var CS := CardSize;
  var LRegion := CommonAreaRect;   // 사람(P3) 위까지 확장된 공동영역
  var LOrder := SortedIndices(AFloor);

  // 오른쪽 뒷패 공간 확보(스톡 있을 때만) — 바닥패는 그 왼쪽 영역에 가로 중앙 배치.
  // 4인 협상 전 딜 단계는 아직 FGame(RState)이 없으므로 뒷패가 있다고 보고 공간을 확보한다
  // (플레이 배치와 동일하게 맞춰 딜 카드가 실제 착지 위치로 날아가도록). RState nil 역참조 방지.
  var LState := RState;
  var LHasStock := True;
  if Assigned(LState) then
  begin
    LHasStock := LState.Stock.Count > 0;
  end;

  var LDeckReserve := 0.0;
  if LHasStock then
  begin
    LDeckReserve := CS.Width + 24;
  end;

  var LFloorLeft := LRegion.Left;
  var LFloorRight := LRegion.Right - LDeckReserve;
  var LFloorCX := (LFloorLeft + LFloorRight) / 2;

  var LMonthCount := TDictionary<Integer, Integer>.Create;
  try
    for var LCard in AFloor do
    begin
      var LC := 0;
      LMonthCount.TryGetValue(LCard.Month, LC);
      LMonthCount.AddOrSetValue(LCard.Month, LC + 1);
    end;

    // 슬롯(열) 구성: 같은 월 3장 이상(뻑 등)은 한 열에 겹쳐 쌓고, 나머지는 각자 한 열.
    // (뒤집기 선택 대기 중엔 후보를 명확히 고르도록 겹치지 않게 각자 한 열)
    var LSlots: TArray<TArray<Integer>>;
    for var D := 0 to LCount - 1 do
    begin
      var LMonth := AFloor[LOrder[D]].Month;
      var LStack := (Length(LSlots) > 0) and (D > 0) and (LMonth = AFloor[LOrder[D - 1]].Month)
        and (LMonthCount[LMonth] >= 3) and (not FChoice.FlipActive);
      if LStack then
      begin
        LSlots[High(LSlots)] := LSlots[High(LSlots)] + [LOrder[D]];
      end
      else
      begin
        LSlots := LSlots + [TArray<Integer>.Create(LOrder[D])];
      end;
    end;

    var LStackStep := CS.Width * 0.26;   // 3장+ 겹침 간격
    var LGap := 6.0;                     // 슬롯(열) 사이 간격
    var LRowGap := 10.0;                 // 두 줄 사이 간격
    var LNSlots := Length(LSlots);

    // 슬롯 폭(겹침 반영)
    var LSlotW: TArray<Single>;
    SetLength(LSlotW, LNSlots);
    for var S := 0 to LNSlots - 1 do
    begin
      LSlotW[S] := CS.Width + (Length(LSlots[S]) - 1) * LStackStep;
    end;

    // 행 분배: 바닥이 6장 이상이면 두 줄(앞쪽 슬롯이 윗줄)
    var LRows := 1;
    var LRow0N := LNSlots;
    if LCount >= 6 then
    begin
      LRows := 2;
      LRow0N := (LNSlots + 1) div 2;
    end;

    // 행별 폭 계산
    var LRow0W := 0.0;
    for var S := 0 to LRow0N - 1 do
    begin
      LRow0W := LRow0W + LSlotW[S];
      if S > 0 then
      begin
        LRow0W := LRow0W + LGap;
      end;
    end;

    var LRow1W := 0.0;
    for var S := LRow0N to LNSlots - 1 do
    begin
      LRow1W := LRow1W + LSlotW[S];
      if S > LRow0N then
      begin
        LRow1W := LRow1W + LGap;
      end;
    end;

    // 가용폭에 맞춰 축소 스케일
    var LMaxRowW := Max(LRow0W, LRow1W);
    var LAvailW := (LFloorRight - LFloorLeft) * 0.96;
    var LScale := 1.0;
    if (LMaxRowW > LAvailW) and (LMaxRowW > 0) then
    begin
      LScale := LAvailW / LMaxRowW;
    end;

    var LCW := CS.Width * LScale;
    var LCH := CS.Height * LScale;

    // 세로: 블록을 공동영역 중앙에 둔다(두 줄이면 위·아래 여백이 같아진다)
    var LBlockH := LRows * LCH + (LRows - 1) * LRowGap;
    var LBlockTop := (LRegion.Top + LRegion.Bottom) / 2 - LBlockH / 2;

    for var RowIdx := 0 to LRows - 1 do
    begin
      var LFirst := 0;
      var LLast := LRow0N - 1;
      var LRowW := LRow0W * LScale;
      if RowIdx = 1 then
      begin
        LFirst := LRow0N;
        LLast := LNSlots - 1;
        LRowW := LRow1W * LScale;
      end;

      var LRowTop := LBlockTop + RowIdx * (LCH + LRowGap);
      var LX := LFloorCX - LRowW / 2;
      for var S := LFirst to LLast do
      begin
        for var K := 0 to High(LSlots[S]) do
        begin
          var LReal := LSlots[S][K];
          var LCardX := LX + K * LStackStep * LScale;
          var LCardY := LRowTop + K * 4 * LScale;
          Result[LReal] := RectF(LCardX, LCardY, LCardX + LCW, LCardY + LCH);
        end;

        LX := LX + LSlotW[S] * LScale + LGap;
      end;
    end;
  finally
    LMonthCount.Free;
  end;
end;

function TGostopBoard.CardCenterInFloor(const AFloor: TList<THwatuCard>; const AAssetId: string): TPointF;
begin
  var LLayout := FloorLayout(AFloor);
  for var I := 0 to AFloor.Count - 1 do
  begin
    if AFloor[I].AssetId = AAssetId then
    begin
      Exit(PointF((LLayout[I].Left + LLayout[I].Right) / 2, (LLayout[I].Top + LLayout[I].Bottom) / 2));
    end;
  end;

  var LC := CenterRegion;
  Result := PointF((LC.Left + LC.Right) / 2, (LC.Top + LC.Bottom) / 2);
end;

// IsCapturedAsset/FloorMonthCenter 는 TTurnAnimation(Gostop.Board.Animation.Turn)으로 이동 — 턴 애니 전용.

// 공동 영역(바닥패·뒷패가 놓이는 '판 중앙') 플레이트 — 시트 존과 구분되게 살짝 밝은 톤 + 금 테두리.
// 게임 중에는 바닥패 유무와 무관하게 항상 그린다(PaintGame 이 단계와 관계없이 먼저 호출).
procedure TGostopBoard.DrawCommonArea;
begin
  var LPlate := CommonAreaRect;
  LPlate.Inflate(-6, -4);
  Canvas.FillRound(LPlate, 22, TAlphaColor($10FFFFFF));
  Canvas.StrokeRound(LPlate, 22, TAlphaColor($3EC9A24B), 1.4);
end;

procedure TGostopBoard.DrawCenter(const ARegion: TRectF);
begin
  var CS := CardSize;
  var LFloor := RState.Floor;
  FFloorRects.Clear;
  FFloorIndexMap.Clear;

  var LLayout := FloorLayout(LFloor);

  // 바닥 카드(정렬 순으로 그려 겹침 z-order 유지)
  if LFloor.Count > 0 then
  begin
    var LOrder := SortedIndices(LFloor);
    for var D := 0 to LFloor.Count - 1 do
    begin
      var LRealIdx := LOrder[D];
      var LR := LLayout[LRealIdx];
      FFloorRects.Add(LR);
      FFloorIndexMap.Add(LRealIdx);
      DrawFront(LR, LFloor[LRealIdx].AssetId);

      var LHighlight := FChoice.FloorActive and (LFloor[LRealIdx].Month = FChoice.Month);
      if FChoice.FlipActive and ((LFloor[LRealIdx].AssetId = FChoice.FlipAssets[0]) or (LFloor[LRealIdx].AssetId = FChoice.FlipAssets[1])) then
      begin
        LHighlight := True;
      end;

      if LHighlight then
      begin
        Canvas.StrokeRound(LR, 4, TAlphaColors.Yellow, 4);
      end;
    end;
  end;

  // 뒷패 — 공동영역 오른쪽에 고정(오른쪽 여백 10px), 세로는 가운데 정렬(바닥패 장수·배치와 무관)
  FStockRect := TRectF.Empty;   // 뒷패가 없으면 스테일 rect 로 클릭되지 않게 매 프레임 비워 둔다
  if RState.Stock.Count > 0 then
  begin
    var LCommon := CommonAreaRect;
    var LLayers := Min(RState.Stock.Count, 6);
    // 겹친 층이 오른쪽으로 (LLayers-1)*2 만큼 삐져나가므로, 맨 오른쪽 층이 여백 10px가 되도록 역산
    var LStockX := LCommon.Right - 10 - CS.Width - (LLayers - 1) * 2.0;
    var LDeckY := (LCommon.Top + LCommon.Bottom) / 2 - CS.Height / 2;

    for var I := LLayers - 1 downto 0 do
    begin
      var LOff := I * 2.0;
      DrawBack(RectF(LStockX + LOff, LDeckY + LOff, LStockX + LOff + CS.Width, LDeckY + LOff + CS.Height));
    end;

    // 카드빚이 남은 내 턴이면 맨 위 장(마지막에 그린 I=0 층)이 클릭 대상이 된다 — 금색 테두리로
    // 누를 수 있음을 알리고, 호버·눌림 상태를 다른 버튼과 같은 방식으로 표현한다
    if HumanCanFlipOnly then
    begin
      FStockRect := RectF(LStockX, LDeckY, LStockX + CS.Width, LDeckY + CS.Height);
      var LGlow := $FFE8C25A;
      if IsPressed(FStockRect) then
      begin
        LGlow := $FFB8912F;
      end
      else
      if IsHot(FStockRect) then
      begin
        LGlow := $FFFFE9A0;
      end;

      Canvas.StrokeRound(FStockRect, 4, LGlow, 3);
    end;
  end;
end;

procedure TGostopBoard.DrawNegotiation;
begin
  // 항상 4자리 구조 영역
  for var LP := spTop to spRight do
  begin
    DrawRegion(SeatRegion(LP), False);
  end;

  // 순차 진행 중이면 누가 말할 차례인지 보여준다: 패널(아바타) + 나머지 자리 딤 + 말풍선.
  // 이 단계엔 아직 FGame 이 nil 이지만 DrawPlayerPanel 이 이를 방어하므로 그대로 쓸 수 있다.
  if FNegFlow.Active then
  begin
    DrawPanels;
    DrawNegotiationSpotlight;
    DrawSpeechBubble;
  end;

  if FNegIsSell then
  begin
    // 광팔기 결정(P4)은 기존 레이아웃 유지: 내 손패 + 광 패 흔들기 + 하단(중앙) 버튼
    if (FTable4 <> nil) and (FTable4.PlayerCount = 4) then
    begin
      var LHandRegion := RectF(Width * 0.05, Height * 0.68, Width * 0.95, Height * 0.93);
      DrawLabel(RectF(0, Height * 0.63, Width, Height * 0.67), '내 손패', $FFD8E0D0, 15);
      DrawHandList(FTable4.Hand(FHumanLogical), LHandRegion, False);
    end;

    if FTable4 <> nil then
    begin
      var LHand := FTable4.Hand(FHumanLogical);
      // 광+조커 + 실제 보유한 족보(고도리·초단 등) 카드까지 표시
      var LGwang := TFourPlayer.SaleCards(LHand, CfgScore);

      DrawLabel(RectF(0, Height * 0.06, Width, Height * 0.10), '광 팔기', TAlphaColors.Gold, 20);

      var CS := CardSize;
      var LGCount := TFourPlayer.GwangCount(LHand, CfgScore);
      if Length(LGwang) > 0 then
      begin
        var LTotW := CS.Width + (Length(LGwang) - 1) * CS.Width * 1.12;
        var LStartX := Width / 2 - LTotW / 2;
        var LGY := Height * 0.12 + CS.Height / 2;
        for var I := 0 to High(LGwang) do
        begin
          // 카드마다 위상을 어긋나게 줘 좌우로 흔드는(shake) 느낌 — 수평 이동 강조
          var LPh := FNegAnimPhase + I * 0.9;
          var LDX := Sin(LPh) * CS.Width * 0.18;   // 좌우 흔들림(수평)
          var LAng := Sin(LPh) * 3.0;              // 미세 회전
          DrawCardRotated(LStartX + I * CS.Width * 1.12 + CS.Width / 2 + LDX, LGY, CS.Width, CS.Height, LAng, LGwang[I].AssetId, False);
        end;
      end;

      DrawLabel(RectF(0, Height * 0.12 + CS.Height + 6, Width, Height * 0.12 + CS.Height + 34),
        Format('%s·%s에게서 각 %s원', [SeatLabel(1), SeatLabel(2),
          FormatFloat('#,##0', LGCount * GWANG_UNIT_PRICE * FConfig.MoneyPerPoint)]),
        TAlphaColors.White, 16);
    end;

    var LSellBtnW := 140.0;
    var LSellBtnH := 48.0;
    var LSellGap := 30.0;
    var LSellCX := Width / 2;
    var LSellBtnY := Height * 0.60;
    FBtnJoin := DrawStdButton(RectF(LSellCX - LSellBtnW - LSellGap / 2, LSellBtnY, LSellCX - LSellGap / 2, LSellBtnY + LSellBtnH), '광팔기', dbkPrimary);
    FBtnGiveUp := DrawStdButton(RectF(LSellCX + LSellGap / 2, LSellBtnY, LSellCX + LSellGap / 2 + LSellBtnW, LSellBtnY + LSellBtnH), '안팔기', dbkDanger);
    Exit;
  end;

  // 참가/포기는 자기완결 다이얼로그(FNegDlg)가 그린다 — 여기선 배경(자리 영역)만 그리고 끝낸다.
  // (바닥패는 원래 중앙에 그렸으나 목함 패널에 완전히 가려져 보이지 않았으므로 생략.)
end;

// 정산 줄에 표시할 아바타 비트맵. 승자=환호, 패자=슬픔(없으면 평상시로 폴백). 인덱스 없으면 nil
// 정산 줄 아바타: 승자=환호, 박(피박/광박/고박/멍박/쇼당독박) 당한 패자=화남, 그 외 패자=슬픔.
// 상태 이미지가 없으면 화남→슬픔→평상시 순으로 폴백.
// 정산 줄 아바타(승자=환호/박 당한 패자=화남/그 외 패자=슬픔). 본문은 FRoster 로 이관 — 여기선 위임.
function TGostopBoard.ResultAvatarBitmap(const AAvatarIdx: Integer; const AIsWinner, AIsPenalized: Boolean): TBitmap;
begin
  Result := FRoster.ResultBitmap(AAvatarIdx, AIsWinner, AIsPenalized);
end;

// 승패와 무관한 화면(기리·패선택 등)의 평상시(웃는) 아바타. 본문은 FRoster 로 이관 — 여기선 위임.
function TGostopBoard.NormalAvatarBitmap(const AAvatarIdx: Integer): TBitmap;
begin
  Result := FRoster.NormalBitmap(AAvatarIdx);
end;

// 게임종료 팝업 '새게임' 처리(버튼 클릭·자동진행 공용). 매치 이어가기(머니·전적 유지).
// 오링된 상대가 있으면 새 도전자 등장 연출 후 진행
procedure TGostopBoard.GameOverContinue;
begin
  FCountdown.Stop;
  if Assigned(FGameOverDlg) then
  begin
    FGameOverDlg.Visible := False;
  end;

  {$IFDEF SIMULATOR}
  if FReplayActive then
  begin
    // 재생: '다음 판' 대신 같은 레코드를 처음부터 반복재생. 이 콜백(카운트다운/버튼) 안에서 곧바로
    // NewGame(ClearGame 포함)을 부르면 재진입 문제가 있으므로, 타이머로 다음 틱에 재시작한다.
    FReplayRestartPending := True;
    FAiTimer.Interval := 100;
    FAiTimer.Enabled := True;
    Exit;
  end;
  {$ENDIF}

  var LStartPos := spTop;
  if FGame.Winner >= 0 then
  begin
    LStartPos := PhysicalPos(FGame.Winner);
  end;

  BeginSeatReplacement(LStartPos);
end;

// 게임종료 팝업 '중지'/'타이틀로' 처리(버튼 클릭·자동진행 공용)
procedure TGostopBoard.GameOverQuit;
begin
  FCountdown.Stop;
  if Assigned(FGameOverDlg) then
  begin
    FGameOverDlg.Visible := False;
  end;

  // 휴먼이 오링된 채로 나가는 경우: 대기실(타이틀)로 나가며 시드머니를 리필하고
  // '오링됨' 1회 + 파산 이력(향후 랭킹·분석용)을 DB에 기록한다.
  if (not FSpectator) and (FLedger.IsBroke(spBottom)) then
  begin
    if TGostopData.IsOpen then
    begin
      TGostopData.LogBankruptcy(FPlayerCount, FAiSkill, FLedger.Money[spBottom]);
    end;

    FLedger.Money[spBottom] := FConfig.SeedMoney;
    BumpProfileStats(0, 0, 0, 0, 0, 0, 1);   // 오링됨 +1
  end;

  ClearGame;
  FStatus := '새 게임을 시작하세요';
  Repaint;
  if Assigned(FOnStateChanged) then
  begin
    FOnStateChanged(Self);
  end;
end;

// 정산 다이얼로그를 결과 줄과 함께 띄운다(최초 1회 생성). 아바타는 보드가 미리 골라 주입하고,
// 실시간 값(머니 진행·카운트다운·버튼 활성)은 TFunc 접근자로 넘겨 다이얼로그가 매 프레임 읽는다.
// 애니·자동진행 플로우는 보드가 그대로 소유(타이머 Repaint 가 이 자식 다이얼로그도 다시 그린다).
procedure TGostopBoard.ShowGameOverDialog;
begin
  if Length(FResultRows) = 0 then
  begin
    Exit;
  end;

  if FGameOverDlg = nil then
  begin
    FGameOverDlg := TGameOverDialog.Create(Self);   // Owner=보드(자동 해제)
    FGameOverDlg.Parent := Self;                     // Parent 먼저 지정
    FGameOverDlg.Align := TAlignLayout.Contents;     // 보드 전체를 덮는 모달 오버레이
  end;

  var LRows: TArray<TGameOverRow>;
  SetLength(LRows, Length(FResultRows));
  for var I := 0 to High(FResultRows) do
  begin
    var LSrc := FResultRows[I];
    LRows[I].Avatar := ResultAvatarBitmap(LSrc.AvatarIdx, LSrc.IsWinner, Length(LSrc.Flags) > 0);
    LRows[I].IsWinner := LSrc.IsWinner;
    LRows[I].HasAmount := LSrc.HasAmount;
    LRows[I].Amount := LSrc.Amount;
    LRows[I].Points := LSrc.Points;
    LRows[I].BalanceAfter := LSrc.BalanceAfter;
    LRows[I].Flags := LSrc.Flags;
    LRows[I].ScoreParts := LSrc.ScoreParts;
    LRows[I].ScoreTotal := LSrc.ScoreTotal;
    LRows[I].Text := LSrc.Text;
  end;

  var LHumanBroke := (not FSpectator) and (FHumanIndex >= 0) and (FLedger.IsBroke(spBottom));

  FGameOverDlg.Present(FResultTitle, LRows, LHumanBroke,
    function: Single
    begin
      // 애니 진행 중엔 진행도, 완료 후(참조 nil)엔 1 — 최종 금액 고정 표시
      Result := 1;
      if Assigned(FMoneyAnim) then
      begin
        Result := FMoneyAnim.Progress;
      end;
    end,
    function: Boolean
    begin
      Result := FCountdown.Active;
    end,
    function: Single
    begin
      Result := FCountdown.Remain;
    end,
    function: Boolean
    begin
      Result := FGameOverReady;
    end,
    procedure
    begin
      GameOverContinue;
    end,
    procedure
    begin
      GameOverQuit;
    end);
end;

// 고·스톱 다이얼로그를 현재 점수로 띄운다(최초 1회 생성해 보드 자식으로 얹음). 결과는 HumanGo/HumanStop
// 콜백으로 돌아온다. 숨김은 AfterAction 시작부에서 게임 상태에 맞춰 처리한다.
procedure TGostopBoard.ShowGoStopDialog;
begin
  if FGoStopDlg = nil then
  begin
    FGoStopDlg := TGoStopPromptDialog.Create(Self);   // Owner=보드(자동 해제)
    FGoStopDlg.Parent := Self;                   // Parent 먼저 지정
    FGoStopDlg.Align := TAlignLayout.Contents;   // 보드 전체를 덮는 모달 오버레이
  end;

  FGoStopDlg.Present(FEngine.ScoreOf(FHumanIndex).Total, FRoster.DilemmaBitmap(FHumanAvatarIdx),
    procedure
    begin
      HumanGo;
    end,
    procedure
    begin
      HumanStop;
    end);
end;

// AI(또는 자동진행) 자리의 고·스톱: 같은 다이얼로그로 '고민'을 잠깐 연출한 뒤(버튼 없이), 정해진 시간이
// 지나면 실제 결정(AiExecuteTurn)을 잇는다. 그동안 AI 타이머는 멈춰 있고, 다이얼로그 고민 타이머가 진행을 몬다.
procedure TGostopBoard.ShowAiGoStopDialog;
begin
  if FGoStopDlg = nil then
  begin
    FGoStopDlg := TGoStopPromptDialog.Create(Self);   // Owner=보드(자동 해제)
    FGoStopDlg.Parent := Self;                   // Parent 먼저 지정
    FGoStopDlg.Align := TAlignLayout.Contents;   // 보드 전체를 덮는 모달 오버레이
  end;

  FAiTimer.Enabled := False;
  var LSeat := PhysicalPos(FGame.Current);
  FGoStopDlg.PresentAI(FEngine.ScoreOf(FGame.Current).Total, FRoster.DilemmaBitmap(FSeatAvatar[LSeat]), 1600,
    procedure
    begin
      FGoStopDlg.Visible := False;
      AiExecuteTurn;   // AI가 실제 고/스톱 결정 + 애니 → AfterAction 으로 흐름 지속
    end);
end;


// 표준 다이얼로그 패널 시작. (제목+크기)가 직전 프레임과 다르면 새로 등장한 것으로 보고
// 렌더 본문(옻칠 목함 프레임 + 팝인)은 Gostop.Board.Dialog.Frame 으로 분리. 여기서는 팝인 상태 추적
// (어느 다이얼로그가 열렸는지 키로 감지·진행도)만 남기고 프레임 렌더는 위임한다.
function TGostopBoard.DrawStdDialog(const ATitle: string; const AWidth, AHeight: Single): TRectF;
begin
  var LKey := Format('%s|%.0f|%.0f', [ATitle, AWidth, AHeight]);
  Result := TDialogFrame.Draw(Canvas, LocalRect, ATitle, AWidth, AHeight,
    FDialogPop.BeginFrame(LKey), FDialogPreMatrix);
end;

// DrawStdDialog가 남긴 팝인 매트릭스를 복원한다 — 그 다이얼로그의 내용(버튼·라벨·카드 등)을
// 전부 그린 직후 반드시 호출해야, 패널과 내용이 함께 스케일되어 자연스럽게 등장한다.
procedure TGostopBoard.EndStdDialog;
begin
  TDialogFrame.Restore(Canvas, FDialogPreMatrix);
end;

// AARRGGBB 색상의 RGB 채널을 ADelta만큼 밝게(양수)/어둡게(음수) 조정(호버·눌림 효과 공용).
// Gostop.Draw.Canvas 로 공용화(위임) — 외부 렌더 유닛과 같은 구현을 공유한다.
function TGostopBoard.AdjustColor(const AColor: TAlphaColor; const ADelta: Integer): TAlphaColor;
begin
  Result := Gostop.Draw.Canvas.AdjustColor(AColor, ADelta);
end;

// 마우스 위치가 올라 있는 호버 가능 rect. 직전 페인트에서 수집된 IsHot 질의 rect 에 더해,
// 렌더러 내부에서 호버를 판정해 IsHot 수집에 잡히지 않는 컨트롤바 히트 rect 를 별도로 확인한다
function TGostopBoard.HotZoneAt(const APoint: TPointF): TRectF;
begin
  for var I := 0 to FHotZones.Count - 1 do
  begin
    if FHotZones[I].Contains(APoint) then
    begin
      Exit(FHotZones[I]);
    end;
  end;

  var LBarRects: TArray<TRectF> := [FHomeRect, FBtnPauseBar, FBtnAutoBar, FMuteRect, FVolTrackRect, FSpeedRect, FSpeedResetRect, FCreditRect];
  for var LRect in LBarRects do
  begin
    if LRect.Contains(APoint) then
    begin
      Exit(LRect);
    end;
  end;

  Result := TRectF.Empty;
end;

// 현재 마우스 위치가 이 영역 위에 있는가(호버 판정 공용). 애니메이션 중엔 입력을 안 받으므로 호버도 끔
function TGostopBoard.IsHot(const ARect: TRectF): Boolean;
begin
  // Paint 중 질의된 rect 를 수집해 두면 MouseMove 가 "호버 대상이 바뀌었는가"를 판정할 수 있다
  if FCollectHotZones then
  begin
    FHotZones.Add(ARect);
  end;

  Result := (not Assigned(FTurnAnim)) and (not FDealing) and (not FShuffling) and (not FReplacing) and ARect.Contains(FMousePos);
end;

// 이 영역을 누른 채 마우스 버튼이 눌려 있는가(눌림 효과 공용)
function TGostopBoard.IsPressed(const ARect: TRectF): Boolean;
begin
  Result := FMouseDown and IsHot(ARect);
end;

// 표준 다이얼로그 버튼: 종류별 색상 통일 + 호버(밝게)·눌림(어둡게+눌림 느낌)·비활성(회색조) 효과. rect 반환(클릭 판정용)
// 렌더 본문은 Gostop.Board.Render.Widgets(TWidgetRender.StdButton)로 분리됨. 여기서는 호버/눌림만 계산해 위임.
function TGostopBoard.DrawStdButton(const ARect: TRectF; const ACaption: string; const AKind: TDlgBtnKind;
  const AEnabled: Boolean; const AFontSize: Single): TRectF;
begin
  Result := TWidgetRender.StdButton(Canvas, ARect, ACaption, AKind, AEnabled, AFontSize,
    IsHot(ARect), IsPressed(ARect));
end;

// 게임 인덱스의 AI 객체(사람/재생 자리는 nil). 쇼당 결정·피드 지정에 쓴다.
function TGostopBoard.AiAt(const AIndex: Integer): TAiPlayer;
begin
  if (AIndex >= 0) and (AIndex <= High(FSeatAi)) then
  begin
    Result := FSeatAi[AIndex];
  end
  else
  begin
    Result := nil;
  end;
end;

// AI 응답자의 쇼당 수락/거절 결정(몬테카를로). AI 객체가 없으면(방어) 기존 랜덤으로 대체.
function TGostopBoard.AiShodangAccept(const AResponder, ACaller, AOther: Integer): Boolean;
begin
  var LAi := AiAt(AResponder);
  if Assigned(LAi) and Assigned(FEngine) then
  begin
    Result := LAi.DecideShodangAccept(FEngine, AResponder, ACaller, AOther);
  end
  else
  begin
    Result := Random(100) < 60;
  end;
end;

// 사람이 지금 쇼당을 걸 수 있는가(3인·내 차례·손패로 두 상대 완성 위협)
function TGostopBoard.HumanCanShodang: Boolean;
begin
  Result := False;
  if FShodang.Active or FShodang.Pending or FSpectator or (FPlayerCount <> 3) or (FGame = nil) then
  begin
    Exit;   // 이미 쇼당 진행/연출 중이면 버튼을 숨긴다(상황 해소 시 자동 제거)
  end;

  if Assigned(FTurnAnim) or (FHumanIndex < 0) then
  begin
    Exit;
  end;

  if (FGame.Phase <> gpPlaying) or (FGame.Current <> FHumanIndex) then
  begin
    Exit;
  end;

  Result := TShodang.Detect(FGame, FHumanIndex).Callable;
end;

// 사람 차례에 쇼당 가능하면 손패(부채) 오른쪽 끝 옆에 '쇼당!' 버튼을 제시(상황 해소 시 HumanCanShodang이
// False가 되어 자동 제거). 크기는 손패 카드 높이에 비례해 DPI/스케일에 따라간다.
procedure TGostopBoard.DrawShodangButton;
begin
  FBtnShodang := TRectF.Empty;
  if not HumanCanShodang or (FHandRects.Count = 0) then
  begin
    Exit;
  end;

  var LLast := FHandRects[FHandRects.Count - 1];   // 맨 오른쪽 손패
  var LH := LLast.Height * 0.6;
  var LW := LH * 2.0;
  var LGap := LLast.Width * 0.18;
  var LLeft := LLast.Right + LGap;
  if LLeft + LW > Width - 6 then
  begin
    LLeft := Width - 6 - LW;   // 보드 우측을 넘으면 가장자리에 붙인다
  end;

  var LTop := LLast.Top + (LLast.Height - LH) / 2;
  FBtnShodang := RectF(LLeft, LTop, LLeft + LW, LTop + LH);

  var LColor: TAlphaColor := $FFB8860B;
  var LFillR := FBtnShodang;
  if IsPressed(FBtnShodang) then
  begin
    LColor := AdjustColor(LColor, -30);
    LFillR := RectF(FBtnShodang.Left + 2, FBtnShodang.Top + 2, FBtnShodang.Right - 1, FBtnShodang.Bottom - 1);
  end
  else
  if IsHot(FBtnShodang) then
  begin
    LColor := AdjustColor(LColor, 24);
  end;

  Canvas.FillRound(LFillR, 8, LColor);
  Canvas.StrokeRound(LFillR, 8, TAlphaColors.White, 2);
  DrawLabel(LFillR, '쇼당!', TAlphaColors.White, LH * 0.42);
end;

// 두 상대의 게임 인덱스(ACaller 제외)
function ShodangOpps(const AGame: TGameState; const ACaller: Integer): TArray<Integer>;
begin
  Result := nil;
  for var I := 0 to AGame.PlayerCount - 1 do
  begin
    if I <> ACaller then
    begin
      Result := Result + [I];
    end;
  end;
end;

// 쇼당 결정 종합: 둘 다 수락=나가리 / 한 명 수락=밀어주기(거절자 독박) / 둘 다 거절=계속.
// 계속 진행 시 호출자가 AI면 그 AI의 실제 턴을 이어서 실행한다.
procedure TGostopBoard.ResolveShodang(const ACaller, AOppA, AOppB: Integer; const AAccA, AAccB: Boolean);
begin
  var LDecision := TShodang.Resolve(ACaller, AOppA, AOppB, AAccA, AAccB);

  case LDecision.Outcome of
    soNagari:
      begin
        QueueEffect('쇼당 — 둘 다 수락! 나가리');
        FEngine.DeclareNagari;
        AfterAction;
        Exit;
      end;
    soContinue:
      begin
        QueueEffect('쇼당 — 둘 다 거절, 계속 진행');
      end;
  else
    begin
      // 한 명 수락 → 그 사람을 밀어줌(계속 진행). 독박은 아직 확정이 아니다 — 남은 판을 다 친 뒤
      // 수락자가 실제로 이겨야 거절자가 독박이다(정산 시 ApplyDokbak가 승자=수락자일 때만 재분배).
      // 따라서 여기서는 '밀어주기·계속 진행'만 알리고 '독박'을 미리 선언하지 않는다.
      FShodang.Active := True;
      FShodang.Caller := LDecision.Caller;
      FShodang.Accepter := LDecision.Accepter;
      FShodang.Decliner := LDecision.Decliner;
      QueueEffect('쇼당 안받음~');

      // 밀어주기: 호출자가 AI면 이후 자기 득점 대신 수락자의 승리를 돕는 플레이(피드)를 한다.
      // 판이 끝나거나 새 판이 시작되면 AI 객체가 재생성되므로 남은 판 동안만 유효하다.
      var LCallerAi := AiAt(LDecision.Caller);
      if Assigned(LCallerAi) then
      begin
        LCallerAi.FeedTarget := LDecision.Accepter;
      end;
    end;
  end;

  // 계속 진행: 호출자가 AI면 그 AI가 카드를 내야 함
  if ACaller <> FHumanIndex then
  begin
    AiExecuteTurn;
  end
  else
  begin
    Repaint;
  end;
end;

// 사람이 쇼당을 건다(버튼) → 사람이 캐일러가 되어 흔들기 선언, 두 AI 상대가 순차 고민 후 종합
procedure TGostopBoard.HumanCallShodang;
begin
  if not HumanCanShodang then
  begin
    Exit;
  end;

  TGostopAudio.Instance.Play('sfx_negotiate');
  ShowShodangFlow(FHumanIndex);
end;

// AI가 쇼당을 건다. 사람이 상대면 사람은 버튼으로, AI 상대는 자동으로 순차 고민한다(ShowShodangFlow가 공통 처리).
procedure TGostopBoard.AiCallShodang(const ACaller: Integer);
begin
  TGostopAudio.Instance.Play('sfx_negotiate');

  {$IFDEF SIMULATOR}
  if FReplayActive then
  begin
    // 재생: 이 지점부터 실제 AI가 이어받아 수락/거절(MC)·이후 진행(밀어주기 피드 등)을 수행하게 한다.
    // (레코드는 쇼당 성립까지만 담겨 있어 더 되먹일 수가 없다.)
    InstallReplayAiTakeover;
  end;
  {$ENDIF}

  ShowShodangFlow(ACaller);
  if Assigned(FOnStateChanged) then
  begin
    FOnStateChanged(Self);
  end;
end;

{$IFDEF SIMULATOR}
// 재생 쇼당 지점 도달: 전 좌석을 실제 AI로 교체해 이 지점부터 게임을 이어받게 한다. 레코드는 쇼당
// 성립까지만 담겨 있어 더 되먹일 수(move)가 없으므로, 쇼당 수락/거절(MC)과 그 뒤 진행(밀어주기 피드 등)을
// 실제 AI가 수행하게 한다. 기록 소진 스톨은 무시하고(FReplayAiTakeover) 자연 종료 후 반복재생으로 재시작한다.
procedure TGostopBoard.InstallReplayAiTakeover;
begin
  if FReplayAiTakeover then
  begin
    Exit;   // 이미 이어받음
  end;

  for var I := 0 to FGame.PlayerCount - 1 do
  begin
    var LAi := TAiPlayer.Create(FSeatSkill[PhysicalPos(I)], UInt64(555555555 + I * 2654435761));
    LAi.GoBias := TGostopCharacters.NerveBias(FSeatAvatar[PhysicalPos(I)]);
    LAi.Greed := TGostopCharacters.GreedBias(FSeatAvatar[PhysicalPos(I)]);
    FAiObjects.Add(LAi);
    FAgents[I] := LAi;
    FSeatAi[I] := LAi;
  end;

  FReplayAiTakeover := True;
end;
{$ENDIF}

// 쇼당 순차 연출(캐일러가 사람이든 AI든 공통). 거는 자가 쇼당패를 흔들며 "쇼당!"을 선언한 뒤,
// 두 응답자를 시트(게임 인덱스) 순서로 하나씩 고민시킨다. 응답자가 사람이면 [받기]/[거절] 버튼으로 실제
// 응답, AI면 잠깐 고민 후 자동(결정은 그 자리에서 MC로 계산·숨김 — 다른 응답자가 미리 못 보게). 둘 다
// 응답하면 ResolveShodang으로 종합. 재생(관전)에선 두 응답자 모두 AI라 전부 자동으로 흘러간다.
procedure TGostopBoard.ShowShodangFlow(const ACaller: Integer);
var
  LCaller: Integer;   // 아래 중첩 클로저가 캡처하므로 전부 var 블록 선언
  LCW: Single;
  LCH: Single;
  LCallerName: string;
  LR1: Integer;
  LR2: Integer;
  LAcc1: Boolean;
  LAcc2: Boolean;
  LPresent: TProc<Integer, TProc<Boolean>>;   // 한 응답자를 제시하고 결정(Boolean=수락)을 콜백
begin
  LCaller := ACaller;
  var LOpps := ShodangOpps(FGame, LCaller);
  // 응답 순서: 게임 인덱스 오름차순(시트 순)
  if LOpps[0] <= LOpps[1] then
  begin
    LR1 := LOpps[0];
    LR2 := LOpps[1];
  end
  else
  begin
    LR1 := LOpps[1];
    LR2 := LOpps[0];
  end;

  // 공개할 위협 패
  FShodang.Cards := nil;
  var LDet := TShodang.Detect(FGame, LCaller);
  for var LT in LDet.Threats do
  begin
    FShodang.Cards := FShodang.Cards + [LT.CardId];
  end;

  if FShodangDlg = nil then
  begin
    FShodangDlg := TShodangDialog.Create(Self);   // Owner=보드(자동 해제)
    FShodangDlg.Parent := Self;                    // Parent 먼저 지정
    FShodangDlg.Align := TAlignLayout.Contents;    // 보드 전체를 덮는 모달 오버레이
  end;

  var LCS := CardSize;
  LCW := LCS.Width;
  LCH := LCS.Height;
  LCallerName := FGame.Player(LCaller).Name;
  FShodang.Pending := True;

  LPresent :=
    procedure(AWho: Integer; AOnDecided: TProc<Boolean>)
    begin
      if AWho = FHumanIndex then
      begin
        // 사람: 고민 아바타 + [받기]/[거절] 버튼으로 실제 응답
        FShodangDlg.Present(LCallerName, FShodang.Cards, LCW, LCH, FImages,
          FRoster.DilemmaBitmap(FSeatAvatar[PhysicalPos(LCaller)]),
          procedure(AAccept: Boolean)
          begin
            AOnDecided(AAccept);
          end);
      end
      else
      begin
        // AI 상대: 잠깐 고민 후 자동(결정은 그 자리에서 계산·숨김)
        var LOther := LR2;
        if AWho = LR2 then
        begin
          LOther := LR1;
        end;

        var LDecision := AiShodangAccept(AWho, LCaller, LOther);
        FShodangDlg.PresentAuto(Format('%s 쇼당! — %s 응답', [LCallerName, FGame.Player(AWho).Name]),
          FShodang.Cards, LCW, LCH, FImages,
          FRoster.DilemmaBitmap(FSeatAvatar[PhysicalPos(AWho)]), 1400,
          procedure
          begin
            AOnDecided(LDecision);
          end);
      end;
    end;

  // 거는 자 흔들기 + 대사 → 선언(잠깐) → 응답자 순차 → 종합
  BeginShakeEffect(1.8);
  ForceSpeech(PhysicalPos(LCaller), '쇼당!');
  FShodangDlg.PresentAuto(Format('%s 쇼당!', [LCallerName]),
    FShodang.Cards, LCW, LCH, FImages,
    FRoster.DilemmaBitmap(FSeatAvatar[PhysicalPos(LCaller)]), 1400,
    procedure
    begin
      LPresent(LR1,
        procedure(A1: Boolean)
        begin
          LAcc1 := A1;
          LPresent(LR2,
            procedure(A2: Boolean)
            begin
              LAcc2 := A2;
              FShodangDlg.Visible := False;
              FShodang.Pending := False;
              ResolveShodang(LCaller, LR1, LR2, LAcc1, LAcc2);
            end);
        end);
    end);
end;

procedure TGostopBoard.PaintGame;
begin
  // 군용담요(올리브 울) 텍스처 타일링
  if FFeltTile = nil then
  begin
    GenerateFeltTile;
  end;

  if Assigned(FFeltBrush) and (FFeltTile.Width > 0) then
  begin
    // 미리 구성해 둔 타일 비트맵 브러시로 한 번에 채운다(프레임당 DrawBitmap 수십~수백회 회피,
    // 브러시에 타일을 매 프레임 재대입하는 픽셀 복사도 회피)
    Canvas.FillRect(LocalRect, 0, 0, [], 1, FFeltBrush);
  end
  else
  begin
    Canvas.Fill.Kind := TBrushKind.Solid;
    Canvas.Fill.Color := $FF284230;
    Canvas.FillRect(LocalRect, 0, 0, [], 1);
  end;

  // 상단 컨트롤 바 — 게임 진행 중에만(타이틀 화면에선 숨김)
  if ShowControlBar then
  begin
    DrawControlBar;
  end;

  // 공동 영역(판 중앙) 플레이트 — 게임 중이면 단계(선뽑기·기리·딜·플레이 등)와 무관하게 항상 그린다.
  // 바닥/뒷패·다이얼로그는 이 위에 얹힌다.
  if ShowControlBar then
  begin
    DrawCommonArea;
  end;

  // 기리(딜 전 말번 커팅) 단계
  if FGiriRite.Active then
  begin
    DrawGiri;
    Exit;
  end;

  // 선 뽑기(밤일낮장) 단계
  if FSeonPick.Active then
  begin
    DrawSeonPick;
    Exit;
  end;

  // 셔플 연출 단계(딜 직전) — 실제 렌더는 FAnimMgr.DrawAll(Paint 최상단)의 TShuffleAnimation 이 맡는다.
  // 여기서는 게임 요소를 그리지 않고 빠져나간다.
  if FShuffling then
  begin
    Exit;
  end;

  // 딜(패 돌리기) 애니메이션 단계 — 실제 렌더는 FAnimMgr.DrawAll 의 TDealAnimation 이 맡는다.
  if FDealing then
  begin
    Exit;
  end;

  // 협상 단계
  if FNegotiating then
  begin
    DrawNegotiation;
    Exit;
  end;

  // 광 판매 발표는 자식 컨트롤(FGwangDlg)이 그린다 — 여기선 뒤 게임 렌더를 멈춘다(딤은 다이얼로그가 깐다).
  if FGwangSale.Active then
  begin
    Exit;
  end;

  // 빠지는 자리의 손패가 뒷패로 합쳐지는 연출(광 발표 뒤 · 플레이 시작 전)
  if Assigned(FFoldAnim) then
  begin
    DrawSitOutFold;
    Exit;
  end;

  if FGame = nil then
  begin
    // 타이틀 메뉴는 항상 배경으로 그린다(설정·대전설정·프로그램정보 다이얼로그는 그 위 자식 컨트롤).
    DrawTitleMenu;
    // 아바타 피커만 보드-그림(설정 다이얼로그가 숨은 채 그 위에 뜬다)
    if FAvatarPicking then
    begin
      DrawAvatarPicker;
    end;

    Exit;
  end;

  // 현재 턴 위치(강조용). 애니 중이면 행위자 자리를 강조
  var LHasCurrent := (FGame.Phase <> gpFinished) or Assigned(FTurnAnim);
  var LCurPos := spBottom;
  if Assigned(FTurnAnim) then
  begin
    LCurPos := PhysicalPos(FTurnAnim.Actor);
  end
  else
  if FGame.Phase <> gpFinished then
  begin
    LCurPos := PhysicalPos(FGame.Current);
  end;

  // 플레이어 영역(포커테이블식) — 항상 4자리 구조로 그리고, 현재 턴 영역은 색으로 강조
  for var LP := spTop to spRight do
  begin
    DrawRegion(SeatRegion(LP), LHasCurrent and (LP = LCurPos));
  end;

  // 중앙: 바닥 + 뒷패
  DrawCenter(CenterRegion);

  // 좌석별 카드(참가 중인 플레이어만). 관전 모드에선 아래 자리도 AI로 그린다
  for var I := 0 to FGame.PlayerCount - 1 do
  begin
    var LPos := PhysicalPos(I);
    if (LPos = spBottom) and (I = FHumanIndex) then
    begin
      DrawHumanHand(SeatRegion(spBottom));
    end
    else
    begin
      DrawOpponent(I, LPos, SeatRegion(LPos));
    end;
  end;

  // 자리별 정보 패널(아바타·머니·전적·게임정보) — 매치의 모든 자리(빠진 자리 포함)
  DrawPanels;

  // 보너스 뽑기: 뒷패 펼쳐 고르기 오버레이(턴 애니 중엔 숨김)
  if (FGame.Phase = gpAwaitingBonusDraw) and (not Assigned(FTurnAnim)) then
  begin
    DrawBonusDraw;
  end;

  // 애니메이션 중이면 플라이어만, 아니면 종료/고·스톱 팝업
  if Assigned(FTurnAnim) then
  begin
    FTurnAnim.DrawFlyers;
  end
  else
  begin
    // 정산창은 자식 컨트롤(FGameOverDlg)이 스스로 그린다(표시는 MaybeBeginGameOver, 숨김은 continue/quit).

    // 고·스톱 프롬프트는 자식 컨트롤(FGoStopDlg)이 스스로 그린다(표시/숨김은 AfterAction 이 동기화).

    // 사람 차례에 쇼당 가능하면 '쇼당!' 버튼 제시
    DrawShodangButton;
  end;

  // AI 쇼당 → 사람 수락/거절 대기 다이얼로그(FShodangDlg)는 자식 컨트롤이 스스로 그린다.

  // 캐릭터 말풍선(턴 시작마다 일정 확률로)
  DrawSpeechBubble;

  // 아바타 선택 오버레이(최상단)
  if FAvatarPicking then
  begin
    DrawAvatarPicker;
  end;
  // 오링 좌석 신규 캐릭터 등장 연출(TSeatEntranceAnimation)은 Paint 의 FAnimMgr.DrawAll 이 최상단에 그린다.
end;

// 실제 화면 그리기(PaintGame) 후, 일시정지 중이면 그 위에 딤+안내를 얹는다(모든 단계 공통)
procedure TGostopBoard.Paint;
begin
  // 이번 페인트에서 호버 가능 rect 를 새로 수집한다(MouseMove 의 조건부 Repaint 판정용)
  FHotZones.Clear;
  FCollectHotZones := True;
  try
    DoPaintScene;
  finally
    FCollectHotZones := False;
  end;
end;

procedure TGostopBoard.DoPaintScene;
begin
  PaintGame;

  // 국진 → 쌍피 이동은 더미 위를 지나가므로 카드보다 뒤에, 배너보다는 앞에 그린다.
  // z-순서 유지를 위해 매니저 DrawAll(최상단)이 아니라 여기서 애니의 렌더를 부른다
  if Assigned(FGukjinAnim) then
  begin
    FGukjinAnim.DrawFlying;
  end;

  // 특수 상황 배너(쪽/따닥/싹쓸이/폭탄/흔들기/뻑/총통/연사…)는 PaintGame 밖에서 그린다.
  // PaintGame 은 협상·광판매 발표·타이틀 단계에서 일찍 Exit 하므로 그 안에서 그리면
  // 해당 단계에 큐잉된 배너(연사 강제참가 안내 등)가 표시되지 못하고 그대로 만료된다.
  DrawEffectBanner;

  // 매니저에 등록된 애니메이션(현재 나가리 흩기·도장)을 최상단에 그린다
  if Assigned(FAnimMgr) then
  begin
    FAnimMgr.DrawAll;
  end;

  if FPaused then
  begin
    TOverlayRender.PauseOverlay(Canvas, LocalRect);
    if ShowControlBar then
    begin
      DrawControlBar;   // 딤 오버레이 위에 다시 그려 재개 버튼이 가려지지 않게 함
    end;
  end;
end;

// 게임 진행 중인가(상단 컨트롤 바 표시 여부) — 타이틀·설정 화면(대국 없음)에선 숨긴다.
// 새게임을 누른 순간부터(선뽑기·기리·딜·플레이·협상 등) 대국 흐름이므로 바를 보인다.
function TGostopBoard.ShowControlBar: Boolean;
begin
  Result := (FGame <> nil) or FSeonPick.Active or FGiriRite.Active
    or FNegotiating or FDealing or FShuffling or FReplacing;
end;

// 스페이스바 등 외부 단축키에서 호출 — 일시정지 상태를 켜고 끈다
procedure TGostopBoard.TogglePause;
begin
  FPaused := not FPaused;
  TGostopAudio.Instance.Play('ui_click');
  Repaint;
end;

// 이번 판 한정 자동 진행 토글. 켜면 내 자리에도 임시 AI 에이전트를 붙여 AiTimerTick이 대신 진행하게
// 하고, 끄면 그 에이전트를 떼어내 다시 사람이 직접 조작한다. 다음 딜(새 판)에서는 항상 꺼진 채로 시작.
procedure TGostopBoard.ToggleAutoPlay;
begin
  FAutoPlay := not FAutoPlay;
  TGostopAudio.Instance.Play('ui_click');

  if (FHumanIndex >= 0) and (Length(FAgents) > FHumanIndex) then
  begin
    if FAutoPlay then
    begin
      if not Assigned(FAgents[FHumanIndex]) then
      begin
        var LAi := TAiPlayer.Create(FAiSkill, UInt64(424242424242));
        FAiObjects.Add(LAi);
        FAgents[FHumanIndex] := LAi;
      end;

      // 지금 마침 내 턴이면 곧바로 진행되게 트리거
      if (FGame <> nil) and (FGame.Current = FHumanIndex) and (not Assigned(FTurnAnim)) then
      begin
        FAiTimer.Enabled := True;
      end;
    end
    else
    begin
      FAgents[FHumanIndex] := nil;
    end;
  end;

  Repaint;
end;

function TGostopBoard.IsTextInputActive: Boolean;
begin
  Result := False;   // 텍스트 입력 컨트롤 없음(닉네임 입력 제거됨) — 스페이스바 등 단축키가 항상 동작
end;

function TGostopBoard.FloorMatchOrdinal(const AFloorIndex, AMonth: Integer): Integer;
begin
  Result := 0;
  for var I := 0 to AFloorIndex - 1 do
  begin
    if FGame.Floor[I].Month = AMonth then
    begin
      Inc(Result);
    end;
  end;
end;

procedure TGostopBoard.AutoStopIfLastCard;
begin
  // 마지막 장을 내서 더 둘 게 없으면 GO가 무의미 → 자동 스톱(즉시 종료).
  // 손패가 비어도 폭탄 카드빚이 남아 뒤집기를 더 할 수 있으면 마지막 장이 아니므로 고/스톱을 정상적으로 묻는다
  // (엔진 ScoreAndFinish 및 game-rules.md '마지막 장 예외'와 같은 기준 = CanAct).
  if FAwaitingGoStop and (FHumanIndex >= 0) and (not FEngine.CanAct(FHumanIndex)) then
  begin
    FEngine.DeclareStop;
    FAwaitingGoStop := False;
  end;
end;

function TGostopBoard.RState: TGameState;
begin
  // 턴 애니 진행 중이면 애니가 소유한 표시용 클론, 아니면 실제 상태
  if Assigned(FTurnAnim) then
  begin
    Result := FTurnAnim.Display;
  end
  else
  begin
    Result := FGame;
  end;
end;

function TGostopBoard.CapturedAnchor(const AActor: Integer): TPointF;
begin
  // 먹은 패·뺏어온 피는 좌석의 아바타 카드로 빨려들어가듯 날아가게 함
  var LAvatar := SeatAvatarRect(PhysicalPos(AActor));
  Result := PointF((LAvatar.Left + LAvatar.Right) / 2, (LAvatar.Top + LAvatar.Bottom) / 2);
end;

procedure TGostopBoard.CollectTurnEffects;
begin
  // 한 턴에 이벤트가 여럿이면(예: 따닥+뻑) 한 줄로 합쳐 동시에 보여주지 않고, QueueEffect로 하나씩
  // 순서대로 넣어 각 이벤트가 사이 공백을 두고 구분되어 보이게 한다
  // 첫(대표) 특수 배너는 큐를 우회해 '즉시' 표시한다 — 이 순간 나는 특수 소리·판 흔들림과 같은
  // 프레임에 뜨게 해 싱크를 맞춘다(예: 폭탄 소리 나는데 '폭탄!' 배너만 큐 지연으로 늦게 뜨던 문제).
  // 한 턴에 특수가 여럿(따닥+뻑 등)이면 나머지는 기존대로 큐에 이어 붙인다.
  var LSeen := TDictionary<string, Boolean>.Create;
  try
    var LShownNow := False;
    for var LEvt in FTurnEvents do
    begin
      var LLabel := EventEffectLabel(LEvt.Kind);
      if (LLabel <> '') and (not LSeen.ContainsKey(LLabel)) then
      begin
        LSeen.Add(LLabel, True);
        if not LShownNow then
        begin
          FEffect.ShowNow(LLabel);
          LShownNow := True;
        end
        else
        begin
          QueueEffect(LLabel);
        end;
      end;
    end;
  finally
    LSeen.Free;
  end;

  // 흔들기·폭탄: 판이 흔들리는 연출 + 그 자리의 대사(사람·AI 공통).
  // 성립 조건이 서로 배타적(바닥에 그 월이 있으면 폭탄, 없으면 흔들기)이라 한 턴에 둘 다
  // 나오지는 않지만, 그래도 더 센 쪽이 이기도록 골라 둔다.
  var LShakeAmp := 0.0;
  var LShakeSeat := -1;
  var LShakeText := '';
  for var LEvt in FTurnEvents do
  begin
    var LAmp := 0.0;
    var LText := '';
    case LEvt.Kind of
      pekShake:
        begin
          LAmp := 1.0;
          LText := '흔들어써~~!';
        end;
      pekBomb:
        begin
          LAmp := 1.8;   // 폭탄은 판이 더 크게 튄다
          LText := '폭탄이야!!';
        end;
    end;

    if LAmp > LShakeAmp then
    begin
      LShakeAmp := LAmp;
      LShakeSeat := LEvt.PlayerIndex;
      LShakeText := LText;
    end;
  end;

  if LShakeAmp > 0 then
  begin
    BeginShakeEffect(LShakeAmp);
    if LShakeSeat >= 0 then
    begin
      ForceSpeech(PhysicalPos(LShakeSeat), LShakeText);
    end;
  end;

  // 피 뺏김: 뺏긴 좌석을 3초간 화난 표정으로(자뻑·뻑 회수·3장 쓸어먹기 등 모든 pekPiSteal 공통).
  // 명령만 하면 아바타 액터가 좌석별로 3초 뒤 알아서 평상시로 되돌린다(전역 타이머 없이 자기완결).
  for var LEvt in FTurnEvents do
  begin
    if (LEvt.Kind = pekPiSteal) and (LEvt.VictimIndex >= 0) then
    begin
      FAvatarActors[PhysicalPos(LEvt.VictimIndex)].HoldExpression(aeAngry, 3.0);
    end;
  end;
end;


// 큐·페이싱 본문은 TEffectBanner(Gostop.Board.Controller.EffectBanner)로 이관 — IGostopBoard 계약 유지 위임 래퍼
procedure TGostopBoard.QueueEffect(const AText: string);
begin
  FEffect.Enqueue(AText);
end;

// 렌더 본문은 Gostop.Board.Render.Overlay 로 분리됨. 텍스트·중앙영역·흔들림오프셋만 뽑아 위임.
procedure TGostopBoard.DrawEffectBanner;
begin
  if FEffect.Text = '' then
  begin
    Exit;
  end;

  // 뻑·폭탄 등 배너는 공동영역(판 중앙)의 정중앙에서 발생 — ShakeOffsetX 로 흔들림은 상쇄돼 제자리 유지
  TOverlayRender.EffectBanner(Canvas, FEffect.Text, CommonAreaRect, ShakeOffsetX);
end;

// 나가리(무승부) 연출을 시작한다. 모든 좌석의 먹은 패를 스냅샷으로 떠, 각 좌석 아바타에서
// 중앙 바닥으로 던지는 좌표(출발·도착·시차)를 애니(TNagariAnimation)에 넘긴다. 이후 렌더는
// 애니가 스스로 하고, 바닥패·먹은패 원본은 기존 렌더가 그대로 그린다(오버레이 방식).
procedure TGostopBoard.BeginNagariAnim;
begin
  var LCen := CenterRegion;
  var LMidX := (LCen.Left + LCen.Right) / 2;
  var LMidY := (LCen.Top + LCen.Bottom) / 2;
  var LSpreadX := LCen.Width * 0.34;
  var LSpreadY := LCen.Height * 0.30;
  var LCS := CardSize;

  // 모든 좌석의 먹은 패를 모아, 각자 아바타에서 중앙 바닥의 무작위 지점으로 시차를 두고 던진다
  var LList := TList<TNagariCard>.Create;
  try
    for var I := 0 to FGame.PlayerCount - 1 do
    begin
      var LFrom := CapturedAnchor(I);
      var LCaptured := FGame.Player(I).Captured;
      for var J := 0 to LCaptured.Count - 1 do
      begin
        var LItem: TNagariCard;
        LItem.AssetId := LCaptured[J].AssetId;
        LItem.FromX := LFrom.X + (Random - 0.5) * LCS.Width * 0.6;
        LItem.FromY := LFrom.Y + (Random - 0.5) * LCS.Height * 0.4;
        LItem.ToX := LMidX + (Random - 0.5) * 2 * LSpreadX;
        LItem.ToY := LMidY + (Random - 0.5) * 2 * LSpreadY;
        LItem.Delay := Random * 0.34;         // 애니의 NAGARI_THROW_WINDOW 와 맞춤(우르르 시차)
        LItem.Rot := (Random - 0.5) * 120;    // -60~60도
        LList.Add(LItem);
      end;
    end;

    FNagariAnim := TNagariAnimation.Create(LList.ToArray);
  finally
    LList.Free;
  end;

  FNagariAnim.OnDone :=
    procedure
    begin
      FNagariAnim := nil;   // 매니저가 이미 애니 객체를 해제한 상태 — 참조만 끊는다
      MaybeBeginGameOver;   // 미뤄둔 정산창으로 이어간다
    end;

  FAnimMgr.Add(FNagariAnim);
  Repaint;
end;

// --- IAnimationHost 구현(Gostop.Board.Animation) ---
function TGostopBoard.GetCanvas: TCanvas;
begin
  Result := Canvas;
end;

function TGostopBoard.GetGameSpeed: Single;
begin
  // 일시정지 중에는 0 — 애니 매니저가 진행을 멈춰 이관된 모든 연출이 함께 정지한다
  if FPaused then
  begin
    Exit(0);
  end;

  Result := FGameSpeed;
end;

procedure TGostopBoard.PlaySound(const AName: string);
begin
  TGostopAudio.Instance.Play(AName);
end;

procedure TGostopBoard.RequestRepaint;
begin
  Repaint;
end;

// 기리 컷 인덱스(-1=퉁) → 카드들이 모여들 지점. 히트 rect(FGiriRects/FBtnTung)는 보드 소유라 보드가 답한다
function TGostopBoard.GiriCutPoint(const ACutIndex: Integer): TPointF;
begin
  if (ACutIndex >= 0) and (ACutIndex < FGiriRects.Count) then
  begin
    var LR := FGiriRects[ACutIndex];
    Result := PointF((LR.Left + LR.Right) / 2, (LR.Top + LR.Bottom) / 2);
  end
  else
  begin
    Result := PointF((FBtnTung.Left + FBtnTung.Right) / 2, (FBtnTung.Top + FBtnTung.Bottom) / 2);
  end;
end;

procedure TGostopBoard.NotifyStateChanged;
begin
  if Assigned(FOnStateChanged) then
  begin
    FOnStateChanged(Self);
  end;
end;

procedure TGostopBoard.SetStatus(const AText: string);
begin
  FStatus := AText;
end;

// 흔들기 연출의 현재 좌우 오프셋(px). 진행 중 흔들기 애니가 있으면 그 값을, 없으면 0을 준다.
function TGostopBoard.ShakeOffsetX: Single;
begin
  if FShakeAnim <> nil then
  begin
    Result := FShakeAnim.OffsetX;
  end
  else
  begin
    Result := 0;
  end;
end;

// 판을 흔드는 연출 시작(바닥패·뒷패가 함께 좌우로 진동). 이미 진행 중이면 처음부터 다시.
// AAmplitude: 진폭 배율 — 흔들기는 1.0, 폭탄처럼 더 센 연출은 그 이상.
procedure TGostopBoard.BeginShakeEffect(const AAmplitude: Single);
begin
  if FShakeAnim <> nil then
  begin
    FShakeAnim.Restart(AAmplitude);   // 진행 중이면 처음부터 다시 흔든다
  end
  else
  begin
    FShakeAnim := TShakeAnimation.Create(AAmplitude);
    FShakeAnim.OnDone :=
      procedure
      begin
        FShakeAnim := nil;
        MaybeBeginGameOver;   // 흔들림이 끝났으니 미뤄둔 정산창이 있으면 지금 띄운다
      end;

    FAnimMgr.Add(FShakeAnim);
  end;

  Repaint;
end;

// 특정 자리에 대사를 강제로 띄운다(흔들기 등 확정 연출용). 확률 판정 없이 항상 표시.
procedure TGostopBoard.ForceSpeech(const ASeat: TSeatPos; const AText: string);
begin
  if not FConfig.Speech then
  begin
    Exit;   // 말풍선 옵션 꺼짐
  end;

  FAvatarActors[ASeat].ShowSpeech(AText, 3.2);   // 좌석 아바타가 표시·3.2초 뒤 사라짐을 스스로 처리
end;

// 턴이 새로 시작될 때(같은 턴 안에서 AfterAction이 여러 번 불려도 한 번만) 일정 확률로 그
// 자리 캐릭터의 대사 하나를 말풍선으로 잠깐 띄운다 — 하단 상태문구는 안내용이라 손대지 않고
// 별도 연출로만 추가(캐릭터 개성 표현, 게임다운 느낌).
procedure TGostopBoard.MaybeShowSpeech;
begin
  if not FConfig.Speech then
  begin
    Exit;   // 말풍선 옵션 꺼짐(새 게임 설정에서 변경, 기본 켬)
  end;

  if (FGame = nil) or (FGame.Phase = gpFinished) then
  begin
    Exit;
  end;

  if FGame.Current = FLastSpeechGameIndex then
  begin
    Exit;
  end;

  FLastSpeechGameIndex := FGame.Current;
  if Random(100) >= 40 then
  begin
    Exit;
  end;

  var LSeat := PhysicalPos(FGame.Current);
  var LAvIdx := FSeatAvatar[LSeat];
  var LQCount := TGostopCharacters.QuoteCount(LAvIdx);
  if LQCount = 0 then
  begin
    Exit;
  end;

  FAvatarActors[LSeat].ShowSpeech(TGostopCharacters.QuoteOf(LAvIdx, Random(LQCount)), 3.2);
end;

// 좌석 아바타 옆, 카드 영역과 겹치지 않는 "빈" 쪽에 대사 말풍선 + 꼬리를 그린다. 좌석마다 아바타
// 액터가 자기 말풍선을 소유하므로 전 좌석을 순회해 표시 중인 것만 그린다(여러 좌석 동시 가능).
// 렌더 본문은 Gostop.Board.Render.Overlay 로 분리됨. 텍스트·아바타rect·방향만 뽑아 위임.
procedure TGostopBoard.DrawSpeechBubble;
begin
  for var LP := Low(TSeatPos) to High(TSeatPos) do
  begin
    var LText := FAvatarActors[LP].SpeechText;
    if LText = '' then
    begin
      Continue;
    end;

    // P1(spTop)·P2(spLeft)는 오른쪽(+1), P3(spBottom)·P4(spRight)는 왼쪽(-1)으로 고정
    var LDirX: Single := -1;
    if LP in [spTop, spLeft] then
    begin
      LDirX := 1;
    end;

    TOverlayRender.SpeechBubble(Canvas, LText, SeatAvatarRect(LP), LDirX);
  end;
end;

// 턴 애니메이션 시작 — 진행·표시용 상태 전진·플라이어 렌더는 TTurnAnimation(매니저)이 맡는다.
// 여기서는 출발점(사람=클릭 rect)만 계산해 넘기고, 완료 콜백에서 참조를 끊고 다음 흐름을 잇는다.
procedure TGostopBoard.StartTurnAnimation(const ABefore: TGameState; const AOnDone: TProc);
var
  LOnDone: TProc;   // 클로저가 캡처하므로 var 블록에 둔다
begin
  LOnDone := AOnDone;

  // 출발점: 사람 놓기=클릭한 손패 rect, 그 외=행위자 자리 중심
  var LActorRegion := SeatRegion(PhysicalPos(ABefore.Current));
  var LPlayedFrom := PointF((LActorRegion.Left + LActorRegion.Right) / 2, (LActorRegion.Top + LActorRegion.Bottom) / 2);
  if (ABefore.Current = FHumanIndex) and (FClickRect.Width > 0) then
  begin
    LPlayedFrom := PointF((FClickRect.Left + FClickRect.Right) / 2, (FClickRect.Top + FClickRect.Bottom) / 2);
  end;

  var LAnim := TTurnAnimation.Start(ABefore, FGame, LPlayedFrom, FTurnEvents.ToArray);
  if LAnim = nil then
  begin
    // 애니메이션할 게 없음(고/스톱 등) — 소리는 Start 가 처리, 배너 수집은 호출측 책임(계약)
    CollectTurnEffects;
    if Assigned(LOnDone) then
    begin
      LOnDone();
    end;

    Exit;
  end;

  FTurnAnim := LAnim;
  LAnim.OnDone :=
    procedure
    begin
      // OnDone 규약: 첫 줄에서 참조부터 끊는다 — 아래 콜백(AfterAction 등)이 RState 로
      // 이 판의 표시용 클론을 다시 읽지 않게 한다(객체 해제는 매니저가 콜백 뒤에 수행)
      FTurnAnim := nil;
      if Assigned(LOnDone) then
      begin
        LOnDone();
      end;
    end;
  FAiTimer.Enabled := False;
  FAnimMgr.Add(LAnim);
end;

// 턴 애니 본문(단계 전개·타이밍·플라이어 렌더)은 Gostop.Board.TurnAnim(TTurnAnimation)으로 이동.

procedure TGostopBoard.EnterFlipChoice;
begin
  var LOpts := FEngine.FlipChoiceOptions;
  FChoice.FlipAssets[0] := LOpts[0].AssetId;
  FChoice.FlipAssets[1] := LOpts[1].AssetId;
  FChoice.FlipActive := True;
  FStatus := '뒤집은 패로 가져갈 바닥패를 선택하세요';
  Repaint;
  if Assigned(FOnStateChanged) then
  begin
    FOnStateChanged(Self);
  end;
end;

procedure TGostopBoard.PlayChosen(const AHandIndex: Integer; const AFloorChoice: Integer);
begin
  FChoice.FloorActive := False;
  FHoverHand := -1;
  FTurnEvents.Clear;
  FEngine.FlipChoiceEnabled := True;   // 사람 차례 → 뒤집기 선택 허용
  var LBefore := FGame.Clone;
  FAwaitingGoStop := FEngine.PlayHandCard(AHandIndex, AFloorChoice);
  StartTurnAnimation(LBefore,
    procedure
    begin
      if FGame.Phase = gpAwaitingFlipChoice then
      begin
        EnterFlipChoice;
      end
      else
      begin
        AutoStopIfLastCard;
        AfterAction;
      end;
    end);
end;

// 사람이 지금 '뒤집기만'(카드빚 갚기)을 고를 수 있는가. 엔진의 CanFlipOnly 는 손패 장수를 보지 않으므로
// 손패가 남아 있어도 카드빚이 있으면 고를 수 있다 — 여기서는 그 위에 "지금 사람이 조작 가능한 화면인가"만 얹는다.
function TGostopBoard.HumanCanFlipOnly: Boolean;
begin
  Result := Assigned(FGame) and Assigned(FEngine) and (FHumanIndex >= 0) and (not FSpectator)
    and (FGame.Current = FHumanIndex) and (not FAutoPlay) and (not FAwaitingGoStop)
    and (not Assigned(FTurnAnim)) and (not FDealing) and (not FShuffling) and (not FReplacing)
    and (not FChoice.FloorActive) and (not FChoice.FlipActive) and (not FNegotiating)
    and FEngine.CanFlipOnly;
end;

// 손패를 내지 않고 뒷패만 1장 뒤집어 카드빚을 갚는 사람의 한 턴. 손패가 다 떨어져 자동으로 진행할 때와
// 뒷패를 직접 눌렀을 때가 같은 경로를 타도록 여기 하나로 모은다(뒤집기 선택 허용 여부가 갈리면 안 된다).
procedure TGostopBoard.HumanFlipOnly;
begin
  FChoice.FloorActive := False;
  FHoverHand := -1;
  FClickRect := TRectF.Empty;   // 놓기 애니 출발점 없음(손패를 내지 않는 턴)
  FTurnEvents.Clear;
  FEngine.FlipChoiceEnabled := True;   // 사람 차례 → 뒤집은 패로 가져갈 바닥패 선택 허용
  var LBefore := FGame.Clone;
  FAwaitingGoStop := FEngine.FlipOnly;
  StartTurnAnimation(LBefore,
    procedure
    begin
      if FGame.Phase = gpAwaitingFlipChoice then
      begin
        EnterFlipChoice;
      end
      else
      begin
        AutoStopIfLastCard;
        AfterAction;
      end;
    end);
end;

procedure TGostopBoard.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
  inherited;
  FMousePos := PointF(X, Y);
  FMouseDown := True;
  var LPoint := PointF(X, Y);

  // 일시정지 중엔 재개 버튼만 반응(다른 조작은 전부 무시) — 이 체크가 아래 FPaused 전체 차단보다 먼저 와야
  // 일시정지 상태에서도 재개 버튼을 누를 수 있다
  if FPaused then
  begin
    if FBtnPauseBar.Contains(LPoint) then
    begin
      TogglePause;
    end;

    Exit;
  end;

  // 기리(말번 커팅): 카드 클릭=그 위치 컷 / 퉁=그대로
  if FGiriRite.Active then
  begin
    MouseDownGiri(LPoint);
    Exit;
  end;

  // AI 쇼당 수락/거절은 자식 컨트롤(FShodangDlg)이 클릭을 직접 받으므로 여기서 처리하지 않는다.

  // 광 판매 발표의 클릭 스킵은 자식 컨트롤(FGwangDlg)이 직접 받으므로 여기서 처리하지 않는다.

  // 상단 컨트롤 바 클릭 — 바가 보이는 게임 중에만 처리(타이틀 화면에선 스테일 rect 오작동 방지)
  if ShowControlBar then
  begin
    // 로고 → GitHub 저장소 열기
    if FCreditRect.Contains(LPoint) then
    begin
      TGostopAudio.Instance.Play('ui_click');
      ShellExecute(0, 'open', 'https://github.com/civilian7/gostop', nil, nil, SW_SHOWNORMAL);
      Exit;
    end;

    // 타이틀로 복귀 — 현재 게임을 중지하고 타이틀로. 매치 스냅샷은 DB에 보존돼 '이어하기'로 재개 가능
    if FHomeRect.Contains(LPoint) then
    begin
      TGostopAudio.Instance.Play('ui_click');
      ClearGame;
      Repaint;
      Exit;
    end;

    if FBtnPauseBar.Contains(LPoint) then
    begin
      TogglePause;
      Exit;
    end;

    if FBtnAutoBar.Contains(LPoint) then
    begin
      ToggleAutoPlay;
      Exit;
    end;

    if FMuteRect.Contains(LPoint) then
    begin
      TGostopAudio.Instance.Muted := not TGostopAudio.Instance.Muted;
      TGostopAudio.Instance.Play('ui_click');
      SaveSettings;
      Repaint;
      Exit;
    end;

    // 속도 복귀 버튼 → 표준 속도(1.0×)로 즉시
    if FSpeedResetRect.Contains(LPoint) then
    begin
      FGameSpeed := 1.0;
      FAiTimer.Interval := Round(650 / FGameSpeed);
      TGostopAudio.Instance.Play('ui_click');
      SaveSettings;
      Repaint;
      Exit;
    end;

    if FSpeedRect.Contains(LPoint) then
    begin
      FSpdDragging := True;
      SetSpeedFromX(X);
      Exit;
    end;

    if FVolTrackRect.Contains(LPoint) then
    begin
      FVolDragging := True;
      SetVolumeFromX(X);
      Exit;
    end;
  end;

  // 애니메이션 진행 중엔 그 외 입력 무시(턴 애니·딜 애니·오링 좌석 교체 애니)
  if Assigned(FTurnAnim) or FDealing or FShuffling or FReplacing then
  begin
    Exit;
  end;

  // 자동 진행 중(내 턴을 AI가 대신하는 동안)엔 판 자체에 대한 클릭은 무시(컨트롤 바는 위에서 이미 처리됨)
  if FAutoPlay and (FGame <> nil) and (FGame.Current = FHumanIndex) then
  begin
    Exit;
  end;

  // 타이틀 메뉴(게임 없음): 대전 시작/설정/종료 (선 뽑기·4인 협상 중엔 제외)
  if (FGame = nil) and (not FSeonPick.Active) and (not FNegotiating) then
  begin
    MouseDownTitleArea(LPoint);
    Exit;
  end;

  // 아바타 선택 오버레이: 하나 고르거나 밖을 누르면 닫기
  if FAvatarPicking then
  begin
    MouseDownAvatarPicker(LPoint);
    Exit;
  end;

  // 내 아바타 클릭 → 아바타 선택 열기(게임 화면에서, 관전 모드 제외)
  if (FGame <> nil) and (not FSeonPick.Active) and (not FSpectator) and Assigned(FRoster.Pool) and (FRoster.Pool.Count > 0)
    and FMyAvatarRect.Contains(LPoint) then
  begin
    TGostopAudio.Instance.Play('ui_click');
    FAvatarPicking := True;
    Repaint;
    Exit;
  end;

  // 선 뽑기: 내 카드를 클릭해 뒤집기
  if FSeonPick.Active then
  begin
    MouseDownSeonPick(LPoint);
    Exit;
  end;

  // 보너스 뽑기: 펼쳐진 뒷패에서 한 장 클릭(사람 차례일 때만)
  if (FGame <> nil) and (FGame.Phase = gpAwaitingBonusDraw) then
  begin
    MouseDownBonusDraw(LPoint);
    Exit;
  end;

  // 게임 종료 정산창의 버튼 클릭은 자식 컨트롤(FGameOverDlg)이 직접 받으므로 여기서 처리하지 않는다.

  // 고/스톱 대기는 자식 컨트롤(FGoStopDlg)이 클릭을 직접 받으므로 여기서 처리하지 않는다.

  // 쇼당 걸기 버튼(사람 차례에 가능할 때만 표시됨)
  if (not FBtnShodang.IsEmpty) and FBtnShodang.Contains(LPoint) and HumanCanShodang then
  begin
    TGostopAudio.Instance.Play('ui_click');
    HumanCallShodang;
    Exit;
  end;

  // 뒤집기 선택 대기: 강조된 후보(바닥 2장) 중 하나를 클릭하면 그 패로 확정
  if FChoice.FlipActive and (FGame <> nil) and (FGame.Phase = gpAwaitingFlipChoice) then
  begin
    MouseDownFlipChoice(LPoint);
    Exit;
  end;

  // 협상: 왼쪽=참가/광팔기, 오른쪽=포기/안팔기 (사람의 논리 좌석에 따라 슬롯 매핑)
  if FNegotiating then
  begin
    MouseDownNegotiation(LPoint);
    Exit;
  end;

  if (FGame = nil) or (FGame.Phase <> gpPlaying) or (FGame.Current <> FHumanIndex) then
  begin
    Exit;
  end;

  // 선택 모드: 강조된 후보(바닥 같은 월) 클릭
  if FChoice.FloorActive then
  begin
    MouseDownFloorChoice(LPoint);
    Exit;
  end;

  // 카드빚(폭탄)이 남았으면 뒷패 더미를 눌러 손패를 내지 않고 뒤집기만 할 수 있다
  if HumanCanFlipOnly and (not FStockRect.IsEmpty) and FStockRect.Contains(LPoint) then
  begin
    TGostopAudio.Instance.Play('ui_click');
    HumanFlipOnly;
    Exit;
  end;

  // 일반 모드: 오른쪽(위에 겹친) 손패부터 히트 테스트
  MouseDownPlayHand(LPoint);
end;

procedure TGostopBoard.MouseDownGiri(const LPoint: TPointF);
begin
  // AI(또는 관전) 말번의 기리는 보여주기만 하고 자동으로 결정되므로, 사람 클릭은 무시
  if FSpectator or (MalbeonPos <> spBottom) then
  begin
    Exit;
  end;

  // 이미 결정 연출(모으기·가르기)이 진행 중이면 추가 클릭 무시
  if not FGiriRite.CanAcceptClick then
  begin
    Exit;
  end;

  if FBtnTung.Contains(LPoint) then
  begin
    TGostopAudio.Instance.Play('ui_click');
    FGiriRite.HumanChoose(-1);   // 퉁(컷 안 함)
    Exit;
  end;

  // 부채꼴로 겹친 카드이므로 나중에 그린(위에 보이는) 카드부터 판정
  for var K := FGiriRects.Count - 1 downto 0 do
  begin
    if FGiriRects[K].Contains(LPoint) then
    begin
      TGostopAudio.Instance.Play('ui_click');
      FGiriRite.HumanChoose(K);
      Exit;
    end;
  end;
end;

// 타이틀 화면(게임 없음) 클릭 디스패치: 프로그램정보 → 설정창 → 대전설정 다이얼로그 → 타이틀 버튼 순
procedure TGostopBoard.MouseDownTitleArea(const LPoint: TPointF);
begin
  // 프로그램정보·설정 다이얼로그는 자식 컨트롤이 클릭을 직접 받는다. 아바타 피커(설정 다이얼로그가
  // 숨은 채 보드가 그림)와 대전설정만 여기서 처리.
  if FAvatarPicking then
  begin
    for var K := 0 to FAvatarRects.Count - 1 do
    begin
      if FAvatarRects[K].Contains(LPoint) then
      begin
        TGostopAudio.Instance.Play('ui_select');
        SetHumanAvatar(K);
        Break;
      end;
    end;

    FAvatarPicking := False;
    ShowSettingsDialog;   // 설정으로 복귀(바뀐 아바타 반영)
    Exit;
  end;

  // 대전설정 다이얼로그는 자식 컨트롤(FMatchSetupDlg)이 클릭을 직접 받는다.

  MouseDownTitleButtons(LPoint);
end;

procedure TGostopBoard.MouseDownTitleButtons(const LPoint: TPointF);
begin
  // 프로필 미설정이면 새게임·이어하기는 비활성 — 클릭 무시(버튼도 회색으로 그려짐)
  if FBtnMenuProfile.Contains(LPoint) then
  begin
    TGostopAudio.Instance.Play('ui_click');
    if Assigned(FOnEditProfile) then
    begin
      FOnEditProfile(Self);
    end;

    Exit;
  end;

  if FBtnMenuContinue.Contains(LPoint) and HasProfile and CanResumeMatch then
  begin
    // 이어하기: 직전에 끝낸 매치 설정(인원·난이도·머니·전적)을 DB 스냅샷에서 읽어
    // 새 대전 설정 없이 같은 게임모드로 바로 다음 판을 시작한다.
    TGostopAudio.Instance.Play('ui_click');
    if not LoadSavedGame then
    begin
      FStatus := '이어할 게임 정보를 불러오지 못했습니다';
      Repaint;
    end;
  end
  else
  if FBtnMenuNew.Contains(LPoint) and HasProfile then
  begin
    TGostopAudio.Instance.Play('ui_click');
    // 인원수 기본값: 직전 매치 인원(있으면) 유지, 없으면 3인
    if not (FSetupCount in [2, 3, 4]) then
    begin
      if FPlayerCount in [2, 3, 4] then
      begin
        FSetupCount := FPlayerCount;
      end
      else
      begin
        FSetupCount := 3;
      end;
    end;

    ShowSettingsDialog;
  end
  else
  if FBtnMenuExit.Contains(LPoint) and Assigned(FOnExitRequest) then
  begin
    FOnExitRequest(Self);
  end
  else
  if FBtnMenuInfo.Contains(LPoint) then
  begin
    TGostopAudio.Instance.Play('ui_click');
    if FInfoDlg = nil then
    begin
      FInfoDlg := TProgramInfoDialog.Create(Self);   // Owner=보드(자동 해제)
      FInfoDlg.Parent := Self;                        // Parent 먼저 지정
      FInfoDlg.Align := TAlignLayout.Contents;        // 보드 전체를 덮는 모달 오버레이
    end;

    FInfoDlg.Popup;
  end;
end;

procedure TGostopBoard.MouseDownAvatarPicker(const LPoint: TPointF);
begin
  for var K := 0 to FAvatarRects.Count - 1 do
  begin
    if FAvatarRects[K].Contains(LPoint) then
    begin
      TGostopAudio.Instance.Play('ui_select');
      SetHumanAvatar(K);
      Break;
    end;
  end;

  FAvatarPicking := False;
  Repaint;
end;

procedure TGostopBoard.MouseDownSeonPick(const LPoint: TPointF);
begin
  if FSeonPick.CanHumanReveal and FSeonRect[spBottom].Contains(LPoint) then
  begin
    FSeonPick.RevealHuman;
  end;
end;

procedure TGostopBoard.MouseDownBonusDraw(const LPoint: TPointF);
begin
  if (FGame.Current = FHumanIndex) and (not Assigned(FPickAnim)) then
  begin
    for var K := FBonusRects.Count - 1 downto 0 do
    begin
      if FBonusRects[K].Contains(LPoint) then
      begin
        TGostopAudio.Instance.Play('ui_click');
        StartBonusPick(K);
        Break;
      end;
    end;
  end;
end;

procedure TGostopBoard.MouseDownFlipChoice(const LPoint: TPointF);
begin
  for var K := 0 to FFloorRects.Count - 1 do
  begin
    // 애니 직후 스테일 rect 방어 — 자매 함수(MouseDownFloorChoice)와 동일한 인덱스 가드
    var LRealFloor := FFloorIndexMap[K];
    if (LRealFloor < 0) or (LRealFloor >= FGame.Floor.Count) then
    begin
      Continue;
    end;

    var LAsset := FGame.Floor[LRealFloor].AssetId;
    if ((LAsset = FChoice.FlipAssets[0]) or (LAsset = FChoice.FlipAssets[1])) and FFloorRects[K].Contains(LPoint) then
    begin
      var LOrd := 0;
      if LAsset = FChoice.FlipAssets[1] then
      begin
        LOrd := 1;
      end;

      TGostopAudio.Instance.Play('ui_click');
      FChoice.FlipActive := False;
      FTurnEvents.Clear;
      var LBefore := FGame.Clone;
      FAwaitingGoStop := FEngine.ResolveFlipChoice(LOrd);
      StartTurnAnimation(LBefore,
        procedure
        begin
          AutoStopIfLastCard;
          AfterAction;
        end);
      Exit;
    end;
  end;
end;

// 협상 순서 연출: 판 전체를 어둡게 덮고 지금 말할 사람의 아바타 패널만 다시 밝게 올린다.
//
// 강조 대상은 좌석 영역(SeatRegion)이 아니라 아바타 패널(PlayerPanelRect)이다 — 좌석 영역은
// 카드까지 담는 레이아웃 구획이라 좌/우는 화면 높이만큼의 기둥이고 아바타는 그 한쪽 끝에 몰려 있다.
// 게다가 위 자리 패널은 자기 좌석 영역 아래로 넘쳐서, 영역만 덮으면 아바타가 잘린다.
// 카드가 깔린 플레이 중엔 좌석 영역 강조가 맞지만(현재 턴 표시), 카드가 없는 이 단계에선
// 사람이 곧 아바타 패널이다.
procedure TGostopBoard.DrawNegotiationSpotlight;
begin
  // 판 전체 딤(검정 65%). 상단 컨트롤 바는 게임 진행과 무관한 조작부라 덮지 않는다
  Canvas.FillRound(RectF(0, BarInset, Width, Height), 0, $A6000000);

  if FNegSpotlight < 0 then
  begin
    Exit;
  end;

  var LFocus := SeatPosOfLogical(FNegSpotlight);
  DrawPlayerPanel(LFocus);   // 딤 위에 다시 그려 이 자리만 원래 밝기로 되살린다
  Canvas.StrokeRound(PlayerPanelRect(LFocus), 10, $FFE8C25A, 3);
end;

// 광팔기(FNegIsSell=True) 결정만 여기서 처리한다 — 이 화면은 목함 다이얼로그가 아니라 보드에 직접
// 그려지므로 클릭을 보드가 받는다. 참가/포기는 자식 다이얼로그(FNegDlg)가 직접 받아 NegotiationDecide 로.
procedure TGostopBoard.MouseDownNegotiation(const LPoint: TPointF);
begin
  if not FNegIsSell then
  begin
    // 순서 연출 중이거나 참가/포기 다이얼로그가 떠 있는 동안엔 여기서 받을 게 없다.
    // (버튼 rect 는 광팔기 화면에서만 갱신되므로, 가드가 없으면 옛 rect 에 클릭이 걸려
    //  진행 중인 협상 순서를 건너뛰고 확정돼 버린다.)
    Exit;
  end;

  var LLeft := FBtnJoin.Contains(LPoint);      // 광팔기
  var LRight := FBtnGiveUp.Contains(LPoint);   // 안팔기
  if LLeft or LRight then
  begin
    TGostopAudio.Instance.Play('ui_click');
    ResolveNegotiation(False, False, LLeft);   // 사람=P4: 광팔기=왼쪽
  end;
end;

procedure TGostopBoard.MouseDownFloorChoice(const LPoint: TPointF);
begin
  for var K := 0 to FFloorRects.Count - 1 do
  begin
    var LRealFloor := FFloorIndexMap[K];
    if (LRealFloor >= 0) and (LRealFloor < FGame.Floor.Count) and
      (FGame.Floor[LRealFloor].Month = FChoice.Month) and FFloorRects[K].Contains(LPoint) then
    begin
      TGostopAudio.Instance.Play('ui_click');
      PlayChosen(FChoice.HandIndex, FloorMatchOrdinal(LRealFloor, FChoice.Month));
      Exit;
    end;
  end;
end;

procedure TGostopBoard.MouseDownPlayHand(const LPoint: TPointF);
begin
  for var K := FHandRects.Count - 1 downto 0 do
  begin
    if FHandRects[K].Contains(LPoint) then
    begin
      var LRealIdx := FHandIndexMap[K];
      if (LRealIdx < 0) or (LRealIdx >= FGame.Player(FHumanIndex).Hand.Count) then
      begin
        Exit;   // 애니 직후 스테일 rect — 다음 Repaint까지 무시
      end;

      FClickRect := FHandRects[K];   // 놓기 애니 출발점
      var LCard := FGame.Player(FHumanIndex).Hand[LRealIdx];
      var LMonth := LCard.Month;

      // 폭탄: 같은 월 3장 보유 + 바닥에 그 월이 있으면 폭탄으로 처리
      var LHandMonthCount := 0;
      for var LHandCard in FGame.Player(FHumanIndex).Hand do
      begin
        if LHandCard.Month = LMonth then
        begin
          Inc(LHandMonthCount);
        end;
      end;

      if (LCard.Kind <> hkBonus) and (LHandMonthCount >= 3) and FEngine.CanBomb(LMonth) then
      begin
        FChoice.FloorActive := False;
        FHoverHand := -1;
        FTurnEvents.Clear;
        var LBefore := FGame.Clone;
        FAwaitingGoStop := FEngine.PlayBomb(LMonth);
        StartTurnAnimation(LBefore,
          procedure
          begin
            AutoStopIfLastCard;
            AfterAction;
          end);
        Exit;
      end;

      // 바닥 같은 월 2장이 '종류가 서로 다를 때만' 선택(같은 종류면 골라도 무의미 → 자동)
      var LMatchCount := 0;
      var LK0 := hkJunk;
      var LK1 := hkJunk;
      for var LFloorCard in FGame.Floor do
      begin
        if LFloorCard.Month = LMonth then
        begin
          if LMatchCount = 0 then
          begin
            LK0 := LFloorCard.Kind;
          end
          else
          if LMatchCount = 1 then
          begin
            LK1 := LFloorCard.Kind;
          end;

          Inc(LMatchCount);
        end;
      end;

      // 뻑 더미(짝 없이 쌓여 대기 중인 패)면 선택 없이 전부 가져가야 하므로 선택 UI를 건너뛴다
      if (LMatchCount = 2) and (LK0 <> LK1) and (LCard.Kind <> hkBonus) and (not FGame.BbeokCreator.ContainsKey(LMonth)) then
      begin
        TGostopAudio.Instance.Play('ui_select');
        FChoice.FloorActive := True;
        FChoice.HandIndex := LRealIdx;
        FChoice.Month := LMonth;
        FStatus := '가져갈 바닥패를 선택하세요(노란 테두리)';
        Repaint;
        if Assigned(FOnStateChanged) then
        begin
          FOnStateChanged(Self);
        end;
      end
      else
      begin
        PlayChosen(LRealIdx, 0);
      end;

      Exit;
    end;
  end;
end;

procedure TGostopBoard.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
  inherited;
  FMousePos := PointF(X, Y);
  FMouseDown := False;
  if FVolDragging or FSpdDragging then
  begin
    SaveSettings;   // 볼륨·배속 변경 확정 저장
  end;

  FVolDragging := False;
  FSpdDragging := False;
  Repaint;   // 눌림 효과 해제 반영
end;

procedure TGostopBoard.MouseMove(Shift: TShiftState; X, Y: Single);
begin
  inherited;
  FMousePos := PointF(X, Y);

  // 마우스 이동마다 무조건 다시 그리지 않는다 — 정지 화면에서도 매 프레임 전체 장면을 재렌더하던
  // 것을, 호버 대상 rect 가 바뀔 때만 다시 그리도록 제한(버튼 호버 효과는 그대로 유지)
  var LZone := HotZoneAt(FMousePos);
  if LZone <> FLastHotZone then
  begin
    FLastHotZone := LZone;
    Repaint;
  end;

  // 슬라이더 드래그
  if FVolDragging then
  begin
    SetVolumeFromX(X);
    Exit;
  end;

  if FSpdDragging then
  begin
    SetSpeedFromX(X);
    Exit;
  end;

  var LNew := -1;
  if (FGame <> nil) and (not Assigned(FTurnAnim)) and (FGame.Phase = gpPlaying) and (FGame.Current = FHumanIndex) and (not FChoice.FloorActive) then
  begin
    var LPoint := PointF(X, Y);
    for var K := FHandRects.Count - 1 downto 0 do
    begin
      if FHandRects[K].Contains(LPoint) then
      begin
        LNew := K;
        Break;
      end;
    end;
  end;

  if LNew <> FHoverHand then
  begin
    if LNew >= 0 then
    begin
      TGostopAudio.Instance.Play('ui_hover');
    end;

    FHoverHand := LNew;
    Repaint;
  end;

  // 보너스패 뒷패 뽑기: 사람 차례에 펼쳐진 패 위 호버 추적(손패 호버와 동일한 방식)
  var LNewBonus := -1;
  if (FGame <> nil) and (not Assigned(FTurnAnim)) and (FGame.Phase = gpAwaitingBonusDraw)
    and (FGame.Current = FHumanIndex) and (not Assigned(FPickAnim)) then
  begin
    var LPoint := PointF(X, Y);
    for var K := FBonusRects.Count - 1 downto 0 do
    begin
      if FBonusRects[K].Contains(LPoint) then
      begin
        LNewBonus := K;
        Break;
      end;
    end;
  end;

  if LNewBonus <> FHoverBonus then
  begin
    if LNewBonus >= 0 then
    begin
      TGostopAudio.Instance.Play('ui_hover');
    end;

    FHoverBonus := LNewBonus;
    Repaint;
  end;

  // 기리: 사람이 말번일 때만 마우스로 호버 추적(보너스 뽑기와 동일한 방식). AI/관전 차례의 호버는
  // 컨트롤러가 훑어보기 연출로 직접 제어하므로, 사람 마우스 이동으로 건드리지 않는다
  if FGiriRite.CanAcceptClick and (not FSpectator) and (MalbeonPos = spBottom) then
  begin
    var LNewGiri := -1;
    var LPoint := PointF(X, Y);
    for var K := FGiriRects.Count - 1 downto 0 do
    begin
      if FGiriRects[K].Contains(LPoint) then
      begin
        LNewGiri := K;
        Break;
      end;
    end;

    if LNewGiri <> FGiriRite.HoverIndex then
    begin
      if LNewGiri >= 0 then
      begin
        TGostopAudio.Instance.Play('ui_hover');
      end;

      FGiriRite.HoverIndex := LNewGiri;
      Repaint;
    end;
  end;
end;

procedure TGostopBoard.DoMouseLeave;
begin
  inherited;
  FMousePos := PointF(-1, -1);   // 화면 밖 좌표 → 모든 버튼 호버 해제
  FMouseDown := False;
  FVolDragging := False;
  FSpdDragging := False;
  FHoverHand := -1;
  FHoverBonus := -1;
  FGiriRite.HoverIndex := -1;
  FLastHotZone := TRectF.Empty;
  Repaint;   // 버튼·손패 호버 해제 반영(개별 조건부 Repaint 는 이 한 번으로 충분)
end;
{$ENDREGION}

end.
