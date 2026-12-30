import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

const String kAppVersion = '0.5.1';
const int kAppBuild = 6;

const List<String> kChangelog = [
  'v0.5.1 (Build 6) — Outlines / Marks / Notes eliptik çerçeve sol kenar boşluğu genişletildi; kapsül hizalaması ve dar panel taşma koruması yenilendi.',
  'v0.5.0 (Build 5) — Gerçek Liquid Glass optik arka plan + 0–100 şeffaflık çubuğu, genişleyen + balonu, çift yönlü manuel sütun genişletme, Annotate/Fill&Sign/Grid/Aa popoverları, My Files tam dosya işlemleri ve Workspace bağlantı çizgileri.',
  'v0.4.0 (Build 4) — İlk dual-mode PDF Expert + LiquidText kabuğu ve tema anahtarı.',
];

void main() {
  runApp(const MpdfApp());
}

enum AppSection { home, tools, myFiles, settings, reader }

enum BaseThemeMode { lightMat, darkOled, sepia }

enum InspectorTab { outlines, bookmarks, annotations }

enum ReadingAxis { vertical, horizontal }

enum PageLayoutMode { single, twoPages }

enum ToolbarSnapEdge { right, left, top }

enum FileViewMode { grid, list }

enum HomeBlockId { openFile, tools, recents, favorites }

enum AnnotateTool {
  select,
  highlight,
  underline,
  strike,
  text,
  pen,
  marker,
  eraser,
  note,
  shapes,
}

enum ShapeKind { rect, circle, arrow, line }

enum ReaderModePill { none, annotate, fillAndSign, export }

class ThemeSpec {
  const ThemeSpec({
    required this.base,
    required this.glassEnabled,
    required this.transparency, // 0..100
  });

  final BaseThemeMode base;
  final bool glassEnabled;
  final double transparency;

  bool get isDark => base == BaseThemeMode.darkOled;

  double get tNorm => (transparency / 100.0).clamp(0.0, 1.0).toDouble();

  double get blurSigma => glassEnabled ? (6.0 + tNorm * 22.0) : 0.0;

  double get surfaceAlpha {
    if (!glassEnabled) return 1.0;
    // 0 -> neredeyse mat (0.94), 100 -> kristal şeffaf (0.28)
    return (0.94 - tNorm * 0.66).clamp(0.26, 0.96).toDouble();
  }

  Color get canvasBg => switch (base) {
        BaseThemeMode.lightMat => const Color(0xFFE7EDF6),
        BaseThemeMode.darkOled => const Color(0xFF020408),
        BaseThemeMode.sepia => const Color(0xFFE9DFCA),
      };

  Color get pageBg => switch (base) {
        BaseThemeMode.lightMat => const Color(0xFFFFFFFF),
        BaseThemeMode.darkOled => const Color(0xFF101319),
        BaseThemeMode.sepia => const Color(0xFFFBF4E5),
      };

  Color get chromeTint => switch (base) {
        BaseThemeMode.lightMat => const Color(0xFFF6F9FE),
        BaseThemeMode.darkOled => const Color(0xFF121824),
        BaseThemeMode.sepia => const Color(0xFFF5EBDA),
      };

  Color get borderColor => switch (base) {
        BaseThemeMode.lightMat => const Color(0xFFD2DAE7),
        BaseThemeMode.darkOled => const Color(0xFF283142),
        BaseThemeMode.sepia => const Color(0xFFD2C3A7),
      };

  Color get accent => switch (base) {
        BaseThemeMode.lightMat => const Color(0xFF1B6EF3),
        BaseThemeMode.darkOled => const Color(0xFF4C8DFF),
        BaseThemeMode.sepia => const Color(0xFF9C5B2B),
      };

  Color get textPrimary =>
      isDark ? const Color(0xFFF1F4FA) : const Color(0xFF191D24);

  Color get textSecondary =>
      isDark ? const Color(0xFF9AA5B8) : const Color(0xFF5A6475);
}

class OutlineNode {
  OutlineNode({
    required this.title,
    required this.page,
    this.children = const [],
    this.expanded = true,
  });

  final String title;
  final int page;
  final List<OutlineNode> children;
  bool expanded;
}

class PageAnnotationItem {
  PageAnnotationItem({
    required this.id,
    required this.page,
    required this.toolLabel,
    required this.snippet,
    required this.color,
    required this.position,
    this.isStamp = false,
    this.isSignature = false,
    this.signatureStrokes = const [],
    this.shapeKind,
  });

  final String id;
  final int page;
  final String toolLabel;
  final String snippet;
  final Color color;
  final Offset position;
  final bool isStamp;
  final bool isSignature;
  final List<List<Offset>> signatureStrokes;
  final ShapeKind? shapeKind;
}

class PdfTabItem {
  PdfTabItem({
    required this.id,
    required this.title,
    required this.folder,
    required this.path,
    required this.pageCount,
    required this.sizeLabel,
    required this.createdAt,
    required this.modifiedAt,
    this.subject = '',
    this.keywords = '',
    this.producer = 'mpdf Engine',
    this.pageSize = 'A4 • All pages',
    this.currentPage = 1,
    this.history = const [],
    this.bookmarks = const [],
    this.favorite = false,
    this.unread = false,
    this.colorTag,
    this.isBlank = false,
    this.pageRotations = const {},
    this.deletedPages = const {},
  });

  final String id;
  String title;
  String folder;
  final String path;
  int pageCount;
  final String sizeLabel;
  final String createdAt;
  String modifiedAt;
  String subject;
  String keywords;
  String producer;
  String pageSize;
  int currentPage;
  List<int> history;
  List<int> bookmarks;
  bool favorite;
  bool unread;
  Color? colorTag;
  final bool isBlank;
  Map<int, int> pageRotations;
  Set<int> deletedPages;
}

class WorkspaceBubble {
  WorkspaceBubble({
    required this.id,
    required this.docTitle,
    required this.page,
    required this.text,
    required this.linkTarget,
    required this.position,
    required this.color,
  });

  final String id;
  final String docTitle;
  int page;
  String text;
  String linkTarget;
  Offset position;
  Color color;
}

class WorkspaceLink {
  const WorkspaceLink({required this.fromId, required this.toId});
  final String fromId;
  final String toId;
}

class DeletedFileEntry {
  DeletedFileEntry({required this.doc, required this.deletedAt});
  final PdfTabItem doc;
  final String deletedAt;
}

class _LiquidAmbientBackground extends StatelessWidget {
  const _LiquidAmbientBackground({
    required this.spec,
    required this.child,
  });

  final ThemeSpec spec;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final showOrbs = spec.glassEnabled;
    final orbStrength = 0.25 + spec.tNorm * 0.48;

    List<Color> orbColors;
    switch (spec.base) {
      case BaseThemeMode.lightMat:
        orbColors = [
          const Color(0xFF4F9CFF).withValues(alpha: orbStrength * 0.72),
          const Color(0xFFA78BFA).withValues(alpha: orbStrength * 0.58),
          const Color(0xFF38BDF8).withValues(alpha: orbStrength * 0.55),
          const Color(0xFFF472B6).withValues(alpha: orbStrength * 0.34),
        ];
      case BaseThemeMode.darkOled:
        orbColors = [
          const Color(0xFF1D4ED8).withValues(alpha: orbStrength * 0.65),
          const Color(0xFF6D28D9).withValues(alpha: orbStrength * 0.48),
          const Color(0xFF0E7490).withValues(alpha: orbStrength * 0.52),
          const Color(0xFF0F766E).withValues(alpha: orbStrength * 0.35),
        ];
      case BaseThemeMode.sepia:
        orbColors = [
          const Color(0xFFF59E0B).withValues(alpha: orbStrength * 0.42),
          const Color(0xFFFB7185).withValues(alpha: orbStrength * 0.24),
          const Color(0xFFD97706).withValues(alpha: orbStrength * 0.36),
          const Color(0xFF92400E).withValues(alpha: orbStrength * 0.22),
        ];
    }

    return ColoredBox(
      color: spec.canvasBg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (showOrbs) ...[
            Positioned(
              left: -120,
              top: -90,
              child: _AmbientOrb(size: 460, color: orbColors[0]),
            ),
            Positioned(
              right: -110,
              top: 60,
              child: _AmbientOrb(size: 420, color: orbColors[1]),
            ),
            Positioned(
              left: 220,
              bottom: -140,
              child: _AmbientOrb(size: 500, color: orbColors[2]),
            ),
            Positioned(
              right: 120,
              bottom: -80,
              child: _AmbientOrb(size: 360, color: orbColors[3]),
            ),
          ],
          child,
        ],
      ),
    );
  }
}

class _AmbientOrb extends StatelessWidget {
  const _AmbientOrb({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0.0)],
          ),
        ),
      ),
    );
  }
}

class LiquidGlassSurface extends StatelessWidget {
  const LiquidGlassSurface({
    super.key,
    required this.child,
    required this.spec,
    this.tint,
    this.radius = 18,
    this.padding,
    this.borderWidth,
    this.elevated = true,
  });

  final Widget child;
  final ThemeSpec spec;
  final Color? tint;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final double? borderWidth;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final baseTint = tint ?? spec.chromeTint;
    final glass = spec.glassEnabled;
    final fillAlpha = spec.surfaceAlpha;
    final rimAlpha = spec.isDark
        ? (0.14 + spec.tNorm * 0.24)
        : (0.48 + spec.tNorm * 0.36);

    final decoration = BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      color: glass ? null : baseTint,
      gradient: glass
          ? LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: spec.isDark ? 0.16 : 0.56),
                baseTint.withValues(alpha: fillAlpha),
                Colors.white.withValues(alpha: spec.isDark ? 0.05 : 0.22),
              ],
              stops: const [0.0, 0.45, 1.0],
            )
          : null,
      border: Border.all(
        color: glass
            ? Colors.white.withValues(alpha: rimAlpha.clamp(0.12, 0.88).toDouble())
            : spec.borderColor,
        width: borderWidth ?? (glass ? 1.2 : 1.0),
      ),
      boxShadow: elevated
          ? [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: glass
                      ? (spec.isDark ? 0.42 : 0.13)
                      : (spec.isDark ? 0.28 : 0.06),
                ),
                blurRadius: glass ? 28 : 10,
                offset: const Offset(0, 10),
              ),
              if (glass && !spec.isDark)
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.45),
                  blurRadius: 1,
                  offset: const Offset(0, -1),
                ),
            ]
          : null,
    );

    final content = Container(
      padding: padding,
      decoration: decoration,
      child: Material(
        type: MaterialType.transparency,
        child: child,
      ),
    );

    if (!glass) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: content,
      );
    }

    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: spec.blurSigma,
            sigmaY: spec.blurSigma,
          ),
          child: content,
        ),
      ),
    );
  }
}

class _GlassSegmentedPill extends StatelessWidget {
  const _GlassSegmentedPill({
    required this.spec,
    required this.items,
    required this.selectedIndex,
    required this.onChanged,
  });

  final ThemeSpec spec;
  final List<(IconData, String)> items;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 42,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: spec.isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.black.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(21),
        border: Border.all(
          color: spec.glassEnabled
              ? Colors.white.withValues(alpha: spec.isDark ? 0.16 : 0.55)
              : spec.borderColor,
        ),
      ),
      child: Row(
        children: [
          for (int i = 0; i < items.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  decoration: BoxDecoration(
                    color: i == selectedIndex
                        ? (spec.isDark
                            ? spec.accent.withValues(alpha: 0.34)
                            : Colors.white.withValues(alpha: spec.glassEnabled ? 0.90 : 1.0))
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(17),
                    border: i == selectedIndex
                        ? Border.all(
                            color: spec.isDark
                                ? spec.accent.withValues(alpha: 0.55)
                                : Colors.white.withValues(alpha: 0.9),
                          )
                        : null,
                    boxShadow: i == selectedIndex
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.09),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            items[i].$1,
                            size: 14,
                            color: i == selectedIndex ? spec.accent : spec.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            items[i].$2,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: i == selectedIndex ? FontWeight.w700 : FontWeight.w500,
                              color: i == selectedIndex ? spec.textPrimary : spec.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ColumnResizeHandle extends StatelessWidget {
  const _ColumnResizeHandle({
    required this.spec,
    required this.onDragDelta,
  });

  final ThemeSpec spec;
  final ValueChanged<double> onDragDelta;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: (d) => onDragDelta(d.delta.dx),
        child: SizedBox(
          width: 14,
          child: Center(
            child: Container(
              width: 4,
              height: 44,
              decoration: BoxDecoration(
                color: spec.textSecondary.withValues(alpha: 0.38),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MpdfApp extends StatelessWidget {
  const MpdfApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'mpdf',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF1B6EF3),
      ),
      home: const MpdfShell(),
    );
  }
}

class MpdfShell extends StatefulWidget {
  const MpdfShell({super.key});

  @override
  State<MpdfShell> createState() => _MpdfShellState();
}

class _MpdfShellState extends State<MpdfShell> with SingleTickerProviderStateMixin {
  AppSection _section = AppSection.home;
  BaseThemeMode _baseTheme = BaseThemeMode.lightMat;
  bool _glassEnabled = true;
  double _glassTransparency = 64.0;
  FileViewMode _fileViewMode = FileViewMode.grid;

  List<HomeBlockId> _homeOrder = [
    HomeBlockId.openFile,
    HomeBlockId.tools,
    HomeBlockId.recents,
    HomeBlockId.favorites,
  ];

  bool _hintDismissed = false;
  bool _sidebarOpen = true;
  bool _verticalTabs = false;
  double _leftColumnWidth = 200.0;
  double _workspaceWidth = 340.0;
  double _inspectorWidth = 340.0;

  bool _immersiveMode = false;
  double _pageZoom = 1.0;

  // Okuyucu mod & araç durumları
  ReaderModePill _modePill = ReaderModePill.none;
  bool _workspaceOpen = false;
  bool _inspectorOpen = false;
  bool _searchOpen = false;
  bool _gridViewOpen = false;
  bool _gridSelectMode = false;
  final Set<int> _selectedGridPages = {};
  final List<int> _copiedGridPages = [];

  InspectorTab _inspectorTab = InspectorTab.outlines;
  final TextEditingController _searchCtrl = TextEditingController();

  ReadingAxis _readingAxis = ReadingAxis.vertical;
  PageLayoutMode _pageLayout = PageLayoutMode.single;
  double _readerBrightness = 1.0;
  bool _resizeMargins = false;
  bool _hideMargins = false;
  bool _keepScreenAwake = true;
  bool _ttsActive = false;
  bool _ttsPlaying = false;
  Timer? _ttsTimer;
  double _ttsProgress = 0.25;

  // Annotate araç çubuğu & ayar popoverı
  AnnotateTool _activeTool = AnnotateTool.highlight;
  ToolbarSnapEdge _toolbarEdge = ToolbarSnapEdge.right;
  bool _showToolOptions = false;
  Color _toolColor = const Color(0xFFFFD60A);
  double _toolOpacity = 0.85;
  double _strokeWidth = 2.5;
  bool _penVariableTip = true;
  bool _penConvertToText = false;
  bool _eraserWholeStroke = true;
  String _textFont = 'Helvetica';
  String _textWeight = 'Regular';
  double _textSize = 13.0;
  ShapeKind _shapeKind = ShapeKind.rect;
  bool _shapeDashed = false;
  Color _shapeFill = Colors.transparent;
  final List<AnnotateTool> _enabledAnnotateTools = List<AnnotateTool>.from(AnnotateTool.values);

  // Fill & Sign
  String _activeSignTool = 'Signature';
  List<List<Offset>> _savedSignatureStrokes = [];
  DateTime _selectedSignDate = DateTime(2026, 12, 30);
  String _selectedStamp = 'APPROVED';

  // Scrubber (3 sn auto-hide)
  bool _scrubberVisible = false;
  bool _draggingScrubber = false;
  Timer? _scrubberTimer;

  // Genişleyen + balonu
  bool _addPopoverOpen = false;
  late final AnimationController _fabAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  // Aksiyonlu cam toast
  String? _toastMessage;
  String? _toastDocId;
  Timer? _toastTimer;

  // Workspace tuvali
  String? _selectedBubbleId;
  String? _connectingFromBubbleId;
  final TransformationController _workspaceTransform = TransformationController();
  final List<WorkspaceBubble> _bubbles = [
    WorkspaceBubble(
      id: 'b1',
      docTitle: 'LVO',
      page: 5,
      text: 'CAT II DH 100–199 ft; minimum RVR 300/400/450 m.',
      linkTarget: 'p.5',
      position: const Offset(36, 48),
      color: const Color(0xFFFFF1A8),
    ),
    WorkspaceBubble(
      id: 'b2',
      docTitle: 'FCOM 210824',
      page: 881,
      text: '180 NM içinde QNH kutuları amber; CPC basınçlandırma kontrolü.',
      linkTarget: 'p.881',
      position: const Offset(300, 120),
      color: const Color(0xFFD8ECFF),
    ),
  ];
  final List<WorkspaceLink> _bubbleLinks = [
    const WorkspaceLink(fromId: 'b1', toId: 'b2'),
  ];

  // Dosyalama sistemi
  final List<String> _folders = ['Inbox', 'My Files', 'FCOM / Manuals', 'LVO Notes'];
  String _activeFolder = 'Inbox';
  final List<DeletedFileEntry> _recentlyDeleted = [];

  final List<PdfTabItem> _docs = [
    PdfTabItem(
      id: 'd1',
      title: 'LVO',
      folder: 'LVO Notes',
      path: 'local://LVO.pdf',
      pageCount: 121,
      sizeLabel: '5.9 MB',
      createdAt: '2026-12-19 08:32',
      modifiedAt: '2026-12-30 10:02',
      subject: 'Airbus A320 CAT II / CAT III compilation',
      keywords: 'LVO, CAT II, CAT III, RVR, DH, autoland',
      currentPage: 28,
      bookmarks: [5, 28, 64],
      favorite: true,
    ),
    PdfTabItem(
      id: 'd2',
      title: 'FCOM 210824',
      folder: 'FCOM / Manuals',
      path: 'local://FCOM_210824.pdf',
      pageCount: 5490,
      sizeLabel: '48.2 MB',
      createdAt: '2024-11-22 14:15',
      modifiedAt: '2026-12-28 19:40',
      subject: 'Flight Crew Operating Manual A318/A319/A320/A321',
      keywords: 'FCOM, QNH, QRH, abnormal, normal',
      currentPage: 881,
      bookmarks: [16, 120, 881, 1490],
      favorite: true,
    ),
    PdfTabItem(
      id: 'd3',
      title: 'CUINT_LT',
      folder: 'Inbox',
      path: 'local://CUINT_LT.pdf',
      pageCount: 44,
      sizeLabel: '4.1 MB',
      createdAt: '2026-12-17 11:05',
      modifiedAt: '2026-12-29 21:10',
      currentPage: 12,
      bookmarks: [12],
      unread: true,
    ),
    PdfTabItem(
      id: 'd4',
      title: 'Tartışma_Konuları_Çalışma_Notları',
      folder: 'Inbox',
      path: 'local://Tartisma_Notlari.pdf',
      pageCount: 18,
      sizeLabel: '1.8 MB',
      createdAt: '2026-12-18 16:44',
      modifiedAt: '2026-12-24 09:12',
      currentPage: 3,
    ),
  ];

  final List<PdfTabItem> _openTabs = [];
  int _activeTabIndex = 0;

  // Anotasyon deposu (doküman id -> liste)
  final Map<String, List<PageAnnotationItem>> _annotationsByDoc = {};
  final List<PageAnnotationItem> _undoStack = [];
  final List<PageAnnotationItem> _redoStack = [];

  // İçindekiler ağacı
  final List<OutlineNode> _outlines = [
    OutlineNode(
      title: '1. General & Limitations',
      page: 1,
      children: [
        OutlineNode(title: '1.1 Operational Approval', page: 5),
        OutlineNode(title: '1.2 Crew Qualification', page: 12),
      ],
    ),
    OutlineNode(
      title: '2. CAT II / III Procedures',
      page: 28,
      children: [
        OutlineNode(title: '2.1 Determination of DH', page: 28),
        OutlineNode(title: '2.2 RVR Table & Minimums', page: 34),
        OutlineNode(title: '2.3 PF / PM Callouts', page: 42),
      ],
    ),
    OutlineNode(
      title: '3. Abnormal & QRH',
      page: 64,
      children: [
        OutlineNode(title: '3.1 Downgraded Equipment', page: 72),
        OutlineNode(title: '3.2 Fuel Gravity Feed', page: 881),
      ],
    ),
    OutlineNode(title: '4. Filing Instructions & Rev', page: 1490),
  ];

  @override
  void initState() {
    super.initState();
    _openTabs.addAll([_docs[0], _docs[1]]);
    _annotationsByDoc['d1'] = [
      PageAnnotationItem(
        id: 'an1',
        page: 5,
        toolLabel: 'Highlight',
        snippet: 'CAT II DH 100 ft ≤ DH < 200 ft onaylı meydan şartı.',
        color: const Color(0xFFFFD60A),
        position: const Offset(0.10, 0.24),
      ),
      PageAnnotationItem(
        id: 'an2',
        page: 28,
        toolLabel: 'Underline',
        snippet: 'Check applicable aircraft capability (CAT 3 SINGLE / DUAL).',
        color: const Color(0xFFFF453A),
        position: const Offset(0.12, 0.36),
      ),
      PageAnnotationItem(
        id: 'an3',
        page: 28,
        toolLabel: 'Stamp',
        snippet: 'APPROVED',
        color: const Color(0xFF22A06B),
        position: const Offset(0.32, 0.56),
        isStamp: true,
      ),
    ];
    _annotationsByDoc['d2'] = [
      PageAnnotationItem(
        id: 'an4',
        page: 881,
        toolLabel: 'Highlight',
        snippet: 'Uplink wind data inserting note for CRZ/DESC phases.',
        color: const Color(0xFF38BDF8),
        position: const Offset(0.12, 0.30),
      ),
    ];
  }

  @override
  void dispose() {
    _scrubberTimer?.cancel();
    _ttsTimer?.cancel();
    _toastTimer?.cancel();
    _fabAnim.dispose();
    _searchCtrl.dispose();
    _workspaceTransform.dispose();
    super.dispose();
  }

  ThemeSpec get _spec => ThemeSpec(
        base: _baseTheme,
        glassEnabled: _glassEnabled,
        transparency: _glassTransparency,
      );

  PdfTabItem? get _activeTab =>
      _openTabs.isEmpty ? null : _openTabs[_activeTabIndex.clamp(0, _openTabs.length - 1)];

  List<PageAnnotationItem> _docAnnotations(String docId) =>
      _annotationsByDoc.putIfAbsent(docId, () => []);

  void _showToast(String message, {String? docId}) {
    _toastTimer?.cancel();
    setState(() {
      _toastMessage = message;
      _toastDocId = docId;
    });
    _toastTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) {
        setState(() {
          _toastMessage = null;
          _toastDocId = null;
        });
      }
    });
  }

  void _toggleAddPopover([bool? force]) {
    final next = force ?? !_addPopoverOpen;
    setState(() => _addPopoverOpen = next);
    if (next) {
      _fabAnim.forward();
    } else {
      _fabAnim.reverse();
    }
  }

  void _triggerScrubber() {
    if (!mounted) return;
    setState(() => _scrubberVisible = true);
    _scrubberTimer?.cancel();
    _scrubberTimer = Timer(const Duration(seconds: 3), () {
      if (!_draggingScrubber && mounted) {
        setState(() => _scrubberVisible = false);
      }
    });
  }

  void _jumpToPage(int target, {bool pushHistory = true}) {
    final tab = _activeTab;
    if (tab == null) return;
    final clamped = target.clamp(1, tab.pageCount);
    if (clamped == tab.currentPage) return;
    setState(() {
      if (pushHistory) {
        tab.history = [...tab.history, tab.currentPage];
      }
      tab.currentPage = clamped;
    });
    _triggerScrubber();
  }

  void _goBackHistory() {
    final tab = _activeTab;
    if (tab == null || tab.history.isEmpty) return;
    final copy = [...tab.history];
    final prev = copy.removeLast();
    setState(() {
      tab.history = copy;
      tab.currentPage = prev;
    });
  }

  void _openDoc(PdfTabItem doc) {
    final idx = _openTabs.indexWhere((t) => t.id == doc.id);
    setState(() {
      doc.unread = false;
      if (idx >= 0) {
        _activeTabIndex = idx;
      } else {
        _openTabs.add(doc);
        _activeTabIndex = _openTabs.length - 1;
      }
      _section = AppSection.reader;
      _immersiveMode = false;
      _addPopoverOpen = false;
    });
    _fabAnim.reverse();
  }

  void _closeTab(int index) {
    if (index < 0 || index >= _openTabs.length) return;
    setState(() {
      _openTabs.removeAt(index);
      if (_openTabs.isEmpty) {
        _activeTabIndex = 0;
        _section = AppSection.home;
      } else if (_activeTabIndex >= _openTabs.length) {
        _activeTabIndex = _openTabs.length - 1;
      }
    });
  }

  Future<void> _pickFiles() async {
    _toggleAddPopover(false);
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        allowMultiple: true,
      );
      if (res == null || res.files.isEmpty) return;
      final now = '2026-12-30 11:05';
      PdfTabItem? last;
      setState(() {
        for (final f in res.files) {
          final clean = f.name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
          final item = PdfTabItem(
            id: '${DateTime.now().microsecondsSinceEpoch}-${f.name}',
            title: clean.isEmpty ? f.name : clean,
            folder: _activeFolder,
            path: f.path ?? f.name,
            pageCount: 160,
            sizeLabel: '${(f.size / (1024 * 1024)).clamp(0.1, 999.0).toStringAsFixed(1)} MB',
            createdAt: now,
            modifiedAt: now,
          );
          _docs.insert(0, item);
          _openTabs.add(item);
          last = item;
        }
        _activeTabIndex = _openTabs.length - 1;
        _section = AppSection.reader;
        _immersiveMode = false;
      });
      if (last != null) {
        _showToast('${last!.title} açıldı.', docId: last!.id);
      }
    } catch (_) {
      _showToast('Dosya seçici açılamadı.');
    }
  }

  void _createBlankPdf() {
    _toggleAddPopover(false);
    final doc = PdfTabItem(
      id: 'blank-${DateTime.now().microsecondsSinceEpoch}',
      title: 'Blank PDF ${_docs.length + 1}',
      folder: _activeFolder,
      path: 'local://blank_${_docs.length + 1}.pdf',
      pageCount: 1,
      sizeLabel: '0.1 MB',
      createdAt: '2026-12-30 11:05',
      modifiedAt: '2026-12-30 11:05',
      isBlank: true,
    );
    setState(() {
      _docs.insert(0, doc);
      _openTabs.add(doc);
      _activeTabIndex = _openTabs.length - 1;
      _section = AppSection.reader;
      _immersiveMode = false;
    });
    _showToast('${doc.title} oluşturuldu.', docId: doc.id);
  }

  void _createQuickNote() {
    _toggleAddPopover(false);
    final b = WorkspaceBubble(
      id: 'note-${DateTime.now().microsecondsSinceEpoch}',
      docTitle: _activeTab?.title ?? 'Note',
      page: _activeTab?.currentPage ?? 1,
      text: 'Yeni çalışma notu — düzenlemek için kaleme dokun.',
      linkTarget: 'p.${_activeTab?.currentPage ?? 1}',
      position: Offset(40.0 + (_bubbles.length * 24) % 180, 40.0 + (_bubbles.length * 22) % 140),
      color: const Color(0xFFFFF1A8),
    );
    setState(() {
      _bubbles.add(b);
      _selectedBubbleId = b.id;
      if (_openTabs.isNotEmpty) {
        _section = AppSection.reader;
        _workspaceOpen = true;
      }
    });
    _showToast('Yeni not kartı Workspace\'e eklendi.');
  }

  Future<void> _showCreateFolderDialog() async {
    _toggleAddPopover(false);
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Folder'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Klasör adı'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Oluştur'),
          ),
        ],
      ),
    );
    if (name != null && name.isNotEmpty && !_folders.contains(name)) {
      setState(() {
        _folders.add(name);
        _activeFolder = name;
        _section = AppSection.myFiles;
      });
      _showToast('"$name" klasörü oluşturuldu.');
    }
  }

  Future<void> _openSelectFileModal() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(14),
        child: LiquidGlassSurface(
          spec: _spec,
          radius: 26,
          padding: const EdgeInsets.all(18),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'Select File',
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _QuickSourceTile(
                      spec: _spec,
                      icon: Icons.folder_open,
                      label: 'Files',
                      onTap: () {
                        Navigator.pop(ctx);
                        _pickFiles();
                      },
                    ),
                    _QuickSourceTile(
                      spec: _spec,
                      icon: Icons.inbox_outlined,
                      label: 'Inbox',
                      onTap: () {
                        Navigator.pop(ctx);
                        setState(() {
                          _activeFolder = 'Inbox';
                          _section = AppSection.myFiles;
                        });
                      },
                    ),
                    _QuickSourceTile(
                      spec: _spec,
                      icon: Icons.star_outline,
                      label: 'Favorites',
                      onTap: () {
                        Navigator.pop(ctx);
                        final fav = _docs.where((d) => d.favorite).toList();
                        if (fav.isNotEmpty) _openDoc(fav.first);
                      },
                    ),
                    _QuickSourceTile(
                      spec: _spec,
                      icon: Icons.cloud_outlined,
                      label: 'Connections',
                      onTap: () {
                        Navigator.pop(ctx);
                        _showToast('Bulut bağlantıları hazır: Google Drive / Dropbox');
                      },
                    ),
                  ],
                ),
                const Divider(height: 22),
                Text(
                  'Recents',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _spec.textSecondary),
                ),
                const SizedBox(height: 6),
                for (final doc in _docs.take(4))
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                    leading: const Icon(Icons.picture_as_pdf, color: Color(0xFFD93829)),
                    title: Text(doc.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text('${doc.pageCount} sayfa • ${doc.sizeLabel}'),
                    trailing: const Icon(Icons.chevron_right, size: 18),
                    onTap: () {
                      Navigator.pop(ctx);
                      _openDoc(doc);
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openCustomizeHomeSheet() async {
    final draft = List<HomeBlockId>.from(_homeOrder);
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => Dialog(
          backgroundColor: Colors.transparent,
          child: LiquidGlassSurface(
            spec: _spec,
            radius: 26,
            padding: const EdgeInsets.all(18),
            child: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Text('Customize Home', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Bölümleri sürükleyerek sırasını değiştir:',
                    style: TextStyle(fontSize: 12, color: _spec.textSecondary),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 250,
                    child: ReorderableListView(
                      onReorder: (oldIndex, newIndex) {
                        setLocal(() {
                          if (newIndex > oldIndex) newIndex -= 1;
                          final item = draft.removeAt(oldIndex);
                          draft.insert(newIndex, item);
                        });
                      },
                      children: [
                        for (final id in draft)
                          Container(
                            key: ValueKey(id),
                            margin: const EdgeInsets.only(bottom: 8),
                            decoration: BoxDecoration(
                              color: _spec.isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : Colors.white.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: _spec.borderColor),
                            ),
                            child: ListTile(
                              dense: true,
                              leading: const Icon(Icons.drag_indicator),
                              title: Text(switch (id) {
                                HomeBlockId.openFile => 'Open File',
                                HomeBlockId.tools => 'Tools',
                                HomeBlockId.recents => 'Recents',
                                HomeBlockId.favorites => 'Favorites',
                              }),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(
                        onPressed: () {
                          setLocal(() {
                            draft
                              ..clear()
                              ..addAll([
                                HomeBlockId.openFile,
                                HomeBlockId.tools,
                                HomeBlockId.recents,
                                HomeBlockId.favorites,
                              ]);
                          });
                        },
                        child: const Text('Reset'),
                      ),
                      FilledButton(
                        onPressed: () {
                          setState(() => _homeOrder = draft);
                          Navigator.pop(ctx);
                        },
                        child: const Text('Done'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showGoToPageDialog() async {
    final tab = _activeTab;
    if (tab == null) return;
    final ctrl = TextEditingController(text: '${tab.currentPage}');
    final page = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Go to Page'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: '1 – ${tab.pageCount}',
            suffixText: '/ ${tab.pageCount}',
          ),
          onSubmitted: (v) => Navigator.pop(ctx, int.tryParse(v.trim())),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text.trim())),
            child: const Text('Git'),
          ),
        ],
      ),
    );
    if (page != null) _jumpToPage(page);
  }

  Future<void> _showFileActionPopover(PdfTabItem doc) async {
    final colors = const [
      Color(0xFFFF453A),
      Color(0xFFFF9F0A),
      Color(0xFFFFD60A),
      Color(0xFF30D158),
      Color(0xFF0A84FF),
      Color(0xFFBF5AF2),
    ];

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.82),
            child: LiquidGlassSurface(
              spec: _spec,
              radius: 26,
              padding: const EdgeInsets.all(14),
              child: ListView(
                shrinkWrap: true,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.picture_as_pdf, size: 32, color: Color(0xFFD93829)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              doc.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                            ),
                            Text(
                              '${doc.sizeLabel} • PDF • ${doc.modifiedAt}',
                              style: TextStyle(fontSize: 12, color: _spec.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      for (final act in const [
                        (Icons.share_outlined, 'Share'),
                        (Icons.email_outlined, 'Email'),
                        (Icons.file_upload_outlined, 'Upload'),
                      ])
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () {
                                Navigator.pop(ctx);
                                _showToast('${doc.title}: ${act.$2} hazır.', docId: doc.id);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                decoration: BoxDecoration(
                                  color: _spec.isDark
                                      ? Colors.white.withValues(alpha: 0.08)
                                      : Colors.black.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Column(
                                  children: [
                                    Icon(act.$1, size: 20),
                                    const SizedBox(height: 4),
                                    Text(act.$2, style: const TextStyle(fontSize: 12)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const Divider(height: 20),
                  ListTile(
                    dense: true,
                    leading: Icon(doc.unread ? Icons.mark_email_read_outlined : Icons.mark_email_unread_outlined),
                    title: Text(doc.unread ? 'Mark as Read' : 'Mark as Unread'),
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() => doc.unread = !doc.unread);
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.transform),
                    title: const Text('Convert to Word / Image'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showToast('${doc.title} dönüştürme kuyruğuna eklendi.', docId: doc.id);
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.compress),
                    title: const Text('Reduce File Size'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showToast('${doc.title} optimize edildi.', docId: doc.id);
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.edit_outlined),
                    title: const Text('Rename'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _renameDocDialog(doc);
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.drive_file_move_outlined),
                    title: const Text('Move to'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showFolderPickerDialog(doc, isCopy: false);
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.copy),
                    title: const Text('Copy to'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showFolderPickerDialog(doc, isCopy: true);
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.control_point_duplicate),
                    title: const Text('Duplicate'),
                    onTap: () {
                      Navigator.pop(ctx);
                      final copy = PdfTabItem(
                        id: 'dup-${DateTime.now().microsecondsSinceEpoch}',
                        title: '${doc.title} copy',
                        folder: doc.folder,
                        path: doc.path,
                        pageCount: doc.pageCount,
                        sizeLabel: doc.sizeLabel,
                        createdAt: '2026-12-30 11:05',
                        modifiedAt: '2026-12-30 11:05',
                      );
                      setState(() => _docs.insert(0, copy));
                      _showToast('"${copy.title}" oluşturuldu.', docId: copy.id);
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.archive_outlined),
                    title: const Text('Compress to ZIP'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showToast('${doc.title}.zip hazırlandı.', docId: doc.id);
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Row(
                      children: [
                        const Text('Highlight Tag:', style: TextStyle(fontSize: 13)),
                        const Spacer(),
                        for (final c in colors)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: GestureDetector(
                              onTap: () {
                                setState(() => doc.colorTag = doc.colorTag == c ? null : c);
                                Navigator.pop(ctx);
                              },
                              child: Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: c,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: doc.colorTag == c ? _spec.textPrimary : Colors.transparent,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  ListTile(
                    dense: true,
                    leading: Icon(doc.favorite ? Icons.star : Icons.star_border, color: const Color(0xFFFFB300)),
                    title: Text(doc.favorite ? 'Remove from Favorites' : 'Add to Favorites'),
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() => doc.favorite = !doc.favorite);
                      _showToast(
                        doc.favorite ? 'Favorilere eklendi.' : 'Favorilerden çıkarıldı.',
                        docId: doc.id,
                      );
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.info_outline),
                    title: const Text('Show Info'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showFileInfoModal(doc);
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.delete_outline, color: Colors.red),
                    title: const Text('Delete', style: TextStyle(color: Colors.red)),
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() {
                        _recentlyDeleted.insert(
                          0,
                          DeletedFileEntry(doc: doc, deletedAt: '2026-12-30 11:05'),
                        );
                        _docs.removeWhere((d) => d.id == doc.id);
                        _openTabs.removeWhere((t) => t.id == doc.id);
                      });
                      _showToast('"${doc.title}" Silinenler\'e taşındı.');
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _renameDocDialog(PdfTabItem doc) async {
    final ctrl = TextEditingController(text: doc.title);
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Yeni dosya adı'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
    if (res != null && res.isNotEmpty) {
      setState(() => doc.title = res);
      _showToast('Ad güncellendi: $res', docId: doc.id);
    }
  }

  Future<void> _showFolderPickerDialog(PdfTabItem doc, {required bool isCopy}) async {
    String selected = doc.folder;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(isCopy ? 'Copy to' : 'Move to'),
          content: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final f in _folders)
                  ListTile(
                    dense: true,
                    selected: selected == f,
                    leading: const Icon(Icons.folder_outlined),
                    title: Text(f),
                    trailing: selected == f ? const Icon(Icons.check) : null,
                    onTap: () => setLocal(() => selected = f),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                if (isCopy) {
                  final cloned = PdfTabItem(
                    id: 'cpy-${DateTime.now().microsecondsSinceEpoch}',
                    title: doc.title,
                    folder: selected,
                    path: doc.path,
                    pageCount: doc.pageCount,
                    sizeLabel: doc.sizeLabel,
                    createdAt: doc.createdAt,
                    modifiedAt: '2026-12-30 11:05',
                  );
                  setState(() => _docs.insert(0, cloned));
                  _showToast('"$selected" klasörüne kopyalandı.', docId: cloned.id);
                } else {
                  setState(() => doc.folder = selected);
                  _showToast('"$selected" klasörüne taşındı.', docId: doc.id);
                }
              },
              child: Text(isCopy ? 'Copy' : 'Move'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showFileInfoModal(PdfTabItem doc) async {
    final titleCtrl = TextEditingController(text: doc.title);
    final subjectCtrl = TextEditingController(text: doc.subject);
    final kwCtrl = TextEditingController(text: doc.keywords);
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: LiquidGlassSurface(
          spec: _spec,
          radius: 24,
          padding: const EdgeInsets.all(20),
          child: SizedBox(
            width: 390,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text('File Info', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                      const Spacer(),
                      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
                    ],
                  ),
                  const Divider(),
                  _infoRow('Type', 'PDF'),
                  _infoRow('Size', doc.sizeLabel),
                  _infoRow('Pages', '${doc.pageCount}'),
                  _infoRow('Created', doc.createdAt),
                  _infoRow('Modified', doc.modifiedAt),
                  _infoRow('Producer', doc.producer),
                  _infoRow('Page Size', doc.pageSize),
                  const SizedBox(height: 12),
                  const Text('METADATA', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(labelText: 'Title'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: subjectCtrl,
                    decoration: const InputDecoration(labelText: 'Subject'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: kwCtrl,
                    decoration: const InputDecoration(labelText: 'Keywords'),
                  ),
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      onPressed: () {
                        setState(() {
                          doc.title = titleCtrl.text.trim().isEmpty ? doc.title : titleCtrl.text.trim();
                          doc.subject = subjectCtrl.text.trim();
                          doc.keywords = kwCtrl.text.trim();
                          doc.modifiedAt = '2026-12-30 11:05';
                        });
                        Navigator.pop(ctx);
                        _showToast('Metadata kaydedildi.', docId: doc.id);
                      },
                      child: const Text('Kaydet'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoRow(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 90,
            child: Text(k, style: TextStyle(fontSize: 13, color: _spec.textSecondary)),
          ),
          Expanded(child: Text(v, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
        ],
      ),
    );
  }

  Future<void> _showSignaturePad() async {
    final strokes = List<List<Offset>>.from(
      _savedSignatureStrokes.map((s) => List<Offset>.from(s)),
    );
    Color sigColor = _spec.isDark ? Colors.white : const Color(0xFF102A6B);
    double sigWidth = 3.0;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => Dialog(
          backgroundColor: Colors.transparent,
          child: LiquidGlassSurface(
            spec: _spec,
            radius: 26,
            padding: const EdgeInsets.all(18),
            child: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Text('My Signature', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      const Spacer(),
                      TextButton(
                        onPressed: () => setLocal(() => strokes.clear()),
                        child: const Text('Clear'),
                      ),
                    ],
                  ),
                  Container(
                    height: 200,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _spec.borderColor),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: GestureDetector(
                        onPanStart: (d) => setLocal(() => strokes.add([d.localPosition])),
                        onPanUpdate: (d) => setLocal(() => strokes.last.add(d.localPosition)),
                        child: CustomPaint(
                          painter: _SignaturePainter(
                            strokes: strokes,
                            color: sigColor,
                            strokeWidth: sigWidth,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      for (final c in const [Color(0xFF102A6B), Color(0xFF111111), Color(0xFFD93829)])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: GestureDetector(
                            onTap: () => setLocal(() => sigColor = c),
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: c,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: sigColor == c ? _spec.accent : Colors.black26,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                        ),
                      Expanded(
                        child: Slider(
                          value: sigWidth,
                          min: 1.5,
                          max: 7.0,
                          onChanged: (v) => setLocal(() => sigWidth = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () {
                          setState(() {
                            _savedSignatureStrokes = strokes;
                            _activeSignTool = 'Signature';
                          });
                          Navigator.pop(ctx);
                          _addSignElementToActivePage('Signature', sigColor, strokes: strokes);
                        },
                        child: const Text('Save & Place'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _addSignElementToActivePage(
    String label,
    Color color, {
    bool isStamp = false,
    List<List<Offset>> strokes = const [],
  }) {
    final tab = _activeTab;
    if (tab == null) return;
    final list = _docAnnotations(tab.id);
    final item = PageAnnotationItem(
      id: 'sg-${DateTime.now().microsecondsSinceEpoch}',
      page: tab.currentPage,
      toolLabel: isStamp ? 'Stamp' : label,
      snippet: label,
      color: color,
      position: Offset(0.24 + (list.length % 3) * 0.08, 0.44 + (list.length % 3) * 0.07),
      isStamp: isStamp,
      isSignature: strokes.isNotEmpty,
      signatureStrokes: strokes,
    );
    setState(() {
      list.add(item);
      _undoStack.add(item);
      _redoStack.clear();
    });
  }

  Future<void> _showAaViewSettingsPopover() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 72, 16, 16),
            child: Material(
              color: Colors.transparent,
              child: LiquidGlassSurface(
                spec: _spec,
                radius: 24,
                padding: const EdgeInsets.all(18),
                child: SizedBox(
                  width: 310,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Center(
                        child: Text('View Settings', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Icon(Icons.wb_sunny_outlined, size: 16),
                          Expanded(
                            child: Slider(
                              value: _readerBrightness,
                              min: 0.4,
                              max: 1.0,
                              onChanged: (v) {
                                setLocal(() {});
                                setState(() => _readerBrightness = v);
                              },
                            ),
                          ),
                          const Icon(Icons.wb_sunny, size: 18),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _themeCircle('Day', BaseThemeMode.lightMat, Colors.white, setLocal),
                          _themeCircle('Sepia', BaseThemeMode.sepia, const Color(0xFFF3E6CC), setLocal),
                          _themeCircle('Night', BaseThemeMode.darkOled, const Color(0xFF141820), setLocal),
                        ],
                      ),
                      const Divider(height: 22),
                      Row(
                        children: [
                          Expanded(
                            child: ChoiceChip(
                              label: const Text('Vertical'),
                              selected: _readingAxis == ReadingAxis.vertical,
                              onSelected: (_) {
                                setLocal(() {});
                                setState(() => _readingAxis = ReadingAxis.vertical);
                                _triggerScrubber();
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ChoiceChip(
                              label: const Text('Horizontal'),
                              selected: _readingAxis == ReadingAxis.horizontal,
                              onSelected: (_) {
                                setLocal(() {});
                                setState(() => _readingAxis = ReadingAxis.horizontal);
                                _triggerScrubber();
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: ChoiceChip(
                              label: const Text('Single Page'),
                              selected: _pageLayout == PageLayoutMode.single,
                              onSelected: (_) {
                                setLocal(() {});
                                setState(() => _pageLayout = PageLayoutMode.single);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ChoiceChip(
                              label: const Text('Two Pages'),
                              selected: _pageLayout == PageLayoutMode.twoPages,
                              onSelected: (_) {
                                setLocal(() {});
                                setState(() => _pageLayout = PageLayoutMode.twoPages);
                              },
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Resize Margins'),
                        value: _resizeMargins,
                        onChanged: (v) {
                          setLocal(() {});
                          setState(() => _resizeMargins = v);
                        },
                      ),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Hide Margins'),
                        value: _hideMargins,
                        onChanged: (v) {
                          setLocal(() {});
                          setState(() => _hideMargins = v);
                        },
                      ),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Text to Speech'),
                        value: _ttsActive,
                        onChanged: (v) {
                          setLocal(() {});
                          setState(() {
                            _ttsActive = v;
                            _ttsPlaying = v;
                          });
                          if (v) {
                            _ttsTimer?.cancel();
                            _ttsTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
                              if (mounted && _ttsPlaying) {
                                setState(() => _ttsProgress = (_ttsProgress + 0.02) % 1.0);
                              }
                            });
                          } else {
                            _ttsTimer?.cancel();
                          }
                        },
                      ),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Keep Screen Awake'),
                        value: _keepScreenAwake,
                        onChanged: (v) {
                          setLocal(() {});
                          setState(() => _keepScreenAwake = v);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _themeCircle(String label, BaseThemeMode mode, Color fill, StateSetter setLocal) {
    final active = _baseTheme == mode;
    return GestureDetector(
      onTap: () {
        setLocal(() {});
        setState(() => _baseTheme = mode);
      },
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: fill,
              shape: BoxShape.circle,
              border: Border.all(
                color: active ? _spec.accent : _spec.borderColor,
                width: active ? 2.5 : 1.0,
              ),
            ),
            child: Center(
              child: Text(
                'Aa',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: mode == BaseThemeMode.darkOled ? Colors.white : Colors.black87,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 11)),
        ],
      ),
    );
  }

  Future<void> _showMoreReaderMenu() async {
    final tab = _activeTab;
    if (tab == null) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(14),
        child: LiquidGlassSurface(
          spec: _spec,
          radius: 24,
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: SafeArea(
            child: Wrap(
              children: [
                ListTile(
                  leading: const Icon(Icons.find_in_page_outlined),
                  title: const Text('Go to Page'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showGoToPageDialog();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.save_outlined),
                  title: const Text('Save a Copy'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showToast('${tab.title} kopyası kaydedildi.', docId: tab.id);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.compress),
                  title: const Text('Reduce File Size'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showToast('${tab.title} sıkıştırıldı.', docId: tab.id);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.transform),
                  title: const Text('Convert (Word / Excel / PPT / Image / Text)'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showToast('Dönüştürme menüsü: Word, Excel, PowerPoint, Image, Text');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.translate),
                  title: const Text('Translate'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showToast('Çeviri hazırlanıyor...');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.print_outlined),
                  title: const Text('Print'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showToast('Yazdırma kuyruğu açıldı.');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: const Text('Show Info'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showFileInfoModal(tab);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showCustomizeToolbarDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => Dialog(
          backgroundColor: Colors.transparent,
          child: LiquidGlassSurface(
            spec: _spec,
            radius: 24,
            padding: const EdgeInsets.all(18),
            child: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Customize Toolbar', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in AnnotateTool.values)
                        FilterChip(
                          label: Text(_toolName(t)),
                          selected: _enabledAnnotateTools.contains(t),
                          onSelected: (v) {
                            setLocal(() {
                              if (v) {
                                _enabledAnnotateTools.add(t);
                              } else if (_enabledAnnotateTools.length > 2) {
                                _enabledAnnotateTools.remove(t);
                              }
                            });
                            setState(() {});
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Done'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editBubbleDialog(WorkspaceBubble b) async {
    final textCtrl = TextEditingController(text: b.text);
    final linkCtrl = TextEditingController(text: b.linkTarget);
    Color picked = b.color;
    const palette = [
      Color(0xFFFFF1A8),
      Color(0xFFD8ECFF),
      Color(0xFFD7F5DD),
      Color(0xFFFFD9DF),
      Color(0xFFEDE2FF),
    ];

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Baloncuğu Düzenle'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: textCtrl,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Not / Alıntı Metni'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: linkCtrl,
                decoration: const InputDecoration(labelText: 'Köprü Hedefi (ör. p.28)'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final c in palette)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => setLocal(() => picked = c),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: picked == c ? _spec.accent : Colors.black26,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kaydet')),
          ],
        ),
      ),
    );
    if (saved == true) {
      setState(() {
        if (textCtrl.text.trim().isNotEmpty) b.text = textCtrl.text.trim();
        if (linkCtrl.text.trim().isNotEmpty) {
          b.linkTarget = linkCtrl.text.trim();
          final parsed = int.tryParse(b.linkTarget.replaceAll(RegExp(r'[^0-9]'), ''));
          if (parsed != null) b.page = parsed;
        }
        b.color = picked;
      });
    }
  }

  String _toolName(AnnotateTool t) => switch (t) {
        AnnotateTool.select => 'Select',
        AnnotateTool.highlight => 'Highlight',
        AnnotateTool.underline => 'Underline',
        AnnotateTool.strike => 'Strike',
        AnnotateTool.text => 'Text',
        AnnotateTool.pen => 'Pen',
        AnnotateTool.marker => 'Marker',
        AnnotateTool.eraser => 'Eraser',
        AnnotateTool.note => 'Note',
        AnnotateTool.shapes => 'Shapes',
      };

  IconData _toolIcon(AnnotateTool t) => switch (t) {
        AnnotateTool.select => Icons.near_me_outlined,
        AnnotateTool.highlight => Icons.highlight,
        AnnotateTool.underline => Icons.format_underlined,
        AnnotateTool.strike => Icons.format_strikethrough,
        AnnotateTool.text => Icons.text_fields,
        AnnotateTool.pen => Icons.gesture,
        AnnotateTool.marker => Icons.brush,
        AnnotateTool.eraser => Icons.auto_fix_normal,
        AnnotateTool.note => Icons.sticky_note_2_outlined,
        AnnotateTool.shapes => Icons.crop_square,
      };

  @override
  Widget build(BuildContext context) {
    final spec = _spec;
    return Theme(
      data: ThemeData(
        useMaterial3: true,
        brightness: spec.isDark ? Brightness.dark : Brightness.light,
        colorSchemeSeed: spec.accent,
      ),
      child: Scaffold(
        backgroundColor: spec.canvasBg,
        body: _LiquidAmbientBackground(
          spec: spec,
          child: SafeArea(
            child: Stack(
              children: [
                Column(
                  children: [
                    AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      child: (_immersiveMode || _gridViewOpen)
                          ? const SizedBox.shrink()
                          : _buildTopBar(spec),
                    ),
                    Expanded(
                      child: Row(
                        children: [
                          if (_section != AppSection.reader && _sidebarOpen && !_immersiveMode)
                            _buildHomeSidebar(spec),
                          if (_section == AppSection.reader &&
                              _verticalTabs &&
                              !_immersiveMode &&
                              !_gridViewOpen) ...[
                            SizedBox(width: _leftColumnWidth, child: _buildVerticalTabStrip(spec)),
                            _ColumnResizeHandle(
                              spec: spec,
                              onDragDelta: (dx) {
                                setState(() {
                                  _leftColumnWidth =
                                      (_leftColumnWidth + dx).clamp(140.0, 340.0).toDouble();
                                });
                              },
                            ),
                          ],
                          Expanded(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 240),
                              transitionBuilder: (child, anim) => FadeTransition(
                                opacity: anim,
                                child: SlideTransition(
                                  position: Tween<Offset>(
                                    begin: const Offset(0, 0.02),
                                    end: Offset.zero,
                                  ).animate(CurvedAnimation(
                                    parent: anim,
                                    curve: Curves.easeOutCubic,
                                  )),
                                  child: child,
                                ),
                              ),
                              child: KeyedSubtree(
                                key: ValueKey('${_section.name}-$_gridViewOpen'),
                                child: _gridViewOpen
                                    ? _buildGridView(spec)
                                    : _buildMainContent(spec),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                // Popover dışına tıklayınca kapat
                if (_addPopoverOpen)
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: () => _toggleAddPopover(false),
                      behavior: HitTestBehavior.translucent,
                      child: Container(
                        color: Colors.black.withValues(alpha: spec.isDark ? 0.28 : 0.08),
                      ),
                    ),
                  ),

                // Sağ alt genişleyen + cam balonu
                if (_section != AppSection.reader && !_immersiveMode) ...[
                  Positioned(
                    right: 18,
                    bottom: 84,
                    child: IgnorePointer(
                      ignoring: !_addPopoverOpen,
                      child: ScaleTransition(
                        scale: CurvedAnimation(parent: _fabAnim, curve: Curves.easeOutBack),
                        alignment: Alignment.bottomRight,
                        child: FadeTransition(
                          opacity: _fabAnim,
                          child: _buildAddPopoverBubble(spec),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 18,
                    bottom: 18,
                    child: _buildRotatingPlusFab(spec),
                  ),
                ],

                // Aksiyonlu cam bottom toast
                if (_toastMessage != null)
                  Positioned(
                    left: 20,
                    right: 90,
                    bottom: 18,
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: LiquidGlassSurface(
                        spec: spec,
                        radius: 20,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                _toastMessage!,
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                            ),
                            if (_toastDocId != null) ...[
                              const SizedBox(width: 10),
                              TextButton(
                                onPressed: () {
                                  final matches = _docs.where((d) => d.id == _toastDocId);
                                  if (matches.isNotEmpty) {
                                    _openDoc(matches.first);
                                    setState(() => _modePill = ReaderModePill.annotate);
                                  }
                                },
                                child: const Text('Annotate'),
                              ),
                              TextButton(
                                onPressed: () => setState(() => _toastMessage = null),
                                child: const Text('Show'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(ThemeSpec spec) {
    final isReader = _section == AppSection.reader;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
      child: LiquidGlassSurface(
        spec: spec,
        radius: 20,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              if (isReader) ...[
                TextButton.icon(
                  onPressed: () => setState(() => _section = AppSection.home),
                  icon: const Icon(Icons.chevron_left),
                  label: const Text('Home'),
                ),
                IconButton(
                  tooltip: 'Grid View (Sayfa Yönetimi)',
                  icon: const Icon(Icons.grid_view),
                  onPressed: () => setState(() => _gridViewOpen = true),
                ),
                IconButton(
                  tooltip: _verticalTabs ? 'Yatay Sekmeler' : 'Dikey Sekmeler',
                  icon: Icon(_verticalTabs ? Icons.view_day_outlined : Icons.view_sidebar_outlined),
                  onPressed: () => setState(() => _verticalTabs = !_verticalTabs),
                ),
                const SizedBox(width: 6),
                // Merkez Mod Hapı (Annotate | Fill & Sign | Export | +)
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: spec.isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      _modePillChip('Annotate', ReaderModePill.annotate, spec),
                      _modePillChip('Fill & Sign', ReaderModePill.fillAndSign, spec),
                      _modePillChip('Export', ReaderModePill.export, spec),
                      IconButton(
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        padding: EdgeInsets.zero,
                        tooltip: 'Customize Toolbar',
                        icon: const Icon(Icons.add, size: 18),
                        onPressed: _showCustomizeToolbarDialog,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                IconButton(
                  tooltip: 'Search',
                  icon: Icon(
                    Icons.search,
                    color: _searchOpen ? spec.accent : null,
                  ),
                  onPressed: () => setState(() {
                    _searchOpen = !_searchOpen;
                    if (_searchOpen) _inspectorOpen = false;
                  }),
                ),
                IconButton(
                  tooltip: 'Index (Outlines / Marks / Notes)',
                  icon: Icon(
                    Icons.menu_book_outlined,
                    color: _inspectorOpen ? spec.accent : null,
                  ),
                  onPressed: () => setState(() {
                    _inspectorOpen = !_inspectorOpen;
                    if (_inspectorOpen) _searchOpen = false;
                  }),
                ),
                IconButton(
                  tooltip: 'View Settings (Aa)',
                  icon: const Text('Aa', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  onPressed: _showAaViewSettingsPopover,
                ),
                IconButton(
                  tooltip: 'More',
                  icon: const Icon(Icons.more_horiz),
                  onPressed: _showMoreReaderMenu,
                ),
                const SizedBox(width: 4),
                // Sabit etiketli basılı/basılmamış Workspace butonu
                _FixedWorkspaceToggle(
                  spec: spec,
                  active: _workspaceOpen,
                  onTap: () => setState(() => _workspaceOpen = !_workspaceOpen),
                ),
              ] else ...[
                IconButton(
                  tooltip: 'Sidebar',
                  icon: const Icon(Icons.menu_open),
                  onPressed: () => setState(() => _sidebarOpen = !_sidebarOpen),
                ),
                const Text('mpdf', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                const SizedBox(width: 12),
                _navChip('Home', AppSection.home, spec),
                _navChip('Tools', AppSection.tools, spec),
                _navChip('My Files', AppSection.myFiles, spec),
                _navChip('Settings', AppSection.settings, spec),
                if (_openTabs.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    onPressed: () => setState(() => _section = AppSection.reader),
                    icon: const Icon(Icons.auto_stories_outlined, size: 17),
                    label: Text('${_openTabs.length} Open PDFs'),
                  ),
                ],
                const SizedBox(width: 10),
                if (_section == AppSection.home)
                  TextButton.icon(
                    onPressed: _openCustomizeHomeSheet,
                    icon: const Icon(Icons.tune, size: 17),
                    label: const Text('Customize'),
                  ),
                IconButton(
                  tooltip: 'Görünüm Değiştir',
                  icon: Icon(_fileViewMode == FileViewMode.grid ? Icons.view_list : Icons.grid_view),
                  onPressed: () => setState(() {
                    _fileViewMode = _fileViewMode == FileViewMode.grid
                        ? FileViewMode.list
                        : FileViewMode.grid;
                  }),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _modePillChip(String label, ReaderModePill pill, ThemeSpec spec) {
    final active = _modePill == pill;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          if (pill == ReaderModePill.export) {
            _showMoreReaderMenu();
            return;
          }
          setState(() {
            _modePill = active ? ReaderModePill.none : pill;
            _showToolOptions = false;
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: active ? spec.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? Colors.white : spec.textPrimary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _navChip(String label, AppSection target, ThemeSpec spec) {
    final active = _section == target;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: active,
        onSelected: (_) => setState(() => _section = target),
      ),
    );
  }

  Widget _buildHomeSidebar(ThemeSpec spec) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 0, 10),
      child: SizedBox(
        width: 224,
        child: LiquidGlassSurface(
          spec: spec,
          radius: 22,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          child: ListView(
            children: [
              if (_openTabs.isNotEmpty)
                ListTile(
                  dense: true,
                  leading: Icon(Icons.layers_outlined, color: spec.accent),
                  title: Text('${_openTabs.length} Open PDFs', style: TextStyle(color: spec.accent, fontWeight: FontWeight.w600)),
                  trailing: const Icon(Icons.chevron_right, size: 18),
                  onTap: () => setState(() => _section = AppSection.reader),
                ),
              _sideTile(Icons.home_outlined, 'Home', AppSection.home),
              _sideTile(Icons.build_outlined, 'Tools', AppSection.tools),
              _sideTile(Icons.folder_outlined, 'My Files', AppSection.myFiles),
              const Divider(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Text('RECENTS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: spec.textSecondary)),
              ),
              for (final doc in _docs.take(4))
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.picture_as_pdf, size: 17, color: Color(0xFFD93829)),
                  title: Text(doc.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                  onTap: () => _openDoc(doc),
                ),
              const Divider(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Text('CONNECTIONS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: spec.textSecondary)),
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.cloud_queue, size: 17),
                title: const Text('mcaglarcebi@gmail.com', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12)),
                onTap: () => _showToast('Google Drive bağlantısı hazır.'),
              ),
              const Divider(height: 18),
              _sideTile(Icons.settings_outlined, 'Settings', AppSection.settings),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sideTile(IconData icon, String title, AppSection section) {
    return ListTile(
      dense: true,
      selected: _section == section,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      leading: Icon(icon, size: 19),
      title: Text(title),
      onTap: () => setState(() => _section = section),
    );
  }

  Widget _buildVerticalTabStrip(ThemeSpec spec) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 0, 10),
      child: LiquidGlassSurface(
        spec: spec,
        radius: 18,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        child: Column(
          children: [
            Row(
              children: [
                const SizedBox(width: 6),
                Text('Open PDFs', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: spec.textSecondary)),
                const Spacer(),
                IconButton(
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.add, size: 18),
                  onPressed: _pickFiles,
                ),
              ],
            ),
            const Divider(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: _openTabs.length,
                itemBuilder: (ctx, i) {
                  final active = i == _activeTabIndex;
                  final doc = _openTabs[i];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 4),
                    decoration: BoxDecoration(
                      color: active ? spec.accent.withValues(alpha: 0.16) : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      border: active ? Border.all(color: spec.accent.withValues(alpha: 0.4)) : null,
                    ),
                    child: ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.only(left: 8, right: 2),
                      leading: const Icon(Icons.picture_as_pdf, size: 18, color: Color(0xFFD93829)),
                      title: Text(
                        doc.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                      subtitle: Text('p.${doc.currentPage}/${doc.pageCount}', style: const TextStyle(fontSize: 10.5)),
                      trailing: IconButton(
                        constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.close, size: 15),
                        onPressed: () => _closeTab(i),
                      ),
                      onTap: () => setState(() => _activeTabIndex = i),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMainContent(ThemeSpec spec) => switch (_section) {
        AppSection.home => _buildHome(spec),
        AppSection.tools => _buildToolsPage(spec),
        AppSection.myFiles => _buildMyFilesPage(spec),
        AppSection.settings => _buildSettingsPage(spec),
        AppSection.reader => _buildReaderWorkspace(spec),
      };

  Widget _buildHome(ThemeSpec spec) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 96),
      children: [
        const Text('Home', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        if (!_hintDismissed)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: LiquidGlassSurface(
              spec: spec,
              radius: 18,
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
              child: Row(
                children: [
                  Icon(Icons.auto_awesome, color: spec.accent),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Cihazınızdaki PDF belgelerini açın, sekmeler arasında gezin ve Workspace tuvaline alıntı toplayın.',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Bir daha gösterme',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() => _hintDismissed = true),
                  ),
                ],
              ),
            ),
          ),
        for (final id in _homeOrder) ...[
          _buildHomeBlock(id, spec),
          const SizedBox(height: 22),
        ],
      ],
    );
  }

  Widget _buildHomeBlock(HomeBlockId id, ThemeSpec spec) {
    switch (id) {
      case HomeBlockId.openFile:
        return LiquidGlassSurface(
          spec: spec,
          radius: 22,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
          child: Column(
            children: [
              Icon(Icons.picture_as_pdf_outlined, size: 38, color: spec.accent),
              const SizedBox(height: 8),
              Text('Get started with your document', style: TextStyle(color: spec.textSecondary)),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _openSelectFileModal,
                child: const Text('Open files'),
              ),
            ],
          ),
        );
      case HomeBlockId.tools:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Tools', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            _buildToolsStrip(spec),
          ],
        );
      case HomeBlockId.recents:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Recents', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            _buildDocCollection(_docs, spec, horizontalScroll: _fileViewMode == FileViewMode.grid),
          ],
        );
      case HomeBlockId.favorites:
        final favs = _docs.where((d) => d.favorite).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Favorites', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            if (favs.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Icon(Icons.star_border, size: 36, color: spec.textSecondary),
                      const SizedBox(height: 4),
                      Text('No favorite files', style: TextStyle(color: spec.textSecondary)),
                    ],
                  ),
                ),
              )
            else
              _buildDocCollection(favs, spec, horizontalScroll: _fileViewMode == FileViewMode.grid),
          ],
        );
    }
  }

  Widget _buildToolsStrip(ThemeSpec spec) {
    final items = const [
      ('Annotate', Icons.highlight, Color(0xFFFFB703)),
      ('Convert to PDF', Icons.transform, Color(0xFFE63946)),
      ('Fill & Sign', Icons.draw, Color(0xFF1B6EF3)),
      ('Edit PDF', Icons.text_fields, Color(0xFF457B9D)),
      ('Draw', Icons.gesture, Color(0xFFEF476F)),
      ('Workspace', Icons.dashboard_customize, Color(0xFF7B61FF)),
    ];
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final t in items)
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              if (_docs.isEmpty) return;
              _openDoc(_docs.first);
              setState(() {
                if (t.$1 == 'Annotate' || t.$1 == 'Draw') _modePill = ReaderModePill.annotate;
                if (t.$1 == 'Fill & Sign') _modePill = ReaderModePill.fillAndSign;
                if (t.$1 == 'Workspace') _workspaceOpen = true;
              });
            },
            child: SizedBox(
              width: 152,
              child: LiquidGlassSurface(
                spec: spec,
                radius: 18,
                padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
                child: Column(
                  children: [
                    Icon(t.$2, size: 28, color: t.$3),
                    const SizedBox(height: 8),
                    Text(t.$1, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildDocCollection(List<PdfTabItem> docs, ThemeSpec spec, {required bool horizontalScroll}) {
    if (_fileViewMode == FileViewMode.list) {
      return Column(
        children: [
          for (final d in docs)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: LiquidGlassSurface(
                spec: spec,
                radius: 16,
                child: ListTile(
                  leading: Stack(
                    children: [
                      const Icon(Icons.picture_as_pdf, size: 30, color: Color(0xFFD93829)),
                      if (d.colorTag != null)
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(color: d.colorTag, shape: BoxShape.circle),
                          ),
                        ),
                    ],
                  ),
                  title: Text(d.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${d.pageCount} sayfa • ${d.sizeLabel} • ${d.modifiedAt}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.more_horiz),
                    onPressed: () => _showFileActionPopover(d),
                  ),
                  onTap: () => _openDoc(d),
                  onLongPress: () => _showFileActionPopover(d),
                ),
              ),
            ),
        ],
      );
    }

    final cards = [
      for (final d in docs)
        Padding(
          padding: EdgeInsets.only(right: horizontalScroll ? 12 : 0),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _openDoc(d),
            onLongPress: () => _showFileActionPopover(d),
            child: SizedBox(
              width: 136,
              child: LiquidGlassSurface(
                spec: spec,
                radius: 18,
                padding: const EdgeInsets.all(10),
                child: Column(
                  children: [
                    // Gerçekçi mini PDF kapak önizlemesi
                    Container(
                      height: 112,
                      width: double.infinity,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.black12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(width: 24, height: 4, color: const Color(0xFFD93829)),
                              const Spacer(),
                              if (d.favorite) const Icon(Icons.star, size: 12, color: Color(0xFFFFB300)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Container(width: double.infinity, height: 3, color: Colors.black26),
                          const SizedBox(height: 4),
                          Container(width: 68, height: 3, color: Colors.black12),
                          const SizedBox(height: 6),
                          Container(width: double.infinity, height: 22, color: const Color(0xFFEDF2FA)),
                          const Spacer(),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              if (d.colorTag != null)
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(color: d.colorTag, shape: BoxShape.circle),
                                )
                              else
                                const SizedBox.shrink(),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFD93829).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text('PDF', style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, color: Color(0xFFD93829))),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      d.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text('${d.pageCount} p • ${d.sizeLabel}', style: TextStyle(fontSize: 10, color: spec.textSecondary)),
                    IconButton(
                      constraints: const BoxConstraints(minHeight: 24),
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.more_horiz, size: 17),
                      onPressed: () => _showFileActionPopover(d),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
    ];

    if (horizontalScroll) {
      return SizedBox(
        height: 214,
        child: ListView(scrollDirection: Axis.horizontal, children: cards),
      );
    }
    return Wrap(spacing: 12, runSpacing: 12, children: cards);
  }

  Widget _buildToolsPage(ThemeSpec spec) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 96),
      children: [
        const Text('Tools', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        _buildToolsStrip(spec),
      ],
    );
  }

  Widget _buildMyFilesPage(ThemeSpec spec) {
    final filtered = _docs.where((d) => _activeFolder == 'My Files' || d.folder == _activeFolder).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 96),
      children: [
        Row(
          children: [
            const Text('My Files', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            const Spacer(),
            OutlinedButton.icon(
              onPressed: _showCreateFolderDialog,
              icon: const Icon(Icons.create_new_folder_outlined, size: 18),
              label: const Text('Folder'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _pickFiles,
              icon: const Icon(Icons.upload_file, size: 18),
              label: const Text('Add PDF'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final f in _folders)
              ChoiceChip(
                label: Text(f),
                selected: _activeFolder == f,
                onSelected: (_) => setState(() => _activeFolder = f),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (filtered.isEmpty)
          LiquidGlassSurface(
            spec: spec,
            radius: 18,
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text('Bu klasörde henüz dosya yok.', style: TextStyle(color: spec.textSecondary)),
            ),
          )
        else
          _buildDocCollection(filtered, spec, horizontalScroll: false),
      ],
    );
  }

  Widget _buildSettingsPage(ThemeSpec spec) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 96),
      children: [
        const Text('Settings', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 16),
        LiquidGlassSurface(
          spec: spec,
          radius: 22,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Tema & Liquid Glass', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              SegmentedButton<BaseThemeMode>(
                segments: const [
                  ButtonSegment(value: BaseThemeMode.lightMat, label: Text('Light-Mat')),
                  ButtonSegment(value: BaseThemeMode.darkOled, label: Text('Dark-OLED')),
                  ButtonSegment(value: BaseThemeMode.sepia, label: Text('Sepia')),
                ],
                selected: {_baseTheme},
                onSelectionChanged: (s) => setState(() => _baseTheme = s.first),
              ),
              const Divider(height: 24),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Liquid Glass Efekti', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Tüm panellerde bulanık optik cam ve parlak kenar çerçevesi'),
                value: _glassEnabled,
                onChanged: (v) => setState(() => _glassEnabled = v),
              ),
              if (_glassEnabled) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Text('Şeffaflık Seviyesi', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    const Spacer(),
                    Text('${_glassTransparency.round()} / 100', style: TextStyle(color: spec.accent, fontWeight: FontWeight.w700)),
                  ],
                ),
                Slider(
                  value: _glassTransparency,
                  min: 0,
                  max: 100,
                  divisions: 100,
                  label: '${_glassTransparency.round()}',
                  onChanged: (v) => setState(() => _glassTransparency = v),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('0 • Mat', style: TextStyle(fontSize: 11, color: spec.textSecondary)),
                    Text('100 • Tam Şeffaf', style: TextStyle(fontSize: 11, color: spec.textSecondary)),
                  ],
                ),
                const SizedBox(height: 12),
                LiquidGlassSurface(
                  spec: spec,
                  radius: 16,
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Icon(Icons.auto_awesome, color: spec.accent),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Canlı Cam Önizlemesi • Bulanıklık: ${spec.blurSigma.toStringAsFixed(1)} px',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        LiquidGlassSurface(
          spec: spec,
          radius: 22,
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.security_outlined),
                title: const Text('Security'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showToast('PIN / Biyometrik kilit ileride bağlanacak.'),
              ),
              ListTile(
                leading: const Icon(Icons.dns_outlined),
                title: const Text('Start WebDAV Server'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showToast('WebDAV sunucusu yerel ağda hazır.'),
              ),
              ListTile(
                leading: const Icon(Icons.restore_from_trash),
                title: Text('Recently Deleted (${_recentlyDeleted.length})'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _showRecentlyDeletedDialog,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        LiquidGlassSurface(
          spec: spec,
          radius: 22,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.info_outline, color: spec.accent),
                  const SizedBox(width: 8),
                  const Text('Hakkında (About)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'mpdf v$kAppVersion (Build $kAppBuild)',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: spec.accent),
              ),
              const SizedBox(height: 4),
              Text(
                'Dual-mode PDF Expert + LiquidText kabuğu • Rust (libmpdf_core) & pdfrx hazır mimari',
                style: TextStyle(fontSize: 12, color: spec.textSecondary),
              ),
              const Divider(height: 20),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Sürüm Geçmişi (Changelog)', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                children: [
                  for (final entry in kChangelog)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('• $entry', style: TextStyle(fontSize: 12, color: spec.textSecondary)),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _showRecentlyDeletedDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Recently Deleted'),
        content: SizedBox(
          width: 340,
          child: _recentlyDeleted.isEmpty
              ? const Text('Silinen dosya yok.')
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final e in _recentlyDeleted)
                      ListTile(
                        dense: true,
                        title: Text(e.doc.title),
                        subtitle: Text(e.deletedAt),
                        trailing: TextButton(
                          onPressed: () {
                            setState(() {
                              _docs.insert(0, e.doc);
                              _recentlyDeleted.remove(e);
                            });
                            Navigator.pop(ctx);
                            _showToast('${e.doc.title} geri yüklendi.', docId: e.doc.id);
                          },
                          child: const Text('Restore'),
                        ),
                      ),
                  ],
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat')),
        ],
      ),
    );
  }

  Widget _buildReaderWorkspace(ThemeSpec spec) {
    final tab = _activeTab;
    if (tab == null) {
      return Center(
        child: FilledButton.icon(
          onPressed: _openSelectFileModal,
          icon: const Icon(Icons.folder_open),
          label: const Text('Open Files'),
        ),
      );
    }

    return Column(
      children: [
        if (!_verticalTabs && !_immersiveMode) _buildHorizontalTabs(spec),
        if (_modePill == ReaderModePill.fillAndSign && !_immersiveMode)
          _buildFillAndSignBar(spec),
        Expanded(
          child: Stack(
            children: [
              Row(
                children: [
                  Expanded(child: _buildPdfViewport(tab, spec)),
                  if (_workspaceOpen) ...[
                    _ColumnResizeHandle(
                      spec: spec,
                      onDragDelta: (dx) {
                        setState(() {
                          _workspaceWidth =
                              (_workspaceWidth - dx).clamp(240.0, 660.0).toDouble();
                        });
                      },
                    ),
                    SizedBox(width: _workspaceWidth, child: _buildWorkspacePanel(tab, spec)),
                  ],
                  if (_inspectorOpen) ...[
                    _ColumnResizeHandle(
                      spec: spec,
                      onDragDelta: (dx) {
                        setState(() {
                          _inspectorWidth =
                              (_inspectorWidth - dx).clamp(280.0, 560.0).toDouble();
                        });
                      },
                    ),
                    SizedBox(width: _inspectorWidth, child: _buildInspectorPanel(tab, spec)),
                  ],
                  if (_searchOpen) ...[
                    _ColumnResizeHandle(
                      spec: spec,
                      onDragDelta: (dx) {
                        setState(() {
                          _inspectorWidth =
                              (_inspectorWidth - dx).clamp(280.0, 560.0).toDouble();
                        });
                      },
                    ),
                    SizedBox(width: _inspectorWidth, child: _buildSearchPanel(tab, spec)),
                  ],
                ],
              ),

              // Mini Text-to-Speech oynatıcı
              if (_ttsActive)
                Positioned(
                  left: 20,
                  bottom: 66,
                  child: LiquidGlassSurface(
                    spec: spec,
                    radius: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                          padding: EdgeInsets.zero,
                          icon: Icon(_ttsPlaying ? Icons.pause : Icons.play_arrow),
                          onPressed: () => setState(() => _ttsPlaying = !_ttsPlaying),
                        ),
                        const SizedBox(width: 6),
                        SizedBox(
                          width: 90,
                          child: LinearProgressIndicator(value: _ttsProgress),
                        ),
                        const SizedBox(width: 6),
                        Text('p.${tab.currentPage}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        IconButton(
                          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () {
                            _ttsTimer?.cancel();
                            setState(() {
                              _ttsActive = false;
                              _ttsPlaying = false;
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHorizontalTabs(ThemeSpec spec) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _openTabs.length,
              itemBuilder: (ctx, i) {
                final active = i == _activeTabIndex;
                final doc = _openTabs[i];
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: LiquidGlassSurface(
                    spec: spec,
                    radius: 12,
                    elevated: active,
                    padding: const EdgeInsets.only(left: 12, right: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: () => setState(() => _activeTabIndex = i),
                          onLongPress: () => _showTabMenu(i),
                          child: Row(
                            children: [
                              if (active)
                                Container(
                                  width: 6,
                                  height: 6,
                                  margin: const EdgeInsets.only(right: 6),
                                  decoration: BoxDecoration(color: spec.accent, shape: BoxShape.circle),
                                ),
                              Text(
                                doc.title,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.close, size: 14),
                          onPressed: () => _closeTab(i),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          IconButton(
            tooltip: 'Yeni PDF sekmesi',
            icon: const Icon(Icons.add, size: 20),
            onPressed: _pickFiles,
          ),
        ],
      ),
    );
  }

  Future<void> _showTabMenu(int index) async {
    final doc = _openTabs[index];
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(14),
        child: LiquidGlassSurface(
          spec: _spec,
          radius: 22,
          child: SafeArea(
            child: Wrap(
              children: [
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Rename'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _renameDocDialog(doc);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: const Text('Show in Folder'),
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() {
                      _activeFolder = doc.folder;
                      _section = AppSection.myFiles;
                    });
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.close_fullscreen),
                  title: const Text('Close Other Tabs'),
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() {
                      _openTabs
                        ..clear()
                        ..add(doc);
                      _activeTabIndex = 0;
                    });
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFillAndSignBar(ThemeSpec spec) {
    final items = const [
      ('Text', Icons.text_fields),
      ('Signature', Icons.draw),
      ('Date', Icons.date_range),
      ('Checkmark', Icons.check),
      ('Cross', Icons.close),
      ('Stamp', Icons.verified_outlined),
      ('Image', Icons.image_outlined),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
      child: LiquidGlassSurface(
        spec: spec,
        radius: 16,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final it in items)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ActionChip(
                    avatar: Icon(it.$2, size: 16),
                    label: Text(it.$1),
                    backgroundColor: _activeSignTool == it.$1
                        ? spec.accent.withValues(alpha: 0.20)
                        : null,
                    onPressed: () async {
                      setState(() => _activeSignTool = it.$1);
                      switch (it.$1) {
                        case 'Signature':
                          await _showSignaturePad();
                        case 'Date':
                          final d = await showDatePicker(
                            context: context,
                            initialDate: _selectedSignDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (d != null) {
                            setState(() => _selectedSignDate = d);
                            _addSignElementToActivePage(
                              '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}',
                              spec.accent,
                            );
                          }
                        case 'Checkmark':
                          _addSignElementToActivePage('✓', const Color(0xFF1F9D55));
                        case 'Cross':
                          _addSignElementToActivePage('✕', const Color(0xFFD93829));
                        case 'Stamp':
                          _showStampPicker();
                        case 'Text':
                          _addSignElementToActivePage('Signed Text', spec.textPrimary);
                        case 'Image':
                          _addSignElementToActivePage('[Image Stamp]', const Color(0xFF6B7280), isStamp: true);
                      }
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showStampPicker() async {
    const stamps = ['APPROVED', 'REVIEWED', 'CONFIDENTIAL', 'URGENT'];
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Select Stamp'),
        content: Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final s in stamps)
              ActionChip(
                label: Text(s, style: const TextStyle(fontWeight: FontWeight.w800)),
                onPressed: () {
                  setState(() => _selectedStamp = s);
                  Navigator.pop(ctx);
                  final col = s == 'URGENT' || s == 'CONFIDENTIAL'
                      ? const Color(0xFFD93829)
                      : const Color(0xFF1F9D55);
                  _addSignElementToActivePage(s, col, isStamp: true);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPdfViewport(PdfTabItem tab, ThemeSpec spec) {
    final progress = (tab.currentPage - 1) / math.max(1, tab.pageCount - 1);
    final pageItems = _docAnnotations(tab.id).where((a) => a.page == tab.currentPage).toList();
    final marginPad = _hideMargins ? 4.0 : (_resizeMargins ? 34.0 : 20.0);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (details) {
        if (_modePill == ReaderModePill.annotate && _activeTool != AnnotateTool.select) {
          final box = context.findRenderObject() as RenderBox?;
          final rel = box != null
              ? Offset(
                  (details.localPosition.dx / math.max(1.0, box.size.width)).clamp(0.08, 0.72).toDouble(),
                  (details.localPosition.dy / math.max(1.0, box.size.height)).clamp(0.14, 0.78).toDouble(),
                )
              : const Offset(0.25, 0.35);
          if (_activeTool == AnnotateTool.eraser && pageItems.isNotEmpty) {
            setState(() => _docAnnotations(tab.id).remove(pageItems.last));
            return;
          }
          final item = PageAnnotationItem(
            id: 'an-${DateTime.now().microsecondsSinceEpoch}',
            page: tab.currentPage,
            toolLabel: _toolName(_activeTool),
            snippet: _activeTool == AnnotateTool.note
                ? 'Sticky note @ p.${tab.currentPage}'
                : '${_toolName(_activeTool)} işareti (p.${tab.currentPage})',
            color: _toolColor,
            position: rel,
            shapeKind: _activeTool == AnnotateTool.shapes ? _shapeKind : null,
          );
          setState(() {
            _docAnnotations(tab.id).add(item);
            _undoStack.add(item);
            _redoStack.clear();
          });
          return;
        }
        setState(() => _immersiveMode = !_immersiveMode);
      },
      onDoubleTap: () => setState(() => _pageZoom = _pageZoom > 1.05 ? 1.0 : 1.25),
      onVerticalDragStart: (_) => _triggerScrubber(),
      onHorizontalDragStart: (_) => _triggerScrubber(),
      onVerticalDragUpdate: (d) {
        _triggerScrubber();
        if (_readingAxis == ReadingAxis.vertical && d.primaryDelta != null) {
          _jumpToPage(tab.currentPage + (d.primaryDelta! < 0 ? 1 : -1), pushHistory: false);
        }
      },
      onHorizontalDragUpdate: (d) {
        _triggerScrubber();
        if (_readingAxis == ReadingAxis.horizontal && d.primaryDelta != null) {
          _jumpToPage(tab.currentPage + (d.primaryDelta! < 0 ? 1 : -1), pushHistory: false);
        }
      },
      child: Stack(
        children: [
          // Sayfa içeriği
          Padding(
            padding: EdgeInsets.all(marginPad),
            child: Center(
              child: Transform.scale(
                scale: _pageZoom,
                child: ColorFiltered(
                  colorFilter: ColorFilter.mode(
                    Colors.black.withValues(alpha: (1.0 - _readerBrightness) * 0.6),
                    BlendMode.darken,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(child: _buildSinglePageCard(tab, tab.currentPage, pageItems, spec)),
                      if (_pageLayout == PageLayoutMode.twoPages && tab.currentPage < tab.pageCount) ...[
                        const SizedBox(width: 12),
                        Flexible(
                          child: _buildSinglePageCard(tab, tab.currentPage + 1, const [], spec),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Mıknatıslanan Annotate Kapsülü
          if (_modePill == ReaderModePill.annotate && !_immersiveMode)
            _buildSnappableAnnotateBar(spec),

          // Seçili araç için popover seçenek balonu
          if (_modePill == ReaderModePill.annotate && _showToolOptions && !_immersiveMode)
            Positioned(
              right: _toolbarEdge == ToolbarSnapEdge.left ? null : 74,
              left: _toolbarEdge == ToolbarSnapEdge.left ? 74 : null,
              top: _toolbarEdge == ToolbarSnapEdge.top ? 74 : 26,
              child: _buildToolOptionsPopover(spec),
            ),

          // 3 saniyede kaybolan SCRUBBER (Positioned DOĞRUDAN Stack altında!)
          if (_readingAxis == ReadingAxis.vertical)
            Positioned(
              right: 8,
              top: 28,
              bottom: 72,
              child: IgnorePointer(
                ignoring: !_scrubberVisible,
                child: AnimatedOpacity(
                  opacity: _scrubberVisible ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 220),
                  child: _buildScrubberTrack(tab, progress, vertical: true, spec: spec),
                ),
              ),
            )
          else
            Positioned(
              left: 28,
              right: 132,
              bottom: 18,
              child: IgnorePointer(
                ignoring: !_scrubberVisible,
                child: AnimatedOpacity(
                  opacity: _scrubberVisible ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 220),
                  child: _buildScrubberTrack(tab, progress, vertical: false, spec: spec),
                ),
              ),
            ),

          // Sol alt: < Back to p. XX
          if (tab.history.isNotEmpty && !_immersiveMode)
            Positioned(
              left: 16,
              bottom: 16,
              child: LiquidGlassSurface(
                spec: spec,
                radius: 20,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: _goBackHistory,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.arrow_back, size: 15),
                        const SizedBox(width: 6),
                        Text('Back to p. ${tab.history.last}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // Sağ alt: Tıklanabilir X of Y pill (Go to Page)
          if (!_immersiveMode)
            Positioned(
              right: 16,
              bottom: 16,
              child: InkWell(
                onTap: _showGoToPageDialog,
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1F242D).withValues(alpha: 0.90),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                  ),
                  child: Text(
                    '${tab.currentPage} of ${tab.pageCount}',
                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSinglePageCard(
    PdfTabItem tab,
    int pageNum,
    List<PageAnnotationItem> items,
    ThemeSpec spec,
  ) {
    final isBookmarked = tab.bookmarks.contains(pageNum);
    return Container(
      constraints: const BoxConstraints(maxWidth: 740, minHeight: 420),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: spec.pageBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: spec.borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: spec.isDark ? 0.45 : 0.10),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tab.title,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Bookmark page',
                    icon: Icon(
                      isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                      color: isBookmarked ? const Color(0xFFD93829) : spec.textSecondary,
                    ),
                    onPressed: () {
                      setState(() {
                        if (isBookmarked) {
                          tab.bookmarks = tab.bookmarks.where((p) => p != pageNum).toList();
                        } else {
                          tab.bookmarks = [...tab.bookmarks, pageNum]..sort();
                        }
                      });
                    },
                  ),
                ],
              ),
              const Divider(height: 18),
              Text(
                tab.isBlank ? 'Blank PDF • Sayfa $pageNum' : 'Sayfa $pageNum / ${tab.pageCount}',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: spec.accent),
              ),
              const SizedBox(height: 12),
              if (!tab.isBlank) ...[
                Text(
                  '5.1 CAT II — Determination of DH & RVR Minimums',
                  style: TextStyle(fontWeight: FontWeight.w700, color: spec.textPrimary),
                ),
                const SizedBox(height: 6),
                Text(
                  'PDF rasterizasyon motoru (pdfrx / pdfx) ve Rust çekirdeği (libmpdf_core.so) '
                  'bir sonraki entegrasyon adımında doğrudan bu alana bağlanacaktır. '
                  'Annotate açıkken sayfaya dokunarak gerçek işaret/not/şekil bırakabilirsin.',
                  style: TextStyle(fontSize: 13, height: 1.5, color: spec.textSecondary),
                ),
              ],
              const Spacer(),
              Row(
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () {
                      final b = WorkspaceBubble(
                        id: 'ex-${DateTime.now().microsecondsSinceEpoch}',
                        docTitle: tab.title,
                        page: pageNum,
                        text: '${tab.title} • p.$pageNum alıntısı',
                        linkTarget: 'p.$pageNum',
                        position: Offset(
                          32.0 + (_bubbles.length * 24) % 180,
                          40.0 + (_bubbles.length * 28) % 160,
                        ),
                        color: const Color(0xFFD8ECFF),
                      );
                      setState(() {
                        _workspaceOpen = true;
                        _bubbles.add(b);
                        _selectedBubbleId = b.id;
                      });
                    },
                    icon: const Icon(Icons.post_add, size: 17),
                    label: const Text('Send to Workspace'),
                  ),
                  const Spacer(),
                  Text(
                    'mpdf v$kAppVersion',
                    style: TextStyle(fontSize: 11, color: spec.textSecondary),
                  ),
                ],
              ),
            ],
          ),

          // Sayfa üzerindeki etkileşimli işaret / damga / imza katmanı
          for (final a in items)
            Positioned(
              left: a.position.dx * 360,
              top: a.position.dy * 340,
              child: a.isSignature
                  ? Container(
                      width: 120,
                      height: 54,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        border: Border.all(color: a.color.withValues(alpha: 0.4)),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: CustomPaint(
                        painter: _SignaturePainter(
                          strokes: a.signatureStrokes,
                          color: a.color,
                          strokeWidth: 2.0,
                          scale: 0.25,
                        ),
                      ),
                    )
                  : a.isStamp
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            border: Border.all(color: a.color, width: 2.4),
                            borderRadius: BorderRadius.circular(8),
                            color: a.color.withValues(alpha: 0.08),
                          ),
                          child: Text(
                            a.snippet,
                            style: TextStyle(
                              color: a.color,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.2,
                            ),
                          ),
                        )
                      : Container(
                          constraints: const BoxConstraints(maxWidth: 190),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: a.color.withValues(alpha: 0.26),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: a.color, width: 1.2),
                          ),
                          child: Text(
                            a.snippet,
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: spec.textPrimary),
                          ),
                        ),
            ),
        ],
      ),
    );
  }

  Widget _buildSnappableAnnotateBar(ThemeSpec spec) {
    final isTop = _toolbarEdge == ToolbarSnapEdge.top;
    final capsule = LiquidGlassSurface(
      spec: spec,
      radius: 26,
      padding: const EdgeInsets.all(6),
      child: Flex(
        direction: isTop ? Axis.horizontal : Axis.vertical,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final t in _enabledAnnotateTools)
            Stack(
              children: [
                IconButton(
                  constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                  padding: EdgeInsets.zero,
                  tooltip: _toolName(t),
                  icon: Icon(
                    _toolIcon(t),
                    size: 20,
                    color: _activeTool == t ? spec.accent : spec.textPrimary,
                  ),
                  onPressed: () {
                    setState(() {
                      if (_activeTool == t && t != AnnotateTool.select) {
                        _showToolOptions = !_showToolOptions;
                      } else {
                        _activeTool = t;
                        _showToolOptions = t != AnnotateTool.select;
                      }
                    });
                  },
                ),
                if (_activeTool == t && t != AnnotateTool.select)
                  Positioned(
                    right: 5,
                    bottom: 5,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: _toolColor,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1),
                      ),
                    ),
                  ),
              ],
            ),
          IconButton(
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            padding: EdgeInsets.zero,
            tooltip: 'Undo',
            icon: const Icon(Icons.undo, size: 18),
            onPressed: _undoStack.isEmpty
                ? null
                : () {
                    final last = _undoStack.removeLast();
                    setState(() {
                      _redoStack.add(last);
                      _docAnnotations(_activeTab?.id ?? '').removeWhere((x) => x.id == last.id);
                    });
                  },
          ),
          IconButton(
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            padding: EdgeInsets.zero,
            tooltip: 'Redo',
            icon: const Icon(Icons.redo, size: 18),
            onPressed: _redoStack.isEmpty
                ? null
                : () {
                    final last = _redoStack.removeLast();
                    setState(() {
                      _undoStack.add(last);
                      _docAnnotations(_activeTab?.id ?? '').add(last);
                    });
                  },
          ),
          GestureDetector(
            onPanEnd: (d) {
              final vx = d.velocity.pixelsPerSecond.dx;
              final vy = d.velocity.pixelsPerSecond.dy;
              setState(() {
                if (vy.abs() > vx.abs() && vy < -140) {
                  _toolbarEdge = ToolbarSnapEdge.top;
                } else if (vx < -140) {
                  _toolbarEdge = ToolbarSnapEdge.left;
                } else if (vx > 140) {
                  _toolbarEdge = ToolbarSnapEdge.right;
                }
              });
            },
            child: const Padding(
              padding: EdgeInsets.all(6),
              child: Icon(Icons.drag_handle, size: 20),
            ),
          ),
        ],
      ),
    );

    return switch (_toolbarEdge) {
      ToolbarSnapEdge.right => Positioned(right: 12, top: 20, child: capsule),
      ToolbarSnapEdge.left => Positioned(left: 12, top: 20, child: capsule),
      ToolbarSnapEdge.top => Positioned(
          top: 12,
          left: 12,
          right: 12,
          child: Center(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: capsule,
            ),
          ),
        ),
    };
  }

  Widget _buildToolOptionsPopover(ThemeSpec spec) {
    const swatches = [
      Color(0xFFFFD60A),
      Color(0xFF30D158),
      Color(0xFF0A84FF),
      Color(0xFFFF453A),
      Color(0xFFBF5AF2),
      Color(0xFF111827),
    ];

    return LiquidGlassSurface(
      spec: spec,
      radius: 22,
      padding: const EdgeInsets.all(14),
      child: SizedBox(
        width: 268,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(_toolName(_activeTool), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const Spacer(),
                IconButton(
                  constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.close, size: 16),
                  onPressed: () => setState(() => _showToolOptions = false),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final c in swatches)
                  GestureDetector(
                    onTap: () => setState(() => _toolColor = c),
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _toolColor == c ? spec.accent : Colors.black26,
                          width: _toolColor == c ? 2.5 : 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (_activeTool == AnnotateTool.pen) ...[
              const SizedBox(height: 10),
              Text('Thickness: ${_strokeWidth.toStringAsFixed(1)} pt', style: const TextStyle(fontSize: 12)),
              Slider(
                value: _strokeWidth,
                min: 1.0,
                max: 12.0,
                onChanged: (v) => setState(() => _strokeWidth = v),
              ),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('Persistent'),
                      selected: !_penVariableTip,
                      onSelected: (_) => setState(() => _penVariableTip = false),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('Variable'),
                      selected: _penVariableTip,
                      onSelected: (_) => setState(() => _penVariableTip = true),
                    ),
                  ),
                ],
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Convert to text', style: TextStyle(fontSize: 12)),
                value: _penConvertToText,
                onChanged: (v) => setState(() => _penConvertToText = v),
              ),
            ] else if (_activeTool == AnnotateTool.marker) ...[
              const SizedBox(height: 10),
              const Text('Opacity', style: TextStyle(fontSize: 12)),
              const SizedBox(height: 6),
              Row(
                children: [
                  for (final p in const [0.25, 0.5, 0.75, 1.0])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: ChoiceChip(
                          label: Text('${(p * 100).round()}%', style: const TextStyle(fontSize: 10.5)),
                          selected: (_toolOpacity - p).abs() < 0.05,
                          onSelected: (_) => setState(() => _toolOpacity = p),
                        ),
                      ),
                    ),
                ],
              ),
            ] else if (_activeTool == AnnotateTool.eraser) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('Whole'),
                      selected: _eraserWholeStroke,
                      onSelected: (_) => setState(() => _eraserWholeStroke = true),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('Partial'),
                      selected: !_eraserWholeStroke,
                      onSelected: (_) => setState(() => _eraserWholeStroke = false),
                    ),
                  ),
                ],
              ),
            ] else if (_activeTool == AnnotateTool.text) ...[
              const SizedBox(height: 10),
              Text('Font: $_textFont • $_textWeight', style: const TextStyle(fontSize: 12)),
              Wrap(
                spacing: 6,
                children: [
                  for (final f in const ['Helvetica', 'Georgia', 'Courier'])
                    ChoiceChip(
                      label: Text(f, style: const TextStyle(fontSize: 11)),
                      selected: _textFont == f,
                      onSelected: (_) => setState(() => _textFont = f),
                    ),
                ],
              ),
              Row(
                children: [
                  const Text('Size', style: TextStyle(fontSize: 12)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline, size: 18),
                    onPressed: () => setState(() => _textSize = math.max(8, _textSize - 1)),
                  ),
                  Text('${_textSize.round()} pt', style: const TextStyle(fontWeight: FontWeight.w700)),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline, size: 18),
                    onPressed: () => setState(() => _textSize = math.min(32, _textSize + 1)),
                  ),
                ],
              ),
            ] else if (_activeTool == AnnotateTool.shapes) ...[
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (final s in const [
                    (ShapeKind.rect, Icons.crop_square),
                    (ShapeKind.circle, Icons.circle_outlined),
                    (ShapeKind.arrow, Icons.arrow_forward),
                    (ShapeKind.line, Icons.horizontal_rule),
                  ])
                    IconButton.filledTonal(
                      isSelected: _shapeKind == s.$1,
                      icon: Icon(s.$2, size: 18),
                      onPressed: () => setState(() => _shapeKind = s.$1),
                    ),
                ],
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Dashed Border', style: TextStyle(fontSize: 12)),
                value: _shapeDashed,
                onChanged: (v) => setState(() => _shapeDashed = v),
              ),
              Row(
                children: [
                  const Text('Fill:', style: TextStyle(fontSize: 12)),
                  const SizedBox(width: 8),
                  for (final f in [Colors.transparent, const Color(0x44FFD60A), const Color(0x440A84FF)])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: GestureDetector(
                        onTap: () => setState(() => _shapeFill = f),
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: f == Colors.transparent ? Colors.white : f,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _shapeFill == f ? spec.accent : Colors.black26,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ] else ...[
              const SizedBox(height: 10),
              Text('Opacity: ${(_toolOpacity * 100).round()}%', style: const TextStyle(fontSize: 12)),
              Slider(
                value: _toolOpacity,
                min: 0.2,
                max: 1.0,
                onChanged: (v) => setState(() => _toolOpacity = v),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildScrubberTrack(
    PdfTabItem tab,
    double progress, {
    required bool vertical,
    required ThemeSpec spec,
  }) {
    return LayoutBuilder(
      builder: (ctx, c) => GestureDetector(
        onVerticalDragStart: vertical
            ? (_) {
                _draggingScrubber = true;
                _triggerScrubber();
              }
            : null,
        onHorizontalDragStart: !vertical
            ? (_) {
                _draggingScrubber = true;
                _triggerScrubber();
              }
            : null,
        onVerticalDragUpdate: vertical
            ? (d) {
                final p = (d.localPosition.dy / math.max(1.0, c.maxHeight)).clamp(0.0, 1.0).toDouble();
                _jumpToPage((p * (tab.pageCount - 1)).round() + 1, pushHistory: false);
              }
            : null,
        onHorizontalDragUpdate: !vertical
            ? (d) {
                final p = (d.localPosition.dx / math.max(1.0, c.maxWidth)).clamp(0.0, 1.0).toDouble();
                _jumpToPage((p * (tab.pageCount - 1)).round() + 1, pushHistory: false);
              }
            : null,
        onVerticalDragEnd: vertical
            ? (_) {
                _draggingScrubber = false;
                _triggerScrubber();
              }
            : null,
        onHorizontalDragEnd: !vertical
            ? (_) {
                _draggingScrubber = false;
                _triggerScrubber();
              }
            : null,
        child: SizedBox(
          width: vertical ? 28 : null,
          height: vertical ? null : 28,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: vertical ? Alignment.center : Alignment.centerLeft,
            children: [
              Container(
                width: vertical ? 5 : null,
                height: vertical ? null : 5,
                decoration: BoxDecoration(
                  color: spec.isDark ? Colors.white24 : Colors.black26,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Positioned(
                top: vertical ? ((c.maxHeight - 28) * progress).clamp(0.0, c.maxHeight) : null,
                left: vertical ? null : ((c.maxWidth - 28) * progress).clamp(0.0, c.maxWidth),
                child: Container(
                  width: vertical ? 20 : 28,
                  height: vertical ? 28 : 20,
                  decoration: BoxDecoration(
                    color: spec.accent,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)],
                  ),
                ),
              ),
              if (_draggingScrubber)
                Positioned(
                  right: vertical ? 32 : null,
                  top: vertical ? ((c.maxHeight - 28) * progress - 6).clamp(0.0, math.max(0.0, c.maxHeight - 30)) : -34,
                  left: vertical ? null : ((c.maxWidth - 80) * progress).clamp(0.0, math.max(0.0, c.maxWidth - 80)),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E242E),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'p. ${tab.currentPage}',
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWorkspacePanel(PdfTabItem tab, ThemeSpec spec) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 6, 4, 10),
      child: LiquidGlassSurface(
        spec: spec,
        radius: 22,
        child: Column(
          children: [
            Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: spec.borderColor)),
              ),
              child: Row(
                children: [
                  Icon(Icons.dashboard_customize, size: 17, color: spec.accent),
                  const SizedBox(width: 8),
                  const Text('Workspace', style: TextStyle(fontWeight: FontWeight.w700)),
                  const Spacer(),
                  if (_connectingFromBubbleId != null)
                    TextButton(
                      onPressed: () => setState(() => _connectingFromBubbleId = null),
                      child: const Text('Cancel link', style: TextStyle(fontSize: 11)),
                    ),
                  IconButton(
                    tooltip: 'Reset View',
                    icon: const Icon(Icons.center_focus_strong, size: 18),
                    onPressed: () => _workspaceTransform.value = Matrix4.identity(),
                  ),
                  IconButton(
                    tooltip: 'Kapat',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() => _workspaceOpen = false),
                  ),
                ],
              ),
            ),
            Expanded(
              child: InteractiveViewer(
                transformationController: _workspaceTransform,
                minScale: 0.4,
                maxScale: 3.2,
                constrained: false,
                child: SizedBox(
                  width: 1400,
                  height: 1100,
                  child: CustomPaint(
                    painter: _DottedGridPainter(isDark: spec.isDark),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _BubbleConnectorPainter(
                                bubbles: _bubbles,
                                links: _bubbleLinks,
                                color: spec.accent.withValues(alpha: 0.65),
                              ),
                            ),
                          ),
                        ),
                        for (final b in _bubbles)
                          Positioned(
                            left: b.position.dx,
                            top: b.position.dy,
                            child: GestureDetector(
                              onTap: () {
                                if (_connectingFromBubbleId != null && _connectingFromBubbleId != b.id) {
                                  setState(() {
                                    _bubbleLinks.add(WorkspaceLink(fromId: _connectingFromBubbleId!, toId: b.id));
                                    _connectingFromBubbleId = null;
                                  });
                                } else {
                                  setState(() => _selectedBubbleId = b.id);
                                }
                              },
                              onPanUpdate: (d) => setState(() {
                                _selectedBubbleId = b.id;
                                b.position += d.delta;
                              }),
                              child: Container(
                                width: 232,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: b.color.withValues(alpha: spec.glassEnabled ? 0.90 : 1.0),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: _selectedBubbleId == b.id || _connectingFromBubbleId == b.id
                                        ? spec.accent
                                        : Colors.black12,
                                    width: _selectedBubbleId == b.id ? 2.2 : 1,
                                  ),
                                  boxShadow: const [
                                    BoxShadow(color: Colors.black12, blurRadius: 12, offset: Offset(0, 6)),
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${b.docTitle} • ${b.linkTarget}',
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.black87),
                                          ),
                                        ),
                                        InkWell(
                                          onTap: () => _jumpToPage(b.page),
                                          child: const Padding(
                                            padding: EdgeInsets.all(2),
                                            child: Icon(Icons.open_in_new, size: 14, color: Colors.black87),
                                          ),
                                        ),
                                        InkWell(
                                          onTap: () => setState(() => _connectingFromBubbleId = b.id),
                                          child: const Padding(
                                            padding: EdgeInsets.all(2),
                                            child: Icon(Icons.link, size: 14, color: Colors.black87),
                                          ),
                                        ),
                                        InkWell(
                                          onTap: () => _editBubbleDialog(b),
                                          child: const Padding(
                                            padding: EdgeInsets.all(2),
                                            child: Icon(Icons.edit, size: 14, color: Colors.black87),
                                          ),
                                        ),
                                        InkWell(
                                          onTap: () => setState(() {
                                            _bubbles.removeWhere((x) => x.id == b.id);
                                            _bubbleLinks.removeWhere((l) => l.fromId == b.id || l.toId == b.id);
                                          }),
                                          child: const Padding(
                                            padding: EdgeInsets.all(2),
                                            child: Icon(Icons.delete_outline, size: 14, color: Colors.red),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(b.text, style: const TextStyle(fontSize: 12.5, height: 1.35, color: Colors.black87)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // DÜZELTİLEN PANEL: Outlines / Marks / Notes eliptik çerçeve artık ferah paddingli!
  Widget _buildInspectorPanel(PdfTabItem tab, ThemeSpec spec) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 6, 10, 10),
      child: LiquidGlassSurface(
        spec: spec,
        radius: 22,
        child: Column(
          children: [
            // Geniş sol/üst/sağ boşluklu eliptik kapsül başlığı
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 10, 10),
              child: Row(
                children: [
                  Expanded(
                    child: _GlassSegmentedPill(
                      spec: spec,
                      items: const [
                        (Icons.format_list_bulleted, 'Outlines'),
                        (Icons.bookmark_outline, 'Marks'),
                        (Icons.highlight, 'Notes'),
                      ],
                      selectedIndex: _inspectorTab.index,
                      onChanged: (idx) => setState(() => _inspectorTab = InspectorTab.values[idx]),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                    padding: EdgeInsets.zero,
                    tooltip: 'Kapat',
                    icon: const Icon(Icons.close, size: 19),
                    onPressed: () => setState(() => _inspectorOpen = false),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: spec.borderColor),
            Expanded(
              child: switch (_inspectorTab) {
                InspectorTab.outlines => _buildOutlinesTree(spec),
                InspectorTab.bookmarks => _buildBookmarksList(tab, spec),
                InspectorTab.annotations => _buildGroupedAnnotationsList(tab, spec),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOutlinesTree(ThemeSpec spec) {
    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        for (final node in _outlines) ...[
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 6),
            leading: node.children.isEmpty
                ? const SizedBox(width: 22)
                : InkWell(
                    onTap: () => setState(() => node.expanded = !node.expanded),
                    child: Icon(node.expanded ? Icons.expand_more : Icons.chevron_right, size: 20),
                  ),
            title: Text(node.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            trailing: Text('${node.page}', style: TextStyle(fontSize: 12, color: spec.textSecondary)),
            onTap: () => _jumpToPage(node.page),
          ),
          if (node.expanded)
            for (final child in node.children)
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.only(left: 36, right: 8),
                title: Text(child.title, style: const TextStyle(fontSize: 12.5)),
                trailing: Text('${child.page}', style: TextStyle(fontSize: 11.5, color: spec.textSecondary)),
                onTap: () => _jumpToPage(child.page),
              ),
        ],
      ],
    );
  }

  Widget _buildBookmarksList(PdfTabItem tab, ThemeSpec spec) {
    if (tab.bookmarks.isEmpty) {
      return Center(
        child: Text('Henüz yer imi yok.', style: TextStyle(color: spec.textSecondary)),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        for (final p in tab.bookmarks)
          ListTile(
            dense: true,
            leading: const Icon(Icons.bookmark, color: Color(0xFFD93829), size: 19),
            title: Text('Page $p', style: const TextStyle(fontWeight: FontWeight.w600)),
            trailing: IconButton(
              icon: const Icon(Icons.close, size: 16),
              onPressed: () => setState(() => tab.bookmarks = tab.bookmarks.where((x) => x != p).toList()),
            ),
            onTap: () => _jumpToPage(p),
          ),
      ],
    );
  }

  Widget _buildGroupedAnnotationsList(PdfTabItem tab, ThemeSpec spec) {
    final all = _docAnnotations(tab.id);
    if (all.isEmpty) {
      return Center(
        child: Text('Bu belgede henüz not/işaret yok.', style: TextStyle(color: spec.textSecondary)),
      );
    }
    final grouped = <int, List<PageAnnotationItem>>{};
    for (final a in all) {
      grouped.putIfAbsent(a.page, () => []).add(a);
    }
    final sortedPages = grouped.keys.toList()..sort();

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final p in sortedPages) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
            child: Text(
              'Page $p',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: spec.textSecondary),
            ),
          ),
          for (final a in grouped[p]!)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _jumpToPage(a.page),
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: spec.isDark
                      ? Colors.white.withValues(alpha: 0.07)
                      : Colors.white.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(12),
                  border: Border(
                    left: BorderSide(color: a.color, width: 4),
                    top: BorderSide(color: spec.borderColor),
                    right: BorderSide(color: spec.borderColor),
                    bottom: BorderSide(color: spec.borderColor),
                  ),
                ),
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.toolLabel, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: a.color)),
                    const SizedBox(height: 3),
                    Text(a.snippet, style: const TextStyle(fontSize: 12.5, height: 1.35)),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildSearchPanel(PdfTabItem tab, ThemeSpec spec) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final hits = q.isEmpty
        ? const <(int, String)>[]
        : [
            (math.min(tab.pageCount, 5), '...$q verification in operational limits...'),
            (math.min(tab.pageCount, 28), '...CAT II / III $q procedure & DH criteria...'),
            (math.min(tab.pageCount, 881), '...refer to FCOM table for $q check...'),
          ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 6, 10, 10),
      child: LiquidGlassSurface(
        spec: spec,
        radius: 22,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('Search', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => setState(() => _searchOpen = false),
                ),
              ],
            ),
            TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Search in document...',
                prefixIcon: const Icon(Icons.search, size: 18),
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            if (q.isNotEmpty)
              Text(
                '${hits.length} matches found',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: spec.accent),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                children: [
                  for (final h in hits)
                    ListTile(
                      dense: true,
                      title: Text('Page ${h.$1}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(h.$2),
                      onTap: () => _jumpToPage(h.$1),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGridView(ThemeSpec spec) {
    final tab = _activeTab;
    if (tab == null) return const SizedBox.shrink();
    final visiblePages = [
      for (int p = 1; p <= math.min(tab.pageCount, 30); p++)
        if (!tab.deletedPages.contains(p)) p,
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: LiquidGlassSurface(
            spec: spec,
            radius: 18,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => _gridViewOpen = false),
                  ),
                  Text(tab.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(width: 12),
                  for (final a in const [
                    (Icons.add_box_outlined, 'Insert'),
                    (Icons.copy, 'Copy'),
                    (Icons.content_paste, 'Paste'),
                    (Icons.rotate_right, 'Rotate'),
                    (Icons.delete_outline, 'Delete'),
                    (Icons.file_upload_outlined, 'Extract'),
                    (Icons.email_outlined, 'Email'),
                    (Icons.share_outlined, 'Share'),
                  ])
                    TextButton.icon(
                      onPressed: () {
                        if (a.$2 == 'Insert') {
                          setState(() => tab.pageCount += 1);
                          _showToast('Boş sayfa eklendi.');
                        } else if (a.$2 == 'Copy') {
                          setState(() {
                            _copiedGridPages
                              ..clear()
                              ..addAll(_selectedGridPages);
                          });
                          _showToast('${_copiedGridPages.length} sayfa kopyalandı.');
                        } else if (a.$2 == 'Paste' && _copiedGridPages.isNotEmpty) {
                          setState(() => tab.pageCount += _copiedGridPages.length);
                          _showToast('${_copiedGridPages.length} sayfa yapıştırıldı.');
                        } else if (a.$2 == 'Rotate') {
                          setState(() {
                            final map = Map<int, int>.from(tab.pageRotations);
                            for (final p in _selectedGridPages) {
                              map[p] = ((map[p] ?? 0) + 1) % 4;
                            }
                            tab.pageRotations = map;
                          });
                        } else if (a.$2 == 'Delete') {
                          setState(() {
                            final del = Set<int>.from(tab.deletedPages)..addAll(_selectedGridPages);
                            tab.deletedPages = del;
                            _selectedGridPages.clear();
                          });
                        } else {
                          _showToast('${a.$2} işlemi hazır.');
                        }
                      },
                      icon: Icon(a.$1, size: 17),
                      label: Text(a.$2, style: const TextStyle(fontSize: 12)),
                    ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Select'),
                    selected: _gridSelectMode,
                    onSelected: (v) => setState(() {
                      _gridSelectMode = v;
                      if (!v) _selectedGridPages.clear();
                    }),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 170,
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              childAspectRatio: 0.74,
            ),
            itemCount: visiblePages.length,
            itemBuilder: (ctx, i) {
              final p = visiblePages[i];
              final sel = _selectedGridPages.contains(p);
              final rot = tab.pageRotations[p] ?? 0;
              return GestureDetector(
                onTap: () {
                  if (_gridSelectMode) {
                    setState(() {
                      if (sel) {
                        _selectedGridPages.remove(p);
                      } else {
                        _selectedGridPages.add(p);
                      }
                    });
                  } else {
                    setState(() {
                      tab.currentPage = p;
                      _gridViewOpen = false;
                    });
                  }
                },
                child: Column(
                  children: [
                    Expanded(
                      child: RotatedBox(
                        quarterTurns: rot,
                        child: Container(
                          decoration: BoxDecoration(
                            color: spec.pageBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: sel ? spec.accent : spec.borderColor,
                              width: sel ? 3 : 1,
                            ),
                            boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8)],
                          ),
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(height: 5, width: 48, color: Colors.black26),
                              const SizedBox(height: 6),
                              Container(height: 3, width: double.infinity, color: Colors.black12),
                              const SizedBox(height: 4),
                              Container(height: 3, width: 70, color: Colors.black12),
                              const Spacer(),
                              if (sel) Align(alignment: Alignment.bottomRight, child: Icon(Icons.check_circle, color: spec.accent, size: 18)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('$p', style: TextStyle(fontSize: 12, fontWeight: sel ? FontWeight.w800 : FontWeight.w500)),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRotatingPlusFab(ThemeSpec spec) {
    return GestureDetector(
      onTap: () => _toggleAddPopover(),
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              spec.accent,
              spec.accent.withValues(alpha: 0.80),
            ],
          ),
          border: Border.all(color: Colors.white.withValues(alpha: 0.45), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: spec.accent.withValues(alpha: 0.45),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: RotationTransition(
          turns: Tween<double>(begin: 0.0, end: 0.125).animate(_fabAnim),
          child: const Icon(Icons.add, color: Colors.white, size: 28),
        ),
      ),
    );
  }

  Widget _buildAddPopoverBubble(ThemeSpec spec) {
    return SizedBox(
      width: 286,
      child: LiquidGlassSurface(
        spec: spec,
        radius: 26,
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Üst 3 büyük hızlı aksiyon kartı (Files, Photos, Scan)
            Row(
              children: [
                _popoverBigAction(spec, Icons.folder_rounded, const Color(0xFF2196F3), 'Files', _pickFiles),
                const SizedBox(width: 8),
                _popoverBigAction(spec, Icons.photo_library_outlined, const Color(0xFFEC4899), 'Photos', () {
                  _toggleAddPopover(false);
                  _showToast('Fotoğraf galerisi seçici (bir sonraki adımda image_picker).');
                }),
                const SizedBox(width: 8),
                _popoverBigAction(spec, Icons.document_scanner_outlined, const Color(0xFF6366F1), 'Scan', () {
                  _toggleAddPopover(false);
                  _showToast('Belge tarayıcı modülü hazır.');
                }),
              ],
            ),
            const Divider(height: 18),
            _popoverRow(Icons.create_new_folder_outlined, const Color(0xFF3B82F6), 'Create Folder', _showCreateFolderDialog),
            _popoverRow(Icons.picture_as_pdf_outlined, const Color(0xFF0EA5E9), 'Create Blank PDF', _createBlankPdf),
            _popoverRow(Icons.note_add_outlined, const Color(0xFFF59E0B), 'Create Note', _createQuickNote),
            _popoverRow(Icons.computer, const Color(0xFF64748B), 'Import from Computer', () {
              _toggleAddPopover(false);
              _showToast('WebDAV üzerinden bilgisayardan aktarım hazır.');
            }),
            _popoverRow(Icons.camera_alt_outlined, const Color(0xFF6B7280), 'Take Photo', () {
              _toggleAddPopover(false);
              _showToast('Kamera çekim modülü hazır.');
            }),
            const Divider(height: 16),
            _popoverRow(Icons.cloud_done_outlined, const Color(0xFF10B981), 'mcaglarcebi@gmail.com', () {
              _toggleAddPopover(false);
              _showToast('Google Drive klasörü açılıyor...');
            }),
            _popoverRow(Icons.cloud_queue, const Color(0xFF2563EB), 'Connect Dropbox', () {
              _toggleAddPopover(false);
              _showToast('Dropbox bağlantı akışı başlatıldı.');
            }),
            _popoverRow(Icons.add_circle_outline, spec.textSecondary, 'Add Cloud Services', () {
              _toggleAddPopover(false);
              _showToast('OneDrive, iCloud, Box ve SFTP desteklenecek.');
            }),
          ],
        ),
      ),
    );
  }

  Widget _popoverBigAction(ThemeSpec spec, IconData icon, Color color, String label, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: spec.isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.white.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withValues(alpha: spec.isDark ? 0.14 : 0.65),
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: color, size: 24),
              const SizedBox(height: 4),
              Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _popoverRow(IconData icon, Color color, String label, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickSourceTile extends StatelessWidget {
  const _QuickSourceTile({
    required this.spec,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final ThemeSpec spec;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        width: 118,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: spec.isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.white.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: spec.borderColor),
        ),
        child: Column(
          children: [
            Icon(icon, color: spec.accent),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _FixedWorkspaceToggle extends StatelessWidget {
  const _FixedWorkspaceToggle({
    required this.spec,
    required this.active,
    required this.onTap,
  });

  final ThemeSpec spec;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active
              ? spec.accent
              : (spec.isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.white.withValues(alpha: 0.55)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: active ? spec.accent : spec.borderColor,
            width: 1.2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              active ? Icons.dashboard_customize : Icons.dashboard_customize_outlined,
              size: 16,
              color: active ? Colors.white : spec.textPrimary,
            ),
            const SizedBox(width: 6),
            Text(
              'Workspace',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: active ? Colors.white : spec.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DottedGridPainter extends CustomPainter {
  const _DottedGridPainter({required this.isDark});
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = isDark
          ? Colors.white.withValues(alpha: 0.11)
          : Colors.black.withValues(alpha: 0.09);
    const step = 28.0;
    for (double x = 14; x < size.width; x += step) {
      for (double y = 14; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 1.3, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DottedGridPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

class _BubbleConnectorPainter extends CustomPainter {
  const _BubbleConnectorPainter({
    required this.bubbles,
    required this.links,
    required this.color,
  });

  final List<WorkspaceBubble> bubbles;
  final List<WorkspaceLink> links;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    for (final link in links) {
      final fromIdx = bubbles.indexWhere((b) => b.id == link.fromId);
      final toIdx = bubbles.indexWhere((b) => b.id == link.toId);
      if (fromIdx < 0 || toIdx < 0) continue;

      final a = bubbles[fromIdx].position + const Offset(116, 48);
      final b = bubbles[toIdx].position + const Offset(116, 48);
      final midX = (a.dx + b.dx) / 2;

      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..cubicTo(midX, a.dy, midX, b.dy, b.dx, b.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BubbleConnectorPainter oldDelegate) => true;
}

class _SignaturePainter extends CustomPainter {
  const _SignaturePainter({
    required this.strokes,
    required this.color,
    required this.strokeWidth,
    this.scale = 1.0,
  });

  final List<List<Offset>> strokes;
  final Color color;
  final double strokeWidth;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    for (final s in strokes) {
      if (s.length < 2) continue;
      final path = Path()..moveTo(s.first.dx * scale, s.first.dy * scale);
      for (int i = 1; i < s.length; i++) {
        path.lineTo(s[i].dx * scale, s[i].dy * scale);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}
