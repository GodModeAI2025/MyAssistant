"""Inspect a LumiPhone .xcarchive locally, without uploading or starting the apps."""
from hashlib import sha256
from pathlib import Path
import plistlib
import subprocess
import struct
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
if int(version[1]) >= 14:
    require(not list(watch.rglob('*.mlmodelc')) and not list(watch.rglob('LumiVoice')), 'voice leaked into watch')
    subprocess.run([sys.executable, str(Path(__file__).with_name('prepare-voice.py')),
                    '--bundle', str(phone / 'LumiVoice')], check=True)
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
if version[0] != '0.3.0' or int(version[1]) >= 12:
    for bundle, source, key in [
        (watch, 'Lumi', 'NSMicrophoneUsageDescription'),
        (phone, 'Phone', 'NSSpeechRecognitionUsageDescription'),
        (phone, 'Phone', 'NSMicrophoneUsageDescription'),
    ]:
        expected = plistlib.loads((root / 'Config' / (source + '.plist')).read_bytes()).get(key)
        actual = plistlib.loads((bundle / 'Info.plist').read_bytes()).get(key)
        require(expected and actual == expected, 'missing or stale ' + key)
    print('Watch microphone, iPhone microphone and speech permission descriptions verified')
    executable = (phone / 'LumiPhone').read_bytes()
    require(all(marker not in executable for marker in
                [b'LUMI_PHONE_LAYOUT', b'LUMI_SILENT', b'LUMI_FORCE_COMPACT']),
            'simulator voice control in iPhone release')
    require(b'ggml' in executable and b'nobodywho' in executable.lower(),
            'iPhone inference engine missing')
    print('iPhone local engine present without simulator controls')
elif version == ('0.3.0', '11'):
    # This version only received speech from the Watch.
    for bundle, key in [(watch, 'NSMicrophoneUsageDescription'), (phone, 'NSSpeechRecognitionUsageDescription')]:
        require(plistlib.loads((bundle / 'Info.plist').read_bytes()).get(key), 'missing ' + key)
if version[0] == '0.3.0' and int(version[1]) <= 10:
    for folder, extension, count in [('Characters', 'png', 173), ('Shake', 'jpg', 462)]:
        resources = list((watch / folder).rglob('*.' + extension))
        require(len(resources) == count, 'unexpected frame count in ' + folder)
        for frame in resources:
            original = root / 'Resources' / frame.relative_to(watch)
            require(digest(original) == digest(frame), 'modified frame ' + str(frame.relative_to(watch)))
        print(f'{folder}: {count} original frames')
else:
    counts = dict(build=93, read=81, write=84, think=74, joy=74, count=74, shake=576)
    if int(version[1]) >= 14:
        counts = {name: n + (0 if name == 'shake' else 16) for name, n in counts.items()}
    require(not (watch / 'MotionExtra').exists(), 'iPhone drawings included on Watch')
    for bundle in (watch, phone):
        for folder, extension, count in [('Characters', 'png', 29), ('Shake', 'mp3', 2)]:
            resources = [item for item in (bundle / folder).rglob('*') if item.is_file()]
            require(len(resources) == count, 'unexpected resources in ' + folder)
            for item in resources:
                relative = item.relative_to(bundle)
                require(item.suffix == '.' + extension, 'wrong extension in ' + folder)
                require(digest(root / 'Resources' / relative) ==
                        digest(root / 'Resources/Runtime' / relative) == digest(item),
                        'modified resource ' + str(relative))
        for folder in (['Motion', 'MotionExtra'] if bundle == phone else ['Motion']):
            tracks = list((bundle / folder).rglob('*.lumi'))
            require(len(tracks) == 14, 'wrong number of tracks in ' + folder)
            for animal in ['bird', 'squirrel']:
                for name, count in counts.items():
                    path = Path(folder) / animal / (name + '.lumi')
                    item = bundle / path
                    require(item.is_file() and digest(item) == digest(root / 'Resources' / path),
                            'missing or stale track ' + str(path))
                    data = item.read_bytes()
                    require(data[:8] == struct.pack('<4sI', b'LM02', count), 'track header ' + str(path))
                    offsets = struct.unpack_from(f'<{count+1}I', data, 8)
                    require(offsets[0] == 8 + 4*(count+1) and offsets[-1] == len(data), 'track length')
                    frames = set()
                    for start, end in zip(offsets, offsets[1:]):
                        require(start + 16 < end <= len(data), 'track index')
                        size = struct.unpack_from('<I', data, start)[0]
                        split = start + 4 + size
                        require(data[start+4:start+6] == bytes.fromhex('ffd8') and split <= end, 'color channel')
                        require((name == 'shake' and split == end) or
                                (name != 'shake' and data[split:split+2] == bytes.fromhex('ffd8')), 'coverage channel')
                        frames.add(sha256(data[start:end]).digest())
                    require(len(frames) == count, 'repeated drawing in ' + str(path))
            print(f'{bundle.name} {folder}: {2 * sum(counts.values())} verified frames')
        binary = (bundle / bundle.stem).read_bytes()
        require(b'LUMI_MOTION_TRACE' not in binary and b'LUMI_MOTION_BENCH' not in binary
                and b'LUMI_MOTION_CHAIN' not in binary,
                'debug trace in production')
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
require(b'LUMI_SILENT' not in watch_binary and b'sampleListening' not in watch_binary
        and b'listenLayout' not in watch_binary and b'manualLayout' not in watch_binary
        and b'failureLayout' not in watch_binary and b'startingLayout' not in watch_binary
        and b'sentenceLayout' not in watch_binary and b'oneWayLayout' not in watch_binary
        and b'pairLayout' not in watch_binary and b'pairBlockedLayout' not in watch_binary,
        'debug controls in production')
print('Archive check passed')
