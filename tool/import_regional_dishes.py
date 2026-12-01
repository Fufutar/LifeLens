"""Convert the verified Figshare v2 Recipe sheet to LifeLens food rows."""
import argparse
import json
import math
from collections import Counter
from pathlib import Path

from openpyxl import load_workbook

DATASET = "https://doi.org/10.6084/m9.figshare.32721765.v2"
CUISINES = dict(zip(
    ("Chuan", "Hui", "Lu", "Min", "Su", "Xiang", "Yue", "Zhe"),
    ("川菜", "徽菜", "鲁菜", "闽菜", "苏菜", "湘菜", "粤菜", "浙菜"),
))


def convert(source):
    workbook = load_workbook(source, read_only=True, data_only=True)
    try:
        rows = iter(workbook["Recipe"].values)
        header = next(rows)
        assert header[1:3] == ("Recipe Chinese name", "Cuisine")
        assert header[10:15] == ("Energy (kacl)", "Protein (g)", "Fat (g)",
                                 "Carbohydrates (g)", "Dietary Fiber (g)")
        assert header[22] == "Sodium (mg)"
        records = [(line, row) for line, row in enumerate(rows, 2) if row[1]]
    finally:
        workbook.close()
    assert len(records) == 320, "Expected the 320-recipe Figshare v2 workbook"
    counts = Counter(row[1].strip() for _, row in records)
    foods = []
    for line, row in records:
        name = row[1].strip()
        cuisine = CUISINES[row[2].split()[0]]
        if counts[name] > 1:
            name = f"{name}（{cuisine}）"
        values = [*row[10:15], row[22]]
        for value in values:
            if value is not None and (not isinstance(value, (int, float)) or
                                      not math.isfinite(value) or value < 0):
                raise ValueError(f"Invalid nutrient at row {line}: {value}")
        assert all(value is not None for value in values[:4])
        assert values[0] <= 2700 and sum(values[1:4]) <= 300
        # The authors normalized recipe quantities to 300 g before estimating
        # nutrients from raw ingredients. This is a reference, not cooked yield.
        per100 = [None if value is None else round(value / 3, 2)
                  for value in values]
        foods.append([f"FS320-{line:03d}", name, f"{cuisine} · 研究配方估算",
                      100, *per100, 2])
    return {"version": "figshare-32721765-v2", "source": DATASET, "foods": foods}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("workbook", type=Path)
    parser.add_argument("--output", type=Path, default=Path("assets/regional_dishes.json"))
    args = parser.parse_args()
    args.output.write_text(json.dumps(convert(args.workbook), ensure_ascii=False,
                                      indent=1) + chr(10), encoding="utf-8")
