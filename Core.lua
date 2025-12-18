-- =========================================================================
-- 1. DATABASE & DEFAULTS
-- =========================================================================
local addonName = "SaveTheDay"
local defaults = {
    threshold = 0.25, -- Default 25% Health
    sound = true,     -- Default Sound ON
}

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")

eventFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == addonName then
        if not SaveTheDayDB then SaveTheDayDB = CopyTable(defaults) end
        print("|cff00ff00SaveTheDay|r loaded. Type /std to test.")
        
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

local soundCheck = CreateFrame("CheckButton", "SaveTheDaySoundCheck", panel, "ChatConfigCheckButtonTemplate")
soundCheck:SetPoint("TOPLEFT", 20, -110)
getglobal(soundCheck:GetName() .. "Text"):SetText("Play Warning Sound")
soundCheck:SetScript("OnShow", function(self) self:SetChecked(SaveTheDayDB.sound) end)
soundCheck:SetScript("OnClick", function(self) SaveTheDayDB.sound = self:GetChecked() end)

local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
Settings.RegisterAddOnCategory(category)

-- =========================================================================
-- 3. VISUALS & LOGIC
-- =========================================================================

-- Alert Frame (Text Only)
local alertFrame = CreateFrame("Frame", "SaveTheDayAlert", UIParent)
alertFrame:SetSize(400, 100)
alertFrame:SetPoint("CENTER", 0, 150)
alertFrame:Hide()

local text = alertFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
text:SetPoint("CENTER")
text:SetTextColor(1, 0.2, 0.2) -- Red

-- Helper Function: Ping Player's Location
local function PingSelf()
    -- Classic Era Safe Method
    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID then return end

    local mapPos = C_Map.GetPlayerMapPosition(mapID, "player")
    if mapPos then
        Minimap:PingLocation(mapPos.x, mapPos.y)
    end
end

-- Scanner State
local scanFrame = CreateFrame("Frame")
local timeSinceLastScan = 0
local SCAN_INTERVAL = 0.1 
local PING_COOLDOWN = 3
local lastPingTime = 0
local isTesting = false 

scanFrame:SetScript("OnUpdate", function(self, elapsed)
    if isTesting then return end -- Pause during test

    timeSinceLastScan = timeSinceLastScan + elapsed
    if timeSinceLastScan < SCAN_INTERVAL then return end
    timeSinceLastScan = 0

    if not SaveTheDayDB then return end

    local foundDyingPlayer = false
    local dyingName = nil
    local THRESHOLD = SaveTheDayDB.threshold

    -- Get Nameplates (READ ONLY - SAFE)
    local nameplates = C_NamePlate.GetNamePlates()
    
    for _, plate in pairs(nameplates) do
        local unitFrame = plate.UnitFrame
        local unit = unitFrame and unitFrame.unit
        
        if unit and UnitIsPlayer(unit) and UnitIsFriend("player", unit) then
            local hp = UnitHealth(unit)
            local hpMax = UnitHealthMax(unit)
            local hpPercent = hp / hpMax

            if hpPercent > 0 and hpPercent <= THRESHOLD then
                foundDyingPlayer = true
                dyingName = UnitName(unit)
                break 
            end
        end
    end

    if foundDyingPlayer and dyingName then
        alertFrame:Show()
        text:SetText("SAVE " .. string.upper(dyingName) .. "!")
        
        if (GetTime() - lastPingTime > PING_COOLDOWN) then
            PingSelf() 
            if SaveTheDayDB.sound then PlaySound(12867) end
            lastPingTime = GetTime()
        end
    else
        alertFrame:Hide()
    end
end)

-- TEST COMMAND
SLASH_SAVETHEDAY1 = "/std"
SlashCmdList["SAVETHEDAY"] = function(msg)
    isTesting = true
    
    print("SaveTheDay: Test Mode (5 Seconds).")
    alertFrame:Show()
    text:SetText("TEST WARNING!")
    
    if SaveTheDayDB.sound then PlaySound(12867) end
    PingSelf() 
    
    C_Timer.After(5, function() 
        isTesting = false
        alertFrame:Hide() 
        print("SaveTheDay: Test finished.")
    end)
end