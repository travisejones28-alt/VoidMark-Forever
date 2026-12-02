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
-- 0.7.1: a spec swap blocked by combat applies when combat ends.
TEST_IN_COMBAT=true; TEST_SPEC_GROUP=2
gear:GetScript("OnEvent")(gear,"PLAYER_REGEN_DISABLED")
gear:GetScript("OnEvent")(gear,"ACTIVE_TALENT_GROUP_CHANGED")
eq(gear.db.pendingGroundSet,"Shadow","combat-blocked spec swap not queued")
TEST_IN_COMBAT=false; gear:GetScript("OnEvent")(gear,"PLAYER_REGEN_ENABLED")
eq(TEST_INVENTORY[1],"item:202","combat end did not apply the blocked spec swap")
assert(not gear.db.pendingMode,"pending kept after combat swap")
-- 0.7.1: gear changed by hand (a trinket in a dungeon) is never swapped back:
-- not by auras, combat start/end, or zoning in.
do
    gear.db.sets.Shadow[13]="item:301"; TEST_INVENTORY[13]="item:301"
    TEST_INVENTORY[13]="item:999"
    timers={}; gear.gearRecheckScheduled=nil
    gear:GetScript("OnEvent")(gear,"UNIT_AURA","player")
    for _,t in ipairs(timers) do t.fn() end
    eq(TEST_INVENTORY[13],"item:999","aura swapped a hand-changed trinket back")
    TEST_IN_COMBAT=true; gear:GetScript("OnEvent")(gear,"PLAYER_REGEN_DISABLED")
    TEST_IN_COMBAT=false; gear:GetScript("OnEvent")(gear,"PLAYER_REGEN_ENABLED")
    for _,t in ipairs(timers) do t.fn() end
    eq(TEST_INVENTORY[13],"item:999","combat end swapped a hand-changed trinket back")
    timers={}; gear:GetScript("OnEvent")(gear,"PLAYER_ENTERING_WORLD")
    for _,t in ipairs(timers) do t.fn() end
    for _,t in ipairs(timers) do t.fn() end
    eq(TEST_INVENTORY[13],"item:999","zoning in swapped a hand-changed trinket back")
    gear.db.sets.Shadow[13]=nil; TEST_INVENTORY[13]=nil; timers={}
end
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
-- 1.2.36: a Need/Greed window dropped by a loading screen (portal) is reopened
-- while the roll is still running; finished, cancelled or expired rolls are not.
do
    local LR=VoidMarkLootRollRestore
    local opened={}
    GroupLootFrame_OpenNewFrame=function(id,ms) opened[#opened+1]={id=id,ms=ms} end
    local active={[7]=true,[8]=true}
    GetLootRollItemInfo=function(id) if active[id] then return "icon" end end
    Emit("START_LOOT_ROLL",7,60000)
    Emit("START_LOOT_ROLL",8,60000)
    Emit("START_LOOT_ROLL",9,60000)
    Emit("CANCEL_LOOT_ROLL",8)
    NOW=NOW+10
    Emit("PLAYER_ENTERING_WORLD"); Drain()
    assert(#opened>=1 and opened[1].id==7,"open roll not reopened after loading screen")
    for _,o in ipairs(opened) do assert(o.id==7,"reopened a cancelled/ended roll: "..tostring(o.id)) end
    assert(opened[1].ms>45000 and opened[1].ms<=50000,"reopened roll time wrong: "..tostring(opened[1].ms))
    NOW=NOW+60; opened={}
    Emit("PLAYER_ENTERING_WORLD"); Drain()
    eq(#opened,0,"expired roll reopened")
    GroupLootFrame_OpenNewFrame=nil; GetLootRollItemInfo=nil
    print("PASS: loot roll windows come back after a loading screen")
end
