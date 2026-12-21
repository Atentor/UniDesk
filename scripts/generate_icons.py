"""Regenera os recursos Windows do UniDesk a partir da arte RGBA original."""

from io import BytesIO
from pathlib import Path
import tomllib

from PIL import Image, ImageChops


ROOT = Path(__file__).resolve().parents[1]
PNG_SIZES = (16, 24, 32, 48, 64, 128, 256, 512, 1024)
ICO_SIZES = PNG_SIZES[:-2]


def artwork():
    with (ROOT / "branding/config.toml").open("rb") as profile:
        path = ROOT / tomllib.load(profile)["branding"]["logo"]
    if not path.is_file():
        raise ValueError(f"Logo ausente: {path}")
    with Image.open(path) as source:
        if "A" not in source.getbands() and "transparency" not in source.info:
            raise ValueError("Logo.png precisa de um canal alfa.")
        rgba = source.convert("RGBA")
    alpha = rgba.getchannel("A")
    bounds = alpha.getbbox()
    if not bounds or alpha.getextrema()[0] != 0:
        raise ValueError("A logo precisa de conteúdo visível e fundo transparente.")

    # O branco do monitor no PNG original tem alfa 254. Torna apenas o branco
    # já quase opaco totalmente opaco, mantendo canais RGB e bordas suaves.
    red, green, blue, _ = rgba.split()
    white = ImageChops.darker(ImageChops.darker(red, green), blue)
    white = white.point(lambda value: 255 if value >= 245 else 0)
    near_opaque = alpha.point(lambda value: 255 if value >= 250 else 0)
    rgba.putalpha(ImageChops.lighter(alpha, ImageChops.darker(white, near_opaque)))

    cropped = rgba.crop(bounds)
    side = max(cropped.size)
    square = Image.new("RGBA", (side, side))
    square.paste(cropped, ((side - cropped.width) // 2, (side - cropped.height) // 2))
    return square


def encode(image, fmt, **options):
    stream = BytesIO()
    image.save(stream, format=fmt, **options)
    return stream.getvalue()


def main():
    square = artwork()
    images = {
        size: square.resize((size, size), Image.Resampling.LANCZOS)
        for size in PNG_SIZES
    }
    pngs = {size: encode(image, "PNG") for size, image in images.items()}
    sizes = [(s, s) for s in ICO_SIZES]
    ico = encode(images[256], "ICO", sizes=sizes,
                 append_images=[images[s] for s in ICO_SIZES[:-1]])
    with Image.open(BytesIO(ico)) as embedded:
        if embedded.ico.sizes() != set(sizes):
            raise ValueError("Resoluções incorretas no ICO.")
        for size in ICO_SIZES:
            if embedded.ico.getimage((size, size)).tobytes() != images[size].tobytes():
                raise ValueError(f"Quadro ICO inválido: {size}px.")
    for size, data in pngs.items():
        with Image.open(BytesIO(data)) as png:
            if png.mode != "RGBA" or png.size != (size, size) or not png.getbbox():
                raise ValueError(f"PNG inválido: {size}px.")

    # A janela de extração do portátil reserva três colunas de 32 px.
    label = Image.new("RGBA", (96, 32))
    label.paste(images[32], (32, 0))
    outputs = {f"branding/icons/{s}.png": data for s, data in pngs.items()}
    outputs.update({
        "res/icon.png": pngs[1024],
        "res/icon.ico": ico,
        "res/tray-icon.ico": ico,
        "flutter/windows/runner/resources/app_icon.ico": ico,
        "flutter/assets/icon.ico": ico,
        "flutter/assets/icon.png": pngs[256],
        "flutter/assets/logo.png": pngs[256],
        "libs/portable/src/res/label.png": encode(label, "PNG"),
    })
    for name, data in outputs.items():
        path = ROOT / name
        path.parent.mkdir(parents=True, exist_ok=True)
        if not path.is_file() or path.read_bytes() != data:
            path.write_bytes(data)
        if path.read_bytes() != data:
            raise OSError(f"Falha na verificação de {path}")
        print(name)
    print(f"{len(outputs)} arquivos verificados.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError) as error:
        raise SystemExit(f"Erro: {error}")
