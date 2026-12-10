local entries={}
local reject, dropped, reserved, failInventory=nil,false,false,false
MySQL={startTransaction=function(run)
    return run(function(sql,args)
        entries[#entries+1]={sql,args}
        if sql:find('FOR UPDATE',1,true) then
            return {{identifier='a',firstname='A',lastname='One',accounts_valid=1,inventory_valid=1},
                {identifier='b',firstname='B',lastname='Two',accounts_valid=1,inventory_valid=failInventory and 0 or 1}}
        end
        if sql:find('SET inventory',1,true) then
            assert(reserved and sql:find('JSON_REMOVE',1,true) and sql:find('JSON_SET',1,true))
            assert(args[1]==0 and args[2]=='$.rw_ring_gold' and args[3]==args[2] and args[4]==0 and args[5]=='b')
            dropped=(reject=='disconnect')
            return reject~='write'
        end
        return true
    end)
end,update={await=function(sql,args)
    assert(sql:find('SET inventory',1,true) and args[1]==2 and args[5]=='b')
    return 1
end}}
dofile('persistence_server.lua')
local ctx={a={key='a',first='A',last='One'},b={key='b',first='B',last='Two'},
    index=1,encoded='{}',lastA='One',lastB='Two',ring='gold',ringItem='rw_ring_gold',fee=2500,
    validate=function()return not dropped end,
    reserveFee=function()return 7500 end,
    reserveRing=function()
        assert(entries[#entries][1]:find('SET accounts',1,true))
        reserved=true; return 'b',0
    end}
assert(WeddingPersistence.commit(ctx))
assert(entries[1][1]:find('AS inventory_valid',1,true))
assert(entries[#entries][1]:find('SET inventory',1,true))
for _,mode in ipairs({'write','disconnect'}) do
    reject=mode; reserved=false; dropped=false
    assert(not WeddingPersistence.commit(ctx) and reserved)
end
reject=nil;dropped=false;failInventory=true
assert(not WeddingPersistence.commit(ctx))
ctx.ringItem='invalid.path'
assert(not WeddingPersistence.commit(ctx))
assert(not WeddingPersistence.resyncRingItem('b','invalid.path',2))
assert(WeddingPersistence.resyncRingItem('b','rw_ring_gold',2))
print('PASS: ESX inventory SQL targets only selected item; zero removes key; failed write and disconnect return rollback')
