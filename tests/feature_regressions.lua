local GT=TaliaaGankTracker
local F=VoidMarkForever
local warnings, sounds, chats, addonMessages, bnMessages, timers={}, {}, {}, {}, {}, {}
local oldNotice,oldSound,oldChat=RaidNotice_AddMessage,PlaySound,DEFAULT_CHAT_FRAME.AddMessage
local oldSend,oldAfter=C_ChatInfo.SendAddonMessage,C_Timer.After
RaidNotice_AddMessage=function(_,text) warnings[#warnings+1]=text end
PlaySound=function(id,channel) sounds[#sounds+1]={id=id,channel=channel} end
DEFAULT_CHAT_FRAME.AddMessage=function(_,text) chats[#chats+1]=text end
C_ChatInfo.SendAddonMessage=function(prefix,payload,channel)
    addonMessages[#addonMessages+1]={prefix=prefix,payload=payload,channel=channel}
end
BNSendGameData=function(id,prefix,payload)
    bnMessages[#bnMessages+1]={id=id,prefix=prefix,payload=payload}
end
C_Timer.After=function(delay,fn) timers[#timers+1]={delay=delay,fn=fn} end
local function eq(a,b,label) assert(a==b,label..": "..tostring(a).." ~= "..tostring(b)) end
local function packet(fields) return table.concat(fields,"\031") end

-- Distract is removed: neither native casts nor readable CLEU may alert,
-- even when an existing SavedVariables setting was enabled.
VoidMarkDB.VoidMarkDistractAlert=true
assert(GT.ShowDistractAlert==nil and GT.ObserveDistractCast==nil)
CLEU=nil
Emit("UNIT_SPELLCAST_SUCCEEDED","target","cast",1725)
COMBATLOG_OBJECT_REACTION_HOSTILE=0x40
CLEU={NOW,"SPELL_CAST_SUCCESS",false,"Player-1-rogue","Sneaky-Two",0x40,0,"","",0,0,1725,"Distract",1}
F.ProbeCombatLog()
Emit("COMBAT_LOG_EVENT_UNFILTERED")
eq(#warnings,0,"removed Distract warning")
eq(#sounds,0,"removed Distract sound")
CLEU=nil

-- KOS matches use complete identities, combine names/classes for 10 seconds,
-- keep requester-only guild checks private, and validate group senders.
local db=VoidMarkDB.VoidMarkKOSWho
local kos=VoidMarkPerCharDB.KOSData
local players=VoidMarkPerCharDB.PlayerData
kos["Enemy-One"]=true; kos["Enemy-Two"]=nil
players["Enemy-One"].reason={custom="Camped me"}
local before=#chats
VoidMarkKOS_OnWhoResult("Enemy-Two",60,"Hunter","Duskwood")
VoidMarkKOS_OnWhoResult("Enemy",60,"Hunter","Duskwood")
VoidMarkKOS_OnWhoResult(SECRET,60,"Hunter","Duskwood")
eq(#chats,before,"KOS matched incomplete or different secondary name")
VoidMarkKOS_OnWhoResult("Enemy-One",60,"Hunter","Duskwood")
eq(#chats,before+1,"local WHO KOS alert")
local banner=VoidMarkKOSWhoBanner
assert(banner:IsShown() and banner.Text:GetText():find("Enemy One (Hunter)",1,true),"KOS banner missing name/class")
eq(timers[#timers].delay,10,"KOS banner duration")
eq(#addonMessages,1,"KOS local match share")
eq(addonMessages[1].channel,"PARTY","KOS share channel")
assert(not addonMessages[1].payload:find("Camped me",1,true),"KOS reason shared by default")
VoidMarkKOS_OnWhoResult("Enemy-One",60,"Hunter","Duskwood")
eq(#chats,before+1,"WHO duplicate not suppressed")
eq(#addonMessages,1,"WHO duplicate share")
kos["Second-One"]=true; players["Second-One"]={}
VoidMarkKOS_OnWhoResult("Second-One",60,"Mage","Duskwood")
assert(banner.Text:GetText():find(", YOUR KOS: Second One (Mage)",1,true),"simultaneous KOS names not combined")
local oldTimer=timers[#timers-1].fn
oldTimer()
assert(banner:IsShown(),"stale timer hid newer KOS banner")
timers[#timers].fn()
assert(not banner:IsShown(),"KOS banner failed to expire")

IsInGuild=function() return true end
kos["Guild-One"]=true; players["Guild-One"]={}
before=#addonMessages
Emit("CHAT_MSG_ADDON","VMKOS1",packet({"G","Duskwood","Guild-One","60","Priest"}),"WHISPER","Friend-One")
assert(banner.Text:GetText():find("Guild One (Priest)",1,true),"requester-only guild KOS alert missing")
eq(#addonMessages,before,"private guild KOS redistributed")
before=#chats
Emit("CHAT_MSG_ADDON","VMKOS1",packet({"K","Other-One","60","Rogue","Duskwood",""}),"PARTY","Friend-Two")
Emit("CHAT_MSG_ADDON","VMKOS1",packet({"K","Other-One","60","Rogue","Duskwood",""}),"PARTY","Hero-One")
Emit("CHAT_MSG_ADDON","VMKOS1",SECRET,"PARTY","Friend-One")
eq(#chats,before,"unverified/self/secret share alerted")
Emit("CHAT_MSG_ADDON","VMKOS1",packet({"K","Other-One","60","Rogue","Duskwood",""}),"PARTY","Friend-One")
eq(#chats,before+1,"verified party KOS share missing")
assert(chats[#chats]:find("Friend One's KOS",1,true),"party owner name shortened")
SlashCmdList.VOIDMARKWHO("off")
before=#chats
VoidMarkKOS_OnWhoResult("Enemy-One",60,"Hunter","Redridge")
eq(#chats,before,"disabled KOS alerted")
SlashCmdList.VOIDMARKWHO("on")

-- Upgrade discards old peer links without touching kill history. Explicit
-- two-sided pairing still works; background and unsolicited probes do not.
local repo=TaliaaGankRepository
local sync=VoidMarkDB.TaliaaGankSync
eq(sync.pairConsentVersion,2,"pairing migration")
eq(sync.autoPair,false,"automatic pairing remained enabled")
assert(not sync.peerGameAccountID and not sync.peerSessionToken
    and not sync.peerName and not sync.peerBattleTag and not sync.lastKnownPeerGameAccountID,
    "legacy external account pairing survived upgrade")
local history=repo:GetHistoricalCount("Enemy-One","Player-1-enemy")
assert(not repo:StartPairing(true),"background pairing started")
local probe=packet({"P","nonce","Remote-Two","node","remote-session","77"})
Emit("BN_CHAT_MSG_ADDON","TGANK2",probe,77)
eq(#bnMessages,0,"unsolicited pair probe got a reply")
assert(not sync.peerGameAccountID,"unsolicited peer was linked")
assert(repo:StartPairing(false),"manual pairing unavailable")
Emit("BN_CHAT_MSG_ADDON","TGANK2",probe,77)
eq(sync.peerGameAccountID,77,"explicit pair failed")
eq(sync.peerSessionToken,"remote-session","explicit peer session missing")
repo:Unpair()
assert(not sync.peerGameAccountID and not sync.lastKnownPeerGameAccountID,"unpair retained peer link")
eq(repo:GetHistoricalCount("Enemy-One","Player-1-enemy"),history,"pairing migration changed history")

CLEU=nil
assert(VoidMarkEnemyMovesFrame:GetFrameStrata()=="LOW","Enemy Moves can cover stock bags")

-- Equipment calls can fail while Sapped outside combat. Retain the pending
-- request and retry from UNIT_AURA, marking success only after real equipment.
local gear=TaliaasRideOrDie
gear.db.sets.PvP={[1]="item:123"}; gear.db.defaultGroundSet="PvP"
TEST_EQUIP_BLOCKED=true
assert(not gear:EquipSet("PvP",true),"blocked swap reported success")
eq(gear.db.pendingGroundSet,"PvP","blocked swap discarded pending set")
timers={}; gear.gearRecheckScheduled=nil
gear:GetScript("OnEvent")(gear,"UNIT_AURA","player")
gear:QueueGearRecheck()
eq(#timers,1,"gear rechecks must coalesce")
TEST_EQUIP_BLOCKED=false
timers[1].fn()
eq(TEST_INVENTORY[1],"item:123","post-Sap gear not restored")
assert(not gear.db.pendingGroundSet and not gear.db.pendingMode,"successful swap retained pending state")
TEST_INVENTORY[1]=nil; TEST_IN_COMBAT=true
local attempts=TEST_EQUIP_ATTEMPTS
gear:QueueGearRecheck(); timers[#timers].fn()
eq(TEST_EQUIP_ATTEMPTS,attempts,"gear retry equipped in combat")
TEST_IN_COMBAT=false

-- 0.7.0: the Default set is per spec (Primary / Secondary). Switching spec
-- equips that spec's default, dismount/combat return to it, one set can be the
-- default for both, every spec always has one, rename/delete follow.
TEST_SPEC_GROUP=1
GetActiveTalentGroup=function() return TEST_SPEC_GROUP end
gear.db.sets.Holy={[1]="item:201"}; gear.db.sets.Shadow={[1]="item:202"}
gear.db.selectedSet="Holy"; gear:SetSelectedDefault(1,true)
gear.db.selectedSet="Shadow"; gear:SetSelectedDefault(2,true)
eq(gear.db.specDefaults[1],"Holy","Holy not Primary default")
eq(gear.db.specDefaults[2],"Shadow","Shadow not Secondary default")
eq(gear:GetGroundSetName(),"Holy","Primary default not the ground set")
gear.lastSpecGroup=1
TEST_SPEC_GROUP=2; gear:GetScript("OnEvent")(gear,"ACTIVE_TALENT_GROUP_CHANGED")
eq(TEST_INVENTORY[1],"item:202","Secondary spec did not equip Shadow")
eq(gear:GetGroundSetName(),"Shadow","Secondary default not the ground set")
TEST_SPEC_GROUP=1; gear:GetScript("OnEvent")(gear,"ACTIVE_TALENT_GROUP_CHANGED")
eq(TEST_INVENTORY[1],"item:201","Primary spec did not equip Holy")
gear:GetScript("OnEvent")(gear,"PLAYER_TALENT_UPDATE")
eq(TEST_INVENTORY[1],"item:201","talent update without a spec change swapped gear")
gear.db.selectedSet="PvP"; gear:SetSelectedDefault(1,true)
eq(gear.db.specDefaults[1],"PvP","PvP not Primary default")
eq(TEST_INVENTORY[1],"item:123","defaulting the active spec did not equip the set")
gear.db.selectedSet="PvP"; gear:SetSelectedDefault(1,false)
eq(gear.db.specDefaults[1],"PvP","unchecking left Primary with no default")
gear.db.selectedSet="PvP"; gear:SetSelectedDefault(2,true)
eq(gear.db.specDefaults[2],"PvP","one set can't be default for both specs")
eq(gear:SetsUsingItem(123),"PvP (Spec 1+2)","both-spec tooltip tag")
gear.db.selectedSet="Shadow"; gear:SetSelectedDefault(2,true)
gear.db.selectedSet="Riding"; gear:SetSelectedDefault(2,true)
eq(gear.db.specDefaults[2],"Shadow","Riding became a spec default")
-- 0.7.1: a trinket swapped by hand (mid-dungeon) stays on. Auras, combat start
-- and combat end must not force the default set back; only a swap that combat
-- actually blocked is applied when combat ends.
TEST_SPEC_GROUP=2
gear.db.sets.Shadow={[1]="item:202",[13]="item:700"}
gear.db.pendingMode=nil; gear.db.pendingGroundSet=nil
gear:ApplySpecSet(true)
eq(TEST_INVENTORY[13],"item:700","spec default trinket not equipped")
TEST_INVENTORY[13]="item:777"  -- player swaps a trinket by hand
timers={}; gear.gearRecheckScheduled=nil
gear:GetScript("OnEvent")(gear,"UNIT_AURA","player")
for _,t in ipairs(timers) do t.fn() end
eq(TEST_INVENTORY[13],"item:777","aura reverted a hand-swapped trinket")
TEST_IN_COMBAT=true
gear:GetScript("OnEvent")(gear,"PLAYER_REGEN_DISABLED")
assert(not gear.db.pendingMode,"entering combat queued the default set")
TEST_IN_COMBAT=false; gear:GetScript("OnEvent")(gear,"PLAYER_REGEN_ENABLED")
for _,t in ipairs(timers) do t.fn() end
eq(TEST_INVENTORY[13],"item:777","combat end reverted a hand-swapped trinket")
TEST_IN_COMBAT=true
gear:EquipSet("Shadow",true)  -- swap blocked by combat
eq(gear.db.pendingGroundSet,"Shadow","blocked swap not queued in combat")
TEST_IN_COMBAT=false; gear:GetScript("OnEvent")(gear,"PLAYER_REGEN_ENABLED")
eq(TEST_INVENTORY[13],"item:700","combat end did not apply the blocked swap")
-- 0.7.2: a swap left marked unfinished (equips land a moment later in the
-- real client) must not keep pulling a hand-swapped trinket back.
TEST_INVENTORY[13]="item:700"
gear.db.pendingMode="ground"; gear.db.pendingGroundSet="Shadow"   -- stale flag
NOW=NOW+10
TEST_INVENTORY[13]="item:777"  -- player swaps the trinket by hand
gear:GetScript("OnEvent")(gear,"PLAYER_EQUIPMENT_CHANGED",13,true)
assert(not gear.db.pendingMode,"hand swap did not cancel the unfinished swap")
timers={}; gear.gearRecheckScheduled=nil
gear:GetScript("OnEvent")(gear,"UNIT_AURA","player")
for _,t in ipairs(timers) do t.fn() end
eq(TEST_INVENTORY[13],"item:777","stale unfinished swap pulled the trinket back")
-- our own swap's equipment events don't cancel it
TEST_EQUIP_BLOCKED=true
gear:EquipSet("Shadow",true)
eq(gear.db.pendingMode,"ground","blocked swap not pending")
gear:GetScript("OnEvent")(gear,"PLAYER_EQUIPMENT_CHANGED",1,true)
eq(gear.db.pendingMode,"ground","own swap's equip event cancelled it")
TEST_EQUIP_BLOCKED=false
-- stale flag from last session is cleared on login
gear:GetScript("OnEvent")(gear,"PLAYER_ENTERING_WORLD",true,false)
assert(not gear.db.pendingMode,"stale pending survived login")
gear.db.sets.Shadow={[1]="item:202"}
-- 1.2.32: tooltips name the sets an item belongs to (by item ID, set order, spec tag).
do
    local saved,order,defs=gear.db.sets,gear.db.setOrder,gear.db.specDefaults
    gear.db.sets={PvP={[2]="item:500:0:0"},Holy={[2]="item:500"},Shadow={[2]="item:600"},Riding={}}
    gear.db.setOrder={"PvP","Holy","Shadow","Riding"}
    gear.db.specDefaults={[1]="Holy",[2]="Shadow"}
    eq(gear:SetsUsingItem("|cffffffff|Hitem:500:0:0:0|h[Courier's Clasp]|h|r"),"PvP, Holy (Spec 1)","shared item sets")
    eq(gear:SetsUsingItem(600),"Shadow (Spec 2)","spec tag / item ID lookup")
    eq(gear:SetsUsingItem("item:999"),nil,"item in no set")
    local lines={}
    local tip={AddLine=function(_,t) lines[#lines+1]=t end,GetItem=function() return "Clasp","item:600" end}
    gear:AddTooltipSets(tip); gear:AddTooltipSets(tip)
    eq(#lines,1,"tooltip line added once"); assert(lines[1]:find("Shadow (Spec 2)",1,true),"tooltip text: "..tostring(lines[1]))
    gear.db.sets=saved; gear.db.specDefaults=defs; gear.db.setOrder=order
end
gear.renameSourceSet="Shadow"
local box={GetText=function() return "Void" end}
StaticPopupDialogs.TRD_RENAME_SET.OnAccept({EditBox=box})
eq(gear.db.specDefaults[2],"Void","rename lost the spec default")
gear.db.selectedSet="Void"; gear:DeleteSelectedSet()
assert(gear.db.sets.Void,"deleted a set that is a spec default")
gear.db.selectedSet="Holy"; gear:SetSelectedDefault(2,true)
gear.db.selectedSet="Void"; gear:DeleteSelectedSet()
assert(not gear.db.sets.Void,"non-default set not deleted")
TEST_SPEC_GROUP=1
eq(gear:GetGroundSetName(),"PvP","Primary default lost")
GetActiveTalentGroup=nil
eq(gear:GetGroundSetName(),"PvP","missing spec API broke ground set (uses Primary default)")
gear:RefreshUI()
-- Migration from 0.6.x: spec-tied sets become that spec's default; a spec with no
-- tied set keeps the old single Default.
do
    local db=gear.db
    gear.db={sets={PvP={},Holy={},Shadow={},Riding={}},setOrder={"PvP","Holy","Shadow","Riding"},
        ridingSetName="Riding",defaultGroundSet="Holy",setSpecs={Shadow=1,Holy=2}}
    gear:EnsureMinimumSets()
    eq(gear.db.specDefaults[1],"Shadow","migrate Primary"); eq(gear.db.specDefaults[2],"Holy","migrate Secondary")
    eq(gear.db.setSpecs,nil,"old setSpecs kept")
    gear.db={sets={PvP={},Holy={},Shadow={},Riding={}},setOrder={"PvP","Holy","Shadow","Riding"},
        ridingSetName="Riding",defaultGroundSet="PvP",setSpecs={Shadow=2}}
    gear:EnsureMinimumSets()
    eq(gear.db.specDefaults[1],"PvP","migrate untied Primary"); eq(gear.db.specDefaults[2],"Shadow","migrate tied Secondary")
    gear.db=db
end

RaidNotice_AddMessage=oldNotice; PlaySound=oldSound; DEFAULT_CHAT_FRAME.AddMessage=oldChat
C_ChatInfo.SendAddonMessage=oldSend; C_Timer.After=oldAfter
print("PASS: Distract removal, full-name KOS/privacy, pairing upgrade, popup control, frame layering, post-Sap gear recovery and per-spec default gear sets")
-- 1.2.39: character sheet gear flyout. Hovering a slot lists the bag items
-- (and the other trinket) that fit; click equips; armor in combat waits.
do
    local GF=VoidMarkGearFlyout
    assert(GF,"gear flyout module not loaded")
    local savedInv={}
    for k,v in pairs(TEST_INVENTORY) do savedInv[k]=v end
    local LOC={["item:801"]="INVTYPE_TRINKET",["item:802"]="INVTYPE_TRINKET",["item:803"]="INVTYPE_HEAD",
        ["item:804"]="INVTYPE_TRINKET",["item:805"]="INVTYPE_HEAD",["item:806"]="INVTYPE_HEAD"}
    local bags={[0]={[1]="item:801",[2]="item:803",[3]="item:801"},[1]={[1]="item:806"}}
    local cursor
    local oldCC,oldGIII,oldCHI,oldPII,oldCC2=C_Container,GetItemInfoInstant,CursorHasItem,PickupInventoryItem,ClearCursor
    C_Container={
        GetContainerNumSlots=function(b) return bags[b] and 4 or 0 end,
        GetContainerItemInfo=function(b,s) local l=bags[b] and bags[b][s]; return l and {hyperlink=l,iconFileID=1,quality=3} or nil end,
        PickupContainerItem=function(b,s) cursor={bag=b,slot=s,link=bags[b][s]} end,
        GetItemCooldown=function() return 0,0 end,
    }
    GetItemInfoInstant=function(l) return 1,"Armor","Misc",LOC[l],1 end
    CursorHasItem=function() return cursor~=nil end
    ClearCursor=function() cursor=nil end
    PickupInventoryItem=function(slot)
        if not cursor then cursor={inv=slot,link=TEST_INVENTORY[slot]} return end
        local old=TEST_INVENTORY[slot]
        TEST_INVENTORY[slot]=cursor.link
        if cursor.inv then TEST_INVENTORY[cursor.inv]=old else bags[cursor.bag][cursor.slot]=old end
        cursor=nil
    end
    -- no usable red-text check in the mock: everything is wearable
    GF.usableCache={["item:806"]=false}

    -- wear check: only real requirements hide an item (Forever adds a red
    -- combat line; durability and other addons' red lines don't count)
    local function L(t) return t end
    ITEM_MIN_LEVEL="Requires Level %d"; GF.Requirements()  -- built once
    eq(GF:LinesSayCantWear({L{left="Robes"},L{left="Transmogrified to:"},L{left="Soulbound"},L{left="Chest",right="Cloth"},
        L{left="Durability 0 / 80",leftRed=true},L{left="Cannot change equip status while in combat",leftRed=true},
        L{left="Pawn: -12% upgrade",leftRed=true}}),false,"Forever/durability/addon red lines hid a wearable item")
    eq(GF:LinesSayCantWear({L{left="Helm"},L{left="Soulbound"},L{left="Head",right="Plate",rightRed=true}}),true,"plate on a priest shown")
    eq(GF:LinesSayCantWear({L{left="Trinket"},L{left="Trinket"},L{left="Requires Level 62",leftRed=true}}),true,"level too high shown")
    eq(GF:LinesSayCantWear({L{left="Trinket"},L{left="Classes: Warrior",leftRed=true}}),true,"wrong class shown")
    eq(GF:LinesSayCantWear({L{left="Trinket"},L{left="Requires Level 58"}}),false,"met requirement hid item")
    TEST_INVENTORY[13]="item:802"; TEST_INVENTORY[14]="item:804"; TEST_INVENTORY[1]="item:805"
    local list=GF:Candidates(13)
    eq(#list,2,"trinket slot: one bag trinket (duplicate shown once) + other trinket")
    eq(list[1].link,"item:801","bag trinket listed"); eq(list[2].inv,14,"other trinket slot listed")
    local head=GF:Candidates(1)
    eq(#head,1,"head: only the wearable helm (red-text item left out)")

    TRD_DB.flyoutMode="hover"
    local slotFrame=CreateFrame("Button","CharacterTrinket0Slot")
    GF:OnSlotEnter(13,slotFrame)
    assert(GF.flyout and GF.flyout:IsShown(),"hover did not open the flyout")
    eq(GF.target,13,"flyout target slot")
    GF:Equip(GF.entries[1],13)
    eq(TEST_INVENTORY[13],"item:801","click did not equip the bag trinket")
    eq(bags[0][1],"item:802","old trinket did not go back to the bag")
    assert(not GF.flyout:IsShown(),"flyout stayed open after equipping")

    -- swap the two equipped trinkets from the flyout
    GF:OnSlotEnter(13,slotFrame)
    local other
    for _,e in ipairs(GF.entries) do if e.inv==14 then other=e end end
    GF:Equip(other,13)
    eq(TEST_INVENTORY[13],"item:804","other trinket not moved over"); eq(TEST_INVENTORY[14],"item:801","trinkets not swapped")

    -- armor in combat waits for combat to end
    TEST_IN_COMBAT=true
    local helm=GF:Candidates(1)[1]
    eq(GF:Equip(helm,1),"queued","armor equipped in combat")
    eq(TEST_INVENTORY[1],"item:805","helm swapped during combat")
    TEST_IN_COMBAT=false
    GF:GetScript("OnEvent")(GF,"PLAYER_REGEN_ENABLED")
    eq(TEST_INVENTORY[1],"item:803","queued helm not put on after combat")

    -- Alt mode: plain hover does nothing, Alt opens it; Off never opens
    GF:HideFlyout(); TRD_DB.flyoutMode="alt"
    local alt=false; IsAltKeyDown=function() return alt end
    GF:OnSlotEnter(13,slotFrame); assert(not GF.flyout:IsShown(),"alt mode opened without Alt")
    alt=true; GF:GetScript("OnEvent")(GF,"MODIFIER_STATE_CHANGED","LALT",1)
    assert(GF.flyout:IsShown(),"Alt did not open the flyout")
    eq(GF:CycleMode(),"off","mode cycle alt -> off"); assert(not GF.flyout:IsShown(),"off left it open")
    GF:OnSlotEnter(13,slotFrame); assert(not GF.flyout:IsShown(),"off mode opened it")
    eq(GF:CycleMode(),"hover","mode cycle off -> hover")
    IsAltKeyDown=nil

    C_Container,GetItemInfoInstant,CursorHasItem,PickupInventoryItem,ClearCursor=oldCC,oldGIII,oldCHI,oldPII,oldCC2
    for k in pairs(TEST_INVENTORY) do TEST_INVENTORY[k]=nil end
    for k,v in pairs(savedInv) do TEST_INVENTORY[k]=v end
    GF.usableCache={}; GF:HideFlyout()
    print("PASS: character sheet gear flyout (list, equip, trinket swap, combat queue, hover/Alt/Off)")
end
-- 1.2.40: auto queue. Highest ready on-use item wins; buffs, Keep on, hand
-- picks (until used) and riding gear are respected; sets leave queued slots.
do
    local GQ=VoidMarkGearQueue
    assert(GQ,"gear queue module not loaded")
    local savedInv={}
    for k,v in pairs(TEST_INVENTORY) do savedInv[k]=v end
    for k in pairs(TEST_INVENTORY) do TEST_INVENTORY[k]=nil end
    local bags={[0]={}}
    local CD,SPELL,BUFF={}, {[801]="Fury",[802]="Focus",[804]="Carrot"}, {}
    local cursor,mounted
    local saved={C_Container=C_Container,C_Item=C_Item,GetItemInfoInstant=GetItemInfoInstant,CursorHasItem=CursorHasItem,
        PickupInventoryItem=PickupInventoryItem,ClearCursor=ClearCursor,UnitBuff=UnitBuff,IsMounted=IsMounted}
    C_Container={
        GetContainerNumSlots=function(b) return b==0 and 6 or 0 end,
        GetContainerItemLink=function(b,s) return bags[b] and bags[b][s] end,
        PickupContainerItem=function(b,s) cursor={bag=b,slot=s,link=bags[b][s]} end,
        GetItemCooldown=function(id) local c=CD[id]; if c then return c[1],c[2] end return 0,0 end,
    }
    C_Item={GetItemSpell=function(id) return SPELL[id] end}
    GetItemInfoInstant=function(id) local n=tonumber(tostring(id):match("(%d+)$") or id); return n,"Armor","Misc","INVTYPE_TRINKET",1 end
    CursorHasItem=function() return cursor~=nil end
    ClearCursor=function() cursor=nil end
    PickupInventoryItem=function(slot)
        local old=TEST_INVENTORY[slot]
        TEST_INVENTORY[slot]=cursor.link; bags[cursor.bag][cursor.slot]=old; cursor=nil
        GQ:GetScript("OnEvent")(GQ,"PLAYER_EQUIPMENT_CHANGED",slot,true)
    end
    UnitBuff=function(_,i) return BUFF[i] end
    IsMounted=function() return mounted end
    local function handEquip(slot,link)
        for s,l in pairs(bags[0]) do if l==link then bags[0][s]=TEST_INVENTORY[slot] end end
        TEST_INVENTORY[slot]=link
        GQ:GetScript("OnEvent")(GQ,"PLAYER_EQUIPMENT_CHANGED",slot,true)
    end
    local function tick() NOW=NOW+5; return GQ:Check() end

    TRD_DB.queue=nil; GQ.holds={}; GQ.lastSwap={}; GQ.ownUntil=0
    TEST_INVENTORY[13]="item:801"; bags[0]={[1]="item:802",[2]="item:803",[3]="item:804"}
    GQ:SetSlotOn(13,true)
    local items=GQ:SlotDB(13).items
    eq(#items,3,"discover: on-use trinkets only (803 has no use)")
    eq(items[1].id,801,"equipped item first"); assert(items[1].on and items[2].on,"first discovery: all checked")
    -- carrot (804) is riding gear, not part of the queue
    items[3].on=false
    eq(tick(),0,"top item ready: stays")
    CD[801]={NOW,120}
    eq(tick(),1,"top item used: swap"); eq(TEST_INVENTORY[13],"item:802","ready second item went on")
    NOW=NOW+90   -- 801 now has ~25s left: inside the equip window, ranked higher
    eq(tick(),1,"top item back in window: swap back"); eq(TEST_INVENTORY[13],"item:801","top item back on")
    eq(tick(),0,"freshly equipped item (lockout) does not thrash")
    CD[801]={NOW,120}; BUFF[1]="Fury"
    eq(tick(),0,"buff up: item stays on"); BUFF[1]=nil
    eq(tick(),1,"buff gone: swap"); eq(TEST_INVENTORY[13],"item:802","second item after buff")
    items[2].keep=true; CD[801]=nil
    eq(tick(),0,"Keep on: never swapped out"); items[2].keep=false
    eq(tick(),1,"Keep off: top item back"); eq(TEST_INVENTORY[13],"item:801","top item after Keep off")

    -- hand pick (undead trinket, no use) stays until you change it
    NOW=NOW+10; handEquip(13,"item:803")
    assert(GQ.holds[13],"hand pick not held")
    eq(tick(),0,"hand-picked item replaced"); eq(TEST_INVENTORY[13],"item:803","check item:803")
    -- riding: carrot goes on (Ride or Die's own swap), queue waits while mounted
    TaliaasRideOrDie.ownSwapUntil=NOW+3; mounted=true
    handEquip(13,"item:804")
    eq(GQ:Check(),0,"queue ran while mounted")
    mounted=false; NOW=NOW+5
    eq(GQ:Check(),1,"after riding, hand pick not restored"); eq(TEST_INVENTORY[13],"item:803","hand pick back after riding")
    eq(tick(),0,"restored hand pick re-swapped")
    -- a used hand pick (with an on-use) is released
    SPELL[803]="Bane"; CD[803]={NOW+2,60}
    eq(tick(),1,"used hand pick not released"); eq(TEST_INVENTORY[13],"item:801","queue back after used hand pick")
    SPELL[803]=nil; CD[803]=nil

    -- foreign item and nothing ready: top owned item goes on anyway
    GQ.holds={}; CD[801]={NOW,600}; CD[802]={NOW,600}
    TaliaasRideOrDie.ownSwapUntil=NOW+3; handEquip(13,"item:804")
    eq(tick(),1,"riding trinket left on with nothing ready"); eq(TEST_INVENTORY[13],"item:801","top owned item replaces carrot")
    CD={}
    -- combat: no swaps
    TEST_IN_COMBAT=true; CD[801]={NOW,120}
    eq(tick(),0,"queue swapped in combat"); TEST_IN_COMBAT=false

    -- Ride or Die sets leave the queued slot alone, except the riding set
    local gear=TaliaasRideOrDie
    local oldSets=gear.db.sets
    gear.db.sets={PvP={[13]="item:803",[1]="item:900"},Riding={[13]="item:804"},Holy={},Shadow={}}
    bags[0][5]="item:900"
    EquipItemByName=function(item,slot) TEST_INVENTORY[slot]=item end
    local before=TEST_INVENTORY[13]
    gear:EquipSet("PvP",true)
    eq(TEST_INVENTORY[13],before,"ground set overrode the queued slot"); eq(TEST_INVENTORY[1],"item:900","ground set skipped other slots")
    assert(not gear.db.pendingMode,"queued slot left the set pending")
    gear:EquipSet("Riding",true)
    eq(TEST_INVENTORY[13],"item:804","riding set skipped the queued slot")
    gear.db.sets=oldSets
    EquipItemByName=function(item,slot) TEST_EQUIP_ATTEMPTS=TEST_EQUIP_ATTEMPTS+1; if not TEST_EQUIP_BLOCKED then TEST_INVENTORY[slot]=item end end

    -- slot off / queue off: hands off
    GQ:SetSlotOn(13,false)
    assert(not GQ:OwnsSlot(13),"slot off still owned")
    TRD_DB.queue=nil; GQ.holds={}
    for k,v in pairs(saved) do _G[k]=v end
    for k in pairs(TEST_INVENTORY) do TEST_INVENTORY[k]=nil end
    for k,v in pairs(savedInv) do TEST_INVENTORY[k]=v end
    print("PASS: auto queue (priority, ready window, buffs, Keep on, hand picks, riding, combat, sets)")
end
-- 1.2.40: gear buttons bar, set menu, bank transfer.
do
    local GB=VoidMarkGearButtons
    assert(GB,"gear buttons module not loaded")
    TRD_DB.buttons=nil
    TEST_IN_COMBAT=true; GB:GetScript("OnEvent")(GB,"PLAYER_LOGIN")
    assert(GB.layoutPending,"secure bar laid out in combat"); TEST_IN_COMBAT=false
    GB:GetScript("OnEvent")(GB,"PLAYER_REGEN_ENABLED")
    assert(GB.bar and not GB.layoutPending,"bar not built after combat")
    assert(not GB.bar:IsShown(),"bar shown on a fresh install (extras start off)")
    GB:SetShown(true)
    assert(GB.bar:IsShown(),"bar not shown when turned on")
    local b13=VoidMarkGearSlotButton13
    assert(b13 and b13:IsShown() and VoidMarkGearSlotButton14:IsShown(),"trinket buttons missing")
    assert(not VoidMarkGearSlotButton2:IsShown(),"neck button shown by default")
    eq(b13:GetAttribute("type"),"item","slot button uses the item"); eq(b13:GetAttribute("item"),"13","slot button item slot")
    eq(GB:ToggleSlot(2),true,"add neck button"); assert(VoidMarkGearSlotButton2:IsShown(),"neck button not shown")
    eq(TRD_DB.buttons.slots[1],13,"bar order kept"); eq(TRD_DB.buttons.slots[3],2,"neck after trinkets")
    eq(GB:ToggleSlot(2),false,"remove neck button")
    -- Alt+click toggles the slot's auto queue
    local oldAlt=IsAltKeyDown; IsAltKeyDown=function() return true end
    TRD_DB.queue=nil
    b13:GetScript("PostClick")(b13,"LeftButton")
    eq(VoidMarkGearQueue:IsSlotOn(13),true,"Alt+click did not turn the queue on")
    b13:GetScript("PostClick")(b13,"LeftButton")
    eq(VoidMarkGearQueue:IsSlotOn(13),false,"Alt+click did not turn the queue off")
    IsAltKeyDown=function() return false end
    b13:GetScript("PostClick")(b13,"LeftButton")
    eq(VoidMarkGearQueue:IsSlotOn(13),false,"plain click toggled the queue")
    IsAltKeyDown=oldAlt; TRD_DB.queue=nil
    -- in combat the layout waits
    TEST_IN_COMBAT=true; GB:ToggleSlot(2); assert(GB.layoutPending,"layout changed in combat")
    TEST_IN_COMBAT=false; GB:GetScript("OnEvent")(GB,"PLAYER_REGEN_ENABLED")
    assert(not GB.layoutPending and VoidMarkGearSlotButton2:IsShown(),"layout not applied after combat")
    GB:ToggleSlot(2)

    -- set menu: lists saved non-empty sets, click equips
    local gear=TaliaasRideOrDie
    local oldSets,oldOrder=gear.db.sets,gear.db.setOrder
    gear.db.sets={PvP={[1]="item:901"},Holy={},Shadow={[1]="item:902"},Riding={[1]="item:903"}}
    gear.db.setOrder={"PvP","Holy","Shadow","Riding"}
    local equipped
    local oldEquip=gear.EquipSet; gear.EquipSet=function(_,n) equipped=n end
    eq(GB:FillMenu(),3,"menu lists non-empty sets"); eq(GB.menu.rows[2].setName,"Shadow","menu order")
    GB:OnMenuClick(GB.menu.rows[2],"LeftButton"); eq(equipped,"Shadow","menu click equips")
    GB:EquipSetIndex(1); eq(equipped,"PvP","set keybind 1")
    gear.EquipSet=oldEquip

    -- bank transfer: Forever containers (bank bags 7-14 first, main bank 6)
    local cont={[0]={[1]="item:901",[2]=false},[6]={[1]=false,[2]=false},[7]={[1]=false}}
    local cursor
    local saved={C_Container=C_Container,CursorHasItem=CursorHasItem,ClearCursor=ClearCursor}
    C_Container={
        GetContainerNumSlots=function(b) local c=cont[b]; if not c then return 0 end local n=0 for _ in pairs(c) do n=n+1 end return n end,
        GetContainerItemLink=function(b,s) local c=cont[b]; return c and c[s] or nil end,
        PickupContainerItem=function(b,s)
            if cursor then local old=cont[b][s]; cont[b][s]=cursor; cursor=old or nil
            else cursor=cont[b][s]; cont[b][s]=false end
        end,
    }
    CursorHasItem=function() return cursor~=nil end; ClearCursor=function() cursor=nil end
    eq(GB:TransferSet("PvP"),0,"transfer with bank closed")
    GB:GetScript("OnEvent")(GB,"BANKFRAME_OPENED")
    eq(GB:SetLocation("PvP"),"bags","set in bags")
    eq(GB:TransferSet("PvP"),1,"deposit set"); eq(cont[7][1],"item:901","bank bag filled before main bank")
    eq(cont[0][1],false,"item left the bags")
    eq(GB:SetLocation("PvP"),"bank","set now in bank")
    eq(GB:FillMenu(),3,"menu at bank"); assert(GB.menu.rows[1].text:GetText():find("in bank",1,true),"bank tag missing")
    GB:OnMenuClick(GB.menu.rows[1],"RightButton")
    eq(cont[0][1],"item:901","right-click at bank did not withdraw")
    cont[0][2]="x"; cont[0][1]="item:901"; cont[6]={}; cont[7]={[1]="y"}
    eq(GB:TransferSet("PvP"),0,"bank full moved items")
    GB:GetScript("OnEvent")(GB,"BANKFRAME_CLOSED")
    for k,v in pairs(saved) do _G[k]=v end
    gear.db.sets,gear.db.setOrder=oldSets,oldOrder
    GB:SetShown(false); TRD_DB.buttons=nil
    print("PASS: gear buttons (bar, slots, Alt queue toggle, combat layout, set menu, keybind, bank transfer)")
end
-- 1.2.40: event sets. A matching situation's set becomes the ground set and
-- goes on; when it ends the spec default returns; mounted waits for dismount.
do
    local GE=VoidMarkGearEvents
    assert(GE,"gear events module not loaded")
    local gear=TaliaasRideOrDie
    local oldSets,oldOrder,oldDefs=gear.db.sets,gear.db.setOrder,gear.db.specDefaults
    gear.db.sets={PvP={[1]="item:911"},Holy={[1]="item:912"},Shadow={},Riding={[1]="item:913"},BG={[1]="item:914"}}
    gear.db.setOrder={"PvP","Holy","Shadow","Riding","BG"}
    gear.db.specDefaults={[1]="PvP",[2]="PvP"}
    local equipped={}
    local oldEquip=gear.EquipSet; gear.EquipSet=function(_,n) equipped[#equipped+1]=n; return true end
    local inst,resting,swim,mounted="none",false,false,false
    local saved={IsInInstance=IsInInstance,IsResting=IsResting,IsSwimming=IsSwimming,IsMounted=IsMounted}
    IsInInstance=function() return inst~="none",inst end
    IsResting=function() return resting end
    IsSwimming=function() return swim end
    IsMounted=function() return mounted end
    TRD_DB.events=nil; GE.activeKey,GE.activeSet=nil,nil
    eq(GE:Evaluate(),false,"nothing on: no change")
    inst="pvp"; eq(GE:Evaluate(),false,"rules start off")
    eq(GE:NextSet(nil),"PvP","picker first set"); eq(GE:NextSet("Shadow"),"BG","picker skips Riding"); eq(GE:NextSet("BG"),"PvP","picker wraps")
    GE:SetRule("battleground",true,"BG")
    eq(equipped[#equipped],"BG","entering BG did not equip the BG set")
    eq(gear:GetGroundSetName(),"BG","BG set is the ground set while in a BG")
    -- a higher rule wins
    GE:SetRule("swim",true,"Holy"); swim=true; GE:Evaluate()
    eq(equipped[#equipped],"Holy","swimming (higher) did not win"); swim=false; GE:Evaluate()
    eq(equipped[#equipped],"BG","back to BG set after swimming")
    -- mounted: wait for the dismount
    mounted=true; inst="none"; local n=#equipped
    GE:Evaluate(); eq(#equipped,n,"swapped while mounted")
    eq(gear:GetGroundSetName(),"PvP","ground set after leaving the BG")
    mounted=false
    -- leaving with no event: spec default returns
    inst="pvp"; GE:Evaluate(); inst="none"; GE:Evaluate()
    eq(equipped[#equipped],"PvP","spec default not back after the BG")
    -- city rule, events off
    GE:SetRule("city",true,"Holy"); resting=true; GE:Evaluate()
    eq(equipped[#equipped],"Holy","city set"); TRD_DB.events.enabled=false; GE:Evaluate()
    eq(equipped[#equipped],"PvP","events off: default back")
    assert(GE:ActiveSet()==nil,"events off still active")
    for k,v in pairs(saved) do _G[k]=v end
    gear.EquipSet=oldEquip; TRD_DB.events=nil; GE.activeKey,GE.activeSet=nil,nil
    gear.db.sets,gear.db.setOrder,gear.db.specDefaults=oldSets,oldOrder,oldDefs
    print("PASS: event sets (BG, swim priority, mounted wait, default return, city, off)")
end
-- Ride or Die window: tabs build and switch; each module page refreshes.
do
    local gear=TaliaasRideOrDie
    gear.ui=nil
    gear:ToggleUI()
    assert(gear.ui and gear.ui:IsShown(),"Ride or Die window did not open")
    for _,name in ipairs({"Queue","Events","Buttons","Sets"}) do
        gear:ShowTab(name)
        eq(gear.activeTab,name,"tab "..name)
    end
    gear:ShowTab("Queue")
    assert(gear.ui.pages.Queue[1]:IsShown() and not gear.ui.pages.Sets[1]:IsShown(),"Queue tab did not swap pages")
    VoidMarkGearQueue:CycleSlot(1); eq(VoidMarkGearQueue.panelSlot,14,"queue slot picker")
    VoidMarkGearQueue:CycleSlot(-1)
    gear:ShowTab("Sets"); gear:RefreshUI(); gear.ui:Hide()
    print("PASS: Ride or Die tabs (Sets, Queue, Events, Buttons)")
end
-- 1.2.33: MC auto marking removed. Nothing in MCMarks reacts to events or runs on a
-- timer; only /vmc marks, once.
do
    local src=assert(io.open("MCMarks.lua")):read("*a")
    assert(not src:find("RegisterEvent",1,true),"MCMarks still registers events")
    assert(not src:find("OnUpdate",1,true),"MCMarks still has an OnUpdate loop")
    assert(VoidMarkMCMarks:IsEnabled()==false,"MC auto marking reports enabled")
end
-- 1.2.34: extras are OFF on a fresh install (kill sounds, Boats compact overlay,
-- party announcements/Feign callouts, party report; Sap callout stays ON), while an
-- update keeps what the player had: untouched settings are pinned to the old ON.
do
    local savedDB, savedBoats, savedParty = VoidMarkDB, TaliaaBoatsDB, GT.partyAnnounce
    local function boot(db, boats, hadData)
        VoidMarkDB, TaliaaBoatsDB = db, boats
        VoidMark:ApplyQuietDefaults(hadData)
        Emit("ADDON_LOADED","VoidMarkForever")
        GT.LoadPartyAnnounce()
    end
    local played=0
    local oldPlayFile=PlaySoundFile
    PlaySoundFile=function() played=played+1; return true, played end

    -- Fresh install.
    boot({}, nil, false)
    assert(VoidMarkDB.VoidMarkQuietDefaultsV1,"fresh install marker")
    eq(TaliaaBoatsDB.overlayShown,false,"fresh Boats compact overlay")
    eq(GT.partyAnnounce,false,"fresh party announcements")
    eq(GT:IsSapAlertEnabled(),true,"fresh Sap party callout should be ON")
    VoidMarkKillEffects.lastKillAt=nil
    VoidMarkKillEffects:OnKill("Enemy-One","Player-1-x")
    eq(played,0,"fresh install played a kill sound")
    eq(VoidMarkDB.VoidMarkKillEffects.enabled,false,"fresh kill effects")
    eq(VoidMarkDB.VoidMarkKillEffects.killSounds,false,"fresh 1-2 kill sounds")
    eq(VoidMarkDB.VoidMarkKillEffects.multiSounds,false,"fresh 3+ kill sounds")

    -- Update from an older build that never touched these settings: same as before.
    boot({TaliaaShared={}}, {routes={}}, true)
    eq(TaliaaBoatsDB.overlayShown,true,"update kept Boats overlay")
    eq(GT.partyAnnounce,true,"update kept party announcements")
    eq(GT:IsSapAlertEnabled(),true,"update kept Sap callout")
    eq(VoidMarkDB.TaliaaGankReportSettings.party,true,"update kept party report")
    eq(VoidMarkDB.VoidMarkKillEffects.killSounds,true,"update kept kill sounds")

    -- Update where the player already chose: choices are never changed, and the
    -- migration runs once only.
    boot({TaliaaGankPartyAnnounce=false,VoidMarkSapAlert=false,
        VoidMarkKillEffects={enabled=false,killSounds=true,multiSounds=false}},
        {overlayShown=false}, true)
    eq(GT.partyAnnounce,false,"update overwrote PARTY OFF")
    eq(GT:IsSapAlertEnabled(),false,"update overwrote Sap OFF")
    eq(TaliaaBoatsDB.overlayShown,false,"update overwrote overlay OFF")
    eq(VoidMarkDB.VoidMarkKillEffects.enabled,false,"update overwrote kill effects OFF")
    VoidMarkDB.VoidMarkSapAlert=nil
    VoidMark:ApplyQuietDefaults(true)
    eq(VoidMarkDB.VoidMarkSapAlert,nil,"quiet-defaults migration ran twice")

    PlaySoundFile=oldPlayFile
    VoidMarkDB, TaliaaBoatsDB = savedDB, savedBoats
    Emit("ADDON_LOADED","VoidMarkForever")
    GT.partyAnnounce=savedParty
    print("PASS: fresh-install extras OFF, update keeps saved and untouched settings")
end
