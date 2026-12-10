"""Private rolling backup of authoritative world and accounts, never under www."""
import io
import json
import os
from pathlib import Path
import sqlite3
import tarfile
import tempfile
import time
from contextlib import closing


def create_backup(state, destination):
    destination.mkdir(mode=0o700, parents=True, exist_ok=True)
    name = 'tutuworld-' + time.strftime('%Y%m%dT%H%M%SZ', time.gmtime()) + '.tar.gz'
    # A missing member must not produce a "successful" empty backup or expire
    # the last recoverable pair. Read the world before the account snapshot.
    data = (state / 'world.json').read_bytes()
    world = json.loads(data)
    if (not isinstance(world, dict) or world.get('schema') != 1 or
            not isinstance(world.get('world'), dict) or not isinstance(world.get('characters'), dict)
            or not isinstance(world.get('epoch'), (int, float)) or not world['epoch'] > 0):
        raise ValueError('Invalid world checkpoint')
    with tempfile.TemporaryDirectory(prefix='.tutu-', dir=destination) as folder:
        target = Path(folder) / 'accounts.sqlite3'
        uri = (state / 'accounts.sqlite3').resolve().as_uri() + '?mode=ro'
        with closing(sqlite3.connect(uri, uri=True)) as source, closing(sqlite3.connect(target)) as copy:
            source.backup(copy)
            if copy.execute('PRAGMA quick_check').fetchall() != [('ok',)]:
                raise ValueError('Corrupt accounts snapshot')
            accounts = {row[0] for row in copy.execute('SELECT id FROM accounts')}
            if any(row.get('account_id') not in accounts for row in world['characters'].values()):
                raise ValueError('World contains a character without a matching account')
        files = {'world.json': data, 'accounts.sqlite3': target.read_bytes()}
        heats = state / 'kart-heats.json'
        if heats.exists():
            raw = heats.read_bytes()
            # A damaged optional race journal must not block core backups.
            try:
                races = json.loads(raw)
                if isinstance(races, dict) and isinstance(races.get('heats'), dict):
                    files[heats.name] = raw
            except (UnicodeError, ValueError):
                print('Skipping invalid race journal')
        staged = Path(folder) / name
        with tarfile.open(staged, 'w:gz') as archive:
            for filename, contents in files.items():
                info = tarfile.TarInfo(filename)
                info.size = len(contents)
                info.mode = 0o600
                info.mtime = int(time.time())
                archive.addfile(info, io.BytesIO(contents))
        with tarfile.open(staged, 'r:gz') as archive:
            for filename, contents in files.items():
                if archive.extractfile(filename).read() != contents:
                    raise ValueError('Backup readback failed')
        os.replace(staged, destination / name)
    for file in destination.glob('tutuworld-*.tar.gz'):
        if time.time() - file.stat().st_mtime > 14 * 86400:
            file.unlink()
    return destination / name


if __name__ == '__main__':
    os.umask(0o077)
    create_backup(Path(os.environ.get('TUTU_STATE_DIR', '/var/lib/tutuworld')), Path('/var/backups/tutuworld'))
    print('TutuWorld backup complete')
