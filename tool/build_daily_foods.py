"""Typical cooked dishes, not measured products. Weights are edible ingredient grams.
yield_g includes water retained in the dish. Seasoning varies, so sodium is unknown.
Run from the application root when the ingredient data changes.
"""
import json
from pathlib import Path

rows = json.loads(Path("assets/foods_cn6.json").read_text(encoding="utf-8"))["foods"]
foods = {r[0]: r for r in rows}
oil, beef, chicken, egg = "192001", "082108x", "091112", "111101x"
rice, noodles, tomato, tofu = "012401x", "011317", "043119", "031306"
recipes = [
    ("lanzhou", "兰州拉面（牛肉汤面）", 550, [(noodles,260),(beef,45),(oil,6)]),
    ("braised", "卤牛肉", 100, [(beef,145)]),
    ("poached", "水煮鸡胸肉", 100, [(chicken,130)]),
    ("seared", "香煎鸡胸肉", 100, [(chicken,125),(oil,4)]),
    ("corn", "煮玉米（带棒）", 100, [("013101",100)]),
    ("eggnoodles", "番茄鸡蛋面", 500, [(noodles,230),(tomato,80),(egg,50),(oil,4)]),
    ("friedrice", "蛋炒饭", 280, [(rice,220),(egg,55),(oil,7)]),
    ("tomatoegg", "番茄炒蛋（西红柿炒鸡蛋）", 200, [(tomato,145),(egg,70),(oil,6)]),
    ("potato", "清炒土豆丝", 160, [("021101",165),(oil,6)]),
    ("cucumber", "凉拌黄瓜", 150, [("043208",145),(oil,3)]),
    ("beefonion", "洋葱炒牛肉", 180, [(beef,100),("044301",100),(oil,6)]),
    ("tofu", "家常豆腐", 180, [(tofu,150),("041204",20),(oil,7)]),
    ("sprout", "清炒绿豆芽", 150, [("042206",175),(oil,5)]),
]
result = []
for code,name,yield_g,parts in recipes:
    nutrients = [None if any(foods[k][i] is None for k,g in parts)
                 else round(sum(foods[k][i]*g for k,g in parts)/yield_g,2)
                 for i in range(4,9)]
    result.append(["LL-"+code,name,"常见菜·配方估算",66 if code=="corn" else 100,
                   *nutrients,None,2])
Path("assets/daily_foods.json").write_text(json.dumps(result,ensure_ascii=False,indent=1),encoding="utf-8")

