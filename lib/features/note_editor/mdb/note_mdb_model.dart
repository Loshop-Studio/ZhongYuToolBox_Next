import 'dart:typed_data';

import 'package:objectbox/objectbox.dart';

@Entity()
class AudioInfoEntity {
  @Id()
  int id;
  int delayTime;
  int duration;
  bool isPlay;
  @Property(type: PropertyType.int)
  int commandEnum;
  @Property(type: PropertyType.byteVector)
  Uint8List data = Uint8List(0);
  final record = ToOne<AudioRecordEntity>();

  AudioInfoEntity({
    this.id = 0,
    this.delayTime = 0,
    this.duration = 0,
    this.isPlay = false,
    this.commandEnum = 0,
  });
}

@Entity()
class AudioRecordEntity {
  @Id()
  int id;
  String fileName;
  String validate;
  final record = ToOne<RecordEntity>();
  final audioInfoEntity = ToMany<AudioInfoEntity>();

  AudioRecordEntity({this.id = 0, this.fileName = '', this.validate = ''});
}

@Entity()
class AuthorEntity {
  @Id()
  int id;
  String authorName;
  String authorId;
  String schoolId;
  String url;
  int startTime;
  int duration;

  AuthorEntity({
    this.id = 0,
    this.authorName = '',
    this.authorId = '',
    this.schoolId = '',
    this.url = '',
    this.startTime = 0,
    this.duration = 0,
  });
}

@Entity()
class BackgroundLineConfigEntity {
  @Id()
  int id;
  @Property(type: PropertyType.int)
  int lineColor;
  @Property(type: PropertyType.float)
  double lineSpace;
  @Property(type: PropertyType.int)
  int lineType;
  @Property(type: PropertyType.float)
  double lineWidth;

  BackgroundLineConfigEntity({
    this.id = 0,
    this.lineColor = 0,
    this.lineSpace = 0,
    this.lineType = 0,
    this.lineWidth = 0,
  });
}

@Entity()
class BlackBoardEntity {
  @Id()
  int id;
  String dir;

  BlackBoardEntity({this.id = 0, this.dir = ''});
}

@Entity()
class CommandInfoEntity {
  @Id()
  int id;
  int delayTime;
  int duration;
  bool isPlay;
  @Property(type: PropertyType.int)
  int commandEnum;
  @Property(type: PropertyType.byteVector)
  Uint8List data = Uint8List(0);
  final record = ToOne<CommandRecordEntity>();

  CommandInfoEntity({
    this.id = 0,
    this.delayTime = 0,
    this.duration = 0,
    this.isPlay = false,
    this.commandEnum = 0,
  });
}

@Entity()
class CommandRecordEntity {
  @Id()
  int id;
  String fileName;
  String validate;
  final record = ToOne<RecordEntity>();
  final commandInfoEntity = ToMany<CommandInfoEntity>();

  CommandRecordEntity({this.id = 0, this.fileName = '', this.validate = ''});
}

@Entity()
class FileInfoEntity {
  @Id()
  int id;
  String fileName;
  @Property(type: PropertyType.int)
  int width;
  @Property(type: PropertyType.int)
  int height;
  String validate;
  final record = ToOne<FileRecordEntity>();

  FileInfoEntity({
    this.id = 0,
    this.fileName = '',
    this.width = 0,
    this.height = 0,
    this.validate = '',
  });
}

@Entity()
class FileRecordEntity {
  @Id()
  int id;
  String fileName;
  String validate;
  final record = ToOne<RecordEntity>();
  final fileInfoEntity = ToMany<FileInfoEntity>();

  FileRecordEntity({this.id = 0, this.fileName = '', this.validate = ''});
}

@Entity()
class GeometryInfoEntity {
  @Id()
  int id;
  @Property(type: PropertyType.float)
  double width;
  @Property(type: PropertyType.int)
  int color;
  @Property(type: PropertyType.float)
  double textSize;
  @Property(type: PropertyType.int)
  int style;
  @Property(type: PropertyType.int)
  int geometryType;
  final record = ToOne<GeometryRecordEntity>();
  final pointList = ToMany<GeometryPointFEntity>();

  GeometryInfoEntity({
    this.id = 0,
    this.width = 0,
    this.color = 0,
    this.textSize = 0,
    this.style = 0,
    this.geometryType = 0,
  });
}

@Entity()
class GeometryPointFEntity {
  @Id()
  int id;
  @Property(type: PropertyType.float)
  double x;
  @Property(type: PropertyType.float)
  double y;
  final record = ToOne<GeometryInfoEntity>();

  GeometryPointFEntity({this.id = 0, this.x = 0, this.y = 0});
}

@Entity()
class GeometryRecordEntity {
  @Id()
  int id;
  String fileName;
  String validate;
  final record = ToOne<RecordEntity>();
  final geometryInfoEntityList = ToMany<GeometryInfoEntity>();

  GeometryRecordEntity({this.id = 0, this.fileName = '', this.validate = ''});
}

@Entity()
class HeaderEntity {
  @Id()
  int id;
  @Property(type: PropertyType.int)
  int version;
  @Property(type: PropertyType.int)
  int width;
  @Property(type: PropertyType.int)
  int height;
  int createDate;
  int updateDate;
  int duration;
  String convertUrl;
  @Property(type: PropertyType.int)
  int defaultBackgroundColor;
  @Property(type: PropertyType.int)
  int lastBackgroundColor;
  final page = ToOne<PageEntity>();
  final defaultBackgroundLineConfig = ToOne<BackgroundLineConfigEntity>();
  final lastBackgroundLineConfig = ToOne<BackgroundLineConfigEntity>();
  final author = ToOne<AuthorEntity>();
  final moveConfig = ToOne<MoveConfigEntity>();
  final provider = ToMany<AuthorEntity>();

  HeaderEntity({
    this.id = 0,
    this.version = 0,
    this.width = 0,
    this.height = 0,
    this.createDate = 0,
    this.updateDate = 0,
    this.duration = 0,
    this.convertUrl = '',
    this.defaultBackgroundColor = 0,
    this.lastBackgroundColor = 0,
  });
}

@Entity()
class MatrixEventEntity {
  @Id()
  int id;
  final record = ToOne<MatrixRecordEntity>();
  final matrixInfo = ToMany<MatrixInfoEntity>();

  MatrixEventEntity({this.id = 0});
}

@Entity()
class MatrixInfoEntity {
  @Id()
  int id;
  int eventTime;
  @Property(type: PropertyType.float)
  double scaleX;
  @Property(type: PropertyType.float)
  double skewX;
  @Property(type: PropertyType.float)
  double transX;
  @Property(type: PropertyType.float)
  double skewY;
  @Property(type: PropertyType.float)
  double scaleY;
  @Property(type: PropertyType.float)
  double transY;
  @Property(type: PropertyType.float)
  double perSp0;
  @Property(type: PropertyType.float)
  double perSp1;
  @Property(type: PropertyType.float)
  double perSp2;
  final record = ToOne<MatrixEventEntity>();

  MatrixInfoEntity({
    this.id = 0,
    this.eventTime = 0,
    this.scaleX = 0,
    this.skewX = 0,
    this.transX = 0,
    this.skewY = 0,
    this.scaleY = 0,
    this.transY = 0,
    this.perSp0 = 0,
    this.perSp1 = 0,
    this.perSp2 = 0,
  });
}

@Entity()
class MatrixRecordEntity {
  @Id()
  int id;
  String fileName;
  String validate;
  final record = ToOne<RecordEntity>();
  final matrixEventEntity = ToMany<MatrixEventEntity>();

  MatrixRecordEntity({this.id = 0, this.fileName = '', this.validate = ''});
}

@Entity()
class MoveConfigEntity {
  @Id()
  int id;
  bool isEnable;
  bool verticalTranslate;
  bool horizontalTranslate;
  bool scale;
  bool rotate;
  @Property(type: PropertyType.int)
  int maxHeightTimes;
  @Property(type: PropertyType.int)
  int maxWidthTimes;

  MoveConfigEntity({
    this.id = 0,
    this.isEnable = false,
    this.verticalTranslate = false,
    this.horizontalTranslate = false,
    this.scale = false,
    this.rotate = false,
    this.maxHeightTimes = 0,
    this.maxWidthTimes = 0,
  });
}

@Entity()
class PageEntity {
  @Id()
  int id;
  String dirName;
  bool isChange;
  String commandFileName;
  @Property(type: PropertyType.int)
  int commandIndex;
  final blackBoardEntity = ToOne<BlackBoardEntity>();
  final recordEntity = ToOne<RecordEntity>();
  final headerEntity = ToOne<HeaderEntity>();

  PageEntity({
    this.id = 0,
    this.dirName = '',
    this.isChange = false,
    this.commandFileName = '',
    this.commandIndex = 0,
  });
}

@Entity()
class RecordEntity {
  @Id()
  int id;
  final page = ToOne<PageEntity>();

  RecordEntity({this.id = 0});
}

@Entity()
class TextInfoEntity {
  @Id()
  int id;
  @Property(type: PropertyType.float)
  double width;
  @Property(type: PropertyType.int)
  int color;
  @Property(type: PropertyType.float)
  double textSize;
  @Property(type: PropertyType.int)
  int style;
  String content;
  final record = ToOne<TextRecordEntity>();

  TextInfoEntity({
    this.id = 0,
    this.width = 0,
    this.color = 0,
    this.textSize = 0,
    this.style = 0,
    this.content = '',
  });
}

@Entity()
class TextRecordEntity {
  @Id()
  int id;
  String fileName;
  String validate;
  final record = ToOne<RecordEntity>();
  final textInfoEntityList = ToMany<TextInfoEntity>();

  TextRecordEntity({this.id = 0, this.fileName = '', this.validate = ''});
}

@Entity()
class TouchEventEntity {
  @Id()
  int id;
  @Property(type: PropertyType.float)
  double width;
  @Property(type: PropertyType.int)
  int color;
  @Property(type: PropertyType.float)
  double spacing;
  @Property(type: PropertyType.float)
  double itemLength;
  @Property(type: PropertyType.int)
  int style;
  @Property(type: PropertyType.float)
  double textSize;
  final record = ToOne<TouchRecordEntity>();
  final touchInfoList = ToMany<TouchInfoEntity>();

  TouchEventEntity({
    this.id = 0,
    this.width = 0,
    this.color = 0,
    this.spacing = 0,
    this.itemLength = 0,
    this.style = 0,
    this.textSize = 0,
  });
}

@Entity()
class TouchInfoEntity {
  @Id()
  int id;
  int eventTime;
  @Property(type: PropertyType.float)
  double x;
  @Property(type: PropertyType.float)
  double y;
  final record = ToOne<TouchEventEntity>();

  TouchInfoEntity({this.id = 0, this.eventTime = 0, this.x = 0, this.y = 0});
}

@Entity()
class TouchRecordEntity {
  @Id()
  int id;
  String fileName;
  String validate;
  final record = ToOne<RecordEntity>();
  final touchEventList = ToMany<TouchEventEntity>();

  TouchRecordEntity({this.id = 0, this.fileName = '', this.validate = ''});
}
