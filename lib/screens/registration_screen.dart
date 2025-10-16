
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:local_auth/local_auth.dart';
import 'package:flutter/services.dart';
import '../models/user_profile.dart';
import '../services/ble_controller.dart';
import 'dart:async';
import 'ble_scan_screen.dart';
import 'main_chat_screen.dart';

enum RegistrationField {
  fullName,
  conditionDescription,
  homeAddress,
  preferredVoice,
  biometricSetup,
  complete,
}

class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({super.key});

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  RegistrationField _currentField = RegistrationField.fullName;

  final TextEditingController _fullNameController = TextEditingController();
  final TextEditingController _conditionController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  String _preferredVoice = 'Arabic Female';
  String _localeCode = 'ar-SA';
  bool _isBiometricEnabled = false;

  bool _isLoading = false;
  bool _isAwaitingInput = false;
  String _currentValueForConfirmation = '';

  final LocalAuthentication _localAuth = LocalAuthentication();

  int _tapCount = 0;
  Timer? _tapResetTimer;
  final Duration _tapTimeout = const Duration(milliseconds: 600);

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration.zero, () {
      Provider.of<BleController>(context, listen: false).initSpeech();
      _speakCurrentFieldInstruction();
    });
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _conditionController.dispose();
    _addressController.dispose();
    _tapResetTimer?.cancel();
    super.dispose();
  }

  void _onLongPressStart(BleController bleController) {
    if (_isLoading || bleController.isListening || _currentField == RegistrationField.preferredVoice || _currentField == RegistrationField.biometricSetup || _currentField == RegistrationField.complete) {
      bleController.speak('عفواً، لا يمكن البدء الآن. النظام مشغول أو لا يتطلب إدخالاً صوتياً.');
      return;
    }

    setState(() {
      _isAwaitingInput = true;
      _currentValueForConfirmation = '';
    });

    bleController.speak('بدأ التسجيل. تحدث الآن.');

    bleController.startListening(
      onResult: (spokenText) {
        if (mounted) {
          setState(() {
            _isAwaitingInput = false;
          });
          if (spokenText.isNotEmpty) {
            _applyValueAndPrepareForConfirmation(bleController, spokenText);
          } else {
            bleController.speak('لم أستطع التعرف على حديثك. انقر 3 نقرات لإعادة التسجيل.');
          }
        }
      },
    );
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    final bleController = Provider.of<BleController>(context, listen: false);
    if (bleController.isListening) {
      bleController.stopListening(shouldSpeakStop: false);
      bleController.speak('تم إيقاف التسجيل. جاري معالجة الإدخال.');
    }
  }


  String _getFieldTitle() {
    switch (_currentField) {
      case RegistrationField.fullName:
        return 'الاسم الكامل';
      case RegistrationField.conditionDescription:
        return 'الحالة الصحية';
      case RegistrationField.homeAddress:
        return 'عنوان المنزل';
      case RegistrationField.preferredVoice:
        return 'اختيار الصوت';
      case RegistrationField.biometricSetup:
        return 'المصادقة بالبصمة';
      case RegistrationField.complete:
        return 'اكتمل التسجيل!';
    }
  }

  String _getFieldInstruction() {
    switch (_currentField) {
      case RegistrationField.fullName:
        return 'أهلاً! لنبدأ التسجيل. يرجى **الضغط المطول على الشاشة** لتبدأ بذكر اسمك الكامل.';
      case RegistrationField.conditionDescription:
        return 'الرجاء **الضغط المطول على الشاشة** لوصف حالتك الصحية.';
      case RegistrationField.homeAddress:
        return 'الرجاء **الضغط المطول على الشاشة** لذكر عنوان منزلك بالكامل.';
      case RegistrationField.preferredVoice:
        return 'الرجاء اختيار الصوت المفضل من القائمة. بعد الاختيار، انقر نقرتين للتأكيد والمتابعة.';
      case RegistrationField.biometricSetup:
        return 'لتفعيل ميزة الأمان والوصول السريع، يرجى النقر نقرتين لبدء المصادقة باستخدام بصمة الإصبع أو الوجه.';
      case RegistrationField.complete:
        return 'تهانينا! اكتمل إعداد ملفك الشخصي بنجاح. سيتم توجيهك للشاشة الرئيسية الآن.';
    }
  }

  TextEditingController? _getControllerForField(RegistrationField field) {
    switch (field) {
      case RegistrationField.fullName:
        return _fullNameController;
      case RegistrationField.conditionDescription:
        return _conditionController;
      case RegistrationField.homeAddress:
        return _addressController;
      default:
        return null;
    }
  }

  void _speakCurrentFieldInstruction() {
    if (!mounted) return;
    final instruction = _getFieldInstruction();
    Provider.of<BleController>(context, listen: false).speak(instruction);
  }

  void _applyValueAndPrepareForConfirmation(BleController bleController, String value) {
    if (!mounted) return;

    final controller = _getControllerForField(_currentField);
    if (controller != null) {
      setState(() {
        controller.text = value;
        _currentValueForConfirmation = value;
      });

      final confirmationMessage = 'لقد أدخلت: $value. للتأكيد والانتقال للحقل التالي، انقر نقرتين سريعتين. لإعادة التسجيل، انقر 3 نقرات سريعة.';
      bleController.speak(confirmationMessage);
    }
  }

  void _handleScreenTap(BleController bleController) {
    if (_isLoading || _currentField == RegistrationField.complete) return;

    _tapCount++;
    _tapResetTimer?.cancel();
    _tapResetTimer = Timer(_tapTimeout, () {
      _processTapCount(bleController);
    });
  }

  void _processTapCount(BleController bleController) {
    final int count = _tapCount;
    _tapCount = 0;

    if (count == 1) {
      bleController.speak('للتسجيل الصوتي، يرجى الضغط مطولاً على الشاشة ثم ارفع إصبعك عند الانتهاء.');
    } else if (count == 2) {
      _handleDoubleTap(bleController);
    } else if (count == 3) {
      _handleTripleTap(bleController);
    }
  }

  void _handleDoubleTap(BleController bleController) async {
    if (_isAwaitingInput || bleController.isListening) {
      bleController.speak('الرجاء الانتظار حتى ينتهي التسجيل الصوتي.');
      return;
    }

    if (_currentField == RegistrationField.biometricSetup) {
      await _handleBiometricSetup(bleController);
      return;
    }

    if (_currentField == RegistrationField.preferredVoice) {
      _moveNextField(bleController);
      return;
    }

    final controller = _getControllerForField(_currentField);
    if (controller != null && controller.text.trim().isNotEmpty) {
      _moveNextField(bleController);
    } else {
      bleController.speak('الرجاء إدخال البيانات أولاً بالضغط المطول ثم تأكيدها بنقرتين.');
    }
  }

  void _handleTripleTap(BleController bleController) {
    if (_isAwaitingInput || bleController.isListening) {
      bleController.speak('الرجاء الانتظار حتى ينتهي التسجيل الصوتي الحالي.');
      return;
    }

    if (_currentField != RegistrationField.preferredVoice && _currentField != RegistrationField.biometricSetup) {
      final controller = _getControllerForField(_currentField);
      if (controller != null) {
        setState(() {
          controller.clear();
          _currentValueForConfirmation = '';
        });
        bleController.speak('تم مسح الحقل. ابدأ التسجيل مرة أخرى بالضغط المطول على الشاشة.');
        _speakCurrentFieldInstruction();
      }
    } else {
      bleController.speak('لا يمكن إعادة التسجيل هنا. يرجى المتابعة بنقرتين.');
    }
  }

  void _moveNextField(BleController bleController) {
    if (_currentField.index < RegistrationField.values.length - 1) {
      setState(() {
        _currentField = RegistrationField.values[_currentField.index + 1];
        _currentValueForConfirmation = '';
      });
      _speakCurrentFieldInstruction();
    }
  }

  Future<void> _handleBiometricSetup(BleController bleController) async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
    });

    bool authenticated = false;

    try {
      final bool canCheckBiometrics = await _localAuth.canCheckBiometrics;
      if (!canCheckBiometrics) {
        bleController.speak('عذراً، جهازك لا يدعم المصادقة البيومترية.');
      } else {
        final List<BiometricType> availableBiometrics = await _localAuth.getAvailableBiometrics();
        if (availableBiometrics.isEmpty) {
          bleController.speak('الرجاء إعداد بصمة أو قفل شاشة في إعدادات الجهاز أولاً.');
        } else {
          authenticated = await _localAuth.authenticate(
            localizedReason: 'يرجى المصادقة لتفعيل ميزة الأمان البيومتري.',
            options: const AuthenticationOptions(stickyAuth: true, biometricOnly: true),
          );
        }
      }

      if (authenticated) {
        bleController.speak('تم تفعيل المصادقة بنجاح. سننتقل الآن لإكمال التسجيل.');
      } else {
        bleController.speak('فشلت المصادقة. سيتم المتابعة بدون تفعيل ميزة البصمة.');
      }

    } catch (e) {
      bleController.speak('حدث خطأ فني أثناء محاولة تفعيل البصمة.');
      debugPrint('Biometric authentication error: $e');
      authenticated = false;
    }

    if (mounted) {
      setState(() {
        _isBiometricEnabled = authenticated;
        _isLoading = false;
      });
      _saveProfileAndComplete(bleController, isBiometricEnabled: authenticated);
    }
  }

  void _saveProfileAndComplete(BleController bleController, {required bool isBiometricEnabled}) async {
    final userProfile = UserProfile(
      fullName: _fullNameController.text.trim(),
      conditionDescription: _conditionController.text.trim(),
      homeAddress: _addressController.text.trim(),
      emergencyPhoneNumber: '',
      preferredVoice: _preferredVoice,
      isBiometricEnabled: isBiometricEnabled,
      speechRate: 0.5,
      volume: 1.0,
      localeCode: _localeCode,
    );

    await bleController.saveUserProfile(userProfile);

    setState(() {
      _currentField = RegistrationField.complete;
    });

    _speakCurrentFieldInstruction();

    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const MainChatScreen()),
        );
      }
    });
  }

  Widget _buildFieldInput(BleController bleController, RegistrationField field) {
    final theme = Theme.of(context);
    final neonColor = theme.colorScheme.secondary;
    final darkSurface = theme.colorScheme.surface;
    final onBackground = theme.colorScheme.onBackground;

    const Color purpleAction = Colors.deepPurpleAccent;

    if (field == RegistrationField.preferredVoice) {
      return DropdownButtonFormField<String>(
        value: _preferredVoice,
        decoration: InputDecoration(
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: onBackground.withOpacity(0.3))),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: neonColor, width: 2)),
          labelText: 'الصوت المفضل',
          labelStyle: TextStyle(color: onBackground.withOpacity(0.8)),
          fillColor: darkSurface,
          filled: true,
        ),
        dropdownColor: darkSurface,
        style: TextStyle(color: onBackground, fontSize: 16),
        items: [
          DropdownMenuItem(value: 'Arabic Female', child: Text('امرأة (عربي)', textAlign: TextAlign.right, style: TextStyle(color: onBackground))),
          DropdownMenuItem(value: 'Arabic Male', child: Text('رجل (عربي)', textAlign: TextAlign.right, style: TextStyle(color: onBackground))),
          DropdownMenuItem(value: 'English Female', child: Text('امرأة (إنجليزي)', textAlign: TextAlign.right, style: TextStyle(color: onBackground))),
        ]
            .map((item) => item)
            .toList(),
        onChanged: (value) {
          if (value != null) {
            setState(() {
              _preferredVoice = value;
              if (value.contains('Arabic')) {
                _localeCode = 'ar-SA';
              } else if (value.contains('English')) {
                _localeCode = 'en-US';
              }
            });
            bleController.speak('تم اختيار صوت: $_preferredVoice. انقر نقرتين للمتابعة.');
          }
        },
      );
    } else if (field == RegistrationField.biometricSetup) {
      return Column(
        children: [
          Icon(
              _isBiometricEnabled ? Icons.fingerprint : Icons.security,
              size: 80,
              color: _isBiometricEnabled ? neonColor : purpleAction
          ),
          const SizedBox(height: 10),
          Text(
            _isBiometricEnabled
                ? 'تم تفعيل المصادقة البيومترية بنجاح!'
                : 'انقر نقرتين لبدء إعداد البصمة.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, color: _isBiometricEnabled ? neonColor : onBackground.withOpacity(0.7)),
          ),
        ],
      );
    } else if (field == RegistrationField.complete) {
      return Column(
        children: [
          Icon(Icons.check_circle_outline, size: 100, color: neonColor),
          const SizedBox(height: 20),
          Text(
            'ملفك الشخصي جاهز بالكامل: ${bleController.userProfile?.fullName ?? '...'}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: onBackground),
          ),
        ],
      );
    } else {
      final controller = _getControllerForField(field);
      return TextFormField(
        controller: controller,
        textAlign: TextAlign.right,
        enabled: !_isAwaitingInput && !bleController.isListening,
        keyboardType: TextInputType.text,
        maxLines: field == RegistrationField.conditionDescription ? 3 : 1,
        style: TextStyle(color: onBackground),
        decoration: InputDecoration(
          hintText: 'القيمة المدخلة صوتياً تظهر هنا',
          labelText: _getFieldTitle(),
          fillColor: darkSurface,
          filled: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: onBackground.withOpacity(0.3))),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: neonColor, width: 2)),
          labelStyle: TextStyle(color: onBackground.withOpacity(0.8)),
          suffixIcon: Icon(
            _currentField == field ? Icons.mic_none : Icons.check_circle,
            color: _currentField == field ? purpleAction : neonColor,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final neonColor = theme.colorScheme.secondary;
    final darkSurface = theme.colorScheme.surface;
    final onBackground = theme.colorScheme.onBackground;
    final darkBackground = theme.scaffoldBackgroundColor;
    const Color purpleAction = Colors.deepPurpleAccent;

    return Consumer<BleController>(
      builder: (context, bleController, child) {
        return GestureDetector(
          onTap: () => _handleScreenTap(bleController),
          onLongPressStart: (_) => _onLongPressStart(bleController),
          onLongPressEnd: _onLongPressEnd,
          child: Scaffold(
            backgroundColor: darkBackground,
            appBar: AppBar(
              title: Text(_currentField == RegistrationField.complete ? 'اكتمل التسجيل' : 'التسجيل - ${_getFieldTitle()}'),
              centerTitle: true,
              automaticallyImplyLeading: false,
            ),
            body: Stack(
              children: [
                SingleChildScrollView(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: darkSurface,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _getFieldInstruction(),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 16,
                              color: neonColor.withOpacity(0.8),
                              height: 1.5),
                        ),
                      ),
                      const SizedBox(height: 30),

                      ...RegistrationField.values.where((f) => f.index < RegistrationField.biometricSetup.index).map((field) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 20.0),
                          child: Opacity(
                            opacity: _currentField == field ? 1.0 : 0.5,
                            child: _buildFieldInput(bleController, field),
                          ),
                        );
                      }).toList(),

                      Padding(
                        padding: const EdgeInsets.only(top: 20.0),
                        child: Opacity(
                          opacity: _currentField == RegistrationField.biometricSetup ? 1.0 : 0.5,
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              border: Border.all(
                                  color: _currentField == RegistrationField.biometricSetup ? neonColor : purpleAction.withOpacity(0.5),
                                  width: _currentField == RegistrationField.biometricSetup ? 2 : 1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: _buildFieldInput(bleController, RegistrationField.biometricSetup),
                          ),
                        ),
                      ),

                      if (_currentField == RegistrationField.complete)
                        Padding(
                          padding: const EdgeInsets.only(top: 40.0),
                          child: _buildFieldInput(bleController, RegistrationField.complete),
                        ),
                      const SizedBox(height: 50),

                      if (_currentValueForConfirmation.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.all(15),
                          decoration: BoxDecoration(
                            color: darkSurface,
                            border: Border.all(color: neonColor.withOpacity(0.5)),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text('تحتاج إلى تأكيد:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: neonColor)),
                              const SizedBox(height: 5),
                              Text(
                                _currentValueForConfirmation,
                                textAlign: TextAlign.right,
                                style: TextStyle(fontSize: 18, color: onBackground),
                              ),
                              const SizedBox(height: 10),
                              Text('نقرتين = تأكيد. / 3 نقرات = إعادة تسجيل.',
                                style: TextStyle(fontSize: 14, color: purpleAction),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),

                if (_isLoading || _isAwaitingInput || bleController.isListening || _currentField == RegistrationField.complete)
                  Container(
                    color: Colors.black.withOpacity(0.8),
                    constraints: const BoxConstraints.expand(),
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircularProgressIndicator(color: neonColor),
                          const SizedBox(height: 20),
                          if (_isAwaitingInput || bleController.isListening)
                            Text(
                              bleController.isListening
                                  ? 'جاري الاستماع إليك... اضغط مطولاً للتحدث'
                                  : 'جاري التحضير للميكروفون...',
                              style: TextStyle(color: onBackground, fontSize: 18),
                            ),
                          if (_isLoading)
                            Text(
                              'جاري تنفيذ المصادقة/حفظ الملف...',
                              style: TextStyle(color: onBackground, fontSize: 18),
                            ),
                          if (_currentField == RegistrationField.complete && !_isLoading && !_isAwaitingInput && !bleController.isListening)
                            Text(
                              'اكتمل التسجيل. جاري الانتقال للشاشة الرئيسية...',
                              style: TextStyle(color: onBackground, fontSize: 18),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}