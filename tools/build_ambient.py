"""Tạo âm nền trong assets/audio. Cần numpy.

Cả hai file lặp lại liền mạch: sóng sin có số chu kỳ nguyên, tiếng ồn hồng được
dựng từ phổ nên điểm cuối nối khớp điểm đầu.
"""

import wave
from pathlib import Path

import numpy as np

OUT = Path(__file__).resolve().parent.parent / "assets" / "audio"


def save(name: str, rate: int, samples: np.ndarray, peak: float) -> None:
    data = (samples / np.abs(samples).max() * peak * 32767).astype("<i2")
    with wave.open(str(OUT / name), "wb") as f:
        f.setnchannels(1 if data.ndim == 1 else data.shape[1])
        f.setsampwidth(2)
        f.setframerate(rate)
        f.writeframes(data.tobytes())


def theta(rate: int = 16000, seconds: int = 8) -> None:
    # Tai trái 200 Hz, tai phải 206 Hz: người nghe thấy nhịp chênh 6 Hz.
    t = np.arange(rate * seconds) / rate
    tones = [np.sin(2 * np.pi * hz * t) for hz in (200, 206)]
    save("theta.wav", rate, np.stack(tones, axis=1), 0.5)


def pink(rate: int = 22050, seconds: int = 20) -> None:
    n = rate * seconds
    freq = np.fft.rfftfreq(n, 1 / rate)
    phase = np.random.default_rng(600).uniform(0, 2 * np.pi, len(freq))
    level = np.zeros(len(freq))
    band = (freq >= 30) & (freq <= 10000)
    level[band] = 1 / np.sqrt(freq[band])
    save("pink.wav", rate, np.fft.irfft(level * np.exp(1j * phase), n), 0.9)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    theta()
    pink()
