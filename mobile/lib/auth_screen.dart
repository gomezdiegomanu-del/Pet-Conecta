import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

bool supabaseInitialized = false;
String? supabaseInitializationError;

const authForest = Color(0xFF174B3A);
const authEmerald = Color(0xFF23845B);
const authCream = Color(0xFFF8F7F2);
const authGold = Color(0xFFC6A66B);
const authMuted = Color(0xFF78847D);

class AuthGate extends StatelessWidget {
  final WidgetBuilder homeBuilder;

  const AuthGate({
    super.key,
    required this.homeBuilder,
  });

  @override
  Widget build(BuildContext context) {
    if (!supabaseInitialized) {
      return Scaffold(
        body: Center(
          child: Text(
            supabaseInitializationError ??
                'No se pudo conectar con Supabase.\nRevisá la configuración de la aplicación.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = Supabase.instance.client.auth.currentSession;

        if (session != null) {
          return homeBuilder(context);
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

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);

    try {
      final auth = Supabase.instance.client.auth;

      if (_isLogin) {
        await auth.signInWithPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );

        if (!mounted) return;
        _showMessage('¡Bienvenido a PET CONECTA!');
      } else {
        final response = await auth.signUp(
          email: _emailController.text.trim(),
          password: _passwordController.text,
          emailRedirectTo: 'petconecta://login-callback/',
          data: {
            'full_name': _nameController.text.trim(),
          },
        );

        if (!mounted) return;

        if (response.session == null) {
          _showMessage(
            '¡Registro realizado! Revisá tu correo para confirmar tu cuenta.',
          );
        } else {
          _showMessage('¡Tu cuenta fue creada correctamente!');
        }
      }
    } on AuthException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (error) {
      if (mounted) {
        _showMessage('Ocurrió un error. Intentá nuevamente.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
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
                    child: const Icon(
                      Icons.pets_rounded,
                      color: authGold,
                      size: 53,
                    ),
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
                    style: TextStyle(
                      color: authMuted,
                      fontSize: 16,
                    ),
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
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return 'Ingresá tu nombre';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 16),
                          ],
                          _field(
                            controller: _emailController,
                            label: 'Correo electrónico',
                            icon: Icons.email_outlined,
                            keyboardType: TextInputType.emailAddress,
                            validator: (value) {
                              if (value == null ||
                                  !RegExp(r'^[^@]+@[^@]+\.[^@]+$')
                                      .hasMatch(value.trim())) {
                                return 'Ingresá un correo válido';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                          _field(
                            controller: _passwordController,
                            label: 'Contraseña',
                            icon: Icons.lock_outline,
                            obscureText: _hidePassword,
                            suffix: IconButton(
                              onPressed: () {
                                setState(() {
                                  _hidePassword = !_hidePassword;
                                });
                              },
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
                                if (!RegExp(r'^[A-Za-z0-9]+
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
                                  ? const CircularProgressIndicator(
                                      color: Colors.white,
                                    )
                                  : Text(
                                      _isLogin
                                          ? 'INICIAR SESIÓN'
                                          : 'CREAR CUENTA',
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
                    style: TextStyle(
                      color: authMuted,
                      fontSize: 13,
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
).hasMatch(value)) {
                                  return 'Usá solamente letras y números, sin símbolos';
                                }
                              } else if (value.length < 6) {
                                return 'La contraseña debe tener al menos 6 caracteres';
                              }
                              return null;
                            },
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
                                  ? const CircularProgressIndicator(
                                      color: Colors.white,
                                    )
                                  : Text(
                                      _isLogin
                                          ? 'INICIAR SESIÓN'
                                          : 'CREAR CUENTA',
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
                    style: TextStyle(
                      color: authMuted,
                      fontSize: 13,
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
