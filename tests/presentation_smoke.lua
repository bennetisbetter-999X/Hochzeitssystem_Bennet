-- Presentation tests use Lua 5.4 with mocked Cfx APIs; FiveM visual fit is manual QA.
local V={}
function V.__add(a,b) return vector3(a.x+b.x,a.y+b.y,a.z+b.z) end
function V.__sub(a,b) return vector3(a.x-b.x,a.y-b.y,a.z-b.z) end
function V.__mul(a,s) return vector3(a.x*s,a.y*s,a.z*s) end
function V.__div(a,s) return vector3(a.x/s,a.y/s,a.z/s) end
function V.__len(a) return math.sqrt(a.x*a.x+a.y*a.y+a.z*a.z) end
function vector3(x,y,z) return setmetatable({x=x,y=y,z=z},V) end
dofile('config.lua')
local shop=vector3(Wedding.Shop.x,Wedding.Shop.y,Wedding.Shop.z)
local chapel=vector3(Wedding.Chapel.x,Wedding.Chapel.y,Wedding.Chapel.z)
function joaat(name) return name end
local now,pedpos,partnerPos=0,shop,shop+vector3(1,0,0)
local indoor,alive,focus,paused=true,true,true,false
local camera,rendering=0,0
local clean,marks,draws=0,0,{}
local ownedRoutine,handlers,events,played=nil,{},{},{}
local playerState={[10]={},[12]={}}
LocalPlayer={state=playerState[10]}
local partnerModel='mp_f_freemode_01'
local hasFingerBones=true
function GetPedBoneIndex() return hasFingerBones and 1 or -1 end
function Player(id) return {state=playerState[id]} end
function PlayerId() return 0 end
function PlayerPedId() return 22 end
function GetActivePlayers() return {0,2} end
function GetPlayerPed(p) return p==0 and 22 or 44 end
function GetPlayerServerId(p) return p==0 and 10 or 12 end
function GetPlayerFromServerId(p) return p==10 and 0 or p==12 and 2 or -1 end
function GetEntityCoords(e) return e==22 and pedpos or partnerPos end
function GetEntityModel(e) return e==22 and 'mp_m_freemode_01' or partnerModel end
function GetInteriorFromEntity() return indoor and 123 or 0 end
function DoesEntityExist() return true end
function IsEntityDead() return not alive end
function IsEntityVisible() return true end
function IsPedInAnyVehicle() return false end
function IsPauseMenuActive() return paused end
function IsNuiFocused() return focus end
function IsGameplayCamRendering() return rendering==0 end
function DoesCamExist(cam) return cam==camera and cam~=0 end
function GetRenderingCam() return rendering end
function CreateCam() camera=11;return camera end
function SetCamCoord(_,x,y,z) assert(x > -382 and x < -379 and y > 6046 and y < 6049 and z>31.8) end
function PointCamAtCoord(_,x,y,z) assert(x > -381 and x < -379 and y > 6045 and y < 6048 and z>31.7) end
function SetCamFov() end
function RenderScriptCams(enable) rendering=enable and camera or 0 end
function DestroyCam(cam) assert(cam==11);camera=0;clean=clean+1 end
function GetGameTimer() return now end
function DrawPoly(x1,y1,z1,x2,y2,z2,x3,y3,z3,r,g,b,alpha)
    assert(r>=0 and r<=255 and g>=0 and g<=255 and b>=0 and b<=255 and alpha==255)
    local ax,ay,az=x2-x1,y2-y1,z2-z1
    local bx,by,bz=x3-x1,y3-y1,z3-z1
    local nx,ny,nz=ay*bz-az*by,az*bx-ax*bz,ax*by-ay*bx
    assert(nx*nx+ny*ny+nz*nz>0)
    draws[#draws+1]={r,g,b,bounds={x1,y1,z1,x2,y2,z2,x3,y3,z3}}
end
function SendNUIMessage(data) if data.previewEnded then marks=marks+1 end end
function CreateThread(task) ownedRoutine=coroutine.create(task) end
function Wait() coroutine.yield() end
function AddEventHandler(event,fn) handlers[event]=fn end
function RegisterNetEvent(event,fn) events[event]=fn end
function GetCurrentResourceName() return 'registry_wedding' end
function DoesAnimDictExist(dict) return dict=='mp_common' end
function RequestAnimDict() end
function RemoveAnimDict() end
function HasAnimDictLoaded() return true end
function TaskTurnPedToFaceEntity() end
function TaskPlayAnim(ped,dict,clip) assert(dict=='mp_common'); played[#played+1]=clip end
function StopAnimTask() end
function GetPedBoneCoords(ped,id)
    local start=GetEntityCoords(ped)+vector3(0,0,1.0)
    return id==0x67F5 and start or start + vector3(0.034,0,0)
end
local function step(ms)
    now=now+ms
    draws={}
    local ok,err=coroutine.resume(ownedRoutine)
    assert(ok,err)
end
dofile('presentation_client.lua')
assert(not WeddingPresentation.preview('unsupported'))
assert(WeddingPresentation.preview('silber'))
step(10)
assert(#draws==432 and rendering==11)
assert(WeddingPresentation.preview('gold'))
step(100)
assert(#draws==504 and draws[1][1]>draws[1][3])
assert(WeddingPresentation.preview('rose'))
step(100)
assert(#draws==576 and draws[1][1]>draws[1][2])
focus=false
step(20)
assert(rendering==0 and #draws==0 and clean==1 and marks==1)
focus=true
assert(WeddingPresentation.preview('gold'))
pedpos=shop+vector3(1.0,0,0)
step(20)
assert(rendering==0 and clean==2 and marks==2)
pedpos=shop
indoor=false
assert(not WeddingPresentation.preview('rose'))
indoor=true
assert(WeddingPresentation.preview('rose'))
rendering=345
step(770)
assert(rendering==345 and clean==3 and marks==3)
rendering=0

-- Exercise the exact server-restored ring identifier consumed by local and
-- remote models, checking every actual rendered face, not the UI swatches.
local stateKey='registry_wedding:ring'
local checks={
    silber=function(r,g,b) return b>g and g>r and r/b>.86 end,
    gold=function(r,g,b) return r>g and g>b and b/g<.33 end,
    rose=function(r,g,b) return r>b and b>g and b/g>1.28 end
}
for _,id in ipairs({'silber','gold','rose'}) do
    LocalPlayer.state[stateKey]=id
    step(500)
    assert(#draws==144, 'expected worn mesh for '..id)
    for _,rgb in ipairs(draws) do
        assert(checks[id](rgb[1],rgb[2],rgb[3]), 'wrong worn tint for '..id)
    end
end
playerState[10][stateKey]='removed'
step(500)
assert(#draws==0, 'unknown/obsolete identifiers have no fallback color')
playerState[10]['registry_wedding:ring']='gold'
playerState[12]['registry_wedding:ring']='rose'
step(500)
assert(#draws==288) -- male and female freemode models
local rad=0
for _,d in ipairs(draws) do for i=2,8,3 do rad=math.max(rad,math.abs(d.bounds[i]-shop.y)) end end
assert(rad>=0.017 and rad<0.022) -- larger than the old maximum 0.0118 m radius
playerState[12]['registry_wedding:ring']=false
step(500)
assert(#draws==144)
partnerModel='custom_human';playerState[12]['registry_wedding:ring']='rose'
step(500);assert(#draws==288)
hasFingerBones=false
step(500);assert(#draws==144)
playerState[12]['registry_wedding:ring']=nil
playerState[10]['registry_wedding:ring']=nil
step(500)
assert(#draws==0)

local start=events['registry_wedding:ringExchange']
pedpos,partnerPos=chapel,chapel+vector3(1,0,0)
source=1
start{partner=12,ring='silber'}
step(390)
assert(#played==0) -- local injection ignored
source=65535
start{partner=12,ring='silber'}
step(390)
assert(played[1]=='givetake1_a')
step(2520)
assert(played[2]=='givetake1_b')
step(3100)
assert(#played==2)
pedpos,partnerPos=shop,shop+vector3(1,0,0)
start{partner=12,ring='silber',mode='church'}
step(390)
assert(#played==2) -- church venue check remains in force
start{partner=12,ring='silber',mode='doj'}
step(390)
assert(played[3]=='givetake1_a') -- judicial ceremony away from the chapel
partnerPos=shop+vector3(4,0,0)
step(2520)
assert(#played==3) -- DOJ still enforces a nearby partner
handlers.onClientResourceStop('registry_wedding')
print('presentation smoke: 3 meshes, preview/cancellation, three worn pigments, equip and both exchanges OK')

