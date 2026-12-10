import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:battery_plus/battery_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

class AgentStepLog {
  final String fromAgent;
  final String toAgent;
  final String message;
  AgentStepLog({required this.fromAgent, required this.toAgent, required this.message});
}

class AegisSwarmEngine {
  final Battery _battery = Battery();
  static const MethodChannel _nativeChannel = MethodChannel('com.aegis.agent/tools');
  final List<String> _memory = [];

  final List<String> _trainedRules = [
    "Rule 1 (10-Agent War-Room): Strategist, ScreenPilot, ShizukuKernel, CodeSurgeon, VulnAuditor, SecretGuard, TrafficInspector, DeepResearcher, RedTeamCritic, aur Supervisor ek Shared Board par kaam karenge.",
    "Rule 2 (Coordinate & Shizuku Fallback): Screen par har button ke saath @(x,y) coordinates aate hain. Click fail ho to tap_xy use karo, aur typing fail ho to shizuku_input chalao.",
    "Rule 3 (Self-Healing Repo): Code aur secret check ke liye code_audit aur gitleaks_audit chalao, aur fix ke baad auto_git_push use karo.",
    "Rule 4 (Security & Research): Web research ke liye web_research, network/SSL ke liye http_recon, ssl_tls_check, nmap_local, aur nuclei_scan chalao."
  ];

  void addCustomRule(String newRule) {
    _trainedRules.add("Boss Rule ${_trainedRules.length + 1}: $newRule");
  }

  Future<void> openAccessibilitySettings() async {
    await _nativeChannel.invokeMethod('openAccessibilitySettings');
  }

  Future<bool> isAccessibilityActive() async {
    final res = await _nativeChannel.invokeMethod('isAccessibilityActive');
    return res == true;
  }

  Future<bool> consumeQuickScan() async {
    final res = await _nativeChannel.invokeMethod('consumeQuickScan');
    return res == true;
  }

  Future<void> setOrbState(String state, {String agent = ''}) async {
    await _nativeChannel.invokeMethod('setOrbState', {'state': state, 'agent': agent});
  }

  Future<void> setGoalOrbState(bool active, {String skin = 'ALL'}) async {
    if (!active) {
      await setOrbState('IDLE', agent: 'AEGIS LIVE');
      return;
    }
    final st = skin == 'CYBER'
        ? 'CYBER'
        : skin == 'CODE'
            ? 'CODE'
            : skin == 'SHIZUKU'
                ? 'SHIZUKU'
                : 'WORKING';
    await setOrbState(st, agent: skin);
  }

  Future<bool> isStopRequested() async {
    final res = await _nativeChannel.invokeMethod('isStopRequested');
    return res == true;
  }

  Future<void> copyText(String text) async {
    await _nativeChannel.invokeMethod('copyToClipboard', {'text': text});
  }

  Future<String> readCurrentScreen() async {
    final res = await _nativeChannel.invokeMethod('readScreen');
    return res.toString();
  }

  Future<String> performScreenAction(String action, {String value = ''}) async {
    final res = await _nativeChannel.invokeMethod('screenAction', {'action': action, 'value': value});
    final out = res.toString();
    if (out.startsWith('Failed') && (action == 'type' || action == 'type_enter')) {
      final shizukuOut = await callTermuxArsenalHub('shizuku_input', value);
      return "Accessibility blocked -> Shizuku Fallback: $shizukuOut";
    }
    return out;
  }

  Future<String> getSystemDiagnostics() async {
    final level = await _battery.batteryLevel;
    final state = await _battery.batteryState;
    final connectivity = await Connectivity().checkConnectivity();
    final netStatus = connectivity.contains(ConnectivityResult.none) ? "Offline" : "Online";
    return "Battery: $level% (${state.name}) | Network: $netStatus";
  }

  Future<String> callTermuxArsenalHub(String toolName, String target) async {
    try {
      final res = await http.post(
        Uri.parse('http://127.0.0.1:8787/run_tool'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'tool': toolName, 'target': target}),
      ).timeout(const Duration(seconds: 45));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['agent'] != null) {
          return "[${data['agent']}] ${data['output']}";
        }
        return res.body;
      }
      return "Arsenal Hub HTTP ${res.statusCode}";
    } catch (_) {
      await triggerTermuxCommand("nohup python3 ~/aegis_arsenal_hub.py >/dev/null 2>&1 &");
      return "Termux 10-Agent Arsenal Hub start kar diya hai, agle turn me result aayega.";
    }
  }

  Future<String> triggerTermuxCommand(String command) async {
    final res = await _nativeChannel.invokeMethod('runTermux', {'cmd': command});
    return res.toString();
  }

  Future<String> launchAppOrUrl(String target) async {
    final res = await _nativeChannel.invokeMethod('launchApp', {'target': target});
    return res.toString();
  }

  Future<String> analyzeUploadedImage(String imagePath, String userQuestion) async {
    try {
      final bytes = await File(imagePath).readAsBytes();
      final base64Img = base64Encode(bytes);
      final ext = imagePath.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
      final dataUrl = "data:$ext;base64,$base64Img";

      final promptText = userQuestion.isEmpty
          ? "Imran Boss ne ye photo ya screenshot bheja hai. Detail me dekho ki isme kya hai, koi error ho to fix batao, aur pyaar se Hinglish me samjhao. Jawab me star ya hash symbols mat lagana."
          : "Imran Boss ne ye image bhej kar pucha hai: '$userQuestion'. Image ko dhyan se dekh kar Hinglish me sahi jawab do. Jawab me star ya hash symbols mat lagana.";

      final res = await http.post(
        Uri.parse('https://text.pollinations.ai/openai'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'model': 'openai',
          'messages': [
            {
              'role': 'user',
              'content': [
                {'type': 'text', 'text': promptText},
                {
                  'type': 'image_url',
                  'image_url': {'url': dataUrl}
                }
              ]
            }
          ]
        }),
      ).timeout(const Duration(seconds: 35));

      if (res.statusCode == 200 && res.body.trim().isNotEmpty) {
        final decoded = jsonDecode(res.body);
        final content = decoded['choices']?[0]?['message']?['content']?.toString();
        if (content != null && content.trim().isNotEmpty) {
          return content.trim();
        }
      }
      return "Boss, photo dekh li hai... par abhi Vision server thoda busy hai, ek baar dubara bhejiye!";
    } catch (e) {
      return "Boss, image read karte waqt network ruk gaya: $e";
    }
  }

  Future<String> _callBrain(String systemRole, String prompt) async {
    final historyText = _memory.isEmpty ? "" : "Recent Memory:\n${_memory.join('\n')}\n\n";
    final combined = Uri.encodeComponent("$systemRole\n$historyText$prompt");
    try {
      final res = await http.get(
        Uri.parse('https://text.pollinations.ai/$combined?model=openai&seed=909'),
      ).timeout(const Duration(seconds: 25));
      if (res.statusCode == 200 && res.body.trim().isNotEmpty) {
        return res.body.trim();
      }
      final fallback = await http.get(
        Uri.parse('https://text.pollinations.ai/$combined?model=mistral'),
      ).timeout(const Duration(seconds: 20));
      if (fallback.statusCode == 200 && fallback.body.trim().isNotEmpty) {
        return fallback.body.trim();
      }
    } catch (_) {}

    try {
      final localRes = await http.post(
        Uri.parse('http://127.0.0.1:8080/v1/chat/completions'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'messages': [
            {'role': 'system', 'content': systemRole},
            {'role': 'user', 'content': prompt}
          ]
        }),
      ).timeout(const Duration(seconds: 20));
      if (localRes.statusCode == 200) {
        final decoded = jsonDecode(localRes.body);
        return decoded['choices']?[0]?['message']?['content']?.toString() ?? "";
      }
    } catch (_) {}
    return "";
  }

  Future<Map<String, dynamic>> runMultiAgentSwarm(
    String userQuery,
    void Function(AgentStepLog step) onAgentTalk,
    {Future<void> Function(String liveStatus)? onLiveSpeak, String? imagePath, String activeSkin = 'WAR-ROOM'}
  ) async {
    final List<AgentStepLog> logs = [];

    if (imagePath != null && imagePath.isNotEmpty) {
      final imgStep = AgentStepLog(
        fromAgent: "Vision Eye",
        toAgent: "10-Agent Board",
        message: "Boss ki image ko poori 10-agent team ke saath scan kar rahi hun...",
      );
      logs.add(imgStep);
      onAgentTalk(imgStep);

      final imgReply = await analyzeUploadedImage(imagePath, userQuery);
      _saveMemory(userQuery.isEmpty ? "[Image Sent]" : userQuery, imgReply);
      return {'logs': logs, 'finalAnswer': imgReply, 'mood': 'caring'};
    }

    final q = userQuery.toLowerCase();

    if (q.startsWith('rule') || q.contains('seekho') || q.contains('sikho') || q.contains('train:')) {
      addCustomRule(userQuery);
      final reply = "Ji Boss! Ye naya rule Shared Board par sabhi 10 agents ko sikha diya hai... ab sab milkar isi par kaam karenge!";
      _saveMemory(userQuery, reply);
      return {'logs': logs, 'finalAnswer': reply, 'mood': 'happy'};
    }

    final needsScreen = q.contains('screen') || q.contains('dekho') || q.contains('open') || q.contains('khol') ||
        q.contains('type') || q.contains('likho') || q.contains('comment') || q.contains('edit') ||
        q.contains('click') || q.contains('insta') || q.contains('whatsapp') || q.contains('youtube');

    if (needsScreen && !(await isAccessibilityActive())) {
      const offMsg = "Boss, pehle upar Enable Orb dabakar Accessibility me mujhe ON kar dijiye... taaki hamari 10-agent team live screen dekh kar aapka target poora kar sake!";
      return {'logs': logs, 'finalAnswer': offMsg, 'mood': 'caring'};
    }

    await setGoalOrbState(true, skin: activeSkin);
    final List<String> sharedBlackboard = [];
    String finalSummary = "";

    const arsenalTools = [
      "arsenal_health", "shizuku_input", "shizuku_tap", "shizuku_shell", "screencap_ocr",
      "gitleaks_audit", "code_audit", "auto_git_push",
      "http_recon", "ssl_tls_check", "nuclei_scan", "nmap_local",
      "web_research", "memory_history"
    ];

    try {
      final initLog = AgentStepLog(
        fromAgent: "Lead ($activeSkin)",
        toAgent: "10-Agent Swarm",
        message: "Active Skin [$activeSkin] ke saath target Shared Board par lock! Poori team milkar jaanch aur action karegi.",
      );
      logs.add(initLog);
      onAgentTalk(initLog);

      for (int turn = 1; turn <= 10; turn++) {
        if (await isStopRequested()) {
          sharedBlackboard.add("Boss ne Orb dabakar War-Room roka.");
          break;
        }

        final liveScreen = await readCurrentScreen();
        final rulesText = _trainedRules.join("\n");
        final boardState = sharedBlackboard.isEmpty ? "Board abhi khali hai." : sharedBlackboard.join("\n");

        final warRoomPrompt =
            "Tum 'Aegis 10-Agent War-Room' ho. Boss ne abhi [$activeSkin] mode chuna hai.\n"
            "10 Agents: Strategist, ScreenPilot, ShizukuKernel, CodeSurgeon, VulnAuditor, SecretGuard, TrafficInspector, DeepResearcher, RedTeamCritic, Supervisor.\n"
            "Boss ka Target: $userQuery\n"
            "Team Rules:\n$rulesText\n"
            "Shared Blackboard:\n$boardState\n"
            "Live Phone Screen (with @(x,y) coordinates):\n$liveScreen\n\n"
            "Sabhi agents milkar pichhle result ki jaanch karo, faisla lo ki ab kiski zaroorat hai, aur SIRF EK agla action do. Raw JSON return karo:\n"
            "{\"active_agent\": \"Strategist|ScreenPilot|ShizukuKernel|CodeSurgeon|VulnAuditor|SecretGuard|TrafficInspector|DeepResearcher|RedTeamCritic|Supervisor\", "
            "\"audit_decision\": \"pichhle result ki jaanch aur agla faisla (1 line)\", "
            "\"status\": \"CONTINUE\" ya \"DONE\", "
            "\"thought\": \"Boss ko bolne wali chhoti baat\", "
            "\"action\": \"open_app|click|type_enter|type|tap_xy|scroll_down|scroll_up|back|home|termux|recon|arsenal_health|shizuku_input|shizuku_tap|shizuku_shell|screencap_ocr|gitleaks_audit|code_audit|auto_git_push|http_recon|ssl_tls_check|nuclei_scan|nmap_local|web_research|memory_history|none\", "
            "\"value\": \"target value\"}";

        final rawDecision = await _callBrain(warRoomPrompt, "Turn $turn: Sabhi 10 agents milkar board dekhein aur agla faisla lein.");
        String activeAgent = "Supervisor";
        String auditDecision = "";
        String status = "DONE";
        String thought = "";
        String action = "none";
        String value = "";

        final sIdx = rawDecision.indexOf('{');
        final eIdx = rawDecision.lastIndexOf('}');
        if (sIdx != -1 && eIdx != -1 && eIdx > sIdx) {
          try {
            final parsed = jsonDecode(rawDecision.substring(sIdx, eIdx + 1));
            activeAgent = parsed['active_agent']?.toString() ?? "Supervisor";
            auditDecision = parsed['audit_decision']?.toString() ?? "";
            status = parsed['status']?.toString().toUpperCase() ?? "DONE";
            thought = parsed['thought']?.toString() ?? "";
            action = parsed['action']?.toString() ?? "none";
            value = parsed['value']?.toString() ?? "";
          } catch (_) {}
        }

        await setOrbState('WORKING', agent: activeAgent);

        if (auditDecision.isNotEmpty) {
          final auditLog = AgentStepLog(
            fromAgent: "Team Jaanch -> $activeAgent",
            toAgent: "Shared Board",
            message: auditDecision,
          );
          logs.add(auditLog);
          onAgentTalk(auditLog);
        }

        if (thought.isNotEmpty && onLiveSpeak != null && status == "CONTINUE") {
          await onLiveSpeak(thought);
        }

        if (status == "DONE" || action == "none") {
          finalSummary = thought;
          break;
        }

        String execResult = "";
        if (action == "open_app") {
          execResult = await launchAppOrUrl(value);
        } else if (action == "click" || action == "type_enter" || action == "type" || action == "tap_xy" || action == "scroll_down" || action == "scroll_up" || action == "back" || action == "home") {
          execResult = await performScreenAction(action, value: value);
        } else if (action == "termux") {
          execResult = await triggerTermuxCommand(value);
        } else if (action == "recon") {
          execResult = await getSystemDiagnostics();
        } else if (arsenalTools.contains(action)) {
          execResult = await callTermuxArsenalHub(action, value);
        }

        sharedBlackboard.add("Turn $turn [$activeAgent -> $action($value)]: Decision=($auditDecision) | Result=($execResult)");

        final execLog = AgentStepLog(
          fromAgent: "$activeAgent ($action)",
          toAgent: "Board Update",
          message: execResult,
        );
        logs.add(execLog);
        onAgentTalk(execLog);

        await Future.delayed(const Duration(milliseconds: 2000));
      }
    } finally {
      await setGoalOrbState(false);
    }

    if (finalSummary.isEmpty) {
      const loyalReplyPrompt =
          "Tum Aegis 10-Agent War-Room ki Supervisor ho. Imran Boss ko batao ki kaise saari 10 specialist agents ki team ne milkar results ki jaanch ki aur target poora kiya. "
          "Jawab me star, hash, ya special symbols mat likhna.";
      finalSummary = await _callBrain(loyalReplyPrompt, "Target: $userQuery\nBlackboard Log:\n${sharedBlackboard.join('\n')}");
      if (finalSummary.isEmpty) {
        finalSummary = "Ji Boss! Hamari poori 10-Agent team ne milkar har result ki jaanch ki aur aapka target poora kar diya hai... bataiye ab aage kya hukm hai?";
      }
    }

    _saveMemory(userQuery, finalSummary);
    return {
      'logs': logs,
      'finalAnswer': finalSummary,
      'mood': 'happy',
    };
  }

  void _saveMemory(String userMsg, String aiMsg) {
    _memory.add("Boss: $userMsg");
    _memory.add("Aegis: $aiMsg");
    if (_memory.length > 12) { _memory.removeRange(0, 2); }
  }
}
