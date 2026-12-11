-- An EquipmentSpec is the data representation for items used by the sim.
--
-- A table created with CreateEquipmentSpec() will behave much like a normal table,
-- but it will throw errors if doing anything but setting an ItemSpec (see ItemSpec.lua)
-- or nil for numeric keys on the EquipmentSpec.items subtable.
--
-- The helper functions EquipmentSpecMeta:UpdateEquippedItems(unit) and
-- EquipmentSpecMeta:FillFromBagItems() can be used to fill items depending on context.
--
-- When editing EquipmentSpec.items manually ensure that items are at their correct postion.

local Env = select(2, ...)

-- Values are constants for slotIds.
local itemLayout = {
    INVSLOT_HEAD,
    INVSLOT_NECK,
    INVSLOT_SHOULDER,
    INVSLOT_BACK,
    INVSLOT_CHEST,
    INVSLOT_WRIST,
    INVSLOT_HAND,
    INVSLOT_WAIST,
    INVSLOT_LEGS,
    INVSLOT_FEET,
    INVSLOT_FINGER1,
    INVSLOT_FINGER2,
    INVSLOT_TRINKET1,
    INVSLOT_TRINKET2,
    INVSLOT_MAINHAND,
    INVSLOT_OFFHAND,
    INVSLOT_RANGED,
    -- INVSLOT_AMMO, -- Not supported as item
}

-- Position of each slot in EquipmentSpec.items.
local itemIndexBySlot = {}
for itemIndex, slotId in ipairs(itemLayout) do
    itemIndexBySlot[slotId] = itemIndex
end

-- Metatable for the base EquipmentSpec table.
local EquipmentSpecMeta = { isEquipmentSpec = true }
EquipmentSpecMeta.__index = EquipmentSpecMeta

---Prevent adding keys for the base table entirely.
---@param self table
---@param key any The key that is being added.
---@param value any The value that is being added.
function EquipmentSpecMeta.__newindex(self, key, value)
    error("Adding keys to EquipmentSpec base is not allowed!")
end

---Clear all items.
function EquipmentSpecMeta:Reset()
    wipe(self.items)
end

---Fill items with currently equipped items.
function EquipmentSpecMeta:UpdateEquippedItems(unit)
    self:Reset()
    for itemIndex, slotId in ipairs(itemLayout) do
        local itemLink = GetInventoryItemLink(unit, slotId)
        if itemLink then
            local itemSpec = Env.CreateItemSpec()
            itemSpec:FillFromItemLink(itemLink)
            if Env.Flavor.DecorateEquippedItem then
                Env.Flavor.DecorateEquippedItem(itemSpec, unit, slotId)
            end
            self.items[itemIndex] = itemSpec
        end
    end
end

---Get the item in an equipment slot.
---@param slotId integer
---@return table|nil itemSpec nil if the slot is empty.
function EquipmentSpecMeta:GetItemInSlot(slotId)
    return self.items[itemIndexBySlot[slotId]]
end

---Returns true if the bank window is currently open, meaning bank
---container contents are available to C_Container queries.
---@return boolean
function Env.IsBankOpen()
    return BankFrame ~= nil and BankFrame:IsShown()
end

---The character's bank container IDs for this client.
---@return integer[]
local function GetBankContainerIds()
    local ids = {}
    if NUM_BANKBAGSLOTS then
        -- Classic-style clients: the main bank container plus bank bags after the carried bags.
        table.insert(ids, BANK_CONTAINER)
        for bankBag = NUM_BAG_SLOTS + 1, NUM_BAG_SLOTS + NUM_BANKBAGSLOTS do
            table.insert(ids, bankBag)
        end
    elseif Enum and Enum.BagIndex then
        -- Modern clients (Forever): bank containers are enumerated in Enum.BagIndex, with
        -- names varying by client version. Nonexistent containers report 0 slots, so extras
        -- from older enum layouts are harmless.
        for key, bagId in pairs(Enum.BagIndex) do
            if key == "Bank" or key:find("^BankBag_") or key:find("^CharacterBankTab_") then
                table.insert(ids, bagId)
            end
        end
        table.sort(ids)
    end
    return ids
end

---Build the list of container IDs to scan: backpack and equipped bags,
---plus the bank containers when the bank is open.
---@return integer[]
local function GetScannableContainerIds()
    local ids = {}
    for bagId = 0, NUM_BAG_SLOTS do
        table.insert(ids, bagId)
    end
    if Env.IsBankOpen() then
        for _, bagId in ipairs(GetBankContainerIds()) do
            table.insert(ids, bagId)
        end
    end
    return ids
end

---Fill items with items from bags (and the bank, if it is open).
---Valid items are filtered by the Env.TreatItemAsPossibleUpgrade(itemLink) function.
function EquipmentSpecMeta:FillFromBagItems()
    local GetContainerNumSlots = C_Container.GetContainerNumSlots
    local GetContainerItemLink = C_Container.GetContainerItemLink
    self:Reset()
    for _, bagId in ipairs(GetScannableContainerIds()) do
        local isBank = bagId < 0 or bagId > NUM_BAG_SLOTS
        for slotId = 1, GetContainerNumSlots(bagId) or 0 do
            local itemLink = GetContainerItemLink(bagId, slotId)
            if itemLink and Env.TreatItemAsPossibleUpgrade(itemLink) then
                local itemSpec = Env.CreateItemSpec()
                itemSpec:FillFromItemLink(itemLink)
                -- Rune engravings can only be read from carried bags, not bank containers.
                if Env.Flavor.DecorateBagItem and not isBank then
                    Env.Flavor.DecorateBagItem(itemSpec, bagId, slotId)
                end
                table.insert(self.items, itemSpec)
            end
        end
    end
end

-- Metatable for the EquipmentSpec.items table.
local EquipmentSpecItemsMeta = { isEquipmentSpecItems = true }
EquipmentSpecItemsMeta.__index = EquipmentSpecItemsMeta

---Prevent adding keys that are no valid item slot or no ItemSpec table.
---@param self table
---@param key any The key that is being added.
---@param value any The value that is being added.
function EquipmentSpecItemsMeta.__newindex(self, key, value)
    assert(type(key) == "number", "Can't add a non-numeric key " .. key .. " to EquipmentSpec.items!")
    assert(value == nil or value.isItemSpec, "Tried adding a non-ItemSpec value to EquipmentSpec.items!")
    rawset(self, key, value)
end

-- Create a new EquipmentSpec table.
local function CreateEquipmentSpec()
    local items = setmetatable({}, EquipmentSpecItemsMeta)
    local equipment = setmetatable({ items = items }, EquipmentSpecMeta)
    return equipment
end

Env.CreateEquipmentSpec = CreateEquipmentSpec
