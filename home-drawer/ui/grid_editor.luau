--!nonstrict

local M = {}
local OUTER_PAD = 24
local BODY_GAP = 24
local CATALOG_W = 280
local GAP = 12
local MENU_W = 240
local MENU_ROW_H = 34
local MENU_GAP = 2
local MENU_PAD = 8
local MENU_HDR_H = 34
local MENU_SEP_H = 9
local MENU_MAX_H = 320


local function getMenuMetrics(sc, maxW, maxH)
  local fontPx = sc.sf(13)
  local widthScale = math.max(sc.ui, sc.ui * sc.font)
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
    rowH = math.max(sc.s(MENU_ROW_H), fontPx + sc.s(16)),
    hdrH = math.max(sc.s(MENU_HDR_H), fontPx + sc.s(16)),
    gap = sc.s(MENU_GAP),
    cardGap = sc.s(4),
    pad = sc.s(MENU_PAD),
    rowPadH = sc.s(8),
    rowGap = sc.s(8),
    hdrPadH = sc.s(4),
    hdrGap = sc.s(6),
    sepH = sc.s(MENU_SEP_H),
    maxH = menuMaxH,
    margin = sc.s(8),
    fontPx = fontPx,
    hdrIconPx = sc.s(20),
    rowImgPx = sc.s(18),
    rowGlyphPx = sc.s(16),
    closeBtnPx = sc.s(26),
    cardRadius = sc.sr(12),
    rowRadius = sc.sr(8),
    imgRadius = sc.sr(4),
  }
end


local function buildTile(ctx, item, m, r, c, sc)
  local isFolder = (item.kind == "folder")
  local isEditing = isFolder and (item.id == ctx.editingFolderId)
  local inset = sc.s(6)
  local tileW = m.cellW - inset
  local tileH = m.cellH - inset
  local pad = sc.s(4)
  local tileGap = sc.s(4)
  local fontPx = sc.sf(11)
  local labelReserve = m.showLabels and (fontPx + sc.s(10)) or 0
  local maxCellIcon = math.max(16, math.min(tileW - (pad * 2), tileH - (pad * 2) - labelReserve))
  local tileIconPx = ctx.tile.iconPx(ctx.layout.iconSize, sc.ui, maxCellIcon)
  local children = ctx.tile.content(ctx.apps, item, m, {
    cellW = tileW,
    iconPx = tileIconPx,
    iconRadius = sc.sr(10),
    fontPx = fontPx,
  })

  local function handleOpenMenu()
    if ctx.editorContextMenu then
      if ctx.editorContextMenu.item and ctx.editorContextMenu.item.id == item.id then
        ctx.onCloseContextMenu()
        return
      end
    end
    if ctx.onEditorContextMenu then
      ctx.onEditorContextMenu(item, r, c)
    end
  end

  local tileCard = ui.column({
    key = "edit-tile-" .. item.id,
    width = tileW,
    height = tileH,
    padding = pad,
    gap = tileGap,
    align = "center",
    justify = "center",
    radius = sc.sr(12),
    clip = true,
    fill = isFolder and "secondary_container/0.75" or "surface_container_high/0.85",
    border = isEditing and "primary" or "primary/0",
    borderWidth = isEditing and 1 or 0,
  }, children)

  return ui.dragSource({
    key = "drag-" .. item.id,
    dragType = "tile",
    payload = "tile|" .. item.id,
    grabCursor = false,
    width = tileW,
    height = tileH,
    align = "stretch",
    justify = "center",
    onClick = handleOpenMenu,
    onRightClick = handleOpenMenu,
  }, { tileCard })
end


local function buildCell(ctx, r, c, m, sc)
  local _, item = ctx.layoutMod.findAtCell(ctx.layout, r, c)
  local content = {}

  if item then
    table.insert(content, buildTile(ctx, item, m, r, c, sc))
  end

  return ui.dropZone({
    key = "cell-" .. tostring(r) .. "-" .. tostring(c),
    accepts = { "tile", "catalog" },
    value = tostring(r) .. ":" .. tostring(c),
    onDrop = "onGridDrop",
    width = m.cellW,
    height = m.cellH,
    radius = sc.sr(12),
    fill = "surface_container/0.5",
    border = "outline_variant/0.35",
    borderWidth = 1,
    align = "center",
    justify = "center",
  }, content)
end


local function buildGrid(ctx, outW, outH, showLabels, sc)
  local outerPad = sc.s(OUTER_PAD)
  local bodyGap = sc.s(BODY_GAP)
  local catalogW = sc.s(CATALOG_W)
  local gap = sc.s(GAP)
  local numCols = ctx.layout.cols or 5
  local numRows = ctx.layout.rows or 4
  local viewport = {
    width = math.max(sc.s(320), outW - (outerPad * 2) - bodyGap - catalogW - sc.s(24)),
    height = math.max(sc.s(240), (outH or 800) - (outerPad * 2) - sc.s(96)),
  }

  local grid, gridMetrics = ctx.tile.grid(viewport, {
    keyPrefix = "edit",
    cols = numCols,
    rows = numRows,
    gap = gap,
    minCell = sc.s(52),
    minIcon = sc.s(24),
    showLabels = showLabels,
    flexGrow = 1,
    justify = "center",
    renderCell = function(r, c, _, m)
      return buildCell(ctx, r, c, m, sc)
    end,
  })

  return grid, gridMetrics, viewport
end


local function buildMenuItems(ctx, menu, mm)
  local item = menu.item
  local entry = menu.entry
  local entries = {}

  if item.kind == "folder" then
    table.insert(entries, {
      id = "rename-folder",
      glyph = "edit",
      label = noctalia.tr("ui.menu_rename_folder"),
      onSelect = function()
        ctx.onSelectFolder(item.id)
      end,
    })
    table.insert(entries, { kind = "separator" })
    table.insert(entries, {
      id = "remove-folder",
      glyph = "trash",
      destructive = true,
      label = noctalia.tr("ui.menu_remove_folder"),
      onSelect = function()
        ctx.onRemoveItem(item.id)
      end,
    })
    return entries
  end

  table.insert(entries, {
    id = "open",
    glyph = "player-play",
    label = noctalia.tr("ui.menu_open"),
    onSelect = function()
      ctx.onLaunch(item, { workDir = entry and entry.workDir or nil })
    end,
  })

  if entry and type(entry.actions) == "table" then
    for _, action in ipairs(entry.actions) do
      table.insert(entries, {
        id = "xdg-" .. action.id,
        glyph = "bolt",
        imagePath = action.icon and ctx.apps.resolveIcon(action.icon, mm.rowImgPx) or nil,
        label = action.name,
        onSelect = function()
          ctx.onLaunchAction(item, action, entry)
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
        ctx.onLaunch(item, {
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
        ctx.onOpenWorkDir(entry.workDir)
      end,
    })
  end

  table.insert(entries, { kind = "separator" })
  table.insert(entries, {
    id = "unpin",
    glyph = "pin-off",
    destructive = true,
    label = noctalia.tr("ui.menu_unpin"),
    onSelect = function()
      ctx.onRemoveItem(item.id)
    end,
  })

  return entries
end


local function buildMenuRow(ctx, spec, mm)
  local rowKey = "edit-ctx-row-" .. spec.id
  local isHovered = (ctx.menuHoveredKey == rowKey)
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
      ctx.onMenuHover(isOver and rowKey or nil)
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


local function buildContextMenuOverlay(ctx, menu, viewport, m, sc)
  local mm = getMenuMetrics(sc, viewport.width - (sc.s(8) * 2), viewport.height - (sc.s(8) * 2))

  local entries = buildMenuItems(ctx, menu, mm)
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
        key = "edit-ctx-sep-" .. tostring(sepIdx),
        height = mm.sepH,
        justify = "center",
      }, {
        ui.separator({ orientation = "horizontal", color = "outline_variant", opacity = 0.3 }),
      }))
      bodyContentH = bodyContentH + mm.sepH
    else
      table.insert(bodyNodes, buildMenuRow(ctx, spec, mm))
      bodyContentH = bodyContentH + mm.rowH
    end
  end

  local chromeH = (mm.pad * 2) + mm.hdrH + (mm.cardGap * 2) + 1
  local maxCardH = mm.maxH
  local maxListH = math.max(mm.rowH, maxCardH - chromeH)
  local needsScroll = (bodyContentH > maxListH)
  local listH = needsScroll and maxListH or bodyContentH
  local menuH = chromeH + listH

  local bodyNode
  if needsScroll then
    bodyNode = ui.scroll({
      key = "edit-ctx-scroll",
      height = listH,
      gap = mm.gap,
      align = "stretch",
    }, bodyNodes)
  else
    bodyNode = ui.column({
      key = "edit-ctx-list",
      gap = mm.gap,
      align = "stretch",
    }, bodyNodes)
  end

  local menuCard = ui.column({
    key = "edit-ctx-menu",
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
      key = "edit-ctx-hdr",
      height = mm.hdrH,
      paddingH = mm.hdrPadH,
      gap = mm.hdrGap,
      align = "center",
    }, {
      ctx.tile.icon(ctx.apps, menu.item, mm.hdrIconPx, false, mm.imgRadius),
      ui.label({
        text = menu.item.name or "",
        fontSize = mm.fontPx,
        fontWeight = "bold",
        maxLines = 1,
        flexGrow = 1,
        color = "on_surface",
      }),
      ui.button({
        key = "edit-ctx-close",
        glyph = "x",
        variant = "ghost",
        controlSize = "sm",
        width = mm.closeBtnPx,
        height = mm.closeBtnPx,
        onClick = ctx.onCloseContextMenu,
      }),
    }),
    ui.separator({ orientation = "horizontal", color = "outline_variant", opacity = 0.25 }),
    bodyNode,
  })

  local gm = m or { cellW = sc.s(72), cellH = sc.s(72), gap = sc.s(GAP), gridW = sc.s(72), gridH = sc.s(72) }
  local gridOriginX = math.max(0, math.floor((viewport.width - gm.gridW) / 2))
  local gridOriginY = math.max(0, math.floor((viewport.height - gm.gridH) / 2))
  local cellX = gridOriginX + ((menu.col - 1) * (gm.cellW + gm.gap))
  local cellY = gridOriginY + ((menu.row - 1) * (gm.cellH + gm.gap))
  local rightX = cellX + gm.cellW + sc.s(6)
  local leftX = cellX - mm.width - sc.s(6)
  local menuX
  if rightX + mm.width <= viewport.width - mm.margin then
    menuX = rightX
  elseif leftX >= mm.margin then
    menuX = leftX
  else
    menuX = rightX
  end
  menuX = math.max(mm.margin, math.min(viewport.width - mm.width - mm.margin, menuX))
  local menuY = math.max(mm.margin, math.min(viewport.height - menuH - mm.margin, cellY))

  local posChildren = {}
  if menuY > 0 then
    table.insert(posChildren, ui.spacer({ height = menuY, flexGrow = 0 }))
  end
  local rowChildren = {}
  if menuX > 0 then
    table.insert(rowChildren, ui.spacer({ width = menuX, flexGrow = 0 }))
  end
  table.insert(rowChildren, menuCard)
  table.insert(posChildren, ui.row({ key = "edit-ctx-pos-row", gap = 0, align = "start" }, rowChildren))

  return ui.column({
    key = "edit-ctx-scrim",
    width = viewport.width,
    height = viewport.height,
    gap = 0,
    align = "start",
    justify = "start",
    onClick = ctx.onCloseContextMenu,
  }, posChildren)
end


local function buildCatalog(ctx, sc)
  local appRows = {}
  local iconPx = sc.s(22)
  local iconRadius = sc.sr(6)
  local fontPx = sc.sf(12)
  local rowRadius = sc.sr(8)
  local rowGap = sc.s(8)
  local rowPad = sc.s(6)

  for _, app in ipairs(ctx.apps.filter(ctx.catalog, ctx.query)) do
    if #appRows >= 40 then
      break
    end

    table.insert(appRows, ui.dragSource({
      key = "cat-" .. app.id,
      dragType = "catalog",
      payload = "catalog|" .. app.id,
    }, {
      ui.row({
        gap = rowGap,
        padding = rowPad,
        radius = rowRadius,
        align = "center",
        fill = "surface_container_high/0.6",
      }, {
        ctx.tile.icon(ctx.apps, app, iconPx, false, iconRadius),
        ui.label({ text = app.name, fontSize = fontPx, flexGrow = 1, maxLines = 1, color = "on_surface" }),
      }),
    }))
  end

  return ui.column({ key = "catalog-col", width = sc.s(CATALOG_W), gap = sc.s(8) }, {
    ui.input({
      key = "edit-search-" .. tostring(ctx.searchGen or 0),
      value = ctx.query,
      placeholder = noctalia.tr("ui.search_drag_placeholder"),
      onChange = ctx.onQueryChange,
    }),
    ui.scroll({ key = "catalog-scroll", flexGrow = 1, gap = sc.s(4) }, appRows),
  })
end


local function buildTrashZone(sc)
  return ui.dropZone({
    key = "trash-zone",
    accepts = { "tile" },
    value = "trash",
    onDrop = "onTrashDrop",
    padding = sc.s(6),
    radius = sc.sr(10),
    fill = "error_container/0.55",
    border = "error/0.6",
    borderWidth = 1,
    align = "center",
    justify = "center",
  }, {
    ui.row({ gap = sc.s(4), align = "center" }, {
      ui.glyph({ name = "trash", size = sc.s(14), color = "on_error_container" }),
      ui.label({ text = noctalia.tr("ui.remove"), fontSize = sc.sf(11), color = "on_error_container" }),
    }),
  })
end


local function buildFolderRenameBar(ctx, sc)
  return ui.row({
    key = "folder-rename-bar",
    gap = sc.s(8),
    padding = sc.s(8),
    radius = sc.sr(10),
    align = "center",
    fill = "surface_container_high/0.75",
    border = "outline_variant/0.4",
    borderWidth = 1,
  }, {
    ui.glyph({ name = "folder", size = sc.s(16), color = "secondary" }),
    ui.label({ text = noctalia.tr("ui.rename_folder"), fontSize = sc.sf(12), color = "on_surface_variant" }),
    ui.input({
      key = "folder-rename-" .. tostring(ctx.editingFolderId),
      value = ctx.folderNameDraft,
      placeholder = noctalia.tr("ui.folder_name_placeholder"),
      focus = true,
      flexGrow = 1,
      onChange = ctx.onFolderNameChange,
      onSubmit = ctx.onFolderNameCommit,
    }),
    ui.button({
      key = "folder-rename-save",
      text = noctalia.tr("ui.save"),
      variant = "primary",
      controlSize = "sm",
      onClick = ctx.onFolderNameCommit,
    }),
    ui.button({
      key = "folder-rename-cancel",
      text = noctalia.tr("ui.cancel"),
      variant = "ghost",
      controlSize = "sm",
      onClick = ctx.onFolderNameCancel,
    }),
  })
end


local function buildHeader(ctx, showLabels, sc)
  local children = {
    ui.button({
      key = "btn-back-drawer",
      text = noctalia.tr("ui.app_drawer"),
      glyph = "arrow-left",
      variant = "secondary",
      controlSize = "sm",
      onClick = ctx.onBackToDrawer,
    }),
    ui.label({ text = noctalia.tr("ui.edit_home_title"), fontSize = sc.sf(15), fontWeight = "bold", flexGrow = 1 }),
    ctx.tile.stepper("cols", noctalia.tr("ui.cols"), ctx.layout.cols or 5,
      function() ctx.onAdjustGrid(-1, 0) end,
      function() ctx.onAdjustGrid(1, 0) end, sc),
    ctx.tile.stepper("rows", noctalia.tr("ui.rows"), ctx.layout.rows or 4,
      function() ctx.onAdjustGrid(0, -1) end,
      function() ctx.onAdjustGrid(0, 1) end, sc),
    ctx.tile.stepper("icon-size", noctalia.tr("ui.icon_size"), ctx.layout.iconSize or 48,
      function() ctx.onAdjustIconSize(-8) end,
      function() ctx.onAdjustIconSize(8) end, sc),
    ui.row({ key = "labels-ctrl", gap = sc.s(6), align = "center" }, {
      ui.label({ text = noctalia.tr("ui.labels"), fontSize = sc.sf(12) }),
      ui.toggle({
        key = "labels-toggle",
        checked = showLabels,
        onChange = ctx.onToggleLabels,
      }),
    }),
    ui.row({ key = "pages-ctrl", gap = sc.s(6), align = "center" }, {
      ui.label({ text = noctalia.tr("ui.pages"), fontSize = sc.sf(12) }),
      ui.toggle({
        key = "pages-toggle",
        checked = ctx.pagedView ~= false,
        onChange = ctx.onTogglePagedView,
      }),
    }),
    buildTrashZone(sc),
  }

  if ctx.showClose ~= false then
    table.insert(children, ui.button({
      key = "edit-close",
      glyph = "x",
      variant = "ghost",
      controlSize = "sm",
      onClick = ctx.onClose,
    }))
  end

  return ui.row({ key = "edit-hdr", align = "center", justify = "space_between", gap = sc.s(10) }, children)
end


function M.render(ctx, outW, outH)
  local sc = ctx.tile.scales()
  local showLabels = (ctx.layout.showLabels ~= false)
  local children = {
    buildHeader(ctx, showLabels, sc),
  }

  if ctx.editingFolderId then
    table.insert(children, buildFolderRenameBar(ctx, sc))
  end

  local gridNode, gridMetrics, gridViewport = buildGrid(ctx, outW, outH, showLabels, sc)
  local baseGrid = ui.column({
    key = "edit-grid-base",
    width = gridViewport.width,
    height = gridViewport.height,
    align = "stretch",
    justify = "center",
  }, { gridNode })
  local gridLayers = { baseGrid }
  if ctx.editorContextMenu and gridMetrics then
    table.insert(gridLayers, buildContextMenuOverlay(ctx, ctx.editorContextMenu, gridViewport, gridMetrics, sc))
  end
  local wrappedGrid = ui.column({
    key = "edit-grid-wrap",
    flexGrow = 1,
    align = "center",
    justify = "center",
  }, {
    ui.column({
      key = "edit-grid-stack",
      width = gridViewport.width,
      height = gridViewport.height,
      clip = true,
      gap = -gridViewport.height,
    }, gridLayers),
  })

  table.insert(children, ui.row({ key = "edit-body", gap = sc.s(BODY_GAP), flexGrow = 1 }, {
    wrappedGrid,
    buildCatalog(ctx, sc),
  }))

  return ui.column({ gap = sc.s(14), padding = sc.s(OUTER_PAD), flexGrow = 1 }, children)
end


return M
