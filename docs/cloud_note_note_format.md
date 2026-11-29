# 中育云笔记（com.friday.cloudsnote）笔记文件格式说明

本文说明 Android 端「中育云笔记」（包名 `com.friday.cloudsnote`）导出的单篇笔记在磁盘上的实际格式，
重点解释它为什么会有**两套并存的存储布局**，以及本项目如何读取。

> 结论先行：两套布局保存的是**同一套页面数据模型**（`PageSnapshot` + `Header` + 一批 Source 记录），
> 区别只在「这些 protobuf 消息放在哪里」：
>
> - **记录文件布局（legacy）**：每个 Source 记录一个独立 `.bin` 文件，`router.bin` 当索引，`header.bin` 存页面设置；
> - **ObjectBox 布局（page_mdb）**：一个版本目录共用一个 ObjectBox 数据库 `page_mdb/data.mdb`，
>   页面、Header、Source 记录都按实体/关系存进这个 LMDB 文件。
>
> 两套布局可以出现在**同一篇笔记的不同历史版本**里，甚至同一版本同时保留两份（迁移期双写）。
> 判断一篇笔记用哪种布局，看该版本目录下有没有 `page_mdb/data.mdb` 和页面目录下有没有 `router.bin`。

---

## 目录

1. [名词与范围](#1-名词与范围)
2. [目录结构](#2-目录结构)
3. [公共数据模型：snapshot.bin](#3-公共数据模型snapshotbin)
4. [公共数据模型：页面设置 Header](#4-公共数据模型页面设置-header)
5. [布局 A：记录文件（legacy）](#5-布局-a记录文件legacy)
6. [布局 B：ObjectBox 数据库（page_mdb）](#6-布局-bobjectbox-数据库page_mdb)
7. [两种布局的对应关系](#7-两种布局的对应关系)
8. [为什么会有两种格式](#8-为什么会有两种格式)
9. [本项目的读取策略](#9-本项目的读取策略)
10. [如何检查一篇笔记](#10-如何检查一篇笔记)
11. [未确认项与注意事项](#11-未确认项与注意事项)
12. [附录：样本统计与字段速查](#12-附录样本统计与字段速查)

---

## 1. 名词与范围

| 名词 | 含义 |
| --- | --- |
| 笔记（note） | 云端的一个笔记节点，本地对应一个 `<fileId>` 目录，例如 `b1c662c9c57747e6b92a9392ff6fa44f` |
| 版本（version） | 每次保存产生一个以毫秒时间戳命名的目录，例如 `1794379736028`；同一笔记可有几十个版本 |
| 页面（page） | 版本目录下的一个 UUID 目录（少数导出用非 UUID 名），内含该页的 `snapshot.bin`、`screenshot.png` 等 |
| GraphSnapshot | 一页的矢量内容树（笔迹、文字、图片、几何图形等） |
| Source | GraphSnapshot 节点引用的实际数据（触摸点、文字内容、图片文件名、矩阵序列等） |
| Header | 页面设置（画布尺寸、背景色、网格线、可移动纸张配置） |
| legacy / 记录文件布局 | 每个 Source 存成独立 protobuf 文件，`router.bin` + `header.bin` 配套 |
| page_mdb / ObjectBox 布局 | 一个版本一个 ObjectBox（LMDB）数据库，页面和 Source 以实体形式存放 |

本文只讨论 Android 客户端保存到磁盘的「原生格式」。它和应用里另一套 ZIP/黑白板（`board`）格式无关，
后者是工具箱自身早期功能使用的格式。

---

## 2. 目录结构

### 2.1 本地缓存根目录

应用把 Android 的外部存储路径镜像到桌面端缓存目录，单篇笔记的根目录形如：

```text
%APPDATA%\org.zykj\zhongyu_toolbox\note\filesystem\storage\emulated\0\
  Android\data\com.friday.cloudsnote\userNote\<userId>\note\<fileId>\
```

其中 `<userId>` 是云端用户编号（本机样本为 `30875`）。

### 2.2 笔记目录树

```text
<fileId>/
  .cloud_note_resource_index.json        # 工具箱写入：API 页序号 ↔ 版本目录 映射
  1794379736028/                         # 版本目录（毫秒时间戳）
    0dafcde3-.../                        # 页面目录（UUID）
      snapshot.bin                       # 页面矢量快照（两种布局共用）
      screenshot.png                     # 客户端渲染的整页截图（两种布局共用）
      header.bin                         # legacy：Header protobuf
      router.bin                         # legacy：记录文件索引
      235106d5-..._touch.bin             # legacy：触摸笔迹记录
      8b18e5a6-..._text.bin              # legacy：文字记录
      138ec342-..._geometry.bin          # legacy：几何图形记录
      962699e6-..._file.bin              # legacy：图片等文件记录
      afc238a9-..._matrix.bin            # legacy：矩阵/变换序列
      4912af7d-..._command.bin           # legacy：编辑命令回放
      cb294d6c-..._audio.bin             # legacy：音频记录
    page_mdb/                            # ObjectBox：一个版本一个库
      data.mdb
      lock.mdb
    res/
      image/                             # 图片资源（jpg/png/webp），版本内共享
  1786960342207/                         # 下一个版本（同级）
```

关键点：

| 路径 | 所在层级 | 用途 | 属于 |
| --- | --- | --- | --- |
| `snapshot.bin` | 页面 | 矢量内容树 | 两种布局共用 |
| `screenshot.png` | 页面 | 整页截图，用于预览/校验/回退 | 两种布局共用 |
| `header.bin` | 页面 | 页面设置 | legacy |
| `router.bin` | 页面 | Source 记录索引 | legacy |
| `<uuid>_*.bin` | 页面 | 各类 Source 记录 | legacy |
| `page_mdb/data.mdb` | 版本 | ObjectBox 数据库（页面 + Header + Source） | page_mdb |
| `page_mdb/lock.mdb` | 版本 | LMDB 锁文件 | page_mdb |
| `res/image/*` | 版本 | 图片实体文件 | 两种布局共用 |

> 注意 `page_mdb` 和 `res` 在**版本目录**下，不在页面目录下；一个版本里如果有多个页面目录，它们共享同一个数据库。
> 本机 26 个含数据库的版本样本中，每个 `data.mdb` 恰好只有 1 个 `PageEntity`，但表结构本身支持多页。

### 2.3 三种实际形态

同一批样本中同时存在以下三种形态：

```text
纯 legacy（b1c662c9，17 个版本）             纯 ObjectBox（7bb9ab8a，7 个版本）
<version>/<page>/snapshot.bin                 <version>/<page>/snapshot.bin
<version>/<page>/screenshot.png               <version>/<page>/screenshot.png
<version>/<page>/header.bin                   <version>/page_mdb/data.mdb
<version>/<page>/router.bin                   <version>/page_mdb/lock.mdb
<version>/<page>/<uuid>_touch.bin             <version>/res/image/*
...                                           ...
<version>/res/image/*

混合（3ec9e141 的 1780226155957 版本，两种文件同时存在）
<version>/<page>/header.bin + router.bin + <uuid>_*.bin
<version>/page_mdb/data.mdb + lock.mdb
<version>/res/image/*
```

---

## 3. 公共数据模型：snapshot.bin

`snapshot.bin` 是 protobuf 消息 **`PageSnapshot`**（老版本客户端里的类名是 `EzyPageSnapshot`），
两种布局完全一致。

### 3.1 顶层消息

| 字段号 | 字段 | 类型 | 说明 |
| --- | --- | --- | --- |
| 1 | `cameraMatrix` | `Matrix` | 相机/视口矩阵（渲染静态内容时通常不需要） |
| 2 | `graphSnapshot` | `PageSnapshot.GraphSnapshot` | 页面内容树根节点 |

### 3.2 GraphSnapshot（内容树节点）

| 字段号 | 字段 | 类型 | 说明 |
| --- | --- | --- | --- |
| 1 | `id` | string | 图元 UUID |
| 2 | `graphEnum` | `GraphEnum` | 图元类型，见下表 |
| 3 | `outRect` | `RectF` | 图元局部矩形（left/top/right/bottom，float） |
| 4 | `matrix` | `Matrix` | 图元变换矩阵（**已包含父级编辑结果**，渲染时不要重复叠加父矩阵） |
| 5 | `childGraph` | repeated `GraphSnapshot` | 子图元 |
| 6 | `sourceFileName` | string | 引用的 Source 记录名（legacy 是文件名，ObjectBox 是 `fileName` 列） |
| 7 | `sourceId` | int32 | 在该 Source 记录 repeated 列表中的下标 |
| 8 | `backgroundColor` | int32 | 图元自身背景色（ARGB，0 表示无） |
| 9 | `paint` | `Paint` | 画笔（宽、色、虚线、文字大小等） |
| 10 | `content` | string | 文本内容（文字节点可直接内嵌） |
| 11 | `pointList` | repeated `PointF` | 点集（笔迹/多边形兜底数据） |
| 12 | `filePath` | string | 图片文件路径/文件名 |

`GraphEnum` 取值（来自客户端 protobuf 枚举）：

| 值 | 枚举名 | 渲染含义 |
| --- | --- | --- |
| 0 | `BOUNDED_CONTAINER_GRAPH` | 页面边界容器（outRect 可能是 ±Float.MAX_VALUE 哨兵） |
| 1 | `GROUP_GRAPH` | 分组容器，本身不画，画子节点 |
| 2 | `IMAGE_GRAPH` | 图片 |
| 3 | `STROKE_GRAPH` | 自由笔迹（二次贝塞尔平滑） |
| 4 | `BEELINE_STROKE_GRAPH` | 直线笔迹 |
| 5 | `TEXT_GRAPH` | 文字 |
| 6 | `GEOMETRY_GRAPH` | 几何图形（椭圆/多边形） |

`GeometryEnum`：`0 = OVAL`，`1 = POLYGON`；
`BackgroundLineTypeEnum`：`0 = HORIZONTAL`（只画横线），`1 = STAGGERED`（横线 + 竖线网格）。

### 3.3 Paint / Matrix / 基础类型

`Paint`：

| 字段号 | 字段 | 类型 | 说明 |
| --- | --- | --- | --- |
| 1 | `width` | float | 笔宽/线宽 |
| 2 | `color` | int32 | ARGB 颜色 |
| 3 | `spacing` | float | 虚线间隔 |
| 4 | `itemLength` | float | 虚线实线段长度 |
| 5 | `style` | int32 | 0 填充、1 描边、2 填充+描边（渲染器按填充+描边近似） |
| 6 | `textSize` | float | 文字字号 |

`Matrix`（Android `Matrix` 的 9 个值 + eventTime，本项目按列主序展开为 4×4）：

| 字段号 | 字段 | 说明 |
| --- | --- | --- |
| 1 | `eventTime` | 事件时间（回放用） |
| 2–10 | `scaleX/skewX/transX/skewY/scaleY/transY/perSp0/perSp1/perSp2` | 2D 仿射 + 透视分量 |

`RectF`：`left=1, top=2, right=3, bottom=4`（float）；
`PointF`：`x=1, y=2`（float）。

### 3.4 Source 引用机制

每个 Source 记录都是「repeated info 列表」，GraphSnapshot 用 `(sourceFileName, sourceId)` 定位其中一条：

```text
GraphSnapshot.sourceFileName = "8b18e5a6-..._text.bin"
GraphSnapshot.sourceId       = 0
        │
        ▼
TextSource { textInfo[0] = TextInfo { content, paint } }
```

- **legacy**：`sourceFileName` 是页面目录里的真实文件名，记录内容在该 `.bin` 文件里；
- **ObjectBox**：`sourceFileName` 是数据库 `*RecordEntity.fileName` 列的值（沿用同样的命名），
  记录内容在数据库的关系实体里。

Source 消息（字段表来自客户端 protobuf 描述）：

| 消息 | 字段 | 说明 |
| --- | --- | --- |
| `TouchSource` | `1: touchInfo` repeated `TouchInfo` | 一条记录可含多笔 |
| `TouchInfo` | `1: touchEvent` repeated `TouchEvent`；`2: paint` | 事件序列 + 画笔 |
| `TouchEvent` | `1: eventTime` int64；`2: action` int32；`3: x`；`4: y`；`5: pointerCount`；`6: pointerProperties[]`；`7: pointerCoords[]` | 触摸事件 |
| `TextSource` | `1: textInfo` repeated `TextInfo` | |
| `TextInfo` | `1: content`；`2: paint` | 文字内容 + 画笔 |
| `GeometrySource` | `1: geometryInfo` repeated `GeometryInfo` | |
| `GeometryInfo` | `1: geometryType`；`2: points` repeated `PointF`；`3: paint` | 椭圆/多边形 |
| `FileSource` | `1: fileInfo` repeated `FileInfo` | 图片等文件 |
| `FileInfo` | `1: name`；`2: width`；`3: height`；`4: validate` | 文件名、像素尺寸、SHA-256 校验 |
| `MatrixSource` | `1: matrixInfo` repeated `MatrixInfo` | |
| `MatrixInfo` | `1: matrix` repeated `Matrix` | 变换序列（回放/编辑） |
| `AudioSource` | `1: audioInfo` repeated `AudioInfo` | |
| `AudioInfo` | `1: name`；`2: duration`；`3: validate` | 音频文件名/时长 |
| `CommandSource` | `1: commandInfo` repeated `CommandInfo` | `_command.bin` 的内容 |
| `CommandInfo` | `1: delayTime`；`2: duration`；`3: isPlay`；`4: commandEnum`；`5: data` bytes | 编辑命令回放 |

`CommandInfo.data` 内部按 `CommandEnum` 解析为 `GraphData`、`GraphRemove`、`GraphMatrix`、
`GraphChange`、`AudioStart`、`CameraMatrix`、`Camera`、`Config`、`CursorMove` 等消息。
静态渲染不需要命令记录；它是给「回放/重演」用的。

### 3.5 坐标系与尺寸

- 页面坐标原点在左上角，单位是像素（样本页面为 2200×1389）。
- `GraphSnapshot.matrix` 是相对**页面**的最终矩阵（父级编辑已合并），所以渲染器只对每个节点应用自己的矩阵，
  不再叠加父矩阵。
- `outRect` 是图元的局部包围盒；最终位置由 `matrix` 变换得到。
- `Paint.width` / `textSize` 是页面像素单位；路径先变换再描边，缩放图元不会缩放笔宽。

---

## 4. 公共数据模型：页面设置 Header

页面设置是 protobuf 消息 **`Header`**：

| 字段号 | 字段 | 类型 | 本项目使用 |
| --- | --- | --- | --- |
| 1 | `version` | int32 | 是（Header 版本，样本为 6） |
| 2 | `width` | int32 | 是（画布宽，样本 2200） |
| 3 | `height` | int32 | 是（画布高，样本 1389） |
| 4 | `createDate` | int64 | 否 |
| 5 | `updateDate` | int64 | 否 |
| 6 | `duration` | int64 | 否 |
| 7 | `author` | `Author` | 否 |
| 8 | `convertUrl` | string | 否 |
| 9 | `provider` | repeated `Author` | 否 |
| 10 | `defaultBackgroundColor` | int32 | 是 |
| 11 | `lastBackgroundColor` | int32 | 是 |
| 12 | `moveConfig` | `MoveConfig` | 是 |
| 13 | `defaultBackgroundLineConfig` | `BackgroundLineConfig` | 是 |
| 14 | `lastBackgroundLineConfig` | `BackgroundLineConfig` | 是 |

`MoveConfig`：

| 字段号 | 字段 | 说明 |
| --- | --- | --- |
| 1 | `isEnable` | 是否允许移动/扩展纸张 |
| 2 | `verticalTranslate` | 允许纵向平移 |
| 3 | `horizontalTranslate` | 允许横向平移 |
| 4 | `scale` | 允许缩放 |
| 5 | `rotate` | 允许旋转 |
| 6 | `maxHeightTimes` | 最大高度倍数 |
| 7 | `maxWidthTimes` | 最大宽度倍数 |

`BackgroundLineConfig`：

| 字段号 | 字段 | 说明 |
| --- | --- | --- |
| 1 | `lineColor` | 网格线 ARGB（0 表示不画） |
| 2 | `lineSpace` | 网格间距（样本 64） |
| 3 | `lineType` | 0 横线、1 横+竖（STAGGERED） |
| 4 | `lineWidth` | 线宽（样本 legacy 存 0，ObjectBox 存 3.0；渲染按 0→3 归一化） |

尺寸语义：`width`/`height` 是**视口**尺寸；开启 `MoveConfig` 后，内容可以超出视口向下延展，
所以 `screenshot.png` 可能比 `height` 更高。渲染器计算页面尺寸时会把 MoveConfig 允许的额外纸张算进去
（本项目 `cloudNoteIntrinsicSize`）。

---

## 5. 布局 A：记录文件（legacy）

### 5.1 文件构成

页面目录内：

```text
header.bin                      Header 消息
router.bin                      RouterRecord 消息：列出本页所有记录文件
<uuid>_touch.bin                TouchSource
<uuid>_text.bin                 TextSource
<uuid>_geometry.bin             GeometrySource
<uuid>_file.bin                 FileSource（图片索引）
<uuid>_matrix.bin               MatrixSource
<uuid>_audio.bin                AudioSource
<uuid>_command.bin              CommandSource
```

样本 `b1c662c9/1767683813757/f0226cb8-...`：

| 文件 | 大小 | 说明 |
| --- | ---: | --- |
| `snapshot.bin` | 1086 B | 一页内容树 |
| `screenshot.png` | 340355 B | 整页截图 |
| `header.bin` | 98 B | 2200×1389、version 6、背景 `#FFF6F0E9`、网格 `#FFB0AEAE`/64/STAGGERED |
| `router.bin` | 466 B | 4 条记录：command、touch、matrix、file |
| `235106d5-..._touch.bin` | 130 B | 1 笔触摸 |
| `962699e6-..._file.bin` | 550 B | 1 张图片索引 |
| `afc238a9-..._matrix.bin` | 22286 B | 矩阵序列 |
| `4912af7d-..._command.bin` | 8677 B | 编辑命令回放 |

### 5.2 router.bin（RouterRecord）

```protobuf
message RouterRecord {
  repeated SourceCommandRecord commandRecord        = 1;
  repeated SourceCommandRecord audioRecord          = 2;
  repeated SourceCommandRecord touchSourceRecord    = 3;
  repeated SourceCommandRecord matrixSourceRecord   = 4;
  repeated SourceCommandRecord fileSourceRecord     = 5;
  repeated SourceCommandRecord textSourceRecord     = 6;
  repeated SourceCommandRecord geometrySourceRecord = 7;
}
message SourceCommandRecord {
  string fileName = 1;
  string validate = 2;   // 64 个十六进制字符（SHA-256）
}
```

本机 59 个 `router.bin` 的统计：

| 字段 | 记录类型 | 记录条数 | 单文件最多记录数 |
| --- | --- | ---: | ---: |
| 1 | command | 607 条 | 65 |
| 2 | audio | 0（样本未出现） | — |
| 3 | touch | 37 条 | 2 |
| 4 | matrix | 76 条 | 3 |
| 5 | file | 59 条 | 1 |
| 6 | text | 10 条 | 1 |
| 7 | geometry | 6 条 | 1 |

`validate` 与 ObjectBox 里同一条记录的 `validate` 列完全一致（例如
`4dde7894ff4c9521c508e4fd4562156a332c18f9422f0cf0430ed1d2290a0d13`），
说明两套布局共用同一套记录身份与校验值。

> `router.bin` 只是索引。记录文件缺失/损坏时，对应图元会被跳过，页面其余部分仍可渲染；
> 读取器会拒绝带路径分隔符、`..`、盘符的文件名，避免 snapshot 里的名字逃出页面目录。

### 5.3 记录文件格式

每个 `_*.bin` 是对应 Source 消息的 protobuf 编码（字段表见 3.4），文件名后缀决定类型：

| 后缀 | 消息 | 渲染用途 |
| --- | --- | --- |
| `_touch.bin` | `TouchSource` | 笔迹（事件序列 + paint） |
| `_text.bin` | `TextSource` | 文字内容 + paint |
| `_geometry.bin` | `GeometrySource` | 椭圆/多边形 |
| `_file.bin` | `FileSource` | 图片文件名/尺寸（图片实体在 `res/image`） |
| `_matrix.bin` | `MatrixSource` | 变换序列 |
| `_audio.bin` | `AudioSource` | 音频 |
| `_command.bin` | `CommandSource` | 编辑命令回放 |

### 5.4 legacy 的特点

优点：

- 结构直观：一个记录一个文件，`router.bin` 一眼能看全；
- 局部更新便宜：改一笔只重写对应 `.bin`；
- 单文件损坏影响面小。

缺点：

- 一致性靠客户端维护：`router.bin`、`header.bin`、记录文件、`snapshot.bin` 必须同时更新，
  中途失败会留下孤儿文件或半套数据；
- 文件数量多（样本单页 4–7 个记录文件，命令多时可达数十个）；
- 页面与记录分散，读取要多次打开文件；
- `validate` 校验、记录清理都要自行实现。

---

## 6. 布局 B：ObjectBox 数据库（page_mdb）

### 6.1 物理文件

```text
<version>/page_mdb/data.mdb      数据库主体
<version>/page_mdb/lock.mdb      锁文件
```

`data.mdb` 是 **LMDB**（memory-mapped B+tree）文件，ObjectBox 在其上实现对象存储：

| 特征 | 值 |
| --- | --- |
| 页大小 | 4096 字节（样本均为 4096） |
| 元数据页 | 两个（第 0 页与第 `pageSize` 页），magic `0xBEEFC0DE` |
| 事务 | 两个 meta 页各有事务 ID，读取时选择较新的已提交根页 |
| 键 | 8 字节（高/低两个 32 位字），含实体类型与对象 ID；关系键另有一种 12 字节布局 |
| 值 | FlatBuffers 表：实体目录（catalog）或对象数据 |
| 溢出 | 大记录用溢出页链（node flag = 1） |
| 大小 | 本机 26 个样本：86 KB – 7.6 MB |

`lock.mdb` 是 LMDB 的读写锁/读者表，客户端打开数据库时使用；只读解析可以完全忽略它。

### 6.2 逻辑模型（24 个实体）

数据库里有一份 schema 目录（catalog），记录实体名、属性槽位和关系。样本中出现的实体：

| 实体 | 关键属性 | 关系/说明 |
| --- | --- | --- |
| `PageEntity` | `dirName`, `isChange`, `commandFileName`, `commandIndex`, `blackBoardEntityId`, `recordEntityId`, `headerEntityId` | 页目录 UUID → 记录/Header/黑板 |
| `RecordEntity` | `pageId` | 一页的记录组（被 `PageEntity.recordEntityId` 引用） |
| `HeaderEntity` | `version`, `width`, `height`, `createDate`, `updateDate`, `duration`, `convertUrl`, `defaultBackgroundColor`, `lastBackgroundColor`, `pageId`, `defaultBackgroundLineConfigId`, `lastBackgroundLineConfigId`, `authorId`, `moveConfigId` | Header 的实体化 |
| `BackgroundLineConfigEntity` | `lineColor`, `lineSpace`, `lineType`, `lineWidth` | 网格配置（可多份） |
| `MoveConfigEntity` | `isEnable`, `verticalTranslate`, `horizontalTranslate`, `scale`, `rotate`, `maxHeightTimes`, `maxWidthTimes` | 纸张移动配置 |
| `TouchRecordEntity` | `fileName`, `validate`, `recordId` | → `TouchEventEntity` |
| `TouchEventEntity` | `width`, `color`, `spacing`, `itemLength`, `style`, `textSize`, `recordId` | paint + 指向点集 |
| `TouchInfoEntity` | `eventTime`, `x`, `y`, `recordId` | 触摸点 |
| `TextRecordEntity` | `fileName`, `validate`, `recordId` | → `TextInfoEntity` |
| `TextInfoEntity` | `width`, `color`, `textSize`, `style`, `content`, `recordId` | 文字内容 + paint |
| `GeometryRecordEntity` | `fileName`, `validate`, `recordId` | → `GeometryInfoEntity` |
| `GeometryInfoEntity` | `geometryType`, `width`, `color`, `textSize`, `style`, `recordId` | → `GeometryPointFEntity` |
| `GeometryPointFEntity` | `x`, `y`, `recordId` | 多边形顶点 |
| `FileRecordEntity` | `fileName`, `validate`, `recordId` | → `FileInfoEntity` |
| `FileInfoEntity` | `fileName`, `width`, `height`, `validate`, `recordId` | 图片索引 |
| `MatrixRecordEntity` | `fileName`, `validate`, `recordId` | → `MatrixEventEntity` |
| `MatrixEventEntity` | `recordId` | 一组矩阵 |
| `MatrixInfoEntity` | `eventTime`, `scaleX`, `skewX`, `transX`, `skewY`, `scaleY`, `transY`, `perSp0`, `perSp1`, `perSp2`, `recordId` | 单个矩阵 |
| `AudioRecordEntity` | `fileName`, `validate`, `recordId` | → `AudioInfoEntity` |
| `AudioInfoEntity` | `delayTime`, `duration`, `isPlay`, `commandEnum`, `data`, `recordId` | 音频 |
| `CommandRecordEntity` | `fileName`, `validate`, `recordId` | → `CommandInfoEntity` |
| `CommandInfoEntity` | `delayTime`, `duration`, `isPlay`, `commandEnum`, `data`, `recordId` | 回放命令 |
| `BlackBoardEntity` | `dir` | 黑板目录（样本为版本的 Android 绝对路径） |
| `AuthorEntity` | `authorName`, `authorId`, `schoolId`, `url`, `startTime`, `duration` | 作者/来源信息 |

读取顺序：

```text
data.mdb
  ├── 目录行：实体名 / 属性槽位 / 关系
  ├── PageEntity（按 dirName == 页面目录 UUID 选择）
  │     ├── recordEntityId ──► RecordEntity
  │     ├── headerEntityId ──► HeaderEntity ──► BackgroundLineConfigEntity / MoveConfigEntity
  │     └── blackBoardEntityId ──► BlackBoardEntity.dir（版本目录）
  └── RecordEntity
        ├── TouchRecordEntity  ──► TouchEventEntity  ──► TouchInfoEntity
        ├── TextRecordEntity   ──► TextInfoEntity
        ├── GeometryRecordEntity ─► GeometryInfoEntity ─► GeometryPointFEntity
        ├── FileRecordEntity   ──► FileInfoEntity
        ├── MatrixRecordEntity ──► MatrixEventEntity ──► MatrixInfoEntity
        ├── AudioRecordEntity  ──► AudioInfoEntity
        └── CommandRecordEntity ─► CommandInfoEntity
```

GraphSnapshot 仍然用 `(fileName, sourceId)` 找 Source：`fileName` 对应 `*RecordEntity.fileName`，
`sourceId` 是子实体列表下标。**注意**：`TouchRecordEntity` 下按 `TouchEventEntity` 分组，每组再挂
`TouchInfoEntity` 点集；一条 `TouchEventEntity` 对应 legacy `TouchInfo` 里的一笔。

### 6.3 ObjectBox 的特点

优点：

- **原子提交**：页面、Header、所有记录和图片索引在一次事务里落盘，不会出现半套数据；
- **文件少**：一个版本一个数据库，避免几十个小文件和 `router.bin` 维护；
- **加载快**：B+tree + 内存映射，按 `dirName` 直接定位页面，按关系取记录；
- **崩溃安全**：LMDB 的 copy-on-write + 双 meta 页；
- **统一校验**：`validate` 列仍是记录内容的 SHA-256，便于同步/校验。

缺点：

- 不能直接用 SQLite/文本工具查看，需要专门的 LMDB + FlatBuffers 解析；
- 一个数据库被版本内所有页面共享，云同步时下载粒度变大（改一页也要同步整个 `data.mdb`）；
- schema 随客户端版本变化（样本已有 24 个实体，含 command/audio/author 等本项目不渲染的部分）；
- 记录与 `snapshot.bin` 的一致性依赖客户端事务，但数据库本身无法校验 snapshot 是否同步写入。

---

## 7. 两种布局的对应关系

| legacy 文件/消息 | ObjectBox 实体 | 备注 |
| --- | --- | --- |
| `header.bin` / `Header` | `HeaderEntity` + `BackgroundLineConfigEntity` + `MoveConfigEntity` | 字段对应；`lineWidth` 0 ↔ 3.0 归一化 |
| `router.bin` / `RouterRecord` | `PageEntity` + `RecordEntity` + 各 `*RecordEntity.fileName` | `router.bin` 的 1–7 字段与记录类型对应 |
| `_touch.bin` / `TouchSource` | `TouchRecordEntity` → `TouchEventEntity` → `TouchInfoEntity` | 一笔 = 一个 `TouchEventEntity` |
| `_text.bin` / `TextSource` | `TextRecordEntity` → `TextInfoEntity` | |
| `_geometry.bin` / `GeometrySource` | `GeometryRecordEntity` → `GeometryInfoEntity` → `GeometryPointFEntity` | |
| `_file.bin` / `FileSource` | `FileRecordEntity` → `FileInfoEntity` | 图片实体仍在 `res/image` |
| `_matrix.bin` / `MatrixSource` | `MatrixRecordEntity` → `MatrixEventEntity` → `MatrixInfoEntity` | |
| `_audio.bin` / `AudioSource` | `AudioRecordEntity` → `AudioInfoEntity` | 未渲染 |
| `_command.bin` / `CommandSource` | `CommandRecordEntity` → `CommandInfoEntity` | 未渲染 |
| 页面目录 UUID | `PageEntity.dirName` | 同一 UUID 是两套布局的关联键 |
| 版本目录 | `BlackBoardEntity.dir` | 数据库位于版本目录 |

混合版本的样本可以验证等价性：同一页面里 `router.bin` 的 `validate` 与
`FileRecordEntity` / `MatrixRecordEntity` / `CommandRecordEntity` 的 `validate` 完全相同，
`header.bin` 与 `HeaderEntity` 的尺寸/颜色/网格/移动配置也一致（仅 `lineWidth` 归一化差异）。

---

## 8. 为什么会有两种格式

### 8.1 直接证据（来自本机 10 篇笔记、78 个版本）

**证据一：同一篇笔记的不同版本分别使用两种布局。**

| 笔记（前 8 位） | 版本数 | 含 `data.mdb` 的版本 | 含 `router.bin` 的版本 | 记录文件数 | 截图数 | 图片数 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `1f59bc63` | 1 | 1 | 0 | 0 | 1 | 1 |
| `2ebcd814` | 3 | 3 | 0 | 0 | 3 | 0 |
| `3ec9e141` | 33 | 5 | 29 | 58 | 33 | 33 |
| `68bca5a3` | 11 | 7 | 10 | 54 | 11 | 12 |
| `7bb9ab8a` | 7 | 7 | 0 | 0 | 8 | 12 |
| `a3f0568f` | 1 | 1 | 0 | 0 | 1 | 0 |
| `b1c662c9` | 17 | 0 | 17 | 68 | 17 | 10 |
| `ceb7db6f` | 1 | 0 | 1 | 2 | 1 | 2 |
| `e649f423` | 2 | 2 | 0 | 0 | 2 | 1 |
| `e7624e8f` | 2 | 0 | 2 | 6 | 2 | 2 |

**证据二：同一版本可以同时存在两套文件（迁移期双写/未清理）。**

`3ec9e141/1780226155957/716bb851-...`：

- 有 `header.bin`（98 B）和 `router.bin`（350 B）；
- 同时有 `page_mdb/data.mdb`（100 KB），其中 `PageEntity.dirName = 716bb851-...`；
- `router.bin` 只列了 3 个旧文件（command/matrix/file），但数据库里还有 touch/text/geometry/audio 记录，
  说明数据库已经成为权威数据源，旧文件只是遗留。

**证据三：ObjectBox 沿用 legacy 的记录命名和校验值。**

- 数据库 `*RecordEntity.fileName` 的值仍然是 `<uuid>_touch.bin`、`<uuid>_file.bin`……；
- `validate` 与 `router.bin` 中同一文件的 SHA-256 相同；
- `header.bin` 与 `HeaderEntity` 的数值一致。

**证据四：版本时间线与布局强相关。**

按版本时间统计（本机全部样本）：

| 布局 | 版本数 | 最早 | 最晚 |
| --- | ---: | --- | --- |
| 仅 legacy | 52 | 2025-11-30 | 2026-06-13 |
| 同时存在 | 7 | 2025-08-31 | 2026-09-05 |
| 仅 ObjectBox | 19 | 2026-08-17 | 2026-11-24 |

单看 `3ec9e141` 的时间线：

```text
2025-11-30 ─ 2026-05-27   legacy（27 个版本）
2026-05-31                both（该笔记首次出现 data.mdb + router 双份）
2026-06-13                legacy（推测：旧客户端/旧设备又保存了一次）
2026-08-17 ─ 2026-09-09   mdb-only（4 个版本，之后不再写 legacy）
```

`68bca5a3` 在 2026-03 也有 legacy 与 both 交错，说明同一账号的多台设备/多个客户端版本在交替保存。

### 8.2 推断的原因（基于上述证据；客户端未公开说明）

1. **客户端存储层换代：从「一记录一文件 + 索引」迁移到 ObjectBox。**
   ObjectBox 是 Android 上常用的嵌入式对象数据库（底层 LMDB），能提供事务性写入、
   关系查询和更少的文件数。迁移后，页面、Header、Source 记录至少在同一次数据库事务里提交，
   不再需要 `router.bin` 这种手工索引，也大幅减少「记录文件与 snapshot 不同步」的机会。

2. **快照不可变 + 云端保留历史版本，旧格式永远不会被自动改写。**
   每次保存都会新建一个时间戳版本目录，旧版本原样留在云端；客户端升级后只影响**新保存**的版本。
   因此老笔记（或老版本快照）继续以 legacy 存在，读的时候必须兼容。

3. **多端/多版本并存，导致同一篇笔记内布局混合。**
   同一账号可能在不同设备、不同客户端版本上编辑；老客户端继续写 legacy，新客户端写 ObjectBox。
   于是出现「前一个版本 legacy、后一个版本 mdb」，以及迁移期同一版本两套文件都在的情况。

4. **迁移期双写。**
   同时存在两套文件的版本（本机 7 个）很可能是升级过程中的过渡：新代码写数据库，
   同时保留旧文件（或旧文件尚未清理），以保证降级/旧客户端仍能打开。

5. **云端服务只存文件，不理解笔记格式。**
   云端按资源清单保存客户端上传的文件（`snapshot.bin`、`header.bin`、`router.bin`、
   `<uuid>_*.bin`、`page_mdb/data.mdb`、`res/image/*`），由客户端决定布局；
   所以服务端不会把两种格式统一，历史文件就长期共存。

### 8.3 为什么不能把它理解成「两种笔记类型」

- 两种布局承载的 `PageSnapshot`、`Header`、Source 消息**完全相同**；
- 同一篇笔记的不同版本可以分别属于两种布局（`3ec9e141`、`68bca5a3`），
  说明差异来自**保存时的客户端版本**，不是笔记本身的类型；
- 混合版本里 `PageEntity.dirName` 就是页面目录 UUID，两套数据指向同一页；
- 两套布局共用 `snapshot.bin`、`screenshot.png`、`res/image`，只有「Source 和 Header 放哪」不同。

一句话：这是**同一款应用两代本地存储**的历史遗留，而不是两种业务格式。

---

## 9. 本项目的读取策略

### 9.1 布局检测

`CloudNoteLocalDocument` 以页面目录为单位暴露文件，`loadCloudNoteLocalPageContent` 的优先级：

```dart
if (await page.databaseFile.exists()) {
  // ObjectBox：一个 data.mdb 同时提供 Header + Source
  resolver = CloudNoteMdbSourceIndex.read(bytes, pageId: page.pageId).lookup;
  metadata = CloudNotePageMetadata.read(bytes, pageId: page.pageId);
} else if (await page.routerFile.exists()) {
  // legacy：router 索引 + header.bin
  resolver = (await CloudNoteFileSourceIndex.read(page)).lookup;
  metadata = await page.readHeaderMetadata();
} else {
  // 只有截图：按位图预览/导出
}
```

**优先数据库**：混合版本里数据库更完整（见 8.1 证据二），旧文件可能缺记录或过期。

### 9.2 页面顺序与副本选择

- 云端 API 的 `NoteResource.pageIndex` 是页面顺序的权威来源；本地写入
  `.cloud_note_resource_index.json`（`versionId → pageIndex`）。
- 一个版本目录里可能有重复页面目录；数据库的 `PageEntity.dirName` 用来确定哪个副本是该页的快照，
  没有数据库时按截图/快照修改时间选择最新副本。
- 物理快照数与逻辑页数不一定相等：`7bb9ab8a` 有 7 个版本、8 个 `snapshot.bin`，
  其中一个版本含两个页面目录，逻辑页仍按 API 索引合并。
- 没有索引文件时退化为「一个版本目录一页，按时间戳排序」。

### 9.3 代码位置

| 职责 | 文件 |
| --- | --- |
| 目录扫描、版本/页面选择、路径安全 | `lib/features/resources/cloud_note_local_document.dart` |
| legacy `router.bin` / 记录文件 | `lib/features/resources/cloud_note_file_source_index.dart` |
| ObjectBox 实体/关系读取 | `lib/features/resources/cloud_note_mdb_source_index.dart` |
| LMDB + FlatBuffers 底层解析 | `packages/zy_board_renderer/lib/src/codec/cloud_mdb.dart` |
| Header 解析（两种容器） | `lib/features/resources/cloud_note_page_metadata.dart` |
| `snapshot.bin` / Source 消息 | `lib/features/resources/cloud_note_snapshot.dart`、`cloud_note_source.dart` |
| 矢量化渲染 | `lib/features/resources/cloud_note_renderer.dart` |
| 矢量 PDF | `lib/features/resources/cloud_note_pdf_exporter.dart` |
| 手工检查工具 | `tool/inspect_cloud.dart` |

### 9.4 对渲染/导出的影响

- 两种布局最终都归一为同一套 `CloudNoteSnapshot + Source + Header`，渲染器不需要分支；
- 图片统一从 `res/image` 读，`FileSource.FileInfo.name` 是文件名；
- 数据库里未解析的 `command/audio/author` 不影响静态页面；音频不参与渲染；
- 混合版本因为优先数据库，缺失的 legacy 记录不会造成图元丢失。

---

## 10. 如何检查一篇笔记

```powershell
# 查看某篇笔记的逻辑页面、每页用哪种布局、实体的记录清单
$note = "$env:APPDATA\org.zykj\zhongyu_toolbox\note\filesystem\storage\emulated\0\Android\data\com.friday.cloudsnote\userNote\<userId>\note\<fileId>"
dart run tool/inspect_cloud.dart $note
```

输出示例（混合版本）：

```text
page 1780226155957/716bb851-... db=true router=true
 graph=89727cb6-... enum=0 child=1
 header=2200x1389
 entityCounts={FileRecordEntity: 1, HeaderEntity: 1, PageEntity: 1, ...}
  TouchRecordEntity d6bd97c8-..._touch.bin entries=0
  FileRecordEntity d106a22b-..._file.bin entries=3
  ...
 routerFiles={...}
```

也可以直接看文件判断：

- 版本目录有 `page_mdb/data.mdb` → ObjectBox；
- 页面目录有 `router.bin` / `header.bin` / `<uuid>_*.bin` → legacy；
- 两者都有 → 迁移期混合，数据库优先；
- 只有 `snapshot.bin`/`screenshot.png` → 预览可用，矢量数据缺失时回退截图。

---

## 11. 未确认项与注意事项

- `router.bin` 字段 2（audio）在本机样本中没有出现；字段名来自客户端 protobuf 描述，推测音频记录使用它。
- `PageEntity.commandFileName` / `commandIndex` 在本机样本中为空；命令记录以 `CommandRecordEntity` 形式存在。
- `RecordEntity.pageId` 的语义未完全确认（样本值 0/1），本项目不依赖它。
- `header.bin` 的 `lineWidth` 常为 0，而 `HeaderEntity` 为 3.0；渲染按 0→3 归一化。
- `validate` 是 64 个十六进制字符的 SHA-256，推断用于下载/缓存校验；本项目只读取不校验。
- 截图可能与当前素材不一致（已知样本 `1f59bc63` 的面板底色与截图相差 7 级），属于素材变更，不是布局差异。
- `data.mdb` 是 LMDB，不是 SQLite；不要用 `sqlite3` 打开。`lock.mdb` 只是锁文件。
- ObjectBox schema 会随客户端升级扩展（当前已知 24 个实体）；未识别实体/属性应忽略而不是报错。
- 音频、作者、命令回放、`isChange` 等字段本项目暂未渲染或使用。

---

## 12. 附录：样本统计与字段速查

### 12.1 布局统计

| 指标 | 值 |
| --- | --- |
| 笔记数 | 10 |
| 版本目录数 | 78 |
| 仅 legacy 版本 | 52 |
| 同时存在两套文件 | 7 |
| 仅 ObjectBox 版本 | 19 |
| 含 `data.mdb` 的版本 | 26（每个 1 个 `PageEntity`） |
| `data.mdb` 大小范围 | 86,016 B – 7,610,368 B |
| `router.bin` 数量 | 59 |
| `header.bin` 数量 | 59 |
| legacy 记录文件数 | 188 |
| 页面快照文件数 | 79（7bb9ab8a 有一个版本含两个页面目录） |
| 截图文件数 | 79 |

### 12.2 典型页面文件大小

| 布局 | snapshot | header | router | 记录文件 | 截图 | data.mdb |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| legacy（b1c662c9 一页） | 1086 B | 98 B | 466 B | 130 B – 22 KB | 340 KB | — |
| ObjectBox（7bb9ab8a 一页） | 4440 B | — | — | — | 181 KB | 335872 B（≈328 KiB） |
| 混合（3ec9e141 一页） | 270 B | 98 B | 350 B | 197 B – 1.4 KB | 78 KB | 102400 B（100 KiB） |

### 12.3 关键枚举速查

| 枚举 | 值 |
| --- | --- |
| `GraphEnum` | 0 BOUNDED_CONTAINER、1 GROUP、2 IMAGE、3 STROKE、4 BEELINE_STROKE、5 TEXT、6 GEOMETRY |
| `GeometryEnum` | 0 OVAL、1 POLYGON |
| `BackgroundLineTypeEnum` | 0 HORIZONTAL、1 STAGGERED |
| `Paint.style` | 0 填充、1 描边、2 填充+描边 |

### 12.4 版本目录命名

- 版本目录名是毫秒时间戳（如 `1794379736028`），排序即时间顺序；
- 页面目录名通常是 UUID，少数导出可能是普通名字；
- 两者都不应假设一定合法 UUID/数字，读取时按字符串处理。
