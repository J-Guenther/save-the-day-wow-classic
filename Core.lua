-- =========================================================================
-- 1. DATABASE & DEFAULTS
-- =========================================================================
local addonName = "SaveTheDay"
local defaults = {
    threshold = 0.25, -- Default 25% Health
    sound = true,     -- Sound ON
    cooldown = 3,     -- Default 3 seconds cooldown
    loop = true,      -- Default Loop ON
}

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")

eventFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == addonName then
        -- 1. Load DB or create defaults
        if not SaveTheDayDB then
            SaveTheDayDB = CopyTable(defaults)
        end

        -- 2. Update DB for new settings (if upgrading from old version)
        if SaveTheDayDB.cooldown == nil then SaveTheDayDB.cooldown = 3 end
        if SaveTheDayDB.loop == nil then SaveTheDayDB.loop = true end

        print("|cff00ff00SaveTheDay|r loaded. Type /std to test. Turn off friendly nameplates (Shift + V) to deactivate addon functionality.")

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

-- SLIDER 1: Health Threshold
local sliderHealth = CreateFrame("Slider", "SaveTheDayThresholdSlider", panel, "OptionsSliderTemplate")
sliderHealth:SetPoint("TOPLEFT", 20, -60)
sliderHealth:SetMinMaxValues(1, 99)
sliderHealth:SetValueStep(1)
sliderHealth:SetObeyStepOnDrag(true)

sliderHealth:SetScript("OnShow", function(self)
    self:SetValue((SaveTheDayDB.threshold or 0.25) * 100)
    getglobal(self:GetName() .. "Text"):SetText("Health Threshold: " .. self:GetValue() .. "%")
end)
sliderHealth:SetScript("OnValueChanged", function(self, value)
    SaveTheDayDB.threshold = value / 100
    getglobal(self:GetName() .. "Text"):SetText("Health Threshold: " .. value .. "%")
end)
getglobal(sliderHealth:GetName() .. "Low"):SetText("1%")
getglobal(sliderHealth:GetName() .. "High"):SetText("99%")

-- SLIDER 2: Sound Cooldown
local sliderCool = CreateFrame("Slider", "SaveTheDayCooldownSlider", panel, "OptionsSliderTemplate")
sliderCool:SetPoint("TOPLEFT", 20, -110) -- Positioned lower
sliderCool:SetMinMaxValues(1, 30)       -- 1 to 30 seconds
sliderCool:SetValueStep(1)
sliderCool:SetObeyStepOnDrag(true)

sliderCool:SetScript("OnShow", function(self)
    self:SetValue(SaveTheDayDB.cooldown or 3)
    getglobal(self:GetName() .. "Text"):SetText("Sound Cooldown: " .. self:GetValue() .. "s")
end)
sliderCool:SetScript("OnValueChanged", function(self, value)
    SaveTheDayDB.cooldown = value
    getglobal(self:GetName() .. "Text"):SetText("Sound Cooldown: " .. value .. "s")
end)
getglobal(sliderCool:GetName() .. "Low"):SetText("1s")
getglobal(sliderCool:GetName() .. "High"):SetText("30s")

-- CHECKBOX 1: Master Sound Toggle
local soundCheck = CreateFrame("CheckButton", "SaveTheDaySoundCheck", panel, "ChatConfigCheckButtonTemplate")
soundCheck:SetPoint("TOPLEFT", 20, -160)
getglobal(soundCheck:GetName() .. "Text"):SetText("Enable Sound")
soundCheck:SetScript("OnShow", function(self) self:SetChecked(SaveTheDayDB.sound) end)
soundCheck:SetScript("OnClick", function(self) SaveTheDayDB.sound = self:GetChecked() end)

-- CHECKBOX 2: Loop Toggle
local loopCheck = CreateFrame("CheckButton", "SaveTheDayLoopCheck", panel, "ChatConfigCheckButtonTemplate")
loopCheck:SetPoint("TOPLEFT", 20, -190)
getglobal(loopCheck:GetName() .. "Text"):SetText("Loop Sound (Repeat)")
loopCheck.tooltip = "If checked, sound repeats every Cooldown seconds.\nIf unchecked, sound plays only ONCE per dying player."
loopCheck:SetScript("OnShow", function(self) self:SetChecked(SaveTheDayDB.loop) end)
loopCheck:SetScript("OnClick", function(self) SaveTheDayDB.loop = self:GetChecked() end)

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
text:SetTextColor(1, 0.2, 0.2)

-- Scanner State
local scanFrame = CreateFrame("Frame")
local timeSinceLastScan = 0
local SCAN_INTERVAL = 0.1
local lastSoundTime = 0
local hasPlayedOnce = false -- State tracker for "Play Sound Once" mode
local isTesting = false

scanFrame:SetScript("OnUpdate", function(self, elapsed)
    if isTesting then return end

    timeSinceLastScan = timeSinceLastScan + elapsed
    if timeSinceLastScan < SCAN_INTERVAL then return end
    timeSinceLastScan = 0

    if not SaveTheDayDB then return end

    local foundDyingPlayer = false
    local dyingName = nil
    local THRESHOLD = SaveTheDayDB.threshold

    -- Get Nameplates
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

        -- === SOUND LOGIC ===
        if SaveTheDayDB.sound then
            local COOLDOWN = SaveTheDayDB.cooldown
            local LOOP = SaveTheDayDB.loop

            if LOOP then
                -- MODE: LOOP (Repeat every X seconds)
                if (GetTime() - lastSoundTime > COOLDOWN) then
                    PlaySound(12867)
                    lastSoundTime = GetTime()
                end
            else
                -- MODE: ONCE (Play once, then silence until safe)
                if not hasPlayedOnce then
                    PlaySound(12867)
                    hasPlayedOnce = true
                end
            end
        end
    else
        alertFrame:Hide()
        -- Reset "Played Once" state when nobody is dying anymore
        hasPlayedOnce = false
    end
end)

-- TEST COMMAND
SLASH_SAVETHEDAY1 = "/std"
SlashCmdList["SAVETHEDAY"] = function(msg)
    isTesting = true

    print("SaveTheDay: Test Mode (5s).")
    alertFrame:Show()
    text:SetText("TEST WARNING!")

    -- Force play sound based on current settings logic? 
    -- Or just play once to prove it works? Let's play once.
    if SaveTheDayDB.sound then PlaySound(12867) end

    C_Timer.After(5, function()
        isTesting = false
        alertFrame:Hide()
        print("SaveTheDay: Test finished.")
    end)
end