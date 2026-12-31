import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/system_user.dart';
import '../../../utils/responsive.dart';

/// Diálogo de confirmación para eliminar un usuario del sistema.
/// Devuelve `true` cuando el usuario confirma la eliminación.
class DeleteUserDialog extends StatelessWidget {
  final SystemUser user;

  const DeleteUserDialog({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    final displayName = user.displayName;

    return AlertDialog(
      insetPadding: responsiveDialogInset(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.delete_outline_rounded,
                color: Colors.red.shade700, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Eliminar usuario',
              style:
                  GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 18),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '¿Está seguro de eliminar a "${displayName.isNotEmpty ? displayName : user.username}" (@${user.username})?',
            style: GoogleFonts.poppins(fontSize: 14),
          ),
          const SizedBox(height: 8),
          Text(
            'Esta acción no se puede deshacer. La cuenta dejará de tener acceso al sistema.',
            style: GoogleFonts.poppins(
              fontSize: 12.5,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
      actionsPadding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            'Cancelar',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          ),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red.shade600,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Text(
            'Eliminar',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
