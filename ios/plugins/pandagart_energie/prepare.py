"""Build the optional iOS bridge on a Mac and enable it in an export copy."""

import argparse
import json
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import tempfile


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
CACHE = ROOT / "build" / "pandagart-ios-plugins"
NAME = "pandagart_energie"
CONFIGS = ("debug", "release")


def build_slice(engine, work, config, simulator):
    flags = ["platform=ios", "arch=arm64", "target=template_" + config,
             "simulator=" + ("yes" if simulator else "no"), "vulkan=no"]
    subprocess.run(["scons", *flags, "compiledb=yes", "compiledb_gen_only=yes"], cwd=engine, check=True)
    entries = json.loads((engine / "compile_commands.json").read_text())
    entry = next(row for row in entries if Path(row["file"]).name == "os_ios.mm")
    args = list(entry["arguments"]) if "arguments" in entry else shlex.split(entry["command"])
    obj_index = args.index("-o") + 1
    directory = Path(entry["directory"])
    engine_object = (directory / args[obj_index]).resolve().relative_to(engine)
    # SCons generates the same headers and platform definitions as the export template.
    subprocess.run(["scons", *flags, str(engine_object)], cwd=engine, check=True)
    work.mkdir(parents=True)
    obj = work / (NAME + ".o")
    args[obj_index] = str(obj)
    input_index = next(i for i, value in enumerate(args) if Path(value).name == "os_ios.mm")
    args[input_index] = str(HERE / (NAME + ".mm"))
    subprocess.run(args, cwd=directory, check=True)
    library = work / ("lib" + NAME + ".a")
    subprocess.run(["xcrun", "libtool", "-static", "-o", str(library), str(obj)], check=True)
    return library


def build(engine):
    if not (engine / "SConstruct").is_file():
        raise SystemExit("Indiquez le dossier des sources de Godot 4.7.2-stable.")
    CACHE.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as temporary:
        work = Path(temporary)
        for config in CONFIGS:
            device = build_slice(engine, work / config / "device", config, False)
            simulator = build_slice(engine, work / config / "simulator", config, True)
            name = f"{NAME}.{config}.xcframework"
            product = work / name
            subprocess.run(["xcodebuild", "-create-xcframework", "-library", str(device),
                            "-library", str(simulator), "-output", str(product)], check=True)
        for product in work.glob("*.xcframework"):
            shutil.copytree(product, CACHE / product.name, dirs_exist_ok=True)


def install(project, optional=False):
    frameworks = [CACHE / f"{NAME}.{config}.xcframework" for config in CONFIGS]
    ready = all((path / "Info.plist").is_file() for path in frameworks)
    if not ready:
        if optional:
            return
        raise SystemExit("Compilez d’abord le plugin avec la commande build.")
    target = project / "ios" / "plugins" / NAME
    target.mkdir(parents=True, exist_ok=True)
    for path in frameworks:
        shutil.copytree(path, target / path.name, dirs_exist_ok=True)
    shutil.copyfile(HERE / f"{NAME}.gdip.in", target / f"{NAME}.gdip")
    presets = project / "export_presets.cfg"
    text = presets.read_text(encoding="utf-8")
    sections = re.split(r"(?m)^(?=\[preset\.\d+(?:\.options)?\]$)", text)
    for i, section in enumerate(sections):
        if 'platform="iOS"' not in section.splitlines():
            continue
        options = sections[i + 1]
        if not options.startswith(section.splitlines()[0][:-1] + ".options]"):
            raise SystemExit("Options du préréglage iOS introuvables.")
        lines = [line for line in options.splitlines() if not line.startswith("plugins/PandagartEnergie=")]
        lines.insert(1, "plugins/PandagartEnergie=true")
        sections[i + 1] = "\n".join(lines) + "\n"
        presets.write_text("".join(sections), encoding="utf-8")
        return
    raise SystemExit("Préréglage iOS introuvable.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="action", required=True)
    commands.add_parser("build").add_argument("engine", type=Path)
    installer = commands.add_parser("install")
    installer.add_argument("project", type=Path)
    installer.add_argument("--if-built", action="store_true")
    args = parser.parse_args()
    if args.action == "build":
        build(args.engine.resolve())
    else:
        install(args.project.resolve(), args.if_built)
