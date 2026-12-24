import os
from PIL import Image

ICON = "assets/icon.png"
RES = "android/app/src/main/res"
SIZES = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}

if os.path.exists(ICON) and os.path.exists(RES):
    img = Image.open(ICON).convert("RGBA")
    for folder, sz in SIZES.items():
        d = os.path.join(RES, folder)
        os.makedirs(d, exist_ok=True)
        img.resize((sz, sz), Image.LANCZOS).save(os.path.join(d, "ic_launcher.png"), "PNG")
    print("Android launcher icons updated successfully.")
else:
    print("Icon or android res folder not found; skipping icon update.")
