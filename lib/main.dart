import 'package:flutter/material.dart';

void main() {
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: ModularPdfWorkspace(),
  ));
}

enum PanelSide { left, right }
enum SideTabModule { toc, search, links }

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

  final List<String> openDocs = [
    'A320_FCOM_Vol1.pdf',
    'QRH_Abnormal_Procedures.pdf',
    'OM-A_Rev24.pdf',
  ];
  int activeDocIndex = 0;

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
    activeDocIndex = index;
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
          const VerticalDivider(width: 8, indent: 8, endIndent: 8),
          if (!layout.isVerticalTabs)
            Expanded(
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: layout.openDocs.length,
                itemBuilder: (context, index) {
                  final isActive = index == layout.activeDocIndex;
                  return InkWell(
                    onTap: () => layout.selectDoc(index),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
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
                      child: Text(
                        layout.openDocs[index],
                        style: TextStyle(
                          fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                          fontSize: 13,
                        ),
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
          _buildPanelHeader('Açık Dokümanlar', showSwap: true),
          Expanded(
            child: ListView.builder(
              itemCount: layout.openDocs.length,
              itemBuilder: (context, index) {
                final isActive = index == layout.activeDocIndex;
                return ListTile(
                  dense: true,
                  selected: isActive,
                  leading: const Icon(Icons.picture_as_pdf, size: 18),
                  title: Text(
                    layout.openDocs[index],
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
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

  Widget _buildPanelHeader(String title, {bool showSwap = false}) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      color: Colors.grey.shade200,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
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
    return Container(
      color: Colors.white,
      child: Center(
        child: Text(
          'Aktif PDF:\n${layout.openDocs[layout.activeDocIndex]}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15, color: Colors.black54),
        ),
      ),
    );
  }
}
