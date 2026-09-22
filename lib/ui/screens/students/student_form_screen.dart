import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../const/colors.dart';
import '../../../services/api.dart';
import '../../../services/api_service.dart';
import '../../widgets/common.dart';

/// Create or edit a student account.
///
/// Only the full name is required. Every academic field is optional so a
/// teacher can enrol a class quickly and fill in the details later.
class StudentFormScreen extends StatefulWidget {
  const StudentFormScreen({super.key, required this.api, this.existing});

  /// Null when creating. Otherwise the record from `/users/<id>`.
  final Map<String, dynamic>? existing;
  final Api api;

  bool get isEditing => existing != null;

  @override
  State<StudentFormScreen> createState() => _StudentFormScreenState();
}

class _StudentFormScreenState extends State<StudentFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final Map<String, TextEditingController> _controllers = {
    for (final field in _fields) field.key: TextEditingController(),
  };

  DateTime? _dateOfBirth;
  String? _gender;
  bool _isActive = true;
  bool _isSaving = false;
  String? _error;

  static const List<_Field> _fields = [
    _Field('name', 'Full name', Icons.person_outline, required: true),
    _Field('username', 'Username', Icons.alternate_email,
        helper: 'Left blank: generated from the student ID or name'),
    _Field('studentId', 'University / student ID', Icons.badge_outlined),
    _Field('email', 'Email', Icons.mail_outline, keyboard: TextInputType.emailAddress),
    _Field('phone', 'Phone', Icons.phone_outlined, keyboard: TextInputType.phone),
    _Field('department', 'Department', Icons.school_outlined),
    _Field('stage', 'Stage / year', Icons.stairs_outlined),
    _Field('section', 'Section / group', Icons.group_outlined),
    _Field('notes', 'Notes', Icons.sticky_note_2_outlined, maxLines: 3),
  ];

  static const List<String> _genders = ['Male', 'Female', 'Prefer not to say'];

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      final profile = Map<String, dynamic>.from(existing['profile'] as Map? ?? {});
      _controllers['name']!.text = existing['name']?.toString() ?? '';
      _controllers['username']!.text = existing['username']?.toString() ?? '';
      _controllers['studentId']!.text = profile['studentId']?.toString() ?? '';
      _controllers['email']!.text = profile['email']?.toString() ?? '';
      _controllers['phone']!.text = profile['phone']?.toString() ?? '';
      _controllers['department']!.text = profile['department']?.toString() ?? '';
      _controllers['stage']!.text = profile['stage']?.toString() ?? '';
      _controllers['section']!.text = profile['section']?.toString() ?? '';
      _controllers['notes']!.text = profile['notes']?.toString() ?? '';
      _gender = profile['gender']?.toString();
      _isActive = existing['isActive'] != false;
      final dob = profile['dateOfBirth']?.toString();
      if (dob != null && dob.isNotEmpty) _dateOfBirth = DateTime.tryParse(dob);
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _value(String key) {
    final text = _controllers[key]!.text.trim();
    return text.isEmpty ? null : text;
  }

  Map<String, dynamic> _payload() => {
        'name': _value('name'),
        // Sending null for a blank username lets the server generate one.
        if (_value('username') != null || widget.isEditing)
          'username': _value('username') ?? _controllers['username']!.text.trim(),
        'studentId': _value('studentId'),
        'email': _value('email'),
        'phone': _value('phone'),
        'department': _value('department'),
        'stage': _value('stage'),
        'section': _value('section'),
        'notes': _value('notes'),
        'gender': _gender,
        'dateOfBirth': _dateOfBirth?.toIso8601String().split('T').first,
        'isActive': _isActive,
      };

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final payload = _payload();
      if (widget.isEditing) {
        // Never send an empty username on an edit: it would be rejected.
        if ((payload['username'] as String?)?.isEmpty ?? true) {
          payload.remove('username');
        }
        await widget.api.updateStudent(widget.existing!['id'] as int, payload);
        if (!mounted) return;
        Navigator.pop(context, true);
        showSnack(context, 'Account updated');
      } else {
        payload.remove('username');
        if (_value('username') != null) payload['username'] = _value('username');

        final created = await widget.api.createStudent(payload);
        if (!mounted) return;
        await _showCredentials(created);
        if (!mounted) return;
        Navigator.pop(context, true);
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  /// The temporary password is shown once, with a copy button, because the
  /// server only ever stores its hash.
  Future<void> _showCredentials(Map<String, dynamic> account) {
    final username = account['username']?.toString() ?? '';
    final password = account['temporaryPassword']?.toString() ?? '';

    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: primaryColor),
            SizedBox(width: Insets.sm),
            Text('Account created', style: TextStyle(color: whiteColor, fontSize: 18)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Give these details to ${account['name']}. '
              'The password is shown only once and must be changed at first login.',
              style: const TextStyle(color: whiteColor2, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: Insets.md),
            _CredentialRow(label: 'Username', value: username),
            const SizedBox(height: Insets.sm),
            _CredentialRow(label: 'Temporary password', value: password),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(
                ClipboardData(text: 'Username: $username\nPassword: $password'),
              );
              showSnack(dialogContext, 'Copied to clipboard');
            },
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copy both'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Future<void> _pickDateOfBirth() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(now.year - 20),
      firstDate: DateTime(now.year - 70),
      lastDate: now,
      helpText: 'Date of birth',
    );
    if (picked != null) setState(() => _dateOfBirth = picked);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit student' : 'New student'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Insets.md),
          child: MaxWidth(
            maxWidth: 560,
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _RequiredHint(),
                  const SizedBox(height: Insets.md),

                  const SectionHeader('Account'),
                  AppCard(
                    child: Column(
                      children: [
                        _buildField(_fields[0]),
                        const SizedBox(height: Insets.md),
                        _buildField(_fields[1]),
                        const SizedBox(height: Insets.sm),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _isActive,
                          activeThumbColor: primaryColor,
                          title: const Text(
                            'Account active',
                            style: TextStyle(color: whiteColor, fontSize: 14),
                          ),
                          subtitle: Text(
                            _isActive
                                ? 'The student can sign in'
                                : 'Sign-in is blocked for this student',
                            style: const TextStyle(color: whiteColor2, fontSize: 12),
                          ),
                          onChanged: (value) => setState(() => _isActive = value),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: Insets.lg),
                  const SectionHeader(
                    'Academic details',
                    subtitle: 'All optional — fill in what you have',
                  ),
                  AppCard(
                    child: Column(
                      children: [
                        for (final field in _fields.sublist(2, 8)) ...[
                          _buildField(field),
                          const SizedBox(height: Insets.md),
                        ],
                        _buildDateField(),
                        const SizedBox(height: Insets.md),
                        _buildGenderField(),
                      ],
                    ),
                  ),

                  const SizedBox(height: Insets.lg),
                  const SectionHeader('Notes'),
                  AppCard(child: _buildField(_fields[8])),

                  if (_error != null) ...[
                    const SizedBox(height: Insets.md),
                    Container(
                      padding: const EdgeInsets.all(Insets.md),
                      decoration: BoxDecoration(
                        color: redColor.withValues(alpha: 0.12),
                        borderRadius: Corners.smRadius,
                        border: Border.all(color: redColor.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.error_outline, color: redColor, size: 18),
                          const SizedBox(width: Insets.sm),
                          Expanded(
                            child: Text(
                              _error!,
                              style: const TextStyle(color: whiteColor, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: Insets.lg),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: accentColor),
                    onPressed: _isSaving ? null : _save,
                    icon: _isSaving
                        ? const SizedBox(
                            height: 16,
                            width: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: backgroundColor,
                            ),
                          )
                        : const Icon(Icons.save_outlined, size: 18),
                    label: Text(
                      widget.isEditing ? 'Save changes' : 'Create account',
                    ),
                  ),
                  const SizedBox(height: Insets.lg),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildField(_Field field) {
    return TextFormField(
      controller: _controllers[field.key],
      keyboardType: field.keyboard,
      maxLines: field.maxLines,
      textCapitalization: field.key == 'name'
          ? TextCapitalization.words
          : TextCapitalization.none,
      decoration: InputDecoration(
        labelText: field.required ? '${field.label} *' : field.label,
        helperText: field.helper,
        helperMaxLines: 2,
        prefixIcon: field.maxLines == 1 ? Icon(field.icon) : null,
      ),
      validator: field.required
          ? (value) => (value == null || value.trim().isEmpty)
              ? '${field.label} is required'
              : null
          : null,
    );
  }

  Widget _buildDateField() {
    return InkWell(
      onTap: _pickDateOfBirth,
      borderRadius: Corners.smRadius,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: 'Date of birth',
          prefixIcon: const Icon(Icons.cake_outlined),
          suffixIcon: _dateOfBirth == null
              ? null
              : IconButton(
                  icon: const Icon(Icons.clear, size: 18),
                  onPressed: () => setState(() => _dateOfBirth = null),
                ),
        ),
        child: Text(
          _dateOfBirth == null
              ? 'Not set'
              : _dateOfBirth!.toIso8601String().split('T').first,
          style: TextStyle(
            color: _dateOfBirth == null ? whiteColor2 : whiteColor,
            fontSize: 15,
          ),
        ),
      ),
    );
  }

  Widget _buildGenderField() {
    return DropdownButtonFormField<String?>(
      initialValue: _gender,
      isExpanded: true,
      dropdownColor: surfaceHighColor,
      decoration: const InputDecoration(
        labelText: 'Gender',
        prefixIcon: Icon(Icons.wc_outlined),
      ),
      items: [
        const DropdownMenuItem<String?>(
          value: null,
          child: Text('Not set', style: TextStyle(color: whiteColor2)),
        ),
        for (final gender in _genders)
          DropdownMenuItem<String?>(
            value: gender,
            child: Text(gender, style: const TextStyle(color: whiteColor)),
          ),
      ],
      onChanged: (value) => setState(() => _gender = value),
    );
  }
}

class _Field {
  const _Field(
    this.key,
    this.label,
    this.icon, {
    this.required = false,
    this.helper,
    this.keyboard = TextInputType.text,
    this.maxLines = 1,
  });

  final String key;
  final String label;
  final IconData icon;
  final bool required;
  final String? helper;
  final TextInputType keyboard;
  final int maxLines;
}

class _RequiredHint extends StatelessWidget {
  const _RequiredHint();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Insets.sm + 4),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.10),
        borderRadius: Corners.smRadius,
        border: Border.all(color: accentColor.withValues(alpha: 0.35)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: accentColor, size: 18),
          SizedBox(width: Insets.sm),
          Expanded(
            child: Text(
              'Only the full name is required. Everything else can be added later.',
              style: TextStyle(color: whiteColor, fontSize: 12.5, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _CredentialRow extends StatelessWidget {
  const _CredentialRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Insets.sm + 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: Corners.smRadius,
        border: Border.all(color: greyColor),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(color: whiteColor2, fontSize: 11)),
                const SizedBox(height: 2),
                SelectableText(
                  value,
                  style: const TextStyle(
                    color: whiteColor,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Copy',
            icon: const Icon(Icons.copy, size: 18, color: whiteColor2),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: value));
              showSnack(context, '$label copied');
            },
          ),
        ],
      ),
    );
  }
}
