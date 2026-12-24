import 'dart:convert';

import 'package:flutter/services.dart';

import 'models.dart';

class QuestionBank {
  QuestionBank({required this.version, required this.questions})
    : _byId = {for (final q in questions) q.id: q};

  factory QuestionBank.fromJson(Map<String, dynamic> json) => QuestionBank(
    version: json['version'] as String,
    questions: [
      for (final q in json['questions'] as List)
        Question.fromJson(q as Map<String, dynamic>),
    ],
  );

  static Future<QuestionBank> load() async => QuestionBank.fromJson(
    jsonDecode(await rootBundle.loadString('assets/questions/bank.json'))
        as Map<String, dynamic>,
  );

  final String version;

  final List<Question> questions;
  final Map<int, Question> _byId;

  Question? byId(int id) => _byId[id];

  List<Question> forLicense(LicenseClass license) => [
    for (final q in questions)
      if (q.groups.contains(license.bank)) q,
  ];
}
