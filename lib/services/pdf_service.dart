import 'package:file_picker/file_picker.dart';
import 'package:pdfrx/pdfrx.dart';

/// Picks a PDF file and extracts its text with pdfrx.
class PdfService {
  /// Max characters sent to the model (keeps the request small).
  static const int maxCharsForModel = 12000;

  /// Let the user pick a PDF; returns null if they cancel.
  static Future<PickedPdf?> pickPdf() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      withData: false,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.single;
    final path = file.path;
    if (path == null) return null;
    return PickedPdf(name: file.name, path: path, size: file.size);
  }

  /// Extracts all text from the PDF, page by page.
  static Future<String> extractText(String path) async {
    final doc = await PdfDocument.openFile(path);
    try {
      final buf = StringBuffer();
      for (final page in doc.pages) {
        final text = await page.loadText();
        final chunk = (text?.fullText ?? '').trim();
        if (chunk.isNotEmpty) {
          buf.writeln(chunk);
          buf.writeln();
        }
        if (buf.length > maxCharsForModel * 2) break;
      }
      return buf.toString().trim();
    } finally {
      await doc.dispose();
    }
  }
}

class PickedPdf {
  PickedPdf({required this.name, required this.path, required this.size});
  final String name;
  final String path;
  final int size;
}
