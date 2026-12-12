local Tank = {props={{100,195}, {237,191}, {44,190}, {166,193}}, plants={{x=36, y=141, name="back_l", opacity=143, rear=true, unlock=4}, {x=278, y=138, name="back_r", opacity=151, rear=true, unlock=5}, {x=85, y=162, name="inner_l", opacity=131, rear=true, unlock=6}, {x=222, y=153, name="inner_r", opacity=142, rear=true, unlock=7}, {x=23, y=171, name="ml", opacity=192, rear=true, unlock=1}, {x=135, y=177, name="mc", opacity=146, rear=true, unlock=3}, {x=263, y=173, name="mr", opacity=186, rear=true, unlock=2}, {x=0, y=191, name="l", opacity=255, rear=false, unlock=0}, {x=300, y=209, name="r", opacity=255, rear=false, unlock=0}}}

local nursery = {{70,102,-1},{160,83,1},{250,102,1},{113,153,-1},{207,153,1}}

function Tank.hatch_anchor(count,index)
  if count==5 then
    return table.unpack(nursery[index])
  elseif count==2 then
    if index==1 then return 95,116,-1 end
    return 225,116,1
  end
  return 160,116,1
end

return Tank
