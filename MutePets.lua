local addonName, ns = ...

-- MutePetsDB.muted["imp"]["wound"] = true  -> category muted
local db

local function IsMuted(key, cat) return db.muted[key] and db.muted[key][cat] end

local function GroupState(g)
    local on, total = 0, 0
    for cat in pairs(g.cats) do
        total = total + 1
        if IsMuted(g.key, cat) then on = on + 1 end
    end
    return on, total
end

-- applied[key][cat] remembers what the engine already has, so we never repeat
-- Mute/UnmuteSoundFile calls for a state that has not changed (login does zero
-- unmute calls, and toggling only touches the categories that really changed).
local applied = {}

local function ApplyCategory(g, cat)
    local mute = IsMuted(g.key, cat) and true or false
    local a = applied[g.key]
    if not a then a = {} applied[g.key] = a end
    if (a[cat] or false) == mute then return end
    a[cat] = mute
    local fn = mute and MuteSoundFile or UnmuteSoundFile
    for _, id in ipairs(g.cats[cat]) do fn(id) end
end

local function SetGroup(g, value)
    db.muted[g.key] = db.muted[g.key] or {}
    for cat in pairs(g.cats) do
        db.muted[g.key][cat] = value or nil
        ApplyCategory(g, cat)
    end
end

local function ApplyAll()
    for _, g in ipairs(ns.GROUPS) do
        for cat in pairs(g.cats) do ApplyCategory(g, cat) end
    end
end

---------------------------------------------------------------- UI
local categoryID
local L = ns.L
local function PetName(g) return L["pet_" .. g.key] or g.name end

local function ClassColor(class)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    return c and c.colorStr and ("|c" .. c.colorStr) or "|cffffd100"
end

local function ClassState(class)
    local on, total = 0, 0
    for _, g in ipairs(ns.GROUPS) do
        if g.class == class then
            local o, t = GroupState(g)
            on, total = on + o, total + t
        end
    end
    return on, total
end

---------------------------------------------------------------- sound preview
-- Plays the sounds of one pet/category one by one, never repeating one until
-- the whole list has been heard, and logs the fileID of each one in the chat so
-- it can be found in the listfile. Muted files are unmuted just long enough to
-- be heard.
local DEV_REMUTE = 6          -- seconds before a previewed file is muted again
local devProgress = {}        -- ["imp/wound"] = index of the last sound played
local devHandle               -- handle of the sound that is playing

local function PlayNext(g, cat)
    local ids = g.cats[cat]
    local k = g.key .. "/" .. cat
    local i = (devProgress[k] or 0) + 1
    if i > #ids then
        print("|cff33ff99MutePets|r: " .. L.DEV_WRAPPED)
        i = 1
    end
    devProgress[k] = i
    local id = ids[i]
    if devHandle then StopSound(devHandle) end
    local wasMuted = IsMuted(g.key, cat)
    if wasMuted then UnmuteSoundFile(id) end
    local _, handle = PlaySoundFile(id, "SFX")
    devHandle = handle
    print(("|cff33ff99MutePets|r: %s / %s - %d/%d - fileID |cffffd100%d|r"):format(
        PetName(g), L["cat_" .. cat], i, #ids, id))
    if wasMuted then
        C_Timer.After(DEV_REMUTE, function()
            if IsMuted(g.key, cat) then MuteSoundFile(id) end
        end)
    end
end

-- Alphabetical order that ignores case and accents (Á sorts with A, Ñ after N)
local ACCENTS = {
    ["á"] = "a", ["é"] = "e", ["í"] = "i", ["ó"] = "o", ["ú"] = "u", ["ü"] = "u",
    ["à"] = "a", ["è"] = "e", ["ì"] = "i", ["ò"] = "o", ["ù"] = "u",
    ["â"] = "a", ["ê"] = "e", ["î"] = "i", ["ô"] = "o", ["û"] = "u",
    ["ã"] = "a", ["õ"] = "o", ["ç"] = "c", ["ñ"] = "n{",
    ["Á"] = "a", ["É"] = "e", ["Í"] = "i", ["Ó"] = "o", ["Ú"] = "u", ["Ñ"] = "n{",
}
local function SortKey(s)
    s = (s or ""):gsub("[\195][\128-\191]", function(c) return ACCENTS[c] or c end)
    return s:lower()
end

-- what the settings window (UI.lua) needs from this file
ns.IsMuted, ns.GroupState, ns.ClassState = IsMuted, GroupState, ClassState
ns.SetGroup, ns.ApplyCategory = SetGroup, ApplyCategory
ns.PetName, ns.SortKey, ns.PlayNext, ns.ClassColor = PetName, SortKey, PlayNext, ClassColor
function ns.ResetPreview(g, cat)
    devProgress[g.key .. "/" .. cat] = nil
    print("|cff33ff99MutePets|r: " .. L.DEV_RESET)
end

-- The options live in the window of UI.lua (/mp). The Blizzard options only hold a button that opens it.
local function BuildPanel()
    local panel = CreateFrame("Frame")
    panel.name = "MutePets"
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText(L.TITLE)
    local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -12)
    sub:SetPoint("RIGHT", panel, "RIGHT", -24, 0)
    sub:SetJustifyH("LEFT")
    sub:SetWordWrap(true)
    sub:SetText(L.SUBTITLE)
    local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    open:SetSize(220, 30)
    open:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -18)
    open:SetText(L.OPEN_WINDOW)
    open:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then HideUIPanel(SettingsPanel) end
        if ns.OpenUI then ns.OpenUI() end
    end)
    local category = Settings.RegisterCanvasLayoutCategory(panel, "MutePets")
    Settings.RegisterAddOnCategory(category)
    categoryID = category:GetID()
end

---------------------------------------------------------------- init
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
local reapplied = false
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        MutePetsDB = MutePetsDB or {}
        MutePetsDB.muted = MutePetsDB.muted or {}
        db = MutePetsDB
        ns.db = db
        -- Language: the one saved with /mp lang, otherwise the game client language
        ns.SetLocale(ns.ResolveLocale(db.lang) or GetLocale())
        ApplyAll()
        BuildPanel()
    elseif db and not reapplied then
        -- First time the world is up: apply the saved mutes again (and once more a
        -- few seconds later), in case the client dropped the calls made at login.
        reapplied = true
        local function Reapply() wipe(applied) ApplyAll() end
        Reapply()
        C_Timer.After(5, Reapply)
    end
end)

SLASH_MUTEPETS1 = "/mp"
SLASH_MUTEPETS2 = "/mutepets"
SlashCmdList.MUTEPETS = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    local lang = msg:match("^lang%s*(%a*)$")
    if lang then
        if lang == "auto" then
            db.lang = nil
        else
            local code = ns.ResolveLocale(lang)
            if not code then
                print("|cff33ff99MutePets|r: /mp lang auto | " .. table.concat(ns.LocaleList(), " | "))
                return
            end
            db.lang = code
        end
        print("|cff33ff99MutePets|r: reloading UI...")
        ReloadUI()
    elseif msg == "on" or msg == "off" then
        for _, g in ipairs(ns.GROUPS) do SetGroup(g, msg == "on") end
        if ns.RefreshUI then ns.RefreshUI() end
        print("|cff33ff99MutePets|r:", msg == "on" and L.ALL_MUTED or L.ALL_UNMUTED)
    elseif ns.OpenUI then
        ns.OpenUI()   -- the window with the shared look
    elseif categoryID then
        Settings.OpenToCategory(categoryID)
    end
end
