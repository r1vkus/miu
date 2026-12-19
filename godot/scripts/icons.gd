# Small line icons for the quick menu and panel, drawn from inline SVG (own simple shapes, no icon pack).
# White strokes; tint with Button "icon_*_color" or TextureRect.modulate.
class_name Icons

const P := {
	"panel": '<path d="M4 7h9M18 7h2M4 17h3M12 17h8"/><circle cx="15.5" cy="7" r="2.5"/><circle cx="9.5" cy="17" r="2.5"/>',
	"focus": '<circle cx="12" cy="12" r="8.5"/><circle cx="12" cy="12" r="4"/><circle cx="12" cy="12" r="0.6"/>',
	"timer": '<circle cx="12" cy="13.5" r="7.5"/><path d="M12 9.5v4l2.5 2M10 2.5h4M18.5 6l1.5-1.5"/>',
	"bell": '<path d="M6 16.5V11a6 6 0 0 1 12 0v5.5l1.8 1.8H4.2z"/><path d="M10 21h4"/>',
	"bubble": '<path d="M5 4.5h14a2 2 0 0 1 2 2v8.5a2 2 0 0 1-2 2h-8l-4.5 3.5V17H5a2 2 0 0 1-2-2V6.5a2 2 0 0 1 2-2z"/>',
	"sound": '<path d="M4 9.5h3.5L12.5 5v14l-5-4.5H4z"/><path d="M16 9a4.2 4.2 0 0 1 0 6M18.8 6.2a8.2 8.2 0 0 1 0 11.6"/>',
	"leaf": '<path d="M5 19C5 10.5 10.5 4.8 20 4.2c-.3 9.3-5.8 14.8-15 14.8z"/><path d="M5 19l8.5-8.5"/>',
	"sun": '<circle cx="12" cy="12" r="4"/><path d="M12 2.5v2M12 19.5v2M2.5 12h2M19.5 12h2M5.3 5.3l1.4 1.4M17.3 17.3l1.4 1.4M5.3 18.7l1.4-1.4M17.3 6.7l1.4-1.4"/>',
	"pin": '<path d="M9 3h6l-1 6 3.5 3.5h-11L10 9z"/><path d="M12 12.5V21"/>',
	"eye": '<path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z"/><circle cx="12" cy="12" r="3"/>',
	"eyeoff": '<path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z"/><circle cx="12" cy="12" r="3"/><path d="M4 4l16 16"/>',
	"power": '<path d="M12 3v8.5"/><path d="M6.5 6.5a8 8 0 1 0 11 0"/>',
	"window": '<rect x="3" y="5" width="18" height="14" rx="2.5"/><path d="M3 9.5h18M6 7.2h.1M8.5 7.2h.1"/>',
	"spark": '<path d="M12 3l2.2 6.3L20.5 11.5l-6.3 2.2L12 20l-2.2-6.3L3.5 11.5l6.3-2.2z"/>',
	"shirt": '<path d="M8.5 3.5 3.5 6.5l2 4.5 2.5-1V20.5h8V10l2.5 1 2-4.5-5-3a3.5 3.5 0 0 1-7 0z"/>',
	"heart": '<path d="M12 20s-8-4.8-8-10.8A4.4 4.4 0 0 1 12 6.6a4.4 4.4 0 0 1 8 2.6C20 15.2 12 20 12 20z"/>',
	"chart": '<path d="M5 20V12M10 20V5M15 20v-9M20 20v-5"/>',
	"term": '<rect x="3" y="4.5" width="18" height="15" rx="2.5"/><path d="M7 9.5l3 2.5-3 2.5M12.5 15h4.5"/>',
	"alert": '<circle cx="12" cy="12" r="9"/><path d="M12 7v6.5M12 16.8v.2"/>',
}

static var cache := {}

static func tex(name: String, px := 16) -> Texture2D:
	var key := "%s@%d" % [name, px]
	if cache.has(key): return cache[key]
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#ffffff" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">%s</svg>' % String(P.get(name, P.spark))
	var img := Image.new()
	img.load_svg_from_string(svg, px / 24.0)
	var t := ImageTexture.create_from_image(img)
	cache[key] = t
	return t

# give a button an icon tinted like its text
static func put(b: Button, name: String, col: Color, px := 16) -> void:
	b.icon = tex(name, px); b.expand_icon = false
	b.add_theme_constant_override("h_separation", 7)
	for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		b.add_theme_color_override(k, col)

# round avatar of the current look (godot/avatars/<provider>.png), falls back to icon.png
static func avatar(provider: String) -> Texture2D:
	var key := "av_" + provider
	if cache.has(key): return cache[key]
	var root := (OS.get_executable_path().get_base_dir() if OS.has_feature("template") else ProjectSettings.globalize_path("res://").trim_suffix("/")).get_base_dir().path_join("godot")   # disk copy: also right for the exported bin/miu.exe
	var p := root.path_join("avatars/%s.png" % provider)
	if not FileAccess.file_exists(p): p = root.path_join("icon.png")
	var img := Image.load_from_file(p)
	if img: img.generate_mipmaps()     # shown at ~42 px from 128 px: mipmaps keep the round edge smooth
	var t: Texture2D = ImageTexture.create_from_image(img) if img else null
	cache[key] = t
	return t
