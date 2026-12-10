--!nonstrict

local M = {}

local OUTER_PAD = 24
local SECTION_GAP = 16
local TILE_GAP = 12
local GRID_PAD = 8
local CHROME_H = 184


local function buildTile(ctx, app, m, isSelected)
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
    onClick = function()
      ctx.onLaunch(app)
    end,
  }, {
    ui.column({
      width = m.cellW,
      height = m.cellH,
      padding = 6,
      gap = 6,
      align = "center",
      justify = "center",
      radius = 14,
      clip = true,
      fill = isSelected and "primary_container/0.75" or nil,
      border = isSelected and "primary/0.85" or nil,
      borderWidth = isSelected and 1 or 0,
    }, children),
  })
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
    body = ctx.tile.grid(viewport, {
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
      renderCell = function(_, _, idx, m)
        local matchIdx = startIdx + idx - 1
        local app = matches[matchIdx]
        if not app then
          return nil
        end
        return buildTile(ctx, app, m, matchIdx == ctx.selectedIdx)
      end,
    })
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
