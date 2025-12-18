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
eventFrame:RegisterEvent("NAME_PLATE_UNIT_ADDED") -- Listen for new nameplates
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD") -- Ensure settings are applied on load

eventFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == addonName then
        if not SaveTheDayDB then SaveTheDayDB = CopyTable(defaults) end
        print("|cff00ff00SaveTheDay|r loaded! Activate friendly Nameplates (strg + v) so the addon gets activated")
        
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- Force Friendly Nameplates ON (so we can scan)
        SetCVar("nameplateShowFriends", 1)
        SetCVar("nameplateShowEnemies", 1) -- Keep enemies on too
        
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        -- This triggers whenever a nameplate appears on screen
        local unit = arg1
        local plate = C_NamePlate.GetNamePlateForUnit(unit)
        
        if unit and plate and UnitIsFriend("player", unit) and UnitIsPlayer(unit) then
            -- =========================================================
            -- GHOST MODE: Make friendly plates INVISIBLE but ACTIVE
            -- =========================================================
            -- We set the alpha to 0 (Invisible). 
            -- The scanner can still read the health, but you won't see the bar.
            
            -- CHECK: Are we in a dungeon? (Protections might block this in instances)
            local inInstance, instanceType = IsInInstance()
            
            if not inInstance then
                -- Open World: Fully hide it
                plate:SetAlpha(0)
            else
                -- Dungeon: Try to hide it, but if blocked, we fallback to just names
                -- Note: Blizzard protects friendly plates inside dungeons. 
                -- If SetAlpha fails here, it's blocked by the game client.
                pcall(function() plate:SetAlpha(0) end)
            end
        end
    end
end)

-- =========================================================================
-- 2. THE SETTINGS MENU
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

-- CHECKBOX
local soundCheck = CreateFrame("CheckButton", "SaveTheDaySoundCheck", panel, "ChatConfigCheckButtonTemplate")
soundCheck:SetPoint("TOPLEFT", 20, -110)
getglobal(soundCheck:GetName() .. "Text"):SetText("Play Warning Sound")

soundCheck:SetScript("OnShow", function(self) self:SetChecked(SaveTheDayDB.sound) end)
soundCheck:SetScript("OnClick", function(self) SaveTheDayDB.sound = self:GetChecked() end)

local category, layout = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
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

-- Mark Frame (The Star Icon)
local markFrame = CreateFrame("Frame", "SaveTheDayMark", UIParent)
markFrame:SetSize(40, 40)
markFrame:Hide()
local markTexture = markFrame:CreateTexture(nil, "OVERLAY")
markTexture:SetAllPoints()
markTexture:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon-1") 

-- Scanner
local scanFrame = CreateFrame("Frame")
local timeSinceLastScan = 0
local SCAN_INTERVAL = 0.2
local PING_COOLDOWN = 3
local lastPingTime = 0

scanFrame:SetScript("OnUpdate", function(self, elapsed)
    timeSinceLastScan = timeSinceLastScan + elapsed
    if timeSinceLastScan < SCAN_INTERVAL then return end
    timeSinceLastScan = 0
    if not SaveTheDayDB then return end

    local foundDyingPlayer = false
    local dyingUnit = nil
    local dyingName = nil
    local THRESHOLD = SaveTheDayDB.threshold

    local nameplates = C_NamePlate.GetNamePlates()
    
    for _, plate in pairs(nameplates) do
        -- Even if plate:GetAlpha() is 0, this function still returns it!
        local unit = plate.UnitFrame and plate.UnitFrame.unit
        
        if unit and UnitIsPlayer(unit) and UnitIsFriend("player", unit) then
            local hp = UnitHealth(unit)
            local hpMax = UnitHealthMax(unit)
            local hpPercent = hp / hpMax

            if hpPercent > 0 and hpPercent <= THRESHOLD then
                foundDyingPlayer = true
                dyingUnit = unit
                dyingName = UnitName(unit)
                
                -- ATTACH ICON
                -- We attach the icon to the plate, but we must make sure the ICON ITSELF is visible
                -- even if the plate parent is invisible (Alpha 0).
                -- However, Alpha usually propagates to children.
                -- So we attach the MarkFrame to UIParent, but follow the Plate's position.
                
                markFrame:ClearAllPoints()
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
    print("SaveTheDay: Test (Threshold: " .. (SaveTheDayDB.threshold * 100) .. "%)")
    alertFrame:Show()
    text:SetText("TEST WARNING!")
    if SaveTheDayDB.sound then PlaySound(12867) end
    Minimap:PingLocation(0, 0)
    C_Timer.After(3, function() alertFrame:Hide() end)
end