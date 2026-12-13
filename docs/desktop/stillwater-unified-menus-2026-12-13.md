# Stillwater unified surfaces — phase 1

Status: **staged in Git, not deployed**. Branch `feat/stillwater-unified-menus-20261213`.

These styles target Tensor's current Quickshell top bar visual hierarchy: dark neutral clear glass, neutral-white text, cool mineral highlights, dual light/dark rims and event-triggered response. They follow the original Stillwater v1.1 reference preset (**clarity 40 / refraction 100 / reflection 100 / blur 1 px**), which is **not** a literal GTK property mapping.

## Covered now

| Surface | Tracked file | What changes | What remains |
| --- | --- | --- | --- |
| Walker | `user/.config/walker/themes/expanded/style.css` and `user/.config/walker/config.toml` | translucent frame, highlighted edge, focus/search/selection | `layout.xml`, `config.toml`, provider commands and shortcut bindings |
| Toast notifications | `user/.config/swaync/style.css` | compact translucent cards, legibility, hover/action states | notification daemon, action semantics, rules and timeouts |
| Notification center | same SwayNC stylesheet | full-size glass panel, DND, clear button, card hierarchy | `config.json`, screen selection and widgets |
| Backup GTK audio output chooser | `user/.config/hypr/scripts/audio-switcher.sh` | same translucent card and output tiles | exact sink IDs, stream moves, volume, SwAYOSD actions and keyboard shortcuts |

**The regular audio popup is Eww's `audio-menu`, launched by `AudioIndicator.qml`.** Its `~/.config/eww` source is not present in this Git snapshot. Do not replace this working menu based on a guessed structure. Next step is to review its exact Eww Yuck/SCSS source and update that widget without touching PipeWire routing. The legacy GTK audio-switcher script above is separately styled but is **not** a replacement for the active Eww menu.

## Limits

GTK CSS cannot execute the existing Quickshell QML refraction shader; `backdrop-filter` would not be reliable here. True background blur comes from separately verified Hyprland layer rules; these files intentionally do not edit the live Hyprland Lua, Quickshell service or GPU capture pipeline. These styles render translucent rather than physically refractive material.

## Before deployment

- Compare live Walker and SwayNC files against this branch; reject unknown drift instead of overwriting it.
- Check `gtk4-builder-tool validate ~/.config/walker/themes/expanded/layout.xml` when available; keep existing layout unchanged.
- Test Walker search/selection/provider hotkeys; test SwayNC normal/critical notification, close/action buttons, DND, notification center on DP-5; test GTK chooser only if used.
- Visual check over dark, white and busy wallpapers. A compositor blur rule can be considered only after identifying the actual `hyprctl layers` namespaces for Walker and SwayNC.
- If a style fails, restore the corresponding exact previous Git blob; do not restart unrelated desktop services.

No host-side changes are performed by committing this branch.

Walker now explicitly selects the existing `expanded` theme through `theme = "expanded"`. Its prior `[providers.actions]` runner bindings are retained verbatim; existing `expanded/layout.xml` is included as a tested reference without changing the live layout. The hash-guarded deploy also checks Walker's existing `config.toml` preimage and refuses unknown edits.
