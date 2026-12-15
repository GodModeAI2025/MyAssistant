"""Inspect a LumiPhone .xcarchive locally, without uploading or starting the apps."""
from hashlib import sha256
from pathlib import Path
import plistlib
import subprocess
import sys


def require(result, reason):
    if not result:
        sys.exit("Archive check failed: " + reason)


def digest(path):
    checksum = sha256()
    with path.open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 512), b''):
            checksum.update(chunk)
    return checksum.hexdigest()


def inspect(app, expected):
    with (app / 'Info.plist').open('rb') as stream:
        metadata = plistlib.load(stream)
    executable = app / metadata['CFBundleExecutable']
    architectures = subprocess.check_output(['lipo', '-archs', executable], text=True).split()
    version = (metadata['CFBundleShortVersionString'], metadata['CFBundleVersion'])
    require(set(architectures) == expected, str(executable) + ' has ' + str(architectures))
    print(app.name, *version, *architectures)
    return metadata['CFBundleIdentifier'], version


if len(sys.argv) != 2:
    sys.exit('Usage: python3 Tools/check-archive.py <archive.xcarchive>')
applications = Path(sys.argv[1]) / 'Products/Applications'
phone = applications / 'LumiPhone.app'
watch = phone / 'Watch/Lumi.app'
widget = watch / 'PlugIns/LumiWidget.appex'
require(list(applications.glob('*.app')) == [phone], 'expected a single iPhone application')
subprocess.run(['codesign', '--verify', '--strict', '--deep', phone], check=True)
phone_id, version = inspect(phone, {'arm64'})
watch_id, watch_version = inspect(watch, {'arm64', 'arm64_32'})
widget_id, widget_version = inspect(widget, {'arm64', 'arm64_32'})
require(version == watch_version == widget_version, 'mismatched versions')
require(watch_id.startswith(phone_id + '.') and widget_id.startswith(watch_id + '.'), 'bundle identifiers')
require(plistlib.loads((watch / 'Info.plist').read_bytes())['WKCompanionAppBundleIdentifier'] == phone_id,
        'mismatched companion')
files = [file for file in watch.rglob('*') if file.is_file()]
total = sum(file.stat().st_size for file in files)
print(f'Watch before thinning: {total:,} bytes')
# Conservative target. Apple evaluates each device-specific variant after thinning.
require(total < 75_000_000, 'inspect watchOS size before uploading')
# Repacking weight tensors on startup consumes scarce writable memory on watchOS.
watch_binary = (watch / 'Lumi').read_bytes()
require(b'\x00CPU_REPACK\x00' not in watch_binary and b'\x00REPACK\x00' not in watch_binary,
        'unexpected CPU repacking in this watch binary')
print('CPU repack markers absent')
models = list(phone.rglob('*.gguf'))
require(len(models) == 1 and models[0].parent == phone / 'WatchModel', 'GGUF must be on the iPhone only')
require(digest(models[0]) == '3d10b6ab8fc91a919534b9558e266255aca0bbc7f6d015963599aa9e74e05b1d', 'model SHA-256')
root = Path(__file__).resolve().parents[1]
for folder, extension, count in [('Characters', 'png', 173), ('Shake', 'jpg', 462)]:
    resources = list((watch / folder).rglob('*.' + extension))
    require(len(resources) == count, 'unexpected frame count in ' + folder)
    for frame in resources:
        original = root / 'Resources' / frame.relative_to(watch)
        require(digest(original) == digest(frame), 'modified frame ' + str(frame.relative_to(watch)))
    print(f'{folder}: {count} original frames')
for name in ['NOTICE.txt', 'LFM-1.0.txt', 'NobodyWho-EUPL-1.2.txt']:
    require((watch / name).is_file() and (phone / 'WatchModel' / name).is_file(), 'missing ' + name)
    require(digest(watch / name) == digest(phone / 'WatchModel' / name) ==
            digest(root / 'Resources/WatchModel' / name), 'mismatched license or notice ' + name)
for bundle, source in [(phone, 'Phone'), (watch, 'Watch')]:
    path = bundle / 'PrivacyInfo.xcprivacy'
    require(path.is_file(), 'missing privacy manifest')
    manifest = plistlib.loads(path.read_bytes())
    require(manifest.get('NSPrivacyTracking') is False, 'unexpected tracking')
    if version[0] != '0.3.0' or int(version[-1]) >= 9:
        require(manifest == plistlib.loads((root / source / path.name).read_bytes()), 'stale privacy manifest')
        disclosures = manifest['NSPrivacyCollectedDataTypes']
        expected = {'NSPrivacyCollectedDataType' + key for key in ('AudioData', 'OtherUserContent', 'UserID')}
        require(expected <= {item.get('NSPrivacyCollectedDataType') for item in disclosures},
                'missing optional cloud disclosures')
        require(all(item.get('NSPrivacyCollectedDataTypeTracking') is False for item in disclosures),
                'unexpected tracking use')
require(b'LUMI_SILENT' not in watch_binary and b'sampleListening' not in watch_binary,
        'debug controls in production')
print('Archive check passed')
