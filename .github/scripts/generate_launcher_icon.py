from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import math

SIZE = 512
OUT = Path("assets/launcher_icon.png")
OUT.parent.mkdir(parents=True, exist_ok=True)

# Deep blue radial background.
im = Image.new("RGB", (SIZE, SIZE), "#07152f")
px = im.load()
for y in range(SIZE):
    for x in range(SIZE):
        d = math.sqrt((x - 250) ** 2 + (y - 210) ** 2) / 370
        glow = max(0.0, 1.0 - d)
        px[x, y] = (
            int(5 + 5 * glow),
            int(15 + 42 * glow),
            int(38 + 100 * glow),
        )

draw = ImageDraw.Draw(im, "RGBA")
# Soft cyan orbital accents.
draw.ellipse((26, 42, 486, 470), outline=(26, 183, 255, 115), width=5)
draw.ellipse((48, 62, 464, 450), outline=(35, 115, 255, 65), width=3)

# Calculator body and subtle shadow.
shadow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
sd = ImageDraw.Draw(shadow)
sd.rounded_rectangle((104, 45, 416, 474), radius=42, fill=(0, 0, 0, 150))
shadow = shadow.filter(ImageFilter.GaussianBlur(18))
im = Image.alpha_composite(im.convert("RGBA"), shadow)
draw = ImageDraw.Draw(im, "RGBA")
draw.rounded_rectangle((96, 34, 408, 462), radius=42,
                       fill=(17, 27, 52, 255), outline=(174, 218, 255, 230), width=7)
draw.rounded_rectangle((107, 45, 397, 451), radius=34,
                       outline=(63, 154, 255, 180), width=3)

# Display.
draw.rounded_rectangle((125, 68, 379, 151), radius=17,
                       fill=(0, 103, 210, 255), outline=(85, 226, 255, 255), width=4)
try:
    font_display = ImageFont.truetype("DejaVuSans-Bold.ttf", 43)
    font_key = ImageFont.truetype("DejaVuSans-Bold.ttf", 25)
except OSError:
    font_display = ImageFont.load_default()
    font_key = ImageFont.load_default()
draw.text((252, 109), "√x", font=font_display, fill=(236, 252, 255, 255), anchor="mm")

# Function and numeric keys.
labels = [
    ["sin", "cos", "tan", "π"],
    ["7", "8", "9", "÷"],
    ["4", "5", "6", "×"],
    ["1", "2", "3", "−"],
    ["0", ".", "=", "+"],
]
x0, y0, kw, kh, gx, gy = 125, 174, 56, 48, 7, 7
for r, row in enumerate(labels):
    for c, label in enumerate(row):
        x = x0 + c * (kw + gx)
        y = y0 + r * (kh + gy)
        accent = (c == 3 or label == "=")
        fill = (18, 116, 225, 255) if accent else (48, 63, 91, 255)
        outline = (100, 214, 255, 255) if accent else (132, 166, 211, 210)
        draw.rounded_rectangle((x, y, x + kw, y + kh), radius=10,
                               fill=fill, outline=outline, width=2)
        draw.text((x + kw / 2, y + kh / 2), label, font=font_key,
                  fill=(255, 255, 255, 255), anchor="mm")

# Keep the corners clean and app-store ready.
im.convert("RGB").save(OUT, format="PNG", optimize=True)
print(f"Generated {OUT}")
