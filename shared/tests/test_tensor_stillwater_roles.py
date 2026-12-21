"""Check shared Quickshell roles without starting a graphical session."""
from pathlib import Path
import re
import shutil
import subprocess
import unittest

BASE = Path(__file__).resolve().parents[2] / 'user/.config/quickshell'
BAR = BASE / 'tensor/components'
DETAILS = BASE / 'tensor-notification-details'


class SharedRoles(unittest.TestCase):
    @unittest.skipUnless(shutil.which('node'), 'Node.js unavailable')
    def test_metric_bands(self):
        roles = (BAR / 'Stillwater.js').read_text().removeprefix('.pragma library')
        subprocess.run(['node', '-e', roles + """
            const assert = require('node:assert/strict');
            for (const [kind, start, high] of [['load',80,95], ['cpuTemp',80,90], ['gpuTemp',75,85]]) {
                const color = x => metricColor(x, kind, metricValue);
                for (const x of [null, undefined, NaN, 0, start - 1]) assert.equal(color(x), metricValue);
                assert.equal(color(start), metricWarning);
                assert.equal(color(high - 1), metricWarning);
                assert.equal(color(high - 0.4), metricCritical);
                assert.equal(color(high), metricCritical);
            }
        """], check=True)

    def test_detail_imports_resolve_to_the_bar(self):
        panel = (DETAILS / 'shell.qml').read_text()
        for filename in ('Stillwater.js', 'Motion.js'):
            self.assertIn(f'import "{filename}" as ', panel)
            self.assertEqual((DETAILS / filename).resolve(strict=True), BAR / filename)
        self.assertIn('interval: Motion.quick + Motion.exitGuard', panel)

    def test_all_references_resolve(self):
        for alias, filename in [('Theme', 'Stillwater.js'), ('Motion', 'Motion.js')]:
            names = re.findall(r'^var (\w+) = ', (BAR / filename).read_text(), re.M)
            self.assertEqual(len(names), len(set(names)))
            for path in [*BAR.glob('*.qml'), DETAILS / 'shell.qml']:
                refs = set(re.findall(rf'\b{alias}\.(\w+)', path.read_text())) - {'js'}
                self.assertFalse(refs.difference(names), (path.name, refs.difference(names)))

    def test_no_inline_palette_or_animation_durations(self):
        for path in [*BAR.glob('*.qml'), DETAILS / 'shell.qml']:
            with self.subTest(component=path.name):
                source = path.read_text()
                self.assertNotRegex(source, r'"#[A-Fa-f0-9]{6,8}"')
                self.assertNotRegex(source, r'\bduration:\s*\d')
                self.assertNotRegex(source, r'\bspacing:\s*[2-9]|\bspacing:\s*1\d')
