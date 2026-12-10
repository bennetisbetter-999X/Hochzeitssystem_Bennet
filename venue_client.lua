local points = {
    { data=Wedding.Shop, route='shop', key='Eheringe ansehen', command='juwelier', sprite=617, color=47 },
    { data=Wedding.Chapel, route='chapelMenu', key='Mit dem Standesamt sprechen', command='trauungsort', sprite=280, color=27 }
}
local props={
    {model='prop_table_03',x=0.0,y=-2.2},
    {model='prop_pot_plant_01a',x=-1.6,y=-2.3},{model='prop_pot_plant_01a',x=1.6,y=-2.3},
    {model='prop_chair_01a',x=-1.45,y=2.2,h=180.0},{model='prop_chair_01a',x=1.45,y=2.2,h=180.0},
    {model='prop_chair_01a',x=-1.45,y=3.45,h=180.0},{model='prop_chair_01a',x=1.45,y=3.45,h=180.0}
}
local running=true
local function model(name)
    local hash=joaat(name)
    if not IsModelInCdimage(hash) or not IsModelValid(hash) then return end
    RequestModel(hash)
    local expiry=GetGameTimer()+950
    while running and not HasModelLoaded(hash) and GetGameTimer()<expiry do Wait(25) end
    if running and HasModelLoaded(hash) then return hash end
    SetModelAsNoLongerNeeded(hash)
end
local function clean(point)
    for _, entity in ipairs(point.entities) do
        if DoesEntityExist(entity) then DeleteEntity(entity) end
    end
    point.entities={}
end
local function scene(point)
    local place=point.data
    local hash=model(place.npc)
    if hash then
        local npc=CreatePed(4,hash,place.x,place.y,place.z,place.heading,false,false)
        SetModelAsNoLongerNeeded(hash)
        if npc~=0 then
            SetEntityAsMissionEntity(npc,true,true)
            SetBlockingOfNonTemporaryEvents(npc,true)
            SetEntityInvincible(npc,true)
            SetEntityCoordsNoOffset(npc,place.x,place.y,place.z,false,false,false)
            FreezeEntityPosition(npc,true)
            point.entities[#point.entities+1]=npc
        end
    end
    if point.route~='visit' or place.props==false then return end
    local rot=math.rad(place.heading)
    for _, prop in ipairs(props) do
        hash=model(prop.model)
        if hash then
            local x=place.x+prop.x*math.cos(rot)-prop.y*math.sin(rot)
            local y=place.y+prop.x*math.sin(rot)+prop.y*math.cos(rot)
            local object=CreateObjectNoOffset(hash,x,y,place.z,false,false,false)
            SetModelAsNoLongerNeeded(hash)
            if object~=0 then
                SetEntityAsMissionEntity(object,true,true)
                SetEntityHeading(object,place.heading+(prop.h or 0))
                PlaceObjectOnGroundProperly(object)
                SetEntityCollision(object,false,false)
                FreezeEntityPosition(object,true)
                point.entities[#point.entities+1]=object
            end
        end
    end
end
-- The map adds an interior, but ambient GTA peds still use the vanilla paths.
local function insideChapelAltar(x,y,z)
    local place=Wedding.Chapel
    local dx,dy=x-place.x,y-place.y
    return dx*dx+dy*dy<2.1*2.1 and math.abs(z-place.z)<1.05
end
local ambientPopulation={ [1]=true, [2]=true, [3]=true, [4]=true, [5]=true }
AddEventHandler('populationPedCreating',function(x,y,z)
    if insideChapelAltar(x,y,z) then CancelEvent() end
end)
local function clearAltarWalkers()
    for _, ped in ipairs(GetGamePool('CPed')) do
        if not IsPedAPlayer(ped) and not IsEntityAMissionEntity(ped)
            and ambientPopulation[GetEntityPopulationType(ped)] and not IsPedInAnyVehicle(ped,false) then
            local pos=GetEntityCoords(ped)
            if insideChapelAltar(pos.x,pos.y,pos.z)
                and (not NetworkGetEntityIsNetworked(ped) or NetworkHasControlOfEntity(ped)) then
                SetEntityAsMissionEntity(ped,true,false)
                DeleteEntity(ped)
            end
        end
    end
end
local nextAltarSweep=0
for _, point in ipairs(points) do
    local place=point.data
    point.pos=vector3(place.x,place.y,place.z)
    point.entities={}
    point.blip=AddBlipForCoord(place.x,place.y,place.z)
    SetBlipSprite(point.blip,point.sprite)
    SetBlipColour(point.blip,point.color)
    SetBlipScale(point.blip,0.77)
    SetBlipAsShortRange(point.blip,true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString(place.label)
    EndTextCommandSetBlipName(point.blip)
    RegisterCommand(point.command,function() SetNewWaypoint(place.x,place.y) end,false)
end
CreateThread(function()
    while running do
        local wait=1100
        local player=GetEntityCoords(PlayerPedId())
        if insideChapelAltar(player.x,player.y,player.z) or #(player-points[2].pos)<12 then
            local now=GetGameTimer()
            if now>=nextAltarSweep then
                nextAltarSweep=now+1000
                clearAltarWalkers()
            end
        end
        for _, point in ipairs(points) do
            local distance=#(player-point.pos)
            if distance<45 and not point.spawned then point.spawned=true; scene(point)
            elseif distance>70 and point.spawned then point.spawned=false; clean(point) end
            if distance<12 then
                wait=0
                DrawMarker(2,point.pos.x,point.pos.y,point.pos.z+0.45,0.0,0.0,0.0,0.0,0.0,0.0,
                    0.18,0.18,0.18,213,172,111,200,false,true,2,false,nil,nil,false)
                if distance<2.6 and not IsPauseMenuActive() and not IsNuiFocused() then
                    BeginTextCommandDisplayHelp('STRING')
                    AddTextComponentSubstringPlayerName('~INPUT_CONTEXT~ '..point.key)
                    EndTextCommandDisplayHelp(0,false,true,-1)
                    if IsControlJustReleased(0,38) then TriggerServerEvent('registry_wedding:'..point.route) end
                end
            elseif distance<70 and wait~=0 then wait=180 end
        end
        Wait(wait)
    end
end)
AddEventHandler('onClientResourceStop',function(resource)
    if resource~=GetCurrentResourceName() then return end
    running=false
    for _, point in ipairs(points) do clean(point); RemoveBlip(point.blip) end
end)
