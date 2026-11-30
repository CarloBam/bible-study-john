import 'dart:convert';

import 'package:flutter/services.dart';

/// A single daily study loaded from `assets/studies/john_studies.json`.
class Study {
  const Study({
    required this.study,
    required this.title,
    required this.passage,
    required this.intro,
    required this.whatDoesItSay,
    required this.whatDoesItMean,
    required this.soWhat,
  });

  factory Study.fromJson(Map<String, dynamic> json) {
    final rawSoWhat = json['so_what'];
    if (rawSoWhat is! List || rawSoWhat.length != 2) {
      throw const FormatException(
        'Each study must contain exactly two so_what questions.',
      );
    }

    return Study(
      study: json['study'] as int,
      title: json['title'] as String,
      passage: json['passage'] as String,
      intro: json['intro'] as String,
      whatDoesItSay: json['what_does_it_say'] as String,
      whatDoesItMean: json['what_does_it_mean'] as String,
      soWhat: List<String>.unmodifiable(
        rawSoWhat.map((item) => item as String),
      ),
    );
  }

  final int study;
  final String title;
  final String passage;
  final String intro;
  final String whatDoesItSay;
  final String whatDoesItMean;
  final List<String> soWhat;
}

/// Loads the 25 ordered Gospel of John studies from the bundled JSON asset.
class StudyRepository {
  const StudyRepository({this.assetPath = defaultAssetPath, this.bundle});

  static const String defaultAssetPath = 'assets/studies/john_studies.json';
  static const int expectedStudyCount = 25;

  final String assetPath;
  final AssetBundle? bundle;

  Future<List<Study>> loadStudies() async {
    final source = bundle ?? rootBundle;
    final rawJson = await source.loadString(assetPath);
    return parseStudies(rawJson);
  }

  static List<Study> parseStudies(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! List) {
      throw const FormatException('Study asset must be a JSON array.');
    }

    final studies = decoded
        .map((entry) => Study.fromJson(entry as Map<String, dynamic>))
        .toList(growable: false);

    if (studies.length != expectedStudyCount) {
      throw FormatException(
        'Expected $expectedStudyCount studies, found ${studies.length}.',
      );
    }

    for (var i = 0; i < studies.length; i++) {
      if (studies[i].study != i + 1) {
        throw FormatException(
          'Expected study ${i + 1} at index $i, found ${studies[i].study}.',
        );
      }
    }

    return List<Study>.unmodifiable(studies);
  }
}
