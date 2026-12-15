# NobodyWho für Lumi

Lumi bindet [NobodyWho Swift 7.0.0](https://github.com/nobodywho-ooo/nobodywho-swift/tree/7.0.0) als lokales Swift-Paket ein. Watch und iPhone verlinken das Paket. Auf dem iPhone springt LFM2.5 ein, falls Apple Intelligence für Deutsch fehlt. [LICENSE](LICENSE) enthält die EUPL 1.2.

## Herkunft

- Die Datei `generated/nobodywho.swift` stammt aus dem [Swift-Repository](https://github.com/nobodywho-ooo/nobodywho-swift/tree/5dc0de5e55e14c429a6abc00d45368710c7af9f3).
- Die statischen Bibliotheken und Header stammen aus dem [nativen Release-Archiv](https://github.com/nobodywho-ooo/nobodywho/releases/download/nobodywho-swift-v7.0.0/NobodyWhoNative.xcframework.zip). Der zugehörige [Quellcode](https://github.com/nobodywho-ooo/nobodywho/tree/nobodywho-swift-v7.0.0) ist mit derselben Version markiert. Im Checkout liegen nur die Header. Vor dem ersten Build führt man im Projektordner `bash Tools/prepare.sh` aus.
- Das lokale Manifest bindet die identischen C-Header für Watch, iPhone und beide Simulatoren als Systembibliothek ein. Das [Anpassungsskript](../../Tools/text-bindings.py) entfernt die nicht verwendeten Schnittstellen für Spracherkennung, Sprachsynthese und Sprachaktivität samt zugehörigen Prüfungen. Es ergänzt `#if arch(arm64)`. Die Versionsprüfung sowie alle API-Prüfsummen für die verbleibenden Schnittstellen bleiben erhalten. Die Xcode-Build-Einstellungen in [project.yml](../../project.yml) wählen die passende native Bibliothek je nach SDK. Auf arm64_32 werden weder Bindings noch native Bibliothek verwendet. SwiftSyntax, das Makro-Plug-in und die höhere Swift-Komfortschicht werden nicht benötigt. Im XCFramework sind nur die Verzeichnisse für ARM64-Watch und ARM64-Watch-Simulator und die zugehörigen Einträge in `Info.plist` enthalten.
- [prepare.sh](../../Tools/prepare.sh) prüft die Originaldateien und lässt sie unverändert. [prepare-cpu.sh](../../Tools/prepare-cpu.sh) baut daraus für die Watch, ihren Simulator und den optionalen Mac-Test je eine Bibliothek `libnobodywho_mapped.a`. Release-Builds der Watch verwenden zusätzlich die Variante `libnobodywho_text.a` ohne das vorverlinkte ONNX-Objekt `prelinked_objects.o`. Damit entfallen statische Initialisierer ungenutzter Sprachkomponenten. Die eingebaute Gesprächsfunktion arbeitet mit Apples Systemstimmen und der lokalen iPhone-Spracherkennung.
- Die Modelldatei liegt als Ressource in der iPhone-App. Nach einmaliger Installation auf der Watch nutzt NobodyWho die geprüfte GGUF-Datei auf der Uhr. Ihre Herkunft und Prüfsumme stehen in [NOTICE.txt](../../Resources/WatchModel/NOTICE.txt).

Die iPhone-App nutzt die beiden unveränderten iOS-Bibliotheken aus demselben geprüften Release. Die Vorbereitung legt sie unter `Vendor/NobodyWho/iOS/` ab. Deren C-Header sind identisch mit der Watch-Fassung. Im Betrieb liest der Inferenzcode die Modelldatei direkt aus dem App-Paket. Es wird keine zweite Kopie auf dem iPhone angelegt.

## Arbeitsspeicher auf der Uhr

Für den CPU-Betrieb verwenden wir die unveränderte Datei `ggml-cpu.cpp` aus exakt der im Release referenzierten Version. Beim Kompilieren dieser Registrierungseinheit entfällt `GGML_USE_CPU_REPACK`. So können die Q4_0-Gewichte im ursprünglichen Dateiformat über eine Speicherabbildung gelesen werden. Das spart eine zusätzliche Kopie im Arbeitsspeicher. Auf dem Mac kostete das bei bereits geladenem Modell etwas Rechenzeit. Die Gewichte und alle anderen verwendeten Objektdateien bleiben unverändert.

Die Versionskette lässt sich über [Cargo.lock](https://github.com/nobodywho-ooo/nobodywho/blob/nobodywho-swift-v7.0.0/nobodywho/Cargo.lock), das [llama-cpp-rs-Submodul](https://github.com/utilityai/llama-cpp-rs/tree/9c3b094c193a9376dbab40ae5356449df679dfef/llama-cpp-sys-2) und [ggml-cpu.cpp](https://github.com/ggml-org/llama.cpp/blob/1579b02545274244eb159d204218d8dfab37baf0/ggml/src/ggml-cpu/ggml-cpu.cpp) nachvollziehen. Das Skript vergleicht die exportierten CPU-Symbole sowie alle ggml-Abhängigkeiten mit dem Original und prüft das eingefügte Objekt nach dem Archivieren byteweise. Die [Lizenzhinweise](../../Resources/WatchModel/NOTICE.txt) enthalten auch die MIT-Lizenz von ggml.

## SHA-256

| Datei | SHA-256 |
| --- | --- |
| Vollständiges Release-Archiv laut Upstream-Manifest | `83de5b23839f13a9f2b24213fd1fd3ad8ff3e4a58879c92d108e3d1314be031a` |
| llama.cpp-Quellarchiv zum Commit `1579b02` | `4dbb399c78926173db017bf6305c2293193d6701def327ecb886790ec8016862` |
| `generated/nobodywho.swift` im Projekt | `c39f371c876d2657926dc7133e92d449a76cf76e4d3bc0a3dbd60130406d3d88` |
| Unveränderte Swift-Datei des Releases | `88b245ca1f3973321baaa38c56a4db0b74e30c6228e9dba9f8b133dba1054a65` |
| `ios-arm64/libnobodywho_uniffi.a` | `a96dede7285da54e29e268baa17ff5a6d5f3d44789761cfcb2088b3f23e189ac` |
| `ios-arm64-simulator/libnobodywho_uniffi.a` | `503eaa5d57dd6ed6e5cea6ff6ad6c837296f3c63065618956c08c68a68cb35e3` |
| `watchos-arm64/libnobodywho_uniffi.a` | `c53881f1a4e254d5b70e30a9987097de4fb7bd34a5cc598e08d53ec2269fce39` |
| `watchos-arm64-simulator/libnobodywho_uniffi.a` | `dfd9b1cc1bfbe7762add988c89d67044f91b76dab6c7daf26c7f1d7f038f07eb` |

Beim Aktualisieren der Engine die Bindings und die nativen Bibliotheken gemeinsam aus demselben Release übernehmen. Die Xcode-Build-Phase lädt keine Dateien. Den optionalen macOS-Modelltest bereitet `bash Tools/prepare.sh --with-mac` vor.
