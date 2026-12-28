"""Guard Stillwater hover intent, pinning and motion roles."""
from pathlib import Path
import unittest

COMP = Path(__file__).resolve().parents[2] / 'user/.config/quickshell/tensor/components'


class MotionTests(unittest.TestCase):
    def test_hover_cancels_before_mapping(self):
        handler = (COMP / 'DetailHover.qml').read_text()
        for token in ('interval: Motion.quick', 'settled = false;', 'else dwell.stop()',
                      'onTriggered: pointer.settled = pointer.hovered'):
            self.assertIn(token, handler)

    def test_hover_does_not_delay_pins(self):
        for name, hover in [('Ssd', 'diskHover'), ('Network', 'networkHover'),
                            ('Gpu', 'hover'), ('System', 'barHover')]:
            source = (COMP / (name + 'Indicator.qml')).read_text()
            self.assertIn('DetailHover {', source)
            self.assertIn('visible: root.pinnedHere || (!root.dashboard.pinned && ' + hover + '.settled)', source)
            self.assertIn('Behavior on color { ColorAnimation { duration: Motion.quick', source)

    def test_audio_controls_share_feedback(self):
        source = (COMP / 'AudioMenu.qml').read_text()
        self.assertEqual(source.count('radius: Theme.controlRadius'), 3)
        self.assertEqual(source.count('Behavior on color { ColorAnimation { duration: Motion.quick'), 3)

    def test_interactive_audio_hover(self):
        indicator = (COMP / 'AudioIndicator.qml').read_text()
        menu = (COMP / 'AudioMenu.qml').read_text()
        self.assertIn('DetailHover {', indicator)
        self.assertIn('if (settled && !root.dashboard.pinned) root.dashboard.pinned = audioPopup', indicator)
        self.assertNotIn('!audioHover.hovered', indicator)
        self.assertNotIn('Move away to close', menu)
        self.assertIn('deviceTile.connected || deviceTile.airpods', menu)
        self.assertNotIn('legacyHit', menu)
        self.assertNotIn('audio-menu', menu)
        self.assertNotIn('GlassHint {', indicator)

    def test_date_calendar_uses_dashboard_and_keeps_time_action(self):
        clock = (COMP / 'Clock.qml').read_text()
        for token in ('DetailHover { id: dateHover }', 'root.panel.toggle(calendar)',
                      'root.pinnedHere || (!root.panel.pinned && dateHover.settled)',
                      'GlassPopupSurface {', 'DayOfWeekRow {', 'MonthGrid {',
                      'locale: days.locale', 'today.getMonth() + offset, 1, 12',
                      'onVisibleChanged: if (!visible) offset = 0', 'grabFocus: false',
                      'onClicked: root.toggleCenter()', 'timeHover.containsMouse'):
            self.assertIn(token, clock)
        self.assertNotIn('targetItem: dateLabel', clock)
