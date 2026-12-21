# Stillwater application controls

- Verified: Tensor Zen 1.27.1b read the profile chrome stylesheet on launch (file access event, matching `user/overlays/zen/userChrome.css` at 036a7d5 and enabled `toolkit.legacyUserProfileCustomizations.stylesheets` readback). Select the current installation using `compatibility.ini` LastAppDir, not a profile number. The overlay is scoped to browser.xhtml, not sites.
- Verified: Tensor GTK 3 loaded `user/.config/gtk-3.0/gtk.css` at 036a7d5 without parser errors. A mapped GTK file chooser and menu returned #192330 for the menu and #A8D8D2 for prelight. A live Thunar window showed the dark file view within compositor color tolerance.
- Verified: Tensor Hermes Desktop accepted dark mode and custom accent #A8D8D2 through its theme control. Local accent persistence and rendered accent pixels were checked without exporting application state. This is not a custom renderer or refraction effect.
