import 'package:clerk_auth/clerk_auth.dart' as clerk;
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';

/// Mirrors web/src/pages/SignUp.tsx: full name (split into first/last),
/// email, password, then an email-code verification step. No separate
/// username field, matching the web app's fields exactly.
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key, required this.onSwitchToSignIn});

  final VoidCallback onSwitchToSignIn;

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

enum _Step { details, verify }

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _codeController = TextEditingController();
  _Step _step = _Step.details;
  String? _error;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _createAccount() async {
    if (_isSubmitting || !_formKey.currentState!.validate()) return;

    setState(() {
      _error = null;
      _isSubmitting = true;
    });

    final authState = ClerkAuth.of(context, listen: false);
    final nameParts = _nameController.text.trim().split(RegExp(r'\s+'));
    final firstName = nameParts.first;
    final lastName = nameParts.length > 1 ? nameParts.sublist(1).join(' ') : null;

    try {
      await authState.attemptSignUp(
        strategy: clerk.Strategy.emailCode,
        firstName: firstName,
        lastName: lastName,
        emailAddress: _emailController.text.trim(),
        password: _passwordController.text,
        passwordConfirmation: _passwordController.text,
      );
      if (mounted) setState(() => _step = _Step.verify);
    } on clerk.ClerkError catch (e) {
      // ClerkError.message can be an unsubstituted template (e.g.
      // '{arg} (ERROR RECEIVED FROM SERVER)') — toString() fills in {arg}
      // with the actual server message.
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _verifyCode() async {
    if (_isSubmitting || _codeController.text.trim().isEmpty) return;

    setState(() {
      _error = null;
      _isSubmitting = true;
    });

    final authState = ClerkAuth.of(context, listen: false);
    try {
      await authState.attemptSignUp(
        strategy: clerk.Strategy.emailCode,
        code: _codeController.text.trim(),
      );
      if (authState.client.user is! clerk.User) {
        setState(() => _error = 'Verification incomplete — double-check the code and try again.');
      }
    } on clerk.ClerkError catch (e) {
      // ClerkError.message can be an unsubstituted template (e.g.
      // '{arg} (ERROR RECEIVED FROM SERVER)') — toString() fills in {arg}
      // with the actual server message.
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: _step == _Step.details ? _buildDetailsStep(context) : _buildVerifyStep(context),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailsStep(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Create your account', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          const Text('Your full name is what shows on your ideas and what people search for.'),
          const SizedBox(height: 24),
          TextFormField(
            controller: _nameController,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Full name'),
            validator: (value) => (value == null || value.trim().isEmpty) ? 'Required' : null,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Email address'),
            validator: (value) => (value == null || value.trim().isEmpty) ? 'Required' : null,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _passwordController,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Password'),
            validator: (value) {
              if (value == null || value.isEmpty) return 'Required';
              if (value.length < 8) return 'At least 8 characters';
              return null;
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _isSubmitting ? null : _createAccount,
            child: Text(_isSubmitting ? 'Creating account…' : 'Create account'),
          ),
          const SizedBox(height: 16),
          Center(
            child: TextButton(
              onPressed: widget.onSwitchToSignIn,
              child: const Text('Already have an account? Sign in'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerifyStep(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Verify your email', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text('We sent a verification code to ${_emailController.text.trim()}. Enter it below.'),
        const SizedBox(height: 24),
        TextFormField(
          controller: _codeController,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Verification code'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _isSubmitting ? null : _verifyCode,
          child: Text(_isSubmitting ? 'Verifying…' : 'Verify & continue'),
        ),
      ],
    );
  }
}
