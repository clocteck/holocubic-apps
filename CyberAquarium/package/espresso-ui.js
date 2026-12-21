// Aquarium Espresso place order and species names follow the upstream SET command.
const EspressoUI = (() => {
  // Sprite columns follow the picker order. Saved IDs 14 and 15 stay reserved.
  const fishIds=[1,2,3,4,5,6,7,8,9,10,11,12,13,16];
  const slotCount=6;
  const el=id=>document.getElementById(id);
  const fieldNames=["reef_bg","reef_density","reef_light","reef_air"];
  const slotButtons=[],choiceButtons=[];
  let activeSlot=1;
  function node(tag,cls,text){
    const n=document.createElement(tag);
    if(cls)n.className=cls;
    if(text!==undefined)n.textContent=text;
    return n;
  }
  function addField(id){
    const input=node("input");input.type="hidden";input.id=id;
    fieldNames.push(id);el("slots").append(input);
  }
  for(let i=0;i<slotCount;i++){
    addField("reef_count"+(i+1));
    if(i>0)addField("reef_slot"+i);
    const tab=node("button","slot");
    const group=node("strong","",tr("slot"+i)),detail=node("small");
    tab.type="button";tab.append(group,detail);
    tab.addEventListener("click",()=>{activeSlot=i;refreshPicker()});
    el("slots").append(tab);slotButtons.push({tab,detail});
  }
  [0,...fishIds,14,15].forEach(id=>{
    const button=node("button","choice"),icon=node("span","portrait");
    button.type="button";icon.setAttribute("aria-hidden","true");
    const column=fishIds.indexOf(id);
    if(column>=0){
      icon.className+=" fish";
      icon.style.backgroundSize=(fishIds.length*100)+"% 100%";
      icon.style.backgroundPositionX=(column*100/(fishIds.length-1))+"%";
    }else{
      if(id===14)icon.className+=" custom";
      icon.textContent=id===0?"⤨":id===14?"▧":"—";
    }
    button.append(icon,node("span","",tr("fish"+id)));
    button.addEventListener("click",()=>chooseField("reef_slot"+activeSlot,id));
    el("choices").append(button);choiceButtons[id]=button;
  });
  function speciesAt(i){return i===0?1:Number(el("reef_slot"+i).value)}
  function countAt(i){return Number(el("reef_count"+(i+1)).value)}
  function adjustCount(delta){
    const value=countAt(activeSlot)+delta;
    if(speciesAt(activeSlot)!==15 && value>=0 && value<=4)chooseField("reef_count"+(activeSlot+1),value);
  }
  el("reefLess").addEventListener("click",()=>adjustCount(-1));
  el("reefMore").addEventListener("click",()=>adjustCount(1));
  function translate(){
    slotButtons.forEach(({tab},i)=>tab.firstElementChild.textContent=tr("slot"+i));
    choiceButtons.forEach((button,id)=>button.children[1].textContent=tr("fish"+id));
  }
  function refreshPicker(){
    let total=0;
    slotButtons.forEach(({tab,detail},i)=>{
      const species=speciesAt(i),count=species===15?0:countAt(i);
      total+=count;
      detail.textContent=(i===0?tr("fixed"):tr("fish"+species))+" · "+tr("fishUnit",count);
      tab.setAttribute("aria-pressed",String(i===activeSlot));
    });
    el("fixedSchool").textContent=tr("total",total);
    const selected=speciesAt(activeSlot),count=selected===15?0:countAt(activeSlot);
    el("pickerLabel").textContent=tr("slot"+activeSlot);
    el("reefQuantity").textContent=count+" / 4";
    el("reefLess").disabled=count<=0;
    el("reefMore").disabled=selected===15 || count>=4;
    el("reefLess").setAttribute("aria-label",tr("minus",tr("slot"+activeSlot)));
    el("reefMore").setAttribute("aria-label",tr("plus",tr("slot"+activeSlot)));
    el("choices").hidden=activeSlot===0;
    choiceButtons.forEach((b,i)=>b.setAttribute("aria-pressed",String(i===selected)));
  }

  function mode(images){
    const style=el("style").value,real=style==="2",chibi=style==="3";
    document.body.classList.toggle("realistic",real);
    document.body.classList.toggle("chibi",chibi);
    const bg=Number(el("reef_bg").value)||images.random_bg||5,thumb=el("sceneThumb");
    thumb.hidden=!real || bg===8;
    if(!thumb.hidden){
      thumb.style.backgroundImage='url("scenes.png")';
      thumb.style.backgroundPosition=((bg-2)*100/5)+"% center";
    }
    el("espresso").hidden=!real;el("reefGroups").hidden=!real;
    for(const name of ["small","big","garden","scene"]) el(name).hidden=real || chibi;
    for(const name of ["chibiSmall","chibiBig","chibiGarden"]) el(name).hidden=!chibi;
    if(real)refreshPicker();
  }
  function setOptions(s){
    const hasFish=!!s.fish_image || !!el("fishFile").files.length;
    const hasBg=!!s.bg_image || !!el("bgFile").files.length;
    el("reef_bg").querySelector('[value="8"]').disabled=!hasBg;
    choiceButtons[14].disabled=!hasFish;
    choiceButtons[14].title=hasFish?"":tr("needFish");
    const thumb=choiceButtons[14].firstElementChild;
    if(s.fish_image){
      const path=assetDir+"/user"+s.fish_image+"r0.bmp";
      thumb.style.backgroundImage='url("/api/system/fs/file?path='+encodeURIComponent(path)+'")';
      thumb.textContent="";
    }else{
      thumb.style.backgroundImage="";thumb.textContent="▧";
    }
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
    try {await new Promise((ok,fail)=>{img.onload=ok;img.onerror=()=>fail(badImage("decode"));img.src=url});return img}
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
      if(!r.ok) throw Object.assign(new Error("saveImage"),{uploadFailed:true});
    };
    if(!fish){await send("userbg"+id,fitBackdrop(base));return}
    const rgba=ctx.getImageData(0,0,w,h).data;
    if(!rgba.some((n,i)=>i%4===3 && n>=100)) throw badImage("transparent");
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
  return {fieldNames,translate,mode,setOptions,importImage,generation};

})();
