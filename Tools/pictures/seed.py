"""Prints the launch arguments with sample walks as JSON: a few finished ones and, with `open`, one that is still running."""
import json, sys, time, uuid, datetime as d
BODY = {"heightCm": 180, "weightKg": 80}
ref = lambda t: t - 978307200  # Swift counts from 2001
FACTORS = [(1, .30), (3, .37), (5, .43)]
def factor(v):
    for (a, f), (b, g) in zip(FACTORS, FACTORS[1:]):
        if v <= b: return f + (g - f) * (v - a) / (b - a)
def segments(start, minutes, v):
    km = v / 60
    return [{"start": ref(start + 60 * i), "end": ref(start + 60 * i + 60), "speed": v, "kilometers": km,
             "steps": km * 100000 / (180 * factor(v)), "calories": .1 * v * 1000 / 60 * 80 * 5 / 1000} for i in range(minutes)]
def record(days, hour, minute, minutes, v):
    day = d.datetime.now().replace(hour=hour, minute=minute, second=0, microsecond=0) - d.timedelta(days=days)
    s = segments(day.timestamp(), minutes, v)
    return {"id": str(uuid.uuid4()).upper(), "start": s[0]["start"], "seconds": minutes * 60, "speed": v, "source": "manual", "segments": s,
            **{k: sum(x[k] for x in s) for k in ("steps", "kilometers", "calories")}}
values = {"body": BODY, "records": [record(*x) for x in [(0, 7, 20, 34, 3.6), (1, 17, 5, 38, 3.4), (2, 12, 30, 52, 3.2), (3, 18, 10, 31, 3.8), (4, 8, 45, 45, 3.0), (6, 16, 20, 40, 3.5)]]}
if "open" in sys.argv:
    now = time.time(); begin = now - 26 * 60
    values["manualWalk"] = {"belt": {"speed": 3.2, "begin": ref(begin), "clock": ref(now)},
                            "walk": {"body": BODY, "segments": segments(begin, 26, 3.2), "seconds": 26 * 60, "isCounting": True, "beltSeconds": 26 * 60, "lastData": ref(now)}}
args = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-lastVersion", "99.0.0", "-addsStepsToHealth", "NO", "-showsDemo", "NO"]
for key, value in values.items(): args += ["-" + key, "<" + json.dumps(value).encode().hex() + ">"]
print("\n".join(args) if "lines" in sys.argv else json.dumps(args))
