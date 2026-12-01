/// Synonyms apply to both the search and the indexed name.
String foodKey(String text) {
  var s = text.toLowerCase().replaceAll(RegExp(r'[\s·，、（）()［］]'), '');
  for (final (from, to) in const [
    ('鸡胸脯肉', '鸡胸'),
    ('鸡脯肉', '鸡胸'),
    ('鸡胸肉', '鸡胸'),
    ('生鸡胸', '鸡胸'),
    ('西红柿', '番茄'),
    ('马铃薯', '土豆'),
    ('洋芋', '土豆'),
    ('洋白菜', '卷心菜'),
    ('莲花白', '卷心菜'),
    ('包菜', '卷心菜'),
    ('玉米棒子', '玉米'),
    ('苞米', '玉米'),
    ('兰州牛肉拉面', '兰州拉面'),
    ('兰州牛肉面', '兰州拉面'),
    ('香煎', '煎'),
    ('清水煮', '水煮'),
    ('代表值', ''),
  ]) {
    s = s.replaceAll(from, to);
  }
  return s;
}

int foodMatchScore(String name, String query) {
  final n = foodKey(name), q = foodKey(query);
  if (q.isEmpty) return 0;
  if (n == q) return 4;
  if (n.startsWith(q)) return 3;
  if (n.contains(q)) return 2;
  // A cooking method may appear before or after the ingredient.
  for (final method in const ['水煮', '清蒸', '煎', '炒', '卤', '蒸', '煮', '烤']) {
    if (!q.contains(method)) continue;
    final ingredient = q.replaceFirst(method, '');
    if (ingredient.isNotEmpty && n.contains(ingredient) && n.contains(method)) {
      return 1;
    }
  }
  return 0;
}

/// Approximate gross weights per piece (or prepared bowl/serving).
List<(String, double)> portionSizes(String? code) {
  return switch (code) {
    '013101' || 'LL-corn' => const [('小根', 150), ('中根', 220), ('大根', 290)],
    '111101x' => const [('小个', 45), ('中个', 55), ('大个', 65)],
    '061101x' => const [('小个', 140), ('中个', 200), ('大个', 260)],
    '065033' => const [('小根', 120), ('中根', 170), ('大根', 220)],
    '011404x' => const [('小个', 50), ('中个', 80), ('大个', 120)],
    '012401x' => const [('小碗', 100), ('中碗', 150), ('大碗', 220)],
    'LL-lanzhou' ||
    'LL-eggnoodles' => const [('小碗', 400), ('中碗', 550), ('大碗', 700)],
    final String s when s.startsWith('LL-') => const [
      ('小份', 80),
      ('中份', 150),
      ('大份', 220),
    ],
    _ => const [],
  };
}
