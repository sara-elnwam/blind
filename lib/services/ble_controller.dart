import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:convert';
import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb, listEquals;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_profile.dart';
import '../enums/action_type.dart';

const String SERVICE_UUID = "4fafc201-1fb5-459e-8fcc-c5c9c331914b";
const String DATA_CHAR_UUID = "beb5483e-36e1-4688-b7f5-ea07361b26a8";
const String CONFIG_CHAR_UUID = "beb5483e-36e1-4688-b7f5-ea07361b26a7";

const String USER_PROFILE_KEY = 'user_profile_data';

class BleController with ChangeNotifier {
  // ===================================
  // خصائص TTS و STT
  // ===================================
  final FlutterTts _flutterTts = FlutterTts();
  final SpeechToText _speechToText = SpeechToText();
  bool _isListening = false;
  String _lastWords = '';
  bool _speechToTextInitialized = false;

  bool get isListening => _isListening;
  String get lastWords => _lastWords;

  // ===================================
  // خصائص Gemini API
  // ===================================
  late final GenerativeModel _model;
  final String _geminiApiKey = 'AIzaSyBwOMGLGl6GJsKkgvyT2Mz57vmdNWhOZJI';

  // ===================================
  // 1. الخصائص والحالة (State)
  // ===================================

  late SharedPreferences _prefs;

  UserProfile? _userProfile;
  UserProfile? get userProfile => _userProfile;
  double get speechRate => _userProfile?.speechRate ?? 0.5;
  double get volume => _userProfile?.volume ?? 1.0;
  String get localeCode => _userProfile?.localeCode ?? 'ar-SA';

  set userProfile(UserProfile? profile) {
    _userProfile = profile;
    notifyListeners();
  }

  Map<String, ActionType> _gestureConfig = {};
  Map<String, ActionType> get gestureConfig => _gestureConfig;

  final List<ScanResult> scanResults = [];
  BluetoothDevice? connectedDevice;
  bool _isScanning = false;
  bool _isConnecting = false;
  String _receivedDataMessage = 'لا توجد بيانات مستلمة بعد.';
  StreamSubscription<List<int>>? _dataSubscription;

  bool get isScanning => _isScanning;
  bool get isConnecting => _isConnecting;
  String get receivedDataMessage => _receivedDataMessage;
  bool get isConnected => connectedDevice != null;

  BleController() {
    if (_geminiApiKey.isNotEmpty && _geminiApiKey != 'YOUR_GEMINI_API_KEY') {
      _model = GenerativeModel(
        model: 'gemini-2.5-flash',
        apiKey: _geminiApiKey,
      );
      print("✅ Gemini Model Initialized.");
    } else {
      print("❌ Gemini API Key is missing or invalid. Check ble_controller.dart.");
    }
  }

  Future<void> initializeController() async {
    _prefs = await SharedPreferences.getInstance();
    await _loadUserProfile();
    await _configureTtsSettings();
    await initSpeech();
    notifyListeners();
  }


  //  (Persistence Logic)

  Future<void> _loadUserProfile() async {
    final String? jsonString = _prefs.getString(USER_PROFILE_KEY);
    if (jsonString != null && jsonString.isNotEmpty) {
      try {
        final Map<String, dynamic> jsonMap = jsonDecode(jsonString);
        _userProfile = UserProfile.fromJson(jsonMap);
        print("UserProfile loaded successfully.");
      } catch (e) {
        print("Error loading UserProfile: $e");
        _userProfile = null;
      }
    } else {
      print("No UserProfile found in storage.");
    }
  }

  Future<void> saveUserProfile(UserProfile profile) async {
    _userProfile = profile;
    final jsonString = jsonEncode(profile.toJson());
    await _prefs.setString(USER_PROFILE_KEY, jsonString);

    await _configureTtsSettings();
    notifyListeners();
    print("UserProfile saved and TTS settings updated successfully.");
  }

  //   TTS

  Future<void> _configureTtsSettings() async {
    await _flutterTts.setSpeechRate(speechRate);
    await _flutterTts.setVolume(volume);

    try {
      await _flutterTts.setLanguage(localeCode);
    } catch (e) {
      await _flutterTts.setLanguage("ar-SA");
      print("Warning: Locale $localeCode could not be set. Using ar-SA. Error: $e");
    }
  }

  Future<void> updateTtsSettings({double? rate, double? vol, String? locale}) async {
    if (_userProfile == null) return;

    final updatedProfile = UserProfile(
      fullName: _userProfile!.fullName,
      conditionDescription: _userProfile!.conditionDescription,
      homeAddress: _userProfile!.homeAddress,
      emergencyPhoneNumber: _userProfile!.emergencyPhoneNumber,
      preferredVoice: _userProfile!.preferredVoice,
      isBiometricEnabled: _userProfile!.isBiometricEnabled,

      speechRate: rate ?? _userProfile!.speechRate,
      volume: vol ?? _userProfile!.volume,
      localeCode: locale ?? _userProfile!.localeCode,
    );

    await saveUserProfile(updatedProfile);
  }
  //  (BLE Functions)

  Future<void> startScan() async {
    // 1. طلب الأذونات الضرورية
    if (!kIsWeb) {
      Map<Permission, PermissionStatus> statuses = await [
        Permission.location,
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
      ].request();

      if (statuses.values.any((s) => s != PermissionStatus.granted)) {
        print("BLE Permissions not granted.");
        await speak("الرجاء منح أذونات الموقع والبلوتوث لبدء البحث عن الأجهزة.");
        return;
      }
    }

    if (!await FlutterBluePlus.isSupported) {
      print("Bluetooth not supported by this device");
      await speak("هذا الجهاز لا يدعم تقنية البلوتوث.");
      return;
    }

    if (await FlutterBluePlus.adapterState.first != BluetoothAdapterState.on) {
      await speak("الرجاء تفعيل البلوتوث للمتابعة.");
      return;
    }


    if (_isScanning) return;

    _isScanning = true;
    scanResults.clear();
    notifyListeners();
    await speak("جاري البحث عن أجهزة ذكية في النطاق...");

    try {
      await FlutterBluePlus.startScan(
        withServices: [Guid(SERVICE_UUID)],
        timeout: const Duration(seconds: 4),
      );

      FlutterBluePlus.scanResults.listen((results) {
        for (ScanResult r in results) {
          if (!scanResults.any((e) => e.device.remoteId == r.device.remoteId)) {
            scanResults.add(r);
          }
        }
        notifyListeners();
      });

      FlutterBluePlus.isScanning.listen((isScanning) {
        if (!isScanning) {
          _isScanning = false;
          notifyListeners();
          if (scanResults.isEmpty) {
            speak("لم يتم العثور على أي أجهزة ذكية في النطاق.");
          } else {
            speak("تم العثور على ${scanResults.length} جهاز.");
          }
        }
      });
    } catch (e) {
      print("Scan error: $e");
      await speak("حدث خطأ أثناء مسح أجهزة البلوتوث.");
      _isScanning = false;
      notifyListeners();
    }
  }

  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
    _isScanning = false;
    notifyListeners();
    print("Scanning stopped.");
  }

  Future<void> connect(BluetoothDevice device) async {
    if (_isConnecting || connectedDevice != null) return;

    _isConnecting = true;
    notifyListeners();
    await speak("جاري محاولة الاتصال بالجهاز: ${device.platformName}");

    try {
      await device.connect(timeout: const Duration(seconds: 15));
      connectedDevice = device;
      _isConnecting = false;
      notifyListeners();
      await speak("تم الاتصال بالجهاز بنجاح. النظام جاهز للعمل.");
      print("Connected to device: ${device.remoteId}");

      await _subscribeToDataCharacteristic(device);

    } on FlutterBluePlusException catch (e) {
      print("Connection failed: $e");
      await speak("فشل الاتصال بالجهاز. الرجاء المحاولة مرة أخرى.");
      _isConnecting = false;
      connectedDevice = null;
      notifyListeners();
    }
  }

  Future<void> disconnect() async {
    if (connectedDevice != null) {
      await _dataSubscription?.cancel();
      await connectedDevice!.disconnect();
      connectedDevice = null;
      _receivedDataMessage = 'لا توجد بيانات مستلمة بعد.';
      notifyListeners();
      await speak("تم قطع الاتصال بالجهاز بنجاح.");
      print("Disconnected.");
    }
  }

  Future<void> initSpeech() async {
    if (_speechToTextInitialized) return;
    try {
      _speechToTextInitialized = await _speechToText.initialize(
        onError: (e) => print('STT Error: $e'),
      );
      if (_speechToTextInitialized) {
        print('✅ SpeechToText Initialized.');
      } else {
        print('❌ SpeechToText failed to initialize.');
        await speak('عذراً، لا يمكن تهيئة خاصية التعرف الصوتي على هذا الجهاز.');
      }
    } catch (e) {
      print("Error initializing STT: $e");
    }
  }

  Future<void> speak(String text) async {
    _flutterTts.setCompletionHandler(() {
      _isListening = false;
      notifyListeners();
    });

    if (_speechToText.isListening) {
      await _speechToText.stop();
      _isListening = false;
    }

    await _flutterTts.stop();
    await _flutterTts.speak(text);
    notifyListeners();
  }

  void startListening({required Function(String) onResult}) async {
    if (!_speechToTextInitialized || _speechToText.isListening) return;

    _isListening = true;
    _lastWords = '';
    notifyListeners();

    _speechToText.listen(
      onResult: (result) {
        _lastWords = result.recognizedWords;
        notifyListeners();
        if (result.finalResult) {
          stopListening(shouldSpeakStop: false);
          onResult(_lastWords);
        }
      },
      localeId: userProfile?.localeCode ?? 'ar-SA',
    );
  }

  void stopListening({bool shouldSpeakStop = true}) {
    if (_speechToText.isListening) {
      _speechToText.stop();
      _isListening = false;
      notifyListeners();
      if (shouldSpeakStop) {
        speak('تم إيقاف التسجيل الصوتي.');
      }
    }
  }

  //  Gemini AI

  Future<void> getGeminiResponse(String prompt) async {
    if (_geminiApiKey.isEmpty || _model == null) {
      await speak('عفواً، خدمة المساعد الذكي غير متاحة بسبب مشكلة في مفتاح API.');
      return;
    }

    try {
      final response = await _model.generateContent([
        Content.text(prompt)
      ]);
      final geminiText = response.text ?? 'عذراً، لم أتلق رداً واضحاً من المساعد الذكي.';
      await speak(geminiText);
    } catch (e) {
      print("Gemini API Error: $e");
      await speak('حدث خطأ أثناء التواصل مع المساعد الذكي. الرجاء التأكد من اتصال الإنترنت.');
    }
  }


  //   (Data Handling)


  Future<void> _subscribeToDataCharacteristic(BluetoothDevice device) async {
    final characteristic = await _findServiceCharacteristic(
        device, SERVICE_UUID, DATA_CHAR_UUID);

    if (characteristic != null) {
      await characteristic.setNotifyValue(true);
      _dataSubscription = characteristic.value.listen((value) {
        if (value.isNotEmpty) {
          final command = utf8.decode(value);
          _handleReceivedData(command);
        }
      });
      print('Subscribed to data characteristic.');
    } else {
      print('Data characteristic not found!');
      await speak('عذراً، لم يتم العثور على قناة البيانات الرئيسية.');
    }
  }

  void _handleReceivedData(String command) {
    print('Received: $command');

    final spokenMessage = _mapCommandToMessage(command);
    speak(spokenMessage);

    _receivedDataMessage = spokenMessage;
    notifyListeners();
  }

  Future<void> sendMockData(String command) async {
    if (command.isNotEmpty) {
      _handleReceivedData(command);
    }
  }


  Future<void> sendGestureConfig(Map<String, ActionType> config) async {
    _gestureConfig = config;
    notifyListeners();

    if (connectedDevice == null) {
      await speak("الرجاء الاتصال بالجهاز الذكي أولاً لحفظ الإعدادات.");
      return;
    }

    final characteristic = await _findServiceCharacteristic(
        connectedDevice!, SERVICE_UUID, CONFIG_CHAR_UUID);

    if (characteristic != null) {
      try {
        final jsonString = jsonEncode(config.map((key, value) =>
            MapEntry(key, value.toString().split('.').last)));

        await characteristic.write(utf8.encode(jsonString), withoutResponse: true);
        await speak("تم إرسال إعدادات الإيماءات بنجاح إلى الجهاز.");
        print("Sent config: $jsonString");

      } catch (e) {
        await speak("فشل إرسال الإعدادات إلى الجهاز.");
        print("Failed to write characteristic: $e");
      }
    } else {
      await speak("عذراً، لم يتم العثور على قناة إرسال الإعدادات.");
    }
  }

  String _mapCommandToMessage(String command) {
    switch (command.toUpperCase()) {
      case 'OBSTACLE_FRONT':
        return 'عائق أمامي! توقف!';
      case 'OBSTACLE_LEFT':
        return 'عائق على اليسار. كن حذراً.';
      case 'GESTURE_SOS':
        return 'تم تفعيل إيماءة الاستغاثة. جاري إرسال نداء SOS.';
      case 'GESTURE_CALL':
        return 'تم تفعيل إيماءة الاتصال. جاري الاتصال برقم الطوارئ.';
      case 'BATTERY_LOW':
        return 'البطارية منخفضة. يرجى الشحن قريباً.';
      case 'SETTINGS_ACK':
        return 'تم تأكيد الإعدادات بنجاح.';
      default:
        return 'تم استلام أمر غير معروف: $command.';
    }
  }

  Future<BluetoothCharacteristic?> _findServiceCharacteristic(
      BluetoothDevice device, String serviceUuid, String charUuid) async {

    List<BluetoothService> services = await device.discoverServices();

    final candidates = services
        .where((s) => s.uuid.str.toLowerCase() == serviceUuid.toLowerCase())
        .toList();

    final customService = candidates.isNotEmpty ? candidates.first : null;

    if (customService != null) {
      final charCandidates = customService.characteristics
          .where((c) => c.uuid.str.toLowerCase() == charUuid.toLowerCase())
          .toList();

      return charCandidates.isNotEmpty ? charCandidates.first : null;
    }

    return null;
  }
}