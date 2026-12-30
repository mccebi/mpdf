import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

void main() {
  runApp(const MpdfApp());
}

enum AppSection { home, tools, myFiles, settings, reader }

enum BaseThemeMode { lightMat, darkOled, sepia }

enum InspectorTab { outlines, bookmarks, annotations }

enum ReadingAxis { vertical, horizontal }

enum ToolbarSnapEdge { right, left, top }

enum FileViewMode { grid, list }

enum HomeBlockId { openFile, recents, favorites, tools }

class LiquidGlassSurface extends StatelessWidget {
  const LiquidGlassSurface({
    super.key,
    required this.child,
    required this.enabled,
    required this.tint,
    required this.borderColor,
    required this.isDark,
    this.radius = 16,
    this.sigma = 18,
    this.padding,
  });

  final Widget child;
  final bool enabled;
  final Color tint;
  final Color borderColor;
  final bool isDark;
  final double radius;
  final double sigma;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final fillColor = enabled
        ? tint.withValues(alpha: isDark ? 0.56 : 0.68)
        : tint;

    final inner = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: enabled
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: isDark ? 0.14 : 0.42),
                  fillColor,
                  Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
                ],
              )
            : null,
        color: enabled ? null : fillColor,
        border: Border.all(
          color: enabled
              ? Colors.white.withValues(alpha: isDark ? 0.22 : 0.65)
              : borderColor,
          width: enabled ? 1.1 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: enabled ? 0.14 : 0.06),
            blurRadius: enabled ? 24 : 10,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );

    if (!enabled) return inner;

    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: inner,
        ),
      ),
    );
  }
}

class ThemeSpec {
  const ThemeSpec({required this.base, required this.glass});

  final BaseThemeMode base;
  final bool glass;

  bool get isDark => base == BaseThemeMode.darkOled;

  Color get canvasBg => switch (base) {
        BaseThemeMode.lightMat => const Color(0xFFE9EEF5),
        BaseThemeMode.darkOled => const Color(0xFF000000),
        BaseThemeMode.sepia => const Color(0xFFE8DEC9),
      };

  Color get pageBg => switch (base) {
        BaseThemeMode.lightMat => const Color(0xFFFFFFFF),
        BaseThemeMode.darkOled => const Color(0xFF101318),
        BaseThemeMode.sepia => const Color(0xFFFAF3E4),
      };

  Color get chromeBg => switch (base) {
        BaseThemeMode.lightMat => const Color(0xFFF7F9FC),
        BaseThemeMode.darkOled => const Color(0xFF0A0D12),
        BaseThemeMode.sepia => const Color(0xFFF2E8D5),
      };

  Color get borderColor => switch (base) {
        BaseThemeMode.lightMat => const Color(0xFFDCE2EC),
        BaseThemeMode.darkOled => const Color(0xFF232833),
        BaseThemeMode.sepia => const Color(0xFFD6C9B0),
      };

  Color get textSecondary =>
      isDark ? const Color(0xFF9AA4B4) : const Color(0xFF5C6575);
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
  final int pageCount;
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

class AnnotationNote {
  AnnotationNote({
    required this.id,
    required this.page,
    required this.tool,
    required this.summary,
  });

  final String id;
  final int page;
  final String tool;
  final String summary;
}

class MpdfApp extends StatelessWidget {
  const MpdfApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'mpdf',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: const Color(0xFF1D6FEB)),
      home: const MpdfShell(),
    );
  }
}

class MpdfShell extends StatefulWidget {
  const MpdfShell({super.key});

  @override
  State<MpdfShell> createState() => _MpdfShellState();
}

class _MpdfShellState extends State<MpdfShell> {
  AppSection _section = AppSection.home;
  BaseThemeMode _baseTheme = BaseThemeMode.lightMat;
  bool _glassEnabled = true;
  FileViewMode _fileViewMode = FileViewMode.grid;

  List<HomeBlockId> _homeOrder = [
    HomeBlockId.openFile,
    HomeBlockId.tools,
    HomeBlockId.recents,
    HomeBlockId.favorites,
  ];

  bool _hintDismissed = false;
  bool _sidebarOpen = false;
  bool _verticalTabs = false;
  bool _immersiveMode = false;

  bool _workspaceOpen = false;
  double _workspaceWidth = 340;
  String? _selectedBubbleId;
  final TransformationController _workspaceTransform = TransformationController();

  bool _annotateOpen = false;
  String _activeAnnotateTool = 'Highlight';
  ToolbarSnapEdge _toolbarEdge = ToolbarSnapEdge.right;

  bool _inspectorOpen = false;
  InspectorTab _inspectorTab = InspectorTab.outlines;

  ReadingAxis _readingAxis = ReadingAxis.vertical;
  bool _scrubberVisible = false;
  bool _draggingScrubber = false;
  Timer? _scrubberTimer;
  bool _addMenuExpanded = false;

  final List<String> _folders = ['Root', 'FCOM / Manuals', 'LVO Notes'];
  String _activeFolder = 'Root';

  final List<PdfTabItem> _docs = [
    PdfTabItem(
      id: 'd1',
      title: 'LVO',
      folder: 'LVO Notes',
      path: 'local://LVO.pdf',
      pageCount: 26,
      sizeLabel: '3.4 MB',
      createdAt: '2026-12-19',
      currentPage: 5,
      bookmarks: [5],
      favorite: true,
    ),
    PdfTabItem(
      id: 'd2',
      title: 'FCOM 210824',
      folder: 'FCOM / Manuals',
      path: 'local://FCOM_210824.pdf',
      pageCount: 5490,
      sizeLabel: '48.2 MB',
      createdAt: '2026-11-18',
      currentPage: 881,
      bookmarks: [120, 881],
    ),
  ];

  final List<PdfTabItem> _openTabs = [];
  int _activeTabIndex = 0;

  final List<WorkspaceBubble> _bubbles = [
    WorkspaceBubble(
      id: 'b1',
      docTitle: 'LVO',
      page: 5,
      text: 'CAT II DH 100-199 ft; verify RVR minimums.',
      linkTarget: 'p.5',
      position: const Offset(36, 42),
      color: const Color(0xFFFFF1A8),
    ),
  ];

  final List<AnnotationNote> _annotations = [
    AnnotationNote(id: 'a1', page: 5, tool: 'Highlight', summary: 'CAT II RVR table'),
  ];

  @override
  void initState() {
    super.initState();
    _openTabs.addAll(_docs);
  }

  @override
  void dispose() {
    _scrubberTimer?.cancel();
    _workspaceTransform.dispose();
    super.dispose();
  }

  ThemeSpec get _theme => ThemeSpec(base: _baseTheme, glass: _glassEnabled);

  PdfTabItem? get _activeTab =>
      _openTabs.isEmpty ? null : _openTabs[_activeTabIndex.clamp(0, _openTabs.length - 1)];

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

  void _goBack() {
    final tab = _activeTab;
    if (tab == null || tab.history.isEmpty) return;
    final copy = [...tab.history];
    final prev = copy.removeLast();
    setState(() {
      tab.history = copy;
      tab.currentPage = prev;
    });
  }

  Future<void> _openSelectFileSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => LiquidGlassSurface(
        enabled: _glassEnabled,
        tint: _theme.chromeBg,
        borderColor: _theme.borderColor,
        isDark: _theme.isDark,
        radius: 24,
        padding: const EdgeInsets.all(16),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Select File', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              ListTile(
                leading: const Icon(Icons.folder_open),
                title: const Text('Files (Cihazdan PDF Seç)'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickFiles();
                },
              ),
              ListTile(
                leading: const Icon(Icons.folder_copy_outlined),
                title: const Text('My Files'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _section = AppSection.myFiles);
                },
              ),
              for (final doc in _docs.take(3))
                ListTile(
                  leading: const Icon(Icons.picture_as_pdf, color: Color(0xFFD93829)),
                  title: Text(doc.title),
                  subtitle: Text('${doc.pageCount} pages'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openDocInReader(doc);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickFiles() async {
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
            pageCount: 140,
            sizeLabel: '${((f.size) / (1024 * 1024)).clamp(0.1, 999).toStringAsFixed(1)} MB',
            createdAt: '2026-12-30',
          );
          _docs.insert(0, item);
          _openTabs.add(item);
        }
        _activeTabIndex = _openTabs.length - 1;
        _section = AppSection.reader;
        _sidebarOpen = false;
        _addMenuExpanded = false;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Dosya seçici açılamadı.')),
      );
    }
  }

  void _openDocInReader(PdfTabItem doc) {
    final existing = _openTabs.indexWhere((t) => t.id == doc.id);
    setState(() {
      if (existing >= 0) {
        _activeTabIndex = existing;
      } else {
        _openTabs.add(doc);
        _activeTabIndex = _openTabs.length - 1;
      }
      _section = AppSection.reader;
      _sidebarOpen = false;
      _immersiveMode = false;
    });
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

  Future<void> _openCustomizeHomeSheet() async {
    final draft = List<HomeBlockId>.from(_homeOrder);
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Customize Home'),
          content: SizedBox(
            width: 340,
            height: 280,
            child: ReorderableListView(
              children: [
                for (final id in draft)
                  ListTile(
                    key: ValueKey(id),
                    leading: const Icon(Icons.drag_indicator),
                    title: Text(_homeBlockTitle(id)),
                  ),
              ],
              onReorder: (oldIndex, newIndex) {
                setLocal(() {
                  if (newIndex > oldIndex) newIndex -= 1;
                  final item = draft.removeAt(oldIndex);
                  draft.insert(newIndex, item);
                });
              },
            ),
          ),
          actions: [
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
      ),
    );
  }

  String _homeBlockTitle(HomeBlockId id) => switch (id) {
        HomeBlockId.openFile => 'Open File',
        HomeBlockId.tools => 'Tools',
        HomeBlockId.recents => 'Recents',
        HomeBlockId.favorites => 'Favorites',
      };

  Future<void> _showGoToPageDialog() async {
    final tab = _activeTab;
    if (tab == null) return;
    final ctrl = TextEditingController(text: '${tab.currentPage}');
    final page = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sayfaya Git'),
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

  Future<void> _showCreateFolderDialog() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Yeni Klasör'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Klasör adı'),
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
      setState(() => _folders.add(name));
    }
  }

  Future<void> _editBubbleDialog(WorkspaceBubble bubble) async {
    final textCtrl = TextEditingController(text: bubble.text);
    final linkCtrl = TextEditingController(text: bubble.linkTarget);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Baloncuğu Düzenle'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: textCtrl, decoration: const InputDecoration(labelText: 'Not / Alıntı')),
            const SizedBox(height: 8),
            TextField(controller: linkCtrl, decoration: const InputDecoration(labelText: 'Köprü (ör. p.5)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kaydet')),
        ],
      ),
    );
    if (saved == true) {
      setState(() {
        bubble.text = textCtrl.text.trim().isEmpty ? bubble.text : textCtrl.text.trim();
        bubble.linkTarget = linkCtrl.text.trim().isEmpty ? bubble.linkTarget : linkCtrl.text.trim();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final spec = _theme;
    return Theme(
      data: ThemeData(
        useMaterial3: true,
        brightness: spec.isDark ? Brightness.dark : Brightness.light,
        colorSchemeSeed: const Color(0xFF1D6FEB),
      ),
      child: Scaffold(
        backgroundColor: spec.canvasBg,
        body: SafeArea(
          child: Column(
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: _immersiveMode ? const SizedBox.shrink() : _buildTopBar(spec),
              ),
              Expanded(
                child: Row(
                  children: [
                    if (_section != AppSection.reader && _sidebarOpen && !_immersiveMode)
                      _buildSidebar(spec),
                    if (_section == AppSection.reader && _verticalTabs && !_immersiveMode)
                      _buildVerticalTabs(spec),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: KeyedSubtree(
                          key: ValueKey(_section),
                          child: _buildBody(spec),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        floatingActionButton: (_section == AppSection.reader || _immersiveMode)
            ? null
            : _buildExpandingFab(spec),
      ),
    );
  }

  Widget _buildTopBar(ThemeSpec spec) {
    final isReader = _section == AppSection.reader;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
      child: LiquidGlassSurface(
        enabled: spec.glass,
        tint: spec.chromeBg,
        borderColor: spec.borderColor,
        isDark: spec.isDark,
        radius: 18,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            if (isReader)
              TextButton.icon(
                onPressed: () => setState(() => _section = AppSection.home),
                icon: const Icon(Icons.chevron_left),
                label: const Text('Home'),
              )
            else ...[
              IconButton(
                icon: const Icon(Icons.menu),
                onPressed: () => setState(() => _sidebarOpen = !_sidebarOpen),
              ),
              const Text('mpdf', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
              const SizedBox(width: 10),
              _navChip('Home', AppSection.home),
              _navChip('Tools', AppSection.tools),
              _navChip('My Files', AppSection.myFiles),
              _navChip('Settings', AppSection.settings),
            ],
            const Spacer(),
            if (isReader) ...[
              IconButton(
                tooltip: 'Sekme Yönü',
                icon: Icon(_verticalTabs ? Icons.view_day_outlined : Icons.view_sidebar_outlined),
                onPressed: () => setState(() => _verticalTabs = !_verticalTabs),
              ),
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
              _ToggleIcon(
                active: _annotateOpen,
                icon: Icons.edit_note,
                tooltip: 'Annotate',
                onTap: () => setState(() => _annotateOpen = !_annotateOpen),
              ),
              const SizedBox(width: 4),
              _ToggleIcon(
                active: _inspectorOpen,
                icon: Icons.menu_book_outlined,
                tooltip: 'Index',
                onTap: () => setState(() => _inspectorOpen = !_inspectorOpen),
              ),
              const SizedBox(width: 4),
              _WorkspaceButton(
                active: _workspaceOpen,
                onTap: () => setState(() => _workspaceOpen = !_workspaceOpen),
              ),
            ] else ...[
              if (_section == AppSection.home)
                TextButton.icon(
                  onPressed: _openCustomizeHomeSheet,
                  icon: const Icon(Icons.tune, size: 17),
                  label: const Text('Customize'),
                ),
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

  Widget _navChip(String label, AppSection target) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: _section == target,
        onSelected: (_) => setState(() => _section = target),
      ),
    );
  }

  Widget _buildSidebar(ThemeSpec spec) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 0, 10),
      child: SizedBox(
        width: 210,
        child: LiquidGlassSurface(
          enabled: spec.glass,
          tint: spec.chromeBg,
          borderColor: spec.borderColor,
          isDark: spec.isDark,
          radius: 18,
          child: ListView(
            padding: const EdgeInsets.all(8),
            children: [
              for (final e in const [
                (AppSection.home, 'Home', Icons.home_outlined),
                (AppSection.tools, 'Tools', Icons.build_outlined),
                (AppSection.myFiles, 'My Files', Icons.folder_outlined),
                (AppSection.settings, 'Settings', Icons.settings_outlined),
              ])
                ListTile(
                  selected: _section == e.$1,
                  leading: Icon(e.$3),
                  title: Text(e.$2),
                  onTap: () => setState(() => _section = e.$1),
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
      child: SizedBox(
        width: 176,
        child: LiquidGlassSurface(
          enabled: spec.glass,
          tint: spec.chromeBg,
          borderColor: spec.borderColor,
          isDark: spec.isDark,
          radius: 16,
          child: ListView.builder(
            itemCount: _openTabs.length,
            itemBuilder: (ctx, i) => ListTile(
              dense: true,
              selected: i == _activeTabIndex,
              leading: const Icon(Icons.picture_as_pdf, size: 18, color: Color(0xFFD93829)),
              title: Text(_openTabs[i].title, overflow: TextOverflow.ellipsis),
              trailing: InkWell(
                onTap: () => _closeTab(i),
                child: const Icon(Icons.close, size: 15),
              ),
              onTap: () => setState(() => _activeTabIndex = i),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(ThemeSpec spec) => switch (_section) {
        AppSection.home => _buildHome(spec),
        AppSection.tools => _buildTools(spec),
        AppSection.myFiles => _buildMyFiles(spec),
        AppSection.settings => _buildSettings(spec),
        AppSection.reader => _buildReaderStack(spec),
      };

  Widget _buildHome(ThemeSpec spec) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Home', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        if (!_hintDismissed)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: LiquidGlassSurface(
              enabled: spec.glass,
              tint: spec.pageBg,
              borderColor: spec.borderColor,
              isDark: spec.isDark,
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Icon(Icons.auto_awesome, color: Color(0xFF1D6FEB)),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Cihazınızdaki PDF belgelerini açın, sekmeler arasında gezin ve Workspace tuvaline alıntı toplayın.',
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => _hintDismissed = true),
                  ),
                ],
              ),
            ),
          ),
        for (final block in _homeOrder) ...[
          _buildHomeBlock(block, spec),
          const SizedBox(height: 18),
        ],
      ],
    );
  }

  Widget _buildHomeBlock(HomeBlockId block, ThemeSpec spec) {
    switch (block) {
      case HomeBlockId.openFile:
        return LiquidGlassSurface(
          enabled: spec.glass,
          tint: spec.pageBg,
          borderColor: spec.borderColor,
          isDark: spec.isDark,
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              const Icon(Icons.picture_as_pdf_outlined, size: 34, color: Color(0xFF1D6FEB)),
              const SizedBox(width: 14),
              const Expanded(child: Text('Get started with your document')),
              FilledButton(onPressed: _openSelectFileSheet, child: const Text('Open Files')),
            ],
          ),
        );
      case HomeBlockId.tools:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Tools', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            _buildToolsWrap(spec),
          ],
        );
      case HomeBlockId.recents:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Recents', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            _buildDocsCollection(_docs, spec),
          ],
        );
      case HomeBlockId.favorites:
        final favs = _docs.where((d) => d.favorite).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Favorites', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            if (favs.isEmpty)
              Text('No favorite files', style: TextStyle(color: spec.textSecondary))
            else
              _buildDocsCollection(favs, spec),
          ],
        );
    }
  }

  Widget _buildDocsCollection(List<PdfTabItem> items, ThemeSpec spec) {
    if (_fileViewMode == FileViewMode.list) {
      return Column(
        children: [
          for (final doc in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: LiquidGlassSurface(
                enabled: spec.glass,
                tint: spec.pageBg,
                borderColor: spec.borderColor,
                isDark: spec.isDark,
                radius: 14,
                child: ListTile(
                  leading: const Icon(Icons.picture_as_pdf, color: Color(0xFFD93829)),
                  title: Text(doc.title),
                  subtitle: Text('${doc.pageCount} pages • ${doc.sizeLabel}'),
                  onTap: () => _openDocInReader(doc),
                ),
              ),
            ),
        ],
      );
    }
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final doc in items)
          InkWell(
            onTap: () => _openDocInReader(doc),
            child: SizedBox(
              width: 146,
              child: LiquidGlassSurface(
                enabled: spec.glass,
                tint: spec.pageBg,
                borderColor: spec.borderColor,
                isDark: spec.isDark,
                radius: 14,
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    const Icon(Icons.picture_as_pdf, size: 32, color: Color(0xFFD93829)),
                    const SizedBox(height: 8),
                    Text(doc.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTools(ThemeSpec spec) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Tools', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          _buildToolsWrap(spec),
        ],
      );

  Widget _buildToolsWrap(ThemeSpec spec) {
    const tools = [
      ('Annotate', Icons.edit_note),
      ('Convert to PDF', Icons.transform),
      ('Fill & Sign', Icons.draw),
      ('Edit PDF', Icons.text_fields),
      ('Workspace', Icons.dashboard_customize_outlined),
    ];
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final t in tools)
          InkWell(
            onTap: () {
              if (_docs.isEmpty) return;
              _openDocInReader(_docs.first);
              setState(() {
                _annotateOpen = t.$1 == 'Annotate';
                if (t.$1 == 'Workspace') _workspaceOpen = true;
              });
            },
            child: SizedBox(
              width: 158,
              child: LiquidGlassSurface(
                enabled: spec.glass,
                tint: spec.pageBg,
                borderColor: spec.borderColor,
                isDark: spec.isDark,
                radius: 16,
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Icon(t.$2, color: const Color(0xFF1D6FEB)),
                    const SizedBox(height: 8),
                    Text(t.$1, style: const TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildMyFiles(ThemeSpec spec) {
    final filtered =
        _docs.where((d) => _activeFolder == 'Root' || d.folder == _activeFolder).toList();
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            const Text('My Files', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
            const Spacer(),
            OutlinedButton.icon(
              onPressed: _showCreateFolderDialog,
              icon: const Icon(Icons.create_new_folder_outlined),
              label: const Text('Klasör'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _openSelectFileSheet,
              icon: const Icon(Icons.upload_file),
              label: const Text('PDF Ekle'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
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
        for (final doc in filtered)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: LiquidGlassSurface(
              enabled: spec.glass,
              tint: spec.pageBg,
              borderColor: spec.borderColor,
              isDark: spec.isDark,
              radius: 14,
              child: ListTile(
                leading: const Icon(Icons.picture_as_pdf, color: Color(0xFFD93829)),
                title: Text(doc.title),
                subtitle: Text('${doc.folder} • ${doc.pageCount} pages • ${doc.sizeLabel}'),
                onTap: () => _openDocInReader(doc),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSettings(ThemeSpec spec) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Settings', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 16),
        LiquidGlassSurface(
          enabled: spec.glass,
          tint: spec.pageBg,
          borderColor: spec.borderColor,
          isDark: spec.isDark,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Temel Tema', style: TextStyle(fontWeight: FontWeight.w700)),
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
              const Divider(height: 24),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Liquid Glass Efekti'),
                subtitle: const Text('Tüm temel temalarda buzlu cam ve kenar yansıması'),
                value: _glassEnabled,
                onChanged: (v) => setState(() => _glassEnabled = v),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReaderStack(ThemeSpec spec) {
    final tab = _activeTab;
    if (tab == null) {
      return Center(
        child: FilledButton.icon(
          onPressed: _openSelectFileSheet,
          icon: const Icon(Icons.folder_open),
          label: const Text('Open Files'),
        ),
      );
    }

    return Column(
      children: [
        if (!_verticalTabs && !_immersiveMode) _buildHorizontalTabs(spec),
        Expanded(
          child: Stack(
            children: [
              Row(
                children: [
                  Expanded(child: _buildPdfReader(tab, spec)),
                  if (_workspaceOpen) ...[
                    GestureDetector(
                      onHorizontalDragUpdate: (d) => setState(
                        () => _workspaceWidth = (_workspaceWidth - d.delta.dx).clamp(220, 620),
                      ),
                      child: Container(width: 6, color: spec.borderColor),
                    ),
                    SizedBox(width: _workspaceWidth, child: _buildWorkspace(tab, spec)),
                  ],
                ],
              ),
              if (_inspectorOpen)
                Positioned(
                  right: 10,
                  top: 10,
                  bottom: 10,
                  width: 300,
                  child: _buildInspectorOverlay(tab, spec),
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
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: _openTabs.length,
        itemBuilder: (ctx, i) {
          final active = i == _activeTabIndex;
          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: LiquidGlassSurface(
              enabled: spec.glass && active,
              tint: active ? spec.pageBg : spec.chromeBg,
              borderColor: spec.borderColor,
              isDark: spec.isDark,
              radius: 12,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    onTap: () => setState(() => _activeTabIndex = i),
                    child: Text(_openTabs[i].title, style: const TextStyle(fontSize: 13)),
                  ),
                  const SizedBox(width: 6),
                  InkWell(onTap: () => _closeTab(i), child: const Icon(Icons.close, size: 15)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPdfReader(PdfTabItem tab, ThemeSpec spec) {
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
          Container(
            color: spec.canvasBg,
            padding: const EdgeInsets.all(20),
            child: Center(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 780),
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: spec.pageBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: spec.borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tab.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    const Divider(height: 24),
                    Text('Sayfa ${tab.currentPage} / ${tab.pageCount}'),
                    const SizedBox(height: 12),
                    Text(
                      'Tek dokunuş odak modunu açar; araç: $_activeAnnotateTool.',
                      style: TextStyle(color: spec.textSecondary),
                    ),
                    const Spacer(),
                    FilledButton.tonalIcon(
                      onPressed: () {
                        final b = WorkspaceBubble(
                          id: '${DateTime.now().microsecondsSinceEpoch}',
                          docTitle: tab.title,
                          page: tab.currentPage,
                          text: '${tab.title} • p.${tab.currentPage}',
                          linkTarget: 'p.${tab.currentPage}',
                          position: Offset(28 + (_bubbles.length * 16) % 120, 36),
                          color: const Color(0xFFDFF2FF),
                        );
                        setState(() {
                          _workspaceOpen = true;
                          _bubbles.add(b);
                          _selectedBubbleId = b.id;
                        });
                      },
                      icon: const Icon(Icons.post_add),
                      label: const Text('Workspace\'e Alıntı'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_annotateOpen) _buildSnappableAnnotateBar(spec),
          AnimatedOpacity(
            opacity: _scrubberVisible ? 1 : 0,
            duration: const Duration(milliseconds: 220),
            child: IgnorePointer(
              ignoring: !_scrubberVisible,
              child: _readingAxis == ReadingAxis.vertical
                  ? Positioned(right: 6, top: 32, bottom: 72, child: _buildScrubber(tab, progress, true))
                  : Positioned(left: 32, right: 140, bottom: 18, child: _buildScrubber(tab, progress, false)),
            ),
          ),
          if (tab.history.isNotEmpty && !_immersiveMode)
            Positioned(
              left: 16,
              bottom: 16,
              child: ElevatedButton.icon(
                onPressed: _goBack,
                icon: const Icon(Icons.arrow_back, size: 16),
                label: Text('Back to p. ${tab.history.last}'),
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
                    color: const Color(0xFF20242C).withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Text(
                    '${tab.currentPage} of ${tab.pageCount}',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSnappableAnnotateBar(ThemeSpec spec) {
    const tools = [
      ('Highlight', Icons.highlight),
      ('Underline', Icons.format_underlined),
      ('Text', Icons.text_fields),
      ('Pen', Icons.gesture),
      ('Eraser', Icons.auto_fix_normal),
    ];
    final isTop = _toolbarEdge == ToolbarSnapEdge.top;
    final bar = LiquidGlassSurface(
      enabled: spec.glass,
      tint: spec.chromeBg,
      borderColor: spec.borderColor,
      isDark: spec.isDark,
      radius: 24,
      padding: const EdgeInsets.all(6),
      child: Flex(
        direction: isTop ? Axis.horizontal : Axis.vertical,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final t in tools)
            IconButton(
              tooltip: t.$1,
              icon: Icon(t.$2, color: _activeAnnotateTool == t.$1 ? const Color(0xFF1D6FEB) : null),
              onPressed: () {
                setState(() {
                  _activeAnnotateTool = t.$1;
                  _annotations.insert(
                    0,
                    AnnotationNote(
                      id: '${DateTime.now().microsecondsSinceEpoch}',
                      page: _activeTab?.currentPage ?? 1,
                      tool: t.$1,
                      summary: '${t.$1} işareti',
                    ),
                  );
                });
              },
            ),
          GestureDetector(
            onPanEnd: (d) {
              final vx = d.velocity.pixelsPerSecond.dx;
              final vy = d.velocity.pixelsPerSecond.dy;
              setState(() {
                if (vy.abs() > vx.abs() && vy < -150) {
                  _toolbarEdge = ToolbarSnapEdge.top;
                } else if (vx < 0) {
                  _toolbarEdge = ToolbarSnapEdge.left;
                } else {
                  _toolbarEdge = ToolbarSnapEdge.right;
                }
              });
            },
            child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.drag_handle, size: 20)),
          ),
        ],
      ),
    );

    return switch (_toolbarEdge) {
      ToolbarSnapEdge.right => Positioned(right: 14, top: 76, child: bar),
      ToolbarSnapEdge.left => Positioned(left: 14, top: 76, child: bar),
      ToolbarSnapEdge.top => Positioned(top: 14, left: 0, right: 0, child: Center(child: bar)),
    };
  }

  Widget _buildScrubber(PdfTabItem tab, double progress, bool vertical) {
    return LayoutBuilder(
      builder: (ctx, c) => GestureDetector(
        onVerticalDragStart: vertical ? (_) => _draggingScrubber = true : null,
        onHorizontalDragStart: !vertical ? (_) => _draggingScrubber = true : null,
        onVerticalDragUpdate: vertical
            ? (d) => _jumpToPage(
                  ((d.localPosition.dy / math.max(1.0, c.maxHeight)).clamp(0.0, 1.0) *
                          (tab.pageCount - 1))
                      .round() +
                      1,
                  pushHistory: false,
                )
            : null,
        onHorizontalDragUpdate: !vertical
            ? (d) => _jumpToPage(
                  ((d.localPosition.dx / math.max(1.0, c.maxWidth)).clamp(0.0, 1.0) *
                          (tab.pageCount - 1))
                      .round() +
                      1,
                  pushHistory: false,
                )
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
                top: vertical ? (c.maxHeight - 24) * progress : null,
                left: vertical ? null : (c.maxWidth - 24) * progress,
                child: Container(
                  width: vertical ? 18 : 24,
                  height: vertical ? 24 : 18,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1D6FEB),
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWorkspace(PdfTabItem tab, ThemeSpec spec) {
    return Container(
      color: spec.canvasBg.withValues(alpha: 0.72),
      child: Column(
        children: [
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            color: spec.chromeBg,
            child: Row(
              children: [
                const Text('Workspace', style: TextStyle(fontWeight: FontWeight.w700)),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.center_focus_strong, size: 18),
                  onPressed: () => _workspaceTransform.value = Matrix4.identity(),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => setState(() => _workspaceOpen = false),
                ),
              ],
            ),
          ),
          Expanded(
            child: InteractiveViewer(
              transformationController: _workspaceTransform,
              minScale: 0.5,
              maxScale: 3.0,
              constrained: false,
              child: SizedBox(
                width: 1400,
                height: 1100,
                child: Stack(
                  children: [
                    for (final b in _bubbles)
                      Positioned(
                        left: b.position.dx,
                        top: b.position.dy,
                        child: GestureDetector(
                          onTap: () => setState(() => _selectedBubbleId = b.id),
                          onPanUpdate: (d) => setState(() {
                            _selectedBubbleId = b.id;
                            b.position += d.delta;
                          }),
                          child: Container(
                            width: 225,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: b.color,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _selectedBubbleId == b.id
                                    ? const Color(0xFF1D6FEB)
                                    : Colors.black12,
                                width: _selectedBubbleId == b.id ? 2 : 1,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      '${b.docTitle} • ${b.linkTarget}',
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.black87),
                                    ),
                                    const Spacer(),
                                    InkWell(onTap: () => _editBubbleDialog(b), child: const Icon(Icons.edit, size: 15, color: Colors.black87)),
                                    const SizedBox(width: 6),
                                    InkWell(
                                      onTap: () => setState(() => _bubbles.removeWhere((x) => x.id == b.id)),
                                      child: const Icon(Icons.delete_outline, size: 15, color: Colors.red),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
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
    );
  }

  Widget _buildInspectorOverlay(PdfTabItem tab, ThemeSpec spec) {
    return LiquidGlassSurface(
      enabled: spec.glass,
      tint: spec.chromeBg,
      borderColor: spec.borderColor,
      isDark: spec.isDark,
      radius: 20,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: SegmentedButton<InspectorTab>(
                  segments: const [
                    ButtonSegment(value: InspectorTab.outlines, label: Text('Outlines')),
                    ButtonSegment(value: InspectorTab.bookmarks, label: Text('Marks')),
                    ButtonSegment(value: InspectorTab.annotations, label: Text('Notes')),
                  ],
                  selected: {_inspectorTab},
                  onSelectionChanged: (s) => setState(() => _inspectorTab = s.first),
                ),
              ),
              IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _inspectorOpen = false)),
            ],
          ),
          Expanded(
            child: ListView(
              children: switch (_inspectorTab) {
                InspectorTab.outlines => [
                    for (final item in const [
                      ('1. General & Limitations', 1),
                      ('2. Normal Procedures', 120),
                      ('3. Abnormal & QRH', 540),
                      ('4. Systems / QNH', 881),
                    ])
                      ListTile(title: Text(item.$1), trailing: Text('${item.$2}'), onTap: () => _jumpToPage(item.$2)),
                  ],
                InspectorTab.bookmarks => [
                    for (final p in tab.bookmarks)
                      ListTile(leading: const Icon(Icons.bookmark), title: Text('Sayfa $p'), onTap: () => _jumpToPage(p)),
                  ],
                InspectorTab.annotations => [
                    for (final a in _annotations)
                      ListTile(
                        leading: const Icon(Icons.highlight),
                        title: Text(a.summary),
                        subtitle: Text('${a.tool} • p.${a.page}'),
                        onTap: () => _jumpToPage(a.page),
                      ),
                  ],
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExpandingFab(ThemeSpec spec) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (_addMenuExpanded) ...[
          FloatingActionButton.extended(
            heroTag: 'fab_folder',
            onPressed: () {
              setState(() => _addMenuExpanded = false);
              _showCreateFolderDialog();
            },
            icon: const Icon(Icons.create_new_folder_outlined),
            label: const Text('Yeni Klasör'),
          ),
          const SizedBox(height: 8),
          FloatingActionButton.extended(
            heroTag: 'fab_files',
            onPressed: _openSelectFileSheet,
            icon: const Icon(Icons.folder_open),
            label: const Text('Select File'),
          ),
          const SizedBox(height: 10),
        ],
        FloatingActionButton(
          onPressed: () => setState(() => _addMenuExpanded = !_addMenuExpanded),
          child: Icon(_addMenuExpanded ? Icons.close : Icons.add),
        ),
      ],
    );
  }
}

class _WorkspaceButton extends StatelessWidget {
  const _WorkspaceButton({required this.active, required this.onTap});
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => active
      ? FilledButton.icon(onPressed: onTap, icon: const Icon(Icons.dashboard_customize, size: 18), label: const Text('Workspace'))
      : OutlinedButton.icon(onPressed: onTap, icon: const Icon(Icons.dashboard_customize_outlined, size: 18), label: const Text('Workspace'));
}

class _ToggleIcon extends StatelessWidget {
  const _ToggleIcon({required this.active, required this.icon, required this.tooltip, required this.onTap});
  final bool active;
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(tooltip: tooltip, isSelected: active, onPressed: onTap, icon: Icon(icon, size: 20));
}
