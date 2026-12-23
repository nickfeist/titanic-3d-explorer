"""Seeded 2K linear material data. Pack four roughness fields into one fetch."""
from pathlib import Path
import bpy
import numpy as np

SIZE = 2048
rng = np.random.default_rng(1912)
x, y = np.meshgrid(np.arange(SIZE), np.arange(SIZE))


def grain(width, height):
    """Periodic interpolated noise with independent horizontal/vertical pitch."""
    a = rng.standard_normal((height, width))
    u, v = x*width/SIZE, y*height/SIZE
    i, j = u.astype(int), v.astype(int)
    u, v = u-i, v-j
    row = a[j,i]*(1-u) + a[j,(i+1)%width]*u
    nxt = a[(j+1)%height,i]*(1-u) + a[(j+1)%height,(i+1)%width]*u
    return row*(1-v) + nxt*v


def save(name, channels):
    image = bpy.data.images.new(name, width=SIZE, height=SIZE, alpha=True)
    image.colorspace_settings.name = 'Non-Color'
    image.alpha_mode = 'CHANNEL_PACKED'
    image.pixels.foreach_set(np.clip(np.stack(channels, axis=-1),0,1).astype(np.float32).ravel())
    image.filepath_raw = str(Path(__file__).resolve().parents[2]/'assets/textures'/(name+'.png'))
    image.file_format = 'PNG'
    image.save()


fine = grain(512,512)
broad = grain(12,12)
scratches = np.zeros_like(fine)
for i in range(1050):
    a,b = rng.integers(0,SIZE,2)
    slope = rng.normal(0,.19)
    t = np.arange(rng.integers(10,106))
    scratches[(b+t*slope).astype(int)%SIZE,(a+t)%SIZE] = .13*np.sin(np.pi*t/len(t))
brass = .28 + .021*broad + .015*grain(19,1024) + scratches
enamel = .39 + .022*fine + .017*broad
glass = .095 + .013*grain(39,22) + scratches*.16
varnish = .36 + .034*grain(25,512) + .017*broad
save('finish_roughness', (brass,enamel,glass,varnish))

# Alternating warp and weft, with an irregular twist to the individual yarn.
u = x*np.pi/8 + grain(256,16)*.13
v = y*np.pi/8 + grain(16,256)*.13
weave = (np.sin(u)*np.sin(v) + .35*(np.cos(2*u)+np.cos(2*v)) + .09*fine)
du, dv = [(np.roll(weave,1,a)-np.roll(weave,-1,a))*.19 for a in (1,0)]
save('linen_normal', (.5+du,.5+dv,.5+np.sqrt(.25-du*du-dv*dv),np.ones_like(du)))
