--!nonstrict

local apps = require("./core/apps.luau")
local layoutMod = require("./core/layout.luau")
local tile = require("./ui/tile.luau")

local CELL_W = 84
local CELL_H = 86
local CELL_GAP = 8

local layout = layoutMod.load()
local openFolder = nil
local hoveredKey = nil


noctalia.state.watch("layout", function(newLayout)
  if type(newLayout) == "table" and type(newLayout.items) == "table" then
    layout = newLayout
    openFolder = nil
    update()
  end
end)


local function buildTile(item, m)
  local tileKey = "tile-" .. item.id
  local isHovered = (hoveredKey == tileKey)
  local children = tile.content(apps, item, m, {
    labelInset = 8,
    shadow = true,
  })

  return ui.column({
    key = tileKey,
    width = m.cellW,
    height = m.cellH,
    padding = 6,
    gap = 6,
    align = "center",
    justify = "center",
    radius = 14,
    fill = isHovered and "surface_container_highest/0.35" or nil,
    onHover = function(state)
      local nextKey = (state == "true") and tileKey or nil
      if hoveredKey ~= nextKey then
        hoveredKey = nextKey
        update()
      end
    end,
    onClick = function()
      if item.kind == "folder" then
        openFolder = item
        hoveredKey = nil
        update()
      else
        apps.launch(item)
        if openFolder ~= nil then
          openFolder = nil
          update()
        end
      end
    end,
  }, children)
end


function update()
  local numCols = layout.cols or 5
  local numRows = layout.rows or 4
  local showLabels = (layout.showLabels ~= false)
  local viewport = {
    width = (numCols * CELL_W) + ((numCols - 1) * CELL_GAP) + 16,
    height = (numRows * CELL_H) + ((numRows - 1) * CELL_GAP) + 16,
  }

  if openFolder then
    local folderGrid = tile.grid(viewport, {
      keyPrefix = "folder",
      cols = numCols,
      rows = numRows,
      totalRows = math.max(1, math.ceil(#openFolder.items / numCols)),
      gap = CELL_GAP,
      padding = 0,
      minCell = CELL_W,
      minIcon = 44,
      showLabels = showLabels,
      renderCell = function(_, _, idx, m)
        local sub = openFolder.items[idx]
        return sub and buildTile(sub, m) or nil
      end,
    })

    desktopWidget.render(ui.column({
      gap = CELL_GAP,
      padding = 8,
      minWidth = viewport.width,
      minHeight = viewport.height,
    }, {
      ui.row({ key = "fhdr", gap = 8, align = "center" }, {
        ui.button({
          key = "fback",
          glyph = "arrow-left",
          variant = "ghost",
          controlSize = "sm",
          onClick = function()
            openFolder = nil
            update()
          end,
        }),
        ui.label({ text = openFolder.name, fontSize = 14, fontWeight = "bold", flexGrow = 1 }),
      }),
      folderGrid,
    }))
    return
  end

  local homeGrid = tile.grid(viewport, {
    keyPrefix = "home",
    cols = numCols,
    rows = numRows,
    gap = CELL_GAP,
    padding = 8,
    minCell = CELL_W,
    minIcon = 44,
    showLabels = showLabels,
    renderCell = function(r, c, _, m)
      local _, item = layoutMod.findAtCell(layout, r, c)
      return item and buildTile(item, m) or nil
    end,
  })

  desktopWidget.render(ui.column({
    minWidth = viewport.width,
    minHeight = viewport.height,
  }, { homeGrid }))
end
