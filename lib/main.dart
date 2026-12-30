import 'dart:ui';
import 'package:flutter/material.dart';

void main() => runApp(const MpdfApp());

enum AppThemeMode { lightMat, darkOled, sepia }
enum NavSection { files, recents, tools, settings }
enum InspectorTab { outlines, marks, notes }
enum ToolbarDock { left, right, top }
enum AnnotateTool { highlight, underline, text, draw, sendToWorkspace }
enum PageScrollAxis { vertical, horizontal }

class ThemeSpec {
  final AppThemeMode mode;
  final Brightness brightness;
  final Color bg, surface, glassFill, glassBorder, textPrimary, textSecondary, accent;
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

class PdfTabData {
  final String id, title;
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
  double _glassOpacity = 0.82;
  PageScrollAxis _scrollAxis = PageScrollAxis.vertical;
  bool _driveConnected = false;

  @override
  Widget build(BuildContext context) {
    final spec = ThemeSpec.from(_themeMode, _glassOpacity);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'mpdf',
      theme: ThemeData(
        brightness: spec.brightness,
        scaffoldBackgroundColor: spec.bg,
        colorScheme: ColorScheme.fromSeed(seedColor: spec.accent, brightness: spec.brightness),
        useMaterial3: true,
      ),
      home: MpdfHomePage(
        spec: spec,
        scrollAxis: _scrollAxis,
        driveConnected: _driveConnected,
        onThemeChanged: (m) => setState(() => _themeMode = m),
        onOpacityChanged: (o) => setState(() => _glassOpacity = o),
        onScrollAxisChanged: (a) => setState(() => _scrollAxis = a),
        onToggleDrive: () => setState(() => _driveConnected = !_driveConnected),
      ),
    );
  }
}

class MpdfHomePage extends StatefulWidget {
  final ThemeSpec spec;
  final PageScrollAxis scrollAxis;
  final bool driveConnected;
  final ValueChanged<AppThemeMode> onThemeChanged;
  final ValueChanged<double> onOpacityChanged;
  final ValueChanged<PageScrollAxis> onScrollAxisChanged;
  final VoidCallback onToggleDrive;

  const MpdfHomePage({
    super.key,
    required this.spec,
    required this.scrollAxis,
    required this.driveConnected,
    required this.onThemeChanged,
    required this.onOpacityChanged,
    required this.onScrollAxisChanged,
    required this.onToggleDrive,
  });

  @override
  State<MpdfHomePage> createState() => _MpdfHomePageState();
}

class _MpdfHomePageState extends State<MpdfHomePage> {
  bool _inReader = false;
  NavSection _navSection = NavSection.files;
  String _currentFolderLabel = 'mpdf';

  final List<String> _folders = ['mpdf', 'Scans', 'Notes'];
  final List<String> _trashItems = ['Eski_Taslak.pdf'];

  final List<PdfTabData> _tabs = [
    PdfTabData(id: '1', title: 'LVO_CAT2_CAT3_Tam_Birlesik_TR', totalPages: 100, currentPage: 11),
    PdfTabData(id: '2', title: 'FCOM_Normal_Procedures', totalPages: 240, currentPage: 15),
  ];
  int _activeTabIndex = 0;

  bool _inspectorOpen = true;
  bool _workspaceOpen = false;
  bool _chromeHidden = false;
  double _inspectorWidth = 290;
  double _workspaceWidth = 300;
  InspectorTab _inspectorTab = InspectorTab.notes;
  ToolbarDock _toolbarDock = ToolbarDock.right;
  AnnotateTool _activeTool = AnnotateTool.highlight;

  final TransformationController _zoomController = TransformationController();
  bool _isZoomed = false;

  PdfTabData? get _activeTab => _tabs.isEmpty ? null : _tabs[_activeTabIndex.clamp(0, _tabs.length - 1)];

  void _toggleFitZoom(PdfTabData tab) {
    setState(() {
      if (_isZoomed) {
        _zoomController.value = Matrix4.identity();
        tab.zoom = 1.0;
        _isZoomed = false;
      } else {
        _zoomController.value = Matrix4.identity()..scale(0.85);
        tab.zoom = 0.85;
        _isZoomed = true;
      }
    });
  }

  Future<void> _showGoToPageDialog(PdfTabData tab) async {
    final controller = TextEditingController(text: tab.currentPage.toString());
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Go to Page'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(hintText: '1 - ${tab.totalPages}'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, int.tryParse(controller.text)),
            child: const Text('Go'),
          ),
        ],
      ),
    );
    if (result != null && result >= 1 && result <= tab.totalPages) {
      setState(() => tab.currentPage = result);
    }
  }

  Future<void> _createFolderDialog() async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create new folder'),
        content: TextField(controller: c, decoration: const InputDecoration(hintText: 'Klasör adı')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Create')),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      setState(() => _folders.add(name));
    }
  }

  void _openImportMenu() {
    final spec = widget.spec;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Container(
          decoration: BoxDecoration(
            color: spec.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: spec.glassBorder),
          ),
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Import From', style: TextStyle(fontWeight: FontWeight.w700, color: spec.textPrimary)),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Galeri seçici (image_picker) bağlanacak')),
                        );
                      },
                      icon: const Icon(Icons.photo_library_rounded),
                      label: const Text('Photos'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        setState(() {
                          _navSection = NavSection.files;
                          _inReader = false;
                        });
                      },
                      icon: const Icon(Icons.folder_rounded),
                      label: const Text('mpdf Folder'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text('Create New', style: TextStyle(fontWeight: FontWeight.w700, color: spec.textPrimary)),
              ListTile(
                leading: const Icon(Icons.document_scanner_rounded),
                title: const Text('Scan (Kamera Tarama)'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _tabs.add(PdfTabData(id: '${DateTime.now().millisecondsSinceEpoch}', title: 'Scan_${_tabs.length + 1}', totalPages: 1));
                    _activeTabIndex = _tabs.length - 1;
                    _inReader = true;
                  });
                },
              ),
              ListTile(
                leading: const Icon(Icons.note_add_rounded),
                title: const Text('Create empty PDF'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _tabs.add(PdfTabData(id: '${DateTime.now().millisecondsSinceEpoch}', title: 'Blank_PDF_${_tabs.length + 1}', totalPages: 1));
                    _activeTabIndex = _tabs.length - 1;
                    _inReader = true;
                  });
                },
              ),
              ListTile(
                leading: const Icon(Icons.create_new_folder_rounded),
                title: const Text('Create new folder'),
                onTap: () {
                  Navigator.pop(ctx);
                  _createFolderDialog();
                },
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
      body: SafeArea(
        child: _inReader ? _buildReader(spec) : _buildLibrary(spec),
      ),
      floatingActionButton: !_inReader
          ? FloatingActionButton(
              onPressed: _openImportMenu,
              backgroundColor: spec.accent,
              foregroundColor: Colors.white,
              child: const Icon(Icons.add),
            )
          : null,
    );
  }

  Widget _buildLibrary(ThemeSpec spec) {
    return Row(
      children: [
        Container(
          width: 84,
          color: spec.surface,
          child: NavigationRail(
            backgroundColor: Colors.transparent,
            selectedIndex: _navSection.index,
            onDestinationSelected: (i) => setState(() => _navSection = NavSection.values[i]),
            labelType: NavigationRailLabelType.all,
            destinations: const [
              NavigationRailDestination(icon: Icon(Icons.folder_rounded), label: Text('Files')),
              NavigationRailDestination(icon: Icon(Icons.schedule_rounded), label: Text('Recents')),
              NavigationRailDestination(icon: Icon(Icons.grid_view_rounded), label: Text('Tools')),
              NavigationRailDestination(icon: Icon(Icons.settings_rounded), label: Text('Settings')),
            ],
          ),
        ),
        Expanded(child: _buildLibraryBody(spec)),
      ],
    );
  }

  Widget _buildLibraryBody(ThemeSpec spec) {
    switch (_navSection) {
      case NavSection.files:
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Text('Files ($_currentFolderLabel)', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: spec.textPrimary)),
                const Spacer(),
                TextButton.icon(
                  onPressed: widget.onToggleDrive,
                  icon: Icon(widget.driveConnected ? Icons.cloud_done_rounded : Icons.add_to_drive_rounded),
                  label: Text(widget.driveConnected ? 'Drive Connected' : 'Connect Drive'),
                ),
                TextButton(onPressed: () => setState(() => _inReader = true), child: const Text('Reader')),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final f in _folders)
                  ActionChip(
                    avatar: const Icon(Icons.folder_rounded),
                    label: Text(f),
                    onPressed: () => setState(() => _currentFolderLabel = f),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.delete_outline_rounded),
                  label: Text('Trash (${_trashItems.length})'),
                  onPressed: () => showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Trash'),
                      content: Text(_trashItems.isEmpty ? 'Boş' : _trashItems.join(', ')),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      case NavSection.recents:
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _tabs.length,
          itemBuilder: (ctx, i) => ListTile(
            title: Text(_tabs[i].title),
            subtitle: Text('Sayfa ${_tabs[i].currentPage} / ${_tabs[i].totalPages}'),
            onTap: () => setState(() {
              _activeTabIndex = i;
              _inReader = true;
            }),
          ),
        );
      case NavSection.tools:
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Tools', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            for (final tool in ['Merge PDF', 'Split PDF', 'Images to PDF', 'Extract Pages', 'Crop Pages'])
              ListTile(
                leading: const Icon(Icons.build_circle_outlined),
                title: Text(tool),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('$tool işlemi PDF motoru bağlandığında çalışacak')),
                ),
              ),
          ],
        );
      case NavSection.settings:
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Page Layout', style: TextStyle(fontWeight: FontWeight.w700)),
            SegmentedButton<PageScrollAxis>(
              segments: const [
                ButtonSegment(value: PageScrollAxis.vertical, label: Text('Dikey')),
                ButtonSegment(value: PageScrollAxis.horizontal, label: Text('Yatay')),
              ],
              selected: {widget.scrollAxis},
              onSelectionChanged: (s) => widget.onScrollAxisChanged(s.first),
            ),
            const SizedBox(height: 16),
            const Text('Theme', style: TextStyle(fontWeight: FontWeight.w700)),
            SegmentedButton<AppThemeMode>(
              segments: const [
                ButtonSegment(value: AppThemeMode.lightMat, label: Text('Light')),
                ButtonSegment(value: AppThemeMode.darkOled, label: Text('Dark')),
                ButtonSegment(value: AppThemeMode.sepia, label: Text('Sepia')),
              ],
              selected: {widget.spec.mode},
              onSelectionChanged: (s) => widget.onThemeChanged(s.first),
            ),
          ],
        );
    }
  }

  Widget _buildReader(ThemeSpec spec) {
    final tab = _activeTab;
    if (tab == null) return const SizedBox.shrink();

    return Column(
      children: [
        if (!_chromeHidden)
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            color: spec.surface,
            child: Row(
              children: [
                IconButton(icon: const Icon(Icons.chevron_left_rounded), onPressed: () => setState(() => _inReader = false)),
                IconButton(icon: const Icon(Icons.view_sidebar_rounded), onPressed: () => setState(() => _inspectorOpen = !_inspectorOpen)),
                const Spacer(),
                IconButton(
                  tooltip: 'Workspace (LiquidText)',
                  icon: Icon(Icons.account_tree_outlined, color: _workspaceOpen ? spec.accent : null),
                  onPressed: () => setState(() => _workspaceOpen = !_workspaceOpen),
                ),
                IconButton(
                  tooltip: 'Dock',
                  icon: const Icon(Icons.swap_horiz_rounded),
                  onPressed: () => setState(() {
                    _toolbarDock = _toolbarDock == ToolbarDock.right
                        ? ToolbarDock.top
                        : _toolbarDock == ToolbarDock.top
                            ? ToolbarDock.left
                            : ToolbarDock.right;
                  }),
                ),
              ],
            ),
          ),
        if (!_chromeHidden)
          SizedBox(
            height: 40,
            child: ReorderableListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _tabs.length,
              onReorder: (o, n) => setState(() {
                if (n > o) n--;
                final item = _tabs.removeAt(o);
                _tabs.insert(n, item);
                _activeTabIndex = n;
              }),
              itemBuilder: (ctx, i) {
                final active = i == _activeTabIndex;
                return InkWell(
                  key: ValueKey(_tabs[i].id),
                  onTap: () => setState(() => _activeTabIndex = i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: active ? spec.bg : spec.surface.withOpacity(0.5),
                      border: Border(bottom: BorderSide(color: active ? spec.accent : Colors.transparent, width: 2)),
                    ),
                    child: Text(_tabs[i].title, style: TextStyle(fontWeight: active ? FontWeight.w700 : FontWeight.w400)),
                  ),
                );
              },
            ),
          ),
        Expanded(
          child: Row(
            children: [
              if (_workspaceOpen && !_chromeHidden)
                SizedBox(
                  width: _workspaceWidth,
                  child: Container(
                    color: spec.surface,
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text('WORKSPACE', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                            const Spacer(),
                            IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setState(() => _workspaceOpen = false)),
                          ],
                        ),
                        const Divider(),
                        Expanded(
                          child: ListView(
                            children: [
                              for (final ex in tab.excerpts)
                                Card(child: Padding(padding: const EdgeInsets.all(10), child: Text(ex))),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _chromeHidden = !_chromeHidden),
                  onDoubleTap: () => _toggleFitZoom(tab),
                  child: Stack(
                    children: [
                      InteractiveViewer(
                        transformationController: _zoomController,
                        minScale: 0.5,
                        maxScale: 4.0,
                        child: Center(
                          child: Container(
                            width: 680,
                            height: 920,
                            margin: const EdgeInsets.all(24),
                            padding: const EdgeInsets.all(28),
                            color: spec.surface,
                            child: Text(
                              '${tab.title}\n\nSayfa ${tab.currentPage} / ${tab.totalPages}\nYön: ${widget.scrollAxis.name}',
                              style: TextStyle(fontSize: 16, color: spec.textPrimary),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 16,
                        bottom: 16,
                        child: ActionChip(
                          label: Text('${tab.currentPage} of ${tab.totalPages}'),
                          onPressed: () => _showGoToPageDialog(tab),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_inspectorOpen && !_chromeHidden)
                SizedBox(
                  width: _inspectorWidth,
                  child: Container(
                    color: spec.surface,
                    child: Column(
                      children: [
                        Container(
                          height: 46,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Row(
                            children: [
                              IconButton(icon: const Icon(Icons.delete_outline_rounded, size: 18), onPressed: () {}),
                              Expanded(
                                child: Text(
                                  _inspectorTab.name[0].toUpperCase() + _inspectorTab.name.substring(1),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                              IconButton(icon: const Icon(Icons.close_rounded, size: 18), onPressed: () => setState(() => _inspectorOpen = false)),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            IconButton(icon: const Icon(Icons.bookmark_border_rounded), onPressed: () => setState(() => _inspectorTab = InspectorTab.marks)),
                            IconButton(icon: const Icon(Icons.format_list_bulleted_rounded), onPressed: () => setState(() => _inspectorTab = InspectorTab.outlines)),
                            IconButton(icon: const Icon(Icons.sticky_note_2_outlined), onPressed: () => setState(() => _inspectorTab = InspectorTab.notes)),
                          ],
                        ),
                        const Divider(height: 1),
                        Expanded(
                          child: Center(child: Text('${_inspectorTab.name} listesi')),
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
}
