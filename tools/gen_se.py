"""仮の効果音(SE)を作るスクリプト。標準ライブラリだけで WAV を書き出す。

使い方(プロジェクトのフォルダで):
    python tools/gen_se.py

assets/se/ に WAV を書き出す。音を作り直したいときは下のパラメータを変えて実行し直す。
本番の音に差し替えるときは、同じファイル名で置き換えればよい。
"""

import math
import os
import random
import struct
import wave

RATE = 44100
OUT_DIR = os.path.join(os.path.dirname(__file__), "..", "assets", "se")


def env(t: float, length: float, attack: float = 0.002) -> float:
    """立ち上がりが速く、指数的に消えていく音量の形"""
    if t < attack:
        return t / attack
    return math.exp(-5.0 * (t - attack) / length)


def lowpass(samples: list[float], amount: float) -> list[float]:
    """簡単なローパス(amount が小さいほどこもる)"""
    out = []
    y = 0.0
    for x in samples:
        y += amount * (x - y)
        out.append(y)
    return out


def highpass(samples: list[float], amount: float) -> list[float]:
    low = lowpass(samples, amount)
    return [x - l for x, l in zip(samples, low)]


def bandpass(samples: list[float], low_amount: float, high_amount: float) -> list[float]:
    """ローパスとハイパスを重ねて、ある帯域だけ残す"""
    return highpass(lowpass(samples, low_amount), high_amount)


def hit(length: float, crack_len: float, crack_bright: float, body_from: float, body_to: float, body_level: float, drive: float, seed: int) -> list[float]:
    """ヒット音「バシッ!」: 明るいノイズの鋭い破裂音が主役。下に短い「ドッ」を少しだけ敷いて重さを出す"""
    rnd = random.Random(seed)
    n = int(RATE * length)
    # 平手打ちのような高めの帯域のノイズ
    noise = bandpass([rnd.uniform(-1, 1) for _ in range(n)], crack_bright, 0.04)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / RATE
        # 破裂音: 一瞬で最大になり、すぐ消える。2段目の小さな破裂で「バシッ」の「シッ」を作る
        crack = noise[i] * (env(t, crack_len, 0.0003) + 0.35 * env(max(t - crack_len * 0.6, 0.0), crack_len * 1.6, 0.001) * (t > crack_len * 0.6))
        freq = body_to + (body_from - body_to) * math.exp(-t / (length * 0.15))
        phase += 2 * math.pi * freq / RATE
        body = math.sin(phase) * env(t, length * 0.5) * body_level
        out.append(math.tanh((crack * 1.6 + body) * drive))
    return out


def guard(length: float, center: float, grit: float, body_freq: float, seed: int) -> list[float]:
    """ガード音「ガッ」: 中低域のざらついたノイズと、低い矩形波の「ガ」を短く鳴らし、強く歪ませる"""
    rnd = random.Random(seed)
    n = int(RATE * length)
    noise = bandpass([rnd.uniform(-1, 1) for _ in range(n)], center, center * 0.25)
    out = []
    for i in range(n):
        t = i / RATE
        e = env(t, length * 0.45, 0.0008)
        square = 1.0 if math.sin(2 * math.pi * body_freq * t) > 0 else -1.0
        v = noise[i] * 3.0 * e + square * 0.45 * env(t, length * 0.3, 0.0008)
        # 強く歪ませてざらつかせる
        out.append(math.tanh(v * grit))
    return out


def write(name: str, samples: list[float], peak: float) -> None:
    m = max(abs(s) for s in samples) or 1.0
    data = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s / m * peak)) * 32767)) for s in samples)
    path = os.path.join(OUT_DIR, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data)
    print("wrote", os.path.normpath(path))


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    # ヒット「バシッ!」: 強いほど長く、こもり気味で、下の「ドッ」が重い
    write("hit_light", hit(0.09, 0.025, 0.55, 300, 160, 0.25, 1.4, 1), 0.7)
    write("hit_medium", hit(0.13, 0.035, 0.45, 220, 100, 0.4, 1.8, 2), 0.82)
    write("hit_heavy", hit(0.2, 0.05, 0.35, 150, 60, 0.6, 2.4, 3), 0.95)
    # ガード「ガッ」: ヒットより短く鈍い。強いほど低く、ざらつきが強い
    write("guard_light", guard(0.06, 0.25, 2.5, 220, 11), 0.5)
    write("guard_medium", guard(0.08, 0.2, 3.0, 170, 12), 0.6)
    write("guard_heavy", guard(0.11, 0.15, 3.5, 120, 13), 0.7)


if __name__ == "__main__":
    main()
