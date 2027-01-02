import base64
from preview import frame,Image,Path
icon=Image.new('RGB',(320,320),(0,0,0))
icon.paste(frame(0,clock=False),(0,40))
icon.resize((96,96),Image.Resampling.LANCZOS).save('package/main.png',optimize=True)
data=base64.b64encode(Path('package/main.png').read_bytes()).decode()
template=Path('src/info.template.html').read_text(encoding='utf-8')
Path('package/info.html').write_text(template.replace('{ICON}',data),encoding='utf-8')
