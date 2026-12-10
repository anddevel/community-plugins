--!nonstrict

local M = {}
local iconCache = {}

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
  local dirs = { xdgDataHome() .. "/applications" }
  local dataDirs = noctalia.getenv("XDG_DATA_DIRS")
  if not dataDirs or dataDirs == "" then
    dataDirs = "/usr/local/share:/usr/share"
  end

  for dir in string.gmatch(dataDirs, "[^:]+") do
    if dir ~= "" then
      table.insert(dirs, dir .. "/applications")
    end
  end

  return dirs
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


local function shellQuote(s)
  return "'" .. string.gsub(s, "'", "'\\''") .. "'"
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


function M.launch(item)
  local appId = item and (item.appId or item.id)
  if not appId or appId == "" then
    return
  end

  if item.exec and item.exec ~= "" then
    if item.terminal == true then
      noctalia.runInTerminal(item.exec)
    else
      noctalia.runAsync({ "sh", "-c", applyCustomLaunchCommand(item.exec) })
    end
    return
  end

  noctalia.runAsync({ "gtk-launch", appId })
end


return M
