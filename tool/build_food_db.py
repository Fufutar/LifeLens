"""把《中国食物成分表标准版（第6版）》的 GitHub 识别版转换成 App 内置食物库。

数据来源：https://github.com/Sanotsu/china-food-composition-data
固定在下面的 COMMIT，便于追溯。该仓库无 LICENSE，README 声明“版权归原作者所有，
仅用于个人学习研究”。仅供课程演示，正式发布前需取得授权。

用法（在 LifeLensApp 目录）：
    python -I -X utf8 tool/build_food_db.py <下载目录>
下载目录里放仓库 json_data_v3_20260825_qwen38max_kimi_k3_fixed_en/ 下的 merged_*.json。
不传目录时脚本自己下载到临时目录。

输出：assets/foods_cn6.json（紧凑格式），每条：
    [code, name, category, edible%, kcal, protein, fat, carbs, fiber, sodium_mg, flags]
数值单位：每 100 g 可食部。未测定 = null（不是 0）。
flags 位：1 = 某项为微量 Tr（已按 0 计）；2 = 能量为推算值（原表带 *）。
"""

import glob
import json
import os
import re
import sys
import tempfile
import urllib.parse
import urllib.request

COMMIT = 'd15675c27582748307023b7ee7aca2a63fc52756'
SUBDIR = 'json_data_v3_20260825_qwen38max_kimi_k3_fixed_en'
VERSION = 'cn6-' + COMMIT[:7]

NUM = re.compile(r'^-?\d+(\.\d+)?$')
FLAG_TRACE = 1
FLAG_DERIVED = 2


def download(dest):
    api = f'https://api.github.com/repos/Sanotsu/china-food-composition-data/git/trees/{COMMIT}?recursive=1'
    tree = json.load(urllib.request.urlopen(api, timeout=30))['tree']
    paths = [
        e['path'] for e in tree
        if e['path'].startswith(SUBDIR + '/merged_') and e['path'].endswith('.json')
    ]
    for p in paths:
        url = (f'https://raw.githubusercontent.com/Sanotsu/china-food-composition-data/'
               f'{COMMIT}/{urllib.parse.quote(p)}')
        with open(os.path.join(dest, os.path.basename(p)), 'wb') as f:
            f.write(urllib.request.urlopen(url, timeout=30).read())
    return len(paths)


def parse(v, flags):
    """返回 (数值或 None, 新 flags)。"""
    s = str(v).strip()
    if s == 'Tr':
        return 0.0, flags | FLAG_TRACE
    if s.endswith('*') and NUM.match(s[:-1]):
        return float(s[:-1]), flags | FLAG_DERIVED
    if NUM.match(s):
        return float(s), flags
    # “—”、空、“un” 等都表示未测定
    return None, flags


def r1(x):
    return None if x is None else round(x, 1)


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else None
    if src is None:
        src = tempfile.mkdtemp()
        print('downloaded', download(src), 'files to', src)

    foods = []
    skipped = 0
    for f in sorted(glob.glob(os.path.join(src, 'merged_*.json'))):
        cat = os.path.basename(f)[len('merged_'):-len('.json')]
        major = cat.split('-')[0]
        for r in json.load(open(f, encoding='utf-8')):
            flags = 0
            kcal, flags = parse(r.get('energyKCal'), flags)
            if kcal is None:
                # 能量都没有的条目对记录热量没有用处，不收录
                skipped += 1
                continue
            protein, flags = parse(r.get('protein'), flags)
            fat, flags = parse(r.get('fat'), flags)
            carbs, flags = parse(r.get('CHO'), flags)
            fiber, flags = parse(r.get('dietaryFiber'), flags)
            sodium, flags = parse(r.get('Na'), flags)
            edible, _ = parse(r.get('edible'), 0)
            foods.append([
                r['foodCode'],
                r['foodName'].strip(),
                major,
                int(edible) if edible else 100,
                round(kcal),
                r1(protein),
                r1(fat),
                r1(carbs),
                r1(fiber),
                r1(sodium),
                flags,
            ])

    out = {
        'version': VERSION,
        'source': '中国食物成分表标准版（第6版）· Sanotsu/china-food-composition-data',
        'sourceUrl': 'https://github.com/Sanotsu/china-food-composition-data',
        'commit': COMMIT,
        'fields': ['code', 'name', 'category', 'edible', 'kcal', 'protein',
                   'fat', 'carbs', 'fiber', 'sodium', 'flags'],
        'foods': foods,
    }
    os.makedirs('assets', exist_ok=True)
    with open('assets/foods_cn6.json', 'w', encoding='utf-8') as f:
        json.dump(out, f, ensure_ascii=False, separators=(',', ':'))
    print(f'{len(foods)} foods written, {skipped} skipped (no energy)')


if __name__ == '__main__':
    main()
