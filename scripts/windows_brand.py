"""Generate Windows resources from the same distribution manifest for both executables."""
import argparse
from pathlib import Path
import re
import tomllib

ROOT = Path(__file__).resolve().parents[1]
RUNNER = ROOT / "flutter/windows/runner"


def literal(value):
    if any(ord(char) < 32 for char in value):
        raise ValueError("Caractere de controle em um recurso Windows")
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("output", type=Path)
    parser.add_argument("--target", required=True)
    parser.add_argument("--portable", action="store_true")
    args = parser.parse_args()
    with (ROOT / "branding/config.toml").open("rb") as source:
        app = tomllib.load(source)["application"]
    filename = app["portable" if args.portable else "executable"]
    if filename != args.target or Path(filename).name != filename:
        parser.error(f"Alinhe o nome do alvo {args.target} com {filename} em branding/config.toml")
    icon = ROOT / "res/icon.ico" if args.portable else RUNNER / "resources/app_icon.ico"
    fields = {
        "PRODUCT": app["name"],
        "DESCRIPTION": app["description"],
        "COMPANY": app["company"],
        "FILENAME": filename,
        "INTERNAL": Path(filename).stem,
        "WEBSITE": app["website"],
        "ICON": icon.as_posix(),
    }
    lines = ['#pragma code_page(65001)']
    lines.extend(f"#define UNIDESK_{key} {literal(value)}" for key, value in fields.items())
    if args.portable:
        with (ROOT / "Cargo.toml").open("rb") as source:
            version = tomllib.load(source)["package"]["version"]
        pubspec = (ROOT / "flutter/pubspec.yaml").read_text(encoding="utf-8")
        match = re.search(r"^version:\s*([\d.]+)\+(\d+)\s*$", pubspec, re.M)
        if not match or match[1] != version:
            parser.error("Versões divergentes em Cargo.toml e flutter/pubspec.yaml")
        components = version.split(".") + [match[2]]
        lines.extend(f"#define FLUTTER_VERSION_{key} {value}" for key, value in
                     zip(("MAJOR", "MINOR", "PATCH", "BUILD"), components, strict=True))
        lines.extend([
            f'#define FLUTTER_VERSION {literal(version)}',
            f'#include {literal((RUNNER / "Runner.rc").as_posix())}',
            f'1 24 {literal((ROOT / "res/manifest.xml").as_posix())}',
        ])
    args.output.write_text("\n".join(lines) + "\n", encoding="utf-8-sig")


if __name__ == "__main__":
    main()
