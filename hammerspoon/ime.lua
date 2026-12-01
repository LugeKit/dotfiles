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
    ["ui-prompt-input-editor__input"] = true,
    ["ui-prompt-input-editor"] = true,
}

local EDITOR_CLASSES = {
    ["inputarea"] = true,
    ["monaco-editor"] = true,
}

local DEBOUNCE_SEC = 0.015
local OBSERVER_RETRY_DELAYS = { 0.5, 1.5, 3.0, 5.0 }
local DEBUG = false

M.observers = {}
M.retryTimers = {}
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

    if bundleID == BUNDLE_CURSOR and matchesClassInAncestry(focused, CHAT_INPUT_CLASSES, 8) then
        return bundleID .. ":chat", IM_ZH
    end

    if matchesClassInAncestry(focused, EDITOR_CLASSES, 4) then
        return bundleID .. ":editor", IM_EN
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
        return contextKey
    end
    M.lastContextKey = contextKey
    if targetIM then
        switchIM(targetIM)
    end
    return contextKey
end

local function scheduleEvaluate(delay)
    if M.evalTimer then
        M.evalTimer:stop()
    end
    M.evalTimer = hs.timer.doAfter(delay or DEBOUNCE_SEC, evaluateCurrentContext)
end

local function stopRetryTimer(pid)
    local timer = M.retryTimers[pid]
    if timer then
        timer:stop()
        M.retryTimers[pid] = nil
    end
end

local function detachObserver(pid)
    stopRetryTimer(pid)
    local entry = M.observers[pid]
    if entry then
        pcall(function()
            entry.observer:stop()
        end)
        M.observers[pid] = nil
    end
end

local function watchRaycastWindow(entry, win)
    if not win then
        return
    end
    local winKey = tostring(win)
    if entry.watchedWindows[winKey] then
        return
    end
    local ok = pcall(function()
        entry.observer:addWatcher(win, "AXUIElementDestroyed")
    end)
    if ok then
        entry.watchedWindows[winKey] = true
    end
end

local function getTargetNotifications(bundleID)
    if bundleID == BUNDLE_RAYCAST then
        return {
            "AXWindowCreated",
            "AXMainWindowChanged",
            "AXFocusedWindowChanged",
            "AXFocusedUIElementChanged",
            "AXApplicationActivated",
            "AXApplicationDeactivated",
        }
    end

    return {
        "AXFocusedUIElementChanged",
        "AXFocusedWindowChanged",
    }
end

local function getWatchedAppNotifications(observer)
    local watchedSet = {}
    local ok, watching = pcall(function()
        return observer:watching()
    end)
    if not ok or type(watching) ~= "table" then
        return watchedSet
    end

    for el, notifs in pairs(watching) do
        local isApp = el and el:isValid() and el:attributeValue("AXRole") == "AXApplication"
        if isApp and type(notifs) == "table" then
            for _, notif in ipairs(notifs) do
                watchedSet[notif] = true
            end
        end
    end

    return watchedSet
end

local function attachNotifications(observer, axApp, notifications)
    local watchedSet = getWatchedAppNotifications(observer)
    for _, notif in ipairs(notifications) do
        if not watchedSet[notif] then
            pcall(function()
                observer:addWatcher(axApp, notif)
            end)
        end
    end

    local updatedSet = getWatchedAppNotifications(observer)
    for _, notif in ipairs(notifications) do
        if not updatedSet[notif] then
            return false
        end
    end

    return true
end

local ensureObserver

local function scheduleObserverRetry(pid, attempt)
    stopRetryTimer(pid)
    local delay = OBSERVER_RETRY_DELAYS[attempt]
    if not delay then
        log("observer retry exhausted:", pid)
        return
    end

    M.retryTimers[pid] = hs.timer.doAfter(delay, function()
        M.retryTimers[pid] = nil
        local app = hs.application.applicationForPID(pid)
        if not app then
            detachObserver(pid)
            return
        end
        if ensureObserver(app, false) then
            scheduleEvaluate()
        else
            scheduleObserverRetry(pid, attempt + 1)
        end
    end)
end

ensureObserver = function(app, allowRetry)
    if not app then
        return false
    end
    local bundleID = app:bundleID()
    if not bundleID then
        return false
    end
    if not IDE_BUNDLES[bundleID] and bundleID ~= BUNDLE_RAYCAST then
        return false
    end

    local pid = app:pid()
    if not pid then
        return false
    end

    local entry = M.observers[pid]
    if entry and entry.ready and entry.observer:isRunning() then
        return true
    end

    local axApp = hs.axuielement.applicationElement(app)
    if not axApp then
        if allowRetry then
            scheduleObserverRetry(pid, 1)
        end
        return false
    end

    if IDE_BUNDLES[bundleID] then
        axApp:setAttributeValue("AXManualAccessibility", true)
    end

    if not entry then
        local observer = hs.axuielement.observer.new(pid)
        if not observer then
            if allowRetry then
                scheduleObserverRetry(pid, 1)
            end
            return false
        end

        entry = {
            observer = observer,
            bundleID = bundleID,
            axApp = axApp,
            watchedWindows = {},
            ready = false,
        }

        observer:callback(function(_, element, notification)
            log("ax event:", bundleID, notification)
            if bundleID == BUNDLE_RAYCAST then
                if notification == "AXWindowCreated" or notification == "AXFocusedWindowChanged" then
                    local win = notification == "AXWindowCreated" and element
                        or entry.axApp:attributeValue("AXFocusedWindow")
                    watchRaycastWindow(entry, win)
                elseif notification == "AXUIElementDestroyed" then
                    entry.watchedWindows[tostring(element)] = nil
                    pcall(function()
                        entry.observer:removeWatcher(element, "AXUIElementDestroyed")
                    end)
                end
            end
            scheduleEvaluate()
        end)

        M.observers[pid] = entry
    else
        entry.axApp = axApp
    end

    local notifications = getTargetNotifications(bundleID)
    local allAttached = attachNotifications(entry.observer, axApp, notifications)
    if not entry.observer:isRunning() then
        entry.observer:start()
    end

    entry.ready = allAttached
    if allAttached then
        stopRetryTimer(pid)
        log("attached observer:", bundleID, pid)
        return true
    end

    log("observer incomplete, will retry:", bundleID, pid)
    if allowRetry then
        scheduleObserverRetry(pid, 1)
    end
    return false
end

M.appWatcher = hs.application.watcher.new(function(_, eventType, app)
    if not app then
        return
    end
    if eventType == hs.application.watcher.launched then
        ensureObserver(app, true)
    elseif eventType == hs.application.watcher.terminated then
        detachObserver(app:pid())
    elseif eventType == hs.application.watcher.activated then
        ensureObserver(app, true)
        if M.evalTimer then
            M.evalTimer:stop()
        end
        local contextKey = evaluateCurrentContext()
        local bundleID = app:bundleID()
        if bundleID and IDE_BUNDLES[bundleID] and contextKey == bundleID .. ":none" then
            scheduleEvaluate(0.05)
        end
    end
end):start()

for _, bundleID in ipairs({ BUNDLE_CURSOR, BUNDLE_VSCODE, BUNDLE_RAYCAST }) do
    local app = hs.application.get(bundleID)
    if app then
        ensureObserver(app, true)
    end
end

M.setDebug = function(enabled)
    DEBUG = enabled
end

M.evaluateNow = evaluateCurrentContext

return M
