import 'package:material_ui/material_ui.dart';

import '../services/lotus_auth_service.dart';
import '../theme/lotus_theme.dart';
import '../widgets/lotus_logo.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({
    super.key,
    required this.authService,
    required this.onContinueLocal,
  });

  final LotusAuthService authService;
  final VoidCallback onContinueLocal;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _isSignUp = false;
  bool _obscurePassword = true;
  bool _isSubmitting = false;
  String? _errorMessage;
  String? _infoMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _errorMessage = null;
      _infoMessage = null;
    });

    if (!widget.authService.isCloudAvailable) {
      setState(() {
        _errorMessage =
            'Conecte seu projeto Firebase com "flutterfire configure" ou use o Modo Local abaixo.';
      });
      return;
    }

    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final name = _nameController.text.trim();

    if (email.isEmpty || !email.contains('@')) {
      setState(() => _errorMessage = 'Informe um e-mail válido.');
      return;
    }
    if (password.length < 6) {
      setState(
        () => _errorMessage = 'A senha precisa ter pelo menos 6 caracteres.',
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      if (_isSignUp) {
        await widget.authService.signUpWithEmail(
          name: name,
          email: email,
          password: password,
        );
      } else {
        await widget.authService.signInWithEmail(
          email: email,
          password: password,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = LotusAuthService.friendlyError(e));
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _resetPassword() async {
    setState(() {
      _errorMessage = null;
      _infoMessage = null;
    });
    if (!widget.authService.isCloudAvailable) {
      setState(() {
        _errorMessage =
            'Ative o Firebase com "flutterfire configure" para recuperar senhas.';
      });
      return;
    }
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(
        () => _errorMessage = 'Digite seu e-mail acima para recuperar a senha.',
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await widget.authService.sendPasswordReset(email);
      if (mounted) {
        setState(() {
          _infoMessage = 'Link de recuperação enviado para $email.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = LotusAuthService.friendlyError(e));
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: LotusColors.primaryBackground,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: LotusLogo(size: 34),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'LOTUS',
                    style: TextStyle(
                      color: LotusColors.primary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2.2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _isSignUp ? 'Crie sua conta' : 'Bem-vindo de volta',
                    style: const TextStyle(
                      color: LotusColors.primaryText,
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.8,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Controle financeiro 100% manual e privado.',
                    style: TextStyle(
                      color: LotusColors.secondaryText,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Minimal segmented toggle
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: LotusColors.secondaryBackground,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: LotusColors.border),
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: _ModeTab(
                            label: 'Entrar',
                            selected: !_isSignUp,
                            onTap: () => setState(() {
                              _isSignUp = false;
                              _errorMessage = null;
                              _infoMessage = null;
                            }),
                          ),
                        ),
                        Expanded(
                          child: _ModeTab(
                            label: 'Criar conta',
                            selected: _isSignUp,
                            onTap: () => setState(() {
                              _isSignUp = true;
                              _errorMessage = null;
                              _infoMessage = null;
                            }),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  if (_isSignUp) ...<Widget>[
                    TextField(
                      controller: _nameController,
                      textInputAction: TextInputAction.next,
                      style: const TextStyle(color: LotusColors.primaryText),
                      decoration: const InputDecoration(
                        labelText: 'Nome',
                        hintText: 'Como quer ser chamado?',
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  TextField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    style: const TextStyle(color: LotusColors.primaryText),
                    decoration: const InputDecoration(
                      labelText: 'E-mail',
                      hintText: 'voce@exemplo.com',
                    ),
                  ),
                  const SizedBox(height: 12),

                  TextField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    onSubmitted: (_) => _submit(),
                    style: const TextStyle(color: LotusColors.primaryText),
                    decoration: InputDecoration(
                      labelText: 'Senha',
                      hintText: 'Mínimo 6 caracteres',
                      suffixIcon: IconButton(
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 18,
                          color: LotusColors.mutedText,
                        ),
                      ),
                    ),
                  ),

                  if (!_isSignUp)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _isSubmitting ? null : _resetPassword,
                        style: TextButton.styleFrom(
                          foregroundColor: LotusColors.mutedText,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 6,
                          ),
                        ),
                        child: const Text(
                          'Esqueci minha senha',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    )
                  else
                    const SizedBox(height: 16),

                  if (_errorMessage != null) ...<Widget>[
                    Text(
                      _errorMessage!,
                      style: const TextStyle(
                        color: LotusColors.primary,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],

                  if (_infoMessage != null) ...<Widget>[
                    Text(
                      _infoMessage!,
                      style: const TextStyle(
                        color: LotusColors.secondary,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],

                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      onPressed: _isSubmitting ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: LotusColors.primary,
                        foregroundColor: LotusColors.primaryText,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: LotusColors.primaryText,
                              ),
                            )
                          : Text(
                              _isSignUp ? 'Criar conta' : 'Entrar no Lotus',
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  TextButton(
                    onPressed: widget.onContinueLocal,
                    style: TextButton.styleFrom(
                      foregroundColor: LotusColors.secondaryText,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: const Text(
                      'Continuar no Modo Local (privado)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? LotusColors.elevatedBackground
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: selected
                ? LotusColors.primaryText
                : LotusColors.mutedText,
            fontSize: 13,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
