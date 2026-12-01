import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/lotus_repository.dart';
import 'screens/auth_page.dart';
import 'screens/budgets_page.dart';
import 'screens/home_page.dart';
import 'screens/profile_sheet.dart';
import 'screens/transactions_page.dart';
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

class LotusApp extends StatelessWidget {
  const LotusApp({
    super.key,
    this.store,
    this.prefs,
    this.authService,
    this.enableUpdateCheck = true,
  });

  final LotusStore? store;
  final SharedPreferences? prefs;
  final LotusAuthService? authService;
  final bool enableUpdateCheck;

  @override
  Widget build(BuildContext context) {
    final activePrefs = prefs ?? store?.prefs;
    final homeChild = store != null
        ? LotusShell(
            store: store!,
            enableUpdateCheck: false,
          )
        : LotusAuthGate(
            prefs: prefs!,
            authService: authService ?? LotusAuthService(),
            enableUpdateCheck: enableUpdateCheck,
          );

    return MaterialApp(
      title: 'Lotus — Controle Financeiro',
      debugShowCheckedModeBanner: false,
      theme: LotusTheme.darkTheme,
      darkTheme: LotusTheme.darkTheme,
      themeMode: ThemeMode.dark,
      home: activePrefs != null && enableUpdateCheck
          ? BiometricLockGate(
              biometricService: LotusBiometricService(prefs: activePrefs),
              child: homeChild,
            )
          : homeChild,
    );
  }
}

class LotusAuthGate extends StatefulWidget {
  const LotusAuthGate({
    super.key,
    required this.prefs,
    required this.authService,
    this.enableUpdateCheck = true,
  });

  final SharedPreferences prefs;
  final LotusAuthService authService;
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
          if (_activeStore == null || _loadingStore || _activeUid != user.uid) {
            return const _LoadingScaffold();
          }
          return LotusShell(
            store: _activeStore!,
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
    return const Scaffold(
      backgroundColor: LotusColors.primaryBackground,
      body: Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(
            strokeWidth: 2.2,
            color: LotusColors.primary,
          ),
        ),
      ),
    );
  }
}

/// Ultra-clean responsive shell:
/// - Desktop (>= 860px): Stripe/Linear Top Bar + centered 920px canvas.
/// - Mobile (< 860px): Pure matte #0A0A0A body + flat Apple Bottom Tab Bar.
class LotusShell extends StatefulWidget {
  const LotusShell({
    super.key,
    required this.store,
    this.userEmail,
    this.onSignOut,
    this.onOpenLogin,
    this.enableUpdateCheck = true,
  });

  final LotusStore store;
  final String? userEmail;
  final VoidCallback? onSignOut;
  final VoidCallback? onOpenLogin;
  final bool enableUpdateCheck;

  @override
  State<LotusShell> createState() => _LotusShellState();
}

class _LotusShellState extends State<LotusShell> {
  int _currentIndex = 0;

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

  Widget _buildActivePage() {
    switch (_currentIndex) {
      case 1:
        return TransactionsPage(
          key: const ValueKey<int>(1),
          store: widget.store,
        );
      case 2:
        return BudgetsPage(
          key: const ValueKey<int>(2),
          store: widget.store,
        );
      case 0:
      default:
        return HomePage(
          key: const ValueKey<int>(0),
          store: widget.store,
          onViewAllTransactions: () => setState(() => _currentIndex = 1),
        );
    }
  }

  void _openQuickAdd() {
    AddTransactionBottomSheet.show(context, widget.store);
  }

  void _openProfile() {
    ProfileSheet.show(
      context,
      widget.store,
      userEmail: widget.userEmail,
      onSignOut: widget.onSignOut,
      onOpenLogin: widget.onOpenLogin,
    );
  }

  @override
  Widget build(BuildContext context) {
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
            backgroundColor: LotusColors.primaryBackground,
            body: Column(
              children: <Widget>[
                LotusTopBar(
                  currentIndex: _currentIndex,
                  userName: widget.store.userName,
                  onSelectTab: (index) =>
                      setState(() => _currentIndex = index),
                  onQuickAdd: _openQuickAdd,
                  onOpenProfile: _openProfile,
                ),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 920),
                      child: animatedPage,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          backgroundColor: LotusColors.primaryBackground,
          body: SafeArea(
            bottom: false,
            child: animatedPage,
          ),
          bottomNavigationBar: LotusNavBar(
            currentIndex: _currentIndex,
            onSelectTab: (index) => setState(() => _currentIndex = index),
            onQuickAdd: _openQuickAdd,
            onOpenProfile: _openProfile,
          ),
        );
      },
    );
  }
}
