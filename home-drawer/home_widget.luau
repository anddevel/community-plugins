--!nonstrict

local apps = require("./core/apps.luau")
local layoutMod = require("./core/layout.luau")
local windows = require("./core/windows.luau")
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
local HOST_INSET_X = 13
local HOST_INSET_Y = 10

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


local function getGlobalScales()
  return tile.scales()
end


local function getWidgetBox()
  if type(noctalia.getSetting) ~= "function" then
    return nil, nil
  end
  local widgets = nil
  local ok, rawWidgets = pcall(noctalia.getSetting, "desktop_widgets.widget")
  if ok and type(rawWidgets) == "table" then
    widgets = rawWidgets
  else
    local okAll, cfg = pcall(noctalia.getSetting, "desktop_widgets")
    if okAll and type(cfg) == "table" and type(cfg.widget) == "table" then
      widgets = cfg.widget
    end
  end
  if type(widgets) ~= "table" then
    return nil, nil
  end

  local focusedOutput = nil
  if type(noctalia.focusedOutputName) == "function" then
    local okOut, outName = pcall(noctalia.focusedOutputName)
    if okOut and type(outName) == "string" and outName ~= "" then
      focusedOutput = outName
    end
  end

  local pluginPrefixedType = "plugin:" .. WIDGET_TYPE
  local chosen = nil
  for _, w in pairs(widgets) do
    local wType = type(w) == "table" and w.type or nil
    if (wType == WIDGET_TYPE or wType == pluginPrefixedType) and w.enabled ~= false then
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

  local outW, outH = nil, nil
  if type(noctalia.outputs) == "function" then
    local okOuts, outs = pcall(noctalia.outputs)
    if okOuts and type(outs) == "table" then
      local targetOut = nil
      for _, o in ipairs(outs) do
        if type(o) == "table" then
          if chosen.output and o.name == chosen.output then
            targetOut = o
            break
          elseif not targetOut and (o.focused or (focusedOutput and o.name == focusedOutput)) then
            targetOut = o
          end
        end
      end
      targetOut = targetOut or outs[1]
      if type(targetOut) == "table" then
        outW = tonumber(targetOut.width)
        outH = tonumber(targetOut.height)
      end
    end
  end

  local pw = tonumber(chosen.placement_width) or 0
  local ph = tonumber(chosen.placement_height) or 0
  local sx = (outW and outW > 0 and pw > 0) and (outW / pw) or 1.0
  local sy = (outH and outH > 0 and ph > 0) and (outH / ph) or 1.0

  local bw = tonumber(chosen.box_width) * sx
  local bh = tonumber(chosen.box_height) * sy
  local insetX, insetY = HOST_INSET_X, HOST_INSET_Y
  if type(chosen.settings) == "table" then
    if chosen.settings.background == false then
      insetX, insetY = 0, 0
    elseif tonumber(chosen.settings.background_padding) ~= nil then
      local bgPad = math.max(0, tonumber(chosen.settings.background_padding))
      insetX, insetY = bgPad, bgPad
    end
  end

  return math.max(120, math.floor(bw - (2 * insetX) + 0.5)), math.max(80, math.floor(bh - (2 * insetY) + 0.5))
end


local function getWidgetMetrics(scales, iconSize)
  local s = scales.s
  local sf = scales.sf
  local sr = scales.sr

  local iconPx = tile.iconPx(iconSize, scales.ui)
  local tileFontPx = sf(11)
  local cellW, cellH, tilePad, tileGap = tile.tilePillSize(iconPx, tileFontPx, scales)

  return {
    cellW = cellW,
    cellH = cellH,
    cellGap = s(CELL_GAP),
    gridPad = s(GRID_PAD),
    folderHdrH = math.max(s(32), sf(15) + s(12)),
    folderCardPad = s(14),
    folderCardGap = s(10),
    folderCardRadius = sr(20),
    folderCloseBtnPx = s(26),
    iconPx = iconPx,
    iconRadius = sr(10),
    tilePad = tilePad,
    tileGap = tileGap,
    tileRadius = sr(14),
    labelInset = s(8),
    tileFontPx = tileFontPx,
    folderTitlePx = sf(15),
    emptyPad = s(16),
    emptyGap = s(8),
    emptyRadius = sr(16),
    emptyMinW = s(220),
    emptyGlyph = s(28),
    emptyTitlePx = sf(13),
    emptySubPx = sf(11),
    margin = s(8),
  }
end


local function getMenuMetrics(scales, maxW, maxH)
  local uiScale = scales.ui
  local fontScale = scales.font
  local radiusScale = scales.radius

  local function s(px)
    return math.max(1, math.floor((px * uiScale) + 0.5))
  end

  local fontPx = math.max(8, math.floor((13 * uiScale * fontScale) + 0.5))
  local widthScale = math.max(uiScale, uiScale * fontScale)
  local width = math.max(160, math.floor((MENU_W * widthScale) + 0.5))
  if maxW then
    width = math.min(width, math.max(140, maxW))
  end

  local menuMaxH = math.max(180, math.floor((MENU_MAX_H * widthScale) + 0.5))
  if maxH then
    menuMaxH = math.min(menuMaxH, math.max(120, maxH))
  end

  return {
    width = width,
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
    maxH = menuMaxH,
    margin = s(8),
    fontPx = fontPx,
    hdrIconPx = s(20),
    rowImgPx = s(18),
    rowGlyphPx = s(16),
    closeBtnPx = s(26),
    cardRadius = math.max(0, math.floor((12 * uiScale * radiusScale) + 0.5)),
    rowRadius = math.max(0, math.floor((8 * uiScale * radiusScale) + 0.5)),
    imgRadius = math.max(0, math.floor((4 * uiScale * radiusScale) + 0.5)),
    scrimRadius = math.max(0, math.floor((16 * uiScale * radiusScale) + 0.5)),
  }
end


local function closeContextMenu()
  if contextMenu ~= nil or menuHoveredKey ~= nil then
    clearMenuState()
    update()
  end
end


local function closeFolder()
  if openFolder ~= nil then
    openFolder = nil
    hoveredKey = nil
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
  local entry = apps.getDesktopEntry(item.appId or item.id)
  if o.workDir == nil and entry and entry.workDir then
    o.workDir = entry.workDir
  end
  clearMenuState()
  if openFolder ~= nil then
    openFolder = nil
  end
  update()
  windows.focusOrLaunch(item, { entry = entry, discreteGpu = o.discreteGpu }, function()
    apps.launch(item, o)
  end)
end


local function buildTile(item, m, r, c, wm, isBackground)
  local tileKey = "tile-" .. item.id
  local isHovered = (not isBackground) and (contextMenu == nil) and (hoveredKey == tileKey)
  local tileW = math.min(m.cellW, wm.cellW)
  local tileH = math.min(m.cellH, wm.cellH)
  local children = tile.content(apps, item, m, {
    iconPx = wm.iconPx,
    iconRadius = wm.iconRadius,
    cellW = tileW,
    labelInset = wm.labelInset,
    fontPx = wm.tileFontPx,
    labelColor = isHovered and "on_primary_container" or "on_surface",
    shadow = not isHovered,
  })

  local visualNode = ui.column({
    key = tileKey .. "-visual",
    width = tileW,
    height = tileH,
    padding = wm.tilePad,
    gap = wm.tileGap,
    align = "center",
    justify = "center",
    clip = true,
  }, children)

  local hitNode = ui.button({
    key = tileKey .. "-hit",
    width = tileW,
    height = tileH,
    variant = "ghost",
    opacity = 0.001,
    onHover = function(state)
      if isBackground or contextMenu ~= nil then
        return
      end
      local isOver = (state == "true" or state == true)
      if isOver then
        if hoveredKey ~= tileKey then
          hoveredKey = tileKey
          update()
        end
      elseif hoveredKey == tileKey then
        hoveredKey = nil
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

  local tileNode = ui.column({
    key = tileKey,
    width = tileW,
    height = tileH,
    gap = -tileH,
    radius = wm.tileRadius,
    clip = true,
    fill = isHovered and "primary_container/0.75" or "primary_container/0",
    border = isHovered and "primary/0.85" or "primary/0",
    borderWidth = isHovered and 1 or 0,
  }, { visualNode, hitNode })

  if m.cellW > tileW or m.cellH > tileH then
    return ui.column({
      key = tileKey .. "-slot",
      width = m.cellW,
      height = m.cellH,
      align = "center",
      justify = "center",
    }, { tileNode })
  end

  return tileNode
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
    fill = isHovered and "surface_container_highest/0.65" or "surface_container_highest/0",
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


local function buildContextMenuOverlay(menu, bodyNodes, bodyContentH, canvasW, canvasH, gridOriginY, gridMetrics, wm, mm)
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

  local gm = gridMetrics or { cellW = wm.cellW, cellH = wm.cellH, gap = wm.cellGap, gridW = wm.cellW }
  local gridOriginX = math.max(0, math.floor((canvasW - gm.gridW) / 2))
  local slotX = gridOriginX + ((menu.col - 1) * (gm.cellW + gm.gap))
  local slotY = gridOriginY + ((menu.row - 1) * (gm.cellH + gm.gap))
  local tileW = math.min(gm.cellW, wm.cellW)
  local tileH = math.min(gm.cellH, wm.cellH)
  local tileX = slotX + math.floor((gm.cellW - tileW) / 2)
  local tileY = slotY + math.floor((gm.cellH - tileH) / 2)
  local rightX = tileX + tileW + 4
  local leftX = tileX - mm.width - 4
  local menuX
  if rightX + mm.width <= canvasW - mm.margin then
    menuX = rightX
  elseif leftX >= mm.margin then
    menuX = leftX
  else
    menuX = rightX
  end
  menuX = math.max(mm.margin, math.min(canvasW - mm.width - mm.margin, menuX))
  local menuY = math.max(mm.margin, math.min(canvasH - menuH - mm.margin, tileY))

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


local function buildFolderOverlay(folder, homeMetrics, canvasW, canvasH, showLabels, wm)
  local slotW = (homeMetrics and homeMetrics.cellW) or wm.cellW
  local slotH = (homeMetrics and homeMetrics.cellH) or wm.cellH
  local slotGap = (homeMetrics and homeMetrics.gap) or wm.cellGap
  local itemCount = #(folder.items or {})
  local desiredCols
  if itemCount <= 3 then
    desiredCols = math.max(1, itemCount)
  elseif itemCount == 4 then
    desiredCols = 2
  elseif itemCount <= 9 then
    desiredCols = 3
  else
    desiredCols = 4
  end

  local maxCardW = math.max(wm.cellW + (wm.folderCardPad * 2), canvasW - (wm.margin * 2))
  local maxGridW = math.max(wm.cellW, maxCardW - (wm.folderCardPad * 2))
  local maxFitCols = math.max(1, math.floor((maxGridW + slotGap) / (slotW + slotGap)))
  if maxFitCols < 2 and desiredCols >= 2 then
    maxFitCols = math.max(1, math.floor((maxGridW + slotGap) / (wm.cellW + slotGap)))
  end
  local folderCols = math.min(desiredCols, maxFitCols)
  local totalFolderRows = math.max(1, math.ceil(math.max(1, itemCount) / folderCols))

  local chromeH = (wm.folderCardPad * 2) + wm.folderHdrH + (wm.folderCardGap * 2) + 1
  local maxCardH = math.max(wm.cellH + chromeH, canvasH - (wm.margin * 2))
  local maxGridH = math.max(wm.cellH, maxCardH - chromeH)
  local maxFitRows = math.max(1, math.floor((maxGridH + slotGap) / (slotH + slotGap)))
  local visibleRows = math.min(totalFolderRows, math.min(3, maxFitRows))
  local scrollable = (totalFolderRows > visibleRows)

  local gridW = (folderCols * slotW) + ((folderCols - 1) * slotGap)
  local gridH = (visibleRows * slotH) + ((visibleRows - 1) * slotGap)
  local fittedGridW = math.min(gridW, maxGridW)
  local fittedGridH = math.min(gridH, maxGridH)
  local minCardW = math.min(maxCardW, (2 * wm.cellW) + wm.cellGap + (wm.folderCardPad * 2))
  local cardW = math.min(maxCardW, math.max(fittedGridW + (wm.folderCardPad * 2), minCardW))
  local cardH = math.min(maxCardH, chromeH + fittedGridH)

  local folderGrid, folderMetrics = tile.grid({
    width = fittedGridW,
    height = fittedGridH,
  }, {
    keyPrefix = "folder",
    cols = folderCols,
    rows = visibleRows,
    totalRows = totalFolderRows,
    gap = slotGap,
    padding = 0,
    minCell = 1,
    minIcon = wm.iconPx,
    maxIcon = wm.iconPx,
    scrollable = scrollable,
    showLabels = showLabels,
    renderCell = function(r, c, idx, m)
      local sub = folder.items[idx]
      return sub and buildTile(sub, m, r, c, wm, false) or nil
    end,
  })

  local headerRow = ui.row({
    key = "fhdr",
    width = cardW - (wm.folderCardPad * 2),
    height = wm.folderHdrH,
    gap = wm.cellGap,
    align = "center",
  }, {
    ui.spacer({ width = wm.folderCloseBtnPx, flexGrow = 0 }),
    ui.label({
      text = folder.name or "",
      fontSize = wm.folderTitlePx,
      fontWeight = "bold",
      maxLines = 1,
      align = "center",
      flexGrow = 1,
      color = "on_surface",
    }),
    ui.button({
      key = "fclose",
      glyph = "x",
      variant = "ghost",
      controlSize = "sm",
      width = wm.folderCloseBtnPx,
      height = wm.folderCloseBtnPx,
      onClick = closeFolder,
    }),
  })

  local folderCard = ui.column({
    key = "folder-card",
    width = cardW,
    height = cardH,
    padding = wm.folderCardPad,
    gap = wm.folderCardGap,
    radius = wm.folderCardRadius,
    fill = "surface_container",
    border = "outline_variant/0.6",
    borderWidth = 1,
    align = "center",
    onClick = function() end,
  }, {
    headerRow,
    ui.separator({ orientation = "horizontal", color = "outline_variant", opacity = 0.25 }),
    folderGrid,
  })

  local folderOverlay = ui.column({
    key = "folder-scrim",
    width = canvasW,
    height = canvasH,
    align = "center",
    justify = "center",
    onClick = closeFolder,
  }, { folderCard })

  local cardTopY = math.max(0, math.floor((canvasH - cardH) / 2))
  local gridOriginY = cardTopY + wm.folderCardPad + wm.folderHdrH + (wm.folderCardGap * 2) + 1
  return folderOverlay, folderMetrics, gridOriginY, cardW, cardH
end


function update()
  local scales = getGlobalScales()
  local wm = getWidgetMetrics(scales, layout.iconSize)
  local boxW, boxH = getWidgetBox()
  local isBoxed = (boxW ~= nil and boxH ~= nil)
  local numCols = layout.cols or 5
  local numRows = layout.rows or 4
  local showLabels = (layout.showLabels ~= false)
  local naturalViewport = {
    width = (numCols * wm.cellW) + ((numCols - 1) * wm.cellGap) + (wm.gridPad * 2),
    height = (numRows * wm.cellH) + ((numRows - 1) * wm.cellGap) + (wm.gridPad * 2),
  }
  local homeViewport = isBoxed and {
    width = boxW,
    height = boxH,
  } or naturalViewport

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

  local isFolderOpen = (openFolder ~= nil)
  local homeGrid, homeMetrics = tile.grid(homeViewport, {
    keyPrefix = "home",
    cols = numCols,
    rows = numRows,
    gap = wm.cellGap,
    padding = wm.gridPad,
    minCell = isBoxed and 1 or wm.cellW,
    minIcon = wm.iconPx,
    maxIcon = wm.iconPx,
    showLabels = showLabels,
    renderCell = function(r, c, _, m)
      local _, item = layoutMod.findAtCell(layout, r, c)
      return item and buildTile(item, m, r, c, wm, isFolderOpen) or nil
    end,
  })

  local baseW = isBoxed and boxW or naturalViewport.width
  local baseH = isBoxed and boxH or naturalViewport.height

  if not openFolder and not contextMenu then
    if isBoxed then
      desktopWidget.render(ui.column({
        key = "home-box",
        width = boxW,
        height = boxH,
        clip = true,
        align = "start",
        justify = "start",
      }, { homeGrid }))
      return
    end

    desktopWidget.render(ui.column({
      minWidth = naturalViewport.width,
      minHeight = naturalViewport.height,
    }, { homeGrid }))
    return
  end

  local canvasW = baseW
  local canvasH = baseH
  local mm, bodyNodes, bodyContentH

  if contextMenu then
    if isBoxed then
      mm = getMenuMetrics(scales, baseW - (wm.margin * 2), baseH - (wm.margin * 2))
    else
      mm = getMenuMetrics(scales, nil, nil)
    end
    bodyNodes, bodyContentH = computeMenuBody(contextMenu, mm)
    local neededMenuH = measureMenuHeight(bodyContentH, nil, mm)
    if not isBoxed then
      canvasW = math.max(baseW, mm.width + (mm.margin * 3))
      canvasH = math.max(baseH, neededMenuH + (mm.margin * 3))
    end
  end

  local baseLayer = ui.column({
    key = "home-base",
    width = canvasW,
    height = canvasH,
    minWidth = (not isBoxed) and baseW or nil,
    minHeight = (not isBoxed) and baseH or nil,
    clip = isBoxed and true or nil,
    opacity = openFolder and 0.25 or nil,
    align = "start",
    justify = "start",
  }, { homeGrid })

  local layers = { baseLayer }
  local activeMetrics = homeMetrics
  local activeGridOriginY = wm.gridPad

  if openFolder then
    local folderOverlay, folderMetrics, folderGridOriginY = buildFolderOverlay(openFolder, homeMetrics, canvasW, canvasH, showLabels, wm)
    table.insert(layers, folderOverlay)
    activeMetrics = folderMetrics
    activeGridOriginY = folderGridOriginY
  end

  if contextMenu then
    local overlayLayer = buildContextMenuOverlay(contextMenu, bodyNodes, bodyContentH, canvasW, canvasH, activeGridOriginY, activeMetrics, wm, mm)
    table.insert(layers, overlayLayer)
  end

  desktopWidget.render(ui.column({
    key = "home-root",
    width = canvasW,
    height = canvasH,
    clip = true,
    gap = -canvasH,
  }, layers))
end


function onConfigChanged()
  update()
end
