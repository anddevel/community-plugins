--!nonstrict

local PANEL_ID = "anddevel/home-drawer:drawer"


local function render()
  barWidget.setGlyph("apps")
  barWidget.setTooltip(noctalia.tr("bar.tooltip"))
end


function update()
  render()
end


function onClick()
  noctalia.togglePanel(PANEL_ID)
end


render()
