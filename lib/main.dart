import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _buildCommit = String.fromEnvironment('BUILD_COMMIT');
const _buildDate = String.fromEnvironment('BUILD_DATE');

enum CurrencyFormat {
  pkr('Pakistani rupee', 'PKR', 'Rs'),
  usd('US dollar', 'USD', r'$'),
  gbp('British pound', 'GBP', '£'),
  eur('Euro', 'EUR', '€'),
  aud('Australian dollar', 'AUD', r'A$');

  const CurrencyFormat(this.label, this.code, this.symbol);

  final String label;
  final String code;
  final String symbol;

  String format(int minorUnits) =>
      '$symbol${symbol == 'Rs' ? ' ' : ''}${(minorUnits / 100).toStringAsFixed(2)}';
}

enum ItemBoxSize {
  small('Small', 'Show more items at once'),
  medium('Medium', 'Balanced for most counters'),
  large('Large', 'Make items easier to see and tap');

  const ItemBoxSize(this.label, this.description);

  final String label;
  final String description;

  double maxCrossAxisExtent(bool compact) => switch (this) {
    ItemBoxSize.small => compact ? 176 : 204,
    ItemBoxSize.medium => compact ? 216 : 248,
    ItemBoxSize.large => compact ? 268 : 320,
  };

  double childAspectRatio(bool compact) => switch (this) {
    ItemBoxSize.small => compact ? 1.00 : .98,
    ItemBoxSize.medium => compact ? .96 : .94,
    ItemBoxSize.large => compact ? .90 : .88,
  };

  double cardPadding(bool compact) => switch (this) {
    ItemBoxSize.small => compact ? 8 : 10,
    ItemBoxSize.medium => compact ? 10 : 12,
    ItemBoxSize.large => compact ? 12 : 16,
  };

  double imageHeight(bool compact) => switch (this) {
    ItemBoxSize.small => compact ? 56 : 80,
    ItemBoxSize.medium => compact ? 72 : 104,
    ItemBoxSize.large => compact ? 88 : 132,
  };

  double quantityControlExtent(bool compact) => switch (this) {
    ItemBoxSize.small => 48,
    ItemBoxSize.medium => 48,
    ItemBoxSize.large => compact ? 48 : 56,
  };

  double quantityIconSize(bool compact) => switch (this) {
    ItemBoxSize.small => 20,
    ItemBoxSize.medium => 24,
    ItemBoxSize.large => 28,
  };
}

class CurrencyScope extends InheritedWidget {
  const CurrencyScope({
    super.key,
    required this.currency,
    required super.child,
  });

  final CurrencyFormat currency;

  static CurrencyFormat of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CurrencyScope>()!.currency;

  @override
  bool updateShouldNotify(CurrencyScope oldWidget) =>
      currency != oldWidget.currency;
}

class ItemBoxSizeScope extends InheritedWidget {
  const ItemBoxSizeScope({super.key, required this.size, required super.child});

  final ItemBoxSize size;

  static ItemBoxSize of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ItemBoxSizeScope>()!.size;

  @override
  bool updateShouldNotify(ItemBoxSizeScope oldWidget) => size != oldWidget.size;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(SwiftCounterApp());
}

class SwiftCounterApp extends StatefulWidget {
  SwiftCounterApp({Key? key, this.home}) : super(key: key ?? _appKey);

  static final _appKey = GlobalKey<_SwiftCounterAppState>();

  final Widget? home;

  static Future<void> setThemeMode(ThemeMode mode) {
    final state = _appKey.currentState;
    if (state == null) return Future<void>.value();
    return state.setThemeMode(mode);
  }

  static CurrencyFormat get currency =>
      _appKey.currentState?._currency ?? CurrencyFormat.pkr;

  static Future<void> setCurrency(CurrencyFormat currency) {
    final state = _appKey.currentState;
    if (state == null) return Future<void>.value();
    return state.setCurrency(currency);
  }

  static ItemBoxSize get itemBoxSize =>
      _appKey.currentState?._itemBoxSize ?? ItemBoxSize.medium;

  static Future<void> setItemBoxSize(ItemBoxSize size) {
    final state = _appKey.currentState;
    if (state == null) return Future<void>.value();
    return state.setItemBoxSize(size);
  }

  @override
  State<SwiftCounterApp> createState() => _SwiftCounterAppState();
}

class _SwiftCounterAppState extends State<SwiftCounterApp> {
  static const _themePreferenceKey = 'appearance.themeMode';
  static const _currencyPreferenceKey = 'business.currencyFormat';
  static const _itemBoxSizePreferenceKey = 'catalog.itemBoxSize';
  ThemeMode _themeMode = ThemeMode.light;
  CurrencyFormat _currency = CurrencyFormat.pkr;
  ItemBoxSize _itemBoxSize = ItemBoxSize.medium;

  @override
  void initState() {
    super.initState();
    _loadThemeMode();
    _loadCurrency();
    _loadItemBoxSize();
  }

  Future<void> _loadThemeMode() async {
    final preferences = await SharedPreferences.getInstance();
    final stored = preferences.getString(_themePreferenceKey);
    if (!mounted || stored == null) return;
    setState(() {
      _themeMode = stored == ThemeMode.dark.name
          ? ThemeMode.dark
          : stored == ThemeMode.light.name
          ? ThemeMode.light
          : ThemeMode.light;
    });
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    setState(() => _themeMode = mode);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_themePreferenceKey, mode.name);
  }

  Future<void> _loadCurrency() async {
    final preferences = await SharedPreferences.getInstance();
    final stored = preferences.getString(_currencyPreferenceKey);
    final currency = CurrencyFormat.values.firstWhere(
      (candidate) => candidate.name == stored,
      orElse: () => CurrencyFormat.pkr,
    );
    if (!mounted) return;
    setState(() => _currency = currency);
  }

  Future<void> setCurrency(CurrencyFormat currency) async {
    setState(() => _currency = currency);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_currencyPreferenceKey, currency.name);
  }

  Future<void> _loadItemBoxSize() async {
    final preferences = await SharedPreferences.getInstance();
    final stored = preferences.getString(_itemBoxSizePreferenceKey);
    final size = ItemBoxSize.values.firstWhere(
      (candidate) => candidate.name == stored,
      orElse: () => ItemBoxSize.medium,
    );
    if (!mounted) return;
    setState(() => _itemBoxSize = size);
  }

  Future<void> setItemBoxSize(ItemBoxSize size) async {
    setState(() => _itemBoxSize = size);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_itemBoxSizePreferenceKey, size.name);
  }

  @override
  Widget build(BuildContext context) {
    const primary = Color(0xFF2563EB);
    const accent = Color(0xFFEA580C);
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
      surface: const Color(0xFFFFFFFF),
    ).copyWith(secondary: accent, onSecondary: Colors.white);
    final darkColorScheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
    ).copyWith(secondary: const Color(0xFFFB923C));
    return MaterialApp(
      title: 'SwiftCounter',
      debugShowCheckedModeBanner: false,
      builder: (context, child) => CurrencyScope(
        currency: _currency,
        child: ItemBoxSizeScope(
          size: _itemBoxSize,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      theme: ThemeData(
        colorScheme: colorScheme,
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        useMaterial3: true,
        appBarTheme: AppBarTheme(
          backgroundColor: const Color(0xFFF8FAFC),
          foregroundColor: colorScheme.onSurface,
          elevation: 0,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: TextStyle(
            color: colorScheme.onSurface,
            fontSize: 20,
            fontWeight: FontWeight.w800,
            letterSpacing: -.4,
          ),
        ),
        cardTheme: CardThemeData(
          color: colorScheme.surface,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: colorScheme.outlineVariant),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: colorScheme.surfaceContainerHighest.withValues(alpha: .52),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: colorScheme.outlineVariant),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: colorScheme.primary, width: 2),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 52),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            textStyle: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 52),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            side: BorderSide(color: colorScheme.outlineVariant),
            textStyle: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        chipTheme: ChipThemeData(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          side: BorderSide(color: colorScheme.outlineVariant),
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
        navigationBarTheme: NavigationBarThemeData(
          height: 76,
          backgroundColor: colorScheme.surface,
          indicatorColor: colorScheme.secondaryContainer,
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => TextStyle(
              fontSize: 12,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w800
                  : FontWeight.w600,
            ),
          ),
        ),
        dividerTheme: DividerThemeData(color: colorScheme.outlineVariant),
      ),
      darkTheme: ThemeData(
        colorScheme: darkColorScheme,
        scaffoldBackgroundColor: darkColorScheme.surface,
        useMaterial3: true,
        cardTheme: CardThemeData(
          color: darkColorScheme.surfaceContainerLow,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: darkColorScheme.outlineVariant),
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: darkColorScheme.surface,
          indicatorColor: darkColorScheme.secondaryContainer,
        ),
      ),
      themeMode: _themeMode,
      themeAnimationDuration: Duration.zero,
      home: widget.home ?? const SplashScreen(),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _continueToApp();
  }

  Future<void> _continueToApp() async {
    await Future<void>.delayed(const Duration(milliseconds: 1400));
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const AuthGate()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF1D4ED8), Color(0xFF312E81)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(28),
                      ),
                      child: const Icon(
                        Icons.point_of_sale_rounded,
                        size: 54,
                        color: Color(0xFF1D4ED8),
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'SwiftCounter',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Fast, simple selling',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .8),
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 28),
                  child: Text(
                    'A Cistem Code project',
                    style: TextStyle(
                      color: colorScheme.onPrimary.withValues(alpha: .72),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final user = snapshot.data;
        return user == null ? const AccountScreen() : BusinessGate(user: user);
      },
    );
  }
}

class BusinessGate extends StatelessWidget {
  const BusinessGate({super.key, required this.user});

  final User user;

  @override
  Widget build(BuildContext context) {
    final business = FirebaseFirestore.instance
        .collection('businesses')
        .doc(user.uid);
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: business.snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return BusinessLoadError(error: snapshot.error!);
        }
        if (!snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final data = snapshot.data!.data();
        if (data == null) {
          return BusinessSetup(user: user);
        }
        return PilotHome(
          user: user,
          businessId: business.id,
          businessName: data['name'] as String? ?? 'My business',
        );
      },
    );
  }
}

class BusinessLoadError extends StatelessWidget {
  const BusinessLoadError({super.key, required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final message = error is FirebaseException
        ? (error as FirebaseException).message ?? 'Unknown Firebase error.'
        : error.toString();
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.cloud_off_outlined,
                      size: 44,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Business setup needs attention',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'SwiftCounter could not load or create your business. Confirm that Cloud Firestore is created and the SwiftCounter Firestore rules are deployed, then reopen the app.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 20),
                    OutlinedButton.icon(
                      onPressed: () => FirebaseAuth.instance.signOut(),
                      icon: const Icon(Icons.logout),
                      label: const Text('Sign out'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _businessController = TextEditingController();
  bool _registering = false;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _businessController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final businessName = _businessController.text.trim();
    if (email.isEmpty ||
        password.isEmpty ||
        (_registering && businessName.isEmpty)) {
      setState(() => _error = 'Enter your email, password, and business name.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      if (_registering) {
        final credential = await FirebaseAuth.instance
            .createUserWithEmailAndPassword(email: email, password: password);
        await _createBusiness(credential.user!, businessName);
      } else {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
      }
    } on FirebaseAuthException catch (error) {
      setState(() => _error = error.message ?? 'Unable to continue.');
    } on FirebaseException catch (error) {
      setState(
        () => _error = error.message ?? 'Unable to set up your business.',
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _createBusiness(User user, String name) {
    return FirebaseFirestore.instance
        .collection('businesses')
        .doc(user.uid)
        .set({
          'name': name,
          'ownerId': user.uid,
          'ownerEmail': user.email,
          'createdAt': FieldValue.serverTimestamp(),
        });
  }

  void _switchAccountMode() {
    FocusScope.of(context).unfocus();
    final enteringRegistration = !_registering;
    setState(() {
      _registering = enteringRegistration;
      _error = null;
      if (enteringRegistration) {
        _businessController.clear();
        _emailController.clear();
        _passwordController.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(Icons.point_of_sale_rounded, size: 42),
                      const SizedBox(height: 12),
                      Text(
                        _registering
                            ? 'Create your vendor account'
                            : 'Welcome back',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 24),
                      if (_registering) ...[
                        TextField(
                          controller: _businessController,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Business name',
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email address',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _passwordController,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Password',
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _submitting ? null : _submit,
                        child: Text(
                          _submitting
                              ? 'Please wait…'
                              : _registering
                              ? 'Create account'
                              : 'Sign in',
                        ),
                      ),
                      TextButton(
                        onPressed: _submitting ? null : _switchAccountMode,
                        child: Text(
                          _registering
                              ? 'Already have an account? Sign in'
                              : 'New vendor? Create an account',
                        ),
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
}

class BusinessSetup extends StatefulWidget {
  const BusinessSetup({super.key, required this.user});

  final User user;

  @override
  State<BusinessSetup> createState() => _BusinessSetupState();
}

class _BusinessSetupState extends State<BusinessSetup> {
  final _nameController = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    setState(() => _saving = true);
    try {
      await FirebaseFirestore.instance
          .collection('businesses')
          .doc(widget.user.uid)
          .set({
            'name': name,
            'ownerId': widget.user.uid,
            'ownerEmail': widget.user.email,
            'createdAt': FieldValue.serverTimestamp(),
          });
    } on FirebaseException catch (error) {
      if (mounted) {
        setState(
          () => _error = error.message ?? 'Unable to save your business.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Set up your business',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(labelText: 'Business name'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving…' : 'Continue'),
                ),
              ],
            ),
          ),
        ),
      ),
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
    this.isPopular = false,
    this.imageUrl,
    this.thumbnailUrl,
  });

  final String id;
  final String name;
  final String category;
  final int price;
  final IconData icon;
  final bool available;
  final bool isPopular;
  final String? imageUrl;
  final String? thumbnailUrl;

  factory CatalogItem.fromDocument(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data() ?? {};
    return CatalogItem(
      id: document.id,
      name: data['name'] as String? ?? 'Unnamed item',
      category: data['category'] as String? ?? 'Uncategorized',
      price: (data['price'] as num?)?.toInt() ?? 0,
      icon: iconForCategory(data['category'] as String? ?? ''),
      available: data['available'] as bool? ?? true,
      isPopular: data['popular'] as bool? ?? false,
      imageUrl: data['imageUrl'] as String?,
      thumbnailUrl: data['thumbnailUrl'] as String?,
    );
  }
}

IconData iconForCategory(String category) {
  switch (category.toLowerCase()) {
    case 'drinks':
      return Icons.local_drink_outlined;
    case 'services':
      return Icons.support_agent_outlined;
    case 'stationery':
      return Icons.menu_book_outlined;
    default:
      return Icons.inventory_2_outlined;
  }
}

enum ReceiptPaperWidth { mm58, mm80 }

class ReceiptPrinterConfig {
  const ReceiptPrinterConfig({
    required this.host,
    required this.port,
    required this.paperWidth,
  });

  final String host;
  final int port;
  final ReceiptPaperWidth paperWidth;

  bool get isConfigured => host.trim().isNotEmpty;

  static String _key(String businessId, String name) =>
      'printer.$businessId.$name';

  static Future<ReceiptPrinterConfig> load(String businessId) async {
    final preferences = await SharedPreferences.getInstance();
    return ReceiptPrinterConfig(
      host: preferences.getString(_key(businessId, 'host')) ?? '',
      port: preferences.getInt(_key(businessId, 'port')) ?? 9100,
      paperWidth: preferences.getString(_key(businessId, 'paperWidth')) == '80'
          ? ReceiptPaperWidth.mm80
          : ReceiptPaperWidth.mm58,
    );
  }

  Future<void> save(String businessId) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_key(businessId, 'host'), host.trim());
    await preferences.setInt(_key(businessId, 'port'), port);
    await preferences.setString(
      _key(businessId, 'paperWidth'),
      paperWidth == ReceiptPaperWidth.mm80 ? '80' : '58',
    );
  }
}

class NetworkReceiptPrinter {
  const NetworkReceiptPrinter(this.config);

  final ReceiptPrinterConfig config;

  Future<void> printReceipt({
    required SaleReceipt receipt,
    required String businessName,
    required CurrencyFormat currency,
  }) async {
    if (!config.isConfigured) {
      throw StateError('Set up a receipt printer first.');
    }
    final profile = await CapabilityProfile.load();
    final generator = Generator(
      config.paperWidth == ReceiptPaperWidth.mm80
          ? PaperSize.mm80
          : PaperSize.mm58,
      profile,
    );
    final bytes = <int>[...generator.reset()];
    bytes.addAll(
      generator.text(
        'Swift Counter',
        styles: const PosStyles(
          align: PosAlign.center,
          bold: true,
          height: PosTextSize.size2,
          width: PosTextSize.size2,
        ),
      ),
    );
    bytes.addAll(
      generator.text(
        'A Cistem Code project',
        styles: const PosStyles(align: PosAlign.center),
        linesAfter: 1,
      ),
    );
    bytes.addAll(
      generator.text(
        businessName,
        styles: const PosStyles(
          align: PosAlign.center,
          bold: true,
          height: PosTextSize.size2,
          width: PosTextSize.size2,
        ),
      ),
    );
    bytes.addAll(
      generator.text(
        'Receipt ${receipt.number}',
        styles: const PosStyles(align: PosAlign.center),
      ),
    );
    bytes.addAll(
      generator.text(
        _receiptTimestamp(receipt.createdAt),
        styles: const PosStyles(align: PosAlign.center),
        linesAfter: 1,
      ),
    );
    bytes.addAll(generator.hr());
    for (final line in receipt.lines) {
      bytes.addAll(
        generator.row([
          PosColumn(text: '${line.quantity} x ${line.item.name}', width: 8),
          PosColumn(
            text: currency.format(line.total),
            width: 4,
            styles: const PosStyles(align: PosAlign.right),
          ),
        ]),
      );
    }
    bytes.addAll(generator.hr());
    bytes.addAll(
      generator.row([
        PosColumn(text: 'TOTAL', width: 6, styles: const PosStyles(bold: true)),
        PosColumn(
          text: currency.format(receipt.total),
          width: 6,
          styles: const PosStyles(align: PosAlign.right, bold: true),
        ),
      ]),
    );
    bytes.addAll(
      generator.text(
        'Paid by ${receipt.paymentMethod}',
        styles: const PosStyles(align: PosAlign.center),
        linesAfter: 1,
      ),
    );
    bytes.addAll(
      generator.text(
        'Thank you',
        styles: const PosStyles(align: PosAlign.center, bold: true),
      ),
    );
    bytes.addAll(generator.cut());

    final socket = await Socket.connect(
      config.host.trim(),
      config.port,
      timeout: const Duration(seconds: 6),
    );
    try {
      socket.add(bytes);
      await socket.flush();
    } finally {
      await socket.close();
    }
  }
}

String _receiptTimestamp(DateTime dateTime) {
  final local = dateTime.toLocal();
  return '${_displayDate(local)} ${_displayTime(local)}';
}

String _displayDate(DateTime dateTime) {
  final local = dateTime.toLocal();
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  return '${twoDigits(local.day)}/${twoDigits(local.month)}/${local.year}';
}

String _displayTime(DateTime dateTime) {
  final local = dateTime.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${local.hour >= 12 ? 'PM' : 'AM'}';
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
    required this.id,
    required this.number,
    required this.createdAt,
    required this.lines,
    required this.total,
    required this.paymentMethod,
    required this.syncState,
    required this.revision,
  });

  final String id;
  final String number;
  final DateTime createdAt;
  final List<CartLine> lines;
  final int total;
  final String paymentMethod;
  final String syncState;
  final int revision;

  factory SaleReceipt.fromDocument(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data() ?? {};
    final createdAt =
        (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now();
    final rawLines = data['lines'] as List<dynamic>? ?? const <dynamic>[];
    return SaleReceipt(
      id: document.id,
      number: data['number'] as String? ?? document.id,
      createdAt: createdAt,
      lines: rawLines
          .whereType<Map<dynamic, dynamic>>()
          .map(_lineFromMap)
          .toList(growable: false),
      total: (data['total'] as num?)?.toInt() ?? 0,
      paymentMethod: data['paymentMethod'] as String? ?? 'Unknown',
      syncState: data['syncState'] as String? ?? 'Synced',
      revision: (data['revision'] as num?)?.toInt() ?? 1,
    );
  }

  static CartLine _lineFromMap(Map<dynamic, dynamic> data) {
    final category = data['category'] as String? ?? 'Uncategorized';
    return CartLine(
      item: CatalogItem(
        id: data['itemId'] as String? ?? 'unknown',
        name: data['name'] as String? ?? 'Unnamed item',
        category: category,
        price: (data['unitPrice'] as num?)?.toInt() ?? 0,
        icon: iconForCategory(category),
        imageUrl: data['imageUrl'] as String?,
      ),
      quantity: (data['quantity'] as num?)?.toInt() ?? 1,
    );
  }

  Map<String, dynamic> toDocument() => {
    'number': number,
    'createdAt': Timestamp.fromDate(createdAt),
    'total': total,
    'paymentMethod': paymentMethod,
    'lines': lines
        .map(
          (line) => {
            'itemId': line.item.id,
            'name': line.item.name,
            'category': line.item.category,
            'unitPrice': line.item.price,
            'quantity': line.quantity,
            if (line.item.imageUrl != null) 'imageUrl': line.item.imageUrl,
          },
        )
        .toList(growable: false),
  };

  SaleReceipt copyWith({
    List<CartLine>? lines,
    int? total,
    String? syncState,
    int? revision,
  }) => SaleReceipt(
    id: id,
    number: number,
    createdAt: createdAt,
    lines: lines ?? this.lines,
    total: total ?? this.total,
    paymentMethod: paymentMethod,
    syncState: syncState ?? this.syncState,
    revision: revision ?? this.revision,
  );
}

enum ReportPeriod { daily, weekly, monthly, yearly, custom }

class PilotHome extends StatefulWidget {
  const PilotHome({
    super.key,
    required this.user,
    required this.businessId,
    required this.businessName,
  });

  final User user;
  final String businessId;
  final String businessName;

  @override
  State<PilotHome> createState() => _PilotHomeState();
}

class _PilotHomeState extends State<PilotHome> {
  final Map<String, CartLine> _cart = {};
  final List<SaleReceipt> _receipts = [];
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _receiptSearchController =
      TextEditingController();
  final AudioPlayer _saleCompletePlayer = AudioPlayer();
  int _tab = 0;
  String _category = 'All';
  bool? _online;
  StreamSubscription<InternetStatus>? _connectionSubscription;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _salesSubscription;
  ReceiptPrinterConfig? _printerConfig;
  bool _printing = false;
  bool _savingSale = false;
  String? _appVersion;
  String? _editingReceiptNumber;
  String? _editingReceiptId;
  final Random _receiptRandom = Random.secure();
  ReportPeriod _reportPeriod = ReportPeriod.daily;
  late DateTime _reportStart;
  late DateTime _reportEnd;

  @override
  void initState() {
    super.initState();
    _startConnectionMonitor();
    _loadPrinterConfig();
    _loadAppVersion();
    _startSalesListener();
    final today = DateUtils.dateOnly(DateTime.now());
    _reportStart = today;
    _reportEnd = today;
  }

  CollectionReference<Map<String, dynamic>> get _sales => FirebaseFirestore
      .instance
      .collection('businesses')
      .doc(widget.businessId)
      .collection('sales');

  Future<void> _loadAppVersion() async {
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(
          () => _appVersion =
              '${packageInfo.version} (build ${packageInfo.buildNumber})',
        );
      }
    } catch (_) {
      if (mounted) setState(() => _appVersion = 'Version unavailable');
    }
  }

  void _startSalesListener() {
    _salesSubscription = _sales
        .orderBy('createdAt', descending: true)
        .snapshots(includeMetadataChanges: true)
        .listen((snapshot) {
          if (mounted) {
            setState(() {
              _receipts
                ..clear()
                ..addAll(
                  snapshot.docs.map(
                    (document) => SaleReceipt.fromDocument(document).copyWith(
                      syncState: document.metadata.hasPendingWrites
                          ? 'Pending sync'
                          : 'Synced',
                    ),
                  ),
                );
            });
          }
        });
  }

  Future<void> _loadPrinterConfig() async {
    final config = await ReceiptPrinterConfig.load(widget.businessId);
    if (mounted) setState(() => _printerConfig = config);
  }

  Future<void> _startConnectionMonitor() async {
    final connection = InternetConnection();
    final hasInternetAccess = await connection.hasInternetAccess;
    if (mounted) setState(() => _online = hasInternetAccess);
    _connectionSubscription = connection.onStatusChange.listen((status) {
      if (mounted) {
        setState(() => _online = status == InternetStatus.connected);
      }
    });
  }

  @override
  void dispose() {
    _connectionSubscription?.cancel();
    _salesSubscription?.cancel();
    _searchController.dispose();
    _receiptSearchController.dispose();
    unawaited(_saleCompletePlayer.dispose());
    super.dispose();
  }

  int get _subtotal =>
      _cart.values.fold(0, (total, line) => total + line.total);
  int get _tax => (_subtotal * 0.1).round();
  int get _total => _subtotal + _tax;
  int get _itemCount =>
      _cart.values.fold(0, (total, line) => total + line.quantity);
  bool get _editingSale => _editingReceiptNumber != null;
  static const _popularFilter = '_popular';

  List<String> _categoriesFor(List<CatalogItem> catalog) => [
    _popularFilter,
    'All',
    ...{for (final item in catalog) item.category},
  ];

  DateTime get _reportRangeStart {
    return DateUtils.dateOnly(_reportStart);
  }

  DateTime get _reportRangeEnd {
    return DateUtils.dateOnly(_reportEnd);
  }

  void _selectReportPeriod(ReportPeriod period) {
    if (period == ReportPeriod.custom) {
      setState(() => _reportPeriod = period);
      return;
    }

    final today = DateUtils.dateOnly(DateTime.now());
    final start = switch (period) {
      ReportPeriod.daily => today,
      ReportPeriod.weekly => today.subtract(
        Duration(days: today.weekday - DateTime.monday),
      ),
      ReportPeriod.monthly => DateTime(today.year, today.month),
      ReportPeriod.yearly => DateTime(today.year),
      ReportPeriod.custom => today,
    };
    final end = switch (period) {
      ReportPeriod.daily => today,
      ReportPeriod.weekly => start.add(const Duration(days: 6)),
      ReportPeriod.monthly => DateTime(today.year, today.month + 1, 0),
      ReportPeriod.yearly => DateTime(today.year, 12, 31),
      ReportPeriod.custom => today,
    };
    setState(() {
      _reportPeriod = period;
      _reportStart = start;
      _reportEnd = end;
    });
  }

  Query<Map<String, dynamic>> _reportSalesQuery() {
    final receiptNumber = _receiptSearchController.text.trim().toUpperCase();
    if (receiptNumber.isNotEmpty) {
      return _sales.where('number', isEqualTo: receiptNumber);
    }
    final start = _reportRangeStart;
    final endExclusive = _reportRangeEnd.add(const Duration(days: 1));
    return _sales
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('createdAt', isLessThan: Timestamp.fromDate(endExclusive))
        .orderBy('createdAt', descending: true);
  }

  String _reportRangeLabel() {
    final start = _reportRangeStart;
    final end = _reportRangeEnd;
    return start == end
        ? _displayDate(start)
        : '${_displayDate(start)} – ${_displayDate(end)}';
  }

  Future<void> _pickReportDate({required bool start}) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: start ? _reportStart : _reportEnd,
      firstDate: DateTime(2020),
      lastDate: DateUtils.dateOnly(DateTime.now()),
    );
    if (selected == null || !mounted) return;
    setState(() {
      _reportPeriod = ReportPeriod.custom;
      if (start) {
        _reportStart = selected.isAfter(_reportEnd) ? _reportEnd : selected;
      } else {
        _reportEnd = selected.isBefore(_reportStart) ? _reportStart : selected;
      }
    });
  }

  String _newReceiptNumber() {
    const alphabet = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
    final prefix = _receiptPrefix();
    String code;
    do {
      code = List.generate(
        6,
        (_) => alphabet[_receiptRandom.nextInt(alphabet.length)],
      ).join();
    } while (_receipts.any((receipt) => receipt.number == '$prefix-$code'));
    return '$prefix-$code';
  }

  String _receiptPrefix() {
    final words = widget.businessName
        .toUpperCase()
        .split(RegExp(r'[^A-Z0-9]+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.length >= 2) {
      return words.map((word) => word[0]).take(4).join();
    }
    final singleName = words.isEmpty ? '' : words.single;
    return singleName.length >= 2
        ? singleName.substring(0, 2)
        : singleName.isEmpty
        ? 'SC'
        : singleName;
  }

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

  void _beginSaleEdit(SaleReceipt receipt) {
    if (_cart.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Finish or cancel the current sale before editing another one.',
          ),
        ),
      );
      return;
    }
    setState(() {
      _cart
        ..clear()
        ..addEntries(receipt.lines.map((line) => MapEntry(line.item.id, line)));
      _editingReceiptNumber = receipt.number;
      _editingReceiptId = receipt.id;
      _tab = 1;
    });
  }

  void _cancelSaleEdit() {
    setState(() {
      _cart.clear();
      _editingReceiptNumber = null;
      _editingReceiptId = null;
      _tab = 2;
    });
  }

  Future<void> _saveSaleEdit() async {
    final receiptNumber = _editingReceiptNumber;
    final receiptId = _editingReceiptId;
    if (receiptNumber == null || receiptId == null || _cart.isEmpty) return;
    final receiptIndex = _receipts.indexWhere(
      (receipt) => receipt.id == receiptId,
    );
    if (receiptIndex < 0) return;
    final revisedReceipt = _receipts[receiptIndex].copyWith(
      lines: _cart.values.toList(growable: false),
      total: _total,
      syncState: _online == true ? 'Synced' : 'Pending sync',
      revision: _receipts[receiptIndex].revision + 1,
    );
    final originalReceipt = _receipts[receiptIndex];
    setState(() => _savingSale = true);
    try {
      final saleReference = _sales.doc(originalReceipt.id);
      final batch = FirebaseFirestore.instance.batch();
      batch.update(saleReference, {
        ...revisedReceipt.toDocument(),
        'updatedAt': FieldValue.serverTimestamp(),
        'revision': revisedReceipt.revision,
      });
      batch.set(
        saleReference.collection('audit').doc('${revisedReceipt.revision}'),
        _saleAuditDocument(
          action: 'updated',
          sale: revisedReceipt,
          previousTotal: originalReceipt.total,
          revision: revisedReceipt.revision,
        ),
      );
      await batch.commit();
      if (!mounted) return;
      setState(() {
        _cart.clear();
        _editingReceiptNumber = null;
        _editingReceiptId = null;
        _tab = 2;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved changes to $receiptNumber.')),
      );
    } on FirebaseException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error.code == 'permission-denied'
                  ? 'This sale was changed elsewhere. Refresh it before editing again.'
                  : error.message ?? 'Unable to save sale changes.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _savingSale = false);
    }
  }

  Future<void> _completeSale(String method) async {
    if (_cart.isEmpty) return;
    final reference = _sales.doc();
    final createdAt = DateTime.now();
    final receipt = SaleReceipt(
      id: reference.id,
      number: _newReceiptNumber(),
      createdAt: createdAt,
      lines: _cart.values.toList(growable: false),
      total: _total,
      paymentMethod: method,
      syncState: _online == true ? 'Synced' : 'Pending sync',
      revision: 1,
    );
    setState(() => _savingSale = true);
    try {
      final batch = FirebaseFirestore.instance.batch();
      batch.set(reference, {
        ...receipt.toDocument(),
        'createdBy': widget.user.uid,
        'createdByEmail': widget.user.email,
        'updatedAt': FieldValue.serverTimestamp(),
        'revision': 1,
      });
      batch.set(
        reference.collection('audit').doc('1'),
        _saleAuditDocument(action: 'created', sale: receipt, revision: 1),
      );
      final commit = batch.commit();
      if (_online == true) {
        await commit;
      } else {
        unawaited(
          commit.catchError((Object error, StackTrace stackTrace) {
            debugPrint('Queued sale ${receipt.number} failed: $error');
            debugPrintStack(stackTrace: stackTrace);
          }),
        );
      }
    } on FirebaseException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message ?? 'Unable to record this sale.'),
          ),
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _savingSale = false);
    }
    if (!mounted) return;
    setState(() {
      _cart.clear();
    });
    unawaited(_playSaleCompleteSound());
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.check_circle_rounded,
          color: Theme.of(context).colorScheme.primary,
          size: 48,
        ),
        title: const Text('Sale complete'),
        content: Text(
          '${receipt.number}\n${money(context, receipt.total)} · ${receipt.syncState}',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              setState(() => _tab = 0);
            },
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

  Future<void> _playSaleCompleteSound() async {
    try {
      await _saleCompletePlayer.stop();
      await _saleCompletePlayer.play(AssetSource('audio/sale_complete.wav'));
    } catch (error) {
      debugPrint('Could not play sale-complete chime: $error');
    }
  }

  Map<String, dynamic> _saleAuditDocument({
    required String action,
    required SaleReceipt sale,
    required int revision,
    int? previousTotal,
  }) => {
    'action': action,
    'actorId': widget.user.uid,
    'actorEmail': widget.user.email,
    'occurredAt': Timestamp.fromDate(DateTime.now()),
    'serverOccurredAt': FieldValue.serverTimestamp(),
    'previousTotal': previousTotal,
    'total': sale.total,
    'lineCount': sale.lines.length,
    'revision': revision,
  };

  Future<void> _printReceipt(SaleReceipt receipt) async {
    final config = _printerConfig;
    if (config == null || !config.isConfigured) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Set up a receipt printer in Settings.'),
          ),
        );
      }
      return;
    }
    setState(() => _printing = true);
    try {
      await NetworkReceiptPrinter(config).printReceipt(
        receipt: receipt,
        businessName: widget.businessName,
        currency: CurrencyScope.of(context),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Receipt sent to printer.')),
        );
      }
    } on SocketException catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not reach the printer. Run StaticPrint on a separate device on the same Wi-Fi.',
            ),
          ),
        );
      }
    } on TimeoutException catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Printer connection timed out.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to print this receipt.')),
        );
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  Future<void> _configurePrinter() async {
    final current =
        _printerConfig ??
        const ReceiptPrinterConfig(
          host: '',
          port: 9100,
          paperWidth: ReceiptPaperWidth.mm58,
        );
    final hostController = TextEditingController(text: current.host);
    final portController = TextEditingController(text: current.port.toString());
    var paperWidth = current.paperWidth;
    final saved = await showDialog<ReceiptPrinterConfig>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Receipt printer'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'StaticPrint and most Wi-Fi thermal printers use TCP port 9100.',
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: hostController,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Printer IP address',
                    hintText: '192.168.1.50',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: portController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'TCP port'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<ReceiptPaperWidth>(
                  value: paperWidth,
                  decoration: const InputDecoration(labelText: 'Paper width'),
                  items: const [
                    DropdownMenuItem(
                      value: ReceiptPaperWidth.mm58,
                      child: Text('58 mm'),
                    ),
                    DropdownMenuItem(
                      value: ReceiptPaperWidth.mm80,
                      child: Text('80 mm'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => paperWidth = value);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final host = hostController.text.trim();
                final port = int.tryParse(portController.text.trim());
                if (host.isEmpty || port == null || port < 1 || port > 65535) {
                  return;
                }
                Navigator.pop(
                  dialogContext,
                  ReceiptPrinterConfig(
                    host: host,
                    port: port,
                    paperWidth: paperWidth,
                  ),
                );
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    hostController.dispose();
    portController.dispose();
    if (saved == null) return;
    await saved.save(widget.businessId);
    if (mounted) setState(() => _printerConfig = saved);
  }

  Future<void> _printTestReceipt() async {
    final testItem = CatalogItem(
      id: 'test',
      name: 'Printer test item',
      category: 'Test',
      price: 100,
      icon: Icons.print_outlined,
    );
    await _printReceipt(
      SaleReceipt(
        id: 'test',
        number: 'TEST-${DateTime.now().millisecondsSinceEpoch}',
        createdAt: DateTime.now(),
        lines: [CartLine(item: testItem, quantity: 1)],
        total: 100,
        paymentMethod: 'Test',
        syncState: 'Local',
        revision: 1,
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
              _receiptTimestamp(receipt.createdAt),
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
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
                    Text(money(context, line.total)),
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
                  money(context, receipt.total),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Paid by ${receipt.paymentMethod} · ${receipt.syncState}'),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _printing ? null : () => _printReceipt(receipt),
              icon: const Icon(Icons.print_outlined),
              label: Text(_printing ? 'Printing…' : 'Print receipt'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.pop(context);
                _beginSaleEdit(receipt);
              },
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Modify sale'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _showSaleAudit(receipt),
              icon: const Icon(Icons.history_outlined),
              label: const Text('Audit history'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _shareReceipt(receipt),
              icon: const Icon(Icons.ios_share_outlined),
              label: const Text('Share receipt'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _shareReceipt(SaleReceipt receipt) async {
    final receiptText = [
      widget.businessName,
      'Receipt ${receipt.number}',
      _receiptTimestamp(receipt.createdAt),
      '',
      ...receipt.lines.map(
        (line) =>
            '${line.quantity} × ${line.item.name} — ${money(context, line.total)}',
      ),
      '',
      'Total: ${money(context, receipt.total)}',
      'Payment: ${receipt.paymentMethod}',
      '',
      'SwiftCounter · A Cistem Code project',
    ].join('\n');
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: receiptText,
          title: 'Receipt ${receipt.number}',
          subject: 'Receipt ${receipt.number}',
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to open the share sheet.')),
        );
      }
    }
  }

  void _showSaleAudit(SaleReceipt receipt) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: 420,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Audit history',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                Text(receipt.number),
                const SizedBox(height: 12),
                Expanded(
                  child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: _sales
                        .doc(receipt.id)
                        .collection('audit')
                        .orderBy('occurredAt', descending: true)
                        .snapshots(),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return const Center(
                          child: Text('Unable to load audit history.'),
                        );
                      }
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final events = snapshot.data!.docs;
                      if (events.isEmpty) {
                        return const Center(
                          child: Text('No audit events recorded yet.'),
                        );
                      }
                      return ListView.separated(
                        itemCount: events.length,
                        separatorBuilder: (_, _) => const Divider(),
                        itemBuilder: (context, index) {
                          final event = events[index].data();
                          final action =
                              event['action'] as String? ?? 'updated';
                          final occurredAt = (event['occurredAt'] as Timestamp?)
                              ?.toDate();
                          final previousTotal = (event['previousTotal'] as num?)
                              ?.toInt();
                          final total = (event['total'] as num?)?.toInt() ?? 0;
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              action == 'created'
                                  ? Icons.add_circle_outline
                                  : Icons.edit_outlined,
                            ),
                            title: Text(
                              action == 'created'
                                  ? 'Sale created'
                                  : 'Sale updated',
                            ),
                            subtitle: Text(
                              '${event['actorEmail'] as String? ?? 'Vendor'}'
                              '${occurredAt == null ? '' : ' · ${_receiptTimestamp(occurredAt)}'}'
                              '${previousTotal == null ? '' : '\n${money(context, previousTotal)} → ${money(context, total)}'}',
                            ),
                            trailing: Text(
                              money(context, total),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('businesses')
          .doc(widget.businessId)
          .collection('items')
          .orderBy('name')
          .snapshots(),
      builder: (context, snapshot) {
        final screen = MediaQuery.sizeOf(context);
        final compactLandscape =
            screen.width > screen.height && screen.height < 720;
        final catalog =
            snapshot.data?.docs.map(CatalogItem.fromDocument).toList() ??
            const <CatalogItem>[];
        final colorScheme = Theme.of(context).colorScheme;
        final statusBackground = _online == false
            ? colorScheme.errorContainer
            : colorScheme.primaryContainer;
        final statusForeground = _online == false
            ? colorScheme.onErrorContainer
            : colorScheme.onPrimaryContainer;
        final pages = [
          _sellPage(catalog),
          _cartPanel(showDivider: false),
          _salesPage(),
          VendorCatalogTab(businessId: widget.businessId, items: catalog),
          _morePage(),
        ];
        return Scaffold(
          appBar: AppBar(
            toolbarHeight: compactLandscape ? 64 : 80,
            titleSpacing: 20,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'SwiftCounter',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                if (!compactLandscape)
                  Text(
                    widget.businessName,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
              ],
            ),
            actions: [
              Semantics(
                label:
                    'Connection status: ${_online == null
                        ? 'checking'
                        : _online == true
                        ? 'online'
                        : 'offline'}',
                child: ExcludeSemantics(
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: statusBackground,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _online == null
                              ? Icons.sync_outlined
                              : _online == true
                              ? Icons.cloud_done_outlined
                              : Icons.cloud_off_outlined,
                          size: 18,
                          color: statusForeground,
                        ),
                        if (!compactLandscape) ...[
                          const SizedBox(width: 6),
                          Text(
                            _online == null
                                ? 'Checking'
                                : _online == true
                                ? 'Online'
                                : 'Offline',
                            style: TextStyle(
                              color: statusForeground,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Sign out',
                onPressed: () => FirebaseAuth.instance.signOut(),
                icon: const Icon(Icons.logout),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final shortLandscape =
                    constraints.maxWidth > constraints.maxHeight &&
                    constraints.maxHeight < 720;
                final useRail =
                    constraints.maxWidth >= 840 ||
                    (shortLandscape && constraints.maxWidth >= 600);
                final destinations = const [
                  NavigationDestination(
                    icon: Icon(Icons.point_of_sale_outlined),
                    selectedIcon: Icon(Icons.point_of_sale),
                    label: 'Sell',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.shopping_cart_outlined),
                    selectedIcon: Icon(Icons.shopping_cart),
                    label: 'Current sale',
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
                    icon: Icon(Icons.more_horiz_outlined),
                    selectedIcon: Icon(Icons.more_horiz),
                    label: 'More',
                  ),
                ];
                if (!useRail) return pages[_tab];
                return Row(
                  children: [
                    NavigationRail(
                      selectedIndex: _tab,
                      onDestinationSelected: (value) =>
                          setState(() => _tab = value),
                      extended: constraints.maxWidth >= 1120 && !shortLandscape,
                      minExtendedWidth: 196,
                      labelType: NavigationRailLabelType.all,
                      leading: const Padding(
                        padding: EdgeInsets.only(top: 12, bottom: 16),
                        child: Icon(Icons.storefront_rounded),
                      ),
                      destinations: destinations
                          .map(
                            (destination) => NavigationRailDestination(
                              icon: destination.icon,
                              selectedIcon: destination.selectedIcon,
                              label: Text(destination.label),
                            ),
                          )
                          .toList(),
                    ),
                    VerticalDivider(
                      width: 1,
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                    Expanded(child: pages[_tab]),
                  ],
                );
              },
            ),
          ),
          bottomNavigationBar: LayoutBuilder(
            builder: (context, constraints) => constraints.maxWidth >= 840
                ? const SizedBox.shrink()
                : NavigationBar(
                    selectedIndex: _tab,
                    onDestinationSelected: (value) =>
                        setState(() => _tab = value),
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.point_of_sale_outlined),
                        selectedIcon: Icon(Icons.point_of_sale),
                        label: 'Sell',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.shopping_cart_outlined),
                        selectedIcon: Icon(Icons.shopping_cart),
                        label: 'Current sale',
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
                        icon: Icon(Icons.more_horiz_outlined),
                        selectedIcon: Icon(Icons.more_horiz),
                        label: 'More',
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }

  Widget _sellPage(List<CatalogItem> catalog) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compactLandscape =
            constraints.maxWidth > constraints.maxHeight &&
            constraints.maxHeight < 720;
        final wide =
            constraints.maxWidth >= 850 ||
            (compactLandscape && constraints.maxWidth >= 600);
        final catalogView = _catalogGrid(catalog, compact: compactLandscape);
        final cartView = _cartPanel();
        return wide
            ? Row(
                children: [
                  Expanded(flex: 3, child: catalogView),
                  SizedBox(
                    width: compactLandscape
                        ? (constraints.maxWidth * .36)
                              .clamp(280.0, 340.0)
                              .toDouble()
                        : 360,
                    child: cartView,
                  ),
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

  Widget _catalogGrid(List<CatalogItem> catalog, {required bool compact}) {
    final query = _searchController.text.trim().toLowerCase();
    final itemBoxSize = ItemBoxSizeScope.of(context);
    final visible = catalog
        .where(
          (item) =>
              (_category == 'All' ||
                  (_category == _popularFilter && item.isPopular) ||
                  item.category == _category) &&
              (query.isEmpty || item.name.toLowerCase().contains(query)),
        )
        .toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? 12 : 16,
        compact ? 8 : 12,
        compact ? 12 : 16,
        8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (compact)
            Row(
              children: [
                Text(
                  'Sell',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(width: 12),
                Expanded(child: _itemSearchField(compact: true)),
              ],
            )
          else ...[
            Text(
              'Start a sale',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'Choose items, then review the sale when you are ready.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            _itemSearchField(),
          ],
          SizedBox(height: compact ? 8 : 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _categoriesFor(catalog)
                .map(
                  (category) => ChoiceChip(
                    label: Text(
                      category == _popularFilter ? 'Popular' : category,
                    ),
                    selected: _category == category,
                    onSelected: (_) => setState(() => _category = category),
                  ),
                )
                .toList(growable: false),
          ),
          SizedBox(height: compact ? 8 : 12),
          Expanded(
            child: visible.isEmpty
                ? Center(
                    child: Semantics(
                      liveRegion: true,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.inventory_2_outlined,
                            size: 44,
                            color: Theme.of(context).colorScheme.outline,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            query.isEmpty
                                ? 'No items in this category yet.'
                                : 'No items match “${_searchController.text.trim()}”.',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
                : GridView.builder(
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: itemBoxSize.maxCrossAxisExtent(
                        compact,
                      ),
                      mainAxisSpacing: compact ? 8 : 14,
                      crossAxisSpacing: compact ? 8 : 14,
                      childAspectRatio: itemBoxSize.childAspectRatio(compact),
                    ),
                    itemCount: visible.length,
                    itemBuilder: (context, index) {
                      final item = visible[index];
                      final quantity = _cart[item.id]?.quantity ?? 0;
                      final controlExtent = itemBoxSize.quantityControlExtent(
                        compact,
                      );
                      final iconSize = itemBoxSize.quantityIconSize(compact);
                      final controlGap = compact ? 4.0 : 8.0;
                      return Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: item.available ? () => _add(item) : null,
                          child: Opacity(
                            opacity: item.available ? 1 : .45,
                            child: Padding(
                              padding: EdgeInsets.all(
                                itemBoxSize.cardPadding(compact),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _sellItemImage(
                                    item,
                                    compact: compact,
                                    itemBoxSize: itemBoxSize,
                                  ),
                                  SizedBox(height: compact ? 6 : 10),
                                  Text(
                                    item.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                  if (item.available) ...[
                                    SizedBox(height: compact ? 4 : 8),
                                    Row(
                                      children: [
                                        SizedBox.square(
                                          dimension: controlExtent,
                                          child: IconButton.filledTonal(
                                            tooltip: 'Remove one ${item.name}',
                                            style: IconButton.styleFrom(
                                              minimumSize: Size.square(
                                                controlExtent,
                                              ),
                                              padding: EdgeInsets.zero,
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                            ),
                                            onPressed: quantity == 0
                                                ? null
                                                : () => _changeQuantity(
                                                    _cart[item.id]!,
                                                    -1,
                                                  ),
                                            icon: Icon(
                                              Icons.remove,
                                              size: iconSize,
                                            ),
                                          ),
                                        ),
                                        SizedBox(width: controlGap),
                                        Expanded(
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              quantity == 0
                                                  ? 'Add'
                                                  : '$quantity',
                                              maxLines: 1,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                        SizedBox(width: controlGap),
                                        SizedBox.square(
                                          dimension: controlExtent,
                                          child: IconButton.filled(
                                            tooltip: 'Add one ${item.name}',
                                            style: IconButton.styleFrom(
                                              minimumSize: Size.square(
                                                controlExtent,
                                              ),
                                              padding: EdgeInsets.zero,
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                            ),
                                            onPressed: () => _add(item),
                                            icon: Icon(
                                              Icons.add,
                                              size: iconSize,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                  const Spacer(),
                                  Text(
                                    item.available
                                        ? money(context, item.price)
                                        : 'Unavailable',
                                    style: TextStyle(
                                      color: item.available
                                          ? Theme.of(
                                              context,
                                            ).colorScheme.primary
                                          : Theme.of(
                                              context,
                                            ).colorScheme.onSurfaceVariant,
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

  Widget _itemSearchField({bool compact = false}) => TextField(
    controller: _searchController,
    onChanged: (_) => setState(() {}),
    decoration: InputDecoration(
      prefixIcon: const Icon(Icons.search),
      hintText: 'Search items',
      isDense: compact,
      contentPadding: EdgeInsets.symmetric(
        horizontal: 14,
        vertical: compact ? 10 : 16,
      ),
    ),
  );

  Widget _sellItemImage(
    CatalogItem item, {
    required bool compact,
    required ItemBoxSize itemBoxSize,
  }) {
    final imageUrl = item.thumbnailUrl ?? item.imageUrl;
    final height = itemBoxSize.imageHeight(compact);
    Widget fallback() => Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: Icon(
        item.icon,
        color: Theme.of(context).colorScheme.onPrimaryContainer,
      ),
    );
    if (imageUrl == null || imageUrl.isEmpty) {
      return fallback();
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: CachedNetworkImage(
        imageUrl: imageUrl,
        height: height,
        width: double.infinity,
        fit: BoxFit.cover,
        memCacheWidth: 360,
        maxWidthDiskCache: 360,
        filterQuality: FilterQuality.low,
        fadeInDuration: Duration.zero,
        fadeOutDuration: Duration.zero,
        placeholder: (_, _) => fallback(),
        errorWidget: (_, _, _) => fallback(),
      ),
    );
  }

  Widget _cartSummaryButton() => Material(
    color: Theme.of(context).colorScheme.surface,
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton(
          onPressed: _cart.isEmpty ? null : () => setState(() => _tab = 1),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                const Icon(Icons.shopping_bag_outlined),
                const SizedBox(width: 10),
                Text('Review sale · $_itemCount items'),
                const Spacer(),
                Text(money(context, _total)),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _cartPanel({
    VoidCallback? rebuildSheet,
    VoidCallback? closeCart,
    bool showDivider = true,
  }) => Container(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      border: showDivider
          ? Border(
              left: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            )
          : null,
    ),
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Current sale',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            if (_editingSale)
              TextButton(
                onPressed: _cancelSaleEdit,
                child: const Text('Cancel edits'),
              ),
          ],
        ),
        if (_editingSale)
          Text(
            'Editing $_editingReceiptNumber. Add items from Sell, then save.',
            style: TextStyle(color: Theme.of(context).colorScheme.primary),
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
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              Text(
                                money(context, line.item.price),
                                style: TextStyle(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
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
        const Divider(height: 28),
        _totalRow('Subtotal', _subtotal),
        _totalRow('Tax', _tax),
        _totalRow('Total', _total, prominent: true),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _cart.isEmpty || _savingSale
                ? null
                : _editingSale
                ? _saveSaleEdit
                : () => _showPaymentSheet(closeCart: closeCart),
            icon: Icon(
              _editingSale ? Icons.save_outlined : Icons.payments_outlined,
            ),
            label: Text(
              _savingSale
                  ? 'Saving…'
                  : _editingSale
                  ? 'Save changes ${money(context, _total)}'
                  : 'Charge ${money(context, _total)}',
            ),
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
              money(context, amount),
              style: TextStyle(
                fontWeight: prominent ? FontWeight.w800 : FontWeight.normal,
                fontSize: prominent ? 18 : 14,
              ),
            ),
          ],
        ),
      );

  void _showPaymentSheet({VoidCallback? closeCart}) {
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
            Text('Total ${money(context, _total)}'),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () async {
                Navigator.pop(context);
                closeCart?.call();
                await _completeSale('Cash');
              },
              child: const Text('Cash'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () async {
                Navigator.pop(context);
                closeCart?.call();
                await _completeSale('Card');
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
          _online == null
              ? 'Checking sale sync status…'
              : _receipts
                    .where((receipt) => receipt.syncState == 'Pending sync')
                    .isEmpty
              ? 'All recorded sales are synced.'
              : '${_receipts.where((receipt) => receipt.syncState == 'Pending sync').length} sale(s) awaiting sync.',
        ),
        const SizedBox(height: 16),
        Expanded(
          child: _receipts.isEmpty
              ? const Center(child: Text('Completed sales will appear here.'))
              : Builder(
                  builder: (context) {
                    final receiptsByDay = <DateTime, List<SaleReceipt>>{};
                    for (final receipt in _receipts) {
                      final day = DateUtils.dateOnly(receipt.createdAt);
                      receiptsByDay.putIfAbsent(day, () => []).add(receipt);
                    }
                    final days = receiptsByDay.entries.toList();
                    return ListView(
                      children: [
                        for (
                          var dayIndex = 0;
                          dayIndex < days.length;
                          dayIndex++
                        ) ...[
                          Padding(
                            padding: EdgeInsets.only(
                              top: dayIndex == 0 ? 0 : 20,
                              bottom: 4,
                            ),
                            child: Text(
                              _displayDate(days[dayIndex].key),
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          for (final receipt in days[dayIndex].value) ...[
                            _salesReceiptTile(receipt),
                            const Divider(),
                          ],
                        ],
                      ],
                    );
                  },
                ),
        ),
      ],
    ),
  );

  Widget _salesReceiptTile(SaleReceipt receipt) => ListTile(
    onTap: () => _showReceipt(receipt),
    leading: const CircleAvatar(child: Icon(Icons.receipt_long_outlined)),
    title: Text(receipt.number),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(_receiptTimestamp(receipt.createdAt)),
        const SizedBox(height: 2),
        Text('${receipt.paymentMethod} · ${receipt.syncState}'),
      ],
    ),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          money(context, receipt.total),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        IconButton(
          tooltip: 'Modify ${receipt.number}',
          onPressed: () => _beginSaleEdit(receipt),
          icon: const Icon(Icons.edit_outlined),
        ),
      ],
    ),
  );

  Widget _reportsPage() {
    String label(ReportPeriod period) => switch (period) {
      ReportPeriod.daily => 'Daily',
      ReportPeriod.weekly => 'Weekly',
      ReportPeriod.monthly => 'Monthly',
      ReportPeriod.yearly => 'Yearly',
      ReportPeriod.custom => 'Custom',
    };
    return StatefulBuilder(
      builder: (context, refreshReports) =>
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _reportSalesQuery().snapshots(),
            builder: (context, snapshot) {
              final receipts =
                  snapshot.data?.docs
                      .map(SaleReceipt.fromDocument)
                      .toList(growable: false) ??
                  const <SaleReceipt>[];
              final total = receipts.fold<int>(
                0,
                (runningTotal, receipt) => runningTotal + receipt.total,
              );
              final searching = _receiptSearchController.text.trim().isNotEmpty;
              return ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    'Reports',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    searching
                        ? 'Receipt search across all dates'
                        : 'Sales from ${_reportRangeLabel()}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _receiptSearchController,
                    textCapitalization: TextCapitalization.characters,
                    onChanged: (_) => refreshReports(() {}),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: 'Search exact receipt number',
                      suffixIcon: searching
                          ? IconButton(
                              tooltip: 'Clear receipt search',
                              onPressed: () {
                                _receiptSearchController.clear();
                                refreshReports(() {});
                              },
                              icon: const Icon(Icons.clear),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: ReportPeriod.values
                        .map(
                          (period) => ChoiceChip(
                            label: Text(label(period)),
                            selected: _reportPeriod == period,
                            onSelected: (selected) {
                              if (selected) {
                                _selectReportPeriod(period);
                                refreshReports(() {});
                              }
                            },
                          ),
                        )
                        .toList(growable: false),
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    label:
                        'Selected ${label(_reportPeriod).toLowerCase()} report range: ${_reportRangeLabel()}',
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.date_range_outlined,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSecondaryContainer,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ExcludeSemantics(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${label(_reportPeriod)} range',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge
                                        ?.copyWith(
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.onSecondaryContainer,
                                        ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _reportRangeLabel(),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.onSecondaryContainer,
                                          fontWeight: FontWeight.w800,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_reportPeriod == ReportPeriod.custom) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              await _pickReportDate(start: true);
                              refreshReports(() {});
                            },
                            icon: const Icon(Icons.calendar_today_outlined),
                            label: Text(
                              'Start ${_reportRangeLabel().split(' – ').first}',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              await _pickReportDate(start: false);
                              refreshReports(() {});
                            },
                            icon: const Icon(Icons.event_outlined),
                            label: Text(
                              'End ${_reportRangeLabel().split(' – ').last}',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Sales total'),
                                const SizedBox(height: 4),
                                Text(
                                  money(context, total),
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 46,
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                          const SizedBox(width: 20),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text('Receipts'),
                              const SizedBox(height: 4),
                              Text(
                                '${receipts.length}',
                                style: Theme.of(context).textTheme.headlineSmall
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (snapshot.hasError)
                    const Center(child: Text('Unable to load this report.'))
                  else if (!snapshot.hasData)
                    const Padding(
                      padding: EdgeInsets.only(top: 40),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (receipts.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 40),
                      child: Center(
                        child: Text(
                          searching
                              ? 'No receipt matches that reference.'
                              : 'No completed sales in this period.',
                        ),
                      ),
                    )
                  else ...[
                    Text(
                      searching ? 'Matching receipt' : 'Receipts',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...receipts.map(
                      (receipt) => Card(
                        child: ListTile(
                          onTap: () => _showReceipt(receipt),
                          leading: const Icon(Icons.receipt_long_outlined),
                          title: Text(receipt.number),
                          subtitle: Text(
                            '${_receiptTimestamp(receipt.createdAt)} · ${receipt.paymentMethod}',
                          ),
                          trailing: Text(
                            money(context, receipt.total),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
    );
  }

  void _openMoreScreen(String title, WidgetBuilder pageBuilder) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: SafeArea(child: pageBuilder(context)),
        ),
      ),
    );
  }

  Widget _morePage() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Text(
        'More',
        style: Theme.of(
          context,
        ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 6),
      Text(
        'Review sales performance and manage how this counter operates.',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 24),
      Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.all(16),
          leading: CircleAvatar(
            backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
            foregroundColor: Theme.of(context).colorScheme.onSecondaryContainer,
            child: const Icon(Icons.bar_chart_outlined),
          ),
          title: const Text('Reports'),
          subtitle: const Text('Search receipts and review sales by date.'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _openMoreScreen('Reports', (_) => _reportsPage()),
        ),
      ),
      const SizedBox(height: 12),
      Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.all(16),
          leading: CircleAvatar(
            backgroundColor: Theme.of(context).colorScheme.primaryContainer,
            foregroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
            child: const Icon(Icons.settings_outlined),
          ),
          title: const Text('Settings'),
          subtitle: const Text('Configure printer and counter preferences.'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () =>
              _openMoreScreen('Settings', (context) => _settingsPage(context)),
        ),
      ),
    ],
  );

  Widget _settingsPage(BuildContext context) {
    return StatefulBuilder(
      builder: (context, refreshSettings) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final currency = SwiftCounterApp.currency;
        final itemBoxSize = SwiftCounterApp.itemBoxSize;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Settings',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text('Pilot Store · ${currency.code} · 10% tax'),
            const SizedBox(height: 20),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              secondary: Icon(
                isDark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
              ),
              title: const Text('Dark mode'),
              subtitle: Text(
                isDark
                    ? 'Using the dark counter appearance.'
                    : 'Using the light counter appearance.',
              ),
              value: isDark,
              onChanged: (enabled) {
                SwiftCounterApp.setThemeMode(
                  enabled ? ThemeMode.dark : ThemeMode.light,
                );
              },
            ),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.currency_exchange_outlined),
              title: const Text('Currency format'),
              subtitle: Text('${currency.label} · ${currency.symbol}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final selected = await showModalBottomSheet<CurrencyFormat>(
                  context: context,
                  showDragHandle: true,
                  builder: (sheetContext) => SafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Padding(
                          padding: EdgeInsets.fromLTRB(24, 8, 24, 12),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Currency format',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                        for (final option in CurrencyFormat.values)
                          RadioListTile<CurrencyFormat>(
                            value: option,
                            groupValue: currency,
                            title: Text(option.label),
                            subtitle: Text(
                              '${option.symbol} 12.34 · ${option.code}',
                            ),
                            onChanged: (value) =>
                                Navigator.pop(sheetContext, value),
                          ),
                      ],
                    ),
                  ),
                );
                if (selected == null) return;
                await SwiftCounterApp.setCurrency(selected);
                refreshSettings(() {});
              },
            ),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.grid_view_rounded),
              title: const Text('Item box size'),
              subtitle: Text(itemBoxSize.description),
              trailing: Text(
                itemBoxSize.label,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              onTap: () async {
                final selected = await showModalBottomSheet<ItemBoxSize>(
                  context: context,
                  showDragHandle: true,
                  builder: (sheetContext) => SafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Padding(
                          padding: EdgeInsets.fromLTRB(24, 8, 24, 12),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Item box size',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                        for (final option in ItemBoxSize.values)
                          RadioListTile<ItemBoxSize>(
                            value: option,
                            groupValue: itemBoxSize,
                            title: Text(option.label),
                            subtitle: Text(option.description),
                            onChanged: (value) =>
                                Navigator.pop(sheetContext, value),
                          ),
                      ],
                    ),
                  ),
                );
                if (selected == null) return;
                await SwiftCounterApp.setItemBoxSize(selected);
                refreshSettings(() {});
              },
            ),
            const Divider(),
            const ListTile(
              leading: Icon(Icons.cloud_queue_outlined),
              title: Text('Offline sales queue'),
              subtitle: Text(
                'Local receipt records are ready for the future sync service.',
              ),
            ),
            ListTile(
              leading: const Icon(Icons.print_outlined),
              title: const Text('Receipt printer'),
              subtitle: Text(
                _printerConfig?.isConfigured == true
                    ? '${_printerConfig!.host}:${_printerConfig!.port} · '
                          '${_printerConfig!.paperWidth == ReceiptPaperWidth.mm80 ? '80' : '58'} mm'
                    : 'Set up a Wi-Fi ESC/POS printer or StaticPrint.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _configurePrinter,
            ),
            if (_printerConfig?.isConfigured == true)
              FilledButton.icon(
                onPressed: _printing ? null : _printTestReceipt,
                icon: const Icon(Icons.print_outlined),
                label: Text(_printing ? 'Printing…' : 'Print test receipt'),
              ),
            const SizedBox(height: 44),
            const Divider(),
            const SizedBox(height: 16),
            Center(
              child: Column(
                children: [
                  const Text(
                    'SwiftCounter',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'A Cistem Code project',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                leading: const Icon(Icons.info_outline),
                title: const Text('App version'),
                subtitle: Text(
                  '${_appVersion ?? 'Loading version…'}\n'
                  'Commit: ${_buildCommit.isEmpty ? 'Local build' : _buildCommit}\n'
                  'Built: ${_buildDate.isEmpty ? 'Local build' : _buildDate}',
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class CatalogCategory {
  const CatalogCategory({required this.id, required this.name});

  final String id;
  final String name;

  factory CatalogCategory.fromDocument(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) => CatalogCategory(
    id: document.id,
    name: document.data()?['name'] as String? ?? '',
  );
}

class VendorCatalogTab extends StatelessWidget {
  const VendorCatalogTab({
    super.key,
    required this.businessId,
    required this.items,
  });

  final String businessId;
  final List<CatalogItem> items;

  CollectionReference<Map<String, dynamic>> get _categories => FirebaseFirestore
      .instance
      .collection('businesses')
      .doc(businessId)
      .collection('categories');

  String _categoryDocumentId(String name) => base64Url
      .encode(utf8.encode(name.trim().toLowerCase()))
      .replaceAll('=', '');

  Future<bool> _categoryNameExists(String name, {String? exceptId}) async {
    final normalizedName = name.trim().toLowerCase();
    final categories = await _categories.get();
    return categories.docs.any(
      (document) =>
          document.id != exceptId &&
          (document.data()['name'] as String? ?? '').trim().toLowerCase() ==
              normalizedName,
    );
  }

  Future<void> _addCategory(BuildContext context) async {
    final controller = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add category'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Category name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final name = controller.text.trim();
              if (name.isEmpty) return;
              if (await _categoryNameExists(name)) {
                if (dialogContext.mounted) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'A category with that name already exists.',
                      ),
                    ),
                  );
                }
                return;
              }
              await _categories.doc(_categoryDocumentId(name)).set({
                'name': name,
                'nameKey': name.toLowerCase(),
                'createdAt': FieldValue.serverTimestamp(),
              }, SetOptions(merge: true));
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
    controller.dispose();
  }

  Future<void> _editCategory(
    BuildContext context,
    CatalogCategory category,
  ) async {
    final controller = TextEditingController(text: category.name);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit category'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Category name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final name = controller.text.trim();
              if (name.isEmpty) return;
              if (name == category.name) {
                Navigator.pop(dialogContext);
                return;
              }
              if (await _categoryNameExists(name, exceptId: category.id)) {
                if (dialogContext.mounted) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'A category with that name already exists.',
                      ),
                    ),
                  );
                }
                return;
              }
              final matchingItems = await FirebaseFirestore.instance
                  .collection('businesses')
                  .doc(businessId)
                  .collection('items')
                  .where('category', isEqualTo: category.name)
                  .get();
              final replacement = _categories.doc(_categoryDocumentId(name));
              await replacement.set({
                'name': name,
                'nameKey': name.toLowerCase(),
                'createdAt': FieldValue.serverTimestamp(),
                'updatedAt': FieldValue.serverTimestamp(),
              });
              await _moveItemsToCategory(matchingItems.docs, name);
              if (replacement.id != category.id) {
                await _categories.doc(category.id).delete();
              }
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
  }

  Future<void> _deleteCategory(
    BuildContext context,
    CatalogCategory category,
    List<CatalogCategory> allCategories,
  ) async {
    final matchingItems = await FirebaseFirestore.instance
        .collection('businesses')
        .doc(businessId)
        .collection('items')
        .where('category', isEqualTo: category.name)
        .get();
    if (!context.mounted) return;
    final destinationCategories = allCategories
        .where((candidate) => candidate.id != category.id)
        .toList(growable: false);
    if (matchingItems.docs.isNotEmpty && destinationCategories.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Create another category before moving these items.'),
        ),
      );
      return;
    }
    var destination = destinationCategories.isEmpty
        ? null
        : destinationCategories.first;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Delete ${category.name}?'),
          content: matchingItems.docs.isEmpty
              ? const Text('This category has no items and can be deleted.')
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${matchingItems.docs.length} item${matchingItems.docs.length == 1 ? '' : 's'} will be moved before this category is deleted.',
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<CatalogCategory>(
                      value: destination,
                      decoration: const InputDecoration(
                        labelText: 'Move items to',
                      ),
                      items: destinationCategories
                          .map(
                            (candidate) => DropdownMenuItem(
                              value: candidate,
                              child: Text(candidate.name),
                            ),
                          )
                          .toList(),
                      onChanged: (value) =>
                          setDialogState(() => destination = value),
                    ),
                  ],
                ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: matchingItems.docs.isNotEmpty && destination == null
                  ? null
                  : () => Navigator.pop(dialogContext, true),
              child: Text(
                matchingItems.docs.isEmpty ? 'Delete' : 'Move & delete',
              ),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    if (destination != null) {
      await _moveItemsToCategory(matchingItems.docs, destination!.name);
    }
    await _categories.doc(category.id).delete();
  }

  Future<void> _moveItemsToCategory(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> items,
    String categoryName,
  ) async {
    for (var start = 0; start < items.length; start += 500) {
      final batch = FirebaseFirestore.instance.batch();
      for (final item in items.sublist(
        start,
        (start + 500).clamp(0, items.length),
      )) {
        batch.update(item.reference, {
          'category': categoryName,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    }
  }

  Future<void> _openItemEditor(
    BuildContext context,
    List<String> categories, {
    CatalogItem? item,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ItemEditorScreen(
          businessId: businessId,
          categories: categories,
          item: item,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _categories.orderBy('name').snapshots(),
      builder: (context, snapshot) {
        final categoriesByName = <String, CatalogCategory>{};
        for (final document
            in snapshot.data?.docs ??
                const <QueryDocumentSnapshot<Map<String, dynamic>>>[]) {
          final category = CatalogCategory.fromDocument(document);
          final key = category.name.trim().toLowerCase();
          if (key.isNotEmpty) categoriesByName.putIfAbsent(key, () => category);
        }
        final categoryDocuments = categoriesByName.values.toList();
        final categories = categoryDocuments
            .map((category) => category.name)
            .toList(growable: false);
        final itemCounts = <String, int>{};
        for (final item in items) {
          final key = item.category.trim().toLowerCase();
          itemCounts[key] = (itemCounts[key] ?? 0) + 1;
        }
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Catalog',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Add category',
                  onPressed: () => _addCategory(context),
                  icon: const Icon(Icons.create_new_folder_outlined),
                ),
                FilledButton.icon(
                  onPressed: categories.isEmpty
                      ? null
                      : () => _openItemEditor(context, categories),
                  icon: const Icon(Icons.add),
                  label: const Text('Add item'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              categories.isEmpty
                  ? 'Create a category before adding your first item.'
                  : '${categories.length} categories · ${items.length} items',
            ),
            const SizedBox(height: 16),
            if (categories.isNotEmpty) ...[
              Text(
                'Categories',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              ...categoryDocuments.map(
                (category) => Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      child: Text(
                        '${itemCounts[category.name.trim().toLowerCase()] ?? 0}',
                      ),
                    ),
                    title: Text(category.name),
                    subtitle: Text(
                      '${itemCounts[category.name.trim().toLowerCase()] ?? 0} item${(itemCounts[category.name.trim().toLowerCase()] ?? 0) == 1 ? '' : 's'}',
                    ),
                    onTap: () => _editCategory(context, category),
                    trailing: PopupMenuButton<String>(
                      onSelected: (action) {
                        if (action == 'edit') {
                          _editCategory(context, category);
                        } else {
                          _deleteCategory(context, category, categoryDocuments);
                        }
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(value: 'edit', child: Text('Rename')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: Center(child: Text('Your items will appear here.')),
              )
            else
              ...items.map(
                (item) => Card(
                  child: ListTile(
                    leading: _ItemThumbnail(item: item),
                    title: Text(item.name),
                    subtitle: Text(item.category),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          money(context, item.price),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        IconButton(
                          tooltip: 'Edit ${item.name}',
                          onPressed: () =>
                              _openItemEditor(context, categories, item: item),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ItemThumbnail extends StatelessWidget {
  const _ItemThumbnail({required this.item});

  final CatalogItem item;

  @override
  Widget build(BuildContext context) {
    final imageUrl = item.thumbnailUrl ?? item.imageUrl;
    if (imageUrl == null || imageUrl.isEmpty) {
      return CircleAvatar(child: Icon(item.icon));
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: CachedNetworkImage(
        imageUrl: imageUrl,
        width: 44,
        height: 44,
        fit: BoxFit.cover,
        memCacheWidth: 132,
        maxWidthDiskCache: 132,
        fadeInDuration: Duration.zero,
        fadeOutDuration: Duration.zero,
        placeholder: (_, _) => CircleAvatar(child: Icon(item.icon)),
        errorWidget: (_, _, _) => CircleAvatar(child: Icon(item.icon)),
      ),
    );
  }
}

class ItemEditorScreen extends StatefulWidget {
  const ItemEditorScreen({
    super.key,
    required this.businessId,
    required this.categories,
    this.item,
  });

  final String businessId;
  final List<String> categories;
  final CatalogItem? item;

  @override
  State<ItemEditorScreen> createState() => _ItemEditorScreenState();
}

class _ItemEditorScreenState extends State<ItemEditorScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  late String _category;
  XFile? _selectedImage;
  Uint8List? _selectedImageBytes;
  bool _removeImage = false;
  bool _isPopular = false;
  bool _saving = false;
  String? _error;
  String? _saveStatus;
  double? _uploadProgress;

  bool get _isEditing => widget.item != null;

  CollectionReference<Map<String, dynamic>> get _items => FirebaseFirestore
      .instance
      .collection('businesses')
      .doc(widget.businessId)
      .collection('items');

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.item?.name ?? '');
    _priceController = TextEditingController(
      text: widget.item == null
          ? ''
          : (widget.item!.price / 100).toStringAsFixed(2),
    );
    _category = widget.item?.category ?? widget.categories.first;
    _isPopular = widget.item?.isPopular ?? false;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  Future<void> _selectImage() async {
    final image = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (image == null) return;
    final bytes = await image.readAsBytes();
    if (!mounted) return;
    setState(() {
      _selectedImage = image;
      _selectedImageBytes = bytes;
      _removeImage = false;
    });
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final price = double.tryParse(_priceController.text.trim());
    if (name.isEmpty || price == null || price < 0) {
      setState(() => _error = 'Enter an item name and a valid price.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
      _saveStatus = _selectedImage == null
          ? 'Saving item…'
          : 'Optimizing image…';
      _uploadProgress = null;
    });
    try {
      final itemReference = _isEditing
          ? _items.doc(widget.item!.id)
          : _items.doc();
      final storageReference = FirebaseStorage.instance.ref(
        'businesses/${widget.businessId}/items/${itemReference.id}.jpg',
      );
      final thumbnailReference = FirebaseStorage.instance.ref(
        'businesses/${widget.businessId}/items/${itemReference.id}_thumb.jpg',
      );
      final data = <String, dynamic>{
        'name': name,
        'category': _category,
        'price': (price * 100).round(),
        'available': true,
        'popular': _isPopular,
        'updatedAt': FieldValue.serverTimestamp(),
        if (!_isEditing) 'createdAt': FieldValue.serverTimestamp(),
      };

      if (_selectedImage != null) {
        final images = await Future.wait<Uint8List?>([
          FlutterImageCompress.compressWithFile(
            _selectedImage!.path,
            minWidth: 800,
            minHeight: 800,
            quality: 66,
            format: CompressFormat.jpeg,
          ),
          FlutterImageCompress.compressWithFile(
            _selectedImage!.path,
            minWidth: 320,
            minHeight: 320,
            quality: 58,
            format: CompressFormat.jpeg,
          ),
        ]).timeout(const Duration(seconds: 25));
        final compressed = images[0];
        final thumbnail = images[1];
        if (compressed == null || thumbnail == null) {
          throw StateError('Could not compress the selected image.');
        }
        if (mounted) {
          setState(() {
            _saveStatus = 'Uploading image…';
            _uploadProgress = 0;
          });
        }
        var mainTransferred = 0;
        var thumbnailTransferred = 0;
        final mainTask = storageReference.putData(
          compressed,
          SettableMetadata(contentType: 'image/jpeg'),
        );
        final thumbnailTask = thumbnailReference.putData(
          thumbnail,
          SettableMetadata(contentType: 'image/jpeg'),
        );
        void updateUploadProgress() {
          if (!mounted) return;
          final totalBytes = compressed.length + thumbnail.length;
          setState(() {
            _uploadProgress =
                (mainTransferred + thumbnailTransferred) / totalBytes;
          });
        }

        final mainSubscription = mainTask.snapshotEvents.listen((snapshot) {
          mainTransferred = snapshot.bytesTransferred;
          updateUploadProgress();
        });
        final thumbnailSubscription = thumbnailTask.snapshotEvents.listen((
          snapshot,
        ) {
          thumbnailTransferred = snapshot.bytesTransferred;
          updateUploadProgress();
        });
        try {
          await Future.wait([mainTask, thumbnailTask]).timeout(
            const Duration(seconds: 45),
            onTimeout: () {
              mainTask.cancel();
              thumbnailTask.cancel();
              throw TimeoutException('Image upload timed out.');
            },
          );
        } finally {
          await mainSubscription.cancel();
          await thumbnailSubscription.cancel();
        }
        if (mounted) setState(() => _saveStatus = 'Finalizing image…');
        final imageUrls = await Future.wait([
          storageReference.getDownloadURL(),
          thumbnailReference.getDownloadURL(),
        ]).timeout(const Duration(seconds: 15));
        data['imageUrl'] = imageUrls[0];
        data['thumbnailUrl'] = imageUrls[1];
      } else if (_removeImage) {
        data['imageUrl'] = FieldValue.delete();
        data['thumbnailUrl'] = FieldValue.delete();
      }

      if (mounted) setState(() => _saveStatus = 'Saving item…');
      await itemReference
          .set(data, SetOptions(merge: true))
          .timeout(const Duration(seconds: 15));
      if (_removeImage) {
        await Future.wait([
          storageReference.delete().catchError((_) {}),
          thumbnailReference.delete().catchError((_) {}),
        ]);
      }
      if (mounted) {
        Navigator.pop(context);
      }
    } on FirebaseException catch (error) {
      if (mounted) {
        setState(() => _error = error.message ?? 'Unable to save item.');
      }
    } on TimeoutException catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Image upload timed out. Check your connection and try again.',
        );
      }
    } on StateError catch (error) {
      if (mounted) setState(() => _error = error.message.toString());
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Unable to save this image. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveStatus = null;
          _uploadProgress = null;
        });
      }
    }
  }

  Future<void> _delete() async {
    final item = widget.item;
    if (item == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${item.name}?'),
        content: const Text('This removes the item from the vendor catalog.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _saving = true);
    try {
      await _items.doc(item.id).delete();
      try {
        await FirebaseStorage.instance
            .ref('businesses/${widget.businessId}/items/${item.id}.jpg')
            .delete();
      } on FirebaseException catch (error) {
        debugPrint('Unable to remove item image: ${error.code}');
      }
      try {
        await FirebaseStorage.instance
            .ref('businesses/${widget.businessId}/items/${item.id}_thumb.jpg')
            .delete();
      } on FirebaseException catch (error) {
        debugPrint('Unable to remove item thumbnail: ${error.code}');
      }
      if (mounted) {
        Navigator.pop(context);
      }
    } on FirebaseException catch (error) {
      if (mounted) {
        setState(() => _error = error.message ?? 'Unable to delete item.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final existingImageUrl = widget.item?.imageUrl;
    final hasImage =
        _selectedImageBytes != null ||
        (!_removeImage &&
            existingImageUrl != null &&
            existingImageUrl.isNotEmpty);
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit item' : 'Add item'),
        actions: [
          if (_isEditing)
            IconButton(
              tooltip: 'Delete item',
              onPressed: _saving ? null : _delete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Center(
              child: InkWell(
                onTap: _saving ? null : _selectImage,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  width: 160,
                  height: 120,
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _selectedImageBytes != null
                      ? Image.memory(_selectedImageBytes!, fit: BoxFit.cover)
                      : hasImage
                      ? CachedNetworkImage(
                          imageUrl: existingImageUrl!,
                          fit: BoxFit.cover,
                          memCacheWidth: 480,
                          maxWidthDiskCache: 480,
                          placeholder: (_, _) =>
                              const Center(child: CircularProgressIndicator()),
                          errorWidget: (_, _, _) =>
                              const Icon(Icons.broken_image_outlined),
                        )
                      : const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add_photo_alternate_outlined),
                            SizedBox(height: 6),
                            Text('Add image'),
                          ],
                        ),
                ),
              ),
            ),
            if (_isEditing && hasImage) ...[
              TextButton(
                onPressed: _saving
                    ? null
                    : () => setState(() {
                        _selectedImage = null;
                        _selectedImageBytes = null;
                        _removeImage = true;
                      }),
                child: const Text('Remove image'),
              ),
            ],
            const SizedBox(height: 20),
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Item name'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _priceController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Price in rupees'),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              value: _category,
              decoration: const InputDecoration(labelText: 'Category'),
              items: widget.categories
                  .map(
                    (category) => DropdownMenuItem(
                      value: category,
                      child: Text(category),
                    ),
                  )
                  .toList(),
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _category = value!),
            ),
            const SizedBox(height: 8),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.star_outline_rounded),
              title: const Text('Popular item'),
              subtitle: const Text('Show this item in the Popular filter.'),
              value: _isPopular,
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _isPopular = value),
            ),
            if (_saving && _saveStatus != null) ...[
              const SizedBox(height: 16),
              Text(_saveStatus!),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: _uploadProgress),
            ],
            if (_error != null) ...[
              const SizedBox(height: 14),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(
                _saving
                    ? _saveStatus ?? 'Saving…'
                    : _isEditing
                    ? 'Save changes'
                    : 'Add item',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String money(BuildContext context, int paisa) =>
    CurrencyScope.of(context).format(paisa);
