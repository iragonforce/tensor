# Tensor — Stillwater Glass implementation plan (20 December 2026)

Goal: readable glass without capture failures, extra daemons or changes to shortcuts, wallpaper, GPU admission, display layout or power policy. Compare live files first. Keep rollback copies outside Git. No logout or compositor restart.

1. Remove bar output capture first. Keep highlights. Check three panels, journal, restart count, standby/wake and monitor transitions. Do not assume capture was the only failure cause.
2. Test native acrylic, subtle refraction, one-pixel focus edges and 18px windows. Keep text opaque, fullscreen intact and Ghostty background at 82–88%. Check compositor load.
3. Match Motion.js quick/standard/deliberate (140/190/260ms), 94–96% window entry, consistent exits, layer fades and workspace slides. Retire obsolete Waybar/Rofi rules after checking launches.
4. Match Quickshell, Walker, SwayNC, SwayOSD and Eww. Clear bar, frosted menus, near-solid apps. Base #121821, text #F1F6F8 / #C2CCD3, accent #A8D8D2, highlight #D8F1EC. Radii 8/12/18/22px and pills.
5. Align GTK, Qt, Ghostty and lock styling. Preserve authentication. Check services and both displays. Separate runtime checks from physical and new-session acceptance. Record revisions, limitations and rollback in docs/changes.
