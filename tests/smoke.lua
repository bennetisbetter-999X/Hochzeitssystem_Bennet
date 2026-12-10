
local events,commands,messages,players={},{},{},{}
local legacy, rows, prefs, documents = nil, {}, {}, {}
local writes, now, rejectWrite, hook = 0,1000,false,nil
local resetMarkers,resetEnabled,allowTestAdmin={},0,false
function GetConvarInt(name,default) assert(name=='registry_wedding_test_reset');return resetEnabled end
local esx={Items={rw_ring_silver={},rw_ring_gold={},rw_ring_rose={}},
    GetPlayerFromId=function(id)
        local p=players[id];if not p then return nil end
        local proxy={};for k,v in pairs(p) do proxy[k]=v end;return proxy
    end}
exports={es_extended={getSharedObject=function()return esx end}}
json={encode=function(value)
        local k='doc'..tostring(#documents+1); documents[#documents+1]=value; return k
    end,decode=function(key)
        if key=='legacy' then return legacy end
        return documents[tonumber(key:sub(4))]
    end}
MySQL={ready=function(fn)fn()end}
WeddingPersistence={
    resetRecords=function()
        local result={}
        for number in pairs(resetMarkers) do result[#result+1]={record_no=number} end
        return result
    end,
    resetTestMarriage=function(ctx)
        if rejectWrite or resetMarkers[ctx.index] then return false end
        resetMarkers[ctx.index]=true
        prefs[ctx.aKey],prefs[ctx.bKey]=nil,nil
        return true
    end,
    initialize=function()
        local result = {}
        for character,worn in pairs(prefs) do result[#result+1]={character_id=character,worn=worn and 1 or 0} end
        local currentRows={}
        for _, row in ipairs(rows) do if not resetMarkers[row.record_no] then currentRows[#currentRows+1]=row end end
        return currentRows,result
    end,
    commit=function(ctx)
        assert(ctx.validate())
        if hook then hook() end
        if not ctx.validate() or (ctx.fee > 0 and not ctx.reserveFee()) then return false end
        local owner,remaining=ctx.reserveRing()
        if not owner or not ctx.validate() then return false end
        assert(remaining>=0 and ctx.ringItem:match('^rw_ring_'))
        if rejectWrite then return false end
        rows[#rows+1]={record_no=ctx.index,document=ctx.encoded,ring_id=ctx.ring,aKey=ctx.a.key,bKey=ctx.b.key,
            judge_key=ctx.judgeKey,announced=ctx.autoAnnouncement and 1 or 0,lastA=ctx.lastA,lastB=ctx.lastB}
        writes=writes+1
        return true
    end,
    setRing=function(key,worn) prefs[key]=worn; return true end,
    claimAnnouncement=function(index,judge)
        for _, row in ipairs(rows) do
            if row.record_no==index and row.judge_key==judge and row.announced==0 then row.announced=1;return true end
        end
        return false
    end
}
function GetCurrentResourceName()return 'registry_wedding' end
function LoadResourceFile()if legacy then return 'legacy' end end
function RegisterNetEvent(name,fn)events[name]=fn end
function RegisterCommand(name,fn)commands[name]=fn end
function AddEventHandler(name,fn)events[name]=fn end
function CreateThread(fn) end
function GetGameTimer()return now*1000 end
os.time=function()return now end
function IsPlayerAceAllowed(id,permission)
    if permission=='registry.wedding.testadmin' then return allowTestAdmin and id==1 end
    return id==3 or (id==7 and permission=='registry.wedding.judge')
end
function GetPlayerPed(id)return players[id] and id or 0 end
function GetEntityCoords(id)return players[id].where end
function GetPlayerRoutingBucket(id)return players[id].bucket end
function GetPlayers()local ids={} for id in pairs(players) do ids[#ids+1]=tostring(id) end return ids end
function TriggerClientEvent(event,id,...)messages[#messages+1]={event,id,...} end
local states={}
function Player(id) return {state={set=function(_,k,v,repl)
    assert(repl==true); states[id]=states[id] or {};states[id][k]=v
end}} end
local function new(id,first,last)
    local p={cash=2500,bank=4500,inv={},bucket=0,where=Wedding.Shop,space=true,first=first,last=last,name=first..' '..last}
    p.getIdentifier=function()return 'char:'..id end
    p.getName=function()return p.name end
    p.setName=function(n)p.name=n end
    p.set=function(k,v)assert(k=='lastName'); p.last=v end
    p.triggerEvent=function()end
    p.get=function(key)
        if key=='firstName' then return p.first end
        if key=='lastName' then return p.last end
        if key=='dateofbirth' then return p.dob end
    end
    p.getJob=function()return {name='test',grade=0} end
    p.getAccount=function(name)assert(name=='bank');return {money=p.bank} end
    p.removeAccountMoney=function(name,n)assert(name=='bank');p.bank=p.bank-n end
    p.addAccountMoney=function(name,n)assert(name=='bank');p.bank=p.bank+n end
    p.getInventoryItem=function(item)return {count=p.inv[item] or 0} end
    p.getMoney=function()return p.cash end
    p.canCarryItem=function()return p.space end
    p.removeMoney=function(n)p.cash=p.cash-n end
    p.addMoney=function(n)p.cash=p.cash+n end
    p.removeInventoryItem=function(item,n)
        if not p.rejectRemoval and (p.inv[item] or 0)>=n then p.inv[item]=p.inv[item]-n end
    end
    p.addInventoryItem=function(item,n) if not p.rejectItem then p.inv[item]=(p.inv[item] or 0)+n end end
    players[id]=p
    return p
end
local function fire(name,id,...)local prev=source;source=id;events['registry_wedding:'..name](...);source=prev end
local function screen(id,kind)
    for i=#messages,1,-1 do local m=messages[i]
        if m[1]=='registry_wedding:screen' and m[2]==id and (not kind or m[3]==kind) then return m[4],m[3] end
    end
end
local function count(name,id)
    local n=0
    for _,m in ipairs(messages) do if m[1]=='registry_wedding:'..name and m[2]==id then n=n+1 end end
    return n
end
local function noted(id,needle)
    for i=#messages,1,-1 do local m=messages[i]
        if m[1]=='registry_wedding:notice' and m[2]==id then return m[3]:find(needle,1,true)~=nil end
    end
end
local function act(id,kind,value)local d=assert(screen(id,kind),kind);fire('answer',id,d.id,d.step,value);return d end
local function advance()now=now+3 end
dofile('config.lua')
assert(loadfile('client.lua'));assert(loadfile('venue_client.lua'));assert(loadfile('fxmanifest.lua'))
assert(loadfile('persistence_server.lua'))
local a=new(1,'Bennet','Von Haus')
local b=new(2,'Adrian','Bell')
a.dob,b.dob='29/02/2000','1987-12-03'
local staff=new(3,'Morgan','Hale')
local outsider=new(4,'Alex','Lake')
local oldA,oldB=new(8,'Robin','Keen'),new(9,'Dana','Dest')
legacy={version=1,records={{aKey='char:8',bKey='char:9',
    document={number='RO-000001',first='Robin Keen',second='Dana Dest',ring='Rosée'}}}}
dofile('server.lua')
commands.heiratsurkunde(8);assert(screen(8,'certificate').number=='RO-000001')
assert(screen(8,'certificate').template=='skyline' and legacy.records[1].document.template==nil)
assert(screen(8,'certificate').signedA==nil and screen(8,'certificate').birthA==nil)
assert(states[8]['registry_wedding:ring']=='rose')
a.rejectItem=true;fire('buy',1,'gold');assert(a.cash==2500 and not a.inv.rw_ring_gold)
a.rejectItem=false;advance();b.space=false;fire('buy',2,'gold');assert(b.cash==2500)
b.space=true;advance();fire('buy',1,'gold');assert(a.cash==1000 and a.inv.rw_ring_gold==1)
advance();fire('buy',1,'gold');assert(a.cash==1000 and a.inv.rw_ring_gold==1)
advance();fire('buy',1,'rose');assert(a.cash==1000 and not a.inv.rw_ring_rose)
a.where,b.where,staff.where,outsider.where=Wedding.Chapel,Wedding.Chapel,Wedding.Chapel,Wedding.Chapel
commands.trauung(1);local select=assert(screen(1,'select'));assert(#select.people==3 and select.fee==2500 and select.payer==a.name)
b.bucket=1;fire('start',1,0,2);assert(not screen(2,'invite'));b.bucket=0
advance();fire('start',1,0,2);local invited=screen(2,'invite');assert(invited.ring=='Gold' and invited.fee==2500)
act(2,'invite','yes');assert(screen(1,'vow').who=='Bennet')
act(1,'vow','yes');assert(screen(2,'vow').order==2)
act(2,'vow','no');assert(writes==0 and a.inv.rw_ring_gold==1 and a.bank==4500)
advance();fire('start',1,0,2)
act(2,'invite','yes');local old=act(1,'vow','yes')
act(2,'vow','yes')
local round=act(1,'names','a');act(2,'names','b');assert(writes==0 and screen(1,'names').retry)
fire('answer',1,old.id,old.step,'yes');fire('answer',2,round.id,round.step,'a')
act(1,'names','b');assert(writes==0)
local signing=screen(2,'names')
hook=function()
    fire('cancel',2,signing.id);fire('answer',2,signing.id,signing.step,'b')
end
act(2,'names','b');hook=nil
assert(writes==1 and count('announcement',-1)==1 and count('ringExchange',1)==1)
local doc=assert(screen(1,'complete')).doc
assert(doc.number=='RO-000002' and doc.afterA=='Bennet Bell' and doc.afterB=='Adrian Bell' and doc.ring=='Gold')
assert(doc.place=='San Andreas' and doc.staff=='Standesamt, San Andreas')
assert(doc.dateTimestamp==now and doc.date==os.date('!%d.%m.%Y %H:%M UTC',now))
assert(doc.template=='skyline' and json.decode(rows[1].document).template=='skyline')
assert(doc.birthA=='29.02.2000' and doc.birthB=='03.12.1987')
assert(doc.issuer=='Department of Justice' and doc.signedA=='Bennet Bell' and doc.signedB=='Adrian Bell')
assert(doc.aKey==nil and doc.bKey==nil and doc.identifier==nil)
for _,message in ipairs(messages) do
    if message[1]=='registry_wedding:announcement' and message[2]==-1 then
        assert(message[3].title=='Standesamt San Andreas')
        assert(message[3].message=='Bennet Bell und Adrian Bell haben geheiratet. Glückwunsch!')
        assert(message[3].birthA==nil and message[3].birthB==nil and message[3].signedA==nil)
    end
end
assert(rows[1].lastA=='Bell' and rows[1].lastB=='Bell' and a.last=='Bell' and a.name=='Bennet Bell')
assert(a.inv.rw_ring_gold==0 and a.bank==2000 and b.bank==4500 and states[1]['registry_wedding:ring']=='gold')
commands.ehering(1);assert(states[1]['registry_wedding:ring']==nil and prefs['char:1']==false)
commands.heiratsurkunde(1);assert(screen(1,'certificate').number==doc.number)
commands.heiratsurkunde(4);assert(not screen(4,'certificate'))
dofile('server.lua');commands.heiratsurkunde(2);assert(screen(2,'certificate').number==doc.number)
assert(states[1]['registry_wedding:ring']==nil and states[2]['registry_wedding:ring']=='gold')
events['esx:playerLoaded'](1);assert(states[1]['registry_wedding:ring']==nil)
commands.ehering(1);assert(states[1]['registry_wedding:ring']=='gold')
commands.trauung(1);assert(noted(1,'bereits miteinander verheiratet'))
b.where=Wedding.Shop;advance();commands.trauung(1);assert(noted(1,'Du bist bereits verheiratet'))
advance();fire('start',4,0,1);assert(noted(4,'Bennet Bell ist bereits verheiratet'))
b.where=Wedding.Chapel
Wedding.NpcOfficiates=false
local bb=new(5,'Robin','Yu');bb.where=Wedding.Chapel;bb.inv.rw_ring_silver=1
local aa=new(6,'Charlie','Sato');aa.where=Wedding.Chapel
fire('start',4,5,6);assert(not screen(6,'invite'))
fire('start',3,5,6);act(6,'invite','yes');act(5,'vow','yes')
aa.where=Wedding.Shop;act(6,'vow','yes');assert(writes==1);aa.where=Wedding.Chapel
advance();fire('start',3,5,6);now=now+Wedding.ReplySeconds;act(6,'invite','yes');assert(writes==1)
advance();fire('start',3,5,6);act(6,'invite','yes');act(5,'vow','yes');act(6,'vow','yes')
act(5,'names','keep');rejectWrite=true;act(6,'names','keep');rejectWrite=false
assert(writes==1 and not screen(5,'complete') and bb.inv.rw_ring_silver==1 and bb.bank==4500 and count('announcement',-1)==1)

-- DOJ works outside the chapel, requires a judge and both parties' signatures.
assert(Wedding.JudgeEnabled==false)
advance();commands.dojtrauung(3);assert(noted(3,'nicht aktiviert'))
Wedding.JudgeEnabled=true
aa.where,bb.where,staff.where,outsider.where=Wedding.Shop,Wedding.Shop,Wedding.Shop,Wedding.Shop
local another=new(7,'Casey','Jones')
commands.dojtrauung(4);assert(noted(4,'berechtigter Richter'))
fire('start',4,5,6,nil,'doj');assert(not screen(4,'review'))
advance();commands.dojtrauung(3)
local judgeSelect=assert(screen(3,'select'))
assert(judgeSelect.mode=='doj' and judgeSelect.fee==1500 and judgeSelect.npc==false)
advance();fire('start',3,5,6,nil,'doj');local judgeInvite=screen(6,'invite')
assert(judgeInvite.mode=='doj' and judgeInvite.fee==1500 and judgeInvite.payer=='Robin Yu')
act(6,'invite','yes');act(5,'vow','yes');act(6,'vow','yes');act(5,'names','b');act(6,'names','b')
local review=assert(screen(3,'review'))
assert(review.afterA=='Robin Sato' and review.fee==1500 and bb.bank==4500 and writes==1)
fire('seal',5,review.id,review.step);fire('seal',3,review.id,review.step-1);assert(writes==1)
fire('seal',3,review.id,review.step);assert(writes==2 and bb.bank==3000 and aa.bank==4500 and bb.inv.rw_ring_silver==0)
local judgeDoc=assert(screen(3,'certificate'))
assert(judgeDoc.canAnnounce and judgeDoc.mode=='doj' and count('announcement',-1)==1)
assert(screen(5,'complete').doc.canAnnounce==nil)
fire('announce',4,judgeDoc.number);fire('announce',7,judgeDoc.number);assert(count('announcement',-1)==1)
fire('announce',3,judgeDoc.number);assert(count('announcement',-1)==2)
advance();commands.trauungsmeldung(3,{judgeDoc.number});assert(count('announcement',-1)==2)
dofile('server.lua');commands.trauungsmeldung(3,{judgeDoc.number});assert(count('announcement',-1)==2)
advance();fire('menu',5)
local menu=assert(screen(5,'hub'))
assert(menu.hasCertificate and menu.hasRing)
advance();fire('openCertificate',5)
assert(screen(5,'certificate').number==judgeDoc.number)
local worn=menu.ringWorn
advance();fire('toggleRing',5)
assert(screen(5,'hub').ringWorn==not worn)
commands.testscheidung(0,{'RO-000001','bestaetigen'});assert(not resetMarkers[1])
resetEnabled=1
commands.testscheidung(1,{'RO-000001','bestaetigen'});assert(not resetMarkers[1])
commands.testscheidung(0,{'RO-000001'});assert(not resetMarkers[1])
commands.testscheidung(0,{'RO-000001','bestaetigen'});assert(resetMarkers[1])
assert(states[8]['registry_wedding:ring']==nil and states[9]['registry_wedding:ring']==nil)
assert(legacy.records[1].document.number=='RO-000001')
advance();fire('menu',8);assert(not screen(8,'hub').hasCertificate)
local aBank, aName = a.bank,a.name
rejectWrite=true;commands.testscheidung(0,{doc.number,'bestaetigen'});rejectWrite=false
assert(not resetMarkers[2] and states[1]['registry_wedding:ring']=='gold')
commands.testscheidung(0,{doc.number,'bestaetigen'});assert(resetMarkers[2])
commands.testscheidung(0,{doc.number,'bestaetigen'});assert(resetMarkers[2])
assert(states[1]['registry_wedding:ring']==nil and states[2]['registry_wedding:ring']==nil and a.bank==aBank and a.name==aName)
assert(rows[1].record_no==2 and #rows==2)
Wedding.NpcOfficiates=true
a.bank=4500
dofile('server.lua')
assert(states[1]['registry_wedding:ring']==nil and states[8]['registry_wedding:ring']==nil)
advance();fire('menu',1);assert(not screen(1,'hub').hasCertificate and a.inv.rw_ring_gold==0)
a.inv.rw_ring_gold=2; b.inv.rw_ring_gold=1
advance();fire('menu',5);assert(screen(5,'hub').hasCertificate) -- other marriage untouched
advance();fire('start',1,0,2);act(2,'invite','yes');act(1,'vow','yes');act(2,'vow','yes');act(1,'names','keep');act(2,'names','keep')
local repeated=assert(screen(1,'complete')).doc
assert(repeated.number>judgeDoc.number and repeated.number~=doc.number and a.bank==2000)
assert(a.inv.rw_ring_gold==1 and b.inv.rw_ring_gold==1)
assert(states[1]['registry_wedding:ring']=='gold')
advance();commands.testscheidung(4,{})
assert(not screen(4,'adminMarriages') and noted(4,'Kein Admin-Zugriff'))
fire('adminMarriageSelect',4,repeated.number)
assert(not screen(4,'adminMarriageConfirm'))
allowTestAdmin=true
advance();commands.testscheidung(1,{})
local panel=assert(screen(1,'adminMarriages'))
assert(panel.total==2 and panel.entries[1].number==repeated.number and panel.entries[1].aKey==nil)
fire('adminMarriageSelect',1,repeated.number)
local selection=assert(screen(1,'adminMarriageConfirm'))
assert(selection.entry.number==repeated.number)
fire('adminMarriageConfirm',1,'not-a-matching-token')
fire('adminMarriageConfirm',4,selection.token)
assert(not resetMarkers[tonumber(repeated.number:sub(4))])
allowTestAdmin=false
fire('adminMarriageConfirm',1,selection.token)
assert(not resetMarkers[tonumber(repeated.number:sub(4))])
allowTestAdmin=true
fire('adminMarriageConfirm',1,selection.token)
assert(resetMarkers[tonumber(repeated.number:sub(4))])
assert(screen(1,'adminMarriages').total==1)
fire('adminMarriageConfirm',1,selection.token)
assert(screen(1,'adminMarriages').entries[1].number==judgeDoc.number)
print('PASS: admin list, permission check on list and confirm, wrong token, revoke, successful single reset and replay')
print('PASS: reset guard, legacy and SQL reset, preserved history, reload, repeat marriage with fresh number')
print('PASS: archive compatibility, rings, paid ceremony, rollback, ESX surnames, paired effects, married blocks, DOJ judge + once-only announcement.')


-- Ring choice comes from both inventories, never a client-provided fallback.
local left,right=new(10,'Mira','Vale'),new(11,'Eli','North')
left.dob,right.dob='29/02/1900',nil -- invalid non-leap day and missing DOB
left.where,right.where=Wedding.Chapel,Wedding.Chapel
local rose,gold,silver
for _,r in ipairs(Wedding.Rings) do
    if r.id=='rose' then rose=r elseif r.id=='gold' then gold=r elseif r.id=='silber' then silver=r end
end
assert(rose and gold and silver)
local writesBefore = writes
advance();fire('start',10,0,11,'rose')
assert(noted(10,'zuerst eine Ringschatulle') and not screen(11,'invite') and left.bank==4500)
right.inv[rose.item]=1
advance();fire('start',10,0,11,nil,'church','https://untrusted.invalid/template')
assert(noted(10,'Urkundenvorlage ist nicht verfügbar') and not screen(11,'invite') and left.bank==4500)
for _,id in ipairs({'klassisch','gold','rosen'}) do
    advance();fire('start',10,0,11,nil,'church',id)
    local preview=assert(screen(11,'invite'));assert(preview.template==id)
    fire('cancel',11,preview.id)
end
advance();fire('start',10,0,11,'gold')
local auto=assert(screen(11,'invite'));assert(auto.template=='skyline')
assert(auto.ringId=='rose' and auto.ring==rose.name and auto.ringMetal==rose.metal and auto.ringColor==rose.color)
assert(not screen(10,'ringChoice')); fire('cancel',11,auto.id)
assert(writes==writesBefore and left.bank==4500 and right.bank==4500)

left.inv[silver.item]=1
right.inv[silver.item]=1 -- identical models on both players are deduplicated
advance();fire('start',10,0,11,'silber')
local pick=assert(screen(10,'ringChoice'))
assert(pick.step==1 and #pick.rings==2 and pick.rings[1].id=='silber' and pick.rings[2].id=='rose')
assert(pick.rings[2].name==rose.name and pick.rings[2].metal==rose.metal and pick.rings[2].color==rose.color)
fire('answer',11,pick.id,pick.step,'rose')
fire('answer',10,pick.id,pick.step,'gold')
assert(screen(11,'invite').id==auto.id and left.bank==4500)
right.inv[rose.item]=nil
fire('answer',10,pick.id,pick.step,'rose')
local retry=assert(screen(10,'ringChoice'))
assert(retry.id==pick.id and retry.step>pick.step and #retry.rings==1 and retry.rings[1].id=='silber')
fire('answer',10,pick.id,pick.step,'silber') -- stale step is ignored
assert(screen(11,'invite').id==auto.id)
act(10,'ringChoice','silber');assert(screen(11,'invite').ringId=='silber')
act(11,'invite','no');assert(writes==writesBefore and left.bank==4500)

right.inv[rose.item]=1
advance();fire('start',10,0,11);act(10,'ringChoice','rose');act(11,'invite','yes');act(10,'vow','yes');act(11,'vow','yes')
act(10,'names','keep')
right.inv[rose.item]=nil -- having a different model cannot save this ceremony
act(11,'names','keep')
assert(writes==writesBefore and left.bank==4500 and not screen(10,'complete'))
right.inv[rose.item]=1
right.rejectRemoval=true
advance();fire('start',10,0,11);act(10,'ringChoice','rose');act(11,'invite','yes');act(10,'vow','yes');act(11,'vow','yes')
act(10,'names','keep');act(11,'names','keep')
assert(writes==writesBefore and left.bank==4500 and right.inv[rose.item]==1)
right.rejectRemoval=false
advance();fire('start',10,0,11,nil,'church','blueten')
assert(screen(10,'ringChoice').template=='blueten')
act(10,'ringChoice','rose')
local chosen=assert(screen(11,'invite'));assert(chosen.ringId=='rose' and chosen.ringColor==rose.color and chosen.template=='blueten')
act(11,'invite','yes');act(10,'vow','yes');act(11,'vow','yes');act(10,'names','keep');act(11,'names','keep')
local real=assert(screen(10,'complete')).doc
assert(writes==writesBefore+1 and rows[#rows].ring_id=='rose' and left.bank==2000 and right.bank==4500)
assert(real.ring==rose.name and real.ringId=='rose' and real.ringMetal==rose.metal and real.ringColor==rose.color)
assert(real.template=='blueten' and json.decode(rows[#rows].document).template=='blueten')
assert(real.issuer=='Department of Justice' and real.birthA==nil and real.birthB==nil)
assert(real.signedA=='Mira Vale' and real.signedB=='Eli North')
assert(states[10]['registry_wedding:ring']=='rose' and states[11]['registry_wedding:ring']=='rose')
assert(right.inv[rose.item]==0 and left.inv[silver.item]==1 and right.inv[silver.item]==1)
commands.ehering(11);assert(states[11]['registry_wedding:ring']==nil and right.inv[rose.item]==0)
advance();commands.ehering(11);assert(states[11]['registry_wedding:ring']=='rose' and right.inv[rose.item]==0)
dofile('server.lua')
assert(states[10]['registry_wedding:ring']=='rose' and states[11]['registry_wedding:ring']=='rose')
commands.heiratsurkunde(10);assert(screen(10,'certificate').template=='blueten')
print('PASS: authoritative ring choice; 0/1/several and distinct union, no old-client fallback, stale and forged input rejected, absent selected box aborts, actual rose ring saved and reloaded')
print('PASS: 5 certificate templates, unknown rejected, selected ID persisted/reloaded, immutable legacy Skyline fallback')
print('PASS: authoritative DOB normalization, invalid/missing omitted, both genuine signatures, issuer and no public DOB or CIT')

