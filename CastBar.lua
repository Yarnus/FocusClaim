local _, ns = ...

local addon = ns.addon
local L = ns.L
local BAR_TEXTURE = "Interface\\Buttons\\WHITE8X8"

local INTERRUPTS = {
    DEATHKNIGHT = { 47528 },
    WARRIOR = { 6552 },
    WARLOCK = { 19647, 89766, 119910, 1276467, 132409 },
    SHAMAN = { 57994 },
    ROGUE = { 1766 },
    PRIEST = { 15487 },
    PALADIN = { 31935, 96231 },
    MONK = { 116705 },
    MAGE = { 2139 },
    HUNTER = { 187707, 147362 },
    EVOKER = { 351338 },
    DRUID = { 38675, 78675, 106839 },
    DEMONHUNTER = { 183752 },
}

local COLOR_KEYS = { "grey", "green", "orange", "unknown" }
local COLOR_LABELS = {
    grey = L.CASTBAR_COLOR_GREY,
    green = L.CASTBAR_COLOR_GREEN,
    orange = L.CASTBAR_COLOR_ORANGE,
    unknown = L.CASTBAR_COLOR_UNKNOWN,
}

local function GetSettings()
    return addon:GetSettings()
end

local function IsSecret(value)
    return type(issecretvalue) == "function" and issecretvalue(value)
end

local function BooleanValue(value)
    if IsSecret(value) then
        return "secret", value
    end
    if type(value) == "boolean" then
        return "plain", value
    end
    return "unknown"
end

local function EvaluateBoolean(value, falseValue, trueValue)
    local curve = C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean
    if curve then
        return curve(value, falseValue, trueValue)
    end
    local kind, plainValue = BooleanValue(value)
    if kind == "plain" then
        if plainValue then
            return trueValue
        end
        return falseValue
    end
end

local function GetClassToken()
    if UnitClassBase then
        return UnitClassBase("player")
    end
    if UnitClass then
        local _, classToken = UnitClass("player")
        return classToken
    end
end

local function FindKnownSpellBank(spellID)
    if C_SpellBook and C_SpellBook.IsSpellKnownOrInSpellBook then
        local banks = Enum and Enum.SpellBookSpellBank
        if banks and banks.Pet
            and C_SpellBook.IsSpellKnownOrInSpellBook(spellID, banks.Pet)
        then
            return "pet"
        end
        if C_SpellBook.IsSpellKnownOrInSpellBook(spellID) then
            return "player"
        end
    elseif IsSpellKnown then
        if IsSpellKnown(spellID, true) then
            return "pet"
        end
        if IsSpellKnown(spellID) then
            return "player"
        end
    end
end

local function FindInterruptSpell()
    local spells = INTERRUPTS[GetClassToken()]
    if not spells then
        return nil
    end

    local petSpell, playerSpell
    for index = 1, #spells do
        local spellID = spells[index]
        local bank = FindKnownSpellBank(spellID)
        if bank == "pet" then
            petSpell = spellID
        elseif bank == "player" then
            playerSpell = spellID
        end
    end
    return petSpell or playerSpell
end

local function GetRange(spellID)
    if not (C_Spell and C_Spell.IsSpellInRange) then
        return "unknown"
    end
    local result = C_Spell.IsSpellInRange(spellID, "focus")
    local kind, value = BooleanValue(result)
    if kind == "secret" then
        return kind, value
    elseif kind == "plain" then
        return kind, value
    end
    return "unknown"
end

local function GetCooldown(spellID)
    if not (C_Spell and C_Spell.GetSpellCooldownDuration) then
        return nil
    end
    local duration = C_Spell.GetSpellCooldownDuration(spellID)
    if duration and duration.IsZero and duration.GetRemainingDuration then
        return duration
    end
end

local function GetSpellUsability(spellID)
    if not (C_Spell and C_Spell.IsSpellUsable) then
        return "unknown"
    end
    local usable = C_Spell.IsSpellUsable(spellID)
    local kind = BooleanValue(usable)
    if kind == "plain" or kind == "secret" then
        return kind, usable
    end
    return "unknown"
end

local function ColorFromCooldown(settings, cooldown)
    local unknown = settings.castBarColors.unknown
    if not cooldown then
        return unknown.r, unknown.g, unknown.b
    end
    local ready = cooldown:IsZero()
    local curve = C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean
    if not curve and BooleanValue(ready) ~= "plain" then
        return unknown.r, unknown.g, unknown.b
    end
    local orange = settings.castBarColors.orange
    local green = settings.castBarColors.green
    return EvaluateBoolean(ready, orange.r, green.r),
        EvaluateBoolean(ready, orange.g, green.g),
        EvaluateBoolean(ready, orange.b, green.b)
end

local function ColorForInterrupt(settings, spellID)
    local unknown = settings.castBarColors.unknown
    local rangeKind, inRange = GetRange(spellID)
    if rangeKind == "unknown" then
        return unknown.r, unknown.g, unknown.b, rangeKind
    end
    local cooldown = GetCooldown(spellID)
    if not cooldown then
        return unknown.r, unknown.g, unknown.b, rangeKind
    end
    local usabilityKind, usable = GetSpellUsability(spellID)
    local curve = C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean
    if usabilityKind == "unknown" or (usabilityKind == "secret" and not curve) then
        return unknown.r, unknown.g, unknown.b, "unknown"
    end
    local orange = settings.castBarColors.orange
    if rangeKind == "plain" and not inRange then
        return orange.r, orange.g, orange.b, rangeKind, cooldown
    end

    local readyR, readyG, readyB = ColorFromCooldown(settings, cooldown)
    local usableR = EvaluateBoolean(usable, orange.r, readyR)
    local usableG = EvaluateBoolean(usable, orange.g, readyG)
    local usableB = EvaluateBoolean(usable, orange.b, readyB)
    if rangeKind == "secret" then
        if not curve then
            return unknown.r, unknown.g, unknown.b, "unknown"
        end
        return curve(inRange, orange.r, usableR),
            curve(inRange, orange.g, usableG),
            curve(inRange, orange.b, usableB),
            rangeKind, cooldown, inRange
    end
    return usableR, usableG, usableB, rangeKind, cooldown, inRange
end

local function SetTint(texture, color)
    texture:SetVertexColor(color.r, color.g, color.b, 1)
end

local function SetTintRGB(texture, r, g, b)
    texture:SetVertexColor(r, g, b, 1)
end

local frame = CreateFrame("StatusBar", "FocusClaimFocusCastBar", UIParent)
frame:SetSize(GetSettings().castBarWidth, GetSettings().castBarHeight)
frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
frame:SetStatusBarTexture(BAR_TEXTURE)
frame:SetMinMaxValues(0, 1)
frame:SetValue(0)
frame:SetFrameStrata("HIGH")
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:Hide()

local barTexture = frame:GetStatusBarTexture()
local background = frame:CreateTexture(nil, "BACKGROUND")
background:SetAllPoints(frame)
background:SetColorTexture(0.04, 0.04, 0.04, 0.9)

local iconFrame = CreateFrame("Frame", nil, frame)
iconFrame:SetSize(GetSettings().castBarHeight, GetSettings().castBarHeight)
iconFrame:SetPoint("RIGHT", frame, "LEFT", 0, 0)
local icon = iconFrame:CreateTexture(nil, "ARTWORK")
icon:SetAllPoints(iconFrame)

local readySegment = frame:CreateTexture(nil, "ARTWORK", nil, 1)
readySegment:SetTexture(BAR_TEXTURE)
readySegment:SetAlpha(0)
local uninterruptibleHost = CreateFrame("Frame", nil, frame)
uninterruptibleHost:SetAllPoints(frame)
uninterruptibleHost:SetAlpha(0)
local uninterruptibleOverlay = uninterruptibleHost:CreateTexture(nil, "ARTWORK", nil, 2)
uninterruptibleOverlay:SetAllPoints(barTexture)
uninterruptibleOverlay:SetTexture(BAR_TEXTURE)
local textLayer = CreateFrame("Frame", nil, frame)
textLayer:SetAllPoints(frame)
if textLayer.SetFrameLevel and uninterruptibleHost.GetFrameLevel then
    textLayer:SetFrameLevel(uninterruptibleHost:GetFrameLevel() + 1)
end
local timeText = textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
timeText:SetPoint("RIGHT", frame, "RIGHT", -5, 0)
timeText:SetWidth(42)
timeText:SetJustifyH("RIGHT")
local previewText = textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
previewText:SetPoint("CENTER", frame, "CENTER")
previewText:SetJustifyH("CENTER")
previewText:SetText("")
local nameText = textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
nameText:SetPoint("LEFT", frame, "LEFT", 6, 0)
nameText:SetPoint("RIGHT", timeText, "LEFT", -4, 0)
nameText:SetJustifyH("LEFT")
nameText:SetWordWrap(false)

local positioner = CreateFrame("StatusBar", nil, frame)
positioner:SetAllPoints(frame)
positioner:SetStatusBarTexture(BAR_TEXTURE)
positioner:SetAlpha(0)
local marker = CreateFrame("StatusBar", nil, frame)
marker:SetSize(GetSettings().castBarWidth, GetSettings().castBarHeight)
marker:SetStatusBarTexture(BAR_TEXTURE)
marker:SetAlpha(0)

local eventFrame = CreateFrame("Frame")
local barManager = {
    frame = frame,
    iconFrame = iconFrame,
    eventFrame = eventFrame,
    activeKind = nil,
    interruptSpell = nil,
    positioner = positioner,
    marker = marker,
    readySegment = readySegment,
    uninterruptibleOverlay = uninterruptibleOverlay,
    uninterruptibleHost = uninterruptibleHost,
    barTexture = barTexture,
    nameText = nameText,
    timeText = timeText,
    previewText = previewText,
    optionControls = {},
}
addon.castBar = barManager
ns.castBar = barManager

local function ApplyPosition()
    local settings = GetSettings()
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", settings.castBarX, settings.castBarY)
end

local function ApplySize()
    local settings = GetSettings()
    frame:SetSize(settings.castBarWidth, settings.castBarHeight)
    iconFrame:SetSize(settings.castBarHeight, settings.castBarHeight)
    marker:SetSize(settings.castBarWidth, settings.castBarHeight)
    if frame.SetClampRectInsets then
        frame:SetClampRectInsets(-settings.castBarHeight, 0, 0, 0)
    end
end

local function ApplyLock()
    local locked = GetSettings().castBarLocked
    frame:SetMovable(true)
    frame:EnableMouse(not locked)
end

local function StopCast()
    barManager.activeKind = nil
    frame:SetScript("OnUpdate", nil)
    nameText:SetText("")
    timeText:SetText("")
    readySegment:SetAlpha(0)
    uninterruptibleHost:SetAlpha(0)
    if GetSettings().castBarEnabled and not GetSettings().castBarLocked then
        frame:SetMinMaxValues(0, 1)
        frame:SetValue(1)
        SetTint(barTexture, GetSettings().castBarColors.unknown)
        iconFrame:Hide()
        previewText:SetText(L.CASTBAR_PREVIEW)
        frame:Show()
    else
        iconFrame:Hide()
        previewText:SetText("")
        frame:Hide()
    end
end

local function GetCastDuration(kind)
    if kind == "channel" then
        return UnitChannelDuration and UnitChannelDuration("focus")
    elseif kind == "empowered" then
        return (UnitEmpoweredChannelDuration
            and UnitEmpoweredChannelDuration("focus", true))
            or (UnitChannelDuration and UnitChannelDuration("focus"))
    end
    return UnitCastingDuration and UnitCastingDuration("focus")
end

local function ReadCastDetails(kind)
    if kind == "channel" or kind == "empowered" then
        if UnitChannelInfo then
            local name, _, texture, _, _, _, notInterruptible = UnitChannelInfo("focus")
            return name, texture, notInterruptible
        end
    elseif UnitCastingInfo then
        local name, _, texture, _, _, _, _, notInterruptible = UnitCastingInfo("focus")
        return name, texture, notInterruptible
    end
end

local function GetBooleanAlpha(value, falseAlpha, trueAlpha)
    local kind = BooleanValue(value)
    if kind == "secret" and not (C_CurveUtil
        and C_CurveUtil.EvaluateColorValueFromBoolean)
    then
        return nil, false
    end
    if kind == "unknown" then
        return nil, false
    end
    return EvaluateBoolean(value, falseAlpha, trueAlpha), true
end

local function ApplyUninterruptibleTint(notInterruptible)
    local kind, value = BooleanValue(notInterruptible)
    if kind == "secret" then
        SetTint(uninterruptibleOverlay, GetSettings().castBarColors.grey)
        if uninterruptibleHost.SetAlphaFromBoolean then
            uninterruptibleHost:SetAlphaFromBoolean(value, 1, 0)
            return true
        end
        local alpha, canEvaluate = GetBooleanAlpha(value, 0, 1)
        if canEvaluate then
            uninterruptibleHost:SetAlpha(alpha)
            return true
        end
        uninterruptibleHost:SetAlpha(0)
        return false
    elseif kind == "plain" then
        SetTint(uninterruptibleOverlay, GetSettings().castBarColors.grey)
        uninterruptibleHost:SetAlpha(value and 1 or 0)
        return true
    end
    uninterruptibleHost:SetAlpha(0)
    return false
end

local function ConfigureDirection(kind)
    local reverse = kind == "channel"
    local fillStyle = Enum and Enum.StatusBarFillStyle
    if fillStyle and positioner.SetFillStyle then
        positioner:SetFillStyle(reverse and fillStyle.Reverse or fillStyle.Standard)
        marker:SetFillStyle(reverse and fillStyle.Reverse or fillStyle.Standard)
    elseif positioner.SetReverseFill then
        positioner:SetReverseFill(reverse)
        marker:SetReverseFill(reverse)
    end

    local positionTexture = positioner:GetStatusBarTexture()
    local markerTexture = marker:GetStatusBarTexture()
    if not (positionTexture and markerTexture) then
        readySegment:ClearAllPoints()
        return
    end
    marker:ClearAllPoints()
    readySegment:ClearAllPoints()
    -- If the cooldown ends after the cast, crossed anchors collapse the ready window.
    if reverse then
        marker:SetPoint("RIGHT", positionTexture, "LEFT")
        readySegment:SetPoint("LEFT", frame, "LEFT", 0, 0)
        readySegment:SetPoint("RIGHT", markerTexture, "LEFT")
    else
        marker:SetPoint("LEFT", positionTexture, "RIGHT")
        readySegment:SetPoint("LEFT", markerTexture, "RIGHT")
        readySegment:SetPoint("RIGHT", frame, "RIGHT", 0, 0)
    end
    readySegment:SetPoint("TOP", frame, "TOP", 0, 0)
    readySegment:SetPoint("BOTTOM", frame, "BOTTOM", 0, 0)
end

local function HideReadySegment()
    readySegment:SetAlpha(0)
end

local function UpdateReadySegment(duration, cooldown, rangeKind, inRange, notInterruptible)
    SetTint(readySegment, GetSettings().castBarColors.green)
    if not (duration and duration.GetTotalDuration and duration.GetElapsedDuration
        and cooldown and cooldown.GetRemainingDuration
        and positioner.SetMinMaxValues and positioner.SetValue
        and marker.SetMinMaxValues and marker.SetValue
    ) then
        HideReadySegment()
        return
    end
    local rangeBooleanKind = rangeKind
    if rangeBooleanKind == "unknown" or rangeBooleanKind == "plain" and not inRange then
        HideReadySegment()
        return
    end
    local kickProtectedKind = BooleanValue(notInterruptible)
    if kickProtectedKind == "unknown" then
        HideReadySegment()
        return
    end

    local total = duration:GetTotalDuration()
    positioner:SetMinMaxValues(0, total)
    positioner:SetValue(duration:GetElapsedDuration())
    marker:SetMinMaxValues(0, total)
    marker:SetValue(cooldown:GetRemainingDuration())

    local offCooldown = cooldown:IsZero()
    local alpha, canEvaluate = GetBooleanAlpha(offCooldown, 1, 0)
    if not canEvaluate then
        HideReadySegment()
        return
    end
    if rangeBooleanKind == "secret" then
        alpha, canEvaluate = GetBooleanAlpha(inRange, 0, alpha)
        if not canEvaluate then
            HideReadySegment()
            return
        end
    end
    alpha, canEvaluate = GetBooleanAlpha(notInterruptible, alpha, 0)
    if not canEvaluate then
        HideReadySegment()
        return
    end
    readySegment:SetAlpha(alpha)
end

local function ApplyInterruptTint(duration, notInterruptible, interruptionKnown)
    local settings = GetSettings()
    if not interruptionKnown or not barManager.interruptSpell then
        SetTint(barTexture, settings.castBarColors.unknown)
        HideReadySegment()
        return
    end

    local r, g, b, rangeKind, cooldown, inRange = ColorForInterrupt(
        settings,
        barManager.interruptSpell
    )
    SetTintRGB(barTexture, r, g, b)
    if not cooldown then
        HideReadySegment()
        return
    end
    UpdateReadySegment(duration, cooldown, rangeKind, inRange, notInterruptible)
end

local function UpdateActiveCast(configureTimer)
    local kind = barManager.activeKind
    if not kind then
        return
    end
    local duration = GetCastDuration(kind)
    local name, texture, notInterruptible = ReadCastDetails(kind)
    if not duration and not IsSecret(name) and name == nil then
        StopCast()
        return
    end
    if duration then
        if configureTimer then
            if frame.SetTimerDuration and Enum and Enum.StatusBarTimerDirection then
                frame:SetReverseFill(false)
                local direction = kind == "channel"
                    and Enum.StatusBarTimerDirection.RemainingTime
                    or Enum.StatusBarTimerDirection.ElapsedTime
                frame:SetTimerDuration(duration, nil, direction)
            end
            ConfigureDirection(kind)
        end
        if duration.GetRemainingDuration then
            timeText:SetFormattedText("%.1f", duration:GetRemainingDuration())
        else
            timeText:SetText("")
        end
    else
        timeText:SetText("")
    end

    nameText:SetText(name)
    icon:SetTexture(texture)
    local interruptionKind = BooleanValue(notInterruptible)
    local interruptionKnown = ApplyUninterruptibleTint(notInterruptible)
        and interruptionKind ~= "unknown"
    ApplyInterruptTint(duration, notInterruptible, interruptionKnown)
end

local sinceUpdate = 0
local function OnCastBarUpdate(_, elapsed)
    if not GetSettings().castBarEnabled or not barManager.activeKind then
        StopCast()
        return
    end
    sinceUpdate = sinceUpdate + elapsed
    if sinceUpdate < 0.1 then
        return
    end
    sinceUpdate = 0
    UpdateActiveCast(false)
end

local function StartCast(kind, preserveSpell)
    if not GetSettings().castBarEnabled then
        return
    end
    barManager.activeKind = kind
    if not preserveSpell or not barManager.interruptSpell then
        barManager.interruptSpell = FindInterruptSpell()
    end
    sinceUpdate = 0
    iconFrame:Show()
    previewText:SetText("")
    frame:Show()
    frame:SetScript("OnUpdate", OnCastBarUpdate)
    UpdateActiveCast(true)
end

local function FindCurrentCast()
    local empowered = UnitEmpoweredChannelDuration
        and UnitEmpoweredChannelDuration("focus", true)
    if empowered then
        return "empowered"
    end
    local channel = UnitChannelDuration and UnitChannelDuration("focus")
    if channel then
        return "channel"
    end
    local cast = UnitCastingDuration and UnitCastingDuration("focus")
    if cast then
        return "cast"
    end
end

local function RefreshCurrentCast()
    if not GetSettings().castBarEnabled then
        StopCast()
        return
    end
    local kind = FindCurrentCast()
    if not kind then
        StopCast()
        return
    end
    StartCast(kind)
end

local function RefreshActiveCast(refreshSpell)
    if not GetSettings().castBarEnabled or not barManager.activeKind then
        return
    end
    if refreshSpell then
        barManager.interruptSpell = FindInterruptSpell()
    end
    UpdateActiveCast(false)
end

local SyncEvents

function barManager:SettingsChanged()
    SyncEvents()
    ApplyLock()
    ApplySize()
    ApplyPosition()
    if GetSettings().castBarEnabled then
        self.interruptSpell = FindInterruptSpell()
        RefreshCurrentCast()
    else
        StopCast()
    end
end

function barManager:OptionChanged(setting)
    if setting == "castBarEnabled" then
        SyncEvents()
        if GetSettings().castBarEnabled then
            self.interruptSpell = FindInterruptSpell()
            RefreshCurrentCast()
        else
            StopCast()
        end
    elseif setting == "castBarLocked" then
        ApplyLock()
        if not self.activeKind then
            StopCast()
        end
    end
end

function barManager:SizeChanged()
    ApplySize()
    if self.activeKind then
        UpdateActiveCast(true)
    end
end

function barManager:ColorsChanged()
    if self.activeKind then
        UpdateActiveCast(false)
    elseif GetSettings().castBarEnabled and not GetSettings().castBarLocked then
        SetTint(barTexture, GetSettings().castBarColors.unknown)
    end
end

function barManager:BuildOptions(parent, y)
    local header = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header:SetPoint("TOPLEFT", 20, y)
    header:SetText(L.CASTBAR_HEADER)

    local function CreateCheck(setting, labelText, offset)
        local check = CreateFrame("CheckButton", nil, parent,
            "InterfaceOptionsCheckButtonTemplate")
        check:SetPoint("TOPLEFT", 16, y - offset)
        local label = check.Text or parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        if not check.Text then
            label:SetPoint("LEFT", check, "RIGHT", 0, 0)
        end
        label:SetText(labelText)
        check:SetScript("OnClick", function(self)
            GetSettings()[setting] = not not self:GetChecked()
            barManager:OptionChanged(setting)
        end)
        self.optionControls[setting] = { check = check }
    end

    CreateCheck("castBarEnabled", L.CASTBAR_ENABLE, 28)
    CreateCheck("castBarLocked", L.CASTBAR_LOCK, 56)

    local function CreateSizeInput(setting, labelText, x, offset)
        local limits = ns.castBarSizeLimits[setting]
        local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("TOPLEFT", x, y - offset)
        label:SetText(labelText:format(limits.min, limits.max))
        local input = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
        input:SetSize(60, 24)
        input:SetPoint("LEFT", label, "RIGHT", 12, 0)
        input:SetAutoFocus(false)
        input:SetNumeric(true)
        input:SetMaxLetters(3)
        input:SetScript("OnEnterPressed", function(self)
            self:ClearFocus()
        end)
        input:SetScript("OnEscapePressed", function(self)
            self:SetText(tostring(GetSettings()[setting]))
            self:ClearFocus()
        end)
        input:SetScript("OnEditFocusLost", function(self)
            local value = tonumber(self:GetText())
            if value and value >= limits.min and value <= limits.max and value % 1 == 0 then
                if GetSettings()[setting] ~= value then
                    GetSettings()[setting] = value
                    barManager:SizeChanged()
                end
            end
            self:SetText(tostring(GetSettings()[setting]))
        end)
        self.optionControls[setting] = { input = input }
    end

    CreateSizeInput("castBarWidth", L.CASTBAR_WIDTH, 20, 92)
    CreateSizeInput("castBarHeight", L.CASTBAR_HEIGHT, 245, 92)

    local colorsHeader = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    colorsHeader:SetPoint("TOPLEFT", 20, y - 130)
    colorsHeader:SetText(L.CASTBAR_COLORS)
    for index = 1, #COLOR_KEYS do
        local key = COLOR_KEYS[index]
        local col = (index - 1) % 2
        local row = math.floor((index - 1) / 2)
        local colX = col == 0 and 20 or 245
        local rowY = y - 158 - row * 34
        local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("TOPLEFT", colX, rowY)
        label:SetText(COLOR_LABELS[key])
        local button = CreateFrame("Button", nil, parent)
        button:SetSize(32, 18)
        button:SetPoint("TOPLEFT", colX + 165, rowY + 2)
        local border = button:CreateTexture(nil, "BACKGROUND")
        border:SetAllPoints(button)
        border:SetColorTexture(0.7, 0.7, 0.7, 0.8)
        button.swatch = button:CreateTexture(nil, "ARTWORK")
        button.swatch:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
        button.swatch:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
        button:SetScript("OnClick", function()
            self:OpenColorPicker(key, button.swatch)
        end)
        self.optionControls["color:" .. key] = {
            button = button,
            swatch = button.swatch,
            key = key,
        }
    end
end

function barManager:RefreshOptions()
    local settings = GetSettings()
    for setting, control in pairs(self.optionControls) do
        if control.check then
            control.check:SetChecked(settings[setting])
        elseif control.input then
            control.input:SetText(tostring(settings[setting]))
        elseif control.swatch then
            local color = settings.castBarColors[control.key]
            control.swatch:SetColorTexture(color.r, color.g, color.b, 1)
        end
    end
end

function barManager:OpenColorPicker(key, swatch)
    if not (ColorPickerFrame and (ColorPickerFrame.SetupColorPickerAndShow
        or ColorPickerFrame.SetColorRGB))
    then
        return
    end
    local current = GetSettings().castBarColors[key]
    local previous = { r = current.r, g = current.g, b = current.b }
    local function ApplyColor(r, g, b)
        if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then
            return
        end
        GetSettings().castBarColors[key] = { r = r, g = g, b = b }
        swatch:SetColorTexture(r, g, b, 1)
        barManager:ColorsChanged()
    end
    local function ReadPickerColor()
        if ColorPickerFrame.GetColorRGB then
            ApplyColor(ColorPickerFrame:GetColorRGB())
        end
    end
    local function CancelColor(values)
        local color = values or previous
        ApplyColor(color.r or color[1], color.g or color[2], color.b or color[3])
    end
    if ColorPickerFrame.SetupColorPickerAndShow then
        ColorPickerFrame:SetupColorPickerAndShow({
            r = current.r,
            g = current.g,
            b = current.b,
            hasOpacity = false,
            swatchFunc = ReadPickerColor,
            cancelFunc = CancelColor,
        })
    else
        ColorPickerFrame.func = ReadPickerColor
        ColorPickerFrame.cancelFunc = CancelColor
        ColorPickerFrame.hasOpacity = false
        ColorPickerFrame.previousValues = { current.r, current.g, current.b }
        ColorPickerFrame:SetColorRGB(current.r, current.g, current.b)
        ColorPickerFrame:Show()
    end
end

frame:SetScript("OnDragStart", function(self)
    if not GetSettings().castBarLocked then
        self:StartMoving()
    end
end)
frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local x, y = self:GetCenter()
    local parentX, parentY = UIParent:GetCenter()
    if x and y and parentX and parentY then
        local settings = GetSettings()
        settings.castBarX = math.floor(x - parentX + 0.5)
        settings.castBarY = math.floor(y - parentY + 0.5)
        ApplyPosition()
    end
end)
frame:SetScript("OnHide", function(self)
    self:StopMovingOrSizing()
end)

local START_EVENTS = {
    UNIT_SPELLCAST_START = "cast",
    UNIT_SPELLCAST_CHANNEL_START = "channel",
    UNIT_SPELLCAST_EMPOWER_START = "empowered",
}
local UPDATE_EVENTS = {
    UNIT_SPELLCAST_DELAYED = "cast",
    UNIT_SPELLCAST_CHANNEL_UPDATE = "channel",
    UNIT_SPELLCAST_EMPOWER_UPDATE = "empowered",
}
local STOP_EVENT_KINDS = {
    UNIT_SPELLCAST_STOP = "cast",
    UNIT_SPELLCAST_INTERRUPTED = "any",
    UNIT_SPELLCAST_CHANNEL_STOP = "channel",
    UNIT_SPELLCAST_EMPOWER_STOP = "empowered",
}
local REFRESH_EVENTS = {
    UNIT_SPELLCAST_INTERRUPTIBLE = true,
    UNIT_SPELLCAST_NOT_INTERRUPTIBLE = true,
}
local UNIT_EVENTS = {
    UNIT_SPELLCAST_FAILED = true,
}
for event in pairs(START_EVENTS) do UNIT_EVENTS[event] = true end
for event in pairs(UPDATE_EVENTS) do UNIT_EVENTS[event] = true end
for event in pairs(STOP_EVENT_KINDS) do UNIT_EVENTS[event] = true end
for event in pairs(REFRESH_EVENTS) do UNIT_EVENTS[event] = true end

local GLOBAL_EVENTS = {
    "PLAYER_ENTERING_WORLD",
    "PLAYER_FOCUS_CHANGED",
    "SPELLS_CHANGED",
    "PLAYER_SPECIALIZATION_CHANGED",
    "PLAYER_TALENT_UPDATE",
    "UNIT_PET",
    "SPELL_UPDATE_COOLDOWN",
    "SPELL_UPDATE_USABLE",
}

local eventsRegistered = false
SyncEvents = function()
    local shouldRegister = GetSettings().castBarEnabled == true
    if shouldRegister == eventsRegistered then
        return
    end
    if shouldRegister then
        for index = 1, #GLOBAL_EVENTS do
            pcall(eventFrame.RegisterEvent, eventFrame, GLOBAL_EVENTS[index])
        end
        for event in pairs(UNIT_EVENTS) do
            if eventFrame.RegisterUnitEvent then
                pcall(eventFrame.RegisterUnitEvent, eventFrame, event, "focus")
            else
                pcall(eventFrame.RegisterEvent, eventFrame, event)
            end
        end
        eventsRegistered = true
    else
        if eventFrame.UnregisterAllEvents then
            pcall(eventFrame.UnregisterAllEvents, eventFrame)
        end
        eventsRegistered = false
    end
end

local function HandleEvent(_, event, ...)
    local firstArg = ...
    if not GetSettings().castBarEnabled then
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        barManager.interruptSpell = FindInterruptSpell()
        RefreshCurrentCast()
        return
    end
    if event == "PLAYER_FOCUS_CHANGED" then
        RefreshCurrentCast()
        return
    end
    if event == "UNIT_PET" then
        if firstArg ~= "player" then
            return
        end
        barManager.interruptSpell = FindInterruptSpell()
        RefreshActiveCast(false)
        return
    end
    if event == "SPELLS_CHANGED" or event == "PLAYER_SPECIALIZATION_CHANGED"
        or event == "PLAYER_TALENT_UPDATE"
    then
        barManager.interruptSpell = FindInterruptSpell()
        RefreshActiveCast(false)
        return
    end
    if event == "SPELL_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_USABLE" then
        RefreshActiveCast(false)
        return
    end
    if UNIT_EVENTS[event] then
        if firstArg ~= "focus" then
            return
        end
        if START_EVENTS[event] then
            StartCast(START_EVENTS[event], false)
        elseif UPDATE_EVENTS[event] then
            StartCast(UPDATE_EVENTS[event], true)
        elseif event == "UNIT_SPELLCAST_FAILED" then
            if barManager.activeKind == "cast" then
                local duration = GetCastDuration("cast")
                local name = ReadCastDetails("cast")
                if not duration and not IsSecret(name) and name == nil then
                    StopCast()
                end
            end
        elseif STOP_EVENT_KINDS[event] then
            local stopKind = STOP_EVENT_KINDS[event]
            if stopKind == "any" or barManager.activeKind == stopKind then
                StopCast()
            end
        else
            RefreshActiveCast(false)
        end
    end
end

eventFrame:SetScript("OnEvent", HandleEvent)

SyncEvents()
ApplyLock()
ApplySize()
ApplyPosition()
if GetSettings().castBarEnabled then
    barManager.interruptSpell = FindInterruptSpell()
    RefreshCurrentCast()
end
