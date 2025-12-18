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

-- Alert Frame
local alertFrame = CreateFrame("Frame", "SaveTheDayAlert", UIParent)
alertFrame:SetSize(400, 100)
alertFrame:SetPoint("CENTER", 0, 150)
alertFrame:Hide()
local text = alertFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
text:SetPoint("CENTER")
text:SetTextColor(1, 0.2, 0.2)

-- Star Icon
local markFrame = CreateFrame("Frame", "SaveTheDayMark", UIParent)
markFrame:SetSize(40, 40)
markFrame:SetFrameStrata("HIGH")
markFrame:Hide()
local markTexture = markFrame:CreateTexture(nil, "OVERLAY")
markTexture:SetAllPoints()
markTexture:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon-1") 

-- Scanner State
local scanFrame = CreateFrame("Frame")
local timeSinceLastScan = 0
local SCAN_INTERVAL = 0.1 
local PING_COOLDOWN = 3
local lastPingTime = 0
local isTesting = false -- Flag to pause scanner during test

scanFrame:SetScript("OnUpdate", function(self, elapsed)
    -- If we are running a test, DO NOT scan. 
    -- Otherwise the scanner will see "nobody dying" and instantly hide the test visuals.
    if isTesting then return end

    timeSinceLastScan = timeSinceLastScan + elapsed
    if timeSinceLastScan < SCAN_INTERVAL then return end
    timeSinceLastScan = 0

    if not SaveTheDayDB then return end

    local foundDyingPlayer = false
    local dyingName = nil
    local THRESHOLD = SaveTheDayDB.threshold

    local nameplates = C_NamePlate.GetNamePlates()
    
    for _, plate in pairs(nameplates) do
        local unit = plate.UnitFrame and plate.UnitFrame.unit
        if unit and UnitIsPlayer(unit) and UnitIsFriend("player", unit) then
            local hp = UnitHealth(unit)
            local hpMax = UnitHealthMax(unit)
            local hpPercent = hp / hpMax

            if hpPercent > 0 and hpPercent <= THRESHOLD then
                foundDyingPlayer = true
                dyingName = UnitName(unit)
                
                markFrame:SetParent(plate) 
                markFrame:ClearAllPoints()
                markFrame:SetPoint("BOTTOM", plate, "TOP", 0, 20) 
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
        markFrame:SetParent(UIParent)
        markFrame:ClearAllPoints()
    end
end)

-- TEST COMMAND
SLASH_SAVETHEDAY1 = "/std"
SlashCmdList["SAVETHEDAY"] = function(msg)
    -- 1. Pause the scanner
    isTesting = true
    
    print("SaveTheDay: Test Mode (10 Seconds).")
    alertFrame:Show()
    text:SetText("TEST WARNING!")
    
    if SaveTheDayDB.sound then PlaySound(12867) end
    Minimap:PingLocation(0, 0)
    
    -- 2. Find a nameplate to attach the star to
    local plates = C_NamePlate.GetNamePlates()
    local foundPlate = false
    for _, plate in pairs(plates) do
        -- Just grab the first nameplate we see (Friend or Enemy, doesn't matter for test)
        if plate.UnitFrame then
            markFrame:SetParent(plate)
            markFrame:ClearAllPoints()
            markFrame:SetPoint("BOTTOM", plate, "TOP", 0, 20)
            markFrame:Show()
            foundPlate = true
            break
        end
    end
    
    if not foundPlate then
        print("SaveTheDay: No nameplates found nearby to test the Star Icon.")
        print("          (The text works, but get closer to someone to test the Star!)")
    end

    -- 3. Wait 10 seconds, then resume normal scanning
    C_Timer.After(10, function() 
        isTesting = false -- Resume scanner
        alertFrame:Hide() 
        markFrame:Hide()
        markFrame:SetParent(UIParent)
        print("SaveTheDay: Test finished.")
    end)
end