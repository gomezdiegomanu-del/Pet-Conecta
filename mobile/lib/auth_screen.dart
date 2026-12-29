import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

bool supabaseInitialized = false;
String? supabaseInitializationError;

// Keeps recovery navigation even when the app is opened from a terminated state.
final ValueNotifier<bool> passwordRecoveryNotifier = ValueNotifier(false);

bool isPasswordRecoveryDeepLink(Uri? uri) {
  return uri != null &&
      uri.scheme == 'petconecta' &&
      (uri.host == 'reset-password' || uri.host == 'reset-pass');
}

const authForest = Color(0xFF174B3A);
const authEmerald = Color(0xFF23845B);
const authCream = Color(0xFFF8F7F2);
const authGold = Color(0xFFC6A66B);
const authMuted = Color(0xFF78847D);

class AuthGate extends StatefulWidget {
  final WidgetBuilder homeBuilder;
  const AuthGate({super.key, required this.homeBuilder});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _recoveringPassword = false;

  @override
  void initState() {
    super.initState();
    _recoveringPassword = passwordRecoveryNotifier.value;
    passwordRecoveryNotifier.addListener(_handlePasswordRecoveryChange);
  }

  void _handlePasswordRecoveryChange() {
    if (!mounted) return;
    final recovering = passwordRecoveryNotifier.value;
    if (_recoveringPassword != recovering) {
      setState(() => _recoveringPassword = recovering);
    }
  }

  @override
  void dispose() {
    passwordRecoveryNotifier.removeListener(_handlePasswordRecoveryChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!supabaseInitialized) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              supabaseInitializationError ??
                  'No se pudo conectar con Supabase. Revisá la configuración de la aplicación.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    if (_recoveringPassword) return const PasswordRecoveryScreen();

    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        if (Supabase.instance.client.auth.currentSession != null) {
          return widget.homeBuilder(context);
        }
        return const AuthScreen();
      },
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isLogin = true;
  bool _loading = false;
  bool _hidePassword = true;
  bool _acceptedTerms = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _submit() async {
    if (!_isLogin && !_acceptedTerms) {
      _showMessage('Antes de registrarte, aceptá los términos y la política de privacidad.');
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);

    try {
      final auth = Supabase.instance.client.auth;
      if (_isLogin) {
        await auth.signInWithPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
        _showMessage('¡Bienvenido a PET CONECTA!');
      } else {
        final response = await auth.signUp(
          email: _emailController.text.trim(),
          password: _passwordController.text,
          emailRedirectTo: 'petconecta://login-callback/',
          data: {'full_name': _nameController.text.trim()},
        );
        if (response.session == null) {
          _showMessage(
            'Registro realizado. Revisá tu correo y confirmá la cuenta antes de iniciar sesión.',
          );
        } else {
          _showMessage('¡Tu cuenta fue creada correctamente!');
        }
      }
    } on AuthException catch (error) {
      _showMessage(_friendlyAuthError(error.message));
    } catch (_) {
      _showMessage('No se pudo completar la operación. Revisá tu conexión e intentá nuevamente.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resetPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      _showMessage('Ingresá tu correo electrónico para recuperar la contraseña.');
      return;
    }
    setState(() => _loading = true);
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        email,
        redirectTo: 'petconecta://reset-password/',
      );
      _showMessage(
        'Si el correo está registrado, recibirás un enlace para crear una contraseña nueva. Revisá también Spam.',
      );
    } on AuthException catch (error) {
      _showMessage(_friendlyAuthError(error.message));
    } catch (_) {
      _showMessage('No se pudo enviar el correo. Intentá nuevamente más tarde.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openLegalPage(String page) async {
    final uri = Uri.parse(
      'https://gomezdiegomanu-del.github.io/Pet-Conecta/$page',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  String _friendlyAuthError(String message) {
    final value = message.toLowerCase();
    if (value.contains('invalid login credentials')) {
      return 'Correo o contraseña incorrectos.';
    }
    if (value.contains('email not confirmed')) {
      return 'Primero confirmá tu correo desde el enlace que te enviamos.';
    }
    if (value.contains('user already registered')) {
      return 'Ese correo ya tiene una cuenta. Iniciá sesión o recuperá tu contraseña.';
    }
    if (value.contains('password')) {
      return 'La contraseña no cumple los requisitos. Usá al menos 8 caracteres.';
    }
    return message;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: authCream,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(25),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Column(
                children: [
                  const SizedBox(height: 25),
                  Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      color: authForest,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: const Icon(Icons.pets_rounded, color: authGold, size: 53),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'PET CONECTA',
                    style: TextStyle(
                      color: authForest,
                      fontSize: 29,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Un mundo para ellos',
                    style: TextStyle(color: authMuted, fontSize: 16),
                  ),
                  const SizedBox(height: 32),
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(25),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _isLogin ? '¡Qué bueno verte!' : 'Creá tu cuenta',
                            style: const TextStyle(
                              color: authForest,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            _isLogin
                                ? 'Ingresá para continuar'
                                : 'Unite a nuestra comunidad',
                            style: const TextStyle(color: authMuted),
                          ),
                          const SizedBox(height: 25),
                          if (!_isLogin) ...[
                            _field(
                              controller: _nameController,
                              label: 'Nombre completo',
                              icon: Icons.person_outline,
                              validator: (value) =>
                                  value == null || value.trim().isEmpty
                                      ? 'Ingresá tu nombre'
                                      : null,
                            ),
                            const SizedBox(height: 16),
                          ],
                          _field(
                            controller: _emailController,
                            label: 'Correo electrónico',
                            icon: Icons.email_outlined,
                            keyboardType: TextInputType.emailAddress,
                            validator: (value) =>
                                value == null || value.trim().isEmpty
                                    ? 'Ingresá tu correo electrónico'
                                    : null,
                          ),
                          const SizedBox(height: 16),
                          _field(
                            controller: _passwordController,
                            label: 'Contraseña',
                            icon: Icons.lock_outline,
                            obscureText: _hidePassword,
                            suffix: IconButton(
                              onPressed: () => setState(
                                () => _hidePassword = !_hidePassword,
                              ),
                              icon: Icon(
                                _hidePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'Ingresá una contraseña';
                              }
                              if (!_isLogin) {
                                if (value.length < 8) {
                                  return 'Usá al menos 8 caracteres';
                                }
                              }
                              return null;
                            },
                          ),
                          if (!_isLogin) ...[
                            CheckboxListTile(
                              value: _acceptedTerms,
                              onChanged: _loading
                                  ? null
                                  : (value) => setState(
                                        () => _acceptedTerms = value ?? false,
                                      ),
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              dense: true,
                              title: const Text(
                                'Acepto los términos y la política de privacidad',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                            Wrap(
                              alignment: WrapAlignment.center,
                              children: [
                                TextButton(
                                  onPressed: () => _openLegalPage('terms.html'),
                                  child: const Text('Leer términos'),
                                ),
                                TextButton(
                                  onPressed: () => _openLegalPage('privacy.html'),
                                  child: const Text('Leer privacidad'),
                                ),
                              ],
                            ),
                          ],
                          if (_isLogin)
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: _loading ? null : _resetPassword,
                                child: const Text('¿Olvidaste tu contraseña?'),
                              ),
                            ),
                          const SizedBox(height: 25),
                          SizedBox(
                            height: 54,
                            child: ElevatedButton(
                              onPressed: _loading ? null : _submit,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: authForest,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(15),
                                ),
                              ),
                              child: _loading
                                  ? const CircularProgressIndicator(color: Colors.white)
                                  : Text(
                                      _isLogin ? 'INICIAR SESIÓN' : 'CREAR CUENTA',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 1,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          TextButton(
                            onPressed: _loading
                                ? null
                                : () {
                                    setState(() {
                                      _isLogin = !_isLogin;
                                      _acceptedTerms = false;
                                    });
                                    _formKey.currentState?.reset();
                                  },
                            child: Text(
                              _isLogin
                                  ? '¿No tenés cuenta? Crear cuenta'
                                  : '¿Ya tenés cuenta? Iniciar sesión',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: authEmerald,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 25),
                  const Text(
                    'Conectá, cuidá y compartí.',
                    style: TextStyle(color: authMuted, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    bool obscureText = false,
    Widget? suffix,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: keyboardType,
      obscureText: obscureText,
      autocorrect: false,
      enableSuggestions: !obscureText,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: authEmerald),
        suffixIcon: suffix,
        filled: true,
        fillColor: authCream,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        errorMaxLines: 2,
      ),
    );
  }
}

class PasswordRecoveryScreen extends StatefulWidget {
  const PasswordRecoveryScreen({super.key});

  @override
  State<PasswordRecoveryScreen> createState() => _PasswordRecoveryScreenState();
}

class _PasswordRecoveryScreenState extends State<PasswordRecoveryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _loading = false;
  bool _hidePassword = true;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _savePassword() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final auth = Supabase.instance.client.auth;
      if (auth.currentSession == null) {
        passwordRecoveryNotifier.value = false;
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('El enlace venció o ya fue utilizado. Solicitá uno nuevo desde ¿Olvidaste tu contraseña?'),
          ),
        );
        return;
      }

      await auth.updateUser(
        UserAttributes(password: _passwordController.text),
      );

      // The password has already been changed. A sign-out failure must not
      // misreport the successful password update to the user.
      try {
        await auth.signOut();
      } catch (error) {
        debugPrint('La contraseña se actualizó; no se pudo cerrar la sesión: $error');
      }
      passwordRecoveryNotifier.value = false;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Contraseña actualizada. Ya podés iniciar sesión.')),
      );
    } on AuthException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo cambiar la contraseña. Solicitá un enlace nuevo e intentá otra vez.')),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: authCream,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Card(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Icon(Icons.lock_reset_rounded, color: authForest, size: 58),
                        const SizedBox(height: 16),
                        const Text(
                          'Crear nueva contraseña',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: authForest, fontSize: 23, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Ingresá una contraseña nueva para volver a tu cuenta.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: authMuted),
                        ),
                        const SizedBox(height: 24),
                        TextFormField(
                          controller: _passwordController,
                          obscureText: _hidePassword,
                          autocorrect: false,
                          decoration: InputDecoration(
                            labelText: 'Nueva contraseña',
                            prefixIcon: const Icon(Icons.lock_outline, color: authEmerald),
                            suffixIcon: IconButton(
                              onPressed: () => setState(() => _hidePassword = !_hidePassword),
                              icon: Icon(_hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.length < 8) {
                              return 'Usá al menos 8 caracteres';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _confirmController,
                          obscureText: _hidePassword,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Repetir contraseña',
                            prefixIcon: Icon(Icons.lock_outline, color: authEmerald),
                          ),
                          validator: (value) => value != _passwordController.text
                              ? 'Las contraseñas no coinciden'
                              : null,
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            onPressed: _loading ? null : _savePassword,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: authForest,
                              foregroundColor: Colors.white,
                            ),
                            child: _loading
                                ? const CircularProgressIndicator(color: Colors.white)
                                : const Text('GUARDAR NUEVA CONTRASEÑA'),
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
      ),
    );
  }
}
