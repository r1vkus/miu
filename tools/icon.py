"""App icon from fresh portraits. First: sh tools/godot.sh --path godot res://main.tscn -- --render --avatars --icon
Writes assets/miu.ico (shortcuts), godot/icon.png and godot/icon.ico (window, project)."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
R = Path(__file__).resolve().parent.parent
def face():
    """She is one of many: one portrait cut into slanted slices, each slice another agent's girl (all are posed the same)."""
    ims = [Image.open(R / f"preview/3d/raw_{n}.png").convert("RGBA") for n in ("claude", "codex", "deepseek")]
    w, h = ims[0].size; k = 4; out = ims[0].copy(); lines = Image.new("L", (w * k, h * k), 0)
    for im, cut in zip(ims[1:], CUTS):
        poly = [((cut + SLANT) * w * k, 0), (w * k, 0), (w * k, h * k), ((cut - SLANT) * w * k, h * k)]
        m = Image.new("L", (w * k, h * k), 0); ImageDraw.Draw(m).polygon(poly, fill=255)
        out.paste(im, (0, 0), m.resize((w, h), Image.LANCZOS))
        ImageDraw.Draw(lines).line((poly[0], poly[3]), fill=255, width=5 * k)
    lines = Image.composite(lines.resize((w, h), Image.LANCZOS), Image.new("L", (w, h), 0), out.getchannel("A"))
    out.paste((255, 255, 255, 255), (0, 0), lines)
    return out
CUTS, SLANT = (0.335, 0.575), 0.05      # between the eyes, never through them
src = face()
S = 1024
def tile(zoom, ring):
    """Rounded square, lilac gradient (nobody's own colour), her head popping over the bottom edge. zoom = how close, ring = border width."""
    g = Image.new("RGBA", (1, S))
    for y in range(S):
        k = y / S
        g.putpixel((0, y), tuple(int(a + (b - a) * k) for a, b in zip((246, 243, 255), (196, 186, 236))) + (255,))
    bg = g.resize((S, S))
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0)); ImageDraw.Draw(glow).ellipse((S*.12, S*.05, S*.88, S*.8), fill=(255, 255, 255, 170))
    bg.alpha_composite(glow.filter(ImageFilter.GaussianBlur(90)))
    box = src.getbbox(); w = int(S * zoom)
    face = src.resize((w, w), Image.LANCZOS)
    x, y = (S - w) // 2, int(S * .5 - w * .5 + S * .03)
    sh = Image.new("RGBA", (S, S), (0, 0, 0, 0)); sh.paste((40, 30, 80, 110), (x, y + 18), face.getchannel("A"))
    bg.alpha_composite(sh.filter(ImageFilter.GaussianBlur(22)))
    lay = Image.new("RGBA", (S, S), (0, 0, 0, 0)); lay.paste(face, (x, y), face); bg.alpha_composite(lay)
    mask = Image.new("L", (S, S), 0); ImageDraw.Draw(mask).rounded_rectangle((16, 16, S-17, S-17), 230, fill=255)
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0)); out.paste(bg, (0, 0), mask)
    ImageDraw.Draw(out).rounded_rectangle((16, 16, S-17, S-17), 230, outline=(92, 80, 150, 255), width=ring)
    return out
big, small = tile(1.0, 26), tile(1.22, 44)
sizes = [256, 128, 64, 48, 40, 32, 24, 20, 16]
ims = [(big if n >= 64 else small).resize((n, n), Image.LANCZOS) for n in sizes]
for p in ("assets/miu.ico", "godot/icon.ico"):
    ims[0].save(R / p, sizes=[(n, n) for n in sizes], append_images=ims[1:])
ims[0].save(R / "godot/icon.png")
sheet = Image.new("RGBA", (560, 270), (32, 34, 40, 255)); x = 6
for im in (ims[0], ims[2], ims[3], ims[5], ims[8]): sheet.alpha_composite(im, (x, 7)); x += im.width + 12
sheet.save(R / "preview/3d/icon.png")
