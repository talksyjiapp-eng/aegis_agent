import 'dart:convert';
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

  Future getSystemDiagnostics() async {
    final level = await _battery.batteryLevel;
    final state = await _battery.batteryState;
    final connectivity = await Connectivity().checkConnectivity();
    final netStatus = connectivity.contains(ConnectivityResult.none) ? "Offline" : "Online";
    return "Battery: $level% (${state.name}) | Network: $netStatus";
  }

  Future inspectServerHeaders(String targetUrl) async {
    try {
      final cleanUrl = targetUrl.isEmpty ? "http://127.0.0.1:3000" : targetUrl;
      final uri = Uri.parse(cleanUrl.startsWith('http') ? cleanUrl : 'https://$cleanUrl');
      final response = await http.get(uri).timeout(const Duration(seconds: 8));
      final headers = response.headers;
      final List missing = [];
      if (!headers.containsKey('x-content-type-options')) missing.add('X-Content-Type-Options');
      if (!headers.containsKey('x-frame-options')) missing.add('X-Frame-Options');
      if (!headers.containsKey('strict-transport-security')) missing.add('HSTS');
      return "URL: $uri | Status: ${response.statusCode} | Missing: ${missing.isEmpty ? 'None' : missing.join(', ')}";
    } catch (e) {
      return "Server unreachable: $e";
    }
  }

  Future triggerTermuxCommand(String command) async {
    try {
      final cmdToRun = command.isEmpty ? "uname -a && date" : command;
      await _nativeChannel.invokeMethod('runTermux', {'cmd': cmdToRun});
      return "Termux command bhej diya gaya: $cmdToRun";
    } catch (e) {
      return "Termux bridge error: $e";
    }
  }

  Future launchAppOrUrl(String target) async {
    try {
      final res = await _nativeChannel.invokeMethod('launchApp', {'target': target});
      return res.toString();
    } catch (e) {
      return "App open error: $e";
    }
  }

  // FIX: 402 Error se bachne ke liye Zero-Key GET Endpoint + Fallback
  Future _callBrain(String systemRole, String prompt) async {
    final combined = Uri.encodeComponent("$systemRole\nUser: $prompt");
    try {
      final res = await http.get(
        Uri.parse('https://text.pollinations.ai/$combined?model=openai&seed=42'),
      ).timeout(const Duration(seconds: 25));
      if (res.statusCode == 200 && res.body.trim().isNotEmpty) {
        return res.body.trim();
      }
      // Fallback agar primary model busy ho
      final fallback = await http.get(
        Uri.parse('https://text.pollinations.ai/$combined?model=mistral'),
      ).timeout(const Duration(seconds: 20));
      if (fallback.statusCode == 200 && fallback.body.trim().isNotEmpty) {
        return fallback.body.trim();
      }
      return "AI Gateway busy (${res.statusCode}). Thodi der baad try karein.";
    } catch (e) {
      return "Network error: $e";
    }
  }

  Future runMultiAgentSwarm(
    String userQuery,
    void Function(AgentStepLog step) onAgentTalk,
  ) async {
    final List logs = [];
    final q = userQuery.toLowerCase();

    // Smart Hybrid Commander Routing (100% accurate bina API fail ke)
    final List assignedAgents = [];
    String targetArg = '';

    // 1. App / URL Launcher check
    if (q.contains('open') || q.contains('khol') || q.contains('insta') || q.contains('whatsapp') || q.contains('youtube') || q.contains('chrome')) {
      assignedAgents.add('launcher');
      if (q.contains('insta')) {
        targetArg = 'instagram';
      } else if (q.contains('whatsapp')) {
        targetArg = 'whatsapp';
      } else if (q.contains('youtube')) {
        targetArg = 'youtube';
      } else if (q.contains('termux')) {
        targetArg = 'termux';
      } else {
        targetArg = userQuery;
      }
    }

    // 2. Termux Executor check
    if (q.contains('termux') || q.contains('gitleaks') || q.contains('nuclei') || q.contains('nmap') || q.contains('chalao') || q.contains('run ')) {
      assignedAgents.add('termux');
      if (q.contains('gitleaks')) {
        targetArg = 'gitleaks detect --source . -v';
      } else if (q.contains('nuclei')) {
        targetArg = 'nuclei -u http://127.0.0.1:3000';
      } else if (targetArg.isEmpty) {
        targetArg = userQuery.replaceAll(RegExp(r'termux|me|chalao', caseSensitive: false), '').trim();
      }
    }

    // 3. Recon Diagnostics check
    if (q.contains('battery') || q.contains('status') || q.contains('network') || q.contains('server') || q.contains('header') || q.contains('http') || q.contains('audit')) {
      assignedAgents.add('recon');
      final urlMatch = RegExp(r'https?://[^\s]+').firstMatch(userQuery);
      if (urlMatch != null) targetArg = urlMatch.group(0) ?? '';
    }

    // 4. Hamesha Coder/Synthesizer ko jodein
    assignedAgents.add('coder');

    final step1 = AgentStepLog(
      fromAgent: "Commander",
      toAgent: assignedAgents.join(" + ").toUpperCase(),
      message: "Task samajh liya: '$userQuery'. Team ko kaam baant raha hun...",
    );
    logs.add(step1);
    onAgentTalk(step1);

    String sharedIntel = "User Request: $userQuery\n";

    // Execute Launcher Agent
    if (assignedAgents.contains('launcher')) {
      final launchRes = await launchAppOrUrl(targetArg);
      sharedIntel += "Launcher Action: $launchRes\n";
      final stepL = AgentStepLog(
        fromAgent: "Launcher Agent",
        toAgent: "Commander & User",
        message: launchRes,
      );
      logs.add(stepL);
      onAgentTalk(stepL);
    }

    // Execute Recon Agent
    if (assignedAgents.contains('recon')) {
      final diag = await getSystemDiagnostics();
      String serverReport = "";
      if (targetArg.contains('http') || q.contains('server') || q.contains('header')) {
        serverReport = " | ${await inspectServerHeaders(targetArg)}";
      }
      final reconData = "$diag$serverReport";
      sharedIntel += "Recon Report: $reconData\n";
      final stepR = AgentStepLog(
        fromAgent: "Recon Agent",
        toAgent: "Commander & Coder",
        message: "Scan poora hua: $reconData",
      );
      logs.add(stepR);
      onAgentTalk(stepR);
    }

    // Execute Termux Agent
    if (assignedAgents.contains('termux')) {
      final termuxRes = await triggerTermuxCommand(targetArg);
      sharedIntel += "Termux Execution: $termuxRes\n";
      final stepT = AgentStepLog(
        fromAgent: "Termux Agent",
        toAgent: "Commander & Coder",
        message: termuxRes,
      );
      logs.add(stepT);
      onAgentTalk(stepT);
    }

    // Agar sirf app kholna tha to bina AI delay ke turant jawab dein
    if (assignedAgents.length == 2 && assignedAgents.contains('launcher')) {
      return {
        'logs': logs,
        'finalAnswer': "Done! Maine $targetArg open karne ki command bhej di hai.",
      };
    }

    final step4 = AgentStepLog(
      fromAgent: "Coder Agent",
      toAgent: "User",
      message: "Sabhi agents ki report mil gayi hai, final jawab taiyar kar raha hun...",
    );
    logs.add(step4);
    onAgentTalk(step4);

    const coderSystemPrompt = "Tum Aegis Coder Agent ho. Hinglish me short, clear aur practical jawab do.";
    final finalAnswer = await _callBrain(coderSystemPrompt, sharedIntel);

    return {
      'logs': logs,
      'finalAnswer': finalAnswer,
    };
  }
}
