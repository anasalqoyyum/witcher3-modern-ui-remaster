"""Validate tracked packages and optionally compare freshly generated payloads."""

import argparse
import json
from pathlib import Path
from xml.etree import ElementTree

from migrate_remastered import hash_file, read_strings
from migrate_other_mods import key_hash


ROOT = Path(__file__).resolve().parent.parent


def verify(root: Path, rebuilt_root: Path | None) -> None:
    ids = {}
    keys = {}
    reports = sorted(root.glob('Modern * (Remaster)/migration-report.json'))
    if len(reports) != 3:
        raise ValueError('Expected three packages')
    for report_path in reports:
        package = report_path.parent
        report = json.loads(report_path.read_text())
        for relative, expected in report['output_sha256'].items():
            path = package / relative
            if hash_file(path) != expected:
                raise ValueError(f'Payload hash mismatch: {path}')
        tables = list(package.rglob('*.w3strings'))
        if len(tables) != 17:
            raise ValueError(f'Expected 17 language tables: {package}')
        menu_keys = set()
        for path in package.rglob('*.xml'):
            xml = ElementTree.fromstring(path.read_text(encoding='utf-8'))
            # Menu variables use these attributes for localized captions/descriptions.
            for node in xml.iter():
                for attribute in ('displayName', 'description'):
                    value = node.get(attribute, '')
                    for key in value.split('.'):
                        if key.startswith(('mcn_', 'mln_', 'mqt_')):
                            menu_keys.add(key)
        for path in package.rglob('*.ws'):
            path.read_text(encoding='utf-8')
        for path in tables:
            table = read_strings(path.read_bytes())
            if table.version != 164:
                raise ValueError(f'Expected v164: {path}')
            entries = dict(table.strings)
            lookup = dict(table.keys)
            for key in menu_keys:
                if key_hash(key) not in lookup or lookup[key_hash(key)] not in entries:
                    raise ValueError(f'Missing localized menu key {key}: {path}')
            for identifier, text in table.strings:
                identity = (path.name, identifier)
                if identity in ids and ids[identity] != text:
                    raise ValueError(f'Conflicting localization ID: {identity}')
                ids[identity] = text
            for hashed, identifier in table.keys:
                identity = (path.name, hashed)
                if identity in keys and keys[identity] != identifier:
                    raise ValueError(f'Conflicting lookup hash: {identity}')
                keys[identity] = identifier
        if rebuilt_root:
            rebuilt = rebuilt_root / package.name
            for folder in ('mods', 'bin'):
                expected = {str(p.relative_to(package)): hash_file(p) for p in (package / folder).rglob('*') if p.is_file()}
                actual = {str(p.relative_to(rebuilt)): hash_file(p) for p in (rebuilt / folder).rglob('*') if p.is_file()}
                if actual != expected:
                    raise ValueError(f'Rebuild differs: {package.name}')
        print(f'Verified {package.name}: {len(tables)} languages, {len(menu_keys)} menu keys')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--rebuilt-root', type=Path)
    args = parser.parse_args()
    verify(ROOT, args.rebuilt_root)
