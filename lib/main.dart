import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

void main() {
  runApp(const CarPaintInspectorApp());
}

class CarPaintInspectorApp extends StatelessWidget {
  const CarPaintInspectorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Car Paint Inspector',
      theme: ThemeData(colorSchemeSeed: Colors.blueGrey, useMaterial3: true),
      home: const InspectorHomePage(),
    );
  }
}

class InspectorHomePage extends StatefulWidget {
  const InspectorHomePage({super.key});

  @override
  State<InspectorHomePage> createState() => _InspectorHomePageState();
}

class _InspectorHomePageState extends State<InspectorHomePage> {
  final ImagePicker _picker = ImagePicker();
  File? _referenceImage;
  File? _sampleImage;
  double? _deltaE;
  String _status = 'اختر صورة مرجعية وصورة عينة للمقارنة.';

  Future<void> _pickImage(bool isReference) async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;

    setState(() {
      if (isReference) {
        _referenceImage = File(picked.path);
      } else {
        _sampleImage = File(picked.path);
      }
      _deltaE = null;
    });

    if (_referenceImage != null && _sampleImage != null) {
      await _calculateDeltaE();
    }
  }

  Future<void> _calculateDeltaE() async {
    setState(() => _status = 'جاري تحليل الألوان...');
    try {
      final refLab = await _averageLab(_referenceImage!);
      final smpLab = await _averageLab(_sampleImage!);

      if (refLab == null || smpLab == null) {
        setState(() => _status = 'تعذر قراءة إحدى الصور.');
        return;
      }

      final dL = refLab[0] - smpLab[0];
      final dA = refLab[1] - smpLab[1];
      final dB = refLab[2] - smpLab[2];
      final de = sqrt(dL * dL + dA * dA + dB * dB);

      setState(() {
        _deltaE = de;
        _status = de <= 2.0
            ? 'تطابق ممتاز (فرق طفيف جداً)'
            : de <= 5.0
                ? 'فرق ملحوظ خفيف'
                : 'فرق واضح في الطلاء';
      });
    } catch (e) {
      setState(() => _status = 'حدث خطأ أثناء التحليل: $e');
    }
  }

  Future<List<double>?> _averageLab(File file) async {
    final bytes = await file.readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;

    double sumR = 0, sumG = 0, sumB = 0;
    int count = 0;

    final stepX = max(1, decoded.width ~/ 50);
    final stepY = max(1, decoded.height ~/ 50);

    for (int y = 0; y < decoded.height; y += stepY) {
      for (int x = 0; x < decoded.width; x += stepX) {
        final pixel = decoded.getPixel(x, y);
        sumR += pixel.r.toDouble();
        sumG += pixel.g.toDouble();
        sumB += pixel.b.toDouble();
        count++;
      }
    }

    if (count == 0) return null;
    return _rgbToLab(sumR / count, sumG / count, sumB / count);
  }

  List<double> _rgbToLab(double r, double g, double b) {
    double pivot(double n) {
      final v = n / 255.0;
      return v > 0.04045 ? pow((v + 0.055) / 1.055, 2.4).toDouble() : v / 12.92;
    }

    final rLin = pivot(r) * 100.0;
    final gLin = pivot(g) * 100.0;
    final bLin = pivot(b) * 100.0;

    // Observer = 2°, Illuminant = D65
    final x = rLin * 0.4124 + gLin * 0.3576 + bLin * 0.1805;
    final y = rLin * 0.2126 + gLin * 0.7152 + bLin * 0.0722;
    final z = rLin * 0.0193 + gLin * 0.1192 + bLin * 0.9505;

    double f(double t, double ref) {
      final v = t / ref;
      return v > 0.008856 ? pow(v, 1.0 / 3.0).toDouble() : (7.787 * v) + (16.0 / 116.0);
    }

    final fx = f(x, 95.047);
    final fy = f(y, 100.000);
    final fz = f(z, 108.883);

    final l = (116.0 * fy) - 16.0;
    final a = 500.0 * (fx - fy);
    final bLab = 200.0 * (fy - fz);
    return [l, a, bLab];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Car Paint Inspector')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: stretchOrCenter(),
          children: [
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _pickImage(true),
                    icon: const Icon(Icons.photo),
                    label: const Text('صورة مرجعية'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _pickImage(false),
                    icon: const Icon(Icons.compare),
                    label: const Text('صورة العينة'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(_status, style: Theme.of(context).textTheme.titleMedium),
            if (_deltaE != null) ...[
              const SizedBox(height: 12),
              Text(
                'Delta E (CIE76): ${_deltaE!.toStringAsFixed(2)}',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  CrossAxisAlignment stretchOrCenter() => CrossAxisAlignment.start;
}
