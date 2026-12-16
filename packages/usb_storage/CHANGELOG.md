# Changelog

## 1.0.0

* Initial release.
* Enumerate mounted USB volumes via `/proc/mounts`.
* Report filesystem type, total/free/available bytes via `statvfs()`.
* Stream USB insert/remove events via `libudev`.
