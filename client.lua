local P = 'registry_wedding:'
local current, data = 'hide', {}
local generation = 0
local focus = {shop=true,select=true,ringChoice=true,invite=true,vow=true,names=true,review=true,complete=true,certificate=true,hub=true,abort=true,wait=true,adminMarriages=true,adminMarriageConfirm=true}

local function show(kind, payload)
    if kind ~= 'shop' and WeddingPresentation then WeddingPresentation.close() end
    generation=generation+1
    current,data=kind,payload or {}
    SetNuiFocus(focus[kind]==true,focus[kind]==true)
    SendNUIMessage({screen=kind,data=data})
end

RegisterNetEvent(P..'screen',function(kind,payload)
    if source~=65535 or kind=='abort' or (not focus[kind] and kind~='wait') then return end
    if kind=='hub' and current~='hide' and current~='hub' and current~='certificate' and current~='complete' then return end
    if kind=='complete' then
        -- Give both players a clear view of the ring exchange before restoring the UI.
        show('hide')
        local g=generation
        SetTimeout(5700,function()
            if generation==g and current=='hide' then show(kind,payload) end
        end)
        return
    end
    show(kind,payload)
end)
RegisterNetEvent(P..'end',function(id)
    if source==65535 and data.id==id then show('hide') end
end)
RegisterNetEvent(P..'resetNotice',function()
    if source==65535 and (current=='complete' or current=='hub' or current=='certificate') then show('hide') end
end)
RegisterNetEvent(P..'notice',function(message)
    if source~=65535 or type(message)~='string' then return end
    SendNUIMessage({toast=message})
end)
RegisterNetEvent(P..'announcement',function(payload)
    if source~=65535 or type(payload)~='table' or type(payload.message)~='string' then return end
    if #payload.message == 0 or #payload.message > 1024 then return end
    local authority = payload.title == 'Standesamt San Andreas' and payload.title or 'Standesamt San Andreas'
    SendNUIMessage({statePost=payload.message,stateAuthority=authority})
end)

RegisterNUICallback('previewRing',function(body,cb)
    if current~='shop' or not WeddingPresentation or type(body)~='table' then
        return cb({ok=false})
    end
    if body.ring==false then
        WeddingPresentation.close()
        return cb({ok=true})
    end
    for _, ring in ipairs(Wedding.Rings) do
        if body.ring==ring.id then
            local ok=WeddingPresentation.preview(ring.id)
            return cb({ok=ok~=false})
        end
    end
    cb({ok=false})
end)

RegisterNUICallback('dismiss',function(body,cb)
    if type(body)~='table' or body.screen~=current
        or (data.id and (body.id~=data.id or body.step~=data.step)) then
        return cb({ok=false})
    end
    if current=='wait' and data.id then
        show('abort',{id=data.id,step=data.step,waiting=data})
    elseif current=='abort' then
        show('wait',data.waiting)
    else
        if data.id then TriggerServerEvent(P..'cancel',data.id) end
        if current=='adminMarriages' or current=='adminMarriageConfirm' then
            TriggerServerEvent(P..'adminMarriageClose')
        end
        show('hide')
    end
    cb({ok=true})
end)

RegisterNUICallback('action',function(body,cb)
    if type(body)~='table' or body.screen~=current then return cb({ok=false}) end
    local action=body.action
    if (current=='adminMarriages' or current=='adminMarriageConfirm') and action=='adminList' then
        TriggerServerEvent(P..'adminMarriageList',tonumber(body.value))
    elseif current=='adminMarriages' and action=='adminSelect' and type(body.value)=='string' then
        TriggerServerEvent(P..'adminMarriageSelect',body.value)
    elseif current=='adminMarriageConfirm' and action=='adminConfirm' and type(data.token)=='string' then
        TriggerServerEvent(P..'adminMarriageConfirm',data.token)
    elseif (current=='adminMarriages' or current=='adminMarriageConfirm') and action=='close' then
        TriggerServerEvent(P..'adminMarriageClose')
        show('hide')
    elseif (current=='hub' and action=='gpsShop') or (current=='shop' and action=='gpsChapel') then
        local point=action=='gpsShop' and Wedding.Shop or Wedding.Chapel
        SetNewWaypoint(point.x,point.y)
        show('hide')
        SendNUIMessage({toast='Route gesetzt: '..point.label})
    elseif current=='hub' and action=='newCeremony' then
        TriggerServerEvent(P..'visit')
    elseif current=='hub' and action=='certificate' and data.hasCertificate then
        TriggerServerEvent(P..'openCertificate')
    elseif current=='hub' and action=='toggleRing' and data.hasRing then
        TriggerServerEvent(P..'toggleRing')
    elseif (current=='complete' or current=='certificate') and action=='openHub' then
        TriggerServerEvent(P..'menu')
    elseif current=='wait' and (action=='confirmAbort' or action=='close') and data.id then
        show('abort',{id=data.id,step=data.step,waiting=data})
    elseif current=='abort' and (action=='continueWaiting' or action=='close') then
        show('wait',data.waiting)
    elseif current=='abort' and action=='abortWedding' and body.id==data.id then
        TriggerServerEvent(P..'cancel',data.id)
        show('hide')
    elseif current=='shop' and action=='buy' and type(body.value)=='string' then
        if WeddingPresentation then WeddingPresentation.close() end
        TriggerServerEvent(P..'buy',body.value)
    elseif current=='select' and action=='start' then
        TriggerServerEvent(P..'start',tonumber(body.a),tonumber(body.b),'',data.mode,body.template)
    elseif (current=='invite' or current=='vow' or current=='names' or current=='ringChoice') and action=='answer'
        and body.step==data.step and body.id==data.id and type(body.value)=='string' then
        TriggerServerEvent(P..'answer',data.id,data.step,body.value)
    elseif current=='review' and action=='seal' and body.step==data.step and body.id==data.id then
        TriggerServerEvent(P..'seal',data.id,data.step)
    elseif current=='certificate' and action=='announce' and data.canAnnounce==true and body.value==data.number then
        TriggerServerEvent(P..'announce',data.number)
    elseif current=='complete' and action=='certificate' then
        show('certificate',data.doc)
    elseif action=='close' and (not data.id or (body.id==data.id and body.step==data.step)) then
        if data.id then TriggerServerEvent(P..'cancel',data.id) end
        show('hide')
    else return cb({ok=false}) end
    cb({ok=true})
end)

AddEventHandler('onClientResourceStop',function(resource)
    if resource~=GetCurrentResourceName() then return end
    if WeddingPresentation then WeddingPresentation.close() end
    if focus[current] then SetNuiFocus(false,false) end
end)
