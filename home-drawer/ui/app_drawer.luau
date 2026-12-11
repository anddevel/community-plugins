--!nonstrict

local M = {}

local OUTER_PAD = 24
local SECTION_GAP = 16
local TILE_GAP = 12
local GRID_PAD = 8
local CHROME_H = 184
local MENU_W = 240
local MENU_ROW_H = 34
local MENU_GAP = 2
local MENU_PAD = 8
local MENU_HDR_H = 34
local MENU_SEP_H = 9
local MENU_MAX_H = 320


local function getCornerRadiusScale()
  if type(noctalia.getSetting) ~= "function" then
    return 1.0
  end
  local ok, raw = pcall(noctalia.getSetting, "shell.corner_radius_scale")
  local n = ok and tonumber(raw) or nil
  if not n then
    return 1.0
  end
  return math.max(0.0, math.min(3.0, n))
end


local function buildTile(ctx, app, m, isSelected, r, c)
  local children = ctx.tile.content(ctx.apps, app, m, {
    labelInset = 12,
    labelColor = isSelected and "on_primary_container" or "on_surface",
  })

  return ui.dragSource({
    key = "dapp-" .. app.id,
    dragType = "drawer_app",
    payload = "drawer_app|" .. app.id,
    grabCursor = false,
    width = m.cellW,
    height = m.cellH,
    align = "stretch",
    justify = "center",
  }, {
    ui.column({
      width = m.cellW,
      height = m.cellH,
      gap = -m.cellH,
      radius = 14,
      clip = true,
      fill = isSelected and "primary_container/0.75" or nil,
      border = isSelected and "primary/0.85" or nil,
      borderWidth = isSelected and 1 or 0,
    }, {
      ui.column({
        key = "dapp-visual-" .. app.id,
        width = m.cellW,
        height = m.cellH,
        padding = 6,
        gap = 6,
        align = "center",
        justify = "center",
        clip = true,
      }, children),
      ui.button({
        key = "dapp-hit-" .. app.id,
        width = m.cellW,
        height = m.cellH,
        variant = "ghost",
        opacity = 0.001,
        onClick = function()
          if ctx.contextMenu ~= nil then
            ctx.onCloseContextMenu()
            return
          end
          ctx.onLaunch(app)
        end,
        onRightClick = ctx.onContextMenu and function()
          ctx.onContextMenu(app, r, c)
        end or nil,
      }),
    }),
  })
end


local function buildMenuItems(ctx, menu)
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
        imagePath = action.icon and ctx.apps.resolveIcon(action.icon, 16) or nil,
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


local function buildMenuRow(ctx, spec, rowRadius, imgRadius)
  local rowKey = "drawer-ctx-row-" .. spec.id
  local isHovered = (ctx.menuHoveredKey == rowKey)
  local iconNode
  if spec.imagePath then
    iconNode = ui.image({ path = spec.imagePath, width = 18, height = 18, radius = imgRadius, fit = "contain" })
  else
    iconNode = ui.glyph({
      name = spec.glyph or "bolt",
      size = 16,
      color = "on_surface_variant",
    })
  end

  return ui.row({
    key = rowKey,
    height = MENU_ROW_H,
    paddingH = 8,
    gap = 8,
    align = "center",
    radius = rowRadius,
    fill = isHovered and "surface_container_highest/0.65" or nil,
    onHover = function(state)
      local isOver = (state == "true" or state == true)
      ctx.onMenuHover(isOver and rowKey or nil)
    end,
    onClick = spec.onSelect,
  }, {
    iconNode,
    ui.label({
      text = spec.label,
      fontSize = 13,
      maxLines = 1,
      flexGrow = 1,
      color = "on_surface",
    }),
  })
end


local function buildContextMenuOverlay(ctx, menu, viewport, m, isInfinite)
  local radiusScale = getCornerRadiusScale()
  local cardRadius = math.max(0, math.floor((12 * radiusScale) + 0.5))
  local rowRadius = math.max(0, math.floor((8 * radiusScale) + 0.5))
  local imgRadius = math.max(0, math.floor((4 * radiusScale) + 0.5))

  local entries = buildMenuItems(ctx, menu)
  local bodyNodes = {}
  local bodyContentH = 0
  local sepIdx = 0

  for i, spec in ipairs(entries) do
    if i > 1 then
      bodyContentH = bodyContentH + MENU_GAP
    end
    if spec.kind == "separator" then
      sepIdx = sepIdx + 1
      table.insert(bodyNodes, ui.column({
        key = "drawer-ctx-sep-" .. tostring(sepIdx),
        height = MENU_SEP_H,
        justify = "center",
      }, {
        ui.separator({ orientation = "horizontal", color = "outline_variant", opacity = 0.3 }),
      }))
      bodyContentH = bodyContentH + MENU_SEP_H
    else
      table.insert(bodyNodes, buildMenuRow(ctx, spec, rowRadius, imgRadius))
      bodyContentH = bodyContentH + MENU_ROW_H
    end
  end

  local chromeH = (MENU_PAD * 2) + MENU_HDR_H + 8 + 1
  local maxCardH = math.min(MENU_MAX_H, viewport.height - 16)
  local maxListH = math.max(MENU_ROW_H, maxCardH - chromeH)
  local needsScroll = (bodyContentH > maxListH)
  local listH = needsScroll and maxListH or bodyContentH
  local menuH = chromeH + listH

  local bodyNode
  if needsScroll then
    bodyNode = ui.scroll({
      key = "drawer-ctx-scroll",
      height = listH,
      gap = MENU_GAP,
      align = "stretch",
    }, bodyNodes)
  else
    bodyNode = ui.column({
      key = "drawer-ctx-list",
      gap = MENU_GAP,
      align = "stretch",
    }, bodyNodes)
  end

  local menuCard = ui.column({
    key = "drawer-ctx-menu",
    width = MENU_W,
    padding = MENU_PAD,
    gap = 4,
    radius = cardRadius,
    fill = "surface_container",
    border = "outline_variant/0.6",
    borderWidth = 1,
    onClick = function() end,
  }, {
    ui.row({
      key = "drawer-ctx-hdr",
      height = MENU_HDR_H,
      paddingH = 4,
      gap = 6,
      align = "center",
    }, {
      ctx.tile.icon(ctx.apps, menu.app, 20, false),
      ui.label({
        text = menu.app.name or "",
        fontSize = 13,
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
        width = 26,
        height = 26,
        onClick = ctx.onCloseContextMenu,
      }),
    }),
    ui.separator({ orientation = "horizontal", color = "outline_variant", opacity = 0.25 }),
    bodyNode,
  })

  local gridOriginX = math.max(0, math.floor((viewport.width - m.gridW) / 2))
  local cellX = gridOriginX + ((menu.col - 1) * (m.cellW + m.gap))
  local rightX = cellX + m.cellW + 6
  local leftX = cellX - MENU_W - 6
  local menuX
  if rightX + MENU_W <= viewport.width - 8 then
    menuX = rightX
  elseif leftX >= 8 then
    menuX = leftX
  else
    menuX = rightX
  end
  menuX = math.max(8, math.min(viewport.width - MENU_W - 8, menuX))

  local rawY
  if isInfinite then
    rawY = math.floor((viewport.height - menuH) / 2)
  else
    rawY = GRID_PAD + ((menu.row - 1) * (m.cellH + m.gap))
  end
  local menuY = math.max(8, math.min(viewport.height - menuH - 8, rawY))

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


local function buildPinDropZone(availW)
  return ui.row({ key = "drawer-drop-wrap", justify = "center" }, {
    ui.dropZone({
      key = "drawer-pin-zone",
      accepts = { "drawer_app" },
      value = "edit_pin",
      onDrop = "onDrawerDrop",
      width = math.min(760, availW),
      height = 28,
      expandOnDrag = true,
      hitSlop = 32,
      radius = 10,
      fill = "surface_container/0.45",
      border = "outline_variant/0.35",
      borderWidth = 1,
      align = "center",
      justify = "center",
    }, {
      ui.row({ gap = 6, align = "center" }, {
        ui.glyph({ name = "pin", size = 13, color = "on_surface_variant" }),
        ui.label({ text = noctalia.tr("ui.pin_drop_hint"), fontSize = 11, color = "on_surface_variant" }),
      }),
    }),
  })
end


local function buildHeader(ctx, availW)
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
      width = math.min(760, availW),
      gap = 10,
      align = "center",
    }, hdrChildren),
  })
end


local function buildPager(ctx, page, totalPages)
  return ui.row({ key = "drawer-pager", gap = 12, align = "center", justify = "center" }, {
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
      fontSize = 12,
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
    width = math.max(360, outW - (OUTER_PAD * 2) - 48),
    height = math.max(260, (outH or 800) - CHROME_H),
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
      ui.label({ text = noctalia.tr("ui.loading_apps"), fontSize = 14, color = "on_surface_variant" }),
    })
  else
    local selectedApp = matches[ctx.selectedIdx]
    body, gridMetrics = ctx.tile.grid(viewport, {
      keyPrefix = "drawer",
      cols = numCols,
      rows = numRows,
      totalRows = renderRows,
      gap = TILE_GAP,
      padding = GRID_PAD,
      minCell = 72,
      minIcon = 28,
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
        return buildTile(ctx, app, m, matchIdx == ctx.selectedIdx, r, c)
      end,
    })
  end

  if ctx.contextMenu and not ctx.loading and gridMetrics then
    local baseBody = ui.column({
      key = "drawer-body-base",
      width = viewport.width,
      height = viewport.height,
      align = "stretch",
    }, { body })
    local overlayLayer = buildContextMenuOverlay(ctx, ctx.contextMenu, viewport, gridMetrics, isInfinite)
    body = ui.column({
      key = "drawer-body-wrap",
      flexGrow = 1,
      align = "center",
      justify = "start",
      clip = true,
      gap = -viewport.height,
    }, { baseBody, overlayLayer })
  end

  local children = {
    buildHeader(ctx, viewport.width),
    buildPinDropZone(viewport.width),
    body,
  }
  if not isInfinite then
    table.insert(children, buildPager(ctx, page, totalPages))
  end

  return ui.column({
    gap = SECTION_GAP,
    padding = OUTER_PAD,
    flexGrow = 1,
    align = "stretch",
  }, children)
end


return M
