
-- Stock ESX Legacy + oxmysql adapter. ModernV can replace this server-only
-- adapter without changing ceremony, presentation or FiveNet (not used).
-- Contract: initialize() returns rows, preferences; commit(ctx) is all-or-nothing
-- for the SQL writes; setRing(key, worn) persists one character's preference.
WeddingPersistence = {}
local A = WeddingPersistence

local weddingSchema = [[
CREATE TABLE IF NOT EXISTS registry_weddings (
  record_no INT UNSIGNED NOT NULL PRIMARY KEY,
  document LONGTEXT NOT NULL,
  ring_id VARCHAR(24) NOT NULL,
  judge_key VARCHAR(120) COLLATE utf8mb4_bin NOT NULL DEFAULT '',
  announced TINYINT(1) NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
]]
local memberSchema = [[
CREATE TABLE IF NOT EXISTS registry_wedding_members (
  character_id VARCHAR(120) COLLATE utf8mb4_bin NOT NULL PRIMARY KEY,
  record_no INT UNSIGNED NOT NULL,
  role_num TINYINT UNSIGNED NOT NULL,
  UNIQUE KEY registry_wedding_role (record_no, role_num),
  FOREIGN KEY (record_no) REFERENCES registry_weddings (record_no)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
]]
local preferenceSchema = [[
CREATE TABLE IF NOT EXISTS registry_wedding_ring_prefs (
  character_id VARCHAR(120) COLLATE utf8mb4_bin NOT NULL PRIMARY KEY,
  worn TINYINT(1) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
]]

-- Kept separately so prior SQL documents and immutable v1 JSON can remain intact.
local testResetSchema = [[
CREATE TABLE IF NOT EXISTS registry_wedding_test_resets (
  record_no INT UNSIGNED NOT NULL PRIMARY KEY,
  reset_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
]]
function A.resetRecords()
    assert(MySQL.query.await(testResetSchema), 'Registry reset schema unavailable')
    return MySQL.query.await('SELECT record_no FROM registry_wedding_test_resets')
end

function A.initialize()
    for _, q in ipairs({weddingSchema, memberSchema, preferenceSchema}) do
        assert(MySQL.query.await(q), 'Registry schema unavailable')
    end
    -- Fail closed on an incompatible identity schema, or on missing permission.
    assert(MySQL.query.await('SELECT identifier, firstname, lastname, accounts, inventory FROM users LIMIT 0'))
    return MySQL.query.await([[
        SELECT w.record_no, w.document, w.ring_id, w.judge_key, w.announced, a.character_id AS aKey, b.character_id AS bKey
        FROM registry_weddings w
        LEFT JOIN registry_wedding_members a ON a.record_no=w.record_no AND a.role_num=1
        LEFT JOIN registry_wedding_members b ON b.record_no=w.record_no AND b.role_num=2
        WHERE NOT EXISTS (SELECT 1 FROM registry_wedding_test_resets d WHERE d.record_no=w.record_no)
        ORDER BY w.record_no
    ]]), MySQL.query.await('SELECT character_id, worn FROM registry_wedding_ring_prefs')
end

local bankExpression = [[JSON_SET(
    CASE WHEN JSON_VALID(accounts) THEN
        CASE WHEN JSON_TYPE(accounts)='OBJECT' THEN accounts ELSE '{}' END
    ELSE '{}' END,
    '$.bank', CAST(? AS SIGNED))]]
local validAccounts = [[(
    accounts IS NULL OR CASE WHEN JSON_VALID(accounts) THEN
        JSON_TYPE(accounts)='OBJECT' OR (JSON_TYPE(accounts)='ARRAY' AND JSON_LENGTH(accounts)=0)
        ELSE FALSE END)]]

local validInventory = [[(
    inventory IS NULL OR CASE WHEN JSON_VALID(inventory) THEN
        JSON_TYPE(inventory)='OBJECT' OR (JSON_TYPE(inventory)='ARRAY' AND JSON_LENGTH(inventory)=0)
        ELSE FALSE END)]]
local inventoryObject = [[CASE WHEN JSON_VALID(inventory) THEN
    CASE WHEN JSON_TYPE(inventory)='OBJECT' THEN inventory ELSE '{}' END
    ELSE '{}' END]]
local inventoryItemSql = 'UPDATE users SET inventory=CASE WHEN ?=0 THEN JSON_REMOVE('
    .. inventoryObject .. ', ?) ELSE JSON_SET(' .. inventoryObject
    .. ', ?, CAST(? AS SIGNED)) END WHERE identifier=? AND ' .. validInventory
local function itemParams(key,item,count)
    if type(item) ~= 'string' or not item:match('^[a-zA-Z0-9_]+$')
        or type(count) ~= 'number' or count < 0 or count % 1 ~= 0 then return end
    local path = '$.' .. item
    return {count,path,path,count,key}
end

local function matches(row, p)
    return row and row.firstname == p.first and row.lastname == p.last
end

function A.commit(ctx)
    return MySQL.startTransaction(function(query)
        local found = query([[
            SELECT identifier, firstname, lastname, ]] .. validAccounts .. ' AS accounts_valid, ' .. validInventory .. [[ AS inventory_valid
            FROM users WHERE identifier IN (?,?)
            ORDER BY identifier FOR UPDATE
        ]], {ctx.a.key, ctx.b.key})
        if type(found) ~= 'table' or #found ~= 2 then return false end
        local byKey = {[found[1].identifier]=found[1], [found[2].identifier]=found[2]}
        if not matches(byKey[ctx.a.key], ctx.a) or not matches(byKey[ctx.b.key], ctx.b) then
            return false
        end
        if ctx.fee > 0 and tonumber(byKey[ctx.a.key].accounts_valid) ~= 1 then return false end
        -- Finish validation before reserving any money; failed SQL never creates a marriage.
        if not ctx.validate() then return false end
        if not query('INSERT INTO registry_weddings (record_no,document,ring_id,judge_key,announced) VALUES (?,?,?,?,?)',
            {ctx.index,ctx.encoded,ctx.ring,ctx.judgeKey or '',ctx.autoAnnouncement and 1 or 0}) then return false end
        if not query([[
            INSERT INTO registry_wedding_members (character_id,record_no,role_num)
            VALUES (?,?,1),(?,?,2)
        ]], {ctx.a.key,ctx.index,ctx.b.key,ctx.index}) then return false end
        if not query('UPDATE users SET lastname=? WHERE identifier=?',
            {ctx.lastA,ctx.a.key}) then return false end
        if not query('UPDATE users SET lastname=? WHERE identifier=?',
            {ctx.lastB,ctx.b.key}) then return false end
        if not ctx.validate() then return false end
        if ctx.fee > 0 then
            local balance = ctx.reserveFee()
            if balance == nil then return false end
            if not query('UPDATE users SET accounts=' .. bankExpression .. ' WHERE identifier=?',
                {balance,ctx.a.key}) then return false end
        end
        if not ctx.validate() then return false end
        local key, remaining = ctx.reserveRing()
        if not key or not byKey[key] or tonumber(byKey[key].inventory_valid) ~= 1 then return false end
        local params = itemParams(key,ctx.ringItem,remaining)
        if not params or not query(inventoryItemSql,params) then return false end
        -- If one of the participants left while the last statement ran, roll back.
        return ctx.validate()
    end) == true
end

-- ESX serializes accounts separately; reconcile potential autosaves which
-- took their snapshot while the users row was locked by the marriage transaction.
function A.resyncBank(key, balance)
    local result = MySQL.update.await('UPDATE users SET accounts=' .. bankExpression
        .. ' WHERE identifier=? AND ' .. validAccounts,{balance,key})
    return type(result) == 'number'
end

function A.resyncRingItem(key,item,count)
    local params = itemParams(key,item,count)
    return params ~= nil and type(MySQL.update.await(inventoryItemSql,params)) == 'number'
end

function A.setRing(key, worn)
    return type(MySQL.update.await([[
        INSERT INTO registry_wedding_ring_prefs (character_id,worn) VALUES (?,?)
        ON DUPLICATE KEY UPDATE worn=VALUES(worn)
    ]], {key,worn and 1 or 0})) == 'number'
end


-- Reset only active membership and wearing preferences. Never update character
-- names, accounts, inventory, source documents, or other weddings.
function A.resetTestMarriage(ctx)
    return MySQL.startTransaction(function(query)
        local old=query('SELECT character_id FROM registry_wedding_members WHERE record_no=? ORDER BY role_num FOR UPDATE',{ctx.index})
        if type(old)~='table' then return false end
        if ctx.legacy then
            if #old~=0 then return false end
        elseif #old~=2 or old[1].character_id~=ctx.aKey or old[2].character_id~=ctx.bKey then
            return false
        end
        local marker=query('INSERT INTO registry_wedding_test_resets (record_no) VALUES (?)',{ctx.index})
        if not marker or marker.affectedRows~=1 then return false end
        if not ctx.legacy then
            local removed=query('DELETE FROM registry_wedding_members WHERE record_no=?',{ctx.index})
            if not removed or removed.affectedRows~=2 then return false end
        end
        return not not query('DELETE FROM registry_wedding_ring_prefs WHERE character_id IN (?,?)',{ctx.aKey,ctx.bKey})
    end)==true
end

function A.claimAnnouncement(index, judgeKey)
    return MySQL.update.await([[
        UPDATE registry_weddings SET announced=1
        WHERE record_no=? AND judge_key=? AND announced=0
    ]], {index,judgeKey}) == 1
end
