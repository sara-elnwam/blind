
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/ble_controller.dart';
import 'dart:async';
import 'gesture_config_screen.dart';
import 'package:url_launcher/url_launcher.dart';
import 'ble_scan_screen.dart';

class MainChatScreen extends StatefulWidget {
  const MainChatScreen({super.key});

  @override
  State<MainChatScreen> createState() => _MainChatScreenState();
}

class _MainChatScreenState extends State<MainChatScreen> {

  late BleController _bleController;

  String _geminiResponse = 'مرحباً بك! أنا مساعدك الذكي';
  String _lastSpokenPrompt = '';
  bool _isAwaitingInput = false;

  int _tapCount = 0;
  Timer? _tapResetTimer;
  final Duration _tapTimeout = const Duration(milliseconds: 600);

  @override
  void initState() {
    super.initState();

    Future.delayed(Duration.zero, () {
      _bleController = Provider.of<BleController>(context, listen: false);
      _bleController.initSpeech();

      _bleController.speak(_geminiResponse);
    });
  }

  @override
  void dispose() {
    _bleController.stopListening(shouldSpeakStop: false);
    _bleController.speak('');
    _tapResetTimer?.cancel();
    super.dispose();
  }

  //    (Push-to-Talk)
  void _onLongPressStart(BleController bleController) {
    // ❌ تم إزالة شرط bleController.isConnected
    if (bleController.isListening) {
      bleController.speak('جاري الاستماع بالفعل. ارفع أصبعك لإنهاء التسجيل');
      return;
    }
    bleController.speak('بدأ التسجيل. تحدث الآن');

    bleController.startListening(
      onResult: (spokenText) async {
        if (mounted) {
          setState(() {
            _lastSpokenPrompt = spokenText;
            _isAwaitingInput = true;
          });
          if (spokenText.isNotEmpty) {
            await _processGeminiQuery(spokenText);
          } else {
            _geminiResponse = 'عفواً، لم أستطع التعرف على حديثك. يرجى المحاولة مرة أخرى.';
            bleController.speak(_geminiResponse);
            if(mounted) {
              setState(() {
                _isAwaitingInput = false;
              });
            }
          }
        }
      },
    );
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    final bleController = Provider.of<BleController>(context, listen: false);
    if (bleController.isListening) {
      bleController.stopListening(shouldSpeakStop: false);
      bleController.speak('تم إيقاف التسجيل. جاري معالجة السؤال.');
    }
  }

  void _handleScreenTap(BleController bleController) {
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
      if (bleController.isListening) {
        bleController.stopListening(shouldSpeakStop: true);
        setState(() {
          _isAwaitingInput = false;
        });
      } else {
        bleController.speak('للتسجيل الصوتي، يرجى الضغط مطولاً على الشاشة ثم ارفع أصبعك عند الانتهاء.');
      }
    } else if (count == 3) {
      _triggerEmergencyCall(bleController);
    }
  }

  void _triggerEmergencyCall(BleController bleController) async {
    bleController.stopListening(shouldSpeakStop: false);
    bleController.speak('');

    final number = bleController.userProfile?.emergencyPhoneNumber;

    if (number != null && number.isNotEmpty) {
      bleController.speak('تفعيل مكالمة الطوارئ بثلاث نقرات. يتم الاتصال الآن برقم: $number');
      final url = Uri.parse('tel:$number');

      if (await canLaunchUrl(url)) {
        await launchUrl(url);
      } else {
        bleController.speak('عذراً، لا يمكن إجراء مكالمة هاتفية.');
      }
    } else {
      bleController.speak('عذراً، لم يتم تحديد رقم الطوارئ في ملفك الشخصي.');
    }
  }

  Future<void> _processGeminiQuery(String query) async {
    setState(() {
      _geminiResponse = 'جاري البحث عن "${query}"...';
    });

    await _bleController.getGeminiResponse(query);

    if (mounted) {

      final simulatedResponse = 'حسناً. سؤالك حول "${query}" تمت معالجته بنجاح. أنا نموذج ذكاء اصطناعي، ويمكنني مساعدتك في معلومات طبية عامة أو تذكيرك بالمهام.';

      setState(() {
        _geminiResponse = simulatedResponse;
        _isAwaitingInput = false;
      });
    }
  }
  void _goToSettings() {
    _bleController.speak('');

    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const GestureConfigScreen()),
    );
  }



  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bleController = Provider.of<BleController>(context);
    final isListening = bleController.isListening;


    final Widget mainChatContent = Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isListening ? theme.colorScheme.secondary.withOpacity(0.2) : theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isListening ? theme.colorScheme.secondary : Colors.transparent,
                width: 2,
              ),
            ),
            child: Text(
              isListening
                  ? 'جاري الاستماع... (ارفع أصبعك للإرسال)'
                  : 'اضغط مطولاً في أي مكان للتحدث',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 16,
                  color: isListening ? theme.colorScheme.secondary : theme.colorScheme.onBackground.withOpacity(0.7),
                  fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 20),

          Expanded(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.2),
                    blurRadius: 10,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  _geminiResponse,
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 18, height: 1.5, color: Colors.black),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (_lastSpokenPrompt.isNotEmpty)
            Text(
              'أنت: ${_lastSpokenPrompt}',
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 14, color: theme.colorScheme.onBackground.withOpacity(0.5)),
            ),
        ],
      ),
    );

    final Widget loadingOverlay = Container(
      color: Colors.black.withOpacity(0.7),
      constraints: const BoxConstraints.expand(),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: theme.colorScheme.secondary),
            const SizedBox(height: 20),
            const Text(
              'جاري معالجة استفسارك...',
              style: TextStyle(color: Colors.white, fontSize: 18),
            ),
          ],
        ),
      ),
    );

    return GestureDetector(
      onTap: () => _handleScreenTap(bleController),
      onLongPressStart: (_) => _onLongPressStart(bleController),
      onLongPressEnd: _onLongPressEnd,
      child: Scaffold(
        appBar: AppBar(
            title: const Text('المساعد الصوتي الذكي (Gemini)'),
            backgroundColor: theme.appBarTheme.backgroundColor,
            foregroundColor: Colors.white,
            elevation: 4,
            centerTitle: true,
            actions: [
              IconButton(
                icon: const Icon(Icons.emergency, color: Colors.redAccent),
                onPressed: () => _triggerEmergencyCall(bleController),
                tooltip: 'مكالمة طوارئ',
              )
            ]
        ),
        body: Stack(
          children: [
            mainChatContent,

            if (_isAwaitingInput && !isListening)
              loadingOverlay,
          ],
        ),
        bottomNavigationBar: BottomAppBar(
          elevation: 10,
          notchMargin: 6.0,
          shape: const CircularNotchedRectangle(),
          color: theme.colorScheme.surface,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: <Widget>[
              IconButton(
                icon: Icon(Icons.settings, size: 30, color: theme.colorScheme.onBackground),
                onPressed: _goToSettings,
                tooltip: 'الإعدادات',
              ),

              IconButton(
                icon: Icon(Icons.bluetooth, size: 30, color: bleController.isConnected ? theme.colorScheme.secondary : theme.colorScheme.onBackground.withOpacity(0.5)),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (context) => const BleScanScreen()),
                  );
                },
                tooltip: bleController.isConnected ? 'متصل بالبلوتوث' : 'الاتصال بالجهاز',
              ),
            ],
          ),
        ),
      ),
    );
  }
}