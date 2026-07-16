import 'package:flutter/material.dart';

import 'sign_in_screen.dart';
import 'sign_up_screen.dart';

/// Toggles between [SignInScreen] and [SignUpScreen], mirroring the
/// web app's /sign-in <-> /sign-up navigation without needing a router.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _showSignUp = false;

  @override
  Widget build(BuildContext context) {
    return _showSignUp
        ? SignUpScreen(onSwitchToSignIn: () => setState(() => _showSignUp = false))
        : SignInScreen(onSwitchToSignUp: () => setState(() => _showSignUp = true));
  }
}
