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
        for name, condition in [('Ssd', 'diskHover.settled'), ('Network', 'networkHover.settled'),
                                ('Gpu', 'hover.settled || root.pinDetails'),
                                ('System', 'root.pinned || barHover.settled')]:
            source = (COMP / (name + 'Indicator.qml')).read_text()
            self.assertIn('DetailHover {', source)
            self.assertIn('visible: ' + condition, source)
            self.assertIn('Behavior on color { ColorAnimation { duration: Motion.quick', source)

    def test_audio_controls_share_feedback(self):
        source = (COMP / 'AudioMenu.qml').read_text()
        self.assertEqual(source.count('radius: Theme.controlRadius'), 4)
        self.assertEqual(source.count('Behavior on color { ColorAnimation { duration: Motion.quick'), 4)
