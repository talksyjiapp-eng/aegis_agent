import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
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
      title: 'Aegis Loyal Assistant',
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

class _SwarmCommandCenterState extends State<SwarmCommandCenter> with TickerProviderStateMixin {
  final AegisSwarmEngine _swarm = AegisSwarmEngine();
  final TextEditingController _inputCtrl = TextEditingController();
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  final List<Map<String, dynamic>> _feed = [];

  bool _isListening = false;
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
      setState(() => _isBlinking = true);
      await Future.delayed(const Duration(milliseconds: 140));
      if (mounted) setState(() => _isBlinking = false);
    });

    _initVoice();
    _checkOrb();
  }

  Future<void> _checkOrb() async {
    final active = await _swarm.isAccessibilityActive();
    if (mounted) setState(() => _orbActive = active);
  }

  Future<void> _initVoice() async {
    await Permission.microphone.request();
    await _tts.setLanguage("hi-IN");
    await _tts.awaitSpeakCompletion(true);
    try {
      final voices = await _tts.getVoices;
      if (voices is List) {
        for (final v in voices) {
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
    if (_isListening) return const Color(0xFFFF2A85);
    if (_isBusy) return const Color(0xFFA855F7);
    if (_currentMood == 'CARING') return const Color(0xFFF59E0B);
    if (_currentMood == 'HAPPY') return const Color(0xFF10B981);
    return const Color(0xFF00F0FF);
  }

  Future<void> _speakWithRealEmotion(String text, String mood) async {
    if (!_voiceEnabled) return;
    if (mounted) setState(() => _isSpeaking = true);

    final sentences = text.split(RegExp(r'(?<=[.!?।])\s+'));
    for (final s in sentences) {
      final clean = s.trim();
      if (clean.isEmpty) continue;
      if (mood == 'caring') {
        await _tts.setPitch(0.88);
        await _tts.setSpeechRate(0.43);
      } else if (mood == 'happy') {
        await _tts.setPitch(1.16);
        await _tts.setSpeechRate(0.54);
      } else if (mood == 'loyal_calm') {
        await _tts.setPitch(0.94);
        await _tts.setSpeechRate(0.46);
      } else {
        await _tts.setPitch(clean.endsWith('?') ? 1.12 : 1.04);
        await _tts.setSpeechRate(0.49);
      }
      await _tts.speak(clean);
      await Future.delayed(const Duration(milliseconds: 160));
    }

    if (mounted) setState(() => _isSpeaking = false);
  }

  Future<void> _listenVoice() async {
    await _tts.stop();
    if (mounted) setState(() => _isSpeaking = false);

    if (_isListening) {
      await _speech.stop();
      setState(() => _isListening = false);
      return;
    }
    final status = await Permission.microphone.request();
    if (!status.isGranted) return;

    final available = await _speech.initialize(
      onError: (_) => setState(() => _isListening = false),
      onStatus: (s) {
        if (s == 'done' || s == 'notListening') {
          if (mounted) setState(() => _isListening = false);
        }
      },
    );

    if (available) {
      setState(() => _isListening = true);
      await _speech.listen(
        listenOptions: SpeechListenOptions(localeId: "hi_IN"),
        onResult: (res) {
          setState(() => _inputCtrl.text = res.recognizedWords);
          if (res.finalResult) {
            setState(() => _isListening = false);
            _dispatchToSwarm(res.recognizedWords);
          }
        },
      );
    }
  }

  Future<void> _dispatchToSwarm([String? voiceText]) async {
    final query = (voiceText ?? _inputCtrl.text).trim();
    if (query.isEmpty || _isBusy) return;
    _inputCtrl.clear();
    await _tts.stop();

    setState(() {
      _isSpeaking = false;
      _feed.add({'type': 'user', 'text': query});
      _isBusy = true;
    });

    final result = await _swarm.runMultiAgentSwarm(query, (AgentStepLog step) {
      if (!mounted) return;
      setState(() {
        _feed.add({
          'type': 'agent_talk',
          'from': step.fromAgent,
          'to': step.toAgent,
          'text': step.message,
        });
      });
    });

    final finalReply = result['finalAnswer'].toString();
    final detectedMood = result['mood']?.toString() ?? 'devoted';
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _currentMood = detectedMood.toUpperCase();
      _feed.add({'type': 'final', 'text': finalReply});
    });

    await _speakWithRealEmotion(finalReply, detectedMood);
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _corePulseCtrl.dispose();
    _voiceWaveCtrl.dispose();
    _speech.stop();
    _tts.stop();
    _inputCtrl.dispose();
    super.dispose();
  }

  Widget _buildHolographicAvatar() {
    final coreColor = _getCoreColor();
    final statusLabel = _isListening
        ? "JI BOSS, SUN RAHI HUN..."
        : _isBusy
            ? "BOSS KA KAAM HO RAHA HAI..."
            : _isSpeaking
                ? "BOL RAHI HUN BOSS..."
                : "READY FOR YOU, BOSS • $_currentMood";

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        gradient: RadialGradient(
          colors: [
            coreColor.withValues(alpha: 0.24),
            const Color(0xFF060913),
          ],
          radius: 0.85,
        ),
        border: Border(
          bottom: BorderSide(color: coreColor.withValues(alpha: 0.35), width: 1),
        ),
      ),
      child: Column(
        children: [
          AnimatedBuilder(
            animation: Listenable.merge([_corePulseCtrl, _voiceWaveCtrl]),
            builder: (context, _) {
              final angle = _corePulseCtrl.value * 2 * pi;
              final speakAmp = _isSpeaking
                  ? (0.7 + 0.5 * _voiceWaveCtrl.value)
                  : (_isListening ? 0.9 : 0.35);

              return SizedBox(
                width: 118,
                height: 118,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Transform.rotate(
                      angle: angle,
                      child: Container(
                        width: 112,
                        height: 112,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: coreColor.withValues(alpha: 0.5),
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: coreColor.withValues(alpha: _isSpeaking ? 0.5 : 0.22),
                              blurRadius: _isSpeaking ? 26 : 12,
                              spreadRadius: _isSpeaking ? 4 : 1,
                            ),
                          ],
                        ),
                      ),
                    ),
                    Transform.rotate(
                      angle: -angle * 1.5,
                      child: Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.28),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF0B1222),
                        border: Border.all(color: coreColor, width: 2.5),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 90),
                                width: 11,
                                height: _isBlinking ? 1.5 : (_isSpeaking ? 7 : 5),
                                decoration: BoxDecoration(
                                  color: coreColor,
                                  borderRadius: BorderRadius.circular(4),
                                  boxShadow: [BoxShadow(color: coreColor, blurRadius: 6)],
                                ),
                              ),
                              const SizedBox(width: 14),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 90),
                                width: 11,
                                height: _isBlinking ? 1.5 : (_isSpeaking ? 7 : 5),
                                decoration: BoxDecoration(
                                  color: coreColor,
                                  borderRadius: BorderRadius.circular(4),
                                  boxShadow: [BoxShadow(color: coreColor, blurRadius: 6)],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(5, (idx) {
                              final factor = (idx == 2)
                                  ? 1.0
                                  : (idx == 1 || idx == 3)
                                      ? 0.7
                                      : 0.4;
                              final barHeight = 3.0 + (16.0 * speakAmp * factor * (idx.isEven ? _voiceWaveCtrl.value : (1 - _voiceWaveCtrl.value) + 0.3));
                              return Container(
                                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                                width: 3.5,
                                height: barHeight.clamp(3.0, 20.0),
                                decoration: BoxDecoration(
                                  color: coreColor,
                                  borderRadius: BorderRadius.circular(3),
                                ),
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
          const SizedBox(height: 6),
          Text(
            statusLabel,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.3,
              color: coreColor,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B1120),
        title: const Text('AEGIS // BOSS LOYAL AI', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF00F0FF))),
        actions: [
          IconButton(
            icon: Icon(Icons.accessibility_new, color: _orbActive ? Colors.greenAccent : Colors.orangeAccent),
            onPressed: () async {
              await _swarm.openAccessibilitySettings();
              await Future.delayed(const Duration(seconds: 2));
              _checkOrb();
            },
          ),
          IconButton(
            icon: Icon(_voiceEnabled ? Icons.volume_up : Icons.volume_off, color: const Color(0xFF00F0FF)),
            onPressed: () {
              if (_voiceEnabled) {
                _tts.stop();
                setState(() => _isSpeaking = false);
              }
              setState(() => _voiceEnabled = !_voiceEnabled);
            },
          ),
        ],
      ),
      body: Column(
        children: [
          _buildHolographicAvatar(),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              children: [
                ActionChip(
                  label: Text(_orbActive ? "Corner Orb ON ✅" : "Enable Corner Orb ⚡"),
                  onPressed: () async {
                    await _swarm.openAccessibilitySettings();
                    await Future.delayed(const Duration(seconds: 2));
                    _checkOrb();
                  },
                ),
                const SizedBox(width: 8),
                ActionChip(
                  label: const Text("Screen Dekho 👁️"),
                  onPressed: () => _dispatchToSwarm("Boss ki screen par abhi kya hai dekho"),
                ),
                const SizedBox(width: 8),
                ActionChip(
                  label: const Text("System & Termux"),
                  onPressed: () => _dispatchToSwarm("Phone status check karo aur Termux me gitleaks detect chalao"),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _feed.length,
              itemBuilder: (context, i) {
                final item = _feed[i];
                final type = item['type'];

                if (type == 'agent_talk') {
                  return Container(
                    margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF8B5CF6).withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.favorite, size: 15, color: Color(0xFFA78BFA)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "${item['from']} -> ${item['to']}",
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFA78BFA), fontFamily: 'monospace'),
                              ),
                              const SizedBox(height: 2),
                              Text(item['text'].toString(), style: const TextStyle(fontSize: 12, color: Colors.white70)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final isUser = type == 'user';
                return Align(
                  alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    padding: const EdgeInsets.all(12),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.86),
                    decoration: BoxDecoration(
                      color: isUser ? const Color(0xFF1E293B) : const Color(0xFF131C31),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: isUser ? Colors.white24 : const Color(0xFF00F0FF).withValues(alpha: 0.5)),
                    ),
                    child: Text(item['text']?.toString() ?? '', style: const TextStyle(fontSize: 15, height: 1.4)),
                  ),
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            color: const Color(0xFF0B1120),
            child: Row(
              children: [
                IconButton(
                  icon: Icon(_isListening ? Icons.mic : Icons.mic_none, color: _isListening ? Colors.redAccent : const Color(0xFF00F0FF)),
                  onPressed: _listenVoice,
                ),
                Expanded(
                  child: TextField(
                    controller: _inputCtrl,
                    decoration: const InputDecoration(hintText: 'Hukm dijiye Boss...', border: InputBorder.none),
                    onSubmitted: (_) => _dispatchToSwarm(),
                  ),
                ),
                IconButton(icon: const Icon(Icons.send, color: Color(0xFF00F0FF)), onPressed: () => _dispatchToSwarm()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
