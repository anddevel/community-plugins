--!nonstrict

local M = {}
local iconCache = {}
local entryCache = {}

local AWK_SCAN = [[
function flush() {
  if (!hidden && type == "Application" && name != "" && exec != "") {
    gsub(/%[fFuUdDnNickvm]/, "", exec)
    gsub(/@@u?[ \t]*@@/, "", exec)
    gsub(/[ \t]+$/, "", exec)
    gsub(/\t/, " ", name)
    gsub(/\t/, " ", icon)
    gsub(/\t/, " ", exec)
    print id "\t" name "\t" (icon != "" ? icon : id) "\t" exec "\t" terminal
  }
}
FNR == 1 {
  if (NR > 1) flush()
  id = FILENAME
  sub(/^.*\/applications\//, "", id)
  sub(/\.desktop$/, "", id)
  gsub(/\//, "-", id)
  inMain = 0; hidden = 0; terminal = 0; type = ""; name = ""; exec = ""; icon = ""
}
/^\[/ { inMain = ($0 == "[Desktop Entry]"); next }
!inMain { next }
/^Name=/ && name == "" { name = substr($0, 6); next }
/^Exec=/ && exec == "" { exec = substr($0, 6); next }
/^Icon=/ && icon == "" { icon = substr($0, 6); next }
/^Type=/ { type = substr($0, 6); next }
/^Terminal=true$/ { terminal = 1; next }
/^(NoDisplay|Hidden)=true$/ { hidden = 1; next }
END { if (NR > 0) flush() }
]]


local function xdgDataHome()
  local env = noctalia.getenv("XDG_DATA_HOME")
  if env and env ~= "" then
    return env
  end
  return noctalia.expandPath("~/.local/share")
end


local function cachePath()
  return noctalia.pluginDataDir() .. "/apps_cache.json"
end


local function getXdgAppDirs()
  local dirs = {}
  local seen = {}

  local function addDir(dir)
    if dir and dir ~= "" and not seen[dir] then
      seen[dir] = true
      table.insert(dirs, dir)
    end
  end

  addDir(xdgDataHome() .. "/applications")

  local dataDirs = noctalia.getenv("XDG_DATA_DIRS")
  if not dataDirs or dataDirs == "" then
    dataDirs = "/usr/local/share:/usr/share"
  end

  for dir in string.gmatch(dataDirs, "[^:]+") do
    if dir ~= "" then
      addDir(dir .. "/applications")
    end
  end

  addDir(noctalia.expandPath("~/.local/share/flatpak/exports/share/applications"))
  addDir("/var/lib/flatpak/exports/share/applications")

  return dirs
end


local function shellQuote(s)
  return "'" .. string.gsub(s, "'", "'\\''") .. "'"
end


local function stripFieldCodes(exec)
  if type(exec) ~= "string" then
    return ""
  end

  local result = string.gsub(exec, "%%(.?)( ?)", function(nextChar, trailingSpace)
    if nextChar == "%" then
      return "%" .. trailingSpace
    elseif string.match(nextChar, "^[fFuUdDnNickvm]$") then
      return ""
    end
    return "%" .. nextChar .. trailingSpace
  end)

  result = string.gsub(result, "@@u?[ \t]*@@", "")
  return noctalia.string.trim(result) or ""
end


local function getPreferredLocales()
  local raw = noctalia.getSetting("shell.lang")
  if type(raw) ~= "string" or raw == "" then
    raw = noctalia.getenv("LC_ALL")
  end
  if type(raw) ~= "string" or raw == "" then
    raw = noctalia.getenv("LC_MESSAGES")
  end
  if type(raw) ~= "string" or raw == "" then
    raw = noctalia.getenv("LANG")
  end
  if type(raw) ~= "string" or raw == "" then
    return {}
  end

  local base = string.gsub(raw, "%.[^@]+", "")
  if base == "" or base == "C" or base == "POSIX" then
    return {}
  end

  local candidates = {}
  local seen = {}
  local function addLocale(loc)
    if loc and loc ~= "" and not seen[loc] then
      seen[loc] = true
      table.insert(candidates, loc)
    end
  end

  local lang, country, modifier = string.match(base, "^([^_@]+)_([^@]+)@(.+)$")
  if lang then
    addLocale(lang .. "_" .. country .. "@" .. modifier)
    addLocale(lang .. "_" .. country)
    addLocale(lang .. "@" .. modifier)
    addLocale(lang)
    return candidates
  end

  lang, country = string.match(base, "^([^_@]+)_([^@]+)$")
  if lang then
    addLocale(lang .. "_" .. country)
    addLocale(lang)
    return candidates
  end

  lang, modifier = string.match(base, "^([^_@]+)@(.+)$")
  if lang then
    addLocale(lang .. "@" .. modifier)
    addLocale(lang)
    return candidates
  end

  addLocale(base)
  return candidates
end


local function resolveLocalized(defaultVal, localizedMap, locales)
  if type(localizedMap) == "table" and type(locales) == "table" then
    for _, loc in ipairs(locales) do
      local val = localizedMap[loc]
      if val and val ~= "" then
        return val
      end
    end
  end
  return defaultVal
end


local function getCurrentDesktops()
  local out = {}
  local raw = noctalia.getenv("XDG_CURRENT_DESKTOP")
  if type(raw) ~= "string" or raw == "" then
    return out
  end
  for item in string.gmatch(raw, "[^:]+") do
    local trimmed = noctalia.string.trim(item)
    if trimmed and trimmed ~= "" then
      out[trimmed] = true
    end
  end
  return out
end


local function splitSemicolonList(raw)
  local list = {}
  if type(raw) ~= "string" or raw == "" then
    return list
  end
  for item in string.gmatch(raw, "[^;]+") do
    local trimmed = noctalia.string.trim(item)
    if trimmed and trimmed ~= "" then
      table.insert(list, trimmed)
    end
  end
  return list
end


local function isVisibleInDesktop(onlyShowIn, notShowIn, currentDesktops)
  local onlyList = splitSemicolonList(onlyShowIn)
  if #onlyList > 0 then
    local matched = false
    for _, desk in ipairs(onlyList) do
      if currentDesktops[desk] then
        matched = true
        break
      end
    end
    if not matched then
      return false
    end
  end

  local notList = splitSemicolonList(notShowIn)
  for _, desk in ipairs(notList) do
    if currentDesktops[desk] then
      return false
    end
  end

  return true
end


local function findDesktopFile(appId)
  if type(appId) ~= "string" or appId == "" then
    return nil
  end

  local candidates = { appId .. ".desktop" }
  if string.find(appId, "-", 1, true) then
    table.insert(candidates, (string.gsub(appId, "%-", "/", 1)) .. ".desktop")
    local allSlash = (string.gsub(appId, "%-", "/")) .. ".desktop"
    if allSlash ~= candidates[#candidates] then
      table.insert(candidates, allSlash)
    end
  end

  for _, dir in ipairs(getXdgAppDirs()) do
    for _, rel in ipairs(candidates) do
      local path = dir .. "/" .. rel
      if noctalia.fileExists(path) then
        return path
      end
    end
  end

  return nil
end


local function latestDirMtime()
  local newest = 0
  for _, dir in ipairs(getXdgAppDirs()) do
    local info = noctalia.fileInfo(dir)
    if info and info.isDir and info.mtime and info.mtime > newest then
      newest = info.mtime
    end
  end
  return newest
end


local function saveLocalCache(apps)
  local payload = {
    version = 3,
    mtime = latestDirMtime(),
    apps = apps,
  }
  local encoded = noctalia.json.encode(payload)
  if encoded then
    noctalia.writeFile(cachePath(), encoded)
  end
end


local function parseTsvOutput(raw)
  local seen, out = {}, {}
  for line in string.gmatch(raw, "[^\r\n]+") do
    local id, name, icon, exec, term = string.match(line, "([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([01])")
    if id and not seen[id] then
      seen[id] = true
      table.insert(out, {
        id = id,
        name = name,
        icon = icon,
        exec = exec,
        terminal = (term == "1"),
      })
    end
  end

  table.sort(out, function(a, b)
    return string.lower(a.name) < string.lower(b.name)
  end)

  return out
end


local function applyCustomLaunchCommand(cmd)
  local custom = noctalia.getSetting("shell.launch_apps_custom_command")
  if type(custom) ~= "string" then
    return cmd
  end

  local trimmed = noctalia.string.trim(custom)
  if not trimmed or trimmed == "" then
    return cmd
  end

  if string.find(trimmed, "%$CMD") then
    local replaced = string.gsub(trimmed, "%$CMD", function()
      return cmd
    end)
    return replaced
  end

  return trimmed .. " " .. cmd
end


function M.loadCache()
  local path = cachePath()
  if not noctalia.fileExists(path) then
    return nil, true
  end

  local raw = noctalia.readFile(path)
  if not raw then
    return nil, true
  end

  local ok, data = pcall(noctalia.json.decode, raw)
  if not ok or type(data) ~= "table" or type(data.apps) ~= "table" then
    return nil, true
  end

  local stale = (data.version ~= 3) or ((tonumber(data.mtime) or 0) < latestDirMtime())
  return data.apps, stale
end


function M.resolveIcon(appIdOrIcon, sizePx)
  if not appIdOrIcon or appIdOrIcon == "" then
    return nil
  end

  local key = appIdOrIcon .. ":" .. tostring(sizePx or 48)
  if iconCache[key] ~= nil then
    return iconCache[key] or nil
  end

  local resolved = noctalia.appIconPath(appIdOrIcon, sizePx or 48)
  iconCache[key] = resolved or false
  return resolved
end


function M.scanAsync(onDone)
  local dirs = {}
  for _, d in ipairs(getXdgAppDirs()) do
    if noctalia.fileExists(d) then
      table.insert(dirs, shellQuote(d))
    end
  end

  if #dirs == 0 then
    onDone(nil, false)
    return
  end

  local safeAwk = shellQuote(AWK_SCAN)
  local cmd = "find -L " .. table.concat(dirs, " ") .. " -maxdepth 2 -name '*.desktop' -type f -exec awk " .. safeAwk .. " {} +"
  noctalia.runAsync({ "sh", "-c", cmd }, function(res)
    if res and res.exitCode == 0 and res.stdout and res.stdout ~= "" then
      local found = parseTsvOutput(res.stdout)
      if #found > 0 then
        saveLocalCache(found)
        onDone(found, true)
        return
      end
    end
    onDone(nil, false)
  end)
end


function M.filter(catalog, query)
  local out = {}
  for _, app in ipairs(catalog) do
    if query == "" or noctalia.fuzzyScore(query, app.name) ~= nil then
      table.insert(out, app)
    end
  end
  return out
end


function M.findById(catalog, appId)
  for _, app in ipairs(catalog) do
    if app.id == appId then
      return app
    end
  end
  return nil
end


function M.parseDesktopEntry(raw, appId, desktopPath)
  if type(raw) ~= "string" or raw == "" then
    return nil
  end

  local main = { localizedNames = {} }
  local actionGroups = {}
  local sectionKind = nil
  local currentAction = nil

  for line in string.gmatch(raw, "[^\r\n]+") do
    if not string.match(line, "^%s*$") and not string.match(line, "^%s*#") then
      local section = string.match(line, "^%s*%[(.-)%]%s*$")
      if section then
        if section == "Desktop Entry" then
          sectionKind = "main"
          currentAction = nil
        else
          local actionId = string.match(section, "^Desktop Action (.+)$")
          if actionId and actionId ~= "" then
            sectionKind = "action"
            currentAction = actionGroups[actionId]
            if not currentAction then
              currentAction = { localizedNames = {} }
              actionGroups[actionId] = currentAction
            end
          else
            sectionKind = nil
            currentAction = nil
          end
        end
      elseif sectionKind then
        local key, value = string.match(line, "^%s*([^=%s]+)%s*=%s*(.*)$")
        if key then
          local target = (sectionKind == "main") and main or currentAction
          if key == "Name" then
            if target.name == nil then
              target.name = value
            end
          else
            local locale = string.match(key, "^Name%[(.+)%]$")
            if locale then
              if target.localizedNames[locale] == nil then
                target.localizedNames[locale] = value
              end
            elseif key == "Exec" then
              if target.exec == nil then
                target.exec = value
              end
            elseif key == "Icon" then
              if target.icon == nil then
                target.icon = value
              end
            elseif sectionKind == "main" then
              if key == "Path" and target.path == nil then
                target.path = value
              elseif key == "Terminal" and target.terminal == nil then
                target.terminal = (noctalia.string.trim(value) == "true")
              elseif key == "PrefersNonDefaultGPU" and target.prefersNonDefaultGpu == nil then
                target.prefersNonDefaultGpu = (noctalia.string.trim(value) == "true")
              elseif key == "Actions" and target.actions == nil then
                target.actions = value
              elseif key == "StartupWMClass" and target.startupWmClass == nil then
                target.startupWmClass = noctalia.string.trim(value)
              end
            elseif sectionKind == "action" then
              if key == "OnlyShowIn" and target.onlyShowIn == nil then
                target.onlyShowIn = value
              elseif key == "NotShowIn" and target.notShowIn == nil then
                target.notShowIn = value
              end
            end
          end
        end
      end
    end
  end

  local locales = getPreferredLocales()
  local currentDesktops = getCurrentDesktops()

  local workDir = nil
  if main.path and main.path ~= "" then
    local expanded = noctalia.expandPath(noctalia.string.trim(main.path) or "")
    local info = expanded ~= "" and noctalia.fileInfo(expanded) or nil
    if info and info.isDir then
      workDir = expanded
    end
  end

  local actions = {}
  local seenActions = {}
  for _, actionId in ipairs(splitSemicolonList(main.actions)) do
    if not seenActions[actionId] then
      seenActions[actionId] = true
      local group = actionGroups[actionId]
      if group and isVisibleInDesktop(group.onlyShowIn, group.notShowIn, currentDesktops) then
        local actionName = resolveLocalized(group.name, group.localizedNames, locales)
        local actionExec = stripFieldCodes(group.exec)
        if actionName and actionName ~= "" and actionExec ~= "" then
          table.insert(actions, {
            id = actionId,
            name = actionName,
            exec = actionExec,
            icon = (group.icon and group.icon ~= "") and group.icon or nil,
          })
        end
      end
    end
  end

  local mainExec = stripFieldCodes(main.exec)
  return {
    id = appId,
    path = desktopPath,
    name = resolveLocalized(main.name, main.localizedNames, locales),
    exec = (mainExec ~= "") and mainExec or nil,
    icon = (main.icon and main.icon ~= "") and main.icon or nil,
    workDir = workDir,
    terminal = (main.terminal == true),
    prefersNonDefaultGpu = (main.prefersNonDefaultGpu == true),
    startupWmClass = (main.startupWmClass and main.startupWmClass ~= "") and main.startupWmClass or nil,
    actions = actions,
  }
end


function M.getDesktopEntry(appId)
  if type(appId) ~= "string" or appId == "" then
    return nil
  end

  local path = findDesktopFile(appId)
  if not path then
    entryCache[appId] = nil
    return nil
  end

  local info = noctalia.fileInfo(path)
  local mtime = info and info.mtime or 0
  local cached = entryCache[appId]
  if cached and cached.path == path and cached.mtime == mtime then
    return cached.entry
  end

  local raw = noctalia.readFile(path)
  if not raw then
    return nil
  end

  local parsed = M.parseDesktopEntry(raw, appId, path)
  entryCache[appId] = {
    path = path,
    mtime = mtime,
    entry = parsed,
  }
  return parsed
end


function M.launchCommand(exec, opts)
  if type(exec) ~= "string" or exec == "" then
    return
  end

  local o = opts or {}
  local cmd = exec
  if o.workDir and o.workDir ~= "" then
    cmd = "cd " .. shellQuote(o.workDir) .. " && " .. cmd
  end

  if o.discreteGpu == true and noctalia.commandExists("switcherooctl") then
    cmd = "switcherooctl launch sh -c " .. shellQuote(cmd)
  end

  if o.terminal == true then
    noctalia.runInTerminal(cmd)
  else
    noctalia.runAsync({ "sh", "-c", applyCustomLaunchCommand(cmd) })
  end
end


function M.launchAction(item, action, entry)
  if not action or type(action.exec) ~= "string" or action.exec == "" then
    return
  end

  M.launchCommand(action.exec, {
    terminal = (entry and entry.terminal == true) or (item and item.terminal == true),
    workDir = entry and entry.workDir or nil,
  })
end


function M.launch(item, opts)
  local appId = item and (item.appId or item.id)
  if not appId or appId == "" then
    return
  end

  if item.exec and item.exec ~= "" then
    local o = opts or {}
    M.launchCommand(item.exec, {
      terminal = (item.terminal == true),
      workDir = o.workDir,
      discreteGpu = o.discreteGpu,
    })
    return
  end

  noctalia.runAsync({ "gtk-launch", appId })
end


return M
