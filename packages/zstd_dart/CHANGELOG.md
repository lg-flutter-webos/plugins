## 1.0.0

* Initial release.
* webOS platform implementation of `zstd_dart` — Zstandard compression and decompression.
* Loads `/usr/lib/libzstd.so.1` from the webOS TV system library; falls back to bundled compiled library.
* Supports `ZstdCodec`, `ZstdStreamEncoder`, `ZstdStreamDecoder`, `ZstdVersion`.
