import 'package:whatsapp_stickers_plus/whatsapp_stickers.dart';

class Sticker {
  String source;

  List<String> emojis;

  /// BenitoSticker: file .opus con l'audio, se c'è
  String? sound;

  Sticker(this.source, this.emojis, {this.sound});

  Map<String, dynamic> toJson() {
    return {"source": source, "emojis": emojis, if (sound != null) "sound": sound};
  }

  factory Sticker.fromJson(Map<String, dynamic> json) {
    return Sticker(json["source"], (json["emojis"] as List<dynamic>).map<String>((e) => e as String).toList(),
        sound: json["sound"] as String?);
  }

  WhatsappStickerImage getWhatsappStickerImage() {
    return WhatsappStickerImage.fromFile(source);
  }
}
