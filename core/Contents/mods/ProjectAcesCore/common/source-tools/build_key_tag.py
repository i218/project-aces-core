"""Build the small overhead badge from our own inventory art, not vanilla art."""
from pathlib import Path
from PIL import Image

mod = Path(__file__).resolve().parents[2]
source = mod / '42/media/textures/Item_VSCAircraftAccessCard.png'
target = mod / '42/media/ui/VSCAircraftKeyTag.png'
# Installed B42 UI2.pack: CarKey cropped texture is 28x26 (original canvas 32x32).
# TextDrawObject measures getWidth/getHeight, not the original canvas dimensions.
size = (28, 26)
image = Image.open(source).convert('RGBA')
image = image.crop(image.getbbox())
image.thumbnail(size, Image.Resampling.LANCZOS)
badge = Image.new('RGBA', size)
badge.alpha_composite(image, ((size[0]-image.width)//2, (size[1]-image.height)//2))
target.parent.mkdir(parents=True, exist_ok=True)
badge.save(target)
print('Built aircraft overhead keycard badge:', size)
