/// Deterministic voice command grammar for Egyptian Arabic.
///
/// These words are parsing tokens, not user-facing strings. Unknown commands
/// are deliberately rejected to avoid accidental destructive actions.
enum VoiceCommandKind { today, time, help, repeat, faster, slower, delete, edit }

class VoiceCommand {
  const VoiceCommand(this.kind, [this.argument]);
  final VoiceCommandKind kind;
  final String? argument;
}

class VoiceCommandParser {
  static String normalize(String source) => source
      .toLowerCase()
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll('،', ' ')
      .replaceFirst(RegExp(r'[؟?!]+\s*$'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static VoiceCommand? parse(String input) {
    final normalized = normalize(input);
    if (normalized.isEmpty) return null;
    if (RegExp(r'^(?:الساعه كام|الساعه كام دلوقتي|دلوقتي الساعه كام|الوقت كام)$').hasMatch(normalized)) {
      return const VoiceCommand(VoiceCommandKind.time);
    }
    if (RegExp(r'^(?:ساعدني|عين بتعمل ايه|بتعمل ايه|اقدر اقول ايه|الاوامر)$').hasMatch(normalized)) {
      return const VoiceCommand(VoiceCommandKind.help);
    }
    if (RegExp(r'^(?:عندي ايه النهارده|مواعيدي النهارده|تذكيراتي النهارده|قول مواعيدي|قول تذكيراتي|عندي مواعيد ايه اليوم)$').hasMatch(normalized)) {
      return const VoiceCommand(VoiceCommandKind.today);
    }
    if (RegExp(r'^(?:كرر|عيد|قول تاني|كرر اخر رد|عيد اللي قلته|عيد تاني)$').hasMatch(normalized)) {
      return const VoiceCommand(VoiceCommandKind.repeat);
    }
    if (RegExp(r'^(?:ابطا|اتكلم ابطا|بالراحه|اتكلم بالراحه|بطا الصوت)$').hasMatch(normalized)) {
      return const VoiceCommand(VoiceCommandKind.slower);
    }
    if (RegExp(r'^(?:اسرع|اتكلم اسرع|زود سرعه الكلام)$').hasMatch(normalized)) {
      return const VoiceCommand(VoiceCommandKind.faster);
    }
    final delete = RegExp(r'^(?:امسح|احذف|شيل)\s+(?:تذكير|ميعاد)\s+(.+)$').firstMatch(normalized);
    if (delete != null && delete.group(1)!.trim().isNotEmpty) {
      return VoiceCommand(VoiceCommandKind.delete, delete.group(1)!.trim());
    }
    final edit = RegExp(r'^(?:غير|عدل|تعديل)\s+(?:ميعاد|موعد|تذكير)\s+(.+)$').firstMatch(normalized);
    if (edit != null && edit.group(1)!.trim().isNotEmpty) {
      return VoiceCommand(VoiceCommandKind.edit, edit.group(1)!.trim());
    }
    return null;
  }
}
