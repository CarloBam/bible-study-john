import 'dart:convert';

import 'package:flutter/services.dart';

/// Optional short bridge reading shown before Pray (such as John 20 on Day 25).
class BeforeReading {
  const BeforeReading({
    required this.title,
    required this.text,
    required this.passage,
  });

  factory BeforeReading.fromJson(Map<String, dynamic> json) {
    return BeforeReading(
      title: json['title'] as String,
      text: json['text'] as String,
      passage: json['passage'] as String,
    );
  }

  final String title;
  final String text;
  final String passage;
}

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
    this.part = StudyPart.signs,
    this.scene,
    this.light,
    this.motif,
    this.thread,
    this.threadNote,
    this.verseRef,
    this.verseText,
    this.beforeReading,
  });

  factory Study.fromJson(Map<String, dynamic> json) {
    final rawSoWhat = json['so_what'];
    if (rawSoWhat is! List || rawSoWhat.length != 2) {
      throw const FormatException(
        'Each study must contain exactly two so_what questions.',
      );
    }

    final rawBefore = json['before_reading'];
    final beforeReading = rawBefore is Map<String, dynamic>
        ? BeforeReading.fromJson(rawBefore)
        : null;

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
      part: StudyPart.fromKey(json['part'] as String?),
      scene: _optionalString(json['scene']),
      light: StudyLight.fromKey(json['light'] as String?),
      motif: _optionalString(json['motif']),
      thread: _optionalString(json['thread']),
      threadNote: _optionalString(json['thread_note']),
      verseRef: _optionalString(json['verse_ref']),
      verseText: _optionalString(json['verse_text']),
      beforeReading: beforeReading,
    );
  }

  static String? _optionalString(Object? value) {
    if (value is! String) {
      return null;
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  final int study;
  final String title;
  final String passage;
  final String intro;
  final String whatDoesItSay;
  final String whatDoesItMean;
  final List<String> soWhat;

  /// Which of John's four movements this passage sits in.
  final StudyPart part;

  /// One line of where and when, taken from the passage itself.
  final String? scene;

  /// Time of day John gives for the scene, when he gives one.
  final StudyLight? light;

  /// Key for the small motif icon shown in the lesson header.
  final String? motif;

  /// Optional thread badge, such as "I am · 1 of 7".
  final String? thread;

  /// Optional plain-language explanation shown when the reader taps [thread].
  final String? threadNote;

  /// Reference for the "Carry this verse" card, such as "John 3:16".
  final String? verseRef;

  /// Verse text from the English Standard Version (ESV).
  final String? verseText;

  /// Optional short bridge reading shown before Pray (e.g. John 20 on Day 25).
  final BeforeReading? beforeReading;
}

/// The four movements of John's Gospel, kept internally for colour accents.
enum StudyPart {
  prologue,
  signs,
  glory,
  epilogue;

  static StudyPart fromKey(String? key) {
    for (final part in values) {
      if (part.name == key) {
        return part;
      }
    }
    return StudyPart.signs;
  }
}

/// Time of day the passage itself mentions, used to tint the lesson header.
enum StudyLight {
  night,
  noon,
  dawn;

  static StudyLight? fromKey(String? key) {
    for (final light in values) {
      if (light.name == key) {
        return light;
      }
    }
    return null;
  }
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
