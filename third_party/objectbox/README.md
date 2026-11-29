Vendored ObjectBox C 5.3.2 Windows x64 SDK.

Source: https://github.com/objectbox/objectbox-c/releases/download/v5.3.2/objectbox-windows-x64.zip

Only `lib/objectbox.dll` and `lib/objectbox.lib` are kept. They are used by
`objectbox_flutter_libs` through `FETCHCONTENT_SOURCE_DIR_OBJECTBOX-DOWNLOAD`
in `windows/CMakeLists.txt`, so a Windows build does not need network access
to GitHub for ObjectBox.
