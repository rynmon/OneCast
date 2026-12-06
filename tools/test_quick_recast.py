"""Exercise the modified OneCast core with Lua 5.1 and native-input boundaries.

This does not emulate WoW's secure execution engine: an in-game check remains
necessary. Timers, bindings, channel events and the existing gear/lure path are
exercised against the real, complete OneCast.lua rather than a rewritten helper.
"""
from pathlib import Path
import os
import unittest

from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parent
SOURCE = Path(os.environ.get("ONECAST_SOURCE", ROOT.parent))
MOCK = r'''
now=100; combat=false; pole=true; channel=nil; downCast=true
frames={}; timers={}; bindings={}; actions={cast=0,reel=0,equip=0,lure=0,stopped=0}
StaticPopupDialogs={}; SlashCmdList={}; UIParent={}; ChatTypeInfo={}
ns={}; ns.L=setmetatable({}, {__index=function(_,s) return s end})
ns.Retranslate=function(t) return t end
ns.Gear={IsPole=function(id) return id==6256 end,
 PreClick=function() if not pole then pole=true;actions.equip=actions.equip+1;return true end end,
 OnCast=function() end, OnFishingStopped=function() actions.stopped=actions.stopped+1 end,OnCombatStart=function() end}
ns.Lure={IsCasting=function() return applying end,CastPress=function()
 if applying then return 'wait' end
 if needLure then needLure=false; return '/use TestLure' end
end}
ns.Pools={OnCast=function() end}; ns.Stats={OnCast=function() end}
C_AddOns={GetAddOnMetadata=function() return '1.2.8' end}
C_Spell={GetSpellName=function(id) return id==7620 and 'Pêche' or 'Other spell' end}
C_Container={GetContainerNumFreeSlots=function() return 20,0 end}
function GetTime() return now end
function InCombatLockdown() return combat end
function GetInventoryItemID() if pole then return 6256 end end
function GetBindingKey() return '0' end
function tContains(t,v) for _,x in ipairs(t) do if x==v then return true end end return false end
function UnitChannelInfo() if channel then return channel==7620 and 'Pêche' or 'Other spell',nil,nil,now*1000,nil,nil,nil,channel end end
function issecretvalue() return false end
C_CVar={GetCVar=function(k) return cvars[k] or '0' end,SetCVar=function(k,v) cvars[k]=v end}; cvars={}
local methods={}
function methods:SetScript(event,fn) self.scripts[event]=fn end
function methods:HookScript(event,fn)
 local before=self.scripts[event]
 self.scripts[event]=function(...) if before then before(...) end;fn(...) end
end
function methods:RegisterEvent(event) self.events[event]=true end
function methods:RegisterUnitEvent(event) self.events[event]=true end
function methods:SetAttribute(k,v) self.attrs[k]=v end
function methods:GetAttribute(k) return self.attrs[k] end
function methods:GetName() return self.name end
function methods:Hide() self.shown=false end
function methods:Show() self.shown=true end
function methods:IsShown() return self.shown end
function methods:RegisterForClicks(...) self.clicks={...} end
function methods:SetSize() end
function methods:SetPoint() end
function methods:EnableMouse() end
function CreateFrame(kind,name,parent,template)
 assert(not template or not template:find('SecureHandler'), 'Forever has no secure snippets')
 local f=setmetatable({name=name,scripts={},events={},attrs={},shown=false}, {__index=methods})
 frames[#frames+1]=f; if name then _G[name]=f end;return f
end
WorldFrame=CreateFrame('Frame','WorldFrame')
function ClearOverrideBindings(owner) bindings[owner]={} end
function SetOverrideBinding(owner,priority,key,action)
 assert(not combat,'binding mutation in combat');bindings[owner]=bindings[owner] or {};bindings[owner][key]=action
end
function SetOverrideBindingClick(owner,priority,key,button,mouse)
 SetOverrideBinding(owner,priority,key,'CLICK '..button)
end
function bound(key)
 for _,map in pairs(bindings) do if map[key] then return map[key] end end
 return 'CLICK OneCastButton'
end
C_Timer={}
function C_Timer.NewTimer(delay,fn)
 local t={at=now+delay,fn=fn};timers[#timers+1]=t
 function t:Cancel() self.cancelled=true end
 return t
end
function C_Timer.NewTicker(delay,fn)
 local t=C_Timer.NewTimer(delay,fn);t.interval=delay;return t
end
C_Timer.After=C_Timer.NewTimer
function advance(seconds)
 local target=now+seconds
 while true do
  local nextTimer
  for _,t in ipairs(timers) do
   if not t.cancelled and t.at<=target and (not nextTimer or t.at<nextTimer.at) then nextTimer=t end
  end
  if not nextTimer then break end
  now=nextTimer.at
  if nextTimer.interval then nextTimer.at=now+nextTimer.interval else nextTimer.cancelled=true end
  nextTimer.fn()
 end
 now=target
end
function emit(event,...)
 for _,f in ipairs(frames) do if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f,event,...) end end
end
function begin()
 channel=7620;emit('UNIT_SPELLCAST_CHANNEL_START','player','cast-guid',7620)
end
function finish()
 channel=nil;emit('UNIT_SPELLCAST_CHANNEL_STOP','player','cast-guid',7620)
end
function initialize(enabled)
 OneCastDB={};for k,v in pairs(ns.DEFAULTS) do OneCastDB[k]=v end
 OneCastDB.quickRecast=enabled;ns.db=OneCastDB
 for i=1,20 do
  local name=debug.getupvalue(ns.CastKeys,i)
  if name=='db' then debug.setupvalue(ns.CastKeys,i,OneCastDB);break end
 end
 emit('PLAYER_LOGIN')
end
-- Only this hardware-input emulator can execute a secure action. Timers cannot.
function press(key)
 local action=bound(key or '0')
 if action=='INTERACTTARGET' then actions.reel=actions.reel+1;finish();return end
 local f=_G[action:match('^CLICK (.+)$')];assert(f,action)
 for _,down in ipairs({true,false}) do
  if f.scripts.PreClick then f.scripts.PreClick(f,'LeftButton',down) end
  if down==downCast then
   local kind=f:GetAttribute('type')
   if kind=='spell' and f:GetAttribute('spell')=='Pêche' then
    actions.cast=actions.cast+1;begin()
   elseif kind=='macro' then
    local macro=f:GetAttribute('macrotext') or ''
    if macro:find('/stopcasting',1,true) and not combat and (not channel or channel==7620) then
     if channel then finish() end;actions.cast=actions.cast+1;begin()
    elseif macro=='/use TestLure' then actions.lure=actions.lure+1 end
   end
  end
  if f.scripts.PostClick then f.scripts.PostClick(f,'LeftButton',down) end
 end
end
'''


class RecastTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(MOCK)
        load = self.lua.eval("function(s) assert(loadstring(s,'@OneCast.lua'))('OneCast',ns) end")
        load((SOURCE / "OneCast.lua").read_text(encoding="utf-8-sig"))
        self.lua.execute("initialize(true); OneCastDB.quickRecastWindow=2")

    def run_lua(self, code):
        self.lua.execute(code)

    def test_existing_option_off_reels_immediately(self):
        self.run_lua("OneCastDB.quickRecast=false;begin();assert(bound('0')=='INTERACTTARGET');press();assert(actions.reel==1 and actions.cast==0)")

    def test_same_key_recasts_and_window_restarts(self):
        self.run_lua("begin();advance(1.5);press();assert(actions.cast==1 and actions.reel==0);advance(1);assert(bound('0')=='CLICK OneCastQuickRecastButton');advance(1);assert(bound('0')=='INTERACTTARGET');press();assert(actions.reel==1)")

    def test_idle_timers_never_fish(self):
        self.run_lua("begin();advance(20);assert(actions.cast==0 and actions.reel==0);assert(bound('0')=='INTERACTTARGET')")

    def test_cancelled_old_timer_cannot_shorten_new_cast(self):
        self.run_lua("begin();local stale=timers[#timers];advance(1);press();now=102;stale.fn();assert(bound('0')=='CLICK OneCastQuickRecastButton')")

    def test_window_duration_changes_from_cast_start(self):
        self.run_lua("begin();advance(0.5);OneCastDB.quickRecastWindow=0.75;ns.OPTION_CHOICES.quickRecastWindow.onChange();advance(0.25);assert(bound('0')=='INTERACTTARGET')")

    def test_disable_while_line_is_out_restores_reel(self):
        self.run_lua("begin();OneCastDB.quickRecast=false;ns.RefreshQuickRecast();assert(bound('0')=='INTERACTTARGET');advance(3);assert(actions.cast==0)")

    def test_delayed_timer_cannot_recast_after_deadline(self):
        self.run_lua("begin();now=103;press();assert(actions.cast==0);assert(bound('0')=='INTERACTTARGET')")

    def test_other_channel_and_missing_pole_are_never_cancelled(self):
        self.run_lua("begin();channel=123;press();assert(actions.cast==0 and channel==123);begin();pole=false;press();assert(actions.cast==0)")

    def test_stop_and_world_transition_cancel_window(self):
        self.run_lua("begin();finish();advance(3);assert(bound('0')=='CLICK OneCastButton');begin();emit('PLAYER_LEAVING_WORLD');advance(3);assert(bound('0')=='CLICK OneCastButton');assert(not ns.IsFishing());assert(actions.stopped==2)")

    def test_late_stop_from_previous_cast_keeps_new_window(self):
        self.run_lua("channel=7620;emit('UNIT_SPELLCAST_CHANNEL_START','player','old',7620);advance(1);emit('UNIT_SPELLCAST_CHANNEL_START','player','new',7620);emit('UNIT_SPELLCAST_CHANNEL_STOP','player','old',7620);assert(ns.IsFishing());assert(bound('0')=='CLICK OneCastQuickRecastButton');advance(2);assert(bound('0')=='INTERACTTARGET')")

    def test_combat_clears_and_does_not_rearm_window(self):
        self.run_lua("begin();emit('PLAYER_REGEN_DISABLED');combat=true;advance(3);assert(bound('0')=='CLICK OneCastButton');combat=false;emit('PLAYER_REGEN_ENABLED');assert(bound('0')=='INTERACTTARGET')")

    def test_pole_and_controller_keys_follow_same_window(self):
        self.run_lua("OneCastDB.poleKey='NUMPAD0';ns.Controller={Update=function() end,ReelKeys=function() return {'PAD1'} end};begin();assert(bound('NUMPAD0')=='CLICK OneCastQuickRecastButton');assert(bound('PAD1')=='CLICK OneCastQuickRecastButton');advance(2);assert(bound('PAD1')=='INTERACTTARGET')")

    def test_key_up_and_key_down_each_cast_once(self):
        self.run_lua("begin();press();assert(actions.cast==1);downCast=false;press();assert(actions.cast==2)")

    def test_gear_lure_and_normal_cast_path_still_work(self):
        self.run_lua("pole=false;press();assert(actions.equip==1 and actions.cast==0);needLure=true;press();assert(actions.lure==1 and actions.cast==0);press();assert(actions.cast==1)")

    def test_window_is_exposed_as_toggle_and_slider(self):
        self.run_lua("assert(ns.DEFAULTS.quickRecast==false and ns.DEFAULTS.quickRecastWindow==1.5);assert(ns.OPTION_PARENT.quickRecastWindow=='quickRecast');assert(ns.OPTION_CHOICES.quickRecastWindow.min==0.25 and ns.OPTION_CHOICES.quickRecastWindow.max==3)")

    def test_shorter_default_returns_to_reel_at_one_and_half_seconds(self):
        self.run_lua("OneCastDB.quickRecastWindow=ns.DEFAULTS.quickRecastWindow;begin();advance(1.25);assert(bound('0')=='CLICK OneCastQuickRecastButton');advance(0.25);assert(bound('0')=='INTERACTTARGET')")


if __name__ == "__main__":
    unittest.main(verbosity=2)
