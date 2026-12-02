"""Original restrained painterly wood and steel; seedable, no external sources."""
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter, ImageDraw
OUT=Path(__file__).resolve().parents[2]/'brave-and-cold/assets/furniture/utility_table'
SEED=20261129
OUT.mkdir(parents=True,exist_ok=True)
rng=np.random.default_rng(SEED)
noise=np.asarray(Image.fromarray(rng.integers(0,256,(48,96),dtype=np.uint8)).resize((512,256),Image.Resampling.BICUBIC).filter(ImageFilter.GaussianBlur(1.0)),dtype=float)/255
x,y=np.meshgrid(np.arange(512),np.arange(256))
grain=np.sin(y*.45+noise*4+np.sin(x*.012)*.6)*2.6+(noise-.5)*14
rgb=np.zeros((256,512,3));rgb[:]=[145,101,67];rgb+=grain[:,:,None]
# Small softened wear along the existing top edge, with restrained cup rings.
edge=np.minimum.reduce([x,511-x,y*1.5,(255-y)*1.5]);wear=np.maximum(0,1-edge/5)
rgb+=wear[:,:,None]*np.array([15,13,10])
img=Image.fromarray(np.uint8(np.clip(rgb,0,255)));overlay=Image.new('RGBA',img.size);draw=ImageDraw.Draw(overlay)
draw.ellipse((340,78,380,112),outline=(55,35,21,23),width=2)
overlay=overlay.filter(ImageFilter.GaussianBlur(.7));img=Image.alpha_composite(img.convert('RGBA'),overlay).convert('RGB');img.save(OUT/'table_wood.png')
n=np.asarray(Image.fromarray(rng.integers(0,256,(32,32),dtype=np.uint8)).resize((256,256),Image.Resampling.BICUBIC).filter(ImageFilter.GaussianBlur(1)),dtype=float)/255
paint=np.zeros((256,256,3));paint[:]=[98,110,86];paint+=(n[:,:,None]-.5)*12
paint[n>.91]=[108,99,77]
Image.fromarray(np.uint8(np.clip(paint,0,255))).save(OUT/'table_steel.png')
print('UTILITY_TABLE_TEXTURES original 512x256 wood, 256x256 steel')
