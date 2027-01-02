"""Desktop rendering harness for the device Lua code and original RGB565 assets."""
from pathlib import Path
import os
import numpy as np
from PIL import Image,ImageDraw,ImageChops
from lupa.lua53 import LuaRuntime
import sys
os.chdir(Path(__file__).resolve().parent.parent)
lua=LuaRuntime(encoding=None)
g=lua.globals()
images,coords,zoom,alpha={},{},{},{}
def canvas(root,w,h,fmt):
    n=len(images)+1
    images[n]=Image.new('RGB',(w,h))
    return n
def pos(id,x,y):
    coords[id]=(x,y)
def blit(id,x,y,w,h,data,opt):
    assert x>=0 and y>=0 and x+w<=images[id].width and y+h<=images[id].height
    v=np.frombuffer(data,dtype='<u2').reshape(h,w)
    a=np.stack([(v>>11)*255//31,((v>>5)&63)*255//63,(v&31)*255//31],axis=-1)
    images[id].paste(Image.fromarray(a.astype('uint8')),(x,y))
def draw(id,pts,n,sty):
    c=sty[b'color']
    pen=(c>>16,(c>>8)&255,c&255,sty[b'opa'])
    ImageDraw.Draw(images[id],'RGBA').line([pts[i] for i in range(1,2*n+1)],pen,width=sty[b'width'],joint='curve')
def noop(*a):pass
g.lv_canvas_create=canvas;g.lv_obj_set_pos=pos;g.lv_canvas_draw_line=draw
g.lv_canvas_frame_begin=noop;g.lv_canvas_frame_end=noop;g.lv_canvas_blit_rgb565=blit
g.lv_canvas_fill_bg=lambda i,*a: images[i].paste(0,(0,0,*images[i].size))
g.lv_obj_set_style_transform_pivot_x=noop;g.lv_obj_set_style_transform_pivot_y=noop
g.lv_obj_set_style_transform_zoom=lambda i,v,_:zoom.update({i:v/256})
g.lv_obj_set_style_img_opa=lambda i,v,_:alpha.update({i:v/255})
g.lv_obj_set_style_blend_mode=noop;g.LV_BLEND_MODE_ADDITIVE=1
g.file=lua.table_from({b'getcontents':lambda f:Path(f.decode()).read_bytes()})
lua.execute(b"""R=dofile('package/render.lua'); O=dofile('package/orbit.lua'); function mode(key) sim=O.new('package',key) end; mode('space11')
render=R.new('package',1); R.time(render,'20:38','2027.01.01','')
function frame(t,x,y)
    local pose={x=x,y=y,spin=-x*.09}
    R.frame(render,O.update(sim,t,32,pose),8,pose)
end""")
def frame(dt,x=0,y=0,clock=True):
    g.frame(dt,x,y)
    img=Image.new('RGB',(320,240))
    for i,a in images.items():
        if i==1:img.paste(a,coords[i])
        elif i==g.render[b'clock']:
            if clock:
                mask=Image.fromarray(np.where(np.any(np.asarray(a),axis=2),round(alpha[i]*255),0).astype('uint8'))
                img.paste(a,coords[i],mask)
        else:
            add=Image.new('RGB',img.size)
            w=round(a.width*zoom[i])
            sprite=a.resize((w,w),Image.Resampling.BILINEAR).point(lambda v:v*alpha[i])
            add.paste(sprite,tuple(t+(a.width-w)//2 for t in coords[i]))
            img=ImageChops.add(img,add)
    return img
if __name__=='__main__':
    keys=['space11','space34','space43','eight','lagrange','euler','butterfly','yin']
    sheet=Image.new('RGB',(960,240))
    for i,key in enumerate(keys):
        g.mode(key.encode())
        for j in range(3):
            sheet.paste(frame(0 if j==0 else 3.6,[-.4,0,.48][j],[-.22,0,.25][j]),(320*j,0))
        strip=sheet.crop((0,0,960,240))
        if i==0: proof=Image.new('RGB',(960,8*240))
        proof.paste(strip,(0,i*240))
    proof.save('poses.png')
    g.mode(b'space11')
    frame(0).resize((960,720),Image.Resampling.LANCZOS).save('preview.png')
    if 'video' in sys.argv:
        import imageio_ffmpeg as ff
        stream=ff.write_frames('ThreeBodyClock.mp4',(960,720),fps=30,quality=9,macro_block_size=1,output_params=['-movflags','+faststart'])
        stream.send(None)
        for n in range(32*30):
            if n%120==0:g.mode(keys[n//120].encode())
            t=n%120*2*np.pi/120
            stream.send(frame(1/30,.55*np.sin(t),.28*np.cos(t)).resize((960,720),Image.Resampling.LANCZOS).tobytes())
        stream.close()
