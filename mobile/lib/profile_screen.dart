import 'dart:io';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';

const _forest = Color(0xFF174B3A);
const _emerald = Color(0xFF23845B);
const _mint = Color(0xFFE5F0E9);
const _cream = Color(0xFFF8F7F2);
const _ink = Color(0xFF24342D);
const _muted = Color(0xFF78847D);

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _client = Supabase.instance.client;

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _cityController = TextEditingController();
  final _provinceController = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  List<Map<String, dynamic>> _pets = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _cityController.dispose();
    _provinceController.dispose();
    super.dispose();
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)),
    );
  }

  Future<void> _loadData() async {
    final user = _client.auth.currentUser;
    if (user == null) return;

    try {
      final profile = await _client
          .from('profiles')
          .select()
          .eq('id', user.id)
          .maybeSingle();

      if (profile != null) {
        _nameController.text = profile['full_name'] ?? '';
        _phoneController.text = profile['phone'] ?? '';
        _cityController.text = profile['city'] ?? 'Corrientes';
        _provinceController.text = profile['province'] ?? 'Corrientes';
      }

      final pets = await _client
          .from('pets')
          .select()
          .eq('owner_id', user.id)
          .order('created_at', ascending: false);

      if (!mounted) return;

      setState(() {
        _pets = List<Map<String, dynamic>>.from(pets);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('No se pudieron cargar los datos: $e');
    }
  }
  Future<void> _saveProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) return;

    setState(() => _saving = true);

    try {
      await _client.from('profiles').update({
        'full_name': _nameController.text.trim(),
        'phone': _phoneController.text.trim(),
        'city': _cityController.text.trim(),
        'province': _provinceController.text.trim(),
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', user.id);

      if (!mounted) return;
      _message('Perfil actualizado correctamente.');
    } catch (e) {
      if (!mounted) return;
      _message('Error al guardar: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

Future<String> _uploadPetPhoto(XFile image, String userId) async {
  final extension = image.name.split('.').last.toLowerCase();
  final fileName = '${DateTime.now().microsecondsSinceEpoch}.$extension';
  final filePath = '$userId/$fileName';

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
  Future<void> _addPet({Map<String, dynamic>? pet}) async {
    final editing = pet != null;

    final name = TextEditingController(
      text: pet?['name']?.toString() ?? '',
    );
    final breed = TextEditingController(
      text: pet?['breed']?.toString() ?? '',
    );
    final description = TextEditingController(
      text: pet?['description']?.toString() ?? '',
    );

    final savedBirthDate = pet?['birth_date']?.toString() ?? '';
    final birthDate = TextEditingController(
      text: savedBirthDate.length >= 10
          ? savedBirthDate.substring(0, 10)
          : savedBirthDate,
    );

    String species = pet?['species']?.toString() ?? 'dog';
    String sex = pet?['sex']?.toString() ?? 'unknown';
XFile? selectedImage;
String? photoUrl = pet?['photo_url']?.toString();
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, refresh) {
            return AlertDialog(
              title: Text(
                editing ? 'Editar mascota' : 'Agregar mascota',
              ),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
  if (selectedImage != null)
    ClipRRect(
      borderRadius: BorderRadius.circular(60),
      child: Image.file(
        File(selectedImage!.path),
        width: 110,
        height: 110,
        fit: BoxFit.cover,
      ),
    )
  else if (photoUrl != null && photoUrl!.isNotEmpty)
    ClipRRect(
      borderRadius: BorderRadius.circular(60),
      child: Image.network(
        photoUrl!,
        width: 110,
        height: 110,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) =>
            const Icon(Icons.pets, size: 60),
      ),
    )
  else
    const CircleAvatar(
      radius: 55,
      child: Icon(Icons.pets, size: 45),
    ),

  const SizedBox(height: 12),

  OutlinedButton.icon(
    onPressed: () async {
      final picker = ImagePicker();
      final image = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );

      if (image != null) {
        refresh(() => selectedImage = image);
      }
    },
    icon: const Icon(Icons.photo_library),
    label: const Text('Elegir foto'),
  ),

  const SizedBox(height: 16),

  TextFormField(
    controller: name,
    decoration: const InputDecoration(
                          labelText: 'Nombre *',
                        ),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                                ? 'Ingresá un nombre'
                                : null,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: species,
                        decoration: const InputDecoration(
                          labelText: 'Especie',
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
                            refresh(() => species = value);
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: breed,
                        decoration: const InputDecoration(
                          labelText: 'Raza',
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: sex,
                        decoration: const InputDecoration(
                          labelText: 'Sexo',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'unknown',
                            child: Text('No especificado'),
                          ),
                          DropdownMenuItem(
                            value: 'female',
                            child: Text('Hembra'),
                          ),
                          DropdownMenuItem(
                            value: 'male',
                            child: Text('Macho'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            refresh(() => sex = value);
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: birthDate,
                        decoration: const InputDecoration(
                          labelText: 'Nacimiento (AAAA-MM-DD)',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: description,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Descripción',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, false);
                  },
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () async {
                    if (!formKey.currentState!.validate()) return;

                    DateTime? date;
                    if (birthDate.text.trim().isNotEmpty) {
                      date = DateTime.tryParse(birthDate.text.trim());
                      if (date == null) {
                        _message('Usá el formato AAAA-MM-DD.');
                        return;
                      }
                    }

                    final user = _client.auth.currentUser;
                    if (user == null) return;
if (selectedImage != null) {
  photoUrl = await _uploadPetPhoto(selectedImage!, user.id);
}
                    final petData = {
                      'name': name.text.trim(),
                      'photo_url': photoUrl,
                      'species': species,
                      'breed': breed.text.trim().isEmpty
                          ? null
                          : breed.text.trim(),
                      'sex': sex,
                      'birth_date':
                          date?.toIso8601String().split('T').first,
                      'description': description.text.trim().isEmpty
                          ? null
                          : description.text.trim(),
                    };

                    try {
                      if (editing) {
                        await _client
                            .from('pets')
                            .update(petData)
                            .eq('id', pet!['id']);
                      } else {
                        await _client.from('pets').insert({
                          'owner_id': user.id,
                          ...petData,
                        });
                      }

                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext, true);
                      }
                    } catch (e) {
                      _message(
                        editing
                            ? 'Error al editar mascota: $e'
                            : 'Error al agregar mascota: $e',
                      );
                    }
                  },
                  child: Text(
                    editing ? 'Guardar cambios' : 'Guardar mascota',
                  ),
                ),
              ],
            );
          },
        );
      },
    );

        await Future.delayed(const Duration(milliseconds: 300));

    name.dispose();
    breed.dispose();
    description.dispose();
    birthDate.dispose();

    if (saved == true) {
      await _loadData();
      if (mounted) {
        _message(
          editing
              ? 'Mascota actualizada correctamente.'
              : 'Mascota agregada correctamente.',
        );
      }
    }
  }
  Future<void> _deletePet(String petId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar mascota'),
        content: const Text(
          '¿Querés eliminar esta mascota?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await _client.from('pets').delete().eq('id', petId);
      await _loadData();
      if (mounted) _message('Mascota eliminada.');
    } catch (e) {
      if (mounted) _message('Error al eliminar: $e');
    }
  }

  String _speciesName(String? species) {
    switch (species) {
      case 'dog':
        return 'Perro';
      case 'cat':
        return 'Gato';
      default:
        return 'Otro';
    }
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    TextInputType? keyboardType,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: _cream,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: _emerald),
      );
    }

    return Container(
      color: _cream,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: _forest,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                children: [
                  const CircleAvatar(
                    radius: 34,
                    backgroundColor: _mint,
                    child: Icon(
                      Icons.person_rounded,
                      size: 38,
                      color: _forest,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _nameController.text.isEmpty
                        ? 'Mi perfil'
                        : _nameController.text,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'Tu espacio en PET CONECTA',
                    style: TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Mis datos personales',
              style: TextStyle(
                color: _forest,
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 14),
            _field('Nombre completo', _nameController),
            _field(
              'Teléfono',
              _phoneController,
              keyboardType: TextInputType.phone,
            ),
            _field('Ciudad', _cityController),
            _field('Provincia', _provinceController),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving ? null : _saveProfile,
                style: FilledButton.styleFrom(
                  backgroundColor: _forest,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.save_outlined),
                label: Text(
                  _saving ? 'Guardando...' : 'Guardar mis datos',
                ),
              ),
            ),
            const SizedBox(height: 30),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Mis mascotas',
                  style: TextStyle(
                    color: _forest,
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                FilledButton.icon(
                  onPressed: _addPet,
                  style: FilledButton.styleFrom(
                    backgroundColor: _emerald,
                  ),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Agregar'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_pets.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Column(
                  children: [
                    Icon(
                      Icons.pets_rounded,
                      size: 42,
                      color: _muted,
                    ),
                    SizedBox(height: 10),
                    Text(
                      'Todavía no registraste mascotas.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _muted),
                    ),
                    SizedBox(height: 5),
                    Text(
                      'Agregá tu primera mascota para comenzar.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _ink),
                    ),
                  ],
                ),
              )
            else
              ..._pets.map((pet) {
                return InkWell(
  onTap: () => _addPet(pet: pet),
  borderRadius: BorderRadius.circular(18),
  child: Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
  radius: 25,
  backgroundColor: _mint,
  backgroundImage: pet['photo_url'] != null &&
          pet['photo_url'].toString().isNotEmpty
      ? NetworkImage(pet['photo_url'].toString())
      : null,
  child: pet['photo_url'] == null ||
          pet['photo_url'].toString().isEmpty
      ? const Icon(
          Icons.pets_rounded,
          color: _forest,
        )
      : null,
),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pet['name'] ?? 'Mascota',
                              style: const TextStyle(
                                color: _forest,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${_speciesName(pet['species'])}'
                              '${pet['breed'] == null ? '' : ' · ${pet['breed']}'}',
                              style: const TextStyle(color: _muted),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Eliminar mascota',
                        onPressed: () =>
                            _deletePet(pet['id'].toString()),
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.redAccent,
                        ),
                      ),
                    ],
                  ),
                ),
                );
              }),
              const SizedBox(height: 30),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        title: const Text('Cerrar sesión'),
                        content: const Text(
                          '¿Querés salir de tu cuenta de PET CONECTA?',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () =>
                                Navigator.pop(dialogContext, false),
                            child: const Text('Cancelar'),
                          ),
                          FilledButton(
                            onPressed: () =>
                                Navigator.pop(dialogContext, true),
                            child: const Text('Cerrar sesión'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      await _client.auth.signOut();
                    }
                  },
                  icon: const Icon(Icons.logout),
                  label: const Text('Cerrar sesión'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}