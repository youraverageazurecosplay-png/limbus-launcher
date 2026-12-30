# Layout for dmgbuild, which writes the window settings without needing Finder.
app = "Limbus Launcher.app"
format = "UDZO"
files = [app]
symlinks = {"Applications": "/Applications"}
background = "build/background.png"
window_rect = ((200, 200), (640, 400))
default_view = "icon-view"
icon_size = 112
text_size = 13
icon_locations = {app: (170, 190), "Applications": (470, 190)}
