"""Build reviewed desktop packages and content. Output stays outside source control."""
import argparse
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]


def checked_release_version(root: Path) -> str:
    release = (root / 'scripts/services/release.gd').read_text()
    version = re.search(r'^const VERSION := "([^"]+)"$', release, re.MULTILINE).group(1)
    build = re.search(r'^const BUILD := (\d+)$', release, re.MULTILINE).group(1)
    project = (root / 'project.godot').read_text().splitlines()
    presets = (root / 'export_presets.cfg').read_text().splitlines()
    for entries, key, expected in [
        (project, 'config/version', f'"{version}"'),
        (project, 'config/bundled_build', build),
        (presets, 'application/short_version', f'"{version}"'),
        (presets, 'application/version', f'"{build}"'),
        (presets, 'application/file_version', f'"{version}.{build}"'),
    ]:
        values = [line.split('=', 1)[1] for line in entries if line.startswith(key + '=')]
        if values != [expected]:
            raise SystemExit(f'{key} must equal {expected} for native and updated clients. Found {values}.')
    return version


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--godot', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--d3d12-sdk', type=Path, help='Official Microsoft.Direct3D.D3D12 1.618.5 NuGet package')
    parser.add_argument('--part', choices=['all', 'macos', 'windows', 'content', 'server'], default='all')
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    version = checked_release_version(ROOT)

    def export(part, preset, destination, pack=False):
        destination.parent.mkdir(parents=True, exist_ok=True)
        log = output / (part + '-export.log')
        command = [str(args.godot), '--headless', '--path', str(ROOT), '--export-pack' if pack else '--export-release', preset, str(destination)]
        with log.open('w') as handle:
            result = subprocess.run(command, stdout=handle, stderr=subprocess.STDOUT)
        text = log.read_text()
        export_error = re.search(r'(?m)^\s*(?:SCRIPT ERROR|SHADER ERROR|ERROR):', text)
        if result.returncode or export_error or not destination.is_file() or destination.stat().st_size == 0:
            raise SystemExit(f'{part} export failed. See {log}\n' + '\n'.join(text.splitlines()[-15:]))
        print(f'{part}: OK ({destination.stat().st_size:,} bytes) log={log}', flush=True)

    if args.part in ['all', 'macos']:
        export('macos', 'macOS', output / 'TutuWorld-macOS.zip')
    if args.part in ['all', 'windows']:
        windows = output / 'windows'
        export('windows', 'Windows', windows / 'TutuWorld.exe')
        if args.d3d12_sdk:
            with zipfile.ZipFile(args.d3d12_sdk) as sdk:
                runtime=windows/'x86_64';runtime.mkdir(exist_ok=True)
                (runtime/'D3D12Core.dll').write_bytes(sdk.read('build/native/bin/x64/D3D12Core.dll'))
                for license_name in ['LICENSE.txt','LICENSE-CODE.txt']:
                    (runtime/license_name).write_bytes(sdk.read(license_name))
        else:
            raise SystemExit('Windows release requires --d3d12-sdk from Microsoft official NuGet 1.618.5')
        (windows / 'README - 使用说明.txt').write_text('兔兔的世界 ' + version + '\n\n请解压整个文件夹，再打开 TutuWorld.exe。\n默认全屏、60 FPS上限、均衡画质；显卡默认优先独立显卡。\n多人游戏需连接网络并更新到最新版本。\n\nTutu World ' + version + '\nExtract the entire folder, then open TutuWorld.exe. Choose English in the top-right corner of the main menu.\nDefaults: fullscreen, 60 FPS, balanced graphics. Multiplayer requires an internet connection and the latest game version.\n', encoding='utf-8-sig')
        with zipfile.ZipFile(output / 'TutuWorld-Windows.zip', 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
            for file in sorted(windows.rglob('*')):
                if file.is_file():
                    archive.write(file, 'TutuWorld-' + version + '/' + file.relative_to(windows).as_posix())
        print('windows archive: OK', flush=True)
    if args.part in ['all', 'content']:
        with tempfile.TemporaryDirectory(prefix='content-', dir=output) as temp:
            work = Path(temp)
            exported = work / 'resources.zip'
            packed = work / 'city.pck'
            export('content', 'Windows', exported, True)
            # The packer's compression level only affects this offline build process.
            (work / 'project.godot').write_text('config_version=5\n[compression]\nformats/zstd/compression_level=19\n')
            subprocess.run([str(args.godot), '--headless', '--path', str(work), '--script',
                            str(ROOT / 'tools/pack_update.gd'), '--', str(exported), str(packed)], check=True)
            # Deployed launcher 2 binaries enforce this limit before mounting.
            if packed.stat().st_size > 256 * 1024 * 1024:
                raise SystemExit('Content exceeds the installed launcher 2 update limit')
            packed.replace(output / 'city.pck')
            print(f'Content pack: {packed.name} ({(output / "city.pck").stat().st_size:,} bytes)', flush=True)
    if args.part in ['all', 'server']:
        export('server', 'Server', output / 'server.pck', True)


if __name__ == '__main__':
    main()
