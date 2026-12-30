import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';

void main() {
  runApp(const MpdfApp());
}

enum AppThemeMode { lightMat, darkOled, sepia }

enum NavSection { files, recents, tools, settings }

enum InspectorTab { outlines, marks, notes }

enum ToolbarDock { left, right, top }

enum AnnotateTool { highlight, underline, text, draw, sendToWorkspace }

class ThemeSpec {
  final AppThemeMode mode;
  final Brightness brightness;
  final Color bg;
  final Color surface;
  final Color glassFill;
  final Color glassBorder;
  final Color textPrimary;
  final Color textSecondary;
  final Color accent;
  final double glassOpacity;

  const ThemeSpec({
    required this.mode,
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.glassFill,
    required this.glassBorder,
    required this.textPrimary,
    required this.textSecondary,
    required this.accent,
    required this.glassOpacity,
  });

  factory ThemeSpec.from(AppThemeMode mode, double opacity) {
    switch (mode) {
      case AppThemeMode.darkOled:
        return ThemeSpec(
          mode: mode,
          brightness: Brightness.dark,
          bg: const Color(0xFF000000),
          surface: const Color(0xFF141416),
          glassFill: const Color(0xFF1C1C1E).withOpacity(opacity),
          glassBorder: Colors.white.withOpacity(0.10),
          textPrimary: const Color(0xFFF5F5F7),
          textSecondary: const Color(0xFF98989D),
          accent: const Color(0xFF0A84FF),
          glassOpacity: opacity,
        );
      case AppThemeMode.sepia:
        return ThemeSpec(
          mode: mode,
          brightness: Brightness.light,
          bg: const Color(0xFFF4ECD8),
          surface: const Color(0xFFEBE1C8),
          glassFill: const Color(0xFFF8F1E1).withOpacity(opacity),
          glassBorder: const Color(0xFF8B7355).withOpacity(0.18),
          textPrimary: const Color(0xFF3E3122),
          textSecondary: const Color(0xFF7A664D),
          accent: const Color(0xFF0066CC),
          glassOpacity: opacity,
        );
      case AppThemeMode.lightMat:
        return ThemeSpec(
          mode: mode,
          brightness: Brightness.light,
          bg: const Color(0xFFF2F3F7),
          surface: const Color(0xFFFFFFFF),
          glassFill: Colors.white.withOpacity(opacity),
          glassBorder: Colors.black.withOpacity(0.08),
          textPrimary: const Color(0xFF1C1C1E),
          textSecondary: const Color(0xFF6E6E73),
          accent: const Color(0xFF007AFF),
          glassOpacity: opacity,
        );
    }
  }
}

class GlassSurface extends StatelessWidget {
  final ThemeSpec spec;
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final bool elevated;
  final Color? customColor;

  const GlassSurface({
    super.key,
    required this.spec,
    required this.child,
    this.radius = 16,
    this.padding,
    this.elevated = false,
    this.customColor,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: customColor ?? spec.glassFill,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: spec.glassBorder, width: 1),
            boxShadow: elevated
                ? [
                    BoxShadow(
                      color: Colors.black.withOpacity(
                        spec.brightness == Brightness.dark ? 0.35 : 0.08,
                      ),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: child,
        ),
      ),
    );
  }
}

class PdfTabData {
  final String id;
  final String title;
  final int totalPages;
  int currentPage;
  double zoom;
  final List<String> excerpts;

  PdfTabData({
    required this.id,
    required this.title,
    required this.totalPages,
    this.currentPage = 1,
    this.zoom = 1.0,
    List<String>? excerpts,
  }) : excerpts = excerpts ?? [];
}

class MpdfApp extends StatefulWidget {
  const MpdfApp({super.key});

  @override
  State<MpdfApp> createState() => _MpdfAppState();
}

class _MpdfAppState extends State<MpdfApp> {
  AppThemeMode _themeMode = AppThemeMode.lightMat;
  double _glassOpacity = 0.80;

  @override
  Widget build(BuildContext context) {
    final spec = ThemeSpec.from(_themeMode, _glassOpacity);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'mpdf',
      theme: ThemeData(
        brightness: spec.brightness,
        scaffoldBackgroundColor: spec.bg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: spec.accent,
          brightness: spec.brightness,
        ),
        useMaterial3: true,
      ),
      home: MpdfHomePage(
        spec: spec,
        onThemeChanged: (m) => setState(() => _themeMode = m),
        onOpacityChanged: (o) => setState(() => _glassOpacity = o),
      ),
    );
  }
}

class MpdfHomePage extends StatefulWidget {
  final ThemeSpec spec;
  final ValueChanged<AppThemeMode> onThemeChanged;
  final ValueChanged<double> onOpacityChanged;

  const MpdfHomePage({
    super.key,
    required this.spec,
    required this.onThemeChanged,
    required this.onOpacityChanged,
  });

  @override
  State<MpdfHomePage> createState() => _MpdfHomePageState();
}

class _MpdfHomePageState extends State<MpdfHomePage> {
  bool _inReader = true;
  NavSection _navSection = NavSection.files;

  final List<PdfTabData> _tabs = [
    PdfTabData(
      id: '1',
      title: 'LVO_CAT2_CAT3_Tam_Birlesik_TR',
      totalPages: 100,
      currentPage: 11,
      excerpts: ['Sayfa 11: Low Visibility Operations ön koşul özeti'],
    ),
    PdfTabData(id: '2', title: 'FCOM_Normal_Procedures', totalPages: 240, currentPage: 4),
    PdfTabData(id: '3', title: 'Quick_Guide', totalPages: 18, currentPage: 1),
  ];
  int _activeTabIndex = 0;

  // Reader panel & mode states
  bool _inspectorOpen = true;
  bool _splitViewWorkspace = false;
  bool _autoHideEnabled = false;
  bool _chromeHidden = false;
  Timer? _autoHideTimer;

  double _inspectorWidth = 260;
  double _workspaceWidth = 280;
  InspectorTab _inspectorTab = InspectorTab.outlines;

  ToolbarDock _toolbarDock = ToolbarDock.right;
  AnnotateTool _activeTool = AnnotateTool.highlight;

  final TransformationController _zoomController = TransformationController();
  final TextEditingController _searchController = TextEditingController();

  PdfTabData? get _activeTab {
    if (_tabs.isEmpty) return null;
    if (_activeTabIndex >= _tabs.length) _activeTabIndex = _tabs.length - 1;
    return _tabs[_activeTabIndex];
  }

  @override
  void dispose() {
    _autoHideTimer?.cancel();
    _zoomController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _resetAutoHideTimer() {
    _autoHideTimer?.cancel();
    if (!_autoHideEnabled || !_inReader) return;
    if (_chromeHidden) {
      setState(() => _chromeHidden = false);
    }
    _autoHideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _autoHideEnabled && _inReader) {
        setState(() => _chromeHidden = true);
      }
    });
  }

  void _toggleAutoHide() {
    setState(() {
      _autoHideEnabled = !_autoHideEnabled;
      _chromeHidden = false;
    });
    if (_autoHideEnabled) {
      _resetAutoHideTimer();
    } else {
      _autoHideTimer?.cancel();
    }
  }

  void _cycleToolbarDock() {
    setState(() {
      if (_toolbarDock == ToolbarDock.right) {
        _toolbarDock = ToolbarDock.top;
      } else if (_toolbarDock == ToolbarDock.top) {
        _toolbarDock = ToolbarDock.left;
      } else {
        _toolbarDock = ToolbarDock.right;
      }
    });
  }

  void _openImportMenu() {
    final spec = widget.spec;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: GlassSurface(
          spec: spec,
          radius: 24,
          elevated: true,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Import From',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: spec.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _ImportCard(
                      spec: spec,
                      icon: Icons.photo_library_rounded,
                      iconColor: const Color(0xFF34C759),
                      label: 'Photos',
                      onTap: () => Navigator.pop(ctx),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ImportCard(
                      spec: spec,
                      icon: Icons.folder_rounded,
                      iconColor: const Color(0xFF0A84FF),
                      label: 'Files',
                      onTap: () {
                        Navigator.pop(ctx);
                        setState(() {
                          _tabs.add(
                            PdfTabData(
                              id: DateTime.now().millisecondsSinceEpoch.toString(),
                              title: 'New_Document_${_tabs.length + 1}.pdf',
                              totalPages: 12,
                            ),
                          );
                          _activeTabIndex = _tabs.length - 1;
                          _inReader = true;
                        });
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'Create New',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: spec.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              _CreateActionTile(
                spec: spec,
                icon: Icons.document_scanner_rounded,
                title: 'Scan',
                onTap: () => Navigator.pop(ctx),
              ),
              const SizedBox(height: 8),
              _CreateActionTile(
                spec: spec,
                icon: Icons.note_add_rounded,
                title: 'Create empty PDF',
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _tabs.add(
                      PdfTabData(
                        id: DateTime.now().millisecondsSinceEpoch.toString(),
                        title: 'Blank_PDF_${_tabs.length + 1}',
                        totalPages: 1,
                      ),
                    );
                    _activeTabIndex = _tabs.length - 1;
                    _inReader = true;
                  });
                },
              ),
              const SizedBox(height: 8),
              _CreateActionTile(
                spec: spec,
                icon: Icons.create_new_folder_rounded,
                title: 'Create new folder',
                onTap: () => Navigator.pop(ctx),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final spec = widget.spec;
    return Scaffold(
      backgroundColor: spec.bg,
      body: SafeArea(
        child: Listener(
          onPointerDown: (_) {
            if (_autoHideEnabled && _inReader) _resetAutoHideTimer();
          },
          child: _inReader ? _buildReaderShell(spec) : _buildLibraryShell(spec),
        ),
      ),
      floatingActionButton: !_inReader
          ? FloatingActionButton(
              onPressed: _openImportMenu,
              backgroundColor: spec.accent,
              foregroundColor: Colors.white,
              shape: const CircleBorder(),
              child: const Icon(Icons.add, size: 28),
            )
          : null,
    );
  }

  // =========================================================
  // LIBRARY SHELL (Files, Recents, Tools, Settings)
  // =========================================================
  Widget _buildLibraryShell(ThemeSpec spec) {
    final isWide = MediaQuery.of(context).size.width >= 720;
    return Row(
      children: [
        if (isWide)
          Container(
            width: 84,
            color: spec.surface,
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: [
                _NavRailItem(
                  spec: spec,
                  icon: Icons.folder_rounded,
                  label: 'Files',
                  selected: _navSection == NavSection.files,
                  onTap: () => setState(() => _navSection = NavSection.files),
                ),
                const SizedBox(height: 12),
                _NavRailItem(
                  spec: spec,
                  icon: Icons.schedule_rounded,
                  label: 'Recents',
                  selected: _navSection == NavSection.recents,
                  onTap: () => setState(() => _navSection = NavSection.recents),
                ),
                const SizedBox(height: 12),
                _NavRailItem(
                  spec: spec,
                  icon: Icons.grid_view_rounded,
                  label: 'Tools',
                  selected: _navSection == NavSection.tools,
                  onTap: () => setState(() => _navSection = NavSection.tools),
                ),
                const SizedBox(height: 12),
                _NavRailItem(
                  spec: spec,
                  icon: Icons.settings_rounded,
                  label: 'Settings',
                  selected: _navSection == NavSection.settings,
                  onTap: () => setState(() => _navSection = NavSection.settings),
                ),
              ],
            ),
          ),
        Expanded(
          child: Column(
            children: [
              // Search Bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    if (!isWide)
                      IconButton(
                        icon: const Icon(Icons.menu_rounded),
                        onPressed: () => setState(() {
                          _navSection = _navSection == NavSection.tools
                              ? NavSection.files
                              : NavSection.tools;
                        }),
                      ),
                    Expanded(
                      child: Container(
                        height: 40,
                        decoration: BoxDecoration(
                          color: spec.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: spec.glassBorder),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: [
                            Icon(Icons.search_rounded, size: 18, color: spec.textSecondary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _searchController,
                                decoration: InputDecoration(
                                  hintText: 'Search',
                                  hintStyle: TextStyle(color: spec.textSecondary, fontSize: 14),
                                  border: InputBorder.none,
                                  isDense: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (_tabs.isNotEmpty)
                      FilledButton.tonalIcon(
                        onPressed: () => setState(() => _inReader = true),
                        icon: const Icon(Icons.menu_book_rounded, size: 18),
                        label: const Text('Reader'),
                      ),
                  ],
                ),
              ),
              Expanded(child: _buildLibraryContent(spec)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLibraryContent(ThemeSpec spec) {
    switch (_navSection) {
      case NavSection.tools:
        return _buildToolsView(spec);
      case NavSection.settings:
        return _buildSettingsView(spec);
      case NavSection.recents:
        return _buildRecentsView(spec);
      case NavSection.files:
        return _buildFilesView(spec);
    }
  }

  Widget _buildFilesView(ThemeSpec spec) {
    final items = [
      (Icons.folder_rounded, const Color(0xFF38BDF8), 'Files', 'Device storage'),
      (Icons.photo_rounded, const Color(0xFF34D399), 'Photos', 'Gallery imports'),
      (Icons.delete_rounded, const Color(0xFF94A3B8), 'Trash', '11 items'),
      (Icons.folder_copy_rounded, const Color(0xFF60A5FA), 'Split Exports', '2 items'),
    ];
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Files',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: spec.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 200,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: 0.92,
              ),
              itemCount: items.length,
              itemBuilder: (ctx, i) {
                final it = items[i];
                return InkWell(
                  onTap: () {
                    if (_tabs.isNotEmpty) setState(() => _inReader = true);
                  },
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    decoration: BoxDecoration(
                      color: spec.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: spec.glassBorder),
                    ),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(it.$1, size: 54, color: it.$2),
                        const SizedBox(height: 14),
                        Text(
                          it.$3,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: spec.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          it.$4,
                          style: TextStyle(fontSize: 12, color: spec.textSecondary),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentsView(ThemeSpec spec) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _tabs.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (ctx, i) {
        final t = _tabs[i];
        return ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: spec.glassBorder),
          ),
          tileColor: spec.surface,
          leading: Icon(Icons.picture_as_pdf_rounded, color: spec.accent),
          title: Text(t.title, style: TextStyle(color: spec.textPrimary, fontWeight: FontWeight.w600)),
          subtitle: Text('Sayfa ${t.currentPage} / ${t.totalPages}', style: TextStyle(color: spec.textSecondary)),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () {
            setState(() {
              _activeTabIndex = i;
              _inReader = true;
            });
          },
        );
      },
    );
  }

  Widget _buildToolsView(ThemeSpec spec) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Center(
          child: Text(
            'Tools',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: spec.textPrimary),
          ),
        ),
        const SizedBox(height: 20),
        _ToolSection(
          spec: spec,
          title: 'Convert from PDF',
          items: const [
            ('PDF to Word', Icons.description_rounded, Color(0xFF2563EB)),
            ('PDF to Excel', Icons.table_chart_rounded, Color(0xFF16A34A)),
            ('PDF to PowerPoint', Icons.slideshow_rounded, Color(0xFFEA580C)),
            ('PDF to TXT', Icons.text_snippet_rounded, Color(0xFFD97706)),
            ('PDF to RTF', Icons.article_rounded, Color(0xFF7C3AED)),
            ('PDF to JPG', Icons.image_rounded, Color(0xFFEA580C)),
            ('PDF to PNG', Icons.photo_rounded, Color(0xFFF59E0B)),
          ],
        ),
        const SizedBox(height: 24),
        _ToolSection(
          spec: spec,
          title: 'Convert to PDF',
          items: const [
            ('Word to PDF', Icons.description_outlined, Color(0xFF2563EB)),
            ('Excel to PDF', Icons.table_view_rounded, Color(0xFF16A34A)),
            ('PowerPoint to PDF', Icons.co_present_rounded, Color(0xFFEA580C)),
            ('TXT to PDF', Icons.notes_rounded, Color(0xFFD97706)),
            ('RTF to PDF', Icons.article_outlined, Color(0xFF7C3AED)),
            ('Markdown to PDF', Icons.code_rounded, Color(0xFFDC2626)),
            ('Images to PDF', Icons.collections_rounded, Color(0xFFF97316)),
          ],
        ),
        const SizedBox(height: 24),
        _ToolSection(
          spec: spec,
          title: 'Others',
          items: const [
            ('Merge', Icons.merge_type_rounded, Color(0xFFEF4444)),
            ('Split', Icons.content_cut_rounded, Color(0xFFEF4444)),
            ('Reduce File Size', Icons.compress_rounded, Color(0xFFEF4444)),
            ('Compress to ZIP', Icons.folder_zip_rounded, Color(0xFFEF4444)),
            ('Extract Pages', Icons.upload_file_rounded, Color(0xFFEF4444)),
            ('Crop Pages', Icons.crop_rounded, Color(0xFFEF4444)),
          ],
        ),
      ],
    );
  }

  Widget _buildSettingsView(ThemeSpec spec) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Appearance',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: spec.textPrimary),
        ),
        const SizedBox(height: 12),
        SegmentedButton<AppThemeMode>(
          segments: const [
            ButtonSegment(value: AppThemeMode.lightMat, label: Text('Light')),
            ButtonSegment(value: AppThemeMode.darkOled, label: Text('Dark')),
            ButtonSegment(value: AppThemeMode.sepia, label: Text('Sepia')),
          ],
          selected: {spec.mode},
          onSelectionChanged: (s) => widget.onThemeChanged(s.first),
        ),
        const SizedBox(height: 20),
        Text(
          'Glass Transparency: ${(spec.glassOpacity * 100).round()}%',
          style: TextStyle(color: spec.textPrimary),
        ),
        Slider(
          value: spec.glassOpacity,
          min: 0.45,
          max: 0.98,
          onChanged: widget.onOpacityChanged,
        ),
      ],
    );
  }

  // =========================================================
  // READER SHELL
  // =========================================================
  Widget _buildReaderShell(ThemeSpec spec) {
    final tab = _activeTab;
    if (tab == null) {
      return Center(
        child: FilledButton.icon(
          onPressed: () => setState(() => _inReader = false),
          icon: const Icon(Icons.folder_open_rounded),
          label: const Text('Open Files'),
        ),
      );
    }

    return Column(
      children: [
        // TOP BAR + INTEGRATED ANNOTATE CAPSULE (when docked top)
        if (!_chromeHidden) _buildTopBar(spec, tab),

        // CHROME-STYLE REORDERABLE TAB BAR (fixed height, never overlaps content)
        if (!_chromeHidden) _buildChromeTabBar(spec),

        // MAIN VIEWPORT AREA
        Expanded(
          child: Row(
            children: [
              if (_toolbarDock == ToolbarDock.left && !_chromeHidden)
                Padding(
                  padding: const EdgeInsets.only(left: 8, top: 8, bottom: 8),
                  child: _buildAnnotateCapsule(spec, vertical: true),
                ),
              Expanded(
                child: _buildPdfViewport(spec, tab),
              ),
              if (_toolbarDock == ToolbarDock.right && !_chromeHidden)
                Padding(
                  padding: const EdgeInsets.only(right: 8, top: 8, bottom: 8),
                  child: _buildAnnotateCapsule(spec, vertical: true),
                ),
              if (_splitViewWorkspace && !_chromeHidden) ...[
                _ResizeHandle(
                  spec: spec,
                  onDelta: (dx) => setState(() {
                    _workspaceWidth = (_workspaceWidth - dx).clamp(210.0, 520.0);
                  }),
                ),
                SizedBox(width: _workspaceWidth, child: _buildWorkspacePanel(spec, tab)),
              ],
              if (_inspectorOpen && !_chromeHidden) ...[
                _ResizeHandle(
                  spec: spec,
                  onDelta: (dx) => setState(() {
                    _inspectorWidth = (_inspectorWidth - dx).clamp(180.0, 460.0);
                  }),
                ),
                SizedBox(width: _inspectorWidth, child: _buildInspectorPanel(spec, tab)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTopBar(ThemeSpec spec, PdfTabData tab) {
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: spec.glassFill,
        border: Border(bottom: BorderSide(color: spec.glassBorder)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Library',
            icon: const Icon(Icons.chevron_left_rounded),
            onPressed: () => setState(() => _inReader = false),
          ),
          IconButton(
            tooltip: 'Inspector Panel',
            icon: Icon(
              _inspectorOpen ? Icons.view_sidebar_rounded : Icons.view_sidebar_outlined,
              color: _inspectorOpen ? spec.accent : spec.textPrimary,
            ),
            onPressed: () => setState(() => _inspectorOpen = !_inspectorOpen),
          ),
          if (_toolbarDock == ToolbarDock.top) ...[
            const SizedBox(width: 8),
            Expanded(
              child: Center(
                child: _buildAnnotateCapsule(spec, vertical: false),
              ),
            ),
          ] else
            const Spacer(),
          // Split-View Workspace Toggle
          IconButton(
            tooltip: 'Split-View Workspace',
            icon: Icon(
              Icons.vertical_split_rounded,
              color: _splitViewWorkspace ? spec.accent : spec.textPrimary,
            ),
            onPressed: () => setState(() => _splitViewWorkspace = !_splitViewWorkspace),
          ),
          // Auto-Hide Focus Mode Toggle
          IconButton(
            tooltip: 'Odak Modu (Auto-hide)',
            icon: Icon(
              _autoHideEnabled ? Icons.visibility_off_rounded : Icons.visibility_outlined,
              color: _autoHideEnabled ? spec.accent : spec.textPrimary,
            ),
            onPressed: _toggleAutoHide,
          ),
          IconButton(
            tooltip: 'Dock Position',
            icon: const Icon(Icons.swap_horiz_rounded),
            onPressed: _cycleToolbarDock,
          ),
          IconButton(
            tooltip: 'Import / New',
            icon: const Icon(Icons.add_box_outlined),
            onPressed: _openImportMenu,
          ),
        ],
      ),
    );
  }

  Widget _buildChromeTabBar(ThemeSpec spec) {
    return Container(
      height: 44,
      color: spec.surface.withOpacity(spec.brightness == Brightness.dark ? 0.85 : 0.75),
      padding: const EdgeInsets.only(top: 6, left: 6, right: 6),
      child: ReorderableListView.builder(
        scrollDirection: Axis.horizontal,
        buildDefaultDragHandles: false,
        onReorder: (oldIndex, newIndex) {
          setState(() {
            if (newIndex > oldIndex) newIndex -= 1;
            final moved = _tabs.removeAt(oldIndex);
            _tabs.insert(newIndex, moved);
            if (_activeTabIndex == oldIndex) {
              _activeTabIndex = newIndex;
            } else if (oldIndex < _activeTabIndex && newIndex >= _activeTabIndex) {
              _activeTabIndex -= 1;
            } else if (oldIndex > _activeTabIndex && newIndex <= _activeTabIndex) {
              _activeTabIndex += 1;
            }
          });
        },
        itemCount: _tabs.length,
        itemBuilder: (ctx, i) {
          final active = i == _activeTabIndex;
          final tab = _tabs[i];
          return ReorderableDelayedDragStartListener(
            key: ValueKey(tab.id),
            index: i,
            child: GestureDetector(
              onTap: () => setState(() => _activeTabIndex = i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                margin: EdgeInsets.only(right: 4, top: active ? 0 : 4),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: active ? spec.bg : spec.surface.withOpacity(0.45),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                  border: Border.all(
                    color: active ? spec.glassBorder : Colors.transparent,
                  ),
                  boxShadow: active
                      ? [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.06),
                            blurRadius: 6,
                            offset: const Offset(0, -1),
                          )
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 180),
                      child: Text(
                        tab.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                          color: active ? spec.textPrimary : spec.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          _tabs.removeAt(i);
                          if (_activeTabIndex >= _tabs.length && _tabs.isNotEmpty) {
                            _activeTabIndex = _tabs.length - 1;
                          }
                        });
                      },
                      child: Icon(Icons.close_rounded, size: 14, color: spec.textSecondary),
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

  Widget _buildAnnotateCapsule(ThemeSpec spec, {required bool vertical}) {
    final tools = [
      (AnnotateTool.highlight, Icons.lightbulb_rounded),
      (AnnotateTool.underline, Icons.format_underline_rounded),
      (AnnotateTool.text, Icons.text_fields_rounded),
      (AnnotateTool.draw, Icons.draw_rounded),
      (AnnotateTool.sendToWorkspace, Icons.note_add_outlined),
    ];

    final children = [
      for (final t in tools)
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: Icon(
            t.$2,
            size: 19,
            color: _activeTool == t.$1 ? spec.accent : spec.textPrimary,
          ),
          onPressed: () {
            setState(() => _activeTool = t.$1);
            if (t.$1 == AnnotateTool.sendToWorkspace && _activeTab != null) {
              setState(() {
                _splitViewWorkspace = true;
                _activeTab!.excerpts.add(
                  'Sayfa ${_activeTab!.currentPage}: Yeni alıntı eklendi',
                );
              });
            }
          },
        ),
      IconButton(
        tooltip: 'Kapsülü Taşı (Sağ / Üst / Sol)',
        visualDensity: VisualDensity.compact,
        icon: Icon(Icons.drag_handle_rounded, size: 18, color: spec.textSecondary),
        onPressed: _cycleToolbarDock,
      ),
    ];

    return GlassSurface(
      spec: spec,
      radius: 22,
      elevated: true,
      padding: EdgeInsets.symmetric(
        horizontal: vertical ? 2 : 6,
        vertical: vertical ? 6 : 2,
      ),
      child: vertical
          ? Column(mainAxisSize: MainAxisSize.min, children: children)
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(mainAxisSize: MainAxisSize.min, children: children),
            ),
    );
  }

  Widget _buildPdfViewport(ThemeSpec spec, PdfTabData tab) {
    return GestureDetector(
      onTap: () {
        if (_chromeHidden) setState(() => _chromeHidden = false);
      },
      onDoubleTap: () {
        final currentScale = _zoomController.value.getMaxScaleOnAxis();
        setState(() {
          if (currentScale > 1.2) {
            _zoomController.value = Matrix4.identity();
            tab.zoom = 1.0;
          } else {
            _zoomController.value = Matrix4.identity()..scale(1.75);
            tab.zoom = 1.75;
          }
        });
      },
      child: Stack(
        children: [
          InteractiveViewer(
            transformationController: _zoomController,
            minScale: 0.8,
            maxScale: 4.0,
            onInteractionEnd: (_) {
              setState(() => tab.zoom = _zoomController.value.getMaxScaleOnAxis());
            },
            child: Container(
              width: double.infinity,
              height: double.infinity,
              color: spec.bg,
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 720, minHeight: 520),
                  decoration: BoxDecoration(
                    color: spec.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: spec.glassBorder),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.06),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tab.title,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: spec.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Divider(color: spec.glassBorder),
                      const SizedBox(height: 12),
                      Text(
                        'Sayfa ${tab.currentPage} / ${tab.totalPages}',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: spec.accent,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Aktif araç: ${_activeTool.name} • Ölçek: ${tab.zoom.toStringAsFixed(1)}x',
                        style: TextStyle(fontSize: 13.5, color: spec.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Page indicator pill
          Positioned(
            right: 16,
            bottom: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.75),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${tab.currentPage} of ${tab.totalPages}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Never wraps or bloats when narrowed: icons + centered active title only
  Widget _buildInspectorPanel(ThemeSpec spec, PdfTabData tab) {
    final activeTitle = switch (_inspectorTab) {
      InspectorTab.outlines => 'Outlines',
      InspectorTab.marks => 'Marks',
      InspectorTab.notes => 'Notes',
    };

    return Container(
      decoration: BoxDecoration(
        color: spec.surface,
        border: Border(left: BorderSide(color: spec.glassBorder)),
      ),
      child: Column(
        children: [
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: spec.glassBorder)),
            ),
            child: Row(
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.list_rounded,
                    size: 20,
                    color: _inspectorTab == InspectorTab.outlines ? spec.accent : spec.textSecondary,
                  ),
                  onPressed: () => setState(() => _inspectorTab = InspectorTab.outlines),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.bookmark_outline_rounded,
                    size: 19,
                    color: _inspectorTab == InspectorTab.marks ? spec.accent : spec.textSecondary,
                  ),
                  onPressed: () => setState(() => _inspectorTab = InspectorTab.marks),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.sticky_note_2_outlined,
                    size: 19,
                    color: _inspectorTab == InspectorTab.notes ? spec.accent : spec.textSecondary,
                  ),
                  onPressed: () => setState(() => _inspectorTab = InspectorTab.notes),
                ),
                const Spacer(),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close_rounded, size: 18, color: spec.textSecondary),
                  onPressed: () => setState(() => _inspectorOpen = false),
                ),
              ],
            ),
          ),
          // Centered single active title
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: spec.bg.withOpacity(0.5),
              border: Border(bottom: BorderSide(color: spec.glassBorder)),
            ),
            child: Text(
              activeTitle,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: spec.textPrimary,
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text(
                  '$activeTitle content for ${tab.title}',
                  style: TextStyle(fontSize: 12.5, color: spec.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWorkspacePanel(ThemeSpec spec, PdfTabData tab) {
    return Container(
      decoration: BoxDecoration(
        color: spec.surface,
        border: Border(left: BorderSide(color: spec.glassBorder)),
      ),
      child: Column(
        children: [
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: spec.glassBorder)),
            ),
            child: Row(
              children: [
                Text(
                  'WORKSPACE',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: spec.textSecondary,
                  ),
                ),
                const Spacer(),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close_rounded, size: 18, color: spec.textSecondary),
                  onPressed: () => setState(() => _splitViewWorkspace = false),
                ),
              ],
            ),
          ),
          Expanded(
            child: tab.excerpts.isEmpty
                ? Center(
                    child: Text(
                      'No excerpts yet',
                      style: TextStyle(fontSize: 12.5, color: spec.textSecondary),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: tab.excerpts.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (ctx, i) => Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: spec.bg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: spec.glassBorder),
                      ),
                      child: Text(
                        tab.excerpts[i],
                        style: TextStyle(fontSize: 12.5, color: spec.textPrimary),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// =========================================================
// REUSABLE SUB-WIDGETS
// =========================================================

class _ResizeHandle extends StatelessWidget {
  final ThemeSpec spec;
  final ValueChanged<double> onDelta;

  const _ResizeHandle({required this.spec, required this.onDelta});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (d) => onDelta(d.delta.dx),
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeLeftRight,
        child: Container(
          width: 6,
          color: Colors.transparent,
          child: Center(
            child: Container(
              width: 2,
              height: 36,
              decoration: BoxDecoration(
                color: spec.glassBorder,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavRailItem extends StatelessWidget {
  final ThemeSpec spec;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavRailItem({
    required this.spec,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: selected ? spec.accent.withOpacity(0.16) : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, size: 22, color: selected ? spec.accent : spec.textSecondary),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? spec.textPrimary : spec.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolSection extends StatelessWidget {
  final ThemeSpec spec;
  final String title;
  final List<(String, IconData, Color)> items;

  const _ToolSection({
    required this.spec,
    required this.title,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: spec.textSecondary),
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 120,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.92,
          ),
          itemCount: items.length,
          itemBuilder: (ctx, i) {
            final item = items[i];
            return Container(
              decoration: BoxDecoration(
                color: spec.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: spec.glassBorder),
              ),
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(item.$2, size: 28, color: item.$3),
                  const SizedBox(height: 8),
                  Text(
                    item.$1,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: spec.textPrimary),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ImportCard extends StatelessWidget {
  final ThemeSpec spec;
  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;

  const _ImportCard({
    required this.spec,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          color: spec.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: spec.glassBorder),
        ),
        child: Column(
          children: [
            Icon(icon, size: 38, color: iconColor),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: spec.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreateActionTile extends StatelessWidget {
  final ThemeSpec spec;
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  const _CreateActionTile({
    required this.spec,
    required this.icon,
    required this.title,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: spec.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: spec.glassBorder),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(fontSize: 14, color: spec.textPrimary),
              ),
            ),
            Icon(icon, size: 22, color: spec.textPrimary),
          ],
        ),
      ),
    );
  }
}
