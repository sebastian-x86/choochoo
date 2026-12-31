local _, ns = ...
local L = ns.L

local PAD, HEADER, HEADER_COLLAPSED, ROW_GAP = 8, 26, 6, 6
local MEDIA = "Interface\\AddOns\\ChooChoo\\Media\\"
local BAR_WIDTH, BAR_WIDTH_COMPACT = 400, 160
-- coupling length grows with the distance between two wagons (from LINK_NEAR yards on)
local LINK_NEAR = 6
-- longer trains are shown as an excerpt; hidden runs collapse into a "+N" box
local EXCERPT_FROM, NEIGHBORS = 10, 2

-- train: textures (scripts/make_media.py); boxes: coloured boxes; mini: initials only, one row
-- of at most db.miniMax items. couplerY: couplers sit at y 20 of the 32 px texture grid.
local STYLES = {
    train = { w = 60, h = 28, gapW = 34, perRow = 6, linkMin = 10, linkMax = 34, textures = true,
        outline = 2, textY = 1, couplerY = -math.floor((20 - 16) * 28 / 32 + 0.5) },
    boxes = { w = 60, h = 18, gapW = 34, perRow = 6, linkMin = 10, linkMax = 34, outline = 1, textY = 0, couplerY = 0 },
    mini = { w = 16, h = 16, gapW = 22, linkMin = 6, linkMax = 16, outline = 1, textY = 0, couplerY = 0, initials = true },
}

local function currentStyle()
    return STYLES[ns.db.trainStyle] or STYLES.train
end

local COLORS = {
    lok = { 0.85, 0.65, 0.1 },
    ok = { 0.2, 0.55, 0.3 },
    far = { 1, 0.5, 0.05 },
    broken = { 0.8, 0.15, 0.15 },
    decoupled = { 0.45, 0.45, 0.45 },
    hidden = { 0.15, 0.35, 0.2 },
}

-- bar: header with secure buttons (protected, cannot change in combat); frame: wagons below it
local bar, frame, box, divider, title, emptyText, decoupleButton
local wagons, links, barButtons = {}, {}, {}
local pendingVisibility, pendingLayout, pendingTrain
local headerWidth, displayWidth
-- current visibility state driver of the bar (secure: also hides it in combat)
local visibilityDriver
-- set while the display is being dragged, so the mouse-up does not count as a click
local dragging

local buttons = { "LeftButton", "RightButton", "MiddleButton" }
local modifiers = { "", "alt-", "ctrl-", "shift-", "alt-ctrl-", "alt-shift-", "ctrl-shift-", "alt-ctrl-shift-" }
local clickChoices = { "none" }
for _, modifier in ipairs({ "", "shift-", "ctrl-", "alt-" }) do
    for _, button in ipairs(buttons) do clickChoices[#clickChoices + 1] = modifier .. button end
end

local function clickKey(button)
    return (IsAltKeyDown() and "alt-" or "") .. (IsControlKeyDown() and "ctrl-" or "")
        .. (IsShiftKeyDown() and "shift-" or "") .. button
end

function ns.ClickLabel(key)
    if key == "none" then return L["None"] end
    local labels = { LeftButton = L["Left click"], RightButton = L["Right click"], MiddleButton = L["Middle click"] }
    local modifier, button = key:match("^(.-)(%a+Button)$")
    local label = labels[button] or key
    if modifier == "shift-" then return L["Shift + %s"]:format(label) end
    if modifier == "ctrl-" then return L["Ctrl + %s"]:format(label) end
    if modifier == "alt-" then return L["Alt + %s"]:format(label) end
    return label
end

function ns.CycleClickBinding(action)
    if InCombatLockdown() then
        ns.Print(L["Click bindings cannot be changed during combat."])
        return
    end
    local bindings = ns.db.clicks
    local index = 1
    for i, choice in ipairs(clickChoices) do
        if choice == bindings[action] then index = i; break end
    end
    for _ = 1, #clickChoices do
        index = index % #clickChoices + 1
        local choice = clickChoices[index]
        local conflict = choice ~= "none" and
            ((action == "decouple" and (choice == bindings.follow or choice == bindings.request)) or
             (action ~= "decouple" and choice == bindings.decouple))
        if not conflict then
            bindings[action] = choice
            ns.UpdateTrain()
            return
        end
    end
end

local function configureWagonClicks(w)
    for index, button in ipairs(buttons) do
        for _, modifier in ipairs(modifiers) do
            local follow = w.canFollow and ns.db.clicks.follow == modifier .. button
            w:SetAttribute(modifier .. "type" .. index, follow and "macro" or "")
            w:SetAttribute(modifier .. "macrotext" .. index,
                follow and ("/follow " .. ns.MacroTarget(w.name)) or nil)
        end
    end
end

local function linkState(st)
    if not st.following then return st.reason == "decoupled" and "decoupled" or "broken" end
    if st.dist and st.dist >= ns.db.warnDistance then return "far" end
    return "ok"
end

-- Returns a list of trains; each train is a list of names, the locomotive first.
function ns.BuildTrains()
    local children, nodes = {}, {}
    for name, st in pairs(ns.states) do
        if st.target then
            children[st.target] = children[st.target] or {}
            table.insert(children[st.target], name)
            nodes[name], nodes[st.target] = true, true
        end
    end

    local trains = {}
    for node in pairs(nodes) do
        local st = ns.states[node]
        if not (st and st.target) and children[node] then
            local list, seen = {}, {}
            local function walk(n)
                seen[n] = true
                list[#list + 1] = n
                local ch = children[n]
                if ch then
                    table.sort(ch)
                    for _, c in ipairs(ch) do
                        if not seen[c] then walk(c) end
                    end
                end
            end
            walk(node)
            trains[#trains + 1] = list
        end
    end

    table.sort(trains, function(a, b)
        local ma, mb = tContains(a, ns.me), tContains(b, ns.me)
        if ma ~= mb then return ma end
        return a[1] < b[1]
    end)
    return trains
end

local function anchorTooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    local _, y = bar:GetCenter()
    local _, screenY = UIParent:GetCenter()
    if y and screenY and y > screenY then
        GameTooltip:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -8)
    else
        GameTooltip:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 8)
    end
end

local function wagonOnEnter(self)
    anchorTooltip(self)
    if self.hiddenNames then
        GameTooltip:AddLine(L["%d more wagons"]:format(#self.hiddenNames))
        for _, n in ipairs(self.hiddenNames) do GameTooltip:AddLine(ns.Short(n), 1, 1, 1) end
        if ns.db.clicks.request ~= "none" then
            GameTooltip:AddLine(L["%s: Follow me!"]:format(ns.ClickLabel(ns.db.clicks.request)), 0.6, 0.8, 1)
        end
        GameTooltip:Show()
        return
    end
    local name = self.name
    local st = ns.states[name]
    GameTooltip:AddLine(ns.Short(name))
    if not st or not st.target then
        GameTooltip:AddLine(L["Locomotive"], 1, 0.8, 0.2)
    else
        GameTooltip:AddLine(L["Follows: %s"]:format(ns.Short(st.target)), 1, 1, 1)
        local state = linkState(st)
        if state == "decoupled" then
            GameTooltip:AddLine(L["Decoupled"], 0.7, 0.7, 0.7)
        elseif state == "broken" then
            GameTooltip:AddLine(st.reason == "range" and L["Lost – too far"] or L["Stopped"], 1, 0.2, 0.2)
        else
            GameTooltip:AddLine(ns.FormatDistance(st.dist), state == "far" and 1 or 0.3, state == "far" and 0.8 or 1, 0.3)
        end
        if ns.decoupleReq[name] then
            GameTooltip:AddLine(L["Decouple requested – waiting for them to stop"], 0.3, 0.8, 1)
        elseif st.following and ns.IsBehind(name, ns.me) then
            if ns.db.clicks.decouple ~= "none" then
                GameTooltip:AddLine(L["%s: decouple this wagon"]:format(ns.ClickLabel(ns.db.clicks.decouple)), 0.6, 0.8, 1)
            end
        end
    end
    if self.canFollow and ns.db.clicks.follow ~= "none" then
        GameTooltip:AddLine(L["%s: follow %s"]:format(ns.ClickLabel(ns.db.clicks.follow), ns.Short(name)), 0.6, 0.8, 1)
    end
    if ns.db.clicks.request ~= "none" and
        (name == ns.me or ns.db.clicks.request ~= ns.db.clicks.follow) then
        GameTooltip:AddLine(L["%s: Follow me!"]:format(ns.ClickLabel(ns.db.clicks.request)), 0.6, 0.8, 1)
    end
    if self.isLok and ns.HasWagons() and ns.db.clicks.decouple ~= "none" then
        GameTooltip:AddLine(L["%s: decouple all wagons behind you"]:format(ns.ClickLabel(ns.db.clicks.decouple)), 0.6, 0.8, 1)
    end
    GameTooltip:Show()
end

-- Left-click: follow that player (secure /follow macro, set out of combat) or "Follow me!" on
-- your own wagon; right-click: decouple that wagon, on the locomotive all wagons behind you.
local function wagonPostClick(self, button)
    if not ns.FirstClick(self) then return end
    local key = clickKey(button)
    if key == ns.db.clicks.decouple then
        if self.isLok then
            ns.Decouple()
        elseif self.name and not ns.decoupleReq[self.name] then
            local st = ns.states[self.name]
            if st and st.following and ns.IsBehind(self.name, ns.me) then ns.Decouple(self.name) end
        end
    elseif key == ns.db.clicks.follow and self.canFollow then
        ns.OnFollowClicked(self.name, "/follow " .. ns.MacroTarget(self.name))
    elseif key == ns.db.clicks.request and
        (self.name == ns.me or not self.name or ns.db.clicks.request ~= ns.db.clicks.follow) then
        ns.RequestFollow()
    end
end

local function getWagon(i)
    local w = wagons[i]
    if not w then
        w = CreateFrame("Button", nil, frame, "SecureActionButtonTemplate")
        w:RegisterForClicks("AnyUp", "AnyDown")
        w.bg = w:CreateTexture(nil, "ARTWORK")
        w.bg:SetAllPoints()
        -- outline: the same shape slightly larger behind the wagon
        w.glow = w:CreateTexture(nil, "BORDER")
        w.text = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        local font, size = w.text:GetFont()
        if font then w.text:SetFont(font, size, "OUTLINE") end
        w.text:SetWordWrap(false)
        w:SetScript("OnEnter", wagonOnEnter)
        w:SetScript("PostClick", wagonPostClick)
        w:SetScript("OnLeave", GameTooltip_Hide)
        wagons[i] = w
    end
    return w
end

local function linkWidth(st, state, style)
    local lo, hi = style.linkMin, style.linkMax
    if state == "broken" or state == "decoupled" then return hi end
    local d = st and st.dist
    if not d then return state == "far" and hi or lo end
    local range = math.max(ns.db.warnDistance - LINK_NEAR, 1)
    local f = math.min(math.max((d - LINK_NEAR) / range, 0), 1)
    return math.floor(lo + f * (hi - lo) + 0.5)
end

-- first letter of the character name (UTF-8 aware)
local function initial(name)
    local short = ns.Short(name)
    return (short:match("^[%z\1-\127\194-\244][\128-\191]*") or short):upper()
end

local function buildItems(n, keep)
    local items, gap = {}, 0
    for i = 1, n do
        if keep[i] then
            if gap == 1 then
                items[#items + 1] = i - 1
            elseif gap > 1 then
                items[#items + 1] = -gap
            end
            gap = 0
            items[#items + 1] = i
        else
            gap = gap + 1
        end
    end
    if gap == 1 then
        items[#items + 1] = n
    elseif gap > 1 then
        items[#items + 1] = -gap
    end
    return items
end

-- Indices of `train` to draw; a negative entry -n stands for n hidden wagons.
-- Trains longer than `limit` (default 10) become an excerpt. Without `limit` everything
-- important is kept; with `limit` (mini view) at most `limit` items are drawn, by priority:
-- locomotive, you, last wagon, breaks (with the wagon in front), your neighbours.
local function excerpt(train, limit)
    local n = #train
    local all = {}
    for i = 1, n do all[i] = i end
    if n <= (limit or EXCERPT_FROM) then return all end

    local me
    for i, name in ipairs(train) do
        if name == ns.me then me = i end
    end
    local prio = { 1, me or 1, n }
    for i = 2, n do
        -- breaks and long distances stay visible together with the wagon in front
        if linkState(ns.states[train[i]]) ~= "ok" then
            prio[#prio + 1] = i
            prio[#prio + 1] = i - 1
        end
    end
    if me then
        for d = 1, NEIGHBORS do
            prio[#prio + 1] = me - d
            prio[#prio + 1] = me + d
        end
    end

    local keep = {}
    for _, i in ipairs(prio) do
        if i >= 1 and i <= n and not keep[i] then
            keep[i] = true
            if limit and #buildItems(n, keep) > limit then keep[i] = nil end
        end
    end
    return buildItems(n, keep)
end

ns.TrainExcerpt = excerpt

local function getLink(i)
    local l = links[i]
    if not l then
        l = frame:CreateTexture(nil, "ARTWORK")
        l:SetHeight(2)
        links[i] = l
    end
    return l
end

function ns.TrainShown()
    return bar ~= nil and bar:IsShown()
end

local function wantShown()
    return ns.db.showTrain and
        (ns.db.alwaysShowTrain or IsInGroup() or ns.followTarget ~= nil or ns.lastTarget ~= nil)
end

local function updateVisibility()
    local driver = "hide"
    if wantShown() then driver = ns.db.hideInCombat and "[combat] hide; show" or "show" end
    if driver == visibilityDriver then
        pendingVisibility = nil
    elseif InCombatLockdown() then
        pendingVisibility = true
    else
        pendingVisibility = nil
        visibilityDriver = driver
        RegisterStateDriver(bar, "visibility", driver)
    end
end

-- Anchor by the top left corner so width changes (buttons on/off) do not move the train.
local function pinTopLeft()
    local left, top = bar:GetLeft(), bar:GetTop()
    if not (left and top) then return end
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    ns.db.trainPos = { "TOPLEFT", "BOTTOMLEFT", left, top }
end

-- class colours are remembered, the unit token may be gone later (left the group)
local classColors = {}
local function classColor(name)
    local unit = ns.UnitForName(name)
    local class
    if unit then class = select(2, UnitClass(unit)) end
    local colors = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local c = class and colors and colors[class]
    if c then classColors[name] = { c.r, c.g, c.b } end
    return classColors[name]
end

-- Fill: state colour, or the class colour (then the state shows in coupling and outline).
-- Outline: blue = asked to decouple, state colour = problem (class colours), white = you.
local function paintWagon(w, state, style)
    local fill = COLORS[state]
    local outline
    local cc = ns.db.classColors and w.name and classColor(w.name)
    if cc then
        fill = cc
        if state == "far" or state == "broken" or state == "decoupled" then outline = COLORS[state] end
    end
    local alpha = (cc and (state == "broken" or state == "decoupled")) and 0.45 or 1
    if style.textures then
        local tex = MEDIA .. (state == "lok" and "Loco" or "Wagon")
        w.bg:SetTexture(tex)
        w.bg:SetVertexColor(fill[1], fill[2], fill[3], alpha)
        w.glow:SetTexture(tex)
    else
        w.bg:SetColorTexture(fill[1], fill[2], fill[3], alpha)
        w.bg:SetVertexColor(1, 1, 1, 1)
        w.glow:SetColorTexture(1, 1, 1, 1)
    end
    if w.name and ns.decoupleReq[w.name] then
        outline = { 0.3, 0.8, 1 }
    elseif not outline and w.name and w.name == ns.me then
        outline = { 1, 1, 1 }
    end
    if outline then
        w.glow:SetVertexColor(outline[1], outline[2], outline[3], 0.95)
        w.glow:Show()
    else
        w.glow:Hide()
    end
end

local function paintLink(l, state, lw)
    local c = COLORS[state == "hidden" and "ok" or state]
    l:SetColorTexture(c[1], c[2], c[3])
    -- a broken coupling leaves a visible gap
    l:SetWidth((state == "broken" or state == "decoupled") and lw / 3 or lw)
end

-- The wagons are secure buttons: in combat they cannot move, so only colours and couplings
-- of the wagons already shown are refreshed; the full layout follows after combat.
local function repaintInCombat()
    pendingTrain = true
    local style = currentStyle()
    for _, w in ipairs(wagons) do
        if w:IsShown() and w.name then
            local st = ns.states[w.name]
            local state = w.isLok and "lok" or (st and linkState(st)) or "broken"
            paintWagon(w, state, style)
            if w.link then paintLink(w.link, state, linkWidth(st, state, style)) end
        end
    end
    decoupleButton:SetEnabled(ns.HasWagons())
end

local function layoutHeader(compact, style)
    local width = compact and (style.w + 2 * PAD) or (ns.db.trainButtons and BAR_WIDTH or BAR_WIDTH_COMPACT)
    if width ~= headerWidth then
        pinTopLeft()
        bar:SetWidth(width)
        headerWidth = width
    end
    local header = not compact and (ns.db.trainButtons or ns.db.trainTitle)
    title:SetShown(not compact and ns.db.trainTitle)
    for _, b in ipairs(barButtons) do b:SetShown(not compact and ns.db.trainButtons) end
    bar:SetHeight(header and HEADER or HEADER_COLLAPSED)
    divider:SetShown(header and true or false)
end

function ns.UpdateTrain()
    if not bar then return end
    updateVisibility()
    if not bar:IsShown() then return end
    if InCombatLockdown() then
        repaintInCombat()
        return
    end
    pendingTrain = nil

    local oldLeft, oldTop = bar:GetLeft(), bar:GetTop()
    for _, w in ipairs(wagons) do w:Hide() end
    for _, l in ipairs(links) do l:Hide() end

    local style = currentStyle()
    local limit = style.initials and math.max(ns.db.miniMax or 8, 3) or nil
    local perRow = style.perRow or limit
    local trains = ns.BuildTrains()
    local compact = #trains == 0 and ns.me ~= nil
    if compact then trains = { { ns.me } } end
    layoutHeader(compact, style)
    local count, wi, li, maxX = 0, 0, 0, 0
    local y = -PAD

    for _, train in ipairs(trains) do
        local col, x, pos = 0, PAD, 0
        for _, item in ipairs(excerpt(train, limit)) do
            local name, state, st, width, hiddenNames
            if item > 0 then
                pos = item
                name, st = train[item], ns.states[train[item]]
                state = (item == 1) and "lok" or linkState(st)
                width = style.w
            else
                hiddenNames = {}
                for k = pos + 1, pos - item do hiddenNames[#hiddenNames + 1] = train[k] end
                pos = pos - item
                state, width = "hidden", style.gapW
            end
            if col == perRow then
                col, x = 0, PAD
                y = y - style.h - ROW_GAP
            end
            -- every wagon but the locomotive gets a coupling, also at the start of a row
            local lw = 0
            if pos > 1 or item < 0 then
                lw = (item > 0) and linkWidth(st, state, style) or style.linkMin
            end
            x = x + lw

            wi = wi + 1
            local w = getWagon(wi)
            w.name, w.hiddenNames, w.isLok, w.link = name, hiddenNames, item == 1, nil
            w.canFollow = name ~= nil and name ~= ns.me and not ns.IsBehind(name, ns.me)
            configureWagonClicks(w)
            w:ClearAllPoints()
            w:SetPoint("TOPLEFT", x, y)
            w:SetSize(width, style.h)
            local o = style.outline
            w.glow:ClearAllPoints()
            w.glow:SetPoint("TOPLEFT", -o, o)
            w.glow:SetPoint("BOTTOMRIGHT", o, -o)
            w.text:ClearAllPoints()
            w.text:SetPoint("LEFT", 2, style.textY)
            w.text:SetPoint("RIGHT", -2, style.textY)
            paintWagon(w, state, style)
            if not name then
                w.text:SetText("+" .. #hiddenNames)
            else
                w.text:SetText(style.initials and initial(name) or ns.Short(name))
            end
            w:Show()

            if lw > 0 then
                li = li + 1
                local l = getLink(li)
                l:ClearAllPoints()
                l:SetPoint("LEFT", w, "LEFT", -lw, style.couplerY)
                paintLink(l, state, lw)
                l:Show()
                if item > 0 then w.link = l end
            end

            x = x + width
            maxX = math.max(maxX, x)
            col = col + 1
        end
        count = count + #train
        y = y - style.h - ROW_GAP * 2
    end

    title:SetText(L["Train: %d"]:format(count))
    decoupleButton:SetEnabled(ns.HasWagons())
    emptyText:SetShown(count == 0)
    if count == 0 then y = y - 16 end

    local width = math.max(bar:GetWidth(), maxX + PAD)
    frame:SetSize(width, -y + PAD - ROW_GAP)
    local factor = ns.db.growthDirection == "left" and 1 or (ns.db.growthDirection == "center" and 0.5 or 0)
    if displayWidth and oldLeft and oldTop and width ~= displayWidth and factor ~= 0 then
        local left = oldLeft + (displayWidth - width) * factor
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, oldTop)
        ns.db.trainPos = { "TOPLEFT", "BOTTOMLEFT", left, oldTop }
    end
    displayWidth = width
end

-- Border/background and header buttons (options). The buttons are secure: wait for combat to end.
function ns.ApplyTrainLayout()
    if not bar then return end
    box:SetShown(ns.db.trainFrame)
    if InCombatLockdown() then
        pendingLayout = true
        return
    end
    pendingLayout = nil
    ns.UpdateTrain()
end

local function createButton(text, onClick)
    local b = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function styleButton(b, width)
    b:SetSize(width, 18)
    b:SetNormalFontObject("GameFontNormalSmall")
    b:SetHighlightFontObject("GameFontHighlightSmall")
    b:SetDisabledFontObject("GameFontDisableSmall")
end

local function createFrame()
    bar = CreateFrame("Frame", "ChooChooTrainFrame", UIParent)
    bar:SetSize(BAR_WIDTH, HEADER)
    bar:SetFrameStrata("MEDIUM")
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function(f)
        if not ns.db.trainLocked and not InCombatLockdown() then
            dragging = true
            f:StartMoving()
        end
    end)
    bar:SetScript("OnDragStop", function(f)
        f:StopMovingOrSizing()
        dragging = false
        pinTopLeft()
    end)


    title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", PAD, 0)

    local refollow = ns.CreateFollowButton("ChooChooRefollowButton", bar, "desired")
    styleButton(refollow, 88)
    refollow:SetText(L["Follow again"])
    refollow:SetPoint("RIGHT", -PAD, 0)

    local followTarget = ns.CreateFollowButton("ChooChooFollowTargetButton", bar, "target")
    styleButton(followTarget, 80)
    followTarget:SetText(L["Follow target"])
    followTarget:SetPoint("RIGHT", refollow, "LEFT", -4, 0)

    local requestButton = createButton(L["Follow me!"], function() ns.RequestFollow() end)
    styleButton(requestButton, 72)
    requestButton:SetPoint("RIGHT", followTarget, "LEFT", -4, 0)

    decoupleButton = createButton(L["Decouple"], function() ns.Decouple() end)
    styleButton(decoupleButton, 72)
    decoupleButton:SetPoint("RIGHT", requestButton, "LEFT", -4, 0)
    decoupleButton:SetScript("OnEnter", function(self)
        anchorTooltip(self)
        GameTooltip:AddLine(L["Ask all wagons behind you to stop following"])
        GameTooltip:Show()
    end)
    decoupleButton:SetScript("OnLeave", GameTooltip_Hide)
    barButtons = { refollow, followTarget, requestButton, decoupleButton }

    frame = CreateFrame("Frame", nil, bar)
    frame:SetPoint("TOPLEFT", bar, "BOTTOMLEFT")
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function() bar:GetScript("OnDragStart")(bar) end)
    frame:SetScript("OnDragStop", function() bar:GetScript("OnDragStop")(bar) end)
    -- left-click on the train (not on a wagon): "Follow me!"
    local function onMouseUp(self, button)
        if clickKey(button) == ns.db.clicks.request and not dragging and self:IsMouseOver() then ns.RequestFollow() end
    end
    local function onEnter(self)
        if not ns.db.trainFrame then return end
        anchorTooltip(self)
        GameTooltip:AddLine("ChooChoo")
        if ns.db.clicks.request ~= "none" then
            GameTooltip:AddLine(L["%s: Follow me!"]:format(ns.ClickLabel(ns.db.clicks.request)), 0.6, 0.8, 1)
        end
        if not ns.db.trainLocked then GameTooltip:AddLine(L["Drag to move"], 0.6, 0.6, 0.6) end
        GameTooltip:Show()
    end
    for _, f in ipairs({ bar, frame }) do
        f:SetScript("OnMouseUp", onMouseUp)
        f:SetScript("OnEnter", onEnter)
        f:SetScript("OnLeave", GameTooltip_Hide)
    end

    box = CreateFrame("Frame", nil, bar, BackdropTemplateMixin and "BackdropTemplate" or nil)
    box:SetPoint("TOPLEFT", bar, "TOPLEFT", -4, 4)
    box:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 4, -4)
    box:SetFrameLevel(math.max(bar:GetFrameLevel() - 1, 0))
    if box.SetBackdrop then
        box:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        box:SetBackdropColor(0, 0, 0, 0.7)
        box:SetBackdropBorderColor(0.7, 0.7, 0.7, 1)
    else
        local bg = box:CreateTexture(nil, "BACKGROUND")
        bg:SetPoint("TOPLEFT", 4, -4)
        bg:SetPoint("BOTTOMRIGHT", -4, 4)
        bg:SetColorTexture(0, 0, 0, 0.7)
    end
    divider = box:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 4, 0)
    divider:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", -4, 0)
    divider:SetHeight(1)
    divider:SetColorTexture(0.7, 0.7, 0.7, 0.4)

    emptyText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    emptyText:SetPoint("TOPLEFT", PAD, -PAD)
    emptyText:SetText(L["No train yet."])

    local pos = ns.db.trainPos
    if pos then
        bar:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        bar:SetPoint("TOP", UIParent, "TOP", 0, -120)
    end
    bar:Hide()
    -- shown again by the state driver (e.g. after combat): redraw
    bar:SetScript("OnShow", function() ns.UpdateTrain() end)

    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:SetScript("OnEvent", function()
        if pendingLayout then
            ns.ApplyTrainLayout()
        elseif pendingVisibility or pendingTrain then
            ns.UpdateTrain()
        end
    end)

    ns.ApplyTrainLayout()
end

table.insert(ns.inits, createFrame)
