-- MutePets: the options window, with the shared VPBUI look. Open it with /mp.
-- One list, like the old options panel: a collapsible band per class (its checkbox mutes the whole
-- class), a row per pet (its checkbox mutes the pet, click the row to open its sound types), and the
-- sound types in two columns, each with its own play button.
local addonName, ns = ...
local L = ns.L
local lib = _G.VPBUI
if not lib or not lib.SettingsWindow then return end
lib:SetArtPath("Interface\\AddOns\\" .. addonName .. "\\Art\\")

local classOpen, petOpen = {}, {}   -- everything starts closed
local bands, pets, intro = {}, {}, {}
local win, page

local function Version()
    local getter = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local ok, v = pcall(getter, addonName, "Version")
    return ok and v and ("v" .. v) or ""
end

local function Refresh() if win then win:Refresh() end end

---------------------------------------------------------------- pieces
-- a clickable header: it opens and closes what is under it
local function Header(parent, fill, ring, onClick)
    local b = CreateFrame("Button", nil, parent)
    lib:Decorate(b, fill, ring, 8)
    b.arrow = lib:Icon(b, "Chevron", 14)
    b.arrow:SetPoint("RIGHT", -16, 0)
    lib:Reg(b.arrow, function(self, T) self:SetVertexColor(T.ac.b[1], T.ac.b[2], T.ac.b[3], 1) end)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self) self:SetKeys(fill, "acc2") end)
    b:SetScript("OnLeave", function(self) self:SetKeys(fill, ring) end)
    return b
end

local function SetOpen(arrow, open)
    arrow:SetRotation(open and math.rad(180) or 0)
end

local function ClassBand(class)
    local band = bands[class]
    if band then return band end
    band = Header(page, "surface", "line", function() classOpen[class] = not classOpen[class] Refresh() end)
    band:SetHeight(46)
    band.check = lib:Toggle(band, function() local on = ns.ClassState(class) return on > 0 end, function()
        local on, total = ns.ClassState(class)
        local mute = on < total
        for _, g in ipairs(ns.GROUPS) do
            if g.class == class then ns.SetGroup(g, mute) end
        end
        Refresh()
    end)
    band.check:SetPoint("LEFT", 16, 0)
    band.name = lib:Text(band, "title", 16)
    band.name:SetPoint("LEFT", band.check, "RIGHT", 14, 0)
    band.name:SetLabel(ns.ClassColor(class) .. (L["class_" .. class] or class) .. "|r")
    band.count = lib:Text(band, "muted", 12)
    band.count:SetPoint("RIGHT", band.arrow, "LEFT", -14, 0)
    bands[class] = band
    return band
end

local function PetRow(g)
    local row = pets[g.key]
    if row then return row end
    row = {}
    row.head = Header(page, "inset", "border", function() petOpen[g.key] = not petOpen[g.key] Refresh() end)
    row.head:SetHeight(42)
    row.check = lib:Toggle(row.head, function() local on = ns.GroupState(g) return on > 0 end, function()
        local on = ns.GroupState(g)
        ns.SetGroup(g, on == 0)
        Refresh()
    end)
    row.check:SetPoint("LEFT", 16, 0)
    row.name = lib:Text(row.head, "text", 14)
    row.name:SetPoint("LEFT", row.check, "RIGHT", 14, 0)
    -- the breakdown: a plate with the sound types in two columns
    row.plate = lib:Surface(page, "surface", "border", 8)
    row.cells = {}
    local order = {}
    for _, cat in ipairs(ns.CATEGORY_ORDER) do if g.cats[cat] then order[#order + 1] = cat end end
    table.sort(order, function(a, b)   -- alphabetical in the current language, "Other" always last
        if (a == "other") ~= (b == "other") then return b == "other" end
        return ns.SortKey(L["cat_" .. a]) < ns.SortKey(L["cat_" .. b])
    end)
    for _, cat in ipairs(order) do
        local cell = CreateFrame("Frame", nil, row.plate)
        cell:SetHeight(36)
        cell.check = lib:Toggle(cell, function() return ns.IsMuted(g.key, cat) end, function(v)
            ns.db.muted[g.key] = ns.db.muted[g.key] or {}
            ns.db.muted[g.key][cat] = v or nil
            ns.ApplyCategory(g, cat)
            Refresh()
        end)
        cell.check:SetPoint("LEFT", 0, 0)
        cell.play = lib:Button(cell, "", "icon", function(_, button)
            if button == "RightButton" then ns.ResetPreview(g, cat) else ns.PlayNext(g, cat) end
        end)
        cell.play:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        cell.play:SetSize(28, 28)
        cell.play:SetIcon("Play", 12)
        cell.play:SetPoint("RIGHT", -10, 0)
        cell.play:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L.DEV_TIP_PLAY)
            GameTooltip:AddLine(L.DEV_TIP_RESET, 1, 1, 1)
            GameTooltip:Show()
        end)
        cell.play:HookScript("OnLeave", GameTooltip_Hide)
        cell.text = lib:Text(cell, "text", 13)
        cell.text:SetPoint("LEFT", cell.check, "RIGHT", 12, 0)
        cell.text:SetPoint("RIGHT", cell.play, "LEFT", -8, 0)
        cell.text:SetJustifyH("LEFT")
        cell.text:SetLabel(L["cat_" .. cat] .. " |cff999999( " .. #g.cats[cat] .. " )|r")
        cell.cat = cat
        row.cells[#row.cells + 1] = cell
    end
    pets[g.key] = row
    return row
end

---------------------------------------------------------------- layout
local classes
local function Layout(frame, width)
    if width < 200 then return 10 end
    local y = 0
    local function Place(f, x, h)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
        f:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -y)
        f:Show()
    end
    for _, b in pairs(bands) do b:Hide() end
    for _, p in pairs(pets) do p.head:Hide() p.plate:Hide() end

    -- master switch and a one line description
    intro.text:ClearAllPoints()
    intro.text:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -y - 6)
    intro.text:SetWidth(width - 8)
    y = y + 6 + math.max(16, intro.text:GetStringHeight()) + 10
    intro.master:ClearAllPoints()
    intro.master:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -y)
    intro.master:Refresh(false)
    y = y + 34

    for _, class in ipairs(classes) do
        local band = ClassBand(class)
        Place(band, 0)
        band.check:Refresh(false)
        SetOpen(band.arrow, classOpen[class])
        local con, ctotal = ns.ClassState(class)
        band.count:SetLabel((con > 0 and con < ctotal) and (L.PARTIAL .. " " .. con .. "/" .. ctotal) or "")
        y = y + 46 + 6
        if classOpen[class] then
            local list = {}
            for _, g in ipairs(ns.GROUPS) do if g.class == class then list[#list + 1] = g end end
            table.sort(list, function(a, b) return ns.SortKey(ns.PetName(a)) < ns.SortKey(ns.PetName(b)) end)
            for _, g in ipairs(list) do
                local row = PetRow(g)
                Place(row.head, 18)
                row.check:Refresh(false)
                local on, total = ns.GroupState(g)
                row.name:SetLabel(ns.PetName(g) .. ((on > 0 and on < total) and ("   |cff999999" .. L.PARTIAL .. " " .. on .. "/" .. total .. "|r") or ""))
                SetOpen(row.head.arrow, petOpen[g.key])
                y = y + 42 + 4
                if petOpen[g.key] then
                    local rowsNeeded = math.ceil(#row.cells / 2)
                    local plateH = rowsNeeded * 40 + 20
                    Place(row.plate, 40)
                    row.plate:SetHeight(plateH)
                    local inner = width - 40
                    for i, cell in ipairs(row.cells) do
                        local col, r = (i - 1) % 2, math.floor((i - 1) / 2)
                        cell:ClearAllPoints()
                        cell:SetPoint("TOPLEFT", row.plate, "TOPLEFT", 16 + col * (inner / 2), -10 - r * 40)
                        cell:SetWidth(inner / 2 - 24)
                        cell.check:Refresh(false)
                    end
                    y = y + plateH + 8
                end
            end
        end
        y = y + 8
    end
    return y + 10
end

---------------------------------------------------------------- window
local function Build()
    classes = {}
    for _, class in ipairs(ns.CLASS_ORDER) do classes[#classes + 1] = class end
    table.sort(classes, function(a, b) return ns.SortKey(L["class_" .. a] or a) < ns.SortKey(L["class_" .. b] or b) end)

    -- language: automatic or fixed (applied by reloading)
    local function LangValue()
        local current = ns.db.lang and ns.ResolveLocale(ns.db.lang)
        if not current then return "auto" end
        for _, c in ipairs(ns.LanguageChoices()) do
            if ns.LOCALES[c.code] == ns.LOCALES[current] then return c.code end
        end
        return "auto"
    end
    local langOptions = { { value = "auto", label = L.LANG_AUTO } }
    for _, c in ipairs(ns.LanguageChoices()) do langOptions[#langOptions + 1] = { value = c.code, label = c.name } end

    win = lib:SettingsWindow({
        name = "MutePetsWindow", title = L.TITLE, version = Version(),
        db = ns.db, styleStore = MutePetsDB,
        defaults = { theme = "blizzard", accent = "blizzard" },
        width = 760, height = 700, noSidebar = true, hideHead = true,
        language = { label = L.LANGUAGE, options = langOptions, get = LangValue,
            set = function(v)
                local code = v ~= "auto" and v or nil
                if ns.db.lang == code then return end
                ns.db.lang = code
                print("|cff33ff99MutePets|r: reloading UI...")
                ReloadUI()
            end },
        pages = { {
            key = "pets", title = L.TITLE,
            build = function(parent)
                page = CreateFrame("Frame", nil, parent)
                intro.text = lib:Text(page, "muted", 13)
                intro.text:SetJustifyH("LEFT")
                intro.text:SetWordWrap(true)
                intro.text:SetLabel(L.SUBTITLE)
                intro.master = lib:Toggle(page, function()
                    for _, g in ipairs(ns.GROUPS) do
                        local on, total = ns.GroupState(g)
                        if on < total then return false end
                    end
                    return true
                end, function(v)
                    for _, g in ipairs(ns.GROUPS) do ns.SetGroup(g, v) end
                    Refresh()
                end)
                intro.masterLabel = lib:Text(page, "accent", 15)
                intro.masterLabel:SetPoint("LEFT", intro.master, "RIGHT", 14, 0)
                intro.masterLabel:SetLabel(L.MUTE_ALL)
                return page, 10
            end,
            layout = Layout,
        } },
    })
    ns.RefreshUI = function() if win and win:IsShown() then win:Refresh() end end
end

function ns.OpenUI()
    if not ns.db then return end
    if not win then
        local ok = xpcall(Build, geterrorhandler())
        if not ok then return end
    end
    win:Toggle()
end
