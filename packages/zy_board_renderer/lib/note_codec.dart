/// Public entry point for the hand-rolled + generated protobuf codecs of the
/// cloud-note `page` format.
///
/// The generated message classes live in `src/codec/generated/board/`; they are
/// re-exported here so the app does not import `src/` directly.
library;

export 'package:fixnum/fixnum.dart' show Int64;

export 'src/codec/generated/board/GraphSnapshot.pb.dart'
    show PageSnapshot, PageSnapshot_GraphSnapshot;
export 'src/codec/generated/board/Header.pb.dart'
    show BackgroundLineConfig, Header, MoveConfig, Author;
export 'src/codec/generated/board/PageRouter.pb.dart'
    show PageRouter, PageRouter_PageInfo;
export 'src/codec/generated/board/RouterRecord.pb.dart'
    show RouterRecord, RouterRecord_SourceCommandRecord;
export 'src/codec/generated/board/enums/BackgroundLineTypeEnum.pbenum.dart'
    show BackgroundLineTypeEnum;
export 'src/codec/generated/board/enums/GraphEnum.pbenum.dart' show GraphEnum;
export 'src/codec/generated/board/utils/Matrix.pb.dart' show Matrix;
export 'src/codec/generated/board/utils/Paint.pb.dart' show Paint;
export 'src/codec/generated/board/utils/PointF.pb.dart' show PointF;
export 'src/codec/generated/board/utils/RectF.pb.dart' show RectF;
