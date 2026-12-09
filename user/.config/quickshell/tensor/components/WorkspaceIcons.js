.pragma library
// Stable workspace identities for Tensor (not a changing app taskbar).
// Material symbols verified against Nerd Fonts 3.5.1 glyphnames.json.
// Firefox, Steam and the Apple mark intentionally retain their brand glyphs.
var terminal = "󰆍"; // md-console U+F018D
var notes = "󱞁"; // md-note_edit U+F1781
var firefox = ""; // fa-firefox U+F269
var steam = ""; // fa-steam U+F1B6
var apple = ""; // Apple logo U+F8FF; preserve existing macOS-associated desktop
var generic = "󰕰"; // md-view_grid U+F0570
var add = "󰐕"; // md-plus U+F0415

function glyph(id) {
    switch (Number(id)) {
    case 1: return terminal;
    case 2: return notes;
    case 3: return firefox;
    case 4: return steam;
    case 9: return apple;
    default: return generic;
    }
}
function description(id) {
    switch (Number(id)) {
    case 1: return "Terminal";
    case 2: return "Notes";
    case 3: return "Firefox";
    case 4: return "Steam";
    case 9: return "Apple";
    default: return "Workspace " + id;
    }
}
