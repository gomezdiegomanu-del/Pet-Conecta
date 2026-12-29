import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

PopupMenuButton<String> contentModerationMenu({
  required BuildContext context,
  required SupabaseClient client,
  required String contentType,
  required String contentId,
  required String contentLabel,
  required VoidCallback onBlocked,
}) {
  return PopupMenuButton<String>(
    tooltip: 'Opciones de seguridad',
    icon: const Icon(Icons.more_vert),
    onSelected: (action) async {
      if (action == 'report') {
        await reportContent(
          context: context,
          client: client,
          contentType: contentType,
          contentId: contentId,
          contentLabel: contentLabel,
        );
      } else if (action == 'block') {
        await blockContentOwner(
          context: context,
          client: client,
          contentType: contentType,
          contentId: contentId,
          contentLabel: contentLabel,
          onBlocked: onBlocked,
        );
      }
    },
    itemBuilder: (_) => const [
      PopupMenuItem(
        value: 'report',
        child: ListTile(
          dense: true,
          leading: Icon(Icons.flag_outlined),
          title: Text('Denunciar contenido'),
        ),
      ),
      PopupMenuItem(
        value: 'block',
        child: ListTile(
          dense: true,
          leading: Icon(Icons.block_outlined),
          title: Text('Bloquear usuario'),
        ),
      ),
    ],
  );
}

Future<void> reportContent({
  required BuildContext context,
  required SupabaseClient client,
  required String contentType,
  required String contentId,
  required String contentLabel,
}) async {
  if (client.auth.currentUser == null) {
    _showMessage(context, 'Iniciá sesión para denunciar contenido.');
    return;
  }
  final controller = TextEditingController();
  try {
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Denunciar contenido'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Contanos qué problema encontraste en $contentLabel.'),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              minLines: 2,
              maxLines: 4,
              maxLength: 300,
              decoration: const InputDecoration(
                hintText: 'Motivo de la denuncia',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Enviar denuncia'),
          ),
        ],
      ),
    );
    if (reason == null) return;
    if (reason.trim().length < 3) {
      _showMessage(context, 'Describí brevemente el motivo de la denuncia.');
      return;
    }
    await client.from('content_reports').insert({
      'reporter_id': client.auth.currentUser!.id,
      'content_type': contentType,
      'content_id': contentId,
      'reason': reason.trim(),
      'status': 'pending',
    });
    if (context.mounted) {
      _showMessage(context, 'Denuncia enviada. El equipo de PET CONECTA la revisará.');
    }
  } catch (error) {
    if (context.mounted) {
      _showMessage(context, 'No se pudo enviar la denuncia: $error');
    }
  } finally {
    controller.dispose();
  }
}

Future<void> blockContentOwner({
  required BuildContext context,
  required SupabaseClient client,
  required String contentType,
  required String contentId,
  required String contentLabel,
  required VoidCallback onBlocked,
}) async {
  if (client.auth.currentUser == null) {
    _showMessage(context, 'Iniciá sesión para bloquear usuarios.');
    return;
  }
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Bloquear usuario'),
      content: Text(
        '¿Querés bloquear a quien publicó $contentLabel? '
        'Sus publicaciones dejarán de aparecer en esta sección.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Bloquear'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  try {
    await client.rpc('block_content_owner', params: {
      'p_type': contentType,
      'p_id': contentId,
    });
    if (!context.mounted) return;
    _showMessage(context, 'Usuario bloqueado. Sus publicaciones se ocultarán.');
    onBlocked();
  } catch (error) {
    if (context.mounted) {
      _showMessage(context, 'No se pudo bloquear al usuario: $error');
    }
  }
}

void _showMessage(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message)),
  );
}
