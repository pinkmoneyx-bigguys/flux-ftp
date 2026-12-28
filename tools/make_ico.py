"""The icon of Flux FTP: the light tile of Flux and the wave between two shores, the same outline the program
draws (Icons.logo). Makes an .ico (16 to 256 px, with thicker lines at small sizes) and a PNG of 1024 px."""
import re
import sys

from PIL import Image, ImageDraw

GLYPH = "M5.5 12C7.6 12 7.4 7.5 9.1 7.5C11.2 7.5 12.8 16.5 14.9 16.5C16.6 16.5 16.4 12 18.5 12"
DOTS = ((4.25, 12), (19.75, 12))  # the shores
TILE = (250, 250, 250, 255)
INK = (10, 10, 10, 255)


def subpaths(d):
    """Polylines of an SVG path with M L H V C Z (absolute)"""
    tokens = re.findall(r"[MLHVCZ]|-?\d*\.?\d+", d)
    out, cur, start, pts = [], (0, 0), (0, 0), []
    i, cmd = 0, None
    while i < len(tokens):
        t = tokens[i]
        if t.isalpha():
            cmd = t
            i += 1
            if cmd == "Z":
                pts.append(start)
                out.append(pts)
                pts = []
                cur = start
            continue
        n = lambda k: float(tokens[i + k])
        if cmd == "M":
            if pts:
                out.append(pts)
            cur = start = (n(0), n(1))
            pts = [cur]
            i += 2
            cmd = "L"
        elif cmd == "L":
            cur = (n(0), n(1)); pts.append(cur); i += 2
        elif cmd == "H":
            cur = (n(0), cur[1]); pts.append(cur); i += 1
        elif cmd == "V":
            cur = (cur[0], n(0)); pts.append(cur); i += 1
        elif cmd == "C":
            c1, c2, p = (n(0), n(1)), (n(2), n(3)), (n(4), n(5))
            for s in range(1, 33):
                t_ = s / 32
                u = 1 - t_
                pts.append((u ** 3 * cur[0] + 3 * u * u * t_ * c1[0] + 3 * u * t_ * t_ * c2[0] + t_ ** 3 * p[0],
                            u ** 3 * cur[1] + 3 * u * u * t_ * c1[1] + 3 * u * t_ * t_ * c2[1] + t_ ** 3 * p[1]))
            cur = p
            i += 6
    if pts:
        out.append(pts)
    return out


def render(size, stroke, ss=8, tile=True):
    big = size * ss
    img = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if tile:
        d.rounded_rectangle([0, 0, big - 1, big - 1], radius=int(big * 0.25), fill=TILE)
    # the glyph sits in the tile's middle 76% (as Flux Torrent's wave)
    margin = big * 0.12
    k = (big - 2 * margin) / 24
    r = stroke * k / 2
    for poly in subpaths(GLYPH):
        pts = [(margin + x * k, margin + y * k) for x, y in poly]
        d.line(pts, fill=INK, width=max(1, int(round(r * 2))), joint="curve")
        for (x, y) in pts:
            d.ellipse([x - r, y - r, x + r, y + r], fill=INK)
    for x, y in DOTS:
        cx, cy, dot = margin + x * k, margin + y * k, (1.25 + stroke / 2) * k
        d.ellipse([cx - dot, cy - dot, cx + dot, cy + dot], fill=INK)
    return img.resize((size, size), Image.LANCZOS)


if __name__ == "__main__":
    ico, png = sys.argv[1], sys.argv[2]
    sizes = [16, 20, 24, 32, 40, 48, 64, 96, 128, 256]
    # small sizes get thicker lines so they survive the pixels
    images = [render(s, 2.6 if s <= 20 else 2.4 if s <= 32 else 2.1) for s in sizes]
    images[-1].save(ico, format="ICO", sizes=[(s, s) for s in sizes], append_images=images[:-1])
    render(1024, 2.1).save(png)
    sheet = Image.new("RGBA", (40 + sum(sizes) + 10 * len(sizes), 300), (23, 23, 23, 255))
    x = 20
    for s, im in zip(sizes, images):
        sheet.alpha_composite(im, (x, 280 - s))
        x += s + 10
    sheet.alpha_composite(render(200, 2.1), (20, 10))
    sheet.save(png.replace(".png", "-sheet.png"))
