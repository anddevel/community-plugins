--!nonstrict

local apps = require("./core/apps.luau")
local layoutMod = require("./core/layout.luau")
local windows = require("./core/windows.luau")
local tile = require("./ui/tile.luau")
local appDrawer = require("./ui/app_drawer.luau")
local gridEditor = require("./ui/grid_editor.luau")

local layout = layoutMod.load()
local selectedIdx = 1
local catalog = {}
local loading = false
local mode = "drawer"
local query = ""
local searchGen = 0
local page = 1
local editingFolderId = nil
local folderNameDraft = ""
local drawerContextMenu = nil
local editorContextMenu = nil
local drawerMenuHoveredKey = nil
local launchedThisOpen = false


local function clearContextMenu()
  drawerContextMenu = nil
  editorContextMenu = nil
  drawerMenuHoveredKey = nil
end


local function clearQuery()
  query = ""
  searchGen += 1
end


local function clearFolderEdit()
  editingFolderId = nil
  folderNameDraft = ""
end


local function isPagedView()
  return layout.pagedView ~= false
end


local function saveAndRender()
  layoutMod.save(layout)
  render()
end


local function launchAndClose(app, opts)
  if launchedThisOpen then
    return
  end
  launchedThisOpen = true
  local o = opts and {
    workDir = opts.workDir,
    discreteGpu = opts.discreteGpu,
  } or {}
  local appKey = app and (app.appId or app.id)
  local entry = appKey and apps.getDesktopEntry(appKey) or nil
  if o.workDir == nil and entry and entry.workDir then
    o.workDir = entry.workDir
  end
  windows.focusOrLaunch(app, { entry = entry, discreteGpu = o.discreteGpu }, function()
    apps.launch(app, o)
  end, function()
    panel.close()
  end)
end


local function pinApp(app)
  if not app then
    return
  end
  layoutMod.pinToFirstEmpty(layout, app)
  render()
end


local function openAppContextMenu(app, r, c)
  if not app then
    return
  end

  local entry = apps.getDesktopEntry(app.id)
  editorContextMenu = nil
  drawerContextMenu = {
    app = app,
    entry = entry,
    row = r or 1,
    col = c or 1,
  }
  drawerMenuHoveredKey = nil
  render()
end


local function openEditorContextMenu(item, r, c)
  if not item then
    return
  end

  local entry = nil
  if item.kind ~= "folder" then
    entry = apps.getDesktopEntry(item.appId or item.id)
  end
  drawerContextMenu = nil
  editorContextMenu = {
    item = item,
    entry = entry,
    row = r or 1,
    col = c or 1,
  }
  drawerMenuHoveredKey = nil
  render()
end


local function parseCellTarget(target)
  local raw = tostring(target or "")
  local r, c = string.match(raw, "(%d+)[:%-](%d+)")
  return tonumber(r), tonumber(c)
end


local function parseDragPayload(raw)
  local text = tostring(raw or "")
  local kind, id = string.match(text, "^([^|]+)|(.+)$")
  if kind and id then
    return kind, id
  end
  return nil, nil
end


local function buildContext()
  return {
    apps = apps,
    layoutMod = layoutMod,
    tile = tile,
    layout = layout,
    catalog = catalog,
    loading = loading,
    query = query,
    searchGen = searchGen,
    page = page,
    pagedView = isPagedView(),
    showClose = (noctalia.getSetting("shell.show_close_buttons") ~= false),
    editingFolderId = editingFolderId,
    folderNameDraft = folderNameDraft,
    contextMenu = drawerContextMenu,
    editorContextMenu = editorContextMenu,
    menuHoveredKey = drawerMenuHoveredKey,
    onTileHover = function(_, matchIdx, isOver)
      if drawerContextMenu ~= nil or not isOver or not matchIdx then
        return
      end
      if selectedIdx ~= matchIdx then
        selectedIdx = matchIdx
        render()
      end
    end,
    onLaunch = function(app, opts)
      clearContextMenu()
      launchAndClose(app, opts)
    end,
    onPin = pinApp,
    onContextMenu = openAppContextMenu,
    onEditorContextMenu = openEditorContextMenu,
    onCloseContextMenu = function()
      if drawerContextMenu ~= nil or editorContextMenu ~= nil or drawerMenuHoveredKey ~= nil then
        clearContextMenu()
        render()
      end
    end,
    onRemoveItem = function(itemId)
      clearContextMenu()
      if itemId and itemId == editingFolderId then
        clearFolderEdit()
      end
      if itemId then
        layoutMod.removeById(layout, itemId)
      end
      render()
    end,
    onMenuHover = function(nextKey)
      if drawerMenuHoveredKey ~= nextKey then
        drawerMenuHoveredKey = nextKey
        render()
      end
    end,
    onLaunchAction = function(app, action, entry)
      clearContextMenu()
      render()
      apps.launchAction(app, action, entry)
      panel.close()
    end,
    onOpenWorkDir = function(dir)
      clearContextMenu()
      render()
      noctalia.openPath(dir)
      panel.close()
    end,
    onPinFromMenu = function(app)
      clearContextMenu()
      if app then
        layoutMod.pinToFirstEmpty(layout, app)
      end
      mode = "editor"
      clearQuery()
      render()
    end,
    selectedIdx = selectedIdx,
    onQueryChange = function(val)
      clearContextMenu()
      query = val or ""
      page = 1
      selectedIdx = 1
      render()
    end,
    onSubmitTop = function()
      local matches = apps.filter(catalog, query)
      local target = matches[selectedIdx] or matches[1]
      if target then
        clearContextMenu()
        launchAndClose(target)
      end
    end,
    onOpenEditor = function()
      clearContextMenu()
      mode = "editor"
      clearQuery()
      render()
    end,
    onBackToDrawer = function()
      clearContextMenu()
      mode = "drawer"
      clearQuery()
      clearFolderEdit()
      page = 1
      render()
    end,
    onClose = function()
      clearContextMenu()
      panel.close()
    end,
    onPageChange = function(nextPage)
      clearContextMenu()
      page = nextPage
      local pageSize = (layout.cols or 5) * (layout.rows or 4)
      selectedIdx = ((page -1) * pageSize) + 1
      render()
    end,
    onAdjustGrid = function(dCols, dRows)
      clearContextMenu()
      layoutMod.adjustGrid(layout, dCols, dRows)
      render()
    end,
    onAdjustIconSize = function(delta)
      clearContextMenu()
      layoutMod.adjustIconSize(layout, delta)
      render()
    end,
    onToggleLabels = function(val)
      clearContextMenu()
      if type(val) == "boolean" then
        layout.showLabels = val
      else
        layout.showLabels = (layout.showLabels == false)
      end
      saveAndRender()
    end,
    onTogglePagedView = function(val)
      clearContextMenu()
      if type(val) == "boolean" then
        layout.pagedView = val
      else
        layout.pagedView = not isPagedView()
      end
      local pageSize = (layout.cols or 5) * (layout.rows or 4)
      page = math.floor((selectedIdx - 1) / pageSize) + 1
      saveAndRender()
    end,
    onSelectFolder = function(folderId)
      clearContextMenu()
      local idx = layoutMod.findIndex(layout, folderId)
      local item = idx and layout.items[idx]
      if item and item.kind == "folder" then
        editingFolderId = folderId
        folderNameDraft = item.name or noctalia.tr("ui.folder_default")
        render()
      end
    end,
    onFolderNameChange = function(val)
      folderNameDraft = val or ""
      render()
    end,
    onFolderNameCommit = function()
      if editingFolderId then
        local trimmed = noctalia.string.trim(folderNameDraft)
        local finalName = (trimmed and trimmed ~= "") and trimmed or noctalia.tr("ui.folder_default")
        layoutMod.renameFolder(layout, editingFolderId, finalName)
      end
      clearFolderEdit()
      render()
    end,
    onFolderNameCancel = function()
      clearFolderEdit()
      render()
    end,
  }
end


function onKey(chord, pressed, repeated)
  if not pressed or mode ~= "drawer" then
    return
  end

  if drawerContextMenu ~= nil then
    clearContextMenu()
    render()
    return
  end

  local matches = apps.filter(catalog, query)
  local total = #matches
  if total == 0 then
    return
  end

  local cols = layout.cols or 5
  local rows = layout.rows or 4
  local pageSize = cols * rows
  local totalPages = math.max(1, math.ceil(total / pageSize))

  if chord == "Right" then
    selectedIdx = math.min(total, selectedIdx + 1)
  elseif chord == "Left" then
    selectedIdx = math.max(1, selectedIdx - 1)
  elseif chord == "Down" then
    selectedIdx = math.min(total, selectedIdx + cols)
  elseif chord == "Up" then
    selectedIdx = math.max(1, selectedIdx - cols)
  elseif chord == "Page_Down" then
    if not isPagedView() then
      selectedIdx = math.min(total, selectedIdx + pageSize)
    else
      page = math.min(totalPages, page + 1)
      selectedIdx = math.min(total, ((page - 1) * pageSize) + 1)
    end
  elseif chord == "Page_Up" then
    if not isPagedView() then
      selectedIdx = math.max(1, selectedIdx - pageSize)
    else
      page = math.max(1, page - 1)
      selectedIdx = ((page - 1) * pageSize) + 1
    end
  elseif chord == "Return" then
    if repeated then
      return
    end
    local target = matches[selectedIdx] or matches[1]
    if target then
      launchAndClose(target)
    end
    return
  else
    return
  end

  page = math.floor((selectedIdx - 1) / pageSize) + 1
  render()
end


function render()
  local outW, outH = tile.focusedOutputSize()
  local ctx = buildContext()
  local tree = (mode == "editor")
    and gridEditor.render(ctx, outW, outH)
    or appDrawer.render(ctx, outW, outH)

  panel.render(tree)
end


function onGridDrop(payload, target)
  local r, c = parseCellTarget(target)
  local kind, id = parseDragPayload(payload)
  if not r or not c or not kind or not id then
    return
  end

  local incoming, srcRow, srcCol = nil, nil, nil
  if kind == "tile" then
    local idx = layoutMod.findIndex(layout, id)
    if not idx then
      return
    end
    incoming = layout.items[idx]
    srcRow, srcCol = incoming.row, incoming.col
    if srcRow == r and srcCol == c then
      return
    end
    table.remove(layout.items, idx)
  elseif kind == "catalog" then
    local app = apps.findById(catalog, id)
    if app then
      incoming = layoutMod.makeAppTile(app, r, c)
    end
  end

  if incoming then
    clearContextMenu()
    layoutMod.placeIncoming(layout, incoming, r, c, srcRow, srcCol)
    saveAndRender()
  end
end


function onTrashDrop(payload)
  local kind, id = parseDragPayload(payload)
  if kind == "tile" and id and id ~= "" then
    clearContextMenu()
    if id == editingFolderId then
      clearFolderEdit()
    end
    layoutMod.removeById(layout, id)
    render()
  end
end


function onOpen()
  layout = layoutMod.load()
  selectedIdx = 1
  launchedThisOpen = false
  local pendingMode = noctalia.state.get("pending_mode")
  if pendingMode == "editor" then
    noctalia.state.set("pending_mode", nil)
    mode = "editor"
  else
    mode = "drawer"
  end
  clearQuery()
  clearFolderEdit()
  clearContextMenu()
  page = 1

  local cached, stale = apps.loadCache()
  if type(cached) == "table" and #cached > 0 then
    catalog = cached
    loading = false
    render()
    if not stale then
      return
    end
  else
    loading = true
    render()
  end

  apps.scanAsync(function(fresh, changed)
    if changed and type(fresh) == "table" and #fresh > 0 then
      catalog = fresh
      loading = false
      render()
    elseif loading then
      catalog = apps.loadCache() or {}
      loading = false
      render()
    end
  end)
end


function onClose()
  selectedIdx = 1
  launchedThisOpen = false
  mode = "drawer"
  clearQuery()
  clearFolderEdit()
  clearContextMenu()
  page = 1
end


function onConfigChanged()
  render()
end
