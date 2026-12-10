--!nonstrict

local M = {}


function M.focusedOutputSize()
  local outputs = noctalia.outputs()
  if type(outputs) ~= "table" then
    return 1280, 720
  end

  local target = nil
  for _, out in ipairs(outputs) do
    if out.focused then
      target = out
      break
    end
    if not target then
      target = out
    end
  end

  if target and target.width and target.height then
    return math.floor(target.width), math.floor(target.height)
  end

  return 1280, 720
end


function M.icon(apps, item, sizePx, skipResolve)
  local px = sizePx or 36
  if item.kind == "folder" then
    return ui.glyph({ name = "folder", size = px - 4, color = "secondary" })
  end

  if not skipResolve then
    local path = apps.resolveIcon(item.icon or item.appId or item.id, px)
    if path then
      return ui.image({ path = path, width = px, height = px, radius = 10, fit = "contain" })
    end
  end

  return ui.glyph({ name = "apps", size = px - 4, color = "primary" })
end


function M.stepper(prefix, labelText, value, onDec, onInc)
  return ui.row({ key = prefix .. "-ctrl", gap = 4, align = "center" }, {
    ui.label({ text = labelText .. ": " .. tostring(value), fontSize = 12 }),
    ui.button({
      key = prefix .. "-dec",
      glyph = "minus",
      variant = "ghost",
      controlSize = "sm",
      onClick = onDec,
    }),
    ui.button({
      key = prefix .. "-inc",
      glyph = "plus",
      variant = "ghost",
      controlSize = "sm",
      onClick = onInc,
    }),
  })
end


function M.metrics(viewport, opts)
  local cols = opts.cols or 5
  local rows = opts.rows or 4
  local gap = opts.gap or 12
  local pad = opts.padding or 0
  local minCell = opts.minCell or 52
  local minIcon = opts.minIcon or 24
  local maxIcon = opts.maxIcon or 64
  local showLabels = (opts.showLabels ~= false)

  local availW = math.max(minCell * cols, ((viewport and viewport.width) or 600) - (pad * 2))
  local availH = math.max(minCell * rows, ((viewport and viewport.height) or 400) - (pad * 2))
  local cellW = math.max(minCell, math.floor((availW - ((cols - 1) * gap)) / cols))
  local cellH = math.max(minCell, math.floor((availH - ((rows - 1) * gap)) / rows))
  local iconPx = math.max(minIcon, math.min(maxIcon, math.floor(math.min(cellW, cellH) * (showLabels and 0.42 or 0.54))))
  local fontPx = (cellW < 90) and 10 or 12

  return {
    cols = cols,
    rows = rows,
    gap = gap,
    padding = pad,
    showLabels = showLabels,
    cellW = cellW,
    cellH = cellH,
    iconPx = iconPx,
    fontPx = fontPx,
    gridW = (cols * cellW) + ((cols - 1) * gap),
    gridH = (rows * cellH) + ((rows - 1) * gap),
  }
end


function M.content(apps, item, m, opts)
  local o = opts or {}
  local iconPx = o.iconPx or m.iconPx
  local cellW = o.cellW or m.cellW
  local children = {
    M.icon(apps, item, iconPx, false),
  }

  if m.showLabels then
    table.insert(children, ui.label({
      text = item.name,
      fontSize = o.fontPx or m.fontPx,
      maxWidth = cellW - (o.labelInset or 10),
      maxLines = 1,
      textAlign = "center",
      color = o.labelColor or "on_surface",
      shadow = o.shadow or false,
    }))
  end

  return children
end


function M.grid(viewport, opts)
  local m = M.metrics(viewport, opts)
  local totalRows = opts.totalRows or m.rows
  local prefix = opts.keyPrefix or "grid"
  local rows = {}
  local idx = 1

  for r = 1, totalRows do
    local cells = {}
    for c = 1, m.cols do
      local cell = opts.renderCell(r, c, idx, m)
      if not cell then
        cell = ui.box({
          key = prefix .. "-empty-" .. tostring(r) .. "-" .. tostring(c),
          width = m.cellW,
          height = m.cellH,
        })
      end
      table.insert(cells, cell)
      idx += 1
    end
    table.insert(rows, ui.row({ key = prefix .. "-row-" .. tostring(r), gap = m.gap }, cells))
  end

  if opts.scrollable == true then
    return ui.scroll({
      key = prefix .. "-scroll",
      flexGrow = 1,
      padding = m.padding,
      align = "stretch",
      revealKey = opts.revealKey,
    }, {
      ui.column({
        key = prefix .. "-scroll-inner",
        gap = m.gap,
        align = "center",
        justify = "start",
      }, rows),
    }), m
  end

  return ui.column({
    key = prefix .. "-grid",
    flexGrow = opts.flexGrow,
    padding = m.padding,
    gap = m.gap,
    align = "center",
    justify = opts.justify or "start",
  }, rows), m
end


return M
