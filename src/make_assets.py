
# -*- coding: utf-8 -*-
import os, math
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT = r"./out"
os.makedirs(OUT, exist_ok=True)

ACCENT_TOP = (161, 123, 255)
ACCENT_BOT = (122, 86, 216)
WHITE = (255, 255, 255, 255)
EYE = (74, 44, 150, 255)

S = 1024

def rr_mask(size, radius):
    m = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(m)
    d.rounded_rectangle([0, 0, size - 1, size - 1], radius=radius, fill=255)
    return m

def grad(size, top, bot):
    g = Image.new("RGB", (1, size))
    for y in range(size):
        t = y / (size - 1)
        g.putpixel((0, y), tuple(round(top[i] + (bot[i] - top[i]) * t) for i in range(3)))
    return g.resize((size, size), Image.BILINEAR)

def cat_base(size, with_face=True, mono=False):
    """白色猫头剪影：圆脸 + 两个三角耳 + 眼睛。"""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    u = size / 1024.0
    cx, cy = 512 * u, 545 * u
    rx, ry = 232 * u, 218 * u
    # 耳朵（先画，被脸盖住底部）
    for sgn in (-1, 1):
        bx = cx + sgn * 150 * u
        tipx = cx + sgn * 268 * u
        d.polygon([(bx - 92 * u, cy - 140 * u),
                   (tipx, cy - 336 * u),
                   (bx + 96 * u, cy - 108 * u)], fill=WHITE)
    # 脸
    d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=WHITE)
    if with_face:
        # 眼睛
        for sgn in (-1, 1):
            ex = cx + sgn * 88 * u
            r = 30 * u
            d.ellipse([ex - r, cy - r - 6 * u, ex + r, cy + r - 6 * u], fill=EYE)
        # 额头菱形标记
        my = cy - 150 * u
        d.polygon([(cx, my - 34 * u), (cx + 26 * u, my), (cx, my + 34 * u), (cx - 26 * u, my)],
                  fill=(138, 106, 230, 255) if not mono else (150, 150, 150, 255))
    return img

def make_icon(top, bot, mono=False, face=True):
    base = grad(S, top, bot).convert("RGBA")
    base.putalpha(rr_mask(S, 268))
    cat = cat_base(S, with_face=face, mono=mono)
    if face:
        # 一点柔和投影，让吉祥物浮起来
        sh = cat.filter(ImageFilter.GaussianBlur(10))
        shl = sh.split()[3].point(lambda v: int(v * 0.22))
        sh.putalpha(shl)
        base = Image.alpha_composite(base, sh.transform(base.size, Image.AFFINE, (1, 0, 0, 0, 1, 10)))
    base = Image.alpha_composite(base, cat)
    return base

# ---- 三态图标 ----
variants = {
    "rime_dusk":      (ACCENT_TOP, ACCENT_BOT, False, True),   # 中文模式：紫渐变 + 有脸
    "rime_dusk_ascii": ((150, 148, 160), (108, 106, 118), True, True),  # 英文模式：灰版
    "rime_dusk_full": ((186, 140, 255), (146, 100, 226), False, True),  # 全角
    "rime_dusk_half": ((140, 160, 255), (96, 116, 216), False, True),   # 半角
}
SIZES = [(256, 256), (128, 128), (64, 64), (48, 48), (32, 32), (24, 24), (16, 16)]
for name, (t, b, mono, face) in variants.items():
    big = make_icon(t, b, mono, face)
    frames = [big.resize(sz, Image.LANCZOS) for sz in SIZES]
    p = os.path.join(OUT, name + ".ico")
    frames[0].save(p, format="ICO", sizes=SIZES, append_images=frames[1:])
    print("ico", p, os.path.getsize(p))

# ---- 预览大图 ----
def txt_font(sz):
    for f in (os.path.join(os.environ.get("WINDIR", "C:\\Windows"), "Fonts", "msyh.ttc"), os.path.join(os.environ.get("WINDIR", "C:\\Windows"), "Fonts", "msyhbd.ttc"), os.path.join(os.environ.get("WINDIR", "C:\\Windows"), "Fonts", "simhei.ttf")):
        if os.path.exists(f):
            try:
                return ImageFont.truetype(f, sz)
            except Exception:
                pass
    return ImageFont.load_default()

def make_preview(path, back, border, ctext, label, comment, hi_back, hi_text, hi_label, preedit_bg, preedit_text, title):
    W, H = 1160, 560
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # 模拟桌面底色，让圆角与阴影可见
    d.rounded_rectangle([0, 0, W - 1, H - 1], radius=18, fill=(247, 245, 252, 255) if back[1] > 128 else (24, 22, 31, 255))
    # 候选框本体
    bx, by, bw, bh = 60, 90, 1040, 300
    sh = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle([bx + 3, by + 5, bx + bw + 3, by + bh + 5], radius=14, fill=(30, 20, 50, 60))
    img = Image.alpha_composite(img, sh.filter(ImageFilter.GaussianBlur(8)))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([bx, by, bx + bw, by + bh], radius=14, fill=back, outline=border, width=2)
    # 编码行
    d.rounded_rectangle([bx + 22, by + 22, bx + 232, by + 68], radius=8, fill=preedit_bg)
    d.text((bx + 40, by + 32), "nihao", font=txt_font(26), fill=preedit_text)
    # 候选
    cands = [("1", "你好", ""), ("2", "拟好", ""), ("3", "你号", ""), ("4", "妮好", "ni"), ("5", "逆耗", "hao")]
    x = bx + 24
    base_y = by + 96
    for i, (lab, word, cmt) in enumerate(cands):
        fw = txt_font(34)
        tw = d.textlength(word, font=fw)
        cw = 74 + tw + (40 if cmt else 0)
        if i == 0:
            d.rounded_rectangle([x - 6, base_y - 12, x + cw - 6, base_y + 72], radius=9, fill=hi_back, outline=hi_back, width=1)
        d.text((x + 6, base_y + 6), lab, font=txt_font(20), fill=hi_label if i == 0 else label)
        d.text((x + 40, base_y), word, font=fw, fill=hi_text if i == 0 else ctext)
        if cmt:
            d.text((x + 44 + tw, base_y + 12), cmt, font=txt_font(18), fill=comment)
        x += cw
    # 标题
    d.text((60, 22), title, font=txt_font(24), fill=(90, 80, 120, 255) if back[1] > 128 else (200, 190, 220, 255))
    d.text((60, 430), "dusk skin for Weasel 0.17.4", font=txt_font(22), fill=(120, 110, 150, 255) if back[1] > 128 else (150, 140, 170, 255))
    img.convert("RGB").save(path, "PNG")
    print("preview", path, os.path.getsize(path))

# 浅色
make_preview(os.path.join(OUT, "color_scheme_dusk_light.png"),
    back=(250, 248, 255, 255), border=(227, 221, 245, 255),
    ctext=(18, 17, 22, 255), label=(168, 166, 178, 255), comment=(154, 147, 181, 255),
    hi_back=(228, 218, 255, 255), hi_text=(18, 17, 22, 255), hi_label=(91, 63, 196, 255),
    preedit_bg=(237, 231, 255, 255), preedit_text=(18, 17, 22, 255),
    title="暮色·浅 Dusk Light")
# 深色
make_preview(os.path.join(OUT, "color_scheme_dusk_dark.png"),
    back=(32, 30, 40, 255), border=(50, 48, 58, 255),
    ctext=(252, 249, 255, 255), label=(151, 144, 157, 255), comment=(151, 144, 157, 255),
    hi_back=(58, 47, 89, 255), hi_text=(252, 249, 255, 255), hi_label=(193, 176, 255, 255),
    preedit_bg=(44, 38, 66, 255), preedit_text=(179, 161, 255, 255),
    title="暮色·深 Dusk Dark")

print("ALL DONE")
