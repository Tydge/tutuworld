#!/usr/bin/env python3
"""Local development entry point. No package installation, exports or uploads."""
import argparse
import datetime as dt
import json
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time
import zipfile

ROOT = Path(__file__).resolve().parents[1]
SUITES = json.loads((ROOT / 'tools/test_suites.json').read_text(encoding='utf-8'))
INSTANCE_BUFFER_ERRORS = ('Too many instances using shader instance variables',
                          'global_shader_uniforms.instance_buffer_pos.has(p_instance)')
MISSING_PACK_FILE = "Can't open pack-referenced file"


def godot_path(override=None):
    candidates = [override, os.environ.get('GODOT_BIN'), shutil.which('godot'),
                  str(Path.home() / 'Desktop/Godot.app/Contents/MacOS/Godot'),
                  '/Applications/Godot.app/Contents/MacOS/Godot']
    for value in candidates:
        if value and Path(value).is_file():
            return str(Path(value).resolve())
    raise SystemExit('Godot not found. Set GODOT_BIN or pass --godot before the command.')


def doctor(binary):
    version = subprocess.check_output([binary, '--version'], text=True, timeout=15).strip()
    print('Godot:', version, '\nProject:', ROOT)
    missing = []
    for folder in ['scripts', 'tests', 'scenes', 'config', 'assets/shaders']:
        for path in (ROOT / folder).rglob('*'):
            if not path.is_file() or path.suffix not in {'.gd', '.tscn', '.tres', '.gdshader', '.gdshaderinc'}:
                continue
            text = path.read_text(encoding="utf-8")
            for resource in re.findall(r'"res://([^"\n]*)"(?!\s*\+)' , text):
                if '%s' in resource and any(ROOT.glob(resource.replace('%s', '*'))):
                    continue  # A formatted path such as sleeves_%s.res names a resource family.
                if '*' not in resource and not resource.startswith('.qa-artifacts/') and not (ROOT / resource).exists():
                    missing.append(f'{path.relative_to(ROOT)}: res://{resource}')
    if missing:
        raise SystemExit('Missing literal resources:\n' + '\n'.join(missing))
    print('Literal resource paths: OK. Run the smoke suite for Godot script/dependency checks.')
    return 0


def graphics_flags(show_window=False, windowed=False, resolution=None):
    if sys.platform == 'darwin' and not show_window:
        # Godot 4.6.3's macOS embedded driver uses a GPU layer without an NSWindow.
        # It requires an initialized debugger even when there is no editor host.
        return ['--embedded', '--debug', '--windowed', '--resolution', resolution or '3024x1890',
                '--audio-driver', 'Dummy']
    flags = ['--windowed'] if windowed or show_window or resolution else []
    if resolution:
        flags.extend(['--resolution', resolution])
    return flags


def guarded(binary, name, arguments, output, timeout, project=ROOT, pack_evidence=""):
    folder = output / name
    folder.mkdir(parents=True, exist_ok=True)
    log = folder / 'run.log'
    env = os.environ.copy()
    env['TUTU_QA_OUTPUT'] = str(folder / 'screenshots')
    if name == 'kart_delayed_online':
        env['TUTU_LATENCY_PROXY'] = str(ROOT / 'tools/latency_proxy.py')
        env['TUTU_QA_PYTHON'] = sys.executable
    env['TUTU_QA_DISPLAY'] = 'headless' if '--headless' in arguments else ('embedded' if '--embedded' in arguments else 'native_window')
    start = time.monotonic()
    reason = ''
    with log.open('w', encoding='utf-8') as handle:
        if pack_evidence:
            print(pack_evidence, file=handle, flush=True)
        if '--embedded' in arguments:
            size = arguments[arguments.index('--resolution') + 1] if '--resolution' in arguments else 'default'
            print(f'QA display: macOS embedded GPU, initial surface {size}', file=handle, flush=True)
        process = subprocess.Popen([binary, '--path', str(project)] + arguments,
                                   cwd=project, env=env, stdin=subprocess.DEVNULL, stdout=handle, stderr=subprocess.STDOUT)
        try:
            while process.poll() is None:
                content = log.read_text(encoding='utf-8', errors='replace')
                if time.monotonic() - start > timeout:
                    reason = 'timeout'
                elif any(message in content for message in INSTANCE_BUFFER_ERRORS):
                    reason = 'renderer instance parameter buffer exhausted'
                elif MISSING_PACK_FILE in content:
                    reason = 'mounted resource package became unreadable'
                elif 'SCRIPT ERROR' in content or 'SHADER ERROR' in content:
                    reason = 'script/shader error'
                if reason:
                    process.terminate()
                    try:
                        process.wait(timeout=4)
                    except subprocess.TimeoutExpired:
                        process.kill()
                        process.wait()
                    break
                time.sleep(.2)
        except KeyboardInterrupt:
            process.terminate()
            try:
                process.wait(timeout=4)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
            raise
    content = log.read_text(encoding='utf-8', errors='replace')
    failed = (process.returncode != 0 or reason or 'SCRIPT ERROR' in content or 'SHADER ERROR' in content
              or MISSING_PACK_FILE in content
              or any(message in content for message in INSTANCE_BUFFER_ERRORS)
              or re.search(r'^FAIL\b|_RESULT FAIL', content, re.M))
    print(f'[{"FAIL" if failed else "PASS"}] {name} ({time.monotonic()-start:.1f}s) {reason}')
    print('\n'.join(content.splitlines()[-10:]))
    print('Log:', log)
    return 1 if failed else 0


def pin_test_pack(pack, snapshot):
    # Release builders replace output between candidates. Keep each test pinned to its bytes.
    try:
        os.link(pack, snapshot)
    except OSError:
        shutil.copyfile(pack, snapshot)
    digest = hashlib.sha256()
    with snapshot.open('rb') as source:
        for block in iter(lambda: source.read(1024 * 1024), b''):
            digest.update(block)
    return digest.hexdigest()


def pack_harness(output, pack, server_pack=None):
    project = output / 'pack-harness'
    project.mkdir(parents=True)
    snapshot = project / 'under-test.pck'
    identity = pin_test_pack(pack, snapshot)
    scripts = project / 'test-fixtures.zip'
    with zipfile.ZipFile(scripts, 'w', compression=zipfile.ZIP_DEFLATED) as fixture:
        for path in sorted((ROOT / 'tests').rglob('*')):
            if path.is_file() and (path.suffix == '.gd' or 'fixtures' in path.parts):
                fixture.write(path, path.relative_to(ROOT))
    boot = project / 'test_pack.gd'
    shutil.copyfile(ROOT / 'tools/test_pack.gd', boot)
    evidence = f'PACK_UNDER_TEST {pack} sha256={identity} unpacked_game_files=0'
    companion = None
    if server_pack:
        companion = project / 'server-under-test.pck'
        server_hash = pin_test_pack(server_pack, companion)
        evidence += f'\nSERVER_PACK_UNDER_TEST {server_pack} sha256={server_hash} replaces_client_resources=false'
    print(evidence)
    return project, boot, scripts, snapshot, evidence, companion


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', help='Godot executable (or set GODOT_BIN)')
    commands = parser.add_subparsers(dest='command', required=True)
    commands.add_parser('doctor')
    commands.add_parser('run')
    test = commands.add_parser('test')
    test.add_argument('names', nargs='*', help='tests/<name>.gd, or a named entry in test_suites.json')
    test.add_argument('--pack', type=Path, help='Run against this exported client PCK in an isolated folder with test-only fixtures')
    test.add_argument('--server-pack', type=Path, help='Add the matching dedicated server PCK to a client pack for isolated multiplayer checks')
    test.add_argument('--suite', choices=SUITES['suites'], help='Run sequentially; default smoke')
    test.add_argument('--timeout', type=int, default=180)
    test.add_argument('--windowed', action='store_true', help='Use windowed test framing (macOS renders in the background by default)')
    test.add_argument('--allow-network', action='store_true', help='Required for the live update download test')
    test.add_argument('--game-arg', action='append', default=[])
    build = commands.add_parser('build')
    build.add_argument('map', choices=['city', 'valley', 'icefield', 'jade', 'aegean'])
    build.add_argument('--timeout', type=int, default=180)
    for command in (test, build):
        command.add_argument('--show-window', action='store_true', help='Open a visible game window for manual observation')
    args = parser.parse_args()
    binary = godot_path(args.godot)
    if args.command == 'doctor':
        return doctor(binary)
    if args.command == 'run':
        # The game executable skips editor imports when a checkout gains new assets.
        cache = ROOT / '.godot'
        cache.mkdir(exist_ok=True)
        imported = subprocess.run([binary, '--headless', '--path', str(ROOT), '--import',
                                   '--log-file', str(cache / 'local-run-import.log')], cwd=ROOT)
        if imported.returncode:
            return imported.returncode
        return subprocess.call([binary, '--path', str(ROOT)], cwd=ROOT)
    output = ROOT / '.qa-artifacts' / dt.datetime.now().strftime('%Y%m%d-%H%M%S-%f')
    if args.command == 'build':
        if args.map == 'aegean':
            return guarded(binary, 'build_aegean', ['--headless','--fixed-fps','60','--script',
                           'res://scripts/aegean/build_map.gd','--','--test'], output, args.timeout)
        script = f'res://scripts/{args.map}/build_{args.map}.gd'
        result = guarded(binary, 'build_' + args.map,
                         graphics_flags(args.show_window) + ['--rendering-method', 'gl_compatibility', '--max-fps', '30', '--script', script],
                         output, args.timeout)
        if result == 0 and args.map in ('city', 'valley', 'icefield'):
            return guarded(binary, args.map + '_navigation', ['--headless', '--fixed-fps', '60', '--script',
                           'res://tools/bake_walk_grid.gd', '--', '--test', '--map=' + args.map], output, args.timeout)
        return result
    if args.names and args.suite:
        parser.error('Choose explicit test names or --suite, not both.')
    harness = None
    if args.server_pack and not args.pack:
        parser.error('--server-pack requires a client --pack')
    if args.server_pack:
        args.server_pack = args.server_pack.expanduser().resolve()
        if not args.server_pack.is_file():
            parser.error('The exported server pack does not exist: ' + str(args.server_pack))
    if args.pack:
        args.pack = args.pack.resolve()
        if not args.pack.is_file():
            parser.error('The exported pack does not exist: ' + str(args.pack))
        harness = pack_harness(output, args.pack, args.server_pack)
    names = args.names or SUITES['suites'][args.suite or 'smoke']
    for name in names:
        name = name.removesuffix('.gd')
        entry = SUITES['tests'].get(name, {})
        script = entry.get('script', name)
        if not re.fullmatch(r'[a-zA-Z0-9_]+', script) or not (ROOT / 'tests' / (script + '.gd')).is_file():
            parser.error('Unknown test: ' + name)
        if script == 'test_support':
            parser.error('test_support is a helper, not a test.')
        if script == 'update_download' and not args.allow_network:
            parser.error('update_download contacts the live update server; add --allow-network explicitly.')
        if script == 'update_integrity' and '--fixture' not in args.game_arg:
            parser.error('update_integrity requires --game-arg=--fixture --game-arg=/path/to/signed/manifest.json')
        flags = ['--headless'] if entry.get('headless', False) else graphics_flags(args.show_window, args.windowed, entry.get('resolution'))
        flags += entry.get('engine_args', [])
        test_path = f'res://tests/{script}.gd'
        if harness:
            project, boot, fixtures, snapshot, evidence, companion = harness
            flags += ['--main-pack', str(snapshot), '--script', str(boot), '--', '--test',
                      '--qa-script=' + test_path, '--qa-fixtures=' + str(fixtures)]
            if companion:
                flags.append('--qa-server-pack=' + str(companion))
        else:
            project, evidence = ROOT, ''
            flags += ['--script', test_path, '--', '--test']
        if args.windowed and script == 'valley_performance':
            flags.append('--benchmark-window')
        flags += entry.get('args', []) + args.game_arg
        if guarded(binary, name, flags, output, args.timeout, project, evidence):
            return 1
    print('All selected checks passed. Evidence:', output)
    return 0


if __name__ == '__main__':
    sys.exit(main())
