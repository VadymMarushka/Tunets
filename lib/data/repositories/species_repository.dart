import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:path_provider/path_provider.dart';

/// Reference list of fish species for the catch rows of the trip form.
abstract interface class SpeciesRepository {
  /// The species, in display order. Empty when the list has never been
  /// loaded and there's no connection now.
  Future<List<String>> loadSpecies();
}

/// [SpeciesRepository] on the Firestore collection `species`
/// (`{name, order}`, read-only for the app), with a copy in a JSON file
/// on the device (`<app support dir>/species.json`).
///
/// Every successful load refreshes the copy; when the server can't be
/// reached, the copy is used, then Firestore's own offline cache.
class CachedSpeciesRepository implements SpeciesRepository {
  CachedSpeciesRepository({
    FirebaseFirestore? firestore,
    Future<Directory> Function()? directory,
    this.timeout = const Duration(seconds: 8),
  }) : _db = firestore ?? FirebaseFirestore.instance,
       _directory = directory ?? getApplicationSupportDirectory;

  final FirebaseFirestore _db;
  final Future<Directory> Function() _directory;

  /// How long to wait for the server before using the local copy.
  final Duration timeout;

  Query<Map<String, dynamic>> get _query =>
      _db.collection('species').orderBy('order');

  @override
  Future<List<String>> loadSpecies() async {
    try {
      final snapshot = await _query
          .get(const GetOptions(source: Source.server))
          .timeout(timeout);
      final species = _names(snapshot);
      await _writeCopy(species);
      return species;
    } on Exception {
      // Offline (or the server is slow): fall back to what's on the device.
    }
    final copy = await _readCopy();
    if (copy != null) return copy;
    try {
      return _names(await _query.get(const GetOptions(source: Source.cache)));
    } on Exception {
      return const [];
    }
  }

  static List<String> _names(QuerySnapshot<Map<String, dynamic>> snapshot) => [
    for (final doc in snapshot.docs)
      if (doc.data()['name'] case final String name when name.isNotEmpty) name,
  ];

  Future<File> _file() async {
    final dir = await _directory();
    return File('${dir.path}${Platform.pathSeparator}species.json');
  }

  Future<void> _writeCopy(List<String> species) async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(species), flush: true);
    } on FileSystemException {
      // The copy is only a fallback; the list itself was loaded.
    }
  }

  Future<List<String>?> _readCopy() async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      final json = jsonDecode(await file.readAsString()) as List;
      return [for (final name in json) name as String];
    } on Exception {
      return null; // Missing or damaged copy.
    }
  }
}
