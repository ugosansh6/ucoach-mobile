"""Generate compact editorial derivatives; leave original assets and Dashboard hero unchanged.
Run from the repository root with Pillow installed:
  python scripts/prepare_editorial_photos.py
"""
from pathlib import Path
import hashlib
import io
import re
import unicodedata
from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets/editorial-photos"
CATALOG = ROOT / "src/utils/editorialPhotos.js"
# Relative source path, maximum long-side pixels, maximum bytes.
SPECS = [
    ("branding/fond banc home routine.jpg", 960, 150_000),
    ("branding/mobilité home.jpg", 960, 150_000),
    ("branding/mobilté home.jpg", 960, 150_000),
    ("branding/fond blanc home routine.jpg", 960, 150_000),
    ("branding/homme fond blanc routine.jpg", 960, 150_000),
    ("branding/fond noir routine.jpg", 960, 150_000),
    ("branding/sushil-ghimire-DC5akQJyH4I-unsplash.jpg", 960, 150_000),
    ("branding/greg-rosenke-0zkJ1EsH9dY-unsplash.jpg", 800, 100_000),
    ("composer-environments/pexels-mart-production-8033019.jpg", 800, 100_000),
    ("branding/halteres fond blanc.jpeg", 800, 100_000),
    ("branding/dumbell 2 fonds.jpg", 800, 100_000),
    ("branding/ambitious-studio-rick-barrett-t9bG_FOXqMA-unsplash.jpg", 800, 100_000),
    ("branding/pedro-araujo-PDjYClxmnyk-unsplash.jpg", 800, 100_000),
    ("branding/plan seance entrainement.jpg", 800, 100_000),
    ("branding/paln entraintement modele.jpg", 800, 100_000),
    ("composer-environments/abdo.jpg", 800, 90_000),
    ("branding/edgar-chaparro-sHfo3WOgGTU-unsplash.jpg", 800, 100_000),
    ("branding/taylor-blackler-W_KdbFyuYX8-unsplash.jpg", 800, 100_000),
    ("branding/Triomphe après l’entraînement au gymnase.png", 1200, 250_000),
    ("branding/Triomphe au cœur du CrossFit.png", 1200, 250_000),
    ("branding/reussite.jpg", 1200, 250_000),
    ("branding/reussite outdoor.jpg", 1200, 250_000),
]
def output_name(source):
    name = unicodedata.normalize("NFKD", Path(source).stem).encode("ascii", "ignore").decode()
    slug = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")
    return f"{slug}-{hashlib.sha256(source.encode()).hexdigest()[:8]}.webp"

def encode(image, limit):
    # Preserve the original ratio and subject: final crop is handled by each existing card.
    while True:
        for quality in (84, 78, 72, 66, 60, 54):
            stream = io.BytesIO()
            image.save(stream, format="WEBP", quality=quality, method=6)
            data = stream.getvalue()
            if len(data) <= limit:
                return data, image.size
        if max(image.size) <= 320:
            raise RuntimeError("Cannot reach target weight")
        size = tuple(max(1, round(d * .85)) for d in image.size)
        image = image.resize(size, Image.Resampling.LANCZOS)

def main():
    OUT.mkdir(parents=True, exist_ok=True)
    text = CATALOG.read_text(encoding="utf-8")
    for source, long_side, limit in SPECS:
        target = output_name(source)
        before = "../../assets/" + source
        after = "../../assets/editorial-photos/" + target
        if before not in text and after not in text:
            raise RuntimeError(f"Unmapped audited source: {source}")
        with Image.open(ROOT / "assets" / source) as original:
            image = ImageOps.exif_transpose(original).convert("RGB")
            image.thumbnail((long_side, long_side), Image.Resampling.LANCZOS)
            data, dimensions = encode(image, limit)
        (OUT / target).write_bytes(data)
        text = text.replace(before, after)
        print(f"{target}: {dimensions[0]}x{dimensions[1]}, {len(data)} bytes")
    # Write references only after all assets were generated successfully.
    CATALOG.write_text(text, encoding="utf-8")

if __name__ == "__main__":
    main()
