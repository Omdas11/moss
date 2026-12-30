# Moss 2.1.0 · Phase 1

Moss no longer opens each photo and video to look up file sizes at launch. The Photos header no longer displays a scanning message. Storage, size sorting, size filters and duplicate checks share a single background MediaStore query per library snapshot. A manual duplicate check reads only images with matching known sizes. Stop remains available.

Install the ARM64 APK over Moss 2.0.0. Keep the existing installation and its data. The package ID, signing certificate, vault encryption and storage formats are unchanged. Version 1.x remains a separate installation.

The 10,000-item synthetic test measures file requests. Real-phone CPU, battery use, scrolling and migration have not been measured. This release does not include the later UI redesign.
