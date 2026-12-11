--!nonstrict

local M = {}

local GENERIC_WRAPPERS = {
  sh = true,
  bash = true,
  zsh = true,
  fish = true,
  env = true,
  flatpak = true,
  python = true,
  python3 = true,
  java = true,
  node = true,
  electron = true,
  ["xdg-open"] = true,
  ["gtk-launch"] = true,
  gio = true,
  uwsm = true,
  ["uwsm-app"] = true,
  switcherooctl = true,
}

local QUERY_COMMANDS = {
  hyprland = { "hyprctl", "-j", "clients" },
  niri = { "niri", "msg", "-j", "windows" },
  sway = { "swaymsg", "-t", "get_tree" },
  umbriel = { "umbriel", "windows", "--json" },
}


local function normalizeId(val)
  if type(val) ~= "string" then
    return nil
  end
  local trimmed = noctalia.string.trim(val)
  if not trimmed or trimmed == "" then
    return nil
  end
  local lower = string.lower(trimmed)
  lower = string.gsub(lower, "%.desktop$", "")
  if lower == "" then
    return nil
  end
  return lower
end


local function reverseDnsTail(normId)
  if type(normId) ~= "string" or not string.find(normId, ".", 1, true) then
    return nil
  end
  local tail = string.match(normId, "%.([^%.]+)$")
  if tail and #tail >= 3 then
    return tail
  end
  return nil
end


local function shellTokens(cmd)
  local tokens = {}
  if type(cmd) ~= "string" or cmd == "" then
    return tokens
  end

  local i = 1
  local len = #cmd
  while i <= len do
    local ch = string.sub(cmd, i, i)
    if string.match(ch, "%s") then
      i = i + 1
    else
      local buf = {}
      local quote = nil
      while i <= len do
        local c = string.sub(cmd, i, i)
        if quote then
          if c == "\\" and quote == '"' and i < len then
            i = i + 1
            table.insert(buf, string.sub(cmd, i, i))
          elseif c == quote then
            quote = nil
          else
            table.insert(buf, c)
          end
        else
          if c == "'" or c == '"' then
            quote = c
          elseif c == "\\" and i < len then
            i = i + 1
            table.insert(buf, string.sub(cmd, i, i))
          elseif string.match(c, "%s") then
            break
          else
            table.insert(buf, c)
          end
        end
        i = i + 1
      end
      local tok = table.concat(buf)
      if tok ~= "" then
        table.insert(tokens, tok)
      end
    end
  end

  return tokens
end


local function basename(path)
  if type(path) ~= "string" then
    return nil
  end
  local tail = string.match(path, "([^/]+)$")
  return tail or path
end


local function collectExecIdentifiers(execStr, primarySet, secondarySet)
  local tokens = shellTokens(execStr)
  local idx = 1
  while idx <= #tokens do
    local tok = tokens[idx]
    local base = normalizeId(basename(tok))
    if not base then
      idx = idx + 1
    elseif string.match(tok, "^[%a_][%w_]*=") then
      idx = idx + 1
    elseif base == "env" or base == "uwsm" or base == "uwsm-app" or base == "switcherooctl" or base == "launch" then
      if base == "uwsm" and tokens[idx + 1] == "app" then
        idx = idx + 2
      else
        idx = idx + 1
      end
    elseif base == "--" or string.sub(tok, 1, 1) == "-" then
      idx = idx + 1
    elseif base == "flatpak" then
      local j = idx + 1
      while j <= #tokens do
        local ftok = tokens[j]
        if ftok ~= "run" and string.sub(ftok, 1, 1) ~= "-" then
          local fpId = normalizeId(ftok)
          if fpId then
            primarySet[fpId] = true
            local tail = reverseDnsTail(fpId)
            if tail then
              secondarySet[tail] = true
            end
          end
          break
        end
        j = j + 1
      end
      break
    else
      if not GENERIC_WRAPPERS[base] then
        secondarySet[base] = true
      end
      break
    end
  end
end


function M.detectCompositor()
  local detected = nil
  if type(noctalia.compositor) == "table" and type(noctalia.compositor.name) == "function" then
    local ok, rawName = pcall(noctalia.compositor.name)
    if ok and type(rawName) == "string" and rawName ~= "" then
      local lower = string.lower(rawName)
      if QUERY_COMMANDS[lower] then
        detected = lower
      end
    end
  end

  if not detected then
    local hyprSig = type(noctalia.getenv) == "function" and noctalia.getenv("HYPRLAND_INSTANCE_SIGNATURE") or nil
    local niriSock = type(noctalia.getenv) == "function" and noctalia.getenv("NIRI_SOCKET") or nil
    local swaySock = type(noctalia.getenv) == "function" and noctalia.getenv("SWAYSOCK") or nil
    if hyprSig and hyprSig ~= "" and noctalia.commandExists("hyprctl") then
      detected = "hyprland"
    elseif niriSock and niriSock ~= "" and noctalia.commandExists("niri") then
      detected = "niri"
    elseif swaySock and swaySock ~= "" and noctalia.commandExists("swaymsg") then
      detected = "sway"
    elseif noctalia.commandExists("umbriel") then
      detected = "umbriel"
    end
  end

  if not detected then
    return nil
  end

  local argv = QUERY_COMMANDS[detected]
  if not argv or not noctalia.commandExists(argv[1]) then
    return nil
  end

  return detected
end


local function collectSwayNodes(node, out)
  if type(node) ~= "table" then
    return
  end

  local pid = tonumber(node.pid)
  if pid and pid > 0 and node.id ~= nil then
    local wp = type(node.window_properties) == "table" and node.window_properties or nil
    table.insert(out, {
      backend = "sway",
      id = node.id,
      appIds = {
        node.app_id,
        wp and wp.class or nil,
        wp and wp.instance or nil,
      },
      focusRank = (node.focused == true) and 0 or 1,
    })
  end

  if type(node.nodes) == "table" then
    for _, child in ipairs(node.nodes) do
      collectSwayNodes(child, out)
    end
  end
  if type(node.floating_nodes) == "table" then
    for _, child in ipairs(node.floating_nodes) do
      collectSwayNodes(child, out)
    end
  end
end


function M.parseWindows(compositor, stdout)
  local windows = {}
  if type(stdout) ~= "string" or stdout == "" then
    return windows
  end

  local ok, decoded = pcall(noctalia.json.decode, stdout)
  if not ok or type(decoded) ~= "table" then
    return windows
  end

  if compositor == "hyprland" then
    for _, c in ipairs(decoded) do
      if type(c) == "table" and c.mapped ~= false and type(c.address) == "string" and c.address ~= "" then
        table.insert(windows, {
          backend = "hyprland",
          address = c.address,
          appIds = { c.class, c.initialClass },
          focusRank = tonumber(c.focusHistoryID) or 999999,
        })
      end
    end
  elseif compositor == "niri" then
    for _, w in ipairs(decoded) do
      if type(w) == "table" and tonumber(w.id) ~= nil then
        table.insert(windows, {
          backend = "niri",
          id = tonumber(w.id),
          appIds = { w.app_id },
          focusRank = (w.is_focused == true) and 0 or 1,
        })
      end
    end
  elseif compositor == "sway" then
    collectSwayNodes(decoded, windows)
  elseif compositor == "umbriel" then
    for _, w in ipairs(decoded) do
      if type(w) == "table" and w.id ~= nil and tostring(w.id) ~= "" then
        table.insert(windows, {
          backend = "umbriel",
          id = w.id,
          appIds = { w.app_id },
          focusRank = (w.active == true) and 0 or 1,
        })
      end
    end
  end

  return windows
end


function M.findMatchingWindow(windows, item, entry)
  if type(windows) ~= "table" or #windows == 0 then
    return nil
  end

  local primary = {}
  local secondary = {}
  local tertiary = {}

  if entry and entry.startupWmClass then
    local wm = normalizeId(entry.startupWmClass)
    if wm then
      primary[wm] = true
    end
  end

  local rawAppId = item and (item.appId or item.id) or (entry and entry.id)
  local normAppId = normalizeId(rawAppId)
  if normAppId then
    primary[normAppId] = true
    local tail = reverseDnsTail(normAppId)
    if tail then
      secondary[tail] = true
    end
  end

  local execStr = (entry and entry.exec) or (item and item.exec)
  if execStr then
    collectExecIdentifiers(execStr, primary, secondary)
  end

  local rawName = (entry and entry.name) or (item and item.name)
  local normName = normalizeId(rawName)
  if normName then
    tertiary[normName] = true
  end

  local bestWin = nil
  local bestScore = 0
  local bestRank = math.huge

  for _, win in ipairs(windows) do
    if type(win) == "table" and type(win.appIds) == "table" then
      local winScore = 0
      for _, rawId in ipairs(win.appIds) do
        local wid = normalizeId(rawId)
        if wid then
          local score = 0
          if primary[wid] then
            score = 100
          else
            local wTail = reverseDnsTail(wid)
            if wTail and (primary[wTail] or secondary[wTail]) then
              score = 80
            elseif secondary[wid] then
              score = 70
            elseif tertiary[wid] then
              score = 50
            end
          end
          if score > winScore then
            winScore = score
          end
        end
      end

      if winScore > 0 then
        local rank = tonumber(win.focusRank) or 999999
        if winScore > bestScore or (winScore == bestScore and rank < bestRank) then
          bestWin = win
          bestScore = winScore
          bestRank = rank
        end
      end
    end
  end

  return bestWin
end


function M.focusWindow(win)
  if type(win) ~= "table" then
    return false
  end

  if win.backend == "hyprland" and type(win.address) == "string" and win.address ~= "" then
    local target = "address:" .. win.address
    local expr = "hl.dsp.focus({ window = " .. string.format("%q", target) .. " })"
    return noctalia.runAsync({ "hyprctl", "dispatch", expr }, function(result)
      local out = result and noctalia.string.trim(result.stdout or "") or ""
      if not result or result.exitCode ~= 0 or out ~= "ok" then
        noctalia.runAsync({ "hyprctl", "dispatch", "focuswindow", target })
      end
    end)
  elseif win.backend == "niri" and win.id ~= nil then
    return noctalia.runAsync({ "niri", "msg", "action", "focus-window", "--id", string.format("%d", win.id) })
  elseif win.backend == "sway" and win.id ~= nil then
    return noctalia.runAsync({ "swaymsg", string.format("[con_id=%d] focus", win.id) })
  elseif win.backend == "umbriel" and win.id ~= nil then
    return noctalia.runAsync({ "umbriel", "msg", "window-focus", tostring(win.id) })
  end

  return false
end


function M.focusOrLaunch(item, opts, launchFn, onDone)
  local o = opts or {}
  local function doLaunch()
    if type(launchFn) == "function" then
      launchFn()
    end
    if type(onDone) == "function" then
      onDone(false)
    end
  end

  if o.discreteGpu == true or o.forceLaunch == true or o.allowFocus == false then
    doLaunch()
    return
  end

  if type(noctalia.getConfig) == "function" then
    local okCfg, cfgVal = pcall(noctalia.getConfig, "focus_existing")
    if okCfg and cfgVal == false then
      doLaunch()
      return
    end
  end

  local compositor = M.detectCompositor()
  if not compositor then
    doLaunch()
    return
  end

  local queryArgv = QUERY_COMMANDS[compositor]
  local started = noctalia.runAsync(queryArgv, function(result)
    if result and result.exitCode == 0 and not result.timedOut then
      local list = M.parseWindows(compositor, result.stdout)
      local match = M.findMatchingWindow(list, item, o.entry)
      if match and M.focusWindow(match) then
        if type(onDone) == "function" then
          onDone(true)
        end
        return
      end
    end
    doLaunch()
  end, 1500)

  if not started then
    doLaunch()
  end
end


return M
