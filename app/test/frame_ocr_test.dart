import 'dart:typed_data';

import 'package:ain/camera/camera_frame.dart';
import 'package:ain/vision/frame_ocr.dart';
import 'package:ain/vision/frame_quality.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;

CameraFrame sampleFrame({int rotation = 0}) => CameraFrame(
  width: 4,
  height: 2,
  y: Uint8List.fromList([128, 128, 128, 128, 128, 128, 128, 128]),
  u: Uint8List.fromList([128, 128]),
  v: Uint8List.fromList([128, 128]),
  yRowStride: 4,
  uvRowStride: 2,
  uvPixelStride: 1,
  rotation: rotation,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final readingFrame = CameraFrame(
    width: 6,
    height: 6,
    y: Uint8List.fromList(List.generate(36, (i) => i % 6 < 3 ? 50 : 220)),
    u: Uint8List.fromList(List.filled(9, 128)),
    v: Uint8List.fromList(List.filled(9, 128)),
    yRowStride: 6,
    uvRowStride: 3,
    uvPixelStride: 1,
    rotation: 0,
  );
  test('camera frame converts directly to JPEG bytes without saving', () {
    final encoded = frameToJpeg(sampleFrame());
    expect(encoded.length, greaterThan(10));
    final image = img.decodeJpg(encoded);
    expect(image, isNotNull);
    expect(image!.width, 4);
    expect(image.height, 2);
  });

  test('camera rotation is applied to OCR image', () {
    final image = img.decodeJpg(frameToJpeg(sampleFrame(rotation: 90)));
    expect(image, isNotNull);
    expect(image!.width, 2);
    expect(image.height, 4);
  });

  test('OCR sends a single JPEG to the configured endpoint without redirects', () async {
    final reader = RenderOcrReader(client: MockClient((request) async {
      expect(request.url.toString(), ainOcrEndpoint);
      expect(request.method, 'POST');
      expect(request.followRedirects, isFalse);
      expect(request.headers['content-type'], 'image/jpeg');
      expect(request.headers['x-ain-consent'], 'yes');
      expect(img.decodeJpg(request.bodyBytes), isNotNull);
      return http.Response('{"text":" AIN "}', 200);
    }));
    addTearDown(reader.dispose);
    expect(await reader.read(readingFrame), 'AIN');
  });

  test('a server failure is surfaced as an unavailable OCR service', () async {
    final reader = RenderOcrReader(client: MockClient((_) async => http.Response('', 503)));
    addTearDown(reader.dispose);
    await expectLater(
      reader.read(readingFrame),
      throwsA(isA<OcrFailure>().having((e) => e.message, 'message', 'service_unavailable')),
    );
  });

  test('a covered frame is rejected locally before a network request', () async {
    final reader = RenderOcrReader(client: MockClient((_) async {
      fail('the covered frame must stay on the device');
    }));
    addTearDown(reader.dispose);
    await expectLater(
      reader.read(sampleFrame()),
      throwsA(isA<OcrFailure>().having((e) => e.frameProblem, 'frameProblem', FrameProblem.covered)),
    );
  });
}
