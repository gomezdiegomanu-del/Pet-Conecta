
import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'auth_screen.dart';
import 'profile_screen.dart';
import 'adoptions_screen.dart';
import 'veterinary_services_screen.dart';
import 'lost_found_screen.dart';
import 'additional_modules_screen.dart';
import 'public_announcements.dart';
import 'notifications_screen.dart';

const forest = Color(0xFF174B3A);
const emerald = Color(0xFF23845B);
const mint = Color(0xFFE5F0E9);
const cream = Color(0xFFF8F7F2);
const gold = Color(0xFFC6A66B);
const ink = Color(0xFF24342D);
const muted = Color(0xFF78847D);

ImageProvider<Object> _sectionImage(String path) {
  if (path.startsWith('assets/')) return AssetImage(path);
  return NetworkImage(path);
}

Uri? _initialAppLink;
StreamSubscription<AuthState>? _authStateSubscription;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Read, but do not consume, the cold-start URI. Supabase still processes
  // the callback and exchanges its code for a session during initialization.
  try {
    _initialAppLink = await AppLinks().getInitialLink();
  } catch (error) {
    debugPrint('No se pudo leer el enlace inicial: $error');
  }

  const url = String.fromEnvironment('SUPABASE_URL');
  const publishableKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  try {
    if (url.isEmpty || publishableKey.isEmpty) {
      supabaseInitializationError =
          'Falta configurar la URL o la clave pública de Supabase.';
    } else {
      await Supabase.initialize(
        url: url,
        publishableKey: publishableKey,
      );
      supabaseInitialized = true;
      supabaseInitializationError = null;

      final auth = Supabase.instance.client.auth;
      // Subscribe before runApp so a recovery event is never lost while
      // AuthGate is still being created.
      _authStateSubscription = auth.onAuthStateChange.listen(
        (state) {
          if (state.event == AuthChangeEvent.passwordRecovery) {
            passwordRecoveryNotifier.value = true;
          } else if (state.event == AuthChangeEvent.signedOut) {
            passwordRecoveryNotifier.value = false;
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('Error en el estado global de autenticación: $error');
        },
      );

      // On a cold start, route to the password form only if Supabase has
      // successfully established the recovery session from the callback.
      if (isPasswordRecoveryDeepLink(_initialAppLink) &&
          auth.currentSession != null) {
        passwordRecoveryNotifier.value = true;
      }
    }
  } catch (error) {
    supabaseInitialized = false;
    supabaseInitializationError =
        'No se pudo iniciar la conexión con Supabase: $error';
  }

  runApp(const PetConectaApp());
}

class PetConectaApp extends StatelessWidget {
  const PetConectaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PET CONECTA',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: cream,
        colorScheme: ColorScheme.fromSeed(
          seedColor: emerald,
          primary: emerald,
          surface: cream,
        ),
        fontFamily: 'Roboto',
        textTheme: const TextTheme(
          displayLarge: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, height: 1.12, letterSpacing: -0.6),
          displayMedium: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, height: 1.15, letterSpacing: -0.4),
          headlineLarge: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, height: 1.2, letterSpacing: -0.2),
          headlineMedium: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, height: 1.2),
          titleLarge: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.25),
          titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.3),
          titleSmall: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, height: 1.3),
          bodyLarge: TextStyle(fontSize: 15, height: 1.45),
          bodyMedium: TextStyle(fontSize: 14, height: 1.4),
          bodySmall: TextStyle(fontSize: 12, height: 1.35),
          labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 0.2),
          labelMedium: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.2),
        ).apply(bodyColor: ink, displayColor: ink),
        appBarTheme: const AppBarTheme(
          titleTextStyle: TextStyle(color: forest, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 0.2),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          labelStyle: const TextStyle(color: muted, fontSize: 13, fontWeight: FontWeight.w600),
          hintStyle: const TextStyle(color: muted, fontSize: 13),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: mint)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: mint)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: emerald, width: 1.6)),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: forest,
            foregroundColor: Colors.white,
            textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 0.2),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      ),
      home: AuthGate(
  homeBuilder: (context) => const HomeShell(),
),
    );
  }
}

class PetSection {
  final String title;
  final String subtitle;
  final String description;
  final IconData icon;
  final List<String> features;
  final String imageUrl;
  final bool showImage;

  const PetSection({
    required this.title,
    required this.subtitle,
    required this.description,
    required this.icon,
    required this.features,
    required this.imageUrl,
    this.showImage = true,
  });
}

const sections = <PetSection>[
  PetSection(
    title: 'Inicio',
    subtitle: 'Todo para tu mascota',
    description: 'Bienvenido a PET CONECTA.',
    icon: Icons.home_rounded,
    imageUrl: 'assets/images/inicio.jpg',
    features: [],
  ),
  PetSection(
    title: 'NOVIO/A',
    subtitle: 'Nuevas conexiones',
    description: 'Descubrí mascotas y conectá con personas de todo el país.',
    icon: Icons.favorite_rounded,
    imageUrl: 'assets/images/novio_a.jpg',
    features: [
      'Descubrir mascotas',
      'Preferencias de búsqueda',
      'Intereses y conexiones',
    ],
  ),
  PetSection(
    title: 'Veterinaria',
    subtitle: 'Cuidamos su salud',
    description: 'Encontrá profesionales y centros veterinarios.',
    icon: Icons.medical_services_rounded,
    imageUrl: 'assets/images/veterinaria.jpg',
    features: [
      'Buscar veterinarias',
      'Consultar profesionales',
      'Solicitar turnos',
    ],
  ),
  PetSection(
    title: 'PET SHOP',
    subtitle: 'Todo lo que necesita',
    description: 'Productos para el cuidado y bienestar animal.',
    icon: Icons.shopping_bag_rounded,
    imageUrl: 'assets/images/pet_shop.jpg',
    features: [
      'Alimentos',
      'Accesorios',
      'Higiene y cuidado',
    ],
  ),
  PetSection(
    title: 'Servicios',
    subtitle: 'Profesionales cerca tuyo',
    description: 'Servicios especializados para tus mascotas.',
    icon: Icons.pets_rounded,
    imageUrl: 'assets/images/veterinaria.jpg',
    features: [
      'Peluquerías',
      'Paseadores',
      'Hoteles y cuidadores',
    ],
  ),
  PetSection(
    title: 'Mascotas perdidas',
    subtitle: 'Ayudemos a que vuelvan a casa',
    description: 'Publicá y encontrá avisos de mascotas perdidas o encontradas.',
    icon: Icons.search_rounded,
    imageUrl: 'assets/images/mascotas_perdidas.jpg',
    features: [
      'Publicaciones',
      'Historias de mascotas',
      'Mascotas perdidas',
    ],
  ),
  PetSection(
    title: 'Adopciones',
    subtitle: 'Cambiar una vida',
    description: 'Conocé mascotas que buscan un hogar responsable.',
    icon: Icons.volunteer_activism_rounded,
    imageUrl: 'assets/images/adopciones.jpg',
    features: [
      'Mascotas en adopción',
      'Refugios y rescatistas',
      'Solicitudes de adopción',
    ],
  ),
  PetSection(
    title: 'Mi perfil',
    subtitle: 'Tu espacio personal',
    description: 'Administrá tu cuenta y los perfiles de tus mascotas.',
    icon: Icons.person_rounded,
    imageUrl: 'assets/images/inicio.jpg',
    features: [
      'Mis datos',
      'Mis mascotas',
      'Configuración de cuenta',
    ],
    showImage: false,
  ),
  PetSection(
    title: 'Comunidad',
    subtitle: 'Una comunidad que conecta',
    description: 'Compartí experiencias y conectá con otras familias.',
    icon: Icons.groups_rounded,
    imageUrl: 'assets/images/comunidad.jpg',
    features: ['Publicaciones', 'Historias de mascotas', 'Consejos y consultas'],
  ),
  PetSection(
    title: 'Administración',
    subtitle: 'Gestión de la plataforma',
    description: 'Herramientas privadas para administrar PET CONECTA.',
    icon: Icons.admin_panel_settings_rounded,
    imageUrl: 'assets/images/inicio.jpg',
    features: ['Indicadores', 'Moderación', 'Gestión de contenidos'],
    showImage: false,
  ),
];


class HomeAdvertisingCarousel extends StatefulWidget {
  const HomeAdvertisingCarousel({super.key});

  @override
  State<HomeAdvertisingCarousel> createState() => _HomeAdvertisingCarouselState();
}

class _HomeAdvertisingCarouselState extends State<HomeAdvertisingCarousel> {
  final _db = Supabase.instance.client;
  final List<Map<String, dynamic>> _slides = [];
  int _index = 0;
  Timer? _timer;

  static const List<Map<String, String>> _petConectaPromos = [
    {
      'title': 'TODO PARA ELLOS, EN UN SOLO LUGAR',
      'body': 'Perfil de tu mascota, servicios y comunidad para acompañarla cada día.',
      'image_url': 'https://cdn.creativeclaw.co/u/93ae832c/images/7ab64e3e-adee-4af5-af5e-fc2a83856293.jpg',
    },
    {
      'title': 'CONECTAR TAMBIÉN ES AYUDAR',
      'body': 'Descubrí adopciones y compartí avisos de mascotas perdidas o encontradas.',
      'image_url': 'https://cdn.creativeclaw.co/u/93ae832c/images/7e754b67-6829-400d-8161-4c50ad7befbe.jpg',
    },
    {
      'title': 'VÍNCULOS MÁS RESPONSABLES',
      'body': 'Explorá NOVIO/A. Cada mascota participa solo cuando su responsable lo decide.',
      'image_url': 'https://cdn.creativeclaw.co/u/93ae832c/images/d3cb67a6-41f4-4031-824b-20ead5272911.jpg',
    },
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final promos = _petConectaPromos
        .map((item) => <String, dynamic>{'institutional': true, ...item})
        .toList();
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final rows = await _db
          .from('app_announcements')
          .select('id,title,body,image_url,link_url,advertiser_name,whatsapp,display_seconds')
          .eq('active', true)
          .eq('status', 'active')
          .lte('starts_at', now)
          .gt('expires_at', now)
          .order('created_at');
      if (!mounted) return;
      _slides
        ..clear()
        ..addAll(promos)
        ..addAll(List<Map<String, dynamic>>.from(rows));
    } catch (_) {
      if (!mounted) return;
      _slides
        ..clear()
        ..addAll(promos);
    }
    if (!mounted) return;
    setState(() => _index = 0);
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    if (_slides.isEmpty) return;
    final slide = _slides[_index];
    final seconds = slide['institutional'] == true
        ? 7
        : ((slide['display_seconds'] as num?)?.toInt() ?? 10).clamp(5, 120).toInt();
    _timer = Timer(Duration(seconds: seconds), () {
      if (!mounted) return;
      setState(() => _index = (_index + 1) % _slides.length);
      _schedule();
    });
  }

  Future<void> _open(Map<String, dynamic> slide) async {
    final raw = slide['link_url']?.toString();
    if (raw == null || raw.trim().isEmpty) return;
    final uri = Uri.tryParse(raw.trim());
    if (uri != null && uri.hasScheme) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_slides.isEmpty) return const SizedBox(height: 210);
    final slide = _slides[_index];
    final institutional = slide['institutional'] == true;
    final imageUrl = slide['image_url']?.toString();
    final hasImage = imageUrl != null && imageUrl.isNotEmpty;
    return GestureDetector(
      onTap: institutional ? null : () => _open(slide),
      child: Container(
        height: 218,
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: forest,
          borderRadius: BorderRadius.circular(26),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (hasImage)
              Image.network(
                imageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [forest, emerald],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                ),
              )
            else
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [forest, emerald],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    forest.withValues(alpha: 0.88),
                    forest.withValues(alpha: 0.42),
                    Colors.transparent,
                  ],
                  stops: const [0, 0.58, 1],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                        decoration: BoxDecoration(
                          color: gold,
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: Text(
                          institutional ? 'PET CONECTA' : 'ANUNCIANTE',
                          style: const TextStyle(
                            color: forest,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '\${_index + 1}/\${_slides.length}',
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const Spacer(),
                  SizedBox(
                    width: MediaQuery.of(context).size.width * 0.68,
                    child: Text(
                      slide['title']?.toString() ?? slide['advertiser_name']?.toString() ?? 'Anuncio',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        height: 1.08,
                        fontWeight: FontWeight.w900,
                        shadows: [Shadow(color: Colors.black45, blurRadius: 8)],
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  SizedBox(
                    width: MediaQuery.of(context).size.width * 0.68,
                    child: Text(
                      slide['body']?.toString().isNotEmpty == true
                          ? slide['body'].toString()
                          : (slide['advertiser_name']?.toString() ?? 'Conocé este comercio'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.3),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int selected = 0;
  bool _openPetFormOnProfile = false;
  bool _isAdmin = false;

  @override
  void initState() {
    super.initState();
    _loadAdminAccess();
  }

  Future<void> _loadAdminAccess() async {
    final client = Supabase.instance.client;
    try {
      // Use the secured database authorization function instead of reading
      // admin_users directly, because that table is protected by RLS.
      var user = client.auth.currentUser;
      if (user == null) {
        final session = client.auth.currentSession;
        if (session != null) user = session.user;
      }
      if (user == null) {
        if (mounted) setState(() => _isAdmin = false);
        return;
      }

      final result = await client.rpc('is_admin');
      final isAdmin = result == true;
      if (mounted) setState(() => _isAdmin = isAdmin);
      debugPrint('Acceso de administración verificado para ${user.email}: $isAdmin');
    } catch (error) {
      debugPrint('No se pudo verificar el acceso de administración: $error');
      if (mounted) setState(() => _isAdmin = false);
    }
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cerrar sesión'),
        content: const Text('¿Querés salir de tu cuenta de PET CONECTA?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo cerrar la sesión: $error')),
      );
    }
  }

  int get navigationIndex {
    if (selected == 0) return 0;
    if (selected == 1) return 1;
    if (selected == 7) return 3;
    return 2;
  }

  void openSection(int index) {
    setState(() => selected = index);
  }

  void onNavigationSelected(int index) {
    const destinations = [0, 1, 4, 7];
    openSection(destinations[index]);
  }

  @override
  Widget build(BuildContext context) {
    final section = sections[selected];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: cream,
        surfaceTintColor: cream,
        elevation: 0,
        titleSpacing: 20,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: forest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.pets_rounded,
                color: Colors.white,
                size: 23,
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'PET CONECTA',
              style: TextStyle(
                color: forest,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.1,
                fontSize: 18,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Notificaciones',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const NotificationsScreen(),
                ),
              );
            },
            icon: const Icon(
              Icons.notifications_none_rounded,
              color: forest,
            ),
          ),
          TextButton.icon(
            onPressed: _confirmSignOut,
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Salir'),
            style: TextButton.styleFrom(
              foregroundColor: forest,
              textStyle: const TextStyle(fontWeight: FontWeight.w800),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: selected == 0
          ? buildHome()
          : selected == 1
              ? PetMatchScreen(onPublishPet: () => setState(() { selected = 7; _openPetFormOnProfile = true; }))
              : selected == 2
                  ? const VeterinaryServicesScreen()
                  : selected == 3
                      ? const PetShopScreen()
                      : selected == 4
                          ? const VeterinaryServicesScreen(servicesMode: true)
                          : selected == 5
                              ? const LostFoundScreen()
                              : selected == 6
                                  ? const AdoptionsScreen()
                                  : selected == 7
                                      ? ProfileScreen(openAddPetOnStart: _openPetFormOnProfile, onAddPetFormOpened: () { _openPetFormOnProfile = false; })
                                      : selected == 8
                                          ? const CommunityScreen()
                                          : selected == 9
                                              ? (_isAdmin ? const AdminScreen() : buildHome())
                                              : buildModule(section),
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        indicatorColor: mint,
        selectedIndex: navigationIndex,
        onDestinationSelected: onNavigationSelected,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Inicio',
          ),
          NavigationDestination(
            icon: Icon(Icons.favorite_border_rounded),
            selectedIcon: Icon(Icons.favorite_rounded),
            label: 'Conexiones',
          ),
          NavigationDestination(
            icon: Icon(Icons.pets_outlined),
            selectedIcon: Icon(Icons.pets_rounded),
            label: 'Servicios',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Perfil',
          ),
        ],
      ),
    );
  }

  Widget buildHome() {
    final visibleSections = sections.asMap().entries
        .where((entry) => entry.key > 0 && (entry.key != 9 || _isAdmin))
        .toList();
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const HomeAdvertisingCarousel(),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: () async {
                final uri = Uri.parse('https://gomezdiegomanu-del.github.io/Pet-Conecta/asociarse.html#auspiciantes');
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              },
              icon: const Icon(Icons.campaign_outlined, size: 16),
              label: const Text('Auspiciantes'),
              style: OutlinedButton.styleFrom(
                foregroundColor: forest,
                side: const BorderSide(color: mint),
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const PublicAnnouncements(),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Explorá nuestros módulos',
                style: TextStyle(
                  color: ink,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                '${visibleSections.length} secciones',
                style: TextStyle(
                  color: muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: visibleSections.length,
            gridDelegate:
                const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 13,
              mainAxisSpacing: 13,
              childAspectRatio: 1.16,
            ),
            itemBuilder: (context, index) {
              final entry = visibleSections[index];
              final section = entry.value;
              return ModuleCard(
                section: section,
                onTap: () => openSection(entry.key),
              );
            },
          ),
          const SizedBox(height: 26),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFFF0EBDD),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.favorite_rounded,
                  color: forest,
                  size: 28,
                ),
                const SizedBox(width: 13),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ellos son parte de nuestra familia',
                        style: TextStyle(
                          color: forest,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Conectá, cuidá y compartí.',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_forward_ios_rounded,
                    color: forest, size: 15),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget buildModule(PetSection section) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: forest,
              image: section.showImage
                  ? DecorationImage(
                      image: _sectionImage(section.imageUrl),
                      fit: BoxFit.cover,
                      colorFilter: ColorFilter.mode(
                        forest.withValues(alpha: 0.18),
                        BlendMode.darken,
                      ),
                    )
                  : null,
              gradient: section.showImage
                  ? null
                  : const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [forest, emerald, Color(0xFF123A2E)],
                    ),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(section.icon, color: gold, size: 38),
                const SizedBox(height: 18),
                Text(
                  section.subtitle,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  section.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.35,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  section.description,
                  style: const TextStyle(
                    color: Colors.white,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          const Text(
            'Descubrí lo que podés hacer',
            style: TextStyle(
              color: ink,
              fontWeight: FontWeight.w800,
              fontSize: 18,
            ),
          ),
          const SizedBox(height: 14),
          ...section.features.map(
            (feature) => Container(
              margin: const EdgeInsets.only(bottom: 11),
              padding: const EdgeInsets.all(17),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(17),
                border: Border.all(color: Colors.transparent),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_outline_rounded,
                      color: emerald),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Text(
                      feature,
                      style: const TextStyle(
                        color: ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: muted),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: mint,
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Estamos preparando esta experiencia',
                  style: TextStyle(
                    color: forest,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Este módulo ya tiene su estructura visual. '
                  'En las próximas etapas incorporaremos sus '
                  'funciones, formularios y conexión con la base de datos.',
                  style: TextStyle(
                    color: ink,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => openSection(0),
              icon: const Icon(Icons.home_rounded),
              label: const Text('Volver al inicio'),
            ),
          ),
        ],
      ),
    );
  }
}

class ModuleCard extends StatelessWidget {
  final PetSection section;
  final VoidCallback onTap;

  const ModuleCard({
    super.key,
    required this.section,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: forest,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: forest,
            image: section.showImage
                ? DecorationImage(
                    image: _sectionImage(section.imageUrl),
                    fit: BoxFit.cover,
                    colorFilter: ColorFilter.mode(
                      forest.withValues(alpha: 0.12),
                      BlendMode.darken,
                    ),
                  )
                : null,
            gradient: section.showImage
                ? null
                : const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [forest, emerald, Color(0xFF123A2E)],
                  ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Icon(section.icon, color: Colors.white, size: 25),
              const Spacer(),
              Text(
                section.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.25,
                  shadows: [Shadow(color: Colors.black54, blurRadius: 8)],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                section.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  shadows: [Shadow(color: Colors.black54, blurRadius: 8)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}






class AdvertisersScreen extends StatelessWidget {
  const AdvertisersScreen({super.key});

  Future<void> _openAssociationPage(BuildContext context) async {
    final uri = Uri.parse('https://gomezdiegomanu-del.github.io/Pet-Conecta/asociarse.html');
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir la página de adhesiones.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: forest,
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.campaign_rounded, color: gold, size: 42),
                SizedBox(height: 16),
                Text('Anunciá en PET CONECTA',
                    style: TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w800)),
                SizedBox(height: 10),
                Text('Acercá tu marca a personas que aman y cuidan a sus mascotas, con opciones de difusión local y nacional.',
                    style: TextStyle(color: Colors.white70, height: 1.5)),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const Text('Opciones para tu marca',
              style: TextStyle(color: forest, fontSize: 19, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          const ListTile(
            leading: Icon(Icons.location_on_rounded, color: emerald),
            title: Text('Publicidad local'),
            subtitle: Text('Llegá a usuarios de tu ciudad o zona.'),
          ),
          const ListTile(
            leading: Icon(Icons.public_rounded, color: emerald),
            title: Text('Publicidad nacional'),
            subtitle: Text('Difundí tu negocio o marca en distintas provincias.'),
          ),
          const ListTile(
            leading: Icon(Icons.insights_rounded, color: emerald),
            title: Text('Campañas y resultados'),
            subtitle: Text('Consultá opciones de visibilidad y seguimiento.'),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => _openAssociationPage(context),
              icon: const Icon(Icons.open_in_new_rounded),
              label: const Text('Conocer planes y asociarme'),
            ),
          ),
        ],
      ),
    );
  }
}
