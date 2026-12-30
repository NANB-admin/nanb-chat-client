import 'dart:convert';

/// A media object still to be removed from the server.
class PendingMediaDeletion {
  const PendingMediaDeletion({
    required this.mediaId,
    required this.key,
    required this.chunked,
  });

  /// For chunked media this is the manifest, which lists the chunk objects.
  final String mediaId;

  /// The media key, needed to read a manifest.
  final List<int> key;
  final bool chunked;

  Map<String, Object> toJson() =>
      {'mid': mediaId, 'key': base64Encode(key), 'chunked': chunked};

  factory PendingMediaDeletion.fromJson(Map<String, dynamic> json) =>
      PendingMediaDeletion(
        mediaId: json['mid'] as String,
        key: base64Decode(json['key'] as String),
        chunked: json['chunked'] as bool,
      );
}
