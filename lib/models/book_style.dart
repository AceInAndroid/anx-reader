import 'dart:convert';

enum ReadingLineStyle {
  none('none'),
  dotted('dotted'),
  dashed('dashed'),
  solid('solid');

  const ReadingLineStyle(this.code);
  final String code;

  static ReadingLineStyle fromCode(String? code) {
    switch (code) {
      case 'dotted':
        return ReadingLineStyle.dotted;
      case 'dashed':
        return ReadingLineStyle.dashed;
      case 'solid':
        return ReadingLineStyle.solid;
      case 'none':
      default:
        return ReadingLineStyle.none;
    }
  }
}

enum ReadingLineColor {
  auto('auto', null),
  charcoal('#374151', 0xFF374151),
  red('#C62828', 0xFFC62828),
  orange('#EF6C00', 0xFFEF6C00),
  green('#2E7D32', 0xFF2E7D32),
  blue('#1565C0', 0xFF1565C0),
  purple('#7B1FA2', 0xFF7B1FA2);

  const ReadingLineColor(this.code, this.argb);
  final String code;
  final int? argb;

  static ReadingLineColor fromCode(String? code) {
    for (final color in values) {
      if (color.code == code) return color;
    }
    return auto;
  }
}

class BookStyle {
  static const String defaultReadingLineStyle = 'none';
  static const String defaultReadingLineColor = 'auto';
  static const double defaultReadingLineOpacity = 0.65;
  static const double minReadingLineOpacity = 0.05;
  static const double maxReadingLineOpacity = 1.0;

  static const double defaultReadingLineThickness = 1.5;
  static const double minReadingLineThickness = 0.5;
  static const double maxReadingLineThickness = 3.0;

  static const double defaultReadingLineSize = 6.0;
  static const double minReadingLineSize = 2.0;
  static const double maxReadingLineSize = 16.0;

  static const double defaultReadingLineOffset = 2.0;
  static const double minReadingLineOffset = 0.0;
  static const double maxReadingLineOffset = 8.0;

  double fontSize;
  String fontFamily;
  double fontWeight;
  double lineHeight;
  double letterSpacing;
  double wordSpacing;
  double paragraphSpacing;
  double sideMargin;
  double topMargin;
  double bottomMargin;
  double indent;
  int maxColumnCount;
  double headingFontSize;
  double columnThreshold;
  String readingLineStyle;
  String readingLineColor;
  double readingLineOpacity;
  double readingLineThickness;
  double readingLineSize;
  double readingLineOffset;

  BookStyle({
    this.fontSize = 1.4,
    this.fontFamily = 'Arial',
    this.fontWeight = 400,
    this.lineHeight = 1.8,
    this.letterSpacing = 0.0,
    this.wordSpacing = 0.0,
    this.paragraphSpacing = 1.0,
    this.sideMargin = 6.0,
    this.topMargin = 90.0,
    this.bottomMargin = 50.0,
    this.indent = 0,
    this.maxColumnCount = 0,
    this.headingFontSize = 1.0,
    this.columnThreshold = 720.0,
    this.readingLineStyle = defaultReadingLineStyle,
    this.readingLineColor = defaultReadingLineColor,
    this.readingLineOpacity = defaultReadingLineOpacity,
    this.readingLineThickness = defaultReadingLineThickness,
    this.readingLineSize = defaultReadingLineSize,
    this.readingLineOffset = defaultReadingLineOffset,
  });

  ReadingLineStyle get readingLineStyleEnum =>
      ReadingLineStyle.fromCode(readingLineStyle);
  ReadingLineColor get readingLineColorEnum =>
      ReadingLineColor.fromCode(readingLineColor);

  BookStyle copyWith({
    double? fontSize,
    String? fontFamily,
    double? fontWeight,
    double? lineHeight,
    double? letterSpacing,
    double? wordSpacing,
    double? paragraphSpacing,
    double? sideMargin,
    double? topMargin,
    double? bottomMargin,
    double? indent,
    int? maxColumnCount,
    double? headingFontSize,
    double? columnThreshold,
    String? readingLineStyle,
    String? readingLineColor,
    double? readingLineOpacity,
    double? readingLineThickness,
    double? readingLineSize,
    double? readingLineOffset,
  }) {
    return BookStyle(
      fontSize: fontSize ?? this.fontSize,
      fontFamily: fontFamily ?? this.fontFamily,
      fontWeight: fontWeight ?? this.fontWeight,
      lineHeight: lineHeight ?? this.lineHeight,
      letterSpacing: letterSpacing ?? this.letterSpacing,
      wordSpacing: wordSpacing ?? this.wordSpacing,
      paragraphSpacing: paragraphSpacing ?? this.paragraphSpacing,
      sideMargin: sideMargin ?? this.sideMargin,
      topMargin: topMargin ?? this.topMargin,
      bottomMargin: bottomMargin ?? this.bottomMargin,
      indent: indent ?? this.indent,
      maxColumnCount: maxColumnCount ?? this.maxColumnCount,
      headingFontSize: headingFontSize ?? this.headingFontSize,
      columnThreshold: columnThreshold ?? this.columnThreshold,
      readingLineStyle: readingLineStyle ?? this.readingLineStyle,
      readingLineColor: readingLineColor ?? this.readingLineColor,
      readingLineOpacity: readingLineOpacity ?? this.readingLineOpacity,
      readingLineThickness: readingLineThickness ?? this.readingLineThickness,
      readingLineSize: readingLineSize ?? this.readingLineSize,
      readingLineOffset: readingLineOffset ?? this.readingLineOffset,
    );
  }

  Map<String, Object> toMap() {
    return {
      'fontSize': fontSize,
      'fontFamily': fontFamily,
      'fontWeight': fontWeight,
      'lineHeight': lineHeight,
      'letterSpacing': letterSpacing,
      'wordSpacing': wordSpacing,
      'paragraphSpacing': paragraphSpacing,
      'sideMargin': sideMargin,
      'topMargin': topMargin,
      'bottomMargin': bottomMargin,
      'indent': indent,
      'maxColumnCount': maxColumnCount,
      'headingFontSize': headingFontSize,
      'columnThreshold': columnThreshold,
      'readingLineStyle': ReadingLineStyle.fromCode(readingLineStyle).code,
      'readingLineColor': ReadingLineColor.fromCode(readingLineColor).code,
      'readingLineOpacity': readingLineOpacity.clamp(
        minReadingLineOpacity,
        maxReadingLineOpacity,
      ),
      'readingLineThickness': readingLineThickness.clamp(
        minReadingLineThickness,
        maxReadingLineThickness,
      ),
      'readingLineSize': readingLineSize.clamp(
        minReadingLineSize,
        maxReadingLineSize,
      ),
      'readingLineOffset': readingLineOffset.clamp(
        minReadingLineOffset,
        maxReadingLineOffset,
      ),
    };
  }

  String toJson() => jsonEncode(toMap());

  static double _parseClampedDouble(
    dynamic raw, {
    required double fallback,
    required double min,
    required double max,
  }) {
    if (raw == null) return fallback;
    double? parsed;
    if (raw is num) {
      parsed = raw.toDouble();
    } else if (raw is String) {
      parsed = double.tryParse(raw);
    }
    if (parsed == null || parsed.isNaN || parsed.isInfinite) {
      return fallback;
    }
    return parsed.clamp(min, max).toDouble();
  }

  static double _parseDouble(dynamic raw, double fallback) {
    final parsed =
        raw is num ? raw.toDouble() : double.tryParse(raw?.toString() ?? '');
    return parsed != null && parsed.isFinite ? parsed : fallback;
  }

  factory BookStyle.fromJson(String json) {
    final data = Map<String, dynamic>.from(jsonDecode(json) as Map);
    final defaults = BookStyle();
    double fontsSize = _parseDouble(data['fontSize'], defaults.fontSize);
    double paragraphSpacing =
        _parseDouble(data['paragraphSpacing'], defaults.paragraphSpacing);
    final fontWeight = _parseDouble(data['fontWeight'], defaults.fontWeight);

    if (fontsSize > 3 || fontsSize < 0.5) {
      fontsSize = 1.4;
    }
    if (paragraphSpacing > 3 || paragraphSpacing < 0) {
      paragraphSpacing = 1.5;
    }

    return BookStyle(
      fontSize: fontsSize,
      fontFamily: data['fontFamily'] is String
          ? data['fontFamily']
          : defaults.fontFamily,
      fontWeight: fontWeight,
      lineHeight: _parseDouble(data['lineHeight'], defaults.lineHeight),
      letterSpacing:
          _parseDouble(data['letterSpacing'], defaults.letterSpacing),
      wordSpacing: _parseDouble(data['wordSpacing'], defaults.wordSpacing),
      paragraphSpacing: paragraphSpacing,
      sideMargin: _parseDouble(data['sideMargin'], defaults.sideMargin),
      topMargin: _parseDouble(data['topMargin'], defaults.topMargin),
      bottomMargin: _parseDouble(data['bottomMargin'], defaults.bottomMargin),
      indent: _parseDouble(data['indent'], defaults.indent),
      maxColumnCount:
          double.tryParse(data['maxColumnCount']?.toString() ?? '')?.toInt() ??
              defaults.maxColumnCount,
      headingFontSize:
          _parseDouble(data['headingFontSize'], defaults.headingFontSize),
      columnThreshold:
          _parseDouble(data['columnThreshold'], defaults.columnThreshold),
      readingLineStyle:
          ReadingLineStyle.fromCode(data['readingLineStyle']?.toString()).code,
      readingLineColor:
          ReadingLineColor.fromCode(data['readingLineColor']?.toString()).code,
      readingLineOpacity: _parseClampedDouble(
        data['readingLineOpacity'],
        fallback: defaultReadingLineOpacity,
        min: minReadingLineOpacity,
        max: maxReadingLineOpacity,
      ),
      readingLineThickness: _parseClampedDouble(
        data['readingLineThickness'],
        fallback: defaultReadingLineThickness,
        min: minReadingLineThickness,
        max: maxReadingLineThickness,
      ),
      readingLineSize: _parseClampedDouble(
        data['readingLineSize'],
        fallback: defaultReadingLineSize,
        min: minReadingLineSize,
        max: maxReadingLineSize,
      ),
      readingLineOffset: _parseClampedDouble(
        data['readingLineOffset'],
        fallback: defaultReadingLineOffset,
        min: minReadingLineOffset,
        max: maxReadingLineOffset,
      ),
    );
  }
}
