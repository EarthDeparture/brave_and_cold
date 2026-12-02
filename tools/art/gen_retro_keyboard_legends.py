from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
from retro_keyboard_spec import keys
ROOT=Path(__file__).resolve().parents[2];OUT=ROOT/'brave-and-cold/assets/furniture/retro_pc'
im=Image.new('RGB',(1024,512),(213,213,194));d=ImageDraw.Draw(im)
for i,(label,*_) in enumerate(keys()):
    x=(i%16)*64;y=(i//16)*64
    font=ImageFont.truetype('C:/Windows/Fonts/arial.ttf',12 if len(label)>3 else 20)
    d.text((x+7,y+8),label,fill=(53,58,54),font=font)
im.save(OUT/'key_legends.png')
badge=Image.new('RGB',(256,64),(192,195,176));draw=ImageDraw.Draw(badge);font=ImageFont.truetype('C:/Windows/Fonts/arial.ttf',30)
draw.text((18,12),'Microsoft',font=font,fill=(32,63,76));badge.save(OUT/'keyboard_badge.png')
print('RETRO_KEY_LEGENDS',len(keys()))
