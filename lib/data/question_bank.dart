import 'dart:convert';

import 'package:flutter/services.dart';

import 'models.dart';

class QuestionBank {
  QuestionBank({required this.version, required this.questions})
    : _byId = {for (final q in questions) q.id: q};

  factory QuestionBank.fromJson(
    Map<String, dynamic> json, {
    Map<String, dynamic> imageDescriptions = const {},
  }) => QuestionBank(
    version: json['version'] as String,
    questions: [
      for (final q in json['questions'] as List)
        Question.fromJson(
          q as Map<String, dynamic>,
          imageDescription: imageDescriptions['${q['id']}'] as String?,
        ),
    ],
  );

  static Future<QuestionBank> load() async {
    final [bank, descriptions] = await Future.wait([
      _loadJson('assets/questions/bank.json'),
      _loadJson('assets/questions/image_descriptions.json'),
    ]);
    return QuestionBank.fromJson(bank, imageDescriptions: descriptions);
  }

  static Future<Map<String, dynamic>> _loadJson(String asset) async =>
      jsonDecode(await rootBundle.loadString(asset)) as Map<String, dynamic>;

  final String version;

  final List<Question> questions;
  final Map<int, Question> _byId;

  Question? byId(int id) => _byId[id];

  List<Question> forLicense(LicenseClass license) => [
    for (final q in questions)
      if (q.groups.contains(license.bank)) q,
  ];
}
