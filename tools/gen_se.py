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


def hit(length: float, thump_from: float, thump_to: float, noise_tone: float, noise_level: float, drive: float, seed: int) -> list[float]:
    """ヒット音: 音程が下がる低い「ドン」と、ノイズの「バシッ」を重ねる"""
    rnd = random.Random(seed)
    n = int(RATE * length)
    noise = lowpass([rnd.uniform(-1, 1) for _ in range(n)], noise_tone)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / RATE
        freq = thump_to + (thump_from - thump_to) * math.exp(-t / (length * 0.25))
        phase += 2 * math.pi * freq / RATE
        thump = math.sin(phase) * env(t, length)
        crack = noise[i] * env(t, length * 0.35) * noise_level
        v = thump + crack
        # 少し歪ませて重さを出す
        out.append(math.tanh(v * drive))
    return out


def guard(length: float, ping_freq: float, noise_tone: float, ping_level: float, seed: int) -> list[float]:
    """ガード音: 高めのノイズの「カッ」と、金属っぽい短い響きを重ねる"""
    rnd = random.Random(seed)
    n = int(RATE * length)
    noise = highpass([rnd.uniform(-1, 1) for _ in range(n)], noise_tone)
    out = []
    for i in range(n):
        t = i / RATE
        click = noise[i] * env(t, length * 0.25, 0.0005)
        # 少しずらした2つの音程で金属っぽくする
        ping = (math.sin(2 * math.pi * ping_freq * t) + 0.6 * math.sin(2 * math.pi * ping_freq * 1.47 * t)) * env(t, length, 0.0005) * ping_level
        out.append(click + ping)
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
    # ヒット: 強いほど長く、低く、歪ませて重くする
    write("hit_light", hit(0.08, 420, 180, 0.6, 0.9, 1.5, 1), 0.65)
    write("hit_medium", hit(0.14, 300, 110, 0.35, 0.8, 2.0, 2), 0.8)
    write("hit_heavy", hit(0.24, 220, 55, 0.18, 0.7, 2.8, 3), 0.95)
    # ガード: ヒットより軽く乾いた音。強いほど低く長く響く
    write("guard_light", guard(0.06, 1500, 0.15, 0.25, 11), 0.45)
    write("guard_medium", guard(0.09, 1100, 0.12, 0.3, 12), 0.55)
    write("guard_heavy", guard(0.14, 750, 0.08, 0.35, 13), 0.65)


if __name__ == "__main__":
    main()
