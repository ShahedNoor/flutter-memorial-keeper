import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:memorialkeeper/src/services/image_compression_service.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('mk_img_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  String writeJpg(String name, int w, int h) {
    final path = '${dir.path}/$name';
    File(path).writeAsBytesSync(img.encodeJpg(img.Image(width: w, height: h)));
    return path;
  }

  test('centre-crops avatars to a square and caps the longest side', () async {
    final src = writeJpg('portrait.jpg', 3000, 4000);
    final out = '${dir.path}/out.jpg';

    final ok = await ImageCompressionService.processFileForDesktop(
      sourcePath: src,
      targetPath: out,
      cropSquare: true,
    );

    expect(ok, isTrue);
    final result = img.decodeJpg(File(out).readAsBytesSync())!;
    expect(result.width, 2048);
    expect(result.height, 2048);
  });

  test('keeps aspect ratio for grave photos and shrinks large images', () async {
    final src = writeJpg('landscape.jpg', 5000, 2500);
    final out = '${dir.path}/out.jpg';

    await ImageCompressionService.processFileForDesktop(sourcePath: src, targetPath: out);

    final result = img.decodeJpg(File(out).readAsBytesSync())!;
    expect(result.width, 2048);
    expect(result.height, 1024);
  });

  test('leaves small images at their size', () async {
    final src = writeJpg('small.jpg', 800, 600);
    final out = '${dir.path}/out.jpg';

    await ImageCompressionService.processFileForDesktop(sourcePath: src, targetPath: out);

    final result = img.decodeJpg(File(out).readAsBytesSync())!;
    expect((result.width, result.height), (800, 600));
  });

  test('returns false for a file that is not an image', () async {
    final src = '${dir.path}/note.jpg';
    File(src).writeAsStringSync('not an image');

    final ok = await ImageCompressionService.processFileForDesktop(
      sourcePath: src,
      targetPath: '${dir.path}/out.jpg',
    );

    expect(ok, isFalse);
  });
}
