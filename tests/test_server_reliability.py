"""No production data or public network calls."""
import json
from pathlib import Path
import sqlite3
import tarfile
import tempfile
import threading
import unittest
from concurrent.futures import ThreadPoolExecutor
from unittest.mock import patch

from server import auth_service as auth, backup


class ReliabilityTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.state = Path(temp.name)
        self.out = self.state / 'private'
        location = patch.object(auth, 'STATE', self.state)
        location.start()
        self.addCleanup(location.stop)
        self.user = {'username': 'test-user', 'password': 'fixture-password'}
        self.account = auth.handle('register', self.user)
        self.world = {'schema': 1, 'epoch': 123., 'world': {'time': 4},
                      'characters': {'test': {'account_id': self.account['account_id']}}}
        (self.state / 'world.json').write_text(json.dumps(self.world))

    def test_slow_password_hash_does_not_block_resuming_another_connection(self):
        started, release = threading.Event(), threading.Event()
        real_hash = auth.password_hash

        def pause(*args):
            started.set()
            release.wait(5)
            return real_hash(*args)

        with patch.object(auth, 'password_hash', pause), ThreadPoolExecutor(2) as pool:
            login = pool.submit(auth.handle, 'login', self.user)
            try:
                self.assertTrue(started.wait(2))
                resume = pool.submit(auth.handle, 'resume', {'token': self.account['token']})
                self.assertTrue(resume.result(timeout=1)['ok'])
                # A different writer can revoke a session during password hashing.
                revoked = pool.submit(auth.handle, 'logout', {'token': self.account['token']})
                self.assertTrue(revoked.result(timeout=1)['ok'])
            finally:
                release.set()
            self.assertTrue(login.result()['ok'])

    def test_concurrent_failures_keep_all_attempts(self):
        barrier = threading.Barrier(4)
        def incorrect(*_):
            barrier.wait(timeout=3)
            return b'invalid'
        with patch.object(auth, 'password_hash', incorrect), ThreadPoolExecutor(4) as pool:
            results = list(pool.map(lambda _: auth.handle('login', self.user), range(4)))
        self.assertFalse(any(r['ok'] for r in results))
        with auth.database() as db:
            self.assertEqual(db.execute('SELECT attempts FROM failures').fetchone(), (4,))

    def test_pair_and_race_snapshot_are_readable(self):
        (self.state / 'kart-heats.json').write_text('{"heats":{}}')
        path = backup.create_backup(self.state, self.out)
        with tarfile.open(path) as archive:
            self.assertEqual(json.load(archive.extractfile('world.json')), self.world)
            self.assertEqual(json.load(archive.extractfile('kart-heats.json')), {'heats': {}})
            restored = self.state / 'restored.sqlite3'
            restored.write_bytes(archive.extractfile('accounts.sqlite3').read())
            with sqlite3.connect(restored) as db:
                self.assertEqual(db.execute('SELECT id FROM accounts').fetchone(), (self.account['account_id'],))

    def test_failed_backup_preserves_previous_archive(self):
        previous = backup.create_backup(self.state, self.out)
        contents = previous.read_bytes()
        self.world['characters']['test']['account_id'] = 'absent'
        (self.state / 'world.json').write_text(json.dumps(self.world))
        with self.assertRaises(ValueError):
            backup.create_backup(self.state, self.out)
        (self.state / 'accounts.sqlite3').unlink()
        with self.assertRaises(sqlite3.OperationalError):
            backup.create_backup(self.state, self.out)
        self.assertFalse((self.state / 'accounts.sqlite3').exists())
        self.assertEqual(previous.read_bytes(), contents)
