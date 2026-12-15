/// App-wide contact configuration.
///
/// Muhammad's rule (2026-12-15, all apps): in-app contact is his Syrian
/// WhatsApp number only, never two numbers, and the number itself is never
/// shown as text on any screen — a WhatsApp button opens the chat. The
/// Turkish store-contact number belongs to store listing metadata only and
/// must never appear in lib/. A guard test pins both halves of the rule.
abstract final class AppConfig {
  /// Opens a WhatsApp chat with support. The number lives only inside this
  /// URL; no widget may render it as text.
  static const String whatsappUrl =
      'https://wa.me/963933025098?utm_source=travel.packinglist';
}
