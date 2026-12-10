import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

const _vetForest = Color(0xFF174B3A);
const _vetEmerald = Color(0xFF23845B);
const _vetMint = Color(0xFFE5F0E9);
const _vetCream = Color(0xFFF8F7F2);
const _vetInk = Color(0xFF24342D);
const _vetMuted = Color(0xFF78847D);

class VeterinaryServicesScreen extends StatefulWidget {
  final bool servicesMode;

  const VeterinaryServicesScreen({
    super.key,
    this.servicesMode = false,
  });

  @override
  State<VeterinaryServicesScreen> createState() =>
      _VeterinaryServicesScreenState();
}

class _VeterinaryServicesScreenState extends State<VeterinaryServicesScreen> {
  final _formKey = GlobalKey<FormState>();
  final _clinicController = TextEditingController();
  final _phoneController = TextEditingController();
  final _petController = TextEditingController();
  final _notesController = TextEditingController();

  String _service = 'Consulta general';
  DateTime? _preferredDate;
  bool _openingWhatsApp = false;

  @override
  void dispose() {
    _clinicController.dispose();
    _phoneController.dispose();
    _petController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _chooseDate() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _preferredDate ?? now.add(const Duration(days: 1)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
      helpText: 'Elegí una fecha tentativa',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (selected != null && mounted) {
      setState(() => _preferredDate = selected);
    }
  }

  String _formatDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';

  Future<void> _requestAppointment() async {
    if (!_formKey.currentState!.validate()) return;

    final phone = _phoneController.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (phone.length < 10 || phone.length > 15) {
      _showMessage('Revisá el número: incluí el código de país y área.');
      return;
    }

    setState(() => _openingWhatsApp = true);
    final dateText = _preferredDate == null
        ? 'A coordinar'
        : _formatDate(_preferredDate!);
    final message = [
      'Hola, quisiera solicitar un turno.',
      'Centro/profesional: ${_clinicController.text.trim()}',
      'Mascota: ${_petController.text.trim()}',
      'Servicio: $_service',
      'Fecha preferida: $dateText',
      if (_notesController.text.trim().isNotEmpty)
        'Comentarios: ${_notesController.text.trim()}',
      '',
      'Enviado desde PET CONECTA.',
    ].join('\n');

    final uri = Uri.https('wa.me', '/$phone', {'text': message});
    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        _showMessage('No se pudo abrir WhatsApp. Verificá que esté instalado.');
      }
    } catch (_) {
      if (mounted) {
        _showMessage('No se pudo abrir el enlace de WhatsApp.');
      }
    } finally {
      if (mounted) setState(() => _openingWhatsApp = false);
    }
  }

  Future<void> _openVeterinarySearch() async {
    final query = widget.servicesMode
        ? 'servicios para mascotas en Corrientes Argentina'
        : 'veterinarias en Corrientes Argentina';
    final uri = Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': query});
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) _showMessage('No se pudo abrir el mapa.');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.servicesMode ? 'Servicios para mascotas' : 'Veterinarias';
    final subtitle = widget.servicesMode
        ? 'Profesionales y cuidados para cada etapa'
        : 'Encontrá atención veterinaria para tu compañero';

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(23),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_vetForest, _vetEmerald],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    widget.servicesMode
                        ? Icons.pets_rounded
                        : Icons.medical_services_rounded,
                    color: const Color(0xFFC6A66B),
                    size: 38,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: Colors.white,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            _infoCard(
              icon: Icons.location_on_outlined,
              title: 'Encontrá opciones en tu zona',
              description:
                  'Consultá centros y profesionales en Corrientes. '
                  'La búsqueda se abre en Google Maps.',
              action: OutlinedButton.icon(
                onPressed: _openVeterinarySearch,
                icon: const Icon(Icons.map_outlined),
                label: const Text('Buscar en el mapa'),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Solicitar un turno',
              style: TextStyle(
                color: _vetInk,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Completá los datos y PET CONECTA preparará un mensaje '
              'para enviar al profesional por WhatsApp.',
              style: TextStyle(color: _vetMuted, height: 1.45),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFE8EAE3)),
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    _textField(
                      controller: _clinicController,
                      label: 'Veterinaria o profesional',
                      hint: 'Nombre del centro o profesional',
                      icon: Icons.local_hospital_outlined,
                    ),
                    const SizedBox(height: 12),
                    _textField(
                      controller: _phoneController,
                      label: 'WhatsApp de contacto',
                      hint: 'Ej.: 5493794000000',
                      icon: Icons.phone_outlined,
                      keyboardType: TextInputType.phone,
                      helper: 'Ingresá el número con código de país y área, sin + ni espacios.',
                    ),
                    const SizedBox(height: 12),
                    _textField(
                      controller: _petController,
                      label: 'Nombre de tu mascota',
                      hint: 'Nombre',
                      icon: Icons.pets_outlined,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _service,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Tipo de atención',
                        prefixIcon: Icon(Icons.medical_services_outlined),
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'Consulta general', child: Text('Consulta general')),
                        DropdownMenuItem(value: 'Vacunación', child: Text('Vacunación')),
                        DropdownMenuItem(value: 'Control', child: Text('Control')),
                        DropdownMenuItem(value: 'Urgencia', child: Text('Urgencia')),
                        DropdownMenuItem(value: 'Peluquería', child: Text('Peluquería')),
                        DropdownMenuItem(value: 'Otro servicio', child: Text('Otro servicio')),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _service = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: _chooseDate,
                      borderRadius: BorderRadius.circular(12),
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Fecha preferida (opcional)',
                          prefixIcon: Icon(Icons.calendar_month_outlined),
                          border: OutlineInputBorder(),
                        ),
                        child: Text(
                          _preferredDate == null
                              ? 'Elegir fecha'
                              : _formatDate(_preferredDate!),
                          style: TextStyle(
                            color: _preferredDate == null ? _vetMuted : _vetInk,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _notesController,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Comentarios (opcional)',
                        hintText: 'Contanos si hay algo importante que deba saber el profesional',
                        prefixIcon: Icon(Icons.notes_outlined),
                        border: OutlineInputBorder(),
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        onPressed: _openingWhatsApp ? null : _requestAppointment,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _vetForest,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: _openingWhatsApp
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.chat_rounded),
                        label: Text(
                          _openingWhatsApp
                              ? 'Abriendo WhatsApp...'
                              : 'Solicitar turno por WhatsApp',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _vetMint,
                borderRadius: BorderRadius.circular(15),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: _vetForest),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'El pedido se envía directamente al WhatsApp que ingreses. '
                      'El turno queda confirmado únicamente cuando el profesional responda.',
                      style: TextStyle(
                        color: _vetInk,
                        fontSize: 12,
                        height: 1.45,
                      ),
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

  Widget _infoCard({
    required IconData icon,
    required String title,
    required String description,
    required Widget action,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EAE3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: _vetEmerald),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: _vetInk,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            description,
            style: const TextStyle(color: _vetMuted, height: 1.4),
          ),
          const SizedBox(height: 12),
          action,
        ],
      ),
    );
  }

  Widget _textField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    String? helper,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        helperMaxLines: 2,
        prefixIcon: Icon(icon),
        border: const OutlineInputBorder(),
      ),
      validator: (value) => value == null || value.trim().isEmpty
          ? 'Completá este dato'
          : null,
    );
  }
}
