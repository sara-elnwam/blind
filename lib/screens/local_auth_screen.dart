
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:provider/provider.dart';
import '../services/ble_controller.dart';
import 'registration_screen.dart';
import 'ble_scan_screen.dart';
import 'main_chat_screen.dart';

class LocalAuthScreen extends StatefulWidget {
  final bool isPostRegistration;

  const LocalAuthScreen({super.key, this.isPostRegistration = false});

  @override
  State<LocalAuthScreen> createState() => _LocalAuthScreenState();
}

class _LocalAuthScreenState extends State<LocalAuthScreen> {
  final LocalAuthentication auth = LocalAuthentication();
  String _message = 'الرجاء المصادقة للمتابعة.';
  late BleController _bleController;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration.zero, () async {
      _bleController = Provider.of<BleController>(context, listen: false);

      if (_bleController.userProfile == null) {
        if (mounted) {
          _navigateToRegistration();
        }
        return;
      }

      setState(() {
        _isLoading = false;
      });

      if (_bleController.userProfile!.isBiometricEnabled) {
        final instruction = widget.isPostRegistration
            ? 'الرجاء المصادقة بالبصمة لتفعيل ميزة البصمة'
            : 'الرجاء المصادقة بالبصمة للمتابعة';

        _bleController.speak(instruction);

        await _authenticateUser();

      } else {
        _bleController.speak('تم تجاوز المصادقة البيومترية. يتم التوجيه للشاشة الرئيسية.');
        await Future.delayed(const Duration(milliseconds: 1500));
        if (mounted) {
          _navigateToNextScreen(context);
        }
      }
    });
  }

  void _navigateToRegistration() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const RegistrationScreen()),
          (Route<dynamic> route) => false,
    );
  }

  Future<void> _authenticateUser() async {
    bool authenticated = false;
    try {
      if (_bleController.userProfile?.isBiometricEnabled == true) {
        authenticated = await auth.authenticate(
          localizedReason: 'يرجى المصادقة للدخول إلى التطبيق',
          options: const AuthenticationOptions(
            stickyAuth: true,
            biometricOnly: true,
          ),
        );
      }
    } on Exception {
      // Handle exception
    }

    if (mounted) {
      if (authenticated) {
        _bleController.speak('تمت المصادقة بنجاح. يتم التوجيه للشاشة الرئيسية.');
        await Future.delayed(const Duration(milliseconds: 1000));
        _navigateToNextScreen(context);
      } else {
        _bleController.speak('فشلت المصادقة. يرجى النقر للمتابعة أو إعادة المحاولة.');
        _navigateToNextScreen(context);
      }
    }
  }

  void _navigateToNextScreen(BuildContext context) {
    if (widget.isPostRegistration) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const MainChatScreen()),
            (Route<dynamic> route) => false,
      );
    } else if (_bleController.userProfile != null) {
      // ✅ FIX: إذا كان الملف الشخصي موجوداً: انتقل مباشرة لشاشة المحادثة
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const MainChatScreen()),
            (Route<dynamic> route) => false,
      );
    } else {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const RegistrationScreen()),
            (Route<dynamic> route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final onBackground = Theme.of(context).colorScheme.onBackground;

    return Scaffold(
      appBar: AppBar(title: const Text('')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_isLoading)
              const CircularProgressIndicator(),
            if (!_isLoading)
              Text(_message, style: TextStyle(color: onBackground, fontSize: 18)),
            if (!_isLoading && _bleController.userProfile != null)
              Padding(
                padding: const EdgeInsets.only(top: 20.0),
                child: ElevatedButton(
                  onPressed: () {
                    if (_bleController.userProfile!.isBiometricEnabled) {
                      _authenticateUser();
                    } else {
                      _navigateToNextScreen(context);
                    }
                  },
                  child: const Text(''),
                ),
              ),
          ],
        ),
      ),
    );
  }
}