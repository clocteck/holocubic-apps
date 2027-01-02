"""Render a short README animation from the Lua solver using a virtual tilt."""
import math
from preview import frame, g, Image

frames = []
for name in ('space11', 'eight', 'yin'):
    g.mode(name.encode())
    for i in range(40):
        phase = i * math.pi / 20
        image = frame(0.10, .46*math.sin(phase), .23*math.cos(phase))
        frames.append(image)
# Share the palette to keep the background stable from frame to frame.
samples=Image.new('RGB',(320,240*12))
for i,image in enumerate(frames[::10]):
    samples.paste(image,(0,240*i))
palette=samples.quantize(colors=128)
frames=[img.quantize(palette=palette,dither=Image.Dither.NONE) for img in frames]
frames[0].save('preview.gif', save_all=True, append_images=frames[1:], duration=100,
               loop=0, optimize=True, disposal=1)
