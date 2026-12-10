
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_screen.dart';
import 'profile_screen.dart';
import 'adoptions_screen.dart';
import 'veterinary_services_screen.dart';
import 'lost_found_screen.dart';
import 'additional_modules_screen.dart';

const forest = Color(0xFF174B3A);
const emerald = Color(0xFF23845B);
const mint = Color(0xFFE5F0E9);
const cream = Color(0xFFF8F7F2);
const gold = Color(0xFFC6A66B);
const ink = Color(0xFF24342D);
const muted = Color(0xFF78847D);


Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const url = String.fromEnvironment('SUPABASE_URL');
  const publishableKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  bool supabaseInitialized = false;

  if (url.isNotEmpty && publishableKey.isNotEmpty) {
    await Supabase.initialize(
      url: url,
      publishableKey: publishableKey,
    );
    supabaseInitialized = true;
  }

  runApp(
    PetConectaApp(supabaseInitialized: supabaseInitialized),
  );
}
class PetConectaApp extends StatelessWidget {
  final bool supabaseInitialized;

  const PetConectaApp({
    super.key,
    this.supabaseInitialized = false,
  });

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
      ),
      home: AuthGate(
        supabaseInitialized: supabaseInitialized,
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

  const PetSection({
    required this.title,
    required this.subtitle,
    required this.description,
    required this.icon,
    required this.features,
    required this.imageUrl,
  });
}

const sections = <PetSection>[
  PetSection(
    title: 'Inicio',
    subtitle: 'Todo para tu mascota',
    description: 'Bienvenido a PET CONECTA.',
    icon: Icons.home_rounded,
    imageUrl: 'https://images.pexels.com/photos/30880526/pexels-photo-30880526.jpeg?auto=compress&cs=tinysrgb&w=1200',
    features: [],
  ),
  PetSection(
    title: 'PET MATCH',
    subtitle: 'Nuevas conexiones',
    description: 'Encontrá compañeros compatibles para tu mascota.',
    icon: Icons.favorite_rounded,
    imageUrl: 'https://images.pexels.com/photos/27356089/pexels-photo-27356089.jpeg?auto=compress&cs=tinysrgb&w=900',
    features: [
      'Descubrir mascotas',
      'Preferencias de búsqueda',
      'Me gusta y coincidencias',
    ],
  ),
  PetSection(
    title: 'Veterinaria',
    subtitle: 'Cuidamos su salud',
    description: 'Encontrá profesionales y centros veterinarios.',
    icon: Icons.medical_services_rounded,
    imageUrl: 'https://images.pexels.com/photos/7121992/pexels-photo-7121992.jpeg?auto=compress&cs=tinysrgb&w=900',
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
    imageUrl: 'https://images.pexels.com/photos/29261220/pexels-photo-29261220.jpeg?auto=compress&cs=tinysrgb&w=900',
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
    imageUrl: 'https://images.pexels.com/photos/30908864/pexels-photo-30908864.jpeg?auto=compress&cs=tinysrgb&w=900',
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
    imageUrl: 'https://images.pexels.com/photos/27356089/pexels-photo-27356089.jpeg?auto=compress&cs=tinysrgb&w=900',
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
    imageUrl: 'https://images.pexels.com/photos/30880526/pexels-photo-30880526.jpeg?auto=compress&cs=tinysrgb&w=900',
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
    imageUrl: 'https://images.pexels.com/photos/30908864/pexels-photo-30908864.jpeg?auto=compress&cs=tinysrgb&w=900',
    features: [
      'Mis datos',
      'Mis mascotas',
      'Configuración de cuenta',
    ],
  ),
  PetSection(
    title: 'Comunidad',
    subtitle: 'Una comunidad que conecta',
    description: 'Compartí experiencias y conectá con otras familias.',
    icon: Icons.groups_rounded,
    imageUrl: 'https://images.pexels.com/photos/27356089/pexels-photo-27356089.jpeg?auto=compress&cs=tinysrgb&w=900',
    features: ['Publicaciones', 'Historias de mascotas', 'Consejos y consultas'],
  ),
  PetSection(
    title: 'Administración',
    subtitle: 'Gestión de la plataforma',
    description: 'Herramientas privadas para administrar PET CONECTA.',
    icon: Icons.admin_panel_settings_rounded,
    imageUrl: 'https://images.pexels.com/photos/30908864/pexels-photo-30908864.jpeg?auto=compress&cs=tinysrgb&w=900',
    features: ['Indicadores', 'Moderación', 'Gestión de contenidos'],
  ),
];

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int selected = 0;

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
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Las notificaciones estarán disponibles próximamente.'),
                ),
              );
            },
            icon: const Icon(
              Icons.notifications_none_rounded,
              color: forest,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: selected == 0
          ? buildHome()
          : selected == 1
              ? const PetMatchScreen()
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
                                      ? const ProfileScreen()
                                      : selected == 8
                                          ? const CommunityScreen()
                                          : selected == 9
                                              ? const AdminScreen()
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
            label: 'Match',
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
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: forest,
              image: DecorationImage(
                image: NetworkImage(sections[0].imageUrl, headers: const {'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/120.0.0.0 Mobile Safari/537.36', 'Accept': 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8'}),
                fit: BoxFit.cover,
                colorFilter: ColorFilter.mode(
                  forest.withValues(alpha: 0.78),
                  BlendMode.darken,
                ),
              ),
              borderRadius: BorderRadius.circular(26),
            ),
            child: Stack(
              children: [
                Positioned(
                  right: -12,
                  bottom: -18,
                  child: Icon(
                    Icons.pets_rounded,
                    size: 120,
                    color: Colors.white.withValues(alpha: 0.09),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: const Text(
                        'UN MUNDO PARA ELLOS',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Todo para tu mascota,\nen un solo lugar.',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 25,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Conectamos familias, profesionales,\ncomercios y refugios.',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 20),
                    OutlinedButton(
                      onPressed: () => openSection(1),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: forest,
                        backgroundColor: Colors.white,
                        side: BorderSide.none,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                      ),
                      child: const Text(
                        'Explorar PET MATCH',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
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
                '9 secciones',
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
            itemCount: sections.length - 1,
            gridDelegate:
                const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 13,
              mainAxisSpacing: 13,
              childAspectRatio: 1.16,
            ),
            itemBuilder: (context, index) {
              final section = sections[index + 1];
              return ModuleCard(
                section: section,
                onTap: () => openSection(index + 1),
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
              image: DecorationImage(
                image: NetworkImage(section.imageUrl, headers: const {'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/120.0.0.0 Mobile Safari/537.36', 'Accept': 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8'}),
                fit: BoxFit.cover,
                colorFilter: ColorFilter.mode(
                  forest.withValues(alpha: 0.78),
                  BlendMode.darken,
                ),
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
                    fontSize: 27,
                    fontWeight: FontWeight.w800,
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
                border: Border.all(color: const Color(0xFFE8EAE3)),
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
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: forest,
            image: DecorationImage(
              image: NetworkImage(section.imageUrl, headers: const {'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/120.0.0.0 Mobile Safari/537.36', 'Accept': 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8'}),
              fit: BoxFit.cover,
              colorFilter: ColorFilter.mode(
                forest.withValues(alpha: 0.68),
                BlendMode.darken,
              ),
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE8EAE3)),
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
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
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
                  fontSize: 10,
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




