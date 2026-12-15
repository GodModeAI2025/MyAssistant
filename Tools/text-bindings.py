"""Reproduce Lumi's local Swift bindings from NobodyWho Swift v7.0.0.

Run with the path to the release's generated/nobodywho.swift as argument.
The SHA pin makes the one-based declaration ranges specific to that snapshot.
"""
from hashlib import sha256
from pathlib import Path
import re
import sys

source = Path(sys.argv[1]).read_bytes()
expected = "88b245ca1f3973321baaa38c56a4db0b74e30c6228e9dba9f8b133dba1054a65"
if sha256(source).hexdigest() != expected:
    sys.exit("Wrong input: expected the original v7.0.0 Swift bindings")
omitted = [
    (1917, 2426),  # speech recognizer, its stream and speech synthesizer
    (2779, 2989),  # voice activity detector
    (4038, 4130),  # speech synthesis options
    (4670, 4758),  # voice activity event
    (5871, 5916),  # speech model and detector loaders
]
body = "\n".join(line.rstrip() for number, line in enumerate(source.decode().splitlines(), 1)
                 if not any(start <= number <= end for start, end in omitted))
# Keep the entire version check and all checksums for exposed declarations.
body = re.sub(r"    if \(uniffi_nobodywho_uniffi_checksum_.*(?:speech|voiceactivity|voice_activity).*?\n"
              r"        return InitializationResult.apiChecksumMismatch\n    \}\n", "", body)
body = re.sub(r"\n{4,}", "\n\n\n", body)
notice = """// Modified for Lumi. EUPL-1.2. Generated from NobodyWho Swift 7.0.0.
// Exclude unused speech APIs and compile only where the native library exists.
// Reproduce with Tools/text-bindings.py. Do not edit by hand.
#if arch(arm64)
"""
target = Path(__file__).resolve().parents[1] / "Vendor/NobodyWho/generated/nobodywho.swift"
target.write_text(notice + body.rstrip() + "\n#endif\n")
print(sha256(target.read_bytes()).hexdigest())
