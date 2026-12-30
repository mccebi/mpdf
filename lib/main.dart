import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

const String kAppVersion = '0.7.1';
const int kAppBuild = 9;

/// Yayın sürümünde false yapıldığında demo dosyalar tamamen gizlenir.
const bool kIncludeDemoFiles = true;

const List<String> kChangelog = [
  'v0.7.1 (Build 9) — PDF Expert sağ Inspector düzeni, Chrome tarzı sürükle-bırak sekme katmanı, Google Drive bağla/çek/yükle akışı.',
  'v0.7.0 (Build 8) — İnce üst bar + Arama, Grid/List görünüm geçişi, kalıcı kapanan Home ipucu, tam ekran pinch-zoom PDF, tıklanabilir Annotate çubuğu ve üst bara taşınabilme, Send to Workspace ikonu, sade Transparency ayarı.',
];

void main() {
  runApp(const MpdfApp());
}

enum AppSection { home, tools, myFiles, settings, reader }

enum BaseThemeMode { lightMat, darkOled, sepia }

enum InspectorTab { outlines, bookmarks, annotations }

enum ReadingAxis { vertical, horizontal }

enum ToolbarSnapEdge { right, left, top }

enum FileViewMode { grid, list }

enum AnnotateTool { highlight, underline, text, draw }

class ThemeSpec {
  const ThemeSpec({
    required this.base,
    required this.transparencyEnabled,
    required this.transparency,
  });

  final BaseThemeMode base;
  final bool transparencyEnabled;
  final double transparency; // 0..100

  bool get isDark => base == BaseThemeMode.darkOled;
  double get tNorm => (transparency / 100.0).clamp(0.0, 1.0).toDouble();
  double get blurSigma => transparencyEnabled ? (6.0 + tNorm * 18.0) : 0.0;
  double get surfaceAlpha => transparencyEnabled
      ? (0.94 - tNorm * 0.62).clamp(0.30, 0.96).toDouble()
      : 1.0;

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

class PdfTabItem {
  PdfTabItem({
    required this.id,
    required this.title,
    required this.folder,
    required this.path,
    required this.pageCount,
    required this.sizeLabel,
    required this.createdAt,
    this.currentPage = 1,
    this.history = const [],
    this.bookmarks = const [],
    this.favorite = false,
    this.driveFileId,
  });

  final String id;
  String title;
  String folder;
  final String path;
  int pageCount;
  final String sizeLabel;
  final String createdAt;
  int currentPage;
  List<int> history;
  List<int> bookmarks;
  bool favorite;
  String? driveFileId;
}

class DriveFileEntry {
  const DriveFileEntry({
    required this.fileId,
    required this.name,
    required this.pageCount,
    required this.sizeLabel,
    required this.modifiedAt,
  });

  final String fileId;
  final String name;
  final int pageCount;
  final String sizeLabel;
  final String modifiedAt;
}

class WorkspaceBubble {
  WorkspaceBubble({
    required this.id,
    required this.docId,
    required this.docTitle,
    required this.page,
    required this.text,
    required this.excerptPreview,
    required this.position,
    required this.color,
  });

  final String id;
  final String docId;
  final String docTitle;
  int page;
  String text;
  final String excerptPreview;
  Offset position;
  Color color;
}

class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    required this.spec,
    this.radius = 16,
    this.padding,
    this.elevated = true,
  });

  final Widget child;
  final ThemeSpec spec;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final glass = spec.transparencyEnabled;
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: glass ? spec.chromeTint.withValues(alpha: spec.surfaceAlpha) : spec.chromeTint,
        border: Border.all(
          color: glass
              ? Colors.white.withValues(alpha: spec.isDark ? 0.18 : 0.55)
              : spec.borderColor,
          width: 1,
        ),
        boxShadow: elevated
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: spec.isDark ? 0.35 : 0.08),
                  blurRadius: 16,
                  offset: const Offset(0, 5),
                ),
              ]
            : null,
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );

    if (!glass) return ClipRRect(borderRadius: BorderRadius.circular(radius), child: box);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: spec.blurSigma, sigmaY: spec.blurSigma),
        child: box,
      ),
    );
  }
}

class _ColumnResizeHandle extends StatelessWidget {
  const _ColumnResizeHandle({required this.spec, required this.onDragDelta});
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
                color: spec.textSecondary.withValues(alpha: 0.4),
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
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: const Color(0xFF1B6EF3)),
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
  bool _transparencyEnabled = true;
  double _transparency = 55.0;
  FileViewMode _fileViewMode = FileViewMode.grid;

  bool _hintDismissed = false;
  bool _sidebarOpen = false;
  bool _verticalTabs = false;
  bool _immersiveMode = false;

  // Google Drive state
  bool _driveConnected = false;
  String _driveAccountEmail = 'pilot@mpdf.local';
  bool _driveBusy = false;
  final List<DriveFileEntry> _driveFiles = [
    const DriveFileEntry(
      fileId: 'gdrive-1',
      name: 'A320_FCOM_Rev_24',
      pageCount: 5490,
      sizeLabel: '18.2 MB',
      modifiedAt: 'Bugün',
    ),
    const DriveFileEntry(
      fileId: 'gdrive-2',
      name: 'LVO_CAT2_CAT3_Checklist',
      pageCount: 36,
      sizeLabel: '2.1 MB',
      modifiedAt: 'Dün',
    ),
  ];

  // Arama
  bool _searchOpen = false;
  String _searchQuery = '';

  // Sütun genişlikleri
  double _leftColumnWidth = 196.0;
  double _workspaceWidth = 340.0;
  double _inspectorWidth = 320.0;

  bool _workspaceOpen = false;
  bool _inspectorOpen = false;
  bool _annotateOpen = false;
  AnnotateTool _activeTool = AnnotateTool.highlight;
  InspectorTab _inspectorTab = InspectorTab.annotations;
  ReadingAxis _readingAxis = ReadingAxis.vertical;
  ToolbarSnapEdge _toolbarEdge = ToolbarSnapEdge.right;

  // PDF pinch-zoom
  final TransformationController _pdfTransform = TransformationController();
  double _pdfScale = 1.0;

  // Scrubber
  bool _scrubberVisible = false;
  bool _draggingScrubber = false;
  Timer? _scrubberTimer;

  // + balonu
  bool _addPopoverOpen = false;
  late final AnimationController _fabAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );

  // Dosyalar & Workspace
  final List<String> _folders = ['Inbox', 'My Files'];
  String _activeFolder = 'Inbox';
  final List<PdfTabItem> _docs = [];
  final List<PdfTabItem> _openTabs = [];
  int _activeTabIndex = 0;

  String? _selectedBubbleId;
  final TransformationController _workspaceTransform = TransformationController();
  final List<WorkspaceBubble> _bubbles = [];
  final List<String> _annotationsLog = [];

  File get _hintFlagFile => File('${Directory.systemTemp.path}/mpdf_hint_dismissed.flag');

  @override
  void initState() {
    super.initState();
    _loadHintState();
    if (kIncludeDemoFiles) {
      final d1 = PdfTabItem(
        id: 'demo-1',
        title: 'Sample Document',
        folder: 'Inbox',
        path: 'local://sample_1.pdf',
        pageCount: 120,
        sizeLabel: '2.4 MB',
        createdAt: '2026-12-30',
        currentPage: 12,
        bookmarks: [12, 48],
        favorite: true,
      );
      final d2 = PdfTabItem(
        id: 'demo-2',
        title: 'Quick Guide',
        folder: 'My Files',
        path: 'local://sample_2.pdf',
        pageCount: 24,
        sizeLabel: '1.1 MB',
        createdAt: '2026-12-30',
        currentPage: 3,
        bookmarks: [3],
      );
      _docs.addAll([d1, d2]);
      _openTabs.addAll([d1, d2]);
      _bubbles.add(
        WorkspaceBubble(
          id: 'b1',
          docId: d1.id,
          docTitle: d1.title,
          page: 12,
          text: 'Örnek alıntı — kartın üzerine dokunarak ilgili sayfaya dönebilirsin.',
          excerptPreview: 'Sayfa 12 kesiti',
          position: const Offset(28, 32),
          color: const Color(0xFFFFF1A8),
        ),
      );
    }
  }

  Future<void> _loadHintState() async {
    try {
      if (await _hintFlagFile.exists() && mounted) {
        setState(() => _hintDismissed = true);
      }
    } catch (_) {}
  }

  Future<void> _dismissHintForever() async {
    setState(() => _hintDismissed = true);
    try {
      await _hintFlagFile.writeAsString('1');
    } catch (_) {}
  }

  @override
  void dispose() {
    _scrubberTimer?.cancel();
    _fabAnim.dispose();
    _pdfTransform.dispose();
    _workspaceTransform.dispose();
    super.dispose();
  }

  ThemeSpec get _spec => ThemeSpec(
        base: _baseTheme,
        transparencyEnabled: _transparencyEnabled,
        transparency: _transparency,
      );

  bool get _isWide => MediaQuery.of(context).size.width >= 720;

  PdfTabItem? get _activeTab =>
      _openTabs.isEmpty ? null : _openTabs[_activeTabIndex.clamp(0, _openTabs.length - 1)];

  void _toggleAddPopover([bool? force]) {
    final next = force ?? !_addPopoverOpen;
    setState(() => _addPopoverOpen = next);
    next ? _fabAnim.forward() : _fabAnim.reverse();
  }

  // =========================================================
  // GOOGLE DRIVE ACTIONS (Ready for google_sign_in + googleapis)
  // =========================================================
  Future<void> _toggleDriveConnection() async {
    if (_driveConnected) {
      setState(() => _driveConnected = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Google Drive bağlantısı kapatıldı.')),
        );
      }
      return;
    }

    setState(() => _driveBusy = true);
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!mounted) return;
    setState(() {
      _driveBusy = false;
      _driveConnected = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Google Drive bağlandı ($_driveAccountEmail)')),
    );
  }

  Future<void> _openDrivePickerSheet() async {
    _toggleAddPopover(false);
    if (!_driveConnected) {
      await _toggleDriveConnection();
      if (!_driveConnected || !mounted) return;
    }

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final spec = _spec;
        return Padding(
          padding: const EdgeInsets.all(12),
          child: GlassSurface(
            spec: spec,
            radius: 20,
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.add_to_drive, color: spec.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Google Drive • $_driveAccountEmail',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _toggleDriveConnection();
                      },
                      child: const Text('Bağlantıyı Kes'),
                    ),
                  ],
                ),
                const Divider(),
                for (final entry in _driveFiles)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.picture_as_pdf, color: Color(0xFFD93829)),
                    title: Text(entry.name),
                    subtitle: Text('${entry.pageCount} p • ${entry.sizeLabel} • ${entry.modifiedAt}'),
                    trailing: const Icon(Icons.download_rounded),
                    onTap: () {
                      Navigator.pop(ctx);
                      _downloadFromDrive(entry);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _downloadFromDrive(DriveFileEntry entry) {
    final existingIdx = _docs.indexWhere((d) => d.driveFileId == entry.fileId);
    PdfTabItem item;
    if (existingIdx >= 0) {
      item = _docs[existingIdx];
    } else {
      item = PdfTabItem(
        id: 'drive-${entry.fileId}',
        title: entry.name,
        folder: 'My Files',
        path: 'gdrive://${entry.fileId}',
        pageCount: entry.pageCount,
        sizeLabel: entry.sizeLabel,
        createdAt: '2026-12-30',
        driveFileId: entry.fileId,
      );
      setState(() => _docs.insert(0, item));
    }
    _openDoc(item);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${entry.name} Drive\'dan indirildi ve açıldı.')),
    );
  }

  Future<void> _uploadActiveTabToDrive(PdfTabItem tab) async {
    if (!_driveConnected) {
      await _toggleDriveConnection();
      if (!_driveConnected || !mounted) return;
    }

    setState(() => _driveBusy = true);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;

    final fileId = tab.driveFileId ?? 'gdrive-${DateTime.now().millisecondsSinceEpoch}';
    tab.driveFileId = fileId;

    final existing = _driveFiles.indexWhere((e) => e.fileId == fileId);
    final updated = DriveFileEntry(
      fileId: fileId,
      name: tab.title,
      pageCount: tab.pageCount,
      sizeLabel: tab.sizeLabel,
      modifiedAt: 'Az önce yüklendi',
    );
    setState(() {
      _driveBusy = false;
      if (existing >= 0) {
        _driveFiles[existing] = updated;
      } else {
        _driveFiles.insert(0, updated);
      }
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${tab.title} Google Drive\'a yüklendi.')),
    );
  }

  void _triggerScrubber() {
    setState(() => _scrubberVisible = true);
    _scrubberTimer?.cancel();
    _scrubberTimer = Timer(const Duration(seconds: 3), () {
      if (!_draggingScrubber && mounted) setState(() => _scrubberVisible = false);
    });
  }

  void _jumpToPage(int target, {bool pushHistory = true}) {
    final tab = _activeTab;
    if (tab == null) return;
    final clamped = target.clamp(1, tab.pageCount);
    if (clamped == tab.currentPage) return;
    setState(() {
      if (pushHistory) tab.history = [...tab.history, tab.currentPage];
      tab.currentPage = clamped;
      _pdfTransform.value = Matrix4.identity();
      _pdfScale = 1.0;
    });
    _triggerScrubber();
  }

  void _navigateToBubbleSource(WorkspaceBubble bubble) {
    final tabIdx = _openTabs.indexWhere((t) => t.id == bubble.docId);
    if (tabIdx >= 0) {
      final targetDoc = _openTabs[tabIdx];
      setState(() {
        if (targetDoc.currentPage != bubble.page) {
          targetDoc.history = [...targetDoc.history, targetDoc.currentPage];
        }
        _activeTabIndex = tabIdx;
        targetDoc.currentPage = bubble.page.clamp(1, targetDoc.pageCount);
        _section = AppSection.reader;
        _pdfTransform.value = Matrix4.identity();
        _pdfScale = 1.0;
      });
      if (!_isWide && Navigator.of(context).canPop()) Navigator.of(context).pop();
      _triggerScrubber();
      return;
    }

    final docIdx = _docs.indexWhere((d) => d.id == bubble.docId);
    if (docIdx >= 0) {
      final doc = _docs[docIdx];
      setState(() {
        _openTabs.add(doc);
        _activeTabIndex = _openTabs.length - 1;
        doc.currentPage = bubble.page.clamp(1, doc.pageCount);
        _section = AppSection.reader;
      });
      if (!_isWide && Navigator.of(context).canPop()) Navigator.of(context).pop();
      _triggerScrubber();
    }
  }

  void _sendCurrentPageToWorkspace(PdfTabItem tab) {
    final b = WorkspaceBubble(
      id: 'ex-${DateTime.now().microsecondsSinceEpoch}',
      docId: tab.id,
      docTitle: tab.title,
      page: tab.currentPage,
      text: '${tab.title} • p.${tab.currentPage} (${_activeTool.name})',
      excerptPreview: 'Sayfa ${tab.currentPage} kesiti',
      position: Offset(28.0 + (_bubbles.length * 20) % 140, 36.0 + (_bubbles.length * 22) % 140),
      color: const Color(0xFFD8ECFF),
    );
    setState(() {
      _bubbles.add(b);
      _selectedBubbleId = b.id;
      if (_isWide) _workspaceOpen = true;
    });
    if (!_isWide) _showMobileWorkspaceSheet(tab);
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
      setState(() {
        for (final f in res.files) {
          final clean = f.name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
          final item = PdfTabItem(
            id: '${DateTime.now().microsecondsSinceEpoch}-${f.name}',
            title: clean.isEmpty ? f.name : clean,
            folder: _activeFolder,
            path: f.path ?? f.name,
            pageCount: 100,
            sizeLabel: '${(f.size / (1024 * 1024)).clamp(0.1, 999.0).toStringAsFixed(1)} MB',
            createdAt: '2026-12-30',
          );
          _docs.insert(0, item);
          _openTabs.add(item);
        }
        _activeTabIndex = _openTabs.length - 1;
        _section = AppSection.reader;
        _immersiveMode = false;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Dosya seçici açılamadı.')),
      );
    }
  }

  void _openDoc(PdfTabItem doc) {
    final idx = _openTabs.indexWhere((t) => t.id == doc.id);
    setState(() {
      if (idx >= 0) {
        _activeTabIndex = idx;
      } else {
        _openTabs.add(doc);
        _activeTabIndex = _openTabs.length - 1;
      }
      _section = AppSection.reader;
      _immersiveMode = false;
      _addPopoverOpen = false;
      _pdfTransform.value = Matrix4.identity();
      _pdfScale = 1.0;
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

  Future<void> _showMobileWorkspaceSheet(PdfTabItem tab) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.72,
        child: _buildWorkspacePanel(tab, _spec, isSheet: true),
      ),
    );
  }

  Future<void> _showMobileInspectorSheet(PdfTabItem tab) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.65,
        child: _buildInspectorPanel(tab, _spec, isSheet: true),
      ),
    );
  }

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
        body: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  AnimatedSize(
                    duration: const Duration(milliseconds: 180),
                    child: _immersiveMode ? const SizedBox.shrink() : _buildTopBar(spec),
                  ),
                  if (_searchOpen && !_immersiveMode) _buildSearchBar(spec),
                  Expanded(
                    child: Row(
                      children: [
                        if (_isWide && _section != AppSection.reader && _sidebarOpen && !_immersiveMode)
                          _buildSidebar(spec),
                        if (_isWide && _section == AppSection.reader && _verticalTabs && !_immersiveMode) ...[
                          SizedBox(width: _leftColumnWidth, child: _buildVerticalTabs(spec)),
                          _ColumnResizeHandle(
                            spec: spec,
                            onDragDelta: (dx) => setState(
                              () => _leftColumnWidth = (_leftColumnWidth + dx).clamp(140.0, 340.0).toDouble(),
                            ),
                          ),
                        ],
                        Expanded(child: _buildMainContent(spec)),
                      ],
                    ),
                  ),
                  if (!_isWide && _section != AppSection.reader && !_immersiveMode)
                    _buildMobileBottomNav(spec),
                ],
              ),
              if (_addPopoverOpen)
                Positioned.fill(
                  child: GestureDetector(
                    onTap: () => _toggleAddPopover(false),
                    behavior: HitTestBehavior.translucent,
                    child: Container(color: Colors.black.withValues(alpha: 0.12)),
                  ),
                ),
              if (_section != AppSection.reader && !_immersiveMode) ...[
                Positioned(
                  right: 18,
                  bottom: _isWide ? 82 : 134,
                  child: IgnorePointer(
                    ignoring: !_addPopoverOpen,
                    child: ScaleTransition(
                      scale: CurvedAnimation(parent: _fabAnim, curve: Curves.easeOutBack),
                      alignment: Alignment.bottomRight,
                      child: FadeTransition(opacity: _fabAnim, child: _buildAddPopover(spec)),
                    ),
                  ),
                ),
                Positioned(
                  right: 18,
                  bottom: _isWide ? 18 : 72,
                  child: _buildRotatingPlusFab(spec),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar(ThemeSpec spec) {
    final q = _searchQuery.trim().toLowerCase();
    final matches = q.isEmpty
        ? const <PdfTabItem>[]
        : _docs.where((d) => d.title.toLowerCase().contains(q)).toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
      child: GlassSurface(
        spec: spec,
        radius: 14,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Dosya veya sayfa ara...',
                border: InputBorder.none,
                isDense: true,
                prefixIcon: const Icon(Icons.search, size: 18),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => setState(() {
                    _searchOpen = false;
                    _searchQuery = '';
                  }),
                ),
              ),
              onChanged: (v) => setState(() => _searchQuery = v),
            ),
            if (matches.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: matches.length,
                  itemBuilder: (ctx, i) {
                    final doc = matches[i];
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.picture_as_pdf, size: 18, color: Color(0xFFD93829)),
                      title: Text(doc.title),
                      subtitle: Text('p.${doc.currentPage} / ${doc.pageCount}'),
                      onTap: () {
                        setState(() => _searchOpen = false);
                        _openDoc(doc);
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(ThemeSpec spec) {
    final isReader = _section == AppSection.reader;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 2),
      child: GlassSurface(
        spec: spec,
        radius: 16,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: SizedBox(
          height: 42,
          child: Row(
            children: [
              if (isReader) ...[
                IconButton(
                  icon: const Icon(Icons.chevron_left, size: 22),
                  onPressed: () => setState(() => _section = AppSection.home),
                ),
                if (_isWide)
                  IconButton(
                    icon: Icon(_verticalTabs ? Icons.view_day_outlined : Icons.view_sidebar_outlined, size: 20),
                    onPressed: () => setState(() => _verticalTabs = !_verticalTabs),
                  ),
              ] else ...[
                if (_isWide)
                  IconButton(
                    icon: const Icon(Icons.menu_open, size: 20),
                    onPressed: () => setState(() => _sidebarOpen = !_sidebarOpen),
                  ),
                if (_isWide)
                  for (final e in const [
                    ('Home', AppSection.home),
                    ('Tools', AppSection.tools),
                    ('My Files', AppSection.myFiles),
                    ('Settings', AppSection.settings),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(e.$1),
                        selected: _section == e.$2,
                        onSelected: (_) => setState(() => _section = e.$2),
                      ),
                    ),
              ],
              const Spacer(),
              IconButton(
                tooltip: 'Ara',
                icon: Icon(Icons.search, size: 20, color: _searchOpen ? spec.accent : null),
                onPressed: () => setState(() => _searchOpen = !_searchOpen),
              ),
              if (isReader) ...[
                if (_toolbarEdge == ToolbarSnapEdge.top && _annotateOpen)
                  _buildAnnotateActions(spec, horizontal: true),
                IconButton(
                  tooltip: 'Google Drive\'a Yükle',
                  icon: _driveBusy
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(Icons.cloud_upload_outlined, size: 20, color: _driveConnected ? spec.accent : null),
                  onPressed: () {
                    final tab = _activeTab;
                    if (tab != null) _uploadActiveTabToDrive(tab);
                  },
                ),
                IconButton(
                  tooltip: 'Sayfa Yönü',
                  icon: Icon(_readingAxis == ReadingAxis.vertical ? Icons.swap_horiz : Icons.swap_vert, size: 20),
                  onPressed: () {
                    setState(() {
                      _readingAxis = _readingAxis == ReadingAxis.vertical
                          ? ReadingAxis.horizontal
                          : ReadingAxis.vertical;
                    });
                    _triggerScrubber();
                  },
                ),
                IconButton(
                  tooltip: 'Annotate',
                  icon: Icon(Icons.edit_note, size: 21, color: _annotateOpen ? spec.accent : null),
                  onPressed: () => setState(() => _annotateOpen = !_annotateOpen),
                ),
                IconButton(
                  tooltip: 'Index',
                  icon: Icon(Icons.menu_book_outlined, size: 20, color: _inspectorOpen ? spec.accent : null),
                  onPressed: () {
                    final tab = _activeTab;
                    if (!_isWide && tab != null) {
                      _showMobileInspectorSheet(tab);
                    } else {
                      setState(() => _inspectorOpen = !_inspectorOpen);
                    }
                  },
                ),
                IconButton(
                  tooltip: 'Workspace',
                  icon: Icon(
                    Icons.dashboard_customize_outlined,
                    size: 20,
                    color: _workspaceOpen ? spec.accent : null,
                  ),
                  onPressed: () {
                    final tab = _activeTab;
                    if (!_isWide && tab != null) {
                      _showMobileWorkspaceSheet(tab);
                    } else {
                      setState(() => _workspaceOpen = !_workspaceOpen);
                    }
                  },
                ),
              ] else ...[
                IconButton(
                  tooltip: 'Google Drive',
                  icon: Icon(
                    _driveConnected ? Icons.cloud_done_outlined : Icons.add_to_drive,
                    size: 20,
                    color: _driveConnected ? const Color(0xFF10B981) : null,
                  ),
                  onPressed: _openDrivePickerSheet,
                ),
                IconButton(
                  tooltip: 'Görünüm',
                  icon: Icon(_fileViewMode == FileViewMode.grid ? Icons.view_list : Icons.grid_view, size: 20),
                  onPressed: () => setState(() {
                    _fileViewMode = _fileViewMode == FileViewMode.grid
                        ? FileViewMode.list
                        : FileViewMode.grid;
                  }),
                ),
                if (_section == AppSection.myFiles)
                  TextButton.icon(
                    onPressed: _pickFiles,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Dosya Ekle'),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAnnotateActions(ThemeSpec spec, {required bool horizontal}) {
    final tab = _activeTab;
    Widget toolBtn(AnnotateTool t, IconData icon, String label) {
      final active = _activeTool == t;
      return IconButton(
        tooltip: label,
        visualDensity: VisualDensity.compact,
        icon: Icon(icon, size: 19, color: active ? spec.accent : spec.textPrimary),
        onPressed: () {
          setState(() => _activeTool = t);
          if (tab != null) {
            _annotationsLog.insert(0, '$label • p.${tab.currentPage}');
          }
        },
      );
    }

    final children = [
      toolBtn(AnnotateTool.highlight, Icons.highlight, 'Highlight'),
      toolBtn(AnnotateTool.underline, Icons.format_underlined, 'Underline'),
      toolBtn(AnnotateTool.text, Icons.text_fields, 'Text'),
      toolBtn(AnnotateTool.draw, Icons.gesture, 'Draw'),
      if (tab != null)
        IconButton(
          tooltip: 'Send to Workspace',
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.post_add, size: 19, color: spec.accent),
          onPressed: () => _sendCurrentPageToWorkspace(tab),
        ),
      GestureDetector(
        onPanEnd: (d) {
          final vx = d.velocity.pixelsPerSecond.dx;
          final vy = d.velocity.pixelsPerSecond.dy;
          setState(() {
            if (vy.abs() > vx.abs() && vy < -120) {
              _toolbarEdge = ToolbarSnapEdge.top;
            } else if (vx < -120) {
              _toolbarEdge = ToolbarSnapEdge.left;
            } else if (vx > 120) {
              _toolbarEdge = ToolbarSnapEdge.right;
            } else if (_toolbarEdge == ToolbarSnapEdge.top) {
              _toolbarEdge = ToolbarSnapEdge.right;
            }
          });
        },
        child: const Padding(
          padding: EdgeInsets.all(5),
          child: Icon(Icons.drag_handle, size: 19),
        ),
      ),
    ];

    return horizontal ? Row(mainAxisSize: MainAxisSize.min, children: children) : Column(mainAxisSize: MainAxisSize.min, children: children);
  }

  Widget _buildMobileBottomNav(ThemeSpec spec) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
      child: GlassSurface(
        spec: spec,
        radius: 18,
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _mobileNavItem(Icons.home_outlined, 'Home', AppSection.home, spec),
            _mobileNavItem(Icons.build_outlined, 'Tools', AppSection.tools, spec),
            _mobileNavItem(Icons.folder_outlined, 'Files', AppSection.myFiles, spec),
            _mobileNavItem(Icons.settings_outlined, 'Settings', AppSection.settings, spec),
          ],
        ),
      ),
    );
  }

  Widget _mobileNavItem(IconData icon, String label, AppSection target, ThemeSpec spec) {
    final active = _section == target;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() => _section = target),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 19, color: active ? spec.accent : spec.textSecondary),
            Text(label, style: TextStyle(fontSize: 10, fontWeight: active ? FontWeight.w700 : FontWeight.w500, color: active ? spec.accent : spec.textSecondary)),
          ],
        ),
      ),
    );
  }

  Widget _buildSidebar(ThemeSpec spec) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 0, 8),
      child: SizedBox(
        width: 200,
        child: GlassSurface(
          spec: spec,
          radius: 18,
          child: ListView(
            children: [
              ListTile(dense: true, leading: const Icon(Icons.home_outlined), title: const Text('Home'), onTap: () => setState(() => _section = AppSection.home)),
              ListTile(dense: true, leading: const Icon(Icons.build_outlined), title: const Text('Tools'), onTap: () => setState(() => _section = AppSection.tools)),
              ListTile(dense: true, leading: const Icon(Icons.folder_outlined), title: const Text('My Files'), onTap: () => setState(() => _section = AppSection.myFiles)),
              const Divider(height: 16),
              ListTile(
                dense: true,
                leading: Icon(
                  _driveConnected ? Icons.cloud_done_outlined : Icons.cloud_outlined,
                  size: 18,
                  color: _driveConnected ? const Color(0xFF10B981) : null,
                ),
                title: Text(_driveConnected ? 'Google Drive (Bağlı)' : 'Google Drive'),
                onTap: _openDrivePickerSheet,
              ),
              const Divider(height: 16),
              ListTile(dense: true, leading: const Icon(Icons.settings_outlined), title: const Text('Settings'), onTap: () => setState(() => _section = AppSection.settings)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVerticalTabs(ThemeSpec spec) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 0, 8),
      child: GlassSurface(
        spec: spec,
        radius: 16,
        padding: const EdgeInsets.all(6),
        child: ListView.builder(
          itemCount: _openTabs.length,
          itemBuilder: (ctx, i) {
            final active = i == _activeTabIndex;
            final doc = _openTabs[i];
            return Container(
              margin: const EdgeInsets.only(bottom: 4),
              decoration: BoxDecoration(
                color: active ? spec.accent.withValues(alpha: 0.16) : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.picture_as_pdf, size: 17, color: Color(0xFFD93829)),
                title: Text(doc.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: InkWell(onTap: () => _closeTab(i), child: const Icon(Icons.close, size: 14)),
                onTap: () => setState(() => _activeTabIndex = i),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildMainContent(ThemeSpec spec) => switch (_section) {
        AppSection.home => _buildHome(spec),
        AppSection.tools => _buildTools(spec),
        AppSection.myFiles => _buildMyFiles(spec),
        AppSection.settings => _buildSettings(spec),
        AppSection.reader => _buildReader(spec),
      };

  Widget _buildHome(ThemeSpec spec) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 110),
      children: [
        const Text('Home', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        if (!_hintDismissed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: GlassSurface(
              spec: spec,
              radius: 14,
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 18, color: spec.accent),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('PDF belgelerini aç, sekmelerle çalış ve Workspace\'e alıntı topla.')),
                  IconButton(icon: const Icon(Icons.close, size: 17), onPressed: _dismissHintForever),
                ],
              ),
            ),
          ),
        const Text('Recents', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        if (_docs.isEmpty)
          Text('Henüz dosya yok.', style: TextStyle(color: spec.textSecondary))
        else if (_fileViewMode == FileViewMode.list)
          for (final d in _docs)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: GlassSurface(
                spec: spec,
                radius: 12,
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.picture_as_pdf, color: Color(0xFFD93829)),
                  title: Text(d.title),
                  subtitle: Text('${d.pageCount} p • ${d.sizeLabel}'),
                  onTap: () => _openDoc(d),
                ),
              ),
            )
        else
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final d in _docs)
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _openDoc(d),
                  child: SizedBox(
                    width: _isWide ? 148 : (MediaQuery.of(context).size.width - 42) / 2,
                    child: GlassSurface(
                      spec: spec,
                      radius: 14,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          const Icon(Icons.picture_as_pdf, size: 28, color: Color(0xFFD93829)),
                          const SizedBox(height: 6),
                          Text(d.title, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis),
                          Text('${d.pageCount} p', style: TextStyle(fontSize: 11, color: spec.textSecondary)),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildTools(ThemeSpec spec) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Tools', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final t in const [('Annotate', Icons.highlight), ('Workspace', Icons.dashboard_customize_outlined)])
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    if (_docs.isEmpty) {
                      _pickFiles();
                      return;
                    }
                    _openDoc(_docs.first);
                    setState(() {
                      if (t.$1 == 'Annotate') _annotateOpen = true;
                      if (t.$1 == 'Workspace') _workspaceOpen = true;
                    });
                  },
                  child: SizedBox(
                    width: 148,
                    child: GlassSurface(
                      spec: spec,
                      radius: 14,
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Icon(t.$2, color: spec.accent),
                          const SizedBox(height: 6),
                          Text(t.$1, style: const TextStyle(fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      );

  Widget _buildMyFiles(ThemeSpec spec) {
    final list = _docs.where((d) => _activeFolder == 'My Files' || d.folder == _activeFolder).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(_activeFolder, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final f in _folders)
              ChoiceChip(label: Text(f), selected: _activeFolder == f, onSelected: (_) => setState(() => _activeFolder = f)),
          ],
        ),
        const SizedBox(height: 12),
        if (_fileViewMode == FileViewMode.grid)
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final d in list)
                SizedBox(
                  width: _isWide ? 156 : (MediaQuery.of(context).size.width - 42) / 2,
                  child: GlassSurface(
                    spec: spec,
                    radius: 14,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _openDoc(d),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          children: [
                            const Icon(Icons.picture_as_pdf, size: 28, color: Color(0xFFD93829)),
                            const SizedBox(height: 6),
                            Text(d.title, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          )
        else
          for (final d in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: GlassSurface(
                spec: spec,
                radius: 12,
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.picture_as_pdf, color: Color(0xFFD93829)),
                  title: Text(d.title),
                  subtitle: Text('${d.pageCount} sayfa • ${d.sizeLabel}'),
                  onTap: () => _openDoc(d),
                ),
              ),
            ),
      ],
    );
  }

  Widget _buildSettings(ThemeSpec spec) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 110),
      children: [
        const Text('Settings', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        GlassSurface(
          spec: spec,
          radius: 16,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentedButton<BaseThemeMode>(
                segments: const [
                  ButtonSegment(value: BaseThemeMode.lightMat, label: Text('Light-Mat')),
                  ButtonSegment(value: BaseThemeMode.darkOled, label: Text('Dark-OLED')),
                  ButtonSegment(value: BaseThemeMode.sepia, label: Text('Sepia')),
                ],
                selected: {_baseTheme},
                onSelectionChanged: (s) => setState(() => _baseTheme = s.first),
              ),
              const Divider(height: 20),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Transparency'),
                value: _transparencyEnabled,
                onChanged: (v) => setState(() => _transparencyEnabled = v),
              ),
              if (_transparencyEnabled) ...[
                Row(
                  children: [
                    const Text('Şeffaflık'),
                    const Spacer(),
                    Text('${_transparency.round()} / 100', style: TextStyle(color: spec.accent, fontWeight: FontWeight.w700)),
                  ],
                ),
                Slider(
                  value: _transparency,
                  min: 0,
                  max: 100,
                  divisions: 100,
                  onChanged: (v) => setState(() => _transparency = v),
                ),
              ],
              const Divider(height: 20),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  _driveConnected ? Icons.cloud_done_rounded : Icons.add_to_drive_rounded,
                  color: _driveConnected ? const Color(0xFF10B981) : spec.accent,
                ),
                title: const Text('Google Drive Bağlantısı'),
                subtitle: Text(_driveConnected ? 'Bağlı: $_driveAccountEmail' : 'Bağlı değil'),
                trailing: FilledButton.tonal(
                  onPressed: _toggleDriveConnection,
                  child: Text(_driveConnected ? 'Kes' : 'Bağlan'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassSurface(
          spec: spec,
          radius: 16,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('mpdf v$kAppVersion (Build $kAppBuild)', style: TextStyle(fontWeight: FontWeight.w800, color: spec.accent)),
              const SizedBox(height: 6),
              for (final c in kChangelog) Text('• $c', style: TextStyle(fontSize: 12, color: spec.textSecondary)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReader(ThemeSpec spec) {
    final tab = _activeTab;
    if (tab == null) {
      return Center(child: FilledButton.icon(onPressed: _pickFiles, icon: const Icon(Icons.folder_open), label: const Text('Files')));
    }

    return Column(
      children: [
        if (!_verticalTabs && !_immersiveMode) _buildHorizontalTabs(spec),
        Expanded(
          child: Row(
            children: [
              Expanded(child: _buildPdfViewport(tab, spec)),
              if (_isWide && _workspaceOpen) ...[
                _ColumnResizeHandle(
                  spec: spec,
                  onDragDelta: (dx) => setState(() => _workspaceWidth = (_workspaceWidth - dx).clamp(240.0, 660.0).toDouble()),
                ),
                SizedBox(width: _workspaceWidth, child: _buildWorkspacePanel(tab, spec)),
              ],
              if (_isWide && _inspectorOpen) ...[
                _ColumnResizeHandle(
                  spec: spec,
                  onDragDelta: (dx) => setState(() => _inspectorWidth = (_inspectorWidth - dx).clamp(260.0, 540.0).toDouble()),
                ),
                SizedBox(width: _inspectorWidth, child: _buildInspectorPanel(tab, spec)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // =========================================================
  // 2) CHROME TARZI SÜRÜKLE-BIRAK SEKME ÇUBUĞU
  // =========================================================
  Widget _buildHorizontalTabs(ThemeSpec spec) {
    return Container(
      height: 38,
      color: spec.canvasBg.withValues(alpha: 0.72),
      child: ReorderableListView.builder(
        scrollDirection: Axis.horizontal,
        buildDefaultDragHandles: false,
        padding: const EdgeInsets.only(left: 8, right: 8, top: 4),
        itemCount: _openTabs.length,
        onReorder: (oldIndex, newIndex) {
          setState(() {
            if (newIndex > oldIndex) newIndex -= 1;
            final moved = _openTabs.removeAt(oldIndex);
            _openTabs.insert(newIndex, moved);
            if (_activeTabIndex == oldIndex) {
              _activeTabIndex = newIndex;
            } else if (oldIndex < _activeTabIndex && newIndex >= _activeTabIndex) {
              _activeTabIndex -= 1;
            } else if (oldIndex > _activeTabIndex && newIndex <= _activeTabIndex) {
              _activeTabIndex += 1;
            }
          });
        },
        itemBuilder: (ctx, i) {
          final active = i == _activeTabIndex;
          final doc = _openTabs[i];
          return ReorderableDelayedDragStartListener(
            key: ValueKey(doc.id),
            index: i,
            child: GestureDetector(
              onTap: () => setState(() => _activeTabIndex = i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                margin: EdgeInsets.only(right: 2, top: active ? 0 : 4),
                padding: const EdgeInsets.only(left: 12, right: 4),
                decoration: BoxDecoration(
                  color: active ? spec.pageBg : spec.chromeTint.withValues(alpha: 0.55),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
                  border: Border(
                    top: BorderSide(color: active ? spec.borderColor : Colors.transparent),
                    left: BorderSide(color: active ? spec.borderColor : Colors.transparent),
                    right: BorderSide(color: active ? spec.borderColor : Colors.transparent),
                  ),
                  boxShadow: active
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 8,
                            offset: const Offset(0, -1),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 190),
                      child: Text(
                        doc.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                          color: active ? spec.textPrimary : spec.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
                      padding: EdgeInsets.zero,
                      icon: Icon(Icons.close, size: 13, color: spec.textSecondary),
                      onPressed: () => _closeTab(i),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPdfViewport(PdfTabItem tab, ThemeSpec spec) {
    final progress = (tab.currentPage - 1) / math.max(1, tab.pageCount - 1);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (_pdfScale <= 1.05) setState(() => _immersiveMode = !_immersiveMode);
      },
      onDoubleTap: () {
        setState(() {
          if (_pdfScale > 1.05) {
            _pdfTransform.value = Matrix4.identity();
            _pdfScale = 1.0;
          } else {
            _pdfTransform.value = Matrix4.diagonal3Values(2.0, 2.0, 1.0);
            _pdfScale = 2.0;
          }
        });
      },
      onVerticalDragUpdate: (d) {
        if (_pdfScale > 1.05) return;
        _triggerScrubber();
        if (_readingAxis == ReadingAxis.vertical && d.primaryDelta != null) {
          _jumpToPage(tab.currentPage + (d.primaryDelta! < 0 ? 1 : -1), pushHistory: false);
        }
      },
      onHorizontalDragUpdate: (d) {
        if (_pdfScale > 1.05) return;
        _triggerScrubber();
        if (_readingAxis == ReadingAxis.horizontal && d.primaryDelta != null) {
          _jumpToPage(tab.currentPage + (d.primaryDelta! < 0 ? 1 : -1), pushHistory: false);
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          InteractiveViewer(
            transformationController: _pdfTransform,
            minScale: 1.0,
            maxScale: 4.5,
            panEnabled: _pdfScale > 1.02,
            onInteractionUpdate: (_) {
              final next = _pdfTransform.value.getMaxScaleOnAxis();
              if ((next - _pdfScale).abs() > 0.02) setState(() => _pdfScale = next);
            },
            child: Container(
              color: spec.pageBg,
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tab.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const Divider(height: 18),
                  Text('Sayfa ${tab.currentPage} / ${tab.pageCount}', style: TextStyle(fontWeight: FontWeight.w700, color: spec.accent)),
                  const SizedBox(height: 8),
                  Text('Aktif araç: ${_activeTool.name} • Ölçek: ${_pdfScale.toStringAsFixed(1)}x', style: TextStyle(color: spec.textSecondary)),
                ],
              ),
            ),
          ),

          if (_annotateOpen && !_immersiveMode && _toolbarEdge != ToolbarSnapEdge.top)
            Positioned(
              right: _toolbarEdge == ToolbarSnapEdge.right ? 10 : null,
              left: _toolbarEdge == ToolbarSnapEdge.left ? 10 : null,
              top: 32,
              child: GlassSurface(
                spec: spec,
                radius: 20,
                padding: const EdgeInsets.all(4),
                child: _buildAnnotateActions(spec, horizontal: false),
              ),
            ),

          if (_readingAxis == ReadingAxis.vertical)
            Positioned(
              right: 4,
              top: 24,
              bottom: 64,
              child: IgnorePointer(
                ignoring: !_scrubberVisible,
                child: AnimatedOpacity(
                  opacity: _scrubberVisible ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: _buildScrubberTrack(tab, progress, vertical: true, spec: spec),
                ),
              ),
            ),

          if (!_immersiveMode)
            Positioned(
              right: 12,
              bottom: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: const Color(0xFF1F242D).withValues(alpha: 0.9), borderRadius: BorderRadius.circular(14)),
                child: Text('${tab.currentPage} of ${tab.pageCount}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildScrubberTrack(PdfTabItem tab, double progress, {required bool vertical, required ThemeSpec spec}) {
    return LayoutBuilder(
      builder: (ctx, c) => GestureDetector(
        onVerticalDragStart: (_) => _draggingScrubber = true,
        onVerticalDragUpdate: (d) {
          final p = (d.localPosition.dy / math.max(1.0, c.maxHeight)).clamp(0.0, 1.0).toDouble();
          _jumpToPage((p * (tab.pageCount - 1)).round() + 1, pushHistory: false);
        },
        onVerticalDragEnd: (_) => _draggingScrubber = false,
        child: SizedBox(
          width: 22,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(width: 4, color: Colors.black26),
              Positioned(
                top: ((c.maxHeight - 22) * progress).clamp(0.0, c.maxHeight),
                child: Container(width: 16, height: 22, decoration: BoxDecoration(color: spec.accent, borderRadius: BorderRadius.circular(8))),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWorkspacePanel(PdfTabItem tab, ThemeSpec spec, {bool isSheet = false}) {
    return Padding(
      padding: EdgeInsets.fromLTRB(isSheet ? 10 : 0, 4, isSheet ? 10 : 6, 8),
      child: GlassSurface(
        spec: spec,
        radius: 18,
        child: Column(
          children: [
            SizedBox(
              height: 44,
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  Icon(Icons.dashboard_customize, size: 17, color: spec.accent),
                  const SizedBox(width: 8),
                  const Text('Workspace', style: TextStyle(fontWeight: FontWeight.w700)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => isSheet ? Navigator.of(context).pop() : setState(() => _workspaceOpen = false),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: InteractiveViewer(
                transformationController: _workspaceTransform,
                minScale: 0.4,
                maxScale: 3.0,
                constrained: false,
                child: SizedBox(
                  width: 1200,
                  height: 900,
                  child: Stack(
                    children: [
                      for (final b in _bubbles)
                        Positioned(
                          left: b.position.dx,
                          top: b.position.dy,
                          child: GestureDetector(
                            onTap: () => _navigateToBubbleSource(b),
                            onPanUpdate: (d) => setState(() {
                              _selectedBubbleId = b.id;
                              b.position += d.delta;
                            }),
                            child: Container(
                              width: 230,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: b.color,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: _selectedBubbleId == b.id ? spec.accent : Colors.black12,
                                  width: _selectedBubbleId == b.id ? 2 : 1,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${b.docTitle} • p.${b.page}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.black87)),
                                  const SizedBox(height: 4),
                                  Text(b.text, style: const TextStyle(fontSize: 12, color: Colors.black87)),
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
          ],
        ),
      ),
    );
  }

  // =========================================================
  // 1) PDF EXPERT SAĞ INSPECTOR (SS'DEKİ DÜZEN)
  // =========================================================
  Widget _buildInspectorPanel(PdfTabItem tab, ThemeSpec spec, {bool isSheet = false}) {
    final activeTitle = switch (_inspectorTab) {
      InspectorTab.outlines => 'Outlines',
      InspectorTab.bookmarks => 'Bookmarks',
      InspectorTab.annotations => 'Annotations',
    };

    return Padding(
      padding: EdgeInsets.fromLTRB(isSheet ? 10 : 0, 4, 8, 8),
      child: GlassSurface(
        spec: spec,
        radius: 18,
        child: Column(
          children: [
            // Üst satır: Sol çöp kutusu, ortada aktif başlık, sağda kapatma
            SizedBox(
              height: 44,
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Temizle',
                    icon: Icon(Icons.delete_outline, size: 19, color: spec.textSecondary),
                    onPressed: () {
                      setState(() {
                        if (_inspectorTab == InspectorTab.annotations) {
                          _annotationsLog.clear();
                        } else if (_inspectorTab == InspectorTab.bookmarks) {
                          tab.bookmarks = [];
                        }
                      });
                    },
                  ),
                  Expanded(
                    child: Text(
                      activeTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: spec.textPrimary),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => isSheet ? Navigator.of(context).pop() : setState(() => _inspectorOpen = false),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            // İkinci satır: 3 ikonlu yatay şerit (Bookmarks / Outlines / Annotations)
            Row(
              children: [
                _inspectorIconSegment(
                  spec: spec,
                  icon: Icons.bookmark_border,
                  selected: _inspectorTab == InspectorTab.bookmarks,
                  onTap: () => setState(() => _inspectorTab = InspectorTab.bookmarks),
                ),
                _inspectorIconSegment(
                  spec: spec,
                  icon: Icons.format_list_bulleted,
                  selected: _inspectorTab == InspectorTab.outlines,
                  onTap: () => setState(() => _inspectorTab = InspectorTab.outlines),
                ),
                _inspectorIconSegment(
                  spec: spec,
                  icon: Icons.sticky_note_2_outlined,
                  selected: _inspectorTab == InspectorTab.annotations,
                  onTap: () => setState(() => _inspectorTab = InspectorTab.annotations),
                ),
              ],
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                children: switch (_inspectorTab) {
                  InspectorTab.outlines => [
                      for (final p in const [1, 12, 48])
                        ListTile(dense: true, title: Text('Bölüm • Sayfa $p'), onTap: () => _jumpToPage(p)),
                    ],
                  InspectorTab.bookmarks => [
                      for (final p in tab.bookmarks)
                        ListTile(dense: true, title: Text('Page $p'), onTap: () => _jumpToPage(p)),
                    ],
                  InspectorTab.annotations => _annotationsLog.isEmpty
                      ? [
                          Padding(
                            padding: const EdgeInsets.only(top: 64),
                            child: Center(
                              child: Text('Annotations will appear here', style: TextStyle(fontSize: 12.5, color: spec.textSecondary)),
                            ),
                          ),
                        ]
                      : [
                          for (final a in _annotationsLog)
                            ListTile(dense: true, leading: const Icon(Icons.highlight, size: 16), title: Text(a)),
                        ],
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _inspectorIconSegment({
    required ThemeSpec spec,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 36,
          decoration: BoxDecoration(
            color: selected ? spec.accent.withValues(alpha: 0.14) : Colors.transparent,
            border: Border(bottom: BorderSide(color: selected ? spec.accent : Colors.transparent, width: 2)),
          ),
          child: Icon(icon, size: 18, color: selected ? spec.accent : spec.textSecondary),
        ),
      ),
    );
  }

  Widget _buildRotatingPlusFab(ThemeSpec spec) {
    return GestureDetector(
      onTap: () => _toggleAddPopover(),
      child: Container(
        width: 54,
        height: 54,
        decoration: BoxDecoration(shape: BoxShape.circle, color: spec.accent),
        child: RotationTransition(
          turns: Tween<double>(begin: 0.0, end: 0.125).animate(_fabAnim),
          child: const Icon(Icons.add, color: Colors.white, size: 28),
        ),
      ),
    );
  }

  Widget _buildAddPopover(ThemeSpec spec) {
    return SizedBox(
      width: 220,
      child: GlassSurface(
        spec: spec,
        radius: 18,
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(dense: true, leading: Icon(Icons.folder_open, color: spec.accent), title: const Text('Files'), onTap: _pickFiles),
            ListTile(
              dense: true,
              leading: Icon(_driveConnected ? Icons.cloud_done : Icons.cloud_outlined, color: const Color(0xFF10B981)),
              title: Text(_driveConnected ? 'Google Drive' : 'Drive Bağla'),
              onTap: _openDrivePickerSheet,
            ),
            ListTile(dense: true, leading: const Icon(Icons.cloud_queue, color: Color(0xFF2563EB)), title: const Text('Dropbox'), onTap: () => _toggleAddPopover(false)),
          ],
        ),
      ),
    );
  }
}
