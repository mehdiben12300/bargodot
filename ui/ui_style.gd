class_name UiStyle
extends RefCounted
## Shared look for the game's windows (bag, cash register): dark walnut panels,
## warm brass accent. Built in code so every window stays consistent.

const BG := Color(0.09, 0.075, 0.065, 0.97)
const PANEL := Color(0.15, 0.125, 0.105)
const PANEL_LIGHT := Color(0.21, 0.175, 0.145)
const LINE := Color(0.36, 0.29, 0.22)
const ACCENT := Color(0.86, 0.66, 0.36)
const TEXT := Color(0.95, 0.92, 0.86)
const MUTED := Color(0.68, 0.62, 0.55)
const GOOD := Color(0.55, 0.82, 0.5)
const BAD := Color(0.93, 0.45, 0.4)


static func box(color: Color, radius := 6, border := 0, border_color := LINE, margin := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = border_color
	s.set_content_margin_all(margin)
	return s


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 17
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 8, 1))
	t.set_stylebox("panel", "Panel", box(PANEL, 8, 1))
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var c := PANEL_LIGHT
		match state:
			"hover": c = PANEL_LIGHT.lightened(0.12)
			"pressed": c = ACCENT.darkened(0.45)
			"disabled": c = PANEL.darkened(0.2)
		var b := box(c, 6, 1, ACCENT.darkened(0.3) if state == "hover" else LINE, 8)
		if state == "focus":
			b = box(Color(0, 0, 0, 0), 6, 2, ACCENT, 8)
		t.set_stylebox(state, "Button", b)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", ACCENT.lightened(0.3))
	t.set_color("font_disabled_color", "Button", MUTED.darkened(0.35))
	t.set_stylebox("panel", "TabContainer", box(PANEL, 8, 1, LINE, 14))
	t.set_stylebox("tab_selected", "TabContainer", box(PANEL, 6, 1, ACCENT, 10))
	t.set_stylebox("tab_unselected", "TabContainer", box(BG, 6, 1, LINE, 10))
	t.set_stylebox("tab_hovered", "TabContainer", box(PANEL_LIGHT, 6, 1, LINE, 10))
	t.set_color("font_selected_color", "TabContainer", ACCENT)
	t.set_color("font_unselected_color", "TabContainer", MUTED)
	t.set_color("font_hovered_color", "TabContainer", TEXT)
	t.set_stylebox("panel", "ItemList", box(BG, 6, 1))
	t.set_color("font_color", "ItemList", TEXT)
	t.set_color("font_selected_color", "ItemList", Color.WHITE)
	t.set_stylebox("selected", "ItemList", box(ACCENT.darkened(0.5), 4, 0, LINE, 4))
	t.set_stylebox("selected_focus", "ItemList", box(ACCENT.darkened(0.45), 4, 0, LINE, 4))
	t.set_stylebox("panel", "TooltipPanel", box(BG, 6, 1, ACCENT.darkened(0.3), 8))
	t.set_color("font_color", "TooltipLabel", TEXT)
	return t


static func label(text: String, size := 17, color := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func money(v: float) -> String:
	var sign_text := "-" if v < 0.0 else ""
	return "%s€%.2f" % [sign_text, absf(v)]
