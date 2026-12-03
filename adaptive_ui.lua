-- Telltale keeps the backgrounds and masks as separate scene agents.
-- Resize their material layers, leaving the text and hit targets attached to
-- the agents that own them.
local reference = 16 / 9
local uiDesignAspect = 16 / 10
local layers, reported = {}, {}

local season2Background = {
    ui_background_fill = {1.053, 1},
    ui_background_fill01 = {1.053, 1},
    ui_background_fillBlack = {1.053, 1},
    ui_background_color = "viewport",
}

local season2Diorama = {
    ui_diorama_background_1 = "viewport",
    ui_diorama_background_2 = "viewport",
    ui_diorama_background_3 = "viewport",
    ui_diorama_background_4 = "viewport",
    ui_diorama_background_5 = "viewport",
}
for name, rule in pairs(season2Diorama) do season2Background[name] = rule end

local layout = {
    ["ui_menumain"] = {
        ui_menuMain_alphaGradient = {1, 1.03},
        ui_menuMain_fill = {1, 1},
        ui_menuMain_fillForeground = {1, 1},
    },
    ["ui_menu_main"] = {
        ui_menu_main_backdrop = {1, 1},
        ui_menu_audio_backdrop = {1, 1},
        ui_menu_graphics_backdrop = {1, 1},
        ui_menu_gameplay_backdrop = {1, 1},
        ui_menu_settings_backdrop = {1, 1},
        ui_menu_helpOptions_backdrop = {1, 1},
        ui_menu_main_letterboxTop = {1.01, 1, "top"},
        ui_menu_main_letterboxBottom = {1.01, 1, "bottom"},
    },
    ["ui_mainmenu_episodevignettes"] = {
        ui_vignettes_border1 = {1, 1},
        ui_vignettes_border2 = {1, 1},
        ui_vignettes_fill = {1, 1},
    },
    ["ui_background"] = season2Background,
    ["menu_main"] = season2Background,
    ["menu_main_alias"] = season2Background,
    ["menu_pause"] = season2Background,
    ["ui_diorama"] = season2Diorama,
    ["ui_menupause"] = {
        ui_menuPause_fillForeground = {1, 1},
    },
    ["ui_popupgamma"] = {
        ui_gamma_fillBackground = {1, 1},
        ui_gamma_fillForeground = {1, 1},
    },
    ["ui_dialogbox"] = {
        ui_dialogBox_overlay = {1.012, 1.012},
    },
    ["ui_seasons"] = {
        ui_seasons_background = {1, 1},
        ui_seasons_fillForeground = {1, 1},
    },
    ["ui_boot"] = {
        ui_boot_fillBackground = {1, 1},
        ui_boot_titleBackground = {1.012, 1.012},
    },
}

local function same(a, b)
    return math.abs(a - b) < 0.0001
end

local function clamp(value, minimum, maximum)
    return math.max(minimum, math.min(value, maximum))
end

local function seasonOneMouseSelection()
    return Logic and not Logic.bUsingJoystick and not Platform_IsBimodal()
        and not Platform_HasTouch() and not Platform_HasTVRemote()
        and not GetPreferences()["Touch UI"] and not ReticleUI_InCombatMode()
        and not Reticle_IsTargetLockMode()
end

local function insideInteractionDot(useable, retainingFocus)
    local dot = useable.dot
    if not dot then return false end
    local aspect = RenderGetAspectRatio()
    if not aspect or aspect <= 0 then return true end
    local point = AgentGetLogicalScreenPos(dot)
    local cursor = ReticleController_GetScreenPos()
    if not point or not cursor or point.z <= 0 then return false end
    -- The authored ring is constrained to 5–9% of the viewport height.
    -- Distances use the same units on both axes, including in portrait.
    local diameter = clamp(dotScreenHeight(dot, 1), 0.05, 0.09)
    local radius = diameter * 0.5 + (retainingFocus and 0.003 or 0)
    local x, y = (point.x - cursor.x) * aspect, point.y - cursor.y
    return x * x + y * y <= radius * radius
end

local checkedReticleUpdate
local function installSeasonOneSelection()
    local update = Reticle_Update
    local mode = mode_Reticle
    if type(update) ~= "function" or not mode or type(mode.DoAction) ~= "function"
        or type(dotScreenHeight) ~= "function" or checkedReticleUpdate == update then
        return
    end
    checkedReticleUpdate = update
    if debug and debug.getupvalue and debug.upvaluejoin then
        for index = 1, 64 do
            local name, cached = debug.getupvalue(update, index)
            if not name then break end
            if name == "CachedUseableQueue_GetCached" and type(cached) == "function" then
                local function validateCandidate(useable)
                    local valid = cached(useable)
                    if valid and useable.bestFocusCandidate and seasonOneMouseSelection()
                        and not insideInteractionDot(useable, useable == Reticle_GetAgentFocused()) then
                        useable.bestFocusCandidate = nil
                    end
                    return valid
                end
                -- Bind only this lookup inside Reticle_Update. Dialog
                -- availability and the original hint fade are still used.
                local function lookup() return validateCandidate end
                debug.upvaluejoin(update, index, lookup, 1)
                local action = mode.DoAction
                mode.DoAction = function(self, ...)
                    local focused = Reticle_GetAgentFocused()
                    if focused and seasonOneMouseSelection() and not insideInteractionDot(focused, true) then
                        return
                    end
                    return action(self, ...)
                end
                return "Season 1 mouse interaction follows the visible dot"
            end
        end
    end
    return "Season 1 mouse interaction unavailable in this script build"
end

-- Each episode uses scene-specific HUD agents. Pin the whole label pair or
-- notification together while letting the text renderer wrap localized lines.
local notifications = {
    {"ui_notification_textExclamation", "ui_notification_exclamation"},
    {"ui_notification_textQuestion", "ui_notification_question"},
    {"ui_notification_text", "ui_notification_icons"},
    {"ui_notification_choiceText", "ui_notification_choiceIcon"},
    {"ui_notification_tutorialText", "ui_notification_tutorialIcon"},
    {"ui_notification_branchText", "ui_notification_branchIcon"},
    {"ui_notification_objective_text", nil, placement = "bottom"},
}
for _, group in ipairs(notifications) do
    group.placement = group.placement or "notice"
end

local hud = {
    ui_helptext = {{ "ui_helptext_text", placement = "notice" }},
    ui_tooltip = {{ "ui_tooltip_verb", nil, "ui_tooltip_noun", placement = "bottom" }},
    ui_notification = notifications,
    ui_reticle = {{ "ui_reticle_textVerb", nil, "ui_reticle_textNoun", placement = "bottom" }},
    ui_subtitle = {
        { "ui_subtitle_text", placement = "caption" },
        { "ui_subtitle_text_top", placement = "caption" },
        { "ui_subtitle_text1", placement = "caption" },
        { "ui_subtitle_text2", placement = "caption" },
        { "ui_subtitle_text3", placement = "caption" },
    },
}

local hudState = {}

local function samePosition(a, b)
    return same(a.x, b.x) and same(a.y, b.y) and same(a.z, b.z)
end

local function project(camera, world)
    return CameraGetLogicalScreenPos(camera, world)
end

local function localBounds(camera, agent, low, high, current, authored)
    local a = project(camera, AgentLocalToWorld(agent, Vector(low.x, low.y, low.z or 0)))
    local b = project(camera, AgentLocalToWorld(agent, Vector(high.x, high.y, high.z or 0)))
    if not a or not b then return end
    return math.min(a.x, b.x) + authored.x - current.x,
           math.min(a.y, b.y) + authored.y - current.y,
           math.max(a.x, b.x) + authored.x - current.x,
           math.max(a.y, b.y) + authored.y - current.y
end

local function measureHud(name, isText, camera, aspect, seen, topAligned)
    if not name then return end
    local agent = AgentFind(name)
    if not agent then return end
    seen[name] = true
    if AgentIsHidden(agent) then return end
    if topAligned then
        local current = AgentGetProperty(agent, "Text Alignment Vertical")
        if current ~= "Top" and current ~= 1 and current ~= 0 then
            AgentSetProperty(agent, "Text Alignment Vertical", "Top")
        end
    end
    local world = AgentGetWorldPos(agent)
    local current = project(camera, world)
    if not current or current.z <= 0 then return end

    local state = hudState[name]
    if not state then
        state = {}
        hudState[name] = state
    end
    if not state.position or not samePosition(world, state.position) then
        state.authored = world
    end
    local authored = project(camera, state.authored)
    if not authored then return end

    local left, top, right, bottom = authored.x, authored.y, authored.x, authored.y
    local widthUnit
    if isText then
        local low, high = TextGetExtents(agent)
        if not low or not high or high.x <= low.x then return end
        local ref = AgentGetProperty(agent, "Text Reference Screen Size")
        local orientation = AgentGetProperty(agent, "Text Orientation")
        if orientation == 2 then
            left, top, right, bottom = localBounds(camera, agent, low, high, current, authored)
            local unit = project(camera, AgentLocalToWorld(agent, Vector(1, 0, 0)))
            if unit then widthUnit = math.abs(unit.x - current.x) end
        elseif ref and ref.y > 0 then
            -- Screen-facing bounds use reference pixels. Match the uniform
            -- fit used by the screen-text projection on narrow viewports.
            local y = math.min(1, aspect / uiDesignAspect) / ref.y
            local x = y / aspect
            local offset = AgentGetProperty(agent, "Text Screen Space Offset")
            local ox, oy = offset and offset.x or 0, offset and offset.y or 0
            left, right = authored.x + (low.x + ox) * x, authored.x + (high.x + ox) * x
            top, bottom = authored.y - (high.y + oy) * y, authored.y - (low.y + oy) * y
            -- The wrap box is measured before Text Scale is applied.
            widthUnit = 100 * x
        end
        if not widthUnit or widthUnit < 0.00001 or not left then return end
    end
    return {
        agent = agent, state = state, world = world, authored = authored,
        left = left, top = top, right = right, bottom = bottom, widthUnit = widthUnit,
    }
end

local function offsetHudPosition(camera, origin, point, dx, dy)
    if same(dx, 0) and same(dy, 0) then return origin end
    local x = project(camera, Vector(origin.x + 1, origin.y, origin.z))
    local y = project(camera, Vector(origin.x, origin.y + 1, origin.z))
    if not x or not y then return end
    local xx, xy = x.x - point.x, x.y - point.y
    local yx, yy = y.x - point.x, y.y - point.y
    local determinant = xx * yy - xy * yx
    if math.abs(determinant) < 0.0000001 then return end
    return Vector(origin.x + (dx * yy - dy * yx) / determinant,
                  origin.y + (dy * xx - dx * xy) / determinant, origin.z)
end

local function shiftHud(item, camera, dx, dy)
    local state = item.state
    local target = offsetHudPosition(camera, state.authored, item.authored, dx, dy)
    if not target then return end
    if not samePosition(item.world, target) then AgentSetWorldPos(item.agent, target) end
    state.position = target
end

local function limitHudText(item, available, height, aspect)
    local agent, state = item.agent, item.state
    local width = AgentGetProperty(agent, "Text Width")
    local scale = AgentGetProperty(agent, "Text Scale")
    local text = AgentGetProperty(agent, "Text String")
    local node = AgentGetProperty(agent, "Text Dialog 2.0 Node Name")
    if type(scale) ~= "number" or scale <= 0 then return end
    if not state.scale or not same(state.scale, scale) then state.originalScale = scale end
    local changed = state.aspect ~= aspect or state.text ~= text or state.node ~= node
    state.aspect, state.text, state.node = aspect, text, node
    state.scale = scale
    if type(width) == "number" then
        if not state.width or not same(state.width, width) then state.originalWidth = width end
        local widthUnit = item.widthUnit * state.originalScale
        local limit = math.max(0.1, available / widthUnit - 0.03)
        if state.originalWidth > 0 then limit = math.min(limit, state.originalWidth) end
        if not same(width, limit) then
            AgentSetProperty(agent, "Text Width", limit)
            changed = true
        end
        state.width = limit
    end
    local fitted = scale
    if changed then
        fitted = state.originalScale
    else
        -- Long unbreakable words and some legacy fonts can exceed a wrap
        -- box. In that case use the same scale for both glyph axes.
        local w, h = item.right - item.left, item.bottom - item.top
        local fit = math.min(1, available / w, h > 0 and height / h or 1)
        if fit < 0.999 then fitted = scale * fit * 0.99 end
    end
    if not same(fitted, scale) then
        AgentSetProperty(agent, "Text Scale", fitted)
        state.scale = fitted
    end
end

local function captionWidth(item, margin)
    local alignment = AgentGetProperty(item.agent, "Text Alignment Horizontal")
    if alignment == "Centered" or alignment == 2 then
        local anchor = item.authored.x
        local x = clamp(anchor, margin + 0.05, 1 - margin - 0.05)
        return x - anchor, 2 * math.min(x - margin, 1 - margin - x)
    end
    if alignment == "Right Justified" or alignment == 3 then
        local right = clamp(item.right, margin + 0.05, 1 - margin)
        return right - item.right, right - margin
    end
    local left = clamp(item.left, margin, 1 - margin - 0.05)
    return left - item.left, 1 - margin - left
end

local function fitHud(scene, groups, aspect, seen, messages)
    local camera = SceneGetCamera(scene)
    if not camera then return end
    -- Match horizontal and vertical inset in pixels using the shorter side.
    local marginX = 0.05 * math.min(1, 1 / aspect)
    local marginY = 0.05 * math.min(1, aspect)
    for _, group in ipairs(groups) do
        local notice, caption = group.placement == "notice", group.placement == "caption"
        local first = measureHud(group[1], true, camera, aspect, seen, notice)
        local second = measureHud(group[3], true, camera, aspect, seen)
        local icon = measureHud(group[2], false, camera, aspect, seen)
        if first or second then
            local items = {}
            if first then items[#items+1] = first end
            if second then items[#items+1] = second end
            local left, top, bottom = 1, 1, 0
            for _, item in ipairs(items) do
                left = math.min(left, item.left)
                top = math.min(top, item.top)
                bottom = math.max(bottom, item.bottom)
            end
            local dx = marginX - left
            local dy = 1 - marginY - bottom
            local captionAvailable
            if notice then
                local lineTop = marginY * 1.4
                dx = (icon and 2 or 1) * marginX - left
                dy = lineTop - top
                if icon then
                    local uiFit = math.min(1, aspect / (16 / 10))
                    -- The notice font's reported top is above its display
                    -- anchor, while the glyph ink starts near the baseline.
                    dy = dy + 0.0185 * uiFit
                    shiftHud(icon, camera, 1.44 * marginX - icon.authored.x,
                             lineTop + 0.0125 * uiFit - icon.authored.y)
                end
            elseif caption then
                dx, captionAvailable = captionWidth(first, marginX)
                dy = clamp(0, marginY - top, 1 - marginY - bottom)
            end
            for _, item in ipairs(items) do
                shiftHud(item, camera, dx, dy)
                local available = captionAvailable
                                  or math.max(0.01, 1 - marginX - item.left - dx)
                limitHudText(item, available, 1 - 2 * marginY, aspect)
            end
            local key = scene .. "/" .. group[1]
            if not reported[key] then
                messages[#messages+1] = "Safe HUD margins " .. key
                reported[key] = true
            end
        end
    end
end

local function safeMargins(aspect, fraction)
    return fraction * math.min(1, 1 / aspect), fraction * math.min(1, aspect)
end

local function edgeOffset(low, high, margin)
    local minimum, maximum = margin - low, 1 - margin - high
    if minimum > maximum then return (minimum + maximum) * 0.5 end
    return clamp(0, minimum, maximum)
end

local function modelBounds(camera, agent, center, padX, padY)
    local low = AgentGetProperty(agent, "Extents Min")
    local high = AgentGetProperty(agent, "Extents Max")
    if low and high and (high.x > low.x or high.y > low.y) then
        local left, top, right, bottom = localBounds(camera, agent, low, high, center, center)
        if left and right > left and bottom > top then return left, top, right, bottom end
    end
    return center.x - padX, center.y - padY, center.x + padX, center.y + padY
end

local popupRoot = "ui_reticle_expandParent"
local popupParts = {"ui_reticle_expandDefault", "ui_reticle_expandAction", "ui_reticle_actionTriggerRight"}
for slot = 1, 4 do
    popupParts[#popupParts+1] = "ui_reticle_icon" .. slot
    popupParts[#popupParts+1] = "ui_reticle_expandDefaultFacebutton" .. slot
end

local function fitSeasonThreePopup(root)
    local aspect = RenderGetAspectRatio()
    if not aspect or aspect <= 0 then return end
    local camera = SceneGetCamera("ui_reticle.scene")
    if not camera then return end
    local world = AgentGetWorldPos(root)
    local center = project(camera, world)
    if not center or center.z <= 0 then return end
    local probeX, probeY = safeMargins(aspect, 0.27)
    if center.x > probeX and center.x < 1 - probeX and center.y > probeY and center.y < 1 - probeY then
        return
    end

    local padX, padY = safeMargins(aspect, 0.055)
    local left, right, top, bottom = center.x - padX, center.x + padX, center.y - padY, center.y + padY
    for _, name in ipairs(popupParts) do
        local part = AgentFind(name)
        if part and not AgentIsHidden(part) then
            local point = project(camera, AgentGetWorldPos(part))
            if point and point.z > 0 then
                local l, t, r, b = modelBounds(camera, part, point, padX * 0.4, padY * 0.4)
                left, top, right, bottom = math.min(left, l), math.min(top, t),
                                           math.max(right, r), math.max(bottom, b)
            end
        end
    end

    local marginX, marginY = safeMargins(aspect, 0.025)
    local target = offsetHudPosition(camera, world, center, edgeOffset(left, right, marginX),
                                     edgeOffset(top, bottom, marginY))
    if target and not samePosition(world, target) then
        AgentSetWorldPos(root, target)
        return true
    end
end

local function findUpvalue(fn, key)
    for index = 1, 64 do
        local name, value = debug.getupvalue(fn, index)
        if not name then return end
        if name == key then return index, value end
    end
end

local function fromProject(fn, project)
    if type(fn) ~= "function" or not debug or not debug.getinfo then return false end
    local info = debug.getinfo(fn, "S")
    return info and info.source:lower():find(project, 1, true) ~= nil
end

local checkedSeasonThreeInterface, seasonThreePopupMoved, seasonThreePopupError
local function installSeasonThreePopup(update)
    if update == checkedSeasonThreeInterface or not debug.getupvalue or not debug.upvaluejoin then return end
    checkedSeasonThreeInterface = update
    local _, positions = findUpvalue(update, "ReticleUpdatePositions")
    if type(positions) ~= "function" then return end
    local index, originalEnv = findUpvalue(positions, "_ENV")
    local rootIndex = findUpvalue(positions, "reticleExpandedParent")
    if not rootIndex or not index or type(originalEnv) ~= "table" then return end
    local nativeSet = originalEnv.AgentSetWorldPosFromLogicalScreenPos
    if type(nativeSet) ~= "function" then return end

    -- Give only the native position callback a private environment. Its
    -- expanded-menu setter is the only call changed, even within Season 3.
    local disabled = false
    local env = setmetatable({
        AgentSetWorldPosFromLogicalScreenPos = function(agent, ...)
            nativeSet(agent, ...)
            if not disabled and agent and AgentGetName(agent) == popupRoot then
                local ok, moved = pcall(fitSeasonThreePopup, agent)
                if ok then
                    seasonThreePopupMoved = moved or seasonThreePopupMoved
                else
                    disabled = true
                    seasonThreePopupError = tostring(moved)
                end
            end
        end,
    }, {__index = originalEnv})
    local function environment() return env end
    debug.upvaluejoin(positions, index, environment, 1)
    return "Season 3 action icons use viewport-safe bounds"
end

local noticeIcons = {
    "ui_notification_movementIconController",
    "ui_notification_movementIconKeyboard",
    "ui_notification_movementIconTouch",
}

local function fitSeasonThreeNotice(scene, aspect, seen)
    local camera = SceneGetCamera(scene)
    local root = AgentFind("ui_notification_parent")
    if not camera or not root then return end
    local text = measureHud("ui_notification_text", true, camera, aspect, seen)
    if not text then return end
    local left, top, right, bottom = text.left, text.top, text.right, text.bottom
    local x, y = safeMargins(aspect, 0.045)
    for _, name in ipairs(noticeIcons) do
        local item = measureHud(name, false, camera, aspect, seen)
        if item then
            local l, t, r, b = modelBounds(camera, item.agent, item.authored, x * 0.5, y * 0.5)
            left, top, right, bottom = math.min(left, l), math.min(top, t),
                                       math.max(right, r), math.max(bottom, b)
        end
    end
    -- The animation controls the children. Translate their root without
    -- changing the text alignment, icon offsets or animation transforms.
    local world = AgentGetWorldPos(root)
    local center = project(camera, world)
    if not center or center.z <= 0 then return end
    local dx = edgeOffset(left, right, x)
    local dy = edgeOffset(top, bottom, y)
    local target = offsetHudPosition(camera, world, center, dx, dy)
    if target and not samePosition(world, target) then AgentSetWorldPos(root, target) end
    limitHudText(text, math.max(0.1, 1 - x - text.left - dx), 1 - 2 * y, aspect)
    return true
end

local function fitSeasonThreeReticleText(scene, aspect, seen)
    local camera = SceneGetCamera(scene)
    if not camera then return end
    local verb = measureHud("ui_reticle_textVerb", true, camera, aspect, seen)
    local noun = measureHud("ui_reticle_textNoun", true, camera, aspect, seen)
    if not verb and not noun then return end
    local x, y = safeMargins(aspect, 0.025)
    local a, b = noun or verb, verb or noun
    local dx = edgeOffset(math.min(a.left, b.left), math.max(a.right, b.right), x)
    local dy = edgeOffset(math.min(a.top, b.top), math.max(a.bottom, b.bottom), y)
    if noun then shiftHud(noun, camera, dx, dy) end
    if verb then
        -- Verb is parented to the noun. Its transform has already moved
        -- when both parts are visible, so only move it independently otherwise.
        if not noun then shiftHud(verb, camera, dx, dy) end
    end
end

local inventoryHint = "ui_inventory_hintInput"
local inventoryText = "ui_inventory_text"
local inventoryIcons = {inventoryHint}
for slot = 1, 10 do
    inventoryIcons[#inventoryIcons+1] = "ui_inventory_icon" .. slot
end
local inventoryState

local function fitSeasonThreeInventory(scene, aspect, seen)
    local camera = SceneGetCamera(scene)
    local root = AgentFind("ui_inventory_parent")
    if not camera or not root then return end

    local world = AgentGetWorldPos(root)
    local center = project(camera, world)
    if not center or center.z <= 0 then return end
    if not inventoryState or inventoryState.agent ~= root then
        inventoryState = {agent = root, authored = world, position = world}
    elseif not samePosition(world, inventoryState.position) then
        inventoryState.authored = world
    end
    local authored = project(camera, inventoryState.authored)
    if not authored then return end
    local baseX, baseY = authored.x - center.x, authored.y - center.y
    local marginX, marginY = safeMargins(aspect, 0.035)
    -- Reserve room at the left even while the panel is hidden, so its
    -- first visible frame is fitted and selection animations have space.
    local padX, padY = safeMargins(aspect, 0.055)
    local left = authored.x - padX
    local top, bottom = authored.y, authored.y
    local hasIcon = false
    for _, name in ipairs(inventoryIcons) do
        local agent = AgentFind(name)
        if agent then
            local point = project(camera, AgentGetWorldPos(agent))
            if point and point.z > 0 then
                local l, t, _, b = modelBounds(camera, agent, point, padX, padY)
                left = math.min(left, l + baseX)
                if not AgentIsHidden(agent) then
                    top, bottom = math.min(top, t + baseY), math.max(bottom, b + baseY)
                    hasIcon = true
                end
            end
        end
    end

    local dx = marginX - left
    local label = measureHud(inventoryText, true, camera, aspect, seen)
    if label then
        local available = math.max(0.05, 1 - marginX - label.left - baseX - dx)
        limitHudText(label, available, 1 - 2 * marginY, aspect)
        top = math.min(top, label.top + baseY)
        bottom = math.max(bottom, label.bottom + baseY)
    end
    local dy = edgeOffset(top, bottom, marginY)
    local target = offsetHudPosition(camera, inventoryState.authored, authored, dx, dy)
    if not target then return end
    if not samePosition(world, target) then AgentSetWorldPos(root, target) end
    inventoryState.position = target
    if hasIcon and inventoryState.aspect ~= aspect then
        inventoryState.aspect = aspect
        return string.format("Season 3 inventory fitted at %.4f; left bound %.4f -> %.4f",
                             aspect, left, left + dx)
    end
end

-- Season 4 has a separate notification tree. The text brush, the movement
-- glyphs and the item/objective text have distinct animated children.
local seasonFourGroups = {
    ui_notification = {
        root = "ui_notification_parent",
        pictures = {"ui_notification_movementIconKeyboard", "ui_notification_movementIconController",
                    "ui_notification_icons"},
        labels = {"ui_notification_text", "ui_notification_objective_text"},
    },
    ui_backbutton = {
        root = "ui_backButton_buttonExit",
        pictures = {"ui_backButton_buttonExit"},
        labels = {"ui_backButton_buttonExit"},
    },
    ui_station = {
        root = "ui_station_pin",
        pictures = {"ui_station_buttonExit"},
        labels = {"ui_station_buttonExit"},
    },
}

local seasonFourFills = {
    ui_creditsclosing = {ui_creditsClosing_fillBackground = "viewport"},
    ui_creditsopening = {ui_creditsOpening_fillBackground = "viewport"},
    ui_fryingpan = {ui_fryingPan_fillBackground = "viewport"},
    ui_death = {ui_death_fillBackground = "viewport", ui_death_fillForeground = "viewport"},
    ui_previouslyon = {ui_previouslyOn_fillBackground = "viewport", ui_previouslyOn_fillForeground = "viewport"},
    ui_vignette = {ui_vignette_frame = "viewport"},
    ui_panicmeter = {ui_panicmeter_vignette = "viewport"},
    ui_dialogbox = {ui_dialogBox_overlay = "viewport"},
    ui_menumain = {ui_menuMain_fill = "viewport", ui_menuMain_fillForeground = "viewport",
                   ui_menuMain_alphaGradient = "viewport"},
    ui_menupause = {ui_menuPause_fillForeground = "viewport"},
}

local function fitSeasonFourGroup(scene, group, aspect, seen)
    local camera = SceneGetCamera(scene)
    if not camera then return end
    local root = measureHud(group.root, false, camera, aspect, seen)
    if not root then return end
    local current = project(camera, root.world)
    if not current then return end
    local baseX, baseY = root.authored.x - current.x, root.authored.y - current.y
    local marginX, marginY = safeMargins(aspect, 0.025)
    local padX, padY = safeMargins(aspect, 0.065)
    local left, top, right, bottom
    local function include(l, t, r, b)
        left, top = math.min(left or l, l), math.min(top or t, t)
        right, bottom = math.max(right or r, r), math.max(bottom or b, b)
    end
    for _, name in ipairs(group.pictures) do
        local agent = AgentFind(name)
        if agent and not AgentIsHidden(agent) then
            local center = project(camera, AgentGetWorldPos(agent))
            if center and center.z > 0 then
                local l, t, r, b = modelBounds(camera, agent, center, padX, padY)
                include(l + baseX, t + baseY, r + baseX, b + baseY)
            end
        end
    end
    local labels = {}
    for _, name in ipairs(group.labels) do
        local item = measureHud(name, true, camera, aspect, seen)
        if item then
            local x, y = name == group.root and 0 or baseX, name == group.root and 0 or baseY
            include(item.left + x, item.top + y, item.right + x, item.bottom + y)
            labels[#labels+1] = {item = item, left = item.left + x}
        end
    end
    if not left then return end
    local dx, dy = edgeOffset(left, right, marginX), edgeOffset(top, bottom, marginY)
    shiftHud(root, camera, dx, dy)
    for _, label in ipairs(labels) do
        local available = math.max(0.05, 1 - marginX - label.left - dx)
        limitHudText(label.item, available, 1 - 2 * marginY, aspect)
    end
    return left, top, right, bottom, dx, dy
end

local function scaleLayer(agent, key, xScale, yScale)
    local current = AgentHasProperty(agent, "Render Axis Scale")
        and AgentGetProperty(agent, "Render Axis Scale")
    if not current then return end
    local record = layers[key]
    local agentID = tostring(agent)
    if not record or record.agent ~= agentID or
        not (same(current.x, record.appliedX) and same(current.y, record.appliedY)
             and same(current.z, record.baseZ)) then
        record = {
            agent = agentID, baseX = current.x, baseY = current.y, baseZ = current.z,
            appliedX = current.x, appliedY = current.y,
        }
        layers[key] = record
    end
    local x = record.baseX * xScale
    local y = record.baseY * yScale
    if not (same(current.x, x) and same(current.y, y)) then
        AgentSetProperty(agent, "Render Axis Scale", Vector(x, y, record.baseZ))
        record.appliedX, record.appliedY = x, y
    end
    return true
end

local function coverMenuPlane(agent, scene)
    local axis = AgentGetProperty(agent, "Render Axis Scale")
    local low = AgentGetProperty(agent, "Extents Min")
    local high = AgentGetProperty(agent, "Extents Max")
    local camera = AgentGetCamera(agent) or SceneGetCamera(scene)
    if not (axis and low and high and camera) then return end
    local center = project(camera, AgentGetWorldPos(agent))
    if not center or center.z <= 0 then return end
    local left, top, right, bottom = localBounds(camera, agent, low, high, center, center)
    if not left then return end
    local leftSpan, rightSpan = center.x - left, right - center.x
    local topSpan, bottomSpan = center.y - top, bottom - center.y
    if math.min(leftSpan, rightSpan, topSpan, bottomSpan) < 0.0001 then return end

    -- These flat palette and fade layers have their own cameras. Project the
    -- authored plane into the live viewport so it covers every output size.
    local bleed = 0.003
    local x = math.max((center.x + bleed) / leftSpan, (1 - center.x + bleed) / rightSpan)
    local y = math.max((center.y + bleed) / topSpan, (1 - center.y + bleed) / bottomSpan)
    if not (same(axis.x, x) and same(axis.y, y)) then
        AgentSetProperty(agent, "Render Axis Scale", Vector(x, y, axis.z))
    end
    return true
end

local tuckedDioramaLabels = {}
local function showCurrentChapterAction()
    if not UIZ_GetActiveMenu or not CoverFlow_GetCenterPanel then return end
    local menu = UIZ_GetActiveMenu()
    if not menu or AgentGetName(menu) ~= "ui_menu_chapters" or not menu.panels or #menu.panels == 0 then return end
    local selected = CoverFlow_GetCenterPanel(menu)
    if not selected then return end
    for _, panel in ipairs(menu.panels) do
        if panel.isDiorama then
            local prefix = "ui_diorama_20" .. panel.episodeNum
            for _, suffix in ipairs({"_label", "_text", "_brushStrokeFat", "_new"}) do
                local name = prefix .. suffix
                local agent = AgentFind(name)
                if agent then
                    if panel == selected then
                        if tuckedDioramaLabels[name] then AgentHide(agent, false) end
                        tuckedDioramaLabels[name] = nil
                    elseif not AgentIsHidden(agent) then
                        AgentHide(agent, true)
                        tuckedDioramaLabels[name] = true
                    end
                end
            end
        end
    end
end

local function alignWorldX(agent, center, text)
    local pos = AgentGetWorldPos(agent)
    local current = pos.x
    -- Text anchors can be at the start or end of the text box. Use the
    -- measured bounds so translated labels share the same visual center.
    if text and TextGetWorldExtents then
        local left, right = TextGetWorldExtents(agent)
        if left and right then
            current = (AgentLocalToWorld(agent, left).x + AgentLocalToWorld(agent, right).x) * 0.5
        end
    end
    if not same(current, center) then
        pos.x = pos.x + center - current
        AgentSetWorldPos(agent, pos)
    end
end

local function alignSeasonText(agents)
    local label, description = agents.ui_seasons_textLabel, agents.ui_seasons_textDescription
    if not label or not description then return end
    local node = AgentGetProperty(label, "Text Dialog 2.0 Node Name")
    local season = type(node) == "string" and node:match("^label_(.+)$")
    local card = season and agents["ui_seasons_groupButtons_" .. season]
    local image = card and card.widget and card.widget.image
    if not image then return end
    local center = AgentGetWorldPos(image).x
    alignWorldX(label, center, true)
    alignWorldX(description, center, true)
end

local function alignSeasonOneNavigation(agents)
    local function setColumn(agent, x)
        if not agent then return end
        local pos = AgentGetLogicalScreenPos(agent)
        if pos and pos.z > 0 and not same(pos.x, x) then
            AgentSetWorldPosFromLogicalScreenPos(agent, Vector(x, pos.y, pos.z), pos.z)
        end
    end
    local button = agents.ui_menu_episode_buttonPlay
    if button and not AgentIsHidden(button) then
        setColumn(button, 0.80)
        setColumn(agents.ui_menu_episode_highlightPlay, 0.86)
    end
    local back = agents.ui_menu_buttonBack
    if back and not AgentIsHidden(back) then
        setColumn(back, 0.10)
        setColumn(agents.ui_menu_highlightButtonBack, 0.137)
    end
end

local function seasonOneBorder(agent, aspect, side)
    local fit = math.min(1, aspect / (16 / 10))
    local artworkHeight = 0.187 * fit
    local innerEdge = 0.5 - 0.34375 * fit
    -- Keep the inner brush edge at its authored position. Extend the solid
    -- side toward the viewport edge, including a small texture bleed.
    local height = math.max(artworkHeight, innerEdge + 0.008)
    local center = innerEdge - height * 0.5
    if side == "bottom" then center = 1 - center end
    local pos = AgentGetLogicalScreenPos(agent)
    if pos and pos.z > 0 and not same(pos.y, center) then
        AgentSetWorldPosFromLogicalScreenPos(agent, Vector(pos.x, center, pos.z), pos.z)
    end
    return height / artworkHeight
end

local settingsMenus = {
    "ui_menuSettings",
    "ui_menuSettingsAudioDisplay",
    "ui_menuSettingsGraphics",
    "ui_menuSettingsGameplay",
}

local function alignSettingsNavigation(agents)
    for _, menu in ipairs(settingsMenus) do
        local header = agents[menu .. "_header"]
        local back = agents[menu .. "_legendButton_back"]
        if header and back and not AgentIsHidden(back) then
            local minimum = AgentGetProperty(back, "Extents Min")
            local maximum = AgentGetProperty(back, "Extents Max")
            local headerLeft = AgentGetProperty(header, "Extents Min")
            if minimum and maximum and headerLeft then
                local pos = AgentGetWorldPos(back)
                local x, y = pos.x, pos.y
                local left = AgentLocalToWorld(header, headerLeft).x
                x = x + left - AgentLocalToWorld(back, minimum).x
                local tooltip = agents[menu .. "_tooltipDisplay"]
                if tooltip then
                    local top = AgentLocalToWorld(back, maximum).y
                    local height = math.abs(top - AgentLocalToWorld(back, minimum).y)
                    local limit = AgentGetWorldPos(tooltip).y - height * 0.5
                    y = y - math.max(0, top - limit)
                end
                if not (same(pos.x, x) and same(pos.y, y)) then
                    pos.x, pos.y = x, y
                    AgentSetWorldPos(back, pos)
                end
            end
        end
    end
end

local lastSeasonFourAspect
function TWDAdaptiveLayoutUpdate()
    if not SceneGetActiveSceneNames or not AgentSetProperty or not RenderGetAspectRatio then
        return ""
    end
    local aspect = RenderGetAspectRatio()
    if not aspect or aspect <= 0 then return "" end
    local native = math.abs(aspect - reference) < 0.0001
    local fillX = math.max(1, aspect / reference)
    local fillY = math.max(1, reference / aspect)
    local seen, hudSeen, messages = {}, {}, {}
    local season2Menu
    local reticleInterface = ReticleUpdateInterface
    local seasonThreeReticle = fromProject(reticleInterface, "/projectseason3/")
    local seasonThreeNotice = fromProject(Notification_ShowChoice, "/projectseason3/")
                             or seasonThreeReticle
    local seasonThreeInventory = fromProject(Inventory_OnSceneAdd, "/projectseason3/")
                                and SceneIsActive("ui_inventory.scene")
    local seasonFour = fromProject(Notification_ShowChoice, "/projectseason4/")
                       or fromProject(Reticle_Enable, "/projectseason4/")
                       or fromProject(Menu_LoadEpisode, "/menuseason4/")
    uiDesignAspect = seasonFour and reference or 16 / 10
    if seasonFour and lastSeasonFourAspect ~= aspect then
        messages[#messages+1] = string.format("Season 4 HUD uses its authored canvas at aspect %.6f", aspect)
    end
    lastSeasonFourAspect = seasonFour and aspect or nil
    if not seasonThreeInventory then inventoryState = nil end
    if SceneIsActive("ui_reticle.scene") then
        local selection
        if seasonThreeReticle then
            selection = installSeasonThreePopup(reticleInterface)
        else
            selection = installSeasonOneSelection()
        end
        if selection then messages[#messages+1] = selection end
    end
    if seasonThreePopupMoved and not reported.seasonThreePopup then
        messages[#messages+1] = "Season 3 action icons moved inside the viewport"
        reported.seasonThreePopup = true
    end
    if seasonThreePopupError then
        messages[#messages+1] = "Season 3 action icons restored to native placement: " .. seasonThreePopupError
        seasonThreePopupError = nil
    end
    for _, scene in ipairs(SceneGetActiveSceneNames(true) or {}) do
        local name = scene:lower():gsub("%.scene$", "")
        if name == "menu_main" or name == "menu_main_alias" then season2Menu = true end
        local rules = seasonFour and seasonFourFills[name] or layout[name]
        local groups = hud[name]
        local seasonFourGroup = seasonFour and seasonFourGroups[name]
        if seasonFourGroup then
            local left, top, right, bottom, dx, dy = fitSeasonFourGroup(scene, seasonFourGroup, aspect, hudSeen)
            local key = "Season 4 HUD/" .. name
            if left and (not same(dx, 0) or not same(dy, 0)) and reported[key] ~= aspect then
                messages[#messages+1] = string.format(
                    "%s safe bounds %.3f,%.3f to %.3f,%.3f at %.6f",
                    key, left + dx, top + dy, right + dx, bottom + dy, aspect)
                reported[key] = aspect
            end
        elseif name == "ui_reticle" and seasonThreeReticle then
            fitSeasonThreeReticleText(scene, aspect, hudSeen)
        elseif name == "ui_notification" and seasonThreeNotice then
            if fitSeasonThreeNotice(scene, aspect, hudSeen) and not reported.seasonThreeNotice then
                messages[#messages+1] = "Season 3 notices preserve text and icon alignment"
                reported.seasonThreeNotice = true
            end
        elseif name == "ui_inventory" and seasonThreeInventory then
            local result = fitSeasonThreeInventory(scene, aspect, hudSeen)
            if result then messages[#messages+1] = result end
        elseif groups then
            fitHud(scene, groups, aspect, hudSeen, messages)
        end
        if rules then
            local agents = {}
            for _, agent in ipairs(SceneGetAgents(scene)) do
                local agentName = AgentGetName(agent)
                agents[agentName] = agent
                local adjustment = rules[agentName]
                if adjustment then
                    local key = scene .. "/" .. agentName
                    seen[key] = true
                    local fitted
                    if adjustment == "viewport" then
                        fitted = coverMenuPlane(agent, scene)
                    else
                        local x = native and 1 or fillX * adjustment[1]
                        local y = native and 1 or fillY * adjustment[2]
                        if adjustment[3] then y = seasonOneBorder(agent, aspect, adjustment[3]) end
                        fitted = scaleLayer(agent, key, x, y)
                    end
                    if fitted and not reported[key] then
                        messages[#messages+1] = "Adaptive layer " .. key
                        reported[key] = true
                    end
                end
            end
            if name == "ui_menumain" or name == "ui_menupause" then
                alignSettingsNavigation(agents)
            end
            if name == "ui_seasons" then alignSeasonText(agents) end
            if name == "ui_menu_main" then alignSeasonOneNavigation(agents) end
        end
    end
    for key in pairs(layers) do
        if not seen[key] then layers[key] = nil end
    end
    for name in pairs(hudState) do
        if not hudSeen[name] then hudState[name] = nil end
    end
    if season2Menu then showCurrentChapterAction() else tuckedDioramaLabels = {} end
    return table.concat(messages, "\n"), seasonFour and "4" or ""
end

return TWDAdaptiveLayoutUpdate()
