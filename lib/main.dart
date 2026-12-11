import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'agent_tools.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AegisSwarmApp());
}

class AegisSwarmApp extends StatelessWidget {
  const AegisSwarmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Aegis 10-Agent Swarm OS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF060913),
        colorScheme: const ColorScheme.dark(primary: Color(0xFF00F0FF), secondary: Color(0xFF8B5CF6)),
      ),
      home: const SwarmCommandCenter(),
    );
  }
}

class SwarmCommandCenter extends StatefulWidget {
  const SwarmCommandCenter({super.key});
  @override
  State<SwarmCommandCenter> createState() => _SwarmCommandCenterState();
}

class _SwarmCommandCenterState extends State<SwarmCommandCenter> with TickerProviderStateMixin, WidgetsBindingObserver {
  final AegisSwarmEngine _swarm = AegisSwarmEngine();
  final TextEditingController _inputCtrl = TextEditingController();
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  final ImagePicker _picker = ImagePicker();

  List> _sessions = [];
  int _activeIdx = 0;

  String _activeSkin = "WAR-ROOM";
  String? _selectedImagePath;
  bool _isListening = false;
  bool _inCall = false;
  int _callSeconds = 0;
  Timer? _callDurationTimer;
  Timer? _callWatchdogTimer;

  bool _isBusy = false;
  bool _isSpeaking = false;
  bool _isBlinking = false;
  bool _voiceEnabled = true;
  bool _orbActive = false;
  String _currentMood = "DEVOTED";

  late AnimationController _corePulseCtrl;
  late AnimationController _voiceWaveCtrl;
  Timer? _blinkTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _corePulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();

    _voiceWaveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 210),
    )..repeat(reverse: true);

    _blinkTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      if (!mounted) return;
      setState(() { _isBlinking = true; });
      await Future.delayed(const Duration(milliseconds: 140));
      if (mounted) setState(() { _isBlinking = false; });
    });

    _loadSessions();
    _initVoice();
    _checkOrb();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      if (_isBusy || _inCall) {
        await _swarm.setGoalOrbState(true, skin: _inCall ? "LIVE CALL" : _activeSkin);
      }
    } else if (state == AppLifecycleState.resumed) {
      await _checkOrb();
      final quickScan = await _swarm.consumeQuickScan();
      if (quickScan && !_isBusy) {
        _dispatchToSwarm("Pichhli screen ko poori 10-agent team ke saath scan karke samjhao aur agla step batao");
      }
    }
  }

  Future<void> _loadSessions() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('aegis_chat_sessions');
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        if (decoded.isNotEmpty) {
          setState(() {
            _sessions = decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
            _activeIdx = 0;
          });
          return;
        }
      } catch (_) {}
    }
    _createNewChat(save: false);
  }

  Future<void> _saveSessions() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('aegis_chat_sessions', jsonEncode(_sessions));
  }

  void _createNewChat({bool save = true}) {
    final nextNum = _sessions.isEmpty
        ? 1
        : (_sessions.map((s) => (s['number'] as int? ?? 1)).reduce(max) + 1);
    setState(() {
      _sessions.insert(0, {
        'number': nextNum,
        'title': 'Target #$nextNum - Naya Kaam',
        'messages': >[],
      });
      _activeIdx = 0;
      _selectedImagePath = null;
    });
    if (save) _saveSessions();
  }

  List<dynamic> get _currentFeed {
    if (_sessions.isEmpty) return [];
    return (_sessions[_activeIdx]['messages'] as List<dynamic>);
  }

  String get _currentChatTitle {
    if (_sessions.isEmpty) return "Target #1";
    return _sessions[_activeIdx]['title']?.toString() ?? "Target #1";
  }

  void _autoTitleChat(String firstTask) {
    if (_sessions.isEmpty) return;
    final num = _sessions[_activeIdx]['number'] ?? 1;
    final shortTask = firstTask.length > 26 ? "${firstTask.substring(0, 26)}..." : firstTask;
    _sessions[_activeIdx]['title'] = "Target #$num - $shortTask";
  }

  Future<void> _pickImage() async {
    final XFile? file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (file != null && mounted) {
      setState(() { _selectedImagePath = file.path; });
    }
  }

  Future<void> _checkOrb() async {
    final active = await _swarm.isAccessibilityActive();
    if (mounted) setState(() { _orbActive = active; });
  }

  Future<void> _initVoice() async {
    await Permission.microphone.request();
    await _tts.setLanguage("hi-IN");
    await _tts.awaitSpeakCompletion(true);
    try {
      final voices = await _tts.getVoices;
      if (voices is List) {
        for (final v in voices) {
          if (v is! Map) continue;
          final name = v.toString().toLowerCase();
          if (name.contains('hi-in') && (name.contains('network') || name.contains('wavenet') || name.contains('neural'))) {
            await _tts.setVoice({"name": v["name"].toString(), "locale": v["locale"].toString()});
            break;
          }
        }
      }
    } catch (_) {}
  }

  Color _getCoreColor() {
    if (_inCall) return const Color(0xFF10B981);
    if (_isListening) return const Color(0xFFFF2A85);
    if (_isBusy) return const Color(0xFFA855F7);
    if (_activeSkin == 'CYBER') return const Color(0xFFEF4444);
    if (_activeSkin == 'CODE') return const Color(0xFFF59E0B);
    if (_activeSkin == 'SHIZUKU') return const Color(0xFFEC4899);
    if (_activeSkin == 'SCREEN') return const Color(0xFF10B981);
    if (_activeSkin == 'RESEARCH') return const Color(0xFF38BDF8);
    if (_currentMood == 'CARING') return const Color(0xFFF59E0B);
    return const Color(0xFF00F0FF);
  }

  String _formatCallTimer(int totalSec) {
    final m = (totalSec ~/ 60).toString().padLeft(2, '0');
    final s = (totalSec % 60).toString().padLeft(2, '0');
    return "$m:$s";
  }

  Future<void> _toggleLiveCall() async {
    if (_inCall) {
      _callDurationTimer?.cancel();
      _callWatchdogTimer?.cancel();
      await _speech.stop();
      await _tts.stop();
      if (mounted) {
        setState(() {
          _inCall = false;
          _isListening = false;
          _isSpeaking = false;
          _callSeconds = 0;
        });
      }
      await _swarm.setOrbState('IDLE', agent: _activeSkin);
      return;
    }

    final micStatus = await Permission.microphone.request();
    if (!micStatus.isGranted) return;

    setState(() {
      _inCall = true;
      _voiceEnabled = true;
      _callSeconds = 0;
    });

    _callDurationTimer?.cancel();
    _callDurationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _inCall) {
        setState(() { _callSeconds++; });
      }
    });

    _callWatchdogTimer?.cancel();
    _callWatchdogTimer = Timer.periodic(const Duration(milliseconds: 900), (_) {
      if (mounted && _inCall && !_isListening) {
        _startContinuousCallMic();
      }
    });

    await _swarm.setOrbState('LISTENING', agent: 'LIVE CALL');
    await _speakWithRealEmotion("Ji Boss, call connect ho gayi hai. Main lagatar sun rahi hun, bataiye kya karna hai?", "happy");
    _startContinuousCallMic();
  }

  Future<void> _startContinuousCallMic() async {
    if (!_inCall || _isListening) return;

    final available = await _speech.initialize(
      onError: (_) {
        if (mounted) setState(() { _isListening = false; });
      },
      onStatus: (s) {
        if (s == 'done' || s == 'notListening') {
          if (mounted) setState(() { _isListening = false; });
        }
      },
    );

    if (available && _inCall) {
      setState(() { _isListening = true; });
      await _swarm.setOrbState('LISTENING', agent: 'CALL: SUN RAHI');
      await _speech.listen(
        localeId: "hi_IN",
        listenFor: const Duration(seconds: 60),
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
        onResult: (res) async {
          final words = res.recognizedWords.trim();
          if (words.isEmpty) return;

          if (_isSpeaking) {
            await _tts.stop();
            if (mounted) setState(() { _isSpeaking = false; });
          }

          if (mounted) setState(() { _inputCtrl.text = words; });

          if (res.finalResult) {
            if (mounted) setState(() { _isListening = false; });
            if (_isBusy) {
              _swarm.steerActiveRun(words);
              if (mounted) {
                setState(() {
                  _currentFeed.add({'type': 'user', 'text': "[Live Call Update] $words"});
                });
              }
              _inputCtrl.clear();
            } else {
              _dispatchToSwarm(words);
            }
          }
        },
      );
    }
  }

  String _cleanForSpeech(String raw) {
    return raw
        .replaceAll(RegExp(r'[*#_`~|<>{}\[\]()\\/]'), ' ')
        .replaceAll(RegExp(r'[^\u0900-\u097Fa-zA-Z0-9\s.,!?-]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<void> _speakWithRealEmotion(String text, String mood) async {
    if (!_voiceEnabled || text.trim().isEmpty) return;
    final spokenText = _cleanForSpeech(text);
    if (spokenText.isEmpty) return;

    if (mounted) setState(() { _isSpeaking = true; });
    await _swarm.setOrbState('SPEAKING', agent: _inCall ? 'CALL: BOL RAHI' : 'BOL RAHI HUN');

    final sentences = spokenText.split(RegExp(r'(?<=[.!?])\s+'));
    for (final s in sentences) {
      if (!_isSpeaking && _inCall) break;
      final clean = s.trim();
      if (clean.isEmpty) continue;
      if (mood == 'caring') {
        await _tts.setPitch(0.88);
        await _tts.setSpeechRate(0.45);
      } else if (mood == 'happy') {
        await _tts.setPitch(1.16);
        await _tts.setSpeechRate(0.55);
      } else {
        await _tts.setPitch(clean.endsWith('?') ? 1.12 : 1.04);
        await _tts.setSpeechRate(0.52);
      }
      await _tts.speak(clean);
      await Future.delayed(const Duration(milliseconds: 110));
    }

    if (mounted) setState(() { _isSpeaking = false; });
    await _swarm.setOrbState(_inCall ? 'LISTENING' : 'IDLE', agent: _inCall ? 'CALL: SUN RAHI' : _activeSkin);

    if (_inCall && mounted && !_isListening) {
      _startContinuousCallMic();
    }
  }

  Future<void> _listenSingleMic() async {
    if (_inCall) {
      await _toggleLiveCall();
      return;
    }
    await _tts.stop();
    if (mounted) setState(() { _isSpeaking = false; });

    if (_isListening) {
      await _speech.stop();
      setState(() { _isListening = false; });
      await _swarm.setOrbState('IDLE', agent: _activeSkin);
      return;
    }
    final status = await Permission.microphone.request();
    if (!status.isGranted) return;

    final available = await _speech.initialize(
      onError: (_) {
        if (mounted) setState(() { _isListening = false; });
      },
      onStatus: (s) {
        if (s == 'done' || s == 'notListening') {
          if (mounted) setState(() { _isListening = false; });
        }
      },
    );

    if (available) {
      setState(() { _isListening = true; });
      await _swarm.setOrbState('LISTENING', agent: 'SUN RAHI HUN');
      await _speech.listen(
        localeId: "hi_IN",
        onResult: (res) {
          setState(() { _inputCtrl.text = res.recognizedWords; });
          if (res.finalResult) {
            setState(() { _isListening = false; });
            _dispatchToSwarm(res.recognizedWords);
          }
        },
      );
    }
  }

  Future<void> _runDirectTool(String label, String toolName, String target) async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _currentFeed.add({'type': 'user', 'text': "Quick Tool: $label"});
    });
    await _swarm.setOrbState('WORKING', agent: label);
    final res = await _swarm.callTermuxArsenalHub(toolName, target);
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _currentFeed.add({'type': 'final', 'text': res});
    });
    await _swarm.setOrbState(_inCall ? 'LISTENING' : 'IDLE', agent: _activeSkin);
    await _saveSessions();
  }

  Future<void> _dispatchToSwarm([String? voiceText]) async {
    final query = (voiceText ?? _inputCtrl.text).trim();
    final imgPath = _selectedImagePath;
    if ((query.isEmpty && imgPath == null) || _isBusy) return;

    _inputCtrl.clear();
    await _tts.stop();

    if (_currentFeed.isEmpty) {
      _autoTitleChat(query.isNotEmpty ? query : "Photo Analysis");
    }

    setState(() {
      _isSpeaking = false;
      _selectedImagePath = null;
      _currentFeed.add({
        'type': 'user',
        'text': query.isEmpty ? "[Photo bheji hai]" : query,
        'imagePath': imgPath,
      });
      _isBusy = true;
    });
    await _saveSessions();

    final result = await _swarm.runMultiAgentSwarm(
      query,
      (AgentStepLog step) {
        if (!mounted) return;
        setState(() {
          _currentFeed.add({
            'type': 'agent_talk',
            'from': step.fromAgent,
            'to': step.toAgent,
            'text': step.message,
          });
        });
      },
      imagePath: imgPath,
      activeSkin: _activeSkin,
      onLiveSpeak: (String liveMsg) async {
        if (_voiceEnabled && liveMsg.isNotEmpty) {
          await _speakWithRealEmotion(liveMsg, 'devoted');
        }
      },
    );

    final finalReply = result['finalAnswer'].toString();
    final detectedMood = result['mood']?.toString() ?? 'devoted';
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _currentMood = detectedMood.toUpperCase();
      _currentFeed.add({'type': 'final', 'text': finalReply});
    });
    await _saveSessions();

    await _speakWithRealEmotion(finalReply, detectedMood);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _blinkTimer?.cancel();
    _callDurationTimer?.cancel();
    _callWatchdogTimer?.cancel();
    _corePulseCtrl.dispose();
    _voiceWaveCtrl.dispose();
    _speech.stop();
    _tts.stop();
    _inputCtrl.dispose();
    super.dispose();
  }

  Widget _buildSkinButton(String skinId, String label, IconData icon, Color color) {
    final selected = _activeSkin == skinId;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        avatar: Icon(icon, size: 15, color: selected ? Colors.black : color),
        label: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: selected ? Colors.black : Colors.white)),
        selected: selected,
        selectedColor: color,
        backgroundColor: const Color(0xFF111827),
        onSelected: (_) async {
          setState(() { _activeSkin = skinId; });
          await _swarm.setOrbState(_inCall ? 'LISTENING' : 'IDLE', agent: skinId);
        },
      ),
    );
  }

  Widget _buildHolographicAvatar() {
    final coreColor = _getCoreColor();
    final timerStr = _formatCallTimer(_callSeconds);
    final speakStatus = _isSpeaking ? 'BOL RAHI HUN (BOL KAR ROKEIN)' : 'MIC ON - SUN RAHI HUN...';
    final statusLabel = _inCall
        ? "LIVE CALL ($timerStr) - $speakStatus"
        : _isBusy
            ? "[$_activeSkin] CONTINUOUS AUTONOMOUS MODE..."
            : _isListening
                ? "JI BOSS, SUN RAHI HUN..."
                : _isSpeaking
                    ? "BOL RAHI HUN BOSS..."
                    : "SKIN: $_activeSkin | $_currentChatTitle";

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        gradient: RadialGradient(
          colors: [coreColor.withOpacity(0.24), const Color(0xFF060913)],
          radius: 0.85,
        ),
        border: Border(bottom: BorderSide(color: coreColor.withOpacity(0.35), width: 1)),
      ),
      child: Column(
        children: [
          AnimatedBuilder(
            animation: Listenable.merge([_corePulseCtrl, _voiceWaveCtrl]),
            builder: (context, _) {
              final angle = _corePulseCtrl.value * 2 * pi;
              final speakAmp = _isSpeaking
                  ? (0.7 + 0.5 * _voiceWaveCtrl.value)
                  : (_isListening || _inCall ? 0.9 : 0.35);

              return SizedBox(
                width: 84,
                height: 84,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Transform.rotate(
                      angle: angle,
                      child: Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: coreColor.withOpacity(0.55), width: 2),
                        ),
                      ),
                    ),
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF0B1222),
                        border: Border.all(color: coreColor, width: 2.2),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 90),
                                width: 8,
                                height: _isBlinking ? 1.5 : (_isSpeaking ? 5.5 : 4.0),
                                decoration: BoxDecoration(color: coreColor, borderRadius: BorderRadius.circular(4)),
                              ),
                              const SizedBox(width: 11),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 90),
                                width: 8,
                                height: _isBlinking ? 1.5 : (_isSpeaking ? 5.5 : 4.0),
                                decoration: BoxDecoration(color: coreColor, borderRadius: BorderRadius.circular(4)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 7),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(5, (idx) {
                              final factor = (idx == 2) ? 1.0 : (idx == 1 || idx == 3) ? 0.7 : 0.4;
                              final barHeight = 3.0 + (12.0 * speakAmp * factor * (idx.isEven ? _voiceWaveCtrl.value : (1 - _voiceWaveCtrl.value) + 0.3));
                              return Container(
                                margin: const EdgeInsets.symmetric(horizontal: 1.2),
                                width: 2.8,
                                height: barHeight.clamp(3.0, 15.0),
                                decoration: BoxDecoration(color: coreColor, borderRadius: BorderRadius.circular(3)),
                              );
                            }),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 3),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              statusLabel,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.8, color: coreColor, fontFamily: 'monospace'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final timerStr = _formatCallTimer(_callSeconds);
    return Scaffold(
      drawer: Drawer(
        backgroundColor: const Color(0xFF0B1120),
        child: SafeArea(
          child: Column(
            children: [
              ListTile(
                title: const Text("BOSS TARGET CHATS", style: TextStyle(color: Color(0xFF00F0FF), fontWeight: FontWeight.bold)),
                trailing: IconButton(
                  icon: const Icon(Icons.add_circle, color: Color(0xFF00F0FF)),
                  onPressed: () {
                    _createNewChat();
                    Navigator.pop(context);
                  },
                ),
              ),
              const Divider(color: Colors.white12),
              Expanded(
                child: ListView.builder(
                  itemCount: _sessions.length,
                  itemBuilder: (context, idx) {
                    final s = _sessions[idx];
                    final selected = idx == _activeIdx;
                    return ListTile(
                      selected: selected,
                      selectedTileColor: const Color(0xFF1E293B),
                      leading: CircleAvatar(
                        radius: 14,
                        backgroundColor: const Color(0xFF00F0FF).withOpacity(0.2),
                        child: Text("#${s['number']}", style: const TextStyle(fontSize: 11, color: Color(0xFF00F0FF))),
                      ),
                      title: Text(s['title']?.toString() ?? 'Target', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                      onTap: () {
                        setState(() { _activeIdx = idx; });
                        Navigator.pop(context);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B1120),
        title: Text(_currentChatTitle, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF00F0FF))),
        actions: [
          IconButton(
            tooltip: _inCall ? "End Live Call" : "Start Live Call",
            icon: Icon(_inCall ? Icons.call_end : Icons.call, color: _inCall ? Colors.redAccent : Colors.greenAccent),
            onPressed: _toggleLiveCall,
          ),
          if (_isBusy)
            IconButton(
              tooltip: "Stop Autonomous Loop",
              icon: const Icon(Icons.stop_circle, color: Colors.redAccent),
              onPressed: () async {
                _swarm.requestAbortRun();
                await _swarm.setGoalOrbState(false);
                if (mounted) setState(() { _isBusy = false; });
              },
            ),
          IconButton(
            tooltip: "New Target Chat",
            icon: const Icon(Icons.add_comment_outlined, color: Color(0xFF00F0FF)),
            onPressed: () { _createNewChat(); },
          ),
          IconButton(
            icon: Icon(Icons.accessibility_new, color: _orbActive ? Colors.greenAccent : Colors.orangeAccent),
            onPressed: () async {
              await _swarm.openAccessibilitySettings();
              await Future.delayed(const Duration(seconds: 2));
              _checkOrb();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          _buildHolographicAvatar(),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 2),
            child: Row(
              children: [
                _buildSkinButton("WAR-ROOM", "10-Agent Swarm", Icons.hub, const Color(0xFF00F0FF)),
                _buildSkinButton("SCREEN", "Screen Pilot", Icons.touch_app, const Color(0xFF10B981)),
                _buildSkinButton("SHIZUKU", "Shizuku OS", Icons.terminal, const Color(0xFFEC4899)),
                _buildSkinButton("CODE", "Code Surgeon", Icons.code, const Color(0xFFF59E0B)),
                _buildSkinButton("CYBER", "Cyber Audit", Icons.security, const Color(0xFFEF4444)),
                _buildSkinButton("RESEARCH", "Deep Research", Icons.travel_explore, const Color(0xFF38BDF8)),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(10, 2, 10, 4),
            child: Row(
              children: [
                ActionChip(
                  backgroundColor: _inCall ? Colors.red.withOpacity(0.35) : Colors.green.withOpacity(0.25),
                  avatar: Icon(_inCall ? Icons.call_end : Icons.call, size: 15, color: _inCall ? Colors.redAccent : Colors.greenAccent),
                  label: Text(
                    _inCall ? "End Call ($timerStr)" : "Start Live Call",
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                  onPressed: _toggleLiveCall,
                ),
                const SizedBox(width: 6),
                ActionChip(
                  label: Text(_orbActive ? "Orb ON" : "Enable Orb", style: const TextStyle(fontSize: 11)),
                  onPressed: () async {
                    await _swarm.openAccessibilitySettings();
                    await Future.delayed(const Duration(seconds: 2));
                    _checkOrb();
                  },
                ),
                const SizedBox(width: 6),
                ActionChip(
                  label: const Text("Hub Status", style: TextStyle(fontSize: 11)),
                  onPressed: () { _runDirectTool("Arsenal Health", "arsenal_health", ""); },
                ),
                const SizedBox(width: 6),
                ActionChip(
                  label: const Text("Code Audit", style: TextStyle(fontSize: 11)),
                  onPressed: () { _runDirectTool("CodeSurgeon", "code_audit", "~/aegis_agent"); },
                ),
                const SizedBox(width: 6),
                ActionChip(
                  label: const Text("Secret Scan", style: TextStyle(fontSize: 11)),
                  onPressed: () { _runDirectTool("SecretGuard", "gitleaks_audit", "~/aegis_agent"); },
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _currentFeed.length,
              itemBuilder: (context, i) {
                final item = _currentFeed[i] as Map;
                final type = item['type'];

                if (type == 'agent_talk') {
                  return Container(
                    margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF8B5CF6).withOpacity(0.45)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("${item['from']} -> ${item['to']}", style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFA78BFA), fontFamily: 'monospace')),
                        const SizedBox(height: 2),
                        SelectableText(item['text'].toString(), style: const TextStyle(fontSize: 12, color: Colors.white70)),
                      ],
                    ),
                  );
                }

                final isUser = type == 'user';
                final msgText = item['text']?.toString() ?? '';
                final imgPath = item['imagePath']?.toString();

                return Align(
                  alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    padding: const EdgeInsets.all(12),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.86),
                    decoration: BoxDecoration(
                      color: isUser ? const Color(0xFF1E293B) : const Color(0xFF131C31),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: isUser ? Colors.white24 : const Color(0xFF00F0FF).withOpacity(0.5)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (imgPath != null && imgPath.isNotEmpty && File(imgPath).existsSync())
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.file(File(imgPath), height: 160, width: double.infinity, fit: BoxFit.cover),
                            ),
                          ),
                        if (msgText.isNotEmpty)
                          SelectableText(msgText, style: const TextStyle(fontSize: 15, height: 1.4)),
                        if (!isUser && msgText.isNotEmpty)
                          Align(
                            alignment: Alignment.centerRight,
                            child: InkWell(
                              onTap: () async {
                                await _swarm.copyText(msgText);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text("Text Copy ho gaya Boss!"), duration: Duration(seconds: 1)),
                                  );
                                }
                              },
                              child: const Padding(
                                padding: EdgeInsets.only(top: 6),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.copy, size: 14, color: Color(0xFF00F0FF)),
                                    SizedBox(width: 4),
                                    Text("Copy", style: TextStyle(fontSize: 11, color: Color(0xFF00F0FF))),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          if (_selectedImagePath != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: const Color(0xFF111827),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.file(File(_selectedImagePath!), width: 44, height: 44, fit: BoxFit.cover),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(child: Text("Image ready hai Boss, sawal likhein ya Send dabayein", style: TextStyle(fontSize: 12, color: Colors.cyanAccent))),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18, color: Colors.redAccent),
                    onPressed: () { setState(() { _selectedImagePath = null; }); },
                  ),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            color: const Color(0xFF0B1120),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.image_outlined, color: Color(0xFF00F0FF)),
                  onPressed: _pickImage,
                ),
                IconButton(
                  icon: Icon(_isListening ? Icons.mic : Icons.mic_none, color: _isListening ? Colors.redAccent : const Color(0xFF00F0FF)),
                  onPressed: _listenSingleMic,
                ),
                Expanded(
                  child: TextField(
                    controller: _inputCtrl,
                    decoration: InputDecoration(
                      hintText: _inCall ? 'Call Active - Bolte rahiye ya likhein...' : '[$_activeSkin] Target bhejein Boss...',
                      border: InputBorder.none,
                    ),
                    onSubmitted: (_) { _dispatchToSwarm(); },
                  ),
                ),
                IconButton(icon: const Icon(Icons.send, color: Color(0xFF00F0FF)), onPressed: () { _dispatchToSwarm(); }),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
