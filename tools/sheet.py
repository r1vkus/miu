# Contact sheet of rendered emotions on a soft desktop-like background. usage: sheet.py out.png [names...]
import sys, glob, os
from PIL import Image, ImageDraw, ImageFont
d = os.path.join(os.path.dirname(__file__), '..', 'preview', '3d')
names = sys.argv[2:] or [os.path.basename(p)[4:-4] for p in sorted(glob.glob(os.path.join(d, 'emo_*.png')))]
ims = [(n, Image.open(os.path.join(d, f'emo_{n}.png')).convert('RGBA')) for n in names if os.path.exists(os.path.join(d, f'emo_{n}.png'))]
w, h = ims[0][1].size
cols = min(6, len(ims)); rows = (len(ims) + cols - 1) // cols
sheet = Image.new('RGBA', (cols * w, rows * (h + 18)), (58, 64, 82, 255))
for y in range(sheet.height):
    c = int(58 + 40 * y / sheet.height)
    ImageDraw.Draw(sheet).line([(0, y), (sheet.width, y)], fill=(c, c + 8, c + 26, 255))
font = ImageFont.truetype(os.path.join(os.path.dirname(__file__), '..', 'assets', 'Nunito-ExtraBold.ttf'), 13)
for i, (n, im) in enumerate(ims):
    x, y = (i % cols) * w, (i // cols) * (h + 18)
    sheet.alpha_composite(im, (x, y + 18))
    ImageDraw.Draw(sheet).text((x + 6, y + 2), n, fill=(255, 240, 225, 255), font=font)
sheet.convert('RGB').save(sys.argv[1])
print(sheet.size)
