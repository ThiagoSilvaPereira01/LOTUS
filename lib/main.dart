import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/lotus_repository.dart';
import 'screens/auth_page.dart';
import 'screens/budgets_page.dart';
import 'screens/home_page.dart';
import 'screens/profile_sheet.dart';
import 'screens/transactions_page.dart';
import 'screens/wallet_page.dart';
import 'services/lotus_auth_service.dart';
import 'services/lotus_biometric_service.dart';
import 'services/lotus_update_service.dart';
import 'state/lotus_store.dart';
import 'theme/lotus_theme.dart';
import 'widgets/add_transaction_sheet.dart';
import 'widgets/biometric_lock_gate.dart';
import 'widgets/lotus_nav_bar.dart';
import 'widgets/update_dialog.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  await LotusFirebaseBootstrap.initialize();

  runApp(
    LotusApp(
      prefs: prefs,
      authService: LotusAuthService(),
    ),
  );
}

class LotusApp extends StatefulWidget {
  const LotusApp({
    super.key,
    this.store,
    this.prefs,
    this.authService,
    this.themeController,
    this.enableUpdateCheck = true,
  });

  final LotusStore? store;
  final SharedPreferences? prefs;
  final LotusAuthService? authService;
  final LotusThemeController? themeController;
  final bool enableUpdateCheck;

  @override
  State<LotusApp> createState() => _LotusAppState();
}

class _LotusAppState extends State<LotusApp> {
  late final LotusThemeController _themeController;
  late final bool _ownsThemeController;

  @override
  void initState() {
    super.initState();
    if (widget.themeController != null) {
      _themeController = widget.themeController!;
      _ownsThemeController = false;
    } else {
      final activePrefs = widget.prefs ?? widget.store?.prefs;
      _themeController = LotusThemeController(activePrefs);
      _ownsThemeController = true;
    }
  }

  @override
  void dispose() {
    if (_ownsThemeController) {
      _themeController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activePrefs = widget.prefs ?? widget.store?.prefs;
    final homeChild = widget.store != null
        ? LotusShell(
            store: widget.store!,
            themeController: _themeController,
            enableUpdateCheck: false,
          )
        : LotusAuthGate(
            prefs: widget.prefs!,
            authService: widget.authService ?? LotusAuthService(),
            themeController: _themeController,
            enableUpdateCheck: widget.enableUpdateCheck,
          );

    return AnimatedBuilder(
      animation: _themeController,
      builder: (context, _) {
        return MaterialApp(
          title: 'Lotus — Controle Financeiro',
          debugShowCheckedModeBanner: false,
          theme: LotusTheme.lightTheme,
          darkTheme: LotusTheme.darkTheme,
          themeMode: _themeController.themeMode,
          home: activePrefs != null && widget.enableUpdateCheck
              ? BiometricLockGate(
                  biometricService: LotusBiometricService(prefs: activePrefs),
                  child: homeChild,
                )
              : homeChild,
        );
      },
    );
  }
}

class LotusAuthGate extends StatefulWidget {
  const LotusAuthGate({
    super.key,
    required this.prefs,
    required this.authService,
    required this.themeController,
    this.enableUpdateCheck = true,
  });

  final SharedPreferences prefs;
  final LotusAuthService authService;
  final LotusThemeController themeController;
  final bool enableUpdateCheck;

  @override
  State<LotusAuthGate> createState() => _LotusAuthGateState();
}

class _LotusAuthGateState extends State<LotusAuthGate> {
  static const String _localModePrefKey = 'lotus_prefer_local_mode';

  bool _useLocalMode = false;
  LotusStore? _activeStore;
  String? _activeUid;
  bool _loadingStore = false;

  @override
  void initState() {
    super.initState();
    _useLocalMode = widget.prefs.getBool(_localModePrefKey) ?? false;
    if (_useLocalMode) {
      _bootLocalStore();
    }
  }

  Future<void> _bootLocalStore() async {
    if (_activeStore != null && _activeUid == null) return;
    setState(() => _loadingStore = true);
    final store = LotusStore(
      repository: LocalLotusRepository(widget.prefs),
      prefs: widget.prefs,
    );
    await store.init();
    if (!mounted) return;
    setState(() {
      _activeStore = store;
      _activeUid = null;
      _loadingStore = false;
    });
  }

  Future<void> _bootCloudStore(User user) async {
    if (_activeStore != null && _activeUid == user.uid) return;
    setState(() => _loadingStore = true);
    try {
      final store = LotusStore(
        repository: FirestoreLotusRepository(uid: user.uid),
        prefs: widget.prefs,
      );
      await store.init();
      final displayName = user.displayName;
      if (displayName != null && displayName.trim().isNotEmpty) {
        await store.setUserName(displayName);
      }
      if (!mounted) return;
      setState(() {
        _activeStore = store;
        _activeUid = user.uid;
        _loadingStore = false;
      });
    } catch (_) {
      if (!mounted) return;
      final fallback = LotusStore(
        repository: LocalLotusRepository(widget.prefs),
        prefs: widget.prefs,
      );
      await fallback.init();
      if (!mounted) return;
      setState(() {
        _activeStore = fallback;
        _activeUid = user.uid;
        _loadingStore = false;
      });
    }
  }

  Future<void> _enterLocalMode() async {
    await widget.prefs.setBool(_localModePrefKey, true);
    setState(() => _useLocalMode = true);
    await _bootLocalStore();
  }

  Future<void> _openLoginScreen() async {
    await widget.prefs.setBool(_localModePrefKey, false);
    setState(() {
      _useLocalMode = false;
      _activeStore = null;
      _activeUid = null;
    });
  }

  Future<void> _signOut() async {
    await widget.authService.signOut();
    await widget.prefs.setBool(_localModePrefKey, false);
    if (!mounted) return;
    setState(() {
      _useLocalMode = false;
      _activeStore = null;
      _activeUid = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: widget.authService.authStateChanges(),
      builder: (context, snapshot) {
        final user = snapshot.data;

        if (user != null) {
          if (_activeUid != user.uid && !_loadingStore) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _bootCloudStore(user);
            });
          }
          if (_activeStore == null ||
              _loadingStore ||
              _activeUid != user.uid) {
            return const _LoadingScaffold();
          }
          return LotusShell(
            store: _activeStore!,
            themeController: widget.themeController,
            userEmail: user.email,
            onSignOut: _signOut,
            enableUpdateCheck: widget.enableUpdateCheck,
          );
        }

        if (_useLocalMode) {
          if (_activeStore == null || _loadingStore) {
            return const _LoadingScaffold();
          }
          return LotusShell(
            store: _activeStore!,
            themeController: widget.themeController,
            onOpenLogin: _openLoginScreen,
            enableUpdateCheck: widget.enableUpdateCheck,
          );
        }

        return AuthPage(
          authService: widget.authService,
          onContinueLocal: _enterLocalMode,
        );
      },
    );
  }
}

class _LoadingScaffold extends StatelessWidget {
  const _LoadingScaffold();

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    return Scaffold(
      backgroundColor: p.background,
      body: Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(
            strokeWidth: 2.2,
            color: p.primary,
          ),
        ),
      ),
    );
  }
}

/// Lotus 2.0 responsive shell:
/// - Desktop (>= 860px): Top Bar + centered 1040px canvas.
/// - Mobile (< 860px): Dynamic Light/Dark body + 4-tab Bottom Bar + central `+`.
class LotusShell extends StatefulWidget {
  const LotusShell({
    super.key,
    required this.store,
    required this.themeController,
    this.userEmail,
    this.onSignOut,
    this.onOpenLogin,
    this.enableUpdateCheck = true,
  });

  final LotusStore store;
  final LotusThemeController themeController;
  final String? userEmail;
  final VoidCallback? onSignOut;
  final VoidCallback? onOpenLogin;
  final bool enableUpdateCheck;

  @override
  State<LotusShell> createState() => _LotusShellState();
}

class _LotusShellState extends State<LotusShell> {
  int _currentIndex = 0;
  int _walletInitialTab = 0;
  String _transactionsAccountFilter = 'todas';

  @override
  void initState() {
    super.initState();
    if (widget.enableUpdateCheck) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkAppUpdateSilently();
      });
    }
  }

  Future<void> _checkAppUpdateSilently() async {
    final info = await LotusUpdateService.checkForUpdates();
    if (!mounted || info == null || !info.hasUpdate) return;
    await showLotusUpdateDialog(context, info);
  }

  void _toggleTheme() {
    final platformBrightness = MediaQuery.platformBrightnessOf(context);
    widget.themeController.toggleLightDark(platformBrightness);
  }

  void _openQuickAdd() {
    AddTransactionBottomSheet.show(context, widget.store);
  }

  void _openProfile() {
    ProfileSheet.show(
      context,
      widget.store,
      themeController: widget.themeController,
      userEmail: widget.userEmail,
      onSignOut: widget.onSignOut,
      onOpenLogin: widget.onOpenLogin,
    );
  }

  Widget _buildActivePage() {
    switch (_currentIndex) {
      case 1:
        return WalletPage(
          key: ValueKey<String>('wallet_$_walletInitialTab'),
          store: widget.store,
          initialTab: _walletInitialTab,
          onViewAccountTransactions: (accountId) => setState(() {
            _transactionsAccountFilter = accountId;
            _currentIndex = 2;
          }),
        );
      case 2:
        return TransactionsPage(
          key: ValueKey<String>('tx_$_transactionsAccountFilter'),
          store: widget.store,
          initialAccountId: _transactionsAccountFilter,
        );
      case 3:
        return BudgetsPage(
          key: const ValueKey<int>(3),
          store: widget.store,
        );
      case 4:
        return ProfileSheet(
          key: const ValueKey<int>(4),
          store: widget.store,
          themeController: widget.themeController,
          userEmail: widget.userEmail,
          onSignOut: widget.onSignOut,
          onOpenLogin: widget.onOpenLogin,
          embedded: true,
        );
      case 0:
      default:
        return HomePage(
          key: const ValueKey<int>(0),
          store: widget.store,
          onViewAllTransactions: () => setState(() {
            _transactionsAccountFilter = 'todas';
            _currentIndex = 2;
          }),
          onOpenWallet: (tab) => setState(() {
            _walletInitialTab = tab;
            _currentIndex = 1;
          }),
          onToggleTheme: _toggleTheme,
          onOpenProfile: () => setState(() => _currentIndex = 4),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final isDesktop = MediaQuery.sizeOf(context).width >= 860;
        final animatedPage = AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: _buildActivePage(),
        );

        if (isDesktop) {
          return Scaffold(
            backgroundColor: p.background,
            body: Column(
              children: <Widget>[
                LotusTopBar(
                  currentIndex: _currentIndex,
                  userName: widget.store.userName,
                  onSelectTab: (index) =>
                      setState(() => _currentIndex = index),
                  onQuickAdd: _openQuickAdd,
                  onToggleTheme: _toggleTheme,
                  onOpenProfile: _openProfile,
                ),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1040),
                      child: animatedPage,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          backgroundColor: p.background,
          body: SafeArea(
            bottom: false,
            child: animatedPage,
          ),
          floatingActionButton: _currentIndex == 4
              ? null
              : FloatingActionButton(
                  onPressed: _openQuickAdd,
                  backgroundColor: p.primary,
                  foregroundColor: Colors.white,
                  elevation: 4,
                  tooltip: 'Novo lançamento',
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Icon(Icons.add_rounded, size: 26),
                ),
          bottomNavigationBar: LotusNavBar(
            currentIndex: _currentIndex,
            onSelectTab: (index) => setState(() {
              if (index == 2) _transactionsAccountFilter = 'todas';
              _currentIndex = index;
            }),
          ),
        );
      },
    );
  }
}
