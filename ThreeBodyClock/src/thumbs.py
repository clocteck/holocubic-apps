from preview import frame,g,Image
keys=['space11','space34','space43','eight','lagrange','euler','butterfly','yin']
strip=Image.new('RGB',(160,120*8))
for j,key in enumerate(keys):
    g.mode(key.encode())
    img=frame(.75,clock=False)
    strip.paste(img.resize((160,120),Image.Resampling.LANCZOS),(0,j*120))
strip.quantize(colors=192).save('package/orbits.png',optimize=True)
