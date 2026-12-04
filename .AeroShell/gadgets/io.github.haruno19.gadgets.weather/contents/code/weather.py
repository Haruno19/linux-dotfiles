#!/usr/bin/env python3
"""Weather for the Weather sidebar gadget, from Open-Meteo (no key, no account).

    weather.py <city>

Finds the city with Open-Meteo's geocoding (cached in
~/.cache/weather-gadget/places.json), then fetches the current weather and the
next days. Prints one JSON object:
  {"ok": true, "place": "Rome", "country": "Italy",
   "now": {"temp", "feels", "code", "day", "humidity", "wind"},
   "days": [{"date": "2026-12-05", "code", "max", "min"}, ...]}   today first
  {"ok": false, "error": "short message"}
Temperatures in °C, wind in km/h. "code" is a WMO weather code.
"""
import json
import os
import sys
import urllib.parse
import urllib.request

CACHE = os.path.expanduser("~/.cache/weather-gadget/places.json")
UA = {"User-Agent": "sidebar-weather-gadget/1.0"}


def out(obj):
    print(json.dumps(obj))
    sys.exit(0)


def get(url, params):
    req = urllib.request.Request(url + "?" + urllib.parse.urlencode(params), headers=UA)
    with urllib.request.urlopen(req, timeout=20) as r:
        return json.load(r)


def place(city):
    try:
        with open(CACHE) as f:
            cache = json.load(f)
    except (OSError, ValueError):
        cache = {}
    key = city.strip().lower()
    if key not in cache:
        # "Naples, Italy" -> search "Naples", prefer a result in Italy
        name, _, hint = city.partition(",")
        res = get("https://geocoding-api.open-meteo.com/v1/search",
                  {"name": name.strip(), "count": 10, "language": "en", "format": "json"})
        results = res.get("results") or []
        hint = hint.strip().lower()
        if hint:
            results = [r for r in results if hint in (r.get("country", "") + " " + r.get("country_code", "") + " " + r.get("admin1", "")).lower()] or results
        if not results:
            out({"ok": False, "error": "City not found"})
        r = results[0]
        cache[key] = {"name": r["name"], "country": r.get("country", ""),
                      "lat": r["latitude"], "lon": r["longitude"]}
        os.makedirs(os.path.dirname(CACHE), exist_ok=True)
        with open(CACHE, "w") as f:
            json.dump(cache, f)
    return cache[key]


def main():
    city = " ".join(sys.argv[1:]).strip()
    if not city:
        out({"ok": False, "error": "No city"})
    try:
        p = place(city)
        w = get("https://api.open-meteo.com/v1/forecast", {
            "latitude": p["lat"], "longitude": p["lon"], "timezone": "auto", "forecast_days": 4,
            "current": "temperature_2m,apparent_temperature,weather_code,is_day,relative_humidity_2m,wind_speed_10m",
            "daily": "weather_code,temperature_2m_max,temperature_2m_min",
        })
    except OSError:
        out({"ok": False, "error": "Offline"})
    c, d = w["current"], w["daily"]
    out({
        "ok": True, "place": p["name"], "country": p["country"],
        "now": {"temp": c["temperature_2m"], "feels": c["apparent_temperature"],
                "code": c["weather_code"], "day": bool(c["is_day"]),
                "humidity": c["relative_humidity_2m"], "wind": c["wind_speed_10m"]},
        "days": [{"date": d["time"][i], "code": d["weather_code"][i],
                  "max": d["temperature_2m_max"][i], "min": d["temperature_2m_min"][i]}
                 for i in range(len(d["time"]))],
    })


main()
