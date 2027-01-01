local Env = select(2, ...)

local AceGUI = LibStub("AceGUI-3.0")
local L = Env.L

local UI = {}

local _frame
local _jsonbox
local _outputGenerator
local _outputGeneratorBags

local function OnClose(frame)
    AceGUI:Release(frame)
    _frame = nil
    _jsonbox = nil
end

local function CreateCopyDialog(text)
    local frame = AceGUI:Create("Frame")
    frame:SetTitle(L["WSE Copy Dialog"])
    frame:SetStatusText(L["Use CTRL+C to copy link"])
    frame:SetLayout("Flow")
    frame:SetWidth(400)
    frame:SetHeight(100)
    frame:SetCallback("OnClose", function(widget)
        AceGUI:Release(widget)
    end)

    local editbox = AceGUI:Create("EditBox")
    editbox:SetText(text)
    editbox:SetFullWidth(true)
    editbox:DisableButton(true)
    editbox:SetFocus()
    editbox:HighlightText()
    frame:AddChild(editbox)
end

---Create/show the main window.
---@param classIsSupported boolean If false then show class not supported info instead of export stuff.
---@param simLink string The URL to the (class/spec) sim to display.
---@param cnSimLink string|nil The same page on the China mirror, shown next to simLink on zhCN clients.
function UI:CreateMainWindow(classIsSupported, simLink, cnSimLink)
    if _frame then return end

    local frame = AceGUI:Create("Frame")
    frame:SetCallback("OnClose", OnClose)
    frame:SetTitle("WowSimsExporter " .. Env.VERSION .. "")
    frame:SetStatusText(L["Click 'Generate Data' to generate exportable data"])
    frame:SetLayout("Fill")

    -- Add the frame as a global variable under the name `WowSimsExporter`
    _G["WowSimsExporter"] = frame.frame
    -- Register the global variable `WowSimsExporter` as a "special frame"
    -- so that it is closed when the escape key is pressed.
    tinsert(UISpecialFrames, "WowSimsExporter")

    _frame = frame

    local tabGroup = AceGUI:Create("TabGroup")
    tabGroup:SetFullWidth(true)
    tabGroup:SetFullHeight(true)
    tabGroup:SetLayout("Flow")
    local tabs = {
        { text = L["Main"], value = "main" },
        { text = L["Saved Data"], value = "saveddata" },
    }
    -- WoW Forever: an About tab that tells about the companion addon WoWSims Gear Sync.
    if Env.IS_FOREVER then
        table.insert(tabs, { text = L["About"], value = "about" })
    end
    tabGroup:SetTabs(tabs)

    local function CreateMainTab(container)
        local icon = AceGUI:Create("Icon")
        icon:SetImage("Interface\\AddOns\\wowsimsexporter\\Skins\\wowsims.tga")
        icon:SetImageSize(32, 32)
        icon:SetFullWidth(true)
        container:AddChild(icon)

        local label = AceGUI:Create("Label")
        label:SetFullWidth(true)
        container:AddChild(label)

        if not classIsSupported then
            local classNames = {}
            for i, class in ipairs(Env.Flavor.classes) do
                classNames[i] = LOCALIZED_CLASS_NAMES_MALE[class:upper()] or class
            end
            label:SetText(L["Your character's class is currently unsupported. The supported classes are currently:"] .. "\n" ..
                table.concat(classNames, "\n"))
            return
        end

        label:SetText(L["MAIN_INSTRUCTIONS"])

        local function AddLinkLabel(text, link)
            local ilabel = AceGUI:Create("InteractiveLabel")
            ilabel:SetText(text .. "\r\n")
            ilabel:SetFullWidth(true)
            ilabel:SetCallback("OnClick", function()
                CreateCopyDialog(link)
            end)
            container:AddChild(ilabel)
        end

        if simLink and cnSimLink and Env.LOCALE == "zhCN" then
            AddLinkLabel(L["International site - click to copy: %s"]:format(simLink), simLink)
            AddLinkLabel(L["China site - click to copy: %s"]:format(cnSimLink), cnSimLink)
        elseif simLink then
            AddLinkLabel(L["Click to copy: %s"]:format(simLink), simLink)
        end

        local button = AceGUI:Create("Button")
        button:SetText(L["Generate Data (Equipped Only)"])
        button:SetWidth(300)
        button:SetCallback("OnClick", function()
            if _outputGenerator then
                UI:SetOutput(_outputGenerator())
            end
        end)
        container:AddChild(button)

        local extraButton = AceGUI:Create("Button")
        extraButton:SetText(L["Combinations: Export Bag Items"])
        extraButton:SetWidth(300)
        extraButton:SetCallback("OnClick", function()
            if _outputGeneratorBags then
                UI:SetOutput(_outputGeneratorBags())
            end
        end)
        container:AddChild(extraButton)

        local jsonbox = AceGUI:Create("MultiLineEditBox")
        jsonbox:SetLabel(L["Copy and paste into the websites importer!"])
        jsonbox:SetFullWidth(true)
        jsonbox:SetFullHeight(true)
        jsonbox:DisableButton(true)
        if jsonbox.editBox then
            jsonbox.editBox:SetScript("OnEscapePressed", function(self)
                OnClose(frame)
            end)
        end
        container:AddChild(jsonbox)

        _jsonbox = jsonbox
    end

    local function CreateSavedDataTab(container)
        local scrollFrame = AceGUI:Create("ScrollFrame")
        scrollFrame:SetFullWidth(true)
        scrollFrame:SetFullHeight(true)
        scrollFrame:SetLayout("Flow")
        container:AddChild(scrollFrame)

        local label = AceGUI:Create("Label")
        label:SetText(L["Saved Character Data Management"])
        label:SetFontObject(GameFontNormalLarge)
        label:SetFullWidth(true)
        scrollFrame:AddChild(label)

        local autoSaveGroup = AceGUI:Create("InlineGroup")
        autoSaveGroup:SetTitle(L["Auto-Save Settings"])
        autoSaveGroup:SetFullWidth(true)
        autoSaveGroup:SetLayout("Flow")
        scrollFrame:AddChild(autoSaveGroup)

        local autoSaveCheckbox = AceGUI:Create("CheckBox")
        autoSaveCheckbox:SetLabel(L["Enable Auto-Save"])
        autoSaveCheckbox:SetValue(Env.SavedDataManager.db and Env.SavedDataManager.db.profile.autoSaveEnabled or false)
        autoSaveCheckbox:SetCallback("OnValueChanged", function(widget, event, value)
            if Env.SavedDataManager.db then
                Env.SavedDataManager.db.profile.autoSaveEnabled = value
                local msg = value and L["Auto-save enabled."] or L["Auto-save disabled."]
                DEFAULT_CHAT_FRAME:AddMessage("[WowSimsExporter] " .. msg)
            end
        end)
        autoSaveGroup:AddChild(autoSaveCheckbox)

        local messagesCheckbox = AceGUI:Create("CheckBox")
        messagesCheckbox:SetLabel(L["Show Auto-Save Messages"])
        messagesCheckbox:SetValue(Env.SavedDataManager.db and Env.SavedDataManager.db.profile.showAutoSaveMessages or false)
        messagesCheckbox:SetCallback("OnValueChanged", function(widget, event, value)
            if Env.SavedDataManager.db then
                Env.SavedDataManager.db.profile.showAutoSaveMessages = value
                local msg = value and L["Auto-save messages enabled."] or L["Auto-save messages disabled."]
                DEFAULT_CHAT_FRAME:AddMessage("[WowSimsExporter] " .. msg)
            end
        end)
        autoSaveGroup:AddChild(messagesCheckbox)

        local savedCharsGroup = AceGUI:Create("InlineGroup")
        savedCharsGroup:SetTitle(L["Saved Characters"])
        savedCharsGroup:SetFullWidth(true)
        savedCharsGroup:SetLayout("list")
        scrollFrame:AddChild(savedCharsGroup)

        local function RefreshSavedCharsList()
            savedCharsGroup:ReleaseChildren()
            
            local savedChars = Env.SavedDataManager:GetSavedCharacters()
            
            if #savedChars == 0 then
                local noDataLabel = AceGUI:Create("Label")
                noDataLabel:SetText(L["No saved characters found."])
                noDataLabel:SetFullWidth(true)
                savedCharsGroup:AddChild(noDataLabel)
                return
            end

            for i, charData in ipairs(savedChars) do
                local charGroup = AceGUI:Create("InlineGroup")
                charGroup:SetTitle(charData.name)
                charGroup:SetFullWidth(true)
                charGroup:SetLayout("Flow")
                savedCharsGroup:AddChild(charGroup)

                local infoLabel = AceGUI:Create("Label")
                infoLabel:SetText(L["Saved: %s"]:format(charData.dateString))
                infoLabel:SetWidth(200)
                charGroup:AddChild(infoLabel)

                local exportButton = AceGUI:Create("Button")
                exportButton:SetText(L["Export"])
                exportButton:SetWidth(80)
                exportButton:SetCallback("OnClick", function()
                    tabGroup:SelectTab("main")
                    UI:SetOutput(charData.data)
                end)
                charGroup:AddChild(exportButton)

                local deleteButton = AceGUI:Create("Button")
                deleteButton:SetText(L["Delete"])
                deleteButton:SetWidth(80)
                deleteButton:SetCallback("OnClick", function()
                    Env.SavedDataManager:DeleteSavedCharacter(i)
                    RefreshSavedCharsList()
                end)
                charGroup:AddChild(deleteButton)
            end
        end

        RefreshSavedCharsList()
    end

    -- About (WoW Forever): what the exporter is, links (click to copy), commands, credits,
    -- and the optional companion addon WoWSims Gear Sync (a button opens it when it's loaded).
    local ABOUT_LINKS = {
        { label = L["The simulator"], url = simLink or "https://www.wowsims.com" },
        { label = L["Source code and bug reports (GitHub)"], url = "https://github.com/wowsims/exporter" },
        { label = L["Chat with us (WowSims Discord)"], url = "https://discord.gg/N9ZgAMXQ3p" },
    }

    local function CreateAboutTab(container)
        local scroll = AceGUI:Create("ScrollFrame")
        scroll:SetFullWidth(true)
        scroll:SetFullHeight(true)
        scroll:SetLayout("Flow")
        container:AddChild(scroll)

        local function Heading(text)
            local label = AceGUI:Create("Label")
            label:SetText("\n" .. text)
            label:SetFontObject(GameFontNormalLarge)
            label:SetFullWidth(true)
            scroll:AddChild(label)
        end
        local function Text(text)
            local label = AceGUI:Create("Label")
            label:SetText(text)
            label:SetFullWidth(true)
            scroll:AddChild(label)
        end

        local icon = AceGUI:Create("Icon")
        icon:SetImage("Interface\\AddOns\\wowsimsexporter\\Skins\\wowsims.tga")
        icon:SetImageSize(32, 32)
        icon:SetWidth(44)
        scroll:AddChild(icon)
        local title = AceGUI:Create("Label")
        title:SetText("WowSimsExporter " .. tostring(Env.VERSION))
        title:SetFontObject(GameFontNormalLarge)
        title:SetWidth(360)
        scroll:AddChild(title)
        Text(L["Exports your character so you can sim it on wowsims.com."])

        Heading(L["Links"])
        Text("|cff9d9d9d" .. L["Click a link to copy it."] .. "|r")
        for _, link in ipairs(ABOUT_LINKS) do
            local label = AceGUI:Create("InteractiveLabel")
            label:SetText("|cff00ccff" .. link.label .. "|r  |cff9d9d9d" .. link.url .. "|r")
            label:SetFullWidth(true)
            label:SetCallback("OnClick", function() CreateCopyDialog(link.url) end)
            scroll:AddChild(label)
        end

        Heading(L["Commands"])
        Text(L["/wse - Open window"] .. "\n" .. L["/wse export - Export character (auto-saves)"] .. "\n" .. L["/wse options - Open settings"])

        Heading(L["Made by"])
        Text(tostring(Env.AUTHORS or ""))

        Heading(L["WoWSims Gear Sync"])
        Text(L["Companion addon: WoWSims Gear Sync brings the gear you plan on the site back into the game (gear sets, equip, what you still need)."])
        local gearSync = _G.WowSimsGearSync
        if type(gearSync) == "table" and type(gearSync.Open) == "function" then
            local open = AceGUI:Create("Button")
            open:SetText(L["Open WoWSims Gear Sync"])
            open:SetWidth(220)
            open:SetCallback("OnClick", function()
                pcall(gearSync.Open)
            end)
            scroll:AddChild(open)
        else
            Text("|cff9d9d9d" .. L["Not installed. It's optional: the exporter works the same without it."] .. "|r")
        end
    end

    tabGroup:SetCallback("OnGroupSelected", function(self, event, group)
        self:ReleaseChildren()
        if group == "main" then
            CreateMainTab(self)
        elseif group == "saveddata" then
            CreateSavedDataTab(self)
        elseif group == "about" then
            CreateAboutTab(self)
        end
    end)

    frame:AddChild(tabGroup)
    tabGroup:SelectTab("main")
end

---Create a button on the character panel that will call the provided function
---@param onClick fun()
function UI:CreateCharacterPanelButton(onClick, showInitially)

    local openButton = CreateFrame("Button", "WSECharacterFrameButton", CharacterFrame, "UIPanelButtonTemplate")
    openButton:SetSize(30, 30)
    

    -- statement to hide the button
    if showInitially then
        openButton:Show()
    else
        openButton:Hide()
    end
    
    local point, relativeTo, relativePoint, x, y = unpack(Env.Flavor.characterButtonPoint)
    openButton:SetPoint(point, _G[relativeTo], relativePoint, x, y)
    
    openButton:SetFrameLevel(CharacterFrame:GetFrameLevel() + 10)
    openButton:SetText("WowSims")
    openButton:SetSize(openButton:GetTextWidth() + 15, openButton:GetTextHeight() + 10)
    openButton:SetScript("OnClick", function(self)
        onClick()
    end)
    openButton:RegisterForClicks("AnyUp")

    -- tooltip!
    openButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Open WowSimsExporter"])
        GameTooltip:Show()
    end)
    openButton:SetScript("OnLeave", function(self)
        GameTooltip:Hide()
    end)
end

function UI:CreateInspectButton(onClick)
    if not InspectFrame then return end

    local inspectButton = CreateFrame("Button", "WSEInspectButton", InspectFrame, "UIPanelButtonTemplate")
    inspectButton:SetSize(50, 24)
    inspectButton:SetText("WowSims")
    inspectButton:SetPoint("BOTTOMRIGHT", InspectFrame, "BOTTOMRIGHT", 0, 0)
    inspectButton:SetSize(inspectButton:GetTextWidth() + 15, inspectButton:GetTextHeight() + 10)
    inspectButton:SetScript("OnClick", function()
        onClick()
    end)
end

---Sets string in textbox.
---@param outputString string
function UI:SetOutput(outputString)
    if not _frame or not _jsonbox then return end
    _jsonbox:SetText(outputString)
    _jsonbox:HighlightText()
    _jsonbox:SetFocus()
    _frame:SetStatusText(L["Data Generated!"])
end

---Set the function that is used to get the output value when
---pressing the character export button.
---@param func fun():string
function UI:SetOutputGenerator(func)
    _outputGenerator = func
end

---Set the function that is used to get the output value when
---pressing the bag items export button.
---@param func fun():string
function UI:SetOutputGeneratorBags(func)
    _outputGeneratorBags = func
end

Env.UI = UI
