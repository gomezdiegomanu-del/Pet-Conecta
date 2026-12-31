import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'business_directory_screen.dart';
import 'announcements_admin_screen.dart';
import 'content_moderation.dart';

const _green = Color(0xFF174B3A);
const _mint = Color(0xFFE5F0E9);
const _muted = Color(0xFF78847D);

class PetMatchScreen extends StatefulWidget {
  final VoidCallback onPublishPet;
  const PetMatchScreen({super.key, required this.onPublishPet});
  @override
  State<PetMatchScreen> createState() => _PetMatchScreenState();
}

class _PetMatchScreenState extends State<PetMatchScreen> {
  final _db = Supabase.instance.client;
  List<Map<String, dynamic>> _pets = [];
  bool _loading = true;
  String? _error;
  final _search = TextEditingController();
  String _speciesFilter = 'all';
  String _sexFilter = 'all';
  String _breedFilter = '';
  String _provinceFilter = '';
  String _localityFilter = '';
  String _ageFilter = 'all';
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final user = _db.auth.currentUser;
      if (user == null)
        throw Exception('Iniciá sesión para descubrir mascotas.');
      final likedRows = await _db
          .from('pet_match_likes')
          .select('pet_id')
          .eq('sender_id', user.id);
      final likedIds = likedRows.map((row) => row['pet_id'].toString()).toSet();
      final blockedRows = await _db
          .from('user_blocks')
          .select('blocked_id')
          .eq('blocker_id', user.id);
      final blockedIds =
          blockedRows.map((row) => row['blocked_id'].toString()).toSet();
      // pets aplica RLS y solo devuelve las mascotas del usuario actual.
      // Así excluimos sus propias fichas sin exponer owner_id en el directorio público.
      final ownPetRows =
          await _db.from('pets').select('id').eq('owner_id', user.id);
      final ownPetIds = ownPetRows.map((row) => row['id'].toString()).toSet();
      final rows = await _db
          .from('pet_match_public')
          .select(
              'id,owner_id,name,photo_url,species,breed,sex,birth_date,description,created_at,province,locality,has_pedigree,vaccination_status,deworming_status,neutered')
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        _pets = List<Map<String, dynamic>>.from(rows)
            .where((pet) =>
                !likedIds.contains(pet['id'].toString()) &&
                !ownPetIds.contains(pet['id'].toString()) &&
                !blockedIds.contains(pet['owner_id']?.toString()))
            .toList();
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'No se pudieron cargar las mascotas: $e';
      });
    }
  }

  Future<void> _like(Map<String, dynamic> pet) async {
    final user = _db.auth.currentUser;
    if (user == null) return;
    try {
      await _db
          .from('pet_match_likes')
          .insert({'sender_id': user.id, 'pet_id': pet['id']});
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('¡Me gusta enviado!')));
      setState(() => _pets.removeWhere((p) => p['id'] == pet['id']));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo enviar el me gusta: $error')));
    }
  }

  String _speciesLabel(dynamic value) {
    switch (value?.toString()) {
      case 'dog':
        return 'Perro';
      case 'cat':
        return 'Gato';
      case 'other':
        return 'Otro';
      default:
        return 'Mascota';
    }
  }

  String _sexLabel(dynamic value) {
    switch (value?.toString()) {
      case 'female':
        return 'Hembra';
      case 'male':
        return 'Macho';
      case 'unknown':
        return 'No especificado';
      default:
        return 'No informado';
    }
  }

  int? _ageInYears(dynamic birthDate) {
    if (birthDate == null) return null;
    final date = DateTime.tryParse(birthDate.toString());
    if (date == null) return null;
    final now = DateTime.now();
    var years = now.year - date.year;
    if (now.month < date.month ||
        (now.month == date.month && now.day < date.day)) years--;
    return years < 0 ? null : years;
  }

  String _ageLabel(dynamic birthDate) {
    final years = _ageInYears(birthDate);
    if (years == null) return 'Edad no informada';
    if (years == 0) {
      final date = DateTime.tryParse(birthDate.toString())!;
      final months = (DateTime.now().difference(date).inDays / 30).floor();
      return months <= 0 ? 'Menos de 1 mes' : '$months ${months == 1 ? 'mes' : 'meses'}';
    }
    return '$years ${years == 1 ? 'año' : 'años'}';
  }

  List<Map<String, dynamic>> get _filteredPets {
    final query = _search.text.trim().toLowerCase();
    final breedQuery = _breedFilter.trim().toLowerCase();
    final provinceQuery = _provinceFilter.trim().toLowerCase();
    final localityQuery = _localityFilter.trim().toLowerCase();
    return _pets.where((pet) {
      final speciesOk = _speciesFilter == 'all' || pet['species'] == _speciesFilter;
      final sexOk = _sexFilter == 'all' || pet['sex'] == _sexFilter;
      final breed = (pet['breed'] ?? '').toString().toLowerCase();
      final breedOk = breedQuery.isEmpty || breed.contains(breedQuery);
      final province = (pet['province'] ?? '').toString().toLowerCase();
      final locality = (pet['locality'] ?? '').toString().toLowerCase();
      final provinceOk = provinceQuery.isEmpty || province.contains(provinceQuery);
      final localityOk = localityQuery.isEmpty || locality.contains(localityQuery);
      final age = _ageInYears(pet['birth_date']);
      final ageOk = switch (_ageFilter) {
        'puppy' => age != null && age < 1,
        'young' => age != null && age >= 1 && age < 3,
        'adult' => age != null && age >= 3 && age < 8,
        'senior' => age != null && age >= 8,
        _ => true,
      };
      final text = '${pet['name'] ?? ''} ${pet['breed'] ?? ''} ${pet['description'] ?? ''}'.toLowerCase();
      return speciesOk && sexOk && breedOk && provinceOk && localityOk && ageOk && (query.isEmpty || text.contains(query));
    }).toList();
  }

  @override
  Widget build(BuildContext context) => _page(
        'NOVIO/A',
        'Descubrí mascotas de todo el país y generá nuevas conexiones.',
        Icons.favorite_rounded,
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FilledButton.icon(
            onPressed: widget.onPublishPet,
            icon: const Icon(Icons.add_a_photo_outlined),
            label: const Text('Publicar mi mascota'),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_error != null)
            _retry(_error!, _load)
          else ...[
            const Text(
              'Herramienta de búsqueda',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: _green,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Todos los filtros son opcionales. Si no completás ninguno, vas a ver todas las publicaciones.',
              style: TextStyle(color: _muted, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Buscar por nombre, raza o descripción',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              onChanged: (value) => setState(() => _breedFilter = value),
              decoration: const InputDecoration(
                labelText: 'Raza que buscás (opcional)',
                hintText: 'Ej.: Labrador, Caniche, Siamés...',
                prefixIcon: Icon(Icons.pets),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              onChanged: (value) => setState(() => _provinceFilter = value),
              decoration: const InputDecoration(
                labelText: 'Provincia (opcional)',
                hintText: 'Dejá vacío para ver todas las provincias',
                prefixIcon: Icon(Icons.map_outlined),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              onChanged: (value) => setState(() => _localityFilter = value),
              decoration: const InputDecoration(
                labelText: 'Localidad (opcional)',
                hintText: 'Dejá vacío para ver todas las localidades',
                prefixIcon: Icon(Icons.location_city_outlined),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _speciesFilter,
              decoration: const InputDecoration(
                  labelText: 'Especie (opcional)', border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(
                    value: 'all', child: Text('Todas las especies')),
                DropdownMenuItem(value: 'dog', child: Text('Perros')),
                DropdownMenuItem(value: 'cat', child: Text('Gatos')),
                DropdownMenuItem(value: 'other', child: Text('Otros')),
              ],
              onChanged: (value) =>
                  setState(() => _speciesFilter = value ?? 'all'),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _sexFilter,
              decoration: const InputDecoration(
                  labelText: 'Sexo (opcional)', border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'all', child: Text('Cualquier sexo')),
                DropdownMenuItem(value: 'female', child: Text('Hembra')),
                DropdownMenuItem(value: 'male', child: Text('Macho')),
                DropdownMenuItem(
                    value: 'unknown', child: Text('No especificado')),
              ],
              onChanged: (value) => setState(() => _sexFilter = value ?? 'all'),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _ageFilter,
              decoration: const InputDecoration(
                labelText: 'Edad que preferís (opcional)',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'all', child: Text('Cualquier edad')),
                DropdownMenuItem(value: 'puppy', child: Text('Cachorro / menor de 1 año')),
                DropdownMenuItem(value: 'young', child: Text('Joven / 1 a 2 años')),
                DropdownMenuItem(value: 'adult', child: Text('Adulto / 3 a 7 años')),
                DropdownMenuItem(value: 'senior', child: Text('Senior / 8 años o más')),
              ],
              onChanged: (value) => setState(() => _ageFilter = value ?? 'all'),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => setState(() {
                _search.clear();
                _breedFilter = '';
                _provinceFilter = '';
                _localityFilter = '';
                _speciesFilter = 'all';
                _sexFilter = 'all';
                _ageFilter = 'all';
              }),
              icon: const Icon(Icons.filter_alt_off),
              label: const Text('Limpiar filtros y ver todas las publicaciones'),
            ),
            const SizedBox(height: 6),
            if (_filteredPets.isEmpty)
              const _Empty(
                  text:
                      'No hay mascotas que coincidan con estos filtros. Probá otra búsqueda.'),
            ..._filteredPets.map((p) {
              final photo = p['photo_url']?.toString();
              return Card(
                color: Colors.white,
                clipBehavior: Clip.antiAlias,
                margin: const EdgeInsets.only(bottom: 14),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (photo != null && photo.isNotEmpty)
                        Image.network(photo,
                            height: 210,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const SizedBox(
                                height: 100, child: Icon(Icons.pets, size: 50)))
                      else
                        const SizedBox(
                            height: 110,
                            child: Icon(Icons.pets, size: 55, color: _muted)),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(p['name']?.toString() ?? 'Mascota',
                                  style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      color: _green)),
                              Text(
                                  '${_speciesLabel(p['species'])}, ${p['breed'] ?? 'Raza no especificada'}, ${_sexLabel(p['sex'])}',
                                  style: const TextStyle(color: _muted)),
                              Text('Edad: ${_ageLabel(p['birth_date'])}',
                                  style: const TextStyle(color: _muted)),
                              if ((p['description'] ?? '')
                                  .toString()
                                  .isNotEmpty)
                                Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Text(p['description'].toString())),
                              if ((p['province'] ?? '').toString().isNotEmpty ||
                                  (p['locality'] ?? '').toString().isNotEmpty)
                                Text(
                                    'Ubicación: ${p['locality'] ?? ''}${(p['locality'] ?? '').toString().isNotEmpty && (p['province'] ?? '').toString().isNotEmpty ? ', ' : ''}${p['province'] ?? ''}',
                                    style: const TextStyle(color: _muted)),
                              if (p['has_pedigree'] == true)
                                const Text('Pedigree: Sí'),
                              if ((p['vaccination_status'] ?? 'No informado') !=
                                  'No informado')
                                Text('Vacunas: ${p['vaccination_status']}'),
                              if ((p['deworming_status'] ?? 'No informado') !=
                                  'No informado')
                                Text(
                                    'Desparasitación: ${p['deworming_status']}'),
                              if (p['neutered'] != null)
                                Text(
                                    'Castración: ${p['neutered'] == true ? 'Sí' : 'No'}'),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  contentModerationMenu(
                                    context: context,
                                    client: _db,
                                    contentType: 'pets',
                                    contentId: p['id'].toString(),
                                    contentLabel: 'este perfil de mascota',
                                    onBlocked: () { _load(); },
                                  ),
                                  FilledButton.icon(
                                    onPressed: () => _like(p),
                                    icon: const Icon(Icons.favorite),
                                    label: const Text('Me gusta'),
                                  ),
                                ],
                              ),
                            ]),
                      ),
                    ]),
              );
            }),
          ],
        ]),
      );
}

class PetShopScreen extends StatelessWidget {
  const PetShopScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      const BusinessDirectoryScreen(category: 'pet_shop');
}

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});
  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  final _db = Supabase.instance.client;
  final _text = TextEditingController();
  List<Map<String, dynamic>> _posts = [];
  Uint8List? _mediaBytes;
  String? _mediaName;
  String? _mediaMime;
  bool _loading = true;
  bool _saving = false;
  bool _isAdmin = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final user = _db.auth.currentUser;
      final adminRow = user == null
          ? null
          : await _db.from('admin_users').select('user_id').eq('user_id', user.id).maybeSingle();
      final isAdmin = adminRow != null;
      final blockedRows = user == null
          ? <dynamic>[]
          : await _db
              .from('user_blocks')
              .select('blocked_id')
              .eq('blocker_id', user.id);
      final blockedIds = blockedRows
          .map((row) => row['blocked_id'].toString())
          .toSet();
      final rows = await _db
          .from('community_posts')
          .select()
          .eq('is_visible', true)
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        _posts = List<Map<String, dynamic>>.from(rows)
            .where((post) =>
                !blockedIds.contains(post['author_id']?.toString()))
            .toList();
        _isAdmin = isAdmin;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('No se pudo cargar Comunidad: $error');
    }
  }

  Future<void> _pickCommunityMedia() async {
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'], withData: true);
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final bytes = file.bytes;
      if (bytes == null) { _message('No se pudo leer el archivo.'); return; }
      if (bytes.length > 2 * 1024 * 1024) { _message('El archivo no puede superar los 2 MB.'); return; }
      final ext = (file.extension ?? '').toLowerCase();
      if (!['jpg', 'jpeg', 'png', 'pdf'].contains(ext)) { _message('Solo se permiten JPG, PNG o PDF.'); return; }
      if (ext == 'pdf') {
        final pdfText = String.fromCharCodes(bytes);
        if (!pdfText.startsWith('%PDF-')) { _message('El archivo no parece ser un PDF válido.'); return; }
        final pageObjects = RegExp(r'/Type\s*/Page\b').allMatches(pdfText).length;
        final pageTreeCounts = RegExp(r'/Count\s+(\d+)').allMatches(pdfText)
            .map((match) => int.tryParse(match.group(1) ?? '') ?? 0).toList();
        final declaredPages = pageTreeCounts.isEmpty ? 0 : pageTreeCounts.reduce((a, b) => a > b ? a : b);
        if (pageObjects > 1 || declaredPages > 1) { _message('El PDF debe tener una sola carilla.'); return; }
        if (pageObjects != 1 && declaredPages != 1) { _message('No se pudo verificar la cantidad de páginas. Guardá el documento como PDF estándar de una sola carilla e intentá nuevamente.'); return; }
      }
      setState(() { _mediaBytes = bytes; _mediaName = file.name; _mediaMime = ext == 'pdf' ? 'application/pdf' : (ext == 'png' ? 'image/png' : 'image/jpeg'); });
    } catch (error) { _message('No se pudo seleccionar el archivo: $error'); }
  }

  Future<void> _publish() async {
    final user = _db.auth.currentUser;
    if (user == null) { _message('Iniciá sesión para publicar.'); return; }
    final body = _text.text.trim();
    if (body.length < 5 && _mediaBytes == null) { _message('Escribí un mensaje o adjuntá una imagen/PDF.'); return; }
    setState(() => _saving = true);
    String? uploadedPath;
    try {
      String? mediaUrl;
      if (_mediaBytes != null && _mediaName != null && _mediaMime != null) {
        final ext = _mediaName!.split('.').last.toLowerCase();
        uploadedPath = '${user.id}/${DateTime.now().microsecondsSinceEpoch}.$ext';
        await _db.storage.from('community-media').uploadBinary(uploadedPath!, _mediaBytes!, fileOptions: FileOptions(contentType: _mediaMime!, upsert: false));
        mediaUrl = _db.storage.from('community-media').getPublicUrl(uploadedPath!);
      }
      await _db.from('community_posts').insert({'author_id': user.id, 'body': body.isEmpty ? 'Material informativo' : body, 'media_url': mediaUrl, 'media_type': _mediaMime, 'media_name': _mediaName});
      _text.clear();
      if (mounted) setState(() { _mediaBytes = null; _mediaName = null; _mediaMime = null; });
      await _load();
    } catch (error) {
      if (uploadedPath != null) { try { await _db.storage.from('community-media').remove([uploadedPath]); } catch (_) {} }
      _message('No se pudo publicar: $error');
    } finally { if (mounted) setState(() => _saving = false); }
  }

  Widget _communityAttachment(Map<String, dynamic> post) {
    final url = post['media_url']?.toString();
    if (url == null || url.isEmpty) return const SizedBox.shrink();
    final type = post['media_type']?.toString() ?? '';
    if (type.startsWith('image/')) return Padding(padding: const EdgeInsets.only(top: 12), child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(url, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Text('No se pudo mostrar la imagen.'))));
    return Padding(padding: const EdgeInsets.only(top: 10), child: OutlinedButton.icon(onPressed: () async { final uri = Uri.tryParse(url); if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication); }, icon: const Icon(Icons.picture_as_pdf_outlined), label: Text(post['media_name']?.toString().isNotEmpty == true ? 'Abrir PDF: ${post['media_name']}' : 'Abrir documento PDF')));
  }

  Future<void> _editPost(Map<String, dynamic> post) async {
    final user = _db.auth.currentUser;
    if (user == null || (post['author_id'] != user.id && !_isAdmin)) {
      _message('Solo podés editar tus propias publicaciones.');
      return;
    }

    final controller = TextEditingController(
      text: post['body']?.toString() ?? '',
    );
    final editedText = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Editar publicación'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 3,
          maxLines: 6,
          maxLength: 1000,
          decoration: const InputDecoration(
            hintText: 'Escribí tu publicación...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (editedText == null || !mounted) return;
    final body = editedText.trim();
    if (body.length < 5) {
      _message('La publicación debe tener al menos 5 caracteres.');
      return;
    }

    try {
      final updateData = {
        'body': body,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      final updated = post['author_id'] == user.id
          ? await _db.from('community_posts').update(updateData)
              .eq('id', post['id']).eq('author_id', user.id).select('id')
          : await _db.from('community_posts').update(updateData)
              .eq('id', post['id']).select('id');
      if (updated.isEmpty) {
        _message('No se pudo editar la publicación.');
        return;
      }
      await _load();
      if (mounted) _message('Publicación actualizada.');
    } catch (error) {
      _message('No se pudo editar la publicación: $error');
    }
  }

  Future<void> _deleteOwnPost(Map<String, dynamic> post) async {
    final user = _db.auth.currentUser;
    if (user == null || post['author_id'] != user.id) {
      _message('Solo podés eliminar tus propias publicaciones.');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar publicación'),
        content: const Text('¿Querés eliminar esta publicación?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final deleted = await _db
          .from('community_posts')
          .delete()
          .eq('id', post['id'])
          .eq('author_id', user.id)
          .select('id');
      if (deleted.isEmpty) {
        _message('No se pudo eliminar la publicación.');
        return;
      }
      await _load();
      if (mounted) _message('Publicación eliminada.');
    } catch (error) {
      _message('No se pudo eliminar la publicación: $error');
    }
  }

  void _message(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }
  @override
  Widget build(BuildContext context) => _page(
        'COMUNIDAD',
        'Un espacio para compartir, aprender y ayudarnos.',
        Icons.groups_rounded,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Card(color: _mint, child: Padding(padding: EdgeInsets.all(16), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.event_note_outlined, color: _green, size: 28),
              SizedBox(width: 12),
              Expanded(child: Text('Informate y participá: compartimos información, convocatorias, encuentros, jornadas, campañas y actividades para la comunidad. Podés publicar avisos y adjuntar flyers JPG/PNG o PDF de una sola carilla (hasta 2 MB).', style: TextStyle(color: _green, height: 1.45))),
            ]))),
            const SizedBox(height: 12),
            Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Compartí con la comunidad',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, color: _green)),
                    const SizedBox(height: 10),
                    TextField(controller: _text, maxLines: 3, maxLength: 1000, decoration: const InputDecoration(hintText: 'Compartí información, una convocatoria, encuentro o actividad...', border: OutlineInputBorder())),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(onPressed: _saving ? null : _pickCommunityMedia, icon: const Icon(Icons.attach_file), label: const Text('Adjuntar flyer (JPG/PNG) o PDF de una carilla · máximo 2 MB')),
                    if (_mediaName != null) Row(children: [
                      const Icon(Icons.insert_drive_file_outlined, color: _green),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_mediaName!, maxLines: 1, overflow: TextOverflow.ellipsis)),
                      IconButton(tooltip: 'Quitar archivo', onPressed: _saving ? null : () => setState(() { _mediaBytes = null; _mediaName = null; _mediaMime = null; }), icon: const Icon(Icons.close)),
                    ]),
                    FilledButton(onPressed: _saving ? null : _publish, child: Text(_saving ? 'Publicando...' : 'Publicar')),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (_posts.isEmpty)
              const _Empty(
                  text:
                      'Todavía no hay publicaciones. ¡Podés iniciar la conversación!')
            else
              ..._posts.map((p) => Card(
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p['body']?.toString() ?? '', style: const TextStyle(fontSize: 15, height: 1.45)),
                          _communityAttachment(p),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _date(p['created_at']),
                                  style: const TextStyle(
                                    color: _muted,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              if (p['author_id'] != _db.auth.currentUser?.id && !_isAdmin)
                                contentModerationMenu(
                                  context: context,
                                  client: _db,
                                  contentType: 'community_posts',
                                  contentId: p['id'].toString(),
                                  contentLabel: 'esta publicación',
                                  onBlocked: () { _load(); },
                                ),
                              if (p['author_id'] == _db.auth.currentUser?.id || _isAdmin) ...[
                                IconButton(
                                  tooltip: 'Editar publicación',
                                  onPressed: () => _editPost(p),
                                  icon: const Icon(Icons.edit_outlined),
                                ),
                                IconButton(
                                  tooltip: 'Eliminar publicación',
                                  onPressed: () => _deleteOwnPost(p),
                                  icon: const Icon(Icons.delete_outline),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  )),
          ],
        ),
      );
}

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final _db = Supabase.instance.client;
  bool _loading = true;
  bool _allowed = false;
  bool _isSuperAdmin = false;
  bool _working = false;
  Map<String, int> _counts = {};
  String? _section;
  List<Map<String, dynamic>> _items = [];
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _check();
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _check() async {
    setState(() {
      _loading = true;
    });
    try {
      final id = _db.auth.currentUser?.id;
      if (id == null) throw Exception('Iniciá sesión nuevamente.');
      final row = await _db
          .from('admin_users')
          .select('user_id')
          .eq('user_id', id)
          .maybeSingle();
      if (row == null) {
        if (mounted)
          setState(() {
            _allowed = false;
            _loading = false;
          });
        return;
      }
      final superAdmin = await _db.rpc('is_super_admin') as bool;
      final raw = await _db.rpc('admin_dashboard_counts');
      final values = Map<String, int>.from((raw as Map)
          .map((k, v) => MapEntry(k.toString(), (v as num).toInt())));
      if (mounted)
        setState(() {
          _counts = values;
          _isSuperAdmin = superAdmin;
          _allowed = true;
          _loading = false;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          _allowed = false;
          _loading = false;
        });
      _message('No se pudo cargar Administración: $e');
    }
  }

  Future<void> _addAdmin() async {
    if (!_isSuperAdmin) return;
    final controller = TextEditingController();
    final email = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Agregar administrador'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Correo de usuario registrado',
            hintText: 'usuario@correo.com',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('Agregar')),
        ],
      ),
    );
    controller.dispose();
    if (email == null || email.isEmpty || !mounted) return;
    setState(() => _working = true);
    try {
      await _db.rpc('admin_add_admin_by_email', params: {'p_email': email});
      _message('Administrador agregado correctamente.');
      await _openSection('admin_users');
    } catch (error) {
      if (mounted) setState(() => _working = false);
      _message('No se pudo agregar: $error');
    }
  }

  Future<void> _removeAdmin(Map<String, dynamic> item) async {
    if (!_isSuperAdmin) return;
    final email = item['email']?.toString() ?? '';
    if (email.isEmpty || item['role'] == 'super_admin') return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar administrador'),
        content: Text('¿Querés quitar los permisos de administrador a $email?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Eliminar permisos')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _working = true);
    try {
      await _db.rpc('admin_remove_admin_by_email', params: {'p_email': email});
      _message('Permisos de administrador eliminados.');
      await _openSection('admin_users');
    } catch (error) {
      if (mounted) setState(() => _working = false);
      _message('No se pudo quitar el administrador: $error');
    }
  }

  Future<void> _openSection(String section) async {
    if (section == 'admin_users' && !_isSuperAdmin) {
      _message('Solo el administrador principal puede gestionar administradores.');
      return;
    }
    setState(() {
      _section = section;
      _items = [];
      _loadError = null;
      _working = true;
    });
    try {
      List<dynamic> rows;
      switch (section) {
        case 'admin_users':
          rows = await _db.rpc('admin_list_admins') as List<dynamic>;
          break;
        case 'businesses':
          rows = await _db
              .from('businesses')
              .select('*')
              .order('created_at', ascending: false)
              .limit(100);
          break;
        case 'association_applications':
          rows = await _db
              .from('association_applications')
              .select('*')
              .order('created_at', ascending: false)
              .limit(100);
          break;
        case 'advertising_requests':
          rows = await _db
              .from('advertising_requests')
              .select('*')
              .order('created_at', ascending: false)
              .limit(100);
          break;
        case 'commercial_subscriptions':
          rows = await _db
              .from('commercial_subscriptions')
              .select('*,businesses(name,category),advertising_requests(advertiser_name,package_type)')
              .order('created_at', ascending: false)
              .limit(200);
          break;
        case 'community_posts':
          rows = await _db
              .from('community_posts')
              .select('*')
              .order('created_at', ascending: false)
              .limit(100);
          break;
        case 'adoptions':
          rows = await _db
              .from('adoptions')
              .select('*')
              .order('created_at', ascending: false)
              .limit(100);
          break;
        case 'content_reports':
          rows = await _db
              .from('content_reports')
              .select('*')
              .order('created_at', ascending: false)
              .limit(100);
          break;
        default:
          rows = await _db
              .from('lost_found_reports')
              .select('*')
              .order('created_at', ascending: false)
              .limit(100);
      }
      if (mounted)
        setState(() {
          _items = List<Map<String, dynamic>>.from(rows);
          _working = false;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          _loadError = e.toString();
          _working = false;
        });
    }
  }

  Future<void> _associationStatus(Map<String, dynamic> item, String status) async {
    final id = item['id']?.toString();
    if (id == null) return;
    setState(() => _working = true);
    try {
      await _db.from('association_applications').update({'status': status}).eq('id', id);
      var activationMessage = '';
      if (status == 'approved') {
        final planCode = item['plan_code']?.toString() ?? '';
        final businessName = item['business_name']?.toString() ?? '';
        final category = planCode.startsWith('petshop_') ? 'pet_shop' : 'veterinary';
        if (planCode.startsWith('vet_') || planCode.startsWith('petshop_')) {
          final match = await _db.from('businesses').select('id,status')
              .ilike('name', businessName).eq('category', category).limit(1).maybeSingle();
          if (match != null) {
            await _db.from('association_applications')
                .update({'business_id': match['id']})
                .eq('id', id);
            if (match['status'] != 'approved') {
              await _db.from('businesses').update({'status': 'approved'}).eq('id', match['id']);
            }
            await _db.rpc('admin_activate_business_plan', params: {
              'p_business_id': match['id'],
              'p_plan_code': planCode,
            });
            activationMessage = ' El plan quedó activado automáticamente.';
          } else {
            activationMessage = ' La solicitud está aprobada, pero falta vincular el negocio a su ficha del directorio para activar los beneficios.';
          }
        }
      }
      _message(switch (status) {
        'approved' => 'Adhesión aprobada.$activationMessage',
        'rejected' => 'Solicitud rechazada.',
        _ => 'Solicitud marcada para solicitar más información.',
      });
      await _openSection('association_applications');
      await _refreshCounts();
    } catch (e) {
      if (mounted) setState(() => _working = false);
      _message('No se pudo actualizar la solicitud: $e');
    }
  }

  Future<void> _createCommercialPaymentLink(Map<String, dynamic> item) async {
    setState(() => _working = true);
    try {
      final response = await _db.functions.invoke('create-commercial-payment',
          body: {'subscription_id': item['id'].toString()});
      final data = response.data;
      final link = data is Map ? data['init_point']?.toString() : null;
      if (link == null || link.isEmpty) throw Exception('Mercado Pago no devolvió un enlace de pago.');
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Enlace de pago del auspiciante'),
          content: SelectableText(link),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: link));
                if (ctx.mounted) Navigator.pop(ctx);
                _message('Enlace copiado. Enviáselo al auspiciante.');
              },
              child: const Text('Copiar enlace'),
            ),
            FilledButton(
              onPressed: () async {
                await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Abrir Mercado Pago'),
            ),
          ],
        ),
      );
    } catch (e) {
      _message('No se pudo generar el enlace de pago: $e');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _recordCommercialPayment(Map<String, dynamic> item) async {
    final amount = TextEditingController(text: (item['pending_amount_ars'] ?? item['amount_ars'] ?? 0).toString());
    final value = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Registrar pago recibido'),
        content: TextField(
          controller: amount,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Importe acreditado (ARS)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, int.tryParse(amount.text.trim())), child: const Text('Confirmar pago')),
        ],
      ),
    );
    amount.dispose();
    if (value == null) return;
    setState(() => _working = true);
    try {
      await _db.rpc('admin_record_commercial_payment', params: {
        'p_subscription_id': item['id'],
        'p_amount_ars': value,
        'p_provider': 'manual',
        'p_provider_payment_id': null,
        'p_metadata': {'source': 'admin_panel'},
      });
      if (item['advertising_request_id'] != null) {
        try {
          await _db.functions.invoke('publish-advertiser-campaign',
              body: {'subscription_id': item['id']});
          _message('Pago registrado y campaña publicada automáticamente.');
        } catch (publishError) {
          _message('Pago registrado. La publicación quedó pendiente; podés reintentar desde Administración. $publishError');
        }
      } else {
        _message('Pago registrado. El plan fue renovado y reactivado automáticamente.');
      }
      await _openSection('commercial_subscriptions');
    } catch (e) {
      if (mounted) setState(() => _working = false);
      _message('No se pudo registrar el pago: $e');
    }
  }

  Future<void> _publishAdvertiserCampaign(Map<String, dynamic> item) async {
    final subscriptionId = item['id']?.toString();
    if (subscriptionId == null) return;
    setState(() => _working = true);
    try {
      await _db.functions.invoke('publish-advertiser-campaign',
          body: {'subscription_id': subscriptionId});
      _message('Campaña publicada o ya activa.');
      await _openSection('commercial_subscriptions');
    } catch (e) {
      if (mounted) setState(() => _working = false);
      _message('No se pudo publicar la campaña: $e');
    }
  }

  Future<void> _toggleHonoraryMedal(Map<String, dynamic> item) async {
    final request = item['advertising_request_id']?.toString();
    if (request == null) return;
    final awarded = item['honorary_medal'] != true;
    setState(() => _working = true);
    try {
      await _db.rpc('admin_set_advertiser_honorary_medal', params: {
        'p_request_id': request,
        'p_awarded': awarded,
      });
      if (awarded) {
        try {
          await _db.functions.invoke('publish-advertiser-campaign',
              body: {'subscription_id': item['id']});
          _message('Medalla Honorífica otorgada y campaña publicada automáticamente.');
        } catch (_) {
          _message('Medalla Honorífica otorgada. La publicación se completará cuando el material esté aprobado.');
        }
      } else {
        _message('Medalla Honorífica retirada. Se aplicará el estado de pago correspondiente.');
      }
      await _openSection('commercial_subscriptions');
    } catch (e) {
      if (mounted) setState(() => _working = false);
      _message('No se pudo actualizar la medalla: $e');
    }
  }

  Future<void> _openAdvertiserMaterial(Map<String, dynamic> item) async {
    final rawFiles = item['promo_files'];
    final files = <Map<String, dynamic>>[];
    if (rawFiles is List) {
      for (final raw in rawFiles) {
        if (raw is Map && raw['path'] != null) {
          files.add(Map<String, dynamic>.from(raw));
        }
      }
    }
    if (files.isEmpty && item['flyer_path'] != null) {
      files.add({'path': item['flyer_path'], 'name': 'Flyer principal'});
    }
    if (files.isEmpty) {
      _message('Esta solicitud no tiene material adjunto.');
      return;
    }
    try {
      final signedFiles = <Map<String, String>>[];
      for (final file in files) {
        final path = file['path'].toString();
        final signed = await _db.storage
            .from('advertiser-submissions')
            .createSignedUrl(path, 300);
        signedFiles.add({
          'name': (file['name'] ?? path.split('/').last).toString(),
          'url': signed,
        });
      }
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Material promocional del auspiciante'),
          content: SizedBox(
            width: 420,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 400),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: signedFiles.map((file) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.attach_file, color: _green),
                title: Text(file['name']!, maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => launchUrl(
                  Uri.parse(file['url']!),
                  mode: LaunchMode.externalApplication,
                ),
                  )).toList(),
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
    } catch (e) {
      _message('No se pudo acceder al material promocional: $e');
    }
  }

  Future<void> _advertisingRequestStatus(
      Map<String, dynamic> item, String status) async {
    final id = item['id'];
    if (id == null) return;
    setState(() => _working = true);
    try {
      if (status == 'approved') {
        final subscriptionId = await _db.rpc('admin_approve_advertising_request',
            params: {'p_request_id': id});
        if (item['honorary_medal'] == true && subscriptionId != null) {
          try {
            await _db.functions.invoke('publish-advertiser-campaign',
                body: {'subscription_id': subscriptionId});
            _message('Material aprobado y campaña honorífica publicada.');
          } catch (_) {
            _message('Material aprobado. La campaña honorífica quedó pendiente de publicación.');
          }
        } else {
          _message('Material aprobado. La solicitud quedó pendiente de pago.');
        }
      } else {
        await _db.from('advertising_requests')
            .update({'status': status}).eq('id', id);
        _message('Solicitud de auspicio rechazada.');
      }
      await _openSection('advertising_requests');
    } catch (e) {
      if (mounted) setState(() => _working = false);
      _message('No se pudo actualizar la solicitud: $e');
    }
  }

  Future<void> _openAssociationReceipt(Map<String, dynamic> item) async {
    final path = item['receipt_path']?.toString();
    if (path == null || path.isEmpty) {
      _message('Esta solicitud no tiene comprobante adjunto.');
      return;
    }
    try {
      final signed = await _db.storage.from('association-receipts').createSignedUrl(path, 60);
      final uri = Uri.tryParse(signed);
      if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        _message('No se pudo abrir el comprobante.');
      }
    } catch (e) {
      _message('No se pudo acceder al comprobante: $e');
    }
  }

  Future<void> _businessStatus(Map<String, dynamic> item, String status) async {
    final id = item['id'];
    if (id == null) return;
    setState(() => _working = true);
    try {
      await _db.from('businesses').update({'status': status}).eq('id', id);
      if (status == 'approved' && item['parent_business_id'] == null) {
        final existing = await _db.from('commercial_subscriptions')
            .select('id').eq('business_id', id).maybeSingle();
        if (existing == null) {
          final category = item['category']?.toString() ?? '';
          var approvedApplication = await _db.from('association_applications')
              .select('id,plan_code')
              .eq('business_id', id)
              .eq('status', 'approved')
              .order('created_at', ascending: false)
              .limit(1)
              .maybeSingle();
          approvedApplication ??= await _db.from('association_applications')
              .select('id,plan_code')
              .eq('business_name', item['name'])
              .eq('status', 'approved')
              .order('created_at', ascending: false)
              .limit(1)
              .maybeSingle();
          if (approvedApplication != null) {
            await _db.from('association_applications')
                .update({'business_id': id})
                .eq('id', approvedApplication['id']);
          }
          final selectedPlan = approvedApplication?['plan_code']?.toString();
          final defaultPlan = category == 'pet_shop' ? 'petshop_presencia'
              : category == 'veterinary' ? 'vet_presencia' : 'service_presencia';
          final planCode = selectedPlan != null && selectedPlan.isNotEmpty
              ? selectedPlan
              : defaultPlan;
          await _db.rpc('admin_activate_business_plan', params: {
            'p_business_id': id,
            'p_plan_code': planCode,
          });
        }
      }
      _message(status == 'approved'
          ? 'Comercio aprobado y plan Presencia activado.'
          : 'Comercio rechazado.');
      await _openSection('businesses');
      await _refreshCounts();
    } catch (e) {
      if (mounted) setState(() => _working = false);
      _message('No se pudo actualizar el comercio: $e');
    }
  }

  Future<void> _editCommunityPost(Map<String, dynamic> item) async {
    final controller = TextEditingController(text: item['body']?.toString() ?? '');
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Editar publicación de Comunidad'),
        content: TextField(controller: controller, autofocus: true, minLines: 3, maxLines: 7, maxLength: 1000, decoration: const InputDecoration(border: OutlineInputBorder())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text), child: const Text('Guardar')),
        ],
      ),
    );
    controller.dispose();
    if (value == null || !mounted) return;
    final body = value.trim();
    if (body.length < 5) { _message('La publicación debe tener al menos 5 caracteres.'); return; }
    setState(() => _working = true);
    try {
      await _db.from('community_posts').update({'body': body, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', item['id']);
      _message('Publicación editada.');
      await _openSection('community_posts');
    } catch (error) {
      if (mounted) setState(() => _working = false);
      _message('No se pudo editar la publicación: $error');
    }
  }

  Future<void> _toggleCommunityPost(Map<String, dynamic> item) async {
    final currentlyVisible = item['is_visible'] == true;
    final action = currentlyVisible ? 'bloquear y ocultar' : 'volver a mostrar';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(currentlyVisible ? 'Bloquear publicación' : 'Restaurar publicación'),
        content: Text(currentlyVisible ? 'La publicación dejará de aparecer en Comunidad. ¿Querés continuar?' : 'La publicación volverá a aparecer en Comunidad. ¿Querés continuar?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(currentlyVisible ? 'Bloquear' : 'Mostrar')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _working = true);
    try {
      await _db.from('community_posts').update({'is_visible': !currentlyVisible, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', item['id']);
      _message(currentlyVisible ? 'Publicación bloqueada y oculta.' : 'Publicación habilitada nuevamente.');
      await _openSection('community_posts');
      await _refreshCounts();
    } catch (error) {
      if (mounted) setState(() => _working = false);
      _message('No se pudo $action la publicación: $error');
    }
  }

  Future<void> _removePost(Map<String, dynamic> item) async {
    final id = item['id'];
    if (id == null) return;
    final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('Eliminar publicación'),
              content: const Text(
                  '¿Querés eliminar esta publicación de Comunidad? Esta acción no se puede deshacer.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancelar')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Eliminar'))
              ],
            ));
    if (ok != true) return;
    setState(() => _working = true);
    try {
      await _db.from('community_posts').delete().eq('id', id);
      _message('Publicación eliminada.');
      await _openSection('community_posts');
      await _refreshCounts();
    } catch (e) {
      if (mounted) setState(() => _working = false);
      _message('No se pudo eliminar la publicación: $e');
    }
  }

  Future<void> _removeReportedContent(
      Map<String, dynamic> report) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Retirar contenido denunciado'),
        content: const Text(
          'Esta acción retira la publicación denunciada o suspende el comercio. '
          '¿Confirmás que incumple las normas de PET CONECTA?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final id = report['content_id']?.toString();
    final type = report['content_type']?.toString();
    if (id == null || type == null) return;
    setState(() => _working = true);
    try {
      switch (type) {
        case 'community_posts':
          await _db.from('community_posts').delete().eq('id', id);
          break;
        case 'adoptions':
          await _db.from('adoptions').delete().eq('id', id);
          break;
        case 'lost_found_reports':
          await _db.from('lost_found_reports').delete().eq('id', id);
          break;
        case 'pets':
          await _db.from('pets').delete().eq('id', id);
          break;
        case 'businesses':
          await _db
              .from('businesses')
              .update({'status': 'suspended'})
              .eq('id', id);
          break;
        default:
          throw Exception('Tipo de contenido no compatible.');
      }
      await _db
          .from('content_reports')
          .update({'status': 'resolved'})
          .eq('id', report['id']);
      _message('Contenido retirado y denuncia resuelta.');
      await _openSection('content_reports');
      await _refreshCounts();
    } catch (error) {
      if (mounted) setState(() => _working = false);
      _message('No se pudo retirar el contenido: $error');
    }
  }

  Future<void> _reportStatus(
      Map<String, dynamic> report, String status) async {
    final id = report['id'];
    if (id == null) return;
    setState(() => _working = true);
    try {
      await _db
          .from('content_reports')
          .update({'status': status})
          .eq('id', id);
      _message(
        status == 'resolved'
            ? 'Denuncia marcada como revisada.'
            : 'Denuncia descartada.',
      );
      await _openSection('content_reports');
      await _refreshCounts();
    } catch (error) {
      if (mounted) setState(() => _working = false);
      _message('No se pudo actualizar la denuncia: $error');
    }
  }

  Future<void> _refreshCounts() async {
    try {
      final raw = await _db.rpc('admin_dashboard_counts');
      final values = Map<String, int>.from((raw as Map)
          .map((k, v) => MapEntry(k.toString(), (v as num).toInt())));
      if (mounted) setState(() => _counts = values);
    } catch (_) {
      /* El panel conserva los últimos totales si falla la actualización. */
    }
  }

  String _label(String key) {
    const labels = {
      'businesses': 'Veterinarias, PET SHOP y servicios',
      'commercial_subscriptions': 'Planes, pagos y medallas honoríficas',
      'association_applications': 'Solicitudes de adhesión y pagos',
      'advertising_requests': 'Solicitudes de auspiciantes',
      'community_posts': 'Publicaciones de Comunidad',
      'adoptions': 'Publicaciones de Adopciones',
      'lost_found_reports': 'Mascotas perdidas y encontradas',
      'content_reports': 'Denuncias de contenido',
      'content_reports_pending': 'Denuncias pendientes'
    };
    return labels[key] ?? key;
  }

  String _itemTitle(Map<String, dynamic> item) {
    if (_section == 'association_applications') {
      return (item['business_name'] ?? 'Solicitud de adhesión').toString();
    }
    if (_section == 'commercial_subscriptions') {
      return (item['businesses']?['name'] ??
          item['advertising_requests']?['advertiser_name'] ??
          'Suscripción comercial').toString();
    }
    if (_section == 'content_reports') {
      return 'Denuncia: ${item['content_type'] ?? 'contenido'}';
    }
    return (item['advertiser_name'] ??
            item['email'] ??
            item['name'] ??
            item['title'] ??
            item['pet_name'] ??
            item['body'] ??
            item['description'] ??
            'Registro')
        .toString();
  }

  @override
  Widget build(BuildContext context) => _page(
        'ADMINISTRACIÓN',
        'Panel privado de gestión de PET CONECTA.',
        Icons.admin_panel_settings_rounded,
        _loading
            ? const Center(child: CircularProgressIndicator())
            : !_allowed
                ? const _Empty(
                    text:
                        'Esta cuenta no tiene permisos de administración. El acceso debe habilitarlo un administrador del sistema.')
                : _section == null
                    ? _dashboard()
                    : _sectionView(),
      );

  Widget _dashboard() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(
              child: Text('Resumen general',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: _green))),
          IconButton(
              tooltip: 'Actualizar',
              onPressed: _check,
              icon: const Icon(Icons.refresh))
        ]),
        ..._counts.entries.map((e) => Card(
            color: Colors.white,
            child: ListTile(
                leading: const Icon(Icons.analytics_outlined, color: _green),
                title: Text(_label(e.key)),
                trailing: Text('${e.value}',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 17))))),
        const SizedBox(height: 12),
        const Text('Gestión de contenidos',
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.bold, color: _green)),
        const SizedBox(height: 8),
        _adminAction(
            Icons.campaign_outlined,
            'Anuncios y campañas',
            'Gestionar campañas institucionales de PET CONECTA. Los auspiciantes se publican desde sus solicitudes y pagos.',
            () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AnnouncementsAdminScreen()))),
        _adminAction(
            Icons.campaign_outlined,
            'Solicitudes de auspiciantes',
            'Revisar los datos y el material promocional; aprobar o rechazar antes de confirmar el pago.',
            () => _openSection('advertising_requests')),
        _adminAction(
            Icons.payments_outlined,
            'Planes, pagos y medallas',
            'Controlar vencimientos, registrar pagos, reactivar planes y otorgar medallas honoríficas.',
            () => _openSection('commercial_subscriptions')),
        _adminAction(
            Icons.assignment_turned_in_outlined,
            'Adhesiones y comprobantes',
            'Revisar veterinarias, PET SHOP y anunciantes locales o nacionales; consultar datos de facturación, comprobantes y aprobar, rechazar o pedir información.',
            () => _openSection('association_applications')),
        _adminAction(
            Icons.storefront_outlined,
            'Comercios',
            'Aprobar o rechazar veterinarias, PET SHOP y servicios.',
            () => _openSection('businesses')),
        _adminAction(
            Icons.forum_outlined,
            'Comunidad',
            'Editar, bloquear u ocultar, reactivar y eliminar publicaciones de cualquier usuario.',
            () => _openSection('community_posts')),
        _adminAction(
            Icons.flag_outlined,
            'Denuncias de contenido',
            'Revisar denuncias enviadas por usuarios y marcar su resolución.',
            () => _openSection('content_reports')),
        _adminAction(
            Icons.volunteer_activism_outlined,
            'Adopciones',
            'Consultar publicaciones de adopción.',
            () => _openSection('adoptions')),
        _adminAction(
            Icons.pets_outlined,
            'Mascotas perdidas',
            'Consultar reportes publicados.',
            () => _openSection('lost_found_reports')),
        if (_isSuperAdmin) ...[
          const SizedBox(height: 14),
          const Text('Administradores', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: _green)),
          const SizedBox(height: 8),
          _adminAction(
            Icons.admin_panel_settings_outlined,
            'Gestionar administradores',
            'Agregar usuarios registrados o quitarles permisos de administración.',
            () => _openSection('admin_users')),
        ],
        const SizedBox(height: 8),
        const Text(
            'Las publicaciones de Adopciones y Mascotas perdidas siguen siendo directas, sin aprobación previa.',
            style: TextStyle(color: _muted, height: 1.4)),
      ]);

  Widget _adminAction(
          IconData icon, String title, String subtitle, VoidCallback action) =>
      Card(
        color: Colors.white,
        child: ListTile(
            leading: Icon(icon, color: _green, size: 28),
            title: Text(title,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(subtitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: _working ? null : action),
      );

  Widget _sectionView() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          IconButton(
              onPressed:
                  _working ? null : () => setState(() => _section = null),
              icon: const Icon(Icons.arrow_back)),
          Expanded(
              child: Text(_label(_section!),
                  style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: _green))),
          if (_section == 'admin_users' && _isSuperAdmin)
            IconButton(
              tooltip: 'Agregar administrador',
              onPressed: _working ? null : _addAdmin,
              icon: const Icon(Icons.person_add_alt_1_outlined)),
          IconButton(
              onPressed: _working ? null : () => _openSection(_section!),
              icon: const Icon(Icons.refresh))
        ]),
        if (_working)
          const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()))
        else if (_loadError != null)
          _Empty(text: 'No se pudo cargar esta sección: $_loadError')
        else if (_items.isEmpty)
          const _Empty(text: 'No hay registros para mostrar.')
        else
          ..._items.map((item) {
            final status = _section == 'community_posts'
                ? (item['is_visible'] == true ? 'Visible' : 'Bloqueada / oculta')
                : (_section == 'admin_users'
                ? (item['role']?.toString() ?? 'Administrador')
                : (item['status']?.toString() ?? item['is_visible']?.toString() ?? 'Publicado'));
            return Card(
                color: Colors.white,
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_itemTitle(item),
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: _green,
                                  fontSize: 16)),
                          if ((item['description'] ?? item['body'] ?? '')
                              .toString()
                              .isNotEmpty)
                            Padding(
                                padding: const EdgeInsets.only(top: 5),
                                child: Text(
                                    (item['description'] ?? item['body'])
                                        .toString(),
                                    maxLines: 4,
                                    overflow: TextOverflow.ellipsis)),
                          if (_section == 'association_applications') ...[
                            const SizedBox(height: 8),
                            Text('Tipo: ${item['category'] ?? '—'} · Alcance: ${item['scope'] ?? '—'}'),
                            Text('Plan: ${item['plan_code'] ?? '—'}'),
                            Text('Contacto: ${item['contact_name'] ?? '—'}'),
                            Text('Teléfono: ${item['phone'] ?? '—'}'),
                            Text('Correo: ${item['contact_email'] ?? '—'}'),
                            Text('Correo de factura: ${item['invoice_email'] ?? '—'}'),
                            Text('CUIT: ${item['tax_id'] ?? '—'} · ${item['tax_condition'] ?? '—'}'),
                            Text('Domicilio: ${item['billing_address'] ?? '—'}, ${item['locality'] ?? ''}, ${item['province'] ?? ''}'),
                            if ((item['notes'] ?? '').toString().isNotEmpty)
                              Text('Observaciones: ${item['notes']}'),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: _working ? null : () => _openAssociationReceipt(item),
                                icon: const Icon(Icons.receipt_long_outlined),
                                label: const Text('Ver comprobante de pago'),
                              ),
                            ),
                          ],
                          if (_section == 'advertising_requests') ...[
                            const SizedBox(height: 8),
                            Text('Campaña: ${item['ad_title'] ?? '—'}'),
                            if ((item['ad_description'] ?? '').toString().isNotEmpty)
                              Text('Publicidad: ${item['ad_description']}'),
                            Text('Contacto: ${item['contact_name'] ?? '—'}'),
                            Text('Correo: ${item['contact_email'] ?? '—'}'),
                            Text('Teléfono: ${item['phone'] ?? '—'}'),
                            if ((item['whatsapp'] ?? '').toString().isNotEmpty)
                              Text('WhatsApp comercial: ${item['whatsapp']}'),
                            if ((item['website_url'] ?? '').toString().isNotEmpty)
                              Text('Enlace: ${item['website_url']}'),
                            Text('Paquete: ${item['package_type'] ?? '—'} · Importe: \$ ${item['amount_ars'] ?? 0} por mes'),
                            Text('Ubicación: ${item['locality'] ?? '—'}, ${item['province'] ?? '—'}'),
                            if ((item['notes'] ?? '').toString().isNotEmpty)
                              Text('Comentario: ${item['notes']}'),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: _working ? null : () => _openAdvertiserMaterial(item),
                                icon: const Icon(Icons.attach_file),
                                label: const Text('Ver material promocional privado'),
                              ),
                            ),
                          ],
                          if (_section == 'commercial_subscriptions') ...[
                            const SizedBox(height: 8),
                            Text(item['businesses']?['name']?.toString() ??
                                item['advertising_requests']?['advertiser_name']?.toString() ??
                                'Suscripción comercial'),
                            Text('Plan: ${item['plan_code'] ?? '—'} · Importe mensual: \$ ${item['amount_ars'] ?? 0}'),
                            if (item['pending_plan_code'] != null)
                              Text('Cambio solicitado: ${item['pending_plan_code']} · \$ ${item['pending_amount_ars'] ?? 0}'),
                            Text('Vencimiento: ${item['due_on'] ?? 'Pendiente de pago'}'),
                            if (item['honorary_medal'] == true)
                              const Text('🏅 Medalla Honorífica PET CONECTA'),
                            Wrap(spacing: 8, children: [
                              if (item['status'] != 'honorary' &&
                                  ((item['pending_amount_ars'] ?? item['amount_ars'] ?? 0) as num) > 0)
                                TextButton.icon(
                                  onPressed: _working ? null : () => _recordCommercialPayment(item),
                                  icon: const Icon(Icons.payments_outlined),
                                  label: const Text('Registrar pago'),
                                ),
                              if (item['honorary_medal'] != true &&
                                  ((item['pending_amount_ars'] ?? item['amount_ars'] ?? 0) as num) > 0)
                                TextButton.icon(
                                  onPressed: _working ? null : () => _createCommercialPaymentLink(item),
                                  icon: const Icon(Icons.link),
                                  label: const Text('Generar enlace de pago'),
                                ),
                              if (item['advertising_request_id'] != null &&
                                  (item['status'] == 'active' || item['status'] == 'honorary'))
                                TextButton.icon(
                                  onPressed: _working ? null : () => _publishAdvertiserCampaign(item),
                                  icon: const Icon(Icons.publish_outlined),
                                  label: const Text('Publicar / reintentar'),
                                ),
                              if (item['advertising_request_id'] != null)
                                TextButton.icon(
                                  onPressed: _working ? null : () => _toggleHonoraryMedal(item),
                                  icon: Icon(item['honorary_medal'] == true ? Icons.workspace_premium : Icons.military_tech_outlined),
                                  label: Text(item['honorary_medal'] == true ? 'Retirar medalla' : 'Otorgar medalla honorífica'),
                                ),
                            ]),
                          ],
                          if (_section == 'content_reports') ...[
                            const SizedBox(height: 5),
                            Text('Contenido: ${item['content_id']}',
                                style: const TextStyle(color: _muted, fontSize: 12)),
                            Text('Motivo: ${item['reason'] ?? ''}'),
                          ],
                          const SizedBox(height: 6),
                          Text('Estado: $status',
                              style:
                                  const TextStyle(color: _muted, fontSize: 12)),
                          if (_section == 'advertising_requests' && status == 'pending_review')
                            Wrap(spacing: 6, runSpacing: 4, children: [
                              TextButton.icon(
                                onPressed: _working ? null : () => _advertisingRequestStatus(item, 'approved'),
                                icon: const Icon(Icons.check_circle_outline),
                                label: const Text('Aprobar material'),
                              ),
                              TextButton.icon(
                                onPressed: _working ? null : () => _advertisingRequestStatus(item, 'rejected'),
                                icon: const Icon(Icons.cancel_outlined),
                                label: const Text('Rechazar'),
                              ),
                            ]),
                          if (_section == 'association_applications' && status == 'pending_review')
                            Wrap(spacing: 6, runSpacing: 4, children: [
                              TextButton.icon(
                                onPressed: _working ? null : () => _associationStatus(item, 'approved'),
                                icon: const Icon(Icons.check_circle_outline),
                                label: const Text('Aprobar'),
                              ),
                              TextButton.icon(
                                onPressed: _working ? null : () => _associationStatus(item, 'needs_info'),
                                icon: const Icon(Icons.help_outline),
                                label: const Text('Pedir información'),
                              ),
                              TextButton.icon(
                                onPressed: _working ? null : () => _associationStatus(item, 'rejected'),
                                icon: const Icon(Icons.cancel_outlined),
                                label: const Text('Rechazar'),
                              ),
                            ]),
                          if (_section == 'businesses' && status == 'pending')
                            Wrap(spacing: 8, children: [
                              TextButton.icon(
                                  onPressed: _working
                                      ? null
                                      : () => _businessStatus(item, 'approved'),
                                  icon: const Icon(Icons.check_circle_outline),
                                  label: const Text('Aprobar')),
                              TextButton.icon(
                                  onPressed: _working
                                      ? null
                                      : () => _businessStatus(item, 'rejected'),
                                  icon: const Icon(Icons.cancel_outlined),
                                  label: const Text('Rechazar'))
                            ]),
                          if (_section == 'community_posts')
                            Wrap(
                              alignment: WrapAlignment.end,
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                TextButton.icon(
                                  onPressed: _working ? null : () => _editCommunityPost(item),
                                  icon: const Icon(Icons.edit_outlined),
                                  label: const Text('Editar'),
                                ),
                                TextButton.icon(
                                  onPressed: _working ? null : () => _toggleCommunityPost(item),
                                  icon: Icon(item['is_visible'] == true ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                                  label: Text(item['is_visible'] == true ? 'Bloquear / ocultar' : 'Habilitar'),
                                ),
                                TextButton.icon(
                                  onPressed: _working ? null : () => _removePost(item),
                                  icon: const Icon(Icons.delete_outline),
                                  label: const Text('Eliminar'),
                                ),
                              ],
                            ),
                          if (_section == 'admin_users' && item['role'] == 'admin')
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: _working ? null : () => _removeAdmin(item),
                                icon: const Icon(Icons.person_remove_outlined),
                                label: const Text('Quitar permisos'),
                              ),
                            ),
                          if (_section == 'content_reports' && status == 'pending')
                            Wrap(spacing: 8, children: [
                              TextButton.icon(
                                onPressed: _working
                                    ? null
                                    : () => _reportStatus(item, 'resolved'),
                                icon: const Icon(Icons.check_circle_outline),
                                label: const Text('Marcar revisada'),
                              ),
                              TextButton.icon(
                                onPressed: _working
                                    ? null
                                    : () => _reportStatus(item, 'dismissed'),
                                icon: const Icon(Icons.close_outlined),
                                label: const Text('Descartar'),
                              ),
                              TextButton.icon(
                                onPressed: _working
                                    ? null
                                    : () => _removeReportedContent(item),
                                icon: const Icon(Icons.delete_forever_outlined),
                                label: Text(
                                  item['content_type'] == 'businesses'
                                      ? 'Suspender comercio'
                                      : 'Retirar contenido',
                                ),
                              ),
                            ]),
                        ])));
          }),
      ]);
}

Widget _page(String title, String subtitle, IconData icon, Widget child) =>
    SafeArea(
        child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                          gradient: const LinearGradient(
                              colors: [_green, Color(0xFF23845B)]),
                          borderRadius: BorderRadius.circular(22)),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(icon,
                                color: const Color(0xFFC6A66B), size: 34),
                            const SizedBox(height: 12),
                            Text(title,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 25,
                                    fontWeight: FontWeight.w800)),
                            const SizedBox(height: 6),
                            Text(subtitle,
                                style: const TextStyle(
                                    color: Colors.white, height: 1.4))
                          ])),
                  const SizedBox(height: 18),
                  child
                ])));
Widget _retry(String text, Future<void> Function() retry) => Column(children: [
      Text(text, textAlign: TextAlign.center),
      const SizedBox(height: 10),
      OutlinedButton(onPressed: retry, child: const Text('Reintentar'))
    ]);

class _Empty extends StatelessWidget {
  final String text;
  const _Empty({required this.text});
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(22),
      decoration:
          BoxDecoration(color: _mint, borderRadius: BorderRadius.circular(16)),
      child: Text(text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: _green, height: 1.5)));
}

String _date(dynamic value) {
  final d = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  if (d == null) return '';
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}
