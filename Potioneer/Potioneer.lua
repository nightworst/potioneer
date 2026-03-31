local ADDON_NAME = ...

-- =========================
-- LIBRARIES
-- =========================
local LSM = LibStub("LibSharedMedia-3.0", true)

-- =========================
-- DB INIT
-- =========================
PotioneerDB = PotioneerDB or {}

local defaults = {
    targetStat    = "Haste",
    point         = "CENTER",
    x             = 0,
    y             = -150,
    locked        = false,
    errorSound    = "Raid Warning", 
    okSound       = "Checkbox On",
    potionItemIDs = "",
    enableAnimation = false,
    -- New zone filters
    activeWorld   = true,
    activeParty   = true,
    activeRaid    = true,
    activePvP     = false,
}

-- =========================
-- STATE
-- =========================
local isInError = false
local ticker    = nil

-- =========================
-- SOUND OPTIONS FALLBACK 
-- =========================
local fallbackSounds = {
    ["Raid Warning"] = SOUNDKIT.RAID_WARNING,
    ["PvP Flag"]     = SOUNDKIT.PVP_THROUGH_QUEUE,
    ["Alarm Clock"]  = SOUNDKIT.ALARM_CLOCK_WARNING_3,
    ["Whisper"]      = SOUNDKIT.IG_CHAT_SCROLL_DOWN,
    ["Level Up"]     = SOUNDKIT.CHARACTER_MENU_LOOP,
    ["Checkbox On"]  = SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON,
    ["Ready Check"]  = SOUNDKIT.READY_CHECK,
}

-- =========================
-- WARNING FRAME
-- =========================
local warningFrame = CreateFrame("Frame", "PotioneerWarningFrame", UIParent)
warningFrame:SetSize(400, 80)
warningFrame:SetMovable(true)
warningFrame:SetClampedToScreen(true)
warningFrame:EnableMouse(true)
warningFrame:RegisterForDrag("LeftButton")

local warningText = warningFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
warningText:SetAllPoints(true)
warningText:SetText("|cffff0000DO NOT POT!|r\n|cffffffffWrong target stat!|r")

warningFrame:Hide()

warningFrame:SetScript("OnDragStart", function(self)
    if not PotioneerDB.locked then self:StartMoving() end
end)
warningFrame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, _, x, y = self:GetPoint()
    PotioneerDB.point = point
    PotioneerDB.x     = x
    PotioneerDB.y     = y
end)

-- =========================
-- UTILS & API CHECKS
-- =========================
local function PlaySoundSafe(soundName)
    if not soundName then return end
    
    if LSM then
        local path = LSM:Fetch("sound", soundName)
        if path then
            PlaySoundFile(path, "Master")
            return
        end
    end
    
    if fallbackSounds[soundName] then
        PlaySound(fallbackSounds[soundName], "Master")
    end
end

-- Check if we are in an area enabled in the settings
local function IsValidZone()
    local _, instanceType = GetInstanceInfo()
    
    if instanceType == "none" then
        return PotioneerDB.activeWorld
    elseif instanceType == "party" or instanceType == "scenario" then
        return PotioneerDB.activeParty
    elseif instanceType == "raid" then
        return PotioneerDB.activeRaid
    elseif instanceType == "pvp" or instanceType == "arena" then
        return PotioneerDB.activePvP
    end
    
    return true
end

local function IsPotionAvailable(idString)
    if type(idString) ~= "string" or idString == "" or string.match(idString, "^%s*$") then
        return true 
    end

    local checkedAny = false
    for idStr in string.gmatch(idString, "%d+") do
        local itemID = tonumber(idStr)
        if itemID and itemID > 0 then
            checkedAny = true
            if C_Item.GetItemCount(itemID) > 0 then
                local start, duration = C_Container.GetItemCooldown(itemID)
                if not (start and duration and start > 0 and duration > 1.5) then
                    return true 
                end
            end
        end
    end

    return not checkedAny
end

local function GetStats()
    return {
        Crit        = GetCombatRating(CR_CRIT_MELEE)                    or 0,
        Haste       = GetCombatRating(CR_HASTE_MELEE)                   or 0,
        Mastery     = GetCombatRating(CR_MASTERY)                       or 0,
        Versatility = GetCombatRating(CR_VERSATILITY_DAMAGE_DONE or 29) or 0,
    }
end

-- =========================
-- CORE CHECK
-- =========================
function Potioneer_CheckHighestStat()
    if not PotioneerDB.targetStat then return end

    if not UnitAffectingCombat("player") then
        warningFrame:Hide()
        isInError = false
        return
    end

    if not IsPotionAvailable(PotioneerDB.potionItemIDs) then
        if isInError then
            warningFrame:Hide()
            isInError = false
        end
        return
    end

    local stats = GetStats()
    local highestName, highestValue = nil, -1

    for stat, value in pairs(stats) do
        if value > highestValue then
            highestName  = stat
            highestValue = value
        end
    end

    local shouldError = highestName ~= PotioneerDB.targetStat

    if shouldError and not isInError then
        warningFrame:Show()
        PlaySoundSafe(PotioneerDB.errorSound)
        isInError = true

    elseif not shouldError and isInError then
        if animGroup then animGroup:Stop() end
        warningFrame:SetAlpha(1)
        warningFrame:SetScale(1)
        warningFrame:Hide()
        PlaySoundSafe(PotioneerDB.okSound)
        isInError = false
    end
end

-- =========================
-- TICKER
-- =========================
local function StartTicker()
    if ticker then return end
    ticker = C_Timer.NewTicker(0.3, Potioneer_CheckHighestStat)
end

local function StopTicker()
    if ticker then
        ticker:Cancel()
        ticker = nil
    end
end

-- =========================
-- CONFIG WINDOW
-- =========================
local config = CreateFrame("Frame", "PotioneerConfig", UIParent, "BackdropTemplate")
config:SetSize(320, 460) -- Increased to fit zone checkboxes
config:SetPoint("CENTER")
config:SetBackdrop({
    bgFile   = "Interface/Tooltips/UI-Tooltip-Background",
    edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
    edgeSize = 12,
    insets   = { left = 3, right = 3, top = 3, bottom = 3 },
})
config:SetBackdropColor(0, 0, 0, 1)       -- black background
config:SetBackdropBorderColor(1, 0, 0, 1)    -- red border
config:Hide()
config:SetMovable(true)
config:EnableMouse(true)
config:RegisterForDrag("LeftButton")
config:SetScript("OnDragStart", config.StartMoving)
config:SetScript("OnDragStop", config.StopMovingOrSizing)
config:SetFrameStrata("HIGH")

local titleBar = config:CreateTexture(nil, "BACKGROUND")
titleBar:SetPoint("TOPLEFT",  3, -3)
titleBar:SetPoint("TOPRIGHT", -3, -3)
titleBar:SetHeight(28)
titleBar:SetColorTexture(0.7, 0, 0, 1)

local titleText = config:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
titleText:SetPoint("TOPLEFT", 12, -8)
titleText:SetText("|cffff4040Potioneer|r")

local titleClose = CreateFrame("Button", nil, config, "UIPanelCloseButton")
titleClose:SetPoint("TOPRIGHT", -2, -2)
titleClose:SetScript("OnClick", function() config:Hide() end)

local function MakeSep(parent, yOff)
    local s = parent:CreateTexture(nil, "BACKGROUND")
    s:SetPoint("TOPLEFT",  10, yOff)
    s:SetPoint("TOPRIGHT", -10, yOff)
    s:SetHeight(1)
    s:SetColorTexture(0.3, 0.25, 0.1, 0.8)
end

-- =========================
-- SESSION: TARGET STAT
-- =========================
local statLabel = config:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
statLabel:SetPoint("TOPLEFT", 12, -42)
statLabel:SetText("|cff888888TARGET STAT|r")

local statList    = { "Crit", "Haste", "Mastery", "Versatility" }
local statButtons = {}

local function RefreshStatButtons()
    for _, b in ipairs(statButtons) do
        if b.statName == PotioneerDB.targetStat then
            b:LockHighlight()
        else
            b:UnlockHighlight()
        end
    end
end

for i, statName in ipairs(statList) do
    local btn = CreateFrame("Button", nil, config, "UIPanelButtonTemplate")
    btn:SetSize(66, 26)
    btn:SetPoint("TOPLEFT", 10 + (i - 1) * 74, -58)
    btn:SetText(statName == "Versatility" and "Vers" or statName)
    btn.statName = statName
    btn:SetScript("OnClick", function()
        PotioneerDB.targetStat = statName
        RefreshStatButtons()
        print("|cffffd580Potioneer:|r Target → " .. statName)
    end)
    statButtons[i] = btn
end

MakeSep(config, -92)

-- =========================
-- SESSION: AUDIO (LSM)
-- =========================
local audioLabel = config:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
audioLabel:SetPoint("TOPLEFT", 12, -100)
audioLabel:SetText("|cff888888AUDIO|r")

local errorSoundText, okSoundText
local soundPicker = CreateFrame("Frame", "PotioneerSoundPicker", config, "BackdropTemplate")
soundPicker:SetSize(280, 300)
soundPicker:SetPoint("LEFT", config, "RIGHT", 10, 0)
soundPicker:SetBackdrop({
    bgFile   = "Interface/Tooltips/UI-Tooltip-Background",
    edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
    edgeSize = 12,
    insets   = { left = 3, right = 3, top = 3, bottom = 3 },
})
soundPicker:SetBackdropColor(0, 0, 0, 0.95)
soundPicker:Hide()

local pickerTitle = soundPicker:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
pickerTitle:SetPoint("TOP", 0, -12)
pickerTitle:SetText("Select Sound")

local pickerClose = CreateFrame("Button", nil, soundPicker, "UIPanelCloseButton")
pickerClose:SetPoint("TOPRIGHT", -2, -2)
pickerClose:SetScript("OnClick", function() soundPicker:Hide() end)

local scrollFrame = CreateFrame("ScrollFrame", nil, soundPicker, "UIPanelScrollFrameTemplate")
scrollFrame:SetPoint("TOPLEFT", 15, -35)
scrollFrame:SetSize(230, 245)

local scrollContent = CreateFrame("Frame", nil, scrollFrame)
scrollContent:SetSize(230, 800)
scrollFrame:SetScrollChild(scrollContent)

local currentSettingKey = nil 
local soundListButtons = {}

local function RefreshSoundList()
    for _, btn in ipairs(soundListButtons) do btn:Hide() end
    wipe(soundListButtons)
    
    local y = -5
    local function CreateSoundButton(name)
        local btn = CreateFrame("Button", nil, scrollContent, "UIPanelButtonTemplate")
        btn:SetSize(210, 20)
        btn:SetPoint("TOPLEFT", 0, y)
        btn:SetText(name)
        btn:SetScript("OnClick", function()
            if currentSettingKey then
                PotioneerDB[currentSettingKey] = name
                PlaySoundSafe(name)
                if currentSettingKey == "errorSound" then errorSoundText:SetText(name) end
                if currentSettingKey == "okSound" then okSoundText:SetText(name) end
            end
        end)
        soundListButtons[#soundListButtons + 1] = btn
        y = y - 22
    end

    if LSM then
        for name in pairs(LSM:HashTable("sound")) do
            CreateSoundButton(name)
        end
    end
    for name, _ in pairs(fallbackSounds) do
        CreateSoundButton(name)
    end

    scrollContent:SetHeight(math.abs(y))
end

local function OpenSoundPicker(settingKey, title)
    currentSettingKey = settingKey
    pickerTitle:SetText(title)
    RefreshSoundList()
    soundPicker:Show()
end

local function CreateAudioRow(parent, yOffset, dotR, dotG, dotB, labelText, settingKey)
    local dot = parent:CreateTexture(nil, "OVERLAY")
    dot:SetSize(8, 8)
    dot:SetPoint("TOPLEFT", 14, yOffset - 2)
    dot:SetColorTexture(dotR, dotG, dotB, 1)

    local lbl = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    lbl:SetPoint("TOPLEFT", 28, yOffset - 2)
    lbl:SetText(labelText)
    lbl:SetTextColor(0.8, 0.8, 0.8)

    local currentSoundTxt = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    currentSoundTxt:SetPoint("TOPLEFT", 28, yOffset - 18)
    
    local changeBtn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    changeBtn:SetSize(80, 22)
    changeBtn:SetPoint("TOPRIGHT", -14, yOffset - 4)
    changeBtn:SetText("Choose...")
    changeBtn:SetScript("OnClick", function()
        OpenSoundPicker(settingKey, labelText)
    end)
    
    return currentSoundTxt
end

errorSoundText = CreateAudioRow(config, -120, 0.89, 0.29, 0.29, "Error Sound", "errorSound")
okSoundText    = CreateAudioRow(config, -165, 0.39, 0.77, 0.16, "OK Sound", "okSound")

MakeSep(config, -215)

-- =========================
-- SESSION: POTION CHECK
-- =========================
local potionLabel = config:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
potionLabel:SetPoint("TOPLEFT", 12, -225)
potionLabel:SetText("|cff888888POTION CHECK|r")

local itemIDDesc = config:CreateFontString(nil, "OVERLAY", "GameFontNormal")
itemIDDesc:SetPoint("TOPLEFT", 14, -245)
itemIDDesc:SetText("Potion IDs (comma separated, empty = off):")
itemIDDesc:SetTextColor(0.8, 0.8, 0.8)

local potionInput = CreateFrame("EditBox", nil, config, "InputBoxTemplate")
potionInput:SetSize(280, 20)
potionInput:SetPoint("TOPLEFT", itemIDDesc, "BOTTOMLEFT", 6, -5)
potionInput:SetAutoFocus(false)
potionInput:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
potionInput:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
potionInput:SetScript("OnEditFocusLost", function(self)
    PotioneerDB.potionItemIDs = self:GetText()
end)

MakeSep(config, -295)

-- =========================
-- SESSION: ZONE FILTER
-- =========================
local zoneLabel = config:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
zoneLabel:SetPoint("TOPLEFT", 12, -305)
zoneLabel:SetText("|cff888888ACTIVE IN|r")

-- Helper function to create zone checkboxes
local function CreateZoneCheck(parent, labelText, dbKey, x, y)
    local chk = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    chk:SetSize(26, 26)
    chk:SetPoint("TOPLEFT", x, y)
    
    local lbl = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    lbl:SetPoint("LEFT", chk, "RIGHT", 4, 0)
    lbl:SetText(labelText)
    lbl:SetTextColor(0.8, 0.8, 0.8)
    
    chk:SetScript("OnClick", function(self)
        PotioneerDB[dbKey] = self:GetChecked()
    end)
    return chk
end

local chkWorld = CreateZoneCheck(config, "Open World", "activeWorld", 10, -320)
local chkParty = CreateZoneCheck(config, "M+", "activeParty", 10, -345)
local chkRaid  = CreateZoneCheck(config, "Raid", "activeRaid", 150, -320)
local chkPvP   = CreateZoneCheck(config, "PvP", "activePvP", 150, -345)

MakeSep(config, -375)

-- =========================
-- SESSION: FRAME
-- =========================
local frameLabel = config:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
frameLabel:SetPoint("TOPLEFT", 12, -385)
frameLabel:SetText("|cff888888Frame controller|r")

local lockLabel = config:CreateFontString(nil, "OVERLAY", "GameFontNormal")
lockLabel:SetPoint("TOPLEFT", 14, -405)
lockLabel:SetText("Lock warning position")
lockLabel:SetTextColor(0.8, 0.8, 0.8)

local lockCheck = CreateFrame("CheckButton", nil, config, "UICheckButtonTemplate")
lockCheck:SetSize(26, 26)
lockCheck:SetPoint("TOPRIGHT", -14, -401)
lockCheck:SetScript("OnClick", function(self)
    PotioneerDB.locked = self:GetChecked()
    if not PotioneerDB.locked then warningFrame:Show() end
end)

-- Button Test / Close
local testBtn = CreateFrame("Button", nil, config, "UIPanelButtonTemplate")
testBtn:SetSize(156, 26)
testBtn:SetPoint("BOTTOMLEFT", 10, 12)
testBtn:SetText("Move Warning Position")
testBtn:SetScript("OnClick", function()
    -- Only show the frame and play the sound, without setting a timer to hide it
    warningFrame:Show()
    PlaySoundSafe(PotioneerDB.errorSound)
end)

local closeBtn = CreateFrame("Button", nil, config, "UIPanelButtonTemplate")
closeBtn:SetSize(130, 26)
closeBtn:SetPoint("BOTTOMRIGHT", -10, 12)
closeBtn:SetText("Close")
closeBtn:SetScript("OnClick", function() 
    soundPicker:Hide()
    config:Hide() 
    
    -- Hide and reset the warning frame when closing the menu
    warningFrame:Hide()
    if animGroup then animGroup:Stop() end
    warningFrame:SetAlpha(1)
    warningFrame:SetScale(1)
    
    -- Optional: If you still want the 'OK' sound to play when you close the config, 
    -- uncomment the line below:
    -- PlaySoundSafe(PotioneerDB.okSound)
end)
-- Refresh on open
config:SetScript("OnShow", function()
    RefreshStatButtons()
    lockCheck:SetChecked(PotioneerDB.locked)
    errorSoundText:SetText(PotioneerDB.errorSound)
    okSoundText:SetText(PotioneerDB.okSound)
    potionInput:SetText(PotioneerDB.potionItemIDs or "")
    
    chkWorld:SetChecked(PotioneerDB.activeWorld)
    chkParty:SetChecked(PotioneerDB.activeParty)
    chkRaid:SetChecked(PotioneerDB.activeRaid)
    chkPvP:SetChecked(PotioneerDB.activePvP)
end)

-- =========================
-- SLASH COMMANDS
-- =========================
SLASH_POTIONEER1 = "/pt"
SLASH_POTIONEER2 = "/potioneer"

SlashCmdList["POTIONEER"] = function(msg)
    msg = string.lower(msg or "")

    local map = {
        haste       = "Haste",
        crit        = "Crit",
        mastery     = "Mastery",
        versatility = "Versatility",
        vers        = "Versatility",
    }

    if map[msg] then
        PotioneerDB.targetStat = map[msg]
        print("|cffffd580Potioneer:|r Target → " .. map[msg])

    elseif msg == "unlock" then
        PotioneerDB.locked = false
        warningFrame:Show()
        print("|cffffd580Potioneer:|r Frame unlocked")

    elseif msg == "lock" then
        PotioneerDB.locked = true
        warningFrame:Hide()
        print("|cffffd580Potioneer:|r Frame locked")

    elseif msg == "test" then
        warningFrame:Show()
        PlaySoundSafe(PotioneerDB.errorSound)
        C_Timer.After(2, function()
            warningFrame:Hide()
            PlaySoundSafe(PotioneerDB.okSound)
        end)

    elseif msg == "config" or msg == "" then
        PotioneerConfig:Show()

    else
        print("|cffffd580Potioneer:|r available commands:")
        print("  /pt haste | crit | mastery | vers")
        print("  /pt lock | unlock | test | config")
    end
end

-- =========================
-- EVENTS
-- =========================
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")

eventFrame:SetScript("OnEvent", function(self, event, arg1)

    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        if PotioneerDB.potionItemID then
            if PotioneerDB.potionItemID > 0 then
                PotioneerDB.potionItemIDs = tostring(PotioneerDB.potionItemID)
            end
            PotioneerDB.potionItemID = nil
        end

        for k, v in pairs(defaults) do
            if PotioneerDB[k] == nil then
                PotioneerDB[k] = v
            end
        end

        warningFrame:SetPoint(
            PotioneerDB.point,
            UIParent,
            PotioneerDB.point,
            PotioneerDB.x,
            PotioneerDB.y
        )

        print("|cffffd580Potioneer|r loaded. /pt to open config.")
        return
    end
    PotioneerDB.enableAnimation = false

    if event == "PLAYER_REGEN_DISABLED" then
        -- AREA CHECK: If we are not in a tracked area, the tracker will not initialize.
        if IsValidZone() then
            StartTicker()
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        StopTicker()
        warningFrame:Hide()
        isInError = false
    end
end)