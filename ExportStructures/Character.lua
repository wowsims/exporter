-- A Character is the base table that gets exported and holds all needed data.

local Env = select(2, ...)

-- The metatable for a Character.
local CharacterMeta = {
    version     = "",
    flavor      = "",
    unit        = "",
    id          = 0,
    name        = "",
    realm       = "",
    race        = "",
    class       = "",
    level       = 0,
    talents     = "",
    professions = {},
    spec        = "",
    gear        = {},
    glyphs      = {},
}
CharacterMeta.__index = CharacterMeta

-- Another addon may pass a profession as the game shows it, in the game's language. The sim reads
-- English names and rejects the whole import over one it can't read, so a name that is neither a
-- profession in the game's language nor in English (a secondary skill such as Cooking) gives nil.
local function englishProfessionName(name)
    if type(name) ~= "string" or name == "" then return nil end
    local localized = Env.professionNames[name]
    if localized then return localized.engName end
    for _, engName in pairs(Env.professionEngNameBySkillLine) do
        if engName == name then return name end
    end
    return nil
end

-- WoW Forever's Skyborne: the sim has one race per faction, "High Order Skyborne" (Alliance) and
-- "Windshaper Skyborne" (Horde). The game may report just "Skyborne", so pick by faction.
local function getForeverSkyborneRace(englishRace, localizedRace, faction)
    local names = ((englishRace or "") .. " " .. (localizedRace or "")):lower()
    if not names:find("skyborne") then return nil end
    local compact = names:gsub("[%s_%-]", "")
    if compact:find("highorder") then return "HighOrderSkyborne" end
    if compact:find("windshaper") then return "WindshaperSkyborne" end
    if faction == "Horde" then return "WindshaperSkyborne" end
    if faction == "Alliance" then return "HighOrderSkyborne" end
    return nil
end

---The sim's race name from the game's race file name ("Scourge" -> "Undead").
---@param englishRace string The race's file name, e.g. "Scourge"
---@param localizedRace string|nil The race's shown name, e.g. "High Order Skyborne"
---@param faction string|nil "Alliance" or "Horde"
local function raceForSim(englishRace, localizedRace, faction)
    if Env.IS_FOREVER then
        local skyborne = getForeverSkyborneRace(englishRace, localizedRace, faction)
        if skyborne then return skyborne end
    end
    if englishRace == "Pandaren" then
        return englishRace.." ("..(faction or "?"):sub(1,1)..")"
    end
    return englishRace:gsub("Scourge", "Undead") -- hack? lol
end

---Prevent adding keys that are not defined in the metatable.
---@param self table
---@param key any The key that is being added.
---@param value any The value that is being added.
function CharacterMeta.__newindex(self, key, value)
    assert(self[key], "Tried to add invalid key to Character!")
    rawset(self, key, value)
end

---Fill all data for unit.
---@param unit "player"|"target" Target unit. "target" would need to be inspect target.
---@return string simPath The path of the unit's spec page on the sim, from the same Env.GetSpec call.
function CharacterMeta:SetUnit(unit)
    local name, realm = UnitFullName(unit)
    self.id = UnitGUID(unit)
    local _, englishClass, _, englishRace, _, _, guidRealm = GetPlayerInfoByGUID(self.id)
    if Env.IS_FOREVER then
        -- Forever: UnitFullName gives first name and surname ("Archmage", "Naage"), not the realm.
        name = realm and realm ~= "" and (name .. " " .. realm) or name
        realm = guidRealm
        if not realm or realm == "" then realm = GetNormalizedRealmName and GetNormalizedRealmName() end
        if not realm or realm == "" then realm = GetRealmName() end
    end

    self.version = Env.VERSION
    self.flavor = Env.Flavor.name
    self.unit = unit
    self.name = name
    self.realm = realm
    self.race = raceForSim(englishRace, UnitRace and UnitRace(unit), UnitFactionGroup(unit))
    self.class = englishClass:lower()
    self.level = UnitLevel(unit)
    local simPath
    self.spec, simPath = Env.GetSpec(unit)
    return simPath
end

---Fill remaining data needed for export.
function CharacterMeta:FillForExport(isInspect)
    assert(self.unit, "Unit was not yet set!")
    local flavor = Env.Flavor
    self.talents = flavor.CreateTalentString(isInspect)

    local equipmentSet = Env.CreateEquipmentSpec()
    equipmentSet:UpdateEquippedItems(self.unit)
    self.gear = equipmentSet

    local professions = Env.CreateProfessionEntry(isInspect)
    if isInspect and #professions == 0 and flavor.InferProfessions then
        professions = flavor.InferProfessions(equipmentSet)
    end
    self.professions = professions

    if flavor.CreateGlyphEntry then
        self.glyphs = flavor.CreateGlyphEntry(isInspect)
    end
end

---Make this character someone else, or a plan: only the fields given change. For exporting a gear
---set that came with its owner's character (WoWSims Gear Sync), so the sim gets theirs, not yours.
---@param info table { name, realm, level, race (race ID or file name), faction, talents, professions }
function CharacterMeta:ApplyInfo(info)
    if type(info) ~= "table" then return end
    if type(info.name) == "string" and info.name ~= "" then
        local name, realm = info.name:match("^(.-)%-(.+)$")
        self.name = name or info.name
        self.realm = info.realm or realm or self.realm
        self.id = ""
        self.professions = {}
    end
    if tonumber(info.level) then self.level = tonumber(info.level) end
    local race = info.race
    if race then
        local faction = info.faction or UnitFactionGroup("player")
        local localized
        if tonumber(race) and C_CreatureInfo and C_CreatureInfo.GetRaceInfo then
            local raceInfo = C_CreatureInfo.GetRaceInfo(tonumber(race))
            race, localized = raceInfo and raceInfo.clientFileString, raceInfo and raceInfo.raceName
        end
        if type(race) == "string" and race ~= "" then self.race = raceForSim(race, localized, faction) end
    end
    if type(info.talents) == "string" and info.talents ~= "" then
        self.talents = info.talents
        local spec = Env.GetSpecFromTalents(self.class, info.talents)
        if spec ~= "" then self.spec = spec end
    end
    if type(info.professions) == "table" then
        -- A name with no level (plans from wowsims.com only have names) keeps the level this
        -- character has in it, so your own sets don't export your professions at 0.
        local known = {}
        for _, profession in ipairs(self.professions or {}) do known[profession.name] = profession.level end
        local professions = {}
        for _, profession in ipairs(info.professions) do
            local name, level = profession, nil
            if type(profession) == "table" then name, level = profession.name, tonumber(profession.level) end
            name = englishProfessionName(name)
            if name then
                if not level or level == 0 then level = known[name] or 0 end
                table.insert(professions, { name = name, level = level })
            end
        end
        self.professions = professions
    end
end

local function CreateCharacter()
    local character = setmetatable({}, CharacterMeta)
    return character
end

Env.CreateCharacter = CreateCharacter
