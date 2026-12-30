import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';

void main() {
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: ModularPdfWorkspace(),
  ));
}

enum PanelSide { left, right }
enum SideTabModule { toc, search, links }

class PdfDocItem {
  final String name;
  final String? path;

  PdfDocItem({required this.name, this.path});
}

class WorkspaceLayoutState extends ChangeNotifier {
  bool _isVerticalTabs = false;
  PanelSide _tabsPanelSide = PanelSide.left;
  PanelSide _toolPanelSide = PanelSide.right;
  bool _isToolPanelOpen = true;
  SideTabModule _activeToolModule = SideTabModule.toc;

  double _leftPanelWidth = 220.0;
  double _rightPanelWidth = 240.0;

  bool get isVerticalTabs => _isVerticalTabs;
  PanelSide get tabsPanelSide => _tabsPanelSide;
  PanelSide get toolPanelSide => _toolPanelSide;
  bool get isToolPanelOpen => _isToolPanelOpen;
  SideTabModule get activeToolModule => _activeToolModule;
  double get leftPanelWidth => _leftPanelWidth;
  double get rightPanelWidth => _rightPanelWidth;

  final List<PdfDocItem> openDocs = [
  ];
  int activeDocIndex = 0;

  PdfDocItem? get activeDoc =>
      openDocs.isEmpty ? null : openDocs[activeDocIndex.clamp(0, openDocs.length - 1)];

  void toggleVerticalTabs() {
    _isVerticalTabs = !_isVerticalTabs;
    notifyListeners();
  }

  void swapPanels() {
    final temp = _tabsPanelSide;
    _tabsPanelSide = _toolPanelSide;
    _toolPanelSide = temp;
    notifyListeners();
  }

  void selectToolModule(SideTabModule module) {
    if (_isToolPanelOpen && _activeToolModule == module) {
      _isToolPanelOpen = false;
    } else {
      _activeToolModule = module;
      _isToolPanelOpen = true;
    }
    notifyListeners();
  }

  void selectDoc(int index) {
    if (index >= 0 && index < openDocs.length) {
      activeDocIndex = index;
      notifyListeners();
    }
  }

  void addDoc(PdfDocItem doc) {
    openDocs.add(doc);
    activeDocIndex = openDocs.length - 1;
    notifyListeners();
  }

  void closeDoc(int index) {
    if (index < 0 || index >= openDocs.length) return;
    openDocs.removeAt(index);
    if (openDocs.isEmpty) {
      activeDocIndex = 0;
    } else if (activeDocIndex >= openDocs.length) {
      activeDocIndex = openDocs.length - 1;
    } else if (index < activeDocIndex) {
      activeDocIndex--;
    }
    notifyListeners();
  }

  void updatePanelWidth(PanelSide side, double delta) {
    if (side == PanelSide.left) {
      _leftPanelWidth = (_leftPanelWidth + delta).clamp(150.0, 420.0);
    } else {
      _rightPanelWidth = (_rightPanelWidth - delta).clamp(150.0, 420.0);
    }
    notifyListeners();
  }
}

class ModularPdfWorkspace extends StatefulWidget {
  const ModularPdfWorkspace({super.key});

  @override
  State<ModularPdfWorkspace> createState() => _ModularPdfWorkspaceState();
}

class _ModularPdfWorkspaceState extends State<ModularPdfWorkspace> {
  final WorkspaceLayoutState layout = WorkspaceLayoutState();

  Future<void> _pickPdfFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        layout.addDoc(PdfDocItem(name: file.name, path: file.path));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Dosya seçilemedi: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: layout,
      builder: (context, _) {
        Widget? leftPanelContent = _buildPanelForSide(PanelSide.left);
        Widget? rightPanelContent = _buildPanelForSide(PanelSide.right);

        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                _buildTopHeader(),
                Expanded(
                  child: Row(
                    children: [
                      if (leftPanelContent != null) ...[
                        SizedBox(width: layout.leftPanelWidth, child: leftPanelContent),
                        _buildSplitter(PanelSide.left),
                      ],
                      Expanded(child: _buildPdfCanvas()),
                      if (rightPanelContent != null) ...[
                        _buildSplitter(PanelSide.right),
                        SizedBox(width: layout.rightPanelWidth, child: rightPanelContent),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget? _buildPanelForSide(PanelSide side) {
    if (layout.isVerticalTabs && layout.tabsPanelSide == side) {
      return _buildVerticalTabsPanel();
    }
    if (layout.isToolPanelOpen && layout.toolPanelSide == side) {
      return _buildToolPanel();
    }
    return null;
  }

  Widget _buildTopHeader() {
    return Container(
      height: 44,
      color: Colors.grey.shade200,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        children: [
          Tooltip(
            message: layout.isVerticalTabs ? 'Üst Sekmelere Dön' : 'Sekmeleri Yan Panele Al',
            child: IconButton(
              icon: Icon(
                layout.isVerticalTabs ? Icons.view_agenda_outlined : Icons.vertical_split_outlined,
                size: 20,
              ),
              onPressed: layout.toggleVerticalTabs,
            ),
          ),
          Tooltip(
            message: 'PDF Dosyası Aç',
            child: IconButton(
              icon: const Icon(Icons.add, size: 22),
              onPressed: _pickPdfFile,
            ),
          ),
          const VerticalDivider(width: 8, indent: 8, endIndent: 8),
          if (!layout.isVerticalTabs)
            Expanded(
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: layout.openDocs.length,
                itemBuilder: (context, index) {
                  final isActive = index == layout.activeDocIndex;
                  final doc = layout.openDocs[index];
                  return InkWell(
                    onTap: () => layout.selectDoc(index),
                    child: Container(
                      padding: const EdgeInsets.only(left: 12, right: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isActive ? Colors.white : Colors.transparent,
                        border: Border(
                          bottom: BorderSide(
                            color: isActive ? Colors.blue : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            doc.name,
                            style: TextStyle(
                              fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(width: 6),
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => layout.closeDoc(index),
                            child: const Padding(
                              padding: EdgeInsets.all(2),
                              child: Icon(Icons.close, size: 15, color: Colors.black54),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            )
          else
            const Expanded(child: SizedBox()),
          IconButton(
            icon: const Icon(Icons.toc, size: 20),
            tooltip: 'İçindekiler',
            onPressed: () => layout.selectToolModule(SideTabModule.toc),
          ),
          IconButton(
            icon: const Icon(Icons.search, size: 20),
            tooltip: 'Akıllı Arama',
            onPressed: () => layout.selectToolModule(SideTabModule.search),
          ),
          IconButton(
            icon: const Icon(Icons.link, size: 20),
            tooltip: 'Çapraz Köprüler',
            onPressed: () => layout.selectToolModule(SideTabModule.links),
          ),
        ],
      ),
    );
  }

  Widget _buildVerticalTabsPanel() {
    return Container(
      color: Colors.grey.shade100,
      child: Column(
        children: [
          _buildPanelHeader('Açık Dokümanlar', showSwap: true, showAdd: true),
          Expanded(
            child: ListView.builder(
              itemCount: layout.openDocs.length,
              itemBuilder: (context, index) {
                final isActive = index == layout.activeDocIndex;
                final doc = layout.openDocs[index];
                return ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.only(left: 10, right: 4),
                  selected: isActive,
                  leading: const Icon(Icons.picture_as_pdf, size: 18),
                  title: Text(
                    doc.name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.close, size: 16),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    tooltip: 'Sekmeyi Kapat',
                    onPressed: () => layout.closeDoc(index),
                  ),
                  onTap: () => layout.selectDoc(index),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolPanel() {
    final titles = {
      SideTabModule.toc: 'İçindekiler',
      SideTabModule.search: 'Akıllı Arama',
      SideTabModule.links: 'Çapraz Köprüler',
    };

    return Container(
      color: Colors.grey.shade50,
      child: Column(
        children: [
          _buildPanelHeader(titles[layout.activeToolModule]!, showSwap: true),
          Expanded(
            child: Center(
              child: Text(
                '${titles[layout.activeToolModule]} modülü\n(Rust çekirdeğine bağlanacak)',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPanelHeader(String title, {bool showSwap = false, bool showAdd = false}) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      color: Colors.grey.shade200,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              title,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showAdd)
                IconButton(
                  icon: const Icon(Icons.add, size: 18),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: 'PDF Ekle',
                  onPressed: _pickPdfFile,
                ),
              if (showAdd && showSwap) const SizedBox(width: 8),
              if (showSwap)
                IconButton(
                  icon: const Icon(Icons.swap_horiz, size: 18),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: 'Paneli Karşıya Taşı',
                  onPressed: layout.swapPanels,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSplitter(PanelSide side) {
    return GestureDetector(
      onHorizontalDragUpdate: (details) => layout.updatePanelWidth(side, details.delta.dx),
      child: Container(
        width: 6,
        color: Colors.grey.shade300,
      ),
    );
  }

  Widget _buildPdfCanvas() {
    final doc = layout.activeDoc;
    if (doc == null) {
      return Container(
        color: Colors.white,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.folder_open, size: 48, color: Colors.black38),
              const SizedBox(height: 12),
              const Text(
                'Açık PDF yok',
                style: TextStyle(fontSize: 16, color: Colors.black54),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _pickPdfFile,
                icon: const Icon(Icons.add),
                label: const Text('Dosya Seç'),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      color: Colors.white,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.picture_as_pdf, size: 42, color: Colors.redAccent),
              const SizedBox(height: 10),
              Text(
                doc.name,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                doc.path ?? '(Örnek doküman)',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: Colors.black45),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
