"""패 돌리는 소리(card_swoosh.wav)를 절차 합성한다.

카드가 날아가는 "슉~" 소리. 실물 카드가 스칠 때 나는 건 결국 노이즈인데, 그 노이즈의 '밝기'가
위에서 아래로 훑고 지나가는 것이 슉으로 들린다. 그래서 백색 노이즈를 중심 주파수가 하강하는
대역통과 필터에 통과시키고, 빠른 어택 + 완만한 감쇠 엔벨로프를 씌운다.

출력 포맷은 44.1kHz · 16bit · 스테레오로 고정한다 — 게임의 waveOut 장치가 이 포맷으로 열려 있고
로더(TGostopAudio)는 WAV 의 data 청크를 그대로 실어 보내므로, 포맷이 다르면 피치·속도가 틀어진다.

사용법:
    python scripts/make_swoosh.py [출력경로]
기본 출력: assets/audio/card_swoosh.wav

소리가 마음에 안 들면 아래 파라미터만 조정해 다시 뽑으면 된다.
"""

import math
import random
import struct
import sys
import wave
from pathlib import Path

RATE = 44100
CHANNELS = 2
DURATION = 0.28        # 전체 길이(초) — 짧아야 딜 리듬(묶음 340ms)을 방해하지 않는다
ATTACK = 0.035         # 어택(초). 짧을수록 '탁'에 가깝고 길수록 '슈'에 가깝다
SWEEP_HZ = (5200, 900)  # 대역통과 중심 주파수: 밝은 데서 어두운 쪽으로 훑어 내린다
BANDWIDTH_Q = 1.6      # 클수록 좁은 대역(쇳소리), 작을수록 넓은 대역(바람소리)
STEREO_SKEW = 0.35     # 좌우 스윕 시작 차이(0=모노처럼, 1=과하게 벌어짐)
PEAK = 0.42            # 최종 피크 레벨(0~1). 다른 효과음보다 튀지 않게 낮게 잡는다


def envelope(t: float) -> float:
    """빠르게 차고 완만하게 빠지는 엔벨로프(0~1)."""
    if t < ATTACK:
        return t / ATTACK
    # 감쇠 구간: 지수 감쇠에 꼬리를 부드럽게 자르는 코사인 페이드를 겹친다
    decay_t = (t - ATTACK) / max(DURATION - ATTACK, 1e-6)
    return math.exp(-3.4 * decay_t) * (0.5 + 0.5 * math.cos(math.pi * min(decay_t, 1.0)))


def sweep_channel(n_samples: int, skew: float, seed: int) -> list[float]:
    """노이즈를 하강 스윕 대역통과에 통과시킨 한 채널을 만든다.

    2극 상태변수 필터(state-variable filter)를 샘플마다 계수를 바꿔가며 돌린다 —
    계수가 시간에 따라 변해야 '훑고 지나가는' 느낌이 난다.
    """
    rng = random.Random(seed)
    low = 0.0
    band = 0.0
    out = []
    for i in range(n_samples):
        t = i / RATE
        progress = min(1.0, t / DURATION)
        # 스윕은 로그 보간(귀는 주파수를 비율로 듣는다) + 좌우 시작점을 살짝 어긋냄
        skewed = min(1.0, max(0.0, progress + skew))
        f0 = SWEEP_HZ[0] * ((SWEEP_HZ[1] / SWEEP_HZ[0]) ** skewed)

        f = 2.0 * math.sin(math.pi * min(f0, RATE * 0.45) / RATE)
        q = 1.0 / BANDWIDTH_Q

        noise = rng.uniform(-1.0, 1.0)
        low += f * band
        high = noise - low - q * band
        band += f * high

        out.append(band * envelope(t))

    return out


def normalize(chans: list[list[float]]) -> None:
    peak = max((abs(v) for ch in chans for v in ch), default=0.0)
    if peak <= 0:
        return

    gain = PEAK / peak
    for ch in chans:
        for i, v in enumerate(ch):
            # tanh 소프트 클립으로 거친 피크만 둥글린다(딱딱한 클리핑 방지)
            ch[i] = math.tanh(v * gain * 1.15)


def main() -> None:
    out_path = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("assets/audio/card_swoosh.wav")
    n = int(RATE * DURATION)

    left = sweep_channel(n, -STEREO_SKEW * 0.5, seed=20260813)
    right = sweep_channel(n, +STEREO_SKEW * 0.5, seed=20260814)
    normalize([left, right])

    frames = bytearray()
    for i in range(n):
        frames += struct.pack("<hh",
                              int(max(-1.0, min(1.0, left[i])) * 32767),
                              int(max(-1.0, min(1.0, right[i])) * 32767))

    out_path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(out_path), "wb") as w:
        w.setnchannels(CHANNELS)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(bytes(frames))

    print(f"{out_path} 생성: {n} 프레임 · {DURATION:.2f}초 · {RATE}Hz {CHANNELS}ch 16bit")


if __name__ == "__main__":
    main()
