import sys, random
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops
src, font, outdir = sys.argv[1:4]
base = Image.open(src).convert('RGBA')
W, H = base.size
cx, cy = 618, 601
F = ImageFont.truetype(font, 330)
random.seed(1)
noise = Image.effect_noise((W, H), 40).convert('L')
grad = Image.new('RGB', (W, H))
d = ImageDraw.Draw(grad)
for y in range(H):
    t = (y - (cy - 170)) / 340
    t = min(max(t, 0), 1)
    c0, c1 = (250, 210, 110), (196, 132, 40)
    d.line([(0, y), (W, y)], fill=tuple(int(c0[i] + (c1[i] - c0[i]) * t) for i in range(3)))
gold = ImageChops.multiply(grad, Image.merge('RGB', [noise.point(lambda v: 200 + v // 4)] * 3))
for key, ch in [('qi', '齊'), ('sui', '隋'), ('tang', '唐')]:
    m = Image.new('L', (W, H), 0)
    dm = ImageDraw.Draw(m)
    bb = dm.textbbox((0, 0), ch, font=F)
    x = cx - (bb[0] + bb[2]) / 2
    y = cy - (bb[1] + bb[3]) / 2
    dm.text((x, y), ch, font=F, fill=255)
    im = base.copy()
    sh = m.filter(ImageFilter.GaussianBlur(6))
    shadow = Image.new('RGBA', (W, H), (8, 6, 4, 0)); shadow.putalpha(sh.point(lambda v: v * 0.85))
    im.alpha_composite(shadow, (6, 9))
    em = m.filter(ImageFilter.GaussianBlur(3)).filter(ImageFilter.EMBOSS).point(lambda v: v)
    g = Image.blend(gold, Image.merge('RGB', [em] * 3), 0.0)
    hl = ImageChops.subtract(m, ImageChops.offset(m, 4, 4)).filter(ImageFilter.GaussianBlur(1.5))
    lo = ImageChops.subtract(m, ImageChops.offset(m, -4, -4)).filter(ImageFilter.GaussianBlur(1.5))
    g = ImageChops.add(g, Image.merge('RGB', [hl.point(lambda v: v // 3)] * 3))
    g = ImageChops.subtract(g, Image.merge('RGB', [lo.point(lambda v: v // 2)] * 3))
    layer = g.convert('RGBA'); layer.putalpha(m)
    im.alpha_composite(layer)
    a = im.getchannel('A').point(lambda v: 255 if v > 8 else 0).getbbox()
    c = im.crop(a); s = max(c.size)
    sq = Image.new('RGBA', (s, s), (0, 0, 0, 0)); sq.paste(c, ((s - c.size[0]) // 2, (s - c.size[1]) // 2))
    sq.resize((512, 512), Image.LANCZOS).save(f'{outdir}/china_{key}.png')
