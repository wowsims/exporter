-- Ways to open the exporter from the minimap: a button on the minimap's edge and an entry in the
-- addon drop-down menu by the minimap (clients that have one). Left-click opens the exporter,
-- right-click the options; the button can be dragged around the minimap. Both can be turned off in
-- the options. Settings live in the profile: minimapButton { show, angle }, addonMenu.

local addonName, Env = ...
local L = Env.L

local Minimap_UI = {}
Env.MinimapUI = Minimap_UI

local ICON = "Interface\\AddOns\\WowSimsExporter\\Skins\\wowsims.tga"

local button, settings, onClick

local function Tooltip(owner, anchor)
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_LEFT")
    GameTooltip:SetText("WowSims Exporter")
    GameTooltip:AddLine(L["Click: open the exporter. Right-click: options."], 1, 1, 1)
    if owner == button then
        GameTooltip:AddLine(L["Drag to move this button."], 0.7, 0.7, 0.7)
    end
    GameTooltip:Show()
end

-- From the minimap's center to the button's: just outside its edge, whatever its size.
local function Radius()
    local width = Minimap:GetWidth() or 140
    if width <= 0 then width = 140 end
    return width / 2 + 5
end

local function Place()
    local angle = math.rad(settings.angle or 200)
    local radius = Radius()
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function CreateButton()
    button = CreateFrame("Button", "WSEMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetSize(20, 20)
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetPoint("TOPLEFT", 7, -5)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(17, 17)
    icon:SetTexture(ICON)
    icon:SetPoint("TOPLEFT", 7, -6)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")

    button:SetScript("OnClick", function(_, mouse) onClick(mouse) end)
    button:SetScript("OnDragStart", function(self)
        GameTooltip:Hide()
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local scale = Minimap:GetEffectiveScale()
            local cx, cy = GetCursorPosition()
            settings.angle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
            Place()
        end)
    end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    button:SetScript("OnEnter", function(self) Tooltip(self) end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- Stay on the edge when the minimap changes size.
    Minimap:HookScript("OnSizeChanged", function() if button then Place() end end)
end

---Show or hide the minimap button to match the setting.
function Minimap_UI:Update()
    if not Minimap or not settings then return end
    if not button then
        if not settings.show then return end
        CreateButton()
    end
    Place()
    button:SetShown(settings.show and true or false)
end

---Set up both. Called once from OnInitialize.
---@param minimapSettings table the profile's minimapButton table { show, angle }
---@param addonMenu boolean whether to add the entry to the minimap's addon drop-down
---@param click fun(mouseButton: string) what a click does
function Minimap_UI:Init(minimapSettings, addonMenu, click)
    settings, onClick = minimapSettings, click
    self:Update()
    -- The addon drop-down (AddonCompartmentFrame) only exists on newer clients. An entry can't be
    -- taken out again, so turning the setting off works after a /reload.
    if addonMenu and AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon then
        AddonCompartmentFrame:RegisterAddon({
            text = "WowSims Exporter",
            icon = ICON,
            notCheckable = true,
            registerForAnyClick = true,
            func = function(_, inputData)
                local mouse = type(inputData) == "table" and inputData.buttonName
                if not mouse and GetMouseButtonClicked then mouse = GetMouseButtonClicked() end
                onClick(mouse)
            end,
            -- Client builds differ in which argument is the menu's button; use the first frame.
            funcOnEnter = function(a, b)
                local owner = (type(a) == "table" and a.GetObjectType and a)
                    or (type(b) == "table" and b.GetObjectType and b) or AddonCompartmentFrame
                Tooltip(owner)
            end,
            funcOnLeave = function() GameTooltip:Hide() end,
        })
    end
end
