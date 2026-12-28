"""Render the same chamfered N as the Android launcher at Windows icon sizes."""

from pathlib import Path

from PIL import Image, ImageDraw


def main():
    target = Path(__file__).parent / "build/nexus.ico"
    target.parent.mkdir(exist_ok=True)
    icon = Image.new("RGBA", (864, 864))
    draw = ImageDraw.Draw(icon)

    def polygon(color, points):
        draw.polygon([(x * 8, y * 8) for x, y in points], fill=color)

    polygon(
        "#161513",
        [
            (15, 2),
            (93, 2),
            (106, 15),
            (106, 93),
            (93, 106),
            (15, 106),
            (2, 93),
            (2, 15),
        ],
    )
    polygon(
        "#E6DCC8",
        [
            (20, 85),
            (20, 30),
            (27, 23),
            (38, 23),
            (72, 61),
            (72, 47),
            (88, 47),
            (88, 78),
            (81, 85),
            (70, 85),
            (36, 47),
            (36, 85),
        ],
    )
    polygon("#FF6A00", [(72, 23), (88, 23), (88, 37), (72, 37)])
    icon.save(target, sizes=[(n, n) for n in (16, 24, 32, 48, 64, 128, 256)])


if __name__ == "__main__":
    main()
