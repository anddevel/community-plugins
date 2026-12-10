--!nonstrict

local M = {}
local OUTER_PAD = 24
local BODY_GAP = 24
local CATALOG_W = 280
local GAP = 12


local function buildTile(ctx, item, m)
  local isFolder = (item.kind == "folder")
  local isEditing = isFolder and (item.id == ctx.editingFolderId)
  local children = ctx.tile.content(ctx.apps, item, m, {
    cellW = m.cellW - 6,
  })

  return ui.dragSource({
    key = "drag-" .. item.id,
    dragType = "tile",
    payload = "tile|" .. item.id,
    width = m.cellW - 6,
    height = m.cellH - 6,
    onClick = isFolder and function()
      ctx.onSelectFolder(item.id)
    end or nil,
  }, {
    ui.column({
      width = m.cellW - 6,
      height = m.cellH - 6,
      padding = 4,
      gap = 4,
      align = "center",
      justify = "center",
      radius = 12,
      clip = true,
      fill = isFolder and "secondary_container/0.75" or "surface_container_high/0.85",
      border = isEditing and "primary" or nil,
      borderWidth = isEditing and 1 or 0,
    }, children),
  })
end


local function buildCell(ctx, r, c, m)
  local _, item = ctx.layoutMod.findAtCell(ctx.layout, r, c)
  local content = {}

  if item then
    table.insert(content, buildTile(ctx, item, m))
  end

  return ui.dropZone({
    key = "cell-" .. tostring(r) .. "-" .. tostring(c),
    accepts = { "tile", "catalog" },
    value = tostring(r) .. ":" .. tostring(c),
    onDrop = "onGridDrop",
    width = m.cellW,
    height = m.cellH,
    radius = 12,
    fill = "surface_container/0.5",
    border = "outline_variant/0.35",
    borderWidth = 1,
    align = "center",
    justify = "center",
  }, content)
end


local function buildGrid(ctx, outW, outH, showLabels)
  local numCols = ctx.layout.cols or 5
  local numRows = ctx.layout.rows or 4
  local viewport = {
    width = math.max(320, outW - (OUTER_PAD * 2) - BODY_GAP - CATALOG_W - 24),
    height = math.max(240, (outH or 800) - (OUTER_PAD * 2) - 96),
  }

  local grid = ctx.tile.grid(viewport, {
    keyPrefix = "edit",
    cols = numCols,
    rows = numRows,
    gap = GAP,
    minCell = 52,
    minIcon = 24,
    showLabels = showLabels,
    flexGrow = 1,
    justify = "center",
    renderCell = function(r, c, _, m)
      return buildCell(ctx, r, c, m)
    end,
  })

  return grid
end


local function buildCatalog(ctx)
  local appRows = {}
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
        gap = 8,
        padding = 6,
        radius = 8,
        align = "center",
        fill = "surface_container_high/0.6",
      }, {
        ctx.tile.icon(ctx.apps, app, 22, false),
        ui.label({ text = app.name, fontSize = 12, flexGrow = 1, maxLines = 1, color = "on_surface" }),
      }),
    }))
  end

  return ui.column({ key = "catalog-col", width = CATALOG_W, gap = 8 }, {
    ui.input({
      key = "edit-search-" .. tostring(ctx.searchGen or 0),
      value = ctx.query,
      placeholder = noctalia.tr("ui.search_drag_placeholder"),
      onChange = ctx.onQueryChange,
    }),
    ui.scroll({ key = "catalog-scroll", flexGrow = 1, gap = 4 }, appRows),
  })
end


local function buildTrashZone()
  return ui.dropZone({
    key = "trash-zone",
    accepts = { "tile" },
    value = "trash",
    onDrop = "onTrashDrop",
    padding = 6,
    radius = 10,
    fill = "error_container/0.55",
    border = "error/0.6",
    borderWidth = 1,
    align = "center",
    justify = "center",
  }, {
    ui.row({ gap = 4, align = "center" }, {
      ui.glyph({ name = "trash", size = 14, color = "on_error_container" }),
      ui.label({ text = noctalia.tr("ui.remove"), fontSize = 11, color = "on_error_container" }),
    }),
  })
end


local function buildFolderRenameBar(ctx)
  return ui.row({
    key = "folder-rename-bar",
    gap = 8,
    padding = 8,
    radius = 10,
    align = "center",
    fill = "surface_container_high/0.75",
    border = "outline_variant/0.4",
    borderWidth = 1,
  }, {
    ui.glyph({ name = "folder", size = 16, color = "secondary" }),
    ui.label({ text = noctalia.tr("ui.rename_folder"), fontSize = 12, color = "on_surface_variant" }),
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


local function buildHeader(ctx, showLabels)
  local children = {
    ui.button({
      key = "btn-back-drawer",
      text = noctalia.tr("ui.app_drawer"),
      glyph = "arrow-left",
      variant = "secondary",
      controlSize = "sm",
      onClick = ctx.onBackToDrawer,
    }),
    ui.label({ text = noctalia.tr("ui.edit_home_title"), fontSize = 15, fontWeight = "bold", flexGrow = 1 }),
    ctx.tile.stepper("cols", noctalia.tr("ui.cols"), ctx.layout.cols or 5,
      function() ctx.onAdjustGrid(-1, 0) end,
      function() ctx.onAdjustGrid(1, 0) end),
    ctx.tile.stepper("rows", noctalia.tr("ui.rows"), ctx.layout.rows or 4,
      function() ctx.onAdjustGrid(0, -1) end,
      function() ctx.onAdjustGrid(0, 1) end),
    ui.row({ key = "labels-ctrl", gap = 6, align = "center" }, {
      ui.label({ text = noctalia.tr("ui.labels"), fontSize = 12 }),
      ui.toggle({
        key = "labels-toggle",
        checked = showLabels,
        onChange = ctx.onToggleLabels,
      }),
    }),
    ui.row({ key = "pages-ctrl", gap = 6, align = "center" }, {
      ui.label({ text = noctalia.tr("ui.pages"), fontSize = 12 }),
      ui.toggle({
        key = "pages-toggle",
        checked = ctx.pagedView ~= false,
        onChange = ctx.onTogglePagedView,
      }),
    }),
    buildTrashZone(),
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

  return ui.row({ key = "edit-hdr", align = "center", justify = "space_between", gap = 10 }, children)
end


function M.render(ctx, outW, outH)
  local showLabels = (ctx.layout.showLabels ~= false)
  local children = {
    buildHeader(ctx, showLabels),
  }

  if ctx.editingFolderId then
    table.insert(children, buildFolderRenameBar(ctx))
  end

  table.insert(children, ui.row({ key = "edit-body", gap = BODY_GAP, flexGrow = 1 }, {
    buildGrid(ctx, outW, outH, showLabels),
    buildCatalog(ctx),
  }))

  return ui.column({ gap = 14, padding = OUTER_PAD, flexGrow = 1 }, children)
end


return M
