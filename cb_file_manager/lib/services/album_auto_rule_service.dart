import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import '../utils/app_logger.dart';

enum RuleCondition { contains, startsWith, endsWith, equals, regex }

class AlbumAutoRule {
  String id;
  String name;
  int albumId;
  String albumName;
  RuleCondition condition;
  String pattern;
  bool isActive;
  DateTime createdAt;
  DateTime? lastTriggered;
  int matchCount;

  AlbumAutoRule({
    required this.id,
    required this.name,
    required this.albumId,
    required this.albumName,
    required this.condition,
    required this.pattern,
    this.isActive = true,
    required this.createdAt,
    this.lastTriggered,
    this.matchCount = 0,
  });

  factory AlbumAutoRule.fromJson(Map<String, dynamic> json) {
    return AlbumAutoRule(
      id: json['id'],
      name: json['name'],
      albumId: json['albumId'],
      albumName: json['albumName'],
      condition: RuleCondition.values[json['condition']],
      pattern: json['pattern'],
      isActive: json['isActive'] ?? true,
      createdAt: DateTime.parse(json['createdAt']),
      lastTriggered: json['lastTriggered'] != null
          ? DateTime.parse(json['lastTriggered'])
          : null,
      matchCount: json['matchCount'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'albumId': albumId,
      'albumName': albumName,
      'condition': condition.index,
      'pattern': pattern,
      'isActive': isActive,
      'createdAt': createdAt.toIso8601String(),
      'lastTriggered': lastTriggered?.toIso8601String(),
      'matchCount': matchCount,
    };
  }

  bool matches(String filename) {
    if (!isActive) return false;

    final name = path.basenameWithoutExtension(filename).toLowerCase();
    final pattern = this.pattern.toLowerCase();

    switch (condition) {
      case RuleCondition.contains:
        return name.contains(pattern);
      case RuleCondition.startsWith:
        return name.startsWith(pattern);
      case RuleCondition.endsWith:
        return name.endsWith(pattern);
      case RuleCondition.equals:
        return name == pattern;
      case RuleCondition.regex:
        try {
          return RegExp(this.pattern, caseSensitive: false).hasMatch(name);
        } catch (e) {
          return false;
        }
    }
  }
}

class AlbumAutoRuleService {
  static const String _configFileName = 'album_auto_rules.json';
  static AlbumAutoRuleService? _instance;

  static AlbumAutoRuleService get instance {
    _instance ??= AlbumAutoRuleService._();
    return _instance!;
  }

  AlbumAutoRuleService._();

  Future<String> _getConfigFilePath() async {
    final appDocDir = await getApplicationDocumentsDirectory();
    return '${appDocDir.path}/$_configFileName';
  }

  Future<List<AlbumAutoRule>> loadRules() async {
    try {
      final configPath = await _getConfigFilePath();
      final file = File(configPath);

      if (!await file.exists()) {
        return [];
      }

      final content = await file.readAsString();
      final json = jsonDecode(content) as Map<String, dynamic>;
      final rulesJson = json['rules'] as List<dynamic>? ?? [];

      return rulesJson
          .map((ruleJson) => AlbumAutoRule.fromJson(ruleJson))
          .toList();
    } catch (e) {
      AppLogger.error('Error loading auto rules', error: e);
      return [];
    }
  }

  Future<bool> saveRules(List<AlbumAutoRule> rules) async {
    try {
      final configPath = await _getConfigFilePath();
      final file = File(configPath);

      final json = {
        'rules': rules.map((rule) => rule.toJson()).toList(),
        'lastUpdated': DateTime.now().toIso8601String(),
      };

      await file.writeAsString(jsonEncode(json));
      return true;
    } catch (e) {
      AppLogger.error('Error saving auto rules', error: e);
      return false;
    }
  }

  Future<bool> addRule(AlbumAutoRule rule) async {
    final rules = await loadRules();
    rules.add(rule);
    return await saveRules(rules);
  }

  Future<bool> updateRule(AlbumAutoRule updatedRule) async {
    final rules = await loadRules();
    final index = rules.indexWhere((rule) => rule.id == updatedRule.id);
    if (index != -1) {
      rules[index] = updatedRule;
      return await saveRules(rules);
    }
    return false;
  }

  Future<bool> deleteRule(String ruleId) async {
    final rules = await loadRules();
    rules.removeWhere((rule) => rule.id == ruleId);
    return await saveRules(rules);
  }
}
