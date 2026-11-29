# ObjectBox mdb 模型

这里的 `note_mdb_model.dart` / `note_mdb.g.dart` 是从中育云笔记 APK 的
`com.zykj.blackboard.core.data.dao.AbstractC8355a` 提取出的 ObjectBox 模型生成的：

- 24 个实体的 entity id/uid、property id/uid、flags、index uid 与客户端一致；
- 关系属性（如 `PageEntity.recordEntityId`、`TouchEventEntity.recordId`）和
  `ToMany` 关系（如 `TouchRecordEntity.touchEventList`）也与客户端一致。

`objectbox-model.json` 是该模型的源描述。生成时使用 ObjectBox Dart 5.3.2 +
`objectbox_generator` 5.x（不在本工程 dev_dependencies 中，避免和
`pointycastle` 3.x 冲突），生成后再把 `MoveConfigEntity` 的 `lastPropertyId`
从 8 补到 Android 的 `9:1162392463661187332`；否则打开客户端已有 mdb 会因
“DB's last property ID 9 is higher than incoming 8” 失败。这个补丁只影响模型元数据，
不会新增属性。

Windows 原生库放在 `third_party/objectbox/lib`，`windows/CMakeLists.txt` 通过
`FETCHCONTENT_SOURCE_DIR_OBJECTBOX-DOWNLOAD` 指向它，避免构建时访问 GitHub。
测试 `test/note_mdb_export_test.dart` 会把同一份 DLL 复制到临时工作目录的
`lib/` 下加载，不污染工程目录。
