import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:file_picker/file_picker.dart';
import '../store.dart';

Future<Store> openStore({bool demo=false}) async {
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return Store.open(p.join(dir.path, demo?'fabric-demo.sqlite':'fabric.sqlite'), factory: databaseFactoryFfi);
  }
  final dir = await getApplicationSupportDirectory();
  await dir.create(recursive: true);
  return Store.open(p.join(dir.path, demo?'fabric-demo.sqlite':'fabric.sqlite'));
}

Future<bool> saveExport(String name, List<int> bytes) async {
  final path = await FilePicker.platform.saveFile(
    fileName: name, bytes: Uint8List.fromList(bytes));
  if(path==null)return false;
  if(Platform.isWindows||Platform.isLinux||Platform.isMacOS)await File(path).writeAsBytes(bytes,flush:true);
  return true;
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
const storageHelp = 'Portable JSON backups can be restored in Settings. Daily native backups are stored in the backups folder beside the database while the app is open. Keep an external copy.';

Future<bool> autoBackup(Store store,int retention) async {
  final base=await getApplicationSupportDirectory(),dir=Directory(p.join(base.path,'backups'));
  await dir.create(recursive:true);final today=DateTime.now().toIso8601String().substring(0,10),file=File(p.join(dir.path,'fabric-$today.json'));
  if(!await file.exists()){final temp=File('${file.path}.tmp');await temp.writeAsString(await store.snapshot(),flush:true);await temp.rename(file.path);}
  final files=(await dir.list().toList()).whereType<File>().where((f)=>RegExp(r'^fabric-\d{4}-\d{2}-\d{2}\.json$').hasMatch(p.basename(f.path))).toList()..sort((a,b)=>b.path.compareTo(a.path));
  for(final f in files.skip(retention)){await f.delete();}return true;
}
