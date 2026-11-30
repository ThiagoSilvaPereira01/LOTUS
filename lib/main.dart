import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/lotus_repository.dart';
import 'screens/budgets_page.dart';
import 'screens/home_page.dart';
import 'screens/profile_sheet.dart';
import 'screens/transactions_page.dart';
import 'state/lotus_store.dart';
import 'theme/lotus_theme.dart';
import 'widgets/add_transaction_sheet.dart';
import 'widgets/lotus_nav_bar.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final repository = LocalLotusRepository(prefs);
  final store = LotusStore(repository: repository, prefs: prefs);
  await store.init();

  runApp(LotusApp(store: store));
}

class LotusApp extends StatelessWidget {
  const LotusApp({super.key, required this.store});

  final LotusStore store;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lotus — Controle Financeiro',
      debugShowCheckedModeBanner: false,
      theme: LotusTheme.darkTheme,
      darkTheme: LotusTheme.darkTheme,
      themeMode: ThemeMode.dark,
      home: LotusShell(store: store),
    );
  }
}

class LotusShell extends StatefulWidget {
  const LotusShell({super.key, required this.store});

  final LotusStore store;

  @override
  State<LotusShell> createState() => _LotusShellState();
}

class _LotusShellState extends State<LotusShell> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final content = Scaffold(
          backgroundColor: LotusColors.primaryBackground,
          body: SafeArea(
            bottom: false,
            child: Stack(
              children: <Widget>[
                IndexedStack(
                  index: _currentIndex,
                  children: <Widget>[
                    HomePage(
                      store: widget.store,
                      onViewAllTransactions: () =>
                          setState(() => _currentIndex = 1),
                    ),
                    TransactionsPage(store: widget.store),
                    BudgetsPage(store: widget.store),
                  ],
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: LotusNavBar(
                    currentIndex: _currentIndex,
                    onSelectTab: (index) =>
                        setState(() => _currentIndex = index),
                    onQuickAdd: () =>
                        AddTransactionBottomSheet.show(context, widget.store),
                    onOpenProfile: () =>
                        ProfileSheet.show(context, widget.store),
                  ),
                ),
              ],
            ),
          ),
        );

        // On wide web/desktop screens, present Lotus centered in a clean mobile frame.
        return LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth <= 520) return content;
            return ColoredBox(
              color: const Color(0xFF050505),
              child: Center(
                child: Container(
                  width: 430,
                  height: constraints.maxHeight > 860
                      ? 860
                      : constraints.maxHeight,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: LotusColors.primaryBackground,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: LotusColors.border),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.7),
                        blurRadius: 40,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                  child: content,
                ),
              ),
            );
          },
        );
      },
    );
  }
}
