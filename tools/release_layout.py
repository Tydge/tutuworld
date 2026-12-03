"""Immutable artifact directory for a displayed game version and its numeric build."""
import re


def release_directory(version: str, build: int) -> str:
    if not re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+', version) or build < 1:
        raise ValueError('Invalid game version or build')
    # The already-published releases through build 21 use the displayed version.
    return version if build <= 21 else f'{version}-build{build}'
