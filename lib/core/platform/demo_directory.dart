import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../contracts.dart';

final class AppPrivateDemoDirectory implements DemoDirectoryProvider {
  @override
  Future<String?> directoryPath() async {
    try {
      final support = await getApplicationSupportDirectory();
      final directory = Directory(
          '${support.path}${Platform.pathSeparator}pro_demo_v1');
      return (await directory.create(recursive: true)).path;
    } catch (_) {
      return null;
    }
  }
}
