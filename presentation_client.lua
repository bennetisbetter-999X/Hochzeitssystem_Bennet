-- Registry wedding: display-case camera, original procedural 3D ring meshes,
-- and local presentation of server-replicated equipped rings. No streamed asset
-- or clothing slot is needed, and no existing accessories are overwritten.
local P = 'registry_wedding:'
local EQUIPPED = P .. 'ring'
local valid = {silber=true,gold=true,rose=true}
local male, female = joaat('mp_m_freemode_01'),joaat('mp_f_freemode_01')
local radiusByPed = {[male]=0.0175,[female]=0.0160}
local fingerBase,fingerJoint,fingerTip=0x67F5,0x1029,0x102A

-- Transform decoded from gigz_plac_jewel_milo_.ymap and gigz_int_jewel.ytyp:
-- selects the middle showroom display by local MLO coordinates, not the NPC.
local mapOrigin = vector3(-375.10355,6051.20947,30.67377)
local mapYaw = 2.0 * math.atan(0.38195,0.92418)
local function mapPoint(x,y,z)
    local c,s=math.cos(mapYaw),math.sin(mapYaw)
    return mapOrigin + vector3(x*c-y*s,x*s+y*c,z)
end
local center = mapPoint(-6.48,0.139,1.10)
local cameraPos = mapPoint(-6.14,0.98,1.58)
local counter = vector3(-383.32,6046.728,31.509)
local shopPos = vector3(Wedding.Shop.x,Wedding.Shop.y,Wedding.Shop.z)
local chapelPos = vector3(Wedding.Chapel.x,Wedding.Chapel.y,Wedding.Chapel.z)
local Z = vector3(0,0,1)
local X = vector3(1,0,0)
local Y = vector3(0,1,0)
local function cross(a,b)
    return vector3(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x)
end
local function unit(v)
    local n = #v
    if n < 0.00001 then return end
    return v / n
end
local function dot(a,b) return a.x*b.x+a.y*b.y+a.z*b.z end

-- Ring profiles are independent meshes. Ordered counterclockwise in radial /
-- axial space: the cross product of each winding points out of the model.
-- {radius ratio, axial offset ratio, luminosity accent for the next strip}.
local profiles = {
    silber = {base={173,194,208},wearAccent={35,27,22},section={
        {0.80,-0.23,1.12},{0.92,-0.30,1.24},{1.00,-0.21,0.83},
        {0.98,0.21,1.26},{0.91,0.30,1.04},{0.80,0.23,0.88}
    }},
    gold = {base={216,171,100},wearAccent={32,12,-52},section={
        {0.78,-0.29,1.17},{0.90,-0.38,1.22},{0.98,-0.27,1.09},
        {1.03,0.0,1.04},{0.98,0.27,1.22},{0.90,0.38,1.12},{0.78,0.29,0.9}
    }},
    rose = {base={220,159,146},wearAccent={28,-34,24},section={
        {0.80,-0.22,1.06},{0.97,-0.32,1.28},{1.02,-0.16,0.95},
        {0.93,-0.055,0.73},{0.93,0.055,0.95},{1.02,0.16,1.29},
        {0.97,0.32,1.08},{0.80,0.22,0.89}
    }}
}
-- Use the same swatch as the shop, then emphasize each metal's tint on a tiny
-- worn band. Keep the saved ring id as the sole palette selector.
for _, ring in ipairs(Wedding.Rings or {}) do
    local variant = profiles[ring.id]
    local swatch = type(ring.color)=='string' and ring.color:match('^#(%x%x%x%x%x%x)$')
    if variant and swatch then
        variant.base = {tonumber(swatch:sub(1,2),16),tonumber(swatch:sub(3,4),16),tonumber(swatch:sub(5,6),16)}
    end
end
for _, variant in pairs(profiles) do
    local worn,base,accent={},variant.base,variant.wearAccent
    for i=1,3 do worn[i]=math.max(0,math.min(250,base[i]+accent[i])) end
    variant.worn=worn
    variant.highlightCap=250.0/math.max(1,worn[1],worn[2],worn[3])
end
-- A thicker, slightly raised band keeps the metal above the actual hand mesh.
local wornProfile = {{0.77,-0.31,0.75},{1.00,-0.35,1.23},{1.06,-0.24,1.12},
    {1.06,0.24,1.16},{1.00,0.35,1.35},{0.77,0.31,0.82}}
local function circle(n)
    local points={}
    for i=1,n do
        local t=2.0*math.pi*(i-1)/n
        points[i]={math.cos(t),math.sin(t)}
    end
    return points
end
local displayCircle, wornCircle = circle(36), circle(12)
local light = unit(vector3(-0.25,0.5,0.8))
local function drawTriangle(a,b,c,r,g,blue)
    DrawPoly(a.x,a.y,a.z,b.x,b.y,b.z,c.x,c.y,c.z,r,g,blue,255)
end
local function drawRing(id,position,axis,u,v,scale,highDetail)
    local variant = profiles[id]
    local section = highDetail and variant.section or wornProfile
    local points = highDetail and displayCircle or wornCircle
    local base = highDetail and variant.base or variant.worn
    local radialNow = u*points[1][1]+v*points[1][2]
    -- For each angular slice, draw the convex / beveled band strips. A single
    -- angular light factor and precomputed circle avoid native calls or trig
    -- per vertex; near rings use a 6-strip, 12-slice LOD.
    for i=1,#points do
        local a = points[(i % #points)+1]
        local radialNext = u*a[1]+v*a[2]
        local angular=dot(radialNow,light)
        local brightness=0.80 + 0.32*math.max(0,angular) + 0.16*math.max(0,-angular)
        for j=1,#section do
            local s,t=section[j],section[(j % #section)+1]
            local startPos=position+axis*(s[2]*scale)
            local stopPos=position+axis*(t[2]*scale)
            local a1=startPos+radialNow*(s[1]*scale)
            local a2=startPos+radialNext*(s[1]*scale)
            local b1=stopPos+radialNow*(t[1]*scale)
            local b2=stopPos+radialNext*(t[1]*scale)
            local power=brightness*s[3]
            -- Apply one cap to all three channels so a small bright highlight
            -- does not bleach a gold/pink silhouette into generic white.
            if not highDetail then power=math.min(power,variant.highlightCap) end
            local r,g,b= math.min(255,math.floor(base[1]*power)),math.min(255,math.floor(base[2]*power)),math.min(255,math.floor(base[3]*power))
            drawTriangle(a1,a2,b2,r,g,b)
            drawTriangle(a1,b2,b1,r,g,b)
        end
        radialNow=radialNext
    end
end

WeddingPresentation = {}
local preview, exchange, stopped
function WeddingPresentation.close(cancelled)
    local old=preview
    preview=nil
    if not old then return end
    -- Do not switch off a camera that a different resource has taken over.
    if DoesCamExist(old.camera) then
        local rendered=GetRenderingCam()
        if rendered==old.camera or (rendered==0 and not IsGameplayCamRendering()) then
            RenderScriptCams(false,not stopped,320,true,true)
        end
        DestroyCam(old.camera,false)
    end
    if cancelled and not stopped then SendNUIMessage({previewEnded=true}) end
end
function WeddingPresentation.preview(ringId)
    if not valid[ringId] or stopped then return false end
    local ped=PlayerPedId()
    local pos=GetEntityCoords(ped)
    if #(pos-shopPos) > (Wedding.UseDistance or 3.2)+0.35
        or #(shopPos-counter)>1.9 or IsEntityDead(ped) or IsPedInAnyVehicle(ped,false)
        or IsPauseMenuActive() or GetInteriorFromEntity(ped)==0 then
        WeddingPresentation.close(true)
        return false
    end
    if preview and DoesCamExist(preview.camera) then
        preview.ring=ringId
        return true
    end
    if not IsGameplayCamRendering() then return false end
    local cam=CreateCam('DEFAULT_SCRIPTED_CAMERA',true)
    if cam==0 then return false end
    local now=GetGameTimer()
    preview={camera=cam,ring=ringId,ped=ped,start=pos,since=now}
    SetCamCoord(cam,cameraPos.x,cameraPos.y,cameraPos.z)
    PointCamAtCoord(cam,center.x,center.y,center.z)
    SetCamFov(cam,35.0)
    RenderScriptCams(true,true,480,true,true)
    return true
end
local function tickPreview(now)
    local active=preview
    if not active then return end
    local ped=PlayerPedId()
    if not DoesCamExist(active.camera) or ped~=active.ped or IsEntityDead(ped) or IsPedInAnyVehicle(ped,false)
        or IsPauseMenuActive() or not IsNuiFocused() or #(GetEntityCoords(ped)-active.start)>0.90
        or GetInteriorFromEntity(ped)==0 or (now-active.since>700 and GetRenderingCam()~=active.camera) then
        WeddingPresentation.close(true)
        return
    end
    -- Lean the display ring towards the lens and turn it slowly. Unlike an
    -- overlay this mesh is in world space and naturally clips against geometry.
    local t=(now-active.since)*0.00105
    local axis=unit(vector3(math.cos(t)*0.74,math.sin(t)*0.74,0.67))
    local u=unit(cross(Z,axis))
    local v=cross(axis,u)
    drawRing(active.ring,center,axis,u,v,0.113,true)
end

local function drawWorn(entry)
    local ped=entry.ped
    if not DoesEntityExist(ped) or IsEntityDead(ped) or not IsEntityVisible(ped) then return end
    -- SKEL_L_Finger30 is the base of the left ring finger, Finger31 the
    -- first joint. Using both positions follows curl and ped model changes.
    local origin=GetPedBoneCoords(ped,fingerBase,0.0,0.0,0.0)
    local joint=GetPedBoneCoords(ped,fingerJoint,0.0,0.0,0.0)
    local delta=joint-origin
    local length=#delta
    if length<0.009 or length>0.080 then return end
    local axis=delta/length
    local u=unit(cross(math.abs(axis.z)>0.88 and X or Z,axis))
    if not u then return end
    -- Prefer the first phalanx. Reconstruct the camera-independent ring axis from
    -- the live joint positions, and scale slightly with longer custom skeletons.
    local radius=math.max(entry.radius,math.min(0.020,length*0.43))
    drawRing(entry.ring,origin+delta*0.62,axis,u,cross(axis,u),radius,false)
end
local nearby={}
local function getNearbyRings(myPed,myPos)
    local list={}
    local function consider(ped,ring,distance)
        if not valid[ring] or ped==0 or not DoesEntityExist(ped) or distance>5.0 then return end
        local radius=radiusByPed[GetEntityModel(ped)]
        if not radius then
            -- Support custom humanoid peds only if their ring finger actually
            -- has a complete GTA bone chain. Never draw at a missing-bone origin.
            if GetPedBoneIndex(ped,fingerBase)<0 or GetPedBoneIndex(ped,fingerJoint)<0
                or GetPedBoneIndex(ped,fingerTip)<0 then return end
            radius=0.0165
        end
        list[#list+1]={ped=ped,radius=radius,ring=ring,distance=distance}
    end
    local me=PlayerId()
    local mine=LocalPlayer and LocalPlayer.state or Player(GetPlayerServerId(me)).state
    consider(myPed,mine and mine[EQUIPPED],0.0)
    for _, player in ipairs(GetActivePlayers()) do
        if player~=me then
            local ped=GetPlayerPed(player)
            if ped~=myPed and ped~=0 and DoesEntityExist(ped) then
                local distance=#(GetEntityCoords(ped)-myPos)
                if distance<=5.0 then
                    local state=Player(GetPlayerServerId(player)).state
                    consider(ped,state and state[EQUIPPED],distance)
                end
            end
        end
    end
    table.sort(list,function(a,b) return a.distance<b.distance end)
    -- Limit draw calls in a crowd without removing the rings from state.
    for i=#list,4,-1 do list[i]=nil end
    return list
end

-- Two handoffs using the paired give/take GTA clips, one in each direction.
-- No teleport or freeze: if either player moves out of range, is in a car or
-- is hurt, stop the animation cleanly; marriage/fees remain server-owned.
local animDict='mp_common'
local give,take='givetake1_a','givetake1_b'
local requested=false
local function prepAnimation()
    if requested or not DoesAnimDictExist(animDict) then return end
    requested=true
    RequestAnimDict(animDict)
end
local function cancelExchange()
    local active=exchange
    exchange=nil
    if active and active.clip and DoesEntityExist(active.ped) then
        StopAnimTask(active.ped,animDict,active.clip,2.0)
    end
end
RegisterNetEvent(P..'ringExchange',function(data)
    if source~=65535 or stopped or type(data)~='table'
        or type(data.partner)~='number' or not valid[data.ring] then return end
    local id = data.partner
    local player = GetPlayerFromServerId(id)
    local ped = PlayerPedId()
    if player==-1 or player==PlayerId() or IsEntityDead(ped) or IsPedInAnyVehicle(ped,false) then return end
    local partner = GetPlayerPed(player)
    if not DoesEntityExist(partner) or #(GetEntityCoords(ped)-GetEntityCoords(partner))>2.65
        or (data.mode~='doj' and #(GetEntityCoords(ped)-chapelPos) > (Wedding.CeremonyRadius or 12.0)) then return end
    cancelExchange()
    prepAnimation()
    exchange={ped=ped,partner=partner,partnerId=id,begin=GetGameTimer()+390,
        gives=GetPlayerServerId(PlayerId())<id,phase=0}
    TaskTurnPedToFaceEntity(ped,partner,350)
end)
local function tickExchange(now,ped)
    local a=exchange
    if not a then return end
    if now>a.begin+5600 or ped~=a.ped or IsEntityDead(ped) or not DoesEntityExist(a.partner)
        or IsEntityDead(a.partner) or IsPauseMenuActive() or IsPedInAnyVehicle(ped,false)
        or #(GetEntityCoords(ped)-GetEntityCoords(a.partner))>2.8 then
        cancelExchange()
        return
    end
    local elapsed=now-a.begin
    if elapsed<0 or not HasAnimDictLoaded(animDict) then return end
    local phase = elapsed>=2520 and 2 or 1
    if phase==a.phase then return end
    if a.clip then StopAnimTask(a.ped,animDict,a.clip,2.0) end
    local clip = ((phase==1 and a.gives) or (phase==2 and not a.gives)) and give or take
    a.phase,a.clip=phase,clip
    TaskPlayAnim(ped,animDict,clip,6.0,-6.0,2200,48,1.0,false,false,false)
end

CreateThread(function()
    local nextSweep=0
    while not stopped do
        local now=GetGameTimer()
        local ped=PlayerPedId()
        if now>=nextSweep then
            local pos=GetEntityCoords(ped)
            nearby=getNearbyRings(ped,pos)
            if #(pos-chapelPos)<25 and not requested then prepAnimation() end
            nextSweep=now+(#nearby>0 and 210 or 480)
        end
        tickPreview(now)
        tickExchange(now,ped)
        for i=1,#nearby do drawWorn(nearby[i]) end
        Wait((preview or exchange or #nearby>0) and 0 or 150)
    end
end)
AddEventHandler('onClientResourceStop',function(resource)
    if resource~=GetCurrentResourceName() then return end
    stopped=true
    WeddingPresentation.close()
    cancelExchange()
    if requested then RemoveAnimDict(animDict) end
end)

