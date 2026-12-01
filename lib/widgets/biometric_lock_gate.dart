import 'package:material_ui/material_ui.dart';

import '../services/lotus_biometric_service.dart';
import '../theme/lotus_theme.dart';
import 'lotus_logo.dart';

/// Protects Lotus behind Android fingerprint / face authentication whenever
/// biometric lock is enabled by the user in Settings.
class BiometricLockGate extends StatefulWidget {
  const BiometricLockGate({
    super.key,
    required this.biometricService,
    required this.child,
    this.enabled = true,
  });

  final LotusBiometricService biometricService;
  final Widget child;
  final bool enabled;

  @override
  State<BiometricLockGate> createState() => _BiometricLockGateState();
}

class _BiometricLockGateState extends State<BiometricLockGate>
    with WidgetsBindingObserver {
  bool _locked = false;
  bool _authenticating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.enabled && widget.biometricService.isEnabled) {
      _checkAndLock();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.enabled || !widget.biometricService.isEnabled) return;
    if (state == AppLifecycleState.paused) {
      if (!_authenticating && mounted) {
        setState(() => _locked = true);
      }
    } else if (state == AppLifecycleState.resumed && _locked) {
      _promptUnlock();
    }
  }

  Future<void> _checkAndLock() async {
    final supported = await widget.biometricService.isSupported();
    if (!supported || !mounted) return;
    setState(() => _locked = true);
    await _promptUnlock();
  }

  Future<void> _promptUnlock() async {
    if (_authenticating) return;
    setState(() => _authenticating = true);
    final ok = await widget.biometricService.authenticate();
    if (!mounted) return;
    setState(() {
      _authenticating = false;
      if (ok) _locked = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_locked) return widget.child;

    return Scaffold(
      backgroundColor: LotusColors.primaryBackground,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const LotusLogo(size: 46),
              const SizedBox(height: 20),
              const Text(
                'Lotus bloqueado',
                style: TextStyle(
                  color: LotusColors.primaryText,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Confirme sua biometria para visualizar suas finanças.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: LotusColors.secondaryText,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 26),
              SizedBox(
                height: 48,
                child: FilledButton.icon(
                  onPressed: _authenticating ? null : _promptUnlock,
                  icon: const Icon(Icons.fingerprint_rounded, size: 20),
                  label: Text(
                    _authenticating ? 'Verificando...' : 'Desbloquear',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: LotusColors.primary,
                    foregroundColor: LotusColors.primaryText,
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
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
