#!/usr/bin/env python3
"""Download the promoted public pack and verify its signature, bytes and installer routes."""
import argparse
import datetime
import hashlib
import http.client
import json
import os
import ssl
import subprocess
import tempfile
import time
import urllib.error
import urllib.request
from base64 import b64decode
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BASE = 'https://47.119.37.251/tutuworld/'


def request(url, context, offset=0):
    headers = {'Cache-Control': 'no-cache', 'Accept-Encoding': 'identity'}
    if offset:
        headers['Range'] = f'bytes={offset}-'
    return urllib.request.urlopen(
        urllib.request.Request(url, headers=headers),
        context=context, timeout=50)


def hash_stream(source):
    digest = hashlib.sha256()
    size = 0
    for chunk in iter(lambda: source.read(1024 * 1024), b''):
        digest.update(chunk)
        size += len(chunk)
    return size, digest.hexdigest()


def download(url, expected_url, expected_size, context, destination=None):
    """Resume interrupted transfers before the caller checks the complete artifact digest."""
    size = 0
    digest = hashlib.sha256()
    for attempt in range(5):
        try:
            with request(url, context, size) as response:
                if response.geturl() != expected_url:
                    raise ValueError('Unexpected public release URL: ' + response.geturl())
                if response.status == 206 and size:
                    expected_range = f'bytes {size}-{expected_size - 1}/{expected_size}'
                    if response.headers.get('Content-Range') != expected_range:
                        raise ValueError('The resumed download returned the wrong range')
                elif response.status == 200:
                    size, digest = 0, hashlib.sha256()
                    if destination is not None:
                        destination.seek(0)
                        destination.truncate()
                else:
                    raise ValueError(f'Unexpected HTTP status {response.status}')
                if int(response.headers['Content-Length']) != expected_size - size:
                    raise ValueError('The advertised size differs from the release artifact')
                for chunk in iter(lambda: response.read(1024 * 1024), b''):
                    if destination is not None:
                        destination.write(chunk)
                    digest.update(chunk)
                    size += len(chunk)
            if size == expected_size:
                return size, digest.hexdigest()
            raise ConnectionError(f'Incomplete public download at {size} of {expected_size} bytes')
        except (OSError, http.client.HTTPException) as error:
            if isinstance(error, urllib.error.HTTPError) and error.code not in (408, 429, 500, 502, 503, 504):
                raise
            if attempt == 4:
                raise
            print(f'{expected_url} at byte {size}: {error}. Retrying.', flush=True)
            time.sleep(2 ** attempt)


def verify(release, destination):
    context = ssl.create_default_context(cafile=str(ROOT / 'config/network_ca.pem'))
    with request(BASE + 'health', context) as response:
        health = json.load(response)
    with request(BASE + 'manifest.json', context) as response:
        envelope_bytes = response.read()
    if envelope_bytes != (release / 'manifest.json').read_bytes():
        raise ValueError('The public root and the selected local release have different manifests')
    envelope = json.loads(envelope_bytes)
    payload = envelope['payload'].encode('utf-8')
    with tempfile.TemporaryDirectory() as directory:
        signature = Path(directory) / 'signature'
        signature.write_bytes(b64decode(envelope['signature'], validate=True))
        subprocess.run(['openssl', 'dgst', '-sha256', '-verify', str(ROOT / 'config/release_public.pem'),
                        '-signature', str(signature)], input=payload, check=True)
    manifest = json.loads(payload)
    if not health.get('ok') or (health['version'], health['build']) != (manifest['version'], manifest['build']):
        raise ValueError('The world service and signed root report different versions')
    pack = manifest['pack']
    expected_folder = BASE + 'releases/' + release.name + '/'
    if pack['url'] != expected_folder + 'city.pck':
        raise ValueError('The signed pack URL does not match this immutable release')
    destination.parent.mkdir(parents=True, exist_ok=True)
    temp_path = None
    try:
        with tempfile.NamedTemporaryFile(dir=destination.parent, delete=False) as partial:
            temp_path = Path(partial.name)
            size, digest = download(pack['url'], pack['url'], pack['bytes'], context, partial)
        if (size, digest) != (pack['bytes'], pack['sha256']):
            raise ValueError('Downloaded game pack failed its signed size or SHA-256')
        os.replace(temp_path, destination)
    finally:
        if temp_path is not None:
            temp_path.unlink(missing_ok=True)
    installers = {}
    for system, name in [('windows', 'TutuWorld-Windows.zip'), ('macos', 'TutuWorld-macOS.zip')]:
        url = expected_folder + name
        local_path = release / name
        remote_bytes = download(BASE + 'download?platform=' + system, url, local_path.stat().st_size, context)
        with local_path.open('rb') as local:
            if remote_bytes != hash_stream(local):
                raise ValueError('The full public installer differs from the tested artifact for ' + system)
        installers[system] = {'url': url, 'bytes': remote_bytes[0], 'sha256': remote_bytes[1]}
    return {'health': health, 'manifest_sha256': hashlib.sha256(envelope_bytes).hexdigest(),
            'payload_signature_verified': True, 'city': {'download': pack['url'], 'sha256': digest, 'bytes': size},
            'installers': installers, 'completed_utc': datetime.datetime.now(datetime.timezone.utc).isoformat(timespec='seconds')}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('release', type=Path, help='Local immutable release folder')
    parser.add_argument('destination', type=Path, help='Where to keep the verified public PCK')
    parser.add_argument('--report', type=Path, help='Write the public verification record as JSON')
    args = parser.parse_args()
    result = verify(args.release.resolve(), args.destination.resolve())
    data = json.dumps(result, ensure_ascii=False, indent=2) + '\n'
    if args.report:
        args.report.parent.mkdir(parents=True, exist_ok=True)
        args.report.write_text(data, encoding='utf-8')
    print(data, end='')
