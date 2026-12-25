"""Draws the maze textures. Run from the repo root: python3 tools/gen_maze_textures.py <mobs_oerkki.png>"""
import random, sys
from PIL import Image, ImageDraw

OUT = "mods/unchie_game_maze/textures/unchie_maze_%s.png"
rnd = random.Random(13)


def speckle(base, spread):
    im = Image.new("RGBA", (16, 16))
    for x in range(16):
        for y in range(16):
            n = rnd.randint(-spread, spread)
            im.putpixel((x, y), tuple(max(0, min(255, c + n)) for c in base) + (255,))
    return im


def bricks(base, mortar):
    im = speckle(base, 10)
    d = ImageDraw.Draw(im)
    for row, y in enumerate(range(0, 16, 4)):
        d.line([(0, y), (15, y)], fill=mortar)
        for x in range(4 if row % 2 else 0, 16, 8):
            d.line([(x, y), (x, y + 3)], fill=mortar)
    return im


wall = bricks((52, 46, 50), (20, 17, 20, 255))
wall.save(OUT % "wall")

moss = wall.copy()
for _ in range(60):
    moss.putpixel((rnd.randrange(16), int(16 * rnd.random() ** 0.5)), (38, 66 + rnd.randrange(20), 34, 255))
moss.save(OUT % "wall_moss")

blood = wall.copy()
d = ImageDraw.Draw(blood)
d.ellipse([4, 2, 11, 8], fill=(92, 8, 8, 255))
for x in (5, 8, 10):
    d.line([(x, 6), (x, rnd.randint(10, 15))], fill=(78, 4, 6, 255))
blood.save(OUT % "wall_blood")

floor = speckle((44, 40, 36), 12)
d = ImageDraw.Draw(floor)
d.line([(0, 9), (5, 7), (9, 10), (15, 8)], fill=(18, 15, 14, 255))
d.line([(9, 10), (8, 15)], fill=(18, 15, 14, 255))
floor.save(OUT % "floor")
speckle((16, 14, 18), 5).save(OUT % "roof")

lantern = Image.new("RGBA", (16, 16), (30, 24, 16, 255))
d = ImageDraw.Draw(lantern)
d.rectangle([3, 3, 12, 12], fill=(255, 150, 40, 255))
d.rectangle([5, 5, 10, 10], fill=(255, 220, 110, 255))
d.line([(7, 3), (7, 12)], fill=(60, 40, 20, 255))
d.line([(3, 8), (12, 8)], fill=(60, 40, 20, 255))
lantern.save(OUT % "lantern")

web = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
d = ImageDraw.Draw(web)
for end in ((15, 0), (15, 8), (15, 15), (8, 15), (0, 15)):
    d.line([(0, 0), end], fill=(170, 170, 175, 150))
for r in (5, 9, 13):
    d.arc([-r, -r, r, r], 0, 90, fill=(170, 170, 175, 130))
web.save(OUT % "cobweb")

bones = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
d = ImageDraw.Draw(bones)
ivory = (196, 186, 156, 255)
d.line([(1, 14), (10, 11)], fill=ivory, width=2)
d.line([(5, 15), (14, 13)], fill=ivory, width=2)
d.ellipse([8, 8, 13, 13], fill=ivory)
d.point([(9, 10), (11, 10)], fill=(20, 10, 10, 255))
bones.save(OUT % "bones")

# Cricket: the oerkki skin with the body darkened and the green eyes turned red.
skin = Image.open(sys.argv[1]).convert("RGBA")
for x in range(skin.width):
    for y in range(skin.height):
        r, g, b, a = skin.getpixel((x, y))
        if g > 90 and g > r * 1.5:
            skin.putpixel((x, y), (255, g // 8, 0, a))
        else:
            skin.putpixel((x, y), (r // 3, g // 4, b // 4, a))
skin.save(OUT % "cricket")
