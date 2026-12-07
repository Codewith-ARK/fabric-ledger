import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import '../store.dart';

Future<Store> openStore() => Store.open('fabric.sqlite', factory: databaseFactoryFfiWeb);

Future<bool> saveExport(String name, List<int> bytes) async {
  final blob = web.Blob([Uint8List.fromList(bytes).toJS].toJS,
    web.BlobPropertyBag(type: name.endsWith('.csv') ? 'text/csv;charset=utf-8' : 'application/octet-stream'));
  final url = web.URL.createObjectURL(blob);
  final link = web.HTMLAnchorElement()..href = url..download = name;
  web.document.body!.appendChild(link);
  try { link.click(); } finally {
    link.remove();
    Future<void>.delayed(const Duration(seconds: 10), () => web.URL.revokeObjectURL(url));
  }
  return true;
}

Future<List<int>> backupBytes(Store store) => databaseFactoryFfiWeb.readDatabaseBytes(store.db.path);
const backupFilename = 'fabric-backup.sqlite';
const storageHelp = 'Browser data is stored locally in IndexedDB. Always use the same browser profile, host and port. Clearing site data deletes your inventory. Download backups regularly. In-app restore is not included.';
