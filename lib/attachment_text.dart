import 'dart:convert';
import 'dart:typed_data';

// Bytes 0x80–0xff in Windows-1250, used by older Czech Windows text files.
// Undefined byte values map to the replacement character and are rejected.
const _windows1250 =
    '€\uFFFD‚\uFFFD„…†‡\uFFFD‰Š‹ŚŤŽŹ'
    '\uFFFD‘’“”•–—\uFFFD™š›śťžź'
    '\u00a0ˇ˘Ł¤Ą¦§¨©Ş«¬\u00ad®Ż'
    '°±˛ł´µ¶·¸ąş»Ľ˝ľż'
    'ŔÁÂĂÄĹĆÇČÉĘËĚÍÎĎ'
    'ĐŃŇÓÔŐÖ×ŘŮÚŰÜÝŢß'
    'ŕáâăäĺćçčéęëěíîď'
    'đńňóôőö÷řůúűüýţ˙';

// Decode only for display. Saving or opening externally uses the original bytes.
String decodePlainText(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final bom = bytes.length >= 2 ? data.getUint16(0) : null;
  String text;
  if (bom == 0xfeff || bom == 0xfffe) {
    if (bytes.length.isOdd) throw const FormatException('Truncated UTF-16');
    final order = bom == 0xfffe ? Endian.little : Endian.big;
    text = String.fromCharCodes(
      Iterable.generate(
        bytes.length ~/ 2 - 1,
        (i) => data.getUint16(2 + i * 2, order),
      ),
    );
  } else {
    try {
      // Dart's UTF-8 decoder also consumes the optional byte order mark.
      text = utf8.decode(bytes);
    } on FormatException {
      if (bom == 0xefbb && bytes.length >= 3 && bytes[2] == 0xbf) rethrow;
      text = String.fromCharCodes(
        bytes.map((b) => b < 0x80 ? b : _windows1250.codeUnitAt(b - 0x80)),
      );
      if (text.contains('\uFFFD')) {
        throw const FormatException('Invalid Windows-1250');
      }
    }
  }
  // Reject binary data and unpaired surrogate code units in a .txt attachment.
  if (RegExp(
    r'[\x00-\x08\x0b\x0e-\x1f\ud800-\udfff]',
    unicode: true,
  ).hasMatch(text)) {
    throw const FormatException('Invalid text');
  }
  return text;
}
