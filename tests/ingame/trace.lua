-- Test builds only. Intercept calls once, preserving nils and all return values.
-- Never traverse the deck, force a calculation, sample RNG or edit a Card.
local M={}
local function pack(...) return {n=select("#",...),...} end
local function area(a)
  if not a then return end
  for _,k in ipairs({"hand","play","discard","deck","jokers"}) do if G[k]==a then return k end end
  return "other"
end
local function id(c)
  if type(c)=="table" and c~=G.deck and c.area~=G.deck then return MQOL.snapshot.id(c) end
end
local function card(c)
  if not id(c) then return end
  local v={object=id(c),area=area(c.area)}
  if c.facing~="back" then
    v.node,v.sort,v.border,v.returning=c.ID,c.sort_id,(c.ability or {}).brs_border,(c.ability or {}).brs_return_to_hand
  end
  for _,key in ipairs({"hand","play","discard","jokers","selected"}) do
    local list=key=="selected" and G.hand and G.hand.highlighted or (G[key] or {}).cards
    for _,other in ipairs(list or {}) do
      if rawequal(c,other) then v[key]=(v[key] or 0)+1 end
    end
  end
  return v
end
function M.hand()
  local out={}
  for i,c in ipairs(G.hand and G.hand.cards or {}) do out[i]=card(c) end
  return out
end
local function context(ctx)
  local t={area=area(ctx.cardarea),other=id(ctx.other_card)}
  for _,k in ipairs({"before","after","individual","joker_main","pre_joker","post_joker","main_scoring",
    "repetition","retrigger_joker","retrigger_joker_check","blueprint","end_of_round","initial_scoring_step"}) do
    if ctx[k] then t[k]=true end
  end
  return t
end
local function balance()
  local game=G.GAME or {}
  local params=SMODS.Scoring_Parameters or {}
  return {mult=mult,chips=hand_chips,current_mult=(params.mult or {}).current,
    current_chips=(params.chips or {}).current,cash=game.dollars,buffer=game.dollar_buffer}
end
function M.install(emit,hit,details)
  local hooks={}
  local function wrap(t,k,before,after)
    local old=t and t[k]
    if type(old)~="function" then return end
    local function wrapped(...)
      local data=before and before(...)
      local result=pack(old(...))
      if after then after(data,result[1],...) end
      return unpack(result,1,result.n)
    end
    hooks[#hooks+1]=function() if t[k]==wrapped then t[k]=old end end
    t[k]=wrapped
  end
  wrap(_G,"draw_card",function(from,to,_,_,_,c)
    emit("schedule",{from=area(from),to=area(to),card=card(c)})
  end)
  for _,op in ipairs({"emplace","remove_card","load","add_to_highlighted","remove_from_highlighted","unhighlight_all"}) do
    wrap(CardArea,op,function(a,c)
      if a==G.hand or a==G.play or a==G.discard then
        return {area=area(a),before=op~="load" and card(c) or nil,size=#(a.cards or {})}
      end
    end,function(row,res,a,c)
      if not row then return end
      row.after=op~="load" and card(c) or nil
      row.returned,row.new_size=id(res),#(a.cards or {})
      if op=="load" or op=="unhighlight_all" or (row.after and (row.after.hand or 0)>1) then row.hand=M.hand() end
      emit(op,row)
    end)
  end
  wrap(_G,"copy_card",nil,function(_,res,c,dest)
    if id(c) then emit("copy",{source=card(c),destination=id(dest),result=card(res)}) end
  end)
  for key,border in pairs(BRS.Borders or {}) do
    -- Mirrored schedules an event and returns nil. Observe actual event registration.
    local stack={}
    wrap(border,"calculate",function(_,c,ctx)
      stack[#stack+1]={c=c,scheduled=false}
    end,function(_,result,_,c,ctx)
      local item=table.remove(stack)
      if result or item.scheduled then
        hit("border."..key)
        emit("border",{key=key,card=card(c),context=context(ctx),scheduled=item.scheduled})
      end
    end)
    if key=="brs_mirrored" then
      wrap(G.E_MANAGER,"add_event",function() if #stack>0 then stack[#stack].scheduled=true end end)
    end
  end
  for _,op in ipairs({"calculate_joker","calculate_sticker","calculate_edition","calculate_enhancement","calculate_seal"}) do
    wrap(Card,op,details and balance,function(before,result,c,ctx,key)
      if not result or not id(c) or c.facing=="back" then return end
      local center=((c.config or {}).center or {}).key
      local name=op=="calculate_sticker" and (key=="brs_stake" and c.ability.brs_stake or key)
        or op=="calculate_seal" and c.seal or op=="calculate_edition" and (c.edition or {}).key or center
      hit(op.."."..tostring(name))
      if details then
        local values={}
        if type(result)=="table" then
          for k,v in pairs(result) do if type(k)=="string" and type(v)=="number" then values[k]=v end end
        end
        emit(op,{card=id(c),key=name,context=context(ctx or {}),before=before,after=balance(),
          values=values,repeat_index=c.repetition_trigger})
      end
    end)
  end
  if details then
    wrap(SMODS,"calculate_individual_effect",balance,function(before,_,effect,c,key,value,edition)
      if type(value)=="number" then
        emit("apply",{card=id(c),owner=id(effect.card),key=key,value=value,edition=not not edition,
          before=before,after=balance()})
      end
    end)
    wrap(SMODS,"calculate_context",function(ctx)
      if ctx and (ctx.before or ctx.after or ctx.initial_scoring_step or ctx.money_altered) then
        local ids={}
        for i,c in ipairs(ctx.scoring_hand or {}) do ids[i]=id(c) end
        emit("context",{context=context(ctx),scored=ids,balance=balance(),money_altered=ctx.money_altered})
      end
    end)
  end
  return function() for i=#hooks,1,-1 do hooks[i]() end end
end
return M
