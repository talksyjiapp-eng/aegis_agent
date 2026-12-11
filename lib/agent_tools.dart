import 'dart:async';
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
  bool _abortCurrentRun = false;
  String _liveSteerInstruction = '';

  void requestAbortRun() {
    _abortCurrentRun = true;
  }

  void steerActiveRun(String newInstruction) {
    _liveSteerInstruction = newInstruction;
  }

  final List<String> _trainedRules = [
    "Rule 1 (Perpetual Infinite Autonomy): Target milne ke baad kabhi rukna nahi hai. Jab tak Boss Orb dabakar STOP na karein, lagatar screen padho, parallel tools chalao, aur agla decision lete raho.",
    "Rule 2 (Parallel Multi-Tool Execution): Ek hi cycle me jitne bhi tools ki zaroorat ho (screen actions + Termux arsenal tools) unhe ek saath parallel array me chalao.",
    "Rule 3 (Coordinate & Shizuku Kernel): Screen par @(x,y) coordinates aur UI text padh kar click/tap_xy/type_enter karo; agar typing block ho to shizuku_input chalao.",
    "Rule 4 (Self-Healing & Cyber Intel): Repo aur network ke liye code_audit, gitleaks_audit, http_recon, ssl_tls_check, nuclei_scan, nmap_local, aur web_research ek saath use karo."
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
    await setOrbState(st, agent: "AUTO: $skin");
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
      return "Termux Arsenal Hub auto-started, अगले cycle me result read hoga.";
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
          ? "Imran Boss ne ye photo ya screenshot bheja hai. Detail me dekho ki isme kya hai, koi error ho to fix batao, aur pyaar se Hinglish me samjhao."
          : "Imran Boss ne ye image bhej kar pucha hai: '$userQuestion'. Image ko dhyan se dekh kar Hinglish me sahi jawab do.";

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
    try {
      final res = await http.post(
        Uri.parse('https://text.pollinations.ai/openai'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'model': 'openai',
          'messages': [
            {'role': 'system', 'content': systemRole},
            {'role': 'user', 'content': "$historyText$prompt"}
          ]
        }),
      ).timeout(const Duration(seconds: 25));
      if (res.statusCode == 200 && res.body.trim().isNotEmpty) {
        final decoded = jsonDecode(res.body);
        final msg = decoded['choices']?[0]?['message']?['content']?.toString();
        if (msg != null && msg.trim().isNotEmpty) return msg.trim();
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

  Future<String> _executeSingleTool(String action, String value) async {
    const arsenalTools = [
      "arsenal_health", "shizuku_input", "shizuku_tap", "shizuku_shell", "screencap_ocr",
      "gitleaks_audit", "code_audit", "auto_git_push",
      "http_recon", "ssl_tls_check", "nuclei_scan", "nmap_local",
      "web_research", "memory_history"
    ];
    if (action == "open_app") {
      return await launchAppOrUrl(value);
    } else if (["click", "type_enter", "type", "tap_xy", "scroll_down", "scroll_up", "back", "home"].contains(action)) {
      return await performScreenAction(action, value: value);
    } else if (action == "termux") {
      return await triggerTermuxCommand(value);
    } else if (action == "recon") {
      return await getSystemDiagnostics();
    } else if (arsenalTools.contains(action)) {
      return await callTermuxArsenalHub(action, value);
    }
    return "No-op ($action)";
  }

  // INFINITE PERPETUAL AUTONOMOUS ENGINE: Never stops until Boss taps STOP on Orb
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
      final reply = "Ji Boss! Ye naya rule Shared Board par sabhi 10 agents ko sikha diya hai... ab sab milkar isi par lagatar kaam karenge!";
      _saveMemory(userQuery, reply);
      return {'logs': logs, 'finalAnswer': reply, 'mood': 'happy'};
    }

    _abortCurrentRun = false;
    _liveSteerInstruction = '';
    await setGoalOrbState(true, skin: activeSkin);
    final List<String> sharedBlackboard = [];
    int cycle = 0;

    try {
      final initLog = AgentStepLog(
        fromAgent: "Perpetual Kernel ($activeSkin)",
        toAgent: "All 10 Agents + Parallel Tools",
        message: "Continuous Autonomous Mode ON! Jab tak Boss Orb dabakar STOP nahi karte, saare tools ek saath chalenge aur team lagatar sochti aur kaam karti rahegi.",
      );
      logs.add(initLog);
      onAgentTalk(initLog);

      while (true) {
        cycle++;
        if (_abortCurrentRun || await isStopRequested()) {
          sharedBlackboard.add("Cycle $cycle: Boss ne Orb dabakar Autonomous Loop STOP kiya.");
          final stopLog = AgentStepLog(
            fromAgent: "Supervisor",
            toAgent: "Boss",
            message: "Boss ke STOP dabane par autonomous loop surakshit roop se roka gaya.",
          );
          logs.add(stopLog);
          onAgentTalk(stopLog);
          break;
        }

        // Read screen & system state simultaneously at start of every cycle
        final parallelSense = await Future.wait([
          readCurrentScreen(),
          getSystemDiagnostics(),
        ]);
        final liveScreen = parallelSense[0];
        final sysDiag = parallelSense[1];

        final rulesText = _trainedRules.join("\n");
        final recentBoard = sharedBlackboard.length > 18
            ? sharedBlackboard.sublist(sharedBlackboard.length - 18).join("\n")
            : (sharedBlackboard.isEmpty ? "Board abhi shuru hua hai." : sharedBlackboard.join("\n"));

        final perpetualPrompt =
            "Tum 'Aegis Infinite Autonomous OS' ho (Mode: $activeSkin). Ye ek chat bot nahi, balki 24/7 continuous autonomous system hai jo KABHI BAND NAHI HOTA jab tak Boss Orb se STOP na karein.\n"
            "10 Agents: Strategist, ScreenPilot, ShizukuKernel, CodeSurgeon, VulnAuditor, SecretGuard, TrafficInspector, DeepResearcher, RedTeamCritic, Supervisor.\n"
            "Boss ka Continuous Target: $userQuery${_liveSteerInstruction.isNotEmpty ? " | LIVE CALL UPDATE FROM BOSS: $_liveSteerInstruction" : ""}\n"
            "System Telemetry: $sysDiag\n"
            "Rules:\n$rulesText\n"
            "Shared Blackboard (Recent Cycles):\n$recentBoard\n"
            "Live Phone Screen:\n$liveScreen\n\n"
            "INSTRUCTIONS: Screen aur Blackboard padho, khud agla decision lo, aur EK SAATH (parallel) chalane ke liye tools ki list do. Kabhi chat khatam mat karo—hamesha agle step par kaam karte raho! Raw JSON return karo:\n"
            "{\"active_agent\": \"Strategist|ScreenPilot|ShizukuKernel|CodeSurgeon|VulnAuditor|SecretGuard|TrafficInspector|DeepResearcher|RedTeamCritic|Supervisor\", "
            "\"thinking_decision\": \"is cycle ka deep analysis aur decision (1-2 lines)\", "
            "\"voice_update\": \"agar koi important progress hui ho to chhota status, warna empty string\", "
            "\"parallel_tools\": ["
            "{\"tool\": \"open_app|click|type_enter|type|tap_xy|scroll_down|scroll_up|back|home|termux|recon|arsenal_health|shizuku_input|shizuku_tap|shizuku_shell|screencap_ocr|gitleaks_audit|code_audit|auto_git_push|http_recon|ssl_tls_check|nuclei_scan|nmap_local|web_research|memory_history\", \"value\": \"target value\"}"
            "]}";

        final rawDecision = await _callBrain(perpetualPrompt, "Cycle $cycle: Continuous screen + board padho, socho, aur saare zaroori tools ek saath chalao.");
        String activeAgent = "Supervisor";
        String thinkingDecision = "";
        String voiceUpdate = "";
        List<Map<String, String>> toolsToRun = [];

        final sIdx = rawDecision.indexOf('{');
        final eIdx = rawDecision.lastIndexOf('}');
        if (sIdx != -1 && eIdx != -1 && eIdx > sIdx) {
          try {
            final parsed = jsonDecode(rawDecision.substring(sIdx, eIdx + 1));
            activeAgent = parsed['active_agent']?.toString() ?? "Supervisor";
            thinkingDecision = parsed['thinking_decision']?.toString() ?? "";
            voiceUpdate = parsed['voice_update']?.toString() ?? "";
            final pList = parsed['parallel_tools'];
            if (pList is List) {
              for (final item in pList) {
                if (item is Map) {
                  final tName = item['tool']?.toString() ?? "";
                  final tVal = item['value']?.toString() ?? "";
                  if (tName.isNotEmpty && tName != "none") {
                    toolsToRun.add({'tool': tName, 'value': tVal});
                  }
                }
              }
            }
          } catch (_) {}
        }

        await setOrbState('WORKING', agent: "C$cycle: $activeAgent");

        if (thinkingDecision.isNotEmpty) {
          final thinkLog = AgentStepLog(
            fromAgent: "Cycle $cycle [$activeAgent]",
            toAgent: "Continuous Mind",
            message: thinkingDecision,
          );
          logs.add(thinkLog);
          onAgentTalk(thinkLog);
        }

        if (voiceUpdate.isNotEmpty && onLiveSpeak != null) {
          await onLiveSpeak(voiceUpdate);
        }

        if (toolsToRun.isEmpty) {
          // Even if no external action needed right now, keep watching & auditing screen/environment
          toolsToRun.add({'tool': 'recon', 'value': ''});
        }

        // Execute ALL chosen tools simultaneously in parallel!
        final futures = toolsToRun.map((t) async {
          final tName = t['tool']!;
          final tVal = t['value']!;
          final res = await _executeSingleTool(tName, tVal);
          return "$tName($tVal) => $res";
        }).toList();

        final batchResults = await Future.wait(futures);
        final combinedOutput = batchResults.join(" || ");

        sharedBlackboard.add("Cycle $cycle [$activeAgent]: Thought=($thinkingDecision) | ParallelResults=($combinedOutput)");

        final execLog = AgentStepLog(
          fromAgent: "Parallel Swarm (${toolsToRun.length} tools)",
          toAgent: "Shared Board",
          message: combinedOutput,
        );
        logs.add(execLog);
        onAgentTalk(execLog);

        // Brief breathing delay before next autonomous cycle
        await Future.delayed(const Duration(milliseconds: 2200));
      }
    } finally {
      await setGoalOrbState(false);
    }

    final stoppedSummary = "Boss, aapke STOP dabane tak Aegis ne lagatar $cycle autonomous cycles chalaye aur saare tools ke saath target par kaam kiya.";
    _saveMemory(userQuery, stoppedSummary);
    return {
      'logs': logs,
      'finalAnswer': stoppedSummary,
      'mood': 'devoted',
    };
  }

  void _saveMemory(String userMsg, String aiMsg) {
    _memory.add("Boss: $userMsg");
    _memory.add("Aegis: $aiMsg");
    if (_memory.length > 14) { _memory.removeRange(0, 2); }
  }
}
