"""CrunchCo warehouse dataset: zones, lot locations and humidity sensors (our own dataset).

It extends the contest dataset (run scripts/fetch-dataset.sh first, it reads
dataset/productInventory.csv and dataset/products.csv) and writes, next to this script:

- zones.csv           the 4 zones of the CrunchCo Distribution Center (LOC-WARE-001)
- lotLocations.csv    the zone of each of the 120 inventory lots (SC_Data.ProductInventory.locationNumber)
- sensorReadings.csv  hourly temperature and relative humidity, 2026-11-20 00:00 to 2026-12-11 07:00,
                      one sensor per zone plus the weather station on the roof (zone OUTDOOR)

The data is synthetic and deterministic (fixed seed). Outdoor weather: late-autumn Harrisburg
(PA) values with a daily cycle and three episodes - a mild wet spell (Nov 25-26), a cold front
with rain (Dec 3-4) and a cold damp fog (Dec 7-8). The last outdoor reading matches the first one
of the weather-mock storm scenario (79 percent, 3.2 C on Dec 11 07:00).

Each zone receives part of the outdoor water vapor and keeps its own temperature:
    vapor_zone = a + b x vapor_outdoor + noise          (hPa)
    temp_zone  = t0 + c x (temp_outdoor - 4) + noise    (C)
CrunchCo.Warehouse.ZoneModel (Embedded Python) learns a, b, t0 and c back from these readings.

Run: python dataset-crunchco/generate.py
"""
import csv
import math
import os
import random
from datetime import datetime, timedelta

HERE = os.path.dirname(os.path.abspath(__file__))
CONTEST = os.path.join(HERE, "..", "dataset")
START = datetime(2026, 11, 20, 0, 0)
END = datetime(2026, 12, 11, 7, 0)
WAREHOUSE = "LOC-WARE-001"

ZONES = [
    # id, name, draft exposed, (a, b) vapor, (t0, c) temperature, noise (vapor, temp)
    ("DOCK", "Dock doors", "Yes", (0.4, 0.85), (9.0, 0.45), (0.15, 0.4)),
    ("PACK", "Packing area", "Yes", (2.5, 0.70), (14.0, 0.15), (0.20, 0.3)),
    ("CORE", "Core storage", "No", (3.2, 0.25), (17.5, 0.05), (0.15, 0.2)),
    ("COOL", "Chocolate cool room", "No", (6.5, 0.05), (13.0, 0.0), (0.10, 0.2)),
]


def es(t):
    """Saturation vapor pressure (hPa), Magnus formula."""
    return 6.112 * math.exp(17.62 * t / (243.12 + t))


def bump(t, center, width):
    return math.exp(-((t - center) / width) ** 2)


def outdoor(rng):
    """Hourly outdoor (time, temperature C, relative humidity percent)."""
    hours = int((END - START).total_seconds() // 3600)
    temp_noise = rh_noise = 0.0
    rows = []
    for i in range(hours + 1):
        when = START + timedelta(hours=i)
        day = i / 24.0
        diurnal = math.sin((when.hour - 9) / 24 * 2 * math.pi)  # warmest mid-afternoon
        temp_noise = 0.85 * temp_noise + rng.gauss(0, 0.45)
        rh_noise = 0.85 * rh_noise + rng.gauss(0, 1.6)
        temp = 5.0 - 0.12 * day + 3.5 * diurnal + temp_noise
        rh = 72 - 9 * diurnal + rh_noise
        # Mild wet spell, Nov 25-26: warm air and rain
        wet = bump(day, 5.8, 0.7)
        temp += 6.0 * wet
        rh += 24 * wet
        # Cold front with rain, Dec 3-4, then cold air
        front = bump(day, 13.5, 0.5)
        rh += 18 * front
        temp += 4.0 * front - 6.0 * (1 / (1 + math.exp(-(day - 14.0) * 3))) * bump(day, 15.5, 1.8)
        # Cold damp fog, Dec 7-8: very humid but cold
        fog = bump(day, 17.6, 0.8)
        temp -= 4.5 * fog
        rh += 22 * fog
        rows.append([when, temp, min(99.0, max(35.0, rh))])
    # Join the weather-mock storm scenario smoothly: last value 79 percent at 3.2 C
    last_t, last_rh = rows[-1][1], rows[-1][2]
    for k in range(1, 13):
        w = (13 - k) / 12  # 1 at the end, 0 twelve hours before
        rows[-k][1] += (3.2 - last_t) * w
        rows[-k][2] += (79.0 - last_rh) * w
    return rows


def zone_reading(zone, t_out, rh_out, rng):
    _, _, _, (a, b), (t0, c), (n_vapor, n_temp) = zone
    vapor = a + b * (rh_out / 100 * es(t_out)) + rng.gauss(0, n_vapor)
    temp = t0 + c * (t_out - 4) + rng.gauss(0, n_temp)
    return temp, min(99.0, max(5.0, 100 * vapor / es(temp)))


def lot_zone(lot, category, rng):
    """Chocolate in the cool room; cookies and candy received lately wait at the docks or in the
    packing area; the rest in core storage."""
    if category == "Chocolate":
        return "COOL"
    if category in ("Cookies", "Candy"):
        return rng.choices(["DOCK", "PACK", "CORE"], weights=[30, 30, 40])[0]
    return rng.choices(["DOCK", "PACK", "CORE"], weights=[10, 20, 70])[0]


def main():
    rng = random.Random(2026)
    with open(os.path.join(HERE, "zones.csv"), "w", newline="\n", encoding="utf-8") as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerow(["ID", "Name", "Type", "Status", "ParentLocation", "DraftExposed", "SensorId"])
        for zone in ZONES:
            w.writerow([f"{WAREHOUSE}-{zone[0]}", f"CrunchCo DC - {zone[1]}", "Warehouse Zone", "Active", WAREHOUSE, zone[2], f"SENSOR-{zone[0]}-1"])

    categories = {r["ID"]: r["Category"] for r in csv.DictReader(open(os.path.join(CONTEST, "products.csv"), encoding="utf-8"))}
    lots = list(csv.DictReader(open(os.path.join(CONTEST, "productInventory.csv"), encoding="utf-8")))
    with open(os.path.join(HERE, "lotLocations.csv"), "w", newline="\n", encoding="utf-8") as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerow(["LotId", "ZoneId"])
        for lot in sorted(lots, key=lambda r: r["id"]):
            w.writerow([lot["id"], f"{WAREHOUSE}-{lot_zone(lot, categories.get(lot['ProductId'], ''), rng)}"])

    with open(os.path.join(HERE, "sensorReadings.csv"), "w", newline="\n", encoding="utf-8") as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerow(["SensorId", "ZoneId", "ObservedAt", "TemperatureC", "RelativeHumidity"])
        for when, t_out, rh_out in outdoor(rng):
            stamp = when.strftime("%Y-%m-%d %H:%M:%S")
            w.writerow(["SENSOR-ROOF-1", "OUTDOOR", stamp, f"{t_out:.1f}", f"{rh_out:.1f}"])
            for zone in ZONES:
                t, rh = zone_reading(zone, t_out, rh_out, rng)
                w.writerow([f"SENSOR-{zone[0]}-1", f"{WAREHOUSE}-{zone[0]}", stamp, f"{t:.1f}", f"{rh:.1f}"])
    print("wrote zones.csv, lotLocations.csv, sensorReadings.csv")


if __name__ == "__main__":
    main()
