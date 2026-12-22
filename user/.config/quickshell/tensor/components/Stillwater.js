.pragma library
// Quickshell material roles. QML uses #AARRGGBB. Durations live in Motion.js.
var clear = "#32121821";
var frost = "#4B121821";
var rim = "#38FFFFFF";
var brightRim = "#43FFFFFF";
var text = "#F1F6F8";
var secondary = "#C2CCD3";
var accent = "#A8D8D2";
var highlight = "#D8F1EC";
var hover = "#36A8D8D2";
var control = "#1BFFFFFF";
var panelRadius = 18;
var menuRadius = 22;
var controlRadius = 12;
var font = "JetBrainsMono Nerd Font";

// Borders, telemetry, workspace states and notification gradient.
var indicatorRim = "#29FFFFFF";
var divider = "#3FFFFFFF";
var subDivider = "#2CFFFFFF";
var fineLine = "#25FFFFFF";
var buttonRim = "#4DFFFFFF";
var metricLabel = "#91A4B6";
var metricValue = "#A8C8DC";
var metricMuted = "#8EA2B8";
var metricEmpty = "#6E8194";
var plotPrimary = "#7FC2D9";
var plotSecondary = "#B4ACD6";
var workspaceText = "#FFFFFF";
var workspaceSelected = "#2E93B3C7";
var workspaceUrgent = "#35C08078";
var workspaceHover = "#1EFFFFFF";
var workspaceRim = "#55A6D2E8";
var workspaceIcon = "#CEDBE7";
var workspaceCount = "#C5D5E2";
var workspaceLabel = "#DBE8F3";
var addHoverFill = "#22FFFFFF";
var addFill = "#11FFFFFF";
var addRim = "#55FFFFFF";
var detailTop = "#5348535B";
var detailShoulder = "#401D242D";
var detailBody = "#4810151D";
var detailBottom = "#4A28393E";

// Logical pixels. Keep fixed-size card content within the existing bounds.
var indicatorRadius = 16;
var iconRadius = 8;
var workspaceRadius = 10;
var addRadius = 11;
var gapMicro = 2;
var gapBadge = 3;
var gapLine = 4;
var gapStack = 5;
var gapCompact = 6;
var gapSmall = 8;
var gapRow = 10;
var gapGroup = 12;
var gapColumn = 14;
var gapSection = 16;
var gapAction = 17;
var gapSplit = 22;
var gapWide = 24;

// Standalone controls and badges.
var audioRim = "#60FFFFFF";
var deviceFill = "#1A293A4A";
var selectedRim = "#C0A8D8D2";
var micRim = "#50FFFFFF";
var secondaryRim = "#42FFFFFF";
var standaloneHover = "#43CAD7E2";
var badgeText = "#F3F7FC";
var badgeFill = "#340B111A";
var badgeRim = "#3DFFFFFF";
var processName = "#DCEAF6";
var processEmpty = "#607387";
var metricHeading = "#CBDAE8";
var badgeRadius = 7;
var popupGap = 8;
var cardInset = 15;
var compactInset = 14;
// Display bands for rounded readings, not hardware throttle limits.
var metricWarning = "#FFC56F";
var metricCritical = "#FF646E";
var metricColor = function(value, kind, normal) {
    if (value == null || !isFinite(value)) return normal;
    const reading = Math.round(value);
    const warning = kind === "gpuTemp" ? 75 : 80;
    const critical = kind === "gpuTemp" ? 85 : kind === "cpuTemp" ? 90 : 95;
    return reading >= critical ? metricCritical : reading >= warning ? metricWarning : normal;
};
