"""Generates the announcer voice lines in assets/audio/voice/<lang>/<id>.wav.
Needs espeak-ng (+ mbrola-us2 for English), numpy, scipy, soundfile.
Run:  python3 tools/gen_voice.py"""
import os, subprocess, tempfile
import numpy as np, soundfile as sf
from scipy.signal import butter, sosfilt, resample_poly

LINES = {
    "fight":          ("Fight!",                 "В бой!"),
    "victory":        ("Victory!",               "Победа!"),
    "defeat":         ("Defeat.",                "Поражение."),
    "draw":           ("Draw.",                  "Ничья."),
    "zone_captured":  ("Zone captured.",         "Зона захвачена."),
    "zone_lost":      ("Zone lost!",             "Зона потеряна!"),
    "enemy_near":     ("Enemy nearby!",          "Враг рядом!"),
    "flag_taken":     ("We have their flag!",    "Флаг противника у нас!"),
    "our_flag_taken": ("Our flag is taken!",     "Наш флаг украли!"),
    "flag_captured":  ("Flag captured!",         "Флаг доставлен!"),
    "enemy_scored":   ("The enemy captured our flag.", "Противник доставил наш флаг."),
    "flag_returned":  ("Flag returned.",         "Флаг возвращён."),
    "hill_moved":     ("The hill has moved.",    "Холм переместился."),
    "hill_ours":      ("We control the hill.",   "Холм наш."),
    "one_minute":     ("One minute remaining.",  "Осталась одна минута."),
    "ten_seconds":    ("Ten seconds!",           "Десять секунд!"),
    "double_tag":     ("Double tag!",            "Двойная метка!"),
    "triple_tag":     ("Triple tag!",            "Тройная метка!"),
    "tagged":         ("You've been tagged.",    "Вас выбили."),
    "achievement":    ("Achievement unlocked.",  "Достижение получено."),
    "level_up":       ("Level up!",              "Новый уровень!"),
    "order_attack":   ("Attack!",                "Атакуем!"),
    "order_defend":   ("Defend!",                "Обороняем!"),
    "order_follow":   ("Follow me!",             "За мной!"),
    "lead_taken":     ("We have the lead.",      "Мы впереди."),
    "lead_lost":      ("We lost the lead.",      "Мы отстаём."),
    "challenge_done": ("Challenge complete.",    "Задание выполнено."),
    "core_collected": ("Data core collected.",   "Ядро данных получено."),
}
SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio", "voice")


def speak(text, lang):
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        path = f.name
    if lang == "en":
        args = ["espeak-ng", "-v", "mb-us2", "-s", "150", "-p", "38", "-w", path, text]
    else:
        args = ["espeak-ng", "-v", "ru", "-s", "145", "-p", "35", "-w", path, text]
    subprocess.run(args, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    x, sr = sf.read(path, dtype="float32")
    os.unlink(path)
    if x.ndim > 1:
        x = x.mean(axis=1)
    if sr != SR:
        g = np.gcd(sr, SR)
        x = resample_poly(x, SR // g, sr // g).astype(np.float32)
    return x


def announcer(x):
    # trim silence
    idx = np.where(np.abs(x) > 0.01)[0]
    if len(idx):
        x = x[max(0, idx[0] - 200): idx[-1] + 400]
    # band-limit like a stadium PA, a touch of presence
    x = sosfilt(butter(2, 140, "highpass", fs=SR, output="sos"), x)
    x = sosfilt(butter(4, 7000, "lowpass", fs=SR, output="sos"), x)
    pres = sosfilt(butter(2, [2000, 4000], "bandpass", fs=SR, output="sos"), x)
    x = x + 0.35 * pres
    # soft compression
    x = x / (np.max(np.abs(x)) + 1e-6)
    x = np.tanh(x * 1.8) / np.tanh(1.8)
    # arena reverb: a few early reflections + decaying tail
    out = np.zeros(len(x) + int(SR * 0.6), dtype=np.float32)
    out[:len(x)] += x
    for d, g in [(0.045, 0.28), (0.083, 0.2), (0.131, 0.15), (0.197, 0.1), (0.29, 0.06), (0.41, 0.035)]:
        o = int(d * SR)
        out[o:o + len(x)] += g * x
    out = out / (np.max(np.abs(out)) + 1e-6) * 0.89
    fade = int(SR * 0.08)
    out[-fade:] *= np.linspace(1, 0, fade)
    return out


for lid, (en, ru) in LINES.items():
    for lang, text in (("en", en), ("ru", ru)):
        d = os.path.join(OUT, lang)
        os.makedirs(d, exist_ok=True)
        sf.write(os.path.join(d, lid + ".wav"), announcer(speak(text, lang)), SR, subtype="PCM_16")
print("generated", len(LINES) * 2, "lines")
