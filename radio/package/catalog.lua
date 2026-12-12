-- Old installations saved the complete station list on the first edit.
-- Replace only unchanged factory entries. Keep edits and their IDs in order.
local legacy={339,270,4518,4944,1254,1103,1303,1498,4906,332,274,273,267,1260,4938,1665,336,4522,266,276}
return function(catalog,defaults)
  if not catalog then return defaults end
  if catalog.catalog_version then return catalog.stations end
  local list,ids,urls,replaced={},{},{},{}
  local next_id=0
  for _,s in ipairs(defaults) do next_id=math.max(next_id,s.id) end
  for _,s in ipairs(catalog.stations) do
    local channel=legacy[s.id]
    if not channel or s.group=='custom' or s.url~='https://lhttp.qtfm.cn/live/'..channel..'/64k.mp3' then
      list[#list+1]=s
      ids[s.id]=true
      urls[s.url]=true
      next_id=math.max(next_id,s.id)
    else
      replaced[s.id]=true
    end
  end
  for _,s in ipairs(defaults) do
    if #list==2000 then break end
    if not urls[s.url] and (not legacy[s.id] or replaced[s.id]) then
      if ids[s.id] then next_id=next_id+1;s.id=next_id end
      list[#list+1]=s
    end
  end
  return list
end
