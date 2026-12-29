import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../models/cooperative.dart';
import '../../models/driver.dart';
import '../../models/system_user.dart';
import '../../providers/data_provider.dart';
import '../../providers/users_provider.dart';

/// Formulario para crear o editar un usuario del sistema.
///
/// Al crear, registra (o actualiza) la persona asociada a la cédula y luego
/// crea la cuenta del usuario. Al editar, permite modificar rol, estado y
/// contraseña; los datos personales se muestran en modo lectura.
class UserFormScreen extends StatefulWidget {
  final SystemUser? user;
  final Cooperative? cooperative;

  const UserFormScreen({
    super.key,
    this.user,
    this.cooperative,
  });

  @override
  State<UserFormScreen> createState() => _UserFormScreenState();
}

class _UserFormScreenState extends State<UserFormScreen> {
  static const Color _dark = Color(0xFF1A1F2B);

  final _formKey = GlobalKey<FormState>();

  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _nombreController = TextEditingController();
  final TextEditingController _apellidoController = TextEditingController();
  final TextEditingController _cedulaController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _telefonoController = TextEditingController();
  final TextEditingController _edadController = TextEditingController();

  final List<String> _roles = ['Admin', 'Fiscal', 'Conductor'];
  String _selectedRol = 'Admin';
  bool _statusActivo = true;
  bool _isLoading = false;
  bool _obscurePassword = true;
  Cooperative? _selectedCooperativa;
  String _lastAutofilledCedula = '';

  bool get isEditing => widget.user != null;

  @override
  void initState() {
    super.initState();

    _usernameController.text = widget.user?.username ?? '';
    _nombreController.text = widget.user?.nombre ?? '';
    _apellidoController.text = widget.user?.apellido ?? '';
    _cedulaController.text = widget.user?.cedula ?? '';
    _emailController.text = widget.user?.correo ?? '';

    if (widget.user != null) {
      final userRol = widget.user!.rol.trim();
      if (userRol.isEmpty) {
        _selectedRol = _roles.first;
      } else {
        final matched = _roles
            .where((r) => r.toLowerCase() == userRol.toLowerCase())
            .toList();
        if (matched.isNotEmpty) {
          _selectedRol = matched.first;
        } else {
          _roles.add(userRol);
          _selectedRol = userRol;
        }
      }
      _statusActivo = widget.user!.status;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final dp = context.read<DataProvider>();
        if (widget.user!.cooperativaId.isNotEmpty) {
          for (final coop in dp.cooperatives) {
            if (coop.id == widget.user!.cooperativaId ||
                coop.name == widget.user!.cooperativaId) {
              setState(() => _selectedCooperativa = coop);
              break;
            }
          }
        }

        if (widget.user!.cedula.isNotEmpty) {
          for (final driver in dp.drivers) {
            if (driver.id == widget.user!.cedula) {
              _telefonoController.text = driver.phone;
              _edadController.text =
                  driver.age > 0 ? driver.age.toString() : '';
              break;
            }
          }
        }
      });
    } else if (widget.cooperative != null) {
      _selectedCooperativa = widget.cooperative;
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _nombreController.dispose();
    _apellidoController.dispose();
    _cedulaController.dispose();
    _emailController.dispose();
    _telefonoController.dispose();
    _edadController.dispose();
    super.dispose();
  }

  Driver? _findDriverByCedula(List<Driver> drivers, String cedula) {
    if (cedula.isEmpty) return null;
    for (final driver in drivers) {
      if (driver.id == cedula) return driver;
    }
    return null;
  }

  void _onCedulaChanged(String value, List<Driver> drivers) {
    final cedula = value.trim();
    if (isEditing || cedula == _lastAutofilledCedula) return;

    if (cedula.isEmpty) {
      setState(() => _lastAutofilledCedula = '');
      return;
    }

    final match = _findDriverByCedula(drivers, cedula);
    if (match != null) {
      _lastAutofilledCedula = cedula;
      setState(() {
        _nombreController.text = match.name;
        _apellidoController.text = match.lastName;
        _emailController.text = match.email;
        _telefonoController.text = match.phone;
        _edadController.text = match.age > 0 ? match.age.toString() : '';
      });
    } else {
      setState(() {});
    }
  }

  String _friendlyError(Object error) {
    return error
        .toString()
        .replaceFirst('Exception: ', '')
        .replaceFirst('Exception', '')
        .trim();
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _isLoading = true);

    final dp = context.read<DataProvider>();
    final up = context.read<UsersProvider>();

    try {
      if (isEditing) {
        final updatedUser = widget.user!.copyWith(
          nombre: _nombreController.text.trim(),
          apellido: _apellidoController.text.trim(),
          correo: _emailController.text.trim(),
          rol: _selectedRol,
          status: _statusActivo,
          // Vacío = no cambiar la contraseña actual.
          password: _passwordController.text,
        );
        await up.updateUser(updatedUser);

        if (!mounted) return;
        navigator.pop();
        messenger.showSnackBar(
          SnackBar(
            content: const Text('Usuario actualizado exitosamente'),
            backgroundColor: Colors.green.shade600,
          ),
        );
      } else {
        final username = _usernameController.text.trim();
        final password = _passwordController.text.isNotEmpty
            ? _passwordController.text
            : '12345';
        final cedula = _cedulaController.text.trim();
        final nombre = _nombreController.text.trim();
        final apellido = _apellidoController.text.trim();
        final email = _emailController.text.trim();
        final telefono = _telefonoController.text.trim();
        final edad = int.tryParse(_edadController.text.trim()) ?? 0;
        final coopId = _selectedCooperativa?.id ?? '';

        final existingDriver = _findDriverByCedula(dp.drivers, cedula);

        final persona = Driver(
          id: cedula,
          name: nombre,
          lastName: apellido,
          email: email,
          phone: telefono,
          age: edad,
          cooperativeId: coopId,
          createdAt: DateTime.now(),
        );

        final newUser = SystemUser(
          id: '',
          username: username,
          nombre: nombre,
          apellido: apellido,
          cedula: cedula,
          rol: _selectedRol,
          correo: email,
          password: password,
          cooperativaId: coopId,
          status: _statusActivo,
        );

        await up.createUserWithPerson(
          user: newUser,
          persona: persona,
          personAlreadyExists: existingDriver != null,
          cooperatives: dp.cooperatives,
          drivers: dp.drivers,
        );

        // Sincronizar personas y el mapeo persona -> cooperativa local.
        await dp.refreshDrivers();
        await dp.setDriverCooperative(cedula, coopId);

        if (!mounted) return;
        navigator.pop();
        messenger.showSnackBar(
          SnackBar(
            content: const Text('Usuario registrado exitosamente'),
            backgroundColor: Colors.green.shade600,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'No se pudo ${isEditing ? 'actualizar' : 'registrar'} el usuario: ${_friendlyError(e)}',
          ),
          backgroundColor: Colors.red.shade600,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dp = context.watch<DataProvider>();
    final cooperativas = dp.cooperatives;

    Cooperative? selectedCoop;
    if (_selectedCooperativa != null) {
      for (final coop in cooperativas) {
        if (coop.id == _selectedCooperativa!.id) {
          selectedCoop = coop;
          break;
        }
      }
    }

    final existingDriver = !isEditing
        ? _findDriverByCedula(dp.drivers, _cedulaController.text.trim())
        : null;

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isEditing ? 'Editar Usuario' : 'Nuevo Usuario',
              style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w600, fontSize: 18),
            ),
            Text(
              isEditing
                  ? 'Actualiza rol, estado o contraseña de la cuenta'
                  : 'Registra la persona y su cuenta de acceso al sistema',
              style: GoogleFonts.poppins(
                fontSize: 11,
                color: Colors.white70,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        elevation: 0,
        backgroundColor: _dark,
        foregroundColor: Colors.white,
        toolbarHeight: 68,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 24.0, horizontal: 16.0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!isEditing) ...[
                    _buildSectionTitle(
                        'Datos de la persona', Icons.person_outline_rounded),
                    const SizedBox(height: 12),
                    if (existingDriver != null) ...[
                      _buildInfoBanner(
                        'La cédula ${existingDriver.id} ya está registrada como persona. '
                        'Se reutilizarán sus datos y se actualizarán al guardar.',
                      ),
                      const SizedBox(height: 12),
                    ],
                    _buildCard(
                      child: Column(
                        children: [
                          _responsivePair(
                            context,
                            _buildTextField(
                              controller: _nombreController,
                              label: 'Nombre',
                              icon: Icons.person_rounded,
                              enabled: !isEditing,
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Campo requerido'
                                  : null,
                            ),
                            _buildTextField(
                              controller: _apellidoController,
                              label: 'Apellido',
                              icon: Icons.person_outline_rounded,
                              enabled: !isEditing,
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Campo requerido'
                                  : null,
                            ),
                          ),
                          const SizedBox(height: 16),
                          _responsivePair(
                            context,
                            _buildTextField(
                              controller: _cedulaController,
                              label: 'Cédula de identidad',
                              icon: Icons.badge_outlined,
                              enabled: !isEditing,
                              keyboardType: TextInputType.number,
                              formatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(8),
                              ],
                              onChanged: (value) =>
                                  _onCedulaChanged(value, dp.drivers),
                              validator: (v) {
                                final value = (v ?? '').trim();
                                if (value.isEmpty) {
                                  return 'Campo requerido';
                                }
                                if (value.length < 7 || value.length > 8) {
                                  return 'La cédula debe tener 7 u 8 dígitos';
                                }
                                return null;
                              },
                            ),
                            _buildTextField(
                              controller: _emailController,
                              label: 'Correo electrónico',
                              icon: Icons.email_outlined,
                              enabled: !isEditing,
                              keyboardType: TextInputType.emailAddress,
                              validator: (v) {
                                final value = (v ?? '').trim();
                                if (value.isEmpty) return null;
                                final emailRegex =
                                    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
                                if (!emailRegex.hasMatch(value)) {
                                  return 'Correo inválido';
                                }
                                return null;
                              },
                            ),
                          ),
                          const SizedBox(height: 16),
                          _responsivePair(
                            context,
                            _buildTextField(
                              controller: _telefonoController,
                              label: 'Teléfono',
                              icon: Icons.phone_outlined,
                              enabled: !isEditing,
                              keyboardType: TextInputType.phone,
                              formatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(11),
                              ],
                              validator: (v) {
                                final value = (v ?? '').trim();
                                if (value.isEmpty) return null;
                                if (value.length != 11) {
                                  return 'Debe tener 11 dígitos';
                                }
                                return null;
                              },
                            ),
                            _buildTextField(
                              controller: _edadController,
                              label: 'Edad',
                              icon: Icons.cake_outlined,
                              enabled: !isEditing,
                              keyboardType: TextInputType.number,
                              formatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(3),
                              ],
                              validator: (v) {
                                final value = (v ?? '').trim();
                                if (value.isEmpty) return null;
                                final age = int.tryParse(value);
                                if (age == null || age <= 0 || age > 120) {
                                  return 'Edad inválida';
                                }
                                return null;
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                  _buildSectionTitle(
                      'Información del usuario', Icons.badge_rounded),
                  const SizedBox(height: 12),
                  _buildCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!isEditing) ...[
                          DropdownButtonFormField<Cooperative>(
                            key: ValueKey(
                                'coop_${selectedCoop?.id ?? 'none'}'),
                            initialValue: selectedCoop,
                            isExpanded: true,
                            decoration: _inputDecoration(
                              label: 'Cooperativa',
                              icon: Icons.business_rounded,
                            ),
                            items: cooperativas.map((coop) {
                              return DropdownMenuItem<Cooperative>(
                                value: coop,
                                child: Text(
                                  '${coop.name} (${coop.id})',
                                  style: GoogleFonts.poppins(fontSize: 13.5),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }).toList(),
                            onChanged: (val) {
                              setState(() => _selectedCooperativa = val);
                            },
                            validator: (v) =>
                                v == null ? 'Seleccione una cooperativa' : null,
                          ),
                          const SizedBox(height: 16),
                        ] else ...[
                          _buildReadOnlyTile(
                            icon: Icons.business_rounded,
                            label: 'Cooperativa asignada',
                            value: selectedCoop != null
                                ? '${selectedCoop.name} (${selectedCoop.id})'
                                : (widget.user!.cooperativaId.isNotEmpty
                                    ? widget.user!.cooperativaId
                                    : 'No especificada'),
                          ),
                          const SizedBox(height: 16),
                          _responsivePair(
                            context,
                            _buildTextField(
                              controller: _nombreController,
                              label: 'Nombre',
                              icon: Icons.person_rounded,
                              enabled: false,
                            ),
                            _buildTextField(
                              controller: _apellidoController,
                              label: 'Apellido',
                              icon: Icons.person_outline_rounded,
                              enabled: false,
                            ),
                          ),
                          const SizedBox(height: 16),
                          _responsivePair(
                            context,
                            _buildTextField(
                              controller: _cedulaController,
                              label: 'Cédula de identidad',
                              icon: Icons.badge_outlined,
                              enabled: false,
                            ),
                            _buildTextField(
                              controller: _emailController,
                              label: 'Correo electrónico',
                              icon: Icons.email_outlined,
                              enabled: false,
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        _buildTextField(
                          controller: _usernameController,
                          label: 'Nombre de usuario (username)',
                          icon: Icons.account_circle_rounded,
                          enabled: !isEditing,
                          validator: (v) {
                            final value = (v ?? '').trim();
                            if (value.isEmpty) return 'Campo requerido';
                            if (value.length < 5) {
                              return 'Debe tener al menos 5 caracteres';
                            }
                            if (value.contains(RegExp(r'\s'))) {
                              return 'No puede contener espacios';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        DropdownButtonFormField<String>(
                          key: ValueKey('rol_$_selectedRol'),
                          initialValue: _selectedRol,
                          decoration: _inputDecoration(
                            label: 'Rol',
                            icon: Icons.security_rounded,
                          ),
                          items: _roles.map((rol) {
                            return DropdownMenuItem(
                              value: rol,
                              child: Text(rol,
                                  style: GoogleFonts.poppins(fontSize: 13.5)),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => _selectedRol = val);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  _buildSectionTitle(
                      'Seguridad y estado', Icons.lock_outline_rounded),
                  const SizedBox(height: 12),
                  _buildCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          validator: (v) {
                            final value = (v ?? '').trim();
                            if (value.isEmpty) return null;
                            if (value.length < 5) {
                              return 'Mínimo 5 caracteres';
                            }
                            return null;
                          },
                          decoration: _inputDecoration(
                            label: isEditing
                                ? 'Nueva contraseña (opcional)'
                                : 'Contraseña (opcional)',
                            icon: Icons.lock_outline_rounded,
                            helperText: isEditing
                                ? 'Dejar vacío para mantener la contraseña actual.'
                                : 'Si se deja vacío se usará la contraseña por defecto: 12345.',
                            suffixIcon: IconButton(
                              tooltip: _obscurePassword
                                  ? 'Mostrar contraseña'
                                  : 'Ocultar contraseña',
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_off_rounded
                                    : Icons.visibility_rounded,
                                color: Colors.grey.shade600,
                              ),
                              onPressed: () {
                                setState(() {
                                  _obscurePassword = !_obscurePassword;
                                });
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade300),
                            color: Colors.white,
                          ),
                          child: SwitchListTile(
                            title: Text(
                              'Estado del usuario',
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: _dark,
                              ),
                            ),
                            subtitle: Text(
                              _statusActivo
                                  ? 'Activo: puede iniciar sesión'
                                  : 'Inactivo: acceso bloqueado',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: _statusActivo
                                    ? Colors.green.shade700
                                    : Colors.red.shade700,
                              ),
                            ),
                            value: _statusActivo,
                            activeTrackColor: Colors.teal.shade600,
                            onChanged: (val) {
                              setState(() => _statusActivo = val);
                            },
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _isLoading
                              ? null
                              : () => Navigator.of(context).pop(),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _dark,
                            side: BorderSide(color: Colors.grey.shade400),
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(
                            'Cancelar',
                            style: GoogleFonts.poppins(
                                fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          onPressed: _isLoading ? null : _handleSave,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.teal.shade700,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: 0,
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
                                      ? 'Guardar cambios'
                                      : 'Registrar usuario',
                                  style: GoogleFonts.poppins(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600),
                                ),
                        ),
                      ),
                    ],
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
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: Colors.teal.shade50,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, color: Colors.teal.shade700, size: 18),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: _dark,
          ),
        ),
      ],
    );
  }

  Widget _buildCard({required Widget child}) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: child,
      ),
    );
  }

  Widget _buildInfoBanner(String message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.amber.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded,
              size: 18, color: Colors.amber.shade800),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: Colors.amber.shade900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReadOnlyTile({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Colors.grey.shade600),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: Colors.grey.shade600,
                  ),
                ),
                Text(
                  value,
                  style: GoogleFonts.poppins(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: _dark,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _responsivePair(BuildContext context, Widget first, Widget second) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 520) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: first),
              const SizedBox(width: 14),
              Expanded(child: second),
            ],
          );
        }
        return Column(
          children: [
            first,
            const SizedBox(height: 16),
            second,
          ],
        );
      },
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required IconData icon,
    String? helperText,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      helperText: helperText,
      helperMaxLines: 2,
      prefixIcon: Icon(icon, size: 20, color: _dark),
      suffixIcon: suffixIcon,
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
        borderSide: const BorderSide(color: Colors.teal, width: 1.8),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade200),
      ),
      filled: true,
      fillColor: Colors.white,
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
    ValueChanged<String>? onChanged,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: keyboardType,
      inputFormatters: formatters,
      enabled: enabled,
      onChanged: onChanged,
      decoration: _inputDecoration(label: label, icon: icon).copyWith(
        fillColor: enabled ? Colors.white : Colors.grey.shade100,
      ),
    );
  }
}
