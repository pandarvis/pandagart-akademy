"""Composer la planche et les GIF à partir des tampons d’images de Godot."""
import argparse
import json
import shutil
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageOps


SEQUENCES = [
    ("rotation", "rotation", 125, True),
    ("approche", "travelling", 125, True),
    ("marche", "marche", 180, False),
    ("heures", "lumiere", 380, False),
    ("plongee", "plongee", 170, False),
]
PORTRAIT = (430, 932)


def collect_stills(source, output):
    measures = json.loads((source / "mesures.json").read_text(encoding="utf-8"))
    for name, result in measures.items():
        if not isinstance(result, dict) or "calls" not in result:
            continue
        path = source / f"{name}.png"
        expected = (390, 844) if name == "11-region-390" else PORTRAIT
        with Image.open(path) as frame:
            if frame.size != expected or frame.size != (result["width"], result["height"]):
                raise ValueError(f"{name} · dimensions incompatibles avec la mesure")
        shutil.copy2(path, output / path.name)
    shutil.copy2(source / "mesures.json", output / "mesures.json")


def write_animation(source, destination, delay, reverse):
    paths = sorted(source.glob("*.png"))
    if len(paths) != 12:
        raise ValueError(f"{source} · douze vues attendues, {len(paths)} présentes")
    frames = []
    samples = Image.new("RGB", (860, 1398))
    for index, path in enumerate(paths):
        with Image.open(path) as frame:
            if frame.size != PORTRAIT:
                raise ValueError(f"{path} · capture hors format")
            frames.append(frame.convert("RGB"))
            samples.paste(frame.resize((215, 466)), ((index % 4) * 215, (index // 4) * 466))
    # Une palette commune évite que les ombres changent de teinte entre deux images.
    palette = samples.quantize(256, method=Image.Quantize.MEDIANCUT)
    indexed = [frame.quantize(palette=palette, dither=Image.Dither.FLOYDSTEINBERG) for frame in frames]
    if reverse:
        indexed.extend(indexed[-2:0:-1])
    indexed[0].save(destination, save_all=True, append_images=indexed[1:],
                    duration=delay, loop=0, optimize=False, disposal=1)
    with Image.open(destination) as gif:
        if gif.n_frames < 4:
            raise ValueError(f"{destination} · séquence immobile")


def draw_board(output):
    paper = Image.new("RGB", (1600, 2060), "#142d31")
    draw = ImageDraw.Draw(paper)
    fonts = Path(__file__).resolve().parents[1] / "assets"
    cream, gold, sage = "#f5ecd4", "#deb478", "#b9cec0"

    def words(x, y, label, size, tint=cream, display=False):
        face = "CormorantGaramond.ttf" if display else "InstrumentSans.ttf"
        font = ImageFont.truetype(str(fonts / face), size)
        draw.text((x, y), label, font=font, fill=tint, anchor="lt")

    def picture(key, origin, size, crop=None):
        with Image.open(output / "carte" / f"{key}.png") as source:
            image = source.crop(crop) if crop else source
            paper.paste(ImageOps.fit(image, size, method=Image.Resampling.LANCZOS), origin)

    def rule(y):
        draw.line((74, y, 1526, y), fill="#54736c", width=2)

    words(74, 54, "P A N D A G A R T   A K A D E M Y", 25, gold)
    words(74, 101, "Un jour dans le Val des Brumes", 84, display=True)
    words(76, 208, "De la vallée à une seule case, les cités gardent leur nom, leur couleur et leur histoire.", 31, sage)
    rule(276)
    for index, (key, title) in enumerate([
        ("01-vallee", "La vallée entière"), ("02-region", "Les terres du siège"),
        ("05-capitale", "L’Académie"), ("09-instable", "La frontière instable"),
    ]):
        x = 74 + index * 368
        words(x, 308, title, 30, display=True)
        draw.rounded_rectangle((x - 2, 369, x + 338, 1102), radius=6, fill="#7c866f")
        picture(key, (x + 1, 372), (335, 726))

    words(74, 1146, "Lumières de décembre", 49, gold, True)
    for index, (hour, title) in enumerate([(7, "Aube"), (12, "Midi"), (17, "Heure dorée"), (22, "Nuit")]):
        x = 74 + index * 368
        picture(f"decembre-{hour:02d}h", (x, 1220), (340, 246), (36, 309, 397, 573))
        words(x, 1490, f"{hour:02d} h  ·  {title}", 25, sage)
    rule(1548)
    words(74, 1588, "Aubefeuille, du premier toit à la ville fortifiée", 49, display=True)
    for index in range(5):
        x = 74 + index * 294
        picture(f"rang-{index + 1}", (x, 1680), (276, 202), (38, 100, 392, 354))
        words(x, 1903, f"Académie  {index + 1}", 26, sage)
    rule(1970)
    words(74, 2001, "Territoires   /   Rendus du jeu dans Godot", 23, gold)
    words(1191, 2001, "430 × 932   /   Décembre", 23, sage)
    paper.save(output / "carte-v2.png", optimize=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("captures", type=Path, help="Dossier contenant les PNG, les séquences et mesures.json")
    parser.add_argument("--sortie", type=Path, default=Path(__file__).resolve().parent)
    args = parser.parse_args()
    output = args.sortie / "carte"
    output.mkdir(parents=True, exist_ok=True)
    collect_stills(args.captures, output)
    for name, folder, delay, reverse in SEQUENCES:
        write_animation(args.captures / folder, output / f"{name}.gif", delay, reverse)
    draw_board(args.sortie)


if __name__ == "__main__":
    main()
