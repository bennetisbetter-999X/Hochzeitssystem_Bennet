Wedding = {
    -- Für den lokalen Test übernimmt ein NPC die Zeremonie.
    -- false: nur ACE oder ein in RegistryJobs erlaubter Job startet für ein Paar.
    NpcOfficiates = true,
    Permission = 'registry.wedding.officiate',
    RegistryJobs = {},
    ReplySeconds = 120,
    RegistryFile = 'weddings.json',
    CeremonyFeeBank = 2500, -- Spielgeld; auf anderen Servern separat einstellen.
    JudgeEnabled = false, -- DOJ bleibt bis zur Einrichtung der Richterjobs aus.
    JudgeFeeBank = 1500,
    JudgePermission = 'registry.wedding.judge', -- standardmäßig niemandem gewährt
    JudgeJobs = {}, -- z.B. ['doj'] = 3, nur nach Abgleich mit der Server-Rollenstruktur
    JudgeOffice = nil, -- optional {x=...,y=...,z=...}; sonst Paar in der Nähe des Richters
    JudgePlaceLabel = 'Department of Justice, San Andreas',

    StateAnnouncement = true,
    CertificatePlace = 'San Andreas',
    Shop = { x = -383.32, y = 6046.728, z = 31.509, heading = 230.0,
        npc = 'a_m_y_business_02', label = 'Eheringe' },
    Chapel = { x = -1404.949, y = 2407.433, z = 27.863, heading = 70.0, props = false,
        npc = 'a_m_m_business_01', label = 'Standesamt, San Andreas' },
    UseDistance = 3.2,
    CeremonyRadius = 12.0,
    Rings = {
        { id = 'silber', item = 'rw_ring_silver', name = 'Silber', metal = 'Silber', legacyName = 'Sterling',
          color = '#adc2d0', cost = 750, description = 'Gebürstetes Silber mit einer feinen polierten Kante.' },
        { id = 'gold', item = 'rw_ring_gold', name = 'Gold', metal = 'Gold', legacyName = 'Aurora',
          color = '#d8ab64', cost = 1500, description = 'Ein warmer Goldton mit klassischer, glänzender Fassung.' },
        { id = 'rose', item = 'rw_ring_rose', name = 'Rosé', metal = 'Rosé', legacyName = 'Rosée',
          color = '#dc9f92', cost = 2200, description = 'Roségold mit einer schmalen, satinierten Linie.' }
    }
}
