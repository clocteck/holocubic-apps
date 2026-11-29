// Aquarium Espresso place order and species names follow the upstream SET command.
const EspressoUI = (() => {
  const names=["随机","霓虹灯鱼","孔雀鱼","黑裙鱼","鼠鱼","大和沼虾","银燕子鱼","玻璃猫鱼","帆鳍摩利","潜水艇鱼","月光鱼","条纹鳉","小丑鳅","拉氏鳉","自定义鱼图","空位"];
  const slots=["同游鱼群","主鱼群","伴游鱼群","中层鱼群","底层鱼群"];
  const numbers=[[2,1,1,1,1,1],[4,2,2,1,2,1],[10,5,5,3,3,2]];
  const el=id=>document.getElementById(id);
  const fieldNames=["reef_bg","reef_density","reef_light","reef_air"];
  for(let i=1;i<=5;i++){
    const id="reef_slot"+i,row=document.createElement("div"),label=document.createElement("label"),select=document.createElement("select");
    row.className="row";label.htmlFor=id;label.id=id+"_name";select.id=id;
    names.forEach((name,n)=>select.add(new Option(name,String(n))));
    row.append(label,select);el("reefGroups").append(row);fieldNames.push(id);
  }
  function mode(images){
    const real=el("style").value==="2";
    document.body.classList.toggle("realistic",real);
    const bg=Number(el("reef_bg").value)||images.random_bg||5,thumb=el("sceneThumb");
    thumb.hidden=!real || bg===8;
    if(!thumb.hidden){
      thumb.style.backgroundImage='url("scenes.png")';
      thumb.style.backgroundPosition=((bg-2)*100/5)+"% center";
    }
    el("espresso").hidden=!real;el("reefGroups").hidden=!real;
    for(const name of ["small","big","scene"]) el(name).hidden=real;
    const counts=numbers[Number(el("reef_density").value)-1] || numbers[1];
    el("fixedSchool").textContent="固定霓虹灯鱼群 · "+counts[0]+" 条";
    slots.forEach((name,i)=>el("reef_slot"+(i+1)+"_name").textContent=name+" · "+counts[i+1]+" 只");
  }
  function setOptions(s){
    const hasFish=!!s.fish_image || !!el("fishFile").files.length;
    const hasBg=!!s.bg_image || !!el("bgFile").files.length;
    el("reef_bg").querySelector('[value="8"]').disabled=!hasBg;
    for(let i=1;i<=5;i++)el("reef_slot"+i).options[14].disabled=!hasFish;
  }
  function canvas(w,h){const c=document.createElement("canvas");c.width=w;c.height=h;return c}
  // Make room by framing the complete photograph. Never threshold plant pixels.
  function fitBackdrop(source){
    const w=320,h=240,data=source.getContext("2d").getImageData(0,0,w,h).data;
    let occupied=0;
    for(let i=0;i<data.length;i+=4)if(data[i]>=8 || data[i+1]>=4 || data[i+2]>=8)occupied++;
    const scale=Math.min(1,Math.sqrt(0.33*w*h/Math.max(1,occupied)));
    if(scale===1)return source;
    const framed=canvas(w,h),g=framed.getContext("2d");
    const sw=Math.floor(w*scale),sh=Math.floor(h*scale);
    g.fillStyle="black";g.fillRect(0,0,w,h);
    g.drawImage(source,Math.floor((w-sw)/2),h-sh,sw,sh);
    return framed;
  }

  function bmp(c,background){
    const {width:w,height:h}=c, data=c.getContext("2d").getImageData(0,0,w,h).data;
    const stride=(w*2+3)&~3,bytes=new Uint8Array(66+stride*h),v=new DataView(bytes.buffer);
    bytes[0]=66;bytes[1]=77;
    for(const [k,n] of [[2,bytes.length],[10,66],[14,40],[18,w],[22,h],[30,3],[34,stride*h],[54,0xf800],[58,0x07e0],[62,31]])v.setUint32(k,n,true);
    v.setUint16(26,1,true);v.setUint16(28,16,true);
    for(let y=0;y<h;y++)for(let x=0;x<w;x++){
      const i=(y*w+x)*4, alpha=background?1:data[i+3]/255;
      const color=((Math.round(data[i]*alpha)>>3)<<11)|((Math.round(data[i+1]*alpha)>>2)<<5)|(Math.round(data[i+2]*alpha)>>3);
      v.setUint16(66+(h-1-y)*stride+x*2,background?color:(data[i+3]<50?0:(color||0x20)),true);
    }
    return bytes;
  }
  function badImage(msg){return Object.assign(new Error(msg),{badImage:true})}
  async function decode(file){
    const url=URL.createObjectURL(file),img=new Image();
    try {await new Promise((ok,fail)=>{img.onload=ok;img.onerror=()=>fail(badImage("图片解码失败，请重新选择"));img.src=url});return img}
    finally{URL.revokeObjectURL(url)}
  }
  async function importImage(file,fish,folder,id){
    const img=await decode(file), w=fish?48:320,h=fish?28:240;
    const sc=fish?Math.min((w-2)/img.width,(h-5)/img.height):Math.min(w/img.width,h/img.height);
    const sw=Math.max(1,Math.round(img.width*sc)),sh=Math.max(1,Math.round(img.height*sc));
    const base=canvas(w,h),ctx=base.getContext("2d");
    ctx.drawImage(img,(w-sw)/2,(h-sh)/2,sw,sh);
    const send=async(name,c)=>{
      const r=await fetch("/api/system/fs/upload?path="+encodeURIComponent(folder+"/"+name+".bmp"),{method:"PUT",headers:{"Content-Type":"application/octet-stream"},body:bmp(c,!fish)});
      if(!r.ok) throw Error("图片保存失败，请检查 SD 卡");
    };
    if(!fish){await send("userbg"+id,fitBackdrop(base));return}
    const rgba=ctx.getImageData(0,0,w,h).data;
    if(!rgba.some((n,i)=>i%4===3 && n>=100)) throw badImage("鱼图是全透明的，请重新选择");
    for(const side of ["l","r"])for(let pose=0;pose<10;pose++){
      const c=canvas(w,h),g=c.getContext("2d");
      if(side==="l"){g.translate(w,0);g.scale(-1,1)}
      if(pose>=8){
        const width=Math.round(w*(pose===8?0.62:0.28));g.drawImage(base,(w-width)/2,0,width,h);
      }else for(let x=0;x<w;x++){
        const u=x/(w-1),offset=2.6*Math.pow(1-u,1.8)*Math.sin(2*Math.PI*pose/8-1.25*u);
        g.drawImage(base,x,0,1,h,x,offset,1,h);
      }
      await send("user"+id+side+pose,c);
    }
  }
  function generation(){const n=new Uint32Array(1);crypto.getRandomValues(n);return 1+(n[0]%16777215)}
  return {fieldNames,mode,setOptions,importImage,generation};

})();
