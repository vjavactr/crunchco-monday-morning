"""Generates the two weather scenarios served by the weather-mock container.

The files use the response format of the Open-Meteo forecast API
(https://api.open-meteo.com/v1/forecast with current=relative_humidity_2m,temperature_2m and
hourly=relative_humidity_2m,temperature_2m,precipitation_probability), for the CrunchCo
warehouse in Harrisburg PA, starting on the dataset as-of date (2026-12-11 07:00 local time).

- storm.json: a mild wet winter storm. Rain and mild air on Friday night and Saturday, so the
  estimated draft zone humidity stays above 65 percent for about 14 hours.
- dry.json: cold, dry high pressure. The draft zone stays around 30 percent.

Run: python weather-mock/generate.py   (only needed to change the scenarios)
"""
import json
import math
import os
from datetime import datetime, timedelta

START = datetime(2026, 12, 11, 7, 0)
HERE = os.path.dirname(os.path.abspath(__file__))


def storm(h):
    front = math.exp(-((h - 24) / 9.0) ** 2)
    rh = 76 + 20 * front
    temp = 3.0 + 7.5 * math.exp(-((h - 23) / 10.0) ** 2) - 1.2 * math.sin(h / 24 * 2 * math.pi)
    rain = round(max(0, min(100, 10 + 85 * math.exp(-((h - 22) / 7.0) ** 2))))
    return rh, temp, rain


def dry(h):
    rh = 62 - 8 * math.sin((h + 1) / 24 * 2 * math.pi)
    temp = -1.0 + 4.0 * math.sin((h - 1) / 24 * 2 * math.pi)
    return rh, temp, 5


def response(current, hourly):
    times, rh, temp, rain = [], [], [], []
    for h in range(1, 49):
        r, t, p = hourly(h)
        times.append((START + timedelta(hours=h)).strftime("%Y-%m-%dT%H:%M"))
        rh.append(round(r, 1))
        temp.append(round(t, 1))
        rain.append(p)
    return {
        "latitude": 40.26407,
        "longitude": -76.79541,
        "timezone": "America/New_York",
        "timezone_abbreviation": "EST",
        "current_units": {"time": "iso8601", "relative_humidity_2m": "%", "temperature_2m": "°C"},
        "current": {"time": START.strftime("%Y-%m-%dT%H:%M"), "interval": 900,
                    "relative_humidity_2m": current[0], "temperature_2m": current[1]},
        "hourly_units": {"time": "iso8601", "relative_humidity_2m": "%", "temperature_2m": "°C",
                         "precipitation_probability": "%"},
        "hourly": {"time": times, "relative_humidity_2m": rh, "temperature_2m": temp,
                   "precipitation_probability": rain},
    }


for name, current, hourly in (("storm", (79.0, 3.2), storm), ("dry", (63.0, 0.5), dry)):
    with open(os.path.join(HERE, name + ".json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(response(current, hourly), f, ensure_ascii=False, indent=1)
        f.write("\n")
    print("wrote", name + ".json")
