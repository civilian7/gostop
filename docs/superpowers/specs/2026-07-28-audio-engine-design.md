# 오디오 백엔드 재설계 — N버스 폴리포닉 게임 오디오 엔진

**작성일**: 2026-07-28
**배경**: [`docs/game-feel-audit.md`](../../game-feel-audit.md) §1 "사운드 — 품질/아키텍처"에서 지적된 백엔드 한계(개별 채널 볼륨/우선순위/덕킹 없음, BGM 스트리밍 없음)를 해결하기 위한 설계. 4개 개선 영역(사운드/애니메이션/이벤트커버리지/캐릭터대사) 중 사운드부터 진행하기로 하고, 사운드 안에서도 백엔드 아키텍처를 먼저 다룬다.

**범위**: 이 스펙은 **재생 엔진(버스·덕킹·폴리포니) 아키텍처**만 다룬다. 다음은 명시적으로 범위 밖 — 별도 후속 스펙:
- **사운드 큐 에디터**(여러 클립을 타임라인에 배치해 하나의 합성 효과로 저장·재생하는 GUI 툴, 예: 폭탄 SFX 위에 "폭탄이닷~!" 보이스를 겹쳐 재생) — 이 엔진 위에 얹는 후속 레이어
- SFX/나레이터/캐릭터보이스/BGM **콘텐츠 자체의 재생성**(TTS/SFX 생성)
- 애니메이션 juice, 이벤트 배선, 캐릭터 대사 컨텍스트 매칭(감사 문서 §2~4)

---

## 1. 기존 자산 재사용

새로 XAudio2를 바인딩하거나 별도 Opus DLL을 만들 필요가 없다 — `C:\works\COMPONENT\multimedia\audio`에 이미 다음이 구현·검증되어 있음(네이티브 `sc_audio.dll` + Delphi 래퍼):

- **`TSCAudioMixer`/`TSCAudioMixerStream`**(`SCAudio.Mixer.pas`): 여러 스트림을 동시에 소프트웨어 믹싱해 **내장 WASAPI로 재생**. 스트림별 독립 볼륨/뮤트 + 마스터 볼륨/뮤트 이미 지원. 스트림은 Opus 패킷을 `PushPacket`으로 입력받아 내부 지터버퍼에 쌓고 20ms 주기로 디코드·믹싱.
- **`TSCOpusEncoder`/`TSCOpusDecoder`**(`SCAudio.Opus.pas`): PCM float32 ↔ Opus 패킷 변환. `ReadAllPackets`로 한 클립 전체를 패킷 배열로 동기 인코딩 가능.
- **`TSCAudioPlayer`**(`SCAudio.Player.pas`): WAV 로드(PCM16/Float32) + 단일 스트림 재생 참고 구현(WAV 파싱 로직 재사용 가능).

이번 작업은 **이 위에 게임向 N버스 폴리포니 레이어를 얹는 것**이며, gostop 전용이 아니라 COMPONENT의 재사용 컴포넌트로 만든다(사용자 지시 — "오디오는 재사용이 가능하도록 독립적인 엔진으로 만들어서 사용").

---

## 2. 아키텍처

```mermaid
graph TD
    SCM[TSCAudioMixer<br/>기존 SCAudio 컴포넌트] --> WASAPI[WASAPI 출력<br/>내장]
    subgraph NEW["신규: SCAudio.GameMixer.pas (COMPONENT 재사용 유닛)"]
        GB[TSCGameAudioBus<br/>범용 N버스 게임오디오 레이어]
    end
    GB -->|스트림 19개 관리| SCM
    subgraph GOSTOP["gostop 전용 (Gostop.Media.Audio.pas, 축소)"]
        GA[에셋 경로·이벤트enum 매핑<br/>얇은 어댑터]
    end
    GA --> GB
```

### 2-1. `SCAudio.GameMixer.pas`(신규, `C:\works\COMPONENT\multimedia\audio\src\`)

게임 로직·에셋 명명 규칙을 전혀 모르는 범용 컴포넌트. `FBAudio.dpk`에 유닛 추가(단, VCL 비의존이라 exe 빌드 시엔 소스 서치 경로로도 사용 가능 — gostop처럼 FMX 프로젝트는 패키지 링크 대신 유닛 서치 경로로 필요한 소스만 가져다 씀).

```pascal
type
  TSCGameBusDef = record
    Name: string;        // 'sfx' / 'narration' / 'voice' / 'music' 등, 자유
    Polyphony: Integer;  // 동시 스트림 수(1 = 단일, N = 라운드로빈 풀)
  end;

  TSCGameAudioBus = class
  public
    constructor Create(const ABuses: TArray<TSCGameBusDef>; const ASampleRate: UInt32 = 48000);
    destructor Destroy; override;

    // 클립 캐시: WAV 파일을 로드해 Opus 패킷 배열로 인코딩·캐싱(최초 1회)
    procedure LoadClip(const AName, AFileName: string);

    // 재생: 지정 버스의 다음 가용(라운드로빈) 스트림에 클립을 재생
    procedure PlayClip(const ABus, AClipName: string);
    // 즉시 컷+교체(나레이터/보이스처럼 폴리포니=1인 버스에서 새 요청 시)
    procedure CutAndPlay(const ABus, AClipName: string);
    // 폴리포니 2인 버스(music) 전용 — 유휴 슬롯에서 새 트랙 페이드인 + 기존 슬롯 페이드아웃
    procedure CrossfadeMusic(const ABus, AClipName: string; ADurationMs: Integer = 500);
    procedure StopBus(const ABus: string);

    // 버스 볼륨(0.0~1.0), 마스터 볼륨은 내부 TSCAudioMixer.Volume 위임
    procedure SetBusVolume(const ABus: string; AVolume: Single);
    property MasterVolume: Single read GetMasterVolume write SetMasterVolume;
    property Muted: Boolean read GetMuted write SetMuted;

    // 덕킹 규칙 등록: ATriggerBus에 재생이 시작되면 ATargetBus 볼륨을 AAmount로 페이드
    procedure SetDucking(const ATriggerBus, ATargetBus: string; AAmount: Single;
      AAttackMs, AReleaseMs: Integer);
    // 매 프레임 호출(볼륨 페이드 보간 — 델타 ms 필요)
    procedure Update(const ADeltaMs: Single);
  end;
```

- **폴리포니 풀**: 버스 정의의 `Polyphony`만큼 `TSCAudioMixerStream`을 생성자에서 미리 만들어 두고, `PlayClip`은 라운드로빈으로 재사용(기존 waveOut 로직과 동일 개념).
- **즉시 컷(`CutAndPlay`)**: 폴리포니=1 버스 전용. 대기 중인 패킷을 지울 네이티브 API가 없으므로 **스트림 remove+add로 재생성**해 컷 구현(스트림 객체 자체가 가벼워 빈도(턴당 최대 1회 수준)에서 문제 없음 — 실측 필요 시 후속 조정).
- **BGM 루프**: 클립의 총 재생시간(패킷 수×20ms)을 계산해 두고, `Update`에서 남은 시간이 소진되면 자동으로 같은 클립을 재푸시.
- **덕킹**: `Update(ADeltaMs)`에서 트리거 버스의 "재생 중" 여부(마지막 `PlayClip`/`CutAndPlay` 후 클립 길이만큼 경과 전)를 보고 타깃 버스 볼륨을 목표치로 선형 보간. gostop 쪽에서 `Update`를 기존 16ms 애니메이션 타이머 틱에 얹어 호출(신규 타이머 불필요).

### 2-2. `Gostop.Media.Audio.pas`(대폭 축소)

```pascal
TGostopAudio = class  // 기존 싱글턴 유지
private
  FEngine: TSCGameAudioBus;  // sfx(16) / narration(1) / voice(1) / music(2)
public
  procedure Play(const AName: string);                    // → sfx
  procedure PlayEvent(const AKind: TPlayEventKind);        // 기존 매핑 유지, 내부에서 Play 호출
  procedure PlayNarration(const AName: string);            // → narration, CutAndPlay
  procedure PlayVoice(AAvatarIndex, ASlot: Integer);        // → voice, CutAndPlay, 파일명 조립
  procedure PlayMusic(const AName: string);                 // → music, CrossfadeMusic(name, 500)
  procedure StopMusic;
  property MasterVolume ...; // 기존 Volume 유지(하위호환)
  property SfxVolume/NarratorVolume/VoiceVolume/MusicVolume: Single ...; // 신규
end;
```

기존 호출부(`Play('card_place')` 등 100여 곳)는 **시그니처 무변경**이라 수정 불필요. `PlayEvent`도 기존 케이스문 그대로 유지하고 내부만 `Play`로 위임.

---

## 3. 버스 구성 확정값

| 버스 | 폴리포니 | 새 요청 시 동작 | 비고 |
|------|----------|------------------|------|
| sfx | 16 | 라운드로빈 재사용 | 카드 소리 등 |
| narration | 1 | 즉시 컷+교체 | 아케이드 아나운서 멘트 |
| voice | 1 | 즉시 컷+교체 | 캐릭터 대사(20인×6슬롯) |
| music | **2** | `CrossfadeMusic(name, durationMs)` — 두 슬롯을 번갈아 사용해 이전 트랙 페이드아웃+새 트랙 페이드인 동시 진행(기본 0.5초) | BGM 루프 |

**BGM 크로스페이드가 폴리포니 1로는 불가능**(이전 트랙이 사라지는 동안 새 트랙이 이미 들려야 하므로 두 스트림이 동시에 필요)해 music 버스만 폴리포니 2로 설계. `TSCGameAudioBus`에 `PlayClip`/`CutAndPlay`와 별개로 `CrossfadeMusic` 전용 메서드를 추가해, 두 슬롯 중 유휴 슬롯에 새 트랙을 0볼륨으로 시작시키며 현재 재생 슬롯과 볼륨을 서로 반대로 선형 보간(둘 다 `Update`가 처리).

**덕킹 규칙**: `narration→music`, `voice→music` 둘 다 등록. 대상(-6dB, 약 0.5배), 어택 즉시(다음 프레임 반영), 릴리즈 0.2~0.3초.

---

## 4. 파일 포맷

- **마스터 에셋을 48kHz WAV로 통일**(기존 44.1kHz 규격에서 상향 — Opus 네이티브 샘플레이트라 리샘플러 구현 불필요). 이번 전량 재생성(감사 문서 §1-3) 시점에 맞춰 규격 변경.
- 런타임: WAV 로드 → `TSCOpusEncoder.Encode`+`ReadAllPackets`로 Opus 패킷 배열 생성·캐싱(최초 1회, 이후 재생은 패킷만 사용) — 별도 `.opus` 파일로 사전 인코딩해 배포할지는 후속 최적화(현재는 WAV 원본만 배포하고 런타임 인코딩으로 충분).

---

## 5. 설정 저장

`gostop.ini`에 `[Audio]` 섹션 신규: `MasterVolume`(기존 유지) + `SfxVolume`/`NarratorVolume`/`VoiceVolume`/`MusicVolume`(각 0.0~1.0, 기본 1.0). **UI 슬라이더 추가는 이번 스코프 밖**(프로퍼티+저장 배선까지만 — 추후 설정 화면에 노출).

---

## 6. 향후 확장 지점 (설계에 이미 반영됨 — 별도 작업 아님)

- **사운드 큐 시스템**(후속 스펙): `PlayClip(bus, name)`이 "지금 재생"만 하는 저수준 원시 동작이므로, 향후 큐 플레이어가 타임라인의 각 레이어를 정해진 시각에 이 `PlayClip`을 호출하는 방식으로 얹을 수 있다 — **엔진 API 자체는 수정 불필요**.
- **볼륨/덕킹 UI**: 프로퍼티가 이미 있으므로 설정 화면에 슬라이더만 추가하면 됨.

---

## 7. 리스크 / 미해결 사항

- **스트림 컷 비용 미검증**: `CutAndPlay`의 remove+add 방식이 실제로 끊김 없이 매끄러운지(클릭 노이즈 등) 구현 후 청음 검증 필요.
- **BGM 루프 이음매**: 패킷 재푸시 시점의 오차(±16ms 애니 틱 해상도)로 루프 지점에 미세한 끊김 가능 — 필요 시 짧은 크로스페이드로 보완(후속).
- **XAudio2 대안 대비 지연/CPU 비용**: 소프트웨어 믹싱(20ms 프레임)이라 XAudio2 하드웨어 믹싱보다 레이턴시가 약간 크나(체감 무관한 수준으로 예상), 실측은 구현 후 진행.

---

## 8. 검증 방법

- 콘솔 검증기(스크래치, 프로젝트 미포함)로 버스별 재생·덕킹 타이밍·볼륨 보간을 수치로 확인(기존 프로젝트 관례 — 헤드리스 로직 검증 우선, 실제 청음은 사용자 실행 확인).
- 청음 확인 필요 항목(사용자 몫): 덕킹 자연스러움, 컷 시 클릭노이즈 유무, BGM 루프 이음매.
