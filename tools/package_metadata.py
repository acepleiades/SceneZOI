"""Release and compatibility metadata for native mod packages."""
import copy
import hashlib
import json
import re
from pathlib import Path


RELEASE_MODULE = Path('B1/SceneZOI/ReleaseVersion.lua')


def update_container_checksums(manifest, directory, toc):
    """PackageUGC hashes UTF-8 basename|size. Filtering rebuilds these two files."""
    replacements = {}
    for file in (toc, toc.with_suffix('.ucas')):
        relative = file.relative_to(directory).as_posix()
        value = hashlib.md5(f'{file.name}|{file.stat().st_size}'.encode('utf-8')).hexdigest()
        replacements[relative] = relative + '|' + value
    if 'FileChecksums' in manifest:
        manifest['FileChecksums'] = [
            replacements.get(entry.rsplit('|', 1)[0], entry) for entry in manifest['FileChecksums']
        ]


def release_module_source(descriptor):
    version = json.loads(descriptor.read_text(encoding='utf-8-sig')).get('VersionName')
    if not isinstance(version, str) or not re.fullmatch(r'[0-9A-Za-z][0-9A-Za-z._+-]*', version):
        raise ValueError(f'Invalid VersionName in {descriptor}')
    return f'-- Generated from the plugin descriptor by tools/build_catalog.py.\nreturn "{version}"\n'


def apply_dependencies(manifest, metadata, plugin):
    dependencies = metadata.get('dependencies', [])
    if not isinstance(dependencies, list):
        raise ValueError('Mod dependencies must be a list of project names')
    seen = {plugin.casefold()}
    for dependency in dependencies:
        if (not isinstance(dependency, str) or not dependency.strip()
                or dependency != dependency.strip()
                or any(ord(char) < 32 for char in dependency)
                or dependency.casefold() in seen):
            raise ValueError('Invalid, duplicate or self-referencing mod dependency')
        seen.add(dependency.casefold())
    result = copy.deepcopy(manifest)
    result['Dependencies'] = list(dependencies)
    return result


def validate_material_dependencies(hashes, plugin):
    if plugin != 'SceneZOI_93C44199':
        return
    package_root = f'/{plugin.casefold()}/'
    external = []
    for key in ('materialStructureHashes', 'materialCollectionParamGuids', 'materialFunctionInstanceHashes'):
        entries = hashes.get(key, {})
        if not isinstance(entries, dict):
            raise ValueError(f'{plugin} mod_assethash.json must contain an object for {key}')
        external.extend(f'{key}: {path}' for path in sorted(entries)
                        if not path.casefold().startswith(package_root))
    if external:
        raise ValueError(f'{plugin} mod_assethash.json references external materials. '
                         'Remove those references from the source assets and recook: ' + ', '.join(external))
