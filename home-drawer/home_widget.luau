--!nonstrict

local apps = require("./core/apps.luau")
local layoutMod = require("./core/layout.luau")
local tile = require("./ui/tile.luau")

local CELL_W = 84
local CELL_H = 86
local CELL_GAP = 8
local GRID_PAD = 8
local FOLDER_HDR_H = 36
local MENU_W = 240
local MENU_ROW_H = 34
local MENU_GAP = 2
local MENU_PAD = 8
local MENU_HDR_H = 34
local MENU_SEP_H = 9
local MENU_MAX_H = 320
local PANEL_ID = "anddevel/home-drawer:drawer"
local WIDGET_TYPE = "anddevel/home-drawer:widget"

local layout = layoutMod.load()
local openFolder = nil
local hoveredKey = nil
local contextMenu = nil
local menuHoveredKey = nil


local function clearMenuState()
  contextMenu = nil
  menuHoveredKey = nil
end


noctalia.state.watch("layout", function(newLayout)
  if type(newLayout) == "table" and type(newLayout.items) == "table" then
    layout = newLayout
    openFolder = nil
    clearMenuState()
    update()
  end
end)


local function getGlobalSettingNumber(path, fallback, minVal, maxVal)
  if type(noctalia.getSetting) ~= "function" then
    return fallback
  end
  local ok, raw = pcall(noctalia.getSetting, path)
  local n = ok and tonumber(raw) or nil
  if not n then
    return fallback
  end
  return math.max(minVal, math.min(maxVal, n))
end


local function getGlobalScales()
  return {
    ui = getGlobalSettingNumber("accessibility.ui_scale", 1.0, 0.5, 3.0),
    font = getGlobalSettingNumber("accessibility.font_scale", 1.0, 0.5, 3.0),
    radius = getGlobalSettingNumber("shell.corner_radius_scale", 1.0, 0.0, 3.0),
  }
end


local function getWidgetBox()
  if type(noctalia.getSetting) ~= "function" then
    return nil, nil
  end
  local ok, widgets = pcall(noctalia.getSetting, "desktop_widgets.widget")
  if not ok or type(widgets) ~= "table" then
    return nil, nil
  end

  local focusedOutput = nil
  if type(noctalia.focusedOutputName) == "function" then
    local okOut, outName = pcall(noctalia.focusedOutputName)
    if okOut and type(outName) == "string" and outName ~= "" then
      focusedOutput = outName
    end
  end

  local chosen = nil
  for _, w in pairs(widgets) do
    if type(w) == "table" and w.type == WIDGET_TYPE and w.enabled ~= false then
      local bw = tonumber(w.box_width) or 0
      local bh = tonumber(w.box_height) or 0
      if bw > 0 and bh > 0 then
        if focusedOutput and w.output == focusedOutput then
          chosen = w
          break
        elseif not chosen then
          chosen = w
        end
      end
    end
  end

  if not chosen then
    return nil, nil
  end

  local bw = tonumber(chosen.box_width)
  local bh = tonumber(chosen.box_height)
  if not (type(chosen.settings) == "table" and chosen.settings.background == false) then
    local bgPad = (type(chosen.settings) == "table" and tonumber(chosen.settings.background_padding)) or 10
    bw = math.max(1, bw - (2 * bgPad))
    bh = math.max(1, bh - (2 * bgPad))
  end

  return bw, bh
end


local function getWidgetMetrics(scales)
  local function s(px)
    return math.max(1, math.floor((px * scales.ui) + 0.5))
  end

  local function sf(px)
    return math.max(8, math.floor((px * scales.ui * scales.font) + 0.5))
  end

  local function sr(px)
    return math.max(0, math.floor((px * scales.ui * scales.radius) + 0.5))
  end

  return {
    cellW = s(CELL_W),
    cellH = s(CELL_H),
    cellGap = s(CELL_GAP),
    gridPad = s(GRID_PAD),
    folderHdrH = math.max(s(FOLDER_HDR_H), sf(14) + s(16)),
    minIcon = s(44),
    maxIcon = s(64),
    tilePad = s(6),
    tileGap = s(6),
    tileRadius = sr(14),
    labelInset = s(8),
    tileFontPx = sf(10),
    folderTitlePx = sf(14),
    emptyPad = s(16),
    emptyGap = s(8),
    emptyRadius = sr(16),
    emptyMinW = s(220),
    emptyGlyph = s(28),
    emptyTitlePx = sf(13),
    emptySubPx = sf(11),
  }
end


local function getMenuMetrics(scales, hostScale)
  local hs = math.max(0.25, hostScale or 1.0)
  local effectiveUiScale = math.max(0.35, math.min(3.0, scales.ui / hs))
  local fontScale = scales.font
  local radiusScale = scales.radius

  local function s(px)
    return math.max(1, math.floor((px * effectiveUiScale) + 0.5))
  end

  local minFontPx = math.max(4, math.floor((8 / math.max(1.0, hs)) + 0.5))
  local minMenuW = math.max(80, math.floor((160 / math.max(1.0, hs)) + 0.5))
  local minMenuMaxH = math.max(90, math.floor((180 / math.max(1.0, hs)) + 0.5))
  local fontPx = math.max(minFontPx, math.floor((13 * effectiveUiScale * fontScale) + 0.5))
  local widthScale = math.max(effectiveUiScale, effectiveUiScale * fontScale)

  return {
    width = math.max(minMenuW, math.floor((MENU_W * widthScale) + 0.5)),
    rowH = math.max(s(MENU_ROW_H), fontPx + s(16)),
    hdrH = math.max(s(MENU_HDR_H), fontPx + s(16)),
    gap = s(MENU_GAP),
    cardGap = s(4),
    pad = s(MENU_PAD),
    rowPadH = s(8),
    rowGap = s(8),
    hdrPadH = s(4),
    hdrGap = s(6),
    sepH = s(MENU_SEP_H),
    maxH = math.max(minMenuMaxH, math.floor((MENU_MAX_H * widthScale) + 0.5)),
    margin = s(8),
    fontPx = fontPx,
    hdrIconPx = s(20),
    rowImgPx = s(18),
    rowGlyphPx = s(16),
    closeBtnPx = s(26),
    cardRadius = math.max(0, math.floor((12 * effectiveUiScale * radiusScale) + 0.5)),
    rowRadius = math.max(0, math.floor((8 * effectiveUiScale * radiusScale) + 0.5)),
    imgRadius = math.max(0, math.floor((4 * effectiveUiScale * radiusScale) + 0.5)),
    scrimRadius = math.max(0, math.floor((16 * effectiveUiScale * radiusScale) + 0.5)),
  }
end


local function closeContextMenu()
  if contextMenu ~= nil or menuHoveredKey ~= nil then
    clearMenuState()
    update()
  end
end


local function openContextMenu(item, r, c)
  local entry = nil
  if item.kind ~= "folder" then
    entry = apps.getDesktopEntry(item.appId or item.id)
  end

  hoveredKey = nil
  menuHoveredKey = nil
  contextMenu = {
    item = item,
    row = r or 1,
    col = c or 1,
    entry = entry,
    folderId = openFolder and openFolder.id or nil,
  }
  update()
end


local function launchAppItem(item, opts)
  local o = opts or {}
  if o.workDir == nil then
    local entry = apps.getDesktopEntry(item.appId or item.id)
    if entry and entry.workDir then
      o.workDir = entry.workDir
    end
  end
  apps.launch(item, o)
  clearMenuState()
  if openFolder ~= nil then
    openFolder = nil
  end
  update()
end


local function buildTile(item, m, r, c, wm)
  local tileKey = "tile-" .. item.id
  local isHovered = (contextMenu == nil) and (hoveredKey == tileKey)
  local children = tile.content(apps, item, m, {
    labelInset = wm.labelInset,
    fontPx = wm.tileFontPx,
    shadow = true,
  })

  local visualNode = ui.column({
    key = tileKey .. "-visual",
    width = m.cellW,
    height = m.cellH,
    padding = wm.tilePad,
    gap = wm.tileGap,
    align = "center",
    justify = "center",
    clip = true,
  }, children)

  local hitNode = ui.button({
    key = tileKey .. "-hit",
    width = m.cellW,
    height = m.cellH,
    variant = "ghost",
    opacity = 0.001,
    onHover = function(state)
      if contextMenu ~= nil then
        return
      end
      local isOver = (state == "true" or state == true)
      local nextKey = isOver and tileKey or nil
      if hoveredKey ~= nextKey then
        hoveredKey = nextKey
        update()
      end
    end,
    onClick = function()
      if contextMenu ~= nil then
        closeContextMenu()
        return
      end
      if item.kind == "folder" then
        openFolder = item
        hoveredKey = nil
        clearMenuState()
        update()
      else
        launchAppItem(item)
      end
    end,
    onRightClick = function()
      openContextMenu(item, r, c)
    end,
  })

  return ui.column({
    key = tileKey,
    width = m.cellW,
    height = m.cellH,
    gap = -m.cellH,
    radius = wm.tileRadius,
    clip = true,
    scale = isHovered and 1.06 or 1.0,
    fill = isHovered and "surface_container_highest/0.35" or nil,
  }, { visualNode, hitNode })
end


local function buildMenuItems(menu, mm)
  local item = menu.item
  local entry = menu.entry
  local entries = {}

  if item.kind == "folder" then
    table.insert(entries, {
      id = "open-folder",
      glyph = "folder-open",
      label = noctalia.tr("ui.menu_open_folder"),
      onSelect = function()
        openFolder = item
        hoveredKey = nil
        clearMenuState()
        update()
      end,
    })
    table.insert(entries, {
      id = "edit-home",
      glyph = "layout-grid",
      label = noctalia.tr("ui.edit_home"),
      onSelect = function()
        noctalia.state.set("pending_mode", "editor")
        clearMenuState()
        update()
        noctalia.togglePanel(PANEL_ID)
      end,
    })
    table.insert(entries, { kind = "separator" })
    table.insert(entries, {
      id = "remove-folder",
      glyph = "trash",
      destructive = true,
      label = noctalia.tr("ui.menu_remove_folder"),
      onSelect = function()
        clearMenuState()
        layoutMod.removeById(layout, item.id)
        update()
      end,
    })
    return entries
  end

  table.insert(entries, {
    id = "open",
    glyph = "player-play",
    label = noctalia.tr("ui.menu_open"),
    onSelect = function()
      launchAppItem(item, { workDir = entry and entry.workDir or nil })
    end,
  })

  if entry and type(entry.actions) == "table" then
    for _, action in ipairs(entry.actions) do
      table.insert(entries, {
        id = "xdg-" .. action.id,
        glyph = "bolt",
        imagePath = action.icon and apps.resolveIcon(action.icon, mm.rowImgPx) or nil,
        label = action.name,
        onSelect = function()
          apps.launchAction(item, action, entry)
          clearMenuState()
          if openFolder ~= nil then
            openFolder = nil
          end
          update()
        end,
      })
    end
  end

  if noctalia.commandExists("switcherooctl") then
    table.insert(entries, {
      id = "discrete-gpu",
      glyph = "cpu",
      label = noctalia.tr("ui.menu_discrete_gpu"),
      onSelect = function()
        launchAppItem(item, {
          workDir = entry and entry.workDir or nil,
          discreteGpu = true,
        })
      end,
    })
  end

  if entry and entry.workDir then
    table.insert(entries, {
      id = "open-workdir",
      glyph = "folder-open",
      label = noctalia.tr("ui.menu_open_workdir"),
      onSelect = function()
        clearMenuState()
        update()
        noctalia.openPath(entry.workDir)
      end,
    })
  end

  table.insert(entries, { kind = "separator" })
  table.insert(entries, {
    id = "edit-home",
    glyph = "layout-grid",
    label = noctalia.tr("ui.edit_home"),
    onSelect = function()
      noctalia.state.set("pending_mode", "editor")
      clearMenuState()
      update()
      noctalia.togglePanel(PANEL_ID)
    end,
  })

  if menu.folderId then
    table.insert(entries, {
      id = "remove-folder-item",
      glyph = "folder-minus",
      destructive = true,
      label = noctalia.tr("ui.menu_remove_from_folder"),
      onSelect = function()
        clearMenuState()
        local _, folderDeleted = layoutMod.removeFromFolder(layout, menu.folderId, item.id)
        if folderDeleted then
          openFolder = nil
        end
        update()
      end,
    })
  else
    table.insert(entries, {
      id = "unpin",
      glyph = "pin-off",
      destructive = true,
      label = noctalia.tr("ui.menu_unpin"),
      onSelect = function()
        clearMenuState()
        layoutMod.removeById(layout, item.id)
        update()
      end,
    })
  end

  return entries
end


local function buildMenuRow(spec, mm)
  local rowKey = "ctx-row-" .. spec.id
  local isHovered = (menuHoveredKey == rowKey)
  local iconNode
  if spec.imagePath then
    iconNode = ui.image({ path = spec.imagePath, width = mm.rowImgPx, height = mm.rowImgPx, radius = mm.imgRadius, fit = "contain" })
  else
    iconNode = ui.glyph({
      name = spec.glyph or "bolt",
      size = mm.rowGlyphPx,
      color = spec.destructive and "error" or "on_surface_variant",
    })
  end

  return ui.row({
    key = rowKey,
    height = mm.rowH,
    paddingH = mm.rowPadH,
    gap = mm.rowGap,
    align = "center",
    radius = mm.rowRadius,
    fill = isHovered and "surface_container_highest/0.65" or nil,
    onHover = function(state)
      local isOver = (state == "true" or state == true)
      local nextKey = isOver and rowKey or nil
      if menuHoveredKey ~= nextKey then
        menuHoveredKey = nextKey
        update()
      end
    end,
    onClick = spec.onSelect,
  }, {
    iconNode,
    ui.label({
      text = spec.label,
      fontSize = mm.fontPx,
      maxLines = 1,
      flexGrow = 1,
      color = spec.destructive and "error" or "on_surface",
    }),
  })
end


local function computeMenuBody(menu, mm)
  local entries = buildMenuItems(menu, mm)
  local bodyNodes = {}
  local bodyContentH = 0
  local sepIdx = 0

  for i, spec in ipairs(entries) do
    if i > 1 then
      bodyContentH = bodyContentH + mm.gap
    end
    if spec.kind == "separator" then
      sepIdx = sepIdx + 1
      table.insert(bodyNodes, ui.column({
        key = "ctx-sep-" .. tostring(sepIdx),
        height = mm.sepH,
        justify = "center",
      }, {
        ui.separator({ orientation = "horizontal", color = "outline_variant", opacity = 0.3 }),
      }))
      bodyContentH = bodyContentH + mm.sepH
    else
      table.insert(bodyNodes, buildMenuRow(spec, mm))
      bodyContentH = bodyContentH + mm.rowH
    end
  end

  return bodyNodes, bodyContentH
end


local function measureMenuHeight(bodyContentH, maxHeightCap, mm)
  local chromeH = (mm.pad * 2) + mm.hdrH + (mm.cardGap * 2) + 1
  local cap = maxHeightCap and math.min(mm.maxH, maxHeightCap) or mm.maxH
  local maxListH = math.max(mm.rowH, cap - chromeH)
  local needsScroll = (bodyContentH > maxListH)
  local listH = needsScroll and maxListH or bodyContentH
  return chromeH + listH, listH, needsScroll
end


local function buildContextMenuOverlay(menu, bodyNodes, bodyContentH, canvasW, canvasH, baseOffsetY, wm, mm)
  local menuH, listH, needsScroll = measureMenuHeight(bodyContentH, canvasH - (mm.margin * 2), mm)
  local item = menu.item

  local bodyNode
  if needsScroll then
    bodyNode = ui.scroll({
      key = "ctx-scroll",
      height = listH,
      gap = mm.gap,
      align = "stretch",
    }, bodyNodes)
  else
    bodyNode = ui.column({
      key = "ctx-list",
      gap = mm.gap,
      align = "stretch",
    }, bodyNodes)
  end

  local menuCard = ui.column({
    key = "ctx-menu",
    width = mm.width,
    padding = mm.pad,
    gap = mm.cardGap,
    radius = mm.cardRadius,
    fill = "surface_container",
    border = "outline_variant/0.6",
    borderWidth = 1,
    onClick = function() end,
  }, {
    ui.row({
      key = "ctx-hdr",
      height = mm.hdrH,
      paddingH = mm.hdrPadH,
      gap = mm.hdrGap,
      align = "center",
    }, {
      tile.icon(apps, item, mm.hdrIconPx, false),
      ui.label({
        text = item.name or "",
        fontSize = mm.fontPx,
        fontWeight = "bold",
        maxLines = 1,
        flexGrow = 1,
        color = "on_surface",
      }),
      ui.button({
        key = "ctx-close",
        glyph = "x",
        variant = "ghost",
        controlSize = "sm",
        width = mm.closeBtnPx,
        height = mm.closeBtnPx,
        onClick = closeContextMenu,
      }),
    }),
    ui.separator({ orientation = "horizontal", color = "outline_variant", opacity = 0.25 }),
    bodyNode,
  })

  local cellX = wm.gridPad + ((menu.col - 1) * (wm.cellW + wm.cellGap))
  local cellY = baseOffsetY + wm.gridPad + ((menu.row - 1) * (wm.cellH + wm.cellGap))
  local rightX = cellX + wm.cellW + 4
  local leftX = cellX - mm.width - 4
  local menuX
  if rightX + mm.width <= canvasW - mm.margin then
    menuX = rightX
  elseif leftX >= mm.margin then
    menuX = leftX
  else
    menuX = rightX
  end
  menuX = math.max(mm.margin, math.min(canvasW - mm.width - mm.margin, menuX))
  local menuY = math.max(mm.margin, math.min(canvasH - menuH - mm.margin, cellY))

  local posChildren = {}
  if menuY > 0 then
    table.insert(posChildren, ui.spacer({ height = menuY, flexGrow = 0 }))
  end
  local rowChildren = {}
  if menuX > 0 then
    table.insert(rowChildren, ui.spacer({ width = menuX, flexGrow = 0 }))
  end
  table.insert(rowChildren, menuCard)
  table.insert(posChildren, ui.row({ key = "ctx-pos-row", gap = 0, align = "start" }, rowChildren))

  return ui.column({
    key = "ctx-scrim",
    width = canvasW,
    height = canvasH,
    gap = 0,
    align = "start",
    justify = "start",
    onClick = closeContextMenu,
  }, posChildren)
end


local function renderWithContextMenu(baseNode, baseW, baseH, baseOffsetY, scales, wm)
  local boxW, boxH = getWidgetBox()
  local hostScale = (boxW and boxH) and math.min(boxW / baseW, boxH / baseH) or 1.0
  local mm = getMenuMetrics(scales, hostScale)
  local bodyNodes, bodyContentH = computeMenuBody(contextMenu, mm)
  local neededMenuH = measureMenuHeight(bodyContentH, nil, mm)
  local canvasW = math.max(baseW, mm.width + (mm.margin * 3))
  local canvasH = math.max(baseH, neededMenuH + (mm.margin * 3))

  if boxW and boxH and (canvasW > baseW or canvasH > baseH) then
    hostScale = math.min(boxW / canvasW, boxH / canvasH)
    mm = getMenuMetrics(scales, hostScale)
    bodyNodes, bodyContentH = computeMenuBody(contextMenu, mm)
    neededMenuH = measureMenuHeight(bodyContentH, nil, mm)
    canvasW = math.max(baseW, mm.width + (mm.margin * 3))
    canvasH = math.max(baseH, neededMenuH + (mm.margin * 3))
  end

  local baseLayer = ui.column({
    key = "home-base",
    width = canvasW,
    height = canvasH,
    minWidth = baseW,
    minHeight = baseH,
  }, { baseNode })
  local overlayLayer = buildContextMenuOverlay(contextMenu, bodyNodes, bodyContentH, canvasW, canvasH, baseOffsetY, wm, mm)
  desktopWidget.render(ui.column({
    key = "home-root",
    width = canvasW,
    height = canvasH,
    clip = true,
    gap = -canvasH,
  }, { baseLayer, overlayLayer }))
end


function update()
  local scales = getGlobalScales()
  local wm = getWidgetMetrics(scales)
  local numCols = layout.cols or 5
  local numRows = layout.rows or 4
  local showLabels = (layout.showLabels ~= false)
  local viewport = {
    width = (numCols * wm.cellW) + ((numCols - 1) * wm.cellGap) + (wm.gridPad * 2),
    height = (numRows * wm.cellH) + ((numRows - 1) * wm.cellGap) + (wm.gridPad * 2),
  }

  if openFolder then
    local totalFolderRows = math.max(1, math.ceil(#openFolder.items / numCols))
    local folderGrid = tile.grid(viewport, {
      keyPrefix = "folder",
      cols = numCols,
      rows = numRows,
      totalRows = totalFolderRows,
      gap = wm.cellGap,
      padding = 0,
      minCell = wm.cellW,
      minIcon = wm.minIcon,
      maxIcon = wm.maxIcon,
      showLabels = showLabels,
      renderCell = function(r, c, idx, m)
        local sub = openFolder.items[idx]
        return sub and buildTile(sub, m, r, c, wm) or nil
      end,
    })

    local folderContentH = (wm.gridPad * 2) + wm.folderHdrH + wm.cellGap + (totalFolderRows * wm.cellH) + ((totalFolderRows - 1) * wm.cellGap)
    local baseW = viewport.width
    local baseH = math.max(viewport.height, folderContentH)
    local folderBase = ui.column({
      gap = wm.cellGap,
      padding = wm.gridPad,
      minWidth = viewport.width,
      minHeight = viewport.height,
    }, {
      ui.row({ key = "fhdr", gap = wm.cellGap, align = "center" }, {
        ui.button({
          key = "fback",
          glyph = "arrow-left",
          variant = "ghost",
          controlSize = "sm",
          onClick = function()
            openFolder = nil
            clearMenuState()
            update()
          end,
        }),
        ui.label({ text = openFolder.name, fontSize = wm.folderTitlePx, fontWeight = "bold", flexGrow = 1 }),
      }),
      folderGrid,
    })

    if contextMenu then
      renderWithContextMenu(folderBase, baseW, baseH, wm.folderHdrH, scales, wm)
      return
    end

    desktopWidget.render(folderBase)
    return
  end

  if not openFolder and #layout.items == 0 then
    clearMenuState()
    desktopWidget.render(ui.column({
      key = "home-empty",
      padding = wm.emptyPad,
      gap = wm.emptyGap,
      align = "center",
      justify = "center",
      radius = wm.emptyRadius,
      fill = "surface_container/0.55",
      border = "outline_variant/0.35",
      borderWidth = 1,
      minWidth = wm.emptyMinW,
    }, {
      ui.glyph({ name = "apps", size = wm.emptyGlyph, color = "primary" }),
      ui.label({ text = noctalia.tr("ui.empty_title"), fontSize = wm.emptyTitlePx, fontWeight = "bold", color = "on_surface", shadow = true }),
      ui.label({ text = noctalia.tr("ui.empty_subtitle"), fontSize = wm.emptySubPx, color = "on_surface_variant" }),
      ui.button({
        key = "empty-open-drawer",
        text = noctalia.tr("ui.open_drawer"),
        glyph = "layout-grid",
        variant = "secondary",
        controlSize = "sm",
        onClick = function()
          noctalia.togglePanel(PANEL_ID)
        end,
      }),
    }))
    return
  end

  local homeGrid = tile.grid(viewport, {
    keyPrefix = "home",
    cols = numCols,
    rows = numRows,
    gap = wm.cellGap,
    padding = wm.gridPad,
    minCell = wm.cellW,
    minIcon = wm.minIcon,
    maxIcon = wm.maxIcon,
    showLabels = showLabels,
    renderCell = function(r, c, _, m)
      local _, item = layoutMod.findAtCell(layout, r, c)
      return item and buildTile(item, m, r, c, wm) or nil
    end,
  })

  if contextMenu then
    renderWithContextMenu(homeGrid, viewport.width, viewport.height, 0, scales, wm)
    return
  end

  desktopWidget.render(ui.column({
    minWidth = viewport.width,
    minHeight = viewport.height,
  }, { homeGrid }))
end


function onConfigChanged()
  update()
end
