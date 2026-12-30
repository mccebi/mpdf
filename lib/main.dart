import 'dart:async';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

void main() {
  runApp(const MpdfApp());
}

enum AppSection { home, tools, myFiles, reader }

enum RightInspectorMode { none, outlines, search }

enum ReadingAxis { vertical, horizontal }

class PdfDocumentTab {
  PdfDocumentTab({
    required this.id,
    required this.title,
    required this.path,
    required this.pageCount,
    this.currentPage = 1,
    this.history = const [],
    this.isFavorite = false,
  });

  final String id;
  final String title;
  final String path;
  final int pageCount;
  int currentPage;
  List<int> history;
  bool isFavorite;
}

class WorkspaceExcerpt {
  WorkspaceExcerpt({
    required this.id,
    required this.docTitle,
    required this.page,
    required this.text,
    required this.position,
    required this.color,
  });

  final String id;
  final String docTitle;
  final int page;
  final String text;
  Offset position;
  final Color color;
}

/// Rust çekirdeği (libmpdf_core.so / FFI) bağlanana kadar arayüz sözleşmesi.
abstract class MpdfCoreBridge {
  List<String> outlineChapters(String docTitle);
  List<(int page, String snippet)> search(String query, int pageCount);
}

class DefaultMpdfCoreBridge implements MpdfCoreBridge {
  @override
  List<String> outlineChapters(String docTitle) => [
        '1. General & Limitations',
        '2. Normal Procedures',
        '3. Abnormal & QRH',
        '4. Low Visibility (CAT II/III)',
        '5. Systems Reference',
      ];

  @override
  List<(int page, String snippet)> search(String query, int pageCount) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final maxP = math.max(1, pageCount);
    return [
      (math.min(maxP, 16), '...matched "$query" in operational limits...'),
      (math.min(maxP, 143), '...$query reference and cross-check note...'),
      (math.min(maxP, 881), '...see table & procedure for $query...'),
    ];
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
        colorSchemeSeed: const Color(0xFF1D6FEB),
        scaffoldBackgroundColor: const Color(0xFFF5F6F8),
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

class _MpdfShellState extends State<MpdfShell> {
  final MpdfCoreBridge _core = DefaultMpdfCoreBridge();

  AppSection _section = AppSection.home;
  bool _sidebarOpen = true;
  bool _verticalTabs = false;
  bool _workspaceOpen = false;
  double _workspaceRatio = 0.36;
  bool _annotateMode = false;
  RightInspectorMode _inspector = RightInspectorMode.none;
  ReadingAxis _axis = ReadingAxis.vertical;

  // 3 saniyede kaybolan yön duyarlı scrubber durumu
  bool _scrubberVisible = false;
  bool _isDraggingScrubber = false;
  Timer? _scrubberTimer;

  // Arama & alıntılar
  final TextEditingController _searchController = TextEditingController();
  final List<String> _recentSearches = ['lvo', 'qnh', 'gravity feed', 'cat iii'];
  final List<WorkspaceExcerpt> _excerpts = [
    WorkspaceExcerpt(
      id: 'ex-1',
      docTitle: 'FCOM 210824',
      page: 881,
      text: 'QNH mandatory amber boxes inside 180 NM; verify CPC/pressurization.',
      position: const Offset(24, 24),
      color: const Color(0xFFFFF3B0),
    ),
  ];

  final List<PdfDocumentTab> _tabs = [
    PdfDocumentTab(
      id: 'doc-1',
      title: 'FCOM 210824',
      path: 'local://FCOM_210824.pdf',
      pageCount: 5490,
      currentPage: 881,
      isFavorite: true,
    ),
    PdfDocumentTab(
      id: 'doc-2',
      title: 'LVO_CAT2_CAT3_TR',
      path: 'local://LVO_CAT2_CAT3_TR.pdf',
      pageCount: 26,
      currentPage: 5,
    ),
  ];

  int _activeTabIndex = 0;

  PdfDocumentTab? get _activeTab =>
      _tabs.isEmpty ? null : _tabs[_activeTabIndex.clamp(0, _tabs.length - 1)];

  @override
  void dispose() {
    _scrubberTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _triggerScrubber() {
    setState(() => _scrubberVisible = true);
    _scrubberTimer?.cancel();
    _scrubberTimer = Timer(const Duration(seconds: 3), () {
      if (!_isDraggingScrubber && mounted) {
        setState(() => _scrubberVisible = false);
      }
    });
  }

  void _jumpToPage(int targetPage, {bool recordHistory = true}) {
    final tab = _activeTab;
    if (tab == null) return;
    final clamped = targetPage.clamp(1, tab.pageCount);
    if (clamped == tab.currentPage) return;
    setState(() {
      if (recordHistory) {
        tab.history = [...tab.history, tab.currentPage];
      }
      tab.currentPage = clamped;
    });
    _triggerScrubber();
  }

  void _goBackInHistory() {
    final tab = _activeTab;
    if (tab == null || tab.history.isEmpty) return;
    final copy = [...tab.history];
    final previous = copy.removeLast();
    setState(() {
      tab.history = copy;
      tab.currentPage = previous;
    });
  }

  Future<void> _pickPdfFiles() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        allowMultiple: true,
      );
      if (result == null || result.files.isEmpty) return;
      setState(() {
        for (final file in result.files) {
          final name = file.name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
          _tabs.add(
            PdfDocumentTab(
              id: '${DateTime.now().microsecondsSinceEpoch}-${file.name}',
              title: name.isEmpty ? file.name : name,
              path: file.path ?? file.name,
              pageCount: 120,
              currentPage: 1,
            ),
          );
        }
        _activeTabIndex = _tabs.length - 1;
        _section = AppSection.reader;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Dosya seçici açılamadı.')),
      );
    }
  }

  void _closeTab(int index) {
    if (index < 0 || index >= _tabs.length) return;
    setState(() {
      _tabs.removeAt(index);
      if (_tabs.isEmpty) {
        _activeTabIndex = 0;
        _section = AppSection.home;
      } else if (_activeTabIndex >= _tabs.length) {
        _activeTabIndex = _tabs.length - 1;
      }
    });
  }

  Future<void> _showGoToPageDialog() async {
    final tab = _activeTab;
    if (tab == null) return;
    final controller = TextEditingController(text: '${tab.currentPage}');
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sayfaya Git'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: '1 - ${tab.pageCount}',
            suffixText: '/ ${tab.pageCount}',
          ),
          onSubmitted: (v) => Navigator.pop(ctx, int.tryParse(v.trim())),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, int.tryParse(controller.text.trim())),
            child: const Text('Git'),
          ),
        ],
      ),
    );
    if (result != null) {
      _jumpToPage(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(),
            Expanded(
              child: Row(
                children: [
                  if (_sidebarOpen) _buildSidebar(),
                  if (_verticalTabs && _tabs.isNotEmpty) _buildVerticalTabStrip(),
                  Expanded(child: _buildMainSection()),
                ],
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: _section == AppSection.reader
          ? null
          : FloatingActionButton(
              onPressed: _showAddMenuSheet,
              child: const Icon(Icons.add),
            ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE3E6EC))),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Kenar Çubuğu',
            icon: const Icon(Icons.side_navigation_outlined),
            onPressed: () => setState(() => _sidebarOpen = !_sidebarOpen),
          ),
          const Text(
            'mpdf',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(width: 12),
          _pillNav('Home', AppSection.home),
          _pillNav('Tools', AppSection.tools),
          _pillNav('My Files', AppSection.myFiles),
          if (_tabs.isNotEmpty) _pillNav('Open (${_tabs.length})', AppSection.reader),
          const Spacer(),
          if (_section == AppSection.reader) ...[
            IconButton(
              tooltip: _axis == ReadingAxis.vertical ? 'Yatay Sayfa Modu' : 'Dikey Kaydırma Modu',
              icon: Icon(
                _axis == ReadingAxis.vertical ? Icons.swap_horiz : Icons.swap_vert,
              ),
              onPressed: () {
                setState(() {
                  _axis = _axis == ReadingAxis.vertical
                      ? ReadingAxis.horizontal
                      : ReadingAxis.vertical;
                });
                _triggerScrubber();
              },
            ),
            IconButton(
              tooltip: _verticalTabs ? 'Yatay Sekmeler' : 'Dikey Sekmeler',
              icon: Icon(_verticalTabs ? Icons.view_day : Icons.view_week_outlined),
              onPressed: () => setState(() => _verticalTabs = !_verticalTabs),
            ),
            FilterChip(
              label: const Text('Annotate'),
              selected: _annotateMode,
              onSelected: (v) => setState(() => _annotateMode = v),
            ),
            const SizedBox(width: 6),
            IconButton(
              tooltip: 'Outlines',
              icon: Icon(
                Icons.format_list_bulleted,
                color: _inspector == RightInspectorMode.outlines
                    ? const Color(0xFF1D6FEB)
                    : null,
              ),
              onPressed: () => setState(() {
                _inspector = _inspector == RightInspectorMode.outlines
                    ? RightInspectorMode.none
                    : RightInspectorMode.outlines;
              }),
            ),
            IconButton(
              tooltip: 'Search',
              icon: Icon(
                Icons.search,
                color: _inspector == RightInspectorMode.search
                    ? const Color(0xFF1D6FEB)
                    : null,
              ),
              onPressed: () => setState(() {
                _inspector = _inspector == RightInspectorMode.search
                    ? RightInspectorMode.none
                    : RightInspectorMode.search;
              }),
            ),
            FilledButton.tonalIcon(
              onPressed: () => setState(() => _workspaceOpen = !_workspaceOpen),
              icon: Icon(_workspaceOpen ? Icons.close_fullscreen : Icons.dashboard_customize_outlined),
              label: Text(_workspaceOpen ? 'Workspace Kapat' : 'Workspace'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _pillNav(String label, AppSection section) {
    final active = _section == section;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: active,
        onSelected: (_) => setState(() => _section = section),
      ),
    );
  }

  Widget _buildSidebar() {
    return Container(
      width: 220,
      decoration: const BoxDecoration(
        color: Color(0xFFF9FAFC),
        border: Border(right: BorderSide(color: Color(0xFFE3E6EC))),
      ),
      child: ListView(
        padding: const EdgeInsets.all(10),
        children: [
          _sideTile(Icons.home_outlined, 'Home', AppSection.home),
          _sideTile(Icons.build_outlined, 'Tools', AppSection.tools),
          _sideTile(Icons.folder_outlined, 'My Files', AppSection.myFiles),
          const Divider(height: 20),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Text('OPEN PDFS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
          ),
          for (int i = 0; i < _tabs.length; i++)
            ListTile(
              dense: true,
              selected: _section == AppSection.reader && i == _activeTabIndex,
              leading: const Icon(Icons.picture_as_pdf, size: 18, color: Color(0xFFD93829)),
              title: Text(_tabs[i].title, overflow: TextOverflow.ellipsis),
              trailing: IconButton(
                icon: const Icon(Icons.close, size: 16),
                onPressed: () => _closeTab(i),
              ),
              onTap: () => setState(() {
                _activeTabIndex = i;
                _section = AppSection.reader;
              }),
            ),
        ],
      ),
    );
  }

  Widget _sideTile(IconData icon, String title, AppSection section) {
    return ListTile(
      dense: true,
      selected: _section == section,
      leading: Icon(icon, size: 20),
      title: Text(title),
      onTap: () => setState(() => _section = section),
    );
  }

  Widget _buildVerticalTabStrip() {
    return Container(
      width: 58,
      decoration: const BoxDecoration(
        color: Color(0xFFEEF1F6),
        border: Border(right: BorderSide(color: Color(0xFFDCE1EA))),
      ),
      child: Column(
        children: [
          IconButton(
            tooltip: 'PDF Ekle',
            icon: const Icon(Icons.add),
            onPressed: _pickPdfFiles,
          ),
          Expanded(
            child: ListView.builder(
              itemCount: _tabs.length,
              itemBuilder: (context, i) {
                final active = i == _activeTabIndex;
                return Container(
                  margin: const EdgeInsets.symmetric(vertical: 3, horizontal: 6),
                  decoration: BoxDecoration(
                    color: active ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: IconButton(
                    tooltip: _tabs[i].title,
                    icon: Icon(
                      Icons.description,
                      color: active ? const Color(0xFF1D6FEB) : Colors.black54,
                    ),
                    onPressed: () => setState(() {
                      _activeTabIndex = i;
                      _section = AppSection.reader;
                    }),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainSection() {
    switch (_section) {
      case AppSection.home:
        return _buildHomeSection();
      case AppSection.tools:
        return _buildToolsSection();
      case AppSection.myFiles:
        return _buildMyFilesSection();
      case AppSection.reader:
        return _buildReaderWorkspace();
    }
  }

  Widget _buildHomeSection() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Home', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: const Color(0xFFEAF2FF),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              const Icon(Icons.picture_as_pdf_outlined, size: 36, color: Color(0xFF1D6FEB)),
              const SizedBox(width: 16),
              const Expanded(
                child: Text(
                  'Cihazındaki PDF belgelerini aç, sekmeler arasında gez ve Workspace tuvaline alıntı topla.',
                ),
              ),
              FilledButton(
                onPressed: _pickPdfFiles,
                child: const Text('Open Files'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const Text('Tools for you', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _toolCard('Annotate', Icons.edit_note),
            _toolCard('Convert to PDF', Icons.transform),
            _toolCard('Fill & Sign', Icons.draw),
            _toolCard('Edit PDF', Icons.text_fields),
            _toolCard('Workspace', Icons.dashboard_customize),
          ],
        ),
        const SizedBox(height: 22),
        const Text('Recents', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        SizedBox(
          height: 132,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _tabs.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final doc = _tabs[i];
              return InkWell(
                onTap: () => setState(() {
                  _activeTabIndex = i;
                  _section = AppSection.reader;
                }),
                child: Container(
                  width: 118,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE3E6EC)),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.picture_as_pdf, size: 34, color: Color(0xFFD93829)),
                      const SizedBox(height: 8),
                      Text(
                        doc.title,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _toolCard(String label, IconData icon) {
    return InkWell(
      onTap: () {
        if (_tabs.isEmpty) {
          _pickPdfFiles();
          return;
        }
        setState(() {
          _section = AppSection.reader;
          _annotateMode = label == 'Annotate';
          if (label == 'Workspace') _workspaceOpen = true;
        });
      },
      child: Container(
        width: 156,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE3E6EC)),
        ),
        child: Column(
          children: [
            Icon(icon, size: 28, color: const Color(0xFF1D6FEB)),
            const SizedBox(height: 8),
            Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  Widget _buildToolsSection() => _buildHomeSection();

  Widget _buildMyFilesSection() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            const Text('My Files', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
            const Spacer(),
            FilledButton.icon(
              onPressed: _pickPdfFiles,
              icon: const Icon(Icons.add),
              label: const Text('PDF Ekle'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (int i = 0; i < _tabs.length; i++)
          Card(
            child: ListTile(
              leading: const Icon(Icons.picture_as_pdf, color: Color(0xFFD93829)),
              title: Text(_tabs[i].title),
              subtitle: Text('${_tabs[i].pageCount} sayfa • ${_tabs[i].path}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => setState(() {
                _activeTabIndex = i;
                _section = AppSection.reader;
              }),
            ),
          ),
      ],
    );
  }

  Widget _buildReaderWorkspace() {
    final tab = _activeTab;
    if (tab == null) {
      return Center(
        child: FilledButton.icon(
          onPressed: _pickPdfFiles,
          icon: const Icon(Icons.folder_open),
          label: const Text('PDF Seç'),
        ),
      );
    }

    return Column(
      children: [
        if (!_verticalTabs) _buildHorizontalTabStrip(),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final inspectorWidth = _inspector == RightInspectorMode.none ? 0.0 : 280.0;
              final availableWidth = math.max(200.0, constraints.maxWidth - inspectorWidth);
              final workspaceWidth =
                  _workspaceOpen ? (availableWidth * _workspaceRatio).clamp(220.0, availableWidth - 260.0) : 0.0;

              return Row(
                children: [
                  Expanded(child: _buildPdfViewport(tab)),
                  if (_workspaceOpen) ...[
                    MouseRegion(
                      cursor: SystemMouseCursors.resizeColumn,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragUpdate: (d) {
                          setState(() {
                            _workspaceRatio = (_workspaceRatio - d.delta.dx / availableWidth)
                                .clamp(0.22, 0.65);
                          });
                        },
                        child: Container(width: 6, color: const Color(0xFFDCE1EA)),
                      ),
                    ),
                    SizedBox(width: workspaceWidth, child: _buildWorkspaceCanvas(tab)),
                  ],
                  if (_inspector != RightInspectorMode.none)
                    SizedBox(width: inspectorWidth, child: _buildInspectorPanel(tab)),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHorizontalTabStrip() {
    return Container(
      height: 40,
      decoration: const BoxDecoration(
        color: Color(0xFFEEF1F6),
        border: Border(bottom: BorderSide(color: Color(0xFFDCE1EA))),
      ),
      child: Row(
        children: [
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _tabs.length,
              itemBuilder: (context, i) {
                final active = i == _activeTabIndex;
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
                  padding: const EdgeInsets.only(left: 12, right: 4),
                  decoration: BoxDecoration(
                    color: active ? Colors.white : const Color(0xFFE4E8EF),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: () => setState(() => _activeTabIndex = i),
                        child: Text(
                          _tabs[i].title,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => _closeTab(i),
                        child: const Icon(Icons.close, size: 15),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          IconButton(
            tooltip: 'PDF Ekle',
            icon: const Icon(Icons.add, size: 20),
            onPressed: _pickPdfFiles,
          ),
        ],
      ),
    );
  }

  Widget _buildPdfViewport(PdfDocumentTab tab) {
    final progress = (tab.currentPage - 1) / math.max(1, tab.pageCount - 1);

    return GestureDetector(
      onVerticalDragStart: (_) => _triggerScrubber(),
      onHorizontalDragStart: (_) => _triggerScrubber(),
      onVerticalDragUpdate: (d) {
        _triggerScrubber();
        if (_axis == ReadingAxis.vertical && d.primaryDelta != null) {
          final step = (d.primaryDelta! < 0) ? 1 : -1;
          _jumpToPage(tab.currentPage + step, recordHistory: false);
        }
      },
      onHorizontalDragUpdate: (d) {
        _triggerScrubber();
        if (_axis == ReadingAxis.horizontal && d.primaryDelta != null) {
          final step = (d.primaryDelta! < 0) ? 1 : -1;
          _jumpToPage(tab.currentPage + step, recordHistory: false);
        }
      },
      child: Stack(
        children: [
          Container(
            color: const Color(0xFFECEFF4),
            padding: const EdgeInsets.all(20),
            child: Center(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 780),
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: const [
                    BoxShadow(color: Colors.black12, blurRadius: 16, offset: Offset(0, 6)),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          tab.title,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                        ),
                        const Spacer(),
                        Text(
                          _axis == ReadingAxis.vertical ? 'Dikey Mod' : 'Yatay Mod',
                          style: const TextStyle(color: Colors.black54, fontSize: 12),
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    Text(
                      'Sayfa ${tab.currentPage} / ${tab.pageCount}',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'PDF raster motoru (pdfrx/pdfx) bir sonraki adımda bu katmana bağlanacak. '
                      'Şu an sekme yönetimi, Go to Page, Back to p. XX, Workspace bölünmesi '
                      've 3 saniyede kaybolan yönlü scrubber aktif.',
                    ),
                    const Spacer(),
                    Align(
                      alignment: Alignment.bottomRight,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          setState(() {
                            _workspaceOpen = true;
                            _excerpts.add(
                              WorkspaceExcerpt(
                                id: '${DateTime.now().microsecondsSinceEpoch}',
                                docTitle: tab.title,
                                page: tab.currentPage,
                                text: '${tab.title} • Sayfa ${tab.currentPage} alıntısı',
                                position: Offset(
                                  24 + (_excerpts.length * 18) % 140,
                                  24 + (_excerpts.length * 24) % 160,
                                ),
                                color: const Color(0xFFDFF2FF),
                              ),
                            );
                          });
                        },
                        icon: const Icon(Icons.post_add),
                        label: const Text('Workspace\'e Gönder'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Yüzen Annotation Kapsülü
          if (_annotateMode)
            Positioned(
              right: 16,
              top: 64,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 12)],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Icon(Icons.near_me_outlined, size: 20),
                    SizedBox(height: 10),
                    Icon(Icons.highlight, size: 20, color: Color(0xFFE0A800)),
                    SizedBox(height: 10),
                    Icon(Icons.format_underlined, size: 20),
                    SizedBox(height: 10),
                    Icon(Icons.text_fields, size: 20),
                    SizedBox(height: 10),
                    Icon(Icons.auto_fix_normal, size: 20),
                  ],
                ),
              ),
            ),

          // 3 sn sonra kaybolan dikey / yatay scrubber
          AnimatedOpacity(
            opacity: _scrubberVisible ? 1 : 0,
            duration: const Duration(milliseconds: 220),
            child: IgnorePointer(
              ignoring: !_scrubberVisible,
              child: _axis == ReadingAxis.vertical
                  ? Positioned(
                      right: 6,
                      top: 28,
                      bottom: 72,
                      child: _buildVerticalScrubber(tab, progress),
                    )
                  : Positioned(
                      left: 28,
                      right: 140,
                      bottom: 18,
                      child: _buildHorizontalScrubber(tab, progress),
                    ),
            ),
          ),

          // Sol alt: Back to p. XX
          if (tab.history.isNotEmpty)
            Positioned(
              left: 16,
              bottom: 16,
              child: ElevatedButton.icon(
                onPressed: _goBackInHistory,
                icon: const Icon(Icons.arrow_back, size: 16),
                label: Text('Back to p. ${tab.history.last}'),
              ),
            ),

          // Sağ alt: Tıklanabilir X of Y sayfa göstergesi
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

  Widget _buildVerticalScrubber(PdfDocumentTab tab, double progress) {
    return LayoutBuilder(
      builder: (context, c) {
        return GestureDetector(
          onVerticalDragStart: (_) {
            _isDraggingScrubber = true;
            _triggerScrubber();
          },
          onVerticalDragUpdate: (d) {
            final p = (d.localPosition.dy / math.max(1.0, c.maxHeight)).clamp(0.0, 1.0);
            _jumpToPage((p * (tab.pageCount - 1)).round() + 1, recordHistory: false);
          },
          onVerticalDragEnd: (_) {
            _isDraggingScrubber = false;
            _triggerScrubber();
          },
          child: SizedBox(
            width: 26,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 4,
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Positioned(
                  top: (c.maxHeight - 24) * progress,
                  child: Container(
                    width: 20,
                    height: 24,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1D6FEB),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHorizontalScrubber(PdfDocumentTab tab, double progress) {
    return LayoutBuilder(
      builder: (context, c) {
        return GestureDetector(
          onHorizontalDragStart: (_) {
            _isDraggingScrubber = true;
            _triggerScrubber();
          },
          onHorizontalDragUpdate: (d) {
            final p = (d.localPosition.dx / math.max(1.0, c.maxWidth)).clamp(0.0, 1.0);
            _jumpToPage((p * (tab.pageCount - 1)).round() + 1, recordHistory: false);
          },
          onHorizontalDragEnd: (_) {
            _isDraggingScrubber = false;
            _triggerScrubber();
          },
          child: SizedBox(
            height: 26,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Positioned(
                  left: (c.maxWidth - 24) * progress,
                  child: Container(
                    width: 24,
                    height: 20,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1D6FEB),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildWorkspaceCanvas(PdfDocumentTab tab) {
    return Container(
      color: const Color(0xFFF3F5F9),
      child: Column(
        children: [
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            color: Colors.white,
            child: Row(
              children: [
                const Icon(Icons.dashboard_customize_outlined, size: 18),
                const SizedBox(width: 8),
                const Text('Workspace', style: TextStyle(fontWeight: FontWeight.w600)),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => setState(() => _workspaceOpen = false),
                ),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                for (final ex in _excerpts)
                  Positioned(
                    left: ex.position.dx,
                    top: ex.position.dy,
                    child: GestureDetector(
                      onPanUpdate: (d) => setState(() => ex.position += d.delta),
                      child: Container(
                        width: 210,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: ex.color,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8)],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${ex.docTitle} • p.${ex.page}',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(ex.text, style: const TextStyle(fontSize: 12)),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInspectorPanel(PdfDocumentTab tab) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(left: BorderSide(color: Color(0xFFE3E6EC))),
      ),
      child: _inspector == RightInspectorMode.outlines
          ? ListView(
              padding: const EdgeInsets.all(12),
              children: [
                const Text('Outlines', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 8),
                for (final chapter in _core.outlineChapters(tab.title))
                  ListTile(
                    dense: true,
                    title: Text(chapter),
                    onTap: () => _jumpToPage(math.min(tab.pageCount, tab.currentPage + 10)),
                  ),
              ],
            )
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                const Text('Search', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 8),
                TextField(
                  controller: _searchController,
                  decoration: const InputDecoration(
                    hintText: 'Doküman içinde ara...',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (v) {
                    if (v.trim().isNotEmpty && !_recentSearches.contains(v.trim())) {
                      setState(() => _recentSearches.insert(0, v.trim()));
                    }
                  },
                ),
                const SizedBox(height: 12),
                if (_searchController.text.trim().isEmpty) ...[
                  const Text('Recent Searches', style: TextStyle(fontSize: 12, color: Colors.black54)),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final r in _recentSearches)
                        ActionChip(
                          label: Text(r),
                          onPressed: () => setState(() => _searchController.text = r),
                        ),
                    ],
                  ),
                ] else
                  for (final hit in _core.search(_searchController.text, tab.pageCount))
                    ListTile(
                      dense: true,
                      title: Text('Sayfa ${hit.$1}'),
                      subtitle: Text(hit.$2),
                      onTap: () => _jumpToPage(hit.$1),
                    ),
              ],
            ),
    );
  }

  void _showAddMenuSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.folder_open),
              title: const Text('Files (PDF Seç)'),
              onTap: () {
                Navigator.pop(ctx);
                _pickPdfFiles();
              },
            ),
            ListTile(
              leading: const Icon(Icons.note_add_outlined),
              title: const Text('Workspace\'e Yeni Not Kartı'),
              onTap: () {
                Navigator.pop(ctx);
                setState(() {
                  _workspaceOpen = true;
                  _section = AppSection.reader;
                  _excerpts.add(
                    WorkspaceExcerpt(
                      id: '${DateTime.now().microsecondsSinceEpoch}',
                      docTitle: 'Note',
                      page: _activeTab?.currentPage ?? 1,
                      text: 'Yeni çalışma notu',
                      position: const Offset(40, 40),
                      color: const Color(0xFFFFF3B0),
                    ),
                  );
                });
              },
            ),
          ],
        ),
      ),
    );
  }
}
