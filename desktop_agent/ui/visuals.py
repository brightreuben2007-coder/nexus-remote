"""Local decorative animation. No network or device data is sampled."""

import math
import random
import time
import tkinter as tk
from math import cos, pi, sin

from PIL import Image, ImageDraw, ImageFont


def mix(a, b, k):
    return "#" + "".join(
        f"{round(int(a[i : i + 2], 16) * (1 - k) + int(b[i : i + 2], 16) * k):02x}"
        for i in (1, 3, 5)
    )


def continents():
    # Simplified longitude / latitude coastlines, sampled into a dot map.
    mask = Image.new("1", (360, 180))
    draw = ImageDraw.Draw(mask)
    for shore in [
        [
            (-168, 66),
            (-142, 71),
            (-110, 69),
            (-85, 74),
            (-55, 50),
            (-78, 36),
            (-81, 25),
            (-98, 28),
            (-79, 8),
            (-92, 14),
            (-116, 30),
            (-125, 51),
            (-145, 60),
            (-166, 55),
        ],
        [(-74, 59), (-54, 84), (-15, 80), (-42, 59)],
        [(-81, 8), (-67, 12), (-48, 2), (-34, -7), (-48, -27), (-67, -55), (-76, -14)],
        [
            (-17, 15),
            (-5, 36),
            (12, 37),
            (32, 31),
            (43, 12),
            (51, 11),
            (40, -7),
            (34, -26),
            (19, -35),
            (12, -17),
            (8, 4),
            (-9, 5),
        ],
        [
            (-10, 36),
            (-9, 44),
            (6, 53),
            (22, 59),
            (9, 58),
            (26, 71),
            (48, 65),
            (95, 77),
            (177, 66),
            (161, 54),
            (138, 55),
            (118, 23),
            (104, 10),
            (98, 21),
            (87, 23),
            (77, 7),
            (66, 23),
            (56, 26),
            (46, 14),
            (34, 34),
            (23, 40),
            (10, 44),
        ],
        [
            (112, -22),
            (131, -11),
            (137, -17),
            (145, -11),
            (154, -28),
            (143, -39),
            (128, -31),
            (114, -35),
        ],
        [(96, 5), (114, -3), (119, 7), (133, -7), (107, -9)],
        [(129, 31), (143, 45), (141, 36)],
        [(-8, 50), (-5, 58), (2, 51)],
        [(44, -24), (50, -13), (49, -24)],
    ]:
        draw.polygon([(x + 180, 90 - y) for x, y in shore], fill=1)
    for lat in range(-56, 84, 4):
        y = math.radians(lat)
        for lon in range(-180, 180, round(4 / cos(y))):
            if mask.getpixel((180 + lon, 90 - lat)):
                yield (
                    cos(y) * sin(math.radians(lon)),
                    -sin(y),
                    cos(y) * cos(math.radians(lon)),
                )


LAND = tuple(continents())


def globe(t, bg, ink, accent):
    img = Image.new("RGBA", (660, 480))
    d = ImageDraw.Draw(img)
    edge = mix(bg, accent, 0.45)
    for r in (237, 221, 202):
        d.ellipse((330 - r, 240 - r, 330 + r, 240 + r), outline=edge, width=2)
    d.ellipse((128, 38, 532, 442), fill=mix(bg, accent, 0.07), outline=accent, width=3)
    for i in range(-4, 5):
        y = 201 * sin(i * pi / 10)
        x = 201 * cos(i * pi / 10)
        d.line((330 - x, 240 + y, 330 + x, 240 + y), fill=edge, width=1)
        x = 201 * sin((i * pi / 9 + t) % pi - pi / 2)
        d.line(
            [(330 + x * cos(a / 16), 240 + 201 * sin(a / 16)) for a in range(-25, 26)],
            fill=edge,
            width=2,
        )
    c, s = cos(t), sin(t)
    for x, y, z in LAND:
        if z * c - x * s > 0:
            u, v = 330 + 201 * (x * c + z * s), 240 + 201 * y
            d.ellipse((u - 2, v - 2, u + 2, v + 2), fill=ink)
    for i in range(0, 360, 45):
        a = i + t * 25
        d.arc((94, 4, 566, 476), a, a + 12, fill=accent, width=5)
    for sign in (-1, 1):
        path = [
            (330 + 305 * cos(a / 30), 240 + sign * 95 * cos(a / 30) + 65 * sin(a / 30))
            for a in range(190)
        ]
        d.line(path, fill=accent, width=2)
        x, y = path[int(t * 130 * sign) % 189]
        for r, color in ((10, accent), (5, ink)):
            d.ellipse((x - r, y - r, x + r, y + r), fill=color)
    return img


class Panorama(tk.Canvas):
    def __init__(self, parent):
        super().__init__(parent, height=210, width=1, highlightthickness=0)
        self.paused = False
        self.elapsed = 0
        self.last = 0
        self.palette = None
        self.bind("<Configure>", self.layout)

    def theme(self, *palette):
        self.palette = palette
        self.layout()

    def layout(self, event=None):
        w, h = self.winfo_width(), self.winfo_height()
        if not self.palette or w < 10:
            return
        bg, ink, accent = self.palette
        self.configure(bg=bg)
        self.delete("all")
        rng = random.Random(17)
        # Scroll a duplicated strip so glyphs are rasterized only on resize.
        strip = Image.new("RGB", (w, h), bg)
        d = ImageDraw.Draw(strip)
        font = ImageFont.load_default(size=13)
        for x in range(0, w, 31):
            d.line((x, 0, x, h), fill=mix(bg, ink, 0.055))
            y = rng.randrange(h)
            for j in range(9):
                color = mix(bg, accent, 0.085 + 0.5 * (j / 8) ** 3)
                char = rng.choice("0123456789ABCDEF")
                top = (y + 16 * j) % h
                d.text((x + 11, top), char, font=font, fill=color)
                if top + 16 > h:
                    d.text((x + 11, top - h), char, font=font, fill=color)
        self.rain = self.photo(strip)
        self.create_image(0, 0, image=self.rain, anchor="nw", tags="rain")
        self.create_image(0, -h, image=self.rain, anchor="nw", tags="rain")
        self.offset = 0
        self.world = self.create_image(w / 2, (h - 86 if w < 760 else h) / 2)
        for x, dx in ((1, 18), (w - 2, -18)):
            for y, dy in ((1, 14), (h - 2, -14)):
                self.create_line(x + dx, y, x, y, x, y + dy, fill=accent, width=2)
        self.render()

    def render(self):
        bg, ink, accent = self.palette
        w, h = self.winfo_width(), self.winfo_height()
        scale = min(
            (h - (98 if w < 760 else 12)) / 480, w / (1520 if w >= 760 else 710)
        )

        img = globe(self.elapsed * 0.19, bg, ink, accent)
        width, height = (int(v * scale) for v in img.size)
        if min(width, height) < 1:
            return
        rgb = Image.new("RGB", img.size, bg)
        rgb.paste(img, mask=img)
        frame = rgb.resize((width, height), Image.Resampling.BILINEAR)
        self.earth = self.photo(frame)
        self.itemconfigure(self.world, image=self.earth)

    def photo(self, frame):
        header = f"P6 {frame.width} {frame.height} 255 ".encode()
        return tk.PhotoImage(master=self, data=header + frame.tobytes(), format="PPM")

    def advance(self, playing):
        now = time.monotonic()
        if (
            self.paused
            or playing
            or now - self.last < 0.12
            or not self.winfo_viewable()
            or not hasattr(self, "world")
        ):
            self.last = now if playing or self.paused else self.last
            return
        dt = min(0.15, now - self.last)
        self.elapsed += dt
        self.last = now
        height = self.winfo_height()
        new = (self.offset + dt * 34) % height
        self.move("rain", 0, new - self.offset)
        self.offset = new
        self.render()
        # Leave time for input processing even when rendering is slow.
        self.last = time.monotonic()
