"""Render static LifeLens design studies without changing the Flutter app."""

from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

OUT = Path(__file__).parent / "previews"
OUT.mkdir(exist_ok=True)
S = 2
W, H = 390, 844
FONT = r"C:\Windows\Fonts\msyh.ttc"
BOLD = r"C:\Windows\Fonts\msyhbd.ttc"


def rgb(code):
    return tuple(bytes.fromhex(code.strip("#")))


def font(size, bold=False):
    return ImageFont.truetype(BOLD if bold else FONT, size * S)


class Canvas:
    def __init__(self, bg):
        self.im = Image.new("RGB", (W * S, H * S), rgb(bg))
        self.d = ImageDraw.Draw(self.im)

    def box(self, x, y, w, h, color, radius=0, outline=None, width=1):
        self.d.rounded_rectangle((x*S, y*S, (x+w)*S, (y+h)*S), radius*S,
                                 fill=rgb(color), outline=rgb(outline) if outline else None,
                                 width=width*S)

    def line(self, x1, y1, x2, y2, color, width=1):
        self.d.line((x1*S, y1*S, x2*S, y2*S), fill=rgb(color), width=width*S)

    def circle(self, x, y, r, color, outline=None, width=1):
        self.d.ellipse(((x-r)*S, (y-r)*S, (x+r)*S, (y+r)*S), fill=rgb(color),
                       outline=rgb(outline) if outline else None, width=width*S)

    def text(self, x, y, value, size, color, bold=False, anchor=None):
        self.d.text((x*S, y*S), value, font=font(size, bold), fill=rgb(color), anchor=anchor)

    def status(self, color):
        self.text(24, 18, "10:24", 12, color, True)
        self.text(298, 18, "4G  83%", 11, color, True)

    def icon(self, x, y, kind, color, bg=None):
        """Draw a small vector icon centered at x/y, avoiding font glyph gaps."""
        if kind == "settings":
            for dy, knob in [(-7, -4), (0, 6), (7, -2)]:
                self.line(x-11, y+dy, x+11, y+dy, color, 1)
                self.circle(x+knob, y+dy, 2, color)
        elif kind == "home":
            self.line(x-10, y-1, x, y-10, color, 2)
            self.line(x, y-10, x+10, y-1, color, 2)
            self.line(x-7, y-3, x-7, y+10, color, 2)
            self.line(x+7, y-3, x+7, y+10, color, 2)
            self.line(x-7, y+10, x+7, y+10, color, 2)
        elif kind == "list":
            for dy in (-7, 0, 7):
                self.circle(x-9, y+dy, 1, color)
                self.line(x-4, y+dy, x+10, y+dy, color, 2)
        elif kind == "chart":
            self.line(x-10, y+9, x-10, y-8, color, 1)
            self.line(x-10, y+9, x+11, y+9, color, 1)
            for a,b,u,v in [(-8,4,-2,-2),(-2,-2,3,1),(3,1,10,-7)]:
                self.line(x+a,y+b,x+u,y+v,color,2)
        elif kind == "spark":
            for a,b,u,v in [(0,-10,0,10),(-10,0,10,0),(-6,-6,6,6),(-6,6,6,-6)]:
                self.line(x+a,y+b,x+u,y+v,color,1)
        elif kind == "food":
            for dx in (-9,-5,-1):
                self.line(x+dx,y-10,x+dx,y-1,color,2)
            self.line(x-9,y-1,x-1,y-1,color,2)
            self.line(x-5,y-1,x-5,y+10,color,2)
            self.circle(x+7,y-5,4,color)
            self.line(x+7,y-1,x+7,y+10,color,2)
        elif kind == "water":
            pts=[(x,y-11),(x-9,y+3),(x-7,y+9),(x,y+12),(x+7,y+9),(x+9,y+3)]
            self.d.polygon([(a*S,b*S) for a,b in pts],fill=rgb(color))
            if bg: self.circle(x,y+4,3,bg)
        elif kind == "move":
            self.circle(x+4,y-8,3,color)
            self.line(x+2,y-4,x-4,y+3,color,2)
            self.line(x-4,y+3,x+5,y+5,color,2)
            self.line(x-1,y-1,x-9,y+1,color,2)
            self.line(x+5,y+5,x+10,y+11,color,2)
            self.line(x-4,y+3,x-9,y+11,color,2)
        elif kind == "sleep":
            self.circle(x,y,10,color)
            self.circle(x+5,y-4,9,bg or "#ffffff")
        elif kind == "mic":
            self.box(x-4,y-10,8,14,color,4)
            self.line(x-9,y+1,x-9,y+5,color,2)
            self.line(x+9,y+1,x+9,y+5,color,2)
            self.line(x-9,y+5,x,y+9,color,2)
            self.line(x+9,y+5,x,y+9,color,2)
            self.line(x,y+9,x,y+13,color,2)
        elif kind == "send":
            self.line(x-8,y+7,x+9,y,color,2)
            self.line(x+9,y,x-8,y-7,color,2)
            self.line(x-8,y-7,x-5,y,color,2)
            self.line(x-5,y,x-8,y+7,color,2)
        elif kind == "check":
            self.line(x-9,y,x-2,y+7,color,2)
            self.line(x-2,y+7,x+10,y-7,color,2)

    def nav(self, bg, active):
        self.box(0, 755, 390, 89, bg)
        self.line(0, 755, 390, 755, "#dee4df")
        for x, icon_name, label, selected in [
            (48, "home", "今日", True), (146, "list", "记录", False),
            (244, "chart", "趋势", False), (342, "spark", "助手", False)
        ]:
            col = active if selected else "#7c8880"
            self.icon(x, 786, icon_name, col, bg)
            self.text(x, 806, label, 11, col, selected, "mt")
        self.box(143, 832, 104, 4, "#8e9891", 2)

    def save(self, name):
        path = OUT / name
        self.im.save(path)
        return path


def render_a(sample=False):
    c = Canvas("#f7f7f2")
    c.status("#2b3731")
    c.text(24, 67, "10 月 22 日  ·  星期四", 11, "#75847a", True)
    c.circle(343, 83, 20, "#edf1eb")
    c.icon(343, 83, "settings", "#466857")
    c.text(22, 100, "今天", 34, "#202e27", True)
    c.text(24, 151, "一日的记录，从这里开始。", 13, "#6b7a70")
    c.box(22, 192, 346, 180, "#e7f0e8", 20, "#dce9df")
    c.circle(44, 219, 5, "#2c7458")
    c.text(57, 208, "一句话记录", 12, "#2a6a52", True)
    c.text(38, 239, "吃了什么、喝了多少，", 19, "#21372b", True)
    c.text(38, 269, "都可以直接告诉我。", 19, "#21372b", True)
    c.box(38, 320, 314, 39, "#ffffff", 11)
    c.text(51, 328, "例如：早上吃了鸡蛋和牛奶", 11, "#7a8a80")
    c.icon(328, 339, "mic", "#2d765b")
    c.text(24, 394, "今日概览", 17, "#26332b", True)
    c.text(366, 401, "已记录 3 项" if sample else "暂无记录", 11, "#78877c", anchor="rt")
    c.line(22, 430, 368, 430, "#d9e2d9")
    c.circle(51, 465, 24, "#f5f8f3", "#bfd3c3", 2)
    if sample:
        c.icon(51, 465, "check", "#6b967d")
    else:
        c.text(51, 463, "+", 21, "#6b967d", True, "mm")
    c.text(87, 441, "今天已经开始记录" if sample else "先记下第一件事", 14, "#2b3b30", True)
    c.text(87, 466, "饮食 1 项 · 饮水 1 项 · 运动 1 项" if sample else "数据会在这里形成清晰的概览", 11, "#728076")
    c.line(22, 501, 368, 501, "#d9e2d9")
    c.text(24, 522, "快捷添加", 17, "#26332b", True)
    c.text(366, 530, "手动记录", 11, "#78877c", anchor="rt")
    for i, (mark, label) in enumerate([("food", "饮食"), ("water", "饮水"), ("move", "运动"), ("sleep", "睡眠")]):
        x = 22 + i * 89
        c.box(x, 560, 80, 83, "#ffffff", 14)
        c.icon(x+40, 584, mark, "#2f7056", "#ffffff")
        c.text(x+40, 611, label, 11, "#355846", anchor="mt")
    c.line(22, 667, 368, 667, "#dce3dc")
    c.text(24, 686, "记录和趋势保存在本机。", 11, "#7a867c")
    c.text(24, 706, "需要 AI 时，再选择你使用的模型。", 11, "#7a867c")
    c.nav("#f7f7f2", "#286c54")
    return c.save("A-安静概览-有数据.png" if sample else "A-安静概览-空数据.png")


def render_b(sample=False):
    c = Canvas("#f4f3ed")
    c.box(0, 0, 390, 450, "#164436", 30)
    c.status("#ecf1e8")
    c.text(22, 73, "L I F E L E N S", 12, "#d8e8d7", True)
    c.circle(348, 83, 19, "#285849")
    c.icon(348, 83, "settings", "#e9f2e9")
    c.text(22, 118, "今天想记下什么？", 29, "#f5f6ea", True)
    c.text(23, 172, "一句话可以同时记饮食、饮水和运动。", 12, "#c8ddcc")
    c.text(23, 193, "保存前会让你检查。", 12, "#c8ddcc")
    c.box(22, 228, 346, 123, "#f8f8f0", 18)
    c.text(39, 246, "例如：早餐两个鸡蛋、一杯牛奶…", 13, "#79887d")
    c.icon(43, 317, "mic", "#416f59")
    c.text(70, 313, "文字或语音", 10, "#7d8b80")
    c.box(315, 300, 35, 35, "#dbeaaa", 10)
    c.icon(333, 317, "send", "#1c4737")
    for x, w, val in [(22, 96, "早上吃了…"), (125, 96, "今天喝了…"), (228, 86, "刚运动完")]:
        c.box(x, 370, w, 31, "#285d4a", 15, "#77a082")
        c.text(x+w/2, 376, val, 10, "#e6eee3", anchor="mt")
    c.text(22, 475, "或者，手动添加", 18, "#26372d", True)
    c.text(22, 506, "继续记录今天的生活" if sample else "选择一项，开始今天的第一笔记录", 11, "#7c897d")
    blocks = [(22, "#e9e8cf", "#5f603d", "food", "饮食"),
              (200, "#dfece9", "#315f60", "water", "饮水"),
              (22, "#eee1d7", "#805743", "move", "运动"),
              (200, "#e6e4ef", "#5d587a", "sleep", "睡眠")]
    for i, (x, bg, fg, mark, label) in enumerate(blocks):
        y = 535 + (i//2)*92
        c.box(x, y, 168, 82, bg, 16)
        c.icon(x+28, y+24, mark, fg, bg)
        c.text(x+17, y+47, label, 13, fg, True)
    c.text(22, 735, "设置模型后开启智能记录；手动添加随时可用。", 10, "#7d887b")
    c.nav("#f4f3ed", "#1b6249")
    return c.save("B-对话优先-有数据.png" if sample else "B-对话优先-空数据.png")


def render_c(sample=False):
    c = Canvas("#fcfaf6")
    c.status("#302e2a")
    c.text(22, 67, "2026 / 10", 12, "#ae5a49", True)
    c.circle(345, 84, 19, "#f3f0eb")
    c.icon(345, 84, "settings", "#635e56")
    c.text(22, 99, "22 日，星期四", 27, "#2f2d29", True)
    days = [("五", "16"), ("六", "17"), ("日", "18"), ("一", "19"),
            ("二", "20"), ("三", "21"), ("四", "22")]
    for i, (day, num) in enumerate(days):
        x = 22+i*50
        if i == 6:
            c.box(x, 165, 45, 65, "#2f3b35", 11)
        col = "#ffffff" if i == 6 else "#85877f"
        c.text(x+22, 176, day, 10, col, anchor="mt")
        c.text(x+22, 196, num, 14, col if i==6 else "#343a32", True, "mt")
    c.line(22, 250, 368, 250, "#e6e3dd")
    c.text(22, 269, "今日时间轴", 16, "#34342e", True)
    c.text(366, 276, "3 项记录" if sample else "还没有记录", 11, "#a35443", anchor="rt")
    slots = [
        ("早晨", "鸡蛋、牛奶" if sample else "从早餐开始", "08:12 · 早餐" if sample else "食物与份量可以稍后再补充", "＋ 添加饮食"),
        ("白天", "饮水 250 mL" if sample else "记录一次饮水", "10:30 · 饮水" if sample else "一杯水就能开启这条时间轴", "＋ 添加饮水"),
        ("夜间", "晚间散步 30 分钟" if sample else "睡眠稍后再记", "20:15 · 运动" if sample else "支持跨日入睡与起床时间", "＋ 添加睡眠")
    ]
    for i, (when, title, desc, action) in enumerate(slots):
        y = 320 + i*126
        c.text(22, y+1, when, 11, "#8e938c")
        c.circle(91, y+7, 5, "#fcfaf6", "#a8b0a6", 2)
        if i < 2:
            c.line(91, y+13, 91, y+127, "#dedbd4")
        c.text(111, y-2, title, 15, "#363b34", True)
        c.text(111, y+29, desc, 11, "#8b9289")
        if not sample:
            c.text(111, y+58, action, 11, "#ad5645", True)
    c.box(22, 713, 346, 43, "#f2eae2", 14)
    c.icon(46, 734, "spark", "#aa5746")
    c.text(66, 725, "用一句话补记今天的事     →", 12, "#6b594f")
    c.nav("#fcfaf6", "#b35443")
    return c.save("C-一日时间轴-有数据.png" if sample else "C-一日时间轴-空数据.png")


def board(paths, sample):
    bw, bh = 1280, 1050
    bg = Image.new("RGB", (bw*S, bh*S), rgb("#e8eeeb"))
    d = ImageDraw.Draw(bg)
    d.text((38*S, 22*S), "LifeLens  /  首页设计方向", font=font(28, True), fill=rgb("#243b32"))
    d.text((40*S, 67*S), "有数据示意 · 用于比较布局" if sample else "空数据状态 · 三种不同的信息组织", font=font(13), fill=rgb("#62766a"))
    labels = [("A  安静概览", "快速扫一眼"), ("B  对话优先", "一句话开始"), ("C  一日时间轴", "补记与回看")]
    for i, (path, (name, subtitle)) in enumerate(zip(paths, labels)):
        x = 35 + i*413
        d.rounded_rectangle((x*S, 109*S, (x+390)*S, 1042*S), 23*S, fill=rgb("#f7f9f5"))
        d.text(((x+17)*S, 126*S), name, font=font(17, True), fill=rgb("#263c32"))
        d.text(((x+17)*S, 159*S), subtitle, font=font(11), fill=rgb("#748279"))
        phone = Image.open(path)
        bg.paste(phone, ((x+0)*S, 190*S))
    target = OUT / ("三方案对比-有数据.png" if sample else "三方案对比-空数据.png")
    bg.save(target)
    return target


if __name__ == "__main__":
    empty = [render_a(), render_b(), render_c()]
    sample = [render_a(True), render_b(True), render_c(True)]
    print(board(empty, False))
    print(board(sample, True))
