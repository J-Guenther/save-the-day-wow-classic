-- =========================================================================
-- 1. DATABASE & DEFAULTS
-- =========================================================================
local addonName = "SaveTheDay"
local defaults = {
    threshold = 0.25, 
    sound = true,     
    ghost = false,    
}

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")

eventFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == addonName then
        if not SaveTheDayDB then SaveTheDayDB = CopyTable(defaults) end
        print("|cff00ff00SaveTheDay|r loaded. /std to test.")
        
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- Force Friendly Nameplates ON so we can scan
        if GetCVar("nameplateShowFriends") == "0" then
            SetCVar("nameplateShowFriends", 1)
        end
    end
end)

-- =========================================================================
-- 2. SETTINGS MENU
-- =========================================================================
local panel = CreateFrame("Frame")
panel.name = "SaveTheDay"

local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -16)
title:SetText("SaveTheDay Settings")

-- SLIDER
local slider = CreateFrame("Slider", "SaveTheDayThresholdSlider", panel, "OptionsSliderTemplate")
slider:SetPoint("TOPLEFT", 20, -60)
slider:SetMinMaxValues(1, 99)
slider:SetValueStep(1)
slider:SetObeyStepOnDrag(true)

slider:SetScript("OnShow", function(self)
    self:SetValue((SaveTheDayDB.threshold or 0.25) * 100)
    getglobal(self:GetName() .. "Text"):SetText("Health Threshold: " .. self:GetValue() .. "%")
end)
slider:SetScript("OnValueChanged", function(self, value)
    SaveTheDayDB.threshold = value / 100
    getglobal(self:GetName() .. "Text"):SetText("Health Threshold: " .. value .. "%")
end)
getglobal(slider:GetName() .. "Low"):SetText("1%")
getglobal(slider:GetName() .. "High"):SetText("99%")

-- SOUND CHECKBOX
local soundCheck = CreateFrame("CheckButton", "SaveTheDaySoundCheck", panel, "ChatConfigCheckButtonTemplate")
soundCheck:SetPoint("TOPLEFT", 20, -110)
getglobal(soundCheck:GetName() .. "Text"):SetText("Play Warning Sound")
soundCheck:SetScript("OnShow", function(self) self:SetChecked(SaveTheDayDB.sound) end)
soundCheck:SetScript("OnClick", function(self) SaveTheDayDB.sound = self:GetChecked() end)

-- GHOST CHECKBOX
local ghostCheck = CreateFrame("CheckButton", "SaveTheDayGhostCheck", panel, "ChatConfigCheckButtonTemplate")
ghostCheck:SetPoint("TOPLEFT", 20, -140)
getglobal(ghostCheck:GetName() .. "Text"):SetText("Ghost Mode (Names Only)")
ghostCheck.tooltip = "Hides health bars but keeps names visible. (Requires Default UI Nameplates)"
ghostCheck:SetScript("OnShow", function(self) self:SetChecked(SaveTheDayDB.ghost) end)
ghostCheck:SetScript("OnClick", function(self) SaveTheDayDB.ghost = self:GetChecked() end)

local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
Settings.RegisterAddOnCategory(category)

-- =========================================================================
-- 3. VISUALS & LOGIC
-- =========================================================================

local alertFrame = CreateFrame("Frame", "SaveTheDayAlert", UIParent)
alertFrame:SetSize(400, 100)
alertFrame:SetPoint("CENTER", 0, 150)
alertFrame:Hide()
local text = alertFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
text:SetPoint("CENTER")
text:SetTextColor(1, 0.2, 0.2)

-- The Star Icon 
local markFrame = CreateFrame("Frame", "SaveTheDayMark", UIParent)
markFrame:SetSize(40, 40)
markFrame:Hide()
local markTexture = markFrame:CreateTexture(nil, "OVERLAY")
markTexture:SetAllPoints()
markTexture:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon-1") 

local scanFrame = CreateFrame("Frame")
local timeSinceLastScan = 0
local SCAN_INTERVAL = 0.2 
local PING_COOLDOWN = 3
local lastPingTime = 0

scanFrame:SetScript("OnUpdate", function(self, elapsed)
    if not SaveTheDayDB then return end
    
    -- === 1. THE NUCLEAR HIDER (Runs Every Frame) ===
    -- This enforces the visual style constantly to beat the Blizzard UI resets.
    if SaveTheDayDB.ghost then
        local plates = C_NamePlate.GetNamePlates()
        for _, plate in pairs(plates) do
             local unit = plate.UnitFrame and plate.UnitFrame.unit
             -- Only affect Friendly Players
             if unit and UnitIsFriend("player", unit) and UnitIsPlayer(unit) then
                if plate.UnitFrame then
                    -- 1. Ensure the PARENT is visible (so we can see the name)
                    plate.UnitFrame:SetAlpha(1)
                    plate.UnitFrame:SetScale(1) -- Reset scale if it was messed up

                    -- 2. Hide the Health Bar specifically
                    if plate.UnitFrame.healthBar then plate.UnitFrame.healthBar:SetAlpha(0) end
                    if plate.UnitFrame.HealthBar then plate.UnitFrame.HealthBar:SetAlpha(0) end
                    
                    -- 3. Hide the Selection/Aggro Highlights (floating glow is ugly)
                    if plate.UnitFrame.selectionHighlight then plate.UnitFrame.selectionHighlight:SetAlpha(0) end
                    if plate.UnitFrame.aggroHighlight then plate.UnitFrame.aggroHighlight:SetAlpha(0) end
                    
                    -- 4. Force the Name to be Visible
                    if plate.UnitFrame.name then 
                        plate.UnitFrame.name:SetAlpha(1) 
                        plate.UnitFrame.name:Show()
                    end
                end
             end
        end
    end

    -- === 2. THE HEALTH SCANNER (Throttled) ===
    timeSinceLastScan = timeSinceLastScan + elapsed
    if timeSinceLastScan < SCAN_INTERVAL then return end
    timeSinceLastScan = 0

    local foundDyingPlayer = false
    local dyingName = nil
    local THRESHOLD = SaveTheDayDB.threshold
    local nameplates = C_NamePlate.GetNamePlates()
    
    for _, plate in pairs(nameplates) do
        local unit = plate.UnitFrame and plate.UnitFrame.unit
        
        -- Reset visuals if Ghost Mode is OFF
        if not SaveTheDayDB.ghost and plate.UnitFrame then
            plate.UnitFrame:SetAlpha(1)
            if plate.UnitFrame.healthBar then plate.UnitFrame.healthBar:SetAlpha(1) end
            if plate.UnitFrame.HealthBar then plate.UnitFrame.HealthBar:SetAlpha(1) end
            if plate.UnitFrame.selectionHighlight then plate.UnitFrame.selectionHighlight:SetAlpha(1) end
        end

        if unit and UnitIsPlayer(unit) and UnitIsFriend("player", unit) then
            local hp = UnitHealth(unit)
            local hpMax = UnitHealthMax(unit)
            local hpPercent = hp / hpMax

            if hpPercent > 0 and hpPercent <= THRESHOLD then
                foundDyingPlayer = true
                dyingName = UnitName(unit)
                
                markFrame:ClearAllPoints()
                -- Anchor to plate (root) so the star floats above the name
                markFrame:SetPoint("BOTTOM", plate, "TOP", 0, 10) 
                markFrame:Show()
                break 
            end
        end
    end

    if foundDyingPlayer and dyingName then
        alertFrame:Show()
        text:SetText("SAVE " .. string.upper(dyingName) .. "!")
        if (GetTime() - lastPingTime > PING_COOLDOWN) then
            Minimap:PingLocation(0, 0)
            if SaveTheDayDB.sound then PlaySound(12867) end
            lastPingTime = GetTime()
        end
    else
        alertFrame:Hide()
        markFrame:Hide()
    end
end)

-- TEST COMMAND
SLASH_SAVETHEDAY1 = "/std"
SlashCmdList["SAVETHEDAY"] = function(msg)
    print("SaveTheDay: Test Alert!")
    alertFrame:Show()
    text:SetText("TEST WARNING!")
    if SaveTheDayDB.sound then PlaySound(12867) end
    Minimap:PingLocation(0, 0)
    C_Timer.After(3, function() alertFrame:Hide() end)
end