--!nonstrict

local PANEL_ID = "anddevel/home-drawer:drawer"
local hovered = false


local function clampInt(val, fallback, minVal, maxVal)
  local n = tonumber(val)
  if not n then
    return fallback
  end
  return math.max(minVal, math.min(maxVal, math.floor(n)))
end


local function handleHover(state)
  local nextHovered = (state == "true" or state == true)
  if hovered ~= nextHovered then
    hovered = nextHovered
    render()
  end
end


function render()
  local style = noctalia.getConfig("style") or "pill"
  local vertical = (barWidget.isVertical ~= nil) and barWidget.isVertical() or false

  barWidget.setTooltip(noctalia.tr("bar.tooltip"))

  if style == "icon" then
    barWidget.render(ui.row({
      key = "bar-icon-wrap",
      padding = 2,
      align = "center",
      justify = "center",
      onHover = handleHover,
    }, {
      ui.glyph({
        name = "apps",
        size = 16,
        color = hovered and "primary" or "on_surface",
        scale = hovered and 1.1 or 1.0,
      }),
    }))
    return
  end

  local length = clampInt(noctalia.getConfig("pill_length"), 120, 32, 360)
  local thickness = clampInt(noctalia.getConfig("pill_thickness"), 5, 2, 16)
  local rawColor = noctalia.getConfig("pill_color")
  local pillColor = (type(rawColor) == "string" and rawColor ~= "") and rawColor or "on_surface"
  local container = vertical and ui.column or ui.row

  barWidget.render(container({
    key = "bar-pill-wrap",
    padding = 6,
    align = "center",
    justify = "center",
    onHover = handleHover,
  }, {
    ui.box({
      key = "bar-pill",
      width = vertical and thickness or length,
      height = vertical and length or thickness,
      radius = math.max(2, math.ceil(thickness / 2)),
      fill = pillColor,
      opacity = hovered and 0.92 or 0.55,
      scaleX = (not vertical and hovered) and 1.08 or 1.0,
      scaleY = (vertical and hovered) and 1.08 or 1.0,
    }),
  }))
end


function update()
  render()
end


function onConfigChanged()
  render()
end


function onClick()
  noctalia.togglePanel(PANEL_ID)
end


render()
