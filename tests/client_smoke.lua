local events, nui, out, timers, messages, hooks = {}, {}, {}, {}, {}, {}
local currentFocus, stops
local commands,primaryKey,waypoint = {},nil,nil
function RegisterCommand(name,fn) commands[name]=fn end
function RegisterKeyMapping(_,_,_,key) primaryKey=key end
function IsPauseMenuActive() return false end
function IsNuiFocused() return currentFocus==true end
function PlayerPedId() return 1 end
function IsEntityDead() return false end
function SetNewWaypoint(x,y) waypoint={x,y} end
function RegisterNetEvent(name,fn) events[name]=fn end
function RegisterNUICallback(name,fn) nui[name]=fn end
function AddEventHandler(name,fn) hooks[name]=fn end
function SendNUIMessage(message) messages[#messages+1]=message end
function SetNuiFocus(hasFocus,cursor) assert(hasFocus==cursor); currentFocus=hasFocus end
function SetTimeout(ms,fn) assert(ms==5700); timers[#timers+1]=fn end
function TriggerServerEvent(...) out[#out+1]={...} end
function GetResourceState() return 'missing' end
function GetCurrentResourceName() return 'registry_wedding' end
Wedding={Shop={x=12,y=23,label='Juwelier'},Chapel={x=34,y=45,label='Kapelle'},Rings={{id='silber'},{id='rose'},{id='gold'}}}
local previewed
WeddingPresentation={preview=function(id) previewed=id; return true end,
    close=function() stops=(stops or 0)+1; previewed=nil end}
dofile('client.lua')
local function fire(name,...)
    source=65535; events['registry_wedding:'..name](...); source=nil
end
local function call(name,data)
    local response
    nui[name](data,function(result) response=result end)
    assert(response and type(response.ok)=='boolean')
    return response.ok
end
assert(not call('previewRing',{ring='rose'}))
assert(primaryKey==nil)
fire('screen','hub',{hasCertificate=false,hasRing=false})
assert(not call('action',{screen='hub',action='toggleRing'}))
assert(call('action',{screen='hub',action='gpsShop'}) and waypoint[1]==12 and waypoint[2]==23)
fire('screen','hub',{hasCertificate=true,hasRing=true,ringWorn=true})
assert(call('action',{screen='hub',action='newCeremony'}) and out[#out][1]=='registry_wedding:visit')
assert(call('action',{screen='hub',action='certificate'}) and out[#out][1]=='registry_wedding:openCertificate')
assert(call('action',{screen='hub',action='toggleRing'}) and out[#out][1]=='registry_wedding:toggleRing')
fire('screen','wait',{id='test-wait'})
assert(call('action',{screen='wait',action='confirmAbort',id='test-wait'}))
assert(messages[#messages].screen=='abort' and currentFocus)
assert(call('action',{screen='abort',action='close'}) and currentFocus)
assert(call('action',{screen='wait',action='confirmAbort',id='test-wait'}))
assert(not call('action',{screen='abort',action='abortWedding',id='wrong'}))
assert(call('action',{screen='abort',action='abortWedding',id='test-wait'}))
assert(out[#out][1]=='registry_wedding:cancel' and out[#out][2]=='test-wait')
fire('screen','shop',{})
assert(currentFocus and call('previewRing',{ring='rose'}) and previewed=='rose')
assert(not call('previewRing',{ring='not-a-ring'}))
assert(call('previewRing',{ring=false}) and not previewed and currentFocus)
assert(call('previewRing',{ring='gold'}))
assert(call('action',{screen='shop',action='buy',value='gold'}) and not previewed)
assert(out[#out][1]=='registry_wedding:buy' and out[#out][2]=='gold')
fire('announcement',{title='Standesamt San Andreas',message='Mustertext'})
assert(messages[#messages].statePost=='Mustertext' and messages[#messages].stateAuthority=='Standesamt San Andreas' and currentFocus)
fire('announcement',{title='Unbekannt',message='Mustertext 2'})
assert(messages[#messages].statePost=='Mustertext 2' and messages[#messages].stateAuthority=='Standesamt San Andreas' and currentFocus)
local lastAnnouncement = #messages
fire('announcement',{title='Standesamt San Andreas',message=('x'):rep(1025)})
assert(#messages==lastAnnouncement and currentFocus)
fire('screen','select',{mode='doj'})
assert(call('action',{screen='select',action='start',a=1,b=2,template='gold'}))
assert(out[#out][1]=='registry_wedding:start' and out[#out][2]==1 and out[#out][3]==2 and out[#out][5]=='doj' and out[#out][6]=='gold')
fire('screen','review',{id='session',step=8})
assert(not call('action',{screen='review',action='seal',id='stale',step=8}))
assert(call('action',{screen='review',action='seal',id='session',step=8}))
assert(out[#out][1]=='registry_wedding:seal' and out[#out][2]=='session' and out[#out][3]==8)
fire('screen','certificate',{number='RO-000003',canAnnounce=true})
assert(not call('action',{screen='certificate',action='announce',value='RO-000666'}))
assert(call('action',{screen='certificate',action='announce',value='RO-000003'}))
assert(out[#out][1]=='registry_wedding:announce' and out[#out][2]=='RO-000003')
fire('screen','complete',{doc={number='RO-000003'}})
assert(not currentFocus and messages[#messages].screen=='hide')
timers[#timers]()
assert(currentFocus and messages[#messages].screen=='complete')
fire('screen','complete',{doc={number='RO-000003'}})
fire('screen','shop',{})
timers[#timers]()
assert(currentFocus and messages[#messages].screen=='shop')
assert(call('dismiss',{screen='shop'}))
fire('screen','hub',{hasCertificate=false})
assert(call('dismiss',{screen='hub'}) and not currentFocus and messages[#messages].screen=='hide')
fire('screen','ringChoice',{id='ring-req',step=1})
assert(not call('dismiss',{screen='ringChoice',id='mismatch',step=1}))
assert(call('action',{screen='ringChoice',action='answer',id='ring-req',step=1,value='rose'}))
assert(out[#out][1]=='registry_wedding:answer' and out[#out][4]=='rose')
assert(call('dismiss',{screen='ringChoice',id='ring-req',step=1}) and not currentFocus)
assert(out[#out][1]=='registry_wedding:cancel' and out[#out][2]=='ring-req')
hooks.onClientResourceStop('registry_wedding')
assert(not currentFocus)
print('PASS: camera, safe routing, judge seal and notice controls, delayed completion, focus cleanup')
