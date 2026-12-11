--!nonstrict

local M = {}

local OUTER_PAD = 24
local SECTION_GAP = 16
local TILE_GAP = 12
local GRID_PAD = 8
local CHROME_H = 140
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


local function computeTilePill(ctx, m, sc)
  local fontPx = sc.sf(12)
  local labelReserve = m.showLabels and (fontPx + sc.s(12)) or 0
  local maxCellIcon = math.max(16, math.min(m.cellW - sc.s(12), m.cellH - sc.s(12) - labelReserve))
  local tileIconPx = ctx.tile.iconPx(ctx.layout.iconSize, sc.ui, maxCellIcon)
  local pillW, pillH, pad, tileGap = ctx.tile.tilePillSize(tileIconPx, fontPx, sc)
  local tileW = math.min(m.cellW, pillW)
  local tileH = math.min(m.cellH, pillH)
  return tileIconPx, fontPx, tileW, tileH, pad, tileGap
end


local function buildTile(ctx, app, m, isSelected, r, c, sc, matchIdx)
  local tileIconPx, fontPx, tileW, tileH, pad, tileGap = computeTilePill(ctx, m, sc)
  local isHighlighted = isSelected
  local pillFill = isHighlighted and "primary_container/0.75" or "primary_container/0"
  local children = ctx.tile.content(ctx.apps, app, m, {
    iconPx = tileIconPx,
    iconRadius = sc.sr(10),
    cellW = tileW,
    fontPx = fontPx,
    labelInset = sc.s(8),
    labelColor = isHighlighted and "on_primary_container" or "on_surface",
  })

  local function handleHover(state)
    if ctx.contextMenu ~= nil or not ctx.onTileHover then
      return
    end
    local isOver = (state == "true" or state == true)
    ctx.onTileHover(app.id, matchIdx, isOver)
  end

  local function handleClick()
    if ctx.contextMenu ~= nil then
      ctx.onCloseContextMenu()
      return
    end
    ctx.onLaunch(app)
  end

  local visualNode = ui.column({
    key = "dapp-visual-" .. app.id,
    width = tileW,
    height = tileH,
    padding = pad,
    gap = tileGap,
    align = "center",
    justify = "center",
    clip = true,
  }, children)

  local hitNode = ui.button({
    key = "dapp-hit-" .. app.id,
    width = tileW,
    height = tileH,
    variant = "ghost",
    opacity = 0.001,
    onHover = handleHover,
    onClick = handleClick,
    onRightClick = ctx.onContextMenu and function()
      ctx.onContextMenu(app, r, c)
    end or nil,
  })

  local tileNode = ui.column({
    key = "dapp-" .. app.id,
    width = tileW,
    height = tileH,
    gap = -tileH,
    radius = sc.sr(14),
    clip = true,
    fill = pillFill,
    border = isHighlighted and "primary/0.85" or "primary/0",
    borderWidth = isHighlighted and 1 or 0,
  }, { visualNode, hitNode })

  if m.cellW > tileW or m.cellH > tileH then
    return ui.column({
      key = "dapp-slot-" .. app.id,
      width = m.cellW,
      height = m.cellH,
      align = "center",
      justify = "center",
    }, { tileNode })
  end

  return tileNode
end


local function buildMenuItems(ctx, menu, mm)
  local app = menu.app
  local entry = menu.entry
  local entries = {
    {
      id = "open",
      glyph = "player-play",
      label = noctalia.tr("ui.menu_open"),
      onSelect = function()
        ctx.onLaunch(app, { workDir = entry and entry.workDir or nil })
      end,
    },
  }

  if entry and type(entry.actions) == "table" then
    for _, action in ipairs(entry.actions) do
      table.insert(entries, {
        id = "xdg-" .. action.id,
        glyph = "bolt",
        imagePath = action.icon and ctx.apps.resolveIcon(action.icon, mm.rowImgPx) or nil,
        label = action.name,
        onSelect = function()
          ctx.onLaunchAction(app, action, entry)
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
        ctx.onLaunch(app, {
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
    id = "pin",
    glyph = "pin",
    label = noctalia.tr("ui.menu_pin_to_desktop"),
    onSelect = function()
      ctx.onPinFromMenu(app)
    end,
  })

  return entries
end


local function buildMenuRow(ctx, spec, mm)
  local rowKey = "drawer-ctx-row-" .. spec.id
  local isHovered = (ctx.menuHoveredKey == rowKey)
  local iconNode
  if spec.imagePath then
    iconNode = ui.image({ path = spec.imagePath, width = mm.rowImgPx, height = mm.rowImgPx, radius = mm.imgRadius, fit = "contain" })
  else
    iconNode = ui.glyph({
      name = spec.glyph or "bolt",
      size = mm.rowGlyphPx,
      color = "on_surface_variant",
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
      color = "on_surface",
    }),
  })
end


local function buildContextMenuOverlay(ctx, menu, viewport, m, isInfinite, sc)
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
        key = "drawer-ctx-sep-" .. tostring(sepIdx),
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
      key = "drawer-ctx-scroll",
      height = listH,
      gap = mm.gap,
      align = "stretch",
    }, bodyNodes)
  else
    bodyNode = ui.column({
      key = "drawer-ctx-list",
      gap = mm.gap,
      align = "stretch",
    }, bodyNodes)
  end

  local menuCard = ui.column({
    key = "drawer-ctx-menu",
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
      key = "drawer-ctx-hdr",
      height = mm.hdrH,
      paddingH = mm.hdrPadH,
      gap = mm.hdrGap,
      align = "center",
    }, {
      ctx.tile.icon(ctx.apps, menu.app, mm.hdrIconPx, false, mm.imgRadius),
      ui.label({
        text = menu.app.name or "",
        fontSize = mm.fontPx,
        fontWeight = "bold",
        maxLines = 1,
        flexGrow = 1,
        color = "on_surface",
      }),
      ui.button({
        key = "drawer-ctx-close",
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

  local _, _, tileW, tileH = computeTilePill(ctx, m, sc)
  local gridOriginX = math.max(0, math.floor((viewport.width - m.gridW) / 2))
  local cellX = gridOriginX + ((menu.col - 1) * (m.cellW + m.gap))
  local tileX = cellX + math.floor((m.cellW - tileW) / 2)
  local rightX = tileX + tileW + sc.s(6)
  local leftX = tileX - mm.width - sc.s(6)
  local menuX
  if rightX + mm.width <= viewport.width - mm.margin then
    menuX = rightX
  elseif leftX >= mm.margin then
    menuX = leftX
  else
    menuX = rightX
  end
  menuX = math.max(mm.margin, math.min(viewport.width - mm.width - mm.margin, menuX))

  local rawY
  if isInfinite then
    rawY = math.floor((viewport.height - menuH) / 2)
  else
    rawY = sc.s(GRID_PAD) + ((menu.row - 1) * (m.cellH + m.gap)) + math.floor((m.cellH - tileH) / 2)
  end
  local menuY = math.max(mm.margin, math.min(viewport.height - menuH - mm.margin, rawY))

  local posChildren = {}
  if menuY > 0 then
    table.insert(posChildren, ui.spacer({ height = menuY, flexGrow = 0 }))
  end
  local rowChildren = {}
  if menuX > 0 then
    table.insert(rowChildren, ui.spacer({ width = menuX, flexGrow = 0 }))
  end
  table.insert(rowChildren, menuCard)
  table.insert(posChildren, ui.row({ key = "drawer-ctx-pos-row", gap = 0, align = "start" }, rowChildren))

  return ui.column({
    key = "drawer-ctx-scrim",
    width = viewport.width,
    height = viewport.height,
    gap = 0,
    align = "start",
    justify = "start",
    onClick = ctx.onCloseContextMenu,
  }, posChildren)
end


local function buildHeader(ctx, availW, sc)
  local hdrChildren = {
    ui.input({
      key = "drawer-search-" .. tostring(ctx.searchGen or 0),
      value = ctx.query,
      placeholder = noctalia.tr("ui.search_placeholder"),
      focus = true,
      flexGrow = 1,
      onChange = ctx.onQueryChange,
      onSubmit = ctx.onSubmitTop,
    }),
    ui.button({
      key = "btn-edit-home",
      text = noctalia.tr("ui.edit_home"),
      glyph = "layout-grid",
      variant = "secondary",
      controlSize = "md",
      onClick = ctx.onOpenEditor,
    }),
  }

  if ctx.showClose ~= false then
    table.insert(hdrChildren, ui.button({
      key = "btn-close",
      glyph = "x",
      variant = "ghost",
      controlSize = "md",
      onClick = ctx.onClose,
    }))
  end

  return ui.row({ key = "drawer-hdr-wrap", justify = "center" }, {
    ui.row({
      key = "drawer-hdr",
      width = math.min(sc.s(760), availW),
      gap = sc.s(10),
      align = "center",
    }, hdrChildren),
  })
end


local function buildPager(ctx, page, totalPages, sc)
  return ui.row({ key = "drawer-pager", gap = sc.s(12), align = "center", justify = "center" }, {
    ui.button({
      key = "page-prev",
      glyph = "chevron-left",
      variant = "ghost",
      controlSize = "sm",
      enabled = page > 1,
      onClick = function()
        ctx.onPageChange(math.max(1, page - 1))
      end,
    }),
    ui.label({
      text = tostring(page) .. " / " .. tostring(totalPages),
      fontSize = sc.sf(12),
      color = "on_surface_variant",
    }),
    ui.button({
      key = "page-next",
      glyph = "chevron-right",
      variant = "ghost",
      controlSize = "sm",
      enabled = page < totalPages,
      onClick = function()
        ctx.onPageChange(math.min(totalPages, page + 1))
      end,
    }),
  })
end


function M.render(ctx, outW, outH)
  local sc = ctx.tile.scales()
  local outerPad = sc.s(OUTER_PAD)
  local sectionGap = sc.s(SECTION_GAP)
  local tileGap = sc.s(TILE_GAP)
  local gridPad = sc.s(GRID_PAD)
  local chromeH = sc.s(CHROME_H)

  local numCols = ctx.layout.cols or 5
  local numRows = ctx.layout.rows or 4
  local showLabels = (ctx.layout.showLabels ~= false)
  local isInfinite = (ctx.pagedView == false)
  local pageSize = numCols * numRows

  local matches = ctx.apps.filter(ctx.catalog, ctx.query)
  local totalPages = math.max(1, math.ceil(#matches / pageSize))
  local page = math.min(ctx.page, totalPages)
  local startIdx = isInfinite and 1 or (((page - 1) * pageSize) + 1)
  local renderRows = isInfinite and math.max(1, math.ceil(#matches / numCols)) or numRows

  local viewport = {
    width = math.max(sc.s(360), outW - (outerPad * 2) - sc.s(48)),
    height = math.max(sc.s(260), (outH or 800) - chromeH),
  }

  local body
  local gridMetrics
  if ctx.loading then
    body = ui.column({
      key = "drawer-loading",
      flexGrow = 1,
      align = "center",
      justify = "center",
    }, {
      ui.label({ text = noctalia.tr("ui.loading_apps"), fontSize = sc.sf(14), color = "on_surface_variant" }),
    })
  else
    local selectedApp = matches[ctx.selectedIdx]
    body, gridMetrics = ctx.tile.grid(viewport, {
      keyPrefix = "drawer",
      cols = numCols,
      rows = numRows,
      totalRows = renderRows,
      gap = tileGap,
      padding = gridPad,
      minCell = sc.s(72),
      minIcon = sc.s(28),
      showLabels = showLabels,
      scrollable = isInfinite,
      revealKey = (isInfinite and selectedApp) and ("dapp-" .. selectedApp.id) or nil,
      flexGrow = 1,
      renderCell = function(r, c, idx, m)
        local matchIdx = startIdx + idx - 1
        local app = matches[matchIdx]
        if not app then
          return nil
        end
        return buildTile(ctx, app, m, matchIdx == ctx.selectedIdx, r, c, sc, matchIdx)
      end,
    })
  end

  if not ctx.loading and gridMetrics then
    local baseBody = ui.column({
      key = "drawer-body-base",
      width = viewport.width,
      height = viewport.height,
      align = "stretch",
    }, { body })
    local bodyLayers = { baseBody }
    if ctx.contextMenu then
      table.insert(bodyLayers, buildContextMenuOverlay(ctx, ctx.contextMenu, viewport, gridMetrics, isInfinite, sc))
    end
    body = ui.column({
      key = "drawer-body-wrap",
      flexGrow = 1,
      align = "center",
      justify = "center",
    }, {
      ui.column({
        key = "drawer-body-stack",
        width = viewport.width,
        height = viewport.height,
        clip = true,
        gap = -viewport.height,
      }, bodyLayers),
    })
  end

  local children = {
    buildHeader(ctx, viewport.width, sc),
    body,
  }
  if not isInfinite then
    table.insert(children, buildPager(ctx, page, totalPages, sc))
  end

  return ui.column({
    gap = sectionGap,
    padding = outerPad,
    flexGrow = 1,
    align = "stretch",
  }, children)
end


return M
