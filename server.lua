local ESX = exports.es_extended:getSharedObject()
local P = 'registry_wedding:'
local W = Wedding
local sessions, active, cooldown, registered = {}, {}, {}, {}
local persistence = WeddingPersistence
local storageOK, nextId, nextNumber = false, 0, 0
local membership, preferences, toggling = {}, {}, {}
local ringStateKey = 'registry_wedding:ring'
local churchFee = math.max(0, math.floor(tonumber(W.CeremonyFeeBank) or 2500))
local judgeFee = math.max(0, math.floor(tonumber(W.JudgeFeeBank) or 1500))
local docByNumber, resets, resetting = {}, {}, {}
local templates = {skyline=true,klassisch=true,gold=true,blueten=true,rosen=true}
local defaultTemplate = 'skyline'
local ringById = {}
for _, ring in ipairs(W.Rings) do ringById[ring.id] = ring end

local function emit(src, screen, data)
    TriggerClientEvent(P .. 'screen', src, screen, data or {})
end

local function notice(src, message)
    TriggerClientEvent(P .. 'notice', src, message)
end

local function registerRow(aKey, bKey, doc, ring, judgeKey, announced, legacy)
    assert(type(aKey) == 'string' and type(bKey) == 'string' and aKey ~= bKey)
    assert(type(doc) == 'table' and type(doc.number) == 'string'
        and not docByNumber[doc.number] and not registered[aKey] and not registered[bKey])
    if type(doc.template) ~= 'string' or not templates[doc.template] then
        local copy={}
        for k,v in pairs(doc) do copy[k]=v end
        copy.template=defaultTemplate -- Display fallback only; historical records are not written.
        doc=copy
    end
    docByNumber[doc.number] = {doc=doc,judgeKey=judgeKey,announced=announced,aKey=aKey,bKey=bKey,legacy=legacy==true}
    registered[aKey], registered[bKey] = doc, doc
    membership[aKey], membership[bKey] = {partner=bKey,ring=ring}, {partner=aKey,ring=ring}
end

local function loadRecords()
    local markers=persistence.resetRecords()
    assert(type(markers)=='table')
    for _, row in ipairs(markers) do
        local number=tonumber(row.record_no)
        assert(number and number>0 and number%1==0)
        resets[number]=true
        nextNumber=math.max(nextNumber,number)
    end
    local raw = LoadResourceFile(GetCurrentResourceName(), W.RegistryFile)
    if raw then
        local saved = json.decode(raw)
        assert(type(saved) == 'table' and saved.version == 1 and type(saved.records) == 'table')
        local count = 0
        for i, row in pairs(saved.records) do
            assert(type(i) == 'number' and i % 1 == 0 and i >= 1 and i <= #saved.records)
            local doc, ring = row.document, nil
            for _, r in ipairs(W.Rings) do if r.name == doc.ring or r.legacyName == doc.ring then ring = r.id; break end end
            local number=tonumber(doc.number:match('^RO%-(%d+)$')) or i
            if not resets[number] then registerRow(row.aKey, row.bKey, doc, ring,nil,nil,true) end
            count = count + 1
            nextNumber = math.max(nextNumber,number)
        end
        assert(count == #saved.records)
    end
    local rows, prefs = persistence.initialize()
    assert(type(rows) == 'table' and type(prefs) == 'table')
    for _, row in ipairs(rows) do
        local n, doc = tonumber(row.record_no), json.decode(row.document)
        assert(n and n > 0 and doc.number == ('RO-%06d'):format(n) and ringById[row.ring_id])
        registerRow(row.aKey, row.bKey, doc, row.ring_id, row.judge_key,
            row.announced == true or tonumber(row.announced) == 1)
        nextNumber = math.max(nextNumber, n)
    end
    for _, row in ipairs(prefs) do
        preferences[row.character_id] = row.worn == true or tonumber(row.worn) == 1
    end
end

local function distance(src, site)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return math.huge end
    local p = GetEntityCoords(ped)
    local x, y, z = p.x - site.x, p.y - site.y, p.z - site.z
    return x*x + y*y + z*z
end

local function at(src, site, range)
    return distance(src, site) <= range*range
end

local function roster(src)
    local p = ESX.GetPlayerFromId(src)
    if not p then return end
    local key, name = p.getIdentifier(), p.getName()
    if type(key) ~= 'string' or key == '' or type(name) ~= 'string' or name == '' then return end
    local first = p.get and p.get('firstName')
    local last = p.get and p.get('lastName')
    if type(first) ~= 'string' or first == '' or type(last) ~= 'string' or last == '' then
        first, last = nil, nil -- Kein geratenes Auftrennen mehrteiliger RP-Namen.
    end
    return { key=key, name=name, first=first, last=last, esx=p }
end

-- Only read fictional ESX identity data for the two certificate holders.
-- The local identity resource stores DD/MM/YYYY; older imports can be ISO.
local function birthDate(p)
    local raw = p.esx.get and p.esx.get('dateofbirth')
    if type(raw) ~= 'string' or #raw > 24 then return nil end
    raw = raw:match('^%s*(.-)%s*$')
    local y,m,d = raw:match('^(%d%d%d%d)%-(%d%d?)%-(%d%d?)$')
    if not y then
        local separator
        d,separator,m,y = raw:match('^(%d%d?)([./%-])(%d%d?)%2(%d%d%d%d)$')
    end
    y,m,d = tonumber(y),tonumber(m),tonumber(d)
    if not y or y < 1 or not m or m < 1 or m > 12 or not d or d < 1 then return nil end
    local maxDay = ({31,28,31,30,31,30,31,31,30,31,30,31})[m]
    if m == 2 and y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0) then maxDay = 29 end
    if d > maxDay then return nil end
    return ('%02d.%02d.%04d'):format(d,m,y)
end

local function bankBalance(p)
    local account = p.esx.getAccount and p.esx.getAccount('bank')
    return account and tonumber(account.money)
end

local function marriedMessage(a, b)
    local linkedA = a and membership[a.key]
    local linkedB = b and membership[b.key]
    if linkedA and linkedB and linkedA.partner == b.key and linkedB.partner == a.key then
        return 'Ihr seid bereits miteinander verheiratet.'
    end
    if linkedA and linkedB then
        return 'Ihr seid beide bereits anderweitig verheiratet.'
    end
    if linkedA or linkedB then
        return (a and linkedA and a.name or b.name) .. ' ist bereits verheiratet.'
    end
end

local function syncRing(src, p)
    local row = storageOK and p and membership[p.key]
    local ring = row and row.ring and preferences[p.key] ~= false and row.ring or nil
    local state = Player(src).state
    if state then state:set(ringStateKey, ring, true) end
end

local function permit(src, p)
    if not p then return false end
    if IsPlayerAceAllowed(src, W.Permission) then return true end
    local job = p.esx.getJob and p.esx.getJob()
    local min = job and W.RegistryJobs[job.name]
    return type(min) == 'number' and (tonumber(job.grade) or -1) >= min
end

local function isJudge(src,p)
    if W.JudgeEnabled ~= true or not p then return false end
    if IsPlayerAceAllowed(src, W.JudgePermission or 'registry.wedding.judge') then return true end
    local job = p.esx.getJob and p.esx.getJob()
    local min = job and (W.JudgeJobs or {})[job.name]
    return type(min) == 'number' and (tonumber(job.grade) or -1) >= min
end

local function current(src, identity)
    local p = roster(src)
    if p and p.key == identity.key and p.name == identity.name
        and p.first == identity.first and p.last == identity.last then return p end
end

local function itemCount(p, ring)
    local item = p.esx.getInventoryItem and p.esx.getInventoryItem(ring.item)
    return item and tonumber(item.count) or 0
end

local function availableRings(a,b)
    local list = {}
    for _, ring in ipairs(W.Rings) do
        if itemCount(a,ring) > 0 or itemCount(b,ring) > 0 then list[#list+1] = ring end
    end
    return list
end

local function limited(src, key, ms)
    local now = GetGameTimer()
    cooldown[src] = cooldown[src] or {}
    local old = cooldown[src][key]
    if old and now >= old and now - old < ms then return true end
    cooldown[src][key] = now
    return false
end

local function coordinates(src)
    local ped = GetPlayerPed(src)
    return ped and ped ~= 0 and GetEntityCoords(ped) or nil
end

local function sameBucket(a,b)
    return a ~= b and GetPlayerRoutingBucket(a) == GetPlayerRoutingBucket(b)
end

local function venue(mode)
    if mode == 'doj' then return W.JudgeOffice end
    return W.Chapel
end

local function initiatorInPlace(src, mode)
    local site = venue(mode)
    return (site and at(src,site,W.UseDistance)) or (not site and coordinates(src) ~= nil)
end

local function nearby(host, other, mode)
    if not sameBucket(host,other) then return false end
    local center = venue(mode) or coordinates(host)
    return center ~= nil and at(other, center, W.CeremonyRadius)
end

local function showShop(src, refresh)
    if src <= 0 or not at(src, W.Shop, W.UseDistance) or (not refresh and limited(src, 'shop', 500)) then return end
    if active[src] then return end
    local p = roster(src)
    if not p then return end
    local list = {}
    for _, ring in ipairs(W.Rings) do
        list[#list+1] = {
            id=ring.id, name=ring.name, metal=ring.metal, color=ring.color, cost=ring.cost,
            description=ring.description, owned=itemCount(p, ring)>0
        }
    end
    emit(src, 'shop', {rings=list})
end
RegisterNetEvent(P .. 'shop', function() showShop(source) end)

RegisterNetEvent(P .. 'buy', function(id)
    local src = source
    if type(id) ~= 'string' or #id > 24 or limited(src, 'buy', 1300) then return end
    local ring, p = ringById[id], roster(src)
    if not ring or not p or active[src] or not at(src, W.Shop, W.UseDistance) then return end
    local x = p.esx
    local known = ESX.GetItemLabel and ESX.GetItemLabel(ring.item) or (ESX.Items and ESX.Items[ring.item])
    if not known then
        return notice(src, 'Der Juwelier ist gerade nicht verfügbar.')
    end
    if itemCount(p, ring) > 0 then return notice(src, 'Diese Schatulle hast du schon.') end
    if not x.canCarryItem or not x.canCarryItem(ring.item, 1) then
        return notice(src, 'Dein Inventar ist voll.')
    end
    if not x.getMoney or x.getMoney() < ring.cost then
        return notice(src, 'Du hast nicht genug Bargeld.')
    end
    x.removeMoney(ring.cost, 'Standesamt: Eheringe')
    x.addInventoryItem(ring.item, 1)
    if itemCount(p, ring) < 1 then
        x.addMoney(ring.cost, 'Registry: Rückerstattung')
        return notice(src, 'Kauf fehlgeschlagen. Geld erstattet.')
    end
    showShop(src, true)
    notice(src, ('Eheringe (%s) gekauft.'):format(ring.name))
end)

local function openCeremony(src,mode)
    if src <= 0 or not initiatorInPlace(src,mode) or limited(src, 'chapel', 750) then return end
    if active[src] then return notice(src, 'Du nimmst schon an einer Trauung teil.') end
    if not storageOK then return notice(src, 'Das Register ist gerade nicht verfügbar.') end
    local me = roster(src)
    if not me then return end
    local npc = mode ~= 'doj' and W.NpcOfficiates
    if mode == 'doj' and W.JudgeEnabled ~= true then
        return notice(src,'DOJ-Trauungen sind aktuell nicht aktiviert.')
    end
    if mode == 'doj' and not isJudge(src,me) then
        return notice(src,'Nur ein berechtigter Richter der Richterschaft kann eine DOJ-Trauung eröffnen.')
    end
    if mode ~= 'doj' and not npc and not permit(src, me) then
        return notice(src, 'Bitte wende dich ans Standesamt.')
    end
    local candidates = {}
    for _, raw in ipairs(GetPlayers()) do
        local id = tonumber(raw)
        if id and nearby(src, id, mode) and not active[id] then
            local p = roster(id)
            if p then candidates[#candidates+1] = {id=id, name=p.name} end
        end
    end
    table.sort(candidates, function(a,b) return a.name == b.name and a.id < b.id or a.name < b.name end)
    local ownMarriage = npc and membership[me.key]
    if ownMarriage then
        local spousePresent = false
        for _, candidate in ipairs(candidates) do
            local partner = roster(candidate.id)
            if partner and partner.key == ownMarriage.partner then spousePresent = true; break end
        end
        if spousePresent then
            return notice(src, 'Ihr seid bereits miteinander verheiratet.')
        end
        return notice(src, 'Du bist bereits verheiratet.')
    end
    emit(src, 'select', {people=candidates, npc=npc, selfName=me.name,
        mode=mode, fee=mode == 'doj' and judgeFee or churchFee, payer=npc and me.name or nil})
end
RegisterCommand('trauung',function(src) openCeremony(src,'church') end,false)
RegisterCommand('dojtrauung',function(src) openCeremony(src,'doj') end,false)
RegisterNetEvent(P .. 'visit', function() openCeremony(source,'church') end)

local function broadcastPair(s, screen, data)
    emit(s.a, screen, data)
    emit(s.b, screen, data)
end

local function finish(s, message, skip)
    sessions[s.id] = nil
    for _, id in ipairs(s.members) do
        if active[id] == s then active[id] = nil end
        if id ~= skip and not (s.departed and s.departed[id]) and message then
            TriggerClientEvent(P .. 'end', id, s.id)
            notice(id, message)
        end
    end
end

local function names(a, b)
    local out = {{id='keep', label='Beide behalten ihren Nachnamen', a=a.name, b=b.name, lastA=a.last, lastB=b.last}}
    if a.first and a.last and b.first and b.last and a.last ~= b.last then
        out[#out+1] = {id='a',label='Gemeinsamer Nachname: '..a.last,a=a.name,b=b.first..' '..a.last,lastA=a.last,lastB=a.last}
        out[#out+1] = {id='b',label='Gemeinsamer Nachname: '..b.last,a=a.first..' '..b.last,b=b.name,lastA=b.last,lastB=b.last}
    end
    return out
end

local function advance(s, stage)
    s.stage, s.step, s.untilAt = stage, s.step + 1, os.time() + W.ReplySeconds
end

local function promptVow(s, isFirst)
    advance(s, isFirst and 'vowA' or 'vowB')
    local who, other = isFirst and s.a or s.b, isFirst and s.b or s.a
    local a, b = isFirst and s.pa or s.pb, isFirst and s.pb or s.pa
    emit(other, 'wait', {id=s.id, text='Jetzt ist '..a.name..' an der Reihe.'})
    emit(who, 'vow', {id=s.id, step=s.step, who=a.first or a.name, partner=b.name,
        order=isFirst and 1 or 2, seconds=W.ReplySeconds, officer=s.officer,mode=s.mode})
    if s.staff then notice(s.staff, a.name..' ist mit dem Ja-Wort an der Reihe.') end
end

local function promptNames(s, retry)
    advance(s, 'names')
    s.sign = {}
    local public = {}
    for i, choice in ipairs(s.options) do public[i]={id=choice.id,label=choice.label,a=choice.a,b=choice.b} end
    broadcastPair(s, 'names', {id=s.id, step=s.step, options=public, retry=retry, seconds=W.ReplySeconds,
        fee=s.fee,payer=s.pa.name,mode=s.mode})
end

local function okay(s)
    local a, b = current(s.a, s.pa), current(s.b, s.pb)
    if not a or not b or not sameBucket(s.a,s.b) then return false end
    local center = venue(s.mode) or (s.staff and coordinates(s.staff))
    if not center or not at(s.a,center,W.CeremonyRadius) or not at(s.b,center,W.CeremonyRadius) then return false end
    if s.staff then
        local officer = current(s.staff,s.ps)
        local authorized = s.mode == 'doj' and isJudge(s.staff,officer) or s.mode ~= 'doj' and permit(s.staff,officer)
        if not authorized or not sameBucket(s.a,s.staff) or not at(s.staff,center,W.CeremonyRadius) then return false end
    end
    return true, a, b
end

local function validId(id)
    return type(id) == 'number' and id >= 1 and id <= 65535 and id % 1 == 0
end

local function promptRings(s,list)
    advance(s,'ringChoice')
    local labels, offered = {}, {}
    for i, ring in ipairs(list) do
        offered[ring.id]=true
        labels[i]={id=ring.id,name=ring.name,metal=ring.metal,color=ring.color,description=ring.description}
    end
    s.ringsOffered=offered
    emit(s.chooser,'ringChoice',{id=s.id,step=s.step,rings=labels,seconds=W.ReplySeconds,
        mode=s.mode,template=s.template})
end

local function promptInvite(s,ring)
    if (active[s.a] and active[s.a] ~= s) or (active[s.b] and active[s.b] ~= s) then
        return finish(s,'Eine Person ist schon Teil einer anderen Zeremonie.')
    end
    s.ring,s.ringsOffered,s.members=ring,nil,{s.a,s.b}
    if s.staff then s.members[3]=s.staff end
    for _, id in ipairs(s.members) do active[id]=s end
    advance(s,'invite')
    emit(s.a,'wait',{id=s.id,text='Einladung gesendet.'})
    emit(s.b,'invite',{id=s.id,step=s.step,partner=s.pa.name,ring=ring.name,ringId=ring.id,
        ringMetal=ring.metal,ringColor=ring.color,seconds=W.ReplySeconds,fee=s.fee,payer=s.pa.name,
        mode=s.mode,template=s.template})
    if s.staff then emit(s.staff,'wait',{id=s.id,text='Warte auf die Annahme der Einladung.'}) end
end

RegisterNetEvent(P .. 'start', function(a, b, _ignoredOldRingId, mode, template)
    local src = source
    mode = mode == 'doj' and 'doj' or 'church'
    if src <= 0 or limited(src,'start',1000) or not storageOK or active[src] or not initiatorInPlace(src,mode) then return end
    local me = roster(src)
    if not me then return end
    local staff
    local npc = mode ~= 'doj' and W.NpcOfficiates
    local fee = mode == 'doj' and judgeFee or churchFee
    if npc then a = src
    elseif a ~= src and b ~= src and
        (mode == 'doj' and isJudge(src,me) or mode ~= 'doj' and permit(src,me)) then staff = src
    else return end
    if not validId(a) or not validId(b) or a == b or (a ~= src and not nearby(src,a,mode)) or not nearby(src,b,mode) then
        return notice(src,'Ihr müsst beide am selben Trauplatz stehen.')
    end
    local pa, pb = roster(a), roster(b)
    if not pa or not pb or pa.key == pb.key or (staff and (me.key == pa.key or me.key == pb.key))
        or active[a] or active[b] then
        return notice(src,'Für dieses Paar ist gerade keine Trauung möglich.')
    end
    local married = marriedMessage(pa, pb)
    if married then return notice(src, married) end
    if not pa.first or not pa.last or not pb.first or not pb.last or not pa.esx.set or not pb.esx.set
        or not pa.esx.setName or not pb.esx.setName then
        return notice(src, 'Beide brauchen einen registrierten Charakter mit Vor- und Nachnamen.')
    end
    if fee > 0 and ((bankBalance(pa) or -1) < fee or not pa.esx.removeAccountMoney or not pa.esx.addAccountMoney) then
        return notice(src, ('%s braucht %d $ auf dem Bankkonto für die Trauung.'):format(pa.name,fee))
    end
    if template == nil or template == '' then template=defaultTemplate end
    if type(template) ~= 'string' or #template > 16 or not templates[template] then
        return notice(src,'Diese Urkundenvorlage ist nicht verfügbar. Bitte öffne die Auswahl erneut.')
    end
    local list=availableRings(pa,pb)
    if #list==0 then return notice(src,'Bringt zuerst eine Ringschatulle vom Juwelier mit.') end
    nextId = nextId + 1
    local sid = ('%d:%d'):format(GetGameTimer(),nextId)
    local s = {id=sid,step=0,a=a,b=b,pa=pa,pb=pb,staff=staff,ps=staff and me or nil,
        officer=staff and me.name or 'Standesamt, San Andreas',
        options=names(pa,pb),fee=fee,mode=mode,template=template,chooser=src,members={src}}
    sessions[sid]=s
    active[src]=s -- Do not reserve either unnotified partner before the invitation.
    if #list==1 then promptInvite(s,list[1]) else promptRings(s,list) end
end)

local function announce(doc)
    TriggerClientEvent(P .. 'announcement',-1,{title='Standesamt San Andreas',
        message=('%s und %s haben geheiratet. Glückwunsch!'):format(doc.afterA,doc.afterB)})
end

local function registerWedding(s, choice, a, b)
    if not s.sign or s.sign[s.a] ~= choice.id or s.sign[s.b] ~= choice.id then
        return finish(s,'Beide Unterschriften fehlen oder stimmen nicht überein.')
    end
    local married = marriedMessage(a, b)
    if married then return finish(s, married) end
    if not storageOK then return finish(s,'Das Register erlaubt gerade keinen neuen Eintrag.') end
    if itemCount(a,s.ring) < 1 and itemCount(b,s.ring) < 1 then
        return finish(s,'Die gewählte Schatulle fehlt.')
    end
    if (bankBalance(a) or -1) < s.fee and s.fee > 0 then
        return finish(s,'Zu wenig Guthaben. Nichts abgebucht.')
    end
    nextNumber = nextNumber + 1
    local index = nextNumber
    local dateTimestamp = os.time()
    local doc = {number=('RO-%06d'):format(index),date=os.date('!%d.%m.%Y %H:%M UTC',dateTimestamp),
        dateTimestamp=dateTimestamp,
        first=a.name,second=b.name,afterA=choice.a,afterB=choice.b,staff=s.officer,ring=s.ring.name,
        birthA=birthDate(a),birthB=birthDate(b),issuer='Department of Justice',
        signedA=choice.a,signedB=choice.b,
        ringId=s.ring.id,ringMetal=s.ring.metal,ringColor=s.ring.color,template=s.template,
        place=s.mode == 'doj' and (W.JudgePlaceLabel or 'Department of Justice, San Andreas')
            or W.CertificatePlace or W.Chapel.label,fee=s.fee,payer=a.name,mode=s.mode}
    local encodedOK, encoded = pcall(json.encode, doc)
    if not encodedOK then return finish(s,'Die Urkunde konnte nicht erstellt werden.') end
    s.stage, s.departed = 'committing', {}
    local reserved = 0
    local failedFee, failedRing = false, false
    local ringOwner, reservedBoxes = nil, 0
    local function validForCommit()
        local valid, freshA, freshB = okay(s)
        return storageOK and not next(s.departed) and valid
            and not registered[a.key] and not registered[b.key]
            and (reservedBoxes == 1 or itemCount(freshA,s.ring) > 0 or itemCount(freshB,s.ring) > 0)
    end
    local invoked, committed = pcall(persistence.commit, {
        index=index,encoded=encoded,a=a,b=b,lastA=choice.lastA,lastB=choice.lastB,ring=s.ring.id,fee=s.fee,
        judgeKey=s.mode == 'doj' and s.ps.key or '', autoAnnouncement=s.mode ~= 'doj' and W.StateAnnouncement ~= false,
        validate=validForCommit,
        ringItem=s.ring.item,
        reserveRing=function()
            if reservedBoxes ~= 0 or not validForCommit() then return nil end
            -- One box contains both bands. If both have it, use the initiator's box.
            local owner = itemCount(a,s.ring) > 0 and a or b
            local before = itemCount(owner,s.ring)
            if before < 1 or not owner.esx.removeInventoryItem or not owner.esx.addInventoryItem then
                failedRing = true; return nil
            end
            ringOwner = owner
            local called = pcall(owner.esx.removeInventoryItem,s.ring.item,1)
            local after = itemCount(owner,s.ring)
            reservedBoxes = math.max(0,before-after)
            if not called or reservedBoxes ~= 1 then failedRing = true; return nil end
            return owner.key,after
        end,
        reserveFee=function()
            if not validForCommit() then return nil end
            local before = bankBalance(a)
            if not before or before < s.fee then failedFee = true; return nil end
            -- Synchronize ESX before awaiting the last write; otherwise an autosave
            -- could write the original balance over the committed bank debit.
            local called = pcall(a.esx.removeAccountMoney,'bank',s.fee,'Registry: Traugebühr')
            local after = bankBalance(a)
            reserved = after and math.max(0,before-after) or 0
            if not called or after ~= before-s.fee then failedFee = true; return nil end
            return after
        end
    })
    local function reconcileBank()
        if reserved == 0 or not persistence.resyncBank then return end
        local live = roster(s.a)
        if live and live.key ~= a.key then return end
        local balance = bankBalance(live or a)
        if not balance then return end
        local ok, saved = pcall(persistence.resyncBank,a.key,balance)
        if not ok or not saved then print('[registry_wedding] Bankabgleich fehlgeschlagen: '..doc.number) end
    end
    local function reconcileRing()
        if reservedBoxes == 0 or not persistence.resyncRingItem then return end
        local live = roster(ringOwner == a and s.a or s.b)
        if live and live.key ~= ringOwner.key then live = nil end
        local ok, saved = pcall(persistence.resyncRingItem,ringOwner.key,s.ring.item,itemCount(live or ringOwner,s.ring))
        if not ok or not saved then print('[registry_wedding] Inventarabgleich fehlgeschlagen: '..doc.number) end
    end
    if not invoked or not committed then
        if reservedBoxes > 0 then
            local live = roster(ringOwner == a and s.a or s.b)
            local owner = live and live.key == ringOwner.key and live or ringOwner
            local before = itemCount(owner,s.ring)
            local restored = pcall(owner.esx.addInventoryItem,s.ring.item,reservedBoxes)
            if restored and itemCount(owner,s.ring) == before + reservedBoxes then
                reconcileRing()
            else
                print('[registry_wedding] Ringschatulle konnte nicht zurueckgegeben werden: '..doc.number)
            end
        end
        local beforeRefund = bankBalance(a)
        local refunded = reserved == 0 or pcall(a.esx.addAccountMoney,'bank',reserved,'Registry: Rückerstattung')
        refunded = refunded and (reserved == 0 or (beforeRefund and bankBalance(a) == beforeRefund+reserved))
        if not refunded then print('[registry_wedding] Automatische Gebührenerstattung fehlgeschlagen: '..doc.number) end
        if refunded then reconcileBank() end
        if not invoked then print('[registry_wedding] Transaktion fehlgeschlagen: '..doc.number) end
        return finish(s, failedFee and 'Die Traugebühr konnte nicht bezahlt werden. Die Trauung wurde nicht eingetragen.'
            or failedRing and 'Die Ringschatulle konnte nicht verwendet werden. Die Trauung wurde nicht eingetragen.'
            or 'Die Trauung konnte nicht gespeichert werden. Sie wurde nicht bestätigt.')
    end
    registerRow(a.key,b.key,doc,s.ring.id,s.mode == 'doj' and s.ps.key or nil,
        s.mode ~= 'doj' and W.StateAnnouncement ~= false)
    local function applyName(src, p, last, name)
        local live = not s.departed[src] and current(src,p)
        if not live then return false end
        live.esx.set('lastName',last)
        live.esx.setName(name)
        if live.esx.triggerEvent then
            live.esx.triggerEvent('esx:updatePlayerData','lastName',last)
            live.esx.triggerEvent('esx:updatePlayerData','name',name)
        end
        syncRing(src,live)
        return true
    end
    local onlineA = applyName(s.a,a,choice.lastA,choice.a)
    local onlineB = applyName(s.b,b,choice.lastB,choice.b)
    finish(s)
    if onlineA and onlineB then
        TriggerClientEvent(P .. 'ringExchange',s.a,{partner=s.b,ring=s.ring.id,mode=s.mode})
        TriggerClientEvent(P .. 'ringExchange',s.b,{partner=s.a,ring=s.ring.id,mode=s.mode})
    end
    if onlineA then emit(s.a,'complete',{doc=doc}) end
    if onlineB then emit(s.b,'complete',{doc=doc}) end
    if s.staff and not s.departed[s.staff] then
        local officer = roster(s.staff)
        if officer and officer.key == s.ps.key then
            local private = {}
            for k,v in pairs(doc) do private[k] = v end
            if s.mode == 'doj' and W.StateAnnouncement ~= false then
                private.canAnnounce = true
                notice(s.staff,'Staatsmeldung veröffentlichen: /trauungsmeldung '..doc.number)
            end
            emit(s.staff,'certificate',private)
        end
    end
    if s.mode ~= 'doj' and W.StateAnnouncement ~= false then announce(doc) end
    reconcileBank()
    reconcileRing()
end

local function seal(src, token, step)
    local s = active[src]
    if not s or s.stage ~= 'review' or s.staff ~= src or
        (token and (token ~= s.id or step ~= s.step)) then return end
    if os.time() >= s.untilAt then return finish(s,'Die Zeremonie ist abgelaufen.') end
    local valid,a,b = okay(s)
    if not valid then return finish(s,'Abgebrochen: Das Paar oder der Richter ist nicht mehr bereit.') end
    registerWedding(s,s.agreed,a,b)
end
RegisterNetEvent(P .. 'seal',function(token,step)
    if type(token) == 'string' and #token <= 64 and type(step) == 'number' then seal(source,token,step) end
end)
RegisterCommand('trauungbestaetigen',function(src) seal(src) end,false)
local function publish(s, supplied)
    local src = tonumber(s)
    if not src or src <= 0 or not storageOK or W.StateAnnouncement == false or limited(src,'announcement',1000) then return end
    local j = roster(src)
    if not isJudge(src,j) then return notice(src,'Nur ein berechtigter Richter kann eine DOJ-Staatsmeldung auslösen.') end
    local serial = type(supplied) == 'string' and #supplied <= 16 and supplied:upper():match('^RO%-(%d+)$')
    if not serial then return notice(src,'Verwendung: /trauungsmeldung RO-000001') end
    local index = tonumber(serial)
    if not index or index <= 0 or index > 4294967295 then return end
    local entry = docByNumber[('RO-%06d'):format(index)]
    if not entry or entry.judgeKey ~= j.key then
        return notice(src,'Nur der Richter, der diese DOJ-Trauung beurkundet hat, kann ihre Staatsmeldung auslösen.')
    end
    if entry.announced then return notice(src,'Die Staatsmeldung für diese Trauung wurde bereits veröffentlicht.') end
    local ok, won = pcall(persistence.claimAnnouncement,index,j.key)
    if not ok then return notice(src,'Die Staatsmeldung konnte nicht gespeichert werden.') end
    if not won then return notice(src,'Die Staatsmeldung für diese Trauung wurde bereits veröffentlicht.') end
    entry.announced = true
    announce(entry.doc)
    notice(src,'Die Staatsmeldung wurde veröffentlicht.')
end
RegisterCommand('trauungsmeldung',function(src,args) publish(src,args[1]) end,false)
RegisterNetEvent(P .. 'announce',function(serial) publish(source,serial) end)

RegisterNetEvent(P .. 'answer', function(token, step, answer)
    local src = source
    if type(token) ~= 'string' or #token > 64 or type(step) ~= 'number'
        or type(answer) ~= 'string' or #answer > 24 then return end
    local s = active[src]
    if not s or s.stage == 'committing' or s.id ~= token or s.step ~= step then return end
    if s.stage == 'ringChoice' then
        if src ~= s.chooser then return end
    elseif src ~= s.a and src ~= s.b then return end
    if os.time() >= s.untilAt then return finish(s,'Die Zeremonie ist abgelaufen.') end
    local valid,a,b = okay(s)
    if not valid then return finish(s,'Trauung abgebrochen: Nicht mehr alle sind am Trauplatz.') end
    if s.stage == 'ringChoice' then
        local candidate = s.ringsOffered[answer] and ringById[answer]
        if not candidate then return end
        if itemCount(a,candidate)<1 and itemCount(b,candidate)<1 then
            local fresh=availableRings(a,b)
            if #fresh==0 then return finish(s,'Die Schatullen fehlen.') end
            promptRings(s,fresh)
            return notice(src,'Diese Schatulle fehlt. Wähle erneut.')
        end
        local married = marriedMessage(a,b)
        if married then return finish(s,married) end
        return promptInvite(s,candidate)
    end
    if s.stage == 'invite' and src == s.b then
        if answer == 'no' then return finish(s,'Die Einladung wurde abgelehnt.') end
        if answer == 'yes' then promptVow(s,true) end
    elseif (s.stage == 'vowA' and src == s.a) or (s.stage == 'vowB' and src == s.b) then
        if answer == 'no' then return finish(s,'Trauung abgebrochen. Schatulle bleibt.') end
        if answer == 'yes' then
            if s.stage == 'vowA' then promptVow(s,false) else promptNames(s,false) end
        end
    elseif s.stage == 'names' then
        if s.sign[src] then return end
        local selected
        for _, option in ipairs(s.options) do if option.id == answer then selected=option; break end end
        if not selected then return end
        s.sign[src]=answer
        local other = src == s.a and s.b or s.a
        if not s.sign[other] then return emit(src,'wait',{id=s.id,text='Du hast unterschrieben. Warte auf die zweite Unterschrift.'}) end
        if s.sign[other] ~= answer then return promptNames(s,true) end
        if s.mode == 'doj' then
            s.agreed = selected
            advance(s,'review')
            broadcastPair(s,'wait',{id=s.id,text='Ihr habt beide unterschrieben. Der Richter prüft jetzt die Eheschließung.'})
            emit(s.staff,'review',{id=s.id,step=s.step,mode=s.mode,template=s.template,beforeA=a.name,beforeB=b.name,
                afterA=selected.a,afterB=selected.b,fee=s.fee,payer=a.name,seconds=W.ReplySeconds})
        else
            registerWedding(s,selected,a,b)
        end
    end
end)

RegisterNetEvent(P .. 'cancel', function(token)
    local s = active[source]
    if s and s.stage ~= 'committing' and s.id == token then finish(s,'Trauung abgebrochen. Die Ringe bleiben im Inventar.') end
end)
RegisterCommand('trauungabbrechen',function(src)
    local s = active[src]
    if s and s.stage ~= 'committing' then finish(s,'Trauung abgebrochen. Die Ringe bleiben im Inventar.') end
end,false)

local function sendWeddingMenu(src)
    if src<=0 or active[src] then return end
    local p=roster(src)
    if not p then return end
    local row=storageOK and membership[p.key]
    emit(src,'hub',{hasCertificate=storageOK and registered[p.key]~=nil,
        hasRing=not not (row and row.ring),ringWorn=not not (row and row.ring and preferences[p.key]~=false)})
end
RegisterNetEvent(P..'menu',function()
    local src=tonumber(source)
    if src and src>0 and not limited(src,'menu',450) then sendWeddingMenu(src) end
end)
RegisterNetEvent(P..'chapelMenu',function()
    local src=tonumber(source)
    if src and src>0 and initiatorInPlace(src,'church') and not limited(src,'menu',450) then sendWeddingMenu(src) end
end)

local function openCertificate(src)
    if src <= 0 or active[src] then return end
    local p = roster(src)
    local doc = storageOK and p and registered[p.key]
    if doc then emit(src,'certificate',doc) else notice(src,'Keine Heiratsurkunde vorhanden.') end
end
RegisterCommand('heiratsurkunde',openCertificate,false)
RegisterNetEvent(P..'openCertificate',function()
    local src=tonumber(source)
    if src and src>0 and not limited(src,'certificate',500) then openCertificate(src) end
end)

-- Cosmetic entitlement is derived exclusively from the saved marriage, not from
-- a client-selected item or a client-provided player state.
local function toggleRing(src,refreshMenu)
    if src <= 0 or limited(src,'ring',800) or active[src] then return end
    local p = roster(src)
    local row = storageOK and p and membership[p.key]
    if not row or not row.ring then return notice(src,'Dein Charakter hat keinen Ehering.') end
    if toggling[p.key] or resetting[p.key] then return end
    toggling[p.key] = true
    local worn = preferences[p.key] == false
    local ok, saved = pcall(persistence.setRing,p.key,worn)
    toggling[p.key] = nil
    local same = current(src,p)
    if ok and saved then preferences[p.key] = worn end
    if not same then return end
    if not ok or not saved then return notice(src,'Die Änderung konnte nicht gespeichert werden.') end
    syncRing(src,same)
    notice(src, worn and 'Du trägst deinen Ehering.' or 'Du hast deinen Ehering abgelegt.')
    if refreshMenu then sendWeddingMenu(src) end
end
RegisterCommand('ehering',function(src) toggleRing(src,false) end,false)
RegisterNetEvent(P..'toggleRing',function()
    local src=tonumber(source)
    if src and src>0 then toggleRing(src,true) end
end)

local function testDivorce(src,args)
    if src~=0 then return notice(src,'Nur für die Serverkonsole.') end
    if GetConvarInt('registry_wedding_test_reset',0)~=1 then
        print('[registry_wedding] Testscheidung ist auf diesem Server deaktiviert.')
        return
    end
    local serial=tostring(args[1] or ''):upper()
    local index=#serial<=16 and tonumber(serial:match('^RO%-(%d+)$'))
    if #args~=2 or not index or index<=0 or index>4294967295 or args[2]:lower()~='bestaetigen' then
        print('[registry_wedding] Verwendung: testscheidung RO-000001 bestaetigen')
        return
    end
    if not storageOK then print('[registry_wedding] Register nicht verfügbar. Nichts geändert.');return end
    if resets[index] then print('[registry_wedding] Diese Test-Ehe wurde bereits gelöst.');return end
    serial=('RO-%06d'):format(index)
    local entry=docByNumber[serial]
    if not entry or registered[entry.aKey]~=entry.doc or registered[entry.bKey]~=entry.doc then
        print('[registry_wedding] Keine aktive Test-Ehe mit dieser Urkundennummer gefunden.');return
    end
    local a,b=entry.aKey,entry.bKey
    if resetting[a] or resetting[b] or toggling[a] or toggling[b] then
        print('[registry_wedding] Änderung läuft. Nicht ausgeführt; bitte kurz warten.'); return
    end
    resetting[a],resetting[b]=true,true
    local ok,committed=pcall(persistence.resetTestMarriage,{index=index,aKey=a,bKey=b,legacy=entry.legacy})
    resetting[a],resetting[b]=nil,nil
    if not ok or not committed then print('[registry_wedding] Testscheidung nicht gespeichert.');return end
    resets[index]=true
    docByNumber[serial]=nil
    registered[a],registered[b]=nil,nil
    membership[a],membership[b]=nil,nil
    preferences[a],preferences[b]=nil,nil
    for _, id in ipairs(GetPlayers()) do
        local player=tonumber(id)
        local p=roster(player)
        if p and (p.key==a or p.key==b) then
            syncRing(player,p)
            TriggerClientEvent(P..'resetNotice',player)
            notice(player,'Test-Ehe gelöst. Ihr könnt am Trauplatz erneut heiraten.')
        end
    end
    print('[registry_wedding] '..serial..' als Test-Ehe gelöst. Alte Urkunde archiviert; Namen und Spielgeld unverändert.')
    return true
end

local adminSelection, nextAdminSelection = {}, 0
local adminAce='registry.wedding.testadmin'
local function canTestAdmin(src)
    return type(src)=='number' and src>0 and GetConvarInt('registry_wedding_test_reset',0)==1
        and IsPlayerAceAllowed(src,adminAce)
end

local function adminPreview(entry,serial)
    local d=entry.doc
    return {number=serial,first=d.afterA or d.first or 'Unbekannt',
        second=d.afterB or d.second or 'Unbekannt',date=d.date}
end

local function activeTestMarriage(serial)
    if type(serial)~='string' or #serial>16 or not serial:match('^RO%-%d+$') then return end
    local entry=docByNumber[serial]
    if entry and registered[entry.aKey]==entry.doc and registered[entry.bKey]==entry.doc then return entry end
end

local function adminList(src,page)
    if not canTestAdmin(src) or active[src] then return end
    adminSelection[src]=nil
    if not storageOK then return notice(src,'Das Register ist gerade nicht verfügbar.') end
    local entries={}
    for serial,entry in pairs(docByNumber) do
        if activeTestMarriage(serial) then entries[#entries+1]=adminPreview(entry,serial) end
    end
    table.sort(entries,function(a,b) return tonumber(a.number:sub(4))>tonumber(b.number:sub(4)) end)
    local pages=math.max(1,math.ceil(#entries/12))
    page=(type(page)=='number' and page>=1 and page<=pages and page%1==0) and page or 1
    local visible={}
    for i=(page-1)*12+1,math.min(page*12,#entries) do visible[#visible+1]=entries[i] end
    emit(src,'adminMarriages',{entries=visible,page=page,pages=pages,total=#entries})
end

RegisterCommand('testscheidung',function(src,args)
    if src==0 then return testDivorce(0,args) end
    if not canTestAdmin(src) then return notice(src,'Kein Admin-Zugriff auf Test-Ehen.') end
    if not limited(src,'adminMarriageList',500) then adminList(src,1) end
end,false)

RegisterNetEvent(P..'adminMarriageList',function(page)
    local src=tonumber(source)
    if canTestAdmin(src) and not limited(src,'adminMarriageList',500) then adminList(src,page) end
end)
RegisterNetEvent(P..'adminMarriageSelect',function(serial)
    local src=tonumber(source)
    if not canTestAdmin(src) or not storageOK or active[src] or limited(src,'adminMarriageSelect',500) then return end
    local entry=activeTestMarriage(serial)
    if not entry then return adminList(src,1) end
    nextAdminSelection=nextAdminSelection+1
    local token=('%d:%d'):format(GetGameTimer(),nextAdminSelection)
    adminSelection[src]={token=token,serial=serial,expires=os.time()+55}
    emit(src,'adminMarriageConfirm',{entry=adminPreview(entry,serial),token=token})
end)
RegisterNetEvent(P..'adminMarriageConfirm',function(token)
    local src=tonumber(source)
    if not canTestAdmin(src) or not storageOK or active[src] or type(token)~='string' or #token>40 then return end
    local selected=adminSelection[src]
    if not selected or selected.token~=token then return end
    adminSelection[src]=nil
    if os.time()>=selected.expires or not activeTestMarriage(selected.serial) then
        notice(src,'Die Auswahl ist nicht mehr aktuell. Bitte prüfe die Liste neu.')
        return adminList(src,1)
    end
    local done=testDivorce(0,{selected.serial,'bestaetigen'})
    if canTestAdmin(src) then
        notice(src, done and 'Test-Ehe zurückgesetzt. Die alte Urkunde wurde archiviert.'
            or 'Test-Ehe nicht zurückgesetzt. Bitte prüfe die Liste neu.')
        adminList(src,1)
    end
end)
RegisterNetEvent(P..'adminMarriageClose',function()
    local src=tonumber(source)
    if src then adminSelection[src]=nil end
end)

local function handleDeparture(src)
    local s = active[src]
    if s then
        if s.stage == 'committing' then s.departed[src] = true
        else finish(s,'Eine Person hat den Server verlassen. Die Zeremonie ist beendet.',src) end
    end
    cooldown[src]=nil
    adminSelection[src]=nil
end
AddEventHandler('playerDropped',function() handleDeparture(source) end)
AddEventHandler('esx:playerDropped',function(playerId)
    local src = tonumber(playerId)
    if src then
        handleDeparture(src)
        syncRing(src,nil)
    end
end)
AddEventHandler('esx:playerLoaded',function(playerId)
    local src = tonumber(playerId)
    if src then syncRing(src,roster(src)) end
end)
AddEventHandler('onResourceStop',function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, id in ipairs(GetPlayers()) do syncRing(tonumber(id),nil) end
end)
MySQL.ready(function()
    storageOK = pcall(loadRecords)
    if not storageOK then
        print('[registry_wedding] Register nicht verfügbar: Schema, oxmysql und Altarchiv prüfen.')
    end
    for _, id in ipairs(GetPlayers()) do
        local src = tonumber(id)
        syncRing(src,roster(src))
    end
end)

CreateThread(function()
    while true do
        Wait(1000)
        local ended={}
        for _, s in pairs(sessions) do
            local reason
            if s.stage ~= 'committing' then
                if os.time() >= s.untilAt then reason='Die Zeremonie ist abgelaufen.'
                elseif not okay(s) then reason='Die Zeremonie ist beendet: Nicht mehr alle sind am Trauplatz.' end
            end
            if reason then ended[#ended+1]={s,reason} end
        end
        for _, row in ipairs(ended) do finish(row[1],row[2]) end
    end
end)
