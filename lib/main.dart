import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

const String kAppVersion = '0.6.0';
const int kAppBuild = 7;

/// Yayın sürümünde false yapıldığında demo dosyalar tamamen gizlenir.
const bool kIncludeDemoFiles = true;

const List<String> kChangelog = [
  'v0.6.0 (Build 7) — Responsive mobil/tablet düzeni, Workspace kartına tıklayınca ilgili PDF ve sayfaya dönüş, excerpt snippet önizleme kutusu, sayfa altı sürüm yazısının kaldırılması ve Google Drive metin temizliği.',
  'v0.5.1 (Build 6) — Outlines / Marks / Notes eliptik çerçeve boşluk düzeltmesi.',
  'v0.5.0 (Build 5) — Liquid Glass + 0–100 şeffaflık çubuğu, genişleyen + balonu ve çift yönlü sütun genişletme.',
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

class ThemeSpec {
  const ThemeSpec({
    required this.base,
    required this.glassEnabled,
    required this.transparency,
  });

  final BaseThemeMode base;
  final bool glassEnabled;
  final double transparency; // 0..100

  bool get isDark => base == BaseThemeMode.darkOled;
  double get tNorm => (transparency / 100.0).clamp(0.0, 1.0).toDouble();
  double get blurSigma => glassEnabled ? (6.0 + tNorm * 20.0) : 0.0;
  double get surfaceAlpha =>
      glassEnabled ? (0.94 - tNorm * 0.64).clamp(0.28, 0.96).toDouble() : 1.0;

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

class WorkspaceLink {
  const WorkspaceLink({required this.fromId, required this.toId});
  final String fromId;
  final String toId;
}

class _LiquidAmbientBackground extends StatelessWidget {
  const _LiquidAmbientBackground({required this.spec, required this.child});
  final ThemeSpec spec;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = 0.24 + spec.tNorm * 0.44;
    final colors = switch (spec.base) {
      BaseThemeMode.lightMat => [
          const Color(0xFF4F9CFF).withValues(alpha: s * 0.65),
          const Color(0xFFA78BFA).withValues(alpha: s * 0.50),
          const Color(0xFF38BDF8).withValues(alpha: s * 0.50),
        ],
      BaseThemeMode.darkOled => [
          const Color(0xFF1D4ED8).withValues(alpha: s * 0.60),
          const Color(0xFF6D28D9).withValues(alpha: s * 0.45),
          const Color(0xFF0E7490).withValues(alpha: s * 0.48),
        ],
      BaseThemeMode.sepia => [
          const Color(0xFFF59E0B).withValues(alpha: s * 0.38),
          const Color(0xFFD97706).withValues(alpha: s * 0.30),
          const Color(0xFFFB7185).withValues(alpha: s * 0.22),
        ],
    };

    return ColoredBox(
      color: spec.canvasBg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (spec.glassEnabled) ...[
            Positioned(left: -120, top: -90, child: _Orb(size: 440, color: colors[0])),
            Positioned(right: -110, top: 70, child: _Orb(size: 400, color: colors[1])),
            Positioned(left: 160, bottom: -140, child: _Orb(size: 480, color: colors[2])),
          ],
          child,
        ],
      ),
    );
  }
}

class _Orb extends StatelessWidget {
  const _Orb({required this.size, required this.color});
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
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0.0)]),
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
    this.elevated = true,
  });

  final Widget child;
  final ThemeSpec spec;
  final Color? tint;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final baseTint = tint ?? spec.chromeTint;
    final glass = spec.glassEnabled;
    final rimAlpha = spec.isDark
        ? (0.14 + spec.tNorm * 0.24)
        : (0.48 + spec.tNorm * 0.36);

    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: glass ? null : baseTint,
        gradient: glass
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: spec.isDark ? 0.16 : 0.56),
                  baseTint.withValues(alpha: spec.surfaceAlpha),
                  Colors.white.withValues(alpha: spec.isDark ? 0.05 : 0.20),
                ],
              )
            : null,
        border: Border.all(
          color: glass
              ? Colors.white.withValues(alpha: rimAlpha.clamp(0.12, 0.88).toDouble())
              : spec.borderColor,
          width: glass ? 1.15 : 1.0,
        ),
        boxShadow: elevated
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: glass ? (spec.isDark ? 0.40 : 0.12) : 0.06),
                  blurRadius: glass ? 24 : 10,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );

    if (!glass) return ClipRRect(borderRadius: BorderRadius.circular(radius), child: box);

    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: spec.blurSigma, sigmaY: spec.blurSigma),
          child: box,
        ),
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
                color: spec.textSecondary.withValues(alpha: 0.40),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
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
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  decoration: BoxDecoration(
                    color: i == selectedIndex
                        ? (spec.isDark
                            ? spec.accent.withValues(alpha: 0.34)
                            : Colors.white.withValues(alpha: spec.glassEnabled ? 0.90 : 1.0))
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(17),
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
  bool _glassEnabled = true;
  double _glassTransparency = 60.0;
  FileViewMode _fileViewMode = FileViewMode.grid;

  bool _hintDismissed = false;
  bool _sidebarOpen = false;
  bool _verticalTabs = false;
  bool _immersiveMode = false;

  // Geniş ekran manuel sütun genişlikleri
  double _leftColumnWidth = 200.0;
  double _workspaceWidth = 340.0;
  double _inspectorWidth = 340.0;

  bool _workspaceOpen = false;
  bool _inspectorOpen = false;
  bool _annotateOpen = false;
  InspectorTab _inspectorTab = InspectorTab.outlines;
  ReadingAxis _readingAxis = ReadingAxis.vertical;
  ToolbarSnapEdge _toolbarEdge = ToolbarSnapEdge.right;

  // Scrubber
  bool _scrubberVisible = false;
  bool _draggingScrubber = false;
  Timer? _scrubberTimer;

  // Genişleyen + balonu
  bool _addPopoverOpen = false;
  late final AnimationController _fabAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  // Dosyalar & Workspace
  final List<String> _folders = ['Inbox', 'My Files'];
  String _activeFolder = 'Inbox';
  final List<PdfTabItem> _docs = [];
  final List<PdfTabItem> _openTabs = [];
  int _activeTabIndex = 0;

  String? _selectedBubbleId;
  String? _connectingFromBubbleId;
  final TransformationController _workspaceTransform = TransformationController();
  final List<WorkspaceBubble> _bubbles = [];
  final List<WorkspaceLink> _bubbleLinks = [];

  @override
  void initState() {
    super.initState();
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
          excerptPreview: 'Sayfa 12 kesiti (gerçek PDF motoru bağlandığında görüntülenir)',
          position: const Offset(32, 36),
          color: const Color(0xFFFFF1A8),
        ),
      );
    }
  }

  @override
  void dispose() {
    _scrubberTimer?.cancel();
    _fabAnim.dispose();
    _workspaceTransform.dispose();
    super.dispose();
  }

  ThemeSpec get _spec => ThemeSpec(
        base: _baseTheme,
        glassEnabled: _glassEnabled,
        transparency: _glassTransparency,
      );

  bool get _isWide => MediaQuery.of(context).size.width >= 720;

  PdfTabItem? get _activeTab =>
      _openTabs.isEmpty ? null : _openTabs[_activeTabIndex.clamp(0, _openTabs.length - 1)];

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
    });
    _triggerScrubber();
  }

  /// Workspace baloncuğuna tıklandığında ilgili PDF sekmesini bulur ve o sayfaya gider.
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
      });
      if (!_isWide && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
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
      if (!_isWide && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      _triggerScrubber();
    }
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
          decoration: InputDecoration(suffixText: '/ ${tab.pageCount}'),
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
                      child: _immersiveMode ? const SizedBox.shrink() : _buildTopBar(spec),
                    ),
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
                      child: Container(color: Colors.black.withValues(alpha: 0.14)),
                    ),
                  ),

                if (_section != AppSection.reader && !_immersiveMode) ...[
                  Positioned(
                    right: 18,
                    bottom: _isWide ? 84 : 138,
                    child: IgnorePointer(
                      ignoring: !_addPopoverOpen,
                      child: ScaleTransition(
                        scale: CurvedAnimation(parent: _fabAnim, curve: Curves.easeOutBack),
                        alignment: Alignment.bottomRight,
                        child: FadeTransition(
                          opacity: _fabAnim,
                          child: _buildAddPopover(spec),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 18,
                    bottom: _isWide ? 18 : 74,
                    child: _buildRotatingPlusFab(spec),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMobileBottomNav(ThemeSpec spec) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: LiquidGlassSurface(
        spec: spec,
        radius: 22,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() => _section = target),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: active ? spec.accent : spec.textSecondary),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: active ? spec.accent : spec.textSecondary,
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
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
      child: LiquidGlassSurface(
        spec: spec,
        radius: 20,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: Row(
          children: [
            if (isReader) ...[
              TextButton.icon(
                onPressed: () => setState(() => _section = AppSection.home),
                icon: const Icon(Icons.chevron_left),
                label: Text(_isWide ? 'Home' : ''),
              ),
              if (_isWide)
                IconButton(
                  tooltip: 'Sekme Yönü',
                  icon: Icon(_verticalTabs ? Icons.view_day_outlined : Icons.view_sidebar_outlined),
                  onPressed: () => setState(() => _verticalTabs = !_verticalTabs),
                ),
            ] else ...[
              if (_isWide)
                IconButton(
                  icon: const Icon(Icons.menu_open),
                  onPressed: () => setState(() => _sidebarOpen = !_sidebarOpen),
                ),
              const Text('mpdf', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
              if (_isWide) ...[
                const SizedBox(width: 12),
                for (final e in const [
                  ('Home', AppSection.home),
                  ('Tools', AppSection.tools),
                  ('My Files', AppSection.myFiles),
                  ('Settings', AppSection.settings),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(e.$1),
                      selected: _section == e.$2,
                      onSelected: (_) => setState(() => _section = e.$2),
                    ),
                  ),
              ],
            ],
            const Spacer(),
            if (isReader) ...[
              IconButton(
                tooltip: 'Sayfa Yönü',
                icon: Icon(_readingAxis == ReadingAxis.vertical ? Icons.swap_horiz : Icons.swap_vert),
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
                icon: Icon(Icons.edit_note, color: _annotateOpen ? spec.accent : null),
                onPressed: () => setState(() => _annotateOpen = !_annotateOpen),
              ),
              IconButton(
                tooltip: 'Index',
                icon: Icon(Icons.menu_book_outlined, color: _inspectorOpen ? spec.accent : null),
                onPressed: () {
                  final tab = _activeTab;
                  if (!_isWide && tab != null) {
                    _showMobileInspectorSheet(tab);
                  } else {
                    setState(() => _inspectorOpen = !_inspectorOpen);
                  }
                },
              ),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  final tab = _activeTab;
                  if (!_isWide && tab != null) {
                    _showMobileWorkspaceSheet(tab);
                  } else {
                    setState(() => _workspaceOpen = !_workspaceOpen);
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: _workspaceOpen ? spec.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _workspaceOpen ? spec.accent : spec.borderColor),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.dashboard_customize_outlined,
                        size: 16,
                        color: _workspaceOpen ? Colors.white : spec.textPrimary,
                      ),
                      if (_isWide) ...[
                        const SizedBox(width: 6),
                        Text(
                          'Workspace',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: _workspaceOpen ? Colors.white : spec.textPrimary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ] else ...[
              IconButton(
                icon: Icon(_fileViewMode == FileViewMode.grid ? Icons.view_list : Icons.grid_view),
                onPressed: () => setState(() {
                  _fileViewMode = _fileViewMode == FileViewMode.grid
                      ? FileViewMode.list
                      : FileViewMode.grid;
                }),
              ),
              if (_openTabs.isNotEmpty)
                FilledButton.tonal(
                  onPressed: () => setState(() => _section = AppSection.reader),
                  child: Text('Open (${_openTabs.length})'),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSidebar(ThemeSpec spec) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 0, 10),
      child: SizedBox(
        width: 214,
        child: LiquidGlassSurface(
          spec: spec,
          radius: 20,
          padding: const EdgeInsets.all(8),
          child: ListView(
            children: [
              ListTile(
                dense: true,
                leading: const Icon(Icons.home_outlined),
                title: const Text('Home'),
                onTap: () => setState(() => _section = AppSection.home),
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.build_outlined),
                title: const Text('Tools'),
                onTap: () => setState(() => _section = AppSection.tools),
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.folder_outlined),
                title: const Text('My Files'),
                onTap: () => setState(() => _section = AppSection.myFiles),
              ),
              const Divider(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Text('CLOUD', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: spec.textSecondary)),
              ),
              const ListTile(
                dense: true,
                leading: Icon(Icons.cloud_outlined, size: 18),
                title: Text('Google Drive'),
              ),
              const Divider(height: 18),
              ListTile(
                dense: true,
                leading: const Icon(Icons.settings_outlined),
                title: const Text('Settings'),
                onTap: () => setState(() => _section = AppSection.settings),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVerticalTabs(ThemeSpec spec) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 0, 10),
      child: LiquidGlassSurface(
        spec: spec,
        radius: 18,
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
                borderRadius: BorderRadius.circular(12),
              ),
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.picture_as_pdf, size: 18, color: Color(0xFFD93829)),
                title: Text(doc.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: InkWell(onTap: () => _closeTab(i), child: const Icon(Icons.close, size: 15)),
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
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 110),
      children: [
        const Text('Home', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        if (!_hintDismissed)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: LiquidGlassSurface(
              spec: spec,
              radius: 18,
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
              child: Row(
                children: [
                  Icon(Icons.auto_awesome, color: spec.accent),
                  const SizedBox(width: 10),
                  const Expanded(child: Text('PDF belgelerini aç, sekmelerle çalış ve Workspace\'e alıntı topla.')),
                  IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setState(() => _hintDismissed = true)),
                ],
              ),
            ),
          ),
        LiquidGlassSurface(
          spec: spec,
          radius: 20,
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Icon(Icons.picture_as_pdf_outlined, size: 34, color: spec.accent),
              const SizedBox(height: 8),
              FilledButton(onPressed: _pickFiles, child: const Text('Open Files')),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const Text('Recents', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        if (_docs.isEmpty)
          Text('Henüz dosya yok. Sağ alt + butonuyla PDF ekleyebilirsin.', style: TextStyle(color: spec.textSecondary))
        else
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final d in _docs)
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _openDoc(d),
                  child: SizedBox(
                    width: _isWide ? 148 : (MediaQuery.of(context).size.width - 48) / 2,
                    child: LiquidGlassSurface(
                      spec: spec,
                      radius: 16,
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        children: [
                          const Icon(Icons.picture_as_pdf, size: 30, color: Color(0xFFD93829)),
                          const SizedBox(height: 8),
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
        padding: const EdgeInsets.all(18),
        children: [
          const Text('Tools', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final t in const [
                ('Annotate', Icons.highlight),
                ('Fill & Sign', Icons.draw),
                ('Workspace', Icons.dashboard_customize_outlined),
              ])
                InkWell(
                  borderRadius: BorderRadius.circular(16),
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
                    width: 150,
                    child: LiquidGlassSurface(
                      spec: spec,
                      radius: 16,
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        children: [
                          Icon(t.$2, color: spec.accent),
                          const SizedBox(height: 8),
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
      padding: const EdgeInsets.all(18),
      children: [
        Row(
          children: [
            const Text('My Files', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            const Spacer(),
            FilledButton.icon(onPressed: _pickFiles, icon: const Icon(Icons.add), label: const Text('PDF Ekle')),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: [
            for (final f in _folders)
              ChoiceChip(label: Text(f), selected: _activeFolder == f, onSelected: (_) => setState(() => _activeFolder = f)),
          ],
        ),
        const SizedBox(height: 14),
        for (final d in list)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: LiquidGlassSurface(
              spec: spec,
              radius: 14,
              child: ListTile(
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
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 110),
      children: [
        const Text('Settings', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        LiquidGlassSurface(
          spec: spec,
          radius: 20,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Tema & Liquid Glass', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              SegmentedButton<BaseThemeMode>(
                segments: const [
                  ButtonSegment(value: BaseThemeMode.lightMat, label: Text('Light-Mat')),
                  ButtonSegment(value: BaseThemeMode.darkOled, label: Text('Dark-OLED')),
                  ButtonSegment(value: BaseThemeMode.sepia, label: Text('Sepia')),
                ],
                selected: {_baseTheme},
                onSelectionChanged: (s) => setState(() => _baseTheme = s.first),
              ),
              const Divider(height: 22),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Liquid Glass Efekti'),
                value: _glassEnabled,
                onChanged: (v) => setState(() => _glassEnabled = v),
              ),
              if (_glassEnabled) ...[
                Row(
                  children: [
                    const Text('Şeffaflık Seviyesi'),
                    const Spacer(),
                    Text('${_glassTransparency.round()} / 100', style: TextStyle(color: spec.accent, fontWeight: FontWeight.w700)),
                  ],
                ),
                Slider(
                  value: _glassTransparency,
                  min: 0,
                  max: 100,
                  divisions: 100,
                  onChanged: (v) => setState(() => _glassTransparency = v),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        LiquidGlassSurface(
          spec: spec,
          radius: 20,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('mpdf v$kAppVersion (Build $kAppBuild)', style: TextStyle(fontWeight: FontWeight.w800, color: spec.accent)),
              const SizedBox(height: 6),
              for (final c in kChangelog)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('• $c', style: TextStyle(fontSize: 12, color: spec.textSecondary)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReader(ThemeSpec spec) {
    final tab = _activeTab;
    if (tab == null) {
      return Center(
        child: FilledButton.icon(onPressed: _pickFiles, icon: const Icon(Icons.folder_open), label: const Text('PDF Seç')),
      );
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
                  onDragDelta: (dx) => setState(
                    () => _workspaceWidth = (_workspaceWidth - dx).clamp(240.0, 660.0).toDouble(),
                  ),
                ),
                SizedBox(width: _workspaceWidth, child: _buildWorkspacePanel(tab, spec)),
              ],
              if (_isWide && _inspectorOpen) ...[
                _ColumnResizeHandle(
                  spec: spec,
                  onDragDelta: (dx) => setState(
                    () => _inspectorWidth = (_inspectorWidth - dx).clamp(280.0, 560.0).toDouble(),
                  ),
                ),
                SizedBox(width: _inspectorWidth, child: _buildInspectorPanel(tab, spec)),
              ],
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
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: _openTabs.length,
        itemBuilder: (ctx, i) {
          final active = i == _activeTabIndex;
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
                    child: Text(_openTabs[i].title, style: TextStyle(fontSize: 12.5, fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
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
    );
  }

  Widget _buildPdfViewport(PdfTabItem tab, ThemeSpec spec) {
    final progress = (tab.currentPage - 1) / math.max(1, tab.pageCount - 1);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _immersiveMode = !_immersiveMode),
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
          Padding(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 740, minHeight: 380),
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: spec.pageBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: spec.borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tab.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    const Divider(height: 20),
                    Text('Sayfa ${tab.currentPage} / ${tab.pageCount}', style: TextStyle(fontWeight: FontWeight.w700, color: spec.accent)),
                    const SizedBox(height: 10),
                    Text(
                      'Tek dokunuş odak modunu açıp kapatır. Alıntı eklediğinde Workspace\'e ekran kesiti kartı olarak düşer ve karta tıklayınca bu sayfaya geri döner.',
                      style: TextStyle(color: spec.textSecondary),
                    ),
                    const Spacer(),
                    FilledButton.tonalIcon(
                      onPressed: () {
                        final b = WorkspaceBubble(
                          id: 'ex-${DateTime.now().microsecondsSinceEpoch}',
                          docId: tab.id,
                          docTitle: tab.title,
                          page: tab.currentPage,
                          text: '${tab.title} • p.${tab.currentPage} alıntısı',
                          excerptPreview: 'Sayfa ${tab.currentPage} kesiti • tıkla ve dön',
                          position: Offset(28.0 + (_bubbles.length * 20) % 140, 36.0 + (_bubbles.length * 22) % 140),
                          color: const Color(0xFFD8ECFF),
                        );
                        setState(() {
                          _bubbles.add(b);
                          _selectedBubbleId = b.id;
                          if (_isWide) _workspaceOpen = true;
                        });
                        if (!_isWide) _showMobileWorkspaceSheet(tab);
                      },
                      icon: const Icon(Icons.post_add, size: 18),
                      label: const Text('Send to Workspace'),
                    ),
                  ],
                ),
              ),
            ),
          ),

          if (_annotateOpen && !_immersiveMode)
            Positioned(
              right: _toolbarEdge == ToolbarSnapEdge.left ? null : 12,
              left: _toolbarEdge == ToolbarSnapEdge.left ? 12 : null,
              top: _toolbarEdge == ToolbarSnapEdge.top ? 12 : 40,
              child: LiquidGlassSurface(
                spec: spec,
                radius: 24,
                padding: const EdgeInsets.all(6),
                child: Flex(
                  direction: _toolbarEdge == ToolbarSnapEdge.top ? Axis.horizontal : Axis.vertical,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.highlight, size: 20)),
                    const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.format_underlined, size: 20)),
                    const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.text_fields, size: 20)),
                    const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.gesture, size: 20)),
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
                      child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.drag_handle, size: 20)),
                    ),
                  ],
                ),
              ),
            ),

          if (_readingAxis == ReadingAxis.vertical)
            Positioned(
              right: 8,
              top: 28,
              bottom: 72,
              child: IgnorePointer(
                ignoring: !_scrubberVisible,
                child: AnimatedOpacity(
                  opacity: _scrubberVisible ? 1 : 0,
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
                  opacity: _scrubberVisible ? 1 : 0,
                  duration: const Duration(milliseconds: 220),
                  child: _buildScrubberTrack(tab, progress, vertical: false, spec: spec),
                ),
              ),
            ),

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
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Text('← Back to p. ${tab.history.last}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
            ),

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

  Widget _buildScrubberTrack(PdfTabItem tab, double progress, {required bool vertical, required ThemeSpec spec}) {
    return LayoutBuilder(
      builder: (ctx, c) => GestureDetector(
        onVerticalDragStart: vertical ? (_) => _draggingScrubber = true : null,
        onHorizontalDragStart: !vertical ? (_) => _draggingScrubber = true : null,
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
        onVerticalDragEnd: vertical ? (_) => _draggingScrubber = false : null,
        onHorizontalDragEnd: !vertical ? (_) => _draggingScrubber = false : null,
        child: SizedBox(
          width: vertical ? 24 : null,
          height: vertical ? null : 24,
          child: Stack(
            alignment: vertical ? Alignment.center : Alignment.centerLeft,
            children: [
              Container(width: vertical ? 4 : null, height: vertical ? null : 4, color: Colors.black26),
              Positioned(
                top: vertical ? ((c.maxHeight - 24) * progress).clamp(0.0, c.maxHeight) : null,
                left: vertical ? null : ((c.maxWidth - 24) * progress).clamp(0.0, c.maxWidth),
                child: Container(
                  width: vertical ? 18 : 24,
                  height: vertical ? 24 : 18,
                  decoration: BoxDecoration(color: spec.accent, borderRadius: BorderRadius.circular(9)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWorkspacePanel(PdfTabItem tab, ThemeSpec spec, {bool isSheet = false}) {
    return Padding(
      padding: EdgeInsets.fromLTRB(isSheet ? 10 : 0, 6, isSheet ? 10 : 6, 10),
      child: LiquidGlassSurface(
        spec: spec,
        radius: 22,
        child: Column(
          children: [
            Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: spec.borderColor))),
              child: Row(
                children: [
                  Icon(Icons.dashboard_customize, size: 17, color: spec.accent),
                  const SizedBox(width: 8),
                  const Text('Workspace', style: TextStyle(fontWeight: FontWeight.w700)),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Reset View',
                    icon: const Icon(Icons.center_focus_strong, size: 18),
                    onPressed: () => _workspaceTransform.value = Matrix4.identity(),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      if (isSheet) {
                        Navigator.of(context).pop();
                      } else {
                        setState(() => _workspaceOpen = false);
                      }
                    },
                  ),
                ],
              ),
            ),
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
                              width: 236,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: b.color.withValues(alpha: 0.94),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: _selectedBubbleId == b.id ? spec.accent : Colors.black12,
                                  width: _selectedBubbleId == b.id ? 2 : 1,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${b.docTitle} • p.${b.page}',
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.black87),
                                        ),
                                      ),
                                      const Icon(Icons.open_in_new, size: 14, color: Colors.black87),
                                      const SizedBox(width: 6),
                                      InkWell(
                                        onTap: () => setState(() {
                                          _bubbles.removeWhere((x) => x.id == b.id);
                                          _bubbleLinks.removeWhere((l) => l.fromId == b.id || l.toId == b.id);
                                        }),
                                        child: const Icon(Icons.delete_outline, size: 14, color: Colors.red),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  // Mini ekran alıntısı / kesit kutusu
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(8),
                                    margin: const EdgeInsets.only(bottom: 6),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.72),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: Colors.black12),
                                    ),
                                    child: Text(
                                      b.excerptPreview,
                                      style: const TextStyle(fontSize: 10.5, fontStyle: FontStyle.italic, color: Colors.black54),
                                    ),
                                  ),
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

  Widget _buildInspectorPanel(PdfTabItem tab, ThemeSpec spec, {bool isSheet = false}) {
    return Padding(
      padding: EdgeInsets.fromLTRB(isSheet ? 10 : 0, 6, 10, 10),
      child: LiquidGlassSurface(
        spec: spec,
        radius: 22,
        child: Column(
          children: [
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
                    icon: const Icon(Icons.close, size: 19),
                    onPressed: () {
                      if (isSheet) {
                        Navigator.of(context).pop();
                      } else {
                        setState(() => _inspectorOpen = false);
                      }
                    },
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: spec.borderColor),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(10),
                children: switch (_inspectorTab) {
                  InspectorTab.outlines => [
                      for (final p in const [1, 12, 48])
                        ListTile(dense: true, title: Text('Bölüm • Sayfa $p'), onTap: () => _jumpToPage(p)),
                    ],
                  InspectorTab.bookmarks => [
                      for (final p in tab.bookmarks)
                        ListTile(dense: true, leading: const Icon(Icons.bookmark), title: Text('Page $p'), onTap: () => _jumpToPage(p)),
                    ],
                  InspectorTab.annotations => [
                      ListTile(dense: true, leading: const Icon(Icons.highlight), title: Text('Not • Sayfa ${tab.currentPage}')),
                    ],
                },
              ),
            ),
          ],
        ),
      ),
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
          color: spec.accent,
          boxShadow: [BoxShadow(color: spec.accent.withValues(alpha: 0.45), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: RotationTransition(
          turns: Tween<double>(begin: 0.0, end: 0.125).animate(_fabAnim),
          child: const Icon(Icons.add, color: Colors.white, size: 28),
        ),
      ),
    );
  }

  Widget _buildAddPopover(ThemeSpec spec) {
    return SizedBox(
      width: 268,
      child: LiquidGlassSurface(
        spec: spec,
        radius: 24,
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              dense: true,
              leading: Icon(Icons.folder_open, color: spec.accent),
              title: const Text('Files (PDF Seç)'),
              onTap: _pickFiles,
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.cloud_outlined, color: Color(0xFF10B981)),
              title: const Text('Google Drive'),
              onTap: () => _toggleAddPopover(false),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.cloud_queue, color: Color(0xFF2563EB)),
              title: const Text('Dropbox'),
              onTap: () => _toggleAddPopover(false),
            ),
          ],
        ),
      ),
    );
  }
}
