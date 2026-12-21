"""렌더한 이모지를 투명 테두리 기준으로 잘라 256×256 정사각형으로 맞춰요.

    uv run --with pillow python crop.py <렌더 폴더> <출력 폴더>
"""

import sys
from pathlib import Path

from PIL import Image

src, dst = Path(sys.argv[1]), Path(sys.argv[2])
dst.mkdir(exist_ok=True)
for f in src.glob("*.png"):
    im = Image.open(f).convert("RGBA")
    bb = im.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox()
    im = im.crop(bb)
    side = int(max(im.size) * 1.08)
    c = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    c.alpha_composite(im, ((side - im.width) // 2, (side - im.height) // 2))
    c.resize((256, 256), Image.LANCZOS).save(dst / f.name)
