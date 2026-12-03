-- Script Hub | Lateral Save & Manual Priority Update
-- Project watermark: SCRIPT-HUB / BLR / LATERAL-SAVE-01
-- Source attribution marker only; it is not a license lock or copy protection.
-- SHA-256 of the distributed file is published separately for integrity checks.
-- Complete V10 engine with staged startup reporting. Use only in authorized environments.
local boot = {stage='Wait for player', ready=false}
local function start()
-- Script Hub | mobile movement and direction verification
-- Native walking + optional WASD + ball ESP. No teleport or speed changes.
-- LucidUI 0.12.x API; guarded startup. No game-specific server calls or anti-cheat bypass.
-- Requires a visible replicated physical ball and manual goal calibration.
-- Test in an authorized environment. Live game compatibility is unverified.
local Players = game:GetService('Players')
local Workspace = game:GetService('Workspace')
local RunService = game:GetService('RunService')
local player = Players.LocalPlayer
if not player then
    local deadline = os.clock() + 15
    repeat task.wait(0.1); player = Players.LocalPlayer until player or os.clock() >= deadline
end
assert(player, 'LocalPlayer unavailable after 15 seconds')
local KEY = '__ECLIPSE_GK_V10'
local MOVE_BIND = 'EclipseGK_V10_Movement'
local env = type(getgenv) == 'function' and getgenv() or _G
for _,oldKey in ipairs({'__ECLIPSE_GK_V2','__ECLIPSE_GK_V3','__ECLIPSE_GK_V4','__ECLIPSE_GK_V5','__ECLIPSE_GK_V6','__ECLIPSE_GK_V7','__ECLIPSE_GK_V8','__ECLIPSE_GK_V9',KEY}) do
    if type(env[oldKey]) == 'function' then pcall(env[oldKey]) end
end
boot.stage = 'Download LucidUI'
local source = game:HttpGet('https://raw.githubusercontent.com/Kyotaah/lucidui/main/dist/lucidui.lua')
assert(type(source) == 'string' and #source > 0, 'Empty LucidUI response')
boot.stage = 'Compile LucidUI'
assert(type(loadstring) == 'function', 'loadstring unavailable')
local loader, compileError = loadstring(source)
assert(type(loader) == 'function', tostring(compileError or 'LucidUI compile failed'))
boot.stage = 'Initialize LucidUI'
local UI = loader()
assert(UI and type(UI.CreateWindow) == 'function', 'LucidUI did not return a window API')
boot.stage = 'Initialize engine'
local cfg = {
    enabled = false, predict = true, centerIdle = true, exact = false,
    name = 'BALL', interval = 0.015, horizon = 1.6, width = 18,
    height = 12, depth = 2, maxDepth = 100, minSpeed = 8,
    deadzone = 1.0, smooth = 0.60, latency = 0.09,
    ballESP = true, espDistance = true, keyboardMove = false,
    slowRadius = 3, diveHold = 0.12,
    autoDive = true, diveTime = 0.50, diveRange = 23,
    cooldown = 0.65, diveKey = 'Q', resume = false,
    acceleration = true, autoRecover = true, maxErrors = 5,
    autoRole = true, preferredTeam = 'any', roleInput = 'mouse', roleScanInterval = 1.0,
    roleRetry = 4, roleMaxAttempts = 2, autoPosition = true, autoStartGK = true,
    autoGoalRange = 38, autoGoalDimensions = true, ballHitbox = true, hitboxPadding = 0.25,
    reachVisual = false, goalVisual = false, pathVisual = true, pathSteps = 16,
    visualInterval = 0.08, manualOverride = true, manualPauseTime = 2.0,
    stuckTimeout = 1.5, angleWeight = 0.55, adaptivePosition = true,
    reachableIntercept = true, reactionBuffer = 0.02, accelerationRate = 18, brakeRate = 24,
    minMoveStrength = 0.25, divePause = 0.35, maxAutoPositionDepth = 28,
    advancedPrediction = true, curvePrediction = true, filterVelocity = true,
    sampleLimit = 8, sampleWindow = 0.16, maxObservedSpeed = 450,
    maxObservedAcceleration = 300, maxFitError = 2.5, observedWeight = 0.75,
    curveWeight = 0.55, velocityResponse = 38, velocityResetThreshold = 20,
    validationHorizon = 0.20, minDiveConfidence = 0.25, checkOcclusion = false,
    useUncertainty = true, diveInput = 'keyboard', diveButtonLabel = 'Inmersión (GK)',
    traceMovement = false, traceJumpSpeed = 60,
    trackAnchoredBall = false, allowPartialBallName = false, allowInvisibleBall = false,
    maxBallSize = 12, minBallSize = 0.15, minBallRoundness = 0.35,
    ballSearchRadius = 500, ballRetentionBonus = 18, ballSwitchMargin = 9,
    minCandidateScore = 40, ballReselectInterval = 0.4, scanGoalPosts = true,
    minGoalWidth = 8, maxGoalWidth = 85, recheckOnTeamChange = true,
    precisionArrival = true, expectedDeceleration = 40, reverseDelay = 0.05,
    reverseStrength = 0.85,
}
local S = {
    alive = true, status = 'Calibration required', goal = nil, ball = nil,
    candidates = {}, connections = {}, history = {}, log = {},
    errors = 0, consecutive = 0, recoveries = 0, ticks = 0,
    lastSearch = -math.huge, lastMove = -math.huge, lastDive = -math.huge,
    lastReport = -math.huge, retryAt = 0, resumePending = false,
    moveTarget = nil, moveVector = Vector3.zero, moving = false, held = {},
    divePressed = nil, diveSerial = 0, diveUntil = 0, esp = nil,
    fps = 0, lastTarget = nil, lastIssued = nil, prediction = nil,
    speed = 0, confidence = 0, selection = '', shots = 0,
    dives = 0, wasThreat = false, lastMessage = '', frame = 0,
}
local function flat(v) return Vector3.new(v.X,0,v.Z) end
local function finite(x) return x == x and math.abs(x) < math.huge end
local function validVector(v) return finite(v.X) and finite(v.Y) and finite(v.Z) end
local function trim(v) return tostring(v):lower():gsub('[^%w]','') end
local function log(level, message)
    local entry = string.format('[%s] %s', level, tostring(message))
    table.insert(S.log,entry)
    if #S.log > 30 then table.remove(S.log,1) end
    if level == 'ERROR' then warn('[Script Hub] '..entry) end
end
-- Persistent menu intent is independent of whether the runtime is safe to run.
local MenuState = {
    requested = false, explicit = false, emergency = false,
    fault = false, phase = 'Waiting', reason = 'Initial selection',
    controls = {}, desired = {}, history = {}, maxHistory = 60,
    revision = 0, transitions = 0, syncErrors = 0, lastSync = 0,
    dirty = true, retryAt = 0, lastResume = 0, sessionPauses = 0,
    keyboardFailed = false, lastReport = '',
    motionRoute='Waiting', motionAlignment=0, motionSpeed=0, motionProbe=nil,
}
function MenuState:record(kind, detail)
    self.revision = self.revision + 1
    table.insert(self.history, {at=os.clock(),kind=kind,detail=tostring(detail)})
    if #self.history > self.maxHistory then table.remove(self.history,1) end
    self.dirty = true
end
function MenuState:setPhase(phase, reason)
    if self.phase == phase and self.reason == reason then return end
    self.phase, self.reason = phase, reason
    self.transitions = self.transitions + 1
    self:record(phase, reason)
end
function MenuState:want(value, source)
    self.requested = value == true
    self.explicit = true
    self.fault = false
    if self.requested then self.emergency = false end
    self:record('Preference', tostring(source)..': '..tostring(self.requested))
end
function MenuState:allowAutomaticStart()
    return not self.emergency and not self.fault and (self.requested or (not self.explicit and cfg.autoStartGK))
end
function MenuState:activated(source)
    if not self:allowAutomaticStart() then return false end
    self.requested = true
    cfg.enabled = true
    S.consecutive=0; S.retryAt=0
    self.lastResume = os.clock()
    self:setPhase('Running', source)
    return true
end
function MenuState:suspend(reason, fault)
    if cfg.enabled then self.sessionPauses=self.sessionPauses+1 end
    cfg.enabled=false
    if fault then self.fault=true end
    self:setPhase(fault and 'Fault' or 'Waiting', reason)
end
function MenuState:stop(reason)
    self:want(false,reason)
    self.emergency=true
    cfg.enabled=false
    self:setPhase('Stopped',reason)
end
function MenuState:attach(key, control, read, write)
    self.controls[key]={control=control,read=read,write=write,updating=false,failures=0}
    self.dirty=true
    return control
end
function MenuState:callback(key,value,fn)
    local item=self.controls[key]
    if item and item.updating then return end
    if type(value)~='boolean' then return end
    fn(value)
    self:record('Option',key..' = '..tostring(value))
end
function MenuState:syncOne(key)
    local item=self.controls[key]
    if not item or not item.control or item.updating then return end
    local expected=item.read()
    local good,actual=pcall(function() return item.control:Get() end)
    if not good then item.failures=item.failures+1; self.syncErrors=self.syncErrors+1; return end
    if actual==expected then return end
    item.updating=true
    local ok,err=pcall(function() item.control:Set(expected) end)
    item.updating=false
    if not ok then
        item.failures=item.failures+1; self.syncErrors=self.syncErrors+1
        if item.failures<=2 then self:record('UI error',key..': '..tostring(err)) end
    end
end
function MenuState:sync(now, force)
    if not force and now-self.lastSync<0.35 then return end
    self.lastSync=now
    for key in pairs(self.controls) do self:syncOne(key) end
    self.dirty=false
end
function MenuState:summary()
    local enabled, total=0,0
    for _,item in pairs(self.controls) do total=total+1; if item.read()==true then enabled=enabled+1 end end
    return string.format('Auto GK requested: %s | Engine: %s\nState: %s | %s\nActive options: %d/%d | Pauses: %d\nUI sync errors: %d | Changes: %d',
        tostring(self.requested), tostring(cfg.enabled), self.phase, self.reason, enabled,total,self.sessionPauses,self.syncErrors,self.revision)
end
function MenuState:recent()
    local lines={}
    for i=math.max(1,#self.history-7),#self.history do
        local e=self.history[i]
        if e then lines[#lines+1]=string.format('%.1f %s: %s',e.at,e.kind,e.detail) end
    end
    return #lines>0 and table.concat(lines,'\n') or 'No state transitions yet'
end
-- Profile and control management. Profiles contain only user-facing preferences;
-- never character references, movement targets, or transient match state.
-- Saving and applying a profile is explicit and local to this script session.
-- A profile cannot clear a latched emergency stop or start the runtime.
MenuState.profileVersion=1
MenuState.profileNames={'A','B','C'}
MenuState.selectedProfile='A'
MenuState.profileStoreKey='__ECLIPSE_GK_V7_PROFILES'
MenuState.profiles={}
MenuState.profileSpecs={}
MenuState.profileMessage='No profile selected'
MenuState.profileWrites=0
MenuState.profileReads=0
MenuState.profileFailures=0
MenuState.profileApplyCount=0
MenuState.profileLastApply=0
MenuState.profileLastChanged={}
MenuState.profileDirty=true
MenuState.controlChecks=0
MenuState.controlRepairs=0
MenuState.controlReadErrors=0
MenuState.controlWriteErrors=0
MenuState.lastAudit={}
MenuState.auditInterval=2.5
MenuState.auditAt=0
MenuState.auditLimit=12
MenuState.auditCursor=1
MenuState.controlKeys={}
MenuState.lastControlSummary=''
MenuState.lastProfileSummary=''
MenuState.uiMetrics={}
MenuState.defaults={}
MenuState.profileHistory={}
MenuState.profileHistoryLimit=24
MenuState.allowProfileMemory=true
MenuState.profileInclude={
    engine={predict=true,centerIdle=true,acceleration=true,interval=true,horizon=true,slowRadius=true,smooth=true,deadzone=true,minSpeed=true,maxDepth=true},
    visuals={ballESP=true,ballHitbox=true,espDistance=true,reachVisual=true,goalVisual=true,pathVisual=true,hitboxPadding=true,pathSteps=true,visualInterval=true},
    movement={keyboardMove=true,manualOverride=true,manualPauseTime=true,accelerationRate=true,brakeRate=true,minMoveStrength=true,stuckTimeout=true,precisionArrival=true,expectedDeceleration=true,reverseDelay=true,reverseStrength=true},
    positioning={width=true,height=true,depth=true,autoGoalDimensions=true,autoGoalRange=true,maxAutoPositionDepth=true,adaptivePosition=true,reachableIntercept=true,angleWeight=true,reactionBuffer=true},
    prediction={advancedPrediction=true,curvePrediction=true,filterVelocity=true,useUncertainty=true,sampleLimit=true,sampleWindow=true,observedWeight=true,curveWeight=true,velocityResponse=true,velocityResetThreshold=true,maxObservedSpeed=true,maxObservedAcceleration=true,maxFitError=true,validationHorizon=true},
    detection={exact=true,name=true,trackAnchoredBall=true,allowPartialBallName=true,allowInvisibleBall=true,maxBallSize=true,minBallSize=true,minBallRoundness=true,ballSearchRadius=true,ballRetentionBonus=true,ballSwitchMargin=true,minCandidateScore=true,ballReselectInterval=true,scanGoalPosts=true,minGoalWidth=true,maxGoalWidth=true,recheckOnTeamChange=true},
    input={diveTime=true,latency=true,diveRange=true,diveHold=true,cooldown=true,diveKey=true,divePause=true,minDiveConfidence=true,checkOcclusion=true,diveButtonLabel=true,roleInput=true,preferredTeam=true,roleRetry=true,roleMaxAttempts=true},
    diagnostics={traceMovement=true,traceJumpSpeed=true,autoRecover=true,resume=true},
}
-- Use a whitelist, not a generic table copy. Never store or restore active mode,
-- role automation, fault latch, or emergency switch through a profile.
function MenuState:groupOf(key)
    for group,keys in pairs(self.profileInclude) do
        if keys[key] then return group end
    end
    return nil
end
function MenuState:finiteNumber(value)
    return type(value)=='number' and value==value and value>-math.huge and value<math.huge
end
function MenuState:validateValue(spec,value)
    if type(spec)~='table' then return false,nil,'No schema' end
    if spec.kind=='boolean' then
        if type(value)~='boolean' then return false,nil,'Expected boolean' end
        return true,value
    elseif spec.kind=='number' then
        if not self:finiteNumber(value) then return false,nil,'Expected finite number' end
        if value<spec.lo-1e-8 or value>spec.hi+1e-8 then return false,nil,'Outside supported range' end
        return true,value
    elseif spec.kind=='string' then
        if type(value)~='string' then return false,nil,'Expected text' end
        if #value<1 or #value>(spec.maxLength or 80) then return false,nil,'Invalid length' end
        if string.find(value,'%c') then return false,nil,'Control character in text' end
        if spec.choices and not spec.choices[value] then return false,nil,'Unsupported choice' end
        return true,value
    end
    return false,nil,'Unknown schema type'
end
function MenuState:registerSpec(id,spec)
    if self.profileSpecs[id] then return false end
    local valid,initial=self:validateValue(spec,spec.read())
    if not valid then return false end
    self.profileSpecs[id]=spec
    self.defaults[id]=initial
    return true
end
function MenuState:registerBoolean(id,group,read,write)
    return self:registerSpec(id,{kind='boolean',group=group,read=read,write=write})
end
function MenuState:registerNumber(id,group,read,write,lo,hi)
    -- Include an existing default if it predates the menu range. Restore only
    -- values within either the declared range or the original default.
    local current=read()
    if not self:finiteNumber(current) then return false end
    return self:registerSpec(id,{kind='number',group=group,read=read,write=write,lo=math.min(lo,current),hi=math.max(hi,current)})
end
function MenuState:registerString(id,group,read,write,choices,maxLength)
    return self:registerSpec(id,{kind='string',group=group,read=read,write=write,choices=choices,maxLength=maxLength or 80})
end
function MenuState:markProfile(action,detail)
    self.profileDirty=true
    self.profileHistory[#self.profileHistory+1]={at=os.clock(),action=action,detail=tostring(detail)}
    if #self.profileHistory>self.profileHistoryLimit then table.remove(self.profileHistory,1) end
end
function MenuState:snapshot(group)
    local values={}
    local invalid={}
    for key,spec in pairs(self.profileSpecs) do
        if not group or group==spec.group then
            local ok,value=pcall(spec.read)
            local valid,normalized=false,nil
            if ok then valid,normalized=self:validateValue(spec,value) end
            if valid then values[key]=normalized else invalid[#invalid+1]=key end
        end
    end
    table.sort(invalid)
    return {version=self.profileVersion,values=values,group=group or 'all'},invalid
end
function MenuState:validateProfile(profile)
    if type(profile)~='table' or profile.version~=self.profileVersion or type(profile.values)~='table' then
        return nil,{'Invalid profile structure or version'}
    end
    local normalized,errors={},{}
    local count=0
    for key,value in pairs(profile.values) do
        count=count+1
        if count>250 then errors[#errors+1]='Profile exceeds maximum size'; break end
        if type(key)~='string' or not self.profileSpecs[key] then
            errors[#errors+1]='Unknown preference: '..tostring(key)
        else
            local valid,v,why=self:validateValue(self.profileSpecs[key],value)
            if valid then normalized[key]=v else errors[#errors+1]=key..': '..why end
        end
    end
    if count==0 then errors[#errors+1]='Empty profile' end
    table.sort(errors)
    if #errors>0 then return nil,errors end
    return {version=self.profileVersion,values=normalized,group=type(profile.group)=='string' and profile.group or 'all'},errors
end
function MenuState:slotName(name)
    if type(name)~='string' then return nil end
    local key=name:upper():match('^%s*([ABC])%s*$')
    return key
end
function MenuState:readProfileStore()
    if not self.allowProfileMemory then return end
    local store=env[self.profileStoreKey]
    if type(store)~='table' or store.version~=self.profileVersion or type(store.slots)~='table' then return end
    for _,slot in ipairs(self.profileNames) do
        if store.slots[slot]~=nil then
            local valid,errors=self:validateProfile(store.slots[slot])
            if valid then self.profiles[slot]=valid else self:markProfile('Rejected',slot..': '..table.concat(errors,'; ')) end
        end
    end
    self.profileReads=self.profileReads+1
    self.profileDirty=true
end
function MenuState:writeProfileStore()
    if not self.allowProfileMemory then return false end
    local copy={version=self.profileVersion,slots={}}
    for _,slot in ipairs(self.profileNames) do
        if self.profiles[slot] then
            local valid=self:validateProfile(self.profiles[slot])
            if valid then copy.slots[slot]=valid end
        end
    end
    env[self.profileStoreKey]=copy
    self.profileWrites=self.profileWrites+1
    return true
end
function MenuState:saveProfile(name,group)
    local slot=self:slotName(name)
    if not slot then return false,'Select A, B or C' end
    local snapshot,invalid=self:snapshot(group)
    if #invalid>0 then return false,'Invalid current preferences: '..table.concat(invalid,', ') end
    local valid,errors=self:validateProfile(snapshot)
    if not valid then return false,table.concat(errors,'; ') end
    self.profiles[slot]=valid
    self:writeProfileStore()
    self:markProfile('Saved',slot..' ('..valid.group..')')
    return true,'Saved profile '..slot
end
function MenuState:compareProfile(profile)
    local valid,errors=self:validateProfile(profile)
    if not valid then return nil,errors end
    local differences={}
    for key,value in pairs(valid.values) do
        local spec=self.profileSpecs[key]
        local previous=spec.read()
        if previous~=value then differences[#differences+1]={key=key,old=previous,new=value,group=spec.group} end
    end
    table.sort(differences,function(a,b) return a.key<b.key end)
    return differences,{}
end
function MenuState:applyProfile(profile)
    local differences,errors=self:compareProfile(profile)
    if not differences then self.profileFailures=self.profileFailures+1; return false,table.concat(errors,'; ') end
    if #differences==0 then return true,'Already matches current preferences' end
    -- Prepare all values before touching configuration. Apply atomically, then
    -- update the UI with guarded silent setters. Roll back if a write throws.
    local applied={}
    for _,difference in ipairs(differences) do
        local spec=self.profileSpecs[difference.key]
        local ok,err=pcall(spec.write,difference.new)
        if not ok then
            for i=#applied,1,-1 do
                local rollback=applied[i]
                pcall(self.profileSpecs[rollback.key].write,rollback.old)
            end
            self.profileFailures=self.profileFailures+1
            self:markProfile('Apply failed',difference.key)
            return false,'Rolled back: '..tostring(err)
        end
        applied[#applied+1]=difference
    end
    self.profileApplyCount=self.profileApplyCount+1
    self.profileLastApply=os.clock()
    self.profileLastChanged=differences
    self:markProfile('Applied',#differences..' preferences')
    self:record('Profile','Applied '..#differences..' preferences')
    self:sync(os.clock(),true)
    return true,string.format('Applied %d preferences; activation switches unchanged',#differences)
end
function MenuState:loadProfile(name)
    local slot=self:slotName(name)
    if not slot or not self.profiles[slot] then return false,'Profile is empty' end
    return self:applyProfile(self.profiles[slot])
end
function MenuState:deleteProfile(name)
    local slot=self:slotName(name)
    if not slot then return false,'Select A, B or C' end
    self.profiles[slot]=nil
    self:writeProfileStore()
    self:markProfile('Deleted',slot)
    return true,'Deleted profile '..slot
end
function MenuState:restoreDefaults(group)
    local values={}
    for key,value in pairs(self.defaults) do
        if not group or self.profileSpecs[key].group==group then values[key]=value end
    end
    return self:applyProfile({version=self.profileVersion,values=values,group=group or 'all'})
end
function MenuState:countValues(values)
    local n=0
    for _ in pairs(values or {}) do n=n+1 end
    return n
end
function MenuState:profileSummary()
    local lines={string.format('Selected: %s | %d supported preferences',self.selectedProfile,self:countValues(self.profileSpecs))}
    for _,slot in ipairs(self.profileNames) do
        local p=self.profiles[slot]
        lines[#lines+1]=p and string.format('%s: %d preferences (%s)',slot,self:countValues(p.values),p.group) or slot..': Empty'
    end
    lines[#lines+1]=string.format('Saved to session: %d | Applied: %d | Errors: %d',self.profileWrites,self.profileApplyCount,self.profileFailures)
    lines[#lines+1]=self.profileMessage
    return table.concat(lines,'\n')
end
function MenuState:previewProfile(name)
    local p=self.profiles[self:slotName(name) or '']
    if not p then return 'Empty slot' end
    local differences,errors=self:compareProfile(p)
    if not differences then return table.concat(errors,'\n') end
    local lines={string.format('%d preferences would change:',#differences)}
    for i=1,math.min(12,#differences) do
        local d=differences[i]
        lines[#lines+1]=string.format('%s: %s -> %s',d.key,tostring(d.old),tostring(d.new))
    end
    if #differences>12 then lines[#lines+1]=string.format('+ %d more',#differences-12) end
    return table.concat(lines,'\n')
end
function MenuState:profileHistoryText()
    local lines={}
    for i=math.max(1,#self.profileHistory-9),#self.profileHistory do
        local row=self.profileHistory[i]
        if row then lines[#lines+1]=string.format('%.1f %s | %s',row.at,row.action,row.detail) end
    end
    return #lines>0 and table.concat(lines,'\n') or 'No profile events yet'
end
-- Registry wrappers. Every managed toggle gets a unique namespace and a typed
-- preference schema. Sliders retain their native units and use tolerance to
-- avoid continuous writes from floating-point representation differences.
function MenuState:bindBool(section,label,id,read,write,group)
    local object=section:CreateToggle({Name=label,Flag='E7_'..id,CurrentValue=read(),Callback=function(v)
        self:callback(id,v,write)
    end})
    if group then self:registerBoolean(id,group,read,write) end
    return self:attach(id,object,read,write)
end
function MenuState:bindSlider(section,label,id,read,write,lo,hi,step,scale,group)
    scale=scale or 1
    local initial=read()*scale
    local rangeLo,rangeHi=math.min(initial,lo),math.max(initial,hi)
    local object=section:CreateSlider({Name=label,Flag='E7_'..id,Range={rangeLo,rangeHi},Increment=step,CurrentValue=initial,Callback=function(v)
        local entry=self.controls[id]
        if entry and entry.updating then return end
        if not self:finiteNumber(v) or v<rangeLo-1e-7 or v>rangeHi+1e-7 then return end
        write(v/scale)
        self:record('Preference',id..' = '..tostring(v))
    end})
    if group then self:registerNumber(id,group,read,write,rangeLo/scale,rangeHi/scale) end
    local result=self:attach(id,object,function() return read()*scale end,function(v) write(v/scale) end)
    self.controls[id].tolerance=math.max(0.000001,step*0.501)
    self.controls[id].kind='number'
    return result
end
-- Extend the synchronizer with numeric tolerance and per-control audit metrics.
function MenuState:equivalent(a,b,tolerance)
    if a==b then return true end
    if type(a)=='number' and type(b)=='number' then return self:finiteNumber(a) and self:finiteNumber(b) and math.abs(a-b)<=(tolerance or 0.000001) end
    return false
end
function MenuState:syncOne(key)
    local item=self.controls[key]
    if not item or not item.control or item.updating then return end
    local metric=self.uiMetrics[key]
    if not metric then metric={checks=0,repairs=0,errors=0,last='Waiting'}; self.uiMetrics[key]=metric end
    metric.checks=metric.checks+1
    self.controlChecks=self.controlChecks+1
    local expectedOk,expected=pcall(item.read)
    local good,actual=pcall(function() return item.control:Get() end)
    if not expectedOk or not good then
        item.failures=item.failures+1; self.syncErrors=self.syncErrors+1
        self.controlReadErrors=self.controlReadErrors+1; metric.errors=metric.errors+1; metric.last='Read failure'
        return
    end
    if self:equivalent(actual,expected,item.tolerance) then metric.last='In sync'; return end
    item.updating=true
    local ok,err=pcall(function() item.control:Set(expected) end)
    item.updating=false
    if ok then
        self.controlRepairs=self.controlRepairs+1; metric.repairs=metric.repairs+1; metric.last='Updated'
    else
        item.failures=item.failures+1; self.syncErrors=self.syncErrors+1
        self.controlWriteErrors=self.controlWriteErrors+1; metric.errors=metric.errors+1; metric.last='Setter failed'
        if item.failures<=2 then self:record('UI error',key..': '..tostring(err)) end
    end
end
function MenuState:rebuildControlKeys()
    local keys={}
    for key in pairs(self.controls) do keys[#keys+1]=key end
    table.sort(keys)
    self.controlKeys=keys
    self.auditCursor=1
end
function MenuState:sync(now,force)
    if not force and now-self.lastSync<0.35 then return end
    self.lastSync=now
    if #self.controlKeys~=self:countValues(self.controls) then self:rebuildControlKeys() end
    if force then
        for _,key in ipairs(self.controlKeys) do self:syncOne(key) end
    else
        -- Check the primary toggles immediately; distribute secondary controls
        -- across subsequent refreshes so mobile frames are not saturated.
        for _,key in ipairs({'autoGK','autoDive','ballESP','ballHitbox','autoRole','autoPosition','pathVisual','keyboardMove'}) do self:syncOne(key) end
        local count=math.min(self.auditLimit,#self.controlKeys)
        for _=1,count do
            if self.auditCursor>#self.controlKeys then self.auditCursor=1 end
            self:syncOne(self.controlKeys[self.auditCursor]); self.auditCursor=self.auditCursor+1
        end
    end
    self.dirty=false
end
function MenuState:auditReport()
    local lines={string.format('Managed controls: %d',#self.controlKeys),string.format('Checks: %d | Corrected displays: %d',self.controlChecks,self.controlRepairs),string.format('Read errors: %d | Write errors: %d',self.controlReadErrors,self.controlWriteErrors)}
    local problems={}
    for key,metric in pairs(self.uiMetrics) do
        if metric.errors>0 or metric.repairs>0 then problems[#problems+1]={key=key,metric=metric} end
    end
    table.sort(problems,function(a,b)
        if a.metric.errors~=b.metric.errors then return a.metric.errors>b.metric.errors end
        return a.metric.repairs>b.metric.repairs
    end)
    for i=1,math.min(#problems,8) do
        local p=problems[i]
        lines[#lines+1]=string.format('%s: %d updates / %d errors (%s)',p.key,p.metric.repairs,p.metric.errors,p.metric.last)
    end
    if #problems==0 then lines[#lines+1]='No inconsistencies recorded' end
    return table.concat(lines,'\n')
end
function MenuState:resetAudit()
    self.uiMetrics={}
    self.controlChecks=0; self.controlRepairs=0; self.controlReadErrors=0; self.controlWriteErrors=0
    self.syncErrors=0
    for _,item in pairs(self.controls) do item.failures=0 end
    self:record('Diagnostics','Audit counters reset')
end
-- Profile tests exercise validation, mutation isolation and error rejection in
-- an independent object. They never call Roblox movement or modify live cfg.
function MenuState:profileTests()
    local passed,total,failures=0,0,{}
    local function check(label,value)
        total=total+1
        if value then passed=passed+1 else failures[#failures+1]=label end
    end
    local boolSpec={kind='boolean'}
    for _,value in ipairs({true,false,0,1,'true','false',{},function() end}) do
        local valid=self:validateValue(boolSpec,value)
        check('Boolean type validation',valid==(type(value)=='boolean'))
    end
    local numberSpec={kind='number',lo=0,hi=1}
    for _,test in ipairs({{-1,false},{0,true},{0.25,true},{0.5,true},{1,true},{1.01,false},{math.huge,false},{-math.huge,false},{0/0,false},{'0.2',false},{true,false}}) do
        local valid=self:validateValue(numberSpec,test[1])
        check('Number range validation',valid==test[2])
    end
    local stringSpec={kind='string',maxLength=8,choices={auto=true,touch=true,keyboard=true}}
    for _,test in ipairs({{'auto',true},{'touch',true},{'keyboard',true},{'mouse',false},{'',false},{'a\nb',false},{'aaaaaaaaa',false},{false,false}}) do
        local valid=self:validateValue(stringSpec,test[1])
        check('String validation',valid==test[2])
    end
    for _,test in ipairs({{'A','A'},{'b','B'},{' c ','C'},{'D',false},{'AB',false},{'',false},{false,false}}) do
        check('Slot identifier',(self:slotName(test[1]) or false)==test[2])
    end
    local current={a=true,b=0.3,c='auto'}
    local isolated=setmetatable({profileVersion=1,profileSpecs={},defaults={},profiles={},profileHistory={},profileHistoryLimit=10,profileFailures=0,profileApplyCount=0,profileLastChanged={},history={},maxHistory=10,revision=0,controls={},controlKeys={},lastSync=0,allowProfileMemory=false},{__index=self})
    isolated:registerBoolean('a','test',function() return current.a end,function(v) current.a=v end)
    isolated:registerNumber('b','test',function() return current.b end,function(v) current.b=v end,0,1)
    isolated:registerString('c','test',function() return current.c end,function(v) current.c=v end,{auto=true,touch=true},8)
    local snapshot=isolated:snapshot()
    check('Snapshot contains all preferences',isolated:countValues(snapshot.values)==3)
    snapshot.values.a=false
    check('Snapshot does not mutate live value',current.a==true)
    local valid=isolated:validateProfile(snapshot)
    check('Valid profile accepted',valid~=nil)
    valid.values.b=0.8
    check('Validation result does not alias original',snapshot.values.b==0.3)
    local bad=isolated:validateProfile({version=2,values={a=true}})
    check('Version mismatch rejected',bad==nil)
    bad=isolated:validateProfile({version=1,values={enabled=true}})
    check('Unknown activation key rejected',bad==nil)
    bad=isolated:validateProfile({version=1,values={b=2}})
    check('Invalid number rejected',bad==nil)
    bad=isolated:validateProfile({version=1,values={c='bad'}})
    check('Invalid choice rejected',bad==nil)
    bad=isolated:validateProfile({version=1,values={}})
    check('Empty profile rejected',bad==nil)
    local changes=isolated:compareProfile(valid)
    check('Diff reports changed fields',changes and #changes==2)
    local ok=isolated:applyProfile(valid)
    check('Profile applies validated values',ok and current.a==false and current.b==0.8 and current.c=='auto')
    local restored=isolated:restoreDefaults()
    check('Defaults restore original values',restored and current.a==true and current.b==0.3 and current.c=='auto')
    isolated.profileSpecs.b.write=function() error('Synthetic failure') end
    local result=isolated:applyProfile({version=1,values={a=false,b=0.9}})
    check('Write failure rejected',result==false)
    check('Earlier successful write rolled back',current.a==true)
    for _,test in ipairs({{0.1,0.1,true},{0.1,0.10000001,true},{0.1,0.2,false},{true,true,true},{true,false,false},{'x','x',true},{'x','y',false}}) do
        check('Control equivalence',self:equivalent(test[1],test[2])==test[3])
    end
    local report=string.format('Profile checks: %d/%d passed',passed,total)
    if #failures>0 then report=report..' | '..table.concat(failures,', ') end
    return report,passed,total
end
-- END PROFILE MODULE

local function notify(title,message)
    pcall(function() UI:Notify({Title=title,Message=tostring(message),Duration=4}) end)
end
local function bind(signal, fn)
    local conn = signal:Connect(fn)
    table.insert(S.connections,conn)
    return conn
end
local function character()
    local c = player.Character
    if not c then return nil end
    local root = c:FindFirstChild('HumanoidRootPart')
    local hum = c:FindFirstChildOfClass('Humanoid')
    if root and hum and hum.Health > 0 then return root,hum end
end
-- Input is optional. Continuous native locomotion is the mobile default.
local function sendKey(key, down)
    return pcall(function()
        game:GetService('VirtualInputManager'):SendKeyEvent(down,key,false,game)
    end)
end
local function releaseMovementKeys()
    for key in pairs(S.held) do sendKey(key,false) end
    S.held={}
end
local function releaseDive()
    S.diveSerial=S.diveSerial+1
    if S.divePressed then sendKey(S.divePressed,false); S.divePressed=nil end
    S.diveUntil=0
end
local function stopMove()
    local wasMoving=S.moving or S.moveTarget~=nil
    S.moveTarget=nil; S.moveVector=Vector3.zero; S.moving=false
    S.lastIssued=nil; S.lastTarget=nil
    MenuState.motionProbe=nil
    releaseMovementKeys()
    local root,hum=character()
    if wasMoving and root and hum then pcall(function() hum:Move(Vector3.zero,false) end) end
end
local function destroyESP()
    if not S.esp then return end
    for _,obj in ipairs({S.esp.highlight,S.esp.gui}) do pcall(function() obj:Destroy() end) end
    S.esp=nil
end
local function updateESP(ball,root)
    if not cfg.ballESP or not S.goal or not ball or not ball:IsDescendantOf(Workspace) then destroyESP(); return end
    if not S.esp or S.esp.ball~=ball then
        destroyESP()
        local h=Instance.new('Highlight')
        h.Name='EclipseBallHighlight'; h.Adornee=ball
        h.FillColor=Color3.fromRGB(90,255,120); h.OutlineColor=Color3.fromRGB(255,255,255)
        h.FillTransparency=0.35; h.OutlineTransparency=0
        h.DepthMode=Enum.HighlightDepthMode.AlwaysOnTop; h.Parent=ball
        local gui=Instance.new('BillboardGui')
        gui.Name='EclipseBallLabel'; gui.Adornee=ball; gui.AlwaysOnTop=true
        gui.Size=UDim2.fromOffset(132,40); gui.StudsOffset=Vector3.new(0,3,0)
        gui.Parent=player:FindFirstChildOfClass('PlayerGui') or player
        local label=Instance.new('TextLabel'); label.Size=UDim2.fromScale(1,1)
        label.BackgroundTransparency=1; label.TextColor3=Color3.fromRGB(130,255,160)
        label.TextStrokeTransparency=0.25; label.Font=Enum.Font.GothamBold; label.TextSize=15
        label.Parent=gui
        S.esp={ball=ball,highlight=h,gui=gui,label=label}
    end
    S.esp.label.Text=cfg.espDistance and root and string.format('BALL | %.0f studs',(ball.Position-root.Position).Magnitude) or 'BALL'
end
local function resetTracking()
    destroyESP()
    S.ball = nil
    S.history = {}
    S.prediction = nil
    S.confidence = 0
    S.speed = 0
    S.wasThreat = false
    S.lastSearch = -math.huge
    S.lastTarget = nil
end
local function nameScore(part)
    if not part:IsA('BasePart') or part.Anchored then return 0 end
    local parent = part.Parent
    if not parent or part:FindFirstAncestorOfClass('Accessory') then return 0 end
    local model = part:FindFirstAncestorOfClass('Model')
    if model and model:FindFirstChildOfClass('Humanoid') then return 0 end
    local a,b,w = trim(part.Name),trim(parent.Name),trim(cfg.name)
    if w ~= '' and (a == w or b == w) then return 100 end
    if cfg.exact then return 0 end
    if a == 'football' or a == 'soccerball' or b == 'football' or b == 'soccerball' then return 95 end
    if a == 'ball' or b == 'ball' then return 85 end
    if a == 'gameball' or b == 'gameball' or a == 'matchball' or b == 'matchball' then return 80 end
    if w ~= '' and (#w >= 4) and (a:find(w,1,true) or b:find(w,1,true)) then return 60 end
    return 0
end
local function consider(part)
    if part:IsA('BasePart') and nameScore(part)>0 then S.candidates[part]=true end
end
local function rebuild()
    local fresh = {}
    for _,p in ipairs(Workspace:GetDescendants()) do
        if p:IsA('BasePart') and nameScore(p)>0 then fresh[p]=true end
    end
    S.candidates = fresh
    S.lastSearch = -math.huge
end
local function chooseBall(now, origin)
    if S.ball and S.ball:IsDescendantOf(Workspace) and nameScore(S.ball)>0 and now-S.lastSearch<0.4 then
        return S.ball
    end
    if now-S.lastSearch<0.4 then return S.ball and S.ball:IsDescendantOf(Workspace) and S.ball or nil end
    S.lastSearch = now
    local best, bestScore = nil,-math.huge
    for p in pairs(S.candidates) do
        if not p:IsDescendantOf(Workspace) or nameScore(p)==0 then
            S.candidates[p]=nil
        else
            local distance = (p.Position-origin).Magnitude
            if distance < 500 then
                local score = nameScore(p) - distance*0.05
                local size = p.Size
                if math.max(size.X,size.Y,size.Z)<=10 then score=score+8 end
                if p.AssemblyLinearVelocity.Magnitude>2 then score=score+12 end
                if p==S.ball then score=score+14 end
                if score>bestScore then best,bestScore=p,score end
            end
        end
    end
    if best~=S.ball then
        S.history = {}; S.wasThreat = false; S.lastTarget = nil
        if best then log('INFO','Tracking '..best:GetFullName()) end
    end
    S.ball = best
    S.selection = best and best:GetFullName() or ''
    return best
end
-- Least-squares velocity estimation, using a bounded sample buffer.
local function fitVelocity(history)
    local n = #history
    if n<2 then return nil end
    local origin = history[1].t
    local sumT,sumTT,sumP,sumTP=0,0,Vector3.zero,Vector3.zero
    for _,sample in ipairs(history) do
        local t=sample.t-origin
        sumT=sumT+t; sumTT=sumTT+t*t
        sumP=sumP+sample.p; sumTP=sumTP+sample.p*t
    end
    local denom=n*sumTT-sumT*sumT
    if denom<0.000001 then return nil end
    return (sumTP*n-sumP*sumT)/denom
end
local function track(ball,now)
    local p=ball.Position
    local raw=ball.AssemblyLinearVelocity
    if not validVector(p) then error('Invalid ball position') end
    if not validVector(raw) then raw=Vector3.zero end
    local last=S.history[#S.history]
    if last and (now-last.t>0.6 or (p-last.p).Magnitude>100) then
        S.history={}; last=nil
    end
    if not last or now-last.t>=0.015 then
        table.insert(S.history,{t=now,p=p,v=raw})
    end
    while #S.history>8 or (#S.history>1 and now-S.history[1].t>0.28) do table.remove(S.history,1) end
    local fitted=fitVelocity(S.history)
    local velocity=raw
    if fitted and validVector(fitted) then
        if raw.Magnitude<1 and fitted.Magnitude>2 then velocity=fitted
        elseif (raw-fitted).Magnitude<math.max(20,raw.Magnitude*0.8) then velocity=raw:Lerp(fitted,0.35) end
    end
    S.confidence=math.min(1,#S.history/5)
    local acceleration=Vector3.zero
    if cfg.acceleration and #S.history>=4 then
        local first=S.history[1]
        local dt=now-first.t
        if dt>0.06 then
            local observed=(raw-first.v)/dt
            if validVector(observed) and flat(observed).Magnitude<180 then
                acceleration=flat(observed)*0.3
            end
        end
    end
    if p.Y>S.goal.center.Y+3 and math.abs(velocity.Y)>2 then
        acceleration=acceleration+Vector3.new(0,-Workspace.Gravity,0)
    end
    S.speed=velocity.Magnitude
    return p,velocity,acceleration
end
-- Find the crossing of the plane of the goal, not just the ball's next location.
local function crossing(p,v,a,goal,maxTime)
    local d=(p-goal.center):Dot(goal.forward)
    local speed=v:Dot(goal.forward)
    local acc=a:Dot(goal.forward)
    if d<=0 or speed>=-cfg.minSpeed then return nil end
    local t
    if math.abs(acc)<0.001 then t=-d/speed
    else
        local discriminant=speed*speed-2*acc*d
        if discriminant<0 then return nil end
        local sq=math.sqrt(discriminant)
        local t1,t2=(-speed-sq)/acc,(-speed+sq)/acc
        if t1>0 then t=t1 end
        if t2>0 and (not t or t2<t) then t=t2 end
    end
    if not t or t>maxTime or t<=0 then return nil end
    local hit=p+v*t+a*(0.5*t*t)
    if not validVector(hit) then return nil end
    local rel=hit-goal.center
    return {time=t,point=hit,x=rel:Dot(goal.right),y=rel.Y}
end
local function calibrate()
    local root=character()
    if not root then notify('Calibration','Character unavailable'); return end
    local forward=flat(root.CFrame.LookVector)
    if forward.Magnitude<0.01 then return end
    forward=forward.Unit
    S.goal={center=root.Position,forward=forward,right=forward:Cross(Vector3.yAxis).Unit}
    resetTracking(); rebuild(); S.status='Calibrated'
    log('INFO','Goal calibrated')
    notify('Goal calibrated','Center saved. Face the field before calibrating.')
end
-- Compute a destination separately from frame-by-frame locomotion.
local function moveTo(root,hum,target,now)
    local last=S.lastTarget
    if last then target=last:Lerp(target,cfg.smooth) end
    S.lastTarget=target; S.moveTarget=target
end
local function applyKeyboard(direction)
    local cam=Workspace.CurrentCamera
    if not cam then releaseMovementKeys(); return false end
    local f=flat(cam.CFrame.LookVector); local r=flat(cam.CFrame.RightVector)
    if f.Magnitude<0.01 or r.Magnitude<0.01 then releaseMovementKeys(); return false end
    local x,z=direction:Dot(r.Unit),direction:Dot(f.Unit)
    local axes={{Enum.KeyCode.W,z},{Enum.KeyCode.S,-z},{Enum.KeyCode.D,x},{Enum.KeyCode.A,-x}}
    for _,pair in ipairs(axes) do
        local key,val=pair[1],pair[2]
        local want=val>(S.held[key] and 0.18 or 0.36)
        if want and not S.held[key] then
            local ok=sendKey(key,true)
            if not ok then releaseMovementKeys(); return false end
            S.held[key]=true
        elseif not want and S.held[key] then sendKey(key,false); S.held[key]=nil end
    end
    return true
end
-- V4 extensions: role selection, geometric goal discovery, local visual diagnostics.
-- Role selection uses only a visible, unambiguous UI button and normal input.
-- The visual hitbox is a local drawing. It never changes the ball or game collision.
local UIS=game:GetService('UserInputService')
if UIS.TouchEnabled then cfg.roleInput='touch' end
local GuiService=game:GetService('GuiService')
local CollectionService=game:GetService('CollectionService')
local X={roleStatus='Waiting for selection screen',goalStatus='Not calibrated',
    roleScanAt=0,roleAttemptAt=-math.huge,roleAttempts=0,roleCandidate=nil,
    roleSelectedAt=-math.huge,roleWasVisible=false,roleHistory={},
    goalScanAt=0,goalCandidates={},goalChoice=nil,goalSource='',goalRejected={},
    autoGoalPending=true,lastCharacterAt=os.clock(),manualUntil=0,
    visuals={},trajectory={},lastVisual=0,shotHistory={},activeShot=nil,
    lastTargetMode='Idle',lastDistance=0,stuckSince=nil,stuckCount=0,
    lastRoot=nil,previousTarget=nil,moveCheckAt=0,roleButtonPath='',
    frameErrors=0,metrics={},startTime=os.clock(),matchTeam=nil,
    lastGoalRefresh=0,goalPreview=nil,pressedMouse=false,pressedTouch=false}
local function safe(fn,...)
    local result={pcall(fn,...)}
    if not result[1] then return nil,tostring(result[2]) end
    return result[2],result[3],result[4]
end
local function pushLimited(t,v,n)
    table.insert(t,v)
    while #t>n do table.remove(t,1) end
end
local function normalizedWords(v)
    return tostring(v or ''):lower():gsub('<[^>]->',''):gsub('[^%w]+',' '):gsub('^%s+',''):gsub('%s+$','')
end
local function isGKLabel(v)
    local s=normalizedWords(v)
    return s=='gk' or s=='g k' or s=='goalkeeper' or s=='goal keeper' or s=='goalie' or s=='portero' or s=='arquero'
end
local function isOtherPosition(v)
    local s=normalizedWords(v)
    return s=='cf' or s=='c f' or s=='cm' or s=='c m' or s=='lw' or s=='l w' or s=='rw' or s=='r w' or s=='st' or s=='striker'
end
local function sameRoleText(v)
    if isGKLabel(v) then return true end
    local s=normalizedWords(v)
    return s=='home gk' or s=='away gk' or s=='blue gk' or s=='red gk' or s=='gk home' or s=='gk away' or s=='gk blue' or s=='gk red'
end
local function guiShown(obj)
    if not obj or not obj:IsA('GuiObject') or not obj.Visible then return false end
    local p=obj
    while p do
        if p:IsA('GuiObject') and not p.Visible then return false end
        if p:IsA('LayerCollector') and not p.Enabled then return false end
        if p==player:FindFirstChildOfClass('PlayerGui') then break end
        p=p.Parent
    end
    if not p then return false end
    local size=obj.AbsoluteSize
    local pos=obj.AbsolutePosition
    local cam=Workspace.CurrentCamera
    if not cam then return false end
    local viewport=cam.ViewportSize
    return size.X>=8 and size.Y>=8 and pos.X+size.X>0 and pos.Y+size.Y>0 and pos.X<viewport.X and pos.Y<viewport.Y
end
local function closestButton(obj)
    local p=obj
    for _=1,6 do
        if not p then return nil end
        if p:IsA('GuiButton') then return p end
        if p:IsA('LayerCollector') then return nil end
        p=p.Parent
    end
end
local function guiText(obj)
    if obj:IsA('TextLabel') or obj:IsA('TextButton') then return obj.Text end
    return ''
end
local function roleContext(button)
    local p=button.Parent
    local context=0
    for _=1,5 do
        if not p or not p:IsA('GuiObject') then break end
        local name=normalizedWords(p.Name)
        if name:find('position',1,true) or name:find('formation',1,true) or name:find('team select',1,true) or name:find('spawn',1,true) then context=context+2 end
        local descendants=p:GetDescendants()
        if #descendants<=300 then
            local others={}
            for _,d in ipairs(descendants) do
                if d:IsA('GuiObject') and guiShown(d) then
                    local txt=guiText(d)
                    if isOtherPosition(txt) then others[normalizedWords(txt)]=true end
                    if isOtherPosition(d.Name) then others[normalizedWords(d.Name)]=true end
                end
            end
            local count=0
            for _ in pairs(others) do count=count+1 end
            if count>=2 then return context+6 end
        end
        p=p.Parent
    end
    return context
end
local function roleTeam(button)
    local p=button
    for _=1,6 do
        if not p then break end
        local name=normalizedWords(p.Name..' '..guiText(p))
        for _,word in ipairs({'home','away','blue','red'}) do
            if name:find(word,1,true) then return word end
        end
        p=p.Parent
    end
    return nil
end
local function roleUnavailable(button)
    if not button.Active or not button.Visible then return true end
    local interactable=safe(function() return button.Interactable end)
    if interactable==false then return true end
    local attrs=button:GetAttributes()
    for k,v in pairs(attrs) do
        local name=normalizedWords(k)
        if (name=='occupied' or name=='taken' or name=='locked' or name=='disabled') and v==true then return true end
        if (name=='available' or name=='enabled') and v==false then return true end
    end
    local descendants=button:GetDescendants()
    for _,d in ipairs(descendants) do
        if d:IsA('GuiObject') and guiShown(d) then
            local txt=normalizedWords(guiText(d))
            if txt=='occupied' or txt=='taken' or txt=='locked' or txt=='full' or txt=='unavailable' then return true end
        end
    end
    return false
end
local function detectRoleButton()
    local pg=player:FindFirstChildOfClass('PlayerGui')
    if not pg then return nil,'PlayerGui unavailable' end
    local candidates,seen={},{}
    local inspected=0
    for _,obj in ipairs(pg:GetDescendants()) do
        inspected=inspected+1
        if inspected>9000 then break end
        if obj:IsA('GuiObject') and guiShown(obj) and (sameRoleText(guiText(obj)) or sameRoleText(obj.Name)) then
            local b=closestButton(obj)
            if b and not seen[b] and guiShown(b) and not roleUnavailable(b) then
                seen[b]=true
                local context=roleContext(b)
                if context>=4 then
                    local team=roleTeam(b)
                    local score=context+((cfg.preferredTeam~='any' and team==cfg.preferredTeam) and 20 or 0)
                    if cfg.preferredTeam=='any' or team==cfg.preferredTeam then
                        table.insert(candidates,{button=b,score=score,team=team or 'unknown'})
                    end
                end
            end
        end
    end
    table.sort(candidates,function(a,b) return a.score>b.score end)
    if #candidates==0 then return nil,'No verified free GK button' end
    if #candidates>1 and candidates[1].score==candidates[2].score then
        if cfg.preferredTeam~='any' then return nil,'Multiple matching positions; choose manually' end
        -- Choosing either explicitly visible free GK is allowed by Any team.
        table.sort(candidates,function(a,b)
            if a.score~=b.score then return a.score>b.score end
            return a.button.AbsolutePosition.X<b.button.AbsolutePosition.X
        end)
    end
    return candidates[1],string.format('%d eligible GK position(s)',#candidates)
end
local function releasePointer()
    if X.pressedMouse then
        local p=X.pressedMouse; X.pressedMouse=false
        pcall(function() game:GetService('VirtualInputManager'):SendMouseButtonEvent(p.X,p.Y,0,false,game,0) end)
    end
    if X.pressedTouch then
        local p=X.pressedTouch; X.pressedTouch=false
        pcall(function() game:GetService('VirtualInputManager'):SendTouchEvent(0,Enum.UserInputState.End,p.X,p.Y) end)
    end
end
local function roleClick(candidate)
    if not candidate or not candidate.button or not guiShown(candidate.button) or roleUnavailable(candidate.button) then return false,'Button no longer available' end
    local b=candidate.button
    local position=b.AbsolutePosition+b.AbsoluteSize/2
    local vim=safe(function() return game:GetService('VirtualInputManager') end)
    if not vim then return false,'Virtual input unavailable' end
    local inset=safe(function() return GuiService:GetGuiInset() end)
    local screen=b:FindFirstAncestorOfClass('ScreenGui')
    if inset and screen and not screen.IgnoreGuiInset then position=position+inset end
    local function mouse()
        X.pressedMouse=position
        vim:SendMouseButtonEvent(position.X,position.Y,0,true,game,0)
        vim:SendMouseButtonEvent(position.X,position.Y,0,false,game,0)
        X.pressedMouse=false
    end
    local function touch()
        X.pressedTouch=position
        vim:SendTouchEvent(0,Enum.UserInputState.Begin,position.X,position.Y)
        vim:SendTouchEvent(0,Enum.UserInputState.End,position.X,position.Y)
        X.pressedTouch=false
    end
    local ok,err
    if cfg.roleInput=='touch' then ok,err=pcall(touch) else ok,err=pcall(mouse) end
    if not ok then releasePointer(); return false,tostring(err) end
    return true,'Input sent; waiting for game to accept'
end
local function roleTick(now,force)
    if UIS:GetFocusedTextBox() then return end
    if not force and not cfg.autoRole then return end
    if not force and now-X.roleScanAt<cfg.roleScanInterval then return end
    X.roleScanAt=now
    local candidate,why=detectRoleButton()
    X.roleCandidate=candidate
    if not candidate then
        if X.roleWasVisible then X.roleWasVisible=false; X.roleAttempts=0 end
        X.roleStatus=why; return
    end
    if not X.roleWasVisible then X.roleWasVisible=true; X.roleAttempts=0 end
    X.roleButtonPath=candidate.button:GetFullName()
    X.roleStatus=why..' | '..candidate.team
    if now-X.roleAttemptAt<cfg.roleRetry or X.roleAttempts>=cfg.roleMaxAttempts then return end
    X.roleAttemptAt=now; X.roleAttempts=X.roleAttempts+1
    local ok,message=roleClick(candidate)
    X.roleStatus=message
    pushLimited(X.roleHistory,{time=now,ok=ok,text=message,path=X.roleButtonPath},12)
    if ok then
        X.roleSelectedAt=now; X.autoGoalPending=true
        log('INFO','GK role selection input sent ('..candidate.team..')')
    else log('ERROR','GK selection: '..message) end
end
-- Goal discovery: use only well-named replicated structures, never spawn teleports.
local function goalNameScore(name)
    local s=normalizedWords(name)
    if s=='goal' or s=='goalpost' or s=='goal post' or s=='soccer goal' or s=='football goal' or s=='porteria' then return 100 end
    if s=='net' or s=='goal net' or s=='goalnet' then return 55 end
    if s:find('goalkeeper',1,true) or s:find('goal keeper',1,true) or s:find('celebration',1,true) or s:find('score',1,true) then return 0 end
    if s:find('goal',1,true) and (s:find('home',1,true) or s:find('away',1,true) or s:find('blue',1,true) or s:find('red',1,true) or s:find('post',1,true) or s:match('%d')) then return 90 end
    if s:find('goal',1,true) and s:find('net',1,true) then return 70 end
    return 0
end
local function fieldCenter()
    local best,bestArea
    for _,p in ipairs(Workspace:GetDescendants()) do
        if p:IsA('BasePart') and p.Anchored then
            local n=normalizedWords(p.Name)
            if n=='pitch' or n=='field' or n=='soccer field' or n=='football field' or n=='grass' then
                local area=p.Size.X*p.Size.Z
                if p.Size.X>=50 and p.Size.Z>=35 and (not bestArea or area>bestArea) then best,bestArea=p,area end
            end
        end
    end
    return best and best.Position or nil
end
local function boundsFor(obj)
    if obj:IsA('Model') then return obj:GetBoundingBox() end
    if obj:IsA('BasePart') then return obj.CFrame,obj.Size end
    return nil
end
local function goalShape(obj,field)
    local score=goalNameScore(obj.Name)
    if score==0 then return nil end
    if obj:IsA('BasePart') and not obj.Anchored then return nil end
    local cf,size=boundsFor(obj)
    if not cf or not size or not validVector(cf.Position) or not validVector(size) then return nil end
    local width=math.max(size.X,size.Z)
    local thickness=math.min(size.X,size.Z)
    if width<8 or width>90 or size.Y<2 or size.Y>45 or thickness>width*0.85 then return nil end
    local forward=size.X>=size.Z and flat(cf.LookVector) or flat(cf.RightVector)
    if forward.Magnitude<0.1 then return nil end
    forward=forward.Unit
    if field then
        local toward=flat(field-cf.Position)
        if toward.Magnitude>4 and forward:Dot(toward)<0 then forward=-forward end
    end
    local right=forward:Cross(Vector3.yAxis).Unit
    local center=cf.Position+forward*(thickness/2)
    return {object=obj,center=center,forward=forward,right=right,width=width/2,height=size.Y,thickness=thickness,score=score,field=field,path=obj:GetFullName()}
end
local function goalScan()
    local field=fieldCenter()
    local candidates={}
    for _,obj in ipairs(Workspace:GetDescendants()) do
        if (obj:IsA('Model') or obj:IsA('BasePart')) and goalNameScore(obj.Name)>0 then
            local candidate=safe(goalShape,obj,field)
            if candidate then table.insert(candidates,candidate) end
        end
    end
    table.sort(candidates,function(a,b) return a.score>b.score end)
    local unique={}
    for _,g in ipairs(candidates) do
        local duplicate=false
        for _,previous in ipairs(unique) do
            if flat(g.center-previous.center).Magnitude<math.max(6,math.min(g.width,previous.width)*0.4) then duplicate=true; break end
        end
        if not duplicate then table.insert(unique,g) end
        if #unique>=16 then break end
    end
    if #unique>=2 and not field then
        for _,a in ipairs(unique) do
            local farthest,maxDistance
            for _,b in ipairs(unique) do
                local distance=flat(b.center-a.center).Magnitude
                if b~=a and (not maxDistance or distance>maxDistance) then farthest,maxDistance=b,distance end
            end
            if farthest and maxDistance>60 then
                local toward=flat(farthest.center-a.center).Unit
                if a.forward:Dot(toward)<0 then a.forward=-a.forward end
                a.right=a.forward:Cross(Vector3.yAxis).Unit
                a.field=(a.center+farthest.center)/2
            end
        end
    end
    X.goalCandidates=unique; X.goalScanAt=os.clock()
    return unique
end
local function closestGoal(root,limit)
    local chosen,dist,second
    for _,g in ipairs(X.goalCandidates) do
        if g.object:IsDescendantOf(Workspace) then
            local d=flat(g.center-root.Position).Magnitude
            if not dist or d<dist then second=dist; chosen,dist=g,d
            elseif not second or d<second then second=d end
        end
    end
    if not chosen or dist>limit then return nil,'No recognized goal near character' end
    if second and second-dist<8 then return nil,'Ambiguous goal; calibrate manually' end
    return chosen,string.format('Goal %.1f studs away',dist)
end
local function selectGoal(root,force)
    if force or X.goalScanAt==0 or os.clock()-X.goalScanAt>8 then goalScan() end
    local candidate,reason=closestGoal(root,cfg.autoGoalRange)
    if not candidate then X.goalStatus=reason; return false end
    local forward=candidate.forward
    if not candidate.field then
        local look=flat(root.CFrame.LookVector)
        if look.Magnitude<0.1 then X.goalStatus='Goal direction uncertain'; return false end
        if forward:Dot(look)<0 then forward=-forward end
    end
    local center=Vector3.new(candidate.center.X,root.Position.Y,candidate.center.Z)
    S.goal={center=center,forward=forward,right=forward:Cross(Vector3.yAxis).Unit}
    if cfg.autoGoalDimensions then
        cfg.width=math.clamp(candidate.width,5,35)
        cfg.height=math.clamp(candidate.height,3,25)
    end
    X.goalChoice=candidate; X.goalSource='Detected geometry'; X.goalStatus=reason
    resetTracking(); rebuild(); X.autoGoalPending=false
    S.status='Goal detected'
    log('INFO','Detected goal '..candidate.path)
    return true
end
local function readRoleAttribute()
    local function read(obj)
        if not obj then return nil end
        for name,value in pairs(obj:GetAttributes()) do
            local key=normalizedWords(name)
            if key=='position' or key=='role' or key=='player position' or key=='football position' then
                if type(value)=='string' then
                    if isGKLabel(value) then return true end
                    if isOtherPosition(value) then return false end
                end
            end
        end
        return nil
    end
    local r=read(player.Character)
    if r~=nil then return r end
    return read(player)
end
local function autoGoalTick(now)
    if not cfg.autoPosition or not X.autoGoalPending or now-X.lastCharacterAt<0.8 then return end
    if now-X.lastGoalRefresh<1.5 then return end
    X.lastGoalRefresh=now
    local root=character()
    if not root then return end
    local r=readRoleAttribute()
    if r==false then X.goalStatus='Current role is not GK; select GK in the game'; return end
    if S.goal then
        if MenuState:allowAutomaticStart() and (r==true or now-X.roleSelectedAt<20) and not cfg.enabled then MenuState:activated('Goal recognized'); S.status='Auto positioned' end
        X.autoGoalPending=false; return
    end
    if selectGoal(root,false) then
        if MenuState:allowAutomaticStart() and (r==true or now-X.roleSelectedAt<20) then
            MenuState:activated('Goal recognized'); S.status='Auto positioned'; S.retryAt=0; S.consecutive=0
        end
    end
end
-- Local visualization: non-colliding adornments, trajectory and reach estimate.
local function removeVisual(key)
    local obj=X.visuals[key]
    if obj then pcall(function() obj:Destroy() end); X.visuals[key]=nil end
end
local function clearExtraVisuals()
    for key in pairs(X.visuals) do removeVisual(key) end
end
local function makeVisual(key,class,parent)
    local obj=X.visuals[key]
    if obj and obj.Parent then return obj end
    obj=Instance.new(class); obj.Name='EclipseGK_'..key; obj.Parent=parent
    X.visuals[key]=obj; return obj
end
local function linePart(key,from,to,color,thick)
    local length=(to-from).Magnitude
    if length<0.01 or not validVector(from) or not validVector(to) then removeVisual(key); return end
    local part=makeVisual(key,'Part',Workspace)
    part.Anchored=true; part.CanCollide=false; part.CanTouch=false; part.CanQuery=false
    part.CastShadow=false; part.Material=Enum.Material.Neon; part.Color=color; part.Transparency=0.25
    part.Size=Vector3.new(thick,thick,length); part.CFrame=CFrame.lookAt((from+to)/2,to)
end
local function visualHitbox(ball,root)
    if cfg.ballHitbox and S.goal and ball and ball:IsDescendantOf(Workspace) then
        local old=X.visuals.BallHitbox
        if old and (not old.Parent or old.Adornee~=ball) then removeVisual('BallHitbox') end
        local box=makeVisual('BallHitbox','BoxHandleAdornment',ball)
        if box.Parent~=ball then box.Parent=ball end
        box.Adornee=ball; box.AlwaysOnTop=true; box.ZIndex=4
        box.Color3=Color3.fromRGB(255,195,65); box.Transparency=0.40
        box.Size=ball.Size+Vector3.new(cfg.hitboxPadding,cfg.hitboxPadding,cfg.hitboxPadding)*2
        box.Visible=true
    else removeVisual('BallHitbox') end
    if cfg.reachVisual and root then
        local sphere=makeVisual('DiveReach','SphereHandleAdornment',root)
        if sphere.Parent~=root then sphere.Parent=root end
        sphere.Adornee=root; sphere.AlwaysOnTop=false; sphere.ZIndex=1
        sphere.Radius=cfg.diveRange; sphere.Color3=Color3.fromRGB(60,170,255); sphere.Transparency=0.93
    else removeVisual('DiveReach') end
end
local function visualGoal()
    local g=S.goal
    if not cfg.goalVisual or not g then
        for _,k in ipairs({'GoalLine','GoalLeft','GoalRight','GoalTop','TargetLine'}) do removeVisual(k) end
        return
    end
    local left=g.center-g.right*cfg.width
    local right=g.center+g.right*cfg.width
    local up=Vector3.new(0,cfg.height,0)
    local color=Color3.fromRGB(55,225,145)
    linePart('GoalLine',left,right,color,0.10)
    linePart('GoalLeft',left,left+up,color,0.10)
    linePart('GoalRight',right,right+up,color,0.10)
    linePart('GoalTop',left+up,right+up,color,0.10)
    if S.moveTarget then
        linePart('TargetLine',S.moveTarget-Vector3.new(0,1.5,0),S.moveTarget+Vector3.new(0,1.5,0),Color3.fromRGB(255,215,95),0.18)
    else removeVisual('TargetLine') end
end
local function visualTrajectory()
    local p,v,a=X.trajectory.p,X.trajectory.v,X.trajectory.a
    local steps=math.floor(cfg.pathSteps)
    if cfg.pathVisual and p and v and a then
        local tMax=S.prediction and math.min(S.prediction.time,cfg.horizon) or cfg.horizon
        local previous=p
        for i=1,steps do
            local t=tMax*i/steps
            local nextPoint=p+v*t+a*(0.5*t*t)
            linePart('Path'..i,previous,nextPoint,Color3.fromRGB(115,175,255),0.12)
            previous=nextPoint
        end
        for i=steps+1,24 do removeVisual('Path'..i) end
        if S.prediction then
            local point=S.prediction.point
            linePart('Intercept',point-Vector3.yAxis,point+Vector3.yAxis,Color3.fromRGB(255,95,85),0.22)
        else removeVisual('Intercept') end
    else
        for i=1,24 do removeVisual('Path'..i) end
        removeVisual('Intercept')
    end
end
local function updateExtraVisuals(now)
    if now-X.lastVisual<cfg.visualInterval then return end
    X.lastVisual=now
    local root=character()
    local ball=S.ball
    if not S.goal then ball=nil elseif root and cfg.ballHitbox and (not cfg.enabled or not ball or not ball:IsDescendantOf(Workspace)) then ball=chooseBall(now,root.Position) end
    -- Isolate visual failures so an unrelated trajectory effect cannot disable the hitbox.
    for _,entry in ipairs({{'hitbox',function() visualHitbox(ball,root) end},{'goal',visualGoal},{'trajectory',visualTrajectory}}) do
        local good,err=pcall(entry[2]); if not good then
            X.visualFaults=X.visualFaults or {}; if now-(X.visualFaults[entry[1]] or -10)>2 then
                X.visualFaults[entry[1]]=now; log('ERROR',entry[1]..' visual: '..tostring(err))
            end
            if entry[1]=='hitbox' then removeVisual('BallHitbox'); removeVisual('DiveReach') end
        end
    end
end
local function recordShot(now,threat,hit,root)
    if threat and hit and not X.activeShot then
        X.activeShot={time=now,eta=hit.time,point=hit.point,velocity=S.speed,confidence=S.confidence,initialDistance=(hit.point-root.Position).Magnitude,dives=S.dives}
    elseif not threat and X.activeShot then
        local shot=X.activeShot; X.activeShot=nil
        shot.duration=now-shot.time; shot.diveInputs=S.dives-shot.dives
        -- No match outcome is inferred from prediction alone.
        shot.result='Unverified'
        pushLimited(X.shotHistory,shot,40)
    end
end
local function manualPause()
    if not cfg.manualOverride then return end
    X.manualUntil=os.clock()+cfg.manualPauseTime
    stopMove(); releaseDive(); S.status='Manual control'
end
local function movementHealth(now,root,desired)
    if now-X.moveCheckAt<0.4 then return end
    X.moveCheckAt=now
    local distance=desired and flat(desired-root.Position).Magnitude or 0
    local progress=X.lastRoot and flat(root.Position-X.lastRoot).Magnitude or 0
    X.lastRoot=root.Position; X.lastDistance=distance
    if distance>cfg.deadzone+2 and S.moving and progress<0.15 and now>S.diveUntil then
        X.stuckSince=X.stuckSince or now
        if now-X.stuckSince>cfg.stuckTimeout then
            X.stuckCount=X.stuckCount+1; X.stuckSince=nil; S.moveVector=Vector3.zero; releaseMovementKeys()
            X.manualUntil=now+0.35; log('INFO','Movement stalled; released controls')
        end
    else X.stuckSince=nil end
end
local function chooseTacticalX(root,p,v,hit,threat,offset,depth)
    if not S.goal then return 0 end
    if threat and hit and cfg.predict then
        local current=(root.Position-S.goal.center):Dot(S.goal.right)
        local _,humanoid=character()
        local speed=math.max(1,humanoid and humanoid.WalkSpeed or 16)
        local available=math.max(0,hit.time-cfg.latency-cfg.reactionBuffer)
        local reachable=speed*available
        local x=hit.x
        if cfg.reachableIntercept then x=math.clamp(x,current-reachable,current+reachable) end
        X.lastTargetMode='Intercept'
        return x
    end
    local side=offset:Dot(S.goal.right)
    local weight=cfg.angleWeight
    if cfg.adaptivePosition then
        weight=math.clamp(cfg.angleWeight*(1-math.clamp(depth/cfg.maxDepth,0,1)*0.45),0.1,0.95)
    end
    X.lastTargetMode='Cover angle'
    return side*weight
end
local function predictionSummary()
    local hit=S.prediction
    local parts={}
    table.insert(parts,'Goal: '..X.goalStatus)
    table.insert(parts,'Role: '..X.roleStatus)
    table.insert(parts,'Mode: '..X.lastTargetMode)
    table.insert(parts,'Goal candidates: '..#X.goalCandidates)
    table.insert(parts,'Movement stalls: '..X.stuckCount)
    table.insert(parts,'Shot records: '..#X.shotHistory)
    table.insert(parts,'Target distance: '..string.format('%.1f',X.lastDistance))
    if hit then table.insert(parts,string.format('Crossing: %.2fs | X %.1f | Y %.1f',hit.time,hit.x,hit.y)) end
    return table.concat(parts,'\n')
end
local function runExtraTests()
    local total,passed,failed=0,0,{}
    local function check(name,condition)
        total=total+1
        if condition then passed=passed+1 else table.insert(failed,name) end
    end
    for _,label in ipairs({'GK','G.K.','Goalkeeper','Goal Keeper','Goalie','Portero','Arquero','<b>GK</b>'}) do check('GK label '..label,isGKLabel(label)) end
    for _,label in ipairs({'Goalkeeper Settings','GK stats','GKM','Goal','Play','Auto GK','CM','CF','RW','LW'}) do check('reject '..label,not isGKLabel(label)) end
    for _,label in ipairs({'Goal','Goalpost','HomeGoal','Away Goal','Blue Goal','Goal 1','Goal Net'}) do check('goal name '..label,goalNameScore(label)>0) end
    for _,label in ipairs({'Goalkeeper','Goal Score','Goal Celebration','Ball','GoalkeeperSpawn'}) do check('reject goal '..label,goalNameScore(label)==0) end
    local g={center=Vector3.zero,forward=Vector3.new(0,0,1),right=Vector3.new(-1,0,0)}
    local old=cfg.minSpeed; cfg.minSpeed=1
    for _,distance in ipairs({5,10,20,40,80}) do
        for _,speed in ipairs({10,20,40,80}) do
            local eta=distance/speed
            local hit=crossing(Vector3.new(3,1,distance),Vector3.new(0,0,-speed),Vector3.zero,g,10)
            check('ETA '..distance..'/'..speed,hit and math.abs(hit.time-eta)<0.0001 and math.abs(hit.x+3)<0.0001)
        end
    end
    for _,speed in ipairs({10,20,40,80}) do
        check('outgoing '..speed,crossing(Vector3.new(0,0,20),Vector3.new(0,0,speed),Vector3.zero,g,10)==nil)
        check('behind '..speed,crossing(Vector3.new(0,0,-20),Vector3.new(0,0,-speed),Vector3.zero,g,10)==nil)
    end
    cfg.minSpeed=old
    local message=string.format('%d/%d checks passed',passed,total)
    if #failed>0 then message=message..' | '..table.concat(failed,', ') end
    log('INFO',message); notify('V4 diagnostic tests',message)
end

-- Additional V4 tracking engine. This module models uncertainty rather than treating
-- the first observed velocity as an exact forecast. Everything uses local observations.
local P={samples={},ball=nil,lastTime=0,quality=0,lastResidual=0,model='Waiting',
    raw=Vector3.zero,filtered=Vector3.zero,acceleration=Vector3.zero,variance=0,
    residuals={},forecasts={},results={},lastForecast=0,lastResult=0,modelCounts={},
    trackFrames=0,discarded=0,duplicate=0,changes=0,blocked=0,lastBlock='',
    lastPosition=nil,lastGood=nil,trace={},lastSelected=nil,trackingAt=0}
local function vecClampMagnitude(v,max)
    if not validVector(v) then return Vector3.zero end
    local m=v.Magnitude
    return m>max and m>0 and v*(max/m) or v
end
local function numericMedian(values)
    if #values==0 then return 0 end
    table.sort(values)
    local middle=math.floor((#values+1)/2)
    if #values%2==0 then return (values[middle]+values[middle+1])/2 end
    return values[middle]
end
local function clearPredictor()
    P.samples={}; P.ball=nil; P.quality=0; P.lastResidual=0; P.model='Waiting'
    P.raw=Vector3.zero; P.filtered=Vector3.zero; P.acceleration=Vector3.zero
    P.lastPosition=nil; P.lastGood=nil; P.forecasts={}; P.lastForecast=0
end
local function recordSample(ball,p,v,now)
    if P.ball~=ball then
        clearPredictor(); P.ball=ball; P.changes=P.changes+1
    end
    local last=P.samples[#P.samples]
    if last then
        local dt=now-last.t
        if dt<0.008 then P.duplicate=P.duplicate+1; return end
        if dt>0.7 or (p-last.p).Magnitude>math.max(35,cfg.maxObservedSpeed*dt*1.8) then
            P.samples={}; P.forecasts={}; P.discarded=P.discarded+1; last=nil
        end
    end
    pushLimited(P.samples,{p=p,v=v,t=now},math.floor(cfg.sampleLimit))
    while #P.samples>2 and now-P.samples[1].t>cfg.sampleWindow do table.remove(P.samples,1) end
    P.trackFrames=P.trackFrames+1; P.lastPosition=p
end
-- Quadratic regression with a three-by-three symmetric normal matrix. The basis is
-- expressed in seconds relative to the latest sample to reduce cancellation error.
-- Pivoting is used to avoid dividing by a near-zero coefficient.
local function solve3(matrix,rhs)
    local a={}
    for i=1,3 do a[i]={matrix[i][1],matrix[i][2],matrix[i][3],rhs[i]} end
    for col=1,3 do
        local pivot=col
        for row=col+1,3 do if math.abs(a[row][col])>math.abs(a[pivot][col]) then pivot=row end end
        if math.abs(a[pivot][col])<1e-10 then return nil end
        a[col],a[pivot]=a[pivot],a[col]
        local scale=a[col][col]
        for j=col,4 do a[col][j]=a[col][j]/scale end
        for row=1,3 do
            if row~=col then
                local factor=a[row][col]
                for j=col,4 do a[row][j]=a[row][j]-factor*a[col][j] end
            end
        end
    end
    return a[1][4],a[2][4],a[3][4]
end
local function quadraticFit(samples)
    local n=#samples
    if n<5 then return nil end
    local latest=samples[n].t
    local span=latest-samples[1].t
    if span<0.075 then return nil end
    -- Time normalization keeps matrix values near unity even at high frame rates.
    local m={{0,0,0},{0,0,0},{0,0,0}}
    local bx,by,bz={0,0,0},{0,0,0},{0,0,0}
    for _,sample in ipairs(samples) do
        local t=(sample.t-latest)/span
        local basis={1,t,t*t}
        local weight=0.5+0.5*(1+t)
        for i=1,3 do
            bx[i]=bx[i]+weight*basis[i]*sample.p.X
            by[i]=by[i]+weight*basis[i]*sample.p.Y
            bz[i]=bz[i]+weight*basis[i]*sample.p.Z
            for j=1,3 do m[i][j]=m[i][j]+weight*basis[i]*basis[j] end
        end
    end
    local x0,x1,x2=solve3(m,bx); if not x0 then return nil end
    local y0,y1,y2=solve3(m,by); if not y0 then return nil end
    local z0,z1,z2=solve3(m,bz); if not z0 then return nil end
    local pos=Vector3.new(x0,y0,z0)
    local vel=Vector3.new(x1,y1,z1)/span
    local accel=Vector3.new(x2,y2,z2)*(2/(span*span))
    if not validVector(pos) or not validVector(vel) or not validVector(accel) then return nil end
    local residual=0
    for _,sample in ipairs(samples) do
        local t=sample.t-latest
        residual=residual+(sample.p-(pos+vel*t+accel*(0.5*t*t))).Magnitude^2
    end
    return {p=pos,v=vel,a=accel,error=math.sqrt(residual/n),span=span}
end
local function linearFitQuality(samples,velocity)
    if #samples<2 then return math.huge end
    local newest=samples[#samples]
    local sum=0
    for _,sample in ipairs(samples) do
        local prediction=newest.p+velocity*(sample.t-newest.t)
        sum=sum+(sample.p-prediction).Magnitude^2
    end
    return math.sqrt(sum/#samples)
end
local function robustVelocity(samples)
    local vx,vy,vz={},{},{}
    for i=2,#samples do
        local a,b=samples[i-1],samples[i]
        local dt=b.t-a.t
        if dt>=0.008 then
            local v=(b.p-a.p)/dt
            if validVector(v) and v.Magnitude<=cfg.maxObservedSpeed then
                table.insert(vx,v.X); table.insert(vy,v.Y); table.insert(vz,v.Z)
            end
        end
    end
    if #vx==0 then return nil end
    return Vector3.new(numericMedian(vx),numericMedian(vy),numericMedian(vz))
end
local function estimateAdvanced(ball,p,raw,oldA,now)
    recordSample(ball,p,raw,now)
    P.raw=raw
    local velocity=raw
    local observed=fitVelocity(P.samples)
    local robust=robustVelocity(P.samples)
    local rawResidual=linearFitQuality(P.samples,raw)
    local observedResidual=observed and linearFitQuality(P.samples,observed) or math.huge
    local robustResidual=robust and linearFitQuality(P.samples,robust) or math.huge
    local model='Physics velocity'
    local residual=rawResidual
    if observed and observed.Magnitude<=cfg.maxObservedSpeed and observedResidual<residual*0.85 then
        velocity=raw:Lerp(observed,cfg.observedWeight); residual=observedResidual; model='Observed velocity'
    end
    if robust and robustResidual<residual*0.85 then
        velocity=velocity:Lerp(robust,0.65); residual=robustResidual; model='Robust velocity'
    end
    local accel=oldA
    local q=cfg.curvePrediction and quadraticFit(P.samples) or nil
    if q and q.v.Magnitude<cfg.maxObservedSpeed and q.a.Magnitude<cfg.maxObservedAcceleration and q.error<residual*0.75 then
        if (q.p-p).Magnitude<cfg.maxFitError*2 then
            velocity=velocity:Lerp(q.v,cfg.curveWeight)
            accel=oldA:Lerp(q.a,cfg.curveWeight)
            residual=q.error; model='Curved trajectory'
        end
    end
    if #P.samples<3 then residual=cfg.maxFitError end
    if not finite(residual) then residual=cfg.maxFitError end
    local confidence=math.clamp(#P.samples/6,0.1,1)*math.exp(-residual/math.max(0.2,cfg.maxFitError))
    if velocity.Magnitude>cfg.maxObservedSpeed then
        velocity=vecClampMagnitude(velocity,cfg.maxObservedSpeed); confidence=confidence*0.5
    end
    accel=vecClampMagnitude(accel,cfg.maxObservedAcceleration)
    if cfg.filterVelocity and P.lastGood and P.lastGood.ball==ball then
        local difference=(velocity-P.lastGood.v).Magnitude
        if difference<cfg.velocityResetThreshold then
            local dt=math.clamp(now-P.lastGood.t,0.001,0.2)
            local alpha=1-math.exp(-dt*cfg.velocityResponse)
            velocity=P.lastGood.v:Lerp(velocity,alpha)
        end
    end
    P.lastGood={ball=ball,t=now,v=velocity,a=accel}
    P.filtered=velocity; P.acceleration=accel; P.quality=confidence; P.lastResidual=residual
    P.model=model; P.modelCounts[model]=(P.modelCounts[model] or 0)+1
    pushLimited(P.residuals,residual,30)
    return velocity,accel,confidence
end
-- Check the observed forecast against later samples, not match results.
local function evaluateForecasts(ball,p,now)
    for i=#P.forecasts,1,-1 do
        local f=P.forecasts[i]
        if f.ball~=ball or now>f.due+0.2 then table.remove(P.forecasts,i)
        elseif now>=f.due then
            local elapsed=now-f.time
            local expected=f.p+f.v*elapsed+f.a*(0.5*elapsed*elapsed)
            local error=(p-expected).Magnitude
            pushLimited(P.results,{time=now,error=error,model=f.model,elapsed=elapsed},48)
            table.remove(P.forecasts,i)
        end
    end
    if now-P.lastForecast>=0.12 then
        P.lastForecast=now
        pushLimited(P.forecasts,{ball=ball,time=now,due=now+cfg.validationHorizon,p=p,v=P.filtered,a=P.acceleration,model=P.model},12)
    end
end
local function forecastError()
    if #P.results==0 then return nil,nil end
    local sum,errors=0,{}
    for _,r in ipairs(P.results) do sum=sum+r.error; table.insert(errors,r.error) end
    table.sort(errors)
    return sum/#errors,errors[math.max(1,math.ceil(#errors*0.9))]
end
-- A trajectory uncertainty interval from velocity error and observed residual.
local function estimateUncertainty(hit)
    if not hit then return 0 end
    local residual=math.max(0.05,P.lastResidual)
    local span=0.1
    if #P.samples>1 then span=math.max(0.06,P.samples[#P.samples].t-P.samples[1].t) end
    local velocityError=math.min(cfg.maxObservedSpeed*0.25,residual/span)
    local uncertainty=residual+hit.time*velocityError
    local average=forecastError()
    if average then uncertainty=uncertainty+average*math.min(2,hit.time/math.max(0.1,cfg.validationHorizon))*0.3 end
    return math.clamp(uncertainty,0.1,cfg.width*1.5)
end
local function ballOccluded(root,ball)
    if not cfg.checkOcclusion or not root or not ball then return false end
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    local ignore={player.Character,ball}
    local model=ball:FindFirstAncestorOfClass('Model')
    if model and model~=Workspace and #model:GetDescendants()<50 then table.insert(ignore,model) end
    params.FilterDescendantsInstances=ignore
    params.IgnoreWater=true
    local from=root.Position+Vector3.new(0,1.5,0)
    local direction=ball.Position-from
    if direction.Magnitude<0.1 then return false end
    local result=Workspace:Raycast(from,direction,params)
    if result and result.Instance and result.Distance<direction.Magnitude-0.5 then
        if result.Instance.Transparency<0.9 and result.Instance.CanCollide then
            P.lastBlock=result.Instance:GetFullName(); P.blocked=P.blocked+1; return true
        end
    end
    P.lastBlock=''; return false
end
local function predictionDetails()
    local mean,p90=forecastError()
    return string.format('Model: %s\nSamples: %d | quality: %.0f%%\nFit residual: %.2f studs\nForecast mean: %s | p90: %s\nResets: %d | duplicates: %d\nOcclusion: %s',P.model,#P.samples,P.quality*100,P.lastResidual,mean and string.format('%.2f',mean) or '--',p90 and string.format('%.2f',p90) or '--',P.discarded,P.duplicate,P.lastBlock~='' and P.lastBlock or 'clear')
end
local function predictionTestSuite()
    local checks,failures=0,{}
    local function check(label,good)
        checks=checks+1
        if not good then table.insert(failures,label) end
    end
    local mat={{4,2,0},{2,5,1},{0,1,3}}
    local a,b,c=solve3(mat,{8,15,11})
    check('matrix row 1',a and math.abs(4*a+2*b-8)<1e-7)
    check('matrix row 2',a and math.abs(2*a+5*b+c-15)<1e-7)
    check('matrix row 3',a and math.abs(b+3*c-11)<1e-7)
    check('singular rejected',solve3({{1,2,3},{2,4,6},{3,6,9}},{1,2,3})==nil)
    check('median odd',numericMedian({6,2,9})==6)
    check('median even',numericMedian({5,1,4,2})==3)
    local combinations=0
    for _,dt in ipairs({0.016,0.025,0.04,0.075}) do
        for _,speed in ipairs({12,40,90}) do
            for _,curve in ipairs({0,20,-30}) do
                local p0=Vector3.new(4,6,25)
                local v0=Vector3.new(3,7,-speed)
                local a0=Vector3.new(curve,-40,0)
                local samples={}
                for i=0,8 do
                    local t=i*dt
                    table.insert(samples,{t=t,p=p0+v0*t+a0*(0.5*t*t),v=v0+a0*t})
                end
                local result=quadraticFit(samples)
                local final=8*dt
                combinations=combinations+1
                check('position '..combinations,result and (result.p-samples[#samples].p).Magnitude<0.001)
                check('velocity '..combinations,result and (result.v-(v0+a0*final)).Magnitude<0.001)
                check('acceleration '..combinations,result and (result.a-a0).Magnitude<0.01)
            end
        end
    end
    local message=string.format('%d/%d numerical checks passed',checks-#failures,checks)
    if #failures>0 then message=message..' | '..table.concat(failures,', ',1,math.min(5,#failures)) end
    log('INFO',message); notify('Prediction self-test',message)
end
-- Optional on-screen dive input. A dedicated visible, uniquely labelled button is
-- required; unknown controls are not clicked and no remote calls are attempted.
local D={button=nil,status='No scan',lastScan=0,labels={},lastPath='',touchSerial=0,pressed=nil}
-- Dive controller: separate decision, input dispatch and verification. The controller
-- only uses ordinary visible UI and normal local input; no server calls are made.
local Dive={state='Ready',reason='Waiting for a shot',lastReason='',attempts=0,failed=0,sent=0,
    samples={},events={},rejects={},lastEvent=0,nextAttempt=0,active=nil,lastResult='None',
    lastManual=0,lastMethod='None',lastBall=nil,previous=nil,serial=0,tests='Not run',
    controls={},inspection='Not scanned',effect='Not verified',settings={},lastShotAt=0}
Dive.cfg={mode='keyboard',nearEnabled=false,nearRange=13,nearTime=0.40,nearSpeed=9,
    minClosing=5,margin=2.5,maxHeight=11,nearConfidence=0.12,history=80,
    retryDelay=0.25,failedLimit=3,verifyTime=0.50,directionEnabled=true,
    preferTouch=false,autoFallback=false,holdDirection=0.22,debug=true,
    lateralOnly=true, lateralThreshold=0.35, directionLead=0.025, directionKeyboard=true,
    goalLead=0.40,goalConfidence=0.25,goalReach=19,goalMaxHeight=14,
    useRaw=true,rawBlend=0.80,manualWithoutGoal=true,
    autoJump=true,jumpMinHeight=2.5,jumpLead=0.09,jumpCooldown=0.65,jumpMaxHeight=11,
    autoRush=false,rushRange=16,rushDiveRange=9,rushControlRadius=4,rushMaxDepth=19,rushMaxSpeed=28,rushUnknownTeam=false}
Dive.jumpStats={attempts=0,requested=0,airborne=0,confirmed=0,unconfirmed=0,serial=0,held=false,lastAt=-math.huge,last='Waiting for high ball'}
function Dive:note(reason,now,details)
    self.reason=reason
    if reason~=self.lastReason then
        self.rejects[reason]=(self.rejects[reason] or 0)+1
        self.lastReason=reason
    end
    if not self.cfg.debug then return end
    if now-self.lastEvent>=0.15 or details then
        self.lastEvent=now
        pushLimited(self.events,{t=now,reason=reason,details=details or '',state=self.state},self.cfg.history)
    end
end
function Dive:clear()
    self:releaseJump()
    self.shotEvidence=nil
    self.pending=nil; self.aimVector=nil; self.aimUntil=0; self.directionStats.last='Reset'; releaseMovementKeys()
    self:finishObservation('Cancelled by state change')
    self.serial=self.serial+1; self.active=nil; self.previous=nil; self.lastBall=nil
    self.state='Ready'; self.reason='Reset'; self.lastReason=''; self.nextAttempt=0
    self.effect='Not verified'; self.lastResult='None'; self.lastMethod='None'
end
function Dive:controlLabel(value)
    -- Lua pattern classes do not handle accented UTF-8; normalize these explicitly.
    local s=tostring(value or ''):lower()
    local replacements={['á']='a',['é']='e',['í']='i',['ó']='o',['ú']='u',['ü']='u',['ñ']='n',
        ['Á']='a',['É']='e',['Í']='i',['Ó']='o',['Ú']='u',['Ü']='u',['Ñ']='n'}
    for a,b in pairs(replacements) do s=s:gsub(a,b) end
    s=normalizedWords(s)
    local compact=s:gsub(' ','')
    return s,compact
end
function Dive:labelScore(value)
    local s,c=self:controlLabel(value)
    local _,custom=self:controlLabel(cfg.diveButtonLabel)
    if c=='' then return 0 end
    if custom~='' and c==custom then return 120 end
    local exact={dive=85,gkdive=115,divegk=115,goalkeeperdive=115,goaliedive=105,
        inmersiongk=115,inmersion=85,atajada=85,atajadagk=115,estirada=85,save=65,
        goalkeepersave=100}
    return exact[c] or 0
end
function Dive:scoreButton(button,score)
    if not button or not guiShown(button) or roleUnavailable(button) then return 0 end
    local name=button:GetFullName():lower()
    if name:find('lucid',1,true) or name:find('eclipse',1,true) or name:find('script hub',1,true) or name:find('settings',1,true) then return 0 end
    local size=button.AbsoluteSize
    local camera=Workspace.CurrentCamera
    if not camera or size.X<12 or size.Y<12 then return 0 end
    if size.X>camera.ViewportSize.X*0.6 or size.Y>camera.ViewportSize.Y*0.6 then return 0 end
    return score
end
function Dive:scan(force)
    local now=os.clock()
    if not force and now-D.lastScan<0.75 and D.button and self:scoreButton(D.button,100)>0 then return D.button end
    if not force and now-D.lastScan<0.75 then return nil end
    D.lastScan=now; D.button=nil
    self.controls={}
    local pg=player:FindFirstChildOfClass('PlayerGui')
    if not pg then D.status='PlayerGui unavailable'; self.inspection=D.status; return nil end
    local candidates={}
    for _,obj in ipairs(pg:GetDescendants()) do
        if obj:IsA('GuiObject') and guiShown(obj) then
            local score=math.max(self:labelScore(guiText(obj)),self:labelScore(obj.Name))
            if score>0 then
                local button=closestButton(obj)
                if button and (obj==button or obj.Parent==button) then
                    score=self:scoreButton(button,score)
                    if score>0 then
                        local prev=candidates[button]
                        if not prev or score>prev.score then
                            candidates[button]={button=button,score=score,label=guiText(obj),name=obj.Name}
                        end
                    end
                else
                    if #self.controls<15 then table.insert(self.controls,{path=obj:GetFullName(),label=guiText(obj),name=obj.Name,score=score,clickable=false}) end
                end
            end
        end
    end
    local ranked={}
    for _,candidate in pairs(candidates) do table.insert(ranked,candidate) end
    table.sort(ranked,function(a,b) return a.score>b.score end)
    for _,c in ipairs(ranked) do
        if #self.controls<15 then table.insert(self.controls,{path=c.button:GetFullName(),label=c.label,name=c.name,score=c.score,clickable=true}) end
    end
    if #ranked==0 then D.status='No clickable dive control; Q is the keyboard binding'
    elseif #ranked>1 and ranked[1].score-ranked[2].score<15 then D.status='Ambiguous dive controls; use Q'
    else D.button=ranked[1].button; D.lastPath=D.button:GetFullName(); D.status='Visible dive control found' end
    self.inspection=D.status..' | '..#ranked..' clickable candidate(s)'
    return D.button
end
function Dive:sendKeyboard(now)
    local valid,key=pcall(function() return Enum.KeyCode[cfg.diveKey] end)
    if not valid or not key then return false,'Invalid configured keyboard key' end
    local ok,err=sendKey(key,true)
    if not ok then return false,'Key down failed: '..tostring(err) end
    S.divePressed=key
    local serial=S.diveSerial
    task.delay(cfg.diveHold,function()
        if S.diveSerial==serial and S.divePressed==key then
            local good,message=sendKey(key,false)
            S.divePressed=nil
            if not good then log('ERROR','Dive key release: '..tostring(message)) end
        end
    end)
    return true,'Q/key event dispatched; game acceptance not confirmed'
end
function Dive:sendPointer(now,method)
    local button=self:scan(false)
    if not button then return false,D.status end
    local original=cfg.roleInput
    cfg.roleInput=method=='touch' and 'touch' or 'mouse'
    local ok,result,message=pcall(roleClick,{button=button})
    cfg.roleInput=original
    if not ok then releasePointer(); return false,tostring(result) end
    return result,message
end
function Dive:inputOrder(mode,touchAvailable,hasButton)
    if mode=='keyboard' then return self.cfg.autoFallback and hasButton and {'keyboard','touch','mouse'} or {'keyboard'} end
    if mode=='touch' then return self.cfg.autoFallback and {'touch','mouse','keyboard'} or {'touch'} end
    if mode=='mouse' then return self.cfg.autoFallback and {'mouse','touch','keyboard'} or {'mouse'} end
    if not self.cfg.autoFallback then return {touchAvailable and hasButton and self.cfg.preferTouch and 'touch' or 'keyboard'} end
    if touchAvailable and hasButton and self.cfg.preferTouch then return {'touch','mouse','keyboard'} end
    return hasButton and {'keyboard','touch','mouse'} or {'keyboard'}
end
-- V8 action verification. An accepted API call is not an accepted game action.
-- Unknown animations and motion alone are deliberately not counted as verified saves.
Dive.audit={methods={},history={},observed=0,unverified=0,cancelled=0,attempted=0,
    lastGate='No decision',lastGateAt=0,lastRoute='',lastControl='',lastObservation='',
    interceptAccepted=0,interceptRejected=0,manualAt=0}
function Dive:methodStats(method)
    local m=self.audit.methods[method]
    if not m then m={calls=0,sent=0,errors=0,observed=0,unverified=0,cancelled=0,last=''}; self.audit.methods[method]=m end
    return m
end
function Dive:auditEvent(kind,detail,method)
    pushLimited(self.audit.history,{t=os.clock(),kind=kind,detail=tostring(detail),method=method or ''},100)
end
function Dive:animationEvidence(track)
    local name=normalizedWords(track.Name)
    local animation=safe(function() return track.Animation end)
    if animation then name=name..' '..normalizedWords(animation.Name) end
    local words=' '..name..' '
    -- Exclude a generic GK idle/run animation from action evidence.
    if words:find(' idle ',1,true) or words:find(' walk ',1,true) or words:find(' run ',1,true) then return nil end
    local compact=name:gsub(' ','')
    if compact:find('dive',1,true) or compact:find('goalkeepersave',1,true) or compact:find('gksave',1,true) or compact:find('atajada',1,true) or compact:find('inmersion',1,true) then return name end
    return nil
end
function Dive:beginObservation(root,hum,now,manual,decision)
    local active={started=now,untilTime=now+self.cfg.verifyTime,position=root.Position,
        velocity=root.AssemblyLinearVelocity,character=player.Character,method='pending',manual=manual,
        reason=decision and decision.reason or 'Manual test',animations={},peakSpeed=0,peakDistance=0}
    local animator=hum:FindFirstChildOfClass('Animator')
    if animator then
        pcall(function()
            for _,track in ipairs(animator:GetPlayingAnimationTracks()) do active.animations[track]=true end
            active.connection=animator.AnimationPlayed:Connect(function(track)
                if self.active~=active then return end
                local ok,name=pcall(self.animationEvidence,self,track)
                if ok and name then active.namedAnimation=name end
            end)
        end)
    end
    self.active=active
    return active
end
function Dive:finishObservation(reason)
    local active=self.active
    if not active then return end
    if active.connection then pcall(function() active.connection:Disconnect() end) end
    self.active=nil
    local m=active.method~='pending' and self:methodStats(active.method) or nil
    if reason then
        self.audit.cancelled=self.audit.cancelled+1
        if m then m.cancelled=m.cancelled+1 end
        self.audit.lastObservation=reason; self:auditEvent('Observation cancelled',reason,active.method)
        return
    end
    if active.namedAnimation then
        self.audit.observed=self.audit.observed+1
        if m then m.observed=m.observed+1 end
        self.effect='Dive-like animation observed: '..active.namedAnimation
    else
        self.audit.unverified=self.audit.unverified+1
        if m then m.unverified=m.unverified+1 end
        self.effect=string.format('Unverified | travel %.1f | peak speed %.1f',active.peakDistance,active.peakSpeed)
    end
    if active.direction and active.direction.Magnitude>0 then
        local d=self.directionStats; d.observed=d.observed+1
        d.last=string.format('%s | intended travel %.2f | opposite %.2f',active.directionLabel,active.lateralTravel or 0,active.oppositeTravel or 0)
        if (active.lateralTravel or 0)>0.5 then d.travel=d.travel+1 end
        if (active.oppositeTravel or 0)>0.5 then d.opposite=d.opposite+1 end
        self.effect=self.effect..' | '..d.last
    end
    self.audit.lastObservation=self.effect
    self:auditEvent('Observation finished',self.effect,active.method)
    self:note('Observation finished',os.clock(),self.effect); self.state='Ready'
end
function Dive:gate(reason,now)
    self.audit.lastGate=reason; self.audit.lastGateAt=now
    self:note(reason,now)
end
function Dive:verificationReport()
    local a=self.audit
    local lines={string.format('Input requests %d | events sent %d',self.attempts,self.sent),
        string.format('Dive-like animations %d | unverified %d | cancelled %d',a.observed,a.unverified,a.cancelled),
        'Last decision: '..a.lastGate,'Last input route: '..a.lastRoute,'Last observation: '..a.lastObservation,
        string.format('Interception approvals %d | rejected %d',a.interceptAccepted,a.interceptRejected)}
    for _,method in ipairs({'keyboard','touch','mouse'}) do
        local m=self:methodStats(method)
        table.insert(lines,string.format('%s | calls %d | sent %d | errors %d | observed %d | unverified %d',method,m.calls,m.sent,m.errors,m.observed,m.unverified))
        if m.last~='' then table.insert(lines,m.last) end
    end
    return table.concat(lines,'\n')
end
function Dive:verificationHistory()
    local lines={}
    for i=math.max(1,#self.audit.history-14),#self.audit.history do
        local e=self.audit.history[i]; table.insert(lines,string.format('%.2f | %s | %s | %s',e.t,e.kind,e.method,e.detail))
    end
    return #lines>0 and table.concat(lines,'\n') or 'No input observations yet'
end
function Dive:interceptionDecision(data,settings,forecast,rootPosition)
    if not data.enabled or not data.autoDive or not data.goal or not data.ball or data.blocked then return nil,'Unavailable' end
    if not data.threat or not forecast or not forecast.save then return nil,'No predicted threat / interception' end
    if data.depth< -2 or data.goalApproach<=0 then return nil,'Ball not approaching goal' end
    if data.speed<settings.nearSpeed or data.confidence<settings.nearConfidence then return nil,'Weak trajectory evidence' end
    local h=forecast.save
    if type(h.time)~='number' or not finite(h.time) or h.time<0 then return nil,'Invalid interception time' end
    if not h.point or not validVector(h.point) then return nil,'Invalid interception point' end
    local delta=h.point-rootPosition
    if math.abs(delta.Y)>settings.goalMaxHeight then return nil,'Interception too high' end
    if flat(delta).Magnitude>settings.goalReach then return nil,'Interception outside reach' end
    if h.time>settings.goalLead+data.latency then return nil,'Interception too early' end
    return {fire=true,reason='Predicted reachable interception',point=h.point,time=h.time},'Reachable interception'
end
function Dive:interceptionTests()
    local n,fail=0,{}
    local function check(name,actual,expected)
        n=n+1; if actual~=expected then table.insert(fail,name) end
    end
    local c=self:testSettings(); local root=Vector3.zero
    local function trial(name,field,value,time,x,y,expected)
        local d=self:testFixture()
        if field then d[field]=value end
        local f={save={time=time,point=Vector3.new(x,y,0)}}
        local result=self:interceptionDecision(d,c,f,root)
        check(name,result~=nil,expected)
    end
    trial('valid',nil,nil,.2,8,2,true)
    trial('disabled','enabled',false,.2,8,2,false)
    trial('dive off','autoDive',false,.2,8,2,false)
    trial('obstructed','blocked',true,.2,8,2,false)
    trial('no goal','goal',false,.2,8,2,false)
    trial('no ball','ball',false,.2,8,2,false)
    trial('no threat','threat',false,.2,8,2,false)
    trial('wrong direction','goalApproach',-10,.2,8,2,false)
    trial('slow','speed',0,.2,8,2,false)
    trial('low confidence','confidence',0,.2,8,2,false)
    trial('negative time',nil,nil,-.1,8,2,false)
    trial('high',nil,nil,.2,8,20,false)
    for _,t in ipairs({0,.05,.2,.4,.45,.5,.7}) do
        for _,x in ipairs({-25,-19,-12,0,12,19,25}) do
            for _,y in ipairs({0,8,14,16}) do
                trial('boundary '..t..'/'..x..'/'..y,nil,nil,t,x,y,t<=c.goalLead+.06 and math.abs(x)<=c.goalReach and math.abs(y)<=c.goalMaxHeight)
            end
        end
    end
    return string.format('%d/%d interception checks passed',n-#fail,n)..(#fail>0 and ('\n'..table.concat(fail,'\n',1,math.min(5,#fail))) or '')
end
function Dive:fire(now,manual,decision,prepared)
    if not manual and not cfg.autoDive then self:note('Auto Dive off',now); return false end
    if not manual and not cfg.enabled then self:note('Auto GK off',now); return false end
    if self.active then self:gate('Previous input still being observed',now); return false end
    if now<self.nextAttempt or now-S.lastDive<cfg.cooldown or now<S.diveUntil then self:gate('Cooldown',now); return false end
    if UIS:GetFocusedTextBox() then self:note('Text input focused',now); return false end
    local root,hum=character()
    if not root then self:note('No active character',now); return false end
    if readRoleAttribute()==false then self:note('Not GK',now); return false end
    if not S.goal and (not manual or not self.cfg.manualWithoutGoal) then self:note('Goal not calibrated',now); return false end
    self.state='Dispatching'; self.attempts=self.attempts+1
    if not prepared then releaseMovementKeys() end; releaseDive(); releasePointer()
    -- Freeze the automated movement controller during the action. Do not write CFrame
    -- or velocity; the game retains authority over the movement and dive animation.
    S.moveVector=Vector3.zero; S.moving=false
    local direction=prepared and prepared.vector or Vector3.zero
    if direction.Magnitude>0 then
        self.aimVector=direction; self.aimUntil=now+self.cfg.holdDirection
        self:driveDirection(hum,direction)
    else hum:Move(Vector3.zero,false); self.aimVector=nil; self.aimUntil=0 end
    S.diveUntil=now+math.max(cfg.divePause,cfg.diveHold+0.08,self.cfg.holdDirection+0.04)
    local hasButton=self:scan(false)~=nil
    local order=self:inputOrder(self.cfg.mode,UIS.TouchEnabled,hasButton)
    local errors={}; local success=false; local method='none'; local message=''
    local active=self:beginObservation(root,hum,now,manual,decision)
    active.direction=direction; active.lateralTravel=0; active.oppositeTravel=0
    active.directionLabel=prepared and prepared.label or 'Neutral'
    self.directionStats.last=active.directionLabel..' | input requested'
    self.audit.attempted=self.audit.attempted+1; self.audit.lastRoute=table.concat(order,' > ')
    for _,candidate in ipairs(order) do
        local stats=self:methodStats(candidate); stats.calls=stats.calls+1
        local ok,result,why
        if candidate=='keyboard' then ok,result,why=pcall(self.sendKeyboard,self,now)
        else ok,result,why=pcall(self.sendPointer,self,now,candidate) end
        if ok and result then
            success=true; method=candidate; message=tostring(why); stats.sent=stats.sent+1; stats.last=message
            self:auditEvent('Event sent',message,candidate); break
        end
        local reason=tostring(ok and why or result); stats.errors=stats.errors+1; stats.last=reason
        self:auditEvent('Input rejected',reason,candidate)
        table.insert(errors,candidate..': '..reason)
        releasePointer()
    end
    if success then
        S.lastDive=now; S.dives=S.dives+1; self.sent=self.sent+1; self.failed=0
        self.lastMethod=method; self.state='Input sent'; self.lastResult=message
        self.effect='Awaiting local observation'
        active.method=method
        if #errors>0 then self.lastResult=message..' | earlier errors: '..table.concat(errors,' | ') end
        self:note('Input sent: '..method,now,message)
        if manual then notify('Dive test',message) end
        return true
    end
    self:finishObservation('No event dispatched')
    self.failed=self.failed+1; self.state='Input failed'; self.lastResult=table.concat(errors,' | ')
    self.effect='No input dispatched'; self.nextAttempt=now+self.cfg.retryDelay*math.min(self.failed,self.cfg.failedLimit)
    releaseDive(); releasePointer(); releaseMovementKeys(); self.aimVector=nil; self.aimUntil=0; hum:Move(Vector3.zero,false)
    self:note('Input failed',now,self.lastResult); log('ERROR',self.lastResult)
    if manual then notify('Dive test failed',self.lastResult) end
    return false
end
-- V9: direction is prepared on earlier render frames, not at the same instant as Q.
-- Goal-relative lateral axes remain stable when the camera turns. No CFrame writes.
Dive.directionStats={queued=0,fired=0,cancelled=0,observed=0,travel=0,opposite=0,keyboardErrors=0,last='Waiting'}
function Dive:directionPlan(rootPosition,point,right,forceSide)
    if not right or not validVector(right) then return Vector3.zero,'Neutral',0 end
    right=flat(right)
    if right.Magnitude<0.01 then return Vector3.zero,'Neutral',0 end
    right=right.Unit
    local delta=point and flat(point-rootPosition) or Vector3.zero
    local side=forceSide or delta:Dot(right)
    if not forceSide and math.abs(side)<self.cfg.lateralThreshold then
        if not self.cfg.lateralOnly and delta.Magnitude>0.25 then return delta.Unit,'Direct',side end
        return Vector3.zero,'Center',side
    end
    if self.cfg.lateralOnly or forceSide then
        return right*(side>0 and 1 or -1),side>0 and 'Goal +side' or 'Goal -side',side
    end
    return delta.Magnitude>0.25 and delta.Unit or Vector3.zero,side>0 and 'Goal +side' or 'Goal -side',side
end
function Dive:driveDirection(hum,vector)
    -- Touch clients use native walking rather than relying on synthetic WASD.
    if self.cfg.directionKeyboard and not UIS.TouchEnabled and not MenuState.keyboardFailed then
        if not applyKeyboard(vector) then
            self.directionStats.keyboardErrors=self.directionStats.keyboardErrors+1
            MenuState.keyboardFailed=true
        end
    else releaseMovementKeys() end
    MenuState.motionRoute=UIS.TouchEnabled and 'Native (touch) / dive' or 'Native / dive'
    hum:Move(vector,false)
end
function Dive:prepareDuration(eta)
    local lead=math.clamp(self.cfg.directionLead,0.025,0.18)
    if type(eta)=='number' and finite(eta) then
        lead=math.min(lead,math.max(0.025,eta-cfg.latency-0.025))
    end
    return lead
end
function Dive:cancelPending(reason)
    if not self.pending then return end
    self.pending=nil; self:releaseJump(); self.directionStats.cancelled=self.directionStats.cancelled+1
    self.directionStats.last='Cancelled: '..reason
    releaseMovementKeys(); self.aimVector=nil; self.aimUntil=0
    self:gate(reason,os.clock())
end
-- Jump planning is based on the predicted interception height, not current ball height.
-- Native Humanoid jump; never modify jump power, position or velocity.
function Dive:jumpPlan(rootPosition,decision)
    if not self.cfg.autoJump or not decision or not decision.point or not validVector(decision.point) then return false,0,0 end
    local h=decision.point.Y-rootPosition.Y
    if h<self.cfg.jumpMinHeight or h>self.cfg.jumpMaxHeight then return false,h,0 end
    local lead=math.clamp(self.cfg.jumpLead,0.025,0.18)
    if type(decision.time)=='number' and finite(decision.time) then
        lead=math.min(lead,math.max(0.025,decision.time-cfg.latency-0.025))
    end
    return true,h,lead
end
function Dive:releaseJump()
    local j=self.jumpStats
    j.serial=j.serial+1
    if j.held then sendKey(Enum.KeyCode.Space,false); j.held=false end
end
function Dive:requestJump(now,hum,height)
    if not self.cfg.autoJump or not hum or hum.Health<=0 or UIS:GetFocusedTextBox() then return false end
    local j=self.jumpStats
    local root=hum.Parent and hum.Parent:FindFirstChild('HumanoidRootPart')
    if not root then return false end
    if hum.FloorMaterial==Enum.Material.Air then j.airborne=j.airborne+1; j.last='Already airborne'; return true end
    if now-j.lastAt<self.cfg.jumpCooldown then j.last='Jump cooldown'; return false end
    self:releaseJump()
    local token=j.serial
    local originY=root.Position.Y
    j.lastAt=now; j.attempts=j.attempts+1
    local ok,err=sendKey(Enum.KeyCode.Space,true)
    local method='Space'
    if ok then
        j.held=true
        task.delay(0.06,function()
            if j.serial~=token or not j.held then return end
            local released,message=sendKey(Enum.KeyCode.Space,false)
            j.held=false
            if not released then log('ERROR','Space release: '..tostring(message)) end
        end)
    else
        log('ERROR','Space input: '..tostring(err))
        method='Native fallback'
        ok,err=pcall(function() hum.Jump=true end)
    end
    if not ok then j.last='Jump request error: '..tostring(err); log('ERROR',j.last); return false end
    j.requested=j.requested+1
    j.last=string.format('%s requested | height %.1f',method,height)
    task.spawn(function()
        for i=1,8 do
            task.wait(0.035)
            if not S.alive or j.serial~=token or not root.Parent or player.Character~=hum.Parent then return end
            local state=hum:GetState()
            if root.Position.Y-originY>0.3 or root.AssemblyLinearVelocity.Y>2 or state==Enum.HumanoidStateType.Jumping then
                j.confirmed=j.confirmed+1; j.last=method..' | upward motion / jump state observed'; return
            end
        end
        if j.serial==token then j.unconfirmed=j.unconfirmed+1; j.last=method..' | jump not observed' end
    end)
    return true
end
function Dive:jumpReport()
    local j=self.jumpStats
    return string.format('Auto Jump: %s | requests %d/%d | already airborne %d\nObserved %d | not observed %d\n%s',tostring(self.cfg.autoJump),j.requested,j.attempts,j.airborne,j.confirmed,j.unconfirmed,j.last)
end
function Dive:dispatch(now,manual,decision)
    if self.pending then self:gate('Direction already pending',now); return false end
    if not decision then return self:fire(now,manual,decision,nil) end
    if self.active then self:gate('Previous input still being observed',now); return false end
    if now<self.nextAttempt or now-S.lastDive<cfg.cooldown or now<S.diveUntil then self:gate('Dive cooldown or recovery',now); return false end
    if not manual and (not cfg.enabled or not cfg.autoDive) then self:gate('Auto GK or Dive disabled',now); return false end
    if UIS:GetFocusedTextBox() then self:gate('Text input focused',now); return false end
    local root,hum=character()
    if not root or readRoleAttribute()==false then return false end
    local right=S.goal and S.goal.right
    if not right and manual and Workspace.CurrentCamera then right=Workspace.CurrentCamera.CFrame.RightVector end
    local vector,label,side=Vector3.zero,'Neutral',0
    if decision.forwardDive and S.goal then
        -- Use the goal-relative forward axis and an actual direction toward the ball.
        -- Do not route this through the lateral-only direction selector.
        local delta=decision.point and flat(decision.point-root.Position) or Vector3.zero
        if delta.Magnitude>0.25 and delta.Unit:Dot(S.goal.forward)>0.20 then
            vector,label,side=delta.Unit,'Forward dive',0
        else return false end
    elseif self.cfg.directionEnabled then
        vector,label,side=self:directionPlan(root.Position,decision.point,right,decision.forceSide)
    end
    local jump,height,jumpLead=self:jumpPlan(root.Position,decision)
    if jump then jump=self:requestJump(now,hum,height) end
    if vector.Magnitude<0.01 and not jump then return self:fire(now,manual,decision,nil) end
    releaseMovementKeys(); releaseDive(); releasePointer()
    local lead=math.max(self:prepareDuration(decision.time),jump and jumpLead or 0)
    self.pending={character=player.Character,serial=S.diveSerial,goal=S.goal,ball=S.ball,manual=manual,
        decision=decision,vector=vector,label=label,side=side,started=now,
        readyAt=now+lead,frames=0,jump=jump,
        maxWait=now+math.max(lead,math.min(decision.time and decision.time<0.24 and 0.055 or 0.10, math.max(self:prepareDuration(decision.time),
            type(decision.time)=='number' and decision.time-cfg.latency-0.025 or 0.18)))}
    S.moveVector=Vector3.zero; S.moving=false
    S.moveTarget=nil; S.lastTarget=nil; S.lastIssued=nil
    self.directionStats.queued=self.directionStats.queued+1
    self.directionStats.last=label..' | preparing direction'
    self.state=jump and 'Preparing high dive' or 'Preparing direction'
    self:driveDirection(hum,vector)
    return true
end
function Dive:advancePending(now,root,hum)
    local p=self.pending
    if not p then return false end
    if not S.alive or p.serial~=S.diveSerial or p.character~=player.Character or not root or not hum then
        self:cancelPending('Character or input reset'); return false
    end
    if readRoleAttribute()==false or UIS:GetFocusedTextBox() or (not p.manual and (not cfg.enabled or not cfg.autoDive or p.goal~=S.goal or p.ball~=S.ball or now<X.manualUntil)) then
        self:cancelPending('Direction conditions changed'); return false
    end
    if now-p.started>0.35 then self:cancelPending('Direction preparation timed out'); return false end
    if not p.manual and not p.decision.forwardDive then
        local ball,g=p.ball,p.goal
        local camera=Workspace.CurrentCamera
        if not ball or not ball.Parent or ball.Anchored or not g then
            self:cancelPending('Shot no longer live'); return false
        end
        -- The observation loop owns the shot evidence. Do not create a second
        -- camera-specific confirmation rule here; only reject changed ball motion.
        local evidence=self.shotEvidence
        if evidence and evidence.ball==ball and evidence.goal==g and evidence.at>=p.started and not evidence.confirmed then
            if evidence.reason=='Ball not advancing toward goal' or evidence.reason=='Slow or sideways motion' or evidence.reason=='Ball at or behind goal' then
                self:cancelPending('Shot evidence changed: '..evidence.reason); return false
            end
        end
        local raw=ball.AssemblyLinearVelocity
        if not validVector(raw) then
            self:cancelPending('Invalid ball velocity'); return false
        end
        -- A single zero or slow replicated velocity can occur between updates.
        -- Only cancel when the ball is demonstrably moving away from goal.
        if flat(raw).Magnitude>=12 and raw:Dot(g.forward)>4 then
            self:cancelPending('Shot moving away from goal'); return false
        end
    end
    self:driveDirection(hum,p.vector); p.frames=p.frames+1
    if now>=p.readyAt and p.frames>=1 then
        local observed=hum.MoveDirection
        local alignment=observed and flat(observed):Dot(p.vector) or 0
        local velocity=flat(root.AssemblyLinearVelocity):Dot(p.vector)
        p.alignment=alignment; p.lateralSpeed=velocity
        MenuState.motionAlignment=alignment; MenuState.motionSpeed=velocity
        -- The input request alone does not establish the character's direction.
        -- Give the controller extra frames when time permits, without stalling urgent actions.
        if p.vector.Magnitude>0.01 and alignment<0.45 and velocity<0.5 and now<p.maxWait then
            self.directionStats.last=string.format('%s | waiting for direction (%.2f)',p.label,alignment)
            return true
        end
        self.pending=nil
        self.directionStats.fired=self.directionStats.fired+1
        local fired=self:fire(now,p.manual,p.decision,p)
        self.directionStats.last=string.format('%s | %.0f ms | %d frames | alignment %.2f | lateral %.1f | %s',p.label,(now-p.started)*1000,p.frames,alignment,velocity,fired and 'event sent (not verified)' or 'not sent')
        if not fired then releaseMovementKeys(); self.aimVector=nil; self.aimUntil=0 end
    end
    return true
end
function Dive:directionReport()
    local d=self.directionStats
    return string.format('Prepared %d | fire attempts %d | cancelled %d\nDirectional observations %d | intended travel %d | opposite travel %d\nKeyboard direction errors %d\n%s',d.queued,d.fired,d.cancelled,d.observed,d.travel,d.opposite,d.keyboardErrors,d.last)..
        string.format('\nMovement: %s | alignment %.2f | projected speed %.1f\nEngine: %s | %s',MenuState.motionRoute,MenuState.motionAlignment,MenuState.motionSpeed,MenuState.phase,MenuState.reason)..'\n'..self:jumpReport()
end
function Dive:directionTests()
    local n,bad=0,{}
    local function check(name,condition) n=n+1; if not condition then table.insert(bad,name) end end
    local right=Vector3.new(1,0,0)
    local root=Vector3.zero
    for _,side in ipairs({-20,-5,-1,1,5,20}) do
        for _,depth in ipairs({-25,-5,0,5,25}) do
            local v,label=self:directionPlan(root,Vector3.new(side,10,depth),right,nil)
            if self.cfg.lateralOnly and math.abs(side)>=self.cfg.lateralThreshold then
                check('side '..side..'/'..depth,v:Dot(right)*(side>0 and 1 or -1)>0.99)
            end
        end
    end
    for _,side in ipairs({-1,1}) do
        for _,axis in ipairs({Vector3.new(1,0,0),Vector3.new(0,0,1),Vector3.new(-1,0,0),Vector3.new(0,0,-1)}) do
            local v=self:directionPlan(root,root,axis,side)
            check('forced lateral',math.abs(v:Dot(axis)-side)<0.001)
        end
    end
    for _,eta in ipairs({0,0.01,0.05,0.1,0.2,0.5,1,4}) do
        local lead=self:prepareDuration(eta)
        check('lead bounds',lead>=0.025 and lead<=0.18)
        check('lead budget',lead<=math.max(0.025,eta-cfg.latency-0.025)+0.00001)
    end
    return string.format('%d/%d direction checks passed',n-#bad,n)..(#bad>0 and (' | '..table.concat(bad,', ')) or '')
end

function Dive:observe(now)
    local active=self.active
    if not active then return end
    local root,hum=character()
    if not root or player.Character~=active.character then
        self:finishObservation('Character changed; result unknown'); self.effect='Character changed; result unknown'; self.state='Ready'; return
    end
    active.peakSpeed=math.max(active.peakSpeed,root.AssemblyLinearVelocity.Magnitude)
    active.peakDistance=math.max(active.peakDistance,(root.Position-active.position).Magnitude)
    if active.direction and active.direction.Magnitude>0 then
        local travel=flat(root.Position-active.position):Dot(active.direction)
        active.lateralTravel=math.max(active.lateralTravel or 0,travel)
        active.oppositeTravel=math.max(active.oppositeTravel or 0,-travel)
    end
    local animator=hum:FindFirstChildOfClass('Animator')
    if animator then
        pcall(function()
            for _,track in ipairs(animator:GetPlayingAnimationTracks()) do
                if not active.animations[track] then
                    active.animations[track]=true
                    local name=self:animationEvidence(track)
                    if name then active.namedAnimation=name end
                end
            end
        end)
    end
    if now>=active.untilTime then
        self:finishObservation()
    end
end
-- Pure, deterministic decision routine: used both in-game and by numerical tests.
function Dive:decide(data,settings)
    local c=settings or self.cfg
    if not data.enabled then return {fire=false,reason='Auto GK off'} end
    if not data.autoDive then return {fire=false,reason='Auto Dive off'} end
    if not data.goal then return {fire=false,reason='Goal not calibrated'} end
    if not data.ball then return {fire=false,reason='Ball not found'} end
    if data.blocked then return {fire=false,reason='Ball occluded'} end
    if data.depth< -2 then return {fire=false,reason='Ball behind goal'} end
    if data.hit and data.threat then
        if data.hit.time>=0 and data.hit.time<=c.goalLead+data.latency and data.confidence>=c.goalConfidence then
            if data.goalDistance<=c.goalReach and data.hitHeight<=c.goalMaxHeight then
                return {fire=true,reason='Predicted goal crossing',point=data.hit.point,time=data.hit.time}
            end
        end
    end
    if not c.nearEnabled then return {fire=false,reason='Near-ball trigger off'} end
    if data.nearTime<0 then return {fire=false,reason='Ball moving away'} end
    if data.speed<c.nearSpeed then return {fire=false,reason='Ball too slow'} end
    if data.closing<c.minClosing then return {fire=false,reason='Insufficient closing speed'} end
    if data.confidence<c.nearConfidence then return {fire=false,reason='Low prediction confidence'} end
    if data.nearTime>c.nearTime+data.latency then return {fire=false,reason='Ball arrival too early'} end
    if data.nearDistance>c.nearRange+c.margin then return {fire=false,reason='Ball outside dive reach'} end
    if data.nearHeight>c.maxHeight then return {fire=false,reason='Ball above dive height'} end
    if data.goalApproach<=0 then return {fire=false,reason='Ball not moving toward goal'} end
    return {fire=true,reason='Nearby incoming ball',point=data.nearPoint,time=data.nearTime}
end
function Dive:inputData(root,ball,p,v,a,hit,threat,depth,now)
    local actual=v
    if self.cfg.useRaw then
        local raw=ball.AssemblyLinearVelocity
        if validVector(raw) and raw.Magnitude>self.cfg.nearSpeed and raw:Dot(v)>=0 then actual=v:Lerp(raw,self.cfg.rawBlend) end
    end
    local delta=flat(p-root.Position)
    local relativeVelocity=flat(actual-root.AssemblyLinearVelocity)
    local squared=relativeVelocity:Dot(relativeVelocity)
    local closest=squared>0.01 and -delta:Dot(relativeVelocity)/squared or -1
    local closing=delta.Magnitude>0.01 and -delta.Unit:Dot(relativeVelocity) or 0
    local t=math.clamp(closest,0,self.cfg.nearTime+cfg.latency)
    local predicted=p+actual*t+a*(0.5*t*t)
    local predictedRoot=root.Position+flat(root.AssemblyLinearVelocity)*t
    local confidence=S.confidence
    if #S.history>=2 and actual.Magnitude>self.cfg.nearSpeed then confidence=math.max(confidence,0.15) end
    return {enabled=cfg.enabled,autoDive=cfg.autoDive,goal=S.goal~=nil,ball=true,blocked=ballOccluded(root,ball),
        depth=depth,hit=hit,threat=threat,latency=cfg.latency,confidence=confidence,
        goalDistance=hit and (hit.point-root.Position).Magnitude or math.huge,
        hitHeight=hit and math.abs(hit.point.Y-root.Position.Y) or math.huge,
        nearTime=closest,nearDistance=flat(predicted-predictedRoot).Magnitude,
        nearHeight=math.abs(predicted.Y-root.Position.Y),nearPoint=predicted,
        closing=closing,speed=actual.Magnitude,goalApproach=-actual:Dot(S.goal.forward),observedVelocity=actual}
end
-- Short-range forward challenge. Proximity is a heuristic, not proof of possession.
-- Use normal locomotion and the existing Q/touch action. Never teleport.
Dive.rush={status='Waiting',attempts=0,walks=0,lastScan=-math.huge,carrier=nil,lastBall=nil}
function Dive:rushPlan(now,root,ball,p,raw,depth,threat)
    local r,c=self.rush,self.cfg
    local function reject(reason) r.status=reason; return nil end
    if not c.autoRush or not cfg.autoDive or not cfg.enabled then return reject('Off') end
    if threat then return reject('Shot prediction has priority') end
    if not S.goal or not ball or not ball.Parent or ball.Anchored then return reject('No live ball') end
    if UIS:GetFocusedTextBox() then return reject('Text input') end
    if not validVector(raw) or flat(raw).Magnitude>c.rushMaxSpeed then return reject('Fast shot: normal save') end
    local g=S.goal
    local rel=flat(p-root.Position)
    local distance=rel.Magnitude
    local maxDepth=math.min(c.rushMaxDepth,cfg.maxAutoPositionDepth-5)
    if depth<0 or depth>maxDepth or distance<0.5 or distance>c.rushRange then return reject('Outside challenge range') end
    if rel.Unit:Dot(g.forward)<0.25 or math.abs(p.Y-root.Position.Y)>3 then return reject('Not a low forward ball') end
    if math.abs((p-g.center):Dot(g.right))>cfg.width+1 then return reject('Outside goal corridor') end
    if ballOccluded(root,ball) then return reject('Obstructed') end
    if now-r.lastScan>=0.06 or r.lastBall~=ball then
        r.lastScan=now; r.lastBall=ball; r.carrier=nil
        local best=c.rushControlRadius
        for _,other in ipairs(Players:GetPlayers()) do
            if other~=player then
                local ch=other.Character
                local part=ch and ch:FindFirstChild('HumanoidRootPart')
                local h=ch and ch:FindFirstChildOfClass('Humanoid')
                local known=player.Team~=nil and other.Team~=nil and not player.Neutral and not other.Neutral
                if part and h and h.Health>0 and ((known and other.Team~=player.Team) or (not known and c.rushUnknownTeam)) then
                    local gap=(part.Position-p).Magnitude
                    if gap<=best then best=gap; r.carrier=other end
                end
            end
        end
    end
    local carrier=r.carrier
    local part=carrier and carrier.Character and carrier.Character:FindFirstChild('HumanoidRootPart')
    if not part or (part.Position-p).Magnitude>c.rushControlRadius then return reject('No nearby potential ball carrier') end
    if distance<=c.rushDiveRange then
        if now<self.nextAttempt or now-S.lastDive<cfg.cooldown or self.active then return reject('Dive cooldown') end
        r.status='Forward Q requested'
        return {fire=true,forwardDive=true,point=p,time=0.05,reason='Close-range forward challenge'}
    end
    local target=p-rel.Unit*math.max(2,c.rushDiveRange-2)
    local lateral=math.clamp((target-g.center):Dot(g.right),-cfg.width,cfg.width)
    local forward=math.clamp((target-g.center):Dot(g.forward),cfg.depth,maxDepth)
    local destination=g.center+g.right*lateral+g.forward*forward
    r.status='Approaching nearby ball'; r.walks=r.walks+1
    return {walk=Vector3.new(destination.X,root.Position.Y,destination.Z)}
end
function Dive:rushReport()
    local r=self.rush
    return string.format('%s | Forward requests: %d',r.status,r.attempts)
end
-- Goal-directed motion verification. A physical velocity and a forecast alone
-- cannot prove a player's intention; this conservative gate rejects weak motion.
function Dive:shotEvidenceDecision(d)
    if not d.live then return false,'No live shot' end
    if not d.threat then return false,'No goal crossing predicted' end
    if d.depth<=0 then return false,'Ball at or behind goal' end
    if d.speed<22 or d.toward<12 then return false,'Slow or sideways motion' end
    if d.stale then return false,'Physical position not updating' end
    if d.observed and d.observedToward<3 then return false,'Ball not advancing toward goal' end
    if d.observed and d.observedSpeed<9 then return false,'Physical position nearly stationary' end
    -- Fast, geometrically aligned physical velocity is sufficient for an
    -- immediate decision when no contrary physical observation exists.
    -- A camera transition by itself is not a reason to discard this evidence.
    if d.speed>=48 and d.toward>=26 and d.rawAligned then
        return true,'Fast goal-directed motion'
    end
    if d.cinematic and not (d.observed and d.observedToward>=10 and d.observedSpeed>=16) then
        return false,'Cinematic: waiting for physical displacement'
    end
    if d.speed>=48 and d.toward>=26 and d.observed and d.observedToward>=15 then
        return true,'Fast goal-directed motion'
    end
    if d.frames>=2 and d.observed and d.observedToward>=10 and d.observedSpeed>=16 then
        return true,'Sustained goal-directed motion'
    end
    return false,'Waiting for shot confirmation'
end
function Dive:verifyShot(now,ball,p,hit,threat,depth)
    local g=S.goal
    local camera=Workspace.CurrentCamera
    local cinematic=camera and camera.CameraType==Enum.CameraType.Scriptable or false
    local live=g and ball and ball.Parent and not ball.Anchored
    if not live then self.shotEvidence=nil; return false,'No live shot' end
    local raw=ball.AssemblyLinearVelocity
    if not validVector(raw) or not validVector(p) then self.shotEvidence=nil; return false,'Invalid physical motion' end
    local speed=flat(raw).Magnitude
    local toward=-raw:Dot(g.forward)
    local prior=self.shotEvidence
    if not prior or prior.ball~=ball or prior.goal~=g or now-prior.at>0.12 then prior=nil end
    -- Replicated positions can stay identical for several local frames.
    -- Only calculate observed velocity across distinct physical samples;
    -- carry the last observation briefly, then reject stale motion.
    local sampleAt=prior and prior.sampleAt or now
    local samplePosition=prior and prior.samplePosition or p
    local observedAt=prior and prior.observedAt or nil
    local observedToward=prior and prior.observedToward or 0
    local observedSpeed=prior and prior.observedSpeed or 0
    local dt=now-sampleAt
    local delta=p-samplePosition
    if dt>=0.005 and delta.Magnitude>=0.04 then
        local motion=delta/dt
        if validVector(motion) then
            observedAt=now; observedToward=-motion:Dot(g.forward); observedSpeed=flat(motion).Magnitude
        end
        sampleAt=now; samplePosition=p
    end
    local observed=observedAt~=nil and now-observedAt<=0.10
    local stale=now-sampleAt>0.10
    local projected=crossing(p,raw,Vector3.zero,g,math.max(0.3,cfg.horizon))
    local aligned=projected~=nil and math.abs(projected.x)<=cfg.width+1.5 and projected.y>=-4 and projected.y<=cfg.height+2
    local frames=threat and toward>=12 and speed>=22 and ((prior and prior.frames or 0)+1) or 0
    if (observed and observedToward<3) or stale then frames=0 end
    local pass,reason=self:shotEvidenceDecision({live=true,threat=not not (threat or aligned),depth=depth,speed=speed,toward=toward,
        observed=observed,observedToward=observedToward,observedSpeed=observedSpeed,rawAligned=aligned,frames=frames,
        cinematic=cinematic,stale=stale})
    self.shotEvidence={ball=ball,goal=g,at=now,sampleAt=sampleAt,samplePosition=samplePosition,observedAt=observedAt,
        observedToward=observedToward,observedSpeed=observedSpeed,frames=frames,reason=reason,confirmed=pass,cinematic=cinematic}
    return pass,reason
end
function Dive:tick(now,root,ball,p,v,a,hit,threat,depth)
    if not cfg.autoDive then self:note('Auto Dive off',now); return end
    local data=self:inputData(root,ball,p,v,a,hit,threat,depth,now)
    data=self:refineData(data,root,p,data.observedVelocity or v,a)
    local settings=self:settingsForDecision()
    local decision=self:decide(data,settings)
    if not decision.fire and P.direction and P.direction.options.enabled then
        local alternative,reason=self:interceptionDecision(data,settings,P.direction.forecast,root.Position)
        if alternative then decision=alternative; self.audit.interceptAccepted=self.audit.interceptAccepted+1
        else self.audit.interceptRejected=self.audit.interceptRejected+1; self.audit.lastInterceptReason=reason end
    end
    local confirmed,shotReason=self:verifyShot(now,ball,p,hit,threat,depth)
    if not confirmed then
        decision={fire=false,reason=shotReason}
    elseif not decision.fire and not data.blocked and S.goal then
        -- An independently confirmed fast shot should not need the history
        -- confidence gate a second time. Project it to the keeper's plane.
        local g=S.goal
        local raw=ball.AssemblyLinearVelocity
        if validVector(raw) then
            local goalHit=crossing(p,raw,Vector3.zero,g,cfg.horizon)
            if goalHit and math.abs(goalHit.x)<=cfg.width+1 and goalHit.y>=-4 and goalHit.y<=cfg.height+1 then
                local plane=math.max(0.1,(root.Position-g.center):Dot(g.forward))
                local t=(depth-plane)/math.max(0.001,-raw:Dot(g.forward))
                -- The ball may already be at the keeper's plane, but not yet
                -- at the goal line: use its current position in that case.
                t=math.clamp(t,0,goalHit.time)
                local point=p+raw*t
                local delta=point-root.Position
                if t<=settings.goalLead+data.latency and flat(delta).Magnitude<=settings.goalReach and math.abs(delta.Y)<=settings.goalMaxHeight then
                    decision={fire=true,reason='Confirmed direct interception',point=point,time=t}
                end
            end
        end
    end
    self.audit.lastGate=decision.reason; self.audit.lastGateAt=now
    if decision.fire and decision.reason~='Confirmed direct interception' and P.direction and P.direction.options.enabled then
        local f=P.direction.forecast
        local h=f and f.save
        if h and threat and h.time<=cfg.diveTime+cfg.latency and (h.point-root.Position).Magnitude<=cfg.diveRange+2 then
            decision.point=h.point; decision.time=h.time
        end
    end
    self.previous=data
    if self.cfg.debug then
        pushLimited(self.samples,{time=now,reason=decision.reason,fire=decision.fire,
            speed=data.speed,closing=data.closing,distance=data.nearDistance,eta=data.nearTime,
            confidence=data.confidence,goalDistance=data.goalDistance},self.cfg.history)
    end
    self.rush.walkTarget=nil
    if decision.fire then
        self.rush.status='Normal shot save has priority'
        self:dispatch(now,false,decision)
    else
        local rush=self:rushPlan(now,root,ball,p,ball.AssemblyLinearVelocity,depth,threat)
        if rush and rush.fire then
            if self:dispatch(now,false,rush) then self.rush.attempts=self.rush.attempts+1 end
        elseif rush and rush.walk then self.rush.walkTarget=rush.walk
        else self:note(decision.reason,now) end
    end
end
function Dive:summary()
    local p=self.previous
    local details=p and string.format('\nSpeed %.1f | closing %.1f\nNear %.1f studs | ETA %.2fs | confidence %.0f%%\nGoal crossing distance %.1f',p.speed,p.closing,p.nearDistance,p.nearTime,p.confidence*100,p.goalDistance) or '\nNo shot data'
    return string.format('%s | %s\nAttempts %d | sent %d | failures %d\nInput %s | %s\n%s%s\nShot filter: %s',self.state,self.reason,self.attempts,self.sent,self.failed,self.lastMethod,self.effect,self.lastResult,details,self.shotEvidence and self.shotEvidence.reason or 'Waiting')
end
function Dive:report()
    local output={self:summary(),'--- Recent dive events ---'}
    for i=math.max(1,#self.events-8),#self.events do local e=self.events[i]; table.insert(output,e.state..': '..e.reason..' '..e.details) end
    return table.concat(output,'\n')
end
function Dive:controlReport()
    local output={self.inspection,'Q is shown in the supplied gameplay recording.'}
    for _,c in ipairs(self.controls) do table.insert(output,string.format('%d | %s | %s | %s',c.score,c.clickable and 'button' or 'label',c.label~='' and c.label or c.name,c.path)) end
    return table.concat(output,'\n')
end
function Dive:resetDiagnostics()
    self.events={}; self.samples={}; self.rejects={}; self.attempts=0; self.sent=0; self.failed=0; self.lastResult='Cleared'
    self.audit.methods={}; self.audit.history={}; self.audit.observed=0; self.audit.unverified=0; self.audit.cancelled=0; self.audit.attempted=0; self.audit.interceptAccepted=0; self.audit.interceptRejected=0
end

-- GK V5: deterministic test suite and local shot-replay diagnostics. All replay
-- operations run on saved numerical samples, never on a live player or ball.
function Dive:copyTable(source)
    local copy={}
    for k,v in pairs(source) do copy[k]=v end
    return copy
end
function Dive:settingsForDecision()
    local c=self:copyTable(self.cfg)
    c.goalLead=cfg.diveTime; c.goalConfidence=cfg.minDiveConfidence; c.goalReach=cfg.diveRange
    return c
end
function Dive:testFixture()
    return {enabled=true,autoDive=true,goal=true,ball=true,blocked=false,depth=20,
        hit={time=0.18,point=Vector3.new(2,3,0)},threat=true,latency=0.06,confidence=0.9,
        goalDistance=8,hitHeight=3,nearTime=0.18,nearDistance=6,nearHeight=3,
        nearPoint=Vector3.new(2,3,1),closing=32,speed=45,goalApproach=40}
end
function Dive:testSettings()
    return {goalLead=0.40,goalConfidence=0.25,goalReach=19,goalMaxHeight=14,
        nearEnabled=true,nearRange=13,nearTime=0.32,nearSpeed=9,minClosing=5,
        margin=2.5,maxHeight=11,nearConfidence=0.12}
end
function Dive:testDecisions()
    local failures={}; local checks=0; local settings=self:testSettings()
    local function check(name,condition,details)
        checks=checks+1
        if not condition then table.insert(failures,name..(details and ': '..details or '')) end
    end
    local function decision(name,overrides,expected,expectedReason,settingsOverrides,dropHit)
        local data=self:testFixture()
        for k,v in pairs(overrides or {}) do data[k]=v end
        if dropHit then data.hit=nil end
        local c=self:copyTable(settings)
        for k,v in pairs(settingsOverrides or {}) do c[k]=v end
        local d=self:decide(data,c)
        check(name,d.fire==expected and (not expectedReason or d.reason==expectedReason),d.reason)
        if d.fire then check(name..' has finite time',finite(d.time) and d.time>=0) end
    end
    decision('Goal prediction',{},true,'Predicted goal crossing')
    decision('Engine disabled',{enabled=false},false,'Auto GK off')
    decision('Dive disabled',{autoDive=false},false,'Auto Dive off')
    decision('No goal',{goal=false},false,'Goal not calibrated')
    decision('No ball',{ball=false},false,'Ball not found')
    decision('Occlusion',{blocked=true},false,'Ball occluded')
    decision('Behind goal',{depth=-3},false,'Ball behind goal')
    decision('Nearby fallback',{threat=false},true,'Nearby incoming ball',nil,true)
    decision('Missing prediction',{threat=true},true,'Nearby incoming ball',nil,true)
    decision('False threat',{threat=false,nearTime=2},false,'Ball arrival too early')
    decision('Stationary',{threat=false,speed=0},false,'Ball too slow')
    decision('Receding',{threat=false,nearTime=-0.1},false,'Ball moving away')
    decision('Parallel',{threat=false,closing=0},false,'Insufficient closing speed')
    decision('Too far',{threat=false,nearDistance=16},false,'Ball outside dive reach')
    decision('Too high',{threat=false,nearHeight=12},false,'Ball above dive height')
    decision('Opposite goal',{threat=false,goalApproach=-1},false,'Ball not moving toward goal')
    decision('Uncertain fallback',{threat=false,confidence=0.1},false,'Low prediction confidence')
    decision('Fallback disabled',{threat=false},false,'Near-ball trigger off',{nearEnabled=false})
    decision('Crossing beyond reach',{goalDistance=25},true,'Nearby incoming ball')
    decision('Crossing above max height',{hitHeight=20,nearHeight=20},false,'Ball above dive height')
    decision('Low model confidence but valid fallback',{confidence=0.2},true,'Nearby incoming ball')
    decision('At near time threshold',{threat=false,nearTime=0.38},true,'Nearby incoming ball')
    decision('Beyond near time threshold',{threat=false,nearTime=0.381},false,'Ball arrival too early')
    decision('At reach threshold',{threat=false,nearDistance=15.5},true,'Nearby incoming ball')
    decision('Beyond reach threshold',{threat=false,nearDistance=15.51},false,'Ball outside dive reach')
    decision('Latency allowance disabled',{threat=false,nearTime=0.35,latency=0},false,'Ball arrival too early')
    decision('Configured shorter lead',{nearTime=0.7},false,'Ball arrival too early',{goalLead=0.05})
    decision('Configured longer lead',{hit={time=0.65,point=Vector3.zero}},true,'Predicted goal crossing',{goalLead=0.7})
    decision('Minimum confidence changed',{confidence=0.3,nearTime=0.7},false,'Ball arrival too early',{goalConfidence=0.4})
    -- Test independently generated one-variable sweeps against mathematical boundaries.
    for _,time in ipairs({0,0.05,0.1,0.2,0.3,0.4,0.6,1.0}) do
        for _,latency in ipairs({0,0.04,0.1,0.2}) do
            local d=self:testFixture(); d.threat=false; d.hit=nil; d.nearTime=time; d.latency=latency
            local result=self:decide(d,settings)
            check(string.format('Timing %.2f/%.2f',time,latency),result.fire==(time<=settings.nearTime+latency))
        end
    end
    for _,distance in ipairs({0,2,6,10,13,15.5,16,22,40}) do
        for _,reach in ipairs({4,8,13,20}) do
            local d=self:testFixture(); d.threat=false; d.hit=nil; d.nearDistance=distance
            local c=self:copyTable(settings); c.nearRange=reach
            local result=self:decide(d,c)
            check(string.format('Reach %.1f/%.1f',distance,reach),result.fire==(distance<=reach+c.margin))
        end
    end
    for _,speed in ipairs({0,4,9,12,45,100}) do
        for _,closing in ipairs({-15,0,3,5,15,40}) do
            local d=self:testFixture(); d.threat=false; d.hit=nil; d.speed=speed; d.closing=closing
            local result=self:decide(d,settings)
            check(string.format('Speed %.1f/%.1f',speed,closing),result.fire==(speed>=settings.nearSpeed and closing>=settings.minClosing))
        end
    end
    for _,confidence in ipairs({0,0.05,0.12,0.24,0.25,0.5,1}) do
        local d=self:testFixture(); d.threat=false; d.hit=nil; d.confidence=confidence
        check('Near confidence '..confidence,self:decide(d,settings).fire==(confidence>=settings.nearConfidence))
        d.threat=true; d.hit={time=0.2,point=Vector3.zero}; d.nearTime=2
        check('Goal confidence '..confidence,self:decide(d,settings).fire==(confidence>=settings.goalConfidence))
    end
    for _,case in ipairs({{'Dive',true},{'GK Dive',true},{'Inmersión (GK)',true},{'INMERSIÓN GK',true},
        {'Goalkeeper Dive',true},{'Atajada',true},{'Estirada',true},{'Q',false},{'Regatear',false},
        {'Pase',false},{'Patada',false},{'Robar',false},{'Settings',false},{'Auto Dive',false}}) do
        check('Label '..case[1],(self:labelScore(case[1])>0)==case[2])
    end
    local oldFallback=self.cfg.autoFallback; local oldPrefer=self.cfg.preferTouch
    self.cfg.autoFallback=true; self.cfg.preferTouch=false
    check('Automatic defaults to keyboard',self:inputOrder('auto',true,true)[1]=='keyboard')
    check('No pointer without control',#self:inputOrder('auto',true,false)==1)
    check('Manual touch selected',self:inputOrder('touch',true,true)[1]=='touch')
    check('Manual mouse selected',self:inputOrder('mouse',false,true)[1]=='mouse')
    self.cfg.preferTouch=true
    check('Touch preference',self:inputOrder('auto',true,true)[1]=='touch')
    self.cfg.autoFallback=false
    check('Disable fallback keyboard',#self:inputOrder('keyboard',true,true)==1)
    check('Disable fallback touch',#self:inputOrder('touch',true,true)==1)
    self.cfg.autoFallback=oldFallback; self.cfg.preferTouch=oldPrefer
    local message=string.format('%d/%d dive logic checks passed',checks-#failures,checks)
    self.tests=message
    if #failures>0 then self.tests=self.tests..'\n'..table.concat(failures,'\n',1,math.min(8,#failures)) end
    return self.tests,checks,#failures
end
-- Summarize local decision data without inferring save or match results.
function Dive:sampleReport()
    if #self.samples==0 then return 'No sampled decisions. Enable diagnostics and wait for a tracked ball.' end
    local reasons={}; local ready=0; local minEta=math.huge; local maxSpeed=0; local maxClosing=0
    local near=math.huge; local sumConf=0; local total=0
    for _,s in ipairs(self.samples) do
        reasons[s.reason]=(reasons[s.reason] or 0)+1
        if s.fire then ready=ready+1 end
        if s.eta>=0 then minEta=math.min(minEta,s.eta) end
        maxSpeed=math.max(maxSpeed,s.speed); maxClosing=math.max(maxClosing,s.closing)
        near=math.min(near,s.distance); sumConf=sumConf+s.confidence; total=total+1
    end
    local ranked={}
    for reason,count in pairs(reasons) do table.insert(ranked,{reason=reason,count=count}) end
    table.sort(ranked,function(a,b) return a.count>b.count end)
    local result={string.format('Samples %d | valid triggers %d',total,ready),
        string.format('Fastest ball %.1f | closest estimated approach %.1f',maxSpeed,near),
        string.format('Max closing %.1f | mean confidence %.0f%%',maxClosing,100*sumConf/total),
        string.format('Minimum positive ETA %s',minEta<math.huge and string.format('%.3fs',minEta) or 'none')}
    for i=1,math.min(8,#ranked) do table.insert(result,string.format('%d: %s',ranked[i].count,ranked[i].reason)) end
    return table.concat(result,'\n')
end
function Dive:historyReport()
    if #self.events==0 then return 'No event history' end
    local out={}; local endTime=self.events[#self.events].t
    for i=math.max(1,#self.events-14),#self.events do
        local e=self.events[i]
        table.insert(out,string.format('%+.2fs | %s | %s',e.t-endTime,e.state,e.reason))
    end
    return table.concat(out,'\n')
end
function Dive:availabilityReport()
    local result={}
    local root,hum=character()
    local role=readRoleAttribute()
    table.insert(result,'Character: '..(root and 'ready' or 'not ready'))
    table.insert(result,'GK role: '..(role==true and 'confirmed' or role==false and 'not GK' or 'not exposed'))
    table.insert(result,'Goal: '..(S.goal and 'calibrated' or 'missing'))
    table.insert(result,'Ball: '..(S.ball and 'tracked' or 'missing'))
    table.insert(result,'Touch enabled: '..tostring(UIS.TouchEnabled))
    table.insert(result,'Keyboard enabled: '..tostring(UIS.KeyboardEnabled))
    local vim=safe(function() return game:GetService('VirtualInputManager') end)
    table.insert(result,'Virtual input service lookup: '..(vim and 'available; permissions not checked' or 'unavailable'))
    table.insert(result,'Dive input mode: '..self.cfg.mode..' | Q/key: '..cfg.diveKey)
    table.insert(result,'Last input: '..self.lastMethod..' | '..self.lastResult)
    table.insert(result,'Effect: '..self.effect)
    if hum then table.insert(result,'Humanoid state: '..tostring(safe(function() return hum:GetState() end))) end
    return table.concat(result,'\n')
end

-- Closest-approach refinement. The ball can curve while the goalkeeper moves.
-- Project the relative position onto the horizontal field plane and search the
-- short prediction window for the minimum separation. Never assume this means
-- the game will accept a save; it only refines the numerical trigger.
Dive.cfg.refineApproach=true
Dive.cfg.approachSteps=12
Dive.cfg.approachIterations=8
Dive.cfg.approachWindow=0.85
Dive.cfg.approachAcceleration=160
Dive.cfg.approachRootSpeed=35
function Dive:trajectoryPoint(p,v,a,t)
    return p+v*t+a*(0.5*t*t)
end
function Dive:approachDistance(p,v,a,t)
    local delta=flat(self:trajectoryPoint(p,v,a,t))
    return delta:Dot(delta)
end
function Dive:estimateApproach(p,v,a,window,steps,iterations)
    if not validVector(p) or not validVector(v) or not validVector(a) then return nil end
    window=math.clamp(window,0.05,1.5)
    steps=math.floor(math.clamp(steps,4,32)); iterations=math.floor(math.clamp(iterations,2,16))
    local bestT,bestDistance=0,self:approachDistance(p,v,a,0)
    local spacing=window/steps
    for i=1,steps do
        local t=i*spacing; local d=self:approachDistance(p,v,a,t)
        if d<bestDistance then bestDistance=d; bestT=t end
    end
    -- Refine only the best neighboring bracket. This avoids unstable closed-form
    -- cubic roots when the estimated acceleration is nearly zero.
    local lo=math.max(0,bestT-spacing); local hi=math.min(window,bestT+spacing)
    for _=1,iterations do
        local t1=lo+(hi-lo)/3; local t2=hi-(hi-lo)/3
        local d1=self:approachDistance(p,v,a,t1); local d2=self:approachDistance(p,v,a,t2)
        if d1<bestDistance then bestDistance=d1; bestT=t1 end
        if d2<bestDistance then bestDistance=d2; bestT=t2 end
        if d1<d2 then hi=t2 else lo=t1 end
    end
    local final=self:trajectoryPoint(p,v,a,bestT)
    return {time=bestT,distance=math.sqrt(math.max(0,bestDistance)),vertical=math.abs(final.Y),relative=final}
end
function Dive:refineData(data,root,p,velocity,acceleration)
    if not self.cfg.refineApproach or data.nearTime<0 then return data end
    local rootV=flat(root.AssemblyLinearVelocity)
    if rootV.Magnitude>self.cfg.approachRootSpeed then rootV=rootV.Unit*self.cfg.approachRootSpeed end
    local acc=acceleration
    if not validVector(acc) then acc=Vector3.zero end
    local planar=flat(acc)
    if planar.Magnitude>self.cfg.approachAcceleration then
        planar=planar.Unit*self.cfg.approachAcceleration; acc=Vector3.new(planar.X,acc.Y,planar.Z)
    end
    local approach=self:estimateApproach(p-root.Position,velocity-rootV,acc,
        self.cfg.approachWindow,self.cfg.approachSteps,self.cfg.approachIterations)
    if not approach then return data end
    -- A shot whose closest point is at the search boundary may still be far away.
    -- Preserve the analytical ETA in that case so the gate does not fire early.
    if approach.time>=self.cfg.approachWindow-0.002 and data.nearTime>approach.time then return data end
    data.nearTime=approach.time
    data.nearDistance=approach.distance
    data.nearHeight=approach.vertical
    data.nearPoint=self:trajectoryPoint(p,velocity,acc,approach.time)
    return data
end
function Dive:trajectoryTests()
    local checks,failures=0,{}
    local function assertCheck(name,condition,details)
        checks=checks+1
        if not condition then table.insert(failures,name..': '..tostring(details or 'failed')) end
    end
    local function estimate(p,v,a,window)
        return self:estimateApproach(p,v,a,window or 0.85,16,12)
    end
    local zero=Vector3.zero
    local straight=estimate(Vector3.new(12,0,0),Vector3.new(-40,0,0),zero)
    assertCheck('Straight incoming ETA',math.abs(straight.time-0.3)<0.005,straight.time)
    assertCheck('Straight incoming distance',straight.distance<0.2,straight.distance)
    local miss=estimate(Vector3.new(12,2,5),Vector3.new(-40,0,0),zero)
    assertCheck('Parallel miss distance',math.abs(miss.distance-5)<0.01,miss.distance)
    assertCheck('Vertical separation',math.abs(miss.vertical-2)<0.001,miss.vertical)
    local away=estimate(Vector3.new(10,0,0),Vector3.new(30,0,0),zero)
    assertCheck('Receding ball boundary',away.time<0.001,away.time)
    local stationary=estimate(Vector3.new(7,0,0),zero,zero)
    assertCheck('Stationary distance',math.abs(stationary.distance-7)<0.001,stationary.distance)
    local accelerated=estimate(Vector3.new(16,0,0),Vector3.new(-20,0,0),Vector3.new(-40,0,0))
    local expected=(-20+math.sqrt(400+1280))/40
    assertCheck('Accelerating incoming ETA',math.abs(accelerated.time-expected)<0.006,accelerated.time)
    assertCheck('Accelerating incoming distance',accelerated.distance<0.25,accelerated.distance)
    local curved=estimate(Vector3.new(16,3,7),Vector3.new(-40,0,0),Vector3.new(0,-10,-80))
    assertCheck('Curved trajectory reduces miss',curved.distance<2,curved.distance)
    local short=estimate(Vector3.new(40,0,0),Vector3.new(-20,0,0),zero,0.2)
    assertCheck('Window bound',short.time<=0.2+1e-8 and short.time>=0.19,short.time)
    assertCheck('Short horizon distance',math.abs(short.distance-36)<0.01,short.distance)
    -- Sweep straight-line solutions with known analytical closest points. This
    -- tests direction, lateral miss, speed, and time independently of the solver.
    for _,distance in ipairs({4,8,12,20,35}) do
        for _,speed in ipairs({10,25,50,80}) do
            for _,lateral in ipairs({0,3,10}) do
                local result=estimate(Vector3.new(lateral,1,distance),Vector3.new(0,0,-speed),zero)
                local exactTime=math.min(0.85,distance/speed)
                local exactDistance=math.sqrt(lateral*lateral+(distance-speed*exactTime)^2)
                assertCheck('Linear ETA',math.abs(result.time-exactTime)<0.007,result.time)
                assertCheck('Linear miss',math.abs(result.distance-exactDistance)<0.4,result.distance)
            end
        end
    end
    local text=string.format('%d/%d approach checks passed',checks-#failures,checks)
    if #failures>0 then text=text..'\n'..table.concat(failures,'\n',1,math.min(6,#failures)) end
    return text,checks,#failures
end

local function findDiveButton(force) return Dive:scan(force) end
local function recordMovementTrace(now,root)
    if not cfg.traceMovement then return end
    if #P.trace>0 and now-P.trace[#P.trace].time<0.2 then return end
    local velocity=root.AssemblyLinearVelocity
    pushLimited(P.trace,{time=now,position=root.Position,velocity=velocity,target=S.moveTarget,state=S.status},90)
end
local function traceSummary()
    if #P.trace<2 then return 'Movement trace: no samples' end
    local distance,maxSpeed,jumps=0,0,0
    for i=2,#P.trace do
        local a,b=P.trace[i-1],P.trace[i]
        local dt=b.time-a.time
        local d=flat(b.position-a.position).Magnitude
        distance=distance+d
        if dt>0 then maxSpeed=math.max(maxSpeed,d/dt) end
        if dt>0 and d/dt>cfg.traceJumpSpeed then jumps=jumps+1 end
    end
    return string.format('Movement trace: %d samples\nDistance: %.1f studs | max sampled speed %.1f\nLarge observed transitions: %d',#P.trace,distance,maxSpeed,jumps)
end

-- V4 recognition layer: strict semantic identity, bounded candidate scoring,
-- goal-post pairing, and a stabilizing arrival controller. All objects remain
-- unchanged; this layer reads public client replicas and creates local drawings.
local Q={ballScores={},ballSummary='',candidateMargin=0,selectedScore=0,seen=0,
    lastScan=0,lastChosenAt=0,goalPairs=0,goalRejected=0,goalPaths={},rolePaths={},
    roleScreen='',roleInspectAt=0,arrivalState='Waiting',arrivalSpeed=0,arrivalError=0,
    lastDirection=Vector3.zero,lastDesired=Vector3.zero,lastTurn=0,lastSwitch=0,
    settleSince=nil,stalls=0,roleGuard='',geometrySource='',lastGoalValidation=0,
    selectedGoalAt=0,roleVerified=false,roleVerification='Unverified',lastTeam=nil,
    lastGoalDistance=0,goalScanDuration=0,ballScanDuration=0,searchCount=0}
local function semanticBallName(name)
    local n=trim(name or '')
    if n=='football' or n=='soccerball' or n=='matchball' or n=='gameball' or n=='ball' or n=='futbol' or n=='balon' then return true end
    return false
end
local function positiveBallMetadata(obj)
    if not obj then return 0 end
    local best=0
    local ok,attrs=pcall(function() return obj:GetAttributes() end)
    if ok then
        for k,v in pairs(attrs) do
            local n=trim(k)
            if (n=='isball' or n=='isfootball' or n=='ismatchball' or n=='isgameball') and v==true then best=math.max(best,110) end
            if (n=='objecttype' or n=='entitytype' or n=='itemtype' or n=='kind') and type(v)=='string' and semanticBallName(v) then best=math.max(best,105) end
        end
    end
    local ok2,tags=pcall(function() return CollectionService:GetTags(obj) end)
    if ok2 then
        for _,tag in ipairs(tags) do
            if semanticBallName(tag) then best=math.max(best,112) end
        end
    end
    return best
end
local function ballIdentity(part)
    if not part:IsA('BasePart') then return 0,'not a part' end
    if part.Name:sub(1,10)=='EclipseGK_' then return 0,'local visual' end
    local parent=part.Parent
    if not parent or part:FindFirstAncestorOfClass('Accessory') or part:FindFirstAncestorOfClass('Tool') then return 0,'accessory or tool' end
    local model=part:FindFirstAncestorOfClass('Model')
    if model and model:FindFirstChildOfClass('Humanoid') then return 0,'character' end
    if part.Anchored and not cfg.trackAnchoredBall then return 0,'anchored' end
    local pname=trim(part.Name); local parentName=trim(parent.Name); local configured=trim(cfg.name)
    -- Explicitly reject action/effect parts even when nested under the ball model.
    if pname=='kick' or pname=='kickball' or pname=='shoot' or pname=='shot' or pname:find('hitbox',1,true) or pname:find('effect',1,true) or pname:find('trail',1,true) or pname:find('dummy',1,true) or pname:find('preview',1,true) then
        return 0,'action/effect geometry'
    end
    local identity,why=0,'no semantic match'
    if configured~='' and pname==configured then identity,why=120,'configured part name' end
    if not cfg.exact then
        if semanticBallName(part.Name) then identity,why=math.max(identity,105),'exact ball name' end
        if semanticBallName(parent.Name) and identity<95 and part:IsA('Part') and part.Shape==Enum.PartType.Ball then identity,why=95,'spherical ball model child' end
        local meta=positiveBallMetadata(part)
        if meta>identity then identity,why=meta,'tag or attribute' end
        if cfg.allowPartialBallName and configured~='' and #configured>=4 and pname:find(configured,1,true) and identity<60 then identity,why=60,'partial configured name' end
    end
    if identity==0 then return 0,why end
    local size=part.Size
    local largest=math.max(size.X,size.Y,size.Z)
    local smallest=math.min(size.X,size.Y,size.Z)
    if largest>cfg.maxBallSize or smallest<cfg.minBallSize then return 0,'size outside limits' end
    local ratio=smallest/math.max(largest,0.001)
    if ratio<cfg.minBallRoundness then return 0,'elongated candidate' end
    if part.Transparency>=0.99 and not cfg.allowInvisibleBall then return 0,'invisible candidate' end
    if ratio>0.75 then identity=identity+6 end
    if part:IsA('Part') and part.Shape==Enum.PartType.Ball then identity=identity+8 end
    if part.Anchored then identity=identity-10 end
    return identity,why
end
nameScore=function(part) local score=ballIdentity(part); return score end
local function physicalBallScore(part,origin,now)
    local score,why=ballIdentity(part)
    if score==0 then return nil,why end
    local p=part.Position; local v=part.AssemblyLinearVelocity
    if not validVector(p) or not validVector(v) then return nil,'nonfinite observation' end
    local d=(p-origin).Magnitude
    if d>cfg.ballSearchRadius then return nil,'outside search distance' end
    score=score-math.min(30,d*0.045)
    if v.Magnitude>=2 then score=score+math.min(12,v.Magnitude*0.15) end
    if S.goal then
        local depth=(p-S.goal.center):Dot(S.goal.forward)
        if depth>=-12 and depth<cfg.ballSearchRadius then score=score+5 end
        if depth< -30 then score=score-8 end
    end
    if part==S.ball then score=score+cfg.ballRetentionBonus end
    if part.Transparency<0.95 then score=score+3 end
    return {part=part,score=score,reason=why,distance=d,speed=v.Magnitude,path=part:GetFullName()}
end
local function scanBallCandidates()
    local started=os.clock(); local fresh={}; local inspected=0
    -- Name and metadata scans are bounded to avoid retaining irrelevant objects.
    for _,obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA('BasePart') then
            inspected=inspected+1
            if nameScore(obj)>0 then fresh[obj]=true end
        end
    end
    S.candidates=fresh; S.lastSearch=-math.huge
    Q.seen=inspected; Q.ballScanDuration=(os.clock()-started)*1000
    Q.searchCount=Q.searchCount+1; Q.lastScan=os.clock()
end
rebuild=scanBallCandidates
chooseBall=function(now,origin)
    local old=S.ball
    if old and (not old:IsDescendantOf(Workspace) or nameScore(old)==0) then
        resetTracking(); X.trajectory={}; clearPredictor(); old=nil
    end
    if now-S.lastSearch<cfg.ballReselectInterval then return old end
    S.lastSearch=now
    local candidates={}; local best,previous
    for part in pairs(S.candidates) do
        if not part:IsDescendantOf(Workspace) then S.candidates[part]=nil
        else
            local item=physicalBallScore(part,origin,now)
            if item then
                table.insert(candidates,item)
                if not best or item.score>best.score then best=item end
                if part==old then previous=item end
            end
        end
    end
    table.sort(candidates,function(a,b) return a.score>b.score end)
    Q.ballScores=candidates
    Q.candidateMargin=best and candidates[2] and best.score-candidates[2].score or 0
    if previous and best and previous.part~=best.part and best.score-previous.score<cfg.ballSwitchMargin then best=previous end
    if best and best.score<cfg.minCandidateScore then best=nil end
    Q.selectedScore=best and best.score or 0
    local chosen=best and best.part or nil
    if chosen~=S.ball then
        S.history={}; S.wasThreat=false; S.lastTarget=nil; X.trajectory={}; clearPredictor()
        if chosen then
            Q.lastChosenAt=now
            log('INFO',string.format('Tracking %s (%s | %.1f)',chosen:GetFullName(),best.reason,best.score))
        end
    end
    S.ball=chosen; S.selection=chosen and chosen:GetFullName() or ''
    Q.ballSummary=best and string.format('%s | %.1f score | %.1f studs',best.reason,best.score,best.distance) or 'No qualified ball'
    return chosen
end
-- Goal posts often appear as individually named parts rather than one named goal.
-- Pair them only when they share a local hierarchy, have compatible geometry,
-- and are physically separated by a plausible goal width.
local function postLabel(name)
    local n=trim(name)
    if n=='goalpost' or n=='post' or n=='leftpost' or n=='rightpost' or n=='postleft' or n=='postright' or n=='leftgoalpost' or n=='rightgoalpost' or n=='goallefpost' or n=='goalrightpost' then return true end
    if n:find('goalpost',1,true) and not n:find('crossbar',1,true) then return true end
    return false
end
local function postContext(part)
    local parent=part.Parent
    for _=1,4 do
        if not parent or parent==Workspace then break end
        local n=trim(parent.Name)
        if n:find('goal',1,true) or n:find('net',1,true) or n:find('porteria',1,true) then return parent end
        parent=parent.Parent
    end
    return nil
end
local function postPart(part)
    if not part:IsA('BasePart') or not part.Anchored or not postLabel(part.Name) then return nil end
    local size=part.Size
    if size.Y<3 or size.Y>45 or size.X>size.Y*0.7 or size.Z>size.Y*0.7 then return nil end
    if not postContext(part) and trim(part.Name)=='post' then return nil end
    return {object=part,center=part.Position,size=size,group=postContext(part),name=part.Name}
end
local function buildPostGoal(a,b,field)
    if a.object==b.object then return nil end
    if a.group and b.group and a.group~=b.group then return nil end
    if not a.group and not b.group and a.object.Parent~=b.object.Parent then return nil end
    local cross=flat(b.center-a.center)
    local width=cross.Magnitude
    if width<cfg.minGoalWidth or width>cfg.maxGoalWidth then return nil end
    if math.abs(a.center.Y-b.center.Y)>math.max(2,math.min(a.size.Y,b.size.Y)*0.25) then return nil end
    if math.abs(a.size.Y-b.size.Y)>math.max(2,math.min(a.size.Y,b.size.Y)*0.3) then return nil end
    local center=(a.center+b.center)/2
    local right=cross.Unit
    local forward=Vector3.yAxis:Cross(right).Unit
    if field and flat(field-center).Magnitude>1 and forward:Dot(flat(field-center))<0 then forward=-forward end
    right=forward:Cross(Vector3.yAxis).Unit
    return {object=a.object,second=b.object,center=center,forward=forward,right=right,width=width/2,
        height=math.min(a.size.Y,b.size.Y),thickness=math.max(a.size.X,a.size.Z,b.size.X,b.size.Z),
        score=115,field=field,path=a.object:GetFullName()..' + '..b.object:GetFullName(),source='Paired posts'}
end
local originalGoalScan=goalScan
goalScan=function()
    local started=os.clock()
    local old=originalGoalScan()
    if not cfg.scanGoalPosts then Q.goalScanDuration=(os.clock()-started)*1000; return old end
    local field=nil
    for _,g in ipairs(old) do if g.field then field=g.field; break end end
    if not field then field=fieldCenter() end
    local posts={}
    for _,part in ipairs(Workspace:GetDescendants()) do
        local record=postPart(part)
        if record then table.insert(posts,record) end
        if #posts>=80 then break end
    end
    local pairCandidates={}
    for i=1,#posts do
        for j=i+1,#posts do
            local item=buildPostGoal(posts[i],posts[j],field)
            if item then table.insert(pairCandidates,item) end
        end
    end
    Q.goalPairs=#pairCandidates
    local combined={}
    for _,g in ipairs(pairCandidates) do table.insert(combined,g) end
    for _,g in ipairs(old) do g.source=g.source or 'Named geometry'; table.insert(combined,g) end
    table.sort(combined,function(a,b) return a.score>b.score end)
    local unique={}
    for _,g in ipairs(combined) do
        local duplicate=false
        for _,existing in ipairs(unique) do
            if flat(g.center-existing.center).Magnitude<math.max(6,math.min(g.width,existing.width)*0.5) then duplicate=true; break end
        end
        if not duplicate then table.insert(unique,g) end
        if #unique>=16 then break end
    end
    if #unique>=2 and not field then
        for _,g in ipairs(unique) do
            if not g.field then
                local farthest,distance
                for _,other in ipairs(unique) do
                    local d=flat(other.center-g.center).Magnitude
                    if other~=g and (not distance or d>distance) then farthest,distance=other,d end
                end
                if farthest and distance>60 then
                    local direction=flat(farthest.center-g.center).Unit
                    if g.forward:Dot(direction)<0 then g.forward=-g.forward end
                    g.right=g.forward:Cross(Vector3.yAxis).Unit; g.field=(g.center+farthest.center)/2
                end
            end
        end
    end
    X.goalCandidates=unique; X.goalScanAt=os.clock()
    Q.goalPaths={}
    for _,g in ipairs(unique) do table.insert(Q.goalPaths,string.format('%s | %.1fx%.1f | %s',g.source,g.width*2,g.height,g.path)) end
    Q.goalScanDuration=(os.clock()-started)*1000
    return unique
end
local originalSelectGoal=selectGoal
selectGoal=function(root,force)
    local result=originalSelectGoal(root,force)
    if result and X.goalChoice then
        Q.geometrySource=X.goalChoice.source or 'Named geometry'; Q.selectedGoalAt=os.clock()
        Q.lastGoalDistance=flat(root.Position-S.goal.center).Magnitude
        X.goalSource=Q.geometrySource
    end
    return result
end
-- Revalidate a recognized goal following map replacement or team change.
-- Do not navigate to an old goal when it no longer exists.
local function validateGoal(now)
    if now-Q.lastGoalValidation<1 then return end
    Q.lastGoalValidation=now
    local r=readRoleAttribute()
    Q.roleVerified=r==true
    Q.roleVerification=r==true and 'GK attribute confirmed' or r==false and 'Other role confirmed' or 'No replicated role attribute'
    if player.Team~=Q.lastTeam then
        local previous=Q.lastTeam; Q.lastTeam=player.Team
        if previous and S.goal and cfg.recheckOnTeamChange then
            MenuState:suspend('Team changed'); stopMove(); releaseDive(); S.goal=nil; resetTracking(); clearPredictor()
            X.goalChoice=nil; X.autoGoalPending=cfg.autoPosition; X.goalStatus='Team changed: checking goal'
            X.lastGoalRefresh=0; X.goalScanAt=0
        end
    end
    if X.goalChoice then
        local g=X.goalChoice
        local valid=g.object and g.object:IsDescendantOf(Workspace)
        if g.second then valid=valid and g.second:IsDescendantOf(Workspace) end
        if not valid then
            MenuState:suspend('Goal removed'); stopMove(); releaseDive(); S.goal=nil; resetTracking(); clearPredictor()
            X.goalChoice=nil; X.autoGoalPending=cfg.autoPosition; X.goalStatus='Goal removed: waiting for map'
            X.goalScanAt=0; X.lastGoalRefresh=0
        end
    end
end
-- Arrival speed is selected from the remaining distance and the estimated braking
-- distance. The controller uses native movement only; it does not set WalkSpeed,
-- CFrame, AssemblyLinearVelocity, or other character physics properties.
local function calculateArrival(root,hum,delta,distance,threshold,dt)
    local now=os.clock()
    local desired=Vector3.zero
    Q.arrivalError=distance
    if distance<=threshold then
        Q.arrivalState='Settled'; Q.settleSince=Q.settleSince or now
        Q.lastDesired=Vector3.zero; return desired
    end
    Q.settleSince=nil
    local direction=delta.Unit
    local walkSpeed=math.max(1,hum.WalkSpeed)
    local actual=flat(root.AssemblyLinearVelocity)
    local closingSpeed=actual:Dot(direction)
    local remaining=math.max(0,distance-threshold)
    local brakingAcceleration=math.max(1,cfg.expectedDeceleration)
    local desiredSpeed=math.min(walkSpeed,math.sqrt(2*brakingAcceleration*remaining))
    local strength=desiredSpeed/walkSpeed
    if cfg.precisionArrival then
        strength=math.min(strength,math.clamp(remaining/math.max(0.1,cfg.slowRadius),cfg.minMoveStrength,1))
        if closingSpeed>desiredSpeed*1.5 and remaining<cfg.slowRadius then strength=strength*0.5 end
    end
    strength=math.clamp(strength,cfg.minMoveStrength,1)
    if Q.lastDirection.Magnitude>0.1 and direction:Dot(Q.lastDirection)<-0.35 then
        if now-Q.lastSwitch<cfg.reverseDelay and distance<cfg.slowRadius*1.4 then
            Q.arrivalState='Reversal hold'; Q.lastDesired=Vector3.zero; return Vector3.zero
        end
        Q.lastSwitch=now; Q.lastTurn=now
        strength=strength*cfg.reverseStrength
    end
    Q.lastDirection=direction; Q.arrivalSpeed=desiredSpeed
    Q.arrivalState=remaining<cfg.slowRadius and 'Precision arrival' or 'Walking to target'
    desired=direction*strength; Q.lastDesired=desired
    return desired
end
local function ballRecognitionSummary()
    local lines={Q.ballSummary,string.format('Active tracked ball: %d | Other candidates are NOT extra balls',S.ball and 1 or 0),string.format('Scanned parts: %d | scan: %.1fms',Q.seen,Q.ballScanDuration),string.format('Candidates: %d | selected score: %.1f | margin: %.1f',#Q.ballScores,Q.selectedScore,Q.candidateMargin)}
    for i=1,math.min(3,#Q.ballScores) do
        local item=Q.ballScores[i]
        table.insert(lines,string.format('%d. %s | %.1f | %s',i,item.part.Name,item.score,item.reason))
    end
    return table.concat(lines,'\n')
end
local function goalRecognitionSummary()
    return string.format('Geometry: %s\nPost pairs: %d | candidates: %d\nGoal scan: %.1fms\nRole: %s\nMovement: %s | %.1f studs',Q.geometrySource~='' and Q.geometrySource or X.goalSource,Q.goalPairs,#X.goalCandidates,Q.goalScanDuration,Q.roleVerification,Q.arrivalState,Q.arrivalError)
end
local function inspectRoleScreen()
    local pg=player:FindFirstChildOfClass('PlayerGui')
    if not pg then return 'PlayerGui unavailable' end
    local list={}; local seen={}; local inspected=0
    for _,obj in ipairs(pg:GetDescendants()) do
        inspected=inspected+1
        if obj:IsA('GuiObject') and guiShown(obj) then
            local name=obj.Name; local text=guiText(obj)
            if sameRoleText(name) or sameRoleText(text) or isOtherPosition(name) or isOtherPosition(text) then
                local button=closestButton(obj)
                local path=button and button:GetFullName() or obj:GetFullName()
                if not seen[path] then
                    seen[path]=true
                    table.insert(list,string.format('%s | %s | %s',name,text~='' and text or '-',button and 'button' or 'label'))
                end
            end
        end
        if #list>=12 or inspected>=10000 then break end
    end
    Q.rolePaths=list; Q.roleInspectAt=os.clock()
    return #list>0 and table.concat(list,'\n') or 'No visible position labels found'
end
local function runRecognitionChecks()
    local count,failures=0,{}
    local function check(name,ok) count=count+1; if not ok then table.insert(failures,name) end end
    for _,name in ipairs({'Ball','Football','SoccerBall','match_ball','game ball','Balon','Futbol'}) do check('ball name '..name,semanticBallName(name)) end
    for _,name in ipairs({'BallTrail','Balloon','BallHolder','FootballMap','BallCamera','BallSpawn','BallAccessory'}) do check('not ball '..name,not semanticBallName(name)) end
    for _,name in ipairs({'GoalPost','LeftPost','RightPost','GoalPost1','RightGoalPost'}) do check('post name '..name,postLabel(name)) end
    for _,name in ipairs({'Goalkeeper','GoalCrossbar','GoalLine','Score','Ball'}) do check('not post '..name,not postLabel(name)) end
    local mockA={object={Parent='same'},center=Vector3.new(-10,5,0),size=Vector3.new(1,10,1),group='goal'}
    local mockB={object={Parent='same'},center=Vector3.new(10,5,0),size=Vector3.new(1,10,1),group='goal'}
    -- Pair validation is also exercised without constructing any world objects.
    local width=(flat(mockB.center-mockA.center)).Magnitude
    check('post width',math.abs(width-20)<1e-6)
    local f=Vector3.yAxis:Cross(flat(mockB.center-mockA.center).Unit)
    check('goal normal',math.abs(f:Dot(Vector3.xAxis))<1e-6)
    check('unit normal',math.abs(f.Magnitude-1)<1e-6)
    local message=string.format('%d/%d recognition checks passed',count-#failures,count)
    if #failures>0 then message=message..' | '..table.concat(failures,', ') end
    notify('Recognition tests',message); log('INFO',message)
end
local function sessionSummary()
    return string.format('Session: %.0f seconds\nUpdates: %d | errors: %d\nRole attempts: %d | goal pairs: %d\nBall scans: %d | forecast samples: %d\nFPS estimate: %.0f',os.clock()-X.startTime,S.ticks,S.errors,X.roleAttempts,Q.goalPairs,Q.searchCount,#P.results,S.fps)
end

-- V6 directional model: separate the goal crossing from the interception plane.
-- All forecasts are expressed in the calibrated goal coordinate system.
-- This module does not alter ball physics, avatar size or collision properties.
P.direction={options={enabled=true,instantWeight=1.0,window=0.15,changeAngle=30,
    changeSpeed=15,lookAhead=1.8,planeOffset=1.5,disagreement=7,accelLimit=180,
    minIncoming=4,prioritizeRecent=true,robust=true,intercept=true,hold=0.10,
    earlyPosition=true,positionLead=0.20,walkReserve=0.95,showMarker=true,
    record=true,recordLimit=160},samples={},ball=nil,last=nil,changeCount=0,
    lastChange=0,lastReason='Waiting',forecast=nil,history={},errors={},pending={},
    previousForecast=nil,visualErrors=0,visualRetryAt=0}
function P.direction:reset(ball)
    self.samples={}; self.ball=ball; self.last=nil; self.forecast=nil
    self.pending={}; self.previousForecast=nil; self.lastReason='Waiting'
end
function P.direction:angle(a,b)
    if a.Magnitude<1e-5 or b.Magnitude<1e-5 then return 0 end
    return math.deg(math.acos(math.clamp(a.Unit:Dot(b.Unit),-1,1)))
end
function P.direction:recordObservation(ball,p,raw,now)
    if self.ball~=ball then self:reset(ball) end
    local last=self.samples[#self.samples]
    if last and now-last.t<0.008 then return end
    if last and (now-last.t>0.50 or (p-last.p).Magnitude>math.max(30,400*(now-last.t))) then
        self:reset(ball); last=nil; self.lastReason='Discontinuity'; self.lastChange=now
    end
    local opt=self.options
    local changed=false
    if last then
        local old=flat(last.v); local new=flat(raw)
        local dv=(new-old).Magnitude
        if new.Magnitude>=opt.minIncoming and dv>=opt.changeSpeed then
            changed=old.Magnitude<opt.minIncoming or self:angle(old,new)>=opt.changeAngle or math.abs(new.Magnitude-old.Magnitude)>=opt.changeSpeed
        end
        if changed then
            self.samples={}; self.pending={}; self.previousForecast=nil
            self.changeCount=self.changeCount+1; self.lastChange=now
            self.lastReason='New kick / direction change'
        end
    end
    -- A newly replicated fast ball after a cinematic has no usable old history.
    if not last and raw.Magnitude>=55 then self.lastChange=now end
    table.insert(self.samples,{p=p,v=raw,t=now})
    while #self.samples>2 and (#self.samples>20 or now-self.samples[1].t>opt.window) do table.remove(self.samples,1) end
end
-- Weighted regression on the most recent segment, rather than a whole possession.
-- Return a velocity estimate and residual about the fitted intercept, not the
-- latest position (which may be a repeated network sample).
function P.direction:fit(samples)
    if #samples<3 then return nil end
    local latest=samples[#samples].t
    local span=latest-samples[1].t
    if span<0.035 then return nil end
    local sw,st,stt=0,0,0
    local sp,stp=Vector3.zero,Vector3.zero
    for _,s in ipairs(samples) do
        local t=s.t-latest
        local w=math.exp(t/math.max(0.025,self.options.window*0.42))
        sw=sw+w; st=st+w*t; stt=stt+w*t*t
        sp=sp+s.p*w; stp=stp+s.p*(w*t)
    end
    local det=sw*stt-st*st
    if det<1e-9 then return nil end
    local v=(stp*sw-sp*st)/det
    local origin=(sp-v*st)/sw
    if not validVector(v) or v.Magnitude>cfg.maxObservedSpeed*1.3 then return nil end
    local err=0
    for _,s in ipairs(samples) do
        local t=s.t-latest
        local w=math.exp(t/math.max(0.025,self.options.window*0.42))
        err=err+w*(s.p-origin-v*t).Magnitude^2
    end
    return {v=v,p=origin,error=math.sqrt(err/sw),span=span,count=#samples}
end
-- Recent replicated velocity is useful directly after a kick, when old fitted
-- positions would lag. A robust fit is used only when supported by observations.
function P.direction:estimate(ball,p,raw,v,a,now)
    self:recordObservation(ball,p,raw,now)
    local opt=self.options
    local fit=self:fit(self.samples)
    local recent=now-self.lastChange<0.12
    local freshFast=recent and S.goal and raw.Magnitude>=55 and -raw:Dot(S.goal.forward)>=25
    if freshFast then fit=nil end
    local result=v; local acceleration=a; local model='Adaptive base'
    if opt.prioritizeRecent and raw.Magnitude>=opt.minIncoming then
        local difference=(raw-v).Magnitude
        if recent or difference>opt.changeSpeed then
            result=v:Lerp(raw,opt.instantWeight); acceleration=Vector3.new(0,a.Y,0)
            model='Fresh kick velocity'
        end
    end
    if freshFast then
        result=raw; acceleration=Vector3.new(0,a.Y,0); model='Fresh fast shot'
    end
    if opt.robust and fit and not recent then
        local angular=self:angle(flat(fit.v),flat(raw))
        if raw.Magnitude<opt.minIncoming and fit.v.Magnitude>opt.minIncoming then
            result=fit.v; model='Recent position fit'
        elseif angular<35 and (fit.v-raw).Magnitude<math.max(15,raw.Magnitude*0.6) then
            local weight=math.clamp(0.65/(1+fit.error),0.10,0.65)
            result=result:Lerp(fit.v,weight); model='Recent weighted fit'
        end
    end
    if not validVector(result) then result=Vector3.zero end
    if not validVector(acceleration) then acceleration=Vector3.zero end
    local horizontal=vecClampMagnitude(flat(acceleration),opt.accelLimit)
    acceleration=Vector3.new(horizontal.X,math.clamp(acceleration.Y,-cfg.maxObservedAcceleration,cfg.maxObservedAcceleration),horizontal.Z)
    self.last={model=model,v=result,a=acceleration,fit=fit,time=now,raw=raw}
    return result,acceleration
end
-- Solve a plane crossing using a numerically stable quadratic formula, with
-- derivative validation to reject a root crossing in the wrong direction.
function P.direction:plane(p,v,a,g,offset,horizon)
    if not validVector(p) or not validVector(v) or not validVector(a) then return nil end
    local d=(p-g.center):Dot(g.forward)-offset
    local b=v:Dot(g.forward); local c=0.5*a:Dot(g.forward)
    if d<=0 then return nil end
    local roots={}
    if math.abs(c)<1e-6 then
        if b>=-1e-6 then return nil end
        roots[1]=-d/b
    else
        local disc=b*b-4*c*d
        if disc<0 then return nil end
        local sign=b>=0 and 1 or -1
        local q=-0.5*(b+sign*math.sqrt(disc))
        if math.abs(q)>1e-9 then roots[1]=q/c; roots[2]=d/q else roots[1]=-b/(2*c) end
    end
    local t=nil
    for _,r in ipairs(roots) do
        if finite(r) and r>0 and r<=horizon and b+2*c*r< -self.options.minIncoming and (not t or r<t) then t=r end
    end
    if not t then return nil end
    local point=p+v*t+a*(0.5*t*t)
    if not validVector(point) then return nil end
    local rel=point-g.center
    return {time=t,point=point,x=rel:Dot(g.right),y=rel.Y,depth=offset,velocity=v+a*t}
end
function P.direction:candidate(p,v,a,g,offset,horizon,label,weight)
    local h=self:plane(p,v,a,g,offset,horizon)
    if not h then return nil end
    h.model=label; h.weight=weight
    return h
end
-- Combine independent plausible trajectories. Avoid averaging opposite sides
-- when they disagree badly: choose the best-supported model and report spread.
function P.direction:consensus(p,v,a,raw,g,offset,horizon)
    local options=self.options
    -- For a newly observed fast shot, avoid mixing old curve/velocity models.
    -- Return to ordinary consensus as soon as recent observations accumulate.
    if self.last and self.last.model=='Fresh fast shot' then
        local h=self:candidate(p,raw,Vector3.new(0,a.Y,0),g,offset,horizon,'Fresh fast shot',1)
        if h then h.spread=0; h.agreement=1; h.candidates={}; return h end
    end
    local candidates={}
    local function add(h) if h then table.insert(candidates,h) end end
    local curved=math.abs(a:Dot(g.right))>=12 and math.abs(a:Dot(g.right))*horizon>10
    local curvedWeight=curved and 2.2 or 0.95
    local straightWeight=curved and 0.18 or 0.65
    add(self:candidate(p,v,a,g,offset,horizon,'Adaptive curve',curvedWeight))
    add(self:candidate(p,v,Vector3.new(0,a.Y,0),g,offset,horizon,'Straight horizontal',straightWeight))
    if raw.Magnitude>=options.minIncoming then
        local weight=self.last and self.last.model=='Fresh kick velocity' and 1.3 or 0.78
        if curved then weight=weight*0.30 end
        add(self:candidate(p,raw,Vector3.new(0,a.Y,0),g,offset,horizon,'Replicated velocity',weight))
    end
    local fit=self.last and self.last.fit
    if fit and fit.error<cfg.maxFitError then
        add(self:candidate(p,fit.v,a*0.5,g,offset,horizon,'Recent sample fit',(curved and 0.25 or 0.85)/(1+fit.error)))
    end
    if #candidates==0 then return nil end
    local total,best=0,candidates[1]
    for _,h in ipairs(candidates) do
        local agreement=0
        for _,other in ipairs(candidates) do
            agreement=agreement+other.weight*math.exp(-math.abs(h.x-other.x)/math.max(1,options.disagreement))
        end
        h.score=h.weight*(0.7+agreement)
        total=total+h.weight
        if h.score> (best.score or 0) then best=h end
    end
    local minimum,maximum=best.x,best.x
    local sumWeight,sumTime,sumPoint=0,0,Vector3.zero
    for _,h in ipairs(candidates) do
        minimum=math.min(minimum,h.x); maximum=math.max(maximum,h.x)
        if math.abs(h.x-best.x)<=options.disagreement then
            sumWeight=sumWeight+h.weight; sumTime=sumTime+h.time*h.weight; sumPoint=sumPoint+h.point*h.weight
        end
    end
    local point=sumWeight>0 and sumPoint/sumWeight or best.point
    local rel=point-g.center
    return {point=point,x=rel:Dot(g.right),y=rel.Y,time=sumWeight>0 and sumTime/sumWeight or best.time,
        spread=maximum-minimum,agreement=sumWeight/math.max(total,0.01),model=best.model,
        depth=offset,candidates=candidates,velocity=best.velocity}
end
function P.direction:predict(p,v,a,raw,g,root,now)
    local opt=self.options
    local horizon=math.max(cfg.horizon,opt.lookAhead)
    local goalHit=self:consensus(p,v,a,raw,g,0,horizon)
    local current=(root.Position-g.center):Dot(g.forward)
    local plane=math.max(0.1,cfg.depth,current)+opt.planeOffset
    local saveHit=self:consensus(p,v,a,raw,g,plane,horizon)
    local f={goal=goalHit,save=saveHit,plane=plane,time=now,position=p,velocity=v,acceleration=a}
    if goalHit then
        f.side=goalHit.x< -1 and 'Left post' or goalHit.x>1 and 'Right post' or 'Center'
        f.target=saveHit or goalHit
    else f.side='No crossing' end
    self.forecast=f
    return f
end
-- Compute lateral movement toward the interception rather than the back net.
-- Allow a little earlier walking for shots that are outside the old horizon.
function P.direction:target(root,g,hit,hum)
    if not hit then return nil end
    local current=(root.Position-g.center):Dot(g.right)
    local available=math.max(0,hit.time-cfg.latency-cfg.reactionBuffer+self.options.positionLead)
    local speed=hum and hum.WalkSpeed or 16
    local maxTravel=math.max(0,speed)*available*self.options.walkReserve
    local requested=math.clamp(hit.x,-cfg.width,cfg.width)
    if cfg.reachableIntercept then requested=math.clamp(requested,current-maxTravel,current+maxTravel) end
    return requested
end
-- Evaluate forecast error on the same physical plane after the actual ball
-- crosses it. This is observational, not a claim about scoring or saving.
function P.direction:observe(p,now,g)
    if not self.options.record then self.pending={}; self.previousForecast=nil; return end
    local depth=(p-g.center):Dot(g.forward)
    local prev=self.previousForecast
    if prev and prev.depth>0 and depth<=0 and now-prev.time<0.25 then
        local fraction=prev.depth/(prev.depth-depth)
        local actual=prev.position:Lerp(p,fraction)
        local when=prev.time+(now-prev.time)*fraction
        for _,f in ipairs(self.pending) do
            if when-f.time<2.2 then
                local row={time=when,model=f.model,lead=when-f.time,
                    xError=math.abs((actual-f.point):Dot(g.right)),
                    yError=math.abs(actual.Y-f.point.Y),etaError=math.abs(when-f.eta),side=f.side}
                pushLimited(self.errors,row,80)
            end
        end
        self.pending={}
    end
    self.previousForecast={depth=depth,time=now,position=p}
    for i=#self.pending,1,-1 do if now-self.pending[i].time>2.2 then table.remove(self.pending,i) end end
    local f=self.forecast
    if f and f.goal and (#self.pending==0 or now-self.pending[#self.pending].time>0.13) then
        local h=f.goal
        pushLimited(self.pending,{time=now,eta=now+h.time,point=h.point,model=h.model,side=f.side},20)
    end
    if f and f.goal and (#self.history==0 or now-self.history[#self.history].time>=0.10) then
        pushLimited(self.history,{time=now,x=f.goal.x,y=f.goal.y,eta=f.goal.time,
            saveX=f.save and f.save.x or f.goal.x,spread=f.goal.spread,model=f.goal.model,
            side=f.side,speed=f.velocity.Magnitude},self.options.recordLimit)
    end
end
function P.direction:stats()
    if #self.errors==0 then return 'No observed goal-plane crossings yet' end
    local sx,sy,st=0,0,0; local values={}
    for _,r in ipairs(self.errors) do sx=sx+r.xError; sy=sy+r.yError; st=st+r.etaError; table.insert(values,r.xError) end
    table.sort(values); local n=#values
    return string.format('%d observed forecast pairs\nMean lateral error: %.2f studs | p90: %.2f\nMean vertical error: %.2f | ETA error: %.0f ms',n,sx/n,values[math.ceil(n*0.90)],sy/n,1000*st/n)
end
function P.direction:summary()
    local f=self.forecast
    if not f or not f.goal then return 'Waiting for incoming ball\nDirection changes: '..self.changeCount end
    local h=f.goal; local s=f.save
    return string.format('%s | %s\nGoal X: %.1f | Y: %.1f | ETA: %.2f s\nInterception: %s\nModel spread: %.1f | agreement: %.0f%%\nDirection changes: %d',f.side,h.model,h.x,h.y,h.time,s and string.format('X %.1f | %.2fs',s.x,s.time) or '--',h.spread,h.agreement*100,self.changeCount)
end
function P.direction:report()
    local result={self:summary(),self:stats(),'Recent forecasts (local observations)'}
    for i=math.max(1,#self.history-10),#self.history do
        local r=self.history[i]
        table.insert(result,string.format('%s | X %.1f | save %.1f | ETA %.2f | spread %.1f',r.side,r.x,r.saveX,r.eta,r.spread))
    end
    return table.concat(result,'\n')
end
-- A deterministic local test grid exercises the stable roots and verifies
-- left/right symmetry, offset plane order, acceleration and non-crossing cases.
function P.direction:tests()
    local count,failed=0,{}
    local function check(name,ok,detail)
        count=count+1; if not ok then table.insert(failed,name..': '..tostring(detail)) end
    end
    local g={center=Vector3.zero,forward=Vector3.zAxis,right=Vector3.xAxis}
    for _,depth in ipairs({5,12,25,55,100}) do
        for _,speed in ipairs({12,30,65,125,240}) do
            for _,side in ipairs({-15,-6,0,6,15}) do
                local eta=depth/speed
                local v=Vector3.new(side/eta,0,-speed)
                local h=self:plane(Vector3.new(0,3,depth),v,Vector3.zero,g,0,12)
                check('linear ETA',h and math.abs(h.time-eta)<1e-6,eta)
                check('linear side',h and math.abs(h.x-side)<1e-6,side)
                local q=self:plane(Vector3.new(0,3,depth),v,Vector3.zero,g,math.min(3,depth/2),12)
                check('save plane first',q and h and q.time<h.time,q and q.time)
            end
        end
    end
    for _,acc in ipairs({-80,-20,10,25}) do
        local d=25; local speed=-60
        local h=self:plane(Vector3.new(0,3,d),Vector3.new(7,0,speed),Vector3.new(18,0,acc),g,0,3)
        check('quadratic plane',h and math.abs(h.point.Z)<1e-6,acc)
        check('quadratic lateral',h and math.abs(h.x-(7*h.time+9*h.time*h.time))<1e-6,acc)
    end
    check('outgoing rejected',not self:plane(Vector3.new(0,0,10),Vector3.new(0,0,25),Vector3.zero,g,0,3))
    check('behind rejected',not self:plane(Vector3.new(0,0,-3),Vector3.new(0,0,-25),Vector3.zero,g,0,3))
    check('short horizon rejected',not self:plane(Vector3.new(0,0,50),Vector3.new(0,0,-10),Vector3.zero,g,0,0.1))
    check('angle 90',math.abs(self:angle(Vector3.xAxis,Vector3.zAxis)-90)<1e-6)
    local sample={}
    for i=0,8 do local t=i*0.025; table.insert(sample,{t=t,p=Vector3.new(2+4*t,5,30-60*t),v=Vector3.new(4,0,-60)}) end
    local fit=self:fit(sample)
    check('fit velocity',fit and (fit.v-Vector3.new(4,0,-60)).Magnitude<1e-6,fit and fit.error)
    check('fit residual',fit and fit.error<1e-6,fit and fit.error)
    local before=self.last; self.last=nil
    local h=self:consensus(Vector3.new(0,2,25),Vector3.new(10,0,-50),Vector3.zero,Vector3.new(10,0,-50),g,0,2)
    check('consensus center',h and math.abs(h.x-5)<1e-6,h and h.x)
    check('consensus agreement',h and h.agreement>0.99,h and h.agreement)
    self.last=before
    local message=string.format('%d/%d V6 direction checks passed',count-#failed,count)
    if #failed>0 then message=message..'\n'..table.concat(failed,'\n',1,math.min(8,#failed)) end
    return message,count,#failed
end

-- Replay and sensitivity lab: simulate sample delays, noisy replicated velocity,
-- and changes in shot direction. This is independent of the live game and never
-- writes to Workspace. Reports show error, not a claimed number of saves.
P.direction.lab={lastReport='Not run',lastCases={},scenario='All',noise=0.25,delay=0.04,
    step=0.04,seed=121,outputLimit=16,compare=true}
function P.direction:makeScenario(name,p,v,a,duration,opts)
    return {name=name,p=p,v=v,a=a,duration=duration,options=opts or {}}
end
function P.direction:scenarios()
    local V=Vector3.new; local Z=Vector3.zero
    return {
        self:makeScenario('Straight center',V(0,3,45),V(0,0,-65),Z,1.1),
        self:makeScenario('Low left',V(6,2,45),V(-24,0,-80),Z,0.9),
        self:makeScenario('Low right',V(-6,2,45),V(24,0,-80),Z,0.9),
        self:makeScenario('Fast near post',V(8,3,30),V(16,0,-150),Z,0.45),
        self:makeScenario('Slow diagonal',V(-12,3,35),V(20,0,-30),Z,1.6),
        self:makeScenario('Accelerating shot',V(0,3,65),V(8,0,-30),V(3,0,-65),1.6),
        self:makeScenario('Decelerating shot',V(0,3,55),V(-8,0,-90),V(0,0,35),1.6),
        self:makeScenario('Curved left',V(10,3,50),V(0,0,-60),V(-55,0,-5),1.25),
        self:makeScenario('Curved right',V(-10,3,50),V(0,0,-60),V(55,0,-5),1.25),
        self:makeScenario('High dropping',V(0,12,40),V(6,15,-70),V(0,-80,0),0.9),
        self:makeScenario('Rising ball',V(-3,2,40),V(12,18,-70),V(0,-15,0),0.9),
        self:makeScenario('Wide miss',V(25,3,40),V(15,0,-60),Z,1),
        self:makeScenario('Away from goal',V(2,3,20),V(0,0,55),Z,1),
        self:makeScenario('Stationary',V(4,2,20),Z,Z,1),
        self:makeScenario('Late redirection left',V(4,3,55),V(5,0,-12),Z,1.4,{change=0.35,nextV=V(-30,0,-100)}),
        self:makeScenario('Late redirection right',V(-4,3,55),V(-5,0,-12),Z,1.4,{change=0.35,nextV=V(30,0,-100)}),
        self:makeScenario('Sudden kick',V(0,3,38),Z,Z,1.2,{change=0.35,nextV=V(10,0,-100)}),
        self:makeScenario('Replicated velocity unavailable',V(0,3,45),V(-16,0,-70),Z,1.2,{zeroVelocity=true}),
        self:makeScenario('Repeated position samples',V(0,3,45),V(16,0,-70),Z,1.2,{repeatEvery=3}),
        self:makeScenario('Dropped position samples',V(0,3,45),V(-12,0,-70),Z,1.2,{dropEvery=4}),
        self:makeScenario('Curve after kick',V(0,3,55),V(0,0,-5),Z,1.4,{change=0.25,nextV=V(10,0,-70),nextA=V(-30,0,-10)}),
        self:makeScenario('Abrupt stop',V(0,3,45),V(0,0,-80),Z,1.0,{change=0.25,nextV=Z}),
    }
end
function P.direction:physicalAt(s,t)
    t=math.max(0,t)
    local o=s.options
    if o.change and t>=o.change then
        local c=o.change
        local p=s.p+s.v*c+s.a*(0.5*c*c)
        local v=o.nextV or (s.v+s.a*c)
        local a=o.nextA or s.a
        local dt=t-c
        return p+v*dt+a*(0.5*dt*dt),v+a*dt,a
    end
    return s.p+s.v*t+s.a*(0.5*t*t),s.v+s.a*t,s.a
end
function P.direction:actualCross(s,offset)
    local prevP=self:physicalAt(s,0)
    local prev=prevP.Z-offset
    local dt=0.0025
    for i=1,math.ceil(s.duration/dt) do
        local t=i*dt
        local p,v=self:physicalAt(s,t)
        local depth=p.Z-offset
        if prev>0 and depth<=0 and v.Z<0 then
            local u=prev/(prev-depth)
            local point=prevP:Lerp(p,u)
            return {time=t-dt+u*dt,point=point,x=point.X,y=point.Y}
        end
        prev=depth; prevP=p
    end
    return nil
end
-- Local deterministic generator: avoid changing the global random state used by
-- other UI components or the underlying game.
function P.direction:generator(seed)
    local state=math.floor(seed)%2147483647
    if state<=0 then state=1 end
    return function()
        state=(state*16807)%2147483647
        return state/2147483647*2-1
    end
end
function P.direction:newSimulation()
    local clone={options={},samples={},ball=nil,last=nil,changeCount=0,lastChange=-100,
        pending={},previousForecast=nil,forecast=nil,history={},errors={},lastReason='Simulation'}
    for k,v in pairs(self.options) do clone.options[k]=v end
    clone.options.record=false
    return setmetatable(clone,{__index=self})
end
function P.direction:runCase(s,settings,index)
    local sim=self:newSimulation()
    local random=self:generator(settings.seed+index*17)
    local g={center=Vector3.zero,forward=Vector3.zAxis,right=Vector3.xAxis}
    local root={Position=Vector3.new(0,0,2)}
    local token={}
    local actual=self:actualCross(s,0)
    local saveActual=self:actualCross(s,math.max(cfg.depth,2)+sim.options.planeOffset)
    local stats={name=s.name,actual=actual,saveActual=saveActual,counts=0,missed=0,
        falseCross=0,baseCounts=0,baseErr=0,sumX=0,sumT=0,sumY=0,sumSave=0,
        saveCount=0,peak=0,earliest=nil,last=nil,rows={},changes=0,matched=0,matchedNew=0,matchedBase=0}
    local oldV=Vector3.zero; local oldA=Vector3.zero; local oldP=nil
    local dt=settings.step
    for i=0,math.floor(s.duration/dt) do
        local t=i*dt
        if not s.options.dropEvery or i%s.options.dropEvery~=0 or i==0 then
            local sampleTime=math.max(0,t-settings.delay)
            if s.options.repeatEvery and i%s.options.repeatEvery==0 and i>0 then sampleTime=math.max(0,sampleTime-dt) end
            local p,raw,physicalA=self:physicalAt(s,sampleTime)
            p=p+Vector3.new(random(),random(),random())*settings.noise
            raw=raw+Vector3.new(random(),random(),random())*settings.noise*8
            if s.options.zeroVelocity then raw=Vector3.zero end
            if oldP then
                local observed=(p-oldP)/dt
                oldV=oldV:Lerp(raw.Magnitude>1 and raw or observed,0.50)
                oldA=oldA:Lerp(physicalA,0.35)
            else oldV=raw; oldA=physicalA end
            oldP=p
            local v,a=sim:estimate(token,p,raw,oldV,oldA,t)
            local f=sim:predict(p,v,a,raw,g,root,t)
            local h=f.goal
            local base=self:plane(p,oldV,oldA,g,0,cfg.horizon)
            local future=actual and actual.time>t
            if future then
                if h then
                    stats.counts=stats.counts+1
                    local err=math.abs(actual.x-h.x)
                    stats.sumX=stats.sumX+err; stats.sumY=stats.sumY+math.abs(actual.y-h.y)
                    stats.sumT=stats.sumT+math.abs(actual.time-t-h.time)
                    stats.peak=math.max(stats.peak,err)
                    if not stats.earliest then stats.earliest=t end
                    if f.save and saveActual and saveActual.time>t then
                        stats.saveCount=stats.saveCount+1; stats.sumSave=stats.sumSave+math.abs(f.save.x-saveActual.x)
                    end
                    stats.last={time=t,x=h.x,eta=h.time,side=f.side,model=h.model}
                else stats.missed=stats.missed+1 end
                if base then
                    stats.baseCounts=stats.baseCounts+1; stats.baseErr=stats.baseErr+math.abs(actual.x-base.x)
                    if h then stats.matched=stats.matched+1; stats.matchedNew=stats.matchedNew+math.abs(actual.x-h.x); stats.matchedBase=stats.matchedBase+math.abs(actual.x-base.x) end
                end
            elseif h and not actual then stats.falseCross=stats.falseCross+1 end
            if h and #stats.rows<settings.outputLimit then
                table.insert(stats.rows,{time=t,x=h.x,eta=h.time,model=h.model,spread=h.spread,side=f.side})
            end
        end
    end
    stats.changes=sim.changeCount
    if stats.counts>0 then stats.meanX=stats.sumX/stats.counts; stats.meanY=stats.sumY/stats.counts; stats.meanT=stats.sumT/stats.counts end
    if stats.baseCounts>0 then stats.meanBase=stats.baseErr/stats.baseCounts end
    if stats.saveCount>0 then stats.meanSave=stats.sumSave/stats.saveCount end
    return stats
end
function P.direction:runLab()
    local settings=self.lab; local results={}; local count=0
    local sx,st,base,baseCount,miss,falseCross=0,0,0,0,0,0
    local matched,matchedNew,matchedBase=0,0,0
    for i,s in ipairs(self:scenarios()) do
        if settings.scenario=='All' or s.name==settings.scenario then
            local r=self:runCase(s,settings,i)
            table.insert(results,r); count=count+r.counts; sx=sx+r.sumX; st=st+r.sumT
            base=base+r.baseErr; baseCount=baseCount+r.baseCounts
            miss=miss+r.missed; falseCross=falseCross+r.falseCross
            matched=matched+r.matched; matchedNew=matchedNew+r.matchedNew; matchedBase=matchedBase+r.matchedBase
        end
    end
    local report={string.format('%d simulated cases | %d forecast samples',#results,count),
        string.format('Sample delay %.0f ms | position noise %.2f studs',settings.delay*1000,settings.noise),
        string.format('Mean lateral error: %s | ETA error: %s',count>0 and string.format('%.2f studs',sx/count) or '--',count>0 and string.format('%.0f ms',st/count*1000) or '--'),
        string.format('Base lateral error: %s | missed forecasts: %d | false crosses: %d',baseCount>0 and string.format('%.2f studs',base/baseCount) or '--',miss,falseCross),
        'Different coverage counts make model averages non-equivalent.',
        matched>0 and string.format('Matched %d samples | V6 %.2f | base %.2f studs',matched,matchedNew/matched,matchedBase/matched) or 'No matched comparison'}
    for _,r in ipairs(results) do
        table.insert(report,string.format('%s | X error %s | forecasts %d | changes %d',r.name,r.meanX and string.format('%.2f',r.meanX) or '--',r.counts,r.changes))
    end
    settings.lastCases=results; settings.lastReport=table.concat(report,'\n')
    return settings.lastReport
end
function P.direction:caseReport(name)
    local selected=nil
    for _,r in ipairs(self.lab.lastCases) do if r.name==name then selected=r; break end end
    if not selected then return 'Run lab with this scenario selected first' end
    local r=selected
    local report={r.name,r.actual and string.format('Actual crossing: X %.2f | ETA %.2f',r.actual.x,r.actual.time) or 'No crossing',
        string.format('Forecast samples %d | missing %d | false crossings %d',r.counts,r.missed,r.falseCross),
        r.meanX and string.format('Mean lateral %.2f | peak %.2f | ETA %.0fms',r.meanX,r.peak,r.meanT*1000) or 'No comparable samples',
        r.meanSave and string.format('Mean interception error %.2f',r.meanSave) or 'No interception sample'}
    for _,row in ipairs(r.rows) do
        table.insert(report,string.format('t %.2f | X %.2f | ETA %.2f | spread %.2f | %s',row.time,row.x,row.eta,row.spread,row.model))
    end
    return table.concat(report,'\n')
end

-- Runtime observation reports actual movement, not merely a successful API call.
local MotionHealth={frames=0,commands=0,errors=0,retries=0,lastError='',lastErrorAt=0,
    targetDistance=0,requestedSpeed=0,actualSpeed=0,lastPos=nil,lastObservedAt=0,
    observation='Waiting',lastCommandAt=0,stoppedSince=nil,goodSince=nil,
    retryLimit=3,window=12,windowStart=0,blockedReason='Initializing'}
function MotionHealth:observe(root,hum,desired,now)
    self.frames=self.frames+1
    self.actualSpeed=flat(root.AssemblyLinearVelocity).Magnitude
    self.requestedSpeed=desired.Magnitude*math.max(0,hum.WalkSpeed)
    self.targetDistance=S.moveTarget and flat(S.moveTarget-root.Position).Magnitude or 0
    if now-self.lastObservedAt>=0.20 then
        local distance=self.lastPos and flat(root.Position-self.lastPos).Magnitude or 0
        self.lastPos=root.Position; self.lastObservedAt=now
        if desired.Magnitude<0.05 then self.observation='At target or no command'; self.stoppedSince=nil
        elseif root.Anchored then self.observation='Root anchored'; self.stoppedSince=nil
        elseif hum.WalkSpeed<=0 then self.observation='WalkSpeed is zero'; self.stoppedSince=nil
        elseif distance<0.08 and self.actualSpeed<0.4 then
            self.stoppedSince=self.stoppedSince or now
            self.observation=now-self.stoppedSince>0.8 and 'Movement requested; no displacement' or 'Waiting for displacement'
        else self.observation='Displacement observed'; self.stoppedSince=nil end
    end
end
function MotionHealth:failure(err,now)
    self.errors=self.errors+1; self.lastError=tostring(err); self.lastErrorAt=now
    if now-self.windowStart>self.window then self.windowStart=now; self.retries=0 end
    self.goodSince=nil
    Dive:cancelPending('Movement error'); Dive.aimVector=nil; Dive.aimUntil=0
    stopMove(); releaseDive(); log('ERROR','Movement frame: '..self.lastError)
    if cfg.autoRecover and self.retries<self.retryLimit then
        self.retries=self.retries+1
        MenuState:suspend('Temporary movement error; retry '..self.retries,false)
        S.retryAt=now+math.min(3,0.4*2^(self.retries-1))
        S.status='Recovering movement'; self.blockedReason='Temporary frame error'
    else
        MenuState:suspend('Repeated movement error',true)
        S.status='Movement fault; inspect diagnostics'; self.blockedReason='Repeated frame error'
    end
end
function MotionHealth:report(now)
    local root,hum=character()
    local role=readRoleAttribute()
    local goal=S.goal and 'Calibrated' or 'Not calibrated'
    local area='Unknown'
    if root and S.goal then
        local r=root.Position-S.goal.center
        area=string.format('Lateral %.1f / %.1f | depth %.1f / %.1f',r:Dot(S.goal.right),cfg.width+12,r:Dot(S.goal.forward),cfg.maxAutoPositionDepth)
    end
    local reason=MenuState.reason
    if role==false then reason='Game reports a non-GK position'
    elseif not root then reason='No character'
    elseif MenuState.fault then reason='Fault latched: '..reason
    elseif not S.goal then reason='Calibrate inside the goal'
    elseif not cfg.enabled then reason='Paused: '..reason
    elseif now<X.manualUntil then reason='Manual control pause'
    elseif now<S.retryAt then reason='Recovery delay'
    elseif not S.moveTarget then reason='No movement target'
    else reason=S.status end
    return string.format('Role: %s | Goal: %s\n%s\nRequested: %s | Engine: %s\n%s\nTarget: %.1f | Actual speed: %.1f | Command: %.1f\n%s | %s\nBall: %s | Return to center: %s\nFrames: %d | Commands: %d | Errors: %d | Retries: %d\nLast error: %s',
        role==true and 'GK' or role==false and 'Field player' or 'Unverified',goal,area,tostring(MenuState.requested),tostring(cfg.enabled),reason,
        self.targetDistance,self.actualSpeed,self.requestedSpeed,self.observation,MenuState.motionRoute,
        S.ball and S.ball.Name or 'None',tostring(cfg.centerIdle),self.frames,self.commands,self.errors,self.retries,self.lastError~='' and self.lastError or 'None')
end
-- Manual control has priority over every automated movement path.
-- Read the actual player control vector rather than Humanoid.MoveDirection,
-- which can be produced by the GK motor itself.
X.manualControl={active=false,source='None',controls=nil,checked=false,lastError='',touches={},lastIdleNotice=-math.huge}
function X.manualControl:read()
    if UIS:GetFocusedTextBox() then return false,'Text input' end
    local anyOwned=next(S.held)~=nil
    if self.controls and not anyOwned then
        local ok,v=pcall(function() return self.controls:GetMoveVector() end)
        if ok and typeof(v)=='Vector3' then
            if flat(v).Magnitude>0.14 then return true,'Player controls' end
            if UIS.TouchEnabled then return false,'Joystick released' end
        elseif not ok then self.lastError=tostring(v) end
    end
    if not UIS.TouchEnabled then
        for _,key in ipairs({Enum.KeyCode.W,Enum.KeyCode.A,Enum.KeyCode.S,Enum.KeyCode.D,Enum.KeyCode.Up,Enum.KeyCode.Down,Enum.KeyCode.Left,Enum.KeyCode.Right}) do
            if not S.held[key] and UIS:IsKeyDown(key) then return true,'Keyboard' end
        end
    else
        if next(self.touches) then return true,'Touch joystick fallback' end
    end
    return false,'Released'
end
function X.manualControl:yield(now,source)
    X.manualUntil=now+math.max(0, cfg.manualPauseTime)
    if not self.active then
        self.active=true
        Dive:cancelPending('Manual movement')
        Dive:releaseJump()
        releaseDive(); releasePointer()
        Dive.aimVector=nil; Dive.aimUntil=0; Dive.shotEvidence=nil
        stopMove()
        S.history={}; S.prediction=nil; S.wasThreat=false; X.trajectory={}
        clearPredictor()
    end
    self.source=source
    S.status='Manual movement | GK waiting'
end
function X.manualControl:update(now)
    if not cfg.manualOverride then self.active=false; X.manualUntil=0; return false end
    if not cfg.enabled and not MenuState.requested and not self.active then return false end
    local held,source=self:read()
    if held then self:yield(now,source); return true end
    if self.active then
        self.active=false
        X.manualUntil=now+math.max(0,cfg.manualPauseTime)
        S.status='Manual movement released | GK delay'
    end
    if now<X.manualUntil then return true end
    return false
end
function X.manualControl:summary(now)
    return string.format('Manual input: %s | %s\\nGK resume in: %.1fs | Joystick API: %s',self.active and 'Held' or 'Released',self.source,math.max(0,X.manualUntil-now),self.controls and 'Available' or 'Fallback')
end
local function movementFrame(dt)
    if not S.alive then return end
    local now=os.clock()
    local root,hum=character()
    if X.manualControl:update(now) then
        MenuState.motionRoute='Manual priority'; MenuState.motionProbe=nil
        return
    end
    if Dive.pending and Dive:advancePending(now,root,hum) then return end
    if not root then stopMove(); return end
    if now<S.diveUntil then
        if Dive.aimUntil and now<Dive.aimUntil and Dive.aimVector then
            Dive:driveDirection(hum,Dive.aimVector)
        else
            releaseMovementKeys(); Dive.aimVector=nil; Dive.aimUntil=0
        end
        return
    elseif Dive.aimVector then releaseMovementKeys(); Dive.aimVector=nil; Dive.aimUntil=0 end
    if not cfg.enabled or now<S.retryAt or now<X.manualUntil then
        MenuState.motionRoute='Paused: '..tostring(S.status); MenuState.motionProbe=nil; return
    end
    if not S.moveTarget then MenuState.motionRoute='No movement target'; MenuState.motionProbe=nil; return end
    local delta=flat(S.moveTarget-root.Position)
    local distance=delta.Magnitude
    local threshold=S.moving and cfg.deadzone or cfg.deadzone+0.7
    local desired=Vector3.zero
    if distance>threshold then
        desired=calculateArrival(root,hum,delta,distance,threshold,dt)
        S.moving=desired.Magnitude>0.01
    else S.moving=false; Q.arrivalState="Settled"; Q.arrivalError=distance end
    -- A successful SendKeyEvent pcall is not evidence of actual movement.
    -- On touch, do not use that route at all. On keyboard clients, observe
    -- movement and switch to native control if the input is not producing it.
    MotionHealth:observe(root,hum,desired,now)
    local unit=desired.Magnitude>0.05 and desired.Unit or Vector3.zero
    MenuState.motionAlignment=flat(hum.MoveDirection):Dot(unit)
    MenuState.motionSpeed=flat(root.AssemblyLinearVelocity):Dot(unit)
    if cfg.keyboardMove and not UIS.TouchEnabled and not MenuState.keyboardFailed then
        if applyKeyboard(desired) then
            MenuState.motionRoute='Keyboard (observing movement)'
            if desired.Magnitude<0.25 or MenuState.motionAlignment>=0.4 or MenuState.motionSpeed>=0.6 then
                MenuState.motionProbe=nil; return
            end
            MenuState.motionProbe=MenuState.motionProbe or now
            if now-MenuState.motionProbe<0.25 then return end
            log('INFO','Keyboard input sent but movement not observed; native fallback')
        else log('ERROR','Keyboard movement unavailable; using native movement') end
        MenuState.keyboardFailed=true
    end
    MenuState.motionProbe=nil
    MenuState.motionRoute=UIS.TouchEnabled and 'Native (touch)' or (MenuState.keyboardFailed and 'Native fallback' or 'Native')
    releaseMovementKeys()
    local rate=desired.Magnitude<S.moveVector.Magnitude and cfg.brakeRate or cfg.accelerationRate
    S.moveVector=S.moveVector:Lerp(desired,1-math.exp(-math.clamp(dt,0,0.1)*rate))
    if S.moveVector.Magnitude<0.035 then S.moveVector=Vector3.zero end
    hum:Move(S.moveVector,false)
    MotionHealth.commands=MotionHealth.commands+1; MotionHealth.lastCommandAt=now
end
local function dive(now,manual)
    return Dive:dispatch(now,manual,nil)
end
-- The action owner is resolved independently from observation. A manual pause
-- never gives the automatic engine permission to move or send an input.
Dive.cycle={phase='Waiting',reason='Startup',changedAt=os.clock(),transitions=0,history={},observations=0,passive=0}
function Dive.cycle:choose(d)
    if not d.enabled then return 'Waiting','Engine disabled' end
    if d.manual then return 'Manual','Player controls have priority' end
    if d.recovering then return 'Waiting','Runtime recovery' end
    if not d.ready then return 'Waiting','Character or goal unavailable' end
    if d.pending then return 'Prepare','One pending action' end
    if d.inAction then return 'Recover','Previous action owns movement' end
    if not d.ball then return 'Search','No selected ball' end
    return 'Track','Observe before choosing an action'
end
function Dive.cycle:set(phase,reason,now)
    if self.phase~=phase then
        self.transitions=self.transitions+1; self.changedAt=now
        pushLimited(self.history,{phase=phase,reason=reason,time=now},12)
    end
    self.phase=phase; self.reason=reason
end
function Dive.cycle:report(now)
    return string.format('Phase: %s | %.2fs\n%s\nObservations: %d | Passive: %d | Transitions: %d\nLast decision: %s',self.phase,math.max(0,now-self.changedAt),self.reason,self.observations,self.passive,self.transitions,tostring(Dive.audit.lastGate))
end
function Dive.cycle:tests()
    local cases={
        {{enabled=false,manual=true,ready=true},'Waiting'},
        {{enabled=true,manual=true,ready=true,pending=true,inAction=true,ball=true},'Manual'},
        {{enabled=true,manual=true,ready=false},'Manual'},
        {{enabled=true,recovering=true,ready=true,ball=true},'Waiting'},
        {{enabled=true,ready=false,pending=true},'Waiting'},
        {{enabled=true,ready=true,pending=true,ball=true},'Prepare'},
        {{enabled=true,ready=true,inAction=true,ball=true},'Recover'},
        {{enabled=true,ready=true,ball=false},'Search'},
        {{enabled=true,ready=true,ball=true},'Track'},
    }
    local pass=0
    for _,c in ipairs(cases) do if self:choose(c[1])==c[2] then pass=pass+1 end end
    return pass,#cases
end
local function tick(now)
    if not cfg.enabled then Dive.cycle:set('Waiting','Engine disabled',now); Dive:gate('Auto GK paused',now); return end
    local manual=X.manualControl.active or now<X.manualUntil
    local manualReason=X.manualControl.active and 'Manual joystick held' or string.format('Manual release: %.2fs remaining',math.max(0,X.manualUntil-now))
    if manual then Dive.cycle:set('Manual',manualReason,now) end
    if readRoleAttribute()==false then Dive.cycle:set('Waiting','Not assigned GK',now); Dive:gate('Not assigned GK',now); MenuState:suspend("Not assigned GK"); if not manual then stopMove() end; releaseDive(); S.status="Not assigned GK"; return end
    if now<S.retryAt then Dive.cycle:set('Waiting','Runtime recovery',now); Dive:gate('Recovering from runtime error',now); S.status='Recovering'; return end
    local root,hum=character()
    if not root then Dive.cycle:set('Waiting','No active character',now); Dive:gate('No active character',now); S.status='Waiting for character'; if not manual then stopMove() end; return end
    local goal=S.goal
    if not goal then Dive.cycle:set('Waiting','Goal not calibrated',now); Dive:gate('Goal not calibrated',now); S.status='Calibration required'; if not manual then stopMove() end; return end
    local rel=root.Position-goal.center
    if math.abs(rel:Dot(goal.right))>cfg.width+12 or math.abs(rel:Dot(goal.forward))>cfg.maxAutoPositionDepth then
        if manual then Dive:gate(manualReason,now); return end
        Dive.cycle:set('Waiting','Outside goal area',now); MenuState:suspend('Outside goal area'); S.status='Outside goal area'; stopMove(); releaseDive(); return
    end
    local owned=Dive.pending~=nil or now<S.diveUntil
    -- Keep the selected ball stable while an action owns movement. Never issue
    -- another action or a positioning command while preparing or recovering.
    local ball
    if Dive.pending then
        ball=S.ball
        if ball and not ball:IsDescendantOf(Workspace) then ball=nil end
    else ball=chooseBall(now,goal.center) end
    local phase,reason=Dive.cycle:choose({enabled=cfg.enabled,manual=manual,ready=true,pending=Dive.pending~=nil,inAction=owned,ball=ball~=nil})
    if phase~='Track' then Dive.cycle:set(phase,manual and manualReason or reason,now) end
    local targetX=0
    Dive.rush.walkTarget=nil
    if not ball then
        Dive.shotEvidence=nil; Dive:note('Ball not found',now)
        S.status='Searching for ball'; P.direction:reset(nil); S.prediction=nil; S.wasThreat=false; X.trajectory={}; if P.ball then clearPredictor() end; recordShot(now,false,nil,root)
        if manual or owned then return end
        if not cfg.centerIdle then stopMove(); return end
    else
        Dive.cycle.observations=Dive.cycle.observations+1
        if manual or owned then Dive.cycle.passive=Dive.cycle.passive+1 end
        -- Discard stale pre-kick samples when the replicated motion resumes or changes abruptly.
        local shot=X.freshMotion or {}; X.freshMotion=shot
        local rawNow=ball.AssemblyLinearVelocity
        local pNow=ball.Position
        local camera=Workspace.CurrentCamera
        local cinematic=camera and (camera.CameraType==Enum.CameraType.Scriptable) or false
        local gap=shot.at and now-shot.at or math.huge
        local changed=shot.ball~=ball or gap>0.22 or (shot.anchored and not ball.Anchored) or (shot.cinematic and not cinematic)
        if shot.ball==ball and shot.raw and validVector(rawNow) and validVector(shot.raw) then
            local old,new=flat(shot.raw),flat(rawNow)
            if new.Magnitude>=35 and (old.Magnitude<8 or (new-old).Magnitude>=math.max(28,old.Magnitude*0.65)) then changed=true end
        end
        if changed then
            Dive.shotEvidence=nil; S.history={}; clearPredictor(); P.direction:reset(ball); S.prediction=nil; S.wasThreat=false
            shot.resets=(shot.resets or 0)+1
        end
        shot.ball=ball; shot.at=now; shot.raw=rawNow; shot.anchored=ball.Anchored; shot.cinematic=cinematic
        local p,v,a=track(ball,now)
        if cfg.advancedPrediction then
            local quality
            v,a,quality=estimateAdvanced(ball,p,v,a,now)
            S.confidence=quality; S.speed=v.Magnitude
            evaluateForecasts(ball,p,now)
        end
        local raw=ball.AssemblyLinearVelocity
        if not validVector(raw) then raw=Vector3.zero end
        if P.direction.options.enabled then
            v,a=P.direction:estimate(ball,p,raw,v,a,now)
            S.speed=v.Magnitude
        end
        X.trajectory={p=p,v=v,a=a}
        local offset=p-goal.center
        local depth=offset:Dot(goal.forward)
        local hit=crossing(p,v,cfg.acceleration and a or Vector3.zero,goal,cfg.horizon)
        local aim=nil
        if P.direction.options.enabled then
            local f=P.direction:predict(p,v,cfg.acceleration and a or Vector3.zero,raw,goal,root,now)
            hit=f.goal; aim=f.save or hit
            -- Fresh physical velocity may provide evidence before the history fills.
            if hit and P.direction.last and P.direction.last.model=='Fresh fast shot' then
                S.confidence=math.max(S.confidence,0.35)
            end
            P.direction:observe(p,now,goal)
        end
        S.prediction=hit
        local uncertainty=cfg.useUncertainty and cfg.advancedPrediction and estimateUncertainty(hit) or 0
        local threat=hit and math.abs(hit.x)<=cfg.width+1+math.min(uncertainty,3) and hit.y>=-4 and hit.y<=cfg.height+math.min(uncertainty,2)
        if hit then hit.uncertainty=uncertainty end
        if threat and not S.wasThreat then S.shots=S.shots+1 end
        S.wasThreat=not not threat
        recordShot(now,threat,hit,root)
        -- Observation stays live even when manual control or an existing action
        -- prevents the engine from issuing commands. Use the same evidence
        -- routine to refresh the sample, without dispatching any new input.
        if manual or owned then
            Dive:verifyShot(now,ball,p,hit,threat,depth)
            if manual then Dive:gate(manualReason,now); S.status=manualReason
            else S.status=Dive.pending and 'Preparing dive' or 'Dive recovery' end
            return
        end
        if depth<0 or depth>cfg.maxDepth then
            S.status='Ball outside tracking zone'
            if not cfg.centerIdle then stopMove(); return end
        elseif threat and cfg.predict then
            targetX=chooseTacticalX(root,p,v,hit,threat,offset,depth)
            if aim and P.direction.options.earlyPosition then targetX=P.direction:target(root,goal,aim,hum) or targetX end
            S.status='Incoming shot'
        else
            targetX=chooseTacticalX(root,p,v,hit,false,offset,depth)
            S.status='Tracking ball'
        end
        Dive:tick(now,root,ball,p,v,a,hit,threat,depth)
        -- The action owns movement until completion. Do not overwrite its direction.
        if Dive.pending or now<S.diveUntil then
            Dive.cycle:set(Dive.pending and 'Prepare' or 'Recover',Dive.pending and 'Direction and jump preparation' or 'Action owns movement',now)
            return
        end
    end
    if manual or owned then return end
    Dive.cycle:set(ball and 'Position' or 'Search',ball and 'Tracking without a new action' or 'Waiting for ball',now)
    targetX=math.clamp(targetX,-cfg.width,cfg.width)
    local destination=Dive.rush.walkTarget or (goal.center+goal.right*targetX+goal.forward*cfg.depth)
    if Dive.rush.walkTarget then S.status='Auto Rush: approaching ball' end
    destination=Vector3.new(destination.X,root.Position.Y,destination.Z)
    moveTo(root,hum,destination,now)
    movementHealth(now,root,destination)
    recordMovementTrace(now,root)
end
boot.stage = 'Create main window'
local Window=UI:CreateWindow({Name='Script Hub',Theme='Nebula',IntroEnabled=false,CheckForUpdates=false})
assert(Window, 'LucidUI returned no window; close the previous instance and restart Roblox')
boot.stage = 'Create menu controls'
local A=Window:CreateTab({Name='Goalkeeper',Icon='shield'})
local B=Window:CreateTab({Name='Calibration',Icon='settings'})
local C=Window:CreateTab({Name='Diagnostics',Icon='activity'})
local V=Window:CreateTab({Name='Visuals',Icon='eye'})
local R=Window:CreateTab({Name='Auto Position',Icon='map-pin'})
local T=Window:CreateTab({Name='Advanced',Icon='sliders'})
local roles=R:CreateSection({Name='Automatic GK role selection'})
local goals=R:CreateSection({Name='Goal recognition and positioning'})
local advanced=T:CreateSection({Name='Movement controller'})
local tactics=T:CreateSection({Name='Tactical positioning'})
local geometry=V:CreateSection({Name='Local hitbox and trajectory'})
local liveRoles=roles:CreateTextDisplay({Title='Role selector',Content=X.roleStatus})
local liveGoals=goals:CreateTextDisplay({Title='Goal locator',Content=X.goalStatus})
local modelTab=Window:CreateTab({Name='Prediction Lab',Icon='activity'})
local modelOptions=modelTab:CreateSection({Name='Observed ball physics'})
local modelTests=modelTab:CreateSection({Name='Validation and diagnostics'})
P.direction.section=modelTab:CreateSection({Name='V6 Direction & Interception'})
P.direction.labSection=modelTab:CreateSection({Name='V6 Shot Replay Lab'})
local recognitionTab=Window:CreateTab({Name='Recognition',Icon='search'})
local ballRecognition=recognitionTab:CreateSection({Name='Ball recognition and stability'})
local fieldRecognition=recognitionTab:CreateSection({Name='Field geometry'})
local roleInspection=recognitionTab:CreateSection({Name='Selection screen inspection'})
local ballRecognitionDisplay=ballRecognition:CreateTextDisplay({Title='Ball candidate details',Content='Waiting'})
local goalRecognitionDisplay=fieldRecognition:CreateTextDisplay({Title='Geometry diagnostics',Content='Waiting'})
local roleInspectionDisplay=roleInspection:CreateTextDisplay({Title='Visible positions',Content='Tap inspect'})
local sessionDisplay=modelTests:CreateTextDisplay({Title='Session summary',Content='Waiting'})
local modelDisplay=modelTests:CreateTextDisplay({Title='Model fit',Content='Waiting for ball'})
local traceDisplay=modelTests:CreateTextDisplay({Title='Movement trace',Content='Disabled'})
local visuals=V:CreateSection({Name='Ball ESP'})
local control=A:CreateSection({Name='Main controls'})
local tune=A:CreateSection({Name='Prediction and movement'})
local ds=A:CreateSection({Name='Auto Dive | V6'})
local setup=B:CreateSection({Name='Goal calibration'})
local detection=B:CreateSection({Name='Ball identification'})
local monitor=C:CreateSection({Name='Live telemetry'})
local movementMonitor=C:CreateSection({Name='V11 | Movement health'})
local motionDisplay=movementMonitor:CreateTextDisplay({Title='Why movement stopped',Content='Waiting for character'})
Dive.cycle.display=movementMonitor:CreateTextDisplay({Title='Ordered cycle | live phase',Content='Waiting for character'})
movementMonitor:CreateButton({Name='Run cycle priority tests',Callback=function()
    local pass,total=Dive.cycle:tests(); notify('Cycle tests',string.format('%d/%d state priority cases',pass,total))
end})
movementMonitor:CreateTextDisplay({Title='Build / attribution',Content='SCRIPT-HUB / BLR / LATERAL-SAVE-01 | Source attribution marker; not a copy lock.'})
movementMonitor:CreateButton({Name='Refresh motion diagnosis',Callback=function()
    local ok,result=pcall(MotionHealth.report,MotionHealth,os.clock())
    motionDisplay:Set(ok and result or tostring(result))
end})
local recovery=C:CreateSection({Name='Recovery and tests'})
local status=monitor:CreateTextDisplay({Title='Engine status',Content=S.status})
local telemetry=monitor:CreateTextDisplay({Title='Telemetry',Content='Waiting for calibration'})
local logDisplay=monitor:CreateTextDisplay({Title='Event log',Content='No events yet'})
local extraDisplay=monitor:CreateTextDisplay({Title='Advanced telemetry',Content='Waiting'})
local toggle
local function syncToggle()
    MenuState:sync(os.clock(),true)
end
local function toggleOption(section,name,key)
    return MenuState:bindBool(section,name,key,function() return cfg[key] end,function(v) cfg[key]=v end,MenuState:groupOf(key))
end
local function slider(section,name,key,lo,hi,inc,scale)
    scale=scale or 1
    MenuState:bindSlider(section,name,key,function() return cfg[key] end,function(v) cfg[key]=v end,lo,hi,inc,scale,MenuState:groupOf(key))
end
toggle=control:CreateToggle({Name='Auto GK (keep enabled)',Flag='E7_autoGK',CurrentValue=MenuState.requested,Callback=function(v)
    MenuState:callback('autoGK',v,function(value)
        MenuState:want(value,'Menu')
        if not value then
            cfg.enabled=false; stopMove(); releaseDive(); S.status='Disabled'; MenuState:setPhase('Off','Manual selection')
        elseif not S.goal then
            MenuState:suspend('Waiting for calibration'); S.status='Calibration required'; X.autoGoalPending=cfg.autoPosition
        else
            -- Activation is evaluated against the current role and geometry by the runtime.
            MenuState:setPhase('Waiting','Manual enable requested')
        end
    end)
end})
MenuState:attach('autoGK',toggle,function() return MenuState.requested end)
toggleOption(control,'Predict goal crossing','predict')
toggleOption(control,'Return to center','centerIdle')
toggleOption(control,'Estimate acceleration','acceleration')
slider(tune,'Update interval (ms)','interval',15,200,5,1000)
slider(tune,'Prediction horizon (ms)','horizon',200,2000,50,1000)
local keyboardToggle=tune:CreateToggle({Name='Keyboard movement (desktop only)',Flag='E7_keyboardMove',CurrentValue=cfg.keyboardMove,Callback=function(v)
    MenuState:callback('keyboardMove',v,function(value) releaseMovementKeys(); S.moveVector=Vector3.zero; cfg.keyboardMove=value; MenuState.keyboardFailed=false end)
end})
MenuState:attach('keyboardMove',keyboardToggle,function() return cfg.keyboardMove end)
MenuState:registerBoolean('keyboardMove','movement',function() return cfg.keyboardMove end,function(v) cfg.keyboardMove=v; MenuState.keyboardFailed=false; releaseMovementKeys() end)
slider(tune,'Slow approach radius','slowRadius',2,12,1)
slider(tune,'Movement smoothing (%)','smooth',10,100,5,100)
slider(tune,'Movement deadzone','deadzone',1,4,0.2)
slider(tune,'Minimum shot speed','minSpeed',2,35,1)
slider(tune,'Tracking distance','maxDepth',20,200,5)
local diveToggle=ds:CreateToggle({Name='Auto Dive (experimental)',Flag='E7_autoDive',CurrentValue=cfg.autoDive,Callback=function(v) MenuState:callback('autoDive',v,function(value) cfg.autoDive=value; if not value then releaseDive(); releasePointer(); Dive:clear() end end) end})
MenuState:attach('autoDive',diveToggle,function() return cfg.autoDive end)
slider(ds,'Dive trigger (ms)','diveTime',80,500,10,1000)
slider(ds,'Latency allowance (ms)','latency',0,200,10,1000)
slider(ds,'Dive distance','diveRange',4,25,1)
slider(ds,'Key hold (ms)','diveHold',50,250,10,1000)
ds:CreateButton({Name='Test dive key now (Q only)',Callback=function()
    local old,fallback=Dive.cfg.mode,Dive.cfg.autoFallback
    Dive.cfg.mode='keyboard'; Dive.cfg.autoFallback=false
    local ok,err=pcall(dive,os.clock(),true)
    Dive.cfg.mode=old; Dive.cfg.autoFallback=fallback
    if not ok then log('ERROR',err); notify('Q test',err) end
end})
slider(ds,'Dive cooldown (ms)','cooldown',500,2500,50,1000)
ds:CreateInput({Name='Dive keyboard key',Placeholder='Q',CurrentValue='Q',Callback=function(v)
    local key=tostring(v):upper(); local success,result=pcall(function() return Enum.KeyCode[key] end)
    if success and result then releaseDive(); cfg.diveKey=key else notify('Invalid key','Use a valid key such as Q.') end
end})
local espToggle=visuals:CreateToggle({Name='Ball ESP',Flag='E7_ballESP',CurrentValue=cfg.ballESP,Callback=function(v) MenuState:callback('ballESP',v,function(value) cfg.ballESP=value; if not value then destroyESP() end end) end})
MenuState:attach('ballESP',espToggle,function() return cfg.ballESP end)
MenuState:registerBoolean('ballESP','visuals',function() return cfg.ballESP end,function(v) cfg.ballESP=v; if not v then destroyESP() end end)
toggleOption(visuals,'Show distance','espDistance')
setup:CreateButton({Name='Calibrate at current position',Callback=function()
    calibrate(); if S.goal then
        X.autoGoalPending=false; X.goalChoice=nil; X.goalStatus='Manually calibrated'; X.goalSource='Manual'
        Q.lastDirection=Vector3.zero; Q.lastDesired=Vector3.zero; Q.lastSwitch=0
        S.moveVector=Vector3.zero; S.retryAt=0; X.manualUntil=0
        MenuState:setPhase('Waiting','Manual calibration completed')
    end
end})
setup:CreateButton({Name='Clear calibration',Callback=function() MenuState:want(false,'Clear calibration'); MenuState:suspend('Calibration cleared'); S.goal=nil; resetTracking(); stopMove(); releaseDive(); syncToggle(); S.status='Calibration required'; X.goalChoice=nil; X.goalStatus='Calibration cleared'; X.autoGoalPending=false end})
slider(setup,'Goal half width','width',5,35,1)
slider(setup,'Goal height above root','height',3,25,1)
slider(setup,'Position in front of goal','depth',0,8,1)
detection:CreateInput({Name='Ball object name',Placeholder='BALL',CurrentValue=cfg.name,Callback=function(v)
    if type(v)=='string' and #v>0 then cfg.name=v; resetTracking(); rebuild() end
end})
detection:CreateToggle({Name='Exact name only',CurrentValue=false,Callback=function(v) cfg.exact=v; resetTracking(); rebuild() end})
detection:CreateButton({Name='Rescan ball candidates',Callback=function()
    rebuild(); local root=character(); if not root then return end
    local p=chooseBall(os.clock(),root.Position); notify('Ball detection',p and p:GetFullName() or 'No matching replicated physical ball')
end})
toggleOption(recovery,'Recover from temporary errors','autoRecover')
toggleOption(recovery,'Remind me to recalibrate after respawn','resume')
recovery:CreateButton({Name='Reset tracking',Callback=function() stopMove(); resetTracking(); rebuild(); S.consecutive=0; S.retryAt=0; log('INFO','Tracking reset') end})
recovery:CreateButton({Name='Emergency stop',Callback=function() MenuState:stop('Emergency stop'); cfg.autoDive=false; cfg.autoRole=false; cfg.autoPosition=false; X.autoGoalPending=false; S.resumePending=false; stopMove(); releaseDive(); releasePointer(); destroyESP(); clearExtraVisuals(); cfg.ballESP=false; cfg.ballHitbox=false; cfg.goalVisual=false; cfg.pathVisual=false; cfg.reachVisual=false; syncToggle(); S.status='Stopped' end})
recovery:CreateButton({Name='Run prediction self-tests',Callback=function()
    local g={center=Vector3.zero,forward=Vector3.new(0,0,1),right=Vector3.new(-1,0,0)}
    local saved=cfg.minSpeed; cfg.minSpeed=1
    local tests={
        {Vector3.new(0,0,20),Vector3.new(0,0,-20),Vector3.zero,1},
        {Vector3.new(3,0,10),Vector3.new(0,0,-20),Vector3.zero,0.5},
        {Vector3.new(0,0,20),Vector3.new(0,0,20),Vector3.zero,nil},
        {Vector3.new(0,0,20),Vector3.new(0,0,-20),Vector3.zero,nil,0.2},
        {Vector3.new(0,0,10),Vector3.new(0,0,-10),Vector3.new(0,0,-20),(-1+math.sqrt(5))/2},
    }
    local passed=0
    for _,t in ipairs(tests) do
        local result=crossing(t[1],t[2],t[3],g,t[5] or 2)
        if (not result and not t[4]) or (result and t[4] and math.abs(result.time-t[4])<0.001) then passed=passed+1 end
    end
    cfg.minSpeed=saved
    log('INFO',string.format('Prediction tests: %d/%d',passed,#tests)); notify('Self-test',string.format('%d/%d passed',passed,#tests))
end})
-- All new controls use the same LucidUI API as the previous version.
toggleOption(roles,'Auto select GK when available','autoRole')
roles:CreateInput({Name='Preferred team: any / home / away / blue / red',Placeholder='any',CurrentValue=cfg.preferredTeam,Callback=function(v)
    local value=normalizedWords(v)
    if value=='any' or value=='home' or value=='away' or value=='blue' or value=='red' then
        cfg.preferredTeam=value; X.roleAttempts=0; X.roleScanAt=0
    else notify('Team','Use any, home, away, blue or red.') end
end})
roles:CreateInput({Name='Selection input: mouse / touch',Placeholder='mouse',CurrentValue=cfg.roleInput,Callback=function(v)
    local value=normalizedWords(v)
    if value=='mouse' or value=='touch' then cfg.roleInput=value else notify('Input','Use mouse or touch.') end
end})
slider(roles,'Retry interval (seconds)','roleRetry',2,10,0.5)
slider(roles,'Maximum selection attempts','roleMaxAttempts',1,4,1)
roles:CreateButton({Name='Scan role screen without clicking',Callback=function()
    local item,why=detectRoleButton(); X.roleStatus=why
    if item then X.roleStatus=why..' | '..item.team; X.roleButtonPath=item.button:GetFullName() end
    notify('Role scan',X.roleStatus)
end})
roles:CreateButton({Name='Try visible GK selection now',Callback=function()
    X.roleAttempts=0; X.roleAttemptAt=-math.huge; roleTick(os.clock(),true)
end})
toggleOption(goals,'Recognize nearby goal after spawn','autoPosition')
toggleOption(goals,'Start GK after recognized selection','autoStartGK')
toggleOption(goals,'Use recognized goal dimensions','autoGoalDimensions')
slider(goals,'Maximum goal recognition distance','autoGoalRange',15,60,1)
goals:CreateButton({Name='Scan goal geometry',Callback=function()
    local result=goalScan(); notify('Goal scan',string.format('%d candidates',#result))
end})
goals:CreateButton({Name='Calibrate nearest recognized goal',Callback=function()
    local root=character(); if not root then notify('Goal','Character not ready'); return end
    local success=selectGoal(root,true); notify('Goal',success and 'Calibrated' or X.goalStatus)
end})
goals:CreateButton({Name='Rearm automatic goal search',Callback=function()
    MenuState:suspend('Goal search requested'); stopMove(); releaseDive(); S.goal=nil; X.autoGoalPending=true; X.goalChoice=nil; X.goalStatus='Search armed'; syncToggle()
end})
local hitboxToggle=toggleOption(geometry,'Ball hitbox outline (visual only)','ballHitbox')
geometry:CreateButton({Name='Restore visual hitbox now',Callback=function()
    cfg.ballHitbox=true; MenuState:syncOne('ballHitbox'); removeVisual('BallHitbox'); X.lastVisual=0
    local root=character(); if root then local ball=chooseBall(os.clock(),root.Position); if ball then pcall(visualHitbox,ball,root) end end
end})
slider(geometry,'Visual hitbox padding','hitboxPadding',0,8,0.25)
toggleOption(geometry,'Estimated dive reach sphere','reachVisual')
toggleOption(geometry,'Goal and target marker','goalVisual')
toggleOption(geometry,'Predicted ball path','pathVisual')
slider(geometry,'Trajectory resolution','pathSteps',4,24,1)
slider(geometry,'Visual refresh (ms)','visualInterval',80,500,20,1000)
toggleOption(advanced,'Prioritize manual joystick / keyboard','manualOverride')
slider(advanced,'Resume after release (ms)','manualPauseTime',250,3000,50,1000)
X.manualControl.display=advanced:CreateTextDisplay({Title='Manual control priority',Content='Waiting for control input'})
slider(advanced,'Acceleration response','accelerationRate',3,25,1)
slider(advanced,'Braking response','brakeRate',3,30,1)
slider(advanced,'Minimum walking strength (%)','minMoveStrength',5,70,5,100)
slider(advanced,'Stall detection (ms)','stuckTimeout',500,4000,100,1000)
slider(advanced,'Movement limit from goal','maxAutoPositionDepth',10,45,1)
slider(advanced,'Pause during dive (ms)','divePause',150,800,25,1000)
toggleOption(tactics,'Adaptive angle coverage','adaptivePosition')
toggleOption(tactics,'Limit target to reachable intercept','reachableIntercept')
slider(tactics,'Angle coverage weight (%)','angleWeight',10,95,5,100)
slider(tactics,'Reaction allowance (ms)','reactionBuffer',0,200,10,1000)
recovery:CreateButton({Name='Run extended diagnostics',Callback=runExtraTests})
recovery:CreateButton({Name='Clear shot history',Callback=function() X.shotHistory={}; X.activeShot=nil end})
recovery:CreateButton({Name='Pause all automatic functions',Callback=function()
    MenuState:stop('Pause all'); cfg.autoRole=false; cfg.autoPosition=false; cfg.autoDive=false
    X.autoGoalPending=false; stopMove(); releaseDive(); releasePointer(); syncToggle(); S.status='All automation paused'
end})

-- Additional prediction and input controls.
toggleOption(modelOptions,'Adaptive prediction models','advancedPrediction')
toggleOption(modelOptions,'Curved trajectory regression','curvePrediction')
toggleOption(modelOptions,'Smooth noisy velocity observations','filterVelocity')
toggleOption(modelOptions,'Use estimated uncertainty','useUncertainty')
slider(modelOptions,'Maximum samples','sampleLimit',6,24,1)
slider(modelOptions,'Sample window (ms)','sampleWindow',150,600,25,1000)
slider(modelOptions,'Observed velocity weighting (%)','observedWeight',10,100,5,100)
slider(modelOptions,'Curve weighting (%)','curveWeight',0,100,5,100)
slider(modelOptions,'Velocity response','velocityResponse',5,40,1)
slider(modelOptions,'Velocity reset threshold','velocityResetThreshold',10,100,5)
slider(modelOptions,'Maximum fitted speed','maxObservedSpeed',100,500,10)
slider(modelOptions,'Maximum fitted acceleration','maxObservedAcceleration',100,600,10)
slider(modelOptions,'Fit residual scale','maxFitError',0.5,8,0.25)
slider(modelOptions,'Forecast validation (ms)','validationHorizon',100,400,25,1000)
slider(ds,'Minimum dive confidence (%)','minDiveConfidence',15,95,5,100)
toggleOption(ds,'Avoid diving when ball is obstructed','checkOcclusion')
ds:CreateInput({Name='Dive input: auto / keyboard / touch / mouse',Placeholder='auto',CurrentValue=Dive.cfg.mode,Callback=function(v)
    local input=normalizedWords(v)
    if input=='auto' or input=='keyboard' or input=='touch' or input=='mouse' then releaseDive(); releasePointer(); Dive.cfg.mode=input
    else notify('Dive input','Use auto, keyboard, touch or mouse.') end
end})
ds:CreateInput({Name='Visible dive button label',Placeholder='Inmersión (GK)',CurrentValue=cfg.diveButtonLabel,Callback=function(v)
    if type(v)=='string' and #v>0 then cfg.diveButtonLabel=v; D.button=nil; D.lastScan=0 end
end})
ds:CreateButton({Name='Detect visible dive control',Callback=function()
    local button=findDiveButton(true); notify('Dive control',button and D.lastPath or D.status)
end})
modelTests:CreateButton({Name='Run numerical prediction tests',Callback=predictionTestSuite})
P.direction.display=P.direction.section:CreateTextDisplay({Title='Shot direction',Content='Waiting'})
P.direction.statsDisplay=P.direction.section:CreateTextDisplay({Title='Observed accuracy',Content='Waiting'})
function P.direction:addToggle(label,key)
    MenuState:bindBool(self.section,label,'direction_'..key,function() return self.options[key] end,function(v) self.options[key]=v end,'direction')
end
function P.direction:addSlider(label,key,lo,hi,step,scale)
    scale=scale or 1
    MenuState:bindSlider(self.section,label,'direction_'..key,function() return self.options[key] end,function(v) self.options[key]=v end,lo,hi,step,scale,'direction')
end
P.direction:addToggle('V6 direction model','enabled')
P.direction:addToggle('Prioritize new kick velocity','prioritizeRecent')
P.direction:addToggle('Recent weighted fit','robust')
P.direction:addToggle('Earlier interception positioning','earlyPosition')
P.direction:addSlider('Lookahead (ms)','lookAhead',800,2500,50,1000)
P.direction:addSlider('Interception plane offset','planeOffset',0.5,6,0.25)
P.direction:addSlider('Model disagreement threshold','disagreement',2,15,0.5)
P.direction:addSlider('Direction change angle','changeAngle',15,90,5)
P.direction:addSlider('Velocity change threshold','changeSpeed',10,60,5)
P.direction:addSlider('Recent observation window (ms)','window',100,500,25,1000)
P.direction:addSlider('Instant velocity weight (%)','instantWeight',20,100,5,100)
P.direction:addSlider('Early walking lead (ms)','positionLead',0,250,10,1000)
P.direction:addSlider('Walk reserve (%)','walkReserve',40,100,5,100)
P.direction.section:CreateButton({Name='Run V6 direction tests',Callback=function() local msg=P.direction:tests(); notify('V6 direction tests',msg); log('INFO',msg) end})
P.direction.section:CreateButton({Name='Clear V6 observed diagnostics',Callback=function() P.direction.errors={}; P.direction.history={}; P.direction:reset(nil) end})
P.direction.labDisplay=P.direction.labSection:CreateTextDisplay({Title='Offline shot simulation',Content='Not run'})
P.direction.labSection:CreateSlider({Name='Simulated network delay (ms)',Range={0,160},Increment=10,CurrentValue=40,Callback=function(v) P.direction.lab.delay=v/1000 end})
P.direction.labSection:CreateSlider({Name='Simulated noise (studs)',Range={0,2},Increment=0.25,CurrentValue=0.25,Callback=function(v) P.direction.lab.noise=v end})
P.direction.labSection:CreateButton({Name='Run 22 simulated shot scenarios',Callback=function()
    P.direction.lab.scenario='All'; local good,result=pcall(P.direction.runLab,P.direction)
    P.direction.labDisplay:Set(good and result or tostring(result)); notify('Shot replay',good and 'Simulation complete' or 'Simulation error')
end})
modelTests:CreateButton({Name='Clear prediction statistics',Callback=function()
    clearPredictor(); P.results={}; P.residuals={}; P.modelCounts={}; P.discarded=0; P.duplicate=0; P.blocked=0
end})
toggleOption(modelTests,'Record local movement trace','traceMovement')
slider(modelTests,'Large movement threshold','traceJumpSpeed',20,150,5)
modelTests:CreateButton({Name='Clear movement trace',Callback=function() P.trace={} end})
-- Recognition tuning and session inspection.
toggleOption(ballRecognition,'Include anchored named ball','trackAnchoredBall')
toggleOption(ballRecognition,'Allow partial configured name','allowPartialBallName')
toggleOption(ballRecognition,'Allow invisible named candidates','allowInvisibleBall')
slider(ballRecognition,'Minimum candidate size','minBallSize',0.05,2,0.05)
slider(ballRecognition,'Maximum candidate size','maxBallSize',3,20,1)
slider(ballRecognition,'Minimum roundness (%)','minBallRoundness',10,90,5,100)
slider(ballRecognition,'Maximum search radius','ballSearchRadius',100,1000,25)
slider(ballRecognition,'Ball retention score','ballRetentionBonus',0,40,1)
slider(ballRecognition,'Ball switch margin','ballSwitchMargin',0,30,1)
slider(ballRecognition,'Minimum identification score','minCandidateScore',20,120,5)
slider(ballRecognition,'Reselection interval (ms)','ballReselectInterval',150,1000,50,1000)
ballRecognition:CreateButton({Name='Rebuild ball index now',Callback=function() resetTracking(); clearPredictor(); rebuild(); notify('Ball index',string.format('%d parts inspected in %.1fms',Q.seen,Q.ballScanDuration)) end})
toggleOption(fieldRecognition,'Pair individual goal posts','scanGoalPosts')
toggleOption(fieldRecognition,'Recheck when team changes','recheckOnTeamChange')
slider(fieldRecognition,'Minimum full goal width','minGoalWidth',6,25,1)
slider(fieldRecognition,'Maximum full goal width','maxGoalWidth',35,100,5)
fieldRecognition:CreateButton({Name='Inspect detected goal paths',Callback=function()
    goalScan(); local lines={}
    for i=1,math.min(4,#Q.goalPaths) do table.insert(lines,Q.goalPaths[i]) end
    goalRecognitionDisplay:Set(#lines>0 and table.concat(lines,'\n') or 'No qualified goal geometry found')
end})
roleInspection:CreateButton({Name='Inspect visible position controls',Callback=function() roleInspectionDisplay:Set(inspectRoleScreen()) end})
roleInspection:CreateButton({Name='Reset role scanner',Callback=function()
    X.roleAttempts=0; X.roleScanAt=0; X.roleAttemptAt=-math.huge; X.roleWasVisible=false; X.roleStatus='Reset'
end})
toggleOption(advanced,'Precision braking near target','precisionArrival')
slider(advanced,'Expected deceleration','expectedDeceleration',10,100,5)
slider(advanced,'Direction reversal delay (ms)','reverseDelay',0,500,25,1000)
slider(advanced,'Direction reversal strength (%)','reverseStrength',25,100,5,100)
modelTests:CreateButton({Name='Run recognition checks',Callback=runRecognitionChecks})
-- Dive-specific live controls and diagnostics. Separate tab keeps gameplay controls
-- compact on tablets and phones. Diagnostics refresh on demand except live status.
Dive.tab=Window:CreateTab({Name='Dive Lab',Icon='activity'})
Dive.controlsSection=Dive.tab:CreateSection({Name='Input and activation'})
Dive.nearSection=Dive.tab:CreateSection({Name='Incoming ball fallback'})
Dive.diagnosticsSection=Dive.tab:CreateSection({Name='Local diagnosis'})
Dive.testSection=Dive.tab:CreateSection({Name='Numerical validation'})
Dive.live=ds:CreateTextDisplay({Title='Dive state',Content=Dive:summary()})
Dive.diagnosticDisplay=Dive.diagnosticsSection:CreateTextDisplay({Title='Input availability',Content='Tap Inspect input'})
Dive.controlDisplay=Dive.diagnosticsSection:CreateTextDisplay({Title='Recognized controls',Content='Tap Scan dive control'})
Dive.samplesDisplay=Dive.diagnosticsSection:CreateTextDisplay({Title='Shot decision history',Content='No samples'})
Dive.eventDisplay=Dive.diagnosticsSection:CreateTextDisplay({Title='Recent events',Content='No events'})
Dive.testDisplay=Dive.testSection:CreateTextDisplay({Title='Decision tests',Content='Not run'})
function Dive:makeToggle(section,name,key)
    return MenuState:bindBool(section,name,'dive_'..key,function() return self.cfg[key] end,function(v) self.cfg[key]=v end,'dive')
end
function Dive:makeSlider(section,name,key,lo,hi,step,scale)
    scale=scale or 1
    return MenuState:bindSlider(section,name,'dive_'..key,function() return self.cfg[key] end,function(v) self.cfg[key]=v end,lo,hi,step,scale,'dive')
end
Dive.controlsSection:CreateTextDisplay({Title='Default input',Content='Q (Inmersión GK). Use Test dive while assigned goalkeeper. An input event is not proof of a successful save.'})
Dive:makeToggle(Dive.controlsSection,'Fallback if input fails','autoFallback')
Dive:makeToggle(Dive.controlsSection,'Prefer visible touch control','preferTouch')
Dive:makeToggle(Dive.controlsSection,'Aim native movement before dive','directionEnabled')
Dive:makeToggle(Dive.controlsSection,'Auto Jump for high balls','autoJump')
Dive.controlsSection:CreateButton({Name='Test Space jump',Callback=function()
    local root,hum=character()
    if not root then notify('Jump test','No active character'); return end
    Dive:requestJump(os.clock(),hum,0)
    task.delay(0.4,function() if S.alive then notify('Jump test',Dive:jumpReport()) end end)
end})
Dive.rushSection=Dive.tab:CreateSection({Name='Auto Rush | Forward Dive'})
Dive:makeToggle(Dive.rushSection,'Auto Rush GK (optional / may challenge early)','autoRush')
Dive:makeSlider(Dive.rushSection,'Approach distance','rushRange',9,22,1)
Dive:makeSlider(Dive.rushSection,'Forward dive distance','rushDiveRange',4,12,1)
Dive:makeSlider(Dive.rushSection,'Maximum depth from goal','rushMaxDepth',10,22,1)
Dive:makeToggle(Dive.rushSection,'Allow unknown team (proximity only)','rushUnknownTeam')
Dive.rushSection:CreateTextDisplay({Title='Forward challenge',Content='Normal shot saves take priority. Q is the configured default. Possession is estimated from proximity; game acceptance is unverified.'})
Dive.rushSection:CreateButton({Name='Rush status',Callback=function() notify('Auto Rush',Dive:rushReport()) end})
Dive:makeSlider(Dive.controlsSection,'High ball minimum height','jumpMinHeight',1,6,0.5)
Dive:makeSlider(Dive.controlsSection,'High ball maximum height','jumpMaxHeight',6,15,0.5)
Dive:makeSlider(Dive.controlsSection,'Jump before dive (ms)','jumpLead',25,180,5,1000)
Dive:makeToggle(Dive.controlsSection,'Prefer lateral dive along goal line','lateralOnly')
Dive:makeToggle(Dive.controlsSection,'Hold movement keys during directional dive','directionKeyboard')
Dive:makeSlider(Dive.controlsSection,'Direction preparation (ms)','directionLead',25,180,5,1000)
Dive:makeSlider(Dive.controlsSection,'Keep direction after Q (ms)','holdDirection',80,400,10,1000)
Dive:makeSlider(Dive.controlsSection,'Minimum lateral offset','lateralThreshold',0.2,3,0.1)
Dive.directionDisplay=Dive.controlsSection:CreateTextDisplay({Title='V10 movement and dive diagnostics',Content='Waiting'})
Dive.controlsSection:CreateButton({Name='Test goal -side dive',Callback=function()
    Dive:dispatch(os.clock(),true,{forceSide=-1,reason='Manual goal -side test'})
end})
Dive.controlsSection:CreateButton({Name='Test goal +side dive',Callback=function()
    Dive:dispatch(os.clock(),true,{forceSide=1,reason='Manual goal +side test'})
end})
Dive.controlsSection:CreateButton({Name='Run directional calculation tests',Callback=function()
    notify('Direction test',Dive:directionTests())
end})
Dive:makeToggle(Dive.controlsSection,'Allow manual test without calibration','manualWithoutGoal')
Dive:makeSlider(Dive.controlsSection,'Failed input retry (ms)','retryDelay',200,1500,50,1000)
Dive:makeSlider(Dive.controlsSection,'Observation time (ms)','verifyTime',250,1500,50,1000)
Dive.controlsSection:CreateButton({Name='Test configured dive input',Callback=function() dive(os.clock(),true) end})
Dive.controlsSection:CreateButton({Name='Test Q only',Callback=function()
    local old=Dive.cfg.mode; local fallback=Dive.cfg.autoFallback
    Dive.cfg.mode='keyboard'; Dive.cfg.autoFallback=false
    local ok,err=pcall(dive,os.clock(),true); Dive.cfg.mode=old; Dive.cfg.autoFallback=fallback
    if not ok then log('ERROR',err); notify('Q test',err) end
end})
Dive.controlsSection:CreateButton({Name='Test visible touch only',Callback=function()
    local old=Dive.cfg.mode; local fallback=Dive.cfg.autoFallback
    Dive.cfg.mode='touch'; Dive.cfg.autoFallback=false
    Dive:scan(true)
    local ok,err=pcall(dive,os.clock(),true); Dive.cfg.mode=old; Dive.cfg.autoFallback=fallback
    if not ok then log('ERROR',err); notify('Touch test',err) end
end})
Dive.controlsSection:CreateButton({Name='Release dive controls',Callback=function()
    releaseDive(); releasePointer(); releaseMovementKeys(); Dive:clear(); notify('Dive','Local controls released')
end})
Dive:makeToggle(Dive.nearSection,'Use approaching-ball fallback (verified shots only)','nearEnabled')
Dive.nearSection:CreateTextDisplay({Title='Shot confirmation',Content='Goal-bound motion is required before an automatic save. The proximity fallback and forward challenge start OFF.'})
Dive:makeSlider(Dive.nearSection,'Near-ball reach','nearRange',4,30,1)
Dive:makeSlider(Dive.nearSection,'Near-ball lead (ms)','nearTime',80,650,10,1000)
Dive:makeSlider(Dive.nearSection,'Minimum near-ball speed','nearSpeed',2,45,1)
Dive:makeSlider(Dive.nearSection,'Minimum approaching speed','minClosing',1,25,1)
Dive:makeSlider(Dive.nearSection,'Reach tolerance','margin',0,6,0.5)
Dive:makeSlider(Dive.nearSection,'Near-ball max height','maxHeight',3,25,1)
Dive:makeSlider(Dive.nearSection,'Near-ball confidence (%)','nearConfidence',0,90,5,100)
Dive:makeSlider(Dive.nearSection,'Goal crossing max height','goalMaxHeight',3,30,1)
Dive:makeToggle(Dive.nearSection,'Use physical velocity as extra evidence','useRaw')
Dive:makeSlider(Dive.nearSection,'Physical velocity weight (%)','rawBlend',0,100,5,100)
Dive.diagnosticsSection:CreateButton({Name='Inspect input availability',Callback=function() Dive.diagnosticDisplay:Set(Dive:availabilityReport()) end})
Dive.diagnosticsSection:CreateButton({Name='Scan dive control',Callback=function()
    Dive:scan(true); Dive.controlDisplay:Set(Dive:controlReport())
end})
Dive.diagnosticsSection:CreateButton({Name='Refresh decision statistics',Callback=function() Dive.samplesDisplay:Set(Dive:sampleReport()) end})
Dive.diagnosticsSection:CreateButton({Name='Refresh event history',Callback=function() Dive.eventDisplay:Set(Dive:report()) end})
Dive.diagnosticsSection:CreateButton({Name='Show chronological events',Callback=function() Dive.eventDisplay:Set(Dive:historyReport()) end})
Dive:makeToggle(Dive.diagnosticsSection,'Record local dive diagnostics','debug')
Dive:makeSlider(Dive.diagnosticsSection,'Diagnostic samples retained','history',20,200,10)
Dive.diagnosticsSection:CreateButton({Name='Clear dive diagnostics',Callback=function()
    Dive:resetDiagnostics(); Dive.samplesDisplay:Set('Cleared'); Dive.eventDisplay:Set('Cleared')
end})
Dive:makeToggle(Dive.nearSection,'Refine closest approach for curved shots','refineApproach')
Dive:makeSlider(Dive.nearSection,'Approach search horizon (ms)','approachWindow',200,1500,50,1000)
Dive:makeSlider(Dive.nearSection,'Approach resolution','approachSteps',4,32,2)
Dive:makeSlider(Dive.nearSection,'Refinement iterations','approachIterations',2,16,1)
Dive.testSection:CreateButton({Name='Run trajectory tests',Callback=function()
    local ok,message=pcall(Dive.trajectoryTests,Dive)
    if ok then Dive.testDisplay:Set(message); notify('Approach tests',message)
    else Dive.testDisplay:Set(tostring(message)); log('ERROR',message) end
end})
Dive.verificationSection=Dive.tab:CreateSection({Name='V9 action verification'})
Dive.verificationDisplay=Dive.verificationSection:CreateTextDisplay({Title='Input vs observed animation',Content='Waiting for input'})
Dive.verificationHistoryDisplay=Dive.verificationSection:CreateTextDisplay({Title='Input history',Content='Tap Refresh'})
Dive.verificationSection:CreateButton({Name='Refresh verification history',Callback=function() Dive.verificationHistoryDisplay:Set(Dive:verificationHistory()) end})
Dive.verificationSection:CreateButton({Name='Run interception boundary tests',Callback=function()
    local ok,result=pcall(Dive.interceptionTests,Dive); Dive.testDisplay:Set(tostring(result)); if not ok then log('ERROR',result) end
end})
Dive.testSection:CreateButton({Name='Run dive decision tests',Callback=function()
    local success,message=pcall(Dive.testDecisions,Dive)
    if success then Dive.testDisplay:Set(message); notify('Dive decision tests',message)
    else Dive.testDisplay:Set(tostring(message)); log('ERROR',message) end
end})

-- Runtime reconciler: do not act with unknown geometry or after a latched fault.
function MenuState:reconcile(now)
    if not S.alive then return end
    if self.emergency or self.fault or not self.requested then return end
    if cfg.enabled then return end
    if now<S.retryAt or now-self.lastResume<0.8 then return end
    local root=character()
    if not root then self:setPhase('Waiting','No character'); return end
    if readRoleAttribute()==false then self:setPhase('Waiting','Not assigned GK'); return end
    if not S.goal then self:setPhase('Waiting','No calibrated goal'); return end
    local relative=root.Position-S.goal.center
    if math.abs(relative:Dot(S.goal.right))>cfg.width+12 or math.abs(relative:Dot(S.goal.forward))>cfg.maxAutoPositionDepth then
        self:setPhase('Waiting','Outside goal area'); return
    end
    if self:activated('Conditions restored') then S.status='Running: preference restored' end
end
function MenuState:updateDisplays()
    if not self.display then return end
    local current=self:summary()
    if self.lastReport~=current then self.display:Set(current); self.lastReport=current end
    if self.lastHistoryRevision~=self.revision then
        self.events:Set(self:recent()); self.lastHistoryRevision=self.revision
    end
    if self.profileDisplay and self.profileDirty then
        self.profileDisplay:Set(self:profileSummary())
        self.profileHistoryDisplay:Set(self:profileHistoryText())
        self.profileDirty=false
    end
    if self.auditDisplay and os.clock()-self.auditAt>=self.auditInterval then
        self.auditAt=os.clock(); local audit=self:auditReport()
        if self.lastControlSummary~=audit then self.auditDisplay:Set(audit); self.lastControlSummary=audit end
    end
end
function MenuState:runTests()
    -- Independent state-policy tests: no live movement, role selection or input.
    local passed,total=0,0
    local failures={}
    local function check(label,result)
        total=total+1
        if result then passed=passed+1 else failures[#failures+1]=label end
    end
    for _,requested in ipairs({false,true}) do
        for _,explicit in ipairs({false,true}) do
            for _,emergency in ipairs({false,true}) do
                for _,fault in ipairs({false,true}) do
                    local instance=setmetatable({requested=requested,explicit=explicit,emergency=emergency,fault=fault},{__index=self})
                    local expected=not emergency and not fault and (requested or (not explicit and cfg.autoStartGK))
                    check('Automatic activation truth table',instance:allowAutomaticStart()==expected)
                end
            end
        end
    end
    local mock={value=false,sets=0,gets=0}
    function mock:Get() self.gets=self.gets+1; return self.value end
    function mock:Set(value) self.sets=self.sets+1; self.value=value end
    local simulated=setmetatable({controls={},controlKeys={},uiMetrics={},controlChecks=0,controlRepairs=0,controlReadErrors=0,controlWriteErrors=0,syncErrors=0,history={},maxHistory=5,revision=0,dirty=false,lastSync=0},{__index=self})
    local want=true
    simulated:attach('sample',mock,function() return want end)
    simulated:sync(1,true); check('Menu sync sets expected value',mock.value==true)
    simulated:sync(2,true); check('No redundant setter',mock.sets==1)
    want=false; simulated:sync(3,true); check('Manual stop reflected',mock.value==false)
    local invoked=0
    simulated.controls.sample.updating=true
    simulated:callback('sample',true,function() invoked=invoked+1 end)
    check('Programmatic update does not invoke callback',invoked==0)
    simulated.controls.sample.updating=false
    simulated:callback('sample',true,function() invoked=invoked+1 end)
    check('Manual callback accepted',invoked==1)
    simulated:callback('sample','invalid',function() invoked=invoked+1 end)
    check('Invalid callback rejected',invoked==1)
    for i=1,10 do simulated:record('test',i) end
    check('Bounded event history',#simulated.history==5)
    local result=string.format('Menu policy: %d/%d passed',passed,total)
    if #failures>0 then result=result..' | '..table.concat(failures,', ') end
    return result,passed,total
end
MenuState.section=C:CreateSection({Name='Menu State | Persistent preferences'})
MenuState.display=MenuState.section:CreateTextDisplay({Title='Requested vs runtime',Content=MenuState:summary()})
MenuState.events=MenuState.section:CreateTextDisplay({Title='Recent state events',Content='No transitions yet'})
MenuState.tests=MenuState.section:CreateTextDisplay({Title='Menu tests',Content='Tap Run menu tests'})
MenuState.section:CreateButton({Name='Run menu tests',Callback=function()
    local ok,result=pcall(MenuState.runTests,MenuState)
    MenuState.tests:Set(ok and result or tostring(result))
end})
MenuState.section:CreateButton({Name='Refresh menu display',Callback=function()
    MenuState:sync(os.clock(),true); MenuState:updateDisplays()
end})
MenuState.section:CreateButton({Name='Clear fault and request restart',Callback=function()
    MenuState:want(true,'Manual fault reset'); S.consecutive=0; S.retryAt=0
    MotionHealth.retries=0; MotionHealth.windowStart=os.clock(); MotionHealth.lastError=''; X.manualUntil=0
    MenuState:setPhase('Waiting','User requested restart'); MenuState:sync(os.clock(),true)
end})
-- The independent profiles keep a saved set of controls without altering
-- whether the automation has been requested or is permitted to run.
MenuState.profileSection=C:CreateSection({Name='Session profiles | A / B / C'})
MenuState.profileDisplay=MenuState.profileSection:CreateTextDisplay({Title='Saved profiles',Content=MenuState:profileSummary()})
MenuState.profileHistoryDisplay=MenuState.profileSection:CreateTextDisplay({Title='Profile history',Content='No events'})
MenuState.profilePreviewDisplay=MenuState.profileSection:CreateTextDisplay({Title='Profile preview',Content='Select a slot and tap Preview'})
MenuState.profileSection:CreateInput({Name='Profile slot',Placeholder='A / B / C',CurrentValue='A',Callback=function(v)
    local slot=MenuState:slotName(v)
    if slot then MenuState.selectedProfile=slot; MenuState.profileDirty=true
    else MenuState.profileMessage='Use A, B or C'; MenuState.profileDirty=true end
end})
MenuState.profileSection:CreateButton({Name='Save current preferences to slot',Callback=function()
    local ok,message=MenuState:saveProfile(MenuState.selectedProfile)
    MenuState.profileMessage=message; MenuState.profileDirty=true; notify('Profile',message)
end})
MenuState.profileSection:CreateButton({Name='Preview selected profile',Callback=function()
    MenuState.profilePreviewDisplay:Set(MenuState:previewProfile(MenuState.selectedProfile))
end})
MenuState.profileSection:CreateButton({Name='Apply selected profile',Callback=function()
    local ok,message=MenuState:loadProfile(MenuState.selectedProfile)
    MenuState.profileMessage=message; MenuState.profileDirty=true; notify('Profile',message)
end})
MenuState.profileSection:CreateButton({Name='Delete selected profile',Callback=function()
    local ok,message=MenuState:deleteProfile(MenuState.selectedProfile)
    MenuState.profileMessage=message; MenuState.profileDirty=true; notify('Profile',message)
end})
MenuState.profileSection:CreateButton({Name='Restore visual settings defaults',Callback=function()
    local ok,message=MenuState:restoreDefaults('visuals'); MenuState.profileMessage=message; MenuState.profileDirty=true
end})
MenuState.profileSection:CreateButton({Name='Run profile validation tests',Callback=function()
    local ok,message=pcall(MenuState.profileTests,MenuState); MenuState.profilePreviewDisplay:Set(tostring(message))
end})
MenuState.auditSection=C:CreateSection({Name='UI control audit'})
MenuState.auditDisplay=MenuState.auditSection:CreateTextDisplay({Title='Synchronization health',Content='Waiting for first audit'})
MenuState.auditSection:CreateButton({Name='Audit all controls now',Callback=function()
    MenuState:sync(os.clock(),true); MenuState.auditDisplay:Set(MenuState:auditReport())
end})
MenuState.auditSection:CreateButton({Name='Reset audit counters',Callback=function()
    MenuState:resetAudit(); MenuState.auditDisplay:Set(MenuState:auditReport())
end})
do
    local section=A:CreateSection({Name='Stamina | local value diagnostics'})
    local state={enabled=false,lastScan=-math.huge,current=nil,maximum=nil,status='Off',writes=0,errors=0}
    local display=section:CreateTextDisplay({Title='Stamina status',Content='Off | no verified stamina source'})
    local names={stamina=true,currentstamina=true,staminacurrent=true}
    local maxima={maxstamina=true,staminamax=true,maximumstamina=true}
    local function valid(v) return type(v)=='number' and finite(v) and v>0 and v<=100000 end
    local function read(ref)
        if not ref or not ref.obj or not ref.obj.Parent then return nil end
        if ref.attribute then return ref.obj:GetAttribute(ref.attribute) end
        return ref.obj.Value
    end
    local function scan()
        state.current=nil; state.maximum=nil
        local roots={player}; if player.Character then roots[#roots+1]=player.Character end
        local candidates={}
        for _,root in ipairs(roots) do
            candidates[#candidates+1]=root
            local descendants=root:GetDescendants()
            for _,obj in ipairs(descendants) do
                if obj:IsA('Folder') or obj:IsA('Configuration') or obj:IsA('Humanoid') then candidates[#candidates+1]=obj end
            end
        end
        local matches={}
        for _,obj in ipairs(candidates) do
            local current,max
            for key,value in pairs(obj:GetAttributes()) do
                local n=trim(key)
                if names[n] and type(value)=='number' and finite(value) then current={obj=obj,attribute=key} end
                if maxima[n] and valid(value) then max={obj=obj,attribute=key} end
            end
            for _,child in ipairs(obj:GetChildren()) do
                if child:IsA('NumberValue') or child:IsA('IntValue') then
                    local n=trim(child.Name)
                    if names[n] and finite(child.Value) then current={obj=child} end
                    if maxima[n] and valid(child.Value) then max={obj=child} end
                end
            end
            if current and max then matches[#matches+1]={current=current,maximum=max} end
        end
        if #matches==1 then state.current=matches[1].current; state.maximum=matches[1].maximum
        else state.status=#matches>1 and 'Ambiguous stamina sources; no writes' or 'No explicit local stamina/max pair found' end
    end
    section:CreateToggle({Name='Infinity stamina (local value only / experimental)',Flag='E14_staminaLocal',CurrentValue=false,Callback=function(v)
        state.enabled=v==true; state.lastScan=-math.huge; state.status=state.enabled and 'Searching' or 'Off'
    end})
    section:CreateButton({Name='Scan stamina source',Callback=function() state.lastScan=-math.huge; local ok,e=pcall(scan); if not ok then state.status=tostring(e) end end})
    local accum=0
    bind(RunService.Heartbeat,function(dt)
        if not S.alive then return end
        accum=accum+dt; if accum<0.15 then return end; accum=0
        local ok,err=pcall(function()
            local now=os.clock()
            if now-state.lastScan>=2 then state.lastScan=now; scan() end
            local current,maximum=read(state.current),read(state.maximum)
            if type(current)=='number' and finite(current) and valid(maximum) and current>=0 and current<=maximum then
                if state.enabled and not MenuState.emergency and current<maximum then
                    local ref=state.current
                    if ref.attribute then ref.obj:SetAttribute(ref.attribute,maximum) else ref.obj.Value=maximum end
                    state.writes=state.writes+1
                end
                state.status=string.format('%s | %.1f / %.1f | local writes: %d',state.enabled and 'Local refill requested (server unverified)' or 'Monitoring',current,maximum,state.writes)
            elseif not state.enabled then state.status='Off | no verified stamina source' end
            display:Set(state.status)
        end)
        if not ok then state.errors=state.errors+1; state.enabled=false; state.status='Local stamina error: '..tostring(err); pcall(function() display:Set(state.status) end) end
    end)
    bind(player.CharacterRemoving,function() state.current=nil; state.maximum=nil; state.lastScan=-math.huge end)
end
boot.stage = 'Restore menu preferences' 
MenuState:readProfileStore()
MenuState:rebuildControlKeys()
local function cleanup()
    if not S.alive then return end
    S.alive=false; cfg.enabled=false; Dive:clear(); stopMove(); releaseDive(); releasePointer(); destroyESP(); clearExtraVisuals()
    pcall(function() RunService:UnbindFromRenderStep(MOVE_BIND) end)
    for _,connection in ipairs(S.connections) do pcall(function() connection:Disconnect() end) end
    S.connections={}; S.candidates={}; S.history={}
    if env[KEY]==cleanup then env[KEY]=nil end
end
env[KEY]=cleanup
boot.cleanup=cleanup
boot.stage='Connect runtime'
if type(UI.OnCleanup)=='function' then UI:OnCleanup(cleanup) end
bind(Workspace.DescendantAdded,function(p) if S.alive then consider(p) end end)
bind(Workspace.DescendantRemoving,function(p) S.candidates[p]=nil; if p==S.ball then resetTracking() end end)
bind(player.CharacterRemoving,function()
    S.resumePending=MenuState.requested; MenuState:suspend('Character changed'); S.goal=nil; resetTracking(); stopMove(); releaseDive(); releasePointer(); clearExtraVisuals(); syncToggle()
    X.autoGoalPending=cfg.autoPosition; X.goalStatus='Waiting for new character'; X.trajectory={}; X.activeShot=nil; X.lastRoot=nil; X.stuckSince=nil; clearPredictor(); P.direction:reset(nil); D.button=nil; D.lastScan=0; Dive:clear()
    S.status='Character changed'
end)
bind(player.CharacterAdded,function()
    X.manualControl.active=false; X.manualControl.touches={}; X.manualUntil=0
    X.lastCharacterAt=os.clock(); X.autoGoalPending=cfg.autoPosition; X.lastGoalRefresh=0; X.roleAttempts=0
    MenuState.keyboardFailed=false; MenuState.motionProbe=nil; MenuState.motionRoute='New character'; S.status='New character; checking goal'; if S.resumePending and not cfg.autoPosition then notify('Respawn','Recalibrate the goal. Your menu preference is preserved.') end; S.resumePending=false
end)
-- Resolve native controls asynchronously; a missing PlayerModule must not block startup.
task.spawn(function()
    local ok,controls=pcall(function()
        local scripts=player:WaitForChild('PlayerScripts',5)
        local module=scripts and scripts:WaitForChild('PlayerModule',5)
        if not module then return nil end
        return require(module):GetControls()
    end)
    if S.alive and ok then X.manualControl.controls=controls end
end)
bind(UIS.InputBegan,function(input,processed)
    if input.UserInputType~=Enum.UserInputType.Touch then return end
    local pg=player:FindFirstChildOfClass('PlayerGui')
    if not pg then return end
    local ok,objects=pcall(function() return pg:GetGuiObjectsAtPosition(input.Position.X,input.Position.Y) end)
    if ok then
        for _,obj in ipairs(objects) do
            if obj:FindFirstAncestor('TouchGui') then
                local cursor=obj
                while cursor and cursor~=pg do
                    local n=cursor.Name:lower()
                    if n:find('thumbstick',1,true) or n:find('joystick',1,true) then
                        X.manualControl.touches[input]=true
                        return
                    end
                    cursor=cursor.Parent
                end
            end
        end
    end
end)
bind(UIS.InputEnded,function(input)
    X.manualControl.touches[input]=nil
end)
bind(UIS.WindowFocusReleased,function() X.manualControl.touches={} end)
-- Idle reminder only: no fabricated activity or guarantee against a game-specific timeout.
bind(player.Idled,function(seconds)
    local now=os.clock()
    if now-X.manualControl.lastIdleNotice<60 then return end
    X.manualControl.lastIdleNotice=now
    notify('Inactivity warning','Move or interact manually if you are still playing. Automatic movement may not count.')
end)
boot.stage='Index ball candidates'
local indexed,indexError=pcall(rebuild)
if not indexed then log('ERROR',indexError); S.status='Initial scan failed; rescan in Calibration' end
boot.stage='Start runtime'
local elapsed,reportElapsed,scanElapsed,extraElapsed=0,0,0,0
RunService:BindToRenderStep(MOVE_BIND,Enum.RenderPriority.Character.Value+1,function(dt)
    local ok,err=pcall(movementFrame,dt)
    if not ok then
        local recovered,recoveryError=pcall(MotionHealth.failure,MotionHealth,err,os.clock())
        if not recovered then MenuState:suspend('Movement recovery error',true); warn('[Script Hub] '..tostring(recoveryError)) end
    end
end)
bind(RunService.Heartbeat,function(dt)
    if not S.alive then return end
    if Dive.active then local ok,err=pcall(Dive.observe,Dive,os.clock()); if not ok then Dive:finishObservation('Observation error'); Dive.effect='Observation error'; log('ERROR',err) end end
    if dt>0 then S.fps=S.fps==0 and 1/dt or S.fps*0.9+(1/dt)*0.1 end
    elapsed=elapsed+dt; reportElapsed=reportElapsed+dt; scanElapsed=scanElapsed+dt; extraElapsed=extraElapsed+dt
    if extraElapsed>=0.25 then
        extraElapsed=0; local now=os.clock()
        if not X.manualControl.active and now>=X.manualUntil then local a,b=pcall(roleTick,now,false); if not a then X.roleStatus='Role scanner error'; log('ERROR',b); X.roleScanAt=now end end
        local verified,validationError=pcall(validateGoal,now); if not verified then log('ERROR',validationError) end
        local c,d=pcall(autoGoalTick,now); if not c then X.goalStatus='Goal scanner error'; log('ERROR',d); X.lastGoalRefresh=now end
        local m,n=pcall(MenuState.reconcile,MenuState,now); if not m then log('ERROR',n) end
    end
    if cfg.ballHitbox or cfg.goalVisual or cfg.reachVisual or cfg.pathVisual or next(X.visuals) then
        local a,b=pcall(updateExtraVisuals,os.clock()); if not a then X.frameErrors=X.frameErrors+1; clearExtraVisuals(); log('ERROR',b) end
    end
    if (cfg.enabled or cfg.ballESP or cfg.ballHitbox) and scanElapsed>=8 then scanElapsed=0; pcall(rebuild) end
    if cfg.enabled and elapsed>=cfg.interval then
        elapsed=0; local now=os.clock(); S.ticks=S.ticks+1
        local good,err=pcall(tick,now)
        if good then
            if now>=S.retryAt then S.consecutive=0 end
        else
            S.errors=S.errors+1; S.consecutive=S.consecutive+1; log('ERROR',err); stopMove(); releaseDive(); resetTracking()
            if cfg.autoRecover and S.consecutive<cfg.maxErrors then
                S.recoveries=S.recoveries+1; S.retryAt=now+math.min(4,0.25*2^S.consecutive); S.status='Recovering from error'
            else MenuState:suspend('Repeated runtime errors',true); S.status='Paused after repeated errors'; notify('GK paused','Open Diagnostics to inspect the error log.') end
        end
    elseif not cfg.enabled then
        elapsed=0
        Dive.audit.lastGate='Engine paused: '..tostring(MenuState.reason)
        Dive.cycle:set('Waiting',tostring(MenuState.reason),os.clock())
    end
    if reportElapsed>=0.35 then
        reportElapsed=0
        pcall(function()
            MenuState:sync(os.clock(),false)
            MenuState:updateDisplays()
            if Dive.cycle.display then pcall(function() Dive.cycle.display:Set(Dive.cycle:report(os.clock())) end) end
            if X.manualControl.display then pcall(function() X.manualControl.display:Set(X.manualControl:summary(os.clock())) end) end
            local ok,motion=pcall(MotionHealth.report,MotionHealth,os.clock())
            if ok then pcall(function() motionDisplay:Set(motion) end) end
            local root=character()
            if (cfg.ballESP or cfg.ballHitbox) and root then
                local ball=S.ball
                if not cfg.enabled then ball=chooseBall(os.clock(),root.Position) end
                updateESP(ball,root)
            else destroyESP() end
            -- All registered switches are synchronized from preferences above.
            Dive.verificationDisplay:Set(Dive:verificationReport()); Dive.directionDisplay:Set(Dive:directionReport()); Dive.live:Set(Dive:summary()); P.direction.display:Set(P.direction:summary()); P.direction.statsDisplay:Set(P.direction:stats())
            status:Set(S.status)
            liveRoles:Set(X.roleStatus); liveGoals:Set(X.goalStatus); extraDisplay:Set(predictionSummary()); modelDisplay:Set(predictionDetails()); traceDisplay:Set(traceSummary()); ballRecognitionDisplay:Set(ballRecognitionSummary()); goalRecognitionDisplay:Set(goalRecognitionSummary()); sessionDisplay:Set(sessionSummary())
            local count=0; for _ in pairs(S.candidates) do count=count+1 end
            local hit=S.prediction
            telemetry:Set(string.format('FPS: %.0f | Ball speed: %.1f\nCandidates: %d | Confidence: %.0f%%\nShots predicted: %d | Dive inputs: %d\nErrors: %d | Recoveries: %d\nETA: %s\nBall: %s',S.fps,S.speed,count,S.confidence*100,S.shots,S.dives,S.errors,S.recoveries,hit and string.format('%.2f s',hit.time) or '--',S.selection~='' and S.selection or '--'))
            logDisplay:Set(table.concat(S.log,'\n',math.max(1,#S.log-5)))
        end)
    end
end)
log('INFO','Engine V15 initialized: high-ball jump planning and goalkeeper recovery')
boot.stage='Ready'
boot.ready=true
notify('Script Hub','Lateral save | Manual control: 2s | Build LATERAL-SAVE-01')

end
local function reportError(err)
    local msg='[Script Hub] '..tostring(boot.stage)..': '..tostring(err)
    if debug and type(debug.traceback)=='function' then
        local ok, trace=pcall(debug.traceback,msg,2)
        if ok then return trace end
    end
    return msg
end
local ok, err=xpcall(start,reportError)
if not ok then
    if boot.cleanup then pcall(boot.cleanup) end
    warn(err)
    pcall(function()
        game:GetService('StarterGui'):SetCore('SendNotification',{
            Title='Script Hub: startup error',Text=tostring(boot.stage)..' - '..tostring(err):sub(1,180),Duration=10
        })
    end)
elseif boot.ready then
    print('[Script Hub] Startup completed')
end
