"""Generate original Menubar game-menu artwork, using only the standard library.

The approved design proofs establish the visual direction; no generated proof,
Apple resource, Iconfactory artwork or other addon's art is sampled or traced.
Harmony/Platinum are drawn on a 16px grid. Other families use supersampled masks.
Blizzard supplies the Group Finder eye at runtime; it is deliberately absent.

Visual research (public previews only; none are generator inputs):
https://freeware.iconfactory.com/preview/woc1
https://freeware.iconfactory.com/preview/woc3
https://pixelpalooza.com/ (Lovely System, Eleonora Galli, 1998)
https://dev.os9.ca/techpubs/mac/pdf/HIGOS8Guidelines.pdf
The user's Mac OS 7.6 desktop screenshot supplied the yellow Help direction.
"""
import math
import struct
from pathlib import Path

OUTPUT = Path(__file__).resolve().parents[1] / "src/menubar-core/Media/GameMenu/icons.tga"
ROLES = ("character", "spellbook", "professions", "talents", "legacy", "quests",
         "guild", "collections", "shop", "help", "game", "bags", "shop-pound", "shop-euro", "shop-yen")
FAMILIES = ("harmony", "platinum", "aqua", "glass", "warcraft", "colour")
CELL, COLUMNS, ROWS = 32, 16, 8
COLOURS = ((246, 231, 198), (128, 175, 222), (212, 170, 82), (237, 157, 75),
           (234, 191, 87), (255, 218, 65), (238, 222, 177), (121, 169, 217),
           (242, 192, 63), (247, 122, 105), (242, 237, 222), (204, 170, 111),
           (242, 192, 63), (242, 192, 63), (242, 192, 63))
INK = (29, 28, 33)


class Drawing:
    def __init__(self, pixel=False):
        self.pixel = pixel
        self.n = 16 if pixel else 64
        self.data = [(255, 255, 255, 0)] * (self.n * self.n)

    def paint(self, inside, colour):
        rgba = (*colour, 255) if len(colour) == 3 else colour
        for y in range(self.n):
            for x in range(self.n):
                if inside((x + .5) * 16 / self.n, (y + .5) * 16 / self.n):
                    self.data[y * self.n + x] = rgba

    def polygon(self, points, colour):
        def inside(x, y):
            hit = False
            previous = points[-1]
            for current in points:
                ax, ay = previous
                bx, by = current
                if (ay > y) != (by > y) and x < (bx-ax)*(y-ay)/(by-ay)+ax:
                    hit = not hit
                previous = current
            return hit
        self.paint(inside, colour)

    def rect(self, x, y, w, h, colour):
        self.paint(lambda a, b: x <= a < x+w and y <= b < y+h, colour)

    def circle(self, x, y, radius, colour):
        self.paint(lambda a, b: (a-x)**2 + (b-y)**2 <= radius**2, colour)

    def stroke(self, points, width, colour):
        for (ax, ay), (bx, by) in zip(points, points[1:]):
            dx, dy = bx-ax, by-ay
            def inside(x, y):
                t = max(0, min(1, ((x-ax)*dx+(y-ay)*dy)/(dx*dx+dy*dy)))
                return (x-ax-t*dx)**2+(y-ay-t*dy)**2 <= (width/2)**2
            self.paint(inside, colour)

    def pixels(self):
        if self.pixel:
            return [self.data[(y//2)*16+x//2] for y in range(32) for x in range(32)]
        result = []
        for y in range(32):
            for x in range(32):
                samples = [self.data[(y*2+dy)*64+x*2+dx] for dy in (0, 1) for dx in (0, 1)]
                alpha = sum(c[3] for c in samples)
                rgb = tuple(round(sum(c[i]*c[3] for c in samples)/alpha) if alpha else 255 for i in range(3))
                result.append((*rgb, round(alpha/4)))
        return result


def currency(d, role, ink):
    """Original font-independent glyphs, matching the approved 16px studies."""
    kind = {"shop": "dollar", "shop-pound": "pound", "shop-euro": "euro", "shop-yen": "yen"}[role]
    if d.pixel:
        patterns = {
            "dollar": ("....K....", "..KKKKK..", ".K..K..K.", ".K..K....", "..K.K....", "...KK....",
                       "....KK...", "....K.K..", "....K..K.", ".K..K..K.", "..KKKKK..", "....K...."),
            "pound": ("....KKKK.", "...K....K", "..K......", "..K......", "..K......", "KKKKKKK..",
                      "..K......", "..K......", "..K......", ".K.......", "KKKKKKKK."),
            "euro": ("....KKKK.", "..KK....K", ".K.......", ".K.......", "KKKKKKKK.", ".K.......",
                     "KKKKKKK..", ".K.......", ".K.......", "..KK....K", "....KKKK."),
            "yen": ("K.......K", ".K.....K.", "..K...K..", "...K.K...", "....K....", ".KKKKKKK.",
                    "....K....", ".KKKKKKK.", "....K....", "....K....", "....K...."),
        }
        pattern = patterns[kind]
        top = (16-len(pattern))//2
        for y, line in enumerate(pattern):
            for x, mark in enumerate(line):
                if mark == "K": d.rect(3+x, top+y, 1, 1, ink)
        return
    if kind == "dollar":
        d.stroke([(11,3), (9,2), (6,2), (4,3.5), (4,5), (6,7), (10,8), (12,10), (11,12), (9,13), (6,13), (4,12)], 1.7, ink)
        d.stroke([(8,1), (8,15)], 1.2, ink)
    elif kind == "pound":
        d.stroke([(11,3), (10,2), (7,2), (5.5,3.5), (5.5,6), (6,9), (5.5,12), (4,14), (12,14)], 1.7, ink)
        d.stroke([(3,8), (10,8)], 1.7, ink)
    elif kind == "euro":
        d.stroke([(12,3), (10,2), (7,2), (4.5,4), (4,7), (4,10), (6,13), (9,14), (12,13)], 1.7, ink)
        d.stroke([(2,6.5), (10,6.5)], 1.4, ink)
        d.stroke([(2,9.5), (9,9.5)], 1.4, ink)
    else:
        d.stroke([(3,2), (8,7), (13,2)], 1.7, ink)
        d.stroke([(8,7), (8,14)], 1.7, ink)
        for y in (8,10.5): d.stroke([(4,y), (12,y)], 1.3, ink)


def sack(d, ink, platinum=False):
    if not d.pixel:
        clear = (255,255,255,0)
        d.polygon([(5,1), (7,2), (10,1), (10.5,3), (9.4,5.1), (12.3,7.4), (14,11.3),
                   (12,14), (4,14), (2,12), (3.1,8.3), (5.8,5.1), (5,3)], ink)
        d.stroke([(5.8,5.6), (9.7,5.6)], .95, clear)
        d.stroke([(10.5,10), (11.1,12)], .85, clear)
        return
    outline, cream, light, tan, shade = (37,35,37), (239,222,177), (255,246,215), (202,161,103), (137,101,64)
    shape = Drawing(pixel=True)
    shape.polygon([(5,1), (7,2), (10,1), (10,3), (9,5), (12,7), (14,11), (12,14),
                   (4,14), (2,12), (3,8), (6,5), (5,3)], cream)
    for y in range(16):
        for x in range(16):
            i = y*16+x
            if shape.data[i][3]: d.data[i] = shape.data[i]
            elif any(0 <= x+dx < 16 and 0 <= y+dy < 16 and shape.data[(y+dy)*16+x+dx][3]
                     for dx,dy in ((1,0), (-1,0), (0,1), (0,-1))): d.data[i] = (*outline,255)
    d.polygon([(10,7), (12,9), (13,11), (11,13), (5,13), (4,12), (10,12)], tan)
    d.rect(5,5,6,1,shade); d.rect(6,6,4,1,shade)
    d.rect(5,9,1,3,light); d.rect(10,9,1,3,shade)
    if platinum:
        palette = {cream:(217,223,235), light:(250,252,255), tan:(159,174,198), shade:(96,113,146)}
        d.data = [(*palette.get(p[:3],p[:3]),p[3]) for p in d.data]


def symbol(d, role, ink, clear=(255, 255, 255, 0)):
    """The shared modern/Warcraft silhouette, independently drawn geometry."""
    if role.startswith("shop"):
        currency(d, role, ink)
        return
    if role == "character":
        d.circle(8, 4.7, 2.8, ink)
        d.polygon([(1.8, 14), (2, 11), (3.4, 9), (6, 8), (10, 8), (12.6, 9), (14, 11), (14.2, 14)], ink)
    elif role == "spellbook":
        d.polygon([(1.2, 2.5), (5, 2), (8, 3.5), (11, 2), (14.8, 2.5),
                   (14.8, 13.5), (11, 13), (8, 14.5), (5, 13), (1.2, 13.5)], ink)
        d.stroke([(8, 4), (8, 12.7)], 1, clear)
    elif role == "professions":
        d.stroke([(3.2, 12.8), (11.6, 4.4)], 2.3, ink)
        d.polygon([(9, 1.6), (12.4, 1.4), (14.6, 3.6), (13.2, 5), (11.7, 4.8), (10.4, 6)], ink)
        d.stroke([(3.6, 4), (12.6, 13)], 2.4, ink)
        d.circle(4, 4, 2.8, ink)
        d.polygon([(1, 1), (3.6, 3.8), (5, 2.4), (2.4, 0)], clear)
    elif role == "talents":
        d.stroke([(3, 12), (8, 4), (13, 12)], 1.6, ink)
        for x, y in ((3, 12), (8, 4), (13, 12)):
            d.circle(x, y, 2.3, ink)
    elif role == "legacy":
        d.polygon([(2, 2.5), (5, 2), (8, 1), (11, 2), (14, 2.5), (13.5, 9), (11.5, 12), (8, 15), (4.5, 12), (2.5, 9)], ink)
        d.polygon([(8, 4.2), (9.2, 7), (12, 8), (9.2, 9), (8, 12), (6.8, 9), (4, 8), (6.8, 7)], clear)
    elif role == "quests":
        d.polygon([(6.3, 1), (9.7, 1), (9.1, 10.2), (6.9, 10.2)], ink)
        d.circle(8, 13.3, 1.5, ink)
    elif role == "guild":
        d.rect(2, 2, 12, 1.6, ink)
        d.polygon([(3, 3), (13, 3), (13, 14.5), (8, 12), (3, 14.5)], ink)
        for x in (5.8, 10.2):
            d.circle(x, 6, 1.15, clear)
            d.polygon([(x-1.6, 10), (x-1.5, 8.6), (x-.6, 7.6), (x+.6, 7.6), (x+1.5, 8.6), (x+1.6, 10)], clear)
    elif role == "collections":
        d.polygon([(2.2, 1.7), (5.3, 1.7), (5, 8), (5.8, 10.5), (8, 11.5),
                   (10.2, 10.5), (11, 8), (10.7, 1.7), (13.8, 1.7), (14.4, 8),
                   (13.5, 12), (11.5, 14), (8, 15), (4.5, 14), (2.5, 12), (1.6, 8)], ink)
        for x in (3.4, 12.6):
            for y in (4, 7.4):
                d.rect(x-.55, y, 1.1, 1.4, clear)
    elif role == "bags":
        sack(d, ink)
    elif role == "help":
        d.stroke([(5.5, 4.2), (5.7, 2.9), (7, 2), (9.1, 2), (10.5, 3), (10.7, 4.6),
                  (10, 6), (8, 7.4), (8, 9.5)], 1.9, ink)
        d.circle(8, 12.7, 1.15, ink)
    elif role == "game":
        points = []
        for i in range(32):
            angle = i*math.pi/16
            radius = 7 if i % 4 in (1, 2) else 5.4
            points.append((8+math.cos(angle)*radius, 8+math.sin(angle)*radius))
        d.polygon(points, ink)
        d.circle(8, 8, 2.5, clear)


def classic(d, role, platinum):
    if role == "bags":
        sack(d, INK, platinum)
        return
    if role.startswith("shop"):
        # Currency marks follow popup ink even on classic selected rows.
        currency(d, role, (255,255,255))
        return
    dark, white = INK, (255, 253, 242)
    pale, grey = (216, 218, 231), (140, 144, 164)
    gold, brown, blue = (242, 203, 83), (151, 99, 55), (95, 139, 208)
    def outlined(points, fill):
        if role in ("character", "spellbook", "legacy", "quests", "guild", "collections"):
            # Integer-centred strokes cover both neighbouring pixels and make
            # these compact shapes too heavy. Keep one exterior pixel of ink,
            # retaining the original filled silhouette and a crisp 16px grid.
            shape = Drawing(pixel=True)
            shape.polygon(points, fill)
            for y in range(16):
                for x in range(16):
                    index = y*16+x
                    if shape.data[index][3]:
                        d.data[index] = shape.data[index]
                    elif any(0 <= x+dx < 16 and 0 <= y+dy < 16 and shape.data[(y+dy)*16+x+dx][3]
                             for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1))):
                        d.data[index] = (*dark, 255)
            return
        d.polygon(points, fill)
        d.stroke(points+[points[0]], 1.2, dark)
    if role == "character":
        outlined([(2, 14), (2, 11), (5, 9), (11, 9), (14, 11), (14, 14)], blue)
        outlined([(5, 3), (11, 3), (11, 8), (9, 10), (7, 10), (5, 8)], (236, 192, 142))
        d.polygon([(4, 5), (4, 2), (7, 1), (11, 2), (12, 5), (10, 4), (9, 3), (6, 4)], brown)
        d.rect(6, 5, 1, 1, dark); d.rect(9, 5, 1, 1, dark)
    elif role == "spellbook":
        outlined([(1, 3), (7, 3), (8, 4), (9, 3), (15, 3), (15, 14), (9, 14), (8, 15), (7, 14), (1, 14)], (166, 56, 58))
        d.polygon([(2, 2), (6, 2), (8, 3), (10, 2), (14, 2), (14, 12), (10, 12), (8, 13), (6, 12), (2, 12)], white)
        d.stroke([(8, 3), (8, 12)], 1, brown)
        d.rect(3, 5, 3, 1, grey); d.rect(10, 5, 3, 1, grey)
        d.rect(3, 8, 3, 1, grey); d.rect(10, 8, 3, 1, grey)
    elif role == "professions":
        d.stroke([(3, 13), (10, 6)], 3.4, dark)
        d.stroke([(3, 13), (10, 6)], 1.4, brown)
        outlined([(7, 2), (9, 1), (15, 6), (12, 9), (9, 6), (7, 6), (5, 4)], pale)
        d.stroke([(8, 3), (12, 6)], 1, white)
    elif role == "talents":
        d.stroke([(3, 12), (8, 4), (13, 12)], 2, dark)
        for x, y in ((3, 12), (8, 4), (13, 12)):
            d.circle(x, y, 2.7, dark); d.circle(x, y, 1.7, gold)
    elif role == "legacy":
        outlined([(2, 2), (14, 2), (14, 9), (12, 12), (8, 15), (4, 12), (2, 9)], gold)
        d.polygon([(4, 4), (12, 4), (12, 9), (10, 12), (8, 13), (6, 12), (4, 9)], (122, 91, 184))
        d.polygon([(8, 5), (9, 8), (11, 9), (9, 10), (8, 12), (7, 10), (5, 9), (7, 8)], gold)
    elif role == "quests":
        outlined([(2, 2), (13, 2), (14, 3), (14, 5), (12, 5), (12, 12), (14, 12), (14, 14), (2, 14), (2, 12), (3, 12), (3, 4), (2, 4)], (243, 231, 183))
        d.rect(7, 4, 2, 6, dark); d.rect(7, 11, 2, 1, dark)
    elif role == "guild":
        outlined([(3, 3), (13, 3), (13, 14), (8, 12), (3, 14)], blue)
        d.rect(2, 2, 12, 1, dark)
        for x in (2, 14): d.rect(x-1, 1, 2, 2, gold)
        for x in (6, 10):
            d.circle(x, 6, 1.2, gold); d.rect(x-1, 8, 2, 2, gold)
    elif role == "collections":
        outlined([(2, 6), (14, 6), (14, 14), (2, 14)], pale)
        d.rect(5, 3, 6, 1, dark)
        d.rect(5, 4, 1, 2, dark); d.rect(10, 4, 1, 2, dark)
        d.rect(3, 7, 10, 1, white); d.rect(6, 9, 4, 3, blue)
    elif role == "help":
        # Original compact yellow Guide-inspired badge, not a chat balloon.
        outlined([(5, 1), (11, 1), (14, 4), (14, 9), (11, 12), (5, 12), (2, 9), (2, 4)], (246, 232, 126))
        d.rect(5, 12, 6, 2, dark); d.rect(6, 12, 4, 1, pale)
        d.stroke([(6, 4), (7, 3), (9, 3), (10, 4), (10, 5), (8, 7), (8, 8)], 1.2, dark)
        d.rect(8, 10, 1, 1, dark)
    elif role == "game":
        symbol(d, role, dark)
        inner = Drawing(pixel=True); symbol(inner, role, pale)
        for y in range(1, 15):
            for x in range(1, 15):
                i = y*16+x
                if inner.data[i][3] and all(inner.data[(y+dy)*16+x+dx][3] for dx, dy in ((-1,0),(1,0),(0,-1),(0,1))):
                    d.data[i] = (*pale, 255)
    if platinum:
        # One extra facet on existing surfaces, preserving transparent holes.
        original = list(d.data)
        for y in range(1, 16):
            for x in range(16):
                i = y*16+x
                rgb = original[i][:3]
                if original[i][3] and rgb != INK and original[i-16][:3] == INK:
                    d.data[i] = (*tuple(min(255, round(v*.72+255*.28)) for v in rgb), 255)


def generate():
    width, height = CELL*COLUMNS, CELL*ROWS
    data = bytearray(b"\xff\xff\xff\x00" * width*height)
    for row, family in enumerate(FAMILIES):
        for col, role in enumerate(ROLES):
            d = Drawing(pixel=row < 2)
            if row < 2:
                classic(d, role, family == "platinum")
            else:
                ink = COLOURS[col] if family == "colour" and not role.startswith("shop") else (255, 255, 255)
                if role == "help" and family in ("aqua", "glass"):
                    d.circle(8, 8, 6.9, ink); d.circle(8, 8, 5.6, (255,255,255,0))
                    # Fit the question within its ring without shrinking strokes.
                    d.stroke([(6.1, 5.6), (6.4, 4.7), (8, 4.2), (9.5, 4.8), (9.8, 6), (8, 7.8), (8, 9)], 1.3, ink)
                    d.circle(8, 11.5, .8, ink)
                else:
                    symbol(d, role, ink)
            pixels = d.pixels()
            for y in range(CELL):
                for x in range(CELL):
                    red, green, blue, alpha = pixels[y*CELL+x]
                    if family == "aqua" and not role.startswith("shop"):
                        shade = 1 - .15*y/(CELL-1)
                        red, green, blue = (round(v*shade) for v in (red,green,blue))
                    offset = ((row*CELL+y)*width+col*CELL+x)*4
                    data[offset:offset+4] = bytes((blue,green,red,alpha))
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    header = struct.pack("<BBBHHBHHHHBB", 0,0,2,0,0,0,0,0,width,height,32,0x28)
    OUTPUT.write_bytes(header+data)
    print(OUTPUT)


def notification_led():
    """Original small green indicator with a dark rim and lit upper surface."""
    size = 16
    pixels = bytearray()
    for y in range(size):
        for x in range(size):
            radius = math.hypot(x + .5 - size / 2, y + .5 - size / 2)
            alpha = round(255 * max(0, min(1, 7.5 - radius)))
            if radius > 5.6:
                red, green, blue = 24, 62, 18
            else:
                light = max(0, 1 - math.hypot(x - 5, y - 4) / 10)
                red, green, blue = round(36 + 105 * light), round(139 + 104 * light), round(12 + 55 * light)
                if math.hypot(x - 5, y - 4) < 1.5:
                    red, green, blue = 223, 255, 182
            pixels.extend((blue, green, red, alpha))
    path = OUTPUT.with_name("notification-led.tga")
    path.write_bytes(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, size, size, 32, 0x28) + pixels)
    print(path)


if __name__ == "__main__":
    generate()
    notification_led()
