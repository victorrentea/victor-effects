#!/usr/bin/env python3
"""🐞 ⌘⌃9: draw the ladybug's walk cycle into Sources/VictorEffects/Resources/ladybug-walk.png.

usage: tools/make-ladybug.py [out.png] [--preview dir]

Own work, drawn in code (2026-12-03, Victor: "something happier than the beetle, a
ladybug walking on the screen — it's red, more visible"). Seen from above, head
pointing RIGHT (+x), so BugWalk.spriteHeading is 0. A strip of FRAMES frames side by
side, one tripod-gait step cycle: left-front, right-middle and left-back legs push
together while the other three swing forward, then they swap.

The body is red with seven black spots; legs, head and pronotum are near-black, so on
Victor's black slides they get a soft light rim (RIM) and on a white page a soft shadow.
Drawn at SS× and downsampled, so every edge is anti-aliased.
"""

import math, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

FRAMES = 8
W, H = 320, 250          # one frame, final pixels
SS = 4                   # supersampling
RED = (214, 28, 30, 255)
RED_DARK = (150, 14, 18, 255)
BLACK = (22, 20, 22, 255)
LEG = (30, 28, 30, 255)
WHITE = (250, 248, 240, 255)
RIM = (255, 255, 255, 90)
SHADOW = (0, 0, 0, 80)

cx, cy = W * 0.42, H / 2       # elytra centre
RX, RY = 80, 74                # elytra radii
STRIDE = 18                    # leg tip swings ±STRIDE px along x
# (attach x, tip x at mid-stride) relative to cx; y mirrored per side.
LEGS = [(38, 78), (8, 18), (-22, -52)]   # front, middle, back
TIP_Y = RY + 30
KNEE_Y = RY + 10


def s(v):
    return v * SS


def leg_tip(i, side, phase):
    """Tripod gait: group A = L-front, R-middle, L-back; group B the other three."""
    group_a = (i % 2 == 0) == (side < 0)
    q = (phase + (0 if group_a else 0.5)) % 1
    ax, tx = LEGS[i]
    if q < 0.5:                       # stance: planted, slides back as the body moves on
        dx = STRIDE * (1 - 4 * q)
        lift = 0
    else:                             # swing: lifted, comes forward, a touch tucked in
        u = (q - 0.5) / 0.5
        dx = -STRIDE + 2 * STRIDE * (0.5 - 0.5 * math.cos(math.pi * u))
        lift = math.sin(math.pi * u) * 7
    tip = (cx + tx + dx, cy + side * (TIP_Y - lift))
    knee = (cx + (ax + tx + dx) / 2 + (6 if i == 0 else -6 if i == 2 else 0), cy + side * (KNEE_Y - lift * 0.5))
    hip = (cx + ax, cy + side * (RY * 0.45))
    return hip, knee, tip


def ellipse(d, x, y, rx, ry, fill):
    d.ellipse([s(x - rx), s(y - ry), s(x + rx), s(y + ry)], fill=fill)


def draw_frame(phase):
    img = Image.new("RGBA", (s(W), s(H)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # legs and antennae first: the body sits on top of their roots
    for side in (-1, 1):
        for i in range(3):
            hip, knee, tip = leg_tip(i, side, phase)
            d.line([tuple(map(s, hip)), tuple(map(s, knee)), tuple(map(s, tip))],
                   fill=LEG, width=s(5), joint="curve")
            ellipse(d, *knee, 3.2, 3.2, LEG)
            ellipse(d, *tip, 2.6, 2.6, LEG)
        # antenna: a gentle curve from the head forward and out, a club at the end
        hx = cx + RX + 44
        pts = [(hx + 2, cy + side * 8), (hx + 16, cy + side * 18), (hx + 30, cy + side * 30), (hx + 36, cy + side * 42)]
        d.line([tuple(map(s, p)) for p in pts], fill=LEG, width=s(3), joint="curve")
        ellipse(d, *pts[-1], 4, 4, LEG)

    # head, pronotum (black with two white cheeks), elytra
    ellipse(d, cx + RX + 36, cy, 17, 24, BLACK)
    ellipse(d, cx + RX + 44, cy - 13, 4, 5, WHITE)       # eyes' white rims
    ellipse(d, cx + RX + 44, cy + 13, 4, 5, WHITE)
    ellipse(d, cx + RX + 6, cy, 34, 52, BLACK)
    ellipse(d, cx + RX + 12, cy - 30, 12, 13, WHITE)
    ellipse(d, cx + RX + 12, cy + 30, 12, 13, WHITE)
    ellipse(d, cx, cy, RX, RY, RED_DARK)
    ellipse(d, cx - 1, cy, RX - 3, RY - 3, RED)
    # the seam between the wing cases
    d.line([(s(cx - RX + 4), s(cy)), (s(cx + RX - 2), s(cy))], fill=BLACK, width=s(3))
    # seven spots: one shared at the front of the seam, three a side
    ellipse(d, cx + RX - 16, cy, 13, 15, BLACK)
    for side in (-1, 1):
        ellipse(d, cx + 22, cy + side * 40, 14, 14, BLACK)
        ellipse(d, cx - 14, cy + side * 24, 15, 15, BLACK)
        ellipse(d, cx - 46, cy + side * 44, 12, 12, BLACK)
    # shine: a soft highlight on each wing case
    shine = Image.new("RGBA", img.size, (0, 0, 0, 0))
    sd = ImageDraw.Draw(shine)
    for side in (-1, 1):
        ellipse(sd, cx + 30, cy + side * 52, 22, 9, (255, 255, 255, 120))
    shine = shine.filter(ImageFilter.GaussianBlur(s(4)))
    body_mask = Image.new("L", img.size, 0)
    ellipse(ImageDraw.Draw(body_mask), cx, cy, RX - 3, RY - 3, 255)
    img.paste(Image.alpha_composite(img, shine), (0, 0), body_mask)

    # under it all: a light rim (reads on black) and a soft shadow (reads on white)
    a = img.split()[3]
    rim = a.filter(ImageFilter.MaxFilter(2 * SS * 2 + 1)).filter(ImageFilter.GaussianBlur(s(1.5)))
    shadow = a.filter(ImageFilter.GaussianBlur(s(5)))
    base = Image.new("RGBA", img.size, (0, 0, 0, 0))
    base.paste(Image.new("RGBA", img.size, SHADOW), (s(3), s(4)), shadow)
    rim_layer = Image.new("RGBA", img.size, RIM)
    rim_layer.putalpha(rim.point(lambda v: v * RIM[3] // 255))
    base = Image.alpha_composite(base, rim_layer)
    out = Image.alpha_composite(base, img)
    return out.resize((W, H), Image.LANCZOS)


def main():
    args = sys.argv[1:]
    preview = None
    if "--preview" in args:
        k = args.index("--preview"); preview = Path(args[k + 1]); del args[k:k + 2]
    out = Path(args[0]) if args else Path(__file__).resolve().parent.parent / "Sources/VictorEffects/Resources/ladybug-walk.png"
    frames = [draw_frame(k / FRAMES) for k in range(FRAMES)]
    strip = Image.new("RGBA", (W * FRAMES, H), (0, 0, 0, 0))
    for k, f in enumerate(frames):
        strip.paste(f, (k * W, 0))
    strip.save(out, optimize=True)
    print(out, strip.size, f"{FRAMES} frames of {W}x{H}")
    if preview:
        preview.mkdir(parents=True, exist_ok=True)
        for name, bg in (("dark", (12, 12, 14, 255)), ("light", (245, 245, 245, 255))):
            sheet = Image.new("RGBA", strip.size, bg)
            Image.alpha_composite(sheet, strip).convert("RGB").save(preview / f"ladybug-{name}.png")
        frames[0].save(preview / "ladybug.gif", save_all=True, append_images=frames[1:], duration=45, loop=0, disposal=2)


if __name__ == "__main__":
    main()
