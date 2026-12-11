-- Author      : generalwrex (Natop)
-- Create Date : 1/28/2022 9:30:08 AM
--
-- Update Date : 2023-04-16 Riotdog-GehennasEU: v2.5 - exporting bag items for bulk sim, fixes use of legacy APIs in libs and corrects link order (LibStub must come first).
-- Update Date : 2024-02-04 coolmodi(FelixPflaum) v2.6 - Added rune exporting and split the addon for classic/wotlk
-- Update Date : 2024-02-04 generalwrex (Natop on Old Blanchy) v2.6 - Minor fixes and version change
-- Update Date : 2025-07-03 Polynomix & generalwrex v2.7
-- Update Date : 2025-07-06 RaiN v2.8 - Added support for saving exported characters data in SavedVariables and added auto-save functionality.
-- Update Date : 2026-08-01 generalwrex - Added option to toggle the character pane button, changed button to wowsims icon

local addonName, Env = ...

local L = Env.L

local WowSimsExporter = LibStub("AceAddon-3.0"):NewAddon("WowSimsExporter", "AceConsole-3.0", "AceEvent-3.0", "AceHook-3.0", "AceComm-3.0")

local defaults = {
    profile = Env.SavedDataManager.defaults,
}

-- Events on every client that mean the character changed; flavors add their own.
local characterChangedEvents = {
    "PLAYER_EQUIPMENT_CHANGED",
    "CHARACTER_POINTS_CHANGED",
    "PLAYER_TALENT_UPDATE",
    "ENCHANT_SPELL_COMPLETED",
}

local options = {
    name = addonName,
    handler = WowSimsExporter,
    type = "group",
    args = {
        openExporterButton = {
            type = "execute",
            name = L["Open Exporter Window"],
            desc = L["Opens the exporter window"],
            func = function() WowSimsExporter:OpenWindow() end,
            order = 1,
            width = "full",
        },
        showCharacterButton = {
            type = "toggle",
            name = L["Show Character Pane Button"],
            desc = L["Show or hide the WowSims icon button on the character sheet."],
            get = function(info)
                -- Default to true
                if WowSimsExporter.db.profile.showCharacterButton == nil then
                    return true
                end
                return WowSimsExporter.db.profile.showCharacterButton
            end,
            set = function(info, value) 
                WowSimsExporter.db.profile.showCharacterButton = value
                -- show or hide
                if WSECharacterFrameButton then
                    if value then
                        WSECharacterFrameButton:Show()
                    else
                        WSECharacterFrameButton:Hide()
                    end
                end
            end,
            order = 2,
            width = "double",
        },
        showStartupMessage = {
            type = "toggle",
            name = L["Show Startup Message"],
            desc = L["Show or hide the initialization message in chat when the addon loads."],
            get = function(info)
                if WowSimsExporter.db.profile.showStartupMessage == nil then
                    return true
                end
                return WowSimsExporter.db.profile.showStartupMessage
            end,
            set = function(info, value)
                WowSimsExporter.db.profile.showStartupMessage = value
            end,
            order = 3,
            width = "double",
        },
        showMinimapButton = {
            type = "toggle",
            name = L["Show Minimap Button"],
            desc = L["Show the WowSims button on the edge of the minimap."],
            get = function(info)
                return WowSimsExporter.db.profile.minimapButton.show ~= false
            end,
            set = function(info, value)
                WowSimsExporter.db.profile.minimapButton.show = value
                Env.MinimapUI:Update()
            end,
            order = 4,
            width = "double",
        },
        showInAddonMenu = {
            type = "toggle",
            name = L["Show in the Addon Menu"],
            desc = L["Add WowSims Exporter to the addon drop-down menu by the minimap. Turning it off takes effect after a /reload."],
            hidden = function() return not AddonCompartmentFrame end,
            get = function(info)
                return WowSimsExporter.db.profile.addonMenu ~= false
            end,
            set = function(info, value)
                WowSimsExporter.db.profile.addonMenu = value
            end,
            order = 5,
            width = "double",
        },
    },
    
}

---Register an event, skipping events the client doesn't have (registering one of those throws).
---@param event string
---@param handler string
function WowSimsExporter:RegisterEventIfValid(event, handler)
    if C_EventUtils and C_EventUtils.IsEventValid and not C_EventUtils.IsEventValid(event) then
        return
    end
    self:RegisterEvent(event, handler)
end

function WowSimsExporter:OnInitialize()
    self.db = LibStub("AceDB-3.0"):New("WSEDB", defaults, true)

    LibStub("AceConfig-3.0"):RegisterOptionsTable("WowSimsExporter", options)
    self.optionsFrame, self.optionsCategoryID = LibStub("AceConfigDialog-3.0"):AddToBlizOptions("WowSimsExporter", "WowSimsExporter")

    local profiles = LibStub("AceDBOptions-3.0"):GetOptionsTable(self.db)
    LibStub("AceConfig-3.0"):RegisterOptionsTable("WowSimsExporter_Profiles", profiles)
    LibStub("AceConfigDialog-3.0"):AddToBlizOptions("WowSimsExporter_Profiles", L["Profiles"], "WowSimsExporter")

    -- Initialize the SavedDataManager
    Env.SavedDataManager:Initialize(self.db, self)

    self:RegisterChatCommand("wse", "OpenWindow")
    self:RegisterChatCommand("wowsimsexporter", "OpenWindow")
    self:RegisterChatCommand("wsexporter", "OpenWindow")

    -- Register events for automatic character saving
    self:RegisterEvent("PLAYER_ENTERING_WORLD", function (event, isInitialLogin, isReloadingUI)
        if isInitialLogin then
            for _, characterEvent in ipairs(characterChangedEvents) do
                self:RegisterEventIfValid(characterEvent, "OnCharacterChanged")
            end
            for _, characterEvent in ipairs(Env.Flavor.events) do
                self:RegisterEventIfValid(characterEvent, "OnCharacterChanged")
            end
        end
    end)

    if Env.Flavor.supportsInspect then
        self:SecureHook("InspectFrame_LoadUI", function()
            C_Timer.After(0.1, function()
                Env.UI:CreateInspectButton(function ()
                    self:CreateWindow(true, true)
                end)
                self:Unhook("InspectFrame_LoadUI")
            end)
        end)
        self:SecureHook("InspectUnit", function (unit)
            Env.inspectUnit=unit
            local name = UnitName(unit)
            if Env.profInspectTable[name] == nil then
                self:SendCommMessage("WSEProfession", "request", "WHISPER", name)
            end
        end)
        function self:OnCommReceived(prefix, text, sender, name)
            self:handleAddonMessage(prefix, text, sender, name)
        end
        self:RegisterComm("WSEProfession")
    end

    local showButton = self.db.profile.showCharacterButton
    if showButton == nil then showButton = true end

    Env.UI:CreateCharacterPanelButton(options.args.openExporterButton.func, showButton)

    -- Minimap button and the minimap's addon drop-down: click opens the exporter, right-click the options.
    Env.MinimapUI:Init(self.db.profile.minimapButton, self.db.profile.addonMenu ~= false, function(mouse)
        if mouse == "RightButton" then self:OpenWindow("options") else self:OpenWindow() end
    end)

    if self.db.profile.showStartupMessage ~= false then
        self:Print(L["%s %s Initialized. Commands:"]:format(addonName, Env.VERSION) .. "\n" ..
            L["/wse - Open window"] .. "\n" ..
            L["/wse export - Export character (auto-saves)"] .. "\n" ..
            L["Auto-save: %s"]:format(self.db.profile.autoSaveEnabled and L["ENABLED"] or L["DISABLED"]) .. "\n" ..
            "\124cff008000" .. L["Credits go to %s"]:format(Env.AUTHORS) .. "\124r")
    end

    if not Env.IS_CLIENT_SUPPORTED then
        self:Print(L["WARNING: Sim does not support your game version! Supported versions are:"] .. "\n" ..
            table.concat(Env.supportedClientNames, "\n"))
    end
end

function WowSimsExporter:handleAddonMessage(prefix, text, type, name)
    if text == "request" then
        local entry = Env.CreateProfessionEntry(false)
        local msg = ""
        for _, prof in pairs(entry) do
            msg = msg..prof.name.."="..prof.level..", "
        end
        self:SendCommMessage("WSEProfession", msg, "WHISPER", name)
    else -- received professions info
        local entry = {}
        for k, v in text:gmatch("(%w+)=(%w+)") do
            table.insert(entry, {
                name = k,
                level = tonumber(v),
            })
        end
        Env.AddInspectedProfessions(name, entry)
    end
end

function WowSimsExporter:OpenWindow(input)
    if not input or input:trim() == "" then
        self:CreateWindow(false, false)
    elseif (input == "export") then
        self:CreateWindow(true, false)
    elseif (input == "options") then
        if InterfaceOptionsFrame_OpenToCategory then
            InterfaceOptionsFrame_OpenToCategory(self.optionsFrame)
            InterfaceOptionsFrame_OpenToCategory(self.optionsFrame)
        else
            Settings.OpenToCategory(self.optionsCategoryID or self.optionsFrame.name)
        end
    end
end

local function GenerateOutput(character, isInspect, exportBags)
    character:FillForExport(isInspect)
    local jsonExport = Env.JSONEncode(character)
    
    if not isInspect and character.level == GetMaxPlayerLevel() then
        -- Automatically save to database using SavedDataManager
        Env.SavedDataManager:SaveCharacterData(jsonExport)
    end

    return jsonExport
end

local function GenerateOutputBags()
    local equipmentSpecBags = Env.CreateEquipmentSpec()
    equipmentSpecBags:FillFromBagItems()
    if Env.IsBankOpen() then
        DEFAULT_CHAT_FRAME:AddMessage("[|cffFFFF00WowSimsExporter|r] " .. L["Exported %d items from bags and bank."]:format(#
            equipmentSpecBags.items))
    else
        DEFAULT_CHAT_FRAME:AddMessage("[|cffFFFF00WowSimsExporter|r] " .. L["Exported %d items from bags."]:format(#
            equipmentSpecBags.items) .. " " .. L["Open your bank first to include bank items."])
    end
    return Env.JSONEncode(equipmentSpecBags)
end

function WowSimsExporter:CreateWindow(generate, isInspect)
    local character = Env.CreateCharacter()
    local unit = isInspect and Env.inspectUnit or "player"
    local simPath = character:SetUnit(unit)
    local classIsSupported = table.contains(Env.Flavor.classes, character.class)
    local linkToSim = Env.Flavor.prelink .. simPath
    local cnLinkToSim = Env.Flavor.cnPrelink and Env.Flavor.cnPrelink .. simPath

    Env.UI:CreateMainWindow(classIsSupported, linkToSim, cnLinkToSim)
    if not classIsSupported then return end
    if generate then Env.UI:SetOutput(GenerateOutput(character, isInspect)) end
end

-- Slot order of an export's gear (the same as ExportStructures/EquipmentSpec.lua).
local gearSlots = {
    INVSLOT_HEAD, INVSLOT_NECK, INVSLOT_SHOULDER, INVSLOT_BACK, INVSLOT_CHEST, INVSLOT_WRIST,
    INVSLOT_HAND, INVSLOT_WAIST, INVSLOT_LEGS, INVSLOT_FEET, INVSLOT_FINGER1, INVSLOT_FINGER2,
    INVSLOT_TRINKET1, INVSLOT_TRINKET2, INVSLOT_MAINHAND, INVSLOT_OFFHAND, INVSLOT_RANGED,
}

---Open the window with an export of your character wearing other gear, without equipping anything:
---talents, professions and the rest are yours, the gear is the given set. WoWSims Gear Sync uses this
---for its Export button. Not saved to the saved characters (it isn't what you wear).
---With info, the export is that character instead of you (someone else's shared set, or a plan):
---only the fields given replace yours. See CharacterMeta:ApplyInfo.
---@param items table<integer, table> [slotId] = { id, enchant, gems = { ... }, link }
---@param info table|nil { name ("Name-Realm"), realm, level, race (ID or file name), faction, talents, professions }
---@return boolean ok false when your class isn't supported
function WowSimsExporter:ExportGear(items, info)
    local character = Env.CreateCharacter()
    local simPath = character:SetUnit("player")
    local classIsSupported = table.contains(Env.Flavor.classes, character.class)
    if classIsSupported then
        character:FillForExport(false)
        character:ApplyInfo(info)
        if info and info.talents then
            local _, path = Env.GetSpecFromTalents(character.class, character.talents)
            if path ~= "" then simPath = path end
        end
    end
    Env.UI:CreateMainWindow(classIsSupported, Env.Flavor.prelink .. simPath, Env.Flavor.cnPrelink and Env.Flavor.cnPrelink .. simPath)
    if not classIsSupported then return false end
    local gear = Env.CreateEquipmentSpec()
    for itemIndex, slotId in ipairs(gearSlots) do
        local item = items and items[slotId]
        local id = item and tonumber(item.id)
        if id then
            -- The item's own link when there is one (it carries everything), else one made from the numbers.
            local link = type(item.link) == "string" and item.link:find("item:") and item.link
            if not link then
                local gems = item.gems or {}
                link = ("item:%d:%d:%d:%d:%d:%d"):format(id, tonumber(item.enchant) or 0, gems[1] or 0, gems[2] or 0, gems[3] or 0, gems[4] or 0)
            end
            local itemSpec = Env.CreateItemSpec()
            itemSpec:FillFromItemLink(link)
            gear.items[itemIndex] = itemSpec
        end
    end
    character.gear = gear
    Env.UI:SetOutput(Env.JSONEncode(character))
    return true
end

Env.UI:SetOutputGenerator(function()
    local character = Env.CreateCharacter()
    character:SetUnit("player")
    local output = GenerateOutput(character, false)
    return output
end)

Env.UI:SetOutputGeneratorBags(function()
    local character = Env.CreateCharacter()
    character:SetUnit("player")
    local output = GenerateOutputBags()
    return output
end)

-- Wrapper functions that delegate to SavedDataManager
-- All saved data functionality has been moved to SavedDataManager.lua for better organization
function WowSimsExporter:SaveCharacterData(characterData, characterName, isAutoSave)
    return Env.SavedDataManager:SaveCharacterData(characterData, characterName, isAutoSave)
end

function WowSimsExporter:OnCharacterChanged(event, ...)
    Env.SavedDataManager:OnCharacterChanged(event)
end
