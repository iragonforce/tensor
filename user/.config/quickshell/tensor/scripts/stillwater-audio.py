#!/usr/bin/env python3
"""Select Tensor playback routes and verified hardware profiles for Quickshell."""
import argparse
import fcntl
import json
import os
from pathlib import Path
import re
import subprocess as sp
import tempfile
import time

BASE = 'alsa_output.usb-Generic_USB_Audio-00.HiFi__'
WIRED = {'phones': BASE + 'Speaker__sink', 'speakers': BASE + 'SPDIF__sink'}
FORMATS = {16: 'S16_LE', 24: 'S24_3LE', 32: 'S32_LE'}
RATES = (44100, 48000, 88200, 96000, 176400, 192000)
PROFILES = {'aac': 'a2dp-sink', 'sbc': 'a2dp-sink-sbc', 'sbc_xq': 'a2dp-sink-sbc_xq',
            'msbc': 'headset-head-unit', 'cvsd': 'headset-head-unit-cvsd'}
PATH = Path.home() / '.config/wireplumber/wireplumber.conf.d/99-zz-stillwater-output.conf'
HEADER = '# Managed by stillwater-audio.py\n'


def call(*args):
    return sp.check_output(args, text=True, timeout=10, stderr=sp.DEVNULL).strip()


def items(kind):
    return json.loads(call('pactl', '-f', 'json', 'list', kind))


def discover():
    cards = [c for c in items('cards') if c['properties'].get('device.api') == 'bluez5'
             and c['properties'].get('device.vendor.id') == 'bluetooth:004c'
             and c['properties'].get('device.product.id') == '0x2027']
    card = cards[0] if len(cards) == 1 else None
    routes = {}
    for sink in items('sinks'):
        for key, name in WIRED.items():
            if sink['name'] == name:
                routes[key] = sink
        props = sink['properties']
        if (card and props.get('device.api') == 'bluez5' and props.get('device.id')
                and props['device.id'] == card['properties'].get('object.id')):
            routes['airpods'] = sink
    default = call('pactl', 'get-default-sink')
    return routes, card, next((k for k, v in routes.items() if v['name'] == default), '')


def wait(check):
    for _ in range(40):
        try:
            result = check()
            if result:
                return result
        except (OSError, sp.SubprocessError, ValueError, KeyError):
            pass
        time.sleep(.2)
    raise RuntimeError('Device did not confirm change')


def paired_airpods(objects):
    # Match the same model as discover(), not an alias or a stored address.
    matches = []
    for path, interfaces in objects.items():
        device = interfaces.get('org.bluez.Device1', {})
        if (device.get('Paired') and not device.get('Blocked')
                and re.fullmatch(r'bluetooth:v004cp2027d[0-9a-f]{4}', device.get('Modalias', ''), re.I)):
            matches.append(path)
    if not matches:
        raise RuntimeError('Check Bluetooth and AirPods pairing, then retry')
    if len(matches) != 1:
        raise RuntimeError('Multiple AirPods paired; connect one in Bluetooth')
    return matches[0]


def connect_airpods():
    # Only an explicit route selection may initiate a connection. Never pair or trust here.
    try:
        from gi.repository import Gio, GLib
    except ImportError:
        raise RuntimeError('Bluetooth support requires python-gobject') from None
    try:
        bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
        objects = bus.call_sync('org.bluez', '/', 'org.freedesktop.DBus.ObjectManager',
                                'GetManagedObjects', None, None, 0, 3000, None).unpack()[0]
        path = paired_airpods(objects)
        bus.call_sync('org.bluez', path, 'org.bluez.Device1', 'Connect', None, None, 0, 12000, None)
    except GLib.Error as error:
        reason = Gio.DBusError.get_remote_error(error)
        if reason not in ('org.bluez.Error.AlreadyConnected', 'org.bluez.Error.InProgress'):
            raise RuntimeError('Could not connect. Wake AirPods and click to retry') from None
    # A Bluetooth link alone does not guarantee a playback sink.
    try:
        return wait(lambda: discover()[0].get('airpods'))
    except RuntimeError:
        raise RuntimeError('No AirPods audio output yet. Click to retry') from None


def select(key):
    routes, _, _ = discover()
    if key == 'airpods' and key not in routes:
        routes[key] = connect_airpods()
    if key not in routes:
        raise RuntimeError('Output unavailable')
    name = routes[key]['name']
    call('pactl', 'set-default-sink', name)
    for stream in items('sink-inputs'):
        if stream['sink'] != routes[key]['index']:
            try:
                call('pactl', 'move-sink-input', str(stream['index']), name)
            except sp.CalledProcessError:
                if any(s['index'] == stream['index'] for s in items('sink-inputs')):
                    raise RuntimeError('A stream could not be moved')
    wait(lambda: discover()[2] == key)


def wake_pcm(key):
    # After a policy restart ALSA is closed until the first stream. Send silence only.
    sp.run(['pacat', '-p', '--raw', '--rate=48000', '--channels=2', '--device=' + WIRED[key]],
           input=bytes(38400), check=True, timeout=4, stderr=sp.DEVNULL)


def negotiated(key, sink):
    measured = hardware(key)
    if measured[0]:
        return measured
    spec = re.fullmatch(r's(16|24|32)le 2ch (\d+)Hz', sink.get('sample_specification', ''))
    return tuple(map(int, spec.groups())) if spec else (0, 0)


def hardware(key):
    pcm = 0 if key == 'phones' else 3
    txt = Path(f'/proc/asound/Audio/pcm{pcm}p/sub0/hw_params').read_text()
    props = dict(re.findall(r'^(format|rate): (\S+)', txt, re.M))
    return next((b for b, f in FORMATS.items() if f == props.get('format')), 0), int(props.get('rate', 0))


def allowed(key, bits, rate):
    return (key in WIRED and bits in FORMATS and rate in RATES
            and (key == 'phones' or (bits == 16 and rate != 176400)))


def config(settings):
    out = HEADER + 'monitor.alsa.rules = [\n'
    for key, (bits, rate) in settings.items():
        if not allowed(key, bits, rate):
            raise ValueError('Unsupported format')
        out += ('  { matches = [ { node.name = "' + WIRED[key] + '" } ]\n'
                '    actions = { update-props = { audio.format = "S' + str(bits) + 'LE" '
                'audio.rate = ' + str(rate) + ' } } }\n')
    return out + ']\n'


def install(data):
    if data is None:
        PATH.unlink(missing_ok=True)
    else:
        with tempfile.NamedTemporaryFile('w', dir=PATH.parent, delete=False) as f:
            f.write(data)
        os.replace(f.name, PATH)
    call('systemctl', '--user', 'restart', 'wireplumber.service')


def change_pcm(key, bits, rate):
    if key not in WIRED or discover()[2] != key:
        raise RuntimeError('Select the wired output first')
    if items('source-outputs'):
        raise RuntimeError('Stop recording or calls first')
    old = PATH.read_text() if PATH.exists() else None
    if PATH.is_symlink() or (old is not None and not old.startswith(HEADER)):
        raise RuntimeError('Unmanaged audio override')
    if not allowed(key, bits, rate):
        raise RuntimeError('Unsupported format')
    for k in WIRED:
        wake_pcm(k)
    settings = {k: hardware(k) for k in WIRED}
    if not all(allowed(k, *v) for k, v in settings.items()):
        raise RuntimeError('Hardware format not available')
    defaults = {'phones': (32, 192000), 'speakers': (16, 48000)}
    settings[key] = bits, rate
    data = config({k: v for k, v in settings.items() if v != defaults[k]}) if settings != defaults else None
    if old == data and hardware(key) == (bits, rate):
        return
    try:
        install(data)
        wait(lambda: WIRED.keys() <= discover()[0].keys())
        for k in WIRED:
            wake_pcm(k)
        if not all(hardware(k) == v for k, v in settings.items()):
            raise RuntimeError('ALSA did not negotiate the requested format')
        select(key)
    except Exception:
        install(old)
        wait(lambda: key in discover()[0])
        select(key)
        raise RuntimeError('Format not confirmed; override restored')


def codecs(card):
    if not card:
        return []
    return [k for k, v in PROFILES.items() if card['profiles'].get(v, {}).get('available')
            and k.replace('_', '-') in card['profiles'][v]['description'].lower()]


def change_codec(codec):
    _, card, active = discover()
    if active != 'airpods' or codec not in codecs(card):
        raise RuntimeError('AirPods profile unavailable')
    sink = discover()[0]['airpods']
    previous = [str(v['value']) for v in sink['volume'].values()]
    old = card['active_profile']
    try:
        call('pactl', 'set-card-profile', card['name'], PROFILES[codec])
        wait(lambda: discover()[0]['airpods']['properties']['api.bluez5.codec'].lower().replace('-', '_') == codec)
        select('airpods')
        if codec in ('aac', 'sbc', 'sbc_xq') and len(previous) == 2:
            call('pactl', 'set-sink-volume', discover()[0]['airpods']['name'], *previous)
    except Exception:
        call('pactl', 'set-card-profile', card['name'], old)
        wait(lambda: 'airpods' in discover()[0])
        select('airpods')
        raise RuntimeError('Codec not confirmed; profile restored')


def report():
    routes, card, active = discover()
    bits, rate = negotiated(active, routes[active]) if active in WIRED else (0, 0)
    codec = routes.get('airpods', {}).get('properties', {}).get('api.bluez5.codec', '')
    return dict(active=active, available=list(routes), bits=bits, rate=rate,
                rates=[r for r in RATES if allowed(active, bits, r)],
                codec=codec.lower().replace('-', '_'), codecs=codecs(card))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_subparsers(dest='action', required=True)
    actions.add_parser('status')
    actions.add_parser('select').add_argument('output', choices=[*WIRED, 'airpods'])
    actions.add_parser('codec').add_argument('name', choices=PROFILES)
    pcm = actions.add_parser('pcm', help='Restarts WirePlumber; temporarily interrupts sound')
    pcm.add_argument('output', choices=WIRED)
    pcm.add_argument('bits', type=int, choices=FORMATS)
    pcm.add_argument('rate', type=int, choices=RATES)
    args = parser.parse_args()
    with (Path(os.environ['XDG_RUNTIME_DIR']) / 'stillwater-audio.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        if args.action == 'select':
            select(args.output)
        elif args.action == 'pcm':
            change_pcm(args.output, args.bits, args.rate)
        elif args.action == 'codec':
            change_codec(args.name)
        print(json.dumps(report()))


if __name__ == '__main__':
    try:
        main()
    except (KeyError, ValueError, RuntimeError, OSError, sp.SubprocessError) as err:
        print(json.dumps({'error': str(err) if isinstance(err, RuntimeError) else 'Audio unavailable; reopen to refresh'}))
        raise SystemExit(1)
