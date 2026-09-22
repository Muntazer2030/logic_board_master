import 'package:flutter/material.dart';

import '../../../const/colors.dart';
import '../../../services/api.dart';
import '../../../services/api_service.dart';
import '../../widgets/common.dart';

/// Forces a student off the temporary password their instructor handed them.
///
/// When `isForced` the screen cannot be dismissed — the account is unusable
/// until the password is changed.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({
    super.key,
    required this.api,
    this.isForced = false,
  });

  final Api api;
  final bool isForced;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _isLoading = false;
  bool _obscure = true;
  String? _errorMessage;

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await widget.api.changePassword(
        _currentController.text,
        _newController.text,
      );
      if (!mounted) return;
      if (widget.isForced) {
        // RootGate re-reads mustChangePassword and moves on by itself.
        showSnack(context, 'Password updated. Welcome!');
      } else {
        Navigator.pop(context);
        showSnack(context, 'Password updated');
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !widget.isForced,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Change password'),
          automaticallyImplyLeading: !widget.isForced,
          actions: [
            if (widget.isForced)
              IconButton(
                tooltip: 'Sign out',
                icon: const Icon(Icons.logout),
                onPressed: () => widget.api.logout(),
              ),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Insets.lg),
            child: MaxWidth(
              maxWidth: 440,
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.isForced) ...[
                      Container(
                        padding: const EdgeInsets.all(Insets.md),
                        decoration: BoxDecoration(
                          color: warningColor.withValues(alpha: 0.12),
                          borderRadius: Corners.smRadius,
                          border: Border.all(
                            color: warningColor.withValues(alpha: 0.4),
                          ),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.key_outlined, color: warningColor, size: 20),
                            SizedBox(width: Insets.sm),
                            Expanded(
                              child: Text(
                                'You are signed in with a temporary password. '
                                'Choose your own before continuing.',
                                style: TextStyle(
                                  color: whiteColor,
                                  fontSize: 13,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: Insets.lg),
                    ],

                    TextFormField(
                      controller: _currentController,
                      obscureText: _obscure,
                      decoration: InputDecoration(
                        labelText: widget.isForced
                            ? 'Temporary password'
                            : 'Current password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                      validator: (value) => (value == null || value.isEmpty)
                          ? 'Enter your current password'
                          : null,
                    ),
                    const SizedBox(height: Insets.md),

                    TextFormField(
                      controller: _newController,
                      obscureText: _obscure,
                      decoration: const InputDecoration(
                        labelText: 'New password',
                        prefixIcon: Icon(Icons.lock_reset),
                        helperText: 'At least 6 characters',
                      ),
                      validator: (value) {
                        if (value == null || value.length < 6) {
                          return 'Use at least 6 characters';
                        }
                        if (value == _currentController.text) {
                          return 'Pick something different from the old one';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: Insets.md),

                    TextFormField(
                      controller: _confirmController,
                      obscureText: _obscure,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        labelText: 'Confirm new password',
                        prefixIcon: Icon(Icons.check_circle_outline),
                      ),
                      validator: (value) => value != _newController.text
                          ? 'The two passwords do not match'
                          : null,
                    ),

                    if (_errorMessage != null) ...[
                      const SizedBox(height: Insets.md),
                      Text(
                        _errorMessage!,
                        style: const TextStyle(color: redColor, fontSize: 13),
                      ),
                    ],

                    const SizedBox(height: Insets.lg),
                    ElevatedButton(
                      onPressed: _isLoading ? null : _submit,
                      child: _isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: backgroundColor,
                              ),
                            )
                          : const Text('Update password'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
