"""Assemble les deux séries de trames Godot, à la taille originale du téléphone."""
import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


def compare(before, after, output, font, reference, prototype):
    names = sorted(path.name for path in before.glob("*.png"))
    if not names or names != sorted(path.name for path in after.glob("*.png")):
        raise ValueError(f"Séries de trames différentes pour {before.name}")
    sequence = []
    for name in names:
        with Image.open(before / name) as left, Image.open(after / name) as right:
            if left.size != right.size or left.size != (430, 932):
                raise ValueError(f"Format incorrect pour {name}")
            pair = Image.new("RGB", (860, 962), "#17292d")
            pair.paste(left, (0, 30))
            pair.paste(right, (430, 30))
        ink = ImageDraw.Draw(pair)
        ink.text((12, 4), reference, fill="#f3e5cb", font=font)
        ink.text((442, 4), prototype, fill="#f3e5cb", font=font)
        sequence.append(pair)
    # Une seule palette par comparaison évite le scintillement des aplats.
    swatches = Image.new("RGB", (215, 241 * len(sequence)))
    for i, frame in enumerate(sequence):
        swatches.paste(frame.resize((215, 241)), (0, 241 * i))
    palette = swatches.quantize(256)
    indexed = [frame.quantize(palette=palette, dither=Image.Dither.NONE) for frame in sequence]
    rate = after / "cadence.txt"
    fps = int(rate.read_text().strip()) if rate.exists() else 15
    centiseconds = [round(i * 100 / fps) for i in range(len(indexed) + 1)]
    duration = [10 * (end - start) for start, end in zip(centiseconds, centiseconds[1:])]
    duration[-1] += 650
    indexed[0].save(output, save_all=True, append_images=indexed[1:], loop=0,
                    duration=duration, optimize=False, disposal=1)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for argument in ("before", "after", "destination"):
        parser.add_argument(argument, type=Path)
    parser.add_argument("--reference", default="Avant")
    parser.add_argument("--prototype", default="Prototype")
    args = parser.parse_args()
    face = ImageFont.truetype(str(Path(__file__).resolve().parents[1] / "assets/InstrumentSans.ttf"), 18)
    args.destination.mkdir(parents=True, exist_ok=True)
    for folder in sorted(args.before.iterdir()):
        if folder.is_dir():
            compare(folder, args.after / folder.name, args.destination / f"{folder.name}.gif", face,
                    args.reference, args.prototype)
