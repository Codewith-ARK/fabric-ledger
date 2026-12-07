import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:file_picker/file_picker.dart';
import '../store.dart';

Future<Store> openStore() async {
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return Store.open(p.join(dir.path, 'fabric.sqlite'), factory: databaseFactoryFfi);
  }
  final dir = await getApplicationSupportDirectory();
  await dir.create(recursive: true);
  return Store.open(p.join(dir.path, 'fabric.sqlite'));
}

Future<bool> saveExport(String name, List<int> bytes) async {
  final path = await FilePicker.platform.saveFile(
    fileName: name, bytes: Uint8List.fromList(bytes));
  return path != null;
}

Future<List<int>> backupBytes(Store store) async {
  final dir = await getTemporaryDirectory();
  final path = p.join(dir.path, 'fabric-${DateTime.now().microsecondsSinceEpoch}.sqlite');
  final escaped = path.replaceAll("'", "''");
  final file = File(path);
  try {
    await store.db.execute("VACUUM INTO '$escaped'");
    return await file.readAsBytes();
  } finally {
    if (await file.exists()) await file.delete();
  }
}
const backupFilename = 'fabric-backup.sqlite';
const storageHelp = 'To restore, close the app and replace the database file with a verified backup. Keep a copy of the current database first.';
