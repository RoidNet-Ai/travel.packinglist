/// App-wide contact configuration.
///
/// Muhammad's rule (2026-12-15, all apps): in-app contact is his Syrian
/// WhatsApp number only, never two numbers, and the number itself is never
/// shown as text on any screen — a WhatsApp button opens the chat. The
/// Turkish store-contact number belongs to store listing metadata only and
/// must never appear in lib/. A guard test pins both halves of the rule.
abstract final class AppConfig {
  /// Opens a WhatsApp chat with the approved development-intent message
  /// from the RoidNet skills (never an app-notes/feedback text). The
  /// number lives only inside this URL; no widget may render it as text.
  static String whatsappUrl({required bool ar}) {
    final message = ar
        ? 'السلام عليكم، أنا قادم من تطبيق (قائمة تعبئة السفر) وأرغب في الاستفسار عن خدمات تطوير التطبيقات مخصصة.'
        : 'Hello, I am coming from (Travel Packing List) app and I want to inquire about custom app development services.';
    return 'https://wa.me/963933025098?text=${Uri.encodeComponent(message)}&utm_source=travel.packinglist';
  }
}
