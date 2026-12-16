import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const SwiftCounterApp());
}

class SwiftCounterApp extends StatelessWidget {
  const SwiftCounterApp({super.key});

  @override
  Widget build(BuildContext context) {
    const primary = Color(0xFF2563EB);
    return MaterialApp(
      title: 'SwiftCounter',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: primary),
        scaffoldBackgroundColor: const Color(0xFFF7F7F5),
        useMaterial3: true,
      ),
      home: const PilotHome(),
    );
  }
}

class CatalogItem {
  const CatalogItem({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
    required this.icon,
    this.available = true,
  });

  final String id;
  final String name;
  final String category;
  final int price;
  final IconData icon;
  final bool available;
}

class CartLine {
  const CartLine({required this.item, required this.quantity});

  final CatalogItem item;
  final int quantity;
  int get total => item.price * quantity;

  CartLine copyWith({int? quantity}) =>
      CartLine(item: item, quantity: quantity ?? this.quantity);
}

class SaleReceipt {
  const SaleReceipt({
    required this.number,
    required this.createdAt,
    required this.lines,
    required this.total,
    required this.paymentMethod,
    required this.syncState,
  });

  final String number;
  final DateTime createdAt;
  final List<CartLine> lines;
  final int total;
  final String paymentMethod;
  final String syncState;
}

class PilotHome extends StatefulWidget {
  const PilotHome({super.key});

  @override
  State<PilotHome> createState() => _PilotHomeState();
}

class _PilotHomeState extends State<PilotHome> {
  static const catalog = <CatalogItem>[
    CatalogItem(
      id: 'coffee',
      name: 'Coffee',
      category: 'Drinks',
      price: 350,
      icon: Icons.coffee_outlined,
    ),
    CatalogItem(
      id: 'notebook',
      name: 'Notebook',
      category: 'Stationery',
      price: 600,
      icon: Icons.menu_book_outlined,
    ),
    CatalogItem(
      id: 'canvas',
      name: 'Canvas Tote',
      category: 'Goods',
      price: 1200,
      icon: Icons.shopping_bag_outlined,
    ),
    CatalogItem(
      id: 'consult',
      name: 'Consultation',
      category: 'Services',
      price: 2500,
      icon: Icons.support_agent_outlined,
    ),
    CatalogItem(
      id: 'water',
      name: 'Water Bottle',
      category: 'Drinks',
      price: 100,
      icon: Icons.water_drop_outlined,
    ),
    CatalogItem(
      id: 'gift',
      name: 'Gift Wrap',
      category: 'Services',
      price: 200,
      icon: Icons.card_giftcard_outlined,
    ),
    CatalogItem(
      id: 'mug',
      name: 'Ceramic Mug',
      category: 'Goods',
      price: 900,
      icon: Icons.local_cafe_outlined,
    ),
    CatalogItem(
      id: 'soldout',
      name: 'Limited Item',
      category: 'Goods',
      price: 750,
      icon: Icons.inventory_2_outlined,
      available: false,
    ),
  ];

  final Map<String, CartLine> _cart = {};
  final List<SaleReceipt> _receipts = [];
  final TextEditingController _searchController = TextEditingController();
  int _tab = 0;
  String _category = 'All';
  bool _online = true;
  int _receiptSequence = 1;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  int get _subtotal =>
      _cart.values.fold(0, (total, line) => total + line.total);
  int get _tax => (_subtotal * 0.1).round();
  int get _total => _subtotal + _tax;
  int get _itemCount =>
      _cart.values.fold(0, (total, line) => total + line.quantity);
  List<String> get _categories => [
    'All',
    ...{for (final item in catalog) item.category},
  ];

  void _add(CatalogItem item) {
    if (!item.available) return;
    setState(() {
      final current = _cart[item.id];
      _cart[item.id] = CartLine(
        item: item,
        quantity: (current?.quantity ?? 0) + 1,
      );
    });
  }

  void _changeQuantity(CartLine line, int adjustment) {
    final next = line.quantity + adjustment;
    setState(() {
      if (next <= 0) {
        _cart.remove(line.item.id);
      } else {
        _cart[line.item.id] = line.copyWith(quantity: next);
      }
    });
  }

  void _removeLine(CartLine line) {
    setState(() => _cart.remove(line.item.id));
  }

  void _completeSale(String method) {
    if (_cart.isEmpty) return;
    final receipt = SaleReceipt(
      number: 'SC-01-${_receiptSequence.toString().padLeft(4, '0')}',
      createdAt: DateTime.now(),
      lines: _cart.values.toList(growable: false),
      total: _total,
      paymentMethod: method,
      syncState: _online ? 'Synced' : 'Pending sync',
    );
    setState(() {
      _receipts.insert(0, receipt);
      _receiptSequence++;
      _cart.clear();
    });
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(
          Icons.check_circle_rounded,
          color: Color(0xFF15803D),
          size: 48,
        ),
        title: const Text('Sale complete'),
        content: Text(
          '${receipt.number}\n${money(receipt.total)} · ${receipt.syncState}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('New sale'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              _showReceipt(receipt);
            },
            child: const Text('View receipt'),
          ),
        ],
      ),
    );
  }

  void _showReceipt(SaleReceipt receipt) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Receipt ${receipt.number}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              '${receipt.createdAt.toLocal()}'.split('.').first,
              style: const TextStyle(color: Colors.black54),
            ),
            const Divider(height: 28),
            ...receipt.lines.map(
              (line) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('${line.quantity} × ${line.item.name}'),
                    ),
                    Text(money(line.total)),
                  ],
                ),
              ),
            ),
            const Divider(height: 28),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Total',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  money(receipt.total),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Paid by ${receipt.paymentMethod} · ${receipt.syncState}'),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () {},
              icon: const Icon(Icons.ios_share_outlined),
              label: const Text('Share receipt'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [_sellPage(), _salesPage(), _catalogPage(), _settingsPage()];
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('SwiftCounter', style: TextStyle(fontWeight: FontWeight.w800)),
            Text(
              'Pilot Store',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
            ),
          ],
        ),
        actions: [
          Semantics(
            label: 'Connection status',
            child: TextButton.icon(
              onPressed: () => setState(() => _online = !_online),
              icon: Icon(
                _online ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
                color: _online
                    ? const Color(0xFF15803D)
                    : const Color(0xFFB45309),
              ),
              label: Text(
                _online ? 'Online' : 'Offline',
                style: TextStyle(
                  color: _online
                      ? const Color(0xFF15803D)
                      : const Color(0xFFB45309),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(child: pages[_tab]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (value) => setState(() => _tab = value),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.point_of_sale_outlined),
            selectedIcon: Icon(Icons.point_of_sale),
            label: 'Sell',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Sales',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: 'Catalog',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  Widget _sellPage() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 850;
        final catalogView = _catalogGrid();
        final cartView = _cartPanel();
        return wide
            ? Row(
                children: [
                  Expanded(flex: 3, child: catalogView),
                  SizedBox(width: 360, child: cartView),
                ],
              )
            : Column(
                children: [
                  Expanded(child: catalogView),
                  _cartSummaryButton(),
                ],
              );
      },
    );
  }

  Widget _catalogGrid() {
    final query = _searchController.text.trim().toLowerCase();
    final visible = catalog
        .where(
          (item) =>
              (_category == 'All' || item.category == _category) &&
              (query.isEmpty || item.name.toLowerCase().contains(query)),
        )
        .toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Sell',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Search items',
              filled: true,
              border: OutlineInputBorder(borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final category = _categories[index];
                return ChoiceChip(
                  label: Text(category),
                  selected: _category == category,
                  onSelected: (_) => setState(() => _category = category),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 190,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.1,
              ),
              itemCount: visible.length,
              itemBuilder: (context, index) {
                final item = visible[index];
                return Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: item.available ? () => _add(item) : null,
                    child: Opacity(
                      opacity: item.available ? 1 : .45,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              backgroundColor: const Color(0xFFE0E7FF),
                              foregroundColor: const Color(0xFF3730A3),
                              child: Icon(item.icon),
                            ),
                            const Spacer(),
                            Text(
                              item.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              item.available
                                  ? money(item.price)
                                  : 'Unavailable',
                              style: TextStyle(
                                color: item.available
                                    ? const Color(0xFF2563EB)
                                    : Colors.black54,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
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

  Widget _cartSummaryButton() => Material(
    color: Colors.white,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: FilledButton(
        onPressed: _cart.isEmpty
            ? null
            : () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => StatefulBuilder(
                  builder: (context, setSheetState) => SafeArea(
                    child: _cartPanel(rebuildSheet: () => setSheetState(() {})),
                  ),
                ),
              ),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Row(
            children: [
              Text('Cart ($_itemCount)'),
              const Spacer(),
              Text(money(_total)),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _cartPanel({VoidCallback? rebuildSheet}) => Container(
    color: Colors.white,
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Current sale',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: _cart.isEmpty
              ? const Center(child: Text('Add items to begin a sale.'))
              : ListView.separated(
                  itemCount: _cart.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (context, index) {
                    final line = _cart.values.elementAt(index);
                    return Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                line.item.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                money(line.item.price),
                                style: const TextStyle(color: Colors.black54),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () {
                            _changeQuantity(line, -1);
                            rebuildSheet?.call();
                          },
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                        Text('${line.quantity}'),
                        IconButton(
                          onPressed: () {
                            _changeQuantity(line, 1);
                            rebuildSheet?.call();
                          },
                          icon: const Icon(Icons.add_circle_outline),
                        ),
                        IconButton(
                          tooltip: 'Remove ${line.item.name}',
                          onPressed: () {
                            _removeLine(line);
                            rebuildSheet?.call();
                          },
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    );
                  },
                ),
        ),
        const Divider(),
        _totalRow('Subtotal', _subtotal),
        _totalRow('Tax', _tax),
        _totalRow('Total', _total, prominent: true),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _cart.isEmpty ? null : _showPaymentSheet,
            icon: const Icon(Icons.payments_outlined),
            label: Text('Charge ${money(_total)}'),
          ),
        ),
      ],
    ),
  );

  Widget _totalRow(String label, int amount, {bool prominent = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontWeight: prominent ? FontWeight.w800 : FontWeight.normal,
                  fontSize: prominent ? 18 : 14,
                ),
              ),
            ),
            Text(
              money(amount),
              style: TextStyle(
                fontWeight: prominent ? FontWeight.w800 : FontWeight.normal,
                fontSize: prominent ? 18 : 14,
              ),
            ),
          ],
        ),
      );

  void _showPaymentSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 10, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Take payment',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text('Total ${money(_total)}'),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () {
                Navigator.pop(context);
                _completeSale('Cash');
              },
              child: const Text('Cash'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () {
                Navigator.pop(context);
                _completeSale('Card');
              },
              child: const Text('Card recorded externally'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _salesPage() => Padding(
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Sales',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          _online
              ? 'All local pilot sales are synced.'
              : '${_receipts.where((receipt) => receipt.syncState == 'Pending sync').length} sale(s) awaiting sync.',
        ),
        const SizedBox(height: 16),
        Expanded(
          child: _receipts.isEmpty
              ? const Center(child: Text('Completed sales will appear here.'))
              : ListView.separated(
                  itemCount: _receipts.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (context, index) {
                    final receipt = _receipts[index];
                    return ListTile(
                      onTap: () => _showReceipt(receipt),
                      leading: const CircleAvatar(
                        child: Icon(Icons.receipt_long_outlined),
                      ),
                      title: Text(receipt.number),
                      subtitle: Text(
                        '${receipt.paymentMethod} · ${receipt.syncState}',
                      ),
                      trailing: Text(
                        money(receipt.total),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    );
                  },
                ),
        ),
      ],
    ),
  );

  Widget _catalogPage() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Text(
        'Catalog',
        style: Theme.of(
          context,
        ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 8),
      const Text('Pilot catalog is stored locally.'),
      const SizedBox(height: 16),
      ...catalog.map(
        (item) => Card(
          child: ListTile(
            leading: Icon(item.icon),
            title: Text(item.name),
            subtitle: Text(item.category),
            trailing: Text(money(item.price)),
          ),
        ),
      ),
    ],
  );

  Widget _settingsPage() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Text(
        'Settings',
        style: Theme.of(
          context,
        ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 8),
      const Text('Pilot Store · PKR · 10% tax'),
      const SizedBox(height: 20),
      const ListTile(
        leading: Icon(Icons.cloud_queue_outlined),
        title: Text('Offline sales queue'),
        subtitle: Text(
          'Local receipt records are ready for the future sync service.',
        ),
      ),
      const ListTile(
        leading: Icon(Icons.receipt_outlined),
        title: Text('Receipt delivery'),
        subtitle: Text('Thermal printer integration will be added later.'),
      ),
    ],
  );
}

String money(int paisa) => 'Rs ${(paisa / 100).toStringAsFixed(2)}';
