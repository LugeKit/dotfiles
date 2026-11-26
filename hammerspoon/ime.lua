local M = {}

local IM_EN = "com.apple.keylayout.ABC"
local IM_ZH = "com.bytedance.inputmethod.doubaoime.pinyin"

local BUNDLE_CURSOR = "com.todesktop.230313mzl4w4u92"
local BUNDLE_VSCODE = "com.microsoft.VSCode"
local BUNDLE_RAYCAST = "com.raycast.macos"

local APP_IM_RULES = {
    ["com.electron.lark"] = IM_ZH,
    ["com.openai.codex"] = IM_ZH,
    ["com.openai.chat"] = IM_ZH,
    ["com.mitchellh.ghostty"] = IM_EN,
}

local IDE_BUNDLES = {
    [BUNDLE_CURSOR] = true,
    [BUNDLE_VSCODE] = true,
}

local CHAT_INPUT_CLASSES = {
    ["aislash-editor-input"] = true,
    ["aislash-editor-grid"] = true,
}

local EDITOR_CLASSES = {
    ["inputarea"] = true,
    ["monaco-editor"] = true,
}

local DEBOUNCE_SEC = 0.015
local DEBUG = false

M.observers = {}
M.vimStatusCache = {}
M.lastContextKey = nil
M.evalTimer = nil

local function log(...)
    if DEBUG then
        print("[ime]", ...)
    end
end

local function switchIM(targetIM)
    if not targetIM then
        return
    end
    local currentIM = hs.keycodes.currentSourceID()
    if currentIM == targetIM then
        log("skip switch, already", targetIM)
        return
    end
    log("switch:", tostring(currentIM), "->", targetIM)
    hs.keycodes.currentSourceID(targetIM)
end

local function hasClass(el, classSet)
    local clsList = el:attributeValue("AXDOMClassList")
    if type(clsList) ~= "table" then
        return false
    end
    for _, cls in ipairs(clsList) do
        if classSet[cls] then
            return true
        end
    end
    return false
end

local function matchesClassInAncestry(el, classSet, maxDepth)
    local cur = el
    for _ = 0, maxDepth do
        if not cur then
            return false
        end
        if hasClass(cur, classSet) then
            return true
        end
        cur = cur:attributeValue("AXParent")
    end
    return false
end

local function findElementByDomId(root, targetId, maxDepth, maxVisits)
    local visited = 0
    local found = nil

    local function walk(el, depth)
        if found or depth > maxDepth or visited >= maxVisits then
            return
        end
        visited = visited + 1
        if el:attributeValue("AXDOMIdentifier") == targetId then
            found = el
            return
        end
        local children = el:attributeValue("AXChildren")
        if children then
            for i = #children, 1, -1 do
                walk(children[i], depth + 1)
                if found then
                    return
                end
            end
        end
    end

    walk(root, 0)
    return found
end

local function getVimStatusText(app, axApp)
    local pid = app:pid()
    local cached = M.vimStatusCache[pid]
    if cached and cached:isValid() then
        local desc = cached:attributeValue("AXDescription")
        if type(desc) == "string" and desc ~= "" then
            return desc
        end
    end

    local win = axApp:attributeValue("AXFocusedWindow")
    if not win then
        local windows = axApp:attributeValue("AXWindows")
        win = windows and windows[1]
    end
    if not win then
        return nil
    end

    local statusEl = findElementByDomId(win, "vscodevim.vim.primary", 20, 250)
    if not statusEl then
        return nil
    end

    M.vimStatusCache[pid] = statusEl
    return statusEl:attributeValue("AXDescription")
end

local function isVimNormalLike(statusText)
    if type(statusText) ~= "string" then
        return false
    end
    return statusText:find("NORMAL", 1, true) ~= nil
        or statusText:find("VISUAL", 1, true) ~= nil
end

local function isRaycastFocused()
    local sysWide = hs.axuielement.systemWideElement()
    local focusedApp = sysWide and sysWide:attributeValue("AXFocusedApplication")
    if focusedApp then
        local pid = focusedApp:pid()
        if pid then
            local app = hs.application.applicationForPID(pid)
            if app and app:bundleID() == BUNDLE_RAYCAST then
                return true
            end
        end
    end

    local rc = hs.application.get(BUNDLE_RAYCAST)
    if rc then
        local axRc = hs.axuielement.applicationElement(rc)
        if axRc and axRc:attributeValue("AXFocusedWindow") ~= nil then
            return true
        end
    end

    return false
end

local function resolveIDEContext(app, bundleID)
    local axApp = hs.axuielement.applicationElement(app)
    if not axApp then
        return bundleID .. ":unknown", nil
    end

    axApp:setAttributeValue("AXManualAccessibility", true)
    local focused = axApp:attributeValue("AXFocusedUIElement")
    if not focused then
        return bundleID .. ":none", nil
    end

    if bundleID == BUNDLE_CURSOR and matchesClassInAncestry(focused, CHAT_INPUT_CLASSES, 6) then
        return bundleID .. ":chat", IM_ZH
    end

    if matchesClassInAncestry(focused, EDITOR_CLASSES, 4) then
        local status = getVimStatusText(app, axApp)
        if isVimNormalLike(status) then
            return bundleID .. ":editor:normal", IM_EN
        end
        return bundleID .. ":editor:insert", nil
    end

    return bundleID .. ":other", nil
end

local function resolveCurrentContext()
    if isRaycastFocused() then
        return "raycast", IM_EN
    end

    local app = hs.application.frontmostApplication()
    if not app then
        return "none", nil
    end

    local bundleID = app:bundleID()
    if not bundleID then
        return "unknown", nil
    end

    local directIM = APP_IM_RULES[bundleID]
    if directIM then
        return "app:" .. bundleID, directIM
    end

    if IDE_BUNDLES[bundleID] then
        return resolveIDEContext(app, bundleID)
    end

    return "app:" .. bundleID, nil
end

local function evaluateCurrentContext()
    local contextKey, targetIM = resolveCurrentContext()
    log("eval context:", contextKey, "last:", tostring(M.lastContextKey), "target:", tostring(targetIM))
    if contextKey == M.lastContextKey then
        return
    end
    M.lastContextKey = contextKey
    if targetIM then
        switchIM(targetIM)
    end
end

local function scheduleEvaluate(delay)
    if M.evalTimer then
        M.evalTimer:stop()
    end
    M.evalTimer = hs.timer.doAfter(delay or DEBOUNCE_SEC, evaluateCurrentContext)
end

local function detachObserver(pid)
    local entry = M.observers[pid]
    if entry then
        pcall(function()
            entry.observer:stop()
        end)
        M.observers[pid] = nil
    end
    M.vimStatusCache[pid] = nil
end

local function watchRaycastWindow(entry, win)
    if not win then
        return
    end
    local winKey = tostring(win)
    if entry.watchedWindows[winKey] then
        return
    end
    entry.watchedWindows[winKey] = true
    pcall(function()
        entry.observer:addWatcher(win, "AXUIElementDestroyed")
    end)
end

local function ensureObserver(app)
    if not app then
        return
    end
    local bundleID = app:bundleID()
    if not bundleID then
        return
    end
    if not IDE_BUNDLES[bundleID] and bundleID ~= BUNDLE_RAYCAST then
        return
    end

    local pid = app:pid()
    if not pid or M.observers[pid] then
        return
    end

    local axApp = hs.axuielement.applicationElement(app)
    if not axApp then
        return
    end

    if IDE_BUNDLES[bundleID] then
        axApp:setAttributeValue("AXManualAccessibility", true)
    end

    local observer = hs.axuielement.observer.new(pid)
    if not observer then
        return
    end

    local entry = {
        observer = observer,
        bundleID = bundleID,
        watchedWindows = {},
    }

    observer:callback(function(_, element, notification)
        log("ax event:", bundleID, notification)
        if bundleID == BUNDLE_RAYCAST then
            if notification == "AXWindowCreated" or notification == "AXFocusedWindowChanged" then
                local win = notification == "AXWindowCreated" and element or axApp:attributeValue("AXFocusedWindow")
                watchRaycastWindow(entry, win)
            elseif notification == "AXUIElementDestroyed" then
                entry.watchedWindows[tostring(element)] = nil
            end
        elseif notification == "AXFocusedWindowChanged" then
            M.vimStatusCache[pid] = nil
        end
        scheduleEvaluate()
    end)

    local notifications
    if bundleID == BUNDLE_RAYCAST then
        notifications = {
            "AXWindowCreated",
            "AXMainWindowChanged",
            "AXFocusedWindowChanged",
            "AXFocusedUIElementChanged",
            "AXApplicationActivated",
            "AXApplicationDeactivated",
        }
    else
        notifications = {
            "AXFocusedUIElementChanged",
            "AXFocusedWindowChanged",
        }
    end

    for _, notif in ipairs(notifications) do
        pcall(function()
            observer:addWatcher(axApp, notif)
        end)
    end

    observer:start()
    M.observers[pid] = entry
    log("attached observer:", bundleID, pid)
end

M.appWatcher = hs.application.watcher.new(function(_, eventType, app)
    if not app then
        return
    end
    if eventType == hs.application.watcher.launched then
        ensureObserver(app)
    elseif eventType == hs.application.watcher.terminated then
        detachObserver(app:pid())
    elseif eventType == hs.application.watcher.activated then
        ensureObserver(app)
        if M.evalTimer then
            M.evalTimer:stop()
        end
        evaluateCurrentContext()
    end
end):start()

for _, bundleID in ipairs({ BUNDLE_CURSOR, BUNDLE_VSCODE, BUNDLE_RAYCAST }) do
    local app = hs.application.get(bundleID)
    if app then
        ensureObserver(app)
    end
end

M.setDebug = function(enabled)
    DEBUG = enabled
end

M.evaluateNow = evaluateCurrentContext

return M
