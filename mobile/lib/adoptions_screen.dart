import 'dart:io';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'argentina_locations.dart';
import 'content_moderation.dart';

const _adoptionForest = Color(0xFF174B3A);
const _adoptionEmerald = Color(0xFF23845B);
const _adoptionMint = Color(0xFFE5F0E9);
const _adoptionCream = Color(0xFFF8F7F2);
const _adoptionInk = Color(0xFF24342D);
const _adoptionMuted = Color(0xFF78847D);

class AdoptionsScreen extends StatefulWidget {
  const AdoptionsScreen({super.key});

  @override
  State<AdoptionsScreen> createState() => _AdoptionsScreenState();
}

class _AdoptionsScreenState extends State<AdoptionsScreen> {
  final _client = Supabase.instance.client;

  List<Map<String, dynamic>> _adoptions = [];
  bool _loading = true;
  String _adoptionIntent = 'adopt';

// Filtros de busqueda
String _filterSpecies = 'all';
String _filterSex = 'all';
final _filterCityController = TextEditingController();

  final nameController = TextEditingController();
  final breedController = TextEditingController();
  final ageController = TextEditingController();
  final cityController = TextEditingController();
  final descriptionController = TextEditingController();

  @override
  void dispose() {
    nameController.dispose();
    breedController.dispose();
    ageController.dispose();
    cityController.dispose();
    descriptionController.dispose();
    _filterCityController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadAdoptions();
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
List<Map<String, dynamic>> get _filteredAdoptions {
  final city = _filterCityController.text.trim().toLowerCase();

  return _adoptions.where((adoption) {
    final speciesMatches = _filterSpecies == 'all' ||
        adoption['species']?.toString() == _filterSpecies;

    final sexMatches = _filterSex == 'all' ||
        adoption['sex']?.toString() == _filterSex;

    final adoptionCity =
        '${adoption['city'] ?? ''} ${adoption['province'] ?? ''}'.toLowerCase();

    final cityMatches =
        city.isEmpty || adoptionCity.contains(city);

    return speciesMatches && sexMatches && cityMatches;
  }).toList();
}
  Future<void> _loadAdoptions() async {
    setState(() => _loading = true);

    try {
      final user = _client.auth.currentUser;
      final blockedRows = user == null
          ? <dynamic>[]
          : await _client
              .from('user_blocks')
              .select('blocked_id')
              .eq('blocker_id', user.id);
      final blockedIds =
          blockedRows.map((row) => row['blocked_id'].toString()).toSet();
      final result = await _client
          .from('adoptions')
          .select()
          .eq('status', 'available')
          .order('created_at', ascending: false);

      if (!mounted) return;

      setState(() {
        _adoptions = List<Map<String, dynamic>>.from(result)
            .where((item) =>
                !blockedIds.contains(item['publisher_id']?.toString()))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('No se pudieron cargar las adopciones. Revisá tu conexión e intentá nuevamente.');
    }
  }

  Future<String> _uploadAdoptionPhoto(
    XFile image,
    String userId,
  ) async {
    final extension = image.name.split('.').last.toLowerCase();
    final fileName = '${DateTime.now().microsecondsSinceEpoch}.$extension';
    final filePath = '$userId/adoptions/$fileName';

    final contentType = switch (extension) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };

    await _client.storage.from('pet-photos').uploadBinary(
          filePath,
          await image.readAsBytes(),
          fileOptions: FileOptions(contentType: contentType),
        );

    return _client.storage.from('pet-photos').getPublicUrl(filePath);
  }

  Future<bool> _publishAdoption({
    required String name,
    required String species,
    required String sex,
    required String breed,
    required String age,
    required String city,
    required String province,
    required String description,
    XFile? image,
  }) async {
    final user = _client.auth.currentUser;

    if (user == null) {
      _message('Tenés que iniciar sesión para publicar.');
      return false;
    }

    try {
      String? photoUrl;

      if (image != null) {
        photoUrl = await _uploadAdoptionPhoto(image, user.id);
      }

      await _client.from('adoptions').insert({
        'publisher_id': user.id,
        'pet_name': name,
        'species': species,
        'sex': sex,
        'breed': breed.isEmpty ? null : breed,
        'age_description': age,
        'city': city,
        'province': province,
        'description': description,
        'photo_url': photoUrl,
        'status': 'available',
      });

      _message('¡Publicación creada correctamente!');
      await _loadAdoptions();
      return true;
    } catch (e) {
      _message('No se pudo publicar la adopción: $e');
      return false;
    }
  }

Future<bool> _updateAdoption({
  required dynamic adoptionId,
  required String name,
  required String species,
  required String sex,
  required String breed,
  required String age,
  required String city,
  required String province,
  required String description,
  XFile? image,
}) async {
  final user = _client.auth.currentUser;

  if (user == null) {
    _message('Tenés que iniciar sesión.');
    return false;
  }

  try {
    final data = <String, dynamic>{
      'pet_name': name,
      'species': species,
      'sex': sex,
      'breed': breed.isEmpty ? null : breed,
      'age_description': age,
      'city': city,
      'province': province,
      'description': description,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    if (image != null) {
      data['photo_url'] = await _uploadAdoptionPhoto(image, user.id);
    }

    final result = await _client
        .from('adoptions')
        .update(data)
        .eq('id', adoptionId)
        .eq('publisher_id', user.id)
        .select('id');

    if (result.isEmpty) {
      _message('No se pudo modificar la adopción: el servidor no actualizó ningún registro.');
      return false;
    }

    // La lista se recarga después de cerrar el diálogo de edición.
    // Evita reconstruir la pantalla principal mientras el diálogo sigue abierto.
    return true;
  } catch (e) {
    _message('No se pudo modificar la adopción: $e');
    return false;
  }
}

Future<void> _deleteAdoption(Map<String, dynamic> adoption) async {
  final user = _client.auth.currentUser;

  if (user == null) {
    _message('Tenés que iniciar sesión.');
    return;
  }

  if (adoption['publisher_id']?.toString() != user.id) {
    _message('Solo podés eliminar tus propias publicaciones.');
    return;
  }

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Eliminar publicación'),
      content: const Text(
        '¿Estás seguro de que querés eliminar esta publicación? '
        'Esta acción no se puede deshacer.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.red,
          ),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Eliminar'),
        ),
      ],
    ),
  );

  if (confirmed != true || !mounted) return;

  try {
    await _client
        .from('adoptions')
        .delete()
        .eq('id', adoption['id'])
        .eq('publisher_id', user.id);

    _message('Publicación eliminada correctamente.');
    await _loadAdoptions();
  } catch (e) {
    _message('No se pudo eliminar la adopción: $e');
  }
}

  Future<void> _showPublishForm() async {
    final formKey = GlobalKey<FormState>();

    String species = 'dog';
    String sex = 'unknown';
    String? province;
    XFile? selectedImage;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: Colors.white,
              title: const Text(
                'Dar una mascota en adopción',
                style: TextStyle(
                  color: _adoptionForest,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          onTap: () async {
                            final image = await ImagePicker().pickImage(
                              source: ImageSource.gallery,
                              imageQuality: 80,
                            );

                            if (image != null) {
                              setDialogState(() {
                                selectedImage = image;
                              });
                            }
                          },
                          child: Container(
                            height: 155,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: _adoptionMint,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: selectedImage == null
                                ? const Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.add_a_photo_outlined,
                                        size: 36,
                                        color: _adoptionForest,
                                      ),
                                      SizedBox(height: 8),
                                      Text('Agregar fotografía'),
                                    ],
                                  )
                                : ClipRRect(
                                    borderRadius: BorderRadius.circular(16),
                                    child: Image.file(
                                      File(selectedImage!.path),
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) {
                                        return const Center(
                                          child: Icon(
                                            Icons.check_circle,
                                            color: _adoptionForest,
                                            size: 35,
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: nameController,
                          decoration: const InputDecoration(
                            labelText: 'Nombre de la mascota *',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                                  ? 'Ingresá el nombre'
                                  : null,
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: species,
                          decoration: const InputDecoration(
                            labelText: 'Especie',
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'dog',
                              child: Text('Perro'),
                            ),
                            DropdownMenuItem(
                              value: 'cat',
                              child: Text('Gato'),
                            ),
                            DropdownMenuItem(
                              value: 'other',
                              child: Text('Otro'),
                            ),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setDialogState(() => species = value);
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: sex,
                          decoration: const InputDecoration(
                            labelText: 'Sexo',
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'female',
                              child: Text('Hembra'),
                            ),
                            DropdownMenuItem(
                              value: 'male',
                              child: Text('Macho'),
                            ),
                            DropdownMenuItem(
                              value: 'unknown',
                              child: Text('Desconocido'),
                            ),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setDialogState(() => sex = value);
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: breedController,
                          decoration: const InputDecoration(
                            labelText: 'Raza',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: ageController,
                          decoration: const InputDecoration(
                            labelText: 'Edad (ej.: 3 meses, 2 años) *',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                                  ? 'Ingresá la edad'
                                  : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: cityController,
                          decoration: const InputDecoration(
                            labelText: 'Ciudad *',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                                  ? 'Ingresá la ciudad'
                                  : null,
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: province,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Provincia *',
                            border: OutlineInputBorder(),
                          ),
                          items: argentinaProvinces.map((item) => DropdownMenuItem(
                            value: item,
                            child: Text(item),
                          )).toList(),
                          onChanged: (value) => setDialogState(() => province = value),
                          validator: (value) => value == null ? 'Elegí una provincia' : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: descriptionController,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Descripción *',
                            hintText: 'Contanos sobre esta mascota...',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                                  ? 'Ingresá una descripción'
                                  : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(dialogContext),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _adoptionForest,
                  ),
                  onPressed: saving
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;

                          setDialogState(() => saving = true);

                          final published = await _publishAdoption(
                            name: nameController.text.trim(),
                            species: species,
                            sex: sex,
                            breed: breedController.text.trim(),
                            age: ageController.text.trim(),
                            city: cityController.text.trim(),
                            province: province ?? '',
                            description: descriptionController.text.trim(),
                            image: selectedImage,
                          );

                          if (!dialogContext.mounted) return;

                          if (published) {
                            Navigator.pop(dialogContext);
                          } else {
                            setDialogState(() => saving = false);
                          }
                        },
                  child: saving
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Publicar'),
                ),
              ],
            );
          },
        );
      },
    );

    // Limpiar el formulario únicamente cuando el usuario terminó de publicar.
    nameController.clear();
    breedController.clear();
    ageController.clear();
    cityController.clear();
    descriptionController.clear();
  }

  String _speciesLabel(String? species) {
    switch (species) {
      case 'dog':
        return 'Perro';
      case 'cat':
        return 'Gato';
      default:
        return 'Otro';
    }
  }

  String _sexLabel(String? sex) {
    switch (sex) {
      case 'female':
        return 'Hembra';
      case 'male':
        return 'Macho';
      case 'unknown':
        return 'Desconocido';
      default:
        return 'No especificado';
    }
  }

  Widget _adoptionCard(Map<String, dynamic> adoption) {
    final photoUrl = adoption['photo_url']?.toString() ?? '';
    final name = adoption['pet_name']?.toString() ?? 'Sin nombre';
    final breed = adoption['breed']?.toString() ?? '';
    final age = adoption['age_description']?.toString() ?? '';
    final city = [adoption['city'], adoption['province']]
        .where((v) => v != null && v.toString().trim().isNotEmpty)
        .join(', ');
final currentUser = _client.auth.currentUser;
final isOwner = currentUser != null &&
    adoption['publisher_id']?.toString() == currentUser.id;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(20),
            ),
            child: SizedBox(
              height: 190,
              width: double.infinity,
              child: photoUrl.isNotEmpty
                  ? Image.network(
                      photoUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _photoPlaceholder(),
                    )
                  : _photoPlaceholder(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        style: const TextStyle(
                          color: _adoptionForest,
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: _adoptionMint,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'En adopción',
                        style: TextStyle(
                          color: _adoptionForest,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (!isOwner)
                      contentModerationMenu(
                        context: context,
                        client: _client,
                        contentType: 'adoptions',
                        contentId: adoption['id'].toString(),
                        contentLabel: 'esta publicación de adopción',
                        onBlocked: () { _loadAdoptions(); },
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  [
                    _speciesLabel(adoption['species']?.toString()),
                    _sexLabel(adoption['sex']?.toString()),
                    if (breed.isNotEmpty) breed,
                    if (age.isNotEmpty) age,
                  ].join(', '),
                  style: const TextStyle(color: _adoptionMuted),
                ),
                if (city.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 17,
                        color: _adoptionEmerald,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        city,
                        style: const TextStyle(color: _adoptionMuted),
                      ),
                    ],
                  ),
                ],
                if ((adoption['description']?.toString() ?? '').isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    adoption['description'].toString(),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _adoptionInk,
                      height: 1.4,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                
Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    OutlinedButton(
      onPressed: () => _showAdoptionDetails(adoption),
      style: OutlinedButton.styleFrom(
        foregroundColor: _adoptionForest,
        side: const BorderSide(color: _adoptionEmerald),
        padding: const EdgeInsets.symmetric(vertical: 12),
      ),
      child: const Text('Conocer más'),
    ),
    if (isOwner) ...[
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _showEditForm(adoption),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Editar'),
              style: OutlinedButton.styleFrom(
                foregroundColor: _adoptionForest,
                side: const BorderSide(color: _adoptionEmerald),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _deleteAdoption(adoption),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Eliminar'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
                side: const BorderSide(color: Colors.red),
              ),
            ),
          ),
        ],
      ),
    ],
  ],
),

                    
              ],
            ),
          ),
        ],
      ),
    );
  }

Future<void> _showEditForm(Map<String, dynamic> adoption) async {
  final user = _client.auth.currentUser;

  if (user == null ||
      adoption['publisher_id']?.toString() != user.id) {
    _message('Solo podés editar tus propias publicaciones.');
    return;
  }

  final formKey = GlobalKey<FormState>();

  final editName = TextEditingController(
    text: adoption['pet_name']?.toString() ?? '',
  );
  final editBreed = TextEditingController(
    text: adoption['breed']?.toString() ?? '',
  );
  final editAge = TextEditingController(
    text: adoption['age_description']?.toString() ?? '',
  );
  final editCity = TextEditingController(
    text: adoption['city']?.toString() ?? '',
  );
  String? province = argentinaProvinces.contains(adoption['province']?.toString())
      ? adoption['province']?.toString()
      : null;
  final editDescription = TextEditingController(
    text: adoption['description']?.toString() ?? '',
  );

  String species = adoption['species']?.toString() ?? 'dog';
  String sex = adoption['sex']?.toString() ?? 'unknown';
  XFile? selectedImage;
  bool saving = false;
  bool updated = false;

  try {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: Colors.white,
              title: const Text(
                'Modificar publicación',
                style: TextStyle(
                  color: _adoptionForest,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          onTap: () async {
                            final image = await ImagePicker().pickImage(
                              source: ImageSource.gallery,
                              imageQuality: 80,
                            );

                            if (image != null) {
                              setDialogState(() {
                                selectedImage = image;
                              });
                            }
                          },
                          child: Container(
                            height: 145,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: _adoptionMint,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: selectedImage != null
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(16),
                                    child: Image.file(
                                      File(selectedImage!.path),
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                : (adoption['photo_url'] != null &&
                                        adoption['photo_url'].toString().isNotEmpty)
                                    ? ClipRRect(
                                        borderRadius: BorderRadius.circular(16),
                                        child: Image.network(
                                          adoption['photo_url'].toString(),
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                              const Icon(Icons.add_a_photo),
                                        ),
                                      )
                                    : const Icon(
                                        Icons.add_a_photo,
                                        size: 38,
                                        color: _adoptionForest,
                                      ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: editName,
                          decoration: const InputDecoration(
                            labelText: 'Nombre de la mascota',
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) =>
                              v == null || v.trim().isEmpty
                                  ? 'Ingresá el nombre'
                                  : null,
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: species,
                          decoration: const InputDecoration(
                            labelText: 'Especie',
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'dog', child: Text('Perro')),
                            DropdownMenuItem(value: 'cat', child: Text('Gato')),
                            DropdownMenuItem(value: 'other', child: Text('Otro')),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setDialogState(() => species = v);
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: sex,
                          decoration: const InputDecoration(
                            labelText: 'Sexo',
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'female', child: Text('Hembra')),
                            DropdownMenuItem(value: 'male', child: Text('Macho')),
                            DropdownMenuItem(value: 'unknown', child: Text('Desconocido')),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setDialogState(() => sex = v);
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: editBreed,
                          decoration: const InputDecoration(
                            labelText: 'Raza',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: editAge,
                          decoration: const InputDecoration(
                            labelText: 'Edad',
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) =>
                              v == null || v.trim().isEmpty
                                  ? 'Ingresá la edad'
                                  : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: editCity,
                          decoration: const InputDecoration(
                            labelText: 'Ciudad',
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) =>
                              v == null || v.trim().isEmpty
                                  ? 'Ingresá la ciudad'
                                  : null,
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: province,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Provincia',
                            border: OutlineInputBorder(),
                          ),
                          items: argentinaProvinces.map((item) => DropdownMenuItem(
                            value: item,
                            child: Text(item),
                          )).toList(),
                          onChanged: (value) => setDialogState(() => province = value),
                          validator: (value) => value == null ? 'Elegí una provincia' : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: editDescription,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Descripción',
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) =>
                              v == null || v.trim().isEmpty
                                  ? 'Ingresá una descripción'
                                  : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _adoptionForest,
                  ),
                  onPressed: saving
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;

                          setDialogState(() => saving = true);

                          final success = await _updateAdoption(
                            adoptionId: adoption['id'],
                            name: editName.text.trim(),
                            species: species,
                            sex: sex,
                            breed: editBreed.text.trim(),
                            age: editAge.text.trim(),
                            city: editCity.text.trim(),
                            province: province ?? '',
                            description: editDescription.text.trim(),
                            image: selectedImage,
                          );

                          if (!dialogContext.mounted) return;

                          if (success) {
                            updated = true;
                            Navigator.pop(dialogContext);
                          } else {
                            setDialogState(() => saving = false);
                          }
                        },
                  child: saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Guardar cambios'),
                ),
              ],
            );
          },
        );
      },
    );

    if (updated && mounted) {
      await _loadAdoptions();
      _message('¡Publicación actualizada correctamente!');
    }
  } finally {
    editName.dispose();
    editBreed.dispose();
    editAge.dispose();
    editCity.dispose();
    editDescription.dispose();
  }
}

  void _showAdoptionDetails(Map<String, dynamic> adoption) {
    final photoUrl = adoption['photo_url']?.toString() ?? '';
    final name = adoption['pet_name']?.toString() ?? 'Sin nombre';
    final breed = adoption['breed']?.toString() ?? 'No especificada';
    final age = adoption['age_description']?.toString() ?? 'No especificada';
    final city = [adoption['city'], adoption['province']]
        .where((v) => v != null && v.toString().trim().isNotEmpty)
        .join(', ');
    final location = city.isEmpty ? 'No especificada' : city;
    final description =
        adoption['description']?.toString() ?? 'Sin descripción';
    final species = _speciesLabel(adoption['species']?.toString());
    final sex = _sexLabel(adoption['sex']?.toString());

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _adoptionCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(24),
        ),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.85,
          maxChildSize: 0.95,
          minChildSize: 0.5,
          builder: (context, scrollController) {
            return ListView(
              controller: scrollController,
              padding: const EdgeInsets.all(20),
              children: [
                if (photoUrl.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.network(
                      photoUrl,
                      height: 230,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) {
                        return _photoPlaceholder();
                      },
                    ),
                  )
                else
                  SizedBox(
                    height: 180,
                    child: _photoPlaceholder(),
                  ),
                const SizedBox(height: 20),
                Text(
                  name,
                  style: const TextStyle(
                    color: _adoptionForest,
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Especie: $species',
                  style: const TextStyle(color: _adoptionInk),
                ),
                Text(
                  'Sexo: $sex',
                  style: const TextStyle(color: _adoptionInk),
                ),
                Text(
                  'Raza: $breed',
                  style: const TextStyle(color: _adoptionInk),
                ),
                Text(
                  'Edad: $age',
                  style: const TextStyle(color: _adoptionInk),
                ),
                Text(
                  'Ubicación: $location',
                  style: const TextStyle(color: _adoptionInk),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Sobre esta mascota',
                  style: TextStyle(
                    color: _adoptionForest,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  description,
                  style: const TextStyle(
                    color: _adoptionInk,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _adoptionForest,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: const Text('Volver'),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _photoPlaceholder() {
    return Container(
      color: _adoptionMint,
      child: const Center(
        child: Icon(
          Icons.pets_rounded,
          size: 65,
          color: _adoptionForest,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _adoptionCream,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadAdoptions,
          color: _adoptionForest,
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(
                    color: _adoptionForest,
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
                  children: [
                    const Text(
                      'Adopciones',
                      style: TextStyle(
                        color: _adoptionForest,
                        fontSize: 27,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Encontrá un nuevo amigo o ayudalo a encontrar una familia.',
                      style: TextStyle(
                        color: _adoptionMuted,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _adoptionMint),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '¿Qué querés hacer?',
                            style: TextStyle(
                              color: _adoptionForest,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () => setState(
                                    () => _adoptionIntent = 'adopt',
                                  ),
                                  icon: const Icon(Icons.favorite_border),
                                  label: const Text('Quiero adoptar'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: _adoptionIntent == 'adopt'
                                        ? _adoptionForest
                                        : _adoptionMuted,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () async {
                                    setState(
                                      () => _adoptionIntent = 'offer',
                                    );
                                    await _showPublishForm();
                                  },
                                  icon: const Icon(Icons.add_a_photo_outlined),
                                  label: const Text('Doy en adopción'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: _adoptionForest,
                                    side: const BorderSide(
                                      color: _adoptionForest,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _adoptionIntent == 'adopt'
                                ? 'Explorá las mascotas disponibles y contactá a quien las publica.'
                                : 'Completá el formulario para ofrecer una mascota en adopción.',
                            style: const TextStyle(
                              color: _adoptionMuted,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: _adoptionMint),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Buscar mascotas',
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.bold,
          color: _adoptionForest,
        ),
      ),
      const SizedBox(height: 14),
      DropdownButtonFormField<String>(
        initialValue: _filterSpecies,
        decoration: const InputDecoration(
          labelText: 'Especie',
          border: OutlineInputBorder(),
        ),
        items: const [
          DropdownMenuItem(value: 'all', child: Text('Todas')),
          DropdownMenuItem(value: 'dog', child: Text('Perros')),
          DropdownMenuItem(value: 'cat', child: Text('Gatos')),
          DropdownMenuItem(value: 'other', child: Text('Otros')),
        ],
        onChanged: (value) {
          if (value == null) return;
          setState(() => _filterSpecies = value);
        },
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        initialValue: _filterSex,
        decoration: const InputDecoration(
          labelText: 'Sexo',
          border: OutlineInputBorder(),
        ),
        items: const [
          DropdownMenuItem(value: 'all', child: Text('Todos')),
          DropdownMenuItem(value: 'female', child: Text('Hembra')),
          DropdownMenuItem(value: 'male', child: Text('Macho')),
          DropdownMenuItem(value: 'unknown', child: Text('Desconocido')),
        ],
        onChanged: (value) {
          if (value == null) return;
          setState(() => _filterSex = value);
        },
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _filterCityController,
        decoration: const InputDecoration(
          labelText: 'Ciudad',
          hintText: 'Ej.: Rosario o Santa Fe',
          prefixIcon: Icon(Icons.location_on_outlined),
          border: OutlineInputBorder(),
        ),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: () {
            setState(() {
              _filterSpecies = 'all';
              _filterSex = 'all';
              _filterCityController.clear();
            });
          },
          icon: const Icon(Icons.restart_alt),
          label: const Text('Limpiar filtros'),
        ),
      ),
    ],
  ),
),
const SizedBox(height: 24),const SizedBox(height: 24),
                    if (_adoptions.isEmpty)
  Container(
    padding: const EdgeInsets.all(28),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
    ),
    child: const Column(
      children: [
        Icon(
          Icons.pets_rounded,
          size: 55,
          color: _adoptionEmerald,
        ),
        SizedBox(height: 12),
        Text(
          'Todavía no hay mascotas publicadas',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _adoptionForest,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        SizedBox(height: 6),
        Text(
          'Podés ser el primero en publicar una mascota en adopción.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _adoptionMuted,
          ),
        ),
      ],
    ),
  )
else if (_filteredAdoptions.isEmpty)
  Container(
    padding: const EdgeInsets.all(28),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      children: [
        const Icon(
          Icons.search_off_rounded,
          size: 50,
          color: _adoptionEmerald,
        ),
        const SizedBox(height: 12),
        const Text(
          'No encontramos mascotas',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _adoptionForest,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Probá cambiar los filtros de búsqueda.',
          textAlign: TextAlign.center,
          style: TextStyle(color: _adoptionMuted),
        ),
        TextButton(
          onPressed: () {
            setState(() {
              _filterSpecies = 'all';
              _filterSex = 'all';
              _filterCityController.clear();
            });
          },
          child: const Text('Limpiar filtros'),
        ),
      ],
    ),
  )
else ...[
                      Text(
                        '${_adoptions.length} ${_filteredAdoptions.length == 1 ? 'mascota disponible' : 'mascotas disponibles'}',
                        style: const TextStyle(
                          color: _adoptionForest,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 14),
                      ..._filteredAdoptions.map(_adoptionCard),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}
