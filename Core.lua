-- =========================================================================
-- 1. DATABASE & DEFAULTS
-- =========================================================================
local addonName = "SaveTheDay"
local defaults = {
    threshold = 0.25, -- Default 25% Health
    sound = true,     -- Default Sound ON
    ghost = false,    -- Default Ghost Mode OFF
}

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")

eventFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == addonName then
        if not SaveTheDayDB then SaveTheDayDB = CopyTable(defaults) end
        print("|cff00ff00SaveTheDay|r loaded. Type /std to test.")
        
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- Ensure nameplates are actually ON so we can scan them
        if GetCVar("nameplateShowFriends") == "0" then
            SetCVar("nameplateShowFriends", 1)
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

-- SLIDER: Health Threshold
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

-- CHECKBOX: Sound
local soundCheck = CreateFrame("CheckButton", "SaveTheDaySoundCheck", panel, "ChatConfigCheckButtonTemplate")
soundCheck:SetPoint("TOPLEFT", 20, -110)
getglobal(soundCheck:GetName() .. "Text"):SetText("Play Warning Sound")

soundCheck:SetScript("OnShow", function(self) self:SetChecked(SaveTheDayDB.sound) end)
soundCheck:SetScript("OnClick", function(self) SaveTheDayDB.sound = self:GetChecked() end)

-- CHECKBOX: Ghost Mode
local ghostCheck = CreateFrame("CheckButton", "SaveTheDayGhostCheck", panel, "ChatConfigCheckButtonTemplate")
ghostCheck:SetPoint("TOPLEFT", 20, -140)
getglobal(ghostCheck:GetName() .. "Text"):SetText("Ghost Mode (Hide Friendly Bars)")
ghostCheck.tooltip = "Makes friendly nameplates invisible but keeps them active for scanning."

ghostCheck:SetScript("OnShow", function(self) self:SetChecked(SaveTheDayDB.ghost) end)
ghostCheck:SetScript("OnClick", function(self) SaveTheDayDB.ghost = self:GetChecked() end)

-- REGISTER MENU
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

-- Mark Frame (The Star Icon)
-- We attach this to UIParent so it doesn't vanish if the nameplate becomes invisible
local markFrame = CreateFrame("Frame", "SaveTheDayMark", UIParent)
markFrame:SetSize(40, 40)
markFrame:Hide()
local markTexture = markFrame:CreateTexture(nil, "OVERLAY")
markTexture:SetAllPoints()
markTexture:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon-1") 

-- Scanner Engine
local scanFrame = CreateFrame("Frame")
local timeSinceLastScan = 0
local SCAN_INTERVAL = 0.1 -- Fast scan to ensure invisibility is snappy
local PING_COOLDOWN = 3
local lastPingTime = 0

scanFrame:SetScript("OnUpdate", function(self, elapsed)
    timeSinceLastScan = timeSinceLastScan + elapsed
    if timeSinceLastScan < SCAN_INTERVAL then return end
    timeSinceLastScan = 0

    if not SaveTheDayDB then return end

    local foundDyingPlayer = false
    local dyingName = nil
    local THRESHOLD = SaveTheDayDB.threshold
    local GHOST_MODE = SaveTheDayDB.ghost

    -- Iterate all Nameplates
    local nameplates = C_NamePlate.GetNamePlates()
    
    for _, plate in pairs(nameplates) do
        local unit = plate.UnitFrame and plate.UnitFrame.unit
        
        -- Filter: Must be a Player and Friendly
        if unit and UnitIsPlayer(unit) and UnitIsFriend("player", unit) then
            
            -- === GHOST MODE LOGIC ===
            if GHOST_MODE then
                -- Force Invisible
                plate.UnitFrame:SetAlpha(0)
            else
                -- Force Visible (Restores them if you toggle option off)
                plate.UnitFrame:SetAlpha(1)
            end

            -- === HEALTH CHECK LOGIC ===
            local hp = UnitHealth(unit)
            local hpMax = UnitHealthMax(unit)
            local hpPercent = hp / hpMax

            if hpPercent > 0 and hpPercent <= THRESHOLD then
                foundDyingPlayer = true
                dyingName = UnitName(unit)
                
                -- Update Marker Position
                -- We calculate the center of the plate and put the star there
                markFrame:ClearAllPoints()
                markFrame:SetPoint("BOTTOM", plate, "TOP", 0, 10) 
                markFrame:Show()
                
                -- We stop at the first dying player found to avoid marker flickering
                break 
            end
        end
    end

    -- === TRIGGER ACTIONS ===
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