"""Converte i woff2 del pacchetto di design in TTF per Flutter."""
from pathlib import Path
from fontTools.ttLib import TTFont

src = Path('/workspace/hermes/design/tripscout/scripts/fonts')
dst = Path('/workspace/hermes/progetti/tripscout-app/assets/fonts')
dst.mkdir(parents=True, exist_ok=True)
for name, out in [('inter-latin.woff2', 'InterVariable.ttf'), ('fraunces-latin.woff2', 'Fraunces.ttf')]:
    font = TTFont(str(src / name))
    font.flavor = None
    font.save(str(dst / out))
    print(out, (dst / out).stat().st_size)
