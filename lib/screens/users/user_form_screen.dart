import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../models/system_user.dart';
import '../../models/driver.dart';
import '../../models/cooperative.dart';
import '../../providers/data_provider.dart';

/// Formulario para crear o editar un usuario del sistema.
/// Permite seleccionar una persona registrada y una cooperativa,
/// asignar un rol y contraseña al usuario.
class UserFormScreen extends StatefulWidget {
  final SystemUser? user;

  const UserFormScreen({
    super.key,
    this.user,
  });

  @override
  State<UserFormScreen> createState() => _UserFormScreenState();
}

class _UserFormScreenState extends State<UserFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _usernameController;
  late TextEditingController _passwordController;
  String _selectedRol = 'Admin';
  bool _statusActivo = true;
  bool _isLoading = false;
  bool _obscurePassword = true;

  Driver? _selectedPersona;
  Cooperative? _selectedCooperativa;

  final List<String> _roles = ['Admin', 'Fiscal', 'Chofer'];

  bool get isEditing => widget.user != null;

  @override
  void initState() {
    super.initState();
    _usernameController =
        TextEditingController(text: widget.user?.username ?? '');
    _passwordController = TextEditingController();

    if (widget.user != null) {
      _selectedRol = widget.user!.rol;
      _statusActivo = widget.user!.status;

      // Pre-select persona and cooperativa based on existing user data
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final dataProvider = context.read<DataProvider>();
        if (widget.user!.cedula.isNotEmpty) {
          final match = dataProvider.drivers
              .where((d) => d.id == widget.user!.cedula)
              .toList();
          if (match.isNotEmpty) {
            setState(() => _selectedPersona = match.first);
          }
        }
        if (widget.user!.cooperativaId.isNotEmpty) {
          final match = dataProvider.cooperatives
              .where((c) => c.id == widget.user!.cooperativaId)
              .toList();
          if (match.isNotEmpty) {
            setState(() => _selectedCooperativa = match.first);
          }
        }
      });
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Guarda un usuario nuevo o actualiza uno existente tras validar el formulario.
  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final dataProvider = context.read<DataProvider>();

    try {
      final username = _usernameController.text.trim();
      final password = _passwordController.text.isNotEmpty
          ? _passwordController.text
          : '12345';

      if (isEditing) {
        final updatedUser = SystemUser(
          id: widget.user!.id,
          username: widget.user!.username,
          nombre: widget.user!.nombre,
          apellido: widget.user!.apellido,
          cedula: widget.user!.cedula,
          rol: _selectedRol,
          correo: widget.user!.correo,
          password: password,
          cooperativaId: widget.user!.cooperativaId,
          status: _statusActivo,
        );
        await dataProvider.updateSystemUser(updatedUser);
      } else {
        final newUser = SystemUser(
          id: '',
          username: username,
          nombre: _selectedPersona?.name ?? '',
          apellido: _selectedPersona?.lastName ?? '',
          cedula: _selectedPersona?.id ?? '',
          rol: _selectedRol,
          correo: _selectedPersona?.email ?? '',
          password: password,
          cooperativaId: _selectedCooperativa?.id ?? '',
          status: _statusActivo,
        );
        await dataProvider.addSystemUser(newUser);
      }

      if (!mounted) return;

      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isEditing
              ? 'Usuario actualizado exitosamente'
              : 'Usuario registrado exitosamente'),
          backgroundColor: Colors.green.shade600,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: $e'),
          backgroundColor: Colors.red.shade600,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Construye la interfaz del formulario de usuarios con campos claros y un botón de acción.
  /// Se organiza para capturar información básica del usuario y su rol dentro del sistema.
  @override
  Widget build(BuildContext context) {
    final dataProvider = context.watch<DataProvider>();
    final personas = dataProvider.drivers;
    final cooperativas = dataProvider.cooperatives;

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: Text(
          isEditing ? 'Editar Usuario' : 'Nuevo Usuario',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        elevation: 0,
        backgroundColor: const Color(0xFF1A1F2B),
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding:
              const EdgeInsets.symmetric(vertical: 24.0, horizontal: 16.0),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildSectionTitle(
                      'Información del Usuario', Icons.person_add_alt_1),
                  const SizedBox(height: 16),
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: Colors.grey.shade200),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        children: [
                          // --- Seleccionar Persona ---
                          if (!isEditing) ...[
                            DropdownButtonFormField<Driver>(
                              initialValue: _selectedPersona,
                              decoration: InputDecoration(
                                labelText: 'Seleccionar Persona',
                                prefixIcon: const Icon(Icons.person_search,
                                    size: 22, color: Color(0xFF1A1F2B)),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(
                                      color: Colors.grey.shade300),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(
                                      color: Colors.grey.shade300),
                                ),
                                filled: true,
                                fillColor: Colors.white,
                              ),
                              isExpanded: true,
                              items: personas.map((persona) {
                                return DropdownMenuItem<Driver>(
                                  value: persona,
                                  child: Text(
                                    '${persona.name} ${persona.lastName} - CI: ${persona.id}',
                                    style: GoogleFonts.poppins(fontSize: 14),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              }).toList(),
                              onChanged: (val) {
                                setState(() => _selectedPersona = val);
                              },
                              validator: (v) =>
                                  v == null ? 'Seleccione una persona' : null,
                            ),
                            const SizedBox(height: 16),
                          ] else ...[
                            // Show read-only info for editing
                            _buildTextField(
                              controller: TextEditingController(
                                  text:
                                      '${widget.user!.nombre} ${widget.user!.apellido} - CI: ${widget.user!.cedula}'),
                              label: 'Persona asignada',
                              icon: Icons.person,
                              enabled: false,
                            ),
                            const SizedBox(height: 16),
                          ],

                          // --- Seleccionar Cooperativa ---
                          if (!isEditing) ...[
                            DropdownButtonFormField<Cooperative>(
                              initialValue: _selectedCooperativa,
                              decoration: InputDecoration(
                                labelText: 'Seleccionar Cooperativa',
                                prefixIcon: const Icon(Icons.business,
                                    size: 22, color: Color(0xFF1A1F2B)),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(
                                      color: Colors.grey.shade300),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(
                                      color: Colors.grey.shade300),
                                ),
                                filled: true,
                                fillColor: Colors.white,
                              ),
                              isExpanded: true,
                              items: cooperativas.map((coop) {
                                return DropdownMenuItem<Cooperative>(
                                  value: coop,
                                  child: Text(
                                    '${coop.name} (${coop.id})',
                                    style: GoogleFonts.poppins(fontSize: 14),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              }).toList(),
                              onChanged: (val) {
                                setState(() => _selectedCooperativa = val);
                              },
                              validator: (v) => v == null
                                  ? 'Seleccione una cooperativa'
                                  : null,
                            ),
                            const SizedBox(height: 16),
                          ] else ...[
                            _buildTextField(
                              controller: TextEditingController(
                                  text: widget.user!.cooperativaId),
                              label: 'Cooperativa asignada',
                              icon: Icons.business,
                              enabled: false,
                            ),
                            const SizedBox(height: 16),
                          ],

                          // --- Username ---
                          _buildTextField(
                            controller: _usernameController,
                            label: 'Nombre de Usuario (username)',
                            icon: Icons.account_circle,
                            enabled: !isEditing,
                            validator: (v) =>
                                v?.isEmpty ?? true ? 'Campo requerido' : null,
                          ),
                          const SizedBox(height: 16),

                          // --- Rol ---
                          DropdownButtonFormField<String>(
                            initialValue: _selectedRol,
                            decoration: InputDecoration(
                              labelText: 'Rol',
                              prefixIcon: const Icon(Icons.security,
                                  size: 22, color: Color(0xFF1A1F2B)),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide:
                                    BorderSide(color: Colors.grey.shade300),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide:
                                    BorderSide(color: Colors.grey.shade300),
                              ),
                              filled: true,
                              fillColor: Colors.white,
                            ),
                            items: _roles.map((rol) {
                              return DropdownMenuItem(
                                value: rol,
                                child:
                                    Text(rol, style: GoogleFonts.poppins()),
                              );
                            }).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
                                  _selectedRol = val;
                                });
                              }
                            },
                          ),
                          const SizedBox(height: 16),

                          // --- Status ---
                          SwitchListTile(
                            title: Text(
                              'Estado del usuario',
                              style: GoogleFonts.poppins(fontSize: 14),
                            ),
                            subtitle: Text(
                              _statusActivo ? 'Activo' : 'Inactivo',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: _statusActivo
                                    ? Colors.green.shade700
                                    : Colors.red.shade700,
                              ),
                            ),
                            value: _statusActivo,
                            activeTrackColor: const Color(0xFF1A1F2B),
                            onChanged: (val) {
                              setState(() => _statusActivo = val);
                            },
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side:
                                  BorderSide(color: Colors.grey.shade300),
                            ),
                            tileColor: Colors.white,
                          ),
                          const SizedBox(height: 16),

                          // --- Contraseña ---
                          TextFormField(
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            decoration: InputDecoration(
                              labelText: isEditing
                                  ? 'Nueva contraseña (dejar vacío para no cambiar)'
                                  : 'Contraseña (por defecto 12345)',
                              prefixIcon: const Icon(Icons.lock_outline,
                                  size: 22, color: Color(0xFF1A1F2B)),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_off
                                      : Icons.visibility,
                                  color: Colors.grey.shade600,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _obscurePassword = !_obscurePassword;
                                  });
                                },
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide:
                                    BorderSide(color: Colors.grey.shade300),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide:
                                    BorderSide(color: Colors.grey.shade300),
                              ),
                              filled: true,
                              fillColor: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),
                  ElevatedButton(
                    onPressed: _isLoading ? null : _handleSave,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1A1F2B),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 2,
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : Text(
                            isEditing
                                ? 'Guardar Cambios'
                                : 'Registrar Usuario',
                            style: GoogleFonts.poppins(
                                fontSize: 16, fontWeight: FontWeight.w600),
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

  Widget _buildSectionTitle(String title, IconData icon) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, color: const Color(0xFF1A1F2B), size: 24),
        const SizedBox(width: 8),
        Text(
          title,
          style: GoogleFonts.poppins(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: Colors.grey.shade800,
          ),
        ),
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    List<TextInputFormatter>? formatters,
    bool enabled = true,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: keyboardType,
      inputFormatters: formatters,
      enabled: enabled,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 22, color: const Color(0xFF1A1F2B)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: const Color(0xFF1A1F2B), width: 2),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade200),
        ),
        filled: true,
        fillColor: enabled ? Colors.white : Colors.grey.shade100,
      ),
    );
  }
}
